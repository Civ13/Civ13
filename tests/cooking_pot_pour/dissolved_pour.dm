// Native probe for partial liquid fills via the cooking pot's attackby handler.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/pot_solute_probe/New()
	return
/mob/living/human/pot_solute_fixture/New()
	return
/mob/living/human/pot_solute_fixture/update_icons()
	return
var/pot_solute_failures = 0
var/pot_solute_runtime_error = FALSE
/proc/pot_solute_check(condition, label)
	if (!condition)
		pot_solute_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pot_solute_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/pot_solute_probe
		initialize_chemical_reactions()
		pot_solute_checks()
	catch(var/exception/e)
		pot_solute_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pot_solute_failures, "runtime_error" = pot_solute_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pot_solute_checks()
	pot_solute_check_pour(new /obj/structure/pot(locate(4, 5, 1)))
	pot_solute_check_pour(new /obj/structure/pot/field_kitchen(locate(7, 5, 1)))

/proc/pot_solute_check_pour(obj/structure/pot/pot)
	var/label = pot.name
	var/mob/living/human/pot_solute_fixture/cook = new(get_step(pot, SOUTH))
	var/obj/item/weapon/reagent_containers/glass/beaker/large/vessel = new(cook)
	cook.hand = TRUE
	cook.l_hand = vessel

	vessel.reagents.add_reagent("water", 70)
	pot.attackby(vessel, cook)
	pot_solute_check(pot.state == STATE_EMPTY && pot.fullness == 70 && !vessel.reagents.total_volume, "[label]: a first pour leaves the pot 70% full")

	// Put beer before ethanol so grouped ethanol removal would debit the beer.
	vessel.reagents.add_reagent("beer", 20, safety = TRUE)
	vessel.reagents.add_reagent("ethanol", 20, safety = TRUE)
	vessel.reagents.add_reagent("water", 60, safety = TRUE)
	vessel.reagents.add_reagent("sodiumchloride", 4, safety = TRUE)
	pot_solute_check(pot_solute_amount(vessel.reagents, "beer") == 20 && pot_solute_amount(vessel.reagents, "ethanol") == 20, "[label]: the vessel contains separate beer and ethanol entries")
	pot.attackby(vessel, cook)
	pot_solute_check(pot.state == STATE_WATER && pot.fullness == 100 && pot_solute_amount(vessel.reagents, "water") == 30, "[label]: the second pour takes only the water that fits")
	pot_solute_check(pot_solute_amount(pot.reagents, "beer") == 10 && pot_solute_amount(vessel.reagents, "beer") == 10, "[label]: beer is divided evenly")
	pot_solute_check(pot_solute_amount(pot.reagents, "ethanol") == 10 && pot_solute_amount(vessel.reagents, "ethanol") == 10, "[label]: pure ethanol is divided evenly")
	pot_solute_check(pot.salt_water && pot_solute_amount(pot.reagents, "sodiumchloride") == 2 && pot_solute_amount(vessel.reagents, "sodiumchloride") == 2, "[label]: salt follows the water and marks the pot")

/proc/pot_solute_amount(datum/reagents/holder, id)
	for (var/datum/reagent/entry in holder.reagent_list)
		if (entry.id == id)
			return entry.volume
	return 0
