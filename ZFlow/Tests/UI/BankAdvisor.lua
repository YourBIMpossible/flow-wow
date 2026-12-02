local _, ns = ...

-- Tests for the bank list's advisor prompt (L6-D follow-up, §111).
-- Owner fault 19 (2026-12-01): the prompt is RETIRED — at the bank it only
-- repeated the list the bank window's own button opens ("Put in your bank
-- for later: ..." was the owner's screenshot complaint). These tests now
-- hold that no prompt is ever raised, whatever the bags hold and whatever
-- the advisor does, and that the list itself still works when asked for.
-- The advisor is the real one (Advisor.Declare(k)); the tests read its
-- List() and count the calls that reach its Add and Remove.

local L, Present = ns.BankList, ns.ItemPresent
local tests = {}
-- Item names carry the game's quality colour (Items/Present.lua, Tint; the
-- colour itself is tested in Tests/Items/ItemColourTests.lua). These tests are
-- about the words, so they read them with the colour taken off.
local plain = ns.ItemPresent.Plain

local INFO = {
    [2589] = { name = "Linen Cloth", quality = 1, sellPrice = 13, classID = 7 },
    [2318] = { name = "Light Leather", quality = 1, sellPrice = 15, classID = 7 },
    [858] = { name = "Lesser Healing Potion", quality = 1, sellPrice = 20, classID = 0 },
}

local function info(item)
    local i = INFO[ns.Items.Id(item) or 0]
    if not i then return nil end
    local out = {}
    for k, v in pairs(i) do out[k] = v end
    return out
end

-- opts: bag (stacks; false: unread), advisor (false: none), setting, noInfo,
-- away (true: the bank is not opened). Start opens the bank unless told
-- not to, so the at-the-bank cases are the default read.
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, {})
    if opts.bag ~= false then c.setBagItems(opts.bag or { { item = 2589, count = 20 }, { item = 2318, count = 4 } }) end
    if not opts.noInfo then
        if type(c.setItemInfo) == "function" then c.setItemInfo(INFO) else c.itemInfo = info end
    end
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    -- The real advisor (UI/Advisor.lua). `prompts[id]` reads its List() live;
    -- `calls` counts what reaches its Add and Remove.
    local calls = { add = 0, remove = 0 }
    local advisor
    local prompts = setmetatable({}, { __index = function(_, id)
        for _, p in ipairs(advisor and advisor.List() or {}) do
            if p.id == id then return { text = p.text, priority = p.priority } end
        end
        return nil
    end })
    if opts.advisor ~= false then
        advisor = ns.Advisor.Declare(k)
        local provided = k.use(ns.Advisor.NAME)
        local add, remove = provided.Add, provided.Remove
        provided.Add = function(...)
            calls.add = calls.add + 1
            if opts.raise then error("advisor add failed") end
            if opts.refuse then return false, "refused" end
            return add(...)
        end
        provided.Remove = function(...)
            calls.remove = calls.remove + 1
            if opts.raise then error("advisor remove failed") end
            return remove(...)
        end
    end
    if opts.setting ~= nil then
        k:Setting({ key = L.SETTING, scope = "char", type = "bool", default = true, label = "Bank list" })
    end
    local api = L.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    if opts.setting == false then k.settings:set(L.SETTING, false) end
    c.fire("PLAYER_ENTERING_WORLD")
    if not opts.away then c.setBankOpen(true) end
    return k, c, api, prompts, calls
end

-- Words changed (sections 340/341): the prompt names the items, not a count of kinds.
tests["bank prompt words: the items by name, or nothing to say"] = function(t)
    t.eq(Present.BankPrompt({ ok = true, rows = { { name = "A", count = 2 }, { name = "B" }, {} }, unread = 0 }),
        "Put these in your bank. You need them later: A x2, B, item not read yet")
    t.eq(Present.BankPrompt({ ok = true, rows = { { name = "Linen Cloth", count = 1 } }, unread = 0 }),
        "Put these in your bank. You need them later: Linen Cloth x1")
    t.eq(Present.BankPrompt({ ok = true, rows = {}, unread = 0 }), nil, "nothing to bank: no prompt")
    t.eq(Present.BankPrompt({ ok = true, rows = {}, unread = 4 }), nil, "can't tell: no prompt, not a guess")
    t.eq(Present.BankPrompt({ ok = false, rows = {} }), nil, "bags not read: no prompt")
    t.eq(Present.BankPrompt(nil), nil)
end

