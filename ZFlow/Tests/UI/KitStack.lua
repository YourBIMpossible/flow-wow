local _, ns = ...

-- A stack (the sideways grouping): parts held together as one
-- tile, its children laid top to bottom inside it wherever the
-- tile stands. A window whose flow runs sideways (right or
-- left) lays its TOP-LEVEL parts side by side, so a thing made
-- of two parts — a buff's line over its bar — needs to be one
-- part, or the bar stands beside the line and the strip runs
-- wide (the lead's note, 2026-11-28: Your Buffs merged, the
-- sideways strip runs wide). A stack holds lines, faded lines
-- and bars only; it is a leaf for flow, never a container of
-- containers. Red before the code: the kit knows no stack.

local K = ns.Kit
local tests = {}

tests["stack: a line over its bar builds as one part"] = function(t)
    local tree = K.Window({ id = "Tiles", flow = "right", children = {
        { kind = "stack", key = "tile1", children = {
            { kind = "line", key = "buff1", text = "Test Intellect", right = "13 min" },
            { kind = "bar", key = "bar1", text = "13 min", value = 750, max = 1500 },
        } },
        { kind = "stack", key = "tile2", children = {
            { kind = "fadedLine", key = "buff2", text = "Test Ward", right = "on" },
        } },
    } })
    t.ok(tree ~= nil, "the kit takes it")
    if not tree then return end
    t.eq(tree.children[1].kind, "stack")
    t.eq(tree.children[1].children[1].kind, "line")
    t.eq(tree.children[1].children[2].kind, "bar")
    t.eq(tree.children[1].children[2].share, 0.5, "the bar's share is worked out inside the stack")
    t.eq(tree.children[1].children[1].path, "1.1", "the children are named under the stack")
    t.eq(tree.children[2].children[1].kind, "fadedLine")
end

tests["stack: only lines and bars stand in one, and never a stack"] = function(t)
    local function build(child)
        return K.Window({ id = "Tiles", children = { { kind = "stack", children = { child } } } })
    end
    t.eq(build({ kind = "card", text = "x" }), nil, "a card is not a row: refused")
    t.eq(build({ kind = "stack", children = { { kind = "line", text = "x" } } }), nil, "a stack in a stack: refused")
    t.eq(build({ kind = "section", text = "x" }), nil, "a section: refused")
    t.eq(K.Window({ id = "Tiles", children = { { kind = "stack", children = {} } } }), nil, "an empty stack: refused")
    t.eq(K.Window({ id = "Tiles", children = { { kind = "stack" } } }), nil, "a stack with no children: refused")
end

return tests
