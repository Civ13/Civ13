// ============================================================
// Ship's draughts (docs/ship-draught.md)
// ------------------------------------------------------------
// A draught is a ship drawn on paper before she is built: the tiles of her
// hull, what floor each one has, what stands on it (tiller, masts, rowing
// benches, walls, doors...) and which tiles carry a deck above. She is drawn
// with her bow to the top of the sheet (north) and her helm anywhere on her.
//
// The checks are the ones a tiller makes when she is commissioned: one piece
// joined edge to edge, one helm, no more tiles than a built hull may have. A
// draught that passes them can always be commissioned once she is built.
//
// A draught also reckons what she costs (the same materials as building every
// piece by hand) and how she will go: her size class, the weight on her deck
// against her burden, and the best telegraph step her sails and oars give,
// by the same figures her ledger and drives use afloat.
//
// Besides her main deck she can have decks on other levels (ship_draught_decks):
// a hold under her hull and decks above it, each tile over a tile of the level
// toward her main deck, with its own fittings. A ladder joins each deck to the
// next: it stands on the lower deck and the tile above it is left clear.
//
// A draught travels as a design code (design_codes.dm):
//   C13SHIP/1/<name>/<tile>;<tile>;...
// where each tile is "x,y,floor,piece,dir,upper" (piece "-" for none, upper
// 0 or 1). A draught with a hold, a second deck above or fittings on a deck
// above writes C13SHIP/2: the same tiles, then "/" and every tile off her
// main deck as "level,x,y,piece,dir". The paper item keeps that same code, so
// it saves as one text var.
//
// "Draw her lines" at a commissioned tiller copies a ship afloat onto a blank
// sheet of paper.
// ============================================================

// Same figures as hull_load.dm (whose defines end with that file); the probe
// holds them to the ledger's own.
#define DRAUGHT_BURDEN_PER_TILE 0.5
#define DRAUGHT_BALLAST_PER_MAST 0.05
#define DRAUGHT_NAME_MAX 40

// What a tile's floor can be. Costs are the hand recipes in
// config/crafting/material_recipes_global.txt (tests/ship_draught checks them).
// A proc, not an initialised global: world's global initialiser is at BYOND's
// procedure size limit (#6580). The table is built on first use.
/// Returns the table of floor kinds a ship draught can use, with names, types and costs.
/proc/ship_draught_floors()
	var/static/list/table
	if (!table)
		table = list(
	"w" = list("name" = "plank floor", "path" = /obj/covers/repairedfloor, "cost" = list("wood" = 2)),
	"s" = list("name" = "steel floor", "path" = /obj/covers/steelplating, "cost" = list("steel" = 1)),
)
	return table

