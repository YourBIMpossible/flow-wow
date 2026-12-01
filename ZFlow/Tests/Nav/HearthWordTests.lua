local _, ns = ...

-- A1-33 part (4): "<slash> hearth on|off" switches the arrow's offer of an
-- inn to set the hearthstone at (Nav/HearthAdvice.lua Step, B-34), as Flow's
-- "hearth" word (Flow d78839f7 Modules/Hearth.lua:72) switches its hearth stops. on and
-- off set it and say the new state; the bare word says the state. The words
-- are ours. Fails before: there is no hearth word. Fake client; not tested
-- in game.

local tests = {}

local function H() return ns.Nav.HearthAdvice end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    H().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.printed = {}
    return c, k, diag
end

local function word(diag) return diag.commands[H().WORD] end

tests["hearth word: off sets the setting and says so"] = function(t)
    local c, k, diag = boot()
    t.eq(type(word(diag)), "function", "the hearth word is there")
    if type(word(diag)) ~= "function" then return end
    word(diag)("off")
    t.eq(k.settings:get(H().SETTING), false)
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": off", 1, true) ~= nil, tostring(c.printed[1]))
end

tests["hearth word: on sets it back and says so"] = function(t)
    local c, k, diag = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no hearth word"); return end
    word(diag)("off"); c.printed = {}
    word(diag)("On")
    t.eq(k.settings:get(H().SETTING), true)
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": on", 1, true) ~= nil, tostring(c.printed[1]))
end

tests["hearth word: bare says the state and changes nothing"] = function(t)
    local c, k, diag = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no hearth word"); return end
    word(diag)("")
    t.eq(k.settings:get(H().SETTING), true, "on as made")
    t.ok(c.printed[1] ~= nil and c.printed[1]:find(": on", 1, true) ~= nil, tostring(c.printed[1]))
    t.ok(c.printed[1]:find("hearth on|off", 1, true) ~= nil, "names the word")
end

tests["hearth word: off, the arrow is offered no inn"] = function(t)
    local _, k, diag = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no hearth word"); return end
    word(diag)("off")
    t.eq(k.use("hearthAdvice").Step(), nil)
end

tests["hearth word: a help line"] = function(t)
    local _, _, diag = boot()
    t.eq(type(H().HELP), "string")
    t.eq(diag.help[H().WORD], H().HELP)
    t.ok(type(H().HELP) == "string" and H().HELP:find("hearth on|off", 1, true) ~= nil, tostring(H().HELP))
end

tests["hearth word: the words are ours, not Flow's"] = function(t)
    local c, _, diag = boot()
    if type(word(diag)) ~= "function" then t.ok(false, "no hearth word"); return end
    word(diag)("off"); word(diag)("")
    local all = table.concat(c.printed, "\n") .. "\n" .. tostring(H().HELP) .. "\n" .. tostring(H().LABEL)
    t.eq(all:find("hearthstone stops on the route", 1, true), nil, all)
    t.eq(all:find("Route stops", 1, true), nil, all)
end

-- Zen's nit (a): before start the word says a line, as C-10's NOT_READY.
tests["hearth word: before start it says it is not ready, and sets nothing"] = function(t)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    H().Declare(k, diag)
    c.printed = {}
    t.eq(type(H().NOT_READY), "string", "a not-ready line")
    word(diag)("off")
    t.eq(c.printed, { ns.id.title .. ": " .. tostring(H().NOT_READY) })
end


-- Lead section 1060: the player may be mounted, so the cue says "by land".
tests["hearth advice: the cue says by land, not on foot"] = function(t)
    t.eq(string.format(H().CUE, 5), "Saves about 5 min by land")
end

return tests
