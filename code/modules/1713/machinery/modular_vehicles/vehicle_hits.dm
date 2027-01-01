// People and animals hit by a vehicle.
//
// A light touch shoves a person back and staggers them: for a few seconds they can't keep a straight course. A hard hit, or
// another one before they have found their feet, knocks them over and to the side. Whoever lies in the way is driven over,
// which hurts most of all. Nothing that is hit disappears: the dead stay, with what they wore and carried.
//
// How hard it is comes from the gear and the weight (axis.dm get_weight()). Frame vehicles and ships call hit_body();
// carriages (carriage.dm) have their own harm and share the stagger.

#define VEHICLE_HIT_CAR_WEIGHT 500 // what a loaded car weighs: it hits with the force of its gear
#define VEHICLE_HIT_LEAST 0.5      // what a very light vehicle still has of that
#define VEHICLE_HIT_MOST 3         // and the most a heavy one has
#define VEHICLE_HIT_KNOCKS 1.75    // from this force on nobody keeps their feet
#define VEHICLE_HIT_AGAIN 4        // one pass of a vehicle is one hit, however many of its frames touch
#define VEHICLE_STAGGER_TIME 40

/mob/living
	var/tmp/vehicle_hit_at = -100      // when a vehicle last hit it
	var/tmp/vehicle_stagger_until = 0  // until when another hit knocks it over

/// Returns how hard this vehicle hits a body at its present gear: 1 for a car in first gear.
/obj/structure/vehicleparts/axis/proc/hit_force()
	return max(1, abs(currentspeed)) * clamp(current_weight / VEHICLE_HIT_CAR_WEIGHT, VEHICLE_HIT_LEAST, VEHICLE_HIT_MOST)

/// Hits L with frame FR of this vehicle.
/obj/structure/vehicleparts/axis/proc/hit_body(mob/living/L, obj/structure/vehicleparts/frame/FR)
	if (QDELETED(L))
		return
	if (L.stat == DEAD || world.time - L.vehicle_hit_at < VEHICLE_HIT_AGAIN)
		clear_way(L)
		return
	if (driver)
		L.lastattacker = driver
		if (L.ckey)
			log_attack("[key_name(driver)] hit [key_name(L)] with \the [src] in gear [currentspeed].")
	playsound(L, 'sound/effects/bang.ogg', 60, TRUE)
	var/how = L.vehicle_blow(hit_force(), ram_dir(), src)
	switch (how)
		if ("stagger")
			visible_message(SPAN_WARNING("\The [src] bumps into \the [L]!"), SPAN_WARNING("You bump into \the [L]!"))
		if ("over")
			visible_message(SPAN_DANGER("\The [src] runs over \the [L]!"), SPAN_DANGER("You run over \the [L]!"))
		else
			visible_message(SPAN_DANGER("\The [src] knocks \the [L] over!"), SPAN_DANGER("You knock \the [L] over!"))
	if (how != "stagger")
		clear_way(L)
	outbreak_hit(L, FR)

/// Moves a body or an item to the side of this vehicle's way, or ahead of it where there is no room beside it: whatever is on a frame's tile rides along. Returns whether it did.
/obj/structure/vehicleparts/axis/proc/clear_way(atom/movable/L)
	var/mob/M = L
	if (QDELETED(L) || !isturf(L.loc) || (istype(M) && M.buckled))
		return FALSE
	var/heading = ram_dir()
	var/list/sides = list(turn(heading, 90), turn(heading, -90))
	if (prob(50))
		sides.Swap(1, 2)
	var/list/reached = list(L.loc, L.loc)
	for (var/far in 1 to 4)
		for (var/n in 1 to 2)
			var/turf/T = reached[n] && get_step(reached[n], sides[n])
			reached[n] = vehicle_hit_room(T) ? T : null
			if (T && reached[n] && !in_way(T))
				L.forceMove(T)
				return TRUE
	var/turf/ahead = get_step(L, heading)
	return vehicle_hit_room(ahead) && L.forceMove(ahead)

