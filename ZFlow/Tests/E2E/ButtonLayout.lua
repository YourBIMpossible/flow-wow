-- Tests for Rotation/Cooldowns.lua (button spec Step 2, §624): the
-- Cooldowns readings — the bare seconds (Text), the order (Order),
-- the tracked set (Tracked), the layout reading (ModeOf) — and, since
-- the fault 10 restoration (slice 3), the retirement of the display
-- that stood on them: the standalone group of faces and the combined
-- face are gone, and the sweep and the seconds live on the Flow
-- button's face and on the deck instead. Over the fake client; the
-- driver is stood in for by a module of its name that declares its
-- rows, and views are handed in on its bus event.
local _, ns = ...

local tests = {}

local CD = ns.Cooldowns
local D = ns.RotationDriver

local SMITE, RENEW, FORT = 585, 139, 1243
local IDS = { ["Smite"] = SMITE, ["Renew"] = RENEW, ["Power Word: Fortitude"] = FORT }

local function has(t)
    local ok = type(CD) == "table" and type(CD.Text) == "function" and type(CD.Order) == "function"
        and type(CD.Tracked) == "function" and type(CD.Declare) == "function"
    t.ok(ok, "ns.Cooldowns answers Text, Order, Tracked and Declare")
    return ok
end

-- A view whose plan offers Smite on the plain key and Renew on ctrl.
local function view()
    return { pack = true, snapshot = nil, attrs = { ok = true, button = {
        { attr = "type", value = "spell" }, { attr = "spell", value = "Smite" },
        { attr = "*type-ctrl", value = "spell" }, { attr = "*spell-ctrl", value = "Renew" },
    } } }
end

-- A client stub for the pure reads: spell ids by name, nothing else.
local function stubClient()
    return {
        spellId = function(name) return IDS[name] end,
        class = function() return "PRIEST" end,
    }
end

tests["cooldowns text: the bare seconds, upstream's way"] = function(t)
    if not has(t) then return end
    t.eq(CD.Text(nil), nil)
    t.eq(CD.Text(0), nil)
    t.eq(CD.Text(1.5), nil, "at the threshold nothing is said, so the global cooldown never flashes a number")
    t.eq(CD.Text(4.3), "4.3")
    t.eq(CD.Text(9.9), "9.9")
    t.eq(CD.Text(30), "30")
    t.eq(CD.Text(60), "1m")
    t.eq(CD.Text(61), "2m", "minutes round up")
    t.eq(CD.Text(119), "2m")
end

tests["cooldowns mode: combined only when the setting says so"] = function(t)
    if not has(t) then return end
    t.eq(CD.ModeOf("combined"), "combined")
    t.eq(CD.ModeOf("separate"), "separate")
    t.eq(CD.ModeOf(nil), "separate", "no row yet (Step 1 is another lane's): Separate, the default")
    t.eq(CD.ModeOf("both"), "separate")
end

tests["cooldowns order: soonest ready first, the Flow spell wins a tie"] = function(t)
    if not has(t) then return end
    local rows = CD.Order({
        { kind = "spell", id = 1, left = 30 },
        { kind = "spell", id = 2, left = 5 },
        { kind = "item", id = 3, left = 12 },
    })
    t.eq({ rows[1].id, rows[2].id, rows[3].id }, { 2, 3, 1 })
    local tie = CD.Order({
        { kind = "spell", id = 1, left = 10 },
        { kind = "spell", id = 2, left = 10, first = true },
        { kind = "spell", id = 3, left = 10 },
    })
    t.eq({ tie[1].id, tie[2].id, tie[3].id }, { 2, 1, 3 }, "the Flow button's spell first, then plan order")
end

