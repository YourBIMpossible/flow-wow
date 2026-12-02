local _, ns = ...

-- Choose where to quest (owner fault F8 (b2), lead sections 1162, 1163;
-- Zen-3's findings §3 (b)): the list behind the arrow menu's "Choose where
-- to quest..." row (the row itself is the lead's, in UI/ArrowMenu.lua).
-- Flow b657e6e5 had the route menu's Zones list, one tick per zone, with
-- all / current zone and "Finish the selected zones first" (Modules/Nav/
-- Nav.lua N.SetZoneOn :892, its items :1080-1110; Modules/Menu.lua :530),
-- and "Go here next" for a quest line (Nav.lua :3115-3143). Here the same
-- choices go through Z-Flow's own modules, in our own words:
--   zones        Nav/ZoneFilter.lua (Selected, SetZoneOn, First; the
--                setting ZF.SETTING)
--   quest lines  Nav/Focus.lua (Quests, Add, RemoveLine): the custom route
-- After a change the route is planned again (tripRoute.Replan) and the
-- arrow drawn again (arrow.Redraw). Look only: nothing in the game is
-- changed.
--
--   QC.Items(deps) -> items   pure
--     deps = { zones = { { zone, name } }, selected = { [zone] = true } or
--              nil (every zone yours), here = zone or nil, first = bool,
--              quests = { { id, title } }, lines = { [id] = true } }
--     items, in this order: "zone.<zone>" per zone (checked when picked;
--     all checked when nothing is picked), "zone.here", "zone.all"
--     (checked when nothing is picked), "zone.first" (checked with the
--     setting on), then "line.<id>" per quest, at most QC.MAX (checked
--     when it is on the custom route)
--   QC.Declare(k) -> api, module "questChoice" providing Items, Do:
--     api.Items()      the items, read now
--     api.Do(key)      true when done, false when it could not be (the
--                      zone you are in always stays; a quest not in the
--                      log), nil for a key that is not ours

ns.Nav = ns.Nav or {}
local QC = {}
ns.Nav.QuestChoice = QC

QC.NAME = "questChoice"
QC.MAX = 15
QC.HERE = "Only the zone I am in"
QC.ALL = "Every zone"
QC.FIRST = "Picked zones first, then the others"

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

function QC.Items(deps)
    if type(deps) ~= "table" then deps = {} end
    local out = {}
    local selected = deps.selected
    if type(selected) == "table" and next(selected) == nil then selected = nil end
    local zoneList = deps.zones
    if type(zoneList) ~= "table" then zoneList = {} end
    for _, z in ipairs(zoneList) do
        if type(z) == "table" and z.zone ~= nil then
            local name = z.name
            if type(name) ~= "string" or name == "" then name = tostring(z.zone) end
            out[#out + 1] = { key = "zone." .. tostring(z.zone), text = name,
                checked = selected == nil or selected[z.zone] == true }
        end
    end
    out[#out + 1] = { key = "zone.here", text = QC.HERE }
    out[#out + 1] = { key = "zone.all", text = QC.ALL, checked = selected == nil }
    out[#out + 1] = { key = "zone.first", text = QC.FIRST, checked = deps.first == true }
    local lines = deps.lines
    if type(lines) ~= "table" then lines = {} end
    local n = 0
    local questList = deps.quests
    if type(questList) ~= "table" then questList = {} end
    for _, q in ipairs(questList) do
        if n >= QC.MAX then break end
        if type(q) == "table" and q.id ~= nil and type(q.title) == "string" and q.title ~= "" then
            n = n + 1
            out[#out + 1] = { key = "line." .. tostring(q.id), text = q.title, checked = lines[q.id] == true }
        end
    end
    return out
end

function QC.Declare(k)
    local api = {}
    local ctx

    local function use(name)
        if not ctx or type(ctx.use) ~= "function" then return nil end
        local ok, m = pcall(ctx.use, name)
        if ok and type(m) == "table" then return m end
        return nil
    end

    local function call(m, fn, ...)
        if type(m) ~= "table" or type(m[fn]) ~= "function" then return nil end
        local ok, v = pcall(m[fn], ...)
        if ok then return v end
        return nil
    end

    local function hereZone()
        local z = ask(ctx.client, "zone")
        if type(z) == "table" then return z.zone end
        return nil
    end

    local function nameOf(zone)
        local info = ask(ctx.client, "mapInfo", zone)
        if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then return info.name end
        local name = ask(ctx.client, "mapName", zone)
        if type(name) == "string" and name ~= "" then return name end
        return nil
    end

    -- The zones to offer: the one you are in, the picked ones and the quest
    -- route's (Nav/TripRoute.lua View().zones), each once; here first,
    -- then by name.
    local function zones()
        local seen, out = {}, {}
        local here = hereZone()
        local function add(zone)
            if zone == nil or seen[zone] then return end
            seen[zone] = true
            out[#out + 1] = { zone = zone, name = nameOf(zone) }
        end
        add(here)
        for zone in pairs(call(use("zoneFilter"), "Selected") or {}) do add(zone) end
        local view = call(use("tripRoute"), "View")
        if type(view) == "table" and type(view.zones) == "table" then
            for _, z in ipairs(view.zones) do
                if type(z) == "table" then add(z.map) end
            end
        end
        table.sort(out, function(a, b)
            if (a.zone == here) ~= (b.zone == here) then return a.zone == here end
            return tostring(a.name or a.zone) < tostring(b.name or b.zone)
        end)
        return out
    end

    local function quests()
        local out = {}
        local N = ns.Nav
        if type(N.QuestLogRows) ~= "function" then return out end
        local ok, rows = pcall(N.QuestLogRows, ctx.client)
        if not ok or type(rows) ~= "table" then return out end
        for _, r in ipairs(rows) do
            if r.failed ~= true then out[#out + 1] = { id = r.id, title = r.title } end
        end
        return out
    end

    local function firstOn()
        local ZF = ns.Nav.ZoneFilter
        if type(ZF) ~= "table" then return false end
        local ok, v = pcall(ctx.settings.get, ctx.settings, ZF.SETTING)
        return ok and v == true
    end

    function api.Items()
        if not ctx then return {} end
        return QC.Items({ zones = zones(), selected = call(use("zoneFilter"), "Selected"), here = hereZone(),
            first = firstOn(), quests = quests(), lines = call(use("focus"), "Quests") })
    end

    local function redraw()
        call(use("tripRoute"), "Replan")
        call(use("arrow"), "Redraw")
    end

    local function zoneDo(rest)
        local zf = use("zoneFilter")
        if zf == nil then return false end
        local here = hereZone()
        local sel = call(zf, "Selected")
        if rest == "here" then
            if here == nil then return false end
            call(zf, "SetZoneOn", here, true)
            for zone in pairs(sel or {}) do
                if zone ~= here then call(zf, "SetZoneOn", zone, false) end
            end
        elseif rest == "all" then
            for zone in pairs(sel or {}) do call(zf, "SetZoneOn", zone, false) end
        elseif rest == "first" then
            local ZF = ns.Nav.ZoneFilter
            if type(ZF) ~= "table" then return false end
            local ok, done = pcall(ctx.settings.set, ctx.settings, ZF.SETTING, not firstOn())
            if not ok or done ~= true then return false end
        else
            local zone = tonumber(rest)
            if zone == nil then return false end
            local on = sel == nil or sel[zone] == true
            if zone == here then
                -- The zone you are in always stays picked.
                if sel ~= nil and sel[zone] ~= true then
                    call(zf, "SetZoneOn", zone, true)
                else
                    return false
                end
            elseif not on then
                call(zf, "SetZoneOn", zone, true)
            elseif sel == nil then
                -- Every zone was yours: pick the others offered, so this
                -- one is left out.
                for _, z in ipairs(zones()) do
                    if z.zone ~= zone then call(zf, "SetZoneOn", z.zone, true) end
                end
            else
                if here ~= nil then call(zf, "SetZoneOn", here, true) end
                call(zf, "SetZoneOn", zone, false)
            end
        end
        redraw()
        return true
    end

    local function lineDo(rest)
        local id = tonumber(rest)
        if id == nil then return false end
        local inLog = false
        for _, q in ipairs(quests()) do
            if q.id == id then inLog = true end
        end
        if not inLog then return false end
        local focus = use("focus")
        if focus == nil then return false end
        local on = call(focus, "Quests") or {}
        if on[id] then call(focus, "RemoveLine", id) else call(focus, "Add", id) end
        redraw()
        return true
    end

    function api.Do(key)
        if not ctx or type(key) ~= "string" then return nil end
        local kind, rest = key:match("^(%a+)%.(.+)$")
        if kind == "zone" then return zoneDo(rest) end
        if kind == "line" then return lineDo(rest) end
        return nil
    end

    k:Module({
        name = QC.NAME,
        needs = { "client", "store", "settings" },
        provides = {
            Items = function() return api.Items() end,
            Do = function(key) return api.Do(key) end,
        },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.questChoice = QC.Declare(ns)
