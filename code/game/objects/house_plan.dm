// ============================================================
// House plans (docs/house-plans.md)
// ------------------------------------------------------------
// A ship's draught can carry a house: every storey drawn on a grid of
// HOUSE_PLAN_SIDE tiles each way, north to the top of the sheet. A tile of a
// storey holds up to four things:
//   a floor   on the ground, what the walls stand on (a stone floor is a
//             foundation); upstairs, a finish laid over the upper floor
//   a piece   a wall, door, window, pillar, roof support, stairs or a ladder
//   a roof    the roofing over the tile, which is also the floor of the
//             storey above
//   furniture on a tile with no piece: what the builder means to stand there
//             (it holds nothing up; pegs, parts and materials count it)
// The plan builds nothing. It judges the drawing by the rules a roof builder
// meets on the ground (building_levels.dm): how far each support reaches,
// how many storeys timber, stone and concrete carry, soft ground, supports
// over supports and spans. It also looks for what the game never refuses but
// a builder regrets: a storey with no stairs, a room with no door, rooms open
// to the weather. The checks are design checks of kind "house_plan"
// (house_plan_checks.dm); the window is the house designer (house_designer.dm).
//
// Under the ground floor a plan can hold a cellar (storey 0): tiles dug out of
// the cave level, held up by mine supports as a mine is (mine_supported() in
// floor_attackby.dm), with a ladder down a shaft from the ground floor. Its
// ceiling is the rock overhead, so it takes no roofing and no stairs.
//
// A builder can pin notes to tiles of the plan; they travel with it.
//
// A storey above the ground floor is a building level of its own by default.
// It can instead be laid as a loft (loft_storeys.dm, storey_building.dm): a
// storey on the same level as the one under it, its floor loft boards over
// that room, all of them under one roof. A run of storeys b..t where b+1..t
// are lofts is a stack: the roofing drawn on b..t-1 is the loft floor of the
// storey above, and the roofing drawn on t is the real roof over the stack,
// built over the room of b and held by what holds it (roof_check_storey()).
//
// A plan travels as a design code (design_codes.dm):
//   C13HOUSE/1/<name>/<storey,x,y,count,floor piece roof>;.../<storey,x,y,note>;...[/<loft storey>,...]
// Each run is count tiles eastwards from x,y holding the same three keys,
// "-" for nothing, and a fourth key where the tiles are furnished. A note's spaces are written as underscores.
// ============================================================

#define HOUSE_PLAN_NAME_MAX 40
/// Soft ground carries this many storeys; a foundation carries any (as
/// BUILDING_UNFOUNDED_STOREYS and BUILDING_GROUND_STRENGTH in building_levels.dm).
#define HOUSE_PLAN_SOFT_STOREYS 2
#define HOUSE_PLAN_GROUND_STRENGTH 1000
#define HOUSE_AT(x, y) (((y) - 1) * HOUSE_PLAN_SIDE + (x))

/// The pieces a tile can hold.
///   kind    wall, door, window, pillar, stairs or ladder
///   tier    the storeys it carries (building_support_tier), 0 for none
///   reach   how many tiles away it holds a roof (building_support_reach)
///   solid   nobody walks through it
///   type    what it is built as, for the probe that compares the two
///   cost    what one costs by its usual recipe
///   masonry a buttress can brace it (building_masonry)
/// A brace (building_buttresses.dm) holds nothing itself; it serves the wall
/// "distance" tiles from it: "plus" more storeys (masonry only, "masonry") and
/// a roof "brace_reach" tiles from that wall.
/proc/house_plan_pieces()
	var/static/list/table
	if (!table)
		table = list(
		"T" = list("name" = "timber wall", "kind" = "wall", "tier" = BUILDING_TIER_WOOD, "reach" = 1, "solid" = TRUE, "type" = /obj/covers/wood_wall/log, "cost" = list("wood" = 4)),
		"S" = list("name" = "stone wall", "kind" = "wall", "tier" = BUILDING_TIER_STONE, "reach" = 1, "solid" = TRUE, "type" = /obj/covers/stone_wall, "cost" = list("stone" = 8), "masonry" = TRUE),
		"C" = list("name" = "concrete wall", "kind" = "wall", "tier" = BUILDING_TIER_CONCRETE, "reach" = 1, "solid" = TRUE, "type" = /obj/covers/cement_wall, "cost" = list("cement bricks" = 2), "masonry" = TRUE),
		"D" = list("name" = "door", "kind" = "door", "tier" = BUILDING_TIER_WOOD, "reach" = 0, "solid" = FALSE, "type" = /obj/structure/simple_door/key_door/anyone/wood, "cost" = list("wood" = 5)),
		"N" = list("name" = "timber window", "kind" = "window", "tier" = BUILDING_TIER_WOOD, "reach" = 1, "solid" = TRUE, "type" = /obj/structure/window_frame/joined, "cost" = list("wood" = 5)),
		"M" = list("name" = "stone window", "kind" = "window", "tier" = BUILDING_TIER_STONE, "reach" = 1, "solid" = TRUE, "type" = /obj/structure/window_frame/joined/stonebrick, "cost" = list("stone" = 5)),
		"R" = list("name" = "roof support", "kind" = "pillar", "tier" = BUILDING_TIER_WOOD, "reach" = 3, "solid" = TRUE, "type" = /obj/structure/roof_support, "cost" = list("wood" = 2)),
		"P" = list("name" = "stone pillar", "kind" = "pillar", "tier" = BUILDING_TIER_STONE, "reach" = 2, "solid" = TRUE, "type" = /obj/structure/mine_support/stone, "cost" = list("stone" = 2), "mine" = TRUE),
		"Q" = list("name" = "concrete pillar", "kind" = "pillar", "tier" = BUILDING_TIER_CONCRETE, "reach" = 2, "solid" = TRUE, "type" = /obj/structure/mine_support/stone/concrete, "cost" = list("concrete" = 2), "mine" = TRUE),
		"U" = list("name" = "stairs", "kind" = "stairs", "tier" = 0, "reach" = 0, "solid" = FALSE, "type" = /obj/covers/wood/stairs, "cost" = list("wood" = 2)),
		"H" = list("name" = "ladder", "kind" = "ladder", "tier" = 0, "reach" = 0, "solid" = FALSE, "type" = /obj/item/weapon/hole_ladder, "cost" = list("wood" = 4)),
		"Y" = list("name" = "mine support", "kind" = "pillar", "tier" = 0, "reach" = 0, "solid" = TRUE, "type" = /obj/structure/mine_support, "cost" = list("wood" = 2), "mine" = TRUE),
		"B" = list("name" = "buttress", "kind" = "brace", "tier" = 0, "reach" = 0, "solid" = TRUE, "type" = /obj/structure/building_brace, "cost" = list("stone" = 6), "distance" = 1, "plus" = 1, "brace_reach" = 0, "masonry" = TRUE),
		"F" = list("name" = "flying buttress", "kind" = "brace", "tier" = 0, "reach" = 0, "solid" = TRUE, "type" = /obj/structure/building_brace/flying, "cost" = list("stone" = 10), "distance" = 2, "plus" = 1, "brace_reach" = 2, "masonry" = TRUE),
		"K" = list("name" = "stone corbel", "kind" = "brace", "tier" = 0, "reach" = 0, "solid" = FALSE, "type" = /obj/structure/building_brace/corbel, "cost" = list("stone" = 1), "distance" = 1, "plus" = 0, "brace_reach" = 2, "masonry" = FALSE),
		"W" = list("name" = "wooden corbel", "kind" = "brace", "tier" = 0, "reach" = 0, "solid" = FALSE, "type" = /obj/structure/building_brace/corbel/wood, "cost" = list("wood" = 1), "distance" = 1, "plus" = 0, "brace_reach" = 2, "masonry" = FALSE),
		)
	return table

