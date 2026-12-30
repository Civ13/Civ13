// ============================================================
// Aerodynamics: lift, drag, flaps, gliding and wind
// ------------------------------------------------------------
// How a plane flies comes from the shape it was built in:
//
// - Lift. Every wing section carries AIRCRAFT_LIFT_PER_SECTION of weight in
//   normal flight, and so does each fuselage section between the wings. The
//   weight aboard against that is her wing loading: past AIRCRAFT_LOADING_FAST
//   she needs one gear more to stay up and a longer roll, under
//   AIRCRAFT_LOADING_SLOW one less.
// - Drag. Fuselage, wings, wheels, flaps and what hangs outside hold her back.
//   Her engines' power against it sets her pace in the air. A bomb bay hides
//   its load; bombs under the wings drag.
// - Flaps. Fitted from a kit, they lower the stall gear by one, shorten the
//   takeoff roll and let her land a gear faster, but hold her out of the top
//   gears.
// - Gliding. A plane whose engines stop does not drop: she flies on, sinking a
//   level every few tiles (aero_glide_ratio()), and lands or crashes where she
//   comes down. The nose can be put down to trade height for speed.
// - Stalling. Too slow for too long, she drops her nose and falls
//   AIRCRAFT_STALL_DROP levels, which gives her speed back. Too low for that,
//   she crashes.
// - Engines. When the engine the pilot started stops, another with fuel takes
//   over, so a plane with several flies on with those that still run.
// - Wind. A headwind shortens the takeoff roll and a tailwind lengthens it.
//
// The figures are set so that the hangar's planes with a normal load fly as
// their model says. Gliders (aircraft_glider.dm) keep their own glide, and
// helicopters autorotate instead (helicopter.dm). The same procs on plain
// numbers reckon a plane that is only drawn (craft/vehicle_figures.dm).
// Nothing here runs by itself: the figures are taken when she is weighed.
// ============================================================

#define AIRCRAFT_LIFT_PER_SECTION 240   // weight a wing section carries in normal flight
#define AIRCRAFT_LOADING_FAST 1.8       // wing loading past which she needs a gear more to stay up
#define AIRCRAFT_LOADING_SLOW 0.7       // and under which a gear less will do
#define AIRCRAFT_LOADING_ROLL 1.65       // wing loading past which the takeoff roll grows
#define AIRCRAFT_DRAG_SECTION 0.5       // drag of a section of fuselage, wing or tail
#define AIRCRAFT_DRAG_WING 1            // more for each section that lifts
#define AIRCRAFT_DRAG_GEAR 2            // the wheels
#define AIRCRAFT_DRAG_FLAPS 3
#define AIRCRAFT_DRAG_STORE 0.25        // each place of stores under the wings
#define AIRCRAFT_THRUST_NORMAL 70       // power for each part of drag that gives the listed pace
#define AIRCRAFT_FLAPS_GEAR 3           // fastest gear the flaps stand
#define AIRCRAFT_FLAPS_ROLL 0.75        // share of the takeoff roll with the flaps down
#define AIRCRAFT_GLIDE_SCALE 8          // tiles a level for each part of wing against drag
#define AIRCRAFT_GLIDE_MAX 4
#define AIRCRAFT_STALL_DROP 4
#define AIRCRAFT_STALL_ROOM 5           // levels above the ground a stall is recovered from
#define AIRCRAFT_WIND_ROLL 0.03         // share of the roll for each metre a second of head or tail wind
#define AIRCRAFT_HEAVY_ICING_LEVEL 4    // icing_level at or above which wing rime ice raises stall gear

/obj/structure/vehicleparts/axis/aircraft
	// Flaps down.
	var/flaps_down = FALSE
	// Flying without power: she sinks as she goes.
	var/tmp/gliding = FALSE
	var/tmp/glide_steps = 0
	// Taken when she is weighed (aero_weigh()).
	var/tmp/wing_loading = 1
	var/tmp/aero_drag = 0
	var/tmp/crosswind_accum = 0
	var/tmp/icing_level = 0
	var/tmp/icing_warned_band = 0
	var/tmp/last_turbulence_at = 0
	var/tmp/last_crosswind_warn_at = 0

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return (key in list("gliding", "glide_steps", "wing_loading", "aero_drag", "crosswind_accum", "icing_level", "icing_warned_band", "last_turbulence_at", "last_crosswind_warn_at")) || ..(key)

