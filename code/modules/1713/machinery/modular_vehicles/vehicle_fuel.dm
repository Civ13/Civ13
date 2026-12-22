// ============================================================
// Fuel by the distance driven (docs/vehicle-fuel.md)
// ------------------------------------------------------------
// A vehicle burns fuel at real-world economy: a tile is a metre and a unit
// a litre (code/__defines/liquid_fuels.dm). Its engine only sips while it
// idles (engine_fuel_per_second()); each tile driven costs the engine's road
// burn (engine_tile_fuel()), four times as much on tracks and seven times
// for a hull in water. Planes in the air pay their flight burn instead
// (aircraft.dm). The vehicle sheets reckon with the same procs.
// ============================================================

// Tracks, a hull or a plain road. Planes, subs and boats override it.
/// Returns how many times a road's burn a tile driven costs this vehicle.
/obj/structure/vehicleparts/axis/proc/drive_fuel_factor()
	for (var/obj/structure/vehicleparts/movement/tracks/T in wheels)
		return ENGINE_TRACKED_FUEL_FACTOR
	return 1

/obj/structure/vehicleparts/axis/ship/drive_fuel_factor()
	return ENGINE_HULL_FUEL_FACTOR

/obj/structure/vehicleparts/axis/boat/drive_fuel_factor()
	return ENGINE_HULL_FUEL_FACTOR

/// Returns the litres one tile driven costs this vehicle's engine, or 0 without a fuel engine.
/obj/structure/vehicleparts/axis/proc/drive_fuel_per_tile()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	return engine_tile_fuel(E.fuelefficiency, drive_fuel_factor())

// TRUE while the tile is paid for by something else (a plane in the air).
/// Returns TRUE when a tile driven costs no road fuel now.
/obj/structure/vehicleparts/axis/proc/drive_fuel_exempt()
	return FALSE

/obj/structure/vehicleparts/axis/aircraft/drive_fuel_exempt()
	return airborne()

// Called by do_move() after each tile. A tank that cannot pay stalls the engine.
/// Takes one tile's fuel from the engine's tank. Returns FALSE when the engine stalled for want of it.
/obj/structure/vehicleparts/axis/proc/burn_drive_fuel()
	if (drive_fuel_exempt())
		return TRUE
	fuel_feed() // a fuel transfer pump aboard tops up a low tank (vehicle_fuel_feed.dm)
	return engine_pay_tile_fuel(engine, drive_fuel_per_tile())

// One-tile vehicles (motorcycles, motor boats): the same, after each tile
// (transports.dm do_move()).
/// Returns how many times a road's burn a tile costs this one-tile vehicle.
/obj/structure/vehicle/proc/drive_fuel_factor()
	return 1

/obj/structure/vehicle/boat/drive_fuel_factor()
	return ENGINE_HULL_FUEL_FACTOR

/// Takes one tile's fuel from the vehicle's engine. Returns FALSE when the engine stalled for want of it.
/obj/structure/vehicle/proc/burn_drive_fuel()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return TRUE
	return engine_pay_tile_fuel(E, engine_tile_fuel(E.fuelefficiency, drive_fuel_factor()))

/// Takes need litres of one accepted fuel from running engine E's tank. Stalls it and returns FALSE when the tank cannot pay.
/proc/engine_pay_tile_fuel(obj/structure/engine/internal/E, need)
	if (!istype(E) || !E.on || need <= 0)
		return TRUE
	if (E.fueltank && E.fueltank.reagents)
		for (var/F in E.fuels)
			if (E.fueltank.reagents.has_reagent(F, need))
				E.fueltank.reagents.remove_reagent(F, need)
				return TRUE
	E.visible_message("The engine stalls.")
	playsound(E.loc, E.ending_snd, 100, FALSE, 3)
	E.on = FALSE
	E.power_off_connections()
	E.currentspeed = 0
	E.currentpower = 0
	E.update_icon()
	return FALSE

// ---- Range left (shared by instruments and the autopilot) ----

/// Returns the units of the best accepted fuel in the engine's tank, or 0.
/obj/structure/vehicleparts/axis/proc/fuel_left()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents)
		return 0
	. = 0
	for (var/F in E.fuels)
		. = max(., E.fueltank.reagents.get_reagent_amount(F))

// What a tile costs on the ground in top gear: the road burn plus the idling
// the engine does while it drives that tile.
/// Returns the fuel a tile driven in top gear costs, idling included.
/obj/structure/vehicleparts/axis/proc/drive_fuel_per_tile_total()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	var/interval = gear_interval(speeds)
	return drive_fuel_per_tile() + engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE) * max(0, interval) / 10

/// Returns about how many tiles the fuel left takes the vehicle on the ground in top gear.
/obj/structure/vehicleparts/axis/proc/drive_range_tiles()
	var/per_tile = drive_fuel_per_tile_total()
	return per_tile > 0 ? round(fuel_left() / per_tile) : 0

// A plane in the air: a tile of flight at the given height (cruise TRUE, low
// FALSE, or null for the height she flies at now) and her current load and
// pilot, at full throttle, with her engine's running for the time it takes.
/// Returns the fuel a tile of flight costs at full throttle, in low flight or at cruise.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_fuel_per_tile(cruise = null)
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	if (isnull(cruise))
		cruise = flight_state == AIRCRAFT_CRUISE
	var/interval = aircraft_flight_interval(gear_interval(speeds) * aero_pace_factor(), cruise, load_scale())
	return aircraft_flight_tile_fuel(flight_fuel_efficiency(E), cruise, flight_fuel_node_scale(driver), load_scale()) + engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE) * interval / 10

/// Returns about how many tiles of flight the fuel left takes her, in low flight or at cruise (null: her height now).
/obj/structure/vehicleparts/axis/aircraft/proc/flight_range_tiles(cruise = null)
	var/per_tile = flight_fuel_per_tile(cruise)
	return per_tile > 0 ? round(fuel_left() / per_tile) : 0

/// Returns the fuel a flight of that many tiles needs, in low flight or at cruise (null: her height now).
/obj/structure/vehicleparts/axis/aircraft/proc/flight_fuel_for_tiles(tiles, cruise = TRUE)
	return max(0, tiles) * flight_fuel_per_tile(cruise)
