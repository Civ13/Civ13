// What stands on a tilted screen is drawn straight onto it.
//
// The ground's planes are turned and squashed (tilt.dm). If TILT_PLANE were too, a standing picture would be resampled twice: into the
// plane by its own matrix, which turns it back, and with the plane onto the screen. That smears its pixels at every bearing between
// two quarters. So that plane is only moved, never turned, and each picture on it gets the matrix it needs on the screen.
//
// With P the ground's turn and squash, a picture's own matrix M (which every file here still makes for a turned plane) becomes
// M then P, moved by (P - 1) times how far its thing is from a point on the map (straight_x, straight_y). The plane is moved by
// (P - 1) times how far that point is from the middle of the view. So nothing has to be sent again when the player walks but the
// plane's own move; and when something else moves, only its own picture's. free_view_straight_tick() does both every tick.
//
// While a vehicle with cabins turns or leans, her pieces go through moments of their own (swinging.dm, carried.dm). The plane is
// turned like the others then.

#define STRAIGHT_FAR 384 // pixels the middle of the view may be from the point before that is moved: the client leaves out what lies far off its screen
#define STRAIGHT_PARTS 4 // steps the ground takes for one of a picture's
#define STRAIGHT_REST 20 // deciseconds a vehicle's cabins must have been at rest

/datum/free_view
	var/straight = FALSE // whether TILT_PLANE is only moved now
	var/straight_x = 0 // the point its pictures are placed from, in pixels of the map
	var/straight_y = 0
	var/list/straight_eye = null // where the middle of the view was put last
	var/straight_view = null // the view straight_size is for
	var/list/straight_size = null // that size, as list(wide, high)
	var/straight_until = 0 // when it may be drawn so again
	var/list/straight_turns = null // the ground's matrix at each of straight_angles
	var/list/straight_angles = null
	var/list/straight_gm = null // lazy: matrices list ref = list(list(a,b,c,d,e,f), ...) pre-multiplied by straight_turns
	var/list/straight_since = null // lazy: thing that moved this tick = where it was when its pictures were put in place later in the tick
	var/list/straight_at = list() // creature or thing that flies by = where its picture was put last
	var/list/straight_raised_at = null // lazy: raised picture = where its carrier was when it was put in place

