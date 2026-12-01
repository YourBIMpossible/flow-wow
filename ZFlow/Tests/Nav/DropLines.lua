local _, ns = ...
-- Parity row A2-12 (lead section 794): a step with no place says which mobs
-- drop what it needs and how often, as Flow's Modules/Nav/Goals.lua
-- (ns.quests.DropRate :440, MobLines :452), but from the player's own loot
-- record (Items/Drops.lua, char "learned.drops"), never a table or another
-- add-on's rate. A share is said only from Drops.MIN_SAMPLES loots of that
-- creature on; below it, the counts. A mob's level comes from the caller
-- (the player's own Questie). Made-up mobs and items. Not tested in game.
-- Fails before: no such file.
local tests = {}

local function DL() return ns.Nav and ns.Nav.DropLines end

local PAW = 3001
local BOOK = {
    [101] = { name = "Gnoll Brute", looted = 40, items = { [PAW] = { count = 5, times = 4 } } },
    [102] = { name = "Gnoll Runt", looted = 12, items = { [PAW] = { count = 3, times = 3 } } },
    [103] = { name = "Wolf", looted = 50, items = { [9] = { count = 1, times = 1 } } },
}
local function nameOf(key) if key == PAW then return "Gnoll Paw" end return "Other" end

tests["drop lines: the mobs that dropped the item for you, most often first"] = function(t)
    t.eq(type(DL()), "table", "loaded")
    if type(DL()) ~= "table" then return end
    local rows = DL().Rows(BOOK, "Gnoll Paw", nameOf)
    t.eq(#rows, 2, "the wolf never dropped it")
    t.eq({ rows[1].npc, rows[1].name, rows[1].times, rows[1].looted }, { 101, "Gnoll Brute", 4, 40 })
    t.eq(rows[1].share, 10, "40 loots: a share, in percent")
    t.eq(rows[2].share, nil, "12 loots: too few for a share")
    t.eq(DL().Rows(BOOK, "Nothing", nameOf), {})
    t.eq(DL().Rows(nil, "Gnoll Paw", nameOf), {})
end

tests["drop lines: the words, with a level when known"] = function(t)
    if type(DL()) ~= "table" then return t.ok(false, "not loaded") end
    local rows = DL().Rows(BOOK, "Gnoll Paw", nameOf)
    local function levelOf(npc) if npc == 101 then return 12, 14 end return nil end
    local lines = DL().Lines(rows, levelOf)
    t.eq(lines[1], "Gnoll Brute (level 12-14): 4 of your 40 loots (10%)")
    t.eq(lines[2], "Gnoll Runt: 3 of your 12 loots")
    t.eq(DL().Lines({}, levelOf), {}, "none: no lines")
    local many = {}
    for i = 1, 8 do many[i] = { npc = i, name = "Mob " .. i, times = 1, looted = 2 } end
    -- Lead section 808: past MAX, one more line says how many are left out
    -- (as Flow's Goals.lua:467-469); our own words.
    local lines8 = DL().Lines(many, nil)
    t.eq(#lines8, DL().MAX + 1, "MAX lines, then how many more")
    t.eq(lines8[DL().MAX + 1], "2 more mobs also drop it")
    t.eq(#DL().Lines({ many[1], many[2] }, nil), 2, "under MAX: no such line")
    local six = {}
    for i = 1, DL().MAX do six[i] = many[i] end
    t.eq(#DL().Lines(six, nil), DL().MAX, "exactly MAX: no such line")
    -- Nit: a level is shown only when it is above 0.
    local function zero() return 0, 0 end
    t.eq(DL().Lines({ many[1] }, zero)[1], "Mob 1: 1 of your 2 loots", "level 0: none shown")
    local function low() return 0, 5 end
    t.eq(DL().Lines({ many[1] }, low)[1], "Mob 1: 1 of your 2 loots", "a low end of 0: none shown")
end

-- A2-12 (b) (lead section 1101; Zen-3's RESEARCH A2-12 (b), from-zen RESULTS
-- ~:13143-13148; Flow Modules/Nav/Goals.lua b657e6e5:439-446 asks
-- QuestieDB.GetItemDroprate and reads r[1]): below Drops.MIN_SAMPLES of
-- your own loots a mob's line says the player's own Questie's drop rate,
-- as Questie's, in our words; your own share wins once you have enough;
-- with Questie but no rate, "drop chance not known yet". Without a rate
-- reader (no Questie) the lines are as before. Made-up rates.
-- Fails before: there is no DL.Rate, DL.RateFrom or rate in DL.Lines.
local function questie(rates, raise)
    local db = {}
    function db.GetItemDroprate(item, npc)
        if raise then error("test: Questie raises") end
        local r = rates[item .. ">" .. npc]
        return r
    end
    return db
end

tests["drop lines A2-12b: DL.Rate reads Questie's rate, 0..100 only, through pcall"] = function(t)
    if type(DL().Rate) ~= "function" then return t.ok(false, "no DropLines.Rate") end
    local db = questie({ ["3001>101"] = { 12.5, "cmangos" }, ["3001>102"] = 40, ["3001>103"] = { 150 },
                         ["3001>104"] = { -1 }, ["3001>105"] = { "x" }, ["3001>106"] = { dropRate = 7 } })
    t.eq(DL().Rate(db, PAW, 101), 12.5, "{ rate, source }: the rate")
    t.eq(DL().Rate(db, PAW, 102), 40, "a plain number")
    t.eq(DL().Rate(db, PAW, 103), nil, "over 100: nothing")
    t.eq(DL().Rate(db, PAW, 104), nil, "below 0: nothing")
    t.eq(DL().Rate(db, PAW, 105), nil, "not a number: nothing")
    t.eq(DL().Rate(db, PAW, 106), 7, "a named field")
    t.eq(DL().Rate(db, PAW, 999), nil, "no entry")
    t.eq(DL().Rate(questie({}, true), PAW, 101), nil, "Questie raises: nothing")
    t.eq(DL().Rate(nil, PAW, 101), nil, "no Questie")
    t.eq(DL().Rate({}, PAW, 101), nil, "a Questie with no drop rates")
    -- Lazy's N1 (lead section 1105): the installed Questie defines
    -- QuestieDB.GetItemDroprate(itemId, npcId) with a dot (Database/
    -- QuestieDB.lua:439, read on White); it is asked that way only, once.
    local asked = 0
    local dot = {}
    function dot.GetItemDroprate(item, npc)
        asked = asked + 1
        if item == PAW and npc == 101 then return nil end
        return { 3 }
    end
    t.eq(DL().Rate(dot, PAW, 101), nil, "no rate from the dot call: nothing, no second try")
    t.eq(asked, 1, "asked once, with a dot")
    t.eq(DL().RateFrom(nil), nil)
    t.eq(DL().RateFrom({}), nil, "no GetItemDroprate: no reader")
    t.eq(type(DL().RateFrom(db)), "function")
end

tests["drop lines A2-12b: Questie's rate below your samples, yours once enough, else not known"] = function(t)
    if type(DL().Rate) ~= "function" then return t.ok(false, "no DropLines.Rate") end
    local rows = DL().Rows(BOOK, "Gnoll Paw", nameOf)
    t.eq({ rows[1].item, rows[2].item }, { PAW, PAW }, "each row knows the item asked")
    local db = questie({ ["3001>101"] = { 30 }, ["3001>102"] = { 12.4 } })
    local lines = DL().Lines(rows, nil, DL().RateFrom(db))
    t.eq(lines[1], "Gnoll Brute: 4 of your 40 loots (10%)", "40 loots: your own share wins")
    -- Lead section 1104: the player's own counts stay beside the new words.
    t.eq(lines[2], "Gnoll Runt: Questie says about 12% (3 of 12 looted)", "12 loots: Questie says, and yours")
    t.eq(DL().QUESTIE, ": Questie says about %d%%")
    t.eq(DL().COUNTS, " (%d of %d looted)")
    local none = DL().Lines(rows, nil, DL().RateFrom(questie({})))
    t.eq(none[2], "Gnoll Runt: drop chance not known yet (3 of 12 looted)", "Questie has no rate")
    t.eq(DL().UNKNOWN, ": drop chance not known yet")
    -- Lazy's N2 (lead section 1105): a rate of exactly 0 is no rate known.
    local zero = DL().Lines(rows, nil, DL().RateFrom(questie({ ["3001>102"] = { 0 } })))
    t.eq(zero[2], "Gnoll Runt: drop chance not known yet (3 of 12 looted)", "0%: not known, with your counts")
    local under = DL().Lines(rows, nil, DL().RateFrom(questie({ ["3001>102"] = { 0.4 } })))
    t.eq(under[2], "Gnoll Runt" .. DL().QUESTIE_UNDER .. DL().COUNTS:format(3, 12))
    -- Never Flow's bare "<mob>: N%".
    for _, l in ipairs({ lines[2], none[2], under[2], zero[2] }) do
        t.ok(not l:match("^[^:]+: %d+%%$"), "not Flow's form: " .. l)
        t.ok(not l:find("Flow", 1, true), "no line names Flow: " .. l)
    end
    -- No Questie: no reader handed in, the lines as before.
    t.eq(DL().Lines(rows, nil, nil), DL().Lines(rows, nil))
    t.eq(DL().Lines(rows, nil)[2], "Gnoll Runt: 3 of your 12 loots")
end

tests["drop lines A2-12b: RateFor reads the client's Questie; none without it"] = function(t)
    if type(DL().RateFor) ~= "function" then return t.ok(false, "no DropLines.RateFor") end
    local c = ns.make.fakeClient()
    t.eq(DL().RateFor(c), nil, "no Questie")
    c.questieModule = function(name) if name == "QuestieDB" then return questie({ ["3001>102"] = { 50 } }) end end
    local rateOf = DL().RateFor(c)
    t.eq(type(rateOf), "function")
    if type(rateOf) == "function" then t.eq(rateOf(PAW, 102), 50) end
    c.questieModule = function() error("test: the read raises") end
    t.eq(DL().RateFor(c), nil, "a read that raises: none")
    t.eq(DL().HasRate(nil), false)
    t.eq(DL().HasRate(ns.make.fakeClient()), false)
end

return tests
