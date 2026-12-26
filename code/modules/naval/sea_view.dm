// ============================================================
// The vehicle under a camera (plan "Free-rotation ocean navigation", phase 3)
// ------------------------------------------------------------
// What a view turns with: the vessel under a player, and any other vehicle
// they ride: cars, trucks and tanks (the frame vehicle whose floor they are
// on), one-tile vehicles such as bikes, forklifts and canoes (the one they
// are buckled to), the railway car they ride, and aircraft (the frame they
// sit in). Airships are built hulls and count as vessels.
// free_view/follow.dm turns the view: for players who ask for it, and for
// every living body on maps that turn camera alignment on (map metadata
// camera_alignment, sea_bearings.dm). There a new arrival starts at a random
// quarter turn (D6), the view keeps its angle ashore (D1), and no needle
// shows north to anyone who cannot tell it. Ghosts see north up (D2).
//
// The whole quarters of a turned view are BYOND's own map rotation
// (client.dir). Movement keys go the way they point on the screen
// (view_key_turned()). Clicks need nothing: Dream Seeker resolves them on
// the turned picture (click test on 2026-12-16).
// ============================================================

/// Returns the vessel whose deck is T: a built hull's craft or a frame ship's axis, or null.
/proc/sea_vessel_at(turf/T)
	if (!T)
		return null
	var/datum/craft/C = craft_at(T)
	if (C && C.body)
		return C
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (istype(F.axis, /obj/structure/vehicleparts/axis/ship))
			return F.axis
	return null

/// Returns the vehicle a camera at where turns with, or null: where is a mob (the one-tile vehicle it rides counts) or a turf (a vessel's deck, a frame vehicle's floor or a railway car).
/proc/camera_vehicle_at(where)
	var/mob/M = null
	if (ismob(where))
		M = where
		if (istype(M.buckled, /obj/structure/vehicle))
			return M.buckled
		where = get_turf(M)
	if (!isturf(where))
		return null
	var/turf/T = where
	// The frame the viewer is in comes first, so an aircraft on a carrier's deck turns its crew, not the carrier. A frame
	// flying overhead in the sky storey is not one they are in.
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis && (!M || storey_same_actual_floor(F, M)))
			return F.axis
	var/V = sea_vessel_at(T)
	if (V)
		return V
	for (var/obj/structure/trains/wagon in T) // any storey: the storey is checked below
		if (!M || storey_same_actual_floor(wagon, M))
			return wagon
	return null

/// Returns TRUE when M drives a vehicle that steers freely by tank keys (a car, tank, bike or canoe): its keys stay keys on the screen, never world directions, since forward, back, left and right go by the vehicle. Ships steer by their wheel instead.
/proc/camera_drives_free(mob/M)
	var/V = camera_vehicle_at(M)
	if (istype(V, /obj/structure/vehicleparts/axis) && !istype(V, /obj/structure/vehicleparts/axis/ship))
		var/obj/structure/vehicleparts/axis/A = V
		return A.free_steer && A.driver == M
	if (istype(V, /obj/structure/vehicle))
		var/obj/structure/vehicle/O = V
		return O.free_steer && O.driver == M
	return FALSE

