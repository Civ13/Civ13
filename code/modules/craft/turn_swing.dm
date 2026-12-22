// ============================================================
// Turning swings (docs/craft-core.md "Turning swings")
// ------------------------------------------------------------
// A vehicle of frames or a built hull turns on the server in one go: every
// part is set down on its new tile, already facing the new way. Clients are
// shown that turn as the whole body swinging round a point, the way a wide
// rail curve swings a train's cars round (train_arcs.dm): each part is drawn
// where it stood, turned back to the way it faced, and carried round the
// turn's pivot on the arc to where it now is, turning as it goes. Riders and
// the views of riders follow the same arc without being tipped over.
//
// A one-object boat with a top-down hull turns in place the same way.
//
// Appearance only: the server has already finished the turn, and nothing
// here moves anything or owns a timer.
// ============================================================

// The last swing shown: list(pivot x, pivot y, angle, things swung, things
// drawn turning, tenths of a second). For the probes; nothing reads it in play.
var/global/list/turn_swing_last = null
// Set to a list by a probe: each thing swung = list(drawn x, drawn y in pixels, degrees its picture is turned clockwise) as its swing starts. Null in play.
var/global/list/turn_swing_starts = null
// Set to a list by a probe: each thing kept upright on a turned view = degrees its picture was turned back as its swing started. Null in play.
var/global/list/turn_swing_uprights = null

// Degrees of the turn between two keyframes of the arc. A quarter turn is
// three straight pieces, close enough to the circle at a vehicle's size.
#define TURN_SWING_STEP 30
#define TURN_SWING_FINE_STEP 15

/mob
	var/tmp/craft_drawn_until = 0 // world.time a craft's turn or slide draws this body (and its camera) moving with her: its own step drawing runs alongside till then.

/// Notes that a craft draws M (a mob, and its camera) swinging or sliding with her for time.
/proc/craft_drawing_mob(atom/M, time)
	if (ismob(M))
		var/mob/rider = M
		rider.craft_drawn_until = max(rider.craft_drawn_until, world.time + time)

/// The animate() flags for this body's own step drawing: while a craft draws it swinging round with her a step's animation would cut that swing off and the body would jump to where the turn left it, so the step runs alongside.
/mob/proc/own_step_animate_flags()
	return world.time < craft_drawn_until ? ANIMATION_PARALLEL : 0

/// Draws a step's slide where pixel_w and pixel_z cannot: the body starts lag_x, lag_y pixels (east, north on the map) off its place and
/// slides onto it over time. Those two run across the screen, so in a view turned from north the slide came in from the side, and in a
/// craft's swing it ran along the deck as she will lie, not as she is drawn (both filmed 2026-12-21). Its own camera slides with it.
/// Returns FALSE, having drawn nothing, when neither applies: the caller then slides it by pixel_w and pixel_z.
/mob/proc/step_lag_drawn(lag_x, lag_y, time)
	var/list/drawn = null
	if (world.time < craft_drawn_until)
		drawn = turn_swing_walked(lag_x, lag_y, time)
		if (!drawn)
			return FALSE
	else if (length(sun_shadow_turned_clients)) // someone's map is turned (1713/sun_shadows.dm)
		drawn = list(lag_x, lag_y)
		var/rest_x = pixel_x // the place it settles in: animate() leaves its end here at once
		var/rest_y = pixel_y
		pixel_w = 0
		pixel_z = 0
		pixel_x = rest_x + lag_x
		pixel_y = rest_y + lag_y
		animate(src, pixel_x = rest_x, pixel_y = rest_y, time = time)
	else
		return FALSE
	var/client/C = client
	if (C && C.eye == src && !shakecamera)
		if (world.time >= craft_drawn_until) // in a swing turn_swing_walked() has set it
			step_lag_camera_from(C, drawn)
		animate(C, pixel_w = 0, pixel_z = 0, time = time, flags = own_step_animate_flags())
	return TRUE

/// Puts camera C, following this body, as far off its place as the body is drawn: drawn, list(x, y) pixels on the map.
/mob/proc/step_lag_camera_from(client/C, list/drawn)
	var/list/at = step_lag_screen(drawn[1], drawn[2], C.dir)
	C.pixel_w = at[1]
	C.pixel_z = at[2]

/// Returns a map offset of x, y pixels as list(right, up) on a screen whose top is client_dir.
/proc/step_lag_screen(x, y, client_dir)
	if (!client_dir || client_dir == NORTH)
		return list(x, y)
	var/a = dir2angle(client_dir)
	return list(round(x * cos(a) - y * sin(a), 0.01), round(x * sin(a) + y * cos(a), 0.01))

// Tenths of a second a turn of a body this many tiles across is shown swinging round. The
// far corners of a big body travel further, so it swings a little longer.
/// Returns how long a turn swing takes for a hull of the given span.
/proc/turn_swing_time(span)
	return clamp(4 + round(span / 2), 5, 10)

