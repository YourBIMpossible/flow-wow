-- Flow Tracker: everything to do around you and your waypoint (objectives
-- with counts, turn-ins, quests to accept, trainers...; they drop off as you
-- finish them), or your next steps as on the map (right-click its title).
-- Click a step to open it (the quest, or the map at that step); right-click a
-- step for its menu (hide, route, order).
-- Changing the route itself is done on the world map (click a step there).
--
-- Open or fold it with its header. It and Questie's tracker are separate:
-- either, both or neither can be open (0.35.154; it used to fold one when the
-- other opened).

local _, ns = ...
local RT = {}
ns.routeTracker = RT

local ROWS = 10
local frame

local function questieTracker()
    if not QuestieLoader then return nil end
    local ok, t = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieTracker")
    if ok and t and type(t.Collapse) == "function" then return t end
end

local function db() return ns.db.tracker end
-- (0.35.586) Where "Nearby: Peacebloom x3" goes: above your top step (unless you turn it off) or under the steps.
function RT.NearbyAbove() return not (ns.db and ns.db.tracker and ns.db.tracker.nearbyBelow == true) end
-- Pure: how far the steps move down for it. shown: the line is there; above: it goes above them.
-- (0.35.649: and a little room above it: "a little buffer or padding above the herbalism or professions thing ...
-- It just like is touching".)
RT.NEARBY_PAD = 4
function RT.NearbyTop(shown, above) return (shown and above) and (17 + RT.NEARBY_PAD) or 0 end
-- (0.35.632) Pure: the words for the next profession step, or nil. choice: Nav's N.profChoice.
function RT.ProfLine(choice)
    local g = choice and choice.goal
    if not g then return nil end
    local c = ns.theme and ns.theme.profSide or { 0.71, 0.55, 1 }
    return string.format("|cff%02x%02x%02x%s, %d yd|r", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255),
        tostring(g.text or g.title or "Profession step"), math.floor((choice.d or 0) + 0.5))
end

-- Questie's own tracker on or off (Flow Settings: "Show Questie's tracker").
-- Flips Questie's own setting the way its tracker toggle does: no reload,
-- your tracked quests kept, and Questie's options show the same. (Questie's
-- Disable() would reload and clear your tracked quests.) Hidden, the Flow
-- Tracker undocks to its own spot. nil: Questie isn't loaded.
function RT.QuestieTrackerShown()
    local p = Questie and Questie.db and Questie.db.profile
    if not p then return nil end
    return p.trackerEnabled ~= false
end
function RT.SetQuestieTracker(show)
    local p = Questie and Questie.db and Questie.db.profile
    local t = questieTracker()
    if not (p and t) then ns:Print("Questie isn't loaded.") return false end
    p.trackerEnabled = show and true or false
    if type(t.Update) == "function" then pcall(t.Update, t) end
    if show and not t.started then
        ns:Print("Questie's tracker comes back at your next /reload (it was off when the game started).")
    end
    RT:Refresh()
    if not show and RT.GameTrackerWanted() and RT._gameTracker() then
        ns:Print("With Questie's tracker off, WoW's own quest tracker comes back at your next /reload. To hide that too: "
            .. "untick \"Show WoW's quest tracker\" (the Flow Tracker's right-click menu, or Flow Settings).")
    end
    return true
end

-- WoW's own quest tracker (the list of tracked quests under the minimap),
-- shown or hidden: "Show WoW's quest tracker" in Flow Settings and in this
-- tracker's menu (0.35.170). Questie hides it while Questie's own tracker is
-- on; with Questie's off (above) the game's comes back at the next /reload,
-- over the Flow Tracker, which is what this is for.
--   nil (never chosen) or true: Flow leaves it to the game.
--   false: Flow hides it, and again each time the game shows it. In a fight
--          Flow waits until the fight is over (the frame can be protected).
local function gameTracker()
    return _G.ObjectiveTrackerFrame or _G.QuestWatchFrame or _G.WatchFrame
end
RT._gameTracker = gameTracker
function RT.GameTrackerWanted() return db().gameTracker ~= false end

-- Pure: what to do with it now. want: your setting; shown: it's showing;
-- combat: a fight is on. "hide", "wait" (until the fight is over) or nil.
function RT.GameTrackerStep(want, shown, combat)
    if want ~= false or not shown then return nil end
    return combat and "wait" or "hide"
end

