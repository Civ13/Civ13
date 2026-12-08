// Check that the actual IV loading action leaves a container in place when it cannot leave the hand.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/load_iv_probe/New()
	return
var/iv_load_failures = 0
var/iv_load_checks = 0
var/iv_load_engine_fault = FALSE
/proc/iv_load_check(condition, label)
	iv_load_checks++
	if (!condition)
		iv_load_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	iv_load_engine_fault = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/load_iv_probe
		iv_load_cases()
	catch(var/exception/e)
		iv_load_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = iv_load_checks, "failures" = iv_load_failures, "runtime_error" = iv_load_engine_fault, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
/proc/iv_load_cases()
	var/obj/structure/iv_drip/rejected = new(locate(3, 4, 1))
	var/mob/living/human/operator = new(locate(3, 3, 1))
	operator.hand = 0
	var/obj/item/weapon/reagent_containers/glass/beaker/stuck = new
	iv_load_check(operator.put_in_r_hand(stuck), "the beaker starts in the active hand")
	stuck.nodrop = TRUE
	iv_load_check(!operator.drop_item() && stuck.loc == operator, "the hand cannot release this beaker")
	rejected.attackby(stuck, operator)
	iv_load_check(!rejected.beaker && stuck.loc == operator && operator.get_active_hand() == stuck, "a refused hand release leaves the IV empty and the original hand intact")

	var/obj/structure/iv_drip/working = new(locate(6, 4, 1))
	operator = new(locate(6, 3, 1))
	operator.hand = 0
	var/obj/item/weapon/reagent_containers/glass/beaker/normal = new
	iv_load_check(operator.put_in_r_hand(normal), "the normal beaker starts in the active hand")
	working.attackby(normal, operator)
	iv_load_check(working.beaker == normal && normal.loc == working && !operator.get_active_hand(), "a normal beaker installs and clears the hand")
	working.attack_hand(operator)
	iv_load_check(!working.beaker && normal.loc == get_turf(working), "removing the beaker keeps the normal unload behavior")
