local _, ns = ...
-- A tracker row's click and its right-click menu (FLOW-PARITY A2-19), the
-- logic half: after legacy Flow's Modules/Nav/RouteTracker.lua (a step
-- row's OnClick, :332-360). The menu and the row are drawn by the drawing
-- lane (a MUSE NEED); this file says what they hold and what a click asks
-- for, as plain data. Pure Lua 5.1: no client calls.
--
--   TM.Click(row) -> what a left click does (lead section 980: as it was):
--     { action = "step" }         a row with a place: the step card, else
--                                 the map (UI/RouteTracker.lua openRow)
--     { action = "blocked", why } a held stop says why, as Flow printed
--     { action = "none" }         anything else
--   TM.Items(row, state) -> the right-click entries, in order:
--     { title = true, words }, then each { key, words, enabled, action }:
--       questLog  pick the quest in the quest log (a quest's stop, while
--                 state.canSelect is not false)
--       point     set your waypoint at the step (a stop with a place)
--       next      add the step's quest line to the custom route
--                 (state.canNext, not a held stop)
--       hide      leave the step off the route (state.canHide)
--     then the route's order as tick rows (checked = the one in use):
--       sort:distance, sort:xp (state.sort, "distance" unless "xp")
--     state = TM.State's { canSelect, canNext, canHide } and sort. An
--     entry a row or the route cannot do is listed, not enabled: the menu
--     keeps its shape.
-- Flow's focus items (custom routes) and the route menu's "what it
-- includes" are not here: the route modes are their own surface (lead
-- section 651).
--
-- A2-19 wiring (Zen builder 1, lead section 973 item 5): the entries act
-- through what Z-Flow has now. deps = { client, store, focus }:
--   TM.State(deps, row) -> { canSelect, canNext, canHide }
--     canSelect the client can pick a quest in the quest log
--              (client.selectQuest, Core/Client.lua; it opens no window:
--              opening the log from add-on code taints it, and Flow did
--              not either, Nav.lua:3343-3368; open the quest log to see it)
--     canNext  a custom route to add the row's quest line to (Nav/Focus.lua
--              Add: "next" puts its quest line on the custom route)
--     canHide  the row is a quest step HiddenSteps can key (Nav/HiddenSteps.lua)
--   TM.Do(item, row, deps) -> true when done, false when not:
--     selectQuest client.selectQuest(quest); point Waypoint.SetAt (your
--     waypoint, char); next focus.Add(quest); hide HiddenSteps.Hide;
--     sort the route's saved order (TripRoute.SORT_PATH).
--   The left click on a tracker row stays as it was (the step card, else
--   the map; lead section 980): picking the quest in the log is only a
--   right-click entry. The right-click menu itself is drawn by the kit (a
--   MUSE NEED: the tracker row has no right click yet).
ns.Nav = ns.Nav or {}
local N = ns.Nav
local TM = {}
N.TrackerMenu = TM

-- Our own words (lead section 985, §757); "next" is the arrow menu's own
-- words for the same action (UI/ArrowMenu.lua M.FOCUS_ADD_TEXT).
TM.QUEST_LOG = "Pick it in your quest log (open your quest log to see it)"
TM.POINT = "Set your waypoint at this step"
TM.NEXT = "Add this step's quest line to your list"
TM.HIDE = "Leave this step off the route"
TM.STEP = "This step"
-- The order's words are Muse's (lead section 651); TripRoute's own when it
-- has them.
TM.SORTS = { "distance", "xp" }
TM.SORT_WORDS = { distance = "Shortest first", xp = "Most XP first" }

local function sortWords(sort)
    local T = N.TripRoute
    if type(T) == "table" and type(T.SORT_LABELS) == "table" and type(T.SORT_LABELS[sort]) == "string" then
        return T.SORT_LABELS[sort]
    end
    return TM.SORT_WORDS[sort]
end

local function placed(row)
    local p = row.place
    return type(p) == "table" and p.map ~= nil and type(p.x) == "number" and type(p.y) == "number"
end

function TM.Click(row)
    if type(row) ~= "table" then return { action = "none" } end
    if row.held ~= nil then return { action = "blocked", why = tostring(row.held) } end
    if placed(row) then return { action = "step" } end
    return { action = "none" }
