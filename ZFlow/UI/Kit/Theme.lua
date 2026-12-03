-- The window kit's one theme file (lead section 303 item 3): every size,
-- colour, font and Blizzard part name a kit window uses. The owner's later
-- art pass changes the look of every window here and nowhere else.
--
-- The window skin is our own baked art: texture files under ZFlow/Art
-- (made by tools/make-kit-art.py), named in the `skin` table below and
-- planned by UI/Kit/Skin.lua. The game's own templates, font objects,
-- icons and GameTooltip are still asked for by name for the parts the
-- game draws — the search box, the buttons' behaviour, the text. The
-- checklist followed is the SaneUI project's Doc/guides/gui-development.md
-- (github.com/GlennDrescher/SaneUI, MIT): find the nearest Blizzard window
-- and build from its templates, fonts by font object, close on Escape,
-- keep the window on screen, and say of each window whether it was tried
-- in the game. None of its code is here. Tried in the game: not yet.
--
-- Pure data: no client and no kernel. UI/Kit.lua hands it out as Kit.look.
local _, ns = ...

-- Every size, colour, font and stock art name a kit window uses. The client
-- reads it; no window and no part writes a colour or a size of its own.
-- Each art entry is the name tried first and what is drawn when this client
-- does not have it. None of the art names has been seen in game on 16001
-- except those Core/Client.lua already used: first guesses. A template is
-- asked for by a protected create when its part is made: the part is the
-- game's own when that works, else the kit's plain panel (lead sections 297
-- item 4 and 303). A picture cannot be asked that way, so `unproven` names
-- the pictures not yet seen on 16001: the plain form is drawn for each
-- until its key is taken out.
ns.KitTheme = {
    size = {
        pad = 12, gap = 8, gapSmall = 4,
        title = 24,
        rowHeight = 28, rowHeightDesc = 42, lineHeight = 24,
        icon = 20, coin = 12,
        header = 32, tab = 24, section = 24,
        topicWidth = 180, topicRow = 24,
        -- K-0 (2026-11-26): the shared parts — a card's least height and
        -- padding, the gap between a grid's cards, a bar's height.
        cardMin = 40, cardPad = 8, gridGap = 8, barHeight = 14,
        -- Lead section 340: the pane's page heading (the retail Settings
        -- window's category title).
        pageTitle = 36,
        controlColumn = 200,
        button = 22, buttonMin = 96, buttonPad = 24,
        check = 24, search = 180, scrollBar = 18,
        footer = 36, grip = 16, numberValue = 60,
        wheelLines = 3,
        edge = 1, gripCorner = 12, choiceButtons = 3,
        -- Modern chrome (the owner's approved sample, 2026-12-01): the kit
        -- window's corner radius. The skin's frame sheet (below) was
        -- rendered at this radius and Skin.lua's frame plan carries it;
        -- the two are pinned together by the skin tests. The flat
        -- fallback still draws square corners.
        corner = 10,
    },
    color = {
        -- The window chrome is the owner's two-grey scheme (2026-12-01,
        -- replacing the navy of the first modern sample): dark charcoal
        -- fill #17171a, border #333333, and the game's own artifact gold
        -- #e6cc80 as the accent. The sunken tone below (inset) carries
        -- #101013; the lighter card grey #2e2e34 is `surface`; the
        -- title-bar tone #222222 is `titleBar`.
        accent = { 0.902, 0.8, 0.502, 1 },
        text = { 1, 1, 1, 1 },
        textDim = { 0.75, 0.75, 0.75, 1 },
        textOff = { 0.5, 0.5, 0.5, 1 },
        good = { 0.3, 1, 0.4, 1 },
        warn = { 1, 0.62, 0, 1 },
        bad = { 1, 0.25, 0.25, 1 },
        fill = { 0.09, 0.09, 0.102, 0.92 },
        inset = { 0.063, 0.063, 0.075, 0.35 },
        edge = { 0.2, 0.2, 0.2, 1 },
        -- The solid card/row face (#2e2e34, the lighter grey): the client
        -- painter reads this field and paints card and row faces solid
        -- with it instead of the white wash (stripe/hover).
        surface = { 0.180, 0.180, 0.204, 1 },
        -- The title bar's flat tone (#222222, the sample's): what the
        -- painter paints the title strip when the skin's strip (below)
        -- does not draw. The strip's own art carries the same family
        -- with its shading baked in.
        titleBar = { 0.133, 0.133, 0.133, 1 },
        divider = { 1, 1, 1, 0.12 },
        stripe = { 1, 1, 1, 0.04 },
        hover = { 1, 1, 1, 0.08 },
        selected = { 1, 0.82, 0, 0.18 },
        -- The coin letters, drawn when a coin icon is missing.
        gold = { 1, 0.82, 0, 1 },
        silver = { 0.78, 0.78, 0.78, 1 },
        copper = { 0.72, 0.45, 0.2, 1 },
    },
    -- How strongly a stock highlight picture is drawn (blended in).
    alpha = { rowHighlight = 0.5, topicHighlight = 0.6 },
    coinLetter = { gold = "g", silver = "s", copper = "c" },
    -- The mark at the right of a section that folds.
    foldMark = { open = "-", closed = "+" },
    -- The route-gradient mark in a kit window's title bar (the owner's
    -- approved modern sample, 2026-12-01). Data only today: the client
    -- ignores it until the lead wires it into c.kitWindow. The anchor word
    -- "titleLeft": the mark sits in the title bar, immediately left of the
    -- title text, with `gap` pixels between the mark and the text. The
    -- gradient runs at `angle` degrees (135 in the sample: from the top
    -- left to the bottom right) through `stops`, each stop a position
    -- from 0 to 1 and a colour. The mark's own corners are rounded by
    -- `corner`, drawn the same way as size.corner.
    mark = {
        size = 22, corner = 6, gap = 10,
        anchor = "titleLeft", angle = 135,
        stops = {
            { 0, { 0.482, 0.361, 1, 1 } },
            { 0.55, { 0.239, 0.545, 1, 1 } },
            { 1, { 1, 0.604, 0.239, 1 } },
        },
    },
    -- The window skin (the owner's art pass, 2026-12-02): our own baked
    -- textures, one entry per kit element, each naming its file under
    -- ZFlow/Art (tex, no extension — the game path is Skin.lua's to
    -- build) and the geometry of its sheet in texture pixels: texSize
    -- (a square sheet) or texW/texH, the slice a nine-slice plan cuts
    -- at, and the scale the sheet is drawn at in game pixels. The frame
    -- also names out (the shadow's reach outside the window, game px),
    -- band (the frame band's width inside the window, game px — the
    -- title strip stands inside it) and radius (its corner, rendered
    -- at size.corner; the skin tests pin the two together); the button
    -- also names down, its pressed face's file. UI/Kit/
    -- Skin.lua plans the pieces from this table alone; an element with
    -- no entry keeps the flat form the painter draws today, so the art
    -- can land element by element and a missing file never breaks a
    -- window. Made by tools/make-kit-art.py; regenerate, never edit
    -- the .tga files by hand.
    skin = {
        frame = { tex = "KitFrame", texSize = 256, slice = 48, scale = 0.5, out = 8, band = 12, radius = 10 },
        title = { tex = "KitTitle", texW = 256, texH = 64 },
        card = { tex = "KitCard", texSize = 128, slice = 32, scale = 0.5 },
        button = { tex = "KitButton", texW = 128, texH = 64, cap = 32, scale = 0.5, down = "KitButtonDown" },
        ground = { tex = "KitGround" },
    },
    unproven = {
        rowHighlight = true, topicHighlight = true, iconBorder = true,
        grip = true, gripOver = true, gripDown = true,
    },
    font = {
        title = "GameFontNormal",
        heading = "GameFontNormal",
        label = "GameFontHighlight",
        small = "GameFontHighlightSmall",
        off = "GameFontDisableSmall",
        big = "GameFontNormalLarge",
        -- Lead section 340, first guess on 16001; the plain form is big.
        pageTitle = "GameFontHighlightHuge",
    },
    -- Pictures a window puts on its own rows, by what they mean: a window
    -- file takes them from here (Kit.look.icon.questInLog) and names no
    -- picture itself. The game's own quest marks. First guesses, none seen
    -- in game on 16001; a picture the client lacks leaves the row without
    -- an icon.
    icon = {
        questInLog = "Interface\\GossipFrame\\ActiveQuestIcon",
        questAvailable = "Interface\\GossipFrame\\AvailableQuestIcon",
        questLater = "Interface\\GossipFrame\\IncompleteQuestIcon",
        questNotForYou = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
        -- A boss whose face the client cannot give (client.creatureIcon):
        -- the game's skull raid mark, the picture the original Flow's
        -- nameplate marks use for a boss kind. A boss row is never left
        -- as bare words.
        boss = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
    },
    art = {
        -- Pictures only. The game's templates are named in Core/Client.lua
        -- alone (its kitWindow), each keyed to its row of UI/Kit/Parts.lua.
        rowHighlight = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
        topicHighlight = "Interface\\Buttons\\UI-Listbox-Highlight",
        iconBorder = "Interface\\Buttons\\UI-Quickslot2",
        iconMissing = "Interface\\Icons\\INV_Misc_QuestionMark",
        grip = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up",
        gripOver = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight",
        gripDown = "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down",
        gold = "Interface\\MoneyFrame\\UI-GoldIcon",
        silver = "Interface\\MoneyFrame\\UI-SilverIcon",
        copper = "Interface\\MoneyFrame\\UI-CopperIcon",
    },
}

-- F-23 (lead section 1121): good and bad, picked by the colour-blind
-- setting (the arrow palette, layout.arrowPalette). With it set they are
-- blue and orange, not green and red. Callers ask here each time a line is
-- coloured and keep no table of their own; a word beside a colour says the
-- same thing, so the colour is never the only sign.
local Theme = ns.KitTheme
Theme.PALETTE_PATH = "layout.arrowPalette"
Theme.toneColourBlind = {
    good = { 0.34, 0.71, 0.91, 1 },
    bad = { 0.84, 0.37, 0, 1 },
}

-- true when the saved palette word is the colour-blind one. One source
-- with the arrow (Twin's CH2): the word is read through
-- ns.Nav.ArrowPaletteKey (Nav/ArrowLayout.lua), so a word the arrow does
-- not take is standard here too.
function Theme.ColourBlind(store)
    if type(store) ~= "table" or type(store.get) ~= "function" then return false end
    local ok, word = pcall(store.get, store, "account", Theme.PALETTE_PATH)
    if not ok or type(word) ~= "string" then return false end
    local nav = ns.Nav
    if type(nav) ~= "table" or type(nav.ArrowPaletteKey) ~= "function" then return false end
    return nav.ArrowPaletteKey(word) == "colourBlind"
end

-- r, g, b, a of "good" or "bad" for this store's setting; nil for any
-- other word.
function Theme.Tone(word, store)
    if word ~= "good" and word ~= "bad" then return nil end
    local c = Theme.color[word]
    if Theme.ColourBlind(store) then c = Theme.toneColourBlind[word] end
    return c[1], c[2], c[3], c[4]
end