tests["cooldowns tracked: the plan's spells, once each, the Flow spell first"] = function(t)
    if not has(t) then return end
    local rows = CD.Tracked(stubClient(), view())
    t.eq(#rows, 2)
    t.eq(rows[1], { kind = "spell", id = SMITE, first = true })
    t.eq(rows[2], { kind = "spell", id = RENEW })
    local none = CD.Tracked(stubClient(), { pack = true, attrs = { ok = false, button = {} } })
    t.eq(none, {}, "a view that is not a plan view tracks nothing")
    local itemView = { pack = true, attrs = { ok = true, button = {
        { attr = "type", value = "item" }, { attr = "item", value = "item:1234" },
    } } }
    local items = CD.Tracked(stubClient(), itemView)
    t.eq(items, { { kind = "item", id = 1234, first = true } }, "an item slot reads its number out of item:ID")
end

-- The module on a kernel of its own, the driver stood in for.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    c.setSaved(ns.id.charDB, {})
    c.setClass("PRIEST"); c.setLevel(20); c.setDead(false); c.setCombat(false)
    c.setScreen(1000, 768)
    for name, id in pairs(IDS) do
        c.setSpellId(name, id)
        c.setSpell(id, { known = true, usable = true })
        c.setSpellCooldown(id, false)
        c.setSpellTexture(id, "tex:" .. name)
    end
    if opts.before then opts.before(c) end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Module({ name = D.NAME, settings = {
        { key = D.SETTING, scope = "account", type = "bool", default = false, label = "Rotation", group = "combat" },
        { key = "flowButton.layout", scope = "account", type = "choice", choices = { "separate", "combined" },
          default = "separate", label = "Button layout", group = "combat" },
    } })
    CD.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(D.SETTING, true)
    if opts.mode then k.settings:set("flowButton.layout", opts.mode) end
    c.advance(2, 20)
    return c, k
end

local function offer(c, k)
    k.bus:emit(D.EVENT, view())
    c.advance(2, 20)
end

-- The drawing tests that stood here and below until the fault 10
-- restoration (slice 3) pinned the standalone group and the combined
-- face. Both are retired: the sweep and the seconds live on the Flow
-- button's face and on the deck. What is pinned here now is the
-- standing down itself; the pure readings above (Text, Order,
-- Tracked) stand as they were.
tests["cooldowns retired: a spell on its own cooldown makes no face; nothing stands"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    t.eq(#c.cooldownFaces, 0, "no face is made: the group stands down")
    t.eq(k.problems:count(), 0)
end

tests["cooldowns retired: ready, global-only and unread spells — still nothing stands"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    offer(c, k)
    t.eq(#c.cooldownFaces, 0, "nothing on cooldown and nothing made either")
end

tests["cooldowns tracked: a known spell the plan does not offer is tracked too"] = function(t)
    if not has(t) then return end
    local v = view()
    v.snapshot = { spells = {
        ["Smite"] = { known = true },
        ["Renew"] = { known = true },
        ["Power Word: Fortitude"] = { known = true },
    } }
    local rows = CD.Tracked(stubClient(), v)
    t.eq(#rows, 3, "the plan's two, plus the known spell the plan never offered")
    t.eq(rows[1], { kind = "spell", id = SMITE, first = true }, "the plan's order stands first")
    t.eq(rows[2], { kind = "spell", id = RENEW })
    t.eq(rows[3], { kind = "spell", id = FORT }, "the widened spell follows, once")
    v.snapshot.spells["Power Word: Fortitude"] = { known = false }
    local notKnown = CD.Tracked(stubClient(), v)
    t.eq(#notKnown, 2, "a spell the snapshot does not call known is not tracked: never guessed")
    v.snapshot = nil
    local noSnapshot = CD.Tracked(stubClient(), v)
    t.eq(#noSnapshot, 2, "no snapshot rows: the plan's spells only, as before")
end

tests["cooldowns retired: a known spell outside the plan on a long cooldown makes no face"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(FORT, true); c.setSpellCooldownLeft(FORT, 240)
    local v = view()
    v.snapshot = { spells = { ["Power Word: Fortitude"] = { known = true } } }
    k.bus:emit(D.EVENT, v)
    c.advance(2, 20)
    t.eq(#c.cooldownFaces, 0, "tracked still (the reading above), but no face stands for it here")
end

tests["cooldowns retired: combined mode makes no big face"] = function(t)
    if not has(t) then return end
    local flowName = ns.id.framePrefix .. "FlowButton"
    local c, k = boot({ mode = "combined", before = function(cc)
        cc.setFrameRect(flowName, { left = 400, bottom = 200, width = 52, height = 52 })
    end })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    c.setSpellCooldown(RENEW, true); c.setSpellCooldownLeft(RENEW, 5)
    offer(c, k)
    t.eq(#c.cooldownFaces, 0, "no combined face either")
end

tests["cooldowns retired: an item on cooldown makes no face"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setItemCooldown(1234, 45)
    k.bus:emit(D.EVENT, { pack = true, attrs = { ok = true, button = {
        { attr = "type", value = "item" }, { attr = "item", value = "item:1234" },
    } } })
    c.advance(2, 20)
    t.eq(#c.cooldownFaces, 0)
end

tests["cooldowns retired: a saved place stands nothing, and no grip is attached"] = function(t)
    if not has(t) then return end
    local captured = nil
    local orig = ns.MoveHandle.Attach
    ns.MoveHandle.Attach = function(k, client, spec)
        captured = spec
        return {}
    end
    local saved = { layout = { cooldowns = { frame = { "TOPLEFT", "TOPLEFT", 40, -40 } } } }
    local c, k = boot({ account = saved })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    ns.MoveHandle.Attach = orig
    t.eq(#c.cooldownFaces, 0, "the saved point places nothing: there is no group")
    t.eq(captured, nil, "no grip is attached for a group that is not there")
    t.eq(k.settings:row("cooldowns.place"), nil, "and the place row itself is retired")
end

tests["cooldowns grip: the grip registers through the real attach, not a stub"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    -- No stub this time (the visibility test above replaces
    -- ns.MoveHandle.Attach): the module's own attach runs, and the
    -- fake's c.moveHandle must take the group's first face as a
    -- target, as the real client's does — it finds a frame by its
    -- global name, and the face is a named frame, not a click row.
    -- Red before fix-movestrip: the fake took click-row names only,
    -- so the grip never registered and no test could see it — the
    -- group could not be moved and every test still passed.
    t.ok(c.moveHandles[ns.id.framePrefix .. CD.FACE_NAME] ~= nil,
        "the grip is registered on the group's first face")
end

tests["cooldowns grip: a drag moves the group and the place is kept"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    local drop = { "BOTTOMLEFT", "BOTTOMLEFT", 500, 300 }
    t.eq(c.dragHandle(ns.id.framePrefix .. CD.FACE_NAME, drop), true, "the grip's drag lands")
    t.eq(c.cooldownFaces[1].point, drop, "the group stands where it was let go")
    t.eq(k.settings:get(CD.SETTING), drop, "and the place is kept in the setting")
end

return tests
