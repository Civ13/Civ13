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
// The helm steers along each leg in turn with the same rudder as a
// Ctrl+clicked spot, and brings her back onto the line when a current or a
// swell has set her off it. Her speed stays what the helm rang, but she
// eases to slow ahead for the last few tiles and stops at the end, or
// anchors there when asked (a frame ship under sail always anchors). If she makes no headway for a while the passage
// is plotted again from where she lies; a hull that can go astern
// (hull_astern.dm) backs off first. She puts her rudder over early
// enough before a turning point to come round onto the next leg. A rudder order, a compass heading, a turn
// key or another spot takes the helm back.
//
// On the CHART page of the helm displays (hull_mfd.dm) a crew lays a line
// before she follows it: a passage as a draft, through any number of places,
// with each leg's heading, time and how far off it she may stray.
//
// Cost: one bounded search for each place when plotted (SEA_PASSAGE_NODES
// tiles at most), then a distance check each time the helm updates.
// ============================================================

#define SEA_PASSAGE_NODES 6000   // Most tiles one plot looks at.
#define SEA_PASSAGE_BASIN 400    // Tiles looked at round a goal to tell whether it is shut in.
#define SEA_PASSAGE_ARRIVED 2    // Tiles from a turning point that count as there.
#define SEA_PASSAGE_STUCK 300    // Deciseconds without getting a tile nearer before she plots again.
#define SEA_PASSAGE_REPLANS 3    // Plots again before the helm gives up.
#define SEA_PASSAGE_TACK 10      // Tiles of each tack.
#define SEA_PASSAGE_BACK 60      // Deciseconds she backs off before plotting again.
#define SEA_PASSAGE_AHEAD 6      // Tiles further along the line that the helm steers for.
#define SEA_PASSAGE_SLANT 1.2    // Tiles ahead for each tile off it at least: she comes back at under 45 degrees, so a hull need not come about for it.
#define SEA_PASSAGE_ON_IT 0.75   // Tiles off the line that still count as on it.
#define SEA_PASSAGE_PASSED 4     // Tiles off a turning point that still count once she has run past it.
#define SEA_PASSAGE_SHARPEST 130 // Degrees: a sharper turn is begun no earlier than this one.
#define SEA_PASSAGE_HELM_LOOK 20  // Deciseconds between looks for somebody at the helm.
#define SEA_PASSAGE_HELM_LEFT 200 // Deciseconds she holds the line with nobody there.
#define SEA_PASSAGE_STEAM_AGE 4   // The first age (map.ordinal_age) with steering engines.
#define SEA_PASSAGE_EASE 8       // Tiles from the end where a built hull eases to slow ahead.
#define SEA_PASSAGE_WAY_OUT 40    // Most degrees off her bow she slants to get clear of a berth: past 45 she comes about.

/datum/sea_passage
	var/datum/craft/craft = null                          // The built hull following it, or
	LAZY_VAR(/obj/structure/vehicleparts/axis/ship, frame_ship)  // the frame ship following it.
	var/list/goals = null        // The places it goes through, still ahead; the last is the end.
	var/list/goal_points = null  // The turning point each of goals was plotted to.
	var/list/points = null       // Turning points still ahead, nearest first.
	var/turf/leg_from = null     // Where the leg she sails now began.
	var/under_sail = FALSE       // Only sails drove her when it was plotted.
	var/draft = FALSE            // Laid on the chart, not followed yet.
	var/anchor_at_end = FALSE
	var/eased = FALSE            // She was eased to slow ahead for the end.
	LAZY_VAR(/mob, helmsman)  // Who plotted it, shown it and told how it goes.
	var/list/shown = null        // Images of the passage on the water, seen by the helmsman.
	var/clearance = 1
	var/best = null              // Fewest tiles to the next point since it was set.
	var/best_at = 0              // world.time of that.
	var/replans = 0
	var/backing_until = 0
	var/helm_look_at = 0
	var/helm_left_at = null      // world.time the helm was found empty.
	var/helm_grace_until = 0     // world.time until which it may be, after a landfall (voyage_plan.dm).
	var/tmp/datum/voyage_plan/voyage = null // The voyage plan this is a leg of (voyage_plan.dm): it ends at a sea edge.

