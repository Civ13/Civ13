// ============================================================
// Vehicle offsets, Phase 1: one-object vehicles (docs/vehicle-offset.md)
// ------------------------------------------------------------
// Motorcycles and engine or sail boats roll by pixels while a player is near:
// every tick the vehicle and everyone on it move by the same few pixels in
// the driver's direction, and the vehicle's own tile step (do_move) runs only
// when it passes half a tile. Turning keeps the sideways offset, so it can
// stand anywhere, like a player. Letting off the throttle rolls it to a stop
// within about half a tile. With nobody near, or once a save starts, the next
// tick drops the offset and it steps whole tiles as before.
//
// The tile loop in transports.dm is left as it is; this overrides
// movementloop() and calls it for the tile steps.
//
// Phase 1b: bicycles pedal by pixels on their own schedule (stamina and
// ground are still paid per tile, in their do_move), rafts and dugouts
// paddle by pixels while a direction key is held, then drift to a stop, and
// carriages roll by pixels with their team, passengers and hitched cart.
// ============================================================

/obj/structure/vehicle
	var/offset_drive = FALSE                        // TRUE for the vehicles that roll by pixels.
	var/tmp/datum/vehicle_offset/single/offset_mover = null
	var/tmp/offset_coast = 0                        // Pixels per tick still rolling after the throttle is off.
	var/tmp/offset_last_tick = 0                    // world.time of the last pixel tick.
	var/offset_mover_type = /datum/vehicle_offset/single

/obj/structure/vehicle/motorcycle
	offset_drive = TRUE

/obj/structure/vehicle/boat
	offset_drive = TRUE
	offset_mover_type = /datum/vehicle_offset/single/small_boat

/obj/structure/vehicle/persistence_runtime_var(key)
	return key == "offset_mover" || key == "offset_coast" || key == "offset_last_tick" || key == "steer_float" || key == "steer_last" || key == "steer_timer" || key == "steer_facing" || key == "steer_tilt" || key == "steer_align" || key == "steer_any_driver" || ..()

/obj/structure/vehicle/Destroy()
	if (offset_mover)
		qdel(offset_mover)
		offset_mover = null
	if (driver)
		if (driver.driver_vehicle == src)
			driver.driver = FALSE
			SET_LAZY_ON(driver, driver_vehicle, null)
		SET_LAZY(driver, null)
	return ..()

// TRUE while this vehicle should roll by pixels right now.
/// Returns TRUE when the ridden vehicle should move by pixel offsets right now.
/obj/structure/vehicle/proc/vehicle_offset_drives()
	if (!offset_drive || !driver || !isturf(loc) || persistence_save_in_progress)
		return FALSE
	var/datum/vehicle_offset/single/O = vehicle_offset_mover()
	return O.watched()

/// Returns the vehicle's offset mover, creating it if needed.
/obj/structure/vehicle/proc/vehicle_offset_mover()
	if (!offset_mover)
		offset_mover = new offset_mover_type(src)
	return offset_mover

// Everything that rides along at the vehicle's offset (besides the vehicle).
/// Returns the things riding on the vehicle's tile.
/obj/structure/vehicle/proc/vehicle_offset_aboard()
	. = list()
	for (var/atom/movable/A in (ontop | ontop_o))
		if (A.loc == loc)
			. += A

// The way the vehicle rolls: the driver's facing.
/// Returns the direction the vehicle is heading, which is the driver's facing if there is a driver.
/obj/structure/vehicle/proc/vehicle_offset_heading()
	return driver ? driver.dir : dir

// The vehicle, its riders and the things loaded on it share the offset.
/// Syncs the offset mover with what is riding on the vehicle.
/obj/structure/vehicle/proc/vehicle_offset_sync()
	var/datum/vehicle_offset/single/O = vehicle_offset_mover()
	if (!(src in O.footprint))
		O.carry_at(src, 0, 0, TRUE)
	var/list/aboard = vehicle_offset_aboard()
	for (var/atom/movable/A in O.carried)
		if (A != src && !(A in aboard))
			O.drop(A, TRUE)
	for (var/atom/movable/A in aboard)
		if (!(A in O.carried))
			O.seat_square(A)

// Back to whole tiles: square on the tile, nobody carried.
/// Stops pixel movement, snaps the vehicle to its tile and drops its passengers from the mover.
/obj/structure/vehicle/proc/vehicle_offset_release()
	offset_coast = 0
	if (!offset_mover)
		return
	offset_mover.snap()
	for (var/atom/movable/A in offset_mover.carried)
		if (A != src)
			offset_mover.drop(A, TRUE)

