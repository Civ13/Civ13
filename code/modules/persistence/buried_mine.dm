// A buried site (buried_sites.dm): a silver mine that was shut after a roof fall.
//
// One main road with rails runs in from the adit. West are the crib room and a
// fan chamber; east the tool store, and past it a level that has flooded to the
// roof, with the last silver face on its far side. The west heading is full of
// firedamp, which any open flame sets off: the hand fan clears it. The drain valve
// at its end empties the flooded level. North, behind the fall, is the lost shift
// with the mine's pay chest, in air no one can breathe until the fan has run.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/mine
	id = "mine"
	name = "old mine"
	map_note = "The note beside it reads: the lost shift's mine, shut after the fall and never opened again. Bring a safety lamp if you can, a light if you can't, and a pickaxe."
	entry_x = 18
	entry_y = 34
	steps_name = "mine mouth"
	steps_desc = "A hole with sagging timbers, going down into the hill."
	steps_state = "wood_stairs"
	steps_leave = "You climb out of the mine mouth into the open."
	wall_state = "new_stonebrick"
	wall_name = "rough rock"
	wall_desc = "Rock, cut by pick and powder."
	clue = "chest_stope"
	records = list("prop" = "engineering", "fan" = "engineering", "lode" = "natural_science", "lode_gold" = "natural_science", "gauge" = "mathematics", "tally" = "mathematics", "miner_burnt" = "medicine", "dead_bird" = "natural_science")
	rubble_tint = "#a89888"
	climates = list("temperate", "taiga", "tundra", "semiarid", "jungle", "savanna")
	owner_marks = FALSE
	min_age = 4
	age_word = "old"
	rows = list(
		"......................................",
		"......................................",
		"......................................",
		"...............kkkkkkk................",
		".............kkkkkkkkkk...............",
		".............kkkkkkkkkk...............",
		".............kkkkkkkkkk...............",
		"......ff.....kkkkkkkkkk.......sss.....",
		".....ffff.....kkkkkkkk.......sssss....",
		"....ffffff.......RRR.........ssssss...",
		"....fffffff......RRR........sssssss...",
		"...ffffffff......ddd........ssssssss..",
		"...fffffff.......dddd......sssssssss..",
		"....ffffff.......ddd........ssssssss..",
		"....fffffffff...dddd.........sssssss..",
		".....ffffffffffffdddd.......sssssss...",
		".........ffffffffddd..WWWW..sssssss...",
		".................dddWWWWWWWssssssss...",
		"...........dddddddddWWWWWWWsssssss....",
		"...........ddd..dddd....WWW...........",
		"...........ddd...ddd........dd........",
		".................dddd....dddddd.......",
		".................ddd.....ddddddd......",
		"......dddddd.....ddd.....dddddddd.....",
		".....ddddddd.....dddddddddddddddd.....",
		"....dddddddd....dddd.....dddddddd.....",
		"....dddddddddddddddd.....ddddddd......",
		".....ddddddd.....ddd......dddddd......",
		"......dddddd.....dddd.................",
		"........dd.......ddd..................",
		".................ddd..................",
		"................dddd..................",
		".................ddd..................",
		".................ddd..................",
		"......................................",
		"......................................",
	)
	floors = list(
		"d" = list("gravel_dust", "trodden floor", "Rock dust, packed hard by boots."),
		"f" = list("gravel_dust", "heading floor", "Coal dust and chips of rock."),
		"R" = list("gravel_dust", "trodden floor", "Rock dust under a scatter of broken roof."),
		"k" = list("dirt", "rough floor", "Bare rock and dirt."),
		"W" = list("dark_dirt", "flooded level", "Mud over an old track."),
		"s" = list("gravel_dust", "working floor", "Broken rock from the silver face."),
	)
	blocks = list(
		"R" = /obj/structure/rock_face/buried/blocked,
	)
	rough = list("d", "f", "R", "k", "W", "s")
	water = list("W" = 1)
	water_desc = "Brown water, up to the roof of the level."
	bad_air = list("f" = "firedamp", "k" = "blackdamp", "R" = "blackdamp")
	works = list(
		"fan" = list(10, "The fan groans, turns, and starts to pull. A slow wind moves through the galleries.", "f", "k", "R"),
		"pump" = list(6, "The pipe gurgles, and the flooded level starts to drain.", "W"),
	)
	things = list(
		list(18, 12, "rail"), list(18, 13, "rail"), list(18, 14, "rail"), list(18, 15, "rail"), list(18, 16, "rail"), list(18, 17, "rail"),
		list(18, 18, "rail"), list(18, 19, "rail"), list(18, 21, "rail"), list(18, 22, "rail"), list(18, 23, "rail"), list(18, 24, "rail"),
		list(18, 25, "rail"), list(18, 26, "rail"), list(18, 27, "rail"), list(18, 28, "rail"), list(18, 29, "rail"), list(18, 30, "rail"),
		list(18, 31, "rail"), list(18, 32, "rail"), list(18, 11, "rail_end"), list(17, 32, "prop"), list(19, 31, "prop"), list(17, 28, "prop"),
		list(19, 29, "prop"), list(17, 25, "prop"), list(19, 22, "prop"), list(17, 22, "prop"), list(19, 19, "prop"), list(17, 13, "prop"),
		list(19, 13, "prop"), list(16, 31, "lamp"), list(20, 28, "lamp"), list(20, 21, "lamp"), list(16, 19, "lamp"), list(20, 12, "lamp"),
		list(18, 20, "car"), list(19, 26, "stones"), list(17, 20, "stones"), list(19, 15, "stones"), list(17, 30, "rubble"), list(19, 11, "rubble"),
		list(20, 15, "board"), list(8, 25, "table"), list(9, 25, "table"), list(8, 26, "stool"), list(10, 25, "stool"), list(7, 25, "stool"),
		list(11, 23, "tally"), list(6, 23, "stove"), list(5, 24, "bunk"), list(5, 27, "bunk"), list(9, 23, "coats"), list(10, 23, "crib_lamp"),
		list(10, 28, "crib_chest"), list(9, 29, "miner"), list(7, 28, "basket"), list(11, 28, "barrel"), list(6, 28, "bedroll"), list(11, 25, "canary"),
		list(4, 26, "mugs"), list(26, 21, "rack"), list(27, 21, "rack"), list(30, 21, "tool_chest"), list(25, 21, "lamp_chest"), list(31, 26, "powder"),
		list(31, 27, "powder"), list(30, 27, "powder"), list(29, 26, "powder_sign"), list(28, 27, "fuse"), list(25, 26, "barrel"), list(26, 27, "barrel"),
		list(28, 23, "anvil"), list(28, 20, "forge"), list(29, 20, "coalheap"), list(32, 24, "car_loaded"), list(32, 23, "ore"), list(31, 23, "ore"),
		list(26, 25, "timber"), list(27, 25, "timber"), list(25, 25, "lamp"), list(12, 19, "fan"), list(11, 19, "fan_note"), list(11, 18, "crib_lamp"),
		list(11, 20, "barrel"), list(13, 18, "duct"), list(12, 14, "prop"), list(10, 14, "prop"), list(8, 10, "prop"), list(5, 13, "prop"),
		list(8, 13, "prop"), list(11, 15, "dead_bird"), list(6, 7, "ore"), list(4, 10, "ore"), list(4, 13, "ore"), list(7, 12, "car"),
		list(3, 11, "pump"), list(6, 13, "miner_burnt"), list(9, 14, "coalheap"), list(5, 9, "coalheap"), list(10, 11, "coalheap"), list(6, 10, "picks"),
		list(8, 15, "stones"), list(7, 9, "stones"), list(4, 14, "barrel"), list(20, 18, "gauge"), list(23, 16, "prop"), list(25, 19, "prop"),
		list(30, 7, "lode"), list(31, 7, "lode"), list(32, 7, "lode"), list(33, 8, "lode"), list(35, 12, "lode"), list(35, 13, "lode"),
		list(34, 17, "lode"), list(35, 11, "lode_gold"), list(33, 18, "lode_gold"), list(28, 10, "ladder"), list(30, 10, "prop"), list(32, 13, "prop"),
		list(30, 16, "prop"), list(29, 17, "car_loaded"), list(34, 9, "chest_stope"), list(33, 15, "miner_stope"), list(32, 9, "picks"), list(34, 14, "picks"),
		list(28, 11, "tailings"), list(29, 13, "tailings"), list(31, 18, "tailings"), list(30, 18, "tailings"), list(29, 9, "crib_lamp"), list(34, 16, "barrel"),
		list(31, 11, "stones"), list(33, 12, "stones"), list(29, 11, "timber"), list(15, 4, "paychest"), list(17, 5, "letters"), list(16, 6, "lost"),
		list(18, 6, "lost"), list(20, 5, "lost"), list(19, 4, "lost"), list(17, 3, "foreman"), list(18, 5, "lamp_burnt"), list(21, 4, "barrel"),
		list(14, 7, "timber"), list(15, 7, "timber"), list(20, 7, "table"), list(21, 6, "foreman_book"), list(18, 8, "rubble"), list(20, 8, "rubble"),
		list(14, 5, "canary"), list(16, 7, "picks"), list(21, 7, "watch"),
	)

