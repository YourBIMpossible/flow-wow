local _, ns = ...

-- Profession plan (lead section 382, P-COACH C1): the ordered steps toward
-- the next skill point of one profession, read from what this character
-- already saved. A planner only (section 379): no ladder table, nothing is
-- crafted, bought, posted, withdrawn or trained; every step is a line of
-- text, with a place only where one was seen (target nil: never guessed).
--
--   steps, why = ProfPlan.Plan(input)        pure
--   list       = ProfPlan.Candidates(input)  pure
--   api        = ProfPlan.Declare(k)
--     api.plan(profession) -> steps, why, say, read from the client and store
--   ns.use(ProfPlan.NAME) -> { Plan = api.plan }
--
-- input = {
--   prof, skill, max     the profession and its reading (whole numbers)
--   book                 char "learned.facts.recipeBook"
--   colours              char "learned.recipeColors": [name][difficulty] = { lo, hi }
--   bags, bank           { [itemKey] = count }
--   price(item)          copper for one, or nil when not known
--   name(item)           the item's name, or nil
--   trainerLists         char "learned.trainerLists"
--   npcs                 account "learned.places.npcs"
--   station              the station kind the craft needs ("anvil"), or nil
--   stationTarget        { map, x, y } of one seen, or nil
--   atStation            true when standing at one
-- }
-- step = { kind, text, item, count, target, recipe, npc, station }; make_part adds from = { item,
-- count } (the ore); craft adds mats (one line per material), and for a
-- sure craft reach, after and thenText (section 388 a);
-- kind one of learn_recipe, train_tier, make_part, take_bank, go_station, craft, in
-- that order; buy_recipe, or for a recipe the player already holds
-- (lead section 1118, E-61) take_bank (in the bank) or use_recipe (in the
-- bags); or the one gather_skill step of a gathering profession with
-- no craft to make (P.GATHER; adds gather = the profession and, with a
-- node seen, node and target). why (with no steps): "no reading", "no recipe" (nothing gives
-- a point and nothing can be learned at this skill) or "no materials";
-- colours never read is one open_window step, and a short material with no
-- source seen one find_material step (review of section 405 item 4); say is then the one
-- thing a new player does next, in plain words (section 383).
--
-- Only orange (sure) and yellow (maybe) give a point. Sure comes first,
-- then the cheapest by known prices (unpriced last), then by name.
-- Materials come from the bags, then the bank, then a known Mining smelt
-- of ore in the bags. When none of the candidates can be made from those
-- and the input carries source reads (nodes or vendorPrice, C3), the first
-- candidate's short materials get a gather, buy_vendor or buy_auction step
-- (Items/ProfSources.lua), ahead of the rest; without source reads a
-- recipe short of materials gives no step.
--   here, nodes, vendorPrice, vendorOf, tradeVendor   as ProfSources.For
--                        takes them (C3, A5); both vendor reads keep to the
--                        player's continent (P.OnContinent)
--   vendorRecipes        account "learned.vendorRecipes" rows (Items/VendorRecipes.lua)
-- Lead section 422 item 1: between trainer ranks, with nothing known giving
-- a point and nothing to learn at a trainer with a place, a buy_recipe step
-- (a vendor recipe at or below the skill, not known, not on another
-- continent), else one no_point step (the nearest node seen, else the next
-- skill a seen trainer teaches at).

ns.ProfPlan = {}
local P = ns.ProfPlan

