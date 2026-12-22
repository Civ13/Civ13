// ============================================================
// Bearings at sea without a compass (docs/sea-navigation-coverage.md)
// ------------------------------------------------------------
// Where the map turns on camera alignment (map metadata camera_alignment),
// nobody at sea is told which way north lies unless a heading instrument is
// aboard (sea_heading_instruments.dm). Without one:
//
// - the HELM page reads bow-up: no compass heading, the wind and every
//   contact given against her bow ("off the starboard bow"), the chart plotted
//   with her bow up; the Head north/east/south/west orders are gone;
// - a frame ship's wheel and a hull's description give no compass heading;
// - the Status tab's wind reads against the bow of whatever she stands on,
//   or with no direction at all when swimming.
//
// Sun shadows, the stars and coastlines stay as they are: they are the clues
// sailors used.
// ============================================================

/obj/map_metadata
	var/camera_alignment = FALSE // TRUE: at sea the view and readouts go by the vessel, not north (naval/sea_bearings.dm).

/// Returns TRUE when this map hides north at sea from anyone without a heading instrument.
/proc/sea_bow_up_rule()
	return map && map.camera_alignment

/// Returns TRUE when I tells its holder which way the bow points.
/proc/sea_heading_instrument(obj/item/I)
	return sea_heading_precision(I) > 0

/// Returns TRUE when M carries a heading instrument, in hand, worn or packed.
/proc/sea_carries_heading_instrument(atom/movable/M)
	for (var/obj/item/I in M.GetAllContents(3))
		if (sea_heading_instrument(I))
			return TRUE
	return FALSE

/// Returns TRUE when a heading instrument lies on one of these turfs or is carried by someone standing there.
/proc/sea_heading_instrument_on(list/turfs)
	for (var/turf/T in turfs)
		for (var/obj/item/I in T) // any storey: anyone aboard may have it, whatever deck they are on
			if (sea_heading_instrument(I) || sea_carries_heading_instrument(I))
				return TRUE
		for (var/mob/living/L in T) // any storey: anyone aboard may have it, whatever deck they are on
			if (sea_carries_heading_instrument(L))
				return TRUE
	return FALSE

/// Returns TRUE when M can tell north: the map shows it, M carries a heading instrument, or one is aboard the vessel M stands on.
/proc/sea_heading_known_to(mob/M)
	if (!sea_bow_up_rule() || sea_carries_heading_instrument(M))
		return TRUE
	var/turf/T = get_turf(M)
	if (!T)
		return FALSE
	var/datum/craft/C = craft_at(T)
	if (C && C.body)
		return C.heading_known()
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (istype(F.axis, /obj/structure/vehicleparts/axis/ship))
			var/obj/structure/vehicleparts/axis/ship/S = F.axis
			return S.heading_known()
	return FALSE

/// Returns where bearing_angle lies from a bow pointing at bow_angle, as a sailor says it: dead ahead, off the starboard bow, on the port beam, astern.
/proc/sea_side_words(bow_angle, bearing_angle)
	var/off = orbit_heading_delta(bow_angle, bearing_angle)
	var/side = off > 0 ? "starboard" : "port"
	off = abs(off)
	if (off <= 15)
		return "dead ahead"
	if (off <= 67)
		return "off the [side] bow"
	if (off <= 112)
		return "on the [side] beam"
	if (off <= 165)
		return "on the [side] quarter"
	return "astern"

/// Returns the bearing from here to there in degrees clockwise from north.
/proc/sea_bearing_angle(turf/here, turf/there)
	var/dx = there.x - here.x
	var/dy = there.y - here.y
	if (!dx && !dy)
		return 0
	return orbit_heading_normal(90 - arctan(dx, dy))

/// Returns list(starboard, ahead) in tiles: an east and north offset turned to a bow pointing at bow_angle.
/proc/sea_bow_offset(bow_angle, dx, dy)
	return list(round(dx * cos(bow_angle) - dy * sin(bow_angle), 1), round(dx * sin(bow_angle) + dy * cos(bow_angle), 1))

