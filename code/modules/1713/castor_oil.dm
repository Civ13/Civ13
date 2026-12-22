// Castor oil (Val 2026-12-07): an ordinary oil ground from castor beans in a
// dry mortar (processing_recipes.dm), kept apart from the verified-only ricin
// steep in poisons.dm. The oil itself is no poison.
//
// - It greases machines and engines like fat or another oil, and stays on
//   MACHINE_CASTOR_GREASE_FACTOR times as long (machine_slots.dm). It also
//   oils train axle boxes and bicycle chains (train_axle_oils).
// - Swallowed, it is a strong purge: the stomach churns and may empty.
// - Early aero engines threw it out as a fine mist. In flight, an aircraft
//   whose engine was last oiled with castor oil sprays whoever sits in its
//   cockpit once the canopy is gone; a mask, a face-covering helmet or a
//   scarf keeps it off, otherwise they swallow some and grow sick.

// Seconds of flight between castor oil sprays over an open cockpit.
#define CASTOR_SPRAY_SECONDS 30
// Units of castor oil an uncovered pilot swallows from one spray.
#define CASTOR_SPRAY_UNITS 1
// Percent chance a swallowed unit of castor oil turns the stomach.
#define CASTOR_PURGE_CHANCE 8

/datum/reagent/drink/olive_oil/castor_oil
	name = "Castor Oil"
	id = "castor_oil"
	description = "A thick, pale oil ground from castor beans. It stays thick when hot, so it greases machines and engines longer than other oils. Swallowed, it is a strong purge."
	taste_description = "thick, nauseating oil"
	color = "#E9DFA8"

/datum/reagent/drink/olive_oil/castor_oil/affect_ingest(var/mob/living/human/M, var/alien, var/removed)
	if (!istype(M))
		return
	if (prob(CASTOR_PURGE_CHANCE))
		to_chat(M, SPAN_WARNING("Your stomach churns violently."))
		M.vomit()

/datum/reagent/drink/olive_oil/castor_oil/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	return

/obj
	var/grease_castor = FALSE // the last greasing was a full dose of castor oil (machine_slots.dm)

/obj/structure/vehicleparts/axis/aircraft
	var/castor_spray_seconds = 0

/// TRUE while the engine of this aircraft runs on castor oil grease.
/obj/structure/vehicleparts/axis/aircraft/proc/castor_oiled_engine()
	return engine && engine.on && engine.grease_castor && engine.part_greased > 0

/// One second of flight: a castor-oiled engine sprays an open cockpit now and then.
/obj/structure/vehicleparts/axis/aircraft/proc/castor_spray_tick()
	var/obj/structure/vehicleparts/frame/car/aircraft/C = canopy_frame()
	if (!C || !C.canopy_gone || !castor_oiled_engine())
		castor_spray_seconds = 0
		return
	if (++castor_spray_seconds < CASTOR_SPRAY_SECONDS)
		return
	castor_spray_seconds = 0
	for (var/mob/living/human/H in get_turf(C)) // any storey: the open cockpit is the frame's whole tile
		castor_spray_reach(H)

/// The engine's castor oil mist reaches H in an open cockpit.
/proc/castor_spray_reach(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD)
		return FALSE
	if (castor_spray_face_covered(H))
		to_chat(H, SPAN_NOTICE("A fine mist of castor oil from the engine beads on your face covering."))
		return FALSE
	to_chat(H, SPAN_WARNING("A fine mist of castor oil from the engine spatters your face, and you swallow some of it."))
	if (H.ingested)
		H.ingested.add_reagent("castor_oil", CASTOR_SPRAY_UNITS)
	return TRUE

/// TRUE when H's mouth and nose are covered: a mask, a helmet that hides the face, or a scarf.
/proc/castor_spray_face_covered(mob/living/human/H)
	if (H.wear_mask)
		return TRUE
	if (H.head && (H.head.flags_inv & HIDEFACE))
		return TRUE
	for (var/obj/item/clothing/worn in list(H.w_uniform, H.wear_suit))
		for (var/obj/item/clothing/accessory/A in worn.accessories)
			if (findtext(A.name, "scarf"))
				return TRUE
	return FALSE

#undef CASTOR_SPRAY_SECONDS
#undef CASTOR_SPRAY_UNITS
#undef CASTOR_PURGE_CHANCE
