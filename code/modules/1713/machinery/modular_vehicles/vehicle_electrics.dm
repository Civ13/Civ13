// ============================================================
// Battery, hand crank, headlights and jacks (docs/vehicle-maintenance.md, part 3)
// ------------------------------------------------------------
// A car or heavy vehicle starts from its battery. Every start draws a share
// of the charge and driving puts it back. With no battery, or a flat one,
// the engine starts by hand crank instead: stand next to the engine and start
// it. Cranking takes a few seconds and does not always catch. A vehicle comes
// with a full battery; taking it out leaves the crank.
//
// Headlights bolt onto the front row of frames. They light up while the
// engine runs and the battery holds charge, and only a hit smashes them.
//
// A jack goes under a frame that carries a wheel or track. A jacked vehicle
// cannot drive off, and a wheel comes off only from a jacked corner; putting
// a wheel on an empty corner needs no jack.
//
// The wrench takes things off: with one in hand, use it on a frame to lower
// its jack, take off its wheel (jacked), take out the battery (the engine's
// frame), unbolt a headlight, or unbolt a door or panel (vehicle_body_parts.dm).
// Fitting a battery or headlight: hold it with a wrench in the other hand.
// ============================================================

#define VEHICLE_BATTERY_FULL 100
#define VEHICLE_BATTERY_NONE -1
#define VEHICLE_START_CHARGE 10
#define VEHICLE_CHARGE_PER_TILE 0.4
#define VEHICLE_LAMP_DRAIN_PER_TILE 0.05
#define VEHICLE_CRANK_TIME (3 SECONDS)
#define VEHICLE_CRANK_CHANCE 65
#define VEHICLE_COLD_START_THRESHOLD_C 0
#define VEHICLE_COLD_CRANK_PENALTY_PER_C 1
#define VEHICLE_HEADLIGHT_SMASH_CHANCE 20
#define VEHICLE_ELECTRICS_WORK_TIME (4 SECONDS)
#define VEHICLE_WHEEL_SWAP_TIME (6 SECONDS)
#define VEHICLE_HEADLIGHT_RANGE 5
#define VEHICLE_HEADLIGHT_POWER 2
#define VEHICLE_HEADLIGHT_COLOR "#FFF6D0"

// ------------------------------------------------------------ items

/obj/item/car_battery
	name = "car battery"
	desc = "A lead-acid starter battery. Hold it with a wrench in your other hand and use it on the frame that holds a car's engine to fit it. A charged battery starts the engine at once; without one the engine has to be cranked by hand."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "car_battery"
	w_class = ITEM_SIZE_NORMAL
	var/charge = VEHICLE_BATTERY_FULL

/obj/item/car_battery/examine(mob/user)
	..()
	to_chat(user, "It holds [round(charge)]% charge.")

/obj/item/headlight
	name = "headlight"
	desc = "A sealed headlamp. Hold it with a wrench in your other hand and use it on a frame at the front of a vehicle to bolt it on. It lights the road while the engine runs on a charged battery."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "headlight"
	w_class = ITEM_SIZE_SMALL

/obj/item/vehicle_jack
	name = "screw jack"
	desc = "A scissor jack wound up by hand. Use it on a vehicle frame that carries a wheel or track to lift that corner: the vehicle cannot drive while it stands on a jack, and a wheel comes off only from a lifted corner. A wrench lowers it again."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "screw_jack"
	w_class = ITEM_SIZE_NORMAL
	var/lift_time = 8 SECONDS

/obj/item/vehicle_jack/hydraulic
	name = "hydraulic jack"
	desc = "A trolley jack with a hydraulic ram. It lifts a vehicle corner much faster than a screw jack. Use it on a vehicle frame that carries a wheel or track; a wrench lowers it again."
	icon_state = "hydraulic_jack"
	w_class = ITEM_SIZE_LARGE
	lift_time = 3 SECONDS

// ------------------------------------------------------------ state

/obj/structure/vehicleparts/axis
	// Battery charge 0-100, or VEHICLE_BATTERY_NONE when it has been taken out.
	var/battery_charge = VEHICLE_BATTERY_FULL

