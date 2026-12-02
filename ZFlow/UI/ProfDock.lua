local _, ns = ...

-- Profession panel (lead section 387): ONE compact panel that hangs under
-- the game's own profession window, shown when that window opens and hidden
-- when it closes. It says what to do next for a skill point, in plain
-- words, and lists the cheapest of the player's own recipes that still give
-- a point, each with what is missing.
--
-- LOOK ONLY. Nothing here crafts, buys, takes from the bank, trains or
-- clicks anything: every part is a line of text with a picture, and no part
-- carries a click.
--
-- A planner's reader, not a ladder table (section 379): every line comes
-- from Items/ProfPlan.lua (Plan and Candidates) and Items/ProfSources.lua,
-- read from what this character saved. A recipe is listed only when it is
-- in the saved recipe book, which holds learned recipes only, and never
-- when the open window says it is not learned: a recipe the player does not
-- know shows up as "Learn ... from the trainer" in the next step, never as
-- something to make.
--
--   ProfDock.StepText(step, input) -> text, sub        pure
--   ProfDock.Next(steps, why, say, input, list) -> { text, sub, icon, item,
--     count, kind, empty = true when it is a reason, not a step }   pure
--   ProfDock.Rows(input, opts) -> rows                 pure
--     opts.known   { [recipe] = false } for recipes the open window says
--                  are not learned
--     opts.limit   how many rows (ProfDock.ROWS)
--     opts.info(item) -> { name, quality }; opts.icon(recipe, entry) -> icon
--     row = { recipe, name, quality, icon, item, chance, cost, ready,
--             count, sure, maybe,
--             missing = { { item, name, count, bank, from } }, tooltip }
--     F7 (lead section 1163): count is how many the bags alone make now;
--     sure = the crafts still orange among those (min(count, optimal.hi -
--     skill + 1)), maybe the rest; a row that cannot be made now has sure
--     0. F7 r2 (lead section 1165): group is "now" (the bags make it),
--     "bank" (one bank trip makes it; bankCount crafts) or "needs"; the
--     rows come in that order. Inside a group: sure before maybe, then
--     most makes ("now", "bank") or fewest missing materials ("needs":
--     fewest kinds, then fewest items), then a known price (only when
--     both rows have one), then the planner's order. The limit cuts the
--     whole list.
--   ProfDock.View(model) -> a kit window spec          pure
--     model = { prof, skill, max, next, rows, todo, pick, width, height }
--     skill/max (when read) stand at the top as a line and a bar;
--     todo is ProfDock.Todo's rows, under "Still to do".
--   ProfDock.Todo(cardPrompts, learnPrompts, prof) -> rows   pure
--   ProfDock.Dock(rect, screenW, screenH, height) -> point, width | nil
--
-- FLOW-PARITY E-53 (lead section 1115; Flow Modules/Crafting/CraftHint.lua
-- b657e6e5:497-530), in our own words, look only (no Make button):
--   ProfDock.MakeNow(step, input) -> n | "some" | nil   pure: for a "make"
--     step, how many of the item the bags make now: the crafts read off one
--     plan (Items/CraftHint.lua MakeNow, so it agrees with the rows) times
--     the recipe's yield; "some" when the yield is not read (Twin's N1);
--     nil when the bags are not read, the recipe is not in the book, or the
--     step makes nothing
--   ProfDock.MakeNowLine(n) -> line | nil
--   ProfDock.Done(prof, skill, nextLabel) -> { text, sub } | nil
--   ProfDock.DoneFor(next, input, nextLabel) -> the done line when the plan
--     has nothing that gives a point ("no recipe") and the skill is read
--   model.makeNow and model.done stand under the next step as lines; the
--   next label is the route's step (Nav/TripRoute.lua), when there is one.
--   ProfDock.Declare(k) -> api
--
-- A free primary profession slot (queue item A3, G17/G18): while the panel
-- is up it also says which profession to learn and why, one line each, in
-- the panel itself; no window of its own. The advice is UI/ProfPick.lua's
-- (Advice, StepOf, Lines), read here and never changed; its setting and its
-- "not now" are honoured. Words only: nothing is trained.
--   ProfDock.Pick(advice, where) -> { { name, text, sub, icon, tooltip } }
--     advice  what ProfPick.Advice gave; where(name) -> a line saying
--             where it is taught, or nil
--
-- Not seen in game: where the panel stands under the profession window, its
-- width against that window, and whether every line fits.

ns.ProfDock = {}
local D = ns.ProfDock

D.NAME = "profDock"
D.SETTING = "prof.dock"
D.ID = "ProfDock"
-- %s here and in the reasons below: the add-on's own name (ns.id.title),
-- then the profession.
D.TITLE = "%s: %s"
D.TITLE_PLAIN = "%s: professions"
D.ROWS = 5
D.WIDTH, D.MIN_WIDTH, D.MAX_WIDTH = 384, 320, 480
-- The window's own title and edges, the "Next step" heading and its
-- card; then the list's heading; then each row of the list. A list
-- row carries a smaller line now, so it stands as tall as a
-- free-slot row (PICK_ROW).
D.BASE_HEIGHT, D.LIST_HEAD, D.ROW_HEIGHT = 166, 36, 40
D.GAP = 6
-- The game's profession window, classic then modern.
D.FRAMES = { "TradeSkillFrame", "ProfessionsFrame" }
D.DEFAULT_POINT = { "TOPLEFT", "TOPLEFT", 16, -560 }

