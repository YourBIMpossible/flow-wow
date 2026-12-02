local _, ns = ...
-- Lead section 416 item 2: the profession needle covered one profession,
-- so a later profession at its cap got no word. The needle still points at
-- the one step picked across the professions; under the pick's own lines
-- comes one line for every other profession, naming its own current step
-- (the plan's words, or with no step its say line). A line over
-- N.Waypoint.LABEL_MAX bytes is said short by its kind, or left out, never
-- cut. Whole add-on loaded the way the game loads it (ns.offline.addon) on
-- a fake client, made-up places and names only. Look only. Not tested in
-- game.
--
-- Red before the code: only the pick's lines.
--
-- Owner fault 2 (2026-12-01) supersedes item 2 for the feed's own step
-- (F.Step): the first two tests now pin the pick's lines only. Fault 2
-- reopened the same day: the owner's screen still showed the wall via
-- the section 418 item 6 path (ProfStep's older step, F.Also with a
-- covered profession), so the last two tests now pin that step's own
-- lines only too.
local tests = {}
local N = ns.Nav

-- opts: professions, skill (char profSkill), plan (a stand-in for the
-- planner's live read: { [profession] = { step, ... } }, nil: the real one),
-- npcs (account learned.places.npcs).
local function start(opts)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true },
        learned = opts.npcs and { places = { npcs = opts.npcs } } or nil })
    -- book: the recipe book read (char recipeBook); without one the planner
    -- has no reading and a capped profession gets no training line.
    c.setSaved(ns.id.charDB, { learned = { facts = { profSkill = opts.skill, recipeBook = opts.book } } })
    c.setScreen(1024, 768)
    c.setZone(1, 1411)
    c.setFacing(0)
    c.setFaction("Horde")
    c.setPosition(1411, 0.5, 0.5)
    c.setMapSize(1411, 1000, 500)
    c.setMapCont(1411, 1)
    c.setProfessions(opts.professions)
    local addon = ns.offline.addon(c)
    if opts.plan then addon.profPlan = { plan = function(prof) return opts.plan[prof] end } end
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

tests["prof all lines: the pick, then one line for each other profession, a capped one too"] = function(t)
    local c = start({ professions = { "Alchemy", "Herbalism", "Tailoring" }, book = {},
        skill = { Herbalism = { skill = 20, max = 75 }, Tailoring = { skill = 75, max = 75 } } })
    local p = c.arrows[2]
    t.eq(p and p.shown, true, "the profession frame is up")
    t.ok(N.ProfFeed.ALSO_SHORT ~= nil and N.ProfFeed.KIND_WORDS ~= nil, "the short form exists")
    -- Herbalism's herb line is picked (as before). Owner fault 2
    -- (2026-12-01) supersedes section 416 item 2 for the feed's own step:
    -- Alchemy's and Tailoring's lines no longer ride under the arrow.
    -- No herb node gathered on this map: a plain line says no place is
    -- known, right under the pick's own words (Nav/ProfFeed.lua F.NoPlace).
    t.eq(p and p.lines, {
        "Pick any herb you find (Herbalism 20 of 75)",
        "No Herbalism node place known yet",
    }, "the pick's own lines only")
    c.advance(0.1, 2)
    t.eq(p and type(p.drawn) == "table" and p.drawn.body, 0, "no needle: the pick has no place")
end

local FIRE = { kind = "go_station", text = "Cook 3 Test Fish at a fire", count = 3,
               target = { map = 1411, x = 0.45, y = 0.5 } }
local ORE = { kind = "gather", text = "Mine 4 Test Ore", count = 4,
              target = { map = 1411, x = 0.9, y = 0.5 } }
local TIER = { kind = "train_tier", text = "Train Zeta at Test Mentor" }

tests["prof all lines: a picked place keeps its needle; the others follow its label"] = function(t)
    local c = start({ professions = { "Cooking", "Mining", "Zeta" },
        skill = { Cooking = { skill = 40, max = 75 }, Mining = { skill = 60, max = 75 },
                  Zeta = { skill = 75, max = 75 } },
        plan = { Cooking = { FIRE }, Mining = { ORE }, Zeta = { TIER } } })
    local p = c.arrows[2]
    local l = p and p.lines or {}
    t.eq(l[1], FIRE.text, "the fire 50 yd away is picked, its label first")
    -- Owner fault 2 (2026-12-01): Mining's and the capped profession's
    -- lines no longer follow the pick under the needle; the distance
    -- line comes right after the pick's label.
    t.ok(type(l[2]) == "string" and l[2]:match("^50 yd") ~= nil, "then how far the pick is: " .. tostring(l[2]))
    t.eq(l[3], nil, "nothing after the distance line")
    c.advance(0.1, 2)
    t.ok(p and type(p.drawn) == "table" and p.drawn.body ~= 0, "the needle is drawn, at the pick")
end

-- Lead section 418 item 6: N.ProfChoose (Nav/ProfStep.lua) may pick the
-- older step (the trainer it knows) over the feed's training in words.
-- Owner fault 2 reopened (2026-12-01): the other professions' lines no
-- longer follow that step under the needle either — the owner's screen
-- showed exactly that stack (a station step's label and craft line,
-- then every other profession's errand).
local TRAIN = { kind = "train_tier", text = "Train Cooking at Test Tutor" }
local PICK = { kind = "buy_vendor", text = "Buy 2 Test Picks" }

local function tutor(map)
    return { ["Test Tutor"] = { map = map, x = 0.7, y = 0.5, roles = { trainer = true },
        trains = { Cooking = true }, factions = { Horde = true }, id = 4711, seen = 90, n = 1 } }
end

local function older(map)
    local c = start({ professions = { "Alchemy", "Cooking", "Mining" },
        skill = { Cooking = { skill = 75, max = 75 }, Mining = { skill = 30, max = 75 } },
        plan = { Cooking = { TRAIN }, Mining = { PICK } }, npcs = tutor(map) })
    return c
end

tests["prof all lines: the older trainer step with a place, and nothing after it but how far"] = function(t)
    local c = older(1411)
    local p = c.arrows[2]
    local l = p and p.lines or {}
    t.eq(l[1], "Cooking trainer", "the older step: the trainer it knows")
    for _, line in ipairs(l) do
        t.ok(line ~= N.ProfFeed.OPEN:format("Alchemy"), "no Alchemy errand under the needle")
        t.ok(line ~= PICK.text, "no Mining errand under the needle")
        t.ok(line ~= TRAIN.text, "no line for Cooking, the step covers it")
    end
    t.ok(type(l[2]) == "string" and l[2]:match("^%d+ yd") ~= nil, "then how far the trainer is: " .. tostring(l[2]))
    t.eq(l[3], nil, "nothing after the distance line")
    c.advance(0.1, 2)
    t.ok(p and type(p.drawn) == "table" and p.drawn.body ~= 0, "the needle is drawn, at the trainer")
end

tests["prof all lines: the older trainer step in words, and nothing after it"] = function(t)
    local c = older(1453)
    local p = c.arrows[2]
    t.eq(p and p.lines, {
        "Cooking trainer" .. N.PROF_OTHER_MAP,
    }, "the trainer on another map, with no other profession's errand after it")
    c.advance(0.1, 2)
    t.eq(p and type(p.drawn) == "table" and p.drawn.body, 0, "no needle: the step has no place")
end

return tests
