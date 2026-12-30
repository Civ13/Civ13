// Modular aircraft, phase 1: the flight core.
//
// An aircraft is a modular vehicle whose altitude is the z-level it is on.
// On the ground it taxis like a car: any gear, steering, reverse, into and out
// of hangar bays, along roads and taxiways, without ever lifting off. Only a
// takeoff roll leaves the ground: at full throttle on runway tiles, or on open
// ground once the pilot has pressed Climb to line up for a field takeoff. Then
// it is airborne on the level it took off from, a storey of the sky over the
// ground (aircraft_surface_flight.dm).
// Its altitude is counted on the ground's hill height scale (aircraft_altitude.dm):
// up to the top of that scale it is in low flight, among the hills, trees and
// walls below and the upper storeys around it; above it, it cruises over them.
// Descending in low flight close to the ground at approach speed lands it: smoothly
// over a runway or over flat, smooth open ground (no grade under the airframe,
// no loose rock or gravel), or in a rough landing over dry ground with a grade
// of one level, which strains the airframe and drags the plane to a stop. Over water, trenches,
// lava or obstacles, or after a stall, it crash-lands.

// AIRCRAFT_GROUND, AIRCRAFT_LOW and AIRCRAFT_CRUISE live in code/__defines/aircraft.dm.
// Seconds without lift (too slow, stopped) before a stall (aircraft_aero.dm).
#define AIRCRAFT_STALL_SECONDS 3
// A second Descend within this time forces a crash landing off a runway.
#define AIRCRAFT_FORCE_LANDING_WINDOW (5 SECONDS)
// Share of the frames that must be over runway for a landing. A 3-wide plane
// drifting one tile off a 3-wide strip still lands.
#define AIRCRAFT_LANDING_RUNWAY_SHARE 0.5
// How far (in tiles) a crashing or restored aircraft looks for clear ground.
#define AIRCRAFT_CRASH_SEARCH 6
// Fuel burnt for each tile flown, at real-world economy (a tile is a metre
// and a unit a litre, code/__defines/liquid_fuels.dm): litres a tile for
// each unit of the engine's thrift as flight reckons it. A kit plane
// (thrift 0.35) burns about 16 litres a hundred kilometres at cruise, like
// a real light plane, and twice that a tile in low flight.
#define AIRCRAFT_TILE_FUEL 0.00046
#define AIRCRAFT_FLIGHT_BURN_LOW 2
#define AIRCRAFT_FLIGHT_BURN_CRUISE 1
// Seconds of fuel left when the pilot is told to land.
#define AIRCRAFT_LOW_FUEL_SECONDS 20

var/global/list/airborne_aircraft = list()

/obj/structure/vehicleparts/axis/aircraft
	name = "aircraft"
	desc = "The controls and frame of a light aircraft."
	vehicle_type = "car"
	// On the ground it taxis at a car's pace (vehicle_speeds.dm); in the air
	// aircraft_step_delay() (aircraft_load.dm) flies faster than that.
	speed_class = "car"
	speeds = 5
	maxpower = 800
	speedlist = alist(1=8,2=5,3=3,4=1.4,5=0.6)
	turntimer = 10
	var/flight_state = AIRCRAFT_GROUND
	// Tiles rolled at full throttle on runway before the wheels leave it.
	var/takeoff_roll = 8
	// The same off a runway: open ground works, it just needs a longer roll.
	var/rough_takeoff_roll = 16
	// Lowest gear that keeps the aircraft flying.
	var/stall_gear = 2
	// Highest gear at which it can land on a runway.
	var/landing_gear = 2
	var/tmp/runway_roll = 0
	// Climb pressed on the ground: the next full-throttle roll may lift off
	// open ground too. Without it the plane only taxis off a runway.
	var/tmp/takeoff_armed = FALSE
	var/tmp/field_hint_given = FALSE
	var/tmp/stall_seconds = 0
	var/tmp/flight_watching = FALSE
	var/tmp/force_landing_until = 0
	var/tmp/no_airspace_warned = FALSE
	// The last step was refused by the edge of the world: no lift either.
	var/tmp/edge_blocked = FALSE
	// The low fuel warning was given this flight.
	var/tmp/low_fuel_warned = FALSE
	// Until then a flight demonstration is being recorded aboard (demonstrations.dm).
	var/tmp/demo_recording_until = 0
	var/tmp/lone_move_logged = -1000 // world.time of the last lone part move logged (aircraft_integrity.dm)

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return (key in list("runway_roll", "takeoff_armed", "field_hint_given", "stall_seconds", "flight_watching", "force_landing_until", "no_airspace_warned", "edge_blocked", "low_fuel_warned", "experimental_use_watching", "air_departure_hold", "demo_recording_until", "lone_move_logged")) || ..(key)

/// Returns TRUE when the aircraft is off the ground.
/obj/structure/vehicleparts/axis/aircraft/proc/airborne()
	return flight_state != AIRCRAFT_GROUND

// The axis sits inside a frame, where its own z reads 0.
/// Returns the z level the aircraft is on, or 0.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_z()
	var/turf/T = get_turf(src)
	return T ? T.z : 0

/obj/structure/vehicleparts/axis/aircraft/Destroy()
	airborne_aircraft -= src
	clear_shadows()
	clear_bomb_sight()
	return ..()

