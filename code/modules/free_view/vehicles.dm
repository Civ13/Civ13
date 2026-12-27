// Vehicles in a turned view (free_view.dm).
//
// A frame lies on the ground and its picture is turned with it, but not all of a vehicle is in that picture. Roofs and
// turrets are pictures sent to each player. The client would show those from the side it looks from, beside a car or boat
// turned as it stands in the world, and flip them each time the view passes another quarter. So this player gets their own
// copies, turned with the ground.
//
// The hull round a boat's deck hangs in the vis_contents of the deck and is left to the client, which has it lean and swing
// with the deck and shows the side of it that faces the player. A turned copy of each piece came loose from the deck for a
// whole turn when the ship and the view came round in the same tick.

/datum/free_view
	var/list/tops = list() // roof or turret picture of a vehicle sent to this player = list(the turned copy in its place, the appearance and the direction it was made from)

/// Notes the tiles the player sees a vehicle's roof over. On a tilted screen what stands is drawn over everything flat, and would show through it.
/datum/free_view/proc/vehicle_roofs_note()
	roofed = list()
	for (var/image/R as anything in owner.vehicle_roof_images_shown)
		var/turf/T = R.icon_state ? get_turf(R.loc) : null
		var/obj/structure/vehicleparts/frame/F = R.loc
		if (T && !(istype(F) && F.tilt_car_look() && F.tilt_car_open())) // the rails of an open bed are no roof over its load
			roofed[T] = max(roofed[T], R.layer)

/// Returns TRUE when A is in a vehicle under a roof this player sees: a flat picture of it, which the roof covers, will do.
/datum/free_view/proc/under_vehicle_roof(atom/movable/A)
	var/turf/T = get_turf(A)
	var/over = roofed[T]
	return over && creature_depth_true_layer(A) < over && !stands_in_car(A, T)

/// Puts people whom a vehicle has carried on into another row of a tilted screen in their new place in its order. Their seats are drawn anew at
/// every look, and hid them until the next pass over everybody (creature_depth_update()). turned: what a vehicle has just turned with it, if it has.
/datum/free_view/proc/riders_look(list/turned = vehicle_offset_riders)
	if (!owner || owner.view_squash == 1 || !turned || !turned.len)
		return
	for (var/mob/living/L in creatures)
		var/image/I = creatures[L]
		if (I && turned[L] && I.plane == TILT_PLANE && abs(I.layer - tilt_layer(L, storey_of(L), TILT_CREATURES)) > TILT_PART)
			creature_picture(L)

/// Gives the picture of A, if it stands on a tilted screen, its place in the order there.
/datum/free_view/proc/row_look(atom/A)
	var/list/pic = shown[A]
	if (!pic || !pic[FREE_PIC_STANDS] || pic[FREE_PIC_LOOK] == FREE_PIC_NONE)
		return
	var/image/I = pic[FREE_PIC_IMAGE]
	if (I.plane == TILT_PLANE)
		I.layer = standing_layer(A)

/// Does that for things, which a vehicle has just carried on or turned with it, and for the people among them: seats hid who sat in them until the next look.
/datum/free_view/proc/rows_look(list/things)
	if (!owner || owner.view_squash == 1 || !things || !things.len)
		return
	var/turning_now = world.time < turn_start + turn_time
	for (var/atom/movable/A as anything in things)
		if (QDELETED(A))
			continue
		row_look(A)
		if (turning_now) // the order is part of the movement then (order.dm)
			continue
		for (var/list/piece in solids[A]?[3])
			if (piece.len < 12) // one that only hides the thing (blank_piece())
				continue
			var/image/I = piece[1]
			var/layer = tilt_layer(A, piece[6], TILT_THINGS + car_side_part(A, piece[10], piece[5] - TILT_THINGS))
			if (abs(I.layer - layer) > TILT_PART / 10)
				I.layer = layer
	riders_look(things)

/// Returns a copy of R, a picture lying on a vehicle, turned as the vehicle lies in the world.
/datum/free_view/proc/lying_top(image/R)
	var/atom/on = R.loc
	var/way = picture_dir(R, on.dir)
	var/image/I = new
	I.appearance = R.appearance
	I.loc = on
	I.icon = turned_ground_cut(R.icon, R.icon_state, way)
	I.icon_state = ""
	I.dir = SOUTH
	var/right = R.pixel_w + on.pixel_w
	var/up = R.pixel_z + on.pixel_z
	var/list/corner = lying_corner(R.icon, right, up)
	I.pixel_w = corner[1] - on.pixel_w
	I.pixel_z = corner[2] - on.pixel_z
	if (R.overlays.len)
		I.overlays = lying_overlays(R.overlays, way, right, up, corner)
	var/matrix/T = R.transform ? matrix(R.transform) : matrix()
	T.Turn(-quarter)
	I.transform = T
	return I

/// Returns the roof and turret pictures the player has been sent (process_vehicle_roofs(), process_turret_roofs()), each = TRUE.
/datum/free_view/proc/vehicle_tops()
	. = list()
	if (owner.vehicle_roof_images_shown)
		for (var/image/R as anything in owner.vehicle_roof_images_shown)
			.[R] = TRUE
	if (owner.turret_images_shown)
		for (var/image/R as anything in owner.turret_images_shown)
			.[R] = TRUE

