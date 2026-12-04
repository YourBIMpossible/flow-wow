-------------------------------------------------------------------------------
-- Flow - Rotation/HideToEat.lua
-- Hide first, then eat, when an enemy is near and your hide survives eating
-- (0.35.531).
--
-- "Flow suggesting that I eat and then I drink, and then it would be nice if
-- it also suggested if I'm in cat form to go invisible while I'm eating and
-- drinking ... Can we detect when it makes sense and show the user that?"
--
-- When it makes sense: you're about to eat or drink (the self button's food
-- or drink step), out of a fight, not hidden already, and an enemy you could
-- fight is in sight (a living one among the nameplates). Then the step before
-- the food is your hiding spell, if you have one that eating doesn't undo:
--   * Shadowmeld (night elves) and Stealth (rogues): offered until the game
--     shows otherwise;
--   * Prowl: only in Cat Form, and the game takes a druid out of Cat Form to
--     eat (Flow saw it: Strider Stew, FormSpells.lua). So Prowl is offered
--     only if Flow has seen that food or drink keep you in Cat Form, which on
--     this game it doesn't: for a druid there is no hiding while you eat.
-- And Flow checks the game's answer: the first time you start eating or
-- drinking soon after hiding, whether you're still hidden is kept (for the
-- account, as a game fact). A hide that broke isn't offered again.
-- Flow Settings, Buffs and Recovery: "Hide before eating when an enemy is near".
-------------------------------------------------------------------------------

local _, ns = ...
local A = ns.api
local H = {}
ns.hideToEat = H

-- The hiding spells, and the form each needs (nil: none).
H.SPELLS = { { spell = "Shadowmeld" }, { spell = "Stealth" }, { spell = "Prowl", form = "Cat Form" } }
H.WINDOW = 20      -- seconds: eating this soon after hiding tells whether eating keeps you hidden

ns:OnLoad(function(saved)
    saved.facts = saved.facts or {}
    saved.facts.hideEat = saved.facts.hideEat or {}   -- { [spell] = "keeps" | "breaks" }
end)
local function facts()
    ns.db.facts = ns.db.facts or {}
    ns.db.facts.hideEat = ns.db.facts.hideEat or {}
    return ns.db.facts.hideEat
end
function H.On() return not (ns.db and ns.db.rotation and ns.db.rotation.hideToEat == false) end

-------------------------------------------------------------------------------
-- Pure parts
-------------------------------------------------------------------------------

-- Pure: what Flow saw a food or drink do to a form: "out", "keep" or nil.
--   store: FormSpells' facts for your class ({ [name] = { out = { [form] = true }, keep = {...} } })
function H.FoodInForm(store, food, form)
    local r = store and food and store[food]
    if not r then return nil end
    if r.out and r.out[form] then return "out" end
    if r.keep and r.keep[form] then return "keep" end
    return nil
end

-- Pure: the hiding spell to use before eating, or nil.
--   known(spell) -> bool; ready(spell) -> bool; learned: H's facts;
--   foodInForm(form) -> "out" | "keep" | nil (for the food or drink about to be used)
function H.Pick(known, ready, learned, foodInForm)
    for _, h in ipairs(H.SPELLS) do
        local s = h.spell
        if known(s) and ready(s) and (learned or {})[s] ~= "breaks" then
            if not h.form or foodInForm(h.form) == "keep" then return s end
        end
    end
    return nil
end

-- Pure: does it make sense now? An enemy in sight, out of a fight, not hidden already.
function H.Worth(enemies, inCombat, hidden, on)
    return on ~= false and not inCombat and not hidden and (enemies or 0) > 0
end

-- Pure: what eating told about a hide. hidAt: when you hid; ateAt: when the
-- eating began; stillHidden: hidden after it began. -> "keeps", "breaks" or nil
function H.Verdict(hidAt, ateAt, stillHidden)
    if not (hidAt and ateAt) or ateAt < hidAt or ateAt - hidAt > H.WINDOW then return nil end
    return stillHidden and "keeps" or "breaks"
end

-------------------------------------------------------------------------------
-- The game
-------------------------------------------------------------------------------

-- Living enemies you could fight, among the nameplates in sight.
function H.EnemiesInSight()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return 0 end
    local n = 0
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    for _, plate in ipairs(ok and plates or {}) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit and A.Safe(UnitCanAttack("player", unit)) and not A.Safe(UnitIsDead(unit)) then n = n + 1 end
    end
    return n
end

local function itemName(s)
    local id = s and s.item and tonumber(tostring(s.item):match("item:(%d+)"))
    return id and A.ItemInfo and A.ItemInfo(id) or nil
end

-- The step to take before `s` (a food or drink step), or `s` itself.
function H.Before(s, ctx)
    if not (s and H.On()) then return s end
    local E = ns.rotation
    if not (E and E.Stealthed) then return s end
    if not H.Worth(H.EnemiesInSight(), ctx and ctx.inCombat, E.Stealthed(), true) then return s end
    local known = E.KnownSpells and E:KnownSpells() or {}
    local FS = ns.formSpells
    local store = FS and FS.Store and FS.Store() or nil
    local food = itemName(s)
    local spell = H.Pick(function(sp) return known[sp] == true end,
        function(sp) return E.Ready == nil or E:Ready(sp) end, facts(),
        function(form) return H.FoodInForm(store, food, form) end)
    if not spell then return s end
    return { spell = spell, unit = "player", kind = "recover", hide = true, fightType = s.fightType,
             reason = string.format("An enemy is in sight: %s first, then %s (eating keeps you hidden)", spell, s.label or "eat") }
end

-- The game's answer: you hid, then started eating or drinking: still hidden?
local hidAt, hidWith, asked
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit ~= "player" then return end
    local name = A.SpellInfo(A.Safe(spellID) or 0)
    for _, h in ipairs(H.SPELLS) do
        if name == h.spell then hidAt, hidWith, asked = GetTime(), name, false end
    end
end)
ns:On("UNIT_AURA", function(unit)
    if unit ~= "player" or not hidWith or asked then return end
    local E = ns.rotation
    if not (E and E.EatingNow and (E.EatingNow() or (E.Drinking and E.Drinking()))) then return end
    asked = true
    local v = H.Verdict(hidAt, GetTime(), E.Stealthed())
    if v and facts()[hidWith] ~= v then
        facts()[hidWith] = v
        ns:Log("rotation", string.format("eating after %s: you %s hidden (kept as a game fact)", hidWith, v == "keeps" and "stayed" or "weren't"))
    end
end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "buffs", label = "Hide before eating when an enemy is near",
        tip = "With an enemy in sight, the self button suggests your hiding spell (Shadowmeld, Stealth) before food or drink, "
            .. "when eating doesn't undo it. A druid's Prowl needs Cat Form, which eating takes you out of, so it isn't offered.",
        get = function() return H.On() end,
        set = function(on) ns.db.rotation.hideToEat = on and true or false end }
end

function H.Lines()
    local out = { "Hide before eating: " .. (H.On() and "on" or "off") }
    local f = facts()
    local seen = {}
    for spell, v in pairs(f) do seen[#seen + 1] = spell .. " " .. v .. " you hidden" end
    out[#out + 1] = "  what eating did to your hiding, seen so far: " .. (#seen > 0 and table.concat(seen, ", ") or "nothing yet")
    return out
end
ns.commands.hideeat = function()
    for i, l in ipairs(H.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end
