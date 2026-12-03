// Native probe: a salting container restored mid-batch restarts its completion (#6446).
// Also exercise salt accounting through the normal attackby interaction.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/salting_restore/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sr_probe/New()
	return
/mob/living/human/sr_probe/New()
	return
/mob/living/human/sr_probe/update_icons()
	return

var/sr_failures = 0
var/sr_runtime_error = FALSE
/proc/sr_check(condition, label)
	if (!condition)
		sr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		sr_check(!world.port, "fixture has no listening port")
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/sr_probe
		sr_checks()
		sr_salt_checks()
	catch(var/exception/e)
		sr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sr_failures, "runtime_error" = sr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/obj/structure/salting_container/sr_probe
	var/restarts = 0
/obj/structure/salting_container/sr_probe/salting()
	restarts++

/proc/sr_checks()
	var/obj/structure/salting_container/sr_probe/busy = new(locate(5, 5, 1))
	new /obj/item/weapon/pigleg(busy)
	busy.producttype = /obj/item/weapon/pigleg
	busy.saltamount = 30
	busy.salting = TRUE
	busy.after_load()
	sr_check(busy.restarts == 1, "a container saved mid-batch restarts its salting once on load ([busy.restarts])")
	var/obj/structure/salting_container/sr_probe/idle = new(locate(6, 5, 1))
	idle.after_load()
	sr_check(idle.restarts == 0, "an idle container does not start salting on load")

/proc/sr_salt_checks()
	var/turf/site = locate(8, 5, 1)
	var/turf/operator_site = get_step(site, SOUTH)
	var/obj/structure/salting_container/sr_probe/container = new(site)
	var/mob/living/human/sr_probe/operator = new(operator_site)
	operator.stat = CONSCIOUS
	var/obj/item/weapon/pigleg/ham = new(operator_site)
	sr_check(operator.put_in_active_hand(ham), "operator holds the ham")
	usr = operator
	container.attackby(ham, operator)
	usr = null
	sr_check(ham.loc == container, "normal loading puts the ham in the container")

	for (var/amount in list(5, 10, 10))
		var/obj/item/weapon/reagent_containers/food/condiment/saltpile/pile = new(operator_site, amount)
		sr_check(operator.put_in_active_hand(pile), "operator holds a [amount]-unit salt pile")
		usr = operator
		container.attackby(pile, operator)
		usr = null
		sr_check(QDELETED(pile), "a fully used salt pile is consumed")
	sr_check(container.saltamount == 25 && !container.salting && !container.restarts, "25 paid units are below the salting threshold")

	var/obj/item/weapon/reagent_containers/food/condiment/saltpile/last_pile = new(operator_site, 10)
	sr_check(operator.put_in_active_hand(last_pile), "operator holds the top-off pile")
	usr = operator
	container.attackby(last_pile, operator)
	usr = null
	sr_check(container.salting && container.restarts == 1 && container.saltamount == 30, "a top-off pays 30 units and starts one processing callback")
	sr_check(!QDELETED(last_pile) && last_pile.loc == operator && last_pile.reagents.get_reagent_amount("sodiumchloride") == 5, "the operator keeps the five units above the batch capacity")
