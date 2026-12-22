// A buried site (buried_sites.dm): a ship burial in a mound raised over a far older tomb.
//
// A low passage leads between standing stones to a small room with a cell on
// either side. The planked door beyond it shuts in a timber chamber with a whole
// ship, its chief and all they were given to take along. The air in there has been
// dead for as long as they have: a plug in the west cell's roof lets it out, which
// one of the rune stones says. The other tells of the queen's room past the stem,
// behind a stone that gives when it is felt along by hand.
//
// The dangers are the bad air, a cracked roof timber inside the door and the dark.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/barrow
	id = "barrow"
	name = "burial mound"
	map_note = "The note beside it reads: a ship lies under this ground with its chief in it, and no one has dug here. Bring a light, a shovel and some wood."
	entry_x = 13
	entry_y = 32
	steps_name = "narrow way down"
	steps_desc = "A gap between two slabs, going down under the mound. Cold air comes out of it."
	steps_state = "rampdark"
	steps_leave = "You crawl up between the slabs and into the open."
	wall_state = "stone_block_wall"
	wall_name = "stone wall"
	wall_desc = "Rough slabs stacked without mortar. Moss grows in the cracks."
	clue = "hoard"
	records = list("menhir" = "mathematics", "runestone" = "mathematics", "bones" = "medicine", "queen" = "medicine", "horse" = "agriculture", "loom" = "agriculture", "stem" = "engineering", "mast" = "engineering", "anvil" = "natural_science")
	rubble_tint = "#a8a8a8"
	climates = list("tundra", "taiga", "polar")
	rows = list(
		"...........................",
		"...........................",
		"...........hhhhh...........",
		"...........hhhhh...........",
		"...........hhhhh...........",
		".............H.............",
		"........eeeeeeeeeee........",
		".......eeeeeeseeeeee.......",
		"......eeeeeessseeeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeessssseeeee......",
		"......eeeeeessseeeeee......",
		".......eeeeeeseeeeee.......",
		"........eeeeeeeeeee........",
		".............S.............",
		"...........ccccc...........",
		".......www.ccccc.www.......",
		".......wwwwcccccwwww.......",
		".......www.ccccc.www.......",
		"...........ccccc...........",
		"............ppp............",
		"............ppp............",
		"............ppp............",
		"............ppp............",
		"............RRR............",
		"............ppp............",
		"............ppp............",
		"...........................",
		"...........................",
	)
	floors = list(
		"p" = list("stone_old", "paved floor", "Flat stones with moss between them."),
		"R" = list("stone_old", "paved floor", "Flat stones under broken roofing slabs."),
		"c" = list("stone_bricks", "paved floor", "Large slabs, fitted with care."),
		"w" = list("cobble_vertical_dark", "stone floor", "Small stones packed on edge."),
		"S" = list("dirt", "earth floor", "Splinters of oak and clay."),
		"e" = list("dirt", "earth floor", "Packed earth, strewn with birch bark."),
		"s" = list("wood_ship", "ship's deck", "Oak planks, clinched with iron. The ship was hauled up from the water to lie here."),
		"H" = list("stone_old", "stone floor", "The floor is scored where the stone slid back."),
		"h" = list("cobble_vertical_dark", "stone floor", "Small stones packed on edge, part of the older tomb."),
	)
	other_walls = list(
		"S" = list("nordic", "timber wall", "Split oak trunks, set side by side. The earth behind them has pushed them inwards."),
		"e" = list("nordic", "timber wall", "Split oak trunks, set side by side. The earth behind them has pushed them inwards."),
		"s" = list("nordic", "timber wall", "Split oak trunks, set side by side. The earth behind them has pushed them inwards."),
		"H" = list("nordic", "timber wall", "Split oak trunks, set side by side. The earth behind them has pushed them inwards."),
	)
	blocks = list(
		"R" = /obj/structure/rock_face/buried/blocked,
		"S" = /obj/structure/rock_face/buried/blocked/planks,
		"H" = /obj/structure/rock_face/buried/hidden,
	)
	rough = list()
	bad_air = list("e" = "blackdamp", "s" = "blackdamp", "S" = "blackdamp")
	works = list(
		"draught" = list(6, "The plug comes away in a shower of earth. Stale air sighs up the shaft, and fresh air follows it in.", "e", "s", "S"),
	)
	things = list(
		list(12, 31, "kerb"), list(14, 31, "kerb"), list(12, 28, "stones"), list(14, 27, "stones"), list(14, 28, "rubble"), list(12, 25, "torch_stub"),
		list(14, 25, "torch_stub"), list(11, 20, "menhir"), list(15, 20, "menhir"), list(11, 24, "runestone"), list(15, 24, "runestone2"), list(12, 20, "jar"),
		list(14, 20, "jar"), list(7, 22, "basin"), list(8, 21, "bones"), list(7, 23, "bones"), list(9, 23, "jar_broken"), list(7, 21, "draught"),
		list(9, 21, "antler"), list(19, 22, "chest_offer"), list(19, 21, "jar"), list(18, 21, "jar"), list(19, 23, "jar_open"), list(17, 23, "basket"),
		list(18, 23, "hounds"), list(13, 18, "beam"), list(8, 8, "post"), list(18, 8, "post"), list(8, 16, "post"), list(18, 16, "post"),
		list(8, 12, "post"), list(18, 12, "post"), list(13, 9, "mast"), list(13, 12, "bed"), list(13, 7, "stem"), list(13, 17, "stern"),
		list(12, 10, "lamp"), list(14, 10, "lamp"), list(16, 17, "lamp"), list(10, 17, "lamp"), list(11, 13, "chest_arms"), list(15, 13, "chest_gold"),
		list(11, 10, "oar"), list(15, 10, "oar"), list(11, 15, "oar"), list(15, 15, "oar"), list(10, 9, "shieldrow"), list(10, 11, "shieldrow"),
		list(10, 14, "shieldrow"), list(16, 9, "shieldrow"), list(16, 11, "shieldrow"), list(16, 14, "shieldrow"), list(12, 15, "cauldron"), list(14, 15, "barrel"),
		list(13, 14, "sword"), list(9, 17, "horse"), list(17, 15, "horse"), list(13, 16, "hounds"), list(7, 14, "loom"), list(7, 15, "chest_cloth"),
		list(7, 13, "bucket"), list(19, 10, "rack"), list(19, 11, "spears"), list(19, 13, "chest_tools"), list(19, 14, "anvil"), list(19, 16, "barrel"),
		list(7, 9, "barrel"), list(7, 10, "pelts"), list(19, 9, "pelts"), list(10, 7, "table"), list(16, 7, "board"), list(9, 13, "post_fallen"),
		list(10, 13, "rubble"), list(7, 11, "jar"), list(7, 16, "jar_open"), list(19, 15, "kettle"), list(9, 7, "basket"), list(17, 7, "basket"),
		list(17, 11, "stones"), list(9, 10, "stones"), list(13, 3, "hoard"), list(11, 3, "hoard_arm"), list(15, 3, "hoard_cup"), list(12, 2, "queen"),
		list(14, 2, "lamp"), list(11, 2, "menhir_small"), list(15, 2, "menhir_small"), list(11, 4, "jar"), list(15, 4, "jar"),
	)

