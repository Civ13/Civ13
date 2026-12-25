// ============================================================
// Finding north at sea, era by era (docs/sea-navigation-coverage.md)
// ------------------------------------------------------------
// - Read the Sky (every era): the sun by day, the pole star by night, in the
//   open and under a clear sky. Rough, and it lasts only as long as you look.
// - Lodestone needle (Workshops, Medieval): a magnetised sliver floated in a
//   bowl. Rough, to the nearest of eight points.
// - Compass (Optics & Instruments): its needle gives sixteen points.
// - Binnacle compass (Optics & Instruments): the helm's compass in its stand,
//   steady enough to steer by to a third of a point.
// - Log line (Optics & Instruments): her speed through the water and the set
//   of the current, for dead reckoning.
// - Gyrocompass (Naval Aviation, WW2): true north to a degree.
// - Radio direction finder (Naval Aviation, WW2): the bearing of every radio
//   station heard transmitting lately; two bearings fix her place.
//
// Any heading instrument aboard tells her crew her heading where the map hides
// north at sea (sea_bearings.dm). The sprites borrow existing art for now.
// ============================================================

#define SEA_SKY_PRECISION 45
#define SEA_SKY_ERROR 15
#define SEA_RDF_RANGE 200
#define SEA_RDF_HEARD (5 MINUTES)

/// Returns how finely A tells a heading, in degrees, or 0 when it tells none.
/proc/sea_heading_precision(atom/movable/A)
	if (istype(A, /obj/item/navigation_instrument/gyrocompass))
		return 1
	if (istype(A, /obj/item/weapon/compass/modern))
		return 5
	if (istype(A, /obj/item/navigation_instrument/binnacle))
		return 11.25
	if (istype(A, /obj/item/weapon/compass))
		return 22.5
	if (istype(A, /obj/item/navigation_instrument/lodestone))
		return 45
	return 0

/// Returns a heading in degrees as fine as precision allows: a point of the compass, or degrees.
/proc/sea_heading_words(angle, precision)
	angle = orbit_heading_normal(angle)
	if (precision >= 45)
		return dir2text(angle2dir(angle)) || "north"
	if (precision >= 22.5)
		return chart_bearing_name(angle)
	var/step = max(1, precision)
	var/degrees = round(round(angle / step, 1) * step, 1) % 360
	return "[degrees < 100 ? "0" : ""][degrees < 10 ? "0" : ""][degrees] degrees"

/// Returns where angle lies from someone facing facing_angle: ahead, to your right, behind you.
/proc/sea_person_side_words(facing_angle, angle)
	var/off = orbit_heading_delta(facing_angle, angle)
	var/side = off > 0 ? "right" : "left"
	off = abs(off)
	if (off <= 22)
		return "straight ahead"
	if (off <= 67)
		return "ahead and to your [side]"
	if (off <= 112)
		return "to your [side]"
	if (off <= 157)
		return "behind you to your [side]"
	return "behind you"

/// Returns what a heading reading tells user, by_what being the source ("the needle", "the sun"), error a skew in degrees.
/proc/sea_heading_reading(mob/user, precision, by_what, error = 0)
	var/bow = sea_bow_under(user)
	if (!isnull(bow))
		return "By [by_what], she heads [sea_heading_words(bow + error, precision)]."
	var/facing = dir2angle(user.dir)
	return "By [by_what], north lies [sea_person_side_words(facing + error, 0)]: you face [sea_heading_words(facing + error, precision)]."

// ---- Read the Sky --------------------------------------------------------------

/// Returns why user cannot read north from the sky here and now, or null when they can.
/proc/sea_sky_problem(mob/user)
	if (!weather_instrument_open(user))
		return "You need the open sky overhead."
	if (weather_air && weather_cloud_at(user) >= 0.7)
		return "Cloud hides the sky."
	if (weather_fog_level(user) == "fog")
		return "Fog hides the sky."
	return null

/// Returns what lights the way north at this hour: the sun or the pole star.
/proc/sea_sky_guide()
	if (sun_is_down())
		return map && isnum(map.sun_latitude) && map.sun_latitude < 0 ? "the southern stars" : "the pole star"
	return "the sun"

/mob/living/human/verb/read_the_sky()
	set name = "Read the Sky"
	set category = "IC"
	if (incapacitated())
		return
	var/problem = sea_sky_problem(src)
	if (problem)
		to_chat(src, SPAN_WARNING(problem))
		return
	var/guide = sea_sky_guide()
	to_chat(src, SPAN_NOTICE("You look up for [guide]..."))
	if (!sea_wait_aboard(src, 30, src))
		return
	problem = sea_sky_problem(src)
	if (problem)
		to_chat(src, SPAN_WARNING(problem))
		return
	to_chat(src, SPAN_NOTICE(sea_heading_reading(src, SEA_SKY_PRECISION, guide, rand(-SEA_SKY_ERROR, SEA_SKY_ERROR))))

// ---- Instruments ---------------------------------------------------------------

