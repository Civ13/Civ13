// Civ13 adapter for straight-plane 2.5D rendering (core/core/modules/free_view/straight.dm).
// Keeps Civ13's turned_view_hard client preference and /mob/living/step_lag_drawn() hook.

/datum/client_preference/turned_view_hard
	description = "Sharper picture while my view is turned, with rougher edges"
	key = "TURNED_VIEW_HARD"
	enabled_by_default = FALSE

/datum/client_preference/turned_view_hard/toggled(mob/preference_mob, enabled)
	preference_mob?.client?.free_view?.draw()

/mob/living/step_lag_drawn(lag_x, lag_y, time)
	if (free_view_straights)
		straight_slide = list(lag_x, lag_y, world.time, time)
	var/datum/storey_climb/lift/ride = storey_climb ? lift_ride_of(src) : null
	if (ride)
		ride.stepped()
	return ..()
