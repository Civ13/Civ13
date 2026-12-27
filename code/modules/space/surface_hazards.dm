// ============================================================
// Surface hazards (space settlement phase 4)
// ------------------------------------------------------------
// The barren surface has four hazards, rolled once a minute while someone
// is playing and a habitat module (not on the seabed), a landed lander, or
// a sealed compartment map is active. One clock (barren_hazards_clock) rolls
// them; natural rolls announce an early warning before onset:
//
// - Dust storms trigger blowing dust weather, blur open-ground sight and
//   choke solar arrays in the barren area. The airless Moon never rolls them.
// - Cold snaps drive the surface temperature down and increase heater load on
//   suits, landers and air units.
// - Solar flares irradiate anyone on unsheltered open ground; a pressure suit
//   blocks part of the dose and a module, lander, sealed rover or roofed room
//   blocks it.
// - Meteorites punch a hole in a barren-area module's hull, a Kettle hull
//   panel or solar leaf, or a printed habitat window.
//
// Event timers are plain globals counted down in seconds; they are not
// saved, so a restart ends any event in progress. Nothing scans turfs.
// ============================================================

#define BARREN_HAZARD_TICK_SECONDS 60
// Chances per minute of play (percent).
#define BARREN_DUST_CHANCE 1.5
#define BARREN_COLD_CHANCE 0.8
#define BARREN_FLARE_CHANCE 0.6
#define BARREN_METEOR_CHANCE 0.4
#define BARREN_DUST_SECONDS 600
#define BARREN_COLD_SECONDS 900
#define BARREN_FLARE_SECONDS 240
// Lead warning time before natural hazard onset (seconds).
#define BARREN_DUST_WARN_SECONDS 60
#define BARREN_COLD_WARN_SECONDS 60
#define BARREN_FLARE_WARN_SECONDS 90
#define BARREN_METEOR_WARN_SECONDS 10
// Post-touchdown grace period before natural hazards begin rolling (deciseconds).
#define BARREN_HAZARD_GRACE (15 MINUTES)
// Radiation per life tick on open ground during a flare, before armour.
#define BARREN_FLARE_DOSE 3
#define BARREN_DUST_BLUR 2
#define BARREN_DUST_SOLAR_FACTOR 0.2
#define BARREN_METEOR_BRUTE 15

var/global/barren_dust_seconds = 0
var/global/barren_cold_seconds = 0
var/global/barren_flare_seconds = 0
var/global/barren_dust_warning = 0
var/global/barren_cold_warning = 0
var/global/barren_flare_warning = 0
var/global/barren_meteor_warning = 0
// Last pulse, this session only (never saved).
var/global/barren_hazard_last_pulse = -1
// The once-a-minute clock's timer id, while it runs.
var/global/barren_hazard_timer = null
// Separate timer id for short warning-to-onset handoffs.
var/global/barren_warning_timer = null
// Earliest world.time at which natural hazards may roll (0 = no grace hold).
var/global/barren_hazard_grace_until = 0

/// Resets all barren hazard timers and counters cleanly.
/proc/barren_hazards_reset()
	if (barren_hazard_timer)
		deltimer(barren_hazard_timer)
		barren_hazard_timer = null
	if (barren_warning_timer)
		deltimer(barren_warning_timer)
		barren_warning_timer = null
	var/was_dust = barren_dust_seconds > 0
	barren_dust_seconds = 0
	barren_cold_seconds = 0
	barren_flare_seconds = 0
	barren_dust_warning = 0
	barren_cold_warning = 0
	barren_flare_warning = 0
	barren_meteor_warning = 0
	barren_hazard_last_pulse = -1
	barren_hazard_grace_until = 0
	if (was_dust && barren_world() && length(area_list))
		change_weather(WEATHER_NONE)

/// Starts a grace hold so freshly landed crews can establish shelter before hazards roll.
/proc/barren_hazards_set_grace(duration = BARREN_HAZARD_GRACE)
	barren_hazard_grace_until = max(barren_hazard_grace_until, world.time + max(0, duration))

