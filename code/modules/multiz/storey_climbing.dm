// Going from one storey to another, as players see it: up and down stairs and ladders.
//
// On the server whoever climbs is on the other storey at once (loft_board(), loft_leave(), npc_loft_board(), npc_loft_leave()), so
// reach, routes and sight never find them half way. What players see takes its time. A /datum/storey_climb says where along the
// way the body is at each moment: over the stairs it rises with the steps, and on a ladder it goes straight up and then steps off.
// Both views go by it. The flat map slides the body and its player's camera (storey_climb_slide()); the tilted view raises them
// too (free_view/rising.dm).
//
// At one moment, turn, the body passes from the look of the storey it leaves to that of the one it reaches: its layer and who can see it.
// It fades out before that and in after it. In a tilted view that shows both storeys it just goes on.
//
// A climb that no player is near enough to see has none of this: it is over at once.

#define STOREY_CLIMB_FADE 2.5 // deciseconds a body takes to fade out, and again to fade in
#define STOREY_CLIMB_HANG 12 // pixels that a flat map moves somebody up or down a ladder before they are out of sight,
#define STOREY_CLIMB_LAND 7 // and after that
#define STOREY_CLIMB_TAG "storey climb" // the name of the animation that does it
#define STOREY_CLIMB_STEP_OFF 0.25 // the share of a ladder's time that the step onto it or off it takes

/datum/storey_climb
	var/started = 0 // world.time when it began
	var/time = 0 // how long it takes, in deciseconds
	var/turn = 0 // how long after its start the body passes to the storey it reaches
	var/from_storey = 0
	var/to_storey = 0
	var/turf/start = null
	var/leader = null // the ref of who pulls the body along, if it does not climb itself
	var/rungs = FALSE // TRUE on a ladder
	var/stairs_first = FALSE // TRUE when it begins on the stairs, FALSE when it ends there
	var/way = 0 // the way the stairs climb
	var/fades_out = TRUE // whether anybody loses sight of the body on the way,
	var/fades_in = TRUE // and whether anybody first sees it then
	var/through = FALSE // whether the body passes through the floor of the very tile it is on
	var/rise = 0 // pixels in a tilted view from the foot of the stairs to their top; less than 0 for a way down
	var/stood = 0 // how far up the middle of the stairs is
	var/passes = null // when it passes the edge between the two, if that is not when it turns
	var/hung = 0 // pixels that a flat map shows the body higher at the start than where it stands
	var/appears = FALSE // TRUE when it leads to another level, where nobody has seen the body until now
	var/list/faded = null // the refs of whatever has been faded by it (storey_climb_fade_run()),
	var/list/faded_before = null // and by the climb it goes on from, if it does
	/// list(list(deciseconds from the start, pixels east, north and up from where it ends), ...), straight on from each to the next.
	var/list/path = null

/// The climb this is drawn in, or was drawn in last.
/atom/movable/var/tmp/datum/storey_climb/storey_climb = null
/// TRUE while this body still has the layer and the sight of the storey it left.
/mob/living/var/tmp/storey_climb_due = FALSE

/// Returns the climb this is drawn in now, or null.
/atom/movable/proc/storey_climb_now()
	return storey_climb && world.time < storey_climb.started + storey_climb.time ? storey_climb : null

/// Returns how much longer this is drawn climbing, in deciseconds.
/atom/movable/proc/storey_climb_left()
	return storey_climb ? max(0, storey_climb.started + storey_climb.time - world.time) : 0

/// Returns a climb by stairs S for M, who stands at one end of them and is bound for turf dest at the other, or null when no player is near enough to see it. up: from the storey the stairs start on to the one they lead to.
/proc/storey_climb_by(mob/living/M, obj/structure/loft_stairs/S, turf/dest, up, pace = 0)
	var/turf/from = get_turf(M)
	if (!S || !from || !dest || from.z != dest.z || get_dist(from, dest) > 1 || !storey_climb_watched(from))
		return null
	. = new /datum/storey_climb(S, from, dest, up, pace)

/// Returns whether a player is near enough to T to see somebody climb there.
/proc/storey_climb_watched(turf/T)
	for (var/client/C in clients)
		for (var/atom/viewer in list(C.mob, C.eye))
			var/turf/there = get_turf(viewer)
			if (there && there.z == T.z && get_dist(T, there) <= BODY_MOTION_WATCH_RANGE)
				return TRUE
	return FALSE