D.HEAD_NEXT = "Next step"
-- E-53: the make-now line and the done lines, each D.LINE_HEIGHT tall.
D.LINE_HEIGHT = 24
D.MAKE_NOW = "Your bags make %d of these now"
D.MAKE_NONE = "Your bags make none of these yet"
-- Twin's N1 (lead section 1118): with the yield not read, no number.
D.SOME = "some"
D.MAKE_NOW_SOME = "Your bags make some of these now"
D.DONE = "Done for now: %s is %d"
D.DONE_NEXT = "Next: %s"
-- F7 (lead section 1163): the list in two parts, what the bags make now
-- (with the count) and what needs materials (with all that is missing).
D.HEAD_NOW = "You can make now"
D.HEAD_NEEDS = "Needs materials"
-- F7 r2: what one bank trip makes.
D.HEAD_BANK = "After a bank trip"
D.CAN_MAKE_BANK = "Can make %d after the bank"
D.BANK_NEED = "Take from your bank: %s"
D.CAN_MAKE = "Can make %d"
D.CHANCE_SOME = "%d sure skill points, then might give one"
D.ORANGE = "Orange recipe"
D.YELLOW = "Yellow recipe"
D.ORANGE_LATER = "Orange: a sure skill point once you have the materials."
D.YELLOW_LATER = "Yellow: might give a skill point once you have the materials."
D.HEAD_TODO = "Still to do"
-- The skill at the top: a line and the bar under it; the "Still to
-- do" section's heading and its wrapped lines.
D.SKILL_LINE, D.BAR = 28, 18
D.TODO_HEAD, D.TODO_ROW = 36, 40
-- Difficulty in words, on the row itself: orange and yellow are
-- never carried by colour alone.
D.CHANCE_SURE = "Sure skill point"
D.CHANCE_MIGHT = "Might give a skill point"
D.READY = "Ready"
D.NEED = "Need %s"
D.UNNAMED = "of a material"

D.HEAD_PICK = "Free profession slot"
D.PICK_TEXT = "Learn %s"
D.PICK_HEAD, D.PICK_ROW = 36, 40
-- Why, in a few words, for the second line of each profession advised.
D.PICK_WHY = {
    Alchemy = "Potions from the herbs you gather",
    Blacksmithing = "Armour and weapons from ore",
    Enchanting = "Enchants from gear you do not need",
    Engineering = "Gadgets and bombs from ore and stone",
    Herbalism = "Gathers herbs as you level, to use or sell",
    Leatherworking = "Armour from the leather you skin",
    Mining = "Gathers ore as you level, to use or sell",
    Skinning = "Leather from the beasts you kill",
    Tailoring = "Bags and cloth gear from the cloth you loot",
}
D.PICK_ICON = {
    Alchemy = "Interface\\Icons\\Trade_Alchemy",
    Blacksmithing = "Interface\\Icons\\Trade_BlackSmithing",
    Enchanting = "Interface\\Icons\\Trade_Engraving",
    Engineering = "Interface\\Icons\\Trade_Engineering",
    Herbalism = "Interface\\Icons\\Trade_Herbalism",
    Leatherworking = "Interface\\Icons\\Trade_LeatherWorking",
    Mining = "Interface\\Icons\\Trade_Mining",
    Skinning = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    Tailoring = "Interface\\Icons\\Trade_Tailoring",
}
D.PICK_ICON_ANY = "Interface\\Icons\\INV_Misc_Book_09"

D.SMELT_PROF = "Mining"
D.ICON = {
    learn_recipe = "Interface\\Icons\\INV_Misc_Book_09",
    train_tier = "Interface\\Icons\\INV_Misc_Book_11",
    go_station = "Interface\\Icons\\INV_Misc_Map_01",
}

-- The reason shown when the plan is empty: what is wrong, then the one
-- thing to do about it, filled by fill() below: {addon} is the add-on's
-- name, {prof} the profession, {recipe} the recipe short of materials.
D.WHY = {
    ["no reading"] = { "{addon} has not read your {prof} skill yet.", "Close this window and open it again." },
    ["no colours"] = { "{addon} has not read these recipes yet.", "Close this window and open it again." },
    ["no materials"] = { "You lack the materials for {recipe}.", "The list below says what each recipe needs." },
    ["no recipe"] = { "None of your recipes gives a skill point now.",
        "Open a {prof} trainer once so {addon} can read what you can learn." },
}
D.WHY_NO_PROF = { "{addon} could not tell which profession this is.", "Close this window and open it again." }

D.FROM = {
    bank = "take it from your bank",
    smelt = "smelt it at a forge from the ore in your bags",
    gather = "gather it; a node is marked on this map",
    buy_vendor = "a vendor sells it",
    buy_auction = "buy it at the auction house",
}

local function title()
    local id = ns.id
    return type(id) == "table" and type(id.title) == "string" and id.title or "The add-on"
end

local function fill(line, prof, recipe)
    local slots = { addon = title(), prof = prof or "profession", recipe = recipe or prof or "that recipe" }
    return (line:gsub("{(%a+)}", function(key) return slots[key] end))
end

local function whole(n)
    return type(n) == "number" and n == n and n >= 1 and n < math.huge and n == math.floor(n)
end

local function text(v)
    return type(v) == "string" and v ~= ""
end

local function call(f, ...)
    if type(f) ~= "function" then return nil end
    local ok, a = pcall(f, ...)
    if ok then return a end
    return nil
end

local function count(t, item)
    local n = type(t) == "table" and t[item] or nil
    if type(n) == "number" and n == n and n > 0 and n < math.huge then return math.floor(n) end
    return 0
end

local function sortedKeys(t)
    local keys = {}
    for key in pairs(t) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        if type(a) == type(b) and (type(a) == "number" or type(a) == "string") then return a < b end
        return tostring(a) < tostring(b)
    end)
    return keys
end

local function article(word)
    if word:match("^[AEIOUaeiou]") then return "an " .. word end
    return "a " .. word
end

local function nameOf(input, item)
    local name = call(type(input) == "table" and input.name or nil, item)
    if text(name) then return name end
    return nil
end

