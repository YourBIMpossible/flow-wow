local _, ns = ...
-- The gear tooltip's one verdict and the gear why word (G11 remaining, lead
-- sections 230, 275 item 2; the per-role score and vs lines retired by
-- fix-gearverdict), on the whole add-on loaded on a fake client
-- with the real class packs, through the real tooltip entry point
-- (c.showItemTooltip) and the slash command. Per lead section 236: item
-- data late, the worn read late, a read raising then recovering, the role
-- changed. Regression (G15): the roll hint still says "No upgrade" for a
-- weapon that is none with the verdict on its tooltip. Every read the
-- verdict needs is set (class, level, dual wield, the worn head, main and
-- off hand, each item's kind, stats, class, subclass, level and the game's
-- own marks). Made-up items. Not tested in game.
--
-- Warrior weights (ZFlow/Classes/Warrior.lua): dps Strength 1.0, Stamina
-- 0.35; tank Stamina 1.0, Strength 0.6. So the worn helm (2 Stamina,
-- 2 Strength) scores 2.7 for dps and 3.2 for a tank; the strength helm
-- (10 Strength) 10 and 6: the gain on what is worn is +7.3 and +2.8.
local tests = {}

local STA, STR = "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_STRENGTH_SHORT"
local WORN, STRONG, LATE = "item:4101", "item:4102", "item:4103"
local BIG, SMALL = "item:4111", "item:4112"
local RING_A, RING_B, RING_NEW = "item:4121", "item:4122", "item:4123"
local GREAT = "item:4131"

local function helm(stats)
    return { kind = "INVTYPE_HEAD", stats = stats, classID = 4, subclassID = 3, minLevel = 1, unmet = {} }
end

local function ring(stats)
    return { kind = "INVTYPE_FINGER", stats = stats, classID = 4, subclassID = 0, minLevel = 1, unmet = {} }
end

-- A two-handed sword (Warrior proficiency 2/8, skill "Two-Handed Swords").
local function greatsword(stats)
    return { kind = "INVTYPE_2HWEAPON", stats = stats, classID = 2, subclassID = 8, minLevel = 1, unmet = {},
             speed = 3.5 }
end

local function sword(stats)
    return { kind = "INVTYPE_WEAPON", stats = stats, classID = 2, subclassID = 7, minLevel = 1, unmet = {},
             speed = 2.6 }
end

-- opts: role (spec.role saved for the character), account (the saved
-- account table), prepare(c) before the add-on is built.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.account or {})
    local char = {}
    if opts.role then char.settings = { spec = { role = opts.role } } end
    c.setSaved(ns.id.charDB, char)
    c.setClass("WARRIOR")
    c.setLevel(10)
    c.setDualWield(false)
    c.setWeaponSkills({ "Swords", "Defense" })
    c.setItem(WORN, helm({ [STA] = 2, [STR] = 2 }))
    c.setItem(STRONG, helm({ [STR] = 10 }))
    c.setItem(BIG, sword({ [STR] = 20 }))
    c.setItem(SMALL, sword({ [STR] = 5 }))
    c.setWorn(1, WORN)
    c.setWorn(16, BIG)
    c.setWorn(17, false)        -- the off hand read: empty (the G15 lesson)
    if opts.prepare then opts.prepare(c) end
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(5, 20)
    return c, addon
end

-- What the hovered item's tooltip got, as text, in order.
local function hover(c, link)
    local out = {}
    for _, a in ipairs(c.showItemTooltip(link)) do out[#out + 1] = a.text end
    return out
end

local function at(list, text)
    for i = 1, #list do
        if list[i] == text then return i end
    end
    return nil
end

local function said(c, rest)
    local before = #c.printed
    c.slashes[ns.id.slash](rest)
    local out = {}
    for i = before + 1, #c.printed do out[#out + 1] = c.printed[i] end
    return out
end

local function line(text) return ns.id.title .. ": " .. text end

-- The first line that begins with `head`, or nil.
local function begins(list, head)
    for i = 1, #list do
        if list[i]:sub(1, #head) == head then return list[i] end
    end
    return nil
end

tests["gear tooltip verdict: the chosen role's verdict alone"] = function(t)
    local c = boot({ role = "tank" })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+2.8, tank)" },
        "one line, for the role he is in; no score line, no vs line, no other role's verdict")
end

