// Gliders: aircraft without an engine.
//
// A glider is a hangar-built airframe (aircraft_hangar.dm) with no engine or
// fuel tank. On the ground it cannot move by itself. It gets aloft one of
// three ways:
// - On a tow line (a rope, craft/vehicle_tow.dm) behind a powered plane: when
//   the tug lifts off, the glider lifts with it and follows it through the
//   air at its height until the glider's pilot uses Release Tow Line, or the
//   tug lands.
// - On a tow line behind a ground vehicle, as a winch or car launch: the
//   pilot presses Climb to line up, and once the tug has pulled it
//   takeoff_distance() tiles at speed (gear GLIDER_LAUNCH_GEAR or more), the
//   glider lifts GLIDER_LAUNCH_HEIGHT levels and the line drops away.
// - Pushed off a height: Climb on a hilltop GLIDER_HILL_HEIGHT levels or more
//   up, facing ground that falls away, launches it.
// Free of the tow it glides: it holds its speed, steers like any plane, and
// sinks one level for every glide_ratio tiles it flies. Climb is refused;
// the control column trades a level of height for more speed. Descend,
// landing and crashes are the aircraft's own (aircraft.dm). Reaching the
// ground it touches down if the ground allows a landing, and crashes if not.
//
// Hooks called from aircraft.dm: glider_tow_takeoff_allowed() and
// lift_towed_glider() in try_takeoff(), towed_flight_tick() and
// losing_lift() in flight_watch_tick().

#define GLIDER_LAUNCH_GEAR 3       // A ground tug's gear that launches a glider.
#define GLIDER_LAUNCH_HEIGHT 6     // Levels above the ground a ground launch reaches.
#define GLIDER_HILL_HEIGHT 4       // Terrain height a hill launch needs.
#define GLIDER_HILL_LOOKAHEAD 3    // Tiles ahead that must lie lower for a hill launch.
#define GLIDER_RIDGE_MIN_WIND 4    // Minimum wind speed (m/s) for upslope ridge lift.
#define GLIDER_RIDGE_MAX_CLEARANCE 8
#define GLIDER_THERMAL_MIN_C 18    // Minimum surface temperature (C) for convective thermals over dry land.
#define GLIDER_THERMAL_MAX_CLEARANCE 10

// ---- Hooks on every aircraft ----

// A tug may take off with a glider on its line (and nothing towing it).
/// Returns TRUE when the tow line lets a towed glider take off with its tug.
/obj/structure/vehicleparts/axis/aircraft/proc/glider_tow_takeoff_allowed()
	if (tow_in || !tow_out)
		return FALSE
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = tow_out.towed
	return istype(G) && !QDELETED(G)

// Lifts the glider on this tug's line up to the tug's level as it takes off.
/// Lifts the glider on the tow line into the air with the tug. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/proc/lift_towed_glider()
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = tow_out ? tow_out.towed : null
	if (!istype(G) || G.airborne())
		return FALSE
	var/up = flight_z()
	var/hit = up == G.flight_z() ? null : G.clear_at_level(up)
	if (hit || !G.aircraft_move_to_level(up))
		tow_out.part("The tow line to \the [G] snaps as \the [src] lifts off!")
		return FALSE
	G.set_flight_state(AIRCRAFT_LOW)
	G.altitude = altitude
	G.target_altitude = altitude
	G.currentspeed = G.glide_gear
	G.vehicle_m_delay = G.get_speed()
	G.visible_message(SPAN_NOTICE("\The [G] lifts into the air behind \the [src]."))
	G.pilot_message(SPAN_NOTICE("You are aloft on the tow. Use Release Tow Line on the control column to glide free."))
	return TRUE

// Once a second in flight; a towed glider follows its tug's height.
/// Hook run each flight tick for a towed aircraft. Does nothing by default.
/obj/structure/vehicleparts/axis/aircraft/proc/towed_flight_tick()
	return

