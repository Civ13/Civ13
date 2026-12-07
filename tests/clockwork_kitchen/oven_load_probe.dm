// Ordinary oven loading must complete a held-item transfer.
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

/obj/map_metadata/oven_load_probe/New()
	map = src

var/oven_load_probe_checks = 0
var/oven_load_probe_failures = 0
var/oven_load_probe_runtime_error = FALSE

/proc/oven_load_probe_check(condition, label)
	oven_load_probe_checks++
	if (!condition)
		oven_load_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	oven_load_probe_runtime_error = TRUE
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
		new /obj/map_metadata/oven_load_probe
		oven_load_probe_cases()
	catch(var/exception/e)
		oven_load_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = oven_load_probe_checks, "failures" = oven_load_probe_failures, "runtime_error" = oven_load_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/oven_load_probe_cases()
	var/turf/site = locate(3, 4, 1)
	var/obj/structure/oven/O = new(site)
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.hand = 0
	var/obj/item/weapon/reagent_containers/food/snacks/grown/apple/F = new(H.loc)
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(H.loc)
	oven_load_probe_check(H.put_in_r_hand(F) && H.put_in_l_hand(P), "the cook holds food and a pot")
	F.nodrop = TRUE
	P.nodrop = TRUE
	O.attackby(F, H)
	oven_load_probe_check(F.loc == H && H.r_hand == F && !(F in O.contents), "food that cannot be released stays in hand and out of the oven")
	O.attackby(P, H)
	oven_load_probe_check(P.loc == H && H.l_hand == P && !P.on_stove, "a pot that cannot be released stays in hand and off the stove")
	F.nodrop = FALSE
	P.nodrop = FALSE
	if (F.loc == H)
		O.attackby(F, H)
	if (P.loc == H)
		O.attackby(P, H)
	oven_load_probe_check(F.loc == O && !H.r_hand, "ordinary food still goes into the oven and clears the correct hand")
	oven_load_probe_check(P.loc == site && P.on_stove && !H.l_hand, "an ordinary pot still goes on top and clears its hand")
