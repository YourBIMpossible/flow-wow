local _, ns = ...
-- Lead section 467, lane A display words, against Flow (origin/zflow):
--   A1-14  the corpse run (Flow N:ShowCorpse): "Your corpse" over
--          "Release your spirit, then follow the red arrow" while not
--          released, over "On another map: follow the graveyard path"
--          when the corpse is elsewhere, over "Here: resurrect" at it.
--   A1-16  quests in the log and no Questie: "No directions yet" over
--          "Install Questie + QuestieDB for quest locations".
--   A1-09  an objective spread over several points: "Look around here"
--          within 45 yd of the nearest one (Flow AREA), not the yards.
--   A1-38  the waypoint hint in chat the first two times the add-on
--          starts for this account, never on the third.
-- Whole add-on loaded the way the game loads it (ns.offline.addon) on a
-- fake client; made-up places, quests and names. Not tested in game.
-- Fails before (f31dd929): each of these lines is missing or worded
-- otherwise ("Corpse", "corpse is on another map", "you're here", "No
-- route known to this objective", "30 yd E", no hint).
local tests = {}
local A = ns.Arrow

local MAP = 1411

-- opts: account (saved), log, questie (QuestieDB stand-in), dead, ghost,
-- corpse ({ x, y } on MAP, or false).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local account = opts.account or { layout = { arrowIntroSeen = true, wayTips = 2 } }
    c.setSaved(ns.id.accountDB, account)
    c.setScreen(1024, 768)
    c.setZone(1, MAP); c.setFacing(0); c.setFaction("Horde")
    c.setPosition(MAP, 0.5, 0.5); c.setMapSize(MAP, 1000, 500)
    if opts.log then c.setQuestLog(opts.log) end
    if opts.questie then
        c.setQuestieModule("QuestieDB", opts.questie)
        c.setQuestieModule("ZoneDB", { GetUiMapIdByAreaId = function(_, area) return ({ [12] = MAP })[area] end })
    end
    if opts.dead ~= nil then c.setDead(opts.dead) end
    if opts.ghost ~= nil then c.setGhost(opts.ghost) end
    if opts.corpse == false then c.setCorpse(false)
    elseif opts.corpse then c.setCorpse(MAP, opts.corpse[1], opts.corpse[2]) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

local function said(c) return c.arrows[1].lines end

-- Quest 101's boars: spawns at the given map shares (x, y in hundredths).
local function questie(spawns)
    local db = {}
    function db.GetQuest(id)
        if id == 101 then return { ObjectiveData = { { Type = "monster", Id = 9001 } } } end
        return nil
    end
    function db:GetNPC(id)
        if id == 9001 then return { name = "Young Boar", spawns = { [12] = spawns } } end
        return nil
    end
    return db
end

local BOARS = { { id = 101, title = "Boar Trouble", objectives = { { text = "Young Boar slain: 2/8" } } } }

tests["arrow words: dead, not released: your corpse, release, then follow the red arrow"] = function(t)
    local c = start({ dead = true, ghost = false })
    t.eq(said(c), { "Your corpse", "Release your spirit, then follow the red arrow" })
end

tests["arrow words: a ghost with the corpse on another map: follow the graveyard path"] = function(t)
    local c = start({ dead = true, ghost = true, corpse = false })
    t.eq(said(c), { "Your corpse", "On another map: follow the graveyard path" })
end

tests["arrow words: a ghost at the corpse: here, resurrect"] = function(t)
    local c = start({ dead = true, ghost = true, corpse = { 0.51, 0.5 } })
    t.eq(said(c), { "Your corpse", "Here: resurrect" })
end

tests["arrow words: quests and no Questie: no directions yet, install Questie"] = function(t)
    local c = start({ log = { { id = 101, title = "A Made-up Errand", objectives = {} } } })
    t.eq(said(c), { "No directions yet", "Install Questie + QuestieDB for quest locations" })
    t.eq(A.NO_DIRECTIONS, "No directions yet")
end

tests["arrow words: an empty log with no Questie still says no quest tracked"] = function(t)
    local c = start({ log = {} })
    t.eq(said(c), { A.NO_QUEST })
end

tests["arrow words: 30 yd from the nearest of several spawns: look around here"] = function(t)
    -- About the quest arrow's own pick (the nearest spawn): the route walk
    -- off (A1-24, lead section 739).
    local c = start({ log = BOARS, questie = questie({ { 53, 50 }, { 90, 50 } }),
        account = { layout = { arrowIntroSeen = true, wayTips = 2 }, settings = { nav = { routeWalk = false } } } })
    t.eq(said(c), { "Boar Trouble", "Young Boar slain: 2/8", "Look around here" })
end

tests["arrow words A1-09: 35 yd from the nearest of several spawns: the ring, and look around here"] = function(t)
    local c = start({ log = BOARS, questie = questie({ { 53.5, 50 }, { 90, 50 } }),
        account = { layout = { arrowIntroSeen = true, wayTips = 2 }, settings = { nav = { routeWalk = false } } } })
    t.eq(said(c), { "Boar Trouble", "Young Boar slain: 2/8", "Look around here" })
    t.eq(c.arrows[1].drawn.arrived, true, "35 yd: in the area, so the arrow is the pulsing ring")
end

tests["arrow words A1-09: 60 yd from the nearest of several spawns: no ring, and not the area words"] = function(t)
    local c = start({ log = BOARS, questie = questie({ { 56, 50 }, { 90, 50 } }),
        account = { layout = { arrowIntroSeen = true, wayTips = 2 }, settings = { nav = { routeWalk = false } } } })
    local l = said(c)
    t.eq(l[3] ~= nil, true, "a distance line is said")
    if l[3] ~= nil then t.ok(l[3]:find("^60 yd") ~= nil, "60 yd: the yards, got " .. tostring(l[3])) end
    t.eq(c.arrows[1].drawn.arrived, false, "60 yd: outside the area, so no ring")
end

tests["arrow words A1-09: an ordinary step on its point: the ring, and you're here"] = function(t)
    local c, addon = start({ log = BOARS, questie = questie({ { 50, 50 } }),
        account = { layout = { arrowIntroSeen = true, wayTips = 2 }, settings = { nav = { routeWalk = false } } } })
    addon.settings:set(ns.Nav.MobHopStep.SETTING, false)
    c.advance(1, 4)
    t.eq(said(c), { "Boar Trouble", "Young Boar slain: 2/8", A.HERE_TEXT })
    t.eq(c.arrows[1].drawn.arrived, true, "on the point: the arrow is the ring, as before")
end

tests["arrow words: one spawn 30 yd away is a point, not an area: the yards"] = function(t)
    local c = start({ log = BOARS, questie = questie({ { 53, 50 } }) })
    local l = said(c)
    t.eq(l[3] ~= nil and l[3]:find("^30 yd") ~= nil, true, tostring(l[3]))
end

tests["arrow words: the waypoint hint the first two times, never the third"] = function(t)
    local function hinted(c)
        for _, line in ipairs(c.printed) do
            if tostring(line):find(ns.Nav.WayTips.TEXT, 1, true) then return true end
        end
        return false
    end
    local c1 = start({ account = { layout = { arrowIntroSeen = true } } })
    t.eq(hinted(c1), true, "first")
    t.eq(c1.saved(ns.id.accountDB).layout.wayTips, 1)
    local c2 = start({ account = { layout = { arrowIntroSeen = true, wayTips = 1 } } })
    t.eq(hinted(c2), true, "second")
    t.eq(c2.saved(ns.id.accountDB).layout.wayTips, 2)
    local c3 = start({ account = { layout = { arrowIntroSeen = true, wayTips = 2 } } })
    t.eq(hinted(c3), false, "third: not said")
    t.ok(ns.Nav.WayTips.TEXT:find("/way <x> <y>", 1, true) ~= nil, "it names the command")
end

-- A1-17 (lead sections 1052, 1053): at the quest's place, a nameplate of
-- one of its mobs on screen: the arrow's last line names it (the lead's
-- Arrow.THERE_TEXT, through Nav/PlateThere.lua and UI/PlateQuests.lua
-- There). The arrow does not turn: Forever keeps plate positions from
-- add-ons. A corpse step keeps its own words. The arrow names it only once
-- you have arrived (Arrow.lua's arrived branch; in the area it keeps "Look
-- around here", Lazy's CH1), so the player stands on the boar's one spawn.
-- Group to group (A2-25) is switched off so the words are the plain ones.
-- Fails before: the line stayed "you're here".
local function boarPlate(c, name)
    c.setCanAttack("nameplate1", true)
    c.setPlateCreature("nameplate1", 9001)
    c.setPlateName("nameplate1", name)
    c.addPlate("nameplate1")
    c.advance(1, 4)
end

tests["arrow words A1-17: at the quest's place with a boar's plate in view: In view, its name"] = function(t)
    local c, addon = start({ log = BOARS, questie = questie({ { 50, 50 } }),
        account = { layout = { arrowIntroSeen = true, wayTips = 2 }, settings = { nav = { routeWalk = false } } } })
    addon.settings:set(ns.Nav.MobHopStep.SETTING, false)
    c.advance(1, 4)
    t.eq(said(c), { "Boar Trouble", "Young Boar slain: 2/8", A.HERE_TEXT }, "on the spot, no plate yet")
    boarPlate(c, "Young Boar")
    t.eq(said(c), { "Boar Trouble", "Young Boar slain: 2/8", A.THERE_TEXT:format("Young Boar") })
    c.setPlateDead("nameplate1", true)
    c.advance(1, 4)
    t.eq(said(c)[3], A.HERE_TEXT, "a dead boar is not named")
end

tests["arrow words A1-17: a ghost at the corpse keeps its words with a boar's plate in view"] = function(t)
    local c = start({ dead = true, ghost = true, corpse = { 0.51, 0.5 }, log = BOARS,
        questie = questie({ { 53, 50 }, { 90, 50 } }) })
    boarPlate(c, "Young Boar")
    t.eq(said(c), { "Your corpse", "Here: resurrect" })
end

return tests
