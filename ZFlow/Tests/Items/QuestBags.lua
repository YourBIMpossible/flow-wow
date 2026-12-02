local _, ns = ...

-- Tests for ZFlow/Items/QuestBags.lua (S41): quest items in the bags.
-- Pure parts only; the whole add-on path is Tests/E2E/QuestBags.lua.
-- Unknown or unreadable data says nothing: never a guess.

local Q = ns.QuestBags
local tests = {}

local GNOLL = "Gnoll Paw"
local WOOD = "Bundle of Wood"
local PAW_ID, WOOD_ID = 725, 13872

local function row(id, title, objectives, complete)
    return { id = id, title = title, complete = complete == true, objectives = objectives or {} }
end

tests["quest bags: an item objective's name is read from its text"] = function(t)
    t.eq(Q.ObjectiveItem("Gnoll Paw: 3/8"), GNOLL)
    t.eq(Q.ObjectiveItem("Bundle of Wood: 0/1"), WOOD)
    t.eq(Q.ObjectiveItem("Speak with Marshal Dughan"), nil, "no count")
    t.eq(Q.ObjectiveItem(nil), nil, "no text")
    t.eq(Q.ObjectiveItem(": 1/2"), nil, "no name")
end

tests["quest bags: learning keeps which quests asked for each item"] = function(t)
    local owners = {}
    Q.Learn(owners, { row(1, "A", { { text = "Gnoll Paw: 3/8", done = false } }),
                      row(2, "B", { { text = "Gnoll Paw: 0/2", done = false }, { done = false } }) })
    t.eq(owners, { [GNOLL] = { [1] = "A", [2] = "B" } })
    Q.Learn(owners, nil)
    t.eq(owners, { [GNOLL] = { [1] = "A", [2] = "B" } }, "an unread log changes nothing")
end

local function bag(name, classID)
    return { { name = name, classID = classID } }
end

tests["quest bags: a quest item whose only quest was handed in is a leftover"] = function(t)
    local owners = { [GNOLL] = { [1] = "A" } }
    local done = function(id) return id == 1 end
    t.eq(Q.Leftovers(owners, {}, bag(GNOLL, 12), done), { GNOLL })
    t.eq(Q.LeftoverText({ GNOLL }), "Gnoll Paw is left over from a finished quest: you can sell or destroy it.")
    t.eq(Q.LeftoverText({ GNOLL, "Murloc Eye" }),
        "Gnoll Paw, Murloc Eye are left over from finished quests: you can sell or destroy them.")
    t.eq(Q.LeftoverText({}), nil)
end

tests["quest bags: no leftover when anything is not known or still wanted"] = function(t)
    local owners = { [GNOLL] = { [1] = "A", [2] = "B" } }
    local both = function() return true end
    t.eq(Q.Leftovers(owners, { row(2, "B") }, bag(GNOLL, 12), both), {}, "another quest in the log wants it")
    t.eq(Q.Leftovers(owners, {}, bag(GNOLL, 12), function(id) return id == 1 end), {}, "one quest not handed in")
    t.eq(Q.Leftovers(owners, {}, bag(GNOLL, 12), function() return nil end), {}, "hand-in not known")
    t.eq(Q.Leftovers(owners, {}, bag(GNOLL, nil), both), {}, "kind not read")
    t.eq(Q.Leftovers(owners, {}, bag(GNOLL, 7), both), {}, "not a quest item")
    t.eq(Q.Leftovers({}, {}, bag(GNOLL, 12), both), {}, "never seen asked for")
    t.eq(Q.Leftovers(owners, nil, bag(GNOLL, 12), both), {}, "log not read")
    t.eq(Q.Leftovers(owners, {}, nil, both), {}, "bags not read")
end

tests["quest bags: an objective item the open vendor sells is a buy line"] = function(t)
    local log = { row(5, "Stormwind Errand", { { text = "Bundle of Wood: 0/1", done = false } }) }
    local wares = { { name = WOOD }, { name = "Simple Flour" } }
    t.eq(Q.ToBuy(log, wares), { { item = WOOD, quest = "Stormwind Errand" } })
    t.eq(Q.BuyText(Q.ToBuy(log, wares)), "Buy Bundle of Wood for the quest Stormwind Errand. A trade goods vendor sells it.")
    t.eq(Q.BuyText({}), nil)
