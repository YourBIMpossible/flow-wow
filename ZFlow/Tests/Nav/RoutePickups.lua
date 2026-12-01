-- Tests for the quest route's pick-ups (ZFlow/Nav/RoutePickups.lua; lead
-- section 375 item 7, TN-1): which quests the player can take now, and the
-- nearest few kept. Made-up quests and places, test only. Not tested in game.
local _, ns = ...

local N = ns.Nav
local tests = {}

local MAP = 1436

local function ctx(over)
    local c = { level = 18, log = {}, me = { raceId = 1, classId = 1, faction = "Alliance" },
                done = function() return nil end }
    for k, v in pairs(over or {}) do c[k] = v end
    return c
end

local function q(over)
    local out = { Id = 700, name = "Lost Pages", level = 17, requiredLevel = 12 }
    for k, v in pairs(over or {}) do out[k] = v end
    return out
end

tests["route pickups: a quest at your level, not taken, not done, is a candidate"] = function(t)
    t.eq((N.RoutePickups.Candidate(q(), ctx())), true)
end

tests["route pickups: in the log or done is not a candidate"] = function(t)
    local P = N.RoutePickups
    t.eq((P.Candidate(q(), ctx({ log = { [700] = true } }))), false)
    t.eq((P.Candidate(q(), ctx({ done = function(id) return id == 700 end }))), false)
end

tests["route pickups: above you or far below you is not a candidate"] = function(t)
    local P = N.RoutePickups
    t.eq((P.Candidate(q({ requiredLevel = 19 }), ctx())), false)
    t.eq((P.Candidate(q({ level = 18 + ns.DungeonStates.LEVEL_ABOVE + 1 }), ctx())), false)
    t.eq((P.Candidate(q({ level = 18 - P.BELOW - 1, requiredLevel = 1 }), ctx())), false)
    t.eq((P.Candidate(q({ level = 18 - P.BELOW, requiredLevel = 1 }), ctx())), true)
end

tests["route pickups: another race, class or faction is not a candidate"] = function(t)
    local P = N.RoutePickups
    t.eq((P.Candidate(q({ requiredRaces = 2 }), ctx())), false)
    t.eq((P.Candidate(q({ requiredClasses = 2 }), ctx())), false)
    t.eq((P.Candidate(q({ giverFaction = "H" }), ctx())), false)
end

tests["route pickups: an earlier quest known not done rules it out; not known is kept"] = function(t)
    local P = N.RoutePickups
    local notDone = function(id) if id == 699 then return false end return nil end
    t.eq((P.Candidate(q({ preQuestGroup = { 699 } }), ctx({ done = notDone }))), false)
    t.eq((P.Candidate(q({ preQuestSingle = { 699 } }), ctx({ done = notDone }))), false)
    t.eq((P.Candidate(q({ preQuestSingle = { 699, 698 } }), ctx({ done = notDone }))), true)
    t.eq((P.Candidate(q({ preQuestGroup = { 698 } }), ctx({ done = notDone }))), true)
    t.eq((P.Candidate(q({ exclusiveTo = { 697 } }), ctx({ log = { [697] = true } }))), false)
end