/datum/sea_passage/Destroy()
	unshow()
	if (craft && craft.chart_plan == src)
		craft.chart_plan = null
	if (frame_ship && frame_ship.chart_plan == src)
		frame_ship.chart_plan = null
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
	// A turf lists what overlaps it by pixels too, such as her own deck under way: only what is filed on it counts.
	for (var/atom/movable/A in T) // any storey: a building over the water is in the way, but not works under it
		if (A.loc == T && A.density && !ismob(A) && !storey_in_open_water(A))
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
	// Each tile looked at once, however many places on it her hull is tried in.
	var/list/tiles_free = cache["tiles"]
	if (!tiles_free)
		tiles_free = list()
		cache["tiles"] = tiles_free
	for (var/turf/N in block(locate(max(1, T.x - clearance), max(1, T.y - clearance), T.z), locate(min(world.maxx, T.x + clearance), min(world.maxy, T.y + clearance), T.z)))
		var/free = tiles_free[N]
		if (isnull(free))
			free = sea_passage_water(N) && clear_of_others(N)
			tiles_free[N] = free
		if (!free)
			. = FALSE
			break
	cache[T] = .

/// Returns TRUE when no water she fits through leads out of the basin target lies in to start.
/datum/sea_passage/proc/shut_in(turf/start, turf/target, list/cache)
	var/list/seen = list()
	seen[target] = TRUE
	for (var/i = 1, i <= seen.len, i++)
		if (seen.len > SEA_PASSAGE_BASIN)
			return FALSE
		var/turf/T = seen[i]
		if (T == start)
			return FALSE
		for (var/d in alldirs)
			var/turf/N = get_step(T, d)
			if (N && !seen[N] && fits(N, cache))
				seen[N] = TRUE
	return TRUE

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
	// Berthed alongside, she first gets clear of the quay.
	var/turf/berth = start
	var/turf/clear = fits(start, cache) ? null : way_out(start, cache)
	if (clear)
		start = clear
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
	// Straight there when nothing lies between.
	var/list/path = null
	if (line_fits(start, target, cache))
		path = start == target ? list(start) : list(start, target)
	else if (!shut_in(start, target, cache))
		path = search(start, target, cache)
	if (!path)
		return null
	. = straighten(path, cache)
	if (clear)
		. = list(clear) + .
	. = tack(., cache, berth)

/// Where a built hull lying too close to land to come about gets clear of it: the nearest water she fits that she reaches on her present facing, slanting
/// off to either side of her bow (hull_course.dm). Null when she has room already or there is none.
/datum/sea_passage/proc/way_out(turf/start, list/cache)
	if (!craft || !craft.course_free())
		return null
	for (var/d in alldirs)
		if (fits(get_step(start, d), cache))
			return null
	var/datum/craft_body/built/B = craft.body
	var/bow = dir2angle(B.heading()) || 0
	var/list/deck = B.cells()
	for (var/r in 1 to clearance * 4)
		var/least = SEA_PASSAGE_WAY_OUT + 1
		for (var/turf/N in range(r, start))
			if (get_dist(N, start) != r)
				continue
			var/slant = abs(orbit_heading_delta(bow, steer_spot_bearing(start, N)))
			if (slant < least && fits(N, cache) && lane_clear(start, N, deck))
				. = N
				least = slant
		if (.)
			return

