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
