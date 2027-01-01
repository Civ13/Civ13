// Full-source probe for whole-body motion: the posture handshake, the eased
// fall and stand-up, hit recoil, priorities, the config level and channel
// ownership. Real humans; world.time stays at 0, so the probe moves the
// motion clock itself.
/world
	hub = ""
	visibility = 0
	maxx = 12
	maxy = 12
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/body_motion_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/body_motion_probe/New()
	map = src

/turf/floor/plating/body_motion_probe

/mob/living/human/body_motion_probe
	var/probe_watched = TRUE

/mob/living/human/body_motion_probe/body_motion_watched()
	return probe_watched

// A fall or stand-up is drawn at the end of the tick. The probe never gets there, so it is drawn at once.
/mob/living/human/body_motion_probe/update_posture_transform()
	..()
	human_tile_slides_flush()

var/body_motion_probe_checks = 0

/proc/body_motion_probe_assert(ok, label)
	body_motion_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/body_motion_probe_point(matrix/M, x, y)
	return list(M.a * x + M.b * y + M.c, M.d * x + M.e * y + M.f)

// Clears the running motion as if its time had passed.
/proc/body_motion_probe_idle(mob/living/human/H)
	H.body_motion_until = -100
	H.body_motion_started = -100
	H.body_motion_priority = 0