/// The floors. foundation: ground-floor supports on it carry more than two
/// storeys. cellar: drawn only in the cellar, where it is bare dug-out rock.
/proc/house_plan_floors()
	var/static/list/table
	if (!table)
		table = list(
		"w" = list("name" = "wood floor", "foundation" = FALSE, "type" = /obj/covers/wood, "cost" = list("wood" = 1)),
		"s" = list("name" = "stone floor", "foundation" = TRUE, "type" = /obj/covers/cobblestone, "cost" = list("stone" = 1)),
		"c" = list("name" = "concrete floor", "foundation" = TRUE, "type" = /obj/covers/concretefloor, "cost" = list("concrete" = 1)),
		"d" = list("name" = "dug-out floor", "foundation" = FALSE, "type" = null, "cost" = list(), "cellar" = TRUE),
		)
	return table

/// The roofing. Every kind is held up the same way.
/proc/house_plan_roofs()
	var/static/list/table
	if (!table)
		table = list(
		"t" = list("name" = "thatch roof", "type" = /obj/roof/thatch, "cost" = list("leaves" = 2)),
		"w" = list("name" = "wood roof", "type" = /obj/roof/wood, "cost" = list("wood" = 1)),
		"c" = list("name" = "clay tile roof", "type" = /obj/roof/clay, "cost" = list("clay" = 0.5)),
		"k" = list("name" = "concrete roof", "type" = /obj/roof/concrete, "cost" = list("concrete" = 1)),
		"g" = list("name" = "glass roof", "type" = /obj/roof/glass, "cost" = list("glass" = 1)),
		)
	return table

/// The furniture. Each stands alone on a tile with no piece.
///   type    what it is built as, by the recipe the cost is from
///   accept  what counts as it once built, "not" the kinds of that which do not
///   solid   it stands in the way
///   used    someone has to be able to stand beside it
/proc/house_plan_furniture()
	var/static/list/table
	if (!table)
		table = list(
		"t" = list("name" = "table", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/table/wood, "accept" = /obj/structure/table, "not" = /obj/structure/table/rack, "cost" = list("wood" = 4)),
		"e" = list("name" = "writing desk", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/writing_desk, "accept" = /obj/structure/writing_desk, "cost" = list("wood" = 6)),
		"a" = list("name" = "chair", "solid" = FALSE, "type" = /obj/structure/bed/chair/wood, "accept" = /obj/structure/bed/chair, "cost" = list("wood" = 2)),
		"s" = list("name" = "stool", "solid" = FALSE, "type" = /obj/item/weapon/stool/wood, "accept" = /obj/item/weapon/stool, "cost" = list("wood" = 2)),
		"d" = list("name" = "bed", "solid" = FALSE, "used" = TRUE, "type" = /obj/structure/bed/wood, "accept" = /obj/structure/bed, "not" = /obj/structure/bed/chair, "cost" = list("wood" = 4)),
		"w" = list("name" = "wardrobe", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/closet/cabinet, "accept" = /obj/structure/closet/cabinet, "cost" = list("wood" = 5)),
		"n" = list("name" = "chest", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/closet/crate/chest, "accept" = /obj/structure/closet/crate/chest, "cost" = list("wood" = 7)),
		"c" = list("name" = "crate", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/closet/crate/empty, "accept" = /obj/structure/closet/crate, "not" = /obj/structure/closet/crate/chest, "cost" = list("wood" = 5)),
		"l" = list("name" = "barrel", "solid" = TRUE, "used" = TRUE, "type" = /obj/item/weapon/reagent_containers/glass/barrel, "accept" = /obj/item/weapon/reagent_containers/glass/barrel, "cost" = list("wood" = 5)),
		"f" = list("name" = "wooden shelf", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/table/rack/shelf/wooden, "accept" = /obj/structure/table/rack/shelf, "cost" = list("wood" = 6)),
		"k" = list("name" = "bookcase", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/bookcase, "accept" = /obj/structure/bookcase, "cost" = list("wood" = 6)),
		"r" = list("name" = "rack", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/table/rack, "accept" = /obj/structure/table/rack, "not" = /obj/structure/table/rack/shelf, "cost" = list("iron" = 6)),
		"b" = list("name" = "workbench", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/component_workbench, "accept" = /obj/structure/component_workbench, "cost" = list("wood" = 10)),
		"g" = list("name" = "bloomery", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/furnace, "accept" = /obj/structure/furnace, "not" = list(/obj/structure/furnace/kiln, /obj/structure/furnace/lime_kiln), "cost" = list("clay" = 10)),
		"j" = list("name" = "anvil", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/anvil, "accept" = /obj/structure/anvil, "cost" = list("iron" = 20)),
		"h" = list("name" = "campfire", "solid" = FALSE, "used" = TRUE, "type" = /obj/structure/oven/fireplace, "accept" = /obj/structure/oven/fireplace, "cost" = list("wood" = 4)),
		"v" = list("name" = "wood stove", "solid" = TRUE, "used" = TRUE, "type" = /obj/structure/oven/woodstove, "accept" = /obj/structure/oven/woodstove, "cost" = list("steel" = 8)),
		"y" = list("name" = "chimney", "solid" = TRUE, "type" = /obj/structure/chimney, "accept" = /obj/structure/chimney, "cost" = list("stone" = 6)),
		"i" = list("name" = "sink", "solid" = FALSE, "used" = TRUE, "type" = /obj/structure/sink, "accept" = /obj/structure/sink, "cost" = list("glass" = 40)),
		)
	return table

/// The markers (design_marks.dm) of a part, given its row of house_plan_pieces()
/// or house_plan_furniture().
/proc/house_plan_marks(list/row)
	. = list()
	if (row["solid"])
		. += "blocks"

/// Whether furniture of key stands on storey storey of T (0 the room).
/proc/house_plan_furnished(key, turf/T, storey = 0)
	var/list/row = house_plan_furniture()[key]
	if (!row || !T)
		return FALSE
	var/list/refused = row["not"]
	if (refused && !islist(refused))
		refused = list(refused)
	for (var/obj/O in T) // any storey: the storey is checked below
		if (istype(O, row["accept"]) && !(refused && is_type_in_list(O, refused)) && !QDELETED(O) && storey_of(O) == storey)
			return TRUE
	return FALSE

/datum/house_plan
	var/name = "house"
	// storeys[storey][HOUSE_AT(x, y)] = "<floor><piece><roof>" or null, with a
	// fourth key on a furnished tile. Storey
	// 1 is the ground floor; x 1 is west, y 1 north.
	var/list/storeys
	// cellar[HOUSE_AT(x, y)]: storey 0, the same keys.
	var/list/cellar
	// list(list(storey, x, y, text), ...)
	var/list/notes = list()
	// The storeys (2 and up) laid as lofts over the storey under them.
	var/list/lofts = list()
	/// One reckoning's answers, dropped when the drawing changes.
	var/tmp/list/memo = null

/datum/house_plan/New()
	..()
	storeys = list()
	for (var/s = 1, s <= HOUSE_PLAN_STOREYS, s++)
		storeys[++storeys.len] = new /list(HOUSE_PLAN_SIDE * HOUSE_PLAN_SIDE)
	cellar = new /list(HOUSE_PLAN_SIDE * HOUSE_PLAN_SIDE)

/// The tiles of storey s, 0 for the cellar.
/datum/house_plan/proc/level(s)
	return s ? storeys[s] : cellar

