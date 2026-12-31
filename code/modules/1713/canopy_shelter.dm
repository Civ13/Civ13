// Canopy shelter: standing under a pitched canopy (tent) or a lean-to keeps the rain off
// and blocks the wind, so it is a little warmer than the open air.
// Idea from CM-SS13's tents (cmss13-devs/cmss13, AGPL-3.0), which give cold
// protection to people inside; reimplemented for Civ13's canopies.

#define CANOPY_WARMTH_C 5
#define CANOPY_WARMTH_CAP_C 15

/// Returns TRUE when turf T lies under a canopy, tent or lean-to on who's storey.
/proc/under_canopy(turf/T, atom/who = null)
	if (!T)
		return FALSE
	return (storey_locate(/obj/structure/canopy, T, who)) || (storey_locate(/obj/structure/tent, T, who)) || (storey_locate(/obj/structure/lean_to, T, who))

// Air temperature (Celsius) felt under a canopy on T: up to 5 C warmer when
// it is cold, never above 15 C, and unchanged when it is already mild.
/// Returns loc_temp warmed by canopy shelter on turf T, up to a cap.
/proc/canopy_shelter_temperature(turf/T, loc_temp, atom/who = null)
	if (!under_canopy(T, who) || loc_temp >= CANOPY_WARMTH_CAP_C)
		return loc_temp
	return min(loc_temp + CANOPY_WARMTH_C, CANOPY_WARMTH_CAP_C)

#undef CANOPY_WARMTH_C
#undef CANOPY_WARMTH_CAP_C
