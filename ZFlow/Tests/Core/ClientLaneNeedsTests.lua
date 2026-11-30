-- Two client calls lanes asked for (lead section 967). The real client over
-- a hand-built environment; ClientFake's own version of openChat after.
--   c.questDifficultyColor(level) -> { r, g, b } | nil   (C-13, Zen:
--     the game's GetQuestDifficultyColor(level); a read only)
--   c.openChat(text) -> true | false   (B-51, Twin: the game's
--     ChatFrame_OpenChat(text) puts the text in the chat box for the
--     player to send or drop; nothing is sent here)
-- Needs game test: both calls are first guesses on 16001.
local _, ns = ...

local tests = {}

local function client(env) return ns.make.client(env) end

tests["c.questDifficultyColor: the game's colour for a level, or not known"] = function(t)
    local asked
    local c = client({ GetQuestDifficultyColor = function(level)
        asked = level
        return { r = 1, g = 0.5, b = 0.25, font = "QuestDifficulty_Difficult" }
    end })
    t.ok(type(c.questDifficultyColor) == "function", "the call is there")
    if type(c.questDifficultyColor) ~= "function" then return end
    t.eq(c.questDifficultyColor(16), { r = 1, g = 0.5, b = 0.25 }, "only the three numbers")
    t.eq(asked, 16, "asked for that level")
    t.eq(client({}).questDifficultyColor(16), nil, "no such call: not known")
    t.eq(client({ GetQuestDifficultyColor = function() error("no") end }).questDifficultyColor(16), nil, "raised")
    t.eq(client({ GetQuestDifficultyColor = function() return "yellow" end }).questDifficultyColor(16), nil, "not a table")
    t.eq(client({ GetQuestDifficultyColor = function() return { r = 1, g = 1 } end }).questDifficultyColor(16), nil,
        "a number missing: not known, never a colour of ours")
    local called = false
    local c2 = client({ GetQuestDifficultyColor = function() called = true; return { r = 1, g = 1, b = 1 } end })
    t.eq(c2.questDifficultyColor(nil), nil, "no level")
    t.eq(c2.questDifficultyColor("16"), nil, "a level that is not a number")
    t.eq(called, false, "the game is not asked without a level")
end

tests["c.openChat: the text goes in the chat box and nothing is sent"] = function(t)
    local opened, sent = {}, 0
    local c = client({
        ChatFrame_OpenChat = function(text) opened[#opened + 1] = text end,
        SendChatMessage = function() sent = sent + 1 end,
    })
    t.ok(type(c.openChat) == "function", "the call is there")
    if type(c.openChat) ~= "function" then return end
    t.eq(c.openChat("Who has quests for this run?"), true)
    t.eq(opened, { "Who has quests for this run?" }, "handed to the chat box as written")
    t.eq(sent, 0, "nothing sent for the player")
    t.eq(c.openChat(""), false, "no words")
    t.eq(c.openChat(nil), false, "not text")
    t.eq(#opened, 1, "the chat box is not opened for no words")
    t.eq(client({}).openChat("hello"), false, "no such call: says so")
    t.eq(client({ ChatFrame_OpenChat = function() error("no") end }).openChat("hello"), false, "raised: says so")
end

tests["fake client: openChat keeps what was put in the chat box"] = function(t)
    local c = ns.make.fakeClient()
    t.ok(type(c.openChat) == "function", "the fake has it")
    if type(c.openChat) ~= "function" then return end
    t.eq(c.chatBox, nil, "nothing at first")
    t.eq(c.openChat("Who has quests for this run?"), true)
    t.eq(c.chatBox, "Who has quests for this run?")
    t.eq(c.openChat(""), false)
    t.eq(c.chatBox, "Who has quests for this run?", "no words: the box is left alone")
end

return tests
