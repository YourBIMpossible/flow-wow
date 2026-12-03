local _, ns = ...

-- Faults 3 fix (owner screenshots 2026-12-01): in SEPARATE layout the
-- fish (a food pick) sat on BOTH buttons and the Flow button's tooltip
-- said it cast the fish. The layout pick was never built into the
-- buttons' picks: FlowButton.refresh took the driver's suggestion
-- whatever it was, and the self button's buff-item pick had no skip, so
-- it picked the same item again. These tests pin the routing at the
-- pure level (FB.Route / FB.ModeOf) and the buff-item skip
-- (BuffItemPick.Pick's third argument).
-- Offline only: not tested in game.

local tests = {}
local FB = ns.FlowButton
local BI = ns.BuffItemPick

tests["button route: the mode is combined only when the setting says combined"] = function(t)
    t.eq(type(FB.ModeOf), "function", "FB.ModeOf exists")
    if type(FB.ModeOf) ~= "function" then return end
    t.eq(FB.ModeOf("combined"), "combined")
    t.eq(FB.ModeOf("separate"), "separate")
    t.eq(FB.ModeOf(nil), "separate", "not read: separate, the default")
    t.eq(FB.ModeOf("anything else"), "separate")
end

tests["button route: separate mode sends a food item pick to the self button"] = function(t)
    t.eq(type(FB.Route), "function", "FB.Route exists")
    if type(FB.Route) ~= "function" then return end
    local hold = { item = "item:123" }
    local flow, self = FB.Route(hold, "food", "separate")
    t.eq(flow, nil, "the food does not land on the Flow button")
    t.eq(self, hold, "it lands on the self button instead")
end

tests["button route: separate mode keeps a gear item pick on the Flow button"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    -- Send-back (lead, on the first cut of this fix): FB.IsSelfPick
    -- answered true for ANY item, so a gear upgrade suggestion left the
    -- Flow button in separate mode and Tests/E2E/KeyActions.lua failed
    -- ("a better item in the bags: the Flow button's tooltip names
    -- it"). Only a food pick moves; an item of any other kind — and an
    -- item whose kind the caller could not read — stays on the Flow
    -- button, where the rotation put it.
    local gear = { item = "item:4321" }
    local flow, self = FB.Route(gear, "item", "separate")
    t.eq(flow, gear, "a gear item stays on the Flow button")
    t.eq(self, nil)
    local flow2, self2 = FB.Route(gear, nil, "separate")
    t.eq(flow2, gear, "an item with no kind read stays on the Flow button")
    t.eq(self2, nil)
    local heal = { item = "item:999" }
    local flow3, self3 = FB.Route(heal, "emergency", "separate")
    t.eq(flow3, heal, "an emergency item stays on the Flow button")
    t.eq(self3, nil)
end

tests["button route: separate mode sends a buff spell to the self button (owner 2026-12-01)"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    -- Owner report 2026-12-01 19:43 PST, superseding the section 305
    -- item 2 reading this test used to pin: his Buffs button stood blank
    -- while the Flow button carried his Blessing of Kings. In separate
    -- mode a buff the rotation suggests for the player is the Buffs
    -- button's, like the food pick; the Flow button holds nothing for
    -- it. (The E2E sets that pinned the old reading are re-pinned in
    -- Tests/E2E/FlowButton.lua and FlowButtonRow.lua.)
    local hold = { spell = "Test Buff", unit = "player" }
    local flow, self = FB.Route(hold, "buff", "separate")
    t.eq(flow, nil, "the buff does not land on the Flow button")
    t.eq(self, hold, "it lands on the self button instead")
    local noUnit = { spell = "Test Buff" }
    local flow2, self2 = FB.Route(noUnit, "buff", "separate")
    t.eq(flow2, nil, "a buff with no unit read is the player's own")
    t.eq(self2, noUnit)
end

tests["button route: separate mode keeps a buff for someone else on the Flow button"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    -- A buff whose unit is another player is not a self buff: the self
    -- button casts on the player only, so the pick stays where the
    -- rotation put it.
    local hold = { spell = "Test Buff", unit = "party1" }
    local flow, self = FB.Route(hold, "buff", "separate")
    t.eq(flow, hold, "a buff for a party member stays on the Flow button")
    t.eq(self, nil)
end

tests["button route: a profession suggestion is not a buff and never routes"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    -- The pick code has no profession kind today (the profession-
    -- proximity suggestion is a separate build's follow-up); if one is
    -- ever named, it is not a buff and must not land on the Buffs
    -- button as one.
    local hold = { spell = "Test Profession", unit = "player" }
    local flow, self = FB.Route(hold, "profession", "separate")
    t.eq(flow, hold, "a profession pick stays on the Flow button")
    t.eq(self, nil)
end

tests["button route: separate mode keeps attack spells on the Flow button"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    local attack = { spell = "Test Strike", unit = "target" }
    local flow, self = FB.Route(attack, "spell", "separate")
    t.eq(flow, attack, "a rotation spell stays on the Flow button")
    t.eq(self, nil)
end

tests["button route: separate mode sends seals, shouts, shields and forms to the self button"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    -- Owner's total rule, restated 2026-12-01 20:04-20:05 PST: ALL buffs
    -- go on the Buffs button. His screenshot showed a seal sitting on
    -- the Flow button while the Buffs button stood blank, its tooltip
    -- explaining that seals, shouts and forms "stay there". That
    -- carve-out (the old N15 reading) is rejected: a seal is a
    -- self-buff. Every name the old carve-out held back, suggested as a
    -- buff for the player, routes like any other buff.
    for _, name in ipairs({ "Seal of the Test", "Battle Shout", "Lightning Shield",
                            "Bear Form", "Dire Bear Form", "Cat Form", "Moonkin Form" }) do
        local hold = { spell = name, unit = "player" }
        local flow, self = FB.Route(hold, "buff", "separate")
        t.eq(flow, nil, name .. " does not land on the Flow button")
        t.eq(self, hold, name .. " lands on the self button")
    end
    -- Hunter's Mark is no player buff: it is put on the target, so it
    -- is not the self button's to hold even under the total rule.
    local mark = { spell = "Hunter's Mark", unit = "target" }
    local flowM, selfM = FB.Route(mark, "buff", "separate")
    t.eq(flowM, mark, "a mark on the target stays on the Flow button")
    t.eq(selfM, nil)
end

tests["button route: the self button's own pick takes a seal in separate mode only"] = function(t)
    if type(FB.SelfPick) ~= "function" then return t.ok(false, "FB.SelfPick exists") end
    -- The button's own pick is the second path that kept seals back:
    -- it passed every seal, shout and form by. In separate mode it
    -- picks them like any other buff rule; in combined mode the old
    -- reading stands (combined is unchanged: the buff function lives
    -- inside the Flow button there).
    local s = { dead = false, inCombat = false, resting = false,
        spells = { ["Seal of the Test"] = { known = true, usable = true, onCooldown = false } } }
    local pack = { lists = { default = { { kind = "buff", spell = "Seal of the Test" } } } }
    local pick = FB.SelfPick(s, pack, nil, "separate")
    t.ok(pick ~= nil and pick.spell == "Seal of the Test", "separate: the seal is picked")
    t.eq(FB.SelfPick(s, pack, nil, "combined"), nil, "combined: unchanged, no seal picked")
    t.eq(FB.SelfPick(s, pack, nil), nil, "no mode read: unchanged, no seal picked")
end

tests["button route: combined mode keeps the buff pick on the Flow button"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    local hold = { item = "item:123" }
    local flow, self = FB.Route(hold, "food", "combined")
    t.eq(flow, hold, "combined: the buff function is inside the Flow button")
    t.eq(self, nil)
    local buff = { spell = "Test Buff", unit = "player" }
    local flow2, self2 = FB.Route(buff, "buff", "combined")
    t.eq(flow2, buff)
    t.eq(self2, nil)
end

tests["button route: nothing suggested routes nothing"] = function(t)
    if type(FB.Route) ~= "function" then return t.ok(false, "FB.Route exists") end
    local flow, self = FB.Route(nil, nil, "separate")
    t.eq(flow, nil)
    t.eq(self, nil)
end

-- The buff-item pick must skip the item the other button already holds:
-- that is how the fish ended up on both faces at once.
local ELIXIR, FLASK = 9204, 9206
local function selfItems()
    return {
        { id = ELIXIR, name = "Elixir of Test Strength", kind = "self", spell = "Test Strength" },
        { id = FLASK, name = "Flask of Test Power", kind = "self", spell = "Test Power" },
    }
end

-- fix-buttons-r5 (White's batch 19/20 send-back; owner screenshot
-- 2026-12-01 20:45 PST): the gathering tracking step is a spell
-- suggestion of kind "buff" on the player — the same shape as a buff
-- spell — but it is not a buff. Routed like one, it stood on the self
-- button while the rotation icon showed it too, and it passed by
-- G.Self's skip, the guard that keeps the offer single. FB.TrackPick
-- reads the hold against the Gather module's own step on the same
-- snapshot, so refresh can leave the step on the Flow button.
local GATHER_SNAP = { inCombat = false, gatherOn = true, professions = { Mining = true },
    trackKnown = { ["Find Minerals"] = true }, tracking = { ["Find Minerals"] = false },
    trackingAny = false, mounted = false, onTaxi = false, buffs = {} }

tests["button route: the gather tracking step is the track pick, not a buff"] = function(t)
    t.eq(type(FB.TrackPick), "function", "FB.TrackPick exists")
    if type(FB.TrackPick) ~= "function" then return end
    t.eq(FB.TrackPick(GATHER_SNAP, { spell = "Find Minerals", unit = "player" }), true,
        "the track step itself")
    t.eq(FB.TrackPick(GATHER_SNAP, { spell = "Blessing of Kings", unit = "player" }), false,
        "a real buff spell is not the track pick")
    t.eq(FB.TrackPick(GATHER_SNAP, { item = "item:123" }), false, "an item is not the track pick")
    t.eq(FB.TrackPick(GATHER_SNAP, nil), false, "no hold: not the track pick")
    t.eq(FB.TrackPick(nil, { spell = "Find Minerals", unit = "player" }), false,
        "no snapshot read: not the track pick")
end

tests["button route: a tracking already on is never the track pick"] = function(t)
    if type(FB.TrackPick) ~= "function" then return t.ok(false, "FB.TrackPick exists") end
    local snap = { inCombat = false, gatherOn = true, professions = { Mining = true },
        trackKnown = { ["Find Minerals"] = true }, tracking = { ["Find Minerals"] = true },
        trackingAny = true, mounted = false, onTaxi = false, buffs = {} }
    t.eq(FB.TrackPick(snap, { spell = "Find Minerals", unit = "player" }), false,
        "Find Minerals already on: Gather asks for nothing, so nothing is the track pick")
end

tests["buff items: the pick skips the item the other button already holds"] = function(t)
    local ctx = { inCombat = false, buffs = {} }
    local pick = BI.Pick(selfItems(), ctx, { item = "item:" .. ELIXIR })
    t.ok(pick ~= nil, "the other item is still picked")
    if pick then t.eq(pick.item, "item:" .. FLASK, "the held elixir is skipped") end
    local only = { selfItems()[1] }
    t.eq(BI.Pick(only, ctx, { item = "item:" .. ELIXIR }), nil,
        "the only item, already held: nothing picked, not the same item twice")
    local unskipped = BI.Pick(selfItems(), ctx)
    t.ok(unskipped ~= nil and unskipped.item == "item:" .. ELIXIR, "no skip given: the first item, as before")
end

-- Owner, 2026-12-02 ~22:06 PST: weapon buffs never reach the Buffs
-- button at all, and food buffs are on it "just not consistent". The
-- survey (MUSE-READY-fix-buffpick) found why. Food: the button only
-- ever saw food when the rotation chooser happened to surface it — the
-- food step is LAST in Choose.R.STEPS, so any target, heal or list step
-- took the chooser's one suggestion and the food vanished until the
-- state changed again. Weapon buffs: the chooser has no weapon step at
-- all; the only path was BuffItemPick at the END of the button's chain,
-- behind the gathering-tracking offer, which is offered in exactly the
-- idle states where a weapon buff is due — so the stone or oil
-- effectively never stood. The fix: the button takes food from the
-- snapshot's own food read (FB.FoodPick, the food step's own guards,
-- Choose.lua steps.food) instead of waiting for the chooser, and the
-- buff items (weapon, elixir) are asked before the tracking offer,
-- which is not a buff.
local function foodSnap()
    return { inCombat = false, dead = false, buffs = {}, mounted = false, onTaxi = false,
        foodOn = true, buffFood = { name = "Strength Stew", item = 9302 } }
end

tests["buff pick: food from the snapshot, under the food step's own guards"] = function(t)
    if type(FB.FoodPick) ~= "function" then return t.ok(false, "FB.FoodPick exists") end
    t.eq(FB.FoodPick(foodSnap(), "separate"), { item = "item:9302" }, "Well Fed missing, food carried: the food stands")
    local s = foodSnap()
    s.buffs = { ["Well Fed"] = 600 }
    t.eq(FB.FoodPick(s, "separate"), nil, "Well Fed on you: nothing")
    s = foodSnap(); s.inCombat = true
    t.eq(FB.FoodPick(s, "separate"), nil, "in a fight: nothing")
    s = foodSnap(); s.mounted = nil
    t.eq(FB.FoodPick(s, "separate"), nil, "mounted not known: nothing (the food step's own reading)")
    s = foodSnap(); s.mounted = true
    t.eq(FB.FoodPick(s, "separate"), nil, "mounted: nothing")
    s = foodSnap(); s.onTaxi = nil
    t.eq(FB.FoodPick(s, "separate"), nil, "flight path not known: nothing")
    s = foodSnap(); s.foodOn = false
    t.eq(FB.FoodPick(s, "separate"), nil, "the food setting off: nothing")
    s = foodSnap(); s.buffs = { Food = 10 }
    t.eq(FB.FoodPick(s, "separate"), nil, "already eating: nothing")
    s = foodSnap(); s.buffFood = {}
    t.eq(FB.FoodPick(s, "separate"), nil, "no Well Fed food in the bags: nothing")
    s = foodSnap(); s.buffFood = nil
    t.eq(FB.FoodPick(s, "separate"), nil, "the food not read: nothing")
    s = foodSnap(); s.buffs = nil
    t.eq(FB.FoodPick(s, "separate"), nil, "your buffs not read: nothing")
    t.eq(FB.FoodPick(foodSnap(), "combined"), nil, "combined mode: the Flow button keeps the chooser's food, as agreed")
    t.eq(FB.FoodPick(foodSnap(), "separate", { item = "item:9302" }), nil,
        "already on the Flow button: never on both")
    local other = FB.FoodPick(foodSnap(), "separate", { item = "item:9999" })
    t.ok(other ~= nil and other.item == "item:9302", "a different item there: the food still stands")
end

return tests
