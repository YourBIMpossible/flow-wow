local _, ns = ...

-- FLOW-PARITY B-36 (b) (lead section 1101; Zen-3's PLAN B-36, from-zen
-- RESULTS ~:13169-13176; Flow Modules/Nav/Party.lua b657e6e5:374-397
-- ShowPrompt): a party route offer also asks in a small window: the offer
-- line (who sent it, how many steps) and two buttons on the route's own
-- take and keep. It closes when one is chosen, when the offer is dropped,
-- or on Escape (which keeps your own route and takes nothing). The row
-- "Ask in a window when a party route arrives" (In a group), on by
-- default, turns the window off; the chat links stay. Two fake clients,
-- each the whole add-on; made-up quests and names. Not tested in game.
-- Fails before: there is no window; the offer was a chat line only.

local tests = {}

local MAP = 1436

local function questie()
    local quests = {
        [401] = { ObjectiveData = { { Type = "monster", Id = 9101 } } },
        [402] = { ObjectiveData = { { Type = "monster", Id = 9102 } } },
    }
    local npcs = {
        [9101] = { name = "Boar", spawns = { [40] = { { 60, 50 } } } },
        [9102] = { name = "Herb Thing", spawns = { [40] = { { 20, 50 } } } },
    }
    local db = {}
    function db.GetQuest(id) return quests[id] end
    function db.GetNPC(id) return npcs[id] end
    local zones = {}
    function zones.GetUiMapIdByAreaId(area) return ({ [40] = MAP })[area] end
    return db, zones
end

local LOG = {
    { id = 401, title = "Boars", objectives = { { text = "Boars slain: 0/4" } } },
    { id = 402, title = "Herbs", objectives = { { text = "Herbs: 0/5" } } },
}

local function boot(name, log, account)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, account or {}); c.setSaved(ns.id.charDB, {})
    c.setClass("WARRIOR"); c.setFaction("Alliance"); c.setLevel(18)
    c.setZone(1, MAP); c.setPosition(MAP, 0.5, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 0)
    local db, zones = questie()
    c.setQuestieModule("QuestieDB", db); c.setQuestieModule("ZoneDB", zones)
    c.setQuestLog(log or LOG)
    c.setGrouped(true)
    c.setAddonName(name)
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    addon.settings:set(ns.Nav.PartyRoute.SETTING, true)
    return c, addon
end

local function said(c, text)
    for _, line in ipairs(c.printed or {}) do
        if tostring(line):find(text, 1, true) then return true end
    end
    return false
end

local function first(c)
    local a = c.arrows[1]
    return a and a.lines and a.lines[1]
end

local function slash(c, text)
    c.slashes[ns.id.slash](text)
    c.advance(1, 5)
end

-- Anna shares her route with Bert. bAccount: Bert's saved account.
local function offered(bAccount)
    local a = boot("Anna")
    local b, addonB = boot("Bert", {}, bAccount)
    a.linkAddon(b); b.linkAddon(a)
    slash(a, "route"); slash(a, "route share")
    return a, b, addonB
end

local function PO() return ns.PartyOffer end

local function win(c)
    if type(PO()) ~= "table" then return nil end
    return c.kitWindows()[PO().ID]
end

-- The text of the part with that key, or nil.
local function text(c, key)
    local w = win(c)
    if not w then return nil end
    for _, p in ipairs(w.parts or {}) do
        if p.key == key then return p.text end
    end
    return nil
end

tests["party offer B-36: an offer opens the window with who sent it and how many steps"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, b = offered()
    local w = win(b)
    t.ok(w ~= nil and w.shown == true, "the window is shown")
    t.eq(text(b, "offer"), PO().LINE:format("Anna", 2))
    t.eq(text(b, "take"), ns.Nav.PartyRoute.FOLLOW)
    t.eq(text(b, "keep"), ns.Nav.PartyRoute.KEEP)
    t.ok(said(b, "[" .. ns.Nav.PartyRoute.FOLLOW .. "]"), "the chat links stay")
    t.eq(first(b), ns.Arrow.NO_QUEST, "nothing taken before a choice")
    t.ok(not PO().LINE:find("Flow", 1, true), "the line does not name Flow")
end

tests["party offer B-36: take follows the route and closes; keep keeps yours and closes"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, b = offered()
    t.eq(b.kitClick(PO().ID, "take"), true, "take is clickable")
    t.eq(win(b).shown, false, "closed on choose")
    t.ok(said(b, "Following the route from Anna"))
    t.eq(first(b), "Anna: Boars", "the route is on the arrow")
    local _, d = offered()
    t.eq(d.kitClick(PO().ID, "keep"), true, "keep is clickable")
    t.eq(win(d).shown, false, "closed on choose")
    t.ok(said(d, "Keeping your own route; the route from Anna is not taken."))
    t.eq(first(d), ns.Arrow.NO_QUEST, "your own route as it was")
end

tests["party offer B-36: Escape closes and keeps yours; route keep by word drops the offer and closes it"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, b = offered()
    t.eq(b.kitClose(PO().ID), true, "Escape closes it")
    t.eq(first(b), ns.Arrow.NO_QUEST, "nothing taken")
    slash(b, "route take")
    t.eq(first(b), "Anna: Boars", "the offer is still there to take by word")
    local _, d = offered()
    slash(d, "route keep")
    t.eq(win(d).shown, false, "the offer dropped: the window closes")
end

tests["party offer B-36: a second offer replaces the first"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, b, addonB = offered()
    addonB.use(PO().NAME).Show("Cara", 3)
    t.eq(text(b, "offer"), PO().LINE:format("Cara", 3), "one window, the new offer")
    t.ok(win(b).shown == true, "still shown")
end

tests["party offer B-36: the row, on by default; off gives the chat links only"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, _, addonB = offered()
    t.eq(addonB.settings:get(PO().SETTING), true, "on by default")
    local row = addonB.settings:row(PO().SETTING)
    t.ok(type(row) == "table", "a row")
    if type(row) == "table" then
        t.eq({ row.label, row.group, row.scope, row.type }, { "Ask in a window when a party route arrives", "party",
            "account", "bool" })
    end
    local model = ns.Settings.Model.Default():row(PO().SETTING)
    t.ok(type(model) == "table" and model.default == true, "a row of the settings model, on")
    local _, d = offered({ settings = { party = { offerWindow = false } } })
    t.ok(win(d) == nil or win(d).shown ~= true, "off: no window")
    t.ok(said(d, "[" .. ns.Nav.PartyRoute.FOLLOW .. "]"), "off: the chat links still")
end

-- Lazy's N1 (lead section 1106): turning the row off while the window is
-- open closes it; the offer stays in the chat line.
-- Fails before: the setting was read only when an offer arrived.
tests["party offer B-36: turning the row off closes an open window"] = function(t)
    if type(PO()) ~= "table" then return t.ok(false, "no UI/PartyOffer.lua") end
    local _, b, addonB = offered()
    t.eq(win(b) and win(b).shown, true, "open")
    addonB.settings:set(PO().SETTING, false)
    b.advance(1, 4)
    t.eq(win(b).shown, false, "closed once the row is off")
    t.ok(said(b, "[" .. ns.Nav.PartyRoute.FOLLOW .. "]"), "the chat links stay")
end

return tests
