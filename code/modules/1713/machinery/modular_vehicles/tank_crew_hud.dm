// Tank crew instruments: who sits at which station of a vehicle, and the
// reading their panel shows (the tiles are in code/_onclick/hud/hud_tanks.dm).
//
// Driver (the driver's seat of a car, truck, APC or tank; aircraft have their
// own row): fuel, the hull's four armour sides and its tracks, the engine and
// speed. Gunner: the gun's bearing against the hull, traverse, range, the
// selected weapon, what is in the breech, a fire button. Loader: the breech
// and the rounds within reach. Commander: the gun's bearing, the hull, the
// crew, fuel and the engine.
//
// docs/tank-crew-instruments.md describes the panel for players and developers.

// The station mob H works and the vehicle and turret it belongs to, as
// list(station, axis, turret), or null when H sits at none.
/// Returns the crew station name of H in a tank, or null if not seated.
/proc/tank_crew_station(mob/living/human/H)
	if (!H || !H.buckled)
		return null
	if (istype(H.buckled, /obj/structure/bed/chair/drivers))
		var/obj/structure/bed/chair/drivers/D = H.buckled
		var/obj/structure/vehicleparts/axis/A = D.seat_axis()
		if (!A || istype(A, /obj/structure/vehicleparts/axis/aircraft))
			return null
		if (!(A.vehicle_type in list("car", "tank", "apc")))
			return null
		return list(TANK_STATION_DRIVER, A, null)
	var/obj/structure/turret/T = null
	var/station = null
	if (istype(H.buckled, /obj/structure/bed/chair/gunner))
		var/obj/structure/bed/chair/gunner/G = H.buckled
		T = G.turret
		station = TANK_STATION_GUNNER
	else if (istype(H.buckled, /obj/structure/bed/chair/loader))
		var/obj/structure/bed/chair/loader/L = H.buckled
		T = L.turret
		station = TANK_STATION_LOADER
	else if (istype(H.buckled, /obj/structure/bed/chair/commander))
		var/obj/structure/bed/chair/commander/C = H.buckled
		T = C.turret
		station = TANK_STATION_COMMANDER
	if (!T || QDELETED(T))
		return null
	return list(station, vehicle_axis_at(get_turf(T)), T)

// 0 intact, 1 damaged, 2 critical, 3 breached, from what is left of a wall.
/// Returns the wall damage state (0 to 2) for a remaining health share.
/proc/tank_hud_wall_state(share)
	if (share >= 0.66)
		return 0
	if (share >= 0.33)
		return 1
	if (share > 0)
		return 2
	return 3

// The worst wall of each side of the hull: side = 0..3 (see above), or no
// entry for a side with no walls at all.
/// Returns the hull wall data shown on the tank crew HUD.
/obj/structure/vehicleparts/axis/proc/tank_hud_hull()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F))
			continue
		for (var/side in list("front", "back", "left", "right"))
			var/list/wall = F.wall_list(side)
			if (!islist(wall) || wall.len < 5)
				continue
			var/state
			var/list/was = F.breached_walls ? F.breached_walls[side] : null
			if (wall[4] <= 0 && wall[5] <= 0 && (was || wall[1] != ""))
				state = 3
			else if (wall[1] == "")
				continue
			else
				state = tank_hud_wall_state(wall[5] / max(1, wall[4]))
			if (isnull(.[side]) || state > .[side])
				.[side] = state

// Which sides have a broken track or wheel: list("left" = TRUE, "right" = TRUE).
/// Returns the broken running gear shown on the tank crew HUD.
/obj/structure/vehicleparts/axis/proc/tank_hud_running_gear()
	. = list()
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		if (QDELETED(MV) || !MV.broken)
			continue
		var/dx = MV.x - x
		var/dy = MV.y - y
		var/lateral = 0 // right of the vehicle's heading is positive
		switch (dir)
			if (NORTH)
				lateral = dx
			if (SOUTH)
				lateral = -dx
			if (EAST)
				lateral = -dy
			if (WEST)
				lateral = dy
		if (lateral <= 0)
			.["left"] = TRUE
		if (lateral >= 0)
			.["right"] = TRUE

// "none", "off", "on" or "broken".
/// Returns the engine state for the HUD: none, broken, on or off.
/obj/structure/vehicleparts/axis/proc/tank_hud_engine_state()
	if (!engine || QDELETED(engine))
		return "none"
	if (engine.broken)
		return "broken"
	return engine.on ? "on" : "off"

// What is left in the fuel tank, 0 to 1, or null for an engine without one.
/// Returns the fuel level from 0 to 1 for the HUD, or null without a tank.
/obj/structure/vehicleparts/axis/proc/tank_hud_fuel()
	if (!engine || QDELETED(engine) || !engine.fueltank || QDELETED(engine.fueltank))
		return null
	var/datum/reagents/R = engine.fueltank.reagents
	if (!R || R.maximum_volume <= 0)
		return null
	return clamp(R.total_volume / R.maximum_volume, 0, 1)