// What can stand on a tile. "load" is what it weighs on a deck in tiles of
// hull (hull_load()); "turns" when its facing matters; "helm" for what steers
// her; "drive" for what pushes her; "decks" when it may stand on a deck off
// her main deck too; "ladder" for what climbs to the deck above; "carries"
// how many tiles away it holds up the deck above (building_support_reach()). The order is the order a survey looks for
// them: a subtype before its parent.
// A proc, not an initialised global: world's global initialiser is at BYOND's
// procedure size limit (#6580). The table is built on first use.
/// Returns the table of pieces that can be drawn on a ship draught, with names, types, costs and loads.
/proc/ship_draught_pieces()
	var/static/list/table
	if (!table)
		table = list(
	"O" = list("name" = "steering oar", "path" = /obj/structure/hull_tiller/steering_oar, "cost" = list("wood" = 6), "load" = 0.5, "helm" = TRUE),
	"T" = list("name" = "tiller", "path" = /obj/structure/hull_tiller, "cost" = list("wood" = 10), "load" = 0.5, "helm" = TRUE),
	"M" = list("name" = "ship mast", "path" = /obj/structure/vehicleparts/movement/sail, "cost" = list("wood" = 15), "load" = 0.5, "drive" = "sail"),
	"R" = list("name" = "rowing bench", "path" = /obj/structure/bed/chair/wood/rowing_bench, "cost" = list("wood" = 6), "load" = 0.1, "turns" = TRUE, "drive" = "oars"),
	"K" = list("name" = "killick", "path" = /obj/structure/hull_anchor/stone, "cost" = list("wood" = 8), "load" = 0.4),
	"A" = list("name" = "iron anchor", "path" = /obj/structure/hull_anchor, "cost" = list("iron" = 8), "load" = 1),
	"P" = list("name" = "hand bilge pump", "path" = /obj/structure/cellar_pump/lever, "cost" = list("iron" = 6), "load" = 0.5, "decks" = TRUE),
	"W" = list("name" = "plank wall", "path" = /obj/covers/wood_wall/adjustable, "cost" = list("wood" = 2, "planks" = 4), "load" = 0.3, "decks" = TRUE, "carries" = 1),
	"D" = list("name" = "door", "path" = /obj/structure/simple_door/key_door/anyone/wood, "cost" = list("wood" = 5), "load" = 0.5, "turns" = TRUE, "decks" = TRUE),
	"G" = list("name" = "window", "path" = /obj/structure/window_frame/joined, "cost" = list("wood" = 5), "load" = 0.1, "decks" = TRUE),
	"C" = list("name" = "wood crate", "path" = /obj/structure/closet/crate/empty, "cost" = list("wood" = 5), "load" = 0.5, "decks" = TRUE),
	"B" = list("name" = "bed", "path" = /obj/structure/bed/wood, "cost" = list("wood" = 4), "load" = 0.1, "decks" = TRUE),
	// Everything else a built hull takes aboard and works afloat.
	"Q" = list("name" = "steam bilge pump", "path" = /obj/structure/cellar_pump/steam, "cost" = list("iron" = 12), "load" = 0.5, "decks" = TRUE),
	"U" = list("name" = "sump pump", "path" = /obj/structure/cellar_pump/sump, "cost" = list("steel" = 4), "load" = 0.1, "decks" = TRUE),
	"E" = list("name" = "steam engine", "path" = /obj/structure/engine/external/steam, "cost" = list("steel" = 15), "load" = 1, "drive" = "engine"),
	"H" = list("name" = "wooden cannon", "path" = /obj/structure/cannon/hooped, "cost" = list("wood" = 12), "load" = 1.5, "turns" = TRUE, "fires" = TRUE),
	"Z" = list("name" = "cannon", "path" = /obj/structure/cannon, "cost" = list("steel" = 35), "load" = 1.5, "turns" = TRUE, "fires" = TRUE),
	"L" = list("name" = "torpedo tube", "path" = /obj/structure/torpedo_tube, "cost" = list("steel" = 25), "load" = 0.5, "turns" = TRUE, "fires" = TRUE, "node" = "naval_mines"),
	"V" = list("name" = "steel window", "path" = /obj/structure/window_frame/metal, "cost" = list("steel" = 5), "load" = 0.1, "decks" = TRUE),
	"I" = list("name" = "steel door", "path" = /obj/structure/simple_door/key_door/anyone/fire_door/steel, "cost" = list("steel" = 15), "load" = 0.5, "turns" = TRUE, "decks" = TRUE),
	// A mast with a crow's nest at her masthead (hull_masts.dm).
	"N" = list("name" = "mast with a crow's nest", "path" = /obj/structure/vehicleparts/movement/sail/crows_nest, "cost" = list("wood" = 23), "load" = 0.5, "drive" = "sail"),
	// Her bow (hull_bow.dm): a bowsprit carries a jib, half a mast's push.
	"J" = list("name" = "bowsprit", "path" = /obj/structure/vehicleparts/movement/sail/bowsprit, "cost" = list("wood" = 10), "load" = 0.5, "drive" = "sail"),
	"F" = list("name" = "figurehead", "path" = /obj/structure/figurehead, "cost" = list("wood" = 6), "load" = 0.1, "turns" = TRUE),
	// A gate in her gunwale on an edge tile, facing out (hull_gangway.dm).
	"Y" = list("name" = "gangway", "path" = /obj/structure/railing/built/gunwale/gangway, "cost" = list("wood" = 4), "load" = 0, "turns" = TRUE),
	// A wooden ladder stood up to the deck above (edge_climbing.dm): this is
	// its foot; its head stands on the clear tile above.
	// A wooden pillar that carries the deck above it (roof_stuff.dm): it
	// holds deck up to 3 tiles away, a plank wall only beside it.
	"S" = list("name" = "deck pillar", "path" = /obj/structure/roof_support, "cost" = list("wood" = 2), "load" = 0.5, "decks" = TRUE, "carries" = 3),
	"X" = list("name" = "ladder", "path" = /obj/structure/multiz/ladder/up/placed, "cost" = list("wood" = 4), "load" = 0.1, "decks" = TRUE, "ladder" = TRUE),
	// Watertight compartments (hull_compartments.dm): a bulkhead, and a door
	// in one. Two letters each: every single capital is taken.
	"WT" = list("name" = "watertight door", "path" = /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight, "cost" = list("steel" = 20), "load" = 0.5, "turns" = TRUE, "decks" = TRUE),
	"WB" = list("name" = "watertight bulkhead", "path" = /obj/structure/hull_bulkhead, "cost" = list("steel" = 8), "load" = 0.5, "decks" = TRUE, "carries" = 1),
	"GP" = list("name" = "wooden gun port", "path" = /obj/structure/railing/built/gunwale/gun_port, "cost" = list("wood" = 4), "load" = 0, "turns" = TRUE, "decks" = TRUE),
	"GS" = list("name" = "steel gun port", "path" = /obj/structure/railing/built/gunwale/bulwark/gun_port, "cost" = list("steel" = 4), "load" = 0, "turns" = TRUE, "decks" = TRUE),
	"CH" = list("name" = "cargo hatch", "path" = /obj/structure/cargo_hatch, "cost" = list("wood" = 6), "load" = 0.1),
	"LD" = list("name" = "lifeboat davits", "path" = /obj/structure/lifeboat_davit, "cost" = list("steel" = 6), "load" = 0.1, "turns" = TRUE),
	// What makes a steel hull a submarine (hull_diving.dm, hull_sub_bay.dm),
	// her sonar station and reactor desk (hull_sonar.dm, hull_reactor_desk.dm),
	// and a drum that lays subsea cable from her deck (subsea_cable_drum.dm).
	// All of them work from her main deck.
	"BT" = list("name" = "ballast tank", "path" = /obj/structure/hull_ballast, "cost" = list("steel" = 20), "load" = 0.5, "node" = "sealed_habitats"),
	"DV" = list("name" = "diving station", "path" = /obj/structure/hull_dive_station, "cost" = list("electronics" = 30), "load" = 0.5, "turns" = TRUE, "node" = "sealed_habitats"),
	"SN" = list("name" = "sonar station", "path" = /obj/structure/hull_sonar_station, "cost" = list("electronics" = 25), "load" = 0.5, "turns" = TRUE, "node" = "sealed_habitats"),
	"RD" = list("name" = "reactor desk", "path" = /obj/structure/reactor_desk, "cost" = list("electronics" = 25), "load" = 0.5, "turns" = TRUE, "node" = "compact_reactors"),
	"HG" = list("name" = "hull gun", "path" = /obj/structure/hull_gun, "cost" = list("steel" = 30), "load" = 0.5, "turns" = TRUE, "mode" = "hull_guns"),
	"GU" = list("name" = "gunnery station", "path" = /obj/structure/hull_gunnery_station, "cost" = list("electronics" = 20), "load" = 0.5, "turns" = TRUE, "mode" = "hull_guns"),
	"SB" = list("name" = "submersible bay", "path" = /obj/structure/hull_sub_bay, "cost" = list("steel" = 30), "load" = 0.1, "node" = "sealed_habitats"),
	"MP" = list("name" = "moon pool", "path" = /obj/structure/hull_sub_bay/moon_pool, "cost" = list("steel" = 30), "load" = 0.1, "node" = "sealed_habitats"),
	"CR" = list("name" = "cable drum", "path" = /obj/structure/subsea_cable_drum, "cost" = list("steel" = 25), "load" = 0.5, "turns" = TRUE, "node" = "sealed_habitats"),
	// Engines that burn liquid fuel from a barrel coupled to them
	// (internal_combustion.dm), as the engine maker makes them: "engine" is
	// their row in vehicle_draught_engines (steel per 1000 cc) and "cc" the
	// size the slipway builds. "node" is the research the engine maker needs;
	// later engines also wait for their era (engine_age_allowed()).
	"EG" = list("name" = "gasoline engine", "path" = /obj/structure/engine/internal/gasoline, "cost" = list("steel" = 100), "load" = 1, "drive" = "engine", "engine" = "gasoline", "cc" = 2000, "node" = "machined_tools"),
	"ET" = list("name" = "two-stroke gasoline engine", "path" = /obj/structure/engine/internal/gasoline/twostroke, "cost" = list("steel" = 40), "load" = 1, "drive" = "engine", "engine" = "twostroke", "cc" = 1000, "node" = "machined_tools"),
	"EA" = list("name" = "ethanol-gasoline engine", "path" = /obj/structure/engine/internal/gasoline/ethanol, "cost" = list("steel" = 120), "load" = 1, "drive" = "engine", "engine" = "ethanol", "cc" = 2000, "node" = "machined_tools"),
	"EF" = list("name" = "high efficiency gasoline engine", "path" = /obj/structure/engine/internal/gasoline/efficient, "cost" = list("steel" = 200), "load" = 1, "drive" = "engine", "engine" = "efficient", "cc" = 2000, "node" = "machined_tools"),
	"ED" = list("name" = "diesel engine", "path" = /obj/structure/engine/internal/diesel, "cost" = list("steel" = 80), "load" = 1, "drive" = "engine", "engine" = "diesel", "cc" = 2000, "node" = "machined_tools"),
	"EB" = list("name" = "biodiesel engine", "path" = /obj/structure/engine/internal/diesel/biodiesel, "cost" = list("steel" = 90), "load" = 1, "drive" = "engine", "engine" = "biodiesel", "cc" = 2000, "node" = "machined_tools"),
	"EH" = list("name" = "Hesselman engine", "path" = /obj/structure/engine/internal/hesselman, "cost" = list("steel" = 86), "load" = 1, "drive" = "engine", "engine" = "hesselman", "cc" = 2000, "node" = "machined_tools"),
	"EO" = list("name" = "hot bulb engine", "path" = /obj/structure/engine/internal/hotbulb, "cost" = list("steel" = 66), "load" = 1, "drive" = "engine", "engine" = "hotbulb", "cc" = 2000, "node" = "machined_tools"),
	"EU" = list("name" = "turbine engine", "path" = /obj/structure/engine/internal/turbine, "cost" = list("steel" = 146), "load" = 1, "drive" = "engine", "engine" = "turbine", "cc" = 2000, "node" = "machined_tools"),
	// A sealed-core nuclear plant and geared turbine (reactor_compact.dm): no fuel aboard, runs submerged.
	"EN" = list("name" = "naval reactor plant", "path" = /obj/structure/engine/external/steam/nuclear, "cost" = list("steel" = 80), "load" = 1, "drive" = "engine", "node" = "compact_reactors"),
	// Fuel tanks for those engines (glass.dm): a tank drawn beside an engine
	// is coupled to it when she is launched (ship_fittings.dm). "tank" marks
	// them; a tank is an item, so crew step round or over it.
	"FY" = list("name" = "small fuel tank (120u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small, "cost" = list("steel" = 10), "load" = 0.1, "tank" = TRUE, "node" = "combustion"),
	"FM" = list("name" = "medium fuel tank (180u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank, "cost" = list("steel" = 15), "load" = 0.1, "tank" = TRUE, "node" = "combustion"),
	"FT" = list("name" = "large fuel tank (250u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank, "cost" = list("steel" = 20), "load" = 0.1, "tank" = TRUE, "node" = "combustion"),
	"FX" = list("name" = "huge fuel tank (450u)", "path" = /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank, "cost" = list("steel" = 36), "load" = 0.1, "tank" = TRUE, "node" = "combustion"),
	// Deck gear a hull works afloat (hull_capstan.dm, plunder.dm,
	// cmss13_marks.dm). "bolted" pieces are bolted to her deck as they are
	// built, where a hand-built one wants a wrench first.
	"CP" = list("name" = "capstan", "path" = /obj/structure/hull_capstan, "cost" = list("wood" = 10), "load" = 0.5),
	"SX" = list("name" = "ship's strongbox", "path" = /obj/structure/closet/crate/sea_strongbox, "cost" = list("iron" = 8), "load" = 0.5, "decks" = TRUE),
	"SL" = list("name" = "searchlight", "path" = /obj/structure/searchlight, "cost" = list("steel" = 6), "load" = 0.5, "turns" = TRUE, "node" = "utilities"),
	// A warship's fittings (ship_turret.dm, hull_armour.dm, anti_submarine.dm,
	// minesweeping.dm, degaussing.dm). The turret's shells come up from a
	// shell rack on the deck below it.
	"GT" = list("name" = "ship's gun turret", "path" = /obj/structure/cannon/modern/ship_turret, "cost" = list("steel" = 60), "load" = 1.5, "turns" = TRUE, "node" = "naval_mines"),
	"SR" = list("name" = "shell rack", "path" = /obj/structure/shellrack, "cost" = list("wood" = 6), "load" = 0.1, "decks" = TRUE, "node" = "gunsmithing"),
	"AP" = list("name" = "belt armour plate", "path" = /obj/structure/hull_armour, "cost" = list("steel" = 15), "load" = 1, "node" = "naval_mines"),
	"DC" = list("name" = "depth charge rack", "path" = /obj/structure/depth_charge_rack, "cost" = list("steel" = 15), "load" = 0.5, "turns" = TRUE, "bolted" = TRUE, "node" = "magnetic_mines"),
	"HY" = list("name" = "hydrophone set", "path" = /obj/structure/hydrophone, "cost" = list("steel" = 12), "load" = 0.5, "bolted" = TRUE, "node" = "magnetic_mines"),
	"SO" = list("name" = "Oropesa sweep", "path" = /obj/structure/mine_sweep/oropesa, "cost" = list("steel" = 8), "load" = 0.5, "bolted" = TRUE, "node" = "naval_mines"),
	"SM" = list("name" = "magnetic sweep reel", "path" = /obj/structure/mine_sweep/magnetic, "cost" = list("steel" = 10), "load" = 0.5, "bolted" = TRUE, "node" = "magnetic_mines"),
	"DG" = list("name" = "degaussing coil", "path" = /obj/structure/degaussing_coil, "cost" = list("steel" = 15), "load" = 0.5, "bolted" = TRUE, "node" = "magnetic_mines"),
)
	return table

// Her decks off the main deck, by level (her main deck is level 0). A deck
// above stands on the level below it, her hold under her hull. "floor" is
// what each tile of it is laid with, and what that costs.
var/global/list/ship_draught_decks = ship_draught_decks_table()
/// Returns the table of extra decks a draught can have, with names and costs.
/proc/ship_draught_decks_table()
	return list(
	// Each deck rests on the one before it toward her main deck, so a code
	// lists them in this order: down from her hold, then up from her deck.
	"-1" = list("name" = "hold", "floor" = "s", "cost" = list("steel" = 1)),
	"-2" = list("name" = "deck under her hold", "floor" = "s", "cost" = list("steel" = 1)),
	"-3" = list("name" = "lowest deck", "floor" = "s", "cost" = list("steel" = 1)),
	"1" = list("name" = "deck above", "floor" = "w", "cost" = list("wood" = 2)),
	"2" = list("name" = "second deck above", "floor" = "w", "cost" = list("wood" = 2)),
	"3" = list("name" = "third deck above", "floor" = "w", "cost" = list("wood" = 2)),
)


/datum/ship_draught
	var/name = "ship"
	// "x,y" = list(floor key, piece key or null, piece dir, upper deck TRUE/FALSE)
	var/list/cells = list()
	// Her other decks: level text = list("x,y" = list(piece key or null, piece dir)).
	// Deck "1" is the same tiles as the cells' upper flags.
	var/list/decks = list()

/// Returns the main deck cell at x, y, or null.
/datum/ship_draught/proc/cell(x, y)
	return cells["[x],[y]"]

// Lays (or changes) the floor of a tile. Returns FALSE for an unknown floor
// or a tile off the sheet.
/// Sets the floor kind at x, y on the sheet. Returns TRUE on success.
/datum/ship_draught/proc/set_floor(x, y, floor)
	if (!ship_draught_floors()[floor] || !ship_draught_on_sheet(x, y))
		return FALSE
	var/list/C = cell(x, y)
	if (C)
		C[1] = floor
	else
		cells["[x],[y]"] = list(floor, null, NORTH, FALSE)
	return TRUE

// Stands a piece on a floored tile (null clears it).
/// Places a piece facing piece_dir on the main deck cell at x, y. Returns TRUE on success.
/datum/ship_draught/proc/set_piece(x, y, piece, piece_dir = NORTH)
	var/list/C = cell(x, y)
	if (!C || (piece && !ship_draught_pieces()[piece]) || !(piece_dir in cardinal))
		return FALSE
	C[2] = piece
	C[3] = piece_dir
	return TRUE

/// Adds or removes an upper deck tile at x, y. Returns TRUE on success.
/datum/ship_draught/proc/set_upper(x, y, state)
	return set_deck(1, x, y, state)

// The level a deck tile on level rests on: her main deck for the hold and
// the deck above, the next deck toward her main deck for any other.
/// Returns the deck level that supports the given deck level, or 0.
/proc/ship_draught_support(level)
	return level > 1 ? level - 1 : (level < -1 ? level + 1 : 0)

/// Returns her deck levels other than the main deck as numbers, lowest first.
/proc/ship_draught_levels()
	var/list/out = list()
	for (var/level in ship_draught_decks)
		var/n = text2num(level)
		var/i = 1
		while (i <= out.len && out[i] < n)
			i++
		out.Insert(i, n)
	return out

/// Returns the display name of a deck level, or null if unknown.
/proc/ship_draught_level_name(level)
	if (!level)
		return "main deck"
	var/list/L = ship_draught_decks["[level]"]
	return L ? L["name"] : null

// The tile of level at x,y: a main-deck cell, or list(piece, dir) on another
// deck, or null.
/// Returns the cell at x, y on the given deck level, or null.
/datum/ship_draught/proc/deck_cell(level, x, y)
	if (!level)
		return cell(x, y)
	var/list/L = decks["[level]"]
	return L ? L["[x],[y]"] : null

// Lays (state TRUE) or takes up a tile of a deck off her main deck. It must
// stand over a tile of the level it rests on. Taking one up takes up what
// stands on it, and the deck above it there.
/// Adds or removes a tile at x, y on a deck level. Returns TRUE on success.
/datum/ship_draught/proc/set_deck(level, x, y, state)
	if (!ship_draught_decks["[level]"])
		return FALSE
	var/key = "[x],[y]"
	var/list/L = decks["[level]"]
	if (!state)
		if (L)
			L -= key
			if (!L.len)
				decks -= "[level]"
		if (level == 1)
			var/list/C = cell(x, y)
			if (C)
				C[4] = FALSE
		// What rests on it goes too: the deck above a deck above, the deck under a deck below.
		if (level > 0)
			set_deck(level + 1, x, y, FALSE)
		else
			set_deck(level - 1, x, y, FALSE)
		return TRUE
	if (!deck_cell(ship_draught_support(level), x, y))
		return FALSE
	if (!L)
		L = list()
		decks["[level]"] = L
	if (!L[key])
		L[key] = list(null, NORTH)
	if (level == 1)
		var/list/C = cell(x, y)
		C[4] = TRUE
	return TRUE

// Stands a piece on a deck tile off her main deck (null clears it). Only the
// pieces marked "decks" go there, and nothing climbs above her top deck.
/// Places a piece on a tile of a deck above or below the main deck. Returns TRUE on success.
/datum/ship_draught/proc/set_deck_piece(level, x, y, piece, piece_dir = NORTH)
	var/list/D = deck_cell(level, x, y)
	if (!level || !D || !(piece_dir in cardinal))
		return FALSE
	if (piece)
		var/list/P = ship_draught_pieces()[piece]
		if (!P || !P["decks"] || (P["ladder"] && level != -1 && !ship_draught_decks["[level + 1]"]))
			return FALSE
	D[1] = piece
	D[2] = piece_dir
	return TRUE

/// Clears the main deck cell at x, y and the tiles of every deck above it.
/datum/ship_draught/proc/clear(x, y)
	cells -= "[x],[y]"
	for (var/level in decks.Copy())
		set_deck(text2num(level), x, y, FALSE)

// Tiles of a deck off her main deck.
/// Returns the number of tiles on the given deck level.
/datum/ship_draught/proc/deck_tiles(level)
	var/list/L = decks["[level]"]
	return L ? L.len : 0

// Tiles of every deck but her main one.
/// Returns the number of tiles on all decks other than the main deck.
/datum/ship_draught/proc/other_deck_tiles()
	. = 0
	for (var/level in decks)
		var/list/L = decks[level]
		. += L.len

/// Returns the number of main deck hull tiles.
/datum/ship_draught/proc/hull_tiles()
	return cells.len

/// Returns the number of tiles on the first deck above.
/datum/ship_draught/proc/upper_tiles()
	return deck_tiles(1)

// How many tiles wide she is at her narrowest, along or across her: no more
// decks above or below her main deck than that, or she would roll over (the
// same rule as adding a storey at her berth, hull_storey_upgrade.dm).
/// Returns how many tiles wide the drawn hull is at its narrowest.
/datum/ship_draught/proc/beam()
	var/list/xs = list()
	var/list/ys = list()
	for (var/key in cells)
		var/list/xy = splittext(key, ",")
		xs[xy[1]] = TRUE
		ys[xy[2]] = TRUE
	return max(1, min(xs.len, ys.len))

/// Returns her highest deck level drawn (above: TRUE) or lowest (FALSE), 0 for none.
/datum/ship_draught/proc/deck_extent(above)
	. = 0
	for (var/level in decks)
		var/n = text2num(level)
		if (above ? n > . : n < .)
			. = n

// How many of piece she carries, on every deck.
/// Returns how many of the given piece appear anywhere in the draught.
/datum/ship_draught/proc/piece_count(piece)
	. = 0
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2] == piece)
			.++
	for (var/level in decks)
		var/list/L = decks[level]
		for (var/key in L)
			var/list/T = L[key]
			if (T[1] == piece)
				.++

// The tiles that carry a helm, as "x,y" keys.
// Her masts, with or without a crow's nest.
/// Returns the number of masts in the draught.
/datum/ship_draught/proc/mast_count()
	return piece_count("M") + piece_count("N")

// What her sails push on a reach: her masts, and half a mast for each jib.
/// Returns the total sail thrust of the draught.
/datum/ship_draught/proc/sail_push()
	return (mast_count() + piece_count("J") * 0.5) * CRAFT_SAIL_THRUST

/// Returns the cell keys that hold a helm piece.
/datum/ship_draught/proc/helms()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2])
			var/list/P = ship_draught_pieces()[C[2]]
			if (P["helm"])
				. += key

