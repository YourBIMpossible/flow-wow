local _, ns = ...
-- FLOW-PARITY B-52, "Get ready on the way", end to end on the whole add-on
-- loaded on a fake client: Plan the run in the Dungeon Quests window puts
-- the get-ready steps before the run (training due, a bank the player has
-- seen), the arrow walks them first, and the player does each. The first
-- two tests are lane B's (route-b 464899f6, moved out at 5764176b), on this
-- file's own stand-in. Section 236: a bank seen after the first plan.
-- Made-up quests, people and places. Offline: the reads are the fake
-- client's, not the game's. Look only: nothing trains, repairs or banks.
local tests = {}

local MAP, DM = 1436, 1581
local NEW = { "Charge", "Rend", "Hamstring", "Thunder Clap" }

local function questie()
    local quests = {
        [101] = { Id = 101, name = "Red Silk", level = 18, requiredLevel = 14, zoneOrSort = DM,
            Starts = { NPC = { 501 } } },
    }
    local npcs = { [501] = { name = "Gryan", friendlyToFaction = "A", spawns = { [40] = { { 30, 40 } } } } }
    local db = { QuestPointers = { [101] = true } }
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    function db.QueryQuestSingle(id, field)
        local q = quests[id]
        if not q then return nil end
        if field == "questLevel" then return q.level end
        return q[field]
    end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    function zones:GetDungeons()
        return { [DM] = { "The Deadmines", {}, nil, { { 40, 42.5, 71.8 } } } }
    end
    return db, zones
end

-- opts: char, account (saved ahead), train (true: class spells to learn),
-- durability (the gear's readings; nil: not read)
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {}); c.setSaved(ns.id.charDB, opts.char or {})
    c.setClass("WARRIOR"); c.setRaceId(1); c.setFaction("Alliance"); c.setLevel(18)
    c.setQuestDone(101, false)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    if opts.durability then c.setDurability(opts.durability) end
    if opts.bags then c.setBags(opts.bags) end
    if opts.train then
        for i, name in ipairs(NEW) do
            c.setSpellId(name, 100 + i)
            c.setSpell(100 + i, { known = false })
        end
    end
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({})
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    if not opts.noWord then
        c.slashes[ns.id.slash]("dungeons")
        c.advance(2, 20)
    end
    return c, addon, addon.problems:count()
end

local function first(c)
    local a = c.arrows[1]
    return a and a.lines and a.lines[1]
end

local function plan(c)
    local picked = c.kitSelect("dungeons", "dungeons", 1)
    local clicked = c.kitClick("dungeons", "planRun")
    c.advance(1, 5)
    return picked == true and clicked == true
end

local function bankOf()
    return { name = "Teller", map = MAP, x = 0.6, y = 0.5, kinds = { banker = true } }
end

-- B-52 (lead section 1013): the bank is a get-ready stop only when the bank
-- put-away step gives one (something worth banking), so the late-data and
-- menu tests below use the sell stop: a vendor seen and the bags near
-- full (T.SELL_NEAR free slots).
local function vendorOf()
    return { name = "Trader", map = MAP, x = 0.6, y = 0.5, kinds = { vendor = true } }
end
local NEAR_FULL = { { bag = 0, free = 2, total = 16, family = 0 } }

-- Lane B's test. Red on b0c50277: the run starts at the giver, so the first
-- line is the Red Silk one, not "Get ready: Bank".
tests["dungeon ready: bags near full and a vendor seen: a sell stop before the run"] = function(t)
    local c, addon, base = boot({ bags = NEAR_FULL, char = { learned = { places = { services = { v1 = vendorOf() } } } } })
    t.ok(plan(c), "the button is there and live")
    t.eq(first(c), "Get ready: Sell", "sell first, with no repair due")
    t.eq(addon.problems:count(), base, "no new problem")
end

-- B-52 (lead section 1013): a banker known and nothing worth banking (the
-- bank put-away step gives none): no bank stop. Before, any banker seen
-- was a stop. Fails before: "Get ready: Bank" came first.
tests["dungeon ready: a banker known and nothing to bank is no stop"] = function(t)
    local c, addon, base = boot({ char = { learned = { places = { services = { b1 = bankOf() } } } } })
    t.ok(plan(c), "the button is there and live")
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, "the run starts at the giver: " .. tostring(line))
    t.eq(addon.problems:count(), base, "no new problem")
