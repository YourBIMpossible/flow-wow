local _, ns = ...

-- Fault 10 restoration, slice 1 (the face goes on the button): the pure
-- face readings of Rotation/FlowButton.lua. The Flow button's refresh
-- drives a face spec — the suggestion's name under the face and a
-- kind-coloured edge (the original's colours, Modules/Rotation/
-- Display.lua COLORS) — and the face's seconds and sweep are read from
-- the held spell's own cooldown in the original's bare format
-- (Rotation/Cooldowns.lua CD.Text). These tests pin the readings; the
-- drawing itself is a client surface (named in the slice's READY).
-- Offline only: not tested in game.

local tests = {}
local FB = ns.FlowButton

local function has(t)
    local ok = type(FB) == "table" and type(FB.FaceSpec) == "function"
        and type(FB.FaceSeconds) == "function" and type(FB.EDGE) == "table"
    t.ok(ok, "ns.FlowButton answers FaceSpec, FaceSeconds and EDGE")
    return ok
end

tests["face spec: the edge colours are the original's, by kind"] = function(t)
    if not has(t) then return end
    t.eq(FB.EDGE.damage, { 0.2, 1.0, 0.2 }, "damage: green")
    t.eq(FB.EDGE.buff, { 0.35, 0.75, 1.0 }, "buff: light blue")
    t.eq(FB.EDGE.heal, { 1.0, 0.8, 0.2 }, "heal: gold")
    t.eq(FB.EDGE.emergency, { 1.0, 0.85, 0.1 }, "emergency: bright gold")
    t.eq(FB.EDGE.held, { 0.55, 0.55, 0.55 }, "held: grey")
end

tests["face spec: a damage suggestion names the spell and edges it green"] = function(t)
    if not has(t) then return end
    local spec = FB.FaceSpec({ kind = "damage", spell = "Smite" }, { spell = "Smite" })
    t.ok(type(spec) == "table", "a spec")
    if type(spec) ~= "table" then return end
    t.eq(spec.name, "Smite", "the spell's name goes under the face")
    t.eq(spec.edge, { 0.2, 1.0, 0.2 }, "the damage edge")
end

tests["face spec: heal, buff and emergency kinds take their own edges"] = function(t)
    if not has(t) then return end
    local heal = FB.FaceSpec({ kind = "heal", spell = "Renew" }, { spell = "Renew" })
    t.eq(heal and heal.edge, { 1.0, 0.8, 0.2 }, "heal: gold")
    local buff = FB.FaceSpec({ kind = "buff", spell = "Inner Fire" }, { spell = "Inner Fire", unit = "player" })
    t.eq(buff and buff.edge, { 0.35, 0.75, 1.0 }, "buff: light blue")
    local em = FB.FaceSpec({ kind = "emergency", spell = "Flash Heal" }, { spell = "Flash Heal" })
    t.eq(em and em.edge, { 1.0, 0.85, 0.1 }, "emergency: bright gold")
end

tests["face spec: a kind with no colour in the original gets no edge"] = function(t)
    if not has(t) then return end
    local food = FB.FaceSpec({ kind = "food", item = "Bristle Whisker Catfish" }, { item = "item:6303" })
    t.ok(type(food) == "table", "still a spec: the name is there")
    if type(food) ~= "table" then return end
    t.eq(food.edge, nil, "food has no edge colour in the original's table")
    t.eq(food.name, "Bristle Whisker Catfish", "an item hold is named by the suggestion's item name")
    local control = FB.FaceSpec({ kind = "control", spell = "Polymorph" }, { spell = "Polymorph" })
    t.eq(control and control.edge, nil, "control: no edge named")
end

tests["face spec: a look suggestion for another player names its target"] = function(t)
    if not has(t) then return end
    local spec = FB.FaceSpec(
        { kind = "heal", spell = "Renew", look = true, member = "Zeriah", unit = "party1" },
        { spell = "Renew", unit = "party1" })
    t.eq(spec and spec.name, "Renew on Zeriah", "as the original writes it: the name, then on <name>")
    local noName = FB.FaceSpec(
        { kind = "heal", spell = "Renew", look = true, unit = "party2" },
        { spell = "Renew", unit = "party2" })
    t.eq(noName and noName.name, "Renew on party2", "no name read: the unit stands in")
end

tests["face spec: no hold, no spec; a hold with no suggestion keeps its name"] = function(t)
    if not has(t) then return end
    t.eq(FB.FaceSpec({ kind = "damage", spell = "Smite" }, nil), nil, "nothing held: no face spec")
    t.eq(FB.FaceSpec(nil, nil), nil)
    local bare = FB.FaceSpec(nil, { spell = "Smite" })
    t.ok(type(bare) == "table", "a hold alone still names the face")
    if type(bare) ~= "table" then return end
    t.eq(bare.name, "Smite")
    t.eq(bare.edge, nil, "no suggestion read: no kind, no edge")
end

-- A stub client for the cooldown reads: Smite (585) on cooldown with
-- 4.3 s left, Renew (139) ready, everything else unread.
local function stubClient()
    return {
        spellId = function(name)
            if name == "Smite" then return 585 end
            if name == "Renew" then return 139 end
            return nil
        end,
        spellCooldown = function(id)
            if id == 585 then return true end
            if id == 139 then return false end
            return nil
        end,
        spellCooldownLeft = function(id)
            if id == 585 then return 4.3 end
            return nil
        end,
    }
end

tests["face seconds: a held spell on cooldown sweeps and counts in bare seconds"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), { spell = "Smite" }, { kind = "damage", spell = "Smite" })
    t.eq(got.sweepKind, "spell", "the sweep is the spell's")
    t.eq(got.sweepId, 585)
    t.eq(got.sweepOn, true, "on cooldown: the sweep is drawn")
    t.eq(got.text, "4.3", "the original's bare format: one decimal under ten")
