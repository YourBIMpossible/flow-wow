local _, ns = ...

-- Tests for owner fault F8 (b2) (lead sections 1162, 1163; Zen-3's
-- findings §3 (b)): "Choose where to quest...", the arrow menu's list of
-- zones (Nav/ZoneFilter.lua) and quest lines (Nav/Focus.lua). The zone
-- filter, the custom route, the trip route and the arrow are stand-ins
-- here that record what they are asked; their own tests cover them. Every
-- zone and quest here is made up.

local tests = {}

local function QC() return ns.Nav.QuestChoice end

local LOG = {
    { id = 101, title = "Test Wolves", objectives = { { text = "Wolf slain: 0/8", done = false } } },
    { id = 102, title = "Test Letter", objectives = { { text = "Read it", done = false } } },
    { id = 103, title = "Test Failed", failed = true, objectives = {} },
}

local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setQuestLog(LOG)
    c.setZone(1, 10)
    c.setMapInfo(10, { name = "Test Vale" })
    c.setMapInfo(20, { name = "Test Hills" })
    c.setMapInfo(30, { name = "Test Marsh" })
    local k = ns.Kernel({}, c)
    local rec = { selected = opts.selected, first = opts.first == true, lines = opts.lines or {},
        set = {}, adds = {}, removes = {}, replans = 0, redraws = 0, settings = {} }
    k:Module({ name = "zoneFilter", provides = {
        Selected = function()
            if rec.selected == nil or next(rec.selected) == nil then return nil end
            local out = {}
            for z in pairs(rec.selected) do out[z] = true end
            return out
        end,
        SetZoneOn = function(zone, on)
            rec.set[#rec.set + 1] = { zone, on }
            rec.selected = rec.selected or {}
            if on then rec.selected[zone] = true else rec.selected[zone] = nil end
            return true
        end,
        First = function() return rec.first end,
    } })
    k:Module({ name = "focus", provides = {
        Quests = function()
            local out = {}
            for _, id in ipairs(rec.lines) do out[id] = true end
            return out
        end,
        Add = function(id) rec.adds[#rec.adds + 1] = id; rec.lines[#rec.lines + 1] = id; return "x" end,
        RemoveLine = function(id) rec.removes[#rec.removes + 1] = id; return true end,
    } })
    k:Module({ name = "tripRoute", provides = {
        Replan = function() rec.replans = rec.replans + 1 end,
        View = function() return { zones = opts.routeZones or {} } end,
    } })
    k:Module({ name = "arrow", provides = { Redraw = function() rec.redraws = rec.redraws + 1 end } })
    local api = QC().Declare(k)
    ns.Settings.Rows.Declare(k)   -- the "first" setting's row
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    return { c = c, k = k, api = api, rec = rec }
end

local function byKey(items, key)
    for _, it in ipairs(items) do if it.key == key then return it end end
    return nil
end

local function keys(items)
    local out = {}
    for i, it in ipairs(items) do out[i] = it.key end
    return out
end

-- ------------------------------------------------------------ pure
tests["quest choice: zones first, ticked when picked, then here, all, first, then the quest lines"] = function(t)
    local items = QC().Items({
        zones = { { zone = 20, name = "Test Hills" }, { zone = 10, name = "Test Vale" } },
        selected = { [10] = true }, here = 10, first = true,
        quests = { { id = 101, title = "Test Wolves" }, { id = 102, title = "Test Letter" } },
        lines = { [102] = true },
    })
    t.eq(keys(items), { "zone.20", "zone.10", "zone.here", "zone.all", "zone.first", "line.101", "line.102" })
    t.eq(byKey(items, "zone.10"), { key = "zone.10", text = "Test Vale", checked = true })
    t.eq(byKey(items, "zone.20").checked, false)
    t.eq(byKey(items, "zone.first").checked, true)
    t.eq(byKey(items, "zone.here").text, QC().HERE)
    t.eq(byKey(items, "zone.all").text, QC().ALL)
    t.eq(byKey(items, "line.102"), { key = "line.102", text = "Test Letter", checked = true })
    t.eq(byKey(items, "line.101").checked, false)
end

tests["quest choice: nothing picked, every zone is ticked"] = function(t)
    local items = QC().Items({ zones = { { zone = 10, name = "Test Vale" } }, selected = nil })
    t.eq(byKey(items, "zone.10").checked, true)
    t.eq(byKey(items, "zone.all").checked, true, "every zone is yours")
    t.eq(QC().Items(nil)[1].key, "zone.here", "no deps: the plain rows still")
end

tests["quest choice: at most fifteen quest lines"] = function(t)
    local quests = {}
    for i = 1, 20 do quests[i] = { id = i, title = "Test " .. i } end
    local items = QC().Items({ quests = quests })
    local n = 0
    for _, it in ipairs(items) do if it.key:sub(1, 5) == "line." then n = n + 1 end end
    t.eq(n, QC().MAX)
end

-- ------------------------------------------------------------ module
tests["quest choice module: the zones are here, the picks and the route's, named; failed quests left out"] = function(t)
    local w = start({ selected = { [20] = true }, routeZones = { { map = 30, name = "Test Marsh" } } })
    local items = w.api.Items()
    t.eq(byKey(items, "zone.10").text, "Test Vale")
    t.eq(byKey(items, "zone.20").checked, true)
    t.eq(byKey(items, "zone.30").checked, false)
    t.ok(byKey(items, "line.101") ~= nil, "a log quest")
    t.eq(byKey(items, "line.103"), nil, "failed")
end

tests["quest choice module: a zone turns on and off, then the route is planned again and the arrow redrawn"] = function(t)
    local w = start({ selected = { [10] = true } })
    t.eq(w.api.Do("zone.20"), true)
    t.eq(w.rec.set[#w.rec.set], { 20, true })
    t.eq(w.api.Do("zone.20"), true)
    t.eq(w.rec.set[#w.rec.set], { 20, false })
    t.ok(w.rec.replans >= 2, "planned again")
    t.ok(w.rec.redraws >= 2, "drawn again")
end

tests["quest choice module: the zone you are in always stays"] = function(t)
    local w = start({ selected = { [10] = true, [20] = true } })
    local before = #w.rec.set
    t.eq(w.api.Do("zone.10"), false)
    t.eq(#w.rec.set, before, "nothing changed")
end

tests["quest choice module: with every zone yours, leaving one out picks the rest"] = function(t)
    local w = start({ selected = nil, routeZones = { { map = 20 }, { map = 30 } } })
    t.eq(w.api.Do("zone.30"), true)
    t.eq(w.rec.selected, { [10] = true, [20] = true })
end

tests["quest choice module: here and all"] = function(t)
    local w = start({ selected = { [20] = true, [30] = true } })
    t.eq(w.api.Do("zone.here"), true)
    t.eq(w.rec.selected, { [10] = true })
    t.eq(w.api.Do("zone.all"), true)
    t.eq(w.rec.selected, {}, "nothing picked: every zone")
end

tests["quest choice module: first switches the setting"] = function(t)
    local w = start()
    t.eq(w.api.Do("zone.first"), true)
    t.eq(w.k.settings:get(ns.Nav.ZoneFilter.SETTING), true)
    t.eq(w.api.Do("zone.first"), true)
    t.eq(w.k.settings:get(ns.Nav.ZoneFilter.SETTING), false)
end

tests["quest choice module: a quest line joins the custom route, and leaves it"] = function(t)
    local w = start()
    t.eq(w.api.Do("line.101"), true)
    t.eq(w.rec.adds, { 101 })
    t.eq(w.api.Do("line.101"), true)
    t.eq(w.rec.removes, { 101 })
    t.ok(w.rec.redraws >= 2)
    t.eq(w.api.Do("line.999"), false, "not in the log")
    t.eq(w.api.Do("pick.101"), nil, "not ours")
end

return tests