/datum/storey_climb/New(obj/structure/loft_stairs/S, turf/from, turf/dest, up, pace = 0)
	..()
	if (!S)
		return
	start = from
	stairs_first = up
	from_storey = up ? S.from_storey : S.storey
	to_storey = up ? S.storey : S.from_storey
	rise = (S.storey - S.from_storey) * TILT_STOREY
	way = tilt_way(S.dir)
	var/steps = tilt_steps_climbed(S)
	rungs = !steps || from == dest
	through = from == dest || rise < 0
	stood = steps && rise > 0 ? rise / 2 : 0
	time = max((rungs ? STOREY_LADDER_TIME : STOREY_STAIRS_TIME) * max(1, abs(S.storey - S.from_storey)), pace)

/// Lays the way out for a body that starts dx, dy pixels from where it ends, and begins it now.
/datum/storey_climb/proc/begin(dx, dy)
	started = world.time
	var/share // of the time, that the first part of the way takes
	var/up // how high the body starts, as against where it ends
	var/over // which part of the way is on the level: 1 or 2
	if (rungs)
		share = dx || dy ? STOREY_CLIMB_STEP_OFF : 0
		if (stairs_first)
			up = stood - rise
			over = 2
			path = list(list(0, dx, dy, up), list(time * (1 - share), dx, dy, 0), list(time, 0, 0, 0))
		else
			up = rise - stood
			over = 1
			path = list(list(0, dx, dy, up), list(time * share, 0, 0, up), list(time, 0, 0, 0))
	else
		// The stairs end half a tile from the middle of their own.
		var/far = max(abs(dx), abs(dy), 17)
		share = clamp(1 - 16 / far, 0.2, 0.8)
		if (stairs_first)
			up = (stood ? on_steps(dx, dy) : 0) - rise
			over = 2
		else
			up = rise - stood
			over = 1
		path = list(list(0, dx, dy, up), list(time * share, dx * (1 - share), dy * (1 - share), over == 1 ? up : 0), list(time, 0, 0, 0))
	// It passes where the stairs meet the upper floor, or half way through a hole in a floor.
	var/list/bend = path[2]
	turn = bend[1]
	if (through)
		var/head = rise > 0 == stairs_first ? 0.6 : 0.4
		turn = over == 1 ? turn + (time - turn) * head : turn * head
		if (turn > bend[1])
			path.Insert(3, list(list(turn) + at(turn)))
		else
			path.Insert(2, list(list(turn) + at(turn)))
	// With no step onto the ladder or off it, two of them are the same moment.
	for (var/k = path.len, k > 1, k--)
		if (path[k][1] == path[k - 1][1])
			path.Cut(k, k + 1)

/// Returns how high up the steps somebody is who has dx, dy pixels to go to the tile at their top.
/datum/storey_climb/proc/on_steps(dx, dy)
	return rise * clamp(1.5 - max(abs(dx), abs(dy)) / 32, 0, 1)

/// Has the body first end the step it is still drawn in, which takes wait deciseconds more, from dx, dy pixels off where this climb begins.
/datum/storey_climb/proc/lead(dx, dy, wait)
	var/list/first = path[1]
	for (var/list/point as anything in path)
		point[1] += wait
	dx += first[2]
	dy += first[3]
	path.Insert(1, list(list(0, dx, dy, stairs_first && stood ? on_steps(dx, dy) - rise : first[4])))
	turn += wait
	time += wait
	if (!isnull(passes))
		passes += wait

/// Returns how far the body is from where it ends in later deciseconds, as list(pixels east, north, up).
/datum/storey_climb/proc/at(later = 0)
	var/when = world.time - started + later
	var/list/last = path[1]
	for (var/k = 2 to path.len)
		var/list/next = path[k]
		if (when < next[1])
			var/part = max(0, (when - last[1]) / (next[1] - last[1]))
			return list(last[2] + (next[2] - last[2]) * part, last[3] + (next[3] - last[3]) * part, last[4] + (next[4] - last[4]) * part)
		last = next
	return list(0, 0, 0)

/// Returns the times between the moments still to come at which the way bends, as free_view/order.dm takes them (leg_each()). settle: with one more tick after the turn, the edge and the end, for what changes there at once.
/datum/storey_climb/proc/steps_left(settle = FALSE)
	var/gone = world.time - started
	var/list/moments = list()
	for (var/list/point as anything in path)
		if (point[1] <= gone)
			continue
		moments += point[1] - gone
		if (settle && (point[1] == turn || point[1] == time || point[1] == passes))
			moments += point[1] - gone + world.tick_lag
	return free_view_steps(moments)

