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
