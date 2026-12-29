// Native probe for walls of every kind on a storey (storey_walls.dm): crafted
// whole, raised course by course and finished from a frame, each on the
// builder's floor with nothing left in the room below; look, strength, joins,
// taking down, and a save entry round trip.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_walls/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	fps = 20
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/storey_walls_probe/New()
	return
var/storey_walls_probe_failures = 0
var/storey_walls_probe_checks = 0
var/storey_walls_probe_runtime_error = FALSE

/proc/storey_walls_probe_check(condition, label)
	storey_walls_probe_checks++
	if (!condition)
		storey_walls_probe_failures++
		world.log << "FAIL: [label]"

/world/Error(exception/e)
	storey_walls_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		build_research_tree()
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
		GLOB.nanomanager = new /datum/nanomanager
		map = new /obj/map_metadata/storey_walls_probe
		map.ordinal_age = 8
		load_recipes()
		start_timers()
		building_collapse_running = TRUE // nothing falls while the probe builds
		storey_walls_probe_run()
	catch(var/exception/e)
		storey_walls_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = storey_walls_probe_failures, "checks" = storey_walls_probe_checks, "runtime_error" = storey_walls_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/storey_walls_probe_hold(mob/living/human/U, obj/item/I)
	if (U.l_hand)
		U.l_hand.loc = null
	I.loc = U
	U.hand = TRUE
	U.l_hand = I

/// Puts U up on the loft of T.
/proc/storey_walls_probe_up(mob/living/human/U, turf/T, storey = 1)
	U.loft_floor = null
	U.forceMove(T)
	U.loft_floor = loft_at(T, storey)
	U.invisibility = storey_hide_level(storey)

/// What stands on T: list(storey walls and works up there, walls on the ground).
/proc/storey_walls_probe_count(turf/T)
	var/up = 0
	var/down = 0
	for (var/obj/O in T)
		if (QDELETED(O))
			continue
		if (istype(O, /obj/structure/loft/wall/built) || istype(O, /obj/structure/storey_wall_works))
			up++
		else if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (C.wall)
				down++
	return list(up, down)

/proc/storey_walls_probe_wall(turf/T)
	for (var/obj/structure/loft/wall/built/W in T)
		if (!QDELETED(W))
			return W

/proc/storey_walls_probe_clear(turf/T)
	for (var/obj/O in T)
		if (istype(O, /obj/structure/loft/built) || istype(O, /obj/roof) || istype(O, /obj/structure/mine_support))
			continue
		if (istype(O, /obj/structure) || istype(O, /obj/covers) || istype(O, /obj/item))
			qdel(O)

/// Units of path lying on T on storey.
/proc/storey_walls_probe_units(turf/T, path, storey)
	. = 0
	for (var/obj/item/I in T)
		if (QDELETED(I) || I.type != path || storey_of(I) != storey)
			continue
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			. += S.amount
		else
			. += (I.loose_pile_max ? I.amount : 1)

/proc/storey_walls_probe_reload(obj/thing, turf/site)
	var/map_storage/storage = new("storey_walls_probe")
	storage.saving_z = site.z
	var/savefile/saved = new()
	saved["/format_version"] << 2
	var/ref = storage.BuildVarDirectory(saved, thing, 1)
	qdel(thing)
	storage.clear_bookkeeping()
	var/obj/restored = storage.Load_Entry(saved, ref, starting_loc = site)
	restored?.after_load()
	return restored

/// Every wall recipe in a list of them, title = recipe.
/proc/storey_walls_probe_recipes(list/from, list/found)
	for (var/entry in from)
		if (istype(entry, /datum/stack_recipe_list))
			var/datum/stack_recipe_list/more = entry
			storey_walls_probe_recipes(more.recipes, found)
		else if (istype(entry, /datum/stack_recipe))
			var/datum/stack_recipe/R = entry
			if (ispath(R.result_type, /obj/covers))
				var/obj/covers/C = R.result_type
				if (initial(C.wall))
					found[R.title] = R
	return found

