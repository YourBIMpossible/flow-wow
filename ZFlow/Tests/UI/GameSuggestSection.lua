local _, ns = ...

-- The "Suggested game settings" section in the settings window
-- (F-14's drawing; the design Muse drafted 2026-11-25 and the
-- lead cleared to build 2026-11-29): on the General and
-- Appearance topic, after its own groups — one row per entry of
-- Settings/GameSuggest's LIST with the why on the row, the
-- suggested value and the value now, "Already matches" in words
-- where it matches; one "Use these suggestions" button, the only
-- thing that applies; one result line per setting after a press.
-- Red before the code: no such section exists.

local S = ns.GameSuggestSection
local GS = ns.Settings.GameSuggest
local O = ns.SettingsOptions
local P = ns.SettingsPage
local tests = {}

local function client()
    return ns.make.fakeClient()
end

-- F-12: the rows are ticks now (kind "toggle"), each still showing the
-- suggestion, the value now and "Already matches".
local function infoRows(rows)
    local out = {}
    for _, r in ipairs(rows) do
        if r.kind == "toggle" then out[#out + 1] = r end
    end
    return out
end

local function noteTexts(rows)
    local out = {}
    for _, r in ipairs(rows) do
        if r.kind == "note" and r.text then out[#out + 1] = r.text end
    end
    return table.concat(out, " | ")
end

tests["game settings section: one row per suggestion, all of it on the row"] = function(t)
    local c = client()
    c.putGameSetting("autoLootDefault", "1")       -- already matches
    c.putGameSetting("instantQuestText", "0")      -- differs
    local rows = S.Rows(c)
    t.eq(rows[1].kind, "section", "the section heading stands first")
    t.eq(rows[1].text, "Suggested game settings", "the heading's words")
    t.eq(rows[2].text, "Game settings that help while levelling.", "the sub-line in plain words")
    local infos = infoRows(rows)
    t.eq(#infos, #GS.LIST, "one row per entry of the list")
    t.eq(infos[1].label:sub(1, #"autoLootDefault"), "autoLootDefault", "the first row is the list's first entry")
    t.eq(infos[1].desc, GS.LIST[1].why, "the why stands on the row, not behind a hover")
    t.ok(infos[1].shown:find("Suggests: 1", 1, true) ~= nil, "the suggested value shows: " .. tostring(infos[1].shown))
    t.ok(infos[1].shown:find("Yours now: 1", 1, true) ~= nil, "the value now shows")
    t.ok(infos[1].shown:find("Already matches", 1, true) ~= nil, "a match is said in words, never colour alone")
    t.ok(infos[3].shown:find("Yours now: 0", 1, true) ~= nil, "a differing value shows as it is")
    t.ok(infos[3].shown:find("Already matches", 1, true) == nil, "a differing value claims no match")
    t.ok(infos[2].shown:find("Yours now: not known", 1, true) ~= nil, "an unread value says not known")
    t.ok(infos[2].shown:find("Already matches", 1, true) == nil, "an unknown value claims no match either way")
end

tests["game settings section: the button, greyed in a fight"] = function(t)
    local c = client()
    local rows = S.Rows(c)
    local last = rows[#rows]
    t.eq(last.kind, "actions", "the button stands under the rows")
    t.eq(last.actions[1].key, "gameSuggest.apply", "the button's action")
    t.eq(last.actions[1].label, "Use these suggestions", "the button's words")
    t.eq(last.actions[1].enabled, true, "out of a fight it can be pressed")
    c.setCombat(true)
    rows = S.Rows(c)
    t.eq(rows[#rows].actions[1].enabled, false, "in a fight it is greyed")
    c.setCombat(false)
end

tests["game settings section: pressing applies once and the result lines stand"] = function(t)
    S.Clear()
    local c = client()
    c.setCombat(false)
    local said = S.Apply(c)
    t.eq(said, nil, "a press that runs says nothing extra; the result lines carry it")
    t.eq(#c.gameSettingWrites, #GS.LIST, "one write per setting, from the press and nothing else")
    t.eq(c.gameSettingWrites[1][1], "autoLootDefault", "in the list's order")
    local notes = noteTexts(S.Rows(c))
    t.ok(notes:find("autoLootDefault — Done", 1, true) ~= nil, "an applied line stands: " .. notes)
    t.ok(notes:find("cameraDistanceMaxZoomFactor — Done", 1, true) ~= nil, "every setting gets its line")
    local infos = infoRows(S.Rows(c))
    t.ok(infos[1].shown:find("Already matches", 1, true) ~= nil, "the rows refresh: what was set now matches")
    S.Clear()
    notes = noteTexts(S.Rows(c))
    t.ok(notes:find("— Done", 1, true) == nil, "cleared results leave no lines")
end

tests["game settings section: what cannot be set says so; a fight refuses and writes nothing"] = function(t)
    S.Clear()
    local bare = { gameSetting = function(name) return nil end, inCombat = function() return false end }
    S.Apply(bare)
    local notes = noteTexts(S.Rows(bare))
    t.ok(notes:find("autoLootDefault — Can't be set from here", 1, true) ~= nil,
        "a setting the game gives no way to change says so: " .. notes)
    S.Clear()
    local c = client()
    c.setCombat(true)
    local said = S.Apply(c)
    t.eq(said, "Settings can't change in combat.", "a press in a fight says why, in Flow's words")
    t.eq(#c.gameSettingWrites, 0, "and writes nothing")
    notes = noteTexts(S.Rows(c))
    t.ok(notes:find("Settings can't change in combat.", 1, true) ~= nil, "the refusal stands under the button")
    c.setCombat(false)
    S.Clear()
end

tests["game settings section: it stands on the general topic of the settings window, and only there"] = function(t)
    local c = client()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Setting({ key = "gear.tip", scope = "account", type = "bool", default = true,
        label = "Gear verdict", group = "gear" })
    k:Setting({ key = "look.plain", scope = "account", type = "bool", default = true,
        label = "Plain look", group = "general.windows" })
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    local rows = O.Rows(k)
    local found = false
    for _, r in ipairs(rows) do
        if r.kind == "section" and r.text == "Suggested game settings" then found = true end
    end
    t.ok(found, "the section stands on the first (general) topic")
    P.Goto(k, "gear")
    rows = O.Rows(k)
    found = false
    for _, r in ipairs(rows) do
        if r.kind == "section" and r.text == "Suggested game settings" then found = true end
    end
    t.ok(not found, "and not on the gear topic")
end

-- Lazy's review note on F-14: the lines must leave however the window is
-- closed, not only by its own Close button. The kit tells onClose for the
-- frame's X and for Escape.
tests["game settings section: the result lines leave when the player closes the window by X or Escape"] = function(t)
    S.Clear()
    local c = client()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    k:Setting({ key = "look.plain", scope = "account", type = "bool", default = true,
        label = "Plain look", group = "general.windows" })
    local api = O.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    t.eq(api.open(), true)
    c.setCombat(false)
    S.Apply(c)
    t.ok(noteTexts(S.Rows(c)):find("— Done", 1, true) ~= nil, "the lines stand while the window does")
    t.eq(c.kitClose(ns.SettingsWindow.ID), true, "the player closes the window")
    local notes = noteTexts(S.Rows(c))
    t.ok(notes:find("— Done", 1, true) == nil, "and the lines are gone: " .. notes)
    S.Clear()
end

-- F-12 (lead section 1080; Flow Modules/Setup.lua b657e6e5:1-4, :340-344):
-- a tick on each row, every one ticked as the window opens; five picks; the
-- one button writes only the ticked rows. The choice lives as long as the
-- window. Fails before: rows were information only.
local function ticks(rows)
    local out = {}
    for _, r in ipairs(rows) do
        if r.kind == "toggle" then out[r.key] = r.value end
    end
    return out
end

tests["game settings section F-12: every row ticked as made; a tick and Apply write only those"] = function(t)
    if type(S.Tick) ~= "function" then return t.ok(false, "no S.Tick") end
    S.Clear()
    local c = client()
    c.setCombat(false)
    local tk = ticks(S.Rows(c))
    t.eq(tk[S.TICK .. "autoLootDefault"], true, "ticked as made")
    for _, e in ipairs(GS.LIST) do S.Tick(e.name, false) end
    S.Tick("statusText", true)
    t.eq(ticks(S.Rows(c))[S.TICK .. "autoLootDefault"], false)
    S.Apply(c)
    t.eq(#c.gameSettingWrites, 1, "one row ticked, one write")
    t.eq(c.gameSettingWrites[1][1], "statusText")
    S.Clear()
    t.eq(ticks(S.Rows(c))[S.TICK .. "autoLootDefault"], true, "the window closed: back to every row")
end

tests["game settings section F-12: the five picks, in our own words; the default is not known yet"] = function(t)
    if type(S.Pick) ~= "function" then return t.ok(false, "no S.Pick") end
    S.Clear()
    local c = client()
    c.putGameSetting("autoLootDefault", "1")
    local rows = S.Rows(c)
    local picks
    for _, r in ipairs(rows) do
        if r.kind == "actions" and r.label == S.PICKS_LABEL then picks = r.actions end
    end
    t.ok(picks ~= nil, "a row of picks")
    if not picks then return end
    local labels = {}
    for i, a in ipairs(picks) do labels[i] = a.label end
    t.eq(labels, { S.PICK_WORDS.all, S.PICK_WORDS.none, S.PICK_WORDS.suggest, S.PICK_WORDS.default, S.PICK_WORDS.reset })
    -- Lazy's CH2: named for what it does (it ticks where the game's own
    -- value is the suggestion; it does not restore the game's values).
    t.eq(S.PICK_WORDS.default, "Only where the game agrees")
    -- Lazy's N1: "As set now" ticks none, so a press writes nothing.
    S.Pick(c, "reset")
    for _, e in ipairs(GS.LIST) do
        t.eq(ticks(S.Rows(c))[S.TICK .. e.name], false, "as set now: " .. e.name .. " unticked")
    end
    for _, l in ipairs(labels) do
        t.ok(not l:find("Flow", 1, true), "no pick names Flow: " .. l)
    end
    S.Pick(c, "none")
    t.eq(ticks(S.Rows(c))[S.TICK .. "autoLootDefault"], false)
    S.Pick(c, "suggest")
    t.eq(ticks(S.Rows(c))[S.TICK .. "autoLootDefault"], false, "already matches: not ticked")
    t.eq(ticks(S.Rows(c))[S.TICK .. "statusText"], true, "not known now: ticked")
    local said = S.Pick(c, "default")
    t.ok(type(said) == "string" and said:find(S.NO_DEFAULT_HEAD, 1, true) ~= nil, "says the default is not known: " .. tostring(said))
    S.Clear()
end

tests["game settings section F-12: click: a tick and a pick in the settings window"] = function(t)
    S.Clear()
    local c = client()
    c.setSaved(ns.id.accountDB, {}); c.setSaved(ns.id.charDB, {})
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    -- Lazy's CH1 (lead section 1084): the general page draws its sections
    -- (the game settings among them) only when it holds a setting of its
    -- own; with none it is the one "nothing here" note and nothing to click.
    -- One setting on it, as the window-close test above has.
    k:Setting({ key = "look.plain", scope = "account", type = "bool", default = true,
        label = "Plain look", group = "general.windows" })
    local api = O.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    c.setCombat(false)
    t.eq(api.open({ topic = O.ACTIONS_TOPIC }), true)
    local ok1, hit = pcall(c.kitClick, ns.SettingsWindow.ID, S.TICK .. "autoLootDefault")
    t.eq({ ok1, hit }, { true, true }, "the tick is drawn and clicks")
    t.eq(ticks(S.Rows(c))[S.TICK .. "autoLootDefault"], false, "untick by a click")
    local ok2, done = pcall(c.kitClick, ns.SettingsWindow.ID, S.PICK .. "none")
    t.eq({ ok2, done }, { true, true }, "a pick clicks")
    t.eq(ticks(S.Rows(c))[S.TICK .. "statusText"], false, "none ticked")
    c.kitClick(ns.SettingsWindow.ID, "gameSuggest.apply")
    t.eq(#c.gameSettingWrites, 0, "nothing ticked: the press writes nothing")
    S.Clear()
end

-- F-12 on the lead's read (a7c45b1a, c.gameSettingDefault): "Only where the game
-- agrees" ticks the rows whose game default is the suggestion, unticks the
-- rest it knows, and names only the ones it does not.
tests["game settings section F-12: Only where the game agrees, with the game's own values"] = function(t)
    if type(S.Pick) ~= "function" then return t.ok(false, "no S.Pick") end
    S.Clear()
    local c = client()
    for _, e in ipairs(GS.LIST) do c.setGameSettingDefault(e.name, "0") end
    c.setGameSettingDefault("autoLootDefault", "1")          -- the game comes with the suggestion
    c.setGameSettingDefault("statusText", nil)                -- not said
    local said = S.Pick(c, "default")
    local tk = ticks(S.Rows(c))
    t.eq(tk[S.TICK .. "autoLootDefault"], true, "default is the suggestion: ticked")
    t.eq(tk[S.TICK .. "instantQuestText"], false, "default is not: unticked")
    t.eq(tk[S.TICK .. "statusText"], true, "not known: as it was")
    t.eq(said, S.NO_DEFAULT:format("statusText"), "only the unknown one is named")
    S.Clear()
end

return tests
