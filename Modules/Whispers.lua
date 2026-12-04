-------------------------------------------------------------------------------
-- Flow - Whispers.lua
-- Flow Whispers: your whispers kept through a /reload and a logout (0.35.521).
--
-- "I can't tell you how many times I'm just reloading ... all my personal
-- chats are just disappearing. And it'd be nice when I log back in if we
-- could restore those in some capacity so I can see where I left off in a
-- conversation, or if I closed it and somebody had just messaged me and I
-- saw it flash, but I didn't get to see the message."
--
-- The game empties every chat window at a reload. So every whisper you get
-- or send (Battle.net whispers too) is kept for this character, the newest
-- W.KEEP. After a reload or a login, the last few from the past day go back
-- into the chat window that shows your whispers, under one grey line saying
-- they're from before; the names can be clicked to whisper back. Flow
-- Whispers (/flow whispers) has all of them, with the date.
-- Flow Settings, General and Appearance, turns the lines in chat off.
-------------------------------------------------------------------------------

local _, ns = ...
local W = {}
ns.whispers = W

W.KEEP = 300               -- whispers kept
W.REPLAY = 15              -- put back into chat after a reload, at most
W.REPLAY_AGE = 24 * 3600   -- and none older than this (seconds)

ns:OnLoad(function(saved)
    saved.whispers = saved.whispers or {}
    saved.whispers.log = saved.whispers.log or {}
end)
ns:PerCharacter("whispers.log")   -- one character's conversations
ns:PerCharacter("whispers.shownTo")   -- (0.35.663) put back into chat up to here

local function cfg() return ns.db.whispers end
local function log() return cfg().log end
function W.ReplayOn() return not (ns.db and ns.db.whispers and ns.db.whispers.replay == false) end

-------------------------------------------------------------------------------
-- Pure parts (tested)
-------------------------------------------------------------------------------

