-------------------------------------------------------------------------------
-- Flow - Nav/CleanMap.lua
-- A clean map: Questie's townsfolk icons off, Flow shows what your step needs (0.35.682).
--
-- "I like a clean map. I just want Flow to turn it on ... if I clear all those, I don't see a way to
-- go reset them back." Questie draws an icon for every kind of townsfolk you tick in its minimap
-- button's menu (class trainer, banker, flight master, your professions' trainers...), all over the
-- map and minimap. Flow already ticks the game's own minimap tracking for the kind your next step
-- needs and unticks it after (Tracking.lua), so those icons are mostly in the way.
--
-- "Clean map" (Flow Setup, and Flow Settings, Travel and Questing):
--   * On: Flow keeps a copy of your Questie townsfolk choices, then turns them all off, in Questie's
--     own settings (the same ones its menu changes) and redraws Questie's icons from them.
--   * Off: your copy goes back exactly as it was.
--   * "Questie's own defaults" (/flow cleanmap defaults): what Questie ships with, read from Questie
--     itself (Flow keeps no copy of Questie's data), and Clean map off.
-- Questie's available, trivial and objective marks are not touched; only the townsfolk icons. A kind
-- you tick in Questie's menu afterwards stays on: Flow clears once, when you turn this on.
-- Flow never needs Questie's icons: its steps read where NPCs stand from Questie's database.
-------------------------------------------------------------------------------

local _, ns = ...
local C = {}
ns.cleanMap = C

-- Kept for the account, by Questie's profile name: Questie's settings are one "Default" profile
-- shared by every character (its AceDB New(..., true)). Kept per character, a second character
-- would have kept the already cleared choices as "yours" and put those back.
-- Pure: the name a Questie settings table is kept under.
function C.ProfileName(db)
    if type(db) == "table" and type(db.GetCurrentProfile) == "function" then
        local ok, name = pcall(db.GetCurrentProfile, db)
        if ok and type(name) == "string" and name ~= "" then return name end
    end
    return "Default"
end
local function store()
    ns.db.cleanMap = ns.db.cleanMap or {}
    local all = ns.db.cleanMap
    all.byProfile = all.byProfile or {}
    local name = C.ProfileName(Questie and Questie.db)
    all.byProfile[name] = all.byProfile[name] or {}
    return all.byProfile[name]
end
ns:OnLoad(function(saved) saved.cleanMap = saved.cleanMap or {} end)

-- Questie's settings, or nil when Questie isn't loaded.
function C.Profile()
    local p = Questie and Questie.db and Questie.db.profile
    if type(p) == "table" then return p end
    return nil
end

-- Pure: a copy of what's ticked: { config = { [kind] = bool }, known = bool }.
function C.Copy(profile)
    local out = { config = {}, known = profile and profile.townsfolkKnownProfessions == true or false }
    for k, v in pairs(type(profile) == "table" and type(profile.townsfolkConfig) == "table" and profile.townsfolkConfig or {}) do
        out.config[k] = v == true
    end
    return out
end

-- Pure: how many kinds a copy has ticked (known professions counts as one).
function C.CountOn(copy)
    local n = 0
    for _, v in pairs(copy and copy.config or {}) do if v then n = n + 1 end end
    if copy and copy.known then n = n + 1 end
    return n
end

-- Pure: put a copy into Questie's settings (every kind it names; the rest of the profile untouched).
--   clear: true = every kind off instead.
function C.Apply(profile, copy, clear)
    if type(profile) ~= "table" then return false end
    profile.townsfolkConfig = type(profile.townsfolkConfig) == "table" and profile.townsfolkConfig or {}
    local cfg = profile.townsfolkConfig
    if clear then
        for k in pairs(cfg) do cfg[k] = false end
        profile.townsfolkKnownProfessions = false
    else
        for k in pairs(cfg) do if copy.config[k] == nil then cfg[k] = false end end
        for k, v in pairs(copy.config) do cfg[k] = v and true or false end
        profile.townsfolkKnownProfessions = copy.known and true or false
    end
    return true
end

-- Questie draws its icons again from its settings (its own login pass, which first takes every
-- townsfolk icon away). Out of a fight: put off until it ends.
local pending = false
function C.Redraw()
    if InCombatLockdown and InCombatLockdown() then pending = true return "later" end
    pending = false
    local L = QuestieLoader
    if not (L and L.ImportModule) then return "no Questie" end
    local ok, menu = pcall(L.ImportModule, L, "QuestieMenu")
    if not (ok and type(menu) == "table" and type(menu.OnLogin) == "function") then return "no Questie menu" end
    local okDraw, err = pcall(menu.OnLogin, menu, true)
    if type(menu.RefreshKnownProfessionTrainers) == "function" then pcall(menu.RefreshKnownProfessionTrainers) end
    if not okDraw then
        ns:Log("nav", "clean map: Questie's icons couldn't be redrawn: " .. tostring(err))
        return "failed"
    end
    return "done"
end
ns:On("PLAYER_REGEN_ENABLED", function() if pending then C.Redraw() end end)

function C.On() return ns.db ~= nil and store().on == true end

-- Turn the clean map on or off. -> true when Questie's settings changed.
function C.Set(on)
    local p = C.Profile()
    if not p then return false end
    local s = store()
    if on then
        if not s.on then
            s.saved = C.Copy(p)   -- (your choices, kept to put back)
            s.on = true
            C.Apply(p, nil, true)
            ns:Log("nav", string.format("clean map on: Questie's townsfolk icons off (%d kind(s) kept to put back)", C.CountOn(s.saved)))
        end
    else
        if s.on then
            s.on = false
            if s.saved then C.Apply(p, s.saved) end
            ns:Log("nav", string.format("clean map off: Questie's townsfolk icons back as they were (%d kind(s))", C.CountOn(s.saved)))
        end
    end
    C.Redraw()
    return true
end

-- Questie's own defaults, read from Questie: { config, known }, or nil.
function C.QuestieDefaults()
    local L = QuestieLoader
    if not (L and L.ImportModule) then return nil end
    local ok, mod = pcall(L.ImportModule, L, "QuestieOptionsDefaults")
    if not (ok and type(mod) == "table" and type(mod.Load) == "function") then return nil end
    local okLoad, d = pcall(mod.Load, mod)
    local prof = okLoad and type(d) == "table" and d.profile
    if type(prof) ~= "table" or type(prof.townsfolkConfig) ~= "table" then return nil end
    return C.Copy(prof)
end

-- Questie's icons as Questie ships them; Clean map off (and your saved copy dropped).
function C.UseQuestieDefaults()
    local p, d = C.Profile(), C.QuestieDefaults()
    if not (p and d) then return false end
    local s = store()
    s.on, s.saved = false, nil
    C.Apply(p, d)
    ns:Log("nav", string.format("clean map: Questie's own defaults (%d kind(s))", C.CountOn(d)))
    C.Redraw()
    return true
end

-------------------------------------------------------------------------------
-- Where you switch it
-------------------------------------------------------------------------------
C.LABEL = "Clean map: Flow shows what your step needs"
C.WHY = "Questie's townsfolk icons (trainers, bankers, flight masters...) off: Flow shows the kind your next step needs on the minimap, and nothing else. Your Questie choices are kept: turn this off and they come back as they were. Questie's quest marks aren't touched."

ns:Register("setupItem", "cleanMap", {
    order = 47, label = C.LABEL, why = C.WHY,
    available = function() return C.Profile() ~= nil end,
    isOn = function() return C.On() end,
    set = function(on) C.Set(on) end,
    suggested = true, isNew = true,
    default = function() return false end,   -- (Questie as it is)
})

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "travel.map", label = "Clean map", note = "(Questie's townsfolk icons off; Flow shows what your step needs)",
        tip = C.WHY .. " /flow cleanmap defaults: Questie's icons as Questie ships them.",
        get = function() return C.On() end,
        set = function(on) C.Set(on) end }
end

function C.Lines()
    local s = store()
    local p = C.Profile()
    local out = { string.format("Flow: clean map: %s%s", C.On() and "on" or "off",
        p and "" or " (Questie isn't loaded)") }
    if s.saved then out[#out + 1] = string.format("  your Questie choices kept to put back: %d kind(s) on", C.CountOn(s.saved)) end
    if p then out[#out + 1] = string.format("  Questie's townsfolk icons now: %d kind(s) on", C.CountOn(C.Copy(p))) end
    return out
end

ns.commands.cleanmap = function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then
        if not C.Set(arg == "on") then ns:Print("Questie isn't loaded.") return end
    elseif arg == "defaults" then
        if not C.UseQuestieDefaults() then ns:Print("Questie's defaults can't be read (Questie isn't loaded?).") return end
    end
    for i, l in ipairs(C.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end
