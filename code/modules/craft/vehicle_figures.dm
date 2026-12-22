// ============================================================
// What a drawn vehicle will do (docs/vehicle-sheets.md)
// ------------------------------------------------------------
// A vehicle sheet (vehicle_draught.dm) says how the vehicle built from it
// performs before any steel is spent: the fuel its tank holds, what its
// engine burns, how long and how far a full tank takes it, how fast it
// goes, and for a plane the takeoff roll and the time it stays in the air.
//
// Nothing here is a second set of sums. Each figure calls the proc the built
// vehicle itself uses: engine_fuel_per_second() and engine_start_fuel()
// (internal_combustion.dm), aircraft_flight_burn(), aircraft_running_burn()
// and aircraft_endurance_seconds() (aircraft.dm, which the pilot's liftoff
// message reads), aircraft_airframe_thrift() and aircraft_airframe_extra_roll()
// (aircraft_assembly.dm), aircraft_flight_interval() (aircraft_load.dm) and
// the speed ladder (vehicle_speeds.dm). tests/vehicle_papers/sheet_probe.dm
// builds each ready-made sheet and compares the sheet's figures with the
// vehicle's own.
//
// The figures are for a full tank, a seated crew and no cargo beyond the
// vehicle's allowance: the load a vehicle drives and flies at its listed pace.
// ============================================================

// A plane with less than this many seconds of low flight on a full tank has
// barely time to circle and land.
#define VEHICLE_SHEET_SHORT_FLIGHT 90

/// Returns the units the fuel tank drawn as part holds, or 0 when it is not a tank.
/datum/vehicle_draught/proc/tank_units(part)
	var/list/P = vehicle_draught_parts[part]
	if (!P || !P["tank"])
		return 0
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = P["path"]
	return initial(K.volume)

// An engine draws from one tank. Which of several it is given depends on how
// the frames are laid, so the sheet reckons on the smallest.
/// Returns the units of fuel the engine's tank holds, or 0 with no tank.
/datum/vehicle_draught/proc/fuel_capacity()
	. = 0
	for (var/key in tank_cells())
		var/list/C = cells[key]
		var/units = tank_units(C[3])
		if (!. || units < .)
			. = units

/// Returns the fuel the drawn engine burns a second at full load, as fuelefficiency holds it once built.
/datum/vehicle_draught/proc/engine_burn()
	var/list/E = vehicle_draught_engines[engine]
	if (!E)
		return 0
	var/obj/structure/engine/internal/P = E["path"]
	return initial(P.fuelefficiency) * cc / 1000

/// Returns the units of one fuel the drawn engine needs in its tank to start.
/datum/vehicle_draught/proc/start_fuel()
	return engine_start_fuel(engine_burn())

// A vehicle's engine works at its idle share whatever gear it is in, and
// only sips standing still; each tile driven costs its road burn
// (vehicle_fuel.dm), four times as much on tracks.
/// Returns the fuel a second the running engine burns on the ground, standing or driving, before the tiles driven.
/datum/vehicle_draught/proc/running_burn()
	return engine_fuel_per_second(engine_burn(), ENGINE_IDLE_POWER_SHARE)

/// Returns TRUE when a track is drawn under any frame.
/datum/vehicle_draught/proc/tracked()
	for (var/key in cells)
		var/list/C = cells[key]
		if (C[2] == "K")
			return TRUE
	return FALSE

/// Returns the fuel a tile driven on the ground costs, as the built vehicle's drive_fuel_per_tile().
/datum/vehicle_draught/proc/tile_burn()
	return engine_tile_fuel(engine_burn(), tracked() ? ENGINE_TRACKED_FUEL_FACTOR : 1)

/// Returns the fuel a second it burns driving in top gear: idling plus the tiles a second.
/datum/vehicle_draught/proc/drive_burn()
	var/ground = top_interval()
	return running_burn() + (ground > 0 ? tile_burn() * 10 / ground : 0)

