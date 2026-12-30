// ============================================================
// What a drawn airship will do (docs/airship-sheets.md)
// ------------------------------------------------------------
// An airship sheet (air_draught.dm) says how the airship built from it
// performs: the best telegraph step her engines make and the way that gives,
// what each engine's tank holds, what an engine burns an hour at each step,
// how long and how far a full tank takes her, and the lifting gas her cells
// need. The window's Figures panel lists the rows of figures(); the sheet's
// summary prints them.
//
// Each figure calls what the built airship uses: an engine aboard burns its
// idle share every second it runs (engine_fuel_per_second(),
// internal_combustion.dm) and pays for every half minute under way by the
// telegraph step (engine_craft_fuel(), which craft_burn() spends); she makes
// half ahead on CRAFT_THRUST_HALF of push a tile of deck and full ahead on
// CRAFT_THRUST_FULL (hull_drives.dm), and each step is VESSEL_TILES_PER_STEP
// tiles every VESSEL_HOP_INTERVAL. tests/airship_sheets/probe.dm builds the
// scout airship at a yard and compares.
// ============================================================

// A full tank that keeps her under way for less than this at her best speed
// barely leaves the mooring.
#define AIR_SHEET_SHORT_RANGE 300

/// Returns the units the fuel tank drawn as part holds, or 0 when it is not a tank.
/datum/air_draught/proc/tank_units(part)
	var/list/P = air_draught_parts()[part]
	if (!P || !P["tank"])
		return 0
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = P["path"]
	return initial(K.volume)

// Each engine draws from its own tank, the nearest when she is built
// (airship_yard.dm). The sheet reckons on the smallest, the first to run dry.
/// Returns the units of fuel the smallest tank holds, or 0 with no tank.
/datum/air_draught/proc/fuel_capacity()
	. = 0
	for (var/key in tank_cells())
		var/list/C = cells[key]
		var/units = tank_units(C[3])
		if (!. || units < .)
			. = units

/// Returns how many of her engines have a tank to draw from.
/datum/air_draught/proc/fuelled_engines()
	return min(count_parts("E"), length(tank_cells()))

/// Returns the fuel one drawn engine burns a second at full load, as fuelefficiency holds it once built.
/datum/air_draught/proc/engine_burn()
	var/list/E = vehicle_draught_engines[engine]
	if (!E)
		return 0
	var/obj/structure/engine/internal/P = E["path"]
	return initial(P.fuelefficiency) * cc / 1000

/// Returns the units of one fuel a drawn engine needs in its tank to start.
/datum/air_draught/proc/start_fuel()
	return engine_start_fuel(engine_burn())

// The best telegraph step the engines with tanks make, as max_speed() finds
// it for the built airship: her tiles of deck are her mass.
/// Returns the best telegraph step her fuelled engines make.
/datum/air_draught/proc/best_step()
	var/tiles = max(1, length(deck_cells()))
	var/push = engine_power() * fuelled_engines()
	if (push / tiles >= CRAFT_THRUST_FULL)
		return VESSEL_SPEED_FULL
	if (push / tiles >= CRAFT_THRUST_HALF)
		return VESSEL_SPEED_HALF
	return VESSEL_SPEED_SLOW

// What one running engine burns a second under way at a telegraph step: its
// idle share, and the step's share of full load for the way she makes.
/// Returns the fuel a second one engine burns under way at step, or holding position at step 0.
/datum/air_draught/proc/step_burn(step = VESSEL_SPEED_SLOW)
	var/burn = engine_burn()
	return engine_fuel_per_second(burn, ENGINE_IDLE_POWER_SHARE) + engine_craft_fuel(burn, clamp(step / VESSEL_SPEED_FULL, 0, 1), 1)

/// Returns the seconds a full tank keeps an engine running under way at step.
/datum/air_draught/proc/step_seconds(step = VESSEL_SPEED_SLOW)
	var/burn = step_burn(step)
	return burn > 0 ? round(fuel_capacity() / burn) : 0

/// Returns the tiles she makes a minute at a telegraph step.
/proc/air_draught_step_pace(step)
	switch (step)
		if (VESSEL_SPEED_FULL)
			return round(600 / AIRSHIP_DELAY_FULL + 0.0001)
		if (VESSEL_SPEED_HALF)
			return round(600 / AIRSHIP_DELAY_HALF + 0.0001)
		if (VESSEL_SPEED_SLOW)
			return round(600 / AIRSHIP_DELAY_SLOW + 0.0001)
	return 0

/// Returns the tiles a full tank takes her at a telegraph step.
/datum/air_draught/proc/step_range(step = VESSEL_SPEED_SLOW)
	return round(step_seconds(step) * air_draught_step_pace(step) / 60)

