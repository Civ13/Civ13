// Civ13 adapter for straight-plane 2.5D rendering (core/core/modules/free_view/straight.dm).
// Keeps Civ13's turned_view_hard client preference and /mob/living/step_lag_drawn() hook.

/datum/client_preference/turned_view_hard
	description = "Sharper picture while my view is turned, with rougher edges"
	key = "TURNED_VIEW_HARD"
	enabled_by_default = FALSE

/datum/client_preference/turned_view_hard/toggled(mob/preference_mob, enabled)
	preference_mob?.client?.free_view?.draw()

/// The slide this clientless body starts at the end of the tick in a turned view: list(lag_x, lag_y, time).
/mob/living/var/tmp/list/turned_slide_pending = null

// Two moves of one body in a tick, as a diagonal is, ran animate() twice, and Dream Seeker drew the first one's start on the last tile:
// the dead of Outbreak jumped most of a tile ahead at each diagonal. So the last slide of the tick is drawn at its end, as in a view with
// north up (human_tile_slide_queue). now draws it at once.
/mob/living/step_lag_drawn(lag_x, lag_y, time, now = FALSE)
	if (now)
		return ..(lag_x, lag_y, time)
	if (free_view_straights)
		straight_slide = list(lag_x, lag_y, world.time, time)
	var/datum/storey_climb/lift/ride = storey_climb ? lift_ride_of(src) : null
	if (ride)
		ride.stepped()
	if (!client && world.time >= craft_drawn_until && core_hooks().maps_turned())
		turned_slide_pending = list(lag_x, lag_y, time)
		LAZYINITLIST(human_tile_slides_pending)
		human_tile_slides_pending[src] = TRUE
		return TRUE
	return ..()

/// Does that for the seats and loads of vehicles, which stand here in pictures of their own. A vehicle rolls by pixels between her tile steps: without this her load ran ahead of her bed, by a third of a tile for each one she went up the screen.
/datum/free_view/proc/straight_loads(list/seen, list/angles, each)
	for (var/atom/movable/A as anything in vehicle_offset_riders)
		var/list/pic = shown[A]
		if (pic && pic[FREE_PIC_STANDS] && !straight_at[A] && straight_raised_moved(pic, seen))
			run_picture(A, pic, angles, each, list())
		if (beams[A] && straight_raised_moved(beams[A], seen))
			beam_run(A, beams[A][1], angles, each)
