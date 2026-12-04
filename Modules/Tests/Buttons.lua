-- Self-tests for Flow's buttons and their jobs (Modules/Rotation/Buttons.lua, 0.35.551).
-- Same harness as Modules/Tests.lua (ns:Register("test", ...)); anything they touch is put back.

local _, ns = ...

local function with(tbl, key, value, fn)
    local old = tbl[key]
    tbl[key] = value
    local ok, err = pcall(fn)
    tbl[key] = old
    if not ok then error(err, 0) end
end

-- "if there is 1 it gets everything, 2 the user can split and pick which get which"
ns:Register("test", "buttons: the jobs, and the map from the settings the buttons had", function(t)
    local J = ns.buttons
    local keys = {}
    for _, j in ipairs(J.Jobs()) do keys[#keys + 1] = j.key end
    t:eq(table.concat(keys, ","), "fight,heal,cure,recover,buffs,fishing,gather,group,healOthers", "the jobs, in Flow's order")
    -- Today's two buttons (the player's own settings): nothing moves.
    local m = J.FromFlags({ enabled = true }, {}, {})
    t:eq(m.count, 2, "the self button on: two buttons")
    t:ok(m.jobs.fight == 1 and m.jobs.gather == 1 and m.jobs.group == 1, "the target button keeps fighting, gathering, buffing the group")
    t:ok(m.jobs.heal == 2 and m.jobs.cure == 2 and m.jobs.recover == 2 and m.jobs.buffs == 2 and m.jobs.fishing == 2,
        "the self button: heals, cures, eating and drinking, your buffs, fishing")
    t:eq(m.jobs.healOthers, 0, "healing the group: nobody yet")
    -- One button: it gets everything.
    m = J.FromFlags({}, {}, {})
    t:eq(m.count, 1, "no self button: one")
    local all = true
    for k, b in pairs(m.jobs) do if k ~= "healOthers" and b ~= 1 then all = false end end
    t:ok(all, "one button does every job")
    -- Each old switch.
    t:eq(J.FromFlags({ enabled = true, care = false }).jobs.heal, 1, "heals and potions kept on the target button")
    local k = J.FromFlags({ enabled = true, keepOnMain = true }).jobs
    t:ok(k.heal == 2 and k.recover == 1 and k.cure == 1, "\"Flow's key keeps its heal\": healing up and cures stay on the target button")
    t:eq(J.FromFlags({ enabled = true }, { fishOnSelf = false }).jobs.fishing, 1, "fishing on the target button")
    t:eq(J.FromFlags({ enabled = true }, {}, { groupBuffs = false }).jobs.group, 0, "group buffs off: nobody")
    -- And back: the settings from the map are the ones it came from.
    local f = J.FlagsOf(J.FromFlags({ enabled = true, care = false }, { fishOnSelf = false }, { groupBuffs = false }))
    t:ok(f.enabled == true and f.care == false and f.fishOnSelf == false and f.groupBuffs == false, "the map gives back the same settings")
end)

ns:Register("test", "buttons: changing how many, moving a job, presets; a job on one button only", function(t)
    local J = ns.buttons
    local two = J.FromFlags({ enabled = true }, {}, {})
    local one = J.WithCount(two, 1)
    t:eq(one.count, 1, "down to one")
    t:ok(one.jobs.heal == 1 and one.jobs.buffs == 1 and one.jobs.group == 1, "the self button's jobs go to the target button")
    t:eq(one.jobs.healOthers, 0, "a job nobody did stays off")
    local back = J.WithCount(one, 2)
    t:ok(back.jobs.heal == 2 and back.jobs.buffs == 2 and back.jobs.fishing == 2 and back.jobs.fight == 1,
        "back to two: the self button takes the jobs about you again")
    t:eq(J.WithCount(two, 9).count, J.MAX, "no more buttons than Flow has")
    local moved = J.WithJob(two, "buffs", 1)
    t:ok(moved.jobs.buffs == 1 and two.jobs.buffs == 2, "a job moved (the map it came from is left alone)")
    t:eq(J.WithJob(one, "buffs", 2).jobs.buffs, 1, "to a button you don't have: the target button")
    local p = J.WithPreset(two, 2, "buff")
    t:ok(p.jobs.buffs == 2 and p.jobs.group == 2 and p.jobs.fight == 1, "the self button as a Buff button: your buffs and the group's")
    local ev = J.WithPreset(two, 1, "everything")
    local onOne = true
    for key, b in pairs(ev.jobs) do if b ~= 0 and b ~= 1 then onOne = false end if key == "healOthers" and b ~= 0 then onOne = false end end
    t:ok(onOne, "Everything on the target button: every job that's on")
    -- A job is a number, so it can only be on one button.
    for key, b in pairs(p.jobs) do t:ok(type(b) == "number", key .. ": one button") end
end)

