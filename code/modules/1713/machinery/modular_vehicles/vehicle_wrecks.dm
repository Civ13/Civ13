// Wrecks: a land vehicle cut in two (Space Engineers-style vehicle plan, wave 5)
// ------------------------------------------------------------
// When a frame is destroyed outright (frame Destroy() in frame.dm, not just a
// wall breached), the vehicle checks which of its frames still touch the
// frame its axis stands on. It runs only then, so driving costs nothing.
//   - The frames still joined to the axis stay the vehicle.
//   - Every other group breaks off as a wreck. Its wheels, engine, driver's
//     seat and turrets go with it, at their present wear; riders and cargo
//     stay where they stand.
//   - A wreck whose frames still fill a rectangle of 2 by 2 or more gets an
//     axis of its own and is a vehicle again: towable, saved like any other,
//     and its owners can take it apart. A smaller or ragged one stays as
//     loose frames.
// Every broken-off frame remembers when it broke off (wreck_since). Building
// it into a vehicle again clears that. A wreck left more than
// WRECK_DECAY_TIME off any registered land plot (land_registry.dm) falls to
// scrap when the world next loads: its frames become a little steel, and the
// wheels, engine and other parts it carried are left loose. Wrecks on a
// registered plot stay until their owners clear them.
// Boats of ship frames split the same way, and a broken-off section floats
// as a wreck. An aircraft that loses a wing or tail section in the air
// crashes (crash_land()). Submarines, built hulls and spacecraft keep their
// own damage rules: holes flood them and bulkheads hold the water back.
// ============================================================

#define WRECK_DECAY_TIME 6048000 // 7 days, in tenths of a second of world.realtime
#define WRECK_SCRAP_SHEETS 2

/obj/structure/vehicleparts/frame
	var/wreck_since = 0 // world.realtime when this frame broke off a vehicle, or 0

/obj/structure/vehicleparts/axis
	var/wreck = FALSE   // Assembled from a section that broke off another vehicle.
	var/tmp/split_pending = FALSE

/// Called when frame F is destroyed out of this vehicle; checks for a split a tick later.
/obj/structure/vehicleparts/axis/proc/frame_lost(obj/structure/vehicleparts/frame/F)
	if (split_pending || QDELETED(src) || !can_split())
		return
	split_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(split_check)), 1)

/// Returns TRUE for vehicles that break into wrecks: land vehicles and boats of ship frames.
/obj/structure/vehicleparts/axis/proc/can_split()
	return TRUE

// A submarine's pressure hull is its own system (submarine.dm).
/obj/structure/vehicleparts/axis/ship/submarine/can_split()
	return FALSE

// An aircraft that loses a wing or tail section in the air crashes instead.
/obj/structure/vehicleparts/axis/aircraft/can_split()
	return FALSE

/obj/structure/vehicleparts/axis/aircraft/frame_lost(obj/structure/vehicleparts/frame/F)
	var/obj/structure/vehicleparts/frame/car/aircraft/section = F
	if (!istype(section) || !airborne())
		return
	var/group = section.airframe_group()
	if (group == "fuselage")
		return
	for (var/mob/living/L in crew())
		to_chat(L, SPAN_DANGER(group == "tail" ? "The tail tears away!" : "A wing tears away!"))
	crash_land(group == "tail" ? "losing its tail" : "losing a wing")

/// Returns this vehicle's frames that still stand on the map.
/obj/structure/vehicleparts/axis/proc/standing_frames()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis == src && !QDELETED(F) && isturf(F.loc))
			. += F

/// Returns the frames in pool joined to start through their sides, start included.
/proc/vehicle_frames_joined(obj/structure/vehicleparts/frame/start, list/pool)
	. = list(start)
	var/list/queue = list(start)
	while (queue.len)
		var/obj/structure/vehicleparts/frame/F = queue[1]
		queue.Cut(1, 2)
		for (var/d in list(NORTH, SOUTH, EAST, WEST))
			var/turf/T = get_step(F, d)
			for (var/obj/structure/vehicleparts/frame/N in T)
				if ((N in pool) && !(N in .))
					. += N
					queue += N

/// Returns the frame this vehicle's axis stands on, or null.
/obj/structure/vehicleparts/axis/proc/axis_frame(list/frames)
	var/turf/T = get_turf(src)
	for (var/obj/structure/vehicleparts/frame/F in frames)
		if (get_turf(F) == T)
			return F
	return null

/// Splits off every group of frames no longer joined to the axis. Returns the wrecks made (axes or frame lists).
/obj/structure/vehicleparts/axis/proc/split_check()
	split_pending = FALSE
	. = list()
	if (QDELETED(src) || !isturf(loc) || !can_split())
		return
	// A lowered ramp stands a tile off its body on purpose (vehicle_joints.dm).
	if (joints_out > 0)
		return
	var/list/frames = standing_frames()
	var/obj/structure/vehicleparts/frame/home = axis_frame(frames)
	if (!home)
		return
	var/list/kept = vehicle_frames_joined(home, frames)
	var/list/loose = frames - kept
	if (!loose.len)
		return
	while (loose.len)
		var/list/section = vehicle_frames_joined(loose[1], loose)
		loose -= section
		. += list(break_off(section))
	settle_after_split()
	visible_message(SPAN_DANGER("\The [src] breaks apart!"))

