// Farm machinery (Val, 2026-11-30): farming beyond hand tools and the ox
// plough, from the scythe to the tractor-drawn combine.
//
// - Scythe (Iron Tools): reaping a ripe crop with a scythe also reaps the
//   ripe crops either side of it.
// - Seed drill (Advanced Agriculture): drawn by a horse or an ox, it sows the
//   seed packed in its box into each empty ploughed tile of a three-tile
//   swath, and spreads superphosphate from its hopper as it goes.
// - Reaping machine (Advanced Agriculture): drawn by a horse or an ox, it
//   reaps the ripe crops of a three-tile swath into its box.
// - Superphosphate: bone ash and sulphuric acid, the first factory
//   fertiliser. It only goes into a seed drill's hopper.
// - Gang plough (Automobiles): towed behind a car or tractor, it ploughs a
//   three-tile swath.
// - Combine harvester (Power Tools): towed behind a car or tractor, it reaps
//   a five-tile swath into its grain tank.
//
// Animal-drawn implements are hitched carts (cart_hitch.dm); motor-drawn ones
// are cargo trailers (surface_rovers.dm). Both work the ground each time they
// roll onto a new tile.

#define DRILL_HOPPER_UNITS 60 // superphosphate a seed drill's hopper holds
#define DRILL_FERTILISER_UNITS 1 // spent on each tile it sows
#define DRILL_FERTILISER_VALUE 40 // soil nutrition each of those units adds

// ---- shared helpers ------------------------------------------------------

// The tiles across a swath of the given width, centred on T, across d.
/// Returns the turfs in a swath of the given width in front of T, facing direction d.
/proc/farm_swath(turf/T, d, width = 3)
	. = list()
	if (!T)
		return
	if (!(d in cardinal))
		d = SOUTH
	. += T
	var/reach = round((width - 1) / 2)
	for (var/side in list(turn(d, 90), turn(d, -90)))
		var/turf/S = T
		for (var/i = 1 to reach)
			S = get_step(S, side)
			if (!S)
				break
			. += S

// A field crop a machine can reap: ripe, alive and not a tree.
/// Returns TRUE when P is a ripe crop, not a tree, that can be reaped.
/proc/farm_reapable(obj/structure/farming/plant/P)
	if (!istype(P) || QDELETED(P) || istype(P, /obj/structure/farming/plant/tree))
		return FALSE
	return P.readyHarvest()

// Reaps P where it stands and returns the seed and crop it left on its tile.
/// Harvests the ripe crop P and returns the list of items it produced.
/proc/farm_reap(obj/structure/farming/plant/P)
	var/turf/T = get_turf(P)
	if (!T || !farm_reapable(P))
		return list()
	var/list/before = list()
	for (var/obj/item/I in T) // any storey: compares the tile before and after reaping
		before += I
	P.spawn_seeds(0)
	P.spawn_produce(0, before)
	P.crop_gene_extra_yield(before)
	qdel(P)
	. = list()
	for (var/obj/item/I in T) // any storey: compares the tile before and after reaping
		if (!(I in before))
			. += I

// TRUE when a draft team or a tow could plough T into a field, as the ox
// plough does (farm_animals.dm).
/// Returns TRUE when turf T can be ploughed.
/proc/farm_ploughable(turf/T)
	if (!T || T.density || T.weather_snow > 0 || (locate(/obj/covers) in T))
		return FALSE
	if (storey_locate_at(/obj/structure/farming/plant, T, 0))
		return FALSE
	if (istype(T, /turf/floor/grass/jungle) || istype(T, /turf/floor/dirt/burned) || istype(T, /turf/floor/dirt/jungledirt))
		return FALSE
	if (istype(T, /turf/floor/dirt/underground) || istype(T, /turf/floor/dirt/dust) || istype(T, /turf/floor/dirt/ploughed))
		return FALSE
	return istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt)

// ---- scythe ---------------------------------------------------------------

// The ripe crops beside A that a scythe stroke from user also reaps.
/// Returns the ripe crops a scythe swing by user at A would also cut.
/proc/scythe_sweep_targets(atom/A, mob/user)
	. = list()
	if (!farm_reapable(A) || !user)
		return
	var/turf/T = get_turf(A)
	var/d = get_dir(user, T)
	if (!(d in cardinal))
		d = user.dir
	for (var/turf/S in farm_swath(T, d, 3))
		if (S == T)
			continue
		for (var/obj/structure/farming/plant/P in storey_contents(S, user))
			if (farm_reapable(P))
				. += P