// TRUE when nothing holds the aircraft up this second: the stall watch.
/// Returns TRUE when the aircraft is losing lift, for example it is too slow or stopped.
/obj/structure/vehicleparts/axis/aircraft/proc/losing_lift()
	if (!moving || edge_blocked || currentspeed < stall_gear)
		return TRUE
	// A plane without power glides (aircraft_aero.dm).
	return !flight_power()

// ---- The glider ----

/obj/structure/vehicleparts/axis/aircraft/glider
	name = "glider"
	desc = "The controls of an engineless glider. It needs a tow or a launch from a height."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	// Its own gears, not the ladder's car row: it never taxis.
	speed_class = null
	speeds = 3
	speedlist = alist(1=1.6, 2=1.2, 3=0.6)
	stall_gear = 1
	landing_gear = 2
	// A ground launch: tiles pulled at speed before it lifts.
	takeoff_roll = 6
	rough_takeoff_roll = 8
	// The pace it glides at off the tow.
	var/glide_gear = 2
	// Tiles flown for each level of height lost.
	var/glide_ratio = 4
	var/tmp/glide_tiles = 0
	var/tmp/thermal_noticed_at = 0

/obj/structure/vehicleparts/axis/aircraft/glider/persistence_runtime_var(key)
	return (key in list("glide_tiles", "thermal_noticed_at")) || ..(key)

// A troop glider: a pilot and nine soldiers in a long wooden fuselage. It
// is heavier for its wings and comes down sooner.
/obj/structure/vehicleparts/axis/aircraft/glider/troop
	name = "troop glider"
	desc = "The controls of a military troop glider: a pilot and nine soldiers, no engine. It needs a tow to get aloft."
	glide_ratio = 3
	rough_takeoff_roll = 10

// In the air it flies on its speed alone; on the ground it cannot move itself.
/obj/structure/vehicleparts/axis/aircraft/glider/check_engine()
	return airborne()

/obj/structure/vehicleparts/axis/aircraft/glider/is_metal_airframe()
	return FALSE

/obj/structure/vehicleparts/axis/aircraft/glider/airspeed_ref_ms()
	return 22

/obj/structure/vehicleparts/axis/aircraft/glider/wind_ground_min()
	return 0.65

/obj/structure/vehicleparts/axis/aircraft/glider/wind_ground_max()
	return 1.45

/obj/structure/vehicleparts/axis/aircraft/glider/crosswind_threshold_ms()
	return 5

/obj/structure/vehicleparts/axis/aircraft/glider/can_crosswind_drift()
	if (air_tug())
		return FALSE
	return ..()

/obj/structure/vehicleparts/axis/aircraft/glider/aircraft_step_delay()
	var/interval = vehicle_m_delay + 1
	if (!airborne())
		return interval
	var/flight_dir = reverse ? OPPOSITE_DIR(dir) : dir
	return max(0.4, round(interval * inflight_wind_factor(flight_dir) * icing_pace_factor(), 0.4))

/// Computes net vertical lift for an airborne glider: +1 for ridge or strong thermal lift, 0 for zero-sink thermal hold, -1 for normal glide, -2 for storm downdraft.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/glider_atmospheric_lift()
	if (!weather_air)
		return -1
	var/turf/T = aircraft_ground_turf()
	if (!T)
		return -1
	var/sky = weather_at(T)
	// Heavy rain or storm cells produce convective downdrafts that double sink.
	if (sky == WEATHER_EXTREME || (weather_storm_count && weather_storm_strength(T.x, T.y) >= WEATHER_BAND_HEAVY))
		return -2
	var/ground = ground_level()
	var/clear = altitude - ground
	// 1. Ridge lift: wind >= 4 m/s blowing upslope across rising terrain beneath the glider.
	var/wind_ms = weather_wind_ms_at(T)
	var/wind_from = weather_wind_dir_at(T)
	if (wind_ms >= GLIDER_RIDGE_MIN_WIND && wind_from && clear <= GLIDER_RIDGE_MAX_CLEARANCE)
		var/wind_to = OPPOSITE_DIR(wind_from)
		var/turf/upwind = get_step(T, wind_from)
		var/turf/downwind = get_step(T, wind_to)
		var/h_here = terrain_height_at(T)
		var/h_up = upwind ? terrain_height_at(upwind) : h_here
		var/h_down = downwind ? terrain_height_at(downwind) : h_here
		if ((h_here - h_up >= 1) || (h_down - h_here >= 1))
			return wind_ms >= 8 ? 1 : 0
	// 2. Thermal lift: sunny dry land with warm surface air (>= 18 C) generates rising thermals (never over open water).
	if (sky == WEATHER_NONE && clear <= GLIDER_THERMAL_MAX_CLEARANCE && !is_open_water(T))
		var/temp = aircraft_ambient_temp_c(T)
		if (!isnull(temp) && temp >= GLIDER_THERMAL_MIN_C)
			return temp >= 26 ? 1 : 0
	return -1

