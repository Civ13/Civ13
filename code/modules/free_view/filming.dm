// A camera for filming: the view circles the tile it is centred on, at a set speed, with the screen clear of buttons.
//
// Staff start it with Circle Camera from where they stand or float. The view first goes to where the shot begins and
// waits there, so the jump of a view growing to turn, and the pictures it needs, are over before the shot starts.

#define FILM_RAMP_PARTS 4 // steps of speed as a turn starts and stops

/client/var/tmp/datum/film_camera/film_camera = null // owned

/// One shot of a view turning round the middle of its own screen.
/datum/film_camera
	var/client/owner = null // holder
	var/degrees = 90 // how far it turns, clockwise when positive
	var/seconds = 8
	var/begin = 0 // the bearing at the top of the screen when the shot starts
	var/wait = 4 // seconds it holds still before and after
	var/ramp = 1 // seconds it takes to reach its speed, and to stop
	var/clear = TRUE // hides the buttons and bars
	var/list/parts = null // what is left of the turn: list(degrees, degrees a decisecond) each
	var/timer = null
	LAZY_VAR(/obj/screen/plane_master, hidden_plane)

/datum/film_camera/New(client/C)
	..()
	owner = C

/datum/film_camera/Destroy()
	if (timer)
		deltimer(timer)
		timer = null
	show_buttons()
	if (owner && owner.film_camera == src)
		owner.film_camera = null
	owner = null
	return ..()

/// Returns the turn as list(degrees, degrees a decisecond) parts: up to speed over ramp seconds, on, and down again. They add up to degrees over seconds.
/proc/film_turn_parts(degrees, seconds, ramp)
	ramp = clamp(ramp, 0, seconds / 2)
	var/rate = abs(degrees) / max(1, (seconds - ramp) * 10)
	var/way = sign(degrees)
	var/list/up = list()
	var/list/down = list()
	if (ramp)
		for (var/k = 1 to FILM_RAMP_PARTS)
			var/part_rate = rate * (k - 0.5) / FILM_RAMP_PARTS
			var/list/part = list(list(way * part_rate * ramp * 10 / FILM_RAMP_PARTS, part_rate))
			up += part
			down = part + down
	return up + list(list(way * rate * (seconds - ramp * 2) * 10, rate)) + down

/// Starts the shot. Returns FALSE where the view may not be turned.
/datum/film_camera/proc/start()
	var/datum/free_view/V = owner ? owner.free_view_get() : null
	if (!V)
		return FALSE
	V.held = 0
	V.turn_to(begin, 45)
	if (clear)
		hide_buttons()
	parts = film_turn_parts(degrees, seconds, ramp)
	timer = addtimer(CALLBACK(src, PROC_REF(next_part)), max(1, wait) * 10, TIMER_STOPPABLE)
	return TRUE

/// Turns through the next part, or ends the shot after the last.
/datum/film_camera/proc/next_part()
	timer = null
	var/datum/free_view/V = owner ? owner.free_view_get() : null
	if (!V)
		qdel(src)
		return
	if (!parts.len)
		timer = addtimer(CALLBACK(src, PROC_REF(finish)), wait * 10, TIMER_STOPPABLE)
		return
	var/list/part = parts[1]
	parts.Cut(1, 2)
	var/turn = part[1]
	if (!parts.len)
		// The last part ends where the shot must, whatever rounding the others left.
		turn = orbit_map_turn_fold(begin + degrees - V.bearing_now())
	var/time = part[2] ? abs(part[1]) / part[2] : 0
	if (time)
		V.turn_by(turn, abs(turn) / time)
	timer = addtimer(CALLBACK(src, PROC_REF(next_part)), max(world.tick_lag, time), TIMER_STOPPABLE)

/// The shot is over: the buttons come back, and the view stays as it is.
/datum/film_camera/proc/finish()
	timer = null
	qdel(src)

/// Clears the screen of buttons, bars and labels. The covers round a turned view go over the empty plane.
/datum/film_camera/proc/hide_buttons()
	var/datum/hud/H = owner.mob ? owner.mob.hud_used : null
	var/obj/screen/plane_master/P = H ? H.plane_masters["[HUD_PLANE]"] : null
	if (!P || !P.alpha)
		return
	SET_LAZY(hidden_plane, P)
	P.alpha = 0
	cover_plane(HUD_PLANE + 1)

/// Brings the buttons back.
/datum/film_camera/proc/show_buttons()
	var/obj/screen/plane_master/P = LAZY_REF(hidden_plane)
	if (!P)
		return
	P.alpha = 255
	SET_LAZY(hidden_plane, null)
	cover_plane(HUD_PLANE)

/// Moves the covers round the turned view to plane number.
/datum/film_camera/proc/cover_plane(number)
	var/datum/orbit_map_turn/free/T = owner ? owner.orbit_map_turn : null
	if (!istype(T))
		return
	T.edge_plane = number
	for (var/obj/screen/free_view_edge/E in T.edges)
		E.plane = number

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
	if (film_camera)
		qdel(film_camera)
	var/datum/film_camera/F = new(src)
	F.degrees = clamp(degrees, -3600, 3600)
	F.seconds = clamp(seconds, 1, 600)
	F.begin = orbit_heading_normal(begin)
	F.clear = clear
	F.wait = clamp(wait, 0, 60)
	F.ramp = max(0, ramp)
	film_camera = F
	if (!F.start())
		qdel(F)
		return FALSE
	return TRUE

#undef FILM_RAMP_PARTS
