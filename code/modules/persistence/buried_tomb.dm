// The first buried site (buried_sites.dm): the rock tomb of an official of an
// old desert kingdom.
//
// The way in is half choked and ends in a hall that looks like the end of it.
// Robbers dug in from the south-west long ago, found the false burial west of
// the hall, and died there. The true way lies between the two obelisks: the
// wall there gives when it is felt along by hand. Past it are a loose slab with
// stones over it and a sealed door, then the burial and its two stores.
//
// Every place a player can open or pick up holds something. Nothing here is
// alive and nothing is magic: the dangers are pits, falling stones and the dark.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/tomb
	id = "tomb"
	name = "tomb"
	map_note = "The note beside it reads: steps under the sand, and a tomb no one has emptied. Bring a light and a shovel."
	entry_x = 19
	entry_y = 31
	wall_state = "new_egyptian"
	wall_name = "painted wall"
	wall_desc = "Plastered stone, painted in bands of red and black. The dry air has kept the colours."
	clue = "dropped"
	records = list("pillar" = "engineering", "king" = "engineering", "obelisk" = "mathematics", "altar" = "agriculture", "robber" = "medicine", "slab" = "engineering", "coffin" = "medicine", "coffin_robbed" = "medicine")
	rubble_tint = "#ebc88c"
	climates = list("desert", "semiarid", "savanna")
	rows = list(
		".................................",
		".................................",
		"..............sssssssssss........",
		".........bbbb.sttrrrrrtts.bbbb...",
		".........bbbb.sttrdddrtts.bbbb...",
		".........bbbbfsttrdddrttsfbbbb...",
		".........bbbb.sttrdddrtts.bbbb...",
		".........bbbb.sttrrrrrtts.bbbb...",
		"..............sssssssssss........",
		"...................S.............",
		"...................f.............",
		"...................f.............",
		"...................f.............",
		"...................f.............",
		"...................H.............",
		"..sssssss.....sssstttssss........",
		"..sbbbbbs.....sbbbtttbbbs........",
		"..sbbbbbs.....sbbbtttbbbs........",
		"..sbbbbbsfffffsbbbtttbbbs........",
		"..sbbbbbsfffffsbbbtttbbbs........",
		"..sbbbbbs.....sbbbtttbbbs........",
		"..sbbbbbs.....sbbbtttbbbs........",
		"..sssssss.....sssstttssss........",
		"....m.............fff............",
		"....m.............sss............",
		"....mm............fff............",
		".....m............sss............",
		".....mm...........RRR............",
		"......m...........fff............",
		"..................fff............",
		"..................sss............",
		".................................",
		".................................",
	)
	floors = list(
		"b" = list("sandstone_brick", "brick floor", "Mud bricks laid tight, under a skin of dust."),
		"s" = list("sandstone_slab", "stone floor", "Worn sandstone slabs."),
		"t" = list("sandstone_tile", "tiled floor", "Smooth sandstone tiles, swept clean before the door was sealed."),
		"f" = list("sandstone_floor", "stone floor", "Sandstone, cut level. Old footprints are pressed into the dust."),
		"r" = list("red_sandstone_decorative_tile", "red tiled floor", "Red sandstone tiles set round the burial."),
		"d" = list("sandstone_decorative_tile", "carved floor", "Tiles carved with reeds and water birds."),
		"m" = list("dirt", "rough floor", "Loose earth and chips of rock from a tunnel dug in a hurry."),
		"R" = list("sandstone_floor", "stone floor", "Sandstone, cut level. Chips of the fallen roof lie all over it."),
		"H" = list("sandstone_floor", "stone floor", "The floor is scored where the block slid back."),
		"S" = list("sandstone_floor", "stone floor", "Broken mud brick lies where the door was sealed."),
	)
	blocks = list(
		"R" = /obj/structure/rock_face/buried/blocked,
		"H" = /obj/structure/rock_face/buried/hidden,
		"S" = /obj/structure/rock_face/buried/blocked/sealed,
	)
	rough = list("m")
	things = list(
		list(19, 5, "coffin"), list(16, 3, "pillar"), list(16, 5, "pillar"), list(16, 7, "pillar"), list(22, 3, "pillar"),
		list(22, 5, "pillar"), list(22, 7, "pillar"), list(18, 2, "king"), list(20, 2, "king"), list(19, 2, "altar"),
		list(19, 2, "pitcher_altar"), list(14, 2, "brazier"), list(24, 2, "brazier"), list(14, 8, "brazier"), list(24, 8, "brazier"),
		list(17, 8, "snake"), list(21, 8, "snake"), list(9, 3, "jar"), list(9, 4, "jar_open"), list(9, 5, "jar"),
		list(9, 6, "jar_open"), list(9, 7, "jar"), list(10, 3, "jar_open"), list(11, 3, "basket"), list(12, 3, "jar"),
		list(10, 7, "basket"), list(11, 7, "chest_seed"), list(12, 7, "jar_open"), list(29, 3, "chest_bronze"), list(27, 3, "chest_silver"),
		list(29, 5, "ram"), list(29, 7, "crocodile"), list(26, 7, "pitcher_silver"), list(27, 7, "pitcher_gold"), list(28, 7, "pitcher_gems"),
		list(26, 3, "jar"), list(27, 5, "chest_gold"), list(28, 5, "chest_gems"), list(26, 4, "basket"), list(29, 4, "king"),
		list(29, 6, "snake"), list(11, 5, "jar"), list(11, 6, "jar_open"), list(12, 4, "basket_empty"),
		list(18, 4, "brazier"), list(20, 4, "brazier"), list(18, 6, "brazier"), list(20, 6, "brazier"), list(15, 5, "chest_rings"),
		list(23, 5, "chest_necklace"), list(19, 11, "slab"), list(16, 16, "pillar"), list(16, 18, "pillar"), list(16, 20, "pillar"),
		list(16, 22, "pillar"), list(22, 16, "pillar"), list(22, 18, "pillar"), list(22, 20, "rubble2"), list(23, 21, "rubble1"),
		list(22, 22, "pillar"), list(14, 15, "altar"), list(24, 15, "altar"), list(18, 15, "obelisk"), list(20, 15, "obelisk"),
		list(24, 18, "shards"), list(14, 21, "shards"), list(23, 22, "jar_broken"), list(15, 17, "king"), list(15, 19, "king"),
		list(23, 17, "king"), list(24, 19, "king"), list(14, 16, "jar_open"), list(14, 17, "jar"), list(14, 20, "basket_empty"),
		list(24, 16, "jar"), list(24, 17, "jar_open"), list(15, 22, "jar_broken"), list(15, 16, "ram"),
		list(23, 16, "ram"), list(23, 20, "rubble3"), list(22, 21, "stones"), list(11, 18, "pit"), list(11, 19, "pit_stakes"),
		list(5, 17, "coffin_robbed"), list(3, 15, "pillar"), list(7, 15, "pillar"), list(2, 16, "shards"), list(4, 19, "shards"),
		list(7, 20, "shards"), list(8, 16, "shards"), list(6, 21, "shards"), list(2, 15, "jar_broken"), list(8, 15, "crate_robbed2"),
		list(5, 15, "altar"), list(2, 18, "king"), list(8, 18, "king"), list(2, 21, "obelisk"), list(8, 20, "king"),
		list(4, 15, "brazier"), list(6, 15, "brazier"), list(3, 21, "basket_empty"),
		list(5, 21, "rubble1"), list(4, 22, "rubble3"), list(7, 22, "crate_robbed"), list(6, 22, "ladder"), list(2, 19, "jar_broken"),
		list(3, 18, "shards"), list(5, 20, "robber"), list(6, 28, "rubble4"), list(5, 27, "rubble3"), list(5, 25, "robber2"),
		list(18, 28, "rubble3"), list(20, 28, "stones"), list(8, 22, "dropped"),
	)

