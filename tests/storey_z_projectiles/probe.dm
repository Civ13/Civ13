// Native probe: storey projectiles: solid loft boards stop shots like a z-level floor;
// open loft floor lets them through (loft_shot_cross, loft_shot_boards).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/storey_z_projectiles/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 24
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/szp_probe/New()
	return
/mob/living/human/szp_fixture/New()
	return
/mob/living/human/szp_fixture/update_body(update_icons = 1, forced = FALSE)
	return
/mob/living/human/szp_fixture/update_icons()
	return
/mob/living/human/szp_fixture/regenerate_icons()
	return
var/szp_failures = 0
var/szp_runtime_error = FALSE
/proc/szp_check(condition, label)
	if (!condition)
		szp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	szp_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/szp_probe
		szp_checks()
	catch(var/exception/e)
		szp_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = szp_failures, "runtime_error" = szp_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/szp_human(x, y)
	var/mob/living/human/szp_fixture/H = new
	H.loc = locate(x, y, 1)
	return H

/proc/szp_piece(x, y, storey)
	var/obj/structure/loft/L = new /obj/structure/loft(locate(x, y, 1))
	L.storey = storey
	if (!(L in loft_pieces))
		L.loft_register()
	return L

var/list/szp_hits = list()
/obj/item/projectile/szp_shot
	damage = 40
/obj/item/projectile/szp_shot/attack_mob(mob/living/target_mob, distance, miss_modifier = 0)
	szp_hits += target_mob
	return TRUE
/obj/item/projectile/szp_shot/on_impact(atom/A, play_sound = TRUE)
	return

/proc/szp_fire(mob/living/human/from, mob/living/human/at)
	var/turf/T = get_turf(at)
	var/obj/item/projectile/szp_shot/S = new(T)
	S.firer = from
	S.starting = T
	szp_hits.Cut()
	S.loft_shot_plan(from, at, T)
	S.loft_shot_cross(T)
	return (at in szp_hits)

/proc/szp_checks()
	// Solid wooden boards at 5,5 (storey 1); open loft floor at 6,5 (no piece).
	var/obj/structure/loft/boards = szp_piece(5, 5, 1)
	boards.wooden = TRUE
	var/mob/living/human/up = szp_human(5, 5)
	up.loft_floor = boards
	var/mob/living/human/below = szp_human(5, 5)
	var/hits = 0
	for (var/i in 1 to 30)
		if (szp_fire(up, below))
			hits++
	szp_check(hits == 0, "wooden_boards_block_shots_down")
	hits = 0
	for (var/i in 1 to 30)
		if (szp_fire(below, up))
			hits++
	szp_check(hits == 0, "wooden_boards_block_shots_up")
	// Open floor: aimed down from the loft through no boards.
	var/mob/living/human/under_open = szp_human(6, 5)
	up.loc = locate(6, 5, 1)
	hits = 0
	for (var/i in 1 to 10)
		if (szp_fire(up, under_open))
			hits++
	szp_check(hits == 10, "open_loft_floor_lets_shots_through")
	up.loc = locate(5, 5, 1)
	szp_check(storey_open_above(locate(6, 5, 1), 0) && !storey_open_above(locate(5, 5, 1), 0), "connector_helpers_agree")
