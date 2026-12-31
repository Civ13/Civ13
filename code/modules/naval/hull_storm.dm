// Heavy moving storms use local wind as the direction the sea is coming
// from. Sea state is sampled once per awake hull ledger step, never per hop.
// Use the existing bilge: a storm does not create holes or bypass pumps.

#define HULL_STORM_STEP_MAX 30
#define HULL_STORM_ROLL_SECONDS 90
#define HULL_STORM_WATER_SHARE 0.08
#define HULL_STORM_HELM_AGE (2 MINUTES)
#define HULL_STORM_WAVE_HEAVY 4.0

/datum/hull_ledger
	// Transient exposure, not hull damage. Restarting never advances the clock.
	var/tmp/storm_beam_seconds = 0
	var/tmp/storm_warned = FALSE
	var/tmp/datum/weakref/storm_pilot
	var/tmp/storm_pilot_until = 0
	var/tmp/helm_exposure_at = 0
	var/tmp/helm_exposure_warn_at = 0
	var/tmp/foghorn_at = 0

// Relative bearing: bow or stern seas (0), quartering (0.5), beam seas (1).
/// Returns how broadside a storm is to a heading: 1 for abeam, 0.5 for quartering, 0 otherwise.
/proc/hull_storm_beam(heading, from_dir)
	if (heading != NORTH && heading != EAST && heading != SOUTH && heading != WEST)
		return 0
	if (from_dir == turn(heading, 90) || from_dir == turn(heading, -90))
		return 1
	if (from_dir == NORTHEAST || from_dir == NORTHWEST || from_dir == SOUTHEAST || from_dir == SOUTHWEST)
		return 0.5
	return 0

/// Returns continuous storm beam exposure (0, 0.5 or 1) for a hull steering a free course angle in degrees.
/proc/hull_storm_beam_angle(course_deg, from_dir)
	if (!isnum(course_deg) || !from_dir)
		return 0
	var/from_deg = dir2angle(from_dir)
	if (isnull(from_deg))
		return 0
	var/off = abs(orbit_heading_delta(course_deg, from_deg))
	if (off >= 65 && off <= 115)
		return 1
	if (off >= 30 && off <= 150)
		return 0.5
	return 0

/// Returns how much the weather hits the hull broadside, or 0 when no storm applies.
/datum/hull_ledger/proc/storm_beam()
	if (!craft || sinking || grounded || depth_disabled || tiles < 1)
		return 0
	var/datum/craft_body/built/B = craft.body
	if (!istype(B) || istype(B, /datum/craft_body/built/air) || !B.placed())
		return 0
	// Sample at the helm, on a hull tile. The box origin can be outside
	// the hull on a nonrectangular ship.
	var/obj/structure/hull_tiller/T = helm()
	// An abstract voyage must not take damage from the weather beside its
	// mooring. The voyage and crossing own those ships until they return.
	if (!T || T.voyage || T.crossing_hold)
		return 0
	var/turf/at = get_turf(T)
	// The deck covering the turf is our own. Do not treat planks as shelter.
	if (!is_open_sea(at))
		return 0
	var/free_course = craft.course_free()
	var/wave_h = sea_wave_height_at(at)
	if (!weather_storm_count || weather_storm_strength(at.x, at.y) < WEATHER_BAND_HEAVY)
		if (wave_h >= HULL_STORM_WAVE_HEAVY)
			return free_course ? hull_storm_beam_angle(craft.course_way_angle(), sea_swell_from_dir_at(at)) : hull_storm_beam(B.heading(), sea_swell_from_dir_at(at))
		return 0
	var/beam = free_course ? hull_storm_beam_angle(craft.course_way_angle(), weather_wind_dir_at(at)) : hull_storm_beam(B.heading(), weather_wind_dir_at(at))
	if (wave_h >= HULL_STORM_WAVE_HEAVY)
		beam = max(beam, free_course ? hull_storm_beam_angle(craft.course_way_angle(), sea_swell_from_dir_at(at)) : hull_storm_beam(B.heading(), sea_swell_from_dir_at(at)))
	return beam

/// Returns TRUE when the hull is under way with full canvas set and ready.
/datum/hull_ledger/proc/storm_full_canvas()
	if (!under_way())
		return FALSE
	for (var/datum/craft_drive/fitted/sail/D in craft.drives)
		var/obj/structure/vehicleparts/movement/sail/S = D.source
		if (istype(S) && !QDELETED(S) && !S.torn && S.canvas == initial(S.canvas) && D.ready())
			return TRUE
	return FALSE

// A built small craft has little reserve; a larger one has to be dangerously
// laden, already awash, or carrying too much canvas for her ballast.
/// Returns TRUE when the hull is prone to capsizing in a storm, from size, load, depth or full canvas.
/datum/hull_ledger/proc/storm_unstable()
	return hull_class() == HULL_CLASS_SMALL || load > burden() * 2 || depth() >= HULL_DEPTH_AWASH || (crank() && storm_full_canvas()) || listing() // listing() in hull_list.dm