// One tick of pixel driving. Returns the delay before the next one.
/// Runs one tick of pixel movement for the ridden vehicle.
/obj/structure/vehicle/proc/vehicle_offset_tick()
	if (moving && !driver_active_at_controls())
		moving = FALSE
		offset_coast = 0
		if (axis)
			axis.currentspeed = 0
		controls_released(driver)
		vehicle_offset_roll(0)
		return vehicle_m_delay + 1
	vehicle_offset_sync()
	// Timers can fire a little later than one tick: cover the time that really
	// passed, so the pace matches the tile loop. A first tick after a rest is one tick.
	var/ticks = vehicle_offset_ticks()
	if (moving && axis && axis.currentspeed > 0)
		update_step_delay()
		offset_coast = vehicle_offset_speed(vehicle_m_delay + 1)
	else if (offset_coast > 0)
		// Stops within about half a tile at top speed: v*v / 2a = 16 px.
		offset_coast = max(0, offset_coast - max(0.25, offset_coast * offset_coast / 32) * ticks)
	if (!offset_coast || !driver)
		vehicle_offset_roll(0)
		return vehicle_m_delay + 1
	if (vehicle_offset_roll(offset_coast * ticks))
		offset_coast = 0
		if (axis)
			axis.currentspeed = 0
	return world.tick_lag

/obj/structure/vehicle/movementloop()
	if (movement_processes || !driver || !(moving || offset_coast > 0))
		return ..()
	if (!driver_active_at_controls())
		moving = FALSE
		offset_coast = 0
		if (axis)
			axis.currentspeed = 0
		controls_released(driver)
		vehicle_offset_settle()
		return
	if (!axis || !vehicle_offset_drives())
		vehicle_offset_settle()
		return ..()
	movement_processes++
	addtimer(CALLBACK(src, PROC_REF(vehicle_offset_next)), vehicle_offset_tick())

/// Schedules the next movement step if the vehicle is still in gear or rolling.
/obj/structure/vehicle/proc/vehicle_offset_next()
	movement_processes--
	// Still in gear, or still rolling after the gear came out.
	if (!QDELETED(src) && (moving || offset_coast > 0))
		movementloop()

// TRUE while a vehicle carries this person: seated or driving, aboard a
// one-object vehicle, or standing on a moving frame vehicle.
// Carried steps make no footstep sounds; the engine has its own.
/// Returns TRUE when this human is being carried by a vehicle, such as buckled in or standing on one.
/mob/living/human/proc/carried_by_vehicle()
	if (buckled || wheelchair_carrying || driver || driver_vehicle)
		return TRUE
	// A craft's own step is moving things right now (glide.dm).
	if (craft_glide_holder)
		return TRUE
	var/turf/T = loc
	if (!istype(T))
		return FALSE
	for (var/obj/structure/vehicle/V in T) // any storey: a vehicle carries its whole tile
		if (src in V.ontop)
			return TRUE
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (F.axis && (F.axis.moving || F.axis.offset_coast > 0) && (src in F.axis.transporting))
			return TRUE
	return FALSE

// Drops a leftover offset once the vehicle is back on whole tiles.
/// Releases the offset state if the vehicle is off its tile or carrying passengers.
/obj/structure/vehicle/proc/vehicle_offset_settle()
	if (offset_mover && (offset_mover.ox || offset_mover.oy || offset_mover.carried.len > 1))
		vehicle_offset_release()

// Pushes the shared offset along the driver's facing at speed px per tick
// (already scaled by the ticks that passed). TRUE if it was stopped.
/// Sets the vehicle's pixel speed along its heading. Returns TRUE when it is blocked.
/obj/structure/vehicle/proc/vehicle_offset_roll(speed)
	var/datum/vehicle_offset/single/O = vehicle_offset_mover()
	if (!speed || !driver || !driver_active_at_controls())
		O.speed_x = 0
		O.speed_y = 0
		return FALSE
	if (steer_on())
		// Any heading: turn while a turn key is held, then roll along it (craft/vehicle_free_steer.dm).
		steer_update()
		steer_seat_riders()
		var/list/split = steer_split(speed)
		O.speed_x = split[1]
		O.speed_y = split[2]
		O.pulse()
		// Against a wall at an angle it slides along it (vehicle_free_steer.dm).
		return O.blocked_dir ? !steer_slide(O, split) : FALSE
	var/d = vehicle_offset_heading()
	O.speed_x = (d & EAST) ? speed : ((d & WEST) ? -speed : 0)
	O.speed_y = (d & NORTH) ? speed : ((d & SOUTH) ? -speed : 0)
	O.pulse()
	return O.blocked_dir ? TRUE : FALSE