end

-- B-52: room in the bags: no sell stop.
tests["dungeon ready: room in the bags is no sell stop"] = function(t)
    local c = boot({ bags = { { bag = 0, free = 10, total = 16, family = 0 } },
        char = { learned = { places = { services = { v1 = vendorOf() } } } } })
    t.ok(plan(c))
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, tostring(line))
end

-- Lane B's test. Red on b0c50277: there is no R.Ready (the call raises).
tests["dungeon ready: get-ready steps, pure"] = function(t)
    local R = ns.DungeonRead
    t.eq(R.Ready({}), {})
    t.eq(R.Ready(nil), {})
    local steps = R.Ready({
        train = { label = "Class trainer: Ander", place = { map = MAP, x = 0.1, y = 0.2 } },
        weaponMaster = { label = "Weapon master: Blade", place = { map = MAP, x = 0.2, y = 0.2 } },
        profTrainer = { label = "Mining trainer", prof = "Mining", place = { map = MAP, x = 0.25, y = 0.2 } },
        repair = { label = "Repair: Smith", place = { map = MAP, x = 0.3, y = 0.4 } },
        sell = { name = "Trader", map = MAP, x = 0.35, y = 0.4 },
        bank = { label = "Put away 3 stacks", place = { map = MAP, x = 0.6, y = 0.5 } } })
    t.eq(#steps, 5)
    t.eq(steps[1].label, "Get ready: Train"); t.eq(steps[1].detail, "Class trainer: Ander")
    t.eq(steps[2].label, "Get ready: Weapon training"); t.eq(steps[2].detail, "Weapon master: Blade")
    t.eq(steps[3].label, "Get ready: Profession training"); t.eq(steps[3].detail, "Mining trainer")
    t.eq(steps[4].label, "Get ready: Sell and repair", "a repair with the bags full: one stop")
    t.eq(steps[5].label, "Get ready: Bank"); t.eq(steps[5].detail, "Put away 3 stacks")
    t.eq(steps[5].place, { map = MAP, x = 0.6, y = 0.5 })
    local sell = R.Ready({ sell = { name = "Trader", map = MAP, x = 0.35, y = 0.4 } })
    t.eq(#sell, 1)
    t.eq(sell[1].label, "Get ready: Sell", "selling alone, no repair")
    t.eq(sell[1].detail, "Trader")
    local far = R.Ready({ profTrainer = { prof = "Mining", label = "Mining trainer - other map",
        elsewhere = { map = MAP + 1, x = 0.5, y = 0.5 } } })
    t.eq(far[1].detail, "Mining trainer", "on another map: the profession's own words, no map mark")
    t.eq(far[1].place, { map = MAP + 1, x = 0.5, y = 0.5 })
    t.eq(#R.Ready({ train = { label = "No place" } }), 0, "a step with no place is left out")
    t.eq(#R.Ready({ train = "no", repair = 5, bank = { label = "No map", place = { x = 0.1, y = 0.2 } } }), 0,
        "what is not a step is left out")
end

-- Training due at a class trainer the player has opened comes before the
-- bank. Red on b0c50277: the first line is the Red Silk one.
tests["dungeon ready: training due comes first, then selling, then the run"] = function(t)
    local trainer = { roles = { classTrainer = true }, classes = { WARRIOR = true }, map = MAP, x = 0.45, y = 0.5 }
    local c, addon, base = boot({ train = true, bags = NEAR_FULL,
        account = { learned = { places = { npcs = { Ander = trainer } } } },
        char = { learned = { places = { services = { v1 = vendorOf() } } } } })
    t.ok(plan(c), "the button is there and live")
    t.eq(first(c), "Get ready: Train", "training first")
    c.setPosition(MAP, 0.45, 0.5)
    c.advance(2, 20)
    t.eq(first(c), "Get ready: Sell", "then selling")
    c.setPosition(MAP, 0.6, 0.5)
    c.advance(2, 20)
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, "then the run: " .. tostring(line))
    t.eq(addon.problems:count(), base, "no new problem")
end

-- B-52 (lead section 1013): a profession at its cap with its trainer seen
-- on this map is a get-ready stop before the run, as Flow's prep keeps
-- train:<profession> (Dungeons.lua:1219-1240). Fails before: only the
-- class trainer was asked.
tests["dungeon ready: a profession at its cap, its trainer seen: profession training first"] = function(t)
    local miner = { roles = { trainer = true }, trains = { Mining = true }, factions = { Alliance = true },
                    map = MAP, x = 0.52, y = 0.5 }
    local c, addon, base = boot({ account = { learned = { places = { npcs = { Miner = miner } } } },
        char = { learned = { facts = { profSkill = { Mining = { skill = 75, max = 75 } } } } } })
    t.ok(plan(c), "the button is there and live")
    t.eq(first(c), "Get ready: Profession training")
    t.eq(addon.problems:count(), base, "no new problem")
end

-- Nothing to get ready for: the run is as it was.
tests["dungeon ready: with nothing seen the run starts at the giver"] = function(t)
    local c, addon, base = boot()
    t.ok(plan(c), "the button is there and live")
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, tostring(line))
    t.eq(addon.problems:count(), base, "no new problem")
end

-- Section 236, data arriving late: a bank seen after the first plan is in
-- the next one. Red on b0c50277: the second plan starts at the giver too.
tests["dungeon ready: a vendor seen after the first plan is in the next plan"] = function(t)
    local c, addon, base = boot({ bags = NEAR_FULL })
    t.ok(plan(c), "planned once")
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, "no vendor seen yet: " .. tostring(line))
    t.eq(addon.store:set("char", "learned.places.services", { v1 = vendorOf() }), true, "the vendor is saved")
    t.ok(plan(c), "planned again")
    t.eq(first(c), "Get ready: Sell", "selling first now")
    t.eq(addon.problems:count(), base, "no new problem")
