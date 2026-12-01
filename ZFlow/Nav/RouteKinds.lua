local _, ns = ...
-- Z-Flow: which kinds of stop the route takes (parity row A1-26, lead
-- section 547). Flow's "/flow nav include" choice, as pure rules over the
-- saved table settings.nav.kinds (account; Import/FromFlow.lua already
-- brings Flow's nav.kinds there).
-- The caller is Nav/TripRoute.lua: T.Plan filters the route's stops by
-- these rules and the route word's "include" sets them (T.Include).
-- Compared with Flow Modules/Nav/Nav.lua N.Kinds, N:Includes, N.FilterKinds
-- and N.KindsSummary: the same keys, defaults and summary words. A stop no
-- kind claims stays on the route, as in Flow. Quest stops and T.Town's
-- stops (RK.STOP_KINDS) are told apart (new = a pick-up); a pick-up marked low (RoutePickups IsLow,
-- A2-05, Flow's lowQuests kind) is lowQuests, off by default.
-- Not tested in game.
--
-- Pure:
--   RK.Includes(kinds, key) -> bool   (the saved choice, else the default)
--   RK.Set(kinds, key, on) -> kinds | nil, why   ("all" / "none" set every key)
--   RK.KindOf(stop) -> key | nil
--   RK.Filter(stops, kinds) -> the stops whose kind is included
--   RK.Summary(kinds) -> "everything" | "nothing" | "all but X" | "N of M kinds"
ns.Nav = ns.Nav or {}
local N = ns.Nav
local RK = {}
N.RouteKinds = RK

RK.KINDS = {
    { key = "quests",    label = "quests",     default = true },
    { key = "newQuests", label = "new quests", default = true },
    -- A1-26 (Twin 6): the route's own non-quest stops (Nav/TripRoute.lua
    -- T.Town): trainers (riding, weapon master), the profession trainer,
    -- and the town errands (sell, repair, hearth). On by default.
    { key = "training",    label = "training",    default = true },
    { key = "professions", label = "professions", default = true },
    { key = "town",        label = "town",        default = true },
    -- A2-05: an extra kind (off by default): left out of "everything" /
    -- "nothing" and of all / none, as the route took everything before it;
    -- while on, the summary says so after the rest (RK.WITH_LOW).
    { key = "lowQuests", label = "low-level quests", default = false, extra = true },
}
RK.DEFAULT = {}
for _, k in ipairs(RK.KINDS) do RK.DEFAULT[k.key] = k.default end

function RK.Includes(kinds, key)
    -- A plain if: with "and ... or nil" a saved false became nil, so a
    -- kind turned off was taken all the same.
    local v = nil
    if type(kinds) == "table" then v = kinds[key] end
    if type(v) == "boolean" then return v end
    return RK.DEFAULT[key] == true
end

function RK.Set(kinds, key, on)
    if type(on) ~= "boolean" then return nil, "on or off" end
    local out = {}
    if type(kinds) == "table" then
        for k, v in pairs(kinds) do out[k] = v end
    end
    if key == "all" or key == "none" then
        for _, k in ipairs(RK.KINDS) do
            if not k.extra then out[k.key] = key == "all" end
        end
        return out
    end
    if RK.DEFAULT[key] == nil then return nil, "no kind called " .. tostring(key) end
    out[key] = on
    return out
end

-- T.Town's stop kinds -> their route kind.
RK.STOP_KINDS = { riding = "training", weaponMaster = "training", profTrainer = "professions",
                  sell = "town", repair = "town", hearth = "town" }

function RK.KindOf(stop)
    if type(stop) ~= "table" then return nil end
    local town = RK.STOP_KINDS[stop.kind]
    if town ~= nil then return town end
    if stop.kind == "pickup" then
        if stop.low == true then return "lowQuests" end
        return "newQuests"
    end
    if stop.quest ~= nil then return "quests" end
    return nil
end

function RK.Filter(stops, kinds)
    local out = {}
    if type(stops) ~= "table" then return out end
    for _, s in ipairs(stops) do
        local key = RK.KindOf(s)
        if key == nil or RK.Includes(kinds, key) then out[#out + 1] = s end
    end
    return out
end

RK.WITH_LOW = ", with low-level quests"
function RK.Summary(kinds)
    local on, off, main = 0, {}, 0
    local extraOn = false
    for _, k in ipairs(RK.KINDS) do
        if k.extra then
            if RK.Includes(kinds, k.key) then extraOn = true end
        else
            main = main + 1
            if RK.Includes(kinds, k.key) then on = on + 1 else off[#off + 1] = k.label end
        end
    end
    local said
    if on == main then
        said = "everything"
    elseif on == 0 then
        said = "nothing"
    elseif #off == 1 then
        said = "all but " .. off[1]
    else
        said = ("%d of %d kinds"):format(on, main)
    end
    if extraOn then said = said .. RK.WITH_LOW end
    return said
end