// The crew seats of the vehicle, each "empty", "fit" or "down", for the
// commander's roster.
/// Returns the state of each crew station of the vehicle and turret T for the HUD.
/obj/structure/vehicleparts/axis/proc/tank_hud_crew(obj/structure/turret/T)
	. = list(TANK_STATION_DRIVER = "none", TANK_STATION_GUNNER = "none", TANK_STATION_LOADER = "none", TANK_STATION_COMMANDER = "none")
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/bed/chair/drivers/D in storey_contents(F.loc, F))
			.[TANK_STATION_DRIVER] = tank_hud_seat_state(D.buckled_mob, .[TANK_STATION_DRIVER])
	if (T && !QDELETED(T))
		if (T.gunner_seat)
			.[TANK_STATION_GUNNER] = tank_hud_seat_state(T.gunner_seat.buckled_mob, .[TANK_STATION_GUNNER])
		if (T.loader_seat)
			.[TANK_STATION_LOADER] = tank_hud_seat_state(T.loader_seat.buckled_mob, .[TANK_STATION_LOADER])
		if (T.commander_seat)
			.[TANK_STATION_COMMANDER] = tank_hud_seat_state(T.commander_seat.buckled_mob, .[TANK_STATION_COMMANDER])

// A seat that exists is at least "empty"; one fit crewman makes it "fit".
/// Returns the HUD seat state (empty, fit or down) for crew member M.
/proc/tank_hud_seat_state(mob/living/M, previous)
	var/state = "empty"
	if (M && !QDELETED(M))
		state = M.stat == CONSCIOUS ? "fit" : "down"
	if (previous == "fit" || (previous == "down" && state != "fit"))
		return previous
	return state

// The gun's bearing against the hull's nose, 0-359 degrees clockwise.
/// Returns the turret bearing relative to the hull of vehicle A, in degrees.
/obj/structure/turret/proc/tank_hud_bearing(obj/structure/vehicleparts/axis/A)
	var/hull = A ? dir2angle(A.dir) : 0
	if (isnull(hull))
		hull = 0
	var/rel = round(azimuth - hull) % 360
	if (rel < 0)
		rel += 360
	return rel

// The selected weapon: list(name, loaded round or null, busy loading, rounds within reach).
/// Returns a list describing the selected weapon for the HUD.
/obj/structure/turret/proc/tank_hud_weapon()
	var/list/R = list("name" = null, "loaded" = null, "loading" = FALSE, "reach" = 0, "cannon" = FALSE)
	if (weapons.len < selected_weapon)
		return R
	var/W = weapons[selected_weapon]
	if (istype(W, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = W
		R["name"] = G.name
		if (G.ammo_magazine)
			R["loaded"] = "[G.ammo_magazine.stored_ammo.len] RDS"
	else if (istype(W, /obj/structure/cannon/modern/tank))
		var/obj/structure/cannon/modern/tank/C = W
		R["name"] = C.name
		R["cannon"] = TRUE
		if (C.loaded.len)
			var/obj/item/cannon_ball/S = C.loaded[1]
			R["loaded"] = S.name
		var/obj/structure/cannon/modern/tank/autoloader/AL = C
		if (istype(AL) && AL.is_loading)
			R["loading"] = TRUE
		// Shells of the gun's calibre in racks within reach of the breech.
		for (var/obj/structure/shellrack/rack in range(1, src))
			if (!rack.storage)
				continue
			for (var/obj/item/cannon_ball/shell/tank/TS in rack.storage.contents)
				if (istype(TS, C.ammotype) && (!C.caliber || TS.caliber == C.caliber))
					R["reach"]++
	return R

// The whole reading for one station.
/// Returns the HUD reading of the tank for a crew station.
/proc/tank_crew_reading(station, obj/structure/vehicleparts/axis/A, obj/structure/turret/T)
	var/list/R = list("station" = station)
	if (A && !QDELETED(A))
		R["engine"] = A.tank_hud_engine_state()
		R["fuel"] = A.tank_hud_fuel()
		R["speed"] = A.moving ? A.currentspeed : 0
		R["reverse"] = A.reverse
		R["hull"] = A.tank_hud_hull()
		R["gear"] = A.tank_hud_running_gear()
		if (station == TANK_STATION_COMMANDER)
			R["crew"] = A.tank_hud_crew(T)
	if (T && !QDELETED(T))
		R["bearing"] = T.tank_hud_bearing(A)
		R["traversing"] = T.azimuth_to_target != 0
		R["range"] = T.distance
		R["max_range"] = T.max_aim_distance()
		R["weapon"] = T.tank_hud_weapon()
		R["weapons"] = T.weapons.len
	return R

// Something on the turret changed (it turned, was aimed, fired or loaded):
// redraw its crew's panels shortly, once for a burst of changes.
/obj/structure/turret/var/tmp/tank_hud_pending = FALSE

/// Schedules a HUD redraw unless one is already pending.
/obj/structure/turret/proc/tank_hud_poke()
	if (tank_hud_pending)
		return
	tank_hud_pending = TRUE
	addtimer(CALLBACK(src, PROC_REF(tank_hud_redraw)), TANK_HUD_POKE_DELAY)

/// Refreshes the tank HUD of each crew member of this turret.
/obj/structure/turret/proc/tank_hud_redraw()
	tank_hud_pending = FALSE
	if (QDELETED(src))
		return
	for (var/mob/living/human/H in list(gunner, loader, commander))
		if (H.hud_used && H.hud_used.tank_turret == src)
			H.hud_used.refresh_tank_hud()