/// Sends text to the aircraft's pilot.
/obj/structure/vehicleparts/axis/aircraft/proc/pilot_message(text)
	if (driver)
		to_chat(driver, text)

/// Returns TRUE while the aircraft flies on without a pilot in the seat (pure predicate, no side effects).
/obj/structure/vehicleparts/axis/aircraft/can_run_unmanned()
	return airborne()

// Leaving the pilot's seat in the air is no crash: the engine runs on, and she
// flies straight ahead until someone takes the controls again.
/obj/structure/vehicleparts/axis/aircraft/runs_on_unmanned(mob/user)
	if (!airborne())
		return FALSE
	to_chat(user, SPAN_WARNING("Nobody is at the controls of \the [src]: she flies straight on until someone takes them."))
	return TRUE

/// Returns the living mobs aboard the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/crew()
	. = list()
	for (var/mob/living/M in transporting)
		. += M

// Open air drops what enters it unless an airborne aircraft carries it.
/// Returns TRUE when aircraft claim turf T for atom A.
/proc/aircraft_holds(turf/T, atom/movable/A)
	if (!T)
		return FALSE
	// Mid-climb or mid-move, the tiles an aircraft is transforming are its own.
	if (istype(T.vehicle_transforming, /obj/structure/vehicleparts/axis/aircraft))
		return TRUE
	// A pedal airship aloft holds itself and its rider (pedal_airship.dm).
	if (aloft_pedal_airships.len && pedal_airship_holds(T, A))
		return TRUE
	if (!airborne_aircraft.len)
		return FALSE
	// Standing on an airborne frame holds; stepping off it does not.
	for (var/obj/structure/vehicleparts/frame/F in T)
		var/obj/structure/vehicleparts/axis/aircraft/V = F.axis
		if (istype(V) && V.airborne())
			return TRUE
	return FALSE

// Turf hooks for decks that act as runways without a runway cover, such as
// a carrier's flight deck (code/modules/naval/carrier.dm).
/// Returns TRUE when this turf is a runway. Overridden by runway turfs.
/turf/proc/aircraft_runway()
	return FALSE

// A deck a rolling plane must not leave: the step off it is refused.
/// Returns TRUE when this turf is an aircraft deck. Overridden by deck turfs.
/turf/proc/aircraft_deck()
	return FALSE

// Arresting wires: a plane that lands here stops on the spot.
/// Returns TRUE when this turf stops landing aircraft. Overridden by arrester turfs.
/turf/proc/arrests_aircraft()
	return FALSE

// Ground an aircraft can set down on without a runway: dry, level and solid.
// Obstacles on it are checked separately (obstacle_at).
/// Returns TRUE when this turf is rough ground for aircraft landing.
/turf/proc/aircraft_rough_ground()
	return !density

/turf/sky/aircraft_rough_ground()
	return FALSE

/turf/floor/aircraft_rough_ground()
	return ..() && !watertile && !water_level

// Ground smooth enough to roll out on like a runway when it is also flat:
// not loose rock, gravel or a mine floor.
/// Returns TRUE when this turf is a smooth surface for aircraft landing.
/turf/proc/aircraft_smooth_surface()
	return TRUE

/turf/floor/rocky/aircraft_smooth_surface()
	return terrain_floor_covered()

/turf/floor/gravel/aircraft_smooth_surface()
	return terrain_floor_covered()

/turf/floor/mining/aircraft_smooth_surface()
	return terrain_floor_covered()

/turf/floor/trench/aircraft_rough_ground()
	return FALSE

/turf/floor/lava/aircraft_rough_ground()
	return FALSE

/// Returns TRUE when turf T is part of a runway.
/proc/aircraft_runway_at(turf/T)
	return T && (T.aircraft_runway() || (locate(/obj/covers/roads/modern/runway) in T))

/// Returns the frames that belong to this aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/frames()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.axis == src && !QDELETED(F))
			. += F

/// Returns TRUE when every frame of the aircraft is on a runway.
/obj/structure/vehicleparts/axis/aircraft/proc/on_runway()
	var/list/F = frames()
	if (!F.len)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in F)
		if (!aircraft_runway_at(get_turf(FR)))
			return FALSE
	return TRUE

// The share of frames that would stand on runway at target_z, 0 to 1.
/// Returns the share of the aircraft's frames on a runway at the given level.
/obj/structure/vehicleparts/axis/aircraft/proc/runway_share(target_z)
	var/list/F = frames()
	if (!F.len)
		return 0
	var/on = 0
	for (var/obj/structure/vehicleparts/frame/FR in F)
		if (aircraft_runway_at(locate(FR.x, FR.y, target_z)))
			on++
	return on / F.len

// Whether every frame would stand on dry open ground at target_z.
/// Returns TRUE when any frame has rough ground below it at the given level.
/obj/structure/vehicleparts/axis/aircraft/proc/rough_ground_below(target_z)
	var/list/F = frames()
	if (!F.len)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in F)
		var/turf/T = locate(FR.x, FR.y, target_z)
		if (!T || !T.aircraft_rough_ground())
			return FALSE
	return footprint_level(target_z)

