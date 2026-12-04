-- A small context menu in Flow's own style (dark panel, accent edge).
--   ns.menu:Open(items)   at the cursor
-- items: { text, func, checked = bool|nil, radio = bool, disabled = bool,
--          title = bool, sep = true, stay = bool, tip = "...", refresh = fn }
-- The first section (the thing you clicked) is shown open; every later
-- section is one row, and its entries pop out beside the menu when you
-- point at the row or click it (Menu.Fold).
-- Closes on a click outside it, on Escape, or after choosing an entry.

local _, ns = ...
local Menu = {}
ns.menu = Menu

local ROW_H, PAD, W = 18, 6, 230
local frame, catcher, fly
-- A menu is as wide as its longest line needs, between W and Menu.MAX_W
-- (0.35.303: the dungeon run's details ended in "..." at 230 wide: "You're
-- missing 1 quest (to pick up..."). A line longer than the widest menu still
-- ends in "...", and pointing at it shows all of it.
Menu.MIN_W, Menu.MAX_W = W, 560
Menu.TEXT_PAD = 24 + 18 + 6   -- the tick's room, the arrow's, and a little air
-- Pure: the panel's width for its widest line of text.
function Menu.WidthFor(widest)
    return math.max(Menu.MIN_W, math.min(Menu.MAX_W, math.ceil((widest or 0) + Menu.TEXT_PAD)))
end
local rows, flyRows = {}, {}
local ARROW = "Interface\\ChatFrame\\ChatFrameExpandArrow"

-- Pure: the mark before a row. Game fonts lack most symbols, so each is a texture.
-- A tick for a checkbox; (0.35.626) a round radio button for one of a few choices,
-- empty when it isn't the one ("I don't know if we can do radial buttons ... they're
-- an either or, they're not a check mark"), so a group reads as one choice.
Menu.TICK = "|TInterface\\Buttons\\UI-CheckBox-Check:14:14|t"
Menu.RADIO_ON = "|TInterface\\Buttons\\UI-RadioButton:14:14:0:0:64:16:16:32:0:16|t"
Menu.RADIO_OFF = "|TInterface\\Buttons\\UI-RadioButton:14:14:0:0:64:16:0:16:0:16|t"
Menu.RADIO_DIM = "|TInterface\\Buttons\\UI-RadioButton:14:14:0:0:64:16:0:16:0:16:110:110:110|t"
-- (0.35.632) How far a row moves right: indent = true is one step (a choice under the row above).
Menu.INDENT = 14
function Menu.Indent(it)
    if type(it) ~= "table" then return 0 end
    if it.indent == true then return Menu.INDENT end
    return tonumber(it.indent) or 0
end
function Menu.Mark(it)
    if not it or it.title or it.sep or it.rule or it.section then return "" end
    if it.radio then
        if it.checked then return Menu.RADIO_ON end
        return it.disabled and Menu.RADIO_DIM or Menu.RADIO_OFF
    end
    return it.checked and Menu.TICK or ""
end

-- One panel in Flow's menu look: the menu itself, or the pop-out beside it.
local function panel(name)
    local f = CreateFrame("Frame", name, UIParent)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetWidth(W)
    f:EnableMouse(true)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.97)
    local o = ns.theme.arrow
    f.accent = f:CreateTexture(nil, "BORDER")
    f.accent:SetPoint("TOPLEFT"); f.accent:SetPoint("BOTTOMLEFT")
    f.accent:SetWidth(3)
    f.accent:SetColorTexture(o[1], o[2], o[3], 1)
    f:SetClampedToScreen(true)
    f:Hide()
    return f
end

local function build()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() Menu:Close() end)
    -- The catcher covers the whole screen to close the menu on a click
    -- outside it: never leave it up without the menu, or no click would get
    -- through to the game.
    catcher:SetScript("OnUpdate", function(self)
        if not (frame and frame:IsShown()) then self:Hide(); ns:Log("menu", "click catcher was up without a menu: hidden") end
    end)
    catcher:Hide()

    frame = panel("FlowMenu")
    frame:SetFrameLevel(catcher:GetFrameLevel() + 10)
    -- The pop-out for a folded section, beside the menu.
    fly = panel("FlowMenuSection")
    fly:SetFrameLevel(catcher:GetFrameLevel() + 30)
    frame:SetScript("OnHide", function() catcher:Hide(); fly:Hide(); Menu.openSection = nil end)
    tinsert(UISpecialFrames, "FlowMenu")  -- Escape closes it
end

