local _, ns = ...

-- The Flow Spells window (FLOW-PARITY C-56, verified MISSING in the
-- parity deep dive 2026-12-02): upstream Modules/NewSpell.lua:84-515 —
-- when you learn a brand-new spell, one window lists every new spell
-- with where it sits and three acts of the player's own: Bar (the first
-- empty slot), Key (press a key, see what it does now, confirm before
-- anything is bound) and Skip (never ask again for that spell), plus
-- "Place all on bar". Rank-ups, passives, spells with a key and muted
-- spells don't ask; spells learned in combat wait for the fight's end.
--
-- Two client calls the window needs do not exist yet (CLIENT NEEDS in
-- the ready note): c.placeBarSpell(id) and c.spellPassive(id). The
-- module tests below model them on the fake, as the rank-swap tests
-- modelled c.replaceBarSpell before the lead wired it. The kit drag
-- (dragSpell on a row) is likewise inert until the kit carries it.
-- Every spell here is made up. Not tested in game.

local W = ns.SpellsWindow
local tests = {}

local function has(t)
    t.eq(type(W), "table", "ns.SpellsWindow")
    return type(W) == "table"
end

-- ---------------------------------------------------------------- pure

tests["spells window names: only the names that were not known, sorted"] = function(t)
    if not has(t) then return end
    local before = { Moonfire = true, Wrath = true }
    local now = { Moonfire = true, Wrath = true, Thorns = true, Barkskin = true }
    t.eq(W.NewNames(before, now), { "Barkskin", "Thorns" })
    t.eq(W.NewNames(now, before), {}, "nothing new")
    t.eq(W.NewNames(nil, now), {}, "no first look: nothing is claimed new")
    t.eq(W.NewNames(before, nil), {})
end

