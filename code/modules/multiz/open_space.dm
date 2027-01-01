var/process/open_space/OS_controller = null

/process/open_space
	var/list/open_spaces = list()

/process/open_space/setup()
	name = "openspace"
	schedule_interval = 1 SECONDS // every second
	start_delay = 12
	OS_controller = src

/process/open_space/fire()
	for (var/turf/floor/broken_floor/T in open_spaces)
		T.update_icon()

/turf/floor/broken_floor/New()
	..()
	if (OS_controller)
		OS_controller.open_spaces += src

/turf/floor/broken_floor/Del()
	if (OS_controller)
		OS_controller.open_spaces -= src
	..()

/turf/floor/broken_floor/update_icon()
	overlays.Cut()
	if (!isturf(floorbelowz))
		floorbelowz = GetBelow(src)
	// The bottom-level self-reference preserves horizontal push floors but is not a view below.
	if (floorbelowz && floorbelowz != src)
		icon = floorbelowz.icon
		icon_state = floorbelowz.icon_state
		dir = floorbelowz.dir
		color = floorbelowz.color

		if (!istype(floorbelowz,/turf/floor/broken_floor))
			// get objects
			var/image/o_img = list()
			for (var/obj/o in floorbelowz) // any storey: the floor below is another z-level
				// ignore objects that have any form of invisibility
				if (o.invisibility) continue
				var/image/temp2 = image(o, dir=o.dir, layer = o.layer+0.02)
				temp2.plane = plane
				temp2.color = o.color//rgb(127,127,127)
				temp2.overlays += o.overlays
				o_img += temp2
			for (var/mob/m in floorbelowz) // any storey: the floor below is another z-level
				if (m.invisibility || istype(m, /mob/observer/ghost)) continue
				var/image/temp3 = image(m, dir=m.dir, layer = m.layer)
				temp3.plane = plane
				temp3.color = m.color//rgb(127,127,127)
				temp3.overlays += m.overlays
				o_img += temp3
			overlays += o_img

			var/image/over_OS_darkness = image('icons/turf/floors.dmi', "black_open")
			over_OS_darkness.plane = FLOOR_PLANE
			over_OS_darkness.layer = MOB_LAYER + 0.1
			overlays += over_OS_darkness

/turf/sky
	icon = 'icons/turf/sky.dmi'
	icon_state = ""
	name = "the sky"

var/list/sky_drop_map = list()

// Clicking open air beside you with a floor cover lays a floor there, as using
// it in hand while facing that spot does (covers.dm).
/turf/sky/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/covers) && user && user.z == z && get_dist(user, src) == 1 && (get_dir(user, src) in cardinal))
		user.set_dir(get_dir(user, src))
		W.attack_self(user)
		return TRUE
	return ..()

// An opening in the ground (a hole, open sky, a dug pit, the top of a ladder)
// takes only what is on its own storey: someone on a loft over it, or in a
// crawlspace under it, has boards between them and the drop. Free while the
// world has no loft pieces.
/// Returns TRUE when A is on a storey other than storey, so an opening there does not take it.
/proc/storey_spared_opening(atom/movable/A, storey = 0)
	if (!length(loft_pieces) || !A)
		return FALSE
	return storey_of(A) != storey

/turf/sky/Entered(var/atom/movable/mover)
#ifdef CIV13_ZONE_PERSISTENCE
	if(persistence_area_registry_blocked()) return
	var/datum/persistence_area_registry_epoch/registry_epoch = persistence_area_epoch
#endif
	if (isobserver(mover))
		return
	if (storey_spared_opening(mover))
		return ..(mover)
	if (trapdoor_shut_at(src))
		return ..(mover)
	if (locate_dense_type(contents, /obj/structure))
		return ..(mover)
	else
		..(mover)
#ifdef CIV13_ZONE_PERSISTENCE
		require_persistence_area_snapshot(registry_epoch)
