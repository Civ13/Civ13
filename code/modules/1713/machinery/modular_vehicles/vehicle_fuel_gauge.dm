// ============================================================
// Fuel instruments (docs/vehicle-fuel.md, "Instruments")
// ------------------------------------------------------------
// What a driver or pilot is told about the fuel: what is in the tank, what
// the engine burns now and how far and how long what is left takes them. The
// figures come from the same procs that burn the fuel (vehicle_fuel.dm), so
// the gauge and the tank never disagree. The driver's seat has a Check Fuel
// verb, the driver's and the pilot's fuel dials report the same when
// clicked, and a pilot is told the range at liftoff.
// ============================================================

/// Returns the units the engine's tank holds when full, or 0 without one.
/obj/structure/vehicleparts/axis/proc/fuel_capacity_units()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents)
		return 0
	return E.fueltank.reagents.maximum_volume

/// Returns tiles as plain words: metres under 2 km, else km to one decimal.
/proc/fuel_gauge_distance(tiles)
	tiles = max(0, round(tiles))
	if (tiles < 2000)
		return "[tiles] tiles"
	return "[round(tiles / 100) / 10] km ([tiles] tiles)"

/// Returns units to a sensible number of figures for a gauge.
/proc/fuel_gauge_units(units)
	if (units >= 10)
		return "[round(units, 1)]"
	if (units >= 1)
		return "[round(units, 0.1)]"
	return "[round(units, 0.01)]"

// The tank line every report opens with.
/// Returns the line telling what is in the tank against what it holds.
/obj/structure/vehicleparts/axis/proc/fuel_gauge_tank_line()
	var/cap = fuel_capacity_units()
	var/left = fuel_left()
	if (!cap)
		return "There is no fuel tank connected to the engine."
	return "Fuel: [fuel_gauge_units(left)] of [cap] units ([round(left * 100 / cap)]%). A unit is a litre."

/// Returns the lines the fuel gauge reports for the vehicle now.
/obj/structure/vehicleparts/axis/proc/fuel_report_lines()
	. = list(fuel_gauge_tank_line())
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !fuel_capacity_units())
		return
	var/idle = engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE)
	. += "Economy: [fuel_gauge_units(drive_fuel_per_tile() * FUEL_TILES_PER_100KM)] units every 100 km on the move; idling sips [fuel_gauge_units(idle * 3600)] an hour."
	var/range = drive_range_tiles()
	var/interval = gear_interval(speeds)
	var/time = interval > 0 ? range * interval / 10 : 0
	. += "Range left: about [fuel_gauge_distance(range)] in top gear[time ? ", [vehicle_figure_time(time)] of driving" : ""]."

/obj/structure/vehicleparts/axis/aircraft/fuel_report_lines()
	if (!airborne())
		return ..()
	. = list(fuel_gauge_tank_line())
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !fuel_capacity_units())
		return
	var/cruising = flight_state == AIRCRAFT_CRUISE
	var/running = E.maxpower > 0 ? aircraft_running_burn(E.fuelefficiency, E.currentpower / E.maxpower) : 0
	. += "Burning [fuel_gauge_units((flight_burn_per_second() + running) * 60)] units a minute [cruising ? "at cruise" : "in low flight"], [fuel_gauge_units(flight_fuel_per_tile() * FUEL_TILES_PER_100KM)] every 100 km at full throttle."
	. += "Range left: about [fuel_gauge_distance(flight_range_tiles())], [vehicle_figure_time(flight_endurance())] of flight at this height."
	if (!cruising)
		. += "At cruise it would be about [fuel_gauge_distance(flight_range_tiles(TRUE))]."

/// Tells user the fuel report for the vehicle.
/obj/structure/vehicleparts/axis/proc/fuel_report(mob/user)
	if (user)
		to_chat(user, SPAN_NOTICE(jointext(fuel_report_lines(), "<br>")))

/obj/structure/bed/chair/drivers/verb/check_fuel()
	set name = "Check Fuel"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return
	var/obj/structure/vehicleparts/axis/A = seat_axis()
	if (!A)
		to_chat(H, SPAN_WARNING("This seat is not fitted to a vehicle."))
		return
	A.fuel_report(H)

// ---- One-tile vehicles (motorcycles, motor boats) ----

/// Returns the lines the fuel gauge reports for this one-tile vehicle.
/obj/structure/vehicle/proc/fuel_report_lines()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents)
		return list("It has no engine with a fuel tank.")
	var/cap = E.fueltank.reagents.maximum_volume
	var/left = 0
	for (var/F in E.fuels)
		left = max(left, E.fueltank.reagents.get_reagent_amount(F))
	var/per_tile = engine_tile_fuel(E.fuelefficiency, drive_fuel_factor())
	. = list("Fuel: [fuel_gauge_units(left)] of [cap] units ([cap ? round(left * 100 / cap) : 0]%). A unit is a litre.")
	. += "Economy: [fuel_gauge_units(per_tile * FUEL_TILES_PER_100KM)] units every 100 km; idling sips [fuel_gauge_units(engine_fuel_per_second(E.fuelefficiency, ENGINE_IDLE_POWER_SHARE) * 3600)] an hour."
	if (per_tile > 0)
		. += "Range left: about [fuel_gauge_distance(left / per_tile)]."

/obj/structure/vehicle/verb/check_vehicle_fuel()
	set name = "Check Fuel"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return
	if (!istype(engine, /obj/structure/engine/internal))
		to_chat(H, SPAN_WARNING("\The [src] has no fuel engine."))
		return
	to_chat(H, SPAN_NOTICE(jointext(fuel_report_lines(), "<br>")))