/obj/structure/vehicleparts/frame
	// 0 none, 1 fitted, -1 smashed.
	var/headlight = 0
	// The type of the jack standing under this frame, or null.
	var/jacked = null
	var/tmp/headlight_lit = FALSE

/// Returns TRUE when this vehicle has a lead-acid starter battery and hand crank.
/obj/structure/vehicleparts/axis/proc/uses_starter()
	if (!istype(src, /obj/structure/vehicleparts/axis/car) && !istype(src, /obj/structure/vehicleparts/axis/heavy))
		return FALSE
	// A rover's electric drive runs off its battery pack (space/surface_rovers.dm).
	if (istype(engine, /obj/structure/engine/internal/electric_drive))
		return FALSE
	return TRUE

/// Returns TRUE when this vehicle supports headlights, jacks and wrench jobs (cars, heavy vehicles and electric rovers).
/obj/structure/vehicleparts/axis/proc/has_electrics()
	return istype(src, /obj/structure/vehicleparts/axis/car) || istype(src, /obj/structure/vehicleparts/axis/heavy)

/// Returns the starter battery charge needed to crank the engine at the local ambient temperature (higher in sub-zero cold).
/obj/structure/vehicleparts/axis/proc/cold_start_charge_needed()
	var/turf/T = get_turf(src)
	var/temp = T ? T.outside_ambient_c() : null
	if (isnull(temp) && weather_air && T)
		temp = weather_air_temp_at(T)
	if (isnull(temp) || temp >= VEHICLE_COLD_START_THRESHOLD_C)
		return VEHICLE_START_CHARGE
	return min(20, VEHICLE_START_CHARGE + round((-temp) * 0.4))

/// Returns the hand-crank catch probability at the local ambient temperature (lower in sub-zero cold).
/obj/structure/vehicleparts/axis/proc/cold_hand_crank_chance(base_chance = VEHICLE_CRANK_CHANCE)
	var/turf/T = get_turf(src)
	var/temp = T ? T.outside_ambient_c() : null
	if (isnull(temp) && weather_air && T)
		temp = weather_air_temp_at(T)
	if (isnull(temp) || temp >= VEHICLE_COLD_START_THRESHOLD_C)
		return base_chance
	return max(35, base_chance - round((-temp) * VEHICLE_COLD_CRANK_PENALTY_PER_C))

/// Returns TRUE when the battery holds enough charge to start the engine.
/obj/structure/vehicleparts/axis/proc/battery_can_start()
	return battery_charge >= max(VEHICLE_START_CHARGE, cold_start_charge_needed())

/// Returns TRUE when the headlights should shine: engine running on a battery or rover charge.
/obj/structure/vehicleparts/axis/proc/headlights_powered()
	if (!engine || !engine.on)
		return FALSE
	if (istype(engine, /obj/structure/engine/internal/electric_drive))
		return engine.fueltank && engine.fueltank.reagents && engine.fueltank.reagents.get_reagent_amount("rover_charge") > 0
	return battery_charge > 0

/// Returns the vehicle this engine drives, or null.
/obj/structure/engine/proc/vehicle_axis()
	for (var/obj/structure/vehicleparts/frame/F in loc)
		if (F.axis && F.axis.engine == src)
			return F.axis
	return null

// ------------------------------------------------------------ starting