/// TRUE when her decks, kept on their present facing, stay on free water all the way from start to turf N.
/datum/sea_passage/proc/lane_clear(turf/start, turf/N, list/deck)
	var/dx = N.x - start.x
	var/dy = N.y - start.y
	var/steps = max(abs(dx), abs(dy))
	for (var/i in 1 to steps)
		var/off_x = round(dx * i / steps, 1)
		var/off_y = round(dy * i / steps, 1)
		for (var/turf/cell in deck)
			var/turf/T = locate(cell.x + off_x, cell.y + off_y, cell.z)
			if (!T || !sea_passage_water(T) || !clear_of_others(T))
				return FALSE
	return TRUE

/// A* over the tiles she fits through. Returns the tiles from start to target, or null.
/datum/sea_passage/proc/search(turf/start, turf/target, list/cache)
	// Tiles to look at next, in heaps by how long a way through them would be, to the tile: heap 1 is as short as the straight line.
	var/list/heaps = list(list(start))
	var/shortest = sqrt((start.x - target.x) ** 2 + (start.y - target.y) ** 2)
	var/at = 1
	var/list/came = list()
	var/list/cost = list()
	cost[start] = 0
	var/list/done = list()
	var/looked = 0
	while (looked < SEA_PASSAGE_NODES)
		while (at <= heaps.len && !length(heaps[at]))
			at++
		if (at > heaps.len)
			return null
		var/list/heap = heaps[at]
		var/turf/T = heap[heap.len]
		heap.len--
		if (done[T])
			continue
		done[T] = TRUE
		if (T == target)
			var/list/path = list(T)
			while (came[T])
				T = came[T]
				path.Insert(1, T)
			return path
		looked++
		for (var/d in alldirs)
			var/turf/N = get_step(T, d)
			if (!N || done[N] || !fits(N, cache))
				continue
			var/step = (d in cardinal) ? 1 : 1.414
			var/c = cost[T] + step
			if (!isnull(cost[N]) && cost[N] <= c)
				continue
			cost[N] = c
			came[N] = T
			var/put = max(at, round(c + sqrt((N.x - target.x) ** 2 + (N.y - target.y) ** 2) - shortest) + 1)
			if (heaps.len < put)
				heaps.len = put
			var/list/into = heaps[put]
			if (into)
				into += N
			else
				heaps[put] = list(N)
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
/datum/sea_passage/proc/tack(list/legs, list/cache, turf/from)
	if (!sails_only())
		return legs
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

/// Returns the tile her middle lies on: what a passage is plotted from, and what the chart is drawn round.
/datum/sea_passage/proc/start_turf()
	if (craft)
		return istype(craft.body, /datum/craft_body/built) ? craft.centre() : null
	if (frame_ship)
		return frame_ship.steer_middle_turf()
	return null

/// Returns the tile the helm holds on the line: her middle, as it lies once a built hull has come about onto the leg she sails (steer_middle()).
/datum/sea_passage/proc/leg_turf()
	var/turf/at = start_turf()
	if (!craft || !at || !length(points))
		return at
	var/turf/from = leg_from || at
	var/turf/next = points[1]
	if (from == next)
		return at
	return craft.steer_middle(next, steer_spot_bearing(from, next), TRUE) || at

/// Returns TRUE when only sails drive her.
/datum/sea_passage/proc/sails_only()
	if (craft)
		craft.fit_drives()
		return craft.sails_only()
	if (frame_ship)
		return frame_ship.sails_only()
	return FALSE

/// Plots the passage from where she lies now. Returns TRUE when one was found.
/datum/sea_passage/proc/replot()
	var/turf/from = start_turf()
	if (!from || !length(goals))
		return FALSE
	var/list/found = list()
	var/list/ends = list()
	var/list/ahead = list()
	var/turf/at = from
	for (var/turf/T in goals)
		// The last run of a voyage's leg goes straight at the sea edge, closer than a passage is plotted.
		var/list/legs = (voyage && T == goals[goals.len]) ? list(T) : plot(at, T)
		if (!legs)
			return FALSE
		// She lies there already.
		if (!legs.len)
			continue
		found += legs
		at = legs[legs.len]
		ends += at
		ahead += T
	if (!found.len)
		return FALSE
	goals = ahead
	points = found
	goal_points = ends
	set_out(from)
	under_sail = sails_only()
	eased = FALSE
	best = null
	best_at = world.time
	if (draft)
		return TRUE
	show()
	aim()
	return TRUE