/// Returns TRUE while a barren-world cold snap is active.
/proc/barren_cold_active()
	return barren_cold_seconds > 0

/// Returns the solar output multiplier for active barren dust storms (0.2 in dust, else 1).
/proc/barren_dust_solar_factor()
	return barren_dust_seconds > 0 ? BARREN_DUST_SOLAR_FACTOR : 1

/// Returns a short human-readable summary of active or incoming barren hazards.
/proc/barren_hazard_status()
	var/list/parts = list()
	if (barren_flare_seconds > 0)
		parts += "Solar flare ([ceil(barren_flare_seconds / 60)]m left)"
	else if (barren_flare_warning > 0)
		parts += "Solar flare warning ([barren_flare_warning]s)"
	if (barren_dust_seconds > 0)
		parts += "Dust storm ([ceil(barren_dust_seconds / 60)]m left)"
	else if (barren_dust_warning > 0)
		parts += "Dust storm warning ([barren_dust_warning]s)"
	if (barren_cold_seconds > 0)
		parts += "Cold snap ([barren_ambient_c()] C, [ceil(barren_cold_seconds / 60)]m left)"
	else if (barren_cold_warning > 0)
		parts += "Cold snap warning ([barren_cold_warning]s)"
	if (barren_meteor_warning > 0)
		parts += "Meteorite inbound ([barren_meteor_warning]s)"
	return length(parts) ? jointext(parts, "; ") : "Clear"

/// Starts the once-a-minute hazard clock if it is not already running.
/proc/barren_hazards_clock()
	if (barren_hazard_timer)
		return
	barren_hazard_timer = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(barren_hazards_clock_tick)), BARREN_HAZARD_TICK_SECONDS * 10, TIMER_STOPPABLE)

/// Returns TRUE when any warning countdown is ticking down toward onset.
/proc/barren_hazards_any_warning()
	return barren_dust_warning > 0 || barren_cold_warning > 0 || barren_flare_warning > 0 || barren_meteor_warning > 0

/// Schedules a 10-second warning countdown tick while any hazard warning is active.
/proc/barren_hazards_warning_clock()
	if (barren_warning_timer || !barren_hazards_any_warning())
		return
	barren_warning_timer = addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(barren_hazards_warning_tick)), 100, TIMER_STOPPABLE)

/// Advances pending hazard warnings by 10 seconds and starts any hazard whose lead time elapsed.
/proc/barren_hazards_warning_tick()
	barren_warning_timer = null
	barren_hazards_advance_warnings(10)
	barren_hazards_warning_clock()

/// Counts pending warning timers down by seconds and triggers hazards that reach zero.
/proc/barren_hazards_advance_warnings(seconds)
	if (seconds <= 0)
		return
	if (barren_dust_warning > 0)
		barren_dust_warning = max(0, barren_dust_warning - seconds)
		if (!barren_dust_warning)
			barren_hazard_start("dust")
	if (barren_cold_warning > 0)
		barren_cold_warning = max(0, barren_cold_warning - seconds)
		if (!barren_cold_warning)
			barren_hazard_start("cold")
	if (barren_flare_warning > 0)
		barren_flare_warning = max(0, barren_flare_warning - seconds)
		if (!barren_flare_warning)
			barren_hazard_start("flare")
	if (barren_meteor_warning > 0)
		barren_meteor_warning = max(0, barren_meteor_warning - seconds)
		if (!barren_meteor_warning)
			barren_meteor_strike()

/// Returns TRUE when a module, lander or barren compartment world stands where the hazards roll.
/proc/barren_hazards_wanted()
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (!QDELETED(C) && !C.submerged())
			return TRUE
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (!QDELETED(L) && L.rolls_hazards())
			return TRUE
	if (barren_world() && map && map.room_compartments())
		return TRUE
	return FALSE

