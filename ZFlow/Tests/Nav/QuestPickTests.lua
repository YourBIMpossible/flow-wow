local _, ns = ...

-- Tests for owner fault F8 (a) (lead sections 1162, 1163; Zen-3's findings
-- §3 (a)): "Point me at a quest...", a list of the player's own quests for
-- the arrow menu. A quest whose step is on the planned route is moved to
-- the front of it (tripRoute.First); any other is saved per character
-- (char nav.questPick) and the quest arrow takes that quest first. Every
-- quest here is made up.

local tests = {}

local function QP() return ns.Nav.QuestPick end

-- The quest of an arrow step, or nil.
local function questOf(step)
    if type(step) ~= "table" then return nil end
    return step.quest
end

local LOG = {
    { id = 101, title = "Test Wolves", objectives = { { text = "Wolf slain: 0/8", done = false } } },
    { id = 102, title = "Test Letter", objectives = { { text = "Read it", done = false } } },
    { id = 103, title = "Test Failed", failed = true, objectives = {} },
}

-- A kernel on the fake client, with a stand-in trip route whose View and
-- First the tests set.
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setQuestLog(opts.log or LOG)
    local k = ns.Kernel({}, c)
    local diag = ns.Diag.Start(k)
    local trip = { view = opts.view, firsts = {} }
    k:Module({ name = "tripRoute", provides = {
        View = function() return trip.view end,
        First = function(n)
            trip.firsts[#trip.firsts + 1] = n
            return opts.firstAnswer ~= false
        end,
    } })
    local api = QP().Declare(k, diag)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    return { c = c, k = k, diag = diag, api = api, trip = trip }
end

-- ------------------------------------------------------------ pure
tests["quest pick: the items, lowest level first, then the title, with their zone"] = function(t)
    local rows = {
        { id = 1, title = "Test B", level = 12, zone = "Test Vale" },
        { id = 2, title = "Test A", level = 12, zone = "Test Hills" },
        { id = 3, title = "Test C", level = 5 },
        { id = 4, title = "Test D" },
    }
    local items = QP().Items(rows, nil)
    t.eq(items[1], { key = "pick.3", text = "Test C", checked = false })
    t.eq(items[2], { key = "pick.2", text = "Test A (Test Hills)", checked = false })
    t.eq(items[3].key, "pick.1")
    t.eq(items[4].key, "pick.4", "no level known: last")
    t.eq(#items, 4, "nothing chosen: no way back")
end

tests["quest pick: the chosen one is ticked, and a way back is offered"] = function(t)
    local items = QP().Items({ { id = 1, title = "Test A" }, { id = 2, title = "Test B" } }, 2)
    t.eq(items[1].checked, false)
    t.eq(items[2].checked, true)
    t.eq(items[3], { key = "pick.off", text = QP().OFF })
end

tests["quest pick: at most fifteen quests"] = function(t)
    local rows = {}
    for i = 1, 20 do rows[i] = { id = i, title = string.format("Test %02d", i), level = i } end
    local items = QP().Items(rows, nil)
    t.eq(QP().MAX, 15)
    t.eq(#items, 15)
    t.eq(items[15].key, "pick.15")
    t.eq(QP().Items(nil, nil), {})
end

tests["quest pick: KeyId reads a menu key"] = function(t)
    t.eq(QP().KeyId("pick.101"), 101)
    t.eq(QP().KeyId("pick.off"), "off")
    t.eq(QP().KeyId("zone.5"), nil)
    t.eq(QP().KeyId(nil), nil)
end

-- ------------------------------------------------------------ module
tests["quest pick module: the log's quests, failed ones left out"] = function(t)
    local w = start()
    local items = w.api.Items()
    local keys = {}
    for _, it in ipairs(items) do keys[it.key] = it.text end
    t.eq(keys["pick.101"], "Test Wolves")
    t.eq(keys["pick.102"], "Test Letter")
    t.eq(keys["pick.103"], nil, "a failed quest is not a step")
end

tests["quest pick module: a quest on the planned route goes to its front"] = function(t)
    local view = { stops = { { quest = 101, label = "Kill wolves" }, { quest = 102, label = "Read it" } } }
    local w = start({ view = view })
    t.eq(w.api.Point(102), "route")
    t.eq(w.trip.firsts, { 2 }, "the second step of the route")
    t.eq(w.api.Chosen(), nil, "the route leads: nothing saved")
end

tests["quest pick module: a quest off the route is saved per character"] = function(t)
    local w = start({ view = { stops = { { quest = 101 } } } })
    t.eq(w.api.Point(102), "picked")
    t.eq(w.trip.firsts, {}, "not on the route: the route is left as it is")
    t.eq(w.api.Chosen(), 102)
    t.eq(w.k.store:get("char", QP().PATH), 102)
    t.eq(w.api.Point(nil), "off")
    t.eq(w.api.Chosen(), nil)
end

tests["quest pick module: the route refusing the move saves the pick instead"] = function(t)
    local w = start({ view = { stops = { { quest = 102 } } }, firstAnswer = false })
    t.eq(w.api.Point(102), "picked")
    t.eq(w.api.Chosen(), 102)
end

tests["quest pick module: a quest not in the log is not picked"] = function(t)
    local w = start()
    t.eq(w.api.Point(999), nil)
    t.eq(w.api.Chosen(), nil)
    t.eq(w.api.Point(103), nil, "failed")
end

tests["quest pick module: the menu key goes the same way"] = function(t)
    local w = start()
    t.eq(w.api.Choose("pick.102"), "picked")
    t.eq(w.api.Chosen(), 102)
    t.eq(w.api.Choose("pick.off"), "off")
    t.eq(w.api.Chosen(), nil)
    t.eq(w.api.Choose("zone.1"), nil, "not ours")
end

-- ------------------------------------------------------------ the arrow
tests["quest pick: the quest arrow takes the picked quest first, and forgets it once it leaves the log"] = function(t)
    local w = start()
    local watch = ns.Nav.QuestWatch(w.c, { pick = function() return w.api end })
    local before = watch.step()
    t.eq(questOf(before), 101, "the log's first, with nothing picked")
    w.api.Point(102)
    local after = watch.step()
    t.eq(questOf(after), 102, "the picked quest")
    w.c.setQuestLog({ LOG[1] })
    watch.refresh()
    local gone = watch.step()
    t.eq(questOf(gone), 101)
    t.eq(w.api.Chosen(), nil, "handed in or abandoned: forgotten")
end

-- ------------------------------------------------------------ words
tests["quest pick words: quest point <name>, any case, and off"] = function(t)
    local w = start()
    w.diag.commands[QP().WORD]("POINT test letter")
    t.eq(w.api.Chosen(), 102)
    t.eq(w.c.printed[#w.c.printed], ns.id.title .. ": " .. QP().SAID_PICKED:format("Test Letter"))
    w.diag.commands[QP().WORD]("point off")
    t.eq(w.api.Chosen(), nil)
    t.eq(w.c.printed[#w.c.printed], ns.id.title .. ": " .. QP().SAID_OFF)
    w.diag.commands[QP().WORD]("point 102")
    t.eq(w.api.Chosen(), 102, "by the quest's number")
    w.diag.commands[QP().WORD]("point Nothing Like It")
    t.eq(w.c.printed[#w.c.printed], ns.id.title .. ": " .. QP().SAID_UNKNOWN:format("nothing like it"))
    t.ok(type(w.diag.help[QP().WORD]) == "string", "with its help")
end

return tests