// The rigid turn that carried each thing in was_at (thing = the tile it left)
// to the tile it stands on now: list(pivot x, pivot y, angle), the pivot in
// tiles and the angle in degrees anticlockwise. angle, when given, is the only
// turn tried; else a quarter turn either way and a half turn are. A thing that
// did not move with the body (one that was not carried round) does not count
// against it. Returns null if fewer than half of them moved together.
/// Finds the turn angle at which the movers in was_at fit best, or null when none fits.
/proc/turn_swing_fit(list/was_at, angle = null)
	if (!was_at || !was_at.len)
		return null
	var/list/tries = isnull(angle) ? list(90, -90, 180) : list(angle)
	var/list/best = null
	var/best_votes = 0
	var/counted = 0
	for (var/a in tries)
		var/c = cos(a)
		var/s = sin(a)
		var/det = 2 - 2 * c
		if (det < 0.01)
			continue
		var/list/votes = list()
		counted = 0
		for (var/atom/movable/M in was_at)
			var/turf/from = was_at[M]
			if (QDELETED(M) || !istype(from) || !isturf(M.loc) || M.z != from.z)
				continue
			counted++
			// The pivot p this pair alone gives: n - p = R(o - p), so
			// p = (I - R)^-1 (n - R o).
			var/qx = M.x - (c * from.x - s * from.y)
			var/qy = M.y - (s * from.x + c * from.y)
			var/px = ((1 - c) * qx - s * qy) / det
			var/py = (s * qx + (1 - c) * qy) / det
			var/key = "[round(px * 2 + 0.5)],[round(py * 2 + 0.5)]"
			var/list/v = votes[key]
			if (!v)
				votes[key] = list(px, py, 1)
			else
				v[3]++
		for (var/key in votes)
			var/list/v = votes[key]
			if (v[3] > best_votes)
				best_votes = v[3]
				best = list(v[1], v[2], a)
	if (!best || best_votes * 2 < counted)
		return null
	return best

// TRUE when M stood on from before a turn of angle about (px, py) and now
// stands where that turn takes it.
/// Returns TRUE when M, turning around px, py by angle from turf from, is carried along.
/proc/turn_swing_carried(atom/movable/M, turf/from, px, py, angle)
	if (!M || !istype(from) || !isturf(M.loc) || M.z != from.z)
		return FALSE
	var/c = cos(angle)
	var/s = sin(angle)
	var/nx = px + c * (from.x - px) - s * (from.y - py)
	var/ny = py + s * (from.x - px) + c * (from.y - py)
	return abs(nx - M.x) < 0.1 && abs(ny - M.y) < 0.1

// Draws M, which a turn of angle about (px, py) has just carried, back where
// it stood and swings it round the arc to where it is now over time. With
// turned set, the thing turned with the body and its sprite is seen from
// above, so it is drawn turned back to its old facing and turns as it goes.
// A player who is that mob sees the view swing round with it. span is the
// body's size in tiles: a big body's arc is cut finer, so its far corners
// keep to the circle.
/// Animates M swinging around px, py by angle over time.
/proc/turn_swing(atom/movable/M, px, py, angle, time, turned = FALSE, span = 0, drawn = FALSE, spin = null, cover = FALSE)
	if (!M || !angle || time <= 0)
		return
	var/steps = turn_swing_steps(angle, span)
	var/rx = M.x - px
	var/ry = M.y - py
	// From where it is drawn (its offset and the lean it is drawn with), the pivot given the same way.
	if (drawn)
		rx = (M.x * world.icon_size + M.step_x + M.pixel_x) / world.icon_size - px
		ry = (M.y * world.icon_size + M.step_y + M.pixel_y) / world.icon_size - py
	var/rest_x = M.pixel_x
	var/rest_y = M.pixel_y
	var/matrix/rest_t = turned ? matrix(M.transform) : null
	craft_drawing_mob(M, time)
	for (var/k = 0, k <= steps, k++)
		var/list/at = turn_swing_offset(rx, ry, -angle * (steps - k) / steps)
		var/to_x = rest_x + round(at[1] * world.icon_size, 1)
		var/to_y = rest_y + round(at[2] * world.icon_size, 1)
		var/matrix/T = null
		if (turned)
			T = matrix(rest_t)
			// A touch larger while it swings: a turn animates the matrix entries straight, which shrinks it between the ends and opens seams between floors.
			T.Scale(VEHICLE_TILT_SEAM_SCALE)
			// Turn() is clockwise; the arc's angles are anticlockwise. spin, when given, is how far its own picture turns.
			var/own = (isnull(spin) ? angle : spin) * (steps - k) / steps
			T.Turn(own)
			// A floor whose picture turns less than the arc carries it is drawn larger by the difference, so its neighbours still meet it.
			if (cover)
				var/off = angle * (steps - k) / steps - own
				T.Scale(abs(cos(off)) + abs(sin(off)))
		if (k == 0)
			M.pixel_x = to_x
			M.pixel_y = to_y
			if (T)
				M.transform = T
			if (turn_swing_starts)
				var/matrix/S = M.transform
				turn_swing_starts[M] = list(M.x * world.icon_size + M.step_x + M.pixel_x, M.y * world.icon_size + M.step_y + M.pixel_y, S ? arctan(S.a, S.b) : 0)
			continue
		var/list/piece = turn_swing_piece(k, steps, time)
		if (k == 1)
			if (T)
				animate(M, pixel_x = to_x, pixel_y = to_y, transform = T, time = piece[1], easing = piece[2])
			else
				animate(M, pixel_x = to_x, pixel_y = to_y, time = piece[1], easing = piece[2])
		else if (T)
			animate(pixel_x = to_x, pixel_y = to_y, transform = T, time = piece[1], easing = piece[2])
		else
			animate(pixel_x = to_x, pixel_y = to_y, time = piece[1], easing = piece[2])
	// It settles to its own size once the swing is done.
	if (rest_t)
		animate(transform = rest_t, time = 1)
	// A boat's hull hangs from her floors, but comes round with her (ships/hull_shape.dm).
	if (cover && !isnull(spin) && length(M.vis_contents))
		hull_shape_swing(M, angle, time, steps, rest_t)
	if (!ismob(M))
		return
	var/mob/rider = M
	// Kept so a step he takes mid-swing redraws his arc from where he now stands (mob/proc/turn_swing_walked()).
	if (!turned)
		rider.turn_swing_arc = list(world.time, time, steps, rest_x, rest_y, rx, ry, angle, M.x * world.icon_size + M.step_x, M.y * world.icon_size + M.step_y, turn_swing_deck_place(M))
	var/client/C = rider.client
	if (!C || C.eye != rider)
		return
	// Kept so the camera can be put back on its arc if the client drops the animation (client/proc/turn_swing_camera_resync()).
	C.turn_swing_camera = list(world.time, time, steps, C.pixel_x, C.pixel_y, rx, ry, angle)
	// A view turned with her carries the camera's swing on the map itself (naval/sea_view.dm, sea_view_swing()), so no tile
	// the rider crosses mid-swing can make the client drop it; any other view swings the camera now.
	if (!turn_swing_view_rider(rider) && !(C.free_view && C.free_view.follow && C.free_view.aboard))
		C.turn_swing_camera_animate()