/proc/body_motion_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	config.death_falls = FALSE // the one old fall; falls of their own are in tests/death_falls
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/body_motion_probe
	map.ordinal_age = 0

	var/mob/living/human/body_motion_probe/H = new(locate(5, 5, 1))
	H.stat = CONSCIOUS
	var/mob/living/human/body_motion_probe/A = new(locate(4, 5, 1))
	A.stat = CONSCIOUS
	body_motion_probe_assert(config.body_motion == BODY_MOTION_FULL, "default_level_full")

	// --- matrices: rotation pivots at the feet ---------------------------------
	var/matrix/rest = H.posture_transform()
	var/list/feet = body_motion_probe_point(body_motion_matrix(rest, 3, 0, 8), 0, -16)
	body_motion_probe_assert(abs(feet[1] - 3) < 0.01 && abs(feet[2] + 16) < 0.01, "feet_stay_put_in_a_lean")
	var/list/head = body_motion_probe_point(body_motion_matrix(rest, 0, 0, 8), 0, 16)
	body_motion_probe_assert(head[1] > 3, "positive_turn_leans_head_east")
	body_motion_probe_assert(body_motion_matrix_same(body_motion_matrix(rest), rest), "empty_key_is_rest")

	// --- first draw snaps; no motion is claimed --------------------------------
	H.body_motion_drawn_turned = null
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until == 0 && body_motion_matrix_same(H.transform, rest), "first_draw_snaps")

	// --- eased fall ------------------------------------------------------------
	H.lying = TRUE
	var/matrix/lying_rest = H.posture_transform()
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until == world.time + 4 && H.body_motion_priority == BODY_MOTION_PRIORITY_POSTURE, "fall_claims_4ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, lying_rest), "fall_ends_lying")
	// A redraw mid-fall leaves the running motion alone.
	H.update_icons()
	body_motion_probe_assert(H.body_motion_until == world.time + 4 && body_motion_matrix_same(H.transform, lying_rest), "redraw_keeps_fall")

	// --- recoil while lying only shifts ----------------------------------------
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_recoil(A) && body_motion_matrix_same(H.transform, lying_rest), "lying_recoil_returns_to_rest")

	// --- eased stand-up --------------------------------------------------------
	body_motion_probe_idle(H)
	H.lying = FALSE
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until == world.time + 6 && body_motion_matrix_same(H.transform, rest), "stand_up_claims_6ds")
	// A posture change during a stand-up re-aims it at once.
	H.lying = TRUE
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until == world.time + 4 && body_motion_matrix_same(H.transform, lying_rest), "fall_interrupts_stand")
	H.lying = FALSE
	H.update_posture_transform()
	body_motion_probe_idle(H)

	// --- hit recoil ------------------------------------------------------------
	body_motion_probe_assert(H.body_motion_recoil(A), "recoil_plays")
	body_motion_probe_assert(H.body_motion_until == world.time + 3 && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "recoil_claims_3ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "recoil_ends_at_rest")
	body_motion_probe_assert(!H.body_motion_recoil(H), "no_recoil_from_self")
	// A lower priority motion waits; posture still plays over combat.
	H.body_motion_priority = BODY_MOTION_PRIORITY_POSTURE
	body_motion_probe_assert(!H.body_motion_recoil(A), "recoil_waits_for_posture")
	body_motion_probe_idle(H)
	// The gap between two starts.
	H.body_motion_until = world.time - 1
	H.body_motion_started = world.time - 1
	H.body_motion_priority = BODY_MOTION_PRIORITY_COMBAT
	body_motion_probe_assert(!H.body_motion_recoil(A), "min_gap_between_motions")
	body_motion_probe_idle(H)

	// --- lying down on purpose lowers slowly ------------------------------------
	H.resting = TRUE
	H.lying = TRUE
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until == world.time + 6 && body_motion_matrix_same(H.transform, H.posture_transform()), "rest_lies_down_6ds")
	body_motion_probe_idle(H)
	H.resting = FALSE
	H.lying = FALSE
	H.update_posture_transform()
	body_motion_probe_idle(H)

	// --- work strikes on the tool tick ----------------------------------------------
	var/turf/east_turf = locate(6, 5, 1)
	body_motion_probe_assert(H.body_motion_work(east_turf) && H.body_motion_until == world.time + 5 && H.body_motion_priority == BODY_MOTION_PRIORITY_LOW, "work_strike_5ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "work_ends_at_rest")
	// The next tick, 5 ds later, starts the next strike.
	H.body_motion_started = world.time - 5
	H.body_motion_until = world.time
	body_motion_probe_assert(H.body_motion_work(east_turf), "work_repeats_each_tick")
	// A hit cuts in over work; work never cuts in over a hit.
	H.body_motion_started = -100
	body_motion_probe_assert(H.body_motion_recoil(A), "recoil_over_work")
	H.body_motion_started = -100
	body_motion_probe_assert(!H.body_motion_work(east_turf), "work_waits_for_recoil")
	body_motion_probe_idle(H)

	// --- sitting and emotes -----------------------------------------------------
	body_motion_probe_assert(H.body_motion_settle() && H.body_motion_until == world.time + 3, "seat_settle_3ds")
	body_motion_probe_idle(H)
	var/list/emote_times = list("nod" = 4, "shake" = 4, "bow" = 6, "shrug" = 4, "wave" = 5, "salute" = 6)
	for (var/act in emote_times)
		body_motion_probe_assert(H.body_motion_emote(act) && H.body_motion_until == world.time + emote_times[act], "emote_[act]")
		body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "emote_[act]_ends_at_rest")
		body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_emote("smile"), "text_emotes_stay_still")
	H.lying = TRUE
	H.update_posture_transform()
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_emote("nod") && !H.body_motion_work(east_turf), "no_gestures_lying")
	H.lying = FALSE
	H.update_posture_transform()
	body_motion_probe_idle(H)

	// --- swings, parries and reflexes -------------------------------------------
	var/obj/item/weapon/material/sword/arabsword/blade = new(H.loc)
	var/obj/item/weapon/material/hatchet/club_like = new(H.loc)
	club_like.edge = FALSE
	club_like.sharp = FALSE
	club_like.force = 10
	var/obj/item/weapon/material/hatchet/pointy = new(H.loc)
	pointy.edge = FALSE
	pointy.sharp = TRUE
	body_motion_probe_assert(H.body_motion_swing(east_turf, blade) && H.body_motion_until == world.time + 4 && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "edged_swing_rolls_4ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "swing_ends_at_rest")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_swing(east_turf, club_like) && H.body_motion_until == world.time + 4, "blunt_swing_4ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(body_motion_blunt(club_like) && !body_motion_blunt(blade) && !body_motion_blunt(pointy), "blunt_classes")
	body_motion_probe_assert(H.body_motion_recoil(A, 1) && H.body_motion_until == world.time + 4 && body_motion_matrix_same(H.transform, rest), "blunt_recoil_waits_1ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_swing(east_turf, pointy), "thrust_keeps_plain_lunge")
	body_motion_probe_assert(!H.body_motion_swing(locate(5, 6, 1), blade), "north_swing_no_roll")
	body_motion_probe_assert(!H.body_motion_swing(east_turf, null), "unarmed_keeps_plain_lunge")
	body_motion_probe_assert(H.body_motion_parry(A) && H.body_motion_until == world.time + 3, "parry_3ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_slip(A) && H.body_motion_until == world.time + 3, "slip_3ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_sprawl(A) && H.body_motion_until == world.time + 4, "sprawl_4ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_stance_set() && H.body_motion_until == world.time + 3, "stance_set_3ds")
	body_motion_probe_idle(H)
	qdel(blade)
	qdel(club_like)
	qdel(pointy)

	// --- swimming ---------------------------------------------------------------
	body_motion_probe_assert(H.body_motion_swim_stroke() && H.body_motion_until == world.time + 5 && H.body_motion_priority == BODY_MOTION_PRIORITY_LOW, "swim_stroke_5ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "swim_stroke_ends_at_rest")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_swim_stroke(), "swim_stroke_at_most_every_12ds")
	H.body_motion_stroke_next = 0
	body_motion_probe_assert(H.body_motion_sink() && H.body_motion_until == world.time + 10 && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "sink_holds_10ds")
	H.body_motion_started = -100
	body_motion_probe_assert(!H.body_motion_struggle(), "struggle_waits_for_sink")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_struggle() && H.body_motion_until == world.time + 6, "struggle_6ds")
	body_motion_probe_idle(H)

	// --- walking, running and sprinting stay flat -------------------------------
	var/stride_started = H.body_motion_started
	H.m_intent = "walk"
	body_motion_probe_assert(!H.body_motion_stride() && body_motion_matrix_same(H.transform, rest), "walk_does_not_bounce")
	H.m_intent = "run"
	body_motion_probe_assert(!H.body_motion_stride() && body_motion_matrix_same(H.transform, rest), "run_does_not_bounce")
	H.sprinting = TRUE
	body_motion_probe_assert(!H.body_motion_stride() && body_motion_matrix_same(H.transform, rest), "sprint_does_not_bounce")
	H.sprinting = FALSE
	// Wading, like dry ground, no longer moves the body on a step.
	var/turf/home = H.loc
	var/turf/shallows = new /turf/floor/beach/water(locate(7, 7, 1))
	H.loc = shallows
	H.m_intent = "walk"
	body_motion_probe_assert(!H.body_motion_stride(), "wading_walk_does_not_sink")
	H.m_intent = "run"
	body_motion_probe_assert(!H.body_motion_stride(), "wading_run_does_not_sink")
	H.loc = home
	body_motion_probe_assert(H.body_motion_started == stride_started && world.time >= H.body_motion_until, "plain_steps_claim_no_motion")
	H.m_intent = "stealth"
	body_motion_probe_assert(H.body_motion_stride() && H.body_motion_priority == BODY_MOTION_PRIORITY_STRIDE, "sneaking_crouches")
	body_motion_probe_assert(!H.body_motion_stride(), "one_step_motion_at_a_time")
	// Anything else cuts in over a step motion, even straight after it starts.
	body_motion_probe_assert(H.body_motion_recoil(A), "recoil_over_step_motion")
	body_motion_probe_idle(H)
	var/turf/ice = new /turf/floor/beach/water/ice(locate(7, 8, 1))
	H.loc = ice
	body_motion_probe_assert(!H.body_motion_stride(), "ice_glides_flat")
	H.loc = home
	H.m_intent = "walk"
	H.prone = TRUE
	body_motion_probe_assert(!H.body_motion_stride(), "no_bounce_prone")
	H.prone = FALSE
	body_motion_probe_idle(H)

	// --- climbing ---------------------------------------------------------------
	var/climb_start = H.body_motion_climb(TRUE, 30)
	body_motion_probe_assert(climb_start && climb_start == H.body_motion_serial && H.body_motion_until == world.time + 30, "climb_pulls_cover_the_wait")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "climb_ends_at_rest")
	body_motion_probe_assert(H.body_motion_stop(climb_start) && H.body_motion_until == world.time + 1 && body_motion_matrix_same(H.transform, rest), "climb_stops_in_1ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_climb(FALSE, 7) && H.body_motion_until == world.time + 10, "short_climb_one_pull")
	// A hit during the climb owns the body: stopping the climb leaves it alone.
	var/old_climb = H.body_motion_serial
	H.body_motion_started = -100
	body_motion_probe_assert(H.body_motion_recoil(A), "recoil_over_climb")
	body_motion_probe_assert(!H.body_motion_stop(old_climb) && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "stop_leaves_other_motion")
	body_motion_probe_idle(H)

	// --- actions: firing, throwing, shoves, stooping, kneeling -----------------
	var/turf/east_tile = locate(6, 5, 1)
	body_motion_probe_assert(H.body_motion_fire(east_tile, null) && H.body_motion_until == world.time + 3 && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "fire_kick_3ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "fire_ends_at_rest")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_throw(east_tile) && H.body_motion_until == world.time + 4, "throw_4ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_knockback(A) && H.body_motion_until == world.time + 5, "shove_knockback_5ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_knockback(H) && !H.body_motion_knockback(null), "no_knockback_without_shover")

	// --- a turned map: a push east goes up the screen with east at the top ------
	var/list/drive = list(3, 0, 6, 1, 1, LINEAR_EASING, 0.96)
	body_motion_probe_assert(body_motion_matrix_same(body_motion_key(rest, drive, EAST), body_motion_matrix(rest, 3, 0, 6)), "key_goes_east")
	body_motion_probe_assert(body_motion_matrix_same(body_motion_key(rest, drive, turn(EAST, 90)), body_motion_matrix(rest, 0, 3, 0, 0.96)), "key_goes_up_a_quarter_turned")
	body_motion_probe_assert(body_motion_matrix_same(body_motion_key(rest, drive, 0), body_motion_matrix(rest, 0, 0, 0, 0.96)), "key_goes_nowhere")
	var/obj/effect/dance_rig/first = H.limbs()
	var/obj/effect/dance_rig/turned_rig = first ? first.seen_from(90) : null
	body_motion_probe_assert(turned_rig && turned_rig != first && turned_rig.by == 90, "turned_view_has_its_rig")
	if (turned_rig && turned_rig != first)
		body_motion_probe_assert(H.body_motion_recoil(A) && turned_rig.lean_until == world.time + 3 && !first.lean_until, "recoil_leans_turned_view")
		body_motion_probe_assert(body_motion_matrix_same(turned_rig.transform, matrix()), "turned_view_lean_ends_straight")
		H.body_motion_claim(BODY_MOTION_PRIORITY_POSTURE, 1, rest)
		body_motion_probe_assert(!turned_rig.lean_until, "new_motion_ends_turned_view_lean")
		body_motion_probe_idle(H)
		body_motion_probe_assert(H.body_motion_knockback(A) && turned_rig.lean_until == world.time + 5, "shove_leans_turned_view")
		body_motion_probe_idle(H)
	if (first)
		qdel(first)
	// --- blows: every weapon that names its own has one the core knows, with one hand and with both ---
	for (var/path in typesof(/obj/item))
		var/obj/item/weapon_type = path
		var/strike = initial(weapon_type.limb_strike)
		if (!strike)
			continue
		var/one_hand = strike == "thrust both" ? "overhand" : replacetext(strike, " both", "")
		for (var/way in list(EAST, SOUTH, NORTH))
			body_motion_probe_assert(length(limb_act_moves(strike, way, FALSE)) && length(limb_act_moves(one_hand, way, FALSE)), "[path]_blow_[strike]")
	var/list/blows = list(
		/obj/item/weapon/material/sword/zweihander = "great cut both",
		/obj/item/weapon/material/sword/sabre = "rising cut",
		/obj/item/weapon/material/sword/rapier = "lunge",
		/obj/item/weapon/material/sword/armingsword = "slash",
		/obj/item/weapon/material/hatchet/battleaxe = "cleave both",
		/obj/item/weapon/material/spear/halberd = "hook both",
		/obj/item/weapon/material/spear/dory = "thrust both",
		/obj/item/weapon/melee/classic_baton = "rap",
		/obj/item/weapon/melee/classic_baton/whip = "crack",
		/obj/item/weapon/material/kitchen/utensil/knife = "stab",
	)
	for (var/path in blows)
		var/obj/item/weapon = new path(null)
		var/blow = H.limb_blow(weapon)
		body_motion_probe_assert(blow == blows[path], "[path]_strikes_[blow]")
		qdel(weapon)
	var/obj/item/weapon/material/sword/zweihander/styled = new(null)
	styled.atk_mode = BASH
	body_motion_probe_assert(H.limb_blow(styled) == "bash", "bash_style_bashes")
	styled.atk_mode = STAB
	body_motion_probe_assert(H.limb_blow(styled) == "thrust", "stab_style_thrusts")
	qdel(styled)
	body_motion_probe_assert(H.body_motion_stoop(east_tile) && H.body_motion_until == world.time + 4 && H.body_motion_priority == BODY_MOTION_PRIORITY_LOW, "stoop_4ds")
	body_motion_probe_idle(H)
	var/kneel = H.body_motion_kneel(A, 20)
	body_motion_probe_assert(kneel && kneel == H.body_motion_serial && H.body_motion_until == world.time + 26, "kneel_holds_for_treatment")
	body_motion_probe_assert(H.body_motion_stop(kneel, 3) && H.body_motion_until == world.time + 3 && body_motion_matrix_same(H.transform, rest), "kneel_rises_in_3ds")
	body_motion_probe_idle(H)
	H.may_do_mob = FALSE
	body_motion_probe_assert(!H.body_motion_kneel(A, 20), "no_kneel_during_another_wait")
	H.may_do_mob = TRUE
	// A shove lands over a stoop; a stoop never cuts a shove.
	H.body_motion_stoop(east_tile)
	H.body_motion_started = -100
	body_motion_probe_assert(H.body_motion_knockback(A), "shove_cuts_stoop")
	H.body_motion_started = -100
	body_motion_probe_assert(!H.body_motion_stoop(east_tile), "stoop_waits_for_shove")
	body_motion_probe_idle(H)

	// --- jumps, shocks, coughs, drinking and casting -----------------------------
	body_motion_probe_assert(H.body_motion_jump() && H.body_motion_until == world.time + 7 && H.body_motion_priority == BODY_MOTION_PRIORITY_COMBAT, "jump_7ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, rest), "jump_lands_at_rest")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_jolt() && H.body_motion_until == world.time + 4, "jolt_4ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_emote("cough") && H.body_motion_until == world.time + 5, "cough_5ds")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_emote("sneeze") && H.body_motion_until == world.time + 5, "sneeze_5ds")
	body_motion_probe_idle(H)
	var/sip = H.body_motion_kneel(east_tile, 50, BODY_MOTION_FULL)
	body_motion_probe_assert(sip && H.body_motion_until == world.time + 56, "drink_kneel_holds")
	H.body_motion_stop(sip, 3)
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_throw(east_tile, BODY_MOTION_FULL), "cast_plays_the_throw")
	body_motion_probe_idle(H)

	// --- crawling and sneaking -------------------------------------------------
	body_motion_probe_assert(!H.body_motion_crawl(12), "no_crawl_standing")
	H.prone = TRUE
	H.dir = EAST
	var/matrix/prone_rest = H.posture_transform()
	H.body_motion_drawn_turned = TRUE
	body_motion_probe_assert(H.body_motion_crawl(12) && H.body_motion_until == world.time + 12, "crawl_two_pulls_over_12ds")
	body_motion_probe_assert(body_motion_matrix_same(H.transform, prone_rest), "crawl_ends_prone")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_crawl(3) && H.body_motion_until == world.time + 6, "short_crawl_one_pull")
	body_motion_probe_idle(H)
	H.prone = FALSE
	H.dir = SOUTH
	H.transform = rest
	H.body_motion_drawn_turned = FALSE
	H.m_intent = "stealth"
	body_motion_probe_assert(H.body_motion_stride() && H.body_motion_until == world.time + 7, "stealth_crouch_7ds")
	body_motion_probe_idle(H)
	H.m_intent = "walk"

	// --- hauling a heavy load --------------------------------------------------
	H.m_intent = "walk"
	H.pulling = A
	body_motion_probe_assert(H.body_motion_haul_dir() == EAST, "haul_leans_away_from_load")
	body_motion_probe_assert(H.body_motion_stride() && H.body_motion_until == world.time + 7, "haul_heave_7ds")
	body_motion_probe_idle(H)
	var/obj/structure/light_load = new(locate(4, 5, 1))
	H.pulling = light_load
	body_motion_probe_assert(!H.body_motion_haul_dir(), "light_load_no_heave")
	body_motion_probe_assert(!H.body_motion_stride(), "light_load_no_bounce")
	H.pulling = null
	qdel(light_load)

	// --- unwatched bodies snap -------------------------------------------------
	H.probe_watched = FALSE
	body_motion_probe_assert(!H.body_motion_recoil(A), "unwatched_no_recoil")
	H.lying = TRUE
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until <= 0 && body_motion_matrix_same(H.transform, H.posture_transform()), "unwatched_fall_snaps")
	H.lying = FALSE
	H.update_posture_transform()
	H.probe_watched = TRUE

	// --- config levels ---------------------------------------------------------
	config.body_motion = BODY_MOTION_REDUCED
	body_motion_probe_assert(H.body_motion_recoil(A), "reduced_keeps_recoil")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_work(locate(6, 5, 1)) && !H.body_motion_emote("nod") && !H.body_motion_settle(), "reduced_drops_work_emotes_seats")
	body_motion_probe_assert(!H.body_motion_stance_set(), "reduced_drops_stance_set")
	body_motion_probe_assert(H.body_motion_parry(A), "reduced_keeps_parry")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_climb(TRUE, 30) && !H.body_motion_swim_stroke() && !H.body_motion_stride(), "reduced_drops_climb_and_stroke")
	body_motion_probe_assert(H.body_motion_sink(), "reduced_keeps_sink")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_struggle(), "reduced_keeps_struggle")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_fire(locate(6, 5, 1), null), "reduced_keeps_fire")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_throw(locate(6, 5, 1)), "reduced_keeps_throw")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_knockback(A), "reduced_keeps_shove")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_stoop(locate(6, 5, 1)), "reduced_drops_stoop")
	H.prone = TRUE
	body_motion_probe_assert(!H.body_motion_crawl(12), "reduced_drops_crawl")
	H.prone = FALSE
	H.m_intent = "stealth"
	body_motion_probe_assert(!H.body_motion_stride(), "reduced_drops_stealth")
	H.m_intent = "walk"
	body_motion_probe_assert(H.body_motion_jump(), "reduced_keeps_jump")
	body_motion_probe_idle(H)
	body_motion_probe_assert(H.body_motion_jolt(), "reduced_keeps_jolt")
	body_motion_probe_idle(H)
	body_motion_probe_assert(!H.body_motion_emote("cough") && !H.body_motion_kneel(A, 50, BODY_MOTION_FULL) && !H.body_motion_throw(A, BODY_MOTION_FULL), "reduced_drops_cough_drink_cast")
	var/reduced_kneel = H.body_motion_kneel(A, 10)
	body_motion_probe_assert(reduced_kneel, "reduced_keeps_kneel")
	H.body_motion_stop(reduced_kneel, 3)
	body_motion_probe_idle(H)
	H.pulling = A
	body_motion_probe_assert(H.body_motion_stride(), "reduced_keeps_haul")
	H.pulling = null
	body_motion_probe_idle(H)
	config.body_motion = BODY_MOTION_OFF
	body_motion_probe_assert(!H.body_motion_recoil(A), "off_no_recoil")
	H.lying = TRUE
	H.update_posture_transform()
	body_motion_probe_assert(H.body_motion_until <= 0 && body_motion_matrix_same(H.transform, H.posture_transform()), "off_fall_snaps")
	H.lying = FALSE
	H.update_posture_transform()
	config.body_motion = BODY_MOTION_FULL

	// --- dead bodies don't recoil ----------------------------------------------
	H.stat = DEAD
	body_motion_probe_assert(!H.body_motion_recoil(A), "dead_no_recoil")
	H.stat = CONSCIOUS

	// --- channel ownership: owners' offsets survive every motion ---------------
	body_motion_probe_assert(!H.pixel_x && !H.pixel_y && !H.pixel_w && !H.pixel_z, "pixel_channels_untouched")
	H.pixel_x = 3
	H.pixel_y = -2
	H.pixel_w = 5
	H.pixel_z = -4
	var/list/owned_motions = list("recoil", "work", "emote", "swing", "parry", "stride", "climb", "sink", "fire", "throw", "shove", "stoop", "kneel", "jump", "jolt")
	for (var/kind in owned_motions)
		body_motion_probe_idle(H)
		H.body_motion_stroke_next = 0
		switch (kind)
			if ("recoil")
				H.body_motion_recoil(A)
			if ("work")
				H.body_motion_work(locate(6, 5, 1))
			if ("emote")
				H.body_motion_emote("bow")
			if ("swing")
				H.body_motion_swing(locate(6, 5, 1), null)
			if ("parry")
				H.body_motion_parry(A)
			if ("stride")
				H.m_intent = "stealth"
				H.body_motion_stride()
				H.m_intent = "walk"
			if ("climb")
				H.body_motion_stop(H.body_motion_climb(TRUE, 20))
			if ("sink")
				H.body_motion_sink()
			if ("fire")
				H.body_motion_fire(locate(6, 5, 1), null)
			if ("throw")
				H.body_motion_throw(locate(6, 5, 1))
			if ("shove")
				H.body_motion_knockback(A)
			if ("stoop")
				H.body_motion_stoop(locate(6, 5, 1))
			if ("kneel")
				H.body_motion_stop(H.body_motion_kneel(A, 10), 3)
			if ("jump")
				H.body_motion_jump()
			if ("jolt")
				H.body_motion_jolt()
		body_motion_probe_assert(H.pixel_x == 3 && H.pixel_y == -2 && H.pixel_w == 5 && H.pixel_z == -4, "pixel_offsets_kept_[kind]")
	body_motion_probe_idle(H)
	H.pixel_x = 0
	H.pixel_y = 0
	H.pixel_w = 0
	H.pixel_z = 0

