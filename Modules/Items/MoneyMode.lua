-------------------------------------------------------------------------------
-- Flow - Items/MoneyMode.lua
-- Make money at the auction house: one switch, off until you turn it on (0.35.657).
--
-- "I went to the bank and expected this first pass of our step 1 to pull all
-- these items out of the bank. Are you expecting me to do this manually? ...
-- Do we need to have like an enable for that? Because this might confuse a lot
-- of people ... it's still pretty experimental. But if that's turned on, then
-- ... the money printer goes brr should happen automatically, right?"
--
-- Flow already knew what to sell and where (Disposition, Flow Banker, Flow
-- Auctions), but each part waited for its own window and its own click. With
-- the switch on, your Flow key does the selling errands, one press a move:
--   * at an open bank: Flow Banker's Move items (what's for the auction house
--     or a vendor comes out as your bags allow; what's kept goes in);
--   * at an open auction house: Flow Auctions' Post next (the dearest first,
--     at the price Flow would ask; things worth 5s or more a few at a time).
-- A press per auction is the game's rule (it takes a posting only from a
-- click or key of yours), so the key is that press. Off, nothing changes.
-------------------------------------------------------------------------------

local _, ns = ...
local MM = {}
ns.moneyMode = MM

function MM.On() return ns.db ~= nil and ns.db.ah ~= nil and ns.db.ah.money == true end
function MM.Set(on)
    ns.db.ah = ns.db.ah or {}
    ns.db.ah.money = on and true or nil
end

-- Pure: what the key does now. -> "bank" | "post" | nil
--   on: the switch; combat; atBank / atHouse: that window is open; out: stacks to move at the bank;
--   toPost: things to list
function MM.Next(on, combat, atBank, out, atHouse, toPost)
    if not on or combat then return nil end
    if atBank and (out or 0) > 0 then return "bank" end
    if atHouse and (toPost or 0) > 0 then return "post" end
    return nil
end

-- The buttons the key presses (secure "click": the press is yours, so the game takes it).
local buttons = {}
function MM.Button(kind)
    if buttons[kind] then return buttons[kind] end
    local b = CreateFrame("Button", "FlowMoney" .. kind, UIParent)
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -10, 10)
    b:SetAlpha(0)
    b:EnableMouse(false)
    b:SetScript("OnClick", function() MM.Press(kind) end)
    b:Show()
    buttons[kind] = b
    return b
end

function MM.Press(kind)
    if kind == "bank" then
        local B = ns.banker
        if B and B.Both then
            local ok, err = pcall(B.Both, B)
            ns:Log("money", "bank: Move items " .. (ok and tostring(err or "nothing") or ("failed: " .. tostring(err))))
        end
    elseif kind == "post" then
        local H = ns.auctionHub
        if H and H.PostNext then
            local ok, posted, why = pcall(H.PostNext, H)
            ns:Log("money", "post next: " .. (ok and (posted and "posted" or ("not posted: " .. tostring(why))) or ("failed: " .. tostring(posted))))
        end
    end
end

-- What's waiting at each.
function MM.BankOut()
    local B = ns.banker
    if not (B and B.TakeStacks and B.Stacks and B.List) then return 0 end
    local okT, take = pcall(B.TakeStacks)
    local okP, put = pcall(function() return B.Stacks(B.List()) end)
    return (okT and take or 0) + (okP and put or 0), okT and take or 0
end
function MM.ToPost()
    local P = ns.posting
    if not (P and P.List) then return 0, nil end
    local ok, list = pcall(P.List)
    list = ok and list or {}
    return #list, list[1]
end

-- What's waiting, worked out at most once a second (0.35.659: the key asks ten times a second, and the
-- list of what to post took 12 ms a second at the auction house).
MM.EVERY = 1
local memo = { at = -10 }
function MM.Now()
    local B, P = ns.banker, ns.posting
    local atBank = B and B.AtBank and B.AtBank() or false
    local atHouse = P and P.AtHouse and P.AtHouse() or false
    if not (atBank or atHouse) then memo.at = -10 return nil end
    local t = GetTime()
    if t - memo.at >= MM.EVERY or memo.atBank ~= atBank or memo.atHouse ~= atHouse then
        memo.at, memo.atBank, memo.atHouse = t, atBank, atHouse
        memo.out, memo.take, memo.n, memo.first = 0, 0, 0, nil
        if atBank then memo.out, memo.take = MM.BankOut() end
        if atHouse then memo.n, memo.first = MM.ToPost() end
    end
    return memo
