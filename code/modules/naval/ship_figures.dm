// ============================================================
// What a drawn ship will do (docs/ship-draught.md, "Figures")
// ------------------------------------------------------------
// A ship's draught (ship_draught.dm) says how the ship built from it performs:
// the weight her drives push and what each pushes, her best pace, what her
// engines burn at each telegraph order and how long and how far a fuel tank
// takes her, and what she carries: rowers, beds, guns, crates and pumps.
//
// Nothing here is a second set of sums. Her weight and pushes are the sheet's
// own mass(), sail_push() and engine_push(), which the helm's max_speed()
// reads the same way (hull_drives.dm); an engine's burn is the built engine's
// engine_fuel_per_second() and engine_craft_fuel() and its start
// engine_start_fuel() (internal_combustion.dm), sized as draught_size_engine()
// sizes it. tests/naval_carrier/draught_probe.dm builds an engine and
// compares.
// ============================================================

// The tanks a figure is given for: the smallest and the biggest fuel tank.
#define SHIP_SHEET_SMALL_TANK /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small
#define SHIP_SHEET_BIG_TANK /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank

// The engines on her main deck that burn fuel from a tank, one row of
// ship_draught_pieces() for each engine drawn.
/// Returns the piece rows of the fuel-burning engines drawn on her main deck.
/datum/ship_draught/proc/fuel_engines()
	. = list()
	for (var/key in cells)
		var/list/C = cells[key]
		if (!C[2])
			continue
		var/list/P = ship_draught_pieces()[C[2]]
		if (P && P["drive"] == "engine" && P["cc"])
			. += list(P)

/// Returns the fuel a second engine piece P burns at full load once built at its size.
/proc/ship_draught_engine_burn(list/P)
	if (!P || !P["cc"])
		return 0
	var/obj/structure/engine/internal/E = P["path"]
	return initial(E.fuelefficiency) * P["cc"] / 1000

// What a running engine burns a second under way at a telegraph step: its
// idle share, and the step's share of full load for the way she makes.
/// Returns the fuel a second engine piece P burns under way at step.
/proc/ship_draught_engine_step_burn(list/P, step = VESSEL_SPEED_SLOW)
	var/burn = ship_draught_engine_burn(P)
	return engine_fuel_per_second(burn, ENGINE_IDLE_POWER_SHARE) + engine_craft_fuel(burn, clamp(step / VESSEL_SPEED_FULL, 0, 1), 1)

/// Returns the fuel a second all her engines burn together under way at step.
/datum/ship_draught/proc/step_burn(step = VESSEL_SPEED_SLOW)
	. = 0
	for (var/list/P in fuel_engines())
		. += ship_draught_engine_step_burn(P, step)

// Each engine draws from the tank coupled to it; the thirstiest runs dry first.
/// Returns the seconds a tank of units keeps her thirstiest engine running under way at step.
/datum/ship_draught/proc/tank_seconds(units, step = VESSEL_SPEED_SLOW)
	var/worst = 0
	for (var/list/P in fuel_engines())
		worst = max(worst, ship_draught_engine_step_burn(P, step))
	return worst > 0 ? round(units / worst) : 0

/// Returns the tiles a tank of units an engine takes her at step.
/datum/ship_draught/proc/tank_range(units, step = VESSEL_SPEED_SLOW)
	return round(tank_seconds(units, step) * air_draught_step_pace(step) / 60)

/// Returns the most fuel any of her engines needs in its tank to start.
/datum/ship_draught/proc/start_fuel()
	. = 0
	for (var/list/P in fuel_engines())
		. = max(., engine_start_fuel(ship_draught_engine_burn(P)))

/// Returns the fuels her engines burn, each named once.
/datum/ship_draught/proc/engine_fuels()
	. = list()
	for (var/list/P in fuel_engines())
		var/list/E = vehicle_draught_engines[P["engine"]]
		if (E)
			. |= E["fuels"]