// list(min x, min y, max x, max y), or null when nothing is drawn.
/// Returns the bounding box of the drawn hull cells, or null when empty.
/datum/ship_draught/proc/extent()
	if (!cells.len)
		return null
	var/list/B = null
	for (var/key in cells)
		var/list/xy = splittext(key, ",")
		var/x = text2num(xy[1])
		var/y = text2num(xy[2])
		if (!B)
			B = list(x, y, x, y)
		else
			B[1] = min(B[1], x)
			B[2] = min(B[2], y)
			B[3] = max(B[3], x)
			B[4] = max(B[4], y)
	return B

// TRUE when every tile is joined edge to edge with every other.
/// Returns TRUE when the hull cells form one connected piece.
/datum/ship_draught/proc/joined()
	if (!cells.len)
		return FALSE
	var/list/parts = ship_draught_parts(cells)
	return parts.len == 1

// The pieces a set of "x,y" keys falls into, joined edge to edge: a list of
// lists of keys.
/// Returns the list of connected groups of tiles.
/proc/ship_draught_parts(list/tiles)
	. = list()
	var/list/found = list()
	for (var/start in tiles)
		if (found[start])
			continue
		var/list/part = list(start)
		found[start] = TRUE
		var/i = 1
		while (i <= part.len)
			var/list/xy = splittext(part[i], ",")
			i++
			var/x = text2num(xy[1])
			var/y = text2num(xy[2])
			for (var/next in list("[x + 1],[y]", "[x - 1],[y]", "[x],[y + 1]", "[x],[y - 1]"))
				if (tiles[next] && !found[next])
					found[next] = TRUE
					part += next
		. += list(part)