/// Returns TRUE when storey s and tile x, y lie inside the plan grid.
/datum/house_plan/proc/in_grid(s, x, y)
	return isnum(s) && isnum(x) && isnum(y) && s == round(s) && x == round(x) && y == round(y) && s >= 0 && s <= HOUSE_PLAN_STOREYS && x >= 1 && y >= 1 && x <= HOUSE_PLAN_SIDE && y <= HOUSE_PLAN_SIDE

/// The keys of a tile, or null when it is empty or off the sheet.
/datum/house_plan/proc/cell(s, x, y)
	if (s < 0 || s > HOUSE_PLAN_STOREYS || x < 1 || y < 1 || x > HOUSE_PLAN_SIDE || y > HOUSE_PLAN_SIDE)
		return null
	var/list/L = level(s)
	return L[HOUSE_AT(x, y)]

/// Returns the floor key at storey s, x, y, or null when empty.
/datum/house_plan/proc/floor_key(s, x, y)
	var/text = cell(s, x, y)
	if (!text)
		return null
	text = copytext(text, 1, 2)
	return text == "-" ? null : text

/// Returns the building piece key at storey s, x, y, or null when empty.
/datum/house_plan/proc/piece_key(s, x, y)
	var/text = cell(s, x, y)
	if (!text)
		return null
	text = copytext(text, 2, 3)
	return text == "-" ? null : text

/// Returns the roof key at storey s, x, y, or null when empty.
/datum/house_plan/proc/roof_key(s, x, y)
	var/text = cell(s, x, y)
	if (!text)
		return null
	text = copytext(text, 3, 4)
	return text == "-" ? null : text

/// Returns the furniture key at storey s, x, y, or null when empty.
/datum/house_plan/proc/furniture_key(s, x, y)
	var/text = cell(s, x, y)
	return length(text) > 3 ? copytext(text, 4, 5) : null

/// Returns TRUE when the tile has a roof.
/datum/house_plan/proc/has_roof(s, x, y)
	return !isnull(roof_key(s, x, y))

/// The piece's row of house_plan_pieces(), or null.
/datum/house_plan/proc/piece_info(s, x, y)
	var/key = piece_key(s, x, y)
	return key ? house_plan_pieces()[key] : null

/// Sets a tile's keys; null (or "-") clears one, and leaving furniture out
/// takes it off. FALSE when furniture is set beside a piece, when the tile is
/// off the sheet, a key is not in its table, or the key does not belong on
/// that storey: in the cellar every tile is dug out (a floor is laid on that),
/// with no roofing and no stairs; above it, no dug-out floor.
/datum/house_plan/proc/set_cell(s, x, y, floor, piece, roof, furniture)
	if (!in_grid(s, x, y))
		return FALSE
	if (floor == "-")
		floor = null
	if (piece == "-")
		piece = null
	if (roof == "-")
		roof = null
	if (furniture == "-")
		furniture = null
	if (furniture && (piece || !house_plan_furniture()[furniture]))
		return FALSE
	if ((floor && !house_plan_floors()[floor]) || (piece && !house_plan_pieces()[piece]) || (roof && !house_plan_roofs()[roof]))
		return FALSE
	if (s == 0)
		if (roof || piece == "U")
			return FALSE
		if ((piece || furniture) && !floor)
			floor = "d"
	else if (floor && house_plan_floors()[floor]["cellar"])
		return FALSE
	var/list/L = level(s)
	L[HOUSE_AT(x, y)] = (floor || piece || roof || furniture) ? "[floor ? floor : "-"][piece ? piece : "-"][roof ? roof : "-"][furniture ? furniture : ""]" : null
	memo = null
	return TRUE

/// Changes one of a tile's keys and keeps the others.
/datum/house_plan/proc/set_floor(s, x, y, key)
	return set_cell(s, x, y, key, piece_key(s, x, y), roof_key(s, x, y), furniture_key(s, x, y))

/// Sets the building piece at storey s, x, y to key; furniture there makes way for it. Returns TRUE on success.
/datum/house_plan/proc/set_piece(s, x, y, key)
	return set_cell(s, x, y, floor_key(s, x, y), key, roof_key(s, x, y), key && key != "-" ? null : furniture_key(s, x, y))

/// Sets the roof at storey s, x, y to key. Returns TRUE on success.
/datum/house_plan/proc/set_roof(s, x, y, key)
	return set_cell(s, x, y, floor_key(s, x, y), piece_key(s, x, y), key, furniture_key(s, x, y))

/// Sets the furniture at storey s, x, y to key. FALSE on a tile with a piece.
/datum/house_plan/proc/set_furniture(s, x, y, key)
	return set_cell(s, x, y, floor_key(s, x, y), piece_key(s, x, y), roof_key(s, x, y), key)

/// TRUE when storey s is laid as a loft over the storey under it.
/datum/house_plan/proc/is_loft(s)
	return s >= 2 && (s in lofts)

/// Lays storey s as a loft (on TRUE) or as a building level. FALSE when s cannot be a loft.
/datum/house_plan/proc/set_loft(s, on)
	if (!isnum(s) || s != round(s) || s < 2 || s > HOUSE_PLAN_STOREYS)
		return FALSE
	if (on)
		lofts |= s
	else
		lofts -= s
	memo = null
	return TRUE

/// The storey at the bottom of the stack storey s is in: s itself when s is a level.
/datum/house_plan/proc/stack_base(s)
	while (s >= 2 && is_loft(s))
		s--
	return s

/// The storey at the top of the stack storey s is in.
/datum/house_plan/proc/stack_top(s)
	while (s >= 1 && s < HOUSE_PLAN_STOREYS && is_loft(s + 1))
		s++
	return s

/// The storey whose supports hold the roofing drawn on storey s: the base of
/// its stack when s tops a stack of lofts (the real roof is built over the
/// room of the base), else s.
/datum/house_plan/proc/roof_check_storey(s)
	return s >= 1 && is_loft(s) && stack_top(s) == s ? stack_base(s) : s

/// TRUE when the roofing drawn on storey s is the loft floor of the storey above.
/datum/house_plan/proc/roof_is_loft_floor(s)
	return s >= 1 && is_loft(s + 1)

/// Where storey s of a house whose ground floor is on ground_z is built:
/// list(level, loft storey on that level), or null when that level is not
/// built yet. The cellar (0) is under the ground floor's level.
/datum/house_plan/proc/place(s, ground_z)
	if (!ground_z)
		return null
	if (!s)
		var/below = house_peg_cellar_level(ground_z)
		return below ? list(below, 0) : null
	var/z = ground_z
	var/storey = 0
	for (var/i = 2, i <= s, i++)
		if (is_loft(i))
			storey++
		else
			z = building_upper_z(z)
			storey = 0
			if (!z || z > world.maxz)
				return null
	return list(z, storey)

/// The plan storey built on loft storey storey of level z, for a house whose ground floor is on ground_z, or -1 when none.
/datum/house_plan/proc/storey_at(z, storey, ground_z)
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		var/list/at = place(s, ground_z)
		if (at && at[1] == z && at[2] == storey)
			return s
	return -1

/// Whether anything is drawn in the cellar.
/datum/house_plan/proc/has_cellar()
	for (var/text in cellar)
		if (text)
			return TRUE
	return FALSE

/// The highest storey with anything drawn on it, or 0 for a blank sheet or
/// a plan of a cellar alone.
/datum/house_plan/proc/top_storey()
	for (var/s = HOUSE_PLAN_STOREYS, s >= 1, s--)
		var/list/L = storeys[s]
		for (var/text in L)
			if (text)
				return s
	return 0

/// Returns how many tiles of the plan are drawn.
/datum/house_plan/proc/tile_count()
	. = 0
	for (var/list/L in storeys + list(cellar))
		for (var/text in L)
			if (text)
				.++

