local _, ns = ...

-- Parity row A1-26 (DISPATCH 960 item 2): the route takes only the kinds
-- of stop the player includes. T.Plan leaves out the quest steps when
-- "quests" is off and the quests to pick up when "newQuests" is off
-- (Nav/RouteKinds.lua over the account's settings.nav.kinds); a stop no
-- kind claims (a town stop) stays. T.Include is the route word's
-- "include" part. Made-up quests on a made-up map. Not tested in game.
-- Red before the hook: T.Plan does not read the kinds and there is no
-- T.Include.

local tests = {}

local function T() return ns.Nav.TripRoute end

local function row(id, title, text)
    return { id = id, title = title, complete = false, failed = false,
             objectives = { { text = text, done = false } } }
end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }
local ROWS = { row(1, "Boars", "Boars: 0/4"), row(2, "Wolves", "Wolves: 0/4") }
local PLACES = { [1] = { objectives = { [1] = { points = { { map = 1, x = 0.6, y = 0.5 } } } } },
                 [2] = { objectives = { [1] = { points = { { map = 1, x = 0.4, y = 0.5 } } } } } }
local EXTRAS = {
    { quest = 30, label = "New Errand", place = { map = 1, x = 0.5, y = 0.6 } },
    { kind = "pickup", quest = 31, label = "Another Errand", place = { map = 1, x = 0.5, y = 0.4 } },
    { kind = "vendor", label = "Vendor", place = { map = 1, x = 0.55, y = 0.55 } },
}

-- A store holding kinds at the account's settings.nav.kinds.
local function storeWith(kinds)
    local s = {}
    function s:get(scope, path)
        if scope == "account" and path == "settings.nav.kinds" then return kinds end
        return nil
    end
    return s
end

local function labels(route)
    local out = {}
    if type(route) ~= "table" then return out end
    for _, s in ipairs(route.stops or {}) do out[#out + 1] = tostring(s.label) end
    table.sort(out)
    return out
end

tests["route kinds: nothing saved: every stop stays"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, storeWith(nil))
    t.eq(labels(r), { "Another Errand", "Boars", "New Errand", "Vendor", "Wolves" })
end

tests["route kinds: quests off leaves out the quest steps, not the pick-ups or town stops"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, storeWith({ quests = false }))
    t.eq(labels(r), { "Another Errand", "New Errand", "Vendor" })
end

tests["route kinds: new quests off leaves out every pick-up, the town stop stays"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, EXTRAS, nil, storeWith({ newQuests = false }))
    t.eq(labels(r), { "Boars", "Vendor", "Wolves" })
end

tests["route kinds: nothing included and no town stop: no route, and why"] = function(t)
    local r, why = T().Plan(ROWS, PLACES, HERE, nil, { EXTRAS[1] }, nil,
        storeWith({ quests = false, newQuests = false }))
    t.eq(r, nil)
    t.eq(why, T().WHY_NONE)
end

tests["route kinds: the include word says, sets and refuses"] = function(t)
    local kinds, line = T().Include(nil, nil, nil)
    t.eq(kinds, nil, "no kind named: nothing changes")
    t.eq(line, T().KINDS_SAID:format("everything") .. " " .. T().KINDS_HOW)
    kinds, line = T().Include({}, "newquests", "off")
    t.eq(kinds, { newQuests = false })
    t.eq(line, T().KINDS_SAID:format("all but new quests"))
    kinds, line = T().Include({ newQuests = false }, "none", nil)
    t.eq(kinds, { quests = false, newQuests = false, training = false, professions = false, town = false })
    t.eq(line, T().KINDS_SAID:format("nothing"))
    kinds = T().Include({ quests = false }, "all", nil)
    t.eq(kinds, { quests = true, newQuests = true, training = true, professions = true, town = true })
    kinds, line = T().Include({}, "boats", "on")
    t.eq(kinds, nil)
    t.eq(line, T().KINDS_BAD:format("boats"))
    kinds, line = T().Include({}, "quests", "maybe")
    t.eq(kinds, nil, "on or off only")
    t.eq(line, T().KINDS_HOW)
end

-- A1-26 (Twin 6): trainers, professions and town stops are kinds too.
-- Made-up stops of T.Town's kinds, given as T.Plan's extras.
local TOWN_EXTRAS = {
    { kind = "sell", label = "Sell", place = { map = 1, x = 0.52, y = 0.52 } },
    { kind = "repair", label = "Repair", place = { map = 1, x = 0.53, y = 0.52 } },
    { kind = "hearth", label = "Hearth", place = { map = 1, x = 0.54, y = 0.52 } },
    { kind = "riding", label = "Riding", place = { map = 1, x = 0.52, y = 0.53 } },
    { kind = "weaponMaster", label = "Weapons", place = { map = 1, x = 0.52, y = 0.54 } },
    { kind = "profTrainer", label = "Herbalism", place = { map = 1, x = 0.52, y = 0.55 } },
}

local function planWith(word)
    local kinds, line = T().Include({}, word, "off")
    local r = T().Plan(ROWS, PLACES, HERE, nil, TOWN_EXTRAS, nil, storeWith(kinds))
    return r, line, kinds
end

tests["route kinds: include town off drops sell, repair and hearth, keeps the rest"] = function(t)
    local r, line, kinds = planWith("town")
    t.eq(kinds, { town = false })
    t.eq(line, T().KINDS_SAID:format("all but town"))
    t.eq(labels(r), { "Boars", "Herbalism", "Riding", "Weapons", "Wolves" })
end

tests["route kinds: include training off drops riding and weapon masters"] = function(t)
    local r, line = planWith("training")
    t.eq(line, T().KINDS_SAID:format("all but training"))
    t.eq(labels(r), { "Boars", "Hearth", "Herbalism", "Repair", "Sell", "Wolves" })
end

tests["route kinds: include professions off drops the profession trainer"] = function(t)
    local r, line = planWith("professions")
    t.eq(line, T().KINDS_SAID:format("all but professions"))
    t.eq(labels(r), { "Boars", "Hearth", "Repair", "Riding", "Sell", "Weapons", "Wolves" })
end

tests["route kinds: every town kind on by default"] = function(t)
    local r = T().Plan(ROWS, PLACES, HERE, nil, TOWN_EXTRAS, nil, storeWith(nil))
    t.eq(#labels(r), 8)
end

return tests
