// A sealing action needs its canner and a nonempty open can until completion.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/canner_wait_probe/New()
	map = src

var/canner_wait_probe_checks = 0
var/canner_wait_probe_failures = 0
var/canner_wait_probe_runtime_error = FALSE

/proc/canner_wait_probe_check(condition, label)
	canner_wait_probe_checks++
	if (!condition)
		canner_wait_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	canner_wait_probe_runtime_error = TRUE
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
		new /obj/map_metadata/canner_wait_probe
		canner_wait_probe_cases()
	catch(var/exception/e)
		canner_wait_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = canner_wait_probe_checks, "failures" = canner_wait_probe_failures, "runtime_error" = canner_wait_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/canner_wait_probe_pack(mob/living/human/H)
	var/obj/item/weapon/can/C = new(H.loc)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/F = new(H.loc)
	H.put_in_active_hand(F)
	C.attackby(F, H)
	canner_wait_probe_check(C.stored.len == 1 && F.loc == C && H.put_in_active_hand(C), "the cook holds an open can with a real packed serving")
	return C

/proc/canner_wait_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	var/obj/structure/canner/A = new(locate(3, 4, 1))
	var/obj/item/weapon/can/C = canner_wait_probe_pack(H)
	spawn(5)
		canner_wait_probe_check(A.icon_state == "canner_active", "the canner is removed after the sealing time begins")
		qdel(A)
	A.attackby(C, H)
	canner_wait_probe_check(QDELETED(A) && C.loc == H && C.open && !C.sealed && C.stored.len == 1, "a removed canner leaves the serving and open can with the cook")

	var/obj/structure/canner/B = new(locate(3, 4, 1))
	H.drop_from_inventory(C)
	var/obj/item/weapon/can/emptying = canner_wait_probe_pack(H)
	var/obj/item/weapon/reagent_containers/food/snacks/F = emptying.stored[1]
	spawn(5)
		F.expire_food()
	B.attackby(emptying, H)
	canner_wait_probe_check(emptying.loc == H && emptying.open && !emptying.sealed && !emptying.stored.len && B.icon_state == "canner", "a serving expiring during sealing leaves an empty reusable can and idle canner")

	H.drop_from_inventory(emptying)
	var/obj/item/weapon/can/good = canner_wait_probe_pack(H)
	B.attackby(good, H)
	canner_wait_probe_check(good.loc == H && !good.open && good.sealed && good.stored.len == 1 && B.icon_state == "canner", "an uninterrupted seal still preserves the intact serving")