/// Returns what is left of the way up or down in later deciseconds, from 1 to 0.
/datum/storey_climb/proc/height_left(later = 0)
	var/list/first = path[1]
	if (!first[4])
		return 0
	var/list/now = at(later)
	return now[3] / first[4]

/// Returns how much higher the eyes of whoever climbs are than where they end, in later deciseconds.
/datum/storey_climb/proc/view_left(later = 0)
	return (max(0, from_storey) - max(0, to_storey)) * TILT_STOREY * height_left(later)

/// Returns the storey the body is on now, for the server.
/datum/storey_climb/proc/stands_on()
	return to_storey

/// Returns the storey a player on it is shown in a tilted view.
/datum/storey_climb/proc/seen_from()
	return stands_on()

/// Returns how opaque the body is and how far a flat map shows it up or down, as list(list(deciseconds from the start, share of its own opacity, pixels up), ...). out, in_: only one of the two, when it is not seen before or after.
/datum/storey_climb/proc/fade_keys(out = TRUE, in_ = TRUE)
	var/sign = to_storey > from_storey ? 1 : -1
	var/before = max(0, turn - STOREY_CLIMB_FADE)
	. = list(list(0, out ? 1 : 0, hung))
	if (out && before)
		. += list(list(before, 1, hung + (sign * STOREY_CLIMB_HANG - hung) * before / turn))
	. += list(list(turn, 0, sign * STOREY_CLIMB_HANG), list(turn + world.tick_lag, 0, -sign * STOREY_CLIMB_LAND))
	if (in_)
		. += list(list(min(time, turn + STOREY_CLIMB_FADE), 1, 0))
	else
		. += list(list(time, 0, 0), list(time + world.tick_lag, 1, 0))

/// Returns how much more than on its own tile a picture of the body is brought forward in a tilted view, as list(before it passes the edge, after that, the deciseconds from the start when it does). rows: how many rows nearer the viewer the tile is where it begins than the one it is on. east, north: how many rows nearer the tiles there are.
/datum/storey_climb/proc/order_ends(rows, east, north)
	var/low = (min(from_storey, to_storey) - to_storey) * TILT_LEVEL
	var/high = (max(from_storey, to_storey) - to_storey) * TILT_LEVEL
	var/on_stairs = low + (stairs_first ? rows * TILT_ROW : 0)
	var/on_floor = high + max(0, rows) * TILT_ROW
	return stairs_first ? list(on_stairs, on_floor, turn) : list(on_floor, on_stairs, turn)

/// Returns how much further back a picture of the body is drawn, when deciseconds after the start, for the storey it is still under or over.
/datum/storey_climb/proc/order_storey(when)
	return when > turn + 0.01 ? 0 : (from_storey - to_storey) * TILT_LEVEL

/// Returns the name of what the limbs do on it (limb_climbs.dm).
/datum/storey_climb/proc/limbs_do()
	return rungs ? "rungs" : to_storey > from_storey ? "steps up" : "steps down"

/// Returns the way somebody on it looks.
/datum/storey_climb/proc/faces()
	if (rungs)
		return through && way == SOUTH ? NORTH : way // at a ladder on a wall their back is to us
	return stairs_first ? way : turn(way, 180)

/// Returns whether the body is anywhere off the middle of its tile on the way.
/datum/storey_climb/proc/leaves_tile()
	for (var/list/point as anything in path)
		if (point[2] || point[3])
			return TRUE
	return FALSE

/// Draws load coming along behind leader, whose climb this is and who pulls it. It has just been put where they are, from tile was_at, where it was seen by those who see invisibility was_seen.
/datum/storey_climb/proc/bring(atom/movable/load, turf/was_at, was_seen, mob/leader)
	if (!was_at || (was_at == load.loc && from_storey == to_storey) || was_at.z != load.z || get_dist(was_at, load) > 2)
		return
	var/datum/storey_climb/C = new
	C.time = time
	C.from_storey = from_storey
	C.to_storey = to_storey
	C.start = was_at
	C.leader = leader ? "\ref[leader]" : null
	C.rungs = rungs
	C.stairs_first = stairs_first
	C.way = way
	C.through = through
	C.rise = rise
	C.stood = stood
	var/dx = (was_at.x - load.x) * world.icon_size
	var/dy = (was_at.y - load.y) * world.icon_size
	if (isliving(load))
		var/mob/living/M = load
		M.invisibility = was_seen
		M.storey_climb_start(C, dx, dy, TRUE)
		return
	load.storey_climb = C
	C.begin(dx, dy)
	if (C.leaves_tile())
		storey_climb_slide_thing(load, C, load.animate_movement != NO_STEPS && get_dist(was_at, load) == 1)
	storey_climb_fade_run(load, C)

