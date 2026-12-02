// Native probe for voluntary urination and bladder accidents.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/hygiene_work/urination_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 3
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/hygiene_probe/New()
	return
var/hw_failures = 0
var/hw_runtime_error = FALSE
/proc/hw_check(condition, label)
	if (!condition)
		hw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hw_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/hygiene_probe
		urination_checks()
	catch(var/exception/e)
		hw_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hw_failures, "runtime_error" = hw_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/mob/living/human/hw_tester/New()
	return

/mob/living/human/hw_tester/update_icons()
	return

/proc/urination_checks()
	// The actual emote can relieve a dressed character; a life-tick accident cannot.
	var/turf/ground = locate(6, 1, 1)
	var/mob/living/human/hw_tester/dressed = new(ground)
	dressed.stat = CONSCIOUS
	dressed.w_uniform = new /obj/item/clothing/under(dressed)
	dressed.hygiene = 150
	dressed.bladder = 150
	dressed.emote("pee")
	sleep(2)
	var/obj/effect/decal/cleanable/urine/stain = locate() in ground
	hw_check(stain && dressed.bladder < 150, "the pee emote relieves a clothed character onto the ground")
	hw_check(dressed.w_uniform.loc == dressed && !dressed.w_uniform.piss_overlay && dressed.hygiene == 150, "the emote neither removes nor soils the uniform")
	if (stain)
		qdel(stain)
	dressed.bladder = 550
	dressed.handle_excrement()
	hw_check(dressed.bladder < 550 && dressed.w_uniform.piss_overlay && dressed.hygiene == 125, "a bladder accident still wets clothing and costs hygiene")
	hw_check(!(locate(/obj/effect/decal/cleanable/urine) in ground), "a clothed accident does not move the stain to the ground")