// A scythe's sweep reaps the ripe crops either side of the one struck.
/obj/item/weapon/material/scythe/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	var/list/sweep = ishuman(user) ? scythe_sweep_targets(A, user) : list()
	. = ..()
	for (var/obj/structure/farming/plant/P in sweep)
		if (farm_reapable(P) && user && !user.incapacitated())
			P.attackby(src, user)

// ---- superphosphate -------------------------------------------------------

/datum/reagent/superphosphate
	name = "Superphosphate"
	id = "superphosphate"
	description = "Bone ash dissolved in sulphuric acid: a strong field fertiliser, spread from a seed drill's hopper."
	reagent_state = SOLID
	color = "#D8D0B8"

/datum/chemical_reaction/superphosphate
	name = "Superphosphate (bone ash, sulphuric acid)"
	id = "superphosphate"
	result = "superphosphate"
	required_reagents = list("bone_ash" = 2, "sacid" = 1)
	result_amount = 3

// ---- seed drill (horse or ox) ---------------------------------------------

/obj/structure/closet/crate/cart/seed_drill
	name = "seed drill"
	desc = "A seed box on two wheels with a row of coulters behind, drawn by a horse or an ox. Pack seed in the box, close it and hitch it up: it sows every empty ploughed tile of a three-tile swath. Pour superphosphate into its hopper to feed the soil as it sows."
	icon = 'icons/obj/farm_implements.dmi'
	icon_state = "seed_drill"
	icon_opened = "seed_drill"
	icon_closed = "seed_drill"
	storagecap = 20

/obj/structure/closet/crate/cart/seed_drill/New()
	..()
	create_reagents(DRILL_HOPPER_UNITS)

/obj/structure/closet/crate/cart/seed_drill/examine(mob/user)
	. = ..()
	var/seeds = 0
	for (var/obj/item/stack/farming/seeds/S in contents)
		seeds += S.amount
	to_chat(user, "Its box holds [seeds] seed[seeds == 1 ? "" : "s"][opened ? " (close the lid to sow)" : ""]. Its hopper holds [reagents ? round(reagents.get_reagent_amount("superphosphate")) : 0] of [DRILL_HOPPER_UNITS] units of superphosphate.")

/obj/structure/closet/crate/cart/seed_drill/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents && W.reagents.has_reagent("superphosphate"))
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("Open \the [W] before pouring fertilizer into the hopper."))
			return TRUE
		var/space = reagents.maximum_volume - reagents.total_volume
		var/amount = min(space, W.reagents.get_reagent_amount("superphosphate"))
		if (amount <= 0)
			to_chat(user, SPAN_WARNING("\The [src]'s hopper is full."))
			return TRUE
		W.reagents.remove_reagent("superphosphate", amount)
		reagents.add_reagent("superphosphate", amount)
		to_chat(user, SPAN_NOTICE("You pour [round(amount)] units of superphosphate into \the [src]'s hopper."))
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers))
		to_chat(user, SPAN_WARNING("Only superphosphate goes in \the [src]'s hopper."))
		return TRUE
	return ..()

/obj/structure/closet/crate/cart/seed_drill/follow_leader(turf/left = null, swing = FALSE)
	var/turf/before = loc
	. = ..()
	if (. && isturf(loc) && loc != before)
		drill(isturf(before) ? get_dir(before, loc) : dir)

// The first seed in the box that may be sown on T, or null.
/// Returns a seed stack in the drill that can be planted on turf T, or null.
/obj/structure/closet/crate/cart/seed_drill/proc/seed_for(turf/T)
	for (var/obj/item/stack/farming/seeds/S in contents)
		if (S.amount > 0 && !S.planting_error(T))
			return S
	return null

// Sows and feeds the swath behind a draft team; returns the tiles sown.
/// Sows seeds on ploughed turf in a swath in direction d behind the drill. Returns the number of tiles sown.
/obj/structure/closet/crate/cart/seed_drill/proc/drill(d)
	if (opened || !hitched_to)
		return 0
	var/sown = 0
	for (var/turf/floor/dirt/ploughed/T in farm_swath(get_turf(src), d, 3))
		if (!T.is_plowed || T.density || (storey_locate(/obj/structure/farming/plant, T, src)))
			continue
		var/obj/item/stack/farming/seeds/S = seed_for(T)
		if (!S)
			continue
		S.spawn_plant(T)
		S.use(1)
		sown++
		if (reagents.get_reagent_amount("superphosphate") >= DRILL_FERTILISER_UNITS)
			reagents.remove_reagent("superphosphate", DRILL_FERTILISER_UNITS)
			T.soil_nutrition = min(T.max_soil_nutrition, T.soil_nutrition + DRILL_FERTILISER_VALUE)
	return sown

