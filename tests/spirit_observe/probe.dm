// Native spirit movement probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. A body dies, its spirit is bound to it, and the spirit
// drifts through the same steps the movement keys take (incorporeal_step_allowed
// then forceMove): it leaves the body's tile, walls and closed doors stop it, and
// the leash holds it near the body.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/obj/map_metadata/spirit_probe/New()
	map = src
	persistence = TRUE
/mob/living/human/spirit_tester/New()
	return
/obj/structure/simple_door/spirit_probe/New()
	return
/obj/structure/simple_door/spirit_probe
	density = TRUE
	opacity = TRUE
	anchored = TRUE
/obj/structure/spirit_probe_wall
	density = TRUE
	opacity = TRUE
	anchored = TRUE
var/spirit_failures = 0
var/spirit_runtime_error = FALSE
/proc/spirit_check(condition, label)
	if (!condition)
		spirit_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	spirit_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/spirit_probe
		spirit_movement_checks()
	catch(var/exception/e)
		spirit_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = spirit_failures, "runtime_error" = spirit_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// One drifting step, as Process_Incorpmove takes it.
/proc/spirit_probe_step(mob/observer/ghost/G, dir)
	var/turf/T = get_step(G, dir)
	if (!G.incorporeal_step_allowed(T))
		return FALSE
	return G.forceMove(T)

/proc/spirit_movement_checks()
	var/mob/living/human/spirit_tester/H = new(locate(30, 30, 1))
	H.organs_by_name = list("head" = new /obj/item/organ/external/head(null))
	H.key = "spiritprobe"
	spirit_bind(H)
	H.stat = DEAD
	spirit_check(!!spirit_binding(H.ckey), "the dead body holds its spirit")
	// ghostize() without a client: build the ghost the same way, minus the view reset.
	var/mob/observer/ghost/G = new /mob/observer/ghost
	G.forceMove(get_turf(H))
	G.mind = H.mind
	G.key = H.key
	G.can_reenter_corpse = TRUE
	G.spirit_leash()
	spirit_check(G.is_spirit() && G.spirit_leashed && G.arcane_anchor == get_turf(H), "the spirit is leashed to its body")
	spirit_check(spirit_probe_step(G, NORTH) && G.y == 31, "a spirit drifts over open ground")
	spirit_check(spirit_probe_step(G, EAST) && G.x == 31, "a spirit drifts sideways off the body's column")
	spirit_check(spirit_probe_step(G, SOUTH) && spirit_probe_step(G, WEST) && G.x == 30 && G.y == 30, "a spirit drifts back over its body")
	new /obj/structure/simple_door/spirit_probe(locate(30, 29, 1))
	new /obj/structure/spirit_probe_wall(locate(29, 30, 1))
	spirit_check(!spirit_probe_step(G, SOUTH) && G.y == 30, "a closed door stops a spirit")
	spirit_check(!spirit_probe_step(G, WEST) && G.x == 30, "a wall stops a spirit")
	// The leash: 15 tiles from the body.
	for (var/i in 1 to 20)
		spirit_probe_step(G, NORTH)
	spirit_check(G.y == 45, "the leash holds the spirit near its body ([G.y])")
	spirit_release(H.ckey)
