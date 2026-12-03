-- The in-dungeon tracker (lead section 303 item 8 (d)). Inside a dungeon, a
-- small kit window lists the bosses killed this visit (Nav/BossKills.lua)
-- and this dungeon's quests in your log (Nav/DungeonRead.lua). It shows
-- nothing outside an instance, with its setting off, or when the client
-- took neither kill event (BossKills api.Reported): a tracker that can
-- never show a kill is not shown at all. Under the lists, one line says
-- how long your last run of this dungeon took (B-56, Nav/DungeonVisit.lua).
-- It never opens on its own (owner 2026-12-01, the Advisor ruling; the
-- owner again 2026-12-02, over this window popping up mid-fight and right
-- after a boss died): the lists are kept current as kills happen, and the
-- window opens only when asked, through api.Open below -- the surface
-- the arrow menu's Flow windows row calls for every other window. That
-- level stands at its row cap, so the row itself is a named need (the
-- READY of the build that made this change).
--
-- Built from the kit's parts only (UI/Kit.lua, drawn by client.kitWindow):
-- this file names no template, colour, font, size or picture (the quest
-- picture is Kit.look.icon.questInLog, a killed boss's fallback picture
-- Kit.look.icon.boss), and works out nothing itself.
--
-- LOOK ONLY. It reads and draws; it targets, casts and clicks nothing.
--
--   T.Declare(k) -> api     api.Refresh(), api.Open(), api.Close(), api.Shown()
-- Setting (account, on by default): T.SETTING. Its place is kept at T.PATH.
-- Which dungeon: the instance name the client gives (client.instanceName)
-- matched to Questie's name for it; a name Questie spells otherwise gives
-- the kills only, and says the dungeon is not known.
-- Not tested in game.
local _, ns = ...

local T = {}
ns.DungeonTracker = T

T.NAME = "dungeonTracker"
T.ID = "dungeonTracker"
T.SETTING = "dungeon.tracker"
T.PATH = "layout.dungeonTracker"
-- The boss loot book (UI/BossLoot.lua's B.PATH, account): which creatures
-- were seen as an encounter's boss -- how a kill finds its face.
T.BOOK = "learned.bossLoot"
T.TITLE = "In this dungeon"
T.KILLS = "Bosses killed"
T.QUESTS = "Your quests here"
T.NO_KILL = "No boss killed yet this visit."
T.NO_QUEST = "No quest of this dungeon in your log."
T.NOT_KNOWN = "Not known which dungeon this is."
T.A_BOSS = "A boss"
-- Under the empty lines, what to do (owner 2026-11-23: the dungeon
-- quests "still need some work"). %s is the add-on's own slash word.
-- A quest row carries no such line: "In your log: finish it before you
-- leave" restated what the window already shows and is cut (owner
-- 2026-12-02); a quest row's only sub is its chain place.
T.NO_KILL_NEXT = "Kill a boss and it is listed here."
T.NO_QUEST_NEXT = "Type %s dungeons to see which quests to pick up before your next run."
T.NOT_KNOWN_NEXT = "Type %s dungeons and pick this dungeon to see its quests."
-- The instance kinds a dungeon is (client.instance().kind).
T.KINDS = { party = true, raid = true }

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if ok then return v end
    return nil
end

