local _, ns = ...

-- Owner fault 2, reopened 2026-12-01: the batch-14 fix stopped
-- Nav/ProfFeed.lua's F.Step attaching the other professions' lines, and
-- the lead closed the flag with F.Placed and Nav/ProfStep.lua left as
-- they were. The owner's screen (19:41 PST, a build with F7 in it)
-- still showed the wall under the arrow:
--   Blacksmithing anvil / Make Bronze Battle Axe: a sure Blacksmithing
--   point / Cooking: train the next rank / Buy 1 Bruiseweed at the
--   auction house / Fishing: train the next rank / Mining: gather /
--   you're here
-- That stack is the OLDER step (Nav/ProfStep.lua's station step: label
-- "<prof> <kind>", detail the craft line) with F.Also's lines attached
-- by the profStep module's Step (N.ProfWithAlso, since removed), plus
-- the same attachment inside F.Placed for a pick in words with a known
-- place. Second reopening (2026-12-01 21:42, batch 21): the stack was
-- still on the owner's screen, drawn by UI/Arrow.lua from a step's
-- `also` list — that draw path is closed too, in
-- Tests/UI/ArrowProfWallFaultTests.lua.
-- An arrow step shows its OWN lines only; the other professions' steps
-- stay in the Professions window and in F.Lines ("/zflow prof plan").
-- Made-up names and places only. Not tested in game.

local N = ns.Nav
local T = {}

local function has(t)
    local ok = type(N.ProfFeed) == "table" and type(N.ProfFeed.Pick) == "function"
        and type(N.ProfFeed.Placed) == "function" and type(N.ProfStepDeclare) == "function"
    t.ok(ok, "Nav/ProfFeed.lua and Nav/ProfStep.lua give the pieces")
    return ok
end

-- A feed result whose rows carry one errand for each of four other
-- professions, in the shapes the owner's screen showed.
local function feedResult()
    local long = "Train the next rank of this trade at its trainer in a city"
    return N.ProfFeed.Pick({
        names = { "Blacksmithing", "Cooking", "Fishing", "Herbalism", "Mining" },
        readings = {
            Blacksmithing = { skill = 100, max = 150 },
            Cooking = { skill = 40, max = 75 },
            Fishing = { skill = 1, max = 75 },
            Herbalism = { skill = 50, max = 75 },
            Mining = { skill = 60, max = 75 },
        },
        plan = function(prof)
            if prof == "Cooking" then return { { kind = "train_tier", text = long } } end
            if prof == "Fishing" then return { { kind = "train_tier", text = long } } end
            if prof == "Herbalism" then return { { kind = "buy_auction", text = "Buy 1 Bruiseweed at the auction house" } } end
            if prof == "Mining" then return { { kind = "gather", text = "Mine the copper veins of the hills for a long while" } } end
            return {}
        end,
        cont = 1,
        contOf = function() return 1 end,
        contName = function() return nil end,
    })
end

T["fault 2 r2: a placed pick keeps its own look line and no other profession's"] = function(t)
    if not has(t) then return end
    local result = feedResult()
    result.pick = { prof = "Tailoring", rank = 4,
        step = { kind = "craft", station = "anvil", look = "Look for an anvil, by a blacksmith in a town.",
                 text = "Make 2 Test Blade at an anvil (Tailoring 10 of 75)" },
        text = "Make 2 Test Blade at an anvil (Tailoring 10 of 75)", look = "Look for an anvil, by a blacksmith in a town." }
    local step = N.ProfFeed.Placed(result, { map = 1411, x = 0.3, y = 0.5 }, 1)
    t.ok(type(step) == "table", "a placed step")
    if type(step) ~= "table" then return end
    t.eq(step.detail, result.pick.text, "the pick's own words")
    t.eq(step.look, "Look for an anvil, by a blacksmith in a town.",
        "only the pick's own look line rides under it: no Cooking, Fishing, Herbalism or Mining line")
    t.eq(step.also, nil, "no also list at all (owner fault 2, second reopening)")
end