// turn_on() (engines/internal_combustion.dm) asks this once the fuel checks
// pass. A start with no one at the controls is left to the caller.
/// Returns TRUE when the engine may start: from the battery, or by user cranking it by hand.
/obj/structure/engine/internal/proc/vehicle_starter(mob/user)
	if (!user)
		return TRUE
	var/obj/structure/vehicleparts/axis/A = vehicle_axis()
	if (!A || !A.uses_starter())
		return TRUE
	if (A.battery_can_start())
		A.battery_charge = max(0, A.battery_charge - max(VEHICLE_START_CHARGE, A.cold_start_charge_needed()))
		return A.outbreak_engine_catches(user) // outbreak/car_trade.dm
	var/why = A.battery_charge == VEHICLE_BATTERY_NONE ? "has no battery" : (A.battery_charge >= VEHICLE_START_CHARGE ? "battery is too sluggish in the cold" : "battery is flat")
	if (!(user.Adjacent(src) || get_turf(user) == get_turf(src)))
		to_chat(user, SPAN_WARNING("\The [A] [why]. Stand next to \the [src] and start it to crank it by hand."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] cranks \the [src] by hand."), SPAN_NOTICE("\The [A] [why]: you crank \the [src] by hand."))
	playsound(loc, 'sound/machines/click.ogg', 35, FALSE, 3)
	if (!do_after(user, VEHICLE_CRANK_TIME, src) || on || QDELETED(src))
		return FALSE
	if (!prob(A.cold_hand_crank_chance(VEHICLE_CRANK_CHANCE)))
		user.visible_message(SPAN_WARNING("\The [src] coughs and does not catch."), SPAN_WARNING("\The [src] coughs and does not catch. Try again."))
		playsound(loc, ending_snd, 35, FALSE, 3)
		return FALSE
	return TRUE

/// Charges the battery for one tile driven, less what lit headlights draw. Called by wear_running_gear().
/obj/structure/vehicleparts/axis/proc/charge_battery_tile()
	if (battery_charge == VEHICLE_BATTERY_NONE || !engine || !engine.on || !uses_starter())
		return
	var/lamps = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.headlight_lit)
			lamps++
	battery_charge = clamp(battery_charge + VEHICLE_CHARGE_PER_TILE - lamps * VEHICLE_LAMP_DRAIN_PER_TILE, 0, VEHICLE_BATTERY_FULL)
	if (lamps && battery_charge <= 0)
		refresh_headlights()
	share_battery_tile()

/// Evens out the battery with every vehicle joined by fuel and power lines, a little each tile driven (vehicle_tow.dm).
/obj/structure/vehicleparts/axis/proc/share_battery_tile()
	for (var/obj/structure/vehicleparts/axis/partner in line_partners())
		if (partner.battery_charge == VEHICLE_BATTERY_NONE || !partner.uses_starter())
			continue
		var/gap = battery_charge - partner.battery_charge
		if (abs(gap) < 1)
			continue
		var/step = min(VEHICLE_CHARGE_PER_TILE, abs(gap) / 2) * (gap > 0 ? 1 : -1)
		battery_charge -= step
		partner.battery_charge += step

// ------------------------------------------------------------ headlights

/// Lights or darkens every headlight on the vehicle to match the engine and battery.
/obj/structure/vehicleparts/axis/proc/refresh_headlights()
	var/powered = headlights_powered()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/lit = powered && F.headlight == 1 && !F.headlight_switched_off // switch: vehicle_part_groups.dm
		if (lit == F.headlight_lit)
			continue
		F.headlight_lit = lit
		if (lit)
			F.set_light(VEHICLE_HEADLIGHT_RANGE, VEHICLE_HEADLIGHT_POWER, VEHICLE_HEADLIGHT_COLOR)
		else
			F.set_light(0)
		F.update_icon()

// The engine's update_icon() (engines/engines.dm) calls this on every start and stop.
/// Refreshes the headlights of the vehicle this engine drives.
/obj/structure/engine/proc/refresh_vehicle_lights()
	var/obj/structure/vehicleparts/axis/A = vehicle_axis()
	if (A)
		A.refresh_headlights()

/// Returns TRUE when this frame is on the vehicle's front row, where a headlight fits.
/obj/structure/vehicleparts/frame/proc/front_frame()
	if (!axis)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in get_step(src, axis.dir))
		if (F.axis == axis)
			return FALSE
	return TRUE

/// Returns TRUE when this frame's vehicle takes headlights, jacks and wrench jobs.
/obj/structure/vehicleparts/frame/proc/electrics_vehicle()
	return axis && axis.has_electrics()

/// Returns TRUE when this frame holds the vehicle's engine, where the battery goes.
/obj/structure/vehicleparts/frame/proc/engine_frame()
	return axis && axis.engine && get_turf(axis.engine) == get_turf(src)

// ------------------------------------------------------------ icons, hits, examine

