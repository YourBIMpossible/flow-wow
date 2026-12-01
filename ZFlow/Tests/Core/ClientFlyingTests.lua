-- c.flying() (A1-20, Twin's plan): whether the player is flying, for the
-- learned paths (a flown stretch is not a walked one). Flow b657e6e5
-- Modules/Nav/Nav.lua:352 leaves a point out on UnitOnTaxi("player") or
-- IsFlying(). The same shape as c.onTaxi: true / false, or nil when the
-- client will not say. No game client is involved; IsFlying() is a first
-- guess not seen in game on 16001.
-- Red before the code: no c.flying on either client.
local _, ns = ...

return {
    ["c.flying: true, false, or not known"] = function(t)
        if type(ns.make.client({}).flying) ~= "function" then return t.ok(false, "no c.flying") end
        t.eq(ns.make.client({ IsFlying = function() return true end }).flying(), true)
        t.eq(ns.make.client({ IsFlying = function() return false end }).flying(), false)
        t.eq(ns.make.client({}).flying(), nil, "no such call: not known, never false")
        t.eq(ns.make.client({ IsFlying = function() error("no") end }).flying(), nil, "raised")
        t.eq(ns.make.client({ IsFlying = function() return nil end }).flying(), nil, "no answer")
        t.eq(ns.make.client({ IsFlying = function() return 1 end }).flying(), nil, "not a plain yes or no")
    end,

    ["fake client: flying is unknown until set"] = function(t)
        local c = ns.make.fakeClient()
        if type(c.flying) ~= "function" then return t.ok(false, "no c.flying") end
        t.eq(c.flying(), nil)
        c.setFlying(true)
        t.eq(c.flying(), true)
        c.setFlying(false)
        t.eq(c.flying(), false)
        c.setFlying(nil)
        t.eq(c.flying(), nil)
    end,
}