/// Starts the next leg at from. A hull that must come about for it starts it from where her middle lies then, when the way on from there is clear.
/datum/sea_passage/proc/set_out(turf/from)
	leg_from = from
	if (!craft)
		return
	// A turning point hardly farther off than her own bow is left out when the way on is clear without it.
	while (points.len > 1 && points[1] != goal_points[1] && get_dist(from, points[1]) <= clearance && line_fits(from, points[2], list()))
		points.Cut(1, 2)
	var/turf/next = points[1]
	craft.steer_middle_for = null
	var/turf/onto = leg_turf()
	if (!onto || onto == next || from == next || onto == start_turf())
		return
	// On a slant near 45 degrees the way on may lie wrong for her hull either way: she keeps the one nearer to it.
	var/heading = craft.body.heading()
	var/then = abs(orbit_heading_delta(dir2angle(craft.steer_middle_dir), steer_spot_bearing(onto, next)))
	if (then > 45 && then >= abs(orbit_heading_delta(dir2angle(heading), steer_spot_bearing(from, next))))
		craft.steer_middle_dir = heading
	else if (line_fits(onto, next, list()))
		leg_from = onto

/// Points the helm at the next turning point.
/datum/sea_passage/proc/aim()
	var/turf/T = points && points.len ? points[1] : null
	if (craft)
		craft.steer_spot = T
	else if (frame_ship)
		frame_ship.steer_goal = T

/// Called each time the helm updates. Returns the turning point steered for, or null once the passage ends.
/datum/sea_passage/proc/update()
	var/turf/from = leg_turf()
	// Anchored, or gone from where the helm can steer her: the passage is over.
	if (!from || !points || !points.len || (craft && (craft.anchored || !craft.course_free())))
		finish(null)
		return null
	if (!helm_watch())
		return null
	if (world.time < backing_until)
		return points[1]
	if (voyage && voyage.at_edge(from))
		return null
	// Her engine was started or stopped on the way: under sail she tacks, under engine she need not.
	if (frame_ship && !channel && under_sail != frame_ship.sails_only())
		if (!replot())
			finish(SPAN_WARNING("The helm can find no passage on from here."))
			return null
		tell(SPAN_NOTICE("[under_sail ? "Her engine is off" : "Her engine is running"]: the helm plots the passage again."))
		from = leg_turf()
	// Coming in along leading marks she is watched against the line (harbour_approach.dm).
	if (channel && !channel_watch(from))
		return null
	if (craft && craft.astern && backing_until)
		backing_until = 0
		craft.astern = FALSE
		craft.set_speed(VESSEL_SPEED_SLOW)
	var/turf/T = points[1]
	var/dist = get_dist(from, T)
	if (dist <= SEA_PASSAGE_ARRIVED || (dist <= SEA_PASSAGE_PASSED && run_past(from)) || wheel_over(from))
		if (length(goal_points) && goal_points[1] == T)
			goal_points.Cut(1, 2)
			goals.Cut(1, 2)
		points.Cut(1, 2)
		best = null
		best_at = world.time
		show()
		if (!points.len)
			arrive()
			return null
		// In by a channel she is held on the line of its marks, whichever way she came to it.
		if (channel && length(goals) == 1)
			leg_from = channel_out
		else
			set_out(T)
		from = leg_turf()
		T = points[1]
		dist = get_dist(from, T)
	// She has missed it, and has room now to come round for it again.
	else if (craft && !channel_running && dist > clearance * 2 + SEA_PASSAGE_PASSED && run_past(from))
		set_out(start_turf())
		from = leg_turf()
	// She comes up on the end at slow ahead (harbour_approach.dm). Rung faster again, she stays so.
	if (!eased && !voyage && points.len == 1 && dist <= SEA_PASSAGE_EASE)
		ease()
	if (isnull(best) || dist < best)
		best = dist
		best_at = world.time
	else if (world.time - best_at > SEA_PASSAGE_STUCK && moving())
		stuck()
		T = points && points.len ? points[1] : null
	aim()
	return T