// The frame's update_icon() (frame_icons.dm) calls this after it clears its overlays.
/// Adds the headlight and jack overlays for this frame.
/obj/structure/vehicleparts/frame/proc/add_electrics_overlays()
	if (headlight && axis)
		var/state = headlight < 0 ? "headlight_smashed" : (headlight_lit ? "headlight_on" : "headlight_off")
		overlays += image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state=state, layer=VEHICLE_EDGE_OVERLAY_LAYER, dir=axis.dir)
	if (jacked)
		overlays += image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="jacked", layer=VEHICLE_EDGE_OVERLAY_LAYER)

// parts_hit() (vehicle_wear.dm) calls this for every hit on the frame.
/// Smashes this frame's headlight on some hits.
/obj/structure/vehicleparts/frame/proc/electrics_hit(obj/item/projectile/proj)
	if (headlight != 1 || !prob(VEHICLE_HEADLIGHT_SMASH_CHANCE))
		return
	smash_headlight()

/// Smashes the headlight on this frame.
/obj/structure/vehicleparts/frame/proc/smash_headlight()
	if (headlight != 1)
		return
	headlight = -1
	headlight_lit = FALSE
	set_light(0)
	visible_message(SPAN_WARNING("A headlight of \the [src] smashes!"))
	playsound(loc, "shatter", 50, TRUE)
	update_icon()

/// Tells user about this frame's headlight, jack and, on the engine's frame, the battery.
/obj/structure/vehicleparts/frame/proc/electrics_examine(mob/user)
	if (headlight > 0)
		to_chat(user, "A headlight is fitted here[headlight_lit ? " and lit" : ""].")
	else if (headlight < 0)
		to_chat(user, SPAN_WARNING("The headlight here is smashed."))
	if (jacked)
		to_chat(user, SPAN_NOTICE("This corner stands on a jack: the vehicle cannot drive."))
	if (engine_frame() && axis.uses_starter())
		if (axis.battery_charge == VEHICLE_BATTERY_NONE)
			to_chat(user, SPAN_WARNING("There is no battery: the engine has to be cranked by hand."))
		else if (!axis.battery_can_start())
			if (axis.battery_charge >= VEHICLE_START_CHARGE)
				to_chat(user, SPAN_WARNING("The battery is too sluggish in the cold ([round(axis.battery_charge)]%): the engine has to be cranked by hand."))
			else
				to_chat(user, SPAN_WARNING("The battery is flat ([round(axis.battery_charge)]%): the engine has to be cranked by hand."))
		else
			to_chat(user, "The battery holds [round(axis.battery_charge)]% charge.")

/// Returns the first frame of this vehicle standing on a jack, or null.
/obj/structure/vehicleparts/axis/proc/jacked_frame()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.jacked)
			return F
	return null

/// Returns TRUE when at least one headlight on this vehicle is currently switched on and powered.
/obj/structure/vehicleparts/axis/proc/has_lit_headlight()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.headlight_lit || (F.headlight > 0 && headlights_powered()))
			return TRUE
	return FALSE

/// Warns a high-gear driver moving through fog or dark night without active headlights.
/obj/structure/vehicleparts/axis/proc/fog_headlight_warning()
	if (ship || !uses_load_factor() || istype(src, /obj/structure/vehicleparts/axis/aircraft))
		return FALSE
	if (!driver || QDELETED(driver) || currentspeed < 3 || has_lit_headlight())
		return FALSE
	var/in_fog = weather_fog_level(src) == "fog"
	var/in_dark = !in_fog && weather_fog_night() && has_electrics()
	if (!in_fog && !in_dark)
		return FALSE
	if (world.time >= fog_warn_at)
		fog_warn_at = world.time + 100
		to_chat(driver, SPAN_WARNING(in_fog ? "Dense fog ahead! Working headlights or slower speed below 3rd gear advised." : "Dark night ahead! Working headlights or slower speed below 3rd gear advised."))
	return TRUE

// ------------------------------------------------------------ fitting and removing