/// Swings the camera round its rider's arc from the start, as kept in turn_swing_camera.
/client/proc/turn_swing_camera_animate()
	var/list/S = turn_swing_camera
	if (!S)
		return
	var/steps = S[3]
	for (var/k = 0, k <= steps, k++)
		var/list/at = turn_swing_offset(S[6], S[7], -S[8] * (steps - k) / steps)
		var/to_x = S[4] + round(at[1] * world.icon_size, 1)
		var/to_y = S[5] + round(at[2] * world.icon_size, 1)
		if (k == 0)
			pixel_x = to_x
			pixel_y = to_y
			continue
		var/list/piece = turn_swing_piece(k, steps, S[2])
		if (k == 1)
			animate(src, pixel_x = to_x, pixel_y = to_y, time = piece[1], easing = piece[2])
		else
			animate(pixel_x = to_x, pixel_y = to_y, time = piece[1], easing = piece[2])

/client/var/tmp/list/turn_swing_camera = null // The camera's swing round with its rider: list(start, time, steps, rest x, rest y, rx, ry, angle).

/// Returns how far an animation step with easing has got at f (0 to 1) of its time.
/proc/turn_swing_eased(f, easing)
	if (easing == (SINE_EASING | EASE_IN))
		return 1 - cos(f * 90)
	if (easing == (SINE_EASING | EASE_OUT))
		return sin(f * 90)
	if (easing == SINE_EASING)
		return (1 - cos(f * 180)) / 2
	return f

/// Puts the camera back where its swing round with its rider has got to and swings it on from there.
/// Dream Seeker drops a client offset animation when the eye is moved to another tile, so a rider carried across a
/// tile line in the middle of her quarter turn saw the camera jump to its end while she still swung: she slid off
/// across the screen and back over the rest of the swing (about 140 px).
/// Dream Seeker keeps an offset set on the tick the eye changes tile but drops an animation sent with it, so the
/// camera is put in place now and swung on from the next tick (turn_swing_camera_swing_on()).
/client/proc/turn_swing_camera_resync()
	if (!turn_swing_camera_place(FALSE))
		return
	if (turn_swing_camera_pending)
		return
	turn_swing_camera_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(turn_swing_camera_swing_on)), world.tick_lag)

/client/var/tmp/turn_swing_camera_pending = FALSE // A swing-on of the camera is queued for the next tick.

/// Swings the camera on along its arc from where the swing has got to, a tick after its rider crossed a tile line.
/client/proc/turn_swing_camera_swing_on()
	turn_swing_camera_pending = FALSE
	turn_swing_camera_place(TRUE)