// Open ground flat and smooth enough for a landing without damage: no grade
// at all under the footprint and no loose rock or gravel. Only checked where
// rough_ground_below() already holds.
/// Returns TRUE when the ground below at the given level is a smooth, level field.
/obj/structure/vehicleparts/axis/aircraft/proc/smooth_field_below(target_z)
	for (var/obj/structure/vehicleparts/frame/FR in frames())
		var/turf/T = locate(FR.x, FR.y, target_z)
		if (!T || !T.aircraft_smooth_surface())
			return FALSE
	return footprint_grade(target_z) == 0

// The first thing at T that an aircraft on that level would fly into.
/// Returns what blocks the aircraft at turf T, or null when clear.
/obj/structure/vehicleparts/axis/aircraft/proc/obstacle_at(turf/T)
	if (!T)
		return "the edge of the world"
	if (T.density)
		return T
	for (var/obj/covers/C in T)
		if (C.density)
			return C
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		// What stands on a storey under the ground or under a deck is not in her way.
		if (!S.density || S.storey_fitting < 0 || (S in transporting) || (S in components) || S == src || S.aloft_in == src)
			continue
		if (istype(S, /obj/structure/vehicleparts/frame))
			var/obj/structure/vehicleparts/frame/F = S
			if (F.axis == src)
				continue
		return S
	return null

/// Returns the first obstacle in the aircraft's footprint at the level, offset by dx and dy, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/clear_at_level(target_z, dx = 0, dy = 0)
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = locate(F.x + dx, F.y + dy, target_z)
		var/hit = obstacle_at(T)
		if (hit)
			return hit
	return null

// The nearest offset at which the whole footprint fits on target_z without
// hitting anything, searching outward from straight below; null when none
// is within AIRCRAFT_CRASH_SEARCH tiles.
/// Returns the nearest x and y offset at which the footprint is clear on the level.
/obj/structure/vehicleparts/axis/aircraft/proc/clear_footprint_offset(target_z)
	if (!clear_at_level(target_z))
		return list(0, 0)
	for (var/r = 1, r <= AIRCRAFT_CRASH_SEARCH, r++)
		for (var/dx = -r, dx <= r, dx++)
			for (var/dy = -r, dy <= r, dy++)
				if (abs(dx) != r && abs(dy) != r)
					continue
				if (!clear_at_level(target_z, dx, dy))
					return list(dx, dy)
	return null

// Moves the whole aircraft and everything aboard to target_z, shifted by
// dx, dy tiles (straight up or down by default). Altitude is whole tiles: a
// plane moving by pixels squares on her tiles first (vehicle_offset_air.dm).
/// Moves the whole aircraft to the target level, shifted by dx and dy.
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_shift(target_z, dx = 0, dy = 0)
	vehicle_offset_square()
	return shift_vehicle_level(target_z, dx, dy)

/// Sets the aircraft's flight state and updates what depends on whether it is airborne.
/obj/structure/vehicleparts/axis/aircraft/proc/set_flight_state(state)
	var/was_airborne = airborne()
	flight_state = state
	takeoff_armed = FALSE
	field_hint_given = FALSE
	if (airborne())
		if (!was_airborne)
			start_altitude()
			low_fuel_warned = FALSE
		if (flight_state == AIRCRAFT_CRUISE)
			altitude = max(altitude, AIRCRAFT_SURFACE_CEILING + 1)
		else
			altitude = min(altitude, AIRCRAFT_SURFACE_CEILING)
		airborne_aircraft |= src
		flight_watch()
	else
		airborne_aircraft -= src
		stall_seconds = 0
		gliding = FALSE
		edge_blocked = FALSE
		crosswind_accum = 0
		icing_warned_band = 0
		var/turf/T = get_turf(src)
		var/temp = T ? weather_precip_temp(T) : null
		if (isnum(temp) && temp > 2)
			icing_level = 0
		// On the ground an ILS approach is over (aircraft_ils.dm).
		ils_disconnect()
		altitude = 0
		target_altitude = 0
	// On the surface level the airframe is a storey of the sky (aircraft_surface_flight.dm).
	aloft_state_changed(was_airborne)
	update_flight_visuals()
	update_bomb_sight()

/// Tries to take off, optionally checking the completed ground roll against the fresh load.
/obj/structure/vehicleparts/axis/aircraft/proc/try_takeoff(require_roll = FALSE)
	// A tow line keeps it on the ground; the roll starts over, so the
	// warning repeats once per takeoff distance, not every tile. A glider on
	// the line lifts off with its tug (aircraft_glider.dm).
	if ((tow_in || tow_out) && !glider_tow_takeoff_allowed())
		pilot_message(SPAN_WARNING("A tow line still holds the plane to the ground. Cast it off before taking off."))
		runway_roll = 0
		return FALSE
	if (too_heavy_to_fly(TRUE))
		pilot_message(SPAN_WARNING("The plane is too heavy to lift off. Unload some cargo or passengers."))
		runway_roll = 0
		return FALSE
	// Too nose- or tail-heavy to rotate (aircraft_balance.dm).
	var/balance_why = balance_takeoff_refusal()
	if (balance_why)
		pilot_message(SPAN_WARNING(balance_why))
		runway_roll = 0
		return FALSE
	// The cached load may have made the taxi loop start this check early.
	if (require_roll && runway_roll < takeoff_distance())
		return FALSE
	// The last ground tile can spend the rest of the fuel.
	if (require_roll && (!engine?.on || fuel_left() <= 0))
		runway_roll = 0
		return FALSE
	// Broken blades or torn-through wings (aircraft_maintenance.dm).
	var/why = flight_part_refusal()
	if (why)
		pilot_message(SPAN_WARNING(why))
		runway_roll = 0
		return FALSE
	var/up = takeoff_level()
	if (!up)
		if (!no_airspace_warned)
			no_airspace_warned = TRUE
			pilot_message(SPAN_WARNING("There is no open sky above this place to fly into."))
		return FALSE
	var/hit = up == flight_z() ? null : clear_at_level(up)
	if (hit)
		pilot_message(SPAN_WARNING("Something above blocks the climb: [hit]."))
		runway_roll = 0
		return FALSE
	if (!aircraft_move_to_level(up))
		return FALSE
	runway_roll = 0
	set_flight_state(AIRCRAFT_LOW)
	visible_message(SPAN_NOTICE("\The [src] lifts off the ground and climbs into the air."))
	if (engine && engine.on)
		pilot_message(SPAN_NOTICE("The tank holds about [vehicle_figure_time(flight_endurance())] of flight, some [fuel_gauge_distance(flight_range_tiles())] at this height. Use Check Fuel at your seat for the gauge."))
	if (tow_out)
		lift_towed_glider()
	return TRUE

