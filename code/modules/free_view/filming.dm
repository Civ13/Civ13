// Civ13 admin verb and wrapper for shared ramped circle filming camera
// (core/core/modules/free_view/filming.dm).

/// Admin verb that films a turn round the tile the view is centred on, or stops the one running.
/client/proc/circle_camera()
	set name = "Circle Camera"
	set category = "Fun"
	if (!check_rights(R_FUN))
		return
	if (film_camera)
		qdel(film_camera)
		to_chat(src, SPAN_NOTICE("Camera stopped."))
		return
	var/degrees = player_input(src, "Degrees to turn. Negative turns anticlockwise.", "Circle Camera", 90, "num", null, TRUE)
	if (!degrees)
		return
	var/seconds = player_input(src, "Seconds the turn takes.", "Circle Camera", 8, "num", null, TRUE)
	if (!seconds)
		return
	var/begin = player_input(src, "Bearing at the top of the screen when it starts. 0 is north, 90 is east.", "Circle Camera", 0, "num", null, TRUE)
	if (isnull(begin))
		return
	if (!film_circle(degrees, seconds, begin))
		to_chat(src, SPAN_WARNING("The view can't be turned here."))
		return
	to_chat(src, SPAN_NOTICE("The turn starts in 4 seconds. Use Circle Camera again to stop it."))

/// Films a turn of degrees over seconds from bearing begin. Returns FALSE where the view may not be turned.
/client/proc/film_circle(degrees, seconds, begin = 0, clear = TRUE, wait = 4, ramp = 1)
	return free_view_film_circle(degrees, seconds, begin, clear, wait, ramp)
