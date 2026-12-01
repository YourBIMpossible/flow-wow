local _, ns = ...

-- Skill boosters (Items/SkillBoosters.lua), end to end, on the whole add-on
-- loaded on a fake client. The real entry: the item tooltip. A "+N skill"
-- book is read from its English tooltip text (client.itemLines; no item is
-- registered by ID yet) and the player's skill from client.skillRanks; the
-- tooltip gets one line of advice on when to use it. Advice only: nothing
-- is used, sold or moved. Made-up items. Not tested in game.
--
-- The numbers: +2 Mining up to a maximum of 15, so the best rank to use it
-- at is 15 - 2 = 13.

local tests = {}

local BOOK, ROCK = 9001, 9002
local INFO = {
    [BOOK] = { name = "Miner's Notes", quality = 1, sellPrice = 10 },
    [ROCK] = { name = "Plain Rock", quality = 1, sellPrice = 1 },
}
local NOW = 1700000000
-- Twin's CH1 (lead section 1091): the words are the module's own (SB.SAY).
local SAY = ns.SkillBoosters.SAY
local function text(l)
    if l == nil then return nil end
    return l.text
end
local COLOUR = { 1, 0.82, 0.25 }

-- ranks: the skillRanks map, or false for skills not read.
local function boot(ranks)
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setScreen(1024, 768)
    c.setClock(NOW)
    c.setItemInfo(INFO)
    c.setBagItems({ { item = BOOK, count = 1 }, { item = ROCK, count = 1 } })
    c.setItemLines(BOOK, { "Miner's Notes", "Use: Increases your Mining skill by 2, up to a maximum of 15." })
    c.setItemLines(ROCK, { "Plain Rock", "A rock." })
    if ranks ~= false then c.setSkillRanks(ranks) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

-- The booster's line on an item's tooltip (the title's, in its colour), or nil.
local function tip(c, item)
    local head = ns.id.title .. ": "
    for _, l in ipairs(c.showItemTooltip(item)) do
        if type(l.text) == "string" and l.text:sub(1, #head) == head
            and l.r == COLOUR[1] and l.g == COLOUR[2] and l.b == COLOUR[3] then return l end
    end
    return nil
end

local function noneActs(t, c)
    t.eq(#c.soldSlots, 0, "nothing sold")
    t.eq(c.equipCalls, 0, "nothing equipped")
    t.eq(#c.bagItems(), 2, "the bags as they were")
end

tests["skill boosters e2e: at the best rank the tooltip says use it now"] = function(t)
    local c = boot({ Mining = { rank = 13, max = 75 } })
    local l = tip(c, BOOK)
    t.eq(text(l), ns.id.title .. ": " .. SAY.use:format("Mining", 13, 2))
    local rgb = nil
    if l then rgb = { l.r, l.g, l.b } end
    t.eq(rgb, COLOUR)
    noneActs(t, c)
end

tests["skill boosters e2e: below the best rank the tooltip says keep it"] = function(t)
    local c = boot({ Mining = { rank = 5, max = 75 } })
    local l = tip(c, BOOK)
    t.eq(text(l), ns.id.title .. ": " .. SAY.hold:format("Mining", 13, 5))
    noneActs(t, c)
end

tests["skill boosters e2e: at the cap the tooltip says it does nothing"] = function(t)
    local c = boot({ Mining = { rank = 15, max = 75 } })
    local l = tip(c, BOOK)
    t.eq(text(l), ns.id.title .. ": " .. SAY.capped:format("Mining", 15))
end

tests["skill boosters e2e: a skill not learned says learn it first"] = function(t)
    local c = boot({ Herbalism = { rank = 40, max = 75 } })
    local l = tip(c, BOOK)
    t.eq(text(l), ns.id.title .. ": " .. SAY.learn:format("Mining"))
end

tests["skill boosters e2e: an item that is no booster gets no line"] = function(t)
    local c = boot({ Mining = { rank = 13, max = 75 } })
    t.eq(tip(c, ROCK), nil, "plain text: no advice")
    t.eq(tip(c, 9999), nil, "an item never read: no advice")
    noneActs(t, c)
end

-- With the skills not read at all (skillRanks gives nil, a first guess not
-- seen in game), "learn Mining first" would be wrong for a player who has
-- Mining. SB.Facts keeps nothing on unread skills; the tooltip says nothing.
tests["skill boosters e2e: skills not read give no advice, never \"learn first\""] = function(t)
    local c = boot(false)
    t.eq(tip(c, BOOK), nil, "no guess about the skill")
end

-- Twin's CH3 (lead section 1091): the advisor is asked when it is wanted,
-- under pcall (Items/Repair.lua :221-232), not needed to start: without
-- one, or with one that raises, the tooltip line works as before.
-- Fails before: "advisor" was in the module's needs.
tests["skill boosters: the module starts with no advisor, and an advisor that raises costs nothing"] = function(t)
    local SB = ns.SkillBoosters
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, {})
    c.setItemInfo(INFO)
    c.setBagItems({ { item = BOOK, count = 1 } })
    c.setItemLines(BOOK, { "Miner's Notes", "Use: Increases your Mining skill by 2, up to a maximum of 15." })
    c.setSkillRanks({ Mining = { rank = 13, max = 75 } })
    local k = ns.Kernel({}, c)
    SB.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(SB.EVERY + 1, 4)
    t.eq((k:ModuleState(SB.NAME)), "started", "started with no advisor")
    t.eq(text(tip(c, BOOK)), ns.id.title .. ": " .. SB.SAY.use:format("Mining", 13, 2), "the tooltip line still")
    local c2 = ns.make.fakeClient()
    c2.setSaved(ns.id.accountDB, {})
    c2.setSaved(ns.id.charDB, {})
    c2.setItemInfo(INFO)
    c2.setBagItems({ { item = BOOK, count = 1 } })
    c2.setItemLines(BOOK, { "Miner's Notes", "Use: Increases your Mining skill by 2, up to a maximum of 15." })
    c2.setSkillRanks({ Mining = { rank = 13, max = 75 } })
    local k2 = ns.Kernel({}, c2)
    local asked = 0
    k2:Module({ name = "advisor", provides = {
        Add = function() asked = asked + 1; error("test: Add raises") end,
        Remove = function() error("test: Remove raises") end,
    } })
    SB.Declare(k2)
    k2:Boot()
    c2.fire("ADDON_LOADED", ns.id.addon); c2.fire("PLAYER_LOGIN"); c2.fire("PLAYER_ENTERING_WORLD")
    local before = k2.problems:count()
    c2.advance(SB.EVERY + 1, 4)
    t.ok(asked >= 1, "the advisor was asked")
    t.eq(k2.problems:count(), before, "its raise is no problem of ours")
end

return tests
