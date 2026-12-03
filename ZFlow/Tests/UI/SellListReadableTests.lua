local _, ns = ...

-- The sell list window made readable (owner, 2026-12-02 ~20:56 PST, two
-- screenshots and his verdict: "This is just as bad as the profession
-- list. This is fucking garbage!" / "All you do is make me work harder"):
-- item names cut to a few letters and some rows showing only an ellipsis;
-- a header saying "1 item to sell" over a window listing the whole bag;
-- fifteen-plus rows whose only reason is "no rule says to sell it", each
-- with a big red "By the rules" button; and a "Sell these" button at the
-- foot of a window that is supposed to be the explanation of an automatic
-- sale, never a gate (fault 23's settled contract).
--
-- What these tests pin, on the module side (the fake records intentions):
--   * a name is whole, or cut at a word end to SellList.NAME_MOST letters
--     with the item itself on the line for the hover — never a bare
--     ellipsis, never empty;
--   * a row's why stands on the line UNDER the name (the item line's
--     sub), not beside it where it starved the name (note stays empty);
--   * the header counts the sell rows, and the sell rows are the only
--     item lines under "To sell";
--   * an item no rule sells gets no row of its own: the "Not sold, and
--     why" section counts such items on one line per reason, and "no
--     rule says to sell it" never stands on an item line;
--   * the selection itself is positive: vendor junk is offered, a useful
--     white consumable with no tick is not;
--   * a protected item's row carries its real reason on its sub line;
--   * the drawn window holds no button at all: no "Sell these" gate
--     stands between the automatic sale and the player;
--   * the per-item tick still stands on the sell and kept rows.
-- Not tested in game.

local L = ns.SellList
local K = ns.Kit
local tests = {}

local FANG, STONE, POTION = 97, 6948, 2001
local INFO = {
    [FANG] = { name = "Broken Fang", quality = 0, sellPrice = 4 },
    [STONE] = { name = "Hearthstone", quality = 1, sellPrice = 0 },
    [POTION] = { name = "Major Healing Potion", quality = 1, sellPrice = 30 },
}
local NONE = { status = ns.Reservations.NONE }

-- The harness of Tests/UI/SellListKit.lua, with auto-sell off: the
-- window and the listing are the subject, not the sale.
local function start(opts)
    opts = opts or {}
    local c = ns.make.fakeClient()
    c.setSaved(ns.id.accountDB, opts.saved or {})
    c.setBagItems(opts.bag or { { item = FANG, count = 3 }, { item = STONE, count = 1 } })
    c.setItemInfo(opts.info or INFO)
    local k = ns.Kernel({}, c)
    ns.Diag.Start(k)
    ns.Reservations.Declare(k)
    k:Setting({ key = L.AUTO_JUNK, scope = "account", type = "bool", default = true, label = "Sell junk automatically" })
    local api = L.Declare(k)
    k:Boot()
    c.fire("ADDON_LOADED", ns.id.addon)
    c.fire("PLAYER_LOGIN")
    c.fire("PLAYER_ENTERING_WORLD")
    k.settings:set(L.AUTO_JUNK, false)
    return k, c, api
end

local function parts(tree)
    local out = {}
    K.Each(tree, function(p) out[#out + 1] = p end)
    return out
end

local function find(tree, kind, text)
    for _, p in ipairs(parts(tree)) do
        if p.kind == kind and (text == nil or p.name == text or p.text == text or p.title == text) then return p end
    end
    return nil
end

local function sectionOf(tree)
    local section, of = nil, {}
    for _, p in ipairs(parts(tree)) do
        if p.kind == "section" then section = p.text end
        if p.kind == "itemLine" then of[p.name] = section end
    end
    return of
end

local LONG = "Formula: Enchant Bracer - Superior Strength"   -- 43 letters
local NOSPACE = "Supercalifragilisticexpialidociouslongname" -- 42, no space

tests["sell list readable: a long name is cut at a word end to the cap, never to an ellipsis"] = function(t)
    local line = L.ItemLine({ key = 3000, name = LONG, count = 1 }, {})
    t.ok(type(line.name) == "string" and line.name ~= "", "a name stands")
    t.ok(line.name ~= "…" and line.name ~= "...", "never a bare ellipsis")
    t.ok(#line.name <= L.NAME_MOST, "within the cap: " .. #line.name)
    t.eq(LONG:sub(1, #line.name), line.name, "a prefix of the whole name")
    if #line.name < #LONG then
        t.eq(LONG:sub(#line.name + 1, #line.name + 1), " ", "cut at a word end")
    end
    t.eq(line.item, 3000, "the item itself is on the line, for the hover that shows the whole name")
end

tests["sell list readable: a name with no spaces is cut to the cap, not left to the draw"] = function(t)
    local line = L.ItemLine({ key = 3001, name = NOSPACE, count = 1 }, {})
    t.ok(#line.name <= L.NAME_MOST, "within the cap: " .. #line.name)
    t.ok(line.name ~= "…" and line.name ~= "", "and not an ellipsis")
    t.eq(NOSPACE:sub(1, #line.name), line.name, "a prefix of the whole name")
end

tests["sell list readable: a short name stands whole"] = function(t)
    local line = L.ItemLine({ key = 3002, name = "Bent Spoon", count = 1 }, {})
    t.eq(line.name, "Bent Spoon")
end

-- A listing in Items/Sell.lua's and SellView's shapes, worded by TreeOf.
local function listing()
    local P = ns.Prices
    return {
        stacks = {},
        list = { ok = true, unread = 0, unsellable = 0,
            total = { known = 12, estimated = 60, unknown = 0 },
            rows = {
                { key = FANG, name = "Broken Fang", count = 3, unit = 4, total = 12, basis = P.OBSERVED },
                { key = 3000, name = "Grey Mystery", count = 2, unit = 30, total = 60,
                  basis = P.ESTIMATED, source = "price list" },
                { key = 3003, name = "Ticked Trinket", count = 1, unit = 9, total = 9,
                  basis = P.OBSERVED, rule = "yourChoice" },
            } },
        kept = { ok = true, rows = {
            { key = STONE, name = "Hearthstone", count = 1, reason = "can't be sold to a merchant" },
        } },
        others = {
            { key = POTION, name = "Major Healing Potion", count = 6, quality = 1,
              reason = L.WHY_NO_RULE, why = "WHY_NO_RULE" },
            { key = 3004, name = "Bent Spoon", count = 1, quality = 1,
              reason = L.WHY_NO_RULE, why = "WHY_NO_RULE" },
        },
        context = { choices = { never = {}, keep = {}, sell = {} } },
        notRead = 0,
    }
end

local ACTION = { choice = function() end }

tests["sell list readable: the why stands under the name, on the sub line"] = function(t)
    local tree = K.Window(L.TreeOf(listing(), nil, nil, ACTION))
    if not tree then t.ok(false, "the kit takes the tree") return end
    local kept = find(tree, "itemLine", "Hearthstone")
    t.ok(kept ~= nil, "the kept row")
    if kept then
        t.eq(kept.sub, "can't be sold to a merchant", "its reason under its name")
        t.eq(kept.note, nil, "nothing beside the name to starve it")
    end
    local guess = find(tree, "itemLine", "Grey Mystery")
    t.ok(guess ~= nil, "the estimated row")
    if guess then
        t.eq(guess.money, nil, "an estimate is never money")
        t.ok(type(guess.sub) == "string" and guess.sub:find("estimate", 1, true) ~= nil,
            "the estimate is labelled under the name: " .. tostring(guess.sub))
        t.eq(guess.note, nil, "nothing beside the name")
    end
    local ticked = find(tree, "itemLine", "Ticked Trinket")
    t.ok(ticked ~= nil, "the ticked row")
    if ticked then t.eq(ticked.sub, "you chose to sell it", "a tick's row says so, under the name") end
    local sold = find(tree, "itemLine", "Broken Fang")
    t.ok(sold ~= nil, "the observed row")
    if sold then
        t.eq(sold.money, 12, "an observed price is money")
        t.eq(sold.sub, nil, "and needs no words under the name")
        t.eq(sold.note, nil, "and none beside it")
    end
end

tests["sell list readable: the header counts the sell rows, and only they stand under To sell"] = function(t)
    local tree = K.Window(L.TreeOf(listing(), nil, nil, ACTION))
    if not tree then t.ok(false, "the kit takes the tree") return end
    local header = find(tree, "header")
    t.ok(header ~= nil, "a header")
    if header then t.eq(header.title, "3 items to sell", "the count of the sell rows") end
    local of = sectionOf(tree)
    local sellLines = 0
    for _, p in ipairs(parts(tree)) do
        if p.kind == "itemLine" and of[p.name] == L.SELL_SECTION then sellLines = sellLines + 1 end
    end
    t.eq(sellLines, 3, "three item lines under " .. L.SELL_SECTION)
    local all = 0
    for _, p in ipairs(parts(tree)) do if p.kind == "itemLine" then all = all + 1 end end
    t.eq(all, 4, "the kept row is the only other item line: the not-sold have none")
end

tests["sell list readable: an item no rule sells has no row; the section counts it on one line"] = function(t)
    local tree = K.Window(L.TreeOf(listing(), nil, nil, ACTION))
    if not tree then t.ok(false, "the kit takes the tree") return end
    t.eq(find(tree, "itemLine", "Major Healing Potion"), nil, "no row for the potion")
    t.eq(find(tree, "itemLine", "Bent Spoon"), nil, "no row for the spoon")
    for _, p in ipairs(parts(tree)) do
        if p.kind == "itemLine" then
            t.ok(p.note ~= L.WHY_NO_RULE and p.sub ~= L.WHY_NO_RULE,
                "the no-rule words never stand on an item line")
        end
    end
    local section, summary = nil, nil
    for _, p in ipairs(parts(tree)) do
        if p.kind == "section" then section = p.text end
        if p.kind == "line" and section == L.OTHER_SECTION then summary = p end
    end
    t.ok(summary ~= nil, "one summary line under " .. L.OTHER_SECTION)
    if summary then
        t.eq(summary.text, "2 items: " .. L.WHY_NO_RULE, "the counted reason")
    end
    -- The same story as text (the fallback panel reads the same lines).
    local lines = L.LinesOf(listing())
    local said = nil
    for _, text in ipairs(lines) do
        if text == "2 items: " .. L.WHY_NO_RULE then said = text end
        t.ok(text:find("Major Healing Potion", 1, true) == nil, "the potion is not listed by name as text either")
    end
    t.ok(said ~= nil, "the text lines count the not-sold the same way")
end

tests["sell list readable: the selection is positive - junk offered, a useful white consumable not"] = function(t)
    local k, c = start({ bag = { { item = FANG, count = 2 }, { item = POTION, count = 6 } } })
    local made = L.Listing(c, k.store, nil, NONE)
    local rows = {}
    if made.list then rows = made.list.rows or {} end
    local offered = {}
    for _, r in ipairs(rows) do offered[r.key] = true end
    t.eq(offered[FANG], true, "the grey is offered on its quality alone")
    t.eq(offered[POTION], nil, "the potion is not offered: no rule positively selects it")
    local other = nil
    for _, o in ipairs(made.others or {}) do if o.key == POTION then other = o end end
    t.ok(other ~= nil and other.why == "WHY_NO_RULE", "it is counted among the not-sold instead")
end

tests["sell list readable: no gate - the drawn window holds no button to press"] = function(t)
    local _, c = start({ bag = { { item = FANG, count = 3 }, { item = STONE, count = 1 } } })
    c.setMerchantOpen(true)
    local win = c.kitWindows().SellList
    t.ok(type(win) == "table", "a kit window drawn")
    if type(win) ~= "table" then return end
    local buttons = 0
    for _, p in ipairs(win.parts) do
        if p.kind == "button" then buttons = buttons + 1 end
    end
    t.eq(buttons, 0, "no button in the window: the sale is automatic, the list only explains it")
    t.eq(win.shown, true, "the explanation still shows")
end

tests["sell list readable: the tick still stands on the rows that carry a decision"] = function(t)
    local made = listing()
    made.context.choices.keep[STONE] = true
    local tree = K.Window(L.TreeOf(made, nil, nil, ACTION))
    if not tree then t.ok(false, "the kit takes the tree") return end
    local sold = find(tree, "itemLine", "Broken Fang")
    t.ok(sold ~= nil and type(sold.tick) == "table", "a tick on the sell row")
    if sold and sold.tick then t.eq(sold.tick.state, nil, "unticked: the rules decide") end
    local kept = find(tree, "itemLine", "Hearthstone")
    t.ok(kept ~= nil and type(kept.tick) == "table", "a tick on the kept row")
    if kept and kept.tick then t.eq(kept.tick.state, "keep", "the player's keep tick, in its state") end
end

return tests
