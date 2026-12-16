# Changelog

## 0.22.2 (2026-12-16)

### Changes

- Rings and trinkets: their tooltips now compare with each one you wear, one line per slot, the top slot first ("+2.1 over Band of ...", "-0.8 compared to ..."). An empty slot says so. The icon badge still shows the gain over the weaker one.

### Fixes

- "AddOn 'GearGuide' tried to call the protected function SetPassThroughButtons": showing a source on the map opened the world map from GearGuide's own code, which left the map's quest pins blocked until you reloaded. The map now opens through the game itself (the way Questie does), and not in combat.

### Database

Item database rebuilt from client build 71346: 15068 gear items.
- Added 2: Plans: Mithril Blacksmith Hammer (285290), Plans: Arcanite Blacksmith Hammer (285291)
- Changed 17: Scalemail Vest (285), Scalemail Pants (286), Scalemail Boots (287), Scalemail Gloves (718), Scalemail Bracers (1852), Scalemail Belt (1853), Embroidered Gloves (2440), Reinforced Leather Gloves (2475), Balanced Throwing Dagger (2946), Weighted Throwing Axe (3131), Inferno Cloak (4790), Spirit Cloak (4792), Sylvan Cloak (4793), Ringed Buckler (17188), Darkmantle Grips (226828), and 2 more
- 833 new item sources

## 0.22.1 (2026-12-13)

### Changes

- Creature tooltips in dungeons and raids: the game hides which creature you're hovering there, so GearGuide now lists that instance's upgrades for you, each with the boss or creature that drops it. Boss loot comes first, grouped by boss, trash drops after. The list shows on every creature in the instance.
- Healer gear for healers: Holy Paladins (and every healer spec) are no longer recommended tank and damage gear. Gear with strength, agility, attack power, hit, expertise, defense or avoidance only counts for a healer when it also has +healing, or when a slot has no healer gear at all. Healer mail and cloth now come before tank plate. The same rule applies to the Build Simulator, BiS lists and the Gear Browser. While leveling, Holy no longer values strength and weapon damage.

### Fixes

- Shields and off-hands with a two-hander: with a two-hander equipped, every shield and off-hand counted as an upgrade over the empty off-hand slot. Now an off-hand (or a one-hander, for specs that pair it with one) is compared with half your two-hander, and a two-hander with your main and off hand together. This applies to tooltips, icon badges, the Recommended tab, favorites, the item details and alt upgrades.
- "BiS build error: script ran too long": the background BiS build now spreads its first pass over many frames.
- Smoother play on busy realms: sources shared by other players are applied together every 10 seconds (and not in combat) instead of rebuilding lists and indexes on every message, a frame hitch each time. The Gear Browser's Content filter keeps using the last BiS tables while they're rebuilt in the background instead of redoing them in one frame.

### Database

Item database rebuilt from client build 71346: 15066 gear items.
- Changed 7: Maul (924), Flail (925), Long Staff (928), Mining Pick (2901), Small Throwing Knife (2947), Blacksmith Hammer (5956), Satchel of Copper Bombs (285275)
- 36 new item sources

## 0.22.0 (2026-12-13)

### New

- Dungeons for your level: below level 60 the Recommended tab starts with up to 4 5-man dungeons that fit your level and item level, ranked by the upgrades they have for you. Good gear lets you aim up to 5 levels higher, weak gear keeps you at your level. A "Next:" line names the next dungeon and its levels. Settings > Recommendations turns it off.

### Fixes

- Alt upgrades: logging out no longer wipes the gear saved for that character, so "Also an upgrade for" compares against what your other characters really wear. A character saved with no gear is left out until you next log in on it.
- Dungeon loot learned from other players no longer replaces the shipped dungeon location, which hid some dungeon drops (Idol of Brutality from Stratholme) from dungeon rankings.

### Database

Item database rebuilt from client build 71346: 15066 gear items.
- Changed 39: Tanned Leather Pants (845), Dull Heater Shield (1201), Large Round Shield (2129), Tarnished Chain Vest (2379), Tarnished Chain Belt (2380), Tarnished Chain Leggings (2381), Tarnished Chain Boots (2383), Tarnished Chain Bracers (2384), Tarnished Chain Gloves (2385), Light Mail Armor (2392), Light Mail Belt (2393), Light Mail Leggings (2394), Light Mail Boots (2395), Light Mail Bracers (2396), Light Mail Gloves (2397), and 24 more
- 69 new item sources
- Vendor prices for 3 items (cmangos classic-db; prices seen in game take priority)

## 0.21.0 (2026-12-10)

### New

- Enchant recommendations: GearGuide knows 161 enchants, armor kits, scopes and Arcanums, and what each one gives for your spec, procs like Crusader and Fiery Weapon included. What each enchant does is read in game from its own text.
  - Recommended tab: an Enchants section lists each worn slot's best enchant, what's on it now, the gain and where to get it.
  - Build Simulator: each slot's picker has an "Enchant:" row with the best one suggested, plus "all best". The set's stats include its enchants, and the shopping list has Enchants and Enchanting reagents groups.
  - Tooltips: gear shows its best enchant, and Formulas and kits show which specs they're best for.
  - Missing-enchant marks: a red mark on worn slots with no enchant and a gold one for a weak enchant, in the character window. The Mini Tracker says how many pieces need an enchant. Two checkboxes under Settings > Tooltips turn the lines and the marks off.
  - Costs: reagents and kits are priced with the auction house prices you've seen. The simulator only counts what you don't already have in your bags and bank.
  - `/gg enchants` shows what was read; `/gg enchants best` lists the top 3 for each worn piece.
