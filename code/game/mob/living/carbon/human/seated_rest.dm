// Resting in a seat: a living character sitting upright in a chair, bench,
// sofa or passenger seat, or on a stool, awake or dozing, gets their breath back faster
// than one standing.
// A padded or upholstered seat helps more. Work seats (a driver's or gunner's
// seat, a rowing bench) are not rest.
//
// Like the trait and well-rested bonuses it runs right after the ordinary
// recovery (diet_recover_stamina, 2% a tick) in Life(), so it pauses with
// heavy work and training and stays under the diet stamina cap.

#define SEAT_REST_STAMINA 0.5   // extra recovery on a plain seat (+50%)
#define SEAT_PADDED_STAMINA 1   // extra recovery on a padded seat (+100%)

/mob/living/human
	var/tmp/obj/seat_rest_noted = null // seat the player was last told they are resting in

/// Returns the seat this human is resting in, or null when they are not sitting in one.
/mob/living/human/proc/resting_seat()
	var/obj/B = buckled
	if (!B || (!istype(B, /obj/structure/bed) && !is_stool(B)) || B.buckle_lying == TRUE || B.buckled_mob != src || stat == DEAD)
		return null
	if (istype(B, /obj/structure/bed/chair/drivers) || istype(B, /obj/structure/bed/chair/mgunner) || istype(B, /obj/structure/bed/chair/wood/rowing_bench))
		return null
	return B

/// Returns the extra share of stamina recovery a seat gives.
/obj/proc/seat_rest_bonus()
	return SEAT_REST_STAMINA

/obj/item/weapon/stool/seat_rest_bonus()
	return padding_material ? SEAT_PADDED_STAMINA : SEAT_REST_STAMINA

/obj/structure/bed/seat_rest_bonus()
	if (padding_material || istype(src, /obj/structure/bed/chair/comfy) || istype(src, /obj/structure/bed/chair/sofa) || istype(src, /obj/structure/bed/sofa) || istype(src, /obj/structure/bed/custsofa))
		return SEAT_PADDED_STAMINA
	return SEAT_REST_STAMINA

/// Adds the extra stamina recovery for sitting in a seat.
/mob/living/human/proc/seat_recover_stamina()
	var/obj/B = resting_seat()
	if (!B)
		SET_WEAK(seat_rest_noted, null)
		return
	if (!islist(stats["stamina"]))
		return
	var/cap = diet_stamina_cap()
	var/current = stats["stamina"][1]
	if (current >= cap || current <= 0)
		return
	if (seat_rest_noted != B)
		SET_WEAK(seat_rest_noted, B)
		to_chat(src, SPAN_NOTICE("You rest in \the [B] and catch your breath[B.seat_rest_bonus() >= SEAT_PADDED_STAMINA ? "; the padding helps" : ""]."))
	stats["stamina"][1] = clamp(current + stats["stamina"][2] * 0.02 * diet_recovery_factor() * B.seat_rest_bonus(), 0, cap)

#undef SEAT_REST_STAMINA
#undef SEAT_PADDED_STAMINA
