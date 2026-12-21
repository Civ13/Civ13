// Treadle sewing machine and belt-driven threshing machine.
//
// - Sewing machine (Ready-Made Clothing): a treadle machine on an iron stand.
//   It reuses ordinary tailoring (dressmaking.dm): cutting, sewing, minor
//   alterations and bag restyling done standing next to it take a third of
//   the hand time, while the machine runs. A worn garment used on it with a
//   sheet of cloth, wool cloth or leather in the other hand is patched whole
//   for that sheet. The tailor treadles it, so it needs no drive or power.
// - Threshing machine (Advanced Agriculture): a hopper machine
//   (hopper_machines.dm) run by a belt from a prime mover beside it or on a
//   line shaft (mechanical_power.dm), best a stationary steam engine. Fill its
//   feeder with wheat, oats, barley or rice and it threshes five sheaves a
//   step into seed grain and straw. Undriven, it does nothing.

#define SEWING_MACHINE_FACTOR 0.33 // share of hand time tailoring takes at the machine
#define SEWING_MEND_TIME 30 // deciseconds to patch one garment whole
#define THRESHER_SEEDS 2 // seed grain threshed from each sheaf
#define THRESHER_STRAW 1 // straw from each sheaf

//////////////////////////////////////////////////////////////////////////////
// Sewing machine

/obj/structure/workshop_machine/sewing_machine
	name = "sewing machine"
	desc = "A treadle sewing machine on a cast iron stand. Tailoring done standing next to it - cutting, sewing, alterations and restyling - takes a third of the time. Use a worn garment on it while holding a sheet of cloth, wool cloth or leather in your other hand to patch it whole."
	icon = 'icons/obj/farm_machines.dmi'
	icon_state = "sewing_machine"
	flammable = TRUE

/obj/structure/workshop_machine/sewing_machine/after_load()
	..()
	update_icon()

/obj/structure/workshop_machine/sewing_machine/update_icon()
	icon_state = busy ? "sewing_machine_on" : "sewing_machine"

/// Returns TRUE when H is standing next to the anchored sewing machine and can use it.
/obj/structure/workshop_machine/sewing_machine/proc/ready_for(mob/living/human/H)
	return !QDELETED(src) && anchored && isturf(loc) && istype(H) && isturf(H.loc) && within_reach(src, H)

// The free, fastened sewing machine next to H, or null.
/// Returns a free sewing machine within reach of H that is ready for them, or null.
/proc/sewing_machine_near(mob/living/human/H)
	if (!istype(H) || !isturf(H.loc))
		return null
	for (var/obj/structure/workshop_machine/sewing_machine/M in range(1, H))
		if (!M.busy && M.ready_for(H))
			return M
	return null

// How long tailoring work of this (trade-scaled) delay takes for H right now.
/// Returns the tailoring delay for H, shortened when a sewing machine is nearby.
/proc/tailoring_machine_time(mob/living/human/H, delay)
	if (sewing_machine_near(H))
		return max(1, round(delay * SEWING_MACHINE_FACTOR))
	return delay

// Hook from /obj/item/tailoring_project/proc/wait_for_tailoring (dressmaking.dm):
// waits out a tailoring step by hand, or at a sewing machine in a third of the time.
/// Waits for user to finish a tailoring task on target, using a nearby sewing machine when available. Returns TRUE on completion.
/proc/tailoring_machine_wait(mob/living/human/user, delay, atom/target)
	var/obj/structure/workshop_machine/sewing_machine/M = sewing_machine_near(user)
	if (!M)
		return do_after(user, delay, target)
	return M.treadle(user, max(1, round(delay * SEWING_MACHINE_FACTOR)), target)

// The machine runs while user treadles; TRUE when the work was done.
/// Shows the machine as busy while H treadles for delay. Returns TRUE when the work was not interrupted.
/obj/structure/workshop_machine/sewing_machine/proc/treadle(mob/living/human/user, delay, atom/target)
	busy = TRUE
	update_icon()
	playsound(src, 'sound/items/Ratchet.ogg', 20, TRUE)
	. = do_after(user, delay, target) && ready_for(user)
	busy = FALSE
	update_icon()

/obj/structure/workshop_machine/sewing_machine/attackby(obj/item/I, mob/living/human/H)
	if (!istype(H))
		return
	if (handle_machine_tool(I, H))
		return
	if (istype(I, /obj/item/clothing))
		mend(H, I)
		return
	return ..()