/// Returns where A is drawn on the map, as list(x, y) in pixels.
/proc/free_view_place(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return list(0, 0)
	var/x = T.x * 32
	var/y = T.y * 32
	if (ismovable(A) && A.loc == T)
		var/atom/movable/M = A
		x += M.step_x
		y += M.step_y
	return list(x, y)

/// Returns the point of the map in the middle of the view, as list(x, y) in pixels.
/datum/free_view/proc/straight_middle()
	if (straight_view != owner.view)
		straight_view = owner.view
		straight_size = getviewsize(straight_view)
	. = free_view_place(owner.eye)
	var/list/map_size = list(world.maxx, world.maxy)
	for (var/k = 1 to 2)
		if (straight_size[k] > map_size[k])
			.[k] = (map_size[k] + 1) * 16 // the client shows the whole map then, which doesn't move with the player
		else if (!(straight_size[k] % 2))
			.[k] -= 16 // a view of even size has no tile in its middle

/// Returns whether TILT_PLANE can be drawn straight now.
/datum/free_view/proc/straight_fits()
	return owner && owner.view_squash != 1 && world.time >= straight_until && !swings.len && !swing_tiles.len && !swing

/// Has TILT_PLANE turn with the ground for a while.
/datum/free_view/proc/straight_hold()
	straight_until = world.time + STRAIGHT_REST
	if (straight)
		draw()

/// Puts TILT_PLANE back as it was before this view.
/datum/free_view/proc/straight_end()
	straight = FALSE
	free_view_straight_gone(src)
	for (var/obj/screen/P in planes)
		P.appearance_flags &= ~PIXEL_SCALE

/// Decides how TILT_PLANE is drawn, before everything on it is run through angles.
/datum/free_view/proc/straight_begin(list/angles)
	straight = straight_fits()
	straight_angles = null
	straight_gm = null
	raised_sets_angles = null
	upright_sets_angles = null
	if (!straight)
		free_view_straight_gone(src)
		return
	straight_eye = straight_middle()
	straight_x = straight_eye[1]
	straight_y = straight_eye[2]
	LAZYINITLIST(free_view_straights)
	free_view_straights |= src

/// Returns the ground's matrix at each of angles.
/datum/free_view/proc/straight_grounds(list/angles)
	if (straight_angles != angles)
		straight_angles = angles
		straight_gm = null
		straight_turns = list()
		for (var/k = 1 to angles.len)
			straight_turns += ground_matrix(angles[k], k)
	return straight_turns

/// Returns the pre-multiplied G * M matrix tuples plus (G.a - 1, G.b, G.d, G.e - 1) for matrices against grounds, cached by matrices ref while straight_angles holds.
/datum/free_view/proc/straight_gm_of(list/matrices, list/grounds)
	if (straight_gm)
		var/list/cached = straight_gm[matrices]
		if (cached)
			return cached
	else
		straight_gm = list()
	var/list/out = list()
	for (var/k = 1 to matrices.len)
		var/matrix/M = matrices[k]
		var/matrix/G = grounds[k]
		out += list(list(G.a * M.a + G.b * M.d, G.a * M.b + G.b * M.e, G.a * M.c + G.b * M.f,\
			G.d * M.a + G.e * M.d, G.d * M.b + G.e * M.e, G.d * M.c + G.e * M.f,\
			G.a - 1, G.b, G.d, G.e - 1))
	straight_gm[matrices] = out
	return out

/// Runs the planes, which are turned as ground, through the leg in hand, and up or down with a player who climbs to another storey.
/datum/free_view/proc/run_planes(list/angles, each)
	var/datum/storey_climb/climb = view_climb()
	var/turns = angles.len > 1
	if (climb && !turns)
		each = climb.steps_left()
	var/list/ground = list()
	for (var/k = 1 to (climb && !turns ? length(each) + 1 : angles.len))
		var/matrix/G = ground_matrix(angles[min(k, angles.len)], k)
		if (climb)
			G.Translate(0, -view_rise(climb, free_view_step_at(each, k - 1)) * tip_of(k))
		ground += G
	var/list/under = ground
	var/under_each = each
	if (straight && turns)
		under = free_view_between(ground, STRAIGHT_PARTS)
		under_each = each / STRAIGHT_PARTS
	var/hard = owner.is_preference_enabled(/datum/client_preference/turned_view_hard)
	for (var/obj/screen/P in planes)
		if (hard || (straight && P.plane == TILT_PLANE))
			P.appearance_flags |= PIXEL_SCALE
		else
			P.appearance_flags &= ~PIXEL_SCALE
		if (P.plane != TILT_PLANE)
			free_view_run(P, under, under_each)
			continue
		free_view_run(P, straight ? straight_plane(ground, each, straight_slide_of(owner.eye)) : ground, each)

/// Returns matrices with the steps between two of them cut into parts, each straight on from one to the next.
/// The client swings a turning matrix round, but the pictures on a straight plane only move, in straight lines: the ground is made to go the same way, or things would slip over it in the middle of each step.
/proc/free_view_between(list/matrices, parts)
	. = list()
	for (var/k = 1 to matrices.len - 1)
		var/matrix/A = matrices[k]
		var/matrix/B = matrices[k + 1]
		for (var/n = 0 to parts - 1)
			. += A + (B - A) * (n / parts)
	. += matrices[matrices.len]

/// Returns the matrices that move TILT_PLANE where the ground goes by those in grounds. each: the time between two. slide: the one the player's body is in (straight_slide_of()); with only one matrix, the start and the end of that are returned.
/datum/free_view/proc/straight_plane(list/grounds, each = 0, list/slide = null)
	var/list/from = free_view_screen_offset(straight_x - straight_eye[1], straight_y - straight_eye[2], quarter)
	if (slide && grounds.len == 1)
		each = straight_slide_steps(slide)
		var/matrix/still = grounds[1]
		grounds = list()
		for (var/k = 0 to length(each))
			grounds += still
	. = list()
	for (var/k = 1 to grounds.len)
		var/matrix/G = grounds[k]
		var/x = from[1]
		var/y = from[2]
		if (slide)
			var/list/off = straight_slide_off(slide, free_view_step_at(each, k - 1))
			x -= off[1]
			y -= off[2]
		. += matrix(1, 0, (G.a - 1) * x + G.b * y + G.c, 0, 1, G.d * x + (G.e - 1) * y + G.f)

/// Puts picture I, which is on the map, at the first matrix and runs it through the rest, one for each of angles. alphas and states as in free_view_run(). placed: its layer has just been worked out.
/datum/free_view/proc/run_shown(image/I, list/matrices, list/angles, each, list/alphas = null, list/states = null, placed = FALSE)
	if (climb_ends && climb_ends[I])
		climb_end_take(I)
	var/atom/A = I.loc
	var/moving = ismovable(A)
	// Fast path for the common straight-plane case: avoids list allocations (free_view_place, free_view_screen_offset, order_layers, straight_matrices) and dynamic colon dispatch in free_view_run().
	if (straight && I.plane == TILT_PLANE && A && !alphas)
		var/image/free_view_picture/P = istype(I, /image/free_view_picture) ? I : null
		var/atom/movable/AM = moving ? A : null
		if ((!P || !P.trip) && (!AM || (!AM.storey_climb && AM.bound_width <= 32 && AM.bound_height <= 32)))
			var/mob/living/L = moving && isliving(A) ? A : null
			if (!L || !L.straight_slide || world.time >= L.straight_slide[3] + L.straight_slide[4])
				var/list/fade = fades.len ? fades[I] : null
				if (fade)
					I.alpha = fade_now(fade)
				if (!placed && order_shift)
					I.layer -= (A.x * order_shift[1] + A.y * order_shift[2] + order_shift[3]) * TILT_ROW
					if (states && order_turns_in_tile(A))
						I.layer += (order_in_tile(A, depth_bearing) - order_in_tile(A, order_shift[4])) * TILT_ROW
				var/ax
				var/ay
				if (isturf(A))
					ax = A.x * 32
					ay = A.y * 32
				else if (moving && isturf(A.loc))
					ax = A.x * 32 + AM.step_x
					ay = A.y * 32 + AM.step_y
				else
					var/turf/T = get_turf(A)
					ax = T ? T.x * 32 : 0
					ay = T ? T.y * 32 : 0
				if (moving)
					if (straight_at[A])
						straight_at[A] = list(ax, ay)
					if (vehicle_offset_riders.len || AM.step_x || AM.step_y)
						LAZYSET(straight_raised_at, I, list(ax, ay))
					if (free_view_moved?[A])
						LAZYSET(straight_since, A, list(ax, ay))
				var/x = ax - straight_x + I.pixel_x
				var/y = ay - straight_y + I.pixel_y
				var/right = I.pixel_w
				var/up = I.pixel_z
				if (moving)
					x += AM.pixel_x
					y += AM.pixel_y
					right += AM.pixel_w
					up += AM.pixel_z
				if (P)
					if (isnull(P.icon_dx))
						if (P.icon && P.icon != 'icons/effects/tilt_ground.dmi' && P.icon != 'icons/effects/effects.dmi')
							var/list/psize = free_view_icon_size(P.icon)
							P.icon_dx = (psize[1] - 32) * 0.5
							P.icon_dy = (psize[2] - 32) * 0.5
						else
							P.icon_dx = 0
							P.icon_dy = 0
					right += P.icon_dx
					up += P.icon_dy
				else if (I.icon && I.icon != 'icons/effects/tilt_ground.dmi' && I.icon != 'icons/effects/effects.dmi')
					var/list/size = free_view_icon_size(I.icon)
					right += (size[1] - 32) * 0.5
					up += (size[2] - 32) * 0.5
				var/fx
				var/fy
				switch (quarter)
					if (90)
						fx = -y + right
						fy = x + up
					if (180)
						fx = -x + right
						fy = -y + up
					if (270)
						fx = y + right
						fy = -x + up
					else
						fx = x + right
						fy = y + up
				var/list/gm = straight_angles == angles ? straight_gm?[matrices] : null
				if (!gm)
					gm = straight_gm_of(matrices, straight_grounds(angles))
				var/n = gm.len
				var/list/T1 = gm[1]
				var/matrix/m1 = matrix(T1[1], T1[2], T1[3] + T1[7] * fx + T1[8] * fy, T1[4], T1[5], T1[6] + T1[9] * fx + T1[10] * fy)
				I.transform = m1
				if (states)
					I.icon_state = states[1]
					if (n >= 2)
						var/list/steps = order_angles == angles ? order_steps_row : order_through_row(angles)
						var/const_each = isnum(each)
						var/parts = (states.len - 1) / (n - 1)
						var/base_layer = I.layer
						var/dx = A.x - order_x
						var/dy = A.y - order_y
						var/layer = base_layer
						var/in_tile = steps && order_turns_in_tile(A)
						if (steps)
							var/list/S1 = steps[1]
							layer = base_layer - (dx * S1[1] + dy * S1[2]) + (in_tile ? order_in_tile_step(A, 1) : 0)
							I.layer = layer
						var/matrix/begin = m1
						var/sn = 1
						for (var/k = 2 to n)
							var/list/Tk = gm[k]
							var/matrix/end = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy)
							var/layer_from = layer
							var/layer_to = layer
							if (steps)
								var/list/Sk = steps[k]
								layer_to = base_layer - (dx * Sk[1] + dy * Sk[2]) + (in_tile ? order_in_tile_step(A, k) : 0)
							var/step_t = (const_each ? each : free_view_step_time(each, k - 1)) / parts
							for (var/part = 1 to parts)
								var/done = part / parts
								var/matrix/M = end
								if (part < parts)
									M = matrix(begin.a + (end.a - begin.a) * done, begin.b + (end.b - begin.b) * done, begin.c + (end.c - begin.c) * done, begin.d + (end.d - begin.d) * done, begin.e + (end.e - begin.e) * done, begin.f + (end.f - begin.f) * done)
								layer = steps ? layer_from + (layer_to - layer_from) * done : layer_to
								sn++
								if (sn == 2)
									if (steps)
										animate(I, transform = M, icon_state = states[sn], layer = layer, time = step_t)
									else
										animate(I, transform = M, icon_state = states[sn], time = step_t)
								else
									if (steps)
										animate(transform = M, icon_state = states[sn], layer = layer, time = step_t)
									else
										animate(transform = M, icon_state = states[sn], time = step_t)
							begin = end
					if (fade)
						fade_run(I)
					return
				if (n >= 2)
					var/list/steps = order_angles == angles ? order_steps_row : order_through_row(angles)
					var/const_each = isnum(each)
					var/first_t = const_each ? each : free_view_step_time(each, 1)
					if (steps)
						var/base_layer = I.layer
						var/dx = A.x - order_x
						var/dy = A.y - order_y
						var/list/S = steps[1]
						I.layer = base_layer - (dx * S[1] + dy * S[2])
						var/list/T2 = gm[2]
						S = steps[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), layer = base_layer - (dx * S[1] + dy * S[2]), time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							S = steps[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), layer = base_layer - (dx * S[1] + dy * S[2]), time = const_each ? each : free_view_step_time(each, k - 1))
					else
						var/list/T2 = gm[2]
						animate(I, transform = matrix(T2[1], T2[2], T2[3] + T2[7] * fx + T2[8] * fy, T2[4], T2[5], T2[6] + T2[9] * fx + T2[10] * fy), time = first_t)
						for (var/k = 3 to n)
							var/list/Tk = gm[k]
							animate(transform = matrix(Tk[1], Tk[2], Tk[3] + Tk[7] * fx + Tk[8] * fy, Tk[4], Tk[5], Tk[6] + Tk[9] * fx + Tk[10] * fy), time = const_each ? each : free_view_step_time(each, k - 1))
				if (fade)
					fade_run(I)
				return
	if (!placed)
		order_bring(I)
	var/image/free_view_picture/P = I
	if (istype(P) && P.trip)
		run_trip(P, matrices, angles, each)
		return
	var/list/layers = order_layers(I, angles, each)
	var/atom/movable/AM2 = moving ? A : null
	var/datum/storey_climb/climb = !AM2 || !AM2.storey_climb || alphas || states ? null : AM2.storey_climb_now()
	if (climb && owner.view_squash != 1)
		run_climbing(I, matrices, angles, each, climb)
		return
	var/list/fade = alphas || !fades.len ? null : fades[I]
	if (fade)
		I.alpha = fade_now(fade)
	if (!straight || I.plane != TILT_PLANE)
		free_view_run(I, matrices, each, alphas, states, layers)
		if (fade)
			fade_run(I)
		else if (climb)
			climb_fade(I, climb)
		return
	var/list/grounds = straight_grounds(angles)
	var/list/slide = isliving(A) ? straight_slide_of(A) : null
	if (slide && matrices.len == 1 && !alphas && !states)
		// Nothing turns, but its thing is still on its way to where it is.
		each = slide[3] + slide[4] - world.time
		matrices = list(matrices[1], matrices[1])
		grounds = list(grounds[1], grounds[1])
		var/nearer = order_slide_rows(A, depth_sin, depth_cos) * TILT_ROW
		if (nearer)
			var/left = order_slide_left(A)
			each = left + world.tick_lag < each ? list(left, world.tick_lag, each - left - world.tick_lag) : list(each, world.tick_lag)
			layers = list(I.layer + nearer, I.layer + nearer, I.layer)
			while (matrices.len <= length(each))
				matrices += matrices[1]
				grounds += grounds[1]
			if (matrices.len > layers.len)
				layers += I.layer
	free_view_run(I, straight_matrices(I, matrices, grounds, each, slide), each, alphas, states, layers)
	if (fade)
		fade_run(I)

