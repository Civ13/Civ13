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
// Every broken-off frame remembers when it broke off (wreck_since), for decay.
// Ships, aircraft and spacecraft are left to their own damage rules.
// ============================================================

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

/// Returns TRUE for vehicles that break into wrecks: land vehicles only.
/obj/structure/vehicleparts/axis/proc/can_split()
	return !ship

/obj/structure/vehicleparts/axis/aircraft/can_split()
	return FALSE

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
			F.mwheel = null
		M.forceMove(get_turf(F))
		M.axis = null
		M.connected = null
		M.update_icon()
		wheels -= M
	for (var/obj/structure/vehicleparts/movement/sail/M in masts.Copy())
		if (get_turf(M) in tiles)
			M.axis = null
			M.anchored = FALSE
			M.update_icon()
			masts -= M
	if (engine && (get_turf(engine) in tiles))
		if (engine.fueltank)
			engine.fueltank.anchored = FALSE
			engine.fueltank = null
		engine.on = FALSE
		engine.anchored = FALSE
		engine = null
	if (wheel && wheel.drivingchair && (get_turf(wheel.drivingchair) in tiles))
		var/obj/structure/bed/chair/drivers/D = wheel.drivingchair
		wheel.control = null
		D.axis = null
		D.anchored = FALSE
		wheel = null
		driver = null
	for (var/obj/structure/turret/built/B in built_turrets())
		if (get_turf(B) in tiles)
			B.release()
	var/old_name = name
	for (var/obj/structure/vehicleparts/frame/F in section)
		components -= F
		transporting -= F
		F.axis = null
		F.name = initial(F.name)
		F.wreck_since = world.realtime
		F.update_icon()
	return make_wreck(section, old_name)

/// Gives a broken-off section an axis of its own when its frames fill a rectangle. Returns that axis, or the loose frames.
/obj/structure/vehicleparts/axis/proc/make_wreck(list/section, old_name)
	if (section.len < 4)
		return section
	var/wreck_type = istype(src, /obj/structure/vehicleparts/axis/heavy) ? /obj/structure/vehicleparts/axis/heavy : /obj/structure/vehicleparts/axis/car
	var/obj/structure/vehicleparts/frame/first = section[1]
	var/obj/structure/vehicleparts/axis/W = new wreck_type(get_turf(first))
	W.name = "wrecked [old_name]"
	if (W.assemble(dir))
		qdel(W)
		return section
	W.wreck = TRUE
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

/// Returns plain words on a broken-off frame, or null.
/obj/structure/vehicleparts/frame/proc/wreck_words()
	if (!wreck_since && !(axis && axis.wreck))
		return null
	if (axis)
		return "It is a section that broke off another vehicle. Tow it away, or take it apart for its parts."
	return "It broke off a vehicle. Set an axis on it to build it into a vehicle again."