// ---- What each section does ----

/obj/structure/vehicleparts/frame/car/aircraft
	// How much wing this section is: 1 for the small planes' narrow wing.
	var/lifts = 0
	// FALSE for the open air between the parts of the plane.
	var/solid = TRUE

/obj/structure/vehicleparts/frame/car/aircraft/wing
	lifts = 1

/obj/structure/vehicleparts/frame/car/aircraft/twin_nacelle
	lifts = 1

/obj/structure/vehicleparts/frame/car/aircraft/twin_open
	solid = FALSE

// The same count for a plane that is only drawn, from the sections its size
// is built of (aircraft_section_type()).
/// Returns list(wing area, solid sections) of an airframe of that size.
/proc/aircraft_airframe_sections(span, length)
	. = list(0, 0)
	for (var/row in 1 to length)
		var/wing = 0
		var/chord = 0
		var/hull = 0
		for (var/col in 1 to span)
			var/obj/structure/vehicleparts/frame/car/aircraft/F = aircraft_section_type(row, length, col, span, row == 2 && col == round((span + 1) / 2))
			if (!F || !initial(F.solid))
				continue
			.[2]++
			if (initial(F.lifts))
				wing += initial(F.lifts)
				chord = max(chord, initial(F.lifts))
			else
				hull++
		if (wing)
			.[1] += wing + hull * chord

// ---- The sums, on plain figures ----

/// Returns the wing loading of a plane of that weight on that many lifting sections; 1 is normal.
/proc/aircraft_wing_loading(weight, sections)
	return sections > 0 ? weight / (sections * AIRCRAFT_LIFT_PER_SECTION) : 1

/// Returns how many gears that wing loading adds to the slowest she can fly.
/proc/aircraft_stall_shift(loading)
	if (loading > AIRCRAFT_LOADING_FAST)
		return 1
	return loading < AIRCRAFT_LOADING_SLOW ? -1 : 0

/// Returns how much longer that wing loading makes the takeoff roll.
/proc/aircraft_loading_roll(loading)
	return max(1, loading / AIRCRAFT_LOADING_ROLL)

/// Returns the drag of a plane of that many solid and lifting sections with that many places of stores outside.
/proc/aircraft_drag(solid, lifting, stores = 0, flaps = FALSE)
	return solid * AIRCRAFT_DRAG_SECTION + lifting * AIRCRAFT_DRAG_WING + AIRCRAFT_DRAG_GEAR + stores * AIRCRAFT_DRAG_STORE + (flaps ? AIRCRAFT_DRAG_FLAPS : 0)

// Pace goes with the cube root of power against drag. Near the normal figure
// it is the listed pace: a 3000 cc engine still flies a light plane as listed.
/// Returns how much longer a tile takes with that power against that drag; under 1 is faster.
/proc/aircraft_thrust_pace(power, drag)
	if (power <= 0 || drag <= 0)
		return 1
	var/pace = (AIRCRAFT_THRUST_NORMAL / (power / drag)) ** (1 / 3)
	return (pace > 0.85 && pace < 1.4) ? 1 : clamp(pace, 0.75, 1.5)

/// Returns the tiles a plane glides for each level of height.
/proc/aircraft_glide_tiles(lifting, drag)
	return drag > 0 ? clamp(round(lifting / drag * AIRCRAFT_GLIDE_SCALE, 1), 1, AIRCRAFT_GLIDE_MAX) : 1

// ---- The plane as she is ----

/// Returns TRUE when the aircraft flies on wings with engines, and so follows this file.
/obj/structure/vehicleparts/axis/aircraft/proc/flies_on_wings()
	return TRUE

/obj/structure/vehicleparts/axis/aircraft/helicopter/flies_on_wings()
	return FALSE

/obj/structure/vehicleparts/axis/aircraft/glider/flies_on_wings()
	return FALSE

// A fuselage section between the wings lifts with them.
/// Returns the wing area she flies on, in sections of a small plane's wing.
/obj/structure/vehicleparts/axis/aircraft/proc/lifting_sections()
	. = 0
	var/turf/O = get_turf(src)
	var/list/rows = list()
	var/list/frames = frames()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames)
		if (F.lifts)
			. += F.lifts
			var/row = "[along_of(get_turf(F), O)]"
			rows[row] = max(rows[row], F.lifts)
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames)
		if (!F.lifts && F.solid)
			. += rows["[along_of(get_turf(F), O)]"] || 0

