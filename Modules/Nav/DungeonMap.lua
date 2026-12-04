-------------------------------------------------------------------------------
-- Flow - Nav/DungeonMap.lua
-- Flow Dungeon Map: the game's own map of a dungeon, with its bosses (0.35.481).
--
-- "Did we ever get the dungeon maps working? How do I open them?" There were
-- none: Flow knew each dungeon's quests and its entrance, nothing of the
-- inside. This is a window of Flow's own that draws what the game has for a
-- dungeon:
--   * the map's picture, from the game's map art (the same tiles the world
--     map draws), each floor on a button;
--   * the bosses the game's dungeon journal places on that floor, as skulls
--     (point at one for its name), and listed under the map;
--   * you, when the game says where you are in there.
-- /flow dungeonmap opens it for the dungeon you're in, else the run on your
-- route; /flow dungeonmap <name> for any other. A dungeon's menu has it too.
--
-- Flow only READS the game's map data (C_Map.GetMapInfo, GetMapArtLayers,
-- GetMapArtLayerTextures, GetMapGroupMembersInfo; C_EncounterJournal
-- .GetEncountersOnMap). It never opens or turns the game's world map: that
-- taints it.
--
-- What this client really has is not known from outside the game: whether a
-- dungeon has map art at all, whether the journal places bosses, whether a
-- position is given inside. So every answer is kept (ns.db.dungeonMaps, by
-- dungeon name) and printed with the diagnostics, and the window says in
-- words what the game didn't give instead of showing an empty box.
-------------------------------------------------------------------------------

local _, ns = ...
local DM = {}
ns.dungeonMap = DM

DM.MAX_W, DM.MAX_H = 600, 400     -- the picture fits in this
DM.SCAN_TO = 3000                 -- map numbers looked through for a dungeon's name
DM.DUNGEON = 4                    -- the game's map kind for a dungeon (Enum.UIMapType.Dungeon)
DM.PIN = 22
DM.FLOORS = 8                     -- floor buttons

-------------------------------------------------------------------------------
-- Pure parts
-------------------------------------------------------------------------------

-- How many tiles across and down a picture is.
function DM.Grid(layerW, layerH, tileW, tileH)
    if not (layerW and layerH and tileW and tileH) or tileW <= 0 or tileH <= 0 then return 0, 0 end
    return math.ceil(layerW / tileW), math.ceil(layerH / tileH)
end

-- How much to shrink (or grow) the picture so it fits.
function DM.Fit(layerW, layerH, maxW, maxH)
    if not (layerW and layerH) or layerW <= 0 or layerH <= 0 then return 1 end
    return math.min((maxW or DM.MAX_W) / layerW, (maxH or DM.MAX_H) / layerH)
end

-- Where tile i (1 = top left, row by row) goes: x, y from the top left, and its size.
function DM.TilePlace(i, cols, tileW, tileH, scale)
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    return col * tileW * scale, row * tileH * scale, tileW * scale, tileH * scale
end

-- A spot on the map (0..1 each way, from the top left) on the picture.
function DM.Spot(x, y, w, h)
    return (tonumber(x) or 0) * w, (tonumber(y) or 0) * h
end

local function plain(s)
    return (tostring(s or ""):lower():gsub("^the ", ""):gsub("[^%a%d]", ""))
