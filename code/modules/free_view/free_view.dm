// A view each player can turn to any angle, on land and indoors.
//
// How it is drawn: BYOND's own map rotation (client.dir) takes the nearest quarter, and the world's planes are turned by the
// 45 degrees or less left over. client.dir turns where things are but not the pictures on them, so the player is sent
// pictures of their own, in place of the things around them: what lies on the ground (standing.dm) turned back with the
// ground, what stands on it turned upright. Living people are drawn through their depth images (visibility/creature_depth.dm),
// which are live, so walking, dancing and clothes carry on. Nobody else's screen changes, and a view that is square to
// the north costs nothing.
//
// A turn is drawn by the client: each leg, up to the angle where the next quarter is nearer, is one animation of the planes
// and of every standing picture through the same angles. At the end of a leg the pictures, the map's rotation and the start
// of the next leg go out in one tick, so the ground lies where it did.
//
// On maps whose view turns with the vehicle underfoot every living body has one (follow.dm). A pod's rider keeps the pod's.

#define FREE_VIEW_RATE 6 // degrees a decisecond while a turn key is held
#define FREE_VIEW_PIECE 22.5 // most degrees in one straight tween: the corners of a turn cut inside its arc
#define FREE_VIEW_STRAIGHT_PIECE 22.5 // the same while standing pictures are drawn straight onto the screen (straight.dm), where free_view_between() keeps the ground in lockstep with them
#define FREE_VIEW_FILM_PIECE 5 // the same for a film camera, whose server may take its time
#define FREE_VIEW_LOOK 3 // deciseconds between looks over the things around a turned view
#define FREE_VIEW_COAST 4 // degrees a turn runs on once its key is let go
#define FREE_VIEW_HOLD_MAX 300 // deciseconds a turn key can be held for, should its release never arrive
// How a thing is drawn on a turned screen (way_drawn()).
#define FREE_VIEW_LYING_MAX 4000 // finished looks of lying pictures kept before starting afresh
#define FREE_VIEW_REORDER 5 // degrees a view turns before the order of standing things is worked out again,
#define FREE_VIEW_DRIFT 6 // and tiles its middle moves
#define FREE_VIEW_DEPTH_TILES 64 // rows of tiles that order covers: more than a screen
#define FREE_VIEW_AHEAD 200 // most different things whose turned pictures are sent before a turn
#define FREE_VIEW_DEPTH 0.0005 // layers from the back of a screen to its front, between things on the same layer
// Places in a picture's record (free_view.shown).

/client/var/tmp/datum/free_view/free_view = null

/// Returns the bearing at the top of this client's screen, in degrees clockwise from north, part way through a turn too.
/client/proc/view_angle()
	if (free_view)
		return free_view.bearing_now()
	var/turned = orbit_map_turn ? orbit_map_turn.angle_now() : 0
	return orbit_heading_normal(dir2angle(dir) - turned)

/// Returns TRUE while this client's view is turned off north, however little.
/client/proc/view_turned()
	return free_view || dir != NORTH

/// Returns how far down a screen whose top is at bearing the middle of A's tile lies, in tiles: larger is nearer the viewer.
/proc/view_depth_key(atom/A, bearing)
	return -(A.x * sin(bearing) + A.y * cos(bearing))

/// Returns the bearing of the quarter nearest to bearing: 0, 90, 180 or 270.
/proc/free_view_quarter(bearing)
	return (round(orbit_heading_normal(bearing) / 90 + 0.5) % 4) * 90

/// Returns a world offset of (x, y) pixels as list(right, up) on a screen turned to a quarter, exactly.
/proc/free_view_screen_offset(x, y, quarter)
	switch (quarter)
		if (90)
			return list(-y, x)
		if (180)
			return list(-x, -y)
		if (270)
			return list(y, -x)
	return list(x, y)

/// Returns the matrix that keeps a standing picture upright on a map drawn turned off its quarter by off degrees and then squashed to squash of its height: turned back by the same, about its foot, which is rise pixels under its middle. lift is how far up the screen it is raised. own is the thing's own transform.
/proc/free_view_upright(off, rise = 0, matrix/own = null, squash = 1, lift = 0)
	var/matrix/M = own ? matrix(own) : matrix()
	if (squash != 1)
		M.Scale(1, 1 / squash)
	if (off)
		M.Turn(off)
	var/up = (rise + lift) / squash
	if (up || rise)
		M.Translate(up * sin(off), up * cos(off) - rise)
	return M

// ---- One player's turned view ----
/datum/free_view
	var/client/owner = null // holder
	var/quarter = 0 // the bearing client.dir shows
	var/turn_from = 0 // The leg in hand: the bearing it began at,
	var/turn_to = 0 // where it ends,
	var/turn_start = 0 // when it began
	var/turn_time = 0 // and how long it takes.
	var/goal = 0 // The bearing the whole turn ends at; it runs past 360 or below 0 on the way.
	var/rate = FREE_VIEW_RATE
	var/leg_timer = null
	var/look_timer = null
	var/list/shown = list() // thing = list(FREE_PIC_...), the pictures sent
	var/list/creatures = list() // creature = this player's own depth image of it
	var/list/lifts = list() // creature = how far up the screen its image was put
	var/list/planes = list() // the plane masters turned
	var/turf/centre = null
	var/list/others = list() // thing = TRUE where another system draws its own picture in place of it for this player, or hides it from them
	var/list/roofs = list() // roof picture = this player's copy of it, turned to lie as the roof does
	var/list/texts = list() // speech and alerts over things = TRUE, kept upright
	var/depth_bearing = 0 // The bearing the order of standing things was last worked out for,
	var/depth_zero = 0 // and the depth of the view's middle then, which the order is counted from.
	var/looks = 0 // looks taken so far
	var/images_seen = 0 // how many pictures the player had after the last one
	var/list/settled = list() // tile = list(thing on it = its look when it was last gone over); until the tile's turn comes again only what looks different is
	var/settled_for = null // what those looks were taken for (settled_key()), or null to go over everything next time
	var/settled_seen = 0 // sides_seen() when settled was last updated
	var/list/tiles_cached = null // cached tiles_round() when back == 0
	var/list/tiles_cached_areas = null // cached area set for tiles_cached
	var/turf/tiles_cached_centre = null
	var/tiles_cached_reach = 0
	var/waiting = 0 // looks left for the wider view the turned corners need
	var/held = 0 // The way a held key turns the view: 1 clockwise, -1 anticlockwise.
	var/held_until = 0
	var/list/tips = null // for each of leg_angles(), how far the view is tipped from flat to tilted, or null when it is tipped all the way (tip.dm)

/datum/free_view/New(client/C)
	..()
	owner = C
	look_timer = addtimer(CALLBACK(src, PROC_REF(look_over)), FREE_VIEW_LOOK, TIMER_LOOP | TIMER_STOPPABLE)

/datum/free_view/Destroy()
	if (follow)
		follow = FALSE
		free_view_following--
	walk_turned()
	drop_north()
	if (leg_timer)
		deltimer(leg_timer)
		leg_timer = null
	if (look_timer)
		deltimer(look_timer)
		look_timer = null
	tip_end()
	clear_pictures()
	clear_hills()
	hall_look(0)
	for (var/image/I in texts)
		animate(I, transform = matrix(), time = 0, flags = ANIMATION_PARALLEL)
	texts = null
	straight_end()
	planes = null
	if (owner && person_sources.len)
		for (var/mob/M in person_sources)
			if (!QDELETED(M))
				M.limbs_left_between(owner.ckey)
		person_sources.Cut()
	creatures = null
	frustum_tile_in = null
	frustum_culled = null
	frustum_vecs = null
	frustum_key = null
	var/client/C = owner
	owner = null
	centre = null
	if (C)
		if (C.free_view == src)
			C.free_view = null
		if (istype(C.orbit_map_turn, /datum/orbit_map_turn/free))
			var/datum/orbit_map_turn/T = C.orbit_map_turn
			C.orbit_map_turn = null
			qdel(T)
		C.creature_depth_refresh()
		C.camera_align_update()
		// The lit trees come back.
		C.los_dirty = TRUE
		C.reconcile_geometric_los()
	return ..()

/// Returns the bearing at the top of the screen now. The client began its animation as late as it will get any answer to this, so the two agree.
/datum/free_view/proc/bearing_now()
	if (turn_time <= 0 || world.time >= turn_start + turn_time)
		return orbit_heading_normal(turn_to)
	if (swing)
		return orbit_heading_normal(turn_from + (turn_to - turn_from) * swing_share(world.time - turn_start))
	return orbit_heading_normal(turn_from + (turn_to - turn_from) * (world.time - turn_start) / turn_time)

/// Returns how far the map is drawn turned off its quarter for bearing.
/datum/free_view/proc/off_quarter(bearing)
	return flat() ? 0 : orbit_map_turn_fold(bearing - quarter)

/// Returns TRUE while only whole quarters can be drawn: the screen is being arranged.
/datum/free_view/proc/flat()
	return owner && owner.hud_edit_mode

/// Turns the view by degrees (clockwise is positive: the bearing at the top grows) from where it is, at speed degrees a decisecond.
/datum/free_view/proc/turn_by(degrees, speed = FREE_VIEW_RATE)
	var/now = bearing_now()
	goal = now + degrees
	rate = speed
	start_leg(now)

/// Turns the view the short way to bearing.
/datum/free_view/proc/turn_to(bearing, speed = FREE_VIEW_RATE)
	turn_by(orbit_map_turn_fold(bearing - bearing_now()), speed)

/// Stops a turn where it has got to, running on a little.
/datum/free_view/proc/stop()
	held = 0
	if (turn_time <= 0)
		return
	var/left = goal - (turn_from + (turn_to - turn_from) * min(1, (world.time - turn_start) / turn_time))
	turn_by(clamp(left, -FREE_VIEW_COAST, FREE_VIEW_COAST), rate / 2)