/// Returns the glider's effective glide ratio, increased by daytime thermal or ridge lift.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/effective_glide_ratio()
	var/ratio = glide_ratio
	var/turf/T = aircraft_ground_turf()
	var/daytime = time_of_day == "Midday" || time_of_day == "Afternoon" || time_of_day == "Morning"
	if (T && daytime && !(weather_storm_count && weather_storm_strength(T.x, T.y) >= WEATHER_BAND_LIGHT))
		if (!is_open_water(T) && weather_heat_at(T))
			ratio = round(glide_ratio * 1.75)
			if (world.time >= thermal_noticed_at + 15 SECONDS)
				thermal_noticed_at = world.time
				pilot_message(SPAN_NOTICE("Rising warm air buoys the wings, stretching your glide."))
		else if (weather_wind_ms_at(T) >= GLIDER_RIDGE_MIN_WIND && ground_level() >= 3)
			ratio += 1
	return max(1, ratio)

/obj/structure/vehicleparts/axis/aircraft/glider/aero_glide_ratio()
	return effective_glide_ratio()

// The tug the glider hangs behind in the air, or null.
/// Returns the airborne aircraft towing this glider, or null.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/air_tug()
	if (!tow_in || !tow_in.tug || QDELETED(tow_in.tug))
		return null
	var/obj/structure/vehicleparts/axis/aircraft/T = tow_in.tug
	return (istype(T) && T.airborne()) ? T : null

/obj/structure/vehicleparts/axis/aircraft/glider/losing_lift()
	if (air_tug())
		return FALSE
	return ..()

/obj/structure/vehicleparts/axis/aircraft/glider/towed_flight_tick()
	if (!tow_in)
		return
	var/obj/structure/vehicleparts/axis/aircraft/T = air_tug()
	if (!T)
		release_tow(null, "The tow line falls slack as the tug comes down.")
		return
	if (flight_state != T.flight_state)
		set_flight_state(T.flight_state)
	altitude = T.altitude
	target_altitude = altitude
	stall_seconds = 0
	update_flight_visuals()

// Lets go of the tow. Aloft, the glider flies on at its gliding pace.
/// Releases the glider from its tow line, telling user. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/release_tow(mob/user, reason = null)
	if (!tow_in)
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] is not on a tow line."))
		return FALSE
	var/datum/vehicle_tow/line = tow_in
	line.part(reason)
	if (!airborne())
		return TRUE
	glide_free()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] releases \the [src]'s tow line."), SPAN_NOTICE("You release the tow line. The glider sinks a level every [glide_ratio] tiles: pick your landing ground."))
	return TRUE

// Starts gliding on its own at its gliding pace from where it is now.
/// Sets the glider to free gliding flight after release.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/glide_free()
	currentspeed = max(currentspeed, glide_gear)
	vehicle_m_delay = get_speed()
	target_altitude = altitude
	glide_tiles = 0
	stall_seconds = 0
	moving = TRUE
	lastmovementloop = 0
	startmovementloop()

