-- The load order of every Lua file in this folder. The TOC is generated from
-- it (tools/zflow-toc.ps1), the offline runner loads from it
-- (tools/zflow-tests.ps1) and the structure check compares the folder with
-- it (tools/zflow-structure.ps1).
--
-- To add a file: put its path, relative to this folder, with forward
-- slashes, where it should load. Kernel first; a feature file may then use
-- anything on ns. A file marked dev = true is loaded by the offline runner
-- but never listed in the TOC. Test files (Tests/**) are not listed here:
-- the runner finds them itself.
return {
    interface = 16001,
    version = "0.1.0",
    -- Bag add-ons whose item buttons get the bag marks and badges when they
    -- are loaded (Core/Client.lua, bag replacements); never required.
    optionalDeps = { "Bagnon", "BagBrother" },
    files = {
        -- Kernel
        "Core/Identity.lua",
        "Core/Client.lua",
        { "Core/ClientFake.lua", dev = true },
        "Core/Reads.lua",
        "Core/Report.lua",
        "Core/Store.lua",
        "Core/Settings.lua",
        "Core/Bus.lua",
        "Core/Scheduler.lua",
        "Core/Kinds.lua",
        "Core/Guard.lua",
        "Core/Module.lua",
        "Core/Kernel.lua",
        "Core/Diag.lua",
        -- F-03 (lead section 850): the api word's report, from the saved check (after Diag).
        "Core/ApiReport.lua",
        "Items/Drops.lua",
        "Items/LootLeft.lua",
        "UI/Perf.lua",
        "Core/Sound.lua",
        "UI/MoveGuides.lua",
        "Core/Facts.lua",
        -- FLOW-PARITY F-04: the self-test word, which asks each guarded read once; it only reads (after Diag).
        "Core/SelfTest.lua",
        "Core/InviteAdvice.lua",
        "UI/Export.lua",
        "Items/PriceChart.lua",
        "Items/HaveTip.lua",
        "Gear/MerchantButtons.lua",
        "Items/AuctionLog.lua",
        "UI/CopyBox.lua",
        "UI/Advisor.lua",
        "UI/Alerts.lua",
        "UI/Setup.lua",
        "UI/Kit/Parts.lua",
        "UI/Kit/Theme.lua",
        "UI/Kit/Skin.lua",
        "UI/Kit.lua",
        "UI/Kit/IntroName.lua",
        "UI/KitProbe.lua",

        -- Import
        "Import/FromFlow.lua",
        "Import/Stored.lua",

        -- Settings
        "Settings/Model.lua",
        "Settings/Topics.lua",
        "Settings/Rows.lua",
        "Settings/GameSuggest.lua",

        -- Items
        "Items/Key.lua",
        "Items/Resources.lua",
        "Items/TooltipHave.lua",
        "Items/Prices.lua",
        "Items/PriceObserve.lua",
        "Items/PriceWatch.lua",
        "Items/Disposition.lua",
        "Items/TooltipDisposition.lua",
        "Items/Bank.lua",
        "Items/Reservations.lua",
        "Items/LootNote.lua",
        -- G2, show only (lead section 397 lane B item 9): the repair cost said at a merchant that repairs (after Prices).
        "Items/RepairCost.lua",
        "Items/Plan.lua",
        "Items/Present.lua",
        "Items/CraftHint.lua",
        "Items/SkillUps.lua",
        "Items/SkillBoosters.lua",
        "Items/CraftQueue.lua",
        -- FLOW-PARITY E-57: how far a run of crafts is and about how long is left, data only (after CraftQueue).
        "Items/CraftProgress.lua",
        "Items/Sell.lua",
        "Items/Repair.lua",
        "Items/SellView.lua",
        "Items/SellThese.lua",
        "Items/PriceLookup.lua",
        "Items/PriceList.lua",

        -- Gear
        "Gear/Score.lua",
        "Gear/Read.lua",
        "Gear/CanUse.lua",
        "Gear/Usable.lua",
        "Gear/WeaponSkill.lua",
        "Gear/WeaponSpeed.lua",
        "Gear/Verdict.lua",
        "Gear/Tooltip.lua",
        "Gear/TooltipModule.lua",
        "Gear/MerchantMarks.lua",
        "Gear/RewardMark.lua",
        "Gear/MerchantShow.lua",
        "Items/BagMarks.lua",
        "Items/AuctionOverDisenchant.lua",
        "Gear/RollHint.lua",
        "Gear/Sets.lua",
        "Gear/SetIcons.lua",
        "Gear/OffSpec.lua",
        "Gear/SetRecipes.lua",

        -- Rotation and classes
        "Rotation/Pack.lua",
        "Rotation/Snapshot.lua",
        "Rotation/BuffFood.lua",
        "Rotation/HealItems.lua",
        "Rotation/FoodAdvice.lua",
        "Rotation/FightType.lua",
        "Rotation/Choose.lua",
        "Rotation/KeyPlan.lua",
        "Rotation/Cast.lua",
        "Rotation/Reader.lua",
        "UI/SpellCard.lua",
        -- FLOW-PARITY C-56: the Flow Spells window for newly learned spells (after SpellCard).
        "UI/SpellsWindow.lua",
        "Rotation/Driver.lua",
        -- FLOW-PARITY D-13: the Well Fed foods you carry and the pick, as a word (after BuffFood, Driver).
        "Rotation/FoodWord.lua",
        "Rotation/KeyFrame.lua",
        "Rotation/Role.lua",
        "Rotation/Spec.lua",
        "Rotation/Fights.lua",
        "UI/FightLog.lua",
        -- FLOW-PARITY C-51: advice from the fight log, the same enemy killing you again (after Advisor, FightLog).
        "UI/FightInsight.lua",
        "Rotation/Profiler.lua",
        -- FLOW-PARITY D-33 (lead section 1079): threat and damage per second, the meters word (no window).
        "Rotation/Meters.lua",
        -- D-33 (2026-12-02): the Meters window on the meters data (after Meters).
        "UI/MetersWindow.lua",
        "Classes/Druid.lua",
        "Classes/Hunter.lua",
        "Classes/Mage.lua",
        "Classes/Paladin.lua",
        "Classes/Priest.lua",
        "Classes/Rogue.lua",
        "Classes/Shaman.lua",
        "Classes/Warrior.lua",
        "Classes/Warlock.lua",
        "Rotation/GroupTip.lua",
        "Rotation/BarAdvice.lua",

        -- Navigation
        "Nav/ArrowLayout.lua",
        -- Pathing UI slice 1 (lead section 519): the one colour of a step at a distance (after ArrowLayout).
        "Nav/RouteColor.lua",
        -- F-23 (section 828.2): the route and map colour of a role in a palette (after RouteColor).
        "Nav/RoutePalette.lua",
        -- B-17: the route colour of each order mode, as Flow (section 844).
        "Nav/RouteOrderColor.lua",
        "Nav/Bearing.lua",
        "Nav/ArrowView.lua",
        -- A1-22: the profession arrow's text: click and hover (section 844).
        "Nav/ProfArrowText.lua",
        "Nav/ArrowMotion.lua",
        "Nav/ArrowStyles.lua",
        "Nav/IntroPlay.lua",
        "Nav/Guide.lua",
        "Nav/GuideRead.lua",
        "Nav/ViewState.lua",
        "Nav/WaypointStep.lua",
        "Nav/Waypoint.lua",
        "Nav/MinimapPin.lua",
        -- The compass ring's pure math (bearings, rim points, letters).
        "Nav/MinimapRing.lua",
        "Nav/ProfStep.lua",
        "Nav/ProfSeen.lua",
        "Spells/TrainerList.lua",
        "Spells/TrainerListRankUp.lua",
        "Spells/TrainerModule.lua",
        "Spells/ClassQuests.lua",
        -- C-07, C-54: class quests not done and class trainers, from Questie at runtime (after Diag).
        "Spells/ClassQuestList.lua",
        "Nav/RoutePlan.lua",
        "Nav/HearthStep.lua",
        "Nav/HearthSeen.lua",
        "Nav/Crossings.lua",
        "Nav/RouteMaps.lua",
        "Nav/PartyCrossings.lua",
        "Nav/ServiceNearest.lua",
        "Nav/ServiceSeen.lua",
        "Nav/Errand.lua",
        "Nav/RepairStep.lua",
        "Nav/WeaponMasterNames.lua",
        "Nav/WeaponMasterStep.lua",
        "Nav/WeaponMasterSeen.lua",
        "Nav/QuestSource.lua",
        "Nav/QuestRead.lua",
        "Nav/AddonSources.lua",
        "Nav/NearbyNodes.lua",
        "Nav/Rides.lua",
        "Nav/TravelSpells.lua",
        "Nav/TravelIcon.lua",
        "Nav/Leaving.lua",
        "Nav/FlightPaths.lua",
        -- S30: that step on the quest arrow and under the route word (after FlightPaths).
        "Nav/FlightStep.lua",
        "Nav/MapFlights.lua",
        "Nav/TaxiMark.lua",
        -- A1-32: the flight times learned by flying (before FlightWord, which lists them).
        "Nav/FlightTimes.lua",
        -- S30: the flight paths still to learn, said in words (after FlightPaths).
        "Nav/FlightWord.lua",
        "Nav/Flights.lua",
        -- A1-18 (lead section 982): the arrow's words while on a flight (after Flights, FlightTimes).
        "Nav/FlightNow.lua",
        "Nav/Gates.lua",
        "Nav/Travel.lua",
        "Nav/Legs.lua",
        "Nav/QuestItems.lua",
        "UI/ProfCard.lua",
        "UI/ProfLearn.lua",
        "UI/ProfPick.lua",

        -- On screen (after Nav: the panel uses its saved-point rules)
        "UI/DevPanel.lua",
        "UI/SettingsSlash.lua",
        "UI/SettingsPage.lua",
        "UI/SettingsNative.lua",
        "UI/SettingsKeys.lua",
        "UI/SettingsPanel.lua",
        "UI/SettingsWindow.lua",
        "UI/GameSuggestSection.lua",
        "UI/SettingsOptions.lua",
        "UI/Rows.lua",
        "UI/Intro.lua",
        "UI/LoginIntro.lua",
        "UI/WindowButtons.lua",
        "Nav/ArrowMenuRows.lua",
        "UI/ArrowMenu.lua",
        "UI/Feedback.lua",
        "UI/MacroIcons.lua",
        "UI/GameOptions.lua",
        "UI/SellList.lua",
        "UI/BankList.lua",
        "UI/DealsPanel.lua",
        -- E-41 (2026-12-02): the price chart window on the kept auction history (after DealsPanel, AuctionLog).
        "UI/PriceChartWindow.lua",
        "UI/BankerWindow.lua",
        "UI/KitHost.lua",
        "Items/Keep.lua",
        -- C-32 (c): the keep-gear strip's mechanics (after SellList and Keep).
        "Gear/KeepDock.lua",
        "Items/Buyback.lua",
        "Items/RecipeBook.lua",
        -- Lead section 413: the profession window's row colours, saved for the profession plan (after RecipeBook).
        "Items/RecipeColours.lua",
        -- Lead section 414: where a craft of the player's succeeded, saved as an anvil, forge or fire for the profession plan (after RecipeBook, ProfStep).
        "Items/CraftSpots.lua",
        "Items/RecipeLearned.lua",
        "Items/ProfRecipes.lua",
        "Items/Goals.lua",
    "UI/Arrow.lua",
    "UI/MinimapPin.lua",
    -- The minimap's own frame (after MinimapPin): the baked-art frame
    -- with the compass in it. It replaces the thin-line bezel and the
    -- compass ring, whose modules and settings retire with it.
    "UI/MinimapFrame.lua",
    "UI/RotationIcon.lua",
    "UI/InfoBar.lua",
    "Rotation/Pulse.lua",
    -- FLOW-PARITY D-06 (lead section 1156): the suggested spell glows on its bar button (after Pulse).
    "Rotation/BarGlow.lua",
    "UI/PlateThreat.lua",
    "UI/PlateCombo.lua",
    "UI/PlateQuests.lua",
    "Rotation/CastEdge.lua",
    "Rotation/Audit.lua",
    "Rotation/FormSpells.lua",
    "Rotation/OwnCasts.lua",
    "Rotation/Combo.lua",
    "Fight/Choices.lua",
    "Rotation/Queue.lua",
    "UI/RotationQueue.lua",
    "UI/ButtonMarks.lua",
    "Items/Banker.lua",
    "Items/BankerRows.lua",
    "Items/TakeOutWhy.lua",
    "Items/Posting.lua",
    "Items/Trader.lua",
    "Items/TraderRows.lua",
    "Nav/Try.lua",
    { "Core/Capture.lua", dev = true },
    { "Core/CaptureEvidence.lua", dev = true },
    "Rotation/Gather.lua",
    -- P-PARTY: your group's buffs and dispels, look only (after GroupTip and Choose).
    "Rotation/Group.lua",
    -- N63: heal and cures on the unit under your mouse, off by default.
    "Rotation/Mouseover.lua",
    "Rotation/CareKeys.lua",
    -- N41 key controls and S23 click-casting check (P-KEYS slice B).
    "Rotation/KeyControls.lua",
    "UI/ClickCheck.lua",
    "UI/TipSpot.lua",
    -- S15 click slots and S29 move handle (P-KEYS slice C).
    "UI/MoveHandle.lua",
    "Rotation/ClickSlots.lua",
    -- Section 285 item 2b: the Flow button and the self button on screen.
    -- FLOW-PARITY D-12: the buff item the self button holds (before FlowButton).
    "Rotation/BuffItemPick.lua",
    "Rotation/FlowButton.lua",
    "Rotation/Cooldowns.lua",
    -- N1, N2, N20, N5 key actions (P-KEYS slice D).
    "Rotation/KeyActions.lua",
    -- N39, N40, N26, N27: auto attack, the spells list and the placed notice (P-KEYS slice E).
    "Rotation/SpellKeys.lua",
    -- N64: the weapon enchant reminder, a line in chat only (after Group).
    "Rotation/Enchant.lua",
    -- N55: the boss loot panel, look only (after Gear, Items/Drops and the classes).
    "UI/BossLoot.lua",
    -- G60: NPC words read aloud, off by default (after the settings page).
    "UI/NpcSpeech.lua",
    -- G55: the staged reveal for a new player (after the arrow, the icon, the advisor and the intro).
    "UI/Reveal.lua",
    -- N70: settings export and import as data (after Export, Diag and the settings page).
    "UI/SettingsShare.lua",
    -- Lead section 303: the Dungeon Quests pane's data (pure).
    "Nav/DungeonStates.lua",
    -- Lead DISPATCH 426: which items each dungeon and raid boss can drop, ids only (made by tools/zflow-boss-loot.ps1).
    "Nav/BossLootData.lua",
    -- Lead section 303: the Dungeon Quests reader (Questie at runtime).
    "Nav/DungeonRead.lua",
    "Nav/DungeonMode.lua",
    "Nav/DungeonRun.lua",
    "Nav/DungeonMenu.lua",
    "Nav/DungeonBadge.lua",
    "Nav/DungeonFirst.lua",
    -- Lead section 305: boss kills as the client reports them (after Diag).
    "Nav/BossKills.lua",
    -- Lead section 318: the Dungeon Quests window, on the kit (after Kit and the dungeon data).
    "UI/DungeonWindow.lua",
    -- DISPATCH §652 slice 1: the Dungeon Quests menu, the card grid and the
    -- detail view with the B-55 badge (after DungeonWindow, the dungeon data).
    "UI/DungeonMenu.lua",
    -- G34: hover over an action button and press a key (after Kit and Diag).
    "UI/HoverBind.lua",
    "UI/HelpPages.lua",
    "UI/SetupList.lua",
    -- P-TRIP (S43): quest spots learned from the player's own play (after QuestRead and Diag).
    "Nav/QuestSpots.lua",
    -- F-new-4: forget one wrongly learned place or quest spot (after ServiceSeen, QuestSpots and Diag).
    "Nav/LearnedForget.lua",
    -- P-TRIP (S39/S43/S40): quest routes and dungeon runs for the arrow (after RoutePlan, QuestSpots).
    "Nav/TripRoute.lua",
    "Nav/TrackerList.lua",
    -- C-13 (lead section 966): the quest level tag in the game's difficulty colour (before RouteTracker).
    "Nav/QuestLevel.lua",
    "Nav/QuestTip.lua",
    -- S37: what is still worth doing on this map before leaving (after TripRoute, Leaving).
    "Nav/ZoneLeft.lua",
    -- A2-20 (lead section 674): the tracker here mode, data half (after TripRoute).
    "Nav/RouteHere.lua",
    -- R-09: other steps in the area on the arrow's hover (section 835).
    "Nav/AlsoHere.lua",
    -- Lead DISPATCH section 340: the minimap button's rim math (pure), then the button.
    "UI/MinimapPlace.lua",
    "UI/MinimapButton.lua",
    -- G38, G47, G22 (P-NAV): learned cave trails, pointing at a party member,
    -- the nodes you gathered (after the arrow, Waypoint and Gather).
    "Nav/TrailGraph.lua",
    "Nav/TrailFollow.lua",
    "Nav/Trails.lua",
    "Nav/Follow.lua",
    -- Lead section 460 (A1-39, A1-41, A1-42): /way zone names, places, members.
    "Nav/WayWords.lua",
    "Nav/Focus.lua",
    "Nav/WayTips.lua",
    "Nav/Nodes.lua",
    "Nav/NodeRest.lua",
    -- Lead section 547 (A1-26): which kinds of stop the route takes (pure).
    "Nav/RouteKinds.lua",
    -- N60a: copy chat text and clickable web addresses in chat (after the settings page).
    "UI/Chat.lua",
    -- G48 (P-TRIP): the party route over add-on messages (after TripRoute).
    "Nav/PartyRoute.lua",
    -- B-41: party members exchange quest progress as add-on data (after PartyRoute).
    "Nav/PartyProgress.lua",
    -- A2-29: party members share the places they learned, off by default (after PartyProgress).
    "Nav/PartyPlaces.lua",
    -- A1-49: share your spot with the party member who follows you (after PartyProgress).
    "Nav/PartyFollow.lua",
    -- A1-27: the zone filter, selected zones first (after PartyRoute: its route words chain to them).
    "Nav/ZoneFilter.lua",
    -- Owner fault F8 (a) (lead section 1163): point the arrow at a quest of your log.
    "Nav/QuestPick.lua",
    -- Owner fault F8 (b2) (lead section 1163): choose where to quest, zones and quest lines.
    "Nav/QuestChoice.lua",
    -- P-EVIDENCE+ (sections 252, 262): look-only capture fields saved under diag (after Diag).
    "Core/AutoEvidence.lua",
    -- P-TRIP slice 1: the trip list of stops for the route (after TripRoute, Errand, DungeonRead).
    "Nav/Trip.lua",
    -- G43 (P-TRIP): the route tracker window and the current step's map pin (after Trip, TripRoute, the kit).
    "UI/RouteTracker.lua",
    -- R4, R5: the route beside the quest log, and its marks and zone card on the world map.
    "UI/RouteList.lua",
    "UI/MapRoute.lua",
    -- A1-13: the step card window (after Nav/StepCard, whose card it draws, and the kit).
    "UI/StepCard.lua",
    "UI/PartyOffer.lua",
    -- FLOW-PARITY A2-24: the zone notice bar, the drawing on Nav/ZoneNotice's data (after the kit; the notice is read when it changes).
    "UI/ZoneNoticeBar.lua",
    -- Old-Flow parity R6: your class buffs with the time left, under the player frame (after the class packs and the kit).
    "UI/BuffStrip.lua",
    -- C-32: the "Keep gear for:" strip under the bags (Muse's drawing on Gear/KeepDock).
    "UI/KeepStrip.lua",
    -- C-37: the role badge row on each quest reward choice (Muse's drawing on Gear/RewardMark's board).
    "UI/RewardBadges.lua",
    -- Old-Flow parity A2-21: the game's quest tracker and Questie's tracker, each on or off by its own row (needs two client calls: CLIENT NEED).
    "UI/QuestTrackers.lua",
    -- P-QUEST (lead section 354 item 4): quest advice text (after QuestRead and the advisor).
    "Nav/QuestAdvice.lua",
    -- G50 (ACTING): the share word, one quest for each word typed (after QuestAdvice).
    "Nav/QuestShare.lua",
    -- S33 (lead section 395 item 4): travel spell and mount advice text (after TripRoute, Arrow, the advisor).
    "Nav/TravelAdvice.lua",
    "Nav/InvitePrompt.lua",
    "Nav/RouteHover.lua",
    "Nav/StepDetail.lua",
    -- A1-13 (lead section 825.2): the step card data (after StepDetail, whose rows it reuses).
    "Nav/StepCard.lua",
    "Nav/InviteAccept.lua",
    -- C-01..C-04, C-06 accept half (owner 2026-12-02): quest auto-accept and auto turn-in at the npc (after InviteAccept).
    "Nav/AutoQuest.lua",
    "Nav/DropLines.lua",
    -- A2-12 (lead section 989): a mob's level from the player's Questie NPC row (after DropLines).
    "Nav/MobLevel.lua",
    "Nav/HiddenSteps.lua",
    -- S41 (lead section 395 item 1): quest items in the bags, leftover and to buy (after QuestRead and the advisor).
    "Items/QuestBags.lua",
    -- R7 (sections 387, 388 b): spells to train, as advisor prompts (after the class packs and the advisor).
    "Spells/TrainAdvice.lua",
    -- C-61, C-49: talent points, the unlocked line and the spend prompt (after the advisor).
    "Spells/Talents.lua",
    -- D-14: after-fight recovery advice, look-only (after the advisor, FoodAdvice, HealItems).
    "Rotation/RecoverAdvice.lua",
    -- KNOW lane (C-62): the talents page, the pack levelling build talent by talent (after Kit, the packs, Spells/Talents).
    "UI/TalentsWindow.lua",
    -- Lead section 375 item 7 (TN-1): the quest route's pick-ups (after RoutePlan, DungeonStates).
    "Nav/StepNeeds.lua",
    "Nav/BattlegroundQuests.lua",
    "Nav/RoutePickups.lua",
    -- A2-03 (lead section 973): the arrow's step to accept a new quest (after RoutePickups).
    "Nav/PickupStep.lua",
    "Nav/RidingNames.lua",
    "Nav/QuestHold.lua",
    "Nav/LowQuests.lua",
    "Nav/TrackerMenu.lua",
    -- G45: the riding step and its advisor line (after the advisor, the arrow and Prices).
    "Nav/RidingStep.lua",
    -- FLOW-PARITY B-25 (lead section 460): save up, learn riding, then the mount (after RidingStep).
    "Nav/MountMilestone.lua",
    -- P-COACH C1 (section 382): the profession plan, steps toward the next point (after RecipeBook, HaveTip, Prices, ProfStep).
    "Items/ProfPlan.lua",
    "Items/Materials.lua",
    -- P-COACH C3 (section 382): where the plan's short materials come from (after ProfPlan, Prices).
    "Items/ProfSources.lua",
    -- Queue item A5: which vendor sold what and where, for the plan's buy line (after Items/Key).
    "Items/VendorWares.lua",
    -- Section 387: the next-step panel docked under the game's profession window (after ProfPlan, ProfSources, KitHost).
    "UI/ProfDock.lua",
    -- Sections 226/234 (CF-34, E-57): the craft bar — ticked recipes, Start and Smelt all (after CraftQueue, CraftProgress, ProfDock).
    "UI/CraftBar.lua",
    -- Lead section 382 (C2 P-COACH): one profession step for the needle (after ProfStep, Legs, ProfPlan, ProfSources).
    "Nav/ProfFeed.lua",
    -- FLOW-PARITY B-08 (lead section 611): flight masters not learned yet, data only (after Flights, FlightPaths, Rides, ProfStep, ProfFeed).
    "Nav/FlightUnknown.lua",
    -- G46 (lead section 391 item 2): when hearthing saves the walk, and where to set home (after Trip, TripRoute).
    "Nav/HearthAdvice.lua",
    -- Lead section 303 (d): the in-dungeon tracker, on the kit (after BossKills and the dungeon data).
    "UI/DungeonTracker.lua",
    -- FLOW-PARITY B-48 (lead section 490): the dungeon you are in, in chat words (after BossKills, DungeonRead).
    "Nav/DungeonVisit.lua",
    -- FLOW-PARITY B-50 (lead section 1091): dungeon run, the run's line and choices as words (after DungeonVisit, DungeonRun).
    "Nav/DungeonRunWords.lua",
    -- S35 (section 395 item 3): gate words for trip legs (after Gates, Trip).
    "Nav/GateWords.lua",
    -- A2-25 (lead section 667): hop from mob group to mob group in a kill area (after ProfStep).
    "Nav/MobHop.lua",
    "Nav/MobHopStep.lua",
    -- The minimap area outline (after MobHop, whose groups it outlines).
    "Nav/AreaShape.lua",
    -- FLOW-PARITY A1-17 (lead section 1052): the quest step names a creature of it in view (after UI/PlateQuests).
    "Nav/PlateThere.lua",
    -- Lead section 406 item 3: recipe facts for the profession plan, seen in game then shipped (read by ProfPlan at call time).
    "Items/RecipeFacts.lua",
    -- Lead section 422 item 1: recipes seen for sale at vendors, for the profession plan (read by ProfPlan at call time).
    "Items/VendorRecipes.lua",
    -- S32: boat and zeppelin dock names and wait words (Crossings calls them at run time).
    "Nav/CrossingWords.lua",
    -- S38 (lead section 395 item 6): activities and route lanes (after Trip, Nodes).
    "Nav/Activities.lua",
    -- G57: lite mode, the perf.lite row and the lite word (after Diag and every module it switches off).
    "UI/Lite.lua",
    -- G44 (section 397 item 14): the class trainer route step (after TrainAdvice and the packs).
    "Nav/ClassTrainerStep.lua",
    "Nav/AuctionBuyStep.lua", -- C-11: after Items/QuestBags.lua and ServiceNearest.
    -- G4 (section 395): keep or sell on item tooltips (after LootNote, SellList, Reservations).
    "Items/DispositionTip.lua",
    -- A10: the import word's "now", which copies the earlier add-on's saved data in (after Diag, SettingsShare).
    "Import/Apply.lua",
    -- G9 (section 393): the auction watch list (after AuctionLog, which it reads).
    "Items/AuctionWatch.lua",
    -- G14 (section 393): the role badge on bag upgrades (after the verdict and the reward mark).
    "Gear/BagBadge.lua",
    -- G47 (lead section 397 item 15): follow advice text, leader far (after Bearing and the advisor).
    "Nav/FollowAdvice.lua",
    -- N43 (P-TRIP route display): the current step's area on the minimap (after TripRoute, MinimapPin).
    "UI/RouteArea.lua",
    -- Slice 6: the profession step's destination dot on the minimap (after ProfStep, RouteArea).
    "UI/ProfessionDot.lua",
    -- E-63: the nearby gather spots as soft clouds on the minimap (after NearbyNodes, RouteArea).
    "UI/NearbyClouds.lua",
    -- F7 (lead section 447 item 6): route and waypoint lines on the world map (after RouteList, MapRoute).
    "UI/MapRouteLines.lua",
    -- B-13, B-14 (lead section 846.4): the world map menu's two switches (after MapFlights, MapRouteLines).
    "Nav/MapToggles.lua",
    -- F-19 (lead section 850): the names of the Key Bindings entry in ZFlow/Bindings.xml.
    "UI/KeyBindingNames.lua",
    -- C-30, C-31: bag upgrades as advice and the gear check word (after TooltipModule, whose gear word it keeps, and the advisor).
    "Gear/BagUpgrades.lua",
    -- E-27: the inventory word, every bag item with its verdict (after SellList, Reservations, Diag).
    "UI/InventoryList.lua",
    -- FLOW-PARITY A2-14: zones with quests to take at your level, data only (after QuestRead, DungeonStates).
    "Nav/WhereNext.lua",
    -- A2-14 (lead section 966): the where word, from whereNext's answer (after WhereNext, Diag).
    "Nav/WhereWord.lua",
    -- FLOW-PARITY A2-24: the notice for a zone with no quests in your level range, data only (after WhereNext, ZoneLeft).
    "Nav/ZoneNotice.lua",
    -- FLOW-PARITY A2-24 (lead section 1075): the zone notice said in chat, zone here / zone no (after ZoneNotice, ZoneLeft).
    "Nav/ZoneNoticeWords.lua",
    "Items/BankTakeOut.lua", -- E-19: the bank take out list, data only (after HaveTip, Reservations, BankList, Banker).
    "Items/BankPutAway.lua", -- E-21: the bank put away route step; TripRoute reads it as a town stop (after BankTakeOut, BankList, QuestBags, ServiceNearest).
    },
}