local function row(parent, list, i)
    local r = list[i]
    if r then return r end
    r = CreateFrame("Button", nil, parent)
    r:SetHeight(ROW_H)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetAllPoints()
    r.hl:SetColorTexture(1, 1, 1, 0.1)
    -- Lit for as long as this row's section is popped out (Menu.MarkOpen),
    -- in the route's orange: it stays when the mouse moves into the pop-out.
    r.openHl = r:CreateTexture(nil, "BACKGROUND")
    r.openHl:SetAllPoints()
    local o = ns.theme and ns.theme.arrow or { 1, 0.6, 0.2 }
    r.openHl:SetColorTexture(o[1], o[2], o[3], Menu.OPEN_ALPHA)
    r.openHl:Hide()
    r.mark = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.mark:SetPoint("LEFT", 8, 0)
    r.mark:SetWidth(14)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetPoint("LEFT", 24, 0)
    r.text:SetPoint("RIGHT", -18, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    -- A folded section's row: an arrow at its right edge.
    r.arrow = r:CreateTexture(nil, "OVERLAY")
    r.arrow:SetSize(12, 12)
    r.arrow:SetPoint("RIGHT", -4, 0)
    r.arrow:SetTexture(ARROW)
    r.arrow:Hide()
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetPoint("LEFT", 8, 0); r.line:SetPoint("RIGHT", -8, 0)
    r.line:SetHeight(1)
    r.line:SetColorTexture(1, 1, 1, 0.15)
    list[i] = r
    return r
end

function Menu:Close() if frame then frame:Hide() end end
-- Pure: an entry's words without colour codes.
function Menu.Plain(text)
    local s = tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", "")
    s = s:gsub("|r", "")
    return s
end

-- Flow's windows you can switch off (registry "window": { name, order,
-- hidden(), show() }). While one is off, every Flow menu offers to show it
-- again at the bottom (Yang: hide a Flow window, and the other menus bring
-- it back). Flow Settings has a box for each too.
function Menu.HiddenWindowItems()
    local list = {}
    for _, w in ns:Each("window") do
        local ok, hidden = pcall(w.hidden)
        if ok and hidden then list[#list + 1] = w end
    end
    table.sort(list, function(a, b) return (a.order or 50) < (b.order or 50) end)
    local out = {}
    if #list == 0 then return out end
    out[1] = { title = true, text = "Hidden Flow windows" }
    for _, w in ipairs(list) do
        out[#out + 1] = { text = "Show " .. w.name, func = function() pcall(w.show) end }
    end
    return out
end

-------------------------------------------------------------------------------
-- Folded sections (0.35.177): "collapse each of the sections of the Flow
-- context menu, so that their options pop out if hovered over or clicked".
-- A menu is a flat list: a title, its entries, a separator, the next title...
-- The first section is the thing you clicked (a step, the arrow, the
-- tracker) and stays open: its entries are one click away, as before. Every
-- later section is one row, "Order   Shortest path  >", and its entries pop
-- out beside the menu when you point at the row or click it.
-------------------------------------------------------------------------------

-- What a folded section is set to, for its row: the ticked radio's text
-- ("Shortest path"), how many ticks are on ("4 of 6"), or "on" / "off" for
-- a single tick. nil: nothing to say.
-- (0.35.382: "Route includes, it's like 10 of 13, but there's not even that
-- many options ... all the user cares about are the top-level items." A tick
-- that hangs off another (minor = true: professions' own arrow, the dungeon
-- key, "show only my waypoint") or can't be changed now (greyed) isn't
-- counted.)
function Menu.SectionState(sub)
    local ticks, on = 0, 0
    for _, it in ipairs(sub) do
        if it.radio and it.checked and not it.minor then return it.state or it.text end   -- (state: a shorter word for it; 0.35.597: not a choice hanging off a tick, the professions' arrow)
        if it.checked ~= nil and not it.radio and not it.minor and not it.disabled then
            ticks = ticks + 1
            if it.checked then on = on + 1 end
        end
    end
    if ticks > 1 then return string.format("%d of %d", on, ticks) end
    if ticks == 1 then return on == 1 and "on" or "off" end   -- (a section that is one switch)
    return nil
end

-- Pure: the rows the menu shows, from the flat list.
--   the first section (up to its separator, or the next title): as it is
--   each later title: one row { section = true, text, sub = { its entries } }
--   entries after a separator with no title of their own: under "More"
function Menu.Fold(items)
    local out, i, n = {}, 1, #items
    local titled = false
    while i <= n do
        local it = items[i]
        if it.sep or (it.title and titled) then break end
        if it.title then titled = true end
        out[#out + 1] = it
        i = i + 1
    end
    local rest, section = {}, nil
    while i <= n do
        local it = items[i]
        if it.title then
            section = { section = true, text = it.text, sub = {} }
            rest[#rest + 1] = section
        elseif it.sep then
            section = nil
        else
            if not section then
                section = { section = true, text = "More", sub = {} }
                rest[#rest + 1] = section
            end
            section.sub[#section.sub + 1] = it
        end
        i = i + 1
    end
    local shown = 0
    for _, s in ipairs(rest) do
        if #s.sub > 0 then
            if shown == 0 and #out > 0 then out[#out + 1] = { sep = true } end
            out[#out + 1] = s
            shown = shown + 1
        end
    end
    return out
end

local layout   -- (declared here: a section's row opens the pop-out, which is laid out the same way)

-- The row whose section is popped out stays lit (0.35.366). "When we move
-- the mouse over to the submenu, we lose the highlighting of what's on the
-- left, and it can be hard to tell what main menu item we're navigating."
-- The hover highlight belongs to the mouse; this one belongs to the pop-out.
Menu.OPEN_ALPHA = 0.28
-- Pure: is this row's entry the section that's open?
function Menu.IsOpenRow(item, open, flyShown)
    return item ~= nil and open ~= nil and item == open and flyShown == true
end
function Menu.MarkOpen()
    local shown = fly ~= nil and fly:IsShown()
    for _, r in ipairs(rows or {}) do
        if r.openHl then r.openHl:SetShown(r:IsShown() and Menu.IsOpenRow(r.item, Menu.openSection, shown)) end
    end
end

-- Opens a section's pop-out beside its row. (A click never closes it: you
-- point at the row, it opens, and the click that follows would shut it
-- again. Pointing at another row, or a click outside, puts it away.)
function Menu.ShowSection(section, anchor)
    if not (fly and section and section.sub) then return end
    Menu.openSection = section
    layout(fly, flyRows, section.sub)
    fly:ClearAllPoints()
    -- Beside the menu, level with the row: to the right, or to the left
    -- where the screen ends.
    local right = frame:GetRight() or 0
    local room = (UIParent:GetRight() or 0) - right
    if room >= (fly:GetWidth() or W) + 4 then fly:SetPoint("TOPLEFT", anchor or frame, "TOPRIGHT", 2, PAD)
    else fly:SetPoint("TOPRIGHT", anchor or frame, "TOPLEFT", -2, PAD) end
    fly:Show()
    Menu.MarkOpen()
end
function Menu.HideSection()
    if fly then fly:Hide() end
    Menu.openSection = nil
    Menu.MarkOpen()
end

-- Draws `items` into a panel's rows (no positioning: Open does that once).
layout = function(f, list, items)
    local y = -PAD
    local n = 0
    local widest = 0
    f:SetWidth(Menu.MAX_W)   -- (rows at their widest while their text is measured)
    for i, it in ipairs(items) do
        n = i
        local r = row(f, list, i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 3, y)
        r:SetPoint("TOPRIGHT", 0, y)
        -- A line across: between sections (sep), or inside one (rule: it
        -- doesn't end the section when the menu folds, Menu.Fold).
        local isLine = it.sep == true or it.rule == true
        local h = isLine and 7 or ROW_H
        r:SetHeight(h)
        r.line:SetShown(isLine)
        r.text:SetShown(not isLine)
        r.mark:SetShown(not isLine)
        -- (0.35.632) indent: a choice under another row moves right, its mark beside its words
        -- ("the gap isn't between the radio button and the option, but ... on the left").
        local ind = Menu.Indent(it)
        r.mark:ClearAllPoints(); r.mark:SetPoint("LEFT", 8 + ind, 0)
        r.text:ClearAllPoints(); r.text:SetPoint("LEFT", 24 + ind, 0); r.text:SetPoint("RIGHT", -18, 0)
        r.arrow:SetShown(it.section == true or it.opens == true)   -- (opens: the row opens a menu of its own)
        r.hl:SetShown(not (isLine or it.title or it.disabled or it.label))
        if not isLine then
            if it.section then
                local state = Menu.SectionState(it.sub)
                r.text:SetText("|cffffd200" .. (it.text or "") .. "|r" .. (state and ("  |cff999999" .. state .. "|r") or ""))
            elseif it.title then
                r.text:SetText("|cffffd200" .. (it.text or "") .. "|r")
            elseif it.disabled then
                r.text:SetText("|cff777777" .. (it.text or "") .. "|r")
            else
                r.text:SetText(it.text or "")
            end
            r.mark:SetText(Menu.Mark(it))
            local okW, tw = pcall(r.text.GetUnboundedStringWidth or r.text.GetStringWidth, r.text)
            if okW and type(tw) == "number" and tw + Menu.Indent(it) > widest then widest = tw + Menu.Indent(it) end
        end
        r.item = it
        r:SetScript("OnClick", function(self)
            if it.section then Menu.ShowSection(it, self) else Menu.Click(it) end
        end)
        -- Pointing at a section's row pops it out; pointing at any other row
        -- of the menu itself puts the pop-out away. `tip`: a line or two
        -- about the entry, beside the menu.
        r:SetScript("OnEnter", function(self)
            if f == frame then
                if it.section then Menu.ShowSection(it, self)
                elseif not it.sep and not it.rule then Menu.HideSection() end
            end
            -- A line cut short at the widest menu: all of it, on pointing at it.
            local cut = not (it.tip or it.tipLines) and self.text.IsTruncated and self.text:IsTruncated()
            if cut then
                ns.Tip(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Menu.Plain(it.text), 1, 1, 1, true)
                GameTooltip:Show()
                return
            end
            if not (it.tip or it.tipLines) then return end
            ns.Tip(self, "ANCHOR_RIGHT")
            -- (tipLines: short lines, a heading first, none of them wrapped.)
            for n, line in ipairs(it.tipLines or {}) do
                if n == 1 then GameTooltip:AddLine(line, 1, 0.82, 0.25) else GameTooltip:AddLine(line, 1, 1, 1) end
            end
            if it.tip then GameTooltip:AddLine(it.tip, 1, 1, 1, true) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:Show()
        y = y - h
    end
    for i = n + 1, #list do list[i]:Hide() end
    f:SetHeight(-y + PAD)
    f:SetWidth(Menu.WidthFor(widest))
    -- (The menu drawn again, a tick set in the pop-out: the open row stays lit.)
    if f == frame then Menu.MarkOpen() end
end

-- A click on an entry. `stay` entries (ticks you set several of, like what
-- the route includes) keep the menu open: every entry with a `refresh`
-- function brings its own tick, text and disabled up to date, and the menu
-- is drawn again where it is.
function Menu.Click(it)
    if it.sep or it.rule or it.title or it.disabled or it.section or it.label then return end   -- (label: a heading for the rows under it)
    if not it.stay then Menu:Close() end
    if it.func then
        local ok, err = pcall(it.func)
        if not ok then ns:Print("menu: " .. tostring(err)) end
    end
    if it.stay and frame and frame:IsShown() then Menu:Redraw() end
end
function Menu:Redraw()
    for _, it in ipairs(self.items or {}) do
        if it.refresh then pcall(it.refresh, it) end
    end
    if not (frame and self.items) then return end
    -- The same rows again (the fold is kept: the open pop-out shows the same
    -- section's entries, brought up to date).
    layout(frame, rows, self.shown or self.items)
    local open = Menu.openSection
    if open and fly and fly:IsShown() then layout(fly, flyRows, open.sub) end
end

-- (0.35.608) "I also don't really think we should be allowing context menu opening during combat ... We
-- never want something to open accidentally in combat." No Flow menu opens in a fight (a right-click
-- on the arrow, a button, the meters, the tracker); after it, they do. -> false when it didn't open.
function Menu.CanOpen(inCombat) return not inCombat end
function Menu:Open(items)
    if not Menu.CanOpen(InCombatLockdown()) then
        Menu.refused = (Menu.refused or 0) + 1
        return false
    end
    -- Hidden Flow windows: "Show ..." at the end of every menu.
    local hidden = Menu.HiddenWindowItems()
    if #hidden > 0 then
        local all = {}
        for _, it in ipairs(items) do all[#all + 1] = it end
        all[#all + 1] = { sep = true }
        for _, it in ipairs(hidden) do all[#all + 1] = it end
        items = all
    end
    self.items = items              -- every entry, flat (tests read them)
    self.shown = Menu.Fold(items)   -- the rows on screen: later sections folded
    GameTooltip:Hide()
    if not frame then build() end
    Menu.HideSection()
    layout(frame, rows, self.shown)
    local scale = UIParent:GetEffectiveScale()
    local x, cy = GetCursorPosition()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 4, cy / scale - 4)
    catcher:Show()
    frame:Show()
end
-- (Tests) the rows of the menu and of its pop-out.
function Menu._Rows() return rows, flyRows end

-- "Route includes": one tick per kind of step (Nav.lua N.Kinds; Goals.lua
-- registers Flow's), all or none in one click, and under Professions whether
-- they ride on the route or on their own faint arrow. The ticks stay open so
-- you can set several.
function Menu.KindItems()
    local nav = ns.nav
    local items = { { title = true, text = "Route" } }   -- (0.35.632: was "Route includes")
    -- On a custom route (0.35.377): your lines stand in for the quest kinds
    -- (ticked and greyed: clear the custom route to leave it), and the other
    -- kinds are the custom route's own ticks (Focus.lua).
    local F = ns.focus
    local custom = F and F.KindsOn and F.KindsOn() or false
    if custom then
        local _, _, titles = F.Sets()
        items[#items + 1] = { text = F.Text(titles), custom = true, checked = true, disabled = true,
            tip = "Your custom route's quest lines are on the route in place of the quest kinds below. The other ticks are the errands done on the way; they're kept apart from your usual route's. To leave: Clear your custom route, at the top." }
    end
    for _, k in ipairs(nav.Kinds()) do
        local key, def = k.key, k.def
        if custom and F.Replaces(key) then
            items[#items + 1] = { text = def.label .. " (your custom route instead)", kind = key, disabled = true, checked = false,
                tip = "On a custom route the quest lines you picked are the quests on your route. Your usual tick here comes back when you clear it." }
        elseif key == "professions" then
            -- (0.35.632) Professions: a heading with its four ways under it, the same four as the
            -- profession arrow's own menu. It was a tick with three ways, and "On the minimap only" (in
            -- the small arrow's menu) unticked it: "it unchecks profession, so I don't think it'll show
            -- it at all." Every way shows them; choosing one turns Professions on.
            -- (0.35.635) And a tick again: "I should be able to completely turn them off ... if any of
            -- those 4 are selected, then it's on." Off: not on the route, the minimap or the map.
            items[#items + 1] = { text = def.label, tip = (def.tip or "") .. " Untick to turn profession steps off entirely: not on the route, the minimap or the map.",
                kind = key, stay = true, checked = nav:Includes(key),
                refresh = function(it) it.checked = nav:Includes(key) end,
                func = function() nav:SetKind(key, not nav:Includes(key)) end }
            for _, m in ipairs(nav.PROF_WAYS) do
                local function sub(it) it.checked = nav.ProfShow() == m.mode end
                local it = { text = m.text, radio = true, stay = true, minor = true, indent = true, tip = m.tip, profMode = m.mode,
                    func = function() nav:SetProfShow(m.mode) end, refresh = sub }
                sub(it)
                items[#items + 1] = it
            end
        else
            items[#items + 1] = { text = def.label, tip = def.tip, kind = key, stay = true,
                checked = nav:Includes(key),
                refresh = function(it) it.checked = nav:Includes(key) end,
                func = function() nav:SetKind(key, not nav:Includes(key)) end }
        end
    end
    items[#items + 1] = { rule = true }   -- (a line above Select all, 0.35.226)
    items[#items + 1] = { text = "Select all", stay = true, func = function() nav:SetAllKinds(true) end }
    items[#items + 1] = { text = "Clear all", stay = true, func = function() nav:SetAllKinds(false) end }
    return items
end

-- The Flow menu: the entries every Flow menu shares (the arrow, the Flow
-- Tracker, a step on the map, the Flow Router's Route button). One section
-- for each thing you'd come here to do, always in this order (0.35.182:
-- "it needs to be better organized, cleaner sections"):
--
--   Order                 how the route is sorted
--   Route includes        which kinds of steps are on it; unhide what you hid
--   Go to the nearest...  repair, vendor, flight master, inn, mailbox, bank
--   Waypoint              set one, follow someone, clear it
--   Dungeons              (when a run fits your level)
--   Party                 (in a group)
--   Steps                 how many the map and the Flow Tracker show
--   Arrow                 its look
--   Keys                  binding them, listing them
--   Extras                NPCs read aloud (text-to-speech)
--   Windows               Settings, Improvements, Profession plans, Banker, Meters, Buttons
--
-- Every entry is under a title (nothing loose at the bottom), and no entry
-- is in two places. A section with nothing in it is left out. The menu
-- folds each section into one row (Menu.Fold).
Menu.SECTIONS = { "Custom route", "Order", "Route", "Quests", "Nearest...", "Waypoint", "Dungeons", "Party",
                  "Zones", "Steps", "Windows" }

-- Flow's buttons (0.35.564: "all those options for the buttons should just move to the buttons"):
-- how many, where they go and docking are on every button's right-click now; here, the window.
function Menu.ButtonItems()
    return {
        { text = "Flow Buttons: how many, where, jobs, keys... (or right-click any button)", disabled = InCombatLockdown(),
          tip = "How many buttons (one does every job), where they go, which does which job, and each one's keys. Right-click any of Flow's buttons for how many and where they go. /flow jobs",
          func = function() if ns.buttonsView then ns.buttonsView:Open() end end },
    }
end

-- What left the menu for Flow Settings: each a group there, a small heading
-- and the same entries (a tick stays a tick, an action becomes a button).
function Menu.SettingsSections()
    local nav = ns.nav
    local function safe(fn, ...)
        if not fn then return {} end
        local ok, res = pcall(fn, ...)
        return (ok and type(res) == "table") and res or {}
    end
    local out = {}
    out[#out + 1] = { group = "travel.arrow", title = "Arrow", build = function()   -- (0.35.610: "it should just say arrow")
        local items = safe(nav.TravelMenuItems)
        for _, it in ipairs(safe(nav.ArrowMenuItems, nav)) do items[#items + 1] = it end
        return items
    end }
    -- (Hover-to-bind and "show keys bound to spells" are Flow Settings' own
    -- buttons with the keys; text-to-speech is its own tick under Bonus mode.
    -- 0.35.280: each was there twice.)
    return out
end

-- A section with nothing in it: one greyed row that says why (pure).
--   why: "no quest data" | "reading" | nil (just nothing to list)
-- What the game says about the quest add-ons (0.35.491: "something broke, it
-- says Questie's data isn't there, can we fix that?"). Questie itself hadn't
-- been loaded by the game that session, and nothing of Flow's said so: only
-- that its data was missing. Now the game's own word on each is read.
Menu.QUEST_ADDONS = { "Questie", "QuestieDB" }
-- One add-on as the game has it: { name, loaded, loadable, reason, enabled }.
function Menu.AddOnState(name)
    local CA = C_AddOns
    local st = { name = name }
    local isLoaded = (CA and CA.IsAddOnLoaded) or _G.IsAddOnLoaded
    local info = (CA and CA.GetAddOnInfo) or _G.GetAddOnInfo
    local enabled = (CA and CA.GetAddOnEnableState) or nil
    if isLoaded then
        local ok, a, b = pcall(isLoaded, name)
        st.loaded = ok and (b == true or (b == nil and a == true)) or false
    end
    if info then
        local ok, _, _, _, loadable, reason = pcall(info, name)
        if ok then st.loadable, st.reason = loadable and true or false, reason end
    end
    if enabled then
        local who = UnitName and UnitName("player") or nil
        local ok, n = pcall(enabled, name, who)
        if ok and type(n) == "number" then st.enabled = n > 0 end
    end
    return st
end
-- Pure: why there's no quest data, in a few words, from those states (the
-- first add-on that isn't loaded speaks). nil: all loaded.
function Menu.AddOnWhy(states)
    for _, st in ipairs(states or {}) do
        if not st.loaded then
            local r = tostring(st.reason or ""):upper()
            if r:find("MISSING") and not r:find("DEP") then return st.name .. " isn't installed" end
            if r:find("DISABLED") or st.enabled == false then return st.name .. " is switched off for this character (the AddOns list)" end
            if r:find("INTERFACE") then return "the game calls " .. st.name .. " out of date and won't load it" end
            if r:find("DEP") then return st.name .. " is missing an add-on it needs" end
            if r:find("CORRUPT") then return "the game can't read " .. st.name .. "'s files" end
            if r ~= "" then return "the game didn't load " .. st.name .. " (" .. r:lower() .. ")" end
            return "the game didn't load " .. st.name
        end
    end
    return nil
end
function Menu.QuestAddOnWhy()
    local states = {}
    for _, name in ipairs(Menu.QUEST_ADDONS) do
        local ok, st = pcall(Menu.AddOnState, name)
        if ok then states[#states + 1] = st end
    end
    return Menu.AddOnWhy(states), states
end
function Menu.EmptyText(title, why, detail)
    if why == "no quest data" and detail then return "No " .. title:lower() .. " to list: " .. detail end
    if why == "no quest data" then return "No " .. title:lower() .. " to list: Questie is loaded, but its quest data isn't ready" end
    if why == "reading" then return "Reading the quest data: " .. title:lower() .. " show in a moment" end
    return "No " .. title:lower() .. " to list right now"
end
function Menu.EmptyRow(title, why)
    local detail = why == "no quest data" and Menu.QuestAddOnWhy() or nil
    return { text = "|cff888888" .. Menu.EmptyText(title, why, detail) .. "|r", disabled = true,
             tip = "Flow reads dungeons and zones from Questie's quest data. /flow menusections says what each part of this menu found." }
end
function Menu.WhyEmpty()
    local src = ns.Get and ns:Get("questSource", "questie")
    local ok, there = pcall(function() return src ~= nil and src.available() end)
    if not (ok and there) then return "no quest data" end
    if ns.whereNext and ns.whereNext.scanning then return "reading" end
    return nil
end
-- For the diagnostics: what each section of the menu found.
function Menu.Lines()
    local nav = ns.nav
    local out = { "Flow: the Flow menu's sections:" }
    local function count(name, fn, ...)
        if not fn then out[#out + 1] = "  " .. name .. ": no such part" return end
        local ok, res = pcall(fn, ...)
        out[#out + 1] = string.format("  %s: %s", name, ok and (type(res) == "table" and (#res .. " row(s)") or tostring(res)) or ("FAILED: " .. tostring(res)))
    end
    count("Dungeons", ns.dungeons and ns.dungeons.MenuItems, ns.dungeons)
    count("Zones", nav and nav.ZoneMenuItems)
    out[#out + 1] = "  why one would be empty: " .. tostring(Menu.WhyEmpty() or "nothing wrong with the quest data")
    local why, states = Menu.QuestAddOnWhy()
    for _, st in ipairs(states or {}) do
        out[#out + 1] = string.format("  the game on %s: loaded %s, can be loaded %s, its reason %s, ticked for this character %s",
            st.name, tostring(st.loaded), tostring(st.loadable), tostring(st.reason), tostring(st.enabled))
    end
    out[#out + 1] = "  in words: " .. tostring(why or "both are loaded")
    local ok, items = pcall(Menu.RouteItemsRaw, Menu)
    local titles = {}
    for _, it in ipairs(ok and items or {}) do if it.title then titles[#titles + 1] = tostring(it.text) end end
    out[#out + 1] = "  in the menu now: " .. (ok and table.concat(titles, ", ") or ("FAILED: " .. tostring(items)))
    return out
end
ns.commands.menusections = function() for _, l in ipairs(Menu.Lines()) do print(l) end end

function Menu:RouteItemsRaw()
    local nav = ns.nav
    local sort = ns.xpValue:Mode()
    local items = {}
    -- A section: a line above it (not above the first), its title, its
    -- entries. One with no entries is left out.
    local function section(title, entries)
        if not entries or #entries == 0 then return end
        if #items > 0 then items[#items + 1] = { sep = true } end
        items[#items + 1] = { title = true, text = title }
        for _, it in ipairs(entries) do items[#items + 1] = it end
    end
    -- (One failing builder must not stop the menu opening: it's logged.)
    local function safe(fn, ...)
        if not fn then return {} end
        local ok, res = pcall(fn, ...)
        if ok and type(res) == "table" then return res end
        if not ok then ns:Log("menu", "a section failed: " .. tostring(res)) end
        return {}
    end

    -- Order (the default first).
    -- On a custom route: one click out of it, above everything else (0.35.358:
    -- "I just have to go down to it and hover it").
    if sort == "custom" then
        section("Custom route", {
            { text = "|cffff8080Clear your custom route|r (back to " .. (ns.xpValue:Base() == "xp" and "Most XP" or "Shortest path") .. ")",
              func = function() if ns.focus then ns.focus.ClearClick() else nav:ClearSelection() end end },
        })
    end
    local order = {
        { text = ns.theme:ModeText("distance", "Shortest path"), radio = true, checked = sort == "distance", func = function() ns.xpValue:SetMode("distance") end },
        { text = ns.theme:ModeText("xp", "Most XP first"), radio = true, checked = sort == "xp", func = function() ns.xpValue:SetMode("xp") end },
        -- On while you've picked the next step yourself (a ^ / Go here next);
        -- the two above put you back on an optimised route.
        -- (0.35.423: only shown while you're on one. Off it, the greyed row
        -- "Custom route (pick a step: its ^ or Go here next)" made the menu wide.)
    }
    if sort == "custom" then
        order[#order + 1] = { text = ns.theme:ModeText("custom", "Custom route"), radio = true, checked = true,
            func = function() ns.xpValue:SetMode("custom") end }
    end
    order[#order + 1] =
        -- (0.35.311: was "Finish the area you're in first", which stays in
        -- Flow Settings. The zones to finish are ticked under Zones below.)
        { text = "Finish selected zones", checked = nav.ZonesFirstOn(),
          tip = "On: the route does the zones ticked under Zones (below) first; quests already in your log in other zones come after them. Off: an unticked zone is left out of the route. Either way Flow never offers a quest to pick up in a zone you haven't ticked.",
          func = function() nav.SetZonesFirst(not nav.ZonesFirstOn()) end }
    section("Order", order)

    -- Route includes: the kinds of steps, the dungeon run on its own
    -- (Dungeons.lua, pull request 20), and the steps you hid.
    local includes = {}
    for i, it in ipairs(Menu.KindItems()) do
        if i > 1 then includes[#includes + 1] = it end   -- (its own title: the section's)
    end
    local D = ns.dungeons
    if D and D.RouteItem then
        local ok, it = pcall(D.RouteItem, D)
        if ok and it then includes[#includes + 1] = it end
    end
    -- The dungeon key above the Flow Tracker (Flow's dungeon suggestions): a
    -- tick here too, where you choose what the route has (0.35.226).
    if D and D.Suggest then
        includes[#includes + 1] = { text = "Dungeon key above the Flow Tracker (suggests runs)", stay = true, minor = true,
            checked = D:Suggest(),
            tip = "A gold key above your quest list when a dungeon run is worth doing at your level. Hover it for the run; click it to put the run's quests and its entrance on your route.",
            refresh = function(it) it.checked = D:Suggest() end,
            func = function() ns.db.nav.dungeonSuggest = not D:Suggest() end }
    end
    local nHidden = 0
    for _ in pairs(ns.db.nav.hidden or {}) do nHidden = nHidden + 1 end
    -- (0.35.495: "an option to follow paths, on by default ... I can toggle
    -- it off if it's causing problems." The same switch as in Flow Settings.)
    includes[#includes + 1] = { rule = true }
    includes[#includes + 1] = { text = "Follow paths I've walked", stay = true, minor = true, paths = true,
        checked = ns.db.nav.arrowPaths ~= false,
        tipLines = { "Follow paths I've walked", "On: where you've walked before, the arrow leads along that path (round a cliff, up a ramp, into a cave).",
            "Off: the arrow points straight at the step. Ways in and out of a city (a lift, a gate) are still used." },
        refresh = function(it) it.checked = ns.db.nav.arrowPaths ~= false end,
        func = function() ns.db.nav.arrowPaths = (ns.db.nav.arrowPaths == false) end }
    includes[#includes + 1] = { rule = true }   -- (and above Unhide all steps)
    includes[#includes + 1] = { text = string.format("Unhide all steps (%d)", nHidden), disabled = nHidden == 0,
        func = function() ns.commands.nav("unhide") end }
    section("Route", includes)
    -- How far above you a quest may be (0.35.379, QuestData.lua).
    -- (0.35.643: "Quests", was "Quest levels"; a grey heading inside says what its choices are.)
    local quests = { { text = "How far above you a quest may be", disabled = true, caption = true } }
    for _, it in ipairs(safe(ns.quests and ns.quests.AboveItems)) do quests[#quests + 1] = it end
    section("Quests", quests)

    -- One click sends the arrow to the nearest of these (your waypoint; the
    -- route carries on after).
    local function nearest(label, kind)
        return { text = label, func = function() if ns.services then ns.services:GoTo(kind) end end }
    end
    section("Nearest...", {
        nearest("Repair", "repair"), nearest("Vendor (sell)", "vendor"), nearest("Flight master", "flight"),
        nearest("Innkeeper", "inn"), nearest("Mailbox", "mail"), nearest("Bank", "bank"),   -- (0.35.594: "Bank": Banker is the Flow Banker window)
    })

    -- Your waypoint; in a group, follow a party member (the arrow keeps
    -- pointing at them) or drop your waypoint where they are.
    local following = ns.follow and ns.follow:Target()
    local way = { { text = "Set a waypoint (coordinates, or a party member's name)...",
        tipLines = { "Set a waypoint", "A spot of your own. The arrow goes there first; when you arrive, or clear it, the arrow goes back to your route.", "Your route isn't changed by it." },
        func = function() ns.waypoint:Prompt() end } }
    if ns.follow and ns.party and ns.party:InGroup() then
        for _, it in ipairs(safe(ns.follow.MenuItems, ns.follow)) do way[#way + 1] = it end
    end
    way[#way + 1] = { text = "On the map, show only my waypoint while one is set", stay = true, minor = true,
        checked = ns.db.nav.mapWaypointOnly ~= false,
        tip = "Only about what the world map draws: your route itself stays as it is. While you have a waypoint of your own, the map leaves out Flow's route, steps and areas and shows the waypoint alone. Clear the waypoint and they're back. Pointing at a step in the Flow Router or Flow Tracker still shows that step.",
        refresh = function(it) it.checked = ns.db.nav.mapWaypointOnly ~= false end,
        func = function()
            ns.db.nav.mapWaypointOnly = (ns.db.nav.mapWaypointOnly == false)
            if ns.mapOverlay and ns.mapOverlay.Redraw then pcall(ns.mapOverlay.Redraw, ns.mapOverlay) end
        end }
    way[#way + 1] = { text = following and ("Clear your waypoint (stop following " .. following .. ")") or "Clear your waypoint",
        disabled = ns.waypoint:Get() == nil and not following,
        func = function()
            if following then ns.follow:Stop() end
            if ns.waypoint:Get() then ns.waypoint:Clear(); ns:Print("waypoint cleared") end
        end }
    section("Waypoint", way)

    -- Dungeon runs worth doing at your level (Dungeons.lua; needs Questie).
    -- Its list brings its own line and title.
    if ns.dungeons then
        local list = safe(ns.dungeons.MenuItems, ns.dungeons)
        -- (0.35.490: never just gone. "Dungeons and zones seem to have disappeared
        -- from the menu": with nothing to list, a line says why.)
        if #list == 0 then list = { { sep = true }, { title = true, text = "Dungeons" }, Menu.EmptyRow("Dungeons", Menu.WhyEmpty()) } end
        if #list > 0 and not list[1].sep and #items > 0 then items[#items + 1] = { sep = true } end
        for _, it in ipairs(list) do items[#items + 1] = it end
    end

    -- In a group: your own route, the party route (one route for everyone's
    -- quests), or just one member's quests. Never switched for you.
    local P = ns.party
    if P and P:InGroup() then
        local party = {}
        local H = ns.partyHelp
        if H then for _, it in ipairs(safe(H.MenuItems, H)) do party[#party + 1] = it end end
        -- (A hand-made route someone shared with /flow party share.)
        if P:Active() then
            party[#party + 1] = { text = "Shared steps from " .. (P:Editor() or "the party"), radio = true, checked = P:Following(),
                func = function() P:SetFollowing(true) end }
            party[#party + 1] = { text = "Drop the shared steps", func = function() P:Leave() end }
        end
        section("Party", party)
    end

    -- Which steps the map and the Flow Tracker show (the Flow Router always
    -- lists them all): everything in this area, or your next N.
    local shown, area = nav:StopsShown(), nav:AreaMode()
    -- (The next step first: the default. 0.35.485: it and the old "All steps in
    -- this area" are one choice now, Nav.lua N.NEXT_LABEL.)
    local stops = {}
    for _, n in ipairs(nav.STOP_CHOICES) do
        stops[#stops + 1] = { text = nav:StopsShownLabel(n), radio = true, checked = (not area and shown == n) or (n == 1 and area),
            tip = n == 1 and nav.NEXT_TIP or nil,
            func = function() nav:SetStopsShown(n) end }
    end
    stops[#stops + 1] = { text = string.format("All steps (%d on the route now)", nav.plan and #nav.plan or 0),
        radio = true, checked = not area and shown == nil, func = function() nav:SetStopsShown(nil) end }

    -- Your questing zones: a tick a zone, yours first, then the zones with
    -- quests for your level (WhereNext.lua), each with its levels and, in its
    -- tooltip, what it holds and how it levels. You pick; Flow suggests.
    local zones = safe(nav.ZoneMenuItems)
    if #zones == 0 then zones = { Menu.EmptyRow("Zones", Menu.WhyEmpty()) } end
    -- (0.35.503) Under a rule: how many zones' marks the world map shows when zoomed out.
    if ns.mapOverlay and ns.mapOverlay.ZoneShownItems then
        local marks = safe(ns.mapOverlay.ZoneShownItems)
        if #marks > 0 then
            zones[#zones + 1] = { rule = true }
            for _, it in ipairs(marks) do zones[#zones + 1] = it end
        end
    end
    section("Zones", zones)

    section("Steps", stops)

    -- Flow's own windows. (The game's options page can't be opened in a fight.)
    -- (0.35.580: "get rid of the buttons menu item, and then under Flow windows, add a Flow
    -- Buttons ... and honestly, get rid of Flow on all those ... it should say improvements,
    -- professions, setup, banker, meters, and buttons." The section is Windows; Buttons is one of them.)
    local windows = {}
    local function window(label, open, noCombat)
        if open then windows[#windows + 1] = { text = label, disabled = noCombat and InCombatLockdown() or nil, func = open } end
    end
    window("Settings", ns.commands.settings, true)
    window("Improvements", ns.advisor and ns.advisor.TogglePanel and function() ns.advisor:TogglePanel() end)
    window("Profession plans", ns.commands.professions and function() ns.commands.professions("") end)
    -- (0.35.600: no "Setup": it opens Flow Settings too, at Suggested WoW settings. "I think they go to the same thing.")
    window("Banker", ns.banker and ns.banker.Toggle and function() ns.banker:Toggle() end)
    for _, it in ipairs(safe(ns.meters and ns.meters.MenuItems)) do windows[#windows + 1] = it end
    window("Buttons", ns.buttonsView and function() ns.buttonsView:Open() end, true)
    section("Windows", windows)
    return items
end

-- The route list, never failing: an error in one entry (like the waypoint
-- check in 0.35.53) used to stop the whole menu from opening, with nothing
-- on screen. Now it's logged (diagnostics: "[menu]") and said in chat, and
-- the menu still opens with what it can show.
function Menu:RouteItems()
    local ok, items = pcall(self.RouteItemsRaw, self)
    if ok and type(items) == "table" then return items end
    ns:Log("menu", "route items: " .. tostring(items))
    if not Menu.warned then
        Menu.warned = true
        ns:Print("|cffff6060a menu entry failed (logged for the diagnostics).|r")
    end
    return { { title = true, text = "Route" },
             { text = "(something went wrong here: it's logged)", disabled = true } }
end
