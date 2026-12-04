-------------------------------------------------------------------------------
-- Flow - Items/ItemSource.lua
-- Where an item comes from, and how many stack, on its tooltip (0.35.540).
--
-- "It would be super helpful if on the items it said if the item can be
-- purchased at a vendor or if it was a drop. And then it might also be
-- helpful if we showed how many items can fit into a single stack." Playing
-- the auction house the way the people holding walls do starts with things a
-- vendor sells for copper: this says which they are, at a glance, wherever
-- the item shows (your bags, the auction house, a link in chat).
--
-- One line:
--   Sold by Kaga Mistrunner (Thunder Bluff) for 10c, and 3 more vendors; stacks of 20
--   Drops from 12 creatures (Bristleback Hunter ...); stacks of 10
--   Found in 3 kinds of object (Copper Vein ...); doesn't stack
-- From Questie's data (its vendors, the creatures that drop it, the objects
-- it's found in, what it comes out of) and the vendor prices Flow notes at
-- every vendor you open (ns.db.prices); only vendors who sell to your faction
-- are named. How many stack is the game's own number.
-- Setting: "Where an item comes from, on item tooltips" (Gear and Loot).
-------------------------------------------------------------------------------

local _, ns = ...
local IS = {}
ns.itemSource = IS

function IS.On() return not (ns.db and ns.db.settings and ns.db.settings.itemSource == false) end

