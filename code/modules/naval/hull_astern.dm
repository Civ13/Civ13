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

/// Backs her at slow ahead's pace. Returns FALSE with last_refusal set when she cannot.
/datum/craft/proc/go_astern()
	var/why = astern_refusal()
	if (why)
		last_refusal = why
		return FALSE
	astern = TRUE
	set_speed(VESSEL_SPEED_SLOW)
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