/// Advances storm exposure for the given seconds, warning the crew and possibly rolling the hull. Returns TRUE when something happened.
/datum/hull_ledger/proc/step_storm(seconds)
	var/beam = storm_beam()
	if (!beam)
		storm_warned = FALSE
		storm_beam_seconds = 0
		return FALSE
	var/elapsed = clamp(seconds, 0, HULL_STORM_STEP_MAX)
	if (!elapsed)
		return FALSE
	var/unstable = beam == 1 && storm_unstable()
	if (!unstable)
		storm_beam_seconds = 0
	if (beam == 1 && !storm_warned)
		storm_warned = TRUE
		craft.crew_message(SPAN_WARNING("Heavy seas are striking the [craft.name] broadside. Turn her bow into the waves. Reef or furl her sails and keep ahead of the incoming water."))
	if (beam < 1)
		storm_warned = FALSE
	// Flooding alone uses the normal awash cap. Capsizing is the separate
	// result of continuing to take heavy seas broadside while unstable.
	var/water_share = hull_class() == HULL_CLASS_SMALL ? HULL_STORM_WATER_SHARE * 2 : HULL_STORM_WATER_SHARE
	add_water(capacity() * water_share * beam * elapsed / 60)
	if (!unstable)
		return FALSE
	storm_beam_seconds = min(HULL_STORM_ROLL_SECONDS, storm_beam_seconds + elapsed)
	if (storm_beam_seconds == elapsed)
		craft.crew_message(SPAN_DANGER("The [craft.name] heels dangerously in the sea. Turn her out of the broadside or she may roll."))
	if (storm_beam_seconds < HULL_STORM_ROLL_SECONDS)
		return FALSE
	return storm_capsize()

// A recent accepted helm command, not proximity alone, identifies a pilot.
// Someone passively watching a course without any recent command is not
// observable as the pilot. Never keep a disconnected body alive for this.
/// Records H as the current storm pilot if they are an active player and the hull is under way.
/datum/hull_ledger/proc/note_storm_pilot(mob/living/human/H)
	storm_pilot = null
	storm_pilot_until = 0
	if (!H?.client || H.incapacitated() || !under_way())
		return
	storm_pilot = WEAKREF(H)
	storm_pilot_until = world.time + HULL_STORM_HELM_AGE

// A save decision samples live heading/sail trim, not the last storm tick.
// Look only near a conscious, connected player physically on their helm's
// deck; abandoned ships, passengers far from the helm, and voyages do not
// defer a save. Never walk cargo or all hulls for this test.
/// Returns TRUE when any player crew at a helm is at risk of a capsize in a storm.
/proc/any_crew_at_capsize_risk()
	if (!weather_storm_count)
		return FALSE
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || !watch_fit(H) || H.incapacitated() || !isturf(H.loc))
			continue
		var/turf/at = H.loc
		for (var/obj/structure/hull_tiller/T in range(1, at))
			var/datum/hull_ledger/L = T.craft?.ledger
			if (!L || !L.under_way() || !L.deck_holds(at))
				continue
			if (world.time >= L.storm_pilot_until || L.storm_pilot?.resolve() != H)
				continue
			if (L.storm_beam() == 1 && L.storm_unstable())
				return TRUE
	return FALSE

/// Returns TRUE when turf at has an overhead roof, upper deck or enclosed wheelhouse walls sheltering the helm.
/proc/hull_helm_sheltered(turf/at, atom/who = null)
	if (!istype(at))
		return FALSE
	var/area/A = get_area(at)
	if (istype(A) && (A.location != AREA_OUTSIDE || istype(A, /area/caribbean/roofed)))
		return TRUE
	if (locate(/obj/roof) in at)
		return TRUE
	if (under_canopy(at, who))
		return TRUE
	if (loft_at(at, 1))
		return TRUE
	var/walls = 0
	for (var/d in cardinal)
		var/turf/N = get_step(at, d)
		if (!N)
			continue
		if (N.density)
			walls++
			continue
		for (var/atom/movable/M in storey_contents(N, at))
			if (M.loc == N && M.density && !ismob(M) && (istype(M, /obj/structure) || istype(M, /obj/covers/wood_wall)))
				walls++
				break
	return walls >= 3

