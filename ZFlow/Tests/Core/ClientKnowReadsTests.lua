local _, ns = ...
-- The KNOW lane's three client reads (lead section 487) on the real client
-- made over a made-up environment: unspentTalents, actionSpells and
-- talentRanks. Each answers nil ("not known") when its call is absent,
-- raises or is hidden, and reads only. Made-up spells and talents. Not
-- tested in game.
local tests = {}

local function made(env) return ns.make.client(env) end

tests["client know reads: unspent talent points - a count, or not known"] = function(t)
    t.eq(made({}).unspentTalents(), nil, "no call")
    t.eq(made({ UnitCharacterPoints = function() return 3, 0 end }).unspentTalents(), 3)
    t.eq(made({ UnitCharacterPoints = function() return 0 end }).unspentTalents(), 0)
    t.eq(made({ UnitCharacterPoints = function() error("no") end }).unspentTalents(), nil, "raises")
    t.eq(made({ UnitCharacterPoints = function() return "3" end }).unspentTalents(), nil, "not a count")
    t.eq(made({ UnitCharacterPoints = function() return -1 end }).unspentTalents(), nil, "below 0")
    t.eq(made({ UnitCharacterPoints = function() return 3 end,
                issecretvalue = function() return true end }).unspentTalents(), nil, "hidden")
end

local function barEnv(slots, state)
    return {
        HasAction = function(slot)
            if state and state.raise then error("bars not ready") end
            return slots[slot] ~= nil
        end,
        GetActionInfo = function(slot)
            local s = slots[slot]
            if not s then return nil end
            return s[1], s[2]
        end,
        GetSpellInfo = function(id) return ({ [11] = "Test Strike", [12] = "Test Shout", [13] = "Test Form" })[id] end,
    }
end

tests["client know reads: the spells on the bars by name, the lowest slot first"] = function(t)
    t.eq(made({}).actionSpells(), nil, "no calls")
    local env = barEnv({ [2] = { "spell", 11 }, [3] = { "item", 12 }, [40] = { "spell", 11 }, [61] = { "spell", 12 } })
    t.eq(made(env).actionSpells(), { ["Test Strike"] = 2, ["Test Shout"] = 61 })
    t.eq(made(barEnv({})).actionSpells(), {}, "empty bars are known to be empty")
    env.GetNumShapeshiftForms = function() return 1 end
    env.GetShapeshiftFormInfo = function() return "icon", true, true, 13 end
    t.eq(made(env).actionSpells()["Test Form"], 0, "a stance bar spell is slot 0")
end

-- A read that raises is "not known", and the answer comes back once it stops.
tests["client know reads: bars that raise are not known, then read again"] = function(t)
    local state = { raise = true }
    local c = made(barEnv({ [1] = { "spell", 11 } }, state))
    t.eq(c.actionSpells(), nil, "raises: not known, never an empty bar")
    state.raise = false
    t.eq(c.actionSpells(), { ["Test Strike"] = 1 })
    local hid = barEnv({ [1] = { "spell", 11 } })
    hid.issecretvalue = function() return true end
    t.eq(made(hid).actionSpells(), nil, "hidden")
end

