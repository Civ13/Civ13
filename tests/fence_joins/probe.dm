// Full-source probe: fences and built railings join their neighbours
// (code/game/objects/structures/fence_joins.dm, railing_built.dm).
// With CIV13_PROBE_RENDER_DIR set it also renders the layouts from the real
// atoms (tests/visible_connections/render.dm).
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/fence_joins_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/fence_joins_probe/New()
	map = src

/turf/floor/plating/fence_joins_probe

var/fence_joins_probe_checks = 0
var/fence_joins_runtime = null

/world/Error(exception/e)
	if (!fence_joins_runtime)
		fence_joins_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/fence_joins_assert(ok, label)
	fence_joins_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/// Returns the sorted overlay icon states of A, joined with commas.
/proc/fence_joins_overlays(atom/A)
	var/list/states = list()
	for (var/O in A.overlays)
		states += "[O:icon_state]"
	return jointext(sortList(states), ",")

/proc/fence_joins_fence(path, x, y, direction = SOUTH)
	var/obj/structure/grille/G = new path(locate(x, y, 1))
	G.set_dir(direction)
	return G

/proc/fence_joins_railing(path, x, y, direction)
	var/obj/structure/railing/built/R = new path(locate(x, y, 1))
	R.set_dir(direction)
	return R

/proc/fence_joins_at(x, y, path)
	return locate(path) in locate(x, y, 1)

