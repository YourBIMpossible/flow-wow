-- Tests for Rotation/Cooldowns.lua (button spec Step 2, §624): the
-- Cooldowns display — one small face per spell the rotation offers
-- that is on its own cooldown, the dark sweep and the seconds, in
-- Separate mode standing in its own place with its own grip, in
-- Combined mode one face on the Flow button's right. Over the fake
-- client; the driver is stood in for by a module of its name that
-- declares its rows, and views are handed in on its bus event.
-- Fails before the module: ns.Cooldowns is absent.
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

tests["cooldowns: a spell on its own cooldown gets a face, a sweep and its seconds"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    t.eq(#c.cooldownFaces, 1, "one face made")
    local face = c.cooldownFaces[1]
    t.eq(face.shown, true)
    t.eq(face.sweep, { kind = "spell", id = SMITE })
    t.eq(face.seconds, "30")
    t.eq(face.texture, "tex:Smite")
    t.eq(face.point, CD.DEFAULT_POINT, "the group stands at its default place")
    t.eq(face.size, CD.SIZE)
    t.eq(face.name, ns.id.framePrefix .. CD.FACE_NAME, "the face's name is built from the frame prefix, like the buttons'")
    t.eq(face.label, "Cooldowns", "lead section 408: the group says what it is under its first face")
    t.eq(face.labelDim, false, "lit while something cools")
end

tests["cooldowns: ready, global-only and unread spells get no face; the group shows nothing"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    offer(c, k)
    for i = 1, #c.cooldownFaces do
        t.eq(c.cooldownFaces[i].shown, false,
            "nothing on cooldown: no face stands, not even an empty one with the label (owner fault 21)")
        t.eq(c.cooldownFaces[i].sweep, nil)
    end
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

tests["cooldowns: a known spell outside the plan on a long cooldown gets a face"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(FORT, true); c.setSpellCooldownLeft(FORT, 240)
    local v = view()
    v.snapshot = { spells = { ["Power Word: Fortitude"] = { known = true } } }
    k.bus:emit(D.EVENT, v)
    c.advance(2, 20)
    t.eq(#c.cooldownFaces, 1, "one face made")
    local face = c.cooldownFaces[1]
    t.eq(face.shown, true, "the face stands (owner fault 21: Divine Protection at 4 min showed nothing)")
    t.eq(face.sweep, { kind = "spell", id = FORT })
    t.eq(face.seconds, "4m")
    t.eq(face.texture, "tex:Power Word: Fortitude")
    t.eq(face.labelDim, false, "lit while something cools")
end

tests["cooldowns: faces stand soonest first, in a row from the group's place"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    c.setSpellCooldown(RENEW, true); c.setSpellCooldownLeft(RENEW, 5)
    offer(c, k)
    t.eq(#c.cooldownFaces, 2)
    t.eq(c.cooldownFaces[1].sweep, { kind = "spell", id = RENEW }, "Renew (5s) stands first")
    t.eq(c.cooldownFaces[1].seconds, "5.0")
    t.eq(c.cooldownFaces[2].sweep, { kind = "spell", id = SMITE })
    local p = CD.DEFAULT_POINT
    t.eq(c.cooldownFaces[2].point, { p[1], p[2], p[3] + CD.SIZE + CD.GAP, p[4] }, "the next face one face and a gap to the right")
end

tests["cooldowns: an item on cooldown gets the sweep and no seconds"] = function(t)
    if not has(t) then return end
    local c, k = boot()
    c.setItemCooldown(1234, 45)
    k.bus:emit(D.EVENT, { pack = true, attrs = { ok = true, button = {
        { attr = "type", value = "item" }, { attr = "item", value = "item:1234" },
    } } })
    c.advance(2, 20)
    t.eq(#c.cooldownFaces, 1)
    t.eq(c.cooldownFaces[1].sweep, { kind = "item", id = 1234 })
    t.eq(c.cooldownFaces[1].seconds, nil, "items are never given seconds")
end

tests["cooldowns: the group stands where it was saved"] = function(t)
    if not has(t) then return end
    local saved = { layout = { cooldowns = { frame = { "TOPLEFT", "TOPLEFT", 40, -40 } } } }
    local c, k = boot({ account = saved })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    t.eq(c.cooldownFaces[1].point, { "TOPLEFT", "TOPLEFT", 40, -40 },
        "the saved point is honoured when the group stands (an idle group places nothing: fault 21)")
end

tests["cooldowns combined: one big face on the Flow button's right, the soonest spell"] = function(t)
    if not has(t) then return end
    local flowName = ns.id.framePrefix .. "FlowButton"
    local c, k = boot({ mode = "combined", before = function(cc)
        cc.setFrameRect(flowName, { left = 400, bottom = 200, width = 52, height = 52 })
    end })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    c.setSpellCooldown(RENEW, true); c.setSpellCooldownLeft(RENEW, 5)
    offer(c, k)
    local big
    for i = 1, #c.cooldownFaces do
        if c.cooldownFaces[i].size == CD.COMBINED_SIZE then big = c.cooldownFaces[i] end
    end
    t.ok(big ~= nil, "the combined face was made at the Flow button's size")
    if big then
        t.eq(big.shown, true)
        t.eq(big.sweep, { kind = "spell", id = RENEW }, "the soonest spell only")
        t.eq(big.seconds, "5.0")
        t.ok(big.anchor ~= nil and big.anchor.to == flowName, "anchored to the Flow button")
    end
end

tests["cooldowns combined: nothing on cooldown, no face stands"] = function(t)
    if not has(t) then return end
    local flowName = ns.id.framePrefix .. "FlowButton"
    local c, k = boot({ mode = "combined", before = function(cc)
        cc.setFrameRect(flowName, { left = 400, bottom = 200, width = 52, height = 52 })
    end })
    offer(c, k)
    for i = 1, #c.cooldownFaces do
        t.eq(c.cooldownFaces[i].shown, false,
            "combined and idle: the big face does not stand empty either (owner fault 21)")
    end
end

tests["cooldowns combined: no Flow frame to anchor to, no face; the frame there, the face stands"] = function(t)
    if not has(t) then return end
    local flowName = ns.id.framePrefix .. "FlowButton"
    local c, k = boot({ mode = "combined" })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    local big
    for i = 1, #c.cooldownFaces do
        if c.cooldownFaces[i].size == CD.COMBINED_SIZE then big = c.cooldownFaces[i] end
    end
    t.ok(big ~= nil, "the combined face was made")
    if big then t.eq(big.shown, false, "no frame by that name: the anchor is refused and the face stays hidden") end
    c.setFrameRect(flowName, { left = 400, bottom = 200, width = 52, height = 52 })
    c.advance(2, 20)
    if big then
        t.eq(big.shown, true, "the frame there: the face stands on the next tick")
        t.eq(big.sweep, { kind = "spell", id = SMITE })
        t.ok(big.anchor ~= nil and big.anchor.to == flowName, "anchored to the Flow button")
    end
end

tests["cooldowns grip: the move grip stands visible, not hover-only"] = function(t)
    if not has(t) then return end
    if type(ns.MoveHandle) ~= "table" or type(ns.MoveHandle.Attach) ~= "function" then
        t.ok(false, "ns.MoveHandle.Attach is there to be given the grip spec")
        return
    end
    local captured = nil
    local orig = ns.MoveHandle.Attach
    ns.MoveHandle.Attach = function(k, client, spec)
        captured = spec
        return {}
    end
    local c, k = boot()
    offer(c, k)
    ns.MoveHandle.Attach = orig
    t.ok(captured ~= nil, "a grip is attached to the group")
    if captured ~= nil then
        t.eq(captured.target, ns.id.framePrefix .. CD.FACE_NAME, "the grip moves the group's first face")
        t.eq(captured.quiet, nil, "the grip is not quiet: its bar stands drawn, so the group can be found without hovering it")
    end
end

tests["cooldowns place: an unchanged group point is not placed again; a changed one is"] = function(t)
    if not has(t) then return end
    local places = 0
    local c, k = boot({ before = function(cc)
        local origFace = cc.cooldownFace
        cc.cooldownFace = function(spec)
            local h = origFace(spec)
            if h ~= nil and type(spec) == "table" and spec.name == ns.id.framePrefix .. CD.FACE_NAME then
                local origPlace = h.place
                h.place = function(point)
                    places = places + 1
                    origPlace(point)
                end
            end
            return h
        end
    end })
    c.setSpellCooldown(SMITE, true); c.setSpellCooldownLeft(SMITE, 30)
    offer(c, k)
    local afterFirst = places
    t.eq(afterFirst, 1, "the group is placed once when it first stands")
    c.advance(3, 20)
    t.eq(places, afterFirst, "ticks at the same point do not place it again")
    k.settings:set(CD.SETTING, { "TOPLEFT", "TOPLEFT", 40, -40 })
    c.advance(3, 20)
    t.eq(places, afterFirst + 1, "a new saved point is placed, once")
    t.eq(c.cooldownFaces[1].point, { "TOPLEFT", "TOPLEFT", 40, -40 }, "and the group stands at the new point")
end

return tests
