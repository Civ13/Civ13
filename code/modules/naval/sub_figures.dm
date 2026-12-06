// ============================================================
// What a drawn submarine will do (docs/ship-draught.md, "Submarine sheets")
// ------------------------------------------------------------
// A submarine sheet (sub_draught.dm) says how the boat assembled from it
// performs: her speed, how far a full battery drives her under water, how
// long her air lasts a crew, and how long and how far her stern tank runs a
// diesel.
//
// Nothing here is a second set of sums. Each figure calls the proc the boat
// herself uses: submarine_sheet_hull() and submarine_speeds()
// (ships/submarine_assembly.dm), submarine_battery_capacity() and
// submarine_battery_tiles() (ships/submarine_systems.dm),
// submarine_air_capacity() and submarine_air_endurance(), which breathes and
// vents a hull's air exactly as a dived boat does (ships/submarine_air.dm),
// and engine_fuel_per_second() (internal_combustion.dm).
// tests/submarine/sheet.dm compares the figures with an assembled boat.
// ============================================================

// The crews the air is reckoned for: a watch of two and a full boat.
#define SUB_SHEET_WATCH 2
#define SUB_SHEET_FULL_CREW 6
// The diesel the pen fits (sub_draught/layout()).
#define SUB_SHEET_DIESEL /obj/structure/engine/internal/diesel/premade/submarine
#define SUB_SHEET_TANK /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank

/// Returns the tenths of a second a tile takes in the boat's top gear.
/datum/sub_draught/proc/top_interval()
	var/alist/gears = submarine_speeds(submarine_sheet_hull(length))
	return gears[length(gears)]

/// Returns the battery units she holds fully charged.
/datum/sub_draught/proc/battery_units()
	return submarine_battery_capacity(fitting_count("E"))

/// Returns the tiles a full battery drives her submerged at top speed, with or without floodlights.
/datum/sub_draught/proc/submerged_tiles(floodlights = FALSE)
	return submarine_battery_tiles(battery_units(), top_interval(), floodlights)

/// Returns the compressed air her bank holds full.
/datum/sub_draught/proc/air_units()
	return submarine_air_capacity(fitting_count("A"))

/// Returns the seconds her hull air and full bank keep breathers alive submerged.
/datum/sub_draught/proc/air_seconds(breathers)
	return submarine_air_endurance(length * SUB_DRAUGHT_BEAM, air_units(), breathers)

/// Returns the units of diesel her stern tank holds.
/datum/sub_draught/proc/fuel_capacity()
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/K = SUB_SHEET_TANK
	return initial(K.volume)

/// Returns the fuel a second a running diesel of cc burns in her stern, surfaced or submerged.
/datum/sub_draught/proc/diesel_burn(cc)
	var/obj/structure/engine/internal/diesel/P = SUB_SHEET_DIESEL
	return engine_fuel_per_second(initial(P.fuelefficiency) * cc / 1000, ENGINE_IDLE_POWER_SHARE)

/// Returns the fuel a tile under way costs a diesel of cc, as the built boat's drive_fuel_per_tile() (vehicle_fuel.dm).
/datum/sub_draught/proc/tile_burn(cc)
	var/obj/structure/engine/internal/diesel/P = SUB_SHEET_DIESEL
	return engine_tile_fuel(initial(P.fuelefficiency) * cc / 1000, ENGINE_HULL_FUEL_FACTOR)

/// Returns the seconds a full stern tank keeps her under way at top speed on a diesel of cc.
/datum/sub_draught/proc/drive_seconds(cc)
	var/interval = top_interval()
	var/burn = diesel_burn(cc) + (interval > 0 ? tile_burn(cc) * 10 / interval : 0)
	return burn > 0 ? round(fuel_capacity() / burn) : 0

/// Returns the cc of the diesel the submarine pen fits.
/datum/sub_draught/proc/pen_diesel_cc()
	var/obj/structure/engine/internal/diesel/P = SUB_SHEET_DIESEL
	return initial(P.enginesize)

/// Returns the seconds a full stern tank runs a diesel of cc.
/datum/sub_draught/proc/run_seconds(cc)
	var/burn = diesel_burn(cc)
	return burn > 0 ? round(fuel_capacity() / burn) : 0

/// Returns seconds as words, or "over N h" at the reckoning's limit.
/proc/sub_figure_air_time(seconds, limit = 21600)
	return seconds >= limit ? "over [round(limit / 3600)] h" : vehicle_figure_time(seconds)

