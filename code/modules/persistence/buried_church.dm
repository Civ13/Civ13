// A buried site (buried_sites.dm): the crypt of a lost abbey church.
//
// The way in comes down where the church stood, through a fallen stair, into a
// crypt of three aisles with burial niches and a bone house. A winch by the east
// door raises a portcullis on a cistern the monks flooded to the ceiling, and the
// treasury lies on its far side. The wheel that drains it is in a book room they
// walled up beside the altar; the walling shows to anyone who looks. A strong
// swimmer can also go straight across, and a pump or a bucket empties it slowly.
//
// The dangers are the water, the dark and the cold.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/church
	id = "church"
	name = "church crypt"
	map_note = "The note beside it reads: the church is gone, but its crypt is whole under the grass, and the monks flooded the way to the treasury. Bring a light and a pickaxe."
	entry_x = 17
	entry_y = 29
	steps_name = "fallen stair"
	steps_desc = "A stone stair, half buried. The church it led up to is gone."
	steps_state = "rampdark"
	steps_leave = "You climb the broken stair back into the open."
	wall_state = "new_stonebrick"
	wall_name = "stone wall"
	wall_desc = "Grey blocks, dressed by a mason who knew his trade. Water beads on them."
	clue = "book_chest"
	records = list("pillar" = "engineering", "winch" = "engineering", "sluice" = "engineering", "bone_shelf" = "medicine", "monk" = "medicine", "bookcase" = "mathematics", "templar" = "military", "tomb_knight" = "military")
	rubble_tint = "#a8a8a8"
	climates = list("temperate", "taiga")
	owner_marks = FALSE
	min_age = 3
	age_word = "old"
	rows = list(
		"...................................",
		"...................................",
		"...................................",
		"........................bbbbbbb....",
		"........................bBBBBBb....",
		"...............nnnnn....bBBBBBb....",
		"..............nnaaann...bBBBBBb....",
		"..............nnaaannDbbbbbbbbb....",
		"..............nnaaann..............",
		"............nnnncccnnnn............",
		"...........nnnnncccnnnn.kkkk.......",
		"............nnnncccnnnnkkkkk.......",
		"...........nnnnncccnnnn.kkkk.......",
		"............nnnncccnnnn...k........",
		"...........nnnnncccnnnn.ooooooooo..",
		"............nnnncccnnnn.WWWWWWWWW..",
		"...........nnnnncccnnnn.WWWWWWWWW..",
		"............nnnncccnnnn.WWWWWWWWW..",
		"...........nnnnncccnnnn.WWWWWWWWW..",
		"...kkkkkk...nnnncccnnnn.WWWWWWWWW..",
		"...kkkkkk..nnnnncccnnnn.WWWWWWWWW..",
		"...kkkkkk...nnnncccnnnn.ooooooooo..",
		"...kkkkkkkkknnnncccnnnn......k.....",
		"...kkkkkk.......ccc..........k.....",
		"...kkkkkk.......kkk.......ttttttt..",
		"...kkkkkk.......kkk.......ttaaatt..",
		"................RRR.......ttaaatt..",
		"................kkk.......ttaaatt..",
		"................kkk.......ttttttt..",
		"...................................",
		"...................................",
	)
	floors = list(
		"k" = list("cobble_horizontal_dark", "cobbled floor", "Rounded stones set in earth, slick with damp."),
		"R" = list("cobble_horizontal_dark", "cobbled floor", "Rounded stones under a litter of broken vaulting."),
		"n" = list("slatefloor", "slate floor", "Slabs of slate. Some have a cross cut in the corner, and hollows ring under them."),
		"c" = list("stone_bricks", "stone floor", "The middle aisle, worn into a shallow groove by feet."),
		"a" = list("decorative_stone_slab", "patterned floor", "Squares of dark and pale stone."),
		"D" = list("slatefloor", "slate floor", "Broken mortar and small stones."),
		"b" = list("slatefloor", "slate floor", "Slate, thick with dust and mouse droppings."),
		"B" = list("wooden_floor_s1", "boarded floor", "Boards laid over the slate to keep a writer's feet warm."),
		"o" = list("stone_old", "mossy ledge", "A ledge at the edge of the cistern, green with slime."),
		"W" = list("stone_old2", "cistern floor", "The bottom of the cistern, deep in silt."),
		"t" = list("stone_bricks", "stone floor", "Close-set stone, dry and clean."),
	)
	blocks = list(
		"R" = /obj/structure/rock_face/buried/blocked,
		"D" = /obj/structure/rock_face/buried/blocked/walled_up,
	)
	rough = list()
	water = list("W" = 1)
	water_desc = "Black, icy water, up to the ceiling. It can be pumped or bailed out, but there is a great deal of it."
	works = list(
		"winch" = list(5, "The chain runs, and the portcullis rises into the roof.", "gate"),
		"sluice" = list(8, "Something heavy shifts under the floor, and water roars away into the dark.", "W"),
	)
	things = list(
		list(17, 6, "altar"), list(15, 5, "angel"), list(19, 5, "angel"), list(17, 5, "cross"), list(15, 8, "candles"), list(19, 8, "candles"),
		list(16, 5, "candles"), list(18, 5, "candles_burnt"), list(14, 9, "pillar"), list(14, 12, "pillar"), list(14, 15, "pillar"), list(14, 18, "pillar"),
		list(14, 21, "pillar"), list(20, 9, "pillar"), list(20, 12, "pillar"), list(20, 15, "pillar"), list(20, 18, "pillar_fallen"), list(20, 21, "pillar_fallen"),
		list(21, 18, "rubble"), list(22, 20, "rubble"), list(21, 21, "rubble"), list(22, 21, "rubble_big"), list(22, 22, "rubble_big"), list(21, 22, "rubble_big"),
		list(19, 19, "stones"), list(18, 21, "stones"), list(19, 22, "stones"), list(17, 11, "tomb_knight"), list(17, 14, "tomb_open"), list(17, 17, "tomb_lady"),
		list(11, 10, "niche"), list(11, 12, "niche"), list(11, 14, "niche"), list(11, 18, "niche"), list(11, 20, "niche"), list(11, 16, "niche_open"),
		list(12, 16, "bones"), list(12, 13, "knight"), list(12, 19, "knight"), list(22, 9, "templar"), list(12, 9, "templar"), list(22, 16, "candles"),
		list(22, 13, "candles_burnt"), list(12, 21, "candles_burnt"), list(21, 11, "winch_note"), list(13, 15, "ledger_stone"), list(13, 11, "ledger_stone"), list(13, 18, "ledger_stone"),
		list(21, 14, "ledger_stone"), list(21, 17, "ledger_stone"), list(15, 20, "ledger_stone"), list(19, 13, "ledger_stone"), list(15, 13, "ledger_stone"), list(18, 20, "puddle"),
		list(13, 20, "puddle"), list(20, 13, "puddle"), list(15, 17, "puddle"), list(18, 14, "puddle"), list(17, 24, "puddle"), list(22, 18, "puddle"),
		list(14, 8, "puddle"), list(14, 6, "banner"), list(20, 6, "banner"), list(21, 15, "font"), list(3, 19, "bone_shelf"), list(4, 19, "bone_shelf"),
		list(5, 19, "bone_shelf"), list(6, 19, "bone_shelf"), list(7, 19, "bone_shelf"), list(8, 19, "bone_shelf"), list(3, 21, "coffin"), list(3, 23, "coffin"),
		list(3, 25, "coffin"), list(5, 25, "coffin"), list(8, 25, "coffin"), list(5, 22, "bones"), list(7, 23, "bones"), list(7, 21, "bones"),
		list(6, 24, "monk"), list(8, 20, "pillar"), list(8, 24, "pillar"), list(5, 21, "wood_altar"), list(7, 20, "candles"), list(8, 23, "shovel"),
		list(24, 3, "bookcase"), list(25, 3, "bookcase"), list(27, 3, "bookcase"), list(28, 3, "bookcase"), list(30, 3, "bookcase"), list(26, 3, "bookcase_half"),
		list(29, 3, "bookcase_half"), list(30, 4, "bookcase_half"), list(30, 5, "bookcase_half"), list(26, 5, "desk"), list(28, 5, "desk"), list(26, 6, "chair"),
		list(28, 6, "chair"), list(24, 5, "book_desk"), list(25, 7, "keeper"), list(30, 7, "book_chest"), list(27, 4, "sluice"), list(24, 6, "candles"),
		list(30, 6, "scrolls"), list(29, 7, "scrolls"), list(25, 10, "winch"), list(24, 10, "rope"), list(27, 12, "rope"), list(26, 13, "gate"),
		list(27, 10, "barrel"), list(26, 16, "pillar"), list(29, 16, "pillar"), list(32, 16, "pillar"), list(26, 19, "pillar"), list(32, 19, "pillar"),
		list(24, 14, "basket"), list(32, 14, "buckets"), list(24, 20, "rubble"), list(28, 18, "coffer"), list(29, 28, "altar_marble"), list(29, 28, "cup"),
		list(28, 28, "candelabrum"), list(30, 28, "candelabrum"), list(26, 24, "chest_silver"), list(27, 24, "chest_empty"), list(32, 24, "chest_coin"), list(31, 24, "chest_vest"),
		list(26, 28, "knight"), list(32, 28, "knight"), list(26, 26, "shelf"), list(32, 26, "shelf"), list(32, 27, "shelf_cups"), list(26, 27, "relics"),
	)