/// Returns the cardinal direction vehicle V lies square on, or null for no vehicle: a vessel's decks, a frame vehicle's body or a one-tile vehicle's sprite.
/proc/sea_vessel_facing(V)
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		return C.body ? (C.body.heading() || NORTH) : null
	if (istype(V, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = V
		// While it faces the way of a tile step, its own facing is kept aside.
		return A.steer_facing ? A.steer_side : A.dir
	if (istype(V, /obj/structure/vehicle))
		var/obj/structure/vehicle/O = V
		// A free heading names its side; the facing alone turns for each tile step.
		return isnum(O.steer_heading) ? orbit_heading_side(O.steer_heading) : O.dir
	if (istype(V, /obj/structure/trains))
		var/obj/structure/trains/W = V
		return W.dir
	return null

/// Returns the world direction a movement key pointing key on the screen moves along, for a screen whose top is client_dir.
/proc/sea_view_key_world_dir(key, client_dir)
	return turn(key, -dir2angle(client_dir))

/// Returns TRUE when M's camera follows the rule: a living body on a map that aligns the camera.
/proc/camera_align_applies(mob/M)
	return sea_bow_up_rule() && isliving(M)

/client/var/tmp/view_key_routing = -1 // world.time while a turned key is passed to the verb of its world direction.

// Dream Seeker applies a new client.dir as soon as it is set, and the moves of a vessel only with the tick's map, sent once
// the tick is done. A quarter turn takes tens of milliseconds, so a view turned as its rider was moved showed the old deck
// and sea a quarter off for a frame or two (filmed 2026-12-22). While a vessel turns, the views aboard are held, and turned
// together once she is done.
var/global/list/camera_align_held = null // client = list(angle, time, span) of the swing its view is to be drawn in, or TRUE without one.
var/global/camera_align_held_at = -1 // world.time the hold was taken: a turn is over within its tick, so an older hold is a stale one.

/// Holds every client's map rotation until camera_align_release(). Returns TRUE for the caller that must release it, FALSE inside another hold.
/proc/camera_align_hold()
	if (camera_align_held && camera_align_held_at == world.time)
		return FALSE
	camera_align_held = list()
	camera_align_held_at = world.time
	return TRUE

/// Ends the hold and turns each view that was held, drawing its swing.
/proc/camera_align_release()
	var/list/held = camera_align_held
	camera_align_held = null
	for (var/client/C in held)
		var/list/swing = held[C]
		if (islist(swing))
			C.sea_view_swing(swing[1], swing[2], swing[3], FALSE)
		C.camera_align_update(FALSE)
		C.follow_vehicle_moved() // free_view/follow.dm
	// Last of all: making the pictures for a new turn takes a while the first time.
	for (var/client/C in held)
		C.camera_align_apply()

/client/var/tmp/camera_align_next = null // The rotation the map is about to be given (camera_align_apply()), or null.

/// Returns the world direction at the top of this client's screen, counting a rotation about to be given.
/client/proc/camera_align_top()
	return camera_align_next || dir

/// Gives the map the rotation camera_align_update() settled on.
/client/proc/camera_align_apply()
	var/next = camera_align_next
	camera_align_next = null
	if (next && dir != next)
		dir = next

/// Gives this client's map the quarter its turned view is on, north-up without one. A change of rotation lets go of held movement keys, whose release would no longer match.
/// With apply FALSE everything is made ready for the new rotation, and the caller gives it with camera_align_apply().
/client/proc/camera_align_update(apply = TRUE)
	if (camera_align_held && camera_align_held_at == world.time)
		if (!camera_align_held[src])
			camera_align_held[src] = TRUE
		return
	var/want = free_view ? angle2dir(free_view.quarter) : NORTH
	if (camera_align_top() != want)
		if (!free_view)
			camera_align_let_go(mob)
		else if (!free_view.walk_turned())
			camera_align_turn_keys(mob, camera_align_top(), want)
		camera_align_next = want
	// Shadows lie on the map, not the screen: a turned view is sent them turned with it (1713/sun_shadows.dm).
	sun_shadow_turn_update()
	turned_ground_update()
	if (apply)
		camera_align_apply()

// ---- Ground in a turned view ----
#define TURNED_GROUND_RECHECK 20 // ds between looks over the floors of a still turned view
// client.dir turns where every tile is drawn but not the pictures on them, so ground joined to its neighbours by pictures laid along a
// tile's sides (grass, sand and shore edges, floor_icon.dm) showed each edge on the wrong side once the view turned: square holes and
// stray strips along a shore (spin video, 2026-12-21). A turned view is sent, for each joined floor around it, the same tile's picture
// turned with the view: a square tile turned about its middle lies just as the world does. The edge pictures have a state for each of
// eight directions and Dream Seeker may pick another one of them in a turned view (turning the tile alone left it broken in PR 10119),
// so each is sent cut to the one direction it is laid in.
/client/var/tmp/turned_ground_dir = NORTH // the turn the pictures sent were made for
/client/var/tmp/turf/turned_ground_at = null // where they were sent from
/client/var/tmp/list/turned_ground_images = null // lazy: floor = list(image, the floor's appearance it was made from)
/client/var/tmp/turned_ground_checked = 0 // when the floors were last looked over

/// Sends this client, while its map is turned, the joined floors around its eye drawn turned with the view; takes them back once it is north-up.
/// A floor redrawn while the viewer stands still (burnt, a season's grass) is caught by a look over every TURNED_GROUND_RECHECK.
/client/proc/turned_ground_update(recheck = FALSE)
	var/turf/at = get_turf(eye)
	var/top = camera_align_top()
	if (top == turned_ground_dir && at == turned_ground_at && !recheck)
		return
	if (recheck && (top == NORTH || world.time < turned_ground_checked + TURNED_GROUND_RECHECK))
		return
	if (top != turned_ground_dir)
		turned_ground_clear()
	turned_ground_dir = top
	turned_ground_at = at
	if (top == NORTH || !at)
		turned_ground_clear()
		return
	var/matrix/T = matrix()
	T.Turn(-dir2angle(top))
	var/list/size = getviewsize(view)
	var/reach = round(max(size[1], size[2]) / 2) + 2
	var/list/kept = list()
	for (var/turf/floor/F in range(reach, at))
		if (!length(F.overlays))
			continue
		var/list/had = turned_ground_images ? turned_ground_images[F] : null
		if (had && had[2] == F.appearance)
			kept[F] = had
			continue
		if (had)
			images -= had[1]
		var/image/I = turned_ground_image(F, T)
		images += I
		kept[F] = list(I, F.appearance)
	if (turned_ground_images)
		for (var/turf/floor/F in turned_ground_images)
			if (!kept[F])
				var/list/had = turned_ground_images[F]
				images -= had[1]
	turned_ground_images = length(kept) ? kept : null
	turned_ground_checked = world.time
	addtimer(CALLBACK(src, PROC_REF(turned_ground_update), TRUE), TURNED_GROUND_RECHECK, TIMER_UNIQUE)

/// Returns floor F's picture drawn turned by T, in place of F for whoever is sent it.
/proc/turned_ground_image(turf/floor/F, matrix/T)
	var/image/I = new
	I.appearance = F.appearance
	I.icon = turned_ground_cut(F.icon, F.icon_state, F.dir)
	I.icon_state = ""
	I.dir = SOUTH
	var/list/laid = list()
	for (var/piece in F.overlays)
		var/mutable_appearance/P = new(piece)
		if (P.icon)
			P.icon = turned_ground_cut(P.icon, P.icon_state, P.dir)
			P.icon_state = ""
			P.dir = SOUTH
		laid += P
	I.overlays = laid
	I.transform = T
	I.override = TRUE
	I.appearance_flags |= RESET_COLOR | RESET_ALPHA // it hangs on the floor, whose own colour would come over it again
	I.loc = F
	return I

var/global/list/turned_ground_cuts = null // lazy: "icon ref-state-dir" = that one picture

/// Returns the picture that state of from shows in direction facing, as an icon with no other directions.
/proc/turned_ground_cut(from, state, facing)
	if (!from)
		return null
	LAZYINITLIST(turned_ground_cuts)
	var/key = "\ref[from]-[state]-[facing]"
	var/icon/cut = turned_ground_cuts[key]
	if (!cut)
		cut = icon(from, state, facing)
		// A state with only one direction comes back empty when asked for another. One that is out of sight from this side is empty too, but not from every other.
		if (facing != SOUTH && turned_ground_blank(cut) && turned_ground_one_way(from, state))
			cut = icon(from, state, SOUTH)
		turned_ground_cuts[key] = cut
	return cut

/// Returns TRUE when this state is made of one direction only. A dot drawn on a copy of the state comes out in every direction it has.
/proc/turned_ground_one_way(from, state)
	var/icon/whole = icon(from, state)
	whole.DrawBox("#ffffff", 1, 1)
	return !whole.GetPixel(1, 1, null, EAST)

/// Returns TRUE when picture I has nothing drawn on it.
/proc/turned_ground_blank(icon/I)
	for (var/px = 1, px <= I.Width(), px++)
		for (var/py = 1, py <= I.Height(), py++)
			if (I.GetPixel(px, py))
				return FALSE
	return TRUE

/// Takes every turned floor picture off this client.
/client/proc/turned_ground_clear()
	if (turned_ground_images)
		for (var/turf/floor/F in turned_ground_images)
			var/list/had = turned_ground_images[F]
			images -= had[1]
	turned_ground_images = null
	turned_ground_at = null

/// Lets go of everything M's held movement keys are doing (walking, turret rotation, a drone's flight): when the view turns, their release would no longer match the turned axes.
/proc/camera_align_let_go(mob/M)
	if (!M)
		return
	for (var/obj/item/turret_controls/C in M)
		C.stop_rotation()
	if (M.using_drone)
		for (var/obj/item/drone_controller/RC in M.contents)
			RC.stop_move_drone()
	// A driver's held keys mean the same on a turned screen, so a turn held through a quarter carries on.
	if (camera_drives_free(M))
		return
	M.movement_northsouth = null
	M.movement_eastwest = null

/// Carries M's held movement keys over to a view whose top turned from was to now: a walker keeps going the way the key points on the screen, and its release still matches.
/proc/camera_align_turn_keys(mob/M, was, now)
	if (!M || camera_drives_free(M))
		return
	var/by = dir2angle(was) - dir2angle(now)
	var/list/held = list()
	if (M.movement_northsouth)
		held += turn(M.movement_northsouth, by)
	if (M.movement_eastwest)
		held += turn(M.movement_eastwest, by)
	camera_align_let_go(M)
	for (var/d in held)
		if (d & (NORTH | SOUTH))
			M.movement_northsouth = d
		else
			M.movement_eastwest = d

/// Brings the view of M's client, if it goes round with a vehicle, in line with the one underfoot.
/proc/camera_align_update(mob/M)
	if (M && M.client && M.client.follow_vehicle)
		M.client.follow_vehicle_moved()

/// Passes a movement key to the verb of the world direction it points on a turned screen. Returns TRUE when it did, so the key's own verb stops; FALSE on a screen that is not turned, or for a driver whose keys go by the vehicle.
/client/proc/view_key_turned(key, press)
	if (free_view && view_key_routing != world.time && free_view.walk_key(key, press))
		screen_key_controls(key, press)
		return TRUE
	if (dir == NORTH || view_key_routing == world.time || camera_drives_free(mob))
		return FALSE
	var/d = sea_view_key_world_dir(key, dir)
	// A world east or west release stops turret rotation; for a screen up or down key that rotation is kept.
	var/list/kept = null
	if (!press && (key == NORTH || key == SOUTH) && mob)
		kept = list()
		for (var/obj/item/turret_controls/C in mob)
			if (C.is_rotating)
				kept[C] = C.rotating_dir
	view_key_routing = world.time
	switch (d)
		if (NORTH)
			if (press)
				startmovingup()
			else
				stopmovingup()
		if (SOUTH)
			if (press)
				startmovingdown()
			else
				stopmovingdown()
		if (EAST)
			if (press)
				startmovingright()
			else
				stopmovingright()
		if (WEST)
			if (press)
				startmovingleft()
			else
				stopmovingleft()
	view_key_routing = -1
	// Set back in the same tick, so the rotation loop already scheduled carries on.
	for (var/obj/item/turret_controls/C in kept)
		if (!C.is_rotating)
			C.is_rotating = TRUE
			C.rotating_dir = kept[C]
	screen_key_controls(key, press)
	return TRUE

/// Returns what the movement verbs may work as carried controls (wheels, turret controls): none while a turned key is passed on, since those go by the key on the screen (screen_key_controls()).
/client/proc/view_key_controls(mob/M)
	if (view_key_routing == world.time || !M)
		return list()
	return M.contents

/// Works carried vehicle wheels and turret controls by the screen key key, as the movement verbs do on a north-up screen: up and down for forward, reverse and range, left and right for turning.
/client/proc/screen_key_controls(key, press)
	if (!ishuman(mob))
		return
	var/mob/living/human/H = mob
	if (!press)
		if (key == EAST || key == WEST)
			for (var/obj/item/turret_controls/C in H)
				C.stop_rotation()
		return
	switch (key)
		if (NORTH, SOUTH)
			var/back = (key == SOUTH)
			for (var/obj/item/vehicleparts/wheel/modular/MW in H)
				if (MW.control && MW.control.axis && MW.control.axis.reverse != back && MW.control.axis.currentspeed == 0 && !MW.control.axis.moving)
					to_chat(H, back ? "You switch into reverse." : "You switch into forward.")
					playsound(H.loc, 'sound/effects/lever.ogg', 65, TRUE)
					MW.control.axis.reverse = back
			for (var/obj/item/turret_controls/C in H)
				C.increase_distance(back ? -1 : 1)
		if (EAST, WEST)
			var/way = (key == EAST) ? 1 : -1
			for (var/obj/item/vehicleparts/wheel/modular/MW in H)
				MW.turndir(H, way == 1 ? "right" : "left")
			for (var/obj/item/turret_controls/C in H)
				if (!C.is_rotating)
					C.start_rotation(way)
				else if (C.rotating_dir == -way)
					C.stop_rotation()

/// Brings this client's view in line with the body it has just taken. Called when a mob logs in.
/client/proc/camera_align_login()
	camera_align_update()
	follow_vehicle_update() // free_view/follow.dm

// ---- Between the quarters: the vehicle's drawn lean ----
/// Returns the degrees clockwise vehicle V is drawn turned off its facing, or 0.
/proc/sea_vessel_tilt(V)
	if (istype(V, /datum/craft))
		var/datum/craft/C = V
		return C.course_tilt || 0
	if (istype(V, /obj/structure/vehicleparts/axis))
		var/obj/structure/vehicleparts/axis/A = V
		return A.steer_tilt || 0
	if (istype(V, /obj/structure/vehicle))
		var/obj/structure/vehicle/O = V
		return O.steer_tilt || 0
	return 0

/// Updates the cameras of the people carried by offset mover O, after their vehicle was drawn turned anew while standing still.
/proc/camera_align_carried(datum/vehicle_offset/O)
	if (!O || !free_view_following)
		return
	for (var/mob/living/L in O.carried)
		if (L.client)
			L.client.follow_vehicle_moved() // free_view/follow.dm

/// After a body aboard was drawn shifted anew by her lean (it crossed a tile while she leans the same): the view of a player who is that body turns about where it is drawn now.
/proc/sea_view_rider_shifted(atom/movable/A, list/old, list/next)
	if (!ismob(A))
		return
	var/mob/M = A
	if (!M.client || !free_view_following)
		return
	if ((old ? old[1] : 0) != (next ? next[1] : 0) || (old ? old[2] : 0) != (next ? next[2] : 0))
		M.client.follow_vehicle_moved()

/// Returns where rider M is drawn from the middle of a view whose top is client_dir, as list(pixels right, pixels up): the offset his deck's drawn lean gives him (pixel_x/pixel_y, which turn with the map).
/// The camera stands on his tile, not where he is drawn, so a map turned about the middle put her deck a different way off the middle on each side of a quarter turn (her lean flips from +15 to -15): it jumped about 40 px at every quarter turn and stayed there.
/proc/sea_map_turn_rider_at(mob/M, client_dir)
	if (!ismob(M) || (!M.pixel_x && !M.pixel_y))
		return list(0, 0)
	return sea_view_screen_vector(M.pixel_x, M.pixel_y, client_dir)

/// Returns a world offset of (x, y) pixels as list(pixels right, pixels up) on a screen whose top is client_dir.
/proc/sea_view_screen_vector(x, y, client_dir)
	var/a = dir2angle(client_dir || NORTH)
	// A world vector east shows as up on a screen whose top is east: the screen is the world turned anticlockwise by the top's bearing.
	return list(round(x * cos(a) - y * sin(a), 1), round(x * sin(a) + y * cos(a), 1))

/// The vessel under this client turned a quarter, angle degrees anticlockwise, and is drawn swinging round for time: the view turns its quarter at once, so the map is drawn turned back by the same and swings round with her.
/// The camera's own swing round with him (craft/turn_swing.dm) is carried by the map's swing (free_view/follow.dm); if the map does not swing, the camera swings itself.
/// With apply FALSE the caller gives the map its new rotation itself (camera_align_apply()).
/client/proc/sea_view_swing(angle, time, span = 0, apply = TRUE)
	if (camera_align_held && camera_align_held_at == world.time)
		camera_align_held[src] = list(angle, time, span)
		return
	if (free_view && free_view.follow_swing(angle, time, span, apply))
		return
	if (turn_swing_camera && turn_swing_camera[1] == world.time)
		turn_swing_camera_animate()

#undef TURNED_GROUND_RECHECK
