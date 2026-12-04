-------------------------------------------------------------------------------
-- Flow - Rotation/TargetButton.lua
-- A target button for a single named kill. When the step you're heading
-- to is "kill this one named mob" -- the objective names one creature and
-- asks for exactly one of it, not yet killed -- a button stands by Flow's
-- icon with the mob's name written on its face. Press it and the mob is
-- your target.
--
-- The design is Z-Flow's (the fork's target button for named quest mobs,
-- Nav/MobHopStep.lua's "targetStep"): the same reading of the step --
-- a monster objective, exactly one npc in the quest data, a count of
-- exactly one, none yet killed -- and the same rule the owner settled:
-- specific named mobs only, never a kill-count step. Z-Flow's button was
-- never finished at two edges: it stood at a fallback place, and its face
-- carried a fixed word ("Target:") because the client handles for docking
-- it and writing the mob's name on it were never built. Both are finished
-- here with Flow's own pieces: the button is placed and moved like Flow's
-- other buttons (RestorePlace + the move handle, Ctrl + drag), and the
-- mob's name itself is written on the face, shortened to fit.
--
-- Why the press is not a macro: Z-Flow aimed its button with a
-- "/targetexact <name>" macro. On this client macro buttons are ignored
-- -- Flow learned that from its fight records and says so in three
-- places (Rotation/Cast.lua, Rotation/Actions.lua, and the self button's
-- campfire note: a "/sit" macro button did nothing, 0.35.147). So this
-- button targets the way Flow already targets quest NPCs for its heal
-- steps (Actions.lua's HealStep, Cast.lua's "target" kind): a secure
-- button whose action is the game's own "target" type, aimed at the
-- mob's nameplate unit while the mob is in sight. While it isn't, the
-- button stands greyed with the name on it and its press does nothing;
-- it arms itself the moment the nameplate is on your screen, which is
-- when you could target the mob yourself. An add-on cannot target a
-- creature it cannot see without a macro, and macros don't run here:
-- that is the honest edge of this, stated rather than hidden.
--
-- The button is secure, so nothing about it changes in a fight: Flow
-- re-aims it only out of combat, and a step that changes mid-fight is
-- picked up when the fight ends (PLAYER_REGEN_ENABLED), the same
-- discipline as the cast button and the self button. "Target button for
-- a named kill" in Flow Settings (Easy keys) turns it on; like the self
-- button and the cooldown row it is off until you ask for it, so a new
-- button never appears on the screen of a player who never asked.
--
-- Not run in game: see PR-DESCRIPTION.md. The in-fight behaviour above
-- is by construction (every change is behind the combat check), not
-- observed.
-------------------------------------------------------------------------------

local _, ns = ...
local A = ns.api
local TB = {}
ns.targetButton = TB

TB.SIZE = 52          -- the self button's side (BuffButton.lua's BB.SIZE)
TB.TICK = 0.25        -- seconds between looks
TB.WORD_LINE = 13     -- the most letters of the mob's name on one line of its face

local function cfg()
    ns.db.targetButton = ns.db.targetButton or {}
    return ns.db.targetButton
end

