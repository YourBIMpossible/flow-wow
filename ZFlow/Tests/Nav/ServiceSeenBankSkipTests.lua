-- Tests for the banker straight-to-bank pick of ZFlow/Nav/ServiceSeen.lua
-- (owner ask, 2026-12-01): when the player talks to a banker, the talk
-- window's bank option is picked for them the moment it appears, so the
-- bank opens without the "I would like to look at my bank interface"
-- step. The pick goes through the client's pick call
-- (c.gossipSelect(id)); the harness sets a recording one of its own on
-- the fake here, and takes the fake's own away for the no-pick-call
-- test; with no such call the module is inert. Made-up
-- npcs and options, test only. Not tested in game.
local _, ns = ...

local S = ns.ServiceSeen
local tests = {}

local BANKER = { guid = "Creature-0-1-2-3-88-0", name = "Banker Test" }
local BANK_OPTION = { id = 12, type = "banker", name = "I would like to look at my bank interface." }

-- opts: npc, options (false: the client has no gossip read), select
-- (false: the client has no pick call), selectMode ("ok" | "refuse" |
-- "raise"), bankOpen (what bankOpen() answers; nil: the fake's own).
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    c.setSaved(ns.id.charDB, opts.char or {})
    c.setClock(5000)
    c.setZone(1, 1411)
    c.setPosition(1411, 0.5, 0.25)
    local held = { picks = {}, reads = 0 }
    c.serviceNpc = function() return opts.npc end
    if opts.options ~= false then
        c.gossipOptions = function()
            held.reads = held.reads + 1
            if opts.optionsRaise then error("the gossip read broke") end
            return opts.options
        end
    end
    if opts.select == false then
        -- The fake carries a pick call of its own (the wired client
        -- need): a client with no pick call is made by taking it away —
        -- leaving it in place would let the pick happen and the inert
        -- test below would lie.
        c.gossipSelect = nil
    else
        c.gossipSelect = function(id)
            held.picks[#held.picks + 1] = id
            if opts.selectMode == "raise" then error("the pick broke") end
            if opts.selectMode == "refuse" then return false end
            return true
        end
    end
    if opts.bankOpen ~= nil then c.bankOpen = function() return opts.bankOpen end end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    local w = S.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    return k, c, w, held
end

local function places(c)
    local root = c.saved(ns.id.charDB)
    root = type(root) == "table" and root.learned or nil
    root = type(root) == "table" and root.places or nil
    return type(root) == "table" and root.services or nil
end

tests["bank skip: the names are the ones agreed"] = function(t)
    t.eq(S.BANK_SETTING, "nav.bankStraightAway")
    local k = start({})
    local row = k.settings:row(S.BANK_SETTING)
    t.ok(row ~= nil, "the setting row is declared")
    if row then
        t.eq(row.label, "Open the bank straight away")
        t.eq(row.default, true)
        t.eq(row.type, "bool")
        t.eq(row.group, "bags")
    end
    t.eq(k.settings:get(S.BANK_SETTING), true, "on until the player switches it off")
end

tests["bank skip: the option rule takes the one banker option, by its game type alone"] = function(t)
    t.eq(S.BankOption({ { id = 11, type = "gossip" }, BANK_OPTION }), BANK_OPTION)
    -- The words are never read: a bank in the text with another type is
    -- not the bank option, and the bank option needs no bank in its text.
    t.eq(S.BankOption({ { id = 11, type = "gossip", name = "Tell me about the bank robbery." } }), nil)
    t.eq(S.BankOption({ { id = 9, type = "banker", name = "Show me the vault." } }),
        { id = 9, type = "banker", name = "Show me the vault." })
    t.eq(S.BankOption({}), nil)
    t.eq(S.BankOption(nil), nil)
    t.eq(S.BankOption("banker"), nil)
end

tests["bank skip: the option rule refuses two bank options and one with no id"] = function(t)
    local a = { id = 12, type = "banker" }
    local b = { id = 13, type = "banker" }
    t.eq(S.BankOption({ a, b }), nil, "two bank options disagree: neither is picked")
    t.eq(S.BankOption({ { type = "banker" } }), nil, "no id: there is nothing to pick by")
    t.eq(S.BankOption({ { type = "banker", id = "12" } }), nil, "an id that is no number is no id")
end

tests["bank skip: a banker's bank option is picked the moment the talk opens"] = function(t)
    local k, c, w, held = start({ npc = BANKER,
        options = { { id = 11, type = "gossip", name = "Tell me a story." }, BANK_OPTION } })
    t.eq(w.bankLast(), nil, "nothing picked before the first talk")
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { 12 }, "the bank option's own id is picked, once")
    t.eq(w.bankLast(), { kind = "bankSkip", ok = true, id = 12 })
    -- The sighting is still saved, as before.
    t.eq(places(c)[BANKER.guid].kinds, { banker = true })
    t.eq(k.problems:count(), 0)
end

tests["bank skip: an npc who only mentions a bank is never picked"] = function(t)
    local k, c, w, held = start({ npc = { guid = "Creature-0-1-2-3-99-0", name = "Quest Giver" },
        options = { { id = 21, type = "gossip", name = "I would like to look at my bank interface." },
                    { id = 22, type = "gossip", name = "The bank was robbed, traveller." } } })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: with no pick call on the client, nothing happens and nothing breaks"] = function(t)
    local k, c, w = start({ npc = BANKER, options = { BANK_OPTION }, select = false })
    c.fire("GOSSIP_SHOW")
    t.eq(w.bankLast(), nil, "inert: no pick was even attempted")
    t.eq(places(c)[BANKER.guid].kinds, { banker = true }, "the sighting is still saved")
    t.eq(k.problems:count(), 0)
end

tests["bank skip: with the setting off, talking to a banker is the plain game"] = function(t)
    local k, c, w, held = start({ npc = BANKER, options = { BANK_OPTION } })
    k.settings:set(S.BANK_SETTING, false)
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: two bank options in one talk — neither is picked"] = function(t)
    local k, c, w, held = start({ npc = BANKER,
        options = { { id = 12, type = "banker" }, { id = 13, type = "banker" } } })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: a bank option with no id is not picked"] = function(t)
    local k, c, w, held = start({ npc = BANKER, options = { { type = "banker", name = "Bank" } } })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: a refused pick leaves the talk window exactly as it was"] = function(t)
    local k, c, w, held = start({ npc = BANKER, options = { BANK_OPTION }, selectMode = "refuse" })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { 12 }, "the pick was asked for once")
    t.eq(w.bankLast().ok, false, "and the refusal is the whole result: nothing else was done")
    t.eq(places(c)[BANKER.guid].kinds, { banker = true })
    t.eq(k.problems:count(), 0)
end

tests["bank skip: a pick that raises is caught and reported as not picked"] = function(t)
    local k, c, w = start({ npc = BANKER, options = { BANK_OPTION }, selectMode = "raise" })
    c.fire("GOSSIP_SHOW")
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: while the bank is already open, nothing is picked again"] = function(t)
    local k, c, w, held = start({ npc = BANKER, options = { BANK_OPTION }, bankOpen = true })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(w.bankLast().ok, false)
    t.eq(k.problems:count(), 0)
end

tests["bank skip: a second talk with the bank closed picks again, once"] = function(t)
    local k, c, _, held = start({ npc = BANKER, options = { BANK_OPTION }, bankOpen = false })
    c.fire("GOSSIP_SHOW")
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, { 12, 12 }, "one pick per talk; no state is carried between talks")
    t.eq(k.problems:count(), 0)
end

tests["bank skip: a gossip read that raises picks nothing and breaks nothing"] = function(t)
    local k, c, _, held = start({ npc = BANKER, options = { BANK_OPTION }, optionsRaise = true })
    c.fire("GOSSIP_SHOW")
    t.eq(held.picks, {})
    t.eq(k.problems:count(), 0)
end

return tests