/// Unbinds section's frames and parts from this vehicle and makes them a wreck. Returns its axis, or the loose frames.
/obj/structure/vehicleparts/axis/proc/break_off(list/section)
	var/list/tiles = list()
	for (var/obj/structure/vehicleparts/frame/F in section)
		tiles += get_turf(F)
	for (var/obj/structure/vehicleparts/movement/M in wheels.Copy())
		var/obj/structure/vehicleparts/frame/F = M.connected
		if (!(F in section))
			continue
		if (F.mwheel == M)
			SET_LAZY_ON(F, mwheel, null)
		M.forceMove(get_turf(F))
		SET_LAZY_ON(M, axis, null)
		SET_LAZY_ON(M, connected, null)
		M.update_icon()
		wheels -= M
	for (var/obj/structure/vehicleparts/movement/sail/M in masts.Copy())
		if (get_turf(M) in tiles)
			SET_LAZY_ON(M, axis, null)
			M.anchored = FALSE
			M.update_icon()
			masts -= M
	if (engine && (get_turf(engine) in tiles))
		if (engine.fueltank)
			engine.fueltank.anchored = FALSE
			SET_LAZY_ON(engine, fueltank, null)
		engine.on = FALSE
		engine.anchored = FALSE
		SET_LAZY(engine, null)
	if (wheel && wheel.drivingchair && (get_turf(wheel.drivingchair) in tiles))
		var/obj/structure/bed/chair/drivers/D = wheel.drivingchair
		SET_LAZY_ON(wheel, control, null)
		SET_LAZY_ON(D, axis, null)
		D.anchored = FALSE
		SET_LAZY(wheel, null)
		SET_LAZY(driver, null)
	for (var/obj/structure/turret/built/B in built_turrets())
		if (get_turf(B) in tiles)
			B.release()
	var/old_name = name
	for (var/obj/structure/vehicleparts/frame/F in section)
		components -= F
		transporting -= F
		SET_LAZY_ON(F, axis, null)
		F.name = initial(F.name)
		F.wreck_since = world.realtime
		F.update_icon()
	return make_wreck(section, old_name)

/// Gives a broken-off section an axis of its own when its frames fill a rectangle. Returns that axis, or the loose frames.
/obj/structure/vehicleparts/axis/proc/make_wreck(list/section, old_name)
	if (section.len < 4)
		return section
	var/wreck_type = /obj/structure/vehicleparts/axis/car
	if (ship)
		wreck_type = istype(src, /obj/structure/vehicleparts/axis/ship/heavy) ? /obj/structure/vehicleparts/axis/ship/heavy : /obj/structure/vehicleparts/axis/ship
	else if (istype(src, /obj/structure/vehicleparts/axis/heavy))
		wreck_type = /obj/structure/vehicleparts/axis/heavy
	var/obj/structure/vehicleparts/frame/first = section[1]
	var/obj/structure/vehicleparts/axis/W = new wreck_type(get_turf(first))
	W.name = ship ? "wrecked boat section" : "wrecked [old_name]"
	if (W.assemble(dir))
		qdel(W)
		return section
	W.wreck = TRUE
	for (var/obj/structure/vehicleparts/frame/F in section)
		F.wreck_since = world.realtime // assemble() clears it for a rebuilt vehicle
	return W

/// Rebuilds this vehicle's corners and layout from the frames it kept.
/obj/structure/vehicleparts/axis/proc/settle_after_split()
	var/list/old_corners = corners.Copy()
	check_corners()
	for (var/i in 1 to 4)
		if (!corners[i])
			var/obj/O = old_corners[i]
			corners[i] = (O in components) ? O : axis_frame(standing_frames())
	matrix = list()
	check_matrix()
	for (var/obj/O in components)
		O.update_icon()

// ---- Decay ----

/// Returns TRUE when this wrecked frame has lain past its time off any registered plot.
/obj/structure/vehicleparts/frame/proc/wreck_decay_due(now = world.realtime)
	if (!wreck_since || now - wreck_since < WRECK_DECAY_TIME)
		return FALSE
	if (axis && !axis.wreck)
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	return !(map && map.land_plot_at(T))

/// Lets this frame, or the wreck it belongs to, fall to scrap when its time is up. Returns TRUE when it did.
/obj/structure/vehicleparts/frame/proc/wreck_decay_check(now = world.realtime)
	if (QDELETED(src) || !wreck_decay_due(now))
		return FALSE
	if (axis)
		axis.wreck_decay()
		return TRUE
	wreck_to_scrap()
	return TRUE

/// Takes this wreck apart and lets every frame of it fall to scrap.
/obj/structure/vehicleparts/axis/proc/wreck_decay()
	if (!wreck || QDELETED(src))
		return
	var/list/frames = standing_frames()
	take_apart()
	for (var/obj/structure/vehicleparts/frame/F in frames)
		F.wreck_to_scrap()
	qdel(src)

/// Replaces this loose frame with a little steel.
/obj/structure/vehicleparts/frame/proc/wreck_to_scrap()
	var/turf/T = get_turf(src)
	if (T)
		new /obj/item/stack/material/steel(T, WRECK_SCRAP_SHEETS)
	SET_LAZY(axis, null)
	broken = TRUE
	qdel(src)

/// Returns plain words on a broken-off frame, or null.
/obj/structure/vehicleparts/frame/proc/wreck_words()
	if (!wreck_since && !(axis && axis.wreck))
		return null
	var/ends = (map && map.land_plot_at(get_turf(src))) ? "" : " Left off a registered plot for a week, it rusts away to scrap."
	if (axis)
		return "It is a section that broke off another vehicle. Tow it away, or take it apart for its parts.[ends]"
	return "It broke off a vehicle. Set an axis on it to build it into a vehicle again.[ends]"

#undef WRECK_DECAY_TIME
#undef WRECK_SCRAP_SHEETS