- Gearing path at level 60: recommendations stop at the content your gear is ready for. A raid opens once your average item level reaches its loot's typical level less 8 (Molten Core 58, Onyxia and Blackwing Lair 68, Naxxramas 75...). The Recommended tab starts with your item level, up to 4 dungeons and raids in reach ranked by their upgrades, and the next raid to aim for. Settings > Recommendations turns it off.
- Crafted gear is learned: opening a profession window learns every gear recipe it lists, with "Crafted: <profession>" as its source. WoW: Forever's new craftable gear is shared with other players like looted gear.
- Auction house scan on open: opening the auction house reads every auction at once, at most every 15 minutes (the game's limit). Settings > Tooltips turns it off.

### Changes

- Loot roll display: each roll gets its own small bar on top of its roll frame. The bar shows how many picked Need, Greed, Pass or haven't picked yet, who's closest to winning and their roll, and your upgrade. Hovering a bar opens the full window. Once you've picked, the bars line up in a column until their rolls end.
- Loot rolls in a raid: the window lists everyone who picked, with you and the 10 best rolls shown and the rest summed up as "+N more". Raid members' gear is checked too (one at a time, out of combat, in inspect range), so their rows and the chat line show who the item is an upgrade for. The rolls show under WINNER! once everyone has picked.
- Loot roll bars follow UI addons that restyle or replace the roll frames (EllesmereUI's loot list, ElvUI and the like).
- Long item names are cut with "..." on the WINNER! view.
- Prices show the gold, silver and copper coin icons.
- The item panel shows the auction house price at the end of "Where to get it".
- With another price addon loaded (Auctionator, TradeSkillMaster, Auctioneer...), its price is the one on tooltips: GearGuide's tooltip line and automatic scan step aside. The scan button still works.
- WoW: Forever's raids Barrow Deeps and Hyjal Summit are in the Gear Browser's instance menu. Their loot counts as raid gear, so it isn't recommended before 60 or listed as Pre-raid BiS.

### Database

- WoW: Forever's raid patch: 413 new epics. Their sources aren't known yet, so they stay hidden until they're looted and learned in game, like other undiscovered gear.
- 817 items no longer have a class restriction in the game (PvP rank gear and others), and 415 items have new stats (Expertise, Haste...).

Item database rebuilt from client build 71346: 15066 gear items.
- Added 524: Runed Ring (862), Light Armor Kit (2304), Medium Armor Kit (2313), Cloak of Flames (3475), Heavy Armor Kit (4265), Crude Scope (4405), Standard Scope (4406), Accurate Scope (4407), Fiery Blaze Enchantment (5421), Steel Weapon Chain (6041), Iron Shield Spike (6042), Iron Counterweight (6043), Mithril Shield Spike (7967), Mithril Spurs (7969), Thick Armor Kit (8173), and 509 more
- Removed 2: Wood Bundle (271629), Mote of Unstable Magic (274964)
- Changed 1320: Cured Leather Armor (236), Cured Leather Pants (237), Cured Leather Boots (238), Cured Leather Gloves (239), Scalemail Vest (285), Scalemail Pants (286), Scalemail Boots (287), Scalemail Gloves (718), Rough Leather Boots (796), Tanned Leather Pants (845), Chainmail Armor (847), Chainmail Pants (848), Chainmail Boots (849), Chainmail Gloves (850), Cutlass (851), and 1305 more
- Item sources updated from QuestieDB 1.1.11 (2023-11-14, 3544060) (4467 items changed)
- 2380 new item sources
- Random variants ("...of the Falcon" etc.) with their chances for 1 items
- Vendor prices for 6 items (cmangos classic-db; prices seen in game take priority)

## 0.20.0 (2026-12-05)

### New

- Upgrades for your other characters: item tooltips say which of your other characters (same realm and faction, the ones you can mail it to) the item is an upgrade for, and by how much: "Also an upgrade for: Bob +5.2". Each character's gear, spec and level are remembered when you play it. Settings > Tooltips turns it off and forgets characters you deleted.
- Equip this set: Simulator > Build menu > "Equip this set" puts on the set's pieces you carry in your bags (out of combat). Rings and trinkets on the wrong side swap; items that bind when worn are left for you to put on; pieces you don't carry are listed.
- Auction house prices: tooltips of tradeable items show the lowest buyout you've seen at the auction house on your realm and faction, and how long ago ("Auction house: 12g 50s (2 h ago)"). What the auction house shows you is saved as you search; the "GearGuide: scan prices" button above the auction house window reads every auction at once (the game allows that every 15 minutes). Settings > Tooltips turns it off.

### Changes

- Gear Browser: items are grouped by where they come from (a dungeon, raid, zone, crafting, PvP...), like the simulator's shopping list, with the items indented under their place. The group with the best item comes first. The "Group by source" checkbox turns it off.
- Gear Browser: the content tier filter (Pre-raid, Molten Core, Blackwing Lair) lists the chosen spec's top 3 pieces per slot for that tier, scored as at level 60, best in slot ones first (marked BiS), instead of all of the tier's gear. A raid tier keeps earlier gear its loot doesn't beat.
- Build Simulator: while the set is just your gear (no saved build loaded, no recommended build, no edits of yours), it follows your gear: opening the simulator or changing gear shows what you wear now. "Reset to equipped" goes back to that (and no build is active any more).

### Fixes

- Fixed: WoW: Forever's honor vendor gear (the Premier Grand Marshal's weapons and the like, sold for Honor Points and Marks of Honor) counted as PvE: it showed with "PvE only" and could be best in slot. Gear sold for honor is PvP gear now, and PvP gear is in no content tier.
- Fixed: reporting a player could cause a Lua error ("attempt to compare local 'lineID' (a secret number value, while execution tainted by 'GearGuide')"). GearGuide no longer runs inside the chat windows: build links now come as a GearGuide line under the chat line ("Alice linked a build: [GearGuide build: Fury MC]", click to load; your own links get a "You linked a build" line you can click), and the sharing channel is kept off the chat windows without a chat filter.
- Fixed: more places that could raise "secret value" errors in instances or combat. Creature and loot roll tooltips no longer re-show the game's tooltip from GearGuide (the game sizes it itself); party members' names, GUIDs and levels, item links on bag and loot buttons, and loot sources are read safely when the game hides them.

### Database

- Item sources refreshed from client build 70888: 14544 gear items. Vendor prices for 6 items.

## 0.19.1 (2026-12-02)

### Changes

- Loot roll window: several rolls at once no longer overlap. One window shows at a time and the others wait their turn ("2 more rolls waiting"); each result shows its full 8 seconds. The window sits on the topmost roll frame.
- Loot roll result: just WINNER! or YOU WON!, the winner, the item and the winning roll. Everyone's rolls show while the roll is going.
- Loot roll window: the extra "Not checked" note under the list is gone (the member's row already says it).
- Settings: one sub tab per feature (General, Appearance, Recommendations, Tooltips, Loot, Mini Tracker, Stat Weights). The tabs wrap onto a second row in a narrow window.

### Database

- Removed 117 of Blizzard's internal placeholder items ("90 Epic Rogue Spaulders", "63 Green ..."). They aren't real gear and showed as "Not discovered".
- Item database rebuilt from client build 70888: 14544 gear items.
- Changed 8: Filcher's Cowl (219343), Gravetoll Gavel (276069), The Black Helm (276071), Band of the Damned (276073), Flame Seared Sword (284667), Tattered Explorer's Cuffs (287039), Dinosaur Hide Belt (287040), Pylon Poker (287046)

## 0.19.0 (2026-12-02)

### New

- PvE or PvP gear: Settings > Recommendations > "PvE or PvP gear" recommends PvE gear only, PvP gear only, or both (default). The Gear Browser has the same filter next to Content. PvP gear is honor rank gear, battleground reputation gear (Arathi Basin, Alterac Valley, Warsong Gulch) and gear that only comes from battlegrounds.
- Crafted gear by profession: Settings > Recommendations > "Crafted gear" recommends crafted gear from any profession (default), only from the professions your character has, or none. Gear that also drops, is sold or is a quest reward is always recommended. Learning or dropping a profession updates the list; professions are matched the same way in every client language.

- Loot rolls: a small GearGuide window on top of the roll window, instead of a line of text. It lists you and everyone in your party (class-colored, with their spec) with what the item is worth to each ("+8.1", "no upgrade", or "not checked" while they're out of inspect range; upgrades first), and the game's own Need, Greed, Disenchant or Pass icon beside each name as they pick. Styled like the main window, with your theme, colors and border. It stays after you pick (when the game's roll window closes) until the roll is over, then turns into a gold "WINNER!" with the winner's name under it (class-colored, with their pick and roll) for a few seconds, or "YOU WON!" with the item when it's you. With several rolls up, the next roll window stays on top of it, so its buttons can always be clicked. Everyone's roll number shows in gold beside their name as they roll, and stays under WINNER! when the roll is over (the winner first, then by pick and roll). It shows on every roll; for things that aren't gear (cloth, recipes...) it just lists the party and their picks. Picks are read from the game's loot history (WoW: Forever doesn't print them in chat). Settings > Loot roll help > Preview (or /gg rollpreview) shows a sample roll to try it out: sample party members pick over a few seconds and the Need, Greed and Pass buttons pick for you; nothing is rolled.
- Dungeon levels in the Gear Browser's Instance menu: each dungeon and raid now shows the game's own Group Finder range, the lowest level that can join to the highest recommended level (Scholomance 58-60, Scarlet Monastery's wings together 30-46...). Before, the range came from its loot, and recipes (no level) pulled it down to 1.

### Also

- Build links in chat: Build Simulator > Build menu > "Link in chat" puts "[GearGuide build: Fury MC]" in your chat box. Other GearGuide users see it as a link: clicking it fetches the set from your GearGuide (no copying and pasting), saves it as "Fury MC (your name)" and opens it in their simulator. You have to be online for it to work. Only sets you linked are sent, as they were when you linked them, for 7 days. Players without GearGuide just see the text.
- Fixed: opening a quest could raise an error ("attempt to compare a secret string value") when the buff bar was showing. Upgrade badges on quest rewards now skip any window they can't read instead of erroring, and finding the reward buttons takes about a quarter of the time it did.
- Source sharing no longer sends gray items: they aren't in GearGuide's database, so other players threw them away anyway, and they took up room meant for real finds.
- 112 item sets now ship with their bonuses, learned in game, so set pieces count their bonus right after installing.
- Highlander's gear (Arathi Basin): vendor prices seen in game.

### Database

Item database rebuilt from client build 70888: 14661 gear items.
- Added 127: Ward of the Dead (217727), Filcher's Cowl (219343), Formula: Frozen Heart of the Mountain (249519), Recipe: Sage's Tea (249884), Recipe: Savory Stag Sliders (250173), Recipe: Potion of Beast Slaying (250999), Pattern: Tooled Leather Epaulets (252887), Pattern: Tooled Leather Pants (252889), Pattern: Dawn Armor (252892), Pattern: Warbear Helm (252894), Pattern: Charged Scorpid Boots (252936), Pattern: Pristine Scorpid Leggings (252940), Pattern: Ghostweave Mantle (254128), Pattern: Ghostweave Boots (254130), Pattern: Ghostweave Hood (254136), and 112 more
- Item sources updated from QuestieDB 1.1.6 (2023-11-14, 4377c98) (2011 items changed)
- 1731 new item sources
- Vendor prices for 11 items (cmangos classic-db; prices seen in game take priority)

## 0.18.0 (2026-11-22)

- Set bonuses count in scores. A set piece is worth the bonus it completes with the pieces you wear (a fifth Earthfury piece scores its (5) bonus), and swapping a set piece out counts the bonus you lose. Item tooltips say "completes <set> 5/8" with the bonus's worth. Recommendations, upgrade numbers, the party view and the build simulator's stats all include it. Bonuses that aren't stats (procs, totem range) can't be scored and are named as such.
- GearGuide learns each set's bonuses from item tooltips in game, since no database it may use lists them. 951 items now carry their set from the cmangos data.
- Fixed: the database scan counted a set's bonuses as the item's own stats (for example Blackened Defias Belt's attack power). Set items are read again in the background to correct them.
- Best in slot by content tier: item tooltips name every class and spec the item is best in slot for at level 60, per tier ("GearGuide BiS: Fury Warrior (MC), Holy Paladin (Pre-raid, MC)"). Worked out from GearGuide's own stat weights and item sources, not copied from a community list, so WoW: Forever's new dungeons and gear count too. Tiers: Pre-raid (dungeons, quests, crafting, vendors, world drops), Molten Core and Blackwing Lair; each raid tier adds that raid's loot to what came before, so a pre-raid item MC doesn't beat stays BiS there. Quest, vendor and crafted gear above dungeon item level counts as needing a raid. Worked out in the background, one spec per frame, and only again when new items or sources arrive. Settings > General > In the game > "Best in slot on item tooltips" turns the line off.
- Gear Browser: a "Content" filter lists level 60 pre-raid gear, or Molten Core's or Blackwing Lair's loot.
- Build simulator stats use Inter Bold with brighter labels, so they're easier to read.
- Creature tooltips and loot inside dungeons: when the game hides a creature's name from addons, GearGuide now names it from the creature's ID (a list of 3,634 creatures from Questie's database ships with GearGuide), so its drops show on its tooltip and loot is credited to it instead of to the dungeon.
- Creature and vendor tooltips: Settings > General > Creature tooltips > Which drops has a new "Favorites only" choice, so hovering a boss shows just the favorites it drops (with drop chances and upgrade numbers).
- Tabs use a real bold font, Inter Bold, which comes with GearGuide, instead of text drawn twice (which looked blurry on some tabs). Settings > General > Appearance > Tab font switches to Friz Quadrata, the game's own title font.
- Realm-wide source sharing: GearGuide users on the same realm now share the item sources they find (which creature, quest or vendor gives an item) even without being in the same guild or group, through a hidden chat channel. Nothing shows in chat. Only the item, the source's name and the zone are sent, never your inventory, gear, level, gold or name. GearGuide tells you once in chat; the Sharing button (or /gg sharing off) turns it off and leaves the channel.
- Releases only add a shared source after three players reported it (was two).
- Gear Browser > "Additional drops": list mounts (81), toys and recipes (1,612) too, each with its own toggle (all off by default), with where they drop, are sold or rewarded. With a toggle on, their sources also show on the game's item tooltips and on creature tooltips. From Questie's and cmangos' databases; mounts, toys and recipes you loot or see at a vendor are learned in game too. Toys are only listed once the game confirms them as toys.
- Vendor tooltips: hovering a vendor lists the gear it sells that your class can use (upgrades first), plus its mounts, toys and recipes when those are turned on.
- Crafted items: the source names where the recipe comes from ("recipe: Vendor: ... ") and clicking it shows that place on the map.
- 1,094 more items: gear Questie knows a source for that GearGuide's item scan had missed (including Quel'Serrar and the Blackblade of Shahram). They show once the game confirms each one (in the background after login).
- 186 of those items are already confirmed by the game and ship with their real stats.
- Tooltips inside dungeons: creature, vendor and item tooltips now work when the dungeon hides unit or item details from addons (the tooltip's own text and the item ID stand in).
- WoW: Forever's reputation vendors: opening a quartermaster now records which reputation each item needs ("Requires Nightclaw Druids - Revered", read from the item) and where the quartermaster stands, so the item shows its reputation requirement and the vendor gets a map pin. Both are shared through releases.
- Dungeon loot is recorded again: inside dungeons the game often hides which creature dropped an item, and GearGuide then skipped it. Now a creature's name seen once (targeted, moused over or on a nameplate) names the loot of every creature of that kind, and loot whose creature can't be named is credited to the dungeon itself ("Drop: Krol'dok Stronghold (creature unknown)"), so it is listed with the dungeon in the Gear Browser and shared.
- Party loot inside dungeons: items up for a roll and items other players loot ("... receives loot") are recorded too, even if you never see them in a loot window.
- Quieter source sharing: only sources nobody has confirmed yet are shared (not those already in GearGuide's database, world drops, or sources three players already reported). The realm channel sends at most one message a minute, no longer repeats your older finds at login, sends your version at most once a day, and never answers older versions (guild and group still do). Copies that send faster than that on the channel are ignored.
- Lighter on your game: the recommendation list is worked out once per change (gear, level, spec, settings, new sources) instead of up to five times, creature tooltips remember a creature's drops instead of searching again on every redraw, reading the quest log no longer makes GearGuide look over the whole UI every two seconds while questing, the mini tracker no longer re-checks the zone each time you walk in or out of a building, map pins and routes stop redrawing when nothing changed and while the map is closed, bag badges redraw once after a gear set swap instead of once per slot, and the Gear Browser's dungeon and zone lists are only rebuilt when new sources arrive. Also: item source lists are worked out once per item instead of on every list row and tooltip, the Build Simulator's item list no longer rescans the whole database whenever item info arrives, loot windows are read once (not twice), profession windows are read once things settle instead of on every craft, the party inspect timer only runs in a party, the mini tracker's mouse-over check only runs in hover mode, lists redraw once per update instead of two or three times, and vendor prices are kept for at most 8 vendors per item.
- The main window shows GearGuide's version in its bottom-left corner.

## 0.17.3 (2026-11-21)

- Reputation gear: items that need a reputation ("Requires Honored with Timbermaw Hold") say so in the item details, with your standing and how much reputation is still to go, and item tooltips show "2,400 reputation to Honored with ..." until you reach it (179 items, from the cmangos item data).
- Upgrades on level up: when you level up, GearGuide lists in chat the gear in your bags and bank that you can wear now and that beats what you have on. The bank is remembered each time you open it. Can be turned off in Settings > General > In the game.
- Import Pawn scales: Settings > Stat Weights > "Import Pawn scale..." takes a Pawn scale string and uses it as your custom stat weights. Rating stats (CritRating, HitRating...) are converted to GearGuide's per 1% values; stats GearGuide doesn't score are listed.
- New window header: the GearGuide logo and a gold GEARGUIDE wordmark in spaced capitals, then your class (in its class color), spec and role on one line ("Rogue Assassination ◆ Melee DPS"). The level range is no longer shown there. On a narrow window the spec name is shortened and the role left out.
- Tabs: the tab names are bold, and the Settings tab sits on the right side of the window, apart from the gear tabs.
- Settings > General > Appearance: pick your own colors with the game's color picker (accent, background, title bar, text, dim text, border). Each one replaces only that color of the chosen theme and stays when you switch themes; "Theme" next to it, or "Use the theme's colors", goes back. The window border has a size setting (1 to 6) and its own color, next to the style (solid line, tooltip, dialog or none). Your old thin/thick border and accent color carry over.
- Settings > General > Appearance: colorblind-friendly upgrade colors (blue for better, orange for worse, instead of green and red) and a text size setting (85% to 125%).
- Scroll bars can be clicked and dragged: dropdown menus, the item details, the settings pages and the mini tracker. Clicking the bar jumps there; the bar widens while the mouse is over it.
- Item sources updated from QuestieDB 1.1.3: 402 new sources.
- Smaller database in memory: map locations and random bonus tables are stored packed and unpacked only when a map or item details open (about 1.4 MB less).

## 0.17.2 (2026-11-20)

- Gear browser dungeon menu: all nine of WoW Forever's new dungeons are listed (The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace), sorted by level among the others. Those whose loot isn't known yet show their level range, and what you loot inside them is recorded and listed there. Any other dungeon you loot in joins the menu too. World drops that a dungeon's creatures also carry (random greens, Black Malice, Ragehammer...) are no longer listed as that dungeon's loot.
- BoE world drops: every creature that can drop one now shows it on its tooltip (about 2,700 items from 3,600 creatures, from the cmangos loot tables), listed after the creature's own loot. An item's sources show one "World drop: any of N creatures (level X-Y)" line instead of a list cut off at 25, and about 1,000 world drops that had no known source before can now be recommended. Looting one from any of its creatures no longer announces a "new drop location". The mini tracker's zone list includes them too ("World drop", listed with random chest loot after the zone's own sources) when creatures of the zone can drop them.
- Settings > General > Creature tooltips: turn the drop list on or off, choose which drops it shows (upgrades and favorites, gear your class can use, or all gear), the lowest quality, the item level bracket (your recommendation range, any level, or 1-10 to 51-60), and whether BoE world drops are included. Favorites always show. World drops get their own "BoE world drops" header with their shared chance shown once.
- Gear browser zone filter: pick any outdoor zone of the world map (WoW Forever's new zones included, grouped by continent, with their levels) to list the gear its creatures and chests drop, its vendors sell and its quests reward, at every level. Dungeons and raids stay in the dungeon menu; rare world drops are left out. A zone only known from loot joins the list under "Other".
- Settings > General > Appearance: a color theme (Copper, Slate blue, Forest green, Crimson, Violet, Graphite and gold), your own accent color from the game's color picker, and the window border (thin line, thick line, none, tooltip or dialog border) for the main window and the mini tracker.

## 0.17.1 (2026-11-18)

- Share builds: "Share this set..." in the Build menu gives a short text to copy and send; "Import a build..." takes one and saves it as a new build.
- Inspect in GearGuide: a button on the game's Inspect window (or /gg inspect on your target) opens that player's gear in the Build Simulator, saved as "Name's gear".
- Loot roll help: on group loot rolls, the roll shows what the item is worth to you, and a chat line (only you see it) tells you who in your party it's an upgrade for. Party members don't need GearGuide: their gear is read with the game's Inspect while they're near you. Can be turned off in Settings.
- Upgrade numbers: item icons in your bags, the bank, merchants, loot and quest rewards show how the item compares to what you wear: how much better in green, how much worse in red. Item tooltips show it too. Works with Bagnon and other bag addons, and quest rewards get it in any quest window (the game's own, DialogueUI and others). Can be turned off in Settings.
- Settings are tidier: three tabs, General (incl. tooltips, item icons and loot), Tracker & Pop-up, and Stat Weights. Custom stat weights have their own tab, laid out in two columns; picking "Custom" in the Spec menu opens it. Settings reopens on the tab you used last.
- Random bonus fix ("of the Eagle", "of the Bandit"...): the bonus stats of items you wear or are offered are now counted. The game only reports the base item's stats, so before, a Cabalist Belt of the Eagle (Stamina, Intellect) could show as an upgrade for a rogue wearing a Sentinel Girdle of the Bandit (Agility, Attack Power). Any item could look better than such a belt: a Kurzen Headshrinker's Cinch (Stamina, spell power) showed +2.8. Upgrade numbers, loot roll help, the Build Simulator and the item details' random variants now read the bonus from the item's tooltip. (WoW: Forever links random bonuses differently from the original game, which hid them from GearGuide; the same fix makes looting a random bonus item remember its bonus again, and its game tooltip line show up.)
- Protection Paladin weights follow the November 17 hotfix: Blizzard is moving Paladin tanks to Spell Power for their damage (the Soulforge Armor tank set now has Spell Power instead of Strength), so Spell Power now counts as much as Stamina and Strength much less, while leveling too.
- Enhancement Shaman weights follow the November 10 hotfix: Intellect turns into less Attack Power and Maelstrom Weapon procs less often, so Intellect and Spell Power count less, and Strength and weapon damage lead.
- Hunters no longer get thrown weapons suggested: Auto Shot and hunter shots still need a bow, gun or crossbow.
- Gloves of Holy Might now show their source: Ghostmaw, a rare elite in Riverglades, with its location on the map.

## 0.17.0 (2026-11-16)

- New "Build Simulator" tab: try on any gear and see your character sheet with it. It looks like the game's character window: your character wears the simulated set (drag to turn, mouse wheel to zoom), and the stats panel shows what your attributes, health, mana, armor, attack power, weapon damage, crit, hit, dodge, parry, block and resistances would be. Click a slot to pick an item for it (best for your spec first, with the change in score), right-click a slot to empty it. "Reset to equipped" and "Clear all" start over. Your set is kept per character.
- "Where to get this set": under the character window, the simulated items you don't have yet, grouped by where they come from (dungeon, raid, zone, crafted...), each with its best source and drop chance. Click one to show it on the map; items you get drop off the list.
- Saved builds: keep up to 20 named sets per character. Pick "New build..." in the Build menu under the character window to save the current set, pick a build to load it, Save to update it, Delete (click twice) to remove it. A * shows the set changed since it was saved.
- Build Simulator item list: search by name, a level range (empty means up to your level, so it follows you as you level; type a higher level to plan ahead), and "Empty this slot".
- "Recommended build" button: fills every slot with the best item you can wear at your level, following your spec's weapon setup and best armor type. From level 50 the whole set is tuned together: hit, expertise and defense only count up to their caps (raid bosses at 60, same-level enemies before), your talents included, so the set doesn't waste stats past a cap.
- Gear browser: new dungeon and raid menu next to the slot menu. Pick an instance to list its loot (bosses, trash and chests, without rare world drops) at every level; each row names the boss that drops it. Dungeons are sorted by level and show the usual level of their loot.
- Scoring fix: hit, crit, dodge, parry, block, haste and expertise on items are ratings (10 hit rating is 1% hit, 14 crit rating is 1% crit), but they were scored as if each point were 1%. Items with these stats were valued far too high; recommendations and the gear browser now convert them using the game's own conversion.
- Fix: borders of menus, input boxes and buttons no longer lose an edge at UI scales below 100%.
- The window's tabs are easier to read. After an update, new features get a small "NEW" badge until you first use them (once, never again).
- Item sources: drops that don't line up with WoW Forever's current data are no longer shown. The level 30 copies of Molten Core rings, the Choker of the Fire Lord and Earthshaker were listed as drops from starting-zone creatures (Stonetusk Boar, Murloc...), and a few items from rare creatures came from an older version of the game. Drops with a known drop chance, and drops players have looted in game, still show.
- "Ignore" button in the item details: an ignored item is never recommended again, not on the Recommended tab, in the mini tracker, the zone list, the Gear Acquired pop-up, creature tooltips or the Build Simulator's recommended build. It still shows in the gear browser, marked "(ignored)". Click "Unignore" to undo, or clear the whole list in Settings > Recommendations. Ignoring a favorite removes it from your favorites (and favoriting an ignored item un-ignores it). Kept per character.
- Raid gear is no longer recommended before level 60, including WoW Forever's level 30 copies of Molten Core items (Quick Strike Ring, Choker of the Fire Lord...). Favorites still show.

## 0.16.2 (2026-11-15)

- Random bonus items (e.g. Cross Dagger "of the Falcon" or "of the Monkey"): looting one now counts as a drop of the base item, so the creature and its map location are recorded there. The item details have a new "Random variants" section with every possible bonus, its stats, its score for your spec and how often it drops, best for you first (1,671 items).
- Game tooltips of a random bonus item now show which item it's a variant of and how often that bonus drops.
- Gear browser: searching for an item's full name with its bonus (e.g. "Cross Dagger of the Falcon") now finds the base item.
- Loot fix: drops are now recorded with auto loot on. Before, auto loot could empty the loot window before GearGuide read it, and the drop was lost.
- World map fix: clearing GearGuide's pins no longer removes your own map waypoint.
- Tooltip fix: item tooltips in the GearGuide window no longer jump when the item finishes loading.
- Removed item sources without a usable name ("Unknown", "Container" or empty). Creature tooltips now list the same sources as the item details.
- Smaller fixes: scores from custom stat weights are labeled "Custom", the Gear Acquired preview in Settings no longer replaces a real pop-up, and /gg forget also clears shared sources and learned variants.
- Cross Dagger: added Nightbane Dark Runner (Duskwood) as a source.

## 0.16.1 (2026-11-15)

- "New drop location discovered for [item]": when you loot gear from a creature that isn't listed as a source for it yet, a message shows on screen and in chat (with the item link). Can be turned off in Settings > General.
- World drops (items that can drop from any creature of the right level, e.g. Feet of the Lynx) now keep the creatures players find them on. Before, these were hidden because the database only lists a few chests for them.
- Drops found by players now get the creature's map location when the database knows where it spawns.
- Gear browser: searching by name now finds items outside the level range (class, slot and quality filters still apply).
- Feet of the Lynx: added Skeletal Horror (Duskwood) as a source.
- 927 new item sources from player discoveries.

## 0.16.0 (2026-11-15)

- Custom stat weights: pick "Custom" in the Spec menu (window header) to score gear with your own value for every stat. Settings has the editor: one box per stat (decimal commas like 0,5 work; empty or 0 ignores the stat, negative values mark stats you'd rather avoid), the spec it's based on (decides your role and how you hold weapons), and a button to reset to that spec's researched values. Your first switch copies your current spec's weights; your values are kept per character.
- "Gear Acquired" pop-up: when an item GearGuide currently recommends for you, or one you favorited, lands in your bags, a pop-up shows it for a few seconds. Hover to keep it open, left-click to open the item, right-click to dismiss. Gear you already had (at login, in your bank) doesn't trigger it.
- The pop-up can be moved (drag it) and made wider or narrower (drag its corner). Settings has a new section to turn it off, lock its position and size, scale it, show a preview to place it with, and reset its position.
- 919 new item sources from player discoveries.

## 0.15.2 (2026-11-15)

- Opening a source on the map no longer also places the game's own map pin and waypoint arrow: GearGuide's shaded areas and pins show where to go. You can turn the game's waypoint back on in Settings ("Set a waypoint arrow").

## 0.15.1 (2026-11-15)

- World map fix: shaded areas and outlines were still hidden behind the map's own layers. They are now placed above everything the map draws, with GearGuide's pins on top.

## 0.15.0 (2026-11-15)

- World map fix: area outlines (and roaming routes) were drawn underneath the map, so only pins showed. They are now drawn on top of the map, below the pins.
- Creatures without a known location (mostly WoW: Forever's own creatures, e.g. Nar'gurk) are now placed on the map once you loot one or target one up close, and get their zone name. In dungeons the dungeon's name is shown. Future GearGuide updates will include these locations for everyone.

## 0.14.1 (2026-11-15)

- World map: chests now also show the areas where they can be found (shaded and outlined, one pin in the middle) instead of a pin on every spawn. Chests of the same kind are combined, so the areas cover all of them.
- Very spread-out spawns no longer turn into one huge area covering most of a zone: those are split into smaller areas or stay as pins.

## 0.14.0 (2026-11-15)

- Raid loot: 481 raid and world boss items that were missing from the database are now included, e.g. Perdition's Blade and Bonereaver's Edge (Ragnaros), with their drop chances. Only loot that drops exclusively in raids or from world bosses was added, listed only under those bosses and creatures.
- These items appear once your game client confirms them: GearGuide asks the client in the background and uses its own item data (WoW: Forever's real stats). Items the client doesn't know never show up.
- Removed a few wrong drop sources where a creature far below an item's level was listed as dropping it (e.g. a level 57 epic "dropped" by a level 16 creature).

## 0.13.0 (2026-11-15)

- Creature tooltips: mouse over a creature to see which of your recommended and favorite items it drops, with the drop chance and the score gain over what you have equipped (favorites are marked with a star). Can be turned off in Settings.
- World map: creatures that spawn in groups now have the whole area they live in shaded and outlined, with one pin in the middle, instead of a pin on every spawn.
- Update notice: when a guild or group member uses a newer GearGuide, you get a one-time message in chat (and a note in the window footer) telling you to update. Works from this version on, and only with source sharing turned on.

## 0.12.1 (2026-11-14)

- Fixed raid gear showing up as a drop from low level creatures (e.g. Molten Core rings "dropped" by a Stonetusk Boar in Elwynn Forest). Loot from a bag or other container was credited to whatever dead creature you had targeted, and then shared with other GearGuide users. GearGuide now only learns loot from the creature it really came from, ignores gear far above that creature's level, and hides such wrong entries already learned or shared.

## 0.12.0 (2026-11-14)

- Drop chances: creature and chest drops now show how likely the item is to drop (e.g. "Drop: Ragnaros 20%") in item tooltips, the item details and the mini tracker. The creatures with the best chance are listed first.
- 359 more items now show where they drop, mostly boss and named-creature loot (e.g. Choker of the Fire Lord, Battleguard Sartura's drops).
- Drop chances come from the cmangos classic-db project and are based on the original game; WoW: Forever's own rates may differ slightly.

## 0.11.4 (2026-11-14)

- Main window item tooltips no longer jump around: they open right of and below the cursor (left or
  above only when there's no room on screen) and stay put while you move along the row.

## 0.11.3 (2026-11-14)

- Items without a known source now say "Not discovered yet"; the footer button is now
  "Undiscovered: Shown/Hidden".
- Removed developer instructions ("run update_db.py") from player-facing text, and the
  "older game build" note from the window footer.

## 0.11.2 (2026-11-14)

- Item tooltips in the main window open beside the mouse cursor, on the side with more room, and
  follow it along the row (they used to appear wherever the last tooltip had been).

## 0.11.1 (2026-11-13)

- Mini tracker hover mode (and 0% background opacity) now also hides the frame's border.

## 0.11.0 (2026-11-13)

- Mini tracker scale (60-160%) in Settings or `/gg mini scale 60-160`; its top-left corner stays put.
- Mini tracker hover mode (Settings, the tracker's options menu, or `/gg mini hover`): the header and
  background fade out so only the item list shows, and come back while the mouse is over the tracker,
  its menu is open, or the main window is open.
- Item tooltips beside a scaled mini tracker are placed correctly.

## 0.10.0 (2026-11-13)

- New Settings tab in the main window (also `/gg settings`): minimap icon, source sharing, unknown
  sources, recommendation level range, lowest recommended quality, mini tracker (shown, rows, background
  opacity, hide acquired, auto-open, hide in battlegrounds/arenas), main window scale, and world map
  patrol routes and waypoint arrow.
- Mini tracker header: the open-window, hide-acquired, auto-open and opacity buttons are now one
  options menu, leaving more room for the zone name.

## 0.9.0 (2026-11-13)

- Mini tracker background opacity: new header button (click: more transparent, right-click: less,
  mouse wheel: 5% steps) or `/gg mini opacity 0-100`. Text and icons stay fully visible; saved
  between sessions.

## 0.8.1 (2026-11-13)

- Honor vendor prices: PvP rank gear no longer shows the old vanilla gold price (WoW: Forever sells it
  for Honor). Opening an honor vendor records the real cost (Honor Points, battleground marks and any
  gold), and it then shows on every honor vendor for that item. Until then the source says "Honor".
- Fixed: on clients that report Honor/Arena Points separately, those were left out of recorded prices.

## 0.8.0 (2026-11-13)

- Patrolling rare mobs: their route is drawn on the world map like roaming vendors' (Ghost Howl,
  Narillasanz, Mazzranache and about 50 more). Rare drops are marked "(rare)" in source lists.

## 0.7.0 (2026-11-13)

- Roaming vendors: clicking a vendor that walks around (Antonio Perelli, Zixil, Lizzarik, ...) draws
  its route on the world map. Routes that cross zones show on each zone's map (click again for the next).

## 0.6.0 (2026-11-13)

Item sources refreshed (11227 gear items, client build 70888).
- Vendor prices for 926 items (cmangos classic-db; prices seen in game take priority)

## 0.5.1 (2026-11-13)

Item sources refreshed (11227 gear items, client build 70888).
- Item sources updated from QuestieDB 1.0.16 (2023-11-14, a444a64) (1354 items changed)
- 3373 new item sources

## 0.5.0 (2026-11-12)

- Vendor prices: "Where to get it" shows what a vendor charges for an item, in gold and every
  other currency or token it costs (e.g. "Vendor: Gerard Abernathy (Westfall) - 1g 23s 45c").
  Prices are learned when you open a vendor and will ship with future database updates
- Fix: a vendor or quest giver could be listed twice (once from the database, once learned in game)

## 0.4.9 (2026-11-12)

- Assassination rogues from level 40 are only recommended daggers for main and off hand
  (ranged slot unchanged; other rogue specs still see every weapon type)

## 0.4.8 (2026-11-12)

- The mini tracker scrolls: the +/- buttons set how many rows it shows, and the mouse wheel
  scrolls through the rest of the list (up to 60 items). A thin bar on the right shows where you are
- Common (white) items are no longer recommended; favorites still show. The Gear Browser now
  starts at Uncommon+ (pick Common+ or Any quality in its quality filter to see them)

## 0.4.7 (2026-11-12)

- The mini tracker hides itself in battlegrounds and arenas and comes back when you leave
  (if you had it open). You can still open it mid-match; it stays open until your next entry
- No zone view or auto-popup inside battlegrounds and arenas

## 0.4.6 (2026-11-12)

Item database rebuilt from client build 70888: 11227 gear items.
- Hidden: the Super Hogger event items (Thunderfury, Sulfuras, Rhok'delar, Band of Sulfuras), also
  when your own /gg scan contains them
- Items with an unknown source are now hidden from recommendations, the browser and the mini
  tracker. Show them with the "Unknown sources" button in the window footer or /gg unknown.
  Favorites always show

## 0.4.5 (2026-11-12)

- Fix: the item tooltip on the mini tracker opened on top of the tracker when it sat near the
  left screen edge; it now opens beside the tracker, on whichever side has room

## 0.4.4 (2026-11-12)

Item database rebuilt from client build 70888: 11231 gear items.
- Removed 116 developer test items (AHNQIRAJ TEST ITEM, "(Test)" gear, QATest rings, ...); they are
  also hidden if your own /gg scan picked them up
- Fix: new characters were recommended high-level gear. Items without a level requirement (many
  quest rewards and WoW: Forever drops) now count at their item level - 5, like every other item
- Fix: items worth nothing to your spec (score 0, e.g. stat-less relics) are no longer recommended

## 0.4.3 (2026-11-12)

Item sources refreshed (11347 gear items, client build 70888).
- 14 new item sources
- Mini tracker zone view: in a zone or instance with drops that are upgrades for you (or favorites),
  the mini tracker lists those items and who drops them; Ctrl-click a row to see the spot on the map
- New mini setting (map button in its header, or /gg mini auto): auto-open the mini tracker when you
  enter such a zone, and close it again when you leave (only if it opened itself)
- Fixed an error flood from protected unit values when hovering mobs
- Larger, less crowded buttons; EllesmereUI-style window backdrop with see-through rows
- Crafted "Pattern" items now name the right profession (Tailoring or Leatherworking)

## 0.4.2 (2026-11-12)

Item sources refreshed (11347 gear items, client build 70888).
- 4278 new item sources
- Faction aware: Alliance-only and Horde-only items (faction quest rewards, city vendors, PvP rank
  gear) are hidden for the other faction, and the other faction's sources are left out of the list

## 0.4.1 (2026-11-12)

Item sources refreshed (11347 gear items, client build 70888).
- Sources for 1274 more items: crafted gear (with the profession and where to get the recipe),
  PvP rank rewards and starting equipment
- Recommendations only show gear your spec should use: the best armor type for your class and
  level, and only stats your spec values (no Intellect robes for rogues, no Strength rings for mages)
- Weapons follow your spec's setup: dual wielders get one-handers in the off hand, shield and caster
  specs get shields / off-hand items, two-hander specs get no off-hand section

## 0.4.0 (2026-11-12)

Item sources refreshed (11347 gear items, client build 70888).
- 19015 new item sources
- Where to get it: every creature, vendor, quest giver and chest is listed; click one to open the
  world map at its location (dungeon bosses show the dungeon entrance; repeat clicks cycle locations)
- Favorites: star items to pin them at the top of Recommended and the mini tracker
- In-game source sharing with guild and group (invisible addon messages), opt out with the
  Sharing button or /gg sharing off
- Researched stat weights for all 28 specs, including Forever's Haste and Expertise

## 0.3.1 (2026-11-12)

Initial item database from client build 70888: 11347 gear items, 6175 with known sources.
- Item sources include QuestieDB 1.0.12 (2023-11-14, 4d31c10)