/obj/item/navigation_instrument/lodestone
	name = "lodestone needle"
	desc = "A sliver of iron stroked on a lodestone and floated on a chip of wood in a bowl of water. It swings round to point roughly north."
	icon = 'icons/obj/navigation_instruments.dmi'
	icon_state = "lodestone"
	w_class = ITEM_SIZE_TINY

/obj/item/navigation_instrument/lodestone/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the needle")))

/obj/item/navigation_instrument/binnacle
	name = "binnacle compass"
	desc = "A compass slung in gimbals inside a brass stand, lit for night watches. Aboard, it gives her heading steadily enough to steer by."
	icon_state = "binnacle"
	w_class = ITEM_SIZE_LARGE
	slot_flags = 0

/obj/item/navigation_instrument/binnacle/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the binnacle")))

/obj/item/navigation_instrument/binnacle/attack_hand(mob/user)
	if (isturf(loc) && user.a_intent == I_HELP && !isnull(sea_bow_under(user)))
		to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the binnacle")))
		return
	return ..()

/obj/item/navigation_instrument/gyrocompass
	name = "gyrocompass"
	desc = "A fast-spinning gyroscope in a gimballed case that settles on true north and holds it, whatever iron lies about. Its dial gives her heading to a degree."
	icon = 'icons/obj/navigation_instruments.dmi'
	icon_state = "gyrocompass"
	w_class = ITEM_SIZE_LARGE
	slot_flags = 0

/obj/item/navigation_instrument/gyrocompass/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the gyrocompass")))

/obj/item/navigation_instrument/gyrocompass/attack_hand(mob/user)
	if (isturf(loc) && user.a_intent == I_HELP && !isnull(sea_bow_under(user)))
		to_chat(user, SPAN_NOTICE(sea_heading_reading(user, sea_heading_precision(src), "the gyrocompass")))
		return
	return ..()

// ---- The log line --------------------------------------------------------------

/obj/item/navigation_instrument/log_line
	name = "log line"
	desc = "A weighted wooden chip on a line knotted at even lengths, paid out astern while a sandglass runs. The knots counted give her speed through the water, and the way the line streams shows the current."
	icon = 'icons/obj/navigation_instruments.dmi'
	icon_state = "log_line"

/// Returns list(knots through the water, current east, current north) for the vessel under M, or null when there is none.
/proc/sea_log_reading(mob/M)
	var/turf/T = get_turf(M)
	if (!T)
		return null
	var/speed = null
	var/datum/craft/C = craft_at(T)
	if (C && C.body)
		speed = (C.anchored || C.speed <= 0) ? 0 : C.course_water_speed()
	else
		for (var/obj/structure/vehicleparts/frame/F in T)
			if (istype(F.axis, /obj/structure/vehicleparts/axis/ship))
				var/obj/structure/vehicleparts/axis/ship/S = F.axis
				speed = (S.moving && S.currentspeed > 0) ? S.ship_water_speed() : 0
				break
	if (isnull(speed))
		return null
	var/list/current = sea_current_at(T)
	return list(round(speed * 1.944, 0.1), current ? current[1] : 0, current ? current[2] : 0)

/obj/item/navigation_instrument/log_line/attack_self(mob/user)
	if (isnull(sea_bow_under(user)))
		to_chat(user, SPAN_WARNING("You need to be aboard a vessel to stream the log."))
		return
	to_chat(user, SPAN_NOTICE("You pay out the log astern and count the knots..."))
	if (!sea_wait_aboard(user, 30, src))
		return
	var/list/reading = sea_log_reading(user)
	var/bow = sea_bow_under(user)
	if (!reading || isnull(bow))
		return
	var/text = reading[1] > 0 ? "She makes about [reading[1]] knot\s through the water." : "She is making no way through the water."
	var/east = reading[2]
	var/north = reading[3]
	var/knots = round(sqrt(east * east + north * north) * 1.944, 0.1)
	if (knots >= 0.1)
		var/set_to = orbit_heading_normal(90 - arctan(east, north))
		var/words = sea_heading_known_to(user) ? "toward the [chart_bearing_name(set_to)]" : sea_side_words(bow, set_to)
		text += " A current of about [knots] knot\s sets her [words]."
	to_chat(user, SPAN_NOTICE(text))

// ---- The radio direction finder ------------------------------------------------

/obj/item/navigation_instrument/direction_finder
	name = "radio direction finder"
	desc = "A receiver with a turning loop aerial. Swung while a station is on the air until it fades to nothing, the loop points along its bearing; two bearings fix where you are."
	icon = 'icons/obj/navigation_instruments.dmi'
	icon_state = "direction_finder"
	w_class = ITEM_SIZE_NORMAL
	slot_flags = 0

// Stations a direction finder can take a bearing on: radios heard transmitting
// lately, as a weak reference to the radio -> list(world.time, frequency sent on).
// Weak references, so a radio destroyed is never kept alive here.
var/global/list/sea_rdf_stations // lazy (GLOBALS RULE)