end

tests["quest bags: no buy line for a done objective, a finished quest, or unread wares"] = function(t)
    local doneObj = { row(5, "S", { { text = "Bundle of Wood: 1/1", done = true } }) }
    t.eq(Q.ToBuy(doneObj, { { name = WOOD } }), {}, "objective done")
    local complete = { row(5, "S", { { text = "Bundle of Wood: 0/1", done = false } }, true) }
    t.eq(Q.ToBuy(complete, { { name = WOOD } }), {}, "quest complete")
    local open = { row(5, "S", { { text = "Bundle of Wood: 0/1", done = false } }) }
    t.eq(Q.ToBuy(open, nil), {}, "wares not read")
    t.eq(Q.ToBuy(open, { {} }), {}, "a ware with no name")
    t.eq(Q.ToBuy(nil, { { name = WOOD } }), {}, "log not read")
end

tests["quest bags: a ware's name comes from item facts, else the link"] = function(t)
    t.eq(Q.WareName({ item = "|cffffffff|Hitem:13872::|h[Bundle of Wood]|h|r" }, function() return nil end), WOOD)
    t.eq(Q.WareName({ item = WOOD_ID }, function() return { name = WOOD } end), WOOD)
    t.eq(Q.WareName({ item = PAW_ID }, function() return nil end), nil, "nothing known")
    t.eq(Q.WareName({}, function() return { name = WOOD } end), nil, "no item")
end

-- Parity row C-10 (lead section 664): for each quest item in the bags, why
-- you hold it and what to do with it. As Flow's Modules/Quests/QuestBags.lua
-- (QG.QuestOf :55-63: the quest an item is for, a finished one first; its
-- answers turnin, finish and sell). Fails before: there is no Q.Answers.
tests["quest bag answers: hand in, keep or drop, each with its quest"] = function(t)
    local owners = { [GNOLL] = { [1] = "Gnoll Trouble" }, ["Murloc Eye"] = { [2] = "Eyes" },
                     ["Old Key"] = { [3] = "The Key" } }
    local rows = { row(1, "Gnoll Trouble", { { text = "Gnoll Paw: 8/8", done = true } }, true),
                   row(2, "Eyes", { { text = "Murloc Eye: 2/8", done = false } }) }
    local bags = { { name = GNOLL, classID = 12 }, { name = "Murloc Eye", classID = 12 },
                   { name = "Old Key", classID = 12 }, { name = "Linen Cloth", classID = 7 } }
    local done = function(id) return id == 3 end
    t.eq(Q.Answers(owners, rows, bags, done), {
        { item = GNOLL, answer = "handIn", quest = "Gnoll Trouble", questId = 1 },
        { item = "Murloc Eye", answer = "keep", quest = "Eyes", questId = 2 },
        { item = "Old Key", answer = "drop", quest = "The Key", questId = 3 },
    }, "no row for what is no quest item")
end

tests["quest bag answers: a finished quest comes before one in progress, and an item is said once"] = function(t)
    local owners = { [GNOLL] = { [1] = "A", [2] = "B" } }
    local rows = { row(1, "A", { { text = "Gnoll Paw: 3/8", done = false } }),
                   row(2, "B", { { text = "Gnoll Paw: 2/2", done = true } }, true) }
    local bags = { { name = GNOLL, classID = 12 }, { name = GNOLL, classID = 12 } }
    t.eq(Q.Answers(owners, rows, bags, function() return nil end),
        { { item = GNOLL, answer = "handIn", quest = "B", questId = 2 } })
end

