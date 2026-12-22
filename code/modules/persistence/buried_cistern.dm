// A buried site (buried_sites.dm): a city's cistern, from an empire that has gone.
//
// Steps come down to a hall of columns, knee-deep in water, crossed by raised
// walks that have fallen in here and there. Drain shafts under the water swallow
// anyone who runs. North is a shrine to the spring; west, behind a fallen roof,
// the keeper's office with the valve that empties the place; south-east a store.
// A flooded tunnel in the north-east corner leads up to a room where a paymaster
// hid a legion's money and its standard. It can be swum on one breath, or walked
// once the valve is opened.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/cistern
	id = "cistern"
	name = "cistern"
	map_note = "The note beside it reads: a hall of columns lies under this field, half full of water, and a legion's pay was never found. Bring a light and a pickaxe."
	entry_x = 17
	entry_y = 27
	steps_name = "worn steps"
	steps_desc = "A broad flight of steps going down. Water drips somewhere below."
	steps_state = "sandstone_stairs"
	steps_leave = "You climb the worn steps back into the open."
	wall_state = "roman"
	wall_name = "stone wall"
	wall_desc = "Pale blocks lined with hard red plaster to keep the water in."
	clue = "arms"
	records = list("column" = "engineering", "sluice" = "engineering", "pipes" = "natural_science", "inscription" = "mathematics", "scrolls" = "mathematics", "keeper" = "medicine", "paymaster" = "military", "nymph" = "engineering")
	rubble_tint = "#e8e0d0"
	climates = list("semiarid", "savanna", "temperate")
	owner_marks = FALSE
	min_age = 2
	rows = list(
		"..................................",
		"..................................",
		"........................rrrrrrr...",
		".............qqqqqqqqq..rrrrrrr...",
		".............qqqqqqqqq..T.........",
		".............qqqqqqqqq..WW........",
		".............qqqqqqqqq...W........",
		".............qqqqqqqqq...W........",
		".................m.......W........",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......mmmwwmmmmmmmmmmmwmmmm......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		".......wwwwwwwwwmmmwwwwwwwww......",
		"........R.......lll.......v.......",
		"........o......lllll......v.......",
		"....oooooooo...lllll..vvvvvvvvv...",
		"....oooooooo...lllll..vvvvvvvvv...",
		"....oooooooo...lllll..vvvvvvvvv...",
		"....oooooooo...lllll..vvvvvvvvv...",
		"..................................",
		"..................................",
	)
	floors = list(
		"l" = list("marble_tile0", "tiled floor", "White tiles, cracked by frost."),
		"w" = list("stone_bricks", "cistern floor", "Smooth stone under a film of silt."),
		"m" = list("decorative_marble_tile0", "raised walk", "A walk of marble slabs, a hand above the water."),
		"q" = list("marble_checkerboard", "shrine floor", "Black and white marble."),
		"R" = list("stone_bricks", "stone floor", "Broken plaster and stone lie all over it."),
		"o" = list("stone_bricks", "stone floor", "Plain stone, swept clean by a careful keeper."),
		"v" = list("cobble_horizontal", "cobbled floor", "Cobbles stained with oil and wine."),
		"W" = list("stone_old2", "tunnel floor", "Slime over smooth stone."),
		"T" = list("stone_old", "stone step", "A step up out of the tunnel."),
		"r" = list("stone_bricks", "stone floor", "Dry stone, above the reach of the water."),
	)
	blocks = list(
		"R" = /obj/structure/rock_face/buried/blocked,
	)
	rough = list()
	water = list("w" = 0.4, "W" = 1)
	water_desc = "Clear, cold water over a pale floor."
	works = list(
		"sluice" = list(8, "The valve squeals round. Far below, water starts to run, and the level in the hall sinks away.", "w", "W"),
	)
	things = list(
		list(8, 10, "column"), list(8, 12, "column"), list(8, 16, "column"), list(8, 18, "column"), list(11, 10, "column"), list(11, 12, "column"),
		list(11, 16, "column_fallen"), list(11, 18, "column"), list(14, 10, "column"), list(14, 12, "column"), list(14, 16, "column"), list(14, 18, "column"),
		list(20, 10, "column"), list(20, 12, "column"), list(20, 16, "column"), list(20, 18, "column"), list(23, 10, "column"), list(23, 12, "column_fallen"),
		list(23, 16, "column"), list(23, 18, "column"), list(26, 10, "column"), list(26, 12, "column"), list(26, 16, "column"), list(26, 18, "column"),
		list(12, 16, "rubble"), list(12, 15, "rubble"), list(22, 13, "rubble"), list(22, 12, "rubble"), list(24, 13, "rubble"), list(11, 14, "stones"),
		list(23, 14, "stones"), list(10, 15, "stones"), list(9, 17, "shaft"), list(21, 11, "shaft"), list(25, 17, "shaft"), list(12, 11, "shaft"),
		list(9, 12, "shaft"), list(21, 18, "shaft"), list(7, 20, "silt"), list(13, 19, "silt"), list(22, 20, "silt"), list(27, 9, "silt"),
		list(13, 10, "silt"), list(10, 9, "statue"), list(22, 9, "statue"), list(27, 16, "boat"), list(19, 13, "scoop"), list(15, 15, "scoop"),
		list(15, 9, "plinth"), list(19, 9, "plinth"), list(17, 3, "nymph"), list(17, 4, "altar"), list(17, 4, "offering"), list(15, 3, "lamp"),
		list(19, 3, "lamp"), list(13, 7, "lamp"), list(21, 7, "lamp"), list(13, 3, "votive"), list(21, 3, "jar"), list(21, 4, "jar"),
		list(13, 5, "jar"), list(21, 6, "jar"), list(13, 6, "jar_open"), list(13, 4, "jar_open"), list(21, 5, "jar_open"), list(15, 5, "fire"),
		list(19, 5, "fire"), list(16, 7, "inscription"), list(5, 24, "desk"), list(6, 24, "desk"), list(5, 25, "chair"), list(8, 25, "keeper"),
		list(10, 23, "sluice"), list(4, 23, "shelf"), list(5, 23, "shelf"), list(6, 25, "scrolls"), list(11, 26, "chest_tools"), list(4, 26, "bedroll"),
		list(11, 23, "lamp"), list(9, 26, "jar"), list(10, 26, "jar"), list(11, 25, "pipes"), list(4, 24, "ledger"), list(6, 23, "jar_open"),
		list(6, 26, "basket"), list(15, 26, "lamp"), list(19, 26, "lamp"), list(15, 22, "lamp"), list(19, 22, "lamp"), list(15, 24, "plinth"),
		list(19, 24, "plinth"), list(18, 25, "rubble"), list(16, 23, "shards"), list(22, 23, "jar"), list(23, 23, "jar"), list(24, 23, "jar"),
		list(22, 24, "jar"), list(22, 26, "jar"), list(23, 26, "jar"), list(28, 23, "jar"), list(29, 23, "jar"), list(30, 23, "jar"),
		list(30, 24, "jar"), list(22, 25, "jar_open"), list(24, 26, "jar_open"), list(30, 26, "jar_open"), list(28, 26, "jar_broken"), list(25, 23, "jar_broken"),
		list(29, 26, "crate"), list(30, 25, "chest_store"), list(25, 25, "cart"), list(27, 26, "sacks"), list(28, 24, "lead"), list(27, 24, "shards"),
		list(23, 24, "shards"), list(25, 2, "paychest"), list(26, 2, "paychest2"), list(30, 2, "arms"), list(28, 2, "standard"), list(28, 3, "paymaster"),
		list(27, 2, "lamp"), list(29, 2, "jar"), list(24, 2, "jar"), list(30, 3, "strongbox"),
	)