-- Retired (fault 19): at the bank there is no prompt any more, and none
-- away from it either. The id stays named so an old prompt can be read.
tests["bank prompt: at the bank there is no prompt any more (fault 19)"] = function(t)
    local _, _, _, away, awayCalls = start({ away = true })
    t.eq(away[L.PROMPT_ID], nil, "away from the bank: none")
    t.eq(awayCalls.add, 0, "Add is never reached")
    local _, _, _, prompts, calls = start()
    t.eq(L.PROMPT_ID, "l6d.bank")
    t.eq(prompts[L.PROMPT_ID], nil, "at the bank, with things to bank: still none")
    t.eq(calls.add, 0, "Add is never reached at the bank either")
end

-- Retired (fault 19): the prompt does not follow the bags, and none comes
-- or goes with the bank.
tests["bank prompt: it does not follow the bags, and none comes or goes with the bank (fault 19)"] = function(t)
    local _, c, _, prompts, calls = start()
    c.setBagItems({ { item = 2318, count = 4 } })       -- the linen went in
    c.fire(L.BAG_EVENT)
    t.eq(prompts[L.PROMPT_ID], nil)
    c.setBankOpen(false)
    t.eq(prompts[L.PROMPT_ID], nil, "the bank closed: still none")
    c.setBankOpen(true)
    c.setBagItems({ { item = 858, count = 5 } })
    c.fire(L.BAG_EVENT)
    t.eq(prompts[L.PROMPT_ID], nil, "nothing left to bank: still none")
    t.eq(calls.add, 0)
    t.eq(calls.remove, 0, "Remove is never reached either")
end

tests["bank prompt: nothing to bank, bags unread or facts unread: no prompt"] = function(t)
    local _, _, _, p1, calls1 = start({ bag = { { item = 858, count = 5 } } })
    t.eq(p1[L.PROMPT_ID], nil)
    t.eq(calls1.add, 0)
    local _, _, _, p2 = start({ bag = false })
    t.eq(p2[L.PROMPT_ID], nil, "bags not read")
    local _, _, _, p3 = start({ noInfo = true })
    t.eq(p3[L.PROMPT_ID], nil, "item facts not read: not known, so nothing is claimed")
end

tests["bank prompt: bank.list off or on, no prompt (fault 19)"] = function(t)
    local _, _, _, prompts = start({ setting = false })
    t.eq(prompts[L.PROMPT_ID], nil)
    local k, c, _, prompts2, calls2 = start({ setting = true })
    t.eq(prompts2[L.PROMPT_ID], nil, "on: still none")
    k.settings:set(L.SETTING, false)
    c.fire(L.BAG_EVENT)
    t.eq(prompts2[L.PROMPT_ID], nil, "turned off: still none")
    t.eq(calls2.add, 0)
    t.eq(calls2.remove, 0)
end

tests["bank prompt: with no advisor the list still works"] = function(t)
    local k, c, api = start({ advisor = false, away = true })
    t.eq((k:ModuleState(L.NAME)), "started")
    c.setBankOpen(true)
    t.eq(api.shows(), 0, "not asked for: nothing shown (fault 19)")
    t.eq(api.show(), true)
    t.eq(api.shows(), 1, "asked for: shown")
end

tests["bank prompt: an advisor that refuses costs the module nothing (fault 19)"] = function(t)
    local k, c, api, prompts, calls = start({ refuse = true, away = true })
    c.setBankOpen(true)
    t.eq(calls.add, 0, "Add is never reached now, so its refusal is never met")
    t.eq(prompts[L.PROMPT_ID], nil, "nothing was registered")
    t.eq((k:ModuleState(L.NAME)), "started")
    t.eq(api.show(), true)
    t.eq(api.shows(), 1, "the bank list still shows when asked")
end

tests["bank prompt: an advisor that raises on Add and on Remove costs the module nothing (fault 19)"] = function(t)
    local k, c, api, _, calls = start({ raise = true, away = true })
    c.setBankOpen(true)
    t.eq(calls.add, 0, "Add is never reached now, so its raise is never met")
    t.eq((k:ModuleState(L.NAME)), "started")
    t.eq(k.problems:count("handler"), 0, "no handler error")
    t.eq(api.show(), true)
    t.eq(api.shows(), 1, "the bank list still shows when asked")
    c.setBagItems({ { item = 858, count = 5 } })
    c.setBankOpen(false)
    t.eq(calls.remove, 0, "Remove is never reached either")
    t.eq((k:ModuleState(L.NAME)), "started")
end

for name, fn in pairs(tests) do
    tests[name] = function(t)
        return fn(setmetatable({ eq = function(got, want, msg) return t.eq(plain(got), plain(want), msg) end },
            { __index = t }))
    end
end

return tests