/// The box round everything drawn: list(west, north, east, south), or null.
/datum/house_plan/proc/extent()
	var/west = 0
	var/north = 0
	var/east = 0
	var/south = 0
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!cell(s, x, y))
					continue
				if (!west || x < west)
					west = x
				if (!north || y < north)
					north = y
				east = max(east, x)
				south = max(south, y)
	return west ? list(west, north, east, south) : null

// ---- Braces ----
// As building_brace_best_dir(): a brace serves the first wall it can, looking
// north, south, east and west (the order of cardinal). A builder who sets one
// facing another wall it can serve gets that wall instead; the pegs say which.

/// The way from a brace to the wall it serves, list(dx, dy), or null.
/datum/house_plan/proc/brace_side(s, x, y)
	var/list/P = piece_info(s, x, y)
	if (!P || P["kind"] != "brace")
		return null
	var/d = P["distance"]
	for (var/list/side in list(list(0, -1), list(0, 1), list(1, 0), list(-1, 0)))
		var/list/W = piece_info(s, x + side[1] * d, y + side[2] * d)
		if (W && W["kind"] == "wall" && (!P["masonry"] || W["masonry"]))
			return side
	return null

/// The braces serving the wall on a tile: list of their pieces.
/datum/house_plan/proc/braces_of(s, x, y)
	. = list()
	for (var/list/side in list(list(0, -1), list(0, 1), list(1, 0), list(-1, 0)))
		for (var/i = 1, i <= 2, i++)
			var/bx = x + side[1] * i
			var/by = y + side[2] * i
			var/list/B = piece_info(s, bx, by)
			if (!B || B["kind"] != "brace" || B["distance"] != i)
				continue
			var/list/to_wall = brace_side(s, bx, by)
			if (to_wall && to_wall[1] == -side[1] && to_wall[2] == -side[2])
				. += list(B)

/// The storeys a support on a tile carries, its braces counted.
/datum/house_plan/proc/support_tier(s, x, y)
	var/list/P = piece_info(s, x, y)
	if (!P || !P["tier"])
		return 0
	. = P["tier"]
	if (P["kind"] == "wall" && P["masonry"])
		for (var/list/B in braces_of(s, x, y))
			if (B["plus"])
				return . + B["plus"]

/// How far a support on a tile holds a roof, its braces counted.
/datum/house_plan/proc/support_reach(s, x, y)
	var/list/P = piece_info(s, x, y)
	if (!P)
		return 0
	. = P["reach"]
	if (P["kind"] == "wall")
		for (var/list/B in braces_of(s, x, y))
			. = max(., B["brace_reach"])

/// "north", "south", "east" or "west": the way from a brace to its wall.
/proc/house_plan_side_name(list/side)
	if (!side)
		return null
	if (side[2] < 0)
		return "north"
	if (side[2] > 0)
		return "south"
	return side[1] > 0 ? "east" : "west"

// ---- What holds a roof up ----
// The plan's own reading of building_slab_info(), building_support_base(),
// building_column_carries() and building_design_error(): the same answers
// for the same building, which tests/house_plans proves on a real one.

/// Whether something stands under a tile of storey s: the ground, or a roof
/// of the storey below that the plan can hold up.
/datum/house_plan/proc/stands(s, x, y, founded = FALSE)
	if (s <= 1)
		return TRUE
	return has_roof(s - 1, x, y) && !roof_fault(s - 1, x, y, founded)

/// Returns TRUE when the tile at x, y has a foundation.
/datum/house_plan/proc/founded_at(x, y)
	var/key = floor_key(1, x, y)
	var/list/F = key ? house_plan_floors()[key] : null
	return F && F["foundation"]

// What a support at a tile stands on: list(storey, strength), or null when
// it stands on nothing. founded reckons as if every ground-floor support had
// a foundation.
/// Returns the support available under tile s, x, y, or null when there is none.
/datum/house_plan/proc/support_base(s, x, y, founded = FALSE)
	if (s <= 1)
		return list(0, (founded || founded_at(x, y)) ? HOUSE_PLAN_GROUND_STRENGTH : HOUSE_PLAN_SOFT_STOREYS)
	if (!stands(s, x, y, founded))
		return null
	return slab_info(s - 1, x, y, founded)

/// The storey a roof on this tile is and the storeys its strongest chain of
/// supports carries: list(storey, strength), or null when nothing holds it.
/datum/house_plan/proc/slab_info(s, x, y, founded = FALSE)
	if (!memo)
		memo = list()
	var/id = "i[founded ? "f" : ""][s],[x],[y]"
	var/known = memo[id]
	if (known)
		return islist(known) ? known : null
	memo[id] = -1
	var/list/best
	for (var/dy = -3 to 3)
		for (var/dx = -3 to 3)
			var/tier = support_tier(s, x + dx, y + dy)
			if (!tier || max(abs(dx), abs(dy)) > support_reach(s, x + dx, y + dy))
				continue
			var/list/under = support_base(s, x + dx, y + dy, founded)
			if (!under)
				continue
			var/h = under[1] + 1
			// A chain is as strong as its weakest support.
			var/cap = min(tier, under[2])
			if (h > cap)
				continue
			if (!best || cap > best[2])
				best = list(h, cap)
	if (best)
		memo[id] = best
	return best

/// A support on an upper floor carries storey h only over supports that carry
/// it too, within a tile of it on each floor below, founded where they meet
/// the ground. The game follows the first such support it finds; the plan
/// accepts any, the one straight below first.
/datum/house_plan/proc/column_carries(s, x, y, h, founded = FALSE)
	if (s <= 1)
		return TRUE
	if (!stands(s, x, y, founded))
		return FALSE
	for (var/list/step in list(list(0, 0), list(0, -1), list(0, 1), list(-1, 0), list(1, 0), list(-1, -1), list(1, -1), list(-1, 1), list(1, 1)))
		var/ax = x + step[1]
		var/ay = y + step[2]
		if (support_tier(s - 1, ax, ay) < h)
			continue
		if (s == 2 && !founded && !founded_at(ax, ay) && HOUSE_PLAN_SOFT_STOREYS < h)
			continue
		if (column_carries(s - 1, ax, ay, h, founded))
			return TRUE
	return FALSE

/// Why the roof on a tile cannot be built, or null when it can:
///   "none"    no wall, window, pillar or support reaches the tile
///   "soft"    the supports would do on a foundation, but stand on soft ground
///   "weak"    the supports in reach do not carry this storey
///   "air"     the supports in reach stand on nothing
///   "column"  the supports here have nothing strong enough beneath them
///   "span"    one distant pillar: no support beside the tile or on a second side
/datum/house_plan/proc/roof_fault(s, x, y, founded = FALSE)
	if (!memo)
		memo = list()
	var/id = "f[founded ? "f" : ""][s],[x],[y]"
	var/known = memo[id]
	if (known)
		return known == "ok" ? null : known
	. = roof_fault_of(s, x, y, founded)
	memo[id] = . ? . : "ok"