/// Moves bodies lying on the tile that frame FR comes onto out of this vehicle's way, those it has just killed among them.
/obj/structure/vehicleparts/axis/proc/clear_bodies(obj/structure/vehicleparts/frame/FR)
	var/turf/T = get_step(FR, ram_dir())
	if (!T || (locate(/obj/structure/vehicleparts/frame) in T)) // any storey: vehicles stand on the ground
		return
	for (var/obj/structure/outbreak_body/B in T) // any storey: vehicle_ground_leaves() checks the storey
		if (!vehicle_ground_leaves(B, T, src) && !clear_way(B))
			clear_body(B)

/// Returns whether this vehicle comes over T if it goes straight on.
/obj/structure/vehicleparts/axis/proc/in_way(turf/T)
	var/back = turn(ram_dir(), 180)
	for (var/n in 1 to 4)
		T = get_step(T, back)
		var/obj/structure/vehicleparts/frame/F = T && (locate(/obj/structure/vehicleparts/frame) in T) // any storey: vehicles stand on the ground
		if (F)
			return F.axis == src
	return FALSE

/// Returns whether a body that is thrown aside can land on T.
/proc/vehicle_hit_room(turf/T)
	if (!T || T.density || (locate(/obj/structure/vehicleparts/frame) in T) || (locate(/obj/effect/pseudovehicle) in T)) // any storey: vehicles stand on the ground
		return FALSE
	for (var/obj/O in T) // any storey: a wall on any of them is reason enough to look further
		if (O.density && !(O.flags & ON_BORDER))
			return FALSE
	return TRUE

/// Takes a blow of this force from vehicle V going that way. Returns "stagger", "down" or "over" (it lay in the way).
/mob/living/proc/vehicle_blow(force, heading, atom/movable/V)
	vehicle_hit_at = world.time
	var/mob/living/human/person = src
	if (istype(person))
		person.note_blow("ram", heading ? dir2angle(heading) : null, clamp(force, 1, 3), null) // death_blow.dm
	if (lying || prone)
		adjustBruteLoss(round(rand(16, 26) * force))
		return "over"
	adjustBruteLoss(round(rand(9, 16) * force))
	if (QDELETED(src))
		return "down"
	if (force < VEHICLE_HIT_KNOCKS && vehicle_stagger_until <= world.time && !buckled && vehicle_shoved(heading))
		vehicle_stagger(V)
		return "stagger"
	vehicle_knock_down(force)
	return "down"

/// Moves this body a tile that way. Returns whether there was room, which there isn't in or under a vehicle.
/mob/living/proc/vehicle_shoved(way)
	var/turf/was = loc
	var/turf/T = get_step(was, way)
	if (!istype(was) || !T || T.density || (locate(/obj/structure/vehicleparts/frame) in T)) // any storey: vehicles stand on the ground
		return FALSE
	step(src, way)
	return !QDELETED(src) && loc != was

/// Loses its footing for a moment without falling.
/mob/living/proc/vehicle_stagger(atom/movable/V)
	vehicle_stagger_until = world.time + VEHICLE_STAGGER_TIME
	setClickCooldown(8)

/mob/living/human/vehicle_stagger(atom/movable/V)
	..()
	confused = max(confused, 2)
	stop_sprint()
	body_motion_knockback(V)
	if (client)
		shake_camera(src, 2, 1)
	to_chat(src, SPAN_DANGER("\The [V] sends you stumbling!"))

/// Falls from a blow of this force.
/mob/living/proc/vehicle_knock_down(force)
	vehicle_stagger_until = world.time + VEHICLE_STAGGER_TIME
	Weaken(clamp(round(2 + force), 2, 6))

/mob/living/human/vehicle_knock_down(force)
	..()
	if (client)
		shake_camera(src, 4, 2)

/// Moves a body out from under a vehicle that turned over it, to the nearest open ground the turn doesn't touch.
/obj/structure/vehicleparts/axis/proc/clear_body(atom/movable/L)
	for (var/far in 1 to 8)
		for (var/turf/T in orange(far, L.loc))
			if (get_dist(T, L) == far && T.vehicle_transforming != src && vehicle_hit_room(T))
				L.forceMove(T)
				return TRUE
	return FALSE

#undef VEHICLE_HIT_CAR_WEIGHT
#undef VEHICLE_HIT_LEAST
#undef VEHICLE_HIT_MOST
#undef VEHICLE_HIT_KNOCKS
#undef VEHICLE_HIT_AGAIN
#undef VEHICLE_STAGGER_TIME
