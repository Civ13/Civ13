// Native trap probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME. It drives code/modules/1713/stone_age_traps.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/trap_probe/New()
	map = src
/mob/living/human/trap_probe/New()
	icon_update = FALSE
	return
var/trap_failures = 0
var/trap_runtime_error = FALSE
/proc/trap_check(condition, label)
	if (!condition)
		trap_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	trap_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/structure/stone_age_trap/snare/always/catch_chance()
	return 100
/obj/structure/stone_age_trap/snare/never/catch_chance()
	return 0

/obj/structure/stone_age_trap/weir/clock_probe
	var/test_minutes = 1000
	var/test_catch_seed

/obj/structure/stone_age_trap/weir/clock_probe/settle(now = trap_now_minutes())
	if (test_minutes - trap_minutes(last_roll) >= roll_interval)
		rand_seed(test_catch_seed)
	return ..(test_minutes)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/trap_probe
		season = "SUMMER"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		for (var/turf/T in block(locate(20, 1, 1), locate(22, 5, 1)))
			T.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
		locate(23, 1, 1):ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
		locate(24, 1, 1):ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
		trap_ground_checks()
		trap_snare_checks()
		trap_snare_unattended_checks()
		trap_weir_checks()
		trap_weir_takeup_checks(FALSE)
		trap_weir_takeup_checks(TRUE)
		trap_pit_checks()
	catch(var/exception/e)
		trap_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = trap_failures, "runtime_error" = trap_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/trap_ground_checks()
	trap_check(trap_ground_ok(locate(3, 3, 1)), "grass outdoors takes a snare")
	trap_check(!trap_ground_ok(locate(20, 1, 1)), "water does not take a snare")
	trap_check(weir_water_ok(locate(20, 1, 1)), "shallow fresh water takes a weir")
	trap_check(!weir_water_ok(locate(23, 1, 1)), "deep water refuses a weir")
	trap_check(!weir_water_ok(locate(24, 1, 1)), "salt water refuses a weir")
	trap_check(!weir_water_ok(locate(3, 3, 1)), "grass refuses a weir")
	trap_check(trap_minutes(trap_minutes_text(13900123)) == 13900123, "minutes survive as text")

/proc/trap_snare_checks()
	var/now = trap_now_minutes()
	var/obj/structure/stone_age_trap/snare/always/S = new(locate(5, 5, 1))
	S.arm()
	trap_check(S.icon_state == "snare_set" && S.armed, "a set snare shows set")
	trap_check(S.settle(now) == 0 && !S.catch_type, "no rolls before ten minutes")
	S.last_roll = trap_minutes_text(now - 25)
	trap_check(S.settle(now) == 2 && S.catch_type && !S.armed, "two intervals roll and catch")
	trap_check(S.icon_state == "snare_sprung", "a caught snare shows sprung")
	trap_check(trap_minutes(S.caught_at) == now - 15, "caught at the first roll")
	trap_check(trap_minutes(S.last_roll) == now - 5, "the remainder carries over")
	var/mob/living/human/trap_probe/H = new(locate(5, 6, 1))
	trap_check(S.take_catch(H), "a fresh catch is taken")
	var/mob/living/simple_animal/A = locate() in locate(5, 5, 1)
	trap_check(A && A.stat == DEAD, "the catch is a dead animal")
	S.arm()
	S.last_roll = trap_minutes_text(now - 2000)
	S.settle(now)
	trap_check(S.catch_type && !S.take_catch(H), "a day-old catch is lost to scavengers")
	var/obj/structure/stone_age_trap/snare/never/N = new(locate(7, 5, 1))
	N.arm()
	N.last_roll = trap_minutes_text(now - 100000)
	trap_check(N.settle(now) == TRAP_MAX_ROLLS && N.armed && !N.catch_type, "rolls are capped and a miss stays set")
	trap_check(trap_minutes(N.last_roll) == now - 100000 + round(100000 / TRAP_SNARE_INTERVAL) * TRAP_SNARE_INTERVAL, "capped rolls still advance the clock")
	N.last_roll = trap_minutes_text(now + 500)
	trap_check(N.settle(now) == 0 && trap_minutes(N.last_roll) == now, "a clock from the future resets")
	var/obj/structure/stone_age_trap/snare/plain = new(locate(9, 9, 1))
	trap_check(plain.catch_chance() == TRAP_BASE_CHANCE, "base chance with no animals")
	season = "WINTER"
	trap_check(plain.catch_chance() == TRAP_BASE_CHANCE / 2, "winter halves the chance")
	season = "SUMMER"

/proc/trap_probe_fire_timers()
	var/deadline = world.time + 5 * world.tick_lag
	while (world.time < deadline)
		sleep(world.tick_lag)
		SStimer.state = SS_RUNNING
		SStimer.fire()