/proc/storey_walls_probe_run()
	for (var/x = 8 to 24)
		for (var/y = 8 to 12)
			new /obj/roof/wood(locate(x, y, 1))
			var/obj/structure/loft/built/F = new(locate(x, y, 1))
			F.storey = 1
	var/mob/living/human/builder = new(locate(10, 10, 1))
	builder.canmove = TRUE
	builder.stat = CONSCIOUS
	builder.a_intent = I_HELP
	builder.stats = list("strength" = list(200, 200), "crafting" = list(220, 220))
	var/obj/item/weapon/hammer/hammer = new
	storey_walls_probe_kinds()
	storey_walls_probe_crafted(builder, hammer)
	storey_walls_probe_courses(builder, hammer)
	storey_walls_probe_frames(builder, hammer)
	storey_walls_probe_joins(builder)
	storey_walls_probe_refusals(builder)
	storey_walls_probe_hung(builder, hammer)
	storey_walls_probe_apart()

// Every kind: as strong and as drawn as the same wall on the ground.
/proc/storey_walls_probe_kinds()
	var/turf/ground = locate(30, 30, 1)
	var/turf/up = locate(9, 9, 1)
	var/kinds = 0
	for (var/path in typesof(/obj/covers))
		if (!storey_wall_type(path) || storey_wall_courses(path))
			continue
		kinds++
		var/obj/covers/C = new path(ground)
		var/obj/structure/loft/wall/built/W = storey_wall_raise(path, up, 1)
		storey_walls_probe_check(W.building_support_tier() == C.building_support_tier(), "[path] carries [W.building_support_tier()], on the ground [C.building_support_tier()]")
		storey_walls_probe_check(W.tilt_texture() == C.tilt_texture(), "[path] picture [W.tilt_texture()], on the ground [C.tilt_texture()]")
		storey_walls_probe_check(W.name == C.name && W.icon == C.icon && W.icon_state == C.icon_state, "[path] looks [W.icon_state], on the ground [C.icon_state]")
		storey_walls_probe_check(W.storey == 1 && W.blocks && W.ghost && W.invisibility == storey_hide_level(1), "[path] stands on the storey")
		storey_walls_probe_check(!up.density && !up.has_opaque_atom, "[path] leaves the room below open")
		qdel(C)
		qdel(W)
	world.log << "kinds of wall: [kinds]"
	storey_walls_probe_check(kinds >= 30, "wall kinds known ([kinds])")

// Every wall recipe in the crafting menus, made by someone upstairs.
/proc/storey_walls_probe_crafted(mob/living/human/builder, obj/item/hammer)
	var/made = 0
	var/refused = 0
	var/turf/site = locate(12, 10, 1)
	for (var/stock_type in list(/obj/item/stack/material/wood, /obj/item/stack/material/stone, /obj/item/stack/material/marble, /obj/item/stack/material/sandstone, /obj/item/stack/material/particle_board, /obj/item/stack/material/stonebrick, /obj/item/stack/material/marblebrick, /obj/item/stack/material/steel))
		var/obj/item/stack/material/stock = new stock_type(null, 50, FALSE)
		storey_walls_probe_up(builder, site)
		storey_walls_probe_hold(builder, stock)
		stock.material.generate_recipes_civs(faction = "crustacean", user = builder)
		var/list/found = storey_walls_probe_recipes(stock.material.recipes, list())
		for (var/title in found)
			var/datum/stack_recipe/R = found[title]
			storey_walls_probe_clear(site)
			storey_walls_probe_up(builder, site)
			stock.amount = 50
			storey_walls_probe_hold(builder, stock)
			var/before = stock.amount
			R.time = 1
			stock.produce_recipe(R, 1, builder)
			var/list/count = storey_walls_probe_count(site)
			storey_walls_probe_check(count[2] == 0, "[title]: nothing in the room below")
			if (!storey_wall_type(R.result_type))
				refused++
				storey_walls_probe_check(!count[1] && stock.amount == before, "[title] is refused up there and costs nothing")
				continue
			var/lacking = craft_needs_refusal(builder, R, 1, stock) // a second material, on the ground as well
			if (lacking)
				storey_walls_probe_check(!count[1] && stock.amount == before, "[title] needs more: [lacking]")
				continue
			storey_walls_probe_check(count[1] == 1 && stock.amount == before - R.req_amount, "[title] stands upstairs for [R.req_amount] (found [count[1]], paid [before - stock.amount])")
			if (count[1])
				made++
				world.log << "made upstairs: [title]"
			var/obj/structure/loft/wall/built/W = storey_walls_probe_wall(site)
			if (!W)
				continue
			storey_walls_probe_check(W.wall_type == R.result_type && W.storey == 1 && storey_wall_build_refusal(site, builder), "[title] is that wall, one to a tile")
			storey_walls_probe_up(builder, get_step(site, EAST))
			storey_walls_probe_hold(builder, hammer)
			W.attackby(hammer, builder)
			var/back = storey_walls_probe_units(site, stock_type, 1)
			storey_walls_probe_check(QDELETED(W) && back > 0 && back <= R.req_amount, "[title] taken down gives back [back] of [R.req_amount] upstairs")
	storey_walls_probe_clear(site)
	world.log << "crafted upstairs: [made], refused: [refused]"
	storey_walls_probe_check(made >= 11 && refused >= 3, "wall recipes tried")