// What the pilot still has to do before the wheels leave the ground. Takeoff
// itself is automatic (after_aircraft_move): on a runway always, on open ground
// once Climb has lined the plane up for it.
/// Returns a hint telling the pilot what is still needed to take off.
/obj/structure/vehicleparts/axis/aircraft/proc/takeoff_hint()
	if (!engine || !engine.on)
		return "Start the engine first: use the control column."
	if (!on_runway() && !takeoff_armed)
		return "On the ground the plane only taxis. Press Climb to line up for a takeoff from open ground, or taxi onto a runway."
	if (currentspeed < speeds || reverse)
		return "Throttle up to full (gear [speeds]) and roll forward in a straight line: the plane takes off by itself after [takeoff_distance(TRUE)] tiles of runway or [takeoff_distance(FALSE)] tiles of open ground."
	return "Keep rolling: the plane takes off by itself after [max(1, takeoff_distance() - runway_roll)] more tile\s of [on_runway() ? "runway" : "open ground"]."

// Climb on the ground: line up for a takeoff, which off a runway is the only
// way a roll lifts the plane. Taxiing never takes off from open ground by itself.
/// Arms the takeoff roll for user when the engine runs and the landing gear works. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/proc/arm_takeoff(mob/user)
	if (!engine || !engine.on || landing_gear_broken())
		to_chat(user, SPAN_WARNING(landing_gear_broken() ? "The landing gear is broken. Weld any part of the airframe to fix it." : takeoff_hint()))
		return FALSE
	var/why = flight_part_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	if (!takeoff_armed)
		takeoff_armed = TRUE
		runway_roll = 0
	to_chat(user, SPAN_NOTICE("You line up for takeoff. [takeoff_hint()]"))
	return TRUE

/// Climbs the aircraft for user, arming takeoff on the ground or raising target altitude in the air.
/obj/structure/vehicleparts/axis/aircraft/proc/climb(mob/user)
	switch (flight_state)
		if (AIRCRAFT_GROUND)
			return arm_takeoff(user)
	if (gliding)
		to_chat(user, SPAN_WARNING("Without power she only sinks. Use the control column to trade height for speed."))
		return FALSE
	// Worn wings lower the ceiling (aircraft_maintenance.dm).
	var/ceiling = aircraft_ceiling()
	if (target_altitude >= ceiling)
		to_chat(user, SPAN_WARNING(ceiling < AIRCRAFT_MAX_ALTITUDE ? "The worn wings won't carry her any higher." : "You are already climbing as high as the aircraft goes."))
		return FALSE
	target_altitude = min(ceiling, max(target_altitude, altitude) + AIRCRAFT_CLIMB_STEP)
	to_chat(user, SPAN_NOTICE("You pull back and climb toward height [target_altitude][target_altitude > AIRCRAFT_SURFACE_CEILING ? ", above the hilltops and rooftops" : ""]."))
	return TRUE

