-- Straight to the shop (0.35.468).
--
-- "It'd be nice if we just automatically opened the interaction thing where it
-- says, I would like to buy from you. And if the user doesn't want that, they
-- can just hold Control, just like on some of the other interactive menus ...
-- If the user holds Control, we don't do anything. It's like the safety
-- mechanism."
--
-- Some vendors greet you with a list of things to say, one of them their
-- shop. Flow picks that line for you, so the shop (and the Flow Seller) opens
-- at once. It leaves the list alone when:
--   * you hold Ctrl or Shift as you click the vendor (the same keys that keep
--     Flow from accepting quests: AutoTurnIn.lua);
--   * the vendor has a quest for you or one of yours to hand in (those come
--     first: Flow's quest handling, or you, decide);
--   * the list also offers something you may have come for instead: to make
--     the inn your home, a trainer, a flight, the bank, the auction house, a
--     battlemaster. A plain line of talk beside the shop doesn't stop it.
-- Off: "Open a vendor's shop as soon as you talk to them" (Flow Settings,
-- Bags, Vendors and Bank), or /flow vendortalk off.

local _, ns = ...
local VT = {}
ns.vendorTalk = VT

-- The game's icons for the lines of a greeting (file IDs), and their older type names.
VT.VENDOR_ICONS = { [132060] = true }                     -- VendorGossipIcon
VT.OTHER_ICONS = { [132052] = "inn", [132058] = "trainer", [132057] = "flight", [132050] = "bank",
                   [132051] = "battlemaster", [528409] = "auction", [136458] = "petition", [132059] = "unlearn" }
VT.OTHER_TYPES = { binder = "inn", trainer = "trainer", taxi = "flight", banker = "bank", battlemaster = "battlemaster",
                   auctioneer = "auction", petition = "petition", unlearn = "unlearn", tabard = "tabard" }
VT.SHOP_WORDS = { "buy from you", "browse your goods", "browse your wares", "see your wares", "what do you have for sale", "like to buy" }

function VT.On() return not (ns.db and ns.db.sell and ns.db.sell.vendorTalk == false) end

-- Pure: is a line the vendor's shop? o: { icon = fileID, type = "vendor", name = its words }
function VT.IsShop(o)
    if type(o) ~= "table" then return false end
    if o.type == "vendor" or VT.VENDOR_ICONS[o.icon or 0] then return true end
    local words = type(o.name) == "string" and o.name:lower() or ""
    for _, w in ipairs(VT.SHOP_WORDS) do
        if words:find(w, 1, true) then return true end
    end
    return false
end
-- Pure: is a line something else you may have come for?
function VT.IsOther(o)
    if type(o) ~= "table" then return nil end
    return VT.OTHER_TYPES[o.type or ""] or VT.OTHER_ICONS[o.icon or 0]
end

-- Pure: the line to pick, or nil and why not.
--   options: the greeting's lines; quests: how many quests it offers or takes;
--   paused: Ctrl or Shift is held; on: the setting
function VT.Pick(options, quests, paused, on)
    if on == false then return nil, "off" end
    if paused then return nil, "Ctrl or Shift held" end
    if (quests or 0) > 0 then return nil, "a quest here comes first" end
    local shop, n = nil, 0
    for _, o in ipairs(options or {}) do
        local other = VT.IsOther(o)
        if other then return nil, "the list also offers: " .. other end
        if VT.IsShop(o) then shop, n = shop or o, n + 1 end
    end
    if not shop then return nil, "no shop in the list" end
    if n > 1 then return nil, "more than one shop in the list" end
    return shop
end

-- The greeting as it is now: its lines, and how many quests it has.
function VT.Read()
    local options, quests = {}, 0
    local G = C_GossipInfo
    if G and G.GetOptions then
        for _, o in ipairs(G.GetOptions() or {}) do
            options[#options + 1] = { id = o.gossipOptionID, index = o.orderIndex, name = o.name, icon = o.icon, type = o.type }
        end
        quests = #(G.GetAvailableQuests and G.GetAvailableQuests() or {}) + #(G.GetActiveQuests and G.GetActiveQuests() or {})
    elseif GetGossipOptions then
        local raw = { GetGossipOptions() }   -- (older clients: words, type, words, type, ...)
        for k = 1, #raw, 2 do options[#options + 1] = { index = (k + 1) / 2, name = raw[k], type = raw[k + 1] } end
        quests = (GetNumGossipAvailableQuests and GetNumGossipAvailableQuests() or 0) + (GetNumGossipActiveQuests and GetNumGossipActiveQuests() or 0)
    end
    return options, quests
end

VT.last = nil   -- what Flow did at the last greeting (for /flow vendortalk)
ns:On("GOSSIP_SHOW", function()
    local AT = ns.autoTurnIn
    local paused = AT and AT.Paused and AT.Paused() or false
    local options, quests = VT.Read()
    local pick, why = VT.Pick(options, quests, paused, VT.On())
    VT.last = pick and ("opened the shop: " .. tostring(pick.name)) or ("left alone: " .. tostring(why))
    if not pick then return end
    ns:Log("vendor", "talk: opening the shop (\"" .. tostring(pick.name) .. "\"); hold Ctrl to see the list instead")
    local G = C_GossipInfo
    if G and G.SelectOption and pick.id then
        G.SelectOption(pick.id)
    elseif SelectGossipOption and pick.index then
        SelectGossipOption(pick.index)
    end
end)

ns.commands.vendortalk = function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then
        ns.db.sell.vendorTalk = (arg == "on")
    end
    ns:Print(string.format("open a vendor's shop as soon as you talk to them: %s (hold Ctrl as you click the vendor to see their list instead). Last greeting: %s",
        VT.On() and "on" or "off", tostring(VT.last or "none this session")))
end

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "bags",
        label = "Open a vendor's shop as soon as you talk to them",
        note = "(hold Ctrl to see their other lines)",
        tip = "A vendor who greets you with a list of things to say: Flow picks the shop for you. Not when they have a quest for you, or the list also offers an inn, a trainer, a flight, the bank or the auction house. Hold Ctrl or Shift as you click the vendor and Flow leaves the list alone.",
        get = function() return VT.On() end,
        set = function(on) ns.db.sell.vendorTalk = on and true or false end,
    })
end
