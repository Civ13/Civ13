// Subsidence of the land above (phase 2d of the underground storeys plan,
// docs/rock-storeys.md "Subsidence of the land above").
//
// A wide unpropped working in a soft bed close under the surface (storeys -3
// to -5) lets the land over it settle. A working is wide where at least
// ROCK_SUBSIDENCE_SPAN of the nine tiles round a gallery tile are dug: a hall,
// not a tunnel or a two-wide drift. Each time a face breaks and the roof holds,
// the widest unpropped tile round it may move the ground over it on one stage
// (better the deeper the working, ROCK_SUBSIDENCE_CHANCE_*):
// - first the ground cracks: a warning and nothing more;
// - then it sinks into a shallow hollow, or, where something is built on it,
//   the building takes damage instead. A wall or floor that breaks lets the
//   roofs and storeys it held come down through the shared collapse queue
//   (building_collapse.dm).
// Only buildings collapse (Val's rule): the ground never opens into the
// workings, natural rock walls take nothing, and the gallery stays as dug.
// A prop on the storey stops it (rock_gallery_held), and a sunk hollow can be
// shovelled level again once nothing unpropped is left under it.

#define ROCK_SUBSIDENCE_DEEPEST -5 // the lowest storey whose workings move the land
#define ROCK_SUBSIDENCE_SPAN 7 // dug tiles of the nine round a gallery tile that make it a wide working
#define ROCK_SUBSIDENCE_CHANCE_TOP 30 // percent per face broken, storey -3
#define ROCK_SUBSIDENCE_CHANCE_STEP 10 // less for each storey deeper
#define ROCK_SUBSIDENCE_DAMAGE 0.4 // share of a wall's or floor's strength one settling takes
#define ROCK_SUBSIDENCE_LEVEL_TIME 50

// The mark on the land over a working that has started to settle.
/obj/structure/land_subsidence
	name = "cracked ground"
	desc = "The ground here is cracked."
	icon = 'icons/turf/walls.dmi'
	icon_state = "cracks1"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.05
	not_movable = TRUE
	not_disassemblable = TRUE
	// 1: cracked; 2: sunk into a hollow.
	var/stage = 1

/obj/structure/land_subsidence/after_load()
	. = ..()
	subsidence_look()

/// Sets the mark's name and look for its stage.
/obj/structure/land_subsidence/proc/subsidence_look()
	if (stage >= 2)
		name = "sunken ground"
		desc = "The ground here has sunk into a shallow hollow over old workings."
		icon_state = "cracks3"
	else
		name = "cracked ground"
		desc = "The ground here is cracked, as if something gave way beneath it."
		icon_state = "cracks1"

/obj/structure/land_subsidence/examine(mob/user)
	. = ..()
	if (rock_subsidence_active(get_turf(src)))
		to_chat(user, SPAN_WARNING("Wide workings under it are unpropped: it may sink further, and anything built here may be damaged."))
	else
		to_chat(user, SPAN_NOTICE("The workings under it are held now. A shovel can level it."))