end
-- The maps the game has for a dungeon's name: { mapID }, the lowest first.
--   infoOf(id) -> { name, mapType } or nil
function DM.FindByName(name, infoOf, upTo, kind)
    local want, out = plain(name), {}
    if want == "" then return out end
    for id = 1, upTo or DM.SCAN_TO do
        local ok, info = pcall(infoOf, id)
        if ok and type(info) == "table" and info.mapType == (kind or DM.DUNGEON) and plain(info.name) == want then out[#out + 1] = id end
    end
    return out
end

-- A position the game hands back, either way it comes (an object with
-- GetXY, or a plain table on WoW: Forever) -> x, y or nil.
function DM.XY(p)
    if type(p) ~= "table" then return nil end
    if type(p.GetXY) == "function" then
        local ok, x, y = pcall(p.GetXY, p)
        if ok and type(x) == "number" and type(y) == "number" then return x, y end
        return nil
    end
    if type(p.x) == "number" and type(p.y) == "number" then return p.x, p.y end
    return nil
end

-- Everything the game has for one map. api: the game's readers (DM.api), each
-- may be missing. -> { map, name, kind, w, h, tileW, tileH, textures = { fileID },
--   floors = { { map, name } }, bosses = { { id, name, x, y } }, hasJournal }
function DM.Read(map, api)
    api = api or DM.api
    local out = { map = map, textures = {}, floors = {}, bosses = {}, hasJournal = api.encounters ~= nil }
    if not map then return out end
    local function try(fn, ...)
        if not fn then return nil end
        local ok, a, b = pcall(fn, ...)
        if ok then return a, b end
        return nil
    end
    local info = try(api.info, map)
    if type(info) == "table" then out.name, out.kind = info.name, info.mapType end
    local layers = try(api.layers, map)
    local layer = type(layers) == "table" and layers[1] or nil
    if type(layer) == "table" then
        out.w, out.h, out.tileW, out.tileH = layer.layerWidth, layer.layerHeight, layer.tileWidth, layer.tileHeight
    end
    local tex = try(api.textures, map, 1)
    if type(tex) == "table" then for i, id in ipairs(tex) do out.textures[i] = id end end
    local group = try(api.group, map)
    local members = group and try(api.members, group) or nil
    for _, m in ipairs(type(members) == "table" and members or {}) do
        if type(m) == "table" and m.mapID then out.floors[#out.floors + 1] = { map = m.mapID, name = m.name } end
    end
    table.sort(out.floors, function(a, b) return a.map < b.map end)
    local list = try(api.encounters, map)
    for _, e in ipairs(type(list) == "table" and list or {}) do
        if type(e) == "table" and e.encounterID then
            local name = try(api.encounterName, e.encounterID)
            out.bosses[#out.bosses + 1] = { id = e.encounterID, name = type(name) == "string" and name or nil, x = e.mapX, y = e.mapY }
        end
    end
    return out
end

-- Can the picture be drawn?
function DM.HasArt(m)
    return type(m) == "table" and (m.w or 0) > 0 and (m.h or 0) > 0 and (m.tileW or 0) > 0 and (m.tileH or 0) > 0 and #(m.textures or {}) > 0
end

-- The words under the title. name: the dungeon asked for; m: DM.Read's (nil:
-- no map found); inside: you're in it; pos: the game gave a position.
function DM.Note(name, m, inside, pos)
    if not name then return "You're not in a dungeon and none is on your route. /flow dungeonmap <name> shows one." end
    if not (m and m.map) then
        -- (0.35.638) Asked of every map the game has: WoW: Forever has no dungeon maps at all, so
        -- "walk in once" promised what can't happen (it doesn't say where you are inside, either).
        local okG, list = pcall(DM.GameDungeons)
        if okG and type(list) == "table" and #list == 0 then
            return string.format("This game has no dungeon maps at all (Flow asked every one of its maps), so there's no picture of %s to show. Flow draws one from where you walk inside, if the game says where you are there.", name)
        end
        return string.format("The game has no map of %s that Flow can find. Walk in once: Flow learns its map from where you stand.", name)
    end
    if not DM.HasArt(m) then
        return string.format("The game knows %s as a place (map %d) but gives no picture of it.", name, m.map)
    end
    local parts = {}
    local n = #(m.bosses or {})
    if n > 0 then
        parts[#parts + 1] = string.format("%d boss%s on this floor (the skulls).", n, n == 1 and "" or "es")
    elseif m.hasJournal then
        parts[#parts + 1] = "The game places no boss on this floor."
    else
        parts[#parts + 1] = "This game has no dungeon journal, so no bosses are marked."
    end
    if inside then
        parts[#parts + 1] = pos and "The gold mark is you." or "The game doesn't say where you are in here, so you aren't marked."
    end
    return table.concat(parts, " ")
end

-- The bosses, in words: "Bosses: Oggleflint, Taragaman the Hungerer".
function DM.BossLine(bosses)
    local names = {}
    for i, b in ipairs(bosses or {}) do names[#names + 1] = b.name or ("boss " .. i) end
    if #names == 0 then return "" end
    return "Bosses: " .. table.concat(names, ", ")
end

-- Which dungeon to show: the one asked for, else the one you're in, else the
-- first run on your route.
function DM.Pick(asked, inside, runs)
    if asked and asked ~= "" then return asked end
    if inside then return inside end
    return runs and runs[1] or nil
end

-- What was learned about a dungeon, as one line for the diagnostics.
function DM.FactLine(name, f)
    return string.format("%s: map %s, %s tile(s), %s floor(s), %s boss(es) placed, position %s", tostring(name), tostring(f.map), tostring(f.tiles or 0),
        tostring(f.floors or 0), tostring(f.bosses or 0), f.pos == nil and "not asked" or (f.pos and "given" or "not given"))
end

-------------------------------------------------------------------------------
-- The game's readers (reading only: nothing here opens or turns a map)
-------------------------------------------------------------------------------
DM.api = {
    info = C_Map and C_Map.GetMapInfo,
    layers = C_Map and C_Map.GetMapArtLayers,
    textures = C_Map and C_Map.GetMapArtLayerTextures,
    group = C_Map and C_Map.GetMapGroupID,
    members = C_Map and C_Map.GetMapGroupMembersInfo,
    encounters = C_EncounterJournal and C_EncounterJournal.GetEncountersOnMap,
    encounterName = EJ_GetEncounterInfo and function(id) return (EJ_GetEncounterInfo(id)) end or nil,
}

-- The dungeon you're in: its name and the map the game has you on.
function DM.Inside()
    if not IsInInstance then return nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not (ok and inside and (kind == "party" or kind == "raid")) then return nil end
    local name = GetInstanceInfo and GetInstanceInfo() or nil
    local map
    if C_Map and C_Map.GetBestMapForUnit then
        local okM, m = pcall(C_Map.GetBestMapForUnit, "player")
        map = okM and m or nil
    end
    return name, map
end

-- Where you are on a map: x, y (0..1) or nil.
function DM.PlayerOn(map)
    if not (map and C_Map and C_Map.GetPlayerMapPosition) then return nil end
    local ok, p = pcall(C_Map.GetPlayerMapPosition, map, "player")
    if not ok then return nil end
    return DM.XY(p)
end

local function facts() ns.db.dungeonMaps = ns.db.dungeonMaps or {}; return ns.db.dungeonMaps end

-- Keeps what the game said about the dungeon you're in.
function DM.Learn()
    local name, map = DM.Inside()
    if not name then return nil end
    local m = DM.Read(map)
    local x = map and DM.PlayerOn(map) or nil
    local f = { map = map, tiles = #m.textures, floors = #m.floors, bosses = #m.bosses, pos = x ~= nil, journal = m.hasJournal }
    local was = facts()[name]
    facts()[name] = f
    if not (was and was.map == f.map and was.tiles == f.tiles) then ns:Log("dungeon", "map: " .. DM.FactLine(name, f)) end
    return name, f
end

local byName = {}
-- The map for a dungeon's name: where you stand (inside it), what was learned
-- there, else looked up by name among the game's maps.
function DM.MapFor(name)
    if not name then return nil end
    local inName, inMap = DM.Inside()
    if inName == name and inMap then return inMap end
    local f = facts()[name]
    if f and f.map then return f.map end
    if byName[name] == nil then
        -- (0.35.633: from the one scan of the game's dungeon maps, not a scan per name)
        local want, best = plain(name), nil
        for _, m in ipairs(DM.GameDungeons and DM.GameDungeons() or {}) do
            if plain(m.name) == want and (not best or (m.kind == 4 and best.kind ~= 4)) then best = m end
        end
        byName[name] = best and best.id or false
    end
    return byName[name] or nil
end

-- The dungeons on your route, by name.
function DM.RunNames()
    local D, out = ns.dungeons, {}
    if not (D and D.PreparedKeys and D.Run) then return out end
    local ok, keys = pcall(D.PreparedKeys, D)
    for _, key in ipairs(ok and keys or {}) do
        local okR, run = pcall(D.Run, D, key)
        if okR and run and run.name then out[#out + 1] = run.name end
    end
    return out
end

-------------------------------------------------------------------------------
-- The window
-------------------------------------------------------------------------------
local frame

local function build()
    local f = CreateFrame("Frame", "FlowDungeonMap", UIParent)
    f:SetSize(DM.MAX_W + 20, DM.MAX_H + 118)
    f:SetFrameStrata("DIALOG")
    f:SetPoint("CENTER", 0, 20)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(0.05, 0.05, 0.08, 0.94)
    f.head = ns.theme:TitleBar(f, "Flow Dungeon Map", "Interface\\Icons\\INV_Misc_Map_01")
    f:EnableMouse(true)
    ns.db.nav = ns.db.nav or {}
    local p = ns.db.nav.dungeonMapPoint
    if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    ns:MakeMovable(f, setmetatable({}, { __newindex = function(_, key, v)
        if key == "point" then ns.db.nav.dungeonMapPoint = v end end }), true)
    tinsert(UISpecialFrames, "FlowDungeonMap")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() f:Hide() end)   -- (our own: the game's handler can't close an add-on window in a fight)
    f.closeButton = close

    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.name:SetPoint("TOPLEFT", 10, -30)
    f.note = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.note:SetPoint("TOPLEFT", 10, -48)
    f.note:SetPoint("TOPRIGHT", -10, -48)
    f.note:SetJustifyH("LEFT")

    -- (0.35.494: "I'm not in a dungeon, it just opens the UI, but it says no
    -- dungeon. It should let me have a menu of all the dungeons so I can pick
    -- the one I want to look at.")
    local pick = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    pick:SetSize(96, 20)
    pick:SetPoint("TOPRIGHT", -28, -26)
    pick:SetText("Dungeons...")
    pick:SetScript("OnClick", function() DM:OpenPicker() end)
    f.pick = pick

    -- What the dungeon on show's bosses drop (BossLoot.lua, the reader of
    -- BossLootData.lua). Guarded: the loot pane is a separate file.
    if ns.bossLoot then
        local loot = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        loot:SetSize(84, 20)
        loot:SetPoint("TOPRIGHT", -130, -26)
        loot:SetText("Boss loot")
        loot:SetScript("OnClick", function()
            if f.dungeon then ns.bossLoot:Show(f.dungeon) end
        end)
        f.loot = loot
    end

    -- The floors: one button each, the one shown lit.
    f.floors = {}
    for i = 1, DM.FLOORS do
        local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
        b:SetSize(72, 20)
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 74, -66)
        b:SetScript("OnClick", function(self)
            if self.map then DM:ShowMap(f.dungeon, self.map) end
        end)
        b:Hide()
        f.floors[i] = b
    end

    f.canvas = CreateFrame("Frame", nil, f)
    f.canvas:SetPoint("TOP", 0, -90)
    f.canvas:SetSize(DM.MAX_W, DM.MAX_H)
    if f.canvas.SetClipsChildren then f.canvas:SetClipsChildren(true) end
    f.tiles, f.pins = {}, {}
    f.me = f.canvas:CreateTexture(nil, "OVERLAY")
    f.me:SetSize(10, 10)
    f.me:SetColorTexture(1, 0.82, 0.1, 1)
    f.me:Hide()
    f.bosses = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.bosses:SetPoint("BOTTOMLEFT", 10, 8)
    f.bosses:SetPoint("BOTTOMRIGHT", -10, 8)
    f.bosses:SetJustifyH("LEFT")

    -- You, a few times a second while it's open.
    local acc = 0
    f:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 0.25 then return end
        acc = 0
        pcall(DM.PlaceMe)
    end)
    f:Hide()
    return f
end

local function pin(f, i)
    local b = f.pins[i]
    if b then return b end
    b = CreateFrame("Button", nil, f.canvas)
    b:SetSize(DM.PIN, DM.PIN)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
    b:SetScript("OnEnter", function(self)
        ns.Tip(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.boss or "Boss")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.pins[i] = b
    return b
end

DM._Pin = pin   -- (DungeonWalk.lua: the marks on Flow's own picture)

-- The gold mark: where the game says you are on the map that's shown.
function DM.PlaceMe()
    local f = frame
    -- (Flow's own picture, drawn from where you walked: DungeonWalk.lua.)
    if f and f:IsShown() and f.walk and DM.PlaceMeWalked then return DM.PlaceMeWalked(f) end
    if not (f and f:IsShown() and f.shown and f.drawW) then return end
    local _, inMap = DM.Inside()
    local x, y
    if inMap and inMap == f.shown then x, y = DM.PlayerOn(inMap) end
    if not x then f.me:Hide() return end
    local px, py = DM.Spot(x, y, f.drawW, f.drawH)
    f.me:ClearAllPoints()
    f.me:SetPoint("CENTER", f.canvas, "TOPLEFT", px, -py)
    f.me:Show()
end

-- Draws one map of a dungeon (a floor).
function DM:ShowMap(name, map)
    frame = frame or build()
    local f = frame
    local m = map and DM.Read(map) or nil
    local inName, inMap = DM.Inside()
    local inside = inName ~= nil and inName == name
    local posX = (inside and inMap) and DM.PlayerOn(inMap) or nil
    f.dungeon, f.shown = name, map
    f.name:SetText(name and (name .. ((m and m.name and m.name ~= name) and (": " .. m.name) or "")) or "No dungeon")
    f.note:SetText(name and DM.Note(name, m, inside, posX ~= nil) or DM.PICK_NOTE)
    for _, t in ipairs(f.tiles) do t:Hide() end
    for _, b in ipairs(f.pins) do b:Hide() end
    for _, d in ipairs(f.dots or {}) do d:Hide() end
    f.me:Hide()
    f.drawW, f.drawH, f.walk = nil, nil, nil
    if DM.HasArt(m) then
        local cols = DM.Grid(m.w, m.h, m.tileW, m.tileH)
        local scale = DM.Fit(m.w, m.h, DM.MAX_W, DM.MAX_H)
        f.drawW, f.drawH = m.w * scale, m.h * scale
        f.canvas:SetSize(f.drawW, f.drawH)
        for i, id in ipairs(m.textures) do
            local t = f.tiles[i]
            if not t then t = f.canvas:CreateTexture(nil, "BACKGROUND"); f.tiles[i] = t end
            local x, y, w, h = DM.TilePlace(i, cols, m.tileW, m.tileH, scale)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", f.canvas, "TOPLEFT", x, -y)
            t:SetSize(w, h)
            t:SetTexture(id)
            t:Show()
        end
        for i, b in ipairs(m.bosses) do
            local p = pin(f, i)
            local x, y = DM.Spot(b.x, b.y, f.drawW, f.drawH)
            p:ClearAllPoints()
            p:SetPoint("CENTER", f.canvas, "TOPLEFT", x, -y)
            p.boss = b.name
            p:Show()
        end
    end
    -- (0.35.498) No picture from the game: Flow's own, from where you've walked in it.
    if name and not DM.HasArt(m) and DM.DrawWalked then
        local okW, drew, n = pcall(DM.DrawWalked, f, name)
        local trail = DM.Trails and DM.Trails()[name]
        -- (Flow's picture: its own words. None yet: what the game said, and what walking in will do.)
        if okW and drew then f.note:SetText(DM.WalkNote(name, n, trail and trail.tries, trail and trail.said))
        else f.note:SetText((f.note:GetText() or "") .. " " .. DM.WalkHint(trail and trail.tries, trail and trail.said)) end
    end
    f.bosses:SetText(m and DM.BossLine(m.bosses) or "")
    -- The floors (when there's more than one).
    local floors = m and m.floors or {}
    for i, b in ipairs(f.floors) do
        local fl = #floors > 1 and floors[i] or nil
        b.map = fl and fl.map or nil
        b:SetShown(fl ~= nil)
        if fl then
            b:SetText(fl.name and fl.name ~= "" and fl.name or ("Floor " .. i))
            if fl.map == map then b:LockHighlight() else b:UnlockHighlight() end
        end
    end
    f:Show()
    pcall(DM.PlaceMe)
end

DM.PICK_NOTE = "You're not in a dungeon and none is on your route. Pick one: the Dungeons button."
-- Every dungeon to pick from: Questie's, and any you've been inside.
function DM.AllNames()
    local out, seen = {}, {}
    local D = ns.dungeons
    local ok, list = pcall(function() return D and D.AllNames and D:AllNames() or {} end)
    for _, n in ipairs(ok and list or {}) do if not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for n in pairs(facts()) do if type(n) == "string" and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    table.sort(out)
    return out
end
-- Pure: the list as a menu. show(name) is called by a row's click.
function DM.PickItems(names, current, show)
    local items = { { title = true, text = "Flow Dungeon Map", tipLines = { "Flow Dungeon Map", "Pick a dungeon to see the game's map of it. The game has no map for some." } } }
    for _, n in ipairs(names or {}) do
        items[#items + 1] = { text = n, checked = n == current, dungeon = n, func = function() show(n) end }
    end
    if #items == 1 then
        items[#items + 1] = { text = "|cff888888No dungeons to list: Flow reads their names from Questie|r", disabled = true }
    end
    return items
end
function DM:OpenPicker()
    if not (ns.menu and ns.menu.Open) then return end
    ns.menu:Open(DM.PickItems(DM.AllNames(), frame and frame.dungeon, function(n) DM:Show(n) end))
end
function DM:Show(asked)
    local inName = DM.Inside()
    if inName then pcall(DM.Learn) end
    local name = DM.Pick(asked, inName, DM.RunNames())
    DM:ShowMap(name, DM.MapFor(name))
    -- Nothing to show: the list, at once.
    if not name and C_Timer and C_Timer.After then C_Timer.After(0.05, function() pcall(DM.OpenPicker, DM) end) end
end
function DM:Toggle(asked)
    if frame and frame:IsShown() and not (asked and asked ~= "") then frame:Hide() return end
    DM:Show(asked)
end
DM._Frame = function() return frame end

-------------------------------------------------------------------------------
-- Learning, the command, the diagnostics
-------------------------------------------------------------------------------
ns:OnLoad(function(saved) saved.dungeonMaps = saved.dungeonMaps or {} end)

local function entered()
    if not (C_Timer and C_Timer.After) then return end
    C_Timer.After(3, function()
        local ok, name, f = pcall(DM.Learn)
        if ok and name and f and (f.tiles or 0) > 0 and DM.told ~= name then
            DM.told = name
            ns:Print(string.format("the game has a map of %s: /flow dungeonmap shows it%s.", name, (f.bosses or 0) > 0 and ", with its bosses" or ""))
        end
    end)
end
ns:On("PLAYER_ENTERING_WORLD", entered)
ns:On("ZONE_CHANGED_NEW_AREA", entered)

-- (0.35.633) "I still don't see any dungeons in the dungeon map. If I click on any of those dungeons,
-- it just shows nothing. Are these built dynamically ... Or are they supposed to be preloaded?" They're
-- meant to be the game's own maps, found by name. Inside Wailing Caverns the game put you on no map at
-- all. What maps does this client have for dungeons? Every map number is asked once (for the
-- diagnostics): its kind, its name, whether it has a picture. -> { { id, name, kind, art } }
local gameMaps
function DM.GameDungeons(api, upTo)
    if gameMaps and not api then return gameMaps end
    api = api or DM.api
    local out = {}
    if not api.info then return out end
    for id = 1, upTo or DM.SCAN_TO do
        local ok, info = pcall(api.info, id)
        -- (4 a dungeon, 5 a part of one; a map named like a dungeon of any kind counts too)
        if ok and type(info) == "table" and (info.mapType == 4 or info.mapType == 5) then
            local okT, tex = pcall(api.textures or function() return nil end, id, 1)
            out[#out + 1] = { id = id, name = info.name, kind = info.mapType, art = okT and type(tex) == "table" and #tex > 0 }
        end
    end
    if api == DM.api then gameMaps = out end
    return out
end
-- Pure: the diagnostics line for them.
function DM.GameDungeonsLine(list)
    local withArt, names = 0, {}
    for _, m in ipairs(list) do
        if m.art then withArt = withArt + 1 end
        if #names < 40 then names[#names + 1] = string.format("%s %d%s", tostring(m.name), m.id, m.art and "" or " (no picture)") end
    end
    return string.format("  the game's dungeon maps: %d, %d with a picture%s", #list, withArt, #names > 0 and (": " .. table.concat(names, ", ")) or "")
end

function DM.Lines()
    local out = {}
    local name, map = DM.Inside()
    out[#out + 1] = string.format("Flow Dungeon Map: %s", name and string.format("you're in %s, on map %s", name, tostring(map)) or "you're not in a dungeon")
    out[#out + 1] = string.format("  the game's readers: map info %s, map art %s, floors %s, bosses on a map %s, a boss's name %s",
        DM.api.info and "yes" or "NO", (DM.api.layers and DM.api.textures) and "yes" or "NO", DM.api.members and "yes" or "NO",
        DM.api.encounters and "yes" or "NO", DM.api.encounterName and "yes" or "NO")
    local names = {}
    for n in pairs(facts()) do names[#names + 1] = n end
    table.sort(names)
    for _, n in ipairs(names) do out[#out + 1] = "  learned inside: " .. DM.FactLine(n, facts()[n]) end
    local okG, list = pcall(DM.GameDungeons)
    out[#out + 1] = okG and DM.GameDungeonsLine(list) or ("  the game's dungeon maps: couldn't ask (" .. tostring(list) .. ")")
    -- Each dungeon the picker lists: found by its name or not.
    local found, missing = 0, {}
    for _, n in ipairs(DM.AllNames()) do
        if DM.MapFor(n) then found = found + 1 elseif #missing < 25 then missing[#missing + 1] = n end
    end
    out[#out + 1] = string.format("  the picker's dungeons with a game map found by name: %d; none for: %s", found, #missing > 0 and table.concat(missing, ", ") or "-")
    if #names == 0 then out[#out + 1] = "  nothing learned yet (Flow notes what the game has when you walk into a dungeon)" end
    for _, l in ipairs(DM.WalkLines and DM.WalkLines() or {}) do out[#out + 1] = l end
    for _, run in ipairs(DM.RunNames()) do
        local id = DM.MapFor(run)
        local m = id and DM.Read(id) or nil
        out[#out + 1] = string.format("  on your route: %s: %s", run, m and string.format("map %d, %d tile(s), %d floor(s), %d boss(es)", id, #m.textures, #m.floors, #m.bosses) or "no map found by its name")
    end
    return out
end

-- /flow dungeonmap [name]: the window; "/flow dungeonmap print": what the game has.
ns.commands.dungeonmap = function(arg)
    arg = (arg or ""):match("^%s*(.-)%s*$")
    local forget = arg:match("^[Ff]orget%s+(.+)$")
    if forget then
        local done
        for n in pairs(DM.Trails and DM.Trails() or {}) do
            if n:lower() == forget:lower() then done = DM.ForgetWalked(n) and n end
        end
        ns:Print(done and ("forgot where you walked in " .. done .. ": its picture starts again.") or ("no walked picture of \"" .. forget .. "\" to forget."))
        return
    end
    if arg:lower() == "print" then
        for i, l in ipairs(DM.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
        return
    end
    DM:Toggle(arg)
end
ns:Register("help", "dungeonmap", { order = 39, title = "Flow Dungeon Map", lines = {
    "/flow dungeonmap - the game's map of the dungeon you're in (or the run on your route), each floor on a button, with the bosses the game places on it as skulls.",
    "/flow dungeonmap <name> shows another dungeon's. A dungeon's menu (the arrow's menu, Dungeons) has it too. The window's Dungeons button lists every dungeon.",
    "You're marked only when the game says where you are inside; many dungeons don't. /flow dungeonmap print lists what the game has.",
    "A dungeon the game has no picture of is drawn from where you've walked in it, more each run. /flow dungeonmap forget <name> starts one again.",
} })