/// Puts the camera where its swing round with its rider has got to; with swing_on, animates it on from there to the end.
/// Returns FALSE when no swing is running.
/client/proc/turn_swing_camera_place(swing_on)
	var/list/S = turn_swing_camera
	if (!S)
		return
	var/time = S[2]
	var/elapsed = world.time - S[1]
	if (elapsed >= time)
		turn_swing_camera = null
		return FALSE
	if (elapsed <= 0)
		return FALSE
	var/steps = S[3]
	var/t = 0
	var/k = 1
	var/list/piece = null
	for (k = 1, k <= steps, k++)
		piece = turn_swing_piece(k, steps, time)
		if (elapsed < t + piece[1] || k == steps)
			break
		t += piece[1]
	var/g = turn_swing_eased(clamp((elapsed - t) / max(piece[1], world.tick_lag), 0, 1), piece[2])
	var/list/a0 = turn_swing_offset(S[6], S[7], -S[8] * (steps - k + 1) / steps)
	var/list/a1 = turn_swing_offset(S[6], S[7], -S[8] * (steps - k) / steps)
	var/x0 = S[4] + round(a0[1] * world.icon_size, 1)
	var/y0 = S[5] + round(a0[2] * world.icon_size, 1)
	var/x1 = S[4] + round(a1[1] * world.icon_size, 1)
	var/y1 = S[5] + round(a1[2] * world.icon_size, 1)
	pixel_x = round(x0 + (x1 - x0) * g, 1)
	pixel_y = round(y0 + (y1 - y0) * g, 1)
	if (!swing_on)
		return TRUE
	// The rest of this piece, along its own easing in a few straight parts, ending when the rider's and the map's do.
	var/f = clamp((elapsed - t) / max(piece[1], world.tick_lag), 0, 1)
	var/left = t + piece[1] - elapsed
	var/parts = piece[2] == LINEAR_EASING ? 1 : 3
	var/first = TRUE
	if (left > 0)
		for (var/j = 1, j <= parts, j++)
			var/gj = turn_swing_eased(f + (1 - f) * j / parts, piece[2])
			var/px = round(x0 + (x1 - x0) * gj, 1)
			var/py = round(y0 + (y1 - y0) * gj, 1)
			if (first)
				animate(src, pixel_x = px, pixel_y = py, time = left / parts, easing = LINEAR_EASING)
				first = FALSE
			else
				animate(pixel_x = px, pixel_y = py, time = left / parts, easing = LINEAR_EASING)
	for (var/next = k + 1, next <= steps, next++)
		var/list/at = turn_swing_offset(S[6], S[7], -S[8] * (steps - next) / steps)
		var/list/p = turn_swing_piece(next, steps, time)
		if (first)
			animate(src, pixel_x = S[4] + round(at[1] * world.icon_size, 1), pixel_y = S[5] + round(at[2] * world.icon_size, 1), time = p[1], easing = p[2])
			first = FALSE
		else
			animate(pixel_x = S[4] + round(at[1] * world.icon_size, 1), pixel_y = S[5] + round(at[2] * world.icon_size, 1), time = p[1], easing = p[2])
	return TRUE

/mob/var/tmp/list/turn_swing_arc = null // A craft's swing drawing this body round with her: list(start, time, steps, rest x, rest y, rx, ry, angle, x, y, deck place), x and y where he stood (pixels) when rx, ry (tiles from the pivot) were taken, deck place as turn_swing_deck_place() then (null off any vehicle).
/mob/var/tmp/list/turn_swing_upright_arc = null // His picture kept upright on a view swinging with her: list(start, time, steps, angle, rest transform).

/// Where a swing begun at start, drawn over time in steps pieces, has got to now, as pieces done (a fraction part-way through one, as its
/// easing has got), and how it goes on: list(done, list(list(pieces done at the end of a part, time, easing), ...)). Null once it is over.
/// The rest of a piece under way runs in a few straight parts along its easing: an animation always starts its easing from the beginning.
/proc/turn_swing_progress(start, time, steps)
	var/elapsed = world.time - start
	if (steps < 1 || elapsed >= time)
		return null
	elapsed = max(elapsed, 0)
	var/t = 0
	var/k = 1
	var/list/piece = null
	for (k = 1, k <= steps, k++)
		piece = turn_swing_piece(k, steps, time)
		if (elapsed < t + piece[1] || k == steps)
			break
		t += piece[1]
	var/f = clamp((elapsed - t) / max(piece[1], world.tick_lag), 0, 1)
	var/list/rest = list()
	var/left = t + piece[1] - elapsed
	if (left > 0)
		if (f <= 0)
			rest += list(list(k, piece[1], piece[2]))
		else
			var/parts = piece[2] == LINEAR_EASING ? 1 : 3
			for (var/j = 1, j <= parts, j++)
				rest += list(list(k - 1 + turn_swing_eased(f + (1 - f) * j / parts, piece[2]), left / parts, LINEAR_EASING))
	for (var/next = k + 1, next <= steps, next++)
		var/list/p = turn_swing_piece(next, steps, time)
		rest += list(list(next, p[1], p[2]))
	return list(k - 1 + turn_swing_eased(f, piece[2]), rest)

/// Returns how many of its pieces a swing drawn over time in steps pieces has done elapsed deciseconds in, a fraction part-way through one.
/proc/turn_swing_done(elapsed, time, steps)
	if (elapsed >= time)
		return steps
	var/t = 0
	for (var/k = 1, k <= steps, k++)
		var/list/piece = turn_swing_piece(k, steps, time)
		if (elapsed < t + piece[1] || k == steps)
			return k - 1 + turn_swing_eased(clamp((elapsed - t) / piece[1], 0, 1), piece[2])
		t += piece[1]

/// Where the swing kept in arc (as turn_swing_arc) draws its body, in pixels, done pieces in: straight between the pieces' ends, as animate() draws it.
/// lag_x, lag_y: the body is drawn that many pixels off its place on the deck, along the deck as it lies once round.
/proc/turn_swing_arc_at(list/arc, done, lag_x = 0, lag_y = 0)
	var/steps = arc[3]
	var/k0 = clamp(round(done), 0, steps)
	var/k1 = min(k0 + 1, steps)
	var/g = done - k0
	var/rx = arc[6] + lag_x / world.icon_size
	var/ry = arc[7] + lag_y / world.icon_size
	var/list/a0 = turn_swing_offset(rx, ry, -arc[8] * (steps - k0) / steps)
	var/list/a1 = turn_swing_offset(rx, ry, -arc[8] * (steps - k1) / steps)
	var/x0 = arc[4] + round(a0[1] * world.icon_size, 1)
	var/y0 = arc[5] + round(a0[2] * world.icon_size, 1)
	var/x1 = arc[4] + round(a1[1] * world.icon_size, 1)
	var/y1 = arc[5] + round(a1[2] * world.icon_size, 1)
	return list(round(x0 + (x1 - x0) * g + lag_x, 1), round(y0 + (y1 - y0) * g + lag_y, 1))