/// Returns the compass word that stands for a bow-relative angle on a bow-up page (north is the bow).
/proc/sea_bow_up_word(bow_angle, angle)
	return dir2text(angle2dir(orbit_heading_normal(angle - bow_angle))) || "north"

/// Returns the bow heading of the vessel on T where her crew cannot tell north (the map hides it at sea and no heading instrument is aboard), or null.
/proc/sea_hidden_bow_at(turf/T)
	if (!T || !sea_bow_up_rule())
		return null
	var/datum/craft/C = craft_at(T)
	if (C && C.body)
		// Her decks lie square on her facing, whatever course she holds.
		return C.heading_known() ? null : (dir2angle(C.body.heading()) || 0)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (istype(F.axis, /obj/structure/vehicleparts/axis/ship))
			var/obj/structure/vehicleparts/axis/ship/S = F.axis
			if (S.heading_known())
				return null
			// The bow itself, not her way: going astern she still points the same way.
			var/facing = S.steer_facing ? S.steer_side : S.dir
			return orbit_heading_normal(isnum(S.steer_heading) ? S.steer_heading : dir2angle(facing))
	return null

/// Returns the word aboard for direction dir from a bow pointing at bow_angle: forward, aft, port or starboard; with fine, also the four between, such as forward to port.
/proc/sea_bow_dir_word(bow_angle, dir, fine = FALSE)
	var/off = orbit_heading_delta(bow_angle, dir2angle(dir))
	var/side = off > 0 ? "starboard" : "port"
	off = abs(off)
	if (fine)
		if (off <= 22.5)
			return "forward"
		if (off <= 67.5)
			return "forward to [side]"
		if (off <= 112.5)
			return side
		if (off <= 157.5)
			return "aft to [side]"
		return "aft"
	if (off <= 45)
		return "forward"
	if (off >= 135)
		return "aft"
	return side

// ---- What the Status tab says of the wind -------------------------------------

/// Returns the bow heading in degrees of the vessel M stands on, or null.
/proc/sea_bow_under(mob/M)
	var/turf/T = get_turf(M)
	if (!T)
		return null
	var/datum/craft/C = craft_at(T)
	if (C && C.body)
		return C.course_angle()
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (istype(F.axis, /obj/structure/vehicleparts/axis/ship))
			var/obj/structure/vehicleparts/axis/ship/S = F.axis
			return S.ship_sail_angle()
	return null

/// Returns TRUE when M is at sea: on salt water, or aboard a vessel there.
/proc/sea_mob_at_sea(mob/M)
	var/turf/T = get_turf(M)
	if (!T)
		return FALSE
	return sea_water_at(T) || !isnull(sea_bow_under(M))

/// Returns the Status tab's wind line for M where north is hidden from them, or null to show the map's.
/proc/sea_status_wind(mob/M)
	if (!sea_bow_up_rule() || !sea_mob_at_sea(M) || sea_carries_heading_instrument(M))
		return null
	var/turf/T = get_turf(M)
	var/strength = weather_wind_at(T)
	var/word = capitalize(weather_wind_word(strength))
	var/bow = sea_bow_under(M)
	if (strength <= 0 || isnull(bow))
		return "[word]."
	return "[word] [sea_side_words(bow, dir2angle(weather_wind_dir_at(T)))]."

// ---- Vessels -------------------------------------------------------------------

/// Returns TRUE when her crew can tell her heading: the map shows north at sea, or a heading instrument is aboard.
/datum/craft/proc/heading_known()
	if (!sea_bow_up_rule() || !body)
		return TRUE
	return sea_heading_instrument_on(body.cells())

/// Returns TRUE when her crew can tell her heading: the map shows north at sea, or a heading instrument is aboard.
/obj/structure/vehicleparts/axis/ship/proc/heading_known()
	if (!sea_bow_up_rule())
		return TRUE
	var/list/turfs = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (isturf(F.loc))
			turfs |= F.loc
	return sea_heading_instrument_on(turfs)
