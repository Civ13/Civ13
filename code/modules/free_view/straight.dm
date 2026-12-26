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

/// Does that for the seats and loads of vehicles, which stand here in pictures of their own. A vehicle rolls by pixels between her tile steps: without this her load ran ahead of her bed, by a third of a tile for each one she went up the screen.
/datum/free_view/proc/straight_loads(list/seen, list/angles, each)
	for (var/atom/movable/A as anything in vehicle_offset_riders)
		var/list/pic = shown[A]
		if (pic && pic[FREE_PIC_STANDS] && !straight_at[A] && straight_raised_moved(pic, seen))
			run_picture(A, pic, angles, each, list())
		if (beams[A] && straight_raised_moved(beams[A], seen))
			beam_run(A, beams[A][1], angles, each)