/// Returns the roof fault of the tile at s, x, y, or null when the roof is sound.
/datum/house_plan/proc/roof_fault_of(s, x, y, founded)
	var/list/info = slab_info(s, x, y, founded)
	if (!info)
		if (!founded)
			var/list/on_stone = slab_info(s, x, y, TRUE)
			if (on_stone && on_stone[1] > HOUSE_PLAN_SOFT_STOREYS)
				return "soft"
		var/any = FALSE
		var/weak = FALSE
		for (var/dy = -3 to 3)
			for (var/dx = -3 to 3)
				var/tier = support_tier(s, x + dx, y + dy)
				if (!tier || max(abs(dx), abs(dy)) > support_reach(s, x + dx, y + dy))
					continue
				any = TRUE
				if (support_base(s, x + dx, y + dy, founded))
					weak = TRUE
		if (!any)
			return "none"
		return weak ? "weak" : "air"
	var/h = info[1]
	var/near = FALSE
	var/uncarried = FALSE
	var/list/sides = list()
	for (var/dy = -3 to 3)
		for (var/dx = -3 to 3)
			var/tier = support_tier(s, x + dx, y + dy)
			if (!tier || tier < h || max(abs(dx), abs(dy)) > support_reach(s, x + dx, y + dy))
				continue
			var/list/under = support_base(s, x + dx, y + dy, founded)
			if (!under || under[1] + 1 != h || under[2] < h)
				continue
			if (!column_carries(s, x + dx, y + dy, h, founded))
				uncarried = TRUE
				continue
			if (max(abs(dx), abs(dy)) <= 1)
				near = TRUE
			sides |= "[dx > 0 ? 1 : (dx < 0 ? -1 : 0)],[dy > 0 ? 1 : (dy < 0 ? -1 : 0)]"
	// A ground-floor roof keeps the plain rule: any one support within reach.
	if (near || sides.len >= 2 || (h < 2 && sides.len))
		return null
	return uncarried ? "column" : "span"

// ---- Walking about ----

/// Returns TRUE when the tile can be walked through, optionally treating shut doors as blocked.
/datum/house_plan/proc/passable(s, x, y, doors_shut = FALSE)
	var/list/P = piece_info(s, x, y)
	if (!P)
		return TRUE
	if (P["solid"])
		return FALSE
	return !(doors_shut && P["kind"] == "door")

/// Stairs or a ladder on this tile with the tile above left open.
/datum/house_plan/proc/way_up(s, x, y)
	var/list/P = piece_info(s, x, y)
	return P && (P["kind"] == "stairs" || P["kind"] == "ladder") && !has_roof(s, x, y)

/// The tiles of storey s reached from beyond the sheet, walking north, south,
/// east and west: a list by HOUSE_AT of TRUE. With doors_shut a door stops the
/// walk, as it stops the weather.
/datum/house_plan/proc/outside(s, doors_shut = FALSE)
	if (!memo)
		memo = list()
	var/id = "o[doors_shut ? "s" : ""][s]"
	var/list/found = memo[id]
	if (found)
		return found
	found = new /list(HOUSE_PLAN_SIDE * HOUSE_PLAN_SIDE)
	memo[id] = found
	// The walk starts on a ring one tile outside the sheet.
	var/list/queue = list()
	for (var/i = 1, i <= HOUSE_PLAN_SIDE, i++)
		queue += list(list(i, 0), list(i, HOUSE_PLAN_SIDE + 1), list(0, i), list(HOUSE_PLAN_SIDE + 1, i))
	var/at = 1
	while (at <= queue.len)
		var/list/Q = queue[at++]
		for (var/list/step in list(list(0, -1), list(0, 1), list(-1, 0), list(1, 0)))
			var/x = Q[1] + step[1]
			var/y = Q[2] + step[2]
			if (x < 1 || y < 1 || x > HOUSE_PLAN_SIDE || y > HOUSE_PLAN_SIDE || found[HOUSE_AT(x, y)] || !passable(s, x, y, doors_shut))
				continue
			found[HOUSE_AT(x, y)] = TRUE
			queue += list(list(x, y))
	return found

/// Whether a tile of storey s is a floor to stand on: the ground, or a roof
/// of the storey below.
/datum/house_plan/proc/is_floor(s, x, y)
	if (x < 1 || y < 1 || x > HOUSE_PLAN_SIDE || y > HOUSE_PLAN_SIDE)
		return s <= 1
	return s <= 1 || has_roof(s - 1, x, y)

/// The tiles of storey s a builder can walk to: on the ground from outside,
/// upstairs from the head of stairs or a ladder that can itself be walked to.
/datum/house_plan/proc/reached(s)
	if (s <= 1)
		return outside(1, FALSE)
	if (!memo)
		memo = list()
	var/id = "r[s]"
	var/list/found = memo[id]
	if (found)
		return found
	found = new /list(HOUSE_PLAN_SIDE * HOUSE_PLAN_SIDE)
	memo[id] = found
	var/list/below = reached(s - 1)
	var/list/queue = list()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (way_up(s - 1, x, y) && below[HOUSE_AT(x, y)])
				queue += list(list(x, y))
	var/at = 1
	while (at <= queue.len)
		var/list/Q = queue[at++]
		for (var/list/step in list(list(0, -1), list(0, 1), list(-1, 0), list(1, 0)))
			var/x = Q[1] + step[1]
			var/y = Q[2] + step[2]
			if (x < 1 || y < 1 || x > HOUSE_PLAN_SIDE || y > HOUSE_PLAN_SIDE || found[HOUSE_AT(x, y)] || !has_roof(s - 1, x, y) || !passable(s, x, y))
				continue
			found[HOUSE_AT(x, y)] = TRUE
			queue += list(list(x, y))
	return found

/// The stairs and ladders of storey s that lead up: list("x,y", ...).
/datum/house_plan/proc/ways_up(s)
	. = list()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (way_up(s, x, y))
				. += "[x],[y]"

/// The tiles of storey s a builder can still walk to once the furniture
/// stands: as reached(), but solid furniture stops the walk.
/datum/house_plan/proc/reached_furnished(s)
	if (!memo)
		memo = list()
	var/id = "rf[s]"
	var/list/found = memo[id]
	if (found)
		return found
	found = new /list(HOUSE_PLAN_SIDE * HOUSE_PLAN_SIDE)
	memo[id] = found
	var/list/open = reached(s)
	var/list/below = s > 1 ? reached_furnished(s - 1) : null
	var/list/queue = list()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (s > 1 ? (way_up(s - 1, x, y) && below[HOUSE_AT(x, y)]) : (x == 1 || y == 1 || x == HOUSE_PLAN_SIDE || y == HOUSE_PLAN_SIDE) && open[HOUSE_AT(x, y)] && !furniture_blocks(s, x, y))
				queue += list(list(x, y))
				if (s <= 1)
					found[HOUSE_AT(x, y)] = TRUE
	var/at = 1
	while (at <= queue.len)
		var/list/Q = queue[at++]
		for (var/list/step in list(list(0, -1), list(0, 1), list(-1, 0), list(1, 0)))
			var/x = Q[1] + step[1]
			var/y = Q[2] + step[2]
			if (x < 1 || y < 1 || x > HOUSE_PLAN_SIDE || y > HOUSE_PLAN_SIDE || found[HOUSE_AT(x, y)] || !open[HOUSE_AT(x, y)] || furniture_blocks(s, x, y))
				continue
			found[HOUSE_AT(x, y)] = TRUE
			queue += list(list(x, y))
	return found

/// Whether solid furniture stands on a tile.
/datum/house_plan/proc/furniture_blocks(s, x, y)
	var/key = furniture_key(s, x, y)
	return key && house_plan_furniture()[key]["solid"]

// ---- The cellar ----
// A dug tile of the cave level stays up when a mine support or a load-bearing
// buttress braced against a masonry wall stands within 2 tiles of it, or when
// a pre-existing map /turf/wall or outdoor sky turf stands within 1 tile
// (mine_supported() in floor_attackby.dm, which looks 5 seconds after the dig,
// so a support set on the tile at once counts); otherwise it caves in.
// Player-built /obj/covers walls alone are not /turf/wall and undug cave rock
// is /turf/floor/dirt/underground, so neither holds a tile up without a mine
// support or load-bearing buttress. The shaft from the ground floor opens the
// tile under it without that roll. The plan looks for an order to dig the
// cellar in from its shafts, a tile at a time beside one already open, setting
// each piece as soon as its tile is open.

