local _, ns = ...

-- The auction buy stop on the quest arrow (parity row C-11, lead section
-- 966 item 2), on the whole add-on loaded on a fake client. A quest item
-- the player saw at the auction house (logged price, no vendor price) is
-- named by the advice (Items/QuestBags.lua); the auctionBuyStep module then
-- gives a step at the auctioneer this character has seen
-- ("learned.places.services", kind auction). The first tests read the
-- module's Step; the last ones read the quest arrow, which asks for it
-- after the trainer stops and before a flight path to learn (UI/Arrow.lua).
-- Look only: nothing is bought or bid.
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

-- The module's step label, or nil.
local function label(addon)
    local ok, api = pcall(addon.use, "auctionBuyStep")
    if not ok or type(api) ~= "table" or type(api.Step) ~= "function" then return nil end
    local s = api.Step()
    if type(s) ~= "table" then return nil end
    return s.label, s
end


tests["auction buy step: a quest item seen at the auction house points at the auctioneer"] = function(t)
    local _, addon = boot()
    local AB = ns.AuctionBuyStep
    t.ok(type(AB) == "table", "ns.AuctionBuyStep")
    if not AB then return end
    local l, s = label(addon)
    t.eq(l, AB.LABEL .. ": " .. AUC)
    local Q, coin = ns.QuestBags, ns.Prices.Coin
    t.eq(s and s.detail, Q.AUCTION:format(5, "Gnoll Paw", "Gnoll Trouble", coin(140), coin(700)), "the buy words")
end

tests["auction buy step: no price logged gives the quest"] = function(t)
    local _, addon = boot({ price = false })
    t.eq(label(addon), nil, "no auction step")
end

tests["auction buy step: no auctioneer seen gives the quest"] = function(t)
    local _, addon = boot({ services = {} })
    t.eq(label(addon), nil, "no auction step")
end

tests["auction buy step: the setting off drops the step"] = function(t)
    local c, addon = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(label(addon), AB.LABEL .. ": " .. AUC, "on first")
    addon.settings:set(AB.SETTING, false)
    c.advance(10, 40)
    t.eq(label(addon), nil, "off: no step")
end

tests["auction buy step: C-11 delta, too little money for one gives no step"] = function(t)
    local c, addon = boot()
    c.setMoney(100)
    c.advance(10, 40)
    t.eq(label(addon), nil, "100 copper, one costs 140")
end

tests["auction buy step: the objective done drops the step"] = function(t)
    local c, addon = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    c.setQuestLog({ { id = GNOLL_Q, title = "Gnoll Trouble", complete = false,
                      objectives = { { text = "Gnoll Paw: 8/8", done = true } } } })
    c.fire("QUEST_LOG_UPDATE")
    c.advance(10, 40)
    t.eq(label(addon), nil, "nothing left to buy")
end

local function lines(c)
    local a = c.arrows[1]
    if a and type(a.lines) == "table" then return a.lines end
    return {}
end

local function has(list, text)
    for _, l in ipairs(list) do
        if l == text then return true end
    end
    return false
end

tests["auction buy step: the quest arrow points at the auctioneer ahead of the quest"] = function(t)
    local c = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(c.arrows[1] and c.arrows[1].shown, true, "the quest arrow is shown")
    t.eq(lines(c)[1], AB.LABEL .. ": " .. AUC)
    local Q, coin = ns.QuestBags, ns.Prices.Coin
    t.ok(has(lines(c), Q.AUCTION:format(5, "Gnoll Paw", "Gnoll Trouble", coin(140), coin(700))), "the buy words")
end

tests["auction buy step: the setting off gives the quest arrow its quest back"] = function(t)
    local c, addon = boot()
    local AB = ns.AuctionBuyStep
    if not AB then return t.ok(false, "no module") end
    t.eq(lines(c)[1], AB.LABEL .. ": " .. AUC, "on first")
    addon.settings:set(AB.SETTING, false)
    c.advance(10, 40)
    t.ok(lines(c)[1] ~= AB.LABEL .. ": " .. AUC, "off: no auction stop")
end

return tests
