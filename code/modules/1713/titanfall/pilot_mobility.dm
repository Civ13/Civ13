// Titanfall Frontier Pilot Mobility: Jumpkit (Double-Jump/Boost, Wallrun,
// Power Slide) and Tactical Rigs (Grapple, Stim, Cloak).
// Reuses existing Civ13 clothing/device sprites and movement_delay hook.

#define PILOT_BOOST_MAX_CHARGES 2
#define PILOT_BOOST_RECHARGE (4 SECONDS)
#define PILOT_WALLRUN_DURATION (3 SECONDS)
#define PILOT_WALLRUN_COOLDOWN (5 SECONDS)
#define PILOT_WALLRUN_TICK 2
#define PILOT_WALLRUN_HEIGHT 12
#define PILOT_WALLJUMP_RANGE 4
#define PILOT_WALLJUMP_APEX 18
#define PILOT_SLIDE_COOLDOWN (4 SECONDS)
#define PILOT_GRAPPLE_RANGE 7
#define PILOT_GRAPPLE_COOLDOWN (12 SECONDS)
#define PILOT_STIM_DURATION (5 SECONDS)
#define PILOT_STIM_COOLDOWN (18 SECONDS)
#define PILOT_CLOAK_DURATION (6 SECONDS)
#define PILOT_CLOAK_COOLDOWN (20 SECONDS)

/mob/living/human
	var/tmp/pilot_wallrun_until = 0
	var/tmp/pilot_wallrun_ready = 0
	var/tmp/pilot_wallrun_active = FALSE
	var/tmp/pilot_wallrun_side = 0
	var/tmp/pilot_wallrun_height = 0
	var/tmp/pilot_wallrun_chain = 0
	var/tmp/pilot_wallrun_token = 0
	var/tmp/pilot_wallrun_wall_x = 0
	var/tmp/pilot_wallrun_wall_y = 0
	var/tmp/pilot_wallrun_wall_z = 0
	var/tmp/pilot_wallrun_last_x = 0
	var/tmp/pilot_wallrun_last_y = 0
	var/tmp/pilot_wallrun_ticks = 0
	var/tmp/pilot_slide_ready = 0
	var/tmp/pilot_stim_until = 0
	var/tmp/pilot_cloak_until = 0
	var/tmp/pilot_tactical_ready = 0
	var/tmp/pilot_tactical_mode = "grapple"

/// Returns the movement delay adjustment from active Pilot mobility states (negative speeds up).
/mob/living/human/proc/pilot_mobility_delay()
	var/delta = 0
	if (pilot_wallrun_until > world.time)
		delta -= 1.2 + min(3, pilot_wallrun_chain) * 0.2
	if (pilot_stim_until > world.time)
		delta -= 1.5
	return delta

/// Clears active optical cloak on a Pilot when attacking or taking damage.
/mob/living/human/proc/pilot_break_cloak()
	if (pilot_cloak_until > world.time)
		pilot_cloak_until = 0
		faint_drawn()
		to_chat(src, SPAN_WARNING("Your optical cloak disengages."))

/// Timer callback that ends optical cloak once its duration expires.
/mob/living/human/proc/pilot_expire_cloak(expected_until)
	if (!QDELETED(src) && pilot_cloak_until == expected_until && world.time >= pilot_cloak_until)
		pilot_cloak_until = 0
		faint_drawn()

/// Returns the Pilot Jumpkit carried by H (equipped, held, or in backpack), or null.
/proc/human_pilot_jumpkit(mob/living/human/H)
	if (!istype(H))
		return null
	var/obj/item/pilot_jumpkit/kit = locate(/obj/item/pilot_jumpkit) in H.contents
	if (kit)
		return kit
	if (istype(H.back, /obj/item/weapon/storage))
		return locate(/obj/item/pilot_jumpkit) in H.back.contents
	return null

/// Returns TRUE when H is currently wearing or carrying a Pilot Jumpkit.
/proc/human_has_pilot_jumpkit(mob/living/human/H)
	return !!human_pilot_jumpkit(H)

