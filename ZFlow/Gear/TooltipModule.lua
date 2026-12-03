local _, ns = ...

-- The gear verdict on the game's item tooltip: hover a piece of gear and
-- read whether it is an upgrade for what you wear. The tooltip itself
-- gets one verdict, for the role gear is judged for; the per-role lines
-- below are for the readers that ask for them (RollHint, MerchantMarks,
-- the gear why word). It only reads and adds lines of text; nothing is
-- equipped, moved or picked up.
--
--   lines = GearTooltipModule.Lines(client, packs, link)
--   api   = GearTooltipModule.Declare(k[, packs])
--     api.hooked()   true once the client's item tooltip is being followed
--     api.errors()   how many tooltips could not be worked out
--   ns.use(GearTooltipModule.NAME) -> { Hooked = api.hooked, Errors = api.errors }
--
-- Lines: the lines for one item link, { { text, tone } ... }, or nil when
-- nothing is to be said (not gear, or no gear read on this client).
--   One line per role, in name order, when you can use the item; with
--   opts.role a role the pack scores (G31), that role's line alone; with
--   opts.dim too, the other roles' lines follow in tone "info" (dimmed).
--   opts.speedRole, when given, picks the speed line's role instead (false:
--   every role's). A line
--   that would read the same for every role (can't use; no verdict) is
--   said once. Each of these is asked of the client and may be missing:
--     client.gear(link)   the item, what you wear, dual wield
--     client.class()      which class pack (packs[class])
--     client.level()      your level; no such read, or no answer: not known
--   Not known is never an upgrade (Gear/Verdict.lua).
--   opts.single (fix-gearverdict; the item tooltip's own form): ONE
--   verdict line for the item, from the one comparison made for the role
--   it answers for -- opts.role when the pack scores it, else the pack's
--   first role. When that answer is an upgrade, it is the line ("Upgrade
--   for your hands (+2.9, heal)"); when it is not and the item is an
--   upgrade for another role the player keeps gear for (opts.keepRoles,
--   Gear/OffSpec.lua), the line folds to that answer instead, as the
--   original Flow's tooltip folded it: "Keep: better for heal (+2.9)".
--   When you are wearing the item (client.wornLinks() names it,
--   Items.Same; not read, or raising: not known, so not said), the one
--   line is "You're wearing this.". No score line and no vs line are
--   composed in this form: the comparison is presented once, so it
--   cannot contradict itself. (The per-role score and vs lines of G11 /
--   C-26 are gone from the module entirely; RollHint and MerchantMarks
--   read only "good" and "none" lines and lines[1], and pass no opts.)
--   Then, for a weapon whose speed was read, one speed line (G15,
--   Gear/WeaponSpeed.lua). An error working that line out leaves it off,
--   keeps the others, and is the second value: lines, err.
--
--   lines = GearTooltipModule.Why(client, packs, role)   the `gear why` word:
--     for each bag item (client.bagItems()) that is gear, once per link, its
--     verdict line for `role` (spec.role, else the pack's first role) and
--     its score; nothing for what is not gear; at most WHY_CAP items, then
--     "and N more". Look only.
--
-- The module: one setting row, account wide:
--   gear.tooltip        "Gear verdict on item tooltips", on by default
-- (The gear.tooltipScore row went with the score lines it switched; a
-- value saved for it is simply never read again.)
-- and the word `<slash> gear why` (with its help line) when diag is given.
-- At start it asks the client to be told about item tooltips:
--   client.onItemTooltip(fn) -> cancel;  fn(link, add);  add(text, r, g, b)
-- A client without that hook (none of its two routes works), or one that
-- refuses it, leaves the module started and quiet: hooked() is false. With
-- the setting off nothing is worked out and nothing is added. An error
-- while working a tooltip out adds nothing to that tooltip, is counted, and
-- is kept as one "gear" problem per distinct error; the module goes on.

local M = {}
ns.GearTooltipModule = M

M.NAME = "gearTooltip"
M.SETTING = "gear.tooltip"
M.ROLE = "spec.role"                    -- Rotation/Role.lua's setting

-- Words of the one-verdict form. Authored here.
M.WEARING = "You're wearing this."
-- fix-gearverdict: the fold, when the item is an upgrade only for a role
-- you keep gear for (the original Flow's verdict line: "Keep: better for
-- <role>"; Gear/OffSpec.lua's kept roles say which roles those are).
M.KEEP_BETTER = "Keep: better for %s (%s)"
-- C-42 (lead section 1037): a role held up to one of your own saved sets
-- (opts.roleSets, Gear/Sets.lua RoleSets), said once per such role; a
-- piece not with you or not read falls back to what you wear there.
M.AGAINST_SET = "%s is held up to your %s set."
-- One piece, or several (Plexy's nit, lead section 1047).
M.SET_MISSING_ONE = "%s is held up to your %s set; one of its pieces is not with you or not read,"
    .. " so what you wear is used there."
M.SET_MISSING = "%s is held up to your %s set; %d of its pieces are not with you or not read,"
    .. " so what you wear is used in their slots."
M.WORD = "gear"
M.WHY_CAP = 20
M.HELP = "why: each piece of gear in your bags with its verdict and score for your role. It changes nothing."
M.NO_GEAR = "No gear in your bags."
M.BAGS_UNREAD = "Your bags could not be read."

-- A line's colour by its tone: { r, g, b }. Authored here.
M.COLOUR = {
    same = { 1, 1, 1 },
    none = { 0.6, 0.6, 0.6 },
    info = { 0.6, 0.6, 0.6 },   -- a note, not a verdict (the weapon speed line)
}

-- F-23: a tone's r, g, b. Good and bad are the theme's (blue and orange with
-- the colour-blind setting); the others are this file's.
function M.Colour(tone, store)
    local r, g, b = ns.KitTheme.Tone(tone, store)
    if r then return r, g, b end
    local c = M.COLOUR[tone] or M.COLOUR.none
    return c[1], c[2], c[3]
end

-- One read of the client; nil when it has no such read.
local function ask(client, read, ...)
    if type(client) ~= "table" or type(client[read]) ~= "function" then return nil end
    return client[read](...)
end

-- The roles a pack has weights for, sorted.
local function rolesOf(pack)
    local out = {}
    if type(pack) == "table" and type(pack.weights) == "table" then
        for role, w in pairs(pack.weights) do
            if type(role) == "string" and type(w) == "table" then out[#out + 1] = role end
        end
    end
    table.sort(out)
    return out
end

local function finite(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- A score in words: whole, or to one decimal place ("10", "2.7").
local function amount(n)
    local rounded = math.floor(n * 10 + 0.5) / 10
    if rounded == math.floor(rounded) then return string.format("%d", rounded) end
    return string.format("%.1f", rounded)
end

-- C-26: a gain or loss with its sign ("+7.3", "-15"); one too small to
-- show (GearTooltip.SAME) is "0".
local function signed(n)
    if math.abs(n) < ns.GearTooltip.SAME then return "0" end
    if n < 0 then return "-" .. amount(-n) end
    return "+" .. amount(n)
end

-- The class pack and what the verdict needs of you: pack, level, skills.
local function whoOf(client, packs)
    local class = ask(client, "class")
    local pack = nil
    if type(packs) == "table" and class ~= nil then pack = packs[class] end
    -- G16: the skill lines you know; a read that raises is not read.
    local skills = nil
    local okSkills, readSkills = pcall(ask, client, "weaponSkills")
    if okSkills and type(readSkills) == "table" then skills = readSkills end
    return pack, ask(client, "level"), skills
end

-- Whether the item is one you wear: true, false, or nil when the worn
-- links are not known (no read, no answer, or the read raised).
local function wearing(client, link)
    if type(client) ~= "table" or type(client.wornLinks) ~= "function" then return nil end
    local ok, worn = pcall(client.wornLinks)
    if not ok or type(worn) ~= "table" then return nil end
    for _, wornLink in pairs(worn) do
        if ns.Items.Same(wornLink, link) then return true end
    end
    return false
end

function M.Lines(client, packs, link, opts)
    local gear = ask(client, "gear", link)
    if type(gear) ~= "table" then return nil end
    local pack, level, skills = whoOf(client, packs)
    local roles = rolesOf(pack)
    local single = type(opts) == "table" and opts.single == true

    local out, said = {}, {}
    local function keep(lines)
        for i = 1, #lines do
            if not said[lines[i].text] then
                said[lines[i].text] = true
                out[#out + 1] = lines[i]
            end
        end
    end
    -- G31: the role you chose (opts.role), when the pack scores it, is the
    -- only one whose verdict is said; none chosen, or one the pack does not
    -- score: every role's.
    local only = nil
    if type(opts) == "table" then
        for i = 1, #roles do
            if roles[i] == opts.role then only = opts.role end
        end
    end
    -- fix-gearverdict: the role the one-verdict form answers for: the
    -- chosen one when the pack scores it, else the pack's first role
    -- (the same fallback M.Why makes).
    local active = only
    if active == nil then active = roles[1] end
    -- Every role's comparison, kept for the one-verdict form: it is
    -- composed once, after the loop, from these.
    local byRole, firstLines, usableItem = {}, nil, false
    -- C-42: a set's piece where it is now: still worn in its slot (what
    -- the worn read gave), else in the bags, read as client.gear reads it.
    local function pieceOf(key, slot)
        local okW, wl = pcall(ask, client, "wornLinks")
        if okW and type(wl) == "table" and type(wl[slot]) == "string" and ns.Items.Key(wl[slot]) == key then
            local e = nil
            if type(gear.worn) == "table" then e = gear.worn[slot] end
            if type(e) == "table" then return e end
            return nil
        end
        local okB, bags = pcall(ask, client, "bagItems")
        if not okB or type(bags) ~= "table" then return nil end
        for _, row in ipairs(bags) do
            local item = nil
            if type(row) == "table" then item = row.item end
            if type(item) == "string" and ns.Items.Key(item) == key then
                local okG, g = pcall(ask, client, "gear", item)
                if okG and type(g) == "table" and type(g.stats) == "table" then return { kind = g.kind, stats = g.stats } end
                return nil
            end
        end
        return nil
    end
    local roleSets = nil
    if type(opts) == "table" and type(opts.roleSets) == "table" then roleSets = opts.roleSets end
    local setNotes, setNoteRoles = {}, {}
    -- With no role to score by, one pass still says why there is no verdict.
    for i = 1, math.max(#roles, 1) do
        local roleGear = gear
        local set = nil
        if roleSets and roles[i] ~= nil then set = roleSets[roles[i]] end
        if type(set) == "table" and ns.GearSets and type(ns.GearSets.RoleWorn) == "function" then
            local worn, missing = ns.GearSets.RoleWorn(set, gear.worn, pieceOf)
            roleGear = {}
            for key, v in pairs(gear) do roleGear[key] = v end
            roleGear.worn = worn
            if #missing > 0 then
                local text = M.SET_MISSING:format(roles[i], set.name, #missing)
                if #missing == 1 then text = M.SET_MISSING_ONE:format(roles[i], set.name) end
                setNotes[#setNotes + 1] = { text = text, tone = "info" }
            else
                setNotes[#setNotes + 1] = { text = M.AGAINST_SET:format(roles[i], set.name), tone = "info" }
            end
            setNoteRoles[#setNoteRoles + 1] = roles[i]
        end
        local lines, detail = ns.GearVerdict.Lines(roleGear, { pack = pack, role = roles[i], level = level,
                                                                skills = skills })
        if lines == nil then return nil end
        -- Whether you can use it does not depend on the role.
        local usable = type(detail.use) == "table" and detail.use.can == true
        if firstLines == nil then firstLines = lines end
        if usable then usableItem = true end
        if roles[i] ~= nil then
            local result = nil
            if type(detail) == "table" then result = detail.result end
            byRole[roles[i]] = { lines = lines, result = result }
        end
        if not usable then
            keep(lines)
        elseif single then
            -- Composed once, after the loop, from byRole.
        elseif only == nil or roles[i] == only then
            keep(lines)
        elseif opts.dim == true then
            -- Section 564 R3: another role's verdict, dimmed ("info").
            local dimmed = {}
            for j = 1, #lines do dimmed[j] = { text = lines[j].text, tone = "info" } end
            keep(dimmed)
        end
        if not usable then break end
    end
    -- fix-gearverdict: the one-verdict form, composed once from the one
    -- comparison made for the role it answers for (byRole): his own
    -- verdict when it is an upgrade, a fold to a kept role the item is
    -- better for when it is not, else his own verdict. A number is
    -- presented once, so it cannot contradict itself.
    if single and usableItem then
        if wearing(client, link) == true then
            out[#out + 1] = { text = M.WEARING, tone = "info" }
        else
            local mine = nil
            if active ~= nil then mine = byRole[active] end
            local kept = false
            if mine ~= nil and mine.lines ~= nil and mine.lines[1] ~= nil then
                local res = mine.result
                local upgrade = false
                if type(res) == "table" and res.verdict == "upgrade" and finite(res.delta)
                    and res.delta >= ns.GearTooltip.SAME then
                    upgrade = true
                end
                if upgrade then
                    keep(mine.lines)
                    kept = true
                else
                    local fold = nil
                    if type(res) == "table" and (res.verdict == "same" or res.verdict == "worse")
                        and type(opts.keepRoles) == "table" then
                        for i = 1, #roles do
                            local other = byRole[roles[i]]
                            if fold == nil and roles[i] ~= active and other ~= nil
                                and type(other.result) == "table" and other.result.verdict == "upgrade"
                                and finite(other.result.delta) and other.result.delta >= ns.GearTooltip.SAME
                                and opts.keepRoles[roles[i]] == true then
                                fold = { role = roles[i], delta = other.result.delta }
                            end
                        end
                    end
                    if fold ~= nil then
                        out[#out + 1] = { text = M.KEEP_BETTER:format(fold.role, signed(fold.delta)), tone = "info" }
                        kept = true
                    end
                end
            end
            if not kept then
                if mine ~= nil and mine.lines ~= nil then keep(mine.lines) end
                if #out == 0 and firstLines ~= nil then keep(firstLines) end
            end
        end
    end
    -- C-42: which roles were held up to one of your sets. The one-verdict
    -- form says only the role it answers for.
    if single then
        for i = 1, #setNotes do
            if setNoteRoles[i] == active then keep({ setNotes[i] }) end
        end
    else
        keep(setNotes)
    end
    -- G15: a weapon's speed, last, with the pack's weaponSpeed preferences:
    -- the chosen role's alone (opts.role) when the pack has one for it, else
    -- every role's. An error here keeps the verdict lines and comes back as
    -- the second value.
    local ok, speed = pcall(function()
        local W = ns.GearWeaponSpeed
        local prefs
        if type(pack) == "table" then prefs = pack.weaponSpeed end
        local chosen
        if type(opts) == "table" then
            chosen = opts.role
            if opts.speedRole ~= nil then chosen = opts.speedRole or nil end
        end
        if type(prefs) == "table" and type(chosen) == "string" and type(prefs[chosen]) == "table" then
            prefs = { [chosen] = prefs[chosen] }
        end
        return W.Line(W.From(gear), prefs)
    end)
    if not ok then return out, speed end
    -- Its own tone, "info": readers of these lines (RollHint, MerchantMarks)
    -- take "none" as a no-verdict, which a speed note is not.
    if type(speed) == "table" then keep({ { text = speed.text, tone = "info" } }) end
    return out
end

-- The role chosen (spec.role) when the pack has weights for it, else the
-- first role by name; nil with none.
local function roleFor(roles, chosen)
    for i = 1, #roles do
        if roles[i] == chosen then return chosen end
    end
    return roles[1]
end

function M.Why(client, packs, chosen)
    local ok, stacks = pcall(ask, client, "bagItems")
    if not ok or type(stacks) ~= "table" then return { M.BAGS_UNREAD } end
    local pack, level, skills = whoOf(client, packs)
    local role = roleFor(rolesOf(pack), chosen)
    local found, seen, failed = {}, {}, 0
    for i = 1, #stacks do
        local link = nil
        if type(stacks[i]) == "table" then link = stacks[i].item end
        if type(link) == "string" and link ~= "" and not seen[link] then
            seen[link] = true
            -- GT2-3: one item's read raising is skipped and counted.
            local okGear, gear = pcall(ask, client, "gear", link)
            if not okGear then failed = failed + 1 end
            local lines, detail = nil, nil
            if okGear and type(gear) == "table" then
                lines, detail = ns.GearVerdict.Lines(gear, { pack = pack, role = role, level = level,
                                                             skills = skills })
            end
            if type(lines) == "table" and type(lines[1]) == "table" and type(detail) == "table" then
                local text = link .. ": " .. lines[1].text
                local result = detail.result
                local usable = type(detail.use) == "table" and detail.use.can == true
                if usable and type(result) == "table" and finite(result.score) then
                    text = text .. "; score " .. amount(result.score)
                end
                found[#found + 1] = text
            end
        end
    end
    if #found == 0 and failed == 0 then return { M.NO_GEAR } end
    local out = {}
    if #found > 0 then
        local title = "Gear in your bags:"
        if role ~= nil then title = "Gear in your bags, for " .. role .. ":" end
        out[1] = title
        for i = 1, math.min(#found, M.WHY_CAP) do out[#out + 1] = found[i] end
        if #found > M.WHY_CAP then out[#out + 1] = "and " .. (#found - M.WHY_CAP) .. " more" end
    end
    if failed > 0 then
        local noun = "items"
        if failed == 1 then noun = "item" end
        out[#out + 1] = failed .. " " .. noun .. " could not be read."
    end
    return out
end

-- The gear word: "why" lists the bags; anything else says how.
function M.Run(k, rest, packs)
    local word = tostring(rest or ""):lower():match("^%s*(%S*)")
    if word ~= "why" then
        local slash = ""
        if type(k.id) == "table" and type(k.id.slash) == "string" then slash = k.id.slash end
        return { "Say " .. tostring(slash) .. " " .. M.WORD .. " why to list the gear in your bags "
                 .. "with its verdict and score." }
    end
    local chosen = nil
    if type(k.settings) == "table" then chosen = k.settings:get(M.ROLE) end
    return M.Why(k.client, packs or ns.Packs, chosen)
end

function M.Declare(k, packs, diag)
    local api = {}
    local hooked, errors, cancel = false, 0, nil
    local seen = {}
    function api.hooked() return hooked end
    function api.errors() return errors end

    local function run(rest)
        local ok, lines = pcall(M.Run, k, rest, packs)
        if not ok then
            local text = tostring(lines)
            if type(k.problems) == "table" then k.problems:add("gear", "why", text) end
            lines = { "The gear check failed: " .. text }
        end
        for i = 1, #lines do k.client.print(k.id.title .. ": " .. lines[i]) end
        return false
    end
    api.run = run
    if diag and type(diag.commands) == "table" then
        diag.commands[M.WORD] = run
        if type(diag.help) == "table" then diag.help[M.WORD] = M.HELP end
    end

    k:Module({
        name = M.NAME,
        needs = { "client", "store", "bus" },
        settings = { {
            key = M.SETTING, scope = "account", type = "bool", default = true,
            label = "Gear verdict on item tooltips",
            help = "Hover a piece of gear to read whether it is an upgrade for what you wear. It changes nothing.",
            group = "gear", synonyms = { "upgrade", "tooltip", "compare", "armor", "weapon" },
        } },
        provides = { Hooked = api.hooked, Errors = api.errors },
        start = function(ctx)
            if type(ctx.client.onItemTooltip) ~= "function" then return end
            local got = ctx.client.onItemTooltip(function(link, add)
                if ctx.settings:get(M.SETTING) ~= true or type(add) ~= "function" then return end
                -- One verdict (fix-gearverdict), for the role gear is
                -- judged for (GearRole: the role chosen, else dps), from
                -- the one comparison made for it; the speed line names
                -- the chosen role's preference.
                local chosen = ctx.settings:get(M.ROLE)
                local role = ns.GearRole.Active(chosen)
                local opts = { role = role, single = true, speedRole = chosen or false }
                -- The roles he keeps gear for (Gear/OffSpec.lua), for the
                -- verdict's fold to a role the item is better for; a read
                -- that fails leaves no fold, never a wrong one.
                if ns.GearOffSpec and type(ns.GearOffSpec.KeptRoles) == "function" then
                    local okKept, kept = pcall(ns.GearOffSpec.KeptRoles, ctx.client, ctx.store, packs or ns.Packs)
                    if okKept and type(kept) == "table" then opts.keepRoles = kept end
                end
                -- C-42: roles tied to one of your own saved sets.
                if ns.GearSets and type(ns.GearSets.RoleSets) == "function" then
                    opts.roleSets = ns.GearSets.RoleSets(ctx.store)
                end
                -- Every line is worked out before the first is added, so an
                -- error leaves the tooltip as the game made it.
                local ok, lines, partErr = pcall(M.Lines, ctx.client, packs or ns.Packs, link, opts)
                local err = partErr
                if not ok then err = lines end
                if err ~= nil then
                    errors = errors + 1
                    local text = tostring(err)
                    if not seen[text] then
                        seen[text] = true
                        k.problems:add("gear", "tooltip", text)
                    end
                end
                if not ok then return end
                for i = 1, #(lines or {}) do
                    local r, g, b = M.Colour(lines[i].tone, ctx.store)
                    add(lines[i].text, r, g, b)
                end
            end)
            if type(got) == "function" then
                cancel, hooked = got, true
            end
        end,
        stop = function()
            if cancel then cancel() end
            cancel, hooked = nil, false
        end,
    })
    return api
end

-- The addon's own: declared when this file loads, started at login.
ns.gearTooltip = M.Declare(ns, nil, ns.diag)