/datum/buried_plan/church/owner_name()
	return pick("Sir Hugh of the Marsh", "Sir Aymer the Tall", "Sir Wystan of the Ford", "Sir Roland Greyhand", "Sir Odo of the Two Bridges")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above, state afterwards.
/datum/buried_plan/church/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the church crypt's furnishings.
/datum/buried_plan/church/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	return list(
		"altar" = list(plain, "stone altar", "The altar cloth has rotted to a stain on the stone.", 'icons/obj/cross.dmi', "stone_altar", TRUE, null, null),
		"altar_marble" = list(plain, "marble altar", "White marble. The monks carried it down here in one piece.", 'icons/obj/cross.dmi', "marble_altar", TRUE, null, null),
		"wood_altar" = list(plain, "bier", "A stand for the dead to rest on before their bones were sorted.", 'icons/obj/cross.dmi', "wood_altar", TRUE, null, null),
		"angel" = list(plain, "stone angel", "An angel with folded wings. Water has run down its face for so long that the features are gone.", 'icons/obj/statue.dmi', "angel", TRUE, null, null),
		"cross" = list(plain, "stone cross", "A tall carved cross.", 'icons/obj/statue.dmi', "crucero_bottom", TRUE, null, "crucero_top"),
		"knight" = list(plain, "statue of a knight", "A knight in stone, both hands on his sword.", 'icons/obj/statue.dmi', "knight_statue", TRUE, null, null),
		"templar" = list(plain, "statue of a knight", "A knight with a cross on his chest.", 'icons/obj/statue.dmi', "templar_statue", TRUE, null, null),
		"pillar" = list(plain, "stone pillar", "One of the pillars that carried the church floor.", 'icons/obj/structures.dmi', "concrete_pillar", TRUE, null, null),
		"pillar_fallen" = list(plain, "fallen pillar", "It broke when the church above came down.", 'icons/obj/structures.dmi', "debris2", TRUE, null, null),
		"rubble" = list(plain, "rubble", "Broken stone, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, null, null),
		"rubble_big" = list(plain, "fallen vault", "Part of the church floor, with a few of its tiles still in place.", 'icons/obj/structures.dmi', "debris1", TRUE, null, null),
		"stones" = list(plain, "fallen stones", "Stones from the vault.", 'icons/obj/flora/rocks.dmi', "rock2", FALSE, "#a0a0a0", null),
		"candles" = list(/obj/structure/buried_piece/brazier/candles, "candle stand", "An iron stand of half-burned candles.", 'icons/obj/light_fixtures.dmi', "pricket_stand", TRUE, null, null, "pricket_stand_on"),
		"candles_burnt" = list(plain, "candle stand", "The candles burned out long ago.", 'icons/obj/light_fixtures.dmi', "pricket_stand_empty", TRUE, null, null),
		"candelabrum" = list(/obj/structure/buried_piece/brazier/candles, "gilded candelabrum", "Seven branches, with good wax in every one. It is bolted to the floor.", 'icons/obj/light_fixtures.dmi', "floor_candelabrum", TRUE, null, null, "floor_candelabrum_on"),
		"tomb_knight" = list(/obj/structure/buried_piece/find/coffin, "knight's tomb", "The lid shows a knight lying with his sword. The name cut round the edge is %OWNER%.", 'icons/obj/closet.dmi', "sealed_coffin", TRUE, null, null, "sealed_coffin_open"),
		"tomb_lady" = list(/obj/structure/buried_piece/find/coffin, "lady's tomb", "The lid shows a lady with a small dog at her feet.", 'icons/obj/closet.dmi', "sealed_coffin", TRUE, null, null, "sealed_coffin_open"),
		"tomb_open" = list(plain, "open tomb", "The lid is pushed aside and the tomb is empty.", 'icons/obj/closet.dmi', "sealed_coffin_open", TRUE, null, null),
		"niche" = list(plain, "burial niche", "A stone coffin slid into the wall. A mason's mark and a year are all that is cut on it.", 'icons/obj/closet.dmi', "sealed_coffin", TRUE, null, null),
		"niche_open" = list(plain, "open burial niche", "The lid is cracked across. The bones have been pulled out onto the floor.", 'icons/obj/closet.dmi', "sealed_coffin_open", TRUE, null, null),
		"bones" = list(plain, "old bones", "Bones, brown with age.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"bone_shelf" = list(plain, "shelf of bones", "Skulls in one row and long bones in the next, as the monks stacked them when the churchyard was full.", 'icons/obj/structures.dmi', "shelfwood", TRUE, "#d8d2c0", null),
		"coffin" = list(plain, "plain coffin", "An empty coffin, used again for each burial.", 'icons/obj/closet.dmi', "coffin_blank", TRUE, null, null),
		"ledger_stone" = list(plain, "grave slab", "A flat stone set in the floor. The name has been walked away.", 'icons/turf/floors.dmi', "marble", FALSE, "#6e6e6e", null),
		"puddle" = list(plain, "puddle", "Water that has come through the vault.", 'icons/effects/floodwater.dmi', "silt2", FALSE, "#8090a0", null),
		"banner" = list(plain, "rotten banner", "A procession banner, with only the gold thread left.", 'icons/obj/cross.dmi', "wall_banner", FALSE, "#b0a080", null),
		"font" = list(plain, "stone font", "A font, big enough to dip a child in.", 'icons/obj/fountain.dmi', "fountain", TRUE, null, null),
		"monk" = list(plain, "monk's bones", "A monk in the rags of a habit. A wax tablet lies by the hand: 'They are at the gate. I have walled Brother Aldwin's book room, to the right of the high altar. Its wheel lets the water out. God forgive me, he would not leave his books.'", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"shovel" = list(plain, "rusted shovel", "A gravedigger's shovel, rusted through.", 'icons/obj/items.dmi', "spade", FALSE, "#b08060", null),
		"bookcase" = list(plain, "bookcase", "The bindings have swollen together into one block.", 'icons/obj/library.dmi', "books-5", TRUE, null, null),
		"bookcase_half" = list(plain, "bookcase", "Damp has turned the pages to pulp.", 'icons/obj/library.dmi', "books-3", TRUE, null, null),
		"desk" = list(plain, "writing desk", "A desk with an ink stain the shape of a hand.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"chair" = list(plain, "chair", "A plain wooden chair.", 'icons/obj/bed_chair.dmi', "wooden_chair", FALSE, null, null),
		"book_desk" = list(find, "book on the floor", "A thick book wrapped in waxed linen. The damp has not reached it.", 'icons/obj/library.dmi', "book11", FALSE, null, null),
		"book_chest" = list(/obj/structure/buried_piece/find/chest, "book chest", "An iron-bound chest, dry inside.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"scrolls" = list(plain, "spoiled scrolls", "Scrolls the mice have been at.", 'icons/obj/library.dmi', "scrolls", FALSE, null, null),
		"keeper" = list(plain, "monk's bones", "Brother Aldwin, sitting against the wall with an empty lamp in his lap.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"sluice" = list(/obj/structure/buried_piece/works, "iron wheel", "A wheel on an iron rod that goes down through the floor. Water can be heard moving under it.", 'icons/obj/siege_engines.dmi', "winch", TRUE, "#a8b4c0", null),
		"winch_note" = list(plain, "carved stone", "An arrow and a few words are cut into it: 'To the cistern. Wind the winch.'", 'icons/obj/statue.dmi', "runestone_2", TRUE, null, null),
		"winch" = list(/obj/structure/buried_piece/works, "winch", "A winch with a chain running up into the wall.", 'icons/obj/siege_engines.dmi', "winch", TRUE, null, null),
		"gate" = list(/obj/structure/buried_piece/gate, "portcullis", "Oak bars bound with iron. Dark water shines on the other side.", 'icons/obj/siege_engines.dmi', "portcullis_closed", TRUE, null, null, "portcullis_open"),
		"rope" = list(plain, "old basket", "A basket of rotten rope.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"barrel" = list(plain, "barrel", "An empty water barrel.", 'icons/obj/barrel.dmi', "barrel_wood", TRUE, null, null),
		"basket" = list(plain, "old basket", "A basket for carrying water jars.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"buckets" = list(plain, "water jar", "A jar left at the water's edge.", 'icons/obj/stone_age_storage.dmi', "storage_jar", TRUE, null, null),
		"coffer" = list(/obj/structure/buried_piece/find/chest, "sunken coffer", "A coffer that went into the water before it reached the treasury.", 'icons/obj/storage.dmi', "wood_chest", TRUE, "#a0b0a8", null, "wood_chest_opened"),
		"cup" = list(/obj/structure/buried_piece/find/raised, "golden cup", "The cup the monks would not melt down.", 'icons/obj/drinks.dmi', "golden_cup", FALSE, null, null),
		"chest_silver" = list(/obj/structure/buried_piece/find/chest, "iron-bound chest", "It takes both hands to tilt it.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_empty" = list(plain, "open chest", "Whoever filled this one took it all with them again.", 'icons/obj/stone_age_storage.dmi', "log_chest", TRUE, null, null),
		"chest_coin" = list(/obj/structure/buried_piece/find/chest/wood, "alms chest", "The church's alms chest, with a slot in the lid.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"chest_vest" = list(/obj/structure/buried_piece/find/chest, "vestment chest", "A long chest with a cross burned into the lid.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"shelf" = list(plain, "shelf", "Bare shelves with rings in the dust where cups stood.", 'icons/obj/structures.dmi', "shelfwood", TRUE, null, null),
		"shelf_cups" = list(plain, "shelf", "Pewter plates, eaten through with grey rot.", 'icons/obj/structures.dmi', "shelfwood", TRUE, null, null),
		"relics" = list(find, "small casket", "A casket of carved bone with a silver catch.", 'icons/obj/storage.dmi', "wood_chest", FALSE, "#f0e8d0", null),
	)

/datum/buried_plan/church/finds(key)
	switch (key)
		if ("tomb_knight")
			return list(list(/obj/item/weapon/material/sword/armingsword), list(/obj/item/stack/money/silvercoin, rand(20, 40)))
		if ("tomb_lady")
			return list(list(/obj/item/clothing/accessory/jewellery, "gold"), list(/obj/item/clothing/accessory/jewellery/brooch, "silver"), list(/obj/item/clothing/accessory/necklace/silver))
		if ("book_desk")
			return list(list("book", "Brother Aldwin's book", "Latin", "Copied by hand on parchment and bound in oak boards."))
		if ("book_chest")
			return list(list("book", "abbey book", "Latin", "A schoolbook of the abbey, bound in calf."), list("book", "traveller's book", "Greek", "Someone brought this a long way to have it copied."))
		if ("coffer")
			return list(list(/obj/item/stack/material/silver, rand(6, 10)))
		if ("cup")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/golden_cup))
		if ("chest_silver")
			return list(list(/obj/item/stack/material/silver, rand(8, 12)), list(/obj/item/stack/material/lead, rand(6, 10)))
		if ("chest_coin")
			return list(list(/obj/item/stack/money/silvercoin, rand(80, 140)), list(/obj/item/stack/money/goldcoin, rand(8, 16)))
		if ("chest_vest")
			return list(list(/obj/item/clothing/accessory/jewellery/pendant, "gold"), list(/obj/item/stack/material/gold, rand(3, 5)))
		if ("relics")
			return list(list(/obj/item/clothing/accessory/jewellery, "silver"), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(2, 3)))
	return list()