/// Returns TRUE when turf near is a solid wall or anchored dense structure suitable for wallrunning on H's storey.
/proc/pilot_turf_is_wall(turf/near, mob/living/human/H = null)
	if (!istype(near))
		return FALSE
	if (near.density)
		return TRUE
	var/h_storey = H ? civ_storey_fast(H) : 0
	for (var/obj/structure/S in near) // any storey
		if (S.density && S.anchored && !(S.flags & ON_BORDER))
			if (!H || civ_storey_fast(S) == h_storey)
				return TRUE
	return FALSE

/// Returns TRUE when wall turf wall_b on side_b belongs to the same contiguous wall surface as (wall_x, wall_y, wall_z) on side_a.
/proc/pilot_is_same_wall_surface(wall_x, wall_y, wall_z, side_a, turf/wall_b, side_b)
	if (!istype(wall_b) || !side_a || side_a != side_b || wall_b.z != wall_z)
		return FALSE
	return abs(wall_b.x - wall_x) <= 1 && abs(wall_b.y - wall_y) <= 1

/// Returns the cardinal direction of an adjacent wall suitable for wallrunning from turf T, or 0 if none.
/// Prefers preferred_dir, then perpendicular sides to H's facing, then remaining cardinals.
/// When exclude_side is set, skips any wall turf contiguous with (exclude_x, exclude_y, exclude_z) on exclude_side.
/proc/pilot_wall_side(turf/T, preferred_dir = 0, mob/living/human/H = null, exclude_x = 0, exclude_y = 0, exclude_z = 0, exclude_side = 0)
	if (!istype(T))
		return 0
	var/list/order = list()
	if (preferred_dir in cardinal)
		order += preferred_dir
	if (istype(H) && (H.dir in cardinal))
		order |= turn(H.dir, 90)
		order |= turn(H.dir, -90)
		order |= H.dir
		order |= turn(H.dir, 180)
	order |= list(NORTH, SOUTH, EAST, WEST)
	for (var/d in order)
		var/turf/near = get_step(T, d)
		if (!pilot_turf_is_wall(near, H))
			continue
		if (exclude_side && pilot_is_same_wall_surface(exclude_x, exclude_y, exclude_z, exclude_side, near, d))
			continue
		return d
	return 0

/// Returns TRUE when turf T is adjacent to at least one dense wall or structure suitable for wallrunning.
/proc/pilot_adjacent_wall(turf/T)
	return !!pilot_wall_side(T)

/// Returns TRUE when a Pilot can move from from_t into to_t. When allow_vault is TRUE,
/// low cover (tables, railings, barricades) may be vaulted over, but closed doors, airlocks,
/// walls, and directional borders still block passage.
/proc/pilot_step_passable(turf/from_t, turf/to_t, mob/living/human/H, allow_vault = FALSE)
	if (!istype(from_t) || !istype(to_t) || to_t.density)
		return FALSE
	for (var/atom/movable/A in from_t) // any storey
		if (A == H || !A.density)
			continue
		if ((A.flags & ON_BORDER) && !A.CheckExit(H, to_t))
			if (!(allow_vault && (istype(A, /obj/structure/railing) || istype(A, /obj/structure/barricade))))
				return FALSE
	for (var/atom/movable/A in to_t) // any storey
		if (A == H || !A.density)
			continue
		if (allow_vault && (istype(A, /obj/structure/table) || istype(A, /obj/structure/railing) || istype(A, /obj/structure/barricade)))
			continue
		if ((A.flags & ON_BORDER) && A.CanPass(H, from_t))
			continue
		return FALSE
	return TRUE

/// Pilot Jumpkit thruster pack. Grants Jump Boost, Wallrun, Power Slide, and Tactical verbs.
/obj/item/pilot_jumpkit
	name = "pilot jumpkit"
	desc = "A compact dual-thruster jumpkit for Frontier Pilots. Enables jump boosts, wallrunning, power slides, and a linked tactical rig."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "jumpkit"
	item_state = "jumpkit"
	icon_override = 'icons/mob/frontier/belt.dmi' // how it looks on a belt
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	slot_flags = SLOT_BELT | SLOT_POCKET
	w_class = ITEM_SIZE_SMALL
	var/tmp/boost_charges = PILOT_BOOST_MAX_CHARGES
	var/tmp/last_charge_time = 0
	var/tactical_mode = "grapple" // "grapple", "stim", or "cloak"

