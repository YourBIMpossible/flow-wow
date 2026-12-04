-------------------------------------------------------------------------------
-- Flow - Nav/DungeonWindow.lua
-- The Dungeon Quests window: every dungeon on the left, and on the right
-- every quest Flow knows for the one you pick, grouped by what it is for
-- you — in your log, to pick up before you go, starts inside, later, not
-- for you. Two buttons do the pathing: "Show on map" puts your waypoint
-- on the entrance, "Plan the run" prepares the run (the key badge's own
-- action), so its pickups and then the entrance go on your route.
--
-- The shape is Z-Flow's Dungeon Quests window (the owner's other add-on),
-- on Flow's own data: the states are Dungeons.lua's (D.State), the groups
-- are Z-Flow's five (DungeonStates.lua there), the giver, the chain place
-- and the next step are Flow's own words (DungeonQuests.lua, D.QuestInfo).
-- The key badge stays as it is; this is the standing place it never had.
--
-- Reading only, and it opens only when asked: the Dungeons section of the
-- arrow's menu, or /flow dungeonwindow. Nothing here is on the route, and
-- nothing opens itself.
-------------------------------------------------------------------------------

local _, ns = ...
local DW = {}
ns.dungeonWindow = DW

-------------------------------------------------------------------------------
-- Pure parts (tested in Tests.lua)
-------------------------------------------------------------------------------