/obj/structure/land_subsidence/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/material/shovel))
		return ..()
	var/turf/T = get_turf(src)
	if (rock_subsidence_active(T))
		to_chat(user, SPAN_WARNING("The ground is still settling. Prop the workings under it first."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts levelling \the [src]."), SPAN_NOTICE("You start levelling \the [src]."))
	if (!do_after(user, ROCK_SUBSIDENCE_LEVEL_TIME, src) || QDELETED(src))
		return TRUE
	if (rock_subsidence_active(T))
		to_chat(user, SPAN_WARNING("The ground is still settling. Prop the workings under it first."))
		return TRUE
	to_chat(user, SPAN_NOTICE("You level the ground."))
	qdel(src)
	return TRUE

/// Percent chance a wide unpropped working on storey moves the land over it per face broken, or 0.
/proc/rock_subsidence_chance(storey)
	if (!rock_storey(storey) || storey < ROCK_SUBSIDENCE_DEEPEST)
		return 0
	return ROCK_SUBSIDENCE_CHANCE_TOP - (ROCK_STOREY_TOP - storey) * ROCK_SUBSIDENCE_CHANCE_STEP

/// TRUE when the gallery tile of storey at T is part of a wide unpropped working close enough under the land to move it.
/proc/rock_subsidence_wide(turf/T, storey)
	if (!T || !rock_subsidence_chance(storey) || !loft_at(T, storey))
		return FALSE
	if (!rock_roof_fall_bed_chance(rock_strata_at(T, storey)) || rock_prop_near(T, storey))
		return FALSE
	return rock_subsidence_dug(T, storey) >= ROCK_SUBSIDENCE_SPAN

/// How many of the nine tiles round T, itself included, are dug on storey.
/proc/rock_subsidence_dug(turf/T, storey)
	. = 0
	for (var/turf/N in range(1, T))
		if (loft_at(N, storey))
			.++

/// TRUE when a wide unpropped working still lies under T on any storey that moves the land.
/proc/rock_subsidence_active(turf/T)
	if (!T)
		return FALSE
	for (var/s = ROCK_STOREY_TOP to ROCK_SUBSIDENCE_DEEPEST step -1)
		if (rock_subsidence_wide(T, s))
			return TRUE
	return FALSE

/// The widest unpropped working tile of storey round T (T included) whose land may move, or null.
/proc/rock_subsidence_spot(turf/T, storey)
	if (!T || !rock_subsidence_chance(storey))
		return null
	var/best = 0
	for (var/turf/N in range(1, T))
		if (!rock_subsidence_wide(N, storey))
			continue
		var/dug = rock_subsidence_dug(N, storey)
		if (dug > best)
			best = dug
			. = N

/// Rolls subsidence after a face broke onto T on storey with its roof held. Returns the mark moved, or null.
/proc/rock_subsidence_roll(turf/T, storey)
	var/turf/spot = rock_subsidence_spot(T, storey)
	if (!spot || !prob(rock_subsidence_chance(storey)))
		return null
	rock_subsidence_tell(spot, storey, "Grit sifts down from the roof, and the rock overhead groans.")
	return rock_subsidence_settle(spot)

/// Moves the land on T one stage: cracks, then a hollow, or damage to what is built on it. Returns the mark.
/proc/rock_subsidence_settle(turf/T)
	if (!T)
		return null
	var/obj/structure/land_subsidence/S = locate() in T // any storey: one subsidence marker per tile
	if (!S)
		S = new(T)
		S.subsidence_look()
		rock_subsidence_tell(T, 0, "The ground cracks with a dull crunch.")
		return S
	if (rock_subsidence_building(T))
		rock_subsidence_strike(T)
		return S
	if (S.stage < 2)
		S.stage = 2
		S.subsidence_look()
		rock_subsidence_tell(T, 0, "The cracked ground slumps into a shallow hollow.")
	return S

/// TRUE when something built stands on the land at T: a built wall, a wall or floor cover, a roof, or a house storey.
/proc/rock_subsidence_building(turf/T)
	if (istype(T, /turf/wall) && !istype(T, /turf/wall/rockwall))
		return TRUE
	for (var/obj/covers/C in T)
		if (!QDELETED(C))
			return TRUE
	for (var/obj/roof/R in T)
		if (!QDELETED(R))
			return TRUE
	for (var/obj/structure/loft/P in T)
		if (P.structural && P.storey > 0 && !QDELETED(P))
			return TRUE
	return FALSE

/// Damages what is built on T as the land under it settles; a part that breaks lets what it held come down.
/proc/rock_subsidence_strike(turf/T)
	playsound(T, 'sound/effects/rocksfalling.ogg', 50, 0, 1)
	rock_subsidence_tell(T, 0, "The ground under the building settles, and its walls crack and groan!")
	for (var/obj/covers/C in T)
		if (QDELETED(C))
			continue
		C.health -= C.maxhealth * ROCK_SUBSIDENCE_DAMAGE
		C.try_destroy()
	if (istype(T, /turf/wall) && !istype(T, /turf/wall/rockwall))
		var/turf/wall/W = T
		var/material/WM = W.effective_material()
		W.take_damage((WM ? WM.integrity : 150) * ROCK_SUBSIDENCE_DAMAGE)
	for (var/obj/roof/R in range(1, T))
		R.collapse_check()
	storey_recheck_around(T, 2)

/// Tells those on storey within sight of T what they notice.
/proc/rock_subsidence_tell(turf/T, storey, message)
	for (var/mob/living/M in range(5, T))
		if (M.client && storey_of(M) == storey)
			to_chat(M, SPAN_WARNING(message))

#undef ROCK_SUBSIDENCE_DEEPEST
#undef ROCK_SUBSIDENCE_SPAN
#undef ROCK_SUBSIDENCE_CHANCE_TOP
#undef ROCK_SUBSIDENCE_CHANCE_STEP
#undef ROCK_SUBSIDENCE_DAMAGE
#undef ROCK_SUBSIDENCE_LEVEL_TIME