// ---- reaping machine (horse or ox) ---------------------------------------

/obj/structure/closet/crate/cart/reaper
	name = "reaping machine"
	desc = "A bull wheel driving a cutter bar and reel, drawn by a horse or an ox. Close the box and hitch it up: it reaps the ripe crops of a three-tile swath into its box."
	icon = 'icons/obj/farm_implements.dmi'
	icon_state = "reaper"
	icon_opened = "reaper"
	icon_closed = "reaper"
	storagecap = 40
	var/swath_width = 3

/obj/structure/closet/crate/cart/reaper/update_icon()
	icon_state = contents.len ? "reaper_full" : "reaper"

/obj/structure/closet/crate/cart/reaper/examine(mob/user)
	. = ..()
	to_chat(user, "Its box holds [contents.len] of [storagecap] loads[opened ? " (close the lid to reap)" : ""].")

/obj/structure/closet/crate/cart/reaper/follow_leader(turf/left = null, swing = FALSE)
	var/turf/before = loc
	. = ..()
	if (. && isturf(loc) && loc != before && !opened && hitched_to)
		if (farm_machine_reap(src, isturf(before) ? get_dir(before, loc) : dir, swath_width, storagecap))
			update_icon()

// Reaps the ripe crops of a swath across d behind machine M into M, as long as
// it has room; the rest is left on the ground. Returns the crops reaped.
/// Reaps ripe crops in a swath in front of machine M, up to cap. Returns how many were reaped.
/proc/farm_machine_reap(obj/structure/closet/M, d, width, cap)
	var/reaped = 0
	for (var/turf/T in farm_swath(get_turf(M), d, width))
		for (var/obj/structure/farming/plant/P in storey_contents(T, M))
			if (!farm_reapable(P))
				continue
			for (var/obj/item/I in farm_reap(P))
				if (M.contents.len < cap)
					I.forceMove(M)
			reaped++
	if (reaped)
		playsound(M.loc, 'sound/effects/shovelling.ogg', 30, TRUE)
	return reaped

// ---- gang plough (car or tractor) -----------------------------------------

/obj/structure/closet/crate/rover_trailer/gang_plough
	name = "gang plough"
	desc = "Three steel mouldboards in a row on a wheeled frame, towed behind a tractor or car. Hitch it up: it ploughs a three-tile swath as it is towed."
	icon = 'icons/obj/farm_implements.dmi'
	icon_state = "gang_plough"
	icon_opened = "gang_plough"
	icon_closed = "gang_plough"
	color = null
	storage_capacity = 0
	storagecap = 0

/obj/structure/closet/crate/rover_trailer/gang_plough/follow()
	var/turf/before = loc
	. = ..()
	if (. && isturf(loc) && loc != before)
		plough_swath(isturf(before) ? get_dir(before, loc) : dir)

/// Ploughs a swath of turf facing direction d. Returns the number of tiles ploughed.
/obj/structure/closet/crate/rover_trailer/gang_plough/proc/plough_swath(d)
	set_dir(d)
	var/ploughed = 0
	for (var/turf/T in farm_swath(get_turf(src), d, 3))
		if (!farm_ploughable(T))
			continue
		if (istype(T, /turf/floor/dirt/flooded))
			T.till_into_field(/turf/floor/dirt/ploughed/flooded)
		else
			T.till_into_field(/turf/floor/dirt/ploughed)
		ploughed++
	return ploughed

// ---- combine harvester (car or tractor) -----------------------------------

/obj/structure/closet/crate/rover_trailer/combine
	name = "combine harvester"
	desc = "A wide header and reel ahead of a threshing drum and grain tank, towed behind a tractor or car. Close the tank and hitch it up: it reaps the ripe crops of a five-tile swath."
	icon = 'icons/obj/farm_implements.dmi'
	icon_state = "combine"
	icon_opened = "combine"
	icon_closed = "combine"
	color = null
	storage_capacity = 80
	storagecap = 80

/obj/structure/closet/crate/rover_trailer/combine/examine(mob/user)
	. = ..()
	to_chat(user, "Its grain tank holds [contents.len] of [storagecap] loads[opened ? " (close it to reap)" : ""].")

/obj/structure/closet/crate/rover_trailer/combine/follow()
	var/turf/before = loc
	. = ..()
	if (. && isturf(loc) && loc != before && !opened)
		var/d = isturf(before) ? get_dir(before, loc) : dir
		set_dir(d)
		farm_machine_reap(src, d, 5, storagecap)

#undef DRILL_HOPPER_UNITS
#undef DRILL_FERTILISER_UNITS
#undef DRILL_FERTILISER_VALUE
