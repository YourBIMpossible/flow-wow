-------------------------------------------------------------------------------
-- Flow - Nav/BossLoot.lua
-- Boss Loot: what each dungeon's bosses can drop.
--
-- BossLootData.lua (merged in PR #35) is a table of drops and nothing read
-- it: no window, no menu, no line of Flow ever named it, so the data sat in
-- the addon doing nothing. This is its reader.
--
-- Pick a dungeon on the left; on the right, every boss the table has for it
-- and every drop, resolved to a name and a picture by Flow's own item reads
-- (ns.api.ItemInfo / ItemIcon, the Compat shims). The list is filtered to
-- your class, as the gear brain judges it (ns.gear:Compare): a piece your
-- class cannot use is left out and counted in the note, never shown as
-- yours. What is left is ordered the way the design was settled: the pieces
-- for the role Flow plays you as (ns:LevelingRole) on top, in full colour;
-- the rest below, faded. A drop the game hasn't loaded yet is shown as its
-- number with "not read yet", never guessed at, and the pane redraws when
-- the game finishes reading it. A boss the table names only by creature
-- number gets its name from the game's journal or from Questie; when
-- neither will say, the number itself is shown and marked as unnamed.
--
-- It opens only when asked: the Dungeons section of the arrow's menu, a
-- dungeon's own menu, the Boss loot button on the Flow Dungeon Map window,
-- or /flow bossloot. Nothing here opens on its own, and the pane only
-- reads: it never rolls, loots or targets.
-------------------------------------------------------------------------------

local _, ns = ...
local BL = {}
ns.bossLoot = BL

BL.W, BL.H = 660, 500        -- the window
BL.LIST_W = 190              -- the dungeon list's width
BL.ROW_H = 18                -- a drop row
BL.HEAD_H = 22               -- a boss's heading

local function plain(s)
    return (tostring(s or ""):lower():gsub("^the ", ""):gsub("[^%a%d]", ""))
end

-- A table to walk, or an empty one: never a guess at what a non-table is.
local function listOf(v)
    if type(v) == "table" then return v end
    return {}
end

-- A table's field, or nil when it isn't a table.
local function fieldOf(t, k)
    if type(t) == "table" then return t[k] end
    return nil
end

-- "" for one, "es" for the rest: a plural's tail, spelled out.
local function plural(n)
    if n == 1 then return "" end
    return "es"
end

-------------------------------------------------------------------------------
-- The game's readers (stood in for by the tests, as DungeonMap's are)
-------------------------------------------------------------------------------

BL.api = {
    -- An item's name, link, quality, equip slot and picture, or nil while
    -- the game hasn't read it. (ns.api.ItemInfo: the bare GetItemInfo isn't
    -- there on WoW: Forever.)
    itemInfo = function(id)
        local get = ns.api and ns.api.ItemInfo
        if not get then return nil end
        local ok, name, link, quality, _, _, _, _, equipLoc, icon = pcall(get, id)
        if not ok or type(name) ~= "string" or name == "" then return nil end
        return { name = name, link = link, quality = quality, equipLoc = equipLoc, icon = icon }
    end,
    itemIcon = function(id)
        local get = ns.api and ns.api.ItemIcon
        if not get then return nil end
        local ok, icon = pcall(get, id)
        if ok then return icon end
        return nil
    end,
    -- A boss's name from the game's journal, by encounter id: set under
    -- the table, when this client has the journal at all.
    encounterName = nil,
    -- A creature's name from Questie, the read Dungeons.lua makes.
    npcName = function(id)
        if not (ns.quests and ns.quests.QuestieGet) then return nil end
        local ok, n = pcall(ns.quests.QuestieGet, ns.quests, "GetNPC", id)
        if ok and type(n) == "table" and type(n.name) == "string" and n.name ~= "" then return n.name end
        return nil
    end,
    -- The gear brain's word on a piece: { canUse, scores = { role = n } },
    -- or nil when it isn't gear (or isn't loaded).
    compare = function(link)
        local G = ns.gear
        if not (G and G.Compare) then return nil end
        local ok, r = pcall(G.Compare, G, link)
        if ok and type(r) == "table" then return r end
        return nil
    end,
    -- The role Flow plays you as ("dps" | "heal" | "tank"), or nil.
    role = function()
        local ok, r = pcall(function() return ns:LevelingRole() end)
        if ok then return r end
        return nil
    end,
    -- Your class's name, for the note ("for your class, Warrior").
    className = function()
        if not UnitClass then return nil end
        local ok, name = pcall(UnitClass, "player")
        if ok and type(name) == "string" and name ~= "" then return name end
        return nil
    end,
}

