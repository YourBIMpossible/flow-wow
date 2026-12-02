local _, ns = ...

-- Owner fault 1 (2026-12-01): the route tracker window showed every stop
-- on the route — the steps-shown setting's "All" (and an unsaved setting)
-- came through RT.Cap as no limit at all, so 23+ rows drew past the
-- window's fixed height over the game world. The tracker window's cap
-- must never exceed RT.MAX, whatever the setting says; a smaller chosen
-- count is still honoured, here mode keeps its own cap, and the "more"
-- line still counts every stop the cap left out.
-- Red before the fix: RT.Cap(false, "All") is math.huge.

local tests = {}

local function RT() return ns.RouteTracker end

local HERE = { map = 1, x = 0.5, y = 0.5, size = { w = 1000, h = 1000 } }

local function byKey(children, key)
    for _, part in ipairs(children) do
        if part.key == key then return part end
        for _, kid in ipairs(part.children or {}) do
            if kid.key == key then return kid end
        end
    end
    return nil
end

tests["tracker cap fix: the window cap never exceeds RT.MAX, whatever steps-shown says"] = function(t)
    local R = RT()
    if type(R) ~= "table" or type(R.Cap) ~= "function" then return t.ok(false, "no RT.Cap") end
    t.eq(R.Cap(false, "All"), R.MAX, "All: the window's own cap, not no limit")
    t.eq(R.Cap(false, nil), R.MAX, "unsaved: the window's own cap")
    t.eq(R.Cap(false, "20"), R.MAX, "a choice past the window's cap is clamped to it")
    t.eq(R.Cap(false, "15"), R.MAX, "15 clamps too")
    t.eq(R.Cap(false, "10"), R.MAX, "10 clamps too")
    t.eq(R.Cap(false, "5"), 5, "a smaller choice is honoured as chosen")
    t.eq(R.Cap(false, "2"), 2, "2 as chosen")
    t.eq(R.Cap(true, "All"), R.HERE_ROWS, "here mode keeps its own cap")
    t.eq(R.Cap(true, "5"), R.HERE_ROWS, "here mode: its cap whatever is chosen")
end

tests["tracker cap fix: a long route lists RT.MAX rows and the more line counts the rest"] = function(t)
    local R = RT()
    if type(R) ~= "table" or type(R.Rows) ~= "function" then return t.ok(false, "no RT.Rows") end
    local view = { stops = {} }
    for i = 1, 25 do view.stops[i] = { label = "S" .. i, place = { map = 1, x = 0.5, y = 0.5 } } end
    local rows, more = R.Rows(view, nil, HERE, R.Cap(false, "All"))
    t.eq(rows and #rows, R.MAX, "only the window's cap of rows")
    t.eq(more, 25 - R.MAX, "more counts every stop left out of the full route")
    local m = byKey(R.Children(rows, nil, more), "more")
    t.eq(m and m.text, R.MORE:format(25 - R.MAX), "the more line says the true total left out")
end

return tests