// Exports a dressed body and the motion keys for tests/body_motion/render.py.
/proc/body_motion_probe_flat(mob/living/human/H, direction)
	var/icon/flat = icon(H.stand_icon, dir = direction)
	for (var/image/I in H.overlays_standing)
		if (!I || !I.icon)
			continue
		var/icon/O = icon(I.icon, I.icon_state, direction)
		flat.Blend(O, ICON_OVERLAY, 1 + I.pixel_x, 1 + I.pixel_y)
		for (var/image/sub in I.overlays)
			if (sub.icon)
				flat.Blend(icon(sub.icon, sub.icon_state, direction), ICON_OVERLAY)
	return flat

// A preview file the render needs; a failed write fails the probe.
/proc/body_motion_probe_write(icon/I, name)
	if (!fcopy(I, name) || !fexists(name))
		throw EXCEPTION("render export failed: [name]")

/proc/body_motion_probe_keys(matrix/M)
	return list(M.a, M.b, M.c, M.d, M.e, M.f)

/proc/body_motion_probe_render()
	var/mob/living/human/body_motion_probe/D = new(locate(8, 8, 1))
	D.stat = CONSCIOUS
	D.h_style = "Short Hair"
	D.equip_to_slot_or_del(new /obj/item/clothing/under/medieval(D), slot_w_uniform)
	D.equip_to_slot_or_del(new /obj/item/clothing/shoes/medieval(D), slot_shoes)
	D.equip_to_slot_or_del(new /obj/item/clothing/head/helmet/medieval/coif_helmet(D), slot_head)
	D.equip_to_slot_or_del(new /obj/item/weapon/material/sword/arabsword(D), slot_r_hand)
	D.update_hair(0)
	D.regenerate_icons()
	for (var/direction in list(SOUTH, NORTH, EAST, WEST))
		body_motion_probe_write(body_motion_probe_flat(D, direction), "render_[direction].png")
	var/obj/item/weapon/material/hatchet/axe = new(D.loc)
	body_motion_probe_write(icon(axe.icon, axe.icon_state, SOUTH), "render_tool.png")
	var/obj/structure/wild/rock/stone = new(locate(9, 9, 1))
	body_motion_probe_write(icon(stone.icon, stone.icon_state, SOUTH), "render_rock.png")
	var/matrix/stand = D.posture_transform()
	D.lying = TRUE
	var/matrix/lie = D.posture_transform()
	D.lying = FALSE
	var/list/keys = list(
		"stand" = body_motion_probe_keys(stand),
		"lying" = body_motion_probe_keys(lie),
		"fall_settle" = body_motion_probe_keys(body_motion_matrix(lie, 0, -1)),
		"fall_lean" = body_motion_probe_keys(body_motion_matrix(stand, 0, 0, 45)),
		"stand_lean" = body_motion_probe_keys(body_motion_matrix(stand, 0, 0, 45)),
		"recoil_east" = body_motion_probe_keys(body_motion_matrix(stand, 3, 0, 8)),
		"recoil_south" = body_motion_probe_keys(body_motion_matrix(stand, 0, -3)),
		"swim_dip" = body_motion_probe_keys(body_motion_matrix(stand, 0, -1)),
		"sink" = body_motion_probe_keys(body_motion_matrix(stand, 0, -3)),
		"climb_up" = body_motion_probe_keys(body_motion_matrix(stand, 0, 1)),
		"fire_east" = body_motion_probe_keys(body_motion_matrix(stand, -2, 0, -5)),
		"throw_east" = body_motion_probe_keys(body_motion_matrix(stand, 3, 0, 6)),
		"shove_east" = body_motion_probe_keys(body_motion_matrix(stand, 4, 0, 10)),
		"stoop_east" = body_motion_probe_keys(body_motion_matrix(stand, 1, 0, 0, 0.88)),
		"kneel_east" = body_motion_probe_keys(body_motion_matrix(stand, 1, 0, 0, 0.8)),
		"haul_east" = body_motion_probe_keys(body_motion_matrix(stand, 0, 0, 8)),
		"jump_crouch" = body_motion_probe_keys(body_motion_matrix(stand, 0, -1, 0, 0.86)),
		"jump_peak" = body_motion_probe_keys(body_motion_matrix(stand, 0, 4)),
		"sneeze_east" = body_motion_probe_keys(body_motion_matrix(stand, 2, 0, 8, 0.94)),
		"stealth_low" = body_motion_probe_keys(body_motion_matrix(stand, 0, -1, 0, 0.92)),
		"crawl_pull" = body_motion_probe_keys(body_motion_matrix(lie, 1, 1)))
	if (!text2file(json_encode(keys), "keys.json"))
		throw EXCEPTION("render export failed: keys.json")

