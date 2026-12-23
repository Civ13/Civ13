// Masts cast sun shadows (code/modules/naval/sea_shadows.dm): a mast fitted to a
// workshop ship's frame or standing on a deck shows its silhouette shadow in
// the vis_contents of what draws it, follows the sun, moves with the frame,
// and loses it at night or when destroyed.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
/mob/living/human/naval_probe/New()
	return
// Nobody has a client here: a player is always near.
var/naval_unwatched = FALSE
/datum/vehicle_offset/axis/watched()
	return !naval_unwatched
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/vehicleparts/axis/ship/probe
/mob/living/human/naval_probe/agent

// A 2 by 3 ship of frames facing north with a wheel and one rigged mast, her south-west corner at x,y on the sea.
/proc/steer_ship(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 2))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 2))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x, y + 1, 2))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 2))
	var/why = A.assemble(NORTH)
	naval_check(isnull(why), "ship assembled ([why])")
	return A

/proc/steer_sail(obj/structure/vehicleparts/axis/ship/S, ticks)
	for (var/i = 1 to ticks)
		S.movement_processes = 0
		S.steer_last = world.time - world.tick_lag
		S.movementloop()

/proc/steer_px(atom/movable/A)
	return list(A.x * world.icon_size + A.step_x, A.y * world.icon_size + A.step_y)