// The ladders drawn with no clear tile of deck above them:
// list(list(level, "x,y")).
/// Returns the ladders that lead nowhere.
/datum/ship_draught/proc/nowhere_ladders()
	. = list()
	var/list/levels = list(0)
	for (var/level in ship_draught_decks)
		levels += text2num(level)
	for (var/level in levels)
		var/list/tiles = level ? decks["[level]"] : cells
		if (!tiles)
			continue
		for (var/key in tiles)
			var/list/C = tiles[key]
			if ((level ? C[1] : C[2]) != "X")
				continue
			var/list/xy = splittext(key, ",")
			if (!ladder_leads(level, text2num(xy[1]), text2num(xy[2])))
				. += list(list(level, key))

// TRUE when a ladder on level at x,y has a clear tile of deck above it.
/// Returns TRUE when a ladder at the given level and x, y leads to a deck above.
/datum/ship_draught/proc/ladder_leads(level, x, y)
	var/up = level + 1
	var/list/above = deck_cell(up, x, y)
	// A main-deck cell keeps its piece second, a deck tile first.
	return above && !above[up ? 1 : 2]

// The tiles of a deck above (level 1 or more) with no wall or pillar on the
// level below near enough to carry them, as "x,y" keys. A hand-built roof
// needs the same (building_roof_error()).
/// Returns the tiles on the given deck level that have no support below.
/datum/ship_draught/proc/unsupported_deck_tiles(level)
	. = list()
	var/list/tiles = decks["[level]"]
	if (!tiles || level < 1)
		return
	var/below = level - 1
	var/list/base = below ? decks["[below]"] : cells
	var/list/supports = list()
	for (var/key in base)
		var/list/C = base[key]
		var/piece = below ? C[1] : C[2]
		var/list/P = piece ? ship_draught_pieces()[piece] : null
		if (P && P["carries"])
			var/list/xy = splittext(key, ",")
			supports += list(list(text2num(xy[1]), text2num(xy[2]), P["carries"]))
	for (var/key in tiles)
		var/list/xy = splittext(key, ",")
		var/x = text2num(xy[1])
		var/y = text2num(xy[2])
		var/held = FALSE
		for (var/list/S in supports)
			if (max(abs(S[1] - x), abs(S[2] - y)) <= S[3])
				held = TRUE
				break
		if (!held)
			. += key

// The parts of each deck off her main deck that no drawn ladder reaches:
// level text = list of parts, each a list of "x,y" keys.
/// Returns the decks that cannot be reached by a ladder.
/datum/ship_draught/proc/unreached_decks()
	. = list()
	for (var/level in ship_draught_decks)
		var/list/tiles = decks[level]
		if (!tiles)
			continue
		var/n = text2num(level)
		// A hold is climbed out of from itself; a deck above is climbed to
		// from the level below.
		var/from = n < 0 ? n : ship_draught_support(n)
		var/list/unreached = list()
		for (var/list/part in ship_draught_parts(tiles))
			var/reached = FALSE
			for (var/key in part)
				var/list/xy = splittext(key, ",")
				var/x = text2num(xy[1])
				var/y = text2num(xy[2])
				var/list/F = deck_cell(from, x, y)
				if (F && (from ? F[1] : F[2]) == "X" && ladder_leads(from, x, y))
					reached = TRUE
					break
			if (!reached)
				unreached += list(part)
		if (unreached.len)
			.[level] = unreached

// Why she could not be commissioned as drawn; an empty list when she could.
// The checks themselves are design checks of kind "ship" (draught_checks.dm).
/// Returns the list of design problems that stop the draught being built.
/datum/ship_draught/proc/problems()
	return design_errors("ship", src)

// Everything the checks find: errors, warnings and advice. The caller owns
// the report.
/// Returns a report of the draught's design checks.
/datum/ship_draught/proc/check_design()
	return design_report("ship", src)

/// Returns TRUE when the draught has no problems.
/datum/ship_draught/proc/buildable()
	var/list/P = problems()
	return !P.len

// What building her takes: material = amount.
/// Returns the total material cost of the draught as an assoc list.
/datum/ship_draught/proc/costs()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/F = ship_draught_floors()[C[1]]
		ship_draught_add_cost(., F["cost"])
		if (C[2])
			var/list/P = ship_draught_pieces()[C[2]]
			ship_draught_add_cost(., P["cost"])
	for (var/level in decks)
		var/list/L = decks[level]
		var/list/deck = ship_draught_decks[level]
		for (var/key in L)
			var/list/D = L[key]
			ship_draught_add_cost(., deck["cost"])
			if (D[1])
				var/list/P = ship_draught_pieces()[D[1]]
				ship_draught_add_cost(., P["cost"])
	for (var/list/side in gunwale_sides())
		var/list/C = cells[side[1]]
		ship_draught_add_cost(., C[1] == "s" ? list("steel" = 2) : list("wood" = 2))

// The open sides of her deck as drawn, which get a gunwale (a steel bulwark on
// steel floor) when she is built: list(list(sheet key, sheet direction)).
// Small craft get none, and a tile with a wall, door or window is closed.
/// Returns the open sides of the hull that need a gunwale.
/datum/ship_draught/proc/gunwale_sides()
	. = list()
	if (cells.len <= HULL_SMALL_MAX_TILES)
		return
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2] in list("W", "D", "G", "V", "I"))
			continue // a wall, door or window fills the tile
		var/list/xy = splittext(key, ",")
		var/x = text2num(xy[1])
		var/y = text2num(xy[2])
		for (var/d in cardinal)
			if ((C[2] in list("Y", "GP", "GS")) && C[3] == d)
				continue // her gangway or gun port closes that side
			if (!cell(x + (d == EAST ? 1 : d == WEST ? -1 : 0), y + (d == NORTH ? 1 : d == SOUTH ? -1 : 0)))
				. += list(list(key, d))

