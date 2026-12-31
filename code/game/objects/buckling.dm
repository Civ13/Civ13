/obj/attack_hand(mob/living/user)
	. = ..()
	if (can_buckle && buckled_mob)
		user_unbuckle_mob(user)

/obj/MouseDrop_T(mob/living/M, mob/living/user)
	. = ..()
	if (can_buckle && istype(M))
		user_buckle_mob(M, user)

/obj/Destroy()
	unbuckle_mob()
	return ..()


/// Buckles M into this object if allowed. Returns TRUE when buckled.
/obj/proc/buckle_mob(mob/living/M)
	if (!can_buckle || !istype(M) || (M.loc != loc) || storey_out_of_reach(src, M) || M.buckled || M.pinned.len || (buckle_require_restraints && !M.restrained()))
		return FALSE

	M.settle_on_tile()
	SET_LAZY_ON(M, buckled, src)
	M.facing_dir = null
	if (is_stool(src))
		set_dir(M.dir)
	M.set_dir(buckle_dir ? buckle_dir : dir)
	M.update_canmove()
	var/mob/living/human/fallen = M
	if (istype(fallen) && fallen.fall_pose)
		fallen.update_icons() // laid out straight (death_falls.dm)
	SET_LAZY(buckled_mob, M)
	post_buckle_mob(M)
	fit_airframe() // aircraft_skin.dm, vehicle_body_art.dm
	seat_buttons_refresh(src, M, TRUE) // vehicle_part_groups.dm
	if (ishuman(M) && !M.lying)
		var/mob/living/human/H = M
		H.body_motion_settle()
		H.limb_seat()
	if (istype(src, /obj/structure/bed/bedroll) && istype(M, /mob/living/human))
		var/obj/structure/bed/bedroll/BR = src
		BR.used = TRUE
		BR.check_use(M)
	return TRUE

/// Free movement leaves a body at a pixel offset on its tile, and that offset
/// keeps across loc changes. Anything that seats a mob (chairs, beds, vehicles)
/// settles it squarely on its tile, or it sits beside the seat and, being
/// counted on the next tile east or north, gets run into by its own vehicle.
/mob/living/proc/settle_on_tile()
	if (step_x || step_y)
		step_x = 0
		step_y = 0
		if (ishuman(src))
			var/mob/living/human/H = src
			H.human_subtile_offset_owned = FALSE
		else if (istype(src, /mob/living/simple_animal))
			var/mob/living/simple_animal/A = src
			A.npc_subtile_offset_owned = FALSE
	// On a deck under way the tile is drawn at her offset (craft/vehicle_offset.dm).
	vehicle_offset_square_on_deck(src)

/// Unbuckles the buckled mob and returns it.
/obj/proc/unbuckle_mob()
	if (buckled_mob && buckled_mob.buckled == src)
		. = buckled_mob
		SET_LAZY_ON(buckled_mob, buckled, null)
		buckled_mob.anchored = initial(buckled_mob.anchored)
		buckled_mob.update_canmove()
		buckled_mob.pixel_x = 0
		buckled_mob.pixel_y = 0
		SET_LAZY(buckled_mob, null)
		if (istype(src, /obj/structure/bed/chair/drivers))
			var/obj/structure/bed/chair/drivers/DC = src
			if (DC.axis)
				SET_LAZY_ON(DC.axis, driver, null)
		if (istype(src, /obj/structure/bed/bedroll) && istype(., /mob/living/human))
			var/obj/structure/bed/bedroll/BR = src
			BR.used = FALSE
			BR.check_use(.)
		post_buckle_mob(.)
		seat_buttons_refresh(src, ., FALSE) // vehicle_part_groups.dm

/// Called after a mob is buckled in. Does nothing by default.
/obj/proc/post_buckle_mob(mob/living/M)
	return

/// user buckles M into this object, with messages and checks.
/obj/proc/user_buckle_mob(mob/living/M, mob/user)
	if (!ticker)
		to_chat(user, SPAN_WARNING("You can't buckle anyone in before the game starts."))
	if (!user.Adjacent(M) || user.restrained() || user.lying || user.stat)
		return
	if (M == buckled_mob)
		return
	if (M.offline_sleep_refuses(user))
		return
	if (isliving(buckled_mob))
		var/mob/living/sleeper = buckled_mob
		if (sleeper.offline_sleep_refuses(user))
			return
	add_fingerprint(user)
	// Pegged furniture with loose joints gives way instead (furniture_joints.dm).
	if (furniture_joint_buckle_refusal(src, user))
		return
	unbuckle_mob()

	if (buckle_mob(M))
		furniture_sat_on(src) // furniture_joints.dm
		if (M == user && is_stool(src))
			M.visible_message(SPAN_NOTICE("[M] sits down on \the [src]."), SPAN_NOTICE("You sit down on \the [src]."))
		else if (M == user)
			M.visible_message(\
				"<span class='notice'>[M.name] buckles themselves to [src].</span>",\
				"<span class='notice'>You buckle yourself to [src].</span>",\
				"<span class='notice'>You hear metal clanking.</span>")
		else
			M.visible_message(\
				"<span class='danger'>[M.name] is buckled to [src] by [user.name]!</span>",\
				"<span class='danger'>You are buckled to [src] by [user.name]!</span>",\
				"<span class='notice'>You hear metal clanking.</span>")

/// user unbuckles whoever is buckled in, with messages.
/obj/proc/user_unbuckle_mob(mob/user)
	if (isliving(buckled_mob))
		var/mob/living/sleeper = buckled_mob
		if (sleeper.offline_sleep_refuses(user))
			return null
	var/mob/living/M = unbuckle_mob()
	if (M)
		if (M != user)
			M.visible_message(\
				"<span class='notice'>[M.name] was unbuckled by [user.name]!</span>",\
				"<span class='notice'>You were unbuckled from [src] by [user.name].</span>",\
				"<span class='notice'>You hear metal clanking.</span>")
		else if (is_stool(src))
			M.visible_message(SPAN_NOTICE("[M] gets up from \the [src]."), SPAN_NOTICE("You get up from \the [src]."))
		else
			M.visible_message(\
				"<span class='notice'>[M.name] unbuckled themselves!</span>",\
				"<span class='notice'>You unbuckle yourself from [src].</span>",\
				"<span class='notice'>You hear metal clanking.</span>")
		add_fingerprint(user)
	return M