// Off the tow it sinks in still air, soars in ridge or thermal lift, and drops
// faster in storm downdrafts. At the ground it touches down, or crashes where it cannot land.
/obj/structure/vehicleparts/axis/aircraft/glider/update_altitude()
	if (!airborne() || air_tug())
		return
	var/lift = glider_atmospheric_lift()
	if (lift > 0)
		glide_tiles = 0
		target_altitude = min(aircraft_ceiling(), altitude + 1)
		..()
		return
	if (lift == 0)
		target_altitude = altitude
		..()
		return
	glide_tiles += (lift <= -2 ? 2 : 1)
	if (glide_tiles >= effective_glide_ratio())
		glide_tiles = 0
		target_altitude = min(target_altitude, altitude) - 1
	target_altitude = min(target_altitude, altitude)
	var/ground = ground_level()
	if (target_altitude <= ground)
		target_altitude = ground + 1
		if (altitude <= ground + 1)
			touch_down()
			return
	..()

/// Brings the glider down to land. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/touch_down()
	if (!airborne())
		return FALSE
	if (descend(driver))
		return TRUE
	if (airborne())
		crash_land("a crash landing")
	return FALSE

/obj/structure/vehicleparts/axis/aircraft/glider/climb(mob/user)
	if (!airborne())
		return ground_launch(user)
	if (air_tug())
		to_chat(user, SPAN_NOTICE("On the tow line the tug sets your height."))
		return FALSE
	to_chat(user, SPAN_WARNING("A glider cannot climb on its own: it only sinks. Use the control column to trade height for speed."))
	return FALSE

// Climb on the ground: line up behind a ground tug, or push off a hilltop.
/// Starts a ground launch of the glider for user, by tow or off a hill. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/ground_launch(mob/user)
	if (landing_gear_broken())
		to_chat(user, SPAN_WARNING("The landing gear is broken. Weld any part of the airframe to fix it."))
		return FALSE
	if (tow_in)
		if (istype(tow_in.tug, /obj/structure/vehicleparts/axis/aircraft))
			to_chat(user, SPAN_NOTICE("You are on the tow behind \the [tow_in.tug]: you lift off when it does."))
			return TRUE
		takeoff_armed = TRUE
		runway_roll = 0
		to_chat(user, SPAN_NOTICE("You line up for a tow launch. Once \the [tow_in.tug] pulls you [takeoff_distance(FALSE)] tiles at speed (gear [GLIDER_LAUNCH_GEAR] or more), you lift off and the line drops away."))
		return TRUE
	return hill_launch(user)

// The highest terrain under the glider standing on the ground.
/// Returns the highest terrain height under the glider.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/standing_height()
	. = 0
	for (var/obj/structure/vehicleparts/frame/F in frames())
		. = max(., terrain_height_at(get_turf(F)))

// TRUE when the ground GLIDER_HILL_LOOKAHEAD tiles ahead of every frame lies
// below height.
/// Returns TRUE when the ground drops away ahead of the glider below the given height.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/drop_ahead(height)
	for (var/obj/structure/vehicleparts/frame/F in frames())
		var/turf/T = get_turf(F)
		for (var/i = 1, i <= GLIDER_HILL_LOOKAHEAD && T, i++)
			T = get_step(T, dir)
		if (!T || terrain_height_at(T) >= height)
			return FALSE
	return TRUE

/// Launches the glider off a hilltop for user. Returns FALSE if the hill is too low.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/hill_launch(mob/user)
	var/height = standing_height()
	if (height < GLIDER_HILL_HEIGHT || !drop_ahead(height))
		to_chat(user, SPAN_WARNING("A glider has no engine. Hitch it on a rope behind a plane or a vehicle, or push it off a hilltop (height [GLIDER_HILL_HEIGHT] or more) facing down the slope."))
		return FALSE
	return lift_off(height + 1, "\The [src] is pushed off the hilltop and glides out over the slope.")

// Up to the level above and gliding free at altitude.
/// Lifts the glider into the air at new_altitude, showing message. Returns TRUE on success.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/lift_off(new_altitude, message)
	if (airborne())
		return FALSE
	var/up = takeoff_level()
	if (!up)
		pilot_message(SPAN_WARNING("There is no open sky above this place to fly into."))
		return FALSE
	var/hit = up == flight_z() ? null : clear_at_level(up)
	if (hit)
		pilot_message(SPAN_WARNING("Something above blocks the climb: [hit]."))
		return FALSE
	if (!aircraft_move_to_level(up))
		return FALSE
	set_flight_state(AIRCRAFT_LOW)
	altitude = new_altitude
	runway_roll = 0
	visible_message(SPAN_NOTICE(message))
	glide_free()
	return TRUE