/// Returns the cost of the draught as readable text.
/datum/ship_draught/proc/costs_text()
	var/list/C = costs()
	var/list/parts = list()
	for (var/material in C)
		parts += "[C[material]] [material]"
	return parts.len ? english_list(parts) : "nothing"

// What stands on her decks weighs, in tiles of hull.
/// Returns the total load of the pieces on the draught.
/datum/ship_draught/proc/load()
	. = 0
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2])
			. += ship_draught_piece_load(ship_draught_pieces()[C[2]])
	for (var/level in decks)
		var/list/L = decks[level]
		for (var/key in L)
			var/list/D = L[key]
			if (D[1])
				. += ship_draught_piece_load(ship_draught_pieces()[D[1]])

// What a piece weighs aboard, as hull_load() weighs it built: an internal
// engine by the size the slipway builds it, a fuel tank full.
/// Returns the load of piece P (a row of ship_draught_pieces()) in tiles of hull.
/proc/ship_draught_piece_load(list/P)
	if (!P)
		return 0
	if (P["drive"] == "engine" && P["cc"])
		return engine_hull_load(P["cc"])
	. = P["load"]
	if (P["tank"])
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = P["path"]
		. += liquid_hull_load(initial(K.volume))

/// Returns the size class of the draught: small craft, boat or ship.
/datum/ship_draught/proc/size_class()
	if (cells.len <= HULL_SMALL_MAX_TILES)
		return HULL_CLASS_SMALL
	if (cells.len <= HULL_BOAT_MAX_TILES)
		return HULL_CLASS_BOAT
	return HULL_CLASS_SHIP

/// Returns the name of the draught's size class.
/datum/ship_draught/proc/size_class_name()
	switch (size_class())
		if (HULL_CLASS_SMALL)
			return "small craft"
		if (HULL_CLASS_BOAT)
			return "boat"
	return "ship"

// What she carries free: her fittings up to this weigh nothing extra.
/// Returns the burden the hull can carry, from its tile count.
/datum/ship_draught/proc/burden()
	return cells.len * DRAUGHT_BURDEN_PER_TILE

// What her drives push against, empty of cargo and crew: her tiles, and the
// weight of her fittings past her burden (small craft carry theirs free).
/// Returns the total mass of the draught from its floors and decks.
/datum/ship_draught/proc/mass()
	. = 0
	// Her floors by what they are made of, as a hull afloat counts them
	// (hull_weight.dm): her decks above are planked and her hold is plated.
	for (var/key in cells)
		var/list/C = cells[key]
		. += hull_material_weight(C[1] == "s" ? "steel" : "wood")
	for (var/level in decks)
		var/list/L = decks[level]
		. += L.len * hull_material_weight(text2num(level) < 0 ? "steel" : "wood")
	. = max(1, round(., 0.1))
	if (size_class() != HULL_CLASS_SMALL)
		. += max(0, round(load() - burden()))

// The best telegraph step her masts make on a reach, her benches manned, and
// both together (VESSEL_SPEED_SLOW when nothing makes more: she can be poled).
/// Returns the speed step the draught reaches under sail alone.
/datum/ship_draught/proc/sail_step()
	var/push = sail_push()
	return push / mass() >= CRAFT_THRUST_HALF ? VESSEL_SPEED_HALF : VESSEL_SPEED_SLOW

/// Returns the speed step the draught reaches under oars alone.
/datum/ship_draught/proc/oar_step()
	var/push = piece_count("R") * CRAFT_OAR_THRUST
	if (push / mass() >= CRAFT_THRUST_FULL)
		return VESSEL_SPEED_FULL
	return push / mass() >= CRAFT_THRUST_HALF ? VESSEL_SPEED_HALF : VESSEL_SPEED_SLOW

// What her engines push with every fire lit, against her mass, like her
// drives afloat (hull_drives.dm).
/// Returns the total engine thrust of the draught.
/datum/ship_draught/proc/engine_push()
	. = 0
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2])
			continue
		var/list/P = ship_draught_pieces()[C[2]]
		if (P["drive"] != "engine")
			continue
		. += ship_draught_engine_power(P)

// What an engine piece puts out at full power: a steam engine with every
// fire lit, an internal engine at the size the slipway builds it.
/// Returns the full power of engine piece P (a row of ship_draught_pieces()).
/proc/ship_draught_engine_power(list/P)
	if (!P || P["drive"] != "engine")
		return 0
	var/obj/structure/engine/E = P["path"]
	. = max(0, initial(E.maxpower))
	if (P["cc"])
		. = round(. * P["cc"] / 1000, 0.1)

// The engine pieces on her main deck, as piece keys (each key once).
/// Returns the distinct engine piece keys drawn on the draught.
/datum/ship_draught/proc/engine_kinds()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2] || (C[2] in .))
			continue
		var/list/P = ship_draught_pieces()[C[2]]
		if (P && P["drive"] == "engine")
			. += C[2]

// "steam" when every engine drawn is a steam engine, else "engines".
/// Returns the word the summary uses for her engines.
/datum/ship_draught/proc/engine_word()
	var/list/kinds = engine_kinds()
	return (kinds.len == 1 && kinds[1] == "E") ? "Steam" : "Engines"

/// Returns the speed step the draught reaches under engines.
/datum/ship_draught/proc/engine_step()
	var/push = engine_push()
	if (push / mass() >= CRAFT_THRUST_FULL)
		return VESSEL_SPEED_FULL
	return push / mass() >= CRAFT_THRUST_HALF ? VESSEL_SPEED_HALF : VESSEL_SPEED_SLOW

/// Returns the best speed step the draught reaches with all drives.
/datum/ship_draught/proc/best_step()
	var/oars = piece_count("R") * CRAFT_OAR_THRUST + engine_push()
	var/all = oars + sail_push()
	if (oars / mass() >= CRAFT_THRUST_FULL)
		return VESSEL_SPEED_FULL
	return all / mass() >= CRAFT_THRUST_HALF ? VESSEL_SPEED_HALF : VESSEL_SPEED_SLOW

// A ship with masts wants weight low in her (hull_load.dm): TRUE when her
// fittings alone are not enough, so she sails crank until she is ballasted.
/// Returns the ballast a masted ship wants for stability, or 0.
/datum/ship_draught/proc/wants_ballast()
	var/masts = mast_count()
	if (size_class() != HULL_CLASS_SHIP || !masts)
		return 0
	return max(0, round(cells.len * DRAUGHT_BALLAST_PER_MAST * masts - load(), 0.1))

/// Returns the name of a speed step, such as full ahead.
/proc/ship_draught_step_name(step)
	switch (step)
		if (VESSEL_SPEED_FULL)
			return "full ahead"
		if (VESSEL_SPEED_HALF)
			return "half ahead"
	return "slow ahead"

/// Returns an HTML summary of the draught's size, cost and performance.
/datum/ship_draught/proc/summary_text()
	var/list/lines = list()
	lines += "<b>[name]</b>: [cells.len] tile\s of hull[decks_text()], a [size_class_name()], bow to the top of the sheet."
	if (!cells.len)
		return jointext(lines, "<br>")
	lines += "Building her takes [costs_text()]."
	var/masts = mast_count() + piece_count("J")
	var/benches = piece_count("R")
	var/engines = engine_push()
	var/list/drives = list()
	if (masts)
		drives += "under sail on a reach: [ship_draught_step_name(sail_step())]"
	if (benches)
		drives += "with every bench manned: [ship_draught_step_name(oar_step())]"
	if (engines)
		drives += "[engine_word() == "Steam" ? "under steam with every fire lit" : "with every engine at full power"]: [ship_draught_step_name(engine_step())]"
	if ((masts ? 1 : 0) + (benches ? 1 : 0) + (engines ? 1 : 0) > 1)
		drives += "with all of them: [ship_draught_step_name(best_step())]"
	if (drives.len)
		lines += "Empty, she should make [jointext(drives, "; ")]."
	lines += figure_lines()
	var/datum/design_report/R = check_design()
	if (R.blocked())
		lines += "<span class='warning'>Not ready to build:</span>"
	else
		lines += "As drawn she can be built and commissioned."
	lines += R.chat_lines()
	qdel(R)
	return jointext(lines, "<br>")

// " and 12 of deck above and 20 of hold", or "" for a single deck.
/// Returns text listing the tiles on each extra deck.
/datum/ship_draught/proc/decks_text()
	. = ""
	for (var/level in ship_draught_decks)
		var/n = deck_tiles(text2num(level))
		if (n)
			. += " and [n] of [ship_draught_decks[level]["name"]]"

