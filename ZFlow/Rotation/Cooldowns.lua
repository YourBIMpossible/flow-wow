local _, ns = ...
-- The Cooldowns readings (button spec Step 2, lead section 624), and —
-- until the fault 10 restoration, slice 3 — a display of its own: one
-- small face for each spell or item the rotation was offering that was
-- on its own cooldown, the dark sweep over the picture and the seconds
-- in the middle, in a row at its own saved place (Separate) or as one
-- big face beside the Flow button (Combined).
--
-- The display stands down (slice 3): upstream Flow has no such group —
-- the cooldown sweep and the seconds live on the one button's face for
-- its spell (slice 1) and on the deck's pictures for the modifier
-- spells (slice 4). The standalone group, the combined face, the grip
-- and the cooldowns.place row are retired; no face is made here any
-- more. What stays is what the face and the deck read:
--
--   CD.Text    — the seconds in the original's bare format: whole
--                seconds at ten and above, one decimal under ten,
--                minutes rounded up at sixty; under CD.MIN_LEFT
--                seconds nothing is written, so the global cooldown
--                after a cast never flashes a number.
--   CD.Tracked — the tracked set for one driver view: the rotation's
--                own plan (the Flow button's spell and the modifier
--                slots) plus the self button's buff pick, and past
--                those every spell the view's snapshot rows call
--                known (fault 21: the plan alone holds one pick per
--                slot, so a long cooldown behind other names in its
--                slot list was never asked about).
--   CD.Order   — soonest ready first; the Flow button's own spell
--                wins a tie, then plan order.
--   CD.ModeOf  — the flowButton.layout reading ("combined" only when
--                the setting says so), kept for the deck.
--
-- A cooldown that cannot be read shows nothing anywhere: the readings
-- never guess, and in a fight, where the time is hidden, the reads
-- answer nil. Not seen in game.
local CD = {}
ns.Cooldowns = CD

local D = ns.RotationDriver

CD.NAME = "cooldowns"
CD.MIN_LEFT = 1.5 -- at or under this many seconds left, no seconds are written (the global cooldown)

-- The seconds as they are written on a face: nil when the time is
-- not a number or is at the threshold (the global cooldown is not
-- worth a number); else the bare count.
function CD.Text(left)
    if type(left) ~= "number" or left ~= left then return nil end
    if left <= CD.MIN_LEFT then return nil end
    if left >= 60 then return string.format("%dm", math.ceil(left / 60)) end
    if left >= 10 then return string.format("%d", math.floor(left + 0.5)) end
    return string.format("%.1f", left)
end

-- The layout mode from the setting's value: only "combined" combines.
function CD.ModeOf(value)
    if value == "combined" then return "combined" end
    return "separate"
end