// Pulled along the ground by a vehicle with Climb pressed: count the launch roll.
/obj/structure/vehicleparts/axis/aircraft/glider/do_move()
	. = ..()
	if (!. || airborne() || !tow_in || !takeoff_armed)
		return
	var/obj/structure/vehicleparts/axis/T = tow_in.tug
	if (!T || istype(T, /obj/structure/vehicleparts/axis/aircraft))
		return
	if (T.currentspeed < GLIDER_LAUNCH_GEAR || T.reverse)
		runway_roll = 0
		return
	runway_roll++
	// The tow line is mid-step here: launch once the step is done.
	if (runway_roll >= takeoff_distance(FALSE))
		addtimer(CALLBACK(src, PROC_REF(tow_launch), tow_in), 1)

/// Launches from a completed ground tow if the same line and tug are still ready.
/obj/structure/vehicleparts/axis/aircraft/glider/proc/tow_launch(datum/vehicle_tow/line)
	if (QDELETED(src) || airborne() || QDELETED(line) || line != tow_in || !takeoff_armed)
		return FALSE
	var/obj/structure/vehicleparts/axis/tug = line.tug
	if (QDELETED(tug) || istype(tug, /obj/structure/vehicleparts/axis/aircraft) || tug.currentspeed < GLIDER_LAUNCH_GEAR || tug.reverse)
		runway_roll = 0
		return FALSE
	if (too_heavy_to_fly(TRUE))
		pilot_message(SPAN_WARNING("The glider is too heavy to lift off. Unload some cargo or passengers."))
		runway_roll = 0
		return FALSE
	if (runway_roll < takeoff_distance(FALSE))
		return FALSE
	var/height = standing_height() + GLIDER_LAUNCH_HEIGHT
	line.part("The tow line drops away as \the [src] lifts off.")
	return lift_off(height, "\The [src] lifts off the tow and climbs away.")

// ---- The airframe ----

// The light plane's nose without a propeller.
/obj/structure/vehicleparts/frame/car/aircraft/nose/center/glider
	prop_state = null
	prop_spin_state = null
	engine_section = FALSE

/obj/structure/bed/chair/drivers/aircraft/glider
	name = "glider pilot's seat"

/obj/structure/bed/chair/drivers/aircraft/glider/New()
	..()
	if (wheel)
		qdel(wheel)
	SET_LAZY(wheel, new /obj/item/vehicleparts/wheel/modular/aircraft/glider(src))
	wheel.drivingchair = src

/obj/item/vehicleparts/wheel/modular/aircraft/glider
	name = "glider control column"
	desc = "Steer with the arrow keys. Use it in the air to dive a little for speed, right-click it to slow down. Climb on the ground lines up for a tow launch behind a vehicle, or pushes off a hilltop; Release Tow Line lets go of the tug in the air. Off the tow the glider sinks steadily: Descend near the ground at low speed to land."

/// Returns the glider flown by user with this control, or null.
/obj/item/vehicleparts/wheel/modular/aircraft/glider/proc/flown_glider(mob/user)
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = flown_aircraft(user)
	return istype(G) ? G : null

// Diving trades a level of height for a faster glide.
/obj/item/vehicleparts/wheel/modular/aircraft/glider/attack_self(mob/living/human/H)
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = flown_glider(H)
	if (!G)
		return
	if (!G.airborne())
		to_chat(H, SPAN_WARNING("A glider has no engine. [G.tow_in ? "Press Climb to line up for the tow launch." : "Hitch it behind a plane or a vehicle with a rope, or push it off a hilltop with Climb."]"))
		return
	if (G.air_tug())
		to_chat(H, SPAN_NOTICE("On the tow line the tug sets your speed."))
		return
	if (G.currentspeed >= G.speeds)
		to_chat(H, SPAN_WARNING("You are gliding as fast as she goes."))
		return
	if (G.altitude - G.ground_level() <= 1)
		to_chat(H, SPAN_WARNING("You are too low to dive for speed."))
		return
	G.currentspeed++
	G.vehicle_m_delay = G.get_speed()
	G.altitude--
	G.target_altitude = min(G.target_altitude, G.altitude)
	to_chat(H, SPAN_NOTICE("You put the nose down and pick up speed, losing a little height."))