// The same summary as fields, for the designer window to lay out:
// what summary_text() says, nothing reckoned twice.
/// Returns the draught's summary as a list for the designer window.
/datum/ship_draught/proc/summary_data()
	var/upper = other_deck_tiles()
	var/masts = mast_count() + piece_count("J")
	var/benches = piece_count("R")
	var/list/cost_parts = list()
	var/list/deck_rows = list()
	for (var/level in ship_draught_decks)
		var/n = deck_tiles(text2num(level))
		if (n)
			deck_rows += list(list(ship_draught_decks[level]["name"], n))
	var/list/drives = list()
	if (cells.len)
		var/list/C = costs()
		for (var/material in C)
			cost_parts += "[C[material]] [material]"
		if (masts)
			drives += list(list("Sail", ship_draught_step_name(sail_step())))
		if (benches)
			drives += list(list("Oars", ship_draught_step_name(oar_step())))
		var/engines = engine_push()
		if (engines)
			drives += list(list(engine_word(), ship_draught_step_name(engine_step())))
		if ((masts ? 1 : 0) + (benches ? 1 : 0) + (engines ? 1 : 0) > 1)
			drives += list(list("All", ship_draught_step_name(best_step())))
	var/datum/design_report/R = check_design()
	var/list/checks = R.data()
	qdel(R)
	return list(
		"name" = name,
		"tiles" = cells.len,
		"max_tiles" = SHIP_DRAUGHT_MAX_TILES,
		"upper" = upper,
		"decks" = deck_rows,
		"max_deck" = SHIP_DRAUGHT_MAX_DECK,
		"class" = size_class_name(),
		"costs" = cost_parts,
		"drives" = drives,
		"masts" = masts,
		"gunwales" = length(gunwale_sides()),
		"ballast" = cells.len ? wants_ballast() : 0,
		"figures" = figures(),
		"problems" = problems(),
		"checks" = checks,
	)

// ---- Design codes ----

/// Returns the draught encoded as a shareable design code.
/datum/ship_draught/proc/to_code()
	var/list/B = extent()
	var/list/tiles = list()
	for (var/key in cells)
		var/list/C = cells[key]
		var/list/xy = splittext(key, ",")
		var/x = text2num(xy[1]) - (B ? B[1] : 0)
		var/y = text2num(xy[2]) - (B ? B[2] : 0)
		tiles += "[x],[y],[C[1]],[C[2] ? C[2] : "-"],[C[3]],[C[4] ? 1 : 0]"
	var/list/others = list()
	var/plain = TRUE
	// Level by level, each in the order of her hull tiles, so a draught read
	// back writes the same code.
	for (var/level in ship_draught_decks)
		var/list/L = decks[level]
		if (!L)
			continue
		for (var/key in cells)
			var/list/D = L[key]
			if (!D)
				continue
			var/list/xy = splittext(key, ",")
			others += "[level],[text2num(xy[1]) - B[1]],[text2num(xy[2]) - B[2]],[D[1] ? D[1] : "-"],[D[2]]"
			if (level != "1" || D[1])
				plain = FALSE
	// A draught whose only other deck is a bare deck above says it all in
	// the upper flags, and keeps to the first format.
	if (plain)
		return "C13SHIP/1/[ship_draught_code_name(name)]/[jointext(tiles, ";")]"
	return "C13SHIP/2/[ship_draught_code_name(name)]/[jointext(tiles, ";")]/[jointext(others, ";")]"

// A name as a code field: "_" for spaces, no "/" or ";".
/// Returns the cleaned name with underscores for use in a design code.
/proc/ship_draught_code_name(text)
	text = ship_draught_clean_name(text)
	return replacetext(text, " ", "_")

/// Returns a sanitized ship name, or a default when invalid.
/proc/ship_draught_clean_name(text)
	if (!istext(text))
		return "ship"
	text = replacetext(replacetext(replacetext(text, "/", " "), ";", " "), ",", " ")
	text = trim(sanitize(copytext(text, 1, DRAUGHT_NAME_MAX + 1)))
	return length(text) ? text : "ship"

/// Returns TRUE when x, y lie on the draught sheet.
/proc/ship_draught_on_sheet(x, y)
	return isnum(x) && isnum(y) && x == round(x) && y == round(y) && x >= 0 && y >= 0 && x < SHIP_DRAUGHT_SIDE && y < SHIP_DRAUGHT_SIDE

// A draught from a code, or null when the code is not a working ship code.
/// Decodes a design code into a ship draught, or null when invalid.
/proc/ship_draught_from_code(code)
	var/list/F = design_code_fields(code, "SHIP", DESIGN_CODE_SHIP_MAX)
	if (!F)
		F = design_code_fields(code, "SHIP", DESIGN_CODE_SHIP_MAX, 2)
		if (!F || F.len != 3)
			return null
	else if (F.len != 2)
		return null
	var/datum/ship_draught/D = new
	D.name = ship_draught_clean_name(replacetext(F[1], "_", " "))
	var/list/tiles = length(F[2]) ? splittext(F[2], ";") : list()
	if (tiles.len > SHIP_DRAUGHT_MAX_TILES)
		qdel(D)
		return null
	for (var/tile in tiles)
		var/list/T = splittext(tile, ",")
		if (T.len != 6)
			qdel(D)
			return null
		var/x = text2num(T[1])
		var/y = text2num(T[2])
		var/piece_dir = text2num(T[5])
		if (D.cell(x, y) || !D.set_floor(x, y, T[3]) || !(T[6] in list("0", "1")))
			qdel(D)
			return null
		if (!D.set_piece(x, y, T[4] == "-" ? null : T[4], piece_dir))
			qdel(D)
			return null
		D.set_upper(x, y, T[6] == "1")
	if (F.len < 3)
		return D
	// Her other decks, in the order of the deck table so each tile finds the
	// one it rests on.
	var/list/others = length(F[3]) ? splittext(F[3], ";") : list()
	if (others.len > SHIP_DRAUGHT_MAX_DECK)
		qdel(D)
		return null
	var/list/by_level = list()
	for (var/tile in others)
		var/list/T = splittext(tile, ",")
		if (T.len != 5 || !ship_draught_decks[T[1]])
			qdel(D)
			return null
		if (!by_level[T[1]])
			by_level[T[1]] = list()
		by_level[T[1]] += list(T)
	for (var/level in ship_draught_decks)
		var/n = text2num(level)
		for (var/list/T in by_level[level])
			var/x = text2num(T[2])
			var/y = text2num(T[3])
			if (!D.set_deck(n, x, y, TRUE) || !D.set_deck_piece(n, x, y, T[4] == "-" ? null : T[4], text2num(T[5])))
				qdel(D)
				return null
	return D

/// Adds the costs in cost into the list into.
/proc/ship_draught_add_cost(list/into, list/cost)
	for (var/material in cost)
		into[material] = (into[material] ? into[material] : 0) + cost[material]

// ---- Drawing a ship afloat ----

// The piece key for what stands on T, or null. helm is the tiller that
// steers her: any other tiller on her deck is left off, as one sheet shows
// one helm.
/// Returns the draught piece and direction found on turf T, or null.
/proc/ship_draught_piece_on(turf/T, obj/structure/hull_tiller/helm, storey = 0)
	// A mast with a crow's nest fitted by hand draws as one.
	for (var/obj/structure/vehicleparts/movement/sail/S in T) // any storey: the storey is checked in the loop
		if (S.crows_nest && ship_draught_piece_storey(S) == storey)
			return list("N", S.dir)
	for (var/key in ship_draught_pieces())
		var/list/P = ship_draught_pieces()[key]
		var/path = P["path"]
		for (var/atom/movable/M in T) // any storey: the storey is checked in the loop
			if (M.type != path || ship_draught_piece_storey(M) != storey)
				continue
			if (istype(M, /obj/structure/hull_tiller) && M != helm)
				continue
			return list(key, M.dir)
	// Close kin of a piece draw as that piece.
	for (var/atom/movable/M in T) // any storey: a hull or vehicle carries its whole tile
		if (istype(M, /obj/structure/hull_tiller) && M != helm)
			continue
		if (istype(M, /obj/structure/loft) || ship_draught_piece_storey(M) != storey)
			continue
		// A way up from this deck to the one over it: a deck ladder, or a
		// deck hatch seen from her hold.
		if (istype(M, /obj/structure/loft_stairs) && !istype(M, /obj/structure/cargo_hatch))
			return list("X", NORTH)
		if (istype(M, /obj/covers))
			var/obj/covers/W = M
			if (W.wall)
				return list("W", M.dir)
			continue
		if (istype(M, /obj/structure/simple_door))
			return list("D", M.dir)
		if (istype(M, /obj/structure/window_frame))
			return list("G", M.dir)
		if (istype(M, /obj/structure/closet/crate))
			return list("C", M.dir)
		if (istype(M, /obj/structure/railing/built/gunwale/bulwark/gun_port))
			return list("GS", M.dir)
		if (istype(M, /obj/structure/railing/built/gunwale/gun_port))
			return list("GP", M.dir)
		if (istype(M, /obj/structure/cargo_hatch))
			return list("CH", NORTH)
		if (istype(M, /obj/structure/railing/built/gunwale/bulwark/gangway))
			return list("Y", M.dir)
		if (istype(M, /obj/structure/multiz/ladder/up))
			return list("X", NORTH)
	return null

