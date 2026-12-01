local _, ns = ...

-- Bar advice (C-48, lead section 1038): a rotation spell you know that is
-- not on your action bars gets one advisor line, so you can place it and
-- have it suggested. Placing it takes the line away. Compared with Flow
-- Modules/Advisor/Builtins.lua:160-195; the words are ours (section 757).
--
-- Nothing is placed for the player: this only reads the bars.
-- Left out on purpose: Flow's "a key casts it directly" case (a spell bound
-- to a key and not to a bar). The client gives no read of key bindings to
-- spells, so a spell cast that way is still called missing.
-- Bars not known (client.actionSpells() answers nil): nothing is said.
-- The stance bar counts: client.actionSpells() reads it as slot 0 (Flow
-- checks it too, Builtins.lua:182).
--
--   list = BarAdvice.Missing(client, pack) -> sorted names, or nil
--   text = BarAdvice.Text(spell)
--   api  = BarAdvice.Declare(k[, packs])

ns.BarAdvice = {}
local BA = ns.BarAdvice

BA.NAME = "barAdvice"
BA.ADVISOR = "advisor"
BA.PREFIX = "bars."
BA.PRIORITY = 40
BA.LISTS = { "default", "aoe" }
BA.EVENTS = { "PLAYER_ENTERING_WORLD", "ACTIONBAR_SLOT_CHANGED", "SPELLS_CHANGED" }

function BA.Text(spell)
    return tostring(spell) .. " is not on your bars yet; place it to have it suggested."
end

local function isKnown(client, name)
    local id = client.spellId(name)
    local spell = nil
    if id ~= nil then spell = client.spell(id) end
    return type(spell) == "table" and spell.known == true
end

function BA.Missing(client, pack)
    local bars = client.actionSpells()
    if type(bars) ~= "table" then return nil end
    local out, seen = {}, {}
    local lists = nil
    if type(pack) == "table" then lists = pack.lists end
    if type(lists) ~= "table" then return out end
    for _, key in ipairs(BA.LISTS) do
        local rules = lists[key]
        if type(rules) ~= "table" then rules = {} end
        for _, rule in ipairs(rules) do
            local name = nil
            if type(rule) == "table" then name = rule.spell end
            if type(name) == "string" and not seen[name] then
                seen[name] = true
                if bars[name] == nil and isKnown(client, name) then out[#out + 1] = name end
            end
        end
    end
    table.sort(out)
    return out
end

function BA.Declare(k, packs)
    local api = {}
    local shown = {}
    k:Module({
        name = BA.NAME,
        needs = { "client", "bus" },
        provides = {},
        start = function(ctx)
            local client = ctx.client
            local function advisor()
                local ok, a = pcall(ctx.use, BA.ADVISOR)
                if ok and type(a) == "table" then return a end
                return nil
            end
            local function check()
                local a = advisor()
                if a == nil then return end
                local all = packs or ns.Packs
                local class = client.class()
                local pack = nil
                if type(all) == "table" and type(class) == "string" then pack = all[class] end
                local missing = BA.Missing(client, pack) or {}
                local want = {}
                for _, name in ipairs(missing) do
                    local id = BA.PREFIX .. name
                    want[id] = true
                    if not shown[id] and type(a.Add) == "function" then
                        pcall(a.Add, id, BA.Text(name), BA.PRIORITY)
                        shown[id] = true
                    end
                end
                for id in pairs(shown) do
                    if not want[id] then
                        if type(a.Remove) == "function" then pcall(a.Remove, id) end
                        shown[id] = nil
                    end
                end
            end
            for _, event in ipairs(BA.EVENTS) do ctx.bus:on(BA.NAME, event, check) end
        end,
    })
    return api
end

ns.barAdvice = BA.Declare(ns)