local function counted(n, name)
    return string.format("%d %s", n, name or D.UNNAMED)
end

-- The next step in plain words, and the smaller line under it (or nil).
-- The planner's own line (step.text) is used only for a kind this file does
-- not know, so a step added later still reads as something.
function D.StepText(step, input)
    if type(step) ~= "table" then return nil end
    local kind, n = step.kind, whole(step.count) and step.count or nil
    local item = nameOf(input, step.item)
    local forRecipe = text(step.recipe) and ("For " .. step.recipe) or nil
    if kind == "learn_recipe" then
        local what = text(step.recipe) and step.recipe or "a new recipe"
        return "Learn " .. what .. " from the trainer", text(step.npc) and ("Trainer: " .. step.npc) or nil
    elseif kind == "train_tier" then
        local prof = type(input) == "table" and text(input.prof) and (input.prof .. " ") or ""
        return "Train the next " .. prof .. "rank at the trainer",
            text(step.npc) and ("Trainer: " .. step.npc) or "Your skill is at its cap until you do."
    elseif kind == "craft" then
        local smelts = type(input) == "table" and input.prof == D.SMELT_PROF
        local verb = smelts and "Smelt" or "Make"
        local sub = text(step.station) and ("At " .. article(step.station)) or nil
        if item and n then return verb .. " " .. counted(n, item), sub end
        local recipe = text(step.recipe) and step.recipe or "your recipe"
        local lead = recipe:sub(1, #verb + 1) == verb .. " " and recipe or (verb .. " " .. recipe)
        if n == nil then return lead, sub end
        if n == 1 then return lead .. " once", sub end
        return string.format("%s %d times", lead, n), sub
    elseif kind == "make_part" then
        local at = text(step.station) and (" at " .. article(step.station)) or ""
        return "Smelt " .. counted(n or 1, item) .. at, forRecipe
    elseif kind == "take_bank" then
        return "Take " .. counted(n or 1, item) .. " from the bank", forRecipe
    elseif kind == "use_recipe" then
        local what = "the recipe"
        if text(step.recipe) then what = step.recipe end
        return "Use " .. what .. " from your bags to learn it", nil
    elseif kind == "gather" then
        return "Gather " .. counted(n or 1, item), forRecipe
    elseif kind == "buy_vendor" then
        local who = text(step.npc) and step.npc or "a trade goods vendor"
        return "Buy " .. counted(n or 1, item) .. " from " .. who, forRecipe
    elseif kind == "buy_auction" then
        return "Buy " .. counted(n or 1, item) .. " at the auction house", forRecipe
    elseif kind == "go_station" then
        return "Go to " .. article(text(step.station) and step.station or "crafting station"), forRecipe
    end
    if text(step.text) then return step.text, forRecipe end
    return "Follow the next step in your plan", forRecipe
end

-- The "Next step" box: the plan's first step, or the reason there is none.
-- Never nil and never without text.
function D.Next(steps, why, _, input, list)
    local step = type(steps) == "table" and steps[1] or nil
    if type(step) == "table" then
        local line, sub = D.StepText(step, input)
        return { text = line, sub = sub, kind = step.kind, item = step.item,
            count = whole(step.count) and step.count or nil, recipe = step.recipe, icon = D.ICON[step.kind] }
    end
    local prof = type(input) == "table" and text(input.prof) and input.prof or nil
    if not prof then
        return { text = fill(D.WHY_NO_PROF[1]), sub = fill(D.WHY_NO_PROF[2]), empty = true, why = why }
    end
    local pair = D.WHY[why] or D.WHY["no reading"]
    local recipe
    if why == "no materials" and type(list) == "table" and type(list[1]) == "table" and text(list[1].recipe) then
        recipe = list[1].recipe
    end
    return { text = fill(pair[1], prof, recipe), sub = fill(pair[2], prof, recipe), empty = true,
        why = D.WHY[why] and why or "no reading" }
end

-- A known Mining smelt that makes this item from one ore the bags hold
-- enough of for one.
local function smelts(input, item)
    if type(input.book) ~= "table" then return false end
    for _, r in pairs(input.book) do
        if type(r) == "table" and r.profession == D.SMELT_PROF and r.makes == item and r.partial ~= true
            and type(r.mats) == "table" then
            local ore, per, n = nil, nil, 0
            for k, v in pairs(r.mats) do ore, per, n = k, v, n + 1 end
            if n == 1 and whole(per) and count(input.bags, ore) >= per then return true end
        end
    end
    return false
end

-- Where a short material comes from, as one of the D.FROM keys: the bank,
-- a smelt, then what ProfSources says (a node, a vendor, the auction house).
local function from(input, item, short)
    if count(input.bank, item) > 0 then return "bank" end
    if smelts(input, item) then return "smelt" end
    local S = ns.ProfSources
    local step = type(S) == "table" and call(S.For, input, item, short) or nil
    if type(step) == "table" and D.FROM[step.kind] then return step.kind end
    return "buy_auction"
end

local function costText(cost)
    local P = ns.Prices
    if type(P) ~= "table" or type(cost) ~= "number" then return nil end
    local said = call(P.Text, { value = math.floor(cost + 0.5), basis = P.ESTIMATED }, "auction")
    if text(said) then return said end
    return nil
end

-- Why this row is where it is and what it lacks, for the hover.
function D.Reason(row, rank)
    local lines = {}
    -- F7: "sure" only for what the bags make now.
    if not row.ready and row.chance == "sure" then
        lines[#lines + 1] = D.ORANGE_LATER
    elseif not row.ready then
        lines[#lines + 1] = D.YELLOW_LATER
    elseif row.sure > 0 then
        lines[#lines + 1] = "Sure skill point: this recipe is orange."
    else
        lines[#lines + 1] = "Might give a skill point: this recipe is yellow."
    end
    local cost = costText(row.cost)
    if cost then
        lines[#lines + 1] = "Materials for one: " .. cost .. "."
        if rank == 1 then lines[#lines + 1] = "The cheapest of your recipes that still give a point." end
    else
        lines[#lines + 1] = "No price seen for its materials yet, so it comes after the priced ones."
    end
    if row.ready then
        lines[#lines + 1] = string.format("Your bags make %d now.", row.count)
    else
        for _, m in ipairs(row.missing) do
            local where = D.FROM[m.from] or D.FROM.buy_auction
            if m.from == "bank" then where = string.format("%s (%d there)", where, m.bank) end
            lines[#lines + 1] = "Missing " .. counted(m.count, m.name) .. ": " .. where .. "."
        end
    end
    return table.concat(lines, "\n")
end

-- The cheapest recipes that still give a point, in the planner's order
-- (sure first, then cheapest, unpriced last, then by name), each with what
-- one craft lacks from the bags.
function D.Rows(input, opts)
    local out = {}
    local P = ns.ProfPlan
    if type(input) ~= "table" or type(P) ~= "table" then return out end
    if type(opts) ~= "table" then opts = {} end
    local known = type(opts.known) == "table" and opts.known or {}
    local limit = D.ROWS
    if whole(opts.limit) then limit = opts.limit end
    local list = call(P.Candidates, input)
    if type(list) ~= "table" then return out end
    local groups = { now = {}, bank = {}, needs = {} }
    for rank, c in ipairs(list) do
        local entry = type(c) == "table" and c.entry or nil
        -- "Learn the recipe first": never a recipe the window says is not
        -- learned, whatever an older save still holds.
        if type(entry) == "table" and type(entry.mats) == "table" and text(c.recipe) and known[c.recipe] ~= false then
            local info = call(opts.info, entry.makes)
            local row = { recipe = c.recipe, item = entry.makes, chance = c.chance, cost = c.cost, missing = {},
                name = type(info) == "table" and text(info.name) and info.name or c.recipe,
                quality = type(info) == "table" and info.quality or nil,
                icon = call(opts.icon, c.recipe, entry) }
            local n, withBank, short = nil, nil, 0
            for _, item in ipairs(sortedKeys(entry.mats)) do
                local per = 0
                if whole(entry.mats[item]) then per = entry.mats[item] end
                local held = count(input.bags, item)
                local lack = per - held
                if lack > 0 then
                    row.missing[#row.missing + 1] = { item = item, name = nameOf(input, item), count = lack,
                        bank = count(input.bank, item), from = from(input, item, lack) }
                    -- F7 r2: what even the bank leaves short, for "fewest missing".
                    short = short + math.max(0, lack - count(input.bank, item))
                end
                local can, canBank = 0, 0
                if per > 0 then
                    can = math.floor(held / per)
                    canBank = math.floor((held + count(input.bank, item)) / per)
                end
                if n == nil or can < n then n = can end
                if withBank == nil or canBank < withBank then withBank = canBank end
            end
            row.count = n or 0
            row.bankCount = withBank or 0
            row.short = short
            row.ready = #row.missing == 0 and row.count > 0
            -- F7: sure only while orange, and only for what can be made now.
            row.sure = 0
            if row.ready and c.chance == "sure" and not c.stale and type(c.span) == "table"
                and whole(c.span.hi) and whole(input.skill) then
                row.sure = math.max(0, math.min(row.count, c.span.hi - input.skill + 1))
            end
            row.maybe = row.count - row.sure
            row.rank = rank
            row.group = "needs"
            if row.ready then
                row.group = "now"
            elseif row.bankCount > 0 then
                row.group = "bank"
            end
            local g = groups[row.group]
            g[#g + 1] = row
        end
    end
    local function sureFirst(a, b)
        local sa, sb = a.chance == "sure", b.chance == "sure"
        if sa ~= sb then return sa end
        return nil
    end
    local function priceThenRank(a, b)
        if type(a.cost) == "number" and type(b.cost) == "number" and a.cost ~= b.cost then return a.cost < b.cost end
        return a.rank < b.rank
    end
    table.sort(groups.now, function(a, b)
        local s = sureFirst(a, b)
        if s ~= nil then return s end
        if a.count ~= b.count then return a.count > b.count end
        return priceThenRank(a, b)
    end)
    table.sort(groups.bank, function(a, b)
        local s = sureFirst(a, b)
        if s ~= nil then return s end
        if a.bankCount ~= b.bankCount then return a.bankCount > b.bankCount end
        return priceThenRank(a, b)
    end)
    table.sort(groups.needs, function(a, b)
        local s = sureFirst(a, b)
        if s ~= nil then return s end
        if #a.missing ~= #b.missing then return #a.missing < #b.missing end
        if a.short ~= b.short then return a.short < b.short end
        return priceThenRank(a, b)
    end)
    for _, part in ipairs({ groups.now, groups.bank, groups.needs }) do
        for _, row in ipairs(part) do
            if #out >= limit then break end
            -- The hover's "cheapest" is the planner's first, wherever it stands.
            row.tooltip = D.Reason(row, row.rank)
            out[#out + 1] = row
        end
    end
    return out
end

-- The item's name in the game's colour for its rarity; plain when the
-- rarity is not read.
local function coloured(name, quality)
    local Kit = ns.Kit
    local q = type(Kit) == "table" and call(Kit.Quality, quality) or nil
    if type(q) ~= "table" or q.known ~= true or not text(q.hex) then return name end
    return "|cff" .. q.hex .. name .. "|r"
end

-- F7: everything one craft lacks, never "+N more"; F7 r2: a bank row
-- says it is in the bank.
local function need(row)
    local parts = {}
    for _, m in ipairs(row.missing) do parts[#parts + 1] = counted(m.count, m.name) end
    if row.group == "bank" then return string.format(D.BANK_NEED, table.concat(parts, ", ")) end
    return string.format(D.NEED, table.concat(parts, ", "))
end

-- The lines for a free profession slot: one per profession advised, with
-- why in a few words; the whole advice and where it is taught on hover.
function D.Pick(advice, where)
    local out = {}
    if type(advice) ~= "table" or type(advice.wants) ~= "table" then return out end
    for _, name in ipairs(advice.wants) do
        if text(name) then
            local tip = text(advice.text) and advice.text or nil
            local at = type(where) == "function" and call(where, name) or nil
            if text(at) then tip = tip and (tip .. "\n" .. at) or at end
            out[#out + 1] = { name = name, text = string.format(D.PICK_TEXT, name),
                sub = D.PICK_WHY[name] or (text(at) and at) or nil,
                icon = D.PICK_ICON[name] or D.PICK_ICON_ANY, tooltip = tip }
        end
    end
    return out
end

-- "Still to do" (all-windows row 3): what ProfCard and ProfLearn
-- already work out, gathered into the panel. cardPrompts: ProfCard's
-- prompts ({ id, text }); only this profession's own is the panel's
-- business. learnPrompts: ProfLearn's ({ id, text }) — a recipe in
-- the bags is the character's, whichever profession it belongs to.
function D.Todo(cardPrompts, learnPrompts, prof)
    local out = {}
    if type(cardPrompts) == "table" and text(prof) then
        local PC = ns.ProfCard
        local prefix = "aps.prof."
        if type(PC) == "table" and text(PC.PREFIX) then prefix = PC.PREFIX end
        for _, p in ipairs(cardPrompts) do
            if type(p) == "table" and p.id == prefix .. prof and text(p.text) then
                out[#out + 1] = { text = p.text, icon = D.ICON.train_tier }
            end
        end
    end
    if type(learnPrompts) == "table" then
        for _, p in ipairs(learnPrompts) do
            if type(p) == "table" and text(p.text) then
                out[#out + 1] = { text = p.text, icon = D.ICON.learn_recipe }
            end
        end
    end
    return out
end

-- One predicate for the skill bar (§951): the profession named and
-- its skill and cap read. View draws by it and build() adds the
-- bar's room by it, so the two never disagree.
function D.HasSkill(prof, skill, max)
    if not text(prof) then return false end
    if not whole(skill) then return false end
    if not whole(max) then return false end
    return max > 0
end

-- E-53: how many crafts of a make step the bags cover now.
function D.MakeNow(step, input)
    if type(step) ~= "table" or step.kind ~= "craft" or not text(step.recipe) then return nil end
    if type(input) ~= "table" or type(input.book) ~= "table" or type(input.bags) ~= "table" then return nil end
    local e = input.book[step.recipe]
    if type(e) ~= "table" or e.makes == nil or type(e.mats) ~= "table" then return nil end
    local H = ns.CraftHint
    if type(H) ~= "table" or type(H.Build) ~= "function" then return nil end
    local times = 1
    if whole(step.count) then times = step.count end
    -- Twin's N1 (lead section 1118) and CH1 (lead section 1124): the yield as
    -- read, or nil all the way up. Asked for the items of `times` crafts;
    -- with no yield read the planner takes one each as the most, so the
    -- crafts it gives are those crafts, and the item count is "some".
    local yield = nil
    if whole(e.yield) then yield = e.yield end
    local context = {
        recipes = { [step.recipe] = { makes = e.makes, yield = yield, mats = e.mats } },
        snapshot = { bags = input.bags, bank = input.bank, bankKnown = type(input.bank) == "table" },
    }
    local count = times
    if yield ~= nil then count = times * yield end
    local ok, hint = pcall(H.Build, { recipe = step.recipe, count = count }, context)
    if not ok or type(hint) ~= "table" or hint.ok ~= true then return nil end
    local n = hint.makeNow
    if type(n) ~= "number" or n ~= n or n < 0 or n == math.huge then return nil end
    n = math.floor(n)
    if n == 0 then return 0 end
    if yield == nil then return D.SOME end
    return n * yield
end

function D.MakeNowLine(n)
    if n == D.SOME then return D.MAKE_NOW_SOME end
    if type(n) ~= "number" or n ~= n or n < 0 or n == math.huge then return nil end
    if n == 0 then return D.MAKE_NONE end
    return string.format(D.MAKE_NOW, math.floor(n))
end

function D.Done(prof, skill, nextLabel)
    if not text(prof) or not whole(skill) then return nil end
    local out = { text = string.format(D.DONE, prof, skill) }
    if text(nextLabel) then out.sub = string.format(D.DONE_NEXT, nextLabel) end
    return out
end

function D.DoneFor(nextStep, input, nextLabel)
    if type(nextStep) ~= "table" or nextStep.empty ~= true or nextStep.why ~= "no recipe" then return nil end
    if type(input) ~= "table" then return nil end
    return D.Done(input.prof, input.skill, nextLabel)
end

-- E-53: the lines under the next step, as { key, text }.
local function extraLines(model)
    local out = {}
    if type(model) ~= "table" then return out end
    local line = D.MakeNowLine(model.makeNow)
    if line then out[#out + 1] = { key = "makeNow", text = line } end
    if type(model.done) == "table" and text(model.done.text) then
        out[#out + 1] = { key = "done", text = model.done.text }
        if text(model.done.sub) then out[#out + 1] = { key = "doneNext", text = model.done.sub } end
    end
    return out
end

function D.Height(rows, pick, more)
    local n = type(rows) == "table" and #rows or 0
    local p = type(pick) == "table" and #pick or 0
    local h = D.BASE_HEIGHT
    -- E-53: the make-now and done lines under the next step.
    if type(more) == "table" and whole(more.lines) then h = h + more.lines * D.LINE_HEIGHT end
    if type(more) == "table" and more.bar then h = h + D.SKILL_LINE + D.BAR end
    -- F7: a heading for each part shown, and a needs line under each row
    -- that cannot be made now.
    if n > 0 then
        local ready, bank, later = 0, 0, 0
        for _, row in ipairs(rows) do
            if type(row) == "table" and row.ready then
                ready = ready + 1
            elseif type(row) == "table" and row.group == "bank" then
                bank = bank + 1
            else
                later = later + 1
            end
        end
        if ready > 0 then h = h + D.LIST_HEAD end
        if bank > 0 then h = h + D.LIST_HEAD + bank * D.LINE_HEIGHT end
        if later > 0 then h = h + D.LIST_HEAD + later * D.LINE_HEIGHT end
        h = h + n * D.ROW_HEIGHT
    end
    local todo = 0
    if type(more) == "table" and whole(more.todo) then todo = more.todo end
    if todo > 0 then h = h + D.TODO_HEAD + todo * D.TODO_ROW end
    if p > 0 then h = h + D.PICK_HEAD + p * D.PICK_ROW end
    return h
end

-- A cheapest row's smaller line: its difficulty in words (never
-- colour alone), and its cost in coins when a price is known.
local function rowSub(row)
    local said = D.CHANCE_MIGHT
    if not row.ready then
        -- F7: not made now: its colour stands at the right; here only the
        -- cost, never "sure".
        return costText(row.cost)
    elseif row.sure > 0 and row.maybe > 0 then
        said = string.format(D.CHANCE_SOME, row.sure)
    elseif row.sure > 0 then
        said = D.CHANCE_SURE
    end
    local cost = costText(row.cost)
    if cost then said = said .. " · " .. cost end
    return said
end

function D.View(model)
    if type(model) ~= "table" then model = {} end
    local nextStep = type(model.next) == "table" and model.next or D.Next(nil, nil, nil, nil)
    local rows = type(model.rows) == "table" and model.rows or {}
    local children = {}
    -- The profession and its skill at the top, as a bar that fills —
    -- only when the skill was read; the next step's reason covers the
    -- panel when it was not.
    local hasSkill = D.HasSkill(model.prof, model.skill, model.max)
    if hasSkill then
        local words = string.format("%d / %d", model.skill, model.max)
        local icon = D.PICK_ICON[model.prof]
        if icon == nil then icon = D.PICK_ICON_ANY end
        children[#children + 1] = { kind = "line", key = "skill", text = model.prof, icon = icon, right = words }
        children[#children + 1] = { kind = "bar", key = "skillBar", text = words,
            value = model.skill, max = model.max }
    end
    children[#children + 1] = { kind = "section", key = "nextHead", text = D.HEAD_NEXT }
    children[#children + 1] = { kind = "card", key = "next", text = nextStep.text, sub = nextStep.sub,
        icon = nextStep.icon, wrap = true }
    local extra = extraLines(model)
    for _, l in ipairs(extra) do
        children[#children + 1] = { kind = "line", key = l.key, text = l.text, wrap = true }
    end
    -- F7: "You can make now" (with the count), then "Needs materials" (each
    -- with a wrapped line of all it lacks). Rows keep one numbering.
    local nowShown, bankShown, needsShown = false, false, false
    for i, row in ipairs(rows) do
        if row.ready then
            if not nowShown then
                nowShown = true
                children[#children + 1] = { kind = "section", key = "nowHead", text = D.HEAD_NOW }
            end
            children[#children + 1] = { kind = "line", key = "row" .. i, text = coloured(row.name, row.quality),
                icon = row.icon, sub = rowSub(row), right = string.format(D.CAN_MAKE, row.count), tone = "good",
                tooltip = row.tooltip }
        else
            local right = D.YELLOW
            if row.chance == "sure" then right = D.ORANGE end
            if row.group == "bank" then
                -- F7 r2: one bank trip makes it.
                if not bankShown then
                    bankShown = true
                    children[#children + 1] = { kind = "section", key = "bankHead", text = D.HEAD_BANK }
                end
                right = string.format(D.CAN_MAKE_BANK, row.bankCount)
            elseif not needsShown then
                needsShown = true
                children[#children + 1] = { kind = "section", key = "needsHead", text = D.HEAD_NEEDS }
            end
            children[#children + 1] = { kind = "line", key = "row" .. i, text = coloured(row.name, row.quality),
                icon = row.icon, sub = rowSub(row), right = right, tone = "warn", tooltip = row.tooltip }
            children[#children + 1] = { kind = "line", key = "row" .. i .. "need", text = need(row), tone = "warn",
                wrap = true, tooltip = row.tooltip }
        end
    end
    local todo = {}
    if type(model.todo) == "table" then todo = model.todo end
    if #todo > 0 then
        children[#children + 1] = { kind = "section", key = "todoHead", text = D.HEAD_TODO }
        for i, row in ipairs(todo) do
            children[#children + 1] = { kind = "line", key = "todo" .. i, text = row.text, icon = row.icon,
                wrap = true }
        end
    end
    local pick = {}
    if type(model.pick) == "table" then pick = model.pick end
    if #pick > 0 then
        children[#children + 1] = { kind = "section", key = "pickHead", text = D.HEAD_PICK }
        for i, row in ipairs(pick) do
            children[#children + 1] = { kind = "line", key = "pick" .. i, text = row.text, sub = row.sub,
                icon = row.icon, tooltip = row.tooltip }
        end
    end
    local more = { bar = hasSkill, todo = #todo, lines = #extra }
    return {
        id = D.ID,
        title = text(model.prof) and string.format(D.TITLE, title(), model.prof)
            or string.format(D.TITLE_PLAIN, title()),
        width = model.width or D.WIDTH, height = model.height or D.Height(rows, pick, more),
        point = D.DEFAULT_POINT, escape = false,
        children = children,
    }
end

-- The same, for the plain panel: lines of text.
function D.Plain(model)
    local out = {}
    local nextStep = type(model) == "table" and type(model.next) == "table" and model.next or D.Next(nil, nil, nil, nil)
    if type(model) == "table" and whole(model.skill) and whole(model.max) and text(model.prof) then
        out[#out + 1] = { kind = "info", text = string.format("%s: %d / %d", model.prof, model.skill, model.max) }
    end
    out[#out + 1] = { kind = "info", text = D.HEAD_NEXT .. ": " .. nextStep.text }
    if text(nextStep.sub) then out[#out + 1] = { kind = "info", text = nextStep.sub } end
    for _, l in ipairs(extraLines(model)) do out[#out + 1] = { kind = "info", text = l.text } end
    for _, row in ipairs(type(model) == "table" and type(model.rows) == "table" and model.rows or {}) do
        local said = need(row)
        if row.ready then said = string.format(D.CAN_MAKE, row.count) end
        out[#out + 1] = { kind = "info", text = row.name .. ": " .. said }
    end
    local todoRows = {}
    if type(model) == "table" and type(model.todo) == "table" then todoRows = model.todo end
    for _, row in ipairs(todoRows) do
        out[#out + 1] = { kind = "info", text = D.HEAD_TODO .. ": " .. row.text }
    end
    for _, row in ipairs(type(model) == "table" and type(model.pick) == "table" and model.pick or {}) do
        out[#out + 1] = { kind = "info", text = D.HEAD_PICK .. ": " .. row.text
            .. (text(row.sub) and (". " .. row.sub) or "") }
    end
    return out
end

local function amount(v)
    return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Where the panel stands against the profession window's rectangle: under
-- it, left edges in line and as wide as it (within D.MIN_WIDTH and
-- D.MAX_WIDTH); beside it, tops in line, when there is no room under it.
-- nil when the rectangle or the screen is not read, or neither fits: the
-- panel then keeps its own place. point = { anchor, screen anchor, x, y }.
function D.Dock(rect, screenW, screenH, height)
    if type(rect) ~= "table" or not (amount(rect.l) and amount(rect.r) and amount(rect.b) and amount(rect.t)) then
        return nil
    end
    if not (amount(screenW) and amount(screenH) and amount(height)) or rect.r <= rect.l or rect.t <= rect.b then
        return nil
    end
    local width = math.max(D.MIN_WIDTH, math.min(D.MAX_WIDTH, math.floor(rect.r - rect.l + 0.5)))
    if width > screenW then return nil end
    local top = rect.b - D.GAP
    if top - height >= 0 then
        local x = math.max(0, math.min(rect.l, screenW - width))
        return { "TOPLEFT", "BOTTOMLEFT", x, top }, width, "under"
    end
    local x = rect.r + D.GAP
    if x + width <= screenW and height <= screenH then
        local y = math.max(height, math.min(rect.t, screenH))
        return { "TOPLEFT", "BOTTOMLEFT", x, y }, width, "beside"
    end
    return nil
end

function D.Declare(k)
    local api = {}
    local host, model
    function api.shown() return host ~= nil and host.shown() == true end
    function api.model() return model end

    k:Module({
        name = D.NAME,
        needs = { "client", "store", "bus", "settings" },
        settings = { {
            key = D.SETTING, scope = "account", type = "bool", default = true,
            label = "Next-step panel under the profession window",
            help = "When you open a profession window, a small panel under it says what to do next for a skill "
                .. "point and lists your cheapest recipes that still give one, with what each is missing. It only "
                .. "shows information: nothing is crafted, bought or trained for you.",
            group = "professions",
            synonyms = { "profession", "professions", "recipes", "skill", "next step", "level", "trainer", "craft" },
        } },
        provides = { Shown = api.shown },
        start = function(ctx)
            local client = ctx.client

            local function ask(name, ...)
                local f = client[name]
                if type(f) ~= "function" then return nil end
                local ok, a, b = pcall(f, ...)
                if ok then return a, b end
                return nil
            end

            -- The open window: its profession, live skill, which recipes
            -- it says are not learned, and each recipe's own picture.
            local function window()
                local r = ask("recipes")
                local known, icons = {}, {}
                if type(r) == "table" and type(r.recipes) == "table" then
                    for _, row in ipairs(r.recipes) do
                        if type(row) == "table" and text(row.name) then
                            if row.learned == false then known[row.name] = false end
                            if row.icon ~= nil then icons[row.name] = row.icon end
                        end
                    end
                else
                    r = ask("tradeSkillRows")
                end
                if type(r) ~= "table" then return nil, nil, nil, known, icons end
                return text(r.name) and r.name or nil, r.skill, r.max, known, icons
            end

            local function slot(height)
                local w, h = ask("screen")
                for _, name in ipairs(D.FRAMES) do
                    local rect = ask("frameRect", name)
                    if type(rect) == "table" then
                        local point, width = D.Dock(rect, w, h, height)
                        if point then return point, width end
                    end
                end
                return nil
            end

            local function picture(icon)
                if type(icon) == "string" and icon ~= "" then return icon end
                if type(icon) == "number" and icon == icon and icon > 0 then return icon end
                return nil
            end

            -- A saved table read that never raises.
            local function saved(scope, path)
                if type(path) ~= "string" then return nil end
                local ok, v = pcall(ctx.store.get, ctx.store, scope, path)
                if ok and type(v) == "table" then return v end
                return nil
            end

            -- A free primary slot: the picker's own advice, with its
            -- setting and its saved "not now" honoured.
            local function pickRows(here)
                local PP = ns.ProfPick
                if type(PP) ~= "table" or type(PP.Advice) ~= "function" then return {} end
                if ctx.settings:get(PP.SETTING) == false then return {} end
                local advice = call(PP.Advice, ask("professions"), ask("class"), ask("level"),
                    saved("char", PP.STATE))
                local npcs, faction = saved("account", PP.NPCS), ask("faction")
                return D.Pick(advice, function(name)
                    if type(PP.StepOf) ~= "function" or type(PP.Lines) ~= "function" then return nil end
                    local lines = PP.Lines(PP.StepOf(name, here, npcs, faction))
                    return type(lines) == "table" and lines[1] or nil
                end)
            end

            -- "Still to do": ProfCard's prompts for this profession
            -- (at its cap, or the next rank it can learn) and
            -- ProfLearn's bag recipes, from the same saved reads
            -- those modules use themselves.
            local function todoRows(prof)
                local card
                local PC = ns.ProfCard
                local Seen = ns.ProfSeen
                if type(PC) == "table" and type(PC.Prompts) == "function" and type(Seen) == "table" then
                    card = call(PC.Prompts, saved("char", Seen.READINGS), saved("account", Seen.NPCS),
                        ask("faction"), saved("char", PC.LISTS), ask("level"))
                end
                local learn
                local PL = ns.ProfLearn
                local Book = ns.RecipeBook
                if type(PL) == "table" and type(PL.Prompts) == "function" and type(Book) == "table" then
                    local function nameOf(id)
                        local info = ask("itemInfo", id)
                        if type(info) == "table" then return info.name end
                        return nil
                    end
                    learn = call(PL.Prompts, ask("bagItems"), nameOf, saved("char", Book.PATH))
                end
                return D.Todo(card, learn, prof)
            end

            -- E-53: the label of the route's step now, or nil.
            local function routeLabel()
                if type(ctx.use) ~= "function" then return nil end
                local okU, tr = pcall(ctx.use, "tripRoute")
                if not okU or type(tr) ~= "table" then return nil end
                for _, word in ipairs({ "Step", "AutoStep" }) do
                    if type(tr[word]) == "function" then
                        local okS, step = pcall(tr[word])
                        if okS and type(step) == "table" and text(step.label) then return step.label end
                    end
                end
                return nil
            end

            local function build()
                local P = ns.ProfPlan
                local prof, skill, max, known, icons = window()
                local input, steps, why, say, list
                if prof and type(P) == "table" then
                    local source
                    if type(ctx.use) == "function" then
                        local ok, s = pcall(ctx.use, P.NODE_SOURCE)
                        if ok then source = s end
                    end
                    input = call(P.Input, client, ctx.store, prof, source)
                    if type(input) == "table" then
                        -- The window's own reading is the newest there is.
                        if whole(skill) and whole(max) then input.skill, input.max = skill, max end
                        local ok, a, b, c = pcall(P.Plan, input)
                        if ok then steps, why, say = a, b, c end
                        list = call(P.Candidates, input)
                    end
                end
                if type(input) ~= "table" then input = { prof = prof } end
                local rows = D.Rows(input, {
                    known = known,
                    info = function(item) return ask("itemInfo", item) end,
                    icon = function(recipe, entry)
                        return picture(icons[recipe]) or picture(ask("itemTexture", entry.makes))
                    end,
                })
                local nextStep = D.Next(steps, why, say, input, list)
                if not nextStep.empty then
                    local icon
                    if nextStep.kind == "craft" then icon = picture(icons[nextStep.recipe]) end
                    if icon == nil and nextStep.item ~= nil then icon = picture(ask("itemTexture", nextStep.item)) end
                    nextStep.icon = icon or nextStep.icon
                end
                local pick = pickRows(input.here)
                local todo = todoRows(prof)
                -- E-53: how many the bags make now; when nothing gives a point,
                -- done and the route's next step.
                local makeNow = nil
                if not nextStep.empty and type(steps) == "table" then makeNow = D.MakeNow(steps[1], input) end
                local done = D.DoneFor(nextStep, input, routeLabel())
                local extra = extraLines({ makeNow = makeNow, done = done })
                local height = D.Height(rows, pick, { bar = D.HasSkill(prof, skill, max), todo = #todo,
                    lines = #extra })
                local point, width = slot(height)
                return { prof = prof, skill = skill, max = max, next = nextStep, rows = rows, pick = pick,
                    todo = todo, height = height, width = width or D.WIDTH, point = point,
                    makeNow = makeNow, done = done }
            end

            local function draw()
                model = build()
                host.draw(D.View(model), D.Plain(model), function() end)
                -- Each open: the profession window may have moved, and the
                -- list may be longer or shorter than last time.
                host.place(model.point, model.width, model.height)
            end

            local function hide()
                model = nil
                host.show(false)
            end

            ctx.bus:on(D.NAME, "TRADE_SKILL_SHOW", function()
                if ctx.settings:get(D.SETTING) == false then
                    hide()
                    return
                end
                draw()
                host.show(true)
            end)
            ctx.bus:on(D.NAME, "TRADE_SKILL_LIST_UPDATE", function()
                if model == nil or not host.shown() then return end
                draw()
            end)
            ctx.bus:on(D.NAME, "TRADE_SKILL_CLOSE", hide)

            local id = k.id or ns.id
            local panel
            if type(client.rowPanel) == "function" then
                panel = client.rowPanel({ name = id.framePrefix .. "ProfDock", width = D.WIDTH, height = 80 })
            end
            if panel then
                panel.show(false)
                panel.place(D.DEFAULT_POINT)
            end
            host = ns.KitHost.New(k, client, { name = id.framePrefix .. "ProfDockKit", panel = panel,
                place = function() return model and model.point or nil end })
        end,
        stop = function()
            model = nil
            if host then host.show(false) end
        end,
    })
    return api
end

ns.profDock = D.Declare(ns)