/// Begins the next leg of the turn from bearing now: as far as the goal, or to where another quarter is nearer. In a tilted view also only to the middle of a quarter: past it other sides of everything show.
/datum/free_view/proc/start_leg(now)
	if (leg_timer)
		deltimer(leg_timer)
		leg_timer = null
	if (!owner)
		return
	swing = null
	pivot_update()
	var/datum/orbit_map_turn/free/T = owner.orbit_map_turn
	if (!istype(T))
		T = new(owner)
		owner.orbit_map_turn = T
	T.update()
	if (goal != now && !planes.len && !waiting)
		T.send_ahead(turned_ahead())
	if (goal != now && !planes.len && T.view_pending() && waiting < 20)
		// The first turn waits for the wider view, or the turned corners would be black.
		waiting++
		turn_from = now
		turn_to = now
		turn_time = 0
		leg_timer = addtimer(CALLBACK(src, PROC_REF(start_leg), now), world.tick_lag, TIMER_STOPPABLE)
		return
	waiting = 20
	if (!planes.len)
		centre = get_turf(owner.eye)
		if (centre)
			depth_update(now)
			hill_rebase()
		creature_depth_update() // people are drawn upright from the first frame, not from its next pass
	var/way = sign(goal - now)
	var/off = orbit_map_turn_fold(now - quarter)
	var/crossing = abs(off) >= 45 && way && sign(off) == way || abs(off) > 45.01
	if (crossing)
		quarter = orbit_heading_normal(quarter + 90 * sign(off))
		off = orbit_map_turn_fold(now - quarter)
	var/most = owner.view_squash != 1 && off * way < -0.01 ? 0 : 45
	var/end = goal
	if (way > 0)
		end = min(goal, now + most - off)
	else if (way < 0)
		end = max(goal, now - most - off)
	turn_from = now
	turn_to = end
	turn_start = world.time
	turn_time = way ? max(world.tick_lag, round(abs(end - now) / max(rate, 0.1), world.tick_lag)) : tip_left()
	leg_nodes = null
	if (crossing)
		cross(quarter)
	else if (way && looked_sides && looked_sides != leg_sides())
		// What this leg shows and cuts away is made before it begins. Pieces made while it runs are late by whatever the server and the client are behind.
		run_later = TRUE
		look_over()
		run_later = FALSE
	if (!owner)
		return
	draw()
	owner.camera_align_apply()
	if (!turn_time)
		if (!off && !quarter && owner.view_squash == 1 && !follow)
			qdel(src)
		else if (person_turning)
			aim_people()
		return
	leg_timer = addtimer(CALLBACK(src, PROC_REF(next_leg)), turn_time, TIMER_STOPPABLE)

/// The leg in hand has ended.
/datum/free_view/proc/next_leg()
	leg_timer = null
	if (!owner)
		return
	if (held && (world.time >= held_until || !owner.mob))
		stop()
		return
	var/now = turn_to
	if (held)
		goal = now + held * 180
	start_leg(now)

/datum/free_view/var/run_later = FALSE // whether pictures made now need no place on the screen yet, because draw() comes next

/// Gives the map's own rotation to the quarter next, and makes the pictures for it. The caller applies the rotation with the rest of its drawing.
/datum/free_view/proc/cross(next)
	quarter = next
	clear_pictures(TRUE)
	owner.camera_align_update(FALSE)
	run_later = TRUE
	look_over(TRUE)
	run_later = FALSE
	if (!owner) // they left meanwhile
		return
	if (tip_left() || tip_to < 1)
		cover_walls()
	person_busy = FALSE // everybody at once, or the client would turn their old pictures
	person_way = null
	dance_viewed_at = -1
	owner.creature_depth_refresh()
	for (var/mob/living/human/H in creatures)
		if (H.dance_rig)
			H.dance_rig.sync_viewed_rigs()

/// Draws the leg in hand on the planes and on everything that stands.
/datum/free_view/proc/draw()
	leg_nodes = null
	var/datum/orbit_map_turn/free/T = owner.orbit_map_turn
	planes = istype(T) ? T.turned_planes(-off_quarter(turn_to), turn_time) : list()
	var/list/angles = leg_angles()
	order_begin(angles)
	straight_begin(angles)
	var/each = leg_each(angles)
	if (angles.len > 1 && !swing && !tips)
		leg_nodes = angles
		leg_nodes_at = world.time
		leg_nodes_each = each
	run_planes(angles, each)
	var/list/sets = upright_sets_for(angles)
	for (var/atom/A in shown)
		var/list/pic = shown[A]
		if (pic[FREE_PIC_STANDS])
			run_picture(A, pic, angles, each, sets)
	for (var/mob/M in creatures)
		run_creature(M, creatures[M], angles, each, sets)
	for (var/image/I in texts)
		run_text(I, angles, each)
	draw_raised(angles, each)
	draw_hills(angles, each)
	beams_draw(angles, each)
	draw_north(angles, each)
	order_shift = null

/// Returns the angles off the quarter that the rest of the leg in hand passes through, from now to its end; only one when nothing turns. even: with as much time from each to the next.
/datum/free_view/proc/leg_angles(even = FALSE)
	var/end = off_quarter(turn_to)
	if (turn_time <= 0 || world.time >= turn_start + turn_time || flat())
		swing_done = null
		tip_samples(0, 0)
		return list(end)
	if (swing)
		return swing_angles()
	if (leg_nodes && !even && !tip_left())
		return leg_rest()
	var/begin = end - (turn_to - turn_from) * (1 - (world.time - turn_start) / turn_time)
	var/left = turn_start + turn_time - world.time
	var/piece = owner.film_camera ? FREE_VIEW_FILM_PIECE : straight_fits() ? FREE_VIEW_STRAIGHT_PIECE : FREE_VIEW_PIECE
	var/pieces = max(1, -round(-abs(end - begin) / piece), tip_pieces(left))
	tip_samples(left, pieces)
	. = list()
	for (var/k = 0 to pieces)
		. += begin + (end - begin) * k / pieces

/// Turns picture pic of A, which stands, upright through angles, each lasting each.
/datum/free_view/proc/run_picture(atom/A, list/pic, list/angles, each, list/sets)
	if (run_later)
		return
	if (pic[FREE_PIC_MODEL])
		run_model(A, pic, angles, each, sets)
	else
		run_upright(pic[FREE_PIC_IMAGE], angles, each, pic[FREE_PIC_RISE], stood(A), sets, lift_of(A))

/// Does that for picture pic of A where A stands now, and notes the tile.
/datum/free_view/proc/raise_picture(atom/A, list/pic, list/angles, each, list/sets)
	run_picture(A, pic, angles, each, sets)
	if (pic.len < FREE_PIC_AT)
		pic.len = FREE_PIC_AT
	pic[FREE_PIC_AT] = A.loc

/// Turns picture I upright through angles, each lasting each. sets keeps the matrices, which every picture with the same foot shares: made one by one they took most of a turn's time.
/datum/free_view/proc/run_upright(image/I, list/angles, each, rise, matrix/own, list/sets, lift = 0, list/alphas = null, list/states = null)
	var/plain = !own || (own.a == 1 && !own.b && !own.c && !own.d && own.e == 1 && !own.f)
	var/key = "[rise],[lift]"
	var/list/M = plain ? sets[key] : null
	if (!M)
		M = list()
		for (var/k = 1 to angles.len)
			M += free_view_upright(angles[k], rise, plain ? null : own, squash_at(k), lift * tip_of(k))
		if (plain)
			sets[key] = M
	run_shown(I, M, angles, each, alphas || (tips && I.loc && civ_storey_fast(I.loc) > view_storey ? tip_fade() : null), states)

/// Keeps text I over something upright through angles, each lasting each, beside whatever else moves or fades it.
/datum/free_view/proc/run_text(image/I, list/angles, each)
	// Text is on a plane that isn't bent, so it is raised for the hill also where who says it isn't.
	var/lift = I.loc ? lift_of(I.loc) + ground_of(I.loc) - hill_lift(I.loc) : 0
	var/rise = 0
	if (istype(I, /image/map_mark))
		rise = I.pixel_z
	animate(I, transform = free_view_upright(angles[1], rise, null, squash_at(1), lift * tip_of(1)), time = 0, flags = ANIMATION_PARALLEL)
	for (var/k = 2 to angles.len)
		animate(transform = free_view_upright(angles[k], rise, null, squash_at(k), lift * tip_of(k)), time = free_view_step_at(each, k - 1) - free_view_step_at(each, k - 2))

/// Takes up text I, just sent to the player, from its first frame.
/datum/free_view/proc/stand_text(image/I)
	texts[I] = TRUE
	var/list/angles = leg_angles()
	run_text(I, angles, leg_each(angles))

