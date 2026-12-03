local _, ns = ...

-- BuffStrip (old-Flow parity R6): the buffs on you with the time left,
-- in a small strip under the player frame. A buff close to running out says
-- so, and one of your class buffs that ran out stays named for a while, so a new player knows
-- which buff to cast again and when. LOOK ONLY: it casts nothing and holds
-- no spell; the buff button (Rotation/FlowButton.lua) is where a buff is
-- cast, by the player's own click.
--
-- Which buffs: whatever is on you. What is on you and for how long:
-- client.playerBuffs() — every buff on the player gets a row (fault 12,
-- the owner, 2026-12-01: the strip showed only Devotion Aura while six
-- buffs were on him, because the rows were built from the class pack's
-- name list and every real buff not on that list was thrown away). The
-- class pack's own list, options.selfBuffs.rows (read, never changed),
-- now drives only the ran-out notes below: a pack buff that just ran
-- out stays named for a while.
-- A buff the game gives no time for shows as on, with no time; a read that
-- did not answer hides the strip, it is never shown as "missing".
--
-- The strip is shown only while it has something to say: a buff on
-- you, or a pack buff that just ran out. A buff counts as run out only when it was
-- last seen with BuffStrip.SOON seconds or less: one you replaced or
-- clicked off is not nagged about.
--
-- Where: under the player frame (client.frameRect), until the player drags
-- it; the dragged place is saved (account, BuffStrip.PATH).
--
--   BuffStrip.Time(seconds) -> "12 min" | "40 s" | nil (no time to show)
--   BuffStrip.Rows(names, buffs, gone, peaks) -> { { name, left, soon, gone, full } }
--   BuffStrip.Children(rows, icons, direction) -> the kit parts
--   BuffStrip.Dock(rect, screenW, screenH, height, direction) -> point | nil
--   BuffStrip.Bottom(point, height) -> point | nil
--   BuffStrip.Declare(k) -> api;  api.Refresh(), api.Shown(), api.rows()
--   ns.use(BuffStrip.NAME) -> { Rows = api.rows, Shown = api.Shown }
--
-- The owner's form (2026-11-28): "I do not want a header I just
-- need rows that draw down as the time draws down. With options
-- in any direction the user chooses based on their UI
-- preference." So the strip has NO header: no title on its
-- window, no close button, and no standing line that says what
-- it is — the rows are the strip (this supersedes lead section
-- 578's standing line for this strip). And the rows run in the
-- direction the player picks (BuffStrip.GROW): down as before,
-- up (the rows run upward from where the strip stands), or
-- right / left (the window carries the choice as its flow; the
-- sideways drawing is the client's, a CLIENT NEED in the
-- READY). A timed buff's bar still drains as its time draws
-- down.
--
-- The restyle (owner, 2026-12-01): he pointed at ElkBuffBars as
-- the visual he wants — clean icon + name + draining bar rows,
-- NO heavy frame — and called the strip's stone kit frame, its
-- top row clipped at the frame's top edge, "disgusting". So the
-- strip now asks for NO frame at all: BuffStrip.BARE stands on
-- the window tree it hands the client (tree.bare), beside the
-- title it already does not give. The rows stand on the screen
-- by themselves; a buff with no end keeps ElkBuffBars' form —
-- its row, faded, with no timer bar. The kit carries the ask
-- untouched (Kit.Window neither knows nor drops it: the field is
-- set on the tree it returns); the client's c.kitWindow drawing
-- it — no fill, no border, no stock frame art for a bare tree —
-- is the CLIENT NEED named in this slice's READY. Until the
-- client honours it, the module's ask stands pinned by its
-- tests and the frame the owner rejected is the client's
-- drawing, not this file's choice.
--
-- Not seen in game: where the strip stands against the real player frame,
-- and whether every class buff here is in the game's buff list by the name
-- the class pack uses.

local B = ns.BuffStrip or {}
ns.BuffStrip = B

B.NAME = "buffStrip"
B.ID = "buffStrip"
B.SETTING = "combat.buffStrip"
B.GROW = "combat.buffStripDirection"
B.DIRECTIONS = { "down", "up", "right", "left" }
B.PATH = "layout.buffStrip"
B.FRAME = "PlayerFrame"
B.EVERY = 1
B.SOON = 60
B.KEEP = 120
B.GAP = 4
B.WIDTH, B.PAD, B.ROW = 220, 16, 32
-- No title bar (the owner's form): the height covers the kit drawer's
-- own arithmetic (UI/Kit/Theme.lua): 12 padding above and 12 below, a
-- 24 line, a 14 bar, and 8 between two parts. Counted as B.PAD (the
-- drawer's 24 of padding less the one gap every row's count carries)
-- + B.ROW a row (the line and the gap after it) + B.BAR a timed bar
-- (the bar and the gap after it): one aura row stands 48, one timed
-- row 70. The old numbers (10/30/18) asked for 40 for that one row and
-- the drawer clipped it (owner screenshots 2026-12-01).
B.BAR = 22     -- the room a timed buff's bar stands in (bar and its gap)
B.BARE = true  -- the strip's form: no frame, no fill, no border (restyle above)
B.ON = "on"
-- Wording sized to the sub-line's room (B.SUB_ROOM below): "Runs
-- out soon" and the action, whole. The longer "Cast it again."
-- stands only at a ran-out row's right, where the room is its own.
B.SOON_TEXT = "Runs out soon. Cast it."
B.GONE_TEXT = "Cast it again."
B.LABEL = "Show your buffs and their time left"
B.HELP = "A small strip under your player frame lists the buffs on you with the time left, soonest to run out first, and names one of your class buffs that ran out so you can cast it again."
B.GROW_LABEL = "Which way the buff rows run"
B.GROW_HELP = "Down, up, right or left, as your screen layout suits."

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A text cut to its room, at the end of a word, with three dots (the
-- SettingsOptions.Short shape, as the overflow pass cuts names); a
-- text that fits stands whole.
local function cut(text, most)
    if type(text) ~= "string" or #text <= most then return text end
    local room = most - 3
    local at = room
    while at > 0 and text:sub(at + 1, at + 1) ~= " " do at = at - 1 end
    if at < room / 2 then at = room end
    return text:sub(1, at) .. "..."
end

-- Overflow audit: the strip is B.WIDTH wide and its saved place keeps
-- only a point, so it is never wider. The kit pane is 220 - 2*12 =
-- 196 (Theme pad); a name stands beside its icon (28) and what is at
-- its right, which the client measures at the small font (~5.3 px a
-- letter): a time ("59 min" at most) reserves ~44, "on" ~23, and
-- "Cast it again." ~86. At the label font's ~6.4 px a letter the
-- name's room is 19, 22 and 12 letters. A longer name is cut and the
-- whole name stands on hover; wrapping is not the fix here, because
-- B.Height counts one line a row and a wrapped name would push the
-- strip's last row past its counted height.
local NAME_TIMED, NAME_AURA, NAME_GONE = 19, 22, 12

-- The text as the row shows it, and the whole text for its hover
-- when it was cut (nil when it stands whole).
local function shown(text, most)
    local cutText = cut(text, most)
    if cutText == text then return cutText, nil end
    return cutText, text
end

-- The sub-line's room, counted the overflow audit's way: the pane
-- is B.WIDTH - 2*12 = 196 (Theme pad); the line's words start past
-- the icon (28); at its right stands the time, whose reserve the
-- name arithmetic counts as 44; what is left is 124 px, and the
-- sub draws at the small font (~5.3 px a letter): 23 letters. The
-- standing action line is worded to fit; a longer one is cut at a
-- word end by shown() above, never left for the drawer to cut
-- mid-word (owner screenshot 2026-12-02: "Runs out soon. Cast
-- it a…").
B.SUB_ROOM = 23

function B.Time(seconds)
    if not finite(seconds) or seconds < 0 then return nil end
    if seconds >= 3600 then return string.format("%d h", math.floor(seconds / 3600 + 0.5)) end
    if seconds >= 90 then return string.format("%d min", math.floor(seconds / 60 + 0.5)) end
    return string.format("%d s", math.floor(seconds + 0.5))
end

-- names: the class pack's buffs, used ONLY for the ran-out rows at
-- the end. buffs: client.playerBuffs()
-- ({ [name] = seconds left, math.huge (no end) or true (time not known) }).
-- gone: { [name] = true } for those that ran out. peaks: { [name] =
-- seconds }, the longest time each buff has been seen with — a timed
-- row carries it as `full`, the bar's full length. The rows on you
-- come from the buffs read itself, never from the name list: timed
-- buffs first, soonest to run out first (the rows draw down, so the
-- one going first stands first); then the ones with no end, by
-- name; then the ran-out rows, in the pack's order.
function B.Rows(names, buffs, gone, peaks)
    local out = {}
    if type(buffs) ~= "table" then return out end
    local timed, on = {}, {}
    for name, left in pairs(buffs) do
        if type(name) == "string" and left ~= nil and left ~= false then
            local secs = finite(left) and left or nil
            local row = { name = name, left = secs, soon = secs ~= nil and secs <= B.SOON }
            if secs ~= nil and type(peaks) == "table" then
                local peak = peaks[name]
                if finite(peak) and peak > 0 then row.full = peak end
            end
            if secs ~= nil then
                timed[#timed + 1] = row
            else
                on[#on + 1] = row
            end
        end
    end
    table.sort(timed, function(a, b)
        if a.left ~= b.left then return a.left < b.left end
        return a.name < b.name
    end)
    table.sort(on, function(a, b) return a.name < b.name end)
    for _, row in ipairs(timed) do out[#out + 1] = row end
    for _, row in ipairs(on) do out[#out + 1] = row end
    if type(names) == "table" and type(gone) == "table" then
        for _, name in ipairs(names) do
            if type(name) == "string" and gone[name] == true and buffs[name] == nil then
                out[#out + 1] = { name = name, gone = true }
            end
        end
    end
    return out
end

-- The buff rows (all-windows row 2, the owner's form): one row
-- per buff with the spell's own icon; a timed buff has the time
-- at its right and a thin bar under it that drains as the time
-- draws down (the bar's words are the time left); an aura stands
-- faded with "on"; one that ran out says what to do where its
-- timer was, and stands dimmed. No header, no standing line.
-- icons: { [name] = texture }, or nil. direction: "up" runs the
-- rows upward (each buff's parts stay together, the bar under
-- its own row); anything else keeps the rows' order — sideways
-- is the window's flow, not an order.
function B.Children(rows, icons, direction)
    local list = {}
    if type(rows) == "table" then list = rows end
    local function iconOf(name)
        if type(icons) == "table" then return icons[name] end
        return nil
    end
    local blocks = {}
    for i, r in ipairs(list) do
        local block = {}
        if r.gone then
            local text, tip = shown(tostring(r.name), NAME_GONE)
            local line = { kind = "line", key = "buff" .. i, text = text,
                icon = iconOf(r.name), right = B.GONE_TEXT, tone = "bad", enabled = false }
            if tip then line.tooltip = tip end
            block[#block + 1] = line
        elseif r.left ~= nil then
            local text, tip = shown(tostring(r.name), NAME_TIMED)
            local line = { kind = "line", key = "buff" .. i, text = text,
                icon = iconOf(r.name), right = B.Time(r.left) or B.ON }
            if tip then line.tooltip = tip end
            if r.soon then
                line.tone = "warn"
                local subText, subWhole = shown(B.SOON_TEXT, B.SUB_ROOM)
                line.sub = subText
                if subWhole ~= nil then
                    if tip then
                        line.tooltip = tip .. "\n" .. subWhole
                    else
                        line.tooltip = subWhole
                    end
                end
            end
            block[#block + 1] = line
            local full = r.full
            if not finite(full) or full <= 0 then full = r.left end
            local bar = { kind = "bar", key = "bar" .. i, text = B.Time(r.left) or B.ON,
                value = r.left, max = full }
            if r.soon then bar.tone = "warn" end
            block[#block + 1] = bar
        else
            local text, tip = shown(tostring(r.name), NAME_AURA)
            local line = { kind = "fadedLine", key = "buff" .. i, text = text,
                icon = iconOf(r.name), right = B.ON }
            if tip then line.tooltip = tip end
            block[#block + 1] = line
        end
        blocks[#blocks + 1] = block
    end
    local kids = {}
    if direction == "right" or direction == "left" then
        -- Sideways, the window's top-level parts stand side by
        -- side: each buff travels as one stack, its line over
        -- its bar, or the bar would stand beside the line.
        for i, block in ipairs(blocks) do
            kids[#kids + 1] = { kind = "stack", key = "tile" .. i, children = block }
        end
    elseif direction == "up" then
        for i = #blocks, 1, -1 do
            for _, p in ipairs(blocks[i]) do kids[#kids + 1] = p end
        end
    else
        for _, block in ipairs(blocks) do
            for _, p in ipairs(block) do kids[#kids + 1] = p end
        end
    end
    return kids
end

function B.Height(rows)
    local list = {}
    if type(rows) == "table" then list = rows end
    local n = 0
    for _, r in ipairs(list) do
        n = n + B.ROW
        if r.left ~= nil and not r.gone then n = n + B.BAR end
    end
    return B.PAD + n
end

-- Under the frame, left edges in line. nil when the frame or the screen is
-- not read or there is no room: the strip keeps its own place.
-- Docked upward, the strip stands ABOVE the frame, anchored by its
-- bottom at the frame's top, so new rows stand above the ones
-- there and never grow over the frame (Plexy's changes, §955).
function B.Dock(rect, screenW, screenH, height, direction)
    if type(rect) ~= "table" or not (finite(rect.l) and finite(rect.r) and finite(rect.b) and finite(rect.t)) then
        return nil
    end
    if not (finite(screenW) and finite(screenH) and finite(height)) then return nil end
    if rect.r <= rect.l or rect.t <= rect.b then return nil end
    if B.WIDTH > screenW then return nil end
    local x = math.max(0, math.min(rect.l, screenW - B.WIDTH))
    if direction == "up" then
        if rect.t + B.GAP + height <= screenH then
            return { "BOTTOMLEFT", "BOTTOMLEFT", x, rect.t + B.GAP }
        end
        -- No room above: grow down instead of not docking
        -- (Plexy's flag on delta 4); the down dock below
        -- still gives nil when there is no room there either.
    end
    local top = rect.b - B.GAP
    if top - height < 0 then return nil end
    return { "TOPLEFT", "BOTTOMLEFT", x, top }
end

-- A place said by its top becomes the same place said by its
-- bottom (the bottom edge stands where the top stood, less the
-- height), so a window anchored there grows upward. A place
-- already said by its bottom stands as it is; a broken place
-- gives nil.
function B.Bottom(point, height)
    if type(point) ~= "table" or not finite(point[3]) or not finite(point[4]) or not finite(height) then
        return nil
    end
    local anchor = point[1]
    if anchor == "BOTTOMLEFT" or anchor == "BOTTOM" or anchor == "BOTTOMRIGHT" then
        return { anchor, point[2], point[3], point[4] }
    end
    local base = nil
    if anchor == "TOPLEFT" then base = "BOTTOMLEFT" end
    if anchor == "TOP" then base = "BOTTOM" end
    if anchor == "TOPRIGHT" then base = "BOTTOMRIGHT" end
    if base == nil or type(point[2]) ~= "string" then return nil end
    return { base, point[2], point[3], point[4] - height }
end

-- The mirror: a place said by its bottom becomes the same place
-- said by its top, so a place saved while the strip grew up
-- opens by its top again once it grows down (Plexy's flag on
-- delta 4). A place already said by its top stands.
function B.Top(point, height)
    if type(point) ~= "table" or not finite(point[3]) or not finite(point[4]) or not finite(height) then
        return nil
    end
    local anchor = point[1]
    if anchor == "TOPLEFT" or anchor == "TOP" or anchor == "TOPRIGHT" then
        return { anchor, point[2], point[3], point[4] }
    end
    local base = nil
    if anchor == "BOTTOMLEFT" then base = "TOPLEFT" end
    if anchor == "BOTTOM" then base = "TOP" end
    if anchor == "BOTTOMRIGHT" then base = "TOPRIGHT" end
    if base == nil or type(point[2]) ~= "string" then return nil end
    return { base, point[2], point[3], point[4] + height }
end

function B.Declare(k)
    local api = {}
    local ctx, handle, rows
    local seen, gone = {}, {}
    local peak = {}         -- { [name] = seconds }: the longest time seen

    local function ask(name, ...)
        local c = ctx and ctx.client
        if type(c) ~= "table" or type(c[name]) ~= "function" then return nil end
        local got = { pcall(c[name], ...) }
        if not got[1] then return nil end
        return got[2], got[3]
    end

    local function names()
        local class = ask("class")
        local pack = type(ns.Packs) == "table" and type(class) == "string" and ns.Packs[class] or nil
        local own = type(pack) == "table" and type(pack.options) == "table" and pack.options.selfBuffs or nil
        return type(own) == "table" and type(own.rows) == "table" and own.rows or nil
    end

    local function hide()
        rows = nil
        if handle and handle.shown() then handle.close() end
    end

    -- What ran out: on last time with little left, not on now. The
    -- longest time each buff has been seen with is kept beside it, as
    -- the bar's full length; it goes when the run-out note does.
    local function track(list, buffs, now)
        -- The bar's full length is kept for every buff on you, pack
        -- list or not, or an unlisted buff's bar could never drain:
        -- it would stand at its time left on every look. A peak for
        -- a buff that is gone and was never the pack's to nag about
        -- is dropped, so a later, shorter cast starts fresh.
        local listed = {}
        for _, name in ipairs(list) do listed[name] = true end
        for name, left in pairs(buffs) do
            if finite(left) and (peak[name] == nil or left > peak[name]) then peak[name] = left end
        end
        for name in pairs(peak) do
            if not listed[name] and buffs[name] == nil then peak[name] = nil end
        end
        for _, name in ipairs(list) do
            local left = buffs[name]
            if left ~= nil and left ~= false then
                seen[name] = finite(left) and left or false
                if finite(left) and (peak[name] == nil or left > peak[name]) then peak[name] = left end
                gone[name] = nil
            else
                if finite(seen[name]) and seen[name] <= B.SOON + B.EVERY and finite(now) then gone[name] = now end
                seen[name] = nil
                if gone[name] ~= nil and (not finite(now) or now - gone[name] > B.KEEP) then
                    gone[name] = nil
                    peak[name] = nil
                end
            end
        end
        local out = {}
        for name in pairs(gone) do out[name] = true end
        return out
    end

    -- The spell's own picture for a buff name, the read the buff
    -- button uses; nil when the game does not answer.
    local function icons(list)
        local out = {}
        for _, name in ipairs(list) do
            local id = ask("spellId", name)
            if id ~= nil then
                local tex = ask("spellTexture", id)
                -- The client answers a file number first, a path
                -- when it has one; the kit takes either.
                if type(tex) == "number" and tex > 0 then out[name] = tex end
                if type(tex) == "string" and tex ~= "" then out[name] = tex end
            end
        end
        return out
    end

    -- The direction the player picked, or down when the saved
    -- word is not one of the four.
    local function direction()
        local v = ctx.settings:get(B.GROW)
        for _, d in ipairs(B.DIRECTIONS) do if v == d then return v end end
        return "down"
    end

    local stripHeight = 0     -- the height the strip last stood at

    local function open(tree, height, dir)
        local c = ctx.client
        if type(c.kitWindow) ~= "function" then return false end
        stripHeight = height
        if handle then
            handle.update(tree)
            handle.show(true)
            return true
        end
        local id = k.id or ns.id
        local saved = k.store:get("account", B.PATH)
        local point, width = ns.Kit.Place(saved, tree)
        if type(saved) ~= "table" then
            local w, h = ask("screen")
            point = B.Dock(ask("frameRect", B.FRAME), w, h, height, dir) or point
        elseif dir == "up" then
            -- A saved place is said by its top; said by its
            -- bottom instead, the strip grows up from where
            -- it stands (§955).
            local bottom = B.Bottom(point, height)
            if bottom ~= nil then point = bottom end
        else
            -- And a place saved while the strip grew up is
            -- said by its bottom; said by its top again, it
            -- opens at the same spot growing down.
            local top = B.Top(point, height)
            if top ~= nil then point = top end
        end
        handle = c.kitWindow(B.ID, tree, {
            name = id.framePrefix .. "BuffStrip",
            point = point, width = width, height = height,
            onMoved = function(at)
                if type(at) ~= "table" then return end
                if direction() == "up" then
                    local bottom = B.Bottom(at, stripHeight)
                    if bottom ~= nil then at = bottom end
                else
                    local top = B.Top(at, stripHeight)
                    if top ~= nil then at = top end
                end
                local ok, why = k.store:set("account", B.PATH, { point = { at[1], at[2], at[3], at[4] } })
                if not ok then k.problems:add(B.NAME, "place", tostring(why)) end
            end,
            failed = function(err) k.problems:add(B.NAME, "draw", tostring(err)) end,
        })
        if not handle then
            k.problems:add(B.NAME, "window", "the client could not draw the window")
            return false
        end
        handle.show(true)
        return true
    end

    function api.Refresh()
        if not ctx then return end
        if ctx.settings:get(B.SETTING) == false then return hide() end
        local list, buffs = names(), ask("playerBuffs")
        if type(buffs) ~= "table" or ask("dead") == true then return hide() end
        -- No pack list (a class the packs do not cover) is no bar to
        -- the strip any more: the rows come from the buffs read, and
        -- the list only feeds the ran-out notes.
        if type(list) ~= "table" then list = {} end
        rows = B.Rows(list, buffs, track(list, buffs, ask("now")), peak)
        if #rows == 0 then return hide() end
        local dir = direction()
        local height = B.Height(rows)
        -- The spell's own picture for every row's name, not just the
        -- pack's: the read the buff button uses answers for any
        -- spell name, and a row whose name it cannot answer simply
        -- draws without a picture.
        local rowNames = {}
        for i, r in ipairs(rows) do rowNames[i] = r.name end
        -- No title: no header (the owner's form). Not closable:
        -- there is no close button on a headerless strip; the
        -- switch in Settings is how it is turned off. fit: the
        -- frame is made as tall as the parts drawn on EVERY
        -- refresh — without it the client sizes the window once,
        -- at its first open, and the strip kept that height as
        -- buffs came and went (a tall empty frame with one row,
        -- or rows cut off; 2026-12-01).
        -- movable is stated, not inherited: a kit window is dragged
        -- by the band the client builds on it only when the tree
        -- asks to move, and the strip's whole move path hangs on
        -- that ask — the kit's default answering for it would let
        -- the ask go missing without a word (fix-movestrip; the
        -- spec is pinned by Tests/UI/BuffStripMoveTests.lua). The
        -- band on a bare, untitled window is the top padding only,
        -- invisible on a frameless strip: the whole-body drag
        -- surface for a bare tree is the CLIENT NEED in this
        -- slice's READY.
        local tree, why = ns.Kit.Window({ id = B.ID, flow = dir, fit = true,
            width = B.WIDTH, height = height, closable = false, escape = false,
            movable = true,
            children = B.Children(rows, icons(rowNames), dir) })
        if not tree then
            k.problems:add(B.NAME, "tree", tostring(why))
            return
        end
        -- Bare (the restyle, the owner's ElkBuffBars form): the
        -- rows stand on the screen with no frame around them.
        -- Set on the tree the kit returned, so the ask reaches
        -- the client whole; c.kitWindow honouring it is the
        -- CLIENT NEED in this slice's READY.
        if B.BARE then tree.bare = true end
        open(tree, height, dir)
    end

    function api.Shown() return handle ~= nil and handle.shown() == true end
    function api.rows() return rows end

    k:Setting({ key = B.SETTING, scope = "account", type = "bool", default = true,
        label = B.LABEL, group = "combat", help = B.HELP,
        synonyms = { "buff", "buffs", "reminder", "time left", "player frame", "strip" } })

    k:Setting({ key = B.GROW, scope = "account", type = "choice", choices = B.DIRECTIONS, default = "down",
        label = B.GROW_LABEL, group = "combat", help = B.GROW_HELP,
        synonyms = { "buff", "buffs", "direction", "up", "down", "sideways", "layout" } })

    k:Module({
        name = B.NAME,
        needs = { "client", "store", "settings" },
        provides = { Rows = api.rows, Shown = api.Shown },
        ticks = { { every = B.EVERY, when = "always", run = function() api.Refresh() end } },
        start = function(c) ctx = c end,
        stop = function()
            if handle then handle.close() end
            seen, gone, peak, rows = {}, {}, {}, nil
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.buffStrip = B.Declare(ns)
