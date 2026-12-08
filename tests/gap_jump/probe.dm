// Full-source probe: jumping across a gap to the same storey (gap_jump.dm).
// Standing and running reach, coming up short and catching the far edge,
// missing it, slamming into a wall, railings, catching the edge you walk off,
// hanging, climbing up and letting go, the grip giving out, and loft jumps.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 2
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

/obj/map_metadata/gap_jump_probe/New()
	map = src

/mob/living/human/gap_jump_probe
	var/probe_impacts = 0
	var/probe_controlled = FALSE

/mob/living/human/gap_jump_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/gap_jump_probe/resolve_lower_level_impact(turf/landing, levels, controlled)
	probe_impacts++
	probe_controlled = controlled
	return ..()

/obj/structure/gap_jump_probe_block
	density = TRUE

var/list/gap_jump_probe_log = list()

/proc/gap_jump_probe_check(ok, label)
	gap_jump_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

/proc/gap_jump_probe_human(x, y, z = 2, facing = EAST)
	var/mob/living/human/gap_jump_probe/H = new(locate(x, y, z))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.dir = facing
	H.m_intent = "walk"
	return H

// A row of upper floor: wood at from_x, open air for gaps tiles, wood again.
/proc/gap_jump_probe_row(y, gaps)
	new /obj/covers/wood(locate(3, y, 2))
	new /obj/covers/wood(locate(4, y, 2))
	new /obj/covers/wood(locate(5 + gaps, y, 2))
	new /obj/covers/wood(locate(6 + gaps, y, 2))

/proc/gap_jump_probe_full_hands(mob/living/human/H)
	H.r_hand = new /obj/item/stack/rods(H)
	H.l_hand = new /obj/item/stack/rods(H)