/// Where M stands on the vehicle under him, in pixels from a part of her that moves only as she does: list(vehicle, x, y), or null off any
/// vehicle. Read from the vehicle itself: a frame ship coming round carries nobody by her shared offset (vehicle_offset_deck_place() is null).
/proc/turn_swing_deck_place(mob/M)
	var/V = camera_vehicle_at(M)
	if (!V)
		return null
	var/turf/at = null
	var/off_x = 0
	var/off_y = 0
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		at = C.body ? C.body.origin() : null
		// A built hull's tiles hold still between her tile steps: her offset is on what she carries.
		var/datum/vehicle_offset/O = vehicle_offset_riders[M]
		if (O)
			off_x = O.ox
			off_y = O.oy
	else
		var/atom/movable/A = V
		if (ismovable(A.loc))
			A = A.loc // an aircraft's controls sit inside one of her frames
		at = get_turf(A)
		off_x = A.step_x
		off_y = A.step_y
	if (!at)
		return null
	return list(V, (M.x - at.x) * world.icon_size + M.step_x - off_x, (M.y - at.y) * world.icon_size + M.step_y - off_y)

/// The rest of the swing kept in arc from P (as turn_swing_progress()), for a body closing lag_x, lag_y pixels over lag_time as it goes:
/// list(list(pixel x, pixel y, time, easing), ...). While the lag lasts it runs in short straight parts, since both change together.
/proc/turn_swing_walk_keys(list/arc, list/P, lag_x, lag_y, lag_time)
	. = list()
	var/done = P[1]
	var/gone = 0
	for (var/list/part in P[2])
		var/span = part[2]
		var/left = (lag_x || lag_y) ? min(lag_time - gone, span) : 0
		if (left <= 0)
			var/list/at = turn_swing_arc_at(arc, part[1])
			. += list(list(at[1], at[2], span, part[3]))
		else
			var/list/ends = list()
			var/bits = max(1, -round(-left)) // one a decisecond
			for (var/i = 1, i <= bits, i++)
				ends += left * i / bits
			if (left < span)
				bits = part[3] == LINEAR_EASING ? 1 : 3
				for (var/i = 1, i <= bits, i++)
					ends += left + (span - left) * i / bits
			var/last = 0
			for (var/t in ends)
				var/f = max(0, 1 - (gone + t) / lag_time)
				var/list/at = turn_swing_arc_at(arc, done + (part[1] - done) * turn_swing_eased(t / span, part[3]), lag_x * f, lag_y * f)
				. += list(list(at[1], at[2], t - last, LINEAR_EASING))
				last = t
		done = part[1]
		gone += span
	if ((lag_x || lag_y) && gone < lag_time)
		. += list(list(arc[4], arc[5], lag_time - gone, LINEAR_EASING))

/// After a step taken while a craft's swing draws him round with her: his arc was laid from where he stood when she began to turn, so
/// each step drew him off it, up to a tile outboard early in the swing (filmed 2026-12-21). It is laid again from where he stands now and
/// runs on from where the swing has got to; his upright turn, and the camera or the map swinging round with him, go on with it.
/// The step's own slide is drawn in it: he starts lag_x, lag_y pixels off his new place, along the deck as it lies once round, and closes
/// that over lag_time. Returns how far off that draws him now, as list(x, y) pixels on the map, or null when no swing was drawn.
/mob/proc/turn_swing_walked(lag_x = 0, lag_y = 0, lag_time = 0)
	var/list/S = turn_swing_arc
	if (!S)
		return
	var/list/P = turn_swing_progress(S[1], S[2], S[3])
	if (!P)
		turn_swing_arc = null
		turn_swing_upright_arc = null
		return
	// Only his own steps on her deck move him on his arc: she carries the pivot and him along together as she sails.
	var/list/was = S[11]
	var/dx = 0
	var/dy = 0
	var/nx = x * world.icon_size + step_x
	var/ny = y * world.icon_size + step_y
	if (was)
		var/list/place = turn_swing_deck_place(src)
		if (!place || place[1] != was[1])
			return
		dx = place[2] - was[2]
		dy = place[3] - was[3]
		// She and he round their parts of a pixel apart as she sails: one pixel is hers until he has gone further.
		if (abs(dx) <= 1 && abs(dy) <= 1)
			dx = 0
			dy = 0
		else
			S[11] = place
	else
		dx = nx - S[9]
		dy = ny - S[10]
	S[9] = nx
	S[10] = ny
	if (lag_time <= 0)
		lag_x = 0
		lag_y = 0
	if (!dx && !dy && !lag_x && !lag_y)
		return
	S[6] += dx / world.icon_size
	S[7] += dy / world.icon_size
	var/list/now = turn_swing_arc_at(S, P[1], lag_x, lag_y)
	var/list/settled = turn_swing_arc_at(S, P[1])
	. = list(now[1] - settled[1], now[2] - settled[2])
	// Set before the swing's animation starts, never after: animate() leaves its end values on the body at once, so setting any drawn
	// offset after it sends the client that end place, and he jumped there, up to a tile off, at each key press (filmed 2026-12-21).
	pixel_w = 0
	pixel_z = 0
	pixel_x = now[1]
	pixel_y = now[2]
	// So is his upright turn, at where it has got to: the animation below replaces every other one running on him.
	var/list/up_arc = turn_swing_upright_arc
	var/list/up_now = null
	if (up_arc)
		up_now = turn_swing_progress(up_arc[1], up_arc[2], up_arc[3])
	if (up_now)
		var/matrix/T = matrix(up_arc[5])
		T.Turn(up_arc[4] * (up_arc[3] - up_now[1]) / up_arc[3])
		transform = T
	var/first = TRUE
	for (var/list/key in turn_swing_walk_keys(S, P, lag_x, lag_y, lag_time))
		if (first)
			animate(src, pixel_x = key[1], pixel_y = key[2], time = key[3], easing = key[4])
			first = FALSE
		else
			animate(pixel_x = key[1], pixel_y = key[2], time = key[3], easing = key[4])
	if (up_now)
		first = TRUE
		for (var/list/part in up_now[2])
			var/matrix/R = matrix(up_arc[5])
			R.Turn(up_arc[4] * (up_arc[3] - part[1]) / up_arc[3])
			if (first)
				animate(src, transform = R, time = part[2], easing = part[3], flags = ANIMATION_PARALLEL)
				first = FALSE
			else
				animate(transform = R, time = part[2], easing = part[3])
	var/client/C = client
	if (!C || C.eye != src)
		return
	if (!shakecamera)
		step_lag_camera_from(C, .) // before the camera's own swing starts, as above
	var/list/CS = C.turn_swing_camera
	if (CS && CS[1] == S[1])
		CS[6] = S[6]
		CS[7] = S[7]
		// On the swing's first tick there is nothing yet to resume: it is swung from the start along the new arc.
		if (CS[1] == world.time)
			C.turn_swing_camera_animate()
		else
			C.turn_swing_camera_place(TRUE)
	// A view turned with her: the map swings round about him (naval/sea_view.dm).
	if (C.free_view)
		C.free_view.follow_walked(S) // free_view/follow.dm
	var/datum/orbit_map_turn/sea/turn_now = C.orbit_map_turn
	if (istype(turn_now))
		turn_now.swing_walked(src, S)