end

function TM.Items(row, state)
    if type(row) ~= "table" then return {} end
    if type(state) ~= "table" then state = {} end
    local words = TM.STEP
    if type(row.label) == "string" and row.label ~= "" then words = row.label end
    local items = { { title = true, words = words } }
    items[#items + 1] = { key = "questLog", words = TM.QUEST_LOG, action = "selectQuest",
                          enabled = row.quest ~= nil and state.canSelect ~= false }
    items[#items + 1] = { key = "point", words = TM.POINT, action = "point", enabled = placed(row) }
    items[#items + 1] = { key = "next", words = TM.NEXT, action = "next",
                          enabled = state.canNext == true and row.held == nil and placed(row) }
    items[#items + 1] = { key = "hide", words = TM.HIDE, action = "hide", enabled = state.canHide == true }
    local using = "distance"
    if state.sort == "xp" then using = "xp" end
    for _, sort in ipairs(TM.SORTS) do
        items[#items + 1] = { key = "sort:" .. sort, words = sortWords(sort), action = "sort", enabled = true,
                              checked = sort == using }
    end
    return items
end

function TM.State(deps, row)
    if type(deps) ~= "table" then deps = {} end
    local st = { canSelect = false, canNext = false, canHide = false }
    if type(deps.client) == "table" and type(deps.client.selectQuest) == "function" then st.canSelect = true end
    if type(deps.focus) == "table" and type(deps.focus.Add) == "function" then st.canNext = true end
    local HS = N.HiddenSteps
    if type(row) == "table" and type(HS) == "table" and type(HS.KeyOf) == "function" then
        local ok, key = pcall(HS.KeyOf, row)
        st.canHide = ok and key ~= nil
    end
    return st
end

function TM.Do(item, row, deps)
    if type(item) ~= "table" or type(row) ~= "table" then return false end
    if type(deps) ~= "table" then deps = {} end
    local action = item.action
    if action == "selectQuest" then
        local c = deps.client
        if row.quest == nil or type(c) ~= "table" or type(c.selectQuest) ~= "function" then return false end
        local ok, done = pcall(c.selectQuest, row.quest)
        return ok and done == true
    end
    if action == "next" then
        local f = deps.focus
        if row.quest == nil or type(f) ~= "table" or type(f.Add) ~= "function" then return false end
        local ok, done = pcall(f.Add, row.quest)
        return ok and done ~= false and done ~= nil
    end
    if action == "hide" then
        local HS, store = N.HiddenSteps, deps.store
        if type(HS) ~= "table" or type(HS.KeyOf) ~= "function" or type(HS.Hide) ~= "function" or store == nil then
            return false
        end
        local okK, key = pcall(HS.KeyOf, row)
        if not okK or key == nil then return false end
        local ok, done = pcall(HS.Hide, store, key, row.label)
        return ok and done ~= false and done ~= nil
    end
    if action == "point" then
        local W, store, p = N.Waypoint, deps.store, row.place
        if type(W) ~= "table" or type(W.SetAt) ~= "function" or type(store) ~= "table"
            or type(store.table) ~= "function" or type(p) ~= "table" then
            return false
        end
        local okS, slot = pcall(store.table, store, W.SCOPE, W.PATH)
        if not okS or type(slot) ~= "table" then return false end
        local label = nil
        if type(row.label) == "string" then label = row.label end
        local ok, wp = pcall(W.SetAt, slot, p.map, p.x, p.y, label)
        return ok and wp ~= nil
    end
    if action == "sort" then
        local T, store = N.TripRoute, deps.store
        local sort = nil
        if type(item.key) == "string" then sort = item.key:match("^sort:(%a+)$") end
        if type(T) ~= "table" or type(T.SORT_LABELS) ~= "table" or type(store) ~= "table"
            or type(store.set) ~= "function" or sort == nil or T.SORT_LABELS[sort] == nil then
            return false
        end
        local ok, done = pcall(store.set, store, "account", T.SORT_PATH, T.SORT_LABELS[sort])
        return ok and done ~= false
    end
    return false
end