tests["gear tooltip verdict: the worn item says you are wearing it, and that is all"] = function(t)
    local c = boot({ role = "dps" })
    t.eq(hover(c, WORN), { "You're wearing this." })
end

tests["gear tooltip verdict: a gear.tooltipScore value saved by an earlier build changes nothing"] = function(t)
    local c = boot({ role = "dps", account = { settings = { gear = { tooltipScore = false } } } })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+7.3, dps)" },
        "the row is gone; the saved value is never read")
end

tests["gear tooltip verdict: item data late - the verdict appears once it is read"] = function(t)
    local c = boot({ role = "dps" })
    t.eq(hover(c, LATE), {}, "nothing while the item is not loaded")
    c.setItem(LATE, helm({ [STR] = 10 }))
    t.eq(hover(c, LATE), { "Upgrade for your head piece (+7.3, dps)" }, "the verdict once loaded")
end

tests["gear tooltip verdict: the worn read late - wearing is said once it is read"] = function(t)
    local c = boot({ role = "dps" })
    c.setWornUnread(true)
    local lines = hover(c, WORN)
    t.eq(at(lines, "You're wearing this."), nil, "not said while the worn links are not read")
    c.setWornUnread(false)
    t.eq(hover(c, WORN), { "You're wearing this." }, "said once read")
end

tests["gear tooltip verdict: the worn read raising, then recovering"] = function(t)
    local c, addon = boot({ role = "dps" })
    local real = c.wornLinks
    c.wornLinks = function() error("worn read failed") end
    local lines = hover(c, WORN)
    t.eq(lines, { "Same as your head piece (dps)" }, "the verdict is kept")
    t.eq(addon.gearTooltip.errors(), 0, "a worn read that raises is not known, not a tooltip error")
    c.wornLinks = real
    t.eq(hover(c, WORN), { "You're wearing this." }, "said once the read works")
end

tests["gear tooltip verdict: the role changes - the verdict follows it"] = function(t)
    local c, addon = boot({ role = "dps" })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+7.3, dps)" })
    t.eq(addon.settings:set("spec.role", "tank"), true)
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+2.8, tank)" }, "G31: the verdict follows the role")
end