/// Puts a screen object or picture at the first matrix and runs it through the rest, each lasting each. alphas: how opaque it is at each of them. states: its icon_state at the first, then the same number for each step.
/proc/free_view_run(thing, list/matrices, each, list/alphas = null, list/states = null, list/layers = null)
	var/const_each = isnum(each)
	var/first = const_each ? each : free_view_step_time(each, 1)
	if (istype(thing, /image))
		var/image/I = thing
		I.transform = matrices[1]
		if (states)
			I.icon_state = states[1]
			if (alphas)
				I.alpha = alphas[1]
			var/clear = I.alpha
			var/layer = I.layer
			if (layers)
				I.layer = layers[1]
				layer = layers[1]
			var/parts = matrices.len > 1 ? (states.len - 1) / (matrices.len - 1) : 0
			var/n = 1
			for (var/k = 2 to matrices.len)
				var/matrix/begin = matrices[k - 1]
				var/matrix/end = matrices[k]
				var/clear_from = clear
				var/layer_from = layer
				var/time = (const_each ? each : free_view_step_time(each, k - 1)) / parts
				for (var/part = 1 to parts)
					var/done = part / parts
					if (alphas)
						clear = clear_from + (alphas[k] - clear_from) * done
					if (layers)
						layer = layer_from + (layers[k] - layer_from) * done
					var/matrix/M = end
					if (part < parts)
						M = matrix(begin.a + (end.a - begin.a) * done, begin.b + (end.b - begin.b) * done, begin.c + (end.c - begin.c) * done, begin.d + (end.d - begin.d) * done, begin.e + (end.e - begin.e) * done, begin.f + (end.f - begin.f) * done)
					n++
					if (n == 2)
						animate(I, transform = M, icon_state = states[n], alpha = clear, layer = layer, time = time)
					else
						animate(transform = M, icon_state = states[n], alpha = clear, layer = layer, time = time)
			return
		if (alphas)
			I.alpha = alphas[1]
		if (matrices.len < 2)
			return
		if (layers)
			I.layer = layers[1]
			if (alphas)
				animate(I, transform = matrices[2], alpha = alphas[2], layer = layers[2], time = first)
				for (var/k = 3 to matrices.len)
					animate(transform = matrices[k], alpha = alphas[k], layer = layers[k], time = const_each ? each : free_view_step_time(each, k - 1))
				return
			animate(I, transform = matrices[2], layer = layers[2], time = first)
			for (var/k = 3 to matrices.len)
				animate(transform = matrices[k], layer = layers[k], time = const_each ? each : free_view_step_time(each, k - 1))
			return
		if (alphas)
			animate(I, transform = matrices[2], alpha = alphas[2], time = first)
			for (var/k = 3 to matrices.len)
				animate(transform = matrices[k], alpha = alphas[k], time = const_each ? each : free_view_step_time(each, k - 1))
			return
		animate(I, transform = matrices[2], time = first)
		for (var/k = 3 to matrices.len)
			animate(transform = matrices[k], time = const_each ? each : free_view_step_time(each, k - 1))
		return
	thing:transform = matrices[1]
	if (states)
		// A picture for every side (models.dm). There can be several to a step, which is cut in as many parts.
		thing:icon_state = states[1]
		if (alphas)
			thing:alpha = alphas[1]
		var/clear = thing:alpha
		var/layer = thing:layer
		if (layers)
			thing:layer = layers[1]
			layer = layers[1]
		var/parts = matrices.len > 1 ? (states.len - 1) / (matrices.len - 1) : 0
		var/n = 1
		for (var/k = 2 to matrices.len)
			var/matrix/begin = matrices[k - 1]
			var/matrix/end = matrices[k]
			var/clear_from = clear
			var/layer_from = layer
			var/time = (const_each ? each : free_view_step_time(each, k - 1)) / parts
			for (var/part = 1 to parts)
				var/done = part / parts
				if (alphas)
					clear = clear_from + (alphas[k] - clear_from) * done
				if (layers)
					layer = layer_from + (layers[k] - layer_from) * done
				var/matrix/M = end
				if (part < parts)
					M = matrix(begin.a + (end.a - begin.a) * done, begin.b + (end.b - begin.b) * done, begin.c + (end.c - begin.c) * done, begin.d + (end.d - begin.d) * done, begin.e + (end.e - begin.e) * done, begin.f + (end.f - begin.f) * done)
				n++
				if (n == 2)
					animate(thing, transform = M, icon_state = states[n], alpha = clear, layer = layer, time = time)
				else
					animate(transform = M, icon_state = states[n], alpha = clear, layer = layer, time = time)
		return
	if (alphas)
		thing:alpha = alphas[1]
	if (matrices.len < 2)
		return
	if (layers)
		thing:layer = layers[1]
		if (alphas)
			animate(thing, transform = matrices[2], alpha = alphas[2], layer = layers[2], time = first)
			for (var/k = 3 to matrices.len)
				animate(transform = matrices[k], alpha = alphas[k], layer = layers[k], time = const_each ? each : free_view_step_time(each, k - 1))
			return
		animate(thing, transform = matrices[2], layer = layers[2], time = first)
		for (var/k = 3 to matrices.len)
			animate(transform = matrices[k], layer = layers[k], time = const_each ? each : free_view_step_time(each, k - 1))
		return
	if (alphas)
		animate(thing, transform = matrices[2], alpha = alphas[2], time = first)
		for (var/k = 3 to matrices.len)
			animate(transform = matrices[k], alpha = alphas[k], time = const_each ? each : free_view_step_time(each, k - 1))
		return
	animate(thing, transform = matrices[2], time = first)
	for (var/k = 3 to matrices.len)
		animate(transform = matrices[k], time = const_each ? each : free_view_step_time(each, k - 1))

// ---- The pictures ----
/// A picture of a thing sent to one player by their turned view.
/image/free_view_picture
	var/turns = FALSE // TRUE for one made for the quarter the map had then
	var/icon_dx = null // half of (icon width - 32), lazily cached to avoid free_view_icon_size() on every draw()
	var/icon_dy = null

/// Takes every picture off the player, or with crossing only those made for the quarter the map leaves: most of what stands looks the same from all four.
/datum/free_view/proc/clear_pictures(crossing = FALSE)
	var/list/kept = list()
	if (owner && (shown.len || repaint.len))
		var/list/gone = list()
		for (var/atom/A as anything in repaint)
			gone += repaint[A]
		repaint = list()
		for (var/atom/A as anything in shown)
			var/list/pic = shown[A]
			if (crossing && pic[FREE_PIC_STANDS] && (!pic[FREE_PIC_MODEL] || !order_is_wide(A)))
				var/image/free_view_picture/I = pic[FREE_PIC_IMAGE]
				if (!I.turns)
					kept[A] = pic
					continue
			if (crossing && !pic[FREE_PIC_STANDS] && pic[FREE_PIC_LOOK] != FREE_PIC_NONE && !A.view_flies())
				repaint[A] = pic[FREE_PIC_IMAGE]
				continue
			gone += pic[FREE_PIC_IMAGE]
		owner.images -= gone
	shown = kept
	upright_sets_angles = null
	clear_raised(crossing)
	fades_clear(kept)
	settled = list()
	if (frustum_culled)
		frustum_culled.Cut()
	beams_update()
	vehicles_clear()
	roofs_update(list())
	clear_ground()

/// Returns a copy of roof picture R cut to its one direction, which can be turned.
/datum/free_view/proc/roof_copy(image/R)
	var/image/I = new
	// A tilted view raises the roof itself (tilt.dm): this one only takes the flat picture's place.
	if (owner.view_squash != 1)
		return I
	I.appearance = R.appearance
	I.icon = turned_ground_cut(R.icon, R.icon_state, SOUTH)
	I.icon_state = ""
	return I

/// Shows the player their turned copies of the roof pictures in near, in place of the roofs' own, and gives back the rest. Without near, only takes off the copies of roofs no longer to be seen.
/datum/free_view/proc/roofs_update(list/near = null)
	if (!owner || (!length(near) && !roofs.len))
		return
	var/list/hidden = null
	var/list/lifted = null
	if (ishuman(owner.mob))
		var/mob/living/human/H = owner.mob
		hidden = H.roofs_hidden
		lifted = H.rock_roofs_lifted
	var/list/had = list()
	for (var/image/R in (near ? near & owner.images : null))
		had[R] = TRUE
	var/list/own = list() // roof pictures the copies stand in for
	var/list/back = list()
	var/list/gone = list()
	var/list/fresh = list()
	for (var/image/R in (near || roofs))
		if ((hidden && hidden[R]) || (lifted && lifted[R]) || !(roofs[R] || had[R]))
			continue
		var/list/copy = roofs[R]
		if (!copy || copy[2] != R.appearance)
			if (copy)
				gone += copy[1]
			var/image/I = roof_copy(R)
			I.loc = R.loc
			var/matrix/T = matrix()
			T.Turn(-quarter)
			I.transform = T
			fresh += I
			copy = list(I, R.appearance)
		own[R] = copy
	for (var/image/R in roofs)
		if (own[R])
			continue
		gone += roofs[R][1]
		if (!QDELETED(R.loc) && !(hidden && hidden[R]) && !(lifted && lifted[R]))
			back += R
	owner.images -= gone + own
	owner.images += fresh + back
	roofs = own