// How many straight pieces a turn of angle is drawn in: one every 30 degrees,
// or every 15 for a body 6 tiles or more across.
/// Returns how many animation steps a turn of the given angle and span uses.
/proc/turn_swing_steps(angle, span)
	return max(1, round(abs(angle) / (span >= 6 ? TURN_SWING_FINE_STEP : TURN_SWING_STEP)))

// Piece k of steps: list(time, easing). The swing eases in on its first piece
// and out on its last, and the pieces between run at the speed the eased ends
// reach (a sine ease ends at pi/2 times its average speed), so the body
// gathers way, swings round evenly and settles.
/// Returns the duration and easing for step k of a multi-step turn swing.
/proc/turn_swing_piece(k, steps, time)
	if (steps <= 1)
		return list(time, SINE_EASING)
	var/middle = time / (steps - 2 + M_PI)
	var/edge = steps == 2 ? time / 2 : middle * M_PI / 2
	if (k == 1)
		return list(edge, SINE_EASING | EASE_IN)
	if (k == steps)
		return list(edge, SINE_EASING | EASE_OUT)
	return list(middle, LINEAR_EASING)

// Where a thing (rx, ry) tiles from the pivot is drawn, in tiles from where it
// stands, when the turn still has phi degrees (anticlockwise) to go back.
/// Returns how far a point at rx, ry moves when rotated by phi degrees.
/proc/turn_swing_offset(rx, ry, phi)
	var/c = cos(phi)
	var/s = sin(phi)
	return list(c * rx - s * ry - rx, s * rx + c * ry - ry)

