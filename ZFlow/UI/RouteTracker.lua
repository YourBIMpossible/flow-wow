-- The route tracker window (G43, P-TRIP): the next steps of the route the
-- arrow walks (Nav/TripRoute.lua Current: a trip from Nav/Trip.lua, a quest
-- route or a dungeon run), the current step marked with the kit's "good"
-- tone, each with its distance (Nav/Trip.lua P.TrackRows). With no route it
-- says so (the kit's empty part). It shows while a route is planned (the
-- setting RT.SETTING, on at first); the player may close it (Escape: it has
-- a name) and `<slash> tracker` opens it again. Its place is kept, account
-- wide, at RT.PATH.
--
-- The current step is also pinned on the world map when the map shows the
-- step's map (client.mapPins, the same pins Nav/MapFlights.lua draws).
--
-- Built from the kit's parts only (UI/Kit.lua, drawn by client.kitWindow):
-- this file names no template, colour, font, size or picture, and works
-- out nothing: the steps and distances are Nav/'s.
--
-- A quest stop whose quest hands the player something to use (S42,
-- Nav/QuestItems.lua) gets that item under the current step: its real icon,
-- its name in its rarity colour, how many are in the bags, and RT.ITEM_NOTE.
-- The line only names the item: it is no button and uses nothing. The
-- player uses it from the bags. A2-18 l3 (lead section 1010): every row
-- whose quest has such an item carries it (row.item, read again at each
-- refresh, so its count is never stale) and gets the same line under it;
-- a row with no item has no item field and no line.
--
-- LOOK ONLY: nothing is moved, targeted, cast, clicked or sent. The skip
-- button skips the route's stop (Nav/TripRoute.lua Skip), nothing else.
-- The one other button is the custom route bar's Clear (A1-46), which
-- calls Nav/Focus.lua's own Clear and nothing else.
--
-- What it lists is Nav/TrackerList.lua's (A2-18): TL.Rows of the route's
-- View (Nav/TripRoute.lua: held steps too, each with its reason), or of the
-- walked route (Current) when there is no View (a trip, a dungeon run). The
-- current step is the first one not held; a held one says why (RT.HELD).
--
--   RT.Rows(view, current, here[, max[, tagOf]]) -> rows, more | nil   (pure)
--     tagOf(quest) -> text after a quest row's name: C-13's level tag
--     (Nav/QuestLevel.lua), or absent for none
--   RT.Children(rows[, item[, more[, ...[, width]]]]) -> the window's parts (pure)
--     more  how many steps TL.Rows left out (the "more" line)
--     item  the current stop's quest item, or nil:
--           { id, name, count, quality, icon }; any may be absent, but not
--           both id and name
--   RT.CustomBar(focus) -> the custom route bar (A1-46), or nil
--     focus  the custom route's facts, or nil when none is on:
--           { titles = { name ... }, waiting = bool }
--   RT.ItemLine(item[, key]) -> that item as one item line, or nil
--     key: the part's key, "questItem" when not given
--   RT.Declare(k, diag) -> api   api.Open(), api.Close(), api.Shown(),
--                                api.Refresh()
-- Not tested in game.
local _, ns = ...

local RT = {}
ns.RouteTracker = RT

RT.NAME = "routeTracker"
RT.ID = "routeTracker"
RT.WORD = "tracker"
RT.HELP = "open the route tracker window; tracker here: only the steps around you; tracker next: the next steps"
RT.SETTING = "nav.tracker"
RT.PATH = "layout.routeTracker"
RT.HEADER = "Route"
-- A2-20 (lead section 969), as Flow's RouteTracker.lua :170-175 and
-- :478-499 ("All steps in this area", off unless chosen): with the setting
-- on, the tracker lists the route's steps around you (Nav/RouteHere.lua
-- RH.Stops: the next step, and any within RH.YARDS of you or of it) and its
-- title counts them. What is left off the route stays listed. The switch on
-- the window itself is a drawn control, Muse's; here it is the setting.
--   RT.HereView(view, here) -> view copy with only the steps here, nHere,
--     total; nil with no view
--   RT.Source(view, current) -> what the tracker lists: the view when it
--     has steps, else the walked route (lead section 762)
--   RT.Title(name, nHere, total, on[, nBlocked[, busy]]) -> the window's
--     title; the here count only while on and the route has steps
--     (total > 0); A2-18 (lead section 1010, as Flow's RouteTracker.lua
--     :450-460): the steps on hold (held, or not placeable: TL.Rows) only
--     when above 0; busy (the route module's Busy(), while the route is
--     being worked out) replaces both counts with RT.BUSY
RT.HERE_SETTING = "nav.trackerHere"
-- A2-20 (lead section 1007; Flow RouteTracker.lua :626-627, :500-504): the
-- word "tracker here" / "tracker next" switches the mode (RT.HereWord:
-- true, false, or nil for anything else, which opens the window as
-- before), and here mode lists up to RT.HERE_ROWS steps whatever the
-- steps-shown setting says (RT.Cap(hereOn, routeShown)). The lines are
-- said under the add-on's own title, in our own words.
RT.HERE_ROWS = 10
RT.HERE_ON = "Tracker: only the steps around you."
RT.HERE_OFF = "Tracker: the next steps."
RT.HERE_NOT_SAVED = "That choice couldn't be saved; the tracker stays as it was."