/// Fits battery B into this frame's vehicle. Returns TRUE when it went in.
/obj/structure/vehicleparts/frame/proc/fit_battery(obj/item/car_battery/B)
	if (!engine_frame() || !axis || !axis.uses_starter() || axis.battery_charge != VEHICLE_BATTERY_NONE)
		return FALSE
	axis.battery_charge = clamp(B.charge, 0, VEHICLE_BATTERY_FULL)
	axis.refresh_headlights()
	return TRUE

/// Takes the battery out of this frame's vehicle and returns it at loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_battery(loc)
	if (!engine_frame() || !axis || !axis.uses_starter() || axis.battery_charge == VEHICLE_BATTERY_NONE)
		return null
	var/obj/item/car_battery/B = new(loc)
	B.charge = axis.battery_charge
	axis.battery_charge = VEHICLE_BATTERY_NONE
	axis.refresh_headlights()
	return B

/// Bolts a headlight onto this frame. Returns TRUE when it went on.
/obj/structure/vehicleparts/frame/proc/fit_headlight()
	if (headlight || !electrics_vehicle() || !front_frame())
		return FALSE
	headlight = 1
	axis.refresh_headlights()
	update_icon()
	return TRUE

/// Unbolts this frame's headlight; returns it (or glass from a smashed one) at loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_headlight(loc)
	if (!headlight)
		return null
	var/obj/item/I
	if (headlight > 0)
		I = new /obj/item/headlight(loc)
	else
		I = new /obj/item/weapon/material/shard(loc)
	headlight = 0
	headlight_lit = FALSE
	set_light(0)
	update_icon()
	return I

/// Puts jack J under this frame. Returns TRUE when it took the jack.
/obj/structure/vehicleparts/frame/proc/raise_on_jack(obj/item/vehicle_jack/J)
	if (jacked || !mwheel || !electrics_vehicle())
		return FALSE
	jacked = J.type
	if (axis)
		axis.currentspeed = 0
	update_icon()
	return TRUE

/// Lowers this frame off its jack and returns the jack at loc, or null.
/obj/structure/vehicleparts/frame/proc/lower_jack(loc)
	if (!jacked)
		return null
	var/path = jacked
	jacked = null
	update_icon()
	return new path(loc)

/// Takes the wheel or track off this jacked frame and returns it at loc, or null.
/obj/structure/vehicleparts/frame/proc/remove_wheel(loc)
	if (!jacked || !mwheel)
		return null
	var/obj/structure/vehicleparts/movement/W = mwheel
	if (W.axis)
		while (W in W.axis.wheels)
			W.axis.wheels -= W
	SET_LAZY(mwheel, null)
	SET_LAZY_ON(W, axis, null)
	SET_LAZY_ON(W, connected, null)
	W.invisibility = 0
	W.forceMove(loc)
	W.update_icon()
	update_icon()
	return W

/// Returns the wrench jobs on this frame for user H, as label = job.
/obj/structure/vehicleparts/frame/proc/wrench_jobs(mob/living/human/H)
	var/list/jobs = list()
	if (!electrics_vehicle())
		return jobs
	if (jacked && mwheel && !wheel_chained())
		jobs["Take off the [mwheel.ntype]"] = "wheel"
	if (mwheel && mwheel.upgrade)
		var/obj/item/wheel_upgrade/U = wheel_upgrade_type(mwheel.upgrade)
		if (jacked || !initial(U.needs_jack))
			jobs["Take off the [wheel_upgrade_name(mwheel.upgrade)]"] = "upgrade"
	if (jacked)
		jobs["Lower the jack"] = "jack"
	if (headlight)
		jobs[headlight > 0 ? "Unbolt the headlight" : "Clear the smashed headlight"] = "headlight"
	if (engine_frame() && axis.uses_starter() && axis.battery_charge != VEHICLE_BATTERY_NONE)
		jobs["Take out the battery"] = "battery"
	if (removable_body_sides().len)
		jobs["Unbolt a door, window or panel"] = "body"
	outbreak_car_jobs(jobs) // outbreak/car_trade.dm
	return jobs

