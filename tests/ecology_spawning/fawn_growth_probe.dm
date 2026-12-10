// Run with the pinned BYOND: python3 tests/ecology_spawning/run_linux.py . tests/ecology_spawning/fawn_growth_probe.dm 600
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/fawn_probe/New()
	return
var/fawn_failures = 0
var/fawn_runtime_error = FALSE
/proc/fawn_check(condition, label)
	if (!condition)
		fawn_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fawn_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		map = new /obj/map_metadata/fawn_probe
		adult_deer_death_checks()
		fawn_checks()
	catch(var/exception/e)
		fawn_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fawn_failures, "runtime_error" = fawn_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/fawn_checks()
	var/list/calves = list()
	for (var/dam_type in list(/mob/living/simple_animal/deer/female, /mob/living/simple_animal/deer/elk/female, /mob/living/simple_animal/deer/reindeer/female, /mob/living/simple_animal/deer/dikdik/female))
		var/turf/birthplace = locate(3 + length(calves) * 5, 4, 1)
		var/mob/living/simple_animal/deer/dam = new dam_type(birthplace)
		dam.pregnant = TRUE
		dam.birthCountdown = 1
		dam.Life()
		var/mob/living/simple_animal/deer/newborn
		for (var/mob/living/simple_animal/deer/child in birthplace)
			if (child.babydeer && child != dam)
				newborn = child
				break
		fawn_check(newborn, "[dam.name] gives birth")
		if (newborn)
			calves += newborn
	sleep(3)
	for (var/mob/living/simple_animal/deer/child in calves)
		fawn_check(child.babydeer && child.meat_amount == 1 && child.mob_size == MOB_SMALL, "[child.type] has juvenile size and stored meat amount")
	sleep(3002)
	for (var/mob/living/simple_animal/deer/child in calves)
		var/expected_dead = istype(child, /mob/living/simple_animal/deer/dikdik) ? "dikdik_dead" : initial(child.icon_dead)
		fawn_check(!child.babydeer && child.icon_state == initial(child.icon_state) && child.icon_living == initial(child.icon_living) && child.icon_dead == expected_dead && child.mob_size == initial(child.mob_size), "[child.type] matures with its species' adult appearance and size")
		// Butchering calculates portions from size independently of meat_amount.
		var/expected_portions = istype(child, /mob/living/simple_animal/deer/dikdik) ? 3 : 5
		fawn_check(child.butcher_yield() == expected_portions, "[child.type] keeps its adult base butcher portion count")
		fawn_check(child.meat_amount == initial(child.meat_amount), "[child.type] restores its adult meat_amount")

/proc/adult_deer_death_checks()
	var/list/corpse_states = list(
		/mob/living/simple_animal/deer/dikdik/female = "dikdik_dead",
		/mob/living/simple_animal/deer/dikdik/male = "dikdik_dead",
		/mob/living/simple_animal/deer/reindeer/female = "reindeer_f_dead")
	for (var/deer_type in corpse_states)
		var/mob/living/simple_animal/deer/adult = new deer_type(locate(24, 4, 1))
		adult.death()
		adult.update_canmove()
		adult.update_icons()
		var/expected = corpse_states[deer_type]
		fawn_check(adult.stat == DEAD && adult.icon_state == expected && (expected in icon_states(adult.icon)), "[deer_type] corpse uses [expected] (got [adult.icon_state])")
		fawn_check(adult.icon_gib == expected, "[deer_type] uses its own species' gib state (got [adult.icon_gib])")