-- Soonest ready first; on a tie the Flow button's own spell (first)
-- stands ahead, then the order the rows came in.
function CD.Order(rows)
    local out = {}
    if type(rows) == "table" then
        for i = 1, #rows do
            local r = rows[i]
            if type(r) == "table" then out[#out + 1] = { row = r, at = i } end
        end
    end
    table.sort(out, function(a, b)
        local la, lb = a.row.left, b.row.left
        if type(la) ~= "number" then la = math.huge end
        if type(lb) ~= "number" then lb = math.huge end
        if la ~= lb then return la < lb end
        if (a.row.first == true) ~= (b.row.first == true) then return a.row.first == true end
        return a.at < b.at
    end)
    local sorted = {}
    for i = 1, #out do sorted[i] = out[i].row end
    return sorted
end

local function ask(client, name, ...)
    if type(client) ~= "table" or type(client[name]) ~= "function" then return nil end
    local ok, got = pcall(client[name], ...)
    if not ok then return nil end
    return got
end

-- One plan entry -> a tracked row { kind, id }, or nil: a spell name
-- the client cannot number, or an item that carries no number, is
-- left out rather than guessed at.
local function resolve(client, entry, first)
    if type(entry) ~= "table" then return nil end
    if type(entry.spell) == "string" then
        local id = ask(client, "spellId", entry.spell)
        if type(id) ~= "number" then return nil end
        local row = { kind = "spell", id = id }
        if first then row.first = true end
        return row
    end
    local item = entry.item
    local id = nil
    if type(item) == "number" then
        id = item
    elseif type(item) == "string" then
        local digits = string.match(item, "^item:(%d+)$")
        if digits ~= nil then id = tonumber(digits) end
    end
    if id == nil then return nil end
    local row = { kind = "item", id = id }
    if first then row.first = true end
    return row
end

local function packOf(client)
    local class = ask(client, "class")
    if type(class) ~= "string" or type(ns.Packs) ~= "table" then return nil end
    return ns.Packs[class]
end

-- The tracked set for one driver view, in plan order (the Flow
-- button's slot first, marked first), each spell or item once, the
-- self button's buff pick next, then every spell the view's snapshot
-- rows call known, by name. Not a plan view: nothing.
function CD.Tracked(client, view)
    local rows = {}
    if type(view) ~= "table" or type(view.attrs) ~= "table" or view.attrs.ok ~= true then return rows end
    if type(ns.ClickSlots) ~= "table" or type(ns.ClickSlots.Plan) ~= "function" then return rows end
    local ok, plan = pcall(ns.ClickSlots.Plan, view.attrs.button, nil)
    if not ok or type(plan) ~= "table" then return rows end
    local seen = {}
    local slots = ns.ClickSlots.SLOTS
    if type(slots) ~= "table" then slots = { "key" } end
    for i = 1, #slots do
        local entry = plan[slots[i]]
        local row = resolve(client, entry, slots[i] == "key")
        if row ~= nil then
            local mark = row.kind .. ":" .. tostring(row.id)
            if seen[mark] ~= true then
                seen[mark] = true
                rows[#rows + 1] = row
            end
        end
    end
    local FB = ns.FlowButton
    if type(FB) == "table" and type(FB.SelfPick) == "function" then
        local okPick, pick = pcall(FB.SelfPick, view.snapshot, packOf(client), plan.key)
        if okPick then
            local row = resolve(client, pick, false)
            if row ~= nil then
                local mark = row.kind .. ":" .. tostring(row.id)
                if seen[mark] ~= true then
                    seen[mark] = true
                    rows[#rows + 1] = row
                end
            end
        end
    end
    -- Fault 21: the plan's picks are one name per slot, so the spells
    -- a player most wants to watch — the long cooldowns — can sit
    -- outside the plan for their whole wait. The view's snapshot rows
    -- already name every spell in the pack and which ones the player
    -- knows; those join the set, by name, each once. A row the
    -- snapshot does not call known is left out: never guessed.
    local spells = nil
    if type(view.snapshot) == "table" then spells = view.snapshot.spells end
    if type(spells) == "table" then
        local names = {}
        for name, row in pairs(spells) do
            if type(name) == "string" and type(row) == "table" and row.known == true then
                names[#names + 1] = name
            end
        end
        table.sort(names)
        for i = 1, #names do
            local row = resolve(client, { spell = names[i] }, false)
            if row ~= nil then
                local mark = row.kind .. ":" .. tostring(row.id)
                if seen[mark] ~= true then
                    seen[mark] = true
                    rows[#rows + 1] = row
                end
            end
        end
    end
    return rows
end

-- The module: no window, no faces, no settings row. The readings
-- above are the module now; the kernel registration stays so the
-- module's state reads as started and anything that asks for it by
-- name finds it.
function CD.Declare(k)
    local api = {}
    k:Module({
        name = CD.NAME,
        needs = { "client", "store", "bus", D.NAME },
        start = function(ctx) end,
        stop = function() end,
    })
    return api
end

ns.cooldowns = CD.Declare(ns)
