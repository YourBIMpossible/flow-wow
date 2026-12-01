-- The client needs an audit found missing from Core/Client.lua:
-- assistantSpell, bankSlots, casting, forms, onSpellTooltip, itemSpellName,
-- plateIsTarget, unitCreature, screenshot and stateHandler. The real client
-- over a hand-built environment (`env` stands in for the game's globals).
-- No game client is involved; every call named here is a first guess, not
-- seen in game.
local _, ns = ...

local function boom() error("the client refused") end

local function spells(names)
    return { GetSpellInfo = function(id) return { name = names[id] } end }
end

-- A frame as CreateFrame gives it: keeps attributes, refs and scripts.
local function frameEnv(locked)
    local env = { made = {}, drivers = {}, unregistered = {} }
    env.lock = locked == true
    function env.InCombatLockdown() return env.lock end
    function env.CreateFrame(kind, name, parent, template)
        local f = { kind = kind, name = name, parent = parent, template = template, attrs = {}, refs = {} }
        function f.SetAttribute(self, k, v) self.attrs[k] = v end
        function f.GetAttribute(self, k) return self.attrs[k] end
        function f.SetFrameRef(self, k, other) self.refs[k] = other end
        function f.Hide(self) self.hidden = true end
        env.made[#env.made + 1] = f
        return f
    end
    function env.RegisterStateDriver(f, state, cond) env.drivers[#env.drivers + 1] = { f = f, state = state, cond = cond } end
    function env.UnregisterStateDriver(f, state) env.unregistered[#env.unregistered + 1] = { f = f, state = state } end
    env.UIParent = {}
    return env
end

return {
    ["client assistantSpell: the assistant's spell id is named; anything else is nil"] = function(t)
        local env = { C_Spell = spells({ [133] = "Fireball" }) }
        env.C_AssistedCombat = { GetActionSpell = function() return 133 end }
        t.eq(ns.make.client(env).assistantSpell(), "Fireball")
        env.C_AssistedCombat.GetActionSpell = function() return nil end
        t.eq(ns.make.client(env).assistantSpell(), nil)
        env.C_AssistedCombat.GetActionSpell = boom
        t.eq(ns.make.client(env).assistantSpell(), nil)
        t.eq(ns.make.client({}).assistantSpell(), nil, "no such client call")
    end,

    ["client bankSlots: the open bank's stacks with tab and slot; closed or unread is nil"] = function(t)
        local open = true
        local env = { Enum = { BankType = { Character = 0 } } }
        env.BankFrame = { IsShown = function() return open end }
        env.C_Bank = { FetchPurchasedBankTabIDs = function() return { 6 } end }
        local slots = { [2] = { itemID = 4865, stackCount = 3 } }
        env.C_Container = {
            GetContainerNumSlots = function() return 3 end,
            GetContainerItemInfo = function(_, slot) return slots[slot] end,
        }
        t.eq(ns.make.client(env).bankSlots(), { { bag = 6, slot = 2, item = 4865, count = 3 } })
        open = false
        t.eq(ns.make.client(env).bankSlots(), nil, "closed: not known")
        open = true
        slots[1] = "odd"
        t.eq(ns.make.client(env).bankSlots(), nil, "a slot not read: never a short list")
    end,

    ["client casting: a cast's start and end, a channel marked, none is nil"] = function(t)
        local env = {}
        function env.UnitCastingInfo(unit)
            t.eq(unit, "player")
            return "Smelt Copper", "", "icon", 1000, 4000
        end
        t.eq({ ns.make.client(env).casting() }, { 1000, 4000, false })
        env.UnitCastingInfo = function() return nil end
        env.UnitChannelInfo = function() return "Drain Life", "", "icon", 2000, 7000 end
        t.eq({ ns.make.client(env).casting() }, { 2000, 7000, true })
        env.UnitChannelInfo = function() return nil end
        t.eq(ns.make.client(env).casting(), nil)
        t.eq(ns.make.client({ UnitCastingInfo = boom }).casting(), nil)
    end,

    ["fake client casting: none until set, then the real read's three answers"] = function(t)
        local c = ns.make.fakeClient()
        t.eq(c.casting(), nil)
        c.setCasting(1000, 4000, false)
        t.eq({ c.casting() }, { 1000, 4000, false })
        c.setCasting({ startMs = 2000, endMs = 7000, channel = true })
        t.eq({ c.casting() }, { 2000, 7000, true })
        c.setCasting(nil)
        t.eq(c.casting(), nil)
    end,

    ["client forms: each form's index, name and whether it is on"] = function(t)
        local env = { C_Spell = spells({ [5487] = "Bear Form", [768] = "Cat Form" }) }
        env.GetNumShapeshiftForms = function() return 2 end
        local info = { { "i1", false, true, 5487 }, { "i2", true, true, 768 } }
        env.GetShapeshiftFormInfo = function(i) return unpack(info[i]) end
        t.eq(ns.make.client(env).forms(), {
            { index = 1, name = "Bear Form", active = false },
            { index = 2, name = "Cat Form", active = true },
        })
        env.GetNumShapeshiftForms = function() return 0 end
        t.eq(ns.make.client(env).forms(), {}, "no forms")
        env.GetNumShapeshiftForms = function() return 2 end
        info[2] = { "i2", true, true, nil }
        t.eq(ns.make.client(env).forms(), nil, "a form not read: never a short list")
        t.eq(ns.make.client({}).forms(), nil)
    end,

    ["client onSpellTooltip: told the spell's name with an add; cancel stops it"] = function(t)
        local tip = { lines = {} }
        function tip.GetSpell() return "Maul", 6807 end
        function tip.AddLine(self, s, r, g, b) self.lines[#self.lines + 1] = { s, r, g, b } end
        local post
        local env = { GameTooltip = tip, Enum = { TooltipDataType = { Spell = 1 } } }
        env.TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) if kind == 1 then post = fn end end }
        local c = ns.make.client(env)
        local seen = {}
        local cancel = c.onSpellTooltip(function(name, add)
            seen[#seen + 1] = name
            add("keeps Bear Form", 1, 1, 1)
        end)
        t.ok(type(cancel) == "function")
        post(tip)
        t.eq(seen, { "Maul" })
        t.eq(tip.lines, { { "keeps Bear Form", 1, 1, 1 } })
        post({})
        t.eq(#seen, 1, "another tooltip: not told")
        cancel()
        post(tip)
        t.eq(#seen, 1, "cancelled")
    end,

    ["client onSpellTooltip: the script route, once per fill; no route is nil"] = function(t)
        local tip = { lines = {}, hooked = {} }
        function tip.GetSpell() return "Maul" end
        function tip.AddLine(self, s) self.lines[#self.lines + 1] = s end
        function tip.HasScript(_, name) return name == "OnTooltipSetSpell" end
        function tip.HookScript(self, name, fn) self.hooked[name] = fn end
        local c = ns.make.client({ GameTooltip = tip })
        local n = 0
        t.ok(c.onSpellTooltip(function() n = n + 1 end) ~= nil)
        tip.hooked.OnTooltipSetSpell(tip)
        tip.hooked.OnTooltipSetSpell(tip)
        t.eq(n, 1, "twice in one fill: told once")
        tip.hooked.OnTooltipCleared(tip)
        tip.hooked.OnTooltipSetSpell(tip)
        t.eq(n, 2)
        t.eq(ns.make.client({}).onSpellTooltip(function() end), nil)
    end,

    ["client itemSpellName: the use spell's name, C_Item first; none is nil"] = function(t)
        local env = { GetItemSpell = function() return "old" end }
        env.C_Item = { GetItemSpell = function(item) if item == 5206 then return "Bogling Root", 6700 end end }
        local c = ns.make.client(env)
        t.eq(c.itemSpellName(5206), "Bogling Root")
        t.eq(c.itemSpellName(2318), nil)
        t.eq(c.itemSpellName(nil), nil)
        t.eq(ns.make.client({ GetItemSpell = function() return "Restore Mana" end }).itemSpellName(1), "Restore Mana")
        t.eq(ns.make.client({ GetItemSpell = boom }).itemSpellName(1), nil)
    end,

    ["client plateIsTarget: UnitIsUnit against the target; unknown is nil"] = function(t)
        local env = { UnitIsUnit = function(unit, other) return unit == "nameplate3" and other == "target" end }
        local c = ns.make.client(env)
        t.eq(c.plateIsTarget("nameplate3"), true)
        t.eq(c.plateIsTarget("nameplate4"), false)
        t.eq(c.plateIsTarget(nil), nil)
        t.eq(ns.make.client({ UnitIsUnit = boom }).plateIsTarget("nameplate1"), nil)
        t.eq(ns.make.client({}).plateIsTarget("nameplate1"), nil)
    end,

    ["client plateName and plateDead: a plate unit's name and death; unread is nil"] = function(t)
        local env = {
            UnitName = function(unit) if unit == "nameplate3" then return "Mottled Boar", nil end return nil end,
            UnitIsDead = function(unit) return unit == "nameplate4" end,
        }
        local c = ns.make.client(env)
        t.eq(c.plateName("nameplate3"), "Mottled Boar")
        t.eq(c.plateName("nameplate4"), nil)
        t.eq(c.plateName("target"), nil, "only a nameplate unit")
        t.eq(c.plateName(nil), nil)
        t.eq(c.plateDead("nameplate4"), true)
        t.eq(c.plateDead("nameplate3"), false)
        t.eq(c.plateDead("target"), nil)
        t.eq(ns.make.client({ UnitName = boom, UnitIsDead = boom }).plateName("nameplate1"), nil)
        t.eq(ns.make.client({ UnitName = boom, UnitIsDead = boom }).plateDead("nameplate1"), nil)
        t.eq(ns.make.client({}).plateName("nameplate1"), nil)
        t.eq(ns.make.client({}).plateDead("nameplate1"), nil)
        local f = ns.make.fakeClient()
        t.eq(f.plateName("nameplate1"), nil)
        t.eq(f.plateDead("nameplate1"), false)
        f.setPlateName("nameplate1", "Mottled Boar")
        f.setPlateDead("nameplate1", true)
        t.eq(f.plateName("nameplate1"), "Mottled Boar")
        t.eq(f.plateDead("nameplate1"), true)
        f.setPlateDead("nameplate1", nil)
        t.eq(f.plateDead("nameplate1"), nil, "set to not known")
        f.setPlateName("target", "Mottled Boar")
        f.setPlateDead("target", true)
        t.eq(f.plateName("target"), nil, "the fake keeps the real client's unit filter")
        t.eq(f.plateDead("target"), nil)
    end,

    ["client unitCreature: the npc id of any unit; a player or unread is nil"] = function(t)
        local guids = { mouseover = "Creature-0-4444-0-55-299-00001A2B3C", target = "Player-4444-0ABCDEF" }
        local c = ns.make.client({ UnitGUID = function(unit) return guids[unit] end })
        t.eq(c.unitCreature("mouseover"), 299)
        t.eq(c.unitCreature("target"), nil)
        t.eq(c.unitCreature("focus"), nil)
        t.eq(ns.make.client({ UnitGUID = boom }).unitCreature("mouseover"), nil)
    end,

    ["client screenshot: true when the call ran, false without one"] = function(t)
        local n = 0
        t.eq(ns.make.client({ Screenshot = function() n = n + 1 end }).screenshot(), true)
        t.eq(n, 1)
        t.eq(ns.make.client({}).screenshot(), false)
        t.eq(ns.make.client({ Screenshot = boom }).screenshot(), false)
    end,

    ["client stateHandler: a state frame with the key ref, attributes, driver and code"] = function(t)
        local env = frameEnv(false)
        local c = ns.make.client(env)
        local button = c.secureButton({ name = "Key" })
        local h = c.stateHandler({ name = "Forms", button = button, state = "form" })
        t.ok(type(h) == "table")
        local f = env.made[2]
        t.eq(f.template, "SecureHandlerStateTemplate")
        t.eq(f.name, "Forms")
        t.eq(h.setAttribute("form-1", "Maul"), true)
        t.eq(f.attrs["form-1"], "Maul")
        t.ok(f.refs.key == env.made[1], "the key ref is the button's frame")
        t.eq(h.snippet("return 1"), true)
        t.eq(f.attrs["_onstate-form"], "return 1")
        t.eq(h.driver("[form:1] 1; 0"), true)
        t.eq(#env.unregistered, 0, "nothing registered before")
        t.eq(h.driver("[form:2] 2; 0"), true)
        t.eq(#env.unregistered, 1, "the old driver is taken off first")
        t.eq(env.drivers[2].cond, "[form:2] 2; 0")
    end,

    ["client stateHandler: in a fight every call is refused and nothing is touched"] = function(t)
        local env = frameEnv(false)
        local c = ns.make.client(env)
        local button = c.secureButton({ name = "Key" })
        env.lock = true
        local h = c.stateHandler({ name = "Forms", button = button, state = "form" })
        t.ok(type(h) == "table")
        local f = env.made[2]
        t.eq({ h.setAttribute("a", 1) }, { false, "lockdown" })
        t.eq({ h.driver("x") }, { false, "lockdown" })
        t.eq({ h.snippet("x") }, { false, "lockdown" })
        t.eq(f.attrs, {})
        t.eq(f.refs, {})
        t.eq(#env.drivers, 0)
        env.lock = nil
        t.eq({ h.setAttribute("a", 1) }, { false, "lockdown" }, "not a plain false: still locked")
    end,

    ["client stateHandler: not one of our buttons, or no state, is nil"] = function(t)
        local env = frameEnv(false)
        local c = ns.make.client(env)
        t.eq(c.stateHandler({ name = "x", button = {}, state = "form" }), nil)
        t.eq(c.stateHandler({ name = "x", button = c.secureButton({}) }), nil)
        t.eq(c.stateHandler(nil), nil)
    end,
}
