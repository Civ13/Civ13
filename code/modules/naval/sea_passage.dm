// ============================================================
// Passages: the helm's autopilot (naval/hull_steer_spot.dm)
// ------------------------------------------------------------
// Ctrl+click on the sea from a helm (hull_steer_spot.dm) plots a passage to
// that spot and the helm follows it: a frame ship's wheel or a built hull's
// tiller. The plotter finds open water her whole hull fits through, clear
// of land, bared flats and other ships, straightens it into a few legs and,
// under sail alone, turns any leg that points into the wind into tacks
// (points_of_sail.dm). The helmsman sees the passage on the water.
//
// The helm steers for each turning point in turn with the same rudder as a
// Ctrl+clicked spot, and her speed stays what the helm rang. If she makes no
// headway for a while the passage is plotted again from where she lies; a
// hull that can go astern (hull_astern.dm) backs off first. A rudder order,
// a compass heading, a turn key or another spot takes the helm back.
//
// Cost: one bounded search when plotted (SEA_PASSAGE_NODES tiles at most),
// then a distance check each time the helm updates.
// ============================================================

#define SEA_PASSAGE_NODES 6000   // Most tiles one plot looks at.
#define SEA_PASSAGE_ARRIVED 2    // Tiles from a turning point that count as there.
#define SEA_PASSAGE_STUCK 300    // Deciseconds without getting a tile nearer before she plots again.
#define SEA_PASSAGE_REPLANS 3    // Plots again before the helm gives up.
#define SEA_PASSAGE_TACK 10      // Tiles of each tack.
#define SEA_PASSAGE_BACK 60      // Deciseconds she backs off before plotting again.

/datum/sea_passage
	var/datum/craft/craft = null                          // The built hull following it, or
	LAZY_VAR(/obj/structure/vehicleparts/axis/ship, frame_ship)  // the frame ship following it.
	var/turf/goal = null
	var/list/points = null       // Turning points still ahead, nearest first.
	LAZY_VAR(/mob, helmsman)  // Who plotted it, shown it and told how it goes.
	var/list/shown = null        // Images of the passage on the water, seen by the helmsman.
	var/clearance = 1
	var/best = null              // Fewest tiles to the next point since it was set.
	var/best_at = 0              // world.time of that.
	var/replans = 0
	var/backing_until = 0

/datum/sea_passage/Destroy()
	unshow()
	craft = null
	SET_LAZY(frame_ship, null)
	SET_LAZY(helmsman, null)
	return ..()

// ---- Plotting ----------------------------------------------------------------

/// Returns TRUE when turf T is water a hull may float on: liquid, not bared by the tide.
/proc/sea_passage_water(turf/T)
	return is_open_water(T) && !sea_flats_bare(T)

/// Returns TRUE when nothing solid stands on T but her own parts.
/datum/sea_passage/proc/clear_of_others(turf/T)
	// Her own decks are no obstacle to her.
	if (frame_ship && frame_ship.steer_goal_aboard(T))
		return TRUE
	if (craft && craft.body && craft.body.contains(T))
		return TRUE
	for (var/atom/movable/A in T) // any storey: a building over the water is in the way, but not works under it
		if (A.density && !ismob(A) && !storey_in_open_water(A))
			return FALSE
	return TRUE

/// Returns TRUE when her hull fits with its middle on T, per the plot's cache.
/datum/sea_passage/proc/fits(turf/T, list/cache)
	if (!T)
		return FALSE
	var/known = cache[T]
	if (!isnull(known))
		return known
	. = TRUE
	for (var/turf/N in block(locate(max(1, T.x - clearance), max(1, T.y - clearance), T.z), locate(min(world.maxx, T.x + clearance), min(world.maxy, T.y + clearance), T.z)))
		if (!sea_passage_water(N) || !clear_of_others(N))
			. = FALSE
			break
	cache[T] = .

/// Returns TRUE when every tile on the straight line from A to B fits her.
/datum/sea_passage/proc/line_fits(turf/A, turf/B, list/cache)
	var/dx = B.x - A.x
	var/dy = B.y - A.y
	var/steps = max(abs(dx), abs(dy))
	for (var/i = 1 to steps)
		if (!fits(locate(A.x + round(dx * i / steps, 1), A.y + round(dy * i / steps, 1), A.z), cache))
			return FALSE
	return TRUE

/// Returns the turning points from start to goal, nearest first, or null when no passage is found.
/datum/sea_passage/proc/plot(turf/start, turf/target)
	if (!start || !target || start.z != target.z)
		return null
	var/list/cache = list()
	cache[start] = TRUE
	// A goal she cannot lie on herself is reached by the nearest water she fits.
	if (!fits(target, cache))
		var/turf/near = null
		for (var/r = 1 to 6)
			for (var/turf/N in range(r, target))
				if (get_dist(N, target) == r && fits(N, cache))
					near = N
					break
			if (near)
				break
		if (!near)
			return null
		target = near
	var/list/path = search(start, target, cache)
	if (!path)
		return null
	. = straighten(path, cache)
	. = tack(., cache)