tests["spells window placeable: not on a bar, no key, not skipped"] = function(t)
    if not has(t) then return end
    local entries = {
        { name = "A" },
        { name = "B", slot = 3 },
        { name = "C", key = "F" },
        { name = "D", skipped = true },
        { name = "E" },
    }
    local out = W.Placeable(entries)
    t.eq(#out, 2)
    t.eq(out[1].name, "A")
    t.eq(out[2].name, "E")
    t.eq(W.Placeable(nil), {})
end

tests["spells window where: a key, a bar slot, skipped, or not yet"] = function(t)
    if not has(t) then return end
    t.eq(W.RowWhere({ name = "Thorns", key = "F" }), "key: F")
    t.eq(W.RowWhere({ name = "Thorns", slot = 3 }), "Action Bar 1, slot 3")
    t.eq(W.RowWhere({ name = "Thorns", skipped = true }), "not on your bars")
    t.eq(W.RowWhere({ name = "Thorns" }), "not on a bar yet")
    t.eq(W.SlotName(64), "Bottom Left Bar, slot 4")
    t.eq(W.SlotName(200), "slot 200", "a slot no bar is named for")
end

tests["spells window should ask: a new name, not passive, no key, not muted, setting on"] = function(t)
    if not has(t) then return end
    t.eq(W.ShouldAskNew("Thorns", false, nil, false, true), true)
    t.eq(W.ShouldAskNew("Thorns", true, nil, false, true), false, "passive")
    t.eq(W.ShouldAskNew("Thorns", false, "F", false, true), false, "a key already casts it")
    t.eq(W.ShouldAskNew("Thorns", false, nil, true, true), false, "muted: you said no")
    t.eq(W.ShouldAskNew("Thorns", false, nil, false, false), false, "the setting is off")
    t.eq(W.ShouldAskNew(nil, false, nil, false, true), false, "no name")
end

tests["spells window key now: what a key does, and whether it moves you"] = function(t)
    if not has(t) then return end
    local text, moves = W.KeyNow("")
    t.eq(text, "")
    t.eq(moves, false)
    text, moves = W.KeyNow("MOVEFORWARD")
    t.eq(text, "MOVEFORWARD")
    t.eq(moves, true, "a movement key is called out")
    text, moves = W.KeyNow("SPELL Moonfire")
    t.eq(text, "SPELL Moonfire")
    t.eq(moves, false)
end

-- ------------------------------------------------------------ children

local function acts(spy)
    return {
        select = function(e) spy.selected = e end,
        bar = function() spy.bar = true end,
        key = function() spy.key = true end,
        skip = function() spy.skip = true end,
        placeAll = function() spy.all = true end,
        yes = function() spy.yes = true end,
        cancel = function() spy.cancel = true end,
        close = function() spy.close = true end,
        more = function() spy.more = true end,
    }
end

local function keyed(children, key)
    for _, p in ipairs(children or {}) do
        if p.key == key then return p end
    end
    return nil
end

local function footerButtons(children)
    for _, p in ipairs(children or {}) do
        if p.kind == "footer" then
            local out = {}
            for _, b in ipairs(p.buttons or {}) do out[b.key] = b end
            return out
        end
    end
    return {}
end

tests["spells window children: header counts, rows say where, footer acts on the pick"] = function(t)
    if not has(t) then return end
    local entries = {
        { id = 467, name = "Thorns", icon = 456 },
        { id = 8936, name = "Regrowth", slot = 3 },
    }
    local spy = {}
    local kids = W.Children(entries, { selected = entries[1], mode = "choose", canPlace = true, canCapture = true }, acts(spy))
    local tree, why = ns.Kit.Window({ id = W.ID, title = "Z-Flow: Flow Spells", children = kids })
    t.ok(tree ~= nil, tostring(why))
    t.eq(ns.Kit.TextOf(keyed(kids, "header")), "Flow Spells: 2 new spells")
    local row = keyed(kids, "spell.1")
    t.eq(row.text, "Thorns")
    t.eq(row.right, "not on a bar yet")
    t.eq(row.icon, 456)
    t.eq(row.dragSpell, 467, "the row's icon is the drag source once the kit carries it")
    t.eq(keyed(kids, "spell.2").right, "Action Bar 1, slot 3")
    row.onClick()
    t.eq(spy.selected, entries[1], "a row click picks the spell the footer acts on")
    local buttons = footerButtons(kids)
    t.eq(buttons.bar.enabled, true, "the picked spell can be placed")
    t.eq(buttons.key.enabled, true)
    t.eq(buttons.skip.enabled, true)
    t.eq(buttons.placeAll.enabled, true, "one spell still wants a bar")
    buttons.bar.onClick()
    t.eq(spy.bar, true)
    local one = W.Children({ entries[1] }, { selected = entries[1], mode = "choose", canPlace = true, canCapture = true }, acts({}))
    t.eq(ns.Kit.TextOf(keyed(one, "header")), "Flow Spells: a new spell")
end

tests["spells window children: without the placing call the Bar buttons stand down"] = function(t)
    if not has(t) then return end
    local entries = { { id = 467, name = "Thorns" } }
    local kids = W.Children(entries, { selected = entries[1], mode = "choose", canPlace = false, canCapture = false }, acts({}))
    local buttons = footerButtons(kids)
    t.eq(buttons.bar.enabled, false, "no c.placeBarSpell: no placing is offered")
    t.eq(buttons.placeAll.enabled, false)
    t.eq(buttons.key.enabled, false, "no c.keyCapture: no binding is offered")
    t.eq(buttons.skip.enabled, true, "Skip needs no client act")
end

tests["spells window children: a placed or keyed pick leaves only what still applies"] = function(t)
    if not has(t) then return end
    local onBar = { id = 467, name = "Thorns", slot = 3 }
    local kids = W.Children({ onBar }, { selected = onBar, mode = "choose", canPlace = true, canCapture = true }, acts({}))
    local buttons = footerButtons(kids)
    t.eq(buttons.bar.enabled, false, "already on a bar")
    t.eq(buttons.skip.enabled, false, "on a bar: nothing to skip")
    t.eq(buttons.key.enabled, true, "a key can still be bound")
    t.eq(buttons.placeAll.enabled, false, "nothing placeable")
    local keyed2 = { id = 467, name = "Thorns", key = "F" }
    local kids2 = W.Children({ keyed2 }, { selected = keyed2, mode = "choose", canPlace = true, canCapture = true }, acts({}))
    t.eq(footerButtons(kids2).key.enabled, false, "already keyed")
end

tests["spells window children: the confirm mode asks before anything is bound"] = function(t)
    if not has(t) then return end
    local entries = { { id = 467, name = "Thorns" } }
    local ui = { selected = entries[1], mode = "confirm", status = "Bind F to Thorns?\nF does now: MOVEFORWARD  (it moves you!)" }
    local spy = {}
    local kids = W.Children(entries, ui, acts(spy))
    t.eq(keyed(kids, "status").text, ui.status)
    local buttons = footerButtons(kids)
    t.ok(buttons.yes ~= nil, "Yes, bind it")
    t.ok(buttons.cancel ~= nil)
    t.eq(buttons.bar, nil, "the choosing buttons are away while confirming")
    buttons.yes.onClick()
    t.eq(spy.yes, true)
end

-- ------------------------------------------------------------- module

local BOOK0 = { { name = "Moonfire", icon = 111 }, { name = "Wrath", icon = 112 } }

local function start(over)
    over = over or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    -- A returning player: the snapshot of what they already know is in
    -- the char's saved data (the module reads the spellbook itself only
    -- when a learn event asks it to).
    local charDB = { spellbar = { knownNames = { Moonfire = true, Wrath = true } } }
    if over.muted then charDB.spellbar.muted = over.muted end
    if over.firstSession then charDB = {} end
    c.setSaved(ns.id.charDB, charDB)
    c.setClock(1000)
    c.setSpellbook(over.book or BOOK0)
    c.setActionSpells(over.bars or {})
    c.setBindings(over.bindings or {})
    for name, id in pairs(over.ids or { Thorns = 467, Regrowth = 8936, Barkskin = 50334 }) do
        c.setSpellId(name, id)
        c.setSpellTexture(id, 900 + (id % 50))
    end
    local placed, passive = {}, over.passive or {}
    if over.place ~= false then
        c.placeBarSpell = function(id)
            if c.inCombat() ~= false then return nil, "combat" end
            if over.barsFull then return nil, "full" end
            for slot = 1, 120 do
                if not placed[slot] then
                    placed[slot] = id
                    return slot
                end
            end
            return nil, "full"
        end
    end
    if over.passiveRead ~= false then
        c.spellPassive = function(id) return passive[id] == true end
    end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local api = W.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, api, placed
