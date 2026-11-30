// Coal liquefaction plant (code/modules/1713/coal_liquefaction.dm). The
// fixture has no cable grid, so the plant's power is stood in for, and the
// batch proc is called directly instead of waiting on its timer.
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
/obj/map_metadata/coaloil_probe/New()
	return
/mob/living/human/coaloil_probe/New()
	return
var/coaloil_failures = 0
var/coaloil_runtime_error = FALSE
var/coaloil_power = TRUE
/proc/coaloil_check(condition, label)
	if (!condition)
		coaloil_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	coaloil_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"
/obj/structure/coal_liquefaction/coaloil_powered()
	return coaloil_power

/proc/coaloil_checks(mob/living/human/coaloil_probe/H, turf/T)
	var/obj/structure/coal_liquefaction/P = new(T)
	coaloil_check(!P.coaloil_start(null) && !P.on, "an empty plant will not start")

	var/obj/item/stack/ore/coal/C = new(T, 5)
	P.attackby(C, H)
	coaloil_check(P.coal == 5 && QDELETED(C), "coal tips into the hopper")
	var/obj/item/weapon/reagent_containers/glass/bucket/W = new(T)
	W.reagents.add_reagent("water", 30)
	P.attackby(W, H)
	coaloil_check(P.water == 30 && !W.reagents.total_volume, "water pours in")
	coaloil_check(!P.coaloil_start(null), "without a barrel it will not start")

	var/obj/item/weapon/reagent_containers/glass/barrel/dirty = new(T)
	dirty.reagents.add_reagent("water", 10)
	dirty.forceMove(P)
	coaloil_check(!P.coaloil_start(null), "a barrel holding something else is refused")
	dirty.forceMove(T)
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new(T)
	B.forceMove(P)

	coaloil_power = FALSE
	coaloil_check(!P.coaloil_start(null) && !P.on, "without power it will not start")
	coaloil_power = TRUE
	coaloil_check(P.coaloil_start(null) && P.on, "with coal, water, a barrel and power it starts")

	P.coaloil_batch()
	coaloil_check(P.coal == 3 && P.water == 20 && B.reagents.get_reagent_amount("petroleum") == 10 && P.on, "a batch turns two coal and ten water into ten petroleum")
	P.coaloil_batch()
	coaloil_check(P.coal == 1 && P.water == 10 && B.reagents.get_reagent_amount("petroleum") == 20 && !P.on, "it shuts down when the coal runs short")

	P.coal = 10
	P.on = FALSE
	P.coaloil_start(null)
	coaloil_power = FALSE
	P.coaloil_batch()
	coaloil_check(!P.on && P.coal == 10 && B.reagents.get_reagent_amount("petroleum") == 20, "a power failure shuts it down without a batch")
	coaloil_power = TRUE

	qdel(P)
	coaloil_check(B.loc == T, "taking the plant down leaves the barrel")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/coaloil_probe
		map.ordinal_age = 6
		populate_material_list()
		var/turf/T = locate(5, 5, 1)
		var/mob/living/human/coaloil_probe/H = new(locate(5, 6, 1))
		coaloil_check(!world.port, "fixture has no listening port")
		coaloil_checks(H, T)
	catch(var/exception/e)
		coaloil_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = coaloil_failures, "runtime_error" = coaloil_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