/// She is at the end: she stops, and anchors when asked. In from a channel, a hull makes for a berth that takes her, if one is close.
/datum/sea_passage/proc/arrive()
	var/datum/craft/C = craft
	var/obj/structure/vehicleparts/axis/ship/S = frame_ship
	var/way_in = channel
	var/anchor = anchors_at_end()
	var/place = way_in ? "She is in by [way_in]" : "She comes up on the end of the passage"
	if (C && way_in)
		finish(null)
		C.set_speed(VESSEL_SPEED_STOP)
		var/obj/structure/berth/quay/Q = channel_berth(C)
		if (Q)
			C.crew_message(SPAN_NOTICE("[place] and makes for [Q.berth_name()]."))
			return
		C.crew_message(SPAN_NOTICE("[place] and drops anchor."))
		C.set_anchor(TRUE)
		return
	finish(SPAN_NOTICE("[place][anchor ? " and drops anchor" : ""]."))
	if (C)
		C.set_speed(VESSEL_SPEED_STOP)
		if (anchor)
			C.set_anchor(TRUE)
	else if (S)
		S.passage_stop(anchor)

/// Returns TRUE while somebody works the helm, or a steering engine does. She holds the line a few moments without, then the passage ends.
/datum/sea_passage/proc/helm_watch()
	if (world.time < helm_look_at)
		return TRUE
	helm_look_at = world.time + SEA_PASSAGE_HELM_LOOK
	if (steers_herself() || helm_held())
		helm_left_at = null
		helm_grace_until = 0
		return TRUE
	if (isnull(helm_left_at))
		helm_left_at = world.time
		tell(SPAN_NOTICE("Nobody is at the helm. She holds the line a few moments more."))
	if (world.time < helm_grace_until || world.time - helm_left_at < SEA_PASSAGE_HELM_LEFT)
		return TRUE
	finish(SPAN_WARNING("With nobody at the helm she leaves the line and holds this heading."))
	return FALSE

/// Returns TRUE when she has a steering engine to hold her on the line: a vessel under engine, from the age of steam on.
/datum/sea_passage/proc/steers_herself()
	if (!map || map.ordinal_age < SEA_PASSAGE_STEAM_AGE)
		return FALSE
	if (frame_ship)
		return frame_ship.engine && frame_ship.engine.on
	for (var/datum/craft_drive/fitted/engine/E in craft.drives)
		if (E.ready())
			return TRUE
	return FALSE

/// Returns TRUE when somebody awake and on their feet is within reach of her helm, or awake in a frame ship's driver's seat.
/datum/sea_passage/proc/helm_held()
	var/mob/living/D = frame_ship ? frame_ship.driver : null
	if (istype(D) && D.stat == CONSCIOUS && !D.sleeping)
		return TRUE
	var/atom/movable/helm = craft ? craft.sea_approach_tiller() : frame_ship.ship_wheel()
	if (!helm)
		return FALSE
	for (var/mob/living/human/H in range(1, helm))
		if (H.stat == CONSCIOUS && !H.lying && !H.sleeping && within_reach(H, helm))
			return TRUE
	return FALSE

