// ============================================================
// Crew displays of cars, trucks, APCs and tanks (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// The pages a frame vehicle offers the shared multi-function display frame
// (code/modules/mfd/mfd.dm) for whoever sits at one of its crew stations
// (tank_crew_hud.dm tank_crew_station()). The vehicle's axis is the source.
// The crew panel's display button or the "Crew displays" verb on a crew seat
// opens one.
//
// - DRIVE: the engine, the gear against the top gear, speed, reverse, fuel in
//   litres with the range it gives, and every warning. The driver gets a key
//   for each thing the wheel and the direction lever do; anyone else reads.
// - HULL: each side's worst armour, every wheel or track with its wear and
//   which side it runs on, a leaking tank and the engine.
// - GUN: the turret's bearing against the hull, traverse, range, the weapon,
//   what is in the breech and the rounds within reach. The gunner gets the
//   traverse, range, weapon, breech and fire keys; the loader the breech.
// - CREW: the commander's roster and the state of the whole vehicle.
// - STORES: every crate, locker, hold and barrel aboard with its weight and
//   what it holds, and what lies loose on the deck (vehicle_store.dm).
//
// Stations and their pages: driver DRIVE HULL; gunner GUN HULL; loader GUN;
// commander CREW GUN DRIVE HULL; every station also STORES. Every key works the same control the panel
// button or the wheel does, under the same rules. Nothing here is saved.
// ============================================================

/obj/structure/vehicleparts/axis/mfd_kind()
	return "vehicle"

// The station user works on this vehicle: list(station, axis, turret), or null.
/// Returns user's crew station on this vehicle as list(station, axis, turret), or null.
/obj/structure/vehicleparts/axis/proc/mfd_station(mob/user)
	var/list/S = tank_crew_station(user)
	if (!S || S[2] != src)
		return null
	return S

/obj/structure/vehicleparts/axis/mfd_pages(mob/user)
	var/list/S = mfd_station(user)
	if (!S)
		return null
	switch (S[1])
		if (TANK_STATION_DRIVER)
			return list("DRIVE", "HULL", "STORES")
		if (TANK_STATION_GUNNER)
			return list("GUN", "HULL", "STORES")
		if (TANK_STATION_LOADER)
			return list("GUN", "STORES")
		if (TANK_STATION_COMMANDER)
			return list("CREW", "GUN", "DRIVE", "HULL", "STORES")
	return null

/obj/structure/vehicleparts/axis/mfd_usable(mob/user)
	return !!mfd_station(user)

/obj/structure/vehicleparts/axis/mfd_reading(page, mob/user, datum/mfd/view)
	var/list/S = mfd_station(user)
	if (!S)
		return list()
	var/obj/structure/turret/T = S[3]
	switch (page)
		if ("DRIVE")
			return mfd_drive(S[1])
		if ("HULL")
			return mfd_hull()
		if ("GUN")
			return mfd_gun(S[1], T)
		if ("CREW")
			return mfd_crew(T)
		if ("STORES")
			return mfd_stores()
#ifdef CORE_HAS_MFD_V2
		if ("BUS_NET", "BLUEPRINT_DIFF")
			return core_mfd_reading(page, user, view)
#endif
	return list()

/obj/structure/vehicleparts/axis/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated())
		return "You cannot work the controls like this."
#ifdef CORE_HAS_MFD_V2
	if (page == "BUS_NET" && (order == "toggle_node" || order == "dispatch_signal"))
		return core_mfd_order(page, order, value, user, view)
#endif
	if (order != "control")
		return "The display makes nothing of that."
	var/list/S = mfd_station(H)
	if (!S)
		return "You are not at your station."
	switch (page)
		if ("DRIVE")
			if (!(value in mfd_drive_controls(S[1])))
				return "That control is not to hand where you sit."
			return mfd_drive_work(H, value)
		if ("GUN")
			var/obj/structure/turret/T = S[3]
			if (!T || !(value in mfd_gun_controls(S[1], T)))
				return "That control is not to hand where you sit."
			return mfd_gun_work(H, T, value)
	return null

/////////////////////////////////////////////////////////////////////////////
// DRIVE

// The driver's keys, worded as the page shows them.
/// Returns the driving controls station has on this vehicle now.
/obj/structure/vehicleparts/axis/proc/mfd_drive_controls(station)
	. = list()
	if (station != TANK_STATION_DRIVER)
		return
	if (engine && !engine.on)
		. += "Start the engine"
	else if (engine)
		. += "Gear up"
		. += currentspeed > 0 ? "Gear down" : "Stop the engine"
		. += list("Turn left", "Turn right")
	. += reverse ? "Shift to forward" : "Shift to reverse"
	. += dashboard_controls()