/// Returns these matrices of picture I, made for a plane that is turned by grounds, for one that isn't. each: the time between two. slide: what straight_slide_of() returns for its thing.
/datum/free_view/proc/straight_matrices(image/I, list/matrices, list/grounds, each = 0, list/slide = null)
	var/atom/A = I.loc
	var/moving = ismovable(A)
	var/list/at = free_view_place(A)
	if (straight_at[A])
		straight_at[A] = at
	if (moving)
		if (!straight_raised_at)
			straight_raised_at = list()
		straight_raised_at[I] = at
		if (free_view_moved?[A])
			LAZYSET(straight_since, A, at)
	var/x = at[1] - straight_x + I.pixel_x
	var/y = at[2] - straight_y + I.pixel_y
	var/right = I.pixel_w
	var/up = I.pixel_z
	if (moving)
		var/atom/movable/M = A
		if (quarter && (M.bound_width > 32 || M.bound_height > 32))
			var/list/hung = wide_corner(A)
			right += hung[1]
			up += hung[2]
		x += M.pixel_x
		y += M.pixel_y
		var/mob/living/walker = isliving(M) ? M : null
		if (!walker?.step_slide_pending()) // else these are where its slide starts, which slide has already
			right += M.pixel_w
			up += M.pixel_z
	if (I.icon && I.icon != 'icons/effects/tilt_ground.dmi' && I.icon != 'icons/effects/effects.dmi')
		var/list/size = free_view_icon_size(I.icon)
		right += (size[1] - 32) / 2
		up += (size[2] - 32) / 2
	var/fx
	var/fy
	if (quarter)
		var/list/from = free_view_screen_offset(x, y, quarter)
		fx = from[1] + right
		fy = from[2] + up
	else
		fx = x + right
		fy = y + up
	var/list/gm = straight_gm_of(matrices, grounds)
	. = list()
	for (var/k = 1 to gm.len)
		x = fx
		y = fy
		if (slide)
			var/list/off = straight_slide_off(slide, free_view_step_at(each, k - 1))
			x += off[1]
			y += off[2]
		var/list/T = gm[k]
		. += matrix(T[1], T[2], T[3] + T[7] * x + T[8] * y,\
			T[4], T[5], T[6] + T[9] * x + T[10] * y)

