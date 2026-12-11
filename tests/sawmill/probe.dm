// Sawmill yields, Examine text and stack limits through the normal player action.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/sawmill/probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 16
	maxy = 16
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/mill_probe/New()
	return
/mob/living/human/mill_probe/New()
	return
/mob/living/human/mill_probe/update_icons()
	return
var/mill_failures = 0
var/mill_runtime_error = FALSE
/proc/mill_check(condition, label)
	if (!condition)
		mill_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mill_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		mill_check(!world.port && !world.OpenPort(0), "offline sawmill fixture rejects connections")
		GLOB.all_observable_events = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.global_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		config = new
		config.webhook_can_fire = FALSE
		populate_material_list()
		build_research_tree()
		map = new /obj/map_metadata/mill_probe
		map.ordinal_age = 8
		mill_manual_feedback()
		mill_bulk_checks()
	catch (var/exception/e)
		mill_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mill_failures, "runtime_error" = mill_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mill_probe_power(obj/O, x, y)
	var/obj/structure/cable/C = new(locate(x, y, 1))
	var/obj/structure/engine/E = new(locate(x, y, 1))
	E.on = TRUE
	E.maxpower = 50
	E.connections = list(C)
	C.connections = list(O, E)
	O.powersource = C
	return list(C, E)

/proc/mill_manual_feedback()
	var/obj/structure/sawmill/large/large_mill = new(locate(7, 9, 1))
	mill_check_yield(large_mill, 10)
	var/obj/structure/sawmill/powered/powered_mill = new(locate(11, 9, 1))
	mill_probe_power(powered_mill, 11, 10)
	mill_check_yield(powered_mill, 12)

/proc/mill_check_yield(obj/structure/sawmill/M, planks_per_log)
	var/turf/standing = get_step(M, SOUTH)
	var/mob/living/human/mill_probe/H = new(standing)
	H.civilization = "none"
	H.stat = CONSCIOUS
	// Collect Examine output without a connected client.
	var/datum/agent_character/transcript = new
	transcript.body = H
	agent_characters[H] = transcript
	M.examine(H, 1)
	agent_characters -= H
	var/list/examination = list()
	for (var/list/entry in transcript.messages)
		examination += entry["text"]
	var/description = jointext(examination, " ")
	var/obj/item/stack/material/wood/logs = new(H, 2, FALSE)
	H.hand = TRUE
	H.l_hand = logs
	mill_check(H.get_active_hand() == logs && crafting_recipe_allowed(H, "[M.type]"), "the worker holds two logs and knows [M.name]")
	M.attackby(logs, H)
	var/obj/item/stack/material/woodplank/output = H.get_active_hand()
	var/produced = istype(output) ? output.amount : 0
	mill_check(QDELETED(logs) && produced == 2 * planks_per_log, "[M.name] turns two logs into [2 * planks_per_log] planks through the normal action (got [produced])")
	mill_check(findtext(description, "[planks_per_log] planks per log"), "[M.name] advertises its actual yield in Examine ([description])")

/proc/mill_bulk_checks()
	var/obj/structure/sawmill/large/large_mill = new(locate(7, 5, 1))
	mill_check_bulk_yield(large_mill, 25, 10, 2, upper_floor = TRUE)
	var/obj/structure/sawmill/powered/powered_mill = new(locate(11, 5, 1))
	mill_probe_power(powered_mill, 11, 6)
	mill_check_bulk_yield(powered_mill, 50, 12, 3)

/proc/mill_check_bulk_yield(obj/structure/sawmill/mill, log_count, planks_per_log, expected_stacks, upper_floor = FALSE)
	var/turf/standing = get_step(mill, SOUTH)
	var/mob/living/human/mill_probe/worker = new(standing)
	worker.civilization = "none"
	worker.stat = CONSCIOUS
	worker.hand = TRUE
	if (upper_floor)
		var/obj/structure/loft/mill_floor = new(get_turf(mill))
		mill_floor.storey = 2
		mill_floor.hide_level = storey_hide_level(2)
		var/obj/structure/loft/standing_floor = new(standing)
		standing_floor.storey = mill_floor.storey
		standing_floor.hide_level = mill_floor.hide_level
		mill.storey_fitting_put(mill_floor.storey)
		worker.loft_floor = standing_floor
	var/obj/item/stack/material/wood/logs = new(standing, log_count, FALSE)
	mill_check(worker.put_in_l_hand(logs) && worker.get_active_hand() == logs && worker.Adjacent(mill) && crafting_recipe_allowed(worker, "[mill.type]"), "the worker holds [log_count] ordinary logs and knows [mill.name]")
	mill.attackby(logs, worker)
	var/obj/item/stack/material/woodplank/held = worker.get_active_hand()
	var/total = 0
	var/list/piles = list()
	if (istype(held))
		piles += held
	for (var/obj/item/stack/material/woodplank/pile in standing)
		piles += pile
	var/all_fit = TRUE
	for (var/obj/item/stack/material/woodplank/pile in piles)
		total += pile.amount
		if (pile.amount > pile.max_amount || !worker.Adjacent(pile))
			all_fit = FALSE
	mill_check(QDELETED(logs) && !mill.current_work && total == log_count * planks_per_log, "[mill.name] completes the bulk action and gives exactly [log_count * planks_per_log] planks")
	mill_check(piles.len == expected_stacks && all_fit && istype(held) && held.amount == held.max_amount, "[mill.name] leaves [expected_stacks] legal stacks in reach, with the first held (found [piles.len])")