// Bricks, blocks, cob and logs, a course at a time.
/proc/storey_walls_probe_courses(mob/living/human/builder, obj/item/hammer)
	var/turf/site = locate(14, 10, 1)
	for (var/key in list(/obj/covers/dirt_wall/blocks/incomplete, /obj/covers/clay_wall/incomplete, /obj/covers/clay_wall/sumerian/incomplete, /obj/covers/cement_wall/incomplete, /obj/covers/brick_wall/incomplete, /obj/covers/cob_wall/incomplete, /obj/covers/adobe_wall/incomplete))
		var/list/plan = storey_wall_courses(key)
		var/course_type = plan[2]
		storey_walls_probe_clear(site)
		storey_walls_probe_up(builder, site)
		var/obj/item/first = new course_type(null)
		storey_walls_probe_hold(builder, first)
		storey_walls_probe_check(wall_foundation_tile_free(builder, key), "[key] may be started upstairs")
		var/obj/structure/storey_wall_works/works = wall_lay_foundation(first, builder, key)
		var/list/count = storey_walls_probe_count(site)
		storey_walls_probe_check(istype(works) && works.storey_fitting == 1 && count[1] == 1 && count[2] == 0, "[key] starts upstairs, not in the room below ([count[1]] up, [count[2]] down)")
		if (!istype(works))
			continue
		storey_walls_probe_check(!wall_foundation_tile_free(builder, key), "[key]: one wall to a tile")
		works = storey_walls_probe_reload(works, site)
		storey_walls_probe_check(istype(works) && works.courses_of == key && works.laid == 1 && works.storey_fitting == 1 && works.icon == plan[4], "[key] half built comes back from a save")
		if (!istype(works))
			continue
		storey_walls_probe_up(builder, get_step(site, EAST))
		// From the room below nobody reaches it.
		var/obj/structure/loft/was = builder.loft_floor
		builder.loft_floor = null
		var/obj/item/low = new course_type(null)
		storey_walls_probe_hold(builder, low)
		works.attackby(low, builder)
		storey_walls_probe_check(works.laid == 1, "[key] is not raised from below")
		builder.loft_floor = was
		for (var/course = 2 to plan[3])
			var/obj/item/next = new course_type(null)
			if (istype(next, /obj/item/weapon/adobe_bricks))
				var/obj/item/weapon/adobe_bricks/B = next
				B.dry_at = 0
			works.wet_until = 0
			storey_walls_probe_hold(builder, next)
			works.attackby(next, builder)
			storey_walls_probe_check(QDELETED(next) && (course == plan[3] ? QDELETED(works) : works.laid == course), "[key] course [course] of [plan[3]]")
		var/obj/structure/loft/wall/built/W = storey_walls_probe_wall(site)
		count = storey_walls_probe_count(site)
		storey_walls_probe_check(W && W.wall_type == plan[1] && W.storey == 1 && count[1] == 1 && count[2] == 0, "[key] finished upstairs")
		if (!W)
			continue
		storey_walls_probe_hold(builder, hammer)
		W.attackby(hammer, builder)
		var/back = storey_walls_probe_units(site, course_type, 1)
		storey_walls_probe_check(QDELETED(W) && back == plan[3], "[key] gives back [back] of [plan[3]]")
	// Logs from the crafting menu.
	storey_walls_probe_clear(site)
	storey_walls_probe_up(builder, site)
	var/obj/structure/storey_wall_works/logs = storey_wall_new(/obj/covers/wood_wall/log_build, site)
	storey_fitting_settle(logs, builder)
	storey_walls_probe_check(logs.storey_fitting == 1, "log sill laid upstairs")
	storey_walls_probe_up(builder, get_step(site, EAST))
	var/obj/item/stack/material/wood/pile = new(null, 10, FALSE)
	storey_walls_probe_hold(builder, pile)
	for (var/i = 1 to 3)
		logs.attackby(pile, builder)
	var/obj/structure/loft/wall/built/log_wall = storey_walls_probe_wall(site)
	storey_walls_probe_check(log_wall && log_wall.wall_type == /obj/covers/wood_wall/log && pile.amount == 7, "log wall finished with three more logs ([pile.amount] left)")
	storey_walls_probe_clear(site)