/proc/fence_joins_probe_run()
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
	map = new /obj/map_metadata/fence_joins_probe

	// Every joining fence style has its pieces, damaged ones too.
	var/list/fence_icons = icon_states('icons/obj/fence.dmi')
	for (var/style in list("fence", "fence2", "fence3", "picket", "picket2", "picket3", "steel_picket", "steel_picket2", "steel_picket3", "iron_fence"))
		for (var/piece in list("_post", "_n", "_s", "_e", "_w"))
			fence_joins_assert("[style][piece]" in fence_icons, "fence_piece_[style][piece]")
	for (var/path in typesof(/obj/structure/railing/built))
		var/obj/structure/railing/built/K = path
		if (!initial(K.railing_joins))
			continue
		var/style = initial(K.railing_style)
		var/list/railing_icons = icon_states(initial(K.icon))
		var/list/pieces = list("", "_mid", "_post_a", "_post_b")
		if (path != /obj/structure/railing/built/gallery_front) // has no gate
			pieces += list("_gate", "_gate_open")
		for (var/piece in pieces)
			fence_joins_assert("[style][piece]" in railing_icons, "railing_piece_[style][piece]")

	// ---- fences (top half of the map) ----
	var/fence = /obj/structure/grille/fence/picket
	// A lone fence runs the way it was built.
	var/obj/structure/grille/lone_ns = fence_joins_fence(fence, 2, 22, SOUTH)
	fence_joins_assert(lone_ns.icon_state == "picket_post" && fence_joins_overlays(lone_ns) == "picket_n,picket_s", "lone_fence_north_south")
	var/obj/structure/grille/lone_ew = fence_joins_fence(fence, 4, 22, EAST)
	fence_joins_assert(fence_joins_overlays(lone_ew) == "picket_e,picket_w", "lone_fence_east_west")
	lone_ew.set_dir(NORTH)
	fence_joins_assert(fence_joins_overlays(lone_ew) == "picket_n,picket_s", "turning_a_lone_fence")
	lone_ew.set_dir(EAST)
	// The iron fence's own pictures run the other way round.
	var/obj/structure/grille/iron = fence_joins_fence(/obj/structure/grille/ironfence, 6, 22, SOUTH)
	fence_joins_assert(iron.icon_state == "iron_fence_post" && fence_joins_overlays(iron) == "iron_fence_e,iron_fence_w", "lone_iron_fence")

	// A pen: corners turn, sides run, a gate in the south side is joined.
	for (var/x in 8 to 12)
		if (x != 10)
			fence_joins_fence(fence, x, 14, EAST)
		fence_joins_fence(fence, x, 18, EAST)
	for (var/y in 15 to 17)
		fence_joins_fence(fence, 8, y, SOUTH)
		fence_joins_fence(fence, 12, y, SOUTH)
	var/obj/structure/simple_door/fence/picket/pen_gate = new(locate(10, 14, 1))
	pen_gate.set_dir(EAST)
	fence_joins_assert(fence_joins_overlays(fence_joins_at(8, 18, fence)) == "picket_e,picket_s", "corner_north_west")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(12, 14, fence)) == "picket_n,picket_w", "corner_south_east")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(10, 18, fence)) == "picket_e,picket_w", "side_east_west")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(8, 16, fence)) == "picket_n,picket_s", "side_north_south")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(9, 14, fence)) == "picket_e,picket_w", "joins_the_gate")

	// A tee, a cross and a north-south run with two ends.
	for (var/x in 15 to 19)
		fence_joins_fence(fence, x, 18, EAST)
	fence_joins_fence(fence, 17, 17, SOUTH)
	fence_joins_fence(fence, 17, 16, SOUTH)
	fence_joins_assert(fence_joins_overlays(fence_joins_at(17, 18, fence)) == "picket_e,picket_s,picket_w", "tee")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(17, 16, fence)) == "picket_n", "north_south_south_end")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(15, 18, fence)) == "picket_e,picket_w", "east_west_end_runs_across")
	fence_joins_fence(fence, 21, 15, SOUTH)
	fence_joins_fence(fence, 20, 14, SOUTH)
	fence_joins_fence(fence, 22, 14, SOUTH)
	fence_joins_fence(fence, 21, 13, SOUTH)
	var/obj/structure/grille/hub = fence_joins_fence(fence, 21, 14, SOUTH)
	fence_joins_assert(fence_joins_overlays(hub) == "picket_e,picket_n,picket_s,picket_w", "cross")
	fence_joins_assert(fence_joins_overlays(fence_joins_at(21, 15, fence)) == "picket_s", "north_south_north_end")

	// Damage shows on the joined pieces; taking a fence away unjoins its neighbours.
	var/obj/structure/grille/side = fence_joins_at(12, 16, fence)
	side.health = 5
	side.update_icon()
	fence_joins_assert(side.icon_state == "picket3_post" && fence_joins_overlays(side) == "picket3_n,picket3_s", "damaged_pieces")
	qdel(hub)
	fence_joins_assert(fence_joins_overlays(fence_joins_at(21, 15, fence)) == "picket_n,picket_s", "unjoined_after_removal")
	// A different wooden fence still joins.
	var/obj/structure/grille/mixed = fence_joins_fence(/obj/structure/grille/fence, 20, 18, EAST)
	fence_joins_assert(fence_joins_overlays(fence_joins_at(19, 18, fence)) == "picket_e,picket_w" && fence_joins_overlays(mixed) == "fence_e,fence_w", "styles_join")
	// A map-placed broken grille does not take part.
	var/obj/structure/grille/G = fence_joins_fence(fence, 2, 18, EAST)
	G.destroyed = TRUE
	G.update_icon()
	fence_joins_assert(G.icon_state == "grille-b" && !length(G.overlays), "broken_draws_no_pieces")

	vc_render_block(1, 12, 23, 23, 1, "fence_joins")

	// ---- railings (bottom half) ----
	var/wood = /obj/structure/railing/built
	// A balcony: a south run turning into an east run on one tile.
	for (var/x in 2 to 5)
		fence_joins_railing(wood, x, 3, SOUTH)
	for (var/y in 3 to 6)
		fence_joins_railing(wood, 5, y, EAST)
	var/obj/structure/railing/built/west_end = locate(/obj/structure/railing/built) in locate(2, 3, 1)
	var/obj/structure/railing/built/middle = locate(/obj/structure/railing/built) in locate(3, 3, 1)
	fence_joins_assert(middle.icon_state == "wood_mid" && fence_joins_overlays(middle) == "", "run_has_no_posts")
	fence_joins_assert(fence_joins_overlays(west_end) == "wood_post_b", "run_end_has_post")
	var/obj/structure/railing/built/south_corner = null
	var/obj/structure/railing/built/east_corner = null
	for (var/obj/structure/railing/built/R in locate(5, 3, 1))
		if (R.dir == SOUTH)
			south_corner = R
		else
			east_corner = R
	fence_joins_assert(fence_joins_overlays(south_corner) == "wood_post_a", "corner_post_on_south_railing")
	fence_joins_assert(fence_joins_overlays(east_corner) == "", "no_second_corner_post")
	var/obj/structure/railing/built/top = null
	for (var/obj/structure/railing/built/R in locate(5, 6, 1))
		top = R
	fence_joins_assert(fence_joins_overlays(top) == "wood_post_a", "east_run_end_post")

	// An outer corner: a north railing and a west railing on the diagonal tile.
	var/obj/structure/railing/built/north = fence_joins_railing(wood, 8, 6, NORTH)
	fence_joins_railing(wood, 7, 6, NORTH)
	var/obj/structure/railing/built/west = fence_joins_railing(wood, 9, 7, WEST)
	fence_joins_railing(wood, 9, 8, WEST)
	var/offset = null
	for (var/O in north.overlays)
		if (O:icon_state == "wood_post_b")
			offset = O:pixel_x
	fence_joins_assert(offset == north.railing_post_width, "outer_corner_post_moves_over")
	fence_joins_assert(fence_joins_overlays(west) == "", "outer_corner_one_post")

	// A gate in a run: the railings beside it drop their posts; another style keeps them.
	for (var/x in 12 to 16)
		if (x == 14)
			fence_joins_railing(/obj/structure/railing/built/gate, x, 3, SOUTH)
		else
			fence_joins_railing(wood, x, 3, SOUTH)
	fence_joins_assert(fence_joins_overlays(locate(/obj/structure/railing/built) in locate(13, 3, 1)) == "", "beside_gate_no_post")
	var/obj/structure/railing/built/stone/stone = fence_joins_railing(/obj/structure/railing/built/stone, 17, 3, SOUTH)
	fence_joins_assert(stone.icon_state == "stone_mid" && fence_joins_overlays(stone) == "stone_post_a,stone_post_b", "other_style_keeps_posts")
	fence_joins_assert(fence_joins_overlays(locate(/obj/structure/railing/built) in locate(16, 3, 1)) == "wood_post_a", "style_break_post")
	// A stone balustrade square, all corners.
	for (var/x in 12 to 15)
		fence_joins_railing(/obj/structure/railing/built/stone, x, 6, SOUTH)
		fence_joins_railing(/obj/structure/railing/built/stone, x, 9, NORTH)
	for (var/y in 6 to 9)
		fence_joins_railing(/obj/structure/railing/built/stone, 12, y, WEST)
		fence_joins_railing(/obj/structure/railing/built/stone, 15, y, EAST)

	vc_render_block(1, 1, 18, 10, 1, "railing_joins")

	// Taking one out of a run puts the posts back either side.
	qdel(middle)
	fence_joins_assert(fence_joins_overlays(west_end) == "wood_post_a,wood_post_b", "post_back_after_removal")

/world/New()
	OpenPort("none")
	var/error = null
	try
		fence_joins_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && fence_joins_runtime)
		error = fence_joins_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = fence_joins_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