// ---- Hard pixels ----
// The client blends neighbouring pixels of a turned plane, which softens everything on it: the ground, and in a view from
// straight above the people and things too. Without the blending pixels stay hard, but edges are ragged and crawl in a turn.

/datum/client_preference/turned_view_hard
	description = "Sharper picture while my view is turned, with rougher edges"
	key = "TURNED_VIEW_HARD"
	enabled_by_default = FALSE

/datum/client_preference/turned_view_hard/toggled(mob/preference_mob, enabled)
	preference_mob?.client?.free_view?.draw()

// ---- What moves ----
// A step is drawn as a slide from where the body was (mob/proc/step_lag_drawn()): the client moves the picture, and the camera
// with the player, by offsets that run out. Those go across the screen, so each picture here is moved by what the ground would
// have made of the same offset, over the same time.

var/global/list/free_view_straights = null // views whose TILT_PLANE is drawn straight; null when there are none
var/global/list/free_view_moved = null // things that moved this tick, while there are any
var/global/free_view_raised_dirty = FALSE // TRUE when direct step_x/step_y writes happened this tick (vehicle_offset.dm, swing_join.dm)
/mob/living
	var/tmp/list/straight_slide = null // the slide this body is drawn in: list(pixels east and north off its place at the start, when that was, how long it takes)