tests["quest bag answers: what is not known is said to be not known, never guessed"] = function(t)
    local bags = { { name = GNOLL, classID = 12 } }
    t.eq(Q.Answers({}, {}, bags, function() return true end), { { item = GNOLL, answer = "unknown" } },
        "no quest ever seen asking for it")
    local owners = { [GNOLL] = { [1] = "A" } }
    t.eq(Q.Answers(owners, {}, bags, function() return nil end),
        { { item = GNOLL, answer = "unknown", quest = "A", questId = 1 } }, "left the log, hand-in not known")
    t.eq(Q.Answers(owners, {}, bags, function() return false end)[1].answer, "unknown", "left the log, not handed in")
    t.eq(Q.Answers(owners, nil, bags, function() return true end), {}, "log not read: nothing")
    t.eq(Q.Answers(owners, {}, nil, function() return true end), {}, "bags not read: nothing")
    t.eq(Q.Answers(owners, {}, { { name = GNOLL } }, function() return true end), {}, "item kind not read")
    t.eq(Q.Answers(owners, {}, bags, nil), {}, "no hand-in read")
end

tests["quest bag answers: a quest that failed is no hand-in"] = function(t)
    local owners = { [GNOLL] = { [1] = "A" } }
    local failed = row(1, "A", { { text = "Gnoll Paw: 8/8", done = true } }, true)
    failed.failed = true
    t.eq(Q.Answers(owners, { failed }, { { name = GNOLL, classID = 12 } }, function() return nil end)[1].answer,
        "keep")
end

tests["quest bag answers: the line for each answer, and the hand-in prompt"] = function(t)
    t.eq(Q.AnswerLine({ item = GNOLL, answer = "handIn", quest = "Gnoll Trouble" }),
        "Gnoll Paw: for Gnoll Trouble, which is ready to hand in. Hand it in.")
    t.eq(Q.AnswerLine({ item = GNOLL, answer = "keep", quest = "Gnoll Trouble" }),
        "Gnoll Paw: for Gnoll Trouble, still in progress. Keep it.")
    t.eq(Q.AnswerLine({ item = GNOLL, answer = "drop", quest = "Gnoll Trouble" }),
        "Gnoll Paw: left over from Gnoll Trouble, which you handed in. You can sell or destroy it.")
    t.eq(Q.AnswerLine({ item = GNOLL, answer = "unknown" }),
        "Gnoll Paw: a quest item, but which quest it is for is not known.")
    t.eq(Q.AnswerLine({ item = GNOLL, answer = "unknown", quest = "A" }),
        "Gnoll Paw: for A, which is not in your log; whether you handed it in is not known.")
    t.eq(Q.AnswerLine(nil), nil)
    -- C-10 CHANGES-2 (lead section 734): said with the bags nearly full
    -- (3 free or fewer), not with 4.
    t.eq(Q.HandInText({ { item = GNOLL, answer = "handIn", quest = "Gnoll Trouble" },
                        { item = "Murloc Eye", answer = "keep", quest = "Eyes" } }, 3),
        "Gnoll Paw is for Gnoll Trouble, which is ready to hand in.")
    t.eq(Q.HandInText({ { item = GNOLL, answer = "handIn", quest = "A" },
                        { item = "Eye", answer = "handIn", quest = "B" } }, 0),
        "Hand in Gnoll Paw (A), Eye (B). Go back to the quest giver.")
    t.eq(Q.HandInText({ { item = GNOLL, answer = "handIn", quest = "A" } }, 4), nil, "4 free: not said")
    t.eq(Q.HandInText({ { item = GNOLL, answer = "keep", quest = "A" } }), nil)
    t.eq(Q.HandInText(nil), nil)
end

-- Parity row C-11 (lead section 603): an item an open objective still needs,
-- seen at the auction house and not known sold by a vendor, gets a buy line
-- (Flow Modules/Quests/QuestBuy.lua QB.Steps / QB.Line). Words only.
-- Fails before: there is no Q.AuctionBuys or Q.AuctionText.
local function itemOf(quest, i)
    if quest == 1 and i == 1 then return PAW_ID end
    if quest == 2 and i == 1 then return WOOD_ID end
    return nil
end

tests["quest bags auction: a needed item seen at the auction house, no vendor known"] = function(t)
    local rows = { row(1, "Paws", { { text = "Gnoll Paw: 3/8", done = false } }) }
    local list = Q.AuctionBuys(rows, itemOf, function(id) return id == PAW_ID and 140 or nil end,
        function() return false end)
    t.eq(list, { { item = GNOLL, quest = "Paws", left = 5, price = 140 } })
