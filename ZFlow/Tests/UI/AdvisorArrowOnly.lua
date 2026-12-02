local _, ns = ...

-- Owner direction, 2026-12-01 19:42 PST: "Why does the WoW advice window
-- even pop up? That should be a sub-option off of the arrow. There's no
-- reason for that to be dominant and in your face in every moment of the
-- game." The advice panel never opens on its own: not at login, not when
-- a prompt arrives, not when a stage of the new player's reveal comes in,
-- not after a reload. It opens only when the player asks — the Advice
-- row of the arrow's menu (Show, Flow windows), the minimap menu's
-- advice row, or the "advice" slash word; all three are the one ask,
-- Advisor.Open. Fault 16's stay-closed is part of this now: closed is
-- where the panel starts, not a state the player has to reach.
-- Fake client; not tested in game.
--
-- Red before the code: a prompt at the start shows the panel, a panel
-- left open comes back after a reload, and the arrow menu's Flow
-- windows level has no Advice row.

local A = ns.Advisor
local M = ns.ArrowMenu
local tests = {}

local ID = "Advisor"

-- opts: prompts ({ id, text, priority } added by a module that needs the
-- advisor), char (the character's saved data, for the reload cases).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, opts.char or {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Setting({ key = A.SETTING, scope = "char", type = "bool", default = true, label = "Advisor panel" })
    local api = A.Declare(k)
    k:Module({
        name = "fakePromptSource",
        needs = { A.NAME },
        start = function(ctx)
            local advisor = ctx.use(A.NAME)
            for _, p in ipairs(opts.prompts or {}) do advisor.Add(p[1], p[2], p[3]) end
        end,
    })
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, api
end

local function kit(c)
    if type(c.kitWindows) ~= "function" then return nil end
    return c.kitWindows()[ID]
end

local function shown(c)
    local w = kit(c)
    return w ~= nil and w.shown == true
end

local function lines(c)
    local out = {}
    local w = kit(c)
    for _, p in ipairs(w and w.parts or {}) do
        if p.kind == "line" or p.kind == "card" or p.kind == "fadedLine" then out[#out + 1] = p.text end
    end
    return out
end

tests["advice arrow only: prompts at the start do not open the panel"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c), false, "a prompt is there and the panel stays away")
    t.eq(#api.List(), 1, "the prompt is kept")
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "a prompt arriving does not open it either")
    t.eq(#api.List(), 2, "both kept")
end

tests["advice arrow only: asked, closed, then prompts: it never reopens"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "asked: shown")
    t.eq(c.kitClose(ID), true, "the player closes it")
    t.eq(shown(c), false, "closed")
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "a new prompt does not reopen it")
    api.Remove("a")
    api.Add("a", "A prompt.", 1)
    t.eq(shown(c), false, "removed and added again does not reopen it")
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "asked again: shown")
    t.eq(lines(c), { "Something new.", "A prompt." }, "with everything that was kept")
end

tests["advice arrow only: a panel left open does not come back after a reload"] = function(t)
    local _, c, api = start({ char = {}, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "left open")
    local kept = c.saved(ns.id.charDB)
    local _, c2 = start({ char = kept, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c2), false, "after a reload it stays away until asked")
end

tests["advice arrow only: the plain panel does not open on its own either"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    if type(c.setKitFails) ~= "function" then return t.skip("the fake client cannot refuse kit windows") end
    c.setKitFails(99)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Setting({ key = A.SETTING, scope = "char", type = "bool", default = true, label = "Advisor panel" })
    local api = A.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    local function plain()
        for _, p in ipairs(c.panels) do
            if type(p.spec) == "table" and p.spec.name == ns.id.framePrefix .. "Advisor" then return p end
        end
        return nil
    end
    api.Add("a", "First.", 1)
    local p = plain()
    t.eq(p and p.shown, false, "a prompt: the plain panel stays away")
    t.eq(api.Open(), true)
    t.eq(plain() and plain().shown, true, "asked: shown")
end

-- The arrow menu's row: under Show, in the Flow windows level, with the
-- other windows that open on a click (UI/ArrowMenu.lua M.FlowRow). Its
-- key is "windows.advisor"; choosing it asks for the advisor window
-- ({ flowWindow = "advisor" }), which UI/Arrow.lua answers with the
-- advisor's Open — the same ask as above.
local function adviceRow(state)
    local items = M.Items(state)
    for _, row in ipairs(items) do
        if row.key == "show" and type(row.children) == "table" then
            for _, sub in ipairs(row.children) do
                if sub.key == M.FLOW and type(sub.children) == "table" then
                    for _, w in ipairs(sub.children) do
                        if w.key == "windows.advisor" then return w end
                    end
                end
            end
        end
    end
    return nil
end

tests["advice arrow only: the arrow menu carries the Advice row"] = function(t)
    local row = adviceRow({ windows = { advisor = true } })
    t.ok(row ~= nil, "the row is in the Flow windows level")
    if row == nil then return end
    t.eq(row.text, "Advice", "the plain word")
    t.eq(row.disabled, nil, "offered while the advisor is ready")
    t.eq(M.WindowAction("windows.advisor", { windows = { advisor = true } }), { flowWindow = "advisor" },
        "choosing it asks for the advisor window")
    t.eq(M.Action("windows.advisor", { windows = { advisor = true } }), { flowWindow = "advisor" },
        "the menu's own action agrees")
end

tests["advice arrow only: the Advice row is greyed while the advisor is not ready"] = function(t)
    local row = adviceRow({})
    t.ok(row ~= nil, "the row is still listed, as the other windows are")
    if row == nil then return end
    t.eq(row.disabled, true, "greyed")
    t.eq(M.WindowAction("windows.advisor", { windows = {}, buttons = {} }), nil,
        "and choosing it asks for nothing")
    t.eq(M.Action("windows.advisor", {}), nil)
end

return tests
