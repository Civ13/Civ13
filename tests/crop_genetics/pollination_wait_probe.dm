// Pollination waits must keep both the flowering crop and the original pollen.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/crop_genetics/pollination_wait_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 14
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/pollination_wait_probe/New()
	map = src

var/pollination_wait_probe_checks = 0
var/pollination_wait_probe_failures = 0
var/pollination_wait_probe_runtime_error = FALSE

/proc/pollination_wait_probe_check(condition, label)
	pollination_wait_probe_checks++
	if (!condition)
		pollination_wait_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	pollination_wait_probe_runtime_error = TRUE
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
		new /obj/map_metadata/pollination_wait_probe
		pollination_wait_probe_cases()
	catch(var/exception/e)
		pollination_wait_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = pollination_wait_probe_checks, "failures" = pollination_wait_probe_failures, "runtime_error" = pollination_wait_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/obj/structure/farming/plant/potato/pollination_probe/New()
	return

/proc/pollination_wait_probe_cases()
	build_research_tree()
	map.persistence = FALSE
	var/mob/living/human/H = new(locate(3, 3, 1))
	H.civilization = "orchard-fixture"
	var/list/study = map.ensure_node_entry(H.civilization, "mendelian_genetics")
	study[RNODE_ENTRY_STATUS] = RNODE_DONE
	var/obj/structure/farming/plant/potato/pollination_probe/donor = new(locate(3, 4, 1))
	donor.stage = 3
	donor.strain_name = "Donor"
	var/obj/structure/farming/plant/potato/pollination_probe/recipient = new(locate(4, 3, 1))
	recipient.stage = 3
	recipient.strain_name = "Recipient"
	var/obj/item/pollinating_brush/B = new(get_turf(H))
	pollination_wait_probe_check(H.put_in_active_hand(B) && B.brush(donor, H) && length(B.pollen), "the grower collects pollen from a flowering crop")
	var/list/collected = B.pollen
	spawn(5)
		pollination_wait_probe_check(!H.may_do_after && recipient.crop_flowering(), "the flowers mature after the brushing action starts")
		recipient.stage = recipient.readyStageMin
	var/completed = B.brush(recipient, H)
	pollination_wait_probe_check(!completed && !recipient.pollen && B.pollen == collected, "a crop that ripens mid-action is unchanged and the brush keeps its pollen")
	// Reload the original pollen in the baseline as well so success is independent.
	if (!length(B.pollen))
		B.brush(donor, H)
	recipient.stage = 3
	recipient.pollen = null
	pollination_wait_probe_check(B.brush(recipient, H) && length(recipient.pollen) && !B.pollen, "the same pollen can still be applied to a crop that stays in flower")

	// The same brush can be cleaned and loaded without changing the held item.
	donor.stage = 3
	recipient.pollen = null
	var/obj/structure/farming/plant/wheat/pollination_probe/wheat = new(locate(2, 3, 1))
	wheat.stage = 3
	wheat.strain_name = "Wheat donor"
	pollination_wait_probe_check(B.brush(donor, H) && B.pollen[1] == "potato", "the grower reloads the brush with potato pollen")
	var/list/refill = list(null)
	spawn(5)
		B.attack_self(H)
		pollination_wait_probe_check(!H.may_do_after && B.brush(wheat, H) && B.pollen[1] == "wheat", "the grower cleans and refills the same brush while the action is pending")
		refill[1] = B.pollen
	completed = B.brush(recipient, H)
	pollination_wait_probe_check(!completed && !recipient.pollen && refill[1] && B.pollen == refill[1], "an older potato action cannot deposit or consume the new wheat pollen")

/obj/structure/farming/plant/wheat/pollination_probe/New()
	return