// Works control for H, the driver, through the wheel and lever.
/// Works the driving control named control for driver H. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/proc/mfd_drive_work(mob/living/human/H, control)
	var/obj/structure/bed/chair/drivers/D = H.buckled
	if (!istype(D) || !D.wheel)
		return "There is no wheel to hand."
	switch (control)
		if ("Start the engine", "Gear up")
			D.wheel.attack_self(H)
		if ("Gear down", "Stop the engine")
			D.wheel.secondary_attack_self(H)
		if ("Turn left")
			if (!D.wheel.turndir(H, "left"))
				return "She will not turn now."
		if ("Turn right")
			if (!D.wheel.turndir(H, "right"))
				return "She will not turn now."
		if ("Shift to forward", "Shift to reverse")
			shift_direction(H)
		else
			return dashboard_work(H, control)
	return null

// Swaps the direction lever between forward and reverse, with the same words
// and sound as the panel's direction button (hud_vehicles.dm, whose handler
// is pinned by tests/vehicle_hud and agent_control, so it keeps its own copy).
/// Switches the vehicle between forward and reverse for user.
/obj/structure/vehicleparts/axis/proc/shift_direction(mob/user)
	reverse = !reverse
	if (user)
		to_chat(user, reverse ? "You switch into reverse." : "You switch into forward.")
		playsound(user.loc, 'sound/effects/lever.ogg', 65, TRUE)

/// Returns the DRIVE page reading of this vehicle for station.
/obj/structure/vehicleparts/axis/proc/mfd_drive(station)
	var/engine_state = tank_hud_engine_state()
	var/fuel = tank_hud_fuel()
	var/top = top_gear()
	var/list/R = list(
		"engine" = engine_state,
		"engine_name" = engine ? "[engine.name]" : null,
		"steam" = runs_on_steam(),
		"gear" = (engine && engine.on) ? currentspeed : null,
		"top" = top,
		"gears" = speeds,
		"reverse" = reverse,
		"moving" = moving,
		"fuel" = fuel,
		"fuel_left" = round(fuel_left(), 0.1),
		"fuel_max" = fuel_capacity_units(),
		"range" = drive_range_tiles(),
		"type" = "[vehicle_type]")
	var/interval = (moving && currentspeed > 0) ? gear_interval(currentspeed) : 0
	R["kmh"] = interval > 0 ? round(36 / interval, 0.1) : 0
	var/top_interval = gear_interval(top)
	R["top_kmh"] = top_interval > 0 ? round(36 / top_interval, 0.1) : 0
	R["warn"] = mfd_warnings(engine_state, null, null, fuel, null, TRUE)
	R["controls"] = mfd_drive_controls(station)
	R["lines"] = fuel_report_lines()
	return R

// Every warning the crew panel could give, the gravest first.
/// Returns the vehicle's warnings for its crew displays, the gravest first.
/obj/structure/vehicleparts/axis/proc/mfd_warnings(engine_state = null, list/sides = null, list/gear = null, fuel = null, leaking = null, has_fuel = FALSE)
	. = list()
	var/state = isnull(engine_state) ? tank_hud_engine_state() : engine_state
	if (state == "broken")
		. += list(list("ENGINE DAMAGED", "#ff6060"))
	else if (state == "none")
		. += list(list("NO ENGINE", "#ff6060"))
	if (!islist(sides))
		sides = tank_hud_hull()
	for (var/side in sides)
		if (sides[side] >= 3)
			. += list(list("[side == "back" ? "REAR" : uppertext(side)] BREACHED", "#ff6060"))
	if (!islist(gear))
		gear = tank_hud_running_gear()
	if (gear["left"] || gear["right"])
		. += list(list("[gear["left"] && gear["right"] ? "RUNNING GEAR" : (gear["left"] ? "LEFT" : "RIGHT")] OUT", "#ff6060"))
	if (isnull(leaking))
		leaking = FALSE
		for (var/obj/structure/vehicleparts/frame/F in components)
			if (!QDELETED(F) && F.leaking_tank())
				leaking = TRUE
				break
	if (leaking)
		. += list(list("FUEL TANK LEAKING", "#ffc040"))
	if (!has_fuel)
		fuel = tank_hud_fuel()
	if (!isnull(fuel) && fuel < 0.15)
		. += list(list(fuel <= 0 ? "NO FUEL" : "LOW FUEL", fuel <= 0 ? "#ff6060" : "#ffc040"))
	if (reverse)
		. += list(list("IN REVERSE", "#b0b0b0"))

/////////////////////////////////////////////////////////////////////////////
// HULL