/// Returns the seconds a full tank keeps it driving in top gear.
/datum/vehicle_draught/proc/drive_seconds()
	var/burn = drive_burn()
	return burn > 0 ? round(fuel_capacity() / burn) : 0

/// Returns the fuel a second the plane burns in low flight or at cruise with pilot at the controls.
/datum/vehicle_draught/proc/flight_burn(cruise = FALSE, mob/pilot = null)
	if (!plane())
		return 0
	var/burn = engine_burn()
	return aircraft_flight_burn(aircraft_airframe_thrift(burn), cruise, flight_fuel_node_scale(pilot), aircraft_load_scale(1), flight_interval(cruise)) + aircraft_running_burn(burn)

/// Returns the seconds a full tank keeps the engine running on the ground.
/datum/vehicle_draught/proc/run_seconds()
	var/burn = running_burn()
	return burn > 0 ? round(fuel_capacity() / burn) : 0

/// Returns the seconds a full tank keeps the plane in low flight or at cruise.
/datum/vehicle_draught/proc/flight_seconds(cruise = FALSE, mob/pilot = null)
	if (!plane() || !fuel_capacity())
		return 0
	return aircraft_endurance_seconds(fuel_capacity(), flight_burn(cruise, pilot))

// Tenths of a second a tile takes in top gear on the ground. An axis with a
// row of the speed ladder takes its last gear; the heavy axis lists its own
// gears ("gears" in vehicle_draught_axes).
/// Returns the tenths of a second a tile takes in top gear, or 0 when unknown.
/datum/vehicle_draught/proc/top_interval()
	var/list/A = vehicle_draught_axes[axis]
	var/obj/structure/vehicleparts/axis/P = A["path"]
	var/list/gears = initial(P.speed_class) ? vehicle_speed_ladder[initial(P.speed_class)] : A["gears"]
	return (islist(gears) && gears.len) ? gears[gears.len] : 0

/// Returns the tenths of a second a tile takes at full throttle in low flight or at cruise.
/datum/vehicle_draught/proc/flight_interval(cruise = FALSE)
	var/ground = top_interval()
	return (plane() && ground) ? aircraft_flight_interval(ground * thrust_pace(), cruise, aircraft_load_scale(1)) : 0

// Lift and drag from the sections the plane is built of (aircraft_aero.dm).
/// Returns the plane's wing loading with full tanks and every seat filled.
/datum/vehicle_draught/proc/loading()
	var/list/S = aircraft_airframe_sections(width, length)
	return aircraft_wing_loading(crewed_weight(), S[1])

/// Returns the plane's drag with its drawn stores.
/datum/vehicle_draught/proc/drag()
	var/list/S = aircraft_airframe_sections(width, length)
	var/stores = 0
	for (var/key in store_cells())
		var/list/C = cells[key]
		var/list/P = vehicle_draught_parts[C[3]]
		if (P["hung"])
			stores += aircraft_store_size(null)
	return aircraft_drag(S[2], S[1], stores)

/// Returns how much longer the plane's power against its drag makes a tile.
/datum/vehicle_draught/proc/thrust_pace()
	return aircraft_thrust_pace(engine_power() * engines_run(), drag())

/// Returns the tiles the plane glides for each level of height with its engines stopped.
/datum/vehicle_draught/proc/glide_tiles()
	var/list/S = aircraft_airframe_sections(width, length)
	return aircraft_glide_tiles(S[1], drag())

/// Returns list(slowest gear it flies at, fastest gear it lands at).
/datum/vehicle_draught/proc/slow_gears()
	var/obj/structure/vehicleparts/axis/aircraft/airframe/P = /obj/structure/vehicleparts/axis/aircraft/airframe
	var/stall = clamp(initial(P.stall_gear) + aircraft_stall_shift(loading()), 1, initial(P.speeds))
	return list(stall, max(initial(P.landing_gear), stall))