/// Returns the power of the engines that are running, or of all she has while none is.
/obj/structure/vehicleparts/axis/aircraft/proc/running_power()
	var/running = 0
	var/fitted = 0
	for (var/obj/structure/engine/E in wing_engines() + list(engine))
		fitted += E.maxpower
		if (E.on)
			running += E.maxpower
	return running || fitted

/// Takes the aircraft's wing loading and drag from her weight, and sets the gears she stalls and lands at.
/obj/structure/vehicleparts/axis/aircraft/proc/aero_weigh(weight)
	if (!flies_on_wings())
		return
	var/lifting = lifting_sections()
	var/solid = 0
	var/stores = 0
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.solid)
			solid++
		if (F.rack_room() && !F.bomb_bay_kit())
			stores += F.rack_used()
	wing_loading = aircraft_wing_loading(weight, lifting)
	aero_drag = aircraft_drag(solid, lifting, stores, flaps_down)
	aero_gears()

/// Sets the slowest gear she flies at and the fastest she lands at from her wing loading, flaps and wing rime ice.
/obj/structure/vehicleparts/axis/aircraft/proc/aero_gears()
	if (!flies_on_wings())
		return
	var/flaps = flaps_down ? 1 : 0
	var/ice_shift = icing_level >= AIRCRAFT_HEAVY_ICING_LEVEL ? 1 : 0
	stall_gear = clamp(initial(stall_gear) + aircraft_stall_shift(wing_loading) + ice_shift - flaps, 1, speeds)
	landing_gear = max(initial(landing_gear) + flaps, stall_gear)

/// Returns how much longer drag and lost engines make each tile flown.
/obj/structure/vehicleparts/axis/aircraft/proc/aero_pace_factor()
	return flies_on_wings() ? aircraft_thrust_pace(running_power(), aero_drag) : 1

/// Returns how much longer or shorter wing loading, flaps and wind make the takeoff roll.
/obj/structure/vehicleparts/axis/aircraft/proc/aero_roll_factor()
	if (!flies_on_wings())
		return 1
	return aircraft_loading_roll(wing_loading) * (flaps_down ? AIRCRAFT_FLAPS_ROLL : 1) * clamp(1 - headwind() * AIRCRAFT_WIND_ROLL, 0.6, 1.4)

// Positive from ahead, negative from behind, metres a second.
/// Returns the wind along her heading: positive against her, negative behind her.
/obj/structure/vehicleparts/axis/aircraft/proc/headwind()
	var/turf/T = get_turf(src)
	var/wind = T ? weather_wind_ms_at(T) : 0
	if (wind < 1)
		return 0
	var/from = weather_wind_dir_at(T)
	if (from == dir)
		return wind
	if (from == OPPOSITE_DIR(dir))
		return -wind
	if (from & dir)
		return wind * 0.7
	return (from & OPPOSITE_DIR(dir)) ? -wind * 0.7 : 0

/// Returns the reference airspeed in m/s used for wind groundspeed scaling.
/obj/structure/vehicleparts/axis/aircraft/proc/airspeed_ref_ms()
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft/jet_fighter))
		return 80
	return 40

/// Returns the minimum tailwind step-delay multiplier for this aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/wind_ground_min()
	return AIRCRAFT_WIND_GROUND_MIN

/// Returns the maximum headwind step-delay multiplier for this aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/wind_ground_max()
	return AIRCRAFT_WIND_GROUND_MAX

/// Returns the crosswind speed threshold in m/s that causes lateral drift.
/obj/structure/vehicleparts/axis/aircraft/proc/crosswind_threshold_ms()
	return AIRCRAFT_CROSSWIND_DRIFT_MS

/// Returns the inflight wind groundspeed multiplier along flight_dir.
/obj/structure/vehicleparts/axis/aircraft/proc/inflight_wind_factor(flight_dir)
	if (!airborne())
		return 1
	return vehicle_wind_groundspeed_factor(flight_dir, get_turf(src), airspeed_ref_ms(), wind_ground_min(), wind_ground_max())

