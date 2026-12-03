local _, ns = ...

-- Profession panel (lead section 387): ONE compact panel that hangs under
-- the game's own profession window, shown when that window opens and hidden
-- when it closes. It says what to do next for a skill point, in plain
-- words, and lists the player's own recipes that still give a point,
-- grouped by what can be done (F7, lead sections 1163 and 1165): "You can
-- make now" first, from the bags only, with the count; then "After one
-- bank trip"; then "Needs materials", each short row saying everything
-- it is missing, in full.
--
-- LOOK ONLY, apart from the player's own clicks and the goal view.
-- The goal view's count stepper saves the goal's count and its remove
-- button takes the goal off, both through Items/Goals.lua's Set and
-- Remove (section 1172) — the player's own saved goals, nothing else.
-- Two clicks act, both documented and both the player's own: the Make
-- button under the Next step, which asks the game to craft that
-- step's recipe (FLOW-PARITY E-54; section 234: c.craftRecipe is
-- asked only from the click, once, with the crafts the bags cover,
-- capped at the step's own count), and a recipe row's click, which
-- shows that recipe in the game's own profession window (section
-- 449; a selection, never a craft) when the client can select one —
-- c.selectRecipe is a CLIENT NEED, and while the client has no such
-- call the rows stay plain lines. Nothing here buys, takes from the
-- bank or trains, and nothing crafts without the player's click.
-- (This supersedes the panel's earlier pinned contract — no click on
-- a recipe row, no click that does anything in the game — on the
-- owner's word, 2026-12-01: "nothing happens when I click on the
-- suggested creation... that window should be interactive".)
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
--             group (1 make now, 2 after one bank trip, 3 needs
--             materials), count (crafts the bags make), sure, maybe,
--             missingTotal,
--             missing = { { item, name, count, bank, from } }, tooltip }
--   ProfDock.Goal(input, goals, planned) -> goal | nil   pure
--     The goal view (owner, 2026-12-01): the first saved crafting goal
--     (Items/Goals.lua's settings.goals) whose recipe this profession
--     knows, planned with Items/Plan.lua (ItemPlan) over the window's
--     snapshot; `planned`, when given, is a count planned in place of
--     the saved one (the pure read keeps the parameter; the window
--     itself no longer plans an unsaved count — see Declare). goal =
--     { recipe, item, name, count, goalCount, have, done, rows, ready,
--     problems } — see D.Goal. The window's writes go through
--     ItemGoals.Set and ItemGoals.Remove in Declare (section 1172).
--   ProfDock.BuyList(input, recipe) -> buy | nil   pure
--     E-56 (lead section 1174 item 1): the fold-out under a "Needs
--     materials" row — what to buy for one craft of that recipe, from
--     ProfPlan.CheapestToBuy. buy = { recipe, cost (the read's total
--     for the missing materials, or nil when any has no price seen),
--     rows = { { item, name, count, cost (that material's line cost,
--     or nil) } } }, priced rows first by line cost, unpriced last.
--     The read counts what is missing after the bags and a seen bank,
--     so a recipe the bank covers in full has no fold-out, and a
--     partly covered one lists only what is still short. In the view
--     the fold-out stands only for the row the player opened
--     (model.buy); the click that opens it stands on the row's needs
--     line (row.onBuy, set by Declare). The recipe row's own click is
--     the show-in-window select (section 449, row.onSelect), never
--     the fold-out's. Look only: nothing here buys or bids.
--   ProfDock.MakeCrafts(step, input) -> n | nil        pure
--     How many crafts of a craft step's recipe the bags cover now,
--     by the rows' own arithmetic (the scarcest material decides),
--     capped at the step's own count when it has one; 0 when the
--     bags cover none; nil when the step is not a craft, its recipe
--     is not in the saved book, or a material's per-craft count is
--     not read — no count is invented. The Make button's click asks
--     for exactly this many (E-54, section 234).
--   ProfDock.View(model) -> a kit window spec          pure
--     model = { prof, skill, max, next, rows, todo, pick, width, height }
--     next.onMake / next.makeCount (set by Declare): the Make button
--     stands under the next step, labelled with the count.
--     row.onSelect (set by Declare): the row's show-in-window click;
--     its hover gains D.SELECT_HINT.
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
--
-- FLOW-PARITY E-54 (Flow Modules/Crafting/CraftHint.lua: the
-- suggestion panel's own "Make N" button, :332-340 and :538): the
-- Make button under the Next step — the player's click crafts the
-- step's recipe through c.craftRecipe (Core/Client.lua, section
-- 234), the count from ProfDock.MakeCrafts. Upstream's button is
-- disabled at zero; here no button stands at zero. The recipe rows'
-- select is section 449's contract (and upstream's list rows,
-- CraftHint.lua's upRow: "Click to show it in the profession
-- window."): row.onSelect asks c.selectRecipe — a CLIENT NEED, not
-- yet in the client — so until it lands the module attaches no row
-- click and the rows stay plain lines, as they were.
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
-- F7 (lead sections 1163 and 1165): the list is grouped by what the
-- player can do, and each heading says what its group is. A heading
-- never claims a price ("Cheapest") that the rows may not have.
D.HEAD_NOW = "You can make now"
D.HEAD_BANK = "After one bank trip"
D.HEAD_NEEDS = "Needs materials"
D.CAN_MAKE = "Can make %d"
D.BANK_HAS = "In your bank"
D.SURE_MIGHT = "%d sure, %d might"
-- An orange recipe that cannot be made yet: it never says "sure".
D.ORANGE_LATER = "Gives a skill point once you have the materials"
D.NEED_LINE = "Need %s"
D.BANK_LINE = "From your bank: %s"
-- E-56: the fold-out under a "Needs materials" row. A material with
-- no price seen says so; a total is given only when the read has
-- one, and the heading words never claim a price.
D.BUY_NO_PRICE = "No price known"
D.BUY_TOTAL = "To buy all of it: %s"
D.BUY_TOTAL_UNKNOWN = "Some of these have no price seen yet, so there is no total to give."
D.BUY_HINT = "Click this row to see what to buy for one craft."
-- E-54: the Make button under the Next step. In the Mining window
-- it says Smelt, as the step itself does (D.StepText's verb).
D.MAKE_LABEL = "Make %d"
D.SMELT_LABEL = "Smelt %d"
-- Section 449: a recipe row's hover gains this line while its
-- show-in-window click stands (upstream's own words for the click,
-- Modules/Crafting/CraftHint.lua's upgrade row hover).
D.SELECT_HINT = "Click to show it in the profession window."
-- The goal view (owner, 2026-12-01): a saved crafting goal for this
-- profession, its count as a stepper, and its materials.
D.HEAD_GOAL = "Your goal"
D.GOAL_HEAD, D.GOAL_ROW = 36, 40
D.GOAL_MAKE = "Make %s"
D.GOAL_HAVE = "%d of %d"
D.GOAL_DONE = "You have all %d"
D.GOAL_CRAFT = "First: make %d with %s"
D.GOAL_NO_PLAN = "This recipe can't be planned from what is read."
-- Section 1172: the goal block's remove button. The stepper above it
-- saves through ItemGoals.Set; this takes the goal off the store
-- through ItemGoals.Remove.
D.GOAL_REMOVE = "Remove this goal"
D.HEAD_TODO = "Still to do"
-- The skill at the top: a line and the bar under it; the "Still to
-- do" section's heading and its wrapped lines.
D.SKILL_LINE, D.BAR = 28, 18
D.TODO_HEAD, D.TODO_ROW = 36, 40
-- Difficulty in words, on the row itself: orange and yellow are
-- never carried by colour alone.
D.CHANCE_SURE = "Sure skill point"
D.CHANCE_MIGHT = "Might give a skill point"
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
    -- Fault 20: the plan has no reading because the saved recipe book
    -- has not landed yet (the book is saved a settle after the window
    -- opens). The skill may well stand in the header above, so the
    -- block must not blame the skill, and the panel redraws itself
    -- while it waits (see Declare), so no reopen is asked for.
    ["still reading"] = { "{addon} has not read your {prof} recipes yet.",
        "This fills in on its own once the reading lands; no need to reopen the window." },
    ["no colours"] = { "{addon} has not read these recipes yet.", "Close this window and open it again." },
    ["no materials"] = { "You lack the materials for {recipe}.", "The list below says what each recipe needs." },
    ["no recipe"] = { "None of your recipes gives a skill point now.",
        "Open a {prof} trainer once so {addon} can read what you can learn." },
}
D.WHY_NO_PROF = { "{addon} could not tell which profession this is.", "Close this window and open it again." }

-- Fault 20: how many settle-spaced redraws the panel makes while the
-- plan's reading is outstanding before it rests on the still-reading
-- line. The readers settle in about a second; five tries is generous
-- without polling for the whole session.
D.READ_TRIES = 5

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
        -- The panel's own fallback for a train step, flagged by the
        -- F10 wording pass: the old line claimed a trainer whether
        -- or not the step named one. A trainer is claimed only when
        -- the step names one, and then the rank is learned from
        -- them, in the F10 pattern; with none named, where the next
        -- rank is taught is not known yet, and the line says so.
        local prof = ""
        if type(input) == "table" and text(input.prof) then prof = input.prof .. " " end
        if text(step.npc) then
            return "Learn the next " .. prof .. "rank from " .. step.npc, nil
        end
        return "Where to learn the next " .. prof .. "rank is not known yet",
            "Your skill is at its cap until you train it."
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

-- The "Next step" box: the plan's craft step, or the reason there is
-- none. The planner puts material steps (take from the bank, make a
-- part, gather, buy) before the craft they feed, and an errand is not
-- the headline: the first step of kind "craft" is the step shown. A
-- craft the bags make none of (D.MakeNow reads 0, when that read is
-- available) is no next step either. With no craft step to show, the
-- reason below stands instead. Never nil and never without text.
function D.Next(steps, why, _, input, list)
    local step = nil
    if type(steps) == "table" then
        for _, s in ipairs(steps) do
            if type(s) == "table" and s.kind == "craft" then
                step = s
                break
            end
        end
    end
    if type(step) == "table" then
        local made = nil
        if type(D.MakeNow) == "function" then made = D.MakeNow(step, input) end
        if made ~= 0 then
            local line, sub = D.StepText(step, input)
            local n = nil
            if whole(step.count) then n = step.count end
            return { text = line, sub = sub, kind = step.kind, item = step.item,
                count = n, recipe = step.recipe, icon = D.ICON[step.kind] }
        end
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
-- "Sure skill point" is said only for a row that can be made now.
function D.Reason(row, rank)
    local lines = {}
    if row.group == 1 then
        lines[#lines + 1] = string.format("Your bags make %d now.", row.count)
        if row.sure > 0 and row.maybe > 0 then
            lines[#lines + 1] = string.format("%d of these are sure skill points; %d more might give one.",
                row.sure, row.maybe)
        elseif row.sure > 0 then
            lines[#lines + 1] = "Sure skill point: this recipe is orange."
        else
            lines[#lines + 1] = "Might give a skill point: this recipe is yellow."
        end
    elseif row.chance == "sure" then
        lines[#lines + 1] = "This recipe is orange: it gives a skill point when you can make it."
    else
        lines[#lines + 1] = "Might give a skill point: this recipe is yellow."
    end
    local cost = costText(row.cost)
    if cost then
        lines[#lines + 1] = "Materials for one: " .. cost .. "."
    else
        lines[#lines + 1] = "No price seen for its materials yet, so it comes after the priced ones."
    end
    if row.group == 1 then
        lines[#lines + 1] = "You have everything in your bags."
    else
        for _, m in ipairs(row.missing) do
            local where = D.FROM[m.from] or D.FROM.buy_auction
            if m.from == "bank" then where = string.format("%s (%d there)", where, m.bank) end
            lines[#lines + 1] = "Missing " .. counted(m.count, m.name) .. ": " .. where .. "."
        end
    end
    return table.concat(lines, "\n")
end

-- Everything a row is short of, in full, as one line of text: the
-- whole list, never cut short with "+N more".
local function missingList(row)
    local parts = {}
    for _, m in ipairs(row.missing) do parts[#parts + 1] = counted(m.count, m.name) end
    return table.concat(parts, ", ")
end

function D.NeedLine(row)
    return string.format(D.NEED_LINE, missingList(row))
end

function D.BankLine(row)
    return string.format(D.BANK_LINE, missingList(row))
end

-- E-56: one recipe's fold-out, shaped from its CheapestToBuy row.
-- The materials stand priced first, by what the count still needed
-- costs; a material with no price seen stands last and its cost
-- stays nil, so the window can say so instead of guessing.
local function shapeBuy(input, readRow)
    local buy = { recipe = readRow.recipe, cost = readRow.cost, rows = {} }
    for _, item in ipairs(sortedKeys(readRow.missing)) do
        local n = readRow.missing[item]
        local line = { item = item, name = nameOf(input, item), count = n, cost = nil }
        local each = call(input.price, item)
        if type(each) == "number" then line.cost = each * n end
        buy.rows[#buy.rows + 1] = line
    end
    table.sort(buy.rows, function(a, b)
        if (a.cost == nil) ~= (b.cost == nil) then return a.cost ~= nil end
        if a.cost ~= nil and a.cost ~= b.cost then return a.cost < b.cost end
        local an, bn = a.name or "", b.name or ""
        if an ~= bn then return an < bn end
        return tostring(a.item) < tostring(b.item)
    end)
    return buy
end

-- What to buy for one craft of this recipe, or nil when the read
-- does not list it (the bags already make it, or it is not a recipe
-- this profession is short of). The read is ProfPlan.CheapestToBuy:
-- missing counted against the bags only.
function D.BuyList(input, recipe)
    local P = ns.ProfPlan
    if type(input) ~= "table" or type(P) ~= "table" or not text(recipe) then return nil end
    local list = call(P.CheapestToBuy, input)
    if type(list) ~= "table" then return nil end
    for _, r in ipairs(list) do
        if type(r) == "table" and r.recipe == recipe and type(r.missing) == "table" then
            return shapeBuy(input, r)
        end
    end
    return nil
end

-- The group a row stands in (section 1165): 1 when the bags alone
-- cover a craft, 2 when the bags plus a seen bank cover it (one bank
-- trip), 3 the rest. Sure crafts are counted only for group 1: how
-- many of the crafts the bags make are still inside the orange span.
local function groupOf(input, entry, missing)
    local makes = nil
    for item, per in pairs(entry.mats) do
        if not whole(per) then return 3, 0 end
        local n = math.floor(count(input.bags, item) / per)
        if makes == nil or n < makes then makes = n end
    end
    if makes == nil then makes = 0 end
    if makes > 0 then return 1, makes end
    if input.bankAt ~= nil then
        local covered = true
        for _, m in ipairs(missing) do
            if m.bank < m.count then covered = false end
        end
        if covered then return 2, 0 end
    end
    return 3, 0
end

local function classRank(row)
    if row.group == 1 then
        if row.sure > 0 then return 0 end
        return 1
    end
    if row.chance == "sure" then return 0 end
    return 1
end

local function groupKey(row)
    if row.group == 1 then return -row.count end
    return row.missingTotal
end

local function costRank(row)
    if row.cost ~= nil then return 0 end
    return 1
end

-- The recipes that still give a point, grouped and ordered (section
-- 1165): group 1 most makes first, group 3 fewest missing first, sure
-- before maybe in each group, a known price only breaking a tie.
-- What one craft lacks from the bags is worked out for every
-- candidate: it decides the group, and a short row says all of it.
function D.Rows(input, opts)
    local out = {}
    local P = ns.ProfPlan
    if type(input) ~= "table" or type(P) ~= "table" then return out end
    if type(opts) ~= "table" then opts = {} end
    local known = type(opts.known) == "table" and opts.known or {}
    local limit = whole(opts.limit) and opts.limit or D.ROWS
    local list = call(P.Candidates, input)
    if type(list) ~= "table" then return out end
    for _, c in ipairs(list) do
        local entry = type(c) == "table" and c.entry or nil
        -- "Learn the recipe first": never a recipe the window says is not
        -- learned, whatever an older save still holds.
        if type(entry) == "table" and type(entry.mats) == "table" and text(c.recipe) and known[c.recipe] ~= false then
            local info = call(opts.info, entry.makes)
            local row = { recipe = c.recipe, item = entry.makes, chance = c.chance, cost = c.cost, missing = {},
                name = type(info) == "table" and text(info.name) and info.name or c.recipe,
                quality = type(info) == "table" and info.quality or nil,
                icon = call(opts.icon, c.recipe, entry) }
            local missingTotal = 0
            for _, item in ipairs(sortedKeys(entry.mats)) do
                local per = entry.mats[item]
                local short = (whole(per) and per or 0) - count(input.bags, item)
                if short > 0 then
                    missingTotal = missingTotal + short
                    row.missing[#row.missing + 1] = { item = item, name = nameOf(input, item), count = short,
                        bank = count(input.bank, item), from = from(input, item, short) }
                end
            end
            row.missingTotal = missingTotal
            local group, makes = groupOf(input, entry, row.missing)
            row.group, row.count = group, makes
            row.sure, row.maybe = 0, 0
            if group == 1 then
                if c.chance == "sure" then
                    local sure = makes
                    if type(c.span) == "table" and whole(c.span.hi) and whole(input.skill) then
                        sure = math.min(makes, math.max(0, c.span.hi - input.skill + 1))
                    end
                    row.sure, row.maybe = sure, makes - sure
                else
                    row.maybe = makes
                end
            end
            row.ready = group == 1
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        local ca, cb = classRank(a), classRank(b)
        if ca ~= cb then return ca < cb end
        local ka, kb = groupKey(a), groupKey(b)
        if ka ~= kb then return ka < kb end
        local pa, pb = costRank(a), costRank(b)
        if pa ~= pb then return pa < pb end
        if a.cost ~= b.cost then
            if a.cost == nil then return false end
            if b.cost == nil then return true end
            return a.cost < b.cost
        end
        return a.recipe < b.recipe
    end)
    while #out > limit do out[#out] = nil end
    for i, row in ipairs(out) do row.tooltip = D.Reason(row, i) end
    return out
end

-- The goal view (owner, 2026-12-01): the first saved crafting goal
-- whose recipe this profession knows, planned with ItemPlan over the
-- window's own snapshot (bags, and the bank once seen). Pure: nothing
-- is written from here. The window's stepper saves through
-- ItemGoals.Set in Declare (section 1172) and the view is drawn again
-- from the store, so the count planned here is the saved one; the
-- `planned` parameter remains for a caller that wants a count planned
-- in place of the saved one.
--   goal = { recipe, item, name, count, goalCount, have, done,
--            rows = { { item, name, need, bags, bank, missing,
--                       craft = { recipe, times } | nil, bankUnseen } },
--            ready, problems }
function D.Goal(input, goals, planned)
    if type(input) ~= "table" or type(goals) ~= "table" or type(input.book) ~= "table" then return nil end
    local IP = ns.ItemPlan
    if type(IP) ~= "table" or type(IP.Build) ~= "function" then return nil end
    for _, g in ipairs(goals) do
        if type(g) == "table" and text(g.recipe) and whole(g.count) then
            local entry = input.book[g.recipe]
            if type(entry) == "table" and entry.profession == input.prof and entry.makes ~= nil then
                local goal = { recipe = g.recipe, item = entry.makes, goalCount = g.count, rows = {},
                    problems = {} }
                goal.name = nameOf(input, entry.makes) or g.recipe
                local n = g.count
                if whole(planned) then n = planned end
                goal.count = n
                local have = count(input.bags, entry.makes)
                if input.bankAt ~= nil then have = have + count(input.bank, entry.makes) end
                goal.have = have
                local rest = n - math.min(have, n)
                if rest == 0 then
                    goal.done = true
                    return goal
                end
                local ok, plan = pcall(IP.Build, { recipe = g.recipe, count = rest }, {
                    recipes = input.book,
                    snapshot = { bags = input.bags, bank = input.bank, bankKnown = input.bankAt ~= nil },
                })
                if not ok or type(plan) ~= "table" or plan.ok ~= true then
                    local problem = D.GOAL_NO_PLAN
                    if ok and type(plan) == "table" and text(plan.problem) then problem = plan.problem end
                    goal.problems = { problem }
                    return goal
                end
                goal.ready = plan.ready
                if type(plan.problems) == "table" then goal.problems = plan.problems end
                local planRows = {}
                if type(plan.rows) == "table" then planRows = plan.rows end
                for _, pr in ipairs(planRows) do
                    local row = { item = pr.key, name = nameOf(input, pr.key), need = 0, bags = 0, bank = 0,
                        missing = 0, bankUnseen = pr.bankUnseen == true }
                    if whole(pr.need) then row.need = pr.need end
                    if type(pr.have) == "table" then
                        if whole(pr.have.bags) then row.bags = pr.have.bags end
                        if whole(pr.have.bank) then row.bank = pr.have.bank end
                    end
                    if whole(pr.missing) then row.missing = pr.missing end
                    if type(pr.sources) == "table" then
                        for _, s in ipairs(pr.sources) do
                            if type(s) == "table" and s.from == "craft" and text(s.recipe) then
                                local times = 1
                                if whole(s.times) then times = s.times end
                                row.craft = { recipe = s.recipe, times = times }
                                break
                            end
                        end
                    end
                    goal.rows[#goal.rows + 1] = row
                end
                return goal
            end
        end
    end
    return nil
end

-- The item's name in the game's colour for its rarity; plain when the
-- rarity is not read.
local function coloured(name, quality)
    local Kit = ns.Kit
    local q = type(Kit) == "table" and call(Kit.Quality, quality) or nil
    if type(q) ~= "table" or q.known ~= true or not text(q.hex) then return name end
    return "|cff" .. q.hex .. name .. "|r"
end

-- A goal material's smaller line: an intermediate names the craft
-- that makes it; otherwise where what is held stands, and what is
-- still missing.
local function goalMatSub(row)
    if row.craft then return string.format(D.GOAL_CRAFT, row.craft.times, row.craft.recipe) end
    local parts = {}
    if row.bags > 0 then parts[#parts + 1] = string.format("%d in your bags", row.bags) end
    if row.bank > 0 then parts[#parts + 1] = string.format("%d in your bank", row.bank) end
    if row.missing > 0 then parts[#parts + 1] = string.format("missing %d", row.missing) end
    if row.bankUnseen then parts[#parts + 1] = "your bank was not seen" end
    if #parts == 0 then return "In your bags" end
    return table.concat(parts, " · ")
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

-- E-54: how many crafts of a craft step's recipe the bags cover
-- now, by the same arithmetic the rows use (D.Rows' groupOf: the
-- scarcest material decides), capped at the step's own count when
-- it has one. 0 when the bags cover none; nil when no honest count
-- exists — the step is not a craft, its recipe is not in the saved
-- book, or a material's per-craft count is not a whole number.
function D.MakeCrafts(step, input)
    if type(step) ~= "table" or step.kind ~= "craft" or not text(step.recipe) then return nil end
    if type(input) ~= "table" or type(input.book) ~= "table" or type(input.bags) ~= "table" then return nil end
    local entry = input.book[step.recipe]
    if type(entry) ~= "table" or type(entry.mats) ~= "table" then return nil end
    local makes = nil
    for item, per in pairs(entry.mats) do
        if not whole(per) then return nil end
        local n = math.floor(count(input.bags, item) / per)
        if makes == nil or n < makes then makes = n end
    end
    if makes == nil then makes = 0 end
    if whole(step.count) and step.count < makes then makes = step.count end
    return makes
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
    -- E-54: the Make button under the next step stands one line tall.
    if type(more) == "table" and more.make then h = h + D.LINE_HEIGHT end
    if type(more) == "table" and more.bar then h = h + D.SKILL_LINE + D.BAR end
    if n > 0 then
        -- F7: one heading per group the rows stand in, and one line
        -- under each row that is short of materials.
        local sections, needsLines, lastGroup = 0, 0, nil
        for _, row in ipairs(rows) do
            if row.group ~= lastGroup then sections = sections + 1; lastGroup = row.group end
            if row.group == 2 or row.group == 3 then needsLines = needsLines + 1 end
        end
        h = h + sections * D.LIST_HEAD + n * D.ROW_HEIGHT + needsLines * D.LINE_HEIGHT
        -- E-56: the open fold-out's material lines and its total line.
        if type(more) == "table" and type(more.buy) == "table" then
            local items, lines = 0, 0
            if whole(more.buy.rows) then items = more.buy.rows end
            if whole(more.buy.lines) then lines = more.buy.lines end
            h = h + items * D.ROW_HEIGHT + lines * D.LINE_HEIGHT
        end
    end
    if type(more) == "table" and type(more.goal) == "table" then
        local mats, lines = 0, 0
        if whole(more.goal.mats) then mats = more.goal.mats end
        if whole(more.goal.lines) then lines = more.goal.lines end
        h = h + D.GOAL_HEAD + D.GOAL_ROW + mats * D.ROW_HEIGHT + lines * D.LINE_HEIGHT
    end
    local todo = 0
    if type(more) == "table" and whole(more.todo) then todo = more.todo end
    if todo > 0 then h = h + D.TODO_HEAD + todo * D.TODO_ROW end
    if p > 0 then h = h + D.PICK_HEAD + p * D.PICK_ROW end
    return h
end

-- A list row's smaller line: its difficulty in words (never colour
-- alone), and its cost in coins when a price is known. "Sure skill
-- point" is said only on a row that can be made now, and only for
-- the crafts still inside the orange span.
local function rowSub(row)
    local said
    if row.group == 1 then
        if row.sure > 0 and row.maybe > 0 then
            said = string.format(D.SURE_MIGHT, row.sure, row.maybe)
        elseif row.sure > 0 then
            said = D.CHANCE_SURE
        else
            said = D.CHANCE_MIGHT
        end
    elseif row.chance == "sure" then
        said = D.ORANGE_LATER
    else
        said = D.CHANCE_MIGHT
    end
    local cost = costText(row.cost)
    if cost then said = said .. " · " .. cost end
    return said
end

-- E-56: the fold-out's last line: the read's total in coins when it
-- has one; the plain reason when a price is missing.
local function buyTotalText(buy)
    if buy.cost ~= nil then
        local said = costText(buy.cost)
        if said then return string.format(D.BUY_TOTAL, said) end
    end
    return D.BUY_TOTAL_UNKNOWN
end

local GROUP_HEAD = { [1] = "nowHead", [2] = "bankHead", [3] = "needsHead" }
local GROUP_TEXT = { [1] = D.HEAD_NOW, [2] = D.HEAD_BANK, [3] = D.HEAD_NEEDS }

-- A text cut to its room, at the end of a word, with three dots
-- (the SettingsOptions.Short shape); a text that fits stands whole.
local function cut(text, most)
    if type(text) ~= "string" or #text <= most then return text end
    local room = most - 3
    local at = room
    while at > 0 and text:sub(at + 1, at + 1) ~= " " do at = at - 1 end
    if at < room / 2 then at = room end
    return text:sub(1, at) .. "..."
end

-- Overflow audit: how much of the goal's "Make <recipe>" label
-- fits, in letters of the label font (~6.4 px a letter), by the
-- client's own drawing (Core/Client.lua's row and line draws) and
-- the kit theme's sizes. As a row, the label stands in the pane
-- (the dock's width less 2*12 of pad) beside a control that takes
-- the lesser of 200 and half the pane, less a gap of 8: at the
-- dock's own 384 that is 172 px, 26 letters, while the label runs
-- to 41 with the longest recipe names -- it painted under the
-- stepper. As a plain line it stands beside its "x N" count
-- (~46 measured with its gap). The whole label stands on hover.
local function goalRowMost(width)
    local pane = width - 24
    local control = math.min(200, math.floor(pane / 2))
    return math.floor((pane - control - 8) / 6.4)
end

local function goalLineMost(width)
    return math.floor((width - 24 - 4 - 46) / 6.4)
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
    -- E-54: the Make button under the next step, when Declare
    -- attached its click (a craft step with a count the bags cover).
    -- In the Mining window it says Smelt, as the step itself does.
    if type(nextStep.onMake) == "function" and whole(nextStep.makeCount) then
        local label = string.format(D.MAKE_LABEL, nextStep.makeCount)
        if model.prof == D.SMELT_PROF then label = string.format(D.SMELT_LABEL, nextStep.makeCount) end
        children[#children + 1] = { kind = "button", key = "make", text = label, onClick = nextStep.onMake }
    end
    if #rows > 0 then
        local lastGroup = nil
        for i, row in ipairs(rows) do
            if row.group ~= lastGroup then
                lastGroup = row.group
                local headKey = GROUP_HEAD[row.group]
                if headKey == nil then headKey = "needsHead" end
                local headText = GROUP_TEXT[row.group]
                if headText == nil then headText = D.HEAD_NEEDS end
                children[#children + 1] = { kind = "section", key = headKey, text = headText }
            end
            local right, tone = nil, nil
            if row.group == 1 then
                right, tone = string.format(D.CAN_MAKE, row.count), "good"
            elseif row.group == 2 then
                right = D.BANK_HAS
            end
            local line = { kind = "line", key = "row" .. i, text = coloured(row.name, row.quality),
                icon = row.icon, sub = rowSub(row), right = right, tone = tone, tooltip = row.tooltip }
            -- Section 449: the row's own click shows the recipe in
            -- the game's own window, while Declare attached one (the
            -- client can select a recipe); its hover says so.
            if type(row.onSelect) == "function" then
                line.onClick = row.onSelect
                if text(line.tooltip) then
                    line.tooltip = line.tooltip .. "\n" .. D.SELECT_HINT
                else
                    line.tooltip = D.SELECT_HINT
                end
            end
            children[#children + 1] = line
            if row.group == 2 then
                children[#children + 1] = { kind = "line", key = "row" .. i .. "need", text = D.BankLine(row),
                    wrap = true }
            elseif row.group == 3 then
                -- E-56: the click that opens the fold-out stands on
                -- the needs line itself; the recipe row above it
                -- carries only its own show-in-window select
                -- (section 449), never the fold-out's click.
                local need = { kind = "line", key = "row" .. i .. "need", text = D.NeedLine(row),
                    wrap = true }
                if type(row.onBuy) == "function" then
                    need.onClick = row.onBuy
                    need.tooltip = D.BUY_HINT
                end
                children[#children + 1] = need
            end
            -- E-56: the fold-out stands under the one row that is open.
            local buy = nil
            if type(model.buy) == "table" and model.buy.recipe == row.recipe then buy = model.buy end
            if buy then
                local buyRows = {}
                if type(buy.rows) == "table" then buyRows = buy.rows end
                for j, b in ipairs(buyRows) do
                    local bRight, bSub = nil, nil
                    if b.cost ~= nil then bRight = costText(b.cost) end
                    if b.cost == nil then bSub = D.BUY_NO_PRICE end
                    children[#children + 1] = { kind = "line", key = "row" .. i .. "buy" .. j,
                        text = counted(b.count, b.name), right = bRight, sub = bSub }
                end
                children[#children + 1] = { kind = "line", key = "row" .. i .. "buyTotal",
                    text = buyTotalText(buy), wrap = true }
            end
        end
    end
    local goal = nil
    if type(model.goal) == "table" then goal = model.goal end
    if goal then
        children[#children + 1] = { kind = "section", key = "goalHead", text = D.HEAD_GOAL }
        local goalName = goal.name
        if not text(goalName) then goalName = goal.recipe end
        local width = model.width
        if type(width) ~= "number" or width ~= width then width = D.WIDTH end
        local goalLabel = string.format(D.GOAL_MAKE, goalName)
        if type(goal.onChange) == "function" then
            local row = { kind = "row", key = "goalCount",
                label = cut(goalLabel, goalRowMost(width)),
                control = { kind = "number", key = "goalStep", value = goal.count, min = 1, max = 9999,
                    step = 1, onChange = goal.onChange } }
            if row.label ~= goalLabel then row.tooltip = goalLabel end
            children[#children + 1] = row
        else
            local line = { kind = "line", key = "goalCount",
                text = cut(goalLabel, goalLineMost(width)), right = "x " .. tostring(goal.count) }
            if line.text ~= goalLabel then line.tooltip = goalLabel end
            children[#children + 1] = line
        end
        if type(goal.onRemove) == "function" then
            children[#children + 1] = { kind = "button", key = "goalRemove", text = D.GOAL_REMOVE,
                onClick = goal.onRemove }
        end
        if goal.done then
            children[#children + 1] = { kind = "line", key = "goalDone",
                text = string.format(D.GOAL_DONE, goal.count), tone = "good" }
        end
        local goalRows = {}
        if type(goal.rows) == "table" then goalRows = goal.rows end
        for i, row in ipairs(goalRows) do
            local rowName = row.name
            if not text(rowName) then rowName = D.UNNAMED end
            local tone = "good"
            if row.missing > 0 then tone = "warn" end
            children[#children + 1] = { kind = "line", key = "goalMat" .. i, text = rowName,
                right = string.format(D.GOAL_HAVE, row.bags + row.bank, row.need), sub = goalMatSub(row),
                tone = tone }
        end
        local problems = {}
        if type(goal.problems) == "table" then problems = goal.problems end
        for i, problem in ipairs(problems) do
            children[#children + 1] = { kind = "line", key = "goalBlock" .. i, text = problem, wrap = true,
                tone = "bad" }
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
    if type(nextStep.onMake) == "function" and whole(nextStep.makeCount) then more.make = true end
    if type(model.buy) == "table" and type(model.buy.rows) == "table" then
        more.buy = { rows = #model.buy.rows, lines = 1 }
    end
    if goal then
        local goalLines = 0
        if type(goal.problems) == "table" then goalLines = #goal.problems end
        if goal.done then goalLines = goalLines + 1 end
        if type(goal.onRemove) == "function" then goalLines = goalLines + 1 end
        local goalMats = 0
        if type(goal.rows) == "table" then goalMats = #goal.rows end
        more.goal = { mats = goalMats, lines = goalLines }
    end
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
        local said
        if row.group == 1 then
            said = string.format(D.CAN_MAKE, row.count)
        elseif row.group == 2 then
            said = D.BankLine(row)
        else
            said = D.NeedLine(row)
        end
        out[#out + 1] = { kind = "info", text = row.name .. ": " .. said }
        -- E-56: the open row's fold-out, in the plain panel too.
        local buy = nil
        if type(model) == "table" and type(model.buy) == "table" and model.buy.recipe == row.recipe then
            buy = model.buy
        end
        if buy then
            local buyRows = {}
            if type(buy.rows) == "table" then buyRows = buy.rows end
            for _, b in ipairs(buyRows) do
                local saidCost = D.BUY_NO_PRICE
                if b.cost ~= nil then
                    local inCoins = costText(b.cost)
                    if inCoins then saidCost = inCoins end
                end
                out[#out + 1] = { kind = "info", text = counted(b.count, b.name) .. ": " .. saidCost }
            end
            out[#out + 1] = { kind = "info", text = buyTotalText(buy) }
        end
    end
    if type(model) == "table" and type(model.goal) == "table" then
        local goal = model.goal
        local goalName = goal.name
        if not text(goalName) then goalName = goal.recipe end
        out[#out + 1] = { kind = "info", text = D.HEAD_GOAL .. ": " .. string.format(D.GOAL_MAKE, goalName)
            .. " x " .. tostring(goal.count) }
        if goal.done then
            out[#out + 1] = { kind = "info", text = string.format(D.GOAL_DONE, goal.count) }
        end
        local goalRows = {}
        if type(goal.rows) == "table" then goalRows = goal.rows end
        for _, row in ipairs(goalRows) do
            local rowName = row.name
            if not text(rowName) then rowName = D.UNNAMED end
            out[#out + 1] = { kind = "info", text = rowName .. ": "
                .. string.format(D.GOAL_HAVE, row.bags + row.bank, row.need) .. ". " .. goalMatSub(row) }
        end
        local problems = {}
        if type(goal.problems) == "table" then problems = goal.problems end
        for _, problem in ipairs(problems) do
            out[#out + 1] = { kind = "info", text = problem }
        end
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
    -- drawAgain is draw(), named before build() so the goal stepper
    -- and the remove button can ask for a redraw after a save.
    local drawAgain = nil
    -- E-56: the recipe whose buy fold-out stands open, or nil. A
    -- click on that recipe's row closes it; a click on another
    -- "Needs materials" row opens that one instead.
    local buyState = { recipe = nil }

    -- A goal save tells Reservations, as the goal word's saves do
    -- (Items/Goals.lua's Start), so an open sell or bank list relists.
    local function goalChanged()
        local R = ns.Reservations
        if type(R) == "table" and type(R.Changed) == "function" then pcall(R.Changed, k) end
    end

    k:Module({
        name = D.NAME,
        needs = { "client", "store", "bus", "settings", "sched" },
        settings = { {
            key = D.SETTING, scope = "account", type = "bool", default = true,
            label = "Next-step panel under the profession window",
            help = "When you open a profession window, a small panel under it says what to do next for a skill "
                .. "point and lists your cheapest recipes that still give one, with what each is missing. Its "
                .. "Make button crafts the next step's recipe when you click it; nothing is crafted, bought or "
                .. "trained without your click.",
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
            -- it says are not learned, each recipe's own picture, and
            -- each recipe's number (the clicks below ask by number:
            -- c.craftRecipe and c.selectRecipe take the number the
            -- window's own read gives; the old window's rows carry a
            -- list index instead, which is not one, so they give none).
            local function window()
                local r = ask("recipes")
                local known, icons, ids = {}, {}, {}
                if type(r) == "table" and type(r.recipes) == "table" then
                    for _, row in ipairs(r.recipes) do
                        if type(row) == "table" and text(row.name) then
                            if row.learned == false then known[row.name] = false end
                            if row.icon ~= nil then icons[row.name] = row.icon end
                            if whole(row.id) then ids[row.name] = row.id end
                        end
                    end
                else
                    r = ask("tradeSkillRows")
                end
                if type(r) ~= "table" then return nil, nil, nil, known, icons, ids end
                return text(r.name) and r.name or nil, r.skill, r.max, known, icons, ids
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
                local prof, skill, max, known, icons, ids = window()
                local input, steps, why, say, list
                local reading = false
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
                        -- Fault 20: "no reading" here means the saved
                        -- readings (above all the recipe book) have not
                        -- landed; the book is saved a settle after the
                        -- window opens. The block says that, honestly,
                        -- and draw() redraws while it is outstanding —
                        -- the skill in the header is not blamed and no
                        -- reopen is asked for.
                        if why == "no reading" then
                            why = "still reading"
                            reading = true
                        end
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
                -- E-56: a "Needs materials" row the read lists gets
                -- its click, which opens its buy fold-out; the open
                -- recipe's fold-out is shaped for the model. A recipe
                -- the read no longer lists closes the fold-out.
                local buy = nil
                do
                    local P2 = ns.ProfPlan
                    local read = nil
                    if type(P2) == "table" then read = call(P2.CheapestToBuy, input) end
                    local buyable = {}
                    if type(read) == "table" then
                        for _, r in ipairs(read) do
                            if type(r) == "table" and text(r.recipe) then buyable[r.recipe] = true end
                        end
                    end
                    for _, row in ipairs(rows) do
                        if row.group == 3 and buyable[row.recipe] then
                            local recipe = row.recipe
                            row.onBuy = function()
                                if buyState.recipe == recipe then
                                    buyState = { recipe = nil }
                                else
                                    buyState = { recipe = recipe }
                                end
                                if drawAgain then drawAgain() end
                            end
                        end
                    end
                    if buyState.recipe ~= nil then
                        buy = D.BuyList(input, buyState.recipe)
                        if buy == nil then buyState = { recipe = nil } end
                    end
                end
                -- Section 449: a recipe row's click shows the recipe
                -- in the game's own window, while the client can
                -- select one (c.selectRecipe, a CLIENT NEED). The
                -- recipe's number comes from the window's own read;
                -- a recipe it does not number gets no click.
                if type(client.selectRecipe) == "function" then
                    for _, row in ipairs(rows) do
                        local id = ids[row.recipe]
                        if whole(id) then
                            row.onSelect = function() ask("selectRecipe", id) end
                        end
                    end
                end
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
                if not nextStep.empty then makeNow = D.MakeNow(nextStep, input) end
                local done = D.DoneFor(nextStep, input, routeLabel())
                -- E-54: the Make button's click — a craft step with
                -- an honest count (D.MakeCrafts) and the recipe's
                -- number from the window's own read. The click asks
                -- c.craftRecipe once (section 234: only from the
                -- click, never from a redraw, a finish or a timer);
                -- a refusal (in combat, no such call) is the client's
                -- own answer and asks nothing.
                if not nextStep.empty and nextStep.kind == "craft" then
                    local crafts = D.MakeCrafts(nextStep, input)
                    local id = nil
                    if text(nextStep.recipe) then id = ids[nextStep.recipe] end
                    if crafts ~= nil and crafts >= 1 and whole(id) then
                        nextStep.makeCount = crafts
                        nextStep.onMake = function() ask("craftRecipe", id, crafts) end
                    end
                end
                local extra = extraLines({ makeNow = makeNow, done = done })
                -- The goal view: this profession's first saved crafting
                -- goal (char settings.goals, read through the store as
                -- the other saved reads are). Section 1172: the
                -- stepper saves through ItemGoals.Set (the recipe kept,
                -- so the goal stays a make goal) and the block's remove
                -- button through ItemGoals.Remove — the same store the
                -- goal word uses. After a save the window is drawn
                -- again from the store, so what stands is always what
                -- is saved: a count the store refused is never shown
                -- as the goal. Without the write surface the count
                -- stands as a plain line, as it did before.
                local goal = nil
                local G = ns.ItemGoals
                if type(G) == "table" and text(G.PATH) then
                    goal = D.Goal(input, saved("char", G.PATH))
                end
                local goalMore = nil
                if goal then
                    if type(G.Set) == "function" then
                        goal.onChange = function(v)
                            if whole(v) then
                                local okCall, okSet = pcall(G.Set, k, goal.item, v, goal.recipe)
                                if okCall and okSet == true then goalChanged() end
                            end
                            if drawAgain then drawAgain() end
                        end
                    end
                    if type(G.Remove) == "function" then
                        goal.onRemove = function()
                            local okCall, okSet = pcall(G.Remove, k, goal.item)
                            if okCall and okSet == true then goalChanged() end
                            if drawAgain then drawAgain() end
                        end
                    end
                    local goalLines = 0
                    if type(goal.problems) == "table" then goalLines = #goal.problems end
                    if goal.done then goalLines = goalLines + 1 end
                    if goal.onRemove then goalLines = goalLines + 1 end
                    local goalMats = 0
                    if type(goal.rows) == "table" then goalMats = #goal.rows end
                    goalMore = { mats = goalMats, lines = goalLines }
                end
                local buyMore = nil
                if buy then buyMore = { rows = #buy.rows, lines = 1 } end
                local height = D.Height(rows, pick, { bar = D.HasSkill(prof, skill, max), todo = #todo,
                    lines = #extra, goal = goalMore, buy = buyMore, make = nextStep.onMake ~= nil })
                local point, width = slot(height)
                return { prof = prof, skill = skill, max = max, next = nextStep, rows = rows, pick = pick,
                    todo = todo, height = height, width = width or D.WIDTH, point = point,
                    makeNow = makeNow, done = done, goal = goal, buy = buy, reading = reading }
            end

            -- Fault 20: while the plan's reading is outstanding, the
            -- panel redraws on the readers' own settle until it lands,
            -- a bounded number of tries, so the Next step block fills
            -- in on its own instead of standing on the not-read line.
            local retryCancel = nil
            local retriesLeft = 0
            local function cancelRetry()
                if retryCancel then retryCancel() end
                retryCancel = nil
            end
            local function settleSeconds()
                local RB = ns.RecipeBook
                if type(RB) == "table" and type(RB.SETTLE) == "number" and RB.SETTLE > 0 then
                    return RB.SETTLE
                end
                return 1
            end

            local function draw()
                model = build()
                host.draw(D.View(model), D.Plain(model), function() end)
                -- Each open: the profession window may have moved, and the
                -- list may be longer or shorter than last time.
                host.place(model.point, model.width, model.height)
                if model.reading and retriesLeft > 0 and retryCancel == nil
                    and type(ctx.sched) == "table" and type(ctx.sched.after) == "function" then
                    retryCancel = ctx.sched:after(D.NAME, settleSeconds(), function()
                        retryCancel = nil
                        if model == nil or not host.shown() then return end
                        retriesLeft = retriesLeft - 1
                        draw()
                    end)
                end
            end
            drawAgain = draw

            local function hide()
                cancelRetry()
                retriesLeft = 0
                model = nil
                host.show(false)
            end

            ctx.bus:on(D.NAME, "TRADE_SKILL_SHOW", function()
                if ctx.settings:get(D.SETTING) == false then
                    hide()
                    return
                end
                retriesLeft = D.READ_TRIES
                draw()
                host.show(true)
            end)
            ctx.bus:on(D.NAME, "TRADE_SKILL_LIST_UPDATE", function()
                if model == nil or not host.shown() then return end
                retriesLeft = D.READ_TRIES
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