/// Descends the aircraft for user toward landing. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/proc/descend(mob/user)
	if (flight_state == AIRCRAFT_GROUND)
		to_chat(user, SPAN_WARNING("You are already on the ground."))
		return FALSE
	var/ground = ground_level()
	if (flight_state == AIRCRAFT_CRUISE || altitude - ground > AIRCRAFT_LANDING_CLEARANCE)
		var/new_target = max(ground + 1, min(target_altitude, altitude) - AIRCRAFT_CLIMB_STEP)
		if (flight_state == AIRCRAFT_CRUISE && (new_target <= AIRCRAFT_SURFACE_CEILING || ground >= AIRCRAFT_SURFACE_CEILING))
			var/hit = low_flight_blocked()
			if (hit)
				to_chat(user, SPAN_WARNING("You can't descend here, [hit] is right below you."))
				return FALSE
		target_altitude = new_target
		to_chat(user, SPAN_NOTICE("You ease the nose down toward height [target_altitude][target_altitude <= ground + 1 ? ", just above the ground" : ""]."))
		return TRUE
	var/down = landing_level()
	if (!down)
		to_chat(user, SPAN_WARNING("There is no ground below to land on."))
		return FALSE
	var/runway = runway_share(down) >= AIRCRAFT_LANDING_RUNWAY_SHARE
	var/hit = clear_at_level(down)
	var/rough = !runway && !hit && rough_ground_below(down)
	var/field = rough && smooth_field_below(down)
	if (rough && !field && currentspeed <= landing_gear)
		var/was_ils_coupled = ils_coupled
		. = rough_landing(down)
		if (.)
			fog_landing_check(down, FALSE, was_ils_coupled)
		return .
	if (rough && !field)
		to_chat(user, SPAN_WARNING("Too fast to land: slow to gear [landing_gear] or lower first."))
		return FALSE
	if ((runway || field) && !hit && currentspeed <= landing_gear)
		var/was_ils_coupled = ils_coupled
		if (!aircraft_move_to_level(down))
			return FALSE
		set_flight_state(AIRCRAFT_GROUND)
		// Each landing wears the gear (aircraft_maintenance.dm).
		landing_gear_touchdown(runway)
		fog_landing_check(down, runway, was_ils_coupled)
		currentspeed = min(currentspeed, 1)
		// Roll out at first gear's pace, ready to taxi.
		vehicle_m_delay = get_speed()
		visible_message(SPAN_NOTICE(runway ? "\The [src] touches down on the runway." : "\The [src] touches down smoothly on the level ground."))
		accolade_meet_mob(driver || user, "aviator")
		if (on_arresting_wires())
			currentspeed = 0
			moving = FALSE
			visible_message(SPAN_NOTICE("\The [src]'s tailhook catches the arresting wire and it jerks to a halt."))
		return TRUE
	if ((runway || field) && !hit)
		to_chat(user, SPAN_WARNING("Too fast to land: slow to gear [landing_gear] or lower first."))
		return FALSE
	if (force_landing_until && world.time <= force_landing_until)
		force_landing_until = 0
		crash_land(runway ? "a hard landing" : "a crash landing")
		return TRUE
	force_landing_until = world.time + AIRCRAFT_FORCE_LANDING_WINDOW
	to_chat(user, SPAN_DANGER("[hit ? "[hit] is in the way below" : "There is no runway or dry, level open ground below"]. Descend again within five seconds to force a crash landing."))
	return FALSE

// Down to the level below, broken and stopped. The aircraft comes down on the
// nearest clear ground; with nothing clear nearby it breaks up (wreck()).
/// Brings the aircraft down in a crash landing for the given reason. Returns FALSE if not airborne.
/obj/structure/vehicleparts/axis/aircraft/proc/crash_land(reason = "a crash")
	if (!airborne())
		return FALSE
	var/down = landing_level()
	var/list/offset = down ? clear_footprint_offset(down) : null
	if (down && !offset)
		return wreck(reason)
	if (down)
		aircraft_move_to_level(down, offset[1], offset[2])
	set_flight_state(AIRCRAFT_GROUND)
	moving = FALSE
	currentspeed = 0
	if (engine)
		engine.on = FALSE
		engine.update_icon()
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		W.broken = TRUE
		W.update_icon()
	for (var/mob/living/M in crew())
		M.adjustBruteLoss(rand(10, 25))
		to_chat(M, SPAN_DANGER("\The [src] comes down in [reason]!"))
	visible_message(SPAN_DANGER("\The [src] comes down in [reason]!"))
	playsound(get_turf(src), 'sound/effects/bang.ogg', 70, TRUE)
	return TRUE

// No clear ground within reach: the airframe breaks up over whatever is
// below. The crew and cargo fall to the ground, hurt; the frames become
// debris on the clear tiles under the footprint, and the rest is lost. Over
// a building it comes down on the roof (aircraft_impact.dm); onto_buildings
// is FALSE when the plane already spent its blow flying into one.
/// Wrecks the aircraft for the given reason, optionally onto buildings below.
/obj/structure/vehicleparts/axis/aircraft/proc/wreck(reason = "a crash", onto_buildings = TRUE)
	var/down = landing_level()
	if (onto_buildings)
		wreck_onto_buildings(down)
	add_transporting(FALSE)
	var/list/F = frames()
	var/turf/here = get_turf(src)
	visible_message(SPAN_DANGER("\The [src] breaks up in [reason]!"))
	if (here)
		playsound(here, 'sound/effects/bang.ogg', 90, TRUE)
	for (var/atom/movable/M in transporting)
		if (QDELETED(M) || (M in components))
			continue
		var/turf/T = down ? locate(M.x, M.y, down) : null
		if (T && !T.density)
			M.forceMove(T)
		if (isliving(M))
			var/mob/living/L = M
			L.adjustBruteLoss(rand(30, 60))
			L.Weaken(5)
			to_chat(L, SPAN_DANGER("\The [src] breaks up in [reason] and you fall!"))
	for (var/obj/structure/vehicleparts/frame/FR in F)
		var/turf/T = down ? locate(FR.x, FR.y, down) : null
		if (T && !T.density && !wreck_tile_taken(T))
			new /obj/structure/barricade/debris(T)
	set_flight_state(AIRCRAFT_GROUND)
	moving = FALSE
	currentspeed = 0
	for (var/atom/movable/C in components.Copy())
		if (C != src)
			qdel(C)
	qdel(src)
	return TRUE