// Rows of list("label", "value", "hint"), as the vehicle sheet's figures().
/// Returns the sheet's performance figures as rows of label, value and hint.
/datum/air_draught/proc/figures()
	. = list()
	var/engines = count_parts("E")
	var/fuelled = fuelled_engines()
	var/tiles = length(deck_cells())
	var/best = best_step()
	var/list/E = vehicle_draught_engines[engine]
	var/fuels = E ? english_list(E["fuels"], and_text = " or ") : "fuel"
	var/gas = length(gas_cells()) * AIR_DRAUGHT_CELL_GAS
	if (!fuelled)
		. += list(list("Best speed", "slow ahead, [air_draught_step_pace(VESSEL_SPEED_SLOW)] tiles a minute", engines ? "Her engines have no tanks to draw from, so she only drifts." : "With no engine she only drifts."))
	else
		. += list(list("Best speed", "[ship_draught_step_name(best)], [air_draught_step_pace(best)] tiles a minute", "Her engines push [round(engine_power() * fuelled)] against [tiles] tile\s of deck: half ahead needs [tiles * CRAFT_THRUST_HALF], full ahead [tiles * CRAFT_THRUST_FULL]."))
		var/capacity = fuel_capacity()
		. += list(list("Fuel tank", "[capacity] units an engine", "Of [fuels]. Each engine draws from its own tank; reckoned on the smallest. Built tanks leave empty."))
		. += list(list("Starting", "[round(start_fuel(), 0.1)] units", "Of one fuel in a tank before its engine will start."))
		. += list(list("Engine torque", "[engine_type_torque(E ? E["path"] : null, engine_power())[1]] Nm peak", "Each [cc]cc engine: [engine_type_torque_text(E ? E["path"] : null, engine_power())]. Her propellers push by its power; its torque does not change her speed."))
		var/list/burns = list()
		var/list/lasts = list()
		var/list/ranges = list()
		for (var/step = VESSEL_SPEED_SLOW, step <= best, step++)
			var/word = step == VESSEL_SPEED_FULL ? "full" : (step == VESSEL_SPEED_HALF ? "half" : "slow")
			burns += "[round(step_burn(step) * 3600, 0.01)] [word]"
			lasts += "[vehicle_figure_time(step_seconds(step))] [word]"
			ranges += "[step_range(step)] [word]"
		. += list(list("Engine burns", "[jointext(burns, ", ")] an hour", "Units of fuel (a litre each) each engine burns under way. Holding position it burns [round(step_burn(0) * 3600, 0.01)]."))
		. += list(list("Full tank lasts", jointext(lasts, ", "), "Under way at each speed. An engine that runs dry stops pushing."))
		. += list(list("Range", "[jointext(ranges, ", ")] tiles", "On a full tank at each speed."))
	if (gas)
		. += list(list("Lifting gas", "[gas] units", "Of hydrogen or helium to fill her [length(gas_cells())] cell\s. Helium lifts a tenth less."))
	var/hatches = count_parts("B")
	if (hatches)
		. += list(list("Bomb hatches", "[hatches]", "Each drops what is loaded into it on the ground below."))

/// Returns the performance figures as lines of plain text for the sheet's summary.
/datum/air_draught/proc/figure_lines()
	. = list()
	for (var/list/F in figures())
		. += "[F[1]]: [F[2]]."

// ---- Checks ----

// After the engines check (40), which says when engines and tanks do not pair.
/datum/design_check/air_sheet/endurance
	order = 45

/datum/design_check/air_sheet/endurance/sheet_check(datum/air_draught/D, datum/design_report/R)
	if (!D.fuelled_engines())
		return
	var/capacity = D.fuel_capacity()
	var/list/tanks = D.tank_cells()
	var/start = D.start_fuel()
	if (start > capacity)
		R.error("Her [D.cc]cc [D.engine_name()] needs [round(start, 0.1)] units of one fuel to start and her smallest tank holds [capacity]: it could never start. Draw a bigger tank or a smaller engine.", tanks, "E")
		return
	if (start * 2 > capacity)
		R.warning("Her [D.cc]cc [D.engine_name()] will not start on less than [round(start, 0.1)] units in its tank, over half of the [capacity] the smallest holds. Draw bigger tanks.", tanks, "E")
	var/best = D.best_step()
	var/seconds = D.step_seconds(best)
	if (seconds < AIR_SHEET_SHORT_RANGE)
		R.warning("A full tank of [capacity] units keeps an engine running about [vehicle_figure_time(seconds)] at [ship_draught_step_name(best)], some [D.step_range(best)] tiles: barely off her mooring. Draw bigger tanks or thriftier engines.", tanks, "T")
	else
		R.note("A full tank of [capacity] units keeps an engine running about [vehicle_figure_time(seconds)] at [ship_draught_step_name(best)], some [D.step_range(best)] tiles, or [vehicle_figure_time(D.step_seconds(VESSEL_SPEED_SLOW))] and [D.step_range(VESSEL_SPEED_SLOW)] tiles at slow ahead.", tanks, "T")

#undef AIR_SHEET_SHORT_RANGE
