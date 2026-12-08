// Run: python3 tests/ecology_spawning/run_linux.py . tests/sheep_lambs/boar_growth_probe.dm 800 (about five minutes of world time).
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

/proc/sl_checks()
	var/mob/living/simple_animal/boar_gilt/dam = new(locate(4, 4, 1))
	var/mob/living/simple_animal/boar_boar/male
	var/mob/living/simple_animal/boar_gilt/female
	for (var/birth in 1 to 50)
		dam.pregnant = TRUE
		dam.birthCountdown = 1
		dam.Life()
		for (var/mob/living/simple_animal/boar_boar/B in get_turf(dam))
			if (B.piglet)
				male = B
		for (var/mob/living/simple_animal/boar_gilt/G in get_turf(dam))
			if (G.piglet)
				female = G
		if (male && female)
			break
	sl_check(male && female, "the wild gilt gives birth to male and female piglets on normal Life ticks")
	if (!male || !female)
		return
	var/mob/living/simple_animal/pig_boar/domestic = new(locate(20, 4, 1))
	domestic.piglet = TRUE
	sleep(3)
	sl_check(male.mob_size == MOB_SMALL && male.icon_living == "boar_piglet", "the male wild piglet has its juvenile size and appearance")
	sl_check(female.mob_size == MOB_SMALL && female.icon_living == "boar_piglet", "the female wild piglet has its juvenile size and appearance")
	sl_check(domestic.mob_size == MOB_SMALL && domestic.icon_living == "pig_piglet", "the domestic male piglet has its juvenile size and appearance")
	// Offer each naturally born piglet an adult mate, away from its litter.
	male.forceMove(locate(24, 4, 1))
	female.forceMove(locate(14, 4, 1))
	var/mob/living/simple_animal/boar_gilt/adult_dam = new(locate(23, 4, 1))
	var/mob/living/simple_animal/boar_boar/adult_sire = new(locate(13, 4, 1))
	adult_dam.Life()
	female.Life()
	sl_check(!adult_dam.pregnant, "a newborn male wild boar cannot sire")
	sl_check(!female.pregnant, "a newborn female wild boar cannot conceive")
	// A pregnancy already present in a saved herd still advances normally.
	female.pregnant = TRUE
	female.birthCountdown = 5
	female.Life()
	sl_check(female.pregnant && female.birthCountdown == 4, "an existing juvenile pregnancy advances")
	// Reset both controls so adult eligibility is measured independently.
	adult_dam.pregnant = FALSE
	female.pregnant = FALSE
	var/mob/living/simple_animal/boar_boar/restored = new(locate(25, 4, 1))
	restored.piglet = TRUE
	restored.after_load()
	sl_check(restored.mob_size == MOB_SMALL, "restoring an old piglet rebuilds its juvenile appearance")
	var/deadline = world.time + 3005
	while (world.time < deadline)
		sleep(world.tick_lag)
		SStimer.state = SS_RUNNING
		SStimer.fire()
	sl_check(!restored.piglet && restored.icon_living == initial(restored.icon_living), "a restored male piglet grows into its adult form")
	sl_check(!male.piglet && male.mob_size == MOB_MEDIUM && male.icon_living == initial(male.icon_living) && male.meat_amount == initial(male.meat_amount), "the male wild boar matures")
	sl_check(!female.piglet && female.mob_size == MOB_MEDIUM, "the female wild boar matures")
	sl_check(!domestic.piglet && domestic.mob_size == MOB_MEDIUM, "the domestic male pig matures")
	adult_dam.Life()
	female.Life()
	sl_check(adult_dam.pregnant && !male.piglet && male.Adjacent(adult_dam), "the grown male wild boar can sire")
	sl_check(female.pregnant && !female.piglet && adult_sire.Adjacent(female), "the grown female wild boar can conceive")