/proc/naval_checks()
	naval_fixture()
	var/obj/structure/vehicleparts/axis/ship/S = steer_ship(40, 10)
	var/obj/structure/vehicleparts/movement/sail/M = null
	for (var/obj/structure/vehicleparts/movement/sail/X in world)
		M = X
	naval_check(M, "the ship has a mast")
	sun_tree_angles = list(90, 30)
	M.sun_mast_shadow_update()
	var/atom/movable/holder = M.sun_shadow_drawer()
	naval_check(holder && M.sun_shadow_shown && (M.sun_shadow_shown in holder.vis_contents), "by day her mast shows a shadow on what draws it ([holder], [M.loc])")
	var/obj/structure/vehicleparts/frame/deck = locate(/obj/structure/vehicleparts/frame) in get_turf(holder)
	naval_check(deck && M.sun_shadow_shown.layer > deck.layer && M.sun_shadow_shown.layer < M.layer, "on a frame ship the shadow is drawn over her deck frames, under her mast ([M.sun_shadow_shown.layer])")
	var/pools_low = 0
	for (var/O in M.sun_shadow_shown.overlays)
		if (O:layer != M.sun_shadow_shown.layer)
			pools_low++
	naval_check(M.sun_shadow_shown.overlays.len && !pools_low, "its pole's shadow is raised over the frames with it ([M.sun_shadow_shown.overlays.len] overlays, [pools_low] left low)")
	naval_check(M in sun_mast_casters, "and joins the casters")
	// Masts are drawn from above with the pole at the sprite's middle: under a sun in the east (90, 30 up) the pole's shadow runs west from that middle and the yard's lies slid west as far as the yard hangs high.
	var/obj/effect/sun_tree_shadow/cast = M.sun_shadow_shown
	naval_check(cast.dir == M.dir, "the shadow is cast by the mast as she is drawn, facing her way ([cast.dir] for [M.dir])")
	var/icon/mast_sheet = icon(M.icon, M.icon_state, M.dir, 1)
	var/reach = min(1 / tan(30), SUN_TREE_SHADOW_MAX)
	naval_check(abs(cast.transform.c + M.sun_yard_height * reach) < 0.5 && abs(cast.transform.f) < 0.5, "the yard's shadow lies west of the mast by her yard's height ([cast.transform.c],[cast.transform.f])")
	var/matrix/pole = null
	for (var/O in cast.overlays)
		if (O:icon == 'icons/effects/effects.dmi')
			pole = O:transform
	var/pole_plane = null
	for (var/O in cast.overlays)
		if (O:icon == 'icons/effects/effects.dmi')
			pole_plane = O:plane
	naval_check(pole, "the pole casts a shadow of its own")
	naval_check(pole_plane == FLOAT_PLANE, "drawn on the shadow's own plane, over the deck with it ([pole_plane])")
	if (pole)
		// The stick is the square's bottom edge middle (0,-16 from its centre) to its top edge middle (0,16); the square's centre sits 16,16 into the shadow.
		var/foot_x = pole.c - 16 * pole.b + world.icon_size / 2
		var/foot_y = pole.f - 16 * pole.e + world.icon_size / 2
		var/top_dx = pole.b * 32
		var/top_dy = pole.e * 32
		naval_check(abs(foot_x - mast_sheet.Width() / 2) < 0.5 && abs(foot_y - mast_sheet.Height() / 2) < 0.5, "the pole's shadow starts at the pole, the mast sprite's middle ([foot_x],[foot_y])")
		naval_check(top_dx < -10 && abs(top_dy) < 0.5 && abs(-top_dx - (M.crows_nest ? M.sun_mast_height + 8 : M.sun_mast_height) * reach) < 0.5, "and runs west as long as the mast is high ([top_dx],[top_dy])")
	// She leans 12 degrees as she steers and the mast is drawn turned with her deck: its outline turns before the sun lays it down.
	// The mast keeps one shadow of its own, painted anew each time from the shadows all masts share.
	var/obj/effect/sun_tree_shadow/own = M.sun_shadow_shown
	var/obj/effect/sun_tree_shadow/square = M.sun_shadow_cast
	naval_check(own != square && own.icon_state == square.icon_state && own.layer == square.layer && own.dir == square.dir, "her shadow is painted as the shared one")
	var/matrix/lean = matrix()
	lean.Turn(12)
	holder.transform = lean
	vehicle_tilt_turned(holder)
	var/obj/effect/sun_tree_shadow/leaning = M.sun_shadow_cast
	naval_check(leaning && leaning != square && M.sun_shadow_shown == own && (own in holder.vis_contents) && own.transform.b == leaning.transform.b, "a mast drawn turned with her deck casts a turned shadow, drawn by the same one of her own")
	// The yard's shadow turns with her about the pole and stays slid along the same sun; the pole's shadow is unchanged.
	var/matrix/sq = square.transform
	var/matrix/L = leaning ? leaning.transform : matrix()
	naval_check(abs(L.a - cos(12)) < 0.01 && abs(L.b - sin(12)) < 0.01 && abs(L.c - sq.c) < 0.01 && abs(L.f - sq.f) < 0.01 && leaning.layer == square.layer, "the turned mast's yard shadow turns with her, slid as far along the sun ([L.a],[L.b],[L.c],[L.f] vs [sq.c],[sq.f])")
	naval_check(leaning && leaning.overlays.len == square.overlays.len, "the turned mast keeps her pole's shadow")
	// A view turned a quarter clockwise (client.dir EAST) draws transforms on the screen: it is sent the same shadow cast by a sun a quarter back.
	var/obj/effect/sun_tree_shadow/twin = leaning ? leaning.sun_turned_twin(90) : null
	var/matrix/TW = twin ? twin.transform : matrix()
	var/twin_az = leaning ? leaning.sun_az - 90 : 0
	if (twin_az < 0)
		twin_az += 360
	naval_check(twin && twin != leaning && twin.sun_az == twin_az && twin.layer == leaning.layer, "a quarter-turned view gets the same mast shadow cast by a sun a quarter back ([twin ? twin.sun_az : null] for [leaning ? leaning.sun_az : null], layer [twin ? twin.layer : null])")
	naval_check(abs(TW.a - cos(12)) < 0.01 && abs(TW.b - sin(12)) < 0.01 && abs(TW.c) < 0.5 && TW.f < -10, "turned with her lean, its yard shadow slid down the turned screen instead of west ([TW.a],[TW.b],[TW.c],[TW.f])")
	naval_check(twin && twin.overlays.len == leaning.overlays.len, "and keeps the pole's shadow")
	var/image/turned = leaning ? leaning.sun_turned_image(90) : null
	naval_check(turned && turned.override && turned.plane == GAME_PLANE && turned.loc == leaning && turned.transform.c == TW.c && turned.transform.f == TW.f && leaning.sun_turned_image(90) == turned, "it is drawn by one override image on the shared shadow, made once")
	var/image/swung = new
	sun_mast_swing_draw(swung, TW, 40, 4, 90, 1000)
	naval_check(swung.transform.a == TW.a && swung.transform.c == TW.c && swung.transform.f == TW.f, "a view turned after her swing is over draws the swinging copy as she lies")
	// Half-way through the first piece of a four-piece swing (eased in), 90 degrees back: a view turned then starts the copy there, not at the piece's start.
	var/list/first_piece = turn_swing_piece(1, 4, 40)
	var/matrix/mid = sun_mast_swing_pose(matrix(), 40, 4, 90, first_piece[1] / 2)
	var/expect_mid = 90 - 22.5 * turn_swing_eased(0.5, first_piece[2])
	var/matrix/at_start = sun_mast_swing_pose(matrix(), 40, 4, 90, 0)
	var/matrix/at_end = sun_mast_swing_pose(matrix(), 40, 4, 90, 1000)
	naval_check(abs(mid.a - cos(expect_mid)) < 0.001 && abs(mid.b - sin(expect_mid)) < 0.001 && abs(at_start.b - 1) < 0.001 && abs(at_end.a - 1) < 0.001, "a view turned part-way through her swing draws the copy where the swing has got to ([mid.a],[mid.b] for [expect_mid])")
	var/obj/effect/sun_tree_shadow/tree = sun_tree_shadow_image("bare", 1.7, 16, 2, list(108, 15))
	naval_check(tree.sun_turned_twin(90) == sun_tree_shadow_image("bare", 1.7, 16, 2, list(18, 15)) && tree.sun_turned_twin(180) == sun_tree_shadow_image("bare", 1.7, 16, 2, list(288, 15)), "a tree's shadow is cast again by the sun turned back")
	holder.transform = matrix()
	vehicle_tilt_turned(holder)
	naval_check(M.sun_shadow_cast == square && M.sun_shadow_shown == own && !own.transform.b, "squared up again she casts the square shadow")
	var/obj/effect/sun_tree_shadow/morning = M.sun_shadow_cast
	sun_tree_angles = list(270, 20)
	naval_check(sun_mast_shadows_apply() >= 1 && M.sun_shadow_cast != morning && M.sun_shadow_shown == own && own.transform.c == M.sun_shadow_cast.transform.c, "a new sun paints the shadow anew")
	sun_mast_casters -= M
	M.after_load()
	naval_check(M in sun_mast_casters, "a mast restored from a save joins the casters again")
	sun_tree_angles = null
	sun_mast_shadows_apply()
	naval_check(!M.sun_shadow_shown && !(own in holder.vis_contents), "at night the shadow is gone")

	// A mast standing on its own tile draws itself.
	sun_tree_angles = list(180, 45)
	var/obj/structure/vehicleparts/movement/sail/premade/D = new(locate(10, 10, 2))
	D.update_icon()
	naval_check(D.sun_shadow_holder == D && (D.sun_shadow_shown in D.vis_contents), "a mast on its own tile carries its own shadow")
	naval_check(D.sun_shadow_shown.layer < 2.985, "on bare ground it is drawn as a ground shadow")
	// On a built hull's planks it is drawn over the planks, not under them.
	var/obj/covers/plank = new /obj/covers/wood(D.loc)
	D.sun_mast_shadow_update()
	naval_check(D.sun_shadow_shown && D.sun_shadow_shown.layer == 2.985 && D.sun_shadow_shown.layer > plank.layer, "on a built hull's planks it is drawn over the planks ([D.sun_shadow_shown ? D.sun_shadow_shown.layer : null] over [plank.layer])")
	qdel(plank)
	qdel(D)
	naval_check(!(D in sun_mast_casters), "a destroyed mast leaves the casters")
	sun_tree_angles = null
	naval_check(S, "ship kept")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
