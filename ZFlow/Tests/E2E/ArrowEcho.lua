local _, ns = ...
-- Lead section 476 (echo): the profession arrow is the quest arrow's echo.
-- Through the real entry: the whole add-on on a fake client. Within 30
-- degrees of the quest arrow's bearing the echo nests 12 px under it;
-- beyond, it slides down to its slot. Never a third arrow. The quest
-- arrow keeps its own colours; the echo goes dim far to bright near in
-- purple. Made-up recipes, items and places. Offline test only: Needs game test.
local tests = {}
local N = ns.Nav

local ORE, BAR, BELT_ITEM = 1, 2, 50
local HERE = 1411

local function setup(c, account, char)
    c.setSaved(ns.id.accountDB, account); c.setSaved(ns.id.charDB, char)
    c.setScreen(1024, 768); c.setZone(1, HERE); c.setFacing(0); c.setFaction("Horde")
    c.setPosition(HERE, 0.5, 0.5); c.setMapSize(HERE, 1000, 500); c.setMapCont(HERE, 1)
    c.setItemInfo({ [ORE] = { name = "Test Ore" }, [BAR] = { name = "Test Bar" }, [BELT_ITEM] = { name = "Test Belt" } })
    c.setBagItems({ { item = BAR, count = 6 } })
    c.setProfessions({ "Blacksmithing" })
    c.setSkillRanks({ Blacksmithing = { rank = 50, max = 75 } })
    c.setRecipeSchematic(901, { makes = BELT_ITEM, yield = 1, mats = { [BAR] = 2 } })
    local db = {}
    function db.GetQuest(id) if id == 303 then return { ObjectiveData = { { Type = "monster", Id = 9002 } } } end end
    function db.GetNPC(id) if id == 9002 then return { name = "Far Wolf", spawns = { [12] = { { 50, 30 } } } } end end
    local zones = {}
    function zones.GetUiMapIdByAreaId(a) return ({ [12] = HERE })[a] end
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog({ { id = 303, title = "Wolves", objectives = { { text = "Wolves slain: 0/4" } } } })
end

-- A first session: an anvil seen earlier, the profession window opened
-- once. -> the saved tables a second login starts from.
local function firstSession()
    local c = ns.make.fakeClient()
    setup(c, { learned = { keyStations = { { kind = "anvil", map = HERE, x = 0.6, y = 0.5 } } } }, {})
    ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    c.setRecipes({ profession = 164, name = "Blacksmithing", skill = 50, max = 75,
        recipes = { { id = 901, name = "Test Belt", learned = true, difficulty = "optimal" } } })
    c.fire("TRADE_SKILL_SHOW"); c.fire("TRADE_SKILL_LIST_UPDATE"); c.advance(2, 8)
    c.setRecipes(nil); c.fire("TRADE_SKILL_CLOSE"); c.advance(1, 4)
    return c.saved(ns.id.accountDB), c.saved(ns.id.charDB)
end

local function start(x, y)
    local account, char = firstSession()
    local c = ns.make.fakeClient()
    setup(c, account, char)
    c.setPosition(HERE, x, y)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(3, 60)
    return c, addon
end

local function near(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for i = 1, 3 do
        if type(a[i]) ~= "number" or math.abs(a[i] - b[i]) > 0.02 then return false end
    end
    return true
end

local function shownCount(c)
    local n = 0
    for _, h in ipairs(c.arrows) do if h.shown then n = n + 1 end end
    return n
end

-- From (0.5, 0.9) the wolves (0.5, 0.3) are north and the anvil
-- (0.6, 0.5) some 27 degrees east of north: within the nest.
tests["arrow echo: within 30 degrees the echo nests 12 px under the quest arrow"] = function(t)
    local c, addon = start(0.5, 0.9)
    local q, p = c.arrows[1], c.arrows[2]
    t.eq(q.shown, true, "the quest arrow")
    t.eq(p.shown, true, "the echo")
    t.eq(p.point[3], q.point[3], "same pivot column")
    t.eq(q.point[4] - p.point[4], N.ECHO_OFFSET, "nested, its edge peeking out")
    t.eq(p.under, true, "behind the quest arrow")
    t.eq(p.lookIs, "pointer", "the quest arrow's chevron")
end

-- From (0.5, 0.5) the wolves are north and the anvil east: 90 degrees.
tests["arrow echo: beyond 30 degrees the echo slides down to its slot"] = function(t)
    local c, addon = start(0.5, 0.5)
    local q, p = c.arrows[1], c.arrows[2]
    t.eq(p.shown, true, "the echo")
    t.eq(p.point[3], q.point[3], "straight down, same column")
    t.eq(q.point[4] - p.point[4], N.EchoSlot(56), "in its slot, clear of the quest arrow")
end

tests["arrow echo: never three arrows, nested or in the slot"] = function(t)
    local c = start(0.5, 0.9)
    t.eq(shownCount(c), 2, "nested")
    c.setPosition(HERE, 0.5, 0.5); c.advance(3, 60)
    t.eq(shownCount(c), 2, "in the slot")
end

tests["arrow echo: the quest arrow keeps its own distance colour"] = function(t)
    local c = start(0.5, 0.5)
    local r, g, b = N.ArrowColor("zone", 100)
    t.ok(near(c.arrows[1].drawn.colour, { r, g, b }), "the quest colour for 100 yards")
    local pr, pg, pb = N.ArrowColor("zone", 100, N.ECHO_PALETTE)
    t.ok(not near(c.arrows[1].drawn.colour, { pr, pg, pb }), "never the echo purple")
end

tests["arrow echo: purple, dim far and bright near, never one flat colour"] = function(t)
    local c = start(0.5, 0.5)
    local far = c.arrows[2].drawn.colour
    local fr, fg, fb = N.ArrowColor("zone", 100, N.ECHO_PALETTE)
    t.ok(near(far, { fr, fg, fb }), "the echo purple for 100 yards")
    far = { far[1], far[2], far[3] }
    c.setPosition(HERE, 0.56, 0.5); c.advance(5, 100)
    local nr, ng, nb = N.ArrowColor("zone", 40, N.ECHO_PALETTE)
    local nearC = c.arrows[2].drawn.colour
    t.ok(near(nearC, { nr, ng, nb }), "the echo purple for 40 yards")
    t.ok(not near(nearC, far), "near is not the far colour")
    t.ok(nearC[1] + nearC[2] + nearC[3] > far[1] + far[2] + far[3], "brighter near")
    nearC = { nearC[1], nearC[2], nearC[3] }
    c.setPosition(HERE, 0.59, 0.5); c.advance(5, 100)
    local here = c.arrows[2].drawn.colour
    t.ok(near(here, N.ECHO_PALETTE.here), "arrived: the echo's own lightest step")
    t.ok(not near(here, nearC), "arrived is its own step, not the near colour")
end

return tests
