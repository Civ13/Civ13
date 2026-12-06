// Starting a hand-built plane's engine (internal_combustion.dm turn_on): a
// start takes five seconds of the engine's full-load fuel, all of one fuel it
// burns. A big engine built at the engine maker needs more than a nearly
// empty small tank holds; the start then says why instead of doing nothing.
// Runs on a clean patch after the assembly cases and removes what it builds.

/proc/aircraft_engine_start_checks()
	aircraft_lay_sections(12, 10, 14, 13)
	// As the engine maker builds a 20,000 cc hot bulb engine.
	var/obj/structure/engine/internal/hotbulb/E = new(locate(13, 10, 1))
	E.enginesize = 20000
	E.maxpower *= 20
	E.fuelefficiency *= 20
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/K = new(locate(13, 10, 1))
	for (var/list/C in list(list(12, 10), list(14, 10), list(12, 13), list(14, 13)))
		new /obj/structure/vehicleparts/movement(locate(C[1], C[2], 1))
	new /obj/structure/bed/chair/drivers/aircraft/loose(locate(13, 11, 1))
	var/obj/structure/vehicleparts/axis/aircraft/airframe/A = new(locate(13, 12, 1))
	aircraft_check(isnull(A.assemble(SOUTH)) && A.engine == E && E.fueltank == K, "the experimental kit's airframe assembles around a big engine and the small tank")
	var/mob/living/human/pilot = aircraft_bailout_human(locate(13, 11, 1))

	var/why = E.fuel_start_refusal()
	aircraft_check(why && findtext(why, "no fuel it can burn") && findtext(why, "gasoline"), "an empty tank says the engine has nothing to burn and names its fuels ([why])")
	E.turn_on(pilot)
	aircraft_check(!E.on, "it does not start on an empty tank")

	// 40 units is plenty for the hangar's aero engine, not for 20 litres.
	K.reagents.add_reagent("gasoline", 40, safety = TRUE)
	why = E.fuel_start_refusal()
	aircraft_check(E.start_fuel_needed() == 50 && why && findtext(why, "needs at least 50 units") && findtext(why, "holds 40"), "a short tank says how much the start needs and how much it holds ([why])")
	E.turn_on(pilot)
	aircraft_check(!E.on && K.reagents.get_reagent_amount("gasoline") == 40, "the short start fails without burning fuel")

	// A mix does not add up: the start takes all of one fuel.
	K.reagents.add_reagent("diesel", 30, safety = TRUE)
	aircraft_check(E.fuel_start_refusal() && !E.start_fuel(), "40 gasoline and 30 diesel do not make one 50-unit start")

	K.reagents.add_reagent("gasoline", 20, safety = TRUE)
	aircraft_check(isnull(E.fuel_start_refusal()) && E.start_fuel() == "gasoline", "with 60 gasoline the start has enough")
	E.turn_on(pilot)
	aircraft_check(E.on, "and the engine starts")
	E.on = FALSE
	E.run_generation++

	// No tank fitted: said, not silent.
	E.fueltank = null
	why = E.fuel_start_refusal()
	aircraft_check(why && findtext(why, "no fuel tank"), "an engine with no tank says so ([why])")
	E.fueltank = K

	// Started, a small engine still cannot pull the airframe, and the stall says so.
	var/obj/structure/engine/internal/gasoline/efficient/small = new(locate(1, 1, 1))
	var/weight = A.get_weight()
	why = A.engine_load_refusal(weight, small.maxpower * 2)
	aircraft_check(weight > 240 && why && findtext(why, "weighs [round(weight)]") && findtext(why, "the 240 its engine can pull"), "a 1000 cc engine's 240 pulling power cannot move the airframe and the stall says why ([why])")
	aircraft_check(isnull(A.engine_load_refusal(weight, E.maxpower * 2)), "the 20,000 cc engine pulls it")
	// The reported case: a gasoline engine on a tank of diesel says it cannot burn it.
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/D = new(locate(1, 1, 1))
	D.reagents.add_reagent("diesel", 199, safety = TRUE)
	D.reagents.add_reagent("gasoline", 0.3, safety = TRUE)
	small.fueltank = D
	why = small.fuel_start_refusal()
	aircraft_check(why && findtext(why, "needs at least 1 units") && findtext(why, "holds 0.3"), "a gasoline engine on 199 diesel and a dash of gasoline will not start and says so ([why])")
	D.reagents.clear_reagents()
	D.reagents.add_reagent("diesel", 199, safety = TRUE)
	why = small.fuel_start_refusal()
	aircraft_check(why && findtext(why, "no fuel it can burn") && findtext(why, "gasoline") && !findtext(why, "diesel"), "on diesel alone it names the fuels it burns ([why])")
	small.fueltank = null
	qdel(D)
	qdel(small)

	qdel(pilot)
	for (var/atom/movable/part in A.components.Copy())
		if (part != A)
			qdel(part)
	qdel(A)
	aircraft_clear_patch(11, 7, 20, 16)