#endif
		if (locate(/obj/covers) in contents)
			return
		var/area/caribbean/no_mans_land/sky/A = get_area(src)
		if (!istype(A))
			return
		if (!A.landing_area)
			return
		if (sky_drop_map.len)
			for (var/locstr in sky_drop_map)
				for (var/turf/T in range(5, sky_drop_map[locstr]))
					if (storey_locate_at(/mob/living, T, 0))
						continue
					if (locate_dense_type(contents, /obj/structure/wild/tree) in T)
						continue
					mover.forceMove(T)
#ifdef CIV13_ZONE_PERSISTENCE
					require_persistence_area_snapshot(registry_epoch)
#endif
		else

#ifdef CIV13_ZONE_PERSISTENCE
			require_persistence_area_snapshot(registry_epoch)
#endif
			if (A.allow_area_subtypes)
				var/area/AA = A.landing_area
				for (AA in area_list)
					if (istype(AA, A.landing_area))
						var/list/landing_turfs = AA.get_turfs()
#ifdef CIV13_ZONE_PERSISTENCE
						require_persistence_area_snapshot(registry_epoch)
#endif
						var/turf/newloc = pick(landing_turfs)
						if (!mover.persistence_set_loc(newloc))
							return
#ifdef CIV13_ZONE_PERSISTENCE
						require_persistence_area_snapshot(registry_epoch)
#endif
						sky_drop_map["[mover.x],[mover.y],[mover.z]"] = get_turf(mover)
						break
			else
				var/area/AA = A.landing_area
				var/list/landing_turfs = AA.get_turfs()
#ifdef CIV13_ZONE_PERSISTENCE
				require_persistence_area_snapshot(registry_epoch)
#endif
				var/turf/newloc = pick(landing_turfs)
				if (!mover.persistence_set_loc(newloc))
					return
#ifdef CIV13_ZONE_PERSISTENCE
				require_persistence_area_snapshot(registry_epoch)
#endif
				sky_drop_map["[mover.x],[mover.y],[mover.z]"] = get_turf(mover)

		if (isturf(mover.loc))
			canopy_fall_impact(mover.loc, storey_top_floor(mover.loc), mover)
		if (isliving(mover))
			var/mob/living/L = mover
			if (!ishuman(mover))
				to_chat(L, "<span class = 'good'>You land softly onto the ground.</span>")
			else
				var/mob/living/human/H = mover
				var/client/C = H.client
				if (!H.back || !istype(H.back, /obj/item/weapon/storage/backpack/paratrooper))
					if (prob(10))
						to_chat(H, "<span class = 'userdanger'><b>You smack face first onto the ground, damn.</b></span>")
					else
						to_chat(H, "<span class = 'userdanger'><b>You land hard on the ground!</b></span>")
					H.adjustBruteLossByPart(300, "l_leg")
					H.adjustBruteLossByPart(300, "r_leg")
					if (hasorgans(H))
						var/dam_zone = pick("l_leg", "r_leg")
						var/obj/item/organ/external/affecting = H.get_organ(dam_zone)
						affecting.fracture()
					H.updatehealth()
				else
					spawn (5)
						C.canmove = FALSE
						var/image/I = image('icons/effects/parachute.dmi', H, layer = MOB_LAYER + 1.0)
						I.pixel_x = -16
						I.pixel_y = 16

						H.overlays += I
						H.pixel_y = 8*32 // 8 tiles and 32 pixels per tile
						animate(H, time = 25, pixel_y = 0, easing = QUAD_EASING | EASE_OUT)
						spawn (20)
							flick("closing", I)
							spawn (5) // closing animation is over now
								H.overlays -= I
								H.pixel_y = 0
								qdel(I)
								
								playsound(get_turf(H), 'sound/effects/thud.ogg', 80)
								shake_camera(H, 2)
								C.canmove = TRUE

		// make sure we have the right ambience for our new location
		spawn (1)
			if (ishuman(mover))
				var/area/H_area = get_area(mover)
				H_area.play_ambience(mover)
	return

