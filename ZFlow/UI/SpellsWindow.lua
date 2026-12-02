local _, ns = ...

-- The Flow Spells window (FLOW-PARITY C-56; the parity deep dive of
-- 2026-12-02 verified it MISSING at the tip: no window, no drag icon,
-- no Skip, no Place-all). Upstream: Modules/NewSpell.lua:84-515 — when
-- you learn a brand-new spell, one window lists every new spell with
-- where it sits, and three acts of the player's own:
--   * Bar:  put it in the first empty slot (main bar first) and say where;
--   * Key:  press the key you want; the window says what that key does
--     now (and warns if it moves you) and changes nothing until you
--     click "Yes, bind it". The key casts the spell directly; the spell
--     needn't be on a bar;
--   * Skip: Z-Flow stops asking you to put it on your bars.
-- and "Place all on bar" for every spell that isn't on a bar or a key
-- yet, and "all keys: hover to bind" (UI/HoverBind.lua) for the rest.
-- Rank upgrades don't ask (they are the rank swap's business, in
-- Spells/TrainerModule.lua), passive spells don't ask, spells a key
-- already casts don't ask, muted spells don't ask, and spells learned
-- in combat wait until the fight ends. The window closes by itself
-- after 30 seconds unused; using it restarts the wait.
--
-- The kit has no per-row buttons, so the rows are lines: clicking a row
-- picks the spell the footer's Bar / Key / Skip buttons act on. A row
-- carries dragSpell (its spell id): the drag half of upstream's window
-- once the kit carries the field through and the client's kit drawing
-- makes the icon a drag source (CLIENT NEED in the ready note). Until
-- then the icon is a picture only and Bar does the placing.
--
-- Client reads (Core/Client.lua): onSpellLearned, spellbookIcons (the
-- known-names snapshot), spellId, spellTexture, actionSpells,
-- bindingKeys, bindingAction, keyCapture, setBinding, saveBindings,
-- inCombat, listen. Two reads/acts the window wants do not exist yet
-- (CLIENT NEEDS in the ready note): spellPassive(id) — until it lands,
-- a spell is taken as not passive, upstream's own fallback when the
-- game gives it no passive call (NewSpell.lua:476-478) — and
-- placeBarSpell(id) — until it lands, the Bar and Place all buttons
-- stand disabled and nothing is placed. Every other act is guarded the
-- same way: a missing call means that act is not offered, never faked.
--
-- Settings: spellbar.offer (account, on by default — upstream's
-- ns.db.spellbar.offer; the Flow import maps it to this very place,
-- Import/FromFlow.lua:494). The muted set is the char's own saved
-- table at "spellbar.muted" (the import's char row, FromFlow.lua:496).
--
-- The known-names snapshot is kept in the char's saved data
-- ("spellbar.knownNames"), not read at start: the spellbook read is
-- counted by other parts of the add-on (UI/MacroIcons.lua builds its
-- index on first use and reads nothing before), so this module reads
-- the book only when a learn event asks it to. On the add-on's first
-- ever session there is no snapshot yet: the first check seeds it and
-- offers nothing — upstream's own first-look rule (its checkNew seeds
-- on the first look after entering the world). Every later session
-- starts from the saved snapshot and is exact.
--
--   W.NewNames(before, now)     -> the sorted names in now, not before
--   W.Placeable(entries)        -> the entries still wanting a bar
--   W.RowWhere(e)               -> what a row says about where it sits
--   W.SlotName(slot)            -> "Action Bar 1, slot 3", or "slot N"
--   W.ShouldAskNew(...)         -> upstream's gate for a brand-new name
--   W.KeyNow(action)            -> the action's text, and does it move you
--   W.Children(entries, ui, acts) -> the kit children of the window
--   W.Declare(k) -> api         api.Shown(), api.Entries()

local W = {}
ns.SpellsWindow = W

W.NAME = "spellsWindow"
W.ID = "SpellsWindow"
W.SETTING = "spellbar.offer"
W.MUTED_PATH = "spellbar.muted"
W.KNOWN_PATH = "spellbar.knownNames"
W.ROWS = 12        -- upstream NewSpell.lua's ROWS
W.SHOW = 30        -- upstream's SHOW: seconds the list stays unused
W.CAPTURE_WAIT = 15

