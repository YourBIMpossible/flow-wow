-- FLOW-PARITY A1-10 "Along the way" (lead sections 1158, 1159; Flow b657e6e5
-- Modules/Nav/Nav.lua:664-674 alongGoals, :4127-4130 the drawer's list,
-- Modules/Crafting/SkillPlan.lua:1976-1983): the details drawer lists what
-- the profession plan is short of, from plateQuests' Along() (UI/PlateQuests.lua
-- PQ.Along), as StepDetail opts.along. Opened the way the player opens it:
-- the quest arrow's left click (M.ArrowDrawer, the hook UI/Arrow.lua calls)
-- on the real card. Whole add-on kernel on a fake client; a stand-in
-- plateQuests module; made-up stops and items. Not tested in game.
-- Red before the code: the drawer never asks plateQuests, so no along rows.
local _, ns = ...
local tests = {}

local M = ns.StepCard
local ID = "stepCard"

local function step(over)
    local s = {
        label = "Red Silk Bandanas", title = "Scout Riell's bandanas",
        quest = 101, place = { map = 1436, x = 0.42, y = 0.71 }, kind = "trip",
    }
    for key, v in pairs(over or {}) do s[key] = v end
    return s
end

local ROW1 = "Loot Linen Cloth for tailoring as you go (3/10)"
local ROW2 = "Loot Copper Ore for mining as you go (0/5)"

-- along: what the stand-in Along() returns, a function that raises, or nil
-- for no plateQuests module at all.
local function boot(view, along)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1920, 1080)
    c.setQuestLog({})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local route = { First = function() end, View = function() return view end }
    k:Module({ name = "tripRoute", provides = route, start = function() end })
    if along ~= nil then
        local fn = along
        if type(along) ~= "function" then fn = function() return along end end
        k:Module({ name = "plateQuests", provides = { Along = fn }, start = function() end })
    end
    local api = M.Declare(k, ns.diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return c, M.ArrowDrawer(route, api)
end

local function keepTree(c)
    local last
    local real = c.kitWindow
    c.kitWindow = function(id, tree, extra)
        if id == ID then last = tree end
        local h = real(id, tree, extra)
        if id == ID and type(h) == "table" and type(h.update) == "function" then
            local update = h.update
            h.update = function(now)
                last = now
                return update(now)
            end
        end
        return h
    end
    return function() return last end
end

local function texts(tree)
    local out = {}
    ns.Kit.Each(tree, function(p) if p.text ~= nil then out[#out + 1] = { key = p.key, text = p.text } end end)
    return out
end

local function find(tree, text)
    for _, p in ipairs(texts(tree)) do
        if p.text == text then return p end
    end
    return nil
end

tests["drawer along A1-10: the arrow's left click shows Along the way and each row"] = function(t)
    local view = { stops = { step(), step({ label = "Next", quest = 102 }) } }
    local c, click = boot(view, {
        { text = ROW1, prof = "tailoring", item = 2589, have = 3, need = 10 },
        { text = ROW2, prof = "mining", item = 2770, have = 0, need = 5 },
    })
    local tree = keepTree(c)
    t.eq(click("quest"), true, "the left click opens the drawer")
    local head = find(tree(), ns.Nav.StepDetail.ALONG)
    t.ok(head ~= nil, "Along the way heading")
    local one, two = find(tree(), "  " .. ROW1), find(tree(), "  " .. ROW2)
    t.ok(one ~= nil, "first row")
    t.ok(two ~= nil, "second row")
    t.ok(one ~= nil and two ~= nil and one.key ~= two.key, "each row its own key")
end

tests["drawer along A1-10: nothing short, no module, or Along raising: no along rows"] = function(t)
    local view = { stops = { step(), step({ label = "Next", quest = 102 }) } }
    for name, along in pairs({ empty = {}, raises = function() error("boom") end }) do
        local c, click = boot(view, along)
        local tree = keepTree(c)
        t.eq(click("quest"), true, name .. ": opens")
        t.eq(find(tree(), ns.Nav.StepDetail.ALONG), nil, name .. ": no heading")
        t.ok(find(tree(), ns.Nav.StepDetail.THEN) ~= nil or #texts(tree()) > 0, name .. ": drawer still drawn")
    end
    local c, click = boot(view, nil)
    local tree = keepTree(c)
    t.eq(click("quest"), true, "no module: opens")
    t.eq(find(tree(), ns.Nav.StepDetail.ALONG), nil, "no module: no heading")
end

return tests