/// Returns the picture for wrench job id in the picker: a type path or the wheel itself.
/obj/structure/vehicleparts/frame/proc/wrench_job_icon(job)
	switch (job)
		if ("wheel")
			return mwheel
		if ("jack")
			return jacked
		if ("headlight")
			return /obj/item/headlight
		if ("battery")
			return /obj/item/car_battery
		if ("upgrade")
			return mwheel ? wheel_upgrade_type(mwheel.upgrade) : /obj/item/wheel_upgrade/snow_chains
		if ("engine")
			return /obj/item/machine_part/gear
		if ("exhaust")
			return /obj/item/car_exhaust
	return /obj/item/vehicle_body_part

/// Returns what wrench job id does, for the picker.
/obj/structure/vehicleparts/frame/proc/wrench_job_desc(job)
	switch (job)
		if ("wheel")
			return "Unbolt the [mwheel ? mwheel.ntype : "wheel"] from the lifted corner. A new one goes on by dragging it onto the frame."
		if ("jack")
			return "Let this corner down and take the jack back. The vehicle can drive again."
		if ("headlight")
			return headlight > 0 ? "Unbolt the headlight whole." : "Clear the broken lamp away so a new headlight can go on."
		if ("battery")
			return "Take the battery out with its charge. Without one the engine has to be cranked by hand."
		if ("upgrade")
			return "Take the [mwheel ? wheel_upgrade_name(mwheel.upgrade) : "upgrade"] off the [mwheel ? mwheel.ntype : "wheel"] and keep it."
		if ("engine")
			return "Put the engine in better order. It takes a machine part and the repair manual for this sort of car."
		if ("exhaust")
			return "Unbolt the exhaust and keep it. Without one the car is twice as loud."
	return "Choose a side and unbolt its door, window or panel."

// parts_attackby() (vehicle_wear.dm) calls this before the body parts.
/// Handles batteries, headlights, jacks and wrench jobs used on this frame by H. Returns TRUE when it took the action.
/obj/structure/vehicleparts/frame/proc/electrics_attackby(obj/item/I, mob/living/human/H)
	if (istype(I, /obj/item/vehicle_jack))
		if (!electrics_vehicle())
			return FALSE
		jack_by(I, H)
		return TRUE
	if (istype(I, /obj/item/car_exhaust))
		return fit_exhaust(I, H) // outbreak/car_trade.dm
	if (istype(I, /obj/item/car_battery))
		if (!axis || !axis.uses_starter())
			return FALSE
		fit_electric_by(I, H)
		return TRUE
	if (istype(I, /obj/item/headlight))
		if (!electrics_vehicle())
			return FALSE
		fit_electric_by(I, H)
		return TRUE
	if (!is_tool(I, TOOL_WRENCH) || !axis)
		return FALSE
	var/list/jobs = wrench_jobs(H)
	if (!jobs.len || (jobs.len == 1 && jobs[jobs[1]] == "body"))
		return FALSE // body parts alone: vehicle_body_parts.dm asks for the side
	if (has_door_lock() && !door_unlocked && !door_inside(H))
		to_chat(H, SPAN_WARNING("\The [src] is locked. Its parts come off only from inside."))
		return TRUE
	var/label = jobs[1]
	if (jobs.len > 1)
		var/list/options = list()
		for (var/L in jobs)
			options += list(picker_option(L, wrench_job_desc(jobs[L]), wrench_job_icon(jobs[L]), value = L))
		label = pick_option(H, "What do you do with the wrench?", "Vehicle", options)
	var/job = label ? jobs[label] : null
	if (!job || !(Adjacent(H) || get_turf(H) == get_turf(src)))
		return TRUE
	if (job == "body")
		return body_parts_attackby(I, H)
	wrench_job_by(job, H)
	return TRUE

// The procs below are shared by the hand and the Inspect vehicle window
// (vehicle_inspection.dm), which puts the tools in H's hands first.