-- Upstream NewSpell.lua:17-19: the bindings that move you, warned about
-- before a key is taken for a spell.
W.MOVEMENT = { MOVEFORWARD = true, MOVEBACKWARD = true, TURNLEFT = true, TURNRIGHT = true,
    STRAFELEFT = true, STRAFERIGHT = true, JUMP = true, TOGGLEAUTORUN = true }

W.STATUS_PLACED = "%s is on %s."
W.STATUS_FULL = "Your bars are full: drag an icon onto a slot to replace one."
W.STATUS_COMBAT_PLACE = "Not in combat: try again after the fight."
W.STATUS_COMBAT_BIND = "Key bindings can't change in combat."
W.STATUS_SKIPPED = "%s: not on your bars. %s won't ask again (it's in your spellbook, P)."
W.STATUS_CAPTURE = "Press the key you want for %s (with Shift, Ctrl or Alt if you like). Esc cancels."
W.STATUS_CAPTURE_NONE = "No key pressed: nothing changed."
W.STATUS_CANCELLED = "Cancelled: no key changed."
W.STATUS_NO_CHANGE = "No key changed."
W.STATUS_BOUND = "%s now casts %s."
W.STATUS_BIND_FAILED = "That key could not be bound."
W.STATUS_PLACE_FAILED = "The bars could not be changed just now."

local function text(v)
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