/// Brings the pictures in line with what is around the player: new things, changed ones and those left behind. Runs while the view is turned.
/datum/free_view/proc/look_over(crossing = FALSE)
	if (!owner || !owner.mob)
		if (!owner)
			qdel(src)
		return
	if (!free_view_allowed(owner))
		qdel(src)
		return
	centre = get_turf(owner.eye)
	if (!centre)
		return
	fades_sweep()
	climb_ends_sweep()
	if (!straight && planes.len && straight_fits())
		draw()
	if (held && world.time >= held_until)
		stop()
	if (!crossing)
		follow_update()
	if (hill_rebase())
		// Every height is counted from another level now.
		clear_pictures()
		crossing = TRUE
		draw()
	var/datum/orbit_map_turn/free/T = owner.orbit_map_turn
	if (istype(T))
		T.update() // a scope or another window size changes what must be covered
		if (!owner) // it asks the client for its size, and they may leave before they answer
			return
	owner.sync_weather_planes()
	var/turning = turn_time > 0 && world.time < turn_start + turn_time
	var/off = off_quarter(bearing_now())
	var/tilted = owner.view_squash != 1
	if (!quarter && !off && !turning && !tilted)
		if (!crossing && !leg_timer)
			clear_pictures()
		return
	var/leaning = !!(off || turning || crossing || tilted)
	// The player sees a rectangle of their own view's size, turned: a circle round its corners.
	var/list/size = getviewsize(owner.shown_view())
	reach = round(sqrt(size[1] * size[1] + size[2] * size[2] / owner.view_squash ** 2) / 2) + 2
	var/list/angles = leg_angles()
	var/each = leg_each(angles)
	var/bearing = quarter + off
	look_bearing = bearing
	var/back = tilted ? tilt_behind() : 0
	frustum_prepare(angles, back, size, T)
	aim_people()
	// While a tilted view turns, the order is part of the movement (order.dm).
	var/reorder = turning && tilted ? FALSE : depth_update(bearing)
	if (reorder)
		for (var/mob/M in creatures)
			creature_picture(M)
	else if (!turning)
		riders_look()
	if (!looks++)
		process_faction_hud(owner.mob) // the badges shown so far are not turned (passing.dm)
	var/list/tiles = tiles_round(reach, back, list(bearing) | (quarter + angles[1]) | (quarter + angles[angles.len]))
	if (back)
		reach = max(sent_map())
	// Walls and roofs change little: they are gone over again when the player moves or crosses, when cuts shift while turning, and otherwise periodically.
	var/raising = tilted && (crossing || reorder || centre != raised_from || !(looks % (turning ? 12 : 6)) || own_storey() != view_storey)
	if (raising || (tilted && turning))
		if (centre != raised_from)
			settled_for = null // other walls are cut away now, and what hangs on them with those
		raised_from = centre
		if (look_cut(tiles, bearing))
			angles = leg_angles()
			each = leg_each(angles)
		if (cuts_moved)
			raising = TRUE
	// Another system's new pictures change how many there are; the rest wait for periodic rescan, though not the one that goes over walls and roofs.
	if (crossing || looks % 6 == 1 || owner.images.len != images_seen)
		others = other_pictures()
	var/list/sets = upright_sets_for(angles)
	var/list/rsets = tilted ? raised_sets_for(angles) : sets
	var/list/kept = list()
	var/list/fresh = list()
	var/list/ways = list() // looks to send ahead of a vehicle's next turn
	var/list/gone = list()
	var/list/hidden = owner.los_presenter ? owner.los_presenter.images : list()
	var/list/never = free_view_never(tilted)
	var/list/shown_mobs = owner.creature_depth_shown
	if (tilted)
		look_light()
		vehicle_roofs_note()
	var/list/roofs_near = list()
	var/list/areas = list()
	var/list/solid = list()
	var/seen = tilted ? sides_seen() : 0
	looked_sides = tilted ? leg_sides() : null
	// Most of a scene is the same as a moment ago: every look checks every atom's appearance against settled, and audits rows in rotation.
	// While turning within one leg, cuts_moved already clears settled_for when visibility changes, so unchanged tiles can still reuse settled.
	var/settling = settled_key(leaning)
	lowered_look(tilted)
	var/quick = !crossing && !reorder && settling == settled_for && (!turning || !back)
	var/seen_changed = seen != settled_seen
	if (!quick)
		settled = list()
		if (frustum_culled)
			frustum_culled.Cut()
	settled_for = settling
	settled_seen = seen
	var/row_mod = turning ? 9 : 6
	var/list/piled = owner.item_pile_images
	if (leaning)
		if (!back && tiles == tiles_cached && tiles_cached_areas)
			areas = tiles_cached_areas
		else
			for (var/turf/T2 as anything in tiles)
				areas[T2.loc] = TRUE // for the rain and snow they draw
			if (!back && tiles == tiles_cached)
				tiles_cached_areas = areas
	var/mob/living/human/view_human = ishuman(owner.mob) ? owner.mob : null
	var/list/loft_blanked = view_human ? view_human.loft_under_blanks : null
	var/has_fades_lo = fades.len > 0
	for (var/turf/at as anything in tiles)
		var/at_in_frustum = TRUE
		if (frustum_active && !swing_tiles[at] && !leaning_tiles[at])
			var/cached_in = frustum_tile_in[at]
			if (isnull(cached_in))
				cached_in = frustum_in(at.x, at.y, 0)
				frustum_tile_in[at] = cached_in
			at_in_frustum = cached_in
		var/list/here = at.contents
		if (!at_in_frustum)
			settled -= at
			if (quick && !has_fades_lo && (at.y + looks) % row_mod && frustum_culled[at] == here.len + 1)
				continue
		var/list/same = at_in_frustum && quick && (at.y + looks) % row_mod ? settled[at] : null
		var/list/note = null
		if (at_in_frustum && !same)
			note = list()
			settled[at] = note
		var/culled_clean = !at_in_frustum
		var/floor_covered = FALSE
		var/check_turf = at_in_frustum && (quarter || (tilted && istype(at, /turf/floor/trench)))
		for (var/atom/A as anything in here)
			if ((quarter || tilted) && isobj(A) && istype(A, /obj/roof))
				var/obj/roof/R = A
				if (R.roof_overlay)
					roofs_near += R.roof_overlay
					culled_clean = FALSE
			// What is out of sight or never drawn is most of what is here: passed over before the closer look.
			if (hidden[A] || never[A.type] || kept[A] || solid[A] || (shown_mobs && shown_mobs[A]))
				continue
			if (!at_in_frustum)
				var/atom/movable/FAM = ismovable(A) ? A : null
				if (!A.view_beam() && !(FAM && (FAM.bound_width > 32 || FAM.bound_height > 32)) && (!A.opacity || !root_tree_family(A)))
					var/a_st = tilted ? civ_storey_fast(A) : 0
					if (a_st <= 0 || !frustum_in(at.x, at.y, (a_st + 1) * TILT_STOREY / (32 * owner.view_squash)))
						if (!has_fades_lo || (!shown[A] && !solids[A]))
							continue
				culled_clean = FALSE
			if (others[A])
				if (tilted)
					let_leave(A, at, kept, solid) // what goes with its storey is blanked by hall_hide()
				continue
			if (!floor_covered && quarter && istype(A, /obj/covers) && A.alpha == 255 && !A.invisibility && !A.density && !(loft_blanked && loft_blanked[A]) && A.view_covers_floor())
				floor_covered = TRUE
			if (same && (!seen_changed || !solids[A]) && same[A] == A.appearance && (!piled || !piled[A]))
				var/list/srec = solids[A]
				if (srec)
					solid[A] = srec
				var/list/shrec = shown[A]
				if (shrec)
					kept[A] = shrec
					if (tilted && shrec[FREE_PIC_STANDS] && !lights[at])
						relight(A, shrec, at)
				continue
			if (note && !ismob(A)) // whether people are drawn here goes by their depth images
				note[A] = A.appearance
			var/way = way_drawn(A, leaning)
			if (!way)
				if (tilted)
					let_leave(A, at, kept, solid)
				continue
			if (fades.len)
				let_stay(A)
			var/shape = tilted ? tilt_solid(A) : 0
			if (shape && (shape == TILT_SHAPE_CAR || !under_vehicle_roof(A)))
				solid_look(A, shape, seen, solid, angles, each, rsets, fresh, gone, reorder)
				if (shape != TILT_SHAPE_CAR || !car_opened(A)) // the floor of a car somebody sees into is turned, and has its wheels taken off
					continue
			var/list/had = shown[A]
			if (tilted)
				if (floor_up(A))
					continue // with the walls and upper floors
				if (left_out(A, at))
					if (had && let_leave(A, at, kept, solid))
						continue
					if (!had || had[FREE_PIC_LOOK] != FREE_PIC_NONE)
						if (had)
							gone += had[FREE_PIC_IMAGE]
						had = list(blank_piece(A)[1], FREE_PIC_NONE, A.dir, FALSE, 0, null)
						fresh += had[FREE_PIC_IMAGE]
						if (A.view_beam())
							lamps_due += A
					kept[A] = had
					continue
			var/stands = way == FREE_VIEW_STANDS
			// What only leaned or swung since its picture was made still suits it (lying.dm). One forgotten on purpose is made again.
			if (had && !stands && !had[FREE_PIC_STANDS] && had[FREE_PIC_LOOK] && had[FREE_PIC_LOOK] != FREE_PIC_NONE && had[FREE_PIC_LOOK] != A.appearance && had[FREE_PIC_DIR] == A.dir && lying_same(A, had[FREE_PIC_IMAGE]))
				had[FREE_PIC_LOOK] = A.appearance
			if (had && had[FREE_PIC_LOOK] == A.appearance && had[FREE_PIC_DIR] == A.dir)
				kept[A] = had
				if (stands && (reorder || tilted))
					var/image/I = had[FREE_PIC_IMAGE]
					if (reorder)
						I.layer = tilted ? standing_layer(A) : depth_layer(A)
					if (tilted)
						relight(A, had, at)
					if (!isnull(ground_base) && (had.len < FREE_PIC_AT || had[FREE_PIC_AT] != A.loc))
						raise_picture(A, had, angles, each, sets)
				continue
			if (had)
				gone += had[FREE_PIC_IMAGE]
			var/list/pic
			if (A.view_flies())
				pic = passing_picture(A, stands, angles, each, sets)
			else
				pic = stands ? standing_picture(A) : lying_picture(A, TRUE)
				if (!stands && ismovable(A))
					ways += turns_ahead(A) // a sail set since the first turn looks another way than the one sent then
				if (stands)
					if (tilted && (!had || had[FREE_PIC_LOOK] == FREE_PIC_NONE) && moves_with_storey(A, at, 1))
						fade_in(pic[FREE_PIC_IMAGE])
					raise_picture(A, pic, angles, each, sets)
				else if (repaint[A])
					free_view_repaint(repaint[A], pic)
					repaint -= A
					kept[A] = pic
					take_tree(A)
					continue
			fresh += pic[FREE_PIC_IMAGE]
			kept[A] = pic
			take_tree(A)
		if (!at_in_frustum)
			if (culled_clean)
				frustum_culled[at] = here.len + 1
			else
				frustum_culled -= at
		if (check_turf && !(floor_covered && istype(at, /turf/floor) && !(tilted && istype(at, /turf/floor/trench))) && !hidden[at] && !never[at.type] && !kept[at] && !solid[at])
			if (others[at])
				if (tilted)
					let_leave(at, at, kept, solid)
			else if (same && (!seen_changed || !solids[at]) && same[at] == at.appearance && (!piled || !piled[at]))
				var/list/tsrec = solids[at]
				if (tsrec)
					solid[at] = tsrec
				var/list/tshrec = shown[at]
				if (tshrec)
					kept[at] = tshrec
					if (tilted && tshrec[FREE_PIC_STANDS])
						relight(at, tshrec, at)
			else
				if (note)
					note[at] = at.appearance
				var/way = way_drawn(at, leaning)
				if (!way)
					if (tilted)
						let_leave(at, at, kept, solid)
				else
					if (fades.len)
						let_stay(at)
					var/shape = tilted ? tilt_solid(at) : 0
					var/skip_turf = FALSE
					if (shape && (shape == TILT_SHAPE_CAR || !under_vehicle_roof(at)))
						solid_look(at, shape, seen, solid, angles, each, rsets, fresh, gone, reorder)
						if (!quarter)
							skip_turf = TRUE
					if (!skip_turf)
						var/list/had = shown[at]
						if (had && had[FREE_PIC_LOOK] == at.appearance && had[FREE_PIC_DIR] == at.dir)
							kept[at] = had
						else
							if (had)
								gone += had[FREE_PIC_IMAGE]
							var/list/pic = lying_picture(at, TRUE)
							if (repaint[at])
								free_view_repaint(repaint[at], pic)
								repaint -= at
								kept[at] = pic
							else
								fresh += pic[FREE_PIC_IMAGE]
								kept[at] = pic
	if (areas.len)
		for (var/atom/A as anything in areas)
			if (hidden[A] || never[A.type] || kept[A] || solid[A] || others[A])
				continue
			var/way = way_drawn(A, leaning)
			if (!way)
				continue
			if (fades.len)
				let_stay(A)
			var/list/had = shown[A]
			if (had && had[FREE_PIC_LOOK] == A.appearance && had[FREE_PIC_DIR] == A.dir)
				kept[A] = had
				continue
			if (had)
				gone += had[FREE_PIC_IMAGE]
			var/list/pic = way == FREE_VIEW_STANDS ? standing_picture(A) : lying_picture(A, TRUE)
			if (way == FREE_VIEW_STANDS)
				raise_picture(A, pic, angles, each, sets)
			else if (repaint[A])
				free_view_repaint(repaint[A], pic)
				repaint -= A
				kept[A] = pic
				continue
			fresh += pic[FREE_PIC_IMAGE]
			kept[A] = pic
	for (var/atom/A as anything in shown)
		if (!kept[A])
			gone += shown[A][FREE_PIC_IMAGE]
	for (var/atom/A as anything in repaint)
		gone += repaint[A]
	repaint = list()
	for (var/atom/A as anything in solids)
		if (!solid[A])
			for (var/list/piece in solids[A][3])
				gone += piece[1]
	solids = solid
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh
	if (ways.len && istype(T))
		T.send_ahead(ways, TRUE)
	shown = kept
	beams_update()
	roofs_update(roofs_near)
	vehicle_tops_update()
	if (tilted)
		look_hills(tiles, angles, each)
		leaning_look(angles, each)
	if (raising || (tilted && raised_from != centre)) // a door that has just moved asks for it too
		if (raised_from != centre)
			settled_for = null
			raised_from = centre
		look_raised(tiles, reach, angles, each)
		look_doors(angles, each)
	if (cuts_moved)
		cuts_moved = FALSE
		owner.creature_depth_refresh() // the people on what has come or gone
	cuts_were = null
	images_seen = owner.images.len
	floors_up.Cut()
	swings_done()