T["fault 2 r2: a placed pick with nothing of its own under it has no also lines"] = function(t)
    if not has(t) then return end
    local result = feedResult()
    result.pick = { prof = "Tailoring", rank = 4,
        step = { kind = "learn_recipe", text = "Learn it at Tess" }, text = "Learn it at Tess" }
    local step = N.ProfFeed.Placed(result, { map = 1411, x = 0.3, y = 0.5 }, 1)
    t.ok(type(step) == "table", "a placed step")
    if type(step) ~= "table" then return end
    t.eq(step.label, "Learn it at Tess", "the pick's own words still label it")
    t.eq(step.also, nil, "no other profession's line rides under the needle")
end

-- The profStep module's Step, declared against a stub kernel and
-- context: the feed's pick is words of rank 6, so the older step (the
-- Blacksmithing station step below) is the one shown.
local function moduleStep(t)
    local readings = {
        Blacksmithing = { skill = 100, max = 150 },
        Cooking = { skill = 40, max = 75 },
        Fishing = { skill = 1, max = 75 },
        Herbalism = { skill = 50, max = 75 },
        Mining = { skill = 60, max = 75 },
    }
    local savedByPath = {
        ["learned.facts.profSkill"] = readings,
        ["learned.facts.recipeBook"] = { ["Bronze Battle Axe"] = { profession = "Blacksmithing" } },
        ["learned.recipeColors"] = { ["Bronze Battle Axe"] = { optimal = { lo = 90, hi = 110 } } },
        ["learned.keyStations"] = { { kind = "anvil", map = 1411, x = 0.6, y = 0.5 } },
    }
    local store = {}
    function store.get(_, _, path) return savedByPath[path] end
    local client = {}
    function client.professions()
        return { Blacksmithing = true, Cooking = true, Fishing = true, Herbalism = true, Mining = true }
    end
    function client.position() return { map = 1411, x = 0.5, y = 0.5 } end
    function client.zone() return { cont = 1 } end
    function client.faction() return "Horde" end
    function client.mapSize() return { w = 1000, h = 1000 } end
    function client.level() return 26 end
    local result = feedResult()
    local feed = {}
    function feed.Off() return false end
    function feed.Step()
        return { still = true, lines = { "Open your Cooking window once" } },
            { prof = "Cooking", rank = 6, step = { kind = "train_tier" } }, result
    end
    local mod
    local k = {}
    function k.Setting(_, _) end
    function k.Module(_, m) mod = m end
    local api = N.ProfStepDeclare(k)
    if type(mod) ~= "table" or type(mod.start) ~= "function" then
        t.ok(false, "the profStep module was declared")
        return nil
    end
    local ctx = {
        settings = { get = function() return nil end },
        client = client,
        store = store,
        use = function(name)
            if name == "profFeed" then return feed end
            return nil
        end,
    }
    mod.start(ctx)
    return api.step()
end

T["fault 2 r2: the older station step shown carries its own lines only"] = function(t)
    if not has(t) then return end
    local step = moduleStep(t)
    t.ok(type(step) == "table", "a step is shown")
    if type(step) ~= "table" then return end
    t.eq(step.label, "Blacksmithing anvil", "the station step's own label, as on the owner's screen")
    t.eq(step.detail, "Make Bronze Battle Axe: a sure Blacksmithing point", "the station step's own craft line")
    t.eq(step.also, nil, "no other profession's errand rides under it")
    t.eq(step.lines, nil, "no lines were stacked onto it either")
end

T["fault 2 r2: a profession step the feed picks shows its own line only"] = function(t)
    if not has(t) then return end
    local step = moduleStep(t)
    t.ok(type(step) == "table", "a step is shown")
    if type(step) ~= "table" then return end
    local all = {}
    if type(step.lines) == "table" then
        for _, line in ipairs(step.lines) do all[#all + 1] = line end
    end
    if type(step.also) == "table" then
        for _, line in ipairs(step.also) do all[#all + 1] = line end
    end
    for _, line in ipairs(all) do
        t.ok(line ~= "Cooking: train the next rank", "no Cooking errand under the arrow")
        t.ok(line ~= "Fishing: train the next rank", "no Fishing errand under the arrow")
        t.ok(line ~= "Buy 1 Bruiseweed at the auction house", "no Herbalism errand under the arrow")
        t.ok(line ~= "Mining: gather", "no Mining errand under the arrow")
    end
end

return T
