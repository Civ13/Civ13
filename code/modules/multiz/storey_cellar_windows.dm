// Cellar windows: a small window set high in the earth wall of a cellar, at
// the height of the ground outside.
//
// Build one from glass in a cellar one storey down, standing at the edge of
// the dug room and facing the earth. The ground tile outside it gets a window
// well, which the people up there see. From anywhere in the cellar the window
// shows the ground outside it: a wedge of tiles widening away from the well,
// as far as the view goes, cut short by walls and anything else that blocks
// sight up on the ground. Only the people in the cellar look out: the cellar
// stays out of sight from the ground.

// The cellar windows in the world, so cellar sight skips all work where there are none. Null until the first one is built.
var/global/list/cellar_windows = null

/obj/structure/cellar_window
	name = "cellar window"
	desc = "A small window set high in the cellar wall, level with the ground outside. Through it you see out along the ground."
	icon = 'icons/obj/cellar_window.dmi'
	icon_state = "cellar_window"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	flammable = FALSE
	// The window well on the ground outside.
	var/tmp/obj/effect/cellar_window_well/well = null // owned

// The top of the window seen from the ground: a small light well against the house.
/obj/effect/cellar_window_well
	name = "cellar window well"
	desc = "A small stone-lined pit against the house, with the top of a cellar window down in it behind an iron grate."
	icon = 'icons/obj/cellar_window.dmi'
	icon_state = "window_well"
	anchored = TRUE
	density = FALSE
	mouse_opacity = 1
	layer = TURF_LAYER + 0.2
	should_save = FALSE
	var/obj/structure/cellar_window/window = null // holder

/obj/effect/cellar_window_well/Destroy()
	if (window && window.well == src)
		window.well = null
	window = null
	return ..()

/obj/structure/cellar_window/New()
	..()
	cellar_window_setup()

/obj/structure/cellar_window/after_load()
	..()
	cellar_window_setup()

// Turned the way its builder faces: the well moves to the tile it now looks out on.
/obj/structure/cellar_window/set_dir(new_dir)
	. = ..()
	cellar_window_setup()

/obj/structure/cellar_window/Destroy()
	LAZYREMOVE(cellar_windows, src)
	loft_wall_epoch++
	if (well)
		qdel(well)
		well = null
	return ..()

/// Lists this window and lays its well on the ground tile it looks out on.
/obj/structure/cellar_window/proc/cellar_window_setup()
	if (QDELETED(src))
		return
	LAZYDISTINCTADD(cellar_windows, src)
	loft_wall_epoch++
	var/turf/outside = cellar_window_outside()
	if (well && (QDELETED(well) || well.loc != outside))
		qdel(well)
		well = null
	if (!well && outside)
		well = new(outside)
		well.window = src
	if (well)
		well.dir = turn(dir, 180)

/// Returns the ground tile this window looks out on.
/obj/structure/cellar_window/proc/cellar_window_outside()
	return isturf(loc) ? get_step(loc, dir) : null

/// Returns TRUE when A blocks sight up on the ground (a wall, a shut door, a tree).
/proc/cellar_window_turf_blocks(turf/T)
	return !T || T.opacity || T.has_opaque_atom

/// Returns why a cellar window can't be built on T by user, facing the way they face, or null (tile_build_refusal).
/proc/cellar_window_build_refusal(turf/T, mob/user)
	if (!ismob(user) || !user.loft_floor || !user.loft_floor.earth_bound)
		return "A cellar window goes in the wall of a cellar: dig one first and build it from inside."
	if (user.loft_floor.storey != -1)
		return "Only a cellar one storey down reaches up to the ground outside."
	if (!T || get_turf(user) != T)
		return "Stand at the edge of the cellar to build it."
	if (!(user.dir in cardinal))
		return "Face the cellar wall the window should go in."
	var/turf/outside = get_step(T, user.dir)
	if (!outside || loft_at(outside, -1))
		return "Face the earth wall of the cellar, not more of the cellar."
	var/turf/floor/F = outside
	if (!istype(F) || F.density || istype(F, /turf/floor/beach/water) || istype(F, /turf/floor/lava))
		return "There is no open ground outside there for the window to look out on."
	if (storey_tunnel_at(outside))
		return "A tunnel goes down outside there."
	for (var/obj/structure/cellar_window/W in storey_contents(T, user))
		if (!QDELETED(W) && W.dir == user.dir)
			return "There is already a window in that wall."
	return null

/// Returns the ground tiles in half_x and half_y of here that the cellar windows of storey let a person there see.
/proc/cellar_window_seen_turfs(turf/here, storey, half_x, half_y)
	. = list()
	if (!here || !length(cellar_windows))
		return
	for (var/obj/structure/cellar_window/W in cellar_windows)
		if (QDELETED(W) || W.z != here.z || W.storey_fitting != storey || !isturf(W.loc))
			continue
		// The window stands in this cellar's view, or it shows nothing to them.
		if (abs(W.x - here.x) > half_x || abs(W.y - here.y) > half_y)
			continue
		cellar_window_view(W, here, half_x, half_y, .)

/// Adds to seen the ground tiles window W shows, within half_x and half_y of here.
/proc/cellar_window_view(obj/structure/cellar_window/W, turf/here, half_x, half_y, list/seen)
	var/turf/outside = W.cellar_window_outside()
	// Dug out in front of it, or walled up outside: nothing to see.
	if (!outside || loft_at(outside, W.storey_fitting) || cellar_window_turf_blocks(outside))
		if (outside)
			seen[outside] = TRUE
		return
	var/d = W.dir
	var/ax = (d == EAST) ? 1 : ((d == WEST) ? -1 : 0)
	var/ay = (d == NORTH) ? 1 : ((d == SOUTH) ? -1 : 0)
	var/reach = max(half_x, half_y) * 2
	for (var/depth in 0 to reach)
		var/any = FALSE
		for (var/side in -depth to depth)
			var/tx = outside.x + ax * depth + (ax ? 0 : side)
			var/ty = outside.y + ay * depth + (ay ? 0 : side)
			if (abs(tx - here.x) > half_x || abs(ty - here.y) > half_y)
				continue
			if (tx < 1 || ty < 1 || tx > world.maxx || ty > world.maxy)
				continue
			any = TRUE
			var/turf/T = locate(tx, ty, outside.z)
			if (!T || seen[T])
				continue
			if (cellar_window_clear_line(outside, T))
				seen[T] = TRUE
		if (!any && depth > 0)
			return

/// Returns TRUE when nothing that blocks sight stands between from and to_turf (to_turf itself may).
/proc/cellar_window_clear_line(turf/from, turf/to_turf)
	var/turf/at = from
	var/steps = 0
	while (at && at != to_turf && steps++ < 64)
		at = get_step_towards(at, to_turf)
		if (at && at != to_turf && cellar_window_turf_blocks(at))
			return FALSE
	return TRUE