/obj/item/pilot_jumpkit/proc/sync_charges()
	if (boost_charges >= PILOT_BOOST_MAX_CHARGES)
		last_charge_time = world.time
		return boost_charges
	if (!last_charge_time)
		last_charge_time = world.time
		return boost_charges
	var/elapsed = world.time - last_charge_time
	var/gained = round(elapsed / PILOT_BOOST_RECHARGE)
	if (gained > 0)
		boost_charges = min(PILOT_BOOST_MAX_CHARGES, boost_charges + gained)
		last_charge_time = world.time
	return boost_charges

/obj/item/pilot_jumpkit/proc/grant_verbs(mob/living/human/H)
	if (!istype(H))
		return
	H.pilot_tactical_mode = tactical_mode
	H.verbs |= /mob/living/human/proc/pilot_jump_boost
	H.verbs |= /mob/living/human/proc/pilot_wallrun
	H.verbs |= /mob/living/human/proc/pilot_wall_jump
	H.verbs |= /mob/living/human/proc/pilot_slide
	H.verbs |= /mob/living/human/proc/pilot_use_tactical

/obj/item/pilot_jumpkit/proc/revoke_verbs(mob/living/human/H)
	if (!istype(H))
		return
	if (H.pilot_wallrun_active || H.pilot_wallrun_height)
		H.pilot_wallrun_stop(TRUE)
	H.verbs -= /mob/living/human/proc/pilot_jump_boost
	H.verbs -= /mob/living/human/proc/pilot_wallrun
	H.verbs -= /mob/living/human/proc/pilot_wall_jump
	H.verbs -= /mob/living/human/proc/pilot_slide
	H.verbs -= /mob/living/human/proc/pilot_use_tactical

/obj/item/pilot_jumpkit/equipped(mob/user, slot)
	..()
	if (ishuman(user))
		grant_verbs(user)

/obj/item/pilot_jumpkit/dropped(mob/user)
	..()
	if (ishuman(user) && !human_has_pilot_jumpkit(user))
		revoke_verbs(user)

/obj/item/pilot_jumpkit/Destroy()
	if (ishuman(loc))
		var/mob/living/human/H = loc
		revoke_verbs(H)
	return ..()

/obj/item/pilot_jumpkit/attack_self(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS)
		return
	var/choice = WWinput(H, "Select Pilot tactical rig mode. Current mode: [tactical_mode]. Jump charges: [sync_charges()]/[PILOT_BOOST_MAX_CHARGES].", "Pilot Jumpkit", "Cancel", list("Grapple", "Stim", "Cloak", "Cancel"))
	if (QDELETED(src) || loc != H || H.stat != CONSCIOUS)
		return
	switch (choice)
		if ("Grapple") tactical_mode = "grapple"
		if ("Stim") tactical_mode = "stim"
		if ("Cloak") tactical_mode = "cloak"
		else return
	H.pilot_tactical_mode = tactical_mode
	to_chat(H, SPAN_NOTICE("Pilot tactical rig set to [tactical_mode]."))

/// Equips human H with a Pilot Jumpkit configured for tactical_mode.
/proc/equip_pilot_kit(mob/living/human/H, tactical_mode = "grapple")
	if (!istype(H))
		return null
	var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(H)
	if (!kit)
		kit = new /obj/item/pilot_jumpkit(get_turf(H))
		var/placed = FALSE
		if (!H.belt && H.equip_to_slot_if_possible(kit, slot_belt, FALSE, TRUE))
			placed = TRUE
		else if (!H.l_store && H.equip_to_slot_if_possible(kit, slot_l_store, FALSE, TRUE))
			placed = TRUE
		else if (!H.r_store && H.equip_to_slot_if_possible(kit, slot_r_store, FALSE, TRUE))
			placed = TRUE
		else if (istype(H.back, /obj/item/weapon/storage))
			var/obj/item/weapon/storage/B = H.back
			if (B.can_be_inserted(kit, TRUE))
				B.handle_item_insertion(kit, TRUE)
				placed = TRUE
		if (!placed)
			H.put_in_hands(kit)
	if (tactical_mode in list("grapple", "stim", "cloak"))
		kit.tactical_mode = tactical_mode
	kit.grant_verbs(H)
	return kit