/// Returns TRUE when the cellar is dug at x, y.
/datum/house_plan/proc/dug(x, y)
	return x >= 1 && y >= 1 && x <= HOUSE_PLAN_SIDE && y <= HOUSE_PLAN_SIDE && !isnull(cell(0, x, y))

/// A cellar ladder: a shaft up to the ground floor.
/datum/house_plan/proc/shaft(x, y)
	var/list/P = piece_info(0, x, y)
	return P && P["kind"] == "ladder"

/// Returns TRUE when the cellar tile at x, y has mine support.
/datum/house_plan/proc/mine_support(x, y)
	var/list/P = piece_info(0, x, y)
	return P && P["mine"]

/// Returns list(wx, wy, on_site) of the masonry wall served by a load-bearing
/// buttress on cellar tile x, y, or null when the tile holds no load-bearing
/// brace. Matches mine_supported() in floor_attackby.dm (brace_tier > 0 and a
/// load-bearing braced wall; corbels have brace_tier = 0 and do not count).
/datum/house_plan/proc/mine_brace_wall(x, y, list/site_walls = null)
	var/list/P = piece_info(0, x, y)
	if (!P || P["kind"] != "brace" || !P["plus"])
		return null
	var/d = P["distance"]
	var/list/side = brace_side(0, x, y)
	if (side)
		var/wx = x + side[1] * d
		var/wy = y + side[2] * d
		var/list/W = piece_info(0, wx, wy)
		if (W && W["tier"])
			return list(wx, wy, FALSE)
	if (site_walls)
		for (var/list/step in list(list(0, -1), list(0, 1), list(1, 0), list(-1, 0)))
			var/wx = x + step[1] * d
			var/wy = y + step[2] * d
			if (site_walls["[wx],[wy]"])
				return list(wx, wy, TRUE)
	return null

/// Returns TRUE when a cellar tile at x, y is covered by a range-2 prop in
/// propped, or a range-1 site /turf/wall or outdoor tile when provided.
/datum/house_plan/proc/cellar_point_covered(x, y, list/propped, list/site_edges = null)
	for (var/id in propped)
		var/list/at = splittext(id, ",")
		if (max(abs(text2num(at[1]) - x), abs(text2num(at[2]) - y)) <= 2)
			return TRUE
	if (site_edges)
		for (var/id in site_edges)
			var/list/at = splittext(id, ",")
			if (max(abs(text2num(at[1]) - x), abs(text2num(at[2]) - y)) <= 1)
				return TRUE
	return FALSE

/// list("order" = list("x,y", ...) in the order dug, "unreached" = tiles no
/// open tile leads to, "caved" = tiles reached that cave in whatever the order).
/// Optional site_walls and site_outside supply "x,y" coords of pre-existing
/// map /turf/wall or AREA_OUTSIDE turfs (range 1 in mine_supported()).
/datum/house_plan/proc/dig_order(list/site_walls = null, list/site_outside = null)
	var/use_memo = !site_walls && !site_outside
	if (use_memo)
		if (!memo)
			memo = list()
		var/list/known = memo["dig"]
		if (known)
			return known
	var/list/site_edges = null
	if (site_walls || site_outside)
		site_edges = list()
		if (site_walls)
			for (var/id in site_walls)
				site_edges[id] = TRUE
		if (site_outside)
			for (var/id in site_outside)
				site_edges[id] = TRUE
	var/list/open = list()
	var/list/propped = list() // "x,y" of an active range-2 mine support or braced buttress
	var/list/order = list()
	var/list/brace_targets = list() // "bx,by" -> "wx,wy" for load-bearing braces serving a plan wall
	var/list/brace_on_site = list() // "bx,by" -> TRUE for load-bearing braces serving a pre-existing site /turf/wall
	var/list/wall_braces = list() // "wx,wy" -> list("bx,by", ...) of braces serving that masonry wall
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			var/list/wall_xy = mine_brace_wall(x, y, site_walls)
			if (wall_xy)
				var/bid = "[x],[y]"
				if (wall_xy[3])
					brace_on_site[bid] = TRUE
				else
					var/wid = "[wall_xy[1]],[wall_xy[2]]"
					brace_targets[bid] = wid
					var/list/wb = wall_braces[wid]
					if (!wb)
						wb = list()
						wall_braces[wid] = wb
					wb += bid
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (shaft(x, y))
				var/sid = "[x],[y]"
				open[sid] = TRUE
				order += sid
				if (mine_support(x, y))
					propped[sid] = TRUE
	var/progress = TRUE
	while (progress)
		progress = FALSE
		// A tile that immediately brings a new range-2 prop online comes first,
		// then a masonry wall or brace that helps unlock one, then any covered tile.
		var/best = null
		var/best_rank = 0
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				var/cid = "[x],[y]"
				if (!dug(x, y) || open[cid])
					continue
				if (!open["[x],[y - 1]"] && !open["[x],[y + 1]"] && !open["[x - 1],[y]"] && !open["[x + 1],[y]"])
					continue
				var/activates_prop = mine_support(x, y) || brace_on_site[cid]
				if (!activates_prop && brace_targets[cid] && open[brace_targets[cid]])
					activates_prop = TRUE
				if (!activates_prop && wall_braces[cid])
					for (var/bid in wall_braces[cid])
						if (open[bid])
							activates_prop = TRUE
							break
				var/rank = 0
				if (activates_prop)
					rank = 3
				else if (cellar_point_covered(x, y, propped, site_edges))
					rank = (brace_targets[cid] || wall_braces[cid]) ? 2 : 1
				if (!rank)
					continue
				if (rank > best_rank)
					best = list(x, y)
					best_rank = rank
		if (best)
			var/bx = best[1]
			var/by = best[2]
			var/bid = "[bx],[by]"
			open[bid] = TRUE
			order += bid
			if (mine_support(bx, by) || brace_on_site[bid])
				propped[bid] = TRUE
			if (brace_targets[bid] && open[brace_targets[bid]])
				propped[bid] = TRUE
			if (wall_braces[bid])
				for (var/obid in wall_braces[bid])
					if (open[obid])
						propped[obid] = TRUE
			progress = TRUE
	// What is left: tiles cut off from every shaft, and tiles that cave in.
	var/list/reach = list()
	var/list/queue = list()
	for (var/id in open)
		reach[id] = TRUE
		queue += id
	var/at = 1
	while (at <= queue.len)
		var/list/Q = splittext(queue[at++], ",")
		var/qx = text2num(Q[1])
		var/qy = text2num(Q[2])
		for (var/list/step in list(list(0, -1), list(0, 1), list(-1, 0), list(1, 0)))
			var/nx = qx + step[1]
			var/ny = qy + step[2]
			if (dug(nx, ny) && !reach["[nx],[ny]"])
				reach["[nx],[ny]"] = TRUE
				queue += "[nx],[ny]"
	var/list/unreached = list()
	var/list/caved = list()
	for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
		for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
			if (!dug(x, y) || open["[x],[y]"])
				continue
			if (reach["[x],[y]"])
				caved += "[x],[y]"
			else
				unreached += "[x],[y]"
	var/list/result = list("order" = order, "unreached" = unreached, "caved" = caved)
	if (use_memo)
		memo["dig"] = result
	return result

// ---- What it takes ----

