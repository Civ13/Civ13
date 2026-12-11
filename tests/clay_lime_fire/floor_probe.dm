// Full-game native probe for the production batch after a recipe has been selected.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/clay_lime_fire/floor_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/clay_floor_probe/New()
	return
/mob/living/human/clay_floor_probe/New()
	return
/mob/living/human/clay_floor_probe/update_icons()
	return
var/clay_floor_failures = 0
var/clay_floor_runtime_error = FALSE
/proc/clay_floor_check(condition, label)
	if (!condition)
		clay_floor_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	clay_floor_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		config = new
		config.webhook_can_fire = FALSE
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/clay_floor_probe
		map.ordinal_age = 8
		clay_wheel_floor_check(locate(3, 3, 1), 0)
		clay_wheel_floor_check(locate(3, 7, 1), 2)
		clay_bench_floor_check(locate(8, 3, 1), 0)
		clay_bench_floor_check(locate(8, 7, 1), 2)
		clay_bench_floor_check(locate(8, 10, 1), 2, TRUE)
		clay_bench_airship_check()
	catch (var/exception/e)
		clay_floor_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = clay_floor_failures, "runtime_error" = clay_floor_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/clay_probe_floor(turf/site, storey)
	var/obj/structure/loft/floor = new(site)
	floor.storey = storey
	floor.hide_level = storey_hide_level(storey)
	return floor

/proc/clay_probe_worker(obj/structure/workshop_machine/station, storey)
	var/turf/stand = get_step(station, SOUTH)
	var/mob/living/human/clay_floor_probe/worker = new(stand)
	worker.civilization = "none"
	worker.stat = CONSCIOUS
	var/turf/site = get_turf(station)
	clay_probe_floor(site, 2)
	var/obj/structure/loft/standing_floor = clay_probe_floor(stand, 2)
	if (storey)
		station.storey_fitting_put(storey)
		worker.loft_floor = standing_floor
	return worker

/proc/clay_probe_input(mob/living/human/worker, count)
	var/obj/item/stack/material/clay/clay = new(worker, count, FALSE)
	worker.hand = TRUE
	worker.l_hand = clay
	return clay

/proc/clay_wheel_floor_check(turf/site, storey)
	var/obj/structure/workshop_machine/potters_wheel/wheel = new(site)
	var/mob/living/human/worker = clay_probe_worker(wheel, storey)
	var/obj/item/stack/material/clay/clay = clay_probe_input(worker, 2)
	wheel.water_store = 20
	var/list/options = potters_wheel_choices(worker)
	var/label = "clay cup"
	clay_floor_check(options[label] == /obj/item/weapon/clay/claycup && within_reach(wheel, worker), "clay cup is a real reachable wheel option on floor [storey]")
	if (!options[label])
		return
	var/made = wheel.throw_wares(worker, clay, options[label], label)
	clay_floor_check(made == 2 && QDELETED(clay) && !wheel.water_store && !wheel.busy, "the wheel uses only two clay and 20 water for two cups on floor [storey]")
	var/cups_here = 0
	var/cups_elsewhere = 0
	for (var/obj/item/weapon/clay/claycup/cup in site)
		if (storey_same_actual_floor(wheel, cup) && within_reach(worker, cup))
			cups_here++
		else
			cups_elsewhere++
	clay_floor_check(cups_here == 2 && !cups_elsewhere, "the worker can reach both finished cups on floor [storey], found [cups_here] here and [cups_elsewhere] on another floor")

/proc/clay_bench_floor_check(turf/site, storey, nearly_full = FALSE)
	var/obj/structure/workshop_machine/brick_bench/bench = new(site)
	var/mob/living/human/worker = clay_probe_worker(bench, storey)
	var/obj/item/stack/material/clay/clay = clay_probe_input(worker, 4)
	var/obj/item/weapon/clay/advclaybricks/cement/ground = new(site)
	ground.amount = 2
	ground.loose_pile_update()
	var/obj/item/weapon/clay/advclaybricks/cement/upstairs = new(site)
	upstairs.loft_item_put_up(2)
	var/upstairs_before = nearly_full ? upstairs.loose_pile_max - 3 : 3
	upstairs.amount = upstairs_before
	upstairs.loose_pile_update()
	bench.water_store = 20
	bench.lime = 2
	var/list/options = brick_bench_choices(worker)
	var/label = "cement bricks"
	clay_floor_check(options[label] == /obj/item/weapon/clay/advclaybricks/cement && within_reach(bench, worker), "cement bricks are a real reachable bench option on floor [storey]")
	if (!options[label])
		return
	var/made = bench.mould_bricks(worker, clay, options[label], label)
	clay_floor_check(made == 1 && QDELETED(clay) && !bench.water_store && !bench.lime && !bench.busy, "one batch uses four clay, 20 water and two lime on floor [storey]")
	var/obj/item/weapon/clay/advclaybricks/cement/local_pile = storey ? upstairs : ground
	var/local_count = 0
	var/pile_count = 0
	for (var/obj/item/weapon/clay/advclaybricks/cement/pile in site)
		pile_count++
		if (within_reach(worker, pile))
			local_count += pile.amount
	var/local_before = storey ? upstairs_before : 2
	clay_floor_check(within_reach(worker, local_pile) && local_count == local_before + 8 && pile_count == (nearly_full ? 3 : 2), "all eight bricks remain reachable on floor [storey], including overflow into a new pile when needed (total [local_count])")
	clay_floor_check(storey ? ground.amount == 2 : upstairs.amount == upstairs_before, "the existing pile on the other floor is unchanged ([ground.amount] down, [upstairs.amount] up)")

/proc/clay_bench_airship_check()
	var/turf/site = locate(5, 10, 1)
	var/turf/stand = get_step(site, SOUTH)
	new /obj/covers/airship_deck(site)
	new /obj/covers/airship_deck(stand)
	var/obj/structure/airship_helm/helm = new(site)
	var/refusal = helm.commission("Kilnbird", NORTH)
	clay_floor_check(!refusal && helm.craft, "the two-tile airship commissions: [refusal]")
	if (refusal || !helm.craft)
		return
	var/obj/structure/workshop_machine/brick_bench/bench = new(site)
	var/mob/living/human/clay_floor_probe/worker = new(stand)
	worker.civilization = "none"
	worker.stat = CONSCIOUS
	helm.craft.sky_board_only(list(helm, bench, worker))
	var/obj/item/weapon/clay/advclaybricks/cement/ground = new(site)
	var/obj/item/stack/material/clay/clay = clay_probe_input(worker, 4)
	bench.water_store = 20
	bench.lime = 2
	clay_floor_check(aloft_aboard(bench) && within_reach(worker, bench) && !within_reach(worker, ground), "the worker and bench are aboard above a separate ground pile")
	var/made = bench.mould_bricks(worker, clay, /obj/item/weapon/clay/advclaybricks/cement, "cement bricks")
	var/aboard_count = 0
	for (var/obj/item/weapon/clay/advclaybricks/cement/pile in site)
		if (storey_same_actual_floor(pile, bench) && within_reach(worker, pile))
			aboard_count += pile.amount
	clay_floor_check(made == 1 && aboard_count == 8 && ground.amount == 1, "a paid batch puts eight bricks aboard and leaves one below (got [aboard_count] and [ground.amount])")