/// A* over the tiles she fits through. Returns the tiles from start to target, or null.
/datum/sea_passage/proc/search(turf/start, turf/target, list/cache)
	var/list/open = list(start)
	var/list/came = list()
	var/list/cost = list()
	cost[start] = 0
	var/list/score = list()
	score[start] = get_dist(start, target)
	var/looked = 0
	while (open.len && looked < SEA_PASSAGE_NODES)
		var/turf/T = open[1]
		for (var/turf/O in open)
			if (score[O] < score[T])
				T = O
		if (T == target)
			var/list/path = list(T)
			while (came[T])
				T = came[T]
				path.Insert(1, T)
			return path
		open -= T
		looked++
		for (var/d in alldirs)
			var/turf/N = get_step(T, d)
			if (!N || !fits(N, cache))
				continue
			var/step = (d in cardinal) ? 1 : 1.414
			var/c = cost[T] + step
			if (!isnull(cost[N]) && cost[N] <= c)
				continue
			cost[N] = c
			came[N] = T
			score[N] = c + sqrt((N.x - target.x) ** 2 + (N.y - target.y) ** 2)
			if (!(N in open))
				open += N
	return null

/// Returns the turning points of path: the farthest tile seen straight from each, nearest first (the start left out).
/datum/sea_passage/proc/straighten(list/path, list/cache)
	. = list()
	var/i = 1
	while (i < path.len)
		var/j = path.len
		while (j > i + 1 && !line_fits(path[i], path[j], cache))
			j--
		. += path[j]
		i = j

/// Under sail alone, turns each leg that points into the wind into tacks close-hauled on either side of it.
/datum/sea_passage/proc/tack(list/legs, list/cache)
	if (!sails_only())
		return legs
	var/turf/from = start_turf()
	if (!from)
		return legs
	var/wind = dir2angle(weather_wind_dir_at(from)) || 0
	. = list()
	var/side = 1
	for (var/turf/dest in legs)
		var/guard = 0
		while (from && get_dist(from, dest) > SEA_PASSAGE_ARRIVED && guard++ < 40)
			var/bearing = steer_spot_bearing(from, dest)
			if (abs(orbit_heading_delta(wind, bearing)) >= SAIL_NO_GO_ANGLE + 5)
				break
			// Close-hauled on this side of the wind for a tack's length, then go about.
			var/close = wind + side * (SAIL_NO_GO_ANGLE + 5)
			var/length = min(SEA_PASSAGE_TACK, get_dist(from, dest))
			var/turf/turn = locate(clamp(from.x + round(sin(close) * length, 1), 1, world.maxx), clamp(from.y + round(cos(close) * length, 1), 1, world.maxy), from.z)
			if (!turn || turn == from || !line_fits(from, turn, cache))
				side = -side
				close = wind + side * (SAIL_NO_GO_ANGLE + 5)
				turn = locate(clamp(from.x + round(sin(close) * length, 1), 1, world.maxx), clamp(from.y + round(cos(close) * length, 1), 1, world.maxy), from.z)
				if (!turn || turn == from || !line_fits(from, turn, cache))
					break
			. += turn
			from = turn
			side = -side
		. += dest
		from = dest

// ---- Following -----------------------------------------------------------------

/// Returns the tile her helm steers from: a built hull's placing corner, a frame ship's middle.
/datum/sea_passage/proc/start_turf()
	if (craft)
		var/datum/craft_body/built/B = craft.body
		return (istype(B) && B.placed()) ? locate(B.px, B.py, B.z) : null
	if (frame_ship)
		var/list/mid = frame_ship.steer_goal_middle()
		return mid ? locate(round(mid[1] / world.icon_size), round(mid[2] / world.icon_size), frame_ship.z) : null
	return null

/// Returns TRUE when only sails drive her.
/datum/sea_passage/proc/sails_only()
	if (craft)
		craft.fit_drives()
		return craft.sails_only()
	if (frame_ship)
		return frame_ship.masts.len && !frame_ship.engine
	return FALSE

/// Plots the passage from where she lies now. Returns TRUE when one was found.
/datum/sea_passage/proc/replot()
	var/list/found = plot(start_turf(), goal)
	if (!found || !found.len)
		return FALSE
	points = found
	best = null
	best_at = world.time
	show()
	aim()
	return TRUE

/// Points the helm at the next turning point.
/datum/sea_passage/proc/aim()
	var/turf/T = points && points.len ? points[1] : null
	if (craft)
		craft.steer_spot = T
	else if (frame_ship)
		frame_ship.steer_goal = T