/// Returns list(tiles along the leg, tiles off it, starboard positive, the leg's length, its bearing) for the place x, y, or null when she sails no leg.
/datum/sea_passage/proc/leg_place(x, y)
	var/turf/next = length(points) ? points[1] : null
	if (!next || !leg_from || next == leg_from)
		return null
	var/bearing = 90 - arctan(next.x - leg_from.x, next.y - leg_from.y)
	var/rx = x - leg_from.x
	var/ry = y - leg_from.y
	return list(rx * sin(bearing) + ry * cos(bearing), rx * cos(bearing) - ry * sin(bearing), sqrt((next.x - leg_from.x) ** 2 + (next.y - leg_from.y) ** 2), bearing)

/// Returns list(her pace in tiles a second, how fast her bow swings hard over in degrees a second), or null when she is stopped.
/datum/sea_passage/proc/way_on()
	if (craft)
		var/rate = craft.course_turn_rate(2)
		return rate > 0 ? list(craft.course_pace_now(), rate) : null
	if (frame_ship && frame_ship.moving && frame_ship.vehicle_m_delay > 0)
		return list(10 / frame_ship.vehicle_m_delay, frame_ship.steer_goal_rate())
	return null

/// Returns TRUE when a vessel at from must put her rudder over now to come round onto the next leg instead of running past it.
/datum/sea_passage/proc/wheel_over(turf/from)
	if (length(points) < 2 || !leg_from)
		return FALSE
	var/turf/T = points[1]
	var/turf/next = points[2]
	var/bearing = steer_spot_bearing(T, next)
	var/turn = min(abs(orbit_heading_delta(steer_spot_bearing(from, T), bearing)), SEA_PASSAGE_SHARPEST)
	if (turn < 20)
		return FALSE
	var/list/way = way_on()
	if (!way)
		return FALSE
	var/length = sqrt((next.x - T.x) ** 2 + (next.y - T.y) ** 2)
	// The radius of her turning circle, and how far from the corner a circle that touches both legs leaves the first.
	var/lead = min(way[1] * 57.3 / way[2] * tan(turn / 2), length / 2)
	if (sqrt((T.x - from.x) ** 2 + (T.y - from.y) ** 2) > lead)
		return FALSE
	// Only where the corner she cuts is clear water.
	var/turf/onto = locate(round(T.x + lead * sin(bearing), 1), round(T.y + lead * cos(bearing), 1), T.z)
	return onto && line_fits(from, onto, list())

/// Returns TRUE when from lies beyond the end of the leg she sails.
/datum/sea_passage/proc/run_past(turf/from)
	var/list/found = leg_place(from.x, from.y)
	return found && found[1] >= found[3]

/// Returns the heading in whole degrees that holds her on the line, or brings her back to it, from the place x, y.
/datum/sea_passage/proc/course_to_make(x, y)
	var/turf/next = points[1]
	var/list/found = leg_place(x, y)
	var/tx = next.x
	var/ty = next.y
	// As good as on it, she steers straight for the turning point.
	if (found && abs(found[2]) >= SEA_PASSAGE_ON_IT)
		// Steer for a place on the line a little ahead of her, never past its end. Far off it she closes it on a slant, not straight across.
		var/along = min(max(0, found[1]) + max(SEA_PASSAGE_AHEAD, abs(found[2]) * SEA_PASSAGE_SLANT), found[3])
		tx = leg_from.x + along * sin(found[4])
		ty = leg_from.y + along * cos(found[4])
	if (abs(tx - x) < 0.01 && abs(ty - y) < 0.01)
		return null
	. = 90 - arctan(tx - x, ty - y)
	// Under sail alone she is not pointed into the wind to get back on it.
	if (under_sail)
		var/turf/at = locate(clamp(round(x), 1, world.maxx), clamp(round(y), 1, world.maxy), next.z)
		var/wind = dir2angle(weather_wind_dir_at(at)) || 0
		var/off = orbit_heading_delta(wind, .)
		if (abs(off) < SAIL_NO_GO_ANGLE + 2)
			. = wind + (off < 0 ? -1 : 1) * (SAIL_NO_GO_ANGLE + 2)
	return orbit_heading_normal(round(., 1))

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
	var/datum/voyage_plan/V = voyage
	voyage = null
	if (craft && craft.passage == src)
		craft.passage = null
		craft.steer_spot = null
		craft.steer_to = null
	if (frame_ship && frame_ship.passage == src)
		frame_ship.passage = null
		frame_ship.steer_goal = null
		frame_ship.steer_align = null
	if (V)
		V.leg_over()
	qdel(src)