if EJ_GetEncounterInfo then
    BL.api.encounterName = function(id) return (EJ_GetEncounterInfo(id)) end
end

-- One drop, resolved: { id, name, link, quality, icon, loaded, compare }.
-- loaded is false when the game hasn't read the item yet: the row is then
-- shown as its number, never with a guessed name.
function BL.Resolve(id)
    local row = { id = id, loaded = false }
    local info = BL.api.itemInfo(id)
    if type(info) == "table" then
        row.loaded = true
        row.name, row.link, row.quality = info.name, info.link, info.quality
        row.icon = info.icon
        if not row.link then row.link = "item:" .. id end
        row.compare = BL.api.compare(row.link)
    end
    if not row.icon then row.icon = BL.api.itemIcon(id) end
    return row
end

-------------------------------------------------------------------------------
-- Pure parts
-------------------------------------------------------------------------------

-- What a resolved drop is, for the player whose role is `role`:
--   "mine"  your class can use it and it scores for your role at least as
--           well as for any other: on top, full colour.
--   "other" your class can use it, but it is another role's piece: faded.
--   "plain" not gear the gear brain scores (a quest piece, a recipe, a
--           reagent): no class bars it, so it is kept, faded.
--   "wait"  the game hasn't read it yet: shown as its number.
--   "never" gear your class cannot use: left out of the list entirely.
function BL.Classify(row, role)
    if not row.loaded then return "wait" end
    local c = row.compare
    if type(c) ~= "table" then return "plain" end
    if c.canUse == false then return "never" end
    local s = c.scores
    if role and type(s) == "table" and type(s[role]) == "number" and s[role] > 0 then
        local mine = true
        for _, v in pairs(s) do
            if type(v) == "number" and v > s[role] then mine = false end
        end
        if mine then return "mine" end
    end
    return "other"
end

local RANK = { mine = 1, other = 2, plain = 3, wait = 4 }

-- A boss's drops as shown: the rows in their order ("never" left out), and
-- how many were left out as not for your class. resolve: BL.Resolve's shape.
function BL.RowsFor(boss, role, resolve)
    local rows, hidden = {}, 0
    for _, id in ipairs(listOf(fieldOf(boss, "items"))) do
        if type(id) == "number" then
            local row = resolve(id)
            row.state = BL.Classify(row, role)
            if row.state == "never" then
                hidden = hidden + 1
            else
                rows[#rows + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        local ra, rb = RANK[a.state], RANK[b.state]
        if ra ~= rb then return ra < rb end
        local na, nb = a.name or "", b.name or ""
        if na ~= nb then return na < nb end
        return a.id < b.id
    end)
    return rows, hidden
end

-- A drop row's words, as the pane and the tests read them.
function BL.RowText(row)
    if row.name then return row.name end
    return "Item " .. tostring(row.id) .. " (not read yet)"
end

