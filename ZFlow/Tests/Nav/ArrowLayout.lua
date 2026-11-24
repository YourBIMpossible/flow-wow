local _, ns = ...
-- Arrow layout tests. Rows O1-O9 are the arrow acceptance list; a test named
-- "O<n> ..." decides the part of that row that needs no frames.
local N = ns.Nav

local W, H = 1000, 800
-- The default point { "TOP", "TOP", 0, -120 } on this screen: left 472, bottom 624.
local STACK_LEFT, STACK_BOTTOM = 472, 624
-- How far the echo's slot stands under the quest arrow in the stack.
local SLOT = N.EchoSlot(56)

local function state(layout, over)
    local s = { layout = layout, gate = "open", screenW = W, screenH = H,
                quest = { hasStep = true }, prof = { hasStep = true } }
    for k, v in pairs(over or {}) do s[k] = v end
    return s
end
local CTX = { screenW = W, screenH = H }

local function deep(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = deep(x) end
    return out
end

-- Left and bottom edge of a 56 box at a point, worked out here on its own.
local AX = { TOPLEFT = 0, TOP = 0.5, TOPRIGHT = 1, LEFT = 0, CENTER = 0.5, RIGHT = 1,
             BOTTOMLEFT = 0, BOTTOM = 0.5, BOTTOMRIGHT = 1 }
local AY = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5,
             BOTTOMLEFT = 0, BOTTOM = 0, BOTTOMRIGHT = 0 }
local function edge(p)
    return AX[p[2]] * W + p[3] - AX[p[1]] * 56, AY[p[2]] * H + p[4] - AY[p[1]] * 56
end
local function at(t, p, left, bottom, msg)
    t.ok(p ~= nil, msg .. ": has a position")
    if not p then return end
    local l, b = edge(p)
    t.eq(l, left, msg .. ": left")
    t.eq(b, bottom, msg .. ": bottom")
end
local function near(t, got, want, msg)
    t.ok(type(got) == "number" and math.abs(got - want) < 1e-9, msg)
end
local function colour(t, r, g, b, want, msg)
    near(t, r, want[1], msg .. " r"); near(t, g, want[2], msg .. " g"); near(t, b, want[3], msg .. " b")
end

local FIELDS = { "shown", "anchor", "look", "behind", "small", "scale", "alpha", "tint",
                 "faint", "emphasis", "text" }
local function sameLayout(t, got, want, msg)
    t.eq(got.stacked, want.stacked, msg .. ": stacked")
    for _, key in ipairs({ "quest", "prof" }) do
        for _, f in ipairs(FIELDS) do
            t.eq(got[key][f], want[key][f], msg .. ": " .. key .. "." .. f)
        end
        for i = 1, 4 do
            t.eq(got[key].position[i], want[key].position[i], msg .. ": " .. key .. ".position[" .. i .. "]")
        end
    end
end

local function separated()
    return N.ArrowApply(nil, { op = "mode", mode = "separate" }, CTX)
end

