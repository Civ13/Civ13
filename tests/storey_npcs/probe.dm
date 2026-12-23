// Full-source probe: hostile human NPCs on storeys (storey_npcs.dm).
// A hostile human climbs stairs onto a loft, walks its boards but not off its
// edge, comes down by stepping onto the stairs, chases someone up the stairs
// and back down, keeps off folded stairs and drops to the room when its floor
// goes. Animals take stairs but not ladders, walk a storey's floor without
// stepping off it, follow someone up the stairs, and only pick targets on
// their own storey.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/storey_npcs_probe/New()
	map = src

/mob/living/human/storey_npcs_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/simple_animal/hostile/human/storey_npcs_probe
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1

/mob/living/simple_animal/hostile/human/storey_npcs_probe/var/fired_at = null

/mob/living/simple_animal/hostile/human/storey_npcs_probe/OpenFire(target, suppress = FALSE)
	fired_at = target

/mob/living/simple_animal/storey_npcs_probe_animal
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1

/mob/living/simple_animal/hostile/storey_npcs_probe_beast
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1
	faction = "storey_npcs_probe_beasts"

var/list/storey_npcs_probe_log = list()

/proc/storey_npcs_probe_check(ok, label)
	storey_npcs_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_npcs_probe_human(x, y)
	var/mob/living/human/storey_npcs_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	return H

/proc/storey_npcs_probe_npc(x, y)
	var/mob/living/simple_animal/hostile/human/storey_npcs_probe/N = new(locate(x, y, 1))
	N.canmove = TRUE
	N.stat = CONSCIOUS
	N.faction = "storey_npcs_probe"
	return N

// Puts H up on the loft piece at (x, y) as loft_board would, without the glide.
/proc/storey_npcs_probe_put_up(mob/living/human/H, x, y)
	var/obj/structure/loft/L = loft_at(locate(x, y, 1), 1)
	H.forceMove(locate(x, y, 1))
	H.loft_floor = L
	H.invisibility = L.hide_level

// Waits until the chase walk has stopped, up to limit deciseconds.
/proc/storey_npcs_probe_wait(mob/living/simple_animal/N, limit = 120)
	var/until = world.time + limit
	sleep(1)
	while (N.npc_storey_chasing && world.time < until)
		sleep(1)