-- The table grouped by dungeon: { { key, insts, bosses, items } }, in the
-- table's own order. key: the dungeon's top area (topArea folds a wing's
-- area into its dungeon), or nil for an instance the table gives no area
-- for: those stay apart, one entry each, until a creature places them.
function BL.Catalogue(data, topArea)
    local out, byKey = {}, {}
    for _, inst in ipairs(listOf(fieldOf(data, "instances"))) do
        if type(inst) == "table" then
            local key
            if type(inst.area) == "number" then key = topArea(inst.area) end
            local e
            if key then
                e = byKey[key]
                if not e then
                    e = { key = key, insts = {}, bosses = 0, items = 0 }
                    byKey[key] = e
                    out[#out + 1] = e
                end
            else
                e = { key = nil, instId = inst.id, insts = {}, bosses = 0, items = 0 }
                out[#out + 1] = e
            end
            e.insts[#e.insts + 1] = inst
            for _, b in ipairs(listOf(inst.bosses)) do
                if type(b) == "table" then
                    e.bosses = e.bosses + 1
                    e.items = e.items + #listOf(b.items)
                end
            end
        end
    end
    return out
end

-- A boss's name: the journal's for its encounter, else Questie's for its
-- first creature, else nil (the pane then shows the creature's number and
-- says it is unnamed). -> name, named
function BL.BossName(boss)
    if type(boss) == "table" and type(boss.e) == "number" and BL.api.encounterName then
        local ok, name = pcall(BL.api.encounterName, boss.e)
        if ok and type(name) == "string" and name ~= "" then return name, true end
    end
    local npcs = listOf(fieldOf(boss, "npcs"))
    for _, id in ipairs(npcs) do
        local name = BL.api.npcName(id)
        if name then return name, true end
    end
    return nil, false
end

-- The pane's dungeon list: { { key, name, named, bosses = { boss, ... } } },
-- named dungeons A to Z first. nameOf(key): his index's name for a dungeon;
-- npcDungeon(npcId): the dungeon a creature is placed in, for the
-- instances the table gives no area for (merged into that dungeon when it
-- answers, else listed under their instance number, unnamed).
function BL.Dungeons(data, nameOf, npcDungeon)
    local D = ns.dungeons
    local function topArea(a)
        if D and D.TopArea then return D.TopArea(a) end
        return a
    end
    local cat = BL.Catalogue(data, topArea)
    local out, byKey = {}, {}
    local function entryFor(key)
        local e = byKey[key]
        if not e then
            e = { key = key, bosses = {} }
            byKey[key] = e
            out[#out + 1] = e
        end
        return e
    end
    for _, e in ipairs(cat) do
        local key = e.key
        if not key and npcDungeon then
            local first = e.insts[1] and e.insts[1].bosses and e.insts[1].bosses[1]
            local npc = listOf(fieldOf(first, "npcs"))[1]
            if npc then key = npcDungeon(npc) end
        end
        local entry
        if key then
            entry = entryFor(key)
        else
            entry = { key = nil, instId = e.instId, bosses = {} }
            out[#out + 1] = entry
        end
        for _, inst in ipairs(e.insts) do
            for _, b in ipairs(listOf(inst.bosses)) do
                if type(b) == "table" then entry.bosses[#entry.bosses + 1] = b end
            end
        end
    end
    for _, e in ipairs(out) do
        local name
        if e.key and nameOf then name = nameOf(e.key) end
        if type(name) == "string" and name ~= "" then
            e.name, e.named = name, true
        else
            e.name, e.named = "Instance " .. tostring(e.instId or e.key or "?"), false
        end
    end
    table.sort(out, function(a, b)
        if a.named ~= b.named then return a.named end
        return a.name < b.name
    end)
    return out
end

-- The first boss in the table that has a drop, resolved with the real
-- readers: its rows as the pane would show them. The reachability test
-- reads this: if the table, the readers or the filter ever part company,
-- it comes back empty.
function BL.SampleRows(data)
    local role = BL.api.role()
    for _, inst in ipairs(listOf(fieldOf(data, "instances"))) do
        for _, b in ipairs(listOf(fieldOf(inst, "bosses"))) do
            if type(b) == "table" and type(b.items) == "table" and #b.items > 0 then
                local rows, hidden = BL.RowsFor(b, role, BL.Resolve)
                return rows, hidden, b
            end
        end
    end
    return nil, 0, nil
end

-- The note over the drops: what the list is and what was left out.
function BL.Note(name, className, roleName, bosses, shown, hidden, waiting)
    local classBit = ""
    if className then classBit = " (" .. className .. ")" end
    local dropTail = "s"
    if shown == 1 then dropTail = "" end
    local parts = { string.format("%s: %d boss%s, %d drop%s for your class%s.",
        tostring(name), bosses, plural(bosses), shown, dropTail, classBit) }
    if roleName then parts[#parts + 1] = "Your role's pieces first, in full colour." end
    if hidden > 0 then parts[#parts + 1] = string.format("%d not for your class, left out.", hidden) end
    if waiting > 0 then parts[#parts + 1] = string.format("%d not read yet.", waiting) end
    return table.concat(parts, " ")
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------

local frame, current

local function build()
    local f = CreateFrame("Frame", "FlowBossLoot", UIParent)
    f:SetSize(BL.W, BL.H)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 20)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.94)
    f.head = ns.theme:TitleBar(f, "Boss Loot", "Interface\\Icons\\INV_Misc_Coin_02")
    f:EnableMouse(true)
    ns.db.nav = ns.db.nav or {}
    local p = ns.db.nav.bossLootPoint
    if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    ns:MakeMovable(f, setmetatable({}, { __newindex = function(_, key, v)
        if key == "point" then ns.db.nav.bossLootPoint = v end end }), true)
    tinsert(UISpecialFrames, "FlowBossLoot")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() f:Hide() end)
    f.closeButton = close

    f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.note:SetPoint("TOPLEFT", 10, -30)
    f.note:SetPoint("TOPRIGHT", -10, -30)
    f.note:SetJustifyH("LEFT")

    -- The dungeons, on the left.
    f.list = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.list:SetPoint("TOPLEFT", 8, -52)
    f.list:SetSize(BL.LIST_W, BL.H - 62)
    f.listContent = CreateFrame("Frame", nil, f.list)
    f.listContent:SetSize(BL.LIST_W - 22, BL.H - 62)
    f.list:SetScrollChild(f.listContent)
    f.listRows = {}

    -- The bosses and their drops, on the right.
    f.pane = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    f.pane:SetPoint("TOPLEFT", BL.LIST_W + 16, -52)
    f.pane:SetSize(BL.W - BL.LIST_W - 24, BL.H - 62)
    f.paneContent = CreateFrame("Frame", nil, f.pane)
    f.paneContent:SetSize(BL.W - BL.LIST_W - 46, BL.H - 62)
    f.pane:SetScrollChild(f.paneContent)
    f.heads, f.rows = {}, {}
    f:Hide()
    return f
end

local function listRow(f, i)
    local b = f.listRows[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.listContent)
    b:SetSize(BL.LIST_W - 24, BL.ROW_H)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 2, 0)
    b.text:SetJustifyH("LEFT")
    b:SetScript("OnClick", function(self)
        current = self.entry
        BL:Refresh()
    end)
    f.listRows[i] = b
    return b
end

local function headRow(f, i)
    local s = f.heads[i]
    if s then return s end
    s = f.paneContent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    s:SetJustifyH("LEFT")
    f.heads[i] = s
    return s
end

local function itemRow(f, i)
    local b = f.rows[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.paneContent)
    b:SetSize(BL.W - BL.LIST_W - 50, BL.ROW_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(15, 15)
    b.icon:SetPoint("LEFT", 8, 0)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
    b.text:SetJustifyH("LEFT")
    b:SetScript("OnEnter", function(self)
        if not self.link then return end
        ns.Tip(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink(self.link)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = b
    return b
end

local function qualityHex(q)
    local c = ITEM_QUALITY_COLORS and type(q) == "number" and ITEM_QUALITY_COLORS[q]
    if c and c.hex then return c.hex end
    return "ffffffff"
end

-- Draws the list and, for the picked dungeon, its bosses and drops.
function BL:Refresh()
    frame = frame or build()
    local f = frame
    local D = ns.dungeons
    local function nameOf(key)
        if D and D.NameOf then
            local ok, n = pcall(D.NameOf, D, key)
            if ok then return n end
        end
        return nil
    end
    local function npcDungeon(id)
        if D and D.DungeonOfNPC then
            local ok, k = pcall(D.DungeonOfNPC, D, id)
            if ok then return k end
        end
        return nil
    end
    local list = BL.Dungeons(ns.BossLootData, nameOf, npcDungeon)
    -- The picked entry, matched into this build of the list (by the name
    -- asked for, by key, by instance, or because it is this build's own).
    local picked
    for _, e in ipairs(list) do
        if current then
            if current.nameWanted and plain(e.name) == plain(current.nameWanted) then picked = e end
            if not picked and current.key and e.key == current.key then picked = e end
            if not picked and current.instId and e.instId == current.instId then picked = e end
            if not picked and e == current then picked = e end
        end
    end
    if picked then
        current = picked
    elseif not (current and current.bosses and #current.bosses > 0) then
        current = list[1]
    end
    for i, e in ipairs(list) do
        local b = listRow(f, i)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -(i - 1) * BL.ROW_H)
        b.entry = e
        if e == current then
            b.text:SetText("|cffffd100" .. e.name .. "|r")
        elseif e.named then
            b.text:SetText(e.name)
        else
            b.text:SetText("|cff888888" .. e.name .. "|r")
        end
        b:Show()
    end
    for i = #list + 1, #f.listRows do f.listRows[i]:Hide() end
    f.listContent:SetHeight(math.max(#list * BL.ROW_H, BL.H - 62))

    for _, s in ipairs(f.heads) do s:Hide() end
    for _, b in ipairs(f.rows) do b:Hide() end
    if not current then
        f.note:SetText("Flow's boss loot table is empty: nothing to show.")
        return
    end
    local role = BL.api.role()
    local y, hi, ri = 0, 0, 0
    local shown, hidden, waiting = 0, 0, 0
    for _, boss in ipairs(current.bosses) do
        hi = hi + 1
        local h = headRow(f, hi)
        local name, named = BL.BossName(boss)
        local label
        if name then
            label = name
        else
            local npc = listOf(fieldOf(boss, "npcs"))[1]
            label = "Boss " .. tostring(npc or "?") .. " (unnamed)"
        end
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 0, -y)
        h:SetText(label)
        h:Show()
        y = y + BL.HEAD_H
        local rows, hid = BL.RowsFor(boss, role, BL.Resolve)
        hidden = hidden + hid
        for _, row in ipairs(rows) do
            ri = ri + 1
            local b = itemRow(f, ri)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 0, -y)
            b.link = row.link
            if row.icon then b.icon:SetTexture(row.icon) else b.icon:SetTexture(nil) end
            local text = BL.RowText(row)
            if row.state == "mine" then
                b.text:SetText("|c" .. qualityHex(row.quality) .. text .. "|r")
            elseif row.state == "wait" then
                waiting = waiting + 1
                b.text:SetText("|cff888888" .. text .. "|r")
            else
                b.text:SetText("|cff9d9d9d" .. text .. "|r")
            end
            b:Show()
            shown = shown + 1
            y = y + BL.ROW_H
        end
        if #rows == 0 and hid == 0 then
            ri = ri + 1
            local b = itemRow(f, ri)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 0, -y)
            b.link = nil
            b.icon:SetTexture(nil)
            b.text:SetText("|cff888888The table lists no drops for this boss.|r")
            b:Show()
            y = y + BL.ROW_H
        end
        y = y + 4
    end
    f.paneContent:SetHeight(math.max(y, BL.H - 62))
    local roleName
    if role then
        roleName = role
        if ns.ROLE_LABEL and ns.ROLE_LABEL[role] then roleName = ns.ROLE_LABEL[role] end
    end
    f.note:SetText(BL.Note(current.name, BL.api.className(), roleName, #current.bosses, shown, hidden, waiting))
end

-- Opens the pane. asked: a dungeon's name, its area key, or nothing (the
-- dungeon last looked at, else the first in the list).
function BL:Show(asked)
    frame = frame or build()
    if type(asked) == "number" then
        local D = ns.dungeons
        local key = asked
        if D and D.TopArea then key = D.TopArea(asked) end
        current = { key = key, bosses = {} }
    elseif type(asked) == "string" and asked ~= "" then
        current = { nameWanted = asked, bosses = {} }
    end
    -- Refresh swaps the stub above for the real entry it names.
    BL:Refresh()
    frame:Show()
end

function BL:Toggle(asked)
    if frame and frame:IsShown() and not (type(asked) == "string" and asked ~= "") then
        frame:Hide()
        return
    end
    BL:Show(asked)
end

BL._Frame = function() return frame end

-- A drop the game finished reading while the pane is open: draw it again.
ns:On("GET_ITEM_INFO_RECEIVED", function()
    if frame and frame:IsShown() then pcall(function() BL:Refresh() end) end
end)

-------------------------------------------------------------------------------
-- The command and the help
-------------------------------------------------------------------------------

ns.commands.bossloot = function(arg)
    arg = (arg or ""):match("^%s*(.-)%s*$")
    if arg == "" then
        BL:Toggle()
    else
        BL:Show(arg)
    end
end

ns:Register("help", "bossloot", { order = 40, title = "Boss Loot", lines = {
    "/flow bossloot - what each dungeon's bosses can drop: pick a dungeon, see every boss and its drops.",
    "/flow bossloot <name> opens it at that dungeon. The list is filtered to your class: your role's pieces on top in full colour, the rest faded; a piece your class cannot use is left out and counted.",
    "It opens from the arrow's menu (Dungeons, and a dungeon's own menu) and from the Boss loot button on the Flow Dungeon Map window. The drops are Flow's table (from AllTheThings); a drop the game hasn't read yet shows as its number until it has.",
} })
