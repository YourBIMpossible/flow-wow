-------------------------------------------------------------------------------
-- Flow - Rotation/Adapt.lua
-- Fight choices that tune themselves from your own fights (0.35.590).
--
-- Your combat logs (463 fights, Flow Hub's `flowjobs fights`) said: big pulls
-- kill (1 enemy: 1 death in 344 fights; 3+: 3 in 36); in every death a
-- Regrowth or Healing Touch was started too late with 2+ hitting you and got
-- cut off; casters went unanswered. Asked which fix to make: "can you build
-- the system to try these, and slowly like with averages, adjust based on
-- what the user is doing more often?"
--
-- So Flow keeps, for fights against 1, 2 and 3+ enemies, slow running
-- averages (each fight or cast moves them AD.ALPHA of the way): how often a
-- fight got dangerous (the game's low-health warning, a death), how often a
-- heal with a cast time got cut off (interrupted, failed), and how often one
-- landed after a War Stomp. From those, once there are AD.MIN fights or casts:
--   * heal sooner where fights go badly (the early-heal thresholds scaled down)
--   * an instant heal (Rejuvenation) when cast heals get cut off there, and on
--     the self button's key for the fight when that holds for big pulls
--   * War Stomp first, to stun them for the cast, while that keeps working
-- Each stays as it was until your fights say otherwise. /flow adapt shows the
-- numbers; /flow adapt reset starts again. Per character.
-------------------------------------------------------------------------------

local _, ns = ...
local E = ns.rotation
local AD = {}
ns.adapt = AD

AD.ALPHA = 0.15       -- how far one fight or cast moves an average
AD.MIN = 5            -- fights (or casts) before a choice changes
AD.CUT = 0.3          -- cut-off share of cast heals that calls for an instant one
AD.STOMP_OK = 0.6     -- share of heals landing after a stomp to keep stomping
AD.SLOWEST = 0.5      -- heal at most this much sooner (thresholds times this)

ns:PerCharacter("adapt")
function AD.On() return not (ns.db and ns.db.rotation and ns.db.rotation.adapt == false) end

-- Pure: 1, 2 or 3 (3 or more) enemies on you.
function AD.Bucket(n)
    n = tonumber(n) or 1
    if n >= 3 then return 3 end
    if n == 2 then return 2 end
    return 1
end
-- Pure: a running average moved toward x.
function AD.Ema(old, x, alpha)
    if old == nil then return x end
    return old + (alpha or AD.ALPHA) * (x - old)
end
local function stats(b)
    if not ns.db then return {} end
    ns.db.adapt = ns.db.adapt or {}
    ns.db.adapt[b] = ns.db.adapt[b] or {}
    return ns.db.adapt[b]
end
function AD.For(attackers) return stats(AD.Bucket(attackers)) end

-- A starting point from Flow players' shared fights (0.35.591): Learned\CombatLog.lua, written by Flow
-- Hub, has for each class and level band (classes.DRUID["10-19"]) how fights against 0..4+ enemies
-- went and how heal presses against 0..3+ ended. For bucket b: { fights, danger, casts, cut } or nil.
-- danger is the share of those fights where your health fell below 35% or you died; cut is the share of started cast heals that were interrupted (refused presses
-- never started, so they don't count). learned: the table (tests pass one; nil reads the file's).
function AD.Prior(b, cls, level, learned)
    learned = learned or ns:Get("learned", "combatlog")
    local c = learned and learned.classes and cls and learned.classes[cls]
    level = tonumber(level)
    if not (c and level and level > 0) then return nil end
    local lo = math.floor(level / 10) * 10
    local band = c[string.format("%d-%d", lo, lo + 9)]
    if not band then return nil end
    local function add(t, from, to, f)
        local n = 0
        for i = from, to do
            local r = t and t[i]
            n = n + (r and tonumber(r[f]) or 0)
        end
        return n
    end
    local eFrom, eTo = (b == 1) and 0 or b, (b == 3) and 4 or b   -- enemies: 0-1, 2, 3-4+
    local hFrom, hTo = (b == 1) and 0 or b, b                       -- heals: 0-1, 2, 3+
    local fights, deaths = add(band.enemies, eFrom, eTo, "fights"), add(band.enemies, eFrom, eTo, "deaths")
    -- (0.35.593) `low`: fights whose health fell below 35%, deaths included (the combat log has no
    -- low-health warning; 35% stands in for it). Older files have only deaths: a floor.
    local low = add(band.enemies, eFrom, eTo, "low")
    local bad = math.max(low, deaths)
    local landed, cut = add(band.heals, hFrom, hTo, "landed"), add(band.heals, hFrom, hTo, "interrupted")
    return { fights = fights, danger = fights > 0 and bad / fights or nil,
        casts = landed + cut, cut = (landed + cut) > 0 and cut / (landed + cut) or nil }
end
-- Starts a bucket with no fights of its own from the prior: its averages begin at the shared
-- numbers and count as up to AD.MIN fights or casts, so they act at once and your own fights move
-- them from there. Only once per bucket, never over numbers of your own.
function AD.Seed(s, p)
    if not s or s.seeded then return false end
    s.seeded = true
    if not p then return false end
    local did = false
    if s.danger == nil and p.danger and (p.fights or 0) > 0 then
        s.danger, s.lentFights, did = p.danger, math.min(p.fights, AD.MIN), true
    end
    if s.cut == nil and p.cut and (p.casts or 0) > 0 then
        s.cut, s.lentCasts, did = p.cut, math.min(p.casts, AD.MIN), true
    end
    return did
end

-- Pure, on one bucket's numbers ({ fights, danger, casts, cut, stomps, stompOk, lentFights, lentCasts }):
-- how much sooner to heal (1: as Flow always did; down to AD.SLOWEST).
function AD.Scale(s)
    if not s or (s.fights or 0) + (s.lentFights or 0) < AD.MIN then return 1 end
    return math.max(AD.SLOWEST, math.min(1, 1 - (s.danger or 0)))
end
-- An instant heal first: cast heals here get cut off.
function AD.InstantFirst(s)
    return s ~= nil and (s.casts or 0) + (s.lentCasts or 0) >= AD.MIN and (s.cut or 0) > AD.CUT
end
-- War Stomp first: cast heals get cut off, and stomping first works (tried at least AD.MIN times), or
-- it hasn't been tried enough to tell.
function AD.StompFirst(s)
    if not AD.InstantFirst(s) then return false end
    if (s.stomps or 0) < AD.MIN then return true end
    return (s.stompOk or 0) >= AD.STOMP_OK
end

-- What happened: a fight ended (danger: the low-health warning or a death came), a heal with a cast
-- time ended (landed or cut off; afterStomp: within a few seconds of your War Stomp).
function AD.Fight(b, danger, died)
    local s = stats(b)
    s.fights = (s.fights or 0) + 1
    s.danger = AD.Ema(s.danger, (danger or died) and 1 or 0)
    if died then s.deaths = (s.deaths or 0) + 1 end
end
function AD.HealCast(b, landed, afterStomp)
    local s = stats(b)
    local before = AD.InstantFirst(s)
    s.casts = (s.casts or 0) + 1
    s.cut = AD.Ema(s.cut, landed and 0 or 1)
    if afterStomp then
        s.stomps = (s.stomps or 0) + 1
        s.stompOk = AD.Ema(s.stompOk, landed and 1 or 0)
    end
    if AD.InstantFirst(s) ~= before then
        ns:Log("adapt", string.format("fights against %s: %s (cast heals cut off %d%% of the time)", b == 3 and "3+" or tostring(b),
            AD.InstantFirst(s) and "an instant heal first now" or "cast heals again", math.floor((s.cut or 0) * 100 + 0.5)))
    end
end

-- The self button's heal key for a fight: the instant one when big pulls cut your cast heals off.
function AD.InstantKey()
    if not AD.On() then return false end
    return AD.InstantFirst(stats(2)) or AD.InstantFirst(stats(3))
end

-------------------------------------------------------------------------------
-- Watching your fights and your heals
-------------------------------------------------------------------------------
local fight          -- { most = attackers at most, danger, died }
local pending        -- the heal with a cast time going now: { spell, b, afterStomp }
local lastStomp = -100
local function isHeal(spell)
    local def = E.Definition and E:Definition()
    for _, h in ipairs(def and def.heals or {}) do if h == spell then return true end end
    return false
end
local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and n then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and n then return n end
    end
    return nil
end
ns:On("PLAYER_ENTERING_WORLD", function()
    if not (ns.db and AD.On() and UnitClass and UnitLevel) then return end
    local _, cls = UnitClass("player")
    local level = UnitLevel("player")
    for b = 1, 3 do
        if AD.Seed(stats(b), AD.Prior(b, cls, level)) then
            ns:Log("adapt", string.format("fights against %s: starting from Flow players' shared fights", b == 3 and "3+" or tostring(b)))
        end
    end
end)
ns:On("PLAYER_REGEN_DISABLED", function() fight = { most = 1, danger = false, died = false } end)
ns:On("PLAYER_DEAD", function() if fight then fight.died = true end end)
ns:On("PLAYER_REGEN_ENABLED", function()
    if fight and AD.On() then AD.Fight(AD.Bucket(fight.most), fight.danger, fight.died) end
    fight = nil
end)
local sampler = CreateFrame("Frame")
local acc = 0
sampler:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.5 or not fight then return end
    acc = 0
    local ctx = E.lastCtx
    if ctx then
        fight.most = math.max(fight.most, tonumber(ctx.attackers) or 1)
        if ctx.lowHealth then fight.danger = true end
    end
end)
ns:On("UNIT_SPELLCAST_START", function(unit, _, id)
    if unit ~= "player" or not (fight and AD.On()) then return end
    local name = spellName(id)
    if name and isHeal(name) then
        local ctx = E.lastCtx
        pending = { spell = name, b = AD.Bucket(ctx and ctx.attackers), afterStomp = GetTime() - lastStomp < 4 }
    end
end)
local function ended(unit, id, landed)
    if unit ~= "player" then return end
    local name = spellName(id)
    if landed and name == "War Stomp" then lastStomp = GetTime() end
    if pending and name == pending.spell then
        AD.HealCast(pending.b, landed, pending.afterStomp)
        pending = nil
    end
end
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, id) ended(unit, id, true) end)
ns:On("UNIT_SPELLCAST_INTERRUPTED", function(unit, _, id) ended(unit, id, false) end)
ns:On("UNIT_SPELLCAST_FAILED", function(unit, _, id) ended(unit, id, false) end)

