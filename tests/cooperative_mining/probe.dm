// Full-source native DreamDaemon probe for cooperative mining
// (code/modules/1713/cooperative_mining.dm, floor_attackby.dm, storey_rock.dm,
// mountain_seams.dm, province_rich.dm, blast_quarry.dm, rocks.dm).

/world
	hub = ""
	visibility = 0
	maxx = 44
	maxy = 44
	maxz = 1
	fps = 20
	turf = /turf/floor/dirt
	area = /area/caribbean/void/caves

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/coop_mining_probe
	storeys_replace_levels = TRUE
	mountain_seams = TRUE
	persistence = TRUE
	ordinal_age = 6

/obj/map_metadata/coop_mining_probe/New()
	map = src

/mob/living/human/coop_probe
	var/bump_ready = FALSE

/mob/living/human/coop_probe/human_subtile_authority(client/owner)
	return TRUE

/mob/living/human/coop_probe/bump_mining_authority()
	return bump_ready

var/coop_probe_checks = 0
var/coop_probe_async_err = null

/world/Error(exception/E)
	if (!coop_probe_async_err)
		coop_probe_async_err = "[E.name]: [E.desc] ([E.file]:[E.line])"

/proc/coop_probe_assert(ok, label)
	coop_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/coop_probe_check_async()
	if (coop_probe_async_err)
		throw EXCEPTION(coop_probe_async_err)

/obj/item/weapon/material/pickaxe/steel/fast_probe
	usespeed = 6
	health = 500
	maxhealth = 500

/obj/item/weapon/material/pickaxe/stone/fast_probe
	usespeed = 4
	health = 500
	maxhealth = 500

/proc/coop_probe_actor(tx, ty, char_name, pick_type = /obj/item/weapon/material/pickaxe/steel/fast_probe)
	var/mob/living/human/coop_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.a_intent = I_HELP
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	H.stats["stamina"] = list(200, 200)
	H.stats["strength"] = list(100, 100)
	H.next_click = 0
	if (pick_type)
		var/obj/item/P = new pick_type(get_turf(H))
		H.put_in_active_hand(P)
	return H

/proc/coop_probe_reset_actor(mob/living/human/coop_probe/H, tx, ty)
	H.forceMove(locate(tx, ty, 1))
	H.stats["stamina"] = list(200, 200)
	H.stats["strength"] = list(100, 100)
	H.next_click = 0
	H.may_do_after = TRUE

/proc/coop_probe_make_wall(tx, ty)
	var/turf/T = locate(tx, ty, 1)
	T.ChangeTurf(/turf/floor/dirt/underground)
	var/turf/floor/dirt/underground/U = locate(tx, ty, 1)
	for (var/obj/item/I in U)
		qdel(I)
	return U

/proc/coop_probe_count_stone_and_ore(turf/T, storey = 0)
	var/total_stacks = 0
	var/total_stone = 0
	for (var/obj/item/stack/S in storey_contents_at(T, storey))
		total_stacks++
		if (istype(S, /obj/item/stack/material/stone))
			total_stone += S.amount
	return list(total_stacks, total_stone)

