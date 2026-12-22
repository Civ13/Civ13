// A buried site (buried_sites.dm): a command bunker from a lost war.
//
// A rusted door opens on one long corridor. South of it are the plant room, the
// mess, the infirmary and, past a fallen ceiling, the armoury with a grenade wired
// across its door. North are the bunk rooms, the radio room, the command room and
// the commander's quarters. The filter stopped and the garrison died in their
// beds: the air there is bad until the filter in the plant room is pumped. The
// dynamo beside it lights the lamps and opens the vault, which holds what the
// garrison was guarding, all of it looted.
// tests/buried_sites/ walks the plan and checks that all of it can be reached.

/datum/buried_plan/bunker
	id = "bunker"
	name = "bunker"
	map_note = "The note beside it reads: the garrison went in and shut the door, and what they were guarding is still down there. Bring a light, a crowbar and something to cut wire."
	entry_x = 19
	entry_y = 28
	steps_name = "concrete stair"
	steps_desc = "A concrete stair going down behind a broken steel hatch."
	steps_state = "rampdark"
	steps_leave = "You climb the concrete stair back into the open."
	wall_state = "horizontal_concrete_blocks"
	wall_name = "concrete wall"
	wall_desc = "Poured concrete, a metre thick. The marks of the planks still show."
	clue = "safe"
	records = list("generator" = "natural_science", "filter" = "engineering", "cipher" = "mathematics", "radio" = "natural_science", "maptable" = "military", "shells" = "military", "operating" = "medicine", "switch" = "engineering")
	rubble_tint = "#c0c0c0"
	climates = list("temperate", "taiga", "tundra", "desert", "semiarid")
	owner_marks = FALSE
	min_age = 6
	age_word = "old"
	rows = list(
		"........................................",
		"........................................",
		"........................................",
		".............VVVVVVVVVVVVVVV............",
		".............VVvvvvvvvvvvvVV............",
		".............VVvvvvvvvvvvvVV............",
		".............VVvvvvvvvvvvvVV............",
		".............VVvvvvvvvvvvvVV............",
		".............VVVVVVVVVVVVVVV............",
		"...................c....................",
		"....bbbbbbb.bbbbb..c...oooooo...........",
		"....bbbbbbb.bbbbb..c...oooooo.qqqqqqq...",
		"....bbbbbbb.bbbbb.oooo.oooooo.qqqqqqq...",
		"....bbbbbbb.bbbbb.oooo.oooooo.qqqqqqq...",
		"....bbbbbbb.bbbbb.oooo.oooooo.qqqqqqq...",
		"....bbbbbbb.bbbbb.oooo.oooooo.qqqqqqq...",
		"....bbbbbbb.bbbbb.oooo.oooooo.qqqqqqq...",
		".......b......b.....o....o.......q......",
		"...ccccccccccccccccccccccccccRccccccc...",
		"...ccccccccccccccccccccccccccRccccccc...",
		".......c.......c...cc...c........c......",
		"....pppppppp.ttttt.cc.tttttt...aaaaaa...",
		"....pppppppp.ttttt.cc.tttttt...aaaaaa...",
		"....pppppppp.ttttt.cc.tttttt...aaaaaa...",
		"....pppppppp.ttttt.DD.tttttt...aaaaaa...",
		"....wwwwwppp.ttttt.cc.tttttt...aaaaaa...",
		"....wwwwwppp.ttttt.cc.tttttt...aaaaaa...",
		"...................cc...................",
		"........................................",
		"........................................",
	)
	floors = list(
		"c" = list("concrete2", "concrete floor", "Bare concrete with a painted line down the middle, almost gone."),
		"D" = list("concrete2", "concrete floor", "Flakes of rust lie under the door."),
		"R" = list("concrete2", "concrete floor", "Chunks of the ceiling lie all over it."),
		"p" = list("steel_ridged", "steel floor", "Ribbed steel plates, black with oil."),
		"w" = list("steel_grid", "steel floor", "Steel plates under oily water."),
		"t" = list("marble_tile0", "tiled floor", "White tiles that were scrubbed every day."),
		"a" = list("concrete3", "concrete floor", "Concrete, scratched by heavy boxes."),
		"b" = list("wooden_floor_s2", "boarded floor", "Boards over the concrete, to keep the cold down."),
		"o" = list("woodalt", "boarded floor", "Polished boards under the dust."),
		"q" = list("woodalt3", "parquet floor", "Parquet, brought from a house somewhere."),
		"V" = list("concrete1", "concrete floor", "Clean concrete."),
		"v" = list("marble_checkerboard", "tiled floor", "Marble tiles, stacked here to be shipped and then laid out of boredom."),
	)
	other_walls = list(
		"V" = list("vertical_concrete_blocks", "vault wall", "Concrete round a steel cage."),
		"v" = list("vertical_concrete_blocks", "vault wall", "Concrete round a steel cage."),
	)
	blocks = list(
		"D" = /obj/structure/rock_face/buried/blocked/steel_door,
		"R" = /obj/structure/rock_face/buried/blocked,
	)
	rough = list()
	water = list("w" = 0.4)
	water_desc = "Oily water from a burst tank."
	bad_air = list("b" = "blackdamp", "o" = "blackdamp", "q" = "blackdamp", "V" = "blackdamp", "v" = "blackdamp")
	works = list(
		"generator" = list(10, "The dynamo whines up to speed. Lamps flicker on down the corridor, and far off a heavy lock lets go.", "lamp", "vault_gate"),
		"filter" = list(8, "The pump wheezes, and air begins to move in the ducts.", "b", "o", "q", "V", "v"),
	)
	things = list(
		list(19, 27, "lamp"), list(20, 22, "lamp"), list(4, 18, "lamp"), list(12, 18, "lamp"), list(18, 18, "lamp"), list(26, 18, "lamp"),
		list(34, 18, "lamp"), list(19, 26, "sandbags"), list(19, 23, "sandbags"), list(20, 26, "poster"), list(3, 18, "crates"), list(3, 19, "crates"),
		list(28, 18, "rubble"), list(30, 19, "rubble"), list(36, 19, "ceiling"), list(36, 18, "barrel_rust"), list(22, 19, "folders"), list(16, 19, "folders"),
		list(5, 22, "generator"), list(10, 22, "filter"), list(11, 22, "bottles"), list(11, 23, "bottles"), list(4, 22, "drum"), list(4, 23, "drum"),
		list(8, 25, "drum_fallen"), list(5, 25, "drum_fallen"), list(9, 26, "workbench"), list(10, 26, "workbench"), list(11, 26, "toolbox"), list(7, 21, "lamp"),
		list(6, 24, "engineer"), list(9, 21, "duct"), list(11, 24, "pipes"), list(6, 21, "switch"), list(13, 21, "stove"), list(15, 23, "table"),
		list(16, 23, "table"), list(15, 22, "chair"), list(16, 22, "chair"), list(15, 24, "chair"), list(16, 24, "chair"), list(13, 23, "tins"),
		list(13, 24, "tins_shelf"), list(17, 21, "tins_shelf"), list(17, 26, "rations"), list(16, 26, "rations2"), list(13, 26, "lamp"), list(14, 21, "sink"),
		list(17, 24, "bottles_wine"), list(22, 22, "cot"), list(22, 24, "cot"), list(22, 26, "cot"), list(24, 26, "cot"), list(27, 21, "cabinet"),
		list(27, 22, "cabinet"), list(27, 24, "med_chest"), list(25, 23, "operating"), list(26, 26, "lamp"), list(22, 23, "patient"), list(26, 24, "trolley"),
		list(24, 22, "screen"), list(33, 20, "wire"), list(31, 21, "rifles"), list(31, 22, "rifles"), list(31, 23, "rifles"), list(36, 21, "shells"),
		list(36, 22, "shells"), list(36, 23, "shells"), list(31, 25, "ammo"), list(31, 26, "ammo"), list(32, 26, "ammo"), list(36, 25, "arms_chest"),
		list(35, 26, "arms_case"), list(34, 26, "uniforms"), list(31, 24, "lamp"), list(33, 23, "table"), list(34, 23, "table"), list(36, 26, "grenades"),
		list(34, 24, "ammo"), list(4, 10, "bunk"), list(4, 12, "bunk"), list(4, 14, "bunk"), list(6, 10, "bunk"), list(8, 10, "bunk"),
		list(10, 10, "bunk"), list(10, 12, "bunk"), list(10, 14, "bunk"), list(5, 10, "locker"), list(7, 10, "locker"), list(9, 10, "locker"),
		list(4, 16, "locker_find"), list(6, 14, "soldier"), list(8, 12, "soldier"), list(7, 13, "table"), list(7, 14, "chair"), list(6, 13, "chair"),
		list(10, 16, "gramophone"), list(5, 16, "lamp"), list(12, 10, "bunk"), list(12, 12, "bunk"), list(12, 14, "bunk"), list(16, 10, "bunk"),
		list(16, 12, "bunk"), list(16, 14, "bunk"), list(13, 10, "locker"), list(15, 10, "locker"), list(12, 16, "locker_find2"), list(14, 13, "soldier"),
		list(16, 16, "lamp"), list(14, 12, "cards"), list(18, 12, "radio"), list(18, 13, "radio2"), list(21, 12, "cipher"), list(19, 14, "operator"),
		list(19, 13, "chair"), list(20, 13, "chair"), list(21, 14, "papers"), list(18, 15, "papers"), list(21, 15, "cabinet_files"), list(21, 16, "cabinet_files"),
		list(18, 16, "lamp"), list(20, 12, "siren"), list(25, 13, "maptable"), list(26, 13, "maptable"), list(24, 13, "chair"), list(27, 13, "chair"),
		list(25, 12, "chair"), list(26, 14, "chair"), list(23, 10, "desk"), list(24, 10, "desk"), list(28, 10, "cabinet_files"), list(28, 11, "cabinet_files"),
		list(28, 12, "cabinet_files"), list(26, 10, "flag"), list(25, 14, "orders"), list(27, 15, "officer"), list(23, 16, "lamp"), list(28, 16, "lamp"),
		list(23, 12, "phone"), list(28, 14, "scope"), list(24, 12, "papers"), list(36, 11, "bed_officer"), list(32, 12, "desk"), list(32, 13, "chair"),
		list(30, 11, "wardrobe"), list(36, 16, "safe"), list(33, 13, "commander"), list(34, 11, "gramophone"), list(31, 11, "bookcase"), list(32, 11, "bookcase"),
		list(30, 16, "lamp"), list(36, 13, "lamp"), list(35, 11, "decanter"), list(34, 15, "rug_chair"), list(30, 13, "book_officer"), list(19, 9, "vault_gate"),
		list(13, 3, "art_crate"), list(14, 3, "art_crate"), list(13, 4, "art_crate"), list(27, 3, "art_crate"), list(26, 3, "art_crate"), list(27, 4, "art_crate"),
		list(13, 8, "art_crate"), list(27, 8, "art_crate"), list(14, 8, "art_open"), list(26, 8, "art_open"), list(16, 5, "statue_venus"), list(24, 5, "statue_venus"),
		list(20, 4, "altarpiece"), list(18, 4, "gold_chest"), list(22, 4, "gold_chest2"), list(16, 7, "silver_crate"), list(24, 7, "jewel_box"), list(18, 7, "knight"),
		list(22, 7, "knight"), list(20, 7, "book_crate"), list(15, 3, "lamp"), list(25, 3, "lamp"), list(17, 8, "lamp"), list(23, 8, "lamp"),
		list(21, 8, "inventory"), list(13, 6, "clock"), list(27, 6, "clock"), list(17, 3, "candelabrum"), list(23, 3, "candelabrum"),
	)