/// Performs a 2-tile directional jumpkit boost over low obstacles.
/mob/living/human/proc/pilot_jump_boost()
	set name = "Jumpkit Boost"
	set category = "Pilot"
	if (stat != CONSCIOUS || buckled || restrained())
		return FALSE
	var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(src)
	if (!kit)
		to_chat(src, SPAN_WARNING("You need a Pilot jumpkit to boost."))
		return FALSE
	if (kit.sync_charges() < 1)
		to_chat(src, SPAN_WARNING("Jumpkit thrusters are recharging."))
		return FALSE
	var/turf/start = get_turf(src)
	var/turf/mid = get_step(start, dir)
	if (!mid || !pilot_step_passable(start, mid, src, TRUE))
		to_chat(src, SPAN_WARNING("Your boost path is blocked."))
		return FALSE
	var/turf/dest = get_step(mid, dir)
	var/turf/landing = (dest && pilot_step_passable(mid, dest, src, FALSE)) ? dest : (pilot_step_passable(start, mid, src, FALSE) ? mid : null)
	if (!landing)
		to_chat(src, SPAN_WARNING("No clear landing ahead."))
		return FALSE
	kit.boost_charges--
	kit.last_charge_time = world.time
	if (pilot_wallrun_active || pilot_wallrun_height)
		pilot_wallrun_stop(FALSE)
	forceMove(landing)
	boost_drawn(start)
	visible_message(SPAN_NOTICE("[src] fires their jumpkit thrusters and leaps forward!"), SPAN_NOTICE("Jumpkit boost engaged ([kit.boost_charges]/[PILOT_BOOST_MAX_CHARGES] charges left)."))
	return TRUE

/// Returns TRUE while this Pilot can stay mounted on a wall.
/mob/living/human/proc/pilot_wallrun_can_continue()
	if (QDELETED(src) || !isturf(loc))
		return FALSE
	if (stat != CONSCIOUS || lying || prone || buckled || stunned > 0 || weakened > 0 || restrained())
		return FALSE
	if (!human_has_pilot_jumpkit(src))
		return FALSE
	return TRUE

/// Latches this Pilot onto the wall on side (NORTH/SOUTH/EAST/WEST), starting or extending wallrun state.
/mob/living/human/proc/pilot_wallrun_attach(side, is_chain = FALSE, hold_delay = 0)
	var/turf/T = get_turf(src)
	var/turf/wall = T ? get_step(T, side) : null
	pilot_wallrun_active = TRUE
	pilot_wallrun_side = side
	pilot_wallrun_until = world.time + PILOT_WALLRUN_DURATION
	pilot_wallrun_ready = world.time + PILOT_WALLRUN_COOLDOWN
	pilot_wallrun_chain = is_chain ? (pilot_wallrun_chain + 1) : 0
	pilot_wallrun_wall_x = wall ? wall.x : 0
	pilot_wallrun_wall_y = wall ? wall.y : 0
	pilot_wallrun_wall_z = wall ? wall.z : 0
	pilot_wallrun_last_x = T ? T.x : 0
	pilot_wallrun_last_y = T ? T.y : 0
	pilot_wallrun_token++
	next_calculate_tally = 0
	if (!hold_delay)
		pilot_wallrun_height = PILOT_WALLRUN_HEIGHT
		pilot_wallrun_ticks = 0
		wall_kick_drawn(side)
		pilot_wallrun_refresh_views()
		addtimer(CALLBACK(src, PROC_REF(pilot_wallrun_tick), pilot_wallrun_token), PILOT_WALLRUN_TICK)
	else
		pilot_wallrun_ticks = 0
		addtimer(CALLBACK(src, PROC_REF(pilot_wallrun_land_chain), pilot_wallrun_token), hold_delay)