/proc/coop_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	populate_material_list()
	if (!GLOB)
		GLOB = new
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.global_listen_count = list()
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.nanomanager = new /datum/nanomanager
	movementMachine = new
	map = new /obj/map_metadata/coop_mining_probe
	coop_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// Support columns so underground wall digs do not trigger 5s delayed cave-ins onto test actors.
	new /obj/structure/mine_support(locate(10, 8, 1))
	new /obj/structure/mine_support(locate(18, 8, 1))

	var/mob/living/human/coop_probe/M1 = coop_probe_actor(9, 10, "Miner One")
	var/mob/living/human/coop_probe/M2 = coop_probe_actor(11, 10, "Miner Two")
	var/mob/living/human/coop_probe/M3 = coop_probe_actor(10, 11, "Miner Three")
	var/obj/item/P1 = M1.get_active_hand()
	var/obj/item/P2 = M2.get_active_hand()
	var/obj/item/P3 = M3.get_active_hand()
	coop_probe_assert(istype(P1, /obj/item/weapon/material/pickaxe) && istype(P2, /obj/item/weapon/material/pickaxe) && istype(P3, /obj/item/weapon/material/pickaxe), "pickaxes_equipped")

	// ------------------------------------------------------------
	// 1. Solo underground cave wall baseline + self-stacking refusal
	// ------------------------------------------------------------
	var/turf/wall1 = coop_probe_make_wall(10, 10)
	var/t0 = world.time
	var/list/s1 = list("done" = 0)
	spawn(0)
		wall1.start_pickaxe_mining(M1, P1, FALSE)
		s1["done"] = 1
	sleep(1)
	coop_probe_assert(wall1.mining_in_progress && wall1.pickaxe_mining_owner == M1.pickaxe_mining_action, "solo_wall_owner_set")
	// Same miner clicking or bumping again must be refused.
	M1.next_click = 0
	coop_probe_assert(!wall1.start_pickaxe_mining(M1, P1, FALSE), "self_stacking_refused")
	while (!s1["done"] && !coop_probe_async_err && world.time - t0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/solo_ticks = world.time - t0
	var/turf/after_wall1 = locate(10, 10, 1)
	coop_probe_assert(s1["done"] && !after_wall1.density && !after_wall1.is_mineable && !after_wall1.pickaxe_mining_owner && !after_wall1.mining_in_progress, "solo_wall_completed (ticks=[solo_ticks])")
	coop_probe_assert(solo_ticks >= 10, "solo_ticks_nontrivial ([solo_ticks])")

	// ------------------------------------------------------------
	// 2. Two equal miners (click + bump mining) -> ~2x speedup, synced progressbar, single yield, both credited
	// ------------------------------------------------------------
	coop_probe_reset_actor(M1, 9, 10)
	coop_probe_reset_actor(M2, 11, 10)
	M2.bump_ready = TRUE
	var/turf/wall2 = coop_probe_make_wall(10, 10)
	var/w1_before = P1.wear_fraction()
	var/w2_before = P2.wear_fraction()
	var/t_pair0 = world.time
	var/list/s2 = list("done" = 0)
	spawn(0)
		wall2.start_pickaxe_mining(M1, P1, FALSE)
		s2["done"]++
	// M2 joins on the same tick via bump-mining!
	coop_probe_assert(M2.try_bump_mining(wall2), "m2_bump_join_accepted")
	sleep(3)
	// While both swing, progressbar goal is dynamically compressed (~half of solo duration).
	var/datum/progressbar/bar1 = M1.pickaxe_mining_action ? M1.pickaxe_mining_action.progressbar : null
	var/datum/progressbar/bar2 = M2.pickaxe_mining_action ? M2.pickaxe_mining_action.progressbar : null
	coop_probe_assert(bar1 && bar2 && bar1.goal < solo_ticks * 0.8 && bar2.goal < solo_ticks * 0.8, "coop_progressbars_synced ([bar1 ? bar1.goal : -1], [bar2 ? bar2.goal : -1] vs solo [solo_ticks])")
	while ((s2["done"] < 1 || M1.pickaxe_mining_action || M2.pickaxe_mining_action) && !coop_probe_async_err && world.time - t_pair0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/pair_ticks = world.time - t_pair0
	var/turf/after_wall2 = locate(10, 10, 1)
	var/list/yield2 = coop_probe_count_stone_and_ore(after_wall2, 0)
	coop_probe_assert(!after_wall2.density && !after_wall2.pickaxe_mining_owner && !after_wall2.mining_in_progress, "pair_wall_completed")
	coop_probe_assert(abs(pair_ticks - solo_ticks * 0.5) <= 2.5, "pair_wall_2x_speedup (pair=[pair_ticks], solo=[solo_ticks])")
	// A single wall yields at most 24 stone (16-24 without ore, 8-12 with ore); double-commit would exceed 24.
	coop_probe_assert(yield2[2] >= 8 && yield2[2] <= 24, "pair_wall_single_stone_yield (stone=[yield2[2]])")
	coop_probe_assert(P1.wear_fraction() < w1_before && P2.wear_fraction() < w2_before, "pair_wall_both_tools_wore ([P1.wear_fraction()] < [w1_before], [P2.wear_fraction()] < [w2_before])")
	// The finisher trains as a lone miner does; the helper trains only for their share of the rock.
	var/pair_low = min(M1.stats["strength"][1], M2.stats["strength"][1])
	var/pair_high = max(M1.stats["strength"][1], M2.stats["strength"][1])
	coop_probe_assert(pair_low > 100 && pair_low < pair_high, "pair_wall_helper_strength_by_share ([pair_low], [pair_high])")

	// ------------------------------------------------------------
	// 3. Three equal miners -> ~3x speedup
	// ------------------------------------------------------------
	coop_probe_reset_actor(M1, 9, 10)
	coop_probe_reset_actor(M2, 11, 10)
	coop_probe_reset_actor(M3, 10, 11)
	var/turf/wall3 = coop_probe_make_wall(10, 10)
	var/t_trio0 = world.time
	var/list/s3 = list("done" = 0)
	spawn(0)
		wall3.start_pickaxe_mining(M1, P1, FALSE)
		s3["done"]++
	spawn(0)
		wall3.start_pickaxe_mining(M2, P2, FALSE)
		s3["done"]++
	spawn(0)
		wall3.start_pickaxe_mining(M3, P3, FALSE)
		s3["done"]++
	while (s3["done"] < 3 && !coop_probe_async_err && world.time - t_trio0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/trio_ticks = world.time - t_trio0
	coop_probe_assert(trio_ticks < pair_ticks && abs(trio_ticks - solo_ticks / 3) <= 2.5, "trio_wall_3x_speedup (trio=[trio_ticks], pair=[pair_ticks], solo=[solo_ticks])")

	// ------------------------------------------------------------
	// 4. Mid-swing helper join -> accelerates remaining fraction
	// ------------------------------------------------------------
	coop_probe_reset_actor(M1, 9, 10)
	coop_probe_reset_actor(M2, 11, 10)
	var/turf/wall4 = coop_probe_make_wall(10, 10)
	var/t_mid0 = world.time
	var/list/s4 = list("done" = 0)
	spawn(0)
		wall4.start_pickaxe_mining(M1, P1, FALSE)
		s4["done"]++
	sleep(round(solo_ticks * 0.4))
	spawn(0)
		wall4.start_pickaxe_mining(M2, P2, FALSE)
		s4["done"]++
	while (s4["done"] < 2 && !coop_probe_async_err && world.time - t_mid0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/mid_ticks = world.time - t_mid0
	coop_probe_assert(mid_ticks > pair_ticks && mid_ticks < solo_ticks - 2, "mid_join_accelerates_remaining (mid=[mid_ticks], pair=[pair_ticks], solo=[solo_ticks])")

	// ------------------------------------------------------------
	// 5. Lead miner steps away mid-mine -> helper inherits owner & chipped progress
	// ------------------------------------------------------------
	coop_probe_reset_actor(M1, 17, 10)
	coop_probe_reset_actor(M2, 19, 10)
	var/turf/wall5 = coop_probe_make_wall(18, 10)
	var/t_leave0 = world.time
	var/list/s5 = list("done" = 0)
	spawn(0)
		wall5.start_pickaxe_mining(M1, P1, FALSE)
		s5["done"]++
	spawn(0)
		wall5.start_pickaxe_mining(M2, P2, FALSE)
		s5["done"]++
	sleep(round(solo_ticks * 0.25))
	// Move lead miner M1 out of reach!
	M1.forceMove(locate(15, 10, 1))
	sleep(2)
	coop_probe_assert(isnull(M1.pickaxe_mining_action), "departed_lead_released")
	coop_probe_assert(!isnull(M2.pickaxe_mining_action) && wall5.pickaxe_mining_owner == M2.pickaxe_mining_action && wall5.mining_in_progress, "helper_inherited_wall_owner")
	while (s5["done"] < 2 && !coop_probe_async_err && world.time - t_leave0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/leave_ticks = world.time - t_leave0
	var/turf/after_wall5 = locate(18, 10, 1)
	coop_probe_assert(!after_wall5.density && leave_ticks < solo_ticks - 2, "helper_retained_chipped_progress_and_finished (leave_ticks=[leave_ticks], solo=[solo_ticks])")

	// ------------------------------------------------------------
	// 6. Deep gallery rock_face on storey -9 (cooperative speedup + steel pickaxe tier sharing on uranium vein)
	// ------------------------------------------------------------
	var/obj/structure/loft/cellar/rock/G_west = rock_storey_open(locate(24, 24, 1), -9)
	var/obj/structure/loft/cellar/rock/G_east = rock_storey_open(locate(26, 24, 1), -9)
	var/obj/structure/loft/cellar/rock/G_north = rock_storey_open(locate(25, 25, 1), -9)
	var/turf/face_solo_turf = locate(25, 26, 1)
	var/obj/structure/rock_face/F_solo = rock_face_make(face_solo_turf, -9)
	F_solo.rubble = TRUE
	F_solo.rock_face_look()
	coop_probe_reset_actor(M1, 25, 25)
	M1.loft_land_on(G_north)
	coop_probe_assert(storey_of(M1) == -9, "m1_on_storey_minus_9")
	var/tf_solo0 = world.time
	coop_probe_assert(F_solo.rock_face_mine(M1, P1), "solo_rock_face_mined")
	var/rf_solo_ticks = world.time - tf_solo0

	// Now cooperative uranium rock_face at (25, 24) on storey -9 between G_west (stone pickaxe) and G_east (steel pickaxe)
	var/turf/face_coop_turf = locate(25, 24, 1)
	var/obj/structure/rock_face/F_coop = rock_face_make(face_coop_turf, -9)
	F_coop.rubble = TRUE
	F_coop.vein = "uranium"
	F_coop.rock_face_look()
	var/mob/living/human/coop_probe/StoneMiner = coop_probe_actor(24, 24, "Stone Miner", /obj/item/weapon/material/pickaxe/stone/fast_probe)
	StoneMiner.loft_land_on(G_west)
	coop_probe_reset_actor(M2, 26, 24)
	M2.loft_land_on(G_east)
	var/obj/item/P_stone = StoneMiner.get_active_hand()
	coop_probe_assert(!is_steel_or_better_pickaxe(P_stone) && is_steel_or_better_pickaxe(P2), "asymmetric_stone_and_steel_picks")
	var/tf_coop0 = world.time
	var/list/s6 = list("done" = 0, "wins" = 0)
	spawn(0)
		if (F_coop.rock_face_mine(StoneMiner, P_stone))
			s6["wins"]++
		s6["done"]++
	spawn(0)
		if (F_coop.rock_face_mine(M2, P2))
			s6["wins"]++
		s6["done"]++
	while (s6["done"] < 2 && !coop_probe_async_err && world.time - tf_coop0 < 250)
		sleep(1)
	coop_probe_check_async()
	var/rf_coop_ticks = world.time - tf_coop0
	coop_probe_assert(s6["wins"] == 1 && rf_coop_ticks < rf_solo_ticks, "coop_rock_face_speedup_and_single_win (coop=[rf_coop_ticks], solo=[rf_solo_ticks], wins=[s6["wins"]])")
	coop_probe_assert(istype(loft_at(face_coop_turf, -9), /obj/structure/loft/cellar/rock), "coop_rock_face_opened_gallery")
	var/obj/item/stack/ore/uranium/U_ore = storey_locate(/obj/item/stack/ore/uranium, face_coop_turf, M2)
	coop_probe_assert(istype(U_ore) && U_ore.amount >= 1, "coop_rock_face_shared_steel_pick_for_uranium")

	// Return M1 and M2 to ground storey (0) for surface/cave floor checks.
	M1.loft_wake_on(0)
	M2.loft_wake_on(0)

	// ------------------------------------------------------------
	// 7. Cooperative quarry_cluster: ~2x speedup & single QUARRY_LOAD deducted
	// ------------------------------------------------------------
	var/turf/q_site = locate(32, 15, 1)
	var/obj/structure/quarry_cluster/QC = new(q_site)
	QC.stone_left = 20
	QC.update_icon()
	coop_probe_reset_actor(M1, 31, 15)
	coop_probe_reset_actor(M2, 33, 15)
	var/tq_solo0 = world.time
	QC.attackby(P1, M1)
	var/q_solo_ticks = world.time - tq_solo0
	coop_probe_assert(QC.stone_left == 15, "solo_quarry_took_5 (left=[QC.stone_left])")
	for (var/obj/item/I in q_site)
		qdel(I)

	coop_probe_reset_actor(M1, 31, 15)
	coop_probe_reset_actor(M2, 33, 15)
	var/tq_coop0 = world.time
	var/list/s7 = list("done" = 0)
	spawn(0)
		QC.attackby(P1, M1)
		s7["done"]++
	spawn(0)
		QC.attackby(P2, M2)
		s7["done"]++
	while (s7["done"] < 2 && !coop_probe_async_err && world.time - tq_coop0 < 200)
		sleep(1)
	coop_probe_check_async()
	var/q_coop_ticks = world.time - tq_coop0
	coop_probe_assert(QC.stone_left == 10 && abs(q_coop_ticks - q_solo_ticks * 0.5) <= 2.5, "coop_quarry_2x_speedup_and_single_load (left=[QC.stone_left], coop=[q_coop_ticks], solo=[q_solo_ticks])")

	// A blocked output spends no stock and credits no helper.
	for (var/obj/item/I in q_site)
		qdel(I)
	for (var/i = 1 to 12) // QUARRY_OUTPUT_STACKS
		new /obj/item/stack/ore/iron(q_site, 1, FALSE)
	coop_probe_reset_actor(M1, 31, 15)
	coop_probe_reset_actor(M2, 33, 15)
	var/list/s7b = list("done" = 0)
	spawn(0)
		QC.attackby(P1, M1)
		s7b["done"]++
	spawn(0)
		QC.attackby(P2, M2)
		s7b["done"]++
	while (s7b["done"] < 2 && !coop_probe_async_err)
		sleep(1)
	coop_probe_check_async()
	coop_probe_assert(QC.stone_left == 10 && !QC.working && isnull(coop_mining_sessions), "blocked_quarry_kept_stock_and_cleaned_up (left=[QC.stone_left])")
	coop_probe_assert(M1.resource_stamina_paid > 0 && M2.resource_stamina_paid > 0, "blocked_quarry_credited_nobody ([M1.resource_stamina_paid], [M2.resource_stamina_paid])")
	coop_probe_assert(M1.stats["strength"][1] == 100 && M2.stats["strength"][1] == 100, "quarry_trains_no_strength")

	// A helper who stepped away or let go of the pick since their last check lends the crew nothing.
	var/turf/seal_turf = locate(32, 18, 1)
	for (var/leaving in list("moved", "dropped", "joined on the last tick"))
		coop_probe_reset_actor(StoneMiner, 31, 18)
		StoneMiner.loft_wake_on(0)
		coop_probe_reset_actor(M2, 33, 18)
		if (P2.loc != M2)
			M2.put_in_active_hand(P2)
		var/datum/pickaxe_mining_action/coop/lead = coop_mining_join("probe:seal", M2, P2, seal_turf, 20)
		var/datum/pickaxe_mining_action/coop/finisher = coop_mining_join("probe:seal", StoneMiner, P_stone, seal_turf, 20)
		coop_probe_assert(lead && finisher && finisher.coop_lead == lead, "seal_crew_joined ([leaving])")
		lead.wait_started = TRUE
		lead.coop_contributed = (leaving == "joined on the last tick") ? 0 : 0.5
		if (leaving == "moved")
			M2.forceMove(locate(36, 18, 1))
		else if (leaving == "dropped")
			M2.drop_from_inventory(P2, get_turf(M2))
		coop_probe_assert(finisher.finish_wait(TRUE), "seal_finisher_won ([leaving])")
		coop_probe_assert(!finisher.crew_has_steel_pick && !finisher.coop_best_tool, "departed_helper_lends_no_pick ([leaving])")
		finisher.reward_helpers("the test rock", FALSE)
		coop_probe_assert(M2.stats["strength"][1] == 100, "departed_helper_not_credited ([leaving])")
		finisher.release()
		lead.wait_started = FALSE
		lead.release()
		coop_probe_assert(isnull(coop_mining_sessions) && !M2.pickaxe_mining_action && !StoneMiner.pickaxe_mining_action, "seal_session_cleaned ([leaving])")
	M2.put_in_active_hand(P2)

	// ------------------------------------------------------------
	// 8. Cooperative mountain_seam_work & lazy session cleanup
	// ------------------------------------------------------------
	var/turf/ms_turf = locate(32, 22, 1)
	coop_probe_assert(mountain_seam_ground(ms_turf), "mountain_seam_ground_valid")
	coop_probe_reset_actor(M1, 31, 22)
	coop_probe_reset_actor(M2, 33, 22)
	var/tms_solo0 = world.time
	coop_probe_assert(mountain_seam_work(M1, P1, ms_turf), "solo_mountain_seam_done")
	var/ms_solo_ticks = world.time - tms_solo0
	for (var/obj/item/I in ms_turf)
		qdel(I)

	coop_probe_reset_actor(M1, 31, 22)
	coop_probe_reset_actor(M2, 33, 22)
	var/tms_coop0 = world.time
	var/list/s8 = list("done" = 0, "wins" = 0)
	spawn(0)
		if (mountain_seam_work(M1, P1, ms_turf))
			s8["wins"]++
		s8["done"]++
	spawn(0)
		if (mountain_seam_work(M2, P2, ms_turf))
			s8["wins"]++
		s8["done"]++
	while (s8["done"] < 2 && !coop_probe_async_err && world.time - tms_coop0 < 250)
		sleep(1)
	coop_probe_check_async()
	var/ms_coop_ticks = world.time - tms_coop0
	coop_probe_assert(s8["wins"] == 1 && abs(ms_coop_ticks - ms_solo_ticks * 0.5) <= 2.5, "coop_mountain_seam_2x_speedup_and_single_win (coop=[ms_coop_ticks], solo=[ms_solo_ticks], wins=[s8["wins"]])")
	coop_probe_assert(isnull(coop_mining_sessions), "coop_mining_sessions_cleaned_to_null")

	return list(
		"ok" = 1,
		"checks" = coop_probe_checks,
		"solo_wall_ticks" = solo_ticks,
		"pair_wall_ticks" = pair_ticks,
		"trio_wall_ticks" = trio_ticks,
		"mid_join_ticks" = mid_ticks,
		"lead_leave_ticks" = leave_ticks,
		"rock_face_solo_ticks" = rf_solo_ticks,
		"rock_face_coop_ticks" = rf_coop_ticks,
		"quarry_solo_ticks" = q_solo_ticks,
		"quarry_coop_ticks" = q_coop_ticks,
		"mountain_seam_solo_ticks" = ms_solo_ticks,
		"mountain_seam_coop_ticks" = ms_coop_ticks
	)

/world/New()
	..()
	spawn(1)
		var/list/receipt
		var/err = null
		try
			receipt = coop_probe_run()
		catch (var/exception/E)
			err = "[E.name]: [E.desc] ([E.file]:[E.line])"
			receipt = list("ok" = 0, "error" = err, "checks" = coop_probe_checks)
		text2file(err ? "FAIL [err]\n" : "PASS\n", "result.txt")
		text2file(json_encode(receipt), "result.json")
		shutdown()
