local _, ns = ...

-- End to end (S37): what is still worth doing here before leaving, on the
-- whole add-on with a fake client. The word lists the player's quests with
-- something left on this map; crossing into another zone says once what
-- was left behind. Lines of chat only. Made-up quests and places; not
-- tested in game.

local tests = {}

local MAP, NEXT = 1436, 1437

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
        [404] = { ObjectiveData = { { Type = "monster", Id = 9104 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
        [9104] = { name = "Far Thing", spawns = { [11] = { { 20, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP, [11] = NEXT })[area] end
    return db, zones
end

local BOARS = { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } }
local HERBS = { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" } } }
local FAR = { id = 404, title = "Far Things", objectives = { { text = "Far things: 0/1" } } }

local function boot(log)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    c.setMapSize(NEXT, 1000, 1000); c.setMapCont(NEXT, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(log or { BOARS, HERBS, FAR })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function said(c, text, from)
    for i = (from or 0) + 1, #(c.printed or {}) do
        if tostring(c.printed[i]):find(text, 1, true) then return c.printed[i] end
    end
    return nil
end

local function cross(c)
    c.setZone(1, NEXT); c.setPosition(NEXT, 0.9, 0.5)
    c.fire("ZONE_CHANGED_NEW_AREA")
    c.advance(1, 5)
end

local function problems(addon)
    local n = 0
    for _, p in ipairs(addon.problems:list()) do n = n + (p.count or 1) end
    return n
end

tests["zone left: the word lists what is left on this map and what is for elsewhere"] = function(t)
    local c, addon = boot()
    local before, base = #c.printed, problems(addon)
    c.slashes[ns.id.slash]("zone")
    t.ok(said(c, "Still worth doing here before you leave: 2 quests", before) ~= nil)
    t.ok(said(c, "Boars: 1 step left here", before) ~= nil)
    t.ok(said(c, "Herbs: 1 step left here", before) ~= nil)
    t.ok(said(c, "1 other quest is for somewhere else (after this zone).", before) ~= nil)
    t.ok(said(c, "route to walk them in order", before) ~= nil, "it says how to walk them")
    t.eq(said(c, "Far Things:", before), nil, "a quest for another map is not listed as here")
    t.eq(problems(addon), base, "nothing new went wrong")
end

tests["zone left: with nothing left here the word says the player can move on"] = function(t)
    local c = boot({ FAR })
    local before = #c.printed
    c.slashes[ns.id.slash]("zone")
    t.ok(said(c, ns.Nav.ZoneLeft.NONE, before) ~= nil)
    t.eq(said(c, "route to walk them", before), nil)
end

tests["zone left: crossing into another zone says once what was left behind"] = function(t)
    local c, addon = boot()
    local before, base = #c.printed, problems(addon)
    t.eq(said(c, "unfinished in the zone behind you"), nil, "nothing is said at login")
    cross(c)
    t.ok(said(c, "You left 2 quests unfinished in the zone behind you: Boars, Herbs.", before) ~= nil)
    local after = #c.printed
    c.fire("ZONE_CHANGED_NEW_AREA"); c.advance(1, 5)
    t.eq(said(c, "unfinished in the zone behind you", after), nil, "not said again in the same zone")
    t.eq(problems(addon), base, "nothing new went wrong")
end

tests["zone left: nothing left behind, or the setting off: nothing is said on leaving"] = function(t)
    local c = boot({ FAR })
    cross(c)
    t.eq(said(c, "unfinished in the zone behind you"), nil, "nothing was left")
    local addon
    c, addon = boot()
    addon.settings:set(ns.Nav.LEAVING_SETTING, false)
    cross(c)
    t.eq(said(c, "unfinished in the zone behind you"), nil, "the setting is off")
end

-- The zone named (client.mapName): the same lines with the zone's name in
-- them. Made-up names.
local function named(log)
    local c, addon = boot(log)
    c.setMapName(MAP, "Westfall"); c.setMapName(NEXT, "Duskwood")
    return c, addon
end

tests["zone left: where the client names the map, the word names the zone"] = function(t)
    local c, addon = named()
    local before, base = #c.printed, problems(addon)
    c.slashes[ns.id.slash]("zone")
    t.ok(said(c, "Still worth doing in Westfall before you leave: 2 quests", before) ~= nil)
    t.ok(said(c, "Boars: 1 step left here", before) ~= nil)
    t.eq(said(c, "Still worth doing here", before), nil)
    t.eq(problems(addon), base, "nothing new went wrong")
    c = named({ FAR })
    before = #c.printed
    c.slashes[ns.id.slash]("zone")
    t.ok(said(c, "Nothing is left for your quests in Westfall: you can move on.", before) ~= nil)
end

tests["zone left: crossing names the zone that was left, not the one entered"] = function(t)
    local c, addon = named()
    local before, base = #c.printed, problems(addon)
    cross(c)
    t.ok(said(c, "You left 2 quests unfinished in Westfall: Boars, Herbs. Go back for them, or carry on.", before) ~= nil)
    t.eq(said(c, "Duskwood", before), nil)
    t.eq(problems(addon), base, "nothing new went wrong")
end

tests["zone left: a name that is not a plain short string is not said"] = function(t)
    local Z = ns.Nav.ZoneLeft
    t.eq(Z.Named("Westfall"), "Westfall")
    for _, bad in ipairs({ "", "50%s", "|cffff0000Red", "two" .. string.char(10) .. "lines", string.rep("x", Z.NAME_MAX + 1) }) do
        t.eq(Z.Named(bad), nil, bad)
    end
    t.eq(Z.Named(7), nil)
    t.eq(Z.Lines({}, 0, "50%s")[1], Z.NONE)
    t.eq(Z.Lines({ { title = "Boars", steps = 1 } }, 0, "Westfall")[1], "Still worth doing in Westfall before you leave: 1 quest")
    t.eq(Z.Notice({ { title = "Boars" } }, "Westfall"), "You left 1 quest unfinished in Westfall: Boars. Go back for it, or carry on.")
    t.eq(Z.Notice({ { title = "Boars" } }, nil), Z.LEFT_ONE:format("Boars"))
    t.eq(Z.Notice({}, "Westfall"), nil)
end

-- FLOW-PARITY B-33: training left behind is said on leaving, as Flow's
-- Leaving.lua lists training and profession work, not only quests.
-- Lead section 1015 (ruling A): every due training item, wherever its
-- trainer stands (Flow's L.Checklist has no zone test, Leaving.lua:33-39),
-- the trainer named where one is saved; in our own words.
local NEW = { "Charge", "Rend", "Hamstring", "Thunder Clap" }
local OLD = { "Attack", "Battle Stance", "Heroic Strike", "Battle Shout", "Sunder Armor" }

local function trainerSeen(c, map)
    c.setLevel(10)
    local id = 100
    for _, n in ipairs(NEW) do id = id + 1; c.setSpellId(n, id); c.setSpell(id, { known = false }) end
    for _, n in ipairs(OLD) do id = id + 1; c.setSpellId(n, id); c.setSpell(id, { known = true }) end
    c.setPosition(map, 0.66, 0.42)
    c.setTrainer({ npc = "Ander Germaine", services = { { name = "Charge", state = "available" } } })
    c.fire("TRAINER_SHOW")
    c.setTrainer(nil); c.fire("TRAINER_CLOSED")
    c.setPosition(MAP, 0.5, 0.5)
    c.advance(ns.Nav.ZoneLeft.EVERY + 1, 10)
end

tests["zone left: class training waiting is said once on leaving the zone"] = function(t)
    local c, addon = boot({ FAR })
    trainerSeen(c, MAP)
    local before, base = #c.printed, problems(addon)
    cross(c)
    t.ok(said(c, "Training still waits: 4 new class spells at Ander Germaine.", before) ~= nil,
        "the training waiting is named")
    local after = #c.printed
    c.fire("ZONE_CHANGED_NEW_AREA"); c.advance(1, 5)
    t.eq(said(c, "Training still waits", after), nil, "not said again in the same zone")
    t.eq(problems(addon), base, "nothing new went wrong")
end

tests["zone left: a trainer on another map is still named (ruling A); the setting off: no training line"] = function(t)
    local c = boot({ FAR })
    trainerSeen(c, NEXT)
    local before = #c.printed
    cross(c)
    t.ok(said(c, "4 new class spells at Ander Germaine", before) ~= nil,
        "the trainer stands elsewhere and the training is still said")
    local addon
    c, addon = boot({ FAR })
    trainerSeen(c, MAP)
    addon.settings:set(ns.Nav.LEAVING_SETTING, false)
    before = #c.printed
    cross(c)
    t.eq(said(c, "Training still waits", before), nil, "the setting is off")
end

tests["zone left B-33: the training list, in our words, up to six"] = function(t)
    local Z = ns.Nav.ZoneLeft
    if type(Z.Training) ~= "function" then return t.ok(false, "no Z.Training") end
    t.eq(Z.Training({ count = 4, name = "Ander" }, { { prof = "Cooking", trainer = "Bob" }, { prof = "Mining" } }),
        { "4 new class spells at Ander", "the next Cooking rank at Bob", "the next Mining rank (no trainer seen yet)" })
    t.eq(Z.Training({ count = 1 }, {}), { "1 new class spell (no trainer seen yet)" })
    t.eq(Z.Training(nil, nil), {})
    t.eq(Z.Training({ count = 0, name = "Ander" }, {}), {}, "nothing waiting")
    local many = {}
    for i = 1, 8 do many[i] = { prof = "Prof" .. i } end
    local list = Z.Training(nil, many)
    t.eq(#list, 6, "six at most")
    t.eq(list[6], Z.MORE:format("the next Prof6 rank (no trainer seen yet)", 2), "then how many more")
    -- Said after crossing, and before leaving.
    t.eq(Z.WorkNotice({ "the next Cooking rank at Bob" }, "Westfall"),
        "Training still waits after Westfall: the next Cooking rank at Bob.")
    t.eq(Z.WorkNotice({}, "Westfall"), nil)
end

-- B-33 (lead section 1015): every profession due, with its trainer of your
-- faction named, wherever it stands. Fails before: only the profession
-- arrow's one step was read.
tests["zone left B-33: every profession due is listed, its trainer named"] = function(t)
    local N = ns.Nav
    if type(N.ProfDueList) ~= "function" then return t.ok(false, "no N.ProfDueList") end
    local readings = { Cooking = { skill = 75, max = 75 }, Mining = { skill = 75, max = 75 },
                       Fishing = { skill = 40, max = 75 } }
    local npcs = {
        Bob = { trains = { Cooking = true }, factions = { Alliance = true }, map = NEXT, x = 0.5, y = 0.5 },
        Gor = { trains = { Mining = true }, factions = { Horde = true }, map = MAP, x = 0.5, y = 0.5 },
    }
    local here = { position = { map = MAP, x = 0.5, y = 0.5 }, faction = "Alliance", level = 20 }
    t.eq(N.ProfDueList(readings, npcs, nil, here),
        { { prof = "Cooking", trainer = "Bob" }, { prof = "Mining" } },
        "Fishing not due; Mining's only trainer is of the other faction: none named")
end

-- B-33 (lead section 982), as Flow's Leaving.lua L.Due (:43-46) and its
-- reset (:53-54): the work line is said before you leave, when the route's
-- next step is on another map than yours; once for that map, and again only
-- after you have been somewhere else. Then nothing is said again on
-- crossing. Fails before: it was said only after crossing, with words that
-- said "before you go on".
tests["zone left B-33: due before leaving when the next step is elsewhere, once"] = function(t)
    local Z = ns.Nav.ZoneLeft
    t.eq(type(Z.LeaveDue), "function")
    if type(Z.LeaveDue) ~= "function" then return end
    t.eq(Z.LeaveDue(MAP, NEXT, nil), true, "next step elsewhere")
    t.eq(Z.LeaveDue(MAP, NEXT, MAP), false, "said for this map already")
    t.eq(Z.LeaveDue(MAP, MAP, nil), false, "next step here")
    t.eq(Z.LeaveDue(MAP, nil, nil), false, "next step not known")
    t.eq(Z.LeaveDue(nil, NEXT, nil), false, "where you are not known")
    t.eq(Z.LeaveNotice({ "the next Cooking rank at Bob" }, "Westfall"),
        "Before you go on from Westfall, training waits: the next Cooking rank at Bob.")
    t.eq(Z.LeaveNotice({ "the next Cooking rank at Bob" }, nil), "Before you go on, training waits: the next Cooking rank at Bob.")
    t.eq(Z.LeaveNotice({}, "Westfall"), nil)
end

tests["zone left B-33: the work line is said before you leave, and not again on crossing"] = function(t)
    local Z = ns.Nav.ZoneLeft
    if type(Z.LeaveDue) ~= "function" then return t.ok(false, "no LeaveDue") end
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, { learned = { places = { npcs = {
        Bob = { trains = { Cooking = true }, factions = { Alliance = true }, map = NEXT, x = 0.5, y = 0.5 } } } } })
    c.setSaved(ns.id.charDB, { learned = { facts = { profSkill = {
        Cooking = { skill = 75, max = 75 }, Mining = { skill = 75, max = 75 } } } } })
    c.setFaction("Alliance"); c.setLevel(20)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5)
    c.setQuestLog({})
    local k = ns.Kernel({}, c)
    local next = { label = "Far Things", place = { map = NEXT, x = 0.5, y = 0.5 } }
    k:Module({ name = "tripRoute", provides = { Step = function() return next end } })
    k:Module({ name = "classTrainerStep", provides = { Step = function()
        return { label = "Class trainer: Ander", name = "Ander", count = 4, place = { map = MAP } } end } })
    -- The profession arrow's step is a gathering node here: never listed
    -- as training (lead section 1015). Fails before: "Mining node" was.
    k:Module({ name = "profStep", provides = { Step = function()
        return { label = "Mining node", place = { map = MAP, x = 0.4, y = 0.4 } } end } })
    Z.Declare(k, nil)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN")
    local before = #c.printed
    c.advance(Z.EVERY + 1, 10)
    t.ok(said(c, "Before you go on, training waits: 4 new class spells at Ander, the next Cooking rank at Bob,"
        .. " the next Mining rank (no trainer seen yet).", before) ~= nil, "said before leaving, every item")
    t.eq(said(c, "Mining node", before), nil, "never a gathering node")
    local after = #c.printed
    c.advance(Z.EVERY + 1, 10)
    t.eq(said(c, "training waits", after), nil, "once")
    c.setZone(1, NEXT); c.setPosition(NEXT, 0.9, 0.5)
    c.fire("ZONE_CHANGED_NEW_AREA"); c.advance(1, 5)
    t.eq(said(c, "Training still waits", after), nil, "not said again on crossing")
end

return tests
