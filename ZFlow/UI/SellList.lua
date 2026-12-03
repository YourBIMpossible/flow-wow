-- Sell list (L6-A): while a merchant window is open, a window lists what
-- Z-Flow would sell (Items/Sell.lua with Disposition's rules), and below it
-- what is kept and why.
--
-- The window is one of the shared window kit's (UI/Kit.lua, lead sections
-- 287, 291 item 3 and 303): an item line for each row, with its icon, its
-- name in the item's quality colour, its count and its price as coins. A
-- price shows as coins only when it was observed; an estimate or a price
-- nobody has seen is a note in Items/Present.lua's own words (F-085). The
-- footer holds the observed total and an empty slot, SellList.SLOT. A
-- client that cannot draw the kit gets the same listing as text on a
-- plain panel.
--
-- READABLE (owner, 2026-12-02 ~20:56 PST, two screenshots: item names
-- cut to a few letters and some rows showing only an ellipsis; a header
-- whose count the window below it contradicted; fifteen-plus rows whose
-- only reason was "no rule says to sell it", each with a big red tick
-- button; and a "Sell these" button at the foot): a row's name has the
-- name line to itself — cut at a word end past SellList.NAME_MOST
-- letters, the whole name on the item's hover — and its why stands
-- UNDER it, on the item line's sub. The items no rule sells have no
-- rows of their own: the "Not sold, and why" section counts them, one
-- line per reason. And there is no button: the "Sell these" button the
-- fault 23 design had already retired (Items/SellThese.lua's own
-- header says so) is gone from the composition, so nothing in the
-- window is a gate. The runner is started by the merchant opening (the
-- automatic sale) and by nothing else; what a run did is the note at
-- the head of the list.
--
-- FAULT 23 (owner, 2026-12-01, revised the same evening): the sale is
-- AUTOMATIC as well. When a merchant opens, the visit's listing is
-- worked out and — unless the player turned it off — its junk is sold
-- by itself through the same runner, as upstream Flow did it; with
-- "sell.autoAll" on, the rest of the sell rows too, up to 12 stacks.
-- The window is the explanation, never a gate: it shows what will be
-- sold and, below, what is kept and why; no click is ever needed for
-- the sale, and the sale does not wait for the window (it runs with
-- "vendor.list" off too, from a listing worked out without drawing).
-- What G2 (lead section 402 item 9) made say-only is gone: the module
-- no longer says "sells nothing by itself", because it does sell. The
-- protections are absolute (SellList.ProtectedKeys): the player's
-- never-sell and keep choices, what the reservations hold, quest
-- items and kept gear are never sold by the automatic run, whatever
-- their quality; when the reservations are not known, nothing is
-- sold and the player is told why, once, in chat.
--
--   SellList.Lines(client, store, grants, r) -> lines   one listing as text;
--                                     r missing: unavailable (SR-3)
--   SellList.TreeOf(listing, client, id, action): action (optional) =
--                                     { note = { text, tone } shown first
--                                     in the list, sold = lines of what a
--                                     run sold this visit, keep = the
--                                     C-32 keep writes, choice = the
--                                     per-item tick's cycle }
--   SellList.Tree(client, store, grants, r, id) -> a Kit.Window spec of the
--                                     same listing. id: the identity for
--                                     the title (default ns.id)
--   SellList.Listing(client, store, grants, r) -> one listing, worked out
--                                     once; LinesOf(listing) and
--                                     TreeOf(listing, client, id) word it
--   SellList.Switches(get)        -> junkOn, allOn   the auto-sell switches
--   SellList.ProtectedKeys(bag, context, grants) -> { [key] = true }
--                                     what a visit must never sell by itself
--   SellList.Declare(k)           -> api       declares the module on kernel k
--     api.last()   the lines of the last listing, nil before the first
--     api.shows()  how many listings were made since the start
--     api.show()   lists now and shows the window, when asked for: only
--                  while a merchant window is open. -> true, or false and why
--     api.window() the kit window's handle (h.slot(SellList.SLOT) is the
--                  footer's slot), nil when the kit did not draw
--   ns.use(SellList.NAME) -> { Last = api.last, Shows = api.shows,
--                              Show = api.show, Window = api.window }
--   Show() is for the merchant window's Z-Flow button (UI/WindowButtons.lua):
--   the player asked, so it shows even with "vendor.list" off; that setting
--   only governs showing by itself when a merchant opens.
--
-- Settings: "vendor.list" (bool, on by default) governs the window
-- showing by itself when a merchant opens; "sell.autoJunk" (on unless
-- turned off) and "sell.autoAll" (only when turned on) govern the
-- automatic sale, which does not depend on the window at all.
--
-- Reads (through the injected client):
--   client.watchMerchant / MERCHANT_SHOW / MERCHANT_CLOSED   the window
--   client.bagItems()                                        the bag stacks
--   client.itemInfo(item)    CLIENT NEED: name, quality, sell price, class
--   client.itemTexture(item)   the item's icon: a texture name or file number
--   client.kitWindow(id, tree, extra)   the window (client.panel when the
--                                       kit cannot draw)
-- Saved data (read only): the character's never-sell list at
-- settings.sell.never (imported from Flow) and the price book at
-- learned.prices (account).
-- Saved data (written): where the player left the window and its size, at
-- SellList.LAYOUT (account), as UI/BossLoot.lua saves its panel's place.
-- Reservations (lead section 209): one evaluation per merchant visit
-- (ns.use(Reservations.NAME).Current, made at the first listing of the visit
-- and kept until the window closes; dropped and listed once again when
-- Reservations.CHANGED says the claims changed, lead section 218). What it
-- holds in the bags
-- (Reservations.HeldIn(grants, "bags")) goes to Disposition as the grants,
-- so a held part is kept, not offered. "none" (no producer, or nothing
-- claimed) changes nothing. "unavailable" (a producer failed, or the module
-- is not there) offers nothing for sale and says the reservations are not
-- known, as the bank list does (UI/BankList.lua).
-- Lead section 340: every bag item neither offered nor kept by a rule is
-- counted under "Not sold, and why" (no vendor price, price not read yet,
-- reservations not known, no rule sells it) — one line per reason since
-- the owner's ruling of 2026-12-02 (a row per item was a justification
-- wall for the whole bag); SellList.Others still names each item, for
-- the text lines' count and the diagnostics. The list is made again on
-- GET_ITEM_INFO_RECEIVED; the first grey item and what was done with it go
-- to the saved diagnostics (diag.sellGrey, read by tools/zflow-read-diag.ps1).
-- Not tested in game: MERCHANT_SHOW and the item read are first guesses.
local _, ns = ...

local SellList = ns.SellList or {}
ns.SellList = SellList

