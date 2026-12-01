local _, ns = ...

-- Lead sections 1031 and 1034 (Plexy's nit): the hop word guards its
-- settings write and its print as the other words do; a client whose print
-- fails or settings that refuse a write break nothing. Not tested in game.

local tests = {}

local function HS() return ns.Nav.MobHopStep end

local function boot()
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    HS().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    return c, k, diag
end

tests["mob hop step word: a print that fails breaks nothing"] = function(t)
    local c, k, diag = boot()
    c.print = function() error("no chat frame") end
    local ok, err = pcall(diag.commands[HS().WORD], "off")
    t.eq(ok, true, tostring(err))
    t.eq(k.settings:get(HS().SETTING), false, "the switch still took")
end

tests["mob hop step word: a settings write that fails breaks nothing and still says the state"] = function(t)
    local c, k, diag = boot()
    local real = k.settings.set
    k.settings.set = function() error("refused") end
    c.printed = {}
    local ok, err = pcall(diag.commands[HS().WORD], "off")
    k.settings.set = real
    t.eq(ok, true, tostring(err))
    t.ok(c.printed[1] ~= nil and c.printed[1]:find("on", 1, true) ~= nil, "says it is still on: " .. tostring(c.printed[1]))
end

return tests
