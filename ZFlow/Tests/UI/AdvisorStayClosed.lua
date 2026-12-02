local _, ns = ...

-- Fault 16 (owner, 2026-12-01): "The Flow advice button keeps popping up
-- and I don't even want that thing." The panel is the Advisor kit window
-- (UI/Advisor.lua). The player closes it; it must stay closed. Before this
-- fix, Advisor.Add set closed = false for any new prompt ("a new prompt
-- opens a window the player closed"), a removed-then-re-added prompt
-- counted as new, and the closed state was never saved, so every login
-- reset it. Now: a close holds until the player opens the panel on
-- purpose (Advisor.Open), and the closed state is kept for the character
-- (char Advisor.CLOSED), the way Advisor.HIDDEN is kept.
-- Fake client; not tested in game.
--
-- Red before the code: a new prompt reopens a closed window, and nothing
-- is written to the character's saved data when the window closes.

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
    t.eq(shown(c), true, "shown while it has a prompt")
    t.eq(c.kitClose(ID), true, "the player closes it")
    t.eq(shown(c), false, "closed")
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "a new prompt does not open a closed panel")
    t.eq(#api.List(), 2, "the prompts are still kept")
end

tests["advice stay: close, remove, add the same id again: stays closed"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    c.kitClose(ID)
    t.eq(shown(c), false, "closed")
    api.Remove("a")
    api.Add("a", "A prompt.", 1)
    t.eq(shown(c), false, "removed and added again is not a reason to open")
    t.eq(#api.List(), 1, "the prompt is back, just not shown")
end

tests["advice stay: closed is kept for the character and holds after a reload"] = function(t)
    local _, c = start({ char = {}, prompts = { { "a", "A prompt.", 1 } } })
    c.kitClose(ID)
    local kept = c.saved(ns.id.charDB)
    local closedKept = nil
    if type(kept.state) == "table" and type(kept.state.advisor) == "table" then
        closedKept = kept.state.advisor.closed
    end
    t.eq(closedKept, true, "the close is in the character's saved data")
    local _, c2 = start({ char = kept, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c2), false, "still closed after a reload, though a prompt is there")
end

tests["advice stay: Open opens a closed panel again"] = function(t)
    local _, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    c.kitClose(ID)
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "closed, even with a new prompt")
    t.eq(api.Open(), true)
    t.eq(shown(c), true, "opened on purpose")
end

tests["advice stay: opening again is kept too: a reload shows the panel"] = function(t)
    local _, c, api = start({ char = {}, prompts = { { "a", "A prompt.", 1 } } })
    c.kitClose(ID)
    t.eq(api.Open(), true)
    local kept = c.saved(ns.id.charDB)
    local closedKept = nil
    if type(kept.state) == "table" and type(kept.state.advisor) == "table" then
        closedKept = kept.state.advisor.closed
    end
    t.ok(closedKept ~= true, "the open cleared the kept close")
    local _, c2 = start({ char = kept, prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c2), true, "shown after a reload: it was left open")
end

tests["advice stay: the setting off still hides everything and refuses Open"] = function(t)
    local k, c, api = start({ prompts = { { "a", "A prompt.", 1 } } })
    t.eq(shown(c), true, "shown")
    k.settings:set(A.SETTING, false)
    t.eq(shown(c), false, "hidden at once when turned off")
    local ok, why = api.Open()
    t.eq(ok, false, "Open refused while off")
    t.eq(why, A.OFF)
    api.Add("b", "Something new.", 2)
    t.eq(shown(c), false, "nothing shows while off")
end

return tests
