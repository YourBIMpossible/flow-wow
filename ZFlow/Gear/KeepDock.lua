local _, ns = ...

-- GearKeepDock: FLOW-PARITY C-32 (c) (lead sections 1130, 1132; Flow
-- Modules/Gear/KeepSets.lua b657e6e5 :182-266), the MECHANICS of the "Keep
-- gear for:" strip under the bag window, as Muse's agreed look says
-- (from-muse/MUSE-TO-CLAUDE-C32-C37-LOOKS.md). The drawing is Muse's own
-- file: it reads api.State() and calls api.Click(role, on) from a box.
--
--   state = GearKeepDock.State(o)  pure. o = { on, bag = rect or nil, frame,
--     roles = { role ... }, names = { [role] = name }, choices = saved ticks,
--     switch = gear.keepOffspec, combat }
--     -> { shown = false } or { shown = true, label, place = { l, r, t, b,
--        under = frame }, greyed, readOnly, rows = { { role, name, checked,
--        enabled } ... } }
--     Shown while the setting is on, a bag window is open and the class has
--     two roles or more. Hard against the bag window's bottom edge, its full
--     width, D.HEIGHT tall. Greyed (and read only) while the one switch is
--     off; read only in combat (a click does nothing and says nothing).
--   api = GearKeepDock.Declare(k)
--     api.State()          the state now (the bag window read again)
--     api.Click(role, on)  true when the tick was written, as the Flow
--                          Seller's (UI/SellList.lua SellList.SaveTick)
--     api.Following()      whether the strip's tick runs (r2: only while
--                          the strip shows)
--
-- r2 (lead section 1134): no tick while the bags are shut. The bag window
-- is read when the client says it redrew (client.onBagRedraw, Core/
-- Client.lua's ContainerFrame_Update and combined-bag hooks); once the
-- strip shows, a tick every D.EVERY follows the bags (they move, or close:
-- the game gives no close to hook here) and stops when they are gone. A
-- client with no onBagRedraw never starts it. LEAD NEED: the fake's
-- onBagRedraw keeps no callback; the tests stand in for it.
--
-- The bag window: client.frameRect on the combined bag frame, else the
-- backpack (D.FRAMES, the names Core/Client.lua's bag reads already try;
-- a first guess, to be seen in game). One strip, never one per bag.
-- LEAD NEED: a client anchor that also gives the money line's place and
-- where the Flow Banker tab hangs, so the stacking order (money line,
-- strip, tab) can be kept; until then the strip's place is the frame's
-- bottom edge from frameRect.
-- Role names come from the class pack (GearOffSpec.Roles), in the pack's
-- role order as GearOffSpec sorts it. No secure frame: nothing here is
-- protected, so the strip may show in combat. LOOK ONLY beyond the tick,
-- which is Z-Flow's own saved data.

local D = {}
ns.GearKeepDock = D

D.NAME = "gearKeepDock"
D.SETTING = "gear.keepDock"
D.LABEL = "Keep gear for:"
D.HEIGHT = 20
D.EVERY = 0.2
D.FRAMES = { "ContainerFrameCombinedBags", "ContainerFrame1" }

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function D.State(o)
    if type(o) ~= "table" or o.on ~= true then return { shown = false } end
    local bag = o.bag
    if type(bag) ~= "table" or not finite(bag.l) or not finite(bag.r) or not finite(bag.b) then
        return { shown = false }
    end
    if type(o.roles) ~= "table" or #o.roles < 2 then return { shown = false } end
    local greyed = o.switch == false
    local readOnly = greyed or o.combat ~= false
    local out = {
        shown = true, label = D.LABEL, greyed = greyed, readOnly = readOnly,
        place = { l = bag.l, r = bag.r, t = bag.b, b = bag.b - D.HEIGHT, under = o.frame },
        rows = {},
    }
    local names, choices = o.names, o.choices
    if type(names) ~= "table" then names = {} end
    if type(choices) ~= "table" then choices = {} end
    for _, role in ipairs(o.roles) do
        local name = names[role]
        if type(name) ~= "string" or name == "" then name = role end
        out.rows[#out.rows + 1] = { role = role, name = name, checked = choices[role] == true,
                                    enabled = not readOnly }
    end
    return out
end

local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    local ok, v = pcall(client[read], ...)
    if not ok then return nil end
    return v
end

function D.Declare(k)
    local api = {}
    local ctx = nil

    local function saved(scope, path)
        if not ctx or type(ctx.store) ~= "table" then return nil end
        local ok, v = pcall(ctx.store.get, ctx.store, scope, path)
        if not ok then return nil end
        return v
    end

    local function read()
        if not ctx then return { shown = false } end
        local client = ctx.client
        local O = ns.GearOffSpec
        local o = { on = ctx.settings:get(D.SETTING) == true }
        for _, name in ipairs(D.FRAMES) do
            if o.bag == nil then
                local rect = ask(client, "frameRect", name)
                if type(rect) == "table" then o.bag, o.frame = rect, name end
            end
        end
        if type(O) == "table" and type(O.Roles) == "function" then
            local okR, roles, names = pcall(O.Roles, client, ns.Packs)
            if okR then o.roles, o.names = roles, names end
            o.choices = saved("char", O.KEEP_FOR_PATH)
            o.switch = saved("account", O.PATH)
        end
        -- Combat not known counts as combat: the ticks wait.
        o.combat = ask(client, "inCombat") ~= false
        return D.State(o)
    end

    function api.State()
        return read()
    end

    -- r2: the tick that follows the bags, only while the strip shows.
    local follow = nil
    local function unfollow()
        if follow then follow() end
        follow = nil
    end

    local function step()
        if read().shown ~= true then unfollow() end
    end

    local function look()
        if not ctx then return end
        if read().shown == true and follow == nil and type(ctx.sched) == "table" then
            follow = ctx.sched:every(D.NAME, D.EVERY, step)
        end
    end

    function api.Following()
        return follow ~= nil
    end

    function api.Click(role, on)
        local s = api.State()
        if s.shown ~= true or s.readOnly then return false end
        local found = false
        for _, row in ipairs(s.rows) do
            if row.role == role then found = true end
        end
        local SL = ns.SellList
        if not found or type(SL) ~= "table" or type(SL.SaveTick) ~= "function" then return false end
        SL.SaveTick(ctx.store, role, on == true)
        -- An open Flow Seller lists again, as after the keep word.
        local list = ns.sellList
        if type(list) == "table" and type(list.refresh) == "function" then pcall(list.refresh) end
        api.State()
        return true
    end

    k:Module({
        name = D.NAME,
        needs = { "client", "store", "settings" },
        settings = { {
            key = D.SETTING, scope = "account", type = "bool", default = true,
            label = "Keep-gear ticks under your bags",
            help = "While your bags are open, a strip under them has a tick for each of your roles: "
                .. "a ticked role's gear and sets are kept, never offered for sale.",
            group = "gear", synonyms = { "keep", "bags", "role", "spec", "offspec" },
        } },
        provides = { State = api.State, Click = api.Click, Following = api.Following },
        start = function(c)
            ctx = c
            if type(c.client) == "table" and type(c.client.onBagRedraw) == "function" then
                pcall(c.client.onBagRedraw, look)
            end
        end,
        stop = function()
            unfollow()
            ctx = nil
        end,
    })
    return api
end

ns.gearKeepDock = D.Declare(ns)