// The window's figures list and the sheet's own summary both read this. Each
// row is list("label", "value", "hint").
/// Returns the sheet's performance figures as rows of label, value and hint.
/datum/sub_draught/proc/figures()
	. = list()
	var/interval = top_interval()
	var/hull = submarine_sheet_hull(length)
	. += list(list("Top speed", "[vehicle_figure_speed(interval)] tiles a second", "In top gear, surfaced or submerged. At [length] sections she handles as the pen's [hull == "explorer" ? "Explorer" : "Scout"]; a boat of 6 or more is the slower."))
	var/battery = battery_units()
	. += list(list("Battery", "[battery] units", "Half a bank in her hull and one more for each battery bank. Flat, it charges in [vehicle_figure_time(submarine_battery_charge_seconds(battery))] on the surface. A full charge pays for [submarine_battery_pings(battery)] sonar pings."))
	var/dark = submerged_tiles(FALSE)
	. += list(list("Submerged", "[dark] tiles, [submerged_tiles(TRUE)] with floodlights", "On a full battery at top speed: about [vehicle_figure_time(dark * interval / 10)] under way. A flat battery stops her motors until she surfaces."))
	. += list(list("Air", "[sub_figure_air_time(air_seconds(SUB_SHEET_WATCH))] for [SUB_SHEET_WATCH] aboard, [sub_figure_air_time(air_seconds(SUB_SHEET_FULL_CREW))] for [SUB_SHEET_FULL_CREW]", "Submerged with a sound hull, until the air cannot be breathed. Each air bank adds to it; leaks and blowing the lock-out chamber cost air. Empty, the bank fills in [vehicle_figure_time(submarine_air_recharge_seconds(air_units()))] on the surface."))
	var/cc = pen_diesel_cc()
	. += list(list("Fuel tank", "[fuel_capacity()] units", "Of diesel, in her stern. Built tanks leave empty."))
	. += list(list("Diesel runs", "[vehicle_figure_time(drive_seconds(cc))] under way on a [cc]cc diesel", "At top speed, surfaced or submerged: [round(tile_burn(cc) * FUEL_TILES_PER_100KM, 0.1)] units a 100 km (a tile is a metre, a unit a litre). Idling it burns [round(diesel_burn(cc) * 3600, 0.01)] units an hour. The pen fits a slow-running marine diesel that sips its fuel."))
	// Her diesel must run for her to make way, dived or not, so the tank and not the battery sets how far she goes.
	. += list(list("Range", "[round(drive_seconds(cc) * 10 / interval, 10)] tiles on a full tank", "At top speed with the pen's diesel running all the way. Her diesel must run for her to make way, surfaced or submerged."))
	var/berths = fitting_count("B")
	var/tubes = fitting_count("T")
	. += list(list("Aboard", "[berths] berth\s, [fitting_count("L")] locker\s, [hatches()] hatch[hatches() == 1 ? "" : "es"]", "Berths and lockers for her crew, and the lock-out hatches they board and dive by."))
	if (tubes)
		. += list(list("Torpedo tubes", "[tubes]", "In her bow, fired along her heading."))

/// Returns the performance figures as lines of plain text for the sheet's summary.
/datum/sub_draught/proc/figure_lines()
	. = list()
	for (var/list/F in figures())
		. += "[F[1]]: [F[2]]."

// ---- Checks ----

// After the banks check (40).
/datum/design_check/sub/endurance
	order = 45

/datum/design_check/sub/endurance/sub_check(datum/sub_draught/D, datum/design_report/R)
	var/list/banks = D.fitting_cells("E") + D.fitting_cells("A")
	R.note("A full battery drives her about [D.submerged_tiles(FALSE)] tiles submerged, and her air keeps [SUB_SHEET_WATCH] aboard about [sub_figure_air_time(D.air_seconds(SUB_SHEET_WATCH))] or [SUB_SHEET_FULL_CREW] about [sub_figure_air_time(D.air_seconds(SUB_SHEET_FULL_CREW))]. Surface to charge and air her.", banks.len ? banks : null, "E")

#undef SUB_SHEET_WATCH
#undef SUB_SHEET_FULL_CREW
#undef SUB_SHEET_DIESEL
#undef SUB_SHEET_TANK
