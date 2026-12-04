-- Flow's settings: a page in the game's Options > AddOns > Flow (the
-- Settings API; older clients: Interface Options). /flow settings opens it.
--
-- Flow's own options are filed BY SUBJECT: which part of the game the
-- setting belongs to. The topics and their sections are Z-Flow's list
-- (its Settings/Topics.lua), ported here as S.TOPICS:
--
--   General and Appearance   Windows and buttons (the buttons and their
--                  keys first: click "Set key", press the key -- modifiers
--                  and mouse buttons 3-5 work. If the key already does
--                  something, Flow says what and you choose: use it anyway
--                  (your own binding is untouched and comes back if you
--                  clear Flow's key) or pick another. Movement keys get an
--                  extra warning), then the topic's own rows, then Chat.
--   Travel and Questing      The arrow; The way there; Flights and
--                  crossings; The map and minimap; and, at the topic,
--                  turning in and accepting quests at the NPC.
--   Combat and Class         Next spell; Nameplates; Spells and trainers.
--   Buffs and Recovery       Your buffs, and eating and drinking back up.
--   Gear and Loot            Loot.
--   Bags, Vendors and Bank   Selling, your bags, the bank.
--   Professions and Crafting
--   Auctions and Prices
--   Party and Dungeons       Playing with other people.
--   Advanced and Diagnostics
--
-- and, kept apart because they're the game's settings, not Flow's:
--
--   Suggested WoW settings
--                  The game settings Flow recommends (Setup.lua rows: auto
--                  loot, nameplates, target of target, ...), each with what
--                  Flow suggests and why; "Use Flow's suggestions" sets all.
--
-- A new option is filed under the topic its subject belongs to, and under
-- one of that topic's sections where it has one. From another file:
-- S:AddCheck{ group = "travel.map", ... } -- a topic's key, or the topic
-- and a section joined by a dot. A tick that names no topic on the list is
-- never hidden: it stands at the end under "Not filed yet", and the
-- settings self-test fails while any stand there.
--
-- A search box at the top of the page finds a setting by its words: its
-- label first, then other words for it (S.SYNONYMS, or synonyms = {...} on
-- its AddCheck def) and its group's name, then its note and its help.
-- Matching rows turn gold and the rest dim, and Enter goes to the next
-- match: the page is built once at fixed positions, with hand-made rows
-- (the keys, the buttons) between the rows the helpers make, so a search
-- lights and jumps rather than moving anything.
--
-- Nothing here calls Blizzard's panel functions (ShowUIPanel/HideUIPanel on
-- their frames): doing that from add-on code taints the game menu.

local _, ns = ...
local S = {}
ns.settings = S

local frame

