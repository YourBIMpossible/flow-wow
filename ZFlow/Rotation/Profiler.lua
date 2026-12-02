local _, ns = ...
-- Parity row D-29 (lead sections 720, 721 and 732): the fight profiler.
-- Plan, with Lazy's CHANGES: reports/wow/zflow-d29-profiler-plan.md.
--
-- It learns, from your own fights (Rotation/Fights.lua's records, through
-- UI/FightLog.lua), which spells you cast more in your best fights than in
-- your worst, and the driver hands that to ns.Choose as its bias. The bias
-- only chooses between rules a pack marks adaptive (Choose.lua steps.list);
-- it never adds a spell. As Flow's Modules/Fight/Profiler.lua: Analyze
-- (the top third against the bottom third, the third max(2, floor(n/3))),
-- Relearn (fewer than MIN_SAMPLES fights: no bias, stale learning dropped)
-- and Bias; with Flow's Insights filter made the rule for the bias itself:
-- a spell counts only when abs(bias) >= 0.25 and its top or bottom rate is
-- at least 0.5 a minute.
--
-- A fight counts when it is closed, its start and end are numbers, it
-- lasted MIN_DURATION seconds or more, its kind (Fights.Kind) is known, and
-- nothing on the side it is measured by went unread. The measure:
--   dps    damage you or your pet did, a second
--   heal   healing you did, less overhealing, a second
--   tank, or no role chosen: none (no threat is read), so no bias
-- Fights are compared within one kind (solo, elite, group), one role, and
-- levels within LEVEL_SPAN of yours now.
--
-- Saved per character: PR.PATH, newest first, at most KEEP rows of
--   { at, kind, role, level, dur, v, hits = { [spell] = hits } }
-- (no names, no targets). The bias is worked out again, never saved.
-- A row also keeps the fight's first cast (opener, for the opener
-- insight) and the rates a second the record supports — damage done,
-- healing, damage taken — each only when its side was fully read
-- (Flow's metric registry). Threat a second and the kill-speed proxy
-- have no probe in the recorder: no threat is accumulated anywhere,
-- and no target's greatest health, killed flag or attacker count is
-- kept, so neither is measured rather than guessed.
-- "<slash> profiler" says what was learned; "<slash> profiler reset"
-- clears your rows. The setting PR.SETTING (on as made) off passes no bias
-- and keeps the rows.
--
-- Spells that neither deal damage nor heal are not in the records, so they
-- get no bias and keep the written order. Not tested in game.
--
-- C-51(a) (lead section 1038; Flow P:Analyze :275-341, P:Insights :378-399):
--   PR.Analyze(rows, kind, role, level) -> { count, spells = { { spell, top,
--     bottom, bias } } } strongest lean first (a tie by name), or nil with
--     fewer than MIN_SAMPLES: the numbers PR.Bias is made from.
--   PR.Insights(rows, kind, role, level) -> up to INSIGHTS_MAX lines, the
--     spells that pass Bias's filter, in our own words. Hits a minute: the
--     records count damage and heal events, not casts.
--   api.Insights(kind) -> those lines for your role and level now; {} when
--     off or not enough. The profiler word says them too.
--
-- C-51(b) (lead sections 1040, 1042; Flow P:Analyze :316-320, Insights
-- :386-388): a row carries follow = { n, hit } when you chose casts in the
-- fight (Fights.lua rec:sawCast: casts through Flow's key are not in it).
--   PR.Follow(rows, kind, role, level) -> top, bottom: the share of those
--     casts that were the suggestion, averaged over the best and the worst
--     third of the fights that have counts; nil under MIN_SAMPLES of them.
--   PR.Insights puts PR.FOLLOW first when top and bottom are FOLLOW_GAP or
--     more apart.
local PR = {}
ns.Profiler = PR

PR.NAME = "profiler"
PR.SETTING = "rotation.learn"
PR.PATH = "profiler.fights"
PR.WORD = "profiler"
PR.HELP = "what was learned from your best fights; profiler reset clears it"   -- section 757
PR.KEEP = 100
PR.MIN_DURATION = 6
PR.MIN_SAMPLES = 6
PR.LEVEL_SPAN = 3
PR.MIN_BIAS = 0.25
PR.MIN_RATE = 0.5      -- hits a minute (damage and heal events, not casts)
PR.WAIT = 0.5          -- seconds after a fight ends before its record is read
PR.INSIGHTS_MAX = 3
PR.INSIGHT = "In %s fights, use %s more. Your best fights used it %.1f times a minute. Your worst used it %.1f."
PR.KIND_WORD = { solo = "Solo", elite = "Elite", group = "Group" }
PR.FOLLOW_GAP = 0.15
PR.FOLLOW = "In %s fights, follow the suggested spell more. You followed it %d%% of the time in your best fights."
    .. " Only %d%% in your worst."
-- The opener insight (Flow's Profiler P:Insights): the first cast the
-- best third of fights usually opened with.
PR.OPENER = "In %s fights, your best fights usually open with %s."

local function finite(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end

local function side(f, name)
    local s = type(f) == "table" and f[name] or nil
    if type(s) ~= "table" then return nil end
    return s
end

-- Pure: a fight record as a compact row, or nil when it does not count.
function PR.Row(f, role, level)
    if type(f) ~= "table" or f.open ~= false then return nil end
    if not finite(f.started) or not finite(f.ended) then return nil end
    local dur = f.ended - f.started
    if dur < PR.MIN_DURATION then return nil end
    local kind = ns.Fights.Kind(f)
    if kind == ns.Fights.UNKNOWN then return nil end
    local dealt, healed = side(f, "dealt"), side(f, "healed")
    local v
    if role == "dps" then
        if not dealt or dealt.unread ~= 0 or not finite(dealt.total) then return nil end
        v = dealt.total / dur
    elseif role == "heal" then
        if not healed or healed.unread ~= 0 or not finite(healed.total) then return nil end
        local over = 0
        if finite(healed.over) then over = healed.over end
        v = (healed.total - over) / dur
    else
        return nil
    end
    local hits = {}
    for _, s in ipairs({ dealt, healed }) do
        if s and type(s.spells) == "table" then
            for name, e in pairs(s.spells) do
                if type(name) == "string" and type(e) == "table" and finite(e.hits) then
                    hits[name] = (hits[name] or 0) + e.hits
                end
            end
        end
    end
    local row = { kind = kind, role = role, level = level, dur = dur, v = v, hits = hits }
    -- C-51(b): the casts you chose, when there were any.
    if finite(f.chosen) and f.chosen > 0 and finite(f.followed) then
        row.follow = { n = f.chosen, hit = f.followed }
    end
    -- The opener (Flow's Profiler): the fight's first cast, when one
    -- was counted (Rotation/Fights.lua rec:sawCast).
    if type(f.opener) == "string" then row.opener = f.opener end
    -- The metric set's rates (Flow's metric registry): damage done a
    -- second and healing a second are v for their own roles; each rate
    -- is kept for every role whose fight counted, and damage taken a
    -- second with it, each only when its side was fully read. Threat a
    -- second has no read anywhere (the header's standing note), so a
    -- tank's fights still do not count.
    if dealt and dealt.unread == 0 and finite(dealt.total) then row.dealt = dealt.total / dur end
    if healed and healed.unread == 0 and finite(healed.total) then
        local over = 0
        if finite(healed.over) then over = healed.over end
        row.healed = (healed.total - over) / dur
    end
    local taken = side(f, "taken")
    if taken and taken.unread == 0 and finite(taken.total) then row.taken = taken.total / dur end
    return row
end

function PR.Third(n) return math.max(2, math.floor(n / 3)) end

-- Pure: newest first, at most KEEP (a fresh list).
function PR.Keep(list, row)
    local out = { row }
    for _, r in ipairs(type(list) == "table" and list or {}) do
        if #out >= PR.KEEP then break end
        out[#out + 1] = r
    end
    return out
end

-- Pure: the analysis for one bucket, or nil when fewer than MIN_SAMPLES
-- fights count.
-- The rows of one bucket that pass want(r), best first; nil when fewer
-- than MIN_SAMPLES.
local function bucket(rows, kind, role, level, want)
    if type(rows) ~= "table" or not finite(level) then return nil end
    local use = {}
    for _, r in ipairs(rows) do
        if type(r) == "table" and r.kind == kind and r.role == role and finite(r.v) and finite(r.dur)
            and r.dur > 0 and finite(r.level) and math.abs(r.level - level) <= PR.LEVEL_SPAN and want(r) then
            use[#use + 1] = r
        end
    end
    if #use < PR.MIN_SAMPLES then return nil end
    table.sort(use, function(a, b) return a.v > b.v end)
    return use
end

local function any() return true end

-- C-51(b): a row with counts of casts you chose.
local function followed(r)
    local f = r.follow
    return type(f) == "table" and finite(f.n) and f.n > 0 and finite(f.hit) and f.hit >= 0 and f.hit <= f.n
end

function PR.Follow(rows, kind, role, level)
    local use = bucket(rows, kind, role, level, followed)
    if use == nil then return nil end
    local third = PR.Third(#use)
    local function avg(from, to)
        local s = 0
        for i = from, to do s = s + use[i].follow.hit / use[i].follow.n end
        return s / (to - from + 1)
    end
    return avg(1, third), avg(#use - third + 1, #use)
end

function PR.Analyze(rows, kind, role, level)
    local use = bucket(rows, kind, role, level, any)
    if use == nil then return nil end
    local third = PR.Third(#use)
    local function rate(r, spell)
        local h = type(r.hits) == "table" and r.hits[spell] or nil
        if not finite(h) then return 0 end
        return h / (r.dur / 60)
    end
    local function avg(from, to, spell)
        local s = 0
        for i = from, to do s = s + rate(use[i], spell) end
        return s / (to - from + 1)
    end
    local spells = {}
    for _, r in ipairs(use) do
        if type(r.hits) == "table" then
            for spell in pairs(r.hits) do spells[spell] = true end
        end
    end
    local list = {}
    for spell in pairs(spells) do
        local top, bottom = avg(1, third, spell), avg(#use - third + 1, #use, spell)
        local b = (top - bottom) / math.max(top, bottom, 0.5)
        b = math.max(-1, math.min(1, b))
        list[#list + 1] = { spell = spell, top = top, bottom = bottom, bias = b }
    end
    table.sort(list, function(x, y)
        local ax, ay = math.abs(x.bias), math.abs(y.bias)
        if math.abs(ax - ay) > 1e-9 then return ax > ay end
        return tostring(x.spell) < tostring(y.spell)
    end)
    -- The opener (Flow's Analyze): the first cast the best third of
    -- fights most often opened with; nil when none was recorded.
    local openers = {}
    for i = 1, third do
        local o = use[i].opener
        if type(o) == "string" then openers[o] = (openers[o] or 0) + 1 end
    end
    local opener, openerN = nil, 0
    for o, n in pairs(openers) do
        if n > openerN then opener, openerN = o, n end
    end
    return { count = #use, spells = list, opener = opener }
end

-- Bias's filter (Flow's Insights filter): a strong enough lean, and the
-- spell used often enough on one side.
local function counts(d)
    return math.abs(d.bias) >= PR.MIN_BIAS and (d.top >= PR.MIN_RATE or d.bottom >= PR.MIN_RATE)
end

-- Pure: { [spell] = bias } for one bucket, or nil when fewer than
-- MIN_SAMPLES fights count (Relearn: stale learning is dropped).
function PR.Bias(rows, kind, role, level)
    local a = PR.Analyze(rows, kind, role, level)
    if a == nil then return nil end
    local out = {}
    for _, d in ipairs(a.spells) do
        if counts(d) then out[d.spell] = d.bias end
    end
    return out
end

function PR.Insights(rows, kind, role, level)
    local out = {}
    local a = PR.Analyze(rows, kind, role, level)
    if a == nil then return out end
    local word = PR.KIND_WORD[kind]
    if word == nil then word = tostring(kind) end
    -- C-51(b): first, how often the casts you chose were the suggestion.
    local top, bottom = PR.Follow(rows, kind, role, level)
    if top ~= nil and math.abs(top - bottom) >= PR.FOLLOW_GAP then
        out[1] = PR.FOLLOW:format(word, math.floor(top * 100 + 0.5), math.floor(bottom * 100 + 0.5))
    end
    if a.opener ~= nil and #out < PR.INSIGHTS_MAX then
        out[#out + 1] = PR.OPENER:format(word, a.opener)
    end
    for _, d in ipairs(a.spells) do
        if #out >= PR.INSIGHTS_MAX then break end
        if counts(d) then out[#out + 1] = PR.INSIGHT:format(word, tostring(d.spell), d.top, d.bottom) end
    end
    return out
end

-- fightsOf() -> Fights.lua's list, newest first (UI/FightLog.lua's
-- fights()); given for tests.
function PR.Declare(k, diag, fightsOf)
    local api = {}
    local ctx, pending
    local version, cache = 0, {}
    if type(fightsOf) ~= "function" then
        fightsOf = function()
            local log = ns.fightLog
            if type(log) == "table" and type(log.fights) == "function" then return log.fights() end
            return nil
        end
    end

    local function on() return ctx ~= nil and ctx.settings:get(PR.SETTING) ~= false end
    local function rows() return ctx.store:get("char", PR.PATH) or {} end
    local function level()
        local client = ctx.client
        if type(client.level) ~= "function" then return nil end
        local ok, v = pcall(client.level)
        if ok and finite(v) then return v end
        return nil
    end
    local function role()
        local r = ctx.settings:get("spec.role")
        if r == "dps" or r == "heal" or r == "tank" then return r end
        return nil
    end

    -- The newest closed fight, kept once.
    local function take()
        pending = nil
        if not ctx then return end
        local ok, list = pcall(fightsOf)
        if not ok or type(list) ~= "table" then return end
        local f = list[1]
        if type(f) ~= "table" or not finite(f.started) then return end
        local kept = rows()
        for _, r in ipairs(kept) do
            if r.at == f.started then return end
        end
        local row = PR.Row(f, role(), level())
        if not row then return end
        row.at = f.started
        ctx.store:set("char", PR.PATH, PR.Keep(kept, row))
        version = version + 1
    end

    -- { [spell] = bias } for this kind and role, or nil (off, not enough).
    function api.Bias(kind, r)
        if not ctx or not on() then return nil end
        local lv = level()
        if lv == nil then return nil end
        local key = tostring(kind) .. "|" .. tostring(r) .. "|" .. lv .. "|" .. version
        if cache[key] == nil then
            local b = PR.Bias(rows(), kind, r, lv)
            if b == nil then cache[key] = false else cache[key] = b end
        end
        if cache[key] == false then return nil end
        local out = {}
        for spell, v in pairs(cache[key]) do out[spell] = v end
        return out
    end

    -- C-51(a): the lines for this kind, your role and level now.
    function api.Insights(kind)
        if not ctx or not on() then return {} end
        local lv = level()
        if lv == nil then return {} end
        return PR.Insights(rows(), kind, role(), lv)
    end

    local function reset()
        ctx.store:set("char", PR.PATH, {})
        version, cache = version + 1, {}
    end

    k:Module({
        name = PR.NAME,
        needs = { "client", "settings", "store", "sched", "bus" },
        provides = { Bias = api.Bias, Insights = api.Insights },
        settings = { {
            key = PR.SETTING, scope = "char", type = "bool", default = true,
            label = "Learn from your best fights",
            help = "Among spells of about equal worth, the key leans to the one you cast more in your best fights. "
                .. "It never adds a spell. Say " .. PR.WORD .. " reset to forget.",
            group = "combat.rotation", synonyms = { "learn", "profiler", "best fights", "adaptive" },
        } },
        start = function(c)
            ctx = c
            c.bus:on(PR.NAME, "PLAYER_REGEN_ENABLED", function()
                if pending or not on() then return end
                pending = c.sched:after(PR.NAME, PR.WAIT, take)
            end)
        end,
        stop = function()
            if type(pending) == "function" then pcall(pending) end
            pending, ctx = nil, nil
        end,
    })

    local function say(line)
        if ctx then ctx.client.print(ns.id.title .. ": " .. line) end
    end
    if diag and type(diag.commands) == "table" then
        diag.commands[PR.WORD] = function(rest)
            if not ctx then return end
            if tostring(rest or ""):lower():match("^%s*reset") then
                reset()
                say("profiler: your fights are forgotten; nothing learned now.")
                return
            end
            local n = #rows()
            say(string.format("profiler: %s; %d fight(s) kept.", on() and "on" or "off", n))
            -- C-51(a): what was learned, for each kind of fight.
            for _, kind in ipairs({ "solo", "elite", "group" }) do
                for _, line in ipairs(api.Insights(kind)) do say(line) end
            end
        end
        if type(diag.help) == "table" then diag.help[PR.WORD] = PR.HELP end
    end
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.profiler = PR.Declare(ns, ns.diag)