/// Returns list(runway tiles, open ground tiles) of the plane's takeoff roll at full throttle.
/datum/vehicle_draught/proc/takeoff_rolls()
	var/obj/structure/vehicleparts/axis/aircraft/airframe/P = /obj/structure/vehicleparts/axis/aircraft/airframe
	var/extra = aircraft_airframe_extra_roll(frame_count())
	var/heavy = aircraft_loading_roll(loading())
	return list(max(3, round((initial(P.takeoff_roll) + extra) * heavy, 1)), max(3, round((initial(P.rough_takeoff_roll) + extra * 2) * heavy, 1)))

/// Returns seconds as words: seconds under two minutes, else minutes.
/proc/vehicle_figure_time(seconds)
	seconds = round(seconds)
	if (seconds < 120)
		return "[seconds] s"
	if (seconds < 7200)
		return "[round(seconds / 60)] min"
	return "[round(seconds / 360) / 10] h"

/// Returns tenths of a second a tile as tiles a second, to one decimal.
/proc/vehicle_figure_speed(interval)
	return interval > 0 ? "[round(100 / interval) / 10]" : "0"

// The window's Performance table and the sheet's own summary both read this.
// Each row is list("label", "value", "hint"); a row whose value needs a part
// the sheet lacks says so.
/// Returns the sheet's performance figures as rows of label, value and hint, for pilot or a plain driver.
/datum/vehicle_draught/proc/figures(mob/pilot = null)
	. = list()
	var/list/E = vehicle_draught_engines[engine]
	var/tanks = length(tank_cells())
	var/capacity = fuel_capacity()
	var/fuels = E ? english_list(E["fuels"], and_text = " or ") : "fuel"
	var/has_engine = count_parts("E") > 0
	if (!tanks)
		. += list(list("Fuel tank", "none", "Stand a fuel tank on a frame."))
	else
		. += list(list("Fuel tank", "[capacity] units", "Of [fuels].[tanks > 1 ? " The engine draws from one tank; reckoned on the smallest." : ""] Built tanks leave empty."))
	if (!has_engine)
		. += list(list("Engine burns", "no engine", "Stand the engine on a frame."))
		return
	. += list(list("Starting", "[round(start_fuel(), 0.1)] units", "Of one fuel in the tank before the engine will start."))
	var/list/T = engine_type_torque(E ? E["path"] : null, engine_power())
	. += list(list("Engine torque", "[T[1]] Nm peak", "A [cc]cc [engine_name()]: [engine_type_torque_text(E ? E["path"] : null, engine_power())]. It gives [round(engine_power())] power."))
	if (plane())
		. += list(list("Pulls", "[round(engine_limit())] against [round(crewed_weight())]", "Twice its engines' power; a plane hauls by its propeller, not its torque. Its frame bears [round(axis_power())]."))
	else
		. += list(list("Pulls", "[round(engine_limit())] against [round(crewed_weight())]", "Twice its power, times its torque rise ([T[5]]x) against a petrol engine's 1.15: a diesel, steam or electric drive hauls more for its power, a two-stroke or rotary engine less. Its axis bears [round(axis_power())]. The weight is fuelled with every seat filled."))
	var/ground = top_interval()
	if (!plane())
		. += list(list("Engine burns", "[round(tile_burn() * FUEL_TILES_PER_100KM, 0.1)] units a 100 km", "A tile is a metre and a unit a litre, so 100 km is 100,000 tiles.[tracked() ? " Tracks burn four times what wheels do." : ""] Idling it sips [round(running_burn() * 3600, 0.01)] units an hour."))
		if (capacity)
			. += list(list("Full tank lasts", vehicle_figure_time(drive_seconds()), "Of driving in top gear, or [vehicle_figure_time(run_seconds())] idling."))
		if (ground)
			. += list(list("Top speed", "[vehicle_figure_speed(ground)] tiles a second", "In top gear with a normal load. A heavy load slows it."))
			if (capacity)
				. += list(list("Range", "[round(drive_seconds() * 10 / ground, 10)] tiles", "At top speed on a full tank."))
	else
		var/thrift = flight_fuel_node_scale(pilot) < 1 ? " Reckoned for your Aviation & Rocketry training." : ""
		. += list(list("Burns in flight", "[round(flight_burn(FALSE, pilot) * 60, 0.01)] low, [round(flight_burn(TRUE, pilot) * 60, 0.01)] cruise a minute", "Units of fuel, a litre each. Taxiing burns [round(tile_burn() * FUEL_TILES_PER_100KM, 0.1)] units a 100 km. A heavy load burns more.[thrift]"))
		if (capacity)
			. += list(list("Flight time", "[vehicle_figure_time(flight_seconds(FALSE, pilot))] low, [vehicle_figure_time(flight_seconds(TRUE, pilot))] cruise", "On a full tank. The pilot is told the same at liftoff."))
		var/list/rolls = takeoff_rolls()
		. += list(list("Takeoff roll", "[rolls[1]] runway, [rolls[2]] open ground", "Tiles at full throttle with a normal load."))
		var/list/slow = slow_gears()
		. += list(list("Slow flight", "stalls under gear [slow[1]], lands at gear [slow[2]]", "Wing loading [round(loading(), 0.01)]; 1 is normal. More weight on the same wings stalls sooner[count_parts("V") ? "; its flaps lower the first by one and raise the second" : ""]."))
		. += list(list("Glides", "[glide_tiles()] tiles a level", "With its engines stopped."))
		if (ground)
			. += list(list("Speed", "[vehicle_figure_speed(flight_interval(FALSE))] low, [vehicle_figure_speed(flight_interval(TRUE))] cruise tiles/s", "At full throttle. It taxis at [vehicle_figure_speed(ground)]."))
			if (capacity)
				. += list(list("Range", "[round(flight_seconds(TRUE, pilot) * 10 / flight_interval(TRUE), 10)] tiles", "At cruise on a full tank."))
	var/holds = count_parts("H")
	if (holds)
		. += list(list("Cargo", "[holds * 20] items", "In [holds] cargo hold\s."))