function T.Declare(k)
    local api = {}
    local ctx, handle, st, cancelStep
    local refresh
    local id = k.id or ns.id
    local R = ns.DungeonRead

    k:Setting({ key = T.SETTING, scope = "account", type = "bool", default = true,
        label = "Dungeon tracker", group = "party",
        help = "Inside a dungeon: the bosses you killed this visit and the dungeon's quests in your log. "
            .. "It never opens on its own. "
            .. "Shows nothing when the game does not report boss kills.",
        synonyms = { "tracker", "dungeon", "boss", "kills", "instance" } })

    local function client() return ctx and ctx.client or k.client end

    local function hide()
        if handle then handle.show(false) end
    end

    -- The reader's index, in slices out of the way of the frame.
    local function index()
        if st and st.state ~= "failed" and st.state ~= "noquestie" then return end
        st = R.Start(client())
        if st.state == "building" and ctx and ctx.sched then
            cancelStep = ctx.sched:every(T.NAME, 0.05, function()
                R.Step(st, client(), R.SLICE)
                if st.state ~= "building" then
                    if cancelStep then cancelStep() end
                    cancelStep = nil
                    refresh()
                end
            end)
        end
    end

    -- B-56 (lead section 490 item 4): one text line, the time of your last
    -- run of this dungeon (Nav/DungeonVisit.lua), under the lists.
    local function window(children)
        local visit
        if type(k.use) == "function" then visit = k.use("dungeonVisit") end
        if type(visit) == "table" and type(visit.LastLine) == "function" then
            local ok, line = pcall(visit.LastLine)
            if ok and type(line) == "string" then
                children[#children + 1] = { kind = "line", key = "lastRun", text = line }
            end
        end
        return ns.Kit.Window({ id = T.ID, title = id.title .. ": " .. T.TITLE, children = children })
    end

    -- A killed boss's face: the first creature the loot book saw as this
    -- encounter's boss, and the picture client.creatureIcon gives for it;
    -- else the kit's own boss picture, so a kill never stands as bare
    -- words. The card stands off (enabled = false): the kit's card draw
    -- greys its face and dims its name -- killed reads on the picture.
    local function faceOf(e)
        local npc
        if ctx and ctx.store and type(e.id) == "number" then
            local book = ctx.store:get("account", T.BOOK)
            if type(book) == "table" then
                local entry = book["e:" .. e.id]
                if type(entry) == "table" and type(entry.npcs) == "table" then
                    local ids = {}
                    for id in pairs(entry.npcs) do
                        if type(id) == "number" then ids[#ids + 1] = id end
                    end
                    table.sort(ids)
                    npc = ids[1]
                end
            end
        end
        if npc ~= nil then
            local icon = ask(client(), "creatureIcon", npc)
            if type(icon) == "string" or type(icon) == "number" then return icon end
        end
        local icons = ns.Kit.look and ns.Kit.look.icon
        if type(icons) == "table" then return icons.boss end
        return nil
    end

    local function tree(kills)
        local children = { { kind = "section", key = "kills", text = T.KILLS .. " (" .. #kills .. ")" } }
        if #kills == 0 then
            children[#children + 1] = { kind = "line", key = "noKill", text = T.NO_KILL, sub = T.NO_KILL_NEXT }
        end
        for _, e in ipairs(kills) do
            children[#children + 1] = { kind = "card", text = e.name or T.A_BOSS,
                icon = faceOf(e), enabled = false }
        end
        children[#children + 1] = { kind = "section", key = "quests", text = T.QUESTS }
        local d = st and st.state == "ready" and R.DungeonNamed(st, ask(client(), "instanceName")) or nil
        if not d then
            -- The real reason (Twin review, lead section 286): no Questie,
            -- a list that could not be read, a list still being read; only
            -- with the list read is the dungeon itself not known.
            -- Each reason carries how to get past it (its second line).
            local why = { T.NOT_KNOWN, string.format(T.NOT_KNOWN_NEXT, tostring(id.slash)) }
            if not st or st.state == "noquestie" then
                why = ns.DungeonStates.WHY.noQuestie
            elseif st.state == "failed" then
                why = st.why or R.WHY_LIST
            elseif st.state == "building" then
                why = R.WHY_BUILDING
            end
            children[#children + 1] = { kind = "line", key = "notKnown", text = why[1], sub = why[2] }
        else
            local pane = R.Pane(st, client(), d.key)
            if pane.why then
                -- A pane that waits (your level not known ...) says why.
                children[#children + 1] = { kind = "line", key = "why", text = pane.why[1], sub = pane.why[2] }
                return window(children)
            end
            local mine = {}
            for _, g in ipairs(pane.groups or {}) do
                if g.id == "log" then mine = g.rows end
            end
            if #mine == 0 then
                children[#children + 1] = { kind = "line", key = "noQuest", text = T.NO_QUEST,
                    sub = string.format(T.NO_QUEST_NEXT, tostring(id.slash)) }
            end
            local icon = ns.Kit.look and ns.Kit.look.icon and ns.Kit.look.icon.questInLog or nil
            for _, r in ipairs(mine) do
                children[#children + 1] = { kind = "line", text = r.name, icon = icon,
                    sub = r.chain }
            end
        end
        return window(children)
    end

    -- The boss-kill reader, when it is there.
    local function killsApi()
        if type(k.use) ~= "function" then return nil end
        local kills = k.use(ns.BossKills.NAME)
        if type(kills) ~= "table" then return nil end
        return kills
    end

    -- Whether the tracker has anything to show: its setting on, the
    -- player inside a dungeon, and the client reporting boss kills.
    local function wanted()
        if ctx == nil then return false end
        if ctx.settings:get(T.SETTING) ~= true then return false end
        local inst = ask(client(), "instance")
        if type(inst) ~= "table" then return false end
        if inst.inside ~= true then return false end
        if T.KINDS[inst.kind] ~= true then return false end
        local kills = killsApi()
        if kills == nil then return false end
        if type(kills.Reported) ~= "function" then return false end
        if kills.Reported() ~= true then return false end
        return true
    end

    -- Keeps the lists current; never opens the window. Opening is the
    -- player's ask (api.Open below).
    refresh = function()
        if not ctx then return end
        local c = client()
        if not wanted() then
            hide()
            return
        end
        index()
        local kills = killsApi()
        local list = {}
        if kills ~= nil and type(kills.Kills) == "function" then list = kills.Kills() end
        local t, why = tree(list)
        if not t then
            k.problems:add(T.NAME, "tree", tostring(why))
            return
        end
        if not handle then
            if type(c.kitWindow) ~= "function" then return end
            local point, width, height = ns.Kit.Place(ctx.store:get("account", T.PATH), t)
            handle = c.kitWindow(T.ID, t, {
                name = id.framePrefix .. "DungeonTracker",
                point = point, width = width, height = height,
                onMoved = function(at, w, h)
                    if type(at) ~= "table" then return end
                    local ok, err = ctx.store:set("account", T.PATH,
                        { point = { at[1], at[2], at[3], at[4] }, width = w, height = h })
                    if not ok then k.problems:add(T.NAME, "place", tostring(err)) end
                end,
                failed = function(err) k.problems:add(T.NAME, "draw", tostring(err)) end,
            })
            if not handle then
                k.problems:add(T.NAME, "window", "the client could not draw the tracker")
                return
            end
        else
            handle.update(t)
        end
    end

    function api.Refresh() if refresh then refresh() end end
    function api.Shown() return handle ~= nil and handle.shown() == true end

    -- The ask: bring the lists up to date and show the window. Where
    -- there is nothing to show (outside a dungeon, the setting off, no
    -- kill reporting) the ask answers false and shows nothing.
    function api.Open()
        if not ctx then return false end
        refresh()
        if handle == nil then return false end
        if not wanted() then return false end
        handle.show(true)
        return true
    end

    function api.Close() hide() end

    k:Module({
        name = T.NAME,
        needs = { "client", "store", "settings", "bus", "sched" },
        provides = { Refresh = api.Refresh, Open = api.Open, Close = api.Close, Shown = api.Shown },
        start = function(c)
            ctx = c
            for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE" }) do
                c.client.listen(event, function() refresh() end)
            end
            c.bus:on(T.NAME, ns.BossKills.EVENT, function() refresh() end)
            local row = c.settings:row(T.SETTING)
            c.store:watch(row and row.scope or "account", row and row.path or ("settings." .. T.SETTING),
                function() refresh() end)
            refresh()
        end,
        -- Stopped, nothing brings it back: refresh does nothing without ctx
        -- (Twin low note).
        stop = function()
            if cancelStep then cancelStep() end
            cancelStep = nil
            hide()
            ctx = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.dungeonTracker = T.Declare(ns)