/// Returns the step-delay multiplier caused by airframe icing.
/obj/structure/vehicleparts/axis/aircraft/proc/icing_pace_factor()
	return 1 + clamp(icing_level, 0, 100) * 0.0025

/// Returns TRUE when crosswind drift can push this aircraft sideways.
/obj/structure/vehicleparts/axis/aircraft/proc/can_crosswind_drift()
	if (!airborne() || QDELETED(src) || transforming_vehicle || ils_coupled)
		return FALSE
	if (air_crossing_hold > world.time || air_crossing_asking || air_departure_hold?.active())
		return FALSE
	return TRUE

/// Accumulates crosswind drift while airborne and applies a validated 1-tile leeward shift when due.
/obj/structure/vehicleparts/axis/aircraft/proc/crosswind_drift_step()
	if (!can_crosswind_drift())
		crosswind_accum = 0
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/flight_dir = reverse ? OPPOSITE_DIR(dir) : dir
	var/drift_dir = vehicle_crosswind_drift_dir(flight_dir, T, crosswind_threshold_ms())
	if (!drift_dir)
		crosswind_accum = max(0, crosswind_accum - 0.25)
		return FALSE
	var/wind_ms = weather_wind_ms_at(T)
	crosswind_accum += clamp(wind_ms / max(1, crosswind_threshold_ms()), 0.5, 2.5) * 0.45
	if (crosswind_accum < 1)
		return FALSE
	crosswind_accum -= 1
	if (!try_crosswind_shift(drift_dir))
		crosswind_accum = 0
		return FALSE
	return TRUE

/// Validates every footprint frame and performs a safe 1-tile leeward crosswind shift in drift_dir.
/obj/structure/vehicleparts/axis/aircraft/proc/try_crosswind_shift(drift_dir)
	if (!drift_dir || transforming_vehicle || !airborne())
		return FALSE
	var/dx = (drift_dir & EAST) ? 1 : ((drift_dir & WEST) ? -1 : 0)
	var/dy = (drift_dir & NORTH) ? 1 : ((drift_dir & SOUTH) ? -1 : 0)
	if (!dx && !dy)
		return FALSE
	var/list/F_list = frames()
	if (!F_list.len)
		return FALSE
	var/surface = aloft_on_surface()
	for (var/obj/structure/vehicleparts/frame/F in F_list)
		var/turf/src_t = get_turf(F)
		if (src_t && src_t.vehicle_transforming && !QDELETED(src_t.vehicle_transforming))
			return FALSE
		var/nx = F.x + dx
		var/ny = F.y + dy
		if (nx < 1 || ny < 1 || nx > world.maxx || ny > world.maxy)
			return FALSE
		var/turf/T = locate(nx, ny, F.z)
		if (!T || istype(T, /turf/wall/indestructable/black))
			return FALSE
		if (T.vehicle_transforming && !QDELETED(T.vehicle_transforming))
			return FALSE
		var/area/A = get_area(T)
		if (map && A && map.caribbean_blocking_area_types.Find(A.type))
			if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
				return FALSE
		if (map && map.check_caribbean_block(driver, T))
			return FALSE
		if (!surface && flight_state != AIRCRAFT_CRUISE && obstacle_at(T))
			return FALSE
	if (flight_state == AIRCRAFT_LOW && ground_collision_ahead(drift_dir, altitude))
		return FALSE
	if (!aircraft_shift(flight_z(), dx, dy))
		return FALSE
	crosswind_sync_offset()
	update_flight_visuals()
	aloft_redraw()
	update_bomb_sight()
	if (world.time >= last_crosswind_warn_at + 12 SECONDS)
		last_crosswind_warn_at = world.time
		pilot_message(SPAN_WARNING("Crosswinds push \the [src] [dir2text(drift_dir)]."))
	return TRUE

/// Returns the surface ground or water turf directly beneath this aircraft (resolving sky z-levels down to ground_z()).
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_ground_turf()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/gz = ground_z()
	if (gz && gz != T.z)
		var/turf/GT = locate(T.x, T.y, gz)
		if (GT)
			return GT
	return T