/// Returns the HULL page reading: armour by side, running gear and tanks.
/obj/structure/vehicleparts/axis/proc/mfd_hull()
	var/list/sides = tank_hud_hull()
	var/engine_state = tank_hud_engine_state()
	var/list/R = list("sides" = sides, "engine" = engine_state, "heading" = dir2text(dir))
	var/list/wheels_out = list()
	// Fitted wheels ride inside their frames, so go by their tiles, measured
	// from the middle of the running gear.
	var/list/spots = list()
	var/cx = 0
	var/cy = 0
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		var/turf/at = get_turf(MV)
		if (QDELETED(MV) || !at)
			continue
		spots[MV] = at
		cx += at.x
		cy += at.y
	if (spots.len)
		cx /= spots.len
		cy /= spots.len
	for (var/obj/structure/vehicleparts/movement/MV in spots)
		var/turf/at = spots[MV]
		var/dx = at.x - cx
		var/dy = at.y - cy
		var/lateral = 0
		var/along = 0
		switch (dir)
			if (NORTH)
				lateral = dx
				along = dy
			if (SOUTH)
				lateral = -dx
				along = -dy
			if (EAST)
				lateral = -dy
				along = dx
			if (WEST)
				lateral = dy
				along = -dx
		var/condition = MV.part_condition()
		wheels_out += list(list(
			"name" = "[MV.name]",
			"side" = lateral < 0 ? "left" : (lateral > 0 ? "right" : "centre"),
			"along" = along,
			"condition" = round(MV.part_share(), 0.01),
			"band" = vehicle_part_band(condition)))
	R["wheels"] = wheels_out
	var/leaking = FALSE
	var/frames = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F))
			continue
		frames++
		if (F.leaking_tank())
			leaking = TRUE
	R["frames"] = frames
	R["leaking"] = leaking
	R["warn"] = mfd_warnings(engine_state, sides, null, null, leaking)
	return R

/////////////////////////////////////////////////////////////////////////////
// GUN

// The keys a station has at the gun.
/// Returns the gun controls station has at turret T.
/obj/structure/vehicleparts/axis/proc/mfd_gun_controls(station, obj/structure/turret/T)
	. = list()
	if (!T)
		return
	if (station == TANK_STATION_GUNNER)
		. += list("Traverse left", "Traverse right", "Range down", "Range up")
		if (T.weapons.len > 1)
			. += "Switch weapon"
		. += list("Cycle breech", "Fire")
	else if (station == TANK_STATION_LOADER)
		. += "Cycle breech"

// Works control at turret T for H, as the panel buttons do.
/// Works the gun control named control at turret T for H. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/proc/mfd_gun_work(mob/living/human/H, obj/structure/turret/T, control)
	var/locked = vehicle_fitting_refusal(T, H)
	if (locked)
		return locked
	switch (control)
		if ("Traverse left")
			T.increase_target_azimuth(-15)
		if ("Traverse right")
			T.increase_target_azimuth(15)
		if ("Range down")
			T.increase_target_distance(-1)
		if ("Range up")
			T.increase_target_distance(1)
		if ("Switch weapon")
			T.switch_weapon()
		if ("Cycle breech")
			if (!T.cycle_breech(H))
				return "The breech does not answer."
		if ("Fire")
			if (T.is_firing)
				return "The gun is firing already."
			T.fire()
	T.tank_hud_poke()
	return null

/// Returns the GUN page reading at turret T for station.
/obj/structure/vehicleparts/axis/proc/mfd_gun(station, obj/structure/turret/T)
	if (!T || QDELETED(T))
		return list("turret" = FALSE, "station" = station, "controls" = list())
	var/list/R = tank_crew_reading(station, src, T)
	R["turret"] = TRUE
	R["azimuth"] = round(T.azimuth)
	R["hull_heading"] = dir2angle(dir)
	R["firing"] = T.is_firing
	R["controls"] = mfd_gun_controls(station, T)
	return R

/////////////////////////////////////////////////////////////////////////////
// CREW

/// Returns the CREW page reading: the roster and the state of the vehicle, with turret T.
/obj/structure/vehicleparts/axis/proc/mfd_crew(obj/structure/turret/T)
	var/list/R = tank_crew_reading(TANK_STATION_COMMANDER, src, T)
	if (!R["crew"])
		R["crew"] = tank_hud_crew(T)
	R["warn"] = mfd_warnings(R["engine"], R["hull"], R["gear"], R["fuel"], null, TRUE)
	R["range_left"] = drive_range_tiles()
	return R

/////////////////////////////////////////////////////////////////////////////
// Opening

/// Opens a crew display of the vehicle at this seat for user.
/proc/vehicle_crew_mfd_open(mob/living/human/H)
	var/list/S = tank_crew_station(H)
	if (!S || !S[2])
		to_chat(H, SPAN_WARNING("You must sit at a crew station of a vehicle."))
		return
	var/why = vehicle_mfd_open(H, S[2])
	if (why)
		to_chat(H, SPAN_WARNING(why))

/obj/structure/bed/chair/drivers/verb/crew_displays()
	set name = "Crew displays"
	set category = null
	set src in view(0)
	if (usr && usr.buckled == src)
		vehicle_crew_mfd_open(usr)

/obj/structure/bed/chair/gunner/verb/crew_displays()
	set name = "Crew displays"
	set category = null
	set src in view(0)
	if (usr && usr.buckled == src)
		vehicle_crew_mfd_open(usr)

/obj/structure/bed/chair/loader/verb/crew_displays()
	set name = "Crew displays"
	set category = null
	set src in view(0)
	if (usr && usr.buckled == src)
		vehicle_crew_mfd_open(usr)

/obj/structure/bed/chair/commander/verb/crew_displays()
	set name = "Crew displays"
	set category = null
	set src in view(0)
	if (usr && usr.buckled == src)
		vehicle_crew_mfd_open(usr)