-- Pure: the line. info: { vendors = { { name, zone } }, price (copper each at a
-- vendor), drops = n, dropName, objects = n, objectName, from = name of what it
-- comes out of, stack = n }; coin(copper) -> text. nil: nothing to say.
function IS.Text(info, coin)
    coin = coin or tostring
    local parts = {}
    local v = info.vendors or {}
    if #v > 0 then
        local first = v[1]
        parts[#parts + 1] = string.format("Sold by %s%s%s%s", tostring(first.name), first.zone and (" (" .. first.zone .. ")") or "",
            info.price and (" for " .. coin(info.price)) or "", #v > 1 and string.format(", and %d more vendor%s", #v - 1, #v > 2 and "s" or "") or "")
    elseif info.price then
        parts[#parts + 1] = "Sold by vendors for " .. coin(info.price)
    end
    if (info.drops or 0) > 0 then
        parts[#parts + 1] = string.format("%s from %d creature%s%s", #parts > 0 and "drops" or "Drops", info.drops, info.drops == 1 and "" or "s",
            info.dropName and (" (" .. info.dropName .. (info.drops > 1 and " ..." or "") .. ")") or "")
    end
    if (info.objects or 0) > 0 then
        parts[#parts + 1] = string.format("%s in %d kind%s of object%s", #parts > 0 and "found" or "Found", info.objects, info.objects == 1 and "" or "s",
            info.objectName and (" (" .. info.objectName .. (info.objects > 1 and " ..." or "") .. ")") or "")
    end
    if info.from then
        parts[#parts + 1] = string.format("%s out of %s", #parts > 0 and "comes" or "Comes", info.from)
    end
    local stack = tonumber(info.stack)
    local stackText = stack and (stack > 1 and string.format("stacks of %d", stack) or "doesn't stack") or nil
    if #parts == 0 then
        return stackText and (stackText:sub(1, 1):upper() .. stackText:sub(2)) or nil
    end
    return table.concat(parts, ", ") .. (stackText and ("; " .. stackText) or "")
end

-------------------------------------------------------------------------------
-- What the data says about one item (kept: an item's sources don't change)
-------------------------------------------------------------------------------
local cache = {}
local function get(kind, id)
    local Q = ns.quests
    if not (Q and Q.QuestieGet) then return nil end
    local ok, r = pcall(Q.QuestieGet, Q, kind, id)
    return ok and type(r) == "table" and r or nil
end
local function zoneName(npc)
    local Q = ns.quests
    local zone = npc and (npc.zoneID or npc.zoneId)
    if not (zone and Q and Q.ZoneName) then return nil end
    local ok, name = pcall(Q.ZoneName, Q, zone)
    return ok and name or nil
end
function IS.Info(id)
    local c = cache[id]
    if c == nil then
        c = {}
        local item = get("GetItem", id)
        if item then
            local mine = UnitFactionGroup and UnitFactionGroup("player")
            local friendly = ns.places and ns.places.FriendlyTo
            c.vendors = {}
            for _, npcId in ipairs(type(item.vendors) == "table" and item.vendors or {}) do
                local npc = get("GetNPC", npcId)
                if npc and npc.name and not (friendly and not friendly(npc.friendlyToFaction, mine)) then
                    c.vendors[#c.vendors + 1] = { name = npc.name, zone = zoneName(npc) }
                end
            end
            local drops = type(item.npcDrops) == "table" and item.npcDrops or {}
            c.drops = #drops
            local d1 = drops[1] and get("GetNPC", drops[1])
            c.dropName = d1 and d1.name or nil
            local objs = type(item.objectDrops) == "table" and item.objectDrops or {}
            c.objects = #objs
            local o1 = objs[1] and get("GetObject", objs[1])
            c.objectName = o1 and o1.name or nil
            local inside = type(item.itemDrops) == "table" and item.itemDrops[1] or nil
            c.from = inside and ns.api.ItemInfo and ns.api.ItemInfo(inside) or nil
        end
        cache[id] = c
    end
    -- (What a vendor charges and how many stack: asked each time, the game may not have had it at first.)
    local out = {}
    for k, v in pairs(c) do out[k] = v end
    out.price = ns.db and ns.db.prices and ns.db.prices[id] or nil
    local A = ns.api
    if A and A.ItemInfo then
        local ok, name, _, _, _, _, _, _, stack = pcall(A.ItemInfo, id)
        if ok and name then out.stack = tonumber(stack) end
    end
    return out
end
IS._Forget = function() wipe(cache) end   -- (tests)

-- (0.35.663) Pure: what it costs at a vendor, a line under Ctrl. "Are we able to show the price to buy the
-- item too, when it is sold by a vendor? Can we show that when CTRL is pressed." The price is the one Flow
-- saw at a vendor (noted at every vendor you open); a vendor-sold thing whose vendor you haven't opened
-- says so. nil: no vendor sells it.
function IS.BuyLine(info, coin)
    coin = coin or tostring
    if info.price then
        return string.format("  To buy from a vendor: %s each%s", coin(info.price),
            #(info.vendors or {}) > 0 and (" (" .. tostring(info.vendors[1].name) .. ")") or "")
    end
    if #(info.vendors or {}) > 0 then
        return "  To buy from a vendor: its price isn't known yet (Flow notes it when you open a vendor that sells it)"
    end
    return nil
end

local function addLine(tt, id)
    if not IS.On() then return end
    local info = IS.Info(id)
    local text = IS.Text(info, ns.Money)
    if text then tt:AddLine(text, 0.7, 0.85, 0.7, true) end
    -- (Line 2: only under Ctrl, IS.BriefOf keeps line 1.)
    local buy = text and IS.BuyLine(info, ns.Money)
    if buy then tt:AddLine(buy, 0.7, 0.85, 0.7, true) end
end
IS._addLine = addLine   -- (tests)

-- (0.35.598) A part of Flow's item tooltip (ItemTip.lua), not a hook of its own.
ns:Register("itemTipPart", "source", { order = 40, write = function(tt, _, id) if id then addLine(tt, id) end end,
    -- (0.35.645) Only how it stacks ("Stacks of 20"): under Ctrl, not in the short tooltip.
    brief = function(lines) return IS.BriefOf(lines) end })

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "gear",
        label = "Where an item comes from, on item tooltips",
        note = "(vendor or drop, and how many stack)",
        tip = "A line on every item's tooltip: who sells it and for how much (from Questie, and the prices Flow notes at vendors), "
            .. "or what it drops from or is found in, and how many fit in one stack.",
        get = function() return IS.On() end,
        set = function(on)
            ns.db.settings = ns.db.settings or {}
            ns.db.settings.itemSource = on and true or false
        end,
    })
end

-- (0.35.645) Pure: the source part's short lines: none when all it says is how the item stacks.
function IS.BriefOf(lines)
    local t = lines and lines[1] and lines[1].text or ""
    if t:find("^Stacks of %d+$") or t == "Doesn't stack" then return {} end
    return { 1 }
end
