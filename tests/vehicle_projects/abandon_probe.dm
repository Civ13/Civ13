/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/vehicle_abandon_probe/New()
	return
/obj/map_metadata/vehicle_abandon_probe/is_node_done(faction, node_id)
	return node_id != "aluminium_refining"
/mob/living/human/vehicle_abandon_probe/New()
	return
/obj/structure/car_workshop/vehicle_abandon_probe/wait_for_piece(mob/living/human/H, atom/target)
	return TRUE

var/vehicle_abandon_failures = 0
var/vehicle_abandon_runtime_error = FALSE
/proc/vehicle_abandon_check(condition, label)
	if (!condition)
		vehicle_abandon_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	vehicle_abandon_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/vehicle_abandon_checks()
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/dirt)
	var/turf/refund_tile = locate(2, 2, 1)
	var/turf/operator_tile = locate(3, 2, 1)
	var/obj/structure/car_workshop/W = new /obj/structure/car_workshop/vehicle_abandon_probe(refund_tile)
	var/mob/living/human/H = new /mob/living/human/vehicle_abandon_probe(operator_tile)
	var/datum/agent_character/actor = new
	actor.body = H
	agent_characters[H] = actor
	actor.pending_choice = "Yes"
	actor.pending_choice_until = world.time + 100
	W.project_action(H, "Half-track")
	vehicle_abandon_check(W.project == "Half-track", "the player starts a half-track project")
	for (var/i in 1 to 2)
		var/obj/item/stack/material/steel/S = new(operator_tile, 26, FALSE)
		W.attackby(S, H)
		vehicle_abandon_check(QDELETED(S), "chassis section [i] was paid for")
	for (var/i in 1 to 2)
		var/obj/structure/vehicleparts/movement/wheel = new(operator_tile)
		W.MouseDrop_T(wheel, H)
		vehicle_abandon_check(QDELETED(wheel), "wheel [i] was fitted")
	var/obj/structure/vehicleparts/movement/tracks/track = new(operator_tile)
	W.MouseDrop_T(track, H)
	vehicle_abandon_check(QDELETED(track) && W.project_needed()["tracks"] == 1, "one track was fitted and one remains unsupplied")

	var/list/options = W.project_options(H)
	var/abandon = options["Abandon the Half-track"]
	vehicle_abandon_check(abandon == "abandon", "the workshop offers to abandon the incomplete project")
	actor.pending_choice = "No"
	W.project_action(H, abandon)
	var/obj/structure/vehicleparts/movement/early_refund = locate() in refund_tile
	vehicle_abandon_check(W.project == "Half-track" && W.project_done == 5 && !early_refund, "declining leaves the deposit fitted")
	actor.pending_choice = "Yes"
	W.project_action(H, abandon)
	vehicle_abandon_check(!actor.pending_choice && !W.project && !W.project_done && !W.project_frames.len, "confirming abandons the project and clears the jig")
	vehicle_abandon_check(!length(W.abandon_project()), "an abandoned project cannot be refunded twice")
	var/steel = 0
	for (var/obj/item/stack/material/steel/S in refund_tile)
		steel += S.amount
	vehicle_abandon_check(steel == 52, "abandoning still returns the 52 fitted sheets of steel ([steel])")
	var/wheels = 0
	var/tracks = 0
	for (var/obj/structure/vehicleparts/movement/mover in refund_tile)
		if (mover.axis || mover.connected || mover.broken || mover.anchored)
			continue
		if (workshop_wheel_key(mover) == "wheels")
			wheels++
		else if (workshop_wheel_key(mover) == "tracks")
			tracks++
	vehicle_abandon_check(wheels == 2 && tracks == 1, "abandoning leaves exactly two usable wheels and one usable track by the workshop ([wheels], [tracks])")

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	movementMachine = new
	map = new /obj/map_metadata/vehicle_abandon_probe
	spawn(0)
		try
			vehicle_abandon_check(!world.port, "fixture has no listening port")
			vehicle_abandon_checks()
		catch(var/exception/e)
			vehicle_abandon_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = vehicle_abandon_failures, "runtime_error" = vehicle_abandon_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
