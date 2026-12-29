// War chariots (Val, 2026-11-30): the light two-horse car of the Bronze and
// Classical ages, built on the carriage (carriage.dm).
//
// A chariot is a carriage cut down to a driver and one warrior standing
// beside him. Only horses draw it, two at most, and it carries no cargo. It
// is far lighter than a carriage, so a pair canters with both men aboard,
// and it hits harder when it runs someone down.

#define CHARIOT_EMPTY_WEIGHT 40
#define CHARIOT_CARRIAGE_WEIGHT 120
#define CHARIOT_MAX_TEAM 2

/obj/structure/vehicle/carriage/chariot
	name = "war chariot"
	desc = "A light two-wheeled car of wood and wicker for a driver and one warrior, drawn by a pair of horses. Drag a horse onto it to put it in harness, drag yourself onto it to take the reins or stand beside the driver. It carries no cargo and runs down whoever stands in its way."
	icon = 'icons/obj/vehicles/chariot.dmi'
	icon_state = "chariot"
	health = 90

// Only the warrior's place beside the driver.
/obj/structure/vehicle/carriage/chariot/free_seat()
	return seats[1] ? 0 : 1

/obj/structure/vehicle/carriage/chariot/seat_point(seat)
	switch (seat)
		if (0) return list(28, 25) // the driver, left
		if (1) return list(28, 39)
	return list(28, 32)

/obj/structure/vehicle/carriage/chariot/can_load(obj/structure/O)
	return FALSE

/obj/structure/vehicle/carriage/chariot/hitch_refusal(mob/living/simple_animal/A)
	. = ..()
	if (.)
		return
	if (!istype(A, /mob/living/simple_animal/horse))
		return "Only horses draw a chariot."
	if (team.len >= CHARIOT_MAX_TEAM)
		return "A chariot takes a pair of horses at most."

// The carriage counts its own empty weight (CARRIAGE_EMPTY_WEIGHT, 120);
// a chariot weighs a third of that.
/obj/structure/vehicle/carriage/chariot/load_weight()
	return ..() - CHARIOT_CARRIAGE_WEIGHT + CHARIOT_EMPTY_WEIGHT

// A light two-wheeled chariot slips on black ice from a trot upward.
/obj/structure/vehicle/carriage/chariot/glaze_skid_min_gear()
	return 2

// A charging chariot strikes harder than a carriage and always throws a man
// down at a trot or faster.
/obj/structure/vehicle/carriage/chariot/run_into(mob/living/L)
	..()
	if (QDELETED(L))
		return
	var/extra = rand(3, 7) * max(1, gear)
	L.adjustBruteLoss(extra)
	if (ishuman(L) && gear >= 2)
		var/mob/living/human/H = L
		H.Weaken(rand(3, 5))

#undef CHARIOT_EMPTY_WEIGHT
#undef CHARIOT_CARRIAGE_WEIGHT
#undef CHARIOT_MAX_TEAM
