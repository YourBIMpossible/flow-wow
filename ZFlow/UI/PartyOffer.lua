local _, ns = ...

-- The party route offer window (FLOW-PARITY B-36 (b), lead section 1101;
-- Zen-3's PLAN B-36; Flow Modules/Nav/Party.lua b657e6e5:374-397
-- ShowPrompt). When a party member's route arrives (Nav/PartyRoute.lua's
-- offer, the one that also prints the chat line with its two links), a
-- small kit window asks too: the offer line (who sent it, how many steps)
-- and two buttons on the route's own take and keep (PartyRoute's Take and
-- Keep, the same calls as the links and the route words). It closes when
-- one is chosen, when the offer is dropped (route keep, route take), or on
-- Escape or its close button, which keeps your own route and takes nothing:
-- the offer stays there to take by word or link. A second offer replaces
-- the first in the same window.
--
-- The row PO.SETTING ("Ask in a window when a party route arrives", In a
-- group) is on by default, as Flow's prompt; off, only the chat line asks.
-- Turned off while the window is open, the window closes at the next look
-- (Lazy's N1, lead section 1106; the settings tell no one of a change, so
-- the module looks every PO.EVERY seconds while the window is open).
--
-- LOOK ONLY: the window sends nothing; a button only calls PartyRoute's
-- Take or Keep, which send nothing either (Nav/PartyRoute.lua SAFETY).
--   PO.Declare(k) -> api     api.Show(from, steps) -> true when shown,
--                            api.Close(), api.Shown()
--   ns.partyOffer            the same api, declared at load.
-- Not tested in game.

local PO = {}
ns.PartyOffer = PO

PO.NAME = "partyOffer"
PO.ID = "partyOffer"
PO.SETTING = "party.offerWindow"
PO.HEADER = "Party route offer"
PO.LINE = "%s sent you a route of %d steps."
PO.WIDTH = 320
PO.HEIGHT = 110
PO.EVERY = 0.5      -- seconds between looks at the row while the window is open

function PO.Declare(k)
    local api = {}
    local ctx = nil
    local handle = nil

    local function client()
        if ctx then return ctx.client end
        return nil
    end

    local function problems(where, why)
        if k.problems then k.problems:add(PO.NAME, where, tostring(why)) end
    end

    local function on()
        if not ctx then return false end
        local ok, v = pcall(ctx.settings.get, ctx.settings, PO.SETTING)
        return not (ok and v == false)
    end

    -- PartyRoute's Take or Keep, then the arrow drawn again at once (as a
    -- link click does).
    local function choose(word)
        api.Close()
        local okU, pr = pcall(k.use, "partyRoute")
        if not okU or type(pr) ~= "table" or type(pr[word]) ~= "function" then return end
        local ok, err = pcall(pr[word])
        if not ok then problems(word, err) end
        local okA, arrow = pcall(k.use, "arrow")
        if okA and type(arrow) == "table" and type(arrow.Redraw) == "function" then pcall(arrow.Redraw) end
    end

    local function tree(from, steps)
        local P = ns.Nav and ns.Nav.PartyRoute
        local takeText, keepText = "Take", "Keep"
        if type(P) == "table" then takeText, keepText = P.FOLLOW, P.KEEP end
        local id = k.id or ns.id
        return ns.Kit.Window({ id = PO.ID, title = id.title .. ": " .. PO.HEADER,
            width = PO.WIDTH, height = PO.HEIGHT, fit = true, movable = true, closable = true, escape = true,
            children = {
                { kind = "line", key = "offer", text = PO.LINE:format(tostring(from), steps), wrap = true },
                { kind = "footer", buttons = {
                    { kind = "button", key = "take", text = takeText, onClick = function() choose("Take") end },
                    { kind = "button", key = "keep", text = keepText, onClick = function() choose("Keep") end },
                } },
            } })
    end

    function api.Show(from, steps)
        local c = client()
        if type(c) ~= "table" or type(c.kitWindow) ~= "function" or not on() then return false end
        if type(from) ~= "string" or from == "" then return false end
        if type(steps) ~= "number" then steps = 0 end
        local okT, t = pcall(tree, from, steps)
        if not okT or type(t) ~= "table" then
            problems("tree", t)
            return false
        end
        if handle then
            handle.update(t)
            handle.show(true)
            return true
        end
        local prefix = ""
        if k.id and type(k.id.framePrefix) == "string" then prefix = k.id.framePrefix end
        local point, width, height = ns.Kit.Place(nil, t)
        handle = c.kitWindow(PO.ID, t, {
            name = prefix .. "PartyOffer",
            point = point, width = width, height = height,
            onClose = function() end,
            failed = function(err) problems("draw", err) end,
        })
        if not handle then
            problems("window", "the client could not draw the window")
            return false
        end
        handle.show(true)
        return true
    end

    function api.Close()
        if handle then handle.close() end
    end

    function api.Shown()
        return handle ~= nil and handle.shown() == true
    end

    k:Setting({ key = PO.SETTING, scope = "account", type = "bool", default = true,
        label = "Ask in a window when a party route arrives", group = "party",
        help = "When a party member sends you their route, a small window asks whether to take it or stay on yours."
            .. " Off: only the chat line with its two links asks.",
        synonyms = { "party", "route", "offer", "window", "group" } })

    k:Module({
        name = PO.NAME,
        needs = { "client", "settings" },
        provides = { Show = api.Show, Close = api.Close, Shown = api.Shown },
        ticks = { { every = PO.EVERY, when = "always", run = function()
            if api.Shown() and not on() then api.Close() end
        end } },
        start = function(c) ctx = c end,
        stop = function()
            api.Close()
            ctx = nil
        end,
    })

    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.partyOffer = PO.Declare(ns)
