// Native herd Life checks for adult and juvenile breeding pairs, including sheep (issue 6847).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/sheep_lambs/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 44
	maxy = 34
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/sheep_probe/New()
	return
var/sl_failures = 0
var/sl_runtime_error = FALSE
/proc/sl_check(condition, label)
	if (!condition)
		sl_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sl_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/sheep_probe
		sl_checks()
	catch(var/exception/e)
		sl_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sl_failures, "runtime_error" = sl_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/sl_pair(x, ewe_lamb, ram_lamb)
	var/mob/living/simple_animal/sheep/female/E = new(locate(x, 4, 1))
	var/mob/living/simple_animal/sheep/R = new(locate(x + 1, 4, 1))
	E.lamb = ewe_lamb
	R.lamb = ram_lamb
	E.stat = CONSCIOUS
	R.stat = CONSCIOUS
	E.pregnant = FALSE
	E.overpopulationCountdown = 0
	return E

/proc/sl_checks()
	var/mob/living/simple_animal/sheep/female/adult = sl_pair(2, FALSE, FALSE)
	adult.Life()
	sl_check(adult.pregnant, "an adult ewe beside an adult ram conceives")
	var/mob/living/simple_animal/sheep/female/young_ewe = sl_pair(10, TRUE, FALSE)
	young_ewe.Life()
	sl_check(!young_ewe.pregnant, "a ewe lamb does not conceive")
	var/mob/living/simple_animal/sheep/female/with_ram_lamb = sl_pair(18, FALSE, TRUE)
	with_ram_lamb.Life()
	sl_check(!with_ram_lamb.pregnant, "a ram lamb does not sire")
	var/y = 12
	for (var/list/herd in list(
		list("cattle", /mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/bull, "calf"),
		list("pigs", /mob/living/simple_animal/pig_gilt, /mob/living/simple_animal/pig_boar, "piglet"),
		list("goats", /mob/living/simple_animal/goat/female, /mob/living/simple_animal/goat, "lamb")))
		sl_herd_pair(3, y, herd, FALSE, FALSE)
		sl_herd_pair(15, y, herd, TRUE, FALSE)
		sl_herd_pair(27, y, herd, FALSE, TRUE)
		y += 10

/proc/sl_herd_pair(x, y, list/herd, young_dam, young_sire)
	var/dam_type = herd[2]
	var/sire_type = herd[3]
	var/mob/living/simple_animal/dam = new dam_type(locate(x, y, 1))
	var/mob/living/simple_animal/sire = new sire_type(locate(x + 1, y, 1))
	dam.vars[herd[4]] = young_dam
	sire.vars[herd[4]] = young_sire
	dam.Life()
	sl_check(!!dam.vars["pregnant"] == !(young_dam || young_sire), "[herd[1]]: [young_dam ? "young" : "adult"] dam beside [young_sire ? "young" : "adult"] sire")
	if (young_dam)
		// A pregnancy already present in a saved herd must keep progressing.
		dam.vars["pregnant"] = TRUE
		dam.vars["birthCountdown"] = 5
		dam.Life()
		sl_check(dam.vars["pregnant"] && dam.vars["birthCountdown"] == 4, "[herd[1]]: an existing pregnancy advances")