-- The five groups, in the order they stand in the window. "Not for you"
-- starts folded: it's the longest list and the one you can do least about.
DW.GROUPS = {
    { id = "log", title = "In your log" },
    { id = "pickup", title = "Pick up before you go" },
    { id = "inside", title = "Inside" },
    { id = "later", title = "Later" },
    { id = "notforyou", title = "Not for you", folded = true },
}
-- Which group a quest kind (DungeonQuests.lua's DQ.Kind) stands in. Done
-- quests are in no group: they're counted in the summary, not listed.
DW.GROUP_OF_KIND = {
    complete = "log", on = "log",
    get = "pickup", chain = "pickup",
    inside = "inside",
    later = "later",
    cant = "notforyou",
}
-- What you do next with a quest of each state, said in its hover.
DW.NEXT = {
    ready = "Do it on this run.",
    pickup = "Pick it up before you go in.",
    unlock = "Do the quests named first, then pick this one up.",
    inside = "You pick it up inside, during the run.",
    followup = "It opens during the run; pick it up there.",
    nextrun = "Come back for it on a later run.",
    toolong = "Its lead-in is long; leave it for a later run.",
}

-- The rows of the window, grouped: { { id, title, folded, rows } } in
-- DW.GROUPS order, each group's rows by level, then name.
function DW.GroupRows(rows)
    local groups, at = {}, {}
    for i, g in ipairs(DW.GROUPS) do
        groups[i] = { id = g.id, title = g.title, folded = g.folded == true, rows = {} }
        at[g.id] = groups[i]
    end
    for _, r in ipairs(rows or {}) do
        local gid = DW.GROUP_OF_KIND[r.kind]
        local g = gid and at[gid] or nil
        if g then g.rows[#g.rows + 1] = r end
    end
    for _, g in ipairs(groups) do
        table.sort(g.rows, function(a, b)
            local la, lb = a.level or 0, b.level or 0
            if la ~= lb then return la < lb end
            return tostring(a.name) < tostring(b.name)
        end)
    end
    return groups
end

-- The note on a quest's row: what comes first for one that opens after
-- other quests, else the state's own words (D.State's info: "from level
-- 25", "a long lead-in (4 quests)", why it isn't for you...).
function DW.NoteOf(e)
    if type(e) ~= "table" then return nil end
    if e.state == "unlock" and type(e.info) == "table" then
        local names = {}
        for _, st in ipairs(e.info) do
            if not st.inLog then names[#names + 1] = tostring(st.name or ("quest " .. tostring(st.id))) end
        end
        if #names > 0 then return "First: " .. table.concat(names, ", ") end
        return nil
    end
    if type(e.info) == "string" then return e.info end
    return nil
end

-- A row's second line, its parts joined: the wing, its place in its chain,
-- its note, and who gives it (or that an item starts it).
function DW.SubLine(p)
    if type(p) ~= "table" then return nil end
    local bits = {}
    if p.wing then bits[#bits + 1] = p.wing end
    if p.chain then bits[#bits + 1] = p.chain end
    if p.note then bits[#bits + 1] = p.note end
    if p.giver then
        local g = p.giver
        if p.zone then g = g .. ", " .. p.zone end
        bits[#bits + 1] = g
    elseif p.item then
        bits[#bits + 1] = "starts from an item dropped inside"
    end
    if #bits == 0 then return nil end
    return table.concat(bits, " \194\183 ")
end

-- A dungeon's quest levels as the list says them: "13-22", "15", or nil.
function DW.RangeText(d)
    if type(d) ~= "table" then return nil end
    local lo, hi = d.minQ, d.maxQ
    if not lo then return nil end
    if not hi or hi == lo then return tostring(lo) end
    return lo .. "-" .. hi
end

-- The left list, filtered by what's typed: a part of the name, any case.
function DW.FilterCatalog(catalog, text)
    local want = ""
    if type(text) == "string" then want = text:lower():gsub("^%s+", ""):gsub("%s+$", "") end
    local out = {}
    for _, d in ipairs(catalog or {}) do
        if want == "" or tostring(d.name):lower():find(want, 1, true) then out[#out + 1] = d end
    end
    return out
end

-- The line over the quests: the dungeon, its quest levels, how many
-- quests, how many of them done.
function DW.SummaryText(name, levels, total, done)
    local head = tostring(name or "Dungeon")
    if levels then head = head .. " \226\128\148 quests level " .. levels end
    local n = total or 0
    local text = head .. ": " .. (n == 1 and "1 quest" or (n .. " quests"))
    if done and done > 0 then text = text .. ", " .. done .. " done" end
    return text
end

-------------------------------------------------------------------------------
-- The rows, from a dungeon's quest list (D:QuestList)
-------------------------------------------------------------------------------

-- { { id, name, level, state, kind, icon, sub, lines, point, pointNote } }:
-- everything a row shows, and where a click on it goes (its giver, or the
-- giver of the first quest of its chain you don't have — the menu rows'
-- own click, DungeonQuests.lua). Done quests aren't rows (see above).
function DW.RowsFor(run)
    local D, DQ = ns.dungeons, ns.dungeonQuests
    if not (D and DQ and run) then return {} end
    local level = UnitLevel("player")
    local fin = {}
    for _, q in ipairs(ns.quests and ns.quests.LogEntries and ns.quests.LogEntries() or {}) do
        if q.complete then fin[q.id] = true end
    end
    local rows = {}
    for _, e in ipairs(run.list or {}) do
        local kind = DQ.Kind(e, fin[e.id], level, D.LEVEL_ABOVE)
        if kind ~= "done" then
            local who = D.QuestInfo(e.id)
            local goFor
            if kind == "get" then
                goFor = e.id
            elseif kind == "chain" then
                local steps = {}
                if type(e.info) == "table" then steps = e.info end
                for _, st in ipairs(steps) do
                    if not st.inLog then goFor = st.id break end
                end
            end
            local point, pointNote
            if goFor and D.GiverPoint then
                point = D.GiverPoint(goFor)
                if point then
                    local g = D.QuestInfo(goFor)
                    local giver = g.giver
                    if not giver then giver = "Quest giver" end
                    pointNote = giver .. ": " .. tostring(g.name or e.name)
                end
            end
            local lines = { tostring(e.name or who.name or ("quest " .. tostring(e.id)))
                .. (e.level and string.format(" (level %d)", e.level) or ""), DQ.WORDS[kind] or "" }
            local asks = D.QuestText and D.QuestText(e.id)
            if asks and asks ~= "" then lines[#lines + 1] = asks end
            for _, l in ipairs(DQ.Next(e, kind, who, D.QuestInfo, level)) do lines[#lines + 1] = l end
            if point then lines[#lines + 1] = "Click: your waypoint goes to who gives "
                .. (goFor == e.id and "it." or "the first of those.") end
            local row = { id = e.id, name = e.name or who.name, level = e.level, state = e.state, kind = kind,
                icon = DQ.ICONS[kind], wing = e.wing, giver = who.giver, zone = who.zone, item = who.item,
                chain = D.ChainOf(e.id), note = DW.NoteOf(e), lines = lines, point = point, pointNote = pointNote }
            row.sub = DW.SubLine(row)
            rows[#rows + 1] = row
        end
    end
    return rows
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local frame
DW.selected = nil      -- the dungeon key picked on the left
DW.searchText = ""
DW.openGroups = {}     -- folded groups the player has opened, by group id
DW.shownGen = nil      -- what the window last drew, to redraw on a change

local function build()
    local f = CreateFrame("Frame", "FlowDungeonWindow", UIParent)
    f:SetSize(680, 470)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 20)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.94)
    f.head = ns.theme:TitleBar(f, "Flow Dungeon Quests", "Interface\\Icons\\INV_Misc_Map_01")
    f:EnableMouse(true)
    ns.db.nav = ns.db.nav or {}
    local p = ns.db.nav.dungeonWindowPoint
    if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    ns:MakeMovable(f, setmetatable({}, { __newindex = function(_, key, v)
        if key == "point" then ns.db.nav.dungeonWindowPoint = v end end }), true)
    tinsert(UISpecialFrames, "FlowDungeonWindow")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() f:Hide() end)
    f.closeButton = close

    -- The left: a search box, then the dungeons.
    f.searchLabel = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.searchLabel:SetPoint("TOPLEFT", 10, -32)
    f.searchLabel:SetText("Dungeons")
    f.search = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.search:SetSize(172, 20)
    f.search:SetPoint("TOPLEFT", 14, -50)
    f.search:SetAutoFocus(false)
    f.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.search:SetScript("OnTextChanged", function(self)
        DW.searchText = self:GetText() or ""
        DW:Refresh()
    end)
    f.listScroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.listScroll:SetPoint("TOPLEFT", 10, -78)
    f.listScroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", 198, 10)
    f.listChild = CreateFrame("Frame", nil, f.listScroll)
    f.listChild:SetSize(168, 100)
    f.listScroll:SetScrollChild(f.listChild)
    f.listRows = {}

    -- The right: the picked dungeon's name and tally, then its quests.
    f.summary = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.summary:SetPoint("TOPLEFT", 214, -32)
    f.summary:SetPoint("TOPRIGHT", -12, -32)
    f.summary:SetJustifyH("LEFT")
    f.summary:SetWordWrap(false)
    f.tally = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.tally:SetPoint("TOPLEFT", 214, -50)
    f.tally:SetPoint("TOPRIGHT", -12, -50)
    f.tally:SetJustifyH("LEFT")
    f.tally:SetWordWrap(false)
    f.questScroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.questScroll:SetPoint("TOPLEFT", 214, -70)
    f.questScroll:SetPoint("BOTTOMRIGHT", -30, 46)
    f.questChild = CreateFrame("Frame", nil, f.questScroll)
    f.questChild:SetSize(424, 100)
    f.questScroll:SetScrollChild(f.questChild)
    f.headers, f.rows = {}, {}

    -- The pathing: the entrance on your arrow, and the run on your route.
    f.showMap = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.showMap:SetSize(140, 22)
    f.showMap:SetPoint("BOTTOMLEFT", 214, 14)
    f.showMap:SetText("Show on map")
    f.showMap:SetScript("OnClick", function() DW:ShowOnMap() end)
    f.plan = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.plan:SetSize(140, 22)
    f.plan:SetPoint("LEFT", f.showMap, "RIGHT", 8, 0)
    f.plan:SetText("Plan the run")
    f.plan:SetScript("OnClick", function() DW:PlanRun() end)

    -- Stay current while it's open: a run prepared elsewhere, a quest
    -- handed in, the index finishing.
    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 1 then return end
        acc = 0
        if DW:Signature() ~= DW.shownGen then DW:Refresh() end
    end)
    f:Hide()
    return f
end

-- What the window's contents turn on: the runs' generation, the dirty
-- flag, what's prepared, and the pick. Redraw when it moves.
function DW:Signature()
    local D = ns.dungeons
    if not D then return "" end
    local keys = ""
    local ok, list = pcall(D.PreparedKeys, D)
    if ok then keys = table.concat(list, ",") end
    local dirty = ""
    if D.dirty then dirty = "!" end
    return (D.gen or 0) .. "|" .. dirty .. "|" .. keys .. "|" .. tostring(DW.selected)
end

local function leftRow(f, i)
    local b = f.listRows[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.listChild)
    b:SetSize(168, 20)
    b.sel = b:CreateTexture(nil, "BACKGROUND")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(1, 0.82, 0.1, 0.22)
    b.sel:Hide()
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.name:SetPoint("LEFT", 4, 0)
    b.name:SetWidth(118)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.range = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.range:SetPoint("RIGHT", -4, 0)
    b:SetScript("OnClick", function(self)
        DW.selected = self.key
        DW:Refresh()
    end)
    f.listRows[i] = b
    return b
end

local function headerRow(f, i)
    local b = f.headers[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.questChild)
    b:SetSize(424, 20)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.text:SetPoint("LEFT", 2, 0)
    b.text:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self)
        if self.groupId then
            DW.openGroups[self.groupId] = not DW.openGroups[self.groupId]
            DW:Refresh()
        end
    end)
    f.headers[i] = b
    return b
end

local function questRow(f, i)
    local b = f.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.questChild)
    b:SetSize(424, 34)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("TOPLEFT", 4, -3)
    b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    b.name:SetPoint("TOPLEFT", 26, -3)
    b.name:SetWidth(340)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.level = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.level:SetPoint("TOPRIGHT", -4, -4)
    b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.sub:SetPoint("TOPLEFT", 26, -19)
    b.sub:SetWidth(392)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b.sub:SetTextColor(0.65, 0.65, 0.65)
    b:SetScript("OnEnter", function(self)
        if not self.row then return end
        ns.Tip(self, "ANCHOR_RIGHT")
        for _, l in ipairs(self.row.lines or {}) do GameTooltip:AddLine(l, 1, 1, 1, true) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self)
        local r = self.row
        if r and r.point and ns.waypoint then
            local note = r.pointNote
            if not note then note = r.name end
            ns.waypoint:Set(r.point.map, r.point.x, r.point.y, note)
        end
    end)
    f.rows[i] = b
    return b
end

-- The picked dungeon's run, and whether "Plan the run" has work to do.
local function planState(run)
    local D = ns.dungeons
    if not (run and D) then return false, false end
    if #run.runKeys == 0 then return false, false end
    for _, key in ipairs(run.runKeys) do
        if not D:IsPrepared(key) then return true, false end
    end
    return false, true
end

function DW:Refresh()
    local f = frame or build()
    frame = f
    local D, DQ = ns.dungeons, ns.dungeonQuests
    DW.shownGen = DW:Signature()
    if not (D and D.Available and D:Available()) then
        f.summary:SetText("Dungeon quests need Questie.")
        f.tally:SetText("Install or enable the Questie add-on and the quests will appear here.")
        for _, b in ipairs(f.listRows) do b:Hide() end
        for _, b in ipairs(f.headers) do b:Hide() end
        for _, b in ipairs(f.rows) do b:Hide() end
        f.showMap:Disable()
        f.plan:Disable()
        return
    end
    local catalog = D:Catalog()
    if not catalog then
        f.summary:SetText("Reading Questie's dungeons...")
        f.tally:SetText("")
        f.showMap:Disable()
        f.plan:Disable()
        return
    end
    -- The pick: what's prepared first, else the first dungeon.
    local picked
    for _, d in ipairs(catalog) do if d.key == DW.selected then picked = d break end end
    if not picked then
        local key = D:Prepared()
        local run = key and D:Run(key)
        if run then
            for _, d in ipairs(catalog) do if d.key == run.dungeon then picked = d break end end
        end
    end
    if not picked then picked = catalog[1] end
    if picked then DW.selected = picked.key end

    -- The left list, as filtered.
    local list = DW.FilterCatalog(catalog, DW.searchText)
    local y = 0
    for i, d in ipairs(list) do
        local b = leftRow(f, i)
        b.key = d.key
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -y)
        b.name:SetText(d.name)
        local range = DW.RangeText(d)
        if range then b.range:SetText(range) else b.range:SetText("") end
        if picked and d.key == picked.key then b.sel:Show() else b.sel:Hide() end
        b:Show()
        y = y + 20
    end
    for i = #list + 1, #f.listRows do f.listRows[i]:Hide() end
    f.listChild:SetSize(168, math.max(y, 100))
    if not picked then
        f.summary:SetText("No dungeon picked.")
        f.tally:SetText("Pick a dungeon on the left.")
        return
    end

    local run = D:QuestList(picked.key)
    if not run then
        f.summary:SetText("Reading " .. picked.name .. "...")
        f.tally:SetText("")
        f.showMap:Disable()
        f.plan:Disable()
        return
    end
    DW.run = run
    local rows = DW.RowsFor(run)
    f.summary:SetText(DW.SummaryText(run.name, DQ and DQ.Levels(run.list), #run.list, run.done))
    local tally = ""
    local ok, dqRows = pcall(DQ.Rows, run)
    if ok then tally = DQ.Tally(dqRows) end
    f.tally:SetText(tally)

    -- The quests, group by group.
    local groups = DW.GroupRows(rows)
    local hy, ry, yy = 0, 0, 0
    for _, g in ipairs(groups) do
        if #g.rows > 0 then
            hy = hy + 1
            local h = headerRow(f, hy)
            h.groupId = nil
            local folded = g.folded and not DW.openGroups[g.id]
            if g.folded then
                h.groupId = g.id
                h.text:SetText(g.title .. " (" .. #g.rows .. ")" .. (folded and "  |cff888888(click to show)|r" or ""))
            else
                h.text:SetText(g.title .. " (" .. #g.rows .. ")")
            end
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -yy)
            h:Show()
            yy = yy + 20
            if not folded then
                for _, r in ipairs(g.rows) do
                    ry = ry + 1
                    local b = questRow(f, ry)
                    b.row = r
                    b.icon:SetTexture(r.icon)
                    b.name:SetText(r.name or "?")
                    if r.level then b.level:SetText(r.level) else b.level:SetText("") end
                    if r.kind == "later" or r.kind == "cant" then
                        b.name:SetTextColor(0.6, 0.6, 0.6)
                    else
                        b.name:SetTextColor(1, 1, 1)
                    end
                    if r.sub then b.sub:SetText(r.sub) else b.sub:SetText("") end
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", 0, -yy)
                    b:Show()
                    yy = yy + 34
                end
            end
        end
    end
    for i = hy + 1, #f.headers do f.headers[i]:Hide() end
    for i = ry + 1, #f.rows do f.rows[i]:Hide() end
    if #rows == 0 then
        hy = hy + 1
        local h = headerRow(f, hy)
        h.groupId = nil
        h.text:SetText("No quests known for this dungeon.")
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -yy)
        h:Show()
        yy = yy + 20
    end
    f.questChild:SetSize(424, math.max(yy, 100))

    -- The pathing buttons.
    if run.entrance then f.showMap:Enable() else f.showMap:Disable() end
    local canPlan, allPrepared = planState(run)
    if canPlan then
        f.plan:SetText("Plan the run")
        f.plan:Enable()
    elseif allPrepared then
        f.plan:SetText("On your route")
        f.plan:Disable()
    else
        f.plan:SetText("Plan the run")
        f.plan:Disable()
    end
end

-- "Show on map": your waypoint on the entrance — the call D:GoToEntrance
-- makes for a run's menu row, with this dungeon's entrance.
function DW:ShowOnMap()
    local run = DW.run
    if run and run.entrance and ns.waypoint then
        ns.waypoint:Set(run.entrance.map, run.entrance.x, run.entrance.y, run.name)
    end
end

-- "Plan the run": prepare each of this dungeon's runs (a wing at a time,
-- the way the key badge prepares one) that isn't on your route already.
function DW:PlanRun()
    local D = ns.dungeons
    local run = DW.run
    if not (D and run) then return end
    for _, key in ipairs(run.runKeys) do
        if not D:IsPrepared(key) then D:Prepare(key) end
    end
    DW:Refresh()
end

function DW:Show(arg)
    local f = frame or build()
    frame = f
    if type(arg) == "string" and arg ~= "" then
        local D = ns.dungeons
        local catalog = D and D:Catalog()
        if catalog then
            local want = arg:lower()
            for _, d in ipairs(catalog) do
                if tostring(d.name):lower():find(want, 1, true) then DW.selected = d.key break end
            end
        end
    end
    DW:Refresh()
    f:Show()
end

ns.commands.dungeonwindow = function(arg) DW:Show(arg) end