/// Returns TRUE when a structure other than this aircraft's own parts stands on T.
/obj/structure/vehicleparts/axis/aircraft/proc/wreck_tile_taken(turf/T)
	for (var/obj/structure/S in T) // any storey: a wreck takes the whole tile
		if (S == src || (S in components))
			continue
		return TRUE
	return FALSE

// While airborne: no lift for a few seconds means a stall and a crash. One
// addtimer step per second; flight fuel burns here too.
/// Starts the once per second flight watch timer if it is not already running.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_watch()
	if (flight_watching)
		return
	flight_watching = TRUE
	addtimer(CALLBACK(src, PROC_REF(flight_watch_tick)), 1 SECOND)

/// Runs one second of in-flight upkeep and reschedules while airborne.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_watch_tick()
	if (QDELETED(src) || !airborne())
		flight_watching = FALSE
		return
	// Packed for a flight to another land, or waiting for her pilot to come
	// aboard after one (aircraft_crossing.dm): she holds steady.
	if (air_crossing_hold > world.time || air_crossing_asking || air_departure_hold?.active())
		addtimer(CALLBACK(src, PROC_REF(flight_watch_tick)), 1 SECOND)
		return
	burn_flight_fuel()
	low_fuel_watch()
	weather_flight_tick()
	// A glider on a tow line keeps its tug's height (aircraft_glider.dm).
	towed_flight_tick()
	if (QDELETED(src) || !airborne())
		flight_watching = FALSE
		return
	note_field_work(driver, "flight")
	// A coupled ILS approach holds the centreline (aircraft_ils.dm).
	ils_watch_tick()
	if (QDELETED(src) || !airborne())
		flight_watching = FALSE
		return
	if (losing_lift())
		stall_seconds++
		if (stall_seconds == 1)
			pilot_message(SPAN_DANGER("The aircraft is losing lift! Throttle up!"))
		if (stall_seconds >= AIRCRAFT_STALL_SECONDS && !stall_drop())
			flight_watching = FALSE
			crash_land("a stall")
			return
		if (!airborne())
			flight_watching = FALSE
			return
	else
		stall_seconds = 0
	addtimer(CALLBACK(src, PROC_REF(flight_watch_tick)), 1 SECOND)

// Staying in the air costs more than rolling: a second of flight burns an
// extra share of the engine's full-load consumption from its tank.
/// Burns flight fuel from the engine tank and returns the amount burned.
/obj/structure/vehicleparts/axis/aircraft/proc/burn_flight_fuel()
	if (!engine || !engine.on || !engine.fueltank || !engine.fueltank.reagents)
		return 0
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	// The blades wear while they turn in flight (aircraft_maintenance.dm).
	wear_blades_second()
	// A castor-oiled engine sprays an open cockpit (castor_oil.dm).
	castor_spray_tick()
	var/amount = flight_burn_per_second()
	for (var/F in E.fuels)
		if (E.fueltank.reagents.has_reagent(F, amount))
			E.fueltank.reagents.remove_reagent(F, amount)
			return amount
	return 0

// The extra fuel a second of flight burns now, on top of the engine's own running.
/// Returns the extra fuel a second of flight burns at the current height and load.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_burn_per_second()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E))
		return 0
	// A heavier load burns more to stay up (aircraft_load.dm), and a faster
	// plane covers more tiles a second.
	return aircraft_flight_burn(flight_fuel_efficiency(E), flight_state == AIRCRAFT_CRUISE, flight_fuel_node_scale(driver), load_scale(), aircraft_step_delay())

// The sums of flight fuel on plain figures, so a plane that is only drawn
// (craft/vehicle_figures.dm) is reckoned exactly as one in the air.
// efficiency is the engine's full-load burn as flight reckons it.
/// Returns the fuel a tile of flight burns for an engine of that thrift, in low flight or at cruise.
/proc/aircraft_flight_tile_fuel(efficiency, cruise = FALSE, node_scale = 1, load = 1)
	return max(0, efficiency) * AIRCRAFT_TILE_FUEL * (cruise ? AIRCRAFT_FLIGHT_BURN_CRUISE : AIRCRAFT_FLIGHT_BURN_LOW) * node_scale * load

// Flight burns by the tile, so a second of it costs the tiles a second that
// the pace interval (tenths of a second a tile) makes.
/// Returns the extra fuel a second of flight burns for an engine of that thrift at that pace, in low flight or at cruise.
/proc/aircraft_flight_burn(efficiency, cruise = FALSE, node_scale = 1, load = 1, interval = 10)
	// 0.4 is one server tick (AIRCRAFT_TICK in aircraft_load.dm, compiled after).
	return aircraft_flight_tile_fuel(efficiency, cruise, node_scale, load) * 10 / max(0.4, interval)

/// Returns the fuel a second of the engine's own running burns at that share of its full power.
/proc/aircraft_running_burn(efficiency, share = ENGINE_IDLE_POWER_SHARE)
	return engine_fuel_per_second(efficiency, share)

/// Returns the whole seconds of flight that much fuel lasts at that burn a second.
/proc/aircraft_endurance_seconds(fuel, per_second)
	if (per_second <= 0)
		return fuel > 0 ? AIRCRAFT_LOW_FUEL_SECONDS * 100 : 0
	return round(fuel / per_second)