end

-- R9 (lead section 564): the "Get ready" stops reached without the
-- dungeons word. Right-click the arrow, Dungeon quests, pick the dungeon,
-- Plan the run: selling comes first (B-52: the bank only when worth it). The arrow itself is the demo one
-- (a test stand-in for any arrow on screen). Look only.
tests["dungeon ready: reached from the arrow menu, no dungeons word"] = function(t)
    local c, addon = boot({ bags = NEAR_FULL, char = { learned = { places = { services = { v1 = vendorOf() } } } },
        noWord = true })
    c.slashes[ns.id.slash]("arrow demo")
    c.advance(0.1, 2)
    local q = c.arrows[1]
    t.ok(q ~= nil, "an arrow to right-click")
    if not q then return end
    q.click("right")
    -- B-53: with Questie there the row opens its level; the window row
    -- is the first one in it.
    t.eq(q.enter(ns.ArrowMenu.DUNGEONS), true, "the Dungeon quests row")
    t.eq(q.pickRow(ns.ArrowMenu.DUNGEONS_WINDOW), true, "and its window row")
    c.advance(2, 20)
    c.slashes[ns.id.slash]("arrow demo")   -- the stand-in off again
    c.advance(0.1, 2)
    local base = addon.problems:count()
    t.ok(plan(c), "the window is open and Plan the run is live")
    t.eq(first(c), "Get ready: Sell", "selling first")
    t.eq(addon.problems:count(), base, "no new problem")
end

-- Lead section 493: due, but no place known: a words-only row in the
-- route's left list, not nothing.
local function leftRow(addon, label)
    local trip = addon.use(ns.Nav.TripRoute.NAME)
    local view = type(trip) == "table" and type(trip.View) == "function" and trip.View() or {}
    for _, row in ipairs(type(view.left) == "table" and view.left or {}) do
        if row.label == label then return row end
    end
    return nil
end