// Her decks are storeys of her own tiles (naval/hull_storeys.dm): a piece
// is drawn on the deck it stands on. A ladder or hatch is drawn on the deck it
// climbs up from (her hold for a deck hatch); a cargo hatch lies in her deck.
/// Returns the storey of her deck that movable M is drawn on.
/proc/ship_draught_piece_storey(atom/movable/M)
	if (istype(M, /obj/structure/cargo_hatch))
		return 0
	if (istype(M, /obj/structure/loft_stairs))
		var/obj/structure/loft_stairs/S = M
		return S.from_storey < 0 || S.storey > 0 ? min(S.from_storey, S.storey) : S.storey
	return storey_of(M)

// Her lines with her bow to the top of the sheet, or the reason she cannot
// be drawn.
/// Surveys the hull at the tiller into a draught and returns it, or a refusal text.
/proc/ship_draught_survey(obj/structure/hull_tiller/tiller)
	if (!tiller || !tiller.craft)
		return "Only a commissioned hull can have her lines drawn."
	var/datum/craft/craft = tiller.craft
	var/datum/craft_body/built/B = craft.body
	if (!istype(B) || !B.placed())
		return "She is not afloat."
	var/angle = craft_turn_angle(B.dir, NORTH)
	var/uz = B.upper_z()
	var/tz = B.top_z()
	var/lz = B.lower_z()
	var/list/turned = list()
	var/minx = 0
	var/miny = 0
	var/maxx = 0
	var/maxy = 0
	for (var/list/O in B.offsets)
		var/list/R = ship_draught_bow_up(O[1], O[2], B.dir)
		turned += list(R)
		minx = min(minx, R[1])
		miny = min(miny, R[2])
		maxx = max(maxx, R[1])
		maxy = max(maxy, R[2])
	if (maxx - minx >= SHIP_DRAUGHT_SIDE || maxy - miny >= SHIP_DRAUGHT_SIDE)
		return "She is too long to draw on one sheet: a sheet is at most [SHIP_DRAUGHT_SIDE] tiles each way."
	var/datum/ship_draught/D = new
	D.name = ship_draught_clean_name(craft.name)
	for (var/i = 1, i <= B.offsets.len, i++)
		var/list/O = B.offsets[i]
		var/list/R = turned[i]
		var/turf/T = locate(B.px + O[1], B.py + O[2], B.z)
		if (!T)
			continue
		var/x = R[1] - minx
		var/y = R[2] - miny
		D.set_floor(x, y, (locate(/obj/covers/steelplating) in T) ? "s" : "w")
		var/list/piece = ship_draught_piece_on(T, tiller)
		if (piece)
			D.set_piece(x, y, piece[1], (piece[2] in cardinal) ? turn(piece[2], angle) : NORTH)
		var/turf/U = B.upper_deck_cell(T, uz)
		D.survey_deck(1, x, y, U, angle)
		D.survey_deck(2, x, y, B.upper_deck_cell(U, tz), angle)
		D.survey_deck(-1, x, y, B.lower_deck_cell(T, lz), angle)
		// Her decks as storeys of this tile.
		for (var/key in ship_draught_decks)
			var/level = text2num(key)
			if (loft_at(T, level))
				D.survey_deck(level, x, y, T, angle, level)
	return D

// Draws tile U of one of her other decks (null for none) at x,y, with what
// stands on it when it may stand on that deck.
/// Copies the tile and piece at turf U into the deck level at x, y, rotated by angle.
/datum/ship_draught/proc/survey_deck(level, x, y, turf/U, angle, storey = 0)
	if (!U || !set_deck(level, x, y, TRUE))
		return
	var/list/piece = ship_draught_piece_on(U, null, storey)
	if (piece)
		set_deck_piece(level, x, y, piece[1], (piece[2] in cardinal) ? turn(piece[2], angle) : NORTH)

// An offset of a hull whose bow points to heading, as it lies with her bow to
// the north.
/// Returns the offset dx, dy rotated so the bow points up for the given heading.
/proc/ship_draught_bow_up(dx, dy, heading)
	switch (heading)
		if (EAST)
			return list(-dy, dx)
		if (SOUTH)
			return list(-dx, -dy)
		if (WEST)
			return list(dy, -dx)
	return list(dx, dy)

// ---- The sheet ----

/obj/item/ship_draught
	name = "design sheet"
	desc = "A sheet of drawing paper for planning a build tile by tile: a ship, submarine, vehicle, plane, airship, train, railway, station, rocket, harbor, contraption, house or waterworks."
	icon = 'icons/obj/items.dmi'
	icon_state = "blueprints"
	w_class = ITEM_SIZE_SMALL
	flammable = TRUE
	// Saved: the draught as its design code.
	var/draught_code = ""

// A sheet saved under its old name ("ship's draught") takes the new one.
/obj/item/ship_draught/after_load()
	..()
	if (findtext(name, "ship's draught") == 1)
		name = draught_code ? replacetext(name, "ship's draught", "ship sheet") : initial(name)

// A sketch (design_sketches.dm) is a sheet kept in its owner's notes rather
// than in a hand. These answer for either: whether H may draw on it, whether
// it counts as held, and whether it can be used on the ground (it cannot).
/// Returns TRUE when H is working on this sheet as a sketch. FALSE by default.
/obj/item/ship_draught/proc/sketch_for(mob/H)
	return FALSE

/// Returns TRUE when H can reach this sheet, as a sketch or holding it.
/obj/item/ship_draught/proc/in_reach(mob/H)
	return sketch_for(H) || loc == H

/// Returns TRUE when H is sketching on this sheet or holds it in hand.
/obj/item/ship_draught/proc/in_hand(mob/living/human/H)
	return sketch_for(H) || (istype(H) && loc == H && (H.get_active_hand() == src || H.get_inactive_hand() == src))

/// Returns TRUE when sketching by H is refused. FALSE by default.
/obj/item/ship_draught/proc/sketch_refused(mob/H)
	return FALSE

/// Returns the ship draught decoded from this sheet, or null when blank.
/obj/item/ship_draught/proc/draught()
	return draught_code ? ship_draught_from_code(draught_code) : null

// The name of the ship drawn on the sheet, or null when it is blank.
/// Returns the name of the drawn draught, or null when blank.
/obj/item/ship_draught/proc/draughts_name()
	var/datum/ship_draught/D = draught()
	. = D ? D.name : null
	if (D)
		qdel(D)

/// Stores draught D on the sheet as its design code and renames the sheet.
/obj/item/ship_draught/proc/take(datum/ship_draught/D)
	draught_code = D ? D.to_code() : ""
	name = D ? "ship sheet ([D.name])" : initial(name)

/obj/item/ship_draught/examine(mob/user, distance)
	..()
	var/datum/vehicle_draught/car = vehicle_draught()
	if (car)
		to_chat(user, car.summary_text(user))
		qdel(car)
		return
	var/datum/air_draught/air = air_draught()
	if (air)
		to_chat(user, air.summary_text())
		qdel(air)
		return
	var/datum/train_draught/train = train_draught()
	if (train)
		to_chat(user, train.summary_text())
		qdel(train)
		return
	var/datum/station_plan/station = station_plan()
	if (station)
		to_chat(user, station.summary_text())
		qdel(station)
		return
	var/datum/rocket_plan/rocket = rocket_plan()
	if (rocket)
		to_chat(user, rocket.summary_text())
		qdel(rocket)
		return
	var/datum/waterworks_plan/water = waterworks_plan()
	if (water)
		to_chat(user, "Waterworks plan: [water.name], [water.route.len] route tiles. Use the sheet to check or peg it.")
		qdel(water)
		return
	var/datum/contraption_plan/contraption = contraption_plan()
	if (contraption)
		to_chat(user, "<b>[html_encode(contraption.name)]</b>: a contraption plan with [contraption.cells.len] part\s and [contraption.cords.len] cord\s.")
		qdel(contraption)
		return
	var/datum/house_plan/house = house_plan()
	if (house)
		to_chat(user, house.summary_text())
		qdel(house)
		return
	var/datum/harbor_plan/harbor = harbor_plan()
	if (harbor)
		to_chat(user, harbor.summary_text())
		qdel(harbor)
		return
	var/datum/rail_plan/rail = rail_plan()
	if (rail)
		to_chat(user, rail.summary_text())
		qdel(rail)
		return
	var/datum/sub_draught/sub = sub_draught()
	if (sub)
		to_chat(user, sub.summary_text())
		qdel(sub)
		return
	var/datum/ship_draught/D = draught()
	to_chat(user, D ? D.summary_text() : "The sheet is blank.")
	if (D)
		qdel(D)

