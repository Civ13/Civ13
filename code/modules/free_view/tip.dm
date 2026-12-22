// Tipping between the flat view and the tilted one (tilt.dm) in one movement.
//
// While a view is tipped part of the way, the ground is squashed and everything raised by that part of their full measure, and the
// pictures are those of the tilted view. What a wall or roof looks like from straight above lies on top of it and fades as its
// sides grow, and the storeys over a player who is indoors fade in.

#define TIP_PIECE 0.7 // deciseconds between two steps of the movement, which the client joins
#define TIP_PIECES 12 // most steps of one: in a slow one more would show nothing, and every step of every picture costs the server time
#define TIP_COVER 0.5 // how far tipped the view is when the pictures from above are gone
#define TIP_FADE 1.7 // how much sooner than the movement the storeys above are whole
#define TIP_WAIT 20 // ticks to wait for the wider view at most

/datum/free_view
	var/tip_from = 1 // The tipping in hand: how far it was tipped when it began, 0 flat and 1 tilted,
	var/tip_to = 1 // how far it goes,
	var/tip_start = 0 // when it began
	var/tip_time = 0 // and how long it takes.
	var/tip_timer = null
	var/list/covers = list() // list(raised piece it lies on, its image), the flat pictures of walls and roofs

/// Tips this client's view to how far toward the tilted one: 0 is flat and 1 all the way. time: how long it takes. At 0 the flat view comes back, unless stay is set, for more movements to come.
/client/proc/tilt_tip(how_far, time = TIP_TIME, stay = FALSE)
	how_far = clamp(how_far, 0, 1)
	if (view_squash == 1)
		if (!how_far && !stay)
			return
		tilt_view(TRUE)
		if (view_squash == 1)
			return // not here
		free_view.tip_put(0)
	free_view?.tip_begin(how_far, time, stay)

/// Puts the view at how_far at once.
/datum/free_view/proc/tip_put(how_far)
	tip_end()
	tip_from = how_far
	tip_to = how_far
	cover_walls()
	draw()

/// Starts a movement to how_far, once the client has the wider view that a tilted screen shows.
/datum/free_view/proc/tip_begin(how_far, time, stay, waited = 0)
	if (tip_timer)
		deltimer(tip_timer)
		tip_timer = null
	var/datum/orbit_map_turn/T = owner?.orbit_map_turn
	if (T && T.view_pending() && waited < TIP_WAIT)
		tip_timer = addtimer(CALLBACK(src, PROC_REF(tip_begin), how_far, time, stay, waited + 1), world.tick_lag, TIMER_STOPPABLE)
		return
	if (!owner)
		return
	tip_from = tip_at(world.time)
	tip_to = how_far
	tip_start = world.time
	tip_time = max(time, world.tick_lag)
	cover_walls()
	tip_timer = addtimer(CALLBACK(src, PROC_REF(tip_done), stay), tip_time, TIMER_STOPPABLE)
	if (!leg_timer)
		start_leg(bearing_now()) // else the turn in hand goes on, and takes this along
	else
		draw()

/// The movement in hand has ended.
/datum/free_view/proc/tip_done(stay)
	tip_timer = null
	tip_time = 0
	if (tip_to == 1)
		clear_covers()
	else if (!tip_to && !stay)
		owner?.tilt_view(FALSE)

/// Forgets any movement: the view is all the way where it is.
/datum/free_view/proc/tip_end()
	if (tip_timer)
		deltimer(tip_timer)
		tip_timer = null
	tip_time = 0
	tip_from = 1
	tip_to = 1
	tips = null
	clear_covers()

/// Returns how far the view is tipped at a time: fast at first and soft at the end.
/datum/free_view/proc/tip_at(when)
	if (tip_time <= 0)
		return tip_to
	var/left = 1 - clamp((when - tip_start) / tip_time, 0, 1)
	return tip_to + (tip_from - tip_to) * left * left

/// Returns how much longer the movement in hand takes.
/datum/free_view/proc/tip_left()
	return tip_time > 0 ? max(0, tip_start + tip_time - world.time) : 0

/// Returns how many steps a leg with left deciseconds to go needs for the movement in hand.
/datum/free_view/proc/tip_pieces(left)
	return tip_left() ? min(TIP_PIECES, -round(-left / TIP_PIECE)) : 1

/// Works out how far the view is tipped at each of the pieces + 1 steps of the next left deciseconds.
/datum/free_view/proc/tip_samples(left, pieces)
	tips = null
	if (tip_to == 1 && !tip_left())
		return
	tips = list()
	for (var/k = 0 to pieces)
		tips += tip_at(world.time + (pieces ? left * k / pieces : 0))

/// Returns how far the view is tipped at step k of the leg in hand.
/datum/free_view/proc/tip_of(k)
	return tips ? tips[min(k, tips.len)] : 1

