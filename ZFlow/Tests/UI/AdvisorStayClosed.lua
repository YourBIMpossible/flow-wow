local _, ns = ...

-- Fault 16 (owner, 2026-12-01): "The Flow advice button keeps popping up
-- and I don't even want that thing." The panel is the Advisor kit window
-- (UI/Advisor.lua). The player closes it; it must stay closed. Fault 16's
-- fix made a close hold until the player opened the panel on purpose
-- (Advisor.Open) and kept the closed state for the character.
--
-- The owner's direction later the same day (19:42 PST) goes further and
-- subsumes it: the panel never opens on its own at all — it is a
-- sub-option off of the arrow — so closed is where the panel starts,
-- the kept closed state (char Advisor.CLOSED) is retired, and an ask
-- lasts for the session only: a reload never brings the panel back,
-- whether it was left closed or open. The general rule is pinned in
-- Tests/UI/AdvisorArrowOnly.lua; what is kept here is fault 16's own
-- ground in the new contract: once the player has had the panel and
-- closed it, no prompt — new, replaced, removed and added again —
-- reopens it, and the setting off still hides everything and refuses
-- Open.
-- Fake client; not tested in game.

local A = ns.Advisor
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

tests["advice stay: close, then a new prompt: the panel stays closed"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c), false, "a prompt alone never shows it")
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "shown while asked")
    t.eq(c.kitClose(ID), true, "the player closes it")
    t.eq(shown(c), false, "closed")
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "a new prompt does not open a closed panel")
    t.eq(#api.List(), 2, "the prompts are still kept")
end

tests["advice stay: close, remove, add the same id again: stays closed"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    c.kitClose(ID)
    t.eq(shown(c), false, "closed")
    api.Remove("a")
    api.Add("a", "A prompt.", 1)
    t.eq(shown(c), false, "removed and added again is not a reason to open")
    t.eq(#api.List(), 1, "the prompt is back, just not shown")
end

tests["advice stay: the close is not kept any more, and a reload still never shows the panel"] = function(t)
    local _, c, api = start({ char = {}, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    c.kitClose(ID)
    local kept = c.saved(ns.id.charDB)
    local closedKept = nil
    if type(kept.state) == "table" and type(kept.state.advisor) == "table" then
        closedKept = kept.state.advisor.closed
    end
    t.eq(closedKept, nil, "nothing about the close is written to the character's saved data")
    local _, c2 = start({ char = kept, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c2), false, "not shown after a reload, though a prompt is there")
end

tests["advice stay: Open opens a closed panel again"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    c.kitClose(ID)
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "closed, even with a new prompt")
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "opened on purpose")
end

tests["advice stay: an ask is not kept either: a reload starts unasked"] = function(t)
    local _, c, api = start({ char = {}, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "left open")
    local kept = c.saved(ns.id.charDB)
    local _, c2 = start({ char = kept, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c2), false, "not shown after a reload: it was left open, and that is not kept")
end

tests["advice stay: the setting off still hides everything and refuses Open"] = function(t)
    local k, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "shown while asked")
    k.settings:set(A.SETTING, false)
    t.eq(shown(c), false, "hidden at once when turned off")
    local ok, why = api.Open()
    t.eq(ok, false, "Open refused while off")
    t.eq(why, A.OFF)
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "nothing shows while off")
end

return tests