/// One minute of the hazard clock: rolls the hazards while someone plays, and winds the clock again until no target remains.
/proc/barren_hazards_clock_tick()
	// This one-shot timer has fired; wind the next one while owners remain.
	barren_hazard_timer = null
	if (!length(habitat_cores) && !length(landed_landers) && !(barren_world() && map && map.room_compartments()))
		return FALSE
	barren_hazards_clock()
	if (!clients.len || !barren_hazards_wanted())
		return FALSE
	return barren_hazards_pulse()

// Called by the hazard clock; only the first call each minute does anything.
/// Runs one barren world hazard pulse if enough time has passed since the last. Returns FALSE when it is too soon.
/proc/barren_hazards_pulse()
	if (barren_hazard_last_pulse >= 0 && world.time < barren_hazard_last_pulse + BARREN_HAZARD_TICK_SECONDS * 10)
		return FALSE
	var/first = barren_hazard_last_pulse < 0
	barren_hazard_last_pulse = world.time
	if (first)
		return FALSE
	barren_hazards_step(BARREN_HAZARD_TICK_SECONDS, TRUE)
	return TRUE

// Counts events down and, when roll is TRUE, may start new warnings.
/// Advances the barren world hazards by seconds, optionally rolling for new ones, and advances station orbit upkeep.
/proc/barren_hazards_step(seconds, roll = TRUE)
	var/instant = seconds <= 0
	seconds = max(0, seconds)
	// Station orbits sink with the same clock (orbit_upkeep.dm).
	orbit_upkeep_step(seconds, roll)
	if (barren_dust_seconds > 0)
		barren_dust_seconds = max(0, barren_dust_seconds - seconds)
		if (!barren_dust_seconds)
			if (barren_world() && length(area_list))
				change_weather(WEATHER_NONE)
			barren_hazard_announce(SPAN_NOTICE("The dust storm blows itself out."))
	if (barren_cold_seconds > 0)
		barren_cold_seconds = max(0, barren_cold_seconds - seconds)
		if (!barren_cold_seconds)
			barren_hazard_announce(SPAN_NOTICE("The cold snap eases."))
	if (barren_flare_seconds > 0)
		barren_flare_seconds = max(0, barren_flare_seconds - seconds)
		if (!barren_flare_seconds)
			barren_hazard_announce(SPAN_NOTICE("The solar flare has passed. It is safe to go outside."))
	if (!roll || (barren_hazard_grace_until && world.time < barren_hazard_grace_until))
		return
	if (!barren_dust_seconds && !barren_dust_warning && space_world_has_dust_storms() && prob(BARREN_DUST_CHANCE))
		if (instant)
			barren_hazard_start("dust")
		else
			barren_hazard_warn("dust")
	if (!barren_cold_seconds && !barren_cold_warning && !orbit_world() && prob(BARREN_COLD_CHANCE))
		if (instant)
			barren_hazard_start("cold")
		else
			barren_hazard_warn("cold")
	if (!barren_flare_seconds && !barren_flare_warning && prob(BARREN_FLARE_CHANCE))
		if (instant)
			barren_hazard_start("flare")
		else
			barren_hazard_warn("flare")
	if (!barren_meteor_warning && prob(BARREN_METEOR_CHANCE))
		if (instant)
			barren_meteor_strike()
		else
			barren_hazard_warn("meteor")

