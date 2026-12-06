// Check that shearing does not make a juvenile sheep look like an adult.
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

/obj/map_metadata/lamb_fleece_probe/New()
	map = src

var/lamb_fleece_probe_checks = 0
var/lamb_fleece_probe_failures = 0
var/lamb_fleece_probe_runtime_error = FALSE

/proc/lamb_fleece_probe_check(condition, label)
	lamb_fleece_probe_checks++
	if (!condition)
		lamb_fleece_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	lamb_fleece_probe_runtime_error = TRUE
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
		new /obj/map_metadata/lamb_fleece_probe
		lamb_fleece_probe_run(/mob/living/simple_animal/sheep, "sheep_ram", 3)
		lamb_fleece_probe_run(/mob/living/simple_animal/sheep/female, "sheep_ewe", 5)
	catch(var/exception/e)
		lamb_fleece_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = lamb_fleece_probe_checks, "failures" = lamb_fleece_probe_failures, "runtime_error" = lamb_fleece_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/lamb_fleece_probe_run(sheep_type, adult_state, x)
	var/turf/site = locate(x, 4, 1)
	var/mob/living/simple_animal/sheep/lamb = new sheep_type(site)
	lamb.lamb = TRUE
	sleep(3)
	var/mob/living/human/shearer = new(get_step(site, SOUTH))
	shearer.canmove = TRUE
	shearer.stat = CONSCIOUS
	shearer.hand = 0
	var/obj/item/weapon/shears/shears = new
	lamb_fleece_probe_check(shearer.put_in_r_hand(shears), "the shearer holds shears")
	lamb_fleece_probe_check(lamb.icon_state == "sheep_lamb", "juvenile starts with the lamb sprite")
	lamb.attackby(shears, shearer)
	var/obj/item/stack/material/wool/wool = locate() in site
	lamb_fleece_probe_check(lamb.lamb && lamb.sheared && wool?.amount >= 1, "shearing still yields wool and marks the lamb shorn")
	lamb_fleece_probe_check(lamb.icon_state == "sheep_lamb" && lamb.icon_dead == "sheep_lamb_dead", "shorn juvenile retains lamb appearance")
	// Model the stale display saved by the previous code, then use the real restore hook.
	lamb.icon_state = "[adult_state]_sheared"
	lamb.after_load()
	lamb_fleece_probe_check(lamb.sheared && lamb.icon_state == "sheep_lamb", "restore repairs a shorn lamb displaying the old adult sprite")
	lamb.lamb = FALSE
	lamb.update_icons()
	lamb_fleece_probe_check(lamb.sheared && lamb.icon_state == "[adult_state]_sheared", "the adult still looks shorn until wool regrows")
	lamb.finish_wool_regrowth()
	lamb_fleece_probe_check(!lamb.sheared && lamb.icon_state == adult_state, "regrowth restores the woolly adult sprite")