// Whether a leg and a shirt seen at an angle have the colours of one picture only: the front's or back's at 45 degrees,
// and otherwise the nearer one's. With half of them from each, people seemed to have three legs and two collars.
/proc/body_motion_probe_one_picture(datum/limb_outfit/outfit)
	. = TRUE
	var/list/kept = outfit.pixels
	outfit.pixels = list()
	var/list/shown_at = list("22.5" = "#cc0000", "45" = "#cc0000", "67.5" = "#0000cc")
	for (var/part in list("r_thigh", "torso"))
		var/list/front = list()
		var/list/side = list()
		for (var/y = 1 to outfit.joints.icon_size)
			front += list(y == 9 ? list(12, 19, "#cc0000", "#cc0000", "#cc0000", "#cc0000", "#cc0000", "#cc0000", "#cc0000", "#cc0000") : null)
			side += list(y == 9 ? list(13, 18, "#0000cc", "#0000cc", "#0000cc", "#0000cc", "#0000cc", "#0000cc") : null)
		outfit.pixels["[part] [SOUTH]"] = front
		outfit.pixels["[part] [EAST]"] = side
		for (var/degrees in list(22.5, 45, 67.5))
			var/icon/turned = outfit.between_picture(part, SOUTH, EAST, degrees)
			var/seen = 0
			for (var/x = 1 to outfit.joints.icon_size)
				var/colour = turned.GetPixel(x, 9)
				if (!colour)
					continue
				seen++
				if (colour != shown_at["[degrees]"])
					. = FALSE
			if (seen < 6 || seen > 9)
				. = FALSE
	outfit.pixels = kept