/// Returns local ambient air temperature in Celsius on turf T (barren-world temperature first, then weather_air_temp_at).
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_ambient_temp_c(turf/T = null)
	if (!T)
		T = aircraft_ground_turf()
	if (!T)
		return null
	var/barren = T.outside_ambient_c()
	if (!isnull(barren))
		return barren
	if (weather_air)
		return weather_air_temp_at(T)
	return null

/// Updates airframe icing and storm turbulence once per second while airborne.
/obj/structure/vehicleparts/axis/aircraft/proc/weather_flight_tick()
	if (!airborne() || QDELETED(src))
		return
	crosswind_drift_step()
	if (!airborne() || QDELETED(src))
		return
	var/turf/T = aircraft_ground_turf()
	if (!T)
		return
	var/was_heavy_ice = icing_level >= AIRCRAFT_HEAVY_ICING_LEVEL
	var/temp = weather_precip_temp(T)
	var/effective_temp = isnum(temp) ? (temp - (flight_state == AIRCRAFT_CRUISE ? 2 : 0)) : null
	var/precip = weather_precip_at(T)
	var/glazed = weather_glazed_at(T)
	if (glazed || precip == "freezing_rain" || (precip != "" && isnum(effective_temp) && effective_temp <= AIRCRAFT_ICING_TEMP))
		icing_level = min(100, icing_level + ((glazed || precip == "freezing_rain") ? 5 : 2))
		if (icing_level >= 75 && icing_warned_band < 3)
			icing_warned_band = 3
			pilot_message(SPAN_DANGER("Heavy ice coats the wings! Descend into warmer air!"))
		else if (icing_level >= 35 && icing_warned_band < 2)
			icing_warned_band = 2
			pilot_message(SPAN_WARNING("Ice is building up on the wings, slowing the aircraft."))
	else if (icing_level > 0)
		if (isnum(effective_temp) && effective_temp > 2)
			icing_level = max(0, icing_level - 6)
			if (icing_level == 0 && icing_warned_band > 0)
				icing_warned_band = 0
				pilot_message(SPAN_NOTICE("The ice on the wings and control surfaces melts clear."))
		else if (precip == "")
			icing_level = max(0, icing_level - 1)
	if ((icing_level >= AIRCRAFT_HEAVY_ICING_LEVEL) != was_heavy_ice)
		aero_gears()
	var/storm = weather_storm_count ? weather_storm_strength(T.x, T.y) : 0
	if (storm >= WEATHER_BAND_LIGHT && world.time >= last_turbulence_at + AIRCRAFT_STORM_TURBULENCE_INTERVAL)
		if (prob(clamp(round(storm * 75), 20, 80)))
			last_turbulence_at = world.time
			if (storm >= WEATHER_BAND_HEAVY && weather_storm_severe)
				pilot_message(SPAN_DANGER("Severe storm turbulence slams \the [src]!"))
				if (prob(35) && altitude > ground_level() + 2)
					altitude = clamp(altitude + pick(-1, 1), ground_level() + 1, aircraft_ceiling())
					update_flight_visuals()
			else
				pilot_message(SPAN_WARNING("Turbulence buffets \the [src] in the storm."))
			for (var/mob/living/M in crew())
				if (M != driver)
					to_chat(M, SPAN_WARNING("\The [src] jolts in the storm."))

/// Returns the tiles she glides for each level of height.
/obj/structure/vehicleparts/axis/aircraft/proc/aero_glide_ratio()
	return aircraft_glide_tiles(lifting_sections(), aero_drag)

// ---- Engines ----

// The engine the pilot started has stopped: another aboard with fuel takes
// its place. One the pilot shut off himself stops them all (sync_wing_engines).
/// Hands the controls to a running engine when the pilot's engine is broken or dry. Returns TRUE when one took over.
/obj/structure/vehicleparts/axis/aircraft/proc/engine_takes_over()
	if (!airborne() || !engine)
		return FALSE
	var/obj/structure/engine/internal/dead = engine
	if (!istype(dead) || (dead.on && !dead.broken && dead.fueltank?.reagents?.total_volume > 0))
		return FALSE
	if (!dead.broken && dead.fueltank?.reagents?.total_volume > 0)
		return FALSE
	for (var/obj/structure/engine/internal/E in wing_engines())
		if (!E.on || E.broken || !(E.fueltank?.reagents?.total_volume > 0))
			continue
		dead.on = FALSE
		dead.update_icon()
		SET_LAZY(engine, E)
		pilot_message(SPAN_DANGER("An engine has stopped. She flies on with what is left."))
		return TRUE
	return FALSE

