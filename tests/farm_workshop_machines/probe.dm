// Native probe for the sewing and threshing machines
// (code/modules/1713/farm_workshop_machines.dm). Full production sources with
// ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/farm_workshop_machines/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/void/caves
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/fwm_probe/New()
	return
var/fwm_failures = 0
var/fwm_runtime_error = FALSE
/proc/fwm_check(condition, label)
	if (!condition)
		fwm_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	fwm_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/fwm_probe
		Master.start_timer_loop()
		fwm_probe_run()
	catch(var/exception/e)
		fwm_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = fwm_failures, "runtime_error" = fwm_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// A timed tailoring step: how many deciseconds it took and whether it finished.
/proc/fwm_timed_step(obj/item/tailoring_project/P, mob/living/human/H, delay)
	var/start = world.time
	var/done = P.wait_for_tailoring(H, delay)
	return list(done, world.time - start)

/proc/fwm_probe_run()
	map.persistence = FALSE
	var/icon/sheet = 'icons/obj/farm_machines.dmi'
	for (var/state in list("sewing_machine", "sewing_machine_on", "threshing_machine", "threshing_machine_on"))
		fwm_check(state in icon_states(sheet), "icon state [state] exists")

	// Sewing: the same tailoring step by hand and at the machine.
	var/mob/living/human/H = new /mob/living/human(locate(5, 5, 1))
	sleep(2)
	var/obj/item/tailoring_project/P = new(H.loc)
	H.put_in_active_hand(P)
	fwm_check(!sewing_machine_near(H) && tailoring_machine_time(H, 60) == 60, "with no machine near, tailoring takes the hand time")
	var/list/hand = fwm_timed_step(P, H, 60)
	fwm_check(hand[1] && hand[2] >= 60, "a sewing step by hand takes its full time ([hand[2]])")
	var/obj/structure/workshop_machine/sewing_machine/M = new(locate(6, 5, 1))
	fwm_check(sewing_machine_near(H) == M && tailoring_machine_time(H, 60) == 19, "next to a sewing machine it takes a third of the time")
	H.may_do_after = TRUE
	var/list/machine = fwm_timed_step(P, H, 60)
	fwm_check(machine[1] && machine[2] < 30 && machine[2] < hand[2], "the same step at the machine finishes faster ([machine[2]] vs [hand[2]])")
	fwm_check(!M.busy && M.icon_state == "sewing_machine", "the machine stops when the work is done")
	M.anchored = FALSE
	fwm_check(!sewing_machine_near(H), "an unfastened machine does not help")
	M.anchored = TRUE
	M.busy = TRUE
	fwm_check(!sewing_machine_near(H), "a machine someone else is treadling does not help")
	M.busy = FALSE

	// Mending: a worn garment patched whole for one sheet of cloth.
	H.drop_from_inventory(P)
	var/obj/item/clothing/under/C = new /obj/item/clothing/under(H.loc)
	C.health = 4
	H.put_in_active_hand(C)
	H.may_do_after = TRUE
	fwm_check(!M.mend(H, C) && C.health == 4, "mending needs fabric in the other hand")
	var/obj/item/stack/material/cloth/S = new(H.loc, 3)
	H.put_in_inactive_hand(S)
	H.may_do_after = TRUE
	fwm_check(M.mend(H, C) && C.health == initial(C.health) && S.amount == 2, "a patch mends the garment whole for one sheet")

	// Threshing: undriven it refuses, belted to a steam engine it threshes.
	var/obj/structure/workshop_machine/hopper/threshing_machine/T = new(locate(15, 15, 1))
	for (var/i = 1 to 6)
		var/obj/item/weapon/reagent_containers/food/snacks/grown/wheat/W = new(locate(15, 14, 1))
		fwm_check(T.factory_insert(W) == 1, "a sheaf goes into the feeder ([i])")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/tomato = new(locate(15, 14, 1))
	fwm_check(!T.feed_kind(tomato), "it takes only grain")
	fwm_check(T.hopper_count() == 6 && T.thresher_undriven(), "six sheaves wait in an undriven machine")
	T.work_step()
	var/turf/out = get_turf(T)
	fwm_check(T.hopper_count() == 6 && !(locate(/obj/item/stack/farming/seeds/wheat) in out) && !T.working, "without a drive it threshes nothing")
	var/obj/structure/workshop_machine/mover/steam_engine/E = new(locate(16, 15, 1))
	E.fuel = 10
	fwm_check(!T.thresher_undriven(), "a stoked steam engine beside it drives it")
	T.next_step = 0
	T.work_step()
	var/obj/item/stack/farming/seeds/wheat/seeds = locate() in out
	var/obj/item/stack/material/straw/straw = locate() in out
	fwm_check(T.output_count(out) == 2, "the output lies in one pile of seed and one of straw")
	fwm_check(T.hopper_count() == 1 && seeds && seeds.amount == 10 && straw && straw.amount == 5, "one step threshes five sheaves into ten seed and five straw")
	fwm_check(T.working && T.icon_state == "threshing_machine_on" && T.next_step - world.time < 600, "it runs, and a step on steam is quicker than a minute")
	T.work_step()
	fwm_check(!T.hopper_count() && seeds.amount == 12 && straw.amount == 6, "the last sheaf is threshed into the same piles")
	fwm_check(!T.work_step(), "an empty feeder stops the machine")