// A wall frame up there becomes a wall up there; a doorway needs none.
/proc/storey_walls_probe_frames(mob/living/human/builder, obj/item/hammer)
	var/turf/site = locate(16, 10, 1)
	storey_walls_probe_up(builder, get_step(site, EAST))
	var/obj/structure/wallframe/frame = new(site)
	frame.storey_fitting_put(1)
	frame.paid_type = /obj/item/stack/material/wood
	frame.paid_units = 3
	frame.raise_wall(/obj/covers/wood_wall/medieval)
	var/obj/structure/loft/wall/built/W = storey_walls_probe_wall(site)
	var/list/count = storey_walls_probe_count(site)
	storey_walls_probe_check(QDELETED(frame) && W && W.wall_type == /obj/covers/wood_wall/medieval && count[1] == 1 && count[2] == 0, "frame finished upstairs")
	storey_walls_probe_clear(site)
	frame = new(site)
	frame.storey_fitting_put(1)
	storey_walls_probe_check(frame.doorway_refused(builder), "no doorway cover upstairs")
	qdel(frame)
	var/turf/ground = locate(30, 28, 1)
	frame = new(ground)
	storey_walls_probe_check(!frame.doorway_refused(builder), "doorways on the ground as before")
	frame.raise_wall(/obj/covers/wood_wall/medieval)
	storey_walls_probe_check(locate(/obj/covers/wood_wall/medieval) in ground, "a frame on the ground becomes a wall there")
	storey_walls_probe_clear(ground)

