-------------------------------------------------------------------------------
-- Flow - Items/ItemTip.lua
-- Everything Flow says on an item's tooltip, short unless you hold Ctrl (0.35.598).
--
-- "The tooltips on items are getting pretty comprehensive, so maybe what we
-- need to do is just say hold control for details ... we'll show the full text
-- of everything. We can even start to add auction house data ... keep it nice
-- and clean and separated with some horizontal rules."
--
-- Each thing Flow knows about an item is a part (gear scores, what Flow does
-- with it in your bags, a quest it's for, how many you have, where it comes
-- from, the auction house). Parts used to add their own lines from hooks of
-- their own, in whatever order the game ran them. Now one hook asks each part
-- for its lines and lays them out:
--   * short (the default): a thin rule under the game's own lines, then each
--     part's one most useful line, then "Hold Ctrl for details" when anything
--     was left out;
--   * holding Ctrl: every line of every part, a thin rule between parts. Press
--     or let go of Ctrl over an item and the tooltip changes at once.
-- Flow Settings, Gear and Loot: "Short item tooltips (hold Ctrl for
-- everything)". Off: always everything.
--
--   ns:Register("itemTipPart", key, { order = n, write = function(tooltip, link, id) ... end,
--       brief = function(lines) -> { line indexes } (default: the first),
--       anyTooltip = true (also the comparison and chat-link tooltips; default: GameTooltip only) })
-- A part writes with tooltip:AddLine / AddDoubleLine as before; Flow keeps
-- them and decides what shows. The older "itemTip" registrations are parts too.
-------------------------------------------------------------------------------

local _, ns = ...
local IT = {}
ns.itemTip = IT

IT.RULE = "|TInterface\\Buttons\\WHITE8X8:1:190:0:0:8:8:0:8:0:8:70:70:70|t"
IT.HINT = "Hold Ctrl for details"
-- Where the older "itemTip" registrations go among the parts.
IT.ORDER = { disposition = 10, questFor = 15, skillBoosters = 16, hearthPin = 60 }
-- (0.35.645) A part's short line, cut down when Ctrl isn't held. What Flow does with an item says its
-- reason, then the details and the price again ("more than your professions need (3 kept, for
-- Skinning: Camp Chair); about 33c each at the auction house"): short, just what and why; the price
-- is the auction house line's, the rest is under Ctrl.
function IT.ShortDisposition(text)
    if type(text) ~= "string" then return text end
    local t = text:gsub(";%s*about [^;]- at the auction house", ""):gsub("%s*%b()", "")
    return t
end
IT.SHORTEN = { disposition = IT.ShortDisposition }

function IT.Short() return not (ns.db and ns.db.itemTip and ns.db.itemTip.short == false) end

-- (0.35.611) Pure: a line without "Flow" in front: "it says flow : and then it says flow again. And we
-- own so much of that real estate on the bottom half of that tooltip now. I don't think we need to say
-- flow in there. Just give them the data." "Flow: x" -> "x" (after a colour code too), "Flow score" ->
-- "Score". Flow's own lines elsewhere (chat, its windows) keep it.
function IT.Plain(text)
    if type(text) ~= "string" then return text end
    local t = text:gsub("^(%s*)Flow:%s*", "%1"):gsub("^(%s*|c%x%x%x%x%x%x%x%x)Flow:%s*", "%1")
    t = t:gsub("^(%s*)Flow score", "%1Score")
    return t
