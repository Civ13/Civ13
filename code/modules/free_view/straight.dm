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
		straight_turns = list()
		for (var/k = 1 to angles.len)
			straight_turns += ground_matrix(angles[k], k)
	return straight_turns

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
	if (climb_ends?[I])
		climb_end_take(I)
	if (!placed)
		order_bring(I)
	var/image/free_view_picture/P = I
	if (istype(P) && P.trip)
		run_trip(P, matrices, angles, each)
		return
	var/list/layers = order_layers(I, angles, each)
	var/atom/movable/A = I.loc
	var/datum/storey_climb/climb = !ismovable(A) || !A.storey_climb || alphas || states ? null : A.storey_climb_now()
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
	var/list/slide = straight_slide_of(I.loc)
	if (slide && matrices.len == 1 && !alphas && !states)
		// Nothing turns, but its thing is still on its way to where it is.
		each = slide[3] + slide[4] - world.time
		matrices = list(matrices[1], matrices[1])
		grounds = list(grounds[1], grounds[1])
		var/nearer = order_slide_rows(I.loc, sin(depth_bearing), cos(depth_bearing)) * TILT_ROW
		if (nearer)
			each = list(each, world.tick_lag)
			matrices += matrices[1]
			grounds += grounds[1]
			layers = list(I.layer + nearer, I.layer + nearer, I.layer)
	free_view_run(I, straight_matrices(I, matrices, grounds, each, slide), each, alphas, states, layers)
	if (fade)
		fade_run(I)

/// Returns these matrices of picture I, made for a plane that is turned by grounds, for one that isn't. each: the time between two. slide: what straight_slide_of() returns for its thing.
/datum/free_view/proc/straight_matrices(image/I, list/matrices, list/grounds, each = 0, list/slide = null)
	var/atom/A = I.loc
	var/list/at = free_view_place(A)
	if (straight_at[A])
		straight_at[A] = at
	if (!straight_raised_at)
		straight_raised_at = list()
	straight_raised_at[I] = at
	if (free_view_moved?[A])
		LAZYSET(straight_since, A, at)
	var/x = at[1] - straight_x + I.pixel_x
	var/y = at[2] - straight_y + I.pixel_y
	var/list/hung = wide_corner(A)
	var/right = I.pixel_w + hung[1]
	var/up = I.pixel_z + hung[2]
	if (ismovable(A))
		var/atom/movable/M = A
		x += M.pixel_x
		y += M.pixel_y
		right += M.pixel_w
		up += M.pixel_z
	if (I.icon)
		var/list/size = free_view_icon_size(I.icon)
		right += (size[1] - 32) / 2
		up += (size[2] - 32) / 2
	var/list/from = free_view_screen_offset(x, y, quarter)
	from[1] += right
	from[2] += up
	. = list()
	for (var/k = 1 to matrices.len)
		x = from[1]
		y = from[2]
		if (slide)
			var/list/off = straight_slide_off(slide, free_view_step_at(each, k - 1))
			x += off[1]
			y += off[2]
		var/matrix/M = matrices[k]
		var/matrix/G = grounds[k]
		. += matrix(G.a * M.a + G.b * M.d, G.a * M.b + G.b * M.e, G.a * M.c + G.b * M.f + (G.a - 1) * x + G.b * y,\
			G.d * M.a + G.e * M.d, G.d * M.b + G.e * M.e, G.d * M.c + G.e * M.f + G.d * x + (G.e - 1) * y)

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

/// Takes every straight plane along with its player, and the pictures with whoever moved. Runs at the end of every tick.
/proc/free_view_straight_tick()
	var/list/moved = free_view_moved
	free_view_moved = list()
	for (var/datum/free_view/V as anything in free_view_straights)
		V.straight_step(moved)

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
/datum/free_view/proc/straight_step(list/moved)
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
		now = free_view_place(A)
		if (A.storey_climb && (climb = A.storey_climb_now()))
			if (climb.started != world.time && now[1] == was[1] && now[2] == was[2])
				continue
			straight_at[A] = now
			if (creatures[A])
				lifts[A] = lift_of(A)
				I.layer = tilt_layer(A, storey_of(A), TILT_CREATURES)
			run_upright(I, angles, each, creatures[A] ? 0 : shown[A][FREE_PIC_RISE], creatures[A] ? stood_person(A) : stood(A), list(), lift_of(A))
			continue
		slide = straight_slide_of(A)
		if (now[1] != was[1] || now[2] != was[2] || (slide && slide[3] == world.time))
			straight_at[A] = now
			straight_shift(I, now[1] - was[1], now[2] - was[2], slide, angles, each)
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
	if (raised.len || solids.len || vehicle_offset_riders.len)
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
		layer = tilt_layer(M, storey_of(M), TILT_CREATURES)
		I.layer = layer
	if (walks && angles.len > 1)
		run_upright(I, angles, each, 0, stood_person(M), list(), lift_of(M))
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
		animate(I, transform = end, layer = nearer, time = slide[3] + slide[4] - world.time)
		animate(layer = layer, time = world.tick_lag)
	else
		animate(I, transform = end, time = slide ? slide[3] + slide[4] - world.time : world.tick_lag)
	if (fades[I])
		fade_run(I)

#undef STRAIGHT_FAR
#undef STRAIGHT_PARTS
#undef STRAIGHT_REST
