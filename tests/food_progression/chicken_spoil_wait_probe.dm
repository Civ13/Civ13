// Real preparation waits with spoilage occurring before completion.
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

/obj/map_metadata/chicken_spoil_probe/New()
	map = src

/mob/living/human/chicken_spoil_probe/New()
	icon_update = FALSE

var/chicken_spoil_failures = 0
var/chicken_spoil_runtime = FALSE

/proc/chicken_spoil_check(ok, label)
	if (!ok)
		chicken_spoil_failures++
	world.log << "[ok ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	chicken_spoil_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		makeDatumRefLists()
		initialize_chemical_reactions()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.dir_set_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		new /obj/map_metadata/chicken_spoil_probe
		chicken_spoil_checks()
	catch(var/exception/e)
		chicken_spoil_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = chicken_spoil_failures, "runtime_error" = chicken_spoil_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/chicken_parts_on(turf/site)
	. = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/chicken/C in site)
		.++

/proc/chicken_spoil_checks()
	var/turf/site = locate(4, 4, 1)
	var/turf/control = locate(3, 3, 1)
	var/mob/living/human/chicken_spoil_probe/H = new(locate(4, 3, 1))
	H.hand = TRUE
	var/obj/item/weapon/hammer/hammer = new(H)
	H.l_hand = hammer
	var/obj/item/weapon/reagent_containers/food/snacks/chicken/breast/B = new(site)
	spawn(1)
		chicken_spoil_check(!H.may_do_after, "breast spoilage happens during the actual hammering wait")
		B.rot()
	B.attackby(hammer, H)
	chicken_spoil_check(B.rotten && B.name == "rotten chicken breast" && B.icon_state == B.rotten_icon_state, "spoiled breast keeps its rotten name and sprite")
	var/obj/item/weapon/reagent_containers/food/snacks/chicken/breast/fresh = new(control)
	fresh.attackby(hammer, H)
	chicken_spoil_check(!fresh.rotten && fresh.name == "flattened chicken breast" && fresh.icon_state == "chicken_breast_flat", "a fresh breast still flattens normally")
	qdel(B)
	qdel(fresh)

	var/obj/item/weapon/material/kitchen/utensil/knife/meat/K = new(H)
	H.l_hand = K
	var/obj/item/weapon/chicken_carcass/P = new(site)
	spawn(1)
		chicken_spoil_check(!H.may_do_after, "carcass spoilage happens during the actual cutting wait")
		// Advance the carcass's ordinary five-minute rot transition in this fixture.
		P.name = "rotten [P.name]"
		P.icon_state = "rotten_[P.icon_state]"
		P.rotten = TRUE
	P.attackby(K, H)
	chicken_spoil_check(!QDELETED(P) && P.rotten && !chicken_parts_on(site), "a newly rotten carcass is left alone instead of yielding fresh parts")
	var/obj/item/weapon/chicken_carcass/fresh_carcass = new(control)
	fresh_carcass.attackby(K, H)
	chicken_spoil_check(QDELETED(fresh_carcass) && chicken_parts_on(control) == 3, "a fresh carcass still yields three parts")