// The engine's thrift as flight burn reckons it. Hand-built airframes
// override it (aircraft_assembly.dm).
/// Returns the fuel efficiency that flight burn is reckoned from for engine E.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_fuel_efficiency(obj/structure/engine/internal/E)
	return istype(E) ? E.fuelefficiency : 0

// Seconds the tank keeps her in the air at the current height, load and
// throttle: flight burn plus the engine's own running (internal_combustion.dm).
/// Returns about how many seconds of flight the fuel in the tank lasts, or 0 with none.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_endurance()
	var/obj/structure/engine/internal/E = engine
	if (!istype(E) || !E.fueltank || !E.fueltank.reagents)
		return 0
	var/best = 0
	for (var/F in E.fuels)
		best = max(best, E.fueltank.reagents.get_reagent_amount(F))
	var/running = E.maxpower > 0 ? aircraft_running_burn(E.fuelefficiency, E.currentpower / E.maxpower) : 0
	return aircraft_endurance_seconds(best, flight_burn_per_second() + running)

// Once a flight, a warning while there is still time to land.
/// Warns the pilot once a flight when the fuel left lasts under AIRCRAFT_LOW_FUEL_SECONDS.
/obj/structure/vehicleparts/axis/aircraft/proc/low_fuel_watch()
	if (low_fuel_warned || !engine || !engine.on)
		return
	var/left = flight_endurance()
	if (left > AIRCRAFT_LOW_FUEL_SECONDS)
		return
	low_fuel_warned = TRUE
	pilot_message(SPAN_DANGER("Fuel is running low: about [left] second\s of flight left. Land soon or the engine will stall."))

/obj/structure/vehicleparts/axis/aircraft/do_vehicle_check()
	if (!airborne())
		if (deck_edge_ahead())
			pilot_message(SPAN_WARNING("The deck ends here: the crash barrier stops the plane."))
			moving = FALSE
			currentspeed = 0
			stopmovementloop()
			return FALSE
		return ..()
	if (air_crossing_asking || air_departure_hold?.active() || !flight_power() || currentspeed < stall_gear)
		return FALSE
	var/m_dir = reverse ? OPPOSITE_DIR(dir) : dir
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_step(F.loc, m_dir)
		// The black ring wall of a bounded flight level is an edge too, at both heights.
		if (!T || istype(T, /turf/wall/indestructable/black))
			// Over a linked edge she flies on to the land her heading meets (aircraft_edge.dm).
			if (!edge_blocked && air_edge_travel_on())
				if (!air_edge_fly_on(m_dir))
					edge_blocked = TRUE
				return FALSE
			if (!edge_blocked)
				pilot_message(SPAN_WARNING("You are at the edge of the world. Turn back or you will stall."))
			edge_blocked = TRUE
			return FALSE
		// On the surface level the ground's height is what it can fly into (below).
		if (flight_state == AIRCRAFT_CRUISE || aloft_on_surface())
			continue
		var/hit = obstacle_at(T)
		if (hit)
			// Into a building: the plane hits it and breaks up there.
			if (aircraft_building_at(T))
				building_crash(m_dir, flight_z(), "a collision with [hit]")
			else
				crash_land("a collision with [hit]")
			return FALSE
	// In low flight the hills, trees and walls below reach up to the aircraft.
	if (flight_state == AIRCRAFT_LOW)
		var/turf/G = ground_collision_ahead(m_dir, next_altitude())
		if (G)
			if (aircraft_building_at(G))
				building_crash(m_dir, G.z, "a collision with [aircraft_ground_obstacle_name(G)]")
			else
				crash_land("a collision with [aircraft_ground_obstacle_name(G)]")
			return FALSE
	edge_blocked = FALSE
	return TRUE

// The parent loop stops on a broken wheel; in the air the gear is tucked away,
// and a blocked step (the map edge) holds course instead of stopping dead.
/obj/structure/vehicleparts/axis/aircraft/movementloop()
	// With someone near she taxis and flies by pixels (craft/vehicle_offset_air.dm).
	if (aircraft_offset_movementloop())
		return
	if (!moving || movement_processes)
		return
	get_weight()
	movement_processes++
	var/airborne_now = airborne()
	if (do_vehicle_check() && currentspeed > 0)
		if (!airborne_now)
			for (var/obj/structure/vehicleparts/movement/W in wheels)
				if (W.broken)
					pilot_message(SPAN_WARNING("The landing gear is broken. Weld any part of the airframe to fix it."))
					moving = FALSE
					movement_processes--
					stopmovementloop()
					return
				W.update_icon()
		do_move()
		after_aircraft_move()
	else if (!airborne() || !moving)
		currentspeed = airborne() ? currentspeed : 0
		moving = FALSE
		movement_processes--
		if (!airborne())
			// Coming to a stop on the ground stands down a lined-up takeoff.
			takeoff_armed = FALSE
			stopmovementloop()
		return
	// Ground, low flight and cruise each keep their own pace (aircraft_load.dm).
	addtimer(CALLBACK(src, PROC_REF(next_aircraft_move)), aircraft_step_delay())

/// Queues the aircraft's next movement step.
/obj/structure/vehicleparts/axis/aircraft/proc/next_aircraft_move()
	movement_processes--
	movementloop()