/// Completes the parabolic arc into a chained wallrun after a wall-to-wall jump.
/mob/living/human/proc/pilot_wallrun_land_chain(token)
	if (QDELETED(src) || !pilot_wallrun_active || pilot_wallrun_token != token)
		return
	if (!pilot_wallrun_can_continue() || !pilot_turf_is_wall(get_step(loc, pilot_wallrun_side), src))
		pilot_wallrun_stop(TRUE)
		return
	pilot_wallrun_height = PILOT_WALLRUN_HEIGHT
	pilot_wallrun_ticks = 0
	wallrun_pose_drawn(pilot_wallrun_side)
	wallrun_sparks_drawn(pilot_wallrun_side)
	pilot_wallrun_refresh_views()
	addtimer(CALLBACK(src, PROC_REF(pilot_wallrun_tick), token), PILOT_WALLRUN_TICK)

/// Completes a wall-to-wall kick-off that landed on open ground.
/mob/living/human/proc/pilot_wallrun_land_ground(token)
	if (QDELETED(src) || pilot_wallrun_active || pilot_wallrun_token != token)
		return
	pilot_wallrun_height = 0
	pilot_wallrun_refresh_views()
	touch_down()

/// Periodic maintenance tick while wallrunning: checks wall support, posture, expiry, dust, and lean.
/mob/living/human/proc/pilot_wallrun_tick(token)
	if (QDELETED(src) || !pilot_wallrun_active || pilot_wallrun_token != token)
		return
	if (!pilot_wallrun_can_continue() || world.time >= pilot_wallrun_until)
		pilot_wallrun_stop(TRUE)
		return
	var/turf/T = loc
	var/turf/wall = get_step(T, pilot_wallrun_side)
	if (!pilot_turf_is_wall(wall, src))
		var/new_side = pilot_wall_side(T, pilot_wallrun_side, src)
		if (!new_side)
			pilot_wallrun_stop(TRUE)
			return
		pilot_wallrun_side = new_side
		wall = get_step(T, new_side)
		pilot_wallrun_wall_x = wall ? wall.x : 0
		pilot_wallrun_wall_y = wall ? wall.y : 0
		pilot_wallrun_wall_z = wall ? wall.z : 0
		wallrun_pose_drawn(new_side)
		pilot_wallrun_refresh_views()
	else if (wall)
		pilot_wallrun_wall_x = wall.x
		pilot_wallrun_wall_y = wall.y
		pilot_wallrun_wall_z = wall.z
	var/moved = (T.x != pilot_wallrun_last_x || T.y != pilot_wallrun_last_y)
	if (moved)
		pilot_wallrun_last_x = T.x
		pilot_wallrun_last_y = T.y
		wallrun_sparks_drawn(pilot_wallrun_side)
	pilot_wallrun_ticks++
	if (pilot_wallrun_ticks % 3 == 0)
		wallrun_pose_drawn(pilot_wallrun_side)
	addtimer(CALLBACK(src, PROC_REF(pilot_wallrun_tick), token), PILOT_WALLRUN_TICK)

/// Cleanly ends an active wallrun and restores ground elevation and posture.
/mob/living/human/proc/pilot_wallrun_stop(show_drop = TRUE)
	var/was_active = pilot_wallrun_active || pilot_wallrun_height > 0
	pilot_wallrun_active = FALSE
	pilot_wallrun_side = 0
	pilot_wallrun_height = 0
	pilot_wallrun_until = 0
	pilot_wallrun_chain = 0
	pilot_wallrun_wall_x = 0
	pilot_wallrun_wall_y = 0
	pilot_wallrun_wall_z = 0
	pilot_wallrun_token++
	next_calculate_tally = 0
	if (was_active)
		wallrun_drop_drawn(show_drop)
		pilot_wallrun_refresh_views()
		if (show_drop && !QDELETED(src))
			to_chat(src, SPAN_NOTICE("Wallrun ended."))