// Shows the turn that carried everything in was_at (thing = tile it left) as
// one swing. dirs maps things to the facing they had before, so that the
// things that turned with the body are drawn turning. hold is the glide
// record whose things move at once (held at a whole tile before the move).
// Returns the things it could not show as part of the swing, for the caller
// to slide as before; everything when the moves were not one rigid turn.
/// Swings all movers in was_at around the turn and returns those that could not be turned.
/proc/turn_swing_all(list/was_at, list/dirs, angle = null, span = 0, time = 0, list/lean_from = null, list/lean_to = null)
	. = list()
	var/list/fit = turn_swing_fit(was_at, angle)
	if (!fit)
		for (var/atom/movable/M in was_at)
			. += M
		return
	var/px = fit[1]
	var/py = fit[2]
	var/a = fit[3]
	if (time <= 0)
		time = turn_swing_time(span)
	// Drawn leaning before and after (list(degrees clockwise, middle x, middle y in tiles)): one rigid swing from the old lean to the new.
	var/list/lean = (lean_from && lean_to) ? turn_swing_lean_pivot(px, py, a, lean_from, lean_to) : null
	var/swung = 0
	var/turned_count = 0
	// The view of a rider aboard swings with her (naval/sea_view.dm): people and loose things are kept upright on that screen and only slide round with the deck.
	var/view_turn = lean ? lean[3] : a
	var/view_swings = FALSE
	for (var/mob/R in was_at)
		if (turn_swing_view_rider(R))
			view_swings = TRUE
			break
	for (var/atom/movable/M in was_at)
		var/turf/from = was_at[M]
		if (QDELETED(M) || M.invisibility >= 101)
			continue
		if (!turn_swing_carried(M, from, px, py, a))
			. += M
			continue
		var/was_dir = dirs ? dirs[M] : null
		var/turned = !isnull(was_dir) && was_dir != M.dir && M.turn_swing_turns()
		var/own_spin = 0 // how far its picture is drawn turned back at the swing's start
		if (view_swings && !M.turn_swing_turns() && !turn_swing_faces_with(M, was_dir))
			turned = FALSE
			var/matrix/stands = turn_swing_upright_start(M, view_turn)
			if (lean)
				turn_swing(M, lean[1], lean[2], lean[3], time, FALSE, span, TRUE)
			else
				turn_swing(M, px, py, a, time, FALSE, span)
			turn_swing_upright(M, view_turn, time, span, stands)
		else if (lean)
			var/spin = null
			if (!turned && lean_turns_with(M))
				turned = TRUE
				spin = turn_swing_lean_spin(M, was_dir, lean_from, lean_to)
			turn_swing(M, lean[1], lean[2], lean[3], time, turned, span, TRUE, spin, M.turn_swing_turns())
			if (turned)
				own_spin = isnull(spin) ? lean[3] : spin
		else if (!turned && M.turn_swing_turns())
			// A floor that kept its facing: its picture stays put while the arc carries it round.
			turn_swing(M, px, py, a, time, TRUE, span, FALSE, 0, TRUE)
		else
			turn_swing(M, px, py, a, time, turned, span)
			if (turned)
				own_spin = a
		swung++
		if (turned)
			turned_count++
		vehicle_tilt_swinging(M, time, turn_swing_steps(lean ? lean[3] : a, span), own_spin)
		// A rider whose view is turned with her keeps seeing her as she swings round (naval/sea_view.dm).
		if (ismob(M))
			var/mob/rider = M
			if (rider.client)
				rider.client.sea_view_swing(lean ? lean[3] : a, time, span)
	free_view_swung(was_at) // free_view/lying.dm
	if (lean)
		turn_swing_last = list(lean[1], lean[2], lean[3], swung, turned_count, time)
	else
		turn_swing_last = list(px, py, a, swung, turned_count, time)

/// TRUE for a player aboard whose view turns with the vessel under them (a body a player has left counts: they may come back mid-swing).
/proc/turn_swing_view_rider(mob/R)
	return R.key && camera_align_applies(R) && camera_vehicle_at(R)

/// TRUE for a thing that took her new facing and is drawn differently for it (a mast's yard, a wheel set round with her): on a view turning with her it turns with her floor rather than staying upright.
/proc/turn_swing_faces_with(atom/movable/M, was_dir)
	return !isnull(was_dir) && was_dir != M.dir && vehicle_turns_with_floor(M) && turn_swing_faces(M, was_dir)

/// Draws M turned against the angle degrees a rider's view is about to swing, and returns the transform it comes back to.
/// Called before the swing's animations start: turned by an animation started after them, or by one of no length, he was drawn for a frame
/// as he ends, tipped over on the turned screen (filmed 2026-12-22).
/proc/turn_swing_upright_start(atom/movable/M, angle)
	var/matrix/rest_t = matrix(M.transform)
	var/matrix/T = matrix(rest_t)
	T.Turn(angle)
	M.transform = T
	return rest_t

/// Keeps M upright on the screen of a rider whose view swings angle degrees with her over time: its picture, turned against the view's swing by turn_swing_upright_start(), comes back to rest_t as the swing ends.
/proc/turn_swing_upright(atom/movable/M, angle, time, span, matrix/rest_t)
	if (turn_swing_uprights)
		turn_swing_uprights[M] = angle
	craft_drawing_mob(M, time)
	var/steps = turn_swing_steps(angle, span)
	if (ismob(M))
		var/mob/rider = M
		rider.turn_swing_upright_arc = list(world.time, time, steps, angle, rest_t)
	// Back in the same pieces and easing as the swing, so it stays upright the whole way and does not rock.
	for (var/k = 1, k <= steps, k++)
		var/list/piece = turn_swing_piece(k, steps, time)
		var/matrix/S = matrix(rest_t)
		S.Turn(angle * (steps - k) / steps)
		if (k == 1)
			animate(M, transform = S, time = piece[1], easing = piece[2], flags = ANIMATION_PARALLEL)
		else
			animate(transform = S, time = piece[1], easing = piece[2])

/// TRUE for a thing drawn turned with the floor it stands on (not people, not aimed guns).
/proc/lean_turns_with(atom/movable/M)
	return M.turn_swing_turns() || vehicle_turns_with_floor(M)

// How far the picture of M, drawn turned with the floor, turns of its own in a
// lean swing (degrees clockwise), or null for the whole swing. A thing that
// took her new facing (a sail, a wheel, a chair set round with her) shows its
// new picture, so it turns the whole way like her floors; one that kept its
// facing only goes from the old lean to the new.
/// Returns the own turn of a thing drawn with the floor in a lean swing, or null when it turns with the whole swing.
/proc/turn_swing_lean_spin(atom/movable/M, was_dir, list/lean_from, list/lean_to)
	if (!isnull(was_dir) && was_dir != M.dir && turn_swing_faces(M, was_dir))
		return null
	return lean_from[1] - lean_to[1]

var/global/list/turn_swing_faced_pictures // lazy: "icon|state|dir|dir" = TRUE when the two facings draw different pictures