// ---- What the chart shows of it (hull_mfd.dm) ----

/// Returns the craft whose instruments and papers she sails by: her own, or the one kept for a frame ship.
/datum/sea_passage/proc/papers()
	return craft || craft_of_axis(frame_ship)

/// Returns list(length, beam) of her hull in tiles.
/datum/sea_passage/proc/hull_size()
	if (craft)
		return list(craft.body.length_tiles(), craft.body.beam_tiles())
	return frame_ship ? frame_ship.ship_hull_size() : list(1, 1)

/// Returns TRUE when she drops anchor at the end. A frame ship under sail has no other way to lie still.
/datum/sea_passage/proc/anchors_at_end()
	return anchor_at_end || (frame_ship && frame_ship.stops_by_anchor())

/// Returns each leg still ahead as list(turf from, turf to, bearing, tiles, seconds, close-hauled, tiles she may be off at its end). Seconds is null when she could make no way there.
/datum/sea_passage/proc/legs()
	. = list()
	var/turf/from = start_turf()
	var/datum/craft/her = papers()
	if (!her || !from || !length(points))
		return
	var/list/bearings = list()
	var/list/places = list()
	var/turf/at = from
	for (var/turf/T in points)
		bearings += steer_spot_bearing(at, T)
		places += locate(round((at.x + T.x) / 2), round((at.y + T.y) / 2), at.z)
		at = T
	var/under_way = !draft && moving()
	var/list/paces
	if (craft)
		paces = craft.course_paces(bearings, under_way ? craft.speed : null, places)
	else
		paces = frame_ship.ship_paces(bearings, under_way ? frame_ship.currentspeed : null, places)
	var/doubt = tan(her.heading_doubt())
	var/off = 0
	at = from
	for (var/i = 1 to points.len)
		var/turf/T = points[i]
		var/turf/mid = places[i]
		var/bearing = bearings[i]
		var/tiles = sqrt((T.x - at.x) ** 2 + (T.y - at.y) ** 2)
		var/seconds = paces[i] > 0 ? tiles / paces[i] : null
		// Off by what her heading is not known to, and by the current across her while she sails it.
		off += tiles * doubt
		var/list/current = sea_current_at(mid)
		if (current && seconds)
			off += abs(current[1] * cos(bearing) - current[2] * sin(bearing)) * seconds
		var/close = under_sail && point_of_sail_angle(bearing, weather_wind_dir_at(mid)) == SAIL_POINT_CLOSE
		. += list(list(at, T, bearing, tiles, seconds, close, off))
		at = T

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
	var/tmp/datum/sea_passage/chart_plan = null // A line laid on the chart, not followed yet.

/obj/structure/vehicleparts/axis/ship
	var/tmp/datum/sea_passage/passage = null
	var/tmp/datum/sea_passage/chart_plan = null // A line laid on the chart, not followed yet.

/// Returns how many tiles a hull keeps clear on every side of her middle.
/datum/craft/proc/passage_clearance()
	return body ? max(1, round(body.length_tiles() / 2)) : 1

/// Returns how many tiles a frame ship keeps clear on every side of her middle.
/obj/structure/vehicleparts/axis/ship/proc/passage_clearance()
	return max(1, round(maxdist / 2))