/proc/storey_npcs_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	movementMachine = new
	map = new /obj/map_metadata/storey_npcs_probe

	// A loft over (8,10)-(13,12), stairs at (8,9) climbing north onto (8,10).
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))
	var/obj/structure/loft_stairs/S = new(locate(8, 9, 1))
	S.dir = NORTH

	// Up the stairs, across the boards, not off the edge, down by stepping onto the stairs.
	var/mob/living/simple_animal/hostile/human/storey_npcs_probe/N = storey_npcs_probe_npc(8, 9)
	storey_npcs_probe_check(N.npc_storey_take_stairs(S, TRUE) && storey_of(N) == 1 && get_turf(N) == locate(8, 10, 1), "npc_climbs_stairs")
	storey_npcs_probe_check(N.layer == LOFT_WALKER_LAYER && N.see_invisible >= N.loft_floor.hide_level, "npc_drawn_and_sees_as_loft")
	storey_npcs_probe_check(N.loft_tread && N.loft_tread.walker == N && N.loft_tread.loc == N.loc, "npc_figure_overhead")
	storey_npcs_probe_check(step(N, EAST) && get_turf(N) == locate(9, 10, 1) && storey_of(N) == 1, "npc_walks_the_boards")
	// While somebody has a tilted view, a step up there is drawn like one on the ground (free_view/straight.dm).
	var/list/tilted = free_view_straights
	free_view_straights = list(null)
	N.npc_loft_glide(locate(10, 10, 1), 4)
	free_view_straights = tilted
	storey_npcs_probe_check(json_encode(N.straight_slide) == json_encode(list(-32, 0, world.time, 4)), "npc_step_upstairs_is_known_to_a_tilted_view")
	N.npc_loft_glide(locate(9, 10, 1), 4)
	// Saved and loaded up there, it wakes on the loft, not on the ground under it.
	var/obj/structure/loft/saved_on = N.loft_floor
	N.before_save()
	N.loft_floor = null
	N.after_load()
	storey_npcs_probe_check(N.loft_floor == saved_on && storey_of(N) == 1 && N.invisibility == saved_on.hide_level && N.layer == LOFT_WALKER_LAYER, "npc_wakes_on_its_storey_after_load")
	storey_npcs_probe_check(N.loft_tread && N.loft_tread.loc == N.loc, "npc_figure_follows")
	N.forceMove(locate(13, 10, 1))
	N.loft_floor = loft_at(locate(13, 10, 1), 1)
	storey_npcs_probe_check(!step(N, EAST) && get_turf(N) == locate(13, 10, 1) && storey_of(N) == 1, "npc_keeps_off_the_edge")
	N.forceMove(locate(8, 10, 1))
	N.loft_floor = loft_at(locate(8, 10, 1), 1)
	storey_npcs_probe_check(step(N, SOUTH) && get_turf(N) == locate(8, 9, 1) && !N.loft_floor && !N.invisibility && N.layer != LOFT_WALKER_LAYER, "npc_steps_down_the_stairs")
	storey_npcs_probe_check(!N.loft_tread, "npc_figure_gone_on_ground")

	// Someone runs up onto the loft: the NPC follows them up the stairs.
	var/mob/living/human/storey_npcs_probe/H = storey_npcs_probe_human(12, 11)
	storey_npcs_probe_put_up(H, 12, 11)
	N.forceMove(locate(5, 5, 1))
	N.target_mob = H
	storey_npcs_probe_check(N.AttackTarget() == "climb", "npc_starts_the_storey_chase")
	storey_npcs_probe_wait(N)
	storey_npcs_probe_check(storey_of(N) == 1 && within_reach(N, H), "npc_chases_up_the_stairs")

	// They come back down and run off across the room: it follows them down.
	H.loft_floor = null
	H.invisibility = 0
	H.forceMove(locate(4, 4, 1))
	for (var/n = 1 to 4)
		if (storey_of(N) == 0 && within_reach(N, H))
			break
		N.MoveToTarget()
		storey_npcs_probe_wait(N)
	storey_npcs_probe_check(storey_of(N) == 0 && !N.loft_floor && get_dist(N, H) <= 4, "npc_chases_down_the_stairs")

	// Both on the ground: the ground AI keeps the chase.
	N.forceMove(locate(2, 8, 1))
	storey_npcs_probe_check(!N.npc_storey_chase_wanted(), "ground_chase_left_to_ground_ai")

	// A ranged NPC shoots up through the boards at someone on the loft, rather than climbing.
	storey_npcs_probe_put_up(H, 11, 11)
	N.forceMove(locate(11, 8, 1))
	N.ranged = TRUE
	N.fired_at = null
	storey_npcs_probe_check(N.AttackTarget() == "fire" && N.fired_at == H && !N.loft_floor && !N.npc_storey_chasing, "ranged_npc_shoots_through_floor")
	// Their tile out of its sight: no shot, it goes after them instead.
	N.forceMove(locate(11, 6, 1))
	for (var/x = 9 to 13)
		var/turf/screen = locate(x, 8, 1)
		screen.opacity = TRUE
	N.fired_at = null
	N.npc_storey_failed_at = -1000
	var/unseen = N.AttackTarget()
	storey_npcs_probe_check(unseen != "fire" && !N.fired_at, "ranged_npc_unseen_tile_no_shot")
	for (var/x = 9 to 13)
		var/turf/screen = locate(x, 8, 1)
		screen.opacity = FALSE
	N.npc_storey_chase_gen++
	N.npc_storey_chasing = FALSE
	N.ranged = FALSE

	// Folded stairs: no way up for the planner.
	for (var/x = 18 to 19)
		new /obj/structure/loft(locate(x, 18, 1))
	var/obj/structure/loft_stairs/folding/F = new(locate(18, 17, 1))
	F.dir = NORTH
	F.folded = TRUE
	N.forceMove(locate(18, 14, 1))
	storey_npcs_probe_check(!islist(click_route_plan(N, get_turf(N), locate(19, 18, 1), 1)), "folded_stairs_refused")
	F.folded = FALSE
	storey_npcs_probe_check(islist(click_route_plan(N, get_turf(N), locate(19, 18, 1), 1)), "unfolded_stairs_routed")

	// The floor under it goes: it drops to the room.
	N.forceMove(locate(19, 18, 1))
	N.npc_loft_board(loft_at(locate(19, 18, 1), 1))
	qdel(loft_at(locate(19, 18, 1), 1))
	N.npc_storey_check()
	storey_npcs_probe_check(!N.loft_floor && !N.invisibility && get_turf(N) == locate(19, 18, 1), "npc_falls_when_floor_goes")

	// Animals take stairs, walk the boards, and keep off the edge.
	var/mob/living/simple_animal/storey_npcs_probe_animal/A = new(locate(8, 9, 1))
	A.canmove = TRUE
	A.stat = CONSCIOUS
	storey_npcs_probe_check(storey_route_take_stairs(A, S, TRUE) && storey_of(A) == 1 && get_turf(A) == locate(8, 10, 1), "animal_climbs_stairs")
	storey_npcs_probe_check(!A.npc_subtile_ready(), "animal_steps_tile_by_tile_up_there")
	storey_npcs_probe_check(step(A, EAST) && get_turf(A) == locate(9, 10, 1) && storey_of(A) == 1, "animal_walks_the_boards")
	A.forceMove(locate(13, 12, 1))
	A.loft_floor = loft_at(locate(13, 12, 1), 1)
	for (var/n = 1 to 8)
		step(A, pick(NORTH, EAST, NORTHEAST))
	storey_npcs_probe_check(get_turf(A) == locate(13, 12, 1) && storey_of(A) == 1, "wandering_animal_keeps_off_the_edge")
	A.forceMove(locate(8, 10, 1))
	A.loft_floor = loft_at(locate(8, 10, 1), 1)
	storey_npcs_probe_check(step(A, SOUTH) && !A.loft_floor && get_turf(A) == locate(8, 9, 1), "animal_steps_down_the_stairs")
	var/obj/structure/loft_stairs/hatch/ladder = new(locate(3, 20, 1))
	storey_npcs_probe_check(!A.npc_storey_take_stairs(ladder, TRUE) && !A.npc_storey_can_take(F) && N.npc_storey_can_take(ladder), "animals_never_climb_ladders")
	A.npc_loft_board(loft_at(locate(18, 18, 1), 1))
	qdel(loft_at(locate(18, 18, 1), 1))
	A.npc_storey_check()
	storey_npcs_probe_check(!A.loft_floor && !A.invisibility, "animal_falls_when_floor_goes")

	// A beast follows its quarry up the stairs, and picks only targets on its own storey.
	var/mob/living/simple_animal/hostile/storey_npcs_probe_beast/B = new(locate(5, 5, 1))
	B.canmove = TRUE
	B.stat = CONSCIOUS
	H.forceMove(locate(12, 11, 1))
	storey_npcs_probe_put_up(H, 12, 11)
	B.target_mob = H
	B.AttackTarget()
	storey_npcs_probe_check(B.npc_storey_chasing, "beast_starts_the_storey_chase")
	storey_npcs_probe_wait(B)
	storey_npcs_probe_check(storey_of(B) == 1 && within_reach(B, H), "beast_chases_up_the_stairs")
	B.npc_loft_leave(locate(5, 12, 1))
	B.target_mob = null
	B.stance = HOSTILE_STANCE_IDLE
	B.behaviour = "hostile"
	var/found = B.FindTarget()
	storey_npcs_probe_check(found != H, "beast_ignores_targets_on_another_storey")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_npcs_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = storey_npcs_probe_log.len, "log" = storey_npcs_probe_log, "error" = error)), "receipt.json")
		del(world)
