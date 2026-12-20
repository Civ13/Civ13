// Full-source probe: how many storeys each building material carries
// (code/__defines/building_tiers.dm, building_support_tier), on towers built
// as storeys of the surface. Each material's tower stands to its own number
// and no higher, a chain is as strong as its weakest storey, soft ground
// stops any wall at two, the top storey is the last one that can be drawn,
// and the quick search that answers "is it held" (storey_held) agrees with
// the full one (storey_support_info) while looking at far fewer floors.
/world
	hub = ""
	visibility = 0
	maxx = 60
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/storey_limits_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_limits_probe/New()
	map = src

/turf/floor/plating/storey_limits_probe

var/storey_limits_probe_checks = 0

/proc/storey_limits_probe_assert(ok, label)
	storey_limits_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/// The tier of a new thing of path on a spare tile, standing on storey (0 the ground).
/proc/storey_limits_probe_tier(path, storey = 0)
	var/turf/T = locate(58, 28, 1)
	var/atom/A = new path(T)
	if (storey && istype(A, /obj/structure/loft))
		var/obj/structure/loft/L = A
		L.storey = storey
	. = A.building_support_tier()
	qdel(A)

/// Stands a one-tile tower on T: a ground support of ground_path, then a floor and a support of upper_path on each storey up to top.
/// An upper support is a loft wall (set on its storey) or a pillar or beam (put up there as a fitting).
/proc/storey_limits_probe_tower(turf/T, ground_path, upper_path, top, weak_path = null, weak_storey = 0)
	new ground_path(T)
	for (var/s = 1 to top)
		var/obj/structure/loft/built/F = new(T)
		F.storey = s
		var/path = s == weak_storey ? weak_path : upper_path
		var/atom/movable/S = new path(T)
		if (istype(S, /obj/structure/loft))
			var/obj/structure/loft/W = S
			W.storey = s
		else
			var/obj/O = S
			O.storey_fitting = s

/// Returns TRUE when the tower on T holds a floor on storey s, by the quick search and the full one alike.
/proc/storey_limits_probe_holds(turf/T, s)
	var/quick = storey_held(T, s)
	var/full = !!storey_support_info(T, s)
	storey_limits_probe_assert(quick == full, "quick_and_full_search_agree_[T.x]_[s]")
	return quick

