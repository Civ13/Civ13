// Isolated native audit of feedback after hauling a longline from shore.
/world
	hub = ""
	hub_password = ""
	maxx = 48
	maxy = 48
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Error(exception/error)
	longline_probe_runtime_error = TRUE
	world.log << "runtime error [error] [error.file]:[error.line]"

/obj/map_metadata/longline_haul_audit/New()
	return

var/longline_probe_failures = 0
var/longline_probe_runtime_error = FALSE
var/list/longline_probe_results = list()

/proc/longline_probe_check(condition, label)
	if (!condition)
		longline_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/New()
	OpenPort("none")
	sleep(1)
	try
		longline_probe_check(!port && !OpenPort(0), "offline world keeps client admission closed")
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/longline_haul_audit
		Master.start_timer_loop()
		fish_shoal_clock = 0
		longline_probe_case(locate(6, 6, 1), TRUE)
		longline_probe_case(locate(38, 38, 1), FALSE)
	catch(var/exception/error)
		longline_probe_check(FALSE, "exception [error] [error.file]:[error.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = longline_probe_failures, "runtime_error" = longline_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build, "cases" = longline_probe_results)), "result.json")
	del(world)
	return

/proc/longline_probe_case(turf/shore, depleted)
	var/turf/sea = get_step(shore, EAST)
	sea.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	sea = get_step(shore, EAST)
	var/mob/living/human/player = new(shore)
	player.canmove = TRUE
	player.stat = CONSCIOUS
	player.a_intent = I_HELP
	player.stats = list("strength" = list(100, 100), "crafting" = list(100, 100))
	// Capture the exact chat the production action sends. No client or agent service runs.
	var/datum/agent_character/chat_capture = new
	agent_characters[player] = chat_capture
	var/label = depleted ? "depleted ground" : "stocked ground"
	longline_probe_check(!fish_shoal_at(sea), "[label]: no passing shoal can supply a catch")
	longline_probe_check(!longline_refusal(player, sea), "[label]: a player on dry shore may set a longline")
	var/obj/item/weapon/longline/line = new(player)
	player.l_hand = line
	player.hand = TRUE
	sea.attackby(line, player)
	var/obj/structure/buoy/longline/buoy = locate() in sea
	longline_probe_check(buoy && QDELETED(line), "[label]: the water interaction set a buoy and used the held gear")
	if (!buoy)
		return

	var/datum/fishing_ground/ground = fishing_ground_at(sea)
	ground.stock = depleted ? 0 : ground.capacity
	ground.since = world.time
	if (depleted)
		buoy.set_at = world.time - 12000
	longline_probe_check(!fishing_ground_at(shore, FALSE) && (ground.available() < 1) == depleted, "[label]: only the water under the buoy has a fishing ground")
	buoy.attack_hand(player)

	var/actual = ""
	for (var/list/message in chat_capture.messages)
		if (findtext(message["text"], "The hooks come up bare."))
			actual = message["text"]
	var/expected = depleted ? "The hooks come up bare. These waters are fished out for now." : "The hooks come up bare."
	var/recovered = istype(player.l_hand, /obj/item/weapon/longline) || istype(player.r_hand, /obj/item/weapon/longline) || (locate(/obj/item/weapon/longline) in shore)
	longline_probe_check(QDELETED(buoy) && recovered, "[label]: the normal buoy interaction recovers the line")
	longline_probe_results[label] = list("actual" = actual, "expected" = expected)
	longline_probe_check(actual == expected, "[label]: haul feedback is \"[actual]\" (expected \"[expected]\")")
	agent_characters -= player