end

tests["quest bags auction: no price, a vendor sells it, done or unknown item - nothing"] = function(t)
    local rows = { row(1, "Paws", { { text = "Gnoll Paw: 3/8", done = false } }),
                   row(2, "Wood", { { text = "Bundle of Wood: 0/1", done = false } }),
                   row(3, "Odd", { { text = "Odd Thing: 0/1", done = false } }),
                   row(4, "Done", { { text = "Gnoll Paw: 8/8", done = true } }) }
    local function price(id) return id == WOOD_ID and 50 or nil end
    local function vendor(id) return id == WOOD_ID end
    t.eq(Q.AuctionBuys(rows, itemOf, price, vendor), {}, "paw: no price; wood: vendor; odd: no id")
    t.eq(Q.AuctionBuys(nil, itemOf, price, vendor), {})
    t.eq(Q.AuctionBuys(rows, nil, price, vendor), {})
end

tests["quest bags auction: the line names the first, counts the rest"] = function(t)
    local coin = function(c) return c .. "c" end
    t.eq(Q.AuctionText({ { item = GNOLL, quest = "Paws", left = 5, price = 140 } }, coin),
        "Buy 5 Gnoll Paw at the auction house for the quest Paws. Last price seen: about 140c each, 700c for all of them.")
    t.eq(Q.AuctionText({ { item = GNOLL, quest = "Paws", left = 5, price = 140 },
                         { item = WOOD, quest = "Wood", left = 1, price = 50 } }, coin),
        "Buy 5 Gnoll Paw at the auction house for the quest Paws. Last price seen: about 140c each, 700c for all of them. 1 more item too.")
    t.eq(Q.AuctionText({}, coin), nil)
end