/mob/living/step_lag_drawn(lag_x, lag_y, time)
	if (free_view_straights)
		straight_slide = list(lag_x, lag_y, world.time, time)
	var/datum/storey_climb/lift/ride = storey_climb ? lift_ride_of(src) : null
	if (ride)
		ride.stepped()
	return ..()

/// Returns the slide A is in as list(pixels right and up on this screen at the start, when that was, how long it takes), or null.
/datum/free_view/proc/straight_slide_of(atom/A)
	if (!isliving(A))
		return null
	var/mob/living/M = A
	var/datum/storey_climb/climb = M.storey_climb ? M.storey_climb_now() : null
	if (climb)
		var/list/first = climb.path[1]
		return free_view_screen_offset(first[2], first[3], quarter) + list(climb.started, climb.time, climb)
	var/list/S = M.straight_slide
	if (!S || world.time >= S[3] + S[4])
		return null
	return free_view_screen_offset(S[1], S[2], quarter) + list(S[3], S[4])

/// Returns how far off its place slide has its thing in later deciseconds, as list(pixels right, up) on this screen.
/datum/free_view/proc/straight_slide_off(list/slide, later = 0)
	if (slide.len > 4)
		// Up or down stairs it doesn't go at one pace, and by hand not straight on either (rising.dm).
		var/datum/storey_climb/climb = slide[5]
		var/list/lag = climb.at(later)
		return free_view_screen_offset(lag[1], lag[2], quarter)
	var/left = clamp(1 - (world.time + later - slide[3]) / slide[4], 0, 1)
	return list(slide[1] * left, slide[2] * left)