// Patches C whole for one sheet of fabric held in the other hand.
/// Mends damaged clothing C for H using cloth from their other hand. Returns TRUE when the repair started.
/obj/structure/workshop_machine/sewing_machine/proc/mend(mob/living/human/H, obj/item/clothing/C)
	if (!can_start_material_work(H) || !ready_for(H))
		return FALSE
	if (!C.health || C.health >= initial(C.health))
		to_chat(H, SPAN_NOTICE("\The [C] doesn't need mending."))
		return FALSE
	var/obj/item/stack/material/S = H.get_inactive_hand()
	if (!istype(S) || !tailoring_fabric_kind_of(S))
		to_chat(H, SPAN_WARNING("Hold a sheet of cloth, wool cloth, silk or leather in your other hand to patch \the [C]."))
		return FALSE
	to_chat(H, SPAN_NOTICE("You start stitching a patch into \the [C]."))
	var/datum/admission = persistence_admission_identity
	if (!treadle(H, trade_time(H, SEWING_MEND_TIME, "tailor"), C))
		return FALSE
	if (persistence_admission_changed(admission) || QDELETED(C) || QDELETED(S) || H.get_active_hand() != C || H.get_inactive_hand() != S || C.health >= initial(C.health))
		return FALSE
	if (!S.use(1))
		return FALSE
	C.health = initial(C.health)
	H.adaptStat("crafting", 1)
	to_chat(H, SPAN_NOTICE("You patch \the [C]; it is whole again."))
	return TRUE

//////////////////////////////////////////////////////////////////////////////
// Threshing machine

/obj/structure/workshop_machine/hopper/threshing_machine
	name = "threshing machine"
	desc = "A threshing drum in a long wooden case, run by a belt. Fasten it next to a stationary steam engine or another turning prime mover, or on a line shaft, and fill its feeder with wheat, oats, barley or rice: it threshes five sheaves a step into seed grain and throws out the straw."
	icon = 'icons/obj/farm_machines.dmi'
	icon_state = "threshing_machine"
	base_state = "threshing_machine"
	capacity = 40
	batch = 5
	drive_draw = 3
	drive_torque_min = 1000

/obj/structure/workshop_machine/hopper/threshing_machine/feed_words()
	return "sheaves"

/obj/structure/workshop_machine/hopper/threshing_machine/feed_kind(obj/item/I)
	switch (I.type)
		if (/obj/item/weapon/reagent_containers/food/snacks/grown/wheat)
			return "wheat"
		if (/obj/item/weapon/reagent_containers/food/snacks/grown/oat)
			return "oat"
		if (/obj/item/weapon/reagent_containers/food/snacks/grown/barley)
			return "barley"
		if (/obj/item/weapon/reagent_containers/food/snacks/grown/rice)
			return "rice"
	return null

/obj/structure/workshop_machine/hopper/threshing_machine/product_types()
	return list(/obj/item/stack/farming/seeds/wheat, /obj/item/stack/farming/seeds/oat, /obj/item/stack/farming/seeds/barley, /obj/item/stack/farming/seeds/rice, /obj/item/stack/material/straw)

/obj/structure/workshop_machine/hopper/threshing_machine/make_product(kind, turf/T)
	var/seed_path = text2path("/obj/item/stack/farming/seeds/[kind]")
	if (!seed_path)
		return
	thresher_pile(new seed_path(T, THRESHER_SEEDS, FALSE), T)
	thresher_pile(new /obj/item/stack/material/straw(T, THRESHER_STRAW, FALSE), T)
	playsound(T, 'sound/effects/woodfile.ogg', 30, TRUE)

// Tops up a plain pile of the same kind on T, so the output stays one pile each.
// With an outgoing belt the new stack stays separate so send_products ships it.
/// Places threshed output P on turf T, merging it into a matching stack unless a belt carries it away.
/obj/structure/workshop_machine/hopper/threshing_machine/proc/thresher_pile(obj/item/stack/P, turf/T)
	if (outgoing_belt())
		return
	for (var/obj/item/stack/existing in storey_contents(T, src))
		if (existing != P && existing.type == P.type && existing.amount < existing.max_amount && existing.color == P.color && existing.radiation == P.radiation)
			P.merge(existing)
			if (QDELETED(P))
				return

/obj/structure/workshop_machine/hopper/threshing_machine/return_feed(kind, count, turf/T)
	var/path = text2path("/obj/item/weapon/reagent_containers/food/snacks/grown/[kind]")
	if (!path)
		return
	for (var/i = 1 to count)
		new path(T)

/obj/structure/workshop_machine/hopper/threshing_machine/output_count(turf/T)
	. = 0
	var/list/types = product_types()
	for (var/obj/item/I in storey_contents(T, src))
		if (I.type in types)
			.++

// Says so at once when the sheaves go into a machine nothing drives.
/obj/structure/workshop_machine/hopper/threshing_machine/attackby(obj/item/I, mob/living/human/H)
	var/before = hopper_count()
	..()
	if (istype(H) && hopper_count() > before && thresher_undriven())
		to_chat(H, SPAN_WARNING("Nothing drives \the [src]. Belt it to a turning steam engine or other prime mover beside it."))

/// Returns TRUE when the thresher gets enough mechanical drive.
/obj/structure/workshop_machine/hopper/threshing_machine/proc/thresher_undriven()
	return mechanical_drive_factor(src, FALSE) >= 1

#undef SEWING_MACHINE_FACTOR
#undef SEWING_MEND_TIME
#undef THRESHER_SEEDS
#undef THRESHER_STRAW