return {
    -- Two arrows (echo design): the profession arrow is the quest arrow's
    -- echo, behind it and below it; the quest arrow keeps full size and strength.
    ["O1 stacked look: the profession arrow is the quest arrow's echo, under it; the quest arrow at full strength"] = function(t)
        local L = N.ArrowLayout(state(nil))
        t.eq(L.stacked, true, "stacked is the default")
        t.eq(L.quest.shown, true, "quest shown")
        t.eq(L.quest.alpha, 1, "quest alpha: not dimmed by the profession arrow")
        t.eq(L.quest.scale, 1, "quest scale: not shrunk")
        t.eq(L.quest.small, false, "quest not small")
        t.eq(L.quest.look, "pointer", "quest look")
        t.eq(L.prof.shown, true, "prof shown")
        t.eq(L.prof.alpha, N.ECHO_ALPHA, "prof see-through as the echo")
        t.eq(L.prof.scale, 1, "prof scale")
        t.eq(L.prof.look, "pointer", "prof is the quest arrow's chevron")
        t.eq(L.prof.anchor, "screen", "the profession arrow has its own place")
        t.eq(L.prof.behind, false, "in its slot, clear of the quest arrow, not behind it")
        t.eq(L.prof.above, nil, "never over the quest arrow")
        t.eq(L.prof.echo, "slot", "turns unknown: in its slot")
        t.eq(L.prof.tint, "echo", "stacked echo in its purple")
        at(t, L.quest.position, STACK_LEFT, STACK_BOTTOM, "quest at the default place")
        at(t, L.prof.position, STACK_LEFT, STACK_BOTTOM - SLOT, "the echo under it")
        t.ok(SLOT >= 56, "the slot is clear of the quest arrow")
        t.eq(N.ECHO_ALPHA, 0.6, "constant echo alpha"); t.eq(N.ECHO_OFFSET, 12, "constant nest offset")
        near(t, N.ECHO_NEST, math.rad(30), "constant nest angle")
        t.eq(N.PROF_HOLDER_ALPHA, 0.85, "constant holder alpha")
        t.eq(N.NEEDLE_W, nil, "no needle any more"); t.eq(N.NeedleClearance, nil, "no needle clearance")
    end,

    ["stack of two: one arrow stands where the single arrow stands; text room keeps both on the screen"] = function(t)
        local one = N.ArrowLayout(state(nil, { prof = { hasStep = false } }))
        at(t, one.quest.position, STACK_LEFT, STACK_BOTTOM, "quest alone: the stack's place")
        local only = N.ArrowLayout(state(nil, { quest = { hasStep = false } }))
        at(t, only.prof.position, STACK_LEFT, STACK_BOTTOM, "profession alone: the stack's place")
        t.eq(only.prof.look, "pointer", "alone it is drawn as the one arrow")
        -- Not nested (turns unknown): its frame is in the slot, under the quest arrow.
        local bare = N.ArrowLayout(state(nil, { prof = { hasStep = true, nest = false } }))
        at(t, bare.quest.position, STACK_LEFT, STACK_BOTTOM, "slot: quest stays")
        at(t, bare.prof.position, STACK_LEFT, STACK_BOTTOM - SLOT, "slot: the frame under the quest arrow")
        local nested = N.ArrowLayout(state(nil, { prof = { hasStep = true, nest = true } }))
        t.eq(nested.prof.echo, "nest", "nested echo")
        at(t, nested.quest.position, STACK_LEFT, STACK_BOTTOM, "nest: quest stays, the slot's room kept")
        at(t, nested.prof.position, STACK_LEFT, STACK_BOTTOM - N.ECHO_OFFSET, "nest: just under the quest arrow")
        -- N.ArrowStack on its own: two points, the second lower by the slot.
        local q, p = N.ArrowStack({ "BOTTOMLEFT", "BOTTOMLEFT", 300, 300 }, 56, W, H, 20, 30, false)
        at(t, q, 300, 300, "room on both sides: not moved"); at(t, p, 300, 300 - SLOT, "prof under it")
        q, p = N.ArrowStack({ "BOTTOMLEFT", "BOTTOMLEFT", 300, 300 }, 56, W, H, 20, 30, true)
        at(t, q, 300, 300, "nest: not moved"); at(t, p, 300, 300 - N.ECHO_OFFSET, "nest: the offset under it")
        -- Echo text would leave the bottom: the pair goes up, as one.
        q, p = N.ArrowStack({ "BOTTOMLEFT", "BOTTOMLEFT", 300, 10 }, 56, W, H, 20, 30, false)
        at(t, p, 300, 30, "the echo's text ends at the bottom edge"); at(t, q, 300, 30 + SLOT, "the quest arrow with it")
        q = N.ArrowStack({ "BOTTOMLEFT", "BOTTOMLEFT", 300, 10 }, 56, W, H, 20, 30, true)
        at(t, q, 300, 30 + SLOT, "nested too: the slot's room is kept, so the quest arrow does not jump")
        -- Quest text would leave the top: the pair goes down.
        q, p = N.ArrowStack({ "BOTTOMLEFT", "BOTTOMLEFT", 300, H - 56 }, 56, W, H, 20, 30, false)
        at(t, q, 300, H - 56 - 20, "its text ends at the top edge"); at(t, p, 300, H - 56 - 20 - SLOT, "the echo under it")
        -- Screen size unknown: nothing is moved, only the drop.
        q, p = N.ArrowStack({ "CENTER", "CENTER", 0, 0 }, 56, nil, nil, 20, 30, false)
        t.eq(q, { "CENTER", "CENTER", 0, 0 }, "unknown screen: quest as given")
        t.eq(p, { "CENTER", "CENTER", 0, -SLOT }, "unknown screen: prof under it")
        t.eq(N.EchoSlot(56), 56 + N.ARROW_GAP, "the slot: one arrow and a gap")
    end,

    ["O1 quest arrow is full size with or without the echo"] = function(t)
        local L = N.ArrowLayout(state(nil, { prof = { hasStep = false } }))
        t.eq(L.quest.alpha, 1, "alpha"); t.eq(L.quest.scale, 1, "scale"); t.eq(L.quest.small, false, "small")
        t.eq(L.prof.shown, false, "prof hidden")
        L = N.ArrowLayout(state(nil, { prof = { hasStep = true, mode = "text" } }))
        t.eq(L.quest.alpha, 1, "text-only profession lane leaves the quest arrow alone")
        L = N.ArrowLayout(state({ arrows = { hidden = { prof = true } } }))
        t.eq(L.quest.scale, 1, "hidden echo leaves the quest arrow alone")
        L = N.ArrowLayout(state(nil))
        t.eq(L.quest.scale, 1, "the echo never shrinks the quest arrow"); t.eq(L.quest.alpha, 1, "nor fades it")
    end,

    ["O1 stacked with no quest step: profession step takes the stack's place"] = function(t)
        local L = N.ArrowLayout(state(nil, { quest = {} }))
        t.eq(L.quest.shown, false, "quest hidden")
        t.eq(L.prof.shown, true, "prof shown")
        t.eq(L.prof.look, "pointer", "as a pointer"); t.eq(L.prof.anchor, "screen", "on the screen")
        t.eq(L.prof.tint, "echo", "echo purple meanings"); t.eq(L.prof.alpha, 0.85, "alpha")
        t.eq(L.prof.echo, nil, "alone: not an echo"); t.eq(L.prof.behind, false, "nothing to stand behind")
        at(t, L.prof.position, STACK_LEFT, STACK_BOTTOM, "stack place")
    end,

    ["O3 stacked text: each arrow's text switch, each text on its own arrow"] = function(t)
        local L = N.ArrowLayout(state(nil))
        t.eq(L.quest.text, true, "quest text on by default"); t.eq(L.prof.text, true, "prof text on by default")
        t.eq(L.prof.anchor, "screen", "prof text placed from its own arrow")
        local saved = N.ArrowApply(nil, { op = "text", key = "prof", on = false }, CTX)
        L = N.ArrowLayout(state(saved))
        t.eq(L.prof.text, false, "prof text off"); t.eq(L.quest.text, true, "quest text untouched")
        t.eq(L.quest.alpha, 1, "stack values unchanged by the text switch")
        saved = N.ArrowApply(saved, { op = "text", key = "prof", on = true }, CTX)
        t.eq(saved.arrows, nil, "text back on leaves nothing saved")
    end,

    ["O4 quest arrow untouched: size, look and colour rule the same in every mode"] = function(t)
        t.eq(N.ARROW_SIZE, 56, "button 56"); t.eq(N.ARROW_ART, 64, "art 64")
        local alone = N.ArrowLayout(state(nil, { prof = {} })).quest
        local sep = N.ArrowLayout(state(separated())).quest
        for _, f in ipairs(FIELDS) do t.eq(sep[f], alone[f], "separate vs alone: " .. f) end
        t.eq(sep.alpha, 1, "full opacity when separate"); t.eq(sep.scale, 1, "full size when separate")
        t.eq(sep.tint, "quest", "tint"); t.eq(sep.faint, false, "not faint"); t.eq(sep.emphasis, "primary", "primary")
        at(t, sep.position, STACK_LEFT, STACK_BOTTOM, "separating does not move the quest arrow")
    end,

    ["O4 colour meanings: grey away, orange 600 yd to green 40 yd, blue inside, red corpse"] = function(t)
        local P = N.ARROW_PALETTE.standard
        t.eq(N.COLOR_NEAR, 40, "near yards"); t.eq(N.COLOR_FAR, 600, "far yards")
        colour(t, P.far[1], P.far[2], P.far[3], { 1, 140 / 255, 26 / 255 }, "orange")
        colour(t, P.near[1], P.near[2], P.near[3], { 51 / 255, 242 / 255, 77 / 255 }, "green")
        colour(t, P.mid[1], P.mid[2], P.mid[3], { 1, 217 / 255, 26 / 255 }, "yellow")
        colour(t, P.away[1], P.away[2], P.away[3], { 158 / 255, 160 / 255, 168 / 255 }, "grey")
        colour(t, P.here[1], P.here[2], P.here[3], { 77 / 255, 166 / 255, 1 }, "blue")
        local r, g, b = N.ArrowColor("zone", 600); colour(t, r, g, b, P.far, "600 yd")
        r, g, b = N.ArrowColor("zone", 5000); colour(t, r, g, b, P.far, "beyond 600 yd")
        r, g, b = N.ArrowColor("zone", 320); colour(t, r, g, b, P.mid, "320 yd")
        r, g, b = N.ArrowColor("zone", 40); colour(t, r, g, b, P.near, "40 yd")
        r, g, b = N.ArrowColor("zone", 0); colour(t, r, g, b, P.near, "inside 40 yd")
        r, g, b = N.ArrowColor("zone", nil); colour(t, r, g, b, P.far, "no distance")
        r, g, b = N.ArrowColor("away", 10); colour(t, r, g, b, P.away, "away")
        r, g, b = N.ArrowColor("here", 900); colour(t, r, g, b, P.here, "here")
        r, g, b = N.ArrowColor("corpse", 100); colour(t, r, g, b, { 1, 0.2, 0.2 }, "corpse")
        r, g, b = N.ArrowColor("zone", 40, N.ARROW_PALETTE.colourBlind)
        colour(t, r, g, b, { 0, 158 / 255, 115 / 255 }, "colour-blind green")
    end,

    ["O4 arrow state: here, away by continent or zone, else zone"] = function(t)
        t.eq(N.ArrowState({ cont = 1, zone = 5 }, { cont = 1, zone = 5 }, true), "here", "here wins")
        t.eq(N.ArrowState({ cont = 1, zone = 5 }, { cont = 2, zone = 5 }), "away", "other continent")
        t.eq(N.ArrowState({ cont = 1, zone = 5 }, { cont = 1, zone = 6 }), "away", "other zone")
        t.eq(N.ArrowState({ cont = 1, zone = 5 }, { cont = 1, zone = 5 }), "zone", "same zone")
        t.eq(N.ArrowState(nil, nil), "zone", "nothing known")
        t.eq(N.ArrowState({ cont = 1 }, { cont = 1, zone = 6 }), "zone", "zone unknown on one side")
    end,

    ["O5 independent placement: each arrow keeps its own saved place"] = function(t)
        local s = separated()
        s = N.ArrowApply(s, { op = "move", key = "prof", point = { "BOTTOMLEFT", "BOTTOMLEFT", 100, 200 } }, CTX)
        local L = N.ArrowLayout(state(s))
        t.eq(L.stacked, false, "separate")
        at(t, L.prof.position, 100, 200, "prof moved")
        at(t, L.quest.position, STACK_LEFT, STACK_BOTTOM, "quest did not move")
        s = N.ArrowApply(s, { op = "move", key = "quest", point = { "BOTTOMLEFT", "BOTTOMLEFT", 700, 300 } }, CTX)
        L = N.ArrowLayout(state(s))
        at(t, L.quest.position, 700, 300, "quest moved")
        at(t, L.prof.position, 100, 200, "prof did not move")
        t.eq(L.prof.anchor, "screen", "prof stands on the screen"); t.eq(L.quest.anchor, "screen", "quest too")
    end,

    ["O5 moving the profession arrow separates it; moving the quest arrow moves the stack"] = function(t)
        local s = N.ArrowApply(nil, { op = "move", key = "quest", point = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 300 } }, CTX)
        local L = N.ArrowLayout(state(s))
        t.eq(L.stacked, true, "still stacked")
        at(t, L.quest.position, 300, 300, "stack moved"); at(t, L.prof.position, 300, 300 - SLOT, "the profession arrow went with it")
        s = N.ArrowApply(s, { op = "move", key = "prof", point = { "BOTTOMLEFT", "BOTTOMLEFT", 600, 100 } }, CTX)
        L = N.ArrowLayout(state(s))
        t.eq(L.stacked, false, "now separate"); at(t, L.prof.position, 600, 100, "prof own place")
    end,

    ["O5 first separation stands directly below the quest arrow"] = function(t)
        local s = separated()
        local L = N.ArrowLayout(state(s))
        at(t, L.prof.position, STACK_LEFT, STACK_BOTTOM - 56 - 8, "below, one gap down")
        t.eq(s.arrows.mode, "separate", "mode saved")
        t.ok(s.arrows.points and s.arrows.points.prof ~= nil, "first place saved")
        -- No room below: directly above instead.
        local low = N.ArrowApply(nil, { op = "move", key = "quest", point = { "BOTTOMLEFT", "BOTTOMLEFT", 200, 10 } }, CTX)
        low = N.ArrowApply(low, { op = "mode", mode = "separate" }, CTX)
        at(t, N.ArrowLayout(state(low)).prof.position, 200, 10 + 56 + 8, "above when the bottom edge is in the way")
        -- Separate with no saved place at all still lands below.
        at(t, N.ArrowLayout(state({ arrows = { mode = "separate" } })).prof.position,
            STACK_LEFT, STACK_BOTTOM - 64, "no saved place")
    end,

    ["O6 restack from the menu returns the exact stacked layout"] = function(t)
        local want = N.ArrowLayout(state(nil))
        local s = separated()
        s = N.ArrowApply(s, { op = "move", key = "prof", point = { "CENTER", "CENTER", 250, -90 } }, CTX)
        t.eq(N.ArrowLayout(state(s)).stacked, false, "was separate")
        local r = N.ArrowApply(s, { op = "restack" }, CTX)
        sameLayout(t, N.ArrowLayout(state(r)), want, "restack")
        local m = N.ArrowApply(s, { op = "mode", mode = "stacked" }, CTX)
        sameLayout(t, N.ArrowLayout(state(m)), want, "mode stacked")
        t.ok(r.arrows.points.prof ~= nil, "the separate place is kept for next time")
        local again = N.ArrowApply(r, { op = "mode", mode = "separate" }, CTX)
        local p = N.ArrowLayout(state(again)).prof.position
        local q = N.ArrowLayout(state(s)).prof.position
        for i = 1, 4 do t.eq(p[i], q[i], "separating again returns to the kept place [" .. i .. "]") end
    end,

    ["O6 restack by dropping one arrow on the other (snap 40)"] = function(t)
        local want = N.ArrowLayout(state(nil))
        local s = separated()
        -- 30 px off the quest arrow: inside the snap.
        local r = N.ArrowApply(s, { op = "drop", key = "prof",
            point = { "BOTTOMLEFT", "BOTTOMLEFT", STACK_LEFT + 30, STACK_BOTTOM } }, CTX)
        sameLayout(t, N.ArrowLayout(state(r)), want, "prof dropped on quest")
        -- 40 px off: not inside (strictly less than 40), stays separate there.
        local o = N.ArrowApply(s, { op = "drop", key = "prof",
            point = { "BOTTOMLEFT", "BOTTOMLEFT", STACK_LEFT + 40, STACK_BOTTOM } }, CTX)
        local L = N.ArrowLayout(state(o))
        t.eq(L.stacked, false, "40 px away stays separate")
        at(t, L.prof.position, STACK_LEFT + 40, STACK_BOTTOM, "and stands where dropped")
        -- The quest arrow dropped on the separated profession arrow stacks too.
        local q = N.ArrowApply(s, { op = "drop", key = "quest",
            point = { "BOTTOMLEFT", "BOTTOMLEFT", STACK_LEFT + 10, STACK_BOTTOM - 64 + 10 } }, CTX)
        t.eq(N.ArrowLayout(state(q)).stacked, true, "quest dropped on prof")
        -- While stacked, dropping the quest arrow anywhere just moves the stack.
        local mv = N.ArrowApply(nil, { op = "drop", key = "quest", point = { "BOTTOMLEFT", "BOTTOMLEFT", 50, 100 } }, CTX)
        L = N.ArrowLayout(state(mv))
        t.eq(L.stacked, true, "stack stays a stack"); at(t, L.quest.position, 50, 100, "stack moved")
        -- The profession arrow dropped near its slot under the quest arrow restacks too.
        local sl = N.ArrowApply(s, { op = "drop", key = "prof",
            point = { "BOTTOMLEFT", "BOTTOMLEFT", STACK_LEFT + 10, STACK_BOTTOM - SLOT + 10 } }, CTX)
        sameLayout(t, N.ArrowLayout(state(sl)), want, "prof dropped on its slot")
        local far = N.ArrowApply(s, { op = "drop", key = "prof",
            point = { "BOTTOMLEFT", "BOTTOMLEFT", STACK_LEFT, STACK_BOTTOM - SLOT - 40 } }, CTX)
        t.eq(N.ArrowLayout(state(far)).stacked, false, "40 px off the slot stays separate")
        t.eq(N.StackSnap(39, 0), true, "39 snaps"); t.eq(N.StackSnap(40, 0), false, "40 does not")
        t.eq(N.StackSnap(30, 30), false, "diagonal 42 does not"); t.eq(N.StackSnap(5, 5, 8), true, "own snap")
    end,

    ["O6 reset returns both arrows to the default stack and keeps text choices"] = function(t)
        local s = separated()
        s = N.ArrowApply(s, { op = "move", key = "quest", point = { "BOTTOMLEFT", "BOTTOMLEFT", 10, 10 } }, CTX)
        s = N.ArrowApply(s, { op = "hide", key = "prof", on = true }, CTX)
        s = N.ArrowApply(s, { op = "text", key = "quest", on = false }, CTX)
        local r = N.ArrowApply(s, { op = "reset" }, CTX)
        local L = N.ArrowLayout(state(r))
        t.eq(L.stacked, true, "stacked"); t.eq(L.prof.shown, true, "shown again")
        at(t, L.quest.position, STACK_LEFT, STACK_BOTTOM, "default place")
        t.eq(L.quest.text, false, "text choice kept")
        t.eq(r.arrows.points, nil, "no saved places"); t.eq(r.arrows.mode, nil, "no saved mode")
    end,

    ["O7 separated profession arrow wears the echo's purple colour meanings"] = function(t)
        local L = N.ArrowLayout(state(separated()))
        t.eq(L.prof.tint, "echo", "tint"); t.eq(L.prof.pinTint, nil, "the layout has no pinTint field")
        -- Neither entry has a field for map pins or paths, stacked or
        -- separated: the layout says nothing about them.
        for name, layout in pairs({ separated = L, stacked = N.ArrowLayout(state(nil)) }) do
            for _, key in ipairs({ "quest", "prof" }) do
                t.eq(type(layout[key]), "table", name .. ": an entry for " .. key)
                for field in pairs(layout[key]) do
                    local lower = string.lower(tostring(field))
                    t.ok(string.find(lower, "pin", 1, true) == nil and string.find(lower, "path", 1, true) == nil
                        and string.find(lower, "map", 1, true) == nil,
                        name .. ": " .. key .. "." .. tostring(field) .. " is not map or path styling")
                end
            end
        end
        local own = { 0.9, 0.1, 0.9 }
        local E = N.ECHO_PALETTE
        local r, g, b, a = N.ArrowPaint(L.prof, "zone", 40, nil, own)
        colour(t, r, g, b, E.near, "bright purple at 40 yd, not the activity's colour"); t.eq(a, 0.85, "at 0.85")
        r, g, b = N.ArrowPaint(L.prof, "zone", 600, nil, own); colour(t, r, g, b, E.far, "dim purple at 600 yd")
        r, g, b = N.ArrowPaint(L.prof, "away", 100, nil, own); colour(t, r, g, b, E.away, "greyed away")
        r, g, b = N.ArrowPaint(L.prof, "here", 0, nil, own); colour(t, r, g, b, E.here, "lighter step inside")
        local qr, qg, qb, qa = N.ArrowPaint(L.quest, "zone", 250, nil, own)
        local er, eg, eb = N.ArrowColor("zone", 250, E)
        r, g, b = N.ArrowPaint(L.prof, "zone", 250, nil, own)
        colour(t, r, g, b, { er, eg, eb }, "the same far-to-near blend, in purple"); t.eq(qa, 1, "quest at full opacity")
        t.ok(r ~= qr or g ~= qg or b ~= qb, "never the quest arrow's colour")
        local cb = N.ARROW_PALETTE.colourBlind
        r, g, b = N.ArrowPaint(L.prof, "zone", 40, cb, own)
        colour(t, r, g, b, E.near, "whatever palette the quest arrow uses")
        -- Stacked, the echo wears the same purple, see-through.
        local S = N.ArrowLayout(state(nil))
        t.eq(S.prof.tint, "echo", "stacked tint")
        r, g, b, a = N.ArrowPaint(S.prof, "zone", 40, nil, own)
        colour(t, r, g, b, E.near, "stacked echo purple"); t.eq(a, N.ECHO_ALPHA, "stacked echo see-through")
    end,

    ["O8 separated profession arrow stays faint and secondary"] = function(t)
        local L = N.ArrowLayout(state(separated()))
        t.eq(L.prof.faint, true, "faint"); t.eq(L.prof.alpha, 0.85, "alpha 0.85")
        t.ok(L.prof.alpha < L.quest.alpha, "lower opacity than the quest arrow")
        t.eq(L.prof.look, "pointer", "the echo's chevron"); t.eq(L.prof.emphasis, "secondary", "secondary")
        t.eq(L.prof.scale, 1, "scale"); t.eq(L.prof.behind, false, "not behind anything")
        t.eq(L.quest.faint, false, "quest not faint"); t.eq(L.quest.emphasis, "primary", "quest primary")
    end,

    ["saved layout: round trip through a ZFlowDB.layout-shaped table"] = function(t)
        local db = { schema = 1, settings = {}, layout = { tracker = { x = 4 } } }
        local s = N.ArrowApply(db.layout, { op = "mode", mode = "separate" }, CTX)
        s = N.ArrowApply(s, { op = "move", key = "prof", point = { "TOPRIGHT", "TOPRIGHT", -80, -300 } }, CTX)
        s = N.ArrowApply(s, { op = "move", key = "quest", point = { "CENTER", "CENTER", 0, 100 } }, CTX)
        s = N.ArrowApply(s, { op = "text", key = "prof", on = false }, CTX)
        t.eq(db.layout.arrows, nil, "the table handed in is not touched")
        t.eq(s.tracker.x, 4, "other layout keys are kept")
        local before = N.ArrowLayout(state(s))
        db.layout = deep(s)                      -- what a reload hands back
        local after = N.ArrowLayout(state(db.layout))
        sameLayout(t, after, before, "after reload")
        t.eq(after.stacked, false, "separate survives"); t.eq(after.prof.text, false, "text off survives")
        local a = db.layout.arrows
        t.eq(a.points.prof[1], "TOPRIGHT", "saved anchor"); t.eq(a.points.prof[3], -80, "saved x")
        t.eq(a.points.prof[4], -300, "saved y"); t.eq(a.points.quest[1], "CENTER", "quest anchor")
        t.eq(type(a.mode), "string", "plain values only")
        local function plain(v, path)
            local kind = type(v)
            if kind == "table" then
                for key, value in pairs(v) do
                    t.ok(type(key) == "string" or type(key) == "number", path .. ": a plain key")
                    plain(value, path .. "." .. tostring(key))
                end
            else
                t.ok(kind == "string" or kind == "number" or kind == "boolean", path .. " is a plain value, not a " .. kind)
            end
        end
        plain(db.layout, "layout")
        -- A second pass through read and write changes nothing.
        local again = N.ArrowApply(db.layout, {}, CTX)
        sameLayout(t, N.ArrowLayout(state(again)), before, "idempotent")
    end,

    ["saved layout: missing"] = function(t)
        local want = N.ArrowLayout(state(nil))
        sameLayout(t, N.ArrowLayout(state({})), want, "empty layout")
        sameLayout(t, N.ArrowLayout(state({ arrows = {} })), want, "empty arrows")
        sameLayout(t, N.ArrowLayout(state("junk")), want, "layout not a table")
        sameLayout(t, N.ArrowLayout(state({ arrows = 7 })), want, "arrows not a table")
        local L = N.ArrowLayout(nil)
        t.eq(L.quest.shown, false, "no state: nothing shown"); t.eq(L.stacked, true, "no state: stacked")
        t.ok(L.quest.position ~= nil, "no state: still a position")
        t.eq(L.quest.position, { "TOP", "TOP", 0, -120 }, "no state: the default place")
        t.eq(L.quest.position, N.ARROW_DEFAULT_POINT, "which is the default point of the module")
        local s = N.ArrowSaved(nil)
        t.eq(s.mode, "stacked", "default mode"); t.eq(next(s.points), nil, "no points")
        t.eq(N.ArrowApply(nil, nil, nil).arrows, nil, "apply with nothing at all")
    end,

    ["saved layout: partial"] = function(t)
        local L = N.ArrowLayout(state({ arrows = { mode = "separate", points = { quest = { "BOTTOMLEFT", "BOTTOMLEFT", 300, 400 } } } }))
        at(t, L.quest.position, 300, 400, "quest from saved")
        at(t, L.prof.position, 300, 400 - 64, "prof with no saved place: below the quest arrow")
        L = N.ArrowLayout(state({ arrows = { mode = "separate", points = { prof = { "BOTTOMLEFT", "BOTTOMLEFT", 20, 30 } } } }))
        at(t, L.quest.position, STACK_LEFT, STACK_BOTTOM, "quest default"); at(t, L.prof.position, 20, 30, "prof from saved")
        L = N.ArrowLayout(state({ arrows = { points = { prof = { "BOTTOMLEFT", "BOTTOMLEFT", 20, 30 } } } }))
        t.eq(L.stacked, true, "a saved place without a mode is still stacked")
        at(t, L.prof.position, STACK_LEFT, STACK_BOTTOM - SLOT, "and stands with the stack")
        -- At the very bottom the pair is moved up, as one, so the echo's
        -- slot stays on the screen; at the very top nothing needs moving.
        L = N.ArrowLayout(state({ arrows = { points = { quest = { "BOTTOM" } } } }))
        at(t, L.quest.position, 472, SLOT, "anchor only: relative anchor and offsets default")
        at(t, L.prof.position, 472, 0, "the echo at the bottom edge")
        L = N.ArrowLayout(state({ arrows = { points = { quest = { "BOTTOM", nil, 10 } } } }))
        at(t, L.quest.position, 482, SLOT, "x only")
        L = N.ArrowLayout(state({ arrows = { points = { quest = { "TOP" } } } }))
        at(t, L.quest.position, 472, 744, "at the top: the quest arrow stays at the edge")
        at(t, L.prof.position, 472, 744 - SLOT, "the echo under it")
        L = N.ArrowLayout(state({ arrows = { points = { quest = { "TOP" } } } }, { prof = { hasStep = false } }))
        at(t, L.quest.position, 472, 744, "one arrow: where the single arrow stands")
        L = N.ArrowLayout(state({ arrows = { hidden = { prof = true } } }))
        t.eq(L.prof.shown, false, "hidden alone"); t.eq(L.quest.shown, true, "quest still shown")
    end,

    ["saved layout: out-of-range and unusable values"] = function(t)
        local want = N.ArrowLayout(state(nil))
        local bad = {
            { "NOWHERE", "TOP", 0, 0 }, { "TOP", "NOWHERE", 0, 0 }, { "TOP", "TOP", "left", 0 },
            { "TOP", "TOP", 0, 0 / 0 }, { "TOP", "TOP", math.huge, 0 }, { "TOP", "TOP", 0, -math.huge },
            { 5, "TOP", 0, 0 }, { "TOP", {}, 0, 0 }, "TOP", 12, true, {},
        }
        for i, p in ipairs(bad) do
            local L = N.ArrowLayout(state({ arrows = { points = { quest = p } } }))
            at(t, L.quest.position, STACK_LEFT, STACK_BOTTOM, "bad quest point " .. i .. " reads as the default")
            L = N.ArrowLayout(state({ arrows = { mode = "separate", points = { prof = p } } }))
            at(t, L.prof.position, STACK_LEFT, STACK_BOTTOM - 64, "bad prof point " .. i .. " reads as first separation")
        end
        sameLayout(t, N.ArrowLayout(state({ arrows = { mode = "sideways" } })), want, "unknown mode")
        sameLayout(t, N.ArrowLayout(state({ arrows = { mode = 3, points = "x", hidden = 1, text = "no" } })), want, "wrong types")
        sameLayout(t, N.ArrowLayout(state({ arrows = { hidden = { prof = "yes" }, text = { prof = 0 } } })), want, "only true hides, only false mutes")
        local s = N.ArrowApply({ arrows = { points = { quest = { "TOP", "TOP", 0 / 0, 0 }, other = { "TOP", "TOP", 1, 1 } } } }, {}, CTX)
        t.eq(s.arrows, nil, "unusable values are not written back")
        s = N.ArrowApply(nil, { op = "move", key = "prof", point = { "TOP", "TOP", 0 / 0, 0 } }, CTX)
        t.eq(s.arrows, nil, "a move to an unusable point is ignored")
        s = N.ArrowApply(nil, { op = "move", key = "pet", point = { "TOP", "TOP", 0, 0 } }, CTX)
        t.eq(s.arrows, nil, "an unknown arrow is ignored")
        s = N.ArrowApply(nil, { op = "dance" }, CTX)
        t.eq(s.arrows, nil, "an unknown action is ignored")
    end,

    ["saved layout: an off-screen saved place is clamped back"] = function(t)
        local L = N.ArrowLayout(state({ arrows = { mode = "separate", points = {
            quest = { "BOTTOMLEFT", "BOTTOMLEFT", 5000, 9000 }, prof = { "BOTTOMLEFT", "BOTTOMLEFT", -400, -50 } } } }))
        at(t, L.quest.position, W - 56, H - 56, "quest back to the top right corner")
        at(t, L.prof.position, 0, 0, "prof back to the bottom left corner")
        -- A place saved on a bigger screen, read on this one.
        L = N.ArrowLayout(state({ arrows = { mode = "separate", points = { prof = { "BOTTOMLEFT", "BOTTOMLEFT", 1800, 300 } } } }))
        at(t, L.prof.position, W - 56, 300, "only the off-screen axis moves")
        local p = N.ClampPoint({ "CENTER", "CENTER", 0, 0 }, 56, W, H)
        t.eq(p[1], "CENTER", "anchor kept"); t.eq(p[3], 0, "on-screen x untouched"); t.eq(p[4], 0, "on-screen y untouched")
        p = N.ClampPoint({ "TOPRIGHT", "TOPRIGHT", 30, 30 }, 56, W, H)
        t.eq(p[3], 0, "pulled in x"); t.eq(p[4], 0, "pulled in y")
        local src = { "BOTTOMLEFT", "BOTTOMLEFT", -9, -9 }
        p = N.ClampPoint(src, 56, W, H)
        t.eq(src[3], -9, "the saved table is not changed"); t.ok(p ~= src, "a new table")
        p = N.ClampPoint({ "BOTTOMLEFT", "BOTTOMLEFT", -9, 7000 }, 56)
        t.eq(p[3], -9, "screen unknown: unchanged x"); t.eq(p[4], 7000, "screen unknown: unchanged y")
        t.eq(N.ClampPoint(nil, 56, W, H), nil, "no point")
        -- The saved value itself is clamped when it is written.
        local s = N.ArrowApply(nil, { op = "move", key = "prof", point = { "BOTTOMLEFT", "BOTTOMLEFT", 99999, 10 } }, CTX)
        t.eq(s.arrows.points.prof[3], W - 56, "written clamped")
    end,

    ["gate: off, intro, corpse, open"] = function(t)
        t.eq(N.ArrowGate(false, true, false, true, false), "off", "disabled")
        t.eq(N.ArrowGate(true, false, false, true, false), "off", "not revealed")
        t.eq(N.ArrowGate(true, true, true, false, false), "intro", "intro before position")
        t.eq(N.ArrowGate(true, true, false, false, false), "off", "no position")
        t.eq(N.ArrowGate(true, true, false, true, true), "corpse", "dead")
        t.eq(N.ArrowGate(true, true, false, true, false), "open", "open")
        local L = N.ArrowLayout(state(separated(), { gate = "corpse" }))
        t.eq(L.quest.shown, true, "dead: quest arrow shows"); t.eq(L.prof.shown, false, "dead: profession arrow hides, even separate")
        L = N.ArrowLayout(state(nil, { gate = "corpse" }))
        t.eq(L.quest.alpha, 1, "dead: quest arrow full"); t.eq(L.quest.scale, 1, "dead: quest arrow full size")
        L = N.ArrowLayout(state(nil, { gate = "off" }))
        t.eq(L.quest.shown, false, "off: quest"); t.eq(L.prof.shown, false, "off: prof")
        L = N.ArrowLayout(state(nil, { gate = "intro", quest = {}, prof = {} }))
        t.eq(L.quest.shown, true, "intro shows the quest arrow")
        L = N.ArrowLayout(state(nil, { quest = { overlay = true } }))
        t.eq(L.quest.shown, true, "an overlay alone shows the quest arrow")
    end,

    ["hide: one arrow hidden, the other untouched, and back"] = function(t)
        local s = N.ArrowApply(separated(), { op = "hide", key = "prof", on = true }, CTX)
        local L = N.ArrowLayout(state(s))
        t.eq(L.prof.shown, false, "prof hidden"); t.eq(L.quest.shown, true, "quest shown")
        s = N.ArrowApply(s, { op = "hide", key = "prof", on = false }, CTX)
        t.eq(N.ArrowLayout(state(s)).prof.shown, true, "shown again")
        t.eq(s.arrows.hidden, nil, "nothing left saved for it")
        s = N.ArrowApply(nil, { op = "hide", key = "quest", on = true }, CTX)
        L = N.ArrowLayout(state(s))
        t.eq(L.quest.shown, false, "quest hidden"); t.eq(L.prof.look, "pointer", "profession step stands in")
    end,
}