-- The topics, in the order they're shown (Z-Flow's list: its
-- Settings/Topics.lua). A row names its place in `group`: a topic's key
-- ("travel"), or the topic and one of its sections joined by a dot
-- ("travel.map"). There is no catch-all topic: a row naming no place on
-- this list stands under "Not filed yet" (S.ExtrasUnfiled), and the
-- settings self-test fails on it.
S.TOPICS = {
    { key = "general",    title = "General and Appearance",   note = "windows, buttons and chat", sections = {
        { key = "windows", title = "Windows and buttons" },
        { key = "chat",    title = "Chat" },
    } },
    { key = "travel",     title = "Travel and Questing",      note = "the arrow, the route and the map", sections = {
        { key = "arrow",   title = "The arrow" },
        { key = "route",   title = "The way there" },
        { key = "flights", title = "Flights and crossings" },
        { key = "map",     title = "The map and minimap" },
    } },
    { key = "combat",     title = "Combat and Class",         note = "the next spell, nameplates, your class", sections = {
        { key = "rotation", title = "Next spell" },
        { key = "plates",   title = "Nameplates" },
        { key = "spells",   title = "Spells and trainers" },
    } },
    { key = "buffs",      title = "Buffs and Recovery",       note = "your buffs, and eating and drinking back up" },
    { key = "gear",       title = "Gear and Loot",            note = "your gear, and what drops", sections = {
        { key = "loot",    title = "Loot" },
    } },
    { key = "bags",       title = "Bags, Vendors and Bank",   note = "selling, your bags and the bank" },
    { key = "professions", title = "Professions and Crafting", note = "learning and making things" },
    { key = "auctions",   title = "Auctions and Prices",      note = "the auction house, and what things fetch" },
    { key = "party",      title = "Party and Dungeons",       note = "playing with other people" },
    { key = "advanced",   title = "Advanced and Diagnostics", note = "sound, speed, and sorting Flow out" },
}
-- The places on the page, in the order they're drawn: each topic, then
-- its sections. (General and Appearance is the one exception in the
-- drawing, not the filing: its Windows and buttons section is drawn at
-- the top, over the buttons' keys, and the topic's own rows follow it --
-- see build().)
S.PLACES = {}
local placeKnownSet = {}
for _, t in ipairs(S.TOPICS) do
    S.PLACES[#S.PLACES + 1] = { key = t.key, title = t.title, note = t.note }
    placeKnownSet[t.key] = true
    for _, s in ipairs(t.sections or {}) do
        local key = t.key .. "." .. s.key
        S.PLACES[#S.PLACES + 1] = { key = key, title = s.title, section = true }
        placeKnownSet[key] = true
    end
end
local function placeKnown(key)
    return placeKnownSet[key] == true
end

-- Other words a setting is found by, named on its AddCheck def
-- (synonyms = { "junk", ... }): the search reads them by the def's label.
local defSynonyms = {}

-- S:AddCheck{ group, label, note, tip, get, set, synonyms }: one more tick
-- box, at the end of its place (a topic's key from S.TOPICS, or a topic
-- and section joined by a dot; none, or one Flow doesn't know: the tick
-- stands under "Not filed yet", and the settings self-test fails).
-- Add it before the page first opens (at file load).
S.extraChecks = {}
function S:AddCheck(def)
    self.extraChecks[#self.extraChecks + 1] = def
    if type(def) == "table" and type(def.label) == "string" and type(def.synonyms) == "table" then
        defSynonyms[def.label] = def.synonyms
    end
end
-- Menu sections shown here (0.35.277). Pure: what kind of row an entry of
-- a menu becomes: "check" (it has a tick), "action" (it does something),
-- nil (a title, a line, nothing to click).
function S.MenuRowKind(it)
    if type(it) ~= "table" or it.title or it.sep or it.rule or not it.func then return nil end
    if it.checked ~= nil or it.radio then return "check" end
    return "action"
end
-- Pure: an entry's words without the menu's indent.
function S.MenuRowText(it) return (tostring(it.text or ""):gsub("^%s+", "")) end
-- Pure: the entry of a freshly built list with the same words.
function S.FindMenuItem(items, text)
    for _, it in ipairs(items or {}) do
        if S.MenuRowText(it) == text then return it end
    end
    return nil
end

-- (0.35.609) "A lot of the windows should have their own kind of menu ... the flow arrow should have a
-- section of just the options that correlate to the arrow ... the flow tracker, pretty much any window."
-- A tick added with `window = "arrow"` (or "tracker", "buttons", "improvements"; a list for several)
-- is also in that window's right-click menu, in a section of its own: S:WindowItems. Flow Settings keeps
-- it in its group as before.
function S.InWindow(def, window)
    local w = type(def) == "table" and def.window
    if w == window then return true end
    if type(w) == "table" then for _, x in ipairs(w) do if x == window then return true end end end
    return false
end
-- Pure (but for the ticks' own get and set): a window's settings as menu rows, under `title`.
--   defs: the ticks (S.extraChecks); extra: rows to put first (the window's own, like the arrow's look).
function S.WindowRows(defs, window, title, extra)
    local items = { { title = true, text = title } }
    for _, it in ipairs(extra or {}) do items[#items + 1] = it end
    for _, def in ipairs(defs or {}) do
        if S.InWindow(def, window) and def.get and def.set then
            items[#items + 1] = { text = def.label, tip = def.tip, stay = true, setting = window,
                checked = def.get() and true or false,
                refresh = function(it) it.checked = def.get() and true or false end,
                func = function() def.set(not def.get()) end }
        end
    end
    return items
end
function S:WindowItems(window, title, extra) return S.WindowRows(self.extraChecks, window, title, extra) end

-- The added ticks filed at one place, in the order they were added.
function S.ExtrasFor(key)
    local out = {}
    for _, x in ipairs(S.extraChecks) do
        if x.group == key then out[#out + 1] = x end
    end
    return out
end

-------------------------------------------------------------------------------
-- The search over the page's rows. Pure: no frames, no saved variables.
-- Ported from Z-Flow's settings search (its Settings/Topics.lua): a row is
-- found by its label, by other words for it and its group's words, and by
-- its note and help, in that order of weight.
-------------------------------------------------------------------------------

-- Letters U+00C0 to U+00FF as plain ones, by the second byte of their two
-- (\195 then \128 to \191). A space where there is no letter to give.
local SEARCH_LATIN = "aaaaaaaceeeeiiiidnooooo ouuuuyts" .. "aaaaaaaceeeeiiiidnooooo ouuuuyty"

-- Pure: text folded for matching: lower case, accents and marks off,
-- anything that isn't a letter or a number becomes one space.
function S.SearchFold(text)
    if type(text) ~= "string" then return "" end
    local s = text:gsub("\195([\128-\191])", function(b)
        local at = b:byte() - 127
        return SEARCH_LATIN:sub(at, at)
    end)
    s = s:gsub("\197[\146\147]", "oe")
    s = s:gsub("\197[\160\161]", "s")
    s = s:gsub("\197[\189\190]", "z")
    s = s:gsub("\197\184", "y")
    -- Marks written after their letter (U+0300 to U+036F) are dropped.
    s = s:gsub("\204[\128-\191]", "")
    s = s:gsub("\205[\128-\175]", "")
    s = s:lower():gsub("[^%w]+", " ")
    s = s:gsub("^ +", "")
    s = s:gsub(" +$", "")
    return s
end

-- Pure: the folded words of a typed search.
function S.SearchWords(text)
    local out = {}
    for word in S.SearchFold(text):gmatch("%S+") do out[#out + 1] = word end
    return out
end

-- A row's words with the game's colour and picture codes taken out, so
-- they never reach the match.
local function searchPlain(text)
    local s = tostring(text or "")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|T[^|]*|t", "")
    s = s:gsub("|r", "")
    return s
end

-- Other words a setting is found by, for the rows that name none of their
-- own: keyed by the row's exact label. A starter pass, in Z-Flow's style:
-- the word a player would type for the thing, which the label and the
-- help between them don't already say. Add a row here (or synonyms = {...}
-- on an AddCheck def) when a setting proves hard to find.
S.SYNONYMS = {
    -- Buffs and Recovery; Combat and Class
    ["Heal yourself: hold"] = { "self cast", "selfcast", "modifier" },
    ["Shift + easy key heals you"] = { "self heal", "emergency" },
    ["Alt + easy key: healthstone or potion"] = { "emergency", "panic" },
    ["Flow key does fishing and gathering steps"] = { "lure", "pole", "herbalism", "mining" },
    ["Your role"] = { "tank", "healer", "dps", "spec" },
    ["Cooldowns in a row"] = { "timers", "waits", "faces" },
    -- Party and Dungeons
    ["Ctrl + easy key: on a friend you target"] = { "ally" },
    ["Target button buffs your group"] = { "raid" },
    ["Accept group invites from friends"] = { "auto invite", "party invite" },
    -- Travel and Questing
    ["Arrow"] = { "pointer", "needle" },
    ["Arrow colour by distance"] = { "color" },
    ["Arrow follows paths you've walked"] = { "roads", "tracks" },
    ["Finish a zone before leaving it"] = { "checklist", "complete zone", "stay" },
    ["Steps"] = { "stops", "how many", "route" },
    ["Show the route on the world map"] = { "trail", "line", "path", "dashes" },
    ["Path opacity"] = { "alpha", "faint", "strength" },
    ["Path moves along the route"] = { "dots", "drift", "animation", "animate" },
    ["Clean trail on the world map"] = { "dashes", "discs", "dots", "zflow" },
    ["Clean trail on the world map (dashes and numbered discs)"] = { "dots", "zflow" },
    ["Walked tracks join within"] = { "paths", "roads" },
    ["Step areas on the minimap"] = { "circles", "quest areas" },
    ["Minimap frame"] = { "border", "round", "square", "compass" },
    ["Profession nodes near you"] = { "herbalism", "mining", "tracking" },
    ["Colour-blind route colours"] = { "colorblind", "color" },
    ["Show the paths you've walked on the world map"] = { "tracks", "roads", "history" },
    ["Draw the walked paths made clean (roads)"] = { "tracks", "streets" },
    ["Flight masters on the world map"] = { "taxi", "fly" },
    ["Ring your next step's flight master on the flight map"] = { "taxi", "fly" },
    ["Zone info when hovering the world map"] = { "level range", "fishing", "levels" },
    ["World map: one mark a zone when zoomed out"] = { "discs", "zones" },
    ["Clean map"] = { "questie", "declutter", "icons" },
    -- Travel and Questing: turning in and accepting
    ["Turn in finished quests for you"] = { "hand in", "auto turn in", "turnin" },
    ["Accept new quests for you"] = { "auto accept", "pick up" },
    -- Bags, Vendors and Bank; Gear and Loot
    ["Leave junk behind when looting"] = { "trash", "auto loot", "greys" },
    ["Flow Seller: auto-sell at vendors"] = { "junk", "sell all", "trash" },
    ["Flow Seller: auto-sell grey junk"] = { "junk", "trash", "greys" },
    ["Flow Seller: auto-cleanup after selling"] = { "tidy", "clean up", "broom" },
    -- Combat and Class; Professions and Crafting
    ["New spells: offer to place or bind them"] = { "trainer", "learn", "rank" },
    ["Upgrade spell ranks on your bars"] = { "trainer", "rank up", "higher rank" },
    ["Profession reminders"] = { "trainer" },
    -- General and Appearance; Advanced and Diagnostics
    ["Tooltips where WoW shows them"] = { "step card", "hover" },
    ["Intro on the arrow when you log in"] = { "splash", "login", "welcome" },
    ["Keep what you typed in chat over a reload"] = { "history", "remember" },
    ["Your whispers back in chat after a reload"] = { "history", "remember", "tells" },
    ["Restart WoW's sound when your speakers change"] = { "audio", "headphones", "volume" },
    -- The self button and the Flow key's extras
    ["After a fight: eat and drink in one sit, or bandage when that covers it"] = { "food", "drink", "rest" },
    ["Sit by a campfire for the camp buffs"] = { "cooking", "fire", "rest" },
    ["Hide before eating when an enemy is near"] = { "stealth", "safe" },
    ["Fishing on the self button, your weapon on the target button"] = { "pole", "lure" },
    ["The Flow key casts your teleport or hearthstone"] = { "hearth", "home" },
    ["The Flow key resurrects a dead friend you target"] = { "res", "revive" },
    ["The Flow key skins a looted corpse"] = { "skinning", "leather" },
    ["The Flow key opens clams, crates and boxes in your bags"] = { "lockboxes" },
    ["Offer Find Herbs / Find Minerals on your Flow key"] = { "tracking", "nodes", "gathering" },
    ["Hold hard and elite quests while solo"] = { "difficult", "later", "wait" },
    ["Gear sets keep up with your upgrades"] = { "equipment", "outfit", "best gear" },
    ["Make money at the auction house (experimental)"] = { "ah", "gold", "auctioneer" },
    ["Say when you're in a zone you haven't picked"] = { "warning", "wrong zone" },
}

-- The other words for one row's label: its own def's first (AddCheck rows
-- carry theirs with them), then the table's.
function S.SearchSynonymsFor(label)
    if type(label) ~= "string" then return nil end
    local own = defSynonyms[label]
    if own then return own end
    return S.SYNONYMS[label]
end

-- A place's words for the middle of the search: its topic's title and
-- note, and the place's own title when it is a section (so "arrow" finds
-- the rows filed under The arrow, and "map" the ones under The map and
-- minimap). "suggest" is the game's own settings, kept apart below
-- Flow's.
local function searchPlaceWords(key)
    if key == "suggest" then return "Suggested WoW settings the game's own settings" end
    if type(key) ~= "string" then return "" end
    local topicKey = key:match("^[^.]+") or key
    local words = ""
    for _, t in ipairs(S.TOPICS) do
        if t.key == topicKey then
            words = (t.title or "") .. " " .. (t.note or "")
            break
        end
    end
    for _, p in ipairs(S.PLACES) do
        if p.key == key and p.section then
            words = words .. " " .. (p.title or "")
            break
        end
    end
    return words
end

-- Pure: how well a row matches a search, or nil when it doesn't. Every
-- word must be found somewhere: a word in the label counts 4, one in the
-- row's other words or its group's words counts 2, one in its note or its
-- help counts 1. row: { label, note, tip, groupWords, synonyms }.
function S.SearchMatch(row, words)
    if type(row) ~= "table" or type(words) ~= "table" or #words == 0 then return nil end
    local extra = {}
    if type(row.synonyms) == "table" then
        for i = 1, #row.synonyms do
            if type(row.synonyms[i]) == "string" then extra[#extra + 1] = row.synonyms[i] end
        end
    end
    if type(row.groupWords) == "string" then extra[#extra + 1] = row.groupWords end
    local label = S.SearchFold(searchPlain(row.label))
    local mid = S.SearchFold(table.concat(extra, " "))
    local rest = S.SearchFold(searchPlain(row.note) .. " " .. searchPlain(row.tip))
    local score = 0
    for i = 1, #words do
        local word = words[i]
        if label:find(word, 1, true) then
            score = score + 4
        elseif mid:find(word, 1, true) then
            score = score + 2
        elseif rest:find(word, 1, true) then
            score = score + 1
        else
            return nil
        end
    end
    return score
end

-- The added ticks that name no place on the list (no group, or one Flow
-- doesn't know). They are drawn last, under "Not filed yet", so a tick is
-- never hidden -- and the settings self-test fails while any exist.
function S.ExtrasUnfiled()
    local out = {}
    for _, x in ipairs(S.extraChecks) do
        if not placeKnown(x.group) then out[#out + 1] = x end
    end
    return out
end

-- (Tests) is this a place a tick may name? A topic's key, or a topic and
-- one of its sections joined by a dot.
function S.PlaceKnown(key) return placeKnown(key) end

local MODIFIER_KEYS = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true,
    LALT = true, RALT = true, LMETA = true, RMETA = true,
}
local MOUSE = { MiddleButton = "BUTTON3", Button4 = "BUTTON4", Button5 = "BUTTON5" }

local function withModifiers(key)
    local s = ""
    if IsAltKeyDown() then s = s .. "ALT-" end
    if IsControlKeyDown() then s = s .. "CTRL-" end
    if IsShiftKeyDown() then s = s .. "SHIFT-" end
    return s .. key
end

local function label(key)
    if not key then return "not set" end
    return (GetBindingText and GetBindingText(key, "KEY_", true)) or key
end
-- (0.35.554: for the Flow Buttons window's own key capture, ButtonsView.lua.)
S.WithModifiers, S.KeyLabel, S.MOUSE, S.MODIFIER_KEYS = withModifiers, label, MOUSE, MODIFIER_KEYS

local function button(parent, text, width)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, 24)
    b:SetText(text)
    return b
end

-- Every tick box and value on the page shows the current state.
local function refresh()
    if not frame then return end
    frame.keyValue:SetText(label(ns.db.cast.key))
    frame.clear:SetEnabled(ns.db.cast.key ~= nil)
    frame.key2Value:SetText(label(ns.db.cast.key2))
    frame.clear2:SetEnabled(ns.db.cast.key2 ~= nil)
    local buffKey = ns.buffButton and ns.buffButton.Key and ns.buffButton.Key() or nil
    frame.key3Value:SetText(label(buffKey) .. ((buffKey and ns.buffButton and not ns.buffButton.On()) and "  |cff888888(self button off)|r" or ""))
    frame.clear3:SetEnabled(buffKey ~= nil)
    local buffKey2 = ns.buffButton and ns.buffButton.Key and ns.buffButton.Key(2) or nil
    frame.key4Value:SetText(label(buffKey2))
    frame.clear4:SetEnabled(buffKey2 ~= nil)
    -- (0.35.563) Buttons 3 and 4, and how many there are.
    local J = ns.buttons
    local count = J and J.Count() or 2
    for slot, row in pairs(frame.slotRows or {}) do
        local b, n = S.SlotButton(slot)
        local k = J and J.KeyOf(b, n) or nil
        local have = b <= count
        row.value:SetText(have and label(k) or "|cff777777(add a button first)|r")
        row.name:SetAlpha(have and 1 or 0.45)
        row.set:SetEnabled(have)
        row.clear:SetEnabled(have and k ~= nil)
    end
    if frame.buttonCount then
        frame.buttonCount:SetText(string.format("Buttons: %d of %d", count, J and J.MAX or 4))
        frame.addButton:SetEnabled(J ~= nil and count < J.MAX and not InCombatLockdown())
        frame.removeButton:SetEnabled(J ~= nil and count > 1 and not InCombatLockdown())
    end
    for _, c in ipairs(frame.checks or {}) do
        local ok, on = pcall(c.get)
        c:SetChecked(ok and on and true or false)
        if c.now then local ok2, t = pcall(c.nowText); c.now:SetText(ok2 and t or "") end
        if c.mark then local ok3, m = pcall(c.markText); c.mark:SetText(ok3 and m or "") end
    end
    if frame.suggestRefresh then pcall(frame.suggestRefresh) end
    -- Button rows: the choice in use is lit.
    for _, row in ipairs(frame.choices or {}) do
        local ok, v = pcall(row.get)
        for _, b in ipairs(row.buttons) do
            if ok and v == b.value then b:LockHighlight() else b:UnlockHighlight() end
        end
    end
    -- Sliders: the handle and the value in words (filling: not a change of yours).
    for _, s in ipairs(frame.sliders or {}) do
        local ok, v = pcall(s.get)
        if ok and type(v) == "number" then
            s.filling = true
            s:SetValue(v)
            s.filling = false
            s.value:SetText(s.fmt(v))
        end
    end
end

local function stopCapture(msg)
    frame.capturing = false
    frame.capture:Hide()
    frame.status:SetText(msg or "")
end

-- A key was pressed while capturing: check it, then set it or ask.
-- Pure: how the notice box looks. kind: "conflict", "done", "info"; nil: no
-- box. -> r, g, b, its height beyond the text, flash?
function S.NoticeLook(kind)
    if kind == "conflict" then return 1, 0.55, 0.1, 54, true end   -- (room for the buttons under the text)
    if kind == "done" then return 0.3, 0.9, 0.3, 16, true end
    if kind == "info" then return 0.6, 0.6, 0.6, 16, false end
    return nil
end
-- Shows, recolours or hides the box around the key messages.
function S.Notice(f, kind)
    if not (f and f.noticeBg) then return end
    local r, g, b, extra, flash = S.NoticeLook(kind)
    local shown = r ~= nil
    f.noticeBg:SetShown(shown)
    f.noticeFlash:SetShown(shown)
    for _, e in ipairs(f.noticeEdges) do e:SetShown(shown) end
    f.noticeKindShown = kind
    if not shown then return end
    f.noticeBg:SetColorTexture(r * 0.18, g * 0.18, b * 0.18, 0.92)
    f.noticeFlash:SetColorTexture(r, g, b, 1)
    for _, e in ipairs(f.noticeEdges) do e:SetColorTexture(r, g, b, 0.9) end
    f.noticeBg:SetHeight((f.status:GetStringHeight() or 12) + extra)
    f.noticeAnim:Stop()
    f.noticeFlash:SetAlpha(0)
    if flash then f.noticeAnim:Play() end
end

-- Which of Flow's own keys already has this key: 1, 2 (the easy key's) or 3
-- or 4 (the self button's two); nil: none. Pure: keys = { key1, key2, buffKey, buffKey2 }.
function S.FlowSlotOf(key, keys)
    for slot = 1, math.max(4, #keys) do
        if key and keys[slot] == key then return slot end
    end
    return nil
end
-- (0.35.563: two keys for each of Flow's buttons, buttons 1 to 4: slot = (button - 1) * 2 + 1 or 2.)
S.SLOT_NAME = { "button 1's key", "button 1's second key", "button 2's key", "button 2's second key",
                "button 3's key", "button 3's second key", "button 4's key", "button 4's second key" }
S.SLOTS = 8
function S.SlotButton(slot) return math.floor((slot - 1) / 2) + 1, ((slot - 1) % 2) + 1 end
-- Every Flow key, by slot.
function S.FlowKeys()
    local out = {}
    for slot = 1, S.SLOTS do
        local b, n = S.SlotButton(slot)
        out[slot] = ns.buttons and ns.buttons.KeyOf(b, n) or nil
    end
    return out
end
local function setSlotKey(key, slot)
    local b, n = S.SlotButton(slot)
    if ns.buttons then ns.buttons.SetKey(b, n, key) end
end
local function doneText(key, slot)
    local b = S.SlotButton(slot)
    return "|cff66ff66" .. label(key) .. " now presses button " .. b .. ".|r"
end
-- The words for a key something else of the game's already uses. Pure.
function S.ConflictText(keyLabel, what, movement)
    return string.format("%s%s already does: |cffffd200%s|r. While Flow has the key it does only Flow's thing, never both.\n\"Use it anyway\" keeps your own binding for later; \"Use it and unbind\" takes it off that key for good.",
        movement and "|cffff9933A movement key: not recommended.|r " or "", keyLabel, what)
end
-- Takes the game's own binding off a key, for good (saved with your
-- bindings). -> what it did, in words, or nil (nothing was on it).
function S.Unbind(key)
    if InCombatLockdown() or not (key and SetBinding) then return nil end
    local what, action = ns.cast:Conflict(key)
    if not action then return nil end
    SetBinding(key)
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
    return what
end
local function choose(key)
    stopCapture()
    -- One of Flow's own keys already: it moves (one key can't press two buttons).
    local mine = S.FlowSlotOf(key, S.FlowKeys())
    local moved = ""
    if mine and mine ~= frame.slot then
        setSlotKey(nil, mine)
        moved = "  |cffffd200(It was " .. S.SLOT_NAME[mine] .. ": moved.)|r"
    end
    local what, action = ns.cast:Conflict(key)
    if what and action and (action:find("FlowBuffButton", 1, true) or action:find("FlowButton", 1, true)) then what = nil end
    if not what then
        setSlotKey(key, frame.slot)
        frame.noticeKind = "done"
        frame.status:SetText(doneText(key, frame.slot) .. moved)
        refresh()
        return
    end
    frame.pendingKey = key
    frame.pendingAction = action
    frame.noticeKind = "conflict"
    frame.status:SetText(S.ConflictText(label(key), what, ns.cast:IsMovement(action)))
    frame.confirm:Show()
    frame.unbind:Show()
    frame.another:Show()
end


local WIDTH = 580
-- The key rows (0.35.268): the label, then the key in its own column, then
-- the buttons, far enough right that a long label ("Self button's second
-- key:") and a long key ("CTRL-SHIFT-BUTTON4") never run under them; and a
-- little more room between the rows.
S.KEY_VALUE_X, S.KEY_BUTTON_X, S.KEY_ROW = 200, 360, 32

-- Suggested WoW settings, as a table (0.35.480): where each column starts.
S.SUGGEST_COLS = { label = 42, want = 400, now = 486, mark = 528 }
S.MATCH = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t"
-- Pure: a row's cells: what Flow suggests, how it's set now, do they match?
function S.SuggestCells(suggested, on)
    local want, now = suggested and true or false, on and true or false
    return want and "on" or "off", now and "on" or "off", want == now
end
-- Pure: the last column. A row that differs isn't wrong: it may be your choice.
function S.SuggestMark(same)
    return same and S.MATCH or "|cffffb000differs|r"
end
-- Pure: what "Use Flow's suggestions" would change: { { label, to = "on" | "off" } }.
S.WILL_MAX = 3
function S.SuggestWill(list)
    local n = #(list or {})
    if n == 0 then return "|cff66ff66Everything matches:|r nothing would change." end
    local names = {}
    for i = 1, math.min(n, S.WILL_MAX) do names[#names + 1] = string.format("%s (to %s)", tostring(list[i].label), tostring(list[i].to)) end
    if n > S.WILL_MAX then names[#names + 1] = string.format("and %d more", n - S.WILL_MAX) end
    return string.format("Would change %d setting%s: %s.", n, n == 1 and "" or "s", table.concat(names, "; "))
end

-- The search's rows: every row the helpers below make, in page order,
-- with the words it is found by (see S.SearchMatch), the label the search
-- lights, and where on the page it stands. build() says which place it
-- is in as it goes (buildingPlace); a row made under no place still
-- counts, with no place words.
local searchRows = {}
local buildingPlace
local function noteSearchRow(text, note, tip, mark, y)
    if not mark then return end
    searchRows[#searchRows + 1] = { label = text, note = note, tip = tip,
        groupWords = searchPlaceWords(buildingPlace), synonyms = S.SearchSynonymsFor(text),
        mark = mark, y = y }
end

-- A topic's heading; note: a few grey words beside it (what the topic covers).
local function heading(f, y, text, note)
    local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", 16, y)
    h:SetText(text)
    if note then
        local n = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        n:SetPoint("BOTTOMLEFT", h, "BOTTOMRIGHT", 8, 1)
        n:SetText(note)
    end
    f.headings = f.headings or {}
    f.headings[#f.headings + 1] = text
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -4)
    line:SetSize(WIDTH - 40, 1)
    line:SetColorTexture(1, 0.82, 0.25, 0.5)
    return y - 34
end

-- A section's heading inside its topic: smaller than a topic's, and not
-- one of the page's headings (S:Headings is the topics, top to bottom).
local function subheading(f, y, text)
    local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h:SetPoint("TOPLEFT", 16, y)
    h:SetText(text)
    return y - 26
end

-- A tick box: label, grey note, tooltip; get() -> on, set(on).
local function check(f, y, text, note, tip, get, set)
    local c = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    c:SetPoint("TOPLEFT", 14, y)
    c.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    c.label:SetPoint("LEFT", c, "RIGHT", 4, 0)
    c.label:SetText(text .. (note and ("  |cff888888" .. note .. "|r") or ""))
    c.get = get
    c:SetScript("OnClick", function(self)
        if InCombatLockdown() then
            refresh()
            frame.status:SetText("Settings can't change in combat.")
            return
        end
        local ok, err = pcall(set, self:GetChecked() and true or false)
        if not ok then ns:Log("settings", text .. ": " .. tostring(err)) end
        refresh()
    end)
    if tip then
        c:SetScript("OnEnter", function(self)
            ns.Tip(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    frame.checks[#frame.checks + 1] = c
    noteSearchRow(text, note, tip, c.label, y)
    return c, y - 28
end

-- A row of buttons, one per choice; the one in use is lit.
-- options = { { label, value, width }, ... }; get() -> value, set(value).
-- `tipTitle`: the tooltip's title when the row has no name of its own.
local function choices(f, y, text, tip, options, get, set, tipTitle)
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    l:SetPoint("TOPLEFT", 18, y - 5)
    l:SetText(text)
    local row = { get = get, buttons = {}, label = l }
    local prev
    for _, o in ipairs(options) do
        local b = button(f, o[1], o[3] or 40)
        b:SetHeight(22)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", 250, y) end
        b.value = o[2]
        b:SetScript("OnClick", function(self)
            local ok, err = pcall(set, self.value)
            if not ok then ns:Log("settings", text .. ": " .. tostring(err)) end
            refresh()
        end)
        if tip then
            b:SetScript("OnEnter", function(self)
                ns.Tip(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(tipTitle or text)
                GameTooltip:AddLine(tip, 1, 1, 1, true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        row.buttons[#row.buttons + 1] = b
        prev = b
    end
    frame.choices[#frame.choices + 1] = row
    noteSearchRow(text, nil, tip, l, y)
    return row, y - 30
end

-- A slider: its name, a handle to drag, the value in words on the right.
-- get() -> number, set(number), fmt(number) -> text. Built from plain parts
-- (no game template: which slider templates a client has varies).
local function slider(f, y, text, tip, min, max, step, get, set, fmt)
    local l = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    l:SetPoint("TOPLEFT", 18, y - 5)
    l:SetText(text)
    local s = CreateFrame("Slider", nil, f)
    s:SetOrientation("HORIZONTAL")
    s:SetSize(200, 18)
    s:SetPoint("TOPLEFT", 250, y - 3)
    s:EnableMouse(true)
    s.track = s:CreateTexture(nil, "BACKGROUND")
    s.track:SetPoint("LEFT", 0, 0); s.track:SetPoint("RIGHT", 0, 0)
    s.track:SetHeight(4)
    s.track:SetColorTexture(1, 1, 1, 0.2)
    s:SetThumbTexture("Interface\\Buttons\\WHITE8X8")
    local thumb = s:GetThumbTexture()
    if thumb then thumb:SetSize(8, 18); thumb:SetVertexColor(1, 0.82, 0.25, 1) end
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s.value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    s.value:SetPoint("LEFT", s, "RIGHT", 10, 0)
    s.label, s.get, s.fmt, s.name = l, get, fmt or tostring, text
    s:SetScript("OnValueChanged", function(self, v)
        v = math.max(min, math.min(max, math.floor(v / step + 0.5) * step))
        self.value:SetText(self.fmt(v))
        if self.filling then return end
        local ok, err = pcall(set, v)
        if not ok then ns:Log("settings", text .. ": " .. tostring(err)) end
    end)
    if tip then
        s:SetScript("OnEnter", function(self)
            ns.Tip(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(text)
            GameTooltip:AddLine(tip, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    frame.sliders[#frame.sliders + 1] = s
    noteSearchRow(text, nil, tip, l, y)
    return s, y - 30
end

local function build(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    local f = CreateFrame("Frame", "FlowSettings", scroll)
    f:SetSize(WIDTH, 900)
    scroll:SetScrollChild(f)
    f.scroll = scroll
    frame = f
    f.checks = {}
    f.choices = {}
    f.sliders = {}
    searchRows = {}
    buildingPlace = nil

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    f.title:SetPoint("TOPLEFT", 16, -12)
    f.title:SetText("Flow Settings  |cff888888v" .. (ns.Version and ns.Version() or "?") .. "|r")

    -- The places' rows are drawn by the loop further down, from the `rows`
    -- builders and the ticks other files added (S:AddCheck). Two helpers
    -- first, shared with the top of the page: a place's added ticks, and
    -- what moved here from the arrow's menu under a place. (y is the
    -- page's cursor, shared by every builder below.)
    local y
    local function drawExtras(key)
        for _, x in ipairs(S.ExtrasFor(key)) do
            _, y = check(f, y, x.label, x.note, x.tip, x.get, x.set)
        end
    end
    local function drawSections(key)
        -- What moved here from the arrow's menu: a small heading, then its entries.
        for _, sec in ipairs((ns.menu and ns.menu.SettingsSections and ns.menu.SettingsSections()) or {}) do
            if sec.group == key then
                local okB, list = pcall(sec.build)
                local drawn = false
                for _, it in ipairs(okB and list or {}) do
                    local kind = S.MenuRowKind(it)
                    if kind and not drawn then
                        drawn = true
                        local sub = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                        sub:SetPoint("TOPLEFT", 16, y - 6)
                        sub:SetText(sec.title)
                        y = y - 24
                    end
                    local text = S.MenuRowText(it)
                    local function current()
                        local okN, now = pcall(sec.build)
                        local cur = okN and S.FindMenuItem(now, text) or nil
                        if cur and cur.refresh then pcall(cur.refresh, cur) end
                        return cur
                    end
                    if kind == "check" then
                        _, y = check(f, y, text, nil, it.tip,
                            function() local cur = current(); return (cur and cur.checked) and true or false end,
                            function() local cur = current(); if cur and cur.func then cur.func() end end)
                    elseif kind == "action" then
                        local b = button(f, text, 420)
                        b:SetPoint("TOPLEFT", 18, y)
                        b:SetScript("OnClick", function()
                            local cur = current()
                            if cur and cur.func then pcall(cur.func) end
                        end)
                        f.menuButtons = f.menuButtons or {}
                        f.menuButtons[#f.menuButtons + 1] = b
                        y = y - 28
                    end
                end
            end
        end
    end
    -- One place whole: its built-in rows, then its added ticks, then what
    -- moved here from the menu. A place's rows may hand back a function:
    -- the rows that come after the added ticks.
    local rows = {}
    local function drawPlace(key)
        buildingPlace = key
        local after = rows[key] and rows[key]()
        drawExtras(key)
        drawSections(key)
        if type(after) == "function" then after() end
    end

    -- General and Appearance, Windows and buttons: the buttons and their
    -- keys stand at the top of the page (they are the page's main job, as
    -- they did when this was the first group), under the first topic's
    -- heading. The topic's own rows and its Chat section follow in the
    -- loop below.
    f.groupTop = {}
    y = heading(f, -52, S.TOPICS[1].title, S.TOPICS[1].note)
    f.groupTop["general"] = -52
    f.groupTop["general.windows"] = y
    y = subheading(f, y, "Windows and buttons")
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("TOPLEFT", 16, y - 4)
    name:SetText("Button 1 key:")
    f.keyValue = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.keyValue:SetPoint("LEFT", f, "TOPLEFT", S.KEY_VALUE_X, 0)
    f.keyValue:SetPoint("TOP", name, "TOP", 0, 0)
    f.keyValue:SetWidth(S.KEY_BUTTON_X - S.KEY_VALUE_X - 8)
    f.keyValue:SetJustifyH("LEFT")
    f.keyValue:SetWordWrap(false)
    local set = button(f, "Set key", 90)
    set:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y)
    f.clear = button(f, "Clear", 80)
    f.clear:SetPoint("LEFT", set, "RIGHT", 8, 0)
    -- A second key for the same button (e.g. one under each hand).
    local name2 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name2:SetPoint("TOPLEFT", 16, y - S.KEY_ROW - 4)
    name2:SetText("Button 1 second key:")
    f.key2Value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.key2Value:SetPoint("LEFT", f, "TOPLEFT", S.KEY_VALUE_X, 0)
    f.key2Value:SetPoint("TOP", name2, "TOP", 0, 0)
    f.key2Value:SetWidth(S.KEY_BUTTON_X - S.KEY_VALUE_X - 8)
    f.key2Value:SetJustifyH("LEFT")
    f.key2Value:SetWordWrap(false)
    local set2 = button(f, "Set key", 90)
    set2:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y - S.KEY_ROW)
    f.clear2 = button(f, "Clear", 80)
    f.clear2:SetPoint("LEFT", set2, "RIGHT", 8, 0)
    -- The self button's own key (BuffButton.lua, CareKeys.lua): your second
    -- key, for buffs out of a fight and heals and potions in one.
    local name3 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name3:SetPoint("TOPLEFT", 16, y - 2 * S.KEY_ROW - 4)
    name3:SetText("Button 2 key:")
    f.key3Value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.key3Value:SetPoint("LEFT", f, "TOPLEFT", S.KEY_VALUE_X, 0)
    f.key3Value:SetPoint("TOP", name3, "TOP", 0, 0)
    f.key3Value:SetWidth(S.KEY_BUTTON_X - S.KEY_VALUE_X - 8)
    f.key3Value:SetJustifyH("LEFT")
    f.key3Value:SetWordWrap(false)
    local set3 = button(f, "Set key", 90)
    set3:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y - 2 * S.KEY_ROW)
    f.clear3 = button(f, "Clear", 80)
    f.clear3:SetPoint("LEFT", set3, "RIGHT", 8, 0)
    f.set3 = set3
    -- And a second key for it, as Flow's own key has (0.35.231).
    local name4 = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name4:SetPoint("TOPLEFT", 16, y - 3 * S.KEY_ROW - 4)
    name4:SetText("Button 2 second key:")
    f.key4Value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.key4Value:SetPoint("LEFT", f, "TOPLEFT", S.KEY_VALUE_X, 0)
    f.key4Value:SetPoint("TOP", name4, "TOP", 0, 0)
    f.key4Value:SetWidth(S.KEY_BUTTON_X - S.KEY_VALUE_X - 8)
    f.key4Value:SetJustifyH("LEFT")
    f.key4Value:SetWordWrap(false)
    local set4 = button(f, "Set key", 90)
    set4:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y - 3 * S.KEY_ROW)
    f.clear4 = button(f, "Clear", 80)
    f.clear4:SetPoint("LEFT", set4, "RIGHT", 8, 0)
    f.set4 = set4
    f.keyNames = { name, name2, name3, name4 }
    -- (0.35.563) Buttons 3 and 4: the same two rows each ("I would have just figured that'd be button
    -- 1, 2, 3 or whatever, and you could just maybe say add a button"). A button you haven't
    -- added shows its rows greyed.
    f.slotRows = {}
    for slot = 5, S.SLOTS do
        local b, n = S.SlotButton(slot)
        local row = {}
        row.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.name:SetPoint("TOPLEFT", 16, y - (slot - 1) * S.KEY_ROW - 4)
        row.name:SetText(string.format("Button %d %s:", b, n == 2 and "second key" or "key"))
        row.value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.value:SetPoint("LEFT", f, "TOPLEFT", S.KEY_VALUE_X, 0)
        row.value:SetPoint("TOP", row.name, "TOP", 0, 0)
        row.value:SetWidth(S.KEY_BUTTON_X - S.KEY_VALUE_X - 8)
        row.value:SetJustifyH("LEFT")
        row.value:SetWordWrap(false)
        row.set = button(f, "Set key", 90)
        row.set:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y - (slot - 1) * S.KEY_ROW)
        row.clear = button(f, "Clear", 80)
        row.clear:SetPoint("LEFT", row.set, "RIGHT", 8, 0)
        f.slotRows[slot] = row
        f.keyNames[slot] = row.name
    end
    -- (0.35.601: in the Set key / Clear columns: "Remove the last button" ran off the page.)
    f.addButton = button(f, "Add one", 90)
    f.addButton:SetPoint("TOPLEFT", S.KEY_BUTTON_X, y - S.SLOTS * S.KEY_ROW)
    f.removeButton = button(f, "Remove", 80)
    f.removeButton:SetPoint("LEFT", f.addButton, "RIGHT", 8, 0)
    for _, b in ipairs({ f.addButton, f.removeButton }) do
        b:SetScript("OnEnter", function(self)
            ns.Tip(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self == f.addButton and "Add a button" or "Remove the last button", 1, 0.82, 0)
            GameTooltip:AddLine(self == f.addButton and "One more Flow button, with keys of its own (up to 4)." or "The last Flow button goes, and its keys do what they did before.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.buttonCount = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.buttonCount:SetPoint("TOPLEFT", 16, y - S.SLOTS * S.KEY_ROW - 4)
    y = y - S.SLOTS * S.KEY_ROW
    local help = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOPLEFT", 16, y - 32)
    help:SetWidth(WIDTH - 40)
    help:SetJustifyH("LEFT")
    help:SetText("Press either key (or click the suggestion icon) to cast what Flow suggests. "
        .. "In combat WoW doesn't let add-ons change what a key casts, so it keeps the spell it "
        .. "had when the fight started; a small \"key:\" icon shows it.")
    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.status:SetPoint("TOPLEFT", 16, y - 66)
    f.status:SetWidth(WIDTH - 40)
    f.status:SetJustifyH("LEFT")
    -- Key news gets a box of its own, and flashes when it appears ("it looks
    -- like other menu text and is not obvious it just popped up", 0.35.208):
    -- orange for a key something else uses (the buttons are inside it),
    -- green for a key that was set, grey for the rest.
    f.noticeBg = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    f.noticeBg:SetPoint("TOPLEFT", f.status, "TOPLEFT", -8, 8)
    f.noticeBg:SetWidth(WIDTH - 24)
    f.noticeEdges = {}
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local e = f:CreateTexture(nil, "BORDER")
        if i <= 2 then
            e:SetPoint(side .. "LEFT", f.noticeBg, side .. "LEFT")
            e:SetPoint(side .. "RIGHT", f.noticeBg, side .. "RIGHT")
            e:SetHeight(1)
        else
            e:SetPoint("TOP" .. side, f.noticeBg, "TOP" .. side)
            e:SetPoint("BOTTOM" .. side, f.noticeBg, "BOTTOM" .. side)
            e:SetWidth(i == 3 and 3 or 1)   -- (a thicker bar down the left)
        end
        f.noticeEdges[i] = e
    end
    f.noticeFlash = f:CreateTexture(nil, "ARTWORK")
    f.noticeFlash:SetAllPoints(f.noticeBg)
    f.noticeFlash:SetAlpha(0)
    f.noticeAnim = f.noticeFlash:CreateAnimationGroup()
    for n = 1, 3 do
        local up = f.noticeAnim:CreateAnimation("Alpha")
        up:SetFromAlpha(0); up:SetToAlpha(0.55); up:SetDuration(0.12); up:SetOrder(n * 2 - 1)
        local down = f.noticeAnim:CreateAnimation("Alpha")
        down:SetFromAlpha(0.55); down:SetToAlpha(0); down:SetDuration(0.28); down:SetOrder(n * 2)
    end
    S.Notice(f, nil)
    -- (Every message on this line shows the box; an empty one hides it.)
    local rawSet = f.status.SetText
    f.status.SetText = function(self, text)
        rawSet(self, text)
        local kind = (text and text ~= "") and (f.noticeKind or "info") or nil
        f.noticeKind = nil
        S.Notice(f, kind)
    end
    f.confirm = button(f, "Use it anyway", 120)
    f.confirm:SetPoint("TOPLEFT", 16, y - 96)
    f.unbind = button(f, "Use it and unbind", 150)
    f.unbind:SetPoint("LEFT", f.confirm, "RIGHT", 8, 0)
    f.another = button(f, "Pick another", 110)
    f.another:SetPoint("LEFT", f.unbind, "RIGHT", 8, 0)
    f.confirm:Hide(); f.unbind:Hide(); f.another:Hide()
    y = y - 126

    -- (0.35.554) The Flow Buttons window: how many buttons, which does what, and their keys.
    local buttonsView = button(f, "Flow Buttons...", 170)
    buttonsView:SetPoint("TOPLEFT", 16, y)
    buttonsView:SetScript("OnClick", function() if ns.buttonsView then ns.buttonsView:Open() end end)
    f.buttonsView = buttonsView
    local buttonsHelp = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    buttonsHelp:SetPoint("LEFT", buttonsView, "RIGHT", 10, 0)
    buttonsHelp:SetWidth(WIDTH - 220)
    buttonsHelp:SetJustifyH("LEFT")
    buttonsHelp:SetText("How many buttons you have, which does which job (fight, heal, buffs, eat and drink...), and their keys.")
    y = y - 32
    -- Every other key: hover-to-bind mode (Modules/BindMode.lua), here so
    -- it's easy to find (also in the arrow's menu and /flow bind).
    local hover = button(f, "Hover to bind keys...", 170)
    hover:SetPoint("TOPLEFT", 16, y)
    hover:SetScript("OnClick", function() if ns.bind then ns.bind:Start() end end)
    local hoverHelp = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hoverHelp:SetPoint("LEFT", hover, "RIGHT", 10, 0)
    hoverHelp:SetWidth(WIDTH - 220)
    hoverHelp:SetJustifyH("LEFT")
    hoverHelp:SetText("Hover any action button and press a key. Nothing changes until you click Save.")
    y = y - 32
    -- The keys bound straight to a spell (from the Flow Spells list), which
    -- the game's own Key Bindings window never lists: beside the other key
    -- things (0.35.280: "all of the key binding stuff together").
    local shown = button(f, "Show keys bound to spells", 170)
    shown:SetPoint("TOPLEFT", 16, y)
    shown:SetScript("OnClick", function() if ns.commands.keys then pcall(ns.commands.keys) end end)
    f.showKeys = shown
    local shownHelp = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    shownHelp:SetPoint("LEFT", shown, "RIGHT", 10, 0)
    shownHelp:SetWidth(WIDTH - 220)
    shownHelp:SetJustifyH("LEFT")
    shownHelp:SetText("Lists them in chat: keys that cast a spell at once, set from the Flow Spells list.")
    y = y - 32
    buildingPlace = "general.windows"
    -- The windows' own ticks (the registry "window"): show each, or not.
    local wins = {}
    for _, w in ns:Each("window") do wins[#wins + 1] = w end
    table.sort(wins, function(a, b) return (a.order or 50) < (b.order or 50) end)
    for _, w in ipairs(wins) do
        _, y = check(f, y, "Show the " .. w.name, "(hidden ones: Show in any Flow menu)",
            "Off hides it. While it's hidden, every Flow right-click menu offers \"Show " .. w.name .. "\" at the bottom.",
            function() local ok, h = pcall(w.hidden); return not (ok and h) end,
            function(on) pcall(on and w.show or w.hide) end)
    end
    -- The ticks other files filed under Windows and buttons, and anything
    -- that moved here from the menu under it.
    drawExtras("general.windows")
    drawSections("general.windows")
    -- Flow's own options, filed by subject (S.TOPICS): each place's
    -- built-in rows (below), then the ticks other files added to it with
    -- S:AddCheck. (General and Appearance's Windows and buttons section
    -- -- the buttons and their keys, and the windows' own ticks -- is
    -- above, at the top of the page.)

    -- Buffs and Recovery: your buffs, and eating and drinking back up.
    rows.buffs = function()
        -- Heals land on you when nobody friendly is targeted (the game's
        -- Auto Self Cast, in the setup suggestions); this key forces it on
        -- you anyway.
        f.selfCastRow, y = choices(f, y, "Heal yourself: hold",
            "Hold this while casting a heal to put it on yourself even with someone else targeted. With nobody friendly targeted, heals land on you with no key at all (Auto Self Cast, in Flow's suggestions below).",
            { { "Alt", "ALT", 46 }, { "Ctrl", "CTRL", 46 }, { "Shift", "SHIFT", 50 }, { "None", "NONE", 50 } },
            function() return GetModifiedClick and GetModifiedClick("SELFCAST") or "ALT" end,
            function(v)
                if InCombatLockdown() then ns:Print("can't change that in combat") return end
                if SetModifiedClick then SetModifiedClick("SELFCAST", v) end
                if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
            end)
        _, y = check(f, y, "Shift + easy key heals you", "(works in fights too)",
            "The target button's key can't change what it casts during a fight (WoW's rule), so a heal Flow shows mid-fight can't be cast with it. Shift + your key always casts your fastest heal on you, fights included.",
            function() return ns.db.cast.shiftHeal ~= false end,
            function(on) ns.db.cast.shiftHeal = on end)
        _, y = check(f, y, "Alt + easy key: healthstone or potion", "(works in fights too)",
            "Alt + your easy key uses your healthstone, or your best healing potion when you carry no healthstone, even when it's on none of your bars. It's set before the fight and can't switch during one.",
            function() return ns.db.cast.altItem ~= false end,
            function(on) ns.db.cast.altItem = on; if ns.cast and ns.cast._setEmergency then ns.cast._setEmergency() end end)
        -- Paladins: the blessing Flow keeps on you.
        local pal = select(2, UnitClass("player")) == "PALADIN" and ns:Get("rotation", "PALADIN")
        if pal and pal.SetSeal then
            local btip = "The blessing Flow keeps on you. Auto (the usual): by your role (\"Your role\" above). Healing: Wisdom; tanking: Kings once you have it; otherwise Might. In Auto you can also just cast the blessing you want on yourself: Flow keeps that one for the role you're playing (Salvation, Light and Sanctuary too); Auto here forgets it. Pick one here and it stays, whatever you cast. Blessings on your group are separate. Also /flow blessing. This character only."
            f.blessRow, y = choices(f, y, "Paladin blessing", btip,
                { { "Auto", "auto", 46 }, { "Might", "Blessing of Might", 54 },
                  { "Wisdom", "Blessing of Wisdom", 62 }, { "Kings", "Blessing of Kings", 50 } },
                function() return ns.db.paladinBlessing or "auto" end,
                function(v) pal.SetBlessing(v ~= "auto" and v or nil) end)
        end
    end

    -- Combat and Class, at the topic: your role.
    rows.combat = function()
        -- Your role: what Flow plays you as (dps / heal / tank: one of your
        -- class's specs each). "Why don't we have a section or an option to
        -- set your spec?"
        local cd = ns:ClassData()
        if cd and cd.specs then
            local opts, specNames = { { "Auto", "auto", 46 } }, {}
            for _, role in ipairs({ "dps", "heal", "tank" }) do
                local sp = cd.specs[role]
                if sp then
                    local label = ns.ROLE_LABEL and ns.ROLE_LABEL[role] or role
                    opts[#opts + 1] = { label, role, math.max(46, #label * 7 + 16) }
                    specNames[#specNames + 1] = label .. ": " .. sp.name
                end
            end
            local tip = "The role Flow plays you as (" .. table.concat(specNames, ", ") .. "): the gear it suggests, the food, a paladin's seal, blessing and Righteous Fury, a druid's Bear Form. Auto (the usual): by your talents, the tree you've put the most points in; before talents (or with two trees tied), your class's usual levelling role. Also /flow spec. This character only."
            f.specRow, y = choices(f, y, "Your role", tip, opts,
                function() return (ns.db.spec and ns.db.spec.role) or "auto" end,
                function(v) ns.db.spec.role = v ~= "auto" and v or nil end)
        end
    end

    -- Combat and Class, Spells and trainers.
    rows["combat.spells"] = function()
        _, y = check(f, y, "New spells: offer to place or bind them", "(/flow newspell)",
            "When you learn a spell, a small card shows it for 10 s: put it on your bar, drag it where you want it, bind a key to it (you confirm first), or say you don't want it on your bars (Flow then stops asking).",
            function() return ns.db.spellbar.offer ~= false end,
            function(on) ns.db.spellbar.offer = on end)
        _, y = check(f, y, "Upgrade spell ranks on your bars", "(when you learn a rank)",
            "When you learn a higher rank of a spell, every action bar slot with an older rank of it gets the new one (after the fight, if you're in one). A lower rank you put back on purpose stays until you learn the next rank.",
            function() return ns.db.spellbar.upgradeRanks ~= false end,
            function(on) ns.db.spellbar.upgradeRanks = on end)
        -- Paladins: the seal Flow suggests. Two rows of buttons, one choice.
        local pal = select(2, UnitClass("player")) == "PALADIN" and ns:Get("rotation", "PALADIN")
        if pal and pal.SetSeal then
            local tip = "Auto (the usual): by your role (\"Your role\" above). Tanking: Fury; DPS: Command once you have it; healing in a group: Wisdom; otherwise Righteousness. Pick a seal and Flow suggests that one instead (until you know it, its usual one). Or just cast the seal you want: in Auto, Flow suggests that one from then on while you play that role, until you cast another (with a seal picked here, a cast lasts the fight). Auto goes back to your role's and forgets the seals you cast. Also /flow seal. This character only."
            local get = function() return ns.db.paladinSeal or "auto" end
            local set = function(v) pal.SetSeal(v ~= "auto" and v or nil) end
            f.sealRow, y = choices(f, y, "Paladin seal", tip,
                { { "Auto", "auto", 46 }, { "Righteousness", "Seal of Righteousness", 96 },
                  { "Command", "Seal of Command", 70 }, { "Wisdom", "Seal of Wisdom", 62 } }, get, set)
            f.sealRow2, y = choices(f, y, "", tip,
                { { "Light", "Seal of Light", 50 }, { "Justice", "Seal of Justice", 60 },
                  { "Crusader", "Seal of the Crusader", 70 }, { "Fury", "Seal of Fury", 46 } }, get, set, "Paladin seal")
        end
    end

    -- Professions and Crafting.
    rows.professions = function()
        _, y = check(f, y, "Flow key does fishing and gathering steps", "(/flow action)",
            "Out of combat at a fishing or gathering step, the key equips your pole, puts on a lure, casts and reels in; at veins and herbs it gathers.",
            function() return ns.db.actions.enabled ~= false end,
            function(on) ns.db.actions.enabled = on end)
        _, y = check(f, y, "Profession reminders", "(/flow prof remind)",
            "Now and then (after you log in, when you level up, when a skill reaches its cap, in a town with a trainer you need) a small card says what to learn or train next for your professions, and can point the arrow at the trainer. It closes by itself after 8 s.",
            function() return ns.db.prof.remind ~= false end,
            function(on) ns.db.prof.remind = on end)
    end

    -- Party and Dungeons: what Flow does for and with the people you play with.
    rows.party = function()
        _, y = check(f, y, "Ctrl + easy key: on a friend you target", "(heals and buffs)",
            "Your buffs and heals always go on you, even with a friend targeted. Ticked: with a friendly player targeted, Ctrl + your easy key casts the shown heal or buff on them. Otherwise (and with this off) Ctrl + key casts your second attack, or the next way to heal up between fights.",
            function() return ns.db.cast.ctrlTarget ~= false end,
            function(on) ns.db.cast.ctrlTarget = on; if ns.cast then ns.cast:ApplyKey() end end)
        _, y = check(f, y, "Target button buffs your group", "(party and raid)",
            "Out of combat, with nothing else to press, the target button casts your buffs on the people in your group who are missing them, the right one for each: a druid's Mark of the Wild for everyone and Thorns for tanks; a paladin's Might for melee, Wisdom for casters, healers and hunters, Kings for tanks.",
            function() return ns.db.rotation.groupBuffs ~= false end,
            function(on)
                ns.db.rotation.groupBuffs = on
                if ns.buttons then ns.buttons.Noted("groupBuffs", on) end   -- (0.35.551: the group job: Buttons.lua)
            end)
        _, y = check(f, y, "Share quests with your party", "(share yours, accept theirs; /flow questshare)",
            "In a group: a quest you pick up is shared when a party member doesn't have it, and Flow players get your quests they're missing, one every few seconds. Quests your party shares with you are accepted (unless your log is full). Each quest is offered to each person once.",
            function() return ns.db.quests.share ~= false end,
            function(on) ns.db.quests.share = on end)
        _, y = check(f, y, "Accept group invites from friends", "(/flow invites)",
            "Invites from your friends list and Battle.net friends are accepted for you. Anyone else gets the usual popup.",
            function() return ns.db.invites.friends ~= false end,
            function(on) ns.db.invites.friends = on end)
    end

    -- Travel and Questing, at the topic: at the NPC.
    rows.travel = function()
        _, y = check(f, y, "Turn in finished quests for you", "(hold Ctrl at the NPC to skip)",
            "Talk to the NPC and Flow picks the finished quest, completes it and takes the reward. With several rewards to choose from, you pick (the green arrow is Flow's pick). Quests that take gold are left to you.",
            function() return ns.db.quests.autoTurnIn ~= false end,
            function(on) ns.db.quests.autoTurnIn = on end)
        _, y = check(f, y, "Accept new quests for you", "(hold Ctrl at the NPC to skip)",
            "Talk to a quest giver and Flow opens their new quest and accepts it (after turning in any finished ones). Grey and repeatable quests are left to you, and nothing is accepted with your quest log full.",
            function() return ns.db.quests.autoAccept ~= false end,
            function(on) ns.db.quests.autoAccept = on end)
    end

    -- Travel and Questing, The arrow.
    rows["travel.arrow"] = function()
        f.arrowRow, y = choices(f, y, "Arrow",
            "Modern (default): a glossy chevron floating over its shadow; when you arrive, a glowing ring with ripples and a beam of light. 3D: the chevron of lines over a ring of pillars. Flat: the plain line arrow. All turn left and right; WoW: Forever gives no heights, so none can point up or down. Also in the arrow's right-click menu and /flow nav arrow.",
            { { "Modern", "modern", 64 }, { "3D", "3d", 40 }, { "Flat", "flat", 44 } },
            function() return ns.nav:ArrowStyle() end,
            function(v) ns.nav:SetArrowStyle(v) end)
        _, y = check(f, y, "Arrow colour by distance", "(off = the route's colour)",
            "Grey while the step is in another zone, red when it's far away turning yellow then green as you close in, blue once you're in its area. Off: the route's colour (purple / blue / orange), green for your own waypoint.",
            function() return ns.nav:ArrowColorMode() == "distance" end,
            function(on) ns.nav:SetArrowColorMode(on and "distance" or "route") end)
        _, y = check(f, y, "Arrow follows paths you've walked", "(off = straight at the step)",
            "On (default): the arrow follows a path you've walked before when that's at most half again as long as the straight line (round a cliff, along a road), and the world map's dotted path bends with it. Into caves and buildings, and into places with their own way in (up Thunder Bluff by its lifts, into the next zone by its pass), it always takes the way you've used. Off: straight at the step, except those.",
            function() return ns.db.nav.arrowPaths ~= false end,
            function(on) ns.db.nav.arrowPaths = on end)
        _, y = check(f, y, "Colour-blind route colours", "(safer colours)",
            "The arrow (and the trail to your next step) is coloured by distance: grey = in another zone, orange to green = closing in, blue = you're in the area. The route's colour shows its state: blue = Shortest path, purple = Most XP first, orange = Custom route (you picked the next step), green = your own waypoint (the arrow too, with \"Arrow colour by distance\" off). On: the same roles in colours that stay apart for the common kinds of colour blindness.",
            function() return ns.theme:ColorBlind() end, function(on) ns.theme:SetColorBlind(on) end)
    end

    -- Travel and Questing, The way there.
    rows["travel.route"] = function()
        _, y = check(f, y, "Finish a zone before leaving it", "(quests too low or high don't count)",
            "The route does this zone's quests before heading to the next zone. Quests too low (less XP) or 3+ levels above you don't hold you here, and a step just over the border or your class trainer can come any time. Waiting steps say \"(Westfall, after this zone)\".",
            function() return ns.db.nav.zoneFirst ~= false end,
            function(on) ns.db.nav.zoneFirst = on; if ns.nav then ns.nav:Collect(); ns.nav.planDirty = true end end)
        -- 0 = all (nil can't sit in the options list). (The old "Area" choice is one with "Next step" since 0.35.485.)
        f.stopsRow, y = choices(f, y, "Steps",
            "Which steps the world map and the Flow Tracker show: your next step with the other steps of its area (the usual), your next 3, 5 or 10, or all of them. The Flow Router always lists the whole route. Also in the arrow's right-click menu and /flow nav steps.",
            { { "Next + its area", 1, 110 }, { "3", 3 }, { "5", 5 }, { "10", 10 }, { "All", 0, 48 } },
            function() return ns.nav:AreaMode() and 1 or ns.nav:StopsShown() or 0 end,
            function(v) if v == "area" then ns.nav:SetArea(true) else ns.nav:SetStopsShown(v) end end)
    end

    -- Travel and Questing, The map and minimap.
    rows["travel.map"] = function()
        _, y = check(f, y, "Show the route on the world map", nil, nil,
            function() return ns.db.nav.mapLines ~= false end,
            function(on) ns.db.nav.mapLines = on end)
        f.pathAlpha, y = slider(f, y, "Path opacity",
            "How strongly the dotted path between your steps is drawn on the world map. 50% is the usual look (the stretch to your next step a little stronger than the rest); 100% is solid, 10% barely there. Also /flow map opacity 10-100.",
            0.1, 1, 0.05,
            function() return ns.mapOverlay and ns.mapOverlay.PathAlpha() or 0.5 end,
            function(v) if ns.mapOverlay then ns.mapOverlay:SetPathAlpha(v) end end,
            function(v) return string.format("%d%%", v * 100 + 0.5) end)
        _, y = check(f, y, "Path moves along the route", "(the dots drift toward your next steps)",
            "The dots of the path on the world map drift slowly from each step toward the next, so you can see which way the route goes. Off: they stand still. (The game moves them; it costs Flow nothing while they drift.)",
            function() return ns.db.nav.pathMotion ~= false end,
            function(on) ns.db.nav.pathMotion = on; if ns.mapOverlay then ns.mapOverlay.PathChanged() end end)
        _, y = check(f, y, "Clean trail on the world map", "(dashes and numbered discs)",
            "The route on the world map drawn the Z-Flow way: the path as still dashes instead of drifting dots, each step a numbered disc (its number inside it) instead of a dot with words beside it, and a gold X on the step you're heading to. The route itself -- which steps, in which order, by which gates -- is worked out exactly as before, and a disc's tooltip says everything its label did. While it's on, \"Path moves along the route\" has nothing to move; \"Path opacity\" still sets how strongly the dashes draw.",
            function() return ns.mapTrail and ns.mapTrail.On() end,
            function(on) if ns.mapTrail then ns.mapTrail.SetOn(on) end end)
        -- (0.35.550) Walked tracks joining into paths: Nav.lua N.Converge.
        f.pathJoin, y = slider(f, y, "Walked tracks join within",
            "Tracks you've walked closer than this become one path, in their middle (the busier one pulls harder), so your walks turn into a few clean paths. Smaller keeps side-by-side paths apart; larger joins more. Applied from the next tidy (after login, or /flow paths tidy).",
            ns.nav.JOIN_MIN, ns.nav.JOIN_MAX, 2,
            function() return ns.nav.JoinRadius() end,
            function(v) ns.db.nav.pathJoin = v end,
            function(v) return string.format("%d yd", v) end)
        _, y = check(f, y, "Step areas on the minimap", nil,
            "The area of the step the arrow points at, on the minimap (and the step you hover in the Flow Tracker).",
            function() return ns.db.nav.minimapAreas ~= false end,
            function(on) ns.db.nav.minimapAreas = on; if ns.minimapPin then ns.minimapPin:Hide() end end)
        _, y = check(f, y, "Minimap frame", nil,
            "Flow's own frame around the minimap: a two-grey metal ring with a gold pinstripe and the compass letters in the game's font, replacing the stock gold border. The letters turn with a rotating minimap. Off: the stock frame comes back exactly as it was.",
            function() return ns.db.nav.minimapFrame == true end,
            function(on) ns.db.nav.minimapFrame = on; if ns.minimapFrame then ns.minimapFrame:Refresh() end end)
        _, y = check(f, y, "Profession nodes near you", "(minimap clouds, Flow Tracker line)",
            "Where ore and herbs your professions can gather spawn around you and your next step: tan (ore) and green (herb) clouds on the minimap, and \"Nearby: Iron Deposit x3\" under the Flow Tracker's steps (+skill when it still raises your skill).",
            function() return ns.db.nav.nearbyNodes ~= false end,
            function(on) ns.db.nav.nearbyNodes = on; if ns.minimapPin then ns.minimapPin:Hide() end end)
    end

    -- Gear and Loot, Loot.
    rows["gear.loot"] = function()
        _, y = check(f, y, "Leave junk behind when looting", "(Flow auto-loots the rest)",
            "Grey items stay in the corpse; everything else (money, quest items, gear, materials) is looted for you. The game's own Auto Loot can't skip junk, so Flow does the looting while this is on and gives it back when you turn this off. Hold Shift to loot by hand. With Skinning, leave it off: a corpse with junk still on it can't be skinned.",
            function() return ns.db.loot.skipJunk == true end,
            function(on) ns.lootFilter:SetEnabled(on) end)
    end

    -- Bags, Vendors and Bank: selling.
    rows.bags = function()
        _, y = check(f, y, "Flow Seller: auto-sell at vendors", "(also on the Flow Seller drawer)",
            "When you open a vendor, sell everything Flow marks to sell: up to 12 a visit, so you can buy any back (Flow then never sells it again).",
            function() return ns.db.sell.autoAll == true end,
            function(on) ns.db.sell.autoAll = on end)
        _, y = check(f, y, "Flow Seller: auto-sell grey junk", nil,
            "Sells every grey item as soon as you open a vendor.",
            function() return ns.db.sell.autoJunk == true end,
            function(on) ns.db.sell.autoJunk = on end)
        _, y = check(f, y, "Flow Seller: auto-cleanup after selling", "(also on the Flow Seller)",
            "After the Flow Seller sells something, your bags are tidied with the game's Clean Up Bags (the broom on your bags).",
            function() return ns.db.sell.autoCleanup ~= false end,
            function(on) ns.db.sell.autoCleanup = on end)
    end

    -- General and Appearance, at the topic: tooltips, the intro, Bonus mode.
    rows.general = function()
        _, y = check(f, y, "Tooltips where WoW shows them", "(and the step card)",
            "Flow's tooltips and its step card open where WoW shows its own tooltips (the spot you set in Edit Mode or the interface options). Off: next to what you hover or click. A step card you dragged somewhere stays there. (The arrow's drawer opens beside the arrow, or where you Ctrl-dragged it.)",
            function() return ns.TipsAtGameSpot() end,
            function(on) ns.db.settings.tipsBeside = not on end)
        _, y = check(f, y, "Intro on the arrow when you log in", "(/flow splash replays it)",
            "After logging in or /reload the arrow spins, shows FLOW in its ring, and the version and status underneath.",
            function() return ns.db.splash.enabled ~= false end,
            function(on) ns.db.splash.enabled = on end)
        -- Bonus mode (the old "Just for fun" group): Z-Flow's list has no
        -- topic for it. Its extras are optional presentation -- a voice
        -- reading NPCs' words -- so they stand here, at the topic of
        -- appearance, with the tooltips and the intro.
        if ns.bonus then
            _, y = check(f, y, "Bonus mode: extras just for fun", "(off by default; /flow bonus)",
                "Turns on Flow's fun extras, listed below (each has its own switch).",
                function() return ns.bonus:On() end,
                function(on) ns.bonus:Set(on) end)
            for _, x in ipairs(ns.bonus.EXTRAS) do
                _, y = check(f, y, "   " .. x.label, "(needs Bonus mode)", x.why,
                    function() return ns.db.bonus[x.key] ~= false end,
                    function(on) ns.db.bonus[x.key] = on end)
            end
        end
    end

    -- The places, in order: each topic's heading, then its sections'.
    -- (General and Appearance's heading and its Windows and buttons
    -- section are drawn at the top of the page; the topic's own rows
    -- stand first here, under no second heading.)
    for _, p in ipairs(S.PLACES) do
        if p.key ~= "general.windows" then
            local has = rows[p.key] ~= nil or #S.ExtrasFor(p.key) > 0
            if not has then
                local secs = nil
                if ns.menu and ns.menu.SettingsSections then secs = ns.menu.SettingsSections() end
                if secs then
                    for _, sec in ipairs(secs) do
                        if sec.group == p.key then has = true break end
                    end
                end
            end
            if has then
                y = y - 10
                if p.key == "general" then
                    drawPlace(p.key)
                elseif p.section then
                    f.groupTop[p.key] = y
                    y = subheading(f, y, p.title)
                    drawPlace(p.key)
                else
                    f.groupTop[p.key] = y
                    y = heading(f, y, p.title, p.note)
                    drawPlace(p.key)
                end
            end
        end
    end
    -- Ticks that name no place on the list: drawn last, never hidden --
    -- and the settings self-test fails while any stand here.
    buildingPlace = nil
    local unfiled = S.ExtrasUnfiled()
    if #unfiled > 0 then
        y = y - 10
        y = heading(f, y, "Not filed yet", "added without a topic: file each under one")
        for _, x in ipairs(unfiled) do
            _, y = check(f, y, x.label, x.note, x.tip, x.get, x.set)
        end
    end
    y = y - 10

    -- Suggested WoW settings (Setup.lua rows)
    buildingPlace = "suggest"
    f.suggestTop = y
    y = heading(f, y, "Suggested WoW settings", "the game's own settings, kept apart from Flow's")
    local intro = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 16, y + 4)
    intro:SetWidth(WIDTH - 40)
    intro:SetJustifyH("LEFT")
    intro:SetText("Game settings that help while levelling. The tick is how it's set now; hover a row for why. A row that differs may be how you want it.")
    y = y - 22
    -- (0.35.480) A table: the tick and the setting, what Flow suggests, how
    -- it's set now, and whether the two match. "That way it's also clear, if
    -- they hit do it, what's going to change."
    local C = S.SUGGEST_COLS
    for _, col in ipairs({ { "Setting", C.label }, { "Flow suggests", C.want }, { "Now", C.now }, { "Match", C.mark } }) do
        local h = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h:SetPoint("TOPLEFT", col[2], y)
        h:SetText(col[1])
    end
    f.suggestHeadY = y
    y = y - 16
    local suggestions = {}
    f.suggestRows = {}
    for _, r in ipairs(ns.setup and ns.setup:Rows() or {}) do
        local item = r.item
        if item.isOn then
            local c
            c, y = check(f, y, item.label, nil, item.why, item.isOn, item.set)
            c.label:SetWidth(C.want - C.label - 8)
            c.label:SetJustifyH("LEFT")
            if c.label.SetWordWrap then c.label:SetWordWrap(false) end
            local function cell(x, font)
                local t = f:CreateFontString(nil, "OVERLAY", font)
                t:SetPoint("LEFT", c, "LEFT", x - 14, 0)
                return t
            end
            c.want = cell(C.want, "GameFontHighlight")
            c.want:SetText(item.suggested and "on" or "off")
            c.now = cell(C.now, "GameFontHighlight")
            c.mark = cell(C.mark, "GameFontHighlightSmall")
            local function cells()
                local ok, on = pcall(item.isOn)
                return S.SuggestCells(item.suggested, ok and on)
            end
            c.nowText = function() local _, now = cells(); return now end
            c.markText = function() local _, _, same = cells(); return S.SuggestMark(same) end
            c.item = item
            f.suggestRows[#f.suggestRows + 1] = c
            suggestions[#suggestions + 1] = item
        elseif item.now and not item.action then
            local t = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            t:SetPoint("TOPLEFT", 42, y - 4)
            t:SetWidth(WIDTH - 70)
            t:SetJustifyH("LEFT")
            local ok, now = pcall(item.now)
            t:SetText(item.label .. ":  |cffffd200" .. tostring(ok and now or "?") .. "|r  |cff888888" .. (item.why or "") .. "|r")
            y = y - math.max(24, t:GetStringHeight() + 8)
        end
    end
    local all = button(f, "Use Flow's suggestions", 190)
    all:SetPoint("TOPLEFT", 16, y - 6)
    all:SetScript("OnClick", function()
        if InCombatLockdown() then f.status:SetText("Settings can't change in combat.") return end
        local n = 0
        for _, item in ipairs(suggestions) do
            local want = item.suggested and true or false
            if want ~= (item.isOn() and true or false) then pcall(item.set, want); n = n + 1 end
        end
        ns.db.setup.done = true
        ns:Print(n .. " setting(s) changed to Flow's suggestions.")
        refresh()
    end)
    f.suggestAll = all
    -- What that button would change, said beside it before you click.
    local will = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    will:SetPoint("TOPLEFT", all, "TOPRIGHT", 10, -1)
    will:SetWidth(WIDTH - 250)
    will:SetJustifyH("LEFT")
    f.suggestWill = will
    f.suggestRefresh = function()
        local list = {}
        for _, item in ipairs(suggestions) do
            local ok, on = pcall(item.isOn)
            local _, _, same = S.SuggestCells(item.suggested, ok and on)
            if not same then list[#list + 1] = { label = item.label, to = item.suggested and "on" or "off" } end
        end
        will:SetText(S.SuggestWill(list))
        all:SetEnabled(#list > 0)
    end
    y = y - 64
    f:SetHeight(-y + 20)

    -- The search box, top right, over the title's line. Typing lights the
    -- rows that match gold and dims the rest; the page scrolls to the best
    -- match, and Enter goes to the next one. Clearing the box puts every
    -- row back as it was. (Rows are lit and jumped to, never moved: the
    -- page's rows stand at fixed positions, hand-made ones included.)
    -- The box hangs on the page itself, not the scrolling child, so it
    -- stays in reach after a jump; -40 puts its right edge over the
    -- child's (the scroll bar's 28 and the child's spare 12).
    local search = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    search:SetSize(170, 20)
    search:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -40, -18)
    search:SetAutoFocus(false)
    search:SetMaxLetters(40)
    f.search = search
    local searchLabel = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    searchLabel:SetPoint("RIGHT", search, "LEFT", -8, 0)
    searchLabel:SetText("Search:")
    local searchCount = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    searchCount:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -40, -42)
    searchCount:SetWidth(240)
    searchCount:SetJustifyH("RIGHT")
    f.searchCount = searchCount
    f.searchMatches = {}
    f.searchAt = 0
    local function searchJump(at)
        local m = f.searchMatches[at]
        if not m then return end
        f.searchAt = at
        f.scroll:SetVerticalScroll(math.max(0, -m.y - 10))
        if #f.searchMatches > 1 then
            searchCount:SetText(string.format("%d of %d matches", at, #f.searchMatches))
        else
            searchCount:SetText("1 match")
        end
    end
    local function applySearch()
        local words = S.SearchWords(search:GetText())
        f.searchMatches = {}
        f.searchAt = 0
        if #words == 0 then
            for _, r in ipairs(searchRows) do r.mark:SetTextColor(1, 1, 1) end
            searchCount:SetText("")
            return
        end
        local best = nil
        local bestScore = 0
        for _, r in ipairs(searchRows) do
            local score = S.SearchMatch(r, words)
            if score then
                f.searchMatches[#f.searchMatches + 1] = r
                r.mark:SetTextColor(1, 0.82, 0.25)
                if score > bestScore then best, bestScore = #f.searchMatches, score end
            else
                r.mark:SetTextColor(0.45, 0.45, 0.45)
            end
        end
        if #f.searchMatches == 0 then
            searchCount:SetText("no match")
            return
        end
        searchJump(best or 1)
    end
    search:SetScript("OnTextChanged", function() applySearch() end)
    search:SetScript("OnEnterPressed", function(self)
        local n = #f.searchMatches
        if n == 0 then self:ClearFocus() return end
        searchJump(f.searchAt % n + 1)
    end)
    search:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then self:SetText("") else self:ClearFocus() end
    end)
    search:SetScript("OnEnter", function(self)
        ns.Tip(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Find a setting")
        GameTooltip:AddLine("Type the words for the setting you want: the rows that match turn gold, the rest dim, and the page goes to the best match. Enter goes to the next one.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    search:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Key capture overlay (over the visible page).
    local cap = CreateFrame("Button", nil, parent)
    cap:SetAllPoints(parent)
    cap:SetFrameLevel(parent:GetFrameLevel() + 50)
    cap.bg = cap:CreateTexture(nil, "BACKGROUND")
    cap.bg:SetAllPoints()
    cap.bg:SetColorTexture(0, 0, 0, 0.85)
    cap.text = cap:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    cap.text:SetPoint("CENTER")
    cap.text:SetText("Press a key for Flow (Escape cancels)")
    cap:EnableKeyboard(true)
    if cap.SetPropagateKeyboardInput then cap:SetPropagateKeyboardInput(false) end
    cap:SetScript("OnKeyDown", function(_, key)
        if key == "ESCAPE" then stopCapture("Cancelled.") return end
        if MODIFIER_KEYS[key] then return end
        choose(withModifiers(key))
    end)
    cap:RegisterForClicks("AnyUp")
    cap:SetScript("OnMouseDown", function(_, mb)
        if MOUSE[mb] then choose(withModifiers(MOUSE[mb])) end
    end)
    cap:Hide()
    f.capture = cap

    -- (f.slot: which key is being set, 1 or 2.)
    local function startCapture(slot)
        if InCombatLockdown() then f.status:SetText("Key bindings can't change in combat.") return end
        f.slot = slot
        f.confirm:Hide(); f.unbind:Hide(); f.another:Hide()
        f.status:SetText("")
        f.capturing = true
        cap:Show()
    end
    for slot, row in pairs(f.slotRows) do
        row.set:SetScript("OnClick", function() startCapture(slot) end)
        row.clear:SetScript("OnClick", function()
            setSlotKey(nil, slot)
            f.status:SetText(S.SLOT_NAME[slot]:gsub("^%l", string.upper) .. " cleared; that key does what it did before.")
            refresh()
        end)
    end
    f.addButton:SetScript("OnClick", function()
        local J = ns.buttons
        if not J or InCombatLockdown() then return end
        J.SetCount(J.Count() + 1)
        f.status:SetText(string.format("Button %d added: set its key here, and its jobs in Flow Buttons.", J.Count()))
        refresh()
    end)
    f.removeButton:SetScript("OnClick", function()
        local J = ns.buttons
        if not J or InCombatLockdown() or J.Count() <= 1 then return end
        local gone = J.Count()
        J.SetCount(gone - 1)
        f.status:SetText(string.format("Button %d removed: its jobs went to button 1.", gone))
        refresh()
    end)
    f.set3:SetScript("OnClick", function() startCapture(3) end)
    f.set4:SetScript("OnClick", function() startCapture(4) end)
    f.clear4:SetScript("OnClick", function()
        setSlotKey(nil, 4)
        f.status:SetText("The self button's second key cleared; that key does what it did before.")
        refresh()
    end)
    f.clear3:SetScript("OnClick", function()
        setSlotKey(nil, 3)
        f.status:SetText("The self button's key cleared; that key does what it did before.")
        refresh()
    end)
    set:SetScript("OnClick", function() startCapture(1) end)
    set2:SetScript("OnClick", function() startCapture(2) end)
    f.clear:SetScript("OnClick", function()
        ns.cast:SetKey(nil, 1)
        f.status:SetText("Flow's key cleared; that key does what it did before.")
        refresh()
    end)
    f.clear2:SetScript("OnClick", function()
        ns.cast:SetKey(nil, 2)
        f.status:SetText("Second key cleared; that key does what it did before.")
        refresh()
    end)
    f.confirm:SetScript("OnClick", function()
        setSlotKey(f.pendingKey, f.slot)
        f.noticeKind = "done"
        f.status:SetText(doneText(f.pendingKey, f.slot))
        f.confirm:Hide(); f.unbind:Hide(); f.another:Hide()
        refresh()
    end)
    -- Takes the key and removes the game's own binding from it, for good
    -- ("allow me to clear the conflict too").
    f.unbind:SetScript("OnClick", function()
        if InCombatLockdown() then f.status:SetText("Key bindings can't change in combat.") return end
        local was = S.Unbind(f.pendingKey)
        setSlotKey(f.pendingKey, f.slot)
        f.noticeKind = "done"
        f.status:SetText(doneText(f.pendingKey, f.slot) .. (was and ("  |cffffd200" .. was .. " no longer has that key.|r") or ""))
        f.confirm:Hide(); f.unbind:Hide(); f.another:Hide()
        refresh()
    end)
    f.another:SetScript("OnClick", function()
        f.confirm:Hide(); f.unbind:Hide(); f.another:Hide()
        f.status:SetText("")
        f.capturing = true
        cap:Show()
    end)
    return f
end

S._build = build

-------------------------------------------------------------------------------
-- The page in Options > AddOns.
-------------------------------------------------------------------------------

local canvas, category

-- (Tests) builds the page without opening it, so its rows can be checked.
function S._Build()
    if not frame and canvas then S._build(canvas) end
    return frame
end

local function register()
    canvas = CreateFrame("Frame")
    canvas.name = "Flow"
    canvas:SetSize(WIDTH + 40, 600)
    canvas:SetScript("OnShow", function(self)
        if not frame then build(self) end
        refresh()
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(canvas, "Flow")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(canvas)
    end
end

-- Opens Flow's page in the game's Options. `section` "suggest" scrolls to
-- the suggested WoW settings. Returns false if this client has no page.
function S:Open(section)
    if InCombatLockdown() then ns:Print("Options can't open in combat.") return true end
    local opened = false
    if category and Settings and Settings.OpenToCategory then
        opened = pcall(Settings.OpenToCategory, (category.GetID and category:GetID()) or category)
    elseif canvas and InterfaceOptionsFrame_OpenToCategory then
        opened = pcall(InterfaceOptionsFrame_OpenToCategory, canvas)
        pcall(InterfaceOptionsFrame_OpenToCategory, canvas)  -- (older clients need it twice)
    end
    if not opened then return false end
    if not frame and canvas then build(canvas) end
    refresh()
    if section == "suggest" and frame and frame.scroll and frame.suggestTop then
        C_Timer.After(0, function() frame.scroll:SetVerticalScroll(math.max(0, -frame.suggestTop - 10)) end)
    end
    return true
end

-- (Tests) the page's rows: Flow options and suggested WoW settings.
function S:Checks()
    return frame and frame.checks or {}
end
function S:Choices()
    return frame and frame.choices or {}
end
function S:Sliders()
    return frame and frame.sliders or {}
end
-- (Tests) the page's headings, top to bottom.
function S:Headings()
    return frame and frame.headings or {}
end
-- (Tests) the rows the search can see, in page order.
function S:SearchRows()
    return searchRows
end

ns:OnLoad(function(saved)
    saved.settings = saved.settings or {}
    pcall(register)
end)

-- (First run: the key is picked in Flow Buttons' guide, when the target button first
-- appears: ButtonsView.lua, 0.35.557. The page that used to open here never did:
-- Setup.lua marked it asked on every install.)

ns.commands.settings = function() if not S:Open() then ns:Print("this client has no add-on options page") end end
ns.commands.key = function(arg)
    if (arg or ""):lower():match("^%s*test") then ns.cast:Test() else ns.commands.settings() end
end
ns:Register("help", "settings", { order = 5, title = "Settings", lines = {
    "/flow settings (or Game Menu > Options > AddOns > Flow) - cast key, Flow options, suggested WoW settings",
    "/flow key test - check the cast key",
    "/flow zoom on|off - max camera zoom",
} })
