// ============================================================
// Long stays in space (docs/antarctic-frontier-plan.md, part 3)
// ------------------------------------------------------------
// The two space subjects after the Polar Analogue Programme, besides
// Nuclear Thermal Propulsion:
//
// - Closed-loop Habitats: three life support machines that need less
//   resupply than the Life Support ones. A Sabatier reactor returns nearly
//   all scrubbed CO2 as oxygen (the oxygen reclaimer returns half), a
//   swing-bed scrubber bakes its sorbent out into vacuum so it never needs
//   a cartridge in orbit, and a closed-loop water processor reclaims twice
//   the water into a tank twice the size.
// - Long-duration Crews: people trained for long missions who have also
//   kept a polar station through a winter (field work "winter_over") take
//   half the radiation of a solar flare, their suit heater battery lasts
//   twice as long, and an unheated suit keeps them warmer. On worlds
//   without book research, where field work is not counted, knowing the
//   subject is enough.
//
// No new art: the machines reuse their parents' sprites.
// ============================================================

#define LONG_STAY_RECLAIM_OXYGEN_FRACTION 0.9
#define LONG_STAY_WATER_PER_SECOND 0.04
#define LONG_STAY_WATER_CAPACITY 400
#define LONG_CREW_FLARE_FACTOR 0.5
#define LONG_CREW_HEATER_FACTOR 0.5
#define LONG_CREW_EXTRA_INSULATION_C 10

// ---------------------------------------------------------------- habitats

/obj/structure/life_support/oxygen_reclaimer/sabatier
	name = "Sabatier reactor"
	desc = "Scrubs CO2 from the module's air and joins it with hydrogen from the water loop, returning nearly all of it as oxygen. Cable it."
	powerneeded = 25
	oxygen_fraction = LONG_STAY_RECLAIM_OXYGEN_FRACTION

/obj/structure/life_support/scrubber/swing_bed
	name = "swing-bed scrubber"
	desc = "Two sorbent beds take turns: one strips CO2 from the module's air while the other is baked clean, so the sorbent never needs replacing. Cable it."
	powerneeded = 10
	regenerates = TRUE

/obj/structure/life_support/water_recycler/closed_loop
	name = "closed-loop water processor"
	desc = "Reclaims the water a module's crew breathe, sweat and wash with, twice as well as a plain recycler. It feeds electrolysers in the module first; draw the rest with a container. Cable it."
	powerneeded = 10
	reclaim_per_second = LONG_STAY_WATER_PER_SECOND
	reclaim_capacity = LONG_STAY_WATER_CAPACITY

// ---------------------------------------------------------------- crews

// TRUE for someone who takes the long-duration crew benefits.
/// Returns TRUE when this human counts as a long duration crew member, through research and winter work.
/mob/living/human/proc/long_duration_crew()
	if (!research_node_known(src, "long_duration_crews"))
		return FALSE
	if (!map || !map.book_research_enabled())
		return TRUE
	return field_work_amount("winter_over") >= 1

// A solar flare's dose on open ground for this person (surface_hazards.dm).
/// Returns the radiation flare dose after the long duration crew reduction.
/mob/living/human/proc/barren_flare_dose(dose)
	return long_duration_crew() ? dose * LONG_CREW_FLARE_FACTOR : dose

// Suit heater battery seconds used per life tick (pressure_suits.dm).
/// Returns the suit heater drain over seconds after the long duration crew reduction.
/mob/living/human/proc/suit_heater_drain(seconds)
	return long_duration_crew() ? seconds * LONG_CREW_HEATER_FACTOR : seconds

// How much warmer than outside an unheated suit keeps this person.
/// Returns the unheated suit insulation including the long duration crew bonus.
/mob/living/human/proc/suit_unheated_insulation(insulation)
	return long_duration_crew() ? insulation + LONG_CREW_EXTRA_INSULATION_C : insulation

#undef LONG_STAY_RECLAIM_OXYGEN_FRACTION
#undef LONG_STAY_WATER_PER_SECOND
#undef LONG_STAY_WATER_CAPACITY
#undef LONG_CREW_FLARE_FACTOR
#undef LONG_CREW_HEATER_FACTOR
#undef LONG_CREW_EXTRA_INSULATION_C