-- D-06: c.glowSpellButton on made-up bar buttons. Every frame and texture
-- is a made-up table that counts what was called on it.
local function glowEnv(combat)
    local env = barEnv({ [2] = { "spell", 11 }, [3] = { "spell", 12 }, [62] = { "spell", 11 } })
    local made, state = {}, { combat = combat }
    local function region()
        local r = { shown = true, calls = {} }
        local function note(name) return function(self, ...) self.calls[name] = { ... } end end
        for _, name in ipairs({ "SetPoint", "SetFrameStrata", "SetFrameLevel", "EnableMouse", "SetColorTexture",
                                "SetHeight", "SetWidth", "SetVertexColor", "SetLooping", "SetFromAlpha",
                                "SetToAlpha", "SetDuration" }) do
            r[name] = note(name)
        end
        function r:Show() self.shown = true end
        function r:Hide() self.shown = false end
        function r:Play() self.playing = true end
        function r:Stop() self.playing = false end
        function r:CreateTexture() return region() end
        function r:CreateAnimationGroup()
            self.group = region()
            return self.group
        end
        function r:CreateAnimation() return region() end
        return r
    end
    local function button(slot, shown)
        local b = { action = slot, written = 0 }
        function b:IsVisible() return shown end
        function b:GetFrameStrata() return "MEDIUM" end
        function b:GetFrameLevel() return 4 end
        function b:SetAttribute() self.written = self.written + 1 end
        function b:Click() self.written = self.written + 1 end
        return b
    end
    env.ActionButton2 = button(2, true)
    env.ActionButton3 = button(3, true)
    env.MultiBarRightButton2 = button(62, true)
    env.MultiBarLeftButton1 = button(2, false)
    env.CreateFrame = function(kind, name, parent)
        local f = region()
        f.kind, f.parent = kind, parent
        made[#made + 1] = f
        return f
    end
    env.InCombatLockdown = function() return state.combat end
    return env, made, state
end

tests["client glow: every shown button holding the spell glows; nil puts them away"] = function(t)
    local env, frames = glowEnv(false)
    local c = made(env)
    t.eq(c.glowSpellButton("Test Strike", { 0.2, 0.4, 0.6 }), 2, "two shown buttons; the hidden one is left")
    t.eq(#frames, 2)
    t.eq(frames[1].kind, "Frame")
    t.eq(frames[1].parent, env.ActionButton2)
    t.eq(frames[2].parent, env.MultiBarRightButton2)
    t.eq(frames[1].shown, true)
    t.eq(frames[1].group.playing, true)
    t.eq(frames[1].calls.SetFrameLevel, { 14 })
    t.eq(frames[1].calls.EnableMouse, { false })
    t.eq(c.glowSpellButton(11), 2, "by spell id; the same frames again")
    t.eq(#frames, 2)
    t.eq(c.glowSpellButton("Test Shout"), 1, "another spell: the first glows are put away")
    t.eq(frames[1].shown, false)
    t.eq(frames[3].shown, true)
    t.eq(c.glowSpellButton(nil), true)
    t.eq(frames[3].shown, false)
    t.eq(frames[3].group.playing, false)
    t.eq(c.glowSpellButton("Test Missing"), nil, "on no shown button")
    t.eq(c.glowSpellButton({}), nil, "not a spell")
    t.eq(env.ActionButton2.written + env.ActionButton3.written + env.MultiBarRightButton2.written, 0,
         "no button is written or clicked")
end

tests["client glow: no glow frame is made in combat; one made before still shows"] = function(t)
    local env, frames, state = glowEnv(true)
    local c = made(env)
    t.eq(c.glowSpellButton("Test Strike"), nil, "in combat, none made yet")
    t.eq(#frames, 0)
    state.combat = false
    t.eq(c.glowSpellButton("Test Strike"), 2)
    state.combat = true
    t.eq(c.glowSpellButton(nil), true)
    t.eq(c.glowSpellButton("Test Strike"), 2, "made before the fight: shown in it")
    t.eq(c.glowSpellButton("Test Shout"), nil, "never made: not in combat")
    t.eq(#frames, 2)
    env.InCombatLockdown = nil
    t.eq(c.glowSpellButton("Test Shout"), nil, "combat not known counts as in combat")
end

tests["client glow: no bar call, or no frame call, is nil"] = function(t)
    t.eq(made({}).glowSpellButton("Test Strike"), nil)
    t.eq(made({}).glowSpellButton(nil), true)
    local env = glowEnv(false)
    env.CreateFrame = nil
    t.eq(made(env).glowSpellButton("Test Strike"), nil)
end

tests["fake client glow: a spell on the fake bars glows and is kept; nil clears"] = function(t)
    local c = ns.make.fakeClient()
    t.eq(c.glowSpellButton("Test Strike"), nil, "bars not known")
    c.setActionSpells({ ["Test Strike"] = 2 })
    t.eq(c.glowSpellButton("Test Strike", { 1, 0, 0 }), 1)
    t.eq(c.glowedSpell(), { spell = "Test Strike", colour = { 1, 0, 0 } })
    t.eq(c.glowSpellButton("Test Shout"), nil)
    t.eq(c.glowedSpell(), nil)
    c.glowSpellButton("Test Strike")
    t.eq(c.glowSpellButton(nil), true)
    t.eq(c.glowedSpell(), nil)
end

local function talentEnv(tabs, state)
    return {
        GetNumTalentTabs = function() return #tabs end,
        GetNumTalents = function(tab) return #tabs[tab] end,
        GetTalentInfo = function(tab, i)
            if state and state.raise then error("talents not ready") end
            local row = tabs[tab][i]
            return row[1], "icon", 1, i, row[2], 5
        end,
    }
end

tests["client know reads: the talents the player has, by name"] = function(t)
    t.eq(made({}).talentRanks(), nil, "no calls")
    local tabs = { { { "Test Wrath", 5 }, { "Test Grasp", 0 } }, { { "Test Fury", 2 } } }
    t.eq(made(talentEnv(tabs)).talentRanks(), { ["Test Wrath"] = 5, ["Test Grasp"] = 0, ["Test Fury"] = 2 })
    t.eq(made(talentEnv({})).talentRanks(), nil, "no talent named: not known")
    local state = { raise = true }
    local c = made(talentEnv(tabs, state))
    t.eq(c.talentRanks(), nil, "raises")
    state.raise = false
    t.eq(c.talentRanks()["Test Fury"], 2, "read again once it answers")
end

return tests