local gtHooked, gtAfterFight = {}, nil
-- Each time the game's own tracker comes up, a line for the log (the first
-- few a session) with everything that decides what Flow does about it, so a
-- report of "the WoW tracker keeps popping up" can be traced: your setting,
-- a fight or not, a dungeon or not, Questie's tracker, the frame's kind.
RT.gameShows = 0
function RT.GameTrackerLine(setting, combat, instance, questie, protected, name)
    return string.format("the game's quest tracker (%s) came up: your setting %s, %s, %s, Questie's tracker %s, %s", tostring(name or "?"),
        setting == false and "hide it" or "leave it to the game", combat and "in a fight" or "no fight",
        instance and ("in " .. tostring(instance)) or "not in an instance",
        questie == nil and "not loaded" or (questie and "on" or "off"), protected and "a protected frame" or "not protected")
end
function RT.NoteGameTracker(f)
    RT.gameShows = RT.gameShows + 1
    if RT.gameShows > 6 then return end
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    ns:Log("tracker", RT.GameTrackerLine(db().gameTracker, InCombatLockdown() and true or false, inside and kind or nil,
        RT.QuestieTrackerShown(), f.IsProtected and f:IsProtected() and true or false, f.GetName and f:GetName()))
end
function RT.ApplyGameTracker(f)
    f = f or gameTracker()
    if not f then return nil end
    local step = RT.GameTrackerStep(db().gameTracker, f:IsShown() and true or false, InCombatLockdown() and true or false)
    if step == "wait" then
        -- In a fight it can't be hidden (a protected frame), but it can be made
        -- see-through, which the game allows: "while I was running Ragefire
        -- Chasm it was showing me the WoW quest tracker periodically ... super
        -- annoying in a group" (0.35.217: it showed at every quest update in a
        -- fight and stayed until the fight was over).
        gtAfterFight = "hide"
        if f.SetAlpha then pcall(f.SetAlpha, f, 0) end
    elseif step == "hide" then
        f:Hide()
        if f.SetAlpha then pcall(f.SetAlpha, f, 1) end   -- (ready for when you want it back)
    end
    return step
end
-- Hidden stays hidden: each time the game shows it again, it's hidden again.
local function hookGameTracker(f)
    if not f or gtHooked[f] or not f.HookScript then return end
    gtHooked[f] = true
    f:HookScript("OnShow", function(self)
        pcall(RT.NoteGameTracker, self)
        RT.ApplyGameTracker(self)
    end)
end
function RT.SetGameTracker(show)
    db().gameTracker = show and true or false
    local f = gameTracker()
    if not f then ns:Print("Flow doesn't know this client's own quest tracker.") return false end
    hookGameTracker(f)
    if not show then
        RT.ApplyGameTracker(f)
    elseif InCombatLockdown() then
        gtAfterFight = "show"
    else
        if f.SetAlpha then pcall(f.SetAlpha, f, 1) end
        f:Show()   -- back to the game (and to Questie, which hides it while its own tracker is on)
    end
    return true
end
ns:On("PLAYER_REGEN_ENABLED", function()
    local what = gtAfterFight
    gtAfterFight = nil
    local f = what and gameTracker()
    if not f then return end
    if what == "show" then
        if f.SetAlpha then pcall(f.SetAlpha, f, 1) end
        if db().gameTracker ~= false then f:Show() end
    else
        RT.ApplyGameTracker(f)
        if f.SetAlpha and not f:IsShown() then pcall(f.SetAlpha, f, 1) end
    end
end)
-- At login: hidden if that's your setting (now, and once more a little later
-- for a tracker the game builds late).
ns:On("PLAYER_ENTERING_WORLD", function()
    -- (Watched whatever your setting, for the log; hidden only if you chose that.)
    local function hide()
        local f = gameTracker()
        hookGameTracker(f)
        RT.ApplyGameTracker(f)
    end
    hide()
    C_Timer.After(3, hide)
end)

-- Open ("flow") or fold ("none") the Flow Tracker. Questie's tracker is left
-- as it is: each is opened and folded by its own header.
function RT:Open(which)
    db().open = (which == "flow") and "flow" or "none"
    self:Refresh()
end

-- "All steps in this area" (Steps on the map; off unless chosen): the
-- tracker lists every step around you and your waypoint, like the map; else
-- your next N steps. One setting for both (Nav.lua N:AreaMode).
function RT.Here() return ns.nav:AreaMode() end
RT._Frame = function() return frame end   -- (tests)
function RT:SetHere(on) ns.nav:SetArea(on) end

