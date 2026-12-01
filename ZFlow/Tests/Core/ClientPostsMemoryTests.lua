-- c.watchAuctionPosts(fn) and c.addonMemory() (the lead reads asked for by
-- FLOW-PARITY E-36, Items/Posting.lua, and F-07, the performance report;
-- Flow b657e6e5 Modules/Items/Posting.lua :145-185 and Modules/Perf.lua
-- :91-99). The real client over a hand-built environment. LOOK ONLY: the
-- post is the player's own; nothing here posts, confirms or cancels.
-- Both reads are first guesses, not seen in game on 16001.
-- Red before the code: neither function on either client.
local _, ns = ...

local SECRET = {}

-- env.post(...) / env.postCommodity(...) is the player's own post call.
local function postEnv(opts)
    opts = opts or {}
    local env = { asked = {} }
    env.issecretvalue = function(v) return v == SECRET end
    env.C_Item = { GetItemID = function(loc) return loc.id end }
    env.C_AuctionHouse = {
        PostItem = function() env.posted = (env.posted or 0) + 1 end,
        PostCommodity = function() env.posted = (env.posted or 0) + 1 end,
        CalculateItemDeposit = function(loc, duration, quantity)
            env.asked[#env.asked + 1] = { "item", loc.id, duration, quantity }
            if opts.raise then error("no") end
            return opts.deposit or 150
        end,
        CalculateCommodityDeposit = function(id, duration, quantity)
            env.asked[#env.asked + 1] = { "commodity", id, duration, quantity }
            return opts.deposit or 40
        end,
    }
    if not opts.noHook then
        env.hooksecurefunc = function(tbl, name, hook)
            local old = tbl[name]
            tbl[name] = function(...)
                local r = old(...)
                hook(...)
                return r
            end
        end
    end
    function env.post(...) return env.C_AuctionHouse.PostItem(...) end
    function env.postCommodity(...) return env.C_AuctionHouse.PostCommodity(...) end
    return env
end

return {
    ["c.watchAuctionPosts: the player's item post tells the item, the game's deposit and how many"] = function(t)
        local env = postEnv()
        local c = ns.make.client(env)
        if type(c.watchAuctionPosts) ~= "function" then return t.ok(false, "no c.watchAuctionPosts") end
        local seen = {}
        t.eq(c.watchAuctionPosts(function(id, deposit, count, kind) seen[#seen + 1] = { id, deposit, count, kind } end),
            true)
        env.post({ id = 2589 }, 2, 3, nil, 500)
        t.eq(env.posted, 1, "the game's own call ran")
        t.eq(seen, { { 2589, 150, 3, "item" } })
        t.eq(env.asked[1], { "item", 2589, 2, 3 })
    end,

    ["c.watchAuctionPosts: a commodity post asks the commodity deposit"] = function(t)
        local env = postEnv()
        local c = ns.make.client(env)
        if type(c.watchAuctionPosts) ~= "function" then return t.ok(false, "no c.watchAuctionPosts") end
        local seen = {}
        c.watchAuctionPosts(function(id, deposit, count, kind) seen[#seen + 1] = { id, deposit, count, kind } end)
        env.postCommodity({ id = 2770 }, 1, 20, 12)
        t.eq(seen, { { 2770, 40, 20, "commodity" } })
        t.eq(env.asked[1], { "commodity", 2770, 1, 20 })
    end,

    ["c.watchAuctionPosts: a deposit the game will not say is nil, never made up"] = function(t)
        local seen = {}
        local function note(id, deposit, count) seen[#seen + 1] = { id = id, deposit = deposit, count = count } end
        local env = postEnv({ raise = true })
        local c = ns.make.client(env)
        if type(c.watchAuctionPosts) ~= "function" then return t.ok(false, "no c.watchAuctionPosts") end
        c.watchAuctionPosts(note)
        env.post({ id = 7 }, 2, 1, nil, 9)
        t.eq(seen[1].id, 7)
        t.eq(seen[1].deposit, nil, "raised")
        env = postEnv({ deposit = SECRET })
        ns.make.client(env).watchAuctionPosts(note)
        env.post({ id = 8 }, 2, 1, nil, 9)
        t.eq(seen[2].deposit, nil, "hidden")
        env = postEnv({ deposit = -3 })
        ns.make.client(env).watchAuctionPosts(note)
        env.post({ id = 9 }, 2, 0, nil, 9)
        t.eq(seen[3].deposit, nil, "below zero")
        t.eq(seen[3].count, nil, "no whole count above zero")
    end,

    ["c.watchAuctionPosts: an item with no readable ID is not told; a watcher's error stays here"] = function(t)
        local env = postEnv()
        local c = ns.make.client(env)
        if type(c.watchAuctionPosts) ~= "function" then return t.ok(false, "no c.watchAuctionPosts") end
        local n = 0
        c.watchAuctionPosts(function() error("mine") end)
        c.watchAuctionPosts(function() n = n + 1 end)
        env.post({ id = SECRET }, 2, 1, nil, 9)
        env.post({}, 2, 1, nil, 9)
        t.eq(n, 0)
        env.post({ id = 5 }, 2, 1, nil, 9)
        t.eq(n, 1, "the second watcher is still told, once")
        t.eq(env.posted, 3)
    end,

    ["c.watchAuctionPosts: nil with no hook, no auction house or no function"] = function(t)
        if type(ns.make.client({}).watchAuctionPosts) ~= "function" then return t.ok(false, "no c.watchAuctionPosts") end
        t.eq(ns.make.client(postEnv({ noHook = true })).watchAuctionPosts(function() end), nil)
        t.eq(ns.make.client({ hooksecurefunc = function() end }).watchAuctionPosts(function() end), nil)
        t.eq(ns.make.client(postEnv()).watchAuctionPosts("x"), nil)
    end,

    ["c.addonMemory: this add-on's memory in KB, counted afresh at the ask"] = function(t)
        if type(ns.make.client({}).addonMemory) ~= "function" then return t.ok(false, "no c.addonMemory") end
        local updates, asked = 0, nil
        local group = {
            UpdateAddOnMemoryUsage = function() updates = updates + 1 end,
            GetAddOnMemoryUsage = function(name)
                asked = name
                return 2048.5
            end,
        }
        t.eq(ns.make.client({ C_AddOns = group }).addonMemory(), 2048.5)
        t.eq(updates, 1)
        t.eq(asked, ns.id.addon)
        t.eq(ns.make.client({ UpdateAddOnMemoryUsage = group.UpdateAddOnMemoryUsage,
            GetAddOnMemoryUsage = function() return 12 end }).addonMemory(), 12, "the bare globals")
    end,

    ["c.addonMemory: nil when the client has no read, it raised, or the answer is odd"] = function(t)
        if type(ns.make.client({}).addonMemory) ~= "function" then return t.ok(false, "no c.addonMemory") end
        t.eq(ns.make.client({}).addonMemory(), nil)
        t.eq(ns.make.client({ GetAddOnMemoryUsage = function() error("no") end }).addonMemory(), nil)
        t.eq(ns.make.client({ GetAddOnMemoryUsage = function() return "x" end }).addonMemory(), nil)
        t.eq(ns.make.client({ GetAddOnMemoryUsage = function() return -1 end }).addonMemory(), nil)
        t.eq(ns.make.client({ issecretvalue = function(v) return v == SECRET end,
            GetAddOnMemoryUsage = function() return SECRET end }).addonMemory(), nil)
    end,

    ["c.luaMemory: Lua's own count in KB; nil when missing, raised or odd"] = function(t)
        if type(ns.make.client({}).luaMemory) ~= "function" then return t.ok(false, "no c.luaMemory") end
        local asked
        t.eq(ns.make.client({ collectgarbage = function(what)
            asked = what
            return 4096.25
        end }).luaMemory(), 4096.25)
        t.eq(asked, "count")
        t.eq(ns.make.client({}).luaMemory(), nil)
        t.eq(ns.make.client({ collectgarbage = function() error("no") end }).luaMemory(), nil)
        t.eq(ns.make.client({ collectgarbage = function() return "x" end }).luaMemory(), nil)
        local c = ns.make.fakeClient()
        t.eq(c.luaMemory(), nil)
        c.setLuaMemory(100)
        t.eq(c.luaMemory(), 100)
    end,

    ["c.targetLevel: the target's level, -1 for a skull; nil for anything else"] = function(t)
        if type(ns.make.client({}).targetLevel) ~= "function" then return t.ok(false, "no c.targetLevel") end
        local asked
        local function with(answer)
            return ns.make.client({ issecretvalue = function(v) return v == SECRET end,
                UnitLevel = function(unit)
                    asked = unit
                    if answer == "raise" then error("no") end
                    return answer
                end }).targetLevel()
        end
        t.eq(with(23), 23)
        t.eq(asked, "target")
        t.eq(with(-1), -1, "a skull")
        t.eq(with(0), nil, "no target")
        t.eq(with(2.5), nil)
        t.eq(with("x"), nil)
        t.eq(with(SECRET), nil)
        t.eq(with("raise"), nil)
        t.eq(ns.make.client({}).targetLevel(), nil)
        local c = ns.make.fakeClient()
        t.eq(c.targetLevel(), nil)
        c.setTargetLevel(-1)
        t.eq(c.targetLevel(), -1)
    end,

    ["fake client: a played post tells the watchers; memory is unknown until set"] = function(t)
        local c = ns.make.fakeClient()
        if type(c.watchAuctionPosts) ~= "function" then return t.ok(false, "no fake c.watchAuctionPosts") end
        local seen = {}
        t.eq(c.watchAuctionPosts(function(id, deposit, count, kind) seen[#seen + 1] = { id, deposit, count, kind } end),
            true)
        c.auctionPost(2589, 150, 3)
        c.auctionPost(2770, nil, 20, "commodity")
        t.eq(seen[1], { 2589, 150, 3, "item" })
        t.eq(seen[2][1], 2770)
        t.eq(seen[2][2], nil)
        t.eq(seen[2][4], "commodity")
        t.eq(c.addonMemory(), nil)
        c.setAddonMemory(512)
        t.eq(c.addonMemory(), 512)
        c.setAuctionHouse(false)
        t.eq(c.watchAuctionPosts(function() end), nil)
    end,
}