// Ticks of time since the last pixel tick: 1 to 4, 1 after a rest.
/// Returns the number of ticks since the last offset update, treating odd gaps as one tick.
/obj/structure/vehicle/proc/vehicle_offset_ticks()
	var/ticks = (world.time - offset_last_tick) / world.tick_lag
	if (ticks < 1 || ticks > 4)
		ticks = 1
	offset_last_tick = world.time
	return ticks

// ---- Getting on a vehicle that stands off-centre ---------------------------
// A vehicle keeps its offset when it stops, and boarding puts a person on the
// middle of its tile. Whoever is aboard is seated at the vehicle's offset at
// once, and whoever got off is let go, without waiting for the next stroke.

/// Re-seats the vehicle and its riders in the offset mover after a change.
/obj/structure/vehicle/proc/vehicle_offset_seat()
	if (QDELETED(src) || !offset_mover || !isturf(loc))
		return
	var/datum/vehicle_offset/single/O = offset_mover
	var/list/aboard = vehicle_offset_aboard()
	for (var/atom/movable/A in O.carried)
		if (A != src && !(A in aboard))
			O.drop(A, TRUE)
	if (!(src in O.footprint))
		O.carry_at(src, 0, 0, TRUE)
	for (var/atom/movable/A in aboard)
		O.carry_at(A)
	O.draw()

/obj/structure/vehicle/MouseDrop_T(atom/A, mob/living/human/user)
	. = ..()
	vehicle_offset_seat()

/obj/structure/vehicle/attack_hand(mob/living/human/user as mob)
	. = ..()
	vehicle_offset_seat()

/obj/structure/vehicle/boat/MouseDrop_T(atom/A, mob/living/human/user)
	. = ..()
	vehicle_offset_seat()

/obj/structure/vehicle/boat/attack_hand(mob/living/human/user as mob)
	. = ..()
	vehicle_offset_seat()

/obj/structure/vehicle/bicycle/MouseDrop_T(atom/A, mob/living/human/user)
	. = ..()
	vehicle_offset_seat()

// ---- Bicycles and running bikes ------------------------------------------
// The pedal loop runs every tick while someone is near; do_move still pays
// stamina and reads the ground once per tile, when the offset crosses half a
// tile, and sets the pace (vehicle_m_delay) for the tile after it.

/obj/structure/vehicle/bicycle
	offset_drive = TRUE

// Pedal airships pedal along by pixels aloft too; rising and sinking square
// them first (float_to, pedal_airship.dm).
/obj/structure/vehicle/bicycle/airship
	offset_drive = TRUE

/obj/structure/vehicle/bicycle/movementloop()
	if (!moving || !vehicle_offset_drives())
		vehicle_offset_settle()
		return ..()
	pedal_timer = null
	if (pedal_busy || !rider_ready())
		stopmovementloop()
		return
	pedal_busy = TRUE
	var/blocked = FALSE
	try
		vehicle_offset_sync()
		var/ticks = vehicle_offset_ticks()
		// The tile step inside the roll keeps its own schedule; the pixels are the pace now.
		pedal_next_move = world.time
		// After one tile commit the pedal deadline moves forward. A second
		// commit in the same pulse would be misread as a collision.
		// Reserve a pixel for the offset mover's fractional remainder.
		var/pixels = min(vehicle_offset_speed(vehicle_m_delay) * ticks, vehicle_offset_speed(world.tick_lag) - 1)
		blocked = vehicle_offset_roll(pixels)
	catch (var/exception/E)
		pedal_busy = FALSE
		stopmovementloop()
		throw E
	pedal_busy = FALSE
	if (blocked || !moving)
		stopmovementloop()
		return
	pedal_timer = addtimer(CALLBACK(src, PROC_REF(movementloop)), world.tick_lag, TIMER_STOPPABLE)

// ---- Rafts and dugout canoes ---------------------------------------------
// Paddled by key: while the driver holds a direction key the raft moves by
// pixels that way; let go and it drifts to a stop within about half a tile.

/obj/structure/vehicle/raft
	offset_drive = TRUE
	offset_mover_type = /datum/vehicle_offset/single/small_boat
	var/tmp/offset_paddling = FALSE

/obj/structure/vehicle/raft/persistence_runtime_var(key)
	return key == "offset_paddling" || ..()

// Deciseconds per tile while paddling: the same pace as her tile steps, so
// wear, a paddle in hand, a set sail and a running engine all count
// (step_delay, naval/small_boat_upkeep.dm and naval/outrigger_canoe.dm).
/// Returns and sets the raft's step delay for its current heading.
/obj/structure/vehicle/raft/proc/vehicle_offset_paddle_delay()
	vehicle_m_delay = step_delay(vehicle_offset_heading())
	return vehicle_m_delay