/// TRUE when M's sprite for its facing now differs from the one for was_dir (a crate drawn the same every way does not).
/proc/turn_swing_faces(atom/movable/M, was_dir)
	if (!M.icon)
		return FALSE
	var/key = "[M.icon]|[M.icon_state]|[was_dir]|[M.dir]"
	LAZYINITLIST(turn_swing_faced_pictures)
	if (!isnull(turn_swing_faced_pictures[key]))
		return turn_swing_faced_pictures[key]
	var/icon/A = icon(M.icon, M.icon_state, was_dir, 1)
	var/icon/B = icon(M.icon, M.icon_state, M.dir, 1)
	var/faces = FALSE
	var/w = A.Width()
	var/h = A.Height()
	for (var/x = 1, x <= w && !faces, x += 2)
		for (var/y = 1, y <= h, y += 2)
			if (A.GetPixel(x, y) != B.GetPixel(x, y))
				faces = TRUE
				break
	turn_swing_faced_pictures[key] = faces
	return faces

// A body turned on its tiles by a (degrees anticlockwise) about (px, py), and
// drawn leaning before (lean_from) and after (lean_to), each list(degrees
// clockwise, middle x, middle y) in tiles. lean_from may go on with how far
// (x, y in tiles) she stood off her tiles before the turn squared her. Drawn, that is one rigid turn from
// the old picture to the new: returns list(pivot x, pivot y, degrees
// anticlockwise) of it, or null when the leans take up the whole turn.
/// Returns the pivot and angle of the one rigid turn from a body's old drawn lean to its new one, or null.
/proc/turn_swing_lean_pivot(px, py, a, list/lean_from, list/lean_to)
	// G maps the new picture back to the old: unlean the new, turn back by a, lean the old.
	var/delta = a + lean_from[1] - lean_to[1]
	var/c = cos(-delta)
	var/s = sin(-delta)
	var/det = 2 - 2 * c
	if (det < 0.0001)
		return null
	var/list/b = turn_swing_point(0, 0, lean_to[2], lean_to[3], lean_to[1])
	b = turn_swing_point(b[1], b[2], px, py, -a)
	if (lean_from.len >= 5)
		b = list(b[1] + lean_from[4], b[2] + lean_from[5])
	b = turn_swing_point(b[1], b[2], lean_from[2], lean_from[3], -lean_from[1])
	// The point G leaves where it is: (I - R)^-1 b.
	return list(((1 - c) * b[1] - s * b[2]) / det, (s * b[1] + (1 - c) * b[2]) / det, delta)

/// Returns (x, y) turned theta degrees anticlockwise about (cx, cy).
/proc/turn_swing_point(x, y, cx, cy, theta)
	var/c = cos(theta)
	var/s = sin(theta)
	return list(cx + c * (x - cx) - s * (y - cy), cy + s * (x - cx) + c * (y - cy))

// The tiles across a body that turned: the larger side of the box around
// where its things now stand.
/// Returns the span of the movers in was_at, measured from their extent.
/proc/turn_swing_span(list/was_at)
	var/x0 = null
	var/x1 = null
	var/y0 = null
	var/y1 = null
	for (var/atom/movable/M in was_at)
		if (QDELETED(M) || !isturf(M.loc))
			continue
		x0 = isnull(x0) ? M.x : min(x0, M.x)
		x1 = isnull(x1) ? M.x : max(x1, M.x)
		y0 = isnull(y0) ? M.y : min(y0, M.y)
		y1 = isnull(y1) ? M.y : max(y1, M.y)
	if (isnull(x0))
		return 0
	return max(x1 - x0, y1 - y0) + 1

// TRUE for a thing whose sprites for each facing are its top-down shape
// turned round, so that it may be drawn turning: a vehicle's frames, a hull's
// floors and roofs. Everything else (wheels and seats drawn from the side,
// furniture, people) is carried round the arc upright and takes its new
// facing at once.
/// Returns TRUE when this mover turns with the craft. FALSE by default.
/atom/movable/proc/turn_swing_turns()
	return FALSE

/obj/structure/vehicleparts/frame/turn_swing_turns()
	return TRUE

/obj/covers/turn_swing_turns()
	return TRUE

/obj/roof/turn_swing_turns()
	return TRUE

// A hull's gunwales run along her edge seen from above, so they turn with the floor they stand on.
/obj/structure/railing/built/gunwale/turn_swing_turns()
	return TRUE

// ---- One-object vehicles ----
// A boat drawn from above (an outrigger, a RHIB) turns in place on screen:
// its new facing is drawn turned back to the old one and turns round. Side-
// view sprites (rafts, motorcycles, carriages) would tip over, so they keep
// the plain change of facing.

/obj/structure/vehicle
	var/turn_swings = FALSE // TRUE when its sprite is seen from above and may be drawn turning.

/obj/structure/vehicle/boat
	turn_swings = TRUE

// After its facing changed from was: shows the change as a short turn.
/// Animates the vehicle swinging round from its old facing was to its current facing.
/obj/structure/vehicle/proc/turn_swing_facing(was)
	// A vehicle steering freely draws its own heading (vehicle_free_steer.dm).
	if (steer_hold())
		return
	if (!turn_swings || !was || was == dir || !isturf(loc))
		return
	var/angle = craft_turn_angle(was, dir)
	if (!angle)
		return
	var/matrix/rest_t = matrix(transform)
	var/matrix/T = matrix(rest_t)
	T.Turn(angle)
	transform = T
	animate(src, transform = rest_t, time = abs(angle) >= 180 ? 4 : 3, easing = SINE_EASING)

#undef TURN_SWING_STEP
#undef TURN_SWING_FINE_STEP
