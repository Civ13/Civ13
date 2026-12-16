// Run: python3 tests/ecology_spawning/run_linux.py . tests/building_site/mixer_refund.dm 150
// Charge and dismantle a cement mixer through ordinary held-item clicks.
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

/obj/map_metadata/mixer_refund_probe/New()
	map = src

var/mixer_probe_checks = 0
var/mixer_probe_failures = 0
var/mixer_probe_runtime_error = FALSE

/proc/mixer_probe_check(condition, label)
	mixer_probe_checks++
	if (!condition)
		mixer_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	mixer_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/mixer_probe_units(turf/site, path)
	. = 0
	for (var/obj/item/stack/S in site)
		if (S.type == path && !QDELETED(S))
			. += S.amount

/proc/mixer_probe_actions()
	var/turf/site = locate(4, 4, 1)
	var/turf/next_to_mixer = locate(4, 3, 1)
	var/obj/structure/workshop_machine/cement_mixer/mixer = new(site)
	var/mob/living/human/worker = new(next_to_mixer)
	worker.hand = 0
	worker.a_intent = I_HELP
	usr = worker

	var/list/feed = list(/obj/item/stack/ore/quicklime = 8, /obj/item/stack/ore/glass = 7, /obj/item/stack/material/stone = 9)
	for (var/path in feed)
		var/obj/item/stack/charge = new path(null, feed[path], FALSE)
		mixer_probe_check(worker.put_in_r_hand(charge) && worker.Adjacent(mixer), "worker holds [charge] at the mixer")
		charge.resolve_attackby(mixer, worker)
	mixer_probe_check(mixer.lime == 8 && mixer.sand == 7 && mixer.stone == 9, "held stacks deliver the unused 8 lime, 7 sand and 9 stone")

	var/obj/item/stack/ore/quicklime/old_lime = new(site, 45, FALSE)
	new /obj/item/stack/ore/glass(site, 12, FALSE)
	var/obj/item/stack/material/stone/old_stone = new(site, 4, FALSE)
	var/obj/item/weapon/hammer/hammer = new
	mixer_probe_check(worker.put_in_r_hand(hammer), "worker holds the hammer")
	worker.a_intent = I_HARM
	spawn(3)
		worker.forceMove(locate(4, 2, 1))
	hammer.resolve_attackby(mixer, worker)
	mixer_probe_check(!QDELETED(mixer) && mixer.lime == 8 && mixer.sand == 7 && mixer.stone == 9 && old_lime.amount == 45, "walking away cancels dismantling without refunding the charge")

	worker.forceMove(next_to_mixer)
	hammer.resolve_attackby(mixer, worker)
	mixer_probe_check(QDELETED(mixer), "the held hammer dismantles the mixer after the wait")
	var/lime_on_ground = mixer_probe_units(site, /obj/item/stack/ore/quicklime)
	var/sand_on_ground = mixer_probe_units(site, /obj/item/stack/ore/glass)
	mixer_probe_check(lime_on_ground == 53 && old_lime.amount == 50, "lime fills the old pile and conserves overflow ([lime_on_ground] on the ground)")
	mixer_probe_check(sand_on_ground == 19, "all unused sand joins the old pile ([sand_on_ground] on the ground)")
	mixer_probe_check(old_stone.amount == 13 && mixer_probe_units(site, /obj/item/stack/material/stone) == 13 && !mixer_probe_units(site, /obj/item/stack/material/stone/quarried), "refunded stone joins the old stone pile")
	usr = null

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
		new /obj/map_metadata/mixer_refund_probe
		mixer_probe_actions()
	catch(var/exception/e)
		mixer_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = mixer_probe_checks, "failures" = mixer_probe_failures, "runtime_error" = mixer_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