/// Prepares the rotated-viewport frustum union for the current leg (safe margin; disabled when view is not grown, scoped/panned, or on hill maps).
/datum/free_view/proc/frustum_prepare(list/angles, back, list/size, datum/orbit_map_turn/free/T)
	if (!T || !T.grown_view || !isnull(ground_base) || !centre || abs(owner.pixel_x) > 32 || abs(owner.pixel_y) > 32)
		frustum_active = FALSE
		frustum_key = null
		frustum_vecs = null
		frustum_tile_in = null
		frustum_culled = null
		return
	var/sq = owner.view_squash
	var/n = angles.len
	// Use constant leg endpoints (turn_from/turn_to) while turning so frustum_tile_in and frustum_culled stay cached across the whole leg with zero mid-leg shrinking.
	var/leg_turn = !swing && turn_time > 0 && world.time < turn_start + turn_time
	var/b1 = leg_turn ? turn_from : quarter + angles[1]
	var/b2 = leg_turn ? turn_to : quarter + angles[n]
	var/fkey = "[centre.x],[centre.y],[size[1]],[size[2]],[sq],[back],[b1],[b2],[held]"
	if (frustum_active && frustum_key == fkey)
		return
	frustum_key = fkey
	frustum_hw = size[1] * 0.5 + 2.0
	frustum_ht_top = size[2] * 0.5 / sq + 2.0
	frustum_ht_bot = size[2] * 0.5 / sq + 2.5
	frustum_cx = centre.x
	frustum_cy = centre.y
	var/min_r = min(frustum_hw, frustum_ht_top, frustum_ht_bot) - back
	frustum_inner_r2 = min_r > 0 ? min_r * min_r : -1
	var/list/bs = list(b1)
	if (b1 != b2)
		bs |= (b1 + b2) * 0.5
		bs |= b2
	if (held)
		bs |= b2 + held * rate * FREE_VIEW_LOOK
	var/list/vecs = list()
	for (var/b in bs)
		var/sb = sin(b)
		var/cb = cos(b)
		vecs += list(list(sb, cb, centre.x + sb * back, centre.y + cb * back))
	frustum_vecs = vecs
	frustum_tile_in = list()
	frustum_culled = list()
	frustum_active = TRUE

/// Returns TRUE when tile (tx, ty) lies within the swept rotated viewport frustum (extra_bot adds bottom overhang tiles for elevated storeys).
/datum/free_view/proc/frustum_in(tx, ty, extra_bot = 0)
	if (frustum_inner_r2 > 0)
		var/cdx = tx - frustum_cx
		var/cdy = ty - frustum_cy
		if (cdx * cdx + cdy * cdy <= frustum_inner_r2)
			return TRUE
	var/hw = frustum_hw
	var/ht_top = frustum_ht_top
	var/ht_bot = frustum_ht_bot + extra_bot
	for (var/list/v as anything in frustum_vecs)
		var/dx = tx - v[3]
		var/dy = ty - v[4]
		var/rx = dx * v[2] - dy * v[1]
		if (rx > hw || rx < -hw)
			continue
		var/ry = dx * v[1] + dy * v[2]
		if (ry <= ht_top && ry >= -ht_bot)
			return TRUE
	return FALSE

/// Returns a text for all that decides how the things around the player are drawn, besides the things themselves. With a vehicle's roof in sight no two are alike: it can roll over things that stay as they are.
/datum/free_view/proc/settled_key(leaning)
	if (roofed.len)
		return "[looks]"
	var/mob/M = owner.mob
	return "[centre.x],[centre.y],[centre.z] [quarter] [leaning] [owner.view_squash] [civ_storey_fast(M)] [M.see_invisible] \ref[M]"

/// Gives the standing picture in record pic of A, on tile at, the light of now.
/datum/free_view/proc/relight(atom/A, list/pic, turf/at)
	if (tilt_own_light(A))
		return
	var/lit = tilt_lit(pic[FREE_PIC_MODEL] ? tilt_colour(A) : A.color, tile_light(at))
	var/image/I = pic[FREE_PIC_IMAGE]
	if (I.color != lit)
		I.color = lit

/// Returns how many tiles from the player's the client is sent things, or the look goes: list(east and west, north and south).
/datum/free_view/proc/sent_map()
	var/list/sent = getviewsize(owner.view)
	return list(max(reach, round(sent[1] / 2) + 1), max(reach, round(sent[2] / 2) + 1))

/// Returns the tiles within reach tiles of the middle of the view: a circle, row by row, which is quicker to go through than range(). With back, the same circle that many tiles farther from the viewer and all between too, at each of bearings, as far as the client is sent the map.
/datum/free_view/proc/tiles_round(reach, back = 0, list/bearings = null)
	if (!back && tiles_cached && tiles_cached_centre == centre && tiles_cached_reach == reach)
		return tiles_cached
	. = list()
	var/list/middles = list(list(0, 0)) // of each circle, from the player's tile
	var/far_x = reach
	var/far_y = reach
	if (back)
		var/list/sent = sent_map()
		far_x = sent[1]
		far_y = sent[2]
		var/steps = -round(-back / 3)
		for (var/bearing in bearings)
			for (var/k = 1 to steps)
				middles += list(list(sin(bearing) * back * k / steps, cos(bearing) * back * k / steps))
	for (var/y = max(1, centre.y - far_y) to min(world.maxy, centre.y + far_y))
		var/first = null
		var/last = null
		for (var/list/at as anything in middles)
			var/off = y - centre.y - at[2]
			if (abs(off) > reach)
				continue
			var/half = sqrt(reach * reach - off * off)
			first = isnull(first) ? at[1] - half : min(first, at[1] - half)
			last = isnull(last) ? at[1] + half : max(last, at[1] + half)
		if (isnull(first))
			continue
		first = max(-round(-first), -far_x)
		last = min(round(last), far_x)
		. += block(locate(max(1, centre.x + first), y, centre.z), locate(min(world.maxx, centre.x + last), y, centre.z))
	if (!back)
		tiles_cached = .
		tiles_cached_areas = null
		tiles_cached_centre = centre
		tiles_cached_reach = reach

var/global/list/free_view_never_drawn = null // lazy: kinds of thing a turned view has no picture of its own for
var/global/list/free_view_never_tilted = null // lazy: and a tilted one, which raises upper floors and roofs itself

/// Returns type = TRUE for the kinds of thing this view never draws one by one.
/proc/free_view_never(tilted)
	if (!free_view_never_drawn)
		free_view_never_drawn = list()
		free_view_never_tilted = list()
		for (var/path in typesof(/atom/movable/lighting_overlay) + typesof(/obj/effect/sun_tree_shadow) + typesof(/obj/effect/sun_wall_shadow))
			free_view_never_drawn[path] = TRUE
			free_view_never_tilted[path] = TRUE
		for (var/path in typesof(/obj/roof) + typesof(/obj/structure/loft) + typesof(/obj/effect/loft_shade) + typesof(/obj/effect/loft_ghost))
			free_view_never_tilted[path] = TRUE
	return tilted ? free_view_never_tilted : free_view_never_drawn

/// Takes up bearing, and where the player stands, for the order of standing things. Returns TRUE when that changes the order.
/datum/free_view/proc/depth_update(bearing)
	var/here = view_depth_key(centre, bearing)
	// Walls and roofs show an order that is a few degrees out, so a tilted view takes every bearing.
	var/tilted = owner.view_squash != 1
	if (abs(orbit_map_turn_fold(bearing - depth_bearing)) < (tilted ? 0.1 : FREE_VIEW_REORDER) && abs(here - depth_zero) < (tilted ? TILT_DRIFT : FREE_VIEW_DRIFT))
		return FALSE
	depth_bearing = bearing
	depth_zero = here
	return TRUE

/// Returns how far down this screen A stands, from 0 at the back to 1 at the front, with the middle of the view half way.
/datum/free_view/proc/depth_of(atom/A)
	return clamp((view_depth_key(A, depth_bearing) - depth_zero) / FREE_VIEW_DEPTH_TILES + 0.5, 0, 1)

