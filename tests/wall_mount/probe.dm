// Full-source probe: benches and furniture fixed flat against a wall
// (code/game/objects/structures/wall_mount.dm).
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/wall_mount_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/wall_mount_probe/New()
	map = src

/turf/floor/plating/wall_mount_probe

var/wall_mount_probe_checks = 0
var/wall_mount_runtime = null

/world/Error(exception/e)
	if (!wall_mount_runtime)
		wall_mount_runtime = "runtime [e] ([e.file]:[e.line])"

/proc/wall_mount_assert(ok, label)
	wall_mount_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

// A shot from turf `from` flying at `angle` degrees (0 east, 90 north).
/proc/wall_mount_shot(turf/from, angle)
	var/obj/item/projectile/P = new /obj/item/projectile(from)
	P.starting = from
	P.angle = angle
	return P

/proc/wall_mount_tally(atom/A, turf/from, angle, tries = 400)
	var/obj/item/projectile/P = wall_mount_shot(from, angle)
	var/list/counts = list("0" = 0, "1" = 0, "2" = 0)
	for (var/i in 1 to tries)
		counts["[directional_cover_verdict(A, P)]"]++
	qdel(P)
	return counts

/proc/wall_mount_probe_run()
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
	map = new /obj/map_metadata/wall_mount_probe

	// Rock at (8, 9) north of the bench tile, a built wooden wall at (12, 9).
	var/turf/rock = new /turf/wall_mount_probe_rock(locate(8, 9, 1))
	wall_mount_assert(wall_mount_is_wall(rock), "rock_is_wall")
	var/turf/floor_spot = locate(3, 3, 1)
	wall_mount_assert(!wall_mount_is_wall(floor_spot), "floor_is_not_wall")
	var/obj/covers/wood_wall/nonadjustable/WW = new(locate(12, 9, 1))
	wall_mount_assert(wall_mount_is_wall(get_turf(WW)), "built_wall_is_wall")
	WW.incomplete = TRUE
	wall_mount_assert(!wall_mount_is_wall(get_turf(WW)), "unfinished_wall_is_not_wall")
	WW.incomplete = FALSE

	// Every furniture kind that offers the action can be fixed.
	for (var/path in list(/obj/structure/component_workbench, /obj/structure/component_workbench/joiner, /obj/structure/bookcase, /obj/structure/filingcabinet, /obj/structure/repair, /obj/structure/research_bench, /obj/structure/writing_desk, /obj/structure/storage_container/parts_cabinet))
		var/obj/structure/K = new path(locate(14, 14, 1))
		wall_mount_assert(K.wall_mountable && K.density, "mountable_[path]")
		wall_mount_assert(hascall(K, "fix_to_wall"), "has_action_[path]")
		qdel(K)
	var/obj/structure/closet/C = new(locate(2, 2, 1))
	wall_mount_assert(!C.wall_mountable && wall_mount_refusal_of(C, NORTH), "closet_not_mountable")
	wall_mount_assert(!hascall(C, "fix_to_wall"), "closet_has_no_action")

	// A bench below the rock: it blocks the tile until fixed to the wall.
	var/turf/spot = locate(8, 8, 1)
	var/obj/structure/component_workbench/B = new(spot)
	var/mob/living/human/H = new(locate(8, 7, 1))
	wall_mount_assert(!spot.Enter(H), "free_bench_blocks")
	wall_mount_assert(B.wall_mount_find_side(EAST) == NORTH, "finds_the_only_wall")
	wall_mount_assert(B.wall_mount_find_side() == NORTH, "finds_wall_without_preference")
	wall_mount_assert(isnull(B.wall_mount_refusal(NORTH)), "north_allowed")
	wall_mount_assert(B.wall_mount_refusal(SOUTH), "no_wall_south_refused")
	wall_mount_assert(B.wall_mount_refusal(0), "no_side_refused")

	// No hammer, no change.
	wall_mount_assert(!B.wall_mount_toggle(H) && !B.wall_mount_dir && B.density, "needs_hammer")

	B.wall_mount_apply(NORTH)
	wall_mount_assert(B.wall_mount_dir == NORTH && !B.density && B.anchored, "fixed_state")
	// The tool bench picture leaves 7 clear rows at its top: it moves 7 px, not 10, so it never covers the wall.
	wall_mount_assert(B.pixel_y == 7 && B.pixel_x == 0, "pushed_back_to_wall_without_overlap")
	wall_mount_assert(spot.Enter(H), "walk_past_fixed_bench")
	wall_mount_assert(B.can_use(H), "still_usable_beside")

	// A wrench cannot unfasten it while it is on the wall.
	wall_mount_assert(!B.toggle_anchor(H) && B.anchored, "wrench_refused")
	wall_mount_assert(!B.timed_toggle_anchor(H, 1) && B.anchored, "timed_wrench_refused")

	// One piece per wall side.
	var/obj/structure/bookcase/BC = new(spot)
	wall_mount_assert(BC.wall_mount_refusal(NORTH), "same_wall_side_taken")
	qdel(BC)

	// Saved and loaded: the saver keeps the changed fields.
	var/list/saved = B.get_saved_vars()
	wall_mount_assert(("wall_mount_dir" in saved) && ("density" in saved) && ("pixel_y" in saved), "state_is_saved")

	B.wall_mount_release()
	wall_mount_assert(!B.wall_mount_dir && B.density && B.anchored && B.pixel_y == 0, "taken_down")
	wall_mount_assert(!spot.Enter(H), "taken_down_blocks_again")
	wall_mount_assert(B.toggle_anchor(H) && !B.anchored, "wrench_works_again")

	// A loose piece is fastened down when it goes on the wall. The desk is full width, so on an east wall it does not move.
	var/obj/structure/writing_desk/D = new(locate(11, 9, 1))
	D.anchored = FALSE
	wall_mount_assert(D.wall_mount_find_side(NORTH) == EAST, "finds_east_wall")
	D.wall_mount_apply(EAST)
	wall_mount_assert(D.anchored && D.pixel_x == 0 && D.pixel_y == 0, "east_wall_fastens_full_width_stays")
	D.wall_mount_release()
	var/obj/structure/bookcase/NB = new(locate(8, 8, 1))
	NB.wall_mount_apply(NORTH)
	wall_mount_assert(NB.pixel_y == min(10, wall_mount_picture_gap(NB.icon, NB.icon_state, NB.dir, NORTH)), "bookcase_capped_by_picture")
	qdel(NB)

	// Plumbing fixtures: offered the action, back onto the wall and sit flush by their own picture.
	for (var/path in list(/obj/structure/sink, /obj/structure/sink/kitchen, /obj/structure/toilet, /obj/structure/urinal, /obj/structure/shower))
		var/obj/structure/F = new path(locate(14, 14, 1))
		wall_mount_assert(F.wall_mountable && F.wall_fixture && hascall(F, "fix_to_wall"), "fixture_[path]")
		qdel(F)
	for (var/path in list(/obj/structure/sink/well, /obj/structure/sink/puddle, /obj/structure/toilet/pit_latrine, /obj/structure/toilet/outhouse, /obj/structure/shower/bathtub))
		var/obj/structure/F = new path(locate(14, 14, 1))
		wall_mount_assert(!F.wall_mountable && !(/obj/structure/sink/verb/fix_to_wall in F.verbs) && !(/obj/structure/toilet/verb/fix_to_wall in F.verbs) && !(/obj/structure/shower/verb/fix_to_wall in F.verbs), "free_standing_[path]")
		qdel(F)

	// A sink built by someone facing the rock to its north turns to face south, flush (its picture already meets the wall).
	var/turf/sink_spot = locate(8, 8, 1)
	qdel(B)
	var/obj/structure/sink/S = new(sink_spot)
	S.set_dir(NORTH)
	H.set_dir(NORTH)
	wall_mount_assert(wall_fixture_after_build(S, H), "sink_built_beside_wall")
	wall_mount_assert(S.wall_mount_dir == NORTH && S.dir == SOUTH && S.pixel_y == 0 && S.pixel_x == 0, "sink_backs_onto_north_wall")
	S.wall_mount_release()
	wall_mount_assert(!S.wall_mount_dir && S.pixel_y == 0, "sink_taken_down")
	qdel(S)

	// East wall (built wood at 12, 9): a sink at (11, 9) faces west and moves 14 px east; a kitchen sink 12 px.
	qdel(D)
	var/turf/east_spot = locate(11, 9, 1)
	var/obj/structure/sink/ES = new(east_spot)
	H.set_dir(SOUTH)
	wall_mount_assert(wall_fixture_after_build(ES, H) && ES.wall_mount_dir == EAST && ES.dir == WEST && ES.pixel_x == 14, "sink_east_wall_offset")
	qdel(ES)
	var/obj/structure/sink/kitchen/KS = new(east_spot)
	wall_mount_assert(wall_fixture_after_build(KS, H) && KS.dir == WEST && KS.pixel_x == 12, "kitchen_sink_east_wall_offset")
	qdel(KS)
	// A toilet on a north wall faces south and stays put (its raised lid reaches the top); on a south wall it moves 1 px. A urinal refuses a south wall.
	var/obj/structure/toilet/T = new(sink_spot)
	wall_mount_assert(T.wall_mount_find_side(SOUTH) == NORTH, "toilet_finds_north")
	T.wall_mount_apply(NORTH)
	wall_mount_assert(T.dir == SOUTH && T.pixel_y == 0, "toilet_north_offset")
	T.wall_mount_release()
	T.loc = locate(8, 10, 1)
	T.wall_mount_apply(SOUTH)
	wall_mount_assert(T.dir == NORTH && T.pixel_y == -1, "toilet_south_offset")
	qdel(T)
	var/obj/structure/urinal/U = new(locate(8, 10, 1))
	wall_mount_assert(U.wall_mount_refusal(SOUTH) && !U.wall_mount_find_side(), "urinal_no_south_wall")
	qdel(U)

	// Placed already backing onto a wall with no offset of its own: it settles; a mapped offset is left alone.
	var/obj/structure/sink/MS = new(east_spot)
	MS.set_dir(WEST)
	MS.wall_mount_dir = 0
	MS.pixel_x = 0
	wall_mount_assert(MS.wall_fixture_settle_behind() && MS.pixel_x == 14 && MS.wall_mount_dir == EAST, "placed_sink_settles")
	qdel(MS)
	var/obj/structure/sink/OS = new(east_spot)
	OS.set_dir(WEST)
	OS.wall_mount_dir = 0
	OS.pixel_x = 12
	wall_mount_assert(!OS.wall_fixture_settle_behind() && OS.pixel_x == 12, "mapped_offset_kept")
	qdel(OS)
	var/obj/structure/sink/FS = new(locate(3, 3, 1))
	sleep(1)
	wall_mount_assert(!FS.wall_mount_dir && FS.pixel_x == 0 && FS.pixel_y == 0, "free_sink_stays_centred")
	qdel(FS)

	// A wall outlet turns to the wall and draws on it.
	var/obj/structure/power_point/outlet/O = new(east_spot)
	O.face_wall(NORTH)
	wall_mount_assert(O.dir == EAST && O.pixel_x == 11 && O.pixel_y == 0, "outlet_on_east_wall")
	O.loc = sink_spot
	O.face_wall()
	wall_mount_assert(O.dir == NORTH && O.pixel_y == 13 && O.pixel_x == 0, "outlet_on_north_wall")
	O.loc = locate(3, 3, 1)
	O.face_wall()
	wall_mount_assert(!O.pixel_x && !O.pixel_y, "outlet_without_wall_centred")

/turf/wall_mount_probe_rock
	density = TRUE
	opacity = TRUE

/proc/wall_mount_refusal_of(obj/structure/S, side)
	return S.wall_mount_refusal(side)

/world/New()
	OpenPort("none")
	var/error = null
	try
		wall_mount_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	if (!error && wall_mount_runtime)
		error = wall_mount_runtime
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = wall_mount_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