// The reported case after the engine fix: the experimental kit plane with a
// 3000 cc gasoline engine, a full small tank, a pilot and a passenger taking
// the notes. A car engine's own thrift left it about a minute in the air at
// best, with nothing left for the taxi out and the landing the Powered Flight
// demonstration asks for after its minute aloft; a hand-built
// airframe burns like the hangar's aero engine, and the pilot hears how long
// the tank lasts and is warned before it runs dry.
/proc/aircraft_flight_endurance_checks()
	aircraft_lay_sections(12, 10, 14, 13)
	var/obj/structure/engine/internal/gasoline/efficient/E = new(locate(13, 10, 1))
	E.enginesize = 3000
	E.maxpower *= 3
	E.fuelefficiency *= 3
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/K = new(locate(13, 10, 1))
	for (var/list/C in list(list(12, 10), list(14, 10), list(12, 13), list(14, 13)))
		new /obj/structure/vehicleparts/movement(locate(C[1], C[2], 1))
	new /obj/structure/bed/chair/drivers/aircraft/loose(locate(13, 11, 1))
	var/obj/structure/vehicleparts/axis/aircraft/airframe/A = new(locate(13, 12, 1))
	aircraft_check(isnull(A.assemble(SOUTH)) && A.engine == E && E.fueltank == K, "the experimental kit's airframe assembles around a 3000 cc engine and the small tank")
	var/mob/living/human/pilot = aircraft_bailout_human(locate(13, 11, 1))
	var/mob/living/human/notetaker = aircraft_bailout_human(locate(13, 12, 1))
	K.reagents.add_reagent("gasoline", 120, safety = TRUE)
	aircraft_check(isnull(A.engine_load_refusal(A.get_weight(), E.maxpower * 2)), "the 3000 cc engine pulls the plane with two aboard (weight [round(A.get_weight())] against [E.maxpower * 2])")
	// Low flight at full throttle, the thirstiest it flies.
	A.flight_state = AIRCRAFT_LOW
	A.currentspeed = A.speeds
	A.vehicle_m_delay = A.get_speed()
	E.on = TRUE
	// Nothing is wired to a vehicle's engine: it runs at its idle tenth.
	E.currentpower = E.process_power_output()
	A.aircraft_load(TRUE)
	var/car_figure = E.fuelefficiency * 2 * 1.5 * A.load_scale()
	aircraft_check(A.flight_burn_per_second() < car_figure, "the hand-built airframe burns less in the air than the car engine's own figure ([A.flight_burn_per_second()] < [car_figure])")
	var/endurance = A.flight_endurance()
	var/range = A.flight_range_tiles(FALSE)
	var/timed = endurance * 10 / A.aircraft_step_delay()
	aircraft_check(range > 0 && abs(range - timed) <= max(2, timed * 0.01), "her range left in low flight is her endurance at her pace ([range] against [timed] tiles)")
	aircraft_check(abs(A.flight_fuel_for_tiles(range, FALSE) - K.reagents.get_reagent_amount("gasoline")) <= A.flight_fuel_per_tile(FALSE), "and that range needs the fuel she has")
	var/gauge = jointext(A.fuel_report_lines(), " ")
	aircraft_check(findtext(gauge, "Fuel: 120 of 120 units (100%)") && findtext(gauge, "Range left: about"), "her fuel gauge reads the tank and the range left ([gauge])")
	aircraft_check(endurance >= 90, "a full small tank keeps it in low flight for the demonstration's minute and a landing ([endurance] s)")
	// The same plane drawn on a vehicle sheet promises what the pilot is told
	// (craft/vehicle_figures.dm): the designer and the liftoff message agree.
	var/datum/vehicle_draught/kit = vehicle_draught_from_rows("kit plane", "plane", "efficient", 3000, list("aW. a.E aW.", "a.. a.D a..", "a.. a.Y a..", "aW. a.. aW."))
	aircraft_check(kit.fuel_capacity() == K.volume && kit.engine_burn() == E.fuelefficiency && kit.start_fuel() == E.start_fuel_needed(), "the kit plane's sheet has her tank, her engine's burn and her starting fuel ([kit.fuel_capacity()], [kit.engine_burn()], [kit.start_fuel()])")
	aircraft_check(kit.flight_seconds(FALSE) == endurance, "her sheet gives the low flight time the pilot is told at liftoff ([kit.flight_seconds(FALSE)] s against [endurance] s)")
	A.flight_state = AIRCRAFT_CRUISE
	aircraft_check(kit.flight_seconds(TRUE) == A.flight_endurance() && kit.flight_seconds(TRUE) > endurance, "and the longer time at cruise ([kit.flight_seconds(TRUE)] s against [A.flight_endurance()] s)")
	A.flight_state = AIRCRAFT_LOW
	var/list/rolls = kit.takeoff_rolls()
	aircraft_check(rolls[1] == A.takeoff_distance(TRUE) && rolls[2] == A.takeoff_distance(FALSE), "her sheet gives her takeoff roll on a runway and on open ground ([rolls[1]] and [rolls[2]] against [A.takeoff_distance(TRUE)] and [A.takeoff_distance(FALSE)])")
	var/list/told = kit.figure_lines()
	aircraft_check(findtext(jointext(told, " "), "Flight time: [vehicle_figure_time(endurance)] low"), "and says so in her summary ([jointext(told, " ")])")
	var/datum/design_report/kit_report = kit.check_design()
	aircraft_check(findtext(jointext(kit_report.texts(DESIGN_NOTE), " "), "about [vehicle_figure_time(endurance)] in low flight"), "and her checks note the flight time")
	qdel(kit_report)
	kit.set_engine("gasoline", 6000)
	// At real-world economy even a thirsty engine stays up for hours.
	aircraft_check(!sheet_flight_warning(kit) && kit.flight_seconds(FALSE) > 3600, "a thirsty 6000 cc engine on the small tank still flies for hours ([kit.flight_seconds(FALSE)] s)")
	qdel(kit)
	// The warning comes once, with time left to land.
	A.low_fuel_warned = FALSE
	A.low_fuel_watch()
	aircraft_check(!A.low_fuel_warned, "no low fuel warning on a full tank")
	var/keep = (A.flight_burn_per_second() + aircraft_running_burn(E.fuelefficiency)) * 15
	K.reagents.remove_reagent("gasoline", K.reagents.get_reagent_amount("gasoline") - keep)
	A.low_fuel_watch()
	aircraft_check(A.low_fuel_warned && A.flight_endurance() > 0 && A.flight_endurance() <= 20, "with fifteen seconds of fuel left the pilot is warned ([A.flight_endurance()] s left)")
	// A hangar plane's aero engine is no thriftier than before.
	var/obj/structure/vehicleparts/axis/aircraft/plain = new(locate(1, 1, 1))
	var/obj/structure/engine/internal/gasoline/efficient/E2 = new(locate(1, 1, 1))
	aircraft_check(plain.flight_fuel_efficiency(E2) == E2.fuelefficiency, "a hangar-built aircraft keeps its engine's own figure")
	qdel(E2)
	qdel(plain)
	E.on = FALSE
	E.run_generation++
	A.flight_state = AIRCRAFT_GROUND
	qdel(pilot)
	qdel(notetaker)
	for (var/atom/movable/part in A.components.Copy())
		if (part != A)
			qdel(part)
	qdel(A)
	aircraft_clear_patch(11, 7, 20, 16)

/proc/sheet_flight_warning(datum/vehicle_draught/D)
	var/datum/design_report/R = D.check_design()
	. = findtext(jointext(R.texts(DESIGN_WARNING), " "), "barely time to circle and land") ? TRUE : FALSE
	qdel(R)