// She is asked every step: in the air it is said once.
/obj/structure/vehicleparts/axis/aircraft/engine_overload_message(text)
	if (!gliding)
		..()

// Called before each step in the air. Without power a plane glides; a
// helicopter or a glider answers for itself.
/// Returns TRUE when the aircraft can fly on this step, under power or gliding.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_power()
	if (!flies_on_wings())
		return check_engine()
	engine_takes_over()
	set_gliding(!check_engine() || blades_thrust_lost())
	return TRUE

/// Starts or ends gliding without power, telling the pilot.
/obj/structure/vehicleparts/axis/aircraft/proc/set_gliding(on)
	if (gliding == on)
		return
	gliding = on
	glide_steps = 0
	if (on)
		var/ratio = aero_glide_ratio()
		target_altitude = min(target_altitude, altitude)
		pilot_message(SPAN_DANGER("No power! She glides, sinking a level every [ratio] tile\s: about [max(0, clearance()) * ratio] tiles to the ground. Pick a place to land."))
	else if (airborne())
		pilot_message(SPAN_NOTICE("The engine pulls again."))

// A tile flown without power. FALSE when she has come down.
/// Sinks a gliding aircraft for the tile it has flown. Returns FALSE when it reached the ground.
/obj/structure/vehicleparts/axis/aircraft/proc/glide_sink()
	target_altitude = min(target_altitude, altitude)
	glide_steps++
	if (glide_steps >= aero_glide_ratio())
		glide_steps = 0
		target_altitude--
	var/ground = ground_level()
	if (target_altitude > ground)
		return TRUE
	target_altitude = ground + 1
	if (altitude > ground + 1)
		return TRUE
	// Down: a landing if the place and her speed allow it.
	currentspeed = min(currentspeed, landing_gear)
	if (!descend(driver) && airborne())
		crash_land("a crash landing")
	return airborne()

// ---- Stalling ----

// Slow for too long: with room below, the nose drops and she gets her speed
// back for the height she loses.
/// Drops a stalled aircraft out of the stall. Returns FALSE when she is too low, or held at an edge.
/obj/structure/vehicleparts/axis/aircraft/proc/stall_drop()
	if (!flies_on_wings() || edge_blocked || clearance() <= AIRCRAFT_STALL_ROOM)
		return FALSE
	target_altitude = altitude - AIRCRAFT_STALL_DROP
	for (var/i = 1, i <= AIRCRAFT_STALL_DROP && altitude > target_altitude, i++)
		update_altitude()
		if (!airborne())
			return TRUE
	currentspeed = max(currentspeed, min(stall_gear + 1, speeds))
	vehicle_m_delay = get_speed()
	stall_seconds = 0
	if (!moving)
		moving = TRUE
		startmovementloop()
	pilot_message(SPAN_DANGER("She stalls! The nose drops and she falls to height [altitude] before the wings bite again."))
	visible_message(SPAN_WARNING("\The [src] drops its nose and falls!"))
	return TRUE

// ---- Flaps ----

/obj/item/aircraft_flaps
	name = "wing flap kit"
	desc = "Hinged flaps and their cables for a pair of wings. Fit it to any section of a plane. Lowered, the flaps let her fly and land slower and lift off sooner."
	icon = 'icons/obj/aircraft_bombs.dmi'
	icon_state = "flaps"
	w_class = ITEM_SIZE_LARGE
	weight = 8

/// Returns the flap kit fitted to the aircraft, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/flap_kit()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		for (var/obj/item/aircraft_flaps/K in F)
			return K
	return null

/// Lowers or raises the flaps for user. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/set_flaps(down, mob/user)
	if (!flap_kit())
		return "She has no flaps. A wing flap kit fits any section of a plane."
	if (down && airborne() && currentspeed > AIRCRAFT_FLAPS_GEAR)
		return "Too fast for the flaps: slow to gear [AIRCRAFT_FLAPS_GEAR] first."
	flaps_down = !!down
	aircraft_load(TRUE)
	if (user)
		to_chat(user, SPAN_NOTICE(flaps_down ? "Flaps down. She stalls under gear [stall_gear], lands at gear [landing_gear] or lower and goes no faster than gear [AIRCRAFT_FLAPS_GEAR] in the air." : "Flaps up."))
	return null