// Walls of one kind join, let go when one is taken down, and keep all of it through a save.
/proc/storey_walls_probe_joins(mob/living/human/builder)
	var/turf/west = locate(18, 10, 1)
	var/turf/east = locate(19, 10, 1)
	var/path = /obj/covers/brick_wall
	var/obj/covers/ground_west = new path(locate(30, 26, 1))
	var/obj/covers/ground_east = new path(locate(31, 26, 1))
	ground_west.check_relatives(TRUE, TRUE)
	var/alone = null
	var/obj/structure/loft/wall/built/A = storey_wall_raise(path, west, 1, list("[/obj/item/weapon/clay/advclaybricks/fired]" = 6))
	alone = A.icon_state
	var/obj/structure/loft/wall/built/B = storey_wall_raise(path, east, 1)
	storey_walls_probe_check(A.icon_state == ground_west.icon_state && B.icon_state == ground_east.icon_state && A.icon_state != alone, "bricks join as on the ground ([A.icon_state] and [ground_west.icon_state], alone [alone])")
	A = storey_walls_probe_reload(A, west)
	storey_walls_probe_check(istype(A) && A.wall_type == path && A.storey == 1 && A.icon == ground_west.icon && A.icon_state == ground_west.icon_state && A.name == ground_west.name && A.wall_build_materials?["[/obj/item/weapon/clay/advclaybricks/fired]"] == 6 && A.ghost, "wall comes back from a save as it was")
	storey_walls_probe_check(A?.building_support_tier() == ground_west.building_support_tier(), "and as strong")
	qdel(B)
	storey_walls_probe_check(A?.icon_state == alone, "a wall alone again closes its end")
	var/obj/structure/loft/wall/built/high = new(east)
	high.storey = 2
	high.wall_dress(path)
	high.loft_ghost_show()
	storey_walls_probe_check(A?.icon_state == alone, "walls of two storeys do not join")
	qdel(high)
	qdel(ground_west)
	qdel(ground_east)
	storey_walls_probe_clear(west)

/proc/storey_walls_probe_refusals(mob/living/human/builder)
	var/turf/site = locate(21, 10, 1)
	storey_walls_probe_up(builder, site)
	for (var/path in list(/obj/covers/stone_wall/classic/archway, /obj/covers/jail/steeljail, /obj/covers/snow_wall))
		var/refusal = storey_build_refusal(builder, path)
		storey_walls_probe_check(refusal, "[path] is refused upstairs")
	storey_walls_probe_check(isnull(storey_build_refusal(builder, /obj/covers/stone_wall)) && isnull(tile_build_refusal(site, /obj/covers/stone_wall, builder)), "stone wall allowed upstairs")
	// A wall in the room below is no obstacle to one over it.
	var/obj/covers/stone_wall/below = new(site)
	storey_walls_probe_check(isnull(tile_build_refusal(site, /obj/covers/stone_wall, builder)), "a wall over the wall below")
	qdel(below)
	// On the ground everything is as it was.
	builder.loft_floor = null
	builder.forceMove(locate(30, 24, 1))
	storey_walls_probe_check(!storey_wall_target(builder, /obj/covers/brick_wall/incomplete), "a builder on the ground builds covers")
	var/obj/item/weapon/clay/advclaybricks/fired/brick = new(null)
	storey_walls_probe_hold(builder, brick)
	var/obj/covers/laid = wall_lay_foundation(brick, builder, /obj/covers/brick_wall/incomplete)
	storey_walls_probe_check(istype(laid, /obj/covers/brick_wall/incomplete) && laid.loc == builder.loc, "bricks on the ground as before")
	// A cellar: walls divide it, and carry nothing.
	var/turf/cellar = locate(21, 12, 1)
	var/obj/structure/loft/wall/built/W = storey_wall_raise(/obj/covers/stone_wall, cellar, -1)
	storey_walls_probe_check(W.storey == -1 && W.building_support_tier() == 0 && W.invisibility == storey_hide_level(-1), "a stone wall in a cellar")
	qdel(W)

/// What of path is on T.
/proc/storey_walls_probe_on(turf/T, path)
	for (var/obj/O in T)
		if (istype(O, path) && !QDELETED(O))
			return O

