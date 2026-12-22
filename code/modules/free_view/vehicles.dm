// Vehicles in a turned view (free_view.dm).
//
// A frame lies on the ground and its picture is turned with it, but not all of a vehicle is in that picture. The hull round
// a boat's deck hangs in the vis_contents of the deck, and roofs and turrets are pictures sent to each player. The client
// would show those from the side it looks from, beside a car or boat turned as it stands in the world, and flip them each
// time the view passes another quarter. So this player gets their own copies, turned with the ground.

/datum/free_view
	var/list/hung = list() // thing hung from others that lie on the ground = this player's turned picture of it
	var/list/tops = list() // roof or turret picture of a vehicle sent to this player = list(the turned copy in its place, the appearance and the direction it was made from)

/datum/free_view/var/list/roofed = list() // tile under a vehicle's roof this player sees = the layer of that roof

/// Notes the tiles the player sees a vehicle's roof over. On a tilted screen what stands is drawn over everything flat, and would show through it.
/datum/free_view/proc/vehicle_roofs_note()
	roofed = list()
	for (var/image/R as anything in owner.vehicle_roof_images_shown)
		var/turf/T = R.icon_state ? get_turf(R.loc) : null
		if (T)
			roofed[T] = max(roofed[T], R.layer)

/// Returns TRUE when A is in a vehicle under a roof this player sees: a flat picture of it, which the roof covers, will do.
/datum/free_view/proc/under_vehicle_roof(atom/movable/A)
	var/over = roofed[get_turf(A)]
	return over && A.layer < over

/// Returns a picture of this as it lies on the ground, before the ground is turned: for what hangs in the vis_contents of a thing lying there and has directions of its own. Null when the client's own turn of it will do.
/atom/movable/proc/lying_look()
	return null

/// Turns what hangs from A, which lies on the ground, with the ground. A picture in A's place leaves the vis_contents of A to be drawn, so each thing hung there gets a picture of its own; one shared by many tiles needs only one.
/datum/free_view/proc/lay_hung(atom/movable/A)
	if (!quarter || !ismovable(A))
		return
	for (var/atom/movable/H in A.vis_contents)
		if (hung[H])
			continue
		var/image/I = H.lying_look()
		if (!I)
			continue
		I.override = TRUE
		I.loc = H
		I.transform = matrix(-quarter, MATRIX_ROTATE)
		hung[H] = I
		owner.images += I

/// Returns the turned looks of what hangs from A that are not in seen yet, for turned_ahead().
/datum/free_view/proc/hung_ahead(atom/movable/A, list/seen)
	. = list()
	for (var/atom/movable/H in A.vis_contents)
		if (seen[H])
			continue
		seen[H] = TRUE
		var/image/I = H.lying_look()
		if (I)
			. += I.appearance

/// Has A drawn again on every turned screen that shows it: what hangs from it has changed.
/proc/free_view_hung_changed(atom/A)
	for (var/client/C in clients)
		if (C.free_view)
			C.free_view.forget_look(A)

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
	if (R.overlays.len)
		I.overlays = lying_overlays(R.overlays, way)
	// Its middle is put where the world has it, as in lying_picture().
	var/list/size = free_view_icon_size(R.icon)
	var/right = (size[1] - 32) / 2 + R.pixel_w + on.pixel_w
	var/up = (size[2] - 32) / 2 + R.pixel_z + on.pixel_z
	var/list/mid = free_view_screen_offset(right, up, quarter)
	I.pixel_w = R.pixel_w + mid[1] - right
	I.pixel_z = R.pixel_z + mid[2] - up
	var/matrix/T = R.transform ? matrix(R.transform) : matrix()
	T.Turn(-quarter)
	I.transform = T
	return I

/// Returns the roof and turret pictures the player has been sent (process_vehicle_roofs(), process_turret_roofs()), each = TRUE.
/datum/free_view/proc/vehicle_tops()
	. = list()
	if (owner.vehicle_roof_images_shown)
		. += owner.vehicle_roof_images_shown
	if (owner.turret_images_shown)
		. += owner.turret_images_shown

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
	if (quarter)
		for (var/image/R as anything in sent)
			if (!R.loc || !R.icon)
				continue
			var/list/copy = tops[R]
			if (!copy || copy[2] != R.appearance || copy[3] != R.loc.dir)
				if (copy)
					gone += copy[1]
				copy = list(lying_top(R), R.appearance, R.loc.dir)
				fresh += copy[1]
			now[R] = copy
			gone += R
	for (var/image/R as anything in tops)
		if (now[R])
			continue
		gone += tops[R][1]
		if (sent[R])
			fresh += R
	tops = now
	owner.images -= gone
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
	if (owner)
		for (var/H in hung)
			owner.images -= hung[H]
		var/list/sent = vehicle_tops()
		for (var/R in tops)
			owner.images -= tops[R][1]
			if (sent[R])
				owner.images |= R
	hung = list()
	tops = list()