// Slowing below the stall would bring her down.
/obj/item/vehicleparts/wheel/modular/aircraft/glider/secondary_attack_self(mob/living/human/user)
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = flown_glider(user)
	if (!G)
		return
	if (G.airborne() && (G.air_tug() || G.currentspeed <= G.stall_gear))
		to_chat(user, SPAN_WARNING(G.air_tug() ? "On the tow line the tug sets your speed." : "Any slower and she stalls."))
		return
	return ..()

// On the tow line the glider follows the tug's turns.
/obj/item/vehicleparts/wheel/modular/aircraft/glider/turndir(var/mob/living/mob = null, var/newdir = "left")
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = control && control.axis
	if (istype(G) && G.tow_in)
		return FALSE
	return ..()

/obj/item/vehicleparts/wheel/modular/aircraft/glider/verb/release_tow_verb()
	set name = "Release Tow Line"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/glider/G = flown_glider(usr)
	if (G)
		G.release_tow(usr)

// ---- Layouts ----

// The training glider: a pilot and a passenger on the trainer's 3x3
// airframe, a propellerless nose and skids where the wheels go.
/// Returns the part layout of the glider.
/proc/aircraft_glider_layout()
	return list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center/glider),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft/glider),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center, /obj/structure/bed/chair/carseat/aircraft_cabin),
	"3,3" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)

// The troop glider: 3 wide and 6 long, the pilot in the wing row and three
// rows of three soldiers in the fuselage, the door on the right.
/// Returns the part layout of the troop glider.
/proc/aircraft_troop_glider_layout()
	. = list(
	"1,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/right, /obj/structure/vehicleparts/movement),
	"2,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/center/glider),
	"3,1" = list(/obj/structure/vehicleparts/frame/car/aircraft/nose/left, /obj/structure/vehicleparts/movement),
	"1,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/right),
	"2,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/cockpit, /obj/structure/bed/chair/drivers/aircraft/glider),
	"3,2" = list(/obj/structure/vehicleparts/frame/car/aircraft/wing/left),
	"1,6" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/right, /obj/structure/vehicleparts/movement/reversed),
	"2,6" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/center),
	"3,6" = list(/obj/structure/vehicleparts/frame/car/aircraft/tail/left, /obj/structure/vehicleparts/movement/reversed),
	)
	for (var/row = 3, row <= 5, row++)
		.["1,[row]"] = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/right, /obj/structure/bed/chair/carseat/aircraft_cabin)
		.["2,[row]"] = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/center, /obj/structure/bed/chair/carseat/aircraft_cabin)
		.["3,[row]"] = list(/obj/structure/vehicleparts/frame/car/aircraft/fuselage/left, /obj/structure/bed/chair/carseat/aircraft_cabin)

/// Builds a glider at origin and returns it.
/proc/build_glider(turf/origin)
	return build_aircraft(origin, /obj/structure/vehicleparts/axis/aircraft/glider, aircraft_glider_layout(), 3, 3)

/// Builds a troop glider at origin and returns it.
/proc/build_troop_glider(turf/origin)
	return build_aircraft(origin, /obj/structure/vehicleparts/axis/aircraft/glider/troop, aircraft_troop_glider_layout(), 3, 6)

#undef GLIDER_THERMAL_MAX_CLEARANCE
#undef GLIDER_THERMAL_MIN_C
#undef GLIDER_RIDGE_MAX_CLEARANCE
#undef GLIDER_RIDGE_MIN_WIND
#undef GLIDER_HILL_LOOKAHEAD
#undef GLIDER_HILL_HEIGHT
#undef GLIDER_LAUNCH_HEIGHT
#undef GLIDER_LAUNCH_GEAR