/proc/gap_jump_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/gap_jump_probe
	for (var/tx in 1 to 24)
		for (var/ty in 1 to 24)
			new /turf/sky/building(locate(tx, ty, 2))
	gap_jump_probe_check(multiz_level_below(2) == 1, "levels_linked")
	var/list/why = list()

	// Catch chances: a free hand, slower when running, none with full hands.
	var/mob/living/human/gap_jump_probe/C = gap_jump_probe_human(20, 20, 1)
	gap_jump_probe_check(edge_grab_chance(C, FALSE) == 85 && edge_grab_chance(C, TRUE) == 65, "catch_chances")
	C.stats["stamina"][1] = 5
	gap_jump_probe_check(edge_grab_chance(C, FALSE) == 42, "out_of_breath_halves_catch")
	gap_jump_probe_full_hands(C)
	gap_jump_probe_check(!edge_grab_chance(C, FALSE), "full_hands_cannot_catch")
	gap_jump_probe_check(findtext(gap_jump_problem(C), "too tired"), "tired_cannot_jump")

	// A standing jump clears one open tile.
	gap_jump_probe_row(3, 1)
	var/mob/living/human/gap_jump_probe/A = gap_jump_probe_human(4, 3)
	gap_jump_probe_check(gap_jump_reach(A) == 1, "standing_reach_one")
	gap_jump_probe_check(A.try_jump_across(EAST) && A.loc == locate(6, 3, 2) && !A.probe_impacts, "standing_jump_lands")
	gap_jump_probe_check(A.stats["stamina"][1] == 85, "jump_costs_stamina")
	// Facing a floor, or from open air, there is nothing to jump.
	A.dir = EAST
	gap_jump_probe_check(!gap_jump_plan(A, EAST, why) && findtext(why[1], "no gap"), "floor_is_not_a_gap")

	// A running jump clears two.
	gap_jump_probe_row(5, 2)
	var/mob/living/human/gap_jump_probe/R = gap_jump_probe_human(4, 5)
	R.m_intent = "run"
	gap_jump_probe_check(gap_jump_reach(R) == 2, "running_reach_two")
	gap_jump_probe_check(R.try_jump_across(EAST) && R.loc == locate(7, 5, 2), "running_jump_lands")

	// Walking at two open tiles: one short, catch the far edge and hang.
	gap_jump_probe_row(7, 2)
	var/mob/living/human/gap_jump_probe/S = gap_jump_probe_human(4, 7)
	var/list/plan = gap_jump_plan(S, EAST)
	gap_jump_probe_check(plan && plan[1] == "catch" && plan[2] == locate(6, 7, 2) && plan[3] == locate(7, 7, 2), "one_short_plans_a_catch")
	edge_grab_roll = TRUE
	gap_jump_probe_check(S.try_jump_across(EAST) && S.loc == locate(6, 7, 2) && S.edge_hang_from == locate(7, 7, 2) && !S.probe_impacts, "short_jump_catches_edge")
	gap_jump_probe_check(findtext(gap_jump_problem(S), "hanging"), "no_jump_while_hanging")
	// Pull up onto the edge.
	gap_jump_probe_check(S.edge_hang_climb() && S.loc == locate(7, 7, 2) && !S.edge_hang_from, "climbs_up_from_hang")

	// Three open tiles walking: refused, not a leap to your death.
	gap_jump_probe_row(9, 3)
	var/mob/living/human/gap_jump_probe/F = gap_jump_probe_human(4, 9)
	gap_jump_probe_check(!F.try_jump_across(EAST) && F.loc == locate(4, 9, 2), "too_far_refused")
	gap_jump_probe_check(!gap_jump_plan(F, EAST, why) && findtext(why[1], "too far"), "too_far_says_why")

	// Missing the catch drops you into the gap.
	gap_jump_probe_row(11, 2)
	var/mob/living/human/gap_jump_probe/M = gap_jump_probe_human(4, 11)
	edge_grab_roll = FALSE
	M.try_jump_across(EAST)
	gap_jump_probe_check(M.loc == locate(6, 11, 1) && M.probe_impacts == 1 && !M.probe_controlled && !M.edge_hang_from, "missed_catch_falls")
	// Full hands come up short and fall without a roll.
	gap_jump_probe_row(13, 2)
	var/mob/living/human/gap_jump_probe/FH = gap_jump_probe_human(4, 13)
	edge_grab_roll = TRUE
	gap_jump_probe_full_hands(FH)
	FH.try_jump_across(EAST)
	gap_jump_probe_check(FH.loc == locate(6, 13, 1) && FH.probe_impacts == 1, "full_hands_fall_short")

	// A wall across the gap: slam into it and fall.
	new /obj/covers/wood(locate(4, 15, 2))
	new /obj/structure/gap_jump_probe_block(locate(6, 15, 2))
	var/mob/living/human/gap_jump_probe/W = gap_jump_probe_human(4, 15)
	plan = gap_jump_plan(W, EAST)
	gap_jump_probe_check(plan && plan[1] == "slam", "wall_plans_a_slam")
	W.try_jump_across(EAST)
	gap_jump_probe_check(W.loc == locate(5, 15, 1) && W.probe_impacts == 1, "slam_falls")

	// A railing on your own edge stops the jump; one on the far side is caught.
	gap_jump_probe_row(17, 1)
	var/obj/structure/railing/rail = new(locate(4, 17, 2))
	rail.dir = EAST
	rail.density = TRUE
	var/mob/living/human/gap_jump_probe/RL = gap_jump_probe_human(4, 17)
	gap_jump_probe_check(!gap_jump_plan(RL, EAST, why) && findtext(why[1], "in the way"), "own_railing_blocks")
	qdel(rail)
	var/obj/structure/railing/far_rail = new(locate(6, 17, 2))
	far_rail.dir = WEST
	far_rail.density = TRUE
	plan = gap_jump_plan(RL, EAST)
	gap_jump_probe_check(plan && plan[1] == "catch" && plan[3] == locate(6, 17, 2), "far_railing_is_caught")
	qdel(far_rail)

	// Walking off an edge by accident: catch it and hang.
	new /obj/covers/wood(locate(10, 3, 2))
	var/mob/living/human/gap_jump_probe/WO = gap_jump_probe_human(10, 3)
	edge_grab_roll = TRUE
	WO.forceMove(locate(11, 3, 2))
	gap_jump_probe_check(WO.loc == locate(11, 3, 2) && WO.edge_hang_from == locate(10, 3, 2) && WO.dir == WEST && !WO.probe_impacts, "walk_off_catches_edge")
	// Letting go is a controlled drop.
	gap_jump_probe_check(WO.try_jump_down_edge() && WO.loc == locate(11, 3, 1) && WO.probe_controlled && WO.stunned == 3 && !WO.edge_hang_from, "let_go_lands_controlled")
	// Full hands: no catch, an ordinary fall.
	new /obj/covers/wood(locate(10, 5, 2))
	var/mob/living/human/gap_jump_probe/WF = gap_jump_probe_human(10, 5)
	gap_jump_probe_full_hands(WF)
	WF.forceMove(locate(11, 5, 2))
	gap_jump_probe_check(WF.loc == locate(11, 5, 1) && !WF.probe_controlled && WF.stunned == 6, "full_hands_walk_off_falls")
	// A deliberate Jump Down never catches the edge.
	new /obj/covers/wood(locate(10, 7, 2))
	var/mob/living/human/gap_jump_probe/JD = gap_jump_probe_human(10, 7)
	gap_jump_probe_check(JD.try_jump_down_edge() && JD.loc == locate(11, 7, 1) && JD.probe_controlled, "jump_down_never_catches")
	// Put somewhere far (not a step off an edge): no catch.
	var/mob/living/human/gap_jump_probe/TP = gap_jump_probe_human(16, 16, 1)
	TP.forceMove(locate(11, 9, 2))
	gap_jump_probe_check(TP.loc == locate(11, 9, 1), "teleport_does_not_catch")

	// The grip gives out after a while, or when both hands fill.
	new /obj/covers/wood(locate(10, 11, 2))
	var/mob/living/human/gap_jump_probe/G = gap_jump_probe_human(10, 11)
	G.forceMove(locate(11, 11, 2))
	gap_jump_probe_check(G.edge_hang_from, "grip_hangs")
	var/before_hold = G.stats["stamina"][1]
	G.edge_hang_watch(G.edge_hang_token)
	gap_jump_probe_check(G.edge_hang_from && G.stats["stamina"][1] == before_hold - 1, "holding_on_costs_stamina")
	G.edge_hang_until = world.time
	G.edge_hang_watch(G.edge_hang_token)
	gap_jump_probe_check(G.loc == locate(11, 11, 1) && !G.edge_hang_from && !G.probe_controlled, "grip_gives_out")
	new /obj/covers/wood(locate(10, 13, 2))
	var/mob/living/human/gap_jump_probe/GH = gap_jump_probe_human(10, 13)
	GH.forceMove(locate(11, 13, 2))
	gap_jump_probe_check(GH.edge_hang_from, "second_hangs")
	gap_jump_probe_full_hands(GH)
	GH.edge_hang_watch(GH.edge_hang_token)
	gap_jump_probe_check(GH.loc == locate(11, 13, 1) && !GH.edge_hang_from, "full_hands_lose_grip")
	// The edge itself going drops the hanger.
	var/obj/covers/wood/edge_floor = new(locate(10, 15, 2))
	var/mob/living/human/gap_jump_probe/GE = gap_jump_probe_human(10, 15)
	GE.forceMove(locate(11, 15, 2))
	gap_jump_probe_check(GE.edge_hang_from, "third_hangs")
	qdel(edge_floor)
	GE.edge_hang_watch(GE.edge_hang_token)
	gap_jump_probe_check(GE.loc == locate(11, 15, 1), "edge_gone_drops")

	// Loft to loft on the same storey across the room.
	new /obj/structure/loft(locate(16, 3, 1))
	var/obj/structure/loft/far1 = new(locate(18, 3, 1))
	var/mob/living/human/gap_jump_probe/L1 = gap_jump_probe_human(16, 3, 1)
	L1.loft_floor = loft_at(locate(16, 3, 1), 1)
	gap_jump_probe_check(L1.try_jump_across(EAST) && L1.loc == locate(18, 3, 1) && L1.loft_floor == far1, "loft_jump_lands")
	// One short on a loft: catch and haul straight up.
	new /obj/structure/loft(locate(16, 5, 1))
	var/obj/structure/loft/far2 = new(locate(19, 5, 1))
	var/mob/living/human/gap_jump_probe/L2 = gap_jump_probe_human(16, 5, 1)
	L2.loft_floor = loft_at(locate(16, 5, 1), 1)
	edge_grab_roll = TRUE
	gap_jump_probe_check(L2.try_jump_across(EAST) && L2.loc == locate(19, 5, 1) && L2.loft_floor == far2, "loft_catch_hauls_up")
	// Missing it drops you into the room below and hurts.
	new /obj/structure/loft(locate(16, 7, 1))
	new /obj/structure/loft(locate(19, 7, 1))
	var/mob/living/human/gap_jump_probe/L3 = gap_jump_probe_human(16, 7, 1)
	L3.loft_floor = loft_at(locate(16, 7, 1), 1)
	edge_grab_roll = FALSE
	L3.try_jump_across(EAST)
	gap_jump_probe_check(!L3.loft_floor && L3.loc == locate(18, 7, 1) && L3.probe_impacts == 1, "loft_miss_falls_to_room")
	edge_grab_roll = null

/world/New()
	OpenPort("none")
	var/error = null
	try
		gap_jump_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = gap_jump_probe_log.len, "log" = gap_jump_probe_log, "error" = error)), "receipt.json")
	del(world)