/turf/floor/broken_floor
	name = "hole"
	icon = 'icons/turf/floors.dmi'
	icon_state = "openspace"
	density = FALSE
	var/turf/floorbelowz
	// "push" floors for effects, like the bottom deck of the ship. It pushes you into a direction if you fall that way.
	var/push_dir = null

/turf/floor/broken_floor/sky
	name = "sky"
	density = FALSE
	icon = 'icons/turf/sky.dmi'
	icon_state = ""

/turf/floor/broken_floor/New()
	..()
	if (z > 1)
		floorbelowz = locate(x, y, z-1)
	else
		floorbelowz = locate(x, y, 1)

	spawn(5)
		update_icon()

	for(var/atom/movable/AM in src.contents)
		Entered(AM)

/turf/floor/broken_floor/Entered(atom/movable/A, atom/old_loc)
	. = ..()
	if (!A || !A.loc)
		return
	if (isobserver(A) || storey_spared_opening(A))
		return
	for (var/obj/covers/C in src)
		if (istype(C, /obj/covers))
			return
	for (var/obj/structure/multiz/ladder/LD in src)
		if (istype(LD, /obj/structure/multiz/ladder))
			return
	if (trapdoor_shut_at(src))
		return
	for(var/obj/structure/voyage/grid/G in src)
		if(G.opened == FALSE)
			return
	if (castle_trapdoor_holds(src, A))
		return
	if (floorbelowz)
		// Open air over stairs is a stairwell: walk down instead of falling.
		if (!push_dir && stairs_soft_descent(A, floorbelowz))
			return
		if (istype(A, /mob))
			if(push_dir)
				A.forceMove(get_step(src,push_dir))
				return
			if (ishuman(A))
				var/mob/living/human/H = A
				H.fall_to_lower_level(locate(x, y, z - 1), TRUE, old_loc)
				return
			if (!A.persistence_set_z(A.z - 1))
				return
			canopy_fall_impact(get_turf(A), storey_top_floor(get_turf(A)), A)
			A.visible_message("[A] falls from the level above and slams into the floor!", "You land on the floor.", "You hear a soft whoosh and a crunch.")

		if (istype(A, /obj))
			if (istype(A, /obj/item/projectile) || istype(A, /obj/effect) || istype(A, /obj/covers) || istype(A, /obj/structure/barricade/ship/mast) || istype(A, /obj/structure/voyage/grid) || istype(A, /obj/structure/cannon/modern/naval))
				return
			else
				if(push_dir)
					A.forceMove(get_step(src,push_dir))
					return
				if (!A.persistence_set_z(A.z - 1))
					return
				A.visible_message("\The [A] falls from the level above and slams into the floor!", "You hear something slam into the deck.")
				if (isitem(A))
					falling_item_strike(A, get_turf(A))
				else
					canopy_fall_impact(get_turf(A), storey_top_floor(get_turf(A)), A)

// These two fields belong to the synchronous descent, not the character save.
/mob/living/human/var/tmp/list/lower_level_fall
/mob/living/human/var/tmp/turf/jump_down_edge_target

// Building sky and legacy holes share one impact at the actual landing tile.
// Entered() can recurse through the next hole before forceMove() returns.
// walked_from: where the body stepped off from, so it can catch that edge.
/mob/living/human/proc/fall_to_lower_level(turf/destination, legacy = FALSE, turf/walked_from = null)
	if (!destination || destination == loc || !persistence_movement_allowed(src, destination))
		return FALSE
	var/first = !lower_level_fall
	var/controlled = first && jump_down_edge_target == loc
	// Stepped off an edge by accident: try to catch it (gap_jump.dm).
	if (first && !controlled && edge_grab_on_walk_off(walked_from))
		return FALSE
	if (first)
		lower_level_fall = list(0, null)
	var/list/fall = lower_level_fall
	// Bound malformed/cyclic plane links without relying on numeric z ordering.
	if (fall[1] >= world.maxz)
		return FALSE
	var/turf/origin = loc
	fall[1]++
	fall[2] = destination
	var/moved
	if (legacy && !istype(destination, /turf/sky/building) && !istype(destination, /turf/floor/broken_floor))
		moved = persistence_set_loc(destination)
	else
		moved = forceMove(destination)
	if (!moved && loc == origin)
		fall[1]--
		fall[2] = origin
	if (first)
		lower_level_fall = null
		if (moved && !QDELETED(src) && loc == fall[2] && fall[1] > 0)
			resolve_lower_level_impact(loc, fall[1], controlled)
	return moved