// Somebody seen from between two quarters (free_view/angled.dm). The pictures are made at once here. It runs last: making
// them takes a few ticks, in which the people above would get icons and limbs of their own.
/proc/body_motion_probe_angled()
	var/mob/living/human/body_motion_probe/A = new(locate(6, 5, 1))
	var/mob/living/human/body_motion_probe/V = new(locate(7, 5, 1))
	V.stat = CONSCIOUS
	V.h_style = "Short Hair"
	V.equip_to_slot_or_del(new /obj/item/clothing/under/medieval(V), slot_w_uniform)
	V.update_hair(0)
	V.regenerate_icons()
	var/datum/core_hooks/hooks = core_hooks()
	var/datum/limb_joints/joints = hooks.limb_joints(V)
	var/datum/limb_state/looks = hooks.limb_state(V)
	var/datum/limb_outfit/outfit = limb_outfit_of(looks, joints.over_hands(looks.skirts), hooks.limb_mask_icon(V), joints, joints.hem_of(looks.skirts))
	body_motion_probe_assert(outfit && (outfit.icon || outfit.cut()), "outfit_is_cut")
	outfit.cut_between(22.5)
	outfit.between["22.5"][2] = 0
	body_motion_probe_assert(body_motion_probe_one_picture(outfit), "turned_limbs_take_their_colours_from_one_picture")
	V.set_dir(SOUTH)
	var/seen_as = V.creature_depth_between(22.5, 0, "probe")
	var/obj/effect/limb_still/still = length(V.limb_stills) ? V.limb_stills[1] : null
	body_motion_probe_assert(seen_as && still && still.render_target == seen_as && still.icon_state == "whole-[SOUTH]", "standing_is_seen_at_an_angle")
	V.set_dir(EAST)
	body_motion_probe_assert(still.icon_state == "whole-[EAST]", "turning_on_the_spot_shows_at_an_angle")
	var/obj/effect/dance_rig/first = V.limbs()
	seen_as = V.creature_depth_between(22.5, 0, "probe")
	var/obj/effect/limb_between/angled = length(first.betweens) ? first.betweens[1] : null
	body_motion_probe_assert(seen_as && angled && angled.render_target == seen_as && !length(V.limb_stills), "moving_limbs_are_seen_at_an_angle")
	body_motion_probe_idle(V)
	body_motion_probe_assert(V.body_motion_recoil(A) && angled.lean_until == world.time + 3, "recoil_leans_view_at_an_angle")
	V.body_motion_claim(BODY_MOTION_PRIORITY_POSTURE, 1, V.posture_transform())
	body_motion_probe_assert(!angled.lean_until, "new_motion_ends_lean_at_an_angle")
	body_motion_probe_idle(V)
	V.lying = TRUE
	body_motion_probe_assert(!V.creature_depth_between(22.5, 0, "probe"), "lying_keeps_the_quarter")
	V.lying = FALSE
	// Buckled sitter without a dance_rig still renders via between-quarter view/still.
	qdel(first)
	var/obj/structure/bed/chair/wood/probe_chair = new(locate(7, 5, 1))
	V.buckled = probe_chair
	seen_as = V.creature_depth_between(22.5, 0, "probe")
	body_motion_probe_assert(seen_as && length(V.limb_stills), "seated_idle_is_seen_at_an_angle")
	// Bed-lying mob passes the between-quarter gate (flat orientation handled in free_view).
	var/obj/structure/bed/wood/probe_bed = new(locate(7, 5, 1))
	V.buckled = probe_bed
	V.lying = TRUE
	seen_as = V.creature_depth_between(22.5, 0, "probe")
	body_motion_probe_assert(seen_as && length(V.limb_stills), "bed_lying_is_seen_at_an_angle")
	V.lying = FALSE
	V.buckled = null
	qdel(probe_bed)
	qdel(probe_chair)
	// Who dances in a group routine is drawn on their own tile in a turned view: their place in the group would not turn with the floor.
	var/could = V.limbs_can_direct()
	var/obj/effect/dance_rig/group_rig = V.limbs()
	group_rig.crew = new /datum/dance_crew
	group_rig.mode = LIMBS_DANCE
	body_motion_probe_assert(could && !V.limbs_can_direct(), "group_dancer_is_not_drawn_directly")
	group_rig.leave_group()
	body_motion_probe_assert(V.limbs_can_direct(), "and_is_again_after_leaving_the_group")
	qdel(group_rig)
	// tune-bearing rig stays direct_vis eligible with insert_before anchor on music pieces.
	var/obj/item/shamisen/era/guitar/electric/probe_guitar = new(V)
	V.put_in_hands(probe_guitar)
	first = V.limbs()
	first.cut_up = TRUE
	first.to_direct(TRUE)
	V.limb_music = "strings"
	V.limb_music_from = probe_guitar
	first.mode = LIMBS_MUSIC
	first.facing = NORTH
	first.place_music()
	var/obj/effect/limb_piece/tune_p = first.pieces["tune"]
	body_motion_probe_assert(first.direct_vis && tune_p && tune_p.alpha == 255 && tune_p.insert_before == "FIRST", "guitar_north_direct_vis_behind_body")
	first.facing = EAST
	first.place_music()
	body_motion_probe_assert(first.direct_vis && tune_p.insert_before == "r_upper", "guitar_east_direct_vis_before_r_upper")
	first.facing = WEST
	first.place_music()
	body_motion_probe_assert(first.direct_vis && tune_p.insert_before == "l_upper", "guitar_west_direct_vis_before_l_upper")
	first.facing = SOUTH
	first.place_music()
	body_motion_probe_assert(first.direct_vis && (tune_p.insert_before in list("r_upper", "l_upper", "r_fore", "l_fore")), "guitar_south_direct_vis_before_arms")
	V.limb_music = null
	V.limb_music_from = null
	qdel(first)
	qdel(probe_guitar)
	qdel(V)

