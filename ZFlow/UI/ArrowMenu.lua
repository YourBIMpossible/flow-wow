-- The arrows' right-click menu and hover tooltip as plain tables (inventory
-- rows 42, 45 to 50; LEDGER 65 AM5). Nothing here draws, clicks or reads the
-- client: UI/Arrow.lua asks for the rows and the lines and hands them to the
-- client's arrow frame, and turns a chosen row into a layout action.
--
-- The wording is authored here. The predecessor's menu was not copied.
local _, ns = ...

local M = {}
ns.ArrowMenu = M

local NAMES = { quest = "Quest arrow", prof = "Profession arrow" }
local KEYS = { "quest", "prof" }

-- s as UI/Arrow.lua gives it, or nothing at all:
--   { stacked, hidden = { quest, prof }, text = { quest, prof },
--     styles = { { key, label, on } }, canShapes }
local function read(s)
    s = type(s) == "table" and s or {}
    local dungeons
    if type(s.dungeons) == "table" then dungeons = s.dungeons end
    return {
        stacked = s.stacked ~= false,
        hidden = type(s.hidden) == "table" and s.hidden or {},
        text = type(s.text) == "table" and s.text or {},
        styles = type(s.styles) == "table" and s.styles or {},
        canShapes = s.canShapes == true,
        feedback = s.feedback == true,
        party = type(s.party) == "table" and s.party or {},
        professions = s.professions ~= false,
        step = type(s.step) == "table" and s.step or {},
        nearest = type(s.nearest) == "table" and s.nearest or {},
        waypoint = s.waypoint == true,
        route = type(s.route) == "table" and s.route or {},
        buttons = type(s.buttons) == "table" and s.buttons or {},
        windows = type(s.windows) == "table" and s.windows or {},
        travel = type(s.travel) == "table" and s.travel or {},
        focus = type(s.focus) == "table" and s.focus or {},
        pick = type(s.pick) == "table" and s.pick or {},
        where = type(s.where) == "table" and s.where or {},
        mapToggles = type(s.mapToggles) == "table" and s.mapToggles or {},
        dungeons = dungeons,
    }
end

-- A style row is offered when the client can draw it: the modern arrow is
-- drawn from pictures, the others from lines.
local function styleOffered(s, key)
    return key == "modern" or s.canShapes
end

-- The headings, the settings topic the arrows belong to, and the most rows
-- a level may hold: all from the one list (Settings/Topics.lua).
local function topics() return ns.Settings.Topics end
M.TOPIC = "travel"

