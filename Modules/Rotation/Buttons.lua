-------------------------------------------------------------------------------
-- Flow - Rotation/Buttons.lua
-- Flow's buttons and their jobs (0.35.550).
--
-- "Set this up so that we can have any number of easy buttons ... we have a set
-- number of things the user would want to do in the current situation ... and
-- then if there is 1 it gets everything, 2 the user can split and pick which
-- get which."
--
-- A job is one of those things (fight your target, heal yourself, your buffs,
-- eat and drink, fishing ...): registered as "buttonJob". Each job is done by
-- one button (or by none: off). Button 1 is the target button (Cast.lua),
-- button 2 the self button (BuffButton.lua); more come later. With one button
-- it does every job.
--
-- The buttons' own code still reads the settings it always has (the self
-- button on, its heals and potions, fishing on the self button, buffing your
-- group): this file is the one place that decides them now, and writes them
-- from the job map (J.Mirror) whenever it changes and at load. So everything
-- that reads them keeps working, and the map is per character.
-------------------------------------------------------------------------------

local _, ns = ...
local J = {}
ns.buttons = J

J.MAX = 4   -- the target button, the self button, and two more (0.35.555: ExtraButton.lua)
J.FIRST_EXTRA = 3

-------------------------------------------------------------------------------
-- The jobs, in Flow's order of what comes first
-------------------------------------------------------------------------------
-- def: { order, name, tip, self = true for a job about you (it goes on the self
-- button when there is one), default = the button it starts on with two buttons,
-- off = true for one that starts with no button }
local JOBS = {
    { "fight",      { order = 10, name = "Fight", default = 1,
        tip = "Your enemy target: the pull, your attacks, interrupts, Flow's whole rotation." } },
    { "heal",       { order = 20, name = "Heal yourself", self = true, default = 2,
        tip = "In a fight: your heals, healthstone and potion on you (with Shift, Ctrl, Alt)." } },
    { "cure",       { order = 30, name = "Cures on you", self = true, default = 2,
        tip = "A poison, curse or disease on you, taken off out of a fight." } },
    { "recover",    { order = 40, name = "Eat, drink and bandage", self = true, default = 2,
        tip = "Healing up after a fight: your heal spell, bandages, food and drink, the campfire." } },
    { "buffs",      { order = 50, name = "Your buffs", self = true, default = 2,
        tip = "Your own buffs: auras, aspects, blessings, Mark of the Wild on you, weapon stones and oils." } },
    { "fishing",    { order = 60, name = "Fishing", self = true, default = 2,
        tip = "Casting your line and reeling in (the other button puts your weapon back)." } },
    { "gather",     { order = 70, name = "Gathering and route steps", default = 1,
        tip = "Herbs, ore, the things your route has you click or use." } },
    { "group",      { order = 80, name = "Buff your group", default = 1, extra = true,
        tip = "Mark of the Wild, blessings and the like on your party, and on a friend you target." } },
    { "healOthers", { order = 90, name = "Heal your group", off = true, extra = true,
        tip = "Your heal on whoever your mouse is over (a party frame, the person), in a fight too; with hover off, on a friend you target. Needs a third button." } },
}
for _, j in ipairs(JOBS) do ns:Register("buttonJob", j[1], j[2]) end

