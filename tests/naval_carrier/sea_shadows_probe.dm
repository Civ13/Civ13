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
	naval_check(M.sun_shadow_shown.overlays.len && !pools_low, "its light pool is raised over the frames with it ([M.sun_shadow_shown.overlays.len] overlays, [pools_low] left low)")
	naval_check(M in sun_mast_casters, "and joins the casters")
	// She leans 12 degrees as she steers and the mast is drawn turned with her deck: its outline turns before the sun lays it down.
	var/obj/effect/sun_tree_shadow/square = M.sun_shadow_shown
	var/matrix/lean = matrix()
	lean.Turn(12)
	holder.transform = lean
	vehicle_tilt_turned(holder)
	var/obj/effect/sun_tree_shadow/leaning = M.sun_shadow_shown
	naval_check(leaning && leaning != square && (leaning in holder.vis_contents) && !(square in holder.vis_contents), "a mast drawn turned with her deck casts a turned shadow")
	// It starts at the turned mast's foot, and its length still points straight away from the sun.
	var/list/fit = sun_silhouette_fit(M.icon, M.icon_state)
	var/icon/sheet = icon(M.icon, M.icon_state, SOUTH, 1)
	var/fx = fit[1] - sheet.Width() / 2
	var/fy = fit[2] - sheet.Height() / 2
	var/tx = fx * cos(12) + fy * sin(12)
	var/ty = -fx * sin(12) + fy * cos(12)
	var/matrix/L = leaning ? leaning.transform : matrix()
	var/foot_x = L.a * fx + L.b * fy + L.c
	var/foot_y = L.d * fx + L.e * fy + L.f
	naval_check(abs(foot_x - tx) < 0.5 && abs(foot_y - ty) < 0.5, "the turned shadow starts at the turned mast's foot ([foot_x],[foot_y] for [tx],[ty])")
	var/matrix/sq = square.transform
	// A point up the mast, turned with her, throws its shadow along the same sun the square mast's points do: the sun's part of both transforms is the same.
	var/vx = 20 * sin(12)
	var/vy = 20 * cos(12)
	var/want_dx = sq.a * vx + sq.b * vy
	var/want_dy = sq.d * vx + sq.e * vy
	var/le_dx = L.a * fx + L.b * (fy + 20) + L.c - foot_x
	var/le_dy = L.d * fx + L.e * (fy + 20) + L.f - foot_y
	naval_check(abs(le_dx - want_dx) < 0.5 && abs(le_dy - want_dy) < 0.5 && leaning.layer == square.layer, "the turned mast's top is cast along the sun from the foot ([le_dx],[le_dy] vs [want_dx],[want_dy])")
	holder.transform = matrix()
	vehicle_tilt_turned(holder)
	naval_check(M.sun_shadow_shown == square && (square in holder.vis_contents), "squared up again she casts the square shadow")
	var/obj/effect/sun_tree_shadow/morning = M.sun_shadow_shown
	sun_tree_angles = list(270, 20)
	naval_check(sun_mast_shadows_apply() >= 1 && M.sun_shadow_shown != morning && !(morning in holder.vis_contents), "a new sun swaps the shadow")
	sun_mast_casters -= M
	M.after_load()
	naval_check(M in sun_mast_casters, "a mast restored from a save joins the casters again")
	sun_tree_angles = null
	sun_mast_shadows_apply()
	naval_check(!M.sun_shadow_shown && !(morning in holder.vis_contents), "at night the shadow is gone")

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
