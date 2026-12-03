-- The Dungeon Quests window (lead sections 303 item 6 and 318). Left: the
-- dungeons in level order with a search in the header. Right: three tabs,
-- Quests (first), Bosses and Map. Quests: the five groups of
-- Nav/DungeonStates.lua, "Not for you" folded, one line per quest with its
-- level, "Step n of m" and "Available at Level X". Show on map sets the
-- player's own waypoint (Nav/Waypoint.lua) at the dungeon's entrance.
-- Bosses: every boss of the dungeon as a card with its face (greyed when
-- this account has killed it) and what it can drop under it, with the drops
-- this account saw marked (Nav/DungeonRead.lua R.Loot, lead DISPATCH 426).
-- Each dungeon in the list carries its level range; a summary line above
-- the tabs names the picked one, its range and its quest count.
-- Every empty pane says what is missing and how to get it.
--
-- Built from the kit's parts only (UI/Kit.lua, drawn by client.kitWindow):
-- this file names no template, colour, font or size, and works out nothing:
-- the states, groups, chain lines, search, entrance and loot are
-- Nav/DungeonStates.lua's and Nav/DungeonRead.lua's.
--
-- LOOK ONLY, apart from the waypoint the player asks for with the button:
-- nothing is accepted, targeted, cast or clicked for the player.
--
--   W.Declare(k, diag) -> api     api.Open(), api.Close(), api.Shown()
--   `<slash> dungeons` opens it; so does the arrow menu's row
--   (UI/ArrowMenu.lua M.WINDOWS).
-- Its place is kept, account wide, at W.PATH.
-- Each quest line carries the kit's quest picture for its group
-- (Kit.look.icon, UI/Kit/Theme.lua); this file names no picture itself.
-- Not tested in game.
local _, ns = ...

local W = {}
ns.DungeonWindow = W

W.NAME = "dungeonWindow"
W.ID = "dungeons"
W.WORD = "dungeons"
W.HELP = "open the Dungeon Quests window; with a dungeon's name, plan that run;"
    .. " long and a dungeon's name: plan its longer lead-ins too, or not"
-- B-53 (lead section 1029): "dungeons long <name>" turns longer lead-ins on
-- or off for that dungeon (Nav/DungeonRun.lua SetLong) and says how many
-- quests there are to pick up before you go now. Our own words.
W.LONG_ON = "longer lead-ins are planned now: %d to pick up before you go."
W.LONG_OFF = "longer lead-ins are left for a later run again: %d to pick up before you go."
W.LONG_NOT_SAVED = "that choice could not be saved; nothing changed."
-- B-53: the arrow menu's Dungeons level (api.MenuState, api.MenuAct). The
-- list is kept MENU_KEEP seconds: the menu asks on each look and click.
W.MENU_KEEP = 3
W.MENU_CANCELLED = "this run is cancelled; nothing is prepared now."
W.MENU_LEFT = "off this run's route; it stays prepared."
W.MENU_BACK = "back on this run's route."
W.MENU_NOT_READY = "the dungeon quests are not read yet."
W.MENU_NOT_PREPARED = "this run is not the prepared one; nothing changed."
W.MENU_NO_ENTRANCE = "no entrance is known for this run."
-- FLOW-PARITY B-49 (lead section 496 item 2): the word with a dungeon's name
-- plans that run from chat, by the code of the Plan the run button, and
-- says the planned stops.
W.NO_SUCH = "no dungeon called \"%s\"."
W.CLOSE = "Close matches: %s"
W.SEE_ALL = "Type %s dungeons to see them all."
W.STOP = "%d. %s"
W.LEFT_OFF = "Left off: %s"
W.CLOSE_MAX = 6
W.HEADER = "Dungeon Quests"
W.SEARCH = "Search dungeons"
W.TABS = { "Quests", "Bosses", "Map" }
W.SHOW_ON_MAP = "Show on map"
-- P-TRIP (S40): hands the dungeon run (Nav/DungeonRead.lua R.Run) to the
-- route (Nav/TripRoute.lua), which the quest arrow walks. Quests tab only.
-- B-52: with "Get ready" steps before it (R.Ready) for training due, a
-- repair and a bank the player has seen.
W.PLAN_RUN = "Plan the run"
W.NO_ROUTE = "Routes are not loaded."
W.BOSS_LOOT = "learned.bossLoot"   -- account, UI/BossLoot.lua
W.DROPS = "learned.drops"          -- character, Items/Drops.lua
-- Bosses tab: under a killed boss's name, the one word for its state (its
-- face already says it: the card stands off, and the kit greys the face).
W.KILLED = "Killed"
-- Where the window was left, account wide: { point, width, height }
-- (Twin review 18:06, F1). Read back through ns.Kit.Place.
W.PATH = "layout.dungeonWindow"
-- Bosses tab: item names not read yet are asked again this many times, this
-- many seconds apart, for each dungeon picked.
W.READ_TRIES = 5
W.READ_WAIT = 1