-- The jobs, in order: { { key, def } }.
function J.Jobs()
    local out = {}
    for key, def in ns:Each("buttonJob") do out[#out + 1] = { key = key, def = def } end
    table.sort(out, function(a, b) return (a.def.order or 0) < (b.def.order or 0) end)
    return out
end

-- Presets a button can take (the Flow Buttons window lists them).
J.PRESETS = {
    { key = "target",     name = "Fight",         jobs = { "fight", "gather" } },   -- (0.35.580: no "target button": a preset by what it does)
    { key = "self",       name = "Look after you", jobs = { "heal", "cure", "recover", "buffs", "fishing" } },
    { key = "buff",       name = "Buffs",         jobs = { "buffs", "group" } },
    { key = "heal",       name = "Heals",         jobs = { "heal", "healOthers" } },
    { key = "everything", name = "Everything",    jobs = nil },
}

-------------------------------------------------------------------------------
-- The map: { count = n, jobs = { [job] = button (0: off) } }
-------------------------------------------------------------------------------
-- Pure: the map from the settings the buttons had before (for a character
-- that had no map yet). bb: ns.db.buffButton; actions: ns.db.actions; rotation: ns.db.rotation.
function J.FromFlags(bb, actions, rotation)
    bb, actions, rotation = bb or {}, actions or {}, rotation or {}
    local two = bb.enabled == true
    local care = two and bb.care ~= false
    -- (Healing up and cures moved with the heals, unless Flow's key kept them: CareKeys' K.Moved.)
    local mine = care and bb.keepOnMain ~= true
    local jobs = {
        fight = 1,
        heal = care and 2 or 1,
        cure = mine and 2 or 1,
        recover = mine and 2 or 1,
        buffs = two and 2 or 1,
        fishing = (two and actions.fishOnSelf ~= false) and 2 or 1,
        gather = 1,
        group = rotation.groupBuffs == false and 0 or 1,
        healOthers = 0,
    }
    return { count = two and 2 or 1, jobs = jobs }
end

-- Pure: the settings the buttons read, from the map. -> { enabled, care, fishOnSelf, groupBuffs }
function J.FlagsOf(map)
    local jobs = map.jobs or {}
    local two = (map.count or 1) >= 2
    return {
        enabled = two,
        care = two and jobs.heal == 2,
        fishOnSelf = two and jobs.fishing == 2,
        groupBuffs = (jobs.group or 1) ~= 0,
    }
end

-- Pure: a map with n buttons. Jobs on a button that goes move to button 1;
-- going from one button to two, the self button takes the jobs about you.
-- (Everything else a map holds, its layout and hover choices, comes along.)
local function copyMap(map)
    local out = {}
    for k, v in pairs(map or {}) do out[k] = v end
    out.jobs = {}
    for k, v in pairs(map and map.jobs or {}) do out.jobs[k] = v end
    out.count = map and map.count or 1
    return out
end
-- Pure: can button b do this job? (0.35.567: "these should all be the same configuration. I
-- can move anything I want to anywhere." Buttons 3 and 4 do every job but the target button's
-- own: the fight (its pull lock and forms), gathering and route steps, and fishing (its reel-in
-- turns the key into Interact). Those follow when the target button is on the same model.)
J.TARGET_ONLY = { fight = true, gather = true, fishing = true }
function J.CanDo(b, job)
    if b < J.FIRST_EXTRA then return true end
    return not J.TARGET_ONLY[job]
end
function J.WithCount(map, n)
    n = math.max(1, math.min(J.MAX, math.floor(tonumber(n) or 1)))
    local out = copyMap(map)
    out.count = n
    local was = map.count or 1
    for key, b in pairs(out.jobs) do
        -- (A job on a button that goes: the target button; one only a third button does: nobody.)
        if b > n then b = (ns:Get("buttonJob", key) or {}).off and 0 or 1 end
        out.jobs[key] = b
    end
    -- A third button: buffing and healing your group go on it (a fourth: healing on that).
    if was < J.FIRST_EXTRA and n >= J.FIRST_EXTRA then
        out.jobs.group = J.FIRST_EXTRA
        out.jobs.healOthers = n >= 4 and 4 or J.FIRST_EXTRA
    elseif was < 4 and n >= 4 and out.jobs.healOthers == J.FIRST_EXTRA then
        out.jobs.healOthers = 4
    end
    if was < 2 and n >= 2 then
        for _, j in ipairs(J.Jobs()) do
            if j.def.self and (out.jobs[j.key] or 1) == 1 then out.jobs[j.key] = 2 end
        end
    end
    return out
end

-- Pure: a map with one job moved to button b (0: off; past the count: button 1).
function J.WithJob(map, job, b)
    local out = copyMap(map)
    b = math.floor(tonumber(b) or 1)
    if b > out.count then b = 1 end
    if not J.CanDo(b, job) then return out end   -- (a job buttons 3 and 4 can't do yet: it stays)
    out.jobs[job] = math.max(0, b)
    return out
end

-- Pure: a map where button b takes a preset's jobs (the others keep theirs).
function J.WithPreset(map, b, presetKey)
    local preset
    for _, p in ipairs(J.PRESETS) do if p.key == presetKey then preset = p end end
    if not preset then return map end
    local out = map
    if not preset.jobs then
        for _, j in ipairs(J.Jobs()) do if (out.jobs[j.key] or 0) ~= 0 then out = J.WithJob(out, j.key, b) end end
        return out
    end
    for _, key in ipairs(preset.jobs) do out = J.WithJob(out, key, b) end
    return out
end

-------------------------------------------------------------------------------
-- Saved: per character, or one for the whole account
-------------------------------------------------------------------------------
-- (ns.db.buttons is this character's; ns.db.buttonsShare = true uses ns.db.buttonsAll,
-- the same for every character.)
ns:PerCharacter("buttons")
function J.Shared() return ns.db ~= nil and ns.db.buttonsShare == true end
function J.Map()
    if not ns.db then return J.FromFlags() end
    local key = J.Shared() and "buttonsAll" or "buttons"
    local m = ns.db[key]
    if type(m) ~= "table" or type(m.jobs) ~= "table" then
        m = J.FromFlags(ns.db.buffButton, ns.db.actions, ns.db.rotation)
        ns.db[key] = m
    end
    return m
end
function J.Count() return J.Map().count or 1 end
-- Which button does this job (0: none).
function J.Where(job)
    local b = J.Map().jobs[job]
    if b == nil then
        local def = ns:Get("buttonJob", job)
        b = (def and def.off) and 0 or 1
    end
    return b
end
function J.Mine(job, b) return J.Where(job) == b end

-- Writes the settings the buttons read, from the map (at load, and after each change).
local mirroring
function J.Mirror()
    if not ns.db then return end
    local f = J.FlagsOf(J.Map())
    mirroring = true
    ns.db.buffButton = ns.db.buffButton or {}
    ns.db.actions = ns.db.actions or {}
    ns.db.rotation = ns.db.rotation or {}
    local bb = ns.db.buffButton
    local was = bb.enabled == true
    bb.enabled = f.enabled
    if f.enabled then bb.care = f.care end
    ns.db.actions.fishOnSelf = f.fishOnSelf
    ns.db.rotation.groupBuffs = f.groupBuffs
    -- (The self button turned on or off: its key is set or let go, out of a fight.)
    if was ~= f.enabled and ns.buffButton and ns.buffButton.Set and not InCombatLockdown() then pcall(ns.buffButton.Set, f.enabled) end
    mirroring = nil
    -- (Buttons 3 and 4 shown, hidden, placed and keyed for the map: ExtraButton.lua.)
    if ns.extraButtons and ns.extraButtons.Refresh and not InCombatLockdown() then pcall(ns.extraButtons.Refresh) end
end
function J.Save(map)
    if not ns.db then return end
    ns.db[J.Shared() and "buttonsAll" or "buttons"] = map
    J.Mirror()
end
function J.SetCount(n) J.Save(J.WithCount(J.Map(), n)) end
function J.SetJob(job, b) J.Save(J.WithJob(J.Map(), job, b)) end
function J.SetPreset(b, preset) J.Save(J.WithPreset(J.Map(), b, preset)) end
-- The same buttons on every character (on: this character's map becomes everyone's).
function J.SetShared(on)
    if not ns.db then return end
    local mine = J.Map()
    ns.db.buttonsShare = on and true or nil
    if on then ns.db.buttonsAll = { count = mine.count, jobs = mine.jobs } end
    J.Mirror()
end

-- The old switches still work: a change made with one of them is a change of the map.
-- (Called by BuffButton.lua, CareKeys.lua, Actions.lua and Settings.lua.)
function J.Noted(what, on)
    if mirroring or not ns.db then return end
    local m = J.Map()
    -- (0.35.564: on never lowers how many: with three, turning the self button on keeps three.)
    if what == "self" then
        local want = on and math.max(2, m.count or 1) or 1
        if want == (m.count or 1) then return end
        m = J.WithCount(m, want)
    elseif what == "care" then m = J.WithJob(m, "heal", on and 2 or 1)
    elseif what == "fishOnSelf" then m = J.WithJob(m, "fishing", on and 2 or 1)
    elseif what == "groupBuffs" then m = J.WithJob(m, "group", on and 1 or 0)
    else return end
    ns.db[J.Shared() and "buttonsAll" or "buttons"] = m
    J.Mirror()   -- (the other settings that follow from it)
end

ns:OnLoad(function()
    pcall(J.Map)      -- (a character with no map yet: from the settings it had)
    pcall(J.Mirror)
end)

-------------------------------------------------------------------------------
-- Each button's keys (0.35.554): n = 1 (its key) or 2 (its second key)
-------------------------------------------------------------------------------
-- Buttons 3 and 4 keep theirs (and their place) for the whole account, as the first two do.
function J.Extra(b)
    ns.db.extraButtons = ns.db.extraButtons or {}
    ns.db.extraButtons[b] = ns.db.extraButtons[b] or {}
    return ns.db.extraButtons[b]
end
function J.KeyOf(b, n)
    if b >= J.FIRST_EXTRA then return ns.db and J.Extra(b)[n == 2 and "key2" or "key"] or nil end
    if b == 1 then return ns.db and ns.db.cast and ns.db.cast[n == 2 and "key2" or "key"] or nil end
    if b == 2 then
        local BB = ns.buffButton
        return BB and BB.Key and BB.Key(n == 2 and 2 or nil) or nil
    end
    return nil
end
-- -> true when set (not in a fight)
function J.SetKey(b, n, key)
    if InCombatLockdown() then return false end
    if b == 1 and ns.cast and ns.cast.SetKey then ns.cast:SetKey(key, n == 2 and 2 or 1) return true end
    if b == 2 and ns.buffButton and ns.buffButton.SetKey then return ns.buffButton.SetKey(key, n == 2 and 2 or 1) ~= false end
    if b >= J.FIRST_EXTRA then
        J.Extra(b)[n == 2 and "key2" or "key"] = key
        if ns.extraButtons and ns.extraButtons.ApplyKeys then pcall(ns.extraButtons.ApplyKeys) end
        return true
    end
    return false
end
-- Pure when keys is given ({ [b] = { key1, key2 } }): which button and which of its keys has this key.
function J.KeyOwner(key, keys)
    if not key then return nil end
    for b = 1, J.MAX do
        for n = 1, 2 do
            local k
            if keys then k = keys[b] and keys[b][n] else k = J.KeyOf(b, n) end
            if k == key then return b, n end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- What each button does, in words
-------------------------------------------------------------------------------
-- (0.35.580: "if I go under Flow Buttons, then I do still see target button and self button": every
-- button is the same now, named by its number; a theme says what it casts.)
J.NAMES = {}
function J.ButtonName(b)
    if b == 0 then return "off" end
    return J.NAMES[b] or ("button " .. tostring(b))
end
function J.Lines()
    local m = J.Map()
    local out = { string.format("Flow buttons: %d (%s)", m.count or 1, J.Shared() and "the same on every character" or "this character's") }
    if (m.count or 1) >= J.FIRST_EXTRA then out[#out + 1] = "  where buttons 3 and 4 go: " .. J.Layout() end
    for b = 1, m.count or 1 do
        local names = {}
        for _, j in ipairs(J.Jobs()) do if J.Where(j.key) == b then names[#names + 1] = j.def.name end end
        out[#out + 1] = string.format("  %s: %s", J.ButtonName(b), #names > 0 and table.concat(names, ", ") or "nothing")
    end
    local off = {}
    for _, j in ipairs(J.Jobs()) do if J.Where(j.key) == 0 then off[#off + 1] = j.def.name end end
    if #off > 0 then out[#out + 1] = "  nobody: " .. table.concat(off, ", ") end
    return out
end

ns.commands.jobs = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    local n = tonumber(arg)
    -- (0.35.554: with nothing after it, the Flow Buttons window opens too; "print" only prints, for the diagnostics.)
    if arg == "" and ns.buttonsView and not InCombatLockdown() then pcall(ns.buttonsView.Open, ns.buttonsView) end
    if arg == "print" then arg = "" end
    if n then
        if InCombatLockdown() then ns:Print("after the fight: buttons can't change in one.") return end
        J.SetCount(n)
    elseif arg == "shared on" or arg == "shared off" then
        J.SetShared(arg == "shared on")
    elseif arg ~= "" then
        local job, b = arg:match("^(%S+)%s+(%d+)$")
        local key
        for _, j in ipairs(J.Jobs()) do if job and j.key:lower() == job then key = j.key end end
        if not (key and b) then
            ns:Print("/flow jobs [1|2] | <job> <button, 0 for none> | shared on|off")
            return
        end
        if InCombatLockdown() then ns:Print("after the fight: buttons can't change in one.") return end
        J.SetJob(key, tonumber(b))
    end
    for i, l in ipairs(J.Lines()) do if i == 1 then ns:Print(l) else print(l) end end
end

-------------------------------------------------------------------------------
-- Where buttons 3 and 4 sit, and casting on whoever your mouse is over (0.35.555)
-------------------------------------------------------------------------------
-- "can you give me a selector for each?": every arrangement, to pick from.
J.LAYOUTS = {
    { key = "row",    short = "Row",    name = "Row under the target button", tip = "The self button and the others side by side under the target button." },
    { key = "column", short = "Column", name = "Column",                      tip = "Each under the one before, as the self button sits under the target button." },
    { key = "beside", short = "Beside", name = "Beside the target button",    tip = "Buttons 3 and 4 beside the target button, on the side away from its small icons." },
    { key = "pairs",  short = "Pairs",  name = "Two pairs",                   tip = "Buttons 1 and 2 one over the other, and 3 and 4 the same: Ctrl-drag button 3 to put its pair anywhere, the other side of the screen, say." },
    { key = "free",   short = "Free",   name = "Free",                        tip = "Each where you put it: hold Ctrl and drag." },
}
-- (0.35.583) The small icons beside every button (Shift, Ctrl, Alt, Ctrl + Shift): shown unless you
-- turn them off ("let's make it a toggle inside of the menu"); the button's tooltip still says each.
function ns.ShowDeck() return not (ns.db and ns.db.buttonsDeck == false) end
function J.SetShowDeck(on)
    ns.db.buttonsDeck = on and true or false
    if ns.extraButtons and ns.extraButtons.Refresh and not InCombatLockdown() then pcall(ns.extraButtons.Refresh) end
end
function J.Layout()
    local l = J.Map().layout
    for _, x in ipairs(J.LAYOUTS) do if x.key == l then return l end end
    return "row"
end
function J.SetLayout(key)
    local m = copyMap(J.Map())
    m.layout = key
    J.Save(m)
    -- (0.35.564: the self button docks or not with the layout: Free frees it too.)
    local BB = ns.buffButton
    if BB and BB.SetDock and BB.Docked and BB.Docked() ~= J.DockFor(key) then pcall(BB.SetDock, J.DockFor(key)) end
    if ns.extraButtons and ns.extraButtons.PlaceAll then pcall(ns.extraButtons.PlaceAll) end
end
-- Does button b cast on whoever your mouse is over? (On unless turned off: the
-- way to heal a party member in a fight, when a button can't change its target.)
function J.Hover(b)
    local h = J.Map().hover
    -- (0.35.565: on by default for buttons 3 and 4, off for the first two; any can be either.)
    if type(h) == "table" and h[b] ~= nil then return h[b] == true end
    return b >= J.FIRST_EXTRA
end
-- Is the game's "Heals land on you with no target" on? (Off, a heal with no unit asks you to pick one.)
function J.AutoSelfCast()
    local get = (C_CVar and C_CVar.GetCVar) or GetCVar
    if not get then return true end
    local ok, v = pcall(get, "autoSelfCast")
    return not (ok and (v == "0" or v == 0))
end
-- Who button b's heals go on: whoever your mouse is over (hover), else "auto" (a friendly
-- target, else you: ns.SecureUnit), else you when the game wouldn't put it on you by itself.
function J.HealUnit(b)
    if J.Hover(b) then return "mouseover" end
    if J.AutoSelfCast() then return "auto" end
    return "player"
end
function J.SetHover(b, on)
    local m = copyMap(J.Map())
    m.hover = {}
    for k, v in pairs(J.Map().hover or {}) do m.hover[k] = v end
    m.hover[b] = on and true or false
    J.Save(m)
end

-- (0.35.576) A button's theme: what kinds of spell its key and presses cast (ButtonPlan.lua).
-- Pure: the theme a button starts with, from the jobs it has. jobs: { [job] = button }
function J.DefaultTheme(b, jobs)
    jobs = jobs or {}
    local function on(job) return jobs[job] == b end
    if on("group") then return "others" end
    if on("healOthers") or on("heal") then return "heal" end
    if on("buffs") or on("recover") or on("cure") then return "self" end
    if on("fight") then return "attack" end
    return "everything"
end
function J.Theme(b)
    local t = J.Map().theme
    if type(t) == "table" and t[b] and ns:Get("buttonTheme", t[b]) then return t[b] end
    return J.DefaultTheme(b, J.Map().jobs)
end
function J.SetTheme(b, key)
    local m = copyMap(J.Map())
    m.theme = {}
    for k, v in pairs(J.Map().theme or {}) do m.theme[k] = v end
    m.theme[b] = key   -- (nil: button 2 back to how it was)
    J.Save(m)
end
-- (0.35.587) Did you give button b a theme yourself? Buttons 1 and 2 keep their own way of choosing
-- ("I really loved how we had it set up before ... my target and my self easy buttons were set up
-- just right") until you do; then their key and presses come from the one plan, nothing twice:
-- "I want my R button ... to be my healing button ... the one that was my heal button, that is my
-- self button, that button actually now needs to become another attack button."
function J.Themed(b)
    local t = J.Map().theme
    return type(t) == "table" and t[b] ~= nil and ns:Get("buttonTheme", t[b]) ~= nil
end

-- (0.35.603) "Best first": "I want to use the button that is easiest to press the most often ... the
-- most highest priority, what if it went to button 1 always? ... If that doesn't work, then it goes to
-- button 2, then button 3, then button 4 ... you still use those top level, no modifier buttons first,
-- then ... shift ... control ... alt ... control shift." One pool for every button (ButtonPlan.lua):
-- what's due now first, button 1's key first, then each button's key, then each one's Shift, Ctrl, Alt
-- and Ctrl + Shift; buttons after the first take what fits their theme where something does. Button
-- 1's key is still the fight's own pick (the pull, your rotation) whenever it has one. Off by default.
-- (0.35.613) Off unless you turn it on, for everyone: "This reordering of the buttons is not working ...
-- Please make sure that it's off when I reload ... in the middle of a battle, or maybe it was between
-- battles, it switched ... I couldn't imagine if these buttons changed like that on somebody in a raid."
-- (0.35.611 had it on by default on a developer's own copy.)
-- Pure: on? saved: your choice (nil: none yet).
function J.BestFirstOf(saved) return saved == true end
function J.BestFirst() return J.BestFirstOf(J.Map().bestFirst) end
function J.SetBestFirst(on)
    local m = copyMap(J.Map())
    m.bestFirst = on and true or false
    J.Save(m)
end
-- Does button b take its presses from the one plan? Buttons 3 and 4 always; button 2 with a theme of its
-- own, or in Best first; button 1 in Best first.
function J.Planned(b)
    if b >= J.FIRST_EXTRA then return true end
    if J.BestFirst() then return true end
    return J.Themed(b)   -- (0.35.618: button 1 too, with a theme of its own)
end
-- (0.35.618) What "As it is" means for a button, in words: its jobs.
function J.AsItIs(b)
    local names = {}
    for _, j in ipairs(J.Jobs()) do if J.Where(j.key) == b then names[#names + 1] = j.def.name end end
    if #names == 0 then return "its jobs (none yet)" end
    if #names > 3 then return string.format("its jobs (%s and %d more)", table.concat(names, ", ", 1, 2), #names - 2) end
    return "its jobs (" .. table.concat(names, ", ") .. ")"
end

-------------------------------------------------------------------------------
-- Right-click any button (0.35.564)
--
-- "That right click should work on all of them as long as we're not in combat.
-- And then that right click on there should allow me to do the docking ... all
-- those options for the buttons should just move to the buttons." The same
-- section on every button's right-click menu: how many, where they go, the
-- window. Free undocks every button (the self button too); the others dock them.
-------------------------------------------------------------------------------
function J.MenuItems()
    local fight = InCombatLockdown()
    local count, layout = J.Count(), J.Layout()
    local items = { { title = true, text = "Flow buttons" } }
    for n = 1, J.MAX do
        items[#items + 1] = { text = n == 1 and "One button (it does every job)" or string.format("%d buttons", n), radio = true,
            checked = count == n, disabled = fight, stay = true,
            refresh = function(it) it.checked = J.Count() == n end,
            func = function() if not InCombatLockdown() then J.SetCount(n) end end }
    end
    if count >= 2 then
        items[#items + 1] = { title = true, text = "Where they go" }
        for _, l in ipairs(J.LAYOUTS) do
            items[#items + 1] = { text = l.name, tip = l.tip, radio = true, checked = layout == l.key, disabled = fight, stay = true,
                refresh = function(it) it.checked = J.Layout() == l.key end,
                func = function() if not InCombatLockdown() then J.SetLayout(l.key) end end }
        end
    end
    items[#items + 1] = { text = "Show what Shift, Ctrl, Alt do beside each button", checked = ns.ShowDeck(), stay = true, disabled = fight,
        tip = "The small icons beside every button: what Shift, Ctrl, Alt and Ctrl + Shift with its key cast. Off: hidden; point at a button for them.",
        refresh = function(it) it.checked = ns.ShowDeck() end,
        func = function() if not InCombatLockdown() then J.SetShowDeck(not ns.ShowDeck()) end end }
    -- (0.35.603) Best first: the best thing now on button 1's key, then the others' keys, then the presses.
    items[#items + 1] = { text = "Best first: the best on button 1, then 2, 3, 4", checked = J.BestFirst(), stay = true, disabled = fight,
        tip = "One pool for every button. What's due now goes on button 1's key first (a buff, food, a cure: whatever it is, "
            .. "when your rotation has nothing for the key), then on button 2's key, 3's and 4's, then on each one's Shift, Ctrl, "
            .. "Alt and Ctrl + Shift. The other buttons take what fits their theme where something does. Rare ones (Rebirth, "
            .. "your potion) stay on the low presses. Nothing twice. Off: each button chooses by its own jobs, as before.",
        refresh = function(it) it.checked = J.BestFirst() end,
        func = function() if not InCombatLockdown() then J.SetBestFirst(not J.BestFirst()) end end }
    -- (0.35.618) Every button the same settings: "They should all have the same settings. There's still
    -- certain settings that can only be set on button 1 and button 2." Each one: what it casts (as it is,
    -- by its jobs, or a theme from the one plan: ButtonPlan.lua), and whether its heals go on whoever your
    -- mouse is over. (Button 1's key stays your rotation's pick in any case: a theme fills its presses.)
    local BP = ns.buttonPlan
    for b = 1, (BP and count or 0) do
        items[#items + 1] = { title = true, text = string.format("Button %d casts", b) }
        items[#items + 1] = { text = "As it is: " .. J.AsItIs(b), radio = true, checked = not J.Themed(b), disabled = fight, stay = true,
            tip = string.format("Button %d chooses by its jobs, the way it always has.", b),
            refresh = function(it) it.checked = not J.Themed(b) end,
            func = function() if not InCombatLockdown() then J.SetTheme(b, nil) end end }
        for _, th in ipairs(BP.Themes()) do
            items[#items + 1] = { text = th.def.name, tip = th.def.tip .. (b == 1 and " (Its key stays your rotation's: the theme fills Shift, Ctrl, Alt and Ctrl + Shift.)" or ""),
                radio = true, checked = J.Themed(b) and J.Theme(b) == th.key, disabled = fight, stay = true,
                refresh = function(it) it.checked = J.Themed(b) and J.Theme(b) == th.key end,
                func = function() if not InCombatLockdown() then J.SetTheme(b, th.key) end end }
        end
        items[#items + 1] = { text = "Heals on whoever your mouse is over", checked = J.Hover(b), stay = true, disabled = fight,
            tip = "Ticked: this button's heals go on the player your mouse is over (a party frame, or the player). Not ticked: on a friendly player you target, else you.",
            refresh = function(it) it.checked = J.Hover(b) end,
            func = function() if not InCombatLockdown() then J.SetHover(b, not J.Hover(b)) end end }
    end
    -- (0.35.609) Every Flow setting about the buttons, a section of its own.
    if ns.settings and ns.settings.WindowItems then
        local okW, rows = pcall(ns.settings.WindowItems, ns.settings, "buttons", "More for the buttons")
        for _, it in ipairs(okW and rows or {}) do items[#items + 1] = it end
    end
    items[#items + 1] = { text = "Flow Buttons: jobs, keys, hover...", disabled = fight,
        func = function() if ns.buttonsView then ns.buttonsView:Open() end end }
    return items
end
function J.OpenMenu(own)
    if InCombatLockdown() or not ns.menu then return false end
    local items = {}
    for _, it in ipairs(own or {}) do items[#items + 1] = it end
    if #items > 0 then items[#items + 1] = { sep = true } end
    for _, it in ipairs(J.MenuItems()) do items[#items + 1] = it end
    ns.menu:Open(items)
    return true
end
-- Free undocks the self button; the other layouts dock it (the old "Dock it under Flow's icon").
function J.DockFor(layout) return layout ~= "free" end

-- (0.35.603) Best first, in Flow Settings too (Your easy key), beside the buttons' right-click menu.
if ns.settings and ns.settings.AddCheck then
    ns.settings:AddCheck{ group = "combat.rotation", window = "buttons", label = "Best first",
        note = "(the best thing now on button 1, then 2, 3, 4)",
        tip = "One pool for every button. What's due now goes on button 1's key first (a buff, food, a cure: whatever it is, "
            .. "when your rotation has nothing for the key), then on button 2's key, 3's and 4's, then on each one's Shift, Ctrl, "
            .. "Alt and Ctrl + Shift. The other buttons take what fits their theme where something does. Nothing twice. "
            .. "Off: each button chooses by its own jobs, as before.",
        get = function() return J.BestFirst() end,
        set = function(on) if not InCombatLockdown() then J.SetBestFirst(on) end end }
end