// TRUE while the driver holds a key for the way they face.
/// Returns TRUE when the driver is awake and holding a direction key toward their facing.
/obj/structure/vehicle/raft/proc/vehicle_offset_paddle_held()
	if (!driver_active_at_controls() || driver.incapacitated())
		return FALSE
	var/held = 0
	if (driver.movement_northsouth)
		held |= driver.movement_northsouth
	if (driver.movement_eastwest)
		held |= driver.movement_eastwest
	// Steering freely, forward paddles; left and right turn her (craft/vehicle_free_steer.dm).
	if (steer_on())
		return driver.movement_northsouth == NORTH
	return (held & driver.dir) ? TRUE : FALSE

/obj/structure/vehicle/raft/processmove(m_dir = null)
	if (!m_dir)
		return
	if (!vehicle_offset_drives())
		vehicle_offset_settle()
		return ..()
	if (!offset_paddling)
		offset_paddling = TRUE
		offset_last_tick = world.time
		vehicle_offset_paddle()

/// Runs the raft's paddling by pixel offsets, speeding up while the driver paddles.
/obj/structure/vehicle/raft/proc/vehicle_offset_paddle()
	if (QDELETED(src) || !offset_paddling)
		return
	if (!vehicle_offset_drives())
		offset_paddling = FALSE
		offset_coast = 0
		vehicle_offset_settle()
		return
	vehicle_offset_sync()
	var/ticks = vehicle_offset_ticks()
	if (vehicle_offset_paddle_held())
		offset_coast = vehicle_offset_speed(vehicle_offset_paddle_delay())
	else if (offset_coast > 0)
		offset_coast = max(0, offset_coast - max(0.25, offset_coast * 0.45) * ticks)
	if (!offset_coast || vehicle_offset_roll(offset_coast * ticks) || QDELETED(src))
		offset_coast = 0
		offset_paddling = FALSE
		if (offset_mover)
			offset_mover.speed_x = 0
			offset_mover.speed_y = 0
		return
	addtimer(CALLBACK(src, PROC_REF(vehicle_offset_paddle)), world.tick_lag)

// ---- Carriages ------------------------------------------------------------
// The whole rig shares the offset: the carriage, the driver, the seats, the
// team in harness and a hand cart hitched behind. The carriage's own do_move
// still runs once per tile (load, team, ground, hills, running into people),
// and it always rolls the way it faces. A turn squares it on its tile first.

/obj/structure/vehicle/carriage
	offset_drive = TRUE
	offset_mover_type = /datum/vehicle_offset/single/carriage

/obj/structure/vehicle/carriage/vehicle_offset_heading()
	return facing

/obj/structure/vehicle/carriage/vehicle_offset_aboard()
	. = list()
	for (var/atom/movable/A in everything_aboard())
		if (A.loc == loc)
			. += A
	if (hitched_cart && isturf(hitched_cart.loc))
		. += hitched_cart

// The rig seats its own people, team and cart (vehicle_offset_sync on the next step).
/obj/structure/vehicle/carriage/vehicle_offset_seat()
	return

/obj/structure/vehicle/carriage/updatepassdir()
	if (dir != facing && offset_mover && (offset_mover.ox || offset_mover.oy))
		vehicle_offset_release()
	return ..()

/obj/structure/vehicle/carriage/movementloop()
	if (!moving || !vehicle_offset_drives())
		vehicle_offset_settle()
		return ..()
	step_timer = null
	if (stepping || !gear || !driver_ready())
		stopmovementloop()
		return
	stepping = TRUE
	var/blocked = FALSE
	try
		vehicle_offset_sync()
		var/ticks = vehicle_offset_ticks()
		// The tile step inside the roll keeps its own schedule; the pixels are the pace now.
		next_step = world.time
		blocked = vehicle_offset_roll(vehicle_offset_speed(vehicle_m_delay) * ticks)
	catch (var/exception/E)
		stepping = FALSE
		stopmovementloop()
		throw E
	stepping = FALSE
	if (blocked || !moving)
		stopmovementloop()
		return
	step_timer = addtimer(CALLBACK(src, PROC_REF(movementloop)), world.tick_lag, TIMER_STOPPABLE)

// Ahead, the carriage and its team's lane must have open ground and no
// structures; people are its own business when it steps (run into).
/datum/vehicle_offset/single/carriage/can_cover(dir)
	var/obj/structure/vehicle/carriage/C = owner
	if (!istype(C) || QDELETED(C) || !isturf(C.loc))
		return FALSE
	if (dir != C.facing)
		return ..()
	var/list/now = C.cells_at(C.loc, C.facing)
	var/list/after = C.cells_at(get_step(C.loc, dir), C.facing)
	if (!now || !after)
		return FALSE
	for (var/turf/T in after - now)
		if (C.cell_refusal(T, FALSE, FALSE))
			return FALSE
	return TRUE