tests["route pickups: the nearest few are kept, nearest first"] = function(t)
    local P = N.RoutePickups
    t.eq(P.MAX, 8)
    local here = { map = MAP, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
    local list = {}
    for i = 1, 10 do list[i] = { quest = i, place = { map = MAP, x = 0.5 + i / 100, y = 0.5 } } end
    list[11] = { quest = 11, place = { map = MAP + 1, x = 0.5, y = 0.5 } }
    local near = P.Nearest(list, here, 3)
    t.eq(#near, 3)
    t.eq({ near[1].quest, near[2].quest, near[3].quest }, { 1, 2, 3 })
    t.eq(#P.Nearest(list, here, P.MAX), 8)
end

tests["route pickups: the stop's words"] = function(t)
    local P = N.RoutePickups
    t.eq(P.LABEL:format("Lost Pages", "Marshal"), "Pick up: Lost Pages (Marshal)")
    t.eq(P.SKIPPED, "skipped: more than 250 yd off the way")
end

-- Class quests (row A2-04; Questie's requiredClasses bitmask, bit n - 1 for
-- class n): one for only the player's class counts whatever the level window.
tests["route pickups: a class quest below the window is a candidate, marked"] = function(t)
    local P = N.RoutePickups
    local cq = q({ level = 18 - P.BELOW - 4, requiredLevel = 1, requiredClasses = 1 })
    t.eq((P.Candidate(cq, ctx())), true)
    t.eq(P.IsClassQuest(cq, ctx().me), true)
    t.eq(P.IsClassQuest(q({ requiredClasses = 1 + 2 }), ctx().me), false)
    t.eq(P.IsClassQuest(q(), ctx().me), false)
end

tests["route pickups: another class's quest, or one waiting on an earlier quest, is not"] = function(t)
    local P = N.RoutePickups
    t.eq((P.Candidate(q({ level = 5, requiredLevel = 1, requiredClasses = 2 }), ctx())), false)
    local notDone = function(id) if id == 699 then return false end return nil end
    t.eq((P.Candidate(q({ level = 5, requiredLevel = 1, requiredClasses = 1, preQuestSingle = { 699 } }),
        ctx({ done = notDone }))), false)
    t.eq((P.Candidate(q({ level = 20, requiredLevel = 19, requiredClasses = 1 }), ctx())), false)
end

tests["route pickups: a class quest is kept past the most plain ones"] = function(t)
    local P = N.RoutePickups
    local here = { map = MAP, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
    local list = {}
    for i = 1, 10 do list[i] = { quest = i, place = { map = MAP, x = 0.5 + i / 100, y = 0.5 } } end
    list[11] = { quest = 11, classQuest = true, place = { map = MAP, x = 0.9, y = 0.9 } }
    local near = P.Nearest(list, here, 3)
    t.eq(#near, 4)
    t.eq(near[1].quest, 11)
    t.eq(P.CLASS_LABEL:format("Lost Pages", "Marshal"), "Pick up your class quest: Lost Pages (Marshal)")
end

-- Battleground quests (row A2-06; Questie's zoneOrSort): off the route
-- unless the setting is on.
tests["route pickups: a battleground quest is known by its zone or sort"] = function(t)
    local B = N.BattlegroundQuests
    t.eq(B.Is(q({ zoneOrSort = 3277 })), true)
    t.eq(B.Is(q({ zoneOrSort = 2597 })), true)
    t.eq(B.Is(q({ zoneOrSort = 3358 })), true)
    t.eq(B.Is(q({ zoneOrSort = -25 })), true)
    t.eq(B.Is(q({ zoneOrSort = 17 })), false)
    t.eq(B.Is(q()), false)
    t.eq(B.Is(nil), false)
end

tests["route pickups: a battleground quest is a candidate only with the setting on"] = function(t)
    local P = N.RoutePickups
    local bg = q({ zoneOrSort = 3277 })
    local ok, why = P.Candidate(bg, ctx())
    t.eq(ok, false)
    t.eq(why, P.WHY_BATTLEGROUND)
    t.eq((P.Candidate(bg, ctx({ battlegrounds = false }))), false)
    t.eq((P.Candidate(bg, ctx({ battlegrounds = true }))), true)
    t.eq((P.Candidate(q({ zoneOrSort = 17 }), ctx())), true)
end

-- Row A2-03 (lead section 667): pick-ups off the planned route become
-- candidate next steps, nearest first.
local function pick(id, x, y, label)
    return { kind = "pickup", quest = id, label = label or ("Pick up: Q" .. id .. " (Giver)"),
             place = { map = MAP, x = x, y = y } }
end
local HERE = { map = MAP, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

tests["next steps: pick-ups already on the route are left out"] = function(t)
    local route = { stops = { { quest = 801, label = "Pick up: Q801 (Giver)" }, { quest = 5, label = "Rats" } } }
    local out = N.RoutePickups.NextSteps(route, { pick(801, 0.5, 0.6), pick(802, 0.5, 0.7) }, HERE)
    t.eq(#out, 1)
    t.eq(out[1].quest, 802)
end

tests["next steps: nearest first, each with a label and a place"] = function(t)
    local out = N.RoutePickups.NextSteps({ stops = {} },
        { pick(811, 0.9, 0.5), pick(812, 0.55, 0.5), pick(813, 0.7, 0.5) }, HERE)
    t.eq(#out, 3)
    t.eq(out[1].quest, 812)
    t.eq(out[2].quest, 813)
    t.eq(out[3].quest, 811)
    t.eq(out[1].kind, "next")
    t.eq(out[1].label, "Pick up: Q812 (Giver)")
    t.eq(out[1].why, N.RoutePickups.OFF_ROUTE)
    t.eq(out[1].place.x, 0.55)
end

tests["next steps: a pick-up on another map or with no place is not a step"] = function(t)
    local other = pick(821, 0.5, 0.5); other.place.map = MAP + 1
    local none = { kind = "pickup", quest = 822, label = "Pick up: Q822 (Giver)" }
    local out = N.RoutePickups.NextSteps({ stops = {} }, { other, none, pick(823, 0.6, 0.5) }, HERE)
    t.eq(#out, 1)
    t.eq(out[1].quest, 823)
end

tests["next steps: no route keeps every pick-up; bad input gives none"] = function(t)
    t.eq(#N.RoutePickups.NextSteps(nil, { pick(831, 0.6, 0.5) }, HERE), 1)
    t.eq(#N.RoutePickups.NextSteps({ stops = {} }, nil, HERE), 0)
    t.eq(#N.RoutePickups.NextSteps({ stops = {} }, { pick(832, 0.6, 0.5) }, nil), 0)
end

tests["next steps: at most max, ties by quest id"] = function(t)
    local out = N.RoutePickups.NextSteps({ stops = {} },
        { pick(843, 0.6, 0.5), pick(842, 0.4, 0.5), pick(841, 0.5, 0.9) }, HERE, 2)
    t.eq(#out, 2)
    t.eq(out[1].quest, 842)
    t.eq(out[2].quest, 843)
end

-- Row A1-25b (lead section 820.2): the Everything route turns battleground
-- quests on as if their row were ticked; other routes follow the row.
tests["route pickups: the Everything route offers battleground quests, other routes follow the row"] = function(t)
    local P = N.RoutePickups
    t.eq(P.BattlegroundsOn({ battleground = true }), true, "Everything: on whatever the row says")
    local B = N.BattlegroundQuests
    local row = B.On()
    t.eq(P.BattlegroundsOn({ battleground = false }), row == true, "other routes: the row")
    t.eq(P.BattlegroundsOn(nil), row == true, "no route flags: the row")
end

-- A2-17 hook (lead sections 667, 680, 820.3): a pick-up an earlier quest or
-- a spell still holds says which, in Nav/StepNeeds.lua words; a need the game
-- cannot answer (SN.UNKNOWN) holds nothing and is never read as "not locked".
tests["route pickups A2-17: the reason names the earlier quest or the spell"] = function(t)
    local P = N.RoutePickups
    local SN = N.StepNeeds
    local names = { [600] = "Old Letters" }
    local why, words
    why, words = P.Candidate(q({ preQuestGroup = { 600 } }), ctx({
        done = function(id) if id == 600 then return false end return nil end,
        questName = function(id) return names[id] end }))
    t.eq(why, false)
    t.eq(words, SN.AFTER:format("Old Letters"), "after the earlier quest, by name")
    why, words = P.Candidate(q({ requiredSpell = 5487 }), ctx({
        spellKnown = function() return false end, spellName = function() return "Bear Form" end }))
    t.eq(why, false)
    t.eq(words, SN.LEARN:format("Bear Form"), "a spell the player does not know holds it, and says which")
    t.eq((P.Candidate(q({ requiredSpell = 5487 }), ctx({ spellKnown = function() return nil end }))), true,
        "a spell the game does not answer for holds nothing")
    t.eq((P.Candidate(q({ preQuestGroup = { 600 } }), ctx())), true,
        "an earlier quest not known holds nothing")
    t.eq((P.Candidate(q({ requiredSpell = 5487 }), ctx({ spellKnown = function() return true end }))), true)
end

-- A2-17 carry (lead section 967 item 1): a pick-up held by an "after X"
-- need is not dropped. Candidate says so (its third value), Read keeps it
-- as a waiting step, TripRoute's View lists it as a held step with that
-- reason, and the tracker's held row says it. Fails before: the quest was
-- dropped at Read and the reason thrown away.
tests["route pickups A2-17: an after-X hold is marked as waiting; other refusals are not"] = function(t)
    local P = N.RoutePickups
    local names = { [600] = "Old Letters" }
    local ok, words, waits = P.Candidate(q({ preQuestGroup = { 600 } }), ctx({
        done = function(id) if id == 600 then return false end return nil end,
        questName = function(id) return names[id] end }))
    t.eq({ ok, words, waits }, { false, N.StepNeeds.AFTER:format("Old Letters"), true })
    local _, _, notWaiting = P.Candidate(q(), ctx({ log = { [700] = true } }))
    t.eq(notWaiting, nil, "in the log: dropped, not waiting")
end

tests["trip route A2-17: waiting pick-ups are held steps in the view, with their reason"] = function(t)
    local T = N.TripRoute
    t.eq(type(T.WaitingStops), "function")
    if type(T.WaitingStops) ~= "function" then return end
    local place = { map = MAP, x = 0.5, y = 0.4 }
    local out = T.WaitingStops({
        { kind = "pickup", quest = 701, label = "Pick up: New Pages (Bo)", place = place,
          held = N.StepNeeds.AFTER:format("Old Letters") },
        { kind = "pickup", quest = 702, label = "No reason", place = place },
        "junk",
    })
    t.eq(#out, 1, "only entries with a quest and a reason")
    t.eq(out[1].held, N.StepNeeds.AFTER:format("Old Letters"))
    t.eq(out[1].kind, "pickup")
    t.ok(out[1].place ~= place, "a copy")
    local TL = N.TrackerList
    local rows = TL.Rows({ stops = out, left = {} }, nil, 5)
    t.ok(type(rows) == "table" and type(rows[1]) == "table", "a tracker row")
    if type(rows) ~= "table" or type(rows[1]) ~= "table" then return end
    t.eq(rows[1].held, N.StepNeeds.AFTER:format("Old Letters"), "the held row says why")
end

-- A2-04 (lead section 967 item 4), as Flow's Goals.lua :603-628: a class
-- quest is a step to pick up in any zone, and says the spell its chain
-- leads to. The spell is real data only: the account's learned class quests
-- (Spells/ClassQuests.lua: the quest that taught a spell, as the game
-- showed it) reached through Questie's nextQuestInChain. None reached: no
-- spell is named. Fails before: no LeadsTo, no ClassLabel, no GiverMap, no
-- T.ElsewhereLeft.
tests["route pickups A2-04: the spell a class quest's chain leads to, from what the account learned"] = function(t)
    local P = N.RoutePickups
    t.eq(type(P.LeadsTo), "function")
    if type(P.LeadsTo) ~= "function" then return end
    local nexts = { [100] = 101, [101] = 102, [200] = 201, [201] = 200 }
    local function nextOf(id) return nexts[id] end
    local learned = { [102] = { title = "Heeding the Call", spell = "Bear Form" }, [300] = { spell = "Aquatic Form" } }
    t.eq(P.LeadsTo(100, nextOf, learned), "Bear Form", "two steps on")
    t.eq(P.LeadsTo(300, nextOf, learned), "Aquatic Form", "the quest itself")
    t.eq(P.LeadsTo(200, nextOf, learned), nil, "a loop ends with nothing")
    t.eq(P.LeadsTo(100, nextOf, nil), nil, "nothing learned: no spell")
    t.eq(P.LeadsTo(100, nil, learned), nil)
    t.eq(P.LeadsTo(102, nextOf, { [102] = { spell = "" } }), nil, "an empty name is no spell")
end

tests["route pickups A2-04: the class quest's label names the spell only when known"] = function(t)
    local P = N.RoutePickups
    if type(P.ClassLabel) ~= "function" then return t.ok(false, "no ClassLabel") end
    t.eq(P.ClassLabel("Heeding the Call", "Mathrengyl", "Bear Form"),
        P.CLASS_SPELL_LABEL:format("Heeding the Call", "Mathrengyl", "Bear Form"))
    t.eq(P.ClassLabel("Heeding the Call", "Mathrengyl", nil), P.CLASS_LABEL:format("Heeding the Call", "Mathrengyl"))
end

tests["route pickups A2-04: a giver in another zone: the map of its lowest area"] = function(t)
    local P = N.RoutePickups
    if type(P.GiverMap) ~= "function" then return t.ok(false, "no GiverMap") end
    local zones = { GetUiMapIdByAreaId = function(area) if area == 141 then return 1438 end if area == 331 then return 1440 end return nil end }
    t.eq(P.GiverMap(zones, { [331] = { { 50, 50 } }, [141] = { { 40, 60 } } }, {}), 1438)
    t.eq(P.GiverMap(zones, { [999] = { { 1, 1 } } }, {}), nil, "no map for its area")
    t.eq(P.GiverMap(zones, nil, {}), nil)
end

tests["trip route A2-04: class quests elsewhere are listed off the route with their zone"] = function(t)
    local T = N.TripRoute
    if type(T.ElsewhereLeft) ~= "function" then return t.ok(false, "no ElsewhereLeft") end
    local names = { [1438] = "Teldrassil" }
    local out = T.ElsewhereLeft({
        { kind = "pickup", quest = 5, label = "Pick up your class quest: A (B)", map = 1438 },
        { kind = "pickup", quest = 6, label = "Pick up your class quest: C (D)", map = 9999 },
        "junk",
    }, function(m) return names[m] end)
    t.eq(#out, 2)
    t.eq(out[1], { quest = 5, label = "Pick up your class quest: A (B)", why = T.ELSEWHERE:format("Teldrassil") })
    t.eq(out[2].why, T.ELSEWHERE_UNNAMED, "a map with no name")
end

-- A2-05 (lead section 969 item 5), as Flow's Goals.lua :936-940 and
-- Nav.lua:1334: a pick-up is low-level when its quest level is under yours
-- by more than 4 (N.LOW_QUEST_BELOW 4; Z-Flow cut at 5); low pick-ups are
-- their own route kind, off by default; while they are on the route goes
-- shortest first. Fails before: P.BELOW 5, no IsLow, no lowQuests kind, no
-- T.SortBy.
tests["route pickups A2-05: low-level is more than 4 levels under you, as Flow"] = function(t)
    local P = N.RoutePickups
    t.eq(P.BELOW, 4)
    t.eq(type(P.IsLow), "function")
    if type(P.IsLow) ~= "function" then return end
    t.eq(P.IsLow(14, 19), true, "5 under")
    t.eq(P.IsLow(15, 19), false, "4 under")
    t.eq(P.IsLow(nil, 19), false, "level not known")
    t.eq(P.IsLow(0, 19), false)
end

tests["route kinds A2-05: low-level pick-ups are their own kind, off by default"] = function(t)
    local RK = N.RouteKinds
    t.eq(RK.KindOf({ kind = "pickup", quest = 1, low = true }), "lowQuests")
    t.eq(RK.KindOf({ kind = "pickup", quest = 1 }), "newQuests")
    t.eq(RK.Includes(nil, "lowQuests"), false)
    local now = RK.Set(nil, "lowQuests", true)
    local lowSet = nil
    if type(now) == "table" then lowSet = now.lowQuests end
    t.eq(lowSet, true)
    local T = N.TripRoute
    local kinds = T.Include(nil, "lowquests", "on")
    local lowWord = nil
    if type(kinds) == "table" then lowWord = kinds.lowQuests end
    t.eq(lowWord, true, "the route word knows it")
end

-- A2-05 follow-up (lead section 969): the include word's summary says
-- low-level quests as the setting nav.lowQuests has them, not as the saved
-- kinds last had them. Fails before: T.Include had no lowOn.
tests["trip route A2-05: the include summary follows the low-level setting"] = function(t)
    local T, RK = N.TripRoute, N.RouteKinds
    local _, line = T.Include({ lowQuests = false }, "", "", true)
    t.eq(line, T.KINDS_SAID:format(RK.Summary({ lowQuests = true })) .. " " .. T.KINDS_HOW)
    _, line = T.Include({ lowQuests = true }, "", "", false)
    t.eq(line, T.KINDS_SAID:format(RK.Summary({ lowQuests = false })) .. " " .. T.KINDS_HOW)
    local now = T.Include({ lowQuests = false }, "quests", "off", true)
    local kept = nil
    if type(now) == "table" then kept = now.lowQuests end
    t.eq(kept, true, "a change keeps the setting's value")
end

tests["trip route A2-05: with low-level quests on the route goes shortest first"] = function(t)
    local T = N.TripRoute
    t.eq(type(T.SortBy), "function")
    if type(T.SortBy) ~= "function" then return end
    t.eq(T.SortBy("xp", false), "xp")
    t.eq(T.SortBy("xp", true), "distance")
    t.eq(T.SortBy("distance", true), "distance")
end

-- A2-05 (Twin item 5, lead section 982): when the low-level setting cannot
-- be written, the route word says so instead of saying it is on. Fails
-- before: no T.SaveLow; the failed write was ignored.
tests["trip route A2-05: a low-level setting that cannot be saved is said"] = function(t)
    local T = N.TripRoute
    t.eq(type(T.SaveLow), "function")
    if type(T.SaveLow) ~= "function" then return end
    local wrote
    local good = { set = function(_, key, v) wrote = { key, v } return true end }
    local bad = { set = function() error("store closed") end }
    t.eq(T.SaveLow(good, true), true)
    t.eq(wrote, { N.LowQuests.SETTING, true })
    t.eq(T.SaveLow(bad, true), false, "the write raised: not saved")
    t.eq(T.SaveLow(nil, true), false)
    t.eq(T.SaveLow(good, nil), true, "nothing to save: nothing failed")
    -- Lead section 986 (Twin): written only when it changes.
    wrote = nil
    t.eq(T.SaveLow(bad, true, true), true, "unchanged: no write, nothing failed")
    t.eq(T.SaveLow(good, false, true), true)
    t.eq(wrote, { N.LowQuests.SETTING, false }, "a change is written")
    t.eq(type(T.LOW_NOT_SAVED), "string")
end

return tests
