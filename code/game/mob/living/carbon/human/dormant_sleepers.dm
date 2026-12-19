// Dormant offline sleepers.
//
// A player who used Sleep and logged off leaves a body that ran Life() every
// second for as long as it lay there: about 1 ms each, so 30 sleepers cost
// about 3% of a core with nobody anywhere near them (2026-12-19 headless Gaia
// profile). A sleeping body that is healthy and settled changes almost nothing
// from one second to the next: Sleep stops its hunger and thirst, and the rest
// of Life() only keeps an unhurt body as it is.
//
// So while a settled sleeper is far from every player, Ada character and admin
// eye (ecology_observer_near), the mob process runs its Life() only once every
// DORMANT_SLEEPER_EVERY seconds. Anything that could need the full pace wakes
// it at once: someone coming near, any damage or blood loss, a disease, a fire,
// drugs or medicine in the blood, a body temperature off normal, water, burial
// or poison. Nothing is unloaded or skipped for good, so the body, its items and
// every reference to it stay exactly as they were.

#define DORMANT_SLEEPER_EVERY 10
#define DORMANT_SLEEPER_TEMPERATURE_BAND 5

/mob/living/human/var/tmp/dormant_sleeper_skipped = 0

// TRUE when the mob process should skip this second of H's Life().
/// Returns TRUE when offline sleeper H is settled, unobserved and not due its slow Life() this second.
/proc/dormant_sleeper_resting(mob/living/human/H)
	if (!istype(H) || !H.dormant_sleeper_settled())
		if (H)
			H.dormant_sleeper_skipped = 0
		return FALSE
	if (ecology_observer_near(H.loc))
		H.dormant_sleeper_skipped = 0
		return FALSE
	if (H.dormant_sleeper_skipped >= DORMANT_SLEEPER_EVERY - 1)
		H.dormant_sleeper_skipped = 0
		return FALSE
	H.dormant_sleeper_skipped++
	return TRUE

// A player's body asleep after Sleep, logged off, unhurt and needing nothing.
/// Returns TRUE when this human is an offline sleeper whose Life() would change nothing that matters.
/mob/living/human/proc/dormant_sleeper_settled()
	if (!inducedSSD || client || !ckey || stat == DEAD || gc_destroyed || gcDestroyed)
		return FALSE
	var/turf/T = loc
	if (!isturf(T) || istype(T, /turf/floor/beach/water))
		return FALSE
	if (health < maxHealth || on_fire || disease || buriedalive || pulledby || length(grabbed_by))
		return FALSE
	if (length(bad_external_organs) || radiation > 0 || mercury_burden > 0)
		return FALSE
	if ((bloodstr && bloodstr.total_volume > 0) || (ingested && ingested.total_volume > 0) || (touching && touching.total_volume > 0))
		return FALSE
	if (species)
		if (abs(bodytemperature - species.body_temperature) > DORMANT_SLEEPER_TEMPERATURE_BAND)
			return FALSE
		if (vessel && vessel.get_reagent_amount("blood") < species.blood_volume)
			return FALSE
	return TRUE

#undef DORMANT_SLEEPER_EVERY
#undef DORMANT_SLEEPER_TEMPERATURE_BAND