-------------------------------------------------------------------------------

function AD.Lines()
    local out = { "Flow fight tuning (learned from your fights; /flow adapt reset starts again):" }
    for b = 1, 3 do
        local s = stats(b)
        out[#out + 1] = string.format("  against %s: %d fight(s), dangerous %d%%, %d death(s); %d cast heal(s), cut off %d%%; %d after a War Stomp, landed %d%%",
            b == 3 and "3+" or tostring(b), s.fights or 0, math.floor((s.danger or 0) * 100 + 0.5), s.deaths or 0, s.casts or 0,
            math.floor((s.cut or 0) * 100 + 0.5), s.stomps or 0, math.floor((s.stompOk or 0) * 100 + 0.5))
            .. ((s.lentFights or s.lentCasts) and " (started from Flow players' shared fights)" or "")
        out[#out + 1] = string.format("    so: heal %s; %s; %s", AD.Scale(s) < 1 and string.format("sooner (thresholds x%.2f)", AD.Scale(s)) or "as usual",
            AD.InstantFirst(s) and "an instant heal first" or "cast heals as usual", AD.StompFirst(s) and "War Stomp before a cast heal" or "no War Stomp first")
    end
    out[#out + 1] = "  the self button's heal key in a fight: " .. (AD.InstantKey() and "the instant one (big pulls cut your cast heals off)" or "the quick one, as usual")
    return out
end
ns.commands.adapt = function(arg)
    if (arg or ""):lower():match("^%s*reset") then
        ns.db.adapt = {}
        ns:Print("fight tuning starts again from your next fights.")
        return
    end
    for i, l in ipairs(AD.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "combat.rotation", window = "buttons", label = "Tune heals from your own fights",
        note = "(heal sooner, an instant heal, War Stomp first: where your fights say so)",
        tip = "Flow keeps slow averages of your fights against 1, 2 and 3+ enemies: how often they got dangerous, how often a heal with a cast time "
            .. "got cut off, and how a heal after War Stomp went. Where fights go badly it asks for heals sooner; where cast heals get cut off, an "
            .. "instant heal (and War Stomp first, while that works). Nothing changes until your fights say so. /flow adapt shows the numbers.",
        get = function() return AD.On() end,
        set = function(on) ns.db.rotation.adapt = on and true or false end }
end