/// Engages a 3-second high-speed 2.5D wallrun when adjacent to a dense wall, or kicks off into a wall-to-wall jump if already wallrunning.
/mob/living/human/proc/pilot_wallrun()
	set name = "Pilot Wallrun"
	set category = "Pilot"
	if (pilot_wallrun_active)
		return pilot_wall_jump()
	if (stat != CONSCIOUS || lying || prone || buckled || stunned > 0 || weakened > 0 || restrained())
		return FALSE
	if (!human_has_pilot_jumpkit(src))
		to_chat(src, SPAN_WARNING("You need a Pilot jumpkit to wallrun."))
		return FALSE
	if (world.time < pilot_wallrun_ready)
		to_chat(src, SPAN_WARNING("Wallrun thrusters are cooling down."))
		return FALSE
	var/side = pilot_wall_side(get_turf(src), 0, src)
	if (!side)
		to_chat(src, SPAN_WARNING("Stand next to a wall to start a wallrun."))
		return FALSE
	pilot_wallrun_attach(side, FALSE, 0)
	visible_message(SPAN_NOTICE("[src] kicks off the wall into a high-speed wallrun!"), SPAN_NOTICE("Wallrun engaged for 3 seconds."))
	return TRUE

/// Kicks off the current wall in a 2.5D parabolic arc, chaining onto another wall on landing if one is reached.
/mob/living/human/proc/pilot_wall_jump()
	set name = "Wall-to-Wall Jump"
	set category = "Pilot"
	if (!pilot_wallrun_active || !pilot_wallrun_side)
		to_chat(src, SPAN_WARNING("You must be wallrunning to kick off a wall."))
		return FALSE
	if (!pilot_wallrun_can_continue())
		pilot_wallrun_stop(TRUE)
		return FALSE
	var/turf/start = get_turf(src)
	var/old_side = pilot_wallrun_side
	var/turf/old_wall = get_step(start, old_side)
	var/old_wx = old_wall ? old_wall.x : pilot_wallrun_wall_x
	var/old_wy = old_wall ? old_wall.y : pilot_wallrun_wall_y
	var/old_wz = old_wall ? old_wall.z : pilot_wallrun_wall_z
	var/away = turn(old_side, 180)
	var/launch_dir = away
	if (dir & away)
		launch_dir = dir
	else if (dir && dir != old_side && !(dir & old_side))
		launch_dir = away | dir

	// Trace up to PILOT_WALLJUMP_RANGE tiles along launch_dir (falling back to straight away if diagonal is blocked at step 1).
	var/turf/landing = null
	var/catch_side = 0
	var/list/try_dirs = (launch_dir != away) ? list(launch_dir, away) : list(away)
	for (var/try_d in try_dirs)
		var/turf/cur = start
		var/turf/best = null
		var/found_catch = 0
		for (var/i in 1 to PILOT_WALLJUMP_RANGE)
			var/turf/next_t = get_step(cur, try_d)
			if (!next_t || !pilot_step_passable(cur, next_t, src, TRUE))
				break
			var/standable = pilot_step_passable(cur, next_t, src, FALSE)
			cur = next_t
			if (standable)
				best = cur
				var/c_side = pilot_wall_side(cur, away, src, old_wx, old_wy, old_wz, old_side)
				if (c_side)
					found_catch = c_side
					break
		if (best && best != start)
			launch_dir = try_d
			landing = best
			catch_side = found_catch
			break

	if (!landing)
		to_chat(src, SPAN_WARNING("No room to kick off the wall."))
		return FALSE

	var/tiles = max(1, get_dist(start, landing))
	var/jump_time = max(3, min(8, tiles * 2))
	forceMove(landing)
	set_dir(launch_dir)
	pilot_wallrun_height = PILOT_WALLJUMP_APEX
	if (catch_side)
		pilot_wallrun_attach(catch_side, TRUE, jump_time)
		wall_jump_drawn(start, old_side, catch_side, jump_time)
		pilot_wallrun_refresh_views()
		visible_message(SPAN_NOTICE("[src] kicks off the wall and latches onto another wall!"), SPAN_NOTICE("Wall-to-wall jump chained ([pilot_wallrun_chain]x)."))
	else
		pilot_wallrun_active = FALSE
		pilot_wallrun_side = 0
		pilot_wallrun_until = 0
		pilot_wallrun_chain = 0
		pilot_wallrun_wall_x = 0
		pilot_wallrun_wall_y = 0
		pilot_wallrun_wall_z = 0
		pilot_wallrun_token++
		next_calculate_tally = 0
		wall_jump_drawn(start, old_side, 0, jump_time)
		pilot_wallrun_refresh_views()
		addtimer(CALLBACK(src, PROC_REF(pilot_wallrun_land_ground), pilot_wallrun_token), jump_time)
		visible_message(SPAN_NOTICE("[src] kicks off the wall in a high arc!"), SPAN_NOTICE("Kicked off the wall."))
	return TRUE

