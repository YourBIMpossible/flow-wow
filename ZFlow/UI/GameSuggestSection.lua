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
-- known" and claims no match either way. A row is information, not
-- a choice: there are no per-row ticks (that is F-12, later).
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
--   S.Clear()        -> the result lines leave (the window closed)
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

-- The last press's result, kept until the window closes (S.Clear).
local last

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
        rows[#rows + 1] = { kind = "info", key = S.KEY .. tostring(row.name), label = tostring(row.name),
            desc = row.why, shown = shownOf(row), topic = topic }
    end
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
    local result = GS.Apply(GS.LIST, client)
    last = result
    if type(result) == "table" and result.refused == "combat" then return S.COMBAT end
    return nil
end

function S.Clear()
    last = nil
end