-- Off unless you turn it on (the self button's rule).
function TB.On() return ns.db ~= nil and cfg().enabled ~= false end   -- combined build: on unless turned off (the PR keeps upstream's opt-in)

-------------------------------------------------------------------------------
-- Pure parts
-------------------------------------------------------------------------------

-- A number or a list of them -> the whole ids above 0, as a list
-- (Z-Flow's idList, the same reading as Nav/QuestRead.lua's).
local function idList(v)
    local out = {}
    if type(v) == "number" then v = { v } end
    if type(v) ~= "table" then return out end
    for _, n in ipairs(v) do
        if type(n) == "number" and n > 0 and n == math.floor(n) then out[#out + 1] = n end
    end
    return out
end

-- A function of a Questie module, called both ways it is written in
-- Questie: db.Fn(id), then db:Fn(id). An error is no answer
-- (Goals.lua's call, the same reading).
local function call(db, fname, id)
    if type(db) ~= "table" or type(db[fname]) ~= "function" then return nil end
    local ok, r = pcall(db[fname], id)
    if ok and type(r) == "table" then return r end
    ok, r = pcall(db[fname], db, id)
    if ok and type(r) == "table" then return r end
    return nil
end

-- An objective's have and need: the game's numbers where it gives them,
-- else read from its words by ns.quests.Counts (Goals.lua's reading).
local function countsOf(obj)
    local have = tonumber(obj.numFulfilled)
    if have == nil then have = tonumber(obj.have) end
    local need = tonumber(obj.numRequired)
    if need == nil then need = tonumber(obj.need) end
    if need == nil and ns.quests and ns.quests.Counts then
        local h, n = ns.quests.Counts({ have = have, need = need, text = obj.text })
        if have == nil then have = h end
        need = n
    end
    return have, need
end

-- Pure: the quest id and objective index a plan goal stands for, or nil.
-- Only a kill goal of your own route counts: the key is "quest:objective"
-- (Goals.lua), and a party member's quest (goal.helping) is not read from
-- your log.
function TB.KeyOf(goal)
    if type(goal) ~= "table" then return nil end
    if goal.kind ~= "kill" then return nil end
    if goal.helping then return nil end
    if type(goal.key) ~= "string" then return nil end
    local qid, oi = goal.key:match("^(%d+):(%d+)$")
    if qid == nil then qid, oi = goal.key:match(":(%d+):(%d+)$") end
    if qid == nil then return nil end
    return tonumber(qid), tonumber(oi)
end

-- Pure: is this goal a single named kill, and which mob? -> { name, npc,
-- quest, objective } or nil. The reading is Z-Flow's, on Flow's data:
--   goal:       the plan's current goal (plan[1].goal)
--   quest:      the quest's Questie row (db.GetQuest(quest id)); its
--               ObjectiveData[i] is objective i of the log
--   objectives: the log's objectives for the quest, in order
--               (C_QuestLog.GetQuestObjectives)
--   db:         the QuestieDB module, for GetNPC(id).name
-- The objective must be a monster objective naming exactly ONE npc, and
-- its count must be exactly one with none yet done. No count in the
-- data, no button: never guessed (a kill-count step whose last one is
-- still to get has need > 1, so it never qualifies).
function TB.Spec(goal, quest, objectives, db)
    local qid, oi = TB.KeyOf(goal)
    if qid == nil then return nil end
    if type(quest) ~= "table" or type(quest.ObjectiveData) ~= "table" then return nil end
    local od = quest.ObjectiveData[oi]
    if type(od) ~= "table" or od.Type ~= "monster" then return nil end
    local ids = idList(od.Id)
    if #ids ~= 1 then return nil end
    if type(objectives) ~= "table" then return nil end
    local obj = objectives[oi]
    if type(obj) ~= "table" or obj.finished then return nil end
    local have, need = countsOf(obj)
    if need ~= 1 then return nil end
    if have == nil or have >= need then return nil end
    local npc = call(db, "GetNPC", ids[1])
    if type(npc) ~= "table" or type(npc.name) ~= "string" or npc.name == "" then return nil end
    if npc.name:find("\n", 1, true) then return nil end
    return { name = npc.name, npc = ids[1], quest = qid, objective = oi }
end

-- Pure: the label for a spec, as the self button words its steps.
function TB.Label(spec)
    if type(spec) ~= "table" or type(spec.name) ~= "string" or spec.name == "" then return nil end
    return "Target: " .. spec.name
end

-- Pure: the mob's name as it goes on the face: as it is when it fits on
-- one line, else packed onto two, else cut short with an ellipsis. The
-- face is TB.SIZE wide; a name is never left to spill off it (the full
-- name is in the button's tooltip).
function TB.FaceWord(name)
    if type(name) ~= "string" then return nil end
    local trimmed = name:match("^%s*(.-)%s*$")
    if trimmed == "" then return nil end
    if #trimmed <= TB.WORD_LINE then return trimmed end
    local words = {}
    for w in trimmed:gmatch("%S+") do words[#words + 1] = w end
    if #words <= 1 then return trimmed:sub(1, TB.WORD_LINE - 1) .. "…" end
    local line1, line2 = "", ""
    local i = 1
    while i <= #words do
        local cand
        if line1 == "" then cand = words[i] else cand = line1 .. " " .. words[i] end
        if #cand > TB.WORD_LINE then break end
        line1 = cand
        i = i + 1
    end
    if line1 == "" then
        line1 = words[1]:sub(1, TB.WORD_LINE - 1) .. "…"
        i = 2
    end
    while i <= #words do
        local cand
        if line2 == "" then cand = words[i] else cand = line2 .. " " .. words[i] end
        if #cand > TB.WORD_LINE then break end
        line2 = cand
        i = i + 1
    end
    if i <= #words and line2 ~= "" and not line2:find("…", 1, true) then
        line2 = line2:sub(1, TB.WORD_LINE - 1) .. "…"
    end
    if line2 == "" then return line1 end
    return line1 .. "\n" .. line2
end

-- Pure: the nameplate unit to aim at for a name, from the units Flow can
-- see: { { token, name, dead, attack } } -> a token, or nil. The mob
-- must be alive and one you can attack (HealStep's wanted, for a kill).
function TB.MatchUnit(name, units)
    if type(name) ~= "string" or name == "" then return nil end
    if type(units) ~= "table" then return nil end
    local want = name:lower()
    for _, u in ipairs(units) do
        if type(u) == "table" and type(u.name) == "string" and u.name:lower() == want
            and not u.dead and u.attack then
            return u.token
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- The reading (game side)
-------------------------------------------------------------------------------

-- The spec for the step you're heading to now, or nil.
local function currentSpec()
    local N = ns.nav
    local plan = N and N.plan
    local step = plan and plan[1]
    local goal = step and step.goal
    if type(goal) ~= "table" then return nil end
    local qid = TB.KeyOf(goal)
    if qid == nil then return nil end
    local db = ns.quests and ns.quests.QuestieDB and ns.quests.QuestieDB()
    if not db then return nil end
    local quest = call(db, "GetQuest", qid)
    if not quest then return nil end
    local objectives
    if C_QuestLog and C_QuestLog.GetQuestObjectives then
        local ok, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
        if ok then objectives = objs end
    end
    return TB.Spec(goal, quest, objectives, db)
end

-- The units on nameplates around you, in MatchUnit's shape. Names are
-- read through ns.api.Safe, as Nav.lua's VisibleTarget reads them; no
-- plate is measured (Forever refuses that: "restricted regions").
local function seenUnits()
    local out = {}
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return out end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return out end
    for _, plate in ipairs(plates) do
        local token = plate.namePlateUnitToken
        if token == nil and plate.UnitFrame then token = plate.UnitFrame.unit end
        if token ~= nil and UnitExists(token) then
            local row = { token = token, name = A.Safe(UnitName(token)), dead = false, attack = false }
            if UnitIsDead(token) then row.dead = true end
            if UnitCanAttack("player", token) then row.attack = true end
            out[#out + 1] = row
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- The button
-------------------------------------------------------------------------------

local btn, tex, word
local shownSpec, aimedUnit, armed

local function build()
    btn = CreateFrame("Button", "FlowTargetButton", UIParent, "SecureActionButtonTemplate")
    btn:SetSize(TB.SIZE, TB.SIZE)
    btn:SetFrameStrata("MEDIUM")   -- (under the game's own windows, like Flow's buttons: 0.35.163)
    btn:RegisterForClicks("AnyUp", "AnyDown")
    -- Right-click never targets: it does nothing, as on the self button
    -- ("*" covers Shift, Ctrl and Alt + right-click too).
    btn:SetAttribute("*type2", "macro")
    btn:SetAttribute("*macrotext2", "")
    -- Unarmed until a mob is in sight: a press does nothing.
    btn:SetAttribute("type", "macro")
    btn:SetAttribute("macrotext", "")
    local back = btn:CreateTexture(nil, "BACKGROUND", nil, -1)
    back:SetPoint("TOPLEFT", -1, 1); back:SetPoint("BOTTOMRIGHT", 1, -1)
    back:SetColorTexture(0, 0, 0, 0.85)   -- (the cooldown faces' backing)
    tex = btn:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture("Interface\\Icons\\Ability_Hunter_SniperShot")   -- (Actions.lua's target icon)
    -- The mob's name on the face (Z-Flow's unfinished h.word, finished):
    -- shortened by TB.FaceWord, the full name in the tooltip.
    word = btn:CreateFontString(nil, "OVERLAY")
    word:SetFont(STANDARD_TEXT_FONT, 10, "OUTLINE")
    word:SetPoint("BOTTOMLEFT", 2, 2); word:SetPoint("BOTTOMRIGHT", -2, 2)
    word:SetJustifyH("CENTER")
    word:SetTextColor(1, 1, 1)
    -- Home: left of Flow's icon, past the self button's spot, on the
    -- buttons' own row; Ctrl + drag moves it, as Flow's buttons move.
    ns.RestorePlace(btn, cfg(), -128, -160)
    if ns.Placed then ns.Placed(btn, function() ns.RestorePlace(btn, cfg(), -128, -160) end) end
    if ns.MoveHandle then
        ns:MoveHandle(btn, { name = "the target button", save = function() return cfg() end })
    end
    btn:SetScript("OnEnter", function(self)
        if not shownSpec then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(TB.Label(shownSpec), 1, 1, 1)
        if armed then
            GameTooltip:AddLine("Click: target it.", 0.7, 0.7, 0.7, true)
        else
            GameTooltip:AddLine("Not in sight yet: the button can target it once its nameplate is on your screen.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    btn:Hide()
    return btn
end

-- One look, and the button brought up to date. Out of combat only: in a
-- fight nothing here runs at all, so the secure button keeps the aim it
-- took into the fight, and the new step is picked up at the fight's end.
local function tick()
    if not btn then return end
    if InCombatLockdown() then return end
    if not TB.On() then
        if btn:IsShown() then btn:Hide() end
        shownSpec, aimedUnit, armed = nil, nil, nil
        return
    end
    local spec = currentSpec()
    if not spec then
        if btn:IsShown() then btn:Hide() end
        shownSpec, aimedUnit, armed = nil, nil, nil
        return
    end
    if not shownSpec or shownSpec.name ~= spec.name then
        word:SetText(TB.FaceWord(spec.name))
        shownSpec = spec
        -- A new name: drop the old aim first, then re-aim below.
        btn:SetAttribute("type", "macro")
        btn:SetAttribute("macrotext", "")
        btn:SetAttribute("unit", nil)
        aimedUnit = nil
        armed = false
        tex:SetDesaturated(true)
    end
    local token = TB.MatchUnit(spec.name, seenUnits())
    if token ~= aimedUnit then
        if token then
            btn:SetAttribute("type", "target")
            btn:SetAttribute("unit", token)
        else
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", "")
            btn:SetAttribute("unit", nil)
        end
        aimedUnit = token
    end
    local nowArmed = token ~= nil
    if nowArmed ~= armed then
        armed = nowArmed
        tex:SetDesaturated(not armed)
    end
    if not btn:IsShown() then btn:Show() end
end
TB.Refresh = tick

function TB.Lines()
    local state = "off (Settings, Easy keys)"
    if TB.On() then state = "on" end
    local out = { "target button for a named kill: " .. state }
    if shownSpec then
        out[#out + 1] = "  standing for: " .. shownSpec.name
        if armed then out[#out + 1] = "  in sight: a press targets it (unit " .. tostring(aimedUnit) .. ")"
        else out[#out + 1] = "  not in sight: it arms when its nameplate is on your screen" end
    else
        out[#out + 1] = "  standing for: nothing (the step you're heading to names no single mob to kill)"
    end
    if TB.lastError then out[#out + 1] = "  last error: " .. TB.lastError end
    return out
end
if ns.commands then
    ns.commands.targetbutton = function()
        for i, l in ipairs(TB.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
    end
end

-------------------------------------------------------------------------------
-- Wiring
-------------------------------------------------------------------------------

ns:OnLoad(function()
    build()
    local driver = CreateFrame("Frame")
    local elapsed = 1
    driver:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < TB.TICK then return end
        elapsed = 0
        local ok, err = pcall(tick)
        if not ok then TB.lastError = tostring(err) end
    end)
    tick()
end)

ns:On("PLAYER_REGEN_ENABLED", function() tick() end)   -- a fight's end: the deferred re-aim lands
ns:On("QUEST_LOG_UPDATE", function() tick() end)
ns:On("PLAYER_ENTERING_WORLD", function() tick() end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "buffs",
        window = "buttons", label = "Target button for a named kill",
        note = "(a button that targets the one mob your step names)",
        tip = "When the step you're heading to is killing one named mob -- the quest names one creature and "
            .. "asks for exactly that one -- a button stands left of Flow's icon with the mob's name on it. "
            .. "Press it and the mob is your target. It aims the way Flow targets quest NPCs for its heal "
            .. "steps: at the mob's nameplate while the mob is in sight, so until its nameplate is on your "
            .. "screen the button stands greyed and a press does nothing. (A macro could name a mob you "
            .. "can't see, but on this client macro buttons are ignored, so Flow doesn't pretend otherwise.) "
            .. "Kill-count steps never get the button. In a fight the button keeps the aim it took in; a "
            .. "new step is picked up when the fight ends. Hold Ctrl and drag the button where you want "
            .. "it. Off: no button.",
        get = function() return TB.On() end,
        set = function(on)
            if on then cfg().enabled = true else cfg().enabled = false end
            tick()
        end,
    })
end