-- C-10 slice 1 (lead section 1021): the answers in groups, hand in first,
-- then drop, keep, unknown; slots per group are the bag's quest-item
-- stacks of that group's items. Empty groups are left out.
tests["quest bags: answers are grouped hand in, drop, keep, unknown, with slots"] = function(t)
    local answers = {
        { item = "Kept", answer = Q.KEEP, quest = "K" },
        { item = GNOLL, answer = Q.HAND_IN, quest = "A" },
        { item = "Odd", answer = Q.UNKNOWN },
        { item = WOOD, answer = Q.HAND_IN, quest = "B" },
    }
    local b = {
        { name = GNOLL, classID = 12 }, { name = GNOLL, classID = 12 }, { name = WOOD, classID = 12 },
        { name = "Kept", classID = 12 }, { name = "Odd", classID = 12 }, { name = GNOLL, classID = 7 }, {},
    }
    local g = Q.Group(answers, b)
    t.eq(#g, 3, "no drop group: none to drop")
    t.eq(g[1].answer, Q.HAND_IN); t.eq(g[1].slots, 3, "two paw stacks and one wood")
    t.eq(#g[1].rows, 2); t.eq(g[1].rows[1].item, GNOLL, "bag order kept inside a group")
    t.eq(g[2].answer, Q.KEEP); t.eq(g[2].slots, 1)
    t.eq(g[3].answer, Q.UNKNOWN); t.eq(g[3].slots, 1)
    t.eq(Q.Group({}, b), {})
    t.eq(Q.Group(nil, b), {})
    t.eq(Q.Group(answers, nil)[1].slots, 0, "an unread bag counts no slots")
end

tests["quest bags: the list is a head per group, then a line per item"] = function(t)
    local answers = {
        { item = GNOLL, answer = Q.HAND_IN, quest = "A" },
        { item = WOOD, answer = Q.DROP, quest = "B" },
    }
    local g = Q.Group(answers, { { name = GNOLL, classID = 12 }, { name = WOOD, classID = 12 },
                                 { name = WOOD, classID = 12 } })
    t.eq(Q.ListLines(g), {
        Q.HEADS[Q.HAND_IN]:format(1, "slot"), "  " .. Q.AnswerLine(answers[1]),
        Q.HEADS[Q.DROP]:format(2, "slots"), "  " .. Q.AnswerLine(answers[2]),
    })
    t.eq(Q.ListLines({}), { Q.LIST_NONE })
    t.eq(Q.ListLines(nil), { Q.LIST_NONE })
end

tests["quest bags: the list words are our own"] = function(t)
    t.eq(Q.WORD, "questbags")
    t.eq(Q.HEADS[Q.HAND_IN], "Ready to hand in (%d %s):")
    t.eq(Q.HEADS[Q.DROP], "Left over, safe to sell or destroy (%d %s):")
    t.eq(Q.HEADS[Q.KEEP], "Still needed (%d %s):")
    t.eq(Q.HEADS[Q.UNKNOWN], "Not known (%d %s):")
    t.eq(Q.LIST_NONE, "no quest items in your bags.")
    t.eq(Q.HELP, "lists the quest items in your bags and what to do with each")
end

-- C-10 slice 1 CHANGES-1 nit (a), lead section 1028: inside a group the
-- items with most slots come first, ties in bag order (as Flow b657e6e5
-- Modules/Quests/QuestBags.lua:174-176).
tests["quest bags: rows in a group go most slots first, ties in bag order"] = function(t)
    local answers = {
        { item = GNOLL, answer = Q.HAND_IN, quest = "A" },
        { item = "Tusk", answer = Q.HAND_IN, quest = "C" },
        { item = WOOD, answer = Q.HAND_IN, quest = "B" },
    }
    local b = { { name = GNOLL, classID = 12 }, { name = "Tusk", classID = 12 },
                { name = WOOD, classID = 12 }, { name = WOOD, classID = 12 } }
    local rows = Q.Group(answers, b)[1].rows
    t.eq({ rows[1].item, rows[2].item, rows[3].item }, { WOOD, GNOLL, "Tusk" })
end

-- Nit (c): the word before the module has started says so.
tests["quest bags: the word before start says it is not ready yet"] = function(t)
    local said = {}
    local k = { client = { print = function(s) said[#said + 1] = s end } }
    function k:Module() end
    local diag = { commands = {}, help = {} }
    Q.Declare(k, diag)
    diag.commands[Q.WORD]("")
    t.eq(said, { ns.id.title .. ": " .. Q.NOT_READY })
    t.eq(Q.NOT_READY, "the quest bag list is not ready yet; try again in a moment.")
end

-- C-10 slice 2 (lead section 1025): how many bag slots a hand-in frees.
-- Only stacks whose count came from the bag read and is at least 1 are
-- counted; no count, no line.
tests["quest bags: slots a hand-in frees are its items' read stacks"] = function(t)
    local answers = {
        { item = GNOLL, answer = Q.HAND_IN, questId = 1, quest = "A" },
        { item = WOOD, answer = Q.KEEP, questId = 2, quest = "B" },
        { item = "Tusk", answer = Q.HAND_IN, questId = 3, quest = "C" },
    }
    local b = {
        { name = GNOLL, classID = 12, count = 5 }, { name = GNOLL, classID = 12, count = 1 },
        { name = WOOD, classID = 12, count = 1 }, { name = "Tusk", classID = 12 },
        { name = "Tusk", classID = 12, count = 0 }, { name = GNOLL, classID = 7, count = 3 },
    }
    t.eq(Q.SlotsFreed(answers, b), { [1] = 2 }, "keep is not freed; Tusk has no count read")
    t.eq(Q.SlotsFreed(nil, b), {})
    t.eq(Q.SlotsFreed(answers, nil), {})
end

tests["quest bags: the frees line is ours, and none without a count"] = function(t)
    t.eq(Q.FREES, "Hand in the quest to free %d bag %s.")
    t.eq(Q.FreesLine(1), "Hand in the quest to free 1 bag slot.")
    t.eq(Q.FreesLine(2), "Hand in the quest to free 2 bag slots.")
    t.eq(Q.FreesLine(0), nil)
    t.eq(Q.FreesLine(nil), nil)
    t.eq(Q.FreesLine(0 / 0), nil)
    t.ok(not Q.FREES:find("Handing it in", 1, true), "not Flow's sentence (QuestBags.lua:244)")
end

return tests