/// Applies cold and wet storm exposure to exposed helmsmen unless inside a sheltered wheelhouse.
/datum/hull_ledger/proc/step_helm_exposure(seconds = 5)
	if (!craft || !craft.body || !craft.body.placed() || sinking || depth_disabled || dived)
		return FALSE
	if (world.time < helm_exposure_at + 50)
		return FALSE
	helm_exposure_at = world.time
	var/obj/structure/hull_tiller/T = helm()
	var/turf/at = get_turf(T)
	if (!istype(at))
		return FALSE
	if (weather_storm_strength(at.x, at.y) < WEATHER_BAND_HEAVY && weather_wind_at(at) < 3 && sea_wave_height_at(at) < HULL_STORM_WAVE_HEAVY)
		return FALSE
	var/exposed = FALSE
	for (var/mob/living/human/H in range(1, T))
		if (QDELETED(H) || H.stat != CONSCIOUS || storey_out_of_reach(T, H))
			continue
		var/turf/ht = get_turf(H)
		if (hull_helm_sheltered(ht, H))
			continue
		exposed = TRUE
		H.cold_wetness = min(1, H.cold_wetness + clamp(seconds * 0.04, 0.02, 0.25))
		var/prot = clamp(H.get_cold_protection(H.bodytemperature - 15), 0, 0.95)
		H.bodytemperature = max(T0C - 5, H.bodytemperature - clamp(seconds * 0.35, 0.2, 2.5) * (1 - prot))
		if (world.time >= helm_exposure_warn_at + 300)
			helm_exposure_warn_at = world.time
			to_chat(H, SPAN_WARNING("Driving rain and cold spray soak you at the open helm. Build a wheelhouse roof or shelter out of the gale."))
	return exposed

/// Applies cold and wet storm exposure to exposed helmsmen aboard a turf vessel unless inside a wheelhouse.
/datum/vessel/proc/step_helm_exposure(seconds = 5)
	if (!placed || sunk)
		return FALSE
	if (world.time < helm_exposure_at + 50)
		return FALSE
	helm_exposure_at = world.time
	for (var/turf/T in cells())
		for (var/obj/structure/vessel_helm/W in T) // any storey: the vessel may carry its wheel on an island deck or upper storey
			var/turf/wt = get_turf(W)
			if (!istype(wt))
				continue
			if (weather_storm_strength(wt.x, wt.y) < WEATHER_BAND_HEAVY && weather_wind_at(wt) < 3 && sea_wave_height_at(wt) < HULL_STORM_WAVE_HEAVY)
				continue
			for (var/mob/living/human/H in range(1, W))
				if (QDELETED(H) || H.stat != CONSCIOUS || storey_out_of_reach(W, H))
					continue
				if (hull_helm_sheltered(get_turf(H), H))
					continue
				H.cold_wetness = min(1, H.cold_wetness + clamp(seconds * 0.04, 0.02, 0.25))
				var/prot = clamp(H.get_cold_protection(H.bodytemperature - 15), 0, 0.95)
				H.bodytemperature = max(T0C - 5, H.bodytemperature - clamp(seconds * 0.35, 0.2, 2.5) * (1 - prot))
				if (world.time >= helm_exposure_warn_at + 300)
					helm_exposure_warn_at = world.time
					to_chat(H, SPAN_WARNING("Driving rain and cold spray soak you at the open wheel. Shelter in a wheelhouse out of the gale."))
				return TRUE
	return FALSE

/// Returns a plain-English visibility and murk telemetry string at the hull's helm, or empty text in clear air.
/datum/hull_ledger/proc/murk_telemetry()
	var/turf/at = get_turf(helm()) || craft?.centre()
	if (!at)
		return ""
	var/murk = sea_murk_at(at)
	if (murk <= 0)
		return ""
	var/what = sea_murk_name(at) || "murk"
	return "Visibility is reduced by [what] (murk [murk], lookout [craft ? craft.lookout_range() : 0] tiles)."

/obj/structure/hull_tiller/verb/sound_foghorn()
	set category = null
	set name = "Sound foghorn"
	set desc = "Sound a foghorn warning and check visibility around the ship."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H))
		return
	if (!craft || !craft.ledger)
		to_chat(H, SPAN_WARNING("Commission her at the tiller first."))
		return
	if (world.time < craft.ledger.foghorn_at + 30)
		to_chat(H, SPAN_WARNING("The foghorn is still recharging."))
		return
	craft.ledger.foghorn_at = world.time
	var/turf/here = get_turf(src)
	playsound(here, 'sound/effects/blowing_horn.ogg', 100, FALSE, 12)
	craft.crew_message(SPAN_NOTICE("[H] sounds the [craft.name]'s foghorn."))
	var/telemetry = craft.ledger.murk_telemetry()
	if (telemetry)
		to_chat(H, SPAN_NOTICE(telemetry))
	for (var/client/C in clients)
		var/mob/M = C.mob
		var/turf/there = M ? get_turf(M) : null
		if (!there || there.z != here.z || craft.body?.contains(there))
			continue
		if (get_dist(here, there) <= VESSEL_RADAR_RANGE)
			to_chat(M, SPAN_NOTICE("A deep foghorn sounds from the [dir2text(get_dir(there, here))] ([craft.name])."))

#undef HULL_STORM_STEP_MAX
#undef HULL_STORM_ROLL_SECONDS
#undef HULL_STORM_WATER_SHARE
#undef HULL_STORM_HELM_AGE
#undef HULL_STORM_WAVE_HEAVY