/// Performs a 3-tile directional power slide.
/mob/living/human/proc/pilot_slide()
	set name = "Power Slide"
	set category = "Pilot"
	if (stat != CONSCIOUS || buckled || restrained())
		return FALSE
	if (!human_has_pilot_jumpkit(src))
		to_chat(src, SPAN_WARNING("You need a Pilot jumpkit to power slide."))
		return FALSE
	if (world.time < pilot_slide_ready)
		to_chat(src, SPAN_WARNING("Slide thrusters are cooling down."))
		return FALSE
	var/turf/cur = get_turf(src)
	var/turf/final_turf = cur
	for (var/i in 1 to 3)
		var/turf/next_t = get_step(final_turf, dir)
		if (!next_t || !pilot_step_passable(final_turf, next_t, src, FALSE))
			break
		final_turf = next_t
	if (final_turf == cur)
		to_chat(src, SPAN_WARNING("No room to slide ahead."))
		return FALSE
	pilot_slide_ready = world.time + PILOT_SLIDE_COOLDOWN
	if (pilot_wallrun_active || pilot_wallrun_height)
		pilot_wallrun_stop(FALSE)
	forceMove(final_turf)
	slide_drawn(cur)
	visible_message(SPAN_NOTICE("[src] drops into a low power slide!"), SPAN_NOTICE("Power slide complete."))
	return TRUE

/// Activates the Pilot's configured Tactical ability (Grapple, Stim, or Cloak).
/mob/living/human/proc/pilot_use_tactical()
	set name = "Pilot Tactical"
	set category = "Pilot"
	if (stat != CONSCIOUS || buckled || restrained())
		return FALSE
	var/obj/item/pilot_jumpkit/kit = human_pilot_jumpkit(src)
	if (!kit)
		to_chat(src, SPAN_WARNING("You need a Pilot jumpkit to use your tactical rig."))
		return FALSE
	if (world.time < pilot_tactical_ready)
		var/wait_s = max(1, round((pilot_tactical_ready - world.time) / (1 SECOND)))
		to_chat(src, SPAN_WARNING("Tactical rig recharging ([wait_s]s left)."))
		return FALSE
	switch (kit.tactical_mode)
		if ("grapple")
			var/turf/start = get_turf(src)
			var/turf/cur = start
			var/turf/last_clear = null
			var/found_anchor = FALSE
			for (var/i in 1 to PILOT_GRAPPLE_RANGE)
				var/turf/step_t = get_step(cur, dir)
				if (!step_t)
					break
				if (!pilot_step_passable(cur, step_t, src, FALSE))
					found_anchor = TRUE
					break
				last_clear = step_t
				cur = step_t
			if (!found_anchor || !last_clear)
				to_chat(src, SPAN_WARNING("No grapple anchor within [PILOT_GRAPPLE_RANGE] tiles ahead."))
				return FALSE
			pilot_tactical_ready = world.time + PILOT_GRAPPLE_COOLDOWN
			if (pilot_wallrun_active || pilot_wallrun_height)
				pilot_wallrun_stop(FALSE)
			forceMove(last_clear)
			grapple_drawn(start, get_step(last_clear, dir))
			visible_message(SPAN_NOTICE("[src] fires a grapple line and zips across the room!"), SPAN_NOTICE("Grapple anchored."))
			return TRUE
		if ("stim")
			pilot_stim_until = world.time + PILOT_STIM_DURATION
			pilot_tactical_ready = world.time + PILOT_STIM_COOLDOWN
			next_calculate_tally = 0
			heal_overall_damage(8, 6)
			visible_message(SPAN_NOTICE("[src] injects a combat stim and surges forward!"), SPAN_NOTICE("Stim active for 5 seconds."))
			return TRUE
		if ("cloak")
			pilot_cloak_until = world.time + PILOT_CLOAK_DURATION
			pilot_tactical_ready = world.time + PILOT_CLOAK_COOLDOWN
			faint_drawn(35)
			visible_message(SPAN_NOTICE("[src] shimmers and fades into optical camouflage."), SPAN_NOTICE("Cloak active for 6 seconds."))
			addtimer(CALLBACK(src, PROC_REF(pilot_expire_cloak), pilot_cloak_until), PILOT_CLOAK_DURATION)
			return TRUE
		if ("pulse_blade")
			pilot_tactical_ready = world.time + (18 SECONDS)
			var/turf/T = get_turf(src)
			var/detected = 0
			if (T)
				for (var/mob/living/M in range(10, T))
					if (M == src || M.stat == DEAD)
						continue
					detected++
				new /obj/effect/frontier/ground/ping(T)
			visible_message(SPAN_NOTICE("[src] throws a Pulse Blade, sweeping the area with sonar!"), SPAN_NOTICE("Pulse Blade sonar ping: [detected] hostiles detected within 10 tiles."))
			return TRUE
		if ("phase_shift")
			pilot_tactical_ready = world.time + (20 SECONDS)
			faint_drawn(40)
			density = FALSE
			visible_message(SPAN_NOTICE("[src] slips into an alternate dimension!"), SPAN_NOTICE("Phase Shift active for 2.5 seconds."))
			addtimer(CALLBACK(src, PROC_REF(pilot_expire_phase_shift)), 25)
			return TRUE
		if ("a_wall")
			var/turf/front = get_step(src, dir)
			if (!front || front.density)
				to_chat(src, SPAN_WARNING("No clear tile ahead to deploy A-Wall."))
				return FALSE
			pilot_tactical_ready = world.time + (22 SECONDS)
			var/obj/structure/pilot_awall/W = new(front)
			W.dir = dir
			W.should_save = FALSE
			addtimer(CALLBACK(GLOBAL_PROC, /proc/qdel, W), 120)
			visible_message(SPAN_NOTICE("[src] deploys a directional A-Wall shield!"), SPAN_NOTICE("A-Wall active for 12 seconds."))
			return TRUE
		if ("holo_pilot")
			var/turf/front_h = get_step(src, dir)
			if (!front_h || front_h.density)
				to_chat(src, SPAN_WARNING("No clear tile ahead to project Holo Pilot."))
				return FALSE
			pilot_tactical_ready = world.time + (14 SECONDS)
			var/obj/effect/pilot_holo_decoy/D = new(front_h)
			D.look_like(src)
			addtimer(CALLBACK(GLOBAL_PROC, /proc/qdel, D), 80)
			visible_message(SPAN_NOTICE("[src] projects a holographic Pilot decoy!"), SPAN_NOTICE("Holo Pilot decoy deployed for 8 seconds."))
			return TRUE
	return FALSE