-- The tone a group's lines are drawn in (the kit's three words).
local TONE = { log = "good", later = "warn", notforyou = "bad" }
-- The kit's quest picture for a group's lines, by its name in Kit.look.icon.
local ICON = { log = "questInLog", pickup = "questAvailable", inside = "questAvailable",
    later = "questLater", notforyou = "questNotForYou" }

local function iconOf(group)
    local icons = ns.Kit and ns.Kit.look and ns.Kit.look.icon
    return type(icons) == "table" and icons[ICON[group]] or nil
end

-- A boss card's picture: the face the reader got for it (Nav/DungeonRead
-- R.Loot, from client.creatureIcon), else the kit's own boss picture, so a
-- boss never stands as bare words.
local function bossPicture(face)
    if face ~= nil then return face end
    local icons = ns.Kit and ns.Kit.look and ns.Kit.look.icon
    if type(icons) == "table" then return icons.boss end
    return nil
end

local function join(a, b)
    if a and b then return a .. " · " .. b end
    return a or b
end

function W.Declare(k, diag)
    local api = {}
    local ctx, handle
    local st
    local view = { search = "", pick = nil, tab = 1, folded = {}, said = nil, reads = 0 }
    local cancelStep, cancelRead
    local render

    local R, S = ns.DungeonRead, ns.DungeonStates
    local id = k.id or ns.id

    local function client() return ctx and ctx.client or k.client end

    -- The reader's index, built in slices out of the way of the frame.
    local function index()
        if st and st.state ~= "failed" and st.state ~= "noquestie" then return end
        st = R.Start(client())
        if st.state == "building" and ctx and ctx.sched then
            cancelStep = ctx.sched:every(W.NAME, 0.05, function()
                R.Step(st, client(), R.SLICE)
                if st.state ~= "building" then
                    if cancelStep then cancelStep() end
                    cancelStep = nil
                    if render then render() end
                end
            end)
        end
    end

    local function picked(list)
        for i, d in ipairs(list) do
            if d.key == view.pick then return i, d end
        end
        if list[1] then
            view.pick = list[1].key
            return 1, list[1]
        end
        return nil, nil
    end

    local function empty(why) return { kind = "empty", key = "empty", text = why[1], how = why[2] } end

    local function showOnMap(d)
        local e, why = R.Entrance(st, client(), d and d.key)
        if not e then
            view.said = why[1]
            return
        end
        local Wp = ns.Nav.Waypoint
        local wp, reason = Wp.Set(Wp.Slot(k.store), { map = e.map }, e.text)
        view.said = wp and ("Waypoint set: " .. tostring(Wp.Text(wp)) .. ".") or (tostring(reason) .. ".")
    end

    -- FLOW-PARITY B-52 (lead section 471, from lane B's route-b 464899f6):
    -- "Get ready on the way". The steps to put before a run, read when the
    -- button is pressed: training due (Nav/ClassTrainerStep.lua), a repair
    -- while the gear is low (Nav/RepairStep.lua), and the nearest bank the
    -- player has seen on this map (Nav/Errand.lua). A module that is not
    -- loaded or a read that raises gives no step. Look only.
    -- Second answer (lead section 493): words-only rows for the route's
    -- left list, for training or a repair that is due with no place known.
    -- B-52 (lead section 1013): read through DungeonRead R.ReadyFor, the
    -- one rule the dungeon menu uses too (training: class, weapon,
    -- profession; selling and repairs; the bank only when worth a stop).
    local function readySteps()
        if type(R.ReadyFor) ~= "function" then return {}, {} end
        local ok, steps, left = pcall(R.ReadyFor, k)
        if not ok or type(steps) ~= "table" then return {}, {} end
        if type(left) ~= "table" then left = {} end
        return steps, left
    end

    -- wing (B-57): that wing's run only. Answers true when a run is planned.
    -- prep: false leaves out the get-ready steps; nil asks dungeonRun.
    local function planRun(d, wing, prep)
        local run, why = R.Run(st, client(), d and d.key, wing)
        if not run then
            view.said = why[1]
            return false
        end
        local trip = k.use and k.use(ns.Nav.TripRoute.NAME)
        if not trip or type(trip.Run) ~= "function" then
            view.said = W.NO_ROUTE
            return false
        end
        -- B-52: the get-ready steps go first; the player does each.
        -- B-50: "Get ready on the way" can be turned off on the dungeon
        -- route's menu (Nav/DungeonRun.lua); on unless it is.
        local runs = k.use and k.use("dungeonRun")
        local ready, words = {}, {}
        if prep == nil and type(runs) == "table" and type(runs.PrepOn) == "function" then prep = runs.PrepOn() end
        if prep ~= false then
            ready, words = readySteps()
        end
        if #ready > 0 then
            local steps = {}
            for _, s in ipairs(ready) do steps[#steps + 1] = s end
            for _, s in ipairs(run.steps) do steps[#steps + 1] = s end
            run.steps = steps
        end
        if #words > 0 then
            local left = {}
            for _, row in ipairs(words) do left[#left + 1] = row end
            for _, row in ipairs(type(run.left) == "table" and run.left or {}) do left[#left + 1] = row end
            run.left = left
        end
        view.said = trip.Run(run)
        -- B-50: the run is prepared; the line under the arrow says it.
        if type(runs) == "table" and type(runs.Prepared) == "function" then
            pcall(runs.Prepared, d.key, d.name, wing, #run.steps)
        end
        return true
    end

    local function footer(d)
        local e = R.Entrance(st, client(), d and d.key)
        local buttons = { { kind = "button", key = "showOnMap", text = W.SHOW_ON_MAP, enabled = e ~= nil,
                tooltip = e == nil and R.WHY_NO_ENTRANCE[1] or nil,
                onClick = function()
                    showOnMap(d)
                    render()
                end } }
        if view.tab == 1 then
            local run, why = R.Run(st, client(), d and d.key)
            buttons[#buttons + 1] = { kind = "button", key = "planRun", text = W.PLAN_RUN, enabled = run ~= nil,
                tooltip = run == nil and why and why[1] or nil,
                onClick = function()
                    planRun(d)
                    render()
                end }
        end
        return { kind = "footer", key = "footer", text = view.said or "", buttons = buttons }
    end

    local function questsPane(d, out)
        local pane = R.Pane(st, client(), d.key)
        if pane.why then
            out[#out + 1] = empty(pane.why)
            return
        end
        local rows = {}
        for _, g in ipairs(pane.groups) do
            if #g.rows > 0 then
                local folded = view.folded[g.id]
                if folded == nil then folded = g.folded == true end
                rows[#rows + 1] = { kind = "section", key = "group." .. g.id,
                    text = g.title .. " (" .. #g.rows .. ")", folded = folded,
                    onFold = function(now)
                        view.folded[g.id] = now
                        render()
                    end }
                if not folded then
                    for _, r in ipairs(g.rows) do
                        rows[#rows + 1] = { kind = "line", text = r.name, icon = iconOf(g.id),
                            sub = join(join(r.chain, r.note), r.giver),
                            right = r.level and ("Level " .. tostring(r.level)) or nil, tone = TONE[g.id] }
                    end
                end
            end
        end
        out[#out + 1] = { kind = "scroll", key = "quests", children = rows }
    end

    local function bossesPane(d, out)
        local book = k.store:get("account", W.BOSS_LOOT)
        local drops = k.store:get("char", W.DROPS)
        local loot = R.Loot(st, client(), d.key, book, drops)
        if loot.why then
            out[#out + 1] = empty(loot.why)
            return
        end
        -- Lead DISPATCH 426: every boss with what it can drop, before the
        -- first kill. A drop this account saw is marked, never counted as
        -- the heading; a boss with no list says so in plain words.
        local rows = {}
        for _, b in ipairs(loot.bosses) do
            -- The boss as a card: its face first, its name beside it. A
            -- boss this account has killed stands off: the kit's card draw
            -- greys its face and dims its name, so killed reads on the
            -- picture, with the one word under it.
            local card = { kind = "card", text = tostring(b.name or R.BOSS_UNNAMED),
                icon = bossPicture(b.face), enabled = true }
            if (b.kills or 0) > 0 then
                card.enabled = false
                card.sub = W.KILLED
            end
            rows[#rows + 1] = card
            if #b.items == 0 then
                rows[#rows + 1] = { kind = "line", text = R.BOSS_NO_DATA[1], sub = R.BOSS_NO_DATA[2] }
            end
            for _, it in ipairs(b.items) do
                rows[#rows + 1] = { kind = "itemLine", name = it.name, quality = it.quality, icon = it.icon,
                    item = it.item, note = it.seen and R.SEEN or nil }
            end
        end
        out[#out + 1] = { kind = "scroll", key = "bosses", children = rows }
        -- Items the client had not read yet get their names a moment later:
        -- drawn again a few times, then left as they are.
        if loot.unread > 0 and view.reads < W.READ_TRIES and not cancelRead and ctx and ctx.sched then
            view.reads = view.reads + 1
            cancelRead = ctx.sched:after(W.NAME, W.READ_WAIT, function()
                cancelRead = nil
                if view.tab == 2 and render then render() end
            end)
        end
    end

    local function mapPane(d, out)
        local e, why = R.Entrance(st, client(), d.key)
        if not e then
            out[#out + 1] = empty(why)
            return
        end
        out[#out + 1] = { kind = "line", key = "entrance", text = "Entrance",
            sub = string.format("%.1f, %.1f", e.x, e.y) }
    end

    local function tree()
        local children = {
            { kind = "header", key = "header", title = W.HEADER,
              search = { placeholder = W.SEARCH, text = view.search, onText = function(text)
                  view.search = type(text) == "string" and text or ""
                  view.pick = nil
                  render()
              end } },
        }
        if not st or st.state ~= "ready" then
            local pane = R.Pane(st, client(), nil)
            children[#children + 1] = empty(pane.why or S.WHY.noDungeon)
        else
            local list = R.Search(R.List(st), view.search)
            local names = {}
            for i, d in ipairs(list) do names[i] = S.ListText(d) end
            local sel, d = picked(list)
            children[#children + 1] = { kind = "topicList", key = "dungeons", items = names, selected = sel,
                onSelect = function(i)
                    if list[i] then view.pick, view.said, view.reads = list[i].key, nil, 0 end
                    render()
                end }
            -- Lead DISPATCH 343: as the journal's, the dungeon's name with
            -- its level range above the tabs, its quest count below.
            if d then
                children[#children + 1] = { kind = "line", key = "summary", text = d.name,
                    right = S.LevelText(d), sub = S.CountText(#d.ids) }
            end
            children[#children + 1] = { kind = "tabs", key = "tabs", items = W.TABS, selected = view.tab,
                onSelect = function(i)
                    view.tab = i
                    render()
                end }
            if not d then
                children[#children + 1] = empty(#R.List(st) == 0 and S.WHY.noQuests or R.WHY_NO_MATCH)
            else
                if view.tab == 2 then bossesPane(d, children)
                elseif view.tab == 3 then mapPane(d, children)
                else questsPane(d, children) end
                if view.tab ~= 2 then children[#children + 1] = footer(d) end
            end
        end
        -- It lists dungeons, so it can be resized, also on the first draw before
        -- the list is read (its saved size is given back then too).
        return ns.Kit.Window({ id = W.ID, title = id.title .. ": " .. W.HEADER, resizable = true,
            children = children })
    end

    render = function()
        if not handle then return end
        local t, why = tree()
        if not t then
            k.problems:add(W.NAME, "tree", tostring(why))
            return
        end
        handle.update(t)
    end

    function api.Open()
        local c = client()
        if type(c) ~= "table" or type(c.kitWindow) ~= "function" then return false end
        index()
        local t, why = tree()
        if not t then
            k.problems:add(W.NAME, "tree", tostring(why))
            return false
        end
        if not handle then
            -- A name of its own: the game's Escape list closes a named
            -- window (the kit wires it); its place is kept when moved.
            local point, width, height = ns.Kit.Place(k.store:get("account", W.PATH), t)
            handle = c.kitWindow(W.ID, t, {
                name = id.framePrefix .. "DungeonWindow",
                point = point, width = width, height = height,
                onMoved = function(at, w, h)
                    if type(at) ~= "table" then return end
                    local ok, why = k.store:set("account", W.PATH,
                        { point = { at[1], at[2], at[3], at[4] }, width = w, height = h })
                    if not ok then k.problems:add(W.NAME, "place", tostring(why)) end
                end,
                onClose = function() end,
                failed = function(err) k.problems:add(W.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(W.NAME, "window", "the client could not draw the window")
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

    -- B-49: the word with a name. Plans by planRun, the button's own code,
    -- and says what was planned, stop by stop. Changes nothing else: the
    -- window is not opened.
    -- The quests read, else why not, said (B-49; shared with B-53's word).
    local function readyOrSay(say)
        index()
        if type(st) == "table" and st.state == "ready" then return true end
        local why = R.WHY_BUILDING
        if type(st) ~= "table" or st.state == "noquestie" then
            why = ns.DungeonStates.WHY.noQuestie
        elseif st.state == "failed" then
            why = st.why or R.WHY_LIST
        end
        say(why[1])
        if why[2] then say(why[2], true) end
        return false
    end

    -- The dungeon a name means, else nil with the close matches said.
    local function findOrSay(text, say)
        local d, wing, close = R.Find(st, text)
        if d then return d, wing end
        say(W.NO_SUCH:format(tostring(text)))
        if type(close) == "table" and #close > 0 then
            local names = {}
            for i = 1, math.min(#close, W.CLOSE_MAX) do names[i] = close[i] end
            say(W.CLOSE:format(table.concat(names, ", ")), true)
        else
            say(W.SEE_ALL:format(tostring(id.slash)), true)
        end
        return nil
    end

    function api.PlanNamed(text)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return false end
        local function say(line, more)
            if more then c.print("  " .. line) else c.print(id.title .. ": " .. line) end
        end
        if not readyOrSay(say) then return false end
        local d, wing = findOrSay(text, say)
        if not d then return false end
        local was = view.said
        local planned = planRun(d, wing)
        local said = view.said
        -- The window's footer keeps what it said: this was asked in chat.
        view.said = was
        say((R.WingTitle(st, d.key, wing) or tostring(d.name)) .. ": " .. tostring(said))
        if not planned then return false end
        local trip = k.use and k.use(ns.Nav.TripRoute.NAME)
        local route
        if type(trip) == "table" and type(trip.View) == "function" then route = trip.View() end
        for i, s in ipairs(type(route) == "table" and type(route.stops) == "table" and route.stops or {}) do
            local line = W.STOP:format(i, tostring(s.label))
            if s.detail then line = line .. " - " .. tostring(s.detail) end
            say(line, true)
        end
        for _, l in ipairs(type(route) == "table" and type(route.left) == "table" and route.left or {}) do
            local line = tostring(l.label)
            if l.why then line = line .. " - " .. tostring(l.why) end
            say(W.LEFT_OFF:format(line), true)
        end
        -- B-54: how your last run of it paid, when both rates are measured.
        local visit = k.use and k.use("dungeonVisit")
        if type(visit) == "table" and type(visit.RateLine) == "function" then
            local ok, rate = pcall(visit.RateLine, R.WingTitle(st, d.key, wing) or tostring(d.name))
            if ok and type(rate) == "string" then say(rate, true) end
        end
        return true
    end

    -- B-53: "dungeons long <name>": longer lead-ins on or off for it, and
    -- how many to pick up before you go now (the pane's pickup group).
    function api.LongNamed(text)
        local c = client()
        if type(c) ~= "table" or type(c.print) ~= "function" then return false end
        local function say(line, more)
            if more then c.print("  " .. line) else c.print(id.title .. ": " .. line) end
        end
        if not readyOrSay(say) then return false end
        local d, wing = findOrSay(text, say)
        if not d then return false end
        local runs = k.use and k.use("dungeonRun")
        if type(runs) ~= "table" or type(runs.SetLong) ~= "function" or type(runs.LongOn) ~= "function" then
            say(W.LONG_NOT_SAVED)
            return false
        end
        local on = not runs.LongOn(d.key)
        local okSet, saved = pcall(runs.SetLong, d.key, on)
        if not okSet or saved ~= true then
            say(W.LONG_NOT_SAVED)
            return false
        end
        local n = 0
        local pane = R.Pane(st, client(), d.key, wing)
        local groups = {}
        if type(pane) == "table" and type(pane.groups) == "table" then groups = pane.groups end
        for _, g in ipairs(groups) do
            if type(g) == "table" and g.id == "pickup" and type(g.rows) == "table" then n = #g.rows end
        end
        local name = R.WingTitle(st, d.key, wing) or tostring(d.name)
        if on then say(name .. ": " .. W.LONG_ON:format(n)) else say(name .. ": " .. W.LONG_OFF:format(n)) end
        if type(render) == "function" then pcall(render) end
        return true
    end

    -- FLOW-PARITY B-53: what the arrow menu's Dungeons level lists
    -- (UI/ArrowMenu.lua M.DungeonsRow). nil with no Questie or a failed
    -- read (the row then opens this window); { reading = true } while the
    -- read runs; else the runs with a quest for you, picked and ordered by
    -- Nav/DungeonMenu.lua DM.Pick. A run's last-run rate is not read here:
    -- asking for it starts the XP measure (Nav/DungeonVisit.lua RateLine),
    -- and looking at a menu should start nothing.
    local menuKept
    local function clockNow()
        local c = client()
        if type(c) ~= "table" or type(c.now) ~= "function" then return nil end
        local ok, v = pcall(c.now)
        if ok and type(v) == "number" then return v end
        return nil
    end
    function api.MenuState()
        index()
        if type(st) ~= "table" or st.state == "noquestie" or st.state == "failed" then return nil end
        if st.state ~= "ready" then return { reading = true } end
        local now = clockNow()
        if menuKept and now ~= nil and now >= menuKept.at and now - menuKept.at < W.MENU_KEEP then
            return menuKept.state
        end
        local DM = ns.DungeonMenu
        if type(DM) ~= "table" then return nil end
        local runs = k.use and k.use("dungeonRun")
        local saved
        if type(runs) == "table" and type(runs.State) == "function" then
            local ok, v = pcall(runs.State)
            if ok and type(v) == "table" then saved = v end
        end
        local prepared
        if saved then prepared = saved.key end
        local all = {}
        for _, d in ipairs(R.List(st)) do
            local ok, pane = pcall(R.Pane, st, client(), d.key)
            if ok and type(pane) == "table" and pane.why == nil then
                local isPrepared = prepared ~= nil and prepared == d.key
                local okE, e = pcall(R.Entrance, st, client(), d.key)
                local long = false
                if type(runs) == "table" and type(runs.LongOn) == "function" then
                    local okL, on = pcall(runs.LongOn, d.key)
                    long = okL and on == true
                end
                all[#all + 1] = { key = d.key, name = d.name, counts = DM.Counts(pane),
                    prepared = isPrepared, only = isPrepared and saved.only == true,
                    entrance = okE and e ~= nil, long = long }
            end
        end
        local state = { list = DM.Pick(all, prepared), prepared = prepared }
        if now ~= nil then menuKept = { at = now, state = state } end
        return state
    end

    -- A row of a run's level was clicked. action: "prepare" plans the run
    -- as the word does (PlanNamed, which says the stops); "cancel" drops
    -- the prepared run; "only" turns this run's route on or off, planning
    -- it first when it is not the prepared one; "entrance" sets the
    -- waypoint the window's button sets; "long" is the word "dungeons long
    -- <name>". Returns a line for the arrow to say, or nil when the lines
    -- are already said. Nothing is bought, flown, cast or used.
    function api.MenuAct(key, action)
        menuKept = nil
        if type(st) ~= "table" or st.state ~= "ready" then return W.MENU_NOT_READY end
        local d
        for _, each in ipairs(R.List(st)) do
            if each.key == key then d = each end
        end
        if not d then return W.MENU_NOT_READY end
        local name = tostring(d.name)
        local runs = k.use and k.use("dungeonRun")
        local saved
        if type(runs) == "table" and type(runs.State) == "function" then saved = runs.State() end
        local isPrepared = type(saved) == "table" and saved.key == d.key
        local line
        if action == "prepare" or (action == "only" and not isPrepared) then
            api.PlanNamed(name)
        elseif action == "long" then
            api.LongNamed(name)
        elseif action == "entrance" then
            local was = view.said
            showOnMap(d)
            if type(view.said) == "string" and view.said ~= "" then
                line = name .. ": " .. view.said
            else
                line = name .. ": " .. W.MENU_NO_ENTRANCE
            end
            view.said = was
        elseif type(runs) ~= "table" or type(runs.Act) ~= "function" then
            line = W.MENU_NOT_READY
        elseif action == "cancel" and isPrepared then
            runs.Act("cancel")
            line = name .. ": " .. W.MENU_CANCELLED
        elseif action == "cancel" then
            line = name .. ": " .. W.MENU_NOT_PREPARED
        elseif action == "only" then
            if saved.only == true then
                runs.Act("leave")
                line = name .. ": " .. W.MENU_LEFT
            else
                runs.Act("back")
                line = name .. ": " .. W.MENU_BACK
            end
        end
        menuKept = nil
        if type(render) == "function" then pcall(render) end
        return line
    end

    if diag and type(diag.commands) == "table" then
        diag.commands[W.WORD] = function(rest)
            local text = tostring(rest or ""):match("^%s*(.-)%s*$")
            local long = text:match("^[Ll][Oo][Nn][Gg]%s+(.+)$")
            if long then
                api.LongNamed(long)
                return
            end
            if text ~= "" then
                api.PlanNamed(text)
                return
            end
            api.Open()
        end
        if type(diag.help) == "table" then diag.help[W.WORD] = W.HELP end
    end

    k:Module({
        name = W.NAME,
        needs = { "client", "store", "sched" },
        provides = { Open = api.Open, Close = api.Close, Shown = api.Shown, PlanNamed = api.PlanNamed,
                     LongNamed = api.LongNamed, MenuState = api.MenuState, MenuAct = api.MenuAct },
        start = function(c)
            ctx = c
            -- B-50: "Back on the dungeon route" and "Get ready" plan the
            -- prepared run again through this window's planner.
            local runs = k.use and k.use("dungeonRun")
            if type(runs) == "table" and type(runs.SetPlanner) == "function" then
                runs.SetPlanner(function(key, wing, prep)
                    if not (st and st.state == "ready" and type(st.byKey) == "table") then return nil end
                    local d = st.byKey[key]
                    if not d or not planRun(d, wing, prep) then return nil end
                    local tr = k.use and k.use("tripRoute")
                    local cur
                    if tr and type(tr.Current) == "function" then cur = tr.Current() end
                    if type(cur) == "table" and type(cur.stops) == "table" then return #cur.stops end
                    return nil
                end)
            end
            if type(runs) == "table" and type(runs.SetCounter) == "function" then
                runs.SetCounter(function(key)
                    if not (st and st.state == "ready") then return nil end
                    local pane = R.Pane(st, client(), key)
                    if type(pane) ~= "table" or pane.why then return nil end
                    local n = { log = 0, pickup = 0, inside = 0 }
                    for _, g in ipairs(pane.groups or {}) do
                        if n[g.id] then n[g.id] = #g.rows end
                    end
                    return { on = n.log, missing = n.pickup, inside = n.inside }
                end)
            end
        end,
        stop = function()
            if cancelStep then cancelStep() end
            cancelStep = nil
            if type(cancelRead) == "function" then cancelRead() end
            cancelRead = nil
            if handle then handle.close() end
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.dungeonWindow = W.Declare(ns, ns.diag)
