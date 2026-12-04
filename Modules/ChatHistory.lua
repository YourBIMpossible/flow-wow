-------------------------------------------------------------------------------
-- Flow - ChatHistory.lua
-- What you typed in chat, kept over a /reload (0.35.652).
--
-- "When I run reload, it loses my buffer. So when I hit alt up ... it will go
-- back to the last command, but as soon as I hit reload, that's all wiped
-- out. Can we keep that history buffer running and reload it when I reload?"
--
-- The game keeps each chat box's history (Alt + Up / Down) only until the UI
-- is reloaded. Flow watches what goes into it (a hook: nothing of the game's
-- is replaced) and keeps the last CH.MAX lines for this character; after a
-- reload or login it puts them back into every chat box, oldest first, so
-- Alt + Up starts with the last thing you typed. Flow Settings, On your
-- screen: "Keep what you typed in chat over a reload".
-------------------------------------------------------------------------------

local _, ns = ...
local CH = {}
ns.chatHistory = CH

CH.MAX = 60

function CH.On() return not (ns.db and ns.db.chatHistory and ns.db.chatHistory.off == true) end

-- Pure: a line added to the kept list: the same line again moves to the end; at most `max` kept.
function CH.Add(list, line, max)
    if type(line) ~= "string" then return list end
    line = line:gsub("^%s+", ""):gsub("%s+$", "")
    if line == "" then return list end
    for i = #list, 1, -1 do if list[i] == line then table.remove(list, i) end end
    list[#list + 1] = line
    while #list > (max or CH.MAX) do table.remove(list, 1) end
    return list
end

local restoring = false
local function lines()
    ns.db.chatHistory = ns.db.chatHistory or {}
    ns.db.chatHistory.lines = ns.db.chatHistory.lines or {}
    return ns.db.chatHistory.lines
end

-- The chat boxes there are.
function CH.Boxes()
    local out = {}
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and eb.AddHistoryLine then out[#out + 1] = eb end
    end
    return out
end

local hooked = {}
function CH.Hook()
    for _, eb in ipairs(CH.Boxes()) do
        if not hooked[eb] then
            hooked[eb] = true
            hooksecurefunc(eb, "AddHistoryLine", function(_, text)
                if restoring or not CH.On() then return end
                local okS, plain = pcall(function() return ns.api.Safe(text) end)
                if okS and type(plain) == "string" then CH.Add(lines(), plain, CH.MAX) end
            end)
        end
    end
end

-- Puts the kept lines back into every chat box. -> how many lines
function CH.Restore()
    if not CH.On() then return 0 end
    local list = lines()
    restoring = true
    for _, eb in ipairs(CH.Boxes()) do
        for _, line in ipairs(list) do pcall(eb.AddHistoryLine, eb, line) end
    end
    restoring = false
    return #list
end

ns:OnLoad(function(saved) saved.chatHistory = saved.chatHistory or {} end)
ns:PerCharacter("chatHistory")
ns:On("PLAYER_LOGIN", function()
    -- (After the game has made its chat boxes.)
    C_Timer.After(1, function()
        pcall(CH.Restore)
        pcall(CH.Hook)
    end)
end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "general.chat", label = "Keep what you typed in chat over a reload",
        tip = "Alt + Up in a chat box brings back what you typed, even after a /reload or a new login (the last " .. CH.MAX .. " lines, this character's).",
        get = CH.On,
        set = function(on) ns.db.chatHistory = ns.db.chatHistory or {}; ns.db.chatHistory.off = (not on) or nil end }
end