/datum/buried_plan/tomb/owner_name()
	return pick("Nakht, overseer of the granaries", "Ipi, keeper of the king's seal", "Merit, mistress of the weavers", "Senbi, captain of the river boats", "Khety, judge of the southern towns", "Henut, singer of the great house")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above.
/datum/buried_plan/tomb/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the tomb's furnishings.
/datum/buried_plan/tomb/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	var/sand = "#ebc88c"
	return list(
		"coffin" = list(/obj/structure/buried_piece/find/coffin, "gilded coffin", "A coffin covered in beaten gold, shaped like the one who lies in it. The name on the lid is %OWNER%.", 'icons/obj/closet.dmi', "gold_sarcophagus_closed", TRUE, null, null),
		"coffin_robbed" = list(plain, "stone coffin", "An open stone coffin with no name on it. The inside is still rough from the chisel, so no one ever lay in it.", 'icons/obj/closet.dmi', "sarcophagus_open", TRUE, null, null),
		"pillar" = list(plain, "painted pillar", "A pillar carved like a bundle of reeds.", 'icons/obj/structures.dmi', "egyptian_pillar", TRUE, null, null),
		"king" = list(plain, "statue of a king", "A seated king, looking straight ahead.", 'icons/obj/statue.dmi', "king_statue", TRUE, null, null),
		"obelisk" = list(plain, "obelisk", "The carving reads: 'I am one of two. We stand on either side of a door, for %OWNER%.'", 'icons/obj/statue.dmi', "obelisk_bottom", TRUE, null, "obelisk_top"),
		"altar" = list(plain, "offering table", "A stone table with hollows for bread and beer. Both are dust.", 'icons/obj/cross.dmi', "sandstone_altar", TRUE, null, null),
		"snake" = list(plain, "statue of a cobra", "A cobra with its hood spread.", 'icons/obj/cross.dmi', "sandstone_snake", TRUE, null, null),
		"ram" = list(plain, "statue of a ram", "A ram lying down, its horns curled round its ears.", 'icons/obj/cross.dmi', "sandstone_ram", TRUE, null, null),
		"crocodile" = list(plain, "statue of a crocodile", "A crocodile on a plinth, polished by many hands.", 'icons/obj/cross.dmi', "sandstone_alligator", TRUE, null, null),
		"brazier" = list(/obj/structure/buried_piece/brazier, "stone brazier", "A stone bowl on a stand, still half full of old oil.", 'icons/obj/structures.dmi', "sandstone_brazier0", TRUE, null, null),
		"jar" = list(plain, "sealed jar", "A tall jar stopped with clay. The grain in it has gone to dust.", 'icons/obj/stone_age_storage.dmi', "storage_jar_full", TRUE, null, null),
		"jar_open" = list(plain, "storage jar", "A tall jar with a dark ring where the wine dried up.", 'icons/obj/stone_age_storage.dmi', "storage_jar", TRUE, null, null),
		"jar_broken" = list(plain, "cracked jar", "A jar smashed open by someone looking for more than grain.", 'icons/obj/stone_age_storage.dmi', "storage_jar_unfired", TRUE, null, null),
		"basket" = list(plain, "basket of linen", "Folded linen. It falls to threads when it is touched.", 'icons/obj/stone_age_storage.dmi', "basket_full", FALSE, null, null),
		"basket_empty" = list(plain, "old basket", "An empty basket, brittle with age.", 'icons/obj/stone_age_storage.dmi', "basket", FALSE, null, null),
		"shards" = list(plain, "broken pots", "Pieces of painted pots.", 'icons/obj/claystuff.dmi', "clayshards", FALSE, null, null),
		"stones" = list(plain, "fallen stones", "Stones from the roof.", 'icons/obj/flora/rocks.dmi', "rock2", FALSE, sand, null),
		"rubble1" = list(plain, "fallen roof", "A slab of the roof, broken where it fell.", 'icons/obj/structures.dmi', "debris1", TRUE, sand, null),
		"rubble2" = list(plain, "fallen pillar", "The stump of a pillar and most of what stood on it.", 'icons/obj/structures.dmi', "debris2", TRUE, sand, null),
		"rubble3" = list(plain, "rubble", "Broken stone, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, sand, null),
		"rubble4" = list(plain, "fallen earth", "The tunnel came down here. Tons of earth lie behind it.", 'icons/obj/structures.dmi', "debris4", TRUE, "#be966e", null),
		"ladder" = list(plain, "rotten ladder", "A robbers' ladder. The rungs crumble under a finger.", 'icons/obj/stairs.dmi', "siege_ladder", FALSE, null, null),
		"crate_robbed" = list(plain, "broken crate", "An empty crate the robbers brought to carry things away in.", 'icons/obj/storage.dmi', "wood_crate_opened", TRUE, null, null),
		"crate_robbed2" = list(plain, "empty chest", "Its lid was forced long ago.", 'icons/obj/stone_age_storage.dmi', "log_chest", TRUE, null, null),
		"robber" = list(plain, "old bones", "A robber who never got out. The hand still holds a potsherd with a plan scratched on it: this room is crossed out, and an arrow points north from the big hall, between two tall stones.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"robber2" = list(plain, "old bones", "A robber who turned back when the tunnel fell in.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"pit" = list(/obj/structure/buried_piece/trap/pit, "palm matting", "Palm leaves and dust. The floor sags a little here.", 'icons/obj/stone_age_traps.dmi', "pit_covered", FALSE, null, null),
		"pit_stakes" = list(/obj/structure/buried_piece/trap/pit/open, "staked pit", "A pit with stakes at the bottom. Walk, don't run, to climb down and out of it unhurt.", 'icons/obj/stone_age_traps.dmi', "pit_staked", FALSE, null, null),
		"slab" = list(/obj/structure/buried_piece/trap/slab, "loose slab", "This slab stands a finger higher than the rest, and there is a gap in the roof over it. A piece of wood or stone would wedge it.", 'icons/obj/mechanisms.dmi', "pressure_plate", FALSE, "#ffdca0", null),
		"dropped" = list(find, "something in the dust", "A glint of metal, trodden into the dust.", 'icons/obj/jewellery.dmi', "ring", FALSE, "#c8c8d0", null),
		"pitcher_altar" = list(/obj/structure/buried_piece/find/raised, "golden pitcher", "It was set out for the dead to drink from.", 'icons/obj/claystuff.dmi', "pitcher_gold", FALSE, null, null),
		"pitcher_gold" = list(find, "golden pitcher", "A clay pitcher covered in gold leaf.", 'icons/obj/claystuff.dmi', "pitcher_gold", FALSE, null, null),
		"pitcher_silver" = list(find, "silver pitcher", "A clay pitcher covered in silver leaf.", 'icons/obj/claystuff.dmi', "pitcher_silver", FALSE, null, null),
		"pitcher_gems" = list(find, "jewelled pitcher", "A clay pitcher set with stones.", 'icons/obj/claystuff.dmi', "pitcher_diamond", FALSE, null, null),
		"chest_bronze" = list(/obj/structure/buried_piece/find/chest/wood, "wooden chest", "A tool chest. The lid carries the mark of a coppersmith.", 'icons/obj/storage.dmi', "wood_chest", TRUE, null, null),
		"chest_silver" = list(/obj/structure/buried_piece/find/chest, "sealed chest", "A heavy chest, corded and sealed.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_gold" = list(/obj/structure/buried_piece/find/chest, "sealed chest", "A small chest. It is far heavier than it looks.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_gems" = list(/obj/structure/buried_piece/find/chest, "sealed chest", "A small chest that rattles when it is tilted.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_rings" = list(/obj/structure/buried_piece/find/chest, "jewel chest", "A chest set down at the left hand of the coffin.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_necklace" = list(/obj/structure/buried_piece/find/chest, "jewel chest", "A chest set down at the right hand of the coffin.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
		"chest_seed" = list(/obj/structure/buried_piece/find/chest, "store chest", "The steward's chest, among the jars he counted.", 'icons/obj/stone_age_storage.dmi', "log_chest_full", TRUE, null, null),
	)

/datum/buried_plan/tomb/finds(key)
	switch (key)
		if ("coffin")
			return list(list(/obj/item/clothing/head/circlet, "gold"), list(/obj/item/clothing/accessory/jewellery/pendant, "gold"), list(/obj/item/stack/material/gold, rand(4, 6)))
		if ("pitcher_altar", "pitcher_gold")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/gold))
		if ("pitcher_silver")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/silver))
		if ("pitcher_gems")
			return list(list(/obj/item/weapon/reagent_containers/food/drinks/clay/largeclaypitcher/diamond))
		if ("chest_bronze")
			return list(list(/obj/item/stack/material/bronze, rand(8, 12)), list(/obj/item/stack/material/copper, rand(6, 10)))
		if ("chest_silver")
			return list(list(/obj/item/stack/material/silver, rand(8, 12)))
		if ("chest_gold")
			return list(list(/obj/item/stack/material/gold, rand(5, 8)))
		if ("chest_gems")
			return list(list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(2, 3)), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(1, 2)))
		if ("chest_rings")
			return list(list(/obj/item/clothing/accessory/jewellery, "gold"), list(/obj/item/clothing/accessory/jewellery, "silver"), list(/obj/item/clothing/accessory/jewellery/brooch, "gold"))
		if ("chest_necklace")
			return list(list(/obj/item/clothing/accessory/necklace/gold), list(/obj/item/clothing/accessory/necklace/silver))
		if ("chest_seed")
			return list(list(/obj/item/clothing/accessory/jewellery/brooch, "silver"), list(/obj/item/stack/material/copper, rand(4, 6)))
		if ("dropped")
			return list(list(/obj/item/clothing/accessory/jewellery, "silver"))
	return list()