/// H puts jack J under this frame. Returns TRUE when the frame went up.
/obj/structure/vehicleparts/frame/proc/jack_by(obj/item/vehicle_jack/J, mob/living/human/H)
	if (jacked)
		to_chat(H, SPAN_WARNING("\The [src] already stands on a jack."))
		return FALSE
	if (!mwheel)
		to_chat(H, SPAN_WARNING("Put the jack under a frame that carries a wheel or track."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts jacking up \the [src]."))
	if (!do_after(H, trade_time(H, J.lift_time, "mechanic"), src) || QDELETED(J) || J.loc != H)
		return FALSE
	if (!raise_on_jack(J))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] jacks up \the [src]."))
	qdel(J)
	return TRUE

/// H fits battery or headlight I to this frame, with a wrench in the other hand. Returns TRUE when it went on.
/obj/structure/vehicleparts/frame/proc/fit_electric_by(obj/item/I, mob/living/human/H)
	var/obj/item/W = H.get_inactive_hand()
	if (!W || !is_tool(W, TOOL_WRENCH))
		to_chat(H, SPAN_WARNING("Hold a wrench in your other hand to fit \the [I]."))
		return FALSE
	var/battery = istype(I, /obj/item/car_battery)
	if (battery && !engine_frame())
		to_chat(H, SPAN_WARNING("The battery goes on the frame that holds the engine."))
		return FALSE
	if (battery && axis.battery_charge != VEHICLE_BATTERY_NONE)
		to_chat(H, SPAN_WARNING("\The [axis] already has a battery. Take the old one out with a wrench first."))
		return FALSE
	if (!battery && headlight)
		to_chat(H, SPAN_WARNING("\The [src] already has a headlight."))
		return FALSE
	if (!battery && !front_frame())
		to_chat(H, SPAN_WARNING("Headlights go on the front row of the vehicle."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts fitting \the [I] to \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_ELECTRICS_WORK_TIME, "mechanic"), src) || QDELETED(I) || I.loc != H)
		return FALSE
	if (!(battery ? fit_battery(I) : fit_headlight()))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] fits \the [I] to \the [src]."))
	qdel(I)
	return TRUE

/// H does wrench job id ("wheel", "jack", "headlight" or "battery") on this frame. Returns TRUE when it was done.
/obj/structure/vehicleparts/frame/proc/wrench_job_by(job, mob/living/human/H)
	var/list/jobs = wrench_jobs(H)
	var/label = null
	for (var/L in jobs)
		if (jobs[L] == job)
			label = L
	if (!label || job == "body")
		return FALSE
	if (job == "engine" || job == "exhaust")
		return outbreak_car_job(job, H) // outbreak/car_trade.dm
	var/time = job == "wheel" ? VEHICLE_WHEEL_SWAP_TIME : VEHICLE_ELECTRICS_WORK_TIME
	H.visible_message(SPAN_NOTICE("[H] starts to [lowertext(label)] of \the [src]."))
	if (!do_after(H, trade_time(H, time, "mechanic"), src))
		return FALSE
	var/turf/T = get_turf(H)
	var/obj/item/got
	switch (job)
		if ("wheel")
			var/obj/structure/vehicleparts/movement/W = remove_wheel(T)
			if (W)
				H.visible_message(SPAN_NOTICE("[H] takes \the [W] off \the [src]."))
			return !!W
		if ("jack")
			got = lower_jack(T)
		if ("headlight")
			got = remove_headlight(T)
		if ("battery")
			got = remove_battery(T)
		if ("upgrade")
			got = remove_wheel_upgrade(T)
	if (!got)
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] takes \the [got] off \the [src]."))
	H.put_in_hands(got)
	return TRUE

#undef VEHICLE_BATTERY_FULL
#undef VEHICLE_BATTERY_NONE
#undef VEHICLE_START_CHARGE
#undef VEHICLE_CHARGE_PER_TILE
#undef VEHICLE_LAMP_DRAIN_PER_TILE
#undef VEHICLE_CRANK_TIME
#undef VEHICLE_CRANK_CHANCE
#undef VEHICLE_COLD_START_THRESHOLD_C
#undef VEHICLE_COLD_CRANK_PENALTY_PER_C
#undef VEHICLE_HEADLIGHT_SMASH_CHANCE
#undef VEHICLE_ELECTRICS_WORK_TIME
#undef VEHICLE_WHEEL_SWAP_TIME
#undef VEHICLE_HEADLIGHT_RANGE
#undef VEHICLE_HEADLIGHT_POWER
#undef VEHICLE_HEADLIGHT_COLOR