end

local function learn(c, name, id, book)
    c.setSpellbook(book)
    c.learnSpell({ id = id, name = name })
    c.advance(2, 4)
end

local BOOK_THORNS = { { name = "Moonfire", icon = 111 }, { name = "Wrath", icon = 112 }, { name = "Thorns", icon = 113 } }

tests["spells window: a brand-new spell opens the window with its row"] = function(t)
    if not has(t) then return end
    local _, c, api = start()
    t.eq(api.Shown(), false)
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), true, "the window stands")
    local entries = api.Entries()
    t.eq(#entries, 1)
    t.eq(entries[1].name, "Thorns")
    t.eq(entries[1].slot, nil)
    local win = c.kitWindows()[W.ID]
    t.eq(win.shown, true)
end

tests["spells window: the first ever session seeds the snapshot and offers nothing"] = function(t)
    if not has(t) then return end
    local k, c, api = start({ firstSession = true })
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), false, "the first look seeds, as upstream: nothing is offered")
    local saved = k.store:get("char", W.KNOWN_PATH)
    t.eq(type(saved), "table")
    t.eq(saved["Thorns"], true, "the snapshot is kept for the next session")
    local book = { { name = "Moonfire", icon = 111 }, { name = "Wrath", icon = 112 },
        { name = "Thorns", icon = 113 }, { name = "Regrowth", icon = 114 } }
    learn(c, "Regrowth", 8936, book)
    t.eq(api.Shown(), true, "from then on, new spells ask")
    t.eq(api.Entries()[1].name, "Regrowth")
end

tests["spells window: a new rank of a known spell does not open it"] = function(t)
    if not has(t) then return end
    local _, c, api = start()
    learn(c, "Moonfire", 8921, BOOK0)
    t.eq(api.Shown(), false, "rank-ups are the rank swap's business, not this window's")
    t.eq(api.Entries(), {})
end

tests["spells window: the setting off, a passive, a keyed spell and a muted spell do not ask"] = function(t)
    if not has(t) then return end
    local k, c, api = start()
    k.settings:set(W.SETTING, false)
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), false, "the setting is off")
    k.settings:set(W.SETTING, true)
    local _, c2, api2 = start({ passive = { [467] = true } })
    learn(c2, "Thorns", 467, BOOK_THORNS)
    t.eq(api2.Shown(), false, "passive spells don't ask")
    local _, c3, api3 = start({ bindings = { { "F", "SPELL Thorns" } } })
    learn(c3, "Thorns", 467, BOOK_THORNS)
    t.eq(api3.Shown(), false, "a key already casts it")
end

tests["spells window: a spell learned in combat waits for the fight's end"] = function(t)
    if not has(t) then return end
    local _, c, api = start()
    c.setCombat(true)
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), false, "nothing opens mid-fight")
    c.setCombat(false)
    c.fire("PLAYER_REGEN_ENABLED")
    c.advance(2, 4)
    t.eq(api.Shown(), true, "it stands when the fight ends")
end