/// Notes that radio R has just transmitted, so a direction finder can take its bearing (radio_broadcast calls it).
/proc/sea_rdf_heard(obj/R)
	if (!isobj(R))
		return
	LAZYINITLIST(sea_rdf_stations)
	// Old entries go once the registry grows, whether or not anyone listens.
	if (sea_rdf_stations.len > 50)
		for (var/datum/weakref/W in sea_rdf_stations.Copy())
			var/list/entry = sea_rdf_stations[W]
			if (!W.resolve() || world.time - entry[1] > SEA_RDF_HEARD)
				sea_rdf_stations -= W
	sea_rdf_stations[WEAKREF(R)] = list(world.time, radio_set_freq(R))

/// Returns the stations a direction finder at T can hear: list of list(frequency, bearing, distance), nearest first.
/proc/sea_radio_bearings(turf/T, range = SEA_RDF_RANGE)
	var/list/found = list()
	if (!T || !sea_rdf_stations)
		return found
	for (var/datum/weakref/W in sea_rdf_stations.Copy())
		var/obj/R = W.resolve()
		var/list/heard = sea_rdf_stations[W]
		if (!R || world.time - heard[1] > SEA_RDF_HEARD)
			sea_rdf_stations -= W
			continue
		var/turf/at = get_turf(R)
		if (!at || at.z != T.z)
			continue
		// The same reception rule as the radios themselves (radio_bands.dm).
		if (radio_band_blocked(R, T))
			continue
		var/distance = get_dist(T, at)
		if (distance < 1 || distance > range)
			continue
		var/list/entry = list(heard[2], sea_bearing_angle(T, at), distance)
		var/index = 1
		for (var/list/other in found)
			if (other[3] > distance)
				break
			index++
		found.Insert(index, list(entry))
	return found

/obj/item/navigation_instrument/direction_finder/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE("You swing the loop round, listening for the stations to fade..."))
	if (!sea_wait_aboard(user, 40, src))
		return
	var/turf/T = get_turf(user)
	var/list/found = sea_radio_bearings(T)
	if (!found.len)
		to_chat(user, SPAN_WARNING("No station has been on the air lately."))
		return
	var/bow = sea_bow_under(user)
	var/true_north = sea_heading_known_to(user)
	var/list/lines = list()
	for (var/i = 1 to min(3, found.len))
		var/list/entry = found[i]
		var/where
		if (true_north)
			where = "bears [sea_heading_words(entry[2], 5)]"
		else if (!isnull(bow))
			where = "lies [sea_side_words(bow, entry[2])]"
		else
			where = "lies [sea_person_side_words(dir2angle(user.dir), entry[2])]"
		lines += "The station on [entry[1]] kHz [where]."
	to_chat(user, SPAN_NOTICE(jointext(lines, " ")))

#undef SEA_SKY_PRECISION
#undef SEA_SKY_ERROR
#undef SEA_RDF_RANGE
#undef SEA_RDF_HEARD

// How many pixels a thing may slip away from the work before a wait aboard breaks off.
#define SEA_WAIT_SLIP 16

/// Returns how many pixels apart A and B stand, by whichever axis is further. Things on one deck keep it as she sails.
/proc/sea_pixels_apart(atom/A, atom/B)
	var/list/place_a = sea_pixel_place(A)
	var/list/place_b = sea_pixel_place(B)
	return max(abs(place_a[1] - place_b[1]), abs(place_a[2] - place_b[2]))

/// Returns where A stands on the map in pixels, as list(x, y); something held or stored stands with its holder.
/proc/sea_pixel_place(atom/A)
	while (A && !isturf(A) && !isturf(A.loc) && A.loc)
		A = A.loc
	if (!A)
		return list(0, 0)
	var/atom/movable/M = A
	return list(A.x * world.icon_size + (istype(M) ? M.step_x : 0), A.y * world.icon_size + (istype(M) ? M.step_y : 0))

// A navigator standing on a deck under way is carried by it: the wait asks
// only that they keep their place on the deck (craft/vehicle_offset.dm),
// checked all through it, so a walk away and back still breaks it off. A
// quarter turn of the vessel under them breaks it off too.
/// Waits delay for user at target as do_after does, letting a moving deck carry them. With beside, that thing must stay as near as it was. Returns TRUE when it was not interrupted.
/proc/sea_wait_aboard(mob/user, delay, atom/target, atom/beside = null)
	var/list/place = vehicle_offset_deck_place(user)
	if (!place)
		return do_after(user, delay, target)
	// The deck moves the user's own tile, so the user is not also the thing to watch.
	if (target == user)
		target = null
	var/datum/progressbar/bar = new(user, delay, target || user)
	var/start = world.time
	// By pixels: two things on one deck can cross into their next tiles a moment apart.
	var/reach = beside ? sea_pixels_apart(user, beside) + SEA_WAIT_SLIP : 0
	var/holding = user.get_active_hand()
	. = TRUE
	while (world.time < start + delay)
		if (!do_after(user, 1, target, progress = FALSE, can_move = TRUE) || !user || QDELETED(user) || user.get_active_hand() != holding || !vehicle_offset_deck_still(user, place) || (beside && (QDELETED(beside) || sea_pixels_apart(user, beside) > reach)))
			. = FALSE
			break
		bar.update(world.time - start)
	qdel(bar)

#undef SEA_WAIT_SLIP