/// Issues an early warning before a barren hazard begins. Returns TRUE when accepted.
/proc/barren_hazard_warn(kind)
	switch (kind)
		if ("dust")
			barren_dust_warning = BARREN_DUST_WARN_SECONDS
			barren_hazard_announce(SPAN_WARNING("Barometer dropping: a dust wall is approaching in [BARREN_DUST_WARN_SECONDS] seconds."))
		if ("cold")
			barren_cold_warning = BARREN_COLD_WARN_SECONDS
			barren_hazard_announce(SPAN_WARNING("Surface temperature falling: a cold snap reaches the site in [BARREN_COLD_WARN_SECONDS] seconds."))
		if ("flare")
			barren_flare_warning = BARREN_FLARE_WARN_SECONDS
			barren_hazard_announce(SPAN_DANGER("Solar proton surge detected: radiation spikes in [BARREN_FLARE_WARN_SECONDS] seconds. Get inside a lander, rover or roofed room."))
		if ("meteor")
			barren_meteor_warning = BARREN_METEOR_WARN_SECONDS
			barren_hazard_announce(SPAN_WARNING("Incoming bolide streak overhead - impact in [BARREN_METEOR_WARN_SECONDS] seconds."))
		else
			return FALSE
	barren_hazards_warning_clock()
	return TRUE

/// Starts a barren world hazard of the given kind immediately, such as a dust storm.
/proc/barren_hazard_start(kind)
	switch (kind)
		if ("dust")
			barren_dust_warning = 0
			barren_dust_seconds = BARREN_DUST_SECONDS
			if (barren_world() && length(area_list))
				change_weather(WEATHER_EXTREME)
			barren_hazard_announce(SPAN_WARNING("A dust storm rolls across the plain. Solar arrays drop to a fifth of normal output until it clears."))
		if ("cold")
			barren_cold_warning = 0
			barren_cold_seconds = BARREN_COLD_SECONDS
			barren_hazard_announce(SPAN_WARNING("A cold snap sets in at [barren_ambient_c()] C. Heaters draw extra power until it eases."))
		if ("flare")
			barren_flare_warning = 0
			barren_flare_seconds = BARREN_FLARE_SECONDS
			barren_hazard_announce(SPAN_DANGER("Solar flare! Radiation is high outside. Shelter inside a lander, sealed rover or roofed room."))
		else
			return FALSE
	return TRUE

// Tells everyone on barren ground, in a module, in a printed room or in a lander (not in orbit).
/// Tells every surface player in the barren world the hazard message.
/proc/barren_hazard_announce(message)
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (!istype(H) || istype(H.loc, /obj/structure/descent_craft))
			continue
		var/turf/T = get_turf(H)
		if (T && !isnull(T.outside_ambient_c()))
			to_chat(H, message)

// What a person on open ground suffers from the hazards in progress.
/// Applies the barren world hazard effects, such as a solar flare dose, to this human standing on turf T.
/mob/living/human/proc/barren_hazard_exposure(turf/T)
	if (barren_flare_seconds > 0 && !(locate(/obj/roof) in T))
		rad_act(barren_flare_dose(BARREN_FLARE_DOSE)) // long_stays.dm
	if (barren_dust_seconds > 0)
		eye_blurry = max(eye_blurry, BARREN_DUST_BLUR)

// Solar output multiplier for an area (modern_generation.dm).
/// Returns the solar power multiplier for area A, reduced during a barren dust storm.
/proc/barren_solar_factor(area/A)
	if (istype(A, /area/caribbean/nomads/barren))
		return barren_dust_solar_factor()
	return 1

/// Returns candidate printed windows in barren areas near landers or surface players.
/proc/barren_meteor_printed_targets()
	. = list()
	var/list/anchors = list()
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (!QDELETED(L) && istype(get_area(L), /area/caribbean/nomads/barren))
			anchors |= L
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	if (istype(M) && isturf(M.landing_turf) && istype(get_area(M.landing_turf), /area/caribbean/nomads/barren))
		anchors |= M.landing_turf
	for (var/client/C in clients)
		var/mob/living/human/H = C.mob
		if (istype(H) && !istype(H.loc, /obj/structure/descent_craft) && istype(get_area(H), /area/caribbean/nomads/barren))
			anchors |= H
	for (var/atom/A in anchors)
		for (var/obj/structure/window/printed/W in range(24, A))
			if (!QDELETED(W) && istype(get_area(W), /area/caribbean/nomads/barren))
				. |= W

