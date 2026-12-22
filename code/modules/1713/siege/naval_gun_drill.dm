// ============================================================
// Gun drill and shot splashes
// ------------------------------------------------------------
// After a broadside the gun crews run their drill: every gun that fired with
// a crewman of her ship standing at it is sponged, loaded and run out again
// from shot within reach (on the deck beside the gun or in a crate next to
// it). The more hands at a gun, the sooner it is ready: ten seconds for one,
// down to four for a full crew.
// A shot that falls into open water throws up a column of spray instead of
// bursting on nothing.
// ============================================================

#define GUN_DRILL_BASE 100       // Ticks for one man to reload.
#define GUN_DRILL_PER_HAND 30    // Ticks saved by each extra hand.
#define GUN_DRILL_FASTEST 40

// The crew standing at a gun: conscious people within a step of it, aboard
// the ship the gun belongs to.
/// Returns the list of crew standing near cannon C on its ship.
/proc/gun_drill_crew(obj/structure/cannon/C)
	. = list()
	var/ship = broadside_gun_ship(C)
	if (!ship)
		return
	for (var/mob/living/human/H in range(1, C))
		if (storey_out_of_reach(C, H))
			continue
		if (H.stat != CONSCIOUS || H.restrained() || !isturf(H.loc))
			continue
		if (broadside_ship_of(get_turf(H)) != ship)
			continue
		. += H

/// Returns the time a gun drill takes for the given number of crew, faster with more hands.
/proc/gun_drill_time(crew)
	return max(GUN_DRILL_FASTEST, GUN_DRILL_BASE - GUN_DRILL_PER_HAND * max(0, crew - 1))

// A round for the gun within reach: loose beside it, or in a crate next to it.
/// Returns the round that crew can load into cannon C from nearby, or null if none.
/proc/gun_drill_round(obj/structure/cannon/C)
	if (!C.ammotype)
		return null
	for (var/turf/T in range(1, C))
		for (var/obj/item/I in storey_contents(T, C))
			if (istype(I, C.ammotype))
				return I
		for (var/obj/structure/closet/crate/K in storey_contents(T, C))
			if (K.opened)
				continue
			for (var/obj/item/I in K)
				if (istype(I, C.ammotype))
					return I
	return null

// Called for each gun a broadside fired (naval_broadside.dm).
/// Called after cannon C fires, to start its crew's reload drill. Returns FALSE if the cannon is gone.
/proc/gun_drill_after_fire(obj/structure/cannon/C)
	if (QDELETED(C))
		return FALSE
	var/list/crew = gun_drill_crew(C)
	if (!crew.len)
		return FALSE
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(gun_drill_reload), C), gun_drill_time(crew.len))
	return TRUE

/// Reloads cannon C using its nearby crew. Returns FALSE when it cannot be reloaded.
/proc/gun_drill_reload(obj/structure/cannon/C)
	if (QDELETED(C) || C.broken || C.loaded.len >= C.max_loaded)
		return FALSE
	var/list/crew = gun_drill_crew(C)
	if (!crew.len)
		return FALSE
	var/obj/item/I = gun_drill_round(C)
	if (!I)
		for (var/mob/living/human/H in crew)
			to_chat(H, SPAN_WARNING("The crew of \the [C] sponge it out, but there is no shot within reach to load."))
		return FALSE
	I.forceMove(C)
	C.loaded += I
	playsound(get_turf(C), 'sound/effects/lever.ogg', 60, TRUE)
	for (var/mob/living/human/H in crew)
		to_chat(H, SPAN_NOTICE("Sponge, load, ram, run out: the crew of \the [C] have it ready to fire."))
	return TRUE

// ---- splashes ------------------------------------------------------------

/obj/effect/shot_splash
	name = "splash"
	icon = 'icons/effects/shot_splash.dmi'
	icon_state = "shot_splash"
	anchored = TRUE
	mouse_opacity = 0
	should_save = FALSE
	layer = MOB_LAYER + 1

/obj/effect/shot_splash/New()
	..()
	// The spray plays once in 8 frames.
	addtimer(CALLBACK(src, PROC_REF(expire)), 8)

/// Deletes the shot splash effect.
/obj/effect/shot_splash/proc/expire()
	qdel(src)

// TRUE when a shot landing on T falls into open water: a water turf with no
// ship, boat or building on it.
/// Returns TRUE when a shot landing on turf T falls into open water rather than a ship.
/proc/shot_lands_in_water(turf/T)
	if (!istype(T, /turf/floor/beach/water))
		return FALSE
	if (craft_at(T))
		return FALSE
	for (var/obj/O in T) // any storey: a falling shell strikes whatever stands on the tile
		if (O.density || istype(O, /obj/covers) || istype(O, /obj/structure/vehicleparts))
			return FALSE
	return TRUE

// Called where a cannon shot lands (siege/piece.dm). TRUE when it fell into
// open water and only threw up spray.
/// Spawns a splash on turf T if a cannon shot landed in water there. Returns TRUE when it did.
/proc/cannon_shot_splash(turf/T)
	if (!shot_lands_in_water(T))
		return FALSE
	new /obj/effect/shot_splash(T)
	playsound(T, 'sound/effects/watersplash.ogg', 100, TRUE, 8)
	for (var/mob/living/M in range(1, T))
		if (M.client)
			to_chat(M, SPAN_WARNING("A shot plunges into the water beside you and drenches you with spray!"))
	return TRUE

#undef GUN_DRILL_BASE
#undef GUN_DRILL_PER_HAND
#undef GUN_DRILL_FASTEST
