local _, ns = ...

-- KeepStrip (FLOW-PARITY C-32, the drawing half): the "Keep gear for:"
-- strip docked under the bag window — one tick per role of your class.
-- The mechanics are Gear/KeepDock.lua's (Zen's, C-32 (c)): this file
-- reads the dock's state (ns.use("gearKeepDock").State()) and draws
-- it; a tick click goes back through the dock's Click(role, on),
-- which writes the tick as the Flow Seller's does. Not a window: no
-- title bar; the words at its left are its label.
--
-- The look (MUSE-TO-CLAUDE-C32-C37-LOOKS.md, agreed as written):
-- the strip stands where the dock's place says — hard against the
-- bag window's bottom edge, below the money line, the window's full
-- width, the dock's own height (20). A tick is the kit's checkbox
-- part with the role's name in words — names only, no role icons.
-- Ticked: box filled, name full strength. While the parent "keep
-- off-spec gear" switch is off, the dock's state is greyed: the
-- strip stays visible, faded, its ticks off. In combat the dock is
-- read-only: the strip still draws, its ticks off, a click does
-- nothing. No "Build sets" button. Compact width: full names while
-- they fit; when they do not, the label shortens to "Keep for:" and
-- the names shorten by rule (below); boxes never shrink.
--
-- The names are the dock's — the class pack's (ns.Packs), read by
-- GearOffSpec — never a list of this file's own. Shortening by rule
-- (the lead's amendment, CLAUDE-TO-MUSE-C32-C37-AGREED.md): the
-- pack's own short name when a pack carries one, else the word in
-- brackets when the name has one ("Feral (Cat)" -> "Cat": the
-- bracket is what tells two such names apart), else the first word.
-- No hand-made table of nicknames.
--
-- Redraws: the client's bag redraw (client.onBagRedraw) and a
-- one-second tick beside it, for bag moves no redraw follows (the
-- dock's own follow tick does not tell the drawing). Each redraw
-- reads the state again, so the strip and the dock cannot disagree.
--
-- LOOK ONLY. Nothing here sells, buys or moves anything; the only
-- write is the dock's own Click.
--
--   KeepStrip.Dock(state) -> point, width, height | nil
--   KeepStrip.ShortRule(name) -> the shortened name
--   KeepStrip.ShortName(pack, role, name) -> the compact name
--   KeepStrip.Children(state, width, pack, action) -> the kit parts
--     state: GearKeepDock.State()'s shown state; action: { onTick(role, on) }
--   KeepStrip.Declare(k) -> api;  api.Refresh(), api.Shown()
--   ns.use(KeepStrip.NAME) -> { Refresh = api.Refresh, Shown = api.Shown }
--
-- Not seen in game: where the strip stands against the real bag
-- window (bagAnchor is a first guess on 16001), and the kit's
-- sideways (flow = "right") drawing of a headerless strip.

local KS = ns.KeepStrip or {}
ns.KeepStrip = KS

KS.NAME = "keepStrip"
KS.ID = "keepStrip"
-- The label's words are the dock's (GearKeepDock.LABEL); this is
-- only the fallback for a state that does not carry them.
KS.LABEL = "Keep gear for:"
KS.LABEL_SHORT = "Keep for:"
-- How wide one letter is taken to be when the builder works out
-- whether the full names fit: a count, not the game's fonts (the
-- fake client's own letter count, c.KIT_LETTER, is the same 7).
KS.LETTER = 7

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Where the strip stands, from the dock state's place: its top-left
-- at the place's top-left (the bag window's bottom-left), spanning
-- the place's full width, the place's own height tall. nil when the
-- state is hidden or its place is broken.
function KS.Dock(state)
    if type(state) ~= "table" or state.shown ~= true then return nil end
    local place = state.place
    if type(place) ~= "table" then return nil end
    local l, r, t, b = place.l, place.r, place.t, place.b
    if not (finite(l) and finite(r) and finite(t) and finite(b)) then return nil end
    if r <= l or t <= b then return nil end
    return { "TOPLEFT", "BOTTOMLEFT", l, t }, r - l, t - b
end

-- A name shortened by rule: the word in brackets when the name has
-- one, else its first word. A single word stands as it is.
function KS.ShortRule(name)
    if type(name) ~= "string" then return name end
    local inner = name:match("%(([^)]+)%)")
    if type(inner) == "string" and inner ~= "" then return inner end
    local first = name:match("^%S+")
    if type(first) == "string" and first ~= "" then return first end
    return name
end

-- The compact name for a role: the pack's own short name when the
-- pack carries one for the role, else the rule over the pack's name.
function KS.ShortName(pack, role, name)
    if type(pack) == "table" and type(pack.roles) == "table" then
        local row = pack.roles[role]
        if type(row) == "table" and type(row.short) == "string" and row.short ~= "" then
            return row.short
        end
    end
    return KS.ShortRule(name)
end

local function labelOf(state)
    if type(state.label) == "string" and state.label ~= "" then return state.label end
    return KS.LABEL
end

local function nameOf(row)
    if type(row.name) == "string" and row.name ~= "" then return row.name end
    return tostring(row.role)
end

-- Whether the full label and the full names fit the strip's width,
-- by the kit's own sizes (pad, the gaps, the checkbox's room) and
-- the letter count above. An estimate, as every offline width is.
function KS.NeedsCompact(state, width)
    if not finite(width) then return false end
    if type(state) ~= "table" or type(state.rows) ~= "table" then return false end
    local size = ns.Kit.look.size
    local w = 2 * size.pad + #labelOf(state) * KS.LETTER
    for _, row in ipairs(state.rows) do
        w = w + size.gap + size.check + size.gapSmall + #nameOf(row) * KS.LETTER
    end
    return w > width
