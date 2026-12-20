/mob/living/simple_animal
	var/image/cover_overlay = null //riding (over mob)
	var/icon_riding = "" // to be applied to cover_overlay

	var/can_ride = FALSE
	var/ride = FALSE
	var/ride_pixel_x = 0
	var/ride_pixel_y = 0
	var/mob/living/human/rider = null

/mob/living/simple_animal/New()
	..()
	icon_riding = "[icon_living]_riding"
	update_standing_layer()
	cover_overlay = image("icon" = icon, "icon_state" = icon_riding, "layer" = RIDER_LAYER + 0.01)
	overlays.Cut()
/mob/living/simple_animal/update_icons()
	..()
	overlays.Cut()
	if (stat == DEAD)
		icon_state = icon_dead
		layer = 3.3
	else
		if (can_ride && ride && !(cover_overlay in overlays))
			overlays += cover_overlay
		else
			overlays -= cover_overlay

/mob/living/simple_animal/MouseDrop_T(mob/living/M, mob/living/human/user)
	if (can_ride && M == user && user && user.riding_mob != src && !QDELETED(user.riding_mob) && user.riding_mob.rider == user)
		to_chat(user, SPAN_WARNING("Dismount before trying to ride another animal."))
		return
	if (can_ride && stat != DEAD && isnull(rider) && M == user && !user.lying && !user.prone && (!user.werewolf || user.body_build.name == "Default"))
		var/mob/living/human/MM = M
		M.visible_message("<span class='notice'>[M] starts trying to get on \the [src]'s back...</span>","<span class='notice'>You start trying to get on \the [src]'s back...</span>")
		if (do_after(MM, src.animal_mount_delay(), src))
			// The animal can die during the delay; a corpse takes no rider.
			if (!take_rider(MM))
				to_chat(M, "<span class='warning'>You can't ride \the [src] now.</span>")
				return
			M.visible_message("<span class='notice'>[M] manages to successfully climb into \the [src]'s back.</span>","<span class='notice'>You manage to successfully climb into \the [src]'s back.</span>")
			return
	else
		..()

// Puts H in the saddle at once (the end of a successful mount).
/mob/living/simple_animal/proc/take_rider(mob/living/human/H)
	if (!can_ride || stat == DEAD || !istype(H) || !isnull(rider))
		return FALSE
	// Only a reciprocal live claim blocks a new mount. An old, unmatched
	// pointer on the human is not the same as being in another saddle.
	var/mob/living/simple_animal/current_mount = H.riding_mob
	if (!QDELETED(current_mount) && current_mount.rider == H)
		return FALSE
	// Animals stay on the ground storey: no mounting from a loft or crawlspace (storey_npcs.dm).
	if (storey_out_of_reach(src, H))
		return FALSE
	H.plane = GAME_PLANE
	npc_subtile_pending_intent = null
	ride = TRUE
	rider = H
	H.forceMove(src.loc)
	H.riding = TRUE
	H.riding_mob = src
	H.layer = RIDER_LAYER
	src.pixel_x = src.ride_pixel_x
	src.pixel_y = src.ride_pixel_y
	update_icons()
	stop_automated_movement = TRUE
	return TRUE

/mob/living/simple_animal/attack_hand(mob/living/human/M as mob)
	if (can_ride && ride == TRUE && !isnull(rider))
		if (rider == M)
			M.visible_message("<span class='notice'>[M] starts to get off \the [src]...</span>","<span class='notice'>You start to get off \the [src]...</span>")
			if (do_after(M, src.animal_mount_delay(), src))
				M.visible_message("<span class='danger'>[M] gets off \the [src].</span>","<span class='danger'>You get off \the [src].</span>")
				npc_subtile_pending_intent = null
				M.riding = FALSE
				M.riding_mob = null
				ride = FALSE
				rider = null
				M.pixel_x = 0
				M.pixel_y = 0
				update_icons()
				stop_automated_movement = FALSE
				return
		else
			var/mob/living/human/original_rider = rider
			M.visible_message("<span class='danger'>[M] tries to pull [rider] off from \the [src]!</span>","<span class='danger'>You try to pull [rider] off from \the [src]!</span>")
			if (do_after(M, 40, src))
				if (QDELETED(original_rider) || rider != original_rider || original_rider.riding_mob != src || !ride)
					to_chat(M, SPAN_NOTICE("That rider is no longer in the saddle."))
					return
				M.visible_message("<span class='danger'>[M] pulls [rider] off from \the [src]!</span>","<span class='danger'>You pull [rider] off from \the [src]!</span>")
				npc_subtile_pending_intent = null
				rider.riding = FALSE
				rider.riding_mob = null
				rider.forceMove(locate(x+1,y,z))
				rider.SpinAnimation(5,1)
				rider.Weaken(5)
				ride = FALSE
				rider.pixel_x = 0
				rider.pixel_y = 0
				rider = null
				update_icons()
				stop_automated_movement = FALSE
				return
	else
		..()

