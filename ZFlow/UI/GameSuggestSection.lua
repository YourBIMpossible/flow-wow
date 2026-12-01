local _, ns = ...

-- GameSuggestSection: the "Suggested game settings" section of the
-- settings window (row F-14's drawing). The data is
-- Settings/GameSuggest.lua's: the game's own settings this add-on
-- suggests while levelling, kept apart from Z-Flow's own settings —
-- this section stands on the General and Appearance topic after its
-- groups, under its own heading.
--
-- One row per entry of GS.LIST, in its order: the name, the why on
-- the row (never hover-only), the suggested value and the value now
-- from GS.Current, and "Already matches" in words where it matches
-- — never colour alone. A value the game does not say reads "not
-- known" and claims no match either way.
--
-- F-12 (lead section 1080; Flow Modules/Setup.lua b657e6e5:1-4, the
-- picks :340-344): each row is a tick, "set this one to the
-- suggestion", every one ticked as the window opens, so a press with
-- no change does what it did before. Under the rows, five picks (our
-- own words, S.PICK_WORDS) set the ticks (GameSuggest.Pick). The ticks
-- live as long as the window: S.Clear puts them back. Nothing saved.
--
-- The one button under the rows, "Use these suggestions", is the
-- only thing that applies anything — nothing runs at load, login or
-- on a timer. GS.Apply is called once per press; in a fight it
-- refuses and writes nothing, and the button is greyed then too.
-- After a press, one result line per setting stands under the
-- button until the window closes: Done; Not changed, with the why;
-- or "Can't be set from here" for a setting the game gives add-ons
-- no way to change.
--
--   S.Rows(client, topic) -> the section's rows for SettingsOptions.Rows;
--     the entry rows name their topic, as every row on a topic page does
--   S.Apply(client)  -> runs the press; the line to say, or nil
--   S.Clear()        -> the result lines leave and the ticks are put
--                       back (the window closed)
--   S.Tick(name, on) -> one row's tick (F-12)
--   S.Pick(client, how) -> sets the ticks; the line to say, or nil
-- Fake client only; not tested in game.

local GS = ns.Settings and ns.Settings.GameSuggest
local S = {}
ns.GameSuggestSection = S

S.HEADING = "Suggested game settings"
S.SUB = "Game settings that help while levelling."
S.APPLY = "Use these suggestions"
S.ACTION = "gameSuggest.apply"
S.KEY = "gameSuggest."
S.SUGGESTS = "Suggests: "
S.NOW = "Yours now: "
S.NOT_KNOWN = "not known"
S.MATCHES = "Already matches"
S.COMBAT = "Settings can't change in combat."
S.DONE = " — Done"
S.REFUSED = " — Not changed — "
S.NO_CALL = " — Can't be set from here"
-- F-12: the ticks and the picks.
S.TICK = "gameSuggest.tick."
S.PICK = "gameSuggest.pick."
S.PICKS_LABEL = "Tick:"
S.PICK_WORDS = { all = "All", none = "None", suggest = "Only what would change",
    default = "Only where the game agrees", reset = "As set now" }
S.NO_DEFAULT_HEAD = "The game's own value is not known for"
S.NO_DEFAULT = S.NO_DEFAULT_HEAD .. " %s; those ticks are as they were."

-- The last press's result, kept until the window closes (S.Clear).
local last
-- F-12: the ticks, { [name] = bool }; a name not in it is ticked.
local chosen = {}

local function ticked(name) return chosen[name] ~= false end

local function choice()
    local out = {}
    if type(GS) ~= "table" or type(GS.LIST) ~= "table" then return out end
    for _, e in ipairs(GS.LIST) do out[e.name] = ticked(e.name) end
    return out
end

local function fighting(client)
    if type(client) ~= "table" or type(client.inCombat) ~= "function" then return true end
    local ok, v = pcall(client.inCombat)
    if ok and v == false then return false end
    return true
end

local function shownOf(row)
    local now = S.NOT_KNOWN
    if type(row.now) == "string" then now = row.now end
    local text = S.SUGGESTS .. tostring(row.value) .. " · " .. S.NOW .. now
    if row.matches == true then text = text .. " · " .. S.MATCHES end
    return text
end

function S.ResultLine(row)
    if type(row) ~= "table" then return nil end
    if row.result == "applied" then return tostring(row.name) .. S.DONE end
    if row.result == "noCall" then return tostring(row.name) .. S.NO_CALL end
    if row.result == "refused" then return tostring(row.name) .. S.REFUSED .. tostring(row.why or "bad") end
    return nil
end

function S.Rows(client, topic)
    local rows = {}
    if type(GS) ~= "table" or type(GS.LIST) ~= "table" then return rows end
    rows[#rows + 1] = { kind = "section", text = S.HEADING }
    rows[#rows + 1] = { kind = "note", text = S.SUB }
    local current = GS.Current(GS.LIST, client)
    for i = 1, #current do
        local row = current[i]
        local shown = shownOf(row)
        rows[#rows + 1] = { kind = "toggle", key = S.TICK .. tostring(row.name),
            label = tostring(row.name) .. ": " .. shown, value = ticked(row.name), settable = true,
            desc = row.why, shown = shown, topic = topic }
    end
    local picks = {}
    for i, how in ipairs(GS.PICKS) do picks[i] = { key = S.PICK .. how, label = S.PICK_WORDS[how] } end
    rows[#rows + 1] = { kind = "actions", label = S.PICKS_LABEL, actions = picks }
    rows[#rows + 1] = { kind = "actions", actions = {
        { key = S.ACTION, label = S.APPLY, enabled = not fighting(client) } } }
    if type(last) == "table" then
        if last.refused == "combat" then
            rows[#rows + 1] = { kind = "note", text = S.COMBAT }
        else
            for i = 1, #last do
                local line = S.ResultLine(last[i])
                if line then rows[#rows + 1] = { kind = "note", text = line } end
            end
        end
    end
    return rows
end

function S.Apply(client)
    if type(GS) ~= "table" or type(GS.Apply) ~= "function" then return nil end
    local result = GS.Apply(GS.LIST, client, choice())
    last = result
    if type(result) == "table" and result.refused == "combat" then return S.COMBAT end
    return nil
end

function S.Clear()
    last = nil
    chosen = {}
end

function S.Tick(name, on)
    if type(name) ~= "string" then return false end
    chosen[name] = on == true
    return true
end

function S.Pick(client, how)
    if type(GS) ~= "table" or type(GS.Pick) ~= "function" then return nil end
    local now, unknown = GS.Pick(GS.Current(GS.LIST, client), how, choice())
    chosen = now
    if #unknown > 0 then return S.NO_DEFAULT:format(table.concat(unknown, ", ")) end
    return nil
end