// Things that hang on a wall hang on one upstairs, on its storey, whatever stands in the room below.
/proc/storey_walls_probe_hung(mob/living/human/builder, obj/item/hammer)
	var/turf/site = locate(23, 10, 1)
	var/turf/wall_tile = get_step(site, NORTH)
	storey_walls_probe_up(builder, site)
	builder.set_dir(NORTH)
	for (var/path in list(null, /obj/covers/brick_wall))
		var/label = path ? "brick wall" : "loft wall"
		var/obj/structure/loft/wall/built/W
		if (path)
			W = storey_wall_raise(path, wall_tile, 1)
		else
			W = new(wall_tile)
			W.storey = 1
			W.hide_level = storey_hide_level(1)
			W.invisibility = W.hide_level
		// Clicked on itself, and on the tile under it.
		for (var/atom/target in list(W, wall_tile))
			var/obj/item/canvas/woven/tapestry/C = new(null)
			C.finished = TRUE
			storey_walls_probe_hold(builder, C)
			C.afterattack(target, builder, TRUE)
			var/obj/structure/painting_frame/F = storey_walls_probe_on(site, /obj/structure/painting_frame)
			storey_walls_probe_check(F && F.dir == NORTH && F.storey_fitting == 1 && C.loc == F && F.layer > W.layer, "tapestry hangs on the [label], clicked on [target]")
			if (F)
				F.attackby(hammer, builder)
				qdel(F)
			qdel(C)
		var/obj/structure/noticeboard/board = new(site)
		board.storey_fitting_put(1)
		board.noticeboard_mount(builder)
		storey_walls_probe_check(board.board_mount_dir == NORTH, "noticeboard on the [label]")
		qdel(board)
		var/obj/structure/banner/faction/banner_a/banner = new(site)
		banner.storey_fitting_put(1)
		storey_walls_probe_hold(builder, hammer)
		banner.banner_mount(builder)
		storey_walls_probe_check(banner.banner_mount_dir == NORTH, "banner on the [label]")
		qdel(banner)
		var/obj/structure/sink/sink = new(site)
		storey_fitting_settle(sink, builder)
		wall_fixture_after_build(sink, builder)
		storey_walls_probe_check(sink.storey_fitting == 1 && sink.wall_mount_dir == NORTH, "sink on the [label]")
		qdel(sink)
		var/obj/structure/bookcase/shelves = new(site)
		shelves.storey_fitting_put(1)
		storey_walls_probe_check(shelves.wall_mount_find_side(NORTH) == NORTH && isnull(shelves.wall_mount_refusal(NORTH)), "bookcase on the [label]")
		qdel(shelves)
		var/obj/structure/power_point/outlet/outlet = new(site)
		outlet.storey_fitting_put(1)
		outlet.face_wall(NORTH)
		storey_walls_probe_check(outlet.dir == NORTH && outlet.pixel_y, "wall outlet on the [label]")
		qdel(outlet)
		var/datum/craft_guard/light_fixture_mount/guard = new
		for (var/lamp in list(/obj/structure/light_fixture/candle_sconce, /obj/structure/light_fixture/electric/wall_sconce, /obj/structure/light_switch))
			var/datum/stack_recipe/R = new("lamp", lamp)
			storey_walls_probe_check(isnull(guard.refusal(builder, R, CRAFT_GUARD_START)), "[lamp] on the [label]")
		var/obj/item/weapon/poster/religious/P = new(null)
		P.symbol = "Cross"
		storey_walls_probe_hold(builder, P)
		W.attackby(P, builder)
		var/obj/structure/poster/religious/up = storey_walls_probe_on(wall_tile, /obj/structure/poster/religious)
		storey_walls_probe_check(up && up.storey_fitting == 1 && up.symbol == "Cross" && up.layer > W.layer && QDELETED(P), "poster on the [label]")
		qdel(up)
		qdel(W)
	// A wall in the room below holds nothing up here, and one up here nothing down there.
	var/obj/covers/stone_wall/below = new(wall_tile)
	storey_walls_probe_check(!painting_is_wall(below, builder) && !wall_mount_is_wall(wall_tile, 1) && wall_mount_is_wall(wall_tile), "the wall below is not a wall up here")
	qdel(below)
	var/obj/structure/loft/wall/built/W = storey_wall_raise(/obj/covers/brick_wall, wall_tile, 1)
	storey_walls_probe_check(!painting_is_wall_turf(wall_tile) && !wall_mount_is_wall(wall_tile), "the wall up here is not a wall below")
	qdel(W)