-- Right-click on the title: the tracker's own options, then the route's
-- (Steps on the map among them).
function RT.MenuItems()
    local items = {
        { title = true, text = "Flow Tracker" },
        { text = "Open", checked = db().open == "flow",
          func = function() RT:Open(db().open == "flow" and "none" or "flow") end },
    }
    if questieTracker() then
        items[#items + 1] = { text = "Docked under Questie's tracker", checked = db().dock ~= false,
            func = function() ns.commands.tracker(db().dock ~= false and "undock" or "dock") end }
        items[#items + 1] = { text = "Show Questie's tracker", checked = RT.QuestieTrackerShown() ~= false,
            func = function() RT.SetQuestieTracker(RT.QuestieTrackerShown() == false) end }
    end
    if gameTracker() then
        items[#items + 1] = { text = "Show WoW's quest tracker", checked = RT.GameTrackerWanted(),
            func = function() RT.SetGameTracker(not RT.GameTrackerWanted()) end }
    end
    -- (0.35.609) Every Flow setting about the tracker, here too.
    if ns.settings and ns.settings.WindowItems then
        local okW, rows = pcall(ns.settings.WindowItems, ns.settings, "tracker", "")
        for i, it in ipairs(okW and rows or {}) do if i > 1 then items[#items + 1] = it end end
    end
    items[#items + 1] = { text = "Hide the Flow Tracker (/flow tracker on)", func = function() ns.commands.tracker("off") end }
    items[#items + 1] = { sep = true }
    for _, it in ipairs(ns.menu:RouteItems()) do items[#items + 1] = it end
    return items
end

local function build()
    local f = CreateFrame("Frame", "FlowTracker", UIParent)
    f:SetWidth(260)
    f:SetFrameStrata("MEDIUM")
    local p = db().point
    if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -230) end
    -- Always hang from the top-left corner, so collapsing shrinks it up into
    -- the header instead of towards its middle. (Older saves used other anchors.)
    -- (0.35.547: its top-left corner kept from the nearest edge or the middle, not the
    -- bottom-left corner: on a smaller screen it was pushed into the top-right corner.
    -- ScreenChange.lua.)
    local function pinTop()
        if f.docked then return end
        local point = ns.PinToScreen(f, "TOPLEFT")
        if not point then return end
        db().point = point
        if ns.screenChange then ns.screenChange.AfterDrag(f) end
    end
    f.pinTop = pinTop
    if ns.Placed then
        ns.Placed(f, function()
            local q = db().point
            if f.docked or not q then return end
            f:ClearAllPoints()
            f:SetPoint(q[1], UIParent, q[2], q[3], q[4])
        end)
    end
    if not p or p[1] ~= "TOPLEFT" then C_Timer.After(0, pinTop) end
    local o = ns.theme.arrow

    -- Header: Flow's title bar (Theme.lua), the same on every Flow panel.
    local h = ns.theme:TitleBar(f, nil, "Interface\\Icons\\INV_Misc_Map_01", "Button")
    -- Shown in place of the map icon while the route is being redone: the
    -- game's own loading spinner if this client has it, else a turning arrow.
    local okS, spinner = pcall(CreateFrame, "Frame", nil, h, "LoadingSpinnerTemplate")
    if okS and spinner then
        spinner:SetSize(20, 20); spinner:SetPoint("CENTER", h.icon)
        local anim = spinner.Anim or spinner.AnimFrame
        h.spin = { Show = function() spinner:Show(); if anim and anim.Play then anim:Play() end end,
                   Hide = function() spinner:Hide(); if anim and anim.Stop then anim:Stop() end end }
        spinner:Hide()
    else
        local t = h:CreateTexture(nil, "OVERLAY")
        t:SetSize(16, 16); t:SetPoint("CENTER", h.icon)
        t:SetTexture("Interface\\Minimap\\MinimapArrow")
        t:SetVertexColor(o[1], o[2], o[3], 1)
        local ag = t:CreateAnimationGroup(); ag:SetLooping("REPEAT")
        local r = ag:CreateAnimation("Rotation"); r:SetDegrees(-360); r:SetDuration(1)
        h.spin = { Show = function() t:Show(); ag:Play() end, Hide = function() ag:Stop(); t:Hide() end }
        t:Hide()
    end
    h.pm = h:CreateTexture(nil, "ARTWORK")
    h.pm:SetSize(16, 16); h.pm:SetPoint("RIGHT", -6, 0)
    -- The locked steps: a lock and their number, beside the +/- button, in a
    -- line of their own. (As the tail of the title they were the first thing
    -- cut off: "9 blocked" showed as "9...", and a cut through the lock's
    -- picture code as "|...".)
    h.locked = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    h.locked:SetPoint("RIGHT", h.pm, "LEFT", -4, 0)
    -- The title ("Flow Tracker  3 here, 30 steps") stops short of them:
    -- it's cut off with "..." rather than drawn over them.
    h.text:SetPoint("RIGHT", h.locked, "LEFT", -4, 0)
    h.text:SetJustifyH("LEFT")
    h.text:SetWordWrap(false)
    -- Left-click: open or fold it. Right-click: its menu.
    h:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    h:SetScript("OnClick", function(_, button)
        if button == "RightButton" then ns.menu:Open(RT.MenuItems()) return end
        RT:Open(db().open == "flow" and "none" or "flow")
    end)
    h:SetScript("OnEnter", function(self)
        ns.Tip(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Flow Tracker", 1, 1, 1)
        GameTooltip:AddLine("Click: open or fold it. Right-click: its menu. Ctrl-drag: move it.", 0.8, 0.8, 0.8, true)
        local locked = ns.nav and ns.nav.blockedGoals and #ns.nav.blockedGoals or 0
        if locked > 0 then
            GameTooltip:AddLine(string.format("The lock: %d step%s held back for now (no money for it yet, no known place...). The Flow Router lists them with the reason.",
                locked, locked == 1 and " is" or "s are"), 1, 0.45, 0.45, true)
        end
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    h:RegisterForDrag("LeftButton")  -- Ctrl-drag the header to move the tracker
    -- Ctrl-drag the header to move it. Docked under Questie's tracker, the
    -- drag undocks it; drop it just under Questie's tracker to dock again.
    h:SetScript("OnDragStart", function()
        if not ns.MoveKeyDown() or InCombatLockdown() then return end   -- (0.35.608: never moved in a fight)
        if f.docked then
            local l, tp = f:GetLeft(), f:GetTop()
            db().dock = false
            f.docked = false
            if l and tp then
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, tp)
            end
        end
        f:StartMoving()
    end)
    h:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        f.pinTop()
        local q = _G.Questie_BaseFrame
        if q and q:IsShown() and q:GetLeft() and f:GetLeft()
            and math.abs(f:GetLeft() - q:GetLeft()) < 40 and math.abs(f:GetTop() - q:GetBottom()) < 40 then
            db().dock = true
            ns:Print("Flow Tracker docked under Questie's tracker again.")
            RT:Refresh()
        end
    end)
    f:SetMovable(true); f:SetClampedToScreen(true)
    f.header = h

    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, 0)
    f.body:SetPoint("TOPRIGHT", h, "BOTTOMRIGHT", 0, 0)
    f.body.bg = f.body:CreateTexture(nil, "BACKGROUND"); f.body.bg:SetAllPoints()
    f.body.bg:SetColorTexture(0, 0, 0, 0.45)
    -- A faint rail down the left edge with a small down chevron at the end:
    -- the steps run top to bottom, 1 then 2 then 3.
    f.body.rail = f.body:CreateTexture(nil, "BORDER")
    f.body.rail:SetWidth(1)
    f.body.rail:SetPoint("TOPLEFT", 3, -6)
    f.body.rail:SetColorTexture(1, 1, 1, 0.14)
    f.body.chev = { f.body:CreateLine(nil, "BORDER"), f.body:CreateLine(nil, "BORDER") }
    for _, l in ipairs(f.body.chev) do l:SetThickness(1); l:SetColorTexture(1, 1, 1, 0.22) end
    f.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f.body)
        r:SetHeight(16)
        r:SetPoint("TOPLEFT", 8, -4 - (i - 1) * 17)
        r:SetPoint("TOPRIGHT", -6, -4 - (i - 1) * 17)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.open = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.open:SetPoint("RIGHT", 0, 0)
        r.open:SetText("open")
        r.open:Hide()
        r.text:SetPoint("LEFT"); r.text:SetPoint("RIGHT", r.open, "LEFT", -4, 0)
        r.text:SetHeight(16); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 1, 1, 0.08)
        r:SetScript("OnClick", function(self, button)
            if not self.goal then return end
            -- Its area lights up on the minimap (hover colour), next to the current step's.
            if ns.minimapPin and ns.minimapPin.SetHover then pcall(ns.minimapPin.SetHover, ns.minimapPin, self.goal) end
            if ns.mapOverlay and ns.mapOverlay.Hover then ns.mapOverlay.Hover(self.key) end   -- (and on the map, when it's open)
            local g = self.goal
            if button == "RightButton" then
                local items = {
                    { title = true, text = g.text or g.title or "This step" },
                    { text = "Open it", func = function() ns.nav:OpenStop(g, self) end },
                    { text = "Point the arrow here (your waypoint)", func = function() if ns.mapOverlay then ns.mapOverlay.PointHere(g) end end },
                    -- (A step across the sea can't be walked to, but its zeppelin or boat can: Crossings.lua.)
                    { text = "Add to custom route (its quest line; go here next)",
                      disabled = self.blocked ~= nil and not (ns.crossings and ns.crossings.CanLead(g)),
                      func = function()
                          if ns.crossings and ns.crossings.CanLead(g) then ns.crossings.Lead(g) else ns.nav:Select(g.key) end
                      end },
                    { text = "Hide this step", func = function() ns.nav:Hide(g.key) end },
                }
                for _, it in ipairs(ns.focus and ns.focus.MenuItems(g) or {}) do items[#items + 1] = it end
                items[#items + 1] = { sep = true }
                for _, it in ipairs(ns.menu:RouteItems()) do items[#items + 1] = it end
                ns.menu:Open(items)
            elseif self.blocked then
                ns:Print((g.text or "that step") .. ": " .. (self.blocked.blockedBy or "blocked"))
            else
                ns.nav:OpenStop(g, self)
            end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.goal then return end
            -- Its area lights up on the minimap (hover colour), next to the current step's.
            if ns.minimapPin and ns.minimapPin.SetHover then pcall(ns.minimapPin.SetHover, ns.minimapPin, self.goal) end
            if ns.mapOverlay and ns.mapOverlay.Hover then ns.mapOverlay.Hover(self.key) end   -- (and on the map, when it's open)
            ns.Tip(self, "ANCHOR_LEFT")
            -- Clickable rows say so: hand cursor and an "open" hint.
            if not self.blocked then self.open:Show(); ns.nav:ClickCursor(true) end
            ns.nav:FillTooltip(GameTooltip, self.goal, self.blocked
                and "Joins the route by itself once that's sorted. Right-click: menu."
                or "Click: open it. Right-click: menu. (Change the route on the world map.)")
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(self)
            GameTooltip:Hide(); self.open:Hide(); ns.nav:ClickCursor(false)
            if ns.minimapPin and ns.minimapPin.SetHover then pcall(ns.minimapPin.SetHover, ns.minimapPin, nil) end
            if ns.mapOverlay and ns.mapOverlay.Hover then ns.mapOverlay.Hover(nil) end
        end)
        f.rows[i] = r
    end
    -- Under the steps: ore and herbs you can gather around you and your next
    -- step (Crafting/Nearby.lua). Not a step, just "while you're here".
    local nb = CreateFrame("Button", nil, f.body)
    nb:SetHeight(16)
    nb.text = nb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    nb.text:SetAllPoints(); nb.text:SetJustifyH("LEFT"); nb.text:SetWordWrap(false)
    nb:SetScript("OnEnter", function(self)
        ns.Tip(self, "ANCHOR_LEFT")
        local d = self.drop
        if d then
            GameTooltip:AddLine("Quest drop around here")
            GameTooltip:AddLine(string.format("%s, from %s, starts the quest %s. Kill them and loot it; their nameplates show a yellow !.",
                d.item, d.mob or "mobs here", d.quest or "?"), 1, 1, 1, true)
            GameTooltip:AddLine(" ")
        end
        local pc = self.prof
        if pc and pc.goal then
            GameTooltip:AddLine("Your next profession step")
            GameTooltip:AddLine(string.format("%s, %d yd. Off the route (Professions: on the minimap only): the minimap points to it.", tostring(pc.goal.text or pc.goal.key), math.floor((pc.d or 0) + 0.5)), 1, 1, 1, true)
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine("Your professions, while you're here")
        for _, e in ipairs(self.counts or {}) do
            GameTooltip:AddDoubleLine(string.format("|T%s:14:14|t %s", ns.nearby.ICON[e.prof] or "", e.name),
                string.format("%d spot(s)%s", e.n, e.skillUp and ", raises your skill" or ""), 1, 1, 1, 0.8, 0.8, 0.8)
        end
        GameTooltip:AddLine("Where they spawn within " .. ns.nearby.RADIUS .. " yd of you and your next step: the tan (ore) and green (herb) clouds on the minimap. Not a step of its own.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    nb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    nb:Hide()
    f.nearby = nb
    -- "Finishing Elwynn Forest first": the route stays in this zone until its
    -- quests are done (Nav.lua N.AreaSplit).
    f.zone = f.body:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.zone:SetJustifyH("LEFT")
    f.zone:Hide()
    return f
end

-- Docked under Questie's tracker (default when Questie is there): one
-- column. Flow's header hangs from the bottom of Questie's tracker and its
-- list opens downward; only one of the two is open at a time (or neither).
-- Move Questie's tracker and Flow's follows; when Questie's opens, Flow's
-- header moves down with it.
-- /flow tracker undock puts it back where you dragged it.
local function questieFrame()
    if db().dock == false then return nil end
    local q = _G.Questie_BaseFrame
    if q and q:IsShown() and q:GetWidth() > 50 then return q end
end

local function layout(q)
    local docked = q ~= nil
    if frame.docked ~= docked then
        frame.docked = docked
        frame:ClearAllPoints()
        if not docked then
            local p = db().point
            if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
            else frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -230) end
        end
    end
    if docked then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", q, "BOTTOMLEFT", 0, -2)
        frame:SetWidth(math.max(220, math.min(360, q:GetWidth())))
    else
        frame:SetWidth(260)
    end
end

RT.ITEM_ROOM = 18   -- room at a row's right end for its quest item

-- The header's words: its title, and (a text of their own, at the right) the
-- locked steps as a lock and a number. "9 blocked" didn't fit beside "1 here,
-- 29 steps" and was cut to "9..." (0.35.186); as the title's tail the lock
-- was still the first thing cut, through its picture code, while the route
-- was being worked out: "|..." (0.35.189). The header's tooltip says what
-- the lock means.
--   count: "1 here, 29 steps"; busy: the route is being worked out; nBlocked: locked steps
-- -> title, locked ("" when nothing is locked)
RT.LOCK = "Interface\\Buttons\\LockButton-Locked-Up"
function RT.Title(count, busy, nBlocked)
    return string.format("Flow Tracker  |cff888888%s|r", busy and "updating route..." or tostring(count or "")),
        (nBlocked or 0) > 0 and string.format("|T%s:12:12|t|cffff7070%d|r", RT.LOCK, nBlocked) or ""
end
function RT:Refresh()
    if not frame then return end
    -- (New to Flow: it comes in a little after the arrow, Reveal.lua.)
    local enabled = ns.db.tracker.enabled ~= false and not (ns.reveal and not ns.reveal:Shown("tracker"))
    frame:SetShown(enabled)
    if not enabled then
        -- (The quest items laid over its rows go with it: QuestItems.lua.)
        if ns.questItems then pcall(ns.questItems.Layout, ns.questItems, frame.rows, false) end
        return
    end
    layout(questieFrame())
    local open = db().open == "flow"
    local plan = ns.nav and ns.nav.plan or {}
    local h = frame.header
    local nBlocked = ns.nav and ns.nav.blockedGoals and #ns.nav.blockedGoals or 0
    local busy = ns.nav and ns.nav.Busy and ns.nav.Busy()
    local count = (RT.Here() and #plan > 0)
        and string.format("%d here, %d steps", #ns.nav.HereStops(plan, ns.nav:PlayerPos()), #plan) or (#plan .. " steps")
    local title, lockedText = RT.Title(count, busy, nBlocked)
    h.text:SetText(title)
    h.locked:SetText(lockedText)
    if busy ~= h.spinning then
        h.spinning = busy
        h.icon:SetShown(not busy)
        if busy then h.spin.Show() else h.spin.Hide() end
    end
    h.pm:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
    frame.body:SetShown(open)
    local shown = 0
    if open then
        local labels = ns.nav:PlanLabels(plan)
        local blocked = ns.nav.blockedGoals or {}
        -- Which steps: everything to do here (the next step and the steps
        -- around you or it; they drop off as you finish them), or your next
        -- N as on the map, blocked ones after the route.
        local here = RT.Here()
        local idx = here and ns.nav.HereStops(plan, ns.nav:PlayerPos()) or {}
        if not here then
            -- (0.35.431: the whole group your next step leads, however few steps you asked for.)
            local want = ns.nav:StopsShown()
            if want and ns.areas then want = math.max(want, ns.areas.Lead(plan)) end
            for i = 1, math.min(#plan, want or ROWS) do idx[i] = i end
        end
        local nRows = here and ROWS or math.min(ROWS, math.max(ns.nav:StopsShown() or ROWS, ns.areas and ns.areas.Lead(plan) or 1))
        local nPlan = math.min(#idx, nRows)
        for i = 1, ROWS do
            local r = frame.rows[i]
            local pi = (i <= nPlan) and idx[i] or nil
            local s = pi and plan[pi] or nil
            local bl = (not s and not here and i <= nRows) and blocked[i - nPlan] or nil
            if s then
                -- (row colour comes from FormatStop)
                r.key, r.goal, r.blocked = s.goal.key, s.goal, nil
                r.text:SetText(ns.nav:FormatStop(pi, s.goal, labels[pi]))
                r:Show()
                shown = i
            elseif bl then
                r.key, r.goal, r.blocked = bl.key, bl, bl
                local text, why = ns.nav:FormatBlocked(bl)
                r.text:SetText(text .. "  " .. why)
                r:Show()
                shown = i
            else
                r:Hide()
            end
        end
        if shown == 0 then
            frame.rows[1].key, frame.rows[1].goal, frame.rows[1].blocked = nil, nil, nil
            frame.rows[1].text:SetText("|cff888888Nothing on your route right now.|r")
            frame.rows[1]:Show()
            shown = 1
        end
    end
    -- The quest's own item at the right end of its row, clickable
    -- (QuestItems.lua): the row's text makes room for it.
    local items = {}
    if ns.questItems then
        local okI, res = pcall(ns.questItems.Layout, ns.questItems, frame.rows, open)
        if okI and type(res) == "table" then items = res end
    end
    for i = 1, ROWS do frame.rows[i].open:SetPoint("RIGHT", items[i] and -(RT.ITEM_ROOM) or 0, 0) end
    -- "Nearby: Iron Deposit x3 +skill" under the steps (not part of the rail).
    local line, counts, drop
    if open and ns.nearby then line, counts, drop = ns.nearby.Now() end
    -- (0.35.632) On the minimap only, the next profession step leads the line: "It should still be at
    -- the top, just above my next step."
    local NV = ns.nav
    local profChoice = open and NV and NV.ProfMode and NV.ProfMode() == "minimap" and NV.profChoice or nil
    local profText = RT.ProfLine(profChoice)
    if profText then line = line and (profText .. "  |cff888888-|r  " .. line) or profText end
    local nb = frame.nearby
    -- (0.35.586) Above your top step by default: "they're kind of like secondary objectives ... maybe they
    -- show above the top focused item. We're not going to point you to them, but ... you should go to them
    -- when it's convenient." The steps move down a line for it.
    local top = RT.NearbyTop(line ~= nil, RT.NearbyAbove())
    if frame.rowTop ~= top then
        frame.rowTop = top
        for i = 1, ROWS do
            local r = frame.rows[i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, -4 - top - (i - 1) * 17)
            r:SetPoint("TOPRIGHT", -6, -4 - top - (i - 1) * 17)
        end
        frame.body.rail:ClearAllPoints()
        frame.body.rail:SetPoint("TOPLEFT", 3, -6 - top)
    end
    if line then
        nb.text:SetText(line)
        nb.counts, nb.drop = counts, drop
        nb.prof = profText and profChoice or nil
        nb:ClearAllPoints()
        local y = top > 0 and (-4 - RT.NEARBY_PAD) or (-4 - shown * 17)
        nb:SetPoint("TOPLEFT", 8, y)
        nb:SetPoint("TOPRIGHT", -6, y)
        nb:Show()
    else
        nb:Hide()
    end
    local extra = line and (17 + (top > 0 and RT.NEARBY_PAD or 0)) or 0   -- (0.35.649: the room above it too)
    local note = open and ns.nav and ns.nav.zoneNote
    if note then
        frame.zone:SetText(note .. ", then the next zone")
        frame.zone:ClearAllPoints()
        frame.zone:SetPoint("TOPLEFT", 8, -4 - shown * 17 - extra)   -- (above or under: the same height in all)
        frame.zone:SetPoint("TOPRIGHT", -6, -4 - shown * 17 - extra)
        frame.zone:Show()
        extra = extra + 15
    else
        frame.zone:Hide()
    end
    frame.body:SetHeight(8 + shown * 17 + extra)
    -- The order rail: as long as the list, chevron at the bottom (only with 2+ steps).
    local railLen = math.max(0, shown * 17 - 6)
    local rail = frame.body.rail
    rail:SetHeight(math.max(1, railLen))
    rail:SetShown(shown > 1)
    for k, l in ipairs(frame.body.chev) do
        l:SetStartPoint("TOPLEFT", frame.body, 3 + (k == 1 and -2.5 or 2.5), -6 - top - railLen + 3)
        l:SetEndPoint("TOPLEFT", frame.body, 3.5, -6 - top - railLen)
        l:SetShown(shown > 1)
    end
    frame:SetHeight(24 + (open and (8 + shown * 17 + extra) or 0))
end

ns:OnLoad(function(saved)
    saved.tracker = saved.tracker or {}
end)

ns:On("PLAYER_ENTERING_WORLD", function()
    C_Timer.After(4, function()
        frame = frame or build()
        -- First run (or Questie added later): Flow open (Questie's left as it is).
        if not db().init then
            db().init = true
            RT:Open("flow")
        elseif questieTracker() and not db().questieSeen then
            RT:Open("flow")
        end
        -- 0.35.108: the tracker became "everything here", open by default:
        -- once, open it with that on (the menu changes either back).
        if not db().hereInit then
            db().hereInit = true
            RT:Open("flow")
        end
        if questieTracker() then db().questieSeen = true end
        RT:Refresh()
        -- Follow the route as it changes.
        local acc, lastVersion = 0, -1
        frame:SetScript("OnUpdate", function(_, dt)
            acc = acc + dt
            if acc < ((ns.Lite and ns.Lite()) and 2 or 0.5) then return end   -- lite: every 2 s
            acc = 0
            if ns.nav and ns.nav.planVersion ~= lastVersion then lastVersion = ns.nav.planVersion end
            RT:Refresh()
        end)
    end)
end)

ns.commands.tracker = function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then
        ns.db.tracker.enabled = (arg == "on")
        RT:Refresh()
        ns:Print("Flow Tracker " .. arg)
    elseif arg == "dock" or arg == "undock" then
        db().dock = (arg == "dock")
        RT:Refresh()
        ns:Print(arg == "dock" and "Flow Tracker docked under Questie's tracker." or "Flow Tracker undocked (Ctrl-drag its header to move it).")
    elseif arg == "flow" or arg == "fold" then
        RT:Open(arg == "flow" and "flow" or "none")
    elseif arg == "here" or arg == "next" then
        RT:SetHere(arg == "here")
        ns:Print("steps on the map and in the Flow Tracker: " .. ns.nav:StopsShownLabel())
    else
        ns:Print("/flow tracker on|off|flow|fold|dock|undock|here|next")
    end
end

ns:Register("help", "tracker", { order = 42, title = "Flow Tracker", lines = {
    "Everything to do around you and your waypoint (or your next steps: right-click its title), docked under Questie's tracker. Either or both can be open.",
    "Click a step to open it (quest log or map); right-click a step or the title for a menu. Change the route on the world map.",
    "Ctrl-drag its header to move it (undocks); drop it under Questie's tracker to dock again. /flow tracker on|off|flow|fold|dock|undock|here|next",
} })

-- Timed for /flow perf.
RT.Refresh = ns.perf.Wrap("Flow Tracker", RT.Refresh)

-- A Flow window you can switch off (its menu, /flow tracker off): the menus offer it back (Menu.lua).
ns:Register("window", "tracker", { name = "Flow Tracker", order = 20,
    hidden = function() return ns.db.tracker.enabled == false end,
    show = function() ns.commands.tracker("on") end,
    hide = function() ns.commands.tracker("off") end })

-- Flow Settings, "Windows and buttons": the other quest trackers, shown or not
-- (the Flow Tracker lists your quests, so both can go).
if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "general.windows",
        label = "Show Questie's tracker",
        note = "(off: the Flow Tracker lists your quests)",
        tip = "Off turns off Questie's own quest tracker, the list Flow's tracker docks under, using Questie's own "
            .. "setting: your tracked quests are kept, and Questie's options show the same. On again: it "
            .. "comes back (after a /reload if it was off when the game started). Needs Questie.",
        get = function() return RT.QuestieTrackerShown() == true end,
        set = function(on) RT.SetQuestieTracker(on) end,
    })
    ns.settings:AddCheck({
        group = "general.windows",
        label = "Show WoW's quest tracker",
        note = "(the game's own list under the minimap)",
        tip = "Off hides the game's own quest tracker, and hides it again whenever the game brings it back (in a "
            .. "fight: as soon as the fight is over). Questie hides it by itself while Questie's tracker is on; "
            .. "with Questie's off, the game's shows again after a /reload, and this is how you hide that too. "
            .. "On (default): Flow leaves it to the game.",
        get = function() return RT.GameTrackerWanted() end,
        set = function(on) RT.SetGameTracker(on) end,
    })
end

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({ group = "travel.route", window = "tracker", label = "Nearby herbs and ore above your top step",
        note = "(in the Flow Tracker)",
        tip = "The Flow Tracker's \"Nearby\" line (herbs, ore and quest drops near you and your next step) above your top step, "
            .. "where you see it with it: things to pick up on the way, not steps. Off: under the steps.",
        get = function() return RT.NearbyAbove() end,
        set = function(on)
            ns.db.tracker = ns.db.tracker or {}
            ns.db.tracker.nearbyBelow = not on
            if RT.Refresh then pcall(RT.Refresh, RT) end
        end })
end