-- Adds one whisper to a list, the oldest dropped past `keep`. -> the entry,
-- or nil for nothing worth keeping (a value the game hides, an empty line).
function W.Add(list, entry, keep)
    if type(entry) ~= "table" or type(entry.text) ~= "string" or entry.text == "" or type(entry.who) ~= "string" or entry.who == "" then
        return nil
    end
    list[#list + 1] = entry
    keep = keep or W.KEEP
    local extra = #list - keep
    if extra > 0 then
        for _ = 1, extra do table.remove(list, 1) end
    end
    return entry
end

-- The whispers to put back into chat: the newest `max`, none older than
-- `age` seconds before `now`, oldest first. upTo: none after this moment
-- (one that came in since the reload is in the chat window already).
-- (0.35.663) after: none at or before this moment (put back once already: W.Replay).
function W.Recent(list, now, max, age, upTo, after)
    local out = {}
    max, age = max or W.REPLAY, age or W.REPLAY_AGE
    for i = #(list or {}), 1, -1 do
        local e = list[i]
        if #out >= max then break end
        local t = type(e) == "table" and tonumber(e.t) or 0
        if t >= now - age and (not upTo or t <= upTo) and (not after or t > after) then table.insert(out, 1, e) end
    end
    return out
end

-- A name with its realm cut off when it's your own realm's ("Name-Realm"),
-- or when nothing follows the dash. mine: your realm (the game's, when not
-- given; on Forever it can be empty).
function W.ShortName(who, mine)
    if type(who) ~= "string" then return "?" end
    local name, realm = who:match("^([^%-]+)%-(.*)$")
    if not name then return who end
    if realm == "" then return name end
    if mine == nil then mine = GetRealmName and GetRealmName() or nil end
    if type(mine) == "string" and mine ~= "" and realm:gsub("%s", "") == mine:gsub("%s", "") then return name end
    return who
end

-- One whisper as a chat line: "[Name] whispers: hi" / "To [Name]: hi", the
-- name a link to whisper back (not for a Battle.net friend: their name
-- isn't a character's). stamp: the time in front (grey), or nil. plain: no
-- link (Flow Whispers: a link clicked there would be add-on code opening the
-- chat box, which can taint it for the slash commands typed into it).
function W.Line(e, stamp, plain)
    local name = W.ShortName(e.who)
    local link = (e.bn or plain) and ("[" .. name .. "]") or ("|Hplayer:" .. e.who .. "|h[" .. name .. "]|h")
    local body = e.out and ("To " .. link .. ": " .. e.text) or (link .. " whispers: " .. e.text)
    return (stamp and ("|cff888888" .. stamp .. "|r ") or "") .. body
end

-- The colour the game gives whispers (pink), or a Battle.net whisper's (blue).
function W.Color(e)
    local info = ChatTypeInfo and ChatTypeInfo[e.bn and "BN_WHISPER" or "WHISPER"]
    if type(info) == "table" and info.r then return info.r, info.g, info.b end
    if e.bn then return 0, 1, 0.96 end
    return 1, 0.5, 1
end

-- The heading line put above the whispers back in chat.
function W.ReplayHeading(n, login)
    return string.format("Flow Whispers: %s from before you %s (/flow whispers for all)",
        n == 1 and "your last whisper" or ("your last " .. n .. " whispers"), login and "logged out" or "reloaded")
end

-------------------------------------------------------------------------------
-- Keeping them
-------------------------------------------------------------------------------

local Safe = ns.api and ns.api.Safe or function(v) return v end

-- A Battle.net friend's name for later: their BattleTag without the number
-- (the name the chat event gives only works in this session).
local function bnName(bnID)
    local BN = C_BattleNet
    local id = Safe(bnID)
    if id and BN and BN.GetAccountInfoByID then
        local ok, info = pcall(BN.GetAccountInfoByID, id)
        local tag = ok and type(info) == "table" and Safe(info.battleTag) or nil
        if type(tag) == "string" and tag ~= "" then return (tag:gsub("#%d+$", "")) end
    end
    return "Battle.net friend"
end

local frame   -- Flow Whispers, once built

local function keep(text, who, out, bn)
    text, who = Safe(text), Safe(who)
    if type(text) ~= "string" or type(who) ~= "string" then return end
    local e = W.Add(log(), { t = time(), who = who, text = text, out = out or nil, bn = bn or nil })
    if e and frame and frame:IsShown() then frame.msgs:AddMessage(W.Line(e, date("%d %b %H:%M", e.t), true), W.Color(e)) end
end

ns:On("CHAT_MSG_WHISPER", function(text, who) keep(text, who, false, false) end)
ns:On("CHAT_MSG_WHISPER_INFORM", function(text, who) keep(text, who, true, false) end)
ns:On("CHAT_MSG_BN_WHISPER", function(text, _, _, _, _, _, _, _, _, _, _, _, bnID) keep(text, bnName(bnID), false, true) end)
ns:On("CHAT_MSG_BN_WHISPER_INFORM", function(text, _, _, _, _, _, _, _, _, _, _, _, bnID) keep(text, bnName(bnID), true, true) end)

-------------------------------------------------------------------------------
-- Back into chat after a reload
-------------------------------------------------------------------------------

-- The chat windows that show whispers (the first window when none says so).
function W.Frames()
    local out = {}
    local has = ChatFrame_ContainsMessageGroup
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and has then
            local ok, yes = pcall(has, f, "WHISPER")
            if ok and yes then out[#out + 1] = f end
        end
    end
    if #out == 0 and DEFAULT_CHAT_FRAME then out[1] = DEFAULT_CHAT_FRAME end
    return out
end

W.replayed = 0
local loadedAt   -- when this load began (time())
ns:OnLoad(function() loadedAt = time() end)
-- (0.35.663) Each whisper goes back into chat once: at the first reload or login after it came. "Every time
-- I log into the game now, it shows me the last set of whisper messages ... if you've shown me it at least
-- twice ... then don't show it to me anymore ... I can run flow whispers to see all of them." What's been
-- put back is remembered (whispers.shownTo, per character); /flow whispers still has every one.
function W.Replay(login)
    if not W.ReplayOn() then return 0 end
    local c = cfg()
    local list = W.Recent(log(), time(), nil, nil, loadedAt, c.shownTo)
    c.shownTo = math.max(tonumber(c.shownTo) or 0, loadedAt or time())
    if #list == 0 then return 0 end
    for _, f in ipairs(W.Frames()) do
        f:AddMessage(W.ReplayHeading(#list, login), 0.6, 0.6, 0.6)
        for _, e in ipairs(list) do f:AddMessage(W.Line(e, date("%H:%M", e.t)), W.Color(e)) end
    end
    W.replayed = #list
    return #list
end

-- The first time into the world after this load: a login or a reload (each
-- loads Flow afresh), whatever this client says about which.
local entered = false
ns:On("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
    if entered then return end
    entered = true
    -- (A moment later: after the game's own lines at login, so they stay together at the bottom.)
    C_Timer.After(3, function() pcall(W.Replay, isLogin and not isReload) end)
end)

-------------------------------------------------------------------------------
-- Flow Whispers (the window)
-------------------------------------------------------------------------------

function W:Fill()
    if not frame then return end
    local msgs = frame.msgs
    msgs:Clear()
    local list = log()
    for _, e in ipairs(list) do msgs:AddMessage(W.Line(e, date("%d %b %H:%M", e.t), true), W.Color(e)) end
    frame.note:SetText(#list == 0 and "No whispers kept yet: they're kept from now on, through every reload."
        or string.format("%d whisper%s kept (the newest %d). Mouse wheel to scroll.", #list, #list == 1 and "" or "s", W.KEEP))
end

local function build()
    local f = CreateFrame("Frame", "FlowWhispers", UIParent)
    f:SetSize(520, 340)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 60)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.94)
    f.head = ns.theme:TitleBar(f, "Flow Whispers", "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
    f:EnableMouse(true)
    local p = cfg().point
    if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    ns:MakeMovable(f, cfg(), true)
    tinsert(UISpecialFrames, "FlowWhispers")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() f:Hide() end)   -- (our own: the game's handler can't close an add-on window in a fight)
    f.closeButton = close

    f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.note:SetPoint("TOPLEFT", 10, -30)
    f.note:SetPoint("TOPRIGHT", -90, -30)
    f.note:SetJustifyH("LEFT")

    local clear = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    clear:SetSize(70, 20)
    clear:SetPoint("TOPRIGHT", -10, -26)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function()
        wipe(log())
        W:Fill()
    end)
    f.clearButton = clear

    local m = CreateFrame("ScrollingMessageFrame", nil, f)
    m:SetPoint("TOPLEFT", 10, -52)
    m:SetPoint("BOTTOMRIGHT", -10, 10)
    m:SetFontObject(ChatFontNormal or GameFontHighlight)
    m:SetJustifyH("LEFT")
    m:SetFading(false)
    m:SetMaxLines(W.KEEP + 10)
    m:EnableMouseWheel(true)
    m:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    f.msgs = m
    f:Hide()
    return f
end

function W:Show()
    frame = frame or build()
    frame:Show()
    W:Fill()
    return frame
end
function W:Toggle()
    if frame and frame:IsShown() then frame:Hide() else W:Show() end
end
function W.Frame() return frame end   -- (tests)

-------------------------------------------------------------------------------

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "general.chat", label = "Your whispers back in chat after a reload",
        tip = "The game empties the chat windows at a reload. Flow keeps your whispers and, after a reload or a login, puts the last few from the past day back into the chat window that shows whispers. "
            .. "Flow Whispers (/flow whispers) has all of them either way.",
        get = function() return W.ReplayOn() end,
        set = function(on) cfg().replay = on and true or false end }
end

-- /flow whispers: the window; "/flow whispers replay on|off": the lines in chat.
ns.commands.whispers = function(arg)
    local a, b = (arg or ""):lower():match("^(%S*)%s*(%S*)")
    if a == "replay" and (b == "on" or b == "off") then
        cfg().replay = (b == "on")
        ns:Print("your whispers back in chat after a reload: " .. b)
        return
    end
    W:Toggle()
end

ns:Register("help", "whispers", { order = 16, title = "Flow Whispers", lines = {
    "/flow whispers - every whisper you got or sent on this character (the newest " .. W.KEEP .. "), kept through reloads and logouts.",
    "After a reload the last few from the past day go back into your chat window. /flow whispers replay on|off.",
} })