/datum/buried_plan/mine/owner_name()
	return pick("Tom Pascoe", "Jory Trembath", "Will Hocking", "Davy Penrose", "Harry Uren")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above, state afterwards.
/datum/buried_plan/mine/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the old mine's furnishings.
/datum/buried_plan/mine/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	var/stone = "#a89888"
	return list(
		"rail" = list(plain, "rails", "Iron rails on oak sleepers.", 'icons/obj/vehicles/trains.dmi', "rails", FALSE, null, null),
		"rail_end" = list(plain, "end of the rails", "The rails stop here, twisted by the fall.", 'icons/obj/vehicles/trains.dmi', "rails_end", FALSE, null, null),
		"prop" = list(plain, "pit prop", "A pine trunk wedged under the roof. It has bowed, but it holds.", 'icons/obj/structures.dmi', "nordic_pillar", TRUE, "#ffd8a8", null),
		"lamp" = list(/obj/structure/buried_piece/brazier/candles, "wall lamp", "An oil lamp on a nail.", 'icons/obj/light_fixtures.dmi', "wall_oil_lamp", FALSE, null, null, "wall_oil_lamp_on"),
		"crib_lamp" = list(/obj/structure/buried_piece/brazier/candles, "oil lamp", "A brass lamp with some oil left.", 'icons/obj/light_fixtures.dmi', "kerosene_table_lamp", FALSE, null, null, "kerosene_table_lamp_on"),
		"lamp_burnt" = list(plain, "empty lamp", "They burned it down to the last drop.", 'icons/obj/light_fixtures.dmi', "kerosene_table_lamp", FALSE, null, null),
		"car" = list(plain, "mine car", "An empty car, rusted to the rails.", 'icons/obj/vehicles/trains.dmi', "miningcaropen", TRUE, null, null),
		"car_loaded" = list(plain, "loaded mine car", "It was never pushed out.", 'icons/obj/vehicles/trains.dmi', "miningcar", TRUE, null, null),
		"stones" = list(plain, "fallen stones", "Stones from the roof.", 'icons/obj/flora/rocks.dmi', "rock2", FALSE, stone, null),
		"rubble" = list(plain, "rubble", "Broken rock, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, stone, null),
		"board" = list(plain, "painted board", "The board reads: 'WEST HEADING. NO NAKED LIGHTS. Turn the fan before every shift.'", 'icons/obj/structures.dmi', "torch_stand", TRUE, null, null),
		"table" = list(plain, "table", "A table with cards laid out for four.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"stool" = list(plain, "stool", "A wooden stool.", 'icons/obj/bed_chair.dmi', "stool_wood", FALSE, null, null),
		"tally" = list(plain, "tally rack", "Numbered brass tags on hooks, one for each man underground. Eight are missing.", 'icons/obj/storage_racks.dmi', "tool_rack", TRUE, null, null),
		"stove" = list(plain, "stove", "An iron stove with a kettle on it.", 'icons/obj/kitchen.dmi', "potbelly_stove", TRUE, null, null),
		"bunk" = list(plain, "bunk", "A plank bunk with a rotten blanket.", 'icons/obj/bed_chair.dmi', "fieldbed", TRUE, "#c0a888", null),
		"coats" = list(plain, "coat stand", "Coats stiff with dirt.", 'icons/obj/storage_racks.dmi', "coat_stand", TRUE, null, null),
		"crib_chest" = list(/obj/structure/buried_piece/find/chest, "miner's box", "The lid has a name burned into it: %OWNER%.", 'icons/obj/storage.dmi', "footlocker", TRUE, "#c8a078", null, "footlockeropen"),
		"miner" = list(plain, "old bones", "A miner, face down, with a shovel under him.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"miner_burnt" = list(plain, "burned bones", "The bones are black on one side. An open lamp lies next to them.", 'icons/effects/blood.dmi', "remains", FALSE, "#807060", null),
		"miner_stope" = list(plain, "old bones", "A miner at the rock face, cut off when the water rose.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"basket" = list(plain, "old basket", "A dinner basket.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"barrel" = list(plain, "barrel", "An empty barrel.", 'icons/obj/barrel.dmi', "barrel_wood", TRUE, null, null),
		"bedroll" = list(plain, "bedroll", "Straw and sacking.", 'icons/obj/stone_age_storage.dmi', "pit_lining", FALSE, null, null),
		"canary" = list(plain, "bird cage", "The bird is a few feathers on the floor of the cage.", 'icons/obj/mine_safety.dmi', "canary_cage_down", FALSE, null, null),
		"dead_bird" = list(plain, "bird cage", "The bird lies on its back. The bad air reached it first.", 'icons/obj/mine_safety.dmi', "canary_cage_down", FALSE, null, null),
		"mugs" = list(plain, "tin plates", "A stack of tin plates.", 'icons/obj/kitchen.dmi', "plate_dirty", FALSE, null, null),
		"rack" = list(plain, "tool rack", "Drills and hammers, rusted into one lump.", 'icons/obj/storage_racks.dmi', "tool_rack", TRUE, null, null),
		"tool_chest" = list(/obj/structure/buried_piece/find/chest/wood, "tool chest", "It was kept greased, and the lid still lifts.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"lamp_chest" = list(/obj/structure/buried_piece/find/chest, "lamp locker", "A locker for the safety lamps.", 'icons/obj/storage.dmi', "footlocker", TRUE, null, null, "footlockeropen"),
		"powder" = list(plain, "powder keg", "The powder has caked into a grey brick.", 'icons/obj/barrel.dmi', "barrel_wood_gunpowder", TRUE, null, null),
		"powder_sign" = list(plain, "painted board", "The board reads: 'POWDER. Boots off.'", 'icons/obj/structures.dmi', "torch_stand", TRUE, null, null),
		"fuse" = list(plain, "coil of fuse", "A coil of tarred fuse, too damp to burn.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"anvil" = list(plain, "anvil block", "A block for sharpening drills.", 'icons/obj/cross.dmi', "iron_altar", TRUE, null, null),
		"forge" = list(plain, "small forge", "A forge for the drill sharpener.", 'icons/obj/kitchen.dmi', "woodstove", TRUE, null, null),
		"coalheap" = list(plain, "heap of coal", "A heap of dull coal.", 'icons/obj/mining.dmi', "ore_coal_4", FALSE, null, null),
		"ore" = list(plain, "waste rock", "Rock with nothing in it.", 'icons/obj/lode.dmi', "tailings_3", TRUE, stone, null),
		"tailings" = list(plain, "broken rock", "Rock blasted off the face and never cleared.", 'icons/obj/lode.dmi', "tailings_2", FALSE, stone, null),
		"timber" = list(plain, "stacked timber", "Props cut to length and never set.", 'icons/obj/stone_age_storage.dmi', "pit_lining", TRUE, "#d0a878", null),
		"fan" = list(/obj/structure/buried_piece/works, "mine fan", "A big hand-cranked fan in a timber housing. Canvas ducts run from it to the west heading and up over the fall.", 'icons/obj/mine_safety.dmi', "mine_fan", TRUE, null, null),
		"fan_note" = list(plain, "painted board", "The board reads: 'Two hundred turns clears the west heading.'", 'icons/obj/structures.dmi', "torch_stand", TRUE, null, null),
		"duct" = list(plain, "canvas duct", "A canvas pipe, patched with tar.", 'icons/obj/stone_age_storage.dmi', "pit_lining", FALSE, "#b0a890", null),
		"pump" = list(/obj/structure/buried_piece/works, "drain valve", "A valve on the old drainage pipe. Chalked beside it: 'East level.'", 'icons/obj/mechanisms.dmi', "lever", TRUE, null, null, "lever_pulled"),
		"picks" = list(plain, "rusted pick", "The point has rusted to a stub.", 'icons/obj/items.dmi', "spickaxe", FALSE, "#b08060", null),
		"gauge" = list(plain, "depth board", "A board marked in feet. The water stands at the top of it.", 'icons/obj/structures.dmi', "torch_stand", TRUE, null, null),
		"lode" = list(find, "silver ore", "A lump of silver ore, broken off the face and left.", 'icons/obj/lode.dmi', "silver_lode_3", FALSE, null, null),
		"lode_gold" = list(find, "gold quartz", "White quartz with a thread of gold through it.", 'icons/obj/lode.dmi', "gold_quartz_2", FALSE, null, null),
		"ladder" = list(plain, "broken ladder", "It goes up into a shaft that has fallen in.", 'icons/obj/stairs.dmi', "metal_ladder", FALSE, null, null),
		"chest_stope" = list(/obj/structure/buried_piece/find/chest/wood, "locked box", "Someone kept the best pieces back for himself.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"paychest" = list(/obj/structure/buried_piece/find/chest, "pay chest", "The mine's pay chest. It came down for pay day and never went up.", 'icons/obj/storage.dmi', "treasure_chest", TRUE, "#a0a0a8", null, "treasure_chest_opened"),
		"letters" = list(plain, "last letters", "Written in pencil: 'We can hear you digging. The air is going. Tell Mary the money is in the tin. We are not afraid now. Five of us.'", 'icons/obj/bureaucracy.dmi', "paper_words", FALSE, null, null),
		"lost" = list(plain, "old bones", "One of the lost shift. He was sitting up against the next man.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"foreman" = list(plain, "old bones", "The foreman, with a whistle in his hand.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"foreman_book" = list(find, "oilcloth packet", "A book wrapped in oilcloth.", 'icons/obj/library.dmi', "book10", FALSE, null, null),
		"watch" = list(find, "brass tin", "A tobacco tin with something heavier than tobacco in it.", 'icons/obj/storage.dmi', "lockbox", FALSE, "#d8b070", null),
	)

/datum/buried_plan/mine/finds(key)
	switch (key)
		if ("crib_chest")
			return list(list(/obj/item/stack/money/silvercoin, rand(10, 25)), list(/obj/item/stack/material/leather, rand(3, 6)))
		if ("tool_chest")
			return list(list(/obj/item/weapon/material/pickaxe/steel), list(/obj/item/stack/material/steel, rand(8, 12)))
		if ("lamp_chest")
			return list(list(/obj/item/flashlight/lantern/safety), list(/obj/item/flashlight/lantern/safety))
		if ("lode")
			return list(list(/obj/item/stack/ore/silver_lode, rand(3, 6)))
		if ("lode_gold")
			return list(list(/obj/item/stack/ore/gold_quartz, rand(3, 5)))
		if ("chest_stope")
			return list(list(/obj/item/stack/ore/gold_quartz, rand(6, 10)), list(/obj/item/stack/material/silver, rand(4, 7)), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(1, 2)))
		if ("paychest")
			return list(list(/obj/item/stack/money/silvercoin, rand(120, 200)), list(/obj/item/stack/money/goldcoin, rand(10, 20)))
		if ("foreman_book")
			return list(list("book", "foreman's book", "English", "Notes on rock, timber and water, in a square hand."))
		if ("watch")
			return list(list(/obj/item/clothing/gloves/watch/goldwatch))
	return list()
