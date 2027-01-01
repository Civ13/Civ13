// ============================================================
// Going astern in a built sea hull (naval/hull_course.dm)
// ------------------------------------------------------------
// Oars and engines can back her: "Slow astern" at the tiller runs her
// stern first along her course at slow ahead's pace. A hull with only sails
// cannot, as a real sailing ship cannot; she gets out of a tight spot by
// coming about, by kedging on her anchor or by a tow.
//
// Astern the rudder works the other way: the stern swings to the side the
// rudder is put over, so her bow comes round the other way. A course steered
// for ("Head north", a Ctrl+clicked spot) still comes round to it.
// Any ahead order or all stop ends it, and so does losing her last oar or
// engine.
// ============================================================

/datum/craft
	var/tmp/astern = FALSE

/// Returns TRUE when a drive that can back her is ready: a manned bench of oars or a running engine. Sails cannot.
/datum/craft/proc/can_go_astern()
	if (!course_free())
		return FALSE
	for (var/datum/craft_drive/D in drives)
		if (istype(D, /datum/craft_drive/fitted/sail))
			continue
		if (D.ready() && D.push() > 0)
			return TRUE
	return FALSE

/// Returns why she cannot go astern now, or null when she can.
/datum/craft/proc/astern_refusal()
	if (!course_free())
		return "she cannot be backed"
	fit_drives()
	if (!can_go_astern())
		return "she has only sails; man the oars or start an engine"
	return null

/// Backs her at up to max_astern_speed() (Half Astern on waterjets, Slow Astern otherwise). Returns FALSE with last_refusal set when she cannot.
/datum/craft/proc/go_astern(target_step = VESSEL_SPEED_SLOW)
	var/why = astern_refusal()
	if (why)
		last_refusal = why
		return FALSE
	dead_slow = FALSE
	astern = TRUE
	set_speed(clamp(target_step, VESSEL_SPEED_SLOW, max(VESSEL_SPEED_SLOW, max_astern_speed())))
	return TRUE

/// Returns the way she moves, in degrees: her course, or its back bearing astern.
/datum/craft/proc/course_way_angle()
	return orbit_heading_normal(course_angle() + (astern ? 180 : 0))

/// Returns the tile direction she moves in when square on her facing.
/datum/craft/proc/course_way_dir()
	var/facing = body ? body.heading() : NORTH
	return astern ? OPPOSITE_DIR(facing) : facing

/// Called before each move: ends going astern when her last oar or engine is lost.
/datum/craft/proc/astern_trim()
	if (!astern || can_go_astern())
		return FALSE
	astern = FALSE
	crew_message(SPAN_WARNING("She loses sternway: nothing aboard can back her now."))
	set_speed(VESSEL_SPEED_STOP)
	return TRUE

// ---- In irons and tacking (naval/points_of_sail.dm) -------------------------

/// Returns TRUE when her sails drive her and nothing else does: no oars manned, no engine running.
/datum/craft/proc/sails_only()
	var/sails = FALSE
	for (var/datum/craft_drive/D in drives)
		if (!D.ready())
			continue
		if (!istype(D, /datum/craft_drive/fitted/sail))
			return FALSE
		sails = TRUE
	return sails

/// Returns TRUE when her course lies within SAIL_NO_GO_ANGLE of the wind.
/datum/craft/proc/in_irons()
	var/turf/at = body ? body.origin() : null
	return point_of_sail_angle(course_way_angle(), at ? weather_wind_dir_at(at) : null) == SAIL_POINT_BEATING

/// Returns what her pace is multiplied by for the wind: in irons under sail alone she only drifts.
/datum/craft/proc/course_irons_factor()
	if (!sails_only() || !in_irons())
		return 1
	return 1 / SAIL_DELAY_BEATING

/// Returns the course a tack brings her to: as far off the wind on its other side. Null when the wind is abaft the beam.
/datum/craft/proc/tack_course()
	var/turf/at = body ? body.origin() : null
	var/wind = dir2angle(at ? weather_wind_dir_at(at) : wind_from_dir()) || 0
	var/off = orbit_heading_delta(wind, course_angle())
	if (abs(off) > 90)
		return null
	// Dead into the wind: fall off close-hauled to whichever side the rudder is already over to.
	if (abs(off) < 1)
		off = rudder < 0 ? 1 : -1
	return orbit_heading_normal(wind - (abs(off) < SAIL_NO_GO_ANGLE + 5 ? (off > 0 ? 1 : -1) * (SAIL_NO_GO_ANGLE + 5) : off))