-- Names in `now` that `before` does not hold, sorted. before/nil: the
-- first look claims nothing (upstream checkNew seeds on it).
function W.NewNames(before, now)
    local out = {}
    if type(before) ~= "table" or type(now) ~= "table" then return out end
    for name in pairs(now) do
        if before[name] == nil then out[#out + 1] = name end
    end
    table.sort(out)
    return out
end

-- The spells still wanting a bar slot: not on a bar, no key, not skipped.
function W.Placeable(entries)
    local out = {}
    if type(entries) ~= "table" then return out end
    for _, e in ipairs(entries) do
        if type(e) == "table" and not (e.slot or e.key or e.skipped) then out[#out + 1] = e end
    end
    return out
end

-- "Action Bar 1, slot 3" for an action slot (Rotation/SpellKeys.lua's
-- bar map, the same one UI/SpellCard.lua reads); "slot N" when no bar
-- is named for it.
function W.SlotName(slot)
    if type(slot) ~= "number" then return "slot ?" end
    local SK = ns.SpellKeys
    if type(SK) == "table" and type(SK.BarOf) == "function" then
        local bar, n = SK.BarOf(slot)
        if bar then return string.format("%s, slot %d", bar, n) end
    end
    return "slot " .. tostring(slot)
end

-- What a row says about where the spell is (upstream RowWhere).
function W.RowWhere(e)
    if type(e) ~= "table" then return "" end
    if e.key then return "key: " .. e.key end
    if e.slot then return W.SlotName(e.slot) end
    if e.skipped then return "not on your bars" end
    return "not on a bar yet"
end

-- Should a brand-new spell ask? Upstream ShouldAskNew: the setting is
-- on, it has a name, it is not passive, no key casts it, and the player
-- has not muted it. (Being on a bar does not stop the ask: the game may
-- have put it there itself, and the row says where.)
function W.ShouldAskNew(name, passive, key, muted, enabled)
    if enabled ~= true then return false end
    if type(name) ~= "string" or name == "" then return false end
    if passive == true then return false end
    if key ~= nil then return false end
    if muted == true then return false end
    return true
end

-- What a key does now, from the client's bindingAction answer (the
-- action's own name; upstream shows the game's binding name for it and
-- falls back to the action, which is all this client reads), and
-- whether that action moves you.
function W.KeyNow(action)
    if type(action) ~= "string" or action == "" then return "", false end
    return action, W.MOVEMENT[action] == true
end

-- The window's kit children. ui = { selected, mode ("choose" |
-- "capture" | "confirm"), status, canPlace, canCapture }; acts =
-- { select(e), bar, key, skip, placeAll, yes, cancel, close, more }.
function W.Children(entries, ui, acts)
    entries = type(entries) == "table" and entries or {}
    ui = type(ui) == "table" and ui or {}
    acts = type(acts) == "table" and acts or {}
    local children = {}
    local n = #entries
    local head
    if n == 1 then
        head = "Flow Spells: a new spell"
    else
        head = string.format("Flow Spells: %d new spells", n)
    end
    children[#children + 1] = { kind = "header", key = "header", title = head }
    if text(ui.status) then
        children[#children + 1] = { kind = "line", key = "status", text = ui.status, wrap = true }
    end
    for i, e in ipairs(entries) do
        local row = { kind = "line", key = "spell." .. i, text = e.name, right = W.RowWhere(e) }
        if type(e.icon) == "string" or type(e.icon) == "number" then row.icon = e.icon end
        if type(e.id) == "number" then row.dragSpell = e.id end
        if ui.selected == e then row.tone = "good" end
        local entry = e
        row.onClick = function() if type(acts.select) == "function" then acts.select(entry) end end
        children[#children + 1] = row
    end
    local buttons = {}
    if ui.mode == "confirm" then
        buttons[#buttons + 1] = { kind = "button", key = "yes", text = "Yes, bind it",
            onClick = function() if type(acts.yes) == "function" then acts.yes() end end }
        buttons[#buttons + 1] = { kind = "button", key = "cancel", text = "Cancel",
            onClick = function() if type(acts.cancel) == "function" then acts.cancel() end end }
    elseif ui.mode == "capture" then
        buttons[#buttons + 1] = { kind = "button", key = "cancel", text = "Cancel",
            onClick = function() if type(acts.cancel) == "function" then acts.cancel() end end }
    else
        local sel = ui.selected
        local canBar, canKey, canSkip = false, false, false
        if type(sel) == "table" then
            if not (sel.slot or sel.key or sel.skipped) then
                canSkip = true
                if ui.canPlace == true then canBar = true end
            end
            if not (sel.key or sel.skipped) then
                if ui.canCapture == true then canKey = true end
            end
        end
        local canAll = false
        if ui.canPlace == true and #W.Placeable(entries) > 0 then canAll = true end
        buttons[#buttons + 1] = { kind = "button", key = "bar", text = "Bar", enabled = canBar,
            onClick = function() if type(acts.bar) == "function" then acts.bar() end end }
        buttons[#buttons + 1] = { kind = "button", key = "key", text = "Key", enabled = canKey,
            onClick = function() if type(acts.key) == "function" then acts.key() end end }
        buttons[#buttons + 1] = { kind = "button", key = "skip", text = "Skip", enabled = canSkip,
            onClick = function() if type(acts.skip) == "function" then acts.skip() end end }
        buttons[#buttons + 1] = { kind = "button", key = "placeAll", text = "Place all on bar", enabled = canAll,
            onClick = function() if type(acts.placeAll) == "function" then acts.placeAll() end end }
        buttons[#buttons + 1] = { kind = "button", key = "more", text = "All keys: hover to bind",
            onClick = function() if type(acts.more) == "function" then acts.more() end end }
        buttons[#buttons + 1] = { kind = "button", key = "close", text = "Close",
            onClick = function() if type(acts.close) == "function" then acts.close() end end }
    end
    children[#children + 1] = { kind = "footer", key = "footer", buttons = buttons }
    return children
end

function W.Declare(k)
    local api = {}
    local ctx, handle
    local entries, queue = {}, {}
    local selected, mode, status, pending = nil, "choose", nil, nil
    local known, checkPending, pendingShow = nil, false, false
    local pendingNames = {}   -- [name] = the learn event's spell row, since the last check
    local stopLearned, stopRegen, idleCancel, captureCancel, captureH = nil, nil, nil, nil, nil

    function api.Shown()
        return handle ~= nil and type(handle.shown) == "function" and handle.shown() == true
    end

    function api.Entries()
        local out = {}
        for i, e in ipairs(entries) do
            out[i] = { id = e.id, name = e.name, slot = e.slot, key = e.key,
                skipped = e.skipped, icon = e.icon }
        end
        return out
    end

    local function problem(id, err)
        if type(k.problems) == "table" then k.problems:add(W.NAME, id, tostring(err)) end
    end

    local function ask(name, ...)
        if type(ctx) ~= "table" or type(ctx.client) ~= "table" then return nil end
        local f = ctx.client[name]
        if type(f) ~= "function" then return nil end
        local ok, a, b = pcall(f, ...)
        if ok then return a, b end
        return nil
    end

    local function inCombat()
        return ask("inCombat") ~= false
    end

    local function mutedSet()
        local saved = nil
        if type(ctx) == "table" and type(ctx.store) == "table" then
            local ok, v = pcall(ctx.store.get, ctx.store, "char", W.MUTED_PATH)
            if ok and type(v) == "table" then saved = v end
        end
        return saved or {}
    end

    local function bookNames()
        local rows = ask("spellbookIcons")
        if type(rows) ~= "table" then return nil end
        local out = {}
        for _, row in ipairs(rows) do
            if type(row) == "table" and text(row.name) then out[row.name] = true end
        end
        return out
    end

    local draw, show, doClose   -- (defined below)

    local function stopIdle()
        if type(idleCancel) == "function" then idleCancel() end
        idleCancel = nil
    end

    local function armIdle()
        stopIdle()
        if type(ctx) ~= "table" or type(ctx.sched) ~= "table" or type(ctx.sched.after) ~= "function" then return end
        idleCancel = ctx.sched:after(W.NAME, W.SHOW, function()
            idleCancel = nil
            if mode == "choose" and api.Shown() then doClose() end
        end)
    end

    local function stopCaptureWait()
        if type(captureCancel) == "function" then captureCancel() end
        captureCancel = nil
    end

    -- One entry joins the list if it passes upstream's gate; the reads
    -- that are missing answer "not known" and gate as documented above.
    local function collect(name, id)
        for _, e in ipairs(entries) do if e.name == name then return end end
        local passive = false
        if type(id) == "number" then
            local p = ask("spellPassive", id)
            if p == true then passive = true end
        end
        local keys = ask("bindingKeys", "SPELL " .. name)
        local key
        if type(keys) == "table" then key = text(keys[1]) end
        local muted = mutedSet()[name] == true
        local enabled = ctx.settings:get(W.SETTING) == true
        if not W.ShouldAskNew(name, passive, key, muted, enabled) then return end
        local bars = ask("actionSpells")
        local slot
        if type(bars) == "table" then slot = bars[name] end
        local entry = { id = id, name = name, slot = slot, icon = nil }
        if type(id) == "number" then entry.icon = ask("spellTexture", id) end
        entries[#entries + 1] = entry
        if selected == nil then selected = entry end
    end

    local function offer(name, id)
        if #entries >= W.ROWS then
            for _, q in ipairs(queue) do if q.name == name then return end end
            queue[#queue + 1] = { name = name, id = id }
            return
        end
        collect(name, id)
    end

    show = function()
        if #entries == 0 and #queue == 0 then return end
        if inCombat() then pendingShow = true return end
        pendingShow = false
        while #entries < W.ROWS and #queue > 0 do
            local q = table.remove(queue, 1)
            collect(q.name, q.id)
        end
        if #entries == 0 then return end
        draw()
        armIdle()
    end

    local function persistKnown()
        if type(ctx) == "table" and type(ctx.store) == "table" and type(known) == "table" then
            pcall(ctx.store.set, ctx.store, "char", W.KNOWN_PATH, known)
        end
    end

    local function check()
        checkPending = false
        local pendingNow = pendingNames
        pendingNames = {}
        local book = bookNames()
        if book == nil then
            -- The book cannot be read: the learn events themselves
            -- decide against the last snapshot, when there is one.
            if known ~= nil then
                local any = false
                for name, spell in pairs(pendingNow) do
                    if known[name] == nil then
                        known[name] = true
                        offer(name, spell.id)
                        any = true
                    end
                end
                if any then show() end
            end
            return
        end
        if known == nil then
            -- The first look ever: seed the snapshot, offer nothing
            -- (upstream's first-look rule).
            known = book
            persistKnown()
            return
        end
        local fresh = W.NewNames(known, book)
        local offered = {}
        for _, name in ipairs(fresh) do offered[name] = true end
        -- A learned name the book read somehow missed still counts,
        -- when the snapshot says it is new.
        for name, spell in pairs(pendingNow) do
            if known[name] == nil and not offered[name] then
                fresh[#fresh + 1] = name
                offered[name] = true
            end
        end
        known = book
        for name in pairs(pendingNow) do known[name] = true end
        persistKnown()
        table.sort(fresh)
        for _, name in ipairs(fresh) do
            local id
            if pendingNow[name] then id = pendingNow[name].id end
            if type(id) ~= "number" then id = ask("spellId", name) end
            offer(name, id)
        end
        if #fresh > 0 then show() end
    end

    local function learned(spell)
        if type(spell) == "table" and text(spell.name) then
            pendingNames[spell.name] = spell
        end
        if checkPending then return end
        checkPending = true
        if type(ctx.sched) == "table" and type(ctx.sched.after) == "function" then
            -- A second after the change, as upstream: the game may put
            -- the spell on a bar by itself first.
            ctx.sched:after(W.NAME, 1, function()
                local ok, err = pcall(check)
                if not ok then problem("check", err) end
            end)
        else
            local ok, err = pcall(check)
            if not ok then problem("check", err) end
        end
    end

    -- ------------------------------------------------------------ acts

    local function placeOne(e)
        if type(e) ~= "table" or e.slot or e.key or e.skipped then return true end
        if inCombat() then
            status = W.STATUS_COMBAT_PLACE
            return false
        end
        local slot, why = ask("placeBarSpell", e.id)
        if type(slot) == "number" then
            e.slot = slot
            status = string.format(W.STATUS_PLACED, e.name, W.SlotName(slot))
            return true
        end
        if why == "full" then
            status = W.STATUS_FULL
        elseif why == "combat" then
            status = W.STATUS_COMBAT_PLACE
        else
            status = W.STATUS_PLACE_FAILED
        end
        return false
    end

    local acts = {}

    function acts.select(e)
        selected = e
        armIdle()
        draw()
    end

    function acts.bar()
        placeOne(selected)
        armIdle()
        draw()
    end

    function acts.placeAll()
        local placed = 0
        local why
        for _, e in ipairs(W.Placeable(entries)) do
            local before = status
            local ok = placeOne(e)
            if ok then
                placed = placed + 1
            else
                why = status
                break
            end
            status = before
        end
        local line = ""
        if placed > 0 then
            if placed == 1 then
                line = "1 spell placed on your bars."
            else
                line = string.format("%d spells placed on your bars.", placed)
            end
        end
        if why then
            if line ~= "" then line = line .. " " end
            line = line .. why
        end
        if line ~= "" then status = line end
        armIdle()
        draw()
    end

    function acts.key()
        local e = selected
        if type(e) ~= "table" or e.key or e.skipped then return end
        if inCombat() then
            status = W.STATUS_COMBAT_BIND
            draw()
            return
        end
        local h = ask("keyCapture")
        if type(h) ~= "table" or type(h.start) ~= "function" then return end
        captureH = h
        mode = "capture"
        status = string.format(W.STATUS_CAPTURE, e.name)
        draw()
        local started = pcall(h.start, status, function(chord)
            stopCaptureWait()
            if type(chord) ~= "string" or chord == "" then
                mode = "choose"
                status = W.STATUS_NO_CHANGE
                draw()
                return
            end
            pending = { key = chord, entry = e }
            mode = "confirm"
            local action = ask("bindingAction", chord)
            local nowText, moves = W.KeyNow(action)
            local line = string.format("Bind %s to %s?", chord, e.name)
            if nowText ~= "" then
                local suffix = ""
                if moves then suffix = "  (it moves you!)" end
                line = line .. string.format("\n%s does now: %s%s", chord, nowText, suffix)
            else
                line = line .. "\n(that key isn't used yet)"
            end
            status = line
            draw()
        end, function()
            stopCaptureWait()
            mode = "choose"
            status = W.STATUS_CANCELLED
            draw()
        end)
        if not started then
            mode = "choose"
            return
        end
        stopCaptureWait()
        if type(ctx.sched) == "table" and type(ctx.sched.after) == "function" then
            captureCancel = ctx.sched:after(W.NAME, W.CAPTURE_WAIT, function()
                captureCancel = nil
                if mode ~= "capture" then return end
                if captureH and type(captureH.stop) == "function" then pcall(captureH.stop) end
                mode = "choose"
                status = W.STATUS_CAPTURE_NONE
                draw()
            end)
        end
    end

    function acts.yes()
        if type(pending) ~= "table" then
            mode = "choose"
            draw()
            return
        end
        local key, e = pending.key, pending.entry
        pending = nil
        mode = "choose"
        if inCombat() then
            status = W.STATUS_COMBAT_BIND
            draw()
            return
        end
        local client = ctx.client
        local ok, res = pcall(client.setBinding, key, "SPELL " .. e.name)
        if ok and res == true then
            if type(client.saveBindings) == "function" then pcall(client.saveBindings) end
            e.key = key
            status = string.format(W.STATUS_BOUND, key, e.name)
        else
            status = W.STATUS_BIND_FAILED
        end
        armIdle()
        draw()
    end

    function acts.cancel()
        if mode == "capture" and captureH and type(captureH.stop) == "function" then
            pcall(captureH.stop)
        end
        stopCaptureWait()
        pending = nil
        mode = "choose"
        status = W.STATUS_NO_CHANGE
        armIdle()
        draw()
    end

    function acts.skip()
        local e = selected
        if type(e) ~= "table" or e.slot or e.key or e.skipped then return end
        local saved = mutedSet()
        local copy = {}
        for name, on in pairs(saved) do copy[name] = on end
        copy[e.name] = true
        if type(ctx.store) == "table" then pcall(ctx.store.set, ctx.store, "char", W.MUTED_PATH, copy) end
        e.skipped = true
        status = string.format(W.STATUS_SKIPPED, e.name, (k.id or ns.id).title)
        armIdle()
        draw()
    end

    function acts.close()
        doClose()
    end

    function acts.more()
        doClose()
        local hb
        if type(ctx.use) == "function" then hb = ctx.use("hoverBind") end
        if type(hb) == "table" and type(hb.Open) == "function" then pcall(hb.Open) end
    end

    -- ------------------------------------------------------------ draw

    draw = function()
        if type(ctx) ~= "table" then return end
        local client = ctx.client
        if type(client.kitWindow) ~= "function" or type(ns.Kit) ~= "table" then return end
        if #entries == 0 then
            if handle then handle.show(false) end
            return
        end
        local ui = { selected = selected, mode = mode, status = status,
            canPlace = type(client.placeBarSpell) == "function",
            canCapture = type(client.keyCapture) == "function" and type(client.setBinding) == "function" }
        local id = k.id or ns.id
        local tree, why = ns.Kit.Window({ id = W.ID, title = id.title .. ": Flow Spells",
            children = W.Children(entries, ui, acts) })
        if not tree then
            problem("window", why)
            return
        end
        if handle then
            handle.update(tree)
        else
            handle = client.kitWindow(W.ID, tree, {
                name = id.framePrefix .. "SpellsWindow",
                point = tree.point, width = tree.width, height = tree.height,
                onClose = function() doClose() end,
                failed = function(err) problem("draw", err) end,
            })
            if not handle then
                problem("window", "the client could not draw the window")
                return
            end
        end
        handle.show(true)
    end

    doClose = function()
        entries, queue = {}, {}
        selected, pending, status = nil, nil, nil
        mode = "choose"
        pendingShow = false
        stopIdle()
        stopCaptureWait()
        if captureH and type(captureH.stop) == "function" then pcall(captureH.stop) end
        captureH = nil
        if handle then handle.show(false) end
    end

    k:Module({
        name = W.NAME,
        needs = { "client", "store", "settings", "bus", "sched" },
        settings = { {
            key = W.SETTING, scope = "account", type = "bool", default = true,
            label = "New spells: offer to place or bind them",
            help = "When you learn a brand-new spell, a window lists it with where it sits, and lets you "
                .. "put it on your bars, bind a key to it, or say not to ask again. It places and binds "
                .. "only when you click; a key is bound only after you confirm what it does now.",
            group = "combat.spells",
            synonyms = { "new", "spell", "spells", "bars", "bind", "key", "learn" },
        } },
        provides = { Shown = api.Shown, Entries = api.Entries },
        start = function(c)
            ctx = c
            -- The saved snapshot, never a fresh spellbook read (see the
            -- header: other parts count that read). No saved snapshot:
            -- the first check seeds it and offers nothing.
            known = nil
            if type(c.store) == "table" then
                local ok, v = pcall(c.store.get, c.store, "char", W.KNOWN_PATH)
                if ok and type(v) == "table" then
                    known = {}
                    for name in pairs(v) do known[name] = true end
                end
            end
            stopLearned = ask("onSpellLearned", function(spell)
                local ok, err = pcall(learned, spell)
                if not ok then problem("learned", err) end
            end)
            if type(c.client.listen) == "function" then
                stopRegen = c.client.listen("PLAYER_REGEN_ENABLED", function()
                    if pendingShow then
                        local ok, err = pcall(show)
                        if not ok then problem("show", err) end
                    end
                end)
            end
        end,
        stop = function()
            if type(stopLearned) == "function" then stopLearned() end
            stopLearned = nil
            if type(stopRegen) == "function" then stopRegen() end
            stopRegen = nil
            doClose()
            if handle then handle.close() end
            handle = nil
            ctx = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.spellsWindow = W.Declare(ns)