/mob/living/human/proc/resolve_lower_level_impact(turf/landing, levels, controlled)
	canopy_fall_impact(landing, storey_top_floor(landing), src)
	var/mob/living/human/cushion
	if (stat != DEAD)
		for (var/mob/living/human/H in landing) // any storey: the landing is on the level below
			if (H != src && H.loc == landing && H.stat != DEAD && !QDELETED(H) && !(H.status_flags & GODMODE))
				cushion = H
				break
	var/list/rolls = list()
	var/total = 0
	for (var/part in list("head", "chest", "l_leg", "r_leg", "l_arm", "r_arm"))
		var/damage = 0
		for (var/i = 1 to levels)
			damage += rand(0, 25)
		rolls[part] = damage
		total += damage
	// A body absorbs at most a quarter of the blow and never more than 18.
	// Spend that relief across the hit zones; another body never adds to it.
	var/relief = cushion ? min(18, round(total / 4)) : 0
	var/remaining = total
	var/budget = relief
	playsound(landing, 'sound/effects/gore/fallsmash.ogg', 50, TRUE)
	if (cushion)
		visible_message(SPAN_DANGER("[src] lands on [cushion]!"), SPAN_WARNING("You land on [cushion], softening the impact."))
		to_chat(cushion, SPAN_DANGER("[src] lands on you and knocks you down!"))
		cushion.apply_damage(min(45, max(1, relief) + 8 * (levels - 1)), BRUTE, "chest")
		cushion.Weaken(min(5, 1 + levels))
		cushion.updatehealth()
	else
		visible_message(SPAN_WARNING("[src] drops from above and hits the ground!"), SPAN_WARNING("You hit the ground hard."))
	note_blow("drop", null, min(3, levels), null) // death_blow.dm
	Stun(controlled && levels == 1 ? 3 : 6)
	for (var/part in rolls)
		var/damage = rolls[part]
		var/absorbed = remaining ? round(budget * damage / remaining) : 0
		remaining -= damage
		budget -= absorbed
		apply_damage(damage - absorbed, BRUTE, part)
	updatehealth()

/turf/floor/broken_floor/attackby(mob/user)
	var/your_dir = "NORTH"

	switch (user.dir)
		if (NORTH)
			your_dir = "NORTH"
		if (SOUTH)
			your_dir = "SOUTH"
		if (EAST)
			your_dir = "EAST"
		if (WEST)
			your_dir = "WEST"

	var/covers_time = 80

	if (ishuman(user))
		var/mob/living/human/H = user
		covers_time /= H.getStatCoeff("strength")
		covers_time /= (H.getStatCoeff("crafting") * H.getStatCoeff("crafting"))

	if (WWinput(user, "This will start building a floor cover [your_dir] of you.", "Floor Cover Construction", "Continue", list("Continue", "Stop")) == "Continue")
		visible_message("<span class='danger'>[user] starts constructing the floor cover.</span>", "<span class='danger'>You start constructing the floor cover.</span>")
		if (do_after(user, covers_time, user.loc))
			var/floor_refusal = tile_build_refusal(get_step(user, user.dir), /obj/covers/repairedfloor)
			if (floor_refusal)
				to_chat(user, SPAN_WARNING(floor_refusal))
				return
			qdel(src)
			new/obj/covers/repairedfloor(get_step(user, user.dir), user)
			visible_message("<span class='danger'>[user] finishes placing the floor cover.</span>")
			if (ishuman(user))
				var/mob/living/human/H = user
				H.adaptStat("crafting", 3)
		return
	return