/mob/living/simple_animal/death()
	..()
	if (can_ride && !isnull(rider))
		npc_subtile_pending_intent = null
		rider.visible_message("<span class='danger'>[rider] falls off from \the [src]!</span>", "<span class='danger'>You fall off from \the [src]!</span>")
		rider.riding = FALSE
		if (rider.riding_mob == src)
			rider.riding_mob = null
		rider.SpinAnimation(5,1)
		rider.forceMove(locate(x+1,y,z))
		rider.Weaken(5)
		ride = FALSE
		rider.pixel_x = 0
		rider.pixel_y = 0
		rider = null
		overlays.Cut()

/mob/living/simple_animal/proc/trample(var/mob/living/tmob)
	if (can_ride && tmob.stat != DEAD)
		visible_message("<span class='danger'>\The [src] tramples [tmob]!</span>")
		playsound(tmob.loc, 'sound/effects/gore/fallsmash.ogg', 35, TRUE)
		tmob.adjustBruteLoss(rand(6,7))
		if (prob(35))
			tmob.Weaken(7)
		return

// A rider and its mount never block each other: they share one spot.
/mob/living/proc/riding_pair(atom/movable/other)
	if (ishuman(other))
		var/mob/living/human/H = other
		if (H.riding && H.riding_mob == src)
			return TRUE
	if (ishuman(src))
		var/mob/living/human/me = src
		if (me.riding && me.riding_mob == other)
			return TRUE
	return FALSE

// Free movement while riding: the mount keeps the rider's exact spot and
// glide on every pulse. The rider is filed under its centre tile; the mount
// keeps BYOND's own lower-left filing of the same spot, as its own movement
// expects offsets of 0-31.
/mob/living/human/proc/human_subtile_mount_follow()
	var/mob/living/M = riding_mob
	if (!istype(M) || isDeleted(M) || !isturf(loc))
		return FALSE
	var/same_shape = M.bound_x == bound_x && M.bound_y == bound_y && M.bound_width == bound_width && M.bound_height == bound_height
	var/turf/T = loc
	var/sx = 0
	var/sy = 0
	if (same_shape)
		var/list/ll = human_subtile_ll()
		T = locate(ll[1], ll[2], z)
		sx = ll[3]
		sy = ll[4]
	if (!T)
		return FALSE
	if (M.loc != T)
		M.forceMove(T)
		if (M.loc != T)
			return FALSE
	M.step_x = sx
	M.step_y = sy
	M.glide_size = glide_size
	if (istype(M, /mob/living/simple_animal))
		var/mob/living/simple_animal/A = M
		A.npc_subtile_offset_owned = !!(A.step_x || A.step_y)
	return TRUE

// Sprite sizes by icon file, measured once each (made on first use: the global initialiser is at its size limit).
var/global/list/creature_big_icon_cache = null

/// Returns TRUE when the icon file draws past one tile.
/proc/creature_icon_is_big(icon/I)
	if (!I)
		return FALSE
	if (!creature_big_icon_cache)
		creature_big_icon_cache = list()
	var/key = "[I]"
	if (isnull(creature_big_icon_cache[key]))
		var/icon/sized = icon(I)
		creature_big_icon_cache[key] = (sized.Width() > world.icon_size || sized.Height() > world.icon_size)
	return creature_big_icon_cache[key]

/// A living creature on the ordinary creature layer moves to BIG_CREATURE_LAYER when its sprite is bigger than a tile.
/mob/living/simple_animal/proc/update_standing_layer()
	if (stat == DEAD || initial(layer) != MOB_LAYER)
		return
	if (layer != MOB_LAYER && layer != BIG_CREATURE_LAYER && layer != MOB_LAYER - 0.01)
		return
	layer = creature_icon_is_big(icon) ? BIG_CREATURE_LAYER : MOB_LAYER