-- The whole menu as a tree (lead section 239, row N57). The top level is a
-- few headings, each with its own short list in `children`, and the rows
-- that open the settings. A row is one of
--   { title = true, text }             a heading, cannot be chosen
--   { sep = true }                     a divider, cannot be chosen
--   { key, text, disabled?, checked?, radio? }
--   { key, text, children = { row, ... } }   opens its children as a level
-- checked is true or false on a row that is ticked or not, and nil on a row
-- that is only an action. radio marks one-of-many (the styles).
-- What is on the screen at one time is M.Level's, never the whole tree.
function M.Items(state)
    local s = read(state)
    local T = topics()
    local layout = {
        { key = "restack", text = "Restack", disabled = s.stacked or nil },
        { key = "separate", text = "Separate", disabled = (not s.stacked) or nil },
        { key = "reset", text = "Reset" },
    }
    local show = {}
    for _, key in ipairs(KEYS) do
        show[#show + 1] = { key = "text." .. key, text = NAMES[key] .. " text", checked = s.text[key] ~= false }
    end
    for _, key in ipairs(KEYS) do
        show[#show + 1] = { key = "show." .. key, text = "Show " .. NAMES[key]:lower(), checked = not s.hidden[key] }
    end
    -- Lead section 382 (Nav/ProfFeed.lua): the profession coach on or off.
    show[#show + 1] = { key = M.PROFESSIONS, text = M.PROFESSIONS_TEXT, checked = s.professions }
    -- Lead section 387 R3: Buttons and Flow windows, under Show so the top
    -- level stays at Topics.MENU_MAX.
    show[#show + 1] = M.ButtonsRow(s.buttons)
    show[#show + 1] = M.FlowRow(s.windows)
    -- B-13, B-14: the world map switches, one level down so Show stays at
    -- Topics.MENU_MAX (M.MapRow).
    show[#show + 1] = M.MapRow(s.mapToggles)
    local rows = {
        M.StepRow(s),
        { key = "layout", text = T.MENU.layout, children = layout },
        { key = "show", text = T.MENU.show, children = show },
    }
    local styles = {}
    for i = 1, #s.styles do
        local style = s.styles[i]
        if type(style) == "table" and type(style.key) == "string" then
            styles[#styles + 1] = {
                key = "style." .. style.key,
                text = type(style.label) == "string" and style.label or style.key,
                radio = true,
                checked = style.on == true,
                disabled = (not styleOffered(s, style.key)) or nil,
            }
        end
    end
    if #styles > 0 then
        rows[#rows + 1] = { key = "style", text = T.MENU.style, children = styles }
    end
    -- Lead section 318: the Dungeon Quests window. B-53: with the dungeons
    -- read (state.dungeons) the row opens a level instead.
    rows[#rows + 1] = M.DungeonsRow(s.dungeons, T.MENU.dungeons)
    -- G47 (Nav/Follow.lua): point the arrow at a party member, only while
    -- in a group. A level holds T.MENU_MAX rows with its heading, the stop
    -- row and the way back, so a raid shows its first members only.
    -- Parity A1-42 (Nav/WayWords.lua): each member also has "Waypoint at
    -- <name>", a waypoint where they stand now, so a level holds half.
    if #s.party > 0 then
        local members = {}
        for i = 1, #s.party do
            local m = s.party[i]
            if #members >= T.MENU_MAX - 4 then break end
            if type(m) == "table" and type(m.unit) == "string" then
                local name = type(m.name) == "string" and m.name or m.unit
                members[#members + 1] = { key = M.FOLLOW .. "." .. m.unit, text = name }
                members[#members + 1] = { key = M.WAY_AT .. "." .. m.unit, text = M.WAY_AT_TEXT:format(name) }
            end
        end
        members[#members + 1] = { key = M.FOLLOW .. ".stop", text = M.FOLLOW_STOP }
        rows[#rows + 1] = { key = M.FOLLOW, text = M.FOLLOW_TEXT, children = members }
    end
    local topic = T.Find(M.TOPIC)
    rows[#rows + 1] = { sep = true }
    rows[#rows + 1] = { key = "settings." .. topic.id, text = topic.name .. T.MENU.topicSettings }
    rows[#rows + 1] = { key = "settings", text = T.MENU.settings }
    -- Row N73: the feedback window (UI/Feedback.lua), only while it is
    -- reachable (state.feedback; paused by lead section 284).
    if s.feedback then rows[#rows + 1] = { key = M.FEEDBACK, text = T.MENU.feedback } end
    return rows
end

M.BACK = "back"
-- Lead section 387, R3: the route rows. The first row of the menu names the
-- step the arrow points at; it opens the rows for that step.
M.STEP = "step"
M.STEP_NONE = "No step now"
M.OPEN = "step.open"
M.HIDE = "step.hide"
-- Our own words for the row (section 757). HIDE_TEXT is the route step's
-- wording (the tracker row menu's rows are route steps only); the arrow's
-- row says what the click does for the step's source (M.HIDE_BY), and
-- HIDE_NONE_TEXT is the greyed row for a step nothing drops.
M.HIDE_TEXT = "Leave this step off the route"
M.HIDE_NONE_TEXT = "Drop this step"
M.NEAREST = "nearest"
M.WAYPOINT = "waypoint"
-- Parity A1-40 (lead section 864.3): the waypoint box (Nav/WayWords.lua
-- api.Prompt), as Flow's arrow menu row (Modules/Menu.lua:575).
M.WAY_SET = "wayset"
M.WAY_SET_TEXT = "Set a waypoint (coordinates, or a party member's name)..."
-- The kinds of Nav/Errand.lua (E.KINDS values): places this player has
-- seen, saved by Nav/ServiceSeen.lua and Nav/ProfSeen.lua. Nothing authored.
M.NEAREST_KINDS = {
    { kind = "vendor", text = "Vendor" },
    { kind = "repair", text = "Repair vendor" },
    { kind = "banker", text = "Bank" },
    { kind = "innkeeper", text = "Innkeeper" },
    { kind = "flight", text = "Flight master" },
    { kind = "mailbox", text = "Mailbox" },
    { kind = "trainer", text = "Trainer" },
}
-- Where the arrow's step came from (UI/Arrow.lua `from`, its words) -> what
-- Hide this step drops. A step from elsewhere (the player's quests) has
-- nothing that drops it, so the row is off for it.
M.HIDE_BY = {
    { from = "your route", hide = "route", text = M.HIDE_TEXT },
    { from = "an errand stop", hide = "errand", text = "Clear this errand stop" },
    { from = "a party member you point at", hide = "follow", text = "Stop pointing at them" },
    { from = "your own waypoint", hide = "waypoint", text = "Clear your waypoint" },
    -- Owner fault F8 (lead section 1163): a step from the player's quests
    -- (a dungeon entrance included) is skipped and kept skipped
    -- (Nav/HiddenSteps.lua, Zen's zflow-zen6-f8-skip).
    { from = "your quests", hide = "quest", text = "Skip this step" },
}
-- Owner fault F8 (lead section 1163): point the arrow at a quest of the
-- log without dropping anything (Nav/QuestPick.lua api.Items / Choose).
M.PICK = "pick"
M.PICK_TEXT = "Point me at a quest..."
-- Owner fault F8 (b2): which zones the route uses and which quest lines it
-- follows (Nav/QuestChoice.lua api.Items / Do; keys "zone.*", "line.*").
M.WHERE = "where"
M.WHERE_TEXT = "Choose where to quest..."
-- Both under one row of the route level (the levels above are full).
M.TARGET = "target"
M.TARGET_TEXT = "Change where the arrow points..."

local function hideOf(step)
    if type(step.from) ~= "string" then return nil end
    for i = 1, #M.HIDE_BY do
        local by = M.HIDE_BY[i]
        if step.from:sub(1, #by.from) == by.from then return by.hide, by.text end
    end
    return nil
end

local function named(step)
    return type(step.name) == "string" and step.name ~= ""
end

-- The step row and its level: s.step = { name, from, open }, open true
-- while the arrow has a details window to open; s.nearest = { [kind] =
-- true } for the kinds with a place already seen; s.waypoint true while a
-- waypoint of the player's own is set.
-- Parity rows A1-44 and A1-45 (lead section 965): the custom route rows of
-- the step (Nav/Focus.lua), one level down so the step level stays within
-- Topics.MENU_MAX. s.step.quest: the step's quest id, or nil (a step with
-- no quest has no row). s.focus = { has = true while that quest is on a
-- custom route line, title = the line's title }. Add shows while it is on
-- no line, the two Remove rows while it is on one. The words are ours and
-- promise no routing: the route does not follow the custom route yet
-- (lead section 963), so Flow's "Go here next" is not said.
M.FOCUS = "step.focus"
M.FOCUS_ADD = "step.focus.add"
M.FOCUS_FROM = "step.focus.from"
M.FOCUS_LINE = "step.focus.line"
M.FOCUS_TEXT = "Custom route"
M.FOCUS_ADD_TEXT = "Add this step's quest line to your list"
M.FOCUS_FROM_TEXT = "Take this step and the rest of its line off your list"
M.FOCUS_LINE_TEXT = "Take its whole quest line off your list: %s"
M.FOCUS_UNNAMED = "this line"

local function questOf(step) return tonumber(step.quest) end

-- The custom route row with its level, or nil for a step with no quest.
function M.FocusRow(state)
    local s = read(state)
    if not questOf(s.step) then return nil end
    local rows
    if s.focus.has == true then
        local title = M.FOCUS_UNNAMED
        if type(s.focus.title) == "string" and s.focus.title ~= "" then title = s.focus.title end
        rows = {
            { key = M.FOCUS_FROM, text = M.FOCUS_FROM_TEXT },
            { key = M.FOCUS_LINE, text = M.FOCUS_LINE_TEXT:format(title) },
        }
    else
        rows = { { key = M.FOCUS_ADD, text = M.FOCUS_ADD_TEXT } }
    end
    return { key = M.FOCUS, text = M.FOCUS_TEXT, children = rows }
end

M.FOCUS_HOW = { [M.FOCUS_ADD] = "add", [M.FOCUS_FROM] = "from", [M.FOCUS_LINE] = "line" }

-- What a custom route row asks: { open } for the row itself, { focus =
-- "add" | "from" | "line", quest } for one of its rows, or nil when the
-- row is not offered now.
local function focusAction(key, s)
    local row = M.FocusRow(s)
    if not row then return nil end
    if key == M.FOCUS then return { open = key } end
    for _, child in ipairs(row.children) do
        if child.key == key then return { focus = M.FOCUS_HOW[key], quest = questOf(s.step) } end
    end
    return nil
end

function M.StepRow(state)
    local s = read(state)
    local nearest = {}
    for i = 1, #M.NEAREST_KINDS do
        local n = M.NEAREST_KINDS[i]
        nearest[#nearest + 1] = { key = M.NEAREST .. "." .. n.kind, text = n.text,
            disabled = (s.nearest[n.kind] ~= true) or nil }
    end
    local has = named(s.step)
    local text = M.STEP_NONE
    if has then text = s.step.name end
    local hideText = M.HIDE_NONE_TEXT
    local canHide = false
    if has then
        local what, words = hideOf(s.step)
        if what then
            canHide = true
            hideText = words
        end
    end
    local hideOff = nil
    if not canHide then hideOff = true end
    local rows = {
        { key = M.OPEN, text = "Open it", disabled = (not (has and s.step.open == true)) or nil },
        { key = M.HIDE, text = hideText, disabled = hideOff },
        { key = M.NEAREST, text = "Go to the nearest...", children = nearest },
        { key = M.WAYPOINT, text = "Your waypoint", disabled = (not s.waypoint) or nil },
        { key = M.WAY_SET, text = M.WAY_SET_TEXT },
        -- Lead section 387 R3: what the route includes, one level down so
        -- the top level stays short (M.RouteRow).
        M.RouteRow(s.route, s),
    }
    -- Parity B-30 (lead section 455): "Walk there instead" for a step with
    -- a shortcut (a travel spell, the hearthstone, a ride, a flight), and
    -- the way back once walking. Only the route choice changes
    -- (Nav/Travel.lua api.walk); nothing is cast, used or moved. Last in
    -- the level, and only while there is something to walk past.
    local walk = M.WalkRow(s.travel)
    local focus = M.FocusRow(s)
    if focus then rows[#rows + 1] = focus end
    local out = { key = M.STEP, text = text, children = rows }
    if walk then rows[#rows + 1] = walk end
    return out
end

M.WALK = "step.walk"
M.WALK_TEXT = "Walk there instead"
M.WALK_BACK = "Show the shortcut again"

-- s.travel = { how, skipped } as Nav/Travel.lua api.state gives it: how is
-- the shortcut this step would take ("spell", "hearth", "ride", "flight")
-- or nil, skipped true while the player walks past it. nil: no row.
function M.WalkRow(travel)
    if type(travel) ~= "table" then return nil end
    if travel.skipped == true then return { key = M.WALK, text = M.WALK_BACK } end
    if type(travel.how) == "string" then return { key = M.WALK, text = M.WALK_TEXT } end
    return nil
end

-- The keys from the top to the level the row `key` opens, or nil when no
-- row with children has that key.
function M.PathTo(items, key)
    local function walk(at, path)
        for i = 1, #at do
            local r = at[i]
            if type(r) == "table" and type(r.children) == "table" and type(r.key) == "string" then
                local deeper = {}
                for p = 1, #path do deeper[p] = path[p] end
                deeper[#deeper + 1] = r.key
                if r.key == key then return deeper end
                local found = walk(r.children, deeper)
                if found then return found end
            end
        end
        return nil
    end
    if type(items) ~= "table" then return nil end
    return walk(items, {})
end

local function routeAction(key, s)
    if key == M.STEP or key == M.NEAREST then return { open = key } end
    local has = named(s.step)
    if key == M.OPEN then
        if has and s.step.open == true then return { drawer = true } end
        return nil
    end
    if key == M.HIDE then
        local hide = hideOf(s.step)
        if has and hide then return { hide = hide } end
        return nil
    end
    if key == M.WAYPOINT then
        if s.waypoint then return { waypoint = true } end
        return nil
    end
    local kind = key:match("^nearest%.(.+)$")
    if kind and s.nearest[kind] == true then
        for i = 1, #M.NEAREST_KINDS do
            if M.NEAREST_KINDS[i].kind == kind then return { nearest = kind } end
        end
    end
    return nil
end
M.FEEDBACK = "feedback"
M.DUNGEONS = "dungeons"
M.FOLLOW = "follow"
M.FOLLOW_TEXT = "Point at a party member"
M.WAY_AT = "wayat"
M.WAY_AT_TEXT = "Waypoint at %s"
M.FOLLOW_STOP = "Stop pointing at them"
-- Lead section 382: the Professions tick; state.professions is its setting.
M.PROFESSIONS = "professions"
M.PROFESSIONS_TEXT = "Professions"
-- The window a row opens, by the module that owns it (lead section 318).
M.WINDOWS = { [M.DUNGEONS] = "dungeonWindow" }

-- FLOW-PARITY B-53 (Flow lists its runs in the arrow menu, Modules/Nav/
-- Dungeons.lua D:MenuItems): the Dungeon quests row and its level. With no
-- dungeon state (no Questie, or the read failed) the row is plain and
-- opens the window. With one, its level holds the window row, then what
-- Nav/DungeonMenu.lua's Section lists: a greyed line while Questie is read
-- or when no run has a quest for you, else each run, ticked when it is the
-- prepared one, a level of its own with DungeonMenu's RunItems (the counts
-- greyed, then only this run, prepare or cancel, the entrance, longer
-- lead-ins).
-- d: { reading = true } or { list = { { key, name, counts, rate, prepared,
--      only, entrance, long } }, prepared = key or nil }.
M.DUNGEONS_WINDOW = "dungeons.window"
M.DUNGEONS_WINDOW_TEXT = "Open the dungeon quests window"
M.DUNGEONS_NONE = "dungeons.none"
M.DUNGEONS_RUN = "dungeons.run."
function M.DungeonsRow(d, text)
    local row = { key = M.DUNGEONS, text = text }
    local DM = ns.DungeonMenu
    if type(d) ~= "table" or type(DM) ~= "table" then return row end
    local runs = {}
    if type(d.list) == "table" then
        for _, r in ipairs(d.list) do
            if type(r) == "table" and r.key ~= nil then runs[r.key] = r end
        end
    end
    local children = { { key = M.DUNGEONS_WINDOW, text = M.DUNGEONS_WINDOW_TEXT } }
    local n = 0
    for _, item in ipairs(DM.Section(d)) do
        if type(item) == "table" and not item.sep and not item.title then
            local run
            if item.action == "open" then run = runs[item.key] end
            if run ~= nil and n < DM.MAX_RUNS then
                n = n + 1
                local base = M.DUNGEONS_RUN .. tostring(run.key)
                local sub, info = {}, 0
                for _, it in ipairs(DM.RunItems(run, run)) do
                    if type(it) == "table" and not it.sep and not it.title then
                        local child
                        if it.action == nil then
                            info = info + 1
                            child = { key = base .. ".info" .. info, text = it.text, disabled = true }
                        else
                            child = { key = base .. "." .. tostring(it.action), text = it.text, checked = it.checked }
                            if it.disabled == true then child.disabled = true end
                        end
                        sub[#sub + 1] = child
                    end
                end
                local child = { key = base, text = item.text, children = sub }
                if item.checked == true then child.checked = true end
                children[#children + 1] = child
            elseif run == nil and item.disabled == true then
                children[#children + 1] = { key = M.DUNGEONS_NONE, text = item.text, disabled = true }
            end
        end
    end
    row.children = children
    return row
end

-- What a Dungeon quests row asks for: the row itself opens its level (the
-- window when there is none), the window row the window, a run its level,
-- and a row of a run that is offered { dungeon = the run's key, act =
-- "only" | "prepare" | "cancel" | "entrance" | "long" } for UI/Arrow.lua
-- to hand to UI/DungeonWindow.lua's MenuAct.
local function dungeonAction(key, s)
    local row = M.DungeonsRow(s.dungeons, "")
    if type(row.children) ~= "table" then
        if key == M.DUNGEONS then return { window = M.WINDOWS[M.DUNGEONS] } end
        return nil
    end
    if key == M.DUNGEONS then return { open = key } end
    if key == M.DUNGEONS_WINDOW then return { window = M.WINDOWS[M.DUNGEONS] } end
    local list = s.dungeons.list
    if type(list) ~= "table" then list = {} end
    for _, r in ipairs(list) do
        if type(r) == "table" and r.key ~= nil then
            local base = M.DUNGEONS_RUN .. tostring(r.key)
            for _, c in ipairs(row.children) do
                if c.key == base and type(c.children) == "table" then
                    if key == base then return { open = key } end
                    for _, a in ipairs(c.children) do
                        if a.key == key and a.disabled ~= true then
                            return { dungeon = r.key, act = key:sub(#base + 2) }
                        end
                    end
                end
            end
        end
    end
    return nil
end
M.MORE = "  >"

-- Lead section 387 R3: the Route level of the menu. Show and advise only.
M.ROUTE = "route"
M.SUGGEST_SETTING = "nav.dungeonSuggest"
M.ROUTE_TEXT = "Route includes %d of %d"
M.ROUTE_ROWS = { { "zones", "Zones" }, { "steps", "Steps" }, { "dungeons", "Dungeons" } }
M.SUGGEST_TEXT = "Suggest dungeons"

local function mapOf(stop)
    if type(stop) ~= "table" or type(stop.place) ~= "table" then return nil end
    return stop.place.map
end

-- What the route includes, counted from the trip list (all: Nav/Trip.lua
-- List, stops with kind, label, place) and the stops the arrow walks (on:
-- Nav/TripRoute.lua Current().stops). -> { steps, zones, dungeons }, each
-- { n, m }: n on the route, m in the trip and the route together. A
-- dungeon is a trip stop of kind "dungeon"; it is on the route when a
-- walked stop has its label. First guess at the counts: no list of every
-- dungeon or zone ships here.
function M.RouteCounts(all, on)
    all = type(all) == "table" and all or {}
    on = type(on) == "table" and on or {}
    local zonesOn, zonesAll, nOn, nAll = {}, {}, 0, 0
    local labelsOn = {}
    for _, stop in ipairs(on) do
        local map = mapOf(stop)
        if map ~= nil and not zonesOn[map] then zonesOn[map], nOn = true, nOn + 1 end
        if map ~= nil and not zonesAll[map] then zonesAll[map], nAll = true, nAll + 1 end
        if type(stop) == "table" and stop.label ~= nil then labelsOn[stop.label] = true end
    end
    local dOn, dAll = 0, 0
    for _, stop in ipairs(all) do
        local map = mapOf(stop)
        if map ~= nil and not zonesAll[map] then zonesAll[map], nAll = true, nAll + 1 end
        if type(stop) == "table" and stop.kind == "dungeon" then
            dAll = dAll + 1
            if stop.label ~= nil and labelsOn[stop.label] then dOn = dOn + 1 end
        end
    end
    return { steps = { #on, math.max(#on, #all) }, zones = { nOn, nAll }, dungeons = { dOn, dAll } }
end

-- FLOW-PARITY B-50 (Flow b657e6e5 Modules/Nav/Dungeons.lua ModeItems): the
-- prepared dungeon run's row in the Route level, and its level: the run's
-- line (Nav/DungeonRun.lua Line), then its choices (Items' rows with an
-- action; the grey count rows stay in the Dungeon quests window and the
-- "dungeon run" word, so the level is short). run: { line, items }; nil
-- with no line (no run prepared). A choice changes only the player's own
-- route plan.
M.RUN = "dungeonRun"
M.RUN_TEXT = "Dungeon run"
function M.RunRow(run)
    if type(run) ~= "table" or type(run.line) ~= "string" then return nil end
    local children = { { key = M.RUN .. ".line", text = run.line, disabled = true } }
    local items = run.items
    if type(items) ~= "table" then items = {} end
    for _, it in ipairs(items) do
        if type(it) == "table" and type(it.action) == "string" and type(it.text) == "string" then
            local row = { key = M.RUN .. "." .. it.action, text = it.text }
            if it.checked ~= nil then row.checked = it.checked == true end
            children[#children + 1] = row
        end
    end
    return { key = M.RUN, text = M.RUN_TEXT, children = children }
end

-- The top-level Route row and its level: the count rows (ticked when the
-- route holds any), then the Suggest dungeons switch.
-- route: { all, on, suggest } as M.RouteCounts takes them.
-- FLOW-PARITY A1-26 (Flow b657e6e5 Modules/Menu.lua RouteItems, the
-- includes): the kinds of stop the route takes, as tick rows. The rows are
-- Nav/ArrowMenuRows.lua's entries with an { include = kind } action;
-- kinds: the saved route kinds (nil: the defaults). A pick changes only
-- the player's own route plan. They follow the Suggest dungeons switch in
-- the Route level (route.kinds).
function M.IncludeRows(kinds)
    local R = ns.ArrowMenuRows
    if type(R) ~= "table" or type(R.Rows) ~= "function" or type(R.Action) ~= "function" then return {} end
    local out = {}
    for _, row in ipairs(R.Rows({ kinds = kinds })) do
        local a = R.Action(row.key)
        if type(a) == "table" and type(a.include) == "string" then
            out[#out + 1] = { key = row.key, text = row.text, checked = row.checked == true, include = a.include }
        end
    end
    return out
end

function M.RouteRow(route, s)
    route = type(route) == "table" and route or {}
    s = type(s) == "table" and s or {}
    local n = M.RouteCounts(route.all, route.on)
    local children = {}
    for _, r in ipairs(M.ROUTE_ROWS) do
        local c = n[r[1]]
        children[#children + 1] = { key = M.ROUTE .. "." .. r[1], text = ("%s %d of %d"):format(r[2], c[1], c[2]),
            checked = c[1] > 0, disabled = true }
    end
    children[#children + 1] = { key = M.ROUTE .. ".suggest", text = M.SUGGEST_TEXT, checked = route.suggest == true }
    for _, r in ipairs(M.IncludeRows(route.kinds)) do children[#children + 1] = r end
    -- FLOW-PARITY B-50: the prepared dungeon run, one level down.
    local run = M.RunRow(route.run)
    if run then children[#children + 1] = run end
    -- Owner fault F8: change what the arrow points at, here because the
    -- step level and the top level are both at Topics.MENU_MAX.
    local pick = type(s.pick) == "table" and s.pick or {}
    local where = type(s.where) == "table" and s.where or {}
    children[#children + 1] = { key = M.TARGET, text = M.TARGET_TEXT, children = {
        { key = M.PICK, text = M.PICK_TEXT, children = pick, disabled = (#pick == 0) or nil },
        { key = M.WHERE, text = M.WHERE_TEXT, children = where, disabled = (#where == 0) or nil },
    } }
    return { key = M.ROUTE, text = M.ROUTE_TEXT:format(n.steps[1], n.steps[2]), children = children }
end

-- Lead section 387 R3: the Buttons and Flow windows levels, one level under
-- Show. Show and advise only: a button row flips its own setting
-- (UI/WindowButtons.lua shows or hides the button, and makes none in
-- combat); a window row opens the add-on's own window, or closes it when
-- the window can say it is open.
M.MAP = "map"
M.MAP_TEXT = "World map"
M.MAP_NONE = "No world map switches here"

-- B-13, B-14 (Nav/MapToggles.lua MenuItems): flight masters and the route
-- on the world map, under Show in a level of their own: Show itself has
-- room for one more row only. toggles: { { key = "map.*", text, checked } }.
function M.MapRow(toggles)
    toggles = type(toggles) == "table" and toggles or {}
    local children = {}
    for _, r in ipairs(toggles) do
        if #children >= topics().MENU_MAX - 2 then break end
        if type(r) == "table" and type(r.key) == "string" and r.key:match("^map%.") and type(r.text) == "string" then
            children[#children + 1] = { key = r.key, text = r.text, checked = r.checked == true }
        end
    end
    if #children == 0 then children[1] = { key = M.MAP .. ".none", text = M.MAP_NONE, disabled = true } end
    return { key = M.MAP, text = M.MAP_TEXT, children = children }
end

M.BUTTONS = "buttons"
M.BUTTONS_TEXT = "Buttons"
M.BUTTONS_NONE = "No buttons on any window"
M.FLOW = "windows"
M.FLOW_TEXT = "Flow windows"
-- name: the module (k.use); open: what opens it; close and shown: what
-- closes it and says it is open (both, or the row only opens it).
M.FLOW_WINDOWS = {
    { name = "dungeonWindow", text = "Dungeon quests", open = "Open", close = "Close", shown = "Shown" },
    { name = "settingsPanel", text = "Settings", open = "Toggle" },
    { name = "sellList", text = "Sell list", open = "Show" },
    -- R9: the inventory list (UI/InventoryList.lua), look only; before
    -- this row only the slash word reached it.
    { name = "inventoryList", text = "Inventory", open = "Show" },
    { name = "feedback", text = "Feedback", open = "Open" },
    -- Owner, 2026-12-01: the advice panel (UI/Advisor.lua) never opens
    -- on its own; this row is its door in the arrow's menu. It stands
    -- here, with the other windows a row opens, and not on the top
    -- level: the top level already holds Topics.MENU_MAX rows in a
    -- full state (a party, the styles, the feedback row). The row
    -- opens it only — closing is the window's own close.
    { name = "advisor", text = "Advice", open = "Open" },
    -- D-33 / E-41 (2026-12-02): the Meters window and the price chart
    -- window, built on their data halves at last; rows at the end, as
    -- the advisor's was, so no standing row moves.
    { name = "metersWindow", text = "Meters", open = "Open", close = "Close", shown = "Shown" },
    { name = "priceChartWindow", text = "Price chart", open = "Open" },
    -- Owner via Muse, 2026-12-03: the boss loot panel and the in-dungeon
    -- tracker get their doors here; Topics.MENU_MAX went to 12 to hold them.
    { name = "bossLoot", text = "Boss loot", open = "Open", close = "Close", shown = "Shown" },
    { name = "dungeonTracker", text = "In this dungeon", open = "Open", close = "Close", shown = "Shown" },
}

-- buttons: { { key, text, setting, on, there } }, there false while the
-- setting row is missing.
function M.ButtonsRow(buttons)
    buttons = type(buttons) == "table" and buttons or {}
    local children = {}
    for _, b in ipairs(buttons) do
        if #children >= topics().MENU_MAX - 2 then break end
        if type(b) == "table" and type(b.key) == "string" then
            children[#children + 1] = { key = M.BUTTONS .. "." .. b.key, text = tostring(b.text or b.key),
                checked = b.on == true, disabled = (b.there ~= true) or nil }
        end
    end
    if #children == 0 then children[1] = { key = M.BUTTONS .. ".none", text = M.BUTTONS_NONE, disabled = true } end
    return { key = M.BUTTONS, text = M.BUTTONS_TEXT, children = children }
end

-- windows: { [name] = true } for each window that is ready.
function M.FlowRow(windows)
    windows = type(windows) == "table" and windows or {}
    local children = {}
    for _, w in ipairs(M.FLOW_WINDOWS) do
        children[#children + 1] = { key = M.FLOW .. "." .. w.name, text = w.text,
            disabled = (windows[w.name] ~= true) or nil }
    end
    return { key = M.FLOW, text = M.FLOW_TEXT, children = children }
end

-- What a Buttons or Flow windows row asks: { button = setting, on },
-- { flowWindow = name }, or nil for a row not there or not offered.
function M.WindowAction(key, s)
    local b = key:match("^buttons%.(.+)$")
    if b then
        for _, row in ipairs(s.buttons) do
            if type(row) == "table" and row.key == b and row.there == true and type(row.setting) == "string" then
                return { button = row.setting, on = row.on ~= true }
            end
        end
        return nil
    end
    local name = key:match("^windows%.(.+)$")
    for _, w in ipairs(M.FLOW_WINDOWS) do
        if w.name == name and s.windows[name] == true then return { flowWindow = name } end
    end
    return nil
end

local function childrenOf(items, key)
    for i = 1, #items do
        local row = items[i]
        if type(row) == "table" and row.key == key and type(row.children) == "table" then return row end
    end
    return nil
end

-- The rows on the screen for one level of the tree: the top level (no
-- path), or the children of the row named by path ({ "layout" }) under its
-- heading, with the way back last. A row that opens a level is marked
-- more = true and its words end in M.MORE; it keeps its children, so what
-- lies under a level can still be read. A path that leads nowhere gives
-- the top level.
function M.Level(items, path)
    items = type(items) == "table" and items or {}
    local at, parent = items, nil
    for i = 1, #(type(path) == "table" and path or {}) do
        local row = childrenOf(at, path[i])
        if not row then
            at, parent = items, nil
            break
        end
        at, parent = row.children, row
    end
    local out = {}
    if parent then out[#out + 1] = { title = true, text = parent.text } end
    for i = 1, #at do
        local row = at[i]
        if type(row) == "table" and type(row.children) == "table" then
            local copy = {}
            for field, value in pairs(row) do copy[field] = value end
            copy.text, copy.more = tostring(row.text) .. M.MORE, true
            out[#out + 1] = copy
        else
            out[#out + 1] = row
        end
    end
    if parent then out[#out + 1] = { key = M.BACK, text = topics().MENU.back } end
    return out
end

-- Every level of the tree with its row count as M.Level shows it:
-- { { path = "top" | "layout" | ..., rows = n }, ... }, the top first.
function M.Counts(items)
    local out = {}
    local function walk(at, path, name)
        out[#out + 1] = { path = name, rows = #M.Level(items, path) }
        for i = 1, #at do
            local row = at[i]
            if type(row) == "table" and type(row.children) == "table" and type(row.key) == "string" then
                local deeper = {}
                for p = 1, #path do deeper[p] = path[p] end
                deeper[#deeper + 1] = row.key
                walk(row.children, deeper, row.key)
            end
        end
    end
    walk(type(items) == "table" and items or {}, {}, "top")
    return out
end

-- What choosing the row `key` asks for, or nil for a row that is not there
-- or not offered:
--   a layout action for Nav.ArrowApply ({ op = ... }), { style = key },
--   { open = key } for a row that opens its level ({ open = false }: back
--   to the top), { settings = topic id } / { settings = true } for a
--   row that opens the settings page (at that topic, or where it was), or
--   { feedback = true } for the row that opens the feedback window (only
--   with state.feedback true).
-- Opening a level or the settings changes nothing that is saved.
function M.Action(key, state)
    if type(key) ~= "string" then return nil end
    local s = read(state)
    if key == M.BACK then return { open = false } end
    -- A1-44, A1-45: the custom route rows.
    if key == M.FOCUS or M.FOCUS_HOW[key] then return focusAction(key, s) end
    -- Lead section 387, R3: the route rows.
    if key == M.STEP or key == M.NEAREST or key == M.OPEN or key == M.HIDE or key == M.WAYPOINT
        or key:match("^nearest%.") then
        return routeAction(key, s)
    end
    if key == M.PICK then
        if #s.pick > 0 then return { open = key } end
        return nil
    end
    if key == M.TARGET then return { open = key } end
    if key == M.WHERE then
        if #s.where > 0 then return { open = key } end
        return nil
    end
    if key:match("^zone%.") or key:match("^line%.") then
        for i = 1, #s.where do
            if type(s.where[i]) == "table" and s.where[i].key == key then return { where = key } end
        end
        return nil
    end
    if key:sub(1, #M.PICK + 1) == M.PICK .. "." then
        for i = 1, #s.pick do
            if type(s.pick[i]) == "table" and s.pick[i].key == key then return { pick = key } end
        end
        return nil
    end
    if key == M.DUNGEONS or key:sub(1, #M.DUNGEONS + 1) == M.DUNGEONS .. "." then
        return dungeonAction(key, s)
    end
    if key == "layout" or key == "show" then return { open = key } end
    if key == "style" then
        for i = 1, #s.styles do
            if type(s.styles[i]) == "table" and type(s.styles[i].key) == "string" then return { open = key } end
        end
        return nil
    end
    if key == "settings" then return { settings = true } end
    -- Parity B-30: { walk = true } to walk past the shortcut, false for
    -- it back; only while the row is offered.
    if key == M.WALK then
        local row = M.WalkRow(s.travel)
        if not row then return nil end
        return { walk = row.text == M.WALK_TEXT }
    end
    -- B-50: the Dungeon run level, and { run = action } for a choice it
    -- offers (Nav/DungeonRun.lua Act); its line chooses nothing.
    if key == M.RUN or key:sub(1, #M.RUN + 1) == M.RUN .. "." then
        local run
        if type(state) == "table" and type(state.route) == "table" then run = state.route.run end
        local row = M.RunRow(run)
        if not row then return nil end
        if key == M.RUN then return { open = key } end
        for _, r in ipairs(row.children) do
            if r.key == key and r.disabled ~= true then return { run = key:sub(#M.RUN + 2) } end
        end
        return nil
    end
    -- Lead section 387 R3: the Route level; its count rows choose nothing.
    -- A1-26: { include = kind, on = the new value } for an include row.
    if key:match("^route%.include%.") then
        local kinds = nil
        if type(state) == "table" and type(state.route) == "table" then kinds = state.route.kinds end
        for _, r in ipairs(M.IncludeRows(kinds)) do
            if r.key == key then return { include = r.include, on = not r.checked } end
        end
        return nil
    end
    if key == M.ROUTE then return { open = key } end
    if key == M.ROUTE .. ".suggest" then
        local route = type(state) == "table" and type(state.route) == "table" and state.route or {}
        return { setting = M.SUGGEST_SETTING, on = route.suggest ~= true }
    end
    -- Lead section 382: { professions = the new value } for the tick.
    if key == M.PROFESSIONS then return { professions = not s.professions } end
    if M.WINDOWS[key] then return { window = M.WINDOWS[key] } end
    -- Lead section 387 R3: Buttons and Flow windows.
    if key == M.BUTTONS or key == M.FLOW then return { open = key } end
    -- B-13, B-14: the World map level, and { mapToggle = key } for
    -- Nav/MapToggles.lua's Toggle (only a row it offered).
    if key == M.MAP then return { open = key } end
    if key:match("^map%.") then
        for _, r in ipairs(s.mapToggles) do
            if type(r) == "table" and r.key == key then return { mapToggle = key } end
        end
        return nil
    end
    if key:match("^buttons%.") or key:match("^windows%.") then return M.WindowAction(key, s) end
    -- Parity A1-40: { wayPrompt = true } opens the waypoint box.
    if key == M.WAY_SET then return { wayPrompt = true } end
    -- Parity A1-42: a waypoint where a member (by unit) stands now.
    local at = key:match("^wayat%.(.+)$")
    if at then return { wayAt = at } end
    -- G47: the follow level, a member (by unit), or stop ({ follow = false }).
    if key == M.FOLLOW then return { open = key } end
    local unit = key:match("^follow%.(.+)$")
    if unit then
        if unit == "stop" then return { follow = false } end
        return { follow = unit }
    end
    if key == "feedback" then
        if s.feedback then return { feedback = true } end
        return nil
    end
    local topicId = key:match("^settings%.(.+)$")
    if topicId then
        local topic = topics().Find(topicId)
        if topic and topic.id == topicId then return { settings = topic.id } end
        return nil
    end
    if key == "reset" then return { op = "reset" } end
    if key == "restack" then
        if s.stacked then return nil end
        return { op = "restack" }
    end
    if key == "separate" then
        if not s.stacked then return nil end
        return { op = "mode", mode = "separate" }
    end
    local kind, which = key:match("^(%a+)%.(.+)$")
    if kind == "text" and NAMES[which] then
        return { op = "text", key = which, on = s.text[which] == false }
    end
    if kind == "show" and NAMES[which] then
        return { op = "hide", key = which, on = not s.hidden[which] }
    end
    if kind == "style" then
        for i = 1, #s.styles do
            local style = s.styles[i]
            if type(style) == "table" and style.key == which then
                if not styleOffered(s, which) then return nil end
                return { style = which }
            end
        end
    end
    return nil
end

-- Escape (owner default N1): Escape closes an open menu and does nothing
-- else. With no menu open the key is not taken, so the game's own Escape
-- (its windows, its game menu) goes on as before.
--
-- Only the decision and the close are here. No key reaches this yet:
--   the client's menu (Core/Client.lua) is an unnamed full-screen catcher
--     with a panel on it. It listens to no key, and without a name it
--     cannot be listed in the game's UISpecialFrames, which is how the
--     game closes a window at Escape and leaves the key alone otherwise.
--   an arrow handle has no way to be told of a key and does not say
--     whether its menu is open.
--   the fake client (Core/ClientFake.lua) has no key press for a handle.
-- Whoever hears the key (the catcher is shown only while a menu is open)
-- hands it to OnKey with the handle the menu is open for.
M.ESCAPE = "ESCAPE"

-- What the key asks of the menu: { close = true }, or nil for a key that
-- is not the menu's. open is true only while a menu is open.
function M.Key(key, open)
    if key == M.ESCAPE and open == true then return { close = true } end
    return nil
end

-- A key was pressed. h is the arrow handle the menu is open for; open as
-- for Key. -> true when the key was the menu's and the menu was closed
-- (the key is taken: the game must not see it), false otherwise (the key
-- is the game's). Closing chooses no row and changes nothing else.
function M.OnKey(h, key, open)
    if M.Key(key, open) == nil then return false end
    if type(h) ~= "table" or type(h.menu) ~= "function" then return false end
    return (pcall(h.menu, nil))
end

local function add(out, lines)
    if type(lines) ~= "table" then return end
    for i = 1, #lines do out[#out + 1] = tostring(lines[i]) end
end

-- The tooltip's lines for the arrow under the pointer, or nil for no arrow:
--   { key = "quest" | "prof", stacked, both, drawer,
--     lines = { quest = { ... }, prof = { ... } }, route = { ... } }
-- route (P-TRIP slice 2, optional): the lines of the route the quest arrow
-- walks (Nav/Trip.lua P.TipLines), after the quest arrow's own lines.
-- here (R-09, optional): { header, lines } from Nav/AlsoHere.lua, the other
-- steps in the area once arrived; a blank line, the header, then the lines,
-- after the route's lines.
-- The arrow's name, its step's lines, and last how to use it. Stacked with
-- both showing, the needle is under the quest arrow and takes no mouse, so
-- the quest arrow's tooltip carries the needle's lines too. A click is
-- promised only when there is a drawer to open.
function M.Tip(state)
    if type(state) ~= "table" or NAMES[state.key] == nil then return nil end
    local lines = type(state.lines) == "table" and state.lines or {}
    local out = { NAMES[state.key] }
    add(out, lines[state.key])
    -- A1-12: the step's quest (Nav/QuestTip.lua), under the step's lines.
    if state.key == "quest" then add(out, state.quest) end
    if state.key == "quest" then add(out, state.route) end
    local here = state.here
    if state.key == "quest" and type(here) == "table" and type(here.lines) == "table" and #here.lines > 0 then
        out[#out + 1] = " "
        out[#out + 1] = tostring(here.header or "")
        add(out, here.lines)
    end
    if state.key == "quest" and state.stacked and state.both then
        out[#out + 1] = NAMES.prof
        add(out, lines.prof)
    end
    local usage = "Right-click: menu. Ctrl-drag: move."
    if state.drawer then usage = "Click: details. " .. usage end
    if state.key == "quest" and type(here) == "table" then usage = "You're there. " .. usage end
    out[#out + 1] = usage
    return out
end