end

-- The wired tick call of an action table, or nil (a tree drawn
-- without any: the parts then toggle nothing).
local function tickAction(action)
    if type(action) ~= "table" then return nil end
    if type(action.onTick) ~= "function" then return nil end
    return action.onTick
end

-- The strip's parts, from the dock's state: the label, then one
-- checkbox per row in the state's order. A row's box is filled as
-- the state says and usable as the state says (off while the dock
-- is greyed or read-only). While the state is greyed the label is
-- a faded line; read-only alone does not fade it.
function KS.Children(state, width, pack, action)
    if type(state) ~= "table" or type(state.rows) ~= "table" then return {} end
    local compact = KS.NeedsCompact(state, width)
    local label = labelOf(state)
    if compact then label = KS.LABEL_SHORT end
    local labelPart = { kind = "line", key = "label", text = label }
    if state.greyed == true then labelPart.kind = "fadedLine" end
    local kids = { labelPart }
    local onTick = tickAction(action)
    for _, row in ipairs(state.rows) do
        if type(row) == "table" and type(row.role) == "string" then
            local name = nameOf(row)
            if compact then name = KS.ShortName(pack, row.role, name) end
            local enabled = true
            if row.enabled == false then enabled = false end
            local part = { kind = "checkbox", key = "keep." .. row.role, label = name,
                checked = row.checked == true, enabled = enabled, onToggle = function() end }
            if onTick ~= nil then
                local tick = onTick
                local role = row.role
                part.onToggle = function(on) tick(role, on == true) end
            end
            kids[#kids + 1] = part
        end
    end
    return kids
end

function KS.Declare(k)
    local api = {}
    local ctx, handle = nil, nil

    local function dock()
        if type(k) ~= "table" or type(k.use) ~= "function" then return nil end
        local d = k.use("gearKeepDock")
        if type(d) == "table" then return d end
        return nil
    end

    local function ask(name, ...)
        local c = nil
        if ctx ~= nil then c = ctx.client end
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local got = { pcall(c[name], ...) }
        if not got[1] then return nil end
        return got[2], got[3]
    end

    -- The class pack, for the compact names' short-name lookup only;
    -- the names themselves are the dock's.
    local function pack()
        local class = ask("class")
        if type(class) ~= "string" then return nil end
        if type(ns.Packs) ~= "table" then return nil end
        local p = ns.Packs[class]
        if type(p) == "table" then return p end
        return nil
    end

    local function hide()
        if handle ~= nil and handle.shown() then handle.show(false) end
    end

    function api.Refresh()
        if ctx == nil then return end
        local d = dock()
        if d == nil or type(d.State) ~= "function" then return hide() end
        local ok, state = pcall(d.State)
        if not ok or type(state) ~= "table" or state.shown ~= true then return hide() end
        local point, width, height = KS.Dock(state)
        if point == nil then return hide() end
        local c = ctx.client
        if type(c) ~= "table" or type(c.kitWindow) ~= "function" then return hide() end
        local action = { onTick = function(role, on)
            local dd = dock()
            if dd ~= nil and type(dd.Click) == "function" then pcall(dd.Click, role, on) end
            api.Refresh()
        end }
        local tree, why = ns.Kit.Window({ id = KS.ID, flow = "right",
            width = width, height = height, closable = false, escape = false, movable = false,
            children = KS.Children(state, width, pack(), action) })
        if tree == nil then
            k.problems:add(KS.NAME, "tree", tostring(why))
            return
        end
        if handle ~= nil then
            handle.update(tree)
            handle.place(point, width, height)
            handle.show(true)
            return
        end
        local id = k.id or ns.id
        handle = c.kitWindow(KS.ID, tree, {
            name = id.framePrefix .. "KeepStrip",
            point = point, width = width, height = height,
            failed = function(err) k.problems:add(KS.NAME, "draw", tostring(err)) end,
        })
        if handle == nil then
            k.problems:add(KS.NAME, "window", "the client could not draw the window")
            return
        end
        handle.show(true)
    end

    function api.Shown()
        if handle == nil then return false end
        return handle.shown() == true
    end

    k:Module({
        name = KS.NAME,
        needs = { "client" },
        provides = { Refresh = api.Refresh, Shown = api.Shown },
        ticks = { { every = 1, when = "always", run = function() api.Refresh() end } },
        start = function(c)
            ctx = c
            local cl = nil
            if type(c) == "table" then cl = c.client end
            if type(cl) == "table" and type(cl.onBagRedraw) == "function" then
                pcall(cl.onBagRedraw, function() api.Refresh() end)
            end
        end,
        stop = function()
            if handle ~= nil then handle.close() end
            handle = nil
            ctx = nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.keepStrip = KS.Declare(ns)