function RT.HereWord(rest)
    local word = tostring(rest or ""):lower():match("^%s*(%S*)")
    if word == "here" then return true end
    if word == "next" then return false end
    return nil
end

function RT.Cap(hereOn, routeShown)
    if hereOn == true then return RT.HERE_ROWS end
    local TL = ns.Nav and ns.Nav.TrackerList
    local shown = nil
    if TL and type(TL.MaxShown) == "function" then shown = TL.MaxShown(routeShown) end
    -- Owner fault 1 (2026-12-01): this cap feeds the tracker WINDOW, whose
    -- height is fixed. The setting's "All" (and an unsaved setting) reads
    -- back as no limit at all, and a long route then drew rows past the
    -- window's bottom edge over the game world. The window never lists
    -- more than RT.MAX rows; TL.Rows still counts every stop the cap
    -- leaves out, so the "more" line says the true remainder. (The route
    -- list window reads TL.MaxShown itself and is unchanged.)
    if type(shown) ~= "number" then return RT.MAX end
    if shown > RT.MAX then return RT.MAX end
    return shown
end
-- In our own words (Plexy, lead section 1009); Flow's title said "%d here,
-- %d steps" (RouteTracker.lua:479).
RT.HERE_COUNT = "%d around you of %d steps"
RT.BLOCKED = "%d on hold"
RT.BUSY = "working out the route..."
RT.EMPTY = { "No route planned.", "Plan one with the trip or route word." }
RT.SKIP = "Skip this stop"
RT.MORE = "and %d more"
RT.TIP = "Click to open the map on this stop."
RT.MAX = 8
RT.EVERY = 1
RT.TONE_NOW = "good"
RT.PIN_KIND = "new"
RT.PIN_ROLE = "route"
RT.ITEM_NOTE = "Use this for the quest: it is in your bags"
RT.ITEM_PLAIN = "The quest's own item"
RT.GATHER_NOTE = "Spots you have recorded — a node may not be there right now."
-- A1-46 (White's spec-need, 2026-12-01): the custom route bar's words.
-- The waiting words are the spec's own: "none of its quests can be done
-- here" is the focusWaiting fact said plainly (Nav/TripRoute.lua's View).
RT.CUSTOM = "Custom route"
RT.CUSTOM_WAITING = " - waiting: none of its quests can be done here"
RT.CLEAR = "Clear"
RT.CUSTOM_TIP = {
    "Your route takes only these lines' quests, plus town stops.",
    "Clear empties the list; the arrow's menu removes one step or its line.",
}

local function whole(v) return type(v) == "number" and v >= 0 and v == math.floor(v) and v < math.huge end

-- Overflow audit: the window takes the kit's own width (Kit.WIDTH)
-- unless a saved place carries another (Kit.Place's rule; Declare
-- reads the saved place and hands the width in). How much text a
-- row holds, in letters of the label font (~6.4 px a letter), from
-- the client's own drawing (Core/Client.lua's line and row draws)
-- and the kit theme's sizes: the pane is the window less its pads
-- (2*12); a line's name stands beside its icon (28) and what is
-- at its right. A longer text is cut at a word end (the
-- end (the SettingsOptions.Short shape) and the whole text stands
-- on hover, over the click hint when it has one (the ProfDock
-- section-449 shape) -- the sub under a name keeps it from wrapping.
RT.WIDTH = 420

local function cut(text, most)
    if type(text) ~= "string" or #text <= most then return text end
    local room = most - 3
    local at = room
    while at > 0 and text:sub(at + 1, at + 1) ~= " " do at = at - 1 end
    if at < room / 2 then at = room end
    return text:sub(1, at) .. "..."
end

-- A main row (its distance at the right, ~52 measured with its
-- gaps); a held row or a left row has nothing at the right but
-- the gap.
local function rowMost(width, main)
    local room = width - 24 - 28 - 4
    if main then room = room - 48 end
    return math.floor(room / 6.4)
end

-- A value the kit would turn down is left out, so the line never costs
-- the window.
function RT.ItemLine(item, key, width)
    if type(item) ~= "table" then return nil end
    local name = item.name
    if type(name) ~= "string" or name == "" or name:find("[%c|]") then name = nil end
    if name == nil and item.id == nil then return nil end
    if type(key) ~= "string" then key = "questItem" end
    local line = { kind = "itemLine", key = key, name = name or RT.ITEM_PLAIN, note = RT.ITEM_NOTE }
    if whole(item.quality) and item.quality <= 5 then line.quality = item.quality end
    if whole(item.count) and item.count > 0 then line.count = item.count end
    if type(item.id) == "number" then line.item = item.id end
    if (type(item.icon) == "string" and item.icon ~= "") or type(item.icon) == "number" then line.icon = item.icon end
    -- Overflow audit: the note is 42 letters at the small font
    -- (~223 px, with its gaps 235) beside the icon (28) in the pane,
    -- and a count takes ~29 more; cut the name to what is left. The
    -- whole name stands in the item's own hover (line.item above).
    local w = width
    if type(w) ~= "number" or w ~= w or w < 240 then w = RT.WIDTH end
    local reserve = 24 + 28 + 235
    if line.count ~= nil then reserve = reserve + 29 end
    line.name = cut(line.name, math.floor((w - reserve) / 6.4))
    return line
end

function RT.Rows(view, current, here, max, tagOf)
    local TL = ns.Nav and ns.Nav.TrackerList
    if type(TL) ~= "table" then return nil end
    local rows, more, nLeft, counts = TL.Rows(RT.Source(view, current), here, max or RT.MAX)
    -- C-13 (lead section 966): the quest's level beside its name.
    local QL = ns.Nav and ns.Nav.QuestLevel
    if rows and type(QL) == "table" then QL.TagRows(rows, tagOf) end
    return rows, more, nLeft, counts
end

-- Lead section 762: what the tracker lists: the view whenever it has stops
-- or steps that can't be placed (left); the walked route (a trip, a run)
-- only when it has neither (Flow listed its blocked goals with an empty
-- plan, RouteTracker.lua:504-519). One choice for RT.Rows and the here
-- filter (A2-20).
function RT.Source(view, current)
    if type(view) == "table" then
        local n = 0
        if type(view.stops) == "table" then n = n + #view.stops end
        if type(view.left) == "table" then n = n + #view.left end
        if n > 0 then return view end
    end
    return current
end

-- The row that is the current step: the one TL.Rows marked; rows that
-- carry no mark and hold nothing (Nav/Trip.lua P.TrackRows) start with it.
local function currentIndex(rows)
    local marked = false
    for i, r in ipairs(rows) do
        if r.current == true then return i end
        -- Lazy (lead section 773): a step that cannot be placed (r.left) is
        -- marked too, so a route of those only has no current step.
        if r.current ~= nil or r.held ~= nil or r.left ~= nil then marked = true end
    end
    if marked then return nil end
    return 1
end

-- The window's parts from TL.Rows' rows (slice 5: the same rows the
-- list beside the quest log draws — the plan line, the held stops
-- under their heading, the left-off steps under theirs, and a click
-- on a row opens the map on its stop, as in the list). The rows
-- arrive capped (nav.routeShown, read by Declare); more says how
-- many stops the cap left out.
-- A2-18: the count beside the label ("Boars 2/8"), when the row
-- carries one; the label alone otherwise.
local function labelOf(r, most)
    local label = tostring(r.label)
    -- C-13 (Nav/QuestLevel.lua): the quest's level after its name.
    local suffix = ""
    if type(r.levelTag) == "string" then suffix = suffix .. r.levelTag end
    if r.count then suffix = suffix .. " " .. tostring(r.count) end
    -- Overflow audit: the title is what is cut; the level and the
    -- count after it are kept (they are the parts a player scans).
    if most ~= nil then
        local room = most - #suffix
        if room >= 8 then
            label = cut(label, room)
        else
            label = cut(label .. suffix, most)
            suffix = ""
        end
    end
    return label .. suffix
end

-- The gather line under the route rows (E-64): NN.Line's own text,
-- in the tracker's plain colour (no tone, never purple — purple is
-- a destination, and this line is information). Its hover lists
-- every kind and count, past the line's cap of three, and says the
-- spots are recorded ones. Nil when nothing is near.
function RT.GatherLine(counts)
    local NN = ns.Nav and ns.Nav.NearbyNodes
    if not NN or type(NN.Line) ~= "function" then return nil end
    local text = NN.Line(counts)
    if text == nil then return nil end
    local tip = {}
    for _, e in ipairs(counts) do
        tip[#tip + 1] = tostring(e.name) .. " x" .. tostring(e.count)
    end
    tip[#tip + 1] = RT.GATHER_NOTE
    return { kind = "line", key = "gather", text = text, tooltip = table.concat(tip, "\n") }
end

-- The custom route bar (A1-46): the tracker's bottom row, standing
-- only while a custom route is on (the facts are Nav/Focus.lua's
-- Active / Titles and the route View's focusWaiting, read by Declare).
-- A kit row: the picked lines' titles as its label, a Clear button as
-- its control, and no click of its own — a stray click on the text
-- must not clear. Its hover lists the lines and says what the custom
-- route does. The kit's own text on the window's normal ground: no
-- new colour (colour means distance). Nil without the facts.
function RT.CustomBar(focus)
    if type(focus) ~= "table" then return nil end
    local names = {}
    if type(focus.titles) == "table" then
        for _, title in ipairs(focus.titles) do
            if type(title) == "string" and title ~= "" then names[#names + 1] = title end
        end
    end
    local label = RT.CUSTOM
    if #names > 0 then label = label .. ": " .. table.concat(names, ", ") end
    if focus.waiting == true then label = label .. RT.CUSTOM_WAITING end
    local tip = { RT.CUSTOM }
    for _, name in ipairs(names) do tip[#tip + 1] = name end
    for _, line in ipairs(RT.CUSTOM_TIP) do tip[#tip + 1] = line end
    return { kind = "row", key = "custom", label = label, tooltip = table.concat(tip, "\n"),
        control = { kind = "button", key = "clear", text = RT.CLEAR, onClick = function() end } }
end

function RT.HereView(view, here)
    if type(view) ~= "table" then return nil end
    local RH = ns.Nav and ns.Nav.RouteHere
    local stops = view.stops
    if type(stops) ~= "table" then stops = {} end
    local out = {}
    for k2, v in pairs(view) do out[k2] = v end
    if type(RH) ~= "table" or type(RH.Stops) ~= "function" then return out, #stops, #stops end
    out.stops = RH.Stops(stops, here)
    return out, #out.stops, #stops
end

function RT.Title(name, nHere, total, on, nBlocked, busy)
    local title = tostring(name) .. ": " .. RT.HEADER
    if busy == true then return title .. "  " .. RT.BUSY end
    -- As Flow (RouteTracker.lua :478-479): only when the route has steps.
    if on == true and type(nHere) == "number" and type(total) == "number" and total > 0 then
        title = title .. "  " .. RT.HERE_COUNT:format(nHere, total)
    end
    if whole(nBlocked) and nBlocked > 0 then
        title = title .. "  " .. RT.BLOCKED:format(nBlocked)
    end
    return title
end

function RT.Children(rows, item, more, plan, onRow, counts, focus, width)
    local icons = {}
    if ns.Kit and ns.Kit.look and type(ns.Kit.look.icon) == "table" then icons = ns.Kit.look.icon end
    -- Overflow audit: the width the window will stand at (RT.WIDTH
    -- unless a saved place carries another), and each row's room.
    if type(width) ~= "number" or width ~= width or width < 240 then width = RT.WIDTH end
    local mostMain = rowMost(width, true)
    local mostSide = rowMost(width, false)
    local kids = { { kind = "header", key = "header", title = RT.HEADER } }
    if type(rows) ~= "table" or #rows == 0 then
        kids[#kids + 1] = { kind = "empty", key = "empty", text = RT.EMPTY[1], how = RT.EMPTY[2] }
        -- A1-46: a custom route that is on is named even with nothing
        -- to list (it is waiting, most likely).
        local bar = RT.CustomBar(focus)
        if bar then kids[#kids + 1] = bar end
        return kids
    end
    local TL = ns.Nav and ns.Nav.TrackerList
    if type(plan) == "string" and plan ~= "" then
        kids[#kids + 1] = { kind = "line", key = "plan", text = plan }
    end
    local now = currentIndex(rows)
    -- Lead ruling (A2-18 l3): a quest's item line once, under its first
    -- row; the current row's line is that one line for the current quest.
    local shown = {}
    if now and rows[now].quest ~= nil then shown[rows[now].quest] = true end
    local held, leftN = 0, 0
    for i, r in ipairs(rows) do
        local line
        local fullLabel
        if r.held ~= nil then
            held = held + 1
            if held == 1 and TL then
                kids[#kids + 1] = { kind = "line", key = "waitingHead", text = TL.WAITING_HEAD }
            end
            fullLabel = labelOf(r)
            line = { kind = "line", key = "held" .. held, text = labelOf(r, mostSide), sub = r.held, icon = icons[r.icon or ""] }
        elseif r.left ~= nil then
            leftN = leftN + 1
            if leftN == 1 and TL then
                kids[#kids + 1] = { kind = "line", key = "leftHead", text = TL.LEFT_HEAD }
            end
            fullLabel = tostring(r.label)
            line = { kind = "line", key = "left" .. leftN, text = cut(fullLabel, mostSide), sub = r.sub, icon = icons[r.icon or ""] }
        else
            fullLabel = labelOf(r)
            line = { kind = "line", text = labelOf(r, mostMain), sub = r.detail, right = r.dist, icon = icons[r.icon or ""] }
            if i == now then
                line.key = "current"
                line.tone = RT.TONE_NOW
            else
                line.key = "next" .. (i - 1)
            end
        end
        if type(onRow) == "function" and (type(r.place) == "table" or type(r.stop) == "table") then
            line.tooltip = RT.TIP
            line.onClick = function() onRow(r) end
        end
        -- Overflow audit: a cut label's whole text on hover, over
        -- the click hint when it has one.
        if line.text ~= fullLabel then
            if line.tooltip then
                line.tooltip = fullLabel .. "\n" .. line.tooltip
            else
                line.tooltip = fullLabel
            end
        end
        kids[#kids + 1] = line
        if i == now then
            kids[#kids + 1] = RT.ItemLine(item, nil, width)
        elseif r.item ~= nil and not (r.quest ~= nil and shown[r.quest]) then
            kids[#kids + 1] = RT.ItemLine(r.item, "questItem" .. i, width)
            if r.quest ~= nil then shown[r.quest] = true end
        end
    end
    if whole(more) and more > 0 then
        kids[#kids + 1] = { kind = "line", key = "more", text = RT.MORE:format(more) }
    end
    local gather = RT.GatherLine(counts)
    if gather then kids[#kids + 1] = gather end
    kids[#kids + 1] = { kind = "footer", key = "footer", text = "",
        buttons = { { kind = "button", key = "skip", text = RT.SKIP, onClick = function() end } } }
    -- A1-46: the custom route bar is the bottom row, under the footer.
    local bar = RT.CustomBar(focus)
    if bar then kids[#kids + 1] = bar end
    return kids
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

function RT.Declare(k, diag)
    local api = {}
    local ctx
    local handle, pins
    local hadRoute, wasOn = false, true

    local function client() return ctx and ctx.client or k.client end

    local function on()
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return true end
        local ok, v = pcall(s.get, s, RT.SETTING)
        return not (ok and v == false)
    end

    local function route() return k.use and k.use("tripRoute") end

    local function current()
        local r = route()
        if not (r and type(r.Current) == "function") then return nil end
        local ok, cur = pcall(r.Current)
        if ok and type(cur) == "table" then return cur end
        return nil
    end

    local function hereNow()
        local c = client()
        local pos = ask(c, "position")
        local here = {}
        if type(pos) == "table" then here.map, here.x, here.y = pos.map, pos.x, pos.y end
        if here.map ~= nil then
            local size = ask(c, "mapSize", here.map)
            if type(size) == "table" then here.size = { w = size.w, h = size.h } end
        end
        return here
    end

    -- The current stop's quest item (Nav/QuestItems.lua), with what the
    -- client says of it; nil when the stop has no quest or no item to use.
    local function itemFor(quest)
        if quest == nil then return nil end
        local qi = k.use and k.use("questItems")
        if not (qi and type(qi.For) == "function") then return nil end
        local ok, item = pcall(qi.For, quest)
        if not ok or type(item) ~= "table" then return nil end
        local info = ask(client(), "itemInfo", item.id)
        info = type(info) == "table" and info or {}
        return { id = item.id, name = item.name, count = item.count, quality = info.quality,
            icon = ask(client(), "itemTexture", item.id) }
    end

    local function itemOf(cur)
        local s = nil
        if type(cur) == "table" and type(cur.stops) == "table" then s = cur.stops[1] end
        if type(s) ~= "table" then return nil end
        return itemFor(s.quest)
    end

    -- A2-18 l3: each row's quest item, read now (one read per quest).
    local function rowItems(rows)
        local seen = {}
        for _, r in ipairs(rows) do
            if r.quest ~= nil then
                local got = seen[r.quest]
                if got == nil then
                    got = itemFor(r.quest)
                    if got == nil then got = false end
                    seen[r.quest] = got
                end
                if got then r.item = got end
            end
        end
    end

    local function view()
        local r = route()
        if not (r and type(r.View) == "function") then return nil end
        local ok, v = pcall(r.View)
        if ok and type(v) == "table" then return v end
        return nil
    end

    -- A row's click: the world map opens on that stop's map (slice 5:
    -- the same action as the list beside the quest log).
    function api.Show(row)
        if type(row) ~= "table" or type(row.place) ~= "table" or row.place.map == nil then return false end
        return ask(client(), "showMap", row.place.map) == true
    end

    -- Slice 5: the route settings the tracker reads — how many stops
    -- to show (nav.routeShown) and the plan line (nav.routeMode/Sort).
    local function setting(key)
        local s = ctx and ctx.settings
        if type(s) ~= "table" or type(s.get) ~= "function" then return nil end
        local ok, v = pcall(s.get, s, key)
        if ok then return v end
        return nil
    end


    -- Slice 7: a row's click opens the step card for its stop (the
    -- shared detail view); the map is the card's own button. A held
    -- or left-behind row passes no index, so the card shows its
    -- "not on your route" reason. Without the card module, the
    -- click keeps slice 5's behaviour and opens the map; so does a
    -- card that cannot open (Toggle not true) or raises.
    local function openRow(row)
        local card = k.use and k.use("stepCard")
        if type(card) == "table" and type(card.Toggle) == "function"
            and type(row) == "table" and type(row.stop) == "table" then
            local facts
            if row.index then facts = { index = row.index } end
            local ok, shown = pcall(card.Toggle, row.stop, facts)
            if ok and shown == true then return true end
        end
        return api.Show(row)
    end
    -- The gather counts for the line under the rows (E-64): the
    -- recorded spots near you and near your next step, for the
    -- professions you have. Nothing when the source is not there.
    local function gatherCounts(cur, here)
        local NN = ns.Nav and ns.Nav.NearbyNodes
        if not NN or type(NN.Count) ~= "function" then return nil end
        if type(here) ~= "table" or here.x == nil or type(here.size) ~= "table" then return nil end
        local src = k.use and k.use("gatherMateSource")
        if not (src and type(src.Nodes) == "function") then return nil end
        local ok, nodes = pcall(src.Nodes)
        if not ok or type(nodes) ~= "table" then return nil end
        local profs = ask(client(), "professions")
        local centres = { { x = here.x, y = here.y } }
        local s = nil
        if type(cur) == "table" and type(cur.stops) == "table" then s = cur.stops[1] end
        if type(s) == "table" and type(s.place) == "table" and s.place.map == here.map then
            centres[#centres + 1] = { x = s.place.x, y = s.place.y }
        end
        -- E-63: the skill gate and "+skill" mark (Nav/Nodes.lua NodeSkill).
        local gate = nil
        local nd = nil
        if k.use then nd = k.use("nodes") end
        if nd and type(nd.NodeSkill) == "function" then
            local okL, learned = pcall(nd.NodeSkill)
            if okL and type(learned) == "table" then
                gate = { ranks = ask(client(), "skillRanks"), learned = learned }
            end
        end
        return NN.Count(nodes, centres, NN.RADIUS, here.size, profs, gate)
    end

    -- The custom route bar's facts (A1-46): Nav/Focus.lua's Active and
    -- Titles, and the route View's focusWaiting. Nil when no custom
    -- route is on, or the focus module is not there.
    local function focusFacts(v)
        local f = k.use and k.use("focus")
        if not (f and type(f.Active) == "function") then return nil end
        local okA, on = pcall(f.Active)
        if not okA or on ~= true then return nil end
        local titles
        if type(f.Titles) == "function" then
            local okT, got = pcall(f.Titles)
            if okT and type(got) == "table" then titles = got end
        end
        local waiting = false
        if type(v) == "table" and v.focusWaiting == true then waiting = true end
        return { titles = titles, waiting = waiting }
    end

    -- The width the window will stand at: a saved place's, when it
    -- carries one (Kit.Place's rule), else the kit's own width.
    local function savedWidth()
        local saved = k.store:get("account", RT.PATH)
        if type(saved) == "table" then return saved.width end
        return nil
    end

    local function tree(cur)
        local TL = ns.Nav and ns.Nav.TrackerList
        local here = hereNow()
        -- A2-20: only the steps around you, while the setting is on; then
        -- up to RT.HERE_ROWS of them (RT.Cap). Fault 9, second slice:
        -- the Steps choice "Area" (nav.routeShown) asks for the same
        -- list, so it turns this on too.
        local TR = ns.Nav and ns.Nav.TripRoute
        local v = view()
        local hereOn = setting(RT.HERE_SETTING) == true
        if not hereOn and type(TR) == "table" then
            hereOn = setting("nav.routeShown") == TR.SHOWN_AREA
        end
        local max = RT.Cap(hereOn, setting("nav.routeShown"))
        local nHere, total
        if hereOn then
            -- What the tracker lists (RT.Source), filtered to the steps here.
            local src = RT.Source(v, cur)
            if type(src) == "table" then v, nHere, total = RT.HereView(src, here) end
        end
        local QL = ns.Nav and ns.Nav.QuestLevel
        local tagOf = nil
        if type(QL) == "table" then tagOf = function(quest) return QL.TagFor(k, quest) end end
        local rows, more, nLeft, counts = RT.Rows(v, cur, here, max, tagOf)
        -- A2-18: the steps on hold, all of them, capped or not.
        local nBlocked = 0
        if whole(nLeft) then nBlocked = nLeft end
        if type(counts) == "table" and whole(counts.waiting) then nBlocked = nBlocked + counts.waiting end
        local busy = false
        local r = route()
        if r and type(r.Busy) == "function" then
            local okB, b = pcall(r.Busy)
            busy = okB and b == true
        end
        local item
        if rows then
            item = itemOf(cur)
            rowItems(rows)
        end
        local plan
        if TL then plan = TL.Plan(setting("nav.routeMode"), setting("nav.routeSort")) end
        local kids = RT.Children(rows, item, more, plan, openRow, gatherCounts(cur, here), focusFacts(v),
            savedWidth())
        -- The buttons' real calls, by key: the footer's Skip (the
        -- route's own Skip) and the bar's Clear (the focus module's
        -- own Clear). The bar stands under the footer, so neither is
        -- found by place.
        for _, kid in ipairs(kids) do
            if kid.key == "footer" and kid.buttons and kid.buttons[1] then
                kid.buttons[1].onClick = function()
                    local r = route()
                    if r and type(r.Skip) == "function" then pcall(r.Skip) end
                    api.Refresh()
                end
            elseif kid.key == "custom" and kid.control then
                kid.control.onClick = function()
                    local f = k.use and k.use("focus")
                    if f and type(f.Clear) == "function" then pcall(f.Clear) end
                    api.Refresh()
                end
            end
        end
        local id = k.id or ns.id
        return ns.Kit.Window({ id = RT.ID, title = RT.Title(id.title, nHere, total, hereOn, nBlocked, busy), children = kids })
    end

    local function clearPin()
        if pins then pcall(pins.clear) end
    end

    local function pinStep(cur)
        local s = type(cur) == "table" and type(cur.stops) == "table" and cur.stops[1] or nil
        if not s or type(s.place) ~= "table" then
            clearPin()
            return
        end
        if not pins then
            pins = ask(client(), "mapPins")
            if type(pins) ~= "table" then
                pins = nil
                return
            end
        end
        local okMap, map = pcall(pins.map)
        if not okMap or map == nil or map ~= s.place.map then
            clearPin()
            return
        end
        pcall(pins.draw, { { name = tostring(s.label), kind = RT.PIN_KIND, role = RT.PIN_ROLE,
                             x = s.place.x, y = s.place.y } }, {})
    end

    local function draw(cur)
        local t, why = tree(cur)
        if not t then
            k.problems:add(RT.NAME, "tree", tostring(why))
            return nil
        end
        return t
    end

    function api.Open()
        local c = client()
        if type(c) ~= "table" or type(c.kitWindow) ~= "function" then return false end
        local t = draw(current())
        if not t then return false end
        if not handle then
            local id = k.id or ns.id
            local point, width, height = ns.Kit.Place(k.store:get("account", RT.PATH), t)
            handle = c.kitWindow(RT.ID, t, {
                name = id.framePrefix .. "Tracker",
                point = point, width = width, height = height,
                onMoved = function(at, w, h)
                    if type(at) ~= "table" then return end
                    local ok, why = k.store:set("account", RT.PATH,
                        { point = { at[1], at[2], at[3], at[4] }, width = w, height = h })
                    if not ok then k.problems:add(RT.NAME, "place", tostring(why)) end
                end,
                onClose = function() end,
                failed = function(err) k.problems:add(RT.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(RT.NAME, "window", "the client could not draw the window")
                return false
            end
        else
            handle.update(t)
        end
        handle.show(true)
        return true
    end

    function api.Close()
        if handle then handle.close() end
    end

    function api.Shown()
        return handle ~= nil and handle.shown() == true
    end

    -- The tick: the window follows the route, the pin its current step.
    function api.Refresh()
        if not ctx then return end
        local cur = current()
        local isOn = on()
        if not isOn then
            if handle and handle.shown() then handle.close() end
            clearPin()
            wasOn, hadRoute = false, cur ~= nil
            return
        end
        -- A new player's staged reveal (UI/Reveal.lua) may hold the window
        -- back: it does not open by itself until its stage is in, then it
        -- does. The word opens it at any time.
        local held = type(ns.Reveal) == "table" and type(ns.Reveal.Open) == "function"
            and ns.Reveal.Open(k, "tracker") == false
        local opening = not held and cur ~= nil and (not hadRoute or not wasOn)
        wasOn, hadRoute = not held, cur ~= nil
        if opening then
            api.Open()
        elseif handle and handle.shown() then
            local t = draw(cur)
            if t then handle.update(t) end
        end
        pinStep(cur)
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[RT.WORD] = function(rest)
            local c = client()
            local function say(text)
                if type(c) == "table" and type(c.print) == "function" then
                    c.print((k.id or ns.id).title .. ": " .. text)
                end
            end
            -- A2-20: tracker here / tracker next switch the mode first.
            local on = RT.HereWord(rest)
            if on ~= nil then
                local s = ctx and ctx.settings
                local okSet, done = false, false
                if type(s) == "table" and type(s.set) == "function" then okSet, done = pcall(s.set, s, RT.HERE_SETTING, on) end
                if not okSet or done == false then
                    say(RT.HERE_NOT_SAVED)
                    return
                end
                if on then say(RT.HERE_ON) else say(RT.HERE_OFF) end
                api.Refresh()
            end
            -- Lead section 375: nothing planned says so in one line.
            if current() == nil then say(RT.EMPTY[1]) end
            api.Open()
        end
        if type(diag.help) == "table" then diag.help[RT.WORD] = RT.HELP end
    end

    k:Setting({ key = RT.SETTING, scope = "account", type = "bool", default = true,
        label = "Show the route tracker window", group = "travel.route",
        help = "Shows the next stops of the route the arrow walks, with distances, while a route is planned.",
        synonyms = { "route", "tracker", "trip", "window", "stops" } })

    k:Setting({ key = RT.HERE_SETTING, scope = "account", type = "bool", default = false,
        label = "Route tracker: only the steps around you", group = "travel.route",
        -- Plexy's CHANGES-1 (lead section 1012): the words say the cap
        -- (RT.HERE_ROWS) and the distance (RouteHere RH.YARDS).
        help = "The tracker lists up to ten steps of the route within 150 yards of you or of the next step,"
            .. " the next step first, and counts them in its title. Off: the next steps, as many as you chose.",
        synonyms = { "route", "tracker", "here", "area", "near", "steps" } })

    k:Module({
        name = RT.NAME,
        needs = { "client", "store", "settings" },
        ticks = { { every = RT.EVERY, when = "always", run = function() api.Refresh() end } },
        start = function(c) ctx = c end,
        stop = function()
            clearPin()
            if handle then handle.close() end
            hadRoute, wasOn = false, true
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.routeTracker = RT.Declare(ns, ns.diag)