P.NAME = "profPlan"
P.NODE_SOURCE = "gatherMateSource"
-- Section 383: a material whose name is not read yet; never its number.
P.UNNAMED = "of the materials"
-- Section 383: the one thing to do when the plan is empty, by reason.
P.SAY = {
    ["no reading"] = "Open your %s window once",
    ["no colours"] = "Open your %s window once",
    ["no materials"] = "Get the materials for %s",
    ["no recipe"] = "Visit a %s trainer for new recipes",
    ["known recipe"] = "Make %s",
    ["at the top"] = "%s is done: the top rank is reached",
}
-- Section 400 item 2: the last rank's end in Classic. No rank past it to train.
P.TOP = 300
-- Section 400 item 2: no recipe of this profession in the book read and no
-- trainer list seen: the cheapest next step is a first recipe at a trainer.
P.LEARN_ANY = "Learn a %s recipe at %s (%s)"
P.SAY_NO_PROF = "Open a profession window once"
-- Queue item A2: the gathering professions. Their points come from
-- gathering, not from a recipe, so with no craft to make the plan is one
-- gather_skill step: a line of text, with the nearest node seen on this
-- map as its place when the profession has a node kind (never guessed).
-- kind is the node kind Nav/AddonSources.lua gives. First guesses, not
-- seen in game: the lines, and that any node gives a point.
P.GATHER = {
    Mining = { kind = "Mining", text = "Mine any ore vein you find", tool = "Mining Pick" },
    Herbalism = { kind = "Herb Gathering", text = "Pick any herb you find" },
    Fishing = { kind = "Fishing", text = "Fish in any water, with a fishing pole on", tool = "Fishing Pole" },
    Skinning = { text = "Skin the beasts you kill, with a skinning knife in your bags", tool = "Skinning Knife" },
}
-- Section 402 item 4 (G19): the gathering tool, bought from a vendor at a
-- price this account saw. Never the auction house; nothing is bought.
P.BUY_TOOL = "Buy a %s from a vendor (%s)"
P.GATHER_NEAR = "%s; the nearest seen is %s"
-- A gathering profession with no skill read: it has no window to open.
P.SAY_GATHER = "Learn %s from a trainer, then gather once"
-- "no recipe" with a trainer of this profession seen.
P.SAY_TRAINER = "Visit %s for new %s recipes"
-- Lead section 418 item 5: every recipe on the seen trainer list is known
-- and none gives a point. The one step is the known recipe most likely to
-- give one, by facts only: the latest colour seen, then materials held, then
-- the cheapest by known prices. The say line is given once, never per step.
P.MAYBE = "Make 1 %s: may give a point (%s)"
P.SAY_KNOWN_ONLY = "This add-on does not know recipes sold by vendors or found as drops"
-- Review of section 405 item 4: the steps for the two plans that ended
-- with a line only. The window's colours were never read; a short material
-- with no source seen (never the auction house).
P.OPEN_WINDOW = "Open your %s window"
P.FIND = "Find %s: no source seen yet"
P.FIND_UNNAMED = "the materials for %s"
P.SMELT_PROF = "Mining"
P.SMELT_STATION = "forge"
-- Lead section 414: a craft on a colour last seen at a lower skill, and
-- what to look for when no place of a station is known.
P.STALE = "%s; last seen giving points at %d"
P.LOOK = {
    anvil = "Look for an anvil, by a blacksmith in a town. Its place is saved once you craft there.",
    forge = "Look for a forge, by a blacksmith or a mining trainer in a town. Its place is saved once you smelt there.",
    fire = "Look for a cooking fire or a stove, or light your own. Its place is saved once you cook there.",
}
-- Lead section 422 item 1: a recipe seen at a vendor, and the plain line
-- when nothing known gives a point (short: it is the needle's label).
P.BUY_RECIPE = "Buy %s from %s (%s)"
-- Lead section 1118 (E-61): a recipe already held is not bought again, and
-- a bank line says its counts are from the last visit (bankCounts.at).
P.USE_RECIPE = "Use %s from your bags to learn it"
P.TAKE_RECIPE = "Take %s from your bank, then use it"
P.BANK_SEEN = " (as of your last visit)"

local function bankNote(input)
    if type(input.bankAt) == "number" then return P.BANK_SEEN end
    return ""
end
P.NONE_GATHER = "No point yet; gather %s"
P.NONE_RANK = "No point yet; next rank at %d"
P.CHANCE = { optimal = "sure", medium = "maybe" }

local function whole(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge and n == math.floor(n)
end

-- t[k] when t is a table, else nil.
local function get(t, k)
    if type(t) ~= "table" then return nil end
    return t[k]
end

-- f(...) when f is a function, else nil.
local function call(f, ...)
    if type(f) ~= "function" then return nil end
    return f(...)
end

local function count(t, item)
    local n = get(t, item)
    if whole(n) then return n end
    return 0
end

local function article(word)
    if word:match("^[AEIOUaeiou]") then return "an " .. word end
    return "a " .. word
end

local function itemName(input, item)
    local n = call(input.name, item)
    if type(n) == "string" and n ~= "" then return n end
    return P.UNNAMED
end

local function sortedKeys(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    return keys
end

-- The span of a colour that holds this skill: chance, span. Sure wins over
-- maybe when a recipe was saved with both.
local function colourAt(spans, skill)
    if type(spans) ~= "table" then return nil end
    for _, d in ipairs({ "optimal", "medium" }) do
        local s = spans[d]
        if type(s) == "table" and type(s.lo) == "number" and type(s.hi) == "number"
            and skill >= s.lo and skill <= s.hi then
            return P.CHANCE[d], s
        end
    end
    return nil
end

-- Lead section 414 (a): the skill has risen past every skill at which this
-- recipe was seen giving a point, and it was never seen green or grey at or
-- below the skill: the last skill it was seen orange or yellow at. A colour
-- only goes down, so it may still give a point; it is not known to. nil
-- when it was seen easier, or never seen giving a point below the skill.
local function staleAt(spans, skill)
    if type(spans) ~= "table" then return nil end
    for _, d in ipairs({ "easy", "trivial" }) do
        local s = spans[d]
        if type(s) == "table" and type(s.lo) == "number" and s.lo <= skill then return nil end
    end
    local last
    for _, d in ipairs({ "optimal", "medium" }) do
        local s = spans[d]
        if type(s) == "table" and type(s.lo) == "number" and type(s.hi) == "number"
            and s.hi < skill and (not last or s.hi > last) then
            last = s.hi
        end
    end
    return last
end

local function cost(input, mats)
    local total = 0
    for item, per in pairs(mats) do
        local p = call(input.price, item)
        if type(p) ~= "number" then return nil end
        total = total + p * per
    end
    return total
end

local function gathers(input)
    if type(input) ~= "table" or type(input.prof) ~= "string" then return nil end
    return P.GATHER[input.prof]
end

-- A gathering profession needs no recipe book: its plan can be the gather
-- step alone.
local function usable(input)
    return type(input) == "table" and type(input.prof) == "string"
        and whole(input.skill) and whole(input.max) and input.max > 0
        and (type(input.book) == "table" or gathers(input) ~= nil)
end

function P.Candidates(input)
    local out = {}
    if not usable(input) then return out end
    local colours = type(input.colours) == "table" and input.colours or {}
    for name, r in pairs(type(input.book) == "table" and input.book or {}) do
        if type(r) == "table" and r.profession == input.prof and r.partial ~= true
            and type(r.mats) == "table" and next(r.mats) ~= nil then
            local chance, span = colourAt(colours[name], input.skill)
            local stale
            if not chance then
                stale = staleAt(colours[name], input.skill)
                if stale then chance = "maybe" end
            end
            if chance then
                out[#out + 1] = { recipe = name, entry = r, chance = chance, span = span, stale = stale,
                    cost = cost(input, r.mats) }
            end
        end
    end
    table.sort(out, function(a, b)
        -- A colour seen at this skill comes before one only seen lower.
        if (a.stale == nil) ~= (b.stale == nil) then return a.stale == nil end
        if a.chance ~= b.chance then return a.chance == "sure" end
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost ~= b.cost then return a.cost < b.cost end
        return a.recipe < b.recipe
    end)
    return out
end

-- A known smelt that makes this item: name, entry (one ore item only).
local function smeltFor(input, item)
    for name, r in pairs(type(input.book) == "table" and input.book or {}) do
        if type(r) == "table" and r.profession == P.SMELT_PROF and r.makes == item and r.partial ~= true
            and type(r.mats) == "table" then
            local ore, per, n = nil, nil, 0
            for k, v in pairs(r.mats) do ore, per, n = k, v, n + 1 end
            if n == 1 and whole(per) and per > 0 then return name, ore, per end
        end
    end
    return nil
end

-- How many of this item can be had: bags, bank, then smelted from ore in
-- the bags and the bank (section 400 item 3).
local function have(input, item)
    local bags, bank = count(input.bags, item), count(input.bank, item)
    local smelt, ore, per = smeltFor(input, item)
    local made = smelt and math.floor((count(input.bags, ore) + count(input.bank, ore)) / per) or 0
    return bags + bank + made, bags, bank, smelt
end

-- The most crafts for points: sure to the end of the orange span, maybe to
-- the cap; never past the cap.
local function limit(input, c)
    local left = input.max - input.skill
    -- A colour last seen below this skill: one craft, then look again.
    if c.stale then return math.min(left, 1) end
    if c.chance == "sure" then return math.min(left, c.span.hi - input.skill + 1) end
    return left
end

local function placeOf(input, npc)
    local n = get(input.npcs, npc)
    if type(n) == "table" and n.map ~= nil and type(n.x) == "number" and type(n.y) == "number" then return n end
    return nil
end

-- Section 400 item 4: a trainer whose place is on another continent than
-- the player's is never a step (no training trip). Both continents known,
-- or it is not away.
-- Lead section 422 item 1: the same rule for any place seen (a vendor).
local function awayAt(input, n)
    local here = input.here
    if type(n) ~= "table" or n.map == nil or type(here) ~= "table" or here.map == nil
        or type(input.contOf) ~= "function" then
        return false
    end
    local mine, theirs = input.contOf(here.map), input.contOf(n.map)
    return mine ~= nil and theirs ~= nil and mine ~= theirs
end

local function away(input, npc)
    return awayAt(input, placeOf(input, npc))
end

-- Section 402 item 3: how far a trainer is; one on another map, or with no
-- place seen, comes after every one on this map.
local function farness(input, npc)
    local n, here = placeOf(input, npc), input.here
    if not n or type(here) ~= "table" or n.map ~= here.map then return math.huge end
    return (n.x - (here.x or 0)) ^ 2 + (n.y - (here.y or 0)) ^ 2
end

-- This profession's trainer list nearest the player, never one away.
local function trainerAt(input)
    local best, bestD
    if type(input.trainerLists) ~= "table" then return nil end
    for _, key in ipairs(sortedKeys(input.trainerLists)) do
        local l = input.trainerLists[key]
        if type(l) == "table" and l.profession == input.prof and type(l.npc) == "string" and not away(input, l.npc) then
            local d = farness(input, l.npc)
            if not best or d < bestD or (d == bestD and l.npc < best.npc) then best, bestD = l, d end
        end
    end
    return best
end

local function npcTarget(input, npc)
    if type(npc) ~= "string" then return nil end
    local n = get(input.npcs, npc)
    if type(n) == "table" and n.map ~= nil and type(n.x) == "number" and type(n.y) == "number" then
        return { map = n.map, x = n.x, y = n.y }
    end
    return nil
end

local function reading(input)
    return string.format("%s %d of %d", input.prof, input.skill, input.max)
end

local function learnStep(input)
    if type(input.trainerLists) ~= "table" then return nil end
    for _, key in ipairs(sortedKeys(input.trainerLists)) do
        local l = input.trainerLists[key]
        if type(l) == "table" and l.profession == input.prof and type(l.rows) == "table"
            and not away(input, l.npc) then
            for _, row in ipairs(l.rows) do
                if type(row) == "table" and type(row.name) == "string" and row.state ~= "known"
                    and whole(row.skill) and row.skill <= input.skill then
                    local npc = l.npc
                    return { kind = "learn_recipe", recipe = row.name, npc = npc, target = npcTarget(input, npc),
                        text = string.format("Learn %s at %s (%s)", row.name, npc or "a trainer", reading(input)) }
                end
            end
        end
    end
    return nil
end

-- Section 400 item 2: the book read holds no recipe of this profession.
-- Was a trainer list of this profession, with its trainer named, seen?
-- (A shipped list names no trainer.) Section 416 item 1: a trainer on
-- another continent is not a step (section 400 item 4), so its list counts
-- as not seen and the next step is a recipe at a trainer here.
local function trainerSeen(input)
    for _, l in pairs(type(input.trainerLists) == "table" and input.trainerLists or {}) do
        if type(l) == "table" and l.profession == input.prof and type(l.npc) == "string"
            and not away(input, l.npc) then return true end
    end
    return false
end

local function bookEmpty(input)
    for _, r in pairs(type(input.book) == "table" and input.book or {}) do
        if type(r) == "table" and r.profession == input.prof then return false end
    end
    return true
end

-- Lead section 419: the first known recipe of this profession, by name,
-- that gives a point at this skill: orange or yellow seen here, or (section
-- 414 a) last seen orange or yellow lower and never seen green or grey.
-- Its materials need not be known. nil when none does.
local function pointRecipe(input)
    local colours = type(input.colours) == "table" and input.colours or {}
    local names = {}
    for name, r in pairs(type(input.book) == "table" and input.book or {}) do
        if type(r) == "table" and r.profession == input.prof
            and (colourAt(colours[name], input.skill) or staleAt(colours[name], input.skill)) then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return names[1]
end

-- Lead section 422 item 1 (a): a recipe seen for sale at a vendor the
-- player opened, of this profession, whose skill (read from its tooltip)
-- is at or below the player's, not in the book, and not on another
-- continent: "Buy <recipe> from <vendor>". The nearest, then by name.
-- A row with no skill read is left out: it is not known to give a point.
local function vendorStep(input)
    local book = type(input.book) == "table" and input.book or {}
    local here = input.here
    local best, bestD
    for _, r in ipairs(type(input.vendorRecipes) == "table" and input.vendorRecipes or {}) do
        if type(r) == "table" and r.prof == input.prof and whole(r.skill) and r.skill <= input.skill
            and type(r.name) == "string" and type(r.vendor) == "string" and r.map ~= nil
            and type(r.x) == "number" and type(r.y) == "number"
            and book[r.name] == nil and (r.recipe == nil or book[r.recipe] == nil)
            and not awayAt(input, r) then
            local d = math.huge
            if type(here) == "table" and here.map == r.map then
                d = (r.x - (here.x or 0)) ^ 2 + (r.y - (here.y or 0)) ^ 2
            end
            if not best or d < bestD or (d == bestD and r.name < best.name) then best, bestD = r, d end
        end
    end
    if not best then return nil end
    local recipe = best.recipe or best.name
    if best.item ~= nil and count(input.bags, best.item) > 0 then
        return { kind = "use_recipe", item = best.item, count = 1, recipe = recipe,
            text = string.format(P.USE_RECIPE, best.name) }
    end
    if best.item ~= nil and count(input.bank, best.item) > 0 then
        return { kind = "take_bank", item = best.item, count = 1, recipe = recipe,
            text = string.format(P.TAKE_RECIPE, best.name) .. bankNote(input) }
    end
    return { kind = "buy_recipe", item = best.item, recipe = best.recipe or best.name, npc = best.vendor,
        target = { map = best.map, x = best.x, y = best.y },
        text = string.format(P.BUY_RECIPE, best.name, best.vendor, reading(input)) }
end

-- Lead section 422 item 1 (b): nothing known gives a point. One plain
-- line: the nearest gathering node seen on this map, else the lowest skill
-- a seen trainer (never one away) teaches something new at. nil when
-- neither was seen.
local function nothingStep(input)
    local here = input.here
    if type(here) == "table" and here.map ~= nil then
        local best, bestD
        for _, n in ipairs(type(input.nodes) == "table" and input.nodes or {}) do
            if type(n) == "table" and n.map == here.map and type(n.node) == "string" and n.node ~= ""
                and type(n.x) == "number" and type(n.y) == "number" then
                local d = (n.x - (here.x or 0)) ^ 2 + (n.y - (here.y or 0)) ^ 2
                if not best or d < bestD then best, bestD = n, d end
            end
        end
        if best then
            return { kind = "no_point", node = best.node, target = { map = best.map, x = best.x, y = best.y },
                text = string.format(P.NONE_GATHER, best.node) }
        end
    end
    local skill, npc
    for _, key in ipairs(sortedKeys(type(input.trainerLists) == "table" and input.trainerLists or {})) do
        local l = input.trainerLists[key]
        if type(l) == "table" and l.profession == input.prof and type(l.npc) == "string" and type(l.rows) == "table"
            and not away(input, l.npc) then
            for _, row in ipairs(l.rows) do
                if type(row) == "table" and row.state ~= "known" and whole(row.skill) and row.skill > input.skill
                    and (not skill or row.skill < skill) then
                    skill, npc = row.skill, l.npc
                end
            end
        end
    end
    if not skill then return nil end
    return { kind = "no_point", npc = npc, skill = skill, target = npcTarget(input, npc),
        text = string.format(P.NONE_RANK, skill) }
end

local function firstRecipeStep(input)
    local npc = get(trainerAt(input), "npc")
    return { kind = "learn_recipe", npc = npc, target = npcTarget(input, npc),
        text = string.format(P.LEARN_ANY, input.prof, npc or "a trainer", reading(input)) }
end

local function tierStep(input)
    local l = trainerAt(input)
    local npc = get(l, "npc")
    return { kind = "train_tier", npc = npc, target = npcTarget(input, npc),
        text = string.format("Train the next %s rank at %s (%d of %d)", input.prof, npc or "a trainer",
            input.skill, input.max) }
end

-- The steps for one candidate, or nil when its materials make none.
-- Section 402 item 4 (G19): the gathering tool is not in the bags and a
-- vendor price was seen for an item of that name: buy it first, with the
-- cost. No price seen: no step (the gather line names the tool).
local function toolStep(input)
    local tool = get(gathers(input), "tool")
    if type(tool) ~= "string" or type(input.name) ~= "function" then return nil end
    for key in pairs(type(input.bags) == "table" and input.bags or {}) do
        if count(input.bags, key) > 0 and input.name(key) == tool then return nil end
    end
    local keys = type(input.vendorItems) == "function" and input.vendorItems() or nil
    if type(keys) ~= "table" then return nil end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        local price = type(input.vendorPrice) == "function" and input.vendorPrice(key) or nil
        if input.name(key) == tool and type(price) == "number" and price >= 0 and ns.Prices then
            local cost = ns.Prices.Text({ value = price, basis = ns.Prices.OBSERVED })
            return { kind = "buy_tool", item = key, cost = price, text = string.format(P.BUY_TOOL, tool, cost) }
        end
    end
    return nil
end

-- Section 388 (a), R1: one material's line, "Test Bar x4: 1 in your bags,
-- 1 from your bank, smelt 2 from 4 Test Ore".
local function matLine(input, item, need, bags, bank, smelt)
    local m = { item = item, need = need, bags = bags, bank = bank, smelt = smelt }
    local say = {}
    if bags > 0 then say[#say + 1] = string.format("%d in your bags", bags) end
    if bank > 0 then say[#say + 1] = string.format("%d from your bank", bank) end
    if smelt > 0 then
        local _, ore, per = smeltFor(input, item)
        m.ore, m.oreCount = ore, smelt * per
        say[#say + 1] = string.format("smelt %d from %d %s", smelt, m.oreCount, itemName(input, ore))
    end
    m.text = string.format("%s x%d: %s", itemName(input, item), need, table.concat(say, ", "))
    return m
end

-- Lead section 414 (b): no place of this station is known: what to look
-- for, said with the step (input.looks, set by the live read).
local function lookFor(input, kind, target)
    if input.looks ~= true or input.atStation == true or target ~= nil then return nil end
    return P.LOOK[kind]
end

local function craftSteps(input, c)
    local n = limit(input, c)
    for item, per in pairs(c.entry.mats) do
        n = math.min(n, math.floor((have(input, item)) / per))
    end
    if n < 1 then return nil end
    local ores, parts, banks, mats = {}, {}, {}, {}
    for _, item in ipairs(sortedKeys(c.entry.mats)) do
        local need = c.entry.mats[item] * n
        local _, bags, bank, smelt = have(input, item)
        local fromBank = math.min(bank, math.max(0, need - bags))
        local short = need - bags - fromBank
        mats[#mats + 1] = matLine(input, item, need, math.min(bags, need), fromBank, short)
        if fromBank > 0 then
            banks[#banks + 1] = { kind = "take_bank", item = item, count = fromBank, recipe = c.recipe,
                text = string.format("Take %d %s from your bank, for %s", fromBank, itemName(input, item), c.recipe)
                    .. bankNote(input) }
        end
        if short > 0 then
            local _, ore, per = smeltFor(input, item)
            local oreBags = count(input.bags, ore)
            local oreBank = math.min(count(input.bank, ore), math.max(0, short * per - oreBags))
            if oreBank > 0 then
                ores[#ores + 1] = { kind = "take_bank", item = ore, count = oreBank, recipe = c.recipe,
                    text = string.format("Take %d %s from your bank, for %s", oreBank, itemName(input, ore), c.recipe)
                    .. bankNote(input) }
            end
            parts[#parts + 1] = { kind = "make_part", item = item, count = short, recipe = smelt,
                station = P.SMELT_STATION, from = { item = ore, count = short * per },
                target = input.smeltTarget, look = lookFor(input, P.SMELT_STATION, input.smeltTarget),
                text = string.format("Smelt %d %s at %s, for %s", short, itemName(input, item),
                    article(P.SMELT_STATION), c.recipe) }
        end
    end
    local steps = {}
    for _, s in ipairs(ores) do steps[#steps + 1] = s end
    for _, s in ipairs(parts) do steps[#steps + 1] = s end
    for _, s in ipairs(banks) do steps[#steps + 1] = s end
    local at, read, look = "", reading(input), nil
    if c.stale then read = string.format(P.STALE, read, c.stale) end
    if type(input.station) == "string" then
        look = lookFor(input, input.station, input.stationTarget)
        at = " at " .. article(input.station)
        if input.atStation ~= true then
            steps[#steps + 1] = { kind = "go_station", station = input.station, target = input.stationTarget,
                text = "Go to " .. article(input.station) }
        end
    end
    steps[#steps + 1] = { kind = "craft", recipe = c.recipe, item = c.entry.makes, count = n,
        station = input.station, text = string.format("Make %d %s%s (%s)", n, c.recipe, at, read),
        mats = mats, stale = c.stale, look = look }
    return steps
end

-- The steps for the first candidate with its short materials named first,
-- or nil.
local function sourcedSteps(input, c)
    local n = limit(input, c)
    if n < 1 then return nil end
    local steps, extra = {}, {}
    for _, item in ipairs(sortedKeys(c.entry.mats)) do
        local need = c.entry.mats[item] * n
        local got = have(input, item)
        if need > got then
            local s = ns.ProfSources.For(input, item, need - got)
            -- Lead section 407 item 1: G19 keeps the auction house out of the
            -- gathering-tool step only; a short material may come from it.
            if s then
                s.recipe = c.recipe
                steps[#steps + 1] = s
                extra[item] = need - got
            end
        end
    end
    local filled = {}
    for k, v in pairs(input) do filled[k] = v end
    local bags = {}
    if type(input.bags) == "table" then
        for k in pairs(input.bags) do bags[k] = count(input.bags, k) end
    end
    for item, x in pairs(extra) do bags[item] = count(bags, item) + x end
    filled.bags = bags
    local rest = craftSteps(filled, c)
    if not rest then return nil end
    for _, s in ipairs(rest) do steps[#steps + 1] = s end
    return steps
end

-- Lead section 418 item 5: a trainer list of this profession seen here,
-- with every row on it known.
local function trainerDone(input)
    local seen = false
    for _, l in pairs(type(input.trainerLists) == "table" and input.trainerLists or {}) do
        if type(l) == "table" and l.profession == input.prof and type(l.npc) == "string"
            and not away(input, l.npc) then
            for _, row in ipairs(type(l.rows) == "table" and l.rows or {}) do
                if type(row) == "table" and row.state ~= "known" then return false end
            end
            seen = true
        end
    end
    return seen
end

-- The last skill a recipe's saved colours gave a point at, or nil when no
-- colour of it was read.
local function lastPoint(spans)
    if type(spans) ~= "table" then return nil end
    local top
    for _, d in ipairs({ "optimal", "medium", "easy" }) do
        local s = spans[d]
        if type(s) == "table" and type(s.hi) == "number" and (not top or s.hi > top) then top = s.hi end
    end
    if top then return top end
    local g = spans.trivial
    if type(g) == "table" and type(g.lo) == "number" then return g.lo - 1 end
    return nil
end

local function held(input, mats)
    for item, per in pairs(mats) do
        if have(input, item) < per then return false end
    end
    return true
end

-- a before b: the latest colour seen, then materials held, then the
-- cheapest (unpriced last), then by name.
local function likelier(a, b)
    if a.top ~= b.top then return a.top > b.top end
    if a.held ~= b.held then return a.held end
    if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
    if a.cost ~= b.cost then return a.cost < b.cost end
    return a.recipe < b.recipe
end

-- The known recipe most likely to give a point, as one step, or nil.
local function maybeStep(input)
    local best
    local colours = type(input.colours) == "table" and input.colours or {}
    for name, r in pairs(type(input.book) == "table" and input.book or {}) do
        local top = type(r) == "table" and r.profession == input.prof and r.partial ~= true
            and type(r.mats) == "table" and next(r.mats) ~= nil and lastPoint(colours[name]) or nil
        if top then
            local c = { recipe = name, entry = r, top = top, held = held(input, r.mats), cost = cost(input, r.mats) }
            if not best or likelier(c, best) then best = c end
        end
    end
    if not best then return nil end
    return { kind = "maybe_craft", recipe = best.recipe, item = best.entry.makes, count = 1,
        station = input.station, text = string.format(P.MAYBE, best.recipe, reading(input)) }
end

-- The step that reads the window's recipe colours.
local function openStep(input)
    return { kind = "open_window", prof = input.prof, text = string.format(P.OPEN_WINDOW, input.prof) }
end

local function sourced(input)
    return type(ns.ProfSources) == "table" and (input.nodes ~= nil or input.vendorPrice ~= nil)
end

-- Was any recipe colour of this profession read?
local function coloursRead(input)
    if type(input.colours) ~= "table" then return false end
    for name, r in pairs(type(input.book) == "table" and input.book or {}) do
        if type(r) == "table" and r.profession == input.prof and type(input.colours[name]) == "table" then
            return true
        end
    end
    return false
end

-- A short-materials plan whose craft cannot follow yet: per short
-- material, the source seen for it (the auction house too, lead section
-- 407 item 1), else a step to find it. nil when
-- nothing is short.
local function materialSteps(input, c)
    local n = math.max(1, limit(input, c))
    local steps = {}
    for _, item in ipairs(sortedKeys(c.entry.mats)) do
        local short = c.entry.mats[item] * n - have(input, item)
        if short > 0 then
            local s = sourced(input) and ns.ProfSources.For(input, item, short) or nil
            if not s then
                local name = call(input.name, item)
                if type(name) ~= "string" or name == "" then name = string.format(P.FIND_UNNAMED, c.recipe) end
                s = { kind = "find_material", item = item, count = short, text = string.format(P.FIND, name) }
            end
            s.recipe = c.recipe
            steps[#steps + 1] = s
        end
    end
    if #steps == 0 then return nil end
    return steps
end

local function empty(why, input, about)
    if type(input) ~= "table" or type(input.prof) ~= "string" then return {}, why, P.SAY_NO_PROF end
    if why == "no reading" and gathers(input) then return {}, why, string.format(P.SAY_GATHER, input.prof) end
    if why == "no recipe" then
        local npc = get(trainerAt(input), "npc")
        if type(npc) == "string" and npc ~= "" then
            return {}, why, string.format(P.SAY_TRAINER, npc, input.prof)
        end
    end
    return {}, why, string.format(P.SAY[why], about or input.prof)
end

-- Queue item A2: the one step of a gathering profession with no craft to
-- make. target is the nearest node of its kind seen on the map the player
-- is on, or nil.
local function gatherStep(input)
    local g = gathers(input)
    local here, best, bestD = input.here, nil, nil
    if type(g.kind) == "string" and type(here) == "table" and here.map ~= nil and type(input.nodes) == "table" then
        for _, n in ipairs(input.nodes) do
            if type(n) == "table" and n.kind == g.kind and n.map == here.map
                and type(n.x) == "number" and type(n.y) == "number" then
                local d = (n.x - (here.x or 0)) ^ 2 + (n.y - (here.y or 0)) ^ 2
                if not best or d < bestD then best, bestD = n, d end
            end
        end
    end
    local line, step = g.text, { kind = "gather_skill", gather = input.prof }
    if best then
        step.target = { map = best.map, x = best.x, y = best.y }
        if type(best.node) == "string" and best.node ~= "" then
            step.node = best.node
            line = string.format(P.GATHER_NEAR, line, best.node)
        end
    end
    step.text = string.format("%s (%s)", line, reading(input))
    return step
end

-- Section 388 (a), R1: the skill a sure craft reaches and the next recipe
-- that gives a point, on the craft step: "Blacksmithing 50 -> 56, then X".
local function thenLine(input, list, c, steps)
    local craft = steps[#steps]
    if c.chance ~= "sure" then return steps end
    craft.reach = input.skill + craft.count
    craft.thenText = string.format("%s %d -> %d", input.prof, input.skill, craft.reach)
    for _, other in ipairs(list) do
        if other.recipe ~= c.recipe then
            craft.after = other.recipe
            craft.thenText = craft.thenText .. ", then " .. other.recipe
            break
        end
    end
    return steps
end

function P.Plan(input)
    if not usable(input) then return empty("no reading", input) end
    if input.skill >= input.max then
        if input.max >= P.TOP then return empty("at the top", input) end
        return { tierStep(input) }
    end
    local list = P.Candidates(input)
    for _, c in ipairs(list) do
        local steps = craftSteps(input, c)
        if steps then return thenLine(input, list, c, steps) end
    end
    if gathers(input) then
        local tool = toolStep(input)
        if tool then return { tool, gatherStep(input) } end
        return { gatherStep(input) }
    end
    if #list > 0 and sourced(input) then
        local steps = sourcedSteps(input, list[1])
        if steps then return thenLine(input, list, list[1], steps) end
    end
    if #list > 0 then
        local steps = materialSteps(input, list[1])
        if steps then return steps end
        return empty("no materials", input, list[1].recipe)
    end
    if bookEmpty(input) then return { learnStep(input) or firstRecipeStep(input) } end
    if not coloursRead(input) then return { openStep(input) } end
    -- Lead section 419: a known recipe that gives a point is named before
    -- any trainer step; a trainer step only when none does.
    local known = pointRecipe(input)
    if known then return empty("known recipe", input, known) end
    local learn = learnStep(input)
    -- Lead section 422 item 1: a trainer step with no place never beats a
    -- vendor recipe whose place is known.
    if learn and learn.target then return { learn } end
    local buy = vendorStep(input)
    if buy then return { buy } end
    if learn then return { learn } end
    -- Review of section 405 item 4: every learned recipe outgrown and no
    -- trainer list of this profession seen: a trainer is the next step.
    if not trainerSeen(input) then
        local step = firstRecipeStep(input)
        step.outgrown = true
        return { step }
    end
    -- Lead section 418 item 5: the seen trainer has nothing new and no known
    -- recipe gives a point (section 419 above): the known recipe most likely
    -- to give one.
    if trainerDone(input) then
        local maybe = maybeStep(input)
        if maybe then return { maybe }, nil, P.SAY_KNOWN_ONLY end
    end
    local none = nothingStep(input)
    if none then return { none } end
    return empty("no recipe", input)
end

-- E-new-3, E-new-4 (lead section 1158) ------------------------------------
-- Compared with Flow b657e6e5 Modules/Crafting/SkillPlan.lua: the window's
-- colour per recipe (:350-362), the recipes that still give skill with the
-- cheapest materials first and unpriced last (CheapSkillUps :377-401), what
-- the bags make now with sure points first (MakeNowSkillUps :403-432); and
-- their rows, three a list (Modules/Crafting/CraftHint.lua :174-210). Flow
-- ranks by cost per expected point, from chances per colour (0.6 yellow,
-- 0.2 green) that have no recorded source; they are left out (section
-- 1158, rule 1). Here everything is the game's own reads: the colour the
-- recipe window showed at this skill (char learned.recipeColors) and the
-- prices this account saw (observed only, never an estimate). Orange gives
-- a point every craft (sure); yellow and green may (maybe). Nothing is
-- made: these are lines of text (no Make button).
--
--   list = P.SkillUps(input)   { { recipe, colour, sure, sureLeft, cost, unpriced } }
--     sureLeft (orange only): the crafts still orange, to the end of the
--     orange span (optimal.hi - skill + 1; lead section 1160 item 2)
--     the recipes of input.prof seen orange, yellow or green at
--     input.skill; by material cost (input.seenPrice), then sure first,
--     then name; a recipe with a material whose price was never seen is
--     unpriced (cost nil) and after every priced one.
--   list = P.MakeNow(input)    { { recipe, colour, count, sure, maybe } }
--     the same recipes the bags alone cover at least once: count crafts,
--     sure = the crafts still orange (at most sureLeft), maybe = the rest;
--     most sure points first, then most maybe points, then name.
--   lines = P.SkillUpLines(input)   the two lists, P.UPS_MAX rows each
P.COLOUR = { optimal = "orange", medium = "yellow", easy = "green" }
P.UPS_MAX = 3
P.UPS_WORD = "skillups"
P.UPS_HELP = "skillups [profession]: the recipes that still give skill, cheapest first, and what your bags make now"
P.UPS_HEAD = "%s at %d, recipes that still give skill, cheapest first:"
P.UPS_ROW = "%s (%s, %s): %s"
P.UPS_LINE = "  %d. %s"
P.UPS_SURE = "a sure point"
P.UPS_SURE_LAST = "a sure point, the last at orange"
P.UPS_MAYBE = "maybe a point"
P.UPS_COST = "%s of materials a craft"
P.UNPRICED = "a material's price not seen yet"
P.NOW_HEAD = "From your bags now:"
P.NOW_SURE = "%s (%s): make %d, %d sure point%s"
P.NOW_MAYBE = "%s (%s): make %d, up to %d points, maybe fewer"
P.NOW_MAYBE_ONE = "%s (%s): make 1, maybe 1 point"
P.NOW_MIXED = "%s (%s): make %d, %d sure point%s, then up to %d maybe"
-- E-56 (lead section 1159): the fold-out's two lists, our own words.
P.CHEAP_TITLE = "Cheapest skill points"
P.CHEAP_NOTE = "Material cost from prices you saw. Orange always gives a point; yellow and green may."
P.NOW_TITLE = "Make now from your bags"
P.NOW_NOTE = "Orange gives a point every craft; yellow and green may give none."
P.UPS_NONE = "%s at %d: no recipe seen giving skill yet; open its window once"
P.UPS_NONE_READ = "%s: no skill read yet; open its window once"
P.UPS_NOT_HELD = "%s is not one of your professions; yours: %s"
P.UPS_NONE_HELD = "%s is not one of your professions; none is read yet, open a profession window once"

-- The colour a recipe was seen at this skill: orange, then yellow, then
-- green, and that colour's span; nil for grey or never seen at this skill.
local function shownAt(spans, skill)
    if type(spans) ~= "table" then return nil end
    for _, d in ipairs({ "optimal", "medium", "easy" }) do
        local s = spans[d]
        if type(s) == "table" and type(s.lo) == "number" and type(s.hi) == "number"
            and skill >= s.lo and skill <= s.hi then
            return d, s
        end
    end
    return nil
end

local function seenCost(input, mats)
    local total = 0
    for item, per in pairs(mats) do
        local p = call(input.seenPrice, item)
        if type(p) ~= "number" or p < 0 then return nil end
        total = total + p * per
    end
    return total
end

-- The recipes seen giving skill now, before sorting.
local function givers(input)
    local out = {}
    if type(input) ~= "table" or type(input.prof) ~= "string" or not whole(input.skill)
        or type(input.book) ~= "table" or type(input.colours) ~= "table" then
        return out
    end
    for name, r in pairs(input.book) do
        if type(r) == "table" and r.profession == input.prof and r.partial ~= true
            and type(r.mats) == "table" and next(r.mats) ~= nil then
            local d, span = shownAt(input.colours[name], input.skill)
            if d then
                local g = { recipe = name, colour = d, sure = d == "optimal", mats = r.mats }
                -- Lead section 1160 item 2: orange only to the end of its span.
                if g.sure then g.sureLeft = math.floor(span.hi) - input.skill + 1 end
                out[#out + 1] = g
            end
        end
    end
    return out
end

function P.SkillUps(input)
    local out = givers(input)
    for _, g in ipairs(out) do
        g.cost = seenCost(input, g.mats)
        if g.cost == nil then g.unpriced = true end
        g.mats = nil
    end
    table.sort(out, function(a, b)
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost ~= nil and a.cost ~= b.cost then return a.cost < b.cost end
        if a.sure ~= b.sure then return a.sure end
        return a.recipe < b.recipe
    end)
    return out
end

function P.MakeNow(input)
    local out = {}
    for _, g in ipairs(givers(input)) do
        local n
        for item, per in pairs(g.mats) do
            local can = 0
            if whole(per) and per > 0 then can = math.floor(count(input.bags, item) / per) end
            if n == nil or can < n then n = can end
        end
        if n ~= nil and n > 0 then
            local sure = 0
            if g.sure then sure = math.min(n, g.sureLeft) end
            local maybe = n - sure
            out[#out + 1] = { recipe = g.recipe, colour = g.colour, count = n, sure = sure, maybe = maybe }
        end
    end
    table.sort(out, function(a, b)
        if a.sure ~= b.sure then return a.sure > b.sure end
        if a.maybe ~= b.maybe then return a.maybe > b.maybe end
        return a.recipe < b.recipe
    end)
    return out
end

-- E-56, the data half (lead section 1159): the two lists shaped for a
-- fold-out Muse draws (Flow b657e6e5 Modules/Crafting/CraftHint.lua
-- :174-210, CheapRows and MakeNowRows: three rows each, a line and a
-- note). Plain data; no buy, no Make.
--   fold = P.FoldRows(input)   nil when input is not a table
--   fold = {
--     prof, skill
--     cheapTitle, cheapNote, nowTitle, nowNote   the words over each list
--     cheap = { { recipe, colour, colourWord, sure, sureLeft, cost,
--                 costText, unpriced, text } }   P.SkillUps' first P.UPS_MAX
--     now   = { { recipe, colour, colourWord, count, sure, maybe, text } }
--                                      P.MakeNow's first P.UPS_MAX
--   }
--   colour is the window's ("optimal", "medium", "easy"), colourWord its
--   name ("orange" ...); cost and costText are nil when unpriced.
function P.FoldRows(input)
    if type(input) ~= "table" then return nil end
    local fold = { prof = input.prof, cheapTitle = P.CHEAP_TITLE, cheapNote = P.CHEAP_NOTE,
        nowTitle = P.NOW_TITLE, nowNote = P.NOW_NOTE, cheap = {}, now = {} }
    if whole(input.skill) then fold.skill = input.skill end
    for i, r in ipairs(P.SkillUps(input)) do
        if i > P.UPS_MAX then break end
        local word = P.COLOUR[r.colour]
        local how = P.UPS_MAYBE
        if r.sure then how = P.UPS_SURE end
        if r.sure and r.sureLeft == 1 then how = P.UPS_SURE_LAST end
        local costText = nil
        if r.cost ~= nil and ns.Prices then costText = ns.Prices.Coin(r.cost) end
        local price = P.UNPRICED
        if costText ~= nil then price = P.UPS_COST:format(costText) end
        fold.cheap[#fold.cheap + 1] = { recipe = r.recipe, colour = r.colour, colourWord = word, sure = r.sure,
            sureLeft = r.sureLeft, cost = r.cost, costText = costText, unpriced = r.unpriced,
            text = P.UPS_ROW:format(r.recipe, word, how, price) }
    end
    for i, r in ipairs(P.MakeNow(input)) do
        if i > P.UPS_MAX then break end
        local word = P.COLOUR[r.colour]
        local s = "s"
        if r.sure == 1 then s = "" end
        local text
        if r.sure > 0 and r.maybe > 0 then
            text = P.NOW_MIXED:format(r.recipe, word, r.count, r.sure, s, r.maybe)
        elseif r.sure > 0 then
            text = P.NOW_SURE:format(r.recipe, word, r.count, r.sure, s)
        elseif r.count == 1 then
            text = P.NOW_MAYBE_ONE:format(r.recipe, word)
        else
            text = P.NOW_MAYBE:format(r.recipe, word, r.count, r.maybe)
        end
        fold.now[#fold.now + 1] = { recipe = r.recipe, colour = r.colour, colourWord = word, count = r.count,
            sure = r.sure, maybe = r.maybe, text = text }
    end
    return fold
end

-- The skillups word's lines: the fold-out's rows, numbered.
function P.SkillUpLines(input)
    local prof = tostring(get(input, "prof"))
    if not whole(get(input, "skill")) then return { P.UPS_NONE_READ:format(prof) } end
    local fold = P.FoldRows(input)
    if #fold.cheap == 0 then return { P.UPS_NONE:format(prof, input.skill) } end
    local lines = { P.UPS_HEAD:format(prof, input.skill) }
    for i, r in ipairs(fold.cheap) do lines[#lines + 1] = P.UPS_LINE:format(i, r.text) end
    if #fold.now > 0 then lines[#lines + 1] = P.NOW_HEAD end
    for i, r in ipairs(fold.now) do lines[#lines + 1] = P.UPS_LINE:format(i, r.text) end
    return lines
end

-- Live reads -------------------------------------------------------------

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, v = pcall(client[name], ...)
    if not ok then return nil end
    return v
end

local function saved(store, scope, path)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local ok, v = pcall(store.get, store, scope, path)
    if not ok then return nil end
    return v
end

-- The nearest seen station on this map that serves the craft, or nil.
local function stationTarget(stations, kind, pos)
    local spots = get(get(ns.Nav, "PROF_STATION_SPOTS"), kind)
    if type(spots) ~= "table" then spots = { [kind] = true } end
    if type(stations) ~= "table" or type(pos) ~= "table" or pos.map == nil then return nil end
    local best, bestD
    for _, s in ipairs(stations) do
        if type(s) == "table" and spots[s.kind] == true and s.map == pos.map
            and type(s.x) == "number" and type(s.y) == "number" then
            local d = (s.x - (pos.x or 0)) ^ 2 + (s.y - (pos.y or 0)) ^ 2
            if not best or d < bestD then best, bestD = s, d end
        end
    end
    if not best then return nil end
    return { map = best.map, x = best.x, y = best.y }
end

-- Lead section 414 (a): the saved readings, each with the skill the game's
-- own skill line has now when that is at or past the saved one. A reading
-- is saved when the profession window is seen; the skill line moves with
-- every point, window or no window. Only professions with a saved reading;
-- a new table, the saved one is not written.
function P.Readings(client, readings)
    if type(readings) ~= "table" then return readings end
    local lines = ask(client, "skillRanks")
    if type(lines) ~= "table" then return readings end
    local out = {}
    for prof, r in pairs(readings) do
        out[prof] = r
        local line = lines[prof]
        if type(r) == "table" and whole(r.skill) and whole(r.max) and type(line) == "table"
            and whole(line.rank) and whole(line.max) and line.rank <= line.max
            and line.rank >= r.skill and line.max >= r.max
            and (line.rank ~= r.skill or line.max ~= r.max) then
            local live = {}
            for k, v in pairs(r) do live[k] = v end
            live.skill, live.max = line.rank, line.max
            out[prof] = live
        end
    end
    return out
end

-- The stations seen: the key's own and where a craft succeeded
-- (Items/CraftSpots.lua).
-- Is a place on map reachable without leaving the player's continent? The
-- player's own map always is; another map only when contOf names the same
-- continent for both.
function P.OnContinent(map, pos, contOf)
    if type(pos) ~= "table" or pos.map == nil or map == nil then return false end
    if map == pos.map then return true end
    local ok1, mine = pcall(call, contOf, pos.map)
    if not ok1 or mine == nil then return false end
    local ok2, theirs = pcall(call, contOf, map)
    return ok2 and theirs == mine
end

-- The vendor to try for a buy with no vendor seen selling the item, out of
-- the vendors this character has seen (Nav/ServiceSeen.lua): the nearest
-- seen selling trade goods, the player's own map first, then the rest of
-- the continent. nil when none.
--   -> { name, map, x, y }
function P.TradeVendor(places, pos, contOf)
    if type(places) ~= "table" or type(pos) ~= "table" or pos.map == nil then return nil end
    local keys = {}
    for k in pairs(places) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local best, bestRank, bestD
    for _, k in ipairs(keys) do
        local e = places[k]
        if type(e) == "table" and e.trade == true and type(e.kinds) == "table" and e.kinds.vendor == true
            and type(e.name) == "string" and e.name ~= ""
            and type(e.x) == "number" and type(e.y) == "number" and P.OnContinent(e.map, pos, contOf) then
            local same = e.map == pos.map
            local rank = same and 0 or 1
            local d = same and ((e.x - (pos.x or 0)) ^ 2 + (e.y - (pos.y or 0)) ^ 2) or 0
            if not best or rank < bestRank or (rank == bestRank and d < bestD) then
                best, bestRank, bestD = { name = e.name, map = e.map, x = e.x, y = e.y }, rank, d
            end
        end
    end
    return best
end

local function stationsSeen(store)
    local CS = ns.CraftSpots
    if type(CS) == "table" and type(CS.All) == "function" then return CS.All(store) end
    return saved(store, "account", "learned.keyStations")
end

function P.Input(client, store, prof, nodeSource)
    local readings = P.Readings(client, saved(store, "char", "learned.facts.profSkill"))
    local r = get(readings, prof)
    -- Queue item A2: a profession with no window (Herbalism, Skinning) never
    -- saves a reading, so its skill is read from the skill lines.
    if type(r) ~= "table" then
        local line = get(ask(client, "skillRanks"), prof)
        if type(line) == "table" then r = { skill = line.rank, max = line.max } end
    end
    local keyOf = ns.Items and ns.Items.Key or function(v) return v end
    local bags = call(get(ns.HaveTip, "Counts"), ask(client, "bagItems"), keyOf)
    local bankCounts = saved(store, "char", "learned.bankCounts")
    local bank = get(bankCounts, "counts")
    local bankAt = get(bankCounts, "at")
    if type(bankAt) ~= "number" then bankAt = nil end
    if type(bank) ~= "table" then bank = {} end
    local prices = saved(store, "account", "learned.prices")
    local kind = get(get(ns.Nav, "PROF_STATION"), prof)
    local pos = ask(client, "position")
    -- Queue item A5: who was seen selling what (Items/VendorWares.lua).
    local wares = saved(store, "char", get(ns.VendorWares, "PATH") or "learned.vendorWares")
    local function contOf(map) return ask(client, "mapCont", map) end
    local stations = stationsSeen(store)
    local target
    if kind then target = stationTarget(stations, kind, pos) end
    -- Lead section 406 item 3: recipe facts through one interface (seen in
    -- game, then the shipped table); seen only when it is not loaded.
    local facts
    if ns.RecipeFacts then facts = ns.RecipeFacts.Read(store) end
    if type(facts) ~= "table" then
        facts = { book = saved(store, "char", "learned.facts.recipeBook"),
            trainerLists = saved(store, "char", "learned.trainerLists") }
    end
    local smeltTarget = stationTarget(stations, P.SMELT_STATION, pos)
    local nodes
    if type(nodeSource) == "table" and type(nodeSource.Nodes) == "function" then
        local ok, list = pcall(nodeSource.Nodes)
        if ok and type(list) == "table" then
            nodes = {}
            for _, n in ipairs(list) do
                if type(n) == "table" then
                    -- Nodes() gives the current map's nodes, without a map.
                    local map = n.map
                    if map == nil then map = get(pos, "map") end
                    nodes[#nodes + 1] = { kind = n.kind, node = n.node, x = n.x, y = n.y, map = map }
                end
            end
        end
    end
    return {
        prof = prof,
        here = pos,
        nodes = nodes or {},
        vendorPrice = function(item)
            if type(prices) ~= "table" or not ns.Prices then return nil end
            local p = ns.Prices.Get(prices, item, "vendor")
            if type(p) == "table" and type(p.value) == "number" then return p.value end
            return nil
        end,
        vendorOf = function(item)
            -- Only the vendors on the player's continent count.
            local all = get(wares, item)
            if type(all) ~= "table" then return nil end
            local near = {}
            for npc, e in pairs(all) do
                if P.OnContinent(get(e, "map"), pos, contOf) then near[npc] = e end
            end
            return call(get(ns.VendorWares, "Of"), { [item] = near }, item, pos)
        end,
        tradeVendor = function()
            -- A2-27: this character's places and the account's of its faction.
            local places
            local SS = ns.ServiceSeen
            if type(SS) == "table" and type(SS.Places) == "function" then
                places = SS.Places(store, ask(client, "faction"))
            else
                places = saved(store, "char", "learned.places.services")
            end
            return P.TradeVendor(places, pos, contOf)
        end,
        skill = get(r, "skill"),
        max = get(r, "max"),
        book = facts.book,
        colours = saved(store, "char", "learned.recipeColors"),
        bags = bags or {},
        bank = bank,
        bankAt = bankAt,
        price = function(item)
            if type(prices) ~= "table" or not ns.Prices then return nil end
            for _, k in ipairs({ "auction", "vendor" }) do
                local p = ns.Prices.Get(prices, item, k)
                if type(p) == "table" and type(p.value) == "number" then return p.value end
            end
            return nil
        end,
        -- E-new-3: a price this account saw (observed), never an estimate.
        seenPrice = function(item)
            if type(prices) ~= "table" or not ns.Prices then return nil end
            for _, k in ipairs({ "auction", "vendor" }) do
                local p = ns.Prices.Get(prices, item, k)
                if type(p) == "table" and p.basis == ns.Prices.OBSERVED and type(p.value) == "number" then
                    return p.value
                end
            end
            return nil
        end,
        vendorItems = function()
            local out = {}
            for key in pairs(type(get(prices, "vendor")) == "table" and prices.vendor or {}) do out[#out + 1] = key end
            return out
        end,
        name = function(item)
            local info = ask(client, "itemInfo", item)
            return get(info, "name")
        end,
        trainerLists = facts.trainerLists,
        -- Lead section 422 item 1: recipes seen at vendors (Items/VendorRecipes.lua).
        vendorRecipes = ns.VendorRecipes and ns.VendorRecipes.Rows(store) or nil,
        npcs = saved(store, "account", "learned.places.npcs"),
        contOf = contOf,
        station = kind,
        stationTarget = target,
        smeltTarget = smeltTarget,
        looks = true,
        atStation = false,
    }
end

-- Lead section 416 item 3: every item the plan's steps name as a material
-- is kept off the sell list (DISPATCH 382: it goes to the auction house,
-- never to a vendor). The step kinds whose item is a material; a craft's
-- material lines (mats, with the ore of a smelt) and a smelt's ore (from)
-- count too. A craft's own item is what it makes, not a material.
P.MATERIAL_KINDS = { take_bank = true, make_part = true, gather = true, buy_vendor = true, buy_auction = true }

-- steps -> out[item] = { { prof, what = the recipe }, ... }, as
-- Disposition's context.materials takes it. out is added to when given.
function P.StepMaterials(prof, steps, out)
    out = type(out) == "table" and out or {}
    if type(prof) ~= "string" or prof == "" then return out end
    -- need: how many a craft line uses (lead section 418 item 4 (b)),
    -- summed per profession; nil from a step that is not a craft line.
    local function add(item, recipe, need)
        if item == nil then return end
        local uses = out[item]
        if type(uses) ~= "table" then uses = {} out[item] = uses end
        local use
        for _, u in ipairs(uses) do
            if u.prof == prof then use = u end
        end
        if use == nil then
            use = { prof = prof, what = type(recipe) == "string" and recipe ~= "" and recipe or nil }
            uses[#uses + 1] = use
        end
        if type(need) == "number" and need >= 0 then use.need = (use.need or 0) + need end
    end
    for _, s in ipairs(type(steps) == "table" and steps or {}) do
        if type(s) == "table" then
            if P.MATERIAL_KINDS[s.kind] then add(s.item, s.recipe) end
            if type(s.from) == "table" then add(s.from.item, s.recipe) end
            if s.kind == "craft" and type(s.mats) == "table" then
                for _, m in ipairs(s.mats) do
                    if type(m) == "table" then
                        add(m.item, s.recipe, m.need)
                        add(m.ore, s.recipe, m.oreCount)
                    end
                end
            end
        end
    end
    return out
end

-- The materials every profession's plan names, read from the client and
-- the store: the professions are the saved skill readings and
-- client.professions(). nil when no store is given (nothing saved: no plan).
-- The professions the player has: the saved skill readings and
-- client.professions(), sorted.
local function profsHeld(client, store)
    local profs, seen = {}, {}
    local function addProf(name)
        if type(name) == "string" and name ~= "" and not seen[name] then
            seen[name] = true
            profs[#profs + 1] = name
        end
    end
    local readings, known = saved(store, "char", "learned.facts.profSkill"), ask(client, "professions")
    for name in pairs(type(readings) == "table" and readings or {}) do addProf(name) end
    for name in pairs(type(known) == "table" and known or {}) do addProf(name) end
    table.sort(profs)
    return profs
end

function P.Materials(client, store)
    if type(store) ~= "table" or type(store.get) ~= "function" then return nil end
    local profs = profsHeld(client, store)
    local out = {}
    for _, prof in ipairs(profs) do
        local ok, steps = pcall(function() return P.Plan(P.Input(client, store, prof)) end)
        if ok then P.StepMaterials(prof, steps, out) end
    end
    return out
end

-- Lead section 418 item 4 (a): the gathered goods of a profession the
-- player has are kept though no step names them, known by the client's
-- item class and subclass (Trade Goods 7: Cloth 5, Leather 6, Metal &
-- Stone 7, Meat 8, Herb 9), never by an item list. { [subclass] =
-- { { prof, word }, ... } }; word is what the kept row says.
P.TRADE_GOODS = 7
P.GATHERED = {
    [5] = { { prof = "Tailoring", word = "cloth" }, { prof = "First Aid", word = "cloth" } },
    [6] = { { prof = "Skinning", word = "skins" } },
    [7] = { { prof = "Mining", word = "ore" } },
    [8] = { { prof = "Fishing", word = "fish" } },
    [9] = { { prof = "Herbalism", word = "herbs" } },
}

-- Adds to out (as P.Materials gives it) the bag items that are gathered
-- goods of a profession the player has and that no step of it names; such
-- a use needs none (need 0), so all of it is spare. -> out
function P.Gathered(client, store, stacks, out)
    out = type(out) == "table" and out or {}
    if type(stacks) ~= "table" or type(client) ~= "table" or type(client.itemInfo) ~= "function" then return out end
    local held = {}
    for _, prof in ipairs(profsHeld(client, store)) do held[prof] = true end
    for _, st in ipairs(stacks) do
        local key = type(st) == "table" and ns.Items.Key(st.item) or nil
        local info = key ~= nil and ask(client, "itemInfo", st.item) or nil
        local kinds = type(info) == "table" and info.classID == P.TRADE_GOODS and P.GATHERED[info.subclassID] or nil
        for _, g in ipairs(kinds or {}) do
            if held[g.prof] then
                local uses = out[key]
                if type(uses) ~= "table" then uses = {} out[key] = uses end
                local named = false
                for _, u in ipairs(uses) do
                    if u.prof == g.prof then named = true end
                end
                if not named then uses[#uses + 1] = { prof = g.prof, what = g.word, need = 0 } end
            end
        end
    end
    return out
end

function P.Declare(k, diag)
    local api = {}
    local ctx
    function api.plan(prof)
        if not ctx then return {}, "no reading", P.SAY_NO_PROF end
        local source
        if type(ctx.use) == "function" then
            local ok, s = pcall(ctx.use, P.NODE_SOURCE)
            if ok then source = s end
        end
        return P.Plan(P.Input(ctx.client, ctx.store, prof, source))
    end

    -- E-56: the fold-out rows of one profession, read live (P.FoldRows).
    function api.foldRows(prof)
        if not ctx or type(prof) ~= "string" then return nil end
        local ok, fold = pcall(function() return P.FoldRows(P.Input(ctx.client, ctx.store, prof)) end)
        if ok then return fold end
        return nil
    end

    -- E-new-3, E-new-4: the skillups word. A profession named (any case)
    -- among the ones held, or every one held.
    function api.skillUps(rest)
        if not ctx then return {} end
        local mine = profsHeld(ctx.client, ctx.store)
        local want = tostring(rest or ""):match("^%s*(.-)%s*$")
        local profs
        if want == "" then
            profs = mine
        else
            profs = {}
            for _, p in ipairs(mine) do
                if p:lower() == want:lower() then profs[#profs + 1] = p end
            end
            -- Lead section 1160 item 3: not one you have; name yours.
            if #profs == 0 then
                if #mine == 0 then return { P.UPS_NONE_HELD:format(want) } end
                return { P.UPS_NOT_HELD:format(want, table.concat(mine, ", ")) }
            end
        end
        local lines = {}
        for _, p in ipairs(profs) do
            for _, line in ipairs(P.SkillUpLines(P.Input(ctx.client, ctx.store, p))) do lines[#lines + 1] = line end
        end
        return lines
    end
    k:Module({
        name = P.NAME,
        needs = { "client", "store" },
        provides = { Plan = api.plan, FoldRows = api.foldRows },
        start = function(c) ctx = c end,
        stop = function() ctx = nil end,
    })
    if type(diag) == "table" and type(diag.commands) == "table" then
        diag.commands[P.UPS_WORD] = function(rest)
            if not ctx then return end
            local idt = k.id or ns.id
            for _, line in ipairs(api.skillUps(rest)) do
                -- The head lines carry the title; the rows under them are indented.
                if line:sub(1, 2) == "  " then
                    ctx.client.print(line)
                else
                    ctx.client.print(idt.title .. ": " .. line)
                end
            end
        end
        if type(diag.help) == "table" then diag.help[P.UPS_WORD] = P.UPS_HELP end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.profPlan = P.Declare(ns, ns.diag)