/// Returns the times between the moments at which slide changes its pace, up to its end, as leg_each() returns them.
/datum/free_view/proc/straight_slide_steps(list/slide)
	if (slide.len > 4)
		var/datum/storey_climb/climb = slide[5]
		return climb.steps_left()
	return list(slide[3] + slide[4] - world.time)

/// Takes view V off the list of those that are drawn straight.
/proc/free_view_straight_gone(datum/free_view/V)
	LAZYREMOVE(free_view_straights, V)
	if (!free_view_straights)
		free_view_moved = null // nobody goes through it now, and what is in it would be old when somebody does again
		free_view_raised_dirty = FALSE

/// Takes every straight plane along with its player, and the pictures with whoever moved. Runs at the end of every tick.
/proc/free_view_straight_tick()
	var/list/moved = free_view_moved
	var/raised_dirty = free_view_raised_dirty
	free_view_moved = list()
	free_view_raised_dirty = FALSE
	for (var/datum/free_view/V as anything in free_view_straights)
		V.straight_step(moved, raised_dirty)

/// Notes where one raised piece hangs on the straight plane and returns TRUE when its carrier has moved since it was drawn.
/datum/free_view/proc/straight_raised_moved(list/piece, list/seen)
	var/image/I = piece[1]
	if (!I || !I.loc || I.plane != TILT_PLANE)
		return FALSE
	var/list/at = free_view_place(I.loc)
	seen[I] = at
	var/list/was = straight_raised_at?[I]
	return !was || was[1] != at[1] || was[2] != at[2]