/datum/buried_plan/cistern/owner_name()
	return pick("Gaius Petronius", "Marcus Vibius Severus", "Titus Flavius Crispus", "Lucia Antonia", "Sextus Julius Aquila")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above, state afterwards.
/datum/buried_plan/cistern/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the cistern's furnishings.
/datum/buried_plan/cistern/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	var/stone = "#e8e0d0"
	return list(
		"column" = list(plain, "stone column", "A column taken from an older building and set under the vault. Its foot stands in the water.", 'icons/obj/structures.dmi', "marble_aztec_pillar", TRUE, "#d8d0c0", null),
		"column_fallen" = list(plain, "fallen column", "It has come down across its neighbours, and part of the vault with it.", 'icons/obj/structures.dmi', "debris2", TRUE, stone, null),
		"rubble" = list(plain, "rubble", "Broken stone, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, stone, null),
		"stones" = list(plain, "fallen stones", "Stones from the vault.", 'icons/obj/flora/rocks.dmi', "rock2", FALSE, "#c8c0b0", null),
		"shaft" = list(/obj/structure/buried_piece/trap/pit/drain, "dark patch", "The water is darker here than round it. Walk, don't run.", 'icons/effects/floodwater.dmi', "flood4", FALSE, null, null),
		"silt" = list(plain, "silt", "Fine silt that the water dropped over many years.", 'icons/effects/floodwater.dmi', "silt1", FALSE, null, null),
		"statue" = list(plain, "statue of an emperor", "A togaed man with one arm raised. His face has been chiselled off.", 'icons/obj/statue.dmi', "venus_bottom", TRUE, null, "venus_top"),
		"boat" = list(plain, "rotten punt", "A flat boat for tending the columns. A foot would go through it.", 'icons/obj/stone_age_storage.dmi', "log_chest", TRUE, null, null),
		"scoop" = list(plain, "old basket", "A basket for lifting silt.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"nymph" = list(plain, "statue of a nymph", "The spring's own nymph, pouring water from a shell.", 'icons/obj/statue.dmi', "venus_bottom", TRUE, null, "venus_top"),
		"altar" = list(plain, "marble altar", "Cut into the front: 'To the nymph of this water, from %OWNER%, who kept it.'", 'icons/obj/cross.dmi', "marble_altar", TRUE, null, null),
		"offering" = list(/obj/structure/buried_piece/find/raised, "silver pitcher", "It was poured out here on her feast day.", 'icons/obj/claystuff.dmi', "pitcher_silver", FALSE, null, null),
		"votive" = list(/obj/structure/buried_piece/find/chest, "offering box", "Coins thrown to the nymph were swept up and put in here.", 'icons/obj/holy_sites.dmi', "offering_box", TRUE, null, null),
		"fire" = list(/obj/structure/buried_piece/brazier, "fire bowl", "A stone bowl of old lamp oil.", 'icons/obj/holy_sites.dmi', "fire_altar", TRUE, null, null, "fire_altar_lit"),
		"inscription" = list(plain, "inscription", "Cut into the step: 'The keeper opens the drain from the office. The water falls, and the low door past the north-east columns can be walked.'", 'icons/obj/statue.dmi', "runestone_2", FALSE, "#f0ece0", null),
		"lamp" = list(/obj/structure/buried_piece/brazier/candles, "bronze lampstand", "A bronze stand with a lamp on top.", 'icons/obj/light_fixtures.dmi', "bronze_lampstand", TRUE, null, null, "bronze_lampstand_on"),
		"jar" = list(plain, "sealed jar", "A tall jar with a clay stopper. The oil in it has gone solid.", 'icons/obj/stone_age_storage.dmi', "storage_jar_full", TRUE, null, null),
		"jar_open" = list(plain, "storage jar", "A tall jar with a mouse nest in the bottom.", 'icons/obj/stone_age_storage.dmi', "storage_jar", TRUE, null, null),
		"jar_broken" = list(plain, "cracked jar", "It split when the water froze one winter.", 'icons/obj/stone_age_storage.dmi', "storage_jar_unfired", TRUE, null, null),
		"shards" = list(plain, "broken pots", "Pieces of red pottery.", 'icons/obj/claystuff.dmi', "clayshards", FALSE, null, null),
		"desk" = list(plain, "desk", "A plain desk, scratched with rows of tally marks.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"chair" = list(plain, "stool", "A wooden stool.", 'icons/obj/bed_chair.dmi', "stool_wood", FALSE, null, null),
		"keeper" = list(plain, "old bones", "The keeper. The roof came down across the only door.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"sluice" = list(/obj/structure/buried_piece/works, "bronze valve", "A bronze valve with a long handle, green with age. Pipes as wide as a man run from it into the wall.", 'icons/obj/mechanisms.dmi', "lever", TRUE, "#90c8a0", null, "lever_pulled"),
		"shelf" = list(plain, "shelf", "A shelf of wax tablets, all melted smooth.", 'icons/obj/structures.dmi', "shelfwood", TRUE, null, null),
		"scrolls" = list(plain, "spoiled scrolls", "Water rates, by the look of what is left.", 'icons/obj/library.dmi', "scrolls", FALSE, null, null),
		"ledger" = list(find, "sealed scroll case", "A bronze tube, soldered shut at both ends.", 'icons/obj/library.dmi', "scroll1", FALSE, null, null),
		"chest_tools" = list(/obj/structure/buried_piece/find/chest/wood, "plumber's chest", "A chest of lead and bronze fittings.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"bedroll" = list(plain, "bedroll", "Straw and a blanket, gone to dust.", 'icons/obj/stone_age_storage.dmi', "pit_lining", FALSE, null, null),
		"pipes" = list(plain, "lead pipes", "A stack of lead pipe, stamped with a legion's number.", 'icons/obj/sewers.dmi', "stone_drain12", TRUE, "#8890a0", null),
		"basket" = list(plain, "old basket", "A basket of dried beans.", 'icons/obj/stone_age_storage.dmi', "basket_full", FALSE, null, null),
		"plinth" = list(plain, "empty plinth", "A square block that a statue once stood on.", 'icons/obj/cross.dmi', "marble_altar", TRUE, null, null),
		"crate" = list(plain, "broken crate", "A smashed crate with straw in it.", 'icons/obj/storage.dmi', "wood_crate_opened", TRUE, null, null),
		"chest_store" = list(/obj/structure/buried_piece/find/chest, "store chest", "A chest marked with a wine merchant's brand.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"cart" = list(plain, "hand cart", "A cart for bringing jars down the ramp.", 'icons/obj/carts.dmi', "w_cart_c", TRUE, null, null),
		"sacks" = list(plain, "sacks", "Sacks of lime that have set hard as rock.", 'icons/obj/lode.dmi', "tailings_3", TRUE, null, null),
		"lead" = list(find, "lead ingots", "Four ingots of lead, stamped with an emperor's name.", 'icons/obj/lode.dmi', "silver_lode_2", FALSE, null, null),
		"paychest" = list(/obj/structure/buried_piece/find/chest, "pay chest", "An iron chest with three locks, all rusted through.", 'icons/obj/storage.dmi', "treasure_chest", TRUE, "#c0c0c8", null, "treasure_chest_opened"),
		"paychest2" = list(/obj/structure/buried_piece/find/chest, "pay chest", "An iron chest. The seal on it reads: 'For the men of the river forts.'", 'icons/obj/storage.dmi', "treasure_chest", TRUE, "#c0c0c8", null, "treasure_chest_opened"),
		"arms" = list(/obj/structure/buried_piece/find/chest/wood, "officer's chest", "A chest with a centurion's staff laid across the lid.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"standard" = list(find, "legion's standard", "The red cloth is still bright. They hid it down here so that it would not be taken.", 'icons/obj/weapons.dmi', "old_roman_standard", FALSE, null, null),
		"paymaster" = list(plain, "old bones", "A man in the scraps of a military belt. Three keys hang from it.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"strongbox" = list(/obj/structure/buried_piece/find/chest, "strongbox", "A small box with a heavy lid.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
	)

/datum/buried_plan/cistern/finds(key)
	switch (key)
		if ("offering")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/silver))
		if ("votive")
			return list(list(/obj/item/stack/money/coppercoin, rand(60, 120)), list(/obj/item/stack/money/silvercoin, rand(15, 30)), list(/obj/item/clothing/accessory/jewellery, "gold"))
		if ("ledger")
			return list(list("book", "engineer's scroll", "Latin", "Closely written, with drawings of pipes, arches and wheels."))
		if ("chest_tools")
			return list(list(/obj/item/stack/material/bronze, rand(8, 12)), list(/obj/item/stack/material/lead, rand(8, 12)))
		if ("chest_store")
			return list(list(/obj/item/stack/material/silver, rand(4, 8)), list(/obj/item/stack/material/copper, rand(8, 12)))
		if ("lead")
			return list(list(/obj/item/stack/material/lead, rand(16, 24)))
		if ("paychest")
			return list(list(/obj/item/stack/money/silvercoin, rand(120, 180)))
		if ("paychest2")
			return list(list(/obj/item/stack/money/goldcoin, rand(20, 35)), list(/obj/item/stack/money/silvercoin, rand(40, 80)))
		if ("arms")
			return list(list(/obj/item/weapon/material/sword/gladius), list(/obj/item/clothing/head/helmet/roman_centurion))
		if ("standard")
			return list(list(/obj/item/weapon/material/roman_standard))
		if ("strongbox")
			return list(list(/obj/item/stack/material/gold, rand(4, 7)), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(1, 3)))
	return list()