// A shot that says where it flies on and leaves nothing behind.
/obj/item/projectile/storey_walls_probe_shot
	damage = 40

/obj/item/projectile/storey_walls_probe_shot/on_impact(atom/A, play_sound = TRUE)
	return

// A wall stands in the way of its own storey and of no other: walking, sight, shots, throws and reach.
/proc/storey_walls_probe_apart()
	var/turf/near = locate(17, 10, 1)
	var/turf/site = locate(18, 10, 1)
	var/turf/far = locate(19, 10, 1)
	for (var/x = 15 to 21)
		for (var/y = 8 to 12)
			storey_walls_probe_clear(locate(x, y, 1))
			var/obj/structure/loft/built/F = new(locate(x, y, 1))
			F.storey = 2
			F.hide_level = storey_hide_level(2)
			F.invisibility = F.hide_level
	var/mob/living/human/walker = new(near)
	walker.canmove = TRUE
	walker.stat = CONSCIOUS
	for (var/wall_path in list(/obj/covers/wood_wall, /obj/covers/brick_wall, /obj/covers/stone_wall, "works", "ground"))
		for (var/wall_storey in (wall_path == "ground" ? list(0) : list(1, 2)))
			var/obj/wall
			if (wall_path == "ground")
				wall = new /obj/covers/brick_wall(site)
			else if (wall_path == "works")
				wall = new /obj/structure/storey_wall_works(site, storey_walls_probe_hand_raised())
				wall.storey_fitting_put(wall_storey)
			else
				wall = storey_wall_raise(wall_path, site, wall_storey)
			var/finished = wall_path != "works"
			for (var/storey in list(0, 1, 2))
				var/shut = storey == wall_storey
				var/what = "[wall_path] on storey [wall_storey], someone on storey [storey]"
				// Walking.
				if (storey)
					storey_walls_probe_up(walker, near, storey)
					walker.loft_step(EAST)
				else
					walker.loft_floor = null
					walker.invisibility = 0
					walker.forceMove(near)
					walker.Move(site, EAST)
				storey_walls_probe_check((walker.loc == site) == !shut, "[what]: walking, came to [walker.x]")
				if (storey)
					storey_walls_probe_up(walker, near, storey)
				else
					walker.forceMove(near)
				// Sight.
				if (finished)
					var/list/hidden = storey ? walker.loft_walls_hidden_turfs(5, 5) : null
					var/hides = storey ? (far in hidden) : !(far in view(5, near))
					storey_walls_probe_check(!!hides == shut, "[what]: sight")
				// A shot.
				var/obj/item/projectile/storey_walls_probe_shot/shot = new(near)
				shot.firer = walker
				shot.starting = near
				shot.original = far
				shot.loft_storey = storey
				shot.loft_aim_storey = storey
				shot.xo = 2
				shot.yo = 0
				var/flies_on = shot.handleTurf(site)
				if (finished || !shut)
					storey_walls_probe_check(wall_path == "ground" && shut ? TRUE : (!!flies_on == !shut), "[what]: a shot")
				if (!QDELETED(shot))
					qdel(shot)
				// Wireless, ducts and the sight of away workers.
				if (finished && storey)
					storey_walls_probe_check((computer_wireless_turf_cost(site, storey) > 0) == shut && !!hvac_turf_is_wall(site, storey) == shut && !away_storey_sight(near, far, storey) == shut, "[what]: signals, ducts and workers' sight")
				// A thrown thing.
				var/obj/item/weapon/hammer/thrown = new(near)
				if (storey)
					thrown.loft_item_put_up(storey)
				var/passes = throw_way_open(thrown, site) && thrown.forceMove_nondenseturf(site)
				storey_walls_probe_check(!!passes == !shut, "[what]: a throw")
				qdel(thrown)
			qdel(wall)
	qdel(walker)

/// A kind of wall that is raised by hand.
/proc/storey_walls_probe_hand_raised()
	for (var/path in typesof(/obj/covers))
		if (storey_wall_type(path) && storey_wall_courses(path))
			return path