/proc/trap_snare_unattended_checks()
	var/turf/site = locate(12, 5, 1)
	var/obj/structure/stone_age_trap/snare/always/S = new(site)
	S.arm()
	var/timer_id = ("snare_catch_timer" in S.vars) ? S.vars["snare_catch_timer"] : null
	var/datum/timedevent/T = timer_id ? SStimer.timer_id_dict[timer_id] : null
	trap_check(S.icon_state == "snare_set" && S.armed && !S.catch_type && T, "an armed empty snare schedules its next roll")
	// Move the armed snare's existing callback and roll time to the next tick.
	// Only the passage of time and chance are adapted, with no trap interaction.
	var/now = trap_now_minutes()
	S.last_roll = trap_minutes_text(now - TRAP_SNARE_INTERVAL)
	if (T)
		T.bucketEject()
		T.timeToRun = world.time + world.tick_lag
		T.bucketJoin()
	trap_probe_fire_timers()
	trap_check(S.catch_type && !S.armed && S.icon_state == "snare_sprung" && !S.vars["snare_catch_timer"], "the scheduled catch springs the snare without a player click")
	var/mob/living/human/trap_probe/H = new(locate(12, 6, 1))
	if (S.catch_type)
		S.attack_hand(H)
		trap_check(!S.catch_type && !S.caught_at && !S.armed && S.icon_state == "snare_sprung", "taking the catch clears it and leaves the snare sprung")
		S.arm()
		trap_check(S.armed && S.icon_state == "snare_set" && S.vars["snare_catch_timer"], "resetting restores the set icon and next roll")
		trap_check(S.persistence_runtime_var("snare_catch_timer") && !("snare_catch_timer" in S.get_saved_vars()), "the live timer is excluded from saves")

	var/obj/structure/stone_age_trap/snare/always/loaded = new(locate(13, 5, 1))
	loaded.armed = TRUE
	loaded.last_roll = trap_minutes_text(now - TRAP_SNARE_INTERVAL)
	loaded.after_load()
	trap_probe_fire_timers()
	trap_check(loaded.catch_type && !loaded.armed && loaded.icon_state == "snare_sprung", "an overdue loaded snare catches and shows sprung without interaction")
	if (loaded.catch_type)
		loaded.icon_state = "snare_set"
		loaded.after_load()
		trap_check(loaded.icon_state == "snare_sprung" && !loaded.vars["snare_catch_timer"], "loading a caught snare rebuilds the icon without starting a timer")
	var/reset_timer_id = ("snare_catch_timer" in S.vars) ? S.vars["snare_catch_timer"] : null
	qdel(S)
	if (reset_timer_id)
		trap_check(!SStimer.timer_id_dict[reset_timer_id], "taking up a snare cancels its scheduled roll")
	qdel(loaded)

/proc/trap_weir_checks()
	var/now = trap_now_minutes()
	var/obj/structure/stone_age_trap/weir/W = new(locate(21, 2, 1))
	W.arm()
	trap_check(W.icon_state == "fish_weir", "an empty weir")
	W.last_roll = trap_minutes_text(now - 100000)
	W.settle(now)
	trap_check(W.fish == WEIR_CAP && W.icon_state == "fish_weir_full", "a long-left weir fills to its cap")
	var/mob/living/human/trap_probe/H = new(locate(21, 3, 1))
	W.attack_hand(H)
	var/count = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/rawfish/F in locate(21, 3, 1))
		count++
	trap_check(count == WEIR_CAP && W.fish == 0 && W.icon_state == "fish_weir", "the fish are scooped out")
	// The weir's fish are the river's: they come out of the fishing ground it stands in.
	var/datum/fishing_ground/G = fishing_ground_at(locate(21, 2, 1), FALSE)
	trap_check(G && G.stock == G.capacity - WEIR_CAP, "the weir's fish came out of the fishing ground")
	G.take(G.available())
	W.last_roll = trap_minutes_text(now - 100000)
	W.settle(now)
	trap_check(W.fish == 0 && W.icon_state == "fish_weir", "a weir in a fished-out stretch stays empty")
	G.stock = 1
	W.last_roll = trap_minutes_text(now - 100000)
	W.settle(now)
	trap_check(W.fish == 1 && G.available() == 0, "and takes no more than the stretch has left")
	W.fish = 0
	W.update_icon()
	var/obj/structure/stone_age_trap/weir/D = new(locate(5, 20, 1))
	D.arm()
	D.last_roll = trap_minutes_text(now - 100000)
	D.settle(now)
	trap_check(D.fish == 0, "a weir on dry land catches nothing")