/// Keeps the raised pieces and solids on the straight plane in step with a deck or thing that moved under them by pixels.
/datum/free_view/proc/straight_raised(list/angles, each)
	var/list/seen = list()
	var/list/moved = list()
	for (var/turf/T as anything in raised)
		for (var/list/piece as anything in raised[T][2])
			if (straight_raised_moved(piece, seen))
				moved += list(piece)
	for (var/atom/A as anything in solids)
		for (var/list/piece as anything in solids[A][3])
			if (straight_raised_moved(piece, seen))
				moved += list(piece)
	straight_loads(seen, angles, each)
	straight_raised_at = seen
	for (var/list/piece as anything in moved)
		run_raised(piece, angles, each, list())

/// Does that for the seats and loads of vehicles, which stand here in pictures of their own. A vehicle rolls by pixels between her tile steps: without this her load ran ahead of her bed, by a third of a tile for each one she went up the screen.
/datum/free_view/proc/straight_loads(list/seen, list/angles, each)
	for (var/atom/movable/A as anything in vehicle_offset_riders)
		var/list/pic = shown[A]
		if (pic && pic[FREE_PIC_STANDS] && !straight_at[A] && straight_raised_moved(pic, seen))
			run_picture(A, pic, angles, each, list())
		if (beams[A] && straight_raised_moved(beams[A], seen))
			beam_run(A, beams[A][1], angles, each)

/// Does that for this view.
/datum/free_view/proc/straight_step(list/moved, raised_dirty = TRUE)
	var/list/since = straight_since
	straight_since = null
	if (!straight || !owner || !owner.eye || !planes.len)
		return
	var/list/now = straight_middle()
	if (abs(now[1] - straight_x) > STRAIGHT_FAR || abs(now[2] - straight_y) > STRAIGHT_FAR)
		draw()
		return
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/list/slide = straight_slide_of(owner.eye)
	var/datum/storey_climb/climb = view_climb()
	if (climb && (climb != climb_drawn || (istype(climb, /datum/storey_climb/lift) && (now[1] != straight_eye[1] || now[2] != straight_eye[2]))))
		view_climbs(climb) // on a lift they can take a step meanwhile
		angles = leg_angles()
		each = leg_each(angles)
	else if (climb && (now[1] != straight_eye[1] || now[2] != straight_eye[2]))
		draw() // they climb aboard something that moves
		return
	else if (now[1] != straight_eye[1] || now[2] != straight_eye[2] || (slide && slide[3] == world.time))
		var/time = slide ? slide[3] + slide[4] - world.time : world.tick_lag
		straight_eye = now
		var/list/moves = straight_plane(straight_grounds(angles), each, slide)
		for (var/obj/screen/P in planes)
			if (P.plane != TILT_PLANE)
				continue
			if (angles.len > 1)
				free_view_run(P, moves, each)
				continue
			if (slide)
				P.transform = moves[1]
			animate(P, transform = moves[moves.len], time = time)
	for (var/atom/movable/A as anything in straight_at)
		var/image/I = creatures[A] || shown[A]?[FREE_PIC_IMAGE]
		if (!I)
			straight_at -= A
			continue
		var/list/was = straight_at[A]
		var/ax
		var/ay
		if (isturf(A.loc))
			ax = A.x * 32 + A.step_x
			ay = A.y * 32 + A.step_y
		else
			var/turf/T = get_turf(A)
			ax = T ? T.x * 32 : 0
			ay = T ? T.y * 32 : 0
		if (A.storey_climb && (climb = A.storey_climb_now()))
			if (climb.started != world.time && ax == was[1] && ay == was[2])
				continue
			straight_at[A] = list(ax, ay)
			if (creatures[A])
				lifts[A] = lift_of(A)
				I.layer = tilt_layer(A, civ_storey_fast(A), TILT_CREATURES)
				run_creature(A, I, angles, each, list())
			else
				run_upright(I, angles, each, shown[A][FREE_PIC_RISE], stood(A), list(), lift_of(A))
			continue
		var/mob/living/L = isliving(A) ? A : null
		slide = L && (L.straight_slide || L.storey_climb) ? straight_slide_of(L) : null
		if (ax != was[1] || ay != was[2] || (slide && slide[3] == world.time))
			straight_at[A] = list(ax, ay)
			straight_shift(I, ax - was[1], ay - was[2], slide, angles, each)
	var/still = angles.len == 1 // while the view turns the order is part of the movement (order.dm)
	for (var/atom/movable/A as anything in moved)
		if (straight_at[A] || QDELETED(A))
			continue
		if (A.storey_climb && A.storey_climb.started == world.time)
			climb_along(A, angles, each)
			continue
		var/list/was = since?[A] || moved[A]
		now = free_view_place(A)
		if (now[1] == was[1] && now[2] == was[2])
			continue
		var/list/pic = shown[A]
		var/list/pictures = list() // of A, moved along with it
		if (pic)
			pictures += pic[FREE_PIC_IMAGE]
		if (beams[A])
			pictures += beams[A][1]
		if (solids[A])
			for (var/list/piece as anything in solids[A][3])
				var/image/P = piece[1]
				pictures += P
				if (still) // at the next look the walls of a car would have been over the people in it until then
					P.layer = tilt_layer(A, piece[6], piece[5])
		if (still)
			row_look(A)
		for (var/image/I as anything in pictures)
			straight_shift(I, now[1] - was[1], now[2] - was[2], null, angles, each)
			if (straight_raised_at)
				straight_raised_at[I] = now
	if (raised_dirty && (raised.len || solids.len || vehicle_offset_riders.len))
		straight_raised(angles, each)