/// Returns a line through goals laid for built hull C or frame ship S, not followed yet, or null when no way is found.
/proc/sea_passage_draft(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, list/goals, anchor = FALSE)
	var/datum/sea_passage/P = new
	P.craft = C
	SET_LAZY_ON(P, frame_ship, S)
	P.draft = TRUE
	P.goals = goals.Copy()
	P.clearance = C ? C.passage_clearance() : S.passage_clearance()
	P.anchor_at_end = anchor
	if (P.replot())
		return P
	qdel(P)
	return null

/// Returns whether a line laid after the line before ends at anchor: as was asked for that one. A channel always does.
/proc/sea_passage_anchors(datum/sea_passage/before)
	return before && !before.channel ? before.anchor_at_end : FALSE

/// Lays a line on the chart through goals, in place of any laid before. Returns TRUE when a way was found; otherwise the line laid before stays.
/datum/craft/proc/chart_lay(list/goals)
	var/datum/sea_passage/P = sea_passage_draft(src, null, goals, sea_passage_anchors(chart_plan || passage))
	if (!P)
		return FALSE
	chart_clear()
	chart_plan = P
	return TRUE

/obj/structure/vehicleparts/axis/ship/proc/chart_lay(list/goals)
	var/datum/sea_passage/P = sea_passage_draft(null, src, goals, sea_passage_anchors(chart_plan || passage))
	if (!P)
		return FALSE
	chart_clear()
	chart_plan = P
	return TRUE

/// Takes the line laid on the chart away.
/datum/craft/proc/chart_clear()
	if (chart_plan)
		qdel(chart_plan)

/obj/structure/vehicleparts/axis/ship/proc/chart_clear()
	if (chart_plan)
		qdel(chart_plan)

/// Plots a passage to T, or through each of a list of turfs, for a built hull or frame ship, steered by H. A leg of voyage plan V ends at a sea edge. Returns the passage, or null when none is found.
/proc/sea_passage_start(datum/craft/C, obj/structure/vehicleparts/axis/ship/S, mob/living/human/H, T, datum/voyage_plan/V = null)
	var/datum/sea_passage/P = new
	P.voyage = V
	P.craft = C
	SET_LAZY_ON(P, frame_ship, S)
	SET_LAZY_ON(P, helmsman, H)
	var/list/through = T
	P.goals = islist(T) ? through.Copy() : list(T)
	if (C && C.body)
		P.clearance = C.passage_clearance()
	else if (S)
		P.clearance = S.passage_clearance()
	if (!P.replot())
		P.craft = null
		P.voyage = null
		SET_LAZY_ON(P, frame_ship, null)
		qdel(P)
		return null
	if (C)
		// The helm points her bow along the line, so she goes ahead.
		C.astern = FALSE
		if (C.passage)
			C.passage.finish(null)
		C.passage = P
	if (S)
		S.reverse = FALSE
		var/obj/structure/vehicleparts/shipwheel/W = S.ship_wheel()
		if (W)
			W.reversed = FALSE
		S.rudder = 0
		if (S.passage)
			S.passage.finish(null)
		S.passage = P
		// The old one took the spot she steers for with it.
		P.aim()
	return P

#undef SEA_PASSAGE_NODES
#undef SEA_PASSAGE_BASIN
#undef SEA_PASSAGE_ARRIVED
#undef SEA_PASSAGE_STUCK
#undef SEA_PASSAGE_REPLANS
#undef SEA_PASSAGE_TACK
#undef SEA_PASSAGE_BACK
#undef SEA_PASSAGE_AHEAD
#undef SEA_PASSAGE_SLANT
#undef SEA_PASSAGE_ON_IT
#undef SEA_PASSAGE_PASSED
#undef SEA_PASSAGE_EASE
#undef SEA_PASSAGE_HELM_LOOK
#undef SEA_PASSAGE_HELM_LEFT
#undef SEA_PASSAGE_STEAM_AGE
#undef SEA_PASSAGE_SHARPEST
#undef SEA_PASSAGE_WAY_OUT