/// Puts turned copies in place of the vehicle roofs and turrets the player has been sent, and gives back the pictures of those the view no longer turns.
/datum/free_view/proc/vehicle_tops_update()
	if (!owner)
		return
	var/list/sent = vehicle_tops()
	if (!sent.len && !tops.len)
		return
	var/list/now = list()
	var/list/gone = list()
	var/list/fresh = list()
	var/tilted = owner.view_squash != 1
	if (quarter || tilted)
		for (var/image/R as anything in sent)
			if (!R.loc || !R.icon)
				continue
			var/list/copy = tops[R]
			if (tilted && tilt_solid(R.loc) == TILT_SHAPE_CAR)
				// It stands up there with the car (vehicles_raised.dm).
				if (copy && copy[1])
					gone += copy[1]
				now[R] = list(null, R.appearance, R.loc.dir)
				gone += R
				continue
			if (!quarter)
				continue
			if (!copy || !copy[1] || copy[2] != R.appearance || copy[3] != R.loc.dir)
				if (copy && copy[1])
					gone += copy[1]
				copy = list(lying_top(R), R.appearance, R.loc.dir)
				fresh += copy[1]
			now[R] = copy
			gone += R
	for (var/image/R as anything in tops)
		if (now[R])
			continue
		if (tops[R][1])
			gone += tops[R][1]
		if (sent[R])
			fresh += R
	tops = now
	if (gone.len)
		owner.images -= gone
	if (fresh.len)
		owner.images += fresh

/// Returns the turned looks of the roofs and turrets in sight that are not in seen yet, for turned_ahead().
/datum/free_view/proc/vehicle_tops_ahead(list/seen)
	. = list()
	for (var/image/R as anything in vehicle_tops())
		if (!R.loc || !R.icon || seen[R.appearance])
			continue
		seen[R.appearance] = TRUE
		var/image/I = lying_top(R)
		. += I.appearance

/// Gives the player back the pictures of vehicles as the client draws them.
/datum/free_view/proc/vehicles_clear()
	if (owner && tops.len)
		var/list/sent = vehicle_tops()
		var/list/gone = list()
		var/list/fresh = list()
		for (var/image/R as anything in tops)
			if (tops[R][1])
				gone += tops[R][1]
			if (sent[R])
				fresh += R
		if (gone.len)
			owner.images -= gone
		if (fresh.len)
			owner.images |= fresh
	tops = list()

#define SWING_ROWS_EVERY (2 * world.tick_lag)

/datum/free_view
	var/list/swung_rows = null // lazy: thing on a car whose turn is being drawn = as in swings, and the tiles east and north of the pivot it now stands
	var/swung_at = 0 // when they were last put in the order: one that is put there between times goes by that too, or it would be out of step with the rest

/// Notes what a car's turn carries round, which goes by where it is drawn in the order until that is over: by where it stands, the dash went over the driver's head and the seats over the load as she came round.
/datum/free_view/proc/swing_rows(list/was_at, angle, time, steps, px, py)
	if (!owner || owner.view_squash == 1)
		return
	var/car = FALSE
	for (var/obj/structure/vehicleparts/frame/F in was_at)
		car = !QDELETED(F) && tilt_car_part(F)
		break
	if (!car)
		return
	for (var/atom/movable/A as anything in was_at)
		if (!QDELETED(A) && isturf(A.loc))
			LAZYSET(swung_rows, A, list(world.time, time, steps, angle, A.x - px, A.y - py))
	swung_at = world.time
	addtimer(CALLBACK(src, PROC_REF(swing_rows_look)), SWING_ROWS_EVERY, TIMER_UNIQUE)

/// Puts those things in the order as they are drawn now, and again a little later until their turn has been drawn.
/datum/free_view/proc/swing_rows_look()
	if (!owner || !swung_rows)
		return
	swung_at = world.time
	var/list/things = swung_rows.Copy()
	for (var/atom/A as anything in things)
		if (QDELETED(A) || !swung_back(A))
			LAZYREMOVE(swung_rows, A)
	rows_look(things)
	if (swung_rows)
		addtimer(CALLBACK(src, PROC_REF(swing_rows_look)), SWING_ROWS_EVERY, TIMER_UNIQUE)

/// Returns how many degrees clockwise A is still drawn turned back in a car's turn, or 0.
/datum/free_view/proc/swung_back(atom/A)
	var/list/turned = swung_rows?[A]
	return turned ? turned[4] * (1 - turn_swing_done(swung_at - turned[1], turned[2], turned[3]) / turned[3]) : 0

/// Returns how many rows nearer than its tile such a thing is drawn.
/datum/free_view/proc/swung_nearer(atom/A)
	var/list/turned = swung_rows[A]
	var/list/from = turn_swing_offset(turned[5], turned[6], -swung_back(A))
	return -(from[1] * depth_sin + from[2] * depth_cos) // as tilt_layer() has just brought them up to date

#undef SWING_ROWS_EVERY