/// The parts drawn: name = how many, pieces first, then floors, roofs and furniture.
/datum/house_plan/proc/parts()
	. = list()
	var/list/pieces = house_plan_pieces()
	var/list/floors = house_plan_floors()
	var/list/roofs = house_plan_roofs()
	var/list/furniture = house_plan_furniture()
	for (var/list/table in list(pieces, floors, roofs, furniture))
		for (var/key in table)
			.[table[key]["name"]] = 0
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!cell(s, x, y))
					continue
				var/key = piece_key(s, x, y)
				if (key)
					.[pieces[key]["name"]]++
				key = floor_key(s, x, y)
				if (key)
					.[floors[key]["name"]]++
				key = roof_key(s, x, y)
				if (key)
					.[roofs[key]["name"]]++
				key = furniture_key(s, x, y)
				if (key)
					.[furniture[key]["name"]]++
	for (var/part in .)
		if (!.[part])
			. -= part

/// The materials for those parts by their usual recipes: material = amount.
/datum/house_plan/proc/materials()
	. = list()
	var/list/count = parts()
	for (var/list/table in list(house_plan_pieces(), house_plan_floors(), house_plan_roofs(), house_plan_furniture()))
		for (var/key in table)
			var/list/row = table[key]
			var/n = count[row["name"]]
			if (!n)
				continue
			var/list/cost = row["cost"]
			for (var/material in cost)
				.[material] += cost[material] * n
	for (var/material in .)
		.[material] = CEILING(.[material], 1)

/// Returns the materials the plan needs as readable text.
/datum/house_plan/proc/materials_text()
	var/list/M = materials()
	var/list/words = list()
	for (var/material in M)
		words += "[M[material]] [material]"
	return words.len ? english_list(words) : "nothing"

/// Returns the building parts the plan needs as readable text.
/datum/house_plan/proc/parts_text()
	var/list/P = parts()
	var/list/words = list()
	for (var/part in P)
		words += house_plan_count_text(P[part], part)
	return words.len ? english_list(words) : "nothing"

/// "3 stone walls", "1 door", "2 stairs".
/proc/house_plan_count_text(n, name)
	if (n == 1 || copytext(name, length(name)) == "s")
		return "[n] [name]"
	if (copytext(name, -5) == "shelf")
		return "[n] [copytext(name, 1, -1)]ves"
	return "[n] [name]s"

/// Returns the list of design problems found in this plan.
/datum/house_plan/proc/problems()
	return design_errors("house_plan", src)

/// Returns the full design check report for this plan.
/datum/house_plan/proc/check_design()
	return design_report("house_plan", src)

/// Returns the readable name of storey s, such as cellar or ground floor.
/proc/house_plan_storey_name(s)
	if (!s)
		return "cellar"
	return s == 1 ? "ground floor" : "[building_storey_name(s)] storey"

/// Returns a readable HTML summary of the plan.
/datum/house_plan/proc/summary_text()
	var/list/lines = list()
	var/top = top_storey()
	var/dug = has_cellar()
	if (!top && !dug)
		return "<b>[name]</b>: a house plan with nothing drawn on it yet."
	var/list/box = extent()
	lines += "<b>[name]</b>: a house plan of [top ? "[top] storey\s" : "nothing above ground"][dug ? " and a cellar" : ""], [box[3] - box[1] + 1] by [box[4] - box[2] + 1] tiles, north to the top of the sheet."
	lines += "It shows [parts_text()]."
	lines += "By the usual recipes that is about [materials_text()]."
	var/datum/design_report/R = check_design()
	lines += R.blocked() ? "<span class='warning'>It cannot be built as drawn:</span>" : "As drawn it can be built."
	lines += R.chat_lines()
	qdel(R)
	for (var/list/N in notes)
		lines += "<i>Note, [house_plan_storey_name(N[1])], tile [N[2]],[N[3]]:</i> [N[4]]"
	return jointext(lines, "<br>")

// ---- Notes ----