/// Returns the layer of a standing picture of A: its own, and among things on the same layer the nearer over the farther.
/datum/free_view/proc/depth_layer(atom/A)
	return isitem(A) || isarea(A) ? A.layer : A.layer + FREE_VIEW_DEPTH * depth_of(A)

/// Returns thing = TRUE for everything another system draws its own picture in place of for this player, or hides from them.
/datum/free_view/proc/other_pictures()
	. = list()
	var/datum/los_presenter/P = owner.los_presenter
	var/list/trees = P ? P.tree_images : null
	var/list/said = texts
	texts = list()
	var/list/hidden = P ? P.images : null
	var/list/los_owned = P ? P.owned_images : null
	// Most of a player's pictures are this view's own or hide what is out of sight, thousands of them: skip those first.
	for (var/image/I as anything in owner.images)
		if (istype(I, /image/free_view_picture))
			continue
		if (los_owned && los_owned[I])
			continue
		if (I.override)
			var/atom/at = I.loc
			// The sight code's copy of a seen tree is taken over (take_tree()).
			if (!at || (hidden && hidden[at]) || (trees && trees[at]))
				continue
			.[at] = TRUE
		else if (I.plane == CHAT_PLANE)
			if (said[I])
				texts[I] = TRUE
			else if (I.loc)
				stand_text(I)

/// Returns the turned pictures of the ground around the player that the turn now beginning will need, so they reach the client before it comes to them.
/datum/free_view/proc/turned_ahead()
	. = list()
	var/turf/at = get_turf(owner.eye)
	if (!at)
		return
	var/list/size = getviewsize(owner.shown_view())
	var/list/seen = list()
	. += vehicle_tops_ahead(seen)
	for (var/atom/A as anything in range(round(sqrt(size[1] * size[1] + size[2] * size[2]) / 2) + 1, at))
		if (istype(A, /obj/roof))
			var/obj/roof/R = A
			if (R.roof_overlay && !seen[R.roof_overlay.appearance])
				seen[R.roof_overlay.appearance] = TRUE
				var/image/copy = roof_copy(R.roof_overlay)
				. += copy.appearance
			continue
		if (!A.icon || seen[A.appearance] || seen.len >= FREE_VIEW_AHEAD)
			continue
		if (istype(A, /turf/floor) && A.overlays.len)
			var/image/G = turned_ground_image(A, null)
			. += G.appearance
		else if (isturf(A) ? free_view_turf_shows(A) : (ismovable(A) && A.alpha && A.invisibility <= owner.mob.see_invisible && !A.view_stands()))
			var/list/pic = lying_picture(A)
			var/image/L = pic[FREE_PIC_IMAGE]
			. += L.appearance
			if (ismovable(A))
				. += turns_ahead(A)
		else
			continue
		seen[A.appearance] = TRUE

/// Returns how A must be drawn on this turned screen: FREE_VIEW_LIES, FREE_VIEW_STANDS, or 0 when its own picture will do or it is not to be seen. leaning is whether the map is drawn off its quarter, or about to be.
/datum/free_view/proc/way_drawn(atom/A, leaning)
	var/mob/M = owner.mob
	if (!A.icon || A.invisibility > M.see_invisible || !A.alpha || A.plane >= CHAT_PLANE)
		return 0
	// What this player's sight does not reach stays hidden: a picture would show it again.
	var/list/los_images = owner.los_presenter ? owner.los_presenter.images : null
	if (others[A] || (los_images && los_images[A]))
		return 0
	if (isarea(A))
		return leaning && is_wet_weather_icon(A.icon_state) ? FREE_VIEW_STANDS : 0
	var/tilted = owner.view_squash != 1
	if (isturf(A))
		// A raised wall on a tilted screen already overrides the wall turf itself.
		if (tilted && istype(A, /turf/wall) && view_storey >= 0 && sites[A] && sites[A][1]["0"] == A && tilt_cut(A) >= 0)
			return 0
		// Joined floors are sent turned by turned_ground_update() (naval/sea_view.dm); of the rest, only laid ones show which way they lie.
		return (quarter && free_view_turf_shows(A)) || (tilted && istype(A, /turf/floor/trench)) ? FREE_VIEW_LIES : 0
	if (!ismovable(A) || (owner.creature_depth_shown && owner.creature_depth_shown[A]) || free_view_drawn_elsewhere(A))
		return 0
	if (owner.item_pile_images && owner.item_pile_images[A])
		return 0
	// Nor what the storey filter hides from them.
	if (ishuman(M))
		var/mob/living/human/H = M
		if ((H.loft_under_blanks && H.loft_under_blanks[A]) || (H.loft_wall_blanks && H.loft_wall_blanks[A]))
			return 0
	if (!tilted && A.view_turns_itself())
		return 0
	if (!A.view_stands() && !(tilted && tilt_model(A)))
		var/solid_or_flies = tilted && (tilt_solid(A) || A.view_flies())
		if (!solid_or_flies && A.view_same_every_way() && !A.overlays.len)
			return 0
		return quarter || solid_or_flies ? FREE_VIEW_LIES : 0
	if (tilted && under_vehicle_roof(A))
		return 0
	return leaning || (quarter && !isitem(A)) ? FREE_VIEW_STANDS : 0

/// Takes the picture of A off the player: their sight no longer reaches it, or another picture of it is shown.
/datum/free_view/proc/hide_thing(atom/A)
	if (ismob(A))
		person_out(A)
	var/list/note = settled[A.loc]
	if (note)
		note -= A
	if (solids[A])
		if (owner)
			for (var/list/piece in solids[A][3])
				owner.images -= piece[1]
		solids -= A
	var/list/pic = shown[A]
	if (!pic)
		return
	shown -= A
	if (owner)
		owner.images -= pic[FREE_PIC_IMAGE]
	if (beams[A])
		beams_update()

/// Draws A at once, without waiting for the next look: it has just come into sight.
/datum/free_view/proc/show_thing(atom/A)
	if (!owner || !owner.mob || QDELETED(A) || shown[A])
		return
	if (ismob(A))
		person_back(A)
	var/list/angles = leg_angles()
	var/off = off_quarter(bearing_now())
	var/way = way_drawn(A, off || angles.len > 1 || owner.view_squash != 1)
	if (!way || (owner.view_squash != 1 && tilt_solid(A))) // those come with the next look
		return
	if (owner.view_squash != 1 && isturf(A.loc) && left_out(A, A.loc)) // or it would flash up until the next look
		var/list/none = list(blank_piece(A)[1], FREE_PIC_NONE, A.dir, FALSE, 0, null)
		owner.images += none[FREE_PIC_IMAGE]
		shown[A] = none
		beams_update()
		return
	var/list/pic = way == FREE_VIEW_STANDS ? standing_picture(A) : lying_picture(A, TRUE)
	if (way == FREE_VIEW_STANDS)
		run_picture(A, pic, angles, leg_each(angles), list())
	owner.images += pic[FREE_PIC_IMAGE]
	shown[A] = pic
	beams_update()
	take_tree(A)

/// Draws A, which has just been made on the map, at once in every turned or tilted view near it: until their next look it would lie flat on the ground.
/proc/free_views_show(atom/A)
	var/turf/T = get_turf(A)
	for (var/client/C in clients)
		var/turf/centre = C.free_view ? C.creature_depth_centre() : null
		if (T && centre && centre.z == T.z && get_dist(centre, T) <= C.creature_depth_radius())
			C.free_view.show_thing(A)

/// Stands another system's picture I of A up in place of this view's own.
/datum/free_view/proc/stand_for(atom/A, image/I)
	hide_thing(A)
	var/list/angles = leg_angles()
	if (angles.len < 2 && !angles[1] && owner.view_squash == 1)
		return
	var/list/size = free_view_icon_size(A.icon)
	run_upright(I, angles, leg_each(angles), (size[2] - 32) / 2, A.transform, list(), lift_of(A))

/// Drops the sight code's own copy of tree A, which would lean beside the one drawn here.
/datum/free_view/proc/take_tree(atom/A)
	if (owner.los_presenter && owner.los_presenter.tree_images[A])
		owner.los_presenter.withdraw_tree_image(A)

/// Returns TRUE for things whose pictures for each player are sent by the code that owns them.
/proc/free_view_drawn_elsewhere(atom/A)
	return istype(A, /obj/effect/sun_tree_shadow) || istype(A, /obj/effect/sun_wall_shadow)

/// Returns TRUE for a floor or wall whose picture shows which way it lies; earth, grass, sand, snow and water look the same every way.
/proc/free_view_turf_shows(turf/T)
	if (istype(T, /turf/wall))
		return TRUE
	if (!istype(T, /turf/floor) || T.overlays.len)
		return FALSE
	if (istype(T, /turf/floor/plating/concrete) && (T.icon_state == "concrete6" || T.icon_state == "concrete7"))
		return FALSE
	return !(istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt) || istype(T, /turf/floor/beach) || istype(T, /turf/floor/winter))

/// Returns a picture that stands in for A on this player's screen, placed so its corner anchor does not matter: list(image, how far right, how far up its middle is from its tile's).
/datum/free_view/proc/picture_of(atom/A)
	var/image/free_view_picture/I = new
	I.appearance = A.appearance
	I.override = TRUE
	I.loc = A
	I.dir = A.dir
	// A picture on a thing takes its offsets, colour and transform from it, like an overlay.
	I.pixel_x = 0
	I.pixel_y = 0
	I.pixel_w = 0
	I.pixel_z = 0
	I.appearance_flags |= RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	// A seen tree is drawn whole, over the hidden tiles its crown reaches (visibility/los_presenter.dm).
	if (A.opacity && root_tree_family(A))
		I.appearance_flags &= ~TILE_BOUND
	if (ismovable(A))
		var/atom/movable/AM = A
		if (AM.vis_contents.len)
			I.vis_contents += AM.vis_contents
			if (A.view_beam())
				lamps_due += A
	return I

var/global/list/free_view_lying = null // lazy: "quarter,facing,rides" = list(appearance = the finished look of its lying picture), shared by every player
var/global/free_view_lying_count = 0 // looks kept in it