end
-- A stand-in tooltip a part writes to: its lines are kept, anything else
-- (GetOwner, GetItem...) is the real tooltip's. tooltip.flowReal: the real one.
function IT.Recorder(real)
    local r = { lines = {}, flowReal = real }
    function r.AddLine(self, text, cr, cg, cb, wrap)
        if text == nil then return end
        self.lines[#self.lines + 1] = { text = IT.Plain(tostring(text)), r = cr, g = cg, b = cb, wrap = wrap }
    end
    function r.AddDoubleLine(self, left, right, lr, lg, lb, rr, rg, rb)
        self.lines[#self.lines + 1] = { text = IT.Plain(tostring(left or "")), right = tostring(right or ""), r = lr, g = lg, b = lb, rr = rr, rg = rg, rb = rb }
    end
    function r.Show() end
    return setmetatable(r, { __index = function(_, k)
        local v = real and real[k]
        if type(v) == "function" then return function(_, ...) return v(real, ...) end end
        return v
    end })
end

-- Pure: the rows to add. parts: { { key, lines, brief = { indexes } | nil } }, in order; full: every
-- line. -> { { text, r, g, b, wrap } | { rule = true } | { hint = true } }
function IT.Layout(parts, full)
    local out, dropped, any = {}, false, false
    -- (0.35.647) A part marked top (the auction price) puts its first line first, with the game's own
    -- lines above Flow's rule (right under its Sell Price); the rest of it stays in its place.
    local rest = {}
    for _, p in ipairs(parts or {}) do
        local lines = p.lines or {}
        if p.top and #lines > 0 then
            out[#out + 1] = lines[1]
            local more = {}
            for i = 2, #lines do more[#more + 1] = lines[i] end
            rest[#rest + 1] = { key = p.key, lines = more, brief = {} }
        else
            rest[#rest + 1] = p
        end
    end
    for _, p in ipairs(rest) do
        local lines = p.lines or {}
        if #lines > 0 then
            if full then
                out[#out + 1] = { rule = true }
                for _, l in ipairs(lines) do out[#out + 1] = l end
            else
                if not any then out[#out + 1] = { rule = true } end
                local keep = p.brief or { 1 }
                local kept = {}
                for _, i in ipairs(keep) do
                    if lines[i] and not kept[i] then
                        kept[i] = true
                        local l = lines[i]
                        -- (0.35.645: a part may cut its short line down; the whole of it is under Ctrl.)
                        if p.shorten and type(l.text) == "string" then
                            local okS, s = pcall(p.shorten, l.text)
                            if okS and type(s) == "string" and s ~= l.text then
                                l = { text = s, r = l.r, g = l.g, b = l.b, wrap = l.wrap, right = l.right, rr = l.rr, rg = l.rg, rb = l.rb }
                                dropped = true
                            end
                        end
                        out[#out + 1] = l
                    end
                end
                for i = 1, #lines do if not kept[i] then dropped = true end end
            end
            any = true
        end
    end
    if dropped then out[#out + 1] = { hint = true } end
    return out
end

-- Pure: the gear part's short lines: its score, and what to do with it (keep, sell, upgrade, can't use).
IT.GEAR_WORDS = { "Upgrade", "Keep", "Sell", "can't use", "haven't trained" }
function IT.GearBrief(lines)
    local out = {}
    for i, l in ipairs(lines or {}) do
        local text = l.text or ""
        local hit = i == 1
        for _, w in ipairs(IT.GEAR_WORDS) do if text:find(w, 1, true) then hit = true end end
        if hit then out[#out + 1] = i end
    end
    return out
end

-- The parts in order: { key, def }.
local function parts()
    local list = {}
    for key, def in ns:Each("itemTipPart") do list[#list + 1] = { key = key, def = def } end
    for key, fn in ns:Each("itemTip") do
        list[#list + 1] = { key = key, def = { order = IT.ORDER[key] or 20, write = function(tt, link) return fn(tt, link) end, quiet = true,
            shorten = IT.SHORTEN[key] } }
    end
    table.sort(list, function(a, b)
        local oa, ob = a.def.order or 50, b.def.order or 50
        if oa ~= ob then return oa < ob end
        return tostring(a.key) < tostring(b.key)
    end)
    return list
end

local function addRows(tooltip, rows)
    for _, row in ipairs(rows) do
        if row.rule then
            tooltip:AddLine(IT.RULE)
        elseif row.hint then
            tooltip:AddLine(IT.HINT, 0.5, 0.5, 0.5)
        elseif row.right then
            tooltip:AddDoubleLine(row.text, row.right, row.r or 1, row.g or 1, row.b or 1, row.rr or 1, row.rg or 1, row.rb or 1)
        else
            tooltip:AddLine(row.text, row.r or 1, row.g or 1, row.b or 1, row.wrap)
        end
    end
end

-- Asks every part about the item and adds what shows. full: nil = by Ctrl and the setting.
function IT.Fill(tooltip, link, full)
    if not (tooltip and link) then return 0 end
    local id = tonumber(tostring(link):match("item:(%d+)"))
    if full == nil then full = not IT.Short() or (IsControlKeyDown and IsControlKeyDown()) or false end
    -- (A Flow window that says all this itself about the thing under the mouse, Flow Banker's
    -- cells, asks for none of the quiet parts: ns.tipQuiet = that frame.)
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    local quiet = ns.tipQuiet ~= nil and owner == ns.tipQuiet
    local got = {}
    for _, p in ipairs(parts()) do
        local def = p.def
        if (def.anyTooltip or tooltip == GameTooltip) and not (quiet and def.quiet) then
            local rec = IT.Recorder(tooltip)
            local ok = pcall(def.write, rec, link, id)
            if ok and #rec.lines > 0 then
                local brief
                if def.brief then
                    local okB, b = pcall(def.brief, rec.lines)
                    brief = okB and b or nil
                end
                got[#got + 1] = { key = p.key, lines = rec.lines, brief = brief, shorten = def.shorten, top = def.top }
            end
        end
    end
    local rows = IT.Layout(got, full)
    addRows(tooltip, rows)
    if #rows > 0 then tooltip:Show() end
    IT.lastFull = full
    return #rows
end

-- One hook for every item tooltip.
local function onItem(tooltip)
    if not (tooltip and tooltip.GetItem) then return end
    local _, link = tooltip:GetItem()
    if link then pcall(IT.Fill, tooltip, link) end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip) onItem(tooltip) end)
else
    for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
        if tt and tt.HookScript then
            -- (OnTooltipSetItem can fire twice for one hover: Flow's lines once.)
            tt:HookScript("OnTooltipSetItem", function(self)
                if self.flowDone then return end
                self.flowDone = true
                onItem(self)
            end)
            tt:HookScript("OnTooltipCleared", function(self) self.flowDone = nil end)
        end
    end
end

-- Ctrl pressed or let go over an item: the tooltip again, short or full.
function IT.Redraw()
    local tt = GameTooltip
    if not (tt and tt:IsShown() and tt.GetItem) then return false end
    local _, link = tt:GetItem()
    if not link then return false end
    if tt.RefreshData then
        local ok = pcall(tt.RefreshData, tt)
        if ok then return true end
    end
    local owner = tt:GetOwner()
    local enter = owner and owner.GetScript and owner:GetScript("OnEnter")
    if enter then return (pcall(enter, owner)) end
    return false
end
ns:On("MODIFIER_STATE_CHANGED", function(key)
    if not IT.Short() then return end
    if key == "LCTRL" or key == "RCTRL" then pcall(IT.Redraw) end
end)

ns:OnLoad(function(saved) saved.itemTip = saved.itemTip or {} end)

if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck({
        group = "gear",
        label = "Short item tooltips (hold Ctrl for everything)",
        tip = "On: under an item's own lines Flow says one line of each thing it knows (its score and what to do with it, how many you have, "
            .. "where it comes from, the auction house price), and \"Hold Ctrl for details\". Hold Ctrl: all of it, with a thin rule between each part. "
            .. "Off: always all of it.",
        get = function() return IT.Short() end,
        set = function(on) ns.db.itemTip.short = on and true or false end,
    })
end
