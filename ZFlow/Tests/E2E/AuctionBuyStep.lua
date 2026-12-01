local _, ns = ...

-- The auction buy stop on the quest arrow (parity row C-11, lead section
-- 966 item 2), on the whole add-on loaded on a fake client. A quest item
-- the player saw at the auction house (logged price, no vendor price) is
-- named by the advice (Items/QuestBags.lua); the arrow then points at the
-- auctioneer this character has seen ("learned.places.services", kind
-- auction), ahead of the quest. Look only: nothing is bought or bid.
-- Made-up realm, places and names. Not tested in game.
--
-- Map 1411 is 1000 x 1000 yards; the player at (0.1, 0.5), the auctioneer
-- at (0.2, 0.5), 100 yards east.

local tests = {}

local MAP, AUC = 1411, "Test Auctioneer"
local PAW, GNOLL_Q = 725, 9101
local NOW, REALM = 1700000000, "Realm1-Horde"

local function services()
    return { a1 = { name = AUC, map = MAP, x = 0.2, y = 0.5, kinds = { auction = true }, seen = 10, n = 1 } }
end

-- opts.services: the saved places (nil: the auctioneer); opts.price: false for none logged.
local function boot(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    local history = {}
    if opts.price ~= false then history[PAW] = { h = { NOW - 60, 140 } } end
    c.setSaved(ns.id.accountDB, { layout = { arrowIntroSeen = true },
        learned = { prices = { auctionHistory = { [REALM] = history } } } })
    c.setSaved(ns.id.charDB, { learned = { places = { services = opts.services or services() } } })
    c.setClock(NOW); c.setRealm("Realm1"); c.setFaction("Horde")
    c.setZone(1, MAP); c.setPosition(MAP, 0.1, 0.5); c.setFacing(0)
    c.setMapSize(MAP, 1000, 1000); c.setMapCont(MAP, 1)
    c.setClass("WARRIOR"); c.setLevel(20)
    c.setItemInfo({ [PAW] = { name = "Gnoll Paw", classID = 12 } })
    c.setBagItems({})
    c.setQuestieModule("QuestieDB", { GetQuest = function(id)
        if id == GNOLL_Q then return { ObjectiveData = { { Type = "item", Id = PAW } } } end
        return nil
    end })
    c.setQuestLog({ { id = GNOLL_Q, title = "Gnoll Trouble", complete = false,
                      objectives = { { text = "Gnoll Paw: 3/8" } } } })
    local addon = ns.offline.addon(c)
    c.fire("ADDON_LOADED", ns.id.addon); c.fire("PLAYER_LOGIN"); c.fire("PLAYER_ENTERING_WORLD")
    c.advance(10, 40)
    return c, addon
end

local function lines(c)
    local a = c.arrows[1]
    return a and a.lines or {}
end

local function has(list, text)
    for _, l in ipairs(list) do
        if l == text then return true end
    end
    return false
end

tests["auction buy step: a quest item seen at the auction house points at the auctioneer"] = function(t)
    local c = boot()
    local AB = ns.AuctionBuyStep
    t.ok(type(AB) == "table", "ns.AuctionBuyStep")
    if not AB then return end
    t.eq(lines(c)[1], AB.LABEL .. ": " .. AUC)
    local Q, coin = ns.QuestBags, ns.Prices.Coin
    t.ok(has(lines(c), Q.AUCTION:format(5, "Gnoll Paw", "Gnoll Trouble", coin(140), coin(700))), "the buy words")
end

tests["auction buy step: no price logged gives the quest"] = function(t)
    local c = boot({ price = false })
    t.ok(lines(c)[1] ~= nil and not tostring(lines(c)[1]):find(AUC, 1, true), "no auctioneer line")
end

tests["auction buy step: no auctioneer seen gives the quest"] = function(t)
    local c = boot({ services = {} })
    t.ok(not tostring(lines(c)[1]):find("Auction", 1, true), "no auction step")
end

tests["auction buy step: the setting off drops the step"] = function(t)
    local c, addon = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(lines(c)[1], AB.LABEL .. ": " .. AUC, "on first")
    addon.settings:set(AB.SETTING, false)
    c.advance(10, 40)
    t.ok(lines(c)[1] ~= AB.LABEL .. ": " .. AUC, "off: no step")
end

tests["auction buy step: the objective done drops the step"] = function(t)
    local c = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    c.setQuestLog({ { id = GNOLL_Q, title = "Gnoll Trouble", complete = false,
                      objectives = { { text = "Gnoll Paw: 8/8", done = true } } } })
    c.fire("QUEST_LOG_UPDATE")
    c.advance(10, 40)
    t.ok(lines(c)[1] ~= AB.LABEL .. ": " .. AUC, "nothing left to buy")
end

return tests