/datum/buried_plan/bunker/owner_name()
	return pick("Sergeant Brandt", "Sergeant Kowal", "Sergeant Lindqvist", "Sergeant Moreau", "Sergeant Petrov")

// Key = type, name, description, icon, state, solid, tint, state of the part over the tile above, state afterwards.
/datum/buried_plan/bunker/thing(key)
	var/static/list/kinds
	if (!kinds)
		kinds = thing_table()
	return kinds[key]

/// Builds the table of the bunker's furnishings.
/datum/buried_plan/bunker/proc/thing_table()
	var/plain = /obj/structure/buried_piece
	var/find = /obj/structure/buried_piece/find
	return list(
		"lamp" = list(/obj/structure/buried_piece/brazier/lamp, "wall lamp", "An electric lamp in a wire cage.", 'icons/obj/lighting.dmi', "militarylightalt_off", FALSE, null, null, "militarylightalt_on"),
		"sandbags" = list(plain, "crate of sandbags", "Sandbags, filled and never used.", 'icons/obj/storage.dmi', "sandbag_crate_full", TRUE, null, null),
		"poster" = list(plain, "notice", "The notice reads: 'Air is made in the plant room. If the filter stops, get out.'", 'icons/obj/bureaucracy.dmi', "paper_words", FALSE, null, null),
		"crates" = list(plain, "crate", "An empty ammunition crate.", 'icons/obj/storage.dmi', "mil_crate_opened", TRUE, null, null),
		"rubble" = list(plain, "rubble", "Broken concrete, low enough to step over.", 'icons/obj/structures.dmi', "debris3", FALSE, null, null),
		"ceiling" = list(plain, "fallen ceiling", "The shell that did this went off thirty metres up.", 'icons/obj/structures.dmi', "debris1", TRUE, null, null),
		"barrel_rust" = list(plain, "rusted drum", "An empty fuel drum.", 'icons/obj/barrel.dmi', "barrel_rust", TRUE, null, null),
		"folders" = list(plain, "folder", "Someone dropped it, running.", 'icons/obj/bureaucracy.dmi', "folder_red", FALSE, null, null),
		"generator" = list(/obj/structure/buried_piece/works, "hand generator", "A hand crank geared to a dynamo, for when the fuel ran out. The cable goes to the lamps and to the vault.", 'icons/obj/portable_generators.dmi', "crank", TRUE, null, null, "crank_on"),
		"filter" = list(/obj/structure/buried_piece/works, "air filter", "A filter with a hand pump. The arrow on the duct points to the sleeping quarters.", 'icons/obj/civil_defence.dmi', "air_filter", TRUE, null, null, "air_filter_on"),
		"bottles" = list(plain, "air bottle", "The gauge reads nothing.", 'icons/obj/modern_structures.dmi', "airfilter_canister", TRUE, null, null),
		"drum" = list(plain, "fuel drum", "It rings hollow.", 'icons/obj/modern_structures.dmi', "barrel", TRUE, null, null),
		"drum_fallen" = list(plain, "fuel drum", "It rolled here and rusted through.", 'icons/obj/barrel.dmi', "barrel_rust", TRUE, null, null),
		"workbench" = list(plain, "workbench", "Taps, dies and a cold soldering iron.", 'icons/obj/structures.dmi', "good_desk", TRUE, null, null),
		"toolbox" = list(/obj/structure/buried_piece/find/chest, "tool chest", "The mechanic's chest.", 'icons/obj/storage.dmi', "footlocker", TRUE, null, null, "footlockeropen"),
		"engineer" = list(plain, "old bones", "The mechanic, in oily overalls. One hand is still on the crank's leg.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"duct" = list(plain, "air duct", "A tin duct, open at the end.", 'icons/obj/hvac.dmi', "vent", FALSE, null, null),
		"pipes" = list(plain, "water tank", "The tank has burst at the seam.", 'icons/obj/fluid_tanks.dmi', "tank", TRUE, null, null),
		"switch" = list(plain, "fuse board", "Every fuse is in its place.", 'icons/obj/power_distribution.dmi', "wall_outlet", FALSE, null, null),
		"stove" = list(plain, "stove", "A field stove.", 'icons/obj/kitchen.dmi', "potbelly_stove", TRUE, null, null),
		"sink" = list(plain, "washbasin", "A dry washbasin with a cracked cup in it.", 'icons/obj/kitchen.dmi', "griddle", TRUE, null, null),
		"table" = list(plain, "table", "A steel table.", 'icons/obj/structures.dmi', "table", TRUE, null, null),
		"chair" = list(plain, "chair", "A steel chair.", 'icons/obj/bed_chair.dmi', "metalchair", FALSE, null, null),
		"tins" = list(plain, "water can", "The water has long since dried up.", 'icons/obj/barrel.dmi', "jerrycan", FALSE, null, null),
		"tins_shelf" = list(plain, "store shelf", "Swollen tins with no labels left.", 'icons/obj/structures.dmi', "storeshelf", TRUE, null, null),
		"rations" = list(/obj/structure/buried_piece/find/chest, "ration box", "A sealed box of rations.", 'icons/obj/civil_defence.dmi', "ration_box", TRUE, null, null, "ration_box"),
		"rations2" = list(plain, "ration box", "Mould has eaten through the side.", 'icons/obj/civil_defence.dmi', "ration_box", TRUE, "#a8b098", null),
		"bottles_wine" = list(plain, "wine crate", "Every bottle has been emptied.", 'icons/obj/storage.dmi', "wood_crate_opened", TRUE, null, null),
		"cot" = list(plain, "cot", "A canvas cot with a dark stain.", 'icons/obj/bed_chair.dmi', "fieldbed", TRUE, null, null),
		"patient" = list(plain, "old bones", "He was tied to the cot so that he would not fall out of it.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"cabinet" = list(plain, "medicine cabinet", "Brown bottles, all dry.", 'icons/obj/structures.dmi', "storeshelf", TRUE, null, null),
		"med_chest" = list(/obj/structure/buried_piece/find/chest, "medical chest", "A white chest with a red cross on it.", 'icons/obj/storage.dmi', "footlocker", TRUE, "#ffe8e8", null, "footlockeropen"),
		"operating" = list(plain, "operating table", "A steel table with straps.", 'icons/obj/structures.dmi', "table", TRUE, null, null),
		"trolley" = list(plain, "instrument trolley", "Saws and clamps, laid out in a row.", 'icons/obj/kitchen.dmi', "griddle", TRUE, null, null),
		"screen" = list(plain, "screen", "A cloth screen, yellow with age.", 'icons/obj/storage_racks.dmi', "clothes_rail", TRUE, null, null),
		"wire" = list(/obj/structure/buried_piece/trap/wire, "trip wire", "A wire runs across the doorway at ankle height, tied to the pin of a grenade.", 'icons/obj/mechanisms.dmi', "pull_cord", FALSE, "#a0a0a0", null, "pull_cord_pulled"),
		"rifles" = list(plain, "rifle rack", "The bolts have all been taken out and thrown away.", 'icons/obj/storage_racks.dmi', "weapon_rack", TRUE, "#a8a8a8", null),
		"shells" = list(plain, "shell rack", "Mortar shells, sweating with age. Leave them alone.", 'icons/obj/structures.dmi', "shellrack8", TRUE, null, null),
		"ammo" = list(plain, "ammunition crate", "Belts of cartridges, green with rot.", 'icons/obj/storage.dmi', "mil_crate_closed", TRUE, null, null),
		"grenades" = list(plain, "grenade crate", "The straw is full of rust. Leave them alone.", 'icons/obj/storage.dmi', "ammo_crate", TRUE, null, null),
		"arms_chest" = list(/obj/structure/buried_piece/find/chest, "gun case", "A long case, packed in grease and oiled paper.", 'icons/obj/storage.dmi', "mil_crate_closed", TRUE, null, null, "mil_crate_opened"),
		"arms_case" = list(/obj/structure/buried_piece/find/chest, "field case", "A leather-covered case with a strap.", 'icons/obj/storage.dmi', "footlocker", TRUE, "#c8a078", null, "footlockeropen"),
		"uniforms" = list(plain, "uniform rail", "Greatcoats, too rotten to wear.", 'icons/obj/storage_racks.dmi', "clothes_rail", TRUE, null, null),
		"bunk" = list(plain, "bunk bed", "Two bunks with folded blankets.", 'icons/obj/bed_chair.dmi', "bunk_bed", TRUE, null, null),
		"locker" = list(plain, "footlocker", "Letters, a razor and a photograph of a dog.", 'icons/obj/storage.dmi', "footlocker", TRUE, null, null),
		"locker_find" = list(/obj/structure/buried_piece/find/chest, "footlocker", "This one is still locked with a twist of wire.", 'icons/obj/storage.dmi', "footlocker", TRUE, null, null, "footlockeropen"),
		"locker_find2" = list(/obj/structure/buried_piece/find/chest, "footlocker", "A sergeant's footlocker. The name on the lid is %OWNER%.", 'icons/obj/storage.dmi', "footlocker", TRUE, null, null, "footlockeropen"),
		"soldier" = list(plain, "old bones", "A soldier who lay down when the air went bad and did not get up.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"cards" = list(plain, "card table", "A game left in the middle of a hand.", 'icons/obj/structures.dmi', "table", TRUE, null, null),
		"gramophone" = list(plain, "gramophone", "The horn is dented. The record on it is a waltz.", 'icons/obj/modern_structures.dmi', "gramophone", TRUE, null, null),
		"radio" = list(plain, "radio set", "The valves are all broken.", 'icons/obj/structures.dmi', "export_radio", TRUE, null, null),
		"radio2" = list(plain, "radio set", "A field radio with its back torn open.", 'icons/obj/modern_structures.dmi', "radio", TRUE, null, null),
		"cipher" = list(find, "cipher machine", "A cipher machine in a wooden box. Someone took a hammer to its rotors, but not for long.", 'icons/obj/secure_comms.dmi', "cipher_machine", TRUE, null, null),
		"operator" = list(plain, "old bones", "The radio operator, with the headset still on.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"papers" = list(plain, "papers", "The last signal in the log: 'Relief is not coming. Seal the vault and wait.'", 'icons/obj/bureaucracy.dmi', "paper_words", FALSE, null, null),
		"cabinet_files" = list(plain, "filing cabinet", "The files were burned in the drawers.", 'icons/obj/structures.dmi', "storeshelf", TRUE, "#808078", null),
		"siren" = list(plain, "siren", "A hand siren, bolted to the wall.", 'icons/obj/civil_defence.dmi', "air_raid_siren", TRUE, null, null),
		"maptable" = list(plain, "map table", "A map of this land under glass, with arrows in red pencil that all point here.", 'icons/obj/structures.dmi', "table", TRUE, null, null),
		"desk" = list(plain, "desk", "The drawers have been emptied onto the floor.", 'icons/obj/structures.dmi', "good_desk", TRUE, null, null),
		"flag" = list(plain, "flag stand", "A pole with a scrap of cut cord on it.", 'icons/obj/structures.dmi', "torch_stand", TRUE, null, null),
		"orders" = list(plain, "typed order", "The order reads: 'The vault door works from the plant room only. Crank the dynamo. No one is to open it before the paintings are fetched.'", 'icons/obj/bureaucracy.dmi', "paper", FALSE, null, null),
		"officer" = list(plain, "old bones", "An officer with an empty holster.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"phone" = list(plain, "field telephone", "The line is dead.", 'icons/obj/secure_comms.dmi', "bug_receiver", FALSE, null, null),
		"scope" = list(find, "field glasses", "Hung on a hook by the strap.", 'icons/obj/device.dmi', "binoculars", FALSE, null, null),
		"bed_officer" = list(plain, "bed", "A real bed, with a mattress.", 'icons/obj/bed_chair.dmi', "bed", TRUE, null, null),
		"wardrobe" = list(plain, "wardrobe", "Three uniforms and a dinner jacket.", 'icons/obj/closet.dmi', "cabinet_closed", TRUE, null, null),
		"safe" = list(/obj/structure/buried_piece/find/chest, "safe", "The commander's safe. The door was left on the latch.", 'icons/obj/storage.dmi', "securecrate", TRUE, null, null, "securecrateopen"),
		"commander" = list(plain, "old bones", "The commander, at the desk with a pen.", 'icons/effects/blood.dmi', "remains", FALSE, null, null),
		"bookcase" = list(plain, "bookcase", "Novels, gone soft with damp.", 'icons/obj/library.dmi', "book-4", TRUE, null, null),
		"decanter" = list(plain, "side table", "A decanter and two glasses. One was used.", 'icons/obj/structures.dmi', "wood_table", TRUE, null, null),
		"rug_chair" = list(plain, "armchair", "A leather armchair, split along the seams.", 'icons/obj/bed_chair.dmi', "bosschair", FALSE, null, null),
		"book_officer" = list(find, "engineer's manual", "A thick manual in an oilskin cover.", 'icons/obj/library.dmi', "book8", FALSE, null, null),
		"vault_gate" = list(/obj/structure/buried_piece/gate, "vault door", "A steel door with no handle on this side. A cable runs into its frame.", 'icons/obj/civil_defence.dmi', "blast_door", TRUE, null, null, "blast_door_open"),
		"art_crate" = list(plain, "packing case", "A flat case. The painting inside has gone black with mould.", 'icons/obj/storage.dmi', "wood_crate1", TRUE, null, null),
		"art_open" = list(plain, "open packing case", "An empty gilt frame.", 'icons/obj/storage.dmi', "wood_crate_opened1", TRUE, null, null),
		"statue_venus" = list(plain, "marble statue", "A goddess with a museum's number painted on the base.", 'icons/obj/statue.dmi', "venus_bottom", TRUE, null, "venus_top"),
		"altarpiece" = list(plain, "altarpiece", "A carved altar out of some church, still roped to its pallet.", 'icons/obj/cross.dmi', "marble_altar", TRUE, null, null),
		"knight" = list(plain, "statue of a knight", "A stone knight, sawn off a tomb.", 'icons/obj/statue.dmi', "knight_statue", TRUE, null, null),
		"gold_chest" = list(/obj/structure/buried_piece/find/chest, "bank chest", "A steel chest with a bank's seal on it.", 'icons/obj/storage.dmi', "securecrate", TRUE, null, null, "securecrateopen"),
		"gold_chest2" = list(/obj/structure/buried_piece/find/chest, "bank chest", "A steel chest. The seal has been broken and mended.", 'icons/obj/storage.dmi', "securecrate", TRUE, null, null, "securecrateopen"),
		"silver_crate" = list(/obj/structure/buried_piece/find/chest, "straw-packed crate", "A crate of church silver, packed in straw.", 'icons/obj/storage.dmi', "wood_crate", TRUE, null, null, "wood_crate_opened"),
		"jewel_box" = list(/obj/structure/buried_piece/find/chest, "small strongbox", "A strongbox with a family's name scratched out on the lid.", 'icons/obj/storage.dmi', "lockbox", TRUE, null, null, "lockbox"),
		"book_crate" = list(/obj/structure/buried_piece/find/chest, "book crate", "A crate from a library, with the shelf marks still on it.", 'icons/obj/storage.dmi', "wood_crate", TRUE, null, null, "wood_crate_opened"),
		"inventory" = list(plain, "typed list", "Nine pages of what was taken and who it was taken from.", 'icons/obj/bureaucracy.dmi', "paper_words", FALSE, null, null),
		"clock" = list(plain, "tall clock", "It stopped at ten past four.", 'icons/obj/modern_structures.dmi', "grandfather_clock", TRUE, null, null),
		"candelabrum" = list(/obj/structure/buried_piece/brazier/candles, "gilded candelabrum", "Someone put new candles in it.", 'icons/obj/light_fixtures.dmi', "floor_candelabrum", TRUE, null, null, "floor_candelabrum_on"),
	)

/datum/buried_plan/bunker/finds(key)
	switch (key)
		if ("toolbox")
			return list(list(/obj/item/stack/material/steel, rand(10, 16)), list(/obj/item/stack/material/copper, rand(8, 12)))
		if ("rations")
			return list(list(/obj/item/stack/material/tin, rand(4, 8)), list(/obj/item/stack/material/leather, rand(3, 5)))
		if ("med_chest")
			return list(list(/obj/item/stack/medical/advanced/bruise_pack, 1), list(/obj/item/stack/medical/bruise_pack, 1))
		if ("arms_chest")
			return list(list(/obj/item/weapon/gun/projectile/boltaction/gewehr98/karabiner98k))
		if ("arms_case")
			return list(list(/obj/item/clothing/mask/gas))
		if ("locker_find")
			return list(list(/obj/item/stack/money/silvercoin, rand(15, 30)), list(/obj/item/clothing/gloves/watch/watch))
		if ("locker_find2")
			return list(list(/obj/item/clothing/head/helmet/ww2/gerhelm), list(/obj/item/stack/money/silvercoin, rand(10, 20)))
		if ("cipher")
			return list(list(/obj/item/stack/material/electronics, rand(4, 8)), list(/obj/item/stack/material/brass, rand(4, 6)))
		if ("scope")
			return list(list(/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars))
		if ("safe")
			return list(list(/obj/item/clothing/gloves/watch/goldwatch), list(/obj/item/stack/material/gold, rand(2, 4)))
		if ("book_officer")
			return list(list("book", "engineer's manual", "German", "Page after page of tables and cutaway drawings."))
		if ("gold_chest")
			return list(list(/obj/item/stack/material/gold, rand(8, 12)))
		if ("gold_chest2")
			return list(list(/obj/item/stack/material/gold, rand(5, 8)), list(/obj/item/stack/money/goldcoin, rand(20, 40)))
		if ("silver_crate")
			return list(list(/obj/item/stack/material/silver, rand(12, 18)), list(/obj/item/weapon/reagent_containers/food/drinks/golden_cup))
		if ("jewel_box")
			return list(list(/obj/item/clothing/accessory/necklace/gold), list(/obj/item/clothing/accessory/jewellery, "gold"), list(pick(subtypesof(/obj/item/stack/ore/gem)), rand(3, 5)))
		if ("book_crate")
			return list(list("book", "library book", "French", "The library's stamp is on every page."), list("book", "library book", "Latin", "Its margins are full of notes in three different hands."))
	return list()