/proc/storey_limits_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/storey_limits_probe
	if (!terrain_height_levels)
		terrain_height_levels = terrain_height_level_table()
	building_collapse_running = TRUE
	storey_limits_probe_assert(world.byond_version == 516 && world.byond_build == 1693, "pinned_native_engine")

	// The numbers, lowest to highest, and the top one is the last storey that can be drawn.
	storey_limits_probe_assert(BUILDING_TIER_LIGHT == 2 && BUILDING_TIER_WOOD == 4 && BUILDING_TIER_CLAY == 6 && BUILDING_TIER_STONE == 10 && BUILDING_TIER_CONCRETE == 20 && BUILDING_TIER_STEEL == 36, "tier_numbers")
	storey_limits_probe_assert(BUILDING_UNFOUNDED_STOREYS == BUILDING_TIER_LIGHT, "soft_ground_carries_what_a_light_wall_does")
	storey_limits_probe_assert(storey_hide_level(BUILDING_TIER_STEEL) && !storey_hide_level(BUILDING_TIER_STEEL + 1), "steel_reaches_the_last_drawn_storey")
	storey_limits_probe_assert(STOREY_SUPPORT_DEPTH > BUILDING_TIER_STEEL * 2, "search_depth_covers_every_storey")

	// Every kind of support carries what its material does.
	var/list/expected = list(
		/obj/covers/jail/woodjail = BUILDING_TIER_BARS,
		/obj/covers/jail/steeljail = BUILDING_TIER_BARS,
		/obj/covers/straw_wall = BUILDING_TIER_LIGHT,
		/obj/covers/tent = BUILDING_TIER_LIGHT,
		/obj/covers/divider_wall = BUILDING_TIER_LIGHT,
		/obj/covers/wood_wall/bamboo = BUILDING_TIER_LIGHT,
		/obj/covers/wood_wall/shoji = BUILDING_TIER_LIGHT,
		/obj/covers/wood_wall/shoji_divider = BUILDING_TIER_LIGHT,
		/obj/covers/wood_wall/particle_board = BUILDING_TIER_LIGHT,
		/obj/covers/dirt_wall = BUILDING_TIER_LIGHT,
		/obj/covers/cob_wall = BUILDING_TIER_LIGHT,
		/obj/covers/adobe_wall = BUILDING_TIER_LIGHT,
		/obj/covers/snow_wall/blocks = BUILDING_TIER_LIGHT,
		/obj/covers/wood_wall = BUILDING_TIER_WOOD,
		/obj/covers/wood_wall/log = BUILDING_TIER_WOOD,
		/obj/covers/wood_wall/medieval = BUILDING_TIER_WOOD,
		/obj/covers/wood_wall/nordic = BUILDING_TIER_WOOD,
		/obj/covers/wood_wall/oriental = BUILDING_TIER_WOOD,
		/obj/structure/roof_support = BUILDING_TIER_WOOD,
		/obj/structure/simple_door/key_door/anyone/wood = BUILDING_TIER_WOOD,
		/obj/structure/window_frame = BUILDING_TIER_WOOD,
		/obj/structure/window_frame/shoji = BUILDING_TIER_LIGHT,
		/obj/structure/window_frame/bamboo = BUILDING_TIER_LIGHT,
		/obj/covers/clay_wall = BUILDING_TIER_CLAY,
		/obj/covers/clay_wall/sumerian = BUILDING_TIER_CLAY,
		/obj/covers/clay_wall/redearth = BUILDING_TIER_CLAY,
		/obj/covers/sovietwall = BUILDING_TIER_CLAY,
		/obj/structure/window_frame/clay = BUILDING_TIER_CLAY,
		/obj/structure/window_frame/sumerian = BUILDING_TIER_CLAY,
		/obj/covers/stone_wall = BUILDING_TIER_STONE,
		/obj/covers/stone_wall/brick = BUILDING_TIER_STONE,
		/obj/covers/brick_wall = BUILDING_TIER_STONE,
		/obj/covers/marble_wall = BUILDING_TIER_STONE,
		/obj/covers/sandstone_wall = BUILDING_TIER_STONE,
		/obj/covers/slate = BUILDING_TIER_STONE,
		/obj/structure/mine_support/stone = BUILDING_TIER_STONE,
		/obj/structure/mine_support/stone/marble = BUILDING_TIER_STONE,
		/obj/structure/window_frame/stone = BUILDING_TIER_STONE,
		/obj/structure/window_frame/brick = BUILDING_TIER_STONE,
		/obj/covers/cement_wall = BUILDING_TIER_CONCRETE,
		/obj/covers/vault = BUILDING_TIER_CONCRETE,
		/obj/structure/mine_support/stone/concrete = BUILDING_TIER_CONCRETE,
		/obj/covers/metal = BUILDING_TIER_STEEL,
		/obj/structure/roof_support/admin = BUILDING_TIER_STEEL)
	for (var/path in expected)
		var/tier = storey_limits_probe_tier(path)
		storey_limits_probe_assert(tier == expected[path], "tier_of_[path]_is_[tier]_not_[expected[path]]")
	storey_limits_probe_assert(storey_limits_probe_tier(/obj/structure/loft/wall/built, 1) == BUILDING_TIER_WOOD, "wooden_loft_wall_tier")
	storey_limits_probe_assert(storey_limits_probe_tier(/obj/structure/loft/wall/built/stone, 1) == BUILDING_TIER_STONE, "stone_loft_wall_tier")
	var/summary = building_tier_summary()
	for (var/n in list(BUILDING_TIER_LIGHT, BUILDING_TIER_WOOD, BUILDING_TIER_CLAY, BUILDING_TIER_STONE, BUILDING_TIER_CONCRETE, BUILDING_TIER_STEEL))
		storey_limits_probe_assert(findtext(summary, " [n]"), "the_builder_is_told_[n]")

	// A tower of each material on founded ground stands to its number and no higher.
	var/turf/timber = locate(3, 3, 1)
	storey_limits_probe_tower(timber, /obj/covers/wood_wall/log, /obj/structure/loft/wall/built, BUILDING_TIER_WOOD)
	storey_limits_probe_assert(storey_limits_probe_holds(timber, BUILDING_TIER_WOOD), "timber_carries_four_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(timber, BUILDING_TIER_WOOD + 1), "timber_stops_at_four")
	var/told = storey_support_error(timber, BUILDING_TIER_WOOD + 1)
	storey_limits_probe_assert(findtext(told, "timber [BUILDING_TIER_WOOD]") && findtext(told, "stone and brick [BUILDING_TIER_STONE]"), "the_refusal_names_the_numbers")

	var/turf/stone = locate(7, 3, 1)
	storey_limits_probe_tower(stone, /obj/covers/stone_wall, /obj/structure/loft/wall/built/stone, BUILDING_TIER_STONE)
	storey_limits_probe_assert(storey_limits_probe_holds(stone, BUILDING_TIER_STONE), "stone_carries_ten_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(stone, BUILDING_TIER_STONE + 1), "stone_stops_at_ten")
	var/list/info = storey_support_info(stone, BUILDING_TIER_STONE)
	storey_limits_probe_assert(info && info[1] == BUILDING_TIER_STONE && info[2] == BUILDING_TIER_STONE, "the_full_search_gives_storey_and_strength")

	var/turf/clay = locate(11, 3, 1)
	storey_limits_probe_tower(clay, /obj/covers/clay_wall, /obj/structure/loft/wall/built/stone, BUILDING_TIER_CLAY)
	storey_limits_probe_assert(storey_limits_probe_holds(clay, BUILDING_TIER_CLAY), "clay_brick_carries_six_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(clay, BUILDING_TIER_CLAY + 1), "clay_brick_stops_at_six_under_stone_walls")

	var/turf/concrete = locate(15, 3, 1)
	storey_limits_probe_tower(concrete, /obj/covers/cement_wall, /obj/structure/mine_support/stone/concrete, BUILDING_TIER_CONCRETE)
	storey_limits_probe_assert(storey_limits_probe_holds(concrete, BUILDING_TIER_CONCRETE), "concrete_carries_twenty_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(concrete, BUILDING_TIER_CONCRETE + 1), "concrete_stops_at_twenty")

	var/turf/steel = locate(19, 3, 1)
	storey_limits_probe_tower(steel, /obj/covers/metal, /obj/structure/roof_support/admin, BUILDING_TIER_STEEL)
	storey_limits_probe_assert(storey_limits_probe_holds(steel, BUILDING_TIER_STEEL), "steel_carries_every_storey_that_can_be_drawn")
	storey_limits_probe_assert(!storey_limits_probe_holds(steel, BUILDING_TIER_STEEL + 1), "nothing_carries_more")

	var/turf/light = locate(23, 3, 1)
	storey_limits_probe_tower(light, /obj/covers/straw_wall, /obj/structure/loft/wall/built, BUILDING_TIER_LIGHT)
	storey_limits_probe_assert(storey_limits_probe_holds(light, BUILDING_TIER_LIGHT), "straw_carries_two_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(light, BUILDING_TIER_LIGHT + 1), "straw_stops_at_two_under_timber_walls")

	// A chain is as strong as its weakest storey: one timber storey in a stone tower.
	var/turf/mixed = locate(27, 3, 1)
	storey_limits_probe_tower(mixed, /obj/covers/stone_wall, /obj/structure/loft/wall/built/stone, 8, /obj/structure/loft/wall/built, 2)
	storey_limits_probe_assert(storey_limits_probe_holds(mixed, BUILDING_TIER_WOOD), "a_timber_storey_carries_its_four")
	for (var/s = BUILDING_TIER_WOOD + 1 to 9)
		storey_limits_probe_assert(!storey_limits_probe_holds(mixed, s), "stone_over_a_timber_storey_stops_at_four_[s]")

	// Soft ground carries two storeys whatever stands on it; a stone floor under the wall is a foundation.
	var/turf/soft = new /turf/floor/dirt(locate(31, 3, 1))
	storey_limits_probe_tower(soft, /obj/covers/stone_wall, /obj/structure/loft/wall/built/stone, 4)
	storey_limits_probe_assert(storey_limits_probe_holds(soft, BUILDING_UNFOUNDED_STOREYS), "soft_ground_carries_two_storeys")
	storey_limits_probe_assert(!storey_limits_probe_holds(soft, BUILDING_UNFOUNDED_STOREYS + 1), "soft_ground_stops_stone_at_two")
	new /obj/covers/cobblestone(soft)
	storey_limits_probe_assert(storey_limits_probe_holds(soft, 5), "a_stone_floor_under_the_wall_is_a_foundation")

	// Jail bars keep the roof over a cell up and carry no storey above it, wood and steel alike.
	storey_limits_probe_assert(BUILDING_TIER_BARS == 1 && BUILDING_TIER_BARS < BUILDING_TIER_LIGHT, "bars_carry_one_slab")
	var/cell_x = 3
	for (var/bars_path in list(/obj/covers/jail/woodjail, /obj/covers/jail/steeljail))
		var/turf/cell = locate(cell_x, 22, 1)
		cell_x += 6
		storey_limits_probe_tower(cell, bars_path, /obj/structure/loft/wall/built/stone, 2)
		var/list/cell_roof = building_slab_info(cell, list())
		storey_limits_probe_assert(cell_roof && cell_roof[1] == 1 && cell_roof[2] == BUILDING_TIER_BARS, "bars_hold_the_roof_over_the_cell_[bars_path]")
		storey_limits_probe_assert(!building_design_error(cell), "a_roof_may_be_built_on_bars_[bars_path]")
		storey_limits_probe_assert(storey_limits_probe_holds(cell, 1), "bars_hold_the_floor_laid_as_that_roof_[bars_path]")
		storey_limits_probe_assert(!storey_limits_probe_holds(cell, 2), "a_stone_wall_over_bars_carries_no_second_storey_[bars_path]")
		// A real wall beside the bars, carried up a storey, holds the storey above the cell.
		var/turf/beside = locate(cell.x + 1, 22, 1)
		storey_limits_probe_tower(beside, /obj/covers/stone_wall, /obj/structure/loft/wall/built/stone, 1)
		storey_limits_probe_assert(storey_limits_probe_holds(cell, 2), "a_wall_beside_the_bars_carries_the_storey_above_[bars_path]")

	// A wide house: the quick search and the full one agree on every tile of every
	// storey, held or not. Stone walls round a 7 by 7 room, a timber post in the
	// middle, one corner's walls left out from the third storey up.
	var/list/house = list()
	for (var/x = 36 to 42)
		for (var/y = 10 to 16)
			var/turf/T = locate(x, y, 1)
			house += T
			var/edge = x == 36 || x == 42 || y == 10 || y == 16
			var/corner = x >= 40 && y >= 14
			if (edge)
				new /obj/covers/stone_wall(T)
			else if (x == 39 && y == 13)
				new /obj/structure/roof_support(T)
			for (var/s = 1 to 6)
				var/obj/structure/loft/built/F = new(T)
				F.storey = s
				if (edge && !(corner && s >= 3))
					var/obj/structure/loft/wall/built/stone/W = new(T)
					W.storey = s
				else if (x == 39 && y == 13)
					var/obj/structure/roof_support/post = new(T)
					post.storey_fitting = s
	var/held = 0
	var/unheld = 0
	for (var/turf/T in house)
		for (var/s = 1 to 7)
			if (storey_limits_probe_holds(T, s))
				held++
			else
				unheld++
	storey_limits_probe_assert(held > 200 && unheld > 20, "the_wide_house_has_held_and_unheld_floors_[held]_[unheld]")
	storey_limits_probe_assert(storey_limits_probe_holds(locate(39, 13, 1), BUILDING_TIER_WOOD) && !storey_limits_probe_holds(locate(39, 13, 1), BUILDING_TIER_WOOD + 1), "the_post_in_the_middle_carries_four")
	// The open corner has no wall within reach from the third storey up: the post, three tiles off, holds its floor as far as timber carries.
	storey_limits_probe_assert(storey_limits_probe_holds(locate(42, 16, 1), BUILDING_TIER_WOOD) && !storey_limits_probe_holds(locate(42, 16, 1), BUILDING_TIER_WOOD + 1), "the_open_corner_hangs_on_the_post")

	// The quick search goes down one chain: in a tall wide tower it looks at a few
	// floors a storey, where the full search looks at every floor of the house.
	var/list/tower = list()
	for (var/x = 46 to 52)
		for (var/y = 10 to 16)
			var/turf/T = locate(x, y, 1)
			tower += T
			var/edge = x == 46 || x == 52 || y == 10 || y == 16
			if (edge)
				new /obj/covers/metal(T)
			for (var/s = 1 to BUILDING_TIER_STEEL)
				var/obj/structure/loft/built/F = new(T)
				F.storey = s
				if (edge)
					var/obj/structure/roof_support/admin/beam = new(T)
					beam.storey_fitting = s
	var/turf/mid = locate(49, 13, 1)
	storey_limits_probe_assert(storey_limits_probe_holds(mid, BUILDING_TIER_STEEL), "a_wide_steel_tower_stands_to_the_top")
	var/list/quick_memo = list()
	storey_limits_probe_assert(storey_support_info(mid, BUILDING_TIER_STEEL, quick_memo, 0, BUILDING_TIER_STEEL), "quick_search_finds_a_chain")
	var/quick_floors = 0
	for (var/key in quick_memo)
		if (findtext(key, "storey ") == 1)
			quick_floors++
	var/list/full_memo = list()
	storey_limits_probe_assert(storey_support_info(mid, BUILDING_TIER_STEEL, full_memo), "full_search_finds_the_strongest")
	var/full_floors = 0
	for (var/key in full_memo)
		if (findtext(key, "storey ") == 1)
			full_floors++
	storey_limits_probe_assert(quick_floors <= BUILDING_TIER_STEEL * 2, "quick_search_looks_at_few_floors_[quick_floors]")
	storey_limits_probe_assert(full_floors > quick_floors * 5, "full_search_looks_at_the_whole_house_[full_floors]_[quick_floors]")
	// Take the ground walls away on one side: the floors over them are found unheld, and the rest still stand.
	var/obj/structure/loft/built/top_floor = null
	for (var/obj/structure/loft/built/F in mid)
		if (F.storey == BUILDING_TIER_STEEL)
			top_floor = F
	storey_limits_probe_assert(top_floor && top_floor.storey_supported(), "the_top_floor_is_held")
	for (var/turf/T in tower)
		for (var/obj/structure/roof_support/admin/beam in T)
			if (beam.storey_fitting == 1)
				qdel(beam)
	storey_limits_probe_assert(!top_floor.storey_supported() && !storey_limits_probe_holds(mid, 2), "no_first_storey_supports_nothing_above_stands")
	storey_limits_probe_assert(storey_limits_probe_holds(locate(47, 13, 1), 1) && !storey_limits_probe_holds(locate(47, 13, 1), 2), "the_first_floor_still_rests_on_the_ground_walls")

	// The floor plan lists ten storeys of a taller house: the ones nearest the viewer's own.
	var/list/columns = list("0,0" = TRUE)
	var/list/listed = storey_plan_storeys_on(1, steel.x, steel.y, 1, 1, columns, 30)
	storey_limits_probe_assert(listed.len == 10 && (30 in listed) && listed[1] == 25 && listed[10] == 34, "the_plan_lists_the_storeys_round_the_viewer")
	listed = storey_plan_storeys_on(1, steel.x, steel.y, 1, 1, columns, 0)
	storey_limits_probe_assert(listed.len == 10 && listed[1] == 0 && listed[10] == 9, "from_the_ground_the_plan_lists_the_lowest")
	listed = storey_plan_storeys_on(1, steel.x, steel.y, 1, 1, columns, BUILDING_TIER_STEEL)
	storey_limits_probe_assert(listed.len == 10 && listed[10] == BUILDING_TIER_STEEL, "from_the_top_the_plan_lists_the_highest")
	listed = storey_plan_storeys_on(1, timber.x, timber.y, 1, 1, columns, 2)
	storey_limits_probe_assert(listed.len == BUILDING_TIER_WOOD + 1, "a_low_house_is_listed_whole")

/world/New()
	OpenPort("none")
	var/error = null
	try
		storey_limits_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = storey_limits_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