// With the flaps down she is held out of the top gears in the air. On the
// ground she still rolls at full throttle for takeoff.
/obj/structure/vehicleparts/axis/aircraft/top_gear()
	. = ..()
	if (flaps_down && airborne())
		return max(stall_gear, min(., AIRCRAFT_FLAPS_GEAR))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/flaps_verb()
	set name = "Flaps"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.set_flaps(!A.flaps_down, usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

// ---- The column without power ----

// Starting an engine from the column stops a vehicle's gears; a plane in the
// air keeps the speed she has.
/obj/item/vehicleparts/wheel/modular/aircraft/attack_self(mob/living/human/H)
	var/obj/structure/vehicleparts/axis/aircraft/A = control && control.axis
	if (!istype(A) || !A.airborne() || !A.flies_on_wings() || !A.gliding)
		return ..()
	if (!flown_aircraft(H))
		return
	var/obj/structure/engine/internal/E = A.engine
	if (istype(E) && !E.on && !E.broken && E.fueltank?.reagents?.total_volume > 0)
		var/speed = A.currentspeed
		. = ..()
		A.currentspeed = max(A.currentspeed, speed)
		return
	if (A.currentspeed >= A.top_gear())
		to_chat(H, SPAN_WARNING("She glides no faster than this."))
		return
	if (A.clearance() <= 1)
		to_chat(H, SPAN_WARNING("You are too low to dive for speed."))
		return
	A.currentspeed++
	A.vehicle_m_delay = A.get_speed()
	A.altitude--
	A.target_altitude = min(A.target_altitude, A.altitude)
	to_chat(H, SPAN_NOTICE("You put the nose down and pick up speed for a level of height."))

/obj/item/vehicleparts/wheel/modular/aircraft/secondary_attack_self(mob/living/human/user)
	var/obj/structure/vehicleparts/axis/aircraft/A = control && control.axis
	if (!istype(A) || !A.airborne() || !A.flies_on_wings() || !A.gliding)
		return ..()
	if (!flown_aircraft(user))
		return
	if (A.currentspeed <= A.stall_gear)
		to_chat(user, SPAN_WARNING("Any slower and she stalls."))
		return
	A.currentspeed--
	A.vehicle_m_delay = A.get_speed()
	to_chat(user, SPAN_NOTICE("You ease the nose up and slow down."))

// ---- The FLIGHT page (aircraft_mfd.dm) ----

/// Returns the FLIGHT page's reading of lift, glide, flaps and wind, or null for a helicopter.
/obj/structure/vehicleparts/axis/aircraft/proc/mfd_aero()
	if (istype(src, /obj/structure/vehicleparts/axis/aircraft/helicopter))
		return null
	aircraft_load()
	var/ratio = aero_glide_ratio()
	return list(
		"loading" = round(wing_loading, 0.01),
		"glide" = ratio,
		"reach" = airborne() ? max(0, clearance()) * ratio : null,
		"gliding" = !!gliding,
		"flaps" = flap_kit() ? !!flaps_down : null,
		"wind" = round(headwind()),
		"roll" = airborne() ? null : takeoff_distance())

#undef AIRCRAFT_LIFT_PER_SECTION
#undef AIRCRAFT_LOADING_FAST
#undef AIRCRAFT_LOADING_SLOW
#undef AIRCRAFT_LOADING_ROLL
#undef AIRCRAFT_DRAG_SECTION
#undef AIRCRAFT_DRAG_WING
#undef AIRCRAFT_DRAG_GEAR
#undef AIRCRAFT_DRAG_FLAPS
#undef AIRCRAFT_DRAG_STORE
#undef AIRCRAFT_THRUST_NORMAL
#undef AIRCRAFT_FLAPS_GEAR
#undef AIRCRAFT_FLAPS_ROLL
#undef AIRCRAFT_GLIDE_SCALE
#undef AIRCRAFT_GLIDE_MAX
#undef AIRCRAFT_STALL_DROP
#undef AIRCRAFT_STALL_ROOM
#undef AIRCRAFT_WIND_ROLL
#undef AIRCRAFT_HEAVY_ICING_LEVEL