// The window's figures and the sheet's own summary both read this. Each row
// is list("label", "value", "hint").
/// Returns the sheet's performance figures as rows of label, value and hint.
/datum/ship_draught/proc/figures()
	. = list()
	if (!cells.len)
		return
	var/weight = mass()
	var/list/pushes = list()
	if (sail_push())
		pushes += "sails [sail_push()]"
	var/benches = piece_count("R")
	if (benches)
		pushes += "oars [benches * CRAFT_OAR_THRUST]"
	if (engine_push())
		pushes += "engines [engine_push()]"
	. += list(list("Push", "[pushes.len ? jointext(pushes, ", ") : "none"] against [weight]", "Her weight is her hull by what it is made of, and her fittings past the [burden()] she carries free. Half ahead needs a push of [weight * CRAFT_THRUST_HALF] and full ahead [weight * CRAFT_THRUST_FULL]; sails cannot make full ahead. Cargo and crew aboard weigh on her too."))
	var/best = best_step()
	. += list(list("Pace", "[air_draught_step_pace(best)] tiles a minute at [ship_draught_step_name(best)]", "Slow ahead makes [air_draught_step_pace(VESSEL_SPEED_SLOW)] tiles a minute, half ahead [air_draught_step_pace(VESSEL_SPEED_HALF)] and full ahead [air_draught_step_pace(VESSEL_SPEED_FULL)]."))
	var/list/torques = list()
	for (var/kind in engine_kinds())
		var/list/P = ship_draught_pieces()[kind]
		torques += "[P["name"]]: [engine_type_torque_text(P["path"], ship_draught_engine_power(P))]"
	if (torques.len)
		var/list/first = ship_draught_pieces()[engine_kinds()[1]]
		var/list/T = engine_type_torque(first["path"], ship_draught_engine_power(first))
		. += list(list("Engine torque", "[T[1]] Nm peak[torques.len > 1 ? " (first kind)" : ""]", "[jointext(torques, "; ")]. At sea an engine drives by its power through the screw; its torque sets how hard it pulls on a belt pulley or a land vehicle."))
	var/list/engines = fuel_engines()
	if (engines.len)
		var/step = engine_step()
		var/fuels = english_list(engine_fuels(), and_text = " or ")
		var/list/burns = list()
		burns += "[round(step_burn(VESSEL_SPEED_SLOW) * 3600, 0.01)] slow"
		if (step >= VESSEL_SPEED_HALF)
			burns += "[round(step_burn(VESSEL_SPEED_HALF) * 3600, 0.01)] half"
		if (step >= VESSEL_SPEED_FULL)
			burns += "[round(step_burn(VESSEL_SPEED_FULL) * 3600, 0.01)] full"
		. += list(list("Engines burn", "[jointext(burns, ", ")] an hour", "Units of [fuels] (a litre each), all [engines.len] engine\s together. Each burns from the fuel tank or barrel coupled to it; an engine is built with the tank drawn beside it, or none. An engine needs [round(start_fuel(), 0.1)] units in its tank to start."))
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small = SHIP_SHEET_SMALL_TANK
		var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/big = SHIP_SHEET_BIG_TANK
		// The tanks drawn beside her engines, or the biggest tank there is.
		var/drawn = coupled_tank_units()
		var/units = drawn ? drawn : initial(big.volume)
		var/list/lasts = list()
		var/list/ranges = list()
		for (var/order in list(VESSEL_SPEED_SLOW, VESSEL_SPEED_HALF, VESSEL_SPEED_FULL))
			if (order > step)
				break
			var/word = order == VESSEL_SPEED_FULL ? "full" : (order == VESSEL_SPEED_HALF ? "half" : "slow")
			lasts += "[vehicle_figure_time(tank_seconds(units, order))] [word]"
			ranges += "[tank_range(units, order)] [word]"
		. += list(list("Fuel lasts", "[jointext(lasts, ", ")] on [units] units", "[drawn ? "The smallest fuel tank drawn beside one of her engines, [units] units" : "A huge fuel tank of [units] units coupled to each engine; draw fuel tanks beside her engines to have them fitted"]; the thirstiest engine runs dry first. A small tank of [initial(small.volume)] units lasts [vehicle_figure_time(tank_seconds(initial(small.volume), step))] at [ship_draught_step_name(step)]."))
		. += list(list("Range", "[jointext(ranges, ", ")] tiles", "On that tank, under her engines alone. A bigger engine burns more for the same pace, so draw no more engine than her speed needs, and sail or row when you can."))
	if (piece_count("E"))
		. += list(list("Steam", "[piece_count("E")] steam engine\s", "A steam engine burns the fires lit under its boiler, not a fuel tank: keep fuel for them aboard."))
	var/list/aboard = list()
	if (benches)
		aboard += "[benches] rower\s"
	if (piece_count("B"))
		aboard += "[piece_count("B")] bed\s"
	if (piece_count("C"))
		aboard += "[piece_count("C")] crate\s"
	var/guns = piece_count("H") + piece_count("Z")
	if (guns)
		aboard += "[guns] cannon\s"
	if (piece_count("GT"))
		aboard += "[piece_count("GT")] gun turret\s"
	if (piece_count("L"))
		aboard += "[piece_count("L")] torpedo tube\s"
	if (piece_count("DC"))
		aboard += "[piece_count("DC")] depth charge rack\s"
	if (piece_count("AP"))
		aboard += "[piece_count("AP")] belt armour plate\s"
	var/pumps = piece_count("P") + piece_count("Q") + piece_count("U")
	if (pumps)
		aboard += "[pumps] pump\s"
	if (aboard.len)
		. += list(list("Aboard", jointext(aboard, ", "), "What is drawn on all her decks. Every bench needs a rower to push."))

/// Returns the performance figures as lines of plain text for the sheet's summary.
/datum/ship_draught/proc/figure_lines()
	. = list()
	for (var/list/F in figures())
		. += "[F[1]]: [F[2]]."

#undef SHIP_SHEET_SMALL_TANK
#undef SHIP_SHEET_BIG_TANK