/// Ask for a design-sheet action and discard an answer if the sheet or user changed.
/obj/item/ship_draught/proc/draught_pick_action(mob/living/human/H, summary, list/options)
	if (QDELETED(H) || QDELETED(src) || H.incapacitated() || !in_reach(H) || persistence_admission_blocked())
		return null
	var/client/connection = H.client
	var/expected_code = draught_code
	var/datum/admission = persistence_admission_identity
	var/list/rows = list()
	for (var/label in options)
		if (label != "Cancel")
			rows += list(picker_option(label, "", rows.len ? null : src))
	var/place_label = build_place_label(H) // faction_plans.dm
	if (place_label)
		rows += list(picker_option(place_label, ""))
	// A full report can scroll every choice out of the initial view.
	var/report_start = findtext(summary, "<br>")
	if (report_start)
		rows += list(picker_option("Read plan summary", ""))
	var/heading = report_start ? copytext(summary, 1, report_start) : summary
	var/plain_summary = html_decode(strip_html_properly(heading))
	var/choice = pick_option(H, plain_summary, name, rows)
	if (!choice || QDELETED(H) || QDELETED(src) || H.incapacitated() || !in_reach(H))
		return null
	if (H.client != connection || (connection && connection.mob != H) || draught_code != expected_code || persistence_admission_changed(admission))
		return null
	if (place_label && choice == place_label)
		mark_build_place(H)
		return null
	if (choice == "Read plan summary")
		to_chat(H, summary)
		return null
	return choice

/obj/item/ship_draught/attack_self(mob/living/human/H)
	if (!istype(H))
		return
	var/datum/sub_draught/sub = sub_draught()
	if (sub)
		sub_sheet_menu(H, sub)
		qdel(sub)
		return
	var/datum/vehicle_draught/car = vehicle_draught()
	if (car)
		vehicle_sheet_menu(H, car)
		qdel(car)
		return
	var/datum/air_draught/air = air_draught()
	if (air)
		air_sheet_menu(H, air)
		qdel(air)
		return
	var/datum/train_draught/train = train_draught()
	if (train)
		train_sheet_menu(H, train)
		qdel(train)
		return
	var/datum/station_plan/station = station_plan()
	if (station)
		station_sheet_menu(H, station)
		qdel(station)
		return
	var/datum/spacecraft_plan/spacecraft = spacecraft_plan()
	if (spacecraft)
		spacecraft_sheet_menu(H, spacecraft)
		qdel(spacecraft)
		return
	var/datum/seabase_plan/seabase = seabase_plan()
	if (seabase)
		seabase_sheet_menu(H, seabase)
		qdel(seabase)
		return
	var/datum/rocket_plan/rocket = rocket_plan()
	if (rocket)
		rocket_sheet_menu(H, rocket)
		qdel(rocket)
		return
	var/datum/waterworks_plan/water = waterworks_plan()
	if (water)
		waterworks_sheet_menu(H, water)
		qdel(water)
		return
	var/datum/contraption_plan/contraption = contraption_plan()
	if (contraption)
		contraption_sheet_menu(H, contraption)
		qdel(contraption)
		return
	var/datum/house_plan/house = house_plan()
	if (house)
		house_sheet_menu(H, house)
		qdel(house)
		return
	var/datum/harbor_plan/harbor = harbor_plan()
	if (harbor)
		harbor_sheet_menu(H, harbor)
		qdel(harbor)
		return
	var/datum/rail_plan/rail = rail_plan()
	if (rail)
		rail_sheet_menu(H, rail)
		qdel(rail)
		return
	var/datum/ship_draught/D = draught()
	var/list/options = list("Draw on the sheet", DRAUGHT_IMPORT_LABEL, "Cancel")
	if (D)
		options.Insert(2, DRAUGHT_EXPORT_LABEL)
	else
		options.Insert(2, "Draw a house on the sheet")
		options.Insert(3, "Trace the building around me")
		options.Insert(3, "Plan a room on the sheet")
		options.Insert(3, "Draw a contraption on the sheet")
		options.Insert(3, "Draw a submarine on the sheet")
		options.Insert(4, "Draw a vehicle on the sheet")
		options.Insert(5, "Draw a tank on the sheet")
		options.Insert(6, "Draw a plane on the sheet")
		options.Insert(7, "Draw an airship on the sheet")
		options.Insert(8, "Draw a train on the sheet")
		options.Insert(9, "Draw a railway on the sheet")
		options.Insert(10, "Draw a harbor on the sheet")
		options.Insert(11, "Draw waterworks on the sheet")
		if (draught_age_available(H, ORBIT_MIN_AGE))
			options.Insert(12, "Draw a space station on the sheet")
			options.Insert(13, "Draw a rocket on the sheet")
			options.Insert(14, "Draw an underwater base on the sheet")
			options.Insert(15, "Draw a spacecraft on the sheet")
	var/summary = D ? D.summary_text() : "The sheet is blank. Hold a pen or pencil to start a design."
	var/choice = draught_pick_action(H, summary, options)
	if (choice == "Draw on the sheet")
		open_designer(H)
	else if (choice == "Draw waterworks on the sheet" && !draught_code)
		open_waterworks_designer(H)
	else if (choice == "Draw a house on the sheet" && !draught_code)
		open_house_designer(H)
	else if (choice == "Plan a room on the sheet" && !draught_code)
		open_house_designer(H, 1, TRUE)
	else if (choice == "Trace the building around me" && !draught_code)
		house_trace_menu(H)
	else if (choice == "Draw a contraption on the sheet" && !draught_code)
		open_contraption_designer(H)
	else if (choice == "Draw a submarine on the sheet" && !draught_code)
		open_sub_designer(H)
	else if (choice == "Draw a vehicle on the sheet" && !draught_code)
		open_vehicle_designer(H)
	else if (choice == "Draw a tank on the sheet" && !draught_code)
		open_vehicle_designer(H, "heavy")
	else if (choice == "Draw a plane on the sheet" && !draught_code)
		open_vehicle_designer(H, "plane")
	else if (choice == "Draw an airship on the sheet" && !draught_code)
		open_air_designer(H)
	else if (choice == "Draw a train on the sheet" && !draught_code)
		open_train_designer(H)
	else if (choice == "Draw a railway on the sheet" && !draught_code)
		open_rail_designer(H)
	else if (choice == "Draw a harbor on the sheet" && !draught_code)
		open_harbor_designer(H)
	else if (choice == "Draw a space station on the sheet" && !draught_code)
		open_station_designer(H)
	else if (choice == "Draw a rocket on the sheet" && !draught_code && draught_age_available(H, ORBIT_MIN_AGE))
		open_rocket_designer(H)
	else if (choice == "Draw an underwater base on the sheet" && !draught_code && draught_age_available(H, ORBIT_MIN_AGE))
		open_seabase_designer(H)
	else if (choice == "Draw a spacecraft on the sheet" && !draught_code && draught_age_available(H, ORBIT_MIN_AGE))
		open_spacecraft_designer(H)
	else if (choice == DRAUGHT_EXPORT_LABEL && D)
		draught_export(H, D.name)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		draught_import(H)
	if (D)
		qdel(D)

// "Draw her lines" at the tiller: a blank sheet in hand becomes her draught.
/// Has H draw the ship's lines onto a held blank sheet of paper.
/obj/structure/hull_tiller/proc/draw_lines(mob/living/human/H)
	var/obj/item/weapon/paper/P = H.get_active_hand()
	if (!recipe_blank_paper(P))
		P = H.get_inactive_hand()
	if (!recipe_blank_paper(P))
		to_chat(H, SPAN_WARNING("Hold a blank sheet of paper to draw her lines on."))
		return
	var/survey = ship_draught_survey(src)
	if (istext(survey))
		to_chat(H, SPAN_WARNING(survey))
		return
	var/datum/ship_draught/D = survey
	if (!do_after(H, 50, src) || !recipe_blank_paper(P) || P.loc != H || !craft)
		qdel(D)
		return
	var/obj/item/ship_draught/S = new(get_turf(H))
	S.take(D)
	H.drop_from_inventory(P)
	qdel(P)
	H.put_in_hands(S)
	to_chat(H, SPAN_NOTICE("You draw the lines of the [D.name] on the sheet: [D.hull_tiles()] tiles of hull, bow to the top."))
	qdel(D)

#undef DRAUGHT_BURDEN_PER_TILE
#undef DRAUGHT_BALLAST_PER_MAST
#undef DRAUGHT_NAME_MAX