-- Regression (G15): any "none" line made the roll hint "Unknown". The
-- verdict line's tones are unchanged: the hint for a weapon that is no
-- upgrade stays "No upgrade".
tests["gear tooltip verdict: the roll hint still says No upgrade"] = function(t)
    local c = boot({ role = "dps" })
    local lines = hover(c, SMALL)
    t.eq(lines[1], "Not an upgrade for your main hand (-15, dps)")
    t.eq(begins(lines, "Score "), nil, "no score line: " .. table.concat(lines, " | "))
    t.eq(begins(lines, "vs "), nil, "no vs line: " .. table.concat(lines, " | "))
    local shown = c.offerRoll(7, SMALL)
    t.eq(#shown, 1, "one hint")
    t.eq(shown[1] and shown[1].text, "No upgrade")
end

-- MerchantMarks reads lines[1] and the "good" lines: the one-verdict form
-- changes neither, so an item that is no upgrade is not marked.
tests["gear tooltip verdict: merchant marks unchanged"] = function(t)
    local c, addon = boot({ role = "dps" })
    local M = addon.GearMerchantMarks
    c.setMerchant({ { index = 1, item = SMALL }, { index = 2, item = STRONG } })
    c.setMerchantOpen(true)
    local marks, info = M.Marks(c, addon.Packs)
    t.eq(#(marks or {}), 1, "only the strength helm")
    t.eq(marks and marks[1] and marks[1].link, STRONG)
    t.eq(info and info.noVerdict, 0, "no line made the sword a no-verdict")
end

tests["gear why: each piece of gear in the bags, its verdict and score for the chosen role"] = function(t)
    local c, addon = boot({ role = "tank" })
    c.setBagItems({ { item = STRONG, count = 1 }, { item = 2589, count = 5 }, { item = "item:9999", count = 1 },
                    { item = SMALL, count = 1 }, { item = STRONG, count = 1 } })
    local out = said(c, "gear why")
    t.eq(out[1], line("Gear in your bags, for tank:"))
    t.eq(out[2], line(STRONG .. ": Upgrade for your head piece (+2.8, tank); score 6"))
    t.eq(out[3], line(SMALL .. ": Not an upgrade for your main hand (-9, tank); score 3"))
    t.eq(#out, 3, "nothing for what is not gear, each item once: " .. table.concat(out, " | "))
    t.eq(type(addon.diag.help.gear), "string", "the word has a help line")
    t.eq(said(c, "help gear"), { line(ns.id.slash .. " gear - " .. tostring(addon.diag.help.gear)) })
end

tests["gear why: more than the cap - the rest are counted"] = function(t)
    local c, addon = boot({ role = "dps" })
    local cap = addon.GearTooltipModule.WHY_CAP
    t.eq(type(cap), "number", "there is a cap")
    if type(cap) ~= "number" then return end
    local stacks = {}
    for i = 1, cap + 3 do
        local link = "item:" .. (5000 + i)
        c.setItem(link, helm({ [STR] = i }))
        stacks[i] = { item = link, count = 1 }
    end
    c.setBagItems(stacks)
    local out = said(c, "gear why")
    t.eq(#out, cap + 2, "the title, the cap, and one more line")
    t.eq(out[#out], line("and 3 more"))
end

tests["gear why: no gear, bags not read, another word"] = function(t)
    local c = boot({ role = "dps" })
    c.setBagItems({ { item = 2589, count = 5 } })
    t.eq(said(c, "gear why"), { line("No gear in your bags.") })
    c.setBagItems(nil)
    t.eq(said(c, "gear why"), { line("Your bags could not be read.") })
    local usage = said(c, "gear")
    t.eq(#usage, 1)
    t.ok((usage[1] or ""):find(ns.id.slash .. " gear why", 1, true) ~= nil, "says how: " .. tostring(usage[1]))
end

-- GT2-1: a slot known to be empty is held up to nothing: the verdict's
-- gain is on the empty slot, and there is no vs line to say so.
tests["gear tooltip verdict: an empty slot - the verdict alone"] = function(t)
    local c = boot({ role = "dps", prepare = function(c) c.setWorn(1, false) end })
    t.eq(hover(c, STRONG), { "Upgrade for your head piece (+10, dps)" })
end

-- GT2-2: a ring is held up to both ring slots; the one it gains most on is
-- named (dps: 6 vs 4 and 2), with the gain on it.
tests["gear tooltip verdict: a ring, vs the ring it beats most"] = function(t)
    local c = boot({ role = "dps", prepare = function(c)
        c.setItem(RING_A, ring({ [STR] = 4 }))
        c.setItem(RING_B, ring({ [STR] = 2 }))
        c.setItem(RING_NEW, ring({ [STR] = 6 }))
        c.setWorn(11, RING_A)
        c.setWorn(12, RING_B)
    end })
    t.eq(hover(c, RING_NEW), { "Upgrade for your second ring (+4, dps)" })
end

-- GT2-2: a two-hander is held up to the main hand and the off hand together
-- (the main hand's 20 dps, the off hand empty: 0).
tests["gear tooltip verdict: a two-hander, vs your main hand and off hand"] = function(t)
    local c = boot({ role = "dps", prepare = function(c)
        c.setWeaponSkills({ "Swords", "Two-Handed Swords", "Defense" })
        c.setItem(GREAT, greatsword({ [STR] = 30 }))
    end })
    local lines = hover(c, GREAT)
    t.eq(lines[1], "Upgrade for your main hand and off hand (+10, dps)")
    t.eq(begins(lines, "Score "), nil, "no score line: " .. table.concat(lines, " | "))
    t.eq(begins(lines, "vs "), nil, "no vs line: " .. table.concat(lines, " | "))
end

-- GT2-3: one item's read raising is skipped and counted; the rest are listed.
tests["gear why: an item read that raises is skipped and counted"] = function(t)
    local c = boot({ role = "dps" })
    local real = c.gear
    c.gear = function(link)
        if link == SMALL then error("gear read failed (test)") end
        return real(link)
    end
    c.setBagItems({ { item = STRONG, count = 1 }, { item = SMALL, count = 1 } })
    local out = said(c, "gear why")
    t.eq(out[1], line("Gear in your bags, for dps:"))
    t.eq(out[2], line(STRONG .. ": Upgrade for your head piece (+7.3, dps); score 10"))
    t.eq(out[3], line("1 item could not be read."))
    t.eq(#out, 3, table.concat(out, " | "))
    c.setBagItems({ { item = SMALL, count = 1 } })
    t.eq(said(c, "gear why"), { line("1 item could not be read.") }, "only a failed read: no 'no gear'")
end

return tests