end
ns:On("BAG_UPDATE_DELAYED", function() memo.at = -10 end)

-- (0.35.659) "Reloaded twice, sold some more stuff, but I don't see anything like what we discussed flow
-- money should do." The key shows a Flow action only when your rotation has nothing to suggest (a buff,
-- a form, a heal), so at the auction house it kept to that, and Post next stayed on Flow Auctions'
-- button. With the switch on, standing at the bank or the auction house, selling is what you're there
-- for: the step is urgent, and takes the key before the rotation's out-of-a-fight suggestions.
ns:Register("action", "money:sell", { order = 2.4, get = function()
    if not MM.On() then return nil end
    local m = MM.Now()
    if not m then return nil end
    local kind = MM.Next(true, InCombatLockdown(), m.atBank, m.out, m.atHouse, m.n)
    if kind == "bank" then
        return { type = "click", button = MM.Button("bank"), icon = "Interface\\Icons\\INV_Misc_Bag_10_Blue", urgent = true,
                 label = m.take > 0 and string.format("Flow Banker: take out %d stack(s) to sell", m.take) or "Flow Banker: put away what's kept" }
    elseif kind == "post" and m.first then
        local first = m.first
        local icon = ns.api and ns.api.ItemIcon and first.id and ns.api.ItemIcon(first.id) or "Interface\\Icons\\INV_Misc_Coin_01"
        local coin = ns.Money or tostring
        return { type = "click", button = MM.Button("post"), icon = icon, urgent = true,
                 label = string.format("Post %d x %s at %s each", first.count or 1, tostring(first.name), coin(first.each or 0)) }
    end
    return nil
end })

-- Pure: the line said on arrival (nil: nothing to say). keyName: the Flow key's binding (nil: none).
function MM.Hint(where, n, keyName)
    if (n or 0) <= 0 then return nil end
    local key = keyName and ("your Flow key (" .. keyName .. ")") or "your Flow key"
    if where == "bank" then
        return string.format("Selling with your Flow key: press %s to move %d stack(s): out what's for sale, in what's kept.", key, n)
    end
    return string.format("Selling with your Flow key: press %s to post %d thing(s), one press each. Flow Auctions' Sell view shows the prices.", key, n)
end
local function keyName()
    local C = ns.cast
    local keys = C and C.KeysOf and ns.db.cast and C.KeysOf(ns.db.cast) or {}
    return keys[1]
end
local function arrive(where)
    if not MM.On() then return end
    C_Timer.After(1.5, function()
        memo.at = -10
        local m = MM.Now()
        if not m then return end
        local n = where == "bank" and m.out or m.n
        local line = MM.Hint(where, n, keyName())
        ns:Log("money", string.format("at the %s: %d to %s", where == "bank" and "bank" or "auction house", n or 0, where == "bank" and "move" or "post"))
        if line then ns:Print(line) end
    end)
end
ns:On("BANKFRAME_OPENED", function() arrive("bank") end)
ns:On("AUCTION_HOUSE_SHOW", function() arrive("house") end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "auctions", label = "Make money at the auction house (experimental)",
        tip = "Your Flow key does the selling errands: at the bank it takes out what's for the auction house, "
            .. "at the auction house it posts the next thing, one press an auction, at the price Flow would ask. "
            .. "Off: Flow Banker and Flow Auctions wait for your clicks, as before.",
        get = MM.On, set = MM.Set }
end

ns.commands.money = function(arg)
    arg = (arg or ""):lower()
    if arg == "on" or arg == "off" then MM.Set(arg == "on") end
    ns:Print("making money at the auction house: " .. (MM.On() and "on (your Flow key takes out at the bank and posts at the auction house)" or "off")
        .. ". /flow money on | off")
end

function MM.Lines()
    local B, P = ns.banker, ns.posting
    local out = { string.format("Flow: make money at the auction house: %s", MM.On() and "on" or "off") }
    local all, take = MM.BankOut()
    local n, first = MM.ToPost()
    out[#out + 1] = string.format("  at the bank now: %s; stacks to move %d (%d to take out)", tostring(B and B.AtBank and B.AtBank() or false), all, take)
    out[#out + 1] = string.format("  at the auction house now: %s; things to post %d%s", tostring(P and P.AtHouse and P.AtHouse() or false), n,
        first and string.format(" (next: %d x %s)", first.count or 1, tostring(first.name)) or "")
    return out
end
