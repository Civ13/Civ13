// ============================================================
// What a planned spacecraft will do (docs/spacecraft-plans.md)
// ------------------------------------------------------------
// A spacecraft plan (spacecraft_plan.dm) says how the ship built from it
// flies before a kit is unfolded: the tiles of hull her main engine pushes,
// how long a full burn takes to bring her to full speed on the orbit chart,
// the propellant and time a passage costs and how far her tank takes her on her
// thrusters.
//
// Nothing here is a second set of sums. Each figure calls the proc the built
// ship herself uses (spacecraft.dm): spacecraft_footprint() lays her hull,
// spacecraft_full_accel() is her token's push, spacecraft_step_burn() is what
// her drive takes a chart step, and the thruster procs are her helm's.
// tests/orbit_world/spacecraft_plan_probe.dm builds a plan and compares the
// plan's figures with the ship's own.
// ============================================================

// The passage the Figures panel prices: a quarter of the way across the chart.
#define SPACECRAFT_FIGURE_PASSAGE 25

/// Returns the tiles of hull the plan's modules make, docked walls counted once.
/datum/spacecraft_plan/proc/hull_tiles()
	var/list/slots = list()
	for (var/at in cells)
		var/list/W = spacecraft_plan_where(at)
		slots += list(list(W[2], W[3], W[1]))
	return spacecraft_slot_tiles(slots)

/// Returns the chart squares a second a second her main engine gives her.
/datum/spacecraft_plan/proc/full_accel()
	return spacecraft_full_accel(hull_tiles())

/// Returns the seconds of full burn that take her from rest to full speed.
/datum/spacecraft_plan/proc/full_speed_seconds()
	var/a = full_accel()
	return a > 0 ? CHART_MAX_SPEED / a : 0

// A passage speeds her up and slows her down again: two burns. With no
// distance given it is the longest burn there is, up to full speed and back.
/// Returns the propellant a passage of that many chart squares takes from rest to rest.
/datum/spacecraft_plan/proc/passage_burn(squares = 0)
	var/a = full_accel()
	if (a <= 0)
		return 0
	return spacecraft_burn_units(squares ? chart_passage_burn_seconds(squares, a, CHART_MAX_SPEED) : full_speed_seconds() * 2)

/// Returns the seconds a passage of that many chart squares takes from rest to rest.
/datum/spacecraft_plan/proc/passage_seconds(squares)
	var/a = full_accel()
	return a > 0 ? chart_passage_seconds(squares, a, CHART_MAX_SPEED) : 0

/// Returns the seconds of full burn a full tank gives her main engine.
/datum/spacecraft_plan/proc/tank_burn_seconds()
	return spacecraft_tank_units() / spacecraft_step_burn(1) * CHART_STEP_SECONDS

/// Returns the tiles a full tank moves her on her thrusters.
/datum/spacecraft_plan/proc/thruster_tiles()
	return round(spacecraft_tank_units() / spacecraft_thruster_tile_burn())

// The window's Figures panel and the plan's own summary both read this.
/// Returns the plan's flight figures as rows of label, value and hint.
/datum/spacecraft_plan/proc/figures()
	. = list()
	if (!cells.len)
		return
	var/tank = spacecraft_tank_units()
	var/passage = passage_burn()
	. += list(list("Hull", "[hull_tiles()] tiles", "What her main engine pushes. Docked modules share the wall between them."))
	. += list(list("Full speed", "[CHART_MAX_SPEED] square a second after [vehicle_figure_time(full_speed_seconds())]", "Of full burn from rest, on the orbit chart. A bigger hull is slower to get going and slower to stop."))
	. += list(list("Tank", "[tank] units", "Of rocket propellant, poured in at her helm. Every ship has the same tank; a built ship's is empty."))
	. += list(list("Passage", "[round(passage_burn(SPACECRAFT_FIGURE_PASSAGE), 0.1)] units and [vehicle_figure_time(passage_seconds(SPACECRAFT_FIGURE_PASSAGE))] for [SPACECRAFT_FIGURE_PASSAGE] squares", "From rest to rest on the orbit chart: she burns to speed up and again to stop. A shorter passage takes less."))
	if (passage > tank)
		. += list(list("Flat out", "[round(passage, 0.1)] units, more than her tank", "To reach full speed and stop again. She makes her passages below full speed."))
	else
		. += list(list("Flat out", "[round(passage, 0.1)] units to full speed and a stop", "The most one passage can burn, however long: [round(tank / passage)] a tank."))
	. += list(list("Full burn", vehicle_figure_time(tank_burn_seconds()), "Of her main engine on a full tank."))
	. += list(list("Thrusters", "[thruster_tiles()] tiles a tank at [spacecraft_thruster_pace()] a second", "For docking and close work: [spacecraft_thruster_tile_burn()] unit a tile, at most [spacecraft_thruster_reach()] tiles a firing."))

/// Returns the flight figures as lines of plain text for the plan's summary.
/datum/spacecraft_plan/proc/figure_lines()
	. = list()
	for (var/list/F in figures())
		. += "[F[1]]: [F[2]]."

// ---- Checks ----

// After the living check (60): what her tank buys.
/datum/design_check/spacecraft_plan/propellant
	order = 70

/datum/design_check/spacecraft_plan/propellant/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	if (!D.cells.len)
		return
	var/tank = spacecraft_tank_units()
	var/passage = D.passage_burn()
	if (passage > tank)
		R.warning("Her [D.hull_tiles()] tiles of hull take [round(passage, 0.1)] units of propellant to reach full speed and stop again, and her tank holds [tank]: plan her passages below full speed, or draw fewer modules.")
	else
		R.note("A full tank of [tank] units takes her to full speed and back to rest [round(tank / passage)] time\s, or [D.thruster_tiles()] tiles on her thrusters.")

#undef SPACECRAFT_FIGURE_PASSAGE
