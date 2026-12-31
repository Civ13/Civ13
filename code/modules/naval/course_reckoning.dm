// ============================================================
// What the helm reckons (naval/hull_course.dm, naval/hull_mfd.dm)
// ------------------------------------------------------------
// Figures the helm displays and the passage plotter (sea_passage.dm) read
// off a built hull:
//
// - the pace she would make on any heading, from the drives she has, how the
//   wind would stand to her sails there and the current and swell;
// - the headings on which this wind drives her best;
// - how fast her bow swings now;
// - how surely her heading is known, from the best instrument aboard.
//
// The crew are also told, once each time, when her sails start to luff and
// when she stops with her rudder still over.
//
// Paces are tiles a second along her heading.
// ============================================================

#define SEA_BY_EYE 45          // Degrees a heading steered by eye, with no instrument, is known to.
#define SEA_PRECISION_KEPT 50  // Deciseconds a search for instruments aboard holds good.

/datum/craft
	var/tmp/reckon_angle = null     // While a pace is reckoned, the way her sails are asked about instead of her own.
	var/tmp/turf/reckon_at = null   // And the tile whose wind they are asked about, or null for where she lies.
	var/tmp/luffing = FALSE         // Her sails luff now and her crew know it.
	var/tmp/luff_told = null        // world.time they were last told.
	var/tmp/precision_known = null  // How finely the best instrument aboard gives a heading,
	var/tmp/precision_at = null     // as of this world.time.

/// Returns the fastest telegraph step she could make heading angle in the wind she has now, or in the wind at the tile at.
/datum/craft/proc/course_step_on(angle, turf/at = null)
	reckon_angle = angle
	reckon_at = at
	. = max_speed()
	reckon_angle = null
	reckon_at = null

/// Returns her pace in tiles a second on each of angles: at telegraph step, or at the best she could make there. places gives the tile each is reckoned from; without it, where she lies.
/datum/craft/proc/course_paces(list/angles, step = null, list/places = null)
	. = list()
	var/turf/here = centre()
	var/under_sail = sails_only()
	var/dived = sea_dived()
	// How much faster than her plain pace she sails out here (ocean_regions.dm).
	var/sync = coxswain_sync_factor()
	for (var/i = 1 to angles.len)
		var/angle = angles[i]
		var/turf/at = places ? places[i] : here
		var/ring = course_step_on(angle, places ? at : null)
		if (isnum(step))
			ring = min(step, ring)
		if (ring <= 0)
			. += 0
			continue
		var/base_interval = max(world.tick_lag, round(CEILING((base_step_delay(ring) * sync) / max(pace, 1) - 0.001, world.tick_lag), 0.1))
		var/through = 10 / max(world.tick_lag, ocean_sail_interval(base_interval, places ? at : null))
		var/over = dived || !at ? through : through * water_medium_speed_factor(at, angle, through, FALSE)
		if (under_sail && point_of_sail_angle(angle, at ? weather_wind_dir_at(at) : null) == SAIL_POINT_BEATING)
			over /= SAIL_DELAY_BEATING
		. += over

/// Returns the pace she makes now, in tiles a second.
/datum/craft/proc/course_pace_now()
	if (turning_to)
		return 0
	if (hydro_active)
		return sqrt(v_ground_x * v_ground_x + v_ground_y * v_ground_y)
	if (anchored || speed <= 0)
		return 0
	var/list/found = course_paces(list(course_way_angle()), speed)
	return found[1]

/// Returns how fast her bow swings now, in degrees a second, clockwise positive: her rudder and the sea together.
/datum/craft/proc/course_swing()
	if (!course_free() || turning_to)
		return 0
	if (anchored && anchored_tidal_flow() <= 0)
		return 0
	if (!anchored && speed <= 0 && abs(v_rel) < NAVAL_COAST_EPSILON && !can_dock_warp())
		return 0
	var/over = course_rudder_now()
	. = course_turn_rate(over)
	if (over < 0)
		. = -.
	// Astern her bow comes round the other way, unless the helm steers for a course (hull_astern.dm).
	if (astern && !isnum(steer_to))
		. = -.
	. += course_sea_yaw()

/// Returns how fast this wind drives her on each of steps headings round the compass, as shares of the fastest, starting from first degrees. Null when no sail drives her.
/datum/craft/proc/course_wind_ring(first = 0, steps = 36)
	var/sails = FALSE
	for (var/datum/craft_drive/fitted/sail/D in drives)
		if (D.ready())
			sails = TRUE
			break
	if (!sails)
		return null
	var/list/angles = list()
	for (var/i = 0 to steps - 1)
		angles += orbit_heading_normal(first + i * 360 / steps)
	return sea_pace_shares(course_paces(angles))

/// Returns each of paces as a share of the fastest of them.
/proc/sea_pace_shares(list/paces)
	var/most = 0
	for (var/found in paces)
		most = max(most, found)
	. = list()
	for (var/found in paces)
		. += most > 0 ? round(found / most, 0.01) : 0

/// Returns how finely the best heading instrument aboard gives her heading, in degrees, or 0 when there is none.
/datum/craft/proc/heading_precision()
	if (isnum(precision_at) && world.time < precision_at + SEA_PRECISION_KEPT)
		return precision_known
	var/best = 0
	if (body)
		for (var/turf/T in body.cells())
			for (var/atom/movable/A in T) // any storey: anyone aboard may have it, whatever deck they are on
				if (!isobj(A) && !isliving(A))
					continue
				for (var/obj/item/I in list(A) + A.GetAllContents(3))
					var/fine = sea_heading_precision(I)
					if (fine && (!best || fine < best))
						best = fine
	precision_known = best
	precision_at = world.time
	return best

/// Returns how far off a heading she holds may be, in degrees either way.
/datum/craft/proc/heading_doubt()
	return (heading_precision() || SEA_BY_EYE) / 2

/// Tells her crew when her sails start to luff. Called as her course is worked out.
/datum/craft/proc/luff_cue()
	var/now = sails_only() && in_irons()
	if (now == luffing)
		return
	luffing = now
	if (!now || anchored || speed <= 0 || (isnum(luff_told) && world.time < luff_told + SEA_HELM_TOLD))
		return
	luff_told = world.time
	crew_message(SPAN_WARNING("Her sails start to luff: she points too close to the wind."))

/// Tells her crew when she stops while her rudder is still turning her.
/datum/craft/proc/steerage_cue()
	if (anchored || QDELETED(src) || !course_free() || (!rudder && !isnum(steer_to)))
		return
	crew_message(SPAN_NOTICE("She loses way and no longer answers her rudder."))

#undef SEA_BY_EYE
#undef SEA_PRECISION_KEPT