/proc/trap_weir_takeup_checks(examine_during_wait)
	var/site_x = examine_during_wait ? 20 : 21
	var/turf/site = locate(site_x, 4, 1)
	var/mob/living/human/trap_probe/user = new(locate(site_x, 5, 1))
	var/mob/living/human/trap_probe/watcher
	if (examine_during_wait)
		watcher = new(locate(19, 4, 1))
	var/obj/structure/stone_age_trap/weir/clock_probe/W = new(site)
	var/datum/fishing_ground/ground = fishing_ground_at(site, TRUE)
	ground.stock = 1
	W.arm()
	W.last_roll = trap_minutes_text(W.test_minutes)
	for (var/seed in 1 to 100)
		rand_seed(seed)
		if (prob(WEIR_CHANCE))
			W.test_catch_seed = seed
			break
	trap_check(W.test_catch_seed && W.fish == 0 && W.icon_state == "fish_weir", "an empty stocked weir starts before its next roll")
	if (!W.test_catch_seed)
		return
	spawn(10)
		trap_check(!user.may_do_after, "the catch interval advances during the real pickup wait")
		W.test_minutes += W.roll_interval
		if (watcher)
			W.examine(watcher)
			trap_check(ground.stock == 0 && W.fish == 1, "a second player's examination settles an actual catch during the wait")
	W.attack_hand(user)
	var/scenario = watcher ? "after another player checks it" : "without any other player interaction"
	trap_check(!QDELETED(W) && W.loc == site && !(locate(/obj/item/weapon/trap_kit/weir) in user), "pickup keeps the weir in place [scenario]")
	trap_check(ground.stock == 0 && W.fish == 1 && W.icon_state == "fish_weir_full", "the last fish is accounted for and visible in the retained weir")
	if (QDELETED(W))
		return
	W.attack_hand(user)
	trap_check(!W.fish && W.icon_state == "fish_weir" && (locate(/obj/item/weapon/reagent_containers/food/snacks/rawfish) in user.loc), "the next click scoops the retained catch")
	W.attack_hand(user)
	trap_check(QDELETED(W) && (locate(/obj/item/weapon/trap_kit/weir) in user), "an empty weir still returns its stakes after the wait")

/proc/trap_pit_checks()
	var/mob/living/human/trap_probe/digger = new(locate(14, 14, 1))
	digger.civilization = "Hunters"
	digger.real_name = "Digger"
	var/obj/structure/stone_age_trap/pit/P = new(locate(15, 15, 1))
	P.dug_by(digger)
	P.covered = TRUE
	P.update_icon()
	trap_check(P.icon_state == "pit_covered" && P.name == "branches", "a covered pit looks like branches")
	trap_check(P.tribe == "Hunters" && P.knows_pit(digger), "the digger knows the pit")
	var/mob/living/human/trap_probe/friend = new(locate(16, 16, 1))
	friend.civilization = "Hunters"
	var/mob/living/human/trap_probe/stranger = new(locate(16, 16, 1))
	stranger.civilization = "Others"
	trap_check(P.knows_pit(friend) && !P.knows_pit(stranger), "the tribe knows, strangers don't")
	friend.loc = P.loc
	P.Crossed(friend)
	trap_check(P.covered && !P.buckled_mob, "a tribe member walks over safely")
	var/mob/living/simple_animal/rabbit/R = new(locate(15, 15, 1))
	P.Crossed(R)
	trap_check(P.covered && !P.buckled_mob, "a rabbit is too small to fall in")
	var/mob/living/simple_animal/deer/D = new(locate(15, 15, 1))
	D.mob_size = MOB_LARGE
	var/before = D.health
	P.Crossed(D)
	trap_check(!P.covered && P.buckled_mob == D && D.buckled == P, "a deer falls in and is held")
	trap_check(D.health == before - PIT_FALL_DAMAGE, "the fall hurts")
	trap_check(P.icon_state == "pit_open", "the pit is left open")
	trap_check(P.persistence_runtime_var("buckled_mob"), "the hold is not saved")
	P.release_animal(D)
	trap_check(!P.buckled_mob && !D.buckled && D.loc != P.loc, "the deer scrambles out")
	P.staked = TRUE
	P.covered = TRUE
	P.update_icon()
	var/mob/living/simple_animal/deer/D2 = new(locate(15, 15, 1))
	D2.mob_size = MOB_LARGE
	before = D2.health
	P.Crossed(D2)
	trap_check(D2.health == before - PIT_FALL_DAMAGE - PIT_STAKE_DAMAGE || D2.stat == DEAD, "stakes wound")
	P.after_load()
	trap_check(!P.buckled_mob, "a load frees anyone held")