SellList.NAME = "sellList"
-- The bags changed (one event after a burst of changes): the list is made
-- again while a merchant window is open. A first guess: not seen in game.
SellList.BAG_EVENT = "BAG_UPDATE_DELAYED"
SellList.SETTING = "vendor.list"
SellList.WIDTH, SellList.HEIGHT = 340, 260              -- the text panel
SellList.KIT_ID = "SellList"
SellList.KIT_WIDTH, SellList.KIT_HEIGHT = 420, 480
SellList.LIST_HEIGHT = 360
-- The most letters of an item name a row shows (owner, 2026-12-02): the
-- name has the name line to itself now (its why stands under it), so its
-- room is the pane less the icon, the count and the tick's words — some
-- 36 letters at the kit's label font, by the measure the overflow pass
-- took (220 px at 34 letters). A longer name is cut at a word end; the
-- whole name stands on the item's hover (the line's item).
SellList.NAME_MOST = 36
SellList.LAYOUT = "layout.sellList"     -- account: { point, width, height }
-- The footer's slot: named in the tree, and nothing is put in it since
-- the gate button went (owner, 2026-12-02).
SellList.SLOT = "sellAction"
SellList.DEFAULT_POINT = { "TOPLEFT", "TOPLEFT", 360, -120 }
SellList.NEVER_PATH = "settings.sell.never"
-- The player's per-item ticks (owner, 2026-12-01 21:24 PST): upstream
-- Flow's own choice store, sell.mine = { [item] = "sell" | "keep" },
-- per character; the import already lands it here. One system with the
-- never-sell list above: Choices reads both into the disposition
-- context, SaveChoice writes the ticks.
SellList.MINE_PATH = "settings.sell.mine"
SellList.PRICES_PATH = "learned.prices"
-- Fault 23 (owner, 2026-12-01): the auto-sell switches. The vendor
-- automations G2 (lead section 402 item 9) had this module only SAY
-- ("sells nothing by itself") are now done, for the two that are sales:
-- on a merchant opening the listed junk — and, when the second switch
-- is on, the rest of the sell rows — is sold by itself, as upstream
-- Flow did it. The settings rows are sell.autoJunk / sell.autoAll
-- (Settings/Rows.lua, the Bags, Vendors and Bank group); the kernel
-- settings read them, so a value the Flow import stored counts too.
SellList.AUTO_JUNK = "sell.autoJunk"
SellList.AUTO_ALL = "sell.autoAll"
-- How many non-junk stacks one visit sells by itself: the vendor's
-- buyback tab holds 12, and the last sold are the first the player can
-- buy back (upstream Modules/Items/Vendor.lua, BATCH = 12).
SellList.AUTO_CAP = 12
-- Said once, in chat, when a visit sells nothing because what the
-- goals hold is not known: the player hears why, and the window's own
-- first line says the same.
SellList.AUTO_UNKNOWN = "Nothing was sold: what your goals and steps hold is not known, so nothing was risked. Open the merchant again to sell."
SellList.NOT_COUNTED = "not counted yet"
-- Why Show() showed nothing (for the caller; not player text).
SellList.NOT_STARTED = "the sell list has not started"
SellList.NO_MERCHANT = "no merchant window is open"
SellList.NO_PANEL = "this client cannot draw the panel"
-- Player text when the reservations could not be worked out.
SellList.RESERVATIONS_UNKNOWN = "Reservations not known: nothing is offered for sale, as what your goals hold is not known."
-- The kit window's own words. The same meaning as the line above, as what
-- is missing and what follows from it.
SellList.TITLE = "Sell list"
SellList.SELL_SECTION = "To sell"
SellList.KEPT_SECTION = "Kept, and why"
-- C-32 (the drawing half): the keep-for ticks above the kept list — the
-- gear.keepOffspec switch as a checkbox and one tick per role of your
-- class, writing char state.gear.keepFor (Gear/OffSpec.lua's data).
-- The switch's words are its settings row's, word for word.
SellList.KEEP_SECTION = "Keeping"
SellList.KEEP_LABEL = "Keep gear for your other roles"
SellList.KEEP_FOR_LABEL = "Keep gear for:"
SellList.KEEP_TEXT = "Tick the roles you want gear kept for. Once you tick any role, "
    .. "the ticks decide what is kept and the 'keep off-spec gear' switch is no longer read. "
    .. "With nothing ticked, the switch works as before."
SellList.KEEP_GREYED = "Ticks above decide what is kept."
SellList.TOTAL = "Total"
SellList.NO_TOTAL = "No total"
-- The footer when some rows are not in the total, and when none is.
SellList.TOTAL_SEEN = "Total of the prices seen"
SellList.PRICES_UNKNOWN = "Prices not known"
-- Items in the bags whose facts were not read yet: not "nothing to sell".
SellList.ITEMS_UNREAD_HEAD = "Items not read yet"
SellList.ITEMS_UNREAD_HOW = "Reopen the merchant window to list them."
SellList.NOTHING = "Nothing to sell."
-- The bags read as holding no item at all (owner, 2026-11-23): said apart
-- from bags that hold only things not to sell.
SellList.BAGS_EMPTY = "No items were found in your bags. If they are not empty, reopen the merchant window."
SellList.UNKNOWN_HEAD = "Reservations not known"
SellList.UNKNOWN_HOW = "Nothing is offered for sale until what your goals hold is known."
SellList.UNREAD_HEAD = "Can't list what to sell"
SellList.CLOSED_HEAD = "No merchant window is open."
SellList.CLOSED_HOW = "Talk to a merchant to see what would be sold."
SellList.COUNT_UNKNOWN = "how many not known"
-- Lead section 340: every bag item the list does not offer for sale, and
-- that no rule keeps, still has a row with why (a grey item never
-- vanishes). Player text.
SellList.OTHER_SECTION = "Not sold, and why"
SellList.WHY_NO_PRICE = "can't be sold to a merchant"
SellList.WHY_NOT_READ = "price not read yet"
SellList.WHY_RESERVATIONS = "reservations not known"
SellList.WHY_NO_RULE = "no rule says to sell it"
-- No row to sell while some prices are not read yet: not "nothing to sell".
SellList.PRICES_UNREAD_HEAD = "Prices not read yet"
SellList.PRICES_UNREAD_HOW = "The list is drawn again when the game reads them."
-- Item facts arrived late (the game read an item it had not loaded): the
-- list is made again while a merchant window is open. The repo's other
-- modules listen to it too (Gear/RewardMark.lua, Rotation/Driver.lua).
SellList.INFO_EVENT = "GET_ITEM_INFO_RECEIVED"
-- The saved diagnostics' line for the first grey item in the bags
-- (diag.sellGrey, account): { item, rule, why, counts }, all text.
SellList.DIAG_KEY = "sellGrey"

-- The player's own choices as Disposition takes them:
-- { never = { [key] = true }, keep = { [key] = true }, sell = { [key] = true } }.
-- never is the never-sell list (settings.sell.never; a set
-- { [item] = true } or a list { item, ... }; anything that is not an
-- item is left out). keep and sell are the per-item ticks
-- (settings.sell.mine, "keep" | "sell" per item).
function SellList.Choices(store)
    local never = {}
    local raw = type(store) == "table" and type(store.get) == "function"
        and store:get("char", SellList.NEVER_PATH) or nil
    if type(raw) == "table" then
        for k, v in pairs(raw) do
            local key
            if type(k) == "number" and k == math.floor(k) and k >= 1 and k <= #raw and v ~= true then
                key = ns.Items.Key(v)          -- a list entry
            elseif v then
                key = ns.Items.Key(k)          -- a set entry
            end
            if key ~= nil then never[key] = true end
        end
    end
    local keep, sell = {}, {}
    local mine = nil
    if type(store) == "table" and type(store.get) == "function" then
        mine = store:get("char", SellList.MINE_PATH)
    end
    if type(mine) == "table" then
        for k, v in pairs(mine) do
            local key = ns.Items.Key(k)
            if key ~= nil then
                if v == "keep" then keep[key] = true end
                if v == "sell" then sell[key] = true end
            end
        end
    end
    return { never = never, keep = keep, sell = sell }
end

-- One tick's write (upstream's D.SetChoice): what is "sell", "keep",
-- or nil for no tick. Saved per character at settings.sell.mine under
-- the item's key; clearing removes the entry rather than writing a
-- word. -> true when the saved choice changed.
function SellList.SaveChoice(store, key, what)
    if type(store) ~= "table" or type(store.get) ~= "function" or type(store.set) ~= "function" then return false end
    if what ~= nil and what ~= "sell" and what ~= "keep" then return false end
    local itemKey = ns.Items.Key(key)
    if itemKey == nil then return false end
    local mine = {}
    local ok, cur = pcall(store.get, store, "char", SellList.MINE_PATH)
    if ok and type(cur) == "table" then
        for k, v in pairs(cur) do
            local kk = ns.Items.Key(k)
            if kk ~= nil and (v == "sell" or v == "keep") then mine[kk] = v end
        end
    end
    if mine[itemKey] == what then return false end
    mine[itemKey] = what
    pcall(store.set, store, "char", SellList.MINE_PATH, mine)
    return true