/// Returns the steps of a dance for somebody who faces way.
/proc/body_motion_probe_dance(mob/living/human/H, dance, way)
	H.set_dir(way)
	var/obj/effect/dance_rig/R = H.limbs()
	R.home = way
	return dance_steps(dance, R)

/// Dances written twice, side on and from the front: every way round has the same moves in the same time, and a step aside goes the way the dancer faces.
/proc/body_motion_probe_dances()
	var/mob/living/human/body_motion_probe/D = new(locate(9, 5, 1))
	for (var/dance in dance_hit_names())
		body_motion_probe_assert((dance in dance_names()) && (dance in dance_free_hands()) && (dance in dance_own_way()), "[dance]_is_listed")
		var/list/south = body_motion_probe_dance(D, dance, SOUTH)
		for (var/way in list(SOUTH, NORTH, EAST, WEST))
			var/list/steps = body_motion_probe_dance(D, dance, way)
			var/beats = 0
			var/facing = 0
			for (var/list/move in steps)
				beats += move[1]
				facing = move[3] || facing
			body_motion_probe_assert(steps.len == south.len && steps[1][3] == way && facing == way, "[dance]_[way]_same_moves_and_faces_its_own_way")
			body_motion_probe_assert(abs(beats - (dance == "dougie" ? 16 : 32)) < 0.01, "[dance]_[way]_whole_bars")
	// To the right first: left on the screen facing the viewer, right facing away, down facing east and up facing west.
	body_motion_probe_assert(body_motion_probe_dance(D, "dougie", SOUTH)[1][4]["x"] < 0 && body_motion_probe_dance(D, "dougie", NORTH)[1][4]["x"] > 0, "dougie_goes_right_from_front_and_back")
	body_motion_probe_assert(body_motion_probe_dance(D, "dougie", EAST)[1][4]["y"] < 0 && body_motion_probe_dance(D, "dougie", WEST)[1][4]["y"] > 0, "dougie_goes_right_side_on")
	// Up to the rail, whichever side it is on.
	body_motion_probe_assert(body_motion_probe_dance(D, "rail bounce", EAST)[1][4]["x"] > 0 && body_motion_probe_dance(D, "rail bounce", WEST)[1][4]["x"] < 0, "rail_bounce_leans_to_the_rail")
	qdel(D)

/world/New()
	OpenPort("none")
	var/error = null
	try
		body_motion_probe_run()
		body_motion_probe_angled()
		body_motion_probe_dances()
		if (fexists("render.flag"))
			body_motion_probe_render()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = body_motion_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