tests["spells window: Bar places the pick in the first empty slot and says where"] = function(t)
    if not has(t) then return end
    local _, c, api, placed = start()
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(c.kitClick(W.ID, "bar"), true)
    t.eq(placed[1], 467, "the first empty slot took it")
    t.eq(api.Entries()[1].slot, 1)
    local win = c.kitWindows()[W.ID]
    local said = false
    for _, p in ipairs(win.parts) do
        if p.key == "status" and p.text == "Thorns is on Action Bar 1, slot 1." then said = true end
    end
    t.ok(said, "the status says where it went")
end

tests["spells window: Place all puts every waiting spell on the bars"] = function(t)
    if not has(t) then return end
    local book = { { name = "Moonfire", icon = 111 }, { name = "Thorns", icon = 113 }, { name = "Regrowth", icon = 114 } }
    local _, c, api, placed = start({ book = { BOOK0[1] } })
    learn(c, "Thorns", 467, { BOOK0[1], book[2] })
    learn(c, "Regrowth", 8936, book)
    t.eq(#api.Entries(), 2)
    t.eq(c.kitClick(W.ID, "placeAll"), true)
    t.eq(placed[1], 467)
    t.eq(placed[2], 8936)
end

tests["spells window: Skip remembers the no, in the char's own saved set"] = function(t)
    if not has(t) then return end
    local k, c, api = start()
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(c.kitClick(W.ID, "skip"), true)
    t.eq(api.Entries()[1].skipped, true)
    local saved = k.store:get("char", W.MUTED_PATH)
    t.eq(type(saved), "table")
    t.eq(saved["Thorns"], true, "the muted set the Flow import also names")
    -- A fresh start with that saved set: the same spell never asks again.
    local c2 = ns.make.fakeClient()
    c2.setSaved(ns.id.accountDB, {})
    c2.setSaved(ns.id.charDB, { spellbar = { muted = { Thorns = true },
        knownNames = { Moonfire = true, Wrath = true } } })
    c2.setClock(1000)
    c2.setSpellbook(BOOK0)
    c2.setActionSpells({})
    c2.setBindings({})
    c2.setSpellId("Thorns", 467)
    local k2 = ns.Kernel({}, c2)
    ns.Diag.Start(k2)
    local api2 = W.Declare(k2)
    k2:Boot()
    c2.fire("ADDON_LOADED", ns.id.addon)
    c2.fire("PLAYER_LOGIN")
    learn(c2, "Thorns", 467, BOOK_THORNS)
    t.eq(api2.Shown(), false, "muted at the last start: no ask")
end

tests["spells window: the key flow shows what the key does now and binds only on Yes"] = function(t)
    if not has(t) then return end
    local _, c, api = start({ bindings = { { "F", "MOVEFORWARD" } } })
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(c.kitClick(W.ID, "key"), true)
    t.eq(c.keyCaptureOpen(), true, "the capture waits for a press")
    t.eq(c.bindingMap()["F"], "MOVEFORWARD", "nothing is bound yet")
    t.eq(c.pressKey("F"), true)
    local win = c.kitWindows()[W.ID]
    local status
    for _, p in ipairs(win.parts) do if p.key == "status" then status = p.text end end
    t.ok(status ~= nil and status:find("MOVEFORWARD", 1, true) ~= nil, "the confirm says what F does now: " .. tostring(status))
    t.ok(status ~= nil and status:find("moves you", 1, true) ~= nil, "and that it moves you")
    t.eq(c.bindingMap()["F"], "MOVEFORWARD", "still nothing bound before Yes")
    t.eq(c.kitClick(W.ID, "yes"), true)
    t.eq(c.bindingMap()["F"], "SPELL Thorns")
    t.eq(c.savedBindingMap()["F"], "SPELL Thorns", "and it is saved")
    t.eq(api.Entries()[1].key, "F")
end

tests["spells window: without the placing call the window still stands, placing offered nowhere"] = function(t)
    if not has(t) then return end
    local _, c, api = start({ place = false })
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), true)
    t.eq(c.kitClick(W.ID, "bar"), false, "the Bar button is disabled without c.placeBarSpell")
    t.eq(api.Entries()[1].slot, nil)
end

tests["spells window: it closes by itself after half a minute idle; a click restarts the wait"] = function(t)
    if not has(t) then return end
    local _, c, api = start()
    learn(c, "Thorns", 467, BOOK_THORNS)
    t.eq(api.Shown(), true)
    c.advance(20, 20)
    t.eq(api.Shown(), true, "still inside the wait")
    t.eq(c.kitClick(W.ID, "spell.1"), true, "using it restarts the wait")
    c.advance(20, 20)
    t.eq(api.Shown(), true)
    c.advance(11, 11)
    t.eq(api.Shown(), false, "half a minute unused: it closes")
    t.eq(api.Entries(), {}, "closing empties the list, as upstream")
end

return tests