/// Drops a meteor strike on target, or a random habitat core, Kettle hull/leaf or printed window in a barren area.
/proc/barren_meteor_strike(obj/structure/habitat_core/target = null)
	if (target)
		return barren_meteor_strike_habitat(target)
	var/list/candidates = list()
	for (var/obj/structure/habitat_core/C in habitat_cores)
		if (!QDELETED(C) && (istype(get_area(C), /area/caribbean/nomads/barren) || istype(get_area(C), /area/caribbean/nomads/orbit)))
			candidates += C
	for (var/obj/structure/landed_lander/kettle/K in landed_landers)
		if (!QDELETED(K) && istype(get_area(K), /area/caribbean/nomads/barren))
			candidates += K
	var/list/printed_windows = barren_meteor_printed_targets()
	if (length(printed_windows))
		candidates += "printed_window"
	if (!candidates.len)
		return null
	var/picked = pick(candidates)
	if (istype(picked, /obj/structure/habitat_core))
		return barren_meteor_strike_habitat(picked)
	if (istype(picked, /obj/structure/landed_lander/kettle))
		return barren_meteor_strike_kettle(picked)
	if (picked == "printed_window")
		var/obj/structure/window/printed/W = pick(printed_windows)
		var/turf/hit = get_turf(W)
		if (!hit)
			return null
		W.visible_message(SPAN_DANGER("A meteorite shatters \the [W]!"))
		W.shatter(FALSE)
		return hit
	return null

/// Strikes a habitat core's outer hull shell with a meteorite. Returns the struck turf or null.
/proc/barren_meteor_strike_habitat(obj/structure/habitat_core/target)
	if (!istype(target) || QDELETED(target) || habitat_strike_blocked(target))
		return null
	var/list/hull = list()
	for (var/turf/T in target.ring())
		if (istype(T, /turf/wall/habitat_shell))
			hull += T
	if (!hull.len)
		return null
	var/turf/hit = pick(hull)
	var/in_orbit = orbit_world()
	hit.ChangeTurf(in_orbit ? /turf/floor/space/orbit : /turf/floor/dirt/dust/regolith/crater, FALSE, FALSE)
	for (var/mob/living/M in range(1, hit))
		M.apply_damage(BARREN_METEOR_BRUTE, BRUTE)
	hit.visible_message(SPAN_DANGER(in_orbit ? "Debris punches through the hull!" : "A meteorite punches through the hull!"))
	if (in_orbit)
		orbit_attitude_knock_at(hit, ORBIT_KNOCK_DEBRIS, "debris") // orbit_attitude.dm
	return hit

/// Strikes one intact non-hatch Kettle hull panel or unfolded solar leaf. Never strikes crew directly.
/proc/barren_meteor_strike_kettle(obj/structure/landed_lander/kettle/K)
	if (!istype(K) || QDELETED(K))
		return null
	var/list/parts = list()
	for (var/obj/structure/lander_hull/P in K.hull_panels())
		if (!istype(P, /obj/structure/lander_hull/hatch) && P.condition > 0)
			parts += P
	for (var/obj/structure/lander_leaf/L in K.leaves())
		if (!QDELETED(L))
			parts += L
	if (!parts.len)
		return null
	var/obj/hit_part = pick(parts)
	var/turf/hit = get_turf(hit_part)
	if (istype(hit_part, /obj/structure/lander_hull))
		var/obj/structure/lander_hull/P = hit_part
		P.visible_message(SPAN_DANGER("A meteorite punches through \the [P]!"))
		P.take_hit(P.condition)
		return hit
	if (istype(hit_part, /obj/structure/lander_leaf))
		hit_part.visible_message(SPAN_DANGER("A meteorite shears off \the [hit_part]!"))
		qdel(hit_part)
		return hit
	return null

#undef BARREN_HAZARD_GRACE
#undef BARREN_DUST_WARN_SECONDS
#undef BARREN_COLD_WARN_SECONDS
#undef BARREN_FLARE_WARN_SECONDS
#undef BARREN_METEOR_WARN_SECONDS