/// Restores solidity and visibility when Phase Shift ends.
/mob/living/human/proc/pilot_expire_phase_shift()
	if (!QDELETED(src))
		density = TRUE
		if (pilot_cloak_until <= world.time)
			faint_drawn()
		to_chat(src, SPAN_NOTICE("Phase Shift ended."))

/obj/structure/pilot_awall
	name = "A-Wall particle shield"
	desc = "Directional particle shield that blocks incoming rounds and amplifies outgoing Pilot fire."
	anchored = TRUE
	density = TRUE
	opacity = FALSE

/obj/effect/pilot_holo_decoy
	name = "Pilot hologram"
	desc = "Holographic decoy projected by a Holo Pilot tactical rig."
	anchored = TRUE
	density = FALSE

#undef PILOT_BOOST_MAX_CHARGES
#undef PILOT_BOOST_RECHARGE
#undef PILOT_WALLRUN_DURATION
#undef PILOT_WALLRUN_COOLDOWN
#undef PILOT_WALLRUN_TICK
#undef PILOT_WALLRUN_HEIGHT
#undef PILOT_WALLJUMP_RANGE
#undef PILOT_WALLJUMP_APEX
#undef PILOT_SLIDE_COOLDOWN
#undef PILOT_GRAPPLE_RANGE
#undef PILOT_GRAPPLE_COOLDOWN
#undef PILOT_STIM_DURATION
#undef PILOT_STIM_COOLDOWN
#undef PILOT_CLOAK_DURATION
#undef PILOT_CLOAK_COOLDOWN
