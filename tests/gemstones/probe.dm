// Native checks for the shared pendant slot on necklaces.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/pendant_probe/New()
	return
var/vr_failures = 0
var/vr_checks_run = 0
var/vr_runtime_error = FALSE
/proc/vr_check(condition, label)
	vr_checks_run++
	if (!condition)
		vr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vr_runtime_error = TRUE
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
		map = new /obj/map_metadata/pendant_probe
		Master.start_timer_loop()
		pendant_checks()
	catch(var/exception/e)
		vr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = vr_checks_run, "failures" = vr_failures, "runtime_error" = vr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/mob/living/human/pendant_probe/ssd_check()
	return FALSE

// Speed up only the test puddle's clock; both callbacks are production code.
/obj/effect/flooding/fast_evaporation/evaporation_delay()
	return 60

/proc/pendant_checks()
	var/turf/T = locate(8, 8, 1)
	var/mob/living/human/pendant_probe/user = new(locate(8, 7, 1))
	var/mob/living/human/pendant_probe/other = new(locate(7, 8, 1))
	var/obj/item/clothing/accessory/necklace/locket = new(T)
	var/obj/item/canvas/miniature/M = new(get_turf(user))
	M.finished = TRUE
	user.hand = 0
	user.put_in_active_hand(M)
	locket.attackby(M, user)
	vr_check(locket.held_miniature() == M && M.loc == locket, "a finished miniature occupies the necklace's pendant slot")
	var/obj/item/stack/gemstone/garnet/G = new(get_turf(user), 3)
	var/obj/item/weapon/chisel/metal/C = new(get_turf(user))
	user.put_in_active_hand(G)
	user.put_in_inactive_hand(C)
	vr_check(user.get_active_hand() == G && user.get_inactive_hand() == C, "the jeweler holds a cut gem and chisel")
	locket.attackby(G, user)
	vr_check(!locket.set_gem && locket.held_miniature() == M && G.amount == 3, "a filled locket refuses a gemstone without spending it")
	var/obj/item/clothing/accessory/necklace/plain = new(T)
	plain.attackby(G, user)
	var/amount_after_setting = 2 - (locket.set_gem ? 1 : 0)
	vr_check(plain.set_gem == G.singular_name && G.amount == amount_after_setting, "an empty necklace still takes one gemstone")
	var/obj/item/canvas/miniature/second = new(get_turf(other))
	second.finished = TRUE
	other.put_in_active_hand(second)
	plain.attackby(second, other)
	vr_check(second.loc == other && !plain.held_miniature(), "a set gemstone also prevents adding a miniature")
	var/obj/item/clothing/accessory/necklace/contested = new(T)
	var/before = G.amount
	spawn(4)
		contested.attackby(second, other)
	contested.attackby(G, user)
	vr_check(contested.held_miniature() == second && !contested.set_gem && G.amount == before, "a miniature added while the jeweler works cancels the gemstone setting")