/// Returns the performance figures as lines of plain text for the sheet's summary.
/datum/vehicle_draught/proc/figure_lines(mob/pilot = null)
	. = list()
	for (var/list/F in figures(pilot))
		. += "[F[1]]: [F[2]]."

// ---- Checks ----

// After the fuel check (30), which says when there is no tank at all.
/datum/design_check/vehicle_sheet/endurance
	order = 35

/datum/design_check/vehicle_sheet/endurance/sheet_check(datum/vehicle_draught/D, datum/design_report/R)
	var/capacity = D.fuel_capacity()
	if (!capacity || !D.count_parts("E"))
		return
	var/list/at = D.tank_cells()
	var/start = D.start_fuel()
	if (start > capacity)
		R.error("Its [D.cc]cc [D.engine_name()] needs [round(start, 0.1)] units of one fuel to start and its tank holds [capacity]: it could never start. Draw a bigger tank or a smaller engine.", at, "E")
		return
	// A start takes nothing from the tank, but the engine will not turn over on less.
	if (start * 2 > capacity)
		R.warning("Its [D.cc]cc [D.engine_name()] will not start on less than [round(start, 0.1)] units in the tank, over half of the [capacity] it holds. Draw a bigger tank.", at, "E")
	if (!D.plane())
		R.note("A full tank of [capacity] units drives it for about [vehicle_figure_time(D.drive_seconds())] in top gear.", at, "E")
		return
	var/low = D.flight_seconds(FALSE)
	if (low < VEHICLE_SHEET_SHORT_FLIGHT)
		R.warning("A full tank of [capacity] units keeps it about [low] seconds in low flight: barely time to circle and land. Draw a bigger tank or a thriftier engine.", at, "T")
	else
		R.note("A full tank of [capacity] units keeps it about [vehicle_figure_time(low)] in low flight or [vehicle_figure_time(D.flight_seconds(TRUE))] at cruise. The pilot is told the time left at liftoff and warned when it runs low.", at, "T")

#undef VEHICLE_SHEET_SHORT_FLIGHT