/// Returns how much of its height the ground is drawn at in step k of the leg in hand.
/datum/free_view/proc/squash_at(k)
	return tips ? 1 - (1 - owner.view_squash) * tips[min(k, tips.len)] : owner.view_squash

/// Returns how opaque what fades in is at each step of the leg in hand.
/datum/free_view/proc/tip_fade()
	. = list()
	for (var/tip in tips)
		. += round(255 * min(1, tip * TIP_FADE))

// ---- Walls and roofs from straight above ----

/// Lays the flat pictures of the walls, roofs and furniture in sight on the raised ones.
/datum/free_view/proc/cover_walls()
	if (covers.len || !owner)
		return
	var/list/fresh = list()
	for (var/turf/T as anything in raised)
		var/atom/wall = null
		for (var/list/piece in raised[T][2])
			if (piece[2] != "top" || !piece[7])
				continue
			var/image/under = piece[1]
			if (piece[5] == TILT_CREATURES)
				// The picture of a roof leaves the foot of the wall under it in sight.
				if (wall)
					fresh += cover(piece, lying_picture(wall)[1], under.layer + TILT_PART / 5)
				fresh += cover(piece, roof_cover(T), under.layer + TILT_PART / 4)
			else if (!piece[6])
				wall = under.loc
				if (wall && wall.icon)
					fresh += cover(piece, lying_picture(wall)[1], under.layer + TILT_PART / 4)
	var/list/furniture = list()
	for (var/atom/A as anything in shown)
		if (tilt_model(A))
			furniture += A
	for (var/atom/A as anything in furniture + solids)
		var/list/pieces = solids[A] ? solids[A][3] : null
		if (isturf(A) || (pieces && pieces.len && !pieces[1][8])) // or a door that its wall shows
			continue
		var/image/I = picture_of(A)
		I.dir = A.dir
		fresh += cover(list(null, null, 0, 0, 0, storey_of(A), null, null, tile_light(get_turf(A))), I, tilt_layer(A, storey_of(A), TILT_THINGS) + TILT_PART * 0.9, A)
	owner.images += fresh

/// Records flat picture I, which lies on piece or stands where A does, and returns it.
/datum/free_view/proc/cover(list/piece, image/I, layer, atom/A = null)
	if (!I)
		return null
	I.override = FALSE
	I.plane = TILT_PLANE
	I.layer = layer
	I.appearance_flags |= KEEP_TOGETHER
	I.color = tilt_lit(I.color, piece[9])
	covers += list(list(piece, I, A))
	return I

/// Returns the flat picture of the roof over T, or null when it has none.
/datum/free_view/proc/roof_cover(turf/T)
	var/obj/roof/R = locate() in T
	var/image/from = R?.roof_overlay
	if (!from)
		return null
	var/image/I = new /image/free_view_picture
	I.appearance = from.appearance
	I.icon = turned_ground_cut(from.icon, from.icon_state, SOUTH)
	I.icon_state = ""
	I.loc = T
	I.appearance_flags |= RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	return I

/// Returns how opaque the shapes of furniture are at each step of the leg in hand, while its flat picture fades.
/datum/free_view/proc/tip_shapes()
	. = list()
	for (var/tip in tips)
		. += round(255 * min(1, tip / TIP_COVER * 2))

/// Runs the flat pictures through angles, each lasting each, on the pieces they lie on.
/datum/free_view/proc/draw_covers(list/angles, each)
	if (!covers.len)
		return
	var/list/alphas = list()
	for (var/k = 1 to angles.len)
		alphas += round(255 * max(0, 1 - tip_of(k) / TIP_COVER))
	var/list/sets = list()
	var/list/upright = list()
	for (var/list/cover in covers)
		var/atom/A = cover[3]
		if (A)
			run_upright(cover[2], angles, each, 0, A.transform, upright, lift_of(A), alphas)
			continue
		var/list/piece = cover[1]
		var/list/M = sets["[piece[3]]"]
		if (!M)
			M = list()
			for (var/k = 1 to angles.len)
				var/matrix/laid = matrix()
				laid.Turn(-quarter)
				M += laid * tilt_matrix("top", angles[k], squash_at(k), piece[3] * tip_of(k), 0)
			sets["[piece[3]]"] = M
		run_shown(cover[2], M, angles, each, alphas)

/// Takes the flat pictures off the player.
/datum/free_view/proc/clear_covers()
	if (!covers.len)
		return
	if (owner)
		var/list/gone = list()
		for (var/list/cover in covers)
			gone += cover[2]
		owner.images -= gone
	covers = list()

#undef TIP_PIECE
#undef TIP_PIECES
#undef TIP_COVER
#undef TIP_FADE
#undef TIP_WAIT