/// Returns the record of a picture of A, which lies on the ground, turned to lie as it does in the world. Equal floors share one finished look: a hall has hundreds, and each change to a picture costs time. With rides it hangs on A and leans and swings with it (lying.dm). Without keep the look isn't kept for others.
/datum/free_view/proc/lying_picture(atom/A, rides = FALSE, keep = TRUE)
	var/look = A.appearance
	var/facing = A.dir
	var/shares = keep && !A.opacity
	if (shares && ismovable(A))
		var/atom/movable/AM = A
		shares = !AM.vis_contents.len
	rides = rides && ismovable(A) && free_view_rides(A.transform)
	var/core = rides ? free_view_core(A) : null
	var/list/hung = wide_corner(A)
	var/list/looks = null
	var/wheels_off = lying_wheels_off(A)
	if (shares)
		var/key = "[quarter],[facing],[rides],[hung[1]],[hung[2]],[owner && owner.view_squash != 1],[wheels_off]"
		LAZYINITLIST(free_view_lying)
		looks = free_view_lying[key]
		if (!looks)
			looks = list()
			free_view_lying[key] = looks
		var/made = looks[core || look]
		if (made)
			var/image/free_view_picture/same = new
			same.appearance = made
			same.override = TRUE
			same.loc = A
			same.core = core
			same.wheels_off = wheels_off
			return list(same, look, facing, FALSE, 0, null)
	var/image/free_view_picture/I = picture_of(A)
	I.core = core
	I.wheels_off = wheels_off
	I.vis_contents.Cut() // the client draws them on A itself, turned as the map is
	I.icon = turned_ground_cut(A.icon, A.icon_state, A.dir)
	I.icon_state = ""
	I.dir = SOUTH
	var/list/corner = lying_corner(A.icon, A.pixel_w, A.pixel_z)
	if (I.icon)
		var/list/lsize = free_view_icon_size(I.icon)
		I.icon_dx = (lsize[1] - 32) * 0.5
		I.icon_dy = (lsize[2] - 32) * 0.5
	I.pixel_w = corner[1] - A.pixel_w - hung[1]
	I.pixel_z = corner[2] - A.pixel_z - hung[2]
	if (A.overlays.len)
		I.overlays = lying_overlays(lying_pieces(A), A.dir, A.pixel_w, A.pixel_z, corner)
	if (rides)
		I.appearance_flags &= ~RESET_TRANSFORM
	var/matrix/T = A.transform && !rides ? matrix(A.transform) : matrix()
	T.Turn(-quarter)
	I.transform = T
	if (shares)
		if (++free_view_lying_count > FREE_VIEW_LYING_MAX)
			free_view_lying = null
			free_view_lying_count = 0
		else
			looks[core || look] = I.appearance
	return list(I, look, facing, FALSE, 0, null)

/// Returns how far from its own tile's the corner is that the client hangs A's pictures from, as list(right, up) on the turned screen. It goes by all the tiles A covers: turned, the lower left one of a wide thing is another than the one it is on.
/datum/free_view/proc/wide_corner(atom/A)
	if (!quarter || !order_is_wide(A))
		return list(0, 0)
	var/atom/movable/AM = A
	var/list/far = free_view_screen_offset(AM.bound_width - 32, AM.bound_height - 32, quarter)
	return list(min(far[1], 0), min(far[2], 0))

/// Returns where on the turned screen the lower left corner of a picture lies, as list(x, y) from its tile's. In the world that corner is x, y from it. A picture hangs from that corner, which stays the lower left on a turned screen, so its middle is put where the world has it.
/datum/free_view/proc/lying_corner(from, x, y)
	var/list/size = from ? free_view_icon_size(from) : list(32, 32)
	var/right = (size[1] - 32) / 2
	var/up = (size[2] - 32) / 2
	var/list/mid = free_view_screen_offset(x + right, y + up, quarter)
	return list(mid[1] - right, mid[2] - up)

/// Returns these overlays cut to the way they lie. The turn of the picture they are on turns each about its own middle and leaves its offset, so that is turned here. The corner of that picture is x, y from its tile's in the world, and at on the screen.
/datum/free_view/proc/lying_overlays(list/pieces, facing, x, y, list/at)
	. = list()
	for (var/piece in pieces)
		var/mutable_appearance/P = new(piece)
		var/way = picture_dir(piece, facing)
		var/right = x + P.pixel_x + P.pixel_w
		var/up = y + P.pixel_y + P.pixel_z
		var/list/corner = lying_corner(P.icon, right, up)
		if (P.icon)
			P.icon = turned_ground_cut(P.icon, P.icon_state, way)
			P.icon_state = ""
			P.dir = SOUTH
		P.pixel_x = 0
		P.pixel_y = 0
		P.pixel_w = corner[1] - at[1]
		P.pixel_z = corner[2] - at[2]
		if (P.overlays.len)
			P.overlays = lying_overlays(P.overlays, way, right, up, corner)
		. += P

/// Returns the record of a picture of A, which stands on the ground. The client turns its facing with the map.
/datum/free_view/proc/standing_picture(atom/A)
	if (owner.view_squash != 1)
		var/list/model = tilt_model(A)
		if (model)
			return model_picture(A, model_for(A, model))
	var/image/free_view_picture/I = picture_of(A)
	var/list/size = free_view_icon_size(A.icon)
	I.icon_dx = (size[1] - 32) * 0.5
	I.icon_dy = (size[2] - 32) * 0.5
	if (A.view_keeps_picture())
		I.turns = TRUE
		I.dir = turn(A.dir, -quarter)
	if (size[1] != 32)
		I.turns = TRUE
		if (quarter)
			// A wide picture is set back to stand over the middle of its tile; that offset is the world's, and turned with it.
			var/right = (size[1] - 32) / 2 + A.pixel_w
			var/list/mid = free_view_screen_offset(right, 0, quarter)
			I.pixel_w = mid[1] - right
			I.pixel_z = mid[2]
	if (A.overlays.len)
		var/list/pieces = standing_overlays(A.overlays)
		if (pieces)
			I.overlays = pieces
	if (owner.view_squash == 1 || isarea(A))
		I.layer = depth_layer(A)
	else
		I.layer = tilt_layer(A, free_view_storey(A), TILT_THINGS)
		I.plane = TILT_PLANE
		I.appearance_flags |= PIXEL_SCALE
		if (I.overlays.len || (I.vis_contents.len && !A.view_beam()))
			I.appearance_flags |= KEEP_TOGETHER
		I.color = tilt_own_light(A) ? A.color : tilt_lit(A.color, tile_light(get_turf(A)))
	return list(I, A.appearance, A.dir, TRUE, (size[2] - 32) / 2, null)

/// Returns these overlays with their offsets kept to the screen, since the thing they are on stays upright; null when none has an offset the map would turn.
/datum/free_view/proc/standing_overlays(list/pieces)
	var/moved = FALSE
	for (var/image/piece as anything in pieces)
		if (piece.pixel_x || piece.pixel_y)
			moved = TRUE
			break
	if (!moved)
		return null
	. = list()
	for (var/piece in pieces)
		var/mutable_appearance/P = new(piece)
		if (P.pixel_x || P.pixel_y)
			P.pixel_w += P.pixel_x
			P.pixel_z += P.pixel_y
			P.pixel_x = 0
			P.pixel_y = 0
		. += P

var/global/list/free_view_icon_sizes = null // lazy: icon = list(width, height)

/// Returns the size of icon file from in pixels, as list(wide, high).
/proc/free_view_icon_size(from)
	LAZYINITLIST(free_view_icon_sizes)
	. = free_view_icon_sizes[from]
	if (!.)
		var/icon/I = icon(from)
		. = list(I.Width(), I.Height())
		free_view_icon_sizes[from] = .

/// Returns the flat screen-quarter placement laying a buckled bed-sleeper along bed.dir with the head at the far end.
/datum/free_view/proc/bed_lying_place(atom/bed)
	var/way = bed.dir & (bed.dir - 1) ? bed.dir & (NORTH | SOUTH) : bed.dir
	var/a = 1
	var/b = 0
	var/d = 0
	var/e = 1
	switch (way)
		if (NORTH)
			a = -1
			b = 0
			d = 0
			e = -1
		if (EAST)
			a = 0
			b = -1
			d = 1
			e = 0
		if (WEST)
			a = 0
			b = 1
			d = -1
			e = 0
	switch (quarter)
		if (90)
			return list(0, 0, -d, -e, a, b)
		if (180)
			return list(0, 0, -a, -b, -d, -e)
		if (270)
			return list(0, 0, d, e, -a, -b)
	return list(0, 0, a, b, d, e)

/// Returns TRUE when creature M currently renders through a between-quarter limb atom (which drops posture_transform()'s lying turn).
/datum/free_view/proc/creature_is_between_limb(mob/M)
	var/ps = person_sources[M]
	if (istype(ps, /obj/effect/limb_still) || istype(ps, /obj/effect/limb_between))
		return TRUE
	return istext(ps) && (findtext(ps, "*limb-still-") == 1 || findtext(ps, "*limb-between-") == 1)

/// Orients creature image I upright, or flat along the mattress when a between-quarter limb view lies buckled on a bed.
/datum/free_view/proc/run_creature(mob/M, image/I, list/angles, each, list/sets)
	if (owner.view_squash != 1 && tilt_bed_lying(M) && creature_is_between_limb(M))
		var/list/place = bed_lying_place(M.buckled)
		var/up = lift_of(M) - TILT_FOOT + 1
		var/list/mats = list()
		for (var/k = 1 to angles.len)
			mats += tilt_face_matrix(place, angles[k], owner.view_squash, up, 0)
		run_shown(I, mats, angles, each)
		return
	run_upright(I, angles, each, 0, stood_person(M), sets, lift_of(M))