/// Moves picture I, whose thing went x, y pixels across the map and is drawn in slide.
/datum/free_view/proc/straight_shift(image/I, x, y, list/slide, list/angles, each)
	if (I.plane != TILT_PLANE)
		return
	var/mob/M = I.loc
	var/walks = ismob(M) && creatures[M] == I
	var/layer = I.layer
	if (walks)
		// The next pass over the creatures would come too late: the floor of the tile they step on would be drawn over their legs until then.
		layer = tilt_layer(M, civ_storey_fast(M), TILT_CREATURES)
		I.layer = layer
	if (walks && angles.len > 1)
		run_creature(M, I, angles, each, list())
		return
	var/list/grounds = straight_grounds(angles)
	var/matrix/G = grounds[grounds.len]
	var/list/by = free_view_screen_offset(x, y, quarter)
	var/matrix/end = matrix(I.transform)
	var/up = 0
	if (walks && climbs.len)
		// Onto stairs, along them or off again: they rise as they step, and don't stand in the steps until the next pass.
		var/high = lift_of(M)
		up = (high - lifts[M]) * tip_of(1)
		lifts[M] = high
	end.Translate((G.a - 1) * by[1] + G.b * by[2], G.d * by[1] + (G.e - 1) * by[2] + up)
	if (slide)
		var/list/off = straight_slide_off(slide)
		var/matrix/start = matrix(end)
		start.Translate((G.a - 1) * off[1] + G.b * off[2], G.d * off[1] + (G.e - 1) * off[2] - up)
		I.transform = start
	var/nearer = walks && slide ? order_slide_rows(M, sin(depth_bearing), cos(depth_bearing)) : 0
	if (nearer)
		nearer = layer + nearer * TILT_ROW
		I.layer = nearer
		var/all = slide[3] + slide[4] - world.time
		var/left = order_slide_left(M)
		if (left + world.tick_lag < all)
			// Over the sill of a car, which is drawn over them from there on, or no longer is.
			var/list/there = list()
			for (var/later in list(left, left + world.tick_lag))
				var/list/off = straight_slide_off(slide, later)
				var/matrix/at = matrix(end)
				at.Translate((G.a - 1) * off[1] + G.b * off[2], G.d * off[1] + (G.e - 1) * off[2] - up * (1 - later / all))
				there += at
			animate(I, transform = there[1], layer = nearer, time = left)
			animate(transform = there[2], layer = layer, time = world.tick_lag)
			animate(transform = end, layer = layer, time = all - left - world.tick_lag)
		else
			animate(I, transform = end, layer = nearer, time = all)
			animate(layer = layer, time = world.tick_lag)
	else
		animate(I, transform = end, time = slide ? slide[3] + slide[4] - world.time : world.tick_lag)
	if (fades[I])
		fade_run(I)

#undef STRAIGHT_FAR
#undef STRAIGHT_PARTS
#undef STRAIGHT_REST
