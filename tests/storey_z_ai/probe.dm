// Full-source probe: AI across storeys behaves as across z-levels (tactical_ai.dm, humans/human.dm).
// No target, bite or loss-free chase through solid boards; open edge and stairs connect.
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

/obj/map_metadata/storey_z_ai_probe/New()
	map = src

/mob/living/human/storey_z_ai_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/simple_animal/hostile/human/storey_z_ai_probe
	npc_subtile_enabled = FALSE
	npc_subtile_pursuit_enabled = FALSE
	move_to_delay = 1

/mob/living/simple_animal/hostile/storey_z_ai_probe_animal
	faction = "storey_z_ai_beasts"
	behaviour = "hostile"

var/list/storey_z_ai_probe_log = list()

/proc/storey_z_ai_probe_check(ok, label)
	storey_z_ai_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/storey_z_ai_probe_human(x, y)
	var/mob/living/human/storey_z_ai_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.nutrition = H.max_nutrition
	H.water = H.max_water
	return H

/proc/storey_z_ai_probe_npc(x, y)
	var/mob/living/simple_animal/hostile/human/storey_z_ai_probe/N = new(locate(x, y, 1))
	N.canmove = TRUE
	N.stat = CONSCIOUS
	N.faction = "storey_z_ai_probe"
	return N

// Puts H up on the loft piece at (x, y) as loft_board would, without the glide.
/proc/storey_z_ai_probe_put_up(mob/living/human/H, x, y)
	var/obj/structure/loft/L = loft_at(locate(x, y, 1), 1)
	H.forceMove(locate(x, y, 1))
	H.loft_floor = L
	H.invisibility = L.hide_level

// Waits until the chase walk has stopped, up to limit deciseconds.
/proc/storey_z_ai_probe_wait(mob/living/simple_animal/hostile/human/N, limit = 120)
	var/until = world.time + limit
	sleep(1)
	while (N.npc_storey_chasing && world.time < until)
		sleep(1)

/proc/storey_z_ai_probe_run()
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
	map = new /obj/map_metadata/storey_z_ai_probe

	// Probe only.
	// A loft over (8,10)-(13,12) with no stairs: solid boards, open beyond its edge.
	for (var/x = 8 to 13)
		for (var/y = 10 to 12)
			new /obj/structure/loft(locate(x, y, 1))

	// An NPC up on the boards, seeing as a loft walker does.
	var/mob/living/simple_animal/hostile/human/storey_z_ai_probe/N = storey_z_ai_probe_npc(12, 11)
	N.npc_loft_board(loft_at(locate(12, 11, 1), 1))
	N.forceMove(locate(12, 11, 1))
	N.see_invisible = 100
	N.stance = HOSTILE_STANCE_IDLE

	// Someone under the boards: not seen, as through a z-level floor.
	var/mob/living/human/storey_z_ai_probe/H = storey_z_ai_probe_human(11, 11)
	H.faction_text = "storey_z_ai_enemy"
	storey_z_ai_probe_check(storey_blocks(N, H), "floor_between")
	storey_z_ai_probe_check(N.FindTarget() != H, "no_target_through_boards")
	N.target_mob = H
	N.stance = HOSTILE_STANCE_ATTACK
	storey_z_ai_probe_check(N.AttackTarget() == "lost", "lost_through_boards_without_stairs")

	// Off the loft's open edge: seen, as down open space.
	H.forceMove(locate(14, 11, 1))
	N.stance = HOSTILE_STANCE_IDLE
	N.target_mob = null
	storey_z_ai_probe_check(!storey_blocks(N, H) && N.FindTarget() == H, "target_past_open_edge")

	// An animal below that would bite someone on the boards above it.
	var/mob/living/human/storey_z_ai_probe/U = storey_z_ai_probe_human(10, 11)
	storey_z_ai_probe_put_up(U, 10, 11)
	var/mob/living/simple_animal/hostile/storey_z_ai_probe_animal/A = new(locate(10, 12, 1))
	A.see_invisible = 100
	A.target_mob = U
	A.stance = HOSTILE_STANCE_ATTACK
	A.AttackTarget()
	storey_z_ai_probe_check(A.stance == HOSTILE_STANCE_IDLE, "animal_loses_target_above_boards")
	U.loft_floor = null
	U.invisibility = 0
	U.forceMove(locate(10, 13, 1))
	A.target_mob = U
	A.stance = HOSTILE_STANCE_ATTACK
	A.AttackTarget()
	storey_z_ai_probe_check(A.stance == HOSTILE_STANCE_ATTACK, "animal_keeps_target_same_storey")

	// With stairs, the NPC follows instead (the connector).
	var/obj/structure/loft_stairs/S = new(locate(8, 9, 1))
	S.dir = NORTH
	H.forceMove(locate(6, 9, 1))
	N.npc_storey_failed_at = -1000
	N.target_mob = H
	N.stance = HOSTILE_STANCE_ATTACK
	storey_z_ai_probe_check(N.AttackTarget() == "climb", "stairs_chase_kept")

/world/New()
	OpenPort("none")
	spawn(0)
		var/error = null
		try
			storey_z_ai_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = storey_z_ai_probe_log.len, "log" = storey_z_ai_probe_log, "error" = error)), "receipt.json")
		del(world)