// The client draws a step of a thing to the next tile by itself, beside the climb. NO_STEPS would reach it a tick late, so that is made
// to last one tick, in which storey_climb_slide_thing() takes it back.
/// Has the client draw the step that load is about to make, pulled along on a climb, within a tick.
/proc/storey_climb_glide(atom/movable/load)
	load.craft_glide_drop()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(storey_climb_glided), load, load.glide_size), world.tick_lag * 2)
	load.glide_size = world.icon_size

/// Gives load back the pace was that its steps were drawn at, unless something else has set another.
/proc/storey_climb_glided(atom/movable/load, was)
	if (!QDELETED(load) && load.glide_size == world.icon_size)
		load.glide_size = was

/// Draws figure (loft_storeys.dm), which the room below sees of somebody overhead, once they are off the stairs: until then the room sees themselves.
/datum/storey_climb/proc/show_tread(obj/effect/loft_tread/figure)
	var/full = figure.figure_alpha()
	var/list/first = path[1]
	var/list/off = at(turn)
	figure.pixel_x = figure.base_x + first[2]
	figure.pixel_y = figure.base_y + first[3]
	figure.alpha = 0
	animate(figure, pixel_x = figure.base_x + off[1], pixel_y = figure.base_y + off[2], alpha = 0, time = turn)
	animate(pixel_x = figure.base_x, pixel_y = figure.base_y, alpha = full, time = time - turn)

// ---- Whoever climbs ----

/// Draws this body, which has just been put where climb C ends, on its way there from dx, dy pixels off. led: it is pulled along, and does not climb itself.
/mob/living/proc/storey_climb_start(datum/storey_climb/C, dx, dy, led = FALSE)
	storey_climb = C
	C.begin(dx, dy)
	var/list/step = step_slide_take()
	if (step)
		C.lead(step[1], step[2], step[3])
	if (!led)
		set_dir(C.faces())
		storey_climb_limbs(C)
	storey_climb_slide(C)
	if (C.appears)
		// A client is not told what moves a thing in the tick it first sees it, so there it all begins a tick later, out of nothing.
		var/full = 255
		if (limb_rig)
			full = limb_rig.alpha
			limb_rig.alpha = 0
		addtimer(CALLBACK(src, PROC_REF(storey_climb_appears), C, limb_rig, full), world.tick_lag)
	else
		storey_climb_fade(C)
	if (loft_tread)
		C.show_tread(loft_tread)
	if (C.from_storey != C.to_storey)
		storey_climb_due = TRUE
		if (C.turn)
			addtimer(CALLBACK(src, PROC_REF(storey_climb_turned), C), C.turn)
		else
			storey_climb_settle()
	if (client)
		client.move_delay = max(client.move_delay, world.time + C.time)

/// Draws the rest of climb C of this body for whoever sees it for the first time in it. hidden: the limbs that were kept out of sight until now, full: how opaque they were.
/mob/living/proc/storey_climb_appears(datum/storey_climb/C, atom/movable/hidden, full)
	if (!QDELETED(hidden))
		hidden.alpha = full
	if (QDELETED(src) || storey_climb != C)
		return
	for (var/client/viewer in clients)
		if (viewer != client && viewer.view_turned() && viewer.mob && viewer.mob.z == z && get_dist(viewer.mob, src) <= BODY_MOTION_WATCH_RANGE)
			creature_depth_update() // it has no picture there yet
			break
	storey_climb_limbs(C)
	if (C.leaves_tile() && world.time >= craft_drawn_until)
		storey_climb_slide_thing(src, C)
	storey_climb_fade(C)

/// Ends the slide this body's last step is drawn in, for something else that goes on from there. Returns list(pixels east, north off its place now, deciseconds that were left), or null when it is in none.
/mob/living/proc/step_slide_take()
	return null

