// Whoever goes from one storey to another, on a tilted screen (multiz/storey_climbing.dm).
//
// The thing is on its new storey at once, and its pictures are placed for that. While it is drawn on its way there, every picture
// of it starts from where it was and goes by the climb: over the ground as its body does on the flat map, and up or down. When
// the player climbs, the ground's planes go down as they go up, so they stay in the middle of the screen.
//
// On the stairs a picture is ordered by the stairs' tile and the lower storey, and off them by the nearer tile and the upper
// storey, or the steps and the floor would be drawn over it at the wrong time. In a turning view it is ordered as somebody who walks,
// on the storey it is over.

/datum/free_view
	var/datum/storey_climb/climb_drawn = null // the player's climb that the planes were last run for

/// Returns the climb the player is drawn in now, or null: the view rises with it.
/datum/free_view/proc/view_climb()
	return owner.eye == owner.mob && ismob(owner.mob) && owner.view_squash != 1 ? owner.mob.storey_climb_now() : null

/// Returns how much higher the view is than where climb C of the player ends, in later deciseconds.
/datum/free_view/proc/view_rise(datum/storey_climb/C, later)
	return C.view_left(later)

/// Has the view rise with the player, who has begun to climb this tick.
/datum/free_view/proc/view_climbs(datum/storey_climb/C)
	climb_drawn = C
	view_storey = max(0, C.to_storey)
	raised_from = null // the next look works out anew what is cut away
	straight_angles = null
	straight_eye = straight_middle()
	var/list/angles = leg_angles(TRUE)
	run_planes(angles, leg_each(angles))
	straight_angles = null

/// Draws A, which is pulled along and has just begun its climb, at once: by the next look it would be well on its way.
/datum/free_view/proc/climb_along(atom/movable/A, list/angles, each)
	var/shape = way_drawn(A, TRUE) ? tilt_solid(A) : 0
	if (shape)
		var/list/fresh = list()
		var/list/gone = list()
		solid_look(A, shape, sides_seen(), solids, angles, each, list(), fresh, gone, FALSE)
		owner.images -= gone
		owner.images += fresh
	else if (shown[A] && shown[A][FREE_PIC_STANDS])
		raise_picture(A, shown[A], angles, each, list())

/// Runs picture I of something that is drawn in climb C through its matrices, one for each of angles, which are for where it ends.
/datum/free_view/proc/run_climbing(image/I, list/matrices, list/angles, each, datum/storey_climb/C)
	var/list/layers = null
	if (matrices.len == 1)
		each = C.steps_left(TRUE)
		layers = climb_layers(I, C, each)
	else
		layers = order_layers(I, angles, each)
		if (I.plane == TILT_PLANE)
			if (!layers)
				layers = list()
				for (var/k = 1 to matrices.len)
					layers += I.layer
			for (var/k = 1 to layers.len)
				layers[k] += C.order_storey(world.time - C.started + free_view_step_at(each, k - 1))
	var/list/lags = list()
	for (var/k = 1 to (matrices.len == 1 ? length(each) + 1 : matrices.len))
		lags += list(C.at(free_view_step_at(each, k - 1)))
	free_view_run(I, risen_matrices(I, matrices, angles, lags), each, null, null, layers)
	climb_fade(I, C)

/// Returns the matrices of picture I at every moment of lags, each of which is how far its thing is from where matrices, one for each of angles, have it: list(pixels east, north, up).
/datum/free_view/proc/risen_matrices(image/I, list/matrices, list/angles, list/lags)
	var/list/grounds = straight_grounds(angles)
	var/on_straight = straight && I.plane == TILT_PLANE
	var/list/ends = on_straight ? straight_matrices(I, matrices, grounds, 0, null) : matrices
	. = list()
	for (var/k = 1 to lags.len)
		var/n = min(k, ends.len)
		var/list/lag = lags[k]
		var/matrix/G = grounds[n]
		var/up = lag[3] * tip_of(n)
		var/matrix/at = matrix(ends[n])
		if (on_straight)
			var/list/off = free_view_screen_offset(lag[1], lag[2], quarter)
			at.Translate((G.a - 1) * off[1] + G.b * off[2], G.d * off[1] + (G.e - 1) * off[2] + up)
		else
			// The plane it is on is turned and squashed as the ground is.
			var/whole = G.a * G.e - G.b * G.d
			at.Translate(-G.b * up / whole, G.a * up / whole)
		. += at

/// Returns the layers of picture I now and after each of steps of climb C, which its thing is drawn in, while the view does not turn.
/datum/free_view/proc/climb_layers(image/I, datum/storey_climb/C, list/steps)
	var/turf/T = get_turf(I.loc)
	if (I.plane != TILT_PLANE || !T || !C.start)
		return null
	var/east = sin(depth_bearing)
	var/north = cos(depth_bearing)
	var/list/ends = C.order_ends((T.x - C.start.x) * east + (T.y - C.start.y) * north, -east, -north)
	. = list()
	for (var/k = 1 to steps.len + 1)
		var/when = world.time - C.started + free_view_step_at(steps, k - 1)
		if (when > C.time + 0.01)
			. += I.layer
		else
			. += I.layer + ends[when > ends[3] + 0.01 ? 2 : 1]

/// Fades picture I about the moment climb C turns, for a player who sees only one of the two storeys, or both with a floor between them.
/datum/free_view/proc/climb_fade(image/I, datum/storey_climb/C)
	var/from = C.fades_out
	var/to_ = C.fades_in
	if (!from && !to_)
		return
	if (from && to_ && owner.view_squash != 1 && !C.through)
		var/theirs = I.loc == owner.mob || C.leader == "\ref[owner.mob]" // whoever climbs sees themselves all the way, and what they pull
		from = theirs || climb_sees(C.start, C.from_storey)
		to_ = theirs || climb_sees(get_turf(I.loc), C.to_storey)
		if (from == to_)
			return
	storey_climb_fade_run(I, C, from, to_)

/// Returns whether the player sees who is on storey s of T.
/datum/free_view/proc/climb_sees(turf/T, s)
	var/own = storey_of(owner.mob)
	if (s == own)
		return TRUE
	if (s > own)
		return s > 0 && owner.mob.see_invisible >= storey_hide_level(s) && tilt_cut(T) > s
	return own > 0 && s >= 0 && storey_view_top(T, own) <= s