-- Red on bc68d9fa: R.Ready gives no second answer (left is nil).
tests["dungeon ready: due with no place known gives words-only rows, pure"] = function(t)
    local R = ns.DungeonRead
    local steps, left = R.Ready({ train = { label = "Class trainer", count = 2 }, repairLow = true,
        weaponMaster = { label = "Weapon master", skill = "Swords" },
        profTrainer = { prof = "Mining", label = "Mining trainer" } })
    t.eq(#steps, 0, "no place: no step for the arrow")
    t.eq(left, { { label = "Get ready: Train", why = R.READY_NO_TRAINER },
                 { label = "Get ready: Weapon training", why = R.READY_NO_WEAPON },
                 { label = "Get ready: Profession training", why = R.READY_NO_PROF_FOR:format("Mining") },
                 { label = "Get ready: Sell and repair", why = R.READY_NO_REPAIR } })
    local steps2, left2 = R.Ready({ train = { label = "Class trainer: Ander", place = { map = MAP, x = 0.1, y = 0.2 } },
        repair = { label = "Repair: Smith", place = { map = MAP, x = 0.3, y = 0.4 } }, repairLow = true })
    t.eq(#steps2, 2)
    t.eq(left2, {}, "a place known: a step, no words-only row")
    local _, left3 = R.Ready({ repairLow = false })
    t.eq(left3, {}, "nothing due: nothing said")
    -- Twin's nit (lead section 1018): the row names the profession; with
    -- none known, the plain words.
    local _, left4 = R.Ready({ profTrainer = { label = "Some trainer" } })
    t.eq(left4, { { label = "Get ready: Profession training", why = R.READY_NO_PROF } })
end

-- Red on bc68d9fa: the left list has no such row (leftRow is nil).
tests["dungeon ready: training due with no trainer place is a words-only row in the left list"] = function(t)
    local c, addon, base = boot({ train = true })
    t.ok(plan(c), "the button is there and live")
    local row = leftRow(addon, "Get ready: Train")
    t.ok(row ~= nil, "the row is in the left list")
    t.eq(row and row.why, ns.DungeonRead.READY_NO_TRAINER)
    local line = first(c)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, "the arrow starts at the run: " .. tostring(line))
    t.eq(leftRow(addon, "Get ready: Sell and repair"), nil, "the gear is fine: no repair row")
    t.eq(addon.problems:count(), base, "no new problem")
end

-- Red on bc68d9fa: the left list has no such row.
tests["dungeon ready: low gear with no repair place is a words-only row; a seen one is a step"] = function(t)
    local low = { [5] = { cur = 5, max = 100 } }
    local c, addon, base = boot({ durability = low })
    t.ok(plan(c), "the button is there and live")
    local row = leftRow(addon, "Get ready: Sell and repair")
    t.ok(row ~= nil, "the row is in the left list")
    t.eq(row and row.why, ns.DungeonRead.READY_NO_REPAIR)
    t.eq(addon.problems:count(), base, "no new problem")
    -- With a repairer seen (a reload later, say) it is a step, not a row.
    local smith = { name = "Smith", map = MAP, x = 0.55, y = 0.5, kinds = { repair = true }, seen = 10, n = 1 }
    local c2, addon2 = boot({ durability = low, char = { learned = { places = { services = { s1 = smith } } } } })
    t.ok(plan(c2), "planned with the repairer seen")
    t.eq(first(c2), "Get ready: Sell and repair", "a step the arrow walks")
    t.eq(leftRow(addon2, "Get ready: Sell and repair"), nil, "and no words-only row")
end

-- Plexy, lead section 504 CHANGES-1. Red on f3a1550a: with the repair step
-- switched off the words-only repair row is still in the left list.
tests["dungeon ready: with the repair step switched off there is no repair row at all"] = function(t)
    local low = { [5] = { cur = 5, max = 100 } }
    local c, addon, base = boot({ durability = low })
    addon.settings:set(ns.RepairStep.SETTING, false)
    t.ok(plan(c), "the button is there and live")
    t.eq(leftRow(addon, "Get ready: Sell and repair"), nil, "off: no words-only row")
    addon.settings:set(ns.RepairStep.SETTING, true)
    t.ok(plan(c), "planned again")
    t.ok(leftRow(addon, "Get ready: Sell and repair") ~= nil, "on, gear low, no place: the row")
    t.eq(addon.problems:count(), base, "no new problem")
    -- Off with a repairer seen: no step for the arrow either.
    local smith = { name = "Smith", map = MAP, x = 0.55, y = 0.5, kinds = { repair = true }, seen = 10, n = 1 }
    local c2, addon2 = boot({ durability = low, char = { learned = { places = { services = { s1 = smith } } } } })
    addon2.settings:set(ns.RepairStep.SETTING, false)
    t.ok(plan(c2), "planned with the repairer seen")
    local line = first(c2)
    t.ok(line ~= nil and line:find("Red Silk", 1, true) ~= nil, "the run starts at the giver: " .. tostring(line))
    t.eq(leftRow(addon2, "Get ready: Sell and repair"), nil)
end

return tests