/mob/living/human/step_slide_take()
	var/left = 0
	var/x
	var/y
	if (client)
		if (isnum(human_subtile_smooth_start) && human_subtile_smooth_time > 0)
			left = human_subtile_smooth_time - slide_elapsed(human_subtile_smooth_start, human_subtile_smooth_start_tod)
			x = human_subtile_smooth_from_x * left / human_subtile_smooth_time
			y = human_subtile_smooth_from_y * left / human_subtile_smooth_time
		human_subtile_smooth_time = 0
	else
		if (isnum(human_tile_slide_start) && human_tile_slide_time > 0)
			left = human_tile_slide_time - slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod)
			x = -human_tile_slide_dx * left / human_tile_slide_time
			y = -human_tile_slide_dy * left / human_tile_slide_time
		human_tile_slide_time = 0
		human_tile_slide_pending_time = 0
	if (left <= 0 || (!x && !y))
		return null
	pixel_w = 0
	pixel_z = 0
	return list(x, y, left)

/mob/living/simple_animal/step_slide_take()
	var/left = 0
	if (isnum(npc_smooth_start) && npc_smooth_time > 0)
		left = npc_smooth_time - slide_elapsed(npc_smooth_start, npc_smooth_start_tod)
	var/part = left > 0 ? left / npc_smooth_time : 0
	npc_smooth_time = 0
	npc_smooth_pending_time = 0
	if (!part || (!npc_smooth_from_x && !npc_smooth_from_y))
		return null
	pixel_w = 0
	pixel_z = 0
	return list(npc_smooth_from_x * part, npc_smooth_from_y * part, left)

/// The body passes to the storey it climbs to, if it is still at that climb.
/mob/living/proc/storey_climb_turned(datum/storey_climb/C)
	if (storey_climb == C)
		storey_climb_settle()

/// Gives this body the layer and the sight of the storey it is on, if a climb held them back.
/mob/living/proc/storey_climb_settle()
	storey_climb_due = FALSE

/mob/living/human/storey_climb_settle()
	if (!storey_climb_due)
		return
	..()
	if (loft_floor)
		loft_hide_from_below()
	else if (creature_depth_true_layer(src) == LOFT_WALKER_LAYER)
		loft_ground_look()
	else
		invisibility = initial(invisibility)
	storey_sight_arrived(src) // until now it was drawn as one on the storey it left

/mob/living/simple_animal/storey_climb_settle()
	if (!storey_climb_due)
		return
	..()
	if (loft_floor)
		npc_loft_hide()
	else
		npc_loft_ground_look()
	storey_sight_arrived(src)

/// Ends the climb this body is drawn in: it is moved some other way now.
/mob/living/proc/storey_climb_end()
	storey_climb_settle()
	storey_climb = null

/// Moves the limbs of this body as it climbs.
/mob/living/proc/storey_climb_limbs(datum/storey_climb/C)
	return

/// Slides the body, and the camera of its player, over the map by climb C.
/mob/living/proc/storey_climb_slide(datum/storey_climb/C)
	var/list/first = C.path[1]
	if (!C.leaves_tile())
		return
	// In a craft's swing it is drawn as a step on her deck is.
	if (world.time < craft_drawn_until)
		step_lag_drawn(first[2], first[3], C.time)
		return
	var/turned = core_hooks().maps_turned()
	if (turned)
		pixel_w = 0
		pixel_z = 0
	var/client/seen = client
	var/mob/living/human/H = src
	if (seen && (turned ? seen.eye != src || core_hooks().camera_shaken(src) : (istype(H) && H.looking) || seen.pixel_x || seen.pixel_y))
		seen = null
	storey_climb_slide_thing(src, C)
	if (!seen)
		return
	var/last = 0
	for (var/list/point as anything in C.path)
		var/list/lag = turned ? step_lag_screen(point[2], point[3], seen.dir) : point.Copy(2, 4)
		if (point == first)
			if (turned)
				seen.pixel_w = lag[1]
				seen.pixel_z = lag[2]
			else
				seen.pixel_x = lag[1]
				seen.pixel_y = lag[2]
			continue
		if (turned)
			if (!last)
				animate(seen, pixel_w = lag[1], pixel_z = lag[2], time = point[1])
			else
				animate(pixel_w = lag[1], pixel_z = lag[2], time = point[1] - last)
		else if (!last)
			animate(seen, pixel_x = lag[1], pixel_y = lag[2], time = point[1])
		else
			animate(pixel_x = lag[1], pixel_y = lag[2], time = point[1] - last)
		last = point[1]