/// Returns this player's own live picture of creature L, upright and in depth order on their turned screen.
/datum/free_view/proc/creature_picture(mob/living/L)
	var/image/I = creatures[L]
	var/run = !I
	if (!I)
		I = L.creature_depth_picture(owner.creature_depth_top())
		I.render_source = null
		if (!L.storey_climb_now() && moves_with_storey(L, L.loc, 1))
			fade_in(I)
		I.appearance_flags = (I.appearance_flags | PIXEL_SCALE) & ~KEEP_TOGETHER
		if (owner.view_squash != 1)
			I.color = creature_light(L) // look_light() comes up to a third of a second later
		creatures[L] = I
		person_sources -= L
	else if (owner.view_squash != 1 && lifts[L] != lift_of(L))
		run = TRUE // gone up or down a storey
	var/was_between_bed = owner.view_squash != 1 && tilt_bed_lying(L) && creature_is_between_limb(L)
	if (!person_busy || !person_sources[L])
		aim_person(L, I) // else its turn comes (aim_people())
	var/now_between_bed = owner.view_squash != 1 && tilt_bed_lying(L) && creature_is_between_limb(L)
	if (now_between_bed != was_between_bed)
		run = TRUE
	var/list/soff = owner.view_squash == 1 ? null : tilt_seat_offset(L)
	var/want_px = soff ? soff[1] : 0
	var/want_py = soff ? soff[2] : 0
	if (owner.view_squash != 1)
		want_py -= tilt_seat_pixel_y(L)
	if (I.pixel_x != want_px || I.pixel_y != want_py)
		I.pixel_x = want_px
		I.pixel_y = want_py
		run = TRUE
	lifts[L] = lift_of(L)
	if (!straight_at[L])
		straight_at[L] = free_view_place(L) // else a step it has not been moved for yet stays noted for straight_step()
	var/raised = owner.view_squash != 1 && !under_vehicle_roof(L)
	var/on = raised ? TILT_PLANE : L.plane
	if (I.plane != on)
		I.plane = on
		run = TRUE // under a vehicle's roof it lay flat, and no step moved it
	var/want = raised ? tilt_layer(L, civ_storey_fast(L), TILT_CREATURES) : creature_depth_layer_at(L, depth_of(L) * (FREE_VIEW_DEPTH_TILES - 1)) + order_inside(L, sin(depth_bearing), cos(depth_bearing))
	if (raised ? abs(I.layer - want) > TILT_PART / 10 && !climb_ends?[I] : I.layer != want)
		I.layer = want
		if (raised && order_leg && world.time < turn_start + turn_time)
			run = TRUE // its layers for the rest of the turn are others now
	if (run)
		var/list/angles = leg_angles()
		run_creature(L, I, angles, leg_each(angles), list())
	return I

// ---- The map turn that carries it ----
/// Holds the wider view and the planes for a freely turned view.
/datum/orbit_map_turn/free
	clicks = "client"
	centre = "middle"
	tell = FALSE
	var/list/edges = null // the four covers round the player's own view
	var/edge_plane = HUD_PLANE // the plane those are on
	var/covered_view = null // the wider view they were placed for
	var/obj/screen/free_view_edge/ahead = null // owned: holds pictures the client will need, under one of the covers.

/datum/orbit_map_turn/free/update(time = 0)
	if (!owner)
		return
	hold = TRUE
	// Only what the player sees needs its corners filled: the rest of the pane is covered below.
	pane = null
	fit_view()
	cover_edges()

/datum/orbit_map_turn/free/Destroy()
	for (var/obj/screen/free_view_edge/E in edges)
		if (owner)
			owner.screen -= E
		qdel(E)
	edges = null
	if (ahead)
		if (owner)
			owner.screen -= ahead
		QDEL_NULL(ahead)
	return ..()

/// Sends the client these pictures before they are shown: a picture it has not had yet is drawn black or not at all until it arrives. They are drawn under a cover, out of sight. more: beside those sent before.
/datum/orbit_map_turn/free/proc/send_ahead(list/pictures, more = FALSE)
	if (!owner || !pictures.len)
		return
	if (!ahead)
		ahead = new
		ahead.icon = null
		ahead.color = null
		ahead.layer = 0.4
		ahead.appearance_flags |= KEEP_TOGETHER
	var/list/laid = list()
	for (var/picture in pictures)
		var/mutable_appearance/P = new(picture)
		// Its own place in the world, and a transform kept from its holder's, would take it out from under the cover.
		P.appearance_flags = KEEP_TOGETHER
		P.transform = matrix()
		P.pixel_w = 0
		P.pixel_z = 0
		P.plane = FLOAT_PLANE
		P.layer = FLOAT_LAYER
		laid += P
	if (more && ahead.overlays.len < FREE_VIEW_AHEAD)
		ahead.overlays += laid
	else
		ahead.overlays = laid
	place_ahead()

/// Puts the pictures sent ahead under the right hand cover, once there is one.
/datum/orbit_map_turn/free/proc/place_ahead()
	if (!ahead || !grown_view)
		return
	var/list/seen = getviewsize(owner.shown_view())
	var/matrix/M = matrix()
	M.Translate(seen[1] * 16 + pad_x / 2, 0)
	ahead.transform = M
	owner.screen |= ahead

/// Covers what the wider view shows past the player's own, so a turned view never shows more ground than a square one.
/datum/orbit_map_turn/free/proc/cover_edges()
	if (covered_view == grown_view)
		return
	covered_view = grown_view
	if (!grown_view)
		for (var/obj/screen/free_view_edge/E in edges)
			owner.screen -= E
		if (ahead)
			owner.screen -= ahead
		return
	var/list/seen = getviewsize(owner.shown_view())
	if (!edges)
		edges = list()
		for (var/k = 1 to 4)
			var/obj/screen/free_view_edge/E = new
			E.plane = edge_plane
			edges += E
	// Stretched out from the middle by their transforms: laid out by screen_loc they reached the client before the wider
	// view did, and it drew the whole map off to one side until that came.
	for (var/k = 1 to 4)
		var/obj/screen/free_view_edge/E = edges[k]
		var/upright = k <= 2
		var/way = k % 2 ? 1 : -1
		var/matrix/M = matrix()
		if (upright)
			M.Scale(pad_x / 32, seen[2] + pad_y / 16)
			M.Translate(way * (seen[1] * 16 + pad_x / 2), 0)
		else
			M.Scale(seen[1] + pad_x / 16, pad_y / 32)
			M.Translate(0, way * (seen[2] * 16 + pad_y / 2))
		E.transform = M
	owner.screen |= edges
	place_ahead()

/obj/screen/free_view_edge
	name = ""
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	color = "#000000"
	plane = HUD_PLANE
	layer = 0.5
	should_save = FALSE
	screen_loc = "CENTER"

/// Notes the turn to want over time and returns the plane masters that draw it.
/datum/orbit_map_turn/free/proc/turned_planes(want, time)
	draw(owner.mob, want, time, 0, 0, 0, 0, TRUE)
	return turned

/datum/orbit_map_turn/free/waited()
	return

// ---- Turning it ----
/// Returns TRUE when client C may turn its view freely: not where it follows a pod.
/proc/free_view_allowed(client/C)
	if (!C || !C.mob || !isturf(get_turf(C.eye)))
		return FALSE
	return !C.orbit_map_turn || istype(C.orbit_map_turn, /datum/orbit_map_turn/free)

/// Returns this client's freely turned view, made now if need be, or null where the view may not be turned.
/client/proc/free_view_get()
	if (!free_view_allowed(src))
		return null
	if (!free_view)
		free_view = new(src)
		// The lit trees' drawing holds the map square: trees are drawn one by one until the view is square again (root_tree_compositor_enabled()).
		los_dirty = TRUE
		reconcile_geometric_los()
	return free_view

/// Turns the view while a key is held: way 1 clockwise, -1 anticlockwise; 0 when it is let go.
/client/proc/free_view_hold(way)
	if (!way)
		if (free_view && free_view.held)
			free_view.stop()
		return
	var/datum/free_view/V = free_view_get()
	if (!V)
		to_chat(src, SPAN_NOTICE("You can't turn the view here."))
		return
	V.held = way
	V.own_turn = TRUE
	V.held_until = world.time + FREE_VIEW_HOLD_MAX
	V.turn_by(way * 180)

/// Hidden verb: starts turning the view anticlockwise.
/client/verb/view_left_down()
	set name = "view-left-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_left", TRUE)
	free_view_hold(-1)

/// Hidden verb: stops turning the view anticlockwise.
/client/verb/view_left_up()
	set name = "view-left-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_left", FALSE)
	free_view_hold(0)

/// Hidden verb: starts turning the view clockwise.
/client/verb/view_right_down()
	set name = "view-right-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_right", TRUE)
	free_view_hold(1)

/// Hidden verb: stops turning the view clockwise.
/client/verb/view_right_up()
	set name = "view-right-up"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_right", FALSE)
	free_view_hold(0)

/// Squares the view to the nearest quarter, and a view that is square already to the north.
/client/verb/view_square_down()
	set name = "view-square-down"
	set hidden = TRUE
	agent_human_input()
	hold_action("view_square", TRUE)
	if (!free_view)
		return
	// Square to the vehicle underfoot where the view goes round with it, and then her bow up.
	var/bow = free_view.follow ? free_view.follow_bearing() : null
	var/up = bow || 0
	var/now = free_view.bearing_now() - up
	var/nearest = free_view_quarter(now)
	free_view.held = 0
	free_view.own_turn = TRUE
	// Ashore the second press puts north up, where they can tell it.
	var/square = abs(orbit_map_turn_fold(now - nearest)) < 0.5
	free_view.turn_to(up + (square && (!isnull(bow) || free_view.north_known()) ? 0 : nearest))

/// Hidden verb: releases the key that squares the view.
/client/verb/view_square_up()
	set name = "view-square-up"
	set hidden = TRUE
	hold_action("view_square", FALSE)

#undef FREE_VIEW_RATE
#undef FREE_VIEW_PIECE
#undef FREE_VIEW_STRAIGHT_PIECE
#undef FREE_VIEW_FILM_PIECE
#undef FREE_VIEW_LOOK
#undef FREE_VIEW_COAST
#undef FREE_VIEW_HOLD_MAX
#undef FREE_VIEW_DEPTH
#undef FREE_VIEW_LYING_MAX
#undef FREE_VIEW_REORDER
#undef FREE_VIEW_DRIFT
#undef FREE_VIEW_DEPTH_TILES
#undef FREE_VIEW_AHEAD
