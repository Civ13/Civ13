// A closed pot cannot water a flower bed.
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

/obj/map_metadata/flower_water_probe/New()
	map = src

var/flower_water_probe_checks = 0
var/flower_water_probe_failures = 0
var/flower_water_probe_runtime_error = FALSE

/proc/flower_water_probe_check(condition, label)
	flower_water_probe_checks++
	if (!condition)
		flower_water_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	flower_water_probe_runtime_error = TRUE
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
		new /obj/map_metadata/flower_water_probe
		flower_water_probe_cases()
	catch(var/exception/e)
		flower_water_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = flower_water_probe_checks, "failures" = flower_water_probe_failures, "runtime_error" = flower_water_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)



/proc/flower_water_probe_cases()
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.hand = 0
	var/obj/structure/flower_bed/B = new(locate(3, 4, 1))
	B.flower = "rose"
	B.bloom = "pink"
	B.watered_at = world.realtime - 4 * 864000
	B.update_icon()
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(H.loc)
	P.reagents.add_reagent("water", 10)
	flower_water_probe_check(H.put_in_r_hand(P), "the gardener holds a pot with ten units of water")
	P.attack_self(H)
	flower_water_probe_check(!P.is_open_container() && !B.blooming(), "the pot is closed and the bed is wilted")
	B.attackby(P, H)
	flower_water_probe_check(P.reagents.get_reagent_amount("water") == 10 && !B.blooming(), "the closed pot neither spends water nor revives the bed")
	P.attack_self(H)
	B.attackby(P, H)
	flower_water_probe_check(P.reagents.get_reagent_amount("water") == 0 && B.blooming(), "opening the pot lets the gardener water the bed once")