/// Slides A over the map by climb C, from where it has got to now. steps: the client draws the step there itself as well, in this tick (storey_climb_glide()).
/proc/storey_climb_slide_thing(atom/movable/A, datum/storey_climb/C, steps = FALSE)
	var/rest_x = A.pixel_x // the place it settles in: animate() leaves its end here at once
	var/rest_y = A.pixel_y
	var/list/now = C.at()
	var/list/first = C.path[1]
	A.pixel_x = rest_x + now[1] - (steps ? first[2] : 0)
	A.pixel_y = rest_y + now[2] - (steps ? first[3] : 0)
	var/begun = world.time - C.started
	var/last = begun
	if (steps)
		now = C.at(world.tick_lag)
		animate(A, pixel_x = rest_x + now[1], pixel_y = rest_y + now[2], time = world.tick_lag)
		last += world.tick_lag
	for (var/list/point as anything in C.path)
		if (point[1] <= last)
			continue
		if (last == begun)
			animate(A, pixel_x = rest_x + point[2], pixel_y = rest_y + point[3], time = point[1] - last)
		else
			animate(pixel_x = rest_x + point[2], pixel_y = rest_y + point[3], time = point[1] - last)
		last = point[1]

/// Fades the body out as it leaves its storey and in on the other, for players who see the flat map.
/mob/living/proc/storey_climb_fade(datum/storey_climb/C)
	if (creature_depth_hidden)
		for (var/key in creature_depth_images)
			storey_climb_fade_run(creature_depth_images[key], C, TRUE, TRUE, C.rungs)
		return
	storey_climb_fade_run(limb_rig || src, C, TRUE, TRUE, C.rungs)

/// Fades thing (a body, its limbs or a picture of it) as climb C does, beside whatever else moves it, in place of what an earlier climb did with it. out, in_: only one of the two, when the thing is not seen before or after. hangs: it goes a little up or down as well. Its own opacity is never changed on the server, only what is drawn.
/proc/storey_climb_fade_run(thing, datum/storey_climb/C, out = TRUE, in_ = TRUE, hangs = FALSE)
	var/list/keys = C.fade_keys(out, in_)
	if (!keys)
		return
	var/full = thing:alpha
	var/rest = hangs ? thing:pixel_z : 0
	var/gone = world.time - C.started
	var/next = 2
	while (next <= keys.len && keys[next][1] <= gone)
		next++
	if (next > keys.len)
		return
	var/list/last = keys[next - 1]
	var/list/key = keys[next]
	var/part = clamp((gone - last[1]) / max(key[1] - last[1], 0.01), 0, 1)
	var/seen = last[2] + (key[2] - last[2]) * part
	var/up = hangs ? last[3] + (key[3] - last[3]) * part : 0
	// Where it begins, if that is not as the thing is at rest. The client plays none of the steps after the first when this is done the
	// other way: a step of no time on a thing that no climb has faded, or a start set on one that is still in an earlier climb's fade.
	// It can lose the later ones as well unless that fade is ended first.
	var/list/steps = keys.Copy(next)
	var/faded = C.faded_before && ("\ref[thing]" in C.faded_before)
	if (faded)
		animate(thing, flags = ANIMATION_END_NOW, tag = STOREY_CLIMB_TAG)
	if (seen != 1 || up)
		if (faded)
			steps.Insert(1, list(list(gone, seen, up)))
		else
			thing:alpha = full * seen
			if (hangs)
				thing:pixel_z = rest + up
	LAZYADD(C.faded, "\ref[thing]")
	var/begun = FALSE
	var/when = gone
	for (var/list/step as anything in steps)
		var/time = step[1] - when
		if (begun && hangs)
			animate(alpha = full * step[2], pixel_z = rest + step[3], time = time)
		else if (begun)
			animate(alpha = full * step[2], time = time)
		else if (hangs)
			animate(thing, alpha = full * step[2], pixel_z = rest + step[3], time = time, flags = ANIMATION_PARALLEL, tag = STOREY_CLIMB_TAG)
		else
			animate(thing, alpha = full * step[2], time = time, flags = ANIMATION_PARALLEL, tag = STOREY_CLIMB_TAG)
		begun = TRUE
		when = step[1]

#undef STOREY_CLIMB_FADE
#undef STOREY_CLIMB_HANG
#undef STOREY_CLIMB_LAND
#undef STOREY_CLIMB_TAG
#undef STOREY_CLIMB_STEP_OFF
