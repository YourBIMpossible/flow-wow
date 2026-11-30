local _, ns = ...

-- End to end (parity rows A1-44 and A1-45; lead section 965): the arrow
-- menu's step level has one "Custom route" row for a step with a quest.
-- It opens a level that offers to add the quest's line, or, once the
-- quest is on a line, the two Remove rows. Choosing a row asks for the
-- matching Nav/Focus.lua call. No row says the route changed: the route
-- does not follow the custom route yet (lead section 963).
-- Made-up names. Not tested in game.
-- Fails before: the step level has no custom route row and M.Action
-- returns nil for the keys.

local tests = {}

local function stepLevel(state)
    local M = ns.ArrowMenu
    for _, row in ipairs(M.Items(state)) do
        if row.key == M.STEP then return row.children end
    end
    return {}
end

local function focusLevel(state)
    local M = ns.ArrowMenu
    for _, row in ipairs(stepLevel(state)) do
        if row.key == M.FOCUS then return row.children end
    end
    return nil
end

local function texts(rows)
    local out = {}
    for i, row in ipairs(rows or {}) do out[i] = tostring(row.text) end
    return table.concat(out, " | ")
end

local function has(rows, text)
    for _, row in ipairs(rows or {}) do
        if row.text == text then return true end
    end
    return false
end

tests["focus menu e2e: a quest step offers to add its quest line"] = function(t)
    local M = ns.ArrowMenu
    local state = { step = { name = "Wolf Pelts", from = "your route", quest = 701 } }
    local rows = focusLevel(state)
    t.ok(rows ~= nil, "the step level has the custom route row: " .. texts(stepLevel(state)))
    t.ok(has(rows, M.FOCUS_ADD_TEXT), texts(rows))
    t.ok(not has(rows, M.FOCUS_FROM_TEXT), "no remove row before the quest is on a line")
    t.eq(M.Action(M.FOCUS, state), { open = M.FOCUS })
    t.eq(M.Action(M.FOCUS_ADD, state), { focus = "add", quest = 701 })
end

tests["focus menu e2e: a step on a custom route line offers the two Remove rows"] = function(t)
    local M = ns.ArrowMenu
    local state = { step = { name = "Wolf Pelts", quest = 702 }, focus = { has = true, title = "Last Steps" } }
    local rows = focusLevel(state)
    t.ok(not has(rows, M.FOCUS_ADD_TEXT), texts(rows))
    t.ok(has(rows, "Remove this step and what follows it"), texts(rows))
    t.ok(has(rows, "Remove its whole quest line: Last Steps"), texts(rows))
    t.eq(M.Action(M.FOCUS_FROM, state), { focus = "from", quest = 702 })
    t.eq(M.Action(M.FOCUS_LINE, state), { focus = "line", quest = 702 })
    t.eq(M.Action(M.FOCUS_ADD, state), nil, "add is not offered on a line")
end

tests["focus menu e2e: a line with no title still names something"] = function(t)
    local M = ns.ArrowMenu
    local rows = focusLevel({ step = { name = "Wolf Pelts", quest = 703 }, focus = { has = true } })
    t.ok(has(rows, M.FOCUS_LINE_TEXT:format(M.FOCUS_UNNAMED)), texts(rows))
end

tests["focus menu e2e: a step with no quest has no custom route row"] = function(t)
    local M = ns.ArrowMenu
    local state = { step = { name = "Bank", from = "an errand stop" } }
    t.eq(focusLevel(state), nil, texts(stepLevel(state)))
    t.eq(M.Action(M.FOCUS, state), nil)
    t.eq(M.Action(M.FOCUS_ADD, state), nil)
    t.eq(M.Action(M.FOCUS_LINE, { step = { quest = 9 } }), nil, "remove is not offered off a line")
end

tests["focus menu e2e: no row says the route changed"] = function(t)
    local M = ns.ArrowMenu
    local said = texts(focusLevel({ step = { name = "A", quest = 1 } })) .. " | "
        .. texts(focusLevel({ step = { name = "A", quest = 1 }, focus = { has = true, title = "B" } }))
    for _, claim in ipairs({ "go here next", "your route now", "route follows" }) do
        t.ok(not said:lower():find(claim, 1, true), claim .. " in: " .. said)
    end
end

tests["focus menu e2e: the step level stays within the menu's row limit"] = function(t)
    local M = ns.ArrowMenu
    local state = { step = { name = "Wolf Pelts", from = "your route", quest = 702 },
        focus = { has = true, title = "Last Steps" }, travel = { how = "flight" } }
    local level = M.Level(M.Items(state), { M.STEP })
    t.ok(#level <= ns.Settings.Topics.MENU_MAX, tostring(#level))
    local path = M.PathTo(M.Items(state), M.FOCUS)
    t.eq(path, { M.STEP, M.FOCUS })
end

return tests