/datum/buried_plan/barrow/owner_name()
	return pick("Hrafn the Far-Sailed", "Ulf Broad-Beard", "Ketil of the Long Ships", "Sigurd Iron-Ring", "Thora Shield-Breaker", "Asgeir the Grey")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above, state afterwards.
/datum/buried_plan/barrow/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the burial mound's furnishings.
/datum/buried_plan/barrow/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	return list(
		"kerb" = list(plain, "standing stone", "A rough stone set upright beside the way in.", 'icons/obj/statue.dmi', "megalith_bottom", TRUE, null, "megalith_top"),
		"menhir" = list(plain, "standing stone", "It was old when the mound was built. The builders raised the mound round it.", 'icons/obj/holy_sites.dmi', "menhir", TRUE, null, null),
		"menhir_small" = list(plain, "standing stone", "The far end of the older tomb.", 'icons/obj/holy_sites.dmi', "menhir", TRUE, null, null),
		"stones" = list(plain, "fallen stones", "Stones from the roof.", 'icons/obj/flora/rocks.dmi', "rock2", FALSE, "#a0a0a0", null),
		"rubble" = list(plain, "rubble", "Broken stone, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, null, null),
		"torch_stub" = list(plain, "burned torch", "The stub of a torch, burned down to its iron ring.", 'icons/obj/structures.dmi', "torch_stand1", FALSE, null, null),
		"runestone" = list(plain, "rune stone", "The runes read: '%OWNER% lies in the ship. The air in there is the dead's own. Pull the plug in the west cell and let it out before you go in.'", 'icons/obj/statue.dmi', "runestone", TRUE, null, null),
		"runestone2" = list(plain, "rune stone", "The runes read: 'The ship steers for the star that never moves. What the queen took with her lies ahead of the stem.'", 'icons/obj/statue.dmi', "runestone_2", TRUE, null, null),
		"jar" = list(plain, "sealed jar", "A jar of burned bones, stopped with pitch.", 'icons/obj/stone_age_storage.dmi', "storage_jar_full", TRUE, "#c8a890", null),
		"jar_open" = list(plain, "old jar", "A jar with a dry crust of mead at the bottom.", 'icons/obj/stone_age_storage.dmi', "storage_jar", TRUE, "#c8a890", null),
		"jar_broken" = list(plain, "cracked jar", "Its ashes have run out across the floor.", 'icons/obj/stone_age_storage.dmi', "storage_jar_unfired", TRUE, null, null),
		"basin" = list(plain, "stone basin", "A wide stone bowl, stained with ash.", 'icons/obj/stone_age_storage.dmi', "zeer_pot_unfired", TRUE, null, null),
		"bones" = list(plain, "old bones", "These are much older than the ship.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"antler" = list(plain, "antler picks", "Red deer antlers, worn smooth where hands held them. They dug the mound with these.", 'icons/obj/stone_age_storage.dmi', "storage_pit_full", FALSE, null, null),
		"draught" = list(/obj/structure/buried_piece/works, "clay plug", "A plug of clay and turf rammed into a shaft in the roof. There is a loop of rope through it.", 'icons/obj/mechanisms.dmi', "pull_cord", TRUE, null, null, "pull_cord_pulled"),
		"chest_offer" = list(/obj/structure/buried_piece/find/chest, "oak chest", "An offering left at the door for the one inside.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"hounds" = list(plain, "hound's bones", "A big hound, laid down with its collar on.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"horse" = list(plain, "horse's bones", "A horse, killed at the graveside to go with its rider.", 'icons/effects/blood.dmi', "remainsxeno", FALSE, "#e8dcc0", null),
		"basket" = list(plain, "old basket", "A basket of hazelnuts, all hollow.", 'icons/obj/stone_age_storage.dmi', "basket_full", FALSE, null, null),
		"beam" = list(/obj/structure/buried_piece/trap/slab/beam, "sagging timber", "A roof timber over the door has cracked right through, and earth trickles past it. A piece of wood would prop it.", 'icons/obj/structures.dmi', "debris3", FALSE, "#a07850", null),
		"post" = list(plain, "roof post", "A post cut from a whole oak, carved with beasts that bite their own tails.", 'icons/obj/structures.dmi', "nordic_pillar", TRUE, null, null),
		"post_fallen" = list(plain, "fallen timber", "A post that gave way under the mound's weight.", 'icons/obj/structures.dmi', "debris4", TRUE, "#a07850", null),
		"mast" = list(plain, "mast", "The stump of the mast. They sawed it off to get the roof on.", 'icons/obj/structures.dmi', "nordic_pillar", TRUE, "#ffe0b0", null),
		"stem" = list(plain, "stem post", "A dragon's head, looking north.", 'icons/obj/statue.dmi', "gargoyle", TRUE, "#c08850", null),
		"stern" = list(plain, "steering oar", "The steering oar is still lashed in its place.", 'icons/obj/weapons.dmi', "quarterstaff", FALSE, null, null),
		"bed" = list(/obj/structure/buried_piece/find/coffin, "ship burial", "%OWNER%, laid on a bed of furs with coins on the eyes.", 'icons/obj/closet.dmi', "coffin", TRUE, "#d0b890", null, "coffin_open"),
		"lamp" = list(/obj/structure/buried_piece/brazier/candles, "iron lamp", "A bowl of old seal fat on an iron spike.", 'icons/obj/light_fixtures.dmi', "bronze_lampstand", TRUE, null, null, "bronze_lampstand_on"),
		"oar" = list(plain, "oars", "A bundle of oars.", 'icons/obj/weapons.dmi', "spear", FALSE, null, null),
		"shieldrow" = list(plain, "painted shield", "One of the shields that hung along the ship's side. The wood falls apart when it is lifted.", 'icons/obj/weapons.dmi', "iron_shield", FALSE, null, null),
		"cauldron" = list(plain, "cauldron", "An iron cauldron, big enough for thirty.", 'icons/obj/kitchen.dmi', "empty_pot", TRUE, null, null),
		"kettle" = list(plain, "small cauldron", "It hung over the cooking fire.", 'icons/obj/kitchen.dmi', "empty_pot", TRUE, null, null),
		"barrel" = list(plain, "barrel", "Whatever was in it has dried to a black crust.", 'icons/obj/barrel.dmi', "barrel_wood", TRUE, null, null),
		"sword" = list(find, "sword in its scabbard", "It lies at the feet, with the hilt to the right hand.", 'icons/obj/weapons.dmi', "gladius", FALSE, "#d0d0d8", null),
		"chest_arms" = list(/obj/structure/buried_piece/find/chest/wood, "sea chest", "A rower's chest, worn where he sat on it.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"chest_gold" = list(/obj/structure/buried_piece/find/chest/wood, "sea chest", "The lid is carved with a serpent, and it is locked with a bar.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"loom" = list(plain, "loom", "An upright loom with a strip of cloth still on it.", 'icons/obj/storage_racks.dmi', "clothes_rail", TRUE, null, null),
		"chest_cloth" = list(/obj/structure/buried_piece/find/chest, "cloth chest", "Moths have been at the cloth. Something hard is rolled up in it.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"bucket" = list(plain, "ash bucket", "A bucket bound with bronze.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"rack" = list(plain, "weapon rack", "The spears are rust and the axe hafts are dust.", 'icons/obj/storage_racks.dmi', "weapon_rack", TRUE, null, null),
		"spears" = list(plain, "spears", "A bundle of spears with their points eaten away.", 'icons/obj/weapons.dmi', "pilum", FALSE, null, null),
		"chest_tools" = list(/obj/structure/buried_piece/find/chest, "smith's chest", "A chest of iron and bronze, cut into bars.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"anvil" = list(plain, "anvil stone", "A smith's stone anvil.", 'icons/obj/cross.dmi', "stone_altar", TRUE, null, null),
		"pelts" = list(plain, "furs", "A heap of furs that comes apart in your hand.", 'icons/obj/stone_age_storage.dmi', "pit_lining", FALSE, null, null),
		"table" = list(plain, "low table", "Set with wooden plates for a feast.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"board" = list(plain, "game board", "A board game, left half played.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"queen" = list(plain, "old bones", "She lies on her side with her hands under her cheek. The runes on the wall call her the queen.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"hoard" = list(/obj/structure/buried_piece/find/chest, "treasure chest", "A small red chest with a lock that has rusted open.", 'icons/obj/storage.dmi', "treasure_chest", TRUE, null, null, "treasure_chest_opened"),
		"hoard_arm" = list(find, "rolled cloth", "A roll of tarred cloth tied with silver wire.", 'icons/obj/storage.dmi', "wood_crate", FALSE, "#c8b8a0", null),
		"hoard_cup" = list(find, "silver pitcher", "It is dented on one side, from a raid or from a quarrel.", 'icons/obj/claystuff.dmi', "pitcher_silver", FALSE, null, null),
	)

/datum/buried_plan/barrow/finds(key)
	switch (key)
		if ("chest_offer")
			return list(list(/obj/item/clothing/accessory/armband/armbangle/bronze), list(/obj/item/stack/material/copper, rand(4, 8)))
		if ("bed")
			return list(list(/obj/item/clothing/head/helmet/medieval/viking), list(/obj/item/clothing/accessory/armband/armbangle/gold), list(/obj/item/stack/money/silvercoin, rand(10, 20)))
		if ("sword")
			return list(list(/obj/item/weapon/material/sword/vikingsword))
		if ("chest_arms")
			return list(list(/obj/item/weapon/material/hatchet/battleaxe), list(/obj/item/stack/material/iron, rand(8, 12)))
		if ("chest_gold")
			return list(list(/obj/item/stack/material/gold, rand(4, 7)), list(/obj/item/stack/material/silver, rand(6, 10)))
		if ("chest_cloth")
			return list(list(/obj/item/clothing/accessory/jewellery/brooch, "silver"), list(/obj/item/clothing/accessory/jewellery/brooch, "gold"))
		if ("chest_tools")
			return list(list(/obj/item/stack/material/iron, rand(10, 16)), list(/obj/item/stack/material/bronze, rand(6, 10)))
		if ("hoard")
			return list(list(/obj/item/clothing/head/circlet, "silver"), list(/obj/item/clothing/accessory/necklace/gold), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(2, 4)))
		if ("hoard_arm")
			return list(list(/obj/item/clothing/accessory/armband/armbangle/silver), list(/obj/item/stack/material/silver, rand(6, 10)))
		if ("hoard_cup")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/silver))
	return list()