/// A note's text with only letters, digits, spaces and plain punctuation, so
/// it reads the same after travelling in a design code.
/proc/house_plan_clean_note(text)
	if (!istext(text))
		return ""
	var/list/kept = list()
	var/length_kept = 0
	for (var/i = 1, i <= length(text) && length_kept < HOUSE_PLAN_NOTE_LENGTH, i++)
		var/c = text2ascii(text, i)
		if (c == 95) // an underscore is a space in a code
			c = 32
		if ((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 32 || c == 33 || c == 40 || c == 41 || c == 43 || c == 45 || c == 46 || c == 58 || c == 61 || c == 63)
			kept += ascii2text(c)
			length_kept++
	return trim(jointext(kept, ""))

/// Returns the note written at storey s, x, y, or null when none.
/datum/house_plan/proc/note_at(s, x, y)
	for (var/list/N in notes)
		if (N[1] == s && N[2] == x && N[3] == y)
			return N[4]
	return null

/// Pins a note to a tile; empty text takes it off. FALSE when the tile is off
/// the sheet or the plan already holds its fill of notes.
/datum/house_plan/proc/set_note(s, x, y, text)
	if (!in_grid(s, x, y))
		return FALSE
	text = house_plan_clean_note(text)
	for (var/list/N in notes)
		if (N[1] == s && N[2] == x && N[3] == y)
			if (length(text))
				N[4] = text
			else
				notes -= list(N)
			return TRUE
	if (!length(text))
		return TRUE
	if (notes.len >= HOUSE_PLAN_NOTES_MAX)
		return FALSE
	notes += list(list(s, x, y, text))
	return TRUE

// ---- Design codes ----

/// Returns text cleaned up for use as a plan name, or house when it is empty.
/proc/house_plan_clean_name(text)
	if (!istext(text))
		return "house"
	text = replacetext(replacetext(replacetext(text, "/", " "), ";", " "), ",", " ")
	text = trim(sanitize(copytext(text, 1, HOUSE_PLAN_NAME_MAX + 1)))
	return length(text) ? text : "house"

/// Returns the plan encoded as a shareable design code.
/datum/house_plan/proc/to_code()
	var/list/runs = list()
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			var/x = 1
			while (x <= HOUSE_PLAN_SIDE)
				var/text = cell(s, x, y)
				if (!text)
					x++
					continue
				var/n = 1
				while (x + n <= HOUSE_PLAN_SIDE && cell(s, x + n, y) == text)
					n++
				runs += "[s],[x],[y],[n],[text]"
				x += n
	var/list/pinned = list()
	for (var/list/N in notes)
		pinned += "[N[1]],[N[2]],[N[3]],[replacetext(N[4], " ", "_")]"
	. = "C13HOUSE/1/[replacetext(house_plan_clean_name(name), " ", "_")]/[jointext(runs, ";")]/[jointext(pinned, ";")]"
	var/list/laid = list()
	for (var/s = 2, s <= HOUSE_PLAN_STOREYS, s++)
		if (is_loft(s))
			laid += "[s]"
	if (laid.len)
		. += "/[jointext(laid, ",")]"

/// Returns a plan decoded from code, or null when the code is not valid.
/proc/house_plan_from_code(code)
	var/list/F = design_code_fields(code, "HOUSE", DESIGN_CODE_HOUSE_MAX)
	if (!F || (F.len != 3 && F.len != 4))
		return null
	var/datum/house_plan/D = new
	if (F.len == 4 && length(F[4]))
		for (var/n in splittext(F[4], ","))
			if (!D.set_loft(text2num(n), TRUE))
				qdel(D)
				return null
	D.name = house_plan_clean_name(replacetext(F[1], "_", " "))
	for (var/run in (length(F[2]) ? splittext(F[2], ";") : list()))
		var/list/T = splittext(run, ",")
		if (T.len != 5 || (length(T[5]) != 3 && length(T[5]) != 4))
			qdel(D)
			return null
		var/s = text2num(T[1])
		var/x = text2num(T[2])
		var/y = text2num(T[3])
		var/n = text2num(T[4])
		if (!isnum(n) || n != round(n) || n < 1 || !D.in_grid(s, x, y) || !D.in_grid(s, x + n - 1, y) || copytext(T[5], 1, 5) == "---" || copytext(T[5], 4) == "-")
			qdel(D)
			return null
		for (var/i = 0, i < n, i++)
			if (D.cell(s, x + i, y) || !D.set_cell(s, x + i, y, copytext(T[5], 1, 2), copytext(T[5], 2, 3), copytext(T[5], 3, 4), copytext(T[5], 4, 5)))
				qdel(D)
				return null
	var/list/pinned = length(F[3]) ? splittext(F[3], ";") : list()
	if (pinned.len > HOUSE_PLAN_NOTES_MAX)
		qdel(D)
		return null
	for (var/note in pinned)
		var/list/T = splittext(note, ",")
		if (T.len != 4)
			qdel(D)
			return null
		var/s = text2num(T[1])
		var/x = text2num(T[2])
		var/y = text2num(T[3])
		var/text = house_plan_clean_note(T[4])
		if (!D.in_grid(s, x, y) || !length(text) || D.note_at(s, x, y) || !D.set_note(s, x, y, text))
			qdel(D)
			return null
	return D

// ---- Ready-made plans ----

// Draws rows of keys on storey s with its top left tile at west, north. Each
// tile is three characters, floor piece roof (and a fourth, furniture), tiles split by spaces; "..."
// leaves a tile as it is.
/// Draws text rows onto storey s starting at the west and north corner.
/datum/house_plan/proc/draw_rows(s, west, north, list/rows)
	for (var/r = 1, r <= rows.len, r++)
		var/list/tiles = splittext(rows[r], " ")
		for (var/c = 1, c <= tiles.len, c++)
			var/text = tiles[c]
			if (text == "...")
				continue
			set_cell(s, west + c - 1, north + r - 1, copytext(text, 1, 2), copytext(text, 2, 3), copytext(text, 3, 4), copytext(text, 4, 5))

/// Each one can be built as drawn (the probe checks).
/proc/house_plan_examples()
	. = list()
	// A one-room cabin: timber walls on bare ground under thatch.
	var/datum/house_plan/cabin = new
	cabin.name = "cabin"
	cabin.draw_rows(1, 8, 8, list(
		"-Tt -Tt -Nt -Tt -Tt",
		"-Tt --t --t --t -Tt",
		"-Nt --t --t --t -Tt",
		"-Tt -Tt -Dt -Tt -Tt",
	))
	cabin.set_note(1, 9, 9, "Hearth here")
	. += cabin
	// Two timber storeys: a roof support under the middle of the wide room,
	// stairs in a corner with the tile above left open and roofed over on
	// the top storey.
	var/datum/house_plan/house = new
	house.name = "two-storey house"
	house.draw_rows(1, 7, 7, list(
		"-Tw -Tw -Nw -Tw -Nw -Tw -Tw",
		"-Tw wU- w-w w-w w-w w-w -Tw",
		"-Nw w-w w-w wRw w-w w-w -Nw",
		"-Tw w-w w-w w-w w-w w-w -Tw",
		"-Tw w-w w-w w-w w-w w-w -Tw",
		"-Tw -Tw -Tw -Dw -Tw -Tw -Tw",
	))
	house.draw_rows(2, 7, 7, list(
		"-Tw -Tw -Nw -Tw -Nw -Tw -Tw",
		"-Tw --w --w --w --w --w -Tw",
		"-Nw --w --w -Rw --w --w -Nw",
		"-Tw --w --w --w --w --w -Tw",
		"-Tw --w --w --w --w --w -Tw",
		"-Tw -Tw -Tw -Nw -Tw -Tw -Tw",
	))
	house.set_note(2, 12, 8, "Beds upstairs")
	. += house
	// Three storeys of stone on a stone floor with a pillar up the middle,
	// a ladder in one corner and the next in the other.
	var/datum/house_plan/tower = new
	tower.name = "stone tower house"
	tower.draw_rows(1, 8, 8, list(
		"sSc sSc sSc sSc sSc",
		"sSc sH- s-c s-c sSc",
		"sSc s-c sPc s-c sSc",
		"sSc s-c s-c s-c sSc",
		"sSc sSc sDc sSc sSc",
	))
	tower.draw_rows(2, 8, 8, list(
		"-Sc -Sc -Mc -Sc -Sc",
		"-Sc --c --c -H- -Sc",
		"-Mc --c -Pc --c -Mc",
		"-Sc --c --c --c -Sc",
		"-Sc -Sc -Mc -Sc -Sc",
	))
	tower.draw_rows(3, 8, 8, list(
		"-Sc -Sc -Mc -Sc -Sc",
		"-Sc --c --c --c -Sc",
		"-Mc --c -Pc --c -Mc",
		"-Sc --c --c --c -Sc",
		"-Sc -Sc -Mc -Sc -Sc",
	))
	tower.set_note(1, 11, 11, "Store room. Beds on the top storey")
	. += tower

// ---- The sheet ----

/// Returns the house plan stored in this sheet's draught code, or null if blank.
/obj/item/ship_draught/proc/house_plan()
	return draught_code ? house_plan_from_code(draught_code) : null

/// Returns TRUE when this sheet's draught code holds a house plan.
/obj/item/ship_draught/proc/house_plan_kind()
	return draught_code && design_code_kind(draught_code) == "HOUSE"

/// Stores house plan D on the sheet and renames it, or clears the sheet if D is null.
/obj/item/ship_draught/proc/take_house(datum/house_plan/D)
	draught_code = D ? D.to_code() : ""
	name = D ? "house plan ([D.name])" : initial(name)
	on_saved()

/// Shows H the menu of actions for a house sheet, such as drawing, pegging out the plan or pulling up the pegs.
/obj/item/ship_draught/proc/house_sheet_menu(mob/living/human/H, datum/house_plan/D)
	var/pegged = peg_z && length(peg_set)
	var/list/options = list("Draw on the sheet", pegged ? "Peg out the storey I stand on" : "Peg it out on the ground")
	var/share = pegged ? peg_share_label(H, peg_set) : null
	if (pegged)
		options += "Pull up the pegs and forget the site"
	else if (peg_z)
		options += "Forget the site"
	if (share)
		options += share
	var/trace = peg_z ? "Trace the storey I stand on" : "Trace the building around me"
	options += trace
	options += list(DRAUGHT_EXPORT_LABEL, DRAUGHT_IMPORT_LABEL, "Cancel")
	var/text = D.summary_text()
	if (pegged)
		text += "<br>[house_pegs_text()]"
	var/site = peg_set
	var/choice = draught_pick_action(H, text, options)
	if (!choice || peg_set != site)
		return
	if (share && choice == share)
		peg_share_toggle(H, peg_set)
	else if (choice == "Draw on the sheet")
		open_house_designer(H)
	else if (choice == "Peg it out on the ground" || choice == "Peg out the storey I stand on")
		var/datum/house_plan/now = house_plan()
		if (now)
			house_peg_menu(H, now)
			qdel(now)
	else if (choice == trace)
		house_trace_menu(H)
	else if (choice == "Pull up the pegs and forget the site" || choice == "Forget the site")
		house_pegs_forget(H)
	else if (choice == DRAUGHT_EXPORT_LABEL)
		draught_export(H, D.name)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		draught_import(H)

#undef HOUSE_PLAN_NAME_MAX
#undef HOUSE_PLAN_SOFT_STOREYS
#undef HOUSE_PLAN_GROUND_STRENGTH
#undef HOUSE_AT