end

tests["face seconds: a ready spell clears the sweep and says nothing"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), { spell = "Renew" }, { kind = "heal", spell = "Renew" })
    t.eq(got.sweepKind, "spell")
    t.eq(got.sweepId, 139, "the id still goes to the client, so the sweep is cleared there")
    t.eq(got.sweepOn, false, "read and ready: no sweep")
    t.eq(got.text, nil, "ready: no seconds")
end

tests["face seconds: an unread cooldown is no sweep and no guess"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), { spell = "Frostbolt" }, { kind = "damage", spell = "Frostbolt" })
    t.eq(got.sweepKind, nil, "no id read: nothing to sweep")
    t.eq(got.text, nil, "and no number invented")
    local bare = FB.FaceSeconds(nil, { spell = "Smite" }, nil)
    t.eq(bare.sweepKind, nil, "no client: nothing")
    t.eq(bare.text, nil)
end

tests["face seconds: an item hold sweeps as an item and never counts"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), { item = "item:929" }, { kind = "emergency", item = "Healing Potion" })
    t.eq(got.sweepKind, "item", "items get the sweep (kept rule: items sweep only)")
    t.eq(got.sweepId, 929)
    t.eq(got.text, nil, "and no seconds, ever")
end

tests["face seconds: the Well Fed countdown stands in the middle instead"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), { item = "item:8950" },
        { step = "wellFed", kind = "food", countdown = 47 })
    t.eq(got.text, "47", "the countdown in the same bare format")
    t.eq(got.sweepKind, nil, "a food step has no cooldown sweep of its own")
    local longer = FB.FaceSeconds(stubClient(), { item = "item:8950" },
        { step = "wellFed", kind = "food", countdown = 90 })
    t.eq(longer.text, "2m", "a minute and a half counts as 2m, as the format rounds up")
end

tests["face seconds: nothing held, nothing read"] = function(t)
    if not has(t) then return end
    local got = FB.FaceSeconds(stubClient(), nil, nil)
    t.eq(got.sweepKind, nil)
    t.eq(got.text, nil)
end

return tests