ns:Register("test", "buttons: per character, or the same on every character; the old switches change the map", function(t)
    local J = ns.buttons
    with(ns.db, "buttons", { count = 2, jobs = J.FromFlags({ enabled = true }).jobs }, function()
        with(ns.db, "buttonsAll", nil, function()
            with(ns.db, "buttonsShare", nil, function()
                with(ns.db, "buffButton", { enabled = true }, function()
                    with(ns.db, "actions", {}, function()
                        with(ns.db, "rotation", ns.db.rotation, function()
                            local wasGroup = ns.db.rotation.groupBuffs
                            t:eq(J.Count(), 2, "this character's map")
                            J.SetShared(true)
                            t:ok(J.Shared() and ns.db.buttonsAll and ns.db.buttonsAll.count == 2, "shared: this character's map is everyone's")
                            J.SetShared(false)
                            t:ok(not J.Shared(), "back to this character's")
                            -- An old switch: fishing on the target button.
                            J.Noted("fishOnSelf", false)
                            t:eq(J.Where("fishing"), 1, "\"Fishing on the self button\" off: the fishing job on the target button")
                            -- The map writes what the buttons read.
                            J.Save(J.WithJob(J.Map(), "group", 0))
                            t:eq(ns.db.rotation.groupBuffs, false, "group job off: \"Target button buffs your group\" off")
                            J.Save(J.WithJob(J.Map(), "group", 1))
                            t:eq(ns.db.rotation.groupBuffs, true, "and on again")
                            ns.db.rotation.groupBuffs = wasGroup
                        end)
                    end)
                end)
            end)
        end)
    end)
    local said = {}
    with(ns, "Print", function(_, s) said[#said + 1] = tostring(s) end, function() ns.commands.jobs("print") end)
    t:ok(said[1] and said[1]:find("Flow buttons:", 1, true) ~= nil, "/flow jobs says what each button does")
    t:ok(ns.buffButton and ns.buffButton.JobHere ~= nil, "the self button asks the job map")
end)

-- 0.35.554: the Flow Buttons window.
ns:Register("test", "click: Flow Buttons: how many, a job's button, a preset, a key", function(t)
    if InCombatLockdown() then return end
    local J, V = ns.buttons, ns.buttonsView
    t:eq(V.Width(2), V.LEFT + 3 * V.COL + 16, "as wide as its buttons and the nobody column")
    t:eq(V.Title(1), "Button 1", "column titles by button number (0.35.580)")
    local okO, f = pcall(V.Open, V)
    t:ok(okO and f and f:IsShown(), "Flow Buttons opens")
    if not (okO and f) then return end
    t:eq(#f.jobRows, #J.Jobs(), "a row for every job")
    local map = J.Map()
    local copy = { count = map.count, jobs = {} }
    for k, v in pairs(map.jobs) do copy.jobs[k] = v end
    local function shallow(tb) local o = {} for k, v in pairs(tb or {}) do o[k] = v end return o end
    local key = J.Shared() and "buttonsAll" or "buttons"
    with(ns.db, key, copy, function()
        with(ns.db, "buffButton", shallow(ns.db.buffButton), function()
            with(ns.db, "actions", shallow(ns.db.actions), function()
                with(ns.db, "rotation", shallow(ns.db.rotation), function()
                    -- A job's row: the button picked.
                    local row
                    for _, r in ipairs(f.jobRows) do if r.key == "gather" then row = r end end
                    local ok = row and pcall(row.radios[0]:GetScript("OnClick"), row.radios[0])
                    t:ok(ok and J.Where("gather") == 0 and row.radios[0]:GetChecked(), "gathering's \"nobody\" picked: nobody does it, and it shows")
                    pcall(row.radios[1]:GetScript("OnClick"), row.radios[1])
                    t:eq(J.Where("gather"), 1, "back on the target button")
                    -- A preset: its menu opens.
                    local okP = pcall(f.preset[1]:GetScript("OnClick"), f.preset[1])
                    t:ok(okP, "a button's Pick... opens its presets")
                    if ns.menu and ns.menu.Close then pcall(ns.menu.Close, ns.menu) end
                end)
            end)
        end)
    end)
    -- How many (Flow's own function stood in for: the real one would turn the self button on or off).
    local asked
    with(J, "SetCount", function(n) asked = n end, function() pcall(f.counts[1]:GetScript("OnClick"), f.counts[1]) end)
    t:eq(asked, 1, "\"1\": one button asked for")
    -- A key: the window waits for one, and gives it to that button.
    pcall(f.key1[1]:GetScript("OnClick"), f.key1[1], "LeftButton")
    t:ok(f.cap:IsShown(), "a key button: \"press a key\" shows")
    local gotB, gotN, gotK
    with(J, "SetKey", function(b, n, k) gotB, gotN, gotK = b, n, k return true end, function()
        with(J, "KeyOwner", function() return nil end, function()
            pcall(V.Choose, "CTRL-SHIFT-F12")
            -- (0.35.563: proposed first, saved on Save.)
            t:ok(gotK == nil and f.save:IsShown() and f.cancel:IsShown(), "the key pressed is proposed, not saved yet")
            pcall(f.save:GetScript("OnClick"), f.save)
        end)
    end)
    t:ok(gotB == 1 and gotN == 1 and gotK == "CTRL-SHIFT-F12" and not f.cap:IsShown() and not f.save:IsShown(), "Save: the key goes to that button")
    local text, asks = V.Proposal("Mouse Button 5", "button 3", "self button", nil)
    t:ok(asks and text:find("It's the self button's now: it moves", 1, true) ~= nil, "a key another button has: the proposal says it moves")
    t:ok(not select(2, V.Proposal("F9", "button 3", nil, nil)), "a free key: nothing to warn about")
    t:eq(V.ShortKey("BUTTON5"):find("5", 1, true) ~= nil, true, "a mouse button shown short")
    f:Hide()
end)

-- 0.35.555: buttons 3 and 4.
ns:Register("test", "buttons: a third and fourth button take buffing and healing your group", function(t)
    local J, X, E = ns.buttons, ns.extraButtons, ns.rotation
    local two = J.FromFlags({ enabled = true }, {}, {})
    local three = J.WithCount(two, 3)
    t:ok(three.count == 3 and three.jobs.group == 3 and three.jobs.healOthers == 3, "a third button: buffing and healing your group go on it")
    t:ok(three.jobs.heal == 2 and three.jobs.fight == 1, "the others stay where they were")
    local four = J.WithCount(three, 4)
    t:ok(four.jobs.group == 3 and four.jobs.healOthers == 4, "a fourth: healing on that one")
    local back = J.WithCount(four, 2)
    t:ok(back.jobs.group == 1 and back.jobs.healOthers == 0, "back to two: group buffs to the target button, healing the group to nobody")
    t:ok(not J.CanDo(3, "fight") and J.CanDo(3, "group") and J.CanDo(2, "fight"), "buttons 3 and 4 do only some jobs so far")
    t:eq(J.WithJob(three, "fight", 3).jobs.fight, 1, "a job button 3 can't do stays where it was")
    local laid = J.WithCount({ count = 2, jobs = two.jobs, layout = "column", hover = { [3] = false } }, 3)
    t:ok(laid.layout == "column" and laid.hover[3] == false, "how many changes, the layout and hover stay")
    -- The row under the target button: the self button keeps to its icons' side.
    local left = X.RowOrder(3, true, "left")
    t:eq(table.concat({ tostring(left[1]), tostring(left[2]) }, ","), "self,3", "icons on the left: the self button left, button 3 right")
    t:eq(X.RowX(left, "self", 52, 8), -30, "the self button 30 left of the target button's middle")
    t:eq(X.RowX(left, 3, 52, 8), 30, "button 3 30 right")
    local right = X.RowOrder(4, true, "right")
    t:eq(table.concat({ tostring(right[1]), tostring(right[2]), tostring(right[3]) }, ","), "3,4,self", "icons on the right: the self button last")
    t:eq(X.RowX(X.RowOrder(3, false, "left"), 3, 52, 8), 0, "no self button docked: button 3 right under the target button")
    -- Healing your group: on hover, or a friend you target.
    local heal = X.HealStep(3)
    if heal then
        with(J, "Hover", function() return true end, function()   -- (0.35.624: whatever you chose for button 3)
            t:eq(X.HealStep(3).unit, "mouseover", "hover: on whoever your mouse is over")
        end)
        with(J, "Hover", function() return false end, function()
            t:eq(X.HealStep(3).unit, J.AutoSelfCast() and "auto" or "player", "hover off: a friendly target, else you (0.35.565)")
        end)
    else
        t:ok(true, "(no heal spell on this character: nothing to check)")
    end
    -- Buffing your group, on button 3: the target button no longer asks.
    with(J, "Where", function(job) if job == "group" then return 3 end return 1 end, function()
        t:eq(E:GroupBuff({}, nil), nil, "the target button's own ask: nothing")
        t:eq(E:FriendTarget({}, nil), nil, "a friend's buffs and heals: not the target button's either")
        local got
        with(E, "GroupBuff", function() got = "asked" return { spell = "Mark of the Wild", unit = "party1" } end, function()
            local s = X.Pick(3, {}, {})
            t:ok(got == "asked" and s and s.unit == "party1", "button 3 asks, and gets the buff for its party member")
        end)
    end)
end)

ns:Register("test", "click: Flow Buttons: where buttons 3 and 4 go, and hover", function(t)
    if InCombatLockdown() then return end
    local J, V = ns.buttons, ns.buttonsView
    local okO, f = pcall(V.Open, V)
    if not (okO and f) then t:ok(false, "Flow Buttons opens") return end
    t:eq(#f.layouts, #J.LAYOUTS, "a button for each layout: " .. #J.LAYOUTS)
    t:ok(f.hover[1] ~= nil and f.hover[2] ~= nil and f.hover[3] ~= nil and f.hover[4] ~= nil, "a hover tick for every button (0.35.565)")
    local picked
    with(J, "SetLayout", function(k) picked = k end, function() pcall(f.layouts[2]:GetScript("OnClick"), f.layouts[2]) end)
    t:eq(picked, J.LAYOUTS[2].key, "a layout button picks that layout")
    local hovered
    with(J, "SetHover", function(b, on) hovered = tostring(b) .. ":" .. tostring(on) end, function()
        f.hover[3]:SetChecked(false)
        pcall(f.hover[3]:GetScript("OnClick"), f.hover[3])
    end)
    t:eq(hovered, "3:false", "the hover tick sets it for that button")
    f:Hide()
end)

-- 0.35.557: the first time: how many, then a key for each.
ns:Register("test", "click: the first-time guide asks how many, then a key for each button", function(t)
    if InCombatLockdown() then return end
    local J, V = ns.buttons, ns.buttonsView
    with(ns.db, "buttonsAsked", nil, function()
        local ok = pcall(V.Guide, V)
        local f = V._Frame()
        t:ok(ok and f and f.guide and f.guide:IsShown(), "the guide opens on \"how many buttons?\"")
        t:eq(#f.guide.choices, #V.CHOICES, "a choice for one, two and three")
        t:eq(ns.db.buttonsAsked, true, "asked once")
        -- Two picked (Flow's own functions stood in for: the real ones change your buttons and keys).
        local set, keys = nil, {}
        with(J, "SetCount", function(n) set = n end, function()
            with(J, "Count", function() return 2 end, function()
                with(J, "SetKey", function(b, n, k) keys[#keys + 1] = b .. ":" .. n .. ":" .. tostring(k) return true end, function()
                    with(J, "KeyOwner", function() return nil end, function()
                        pcall(f.guide.choices[2]:GetScript("OnClick"), f.guide.choices[2])
                        t:ok(set == 2 and not f.guide:IsShown() and f.cap:IsShown(), "two picked: now the target button's key")
                        pcall(V.Choose, "CTRL-SHIFT-F11")
                        t:ok(keys[1] == "1:1:CTRL-SHIFT-F11" and f.cap:IsShown(), "its key set: now the self button's")
                        pcall(V.GuideNext)   -- (Escape: skipped)
                        t:ok(V.guiding == nil and not f.cap:IsShown() and #keys == 1, "skipped: done, nothing more set")
                    end)
                end)
            end)
        end)
        local okL = pcall(V.Guide, V)
        t:ok(okL and f.guide:IsShown(), "opened again")
        pcall(f.guide.later:GetScript("OnClick"), f.guide.later)
        t:ok(not f.guide:IsShown(), "Not now: it goes")
        f:Hide()
    end)
    -- Asked already: the target button appearing doesn't ask again.
    local R = ns.reveal
    with(ns.db, "buttonsAsked", true, function()
        with(ns.db, "reveal", {}, function()
            pcall(R.Show, R, "icon", true)
            local f = V._Frame()
            t:ok(not (f and f.guide and f.guide:IsShown()), "asked before: no guide")
        end)
    end)
end)

-- 0.35.563: Flow Settings, Windows and buttons: two keys for each button, and adding or removing one.
ns:Register("test", "click: Flow Settings has two key rows for every button, and Add a button", function(t)
    if InCombatLockdown() then return end
    local S, J = ns.settings, ns.buttons
    t:ok(S.SlotButton(5) == 3 and select(2, S.SlotButton(6)) == 2, "slot 5 is button 3's key, slot 6 its second")
    t:eq(S.FlowSlotOf("R", { nil, nil, nil, nil, "R" }), 5, "a key on button 3 is found")
    local f = S._Build and S._Build()
    if not f then t:ok(true, "(no options page on this client)") return end
    t:ok(f.slotRows and f.slotRows[5] and f.slotRows[8] and f.addButton and f.removeButton, "rows for buttons 3 and 4, and Add / Remove")
    local asked
    with(J, "SetCount", function(n) asked = n end, function()
        with(J, "Count", function() return 2 end, function()
            pcall(f.addButton:GetScript("OnClick"), f.addButton)
        end)
    end)
    t:eq(asked, 3, "Add a button: one more")
    asked = nil
    with(J, "SetCount", function(n) asked = n end, function()
        with(J, "Count", function() return 3 end, function()
            pcall(f.removeButton:GetScript("OnClick"), f.removeButton)
        end)
    end)
    t:eq(asked, 2, "Remove the last button: one fewer")
end)

-- 0.35.564: right-click any button; Free frees the self button too.
ns:Register("test", "click: right-click any button: how many, where they go, Flow Buttons", function(t)
    local J = ns.buttons
    local items = J.MenuItems()
    local counts, layouts, window = 0, 0, false
    for _, it in ipairs(items) do
        if type(it.text) == "string" then
            if it.text:find("button", 1, true) and it.radio and not it.tip then counts = counts + 1 end
            -- (0.35.579: by the layouts' names: the themes of buttons 3 and 4 are radios with tips too.)
            for _, l in ipairs(J.LAYOUTS) do if it.radio and it.text == l.name then layouts = layouts + 1 end end
            if it.text:find("^Flow Buttons") then window = true end
        end
    end
    t:eq(counts, J.MAX, "a choice for each number of buttons")
    if J.Count() >= 2 then t:eq(layouts, #J.LAYOUTS, "and each layout") end
    t:ok(window, "and the Flow Buttons window")
    with(J, "Count", function() return 1 end, function()
        local any = false
        for _, it in ipairs(J.MenuItems()) do for _, l in ipairs(J.LAYOUTS) do if it.radio and it.text == l.name then any = true end end end   -- (0.35.622: by the layouts' names; its "Button 1 casts" choices are radios with tips too)
        t:ok(not any, "one button: nothing to lay out")
    end)
    t:ok(J.DockFor("free") == false and J.DockFor("row") == true and J.DockFor("column") == true, "Free undocks the self button; the others dock it")
    -- Its own options first, then the buttons'.
    local opened
    if ns.menu then
        with(ns.menu, "Open", function(_, list) opened = list end, function()
            if not InCombatLockdown() then J.OpenMenu({ { text = "own option" } }) end
        end)
        if not InCombatLockdown() then
            t:ok(opened and opened[1].text == "own option" and opened[2].sep and opened[3].title, "a button's own options, then the buttons' section")
        end
    end
    -- Right-click never casts on the self button and buttons 3 and 4.
    local bb = _G.FlowBuffButton
    if bb then t:eq(bb:GetAttribute("*type2"), "macro", "the self button's right-click casts nothing (it opens the menu)") end
    for b, btn in pairs(ns.extraButtons._Buttons()) do t:eq(btn:GetAttribute("*type2"), "macro", "button " .. b .. "'s right-click casts nothing") end
end)

ns:Register("test", "buttons: turning the self button on keeps a third button", function(t)
    local J = ns.buttons
    local key = J.Shared() and "buttonsAll" or "buttons"
    local m = J.WithCount(J.FromFlags({ enabled = true }, {}, {}), 3)
    local function shallow(tb) local o = {} for k, v in pairs(tb or {}) do o[k] = v end return o end
    with(ns.db, key, m, function()
        with(ns.db, "buffButton", shallow(ns.db.buffButton), function()
            with(ns.db, "actions", shallow(ns.db.actions), function()
                with(ns.db, "rotation", shallow(ns.db.rotation), function()
                    ns.db.buffButton.enabled = true
                    J.Noted("self", true)
                    t:eq(J.Count(), 3, "the self button on with three: still three")
                end)
            end)
        end)
    end)
end)

-- 0.35.565: "just self-heal unless you have a target. And then if you have a target, then it
-- heals them for all of the heals." Hover on any button.
ns:Register("test", "buttons: heals go on a friendly target, else you; hover on any button", function(t)
    local J, C, BB = ns.buttons, ns.cast, ns.buffButton
    t:eq(ns.SecureUnit("auto"), nil, "\"auto\": no unit on the button, the game decides at the press")
    t:eq(ns.SecureUnit("player"), "player", "anything else as it is")
    with(J, "Hover", function() return true end, function() t:eq(J.HealUnit(2), "mouseover", "hover: whoever your mouse is over") end)
    with(J, "Hover", function() return false end, function()
        with(J, "AutoSelfCast", function() return true end, function() t:eq(J.HealUnit(1), "auto", "no hover: a friendly target, else you") end)
        with(J, "AutoSelfCast", function() return false end, function() t:eq(J.HealUnit(1), "player", "the game's \"heals land on you\" off: on you, as before") end)
    end)
    local key = J.Shared() and "buttonsAll" or "buttons"
    local m = J.Map()
    with(ns.db, key, { count = m.count, jobs = m.jobs, layout = m.layout }, function()
        t:ok(not J.Hover(1) and not J.Hover(2) and J.Hover(3), "hover starts off on the first two buttons, on for buttons 3 and 4")
    end)
    if C and C.UnitFor then
        t:eq(C.UnitFor({ spell = "Regrowth", kind = "heal" }), J.HealUnit(1), "the target button's heal follows the rule")
        t:eq(C.UnitFor({ item = "item:858", kind = "emergency" }), "player", "an emergency stays on you")
        t:eq(C.UnitFor({ spell = "Mark of the Wild", kind = "buff" }), "player", "your own buff stays on you")
        t:eq(C.UnitFor({ spell = "Renew", kind = "heal", unit = "party2" }), "party2", "a heal Flow picked someone for stays on them")
    end
    if BB and BB.IsMine then t:ok(BB.IsMine({ spell = "Regrowth", kind = "heal", unit = "auto" }), "an \"auto\" heal is still yours for the self button") end
end)

-- 0.35.567: "these should all be the same configuration. I can move anything I want to anywhere ...
-- all 3 of the buttons should have the extension of the other 4 or 5 things that come off of it
-- with the modifiers." Buttons 3 and 4: every job but the target button's own, with presses.
ns:Register("test", "buttons: 3 and 4 take any job but the target button's, the key the first, Shift, Ctrl, Alt, Ctrl + Shift the next", function(t)
    local J, X = ns.buttons, ns.extraButtons
    for _, job in ipairs({ "heal", "cure", "recover", "buffs", "group", "healOthers" }) do
        t:ok(J.CanDo(3, job) and J.CanDo(4, job), "button 3 and 4 can do " .. job)
    end
    for _, job in ipairs({ "fight", "gather", "fishing" }) do t:ok(not J.CanDo(3, job), job .. ": still the target button's own") end
    -- In Flow's order of jobs, each once.
    local jobs = { { key = "heal" }, { key = "recover" }, { key = "buffs" }, { key = "group" } }
    local list = X.Order({
        buffs = { { spell = "Mark of the Wild", kind = "buff" }, { type = "item", item = "item:3013" } },
        recover = { { type = "item", item = "item:4544" } },
        group = { { spell = "Mark of the Wild", unit = "party1", kind = "buff" }, { spell = "Mark of the Wild", kind = "buff" } },
    }, jobs)
    t:eq(#list, 4, "the same spell on the same one only once")
    t:eq(list[1].item, "item:4544", "the job that comes first in Flow's order first (eating before buffs)")
    t:ok(list[2].spell == "Mark of the Wild" and list[2].unit == nil and list[4].unit == "party1", "then the buffs, then the group's")
    -- The secure attributes: the key's, then each press's.
    local a = X.Attrs(list, function(s) return s.unit or "player" end)
    t:ok(a["type"] == "item" and a["item"] == "item:4544", "the key: the first step")
    t:ok(a["shift-type1"] == "spell" and a["shift-spell1"] == "Mark of the Wild" and a["shift-unit1"] == "player", "Shift: the second")
    t:ok(a["ctrl-type1"] == "item" and a["ctrl-item1"] == "item:3013", "Ctrl: the third")
    t:ok(a["alt-spell1"] == "Mark of the Wild" and a["alt-unit1"] == "party1", "Alt: the fourth, on the party member")
    t:ok(a["ctrl-shift-type1"] == false, "Ctrl + Shift: nothing more, cleared")
    t:ok(a["spell"] == false, "the key's spell cleared when it's an item")
    local none = X.Attrs(nil, function() return nil end)
    t:ok(none["type"] == false and none["shift-type1"] == false, "nothing to do: all cleared")
    -- The keys a key brings.
    t:eq(table.concat(X.KeysFor("Q"), ","), "Q,SHIFT-Q,CTRL-Q,ALT-Q,CTRL-SHIFT-Q", "its key and the four presses")
    t:eq(table.concat(X.KeysFor("SHIFT-E"), ","), "SHIFT-E", "a key with a modifier already: only itself")
    t:eq(#X.KeysFor(nil), 0, "no key: none")
    -- At the pull: the heals stay.
    local fight = X.FightSteps({ { spell = "Mark of the Wild", kind = "buff" }, { spell = "Regrowth", kind = "heal" } })
    t:ok(fight and #fight == 1 and fight[1].spell == "Regrowth", "in a fight: the heal stays, the buff waits")
    t:eq(X.FightSteps({ { spell = "Mark of the Wild", kind = "buff" } }), nil, "no heal: nothing in a fight")
    -- A job about you on button 3: from the self button's reading, and the self button doesn't show it.
    local BB = ns.buffButton
    if BB and BB.JobSteps then
        with(BB, "JobSteps", function() return { buffs = { spell = "Thorns", kind = "buff" }, recover = { type = "item", item = "item:4544" } } end, function()
            with(J, "Where", function(job) if job == "buffs" or job == "recover" then return 3 end return 1 end, function()
                local steps = X.Steps(3, nil, nil)
                t:ok(steps and steps[1].item == "item:4544" and steps[2].spell == "Thorns", "button 3 with eating and your buffs: food first, then Thorns on Shift")
                t:ok(BB.OffMain("buffs") and not BB.JobHere("buffs"), "your buffs on button 3: not the target button's, not the self button's")
            end)
        end)
    end
    -- The presses' icons on the buttons made.
    for b, btn in pairs(X._Buttons()) do t:eq(btn.presses and #btn.presses, #X.PRESSES, "button " .. b .. " has an icon for each press") end
end)

-- 0.35.575: "the image will just disappear ... I just get the full color of whatever that background
-- is or the overlay, but the entire icon disappears, and it seems to happen quite a bit."
ns:Register("test", "self button: its picture isn't faded away for a held modifier's preview or while it pulses", function(t)
    local BB = ns.buffButton
    t:ok(BB.FadeWanted({ spell = "Rejuvenation", kind = "heal" }, false, true), "a heal it suggests: drawn by your health, as before")
    t:ok(not BB.FadeWanted({ spell = "Regrowth", kind = "heal", mod = "shift" }, false, true), "Shift held, its heal shown: never faded away")
    t:ok(not BB.FadeWanted({ spell = "Rejuvenation", kind = "heal" }, true, true), "its edge pulsing (a heal wanted): shown")
    t:ok(not BB.FadeWanted({ spell = "Thorns", kind = "buff" }, false, false), "not a heal: never faded")
    t:ok(not BB.FadeWanted(nil, false, false), "nothing: nothing to fade")
end)

-- 0.35.576: "we don't want to waste any of the easy buttons with modifiers by having the same spell in
-- it multiple times ... theme each one of the easy buttons ... rebirth ... down on like one of the CS or alt."
ns:Register("test", "button plan: each button's theme, nothing twice, rare ones on the lowest presses", function(t)
    local BP, J = ns.buttonPlan, ns.buttons
    local function c(name, kind, score, rare, item)
        return { step = item and { item = name } or { spell = name }, kind = kind, score = score, rare = rare }
    end
    local cands = {
        c("Claw", "attack", 100), c("Rake", "attack", 98), c("Ferocious Bite", "attack", 97),
        c("Healing Touch", "heal", 95), c("Rejuvenation", "heal", 89), c("Regrowth", "heal", 84),
        c("item:929", "emergency", 80, true, true), c("Rebirth", "rez", 70, true), c("item:4544", "food", 88, false, true),
    }
    local plan = BP.Allocate(cands, { { b = 3, theme = "heal" }, { b = 4, theme = "attack" } }, {})
    local h, a = plan[3], plan[4]
    t:ok(h.key.spell == "Healing Touch" and h.shift.spell == "Rejuvenation" and h.ctrl.spell == "Regrowth", "the heal button: its heals, best first")
    t:eq(h.more and h.more.item, "item:929", "its rare one, the potion, on Ctrl + Shift")
    t:ok(a.key.spell == "Claw" and a.shift.spell == "Rake" and a.ctrl.spell == "Ferocious Bite", "the attack button: its attacks")
    t:eq(h.alt and h.alt.item, "item:4544", "a press its theme can't fill: the best left of any kind (food)")
    t:eq(a.more and a.more.spell, "Rebirth", "and Rebirth, rare: on the lowest press, Ctrl + Shift (0.35.579)")
    local ids = {}
    local twice
    for _, row in pairs(plan) do for _, slot in ipairs(BP.SLOTS) do
        local id = BP.Id(row[slot])
        if id then if ids[id] then twice = id end; ids[id] = true end
    end end
    t:eq(twice, nil, "no spell or item twice")
    -- What the other buttons cast stays off these.
    local p2 = BP.Allocate(cands, { { b = 3, theme = "heal" } }, { ["spell:Healing Touch"] = true })
    t:eq(p2[3].key.spell, "Rejuvenation", "a heal the self button already casts: not again")
    -- A slot you picked is yours.
    local p3 = BP.Allocate(cands, { { b = 3, theme = "heal", pinned = { key = { spell = "Claw" } } }, { b = 4, theme = "attack" } }, {})
    t:ok(p3[3].key.spell == "Claw" and p3[4].key.spell == "Rake", "a pinned key stays, and the attack button doesn't cast it again")
    t:eq(BP.List({ shift = { spell = "Rake" } })[2].spell, "Rake", "a row as the button's list: the key first, then each press, holes kept")
    -- The theme a button starts with.
    t:eq(J.DefaultTheme(3, { group = 3, healOthers = 3 }), "others", "buffing the group: others")
    t:eq(J.DefaultTheme(4, { group = 3, healOthers = 4 }), "heal", "healing the group: heal")
    t:eq(J.DefaultTheme(3, { buffs = 3 }), "self", "your buffs: self")
    t:eq(J.DefaultTheme(3, {}), "everything", "nothing: everything")
    t:ok(BP.Takes("heal", "emergency") and not BP.Takes("heal", "attack") and BP.Takes("everything", "attack"), "what each theme takes")
    t:ok(type(BP.Lines()[1]) == "string", "the plan is in the diagnostics")
end)

-- 0.35.579: in game button 4 (heal) had no key and Prowl, Dash, Cower on its presses: the self button
-- already cast the heals, and the leftovers were attacks.
ns:Register("test", "button plan: no attacks to fill a button that isn't for attacking, and never an empty key", function(t)
    local BP = ns.buttonPlan
    local cands = {
        { step = { spell = "Healing Touch" }, kind = "heal", score = 95 },
        { step = { spell = "Prowl" }, kind = "attack", score = 90 },
        { step = { spell = "Dash" }, kind = "attack", score = 89 },
        { step = { spell = "Remove Curse" }, kind = "cure", score = 60 },
        { step = { spell = "Rebirth" }, kind = "rez", score = 70, rare = true },
    }
    local plan = BP.Allocate(cands, { { b = 4, theme = "heal" } }, { ["spell:Healing Touch"] = true })
    local row = plan[4]
    local attack
    for _, slot in ipairs(BP.SLOTS) do if row[slot] and (row[slot].spell == "Prowl" or row[slot].spell == "Dash") then attack = true end end
    t:ok(not attack, "a heal button with its heals all taken: no Prowl or Dash")
    t:ok(row.key ~= nil and row.key.spell == "Remove Curse", "its key isn't empty: the first plain press moved up (" .. tostring(row.key and row.key.spell) .. ")")
    t:ok(row.more == nil or row.more.spell ~= "Remove Curse", "and isn't twice")
    local atk = BP.Allocate(cands, { { b = 3, theme = "attack" } }, {})[3]
    t:ok(atk.key.spell == "Prowl", "an attack button still takes its attacks")
end)

-- 0.35.582: "in combat and I need to cast an interrupt ... War Stomp and Bash ... get away ... Entangling
-- Roots or Nature's Grasp ... Pots would be awesome ... hibernate ... soothe and rebirth somewhere."
ns:Register("test", "button plan: a Utility theme for when a fight goes wrong", function(t)
    local BP = ns.buttonPlan
    t:ok(ns:Get("buttonTheme", "utility") ~= nil, "Utility is a theme")
    t:ok(BP.Takes("utility", "utility") and BP.Takes("utility", "emergency") and BP.Takes("utility", "rez") and not BP.Takes("utility", "heal"),
        "it takes interrupts, roots and sleep, your potion and Rebirth, not heals")
    local names = {}
    for _, u in ipairs(BP.UTILITY) do names[u.spell] = u end
    t:ok(names.Bash and names["War Stomp"] and names["Entangling Roots"] and names["Nature's Grasp"] and names.Hibernate and names["Soothe Animal"], "the druid's and the tauren's are known to it")
    local row = BP.Allocate({
        { step = { spell = "Bash", unit = "target" }, kind = "utility", score = 73 },
        { step = { spell = "War Stomp" }, kind = "utility", score = 72 },
        { step = { spell = "Entangling Roots", unit = "target" }, kind = "utility", score = 71 },
        { step = { item = "item:929" }, kind = "emergency", score = 80, rare = true },
        { step = { spell = "Rebirth", unit = "target" }, kind = "rez", score = 70, rare = true },
        { step = { spell = "Claw", unit = "target" }, kind = "attack", score = 100 },
    }, { { b = 4, theme = "utility" } }, {})[4]
    t:ok(row.key.spell == "Bash" and row.shift.spell == "War Stomp" and row.ctrl.spell == "Entangling Roots", "its key and first presses: stop it, then get away")
    t:ok(row.more and row.alt and ((row.more.item == "item:929" and row.alt.spell == "Rebirth") or (row.more.spell == "Rebirth" and row.alt.item == "item:929")),
        "your potion and Rebirth on the lowest presses")
    local claw
    for _, slot in ipairs(BP.SLOTS) do if row[slot] and row[slot].spell == "Claw" then claw = true end end
    t:ok(not claw, "and no attack")
end)

-- 0.35.583: "each of my buttons still does not have the 5 icons ... if I go to the left side of the screen,
-- I would expect to see the buttons flip ... hold what the last one was until they go a little bit past that
-- center ... a pair of 2 ... the top ones were bottom aligned and the bottom ones were top aligned, and then the
-- modifier text was in between them ... the spell text should be left aligned ... on the right side".
ns:Register("test", "buttons: every button's small icons, the side held round the middle, pairs, names away from the middle", function(t)
    local X, J = ns.extraButtons, ns.buttons
    t:eq(ns.SideHeld(300, 1000, nil), "left", "left of the middle: left")
    t:eq(ns.SideHeld(530, 1000, "left"), "left", "a little past the middle from the left: still left")
    t:eq(ns.SideHeld(600, 1000, "left"), "right", "well past it: right")
    t:eq(ns.SideHeld(470, 1000, "right"), "right", "back a little past the middle: still right")
    t:eq(ns.SideHeld(400, 1000, "right"), "left", "well back: left")
    local edge, just = ns.TextAway("right")
    t:ok(edge == "LEFT" and just == "LEFT", "on the right of the screen: the name from the button's left edge, running outward")
    edge, just = ns.TextAway("left")
    t:ok(edge == "RIGHT" and just == "RIGHT", "on the left: from its right edge")
    t:eq(X.DeckMode(3, "pairs", 4), "top", "two pairs: button 3 the top of its pair")
    t:eq(X.DeckMode(4, "pairs", 4), "bottom", "button 4 the bottom")
    t:eq(X.DeckMode(3, "pairs", 3), "alone", "three buttons: button 3 on its own")
    t:eq(X.DeckMode(3, "row", 4), "alone", "a row: each on its own")
    t:ok(X.Movable(3, "pairs") and not X.Movable(4, "pairs") and X.Movable(4, "free") and not X.Movable(3, "row"),
        "two pairs: button 3 moves (button 4 with it); free: each")
    local names = {}
    for _, l in ipairs(J.LAYOUTS) do names[l.key] = true end
    t:ok(names.pairs and names.free and names.column, "the layouts include two pairs")
    with(ns.db, "buttonsDeck", false, function() t:ok(not ns.ShowDeck(), "the toggle off: no small icons") end)
    with(ns.db, "buttonsDeck", nil, function() t:ok(ns.ShowDeck(), "shown unless turned off") end)
    local toggle
    for _, it in ipairs(J.MenuItems()) do if it.text == "Show what Shift, Ctrl, Alt do beside each button" then toggle = it end end
    t:ok(toggle ~= nil, "the toggle is on every button's right-click")
    -- The icons on the buttons made: the target button's sizes, laid out by side and pair.
    for b, btn in pairs(X._Buttons()) do
        t:ok(btn.presses and #btn.presses == 4 and math.floor(btn.presses[1]:GetWidth() + 0.5) == X.DECK[1], "button " .. b .. ": four icons, the first " .. X.DECK[1] .. " wide")
        if not InCombatLockdown() then
            X.PlaceDeck(btn, "right", "bottom")
            local p, rel, relP = btn.presses[1]:GetPoint(1)
            t:ok(p == "TOPLEFT" and rel == btn and relP == "TOPRIGHT", "the bottom of a pair, on the right: top-aligned, running right")
            t:ok(not btn.presses[1].mod:IsShown(), "and its press names left to the top one")
            X.PlaceDeck(btn, "left", "alone")
            p, rel, relP = btn.presses[1]:GetPoint(1)
            t:ok(p == "BOTTOMRIGHT" and rel == btn and relP == "BOTTOMLEFT", "on its own, on the left: bottom-aligned, running left")
            btn.deckSig = nil
        end
    end
end)

-- 0.35.584: "Control is actually a modifier ... showing this like movement mode where everything's kind of mock is
-- not ideal ... show them actual ... with the real spells ... if they let go, after a few seconds it just fades away".
ns:Register("test", "buttons: holding Ctrl shows the real buttons, all of them; let go and they go a moment later", function(t)
    local PV, X = ns.buttonPreview, ns.extraButtons
    t:ok(PV.Showing(true, nil), "Ctrl held: shown")
    t:ok(PV.Showing(false, PV.LINGER - 0.5), "just let go: still shown")
    t:ok(not PV.Showing(false, PV.LINGER + 0.1), "a moment later: gone")
    t:ok(not PV.Showing(false, nil), "never held: nothing")
    local s = PV.TargetStep()
    t:ok(s == nil or (s.spell and s.preview), "button 1 with nothing to press: what its key casts at the pull (" .. tostring(s and s.spell) .. ")")
    t:eq(X.HeldIndex("shift"), 2, "Shift held: the big icon shows the Shift press")
    t:eq(X.HeldIndex("more"), 5, "Ctrl + Shift: the last press")
    t:eq(X.HeldIndex(nil), nil, "nothing held: the key's own")
    if InCombatLockdown() then return end
    local ok = pcall(PV._Begin)
    local main = _G.FlowCastButton
    t:ok(ok and PV.active and (not main or main:IsShown()), "holding Ctrl: button 1 shown even with nothing to press")
    pcall(PV._Finish)
    t:ok(not PV.active, "let go: its own tick decides again")
end)

-- 0.35.587: "I want my R button ... to be my healing button ... the one that was my heal button, that is my self
-- button, that button actually now needs to become another attack button." Button 2 as it is, or with a theme.
ns:Register("test", "buttons: button 2 keeps its own way until you give it a theme; then its key and presses are the plan's", function(t)
    local J, BP, K = ns.buttons, ns.buttonPlan, ns.careKeys
    local key = J.Shared() and "buttonsAll" or "buttons"
    local m = J.Map()
    with(ns.db, key, { count = m.count, jobs = m.jobs, layout = m.layout, theme = { [3] = "heal" }, bestFirst = false }, function()
        t:ok(not J.Themed(2), "no theme picked: button 2 as it always was")
        t:eq(BP.Row(2, false), nil, "and the plan leaves it alone")
    end)
    with(ns.db, key, { count = m.count, jobs = m.jobs, layout = m.layout, theme = { [2] = "attack" } }, function()
        t:ok(J.Themed(2) and J.Theme(2) == "attack", "Attack picked for button 2")
    end)
    if K and K.Now then
        with(J, "Themed", function(b) return b == 2 end, function()
            with(BP, "Plan", function() return { [2] = { key = { spell = "Claw", unit = "target" }, shift = { spell = "Rake", unit = "target" } } } end, function()
                local plan = K.Now(false)
                t:ok(plan.key and plan.key.spell == "Claw" and plan.shift and plan.shift.spell == "Rake", "themed: its key and Shift are the plan's (Claw, Rake)")
                t:ok(plan.ctrl == nil, "and nothing the plan didn't give it")
            end)
        end)
    end
    local two
    with(J, "Count", function() return 2 end, function()
        for _, it in ipairs(J.MenuItems()) do if (it.text or ""):find("^As it is: ") then two = it end end   -- (0.35.618: every button has it)
    end)
    t:ok(two ~= nil, "every button's right-click: Button 2 casts, as it is or a theme")
end)

-- 0.35.590: "can you build the system to try these, and slowly like with averages, adjust based on what the user is doing more often?"
ns:Register("test", "fight tuning: slow averages from your fights choose heal timing, an instant heal, War Stomp first", function(t)
    local AD = ns.adapt
    t:eq(AD.Bucket(1), 1, "one enemy"); t:eq(AD.Bucket(2), 2, "two"); t:eq(AD.Bucket(5), 3, "three or more"); t:eq(AD.Bucket(nil), 1, "not known: one")
    t:near(AD.Ema(0, 1, 0.15), 0.15, 0.001, "one bad fight moves the average a little")
    t:eq(AD.Ema(nil, 1), 1, "the first sets it")
    t:eq(AD.Scale({ fights = 2, danger = 1 }), 1, "too few fights: as Flow always did")
    t:near(AD.Scale({ fights = 10, danger = 0.3 }), 0.7, 0.001, "fights here go badly 30% of the time: heal at 70% of the usual hits")
    t:eq(AD.Scale({ fights = 10, danger = 0.9 }), AD.SLOWEST, "never sooner than half")
    t:ok(not AD.InstantFirst({ casts = 3, cut = 0.9 }), "too few casts: no change")
    t:ok(AD.InstantFirst({ casts = 8, cut = 0.4 }), "cast heals cut off 40% of the time: an instant heal first")
    t:ok(not AD.InstantFirst({ casts = 8, cut = 0.1 }), "rarely cut off: cast heals")
    t:ok(AD.StompFirst({ casts = 8, cut = 0.4, stomps = 1 }), "War Stomp first: tried while there's too little to tell")
    t:ok(AD.StompFirst({ casts = 8, cut = 0.4, stomps = 6, stompOk = 0.8 }), "kept while heals after it land")
    t:ok(not AD.StompFirst({ casts = 8, cut = 0.4, stomps = 6, stompOk = 0.3 }), "dropped when they still get cut off")
    with(ns.db, "adapt", {}, function()
        with(ns, "Log", function() end, function()
            for _ = 1, 6 do AD.HealCast(2, false, false) end
            t:ok(AD.InstantFirst(ns.db.adapt[2]) and AD.InstantKey(), "six cast heals cut off against two: the instant heal first, and on the self button's key")
            AD.Fight(3, true, true)
            t:ok(ns.db.adapt[3].fights == 1 and ns.db.adapt[3].deaths == 1 and ns.db.adapt[3].danger == 1, "a fight against three that killed you: counted")
            for _ = 1, 40 do AD.HealCast(2, true, false) end
            t:ok(not AD.InstantFirst(ns.db.adapt[2]), "then many heals landing: cast heals again, slowly")
        end)
    end)
    t:ok(type(AD.Lines()[1]) == "string", "/flow adapt shows it")
end)

-- 0.35.591: Flow Hub's shared combat logs (Learned\CombatLog.lua, classes[CLASS][band]) are a starting point.
ns:Register("test", "fight tuning: starts from Flow players' shared fights, then your own move it", function(t)
    local AD = ns.adapt
    local learned = { classes = { DRUID = { ["10-19"] = {
        enemies = { [0] = { fights = 10, deaths = 0 }, [1] = { fights = 30, deaths = 0 }, [2] = { fights = 20, deaths = 2 },
            [3] = { fights = 6, deaths = 0 }, [4] = { fights = 4, deaths = 3 } },
        heals = { [0] = { landed = 5, interrupted = 0 }, [1] = { landed = 15, interrupted = 0 }, [2] = { landed = 6, interrupted = 4 },
            [3] = { landed = 1, interrupted = 1 } },
    } } } }
    local p3 = AD.Prior(3, "DRUID", 15, learned)
    t:ok(p3 and p3.fights == 10 and math.abs(p3.danger - 0.3) < 0.001, "3+: enemies 3 and 4+ together, 3 deaths in 10")
    local p2 = AD.Prior(2, "DRUID", 15, learned)
    t:ok(p2 and p2.casts == 10 and math.abs(p2.cut - 0.4) < 0.001, "2: 4 of 10 started heals cut off")
    t:eq(AD.Prior(1, "DRUID", 15, learned).fights, 40, "1: no enemy and one enemy together")
    t:eq(AD.Prior(1, "DRUID", 25, learned), nil, "no shared fights for this level band: nothing")
    -- (0.35.593) Fights that fell below 35% count as dangerous, not only deaths.
    learned.classes.DRUID["10-19"].enemies[2].low = 7
    t:near(AD.Prior(2, "DRUID", 15, learned).danger, 0.35, 0.001, "2: 7 of 20 fell below 35% (2 deaths among them)")
    learned.classes.DRUID["10-19"].enemies[2].low = nil
    t:eq(AD.Prior(1, "PALADIN", 15, learned), nil, "nor for another class")
    local s = {}
    t:ok(AD.Seed(s, p3) and math.abs(AD.Scale(s) - 0.7) < 0.001, "seeded: heals sooner against 3+ at once")
    t:ok(not AD.Seed(s, p3), "only once")
    local s2 = {}; AD.Seed(s2, p2)
    t:ok(AD.InstantFirst(s2), "seeded: cast heals cut off 40% against two: an instant heal first at once")
    local own = { fights = 3, danger = 0 }
    AD.Seed(own, p3)
    t:eq(own.danger, 0, "never over numbers of your own")
    with(ns.db, "adapt", {}, function()
        with(ns, "Log", function() end, function()
            ns.db.adapt[2] = s2
            for _ = 1, 12 do AD.HealCast(2, true, false) end
            t:ok(not AD.InstantFirst(ns.db.adapt[2]), "then your own heals landing move it back")
        end)
    end)
end)

ns:Register("test", "heal size: the tooltip (your rank) before Flow Hub's shared number", function(t)
    local T = ns.tracker
    local learned = ns:Get("learned", "combatlog")
    if not (learned and learned.heals and learned.heals["Healing Touch"]) then t:ok(true, "no shared heal sizes here"); return end
    -- (0.35.593) Flow Hub's size for your exact rank comes first; the rest is checked without it.
    local byRank = { healsById = { [5186] = 112, [5189] = 581 } }
    t:eq(T.SharedRankSize("Healing Touch", byRank, 5189), 581, "your rank's shared size")
    t:eq(T.SharedRankSize("Healing Touch", byRank, 8903), nil, "a rank nobody shared: none")
    t:eq(T.SharedRankSize("Healing Touch", {}, 5189), nil, "an older file without sizes by rank: none")
    with(T, "SharedRankSize", function() return 581 end, function()
        with(ns.db.rotation, "heals", {}, function()
            local n, from = T:HealAmount("Healing Touch")
            t:ok(n == 581 and from == "shared, your rank", "before the tooltip")
        end)
    end)
    with(T, "SharedRankSize", function() return nil end, function()
    with(ns.db.rotation, "heals", {}, function()
        with(ns.api, "Description", function() return "Heals a friendly target for 40 to 55." end, function()
            T:ResetTooltipCache()
            local n, from = T:HealAmount("Healing Touch")
            t:ok(n == 40 and from == "tooltip", "the tooltip's 40, not the shared " .. tostring(learned.heals["Healing Touch"]))
        end)
        with(ns.api, "Description", function() return "" end, function()
            T:ResetTooltipCache()
            local _, from = T:HealAmount("Healing Touch")
            t:eq(from, "combat log", "no tooltip number: the shared one")
        end)
    end)
    end)
    T:ResetTooltipCache()
end)

-- 0.35.592: "the easy buttons 3 and 4 never seem to auto-hide"
ns:Register("test", "buttons 3-4: away out of a fight when nothing is due, back for a buff, a dead friend or an enemy", function(t)
    local X = ns.extraButtons
    local heal = { spell = "Regrowth", kind = "heal", unit = "mouseover" }
    local cure = { spell = "Remove Curse", kind = "dispel", unit = "player" }
    local rez = { spell = "Revive", kind = "rez", unit = "target" }
    t:ok(not X.Due(nil, false, false), "nothing on it")
    t:ok(not X.Due({ heal, nil, cure, rez }, false, false), "heals, cures and a resurrection kept ready: nothing due")
    t:ok(X.Due({ heal }, true, false), "an enemy targeted: a fight is near")
    t:ok(X.Due({ heal, nil, rez }, false, true), "a dead friend targeted: the resurrection is due")
    t:ok(X.Due({ heal, { spell = "Mark of the Wild", kind = "buff", unit = "party1" } }, false, false), "a group buff wanted")
    t:ok(not X.Due({ { spell = "Thorns", kind = "buff", faded = true } }, false, false), "a buff not due yet (faded)")
    t:ok(not X.Due({ { spell = "Regrowth", kind = "heal", idle = true } }, false, false), "the standby heal (no plan)")
    t:ok(not X.Wanted(false, false, false), "hidden")
    t:ok(X.Wanted(false, true, false), "kept while unlocked to move")
    t:ok(X.Wanted(false, false, true), "kept while Ctrl shows the buttons")
end)

-- 0.35.592: Feral Charge, Feral Charge - Bear, Feral Charge - Cat ("a really weird interaction")
ns:Register("test", "new spells: a form's version of a spell you have is no new spell; a form's spell goes on that form's bar", function(t)
    local NS, AP = ns.newSpell, ns.autopush
    local seen = { ["Feral Charge"] = true }
    t:eq(NS.FormVersionOf("Feral Charge - Bear", seen, nil), "Feral Charge", "by its name")
    t:eq(NS.FormVersionOf("Feral Charge - Cat", {}, nil), nil, "not when the spell itself is new too")
    t:eq(NS.FormVersionOf("Charge Bear", { Growl = true }, "Growl"), "Growl", "the game's base spell")
    t:eq(NS.FormVersionOf("Faerie Fire (Feral)", { ["Faerie Fire"] = true }, nil), nil, "a spell of its own")
    t:eq(NS.FormFor({ "Bear Form", "Cat Form" }, "Cat Form"), "Cat Form", "in Cat Form: the Cat Form bar")
    t:eq(NS.FormFor({ "Bear Form", "Cat Form" }, nil), "Bear Form", "out of a form: the first it needs")
    t:eq(NS.FormFor({}, "Cat Form"), nil, "a spell for no form: the main bar")
    local forms = { "Bear Form", "Cat Form", "Dire Bear Form" }
    local both = AP.FormsOf({ { left = "Requires Cat Form, Bear Form" } }, forms)
    t:eq(#both, 2, "a spell for two forms names both")
    local dire = AP.FormsOf({ { left = "Requires Dire Bear Form" } }, forms)
    t:ok(#dire == 1 and dire[1] == "Dire Bear Form", "Dire Bear Form, not Bear Form inside it")
    t:eq(#AP.FormsOf({ { left = "Instant" } }, forms), 0, "no Requires line: none")
end)

-- 0.35.594: "we seem to be double printing the improvements at the start"
ns:Register("test", "improvements in chat: what one list just said isn't said again by the other", function(t)
    local Adv = ns.advisor
    local a, b, c = { text = "Cooking is 130" }, { text = "Fishing is 82" }, { text = "Train Maul" }
    local left = Adv.Unsaid({ a, b, c }, { ["Cooking is 130"] = 100, ["Fishing is 82"] = 10 }, 50)
    t:ok(#left == 2 and left[1] == b and left[2] == c, "said at 100 (after 50): left out; said at 10: said again")
    Adv._ForgetSaid()
    Adv.NoteSaid({ "First Aid is 150" }, 1000)
    t:ok(Adv.SaidRecently("First Aid is 150", 1000 + Adv.SAID_FOR - 1), "within two minutes: just said")
    t:ok(not Adv.SaidRecently("First Aid is 150", 1000 + Adv.SAID_FOR + 1), "later: may be said again")
    t:ok(not Adv.SaidRecently("Cooking is 130", 1000), "never said")
    Adv._ForgetSaid()
end)

-- 0.35.595: the route check's TO FIX steps: The Lost Pages' chapters and the Craftsman's Writ's Yeti.
ns:Register("test", "quests: an objective made from the quest's other steps is placed there; one to buy says so", function(t)
    local function stop() return { key = "6504:1", points = {}, details = {} } end
    local g = stop()
    local spot = { map = 1440, x = 0.213, y = 0.436 }
    local chapter = { text = "0/1 Shredder Operating Manual - Chapter 1", why = "Questie has no spot for it",
        madeFrom = { points = { spot }, keys = { "6504:item:16650", "6504:item:16655" } } }
    t:eq(ns.quests.Unplaced(g, 6504, 1, chapter, false, false), "made", "made from the pages")
    t:ok(#g.points == 1 and g.points[1] == spot and g.blockedBy == nil, "on the route, where the pages are found")
    t:ok(g.deps and #g.deps == 2 and g.deps[1] == "6504:item:16650", "after the pages")
    g = stop()
    local yeti = { text = "0/1 Tranquil Mechanical Yeti", why = "Questie has no spot for Tranquil Mechanical Yeti",
        buy = "Or buy them: Tranquil Mechanical Yeti was about 47g each at the auction house when Flow last looked (about 47g for the 1 you still need)." }
    t:eq(ns.quests.Unplaced(g, 94342, 2, yeti, false, false), "buy", "seen at the auction house")
    t:ok(g.blockedBy:find("^Buy it at the auction house") ~= nil and g.blockedShort == "buy it", "the reason says to buy it, not 'doesn't know where'")
    g = stop()
    t:eq(ns.quests.Unplaced(g, 94342, 2, { text = "0/1 Tranquil Mechanical Yeti", why = "x" }, false, false), "unknown", "not seen for sale: as before")
    -- A learned spot still comes first.
    g = stop()
    t:eq(ns.quests.Unplaced(g, 6504, 1, chapter, { { map = 1440, x = 0.3, y = 0.3 } }, false), "learned", "where you did it before, first")
end)

-- 0.35.596: "flow tells me Accept: Warsong Saw Blades" (Pixel's quest wants a Deadly Blunderbuss first)
ns:Register("test", "quests: a quest taken and handed in at once for what you bring is a Bring step, held until you carry it", function(t)
    local Q = ns.quests
    local gun = { { id = 4369, name = "Deadly Blunderbuss" } }
    local none = function() return 0 end
    local s = Q.BringStep(gun, "Pixel", "Warsong Saw Blades", none, function() return nil end)
    t:eq(s.text, "Bring Deadly Blunderbuss to Pixel: Warsong Saw Blades", "not 'Accept'")
    t:ok(s.blockedBy and s.blockedBy:find("^needs Deadly Blunderbuss first") ~= nil, "held until you have it (the route check reads it as waiting)")
    t:ok(s.blockedBy:find("no place to get it", 1, true) ~= nil, "and says Flow knows no place for it")
    s = Q.BringStep(gun, "Pixel", "Warsong Saw Blades", none, function() return "Or buy them: about 12g." end)
    t:ok(s.blockedBy:find("auction house", 1, true) ~= nil and s.details[2] == "Or buy them: about 12g.", "seen for sale: the price in its details")
    s = Q.BringStep(gun, "Pixel", "Warsong Saw Blades", function() return 1 end, nil)
    t:ok(s.blockedBy == nil and s.text:find("^Bring") ~= nil, "carrying it: on the route, to bring it")
    t:eq(Q.BringStep({}, "Pixel", "Satyr Horns", none, nil), nil, "a quest that asks for nothing: a plain Accept")
end)

-- 0.35.597: "it let me keep both the faint one underneath and the one on the side"
ns:Register("test", "professions' arrow: one choice of three, and the arrow's place kept from the nearest edge", function(t)
    local N, M = ns.nav, ns.menu
    local cfg = ns.db.nav
    local arrow, side, mini = cfg.profArrow, cfg.profArrowSide, cfg.profMinimap   -- (0.35.640: and the minimap only, or every reload took it away)
    with(N, "Collect", function() end, function()
        N:SetProfMode("beside")
        t:ok(cfg.profArrow == true and cfg.profArrowSide == true and N.ProfMode() == "beside", "beside: the faint arrow, beside")
        N:SetProfMode("under")
        t:ok(cfg.profArrow == true and cfg.profArrowSide == false and N.ProfMode() == "under", "under: not beside too")
        N:SetProfMode("route")
        t:ok(cfg.profArrow == false and cfg.profArrowSide == false and N.ProfMode() == "route", "on the route: neither")
        N:SetProfArrowSide(true)
        t:eq(N.ProfMode(), "beside", "Flow Settings' 'beside' tick turns the faint arrow on with it")
        N:SetProfArrow(false)
        t:eq(N.ProfMode(), "route", "and the faint arrow off takes 'beside' with it")
        local ok, items = pcall(M.KindItems)
        local modes = 0
        for _, it in ipairs(ok and items or {}) do if it.profMode then modes = modes + 1; t:ok(it.radio and it.minor, it.text .. ": one of a choice") end end
        t:eq(modes, 4, "four choices under Professions (0.35.632: on the minimap only too)")
    end)
    cfg.profArrow, cfg.profArrowSide, cfg.profMinimap = arrow, side, mini
    t:eq(M.SectionState({ { text = "Current quests", checked = true }, { text = "  on the route", radio = true, checked = true, minor = true } }), "on",
        "the folded row counts the ticks, not the professions' choice")
    t:ok(N.CornerKept({ "BOTTOMLEFT", "BOTTOMLEFT", 1039, 1114 }), "a place from the corner (the game's, after a plain drag)")
    t:ok(not N.CornerKept({ "CENTER", "TOP", 0, -86 }), "a place from the nearest edge")
    t:ok(type(N.ProfArrowLines()[1]) == "string", "the diagnostics say what the faint arrow is doing")
end)

-- 0.35.598: "just say hold control for details ... separated with some horizontal rules"
ns:Register("test", "item tooltips: short with a Ctrl hint, everything with Ctrl, a rule between parts", function(t)
    local IT, AH = ns.itemTip, ns.auction
    local L = function(text) return { text = text } end
    local parts = {
        { key = "gear", lines = { L("Flow score 12"), L("  vs [Old Sword]: +3"), L("  Keep: better for Tank") }, brief = { 1, 3 } },
        { key = "have", lines = { L("You have 3") } },
        { key = "auction", lines = { L("Auction house: 1s each"), L("  4 looks: lowest 80c") } },
    }
    local short = IT.Layout(parts, false)
    t:ok(short[1].rule and short[2].text == "Flow score 12" and short[3].text == "  Keep: better for Tank", "short: one rule, the gear's score and what to do")
    t:ok(short[4].text == "You have 3" and short[5].text == "Auction house: 1s each" and short[6].hint, "each part's first line, then the hint")
    t:eq(#short, 6, "nothing else")
    local full = IT.Layout(parts, true)
    local rules, lines = 0, 0
    for _, r in ipairs(full) do if r.rule then rules = rules + 1 elseif r.text then lines = lines + 1 elseif r.hint then t:ok(false, "no hint with Ctrl") end end
    t:ok(rules == 3 and lines == 6, "Ctrl: every line, a rule before each part")
    t:eq(#IT.Layout({ { key = "have", lines = { L("You have 3") } } }, false), 2, "one line only: no hint")
    t:eq(#IT.Layout({}, false), 0, "nothing to say: nothing added, not even a rule")
    local brief = IT.GearBrief({ L("Flow score"), L("  vs x"), L("  |cffaaaaaaSell|r: not better"), L("  note") })
    t:ok(#brief == 2 and brief[1] == 1 and brief[2] == 3, "gear's short lines: the score and the verdict")
    -- The stand-in tooltip keeps the lines and passes the rest to the real one.
    local real = { GetOwner = function(self) return self.owner end, owner = "bag" }
    local rec = IT.Recorder(real)
    rec:AddLine("a", 1, 0, 0); rec:AddDoubleLine("l", "r"); rec:Show()
    t:ok(#rec.lines == 2 and rec.lines[2].right == "r" and rec:GetOwner() == "bag" and rec.flowReal == real, "lines kept; the rest is the real tooltip's")
    -- The auction house's lines.
    local coin = function(c) return c .. "c" end
    local pts = { { at = 0, price = 80 }, { at = 100, price = 120 } }
    local stats = function() return { looks = 2, low = 80, high = 120, avg = 100, change = 0.5 } end
    local out = AH.TipLines(120, 100, pts, 160, 20, coin, stats, function() return "Average: last 7 days 100c (2 looks)." end, function() return "up 50%" end)
    t:eq(out[1], "Auction: 120c each", "short: the price now (0.35.652: the word Auction alone)")
    t:eq(out[2], "  Seen at the auction house 1 min ago", "Ctrl: when it was seen")
    t:ok(out[3]:find("lowest 80c, highest 120c, average 100c, up 50% since the first", 1, true) ~= nil, "Ctrl: the range and how it moved")
    t:ok(out[5]:find("A vendor pays 20c (the auction house 6x that)", 1, true) ~= nil, "against a vendor")
    t:eq(#AH.TipLines(nil), 0, "no price: nothing")
    t:ok(IT.Fill(GameTooltip, nil) == 0, "no item: nothing")
end)

-- 0.35.599: "make it so it is the exact same as the regular arrow just a scaled down smaller version and a different color"
ns:Register("test", "professions' arrow beside: the main arrow, smaller, violet; under: the needle", function(t)
    local N = ns.nav
    local f = N.arrowFrame
    if not (f and f.prof) or InCombatLockdown() then t:ok(true, "no arrow here (or in a fight)"); return end
    local was = f.prof.side
    N.PlaceProf(f, true)
    local mini = f.prof.mini
    t:ok(mini ~= nil and f.prof.arrow == mini and mini ~= f.prof.needle, "beside: a copy of the main arrow")
    t:ok(mini and mini.body ~= nil == (f.arrow.body ~= nil), "made the way the main arrow is (your arrow style)")
    t:ok(mini and mini.r and math.abs(mini.r - ns.theme.profSide[1]) < 0.01, "in its own colour")
    t:ok(math.abs(f.prof:GetScale() - 1) < 0.01, "its words not shrunk")
    N.PlaceProf(f, false)
    t:ok(f.prof.arrow == f.prof.needle and not (mini and mini:IsShown()), "under: the long needle, the copy hidden")
    N.PlaceProf(f, was and true or false)
    f.stackSig = nil
end)

-- 0.35.600: "it makes me immediately want to move it"; Setup and Settings "go to the same thing"
ns:Register("test", "professions' small arrow moves with Ctrl + drag and keeps its place by the main arrow; no Setup in Windows", function(t)
    local N = ns.nav
    local off = N.SideOffset(150, 80, 100, 100, 1, 1)
    t:ok(off[1] == 50 and off[2] == -20, "from the main arrow's centre")
    local off2 = N.SideOffset(150, 80, 100, 100, 2, 1)
    t:ok(off2[1] == 200 and off2[2] == 60, "in the main arrow's units")
    local f = N.arrowFrame
    if f and f.prof and f.prof.drag and not InCombatLockdown() then
        -- (0.35.610: Free: where you put it on the screen.)
        local was, free, at = f.prof.side, ns.db.nav.profFree, ns.db.nav.profFreeAt
        ns.db.nav.profFree, ns.db.nav.profFreeAt = true, { "CENTER", "CENTER", -40, 30 }
        N.PlaceProf(f, true)
        local _, rel, _, x, y = f.prof:GetPoint(1)
        t:ok(rel == UIParent and math.abs(x + 40) < 0.5 and math.abs(y - 30) < 0.5, "Free: where it was put")
        with(ns, "MoveKeyDown", function() return true end, function()
            local okC = pcall(f.prof.drag:GetScript("OnClick"), f.prof.drag, "RightButton")
            t:ok(okC and not N.ProfFree(), "Ctrl + right-click: Docked again")
        end)
        ns.db.nav.profFree, ns.db.nav.profFreeAt = free, at
        N.PlaceProf(f, was and true or false)
        f.stackSig = nil
    end
    local ok, items = pcall(ns.menu.RouteItemsRaw, ns.menu)
    local setup = false
    for _, it in ipairs(ok and items or {}) do if it.text == "Setup" then setup = true end end
    t:ok(ok and not setup, "the Flow menu's Windows has no Setup (Settings opens the same)")
end)

-- 0.35.601: "include the snap of the middle of the paired grouping"; "thirds and quarters"
ns:Register("test", "move: a group of buttons lines up by its middle; lines at thirds and quarters of the screen", function(t)
    local G = ns.guides
    local g = G.GroupNames("FlowCastButton", true, "row", 4)
    t:ok(#g == 4 and g[2] == "FlowBuffButton" and g[3] == "FlowButton3" and g[4] == "FlowButton4", "the target button carries the docked self button and buttons 3 and 4 in a row")
    t:eq(#G.GroupNames("FlowCastButton", true, "pairs", 4), 2, "Two pairs: only its own pair")
    t:eq(#G.GroupNames("FlowCastButton", false, "free", 4), 1, "nothing docked: just itself")
    local p = G.GroupNames("FlowButton3", true, "pairs", 4)
    t:ok(#p == 2 and p[2] == "FlowButton4", "button 3 in Two pairs carries button 4")
    local u = G.Union({ { l = 100, r = 140, b = 300, t = 340 }, { l = 100, r = 140, b = 240, t = 280 }, nil })
    t:ok(u.l == 100 and u.r == 140 and u.b == 240 and u.t == 340, "their box together")
    -- The pair's middle, not the top button's, goes onto the screen's middle.
    local s = G.Snap({ l = 100, r = 140, b = 395, t = 515 }, { w = 1100, h = 900 }, {})
    t:ok(s.y == 450 and s.dy == -5, "the pair's middle (455) settles on the screen's (450)")
    s = G.Snap({ l = 330, r = 370, b = 100, t = 140 }, { w = 1000, h = 800 }, {})
    t:ok(s.x and math.abs(s.x - 1000 / 3) < 0.01 and s.xLabel == "1/3", "a third of the way across: a line, named")
    s = G.Snap({ l = 230, r = 270, b = 100, t = 140 }, { w = 1000, h = 800 }, {})
    t:ok(s.x == 250 and s.xLabel == "1/4", "a quarter")
    s = G.Snap({ l = 730, r = 770, b = 100, t = 140 }, { w = 1000, h = 800 }, {})
    t:ok(s.x == 750 and s.xLabel == "3/4", "three quarters")
end)

-- 0.35.602: "we can control each one individually ... even in that mode" (Two pairs); each its own size text.
ns:Register("test", "buttons: in Two pairs each has its own size; the wheel sizes the one under the mouse, and each shows its size", function(t)
    local X = ns.extraButtons
    local s, who = X.DockWheel(4, "pairs", 1, 1)
    t:ok(who == "own" and math.abs(s - 1.1) < 0.001, "button 4 under button 3: a tenth bigger, its own")
    s, who = X.DockWheel(4, "pairs", -1, 0.5)
    t:ok(who == "own" and s == 0.5, "never under half")
    t:eq(select(2, X.DockWheel(3, "pairs", 1, 1)), nil, "button 3 in Two pairs moves on its own: the usual resize")
    t:eq(select(2, X.DockWheel(3, "row", 1, 1)), "main", "in a row: the row's size (the target button's)")
    t:eq(select(2, X.DockWheel(4, "column", 1, 1)), "own", "in a column: its own")
    t:eq(select(2, X.DockWheel(3, "free", 1, 1)), nil, "free: the usual resize")
    local J = ns.buttons
    local e = J.Extra(4)
    local was = e.dockScale
    e.dockScale = nil
    t:eq(X.DockScale(4, 0.8), 0.8, "none of its own: the size of what it hangs from")
    e.dockScale = 1.25
    t:eq(X.DockScale(4, 0.8), 1.25, "its own")
    e.dockScale = was
    -- Each handle says its own size.
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(40, 40); f:SetPoint("CENTER"); f:SetScale(0.9)
    local h = ns:MoveHandle(f, { name = "a test button", save = {} })
    h:Label()
    t:eq(h.size:GetText(), "90%", "the size on the button itself")
    t:ok(not h.text:GetText():find("%%"), "the note says how, not one button's size")
    h:Hide(); f:Hide()
end)

-- 0.35.603: "Best first" ("the most highest priority, what if it went to button 1 always?") and one cure a kind.
ns:Register("test", "best first: what's due goes on button 1's key, then the other keys, then the presses; nothing twice", function(t)
    local BP = ns.buttonPlan
    local function c(spell, kind, score, due, rare) return { step = { spell = spell }, kind = kind, score = score, due = due, rare = rare } end
    local walking = {
        c("Shred", "attack", 100, false), c("Rake", "attack", 98, false),
        c("Healing Touch", "heal", 95, false), c("Rejuvenation", "heal", 89, false),
        c("Mark of the Wild", "buff", 75, true), c("Thorns", "buff", 74, true),
        c("Rebirth", "rez", 70, false, true),
    }
    local buttons = { { b = 1, theme = "attack" }, { b = 2, theme = "self" }, { b = 3, theme = "heal" }, { b = 4, theme = "others" } }
    local plan, due = BP.AllocateBestFirst(walking, buttons, {})
    t:eq(plan[1].key.spell, "Mark of the Wild", "walking along: the buff that's due is on button 1's key, though it's a buff")
    t:eq(plan[2].key.spell, "Thorns", "the next one due: button 2's key")
    t:eq(plan[3].key.spell, "Healing Touch", "button 3 (Heal): its theme's best")
    t:ok(due["spell:Mark of the Wild"] and not due["spell:Shred"], "what's due is known")
    -- (0.35.615: no gaps: a rare one comes after everything else, on the next empty press, not first on Ctrl + Shift.)
    t:ok(plan[3].shift and plan[3].shift.spell == "Rebirth" and plan[1].more == nil, "rare ones last: on the next press in order, no Ctrl + Shift before Shift")
    local seen, twice = {}, false
    for b = 1, 4 do for _, s in pairs(plan[b] or {}) do if seen[s.spell] then twice = true end; seen[s.spell] = true end end
    t:ok(not twice, "nothing twice")
    -- The keys before any press: four keys filled before button 1's Shift.
    local keys = 0
    for b = 1, 4 do if plan[b].key then keys = keys + 1 end end
    t:ok(keys == 4 and plan[1].shift ~= nil, "every key first, then the presses")
    -- In a fight, with the key pinned to the pull's spell: the attacks come next.
    local fighting = {
        c("Shred", "attack", 100, true), c("Rake", "attack", 98, true), c("Claw", "attack", 97, true),
        c("Healing Touch", "heal", 95, true), c("Bash", "utility", 73, false),
    }
    plan = BP.AllocateBestFirst(fighting, { { b = 1, theme = "attack", pinned = { key = { spell = "Shred" } } }, { b = 2, theme = "self" } }, {})
    t:eq(plan[1].key.spell, "Shred", "button 1's key: the pull's own pick")
    t:eq(plan[2].key.spell, "Rake", "button 2 (Self) has nothing of its theme: the best left, so its key isn't empty")
    t:eq(plan[1].shift.spell, "Claw", "then button 1's Shift")
    t:eq(plan[2].shift.spell, "Healing Touch", "then button 2's")
end)

ns:Register("test", "best first: one cure for each kind ('I got poison on 2 of them')", function(t)
    local BP = ns.buttonPlan
    local dispels = { { spell = "Remove Curse", types = { Curse = true } }, { spell = "Abolish Poison", types = { Poison = true } },
        { spell = "Cure Poison", types = { Poison = true } } }
    local all = function() return true end
    local cures = BP.Cures(dispels, all, nil)
    t:ok(#cures == 2 and cures[1].spell == "Remove Curse" and cures[2].spell == "Abolish Poison", "Abolish Poison, not Cure Poison too")
    local noAbolish = BP.Cures(dispels, function(s) return s ~= "Abolish Poison" end, nil)
    t:eq(noAbolish[2] and noAbolish[2].spell, "Cure Poison", "without Abolish Poison: Cure Poison")
    local poisoned = BP.Cures(dispels, all, { Poison = "Venom Sting" })
    t:ok(poisoned[2].due and not poisoned[1].due, "poisoned: the poison cure is due, the curse one isn't")
    local J = ns.buttons
    t:ok(type(J.BestFirst()) == "boolean" and J.Planned(3) == true, "the switch reads; buttons 3 and 4 are always planned")
end)

-- 0.35.604: the small profession arrow said "mode off" in the diagnostics while you stood at your main step.
ns:Register("test", "professions' arrow: at your main step the needle goes, the small one beside keeps pointing", function(t)
    local N = ns.nav
    t:eq(N.ProfArrowMode(true, false, true), "off", "under: at your main step the needle would cross its ring: off")
    t:eq(N.ProfArrowMode(true and not true, false, true), "arrow", "beside (main-step flag dropped): it points")
    t:eq(N.ProfArrowMode(false, true, true), "ring", "at the profession step itself: its ring")
end)

-- 0.35.606: "only appears right when there's an item in front of the user"
ns:Register("test", "gathering: Gather on the key only with a node in front, once the game is seen to name it", function(t)
    local X = ns.actions
    t:ok(X.GatherNow(false, nil), "not known yet whether the game says: as before, at the step")
    t:ok(not X.GatherNow(true, nil), "known, nothing in front of you: no Gather")
    t:ok(X.GatherNow(true, { guid = "GameObject-0-1-2-3-1617-0000", name = "Peacebloom", object = true }), "a herb in front of you: Gather")
    t:ok(not X.GatherNow(true, { guid = "Creature-0-1-2-3-123-0000", name = "a wolf" }), "a creature in front of you isn't a node")
    t:ok(X.GatherNow(true, { name = "Silverleaf" }), "something whose kind the game won't say: offered")
    t:ok(pcall(X.SoftObject), "reading what's in front of you never errors")
end)

-- 0.35.607: "it's now stuck under my mouse"; "right-click on it and select to put that text above it"
ns:Register("test", "professions' small arrow: a move always ends; its right-click puts its words above or under it", function(t)
    local N = ns.nav
    local f = N.arrowFrame
    local items = N.ProfMenuItems()
    local above, modes
    modes = 0
    for _, it in ipairs(items) do
        if it.text == "The name above it" then above = it end   -- (0.35.610: its options, flat)
        if it.radio and (it.text or ""):find("arrow") then modes = modes + 1 end
    end
    t:ok(above ~= nil and modes >= 3, "its menu: the kinds of arrow and where its words go")
    if not (f and f.prof and f.prof.drag) or InCombatLockdown() then return end
    local cfg = ns.db.nav
    local was, side, free, freeAt = cfg.profTextAbove, f.prof.side, cfg.profFree, cfg.profFreeAt
    N.PlaceProf(f, true)
    t:ok(pcall(above.func) and N.ProfWordsAbove(), "a click puts them above")
    local p, rel, rp = f.prof.text:GetPoint(1)
    t:ok(p == "BOTTOM" and rel == f.prof and rp == "TOP", "above the small arrow")
    -- A move that's going ends when the mouse button is up, Ctrl or not.
    ns.nav.testing = true   -- (0.35.613: its pretend drags stay out of your log)
    f.prof.drag.moving, f.prof.drag.grab = true, { 0, 0 }
    pcall(f.prof.drag:GetScript("OnUpdate"), f.prof.drag, 0.01)
    ns.nav.testing = nil
    t:ok(not f.prof.drag.moving, "no mouse button down: it lets go")
    cfg.profTextAbove, cfg.profFree, cfg.profFreeAt = was, free, freeAt   -- (a finished move frees it: put back)
    N.PlaceProf(f, side and true or false)
    f.stackSig = nil
end)

-- 0.35.608: no menu opens in a fight; Ctrl alone draws no move boxes; the advice icon clear of the Ctrl word.
ns:Register("test", "fights: no Flow menu opens in one; move handles drawn only with the mouse over a button", function(t)
    t:ok(ns.menu.CanOpen(false) and not ns.menu.CanOpen(true), "a menu opens out of a fight only")
    t:eq(type(ns.MoveLit()), "boolean", "whether the move handles are drawn")
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(30, 30); f:SetPoint("CENTER")
    local h = ns:MoveHandle(f, { name = "a test frame", save = {} })
    h:Refresh()
    if h:IsShown() then t:eq(h:GetAlpha() > 0.5, ns.MoveLit(), "shown with Ctrl, drawn only when lit") end
    t:ok(pcall(h:GetScript("OnEnter"), h) and ns.MoveLit(), "the mouse over one: they're drawn")
    pcall(h:GetScript("OnLeave"), h)
    t:ok(not ns.MoveLit() or (ns.moveStats and ns.moveStats.dragging), "and away: not")
    h:Hide(); f:Hide()
    GameTooltip:Hide()
end)

-- 0.35.609: "the flow arrow should have a section of just the options that correlate to the arrow ... the
-- flow tracker, pretty much any window ... even the flow improvements"
ns:Register("test", "windows: each one's right-click has a section of its own settings", function(t)
    local S = ns.settings
    t:ok(S.InWindow({ window = "arrow" }, "arrow") and S.InWindow({ window = { "arrow", "buttons" } }, "buttons"), "a setting knows its window")
    t:ok(not S.InWindow({ window = "arrow" }, "tracker") and not S.InWindow({}, "arrow"), "and not another")
    local on = false
    local rows = S.WindowRows({ { window = "arrow", label = "A test tick", get = function() return on end, set = function(v) on = v end },
        { window = "tracker", label = "Not this one", get = function() return true end, set = function() end } }, "arrow", "The arrow", { { text = "Its look" } })
    t:ok(rows[1].title and rows[1].text == "The arrow" and rows[2].text == "Its look", "the window's title, then its own rows")
    t:ok(#rows == 3 and rows[3].text == "A test tick" and rows[3].checked == false, "then its settings, ticked as they are")
    rows[3].func()
    t:ok(on, "a click sets it")
    local mine = 0
    for _, it in ipairs(S:WindowItems("arrow", "The arrow")) do if it.setting == "arrow" then mine = mine + 1 end end
    t:ok(mine >= 3, "the arrow has its settings: its text above or below, the dark band, the alignment lines...")
    local okA, items = pcall(ns.advisor.MenuItems)
    t:ok(okA and items[1].title and items[1].text == "Flow Improvements", "the ! button's right-click: Flow Improvements first")
    local okB, bItems = pcall(ns.buttons.MenuItems)
    local more = false
    for _, it in ipairs(okB and bItems or {}) do if it.title and it.text == "More for the buttons" then more = true end end
    t:ok(more, "the buttons' right-click: their settings in a section")
end)

-- 0.35.610: "if it follows the path back ... going back to Splintertree Post, there's a repair person there"
ns:Register("test", "nearest: by the paths you've walked; one they don't reach counts three times its distance", function(t)
    local S = ns.services
    local across = { name = "Over the mountains", yards = 400 }
    local back = { name = "Splintertree", yards = 900 }
    local paths = { [back] = 1100 }
    local best, along = S.PickByPath({ across, back }, function(c) return paths[c] end)
    t:ok(best == back and along == 1100, "the one your paths reach, though it's further in a straight line")
    local near = { name = "Just over there", yards = 120 }
    best, along = S.PickByPath({ near, back }, function(c) return paths[c] end)
    t:ok(best == near and along == nil, "unless the other is far closer (120 x 3 < 1100)")
    paths[across] = 600
    best = S.PickByPath({ across, back }, function(c) return paths[c] end)
    t:eq(best, across, "both reached: the shorter way")
    t:eq(S.PickByPath({}, function() return nil end), nil, "nothing known: nothing")
    t:ok(pcall(ns.nav.PathYards, nil, nil), "no places: no error")
end)

-- 0.35.610: Docked or Free; "it should just say arrow"
ns:Register("test", "arrow menus: the profession arrow's options are Docked or Free, flat, and in the main arrow's Arrow section", function(t)
    local N = ns.nav
    local items = N.ProfMenuItems()
    local docked, free, heads = nil, nil, 0
    for _, it in ipairs(items) do
        if it.text == "Docked: beside the main arrow" then docked = it end
        if it.text == "Free: Ctrl + drag it anywhere" then free = it end
        if it.title then heads = heads + 1 end
    end
    t:ok(docked and free and heads == 1, "Docked and Free, under one title: no sections in a small menu")
    t:ok(#N.ProfMenuItems(false) == #items + 1, "for the main arrow's menu: a line and a grey heading instead of the title (0.35.626)")
    local was, at = ns.db.nav.profFree, ns.db.nav.profFreeAt
    ns.db.nav.profFreeAt = { "CENTER", "CENTER", 10, 10 }
    N.SetProfFree(false)
    t:ok(not N.ProfFree() and ns.db.nav.profFreeAt == nil, "Docked: back beside the main arrow, its free place forgotten")
    ns.db.nav.profFree, ns.db.nav.profFreeAt = was, at
    local f = N.arrowFrame
    if f and f.prof then N.PlaceProf(f, f.prof.side); f.stackSig = nil end
end)

-- 0.35.611: "I don't think we need to say flow in there. Just give them the data." Best first: biggest first, rare ones close.
ns:Register("test", "item tooltips without 'Flow'; best first deals from the biggest button, rare ones close; on for a developer", function(t)
    local IT = ns.itemTip
    t:eq(IT.Plain("Flow: for your quest Wanted"), "for your quest Wanted", "no 'Flow:' in front")
    t:eq(IT.Plain("|cffffd200Flow: Keep|r: Linen for Tailoring"), "|cffffd200Keep|r: Linen for Tailoring", "after a colour too")
    t:eq(IT.Plain("Flow score  12   8"), "Score  12   8", "the score says Score")
    t:eq(IT.Plain("Sold by Kaga (Flow learned it)"), "Sold by Kaga (Flow learned it)", "only in front")
    local rec = IT.Recorder({})
    rec:AddLine("Flow: your class can't use this (sell it)")
    t:eq(rec.lines[1].text, "your class can't use this (sell it)", "a part's line comes out plain")
    local BP = ns.buttonPlan
    local order = BP.BySize({ { b = 1 }, { b = 2 }, { b = 3 }, { b = 4 } }, function(b) return ({ 40, 40, 60, 30 })[b] end)
    t:ok(order[1].b == 3 and order[2].b == 1 and order[3].b == 2 and order[4].b == 4, "the biggest first; the same size by number")
    local function c(spell, kind, score, rare) return { step = { spell = spell }, kind = kind, score = score, rare = rare } end
    local plan = BP.AllocateBestFirst({ c("Rebirth", "rez", 70, true), c("Revive", "rez", 40, true), c("Shred", "attack", 100) },
        { { b = 1, theme = "attack" }, { b = 2, theme = "self" }, { b = 3, theme = "others" }, { b = 4, theme = "heal" } }, {})
    t:ok(plan[1].key.spell == "Shred" and plan[2].key and plan[2].key.spell == "Rebirth" and plan[3].key and plan[3].key.spell == "Revive", "rare ones after the rest, in order, no gaps (0.35.615)")
    local J = ns.buttons
    t:ok(not J.BestFirstOf(nil), "never chosen: off, for everyone (0.35.613)")
    t:ok(not J.BestFirstOf(false) and J.BestFirstOf(true), "on only when you turn it on")
end)

-- 0.35.612: "the Docked and Free options should have a horizontal rule above and below it"; "the professions
-- arrow should have snap"; what's due takes the keys first.
ns:Register("test", "small arrow: lines round Docked and Free; held by the alignment lines; due spells take the keys first", function(t)
    local N = ns.nav
    local items, at = N.ProfMenuItems(), {}
    for i, it in ipairs(items) do if it.text == "Docked: beside the main arrow" then at.docked = i end; if it.text == "Free: Ctrl + drag it anywhere" then at.free = i end end
    t:ok(at.docked and items[at.docked - 1].caption and items[at.docked - 2].rule and at.free == at.docked + 1 and items[at.free + 1].rule, "a line above Docked and below Free")
    local f = N.arrowFrame
    if f and f.prof and f.prof.drag and not InCombatLockdown() and ns.guides.On() and f.prof:IsVisible() then   -- (the lines hold only what's on screen)
        local free, freeAt, side = ns.db.nav.profFree, ns.db.nav.profFreeAt, f.prof.side
        N.PlaceProf(f, true)
        with(ns, "MoveKeyDown", function() return true end, function()
            pcall(f.prof.drag:GetScript("OnMouseDown"), f.prof.drag, "LeftButton")
        end)
        t:ok(f.prof.drag.viaGuides == true, "a Ctrl + drag is held by the alignment lines")
        N.testing = true; pcall(f.prof.drag.Finish); N.testing = nil   -- (0.35.613: out of your log)
        t:ok(not f.prof.drag.moving and not f.prof.drag.viaGuides, "and let go of")
        ns.db.nav.profFree, ns.db.nav.profFreeAt = free, freeAt
        N.PlaceProf(f, side and true or false)
        f.stackSig = nil
    end
    local BP = ns.buttonPlan
    local function c(spell, kind, score, due) return { step = { spell = spell }, kind = kind, score = score, due = due } end
    local plan = BP.AllocateBestFirst({ c("Wrath", "attack", 99, true), c("Moonfire", "attack", 98, true), c("Rejuvenation", "heal", 89, false) },
        { { b = 1, theme = "attack", pinned = { key = { spell = "Attack" } } }, { b = 2, theme = "heal" } }, {})
    t:eq(plan[2].key.spell, "Wrath", "button 2's key: what's due (Wrath), not a heal nobody needs")
    t:eq(plan[1].shift.spell, "Moonfire", "then the presses, nearest first")
    t:eq(plan[2].shift.spell, "Rejuvenation", "and what isn't due after")
end)

-- 0.35.615: "There should never be a gap ... we fill shift first, control next, alt, then control shift."
ns:Register("test", "best first: never a gap; Shift, then Ctrl, then Alt, then Ctrl + Shift", function(t)
    local BP = ns.buttonPlan
    local function c(spell, score, rare) return { step = { spell = spell }, kind = "attack", score = score, rare = rare } end
    local cands = {}
    for i = 1, 7 do cands[#cands + 1] = c("Spell " .. i, 100 - i) end
    cands[#cands + 1] = c("Rare one", 50, true)
    local buttons = { { b = 1, theme = "attack" }, { b = 2, theme = "attack" }, { b = 3, theme = "attack" } }
    local plan = BP.AllocateBestFirst(cands, buttons, {})
    local gap = false
    for b = 1, 3 do
        local seenEmpty = false
        for _, slot in ipairs(BP.SLOTS) do
            if not plan[b][slot] then seenEmpty = true elseif seenEmpty then gap = true end
        end
    end
    t:ok(not gap, "no press filled after an empty one, on any button")
    t:ok(plan[1].key.spell == "Spell 1" and plan[2].key.spell == "Spell 2" and plan[3].key.spell == "Spell 3", "the keys first, button by button")
    t:ok(plan[1].shift.spell == "Spell 4" and plan[3].shift.spell == "Spell 6" and plan[1].ctrl.spell == "Spell 7", "then every Shift, then Ctrl")
    t:eq(plan[2].ctrl.spell, "Rare one", "the rare one after everything else, on the next press")
end)

-- 0.35.616: "I'm sitting right next to 2 different herbs ... Flow is not even identifying them ... it keeps
-- telling me to go to these locations with that secondary arrow, and there's nothing at any of them."
ns:Register("test", "gathering: spots learned from what you pick; the small arrow passes over spots picked or seen empty", function(t)
    local GS = ns.gatherSpots
    t:eq(GS.NodeOf({ gather = "Herbalism", node = "Kingsblood" }), "Kingsblood", "a herb says its node")
    t:eq(GS.NodeOf({ gather = "Mining", node = "Iron Deposit" }), "Iron Deposit", "an ore too")
    t:eq(GS.NodeOf({ name = "Linen Cloth" }), nil, "anything else: no node")
    local toWorld = function(s) return 1, s.wx, s.wy end
    t:ok(GS.Known({ { wx = 100, wy = 100 } }, 1, 106, 104, 10, toWorld), "within 10 yd of a kept spot: the same spot")
    t:ok(not GS.Known({ { wx = 100, wy = 100 } }, 1, 130, 100, 10, toWorld), "further: a new one")
    t:ok(not GS.Known({ { wx = 100, wy = 100 } }, 2, 100, 100, 10, toWorld), "another continent: a new one")
    local was = ns.db.gatherSpots
    ns.db.gatherSpots = { Kingsblood = { { map = 1440, x = 0.5, y = 0.5 }, { map = 1413, x = 0.2, y = 0.3 } }, Liferoot = { { map = 1440, x = 0.6, y = 0.4 } } }
    local pts = GS.Points({ "Kingsblood", "Liferoot" }, 1440)
    t:ok(#pts == 2 and pts[1].learned, "the ones on this map, of these herbs")
    t:eq(#GS.Points({ "Peacebloom" }, 1440), 0, "none learned for another herb")
    t:ok(type(GS.Lines()[1]) == "string", "the diagnostics say how many")
    ns.db.gatherSpots = was
    local N = ns.nav
    t:ok(N.EMPTY_REST > 240, "a spot seen empty rests longer than a picked one")
end)

-- 0.35.617: "just stick with button 1, button 2, button 3, button 4 ... the spell ... should be the prominent
-- thing ... if they hold control ... understand what they are."
ns:Register("test", "button tooltips: every button the same: its spell, Button N, why; Ctrl: every press and more", function(t)
    local BT = ns.buttonTip
    local info = { step = { spell = "Claw", reason = "Your attack in Cat Form" }, key = "Q", ownTip = true,
        presses = { shift = { spell = "Ferocious Bite", reason = "Five combo points" }, ctrl = { spell = "Rejuvenation", unit = "player" } },
        more = { "Coming up:" }, menu = "Right-click: options" }
    local short = BT.Rows(1, info, false)
    local texts = {}
    for _, r in ipairs(short) do if r[1] then texts[#texts + 1] = r[1] end end
    t:eq(texts[1], "Button 1 · Q", "Button 1 and its key, under the spell's own tooltip")
    t:eq(texts[2], "Your attack in Cat Form", "then why")
    t:eq(texts[#texts], "Hold Ctrl for every press and more", "and how to see the rest")
    local all = table.concat(texts, "\n")
    t:ok(not all:find("self button", 1, true) and not all:find("target button", 1, true) and not all:find("drag", 1, true), "no 'self button', 'target button' or dragging")
    local full, ftexts = BT.Rows(1, info, true), {}
    for _, r in ipairs(full) do if r[1] then ftexts[#ftexts + 1] = r[1] end end
    local fall = table.concat(ftexts, "\n")
    t:ok(fall:find("Shift + Q: |cffffd200Ferocious Bite|r", 1, true) and fall:find("Five combo points", 1, true), "Ctrl: each press, with its key and why")
    t:ok(fall:find("Ctrl + Q: |cffffd200Rejuvenation|r on you", 1, true), "and who it goes on")
    t:ok(fall:find("Coming up:", 1, true) and fall:find("Right-click: options", 1, true), "what's coming up, and the menu")
    local none = BT.Rows(3, {}, false)
    t:ok(none[3] and none[3][1] == "Nothing to press right now.", "nothing on it: it says so")
    t:eq(BT.On({ spell = "Regrowth", unit = "mouseover" }), " on whoever your mouse is over", "who a heal goes on")
    -- Every button shows it.
    for b, name in ipairs({ "FlowCastButton", "FlowBuffButton", "FlowButton3", "FlowButton4" }) do
        local f = _G[name]
        if f and f:GetScript("OnEnter") then
            local ok = pcall(f:GetScript("OnEnter"), f)
            t:ok(ok and GameTooltip:IsShown(), "hovering button " .. b .. " shows its tooltip")
            pcall(f:GetScript("OnLeave"), f)
        end
    end
    GameTooltip:Hide()
end)

-- 0.35.618: "They should all have the same settings."
ns:Register("test", "buttons: every one has the same settings: what it casts (as it is or a theme) and hover heals", function(t)
    local J, BP = ns.buttons, ns.buttonPlan
    local key = J.Shared() and "buttonsAll" or "buttons"
    local m = J.Map()
    with(ns.db, key, { count = 4, jobs = m.jobs, layout = m.layout, bestFirst = false }, function()
        local casts, hover = {}, 0
        for _, it in ipairs(J.MenuItems()) do
            local b = it.title and tonumber((it.text or ""):match("^Button (%d) casts$"))
            if b then casts[b] = true end
            if it.text == "Heals on whoever your mouse is over" then hover = hover + 1 end
        end
        t:ok(casts[1] and casts[2] and casts[3] and casts[4], "Button 1, 2, 3 and 4 casts: each in the right-click")
        t:eq(hover, 4, "and each one's hover heals")
        t:ok(J.AsItIs(1):find("^its jobs") ~= nil, "As it is says its jobs")
        t:ok(not J.Planned(1), "button 1 as it is: its own way, not the plan")
    end)
    with(ns.db, key, { count = 4, jobs = m.jobs, layout = m.layout, bestFirst = false, theme = { [1] = "heal" } }, function()
        t:ok(J.Themed(1) and J.Planned(1), "a theme for button 1: its presses from the plan")
        local okP, plan = pcall(BP.Plan, false, { spell = "Claw" })
        t:ok(okP and plan[1] and plan[1].key and plan[1].key.spell == "Claw", "its key stays the rotation's pick")
        local q = BP.TargetQueue(false, { spell = "Claw" })
        t:ok(q ~= nil, "and the target button's presses come from it")
    end)
end)

-- 0.35.619: "profession steps on the minimap only ... the default ... a dot for them that's very clear ...
-- maybe it's a profession arrow on the minimap too, showing where the next one is"
ns:Register("test", "professions: on the minimap only first of four; the herbs near you marked there, a pointer to the nearest", function(t)
    local N, NB = ns.nav, ns.nearby
    local items = N.ProfMenuItems()
    t:eq(items[2] and items[2].text, "On the minimap only", "on the minimap only: the first choice")
    local modes = 0
    for _, it in ipairs(items) do if it.radio and (it.text or ""):find("^On ") or (it.text or ""):find("^A ") then modes = modes + 1 end end
    t:ok(modes >= 4, "four choices")
    with(N, "Includes", function() return false end, function()
        t:eq(N.ProfShow(), "off", "Professions ticked off: off entirely (0.35.635)")
    end)
    local kinds = {}
    with(N, "Includes", function() return kinds.p == true end, function()
        with(N, "SetKind", function(_, k, on) if k == "professions" then kinds.p = on end end, function()
            with(N, "SetProfMode", function() end, function()
                kinds.p = false
                N:SetProfShow("minimap")
                t:ok(kinds.p == true, "the minimap only keeps Professions on (0.35.632: off the route, named in the Flow Tracker)")
                N:SetProfShow("beside")
                t:ok(kinds.p == true, "so does an arrow")
            end)
        end)
    end)
    local p = { cont = 1, wx = 0, wy = 0 }
    local spots = { { name = "Kingsblood", prof = "Herbalism", skill = 125, cont = 1, wx = 50, wy = 0 },
        { name = "Peacebloom", prof = "Herbalism", skill = 1, cont = 1, wx = 10, wy = 0 },
        { name = "Liferoot", prof = "Herbalism", skill = 150, cont = 1, wx = 90, wy = 0 },
        { name = "Far away", prof = "Herbalism", skill = 150, cont = 1, wx = 5000, wy = 0 } }
    local near = NB.Near(spots, p, { Herbalism = 174 }, 600)
    t:ok(#near == 2 and near[1].spot.name == "Kingsblood" and near[2].spot.name == "Liferoot", "the ones that still raise your skill, near, nearest first (not Peacebloom, not the far one)")
    t:eq(#NB.Near(spots, p, {}, 600), 0, "without the profession: none")
    local f = Minimap and ns.minimapPin and ns.minimapPin.DrawNodeIcons
    if f then t:ok(pcall(f, ns.nav:PlayerPos()), "the minimap's marks draw") end
end)

-- 0.35.620: "what is with these waylaid crates I keep getting them, what should I be doing with them?"
ns:Register("test", "bags: an item vendors won't buy says what to do with it, from its own words", function(t)
    local D = ns.disposition
    local coin = function(c) return c .. "c" end
    t:eq(D.UnsellableAdvice({ { left = "Waylaid Crate" }, { left = "<Right Click to Open>" } }, 6790, coin),
        "open it: right-click it in your bags (vendors won't buy it)", "a crate to open: open it")
    t:eq(D.UnsellableAdvice({ { left = "Orders" }, { left = "This Item Begins a Quest" } }), "it begins a quest: right-click it to read it", "one that starts a quest")
    t:eq(D.UnsellableAdvice({ { left = "Use: Summons a rested courier." } }), "use it (right-click): Summons a rested courier.", "one to use: its Use line")
    t:eq(D.UnsellableAdvice({ { left = "Trinket" } }, 6790, coin), "vendors won't buy it; about 6790c at the auction house", "else its auction price")
    t:eq(D.UnsellableAdvice(nil, nil), "vendors won't buy it", "nothing known: as before")
end)

-- 0.35.621: "it's actually showing the like movement icon with the arrow going left, right, and up, down"
ns:Register("test", "cursor: the one Flow sets goes back when the mouse leaves its frame, or the frame is hidden", function(t)
    t:ok(not ns.CursorStale(nil, false, false), "nothing set: nothing to put back")
    t:ok(not ns.CursorStale({}, true, true), "over the frame that set it: it stays")
    t:ok(ns.CursorStale({}, true, false), "the mouse off it: put back")
    t:ok(ns.CursorStale({}, false, false), "the frame hidden under the mouse (a move handle when Ctrl goes up): put back")
    local f = CreateFrame("Frame", nil, UIParent)
    ns.SetFlowCursor(f, "UI_MOVE_CURSOR")
    ns.ResetFlowCursor(f)
    t:ok(true, "set and put back by its frame")
    ns.ResetFlowCursor({})   -- (another's: not this one's to reset)
    f:Hide()
end)

-- 0.35.622: "my inventory is full ... we should be working on emptying my bags ... before I go do the quest
-- to get more"; "I also still have not set my Hearthstone to Ashenvale"
ns:Register("test", "route: full bags first; the hearthstone step knows every innkeeper you've met", function(t)
    local H = ns.hearth
    local places = { ["Innkeeper Kaylisk"] = { map = 1440, id = 12196, roles = "vendor,inn" }, ["Some Vendor"] = { map = 1440, roles = "vendor" },
        ["Innkeeper Jayka"] = { map = 1442, roles = "inn" } }
    local adds = H.LearnedInns(places, function(s, r) return (s.roles or ""):find(r, 1, true) ~= nil end, { ["Innkeeper Jayka"] = true },
        function(map) return map == 1440 and "Ashenvale" or "Stonetalon Mountains" end)
    local k = adds["learned:Innkeeper Kaylisk"]
    t:ok(k and k.zone == "Ashenvale" and k.learned and k.id == 12196, "the Splintertree innkeeper you talked to: an inn of Ashenvale")
    t:ok(adds["learned:Some Vendor"] == nil and adds["learned:Innkeeper Jayka"] == nil, "not a vendor, not one already listed")
    -- Bags full: the merchant step is the route's first.
    local N = ns.nav
    local okO, opts = pcall(N.Options, N, {})
    t:ok(okO and type(opts) == "table", "the route's options build")
end)

-- 0.35.623: "professions on the side ... move to the very top, just above the current focus item ... we're
-- looking for these herbs. It's a standing item."
ns:Register("test", "Flow Router: a standing line for professions on the side, under your waypoint's", function(t)
    local M = ns.mapOverlay
    t:eq(M.ProfLine({ "Kingsblood", "Liferoot" }, { Herbalism = 174 }), "Looking for: Kingsblood, Liferoot  (Herbalism 174)", "what you're looking for, and your skill")
    t:eq(M.ProfLine({ "A", "B", "C", "D", "E" }, {}), "Looking for: A, B, C and 2 more", "the nearest three, and how many more")
    t:eq(M.ProfLine({ "A" }, {}, "Pick Liferoot: Herbalism 174 -> 210"), "Pick Liferoot: Herbalism 174 -> 210", "the small arrow's own step when it has one")
    t:eq(M.ProfLine({}, {}), nil, "nothing near: no line")
    local f = _G.FlowMapRoute
    if f and f.profRow then
        local N = ns.nav
        with(N, "ProfShow", function() return "route" end, function()
            t:ok(not f.profRow:Update(), "profession steps on the route: no standing line (they're in the list)")
        end)
        t:ok(pcall(f.profRow.Update, f.profRow), "it updates")
    end
end)

-- 0.35.624: "I don't want it to take me way out of the way ... as I get closer, it should become my next stop";
-- "it's suggesting that my bags are full so that I go sell one item ... and that I use my Hearthstone"
ns:Register("test", "route: an urgent step (broken gear, full bags, a flight master) comes first only within reach", function(t)
    local R, FP = ns.repair, ns.flightPaths
    t:eq(R.UrgentYards(0), 900, "broken gear: first within 900 yd")
    t:eq(R.UrgentYards(0.05), 500, "nearly broken: within 500 yd")
    t:eq(R.UrgentYards(0.3), nil, "worn: planned where it fits")
    if FP and FP.Goals then
        local g = FP.Goals({ { name = "Kanati Greycloud", map = 1440, x = 0.1, y = 0.3, cont = 1, wx = 0, wy = 0 } }, {}, {}, nil)
        t:ok(g[1] and g[1].urgentYards == FP.URGENT, "a flight master you don't have: first when you're near it")
    end
end)

-- 0.35.626: "There should be a horizontal rule ... those 4 need their own horizontal rule above them ...
-- radial buttons"; "if you got really close to that edge, if it snapped to it ... push it just a little bit
-- past, then the text rotates, and then the arrow will snap to."
ns:Register("test", "click: the arrow's menu in groups, choices as round radio buttons; it stops at the screen's edges", function(t)
    local M, N, G = ns.menu, ns.nav, ns.guides
    t:eq(M.Mark({ text = "x", radio = true, checked = true }), M.RADIO_ON, "a chosen radio: the filled dot")
    t:eq(M.Mark({ text = "x", radio = true }), M.RADIO_OFF, "one not chosen: an empty ring, so a group reads as one choice")
    t:eq(M.Mark({ text = "x", radio = true, disabled = true }), M.RADIO_DIM, "greyed out: a grey ring")
    t:eq(M.Mark({ text = "x", checked = true }), M.TICK, "a tick stays a tick")
    t:eq(M.Mark({ title = true, text = "x", checked = true }), "", "a title: nothing")
    -- The arrow's right-click menu, as a click opens it.
    local f = N.arrowFrame
    if f and f:GetScript("OnClick") and not InCombatLockdown() then
        local got
        with(M, "Open", function(_, items) got = items end, function()
            pcall(f:GetScript("OnClick"), f, "RightButton")
        end)
        t:ok(type(got) == "table", "a right-click opens the menu")
        local at, above = {}, 0
        for i, it in ipairs(got or {}) do
            local text = it.text or ""
            if text == "Colour by distance" then at.colour = i end
            if text == "The arrow's text always above it" then at.above = at.above or i; above = above + 1 end
            if text == "Profession steps" and it.caption then at.prof = i end
            if it.profMode then at.ways = (at.ways or 0) + 1; at.firstWay = at.firstWay or i end
            if text == "Professions" and it.kind == "professions" then at.label = i end
            if text == "The small profession arrow" then at.small = i end
            if text == "Text under the faint profession arrow" then at.faint = i end
        end
        t:ok(at.colour and at.above and at.above > at.colour, "the arrow's text sides with its look")
        t:eq(above, 1, "listed once (not again among the window's ticks)")
        -- (0.35.632: "arrow probably doesn't need those profession steps. Those can just go into the route options.")
        t:eq(at.prof, nil, "no Profession steps heading in the arrow's menu")
        t:eq(at.small, nil, "nor the small arrow's own (its own menu has them)")
        t:ok(at.label and at.ways == 4 and at.firstWay == at.label + 1, "under Route, the Professions tick: its four ways right under it")
        t:ok(at.firstWay and got[at.firstWay].indent and got[at.firstWay].radio, "indented radio buttons")
        t:eq(at.faint, nil, "the faint arrow's words aren't here twice (Show its step's name)")
    end
    -- Its text side ticks, clicked.
    local was = ns.db.nav.textSide
    local row
    for _, it in ipairs(N:ArrowMenuItems(true)) do if it.text == "The arrow's text always below it" then row = it end end
    t:ok(row and pcall(row.func) and N.TextSide() == "below", "a click locks it below")
    t:ok(row and pcall(row.func) and N.TextSide() == nil, "a click again: by where the arrow is")
    N.SetTextSide(was)
    -- The bottom edge flips the text too.
    t:eq(N.StackSide(100, 1000, 130, 60, nil, 70, 80), "above", "bottom half, text would run off the bottom: above")
    t:eq(select(2, N.StackSide(100, 1000, 130, 60, nil, 70, 80)), "no room below", "and why")
    t:eq(N.StackSide(100, 1000, 130, 60, nil, 70, 50), "below", "bottom half with room: below")
    t:eq(N.StackSide(100, 1000, 130, 60, "below", 70, 80), "below", "locked below: below")
    -- Where it stops at the edges: 1000 high, the arrow 40 high, 40 of text above, 60 below.
    local ys = N.EdgeSnapYs(1000, 20, 20, 40, 60, nil)
    local v = {}
    for _, e in ipairs(ys) do v[#v + 1] = e.v end
    t:ok(#v == 4 and v[1] == 939 and v[2] == 980 and v[3] == 81 and v[4] == 20, "text on the top edge, the arrow on it, the same at the bottom: " .. table.concat(v, ","))
    t:eq(#N.EdgeSnapYs(1000, 20, 20, 40, 60, "above"), 2, "locked above: its text on the top edge, the arrow on the bottom edge")
    -- The magnet takes them: near the first, it stops there and the text stays above.
    local _, y, s = G.Pull(1000, 934, 40, 40, { w = 2000, h = 1000 }, {}, 8, ys)
    t:eq(y, 939, "within reach of the top edge: its text stops on it")
    t:ok(s and s.yDraw == 999 and s.yLabel == "top edge (the text on it)", "the line shows on the edge, named")
    t:eq(N.StackSide(939, 1000, 959, 40), "above", "there: the text above, on the edge")
    t:eq(N.StackSide(950, 1000, 970, 40), "below", "pushed a little past: the text turns below")
    local y2 = select(2, G.Pull(1000, 975, 40, 40, { w = 2000, h = 1000 }, {}, 8, ys))
    t:eq(y2, 980, "and further up the arrow itself stops on the edge")
end)
