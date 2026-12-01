-- c.gameSettingDefault(name) (F-12, Zen's plan): the game's own default
-- for a setting, as text, or nil when no call answers. Flow b657e6e5
-- Modules/Setup.lua:22 reads GetCVarDefault(name). A read only. No game
-- client is involved; both calls are first guesses not seen on 16001.
-- Red before the code: no c.gameSettingDefault on either client.
local _, ns = ...

return {
    ["c.gameSettingDefault: the text, a number as text, or not known"] = function(t)
        local mk = ns.make.client
        if type(mk({}).gameSettingDefault) ~= "function" then return t.ok(false, "no c.gameSettingDefault") end
        local asked
        local c = mk({ GetCVarDefault = function(name) asked = name; return "1" end })
        t.eq(c.gameSettingDefault("autoLootDefault"), "1")
        t.eq(asked, "autoLootDefault")
        t.eq(mk({ C_CVar = { GetCVarDefault = function() return "0" end } }).gameSettingDefault("x"), "0",
            "the namespaced call first")
        t.eq(mk({ GetCVarDefault = function() return 3 end }).gameSettingDefault("x"), "3")
        t.eq(mk({}).gameSettingDefault("x"), nil, "no such call")
        t.eq(mk({ GetCVarDefault = function() error("no") end }).gameSettingDefault("x"), nil, "raised")
        t.eq(mk({ GetCVarDefault = function() return nil end }).gameSettingDefault("x"), nil, "no answer")
        t.eq(c.gameSettingDefault(""), nil)
        t.eq(c.gameSettingDefault(nil), nil)
    end,

    ["fake client: a setting's default is unknown until set"] = function(t)
        local c = ns.make.fakeClient()
        if type(c.gameSettingDefault) ~= "function" then return t.ok(false, "no c.gameSettingDefault") end
        t.eq(c.gameSettingDefault("x"), nil)
        c.setGameSettingDefault("x", "1")
        t.eq(c.gameSettingDefault("x"), "1")
        c.setGameSettingDefault("x", nil)
        t.eq(c.gameSettingDefault("x"), nil)
    end,
}
