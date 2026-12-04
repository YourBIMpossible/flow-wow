-------------------------------------------------------------------------------
-- Flow - Rotation/Cooldowns.lua
-- Your cooldowns, standing in a row: a face for each of your spells that
-- is on its own cooldown, soonest ready first, with the time left in the
-- middle of the picture and the game's dark sweep over it. Lay on Hands,
-- your bubble, your interrupt: cast one and its face stands here counting
-- down until you can use it again, instead of the wait living only on
-- your action bars. When nothing is cooling, nothing stands.
--
-- The design comes from Z-Flow (the fork), whose cooldown strip the owner
-- asked to have in Flow's own format: up to seven faces, soonest first,
-- the tracked set built by itself from every spell you know -- no list to
-- keep, nothing to tick. A spell joins the moment Flow can see it cooling
-- and leaves when it's ready. The global cooldown (the short spin after
-- every cast) never gets a face.
--
-- In a fight this game hides cooldown times from add-ons ("secret"
-- values: the reads answer as if nothing were cooling, which is why
-- Z-Flow's strip empties in a fight). Flow's buttons already solved that
-- for one icon (Display.lua): the game's own cooldown frame can still
-- draw the sweep, from the game's duration object, and count its own
-- numbers down. This row draws every face the same way, so the faces
-- stay up in a fight: where Flow can read the time it writes the seconds
-- itself; where it can't, the game counts. A cooldown that starts in a
-- fight on a spell Flow has never seen cooling is the one gap: Flow
-- notices the cast, and the face stands as soon as the game's sweep can
-- be drawn for it (a breath after the cast, so the global cooldown never
-- flashes a face), but its seconds are the game's, not Flow's, until
-- the fight ends and times can be read again.
--
-- The faces are look-only: no mouse, nothing cast, nothing secure. Move
-- the row like Flow's other buttons: hold Ctrl and drag it.
-- "Cooldowns in a row" in Flow Settings (Combat and Class) turns it on; like
-- the self button it is off until you ask for it, so a row of faces
-- never appears for a player who never asked.
-------------------------------------------------------------------------------

local _, ns = ...
local A = ns.api
local CD = {}
ns.cooldowns = CD

CD.MAX_FACES = 7     -- the most faces standing at once (Z-Flow's cap)
CD.SIZE = 36         -- a face: the size of the biggest small icon beside Flow's icon
CD.GAP = 6           -- between faces (the small icons' gap)
CD.GCD = 1.6         -- a "cooldown" no longer than this is the global cooldown (ns.CooldownText's line)
CD.TICK = 0.2        -- seconds between looks
CD.PROBE_AFTER = 1.6 -- a cast in a fight is given this long before its face is tried (past the global cooldown)
CD.PROBE_KEEP = 900  -- a cast mark older than this (seconds) is forgotten

local function cfg()
    ns.db.cooldowns = ns.db.cooldowns or {}
    return ns.db.cooldowns
end

-- Off unless you turn it on (the self button's rule: a second display on
-- your screen is something you ask for, not something that arrives).
function CD.On() return ns.db ~= nil and cfg().enabled == true end

-- Pure: the seconds left on a cooldown the game let Flow read, or nil
-- when it isn't one worth a face: not cooling, already up, or only the
-- global cooldown.
function CD.Left(start, dur, now)
    if type(start) ~= "number" or type(dur) ~= "number" or type(now) ~= "number" then return nil end
    if start <= 0 or dur <= CD.GCD then return nil end
    local left = start + dur - now
    if left <= 0 then return nil end
    return left
end

-- Pure: soonest ready first; on a tie, by name, so the row never
-- shuffles between two looks at the same moment.
function CD.Order(rows)
    local out = {}
    for i, r in ipairs(rows or {}) do out[i] = r end
    table.sort(out, function(a, b)
        if a.left ~= b.left then return a.left < b.left end
        return tostring(a.spell) < tostring(b.spell)
    end)
    return out
end

-------------------------------------------------------------------------------
-- What is cooling
-------------------------------------------------------------------------------

local known = {}       -- every spell name in your spellbook, sorted
local seen = {}        -- [name] = { start, dur }: the last real read of its cooldown
local casts = {}       -- [name] = when you cast it (for spells first seen cooling in a fight)

local function rescanKnown()
    if not CD.On() then known = {}; return end   -- (off: no spellbook reads at all)
    local set = {}
    if A.KnownSpells then
        local ok, got = pcall(A.KnownSpells)
        if ok and type(got) == "table" then set = got end
    end
    known = {}
    for name in pairs(set) do known[#known + 1] = name end
    table.sort(known)
end

-- The rows for this look, in two kinds:
--   timed: { spell, left } -- Flow read the cooldown (just now, or at the
--     last moment the game let it: the remembered start and length carry
--     a face through a fight, and the game's frame draws its sweep).
--   probes: { spell, at } -- cast in a fight and never yet read cooling:
--     the paint tries the game's sweep for them and keeps the face only
--     if the game draws one.
local function scan(now)
    local timed, timedSet = {}, {}
    -- In a fight the game hides every cooldown's time, so reading the whole
    -- spellbook five times a second would read nothing: only what Flow last
    -- saw cooling is carried, from memory.
    local names = known
    if InCombatLockdown and InCombatLockdown() then
        names = {}
        for name in pairs(seen) do names[#names + 1] = name end
    end
    for _, name in ipairs(names) do
        local start, dur
        if names == known then start, dur = A.CooldownRaw(name) end
        local left = CD.Left(start, dur, now)
        if left then
            seen[name] = { start = start, dur = dur }
            timed[#timed + 1] = { spell = name, left = left }
            timedSet[name] = true
        else
            local sv = seen[name]
            if sv then
                local leftFromMemory = CD.Left(sv.start, sv.dur, now)
                if leftFromMemory then
                    timed[#timed + 1] = { spell = name, left = leftFromMemory }
                    timedSet[name] = true
                else
                    seen[name] = nil
                end
            end
        end
    end
    local probes = {}
    for name, at in pairs(casts) do
        if now - at > CD.PROBE_KEEP then
            casts[name] = nil
        elseif not timedSet[name] and now - at > CD.PROBE_AFTER then
            probes[#probes + 1] = { spell = name, at = at }
        end
    end
    table.sort(probes, function(a, b) return a.at < b.at end)
    return CD.Order(timed), probes
end

-------------------------------------------------------------------------------
-- The row
-------------------------------------------------------------------------------

local row, faces = nil, {}

local function buildFace(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CD.SIZE, CD.SIZE)
    f.back = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    f.back:SetPoint("TOPLEFT", -1, 1); f.back:SetPoint("BOTTOMRIGHT", 1, -1)
    f.back:SetColorTexture(0, 0, 0, 0.85)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints(); f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.timer = f:CreateFontString(nil, "OVERLAY")
    f.timer:SetFont(STANDARD_TEXT_FONT, math.max(9, math.floor(CD.SIZE * 0.42)), "OUTLINE")
    f.timer:SetPoint("CENTER")
    f.timer:SetTextColor(1, 0.95, 0.7)
    ns.AddCooldown(f, f.timer)
    f:EnableMouse(false)
    f:Hide()
    return f
end

local function build()
    local f = CreateFrame("Frame", "FlowCooldowns", UIParent)
    f:SetSize(CD.SIZE, CD.SIZE)
    f:SetFrameStrata("MEDIUM")   -- (under the game's own windows, like Flow's icon)
    ns.RestorePlace(f, cfg(), 66, -160)   -- right of Flow's icon's home spot
    -- Put back with Flow's other buttons after login and when the screen or UI scale changes.
    if ns.Placed then ns.Placed(f, function() ns.RestorePlace(f, cfg(), 66, -160) end) end
    for i = 1, CD.MAX_FACES do
        faces[i] = buildFace(f)
        if i == 1 then faces[i]:SetPoint("LEFT", f, "LEFT", 0, 0)
        else faces[i]:SetPoint("LEFT", faces[i - 1], "RIGHT", CD.GAP, 0) end
    end
    if ns.MoveHandle then
        ns:MoveHandle(f, { name = "the cooldowns", save = function() return cfg() end })
    end
    f:Hide()
    return f
end

-- Draw one row's spell on one face. False when the game draws nothing
-- for it (a probe that turned out not to be cooling, or a remembered
-- cooldown the game says is over): the caller hides the face.
local function paintFace(face, spell, now)
    local _, tex = A.SpellInfo(spell)
    face.tex:SetTexture(tex or "Interface\\Icons\\INV_Misc_QuestionMark")
    face.spell = spell
    local ok, how, start, dur = pcall(ns.SetCooldownFrame, face.cd, { spell = spell })
    if not ok then return false end
    if ns.GameCounts(how) then
        face.timer:SetText("")   -- the game is counting: its number is the timer
        face.how = how
        return true
    end
    if how == "readable" then
        face.timer:SetText(ns.CooldownText(start, dur, now))
        face.how = how
        return true
    end
    face.how = how
    return false
end

local shownCount = 0

local function tick()
    if not row then return end
    if not (CD.On() and ns.SetCooldownFrame and ns.AddCooldown) then
        if row:IsShown() then row:Hide() end
        shownCount = 0
        return
    end
    local now = GetTime()
    local timed, probes = scan(now)
    local n = 0
    local function offer(spell)
        if n >= CD.MAX_FACES then return true end   -- full: not a failure
        local face = faces[n + 1]
        if paintFace(face, spell, now) then
            n = n + 1
            face:Show()
            return true
        end
        return false
    end
    for _, r in ipairs(timed) do offer(r.spell) end
    for _, p in ipairs(probes) do
        if n < CD.MAX_FACES then
            if not offer(p.spell) then casts[p.spell] = nil end   -- the game drew nothing: not cooling
        end
    end
    for i = n + 1, CD.MAX_FACES do
        faces[i]:Hide()
        faces[i].spell = nil
    end
    shownCount = n
    if n == 0 then
        if row:IsShown() then row:Hide() end
    else
        row:SetWidth(n * CD.SIZE + (n - 1) * CD.GAP)
        if not row:IsShown() then row:Show() end
    end
end
CD.Refresh = tick

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------

ns:OnLoad(function()
    rescanKnown()
    row = build()
    local driver = CreateFrame("Frame")
    local elapsed = 1
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < CD.TICK then return end
        elapsed = 0
        local ok, err = pcall(tick)
        if not ok then CD.lastError = tostring(err) end
    end)
    tick()
end)

ns:On("SPELLS_CHANGED", rescanKnown)
ns:On("LEARNED_SPELL_IN_SKILL_LINE", rescanKnown)
ns:On("PLAYER_ENTERING_WORLD", function() rescanKnown(); tick() end)
ns:On("PLAYER_REGEN_ENABLED", function()   -- times can be read again: exact seconds come back
    casts = {}
    tick()
end)
-- (No look on SPELL_UPDATE_COOLDOWN: it fires several times a cast, and the
-- 0.2 s look already follows it.)

-- Pure: whether a spell's own cooldown (milliseconds, as the game gives it)
-- is longer than the global one, i.e. worth a face. Unknown: no.
function CD.HasOwnCooldown(baseMs)
    return type(baseMs) == "number" and baseMs > CD.GCD * 1000
end

-- A cast in a fight, of a spell with a cooldown of its own that Flow has
-- never seen cooling: remember it, so its face can be tried from the game's
-- own sweep (see the head note). A spell with no cooldown of its own (Holy
-- Light, a seal) is never marked: in a fight the game can't tell Flow it
-- isn't cooling, and it would stand as a blank face.
ns:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit ~= "player" or not CD.On() then return end
    local id = ns.api.Safe(spellID)
    if type(id) ~= "number" then return end
    local base
    if GetSpellBaseCooldown then
        local ok, ms = pcall(GetSpellBaseCooldown, id)
        if ok then base = ns.api.Safe(ms) end
    end
    if not CD.HasOwnCooldown(base) then return end
    local name = ns.api.Safe(A.SpellInfo(id))
    if type(name) == "string" and not seen[name] then casts[name] = GetTime() end
end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "combat",
        window = "buttons", label = "Cooldowns in a row",
        note = "(your long waits, counted down where you can see them)",
        tip = "A row of faces, one for each of your spells on its own cooldown -- Lay on Hands, your bubble, your "
            .. "interrupt -- soonest ready first, with the seconds left in the middle and the game's sweep over the "
            .. "picture. Flow finds them itself from the spells you know; there is no list to keep. In a fight the "
            .. "game hides cooldown times from add-ons, so the game's own frame draws those faces and counts them "
            .. "down, the way Flow's icon already does: the faces stay up. When nothing is cooling, nothing stands. "
            .. "Hold Ctrl and drag the row where you want it. Off: no row.",
        get = function() return CD.On() end,
        set = function(on)
            if on then cfg().enabled = true else cfg().enabled = false end
            rescanKnown()
            tick()
        end,
    })
end

function CD.Lines()
    local state = "off (Settings, Combat and Class)"
    if CD.On() then state = "on" end
    local out = { "cooldowns in a row: " .. state }
    out[#out + 1] = "  spells you know: " .. tostring(#known)
    out[#out + 1] = "  faces up now: " .. tostring(shownCount)
    for i = 1, shownCount do
        local face = faces[i]
        if face and face.spell then
            local how = face.how
            local words = "Flow reads the time"
            if ns.GameCounts(how) then words = "the game draws it (a fight)" end
            out[#out + 1] = "  " .. face.spell .. ": " .. words
        end
    end
    if CD.lastError then out[#out + 1] = "  last error: " .. CD.lastError end
    return out
end
ns.commands.cooldowns = function()
    for i, l in ipairs(CD.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end