end

-- The tick's cycle, as the window's tick control runs it: the rules
-- decide -> always sell -> always keep -> the rules decide again.
-- -> true when the saved choice changed.
function SellList.CycleChoice(store, key)
    local choices = SellList.Choices(store)
    local what = "sell"
    if choices.sell[key] then what = "keep" end
    if choices.keep[key] then what = nil end
    return SellList.SaveChoice(store, key, what)
end

-- One evaluation of the reservations, through use (ctx.use). The module not
-- being there, or raising, is "unavailable", never "none".
function SellList.Current(use)
    local ok, mod = pcall(use, ns.Reservations.NAME)
    if ok and type(mod) == "table" and type(mod.Current) == "function" then
        local fine, r = pcall(mod.Current)
        if fine and type(r) == "table" then return r end
    end
    return { status = ns.Reservations.UNAVAILABLE }
end

-- What the bags hold, from an evaluation: the grants Disposition takes.
function SellList.Held(r)
    return ns.Reservations.HeldIn(ns.Reservations.Grants(r), "bags")
end

-- One listing, worked out once: what the text and the window both show.
-- grants: what the bags hold (SellList.Held), or nil. r: the evaluation the
-- grants came from; missing or not a table counts as "unavailable" (lead
-- section 224, SR-3). "unavailable" lists nothing to sell
-- and says so (not when the bags themselves weren't read: the list already
-- says it can't be made).
--   -> { stacks, kept = SellView.Kept's, unavailable = true, or
--        list = ItemSell.List's }
-- C-32: any tick saved (on or off) hands the keeping to the ticks: a
-- saved off is a decision too (GearOffSpec.KeepFor reads it so).
function SellList.AnyTick(choices)
    if type(choices) ~= "table" then return false end
    for _, v in pairs(choices) do
        if v == true or v == false then return true end
    end
    return false
end

-- C-32: the keep-for block the window draws, from the facts
-- GearOffSpec.Apply wrote into the listing's context: your roles and
-- their names, your saved ticks (char, GearOffSpec.KEEP_FOR_PATH) and
-- the switch (account, GearOffSpec.PATH; on as made). nil when your
-- class has fewer than two roles: there is nothing else to keep for.
function SellList.KeepFor(store, context)
    if type(context) ~= "table" or type(context.roleNames) ~= "table" then return nil end
    local roles = {}
    for role in pairs(context.roleNames) do roles[#roles + 1] = role end
    table.sort(roles)
    if #roles < 2 then return nil end
    local choices, switch = nil, nil
    local O = ns.GearOffSpec
    if type(store) == "table" and type(store.get) == "function" and type(O) == "table" then
        local okC, saved = pcall(store.get, store, "char", O.KEEP_FOR_PATH)
        if okC and type(saved) == "table" then choices = saved end
        local okS, value = pcall(store.get, store, "account", O.PATH)
        if okS then switch = value end
    end
    return { roles = roles, names = context.roleNames, choices = choices,
        switch = switch ~= false, role = context.role }
end

-- C-32: one tick's write. On saves true, off saves false; when no tick
-- is on any more, the saved ticks are cleared altogether, so unticking
-- all hands the keeping back to the switch (the agreed tick text).
function SellList.SaveTick(store, role, on)
    if type(store) ~= "table" or type(store.get) ~= "function" or type(store.set) ~= "function" then return end
    local O = ns.GearOffSpec
    if type(O) ~= "table" then return end
    local ticks = {}
    local ok, cur = pcall(store.get, store, "char", O.KEEP_FOR_PATH)
    if ok and type(cur) == "table" then
        for r, v in pairs(cur) do ticks[r] = v end
    end
    ticks[role] = on == true
    local anyOn = false
    for _, v in pairs(ticks) do
        if v == true then anyOn = true end
    end
    if not anyOn then ticks = {} end
    pcall(store.set, store, "char", O.KEEP_FOR_PATH, ticks)
end

function SellList.Listing(client, store, grants, r)
    local stacks = type(client) == "table" and type(client.bagItems) == "function" and client.bagItems() or nil
    local read = type(client) == "table" and type(client.itemInfo) == "function" and client.itemInfo or nil
    local bag = ns.SellView.Bag(stacks, read)
    local book = type(store) == "table" and type(store.get) == "function"
        and store:get("account", SellList.PRICES_PATH) or nil
    local context = { choices = SellList.Choices(store), book = type(book) == "table" and book or nil,
        grants = grants }
    -- P-SETS: saved gear set pieces are kept (Disposition's inSet).
    context.sets = ns.GearSets and ns.GearSets.Facts(store) or nil
    -- P-INV G6: skill boosters are kept while the skill can rise.
    if type(ns.SkillBoosters) == "table" then context.boosters = ns.SkillBoosters.Facts(client, bag) end
    -- Lead sections 416 item 3 and 418 item 4, and E-46 (lead section 1106):
    -- the reagents of the recipes the player's own windows showed, what the
    -- profession plans' steps name, and gathered goods of a profession the
    -- player has are kept (Disposition's professionMaterial), never sold.
    if type(ns.Materials) == "table" then ns.Materials.Apply(context, client, store, stacks) end
    -- E-36 (lead section 1119): an item whose lost deposits passed the gain is sold.
    if type(ns.Posting) == "table" and type(ns.Posting.Apply) == "function" then
        ns.Posting.Apply(context, client, store)
    end
    -- P-SETS G13: gear better for another role of yours is kept (the
    -- setting gear.keepOffspec), an upgrade for your chosen role too.
    if type(ns.GearOffSpec) == "table" then ns.GearOffSpec.Apply(context, client, store, ns.Packs, stacks) end
    -- G5: food and drink you have outgrown (Disposition's
    -- outgrownConsumable) takes what food and drink the bags hold, and your
    -- level. Only reads. Not tested in game.
    if type(client) == "table" then
        context.consumables = ns.Disposition.ConsumableFacts(stacks, client.itemInfo, client.itemLines)
        if context.level == nil and type(client.level) == "function" then
            local okLevel, level = pcall(client.level)
            if okLevel and type(level) == "number" then context.level = level end
        end
    end
    local out = { stacks = stacks, kept = ns.SellView.Kept(bag, context), notRead = 0 }
    -- C-32: the keep-for ticks' block, from the facts Apply just wrote.
    out.keepFor = SellList.KeepFor(store, context)
    -- Items whose facts were not read yet (no name, quality or price),
    -- counted once per item: two stacks of one item are one item.
    local unreadSeen = {}
    for _, e in ipairs(type(bag) == "table" and bag or {}) do
        if e.key ~= nil and e.name == nil and e.quality == nil and e.sellPrice == nil and not unreadSeen[e.key] then
            unreadSeen[e.key] = true
            out.notRead = out.notRead + 1
        end
    end
    -- An evaluation that is missing or not a table is unavailable too
    -- (MyBuddy SR-3): no sell advice without reservations that can be trusted.
    if bag ~= nil and (type(r) ~= "table" or r.status == ns.Reservations.UNAVAILABLE) then
        out.unavailable = true
    else
        out.list = ns.ItemSell.List(bag, context)
    end
    out.context = context
    out.grants = grants
    out.others = SellList.Others(bag, out, context.book)
    out.grey = SellList.Grey(bag, out)
    return out
end

-- The two auto-sell switches as a settings get reads them (fault 23):
-- junk is on unless the player turned it off (a missing row is on, as
-- the list's own switch read before); the rest is on only when the
-- player turned it on. -> junkOn, allOn
function SellList.Switches(get)
    if type(get) ~= "function" then return true, false end
    local junk = get(SellList.AUTO_JUNK)
    local all = get(SellList.AUTO_ALL)
    return junk ~= false, all == true
end

-- How much better gear is for a role (gear.diffs[role]); nil when not
-- known. The same read Disposition's gear rules make.
local function diffFor(g, role)
    if role == nil or type(g.diffs) ~= "table" then return nil end
    local d = g.diffs[role]
    if type(d) ~= "number" or d ~= d or d == math.huge or d == -math.huge then return nil end
    return d
end

-- What an automatic sale must never touch (fault 23), as a set of item
-- keys: the player's never-sell and keep choices; what the reservations
-- hold in the bags (grants, as Disposition's held rule reads them);
-- quest items (by their class); and gear a keep would hold — an upgrade
-- for your own role, one waiting on training, or one better for a role
-- the keep ticks keep (the C-32 ticks, through GearOffSpec's facts in
-- the listing's context). Disposition's gear keeps decide after the
-- junk rule, so a grey piece of kept gear needs this guard of its own;
-- the verdicts mirrored are needsTraining's and laterOrOtherRole's.
-- bag: SellView.Bag's entries. context: the listing's context.
function SellList.ProtectedKeys(bag, context, grants)
    local out = {}
    if type(bag) ~= "table" then return out end
    local c = {}
    if type(context) == "table" then c = context end
    local choices = {}
    if type(c.choices) == "table" then choices = c.choices end
    local never = {}
    if type(choices.never) == "table" then never = choices.never end
    local keep = {}
    if type(choices.keep) == "table" then keep = choices.keep end
    local gear = {}
    if type(c.gear) == "table" then gear = c.gear end
    local keptRoles = {}
    if type(c.keptRoles) == "table" then keptRoles = c.keptRoles end
    local held = nil
    if type(grants) == "table" and type(grants.Held) == "function" then held = grants end
    local seen = {}
    for _, e in ipairs(bag) do
        local key = nil
        if type(e) == "table" then key = e.key end
        if key ~= nil and not seen[key] then
            seen[key] = true
            local protect = false
            if never[key] or keep[key] then protect = true end
            if e.classID == ns.Disposition.QUEST_CLASS then protect = true end
            if held then
                local ok, n = pcall(held.Held, held, key)
                if ok and type(n) == "number" and n > 0 then protect = true end
            end
            -- The per-item tick outranks the per-role one: an item the
            -- player ticked "always sell" is not held back by the gear
            -- guards below (its keep tick and the never-sell list still
            -- protect it — those are checked above).
            local tickedSell = false
            if type(choices.sell) == "table" and choices.sell[key] == true then tickedSell = true end
            local g = gear[key]
            if type(g) == "table" and not tickedSell then
                if g.needsTraining == true then
                    local d = diffFor(g, c.role)
                    if d ~= nil and d >= 0.5 then protect = true end
                end
                if g.canUse == true then
                    local main = diffFor(g, c.role)
                    if main ~= nil and main >= 0.5 then protect = true end
                    for role, kept in pairs(keptRoles) do
                        if kept == true and role ~= c.role then
                            local d = diffFor(g, role)
                            if d ~= nil and d >= 0.5 then protect = true end
                        end
                    end
                end
            end
            if protect then out[key] = true end
        end
    end
    return out
end

-- The bag items a listing neither offers for sale nor keeps by a rule,
-- each with why (lead section 340). Items not read at all (no name,
-- quality or price) are left to listing.notRead. -> { { key, name, count,
-- reason, why = the WHY_ text's own key } }
function SellList.Others(bag, listing, book)
    local rows = {}
    if type(bag) ~= "table" then return rows end
    local shown = {}
    local list = nil
    if type(listing.list) == "table" then list = listing.list end
    local listRows = {}
    if list ~= nil and type(list.rows) == "table" then listRows = list.rows end
    for _, r in ipairs(listRows) do shown[r.key] = true end
    local keptRows = {}
    if type(listing.kept) == "table" and type(listing.kept.rows) == "table" then keptRows = listing.kept.rows end
    for _, k in ipairs(keptRows) do shown[k.key] = true end
    local items = ns.ItemSell.Gather(bag)
    for _, item in ipairs(items) do
        local unread = item.name == nil and item.quality == nil and item.sellPrice == nil
        if not shown[item.key] and not unread then
            local why
            if listing.unavailable then
                why = "WHY_RESERVATIONS"
            elseif ns.ItemSell.PriceOf(item, book) == nil then
                why = "WHY_NO_PRICE"
            elseif item.sellPrice == nil then
                why = "WHY_NOT_READ"
            else
                why = "WHY_NO_RULE"
            end
            local itemName = nil
            if type(item.name) == "string" and item.name ~= "" then itemName = item.name end
            rows[#rows + 1] = {
                key = item.key,
                name = itemName,
                count = item.count, quality = item.quality, reason = SellList[why], why = why,
            }
        end
    end
    return rows
end

-- What a "Not sold" row's why is in the diagnostics' words.
local GREY_RULE = {
    WHY_RESERVATIONS = "reservations unknown", WHY_NO_PRICE = "unsellable",
    WHY_NOT_READ = "not read", WHY_NO_RULE = "not sold",
}

-- The first grey item in the bags and what the listing did with it, for
-- the saved diagnostics: { item, rule, why, counts }, all text (why and
-- item nil when not known). rule: "sold", "kept", "unsellable",
-- "not read", "reservations unknown", "not sold", "no grey item" or
-- "bags not read". A grey item not read at all is not known to be grey.
function SellList.Grey(bag, listing)
    local list = nil
    if type(listing.list) == "table" then list = listing.list end
    local sell = {}
    if list ~= nil and type(list.rows) == "table" then sell = list.rows end
    local kept = {}
    if type(listing.kept) == "table" and type(listing.kept.rows) == "table" then kept = listing.kept.rows end
    local others = {}
    if type(listing.others) == "table" then others = listing.others end
    local out = { counts = string.format("to sell %d, kept %d, not sold %d, not read %d",
        #sell, #kept, #others, tonumber(listing.notRead) or 0) }
    if type(bag) ~= "table" then out.rule = "bags not read" return out end
    local first
    for _, e in ipairs(bag) do
        if type(e) == "table" and e.key ~= nil and e.quality == 0 then first = e break end
    end
    if not first then out.rule = "no grey item" return out end
    if type(first.name) == "string" then out.item = first.name else out.item = tostring(first.key) end
    local function find(rows)
        for _, r in ipairs(rows) do if r.key == first.key then return r end end
        return nil
    end
    local r = find(sell)
    if r then
        out.rule, out.why = "sold", r.reason
        return out
    end
    r = find(kept)
    if r then
        if r.rule == "unsellable" then out.rule = "unsellable" else out.rule = "kept" end
        out.why = r.reason
        return out
    end
    r = find(others)
    if r then
        out.rule, out.why = GREY_RULE[r.why] or "not sold", r.reason
        return out
    end
    out.rule = "not sold"
    return out
end

-- A listing as lines of text (api.last's shape; the retired window's
-- text panel read the same lines).
-- A listing as lines for the text panel.
function SellList.LinesOf(listing)
    local kept = listing.kept
    if listing.unavailable then
        local lines = { SellList.RESERVATIONS_UNKNOWN }
        if #kept.rows > 0 then
            lines[#lines + 1] = ns.ItemPresent.KEPT_HEADER
            for _, k in ipairs(kept.rows) do lines[#lines + 1] = ns.ItemPresent.KeptText(k) end
        end
        return SellList.OtherLines(lines, listing)
    end
    return SellList.OtherLines(ns.ItemPresent.SellLines(listing.list, kept), listing)
end

-- The "Not sold" rows as text lines: the section's head, then one line
-- per reason counting its items (SellList.OtherSummary) — the same
-- story the window tells, since the owner's ruling of 2026-12-02.
function SellList.OtherLines(lines, listing)
    local others = type(listing.others) == "table" and listing.others or {}
    if #others == 0 then return lines end
    lines[#lines + 1] = SellList.OTHER_SECTION .. ":"
    for _, text in ipairs(SellList.OtherSummary(others)) do
        lines[#lines + 1] = text
    end
    return lines
end

function SellList.Lines(client, store, grants, r)
    return SellList.LinesOf(SellList.Listing(client, store, grants, r))
end

local function isWhole(n)
    return type(n) == "number" and n == n and n >= 0 and n < math.huge and n == math.floor(n)
end

-- What an item line shows of each item in the bags, by item key: the item
-- itself (for the tooltip), its quality and its icon. Each only when the
-- client gives it in the shape the kit takes; a read that raises gives
-- nothing. The icon is the item fact's own `icon` when it has one, else
-- client.itemTexture's when that is a texture name or file number (a first guess: not seen
-- in game which of the two this client answers).
-- An icon the kit draws: a texture path, or a file number above 0 (what
-- client.itemTexture gives first in game).
local function isIcon(v)
    if type(v) == "string" then return v ~= "" end
    return type(v) == "number" and v > 0
end

function SellList.Look(client, stacks)
    local look = {}
    if type(client) ~= "table" or type(stacks) ~= "table" then return look end
    for i = 1, #stacks do
        local s = stacks[i]
        local key
        if type(s) == "table" then key = ns.Items.Key(s.item) end
        if key ~= nil and look[key] == nil then
            local entry = { item = s.item }
            if type(client.itemInfo) == "function" then
                local ok, info = pcall(client.itemInfo, s.item)
                if ok and type(info) == "table" then
                    if isWhole(info.quality) and info.quality <= 5 then entry.quality = info.quality end
                    if isIcon(info.icon) then entry.icon = info.icon end
                end
            end
            if entry.icon == nil and type(client.itemTexture) == "function" then
                local ok, tex = pcall(client.itemTexture, s.item)
                if ok and isIcon(tex) then entry.icon = tex end
            end
            look[key] = entry
        end
    end
    return look
end

-- A name as a row shows it: whole up to NAME_MOST letters; longer, cut
-- at the last word end inside the cap, or at the cap itself when the
-- first word runs past it. Never empty, never an ellipsis standing in
-- for the name: a cut name is still the name's own start.
function SellList.CutName(name)
    if type(name) ~= "string" then return name end
    if #name <= SellList.NAME_MOST then return name end
    local cut = name:sub(1, SellList.NAME_MOST)
    if name:sub(SellList.NAME_MOST + 1, SellList.NAME_MOST + 1) ~= " " then
        local lastSpace = nil
        for i = 1, #cut do
            if cut:sub(i, i) == " " then lastSpace = i end
        end
        if lastSpace ~= nil and lastSpace > 1 then cut = cut:sub(1, lastSpace - 1) end
    end
    return cut
end

-- One item line: the row's name and count, and what the bags say of it.
function SellList.ItemLine(row, look)
    local seen = look[row.key] or {}
    local name = row.name
    if type(name) ~= "string" or name == "" then name = ns.ItemPresent.Name(row.key) end
    local line = { kind = "itemLine", name = SellList.CutName(name), quality = seen.quality, icon = seen.icon }
    if isWhole(row.count) then line.count = row.count end
    local item = seen.item
    if type(item) ~= "number" and type(item) ~= "string" then item = row.key end
    if type(item) == "number" or type(item) == "string" then line.item = item end
    return line
end

-- The per-item tick on an item row (owner, 2026-12-01 21:24 PST): its
-- state from the listing's choices, its cycle wired by the window's
-- action (action.choice). No wired action, no tick: a tree drawn only
-- for reading carries none.
local function addTick(line, row, listing, action)
    if type(action) ~= "table" or type(action.choice) ~= "function" then return end
    local context = nil
    if type(listing) == "table" then context = listing.context end
    local choices = nil
    if type(context) == "table" then choices = context.choices end
    local state = nil
    if type(choices) == "table" then
        if type(choices.sell) == "table" and choices.sell[row.key] then state = "sell" end
        if type(choices.keep) == "table" and choices.keep[row.key] then state = "keep" end
    end
    line.tick = { state = state, onCycle = function() action.choice(row.key) end }
end

local function plural(n, one, many)
    if n == 1 then return n .. " " .. one end
    return n .. " " .. many
end

-- The not-sold items as the window and the text lines say them
-- (owner, 2026-12-02): counted, one line per reason, in the order the
-- reasons first appear — "2 items: no rule says to sell it". No item
-- has a row of its own here: a row per bag item was the justification
-- wall he rejected. The per-item facts stay in listing.others, where
-- the diagnostics read them.
function SellList.OtherSummary(others)
    local order, counts = {}, {}
    if type(others) == "table" then
        for _, o in ipairs(others) do
            local reason = nil
            if type(o) == "table" then reason = o.reason end
            if type(reason) == "string" and reason ~= "" then
                if counts[reason] == nil then
                    counts[reason] = 0
                    order[#order + 1] = reason
                end
                counts[reason] = counts[reason] + 1
            end
        end
    end
    local lines = {}
    for _, reason in ipairs(order) do
        lines[#lines + 1] = plural(counts[reason], "item", "items") .. ": " .. reason
    end
    return lines
end

-- A listing as a Kit.Window spec. client: for the icons and the quality
-- colours (SellList.Look); without it the lines have none. id: the identity
-- the title and the empty state name the add-on from (default ns.id).
-- C-32: the wired keep actions of a tree, or nil (SellList.Tree draws
-- without any; the window wires them).
local function keepAction(action)
    if type(action) ~= "table" then return nil end
    if type(action.keep) ~= "table" then return nil end
    return action.keep
end

-- C-32: the switch as a checkbox: on as the setting reads, greyed once
-- any tick is saved, with its settings row's words.
local function keepSwitch(keepFor, action)
    local part = { kind = "checkbox", key = "keep.switch", label = SellList.KEEP_LABEL,
        checked = keepFor.switch ~= false, enabled = not SellList.AnyTick(keepFor.choices),
        onToggle = function() end }
    local keep = keepAction(action)
    if keep and type(keep.onSwitch) == "function" then
        part.onToggle = function(on) keep.onSwitch(on == true) end
    end
    return part
end

-- C-32: one role's tick, named for the role, checked as saved.
local function keepTick(keepFor, role, action)
    local checked = false
    if type(keepFor.choices) == "table" and keepFor.choices[role] == true then checked = true end
    local part = { kind = "checkbox", key = "keep." .. role, label = keepFor.names[role],
        checked = checked, onToggle = function() end }
    local keep = keepAction(action)
    if keep and type(keep.onTick) == "function" then
        part.onToggle = function(on) keep.onTick(role, on == true) end
    end
    return part
end

function SellList.TreeOf(listing, client, id, action)
    id = type(id) == "table" and id or ns.id
    listing = type(listing) == "table" and listing or {}
    local Present, Prices = ns.ItemPresent, ns.Prices
    local look = SellList.Look(client, listing.stacks)
    local list
    if type(listing.list) == "table" then list = listing.list end
    local rows = list and list.ok and type(list.rows) == "table" and list.rows or {}
    local title, total = SellList.TITLE, nil
    -- footText: what the footer total covers when not every row is in it.
    local footText = nil
    local notRead = (tonumber(listing.notRead) or 0) + (list and tonumber(list.unread) or 0)
    local others = type(listing.others) == "table" and listing.others or {}
    -- Rows whose price is not read yet: the list is drawn again then.
    local waiting = 0
    for _, o in ipairs(others) do
        if o.why == "WHY_NOT_READ" then waiting = waiting + 1 end
    end
    local body = {}
    if listing.unavailable then
        title = SellList.UNKNOWN_HEAD
        body[#body + 1] = { kind = "empty", text = SellList.UNKNOWN_HEAD .. ".", how = SellList.UNKNOWN_HOW }
    elseif not list or not list.ok then
        local why = list and type(list.problem) == "string" and list.problem ~= "" and list.problem
            or ns.ItemSell.BAGS_UNREAD
        body[#body + 1] = { kind = "empty", text = SellList.UNREAD_HEAD .. ".", how = why }
    elseif #rows == 0 and notRead > 0 then
        body[#body + 1] = { kind = "empty", text = SellList.ITEMS_UNREAD_HEAD .. ".",
            how = Present.BankUnreadText(notRead, true) .. " " .. SellList.ITEMS_UNREAD_HOW }
    elseif #rows == 0 and waiting > 0 then
        body[#body + 1] = { kind = "empty", text = SellList.PRICES_UNREAD_HEAD .. ".",
            how = SellList.PRICES_UNREAD_HOW }
    elseif #rows == 0 then
        title = Present.NOTHING_TO_SELL
        total = 0
        local how = "Bags hold nothing " .. tostring(id.title) .. " would sell."
        if type(listing.stacks) == "table" and #listing.stacks == 0 then how = SellList.BAGS_EMPTY end
        body[#body + 1] = { kind = "empty", text = SellList.NOTHING, how = how }
    else
        title = plural(#rows, "item", "items") .. " to sell"
        total = 0
        local seen = 0
        body[#body + 1] = { kind = "section", text = SellList.SELL_SECTION }
        for _, r in ipairs(rows) do
            local line = SellList.ItemLine(r, look)
            addTick(line, r, listing, action)
            -- Coins only for a total somebody saw the price of. Anything
            -- else is said in words under the name (the item line's sub),
            -- and is not in the footer's total.
            if r.basis == Prices.OBSERVED and isWhole(r.total) then
                line.money = r.total
                total = total + r.total
                seen = seen + 1
            else
                line.sub = Present.SellPriceText(r)
                if not isWhole(r.count) then line.sub = line.sub .. "; " .. SellList.COUNT_UNKNOWN end
            end
            -- A row the player's own tick put here says so, money or
            -- not (owner, 2026-12-01 21:24 PST).
            if r.rule == "yourChoice" then
                if line.sub then line.sub = line.sub .. "; you chose to sell it"
                else line.sub = "you chose to sell it" end
            end
            body[#body + 1] = line
        end
        -- No price seen: no money, as unknown is not 0. Some seen: the
        -- total says it covers only those.
        if seen == 0 then
            total = nil
            footText = SellList.PRICES_UNKNOWN
        elseif seen < #rows then
            footText = SellList.TOTAL_SEEN
        end
        -- The estimate and the prices nobody saw, apart from the total.
        local t = type(list.total) == "table" and list.total or {}
        if (tonumber(t.estimated) or 0) > 0 or (tonumber(t.unknown) or 0) > 0 then
            local says = Present.SellTotal(list)
            if says then body[#body + 1] = { kind = "line", text = says } end
        end
    end
    for _, note in ipairs(Present.SellNotes(list)) do
        body[#body + 1] = { kind = "line", text = note, tone = "warn" }
    end
    -- C-32: the keep-for ticks, above the kept list they explain.
    if type(listing.keepFor) == "table" then
        local keepFor = listing.keepFor
        body[#body + 1] = { kind = "section", text = SellList.KEEP_SECTION }
        body[#body + 1] = keepSwitch(keepFor, action)
        body[#body + 1] = { kind = "line", text = SellList.KEEP_FOR_LABEL }
        for _, role in ipairs(keepFor.roles) do
            body[#body + 1] = keepTick(keepFor, role, action)
        end
        body[#body + 1] = { kind = "line", text = SellList.KEEP_TEXT, wrap = true }
        if SellList.AnyTick(keepFor.choices) then
            body[#body + 1] = { kind = "line", text = SellList.KEEP_GREYED }
        end
    end
    local kept = type(listing.kept) == "table" and type(listing.kept.rows) == "table" and listing.kept.rows or {}
    if #kept > 0 then
        body[#body + 1] = { kind = "section", text = SellList.KEPT_SECTION }
        for _, k in ipairs(kept) do
            local line = SellList.ItemLine(k, look)
            addTick(line, k, listing, action)
            line.sub = tostring(k.reason or "kept")
            line.tone = "good"
            body[#body + 1] = line
        end
    end
    if #others > 0 then
        body[#body + 1] = { kind = "section", text = SellList.OTHER_SECTION }
        for _, text in ipairs(SellList.OtherSummary(others)) do
            body[#body + 1] = { kind = "line", text = text }
        end
    end
    local footer = { kind = "footer", text = SellList.TOTAL, money = total, slot = SellList.SLOT }
    if type(action) == "table" then
        if type(action.note) == "table" then
            table.insert(body, 1, { kind = "line", text = action.note.text, tone = action.note.tone })
        end
        -- E-12: what was sold this visit and can still be bought back,
        -- under the note (look only: no Buy back button).
        if type(action.sold) == "table" then
            local at = 1
            if type(action.note) == "table" then at = 2 end
            for i, text in ipairs(action.sold) do
                table.insert(body, at + i - 1, { kind = "line", text = tostring(text) })
            end
        end
    end
    if footText then
        footer.text = footText
    elseif total == nil then
        footer.text = SellList.NO_TOTAL
    end
    return {
        id = SellList.KIT_ID, title = tostring(id.title) .. ": " .. SellList.TITLE,
        width = SellList.KIT_WIDTH, height = SellList.KIT_HEIGHT, point = SellList.DEFAULT_POINT,
        children = {
            { kind = "header", title = title },
            { kind = "scroll", height = SellList.LIST_HEIGHT, children = body },
            footer,
        },
    }
end

function SellList.Tree(client, store, grants, r, id)
    return SellList.TreeOf(SellList.Listing(client, store, grants, r), client, id)
end

-- The window before any merchant was seen: it says what is missing.
function SellList.ClosedTree(id)
    id = type(id) == "table" and id or ns.id
    return {
        id = SellList.KIT_ID, title = tostring(id.title) .. ": " .. SellList.TITLE,
        width = SellList.KIT_WIDTH, height = SellList.KIT_HEIGHT, point = SellList.DEFAULT_POINT,
        children = {
            { kind = "header", title = SellList.TITLE },
            { kind = "scroll", height = SellList.LIST_HEIGHT, children = {
                { kind = "empty", text = SellList.CLOSED_HEAD, how = SellList.CLOSED_HOW },
            } },
            { kind = "footer", text = SellList.NO_TOTAL, slot = SellList.SLOT },
        },
    }
end

-- Declares the module on kernel k. Usable at once: before the first listing
-- last() is nil and shows() is 0.
function SellList.Declare(k)
    local api = {}
    local last, shows = nil, 0
    -- win: the kit window. panel: the text panel, made only when the kit
    -- cannot draw.
    local win, panel
    local open, relist = false, nil
    -- The "Sell these" run (Items/SellThese.lua), made at the start.
    local sellRunner = nil
    -- The player closed the window (its close button, Escape): it stays
    -- away for the rest of this merchant visit unless asked for.
    local closed = false
    function api.window() return win end
    -- The reservations evaluation of this merchant visit: made at its first
    -- listing, kept until the window closes or the reservations change
    -- (Reservations.CHANGED).
    local visit = nil
    function api.last() return last end
    function api.shows() return shows end
    -- Lists again while a merchant window is open (the never-sell list
    -- changed: Items/Keep.lua). Does nothing when none is open.
    -- A list the player asked for (Show()) stays asked for until the merchant
    -- window closes, so a refresh keeps it shown with "vendor.list" off too.
    local asked = false
    function api.refresh()
        if open and relist then relist(asked) end
    end
    -- Asked for (the merchant window's button): lists now and shows the
    -- panel, whatever "vendor.list" says. Only while a merchant window is
    -- open, so that its closing hides the panel again.
    local started = false
    function api.show()
        if not started or not relist then return false, SellList.NOT_STARTED end
        if not open then return false, SellList.NO_MERCHANT end
        if not win and not panel then return false, SellList.NO_PANEL end
        asked = true
        closed = false
        relist(true)
        return true
    end

    local function hide()
        if win then win.show(false) end
        if panel then panel.show(false) end
    end

    k:Module({
        name = SellList.NAME,
        needs = { "client", "store", "bus", "settings", "sched" },
        provides = { Last = api.last, Shows = api.shows, Show = function() return api.show() end,
            Window = function() return api.window() end },
        start = function(ctx)
            local client = ctx.client
            local id = k.id or ns.id
            if type(client.watchMerchant) == "function" then client.watchMerchant() end
            started = true
            -- The text panel: the same listing on a client that cannot
            -- draw the kit. Made once, when first needed.
            local function textPanel()
                if panel then return panel end
                panel = client.panel({ name = id.framePrefix .. "SellList",
                    width = SellList.WIDTH, height = SellList.HEIGHT })
                if panel then
                    panel.show(false)
                    panel.place(SellList.DEFAULT_POINT)
                end
                return panel
            end
            -- The sale's runner and its note (Items/SellThese.lua): the
            -- runner is started by the merchant opening alone (the
            -- automatic sale below); note is what the last run did,
            -- said at the head of the list, this visit.
            local SellThese = ns.SellThese
            local note = nil
            -- Fault 23: the visit's listing (relist's, or the automatic
            -- sale's own when the window did not list), whether the
            -- running sale is the automatic one, and the known unit
            -- prices of what it sold (for the report's total).
            local visitListing, autoRun, unitOf = nil, false, {}
            -- E-12: each stack a run sold this visit (result.items).
            local soldHere = {}
            local function bagSlots()
                if type(client.bagSlots) ~= "function" then return nil end
                return client.bagSlots()
            end
            -- A relist asked for on the next frame, at most one per
            -- frame however many callers ask (a finished run, a burst
            -- of late item facts). A run that finishes inside the
            -- merchant opening must not relist inside the same event:
            -- the listing drawn at the opening — what it said would be
            -- sold, and the diagnostics saved from it (diag.sellGrey) —
            -- is the visit's record until the next frame, when the
            -- post-sale relist replaces it.
            local refreshPending = false
            local function refreshSoon()
                if refreshPending then return end
                refreshPending = true
                ctx.sched:nextFrame(SellList.NAME, function()
                    if not refreshPending then return end
                    refreshPending = false
                    api.refresh()
                end)
            end
            local runner = SellThese.Runner(client, ctx.sched, function(result)
                local tone = "warn"
                if result.sold > 0 and result.stopped == nil and result.skipped == 0 then tone = "good" end
                local text = SellThese.Note(result)
                if autoRun then
                    -- Fault 23: an automatic run reports the upstream
                    -- way, with the total: the same words in the
                    -- window's note and in chat.
                    autoRun = false
                    local total, known = 0, false
                    if type(result.items) == "table" then
                        for _, e in ipairs(result.items) do
                            local unit = unitOf[e.key]
                            if type(unit) == "number" and type(e.count) == "number" then
                                total = total + unit * e.count
                                known = true
                            end
                        end
                    end
                    local totalArg = nil
                    if known then totalArg = total end
                    local autoText = SellThese.AutoNote(result, totalArg)
                    if autoText ~= nil then
                        text = autoText
                        if type(client.print) == "function" then
                            client.print(tostring(id.title) .. ": " .. autoText)
                        end
                    end
                end
                note = { text = text, tone = tone }
                if type(result.items) == "table" then
                    for _, e in ipairs(result.items) do soldHere[#soldHere + 1] = e end
                end
                refreshSoon()
            end)
            sellRunner = runner
            local function action(listing)
                -- C-32: the keep-for ticks' writes, then the list is drawn
                -- again with what they changed.
                local keep = {
                    onSwitch = function(on)
                        local O = ns.GearOffSpec
                        if type(O) == "table" and ctx.settings and type(ctx.settings.set) == "function" then
                            pcall(ctx.settings.set, ctx.settings, O.SETTING, on)
                        end
                        api.refresh()
                    end,
                    onTick = function(role, on)
                        SellList.SaveTick(ctx.store, role, on)
                        api.refresh()
                    end,
                }
                local returnable = nil
                if #soldHere > 0 and type(client.returnableItems) == "function" then
                    local okR, rows = pcall(client.returnableItems)
                    if okR then returnable = rows end
                end
                local sold = SellThese.SoldLines(soldHere, returnable)
                if #sold == 0 then sold = nil end
                -- The per-item ticks (owner, 2026-12-01 21:24 PST):
                -- one click cycles an item's tick (SellList.CycleChoice),
                -- saved at once, and the list is drawn again with what
                -- it changed.
                local choice = function(key)
                    if SellList.CycleChoice(ctx.store, key) then api.refresh() end
                end
                return { note = note, keep = keep, sold = sold, choice = choice }
            end
            -- The kit window of a listing: true when it was drawn.
            local function draw(listing)
                if not win then return false end
                local tree = ns.Kit.Window(SellList.TreeOf(listing, client, id, action(listing)))
                if not tree or win.update(tree) == false then return false end
                win.show(true)
                return true
            end
            -- Lead section 340: the first grey item and what the listing
            -- did with it, in the saved diagnostics (diag.sellGrey), as
            -- UI/KitProbe.lua keeps diag.kitDrawn. Text fields only.
            local function saveGrey(listing)
                local g = type(listing) == "table" and listing.grey or nil
                if type(g) ~= "table" or type(client.saved) ~= "function" then return end
                local ok, db = pcall(client.saved, id.accountDB)
                if not ok or type(db) ~= "table" then return end
                if type(db.diag) ~= "table" then db.diag = {} end
                local row = {}
                for _, f in ipairs({ "item", "rule", "why", "counts" }) do
                    if type(g[f]) == "string" then row[f] = g[f] end
                end
                db.diag[SellList.DIAG_KEY] = row
            end
            -- byAsk: true when the player asked for the list (Show()).
            relist = function(byAsk)
                -- Off only when the player turned it off; a missing row is on.
                -- The setting governs showing by itself, not an ask.
                if not byAsk and ctx.settings:get(SellList.SETTING) == false then
                    hide()
                    return
                end
                -- Closed by the player: a bag change does not bring it back.
                if closed and not byAsk then return end
                if not visit then visit = SellList.Current(ctx.use) end
                local listing = SellList.Listing(client, ctx.store, SellList.Held(visit), visit)
                visitListing = listing
                local lines = SellList.LinesOf(listing)
                saveGrey(listing)
                shows = shows + 1
                last = lines
                if draw(listing) then
                    if panel then panel.show(false) end
                    return
                end
                -- No kit window, or it would not take the listing: as text.
                if win then win.show(false) end
                local p = textPanel()
                if p then
                    p.setLines(lines)
                    p.show(true)
                end
            end
            -- Fault 23: the automatic sale of one visit, planned from
            -- the visit's own listing — the same listing the window
            -- shows, so what it says will be sold is what is sold. When
            -- the window did not list (its setting is off), the listing
            -- is worked out here without drawing anything.
            local function autoSell()
                -- The switches first: with both off, nothing is read
                -- for a sale that will not happen.
                local junkOn, allOn = SellList.Switches(function(key)
                    if ctx.settings and type(ctx.settings.get) == "function" then
                        local ok, v = pcall(ctx.settings.get, ctx.settings, key)
                        if ok then return v end
                    end
                    return nil
                end)
                -- With both switches off, automatic selling is off:
                -- nothing is read for a sale that will not happen, and
                -- no "nothing was sold" line is said. (A per-item tick
                -- still marks its item in the listing.)
                if not junkOn and not allOn then return end
                local listing = visitListing
                if not listing then
                    if not visit then visit = SellList.Current(ctx.use) end
                    listing = SellList.Listing(client, ctx.store, SellList.Held(visit), visit)
                    saveGrey(listing)
                    shows = shows + 1
                    last = SellList.LinesOf(listing)
                    visitListing = listing
                end
                if listing.unavailable then
                    if type(client.print) == "function" then
                        client.print(tostring(id.title) .. ": " .. SellList.AUTO_UNKNOWN)
                    end
                    return
                end
                unitOf = {}
                local list = {}
                if type(listing.list) == "table" then list = listing.list end
                local listRows = {}
                if type(list.rows) == "table" then listRows = list.rows end
                for _, row in ipairs(listRows) do
                    if row.basis == ns.Prices.OBSERVED and type(row.unit) == "number" then
                        unitOf[row.key] = row.unit
                    end
                end
                local bag = ns.SellView.Bag(listing.stacks, client.itemInfo)
                local protect = SellList.ProtectedKeys(bag, listing.context, listing.grants)
                local steps = SellThese.AutoPlan(listing, bagSlots(), {
                    junk = junkOn, all = allOn, cap = SellList.AUTO_CAP, protect = protect })
                if steps then
                    autoRun = true
                    runner.start(steps)
                end
            end
            ctx.bus:on(SellList.NAME, "MERCHANT_SHOW", function()
                open = true
                asked = false       -- a new window: nothing was asked for yet
                closed = false
                visit = nil         -- and no evaluation yet
                visitListing = nil  -- nor a listing
                note = nil          -- nor a sell note
                soldHere = {}       -- nor anything sold here (E-12)
                relist()
                autoSell()
            end)
            ctx.bus:on(SellList.NAME, "MERCHANT_CLOSED", function()
                open = false
                asked = false
                closed = false
                visit = nil
                visitListing = nil
                runner.stop("closed")   -- a run stops with the window
                refreshPending = false  -- and no relist is owed after it
                hide()
            end)
            -- Something was sold, bought or moved by the player: the list
            -- follows the bags. Nothing when no merchant window is open.
            ctx.bus:on(SellList.NAME, SellList.BAG_EVENT, function()
                api.refresh()
            end)
            -- Item facts arrived late (lead section 340): a row whose price
            -- was not read yet becomes what it is. Nothing when no merchant
            -- window is open.
            -- A cold visit fires a burst of these: at most one relist per
            -- frame (the scheduler's next frame).
            ctx.bus:on(SellList.NAME, SellList.INFO_EVENT, function()
                if not open then return end
                refreshSoon()
            end)
            -- The reservations changed (a goal added or removed): this
            -- visit's evaluation is old, so drop it and list once again.
            -- Nothing when no merchant window is open.
            ctx.bus:on(SellList.NAME, ns.Reservations.CHANGED, function()
                if not open then return end
                visit = nil
                api.refresh()
            end)
            -- The frame last, after everything that can switch the module off.
            -- The kit window, where the player left it; hidden until a
            -- merchant opens. A function of the window's that raises is a
            -- problem; the kit not drawing at all is not one: the text
            -- panel stands in.
            local making = true
            local tree = ns.Kit.Window(SellList.ClosedTree(id))
            if tree and type(client.kitWindow) == "function" then
                local point, width, height = ns.Kit.Place(ctx.store:get("account", SellList.LAYOUT), tree)
                win = client.kitWindow(SellList.KIT_ID, tree, {
                    name = id.framePrefix .. "SellList",
                    point = point, width = width, height = height,
                    onMoved = function(to, w, h)
                        if type(to) ~= "table" then return end
                        ctx.store:set("account", SellList.LAYOUT,
                            { point = { to[1], to[2], to[3], to[4] }, width = w, height = h })
                    end,
                    onClose = function()
                        closed = true
                        asked = false
                    end,
                    failed = function(err)
                        if not making then k.problems:add(SellList.NAME, "window", tostring(err)) end
                    end,
                })
            end
            making = false
            if win then
                win.show(false)
            else
                textPanel()
            end
        end,
        -- Stopped: nothing is open as far as this module goes, so a later
        -- refresh() lists nothing.
        stop = function()
            open = false
            asked = false
            closed = false
            started = false
            visit = nil
            if sellRunner then sellRunner.stop("closed") end
            hide()
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.sellList = SellList.Declare(ns)