/// Called each time the helm updates. Returns the turning point steered for, or null once the passage ends.
/datum/sea_passage/proc/update()
	var/turf/from = start_turf()
	// Anchored, or gone from where the helm can steer her: the passage is over.
	if (!from || !points || !points.len || (craft && (craft.anchored || !craft.course_free())))
		finish(null)
		return null
	if (world.time < backing_until)
		return points[1]
	if (craft && craft.astern && backing_until)
		backing_until = 0
		craft.astern = FALSE
		craft.set_speed(VESSEL_SPEED_SLOW)
	var/turf/T = points[1]
	var/dist = get_dist(from, T)
	if (dist <= SEA_PASSAGE_ARRIVED)
		points.Cut(1, 2)
		best = null
		best_at = world.time
		show()
		if (!points.len)
			// A built hull comes to all stop at the end; a frame ship's helmsman takes her on.
			if (craft)
				craft.set_speed(VESSEL_SPEED_STOP)
			finish(SPAN_NOTICE("She comes up on the end of the passage."))
			return null
		T = points[1]
		dist = get_dist(from, T)
	if (isnull(best) || dist < best)
		best = dist
		best_at = world.time
	else if (world.time - best_at > SEA_PASSAGE_STUCK && moving())
		stuck()
		T = points && points.len ? points[1] : null
	aim()
	return T

/// Returns TRUE while her helm has her under way, so a stop is not taken for being stuck.
/datum/sea_passage/proc/moving()
	if (craft)
		return craft.speed > 0 && !craft.anchored
	if (frame_ship)
		return frame_ship.moving
	return FALSE

/// She has made no headway: back off if she can, and plot again; give up after a few tries.
/datum/sea_passage/proc/stuck()
	replans++
	if (replans > SEA_PASSAGE_REPLANS)
		finish(SPAN_WARNING("The helm can find no way on to the end of the passage."))
		return
	if (craft && craft.can_go_astern() && !backing_until)
		craft.go_astern()
		backing_until = world.time + SEA_PASSAGE_BACK
		tell(SPAN_NOTICE("She makes no headway: the helm backs her off to try again."))
		return
	if (!replot())
		finish(SPAN_WARNING("The helm can find no passage on from here."))
		return
	tell(SPAN_NOTICE("She makes no headway: the helm plots the passage again."))

/// Tells the helmsman message.
/datum/sea_passage/proc/tell(message)
	if (craft)
		craft.crew_message(message)
	else if (helmsman)
		to_chat(helmsman, message)

/// Ends the passage, telling the helm message if given.
/datum/sea_passage/proc/finish(message)
	if (message)
		tell(message)
	if (craft && craft.passage == src)
		craft.passage = null
		craft.steer_spot = null
		craft.steer_to = null
	if (frame_ship && frame_ship.passage == src)
		frame_ship.passage = null
		frame_ship.steer_goal = null
		frame_ship.steer_align = null
	qdel(src)

// ---- Showing it ----------------------------------------------------------------

/// Draws the passage on the water for the helmsman: a line of marks along each leg.
/datum/sea_passage/proc/show()
	unshow()
	var/client/C = helmsman ? helmsman.client : null
	var/turf/from = start_turf()
	if (!C || !from || !points)
		return
	shown = list()
	for (var/turf/dest in points)
		var/steps = max(1, get_dist(from, dest))
		for (var/i = 1 to steps)
			if (i % 2 && i != steps)
				continue
			var/turf/T = locate(from.x + round((dest.x - from.x) * i / steps, 1), from.y + round((dest.y - from.y) * i / steps, 1), from.z)
			if (!T)
				continue
			var/image/I = image('icons/effects/effects.dmi', T, "white", TURF_LAYER + 0.05)
			I.color = (dest == points[points.len] && i == steps) ? "#7fff7f" : "#ffd23f"
			I.alpha = i == steps ? 140 : 70
			I.transform = i == steps ? matrix(0.5, 0, 0, 0, 0.5, 0) : matrix(0.25, 0, 0, 0, 0.25, 0)
			I.mouse_opacity = 0
			shown += I
		from = dest
	C.images += shown

/// Takes the passage off the helmsman's view.
/datum/sea_passage/proc/unshow()
	if (shown && helmsman && helmsman.client)
		helmsman.client.images -= shown
	shown = null

// ---- Starting one ----------------------------------------------------------------

/datum/craft
	var/tmp/datum/sea_passage/passage = null

/obj/structure/vehicleparts/axis/ship
	var/tmp/datum/sea_passage/passage = null

/// Plots a passage to T for a built hull or frame ship, steered by H. Returns the passage, or null when none is found.
/proc/sea_passage_start(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, mob/living/human/H, turf/T)
	var/datum/sea_passage/P = new
	P.craft = C
	SET_LAZY_ON(P, frame_ship, S)
	SET_LAZY_ON(P, helmsman, H)
	P.goal = T
	if (C && C.body)
		P.clearance = max(1, round(C.body.length_tiles() / 2))
	else if (S)
		P.clearance = max(1, round(S.maxdist / 2))
	if (!P.replot())
		P.craft = null
		SET_LAZY_ON(P, frame_ship, null)
		qdel(P)
		return null
	if (C)
		if (C.passage)
			C.passage.finish(null)
		C.passage = P
	if (S)
		if (S.passage)
			S.passage.finish(null)
		S.passage = P
	return P

#undef SEA_PASSAGE_NODES
#undef SEA_PASSAGE_ARRIVED
#undef SEA_PASSAGE_STUCK
#undef SEA_PASSAGE_REPLANS
#undef SEA_PASSAGE_TACK
#undef SEA_PASSAGE_BACK