/// Runs the upkeep that follows each move, such as approach and altitude updates.
/obj/structure/vehicleparts/axis/aircraft/proc/after_aircraft_move()
	if (airborne())
		// A coupled ILS approach sets the height for this tile (aircraft_ils.dm).
		ils_after_move()
		update_altitude()
		if (airborne())
			update_flight_visuals()
			aloft_redraw()
			bomb_train_step() // aircraft_bombs.dm
			jump_step() // aircraft_troops.dm
			update_bomb_sight()
		return
	if (currentspeed >= speeds && !reverse)
		runway_roll++
		if (runway_roll >= takeoff_distance())
			if (takeoff_armed || on_runway())
				try_takeoff(TRUE)
			else if (!field_hint_given)
				field_hint_given = TRUE
				pilot_message(SPAN_NOTICE("The plane is only taxiing. Press Climb to line up for a takeoff from open ground."))
	else
		runway_roll = 0
		field_hint_given = FALSE

// takeoff_distance() is in aircraft_load.dm: the load scales the roll.

// Any frame standing on arresting wires catches the hook.
/// Returns TRUE when any frame is over arresting wires.
/obj/structure/vehicleparts/axis/aircraft/proc/on_arresting_wires()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		if (T && T.arrests_aircraft())
			return TRUE
	return FALSE

// On a deck, the step that would take a frame off it is stopped by the
// crash barrier at the deck's edge rather than rolled into the sea.
/// Returns TRUE when a carrier deck edge lies ahead of the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/deck_edge_ahead()
	var/m_dir = reverse ? OPPOSITE_DIR(dir) : dir
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/here = get_turf(F)
		if (!here || !here.aircraft_deck())
			continue
		var/turf/next = get_step(here, m_dir)
		if (!next || !next.aircraft_deck())
			return TRUE
	return FALSE

/// Returns TRUE when the runway at target_z has enough light for visual approach in fog.
/obj/structure/vehicleparts/axis/aircraft/proc/runway_lit(target_z)
	if (runway_share(target_z) < AIRCRAFT_LANDING_RUNWAY_SHARE)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in frames())
		var/turf/T = locate(FR.x, FR.y, target_z)
		if (aircraft_runway_at(T) && T.get_lumcount() >= 0.35)
			return TRUE
	return FALSE

/// Warns the pilot and applies modest landing gear strain on a non-ILS visual landing outside lit runways in thick fog.
/obj/structure/vehicleparts/axis/aircraft/proc/fog_landing_check(target_z, runway = null, was_ils_coupled = FALSE)
	if (ils_coupled || was_ils_coupled)
		return FALSE
	if (isnull(runway))
		runway = runway_share(target_z) >= AIRCRAFT_LANDING_RUNWAY_SHARE
	if (runway && runway_lit(target_z))
		return FALSE
	var/turf/T = footprint_centre()
	if (T && target_z && T.z != target_z)
		T = locate(T.x, T.y, target_z)
	if (!T || weather_fog_level(T) != "fog")
		return FALSE
	pilot_message(SPAN_WARNING("Thick fog hides the ground! Touching down blind strains the landing gear."))
	if (wear_landing_gear(1.5))
		pilot_message(SPAN_WARNING("The landing gear buckles on touchdown. Weld the airframe to repair it."))
	return TRUE

/// Returns TRUE when the airframe is metal rather than wood-and-cloth.
/obj/structure/vehicleparts/axis/aircraft/proc/is_metal_airframe()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		if (F.hull_material != "wood")
			return TRUE
	return FALSE

/// Applies airborne lightning strike impact to a metal airframe.
/obj/structure/vehicleparts/axis/aircraft/proc/lightning_strike_impact()
	if (QDELETED(src) || !airborne())
		return FALSE
	var/turf/T = footprint_centre() || get_turf(src)
	visible_message(SPAN_DANGER("Lightning strikes \the [src] with a blinding flash!"))
	pilot_message(SPAN_DANGER("Lightning strikes the airframe!"))
	if (T)
		playsound(T, 'sound/effects/bang.ogg', 70, TRUE)
	var/list/groups = airframe_groups()
	damage_section(groups.len ? pick(groups) : "fuselage", rand(10, 20))
	if (ils_coupled)
		ils_disconnect("The lightning strike scrambles the autopilot!")
	if (engine && engine.on && prob(25))
		engine.on = FALSE
		engine.update_icon()
		pilot_message(SPAN_DANGER("The electrical surge cuts \the [engine]! Restart it!"))
	for (var/mob/living/M in crew())
		if (M.stat != DEAD)
			M.apply_damage(rand(3, 8), BURN)
			to_chat(M, SPAN_DANGER("Static from the lightning strike jolts through the airframe!"))
	if (airframe_damage >= 150) // matches AIRCRAFT_HULL_FAILURE in aircraft_damage.dm
		crash_land("a lightning strike")
	return TRUE

#undef AIRCRAFT_LOW_FUEL_SECONDS
#undef AIRCRAFT_FLIGHT_BURN_CRUISE
#undef AIRCRAFT_FLIGHT_BURN_LOW
#undef AIRCRAFT_CRASH_SEARCH
#undef AIRCRAFT_LANDING_RUNWAY_SHARE
#undef AIRCRAFT_FORCE_LANDING_WINDOW
#undef AIRCRAFT_STALL_SECONDS
