// Full-source probe: vehicle offsets (code/modules/craft/vehicle_offset.dm).
// A crate, a bicycle with a rider, a frame car, a carriage, a frame ship and a
// light plane (taxiing, taking off from a runway on z1 into open air on z2,
// flying and holding at the edge of the world) are moved by
// pixels: the pixel position advances by the speed on every pulse, across
// tile crossings, in all four ways; walls stop the body flush with the tile;
// everything carried keeps the same offset; snap() drops the offset without
// moving anyone off their tile. It also times the pixel writes of a pulse,
// which are the only new cost between tile steps (receipt.json).
/world
	hub = ""
	visibility = 0
	maxx = 60
	maxy = 40
	maxz = 2
	fps = 25
	turf = /turf/floor/plating/vehicle_offset_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/vehicle_offset_probe/New()
	map = src

/turf/floor/plating/vehicle_offset_probe

/obj/structure/vehicle_offset_probe_crate
	name = "probe crate"
	density = TRUE

/mob/living/human/vehicle_offset_probe_rider/ssd_check()
	return FALSE

// Seats H as V's driver with the controls in hand, as getting on does.
/proc/vehicle_offset_probe_seat(obj/structure/vehicle/V, mob/living/human/H)
	H.forceMove(V.loc)
	if (V.dwheel)
		H.put_in_active_hand(V.dwheel)
	V.buckle_mob(H)
	V.driver = H
	H.driver = TRUE
	H.driver_vehicle = V
	V.ontop |= H

/obj/structure/vehicle_offset_probe_deck
	name = "probe deck"
	density = FALSE

/obj/structure/vehicle_offset_probe_wall
	name = "probe wall"
	density = TRUE
	anchored = TRUE

var/vehicle_offset_probe_checks = 0
// Nobody has a client here; the probe says when a player is near.
var/vehicle_offset_probe_watched = FALSE

/datum/vehicle_offset/watched()
	return vehicle_offset_probe_watched

/datum/vehicle_offset/axis/watched()
	return vehicle_offset_probe_watched
var/list/vehicle_offset_probe_receipt = list()

/proc/vehicle_offset_probe_assert(ok, label)
	vehicle_offset_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

// A plane in one piece: her frames fill their rectangle once each, her
// controls stand on her front left section and her engine, its tank and her
// pilot are on her frames. Returns null, or what is out of place.
/proc/vehicle_offset_probe_plane_whole(obj/structure/vehicleparts/axis/aircraft/P, mob/pilot)
	var/list/frames = P.frames()
	var/minx = 1000
	var/miny = 1000
	var/maxx = 0
	var/maxy = 0
	var/list/tiles = list()
	for (var/obj/structure/vehicleparts/frame/F in frames)
		var/turf/T = get_turf(F)
		if (!T || tiles[T])
			return "frame [F] doubled up or off the map"
		tiles[T] = TRUE
		minx = min(minx, T.x)
		miny = min(miny, T.y)
		maxx = max(maxx, T.x)
		maxy = max(maxy, T.y)
		if (T.z != P.flight_z())
			return "frame [F] on level [T.z], controls on [P.flight_z()]"
	if ((maxx - minx + 1) * (maxy - miny + 1) != frames.len)
		return "frames spread over [maxx - minx + 1]x[maxy - miny + 1] for [frames.len]"
	if (!P.check_corners() || get_turf(P) != get_turf(P.corners[2]))
		var/obj/structure/vehicleparts/frame/FL = P.corners[2]
		return "controls off her front left section: controls [P.x],[P.y] step [P.step_x],[P.step_y] loc [P.loc.type]; front left [FL ? "[FL.x],[FL.y] step [FL.step_x],[FL.step_y]" : "none"]; carried [P.offset_mover ? (P in P.offset_mover.carried) : -1] in transporting [(P in P.transporting)]"
	if (!tiles[get_turf(P.engine)] || !P.engine.fueltank || !tiles[get_turf(P.engine.fueltank)])
		return "engine or tank off her frames"
	if (pilot && !tiles[get_turf(pilot)])
		return "pilot off her frames"
	return null

// Absolute pixel position of A's lower-left corner.
/proc/vehicle_offset_probe_px(atom/movable/A)
	return list(A.x * 32 + A.step_x, A.y * 32 + A.step_y)

// TRUE when A is filed under the tile beneath its centre (offsets -16 to 15).
/proc/vehicle_offset_probe_centred(atom/movable/A)
	return A.step_x >= -16 && A.step_x < 16 && A.step_y >= -16 && A.step_y < 16

// A 2 by 3 car facing north with its south-west corner at x,y (as tests/vehicle_decks).
/proc/vehicle_offset_probe_car(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame(locate(x + dx, y + dy, 1))
	var/obj/structure/engine/internal/E = new /obj/structure/engine/internal/gasoline/premade/v6(locate(x, y + 1, 1))
	E.anchored = FALSE
	new /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank/fueledgasoline(locate(x + 1, y + 1, 1))
	var/obj/structure/bed/chair/drivers/D = new(locate(x + 1, y, 1))
	D.anchored = FALSE
	for (var/turf/T in list(locate(x, y, 1), locate(x + 1, y, 1), locate(x, y + 2, 1), locate(x + 1, y + 2, 1)))
		new /obj/structure/vehicleparts/movement(T)
	var/obj/structure/vehicleparts/axis/A = new /obj/structure/vehicleparts/axis/car(locate(x, y, 1))
	var/why = A.assemble(NORTH)
	vehicle_offset_probe_assert(isnull(why), "car_assembled ([why])")
	return A

// A 2 by 3 ship of frames facing north with a wheel and one rigged mast, its south-west corner at x,y.
/proc/vehicle_offset_probe_ship(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 1))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 1))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x, y + 1, 1))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 1))
	var/why = A.assemble(NORTH)
	vehicle_offset_probe_assert(isnull(why), "ship_assembled ([why])")
	return A

// Pulses O n times and checks that every pulse moves the body by exactly the speed.
/proc/vehicle_offset_probe_drive(datum/vehicle_offset/O, atom/movable/body, n, label)
	for (var/i = 1 to n)
		var/list/before = vehicle_offset_probe_px(body)
		O.pulse()
		var/list/after = vehicle_offset_probe_px(body)
		vehicle_offset_probe_assert(after[1] - before[1] == O.speed_x && after[2] - before[2] == O.speed_y, "[label]_pulse_[i]_moves_by_speed")
		vehicle_offset_probe_assert(vehicle_offset_probe_centred(body), "[label]_pulse_[i]_centre_filed")

// Pixel writes per second the pulse costs for n carried things, in ms per pulse.
/proc/vehicle_offset_probe_time(datum/vehicle_offset/O, pulses)
	var/started = world.timeofday
	for (var/i = 1 to pulses)
		O.ox = (i % 2) ? 3 : -3
		O.draw()
	var/elapsed = max(world.timeofday - started, 0)
	O.snap()
	return elapsed * 100 / pulses

/proc/vehicle_offset_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	movementMachine = new
	map = new /obj/map_metadata/vehicle_offset_probe
	vehicle_offset_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// Speed: pixels per tick from deciseconds per tile.
	vehicle_offset_probe_assert(vehicle_offset_speed(1.6) == 32 * world.tick_lag / 1.6, "speed_from_ladder")
	vehicle_offset_probe_assert(vehicle_offset_speed(0) == 0, "no_speed_without_interval")

	// A crate rolls east by 4 px a pulse across two tiles.
	var/obj/structure/vehicle_offset_probe_crate/crate = new(locate(5, 5, 1))
	var/datum/vehicle_offset/O = new(crate)
	vehicle_offset_probe_assert(O in vehicle_offsets, "registered")
	O.carry(crate, TRUE)
	O.speed_x = 4
	vehicle_offset_probe_drive(O, crate, 16, "east")
	vehicle_offset_probe_assert(crate.loc == locate(7, 5, 1) && crate.step_x == 0 && O.crossings == 2, "east_two_tiles")
	O.speed_x = 5
	vehicle_offset_probe_drive(O, crate, 3, "east_odd")
	vehicle_offset_probe_assert(crate.loc == locate(7, 5, 1) && crate.step_x == 15, "east_odd_offset_stays_on_tile")
	O.pulse()
	vehicle_offset_probe_assert(crate.loc == locate(8, 5, 1) && crate.step_x == -12, "east_crossing_wraps")

	// Direct writes keep a negative offset on the same tile.
	O.speed_x = 0
	O.ox = -5
	O.draw()
	vehicle_offset_probe_assert(crate.loc == locate(8, 5, 1) && crate.step_x == -5, "negative_offset_kept")

	// West, then north and south, back across crossings.
	O.speed_x = -7
	vehicle_offset_probe_drive(O, crate, 9, "west")
	O.speed_x = 0
	O.speed_y = 6
	vehicle_offset_probe_drive(O, crate, 11, "north")
	O.speed_y = -3
	vehicle_offset_probe_drive(O, crate, 9, "south")

	// Fractions of a pixel are carried, not lost.
	O.snap()
	var/list/start = vehicle_offset_probe_px(crate)
	O.speed_x = 2.5
	for (var/i = 1 to 4)
		O.pulse()
	vehicle_offset_probe_assert(vehicle_offset_probe_px(crate)[1] - start[1] == 10, "fractions_carried")

	// A wall stops the body flush with its tile; the speed on that axis drops.
	O.snap()
	new /obj/structure/vehicle_offset_probe_wall(get_step(get_step(crate.loc, EAST), EAST))
	O.speed_x = 6
	for (var/i = 1 to 12)
		O.pulse()
	vehicle_offset_probe_assert(crate.step_x == 0 && O.speed_x == 0 && O.blocked_dir == EAST, "wall_stops_flush")
	vehicle_offset_probe_assert((locate(/obj/structure/vehicle_offset_probe_wall) in get_step(crate.loc, EAST)), "stopped_beside_wall")
	O.speed_x = 3
	O.pulse()
	vehicle_offset_probe_assert(crate.step_x == 0 && O.speed_x == 0, "wall_still_blocks")
	O.speed_x = -3
	O.pulse()
	vehicle_offset_probe_assert(crate.step_x == -3, "backs_away_from_wall")

	// Snapping drops the offset, never the tile.
	var/turf/at = crate.loc
	O.snap()
	vehicle_offset_probe_assert(crate.loc == at && !crate.step_x && !crate.step_y && !O.speed_x, "snap_keeps_tile")
	O.ox = 9
	O.oy = -9
	O.draw()
	vehicle_offset_snap_all()
	vehicle_offset_probe_assert(crate.loc == at && !crate.step_x && !crate.step_y, "snap_all_before_save")
	qdel(O)
	vehicle_offset_probe_assert(!(O in vehicle_offsets), "unregistered")

	// A motorcycle with its rider: both keep the same offset; the bike's own step crosses tiles.
	var/obj/structure/vehicle/motorcycle/bike = new(locate(20, 5, 1))
	var/mob/living/human/rider = new(locate(20, 5, 1))
	bike.ontop += rider
	var/datum/vehicle_offset/single/BO = new(bike)
	BO.carry(bike, TRUE)
	BO.carry(rider)
	BO.speed_y = 8
	vehicle_offset_probe_drive(BO, bike, 8, "bike_north")
	vehicle_offset_probe_assert(bike.loc == locate(20, 7, 1) && rider.loc == bike.loc && rider.step_y == bike.step_y && rider.step_x == bike.step_x, "rider_stays_seated")
	BO.speed_y = 0
	BO.speed_x = -8
	vehicle_offset_probe_drive(BO, bike, 4, "bike_west")
	vehicle_offset_probe_assert(bike.loc == locate(19, 7, 1) && rider.loc == bike.loc && rider.step_x == bike.step_x, "rider_follows_west")
	BO.drop(rider)
	vehicle_offset_probe_assert(!(rider in BO.carried), "rider_dropped")
	BO.snap()

	// A frame car: every frame, part and passenger keeps one offset across tile steps.
	var/obj/structure/vehicleparts/axis/A = vehicle_offset_probe_car(10, 15)
	var/mob/living/human/passenger = new(locate(10, 15, 1))
	A.add_transporting(FALSE)
	var/datum/vehicle_offset/axis/CO = new(A)
	for (var/atom/movable/M in (A.transporting | A.components))
		CO.carry(M, istype(M, /obj/structure/vehicleparts/frame))
	vehicle_offset_probe_assert((passenger in CO.carried) && CO.footprint.len == 6, "car_carries_everything")
	vehicle_offset_probe_assert(!passenger.carried_by_vehicle(), "parked_car_passenger_walks")
	A.moving = TRUE
	vehicle_offset_probe_assert(passenger.carried_by_vehicle(), "moving_car_passenger_carried")
	A.moving = FALSE
	vehicle_offset_probe_assert(CO.tiles_ahead(NORTH).len == 2 && CO.tiles_ahead(EAST).len == 3, "car_leading_edge")
	var/list/car_start = list()
	for (var/atom/movable/M in CO.carried)
		car_start[M] = vehicle_offset_probe_px(M)
	CO.speed_y = 8
	vehicle_offset_probe_drive(CO, A, 12, "car_north")
	vehicle_offset_probe_assert(CO.crossings == 3, "car_three_tile_steps")
	var/together = TRUE
	for (var/atom/movable/M in CO.carried)
		var/list/was = car_start[M]
		var/list/now = vehicle_offset_probe_px(M)
		if (now[1] != was[1] || now[2] - was[2] != 96)
			together = FALSE
	vehicle_offset_probe_assert(together, "car_moves_as_one")
	CO.speed_y = 0
	CO.speed_x = 8
	CO.pulse()
	vehicle_offset_probe_assert(A.step_x == 8 && CO.crossings == 3, "car_sideways_within_tile")
	CO.pulse()
	vehicle_offset_probe_assert(A.step_x == 15 && CO.blocked_dir == EAST && !CO.speed_x, "car_cannot_step_sideways")
	CO.snap()
	vehicle_offset_probe_receipt["car_carried"] = CO.carried.len
	vehicle_offset_probe_receipt["car_ms_per_pulse"] = vehicle_offset_probe_time(CO, 20000)

	// Pixel driving (vehicle_offset_ride.dm): a motorcycle and its rider roll by pixels.
	var/obj/structure/vehicle/motorcycle/m125/full/moto = new(locate(5, 30, 1))
	var/mob/living/human/biker = new(locate(5, 30, 1))
	moto.engine.on = TRUE
	// The headless world never runs the engine's start-up spawns: link its tank now.
	moto.engine.fueltank = moto.fueltank
	moto.driver = biker
	moto.ontop += biker
	biker.driver = TRUE
	biker.driver_vehicle = moto
	biker.dir = EAST
	moto.axis.currentspeed = 1
	moto.vehicle_m_delay = 3
	moto.moving = TRUE
	vehicle_offset_probe_assert(biker.carried_by_vehicle(), "driver_makes_no_footsteps")
	var/mob/living/human/walker = new(locate(6, 31, 1))
	vehicle_offset_probe_assert(!walker.carried_by_vehicle(), "walker_keeps_footsteps")
	qdel(walker)
	vehicle_offset_probe_assert(!moto.vehicle_offset_drives(), "nobody_near_tile_steps")
	vehicle_offset_probe_watched = TRUE
	vehicle_offset_probe_assert(moto.vehicle_offset_drives(), "player_near_rolls_by_pixels")
	var/list/moto_start = vehicle_offset_probe_px(moto)
	for (var/i = 1 to 20)
		vehicle_offset_probe_assert(moto.vehicle_offset_tick() == world.tick_lag, "moto_tick_[i]_every_tick")
		vehicle_offset_probe_assert(biker.loc == moto.loc && biker.step_x == moto.step_x && biker.step_y == moto.step_y, "moto_tick_[i]_rider_seated")
	var/rolled = vehicle_offset_probe_px(moto)[1] - moto_start[1]
	vehicle_offset_probe_assert(abs(rolled - 20 * vehicle_offset_speed(4)) <= 1 && moto.x >= 6, "moto_rolls_its_speed ([rolled])")
	vehicle_offset_probe_receipt["moto_px_in_20_ticks"] = rolled
	// Turning keeps the sideways offset: it stands where it is, like a player.
	var/side = moto.step_x
	biker.dir = NORTH
	for (var/i = 1 to 3)
		moto.vehicle_offset_tick()
	vehicle_offset_probe_assert(moto.step_x == side && moto.step_y > 0, "turn_keeps_sideways_offset")
	// Out of gear it rolls on, slowing, and stops within about half a tile.
	moto.moving = FALSE
	moto.axis.currentspeed = 0
	var/coast_from = vehicle_offset_probe_px(moto)[2]
	var/coast_ticks = 0
	while (moto.offset_coast > 0 && coast_ticks < 100)
		moto.vehicle_offset_tick()
		coast_ticks++
	var/coasted = vehicle_offset_probe_px(moto)[2] - coast_from
	vehicle_offset_probe_assert(coasted > 0 && coasted <= 20 && coast_ticks < 100, "coasts_to_a_stop ([coasted])")
	vehicle_offset_probe_assert(moto.vehicle_offset_tick() == moto.vehicle_m_delay + 1, "stopped_waits_like_the_tile_loop")
	vehicle_offset_probe_receipt["moto_coast_px"] = coasted
	// Driving into a wall: the motorcycle's own crash check, then it stops flush.
	var/wall_y = moto.y + 2
	new /obj/structure/vehicle_offset_probe_wall(locate(moto.x, wall_y, 1))
	moto.moving = TRUE
	moto.axis.currentspeed = 1
	for (var/i = 1 to 60)
		moto.vehicle_offset_tick()
	vehicle_offset_probe_assert(moto.y == wall_y - 1 && moto.step_y == 0 && moto.axis.currentspeed == 0 && !moto.offset_coast, "moto_stops_flush_at_wall ([moto.x],[moto.y],[moto.step_x],[moto.step_y],[moto.axis.currentspeed],[moto.offset_coast],[moto.driver])")
	// Nobody near: square on the tile again and back to tile steps.
	vehicle_offset_probe_watched = FALSE
	vehicle_offset_probe_assert(!moto.vehicle_offset_drives(), "unwatched_back_to_tiles")
	moto.vehicle_offset_release()
	vehicle_offset_probe_assert(!moto.step_x && !moto.step_y && moto.offset_mover.carried.len == 1, "release_squares_and_drops_riders")
	vehicle_offset_probe_watched = TRUE
	moto.offset_mover.ox = 7
	moto.offset_mover.draw()
	vehicle_offset_snap_all()
	vehicle_offset_probe_assert(!moto.step_x && !moto.offset_mover.speed_x, "save_snaps_ridden_vehicles")

	// A bicycle pedals by pixels on its own loop; each tile still pays stamina.
	var/obj/structure/vehicle/bicycle/cycle = new(locate(5, 36, 1))
	var/mob/living/human/vehicle_offset_probe_rider/cyclist = new(locate(5, 36, 1))
	vehicle_offset_probe_seat(cycle, cyclist)
	cyclist.dir = EAST
	vehicle_offset_probe_assert(cycle.rider_ready() && cycle.vehicle_offset_drives(), "bike_rolls_by_pixels_when_near")
	var/stamina_before = cyclist.getStat("stamina")
	cycle.moving = TRUE
	cycle.movement_processes = 1
	var/list/cycle_start = vehicle_offset_probe_px(cycle)
	var/cycle_offset_seen = FALSE
	for (var/i = 1 to 20)
		cycle.movementloop()
		if (cycle.pedal_timer)
			deltimer(cycle.pedal_timer)
			cycle.pedal_timer = null
		if (cycle.step_x)
			cycle_offset_seen = TRUE
		vehicle_offset_probe_assert(cyclist.loc == cycle.loc && cyclist.step_x == cycle.step_x, "bike_tick_[i]_rider_seated")
	var/pedalled = vehicle_offset_probe_px(cycle)[1] - cycle_start[1]
	vehicle_offset_probe_assert(cycle.moving && cycle_offset_seen && cycle.x > 5 && pedalled > 32, "bike_pedals_by_pixels ([pedalled],[cycle.x],[cycle.step_x],[cycle.moving])")
	vehicle_offset_probe_assert(cyclist.getStat("stamina") < stamina_before, "bike_pays_stamina_per_tile")
	vehicle_offset_probe_receipt["bike_px_in_20_ticks"] = pedalled
	cycle.stopmovementloop()
	vehicle_offset_probe_assert(!cycle.moving && cycle.offset_mover, "bike_brakes")
	// Steering freely at an angle, it pedals across rows and columns alike.
	var/obj/structure/vehicle/bicycle/slant = new(locate(30, 14, 1))
	var/mob/living/human/vehicle_offset_probe_rider/slanter = new(locate(30, 14, 1))
	vehicle_offset_probe_seat(slant, slanter)
	slant.steer_any_driver = TRUE
	slant.steer_heading = 45
	slant.steer_draw()
	slant.moving = TRUE
	slant.movement_processes = 1
	var/slant_x = slant.x
	var/slant_y = slant.y
	var/slant_ticks = 0
	for (var/i = 1 to 60)
		if (!slant.moving)
			break
		slant_ticks++
		slant.movementloop()
		if (slant.pedal_timer)
			deltimer(slant.pedal_timer)
			slant.pedal_timer = null
	vehicle_offset_probe_assert(slant.moving && slant.x >= slant_x + 2 && slant.y >= slant_y + 2, "bike_pedals_at_an_angle ([slant.x - slant_x],[slant.y - slant_y],[slant.moving],[slant_ticks],[slant.loc.type],[slant.steer_angle()],[slant.dir])")
	slant.stopmovementloop()
	qdel(slant)
	qdel(slanter)

	// Ctrl+click from the seat: it turns for the spot and holds the bearing (vehicle_steer_goal.dm).
	var/obj/structure/vehicle/bicycle/goer = new(locate(30, 14, 1))
	var/mob/living/human/vehicle_offset_probe_rider/go_rider = new(locate(30, 14, 1))
	vehicle_offset_probe_seat(goer, go_rider)
	goer.steer_any_driver = TRUE
	goer.dir = NORTH
	vehicle_offset_probe_assert(!goer.steer_to_spot(slanter, locate(34, 14, 1)), "steer_goal_driver_only")
	vehicle_offset_probe_assert(goer.steer_to_spot(go_rider, locate(34, 14, 1)) && goer.steer_goal == locate(34, 14, 1) && goer.steer_align == 90, "steer_goal_bearing_east ([goer.steer_align])")
	for (var/i = 1 to 40)
		goer.steer_last = world.time - world.tick_lag
		goer.steer_goal_bearing()
		goer.steer_update()
	vehicle_offset_probe_assert(goer.steer_angle() == 90 && goer.steer_heading == 90 && goer.steer_goal, "steer_goal_turns_and_holds ([goer.steer_angle()],[goer.steer_heading])")
	go_rider.movement_eastwest = WEST
	goer.steer_last = world.time - world.tick_lag
	goer.steer_update()
	vehicle_offset_probe_assert(!goer.steer_goal, "steer_goal_turn_key_takes_over")
	go_rider.movement_eastwest = null
	goer.steer_to_spot(go_rider, locate(30, 18, 1))
	goer.steer_goal = locate(30, 14, 1)
	vehicle_offset_probe_assert(!goer.steer_goal_bearing() && !goer.steer_goal && isnull(goer.steer_align), "steer_goal_arrives")
	goer.steer_stop()
	qdel(goer)
	qdel(go_rider)

	// A raft paddles by pixels while the key is held, then drifts to a stop.
	for (var/rx = 2 to 20)
		for (var/ry = 37 to 39)
			new /turf/floor/beach/water(locate(rx, ry, 1))
	var/obj/structure/vehicle/raft/R = new(locate(3, 38, 1))
	var/mob/living/human/vehicle_offset_probe_rider/rafter = new(locate(3, 38, 1))
	vehicle_offset_probe_seat(R, rafter)
	rafter.dir = EAST
	rafter.movement_eastwest = EAST
	var/list/raft_start = vehicle_offset_probe_px(R)
	R.processmove(EAST)
	vehicle_offset_probe_assert(R.offset_paddling, "raft_starts_paddling")
	for (var/i = 1 to 30)
		R.vehicle_offset_paddle()
	var/paddled = vehicle_offset_probe_px(R)[1] - raft_start[1]
	vehicle_offset_probe_assert(abs(paddled - 31 * vehicle_offset_speed(R.vehicle_m_delay)) <= 1 && rafter.loc == R.loc && rafter.step_x == R.step_x, "raft_paddles_its_speed ([paddled])")
	rafter.movement_eastwest = null
	var/drift_from = vehicle_offset_probe_px(R)[1]
	var/drift_ticks = 0
	while (R.offset_paddling && drift_ticks < 100)
		R.vehicle_offset_paddle()
		drift_ticks++
	var/drifted = vehicle_offset_probe_px(R)[1] - drift_from
	vehicle_offset_probe_assert(drifted > 0 && drifted <= 16 && !R.offset_coast, "raft_drifts_to_a_stop ([drifted])")
	// Off the water's edge: the raft's own check stops it flush.
	rafter.movement_eastwest = EAST
	R.processmove(EAST)
	for (var/i = 1 to 1500)
		if (!R.offset_paddling)
			break
		R.vehicle_offset_paddle()
	vehicle_offset_probe_assert(R.x == 20 && R.step_x == 0 && !R.offset_paddling, "raft_stops_at_the_shore ([R.x],[R.step_x])")
	vehicle_offset_probe_watched = FALSE
	rafter.dir = WEST
	R.dir = WEST
	var/raft_x = R.x
	R.lastmove = -100
	R.processmove(WEST)
	vehicle_offset_probe_assert(!R.offset_paddling && R.x == raft_x - 1 && !R.step_x, "unwatched_raft_paddles_by_tiles ([R.x],[R.step_x])")
	vehicle_offset_probe_watched = TRUE

	// Free steering (vehicle_free_steer.dm): held turn keys swing a one-tile
	// vehicle round to any heading, tank style, and it rolls along that heading.
	var/obj/structure/vehicle/motorcycle/m125/full/steerer = new(locate(12, 24, 1))
	var/mob/living/human/vehicle_offset_probe_rider/steer_rider = new(locate(12, 24, 1))
	vehicle_offset_probe_seat(steerer, steer_rider)
	steerer.engine.on = TRUE
	steerer.engine.fueltank = steerer.fueltank
	steerer.steer_any_driver = TRUE
	steer_rider.dir = NORTH
	steerer.dir = NORTH
	vehicle_offset_probe_assert(steerer.steer_on() && steerer.steer_angle() == 0, "steer_starts_on_its_facing")
	// Forward and back never turn it.
	steer_rider.movement_northsouth = SOUTH
	steerer.steer_last = world.time - world.tick_lag
	vehicle_offset_probe_assert(!steerer.steer_update() && steerer.steer_angle() == 0, "steer_back_key_does_not_turn")
	steer_rider.movement_northsouth = NORTH
	steer_rider.movement_eastwest = EAST
	steerer.axis.currentspeed = 1
	steerer.vehicle_m_delay = 3
	steerer.moving = TRUE
	var/list/steer_from = vehicle_offset_probe_px(steerer)
	var/turned_part_way = FALSE
	var/turn_ticks = 0
	// Right held: it turns clockwise at its rate until let go.
	while (steerer.steer_angle() < 40 && turn_ticks < 60)
		turn_ticks++
		steerer.steer_last = world.time - world.tick_lag
		steerer.vehicle_offset_tick()
		var/h = steerer.steer_angle()
		if (h > 0 && h < 40)
			turned_part_way = TRUE
		vehicle_offset_probe_assert(steer_rider.loc == steerer.loc && steer_rider.step_x == steerer.step_x && steer_rider.step_y == steerer.step_y, "steer_tick_[turn_ticks]_rider_seated")
	var/turned_to = steerer.steer_angle()
	vehicle_offset_probe_assert(turned_part_way && turned_to >= 40 && turned_to < 60, "steer_turns_while_right_is_held ([turned_to] in [turn_ticks] ticks)")
	steer_rider.movement_eastwest = null
	for (var/i = 1 to 16)
		steerer.steer_last = world.time - world.tick_lag
		steerer.vehicle_offset_tick()
	var/list/steer_to = vehicle_offset_probe_px(steerer)
	vehicle_offset_probe_assert(steerer.steer_angle() == turned_to, "steer_holds_its_heading_when_let_go ([steerer.steer_angle()])")
	vehicle_offset_probe_assert(steer_to[1] > steer_from[1] + 16 && steer_to[2] > steer_from[2] + 16, "steer_rolls_along_the_heading ([steer_to[1] - steer_from[1]],[steer_to[2] - steer_from[2]])")
	vehicle_offset_probe_assert((steerer.dir == NORTH || steerer.dir == EAST) && steer_rider.dir == steerer.dir, "steer_faces_the_nearest_side ([steerer.dir])")
	// A motorcycle is drawn from the side: it leans by a third of the rest (free_steer_tilt).
	var/rest = orbit_heading_delta(dir2angle(steerer.dir), turned_to)
	vehicle_offset_probe_assert(steerer.steer_tilt == round(rest / 3, 1) && abs(steerer.steer_tilt) <= 15, "steer_turns_the_sprite_by_the_rest ([steerer.steer_tilt])")
	// Left held: back anticlockwise.
	steer_rider.movement_eastwest = WEST
	for (var/i = 1 to 2)
		steerer.steer_last = world.time - world.tick_lag
		steerer.steer_update()
	steer_rider.movement_eastwest = null
	vehicle_offset_probe_assert(steerer.steer_angle() < turned_to, "steer_turns_back_while_left_is_held ([steerer.steer_angle()])")
	// Set square on 45 for the seat check.
	steerer.steer_heading = 45
	steerer.steer_float = 45
	steerer.steer_draw()
	// A rider seated off the middle (a saddle lift) turns about it with the sprite.
	steer_rider.pixel_y = 6
	steerer.steer_seat_riders()
	var/list/seat = steerer.offset_mover.carried[steer_rider]
	vehicle_offset_probe_assert(abs(seat[1]) == 2 && seat[2] == 0 && steer_rider.step_x == steerer.step_x + seat[1], "steer_seat_turns_with_the_sprite ([seat[1]],[seat[2]])")
	steer_rider.pixel_y = 0
	steerer.steer_seat_riders()
	// Each tile crossed ran its own step: driver and vehicle face the heading again.
	vehicle_offset_probe_assert(!steerer.steer_facing && steerer.dir == steer_rider.dir, "steer_faces_back_after_each_step")
	// Ctrl and a direction: swing round to that side and square with the grid.
	steer_rider.movement_northsouth = null
	steer_rider.movement_eastwest = null
	steerer.moving = FALSE
	steerer.axis.currentspeed = 0
	for (var/i = 1 to 60)
		steerer.vehicle_offset_tick()
	vehicle_offset_probe_assert(steerer.free_steer_align(steer_rider, EAST), "steer_align_taken")
	for (var/i = 1 to 40)
		steerer.steer_last = world.time - world.tick_lag
		steerer.steer_tick()
		if (steerer.steer_timer)
			deltimer(steerer.steer_timer)
			steerer.steer_timer = null
		if (!isnum(steerer.steer_heading))
			break
	vehicle_offset_probe_assert(!isnum(steerer.steer_heading) && steerer.dir == EAST && !steerer.steer_tilt && !steerer.step_x && !steerer.step_y, "steer_align_squares_on_the_grid ([steerer.steer_heading],[steerer.dir],[steerer.steer_tilt],[steerer.step_x],[steerer.step_y])")
	// Agents and other drivers without a client steer a tile at a time.
	steerer.steer_any_driver = FALSE
	vehicle_offset_probe_assert(!steerer.steer_on(), "steer_only_for_players")
	qdel(steerer)
	qdel(steer_rider)
	// Prototype corner sliding: along a wall at an angle, and easing into a gap.
	vehicle_offset_probe_assert(vehicle_steer_slide, "corner_sliding_on_by_default")
	var/obj/structure/vehicle/motorcycle/m125/full/slider = new(locate(14, 26, 1))
	var/mob/living/human/vehicle_offset_probe_rider/slide_rider = new(locate(14, 26, 1))
	vehicle_offset_probe_seat(slider, slide_rider)
	slider.engine.on = TRUE
	slider.engine.fueltank = slider.fueltank
	slider.steer_any_driver = TRUE
	// Heading 60 faces east: the wall to the north is grazed, not hit head on.
	slider.dir = EAST
	slider.steer_heading = 60
	slide_rider.movement_northsouth = null
	slide_rider.movement_eastwest = null
	for (var/wx = 12 to 22)
		new /obj/structure/vehicle_offset_probe_wall(locate(wx, 28, 1))
	slider.axis.currentspeed = 1
	slider.vehicle_m_delay = 3
	slider.moving = TRUE
	for (var/i = 1 to 40)
		slider.vehicle_offset_tick()
	vehicle_offset_probe_assert(slider.y == 27 && slider.x > 15 && slider.moving && slider.axis.currentspeed == 1, "slide_along_a_wall ([slider.x],[slider.y],[slider.step_x],[slider.step_y],[slider.moving])")
	// On past the wall's end it carries on north-east, never drawn over the wall's last corner.
	var/cut_corner = FALSE
	for (var/i = 1 to 160)
		slider.vehicle_offset_tick()
		var/list/box = vehicle_offset_probe_px(slider)
		if (box[2] + 31 >= 27 * 32 + 32 && box[1] <= 22 * 32 + 31 && box[1] + 31 >= 12 * 32)
			cut_corner = TRUE
	vehicle_offset_probe_assert(!cut_corner && slider.y >= 29 && slider.x > 22, "slide_rounds_the_wall_end_without_cutting_it ([slider.x],[slider.y],[slider.step_x],[slider.step_y],[cut_corner])")
	qdel(slider)
	qdel(slide_rider)
	var/obj/structure/vehicle/motorcycle/m125/full/gapper = new(locate(30, 24, 1))
	var/mob/living/human/vehicle_offset_probe_rider/gap_rider = new(locate(30, 24, 1))
	vehicle_offset_probe_seat(gapper, gap_rider)
	gapper.engine.on = TRUE
	gapper.engine.fueltank = gapper.fueltank
	gapper.steer_any_driver = TRUE
	gapper.dir = NORTH
	gapper.steer_heading = 0
	gap_rider.movement_northsouth = null
	gap_rider.movement_eastwest = null
	gapper.vehicle_offset_mover().ox = 8
	gapper.vehicle_offset_seat()
	new /obj/structure/vehicle_offset_probe_wall(locate(31, 26, 1))
	gapper.axis.currentspeed = 1
	gapper.vehicle_m_delay = 3
	gapper.moving = TRUE
	for (var/i = 1 to 40)
		gapper.vehicle_offset_tick()
	vehicle_offset_probe_assert(gapper.x == 30 && gapper.y > 26 && !gapper.step_x, "slide_eases_into_a_gap ([gapper.x],[gapper.y],[gapper.step_x],[gapper.step_y])")
	qdel(gapper)
	qdel(gap_rider)

	// A carriage with a horse in harness rolls by pixels the way it faces.
	var/obj/structure/vehicle/carriage/coach = new(locate(33, 3, 1))
	coach.facing = NORTH
	coach.apply_shape()
	var/mob/living/simple_animal/horse/nag = new(locate(33, 3, 1))
	coach.hitch(nag)
	var/mob/living/human/vehicle_offset_probe_rider/coachman = new(locate(33, 3, 1))
	vehicle_offset_probe_assert(coach.take_reins(coachman) && coach.driver_ready() && coach.team_pull() > 0, "coach_ready")
	vehicle_offset_probe_assert(coach.vehicle_offset_drives() && coach.vehicle_offset_heading() == NORTH, "coach_rolls_the_way_it_faces")
	var/obj/structure/closet/crate/cart/trailer = new(coach.hitch_turf(coach.facing))
	vehicle_offset_probe_assert(trailer.hitch_to(coach), "coach_cart_hitched")
	coach.gear = 1
	coach.moving = TRUE
	coach.movement_processes = 1
	var/coach_from = vehicle_offset_probe_px(coach)[2]
	for (var/i = 1 to 40)
		coach.movementloop()
		if (coach.step_timer)
			deltimer(coach.step_timer)
			coach.step_timer = null
		vehicle_offset_probe_assert(coachman.loc == coach.loc && nag.loc == coach.loc && coachman.step_y == coach.step_y && nag.step_y == coach.step_y && trailer.step_y == coach.step_y && trailer.loc == coach.hitch_turf(coach.facing), "coach_tick_[i]_rig_together")
	var/coach_rolled = vehicle_offset_probe_px(coach)[2] - coach_from
	vehicle_offset_probe_assert(coach.moving && coach.y > 3 && coach_rolled > 32 && !coach.step_x, "coach_rolls_by_pixels ([coach_rolled],[coach.y],[coach.step_y])")
	vehicle_offset_probe_receipt["coach_px_in_40_ticks"] = coach_rolled
	// A wall across the team's lane stops it before the horse overlaps it.
	var/coach_wall = coach.y + 6
	new /obj/structure/vehicle_offset_probe_wall(locate(33, coach_wall, 1))
	new /obj/structure/vehicle_offset_probe_wall(locate(34, coach_wall, 1))
	for (var/i = 1 to 200)
		if (!coach.moving)
			break
		coach.movementloop()
		if (coach.step_timer)
			deltimer(coach.step_timer)
			coach.step_timer = null
	var/list/coach_cells = coach.cells_at(coach.loc, coach.facing)
	var/turf/wall_cell = locate(33, coach_wall, 1)
	var/turf/last_cell = locate(33, coach_wall - 1, 1)
	vehicle_offset_probe_assert(!coach.moving && coach.step_y == 0 && !(wall_cell in coach_cells) && (last_cell in coach_cells), "coach_stops_flush_before_a_wall ([coach.y],[coach.step_y],[coach.moving])")
	// Turning squares it on its tile first.
	coach.offset_mover.oy = 9
	coach.offset_mover.draw()
	coach.dir = EAST
	coach.updatepassdir()
	vehicle_offset_probe_assert(!coach.step_y && !coachman.step_y, "coach_turn_squares_first")

	// A carriage: one object with 64x96 bounds covers six tiles.
	var/obj/structure/vehicle/carriage/C = new(locate(25, 20, 1))
	var/datum/vehicle_offset/CA = new(C)
	CA.carry(C, TRUE)
	var/list/covered = vehicle_offset_tiles(C)
	vehicle_offset_probe_assert(covered.len == (C.bound_width / 32) * (C.bound_height / 32), "carriage_covers_its_bounds")
	vehicle_offset_probe_assert(CA.tiles_ahead(EAST).len == C.bound_height / 32, "carriage_leading_edge")
	CA.speed_x = 6
	vehicle_offset_probe_drive(CA, C, 8, "carriage_east")
	vehicle_offset_probe_assert(C.loc == locate(27, 20, 1) && C.step_x == -16, "carriage_crossed")
	CA.snap()
	vehicle_offset_probe_receipt["crate_ms_per_pulse"] = vehicle_offset_probe_time(CA, 20000)

	// Walking on a moving deck (settle()): a three-tile deck carries a person,
	// who keeps where they walk, stays filed on the deck and steps off its end.
	var/datum/vehicle_offset/W = new(null)
	for (var/dx = 0 to 2)
		W.carry(new /obj/structure/vehicle_offset_probe_deck(locate(30 + dx, 10, 1)), TRUE)
	var/mob/living/human/vehicle_offset_probe_rider/deckhand = new(locate(31, 10, 1))
	deckhand.human_subtile_enabled = TRUE
	W.carry(deckhand)
	vehicle_offset_probe_assert(vehicle_offset_riders[deckhand] == W, "deckhand_registered")
	W.speed_x = 4
	W.pulse()
	W.pulse()
	vehicle_offset_probe_assert(deckhand.step_x == 8 && deckhand.human_subtile_offset_owned, "deckhand_carried_owns_offset")
	// They walk 5 px east by themselves: the next pulse keeps that walk.
	var/list/walk_from = vehicle_offset_probe_px(deckhand)
	deckhand.step_x += 5
	W.pulse()
	vehicle_offset_probe_assert(vehicle_offset_probe_px(deckhand)[1] - walk_from[1] == 9 && (deckhand in W.carried), "walk_kept_on_moving_deck")
	var/list/own = W.carried[deckhand]
	vehicle_offset_probe_assert(own[1] == 5 && deckhand.loc == locate(31, 10, 1), "walk_is_own_offset")
	// Seated cargo that did not move is not touched by settle().
	vehicle_offset_probe_assert(W.carried.len == 4, "deck_carried")
	// At the bow, past the deck's own front edge as drawn but over its last
	// tile: filed on that deck tile, never on the open tile ahead.
	W.speed_x = 0
	W.ox = 12
	W.draw()
	deckhand.loc = locate(32, 10, 1)
	deckhand.step_x = 12 + 10
	W.pulse()
	vehicle_offset_probe_assert(deckhand.loc == locate(32, 10, 1) && (deckhand in W.carried), "bow_filed_on_deck")
	vehicle_offset_probe_assert(deckhand.step_x == 22 && deckhand.human_subtile_shape(), "bow_offset_kept_and_walkable")
	// A rider at the deck's largest negative offset still has a walkable shape.
	W.ox = -16
	W.carried[deckhand] = list(-16, 0, 0, 0)
	W.draw()
	vehicle_offset_probe_assert(deckhand.step_x == -32 && deckhand.human_subtile_shape(), "deck_rider_negative_shape")
	W.ox = 12
	W.carried[deckhand] = list(10, 0, 0, 0)
	W.draw()
	// Walking off the bow: their centre leaves every deck tile, so they step off.
	deckhand.step_x += 20
	W.pulse()
	vehicle_offset_probe_assert(!(deckhand in W.carried) && !vehicle_offset_riders[deckhand], "walked_off_dropped")
	vehicle_offset_probe_assert(deckhand.loc == locate(33, 10, 1) && deckhand.step_x == 10 && deckhand.step_x >= -16 && deckhand.step_x < 16, "walked_off_refiled_by_centre ([deckhand.x],[deckhand.step_x])")
	vehicle_offset_probe_assert(!deckhand.human_subtile_shape() || deckhand.step_x >= -16, "off_deck_shape_as_land")
	qdel(W)
	vehicle_offset_probe_assert(!vehicle_offset_riders.len || !(locate(/obj/structure/vehicle_offset_probe_deck) in vehicle_offset_riders), "riders_cleared_on_destroy")

	vehicle_offset_probe_whole_tiles()

	// Phase 2 (vehicle_offset_frame.dm): a frame car in gear rolls by pixels,
	// everything aboard on one offset, coasts square out of gear, squares
	// before a turn and stops flush and square before a wall.
	vehicle_offset_probe_watched = TRUE
	var/obj/structure/vehicleparts/axis/A2 = vehicle_offset_probe_car(36, 4)
	var/mob/living/human/vehicle_offset_probe_rider/rider2 = new(locate(36, 5, 1))
	A2.engine.on = TRUE
	vehicle_offset_probe_assert(A2.check_engine(), "frame_car_engine_runs ([A2.get_weight()] of [A2.maxpower])")
	var/list/car2_frames = list()
	for (var/obj/structure/vehicleparts/frame/F in A2.components)
		car2_frames += F
	var/obj/structure/vehicleparts/frame/front2 = car2_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in car2_frames)
		if (F.y > front2.y)
			front2 = F
	A2.currentspeed = 1
	A2.vehicle_m_delay = 3
	A2.moving = TRUE
	vehicle_offset_probe_assert(A2.vehicle_offset_drives() && A2.vehicle_offset_heading() == NORTH, "frame_car_rolls_the_way_it_faces")
	vehicle_offset_probe_watched = FALSE
	A2.offset_mover.watch_checked = -1000
	vehicle_offset_probe_assert(!A2.vehicle_offset_drives(), "frame_car_unwatched_tile_steps")
	vehicle_offset_probe_watched = TRUE
	var/car2_from = vehicle_offset_probe_px(front2)[2]
	var/rider2_from = vehicle_offset_probe_px(rider2)[2]
	// The pace is the tile loop's: one tile per vehicle_m_delay + 1, which the load sets after each tile.
	var/car2_expected = 0
	for (var/i = 1 to 40)
		car2_expected += vehicle_offset_speed(A2.vehicle_m_delay + 1)
		vehicle_offset_probe_assert(A2.vehicle_offset_tick() == world.tick_lag, "frame_car_tick_[i]_every_tick")
		var/same = TRUE
		for (var/obj/structure/vehicleparts/frame/F in car2_frames)
			if (F.step_y != front2.step_y || F.step_x)
				same = FALSE
		vehicle_offset_probe_assert(same && rider2.step_y == front2.step_y && (rider2 in A2.offset_mover.carried) && A2.step_y == front2.step_y, "frame_car_tick_[i]_together")
		vehicle_offset_probe_assert(vehicle_offset_probe_centred(front2), "frame_car_tick_[i]_filed")
	var/car2_rolled = vehicle_offset_probe_px(front2)[2] - car2_from
	vehicle_offset_probe_assert(abs(car2_rolled - car2_expected) <= 1.5 && vehicle_offset_probe_px(rider2)[2] - rider2_from == car2_rolled, "frame_car_rolls_by_pixels ([car2_rolled] of [car2_expected])")
	vehicle_offset_probe_assert(A2.offset_mover.crossings >= 2 && A2.moving, "frame_car_tile_steps_under_the_offset ([A2.offset_mover.crossings])")
	vehicle_offset_probe_assert(rider2.carried_by_vehicle(), "frame_car_rider_makes_no_footsteps")
	vehicle_offset_probe_receipt["frame_car_px_in_40_ticks"] = car2_rolled
	// Out of gear it coasts on and stops square on its tiles.
	A2.moving = FALSE
	A2.currentspeed = 0
	var/car2_coast_from = vehicle_offset_probe_px(front2)[2]
	var/car2_coast_ticks = 0
	vehicle_offset_probe_assert(A2.offset_coast > 0, "frame_car_coasts")
	for (var/i = 1 to 300)
		car2_coast_ticks++
		if (!A2.vehicle_offset_tick())
			break
		vehicle_offset_probe_assert(rider2.carried_by_vehicle(), "frame_car_coast_[i]_no_footsteps")
	var/car2_coasted = vehicle_offset_probe_px(front2)[2] - car2_coast_from
	vehicle_offset_probe_assert(!A2.offset_coast && !front2.step_y && !rider2.step_y && !A2.offset_mover.carried.len && car2_coasted > 0 && car2_coasted <= 32, "frame_car_coasts_square ([car2_coasted] px in [car2_coast_ticks] ticks)")
	vehicle_offset_probe_assert(rider2.loc == locate(36, front2.y - 1, 1) && !rider2.carried_by_vehicle(), "frame_car_parked_rider_walks")
	vehicle_offset_probe_receipt["frame_car_coast_px"] = car2_coasted
	// A turn squares it first.
	A2.currentspeed = 1
	A2.moving = TRUE
	for (var/i = 1 to 3)
		A2.vehicle_offset_tick()
	vehicle_offset_probe_assert(front2.step_y > 0, "frame_car_mid_tile")
	A2.check_corners()
	A2.check_matrix()
	A2.do_matrix(A2.dir, TURN_RIGHT(A2.dir), "right")
	var/squared = TRUE
	for (var/obj/structure/vehicleparts/frame/F in car2_frames)
		if (F.step_x || F.step_y)
			squared = FALSE
	vehicle_offset_probe_assert(squared && !rider2.step_x && !rider2.step_y && A2.offset_coast > 0, "frame_car_turn_squares_first ([A2.dir])")
	if (A2.dir != NORTH)
		A2.check_corners()
		A2.check_matrix()
		A2.do_matrix(A2.dir, TURN_LEFT(A2.dir), "left")
	vehicle_offset_probe_assert(A2.dir == NORTH, "frame_car_turns_back_north")
	// A wall ahead stops it flush and square, and out of gear.
	front2 = car2_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in car2_frames)
		if (F.y > front2.y)
			front2 = F
	var/car2_wall = front2.y + 3
	for (var/obj/structure/vehicleparts/frame/F in car2_frames)
		if (F.y == front2.y)
			new /obj/structure/vehicle_offset_probe_wall(locate(F.x, car2_wall, 1))
	A2.currentspeed = 1
	A2.moving = TRUE
	for (var/i = 1 to 300)
		if (!A2.vehicle_offset_tick())
			break
	vehicle_offset_probe_assert(!A2.moving && !A2.currentspeed && !A2.offset_coast && !front2.step_y && front2.y == car2_wall - 1, "frame_car_stops_flush_before_a_wall ([front2.y],[front2.step_y],[car2_wall])")
	vehicle_offset_probe_assert(!A2.offset_mover.carried.len && !rider2.step_y, "frame_car_crash_lets_go")

	// Frame ships (vehicle_offset_ship.dm): a workshop ship under sail sails by
	// pixels through her own movement loop, a turn ordered between squares waits
	// for the next square (no jump back), and the shore stops her flush and square.
	for (var/x = 4 to 18)
		for (var/y = 12 to 26)
			var/turf/WT = locate(x, y, 1)
			for (var/atom/movable/AM in WT)
				qdel(AM)
			WT.ChangeTurf(/turf/floor/beach/water/deep)
	map.windspeedvar = 3
	var/obj/structure/vehicleparts/axis/ship/S = vehicle_offset_probe_ship(6, 13)
	var/mob/living/human/vehicle_offset_probe_rider/sailor = new(locate(7, 14, 1))
	var/list/ship_frames = list()
	for (var/obj/structure/vehicleparts/frame/F in S.components)
		ship_frames += F
	var/obj/structure/vehicleparts/frame/bow = ship_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in ship_frames)
		if (F.y > bow.y)
			bow = F
	vehicle_offset_probe_assert(S.offset_drive && S.masts.len == 1, "ship_sails_by_pixels ([S.masts.len] masts)")
	S.anchor = FALSE
	for (var/obj/structure/vehicleparts/movement/sail/M in S.masts)
		M.sails_on = TRUE
	S.moving = TRUE
	S.currentspeed = 0
	var/ship_from = vehicle_offset_probe_px(bow)[2]
	var/sailor_from = vehicle_offset_probe_px(sailor)[2]
	var/ship_expected = 0
	for (var/i = 1 to 25)
		S.movement_processes = 0
		vehicle_offset_probe_assert(S.movementloop() && S.movement_processes == 1, "ship_loop_[i]_by_pixels")
		ship_expected += vehicle_offset_speed(S.vehicle_offset_tile_time())
		var/same = TRUE
		for (var/obj/structure/vehicleparts/frame/F in ship_frames)
			if (F.step_y != bow.step_y || F.step_x)
				same = FALSE
		vehicle_offset_probe_assert(same && S.moving && S.currentspeed == 1 && sailor.step_y == bow.step_y && (sailor in S.offset_mover.carried), "ship_loop_[i]_together")
	var/ship_sailed = vehicle_offset_probe_px(bow)[2] - ship_from
	vehicle_offset_probe_assert(ship_sailed > 32 && abs(ship_sailed - ship_expected) <= 1.5 && vehicle_offset_probe_px(sailor)[2] - sailor_from == ship_sailed, "ship_sails_her_pace ([ship_sailed] of [ship_expected], delay [S.vehicle_offset_tile_time()])")
	vehicle_offset_probe_assert(S.offset_mover.crossings >= 1, "ship_tile_steps_under_the_offset ([S.offset_mover.crossings])")
	vehicle_offset_probe_receipt["ship_px_in_60_ticks"] = ship_sailed
	// A turn ordered mid-tile is held: she sails on to the square, never back.
	for (var/i = 1 to 200)
		if (bow.step_y > 2)
			break
		S.movement_processes = 0
		S.movementloop()
	vehicle_offset_probe_assert(bow.step_y > 2, "ship_mid_tile ([bow.step_y])")
	S.check_corners()
	S.check_matrix()
	vehicle_offset_probe_assert(S.do_matrix(S.dir, TURN_RIGHT(S.dir), "right") && S.dir == NORTH && S.offset_turn == "right", "ship_turn_held")
	var/last_py = vehicle_offset_probe_px(bow)[2]
	var/turned_after = 0
	for (var/i = 1 to 200)
		S.movement_processes = 0
		S.movementloop()
		if (S.dir != NORTH)
			turned_after = i
			break
		var/py = vehicle_offset_probe_px(bow)[2]
		vehicle_offset_probe_assert(py >= last_py, "ship_held_turn_[i]_never_backs")
		last_py = py
	var/turned_square = TRUE
	for (var/obj/structure/vehicleparts/frame/F in ship_frames)
		if (F.step_x || F.step_y)
			turned_square = FALSE
	vehicle_offset_probe_assert(turned_after && S.dir == EAST && !S.offset_turn && S.moving, "ship_comes_about_at_the_square ([turned_after] ticks)")
	vehicle_offset_probe_assert(turned_square || S.offset_mover.ox > 0, "ship_turn_had_no_jump")
	// Sand ahead: she stops flush and square, the crew let go.
	var/obj/structure/vehicleparts/frame/east_bow = ship_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in ship_frames)
		if (F.x > east_bow.x)
			east_bow = F
	var/shore = east_bow.x + 3
	for (var/y = 12 to 26)
		var/turf/ST = locate(shore, y, 1)
		ST.ChangeTurf(/turf/floor/beach/sand)
	for (var/i = 1 to 600)
		S.movement_processes = 0
		S.movementloop()
		if (!S.moving && !S.offset_coast && (!S.offset_mover || !S.offset_mover.carried.len))
			break
	vehicle_offset_probe_assert(!S.moving && !east_bow.step_x && east_bow.x == shore - 1 && !sailor.step_x, "ship_stops_flush_at_the_shore ([east_bow.x],[east_bow.step_x],[shore])")
	S.movement_processes = 0

	// Aircraft (vehicle_offset_air.dm): a light plane taxis by pixels at her
	// own pace, takes off from a runway square on her tiles, flies by pixels on
	// the open-air level and holds her course square at the edge of the world.
	// She flies in the sky storey of the level she took off from (aircraft_surface_flight.dm).
	for (var/x = 41 to 60)
		for (var/y = 1 to 40)
			new /turf/sky/building(locate(x, y, 2))
	for (var/x = 44 to 47)
		for (var/y = 1 to 39)
			new /obj/covers/roads/modern/runway(locate(x, y, 1))
	// The open air drops what nothing holds: the checks below mean something.
	var/obj/item/stack/rods/sky_drop = new(locate(60, 40, 2))
	sky_drop.forceMove(locate(59, 40, 2))
	vehicle_offset_probe_assert(sky_drop.z == 1, "air_open_air_drops_loose_things ([multiz_level_below(2)], [sky_drop.z])")
	qdel(sky_drop)
	var/obj/structure/vehicleparts/axis/aircraft/P = build_light_plane(locate(44, 34, 1))
	vehicle_offset_probe_assert(istype(P) && P.dir == SOUTH && P.offset_drive, "air_plane_built ([P ? P.dir : 0])")
	// A hand-built plane's controls stand on her front left section's tile
	// (vehicle_assembly.dm), not inside it as a hangar-built one's do.
	P.forceMove(get_turf(P))
	vehicle_offset_probe_assert(isturf(P.loc), "air_plane_controls_on_the_tile_as_hand_built")
	var/obj/structure/engine/internal/PE = P.engine
	PE.fueltank.reagents.add_reagent(PE.fuels[1], 100, safety = TRUE)
	PE.on = TRUE
	var/list/plane_frames = P.frames()
	var/obj/structure/vehicleparts/frame/nose = plane_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in plane_frames)
		if (F.y < nose.y)
			nose = F
	var/obj/structure/vehicleparts/frame/seat_frame = plane_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in plane_frames)
		if (F.y > seat_frame.y)
			seat_frame = F
	var/mob/living/human/vehicle_offset_probe_rider/flyer = new(get_turf(seat_frame))
	P.moving = TRUE
	P.currentspeed = 1
	P.vehicle_m_delay = P.get_speed()
	vehicle_offset_probe_assert(P.vehicle_offset_drives() && P.vehicle_offset_tile_time() == P.aircraft_step_delay(), "air_taxi_drives_at_her_pace ([P.vehicle_offset_drives()] [isturf(P.loc)] [P.transforming_vehicle] [P.tow_out] [P.tow_in] [P.vehicle_offset_tile_time()] [P.aircraft_step_delay()])")
	var/standing_weight = P.get_weight()
	var/mid_steps = 0
	var/mid_weight = 0
	var/taxi_from = vehicle_offset_probe_px(nose)[2]
	var/taxi_expected = 0
	for (var/i = 1 to 30)
		taxi_expected += vehicle_offset_speed(P.aircraft_step_delay())
		P.movement_processes = 0
		P.movementloop()
		var/same = TRUE
		for (var/obj/structure/vehicleparts/frame/F in plane_frames)
			if (F.step_y != nose.step_y || F.step_x)
				same = FALSE
		vehicle_offset_probe_assert(same && P.movement_processes == 1 && flyer.step_y == nose.step_y && (flyer in P.offset_mover.carried), "air_taxi_[i]_together")
		vehicle_offset_probe_assert(vehicle_offset_probe_centred(nose), "air_taxi_[i]_filed")
		if (nose.step_y)
			mid_steps++
			mid_weight = max(mid_weight, P.get_weight())
	// Mid-step her frames overlap the next tiles; each part still counts once.
	vehicle_offset_probe_assert(mid_steps && mid_weight == standing_weight, "air_weighs_the_same_mid_step ([mid_weight] against [standing_weight], [mid_steps] mid-step ticks)")
	var/taxied = taxi_from - vehicle_offset_probe_px(nose)[2]
	vehicle_offset_probe_assert(taxied > 32 && abs(taxied - taxi_expected) <= 1.5 && !P.airborne(), "air_taxis_by_pixels ([taxied] of [taxi_expected])")
	vehicle_offset_probe_assert(P.offset_mover.crossings >= 1 && !P.runway_roll, "air_slow_taxi_builds_no_roll ([P.offset_mover.crossings], [P.runway_roll])")
	vehicle_offset_probe_receipt["plane_taxi_px_in_30_ticks"] = taxied
	// Full throttle down the runway: each tile step counts towards her roll,
	// and the lift-off takes everything aboard into the sky storey, in step.
	P.currentspeed = P.speeds
	P.vehicle_m_delay = P.get_speed()
	var/rolled_ticks = 0
	var/max_roll = 0
	for (var/i = 1 to 600)
		P.movement_processes = 0
		P.movementloop()
		rolled_ticks = i
		max_roll = max(max_roll, P.runway_roll)
		if (P.airborne())
			break
	var/up_together = TRUE
	for (var/obj/structure/vehicleparts/frame/F in plane_frames)
		if (F.step_x || F.step_y != nose.step_y || F.z != 1 || !aloft_aboard(F))
			up_together = FALSE
	vehicle_offset_probe_assert(P.airborne() && max_roll >= P.takeoff_roll - 1, "air_takes_off_after_her_roll ([rolled_ticks] ticks, roll [max_roll] of [P.takeoff_roll])")
	vehicle_offset_probe_assert(up_together && flyer.z == 1 && flyer.step_y == nose.step_y && storey_of(flyer) == storey_of(nose) && storey_of(nose), "air_lifts_off_in_one_piece ([nose.step_y], [flyer.step_y], [flyer.z], [storey_of(flyer)])")
	// In the air she flies by pixels at her flight pace, crew aboard.
	// A hand-built plane lists her engine and tank before some of her frames:
	// carry her parts in that order so a part steps out ahead of its frame.
	P.components -= plane_frames
	P.components += plane_frames
	var/obj/structure/vehicleparts/frame/nose_engine_frame = locate(/obj/structure/vehicleparts/frame) in get_turf(PE)
	vehicle_offset_probe_assert(nose_engine_frame && get_turf(PE.fueltank) == get_turf(PE), "air_engine_and_tank_on_the_nose")
	var/fly_from = vehicle_offset_probe_px(nose)[2]
	var/fly_expected = 0
	for (var/i = 1 to 20)
		fly_expected += vehicle_offset_speed(P.aircraft_step_delay())
		P.movement_processes = 0
		P.movementloop()
		var/same = TRUE
		for (var/obj/structure/vehicleparts/frame/F in plane_frames)
			if (F.step_y != nose.step_y || F.step_x)
				same = FALSE
		vehicle_offset_probe_assert(same && P.airborne() && flyer.step_y == nose.step_y && (flyer in P.offset_mover.carried), "air_flight_[i]_together")
		// Her engine and its tank keep their places on her nose, tick by tick.
		var/obj/tank = PE.fueltank
		vehicle_offset_probe_assert(PE.loc == nose_engine_frame.loc && tank.loc == nose_engine_frame.loc && PE.step_y == nose.step_y && tank.step_y == nose.step_y, "air_flight_[i]_engine_and_tank_in_place ([PE.x - nose_engine_frame.x],[PE.y - nose_engine_frame.y] [tank.x - nose_engine_frame.x],[tank.y - nose_engine_frame.y] [PE.step_y]/[tank.step_y]/[nose.step_y])")
	var/flown = fly_from - vehicle_offset_probe_px(nose)[2]
	vehicle_offset_probe_assert(flown > 32 && abs(flown - fly_expected) <= 2 && flyer.z == 1 && aloft_aboard(flyer), "air_flies_by_pixels ([flown] of [fly_expected])")
	vehicle_offset_probe_receipt["plane_flight_px_in_20_ticks"] = flown
	// She banks round on whole tiles mid-flight and flies on in one piece.
	for (var/turn_way in list("left", "right"))
		var/newdir = turn_way == "left" ? TURN_LEFT(P.dir) : TURN_RIGHT(P.dir)
		var/turned = P.do_matrix(P.dir, newdir, turn_way)
		var/broken = vehicle_offset_probe_plane_whole(P, flyer)
		vehicle_offset_probe_assert(turned && P.dir == newdir && !broken && P.airborne(), "air_banks_[turn_way]_in_one_piece ([turned] [broken])")
		for (var/i = 1 to 12)
			P.movement_processes = 0
			P.movementloop()
		P.vehicle_offset_square()
		broken = vehicle_offset_probe_plane_whole(P, flyer)
		vehicle_offset_probe_assert(!broken && P.airborne(), "air_flies_on_after_banking_[turn_way] ([broken])")
	// Every part keeps to the sky storey through each tile step: none is left on the ground.
	var/aloft_whole = P.flight_z() == 1 && aloft_aboard(PE) && aloft_aboard(PE.fueltank) && aloft_aboard(flyer)
	for (var/obj/structure/vehicleparts/frame/F in plane_frames)
		if (F.z != 1 || !aloft_aboard(F) || !(F in P.components))
			aloft_whole = FALSE
	var/left_marked = 0
	for (var/turf/T in block(locate(41, 1, 1), locate(60, 40, 1)))
		if (T.vehicle_transforming)
			left_marked++
	vehicle_offset_probe_assert(aloft_whole && !left_marked, "air_flight_keeps_every_part_aloft ([P.flight_z()],[PE.z],[PE.fueltank.z],[flyer.z],[left_marked])")
	// At the edge of the world the step is refused: she holds course, square, still flying.
	var/held_delay = 0
	for (var/i = 1 to 600)
		if (P.edge_blocked)
			break
		P.movement_processes = 0
		P.movementloop()
	if (P.edge_blocked)
		P.movement_processes = 0
		held_delay = P.vehicle_offset_tick()
	vehicle_offset_probe_assert(P.edge_blocked && P.moving && P.airborne() && nose.y == 1 && !nose.step_y && held_delay == P.aircraft_step_delay(), "air_edge_holds_course_square ([nose.y],[nose.step_y],[held_delay])")
	// Held at the edge she stays in one piece, then turns back and flies off it.
	for (var/i = 1 to 30)
		P.movement_processes = 0
		P.movementloop()
	var/edge_broken = vehicle_offset_probe_plane_whole(P, flyer)
	vehicle_offset_probe_assert(!edge_broken && P.airborne(), "air_held_at_the_edge_in_one_piece ([edge_broken])")
	for (var/turn_back = 1 to 2)
		var/back_turned = P.do_matrix(P.dir, TURN_LEFT(P.dir), "left")
		edge_broken = vehicle_offset_probe_plane_whole(P, flyer)
		vehicle_offset_probe_assert(back_turned && !edge_broken, "air_turns_back_at_the_edge_[turn_back] ([back_turned] [edge_broken])")
		for (var/i = 1 to 12)
			P.movement_processes = 0
			P.movementloop()
		P.vehicle_offset_square()
		edge_broken = vehicle_offset_probe_plane_whole(P, flyer)
		vehicle_offset_probe_assert(!edge_broken && P.airborne(), "air_flies_off_the_edge_[turn_back] ([edge_broken]) dir [P.dir] at [P.corners[2] ? "[P.corners[2].x],[P.corners[2].y]" : "?"]")
	// The black ring wall round a bounded flight level is an edge too: flying
	// into it she holds square and whole, as at the end of the map.
	for (var/x = 41 to 60)
		new /turf/wall/indestructable/black(locate(x, 40, 1))
	if (P.dir != NORTH)
		P.do_matrix(P.dir, TURN_LEFT(P.dir), "left")
	P.edge_blocked = FALSE
	for (var/i = 1 to 900)
		if (P.edge_blocked)
			break
		P.movement_processes = 0
		P.movementloop()
	for (var/i = 1 to 30)
		P.movement_processes = 0
		P.movementloop()
	var/wall_broken = vehicle_offset_probe_plane_whole(P, flyer)
	var/wall_offset = 0
	for (var/obj/structure/vehicleparts/frame/F in P.frames())
		wall_offset = max(wall_offset, abs(F.step_x) + abs(F.step_y))
	vehicle_offset_probe_assert(P.dir == NORTH && P.edge_blocked && !wall_broken && !wall_offset && P.airborne(), "air_held_at_the_black_wall_in_one_piece ([P.dir] [P.edge_blocked] [wall_broken] [wall_offset])")
	P.movement_processes = 0
	P.moving = FALSE

	// A hand-built 3x3 plane (aircraft_assembly.dm), as players build them for
	// Powered Flight: her controls stand on her front left section's tile with
	// the fuel tank, she takes off, banks round three times and flies along the
	// black wall, in one piece the whole way.
	for (var/x = 44 to 46)
		for (var/y = 30 to 32)
			new /obj/structure/vehicleparts/frame/car/aircraft/section(locate(x, y, 1))
	new /obj/structure/engine/internal/gasoline/premade/v6/aircraft(locate(45, 30, 1))
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small/HT = new(locate(46, 30, 1))
	for (var/list/HC in list(list(44, 30), list(46, 30), list(44, 32), list(46, 32)))
		new /obj/structure/vehicleparts/movement(locate(HC[1], HC[2], 1))
	new /obj/structure/bed/chair/drivers/aircraft/loose(locate(45, 31, 1))
	var/obj/structure/vehicleparts/axis/aircraft/airframe/HP = new(locate(46, 32, 1))
	var/assembled = HP.assemble(SOUTH)
	vehicle_offset_probe_assert(isnull(assembled) && HP.hand_built && HP.frames().len == 9 && isturf(HP.loc), "hand_plane_assembled ([assembled])")
	var/obj/structure/engine/internal/HE = HP.engine
	HT.reagents.add_reagent(HE.fuels[1], 100, safety = TRUE)
	HP.engine.on = TRUE
	var/mob/living/human/vehicle_offset_probe_rider/hand_pilot = new(locate(45, 31, 1))
	var/hand_broken = vehicle_offset_probe_plane_whole(HP, hand_pilot)
	vehicle_offset_probe_assert(!hand_broken && HP.engine.fueltank == HT, "hand_plane_whole_on_the_runway ([hand_broken])")
	HP.moving = TRUE
	HP.currentspeed = HP.speeds
	HP.vehicle_m_delay = HP.get_speed()
	for (var/i = 1 to 900)
		HP.movement_processes = 0
		HP.movementloop()
		if (HP.airborne())
			break
	hand_broken = vehicle_offset_probe_plane_whole(HP, hand_pilot)
	vehicle_offset_probe_assert(HP.airborne() && !hand_broken, "hand_plane_takes_off_whole ([HP.airborne()] [hand_broken])")
	var/logged_before = HP.lone_move_logged
	for (var/leg = 1 to 4)
		for (var/i = 1 to 40)
			HP.movement_processes = 0
			HP.movementloop()
		HP.vehicle_offset_square()
		hand_broken = vehicle_offset_probe_plane_whole(HP, hand_pilot)
		vehicle_offset_probe_assert(!hand_broken && HP.airborne(), "hand_plane_leg_[leg]_whole ([hand_broken]) dir [HP.dir] at [HP.x],[HP.y]")
		if (leg < 4)
			var/hand_heading = TURN_LEFT(HP.dir)
			// The fixture's clock stands at 0: let the column turn now.
			HP.wheel.lastdirchange = world.time - 1
			var/hand_turned = HP.wheel.turndir(null, "left")
			hand_broken = vehicle_offset_probe_plane_whole(HP, hand_pilot)
			vehicle_offset_probe_assert(hand_turned && HP.dir == hand_heading && !hand_broken, "hand_plane_turn_[leg]_whole ([hand_turned] [hand_broken]) dir [HP.dir]")
	// Her own moves never count as a part moving on its own; a section shoved
	// off her alone in flight is logged (aircraft_integrity.dm).
	vehicle_offset_probe_assert(HP.lone_move_logged == logged_before, "hand_plane_flight_logs_no_lone_move ([HP.lone_move_logged] [logged_before])")
	var/obj/structure/vehicleparts/frame/stray = HP.corners[4]
	var/turf/stray_from = get_turf(stray)
	stray.forceMove(get_step(stray_from, EAST))
	vehicle_offset_probe_assert(HP.lone_move_logged == world.time, "hand_plane_lone_section_move_is_logged ([HP.lone_move_logged])")
	stray.forceMove(stray_from)
	HP.moving = FALSE

	// A pedal airship aloft pedals along by pixels; sinking to the ground squares it first.
	var/obj/structure/vehicle/bicycle/airship/blimp = new(locate(52, 10, 2))
	var/mob/living/human/vehicle_offset_probe_rider/aeronaut = new(locate(52, 10, 2))
	vehicle_offset_probe_seat(blimp, aeronaut)
	blimp.set_aloft(TRUE)
	aeronaut.dir = EAST
	vehicle_offset_probe_assert(blimp.offset_drive && blimp.rider_ready() && blimp.vehicle_offset_drives(), "airship_pedals_by_pixels_when_near")
	blimp.moving = TRUE
	blimp.movement_processes = 1
	var/list/blimp_start = vehicle_offset_probe_px(blimp)
	var/blimp_offset_seen = FALSE
	for (var/i = 1 to 20)
		blimp.movementloop()
		if (blimp.pedal_timer)
			deltimer(blimp.pedal_timer)
			blimp.pedal_timer = null
		if (blimp.step_x)
			blimp_offset_seen = TRUE
		vehicle_offset_probe_assert(aeronaut.loc == blimp.loc && aeronaut.step_x == blimp.step_x && blimp.z == 2, "airship_tick_[i]_rider_seated")
	var/blimp_pedalled = vehicle_offset_probe_px(blimp)[1] - blimp_start[1]
	vehicle_offset_probe_assert(blimp.moving && blimp_offset_seen && blimp_pedalled > 0, "airship_pedals_aloft_by_pixels ([blimp_pedalled],[blimp.x],[blimp.step_x])")
	vehicle_offset_probe_receipt["airship_px_in_20_ticks"] = blimp_pedalled
	blimp.stopmovementloop()
	if (!blimp.step_x)
		blimp.offset_mover.ox = 7
		blimp.offset_mover.draw()
	blimp.float_to(locate(blimp.x, blimp.y, 1))
	vehicle_offset_probe_assert(blimp.z == 1 && !blimp.step_x && !aeronaut.step_x && aeronaut.loc == blimp.loc, "airship_sinks_square")
	blimp.set_aloft(FALSE)

	// Free steering for frame vehicles (vehicle_free_steer_frame.dm): held
	// turn keys swing a car to any heading; it rolls along it, drawn turned by
	// a third of the rest; past 45 degrees the body makes its quarter turn.
	vehicle_offset_probe_watched = TRUE
	var/obj/structure/vehicleparts/axis/FS = vehicle_offset_probe_car(28, 29)
	var/mob/living/human/vehicle_offset_probe_rider/fs_driver = new(locate(29, 29, 1))
	FS.engine.on = TRUE
	FS.driver = fs_driver
	FS.steer_any_driver = TRUE
	vehicle_offset_probe_assert(FS.steer_on() && FS.steer_angle() == 0 && FS.dir == NORTH, "frame_steer_starts_on_its_facing")
	vehicle_offset_probe_assert(FS.engine.dir == NORTH && FS.engine.pixel_x == 16, "frame_engine_faces_the_car_once_built ([FS.engine.dir],[FS.engine.pixel_x])")
	var/list/fs_frames = list()
	for (var/obj/structure/vehicleparts/frame/F in FS.components)
		fs_frames += F
	var/obj/structure/vehicleparts/frame/fs_front = fs_frames[1]
	for (var/obj/structure/vehicleparts/frame/F in fs_frames)
		if (F.y > fs_front.y)
			fs_front = F
	// Standing still, a wheeled car does not turn.
	fs_driver.movement_eastwest = EAST
	FS.steer_last = world.time - world.tick_lag
	vehicle_offset_probe_assert(!FS.steer_update() && FS.steer_angle() == 0, "frame_steer_wheels_turn_only_rolling")
	FS.currentspeed = 1
	FS.vehicle_m_delay = 3
	FS.moving = TRUE
	var/list/fs_from = vehicle_offset_probe_px(fs_front)
	var/fs_ticks = 0
	while (FS.steer_angle() < 30 && fs_ticks < 80)
		fs_ticks++
		FS.steer_last = world.time - world.tick_lag
		FS.vehicle_offset_tick()
	var/fs_heading = FS.steer_angle()
	vehicle_offset_probe_assert(fs_heading >= 30 && fs_heading <= 45 && FS.dir == NORTH, "frame_steer_turns_while_right_is_held ([fs_heading] in [fs_ticks] ticks, [FS.dir])")
	vehicle_offset_probe_assert(FS.steer_tilt == round(fs_heading / 3, 1) && FS.steer_drawn && fs_front.transform.b != 0, "frame_steer_draws_the_body_turned ([FS.steer_tilt])")
	var/obj/structure/engine/fs_engine = FS.engine
	var/mob/living/fs_rider_body = fs_driver
	// The engine is drawn half a tile over: that offset turns with the body, so it stays on its floor.
	var/fs_ex = fs_engine.x * 32 + fs_engine.step_x + fs_engine.pixel_x
	var/fs_ey = fs_engine.y * 32 + fs_engine.step_y + fs_engine.pixel_y
	var/obj/structure/vehicleparts/frame/fs_floor = locate(/obj/structure/vehicleparts/frame) in get_step(fs_engine.loc, EAST)
	var/fs_fx = fs_floor.x * 32 + fs_floor.step_x + fs_floor.pixel_x
	var/fs_fy = fs_floor.y * 32 + fs_floor.step_y + fs_floor.pixel_y
	var/obj/structure/vehicleparts/frame/fs_floor2 = locate(/obj/structure/vehicleparts/frame) in fs_engine.loc
	var/fs_mx = (fs_fx + fs_floor2.x * 32 + fs_floor2.step_x + fs_floor2.pixel_x) / 2
	var/fs_my = (fs_fy + fs_floor2.y * 32 + fs_floor2.step_y + fs_floor2.pixel_y) / 2
	vehicle_offset_probe_assert(abs(fs_ex - fs_mx) <= 1.5 && abs(fs_ey - fs_my) <= 1.5, "frame_steer_engine_stays_between_its_floor_tiles ([fs_ex - fs_mx],[fs_ey - fs_my])")
	vehicle_offset_probe_assert(fs_engine && fs_engine.transform.b != 0 && abs(fs_rider_body.transform.b - fs_engine.transform.b) < 0.001, "frame_steer_engine_and_rider_turn_with_the_floor ([fs_engine ? fs_engine.transform.b : "none"],[fs_rider_body.transform.b])")
	fs_driver.movement_eastwest = null
	for (var/i = 1 to 30)
		FS.steer_last = world.time - world.tick_lag
		FS.vehicle_offset_tick()
	var/list/fs_to = vehicle_offset_probe_px(fs_front)
	vehicle_offset_probe_assert(FS.steer_angle() == fs_heading && fs_to[1] > fs_from[1] + 8 && fs_to[2] > fs_from[2] + 16, "frame_steer_rolls_along_the_heading ([fs_to[1] - fs_from[1]],[fs_to[2] - fs_from[2]])")
	var/fs_together = TRUE
	for (var/obj/structure/vehicleparts/frame/F in fs_frames)
		if (F.step_x != fs_front.step_x || F.step_y != fs_front.step_y)
			fs_together = FALSE
	vehicle_offset_probe_assert(fs_together, "frame_steer_frames_roll_together")
	// Each tile step faces the parts the step's way (do_move); they face back after.
	var/fs_faced = ""
	for (var/obj/fs_part in FS.components)
		if (fs_part.dir != FS.dir)
			fs_faced += "[fs_part.type]:[fs_part.dir] "
	vehicle_offset_probe_assert(fs_to[1] - fs_from[1] >= 16 && !length(fs_faced), "frame_steer_parts_keep_facing_after_side_steps ([fs_to[1] - fs_from[1]] [fs_faced])")
	// On past 45 degrees: the body makes its quarter turn.
	fs_driver.movement_eastwest = EAST
	fs_ticks = 0
	while (FS.dir == NORTH && fs_ticks < 80)
		fs_ticks++
		FS.steer_last = world.time - world.tick_lag
		FS.vehicle_offset_tick()
	vehicle_offset_probe_assert(FS.dir == EAST && FS.steer_angle() > 45 && FS.steer_angle() < 70, "frame_steer_quarter_turn_past_45 ([FS.dir],[FS.steer_angle()],[fs_ticks])")
	fs_driver.movement_eastwest = null
	// The quarter turn's swing draws the body until it ends, and the fixture's clock stands still: end it here.
	FS.steer_swing_until = 0
	FS.steer_settles = FALSE
	// Ctrl and a direction: back round to east and into line with its tiles.
	vehicle_offset_probe_assert(FS.free_steer_align(fs_driver, EAST), "frame_steer_align_taken")
	for (var/i = 1 to 120)
		FS.steer_last = world.time - world.tick_lag
		FS.vehicle_offset_tick()
		if (!isnum(FS.steer_heading))
			break
	var/fs_square = TRUE
	for (var/obj/structure/vehicleparts/frame/F in fs_frames)
		if (F.pixel_x || F.pixel_y || F.transform.b)
			fs_square = FALSE
	vehicle_offset_probe_assert(!isnum(FS.steer_heading) && FS.dir == EAST && !FS.steer_tilt && fs_square && !FS.offset_mover.oy, "frame_steer_align_squares_into_line ([FS.steer_heading],[FS.dir],[FS.steer_tilt],[FS.offset_mover.oy])")
	// Ctrl+click from the driver's seat: head for that spot (vehicle_steer_goal.dm).
	var/list/fs_mid = FS.steer_goal_middle()
	var/turf/fs_spot = locate(round(fs_mid[1] / 32) + 6, round(fs_mid[2] / 32) + 6, FS.z)
	vehicle_offset_probe_assert(!FS.steer_to_spot(fs_driver, get_turf(fs_front)), "frame_steer_goal_not_on_its_own_frames")
	vehicle_offset_probe_assert(FS.steer_to_spot(fs_driver, fs_spot) && FS.steer_goal == fs_spot && abs(orbit_heading_delta(45, FS.steer_align)) <= 6, "frame_steer_goal_taken ([FS.steer_align])")
	for (var/i = 1 to 20)
		FS.steer_last = world.time - world.tick_lag
		FS.vehicle_offset_tick()
	vehicle_offset_probe_assert(FS.steer_goal == fs_spot && FS.steer_angle() < 90 && FS.steer_angle() > 20, "frame_steer_goal_turns_towards_it ([FS.steer_angle()])")
	fs_driver.movement_eastwest = WEST
	FS.steer_last = world.time - world.tick_lag
	FS.steer_update()
	fs_driver.movement_eastwest = null
	vehicle_offset_probe_assert(isnull(FS.steer_goal), "frame_steer_goal_turn_key_takes_over")
	FS.steer_to_spot(fs_driver, fs_spot)
	FS.steer_goal = get_turf(fs_front)
	vehicle_offset_probe_assert(isnull(FS.steer_goal_bearing()) && isnull(FS.steer_goal) && isnull(FS.steer_align), "frame_steer_goal_arrives")
	// Agents and drivers without a client keep quarter turns.
	fs_driver.movement_eastwest = EAST
	FS.steer_last = world.time - world.tick_lag
	FS.vehicle_offset_tick()
	FS.steer_any_driver = FALSE
	vehicle_offset_probe_assert(!FS.steer_on(), "frame_steer_only_for_players")
	FS.vehicle_offset_tick()
	vehicle_offset_probe_assert(!isnum(FS.steer_heading) && !FS.steer_drawn, "frame_steer_squares_when_off")
	vehicle_offset_probe_assert(!FS.engine.transform.b && FS.engine.transform.a == 1, "frame_steer_engine_squares_with_the_floor")
	fs_driver.movement_eastwest = null
	FS.moving = FALSE
	FS.currentspeed = 0
	for (var/i = 1 to 60)
		if (!FS.vehicle_offset_tick())
			break

	// An axis on another frame than the front-left one (a factory jeep facing
	// north, a hand-built axis dropped on any frame): the quarter turn is laid
	// out from the front-left frame, so no frame is left behind (axis.dm do_matrix).
	var/obj/structure/vehicleparts/axis/OA = vehicle_offset_probe_car(52, 20)
	var/turf/oa_back_right = locate(53, 20, 1)
	OA.persistence_set_loc(oa_back_right)
	for (var/oa_turn = 1 to 4)
		var/oa_from = OA.dir
		var/oa_turned = OA.do_matrix(oa_from, TURN_RIGHT(oa_from), "right", null)
		var/list/oa_tiles = list()
		var/oa_minx = 1000
		var/oa_miny = 1000
		var/oa_maxx = 0
		var/oa_maxy = 0
		var/oa_frames = 0
		for (var/obj/structure/vehicleparts/frame/F in OA.components)
			var/turf/T = get_turf(F)
			oa_frames++
			oa_tiles[T] = TRUE
			oa_minx = min(oa_minx, T.x)
			oa_miny = min(oa_miny, T.y)
			oa_maxx = max(oa_maxx, T.x)
			oa_maxy = max(oa_maxy, T.y)
		vehicle_offset_probe_assert(oa_turned && oa_tiles.len == oa_frames && (oa_maxx - oa_minx + 1) * (oa_maxy - oa_miny + 1) == oa_frames, "frame_turn_whole_with_axis_off_front_left_[oa_turn] ([oa_turned] [oa_maxx - oa_minx + 1]x[oa_maxy - oa_miny + 1] for [oa_frames])")
	// The workshop puts the axis on the front-left corner turf whatever way it faces.
	var/obj/structure/car_workshop/FW = new(locate(51, 24, 1))
	var/obj/effects/premadevehicles/asno/piccolino/FBP = new(null, TRUE)
	var/obj/structure/vehicleparts/axis/FJ = FW.assemble_layout(FBP, 3)
	qdel(FBP)
	qdel(FW)
	vehicle_offset_probe_assert(FJ && isturf(FJ.loc) && get_turf(FJ) == get_turf(FJ.corners[2]), "workshop_axis_on_front_left_turf")

	// Corner sliding for frame vehicles (vehicle_free_steer_frame.dm): at
	// heading 40 a car meets a wall ahead, slides east along it without a
	// crash, and carries on north past its end without cutting the corner.
	var/obj/structure/vehicleparts/axis/CS = vehicle_offset_probe_car(40, 15)
	var/mob/living/human/vehicle_offset_probe_rider/cs_driver = new(locate(41, 15, 1))
	CS.engine.on = TRUE
	CS.driver = cs_driver
	CS.steer_any_driver = TRUE
	for (var/wx = 36 to 44)
		new /obj/structure/vehicle_offset_probe_wall(locate(wx, 19, 1))
	CS.steer_heading = 40
	CS.steer_float = 40
	CS.currentspeed = 1
	CS.vehicle_m_delay = 3
	CS.moving = TRUE
	var/list/cs_frames = list()
	for (var/obj/structure/vehicleparts/frame/F in CS.components)
		cs_frames += F
	var/cs_cut = FALSE
	var/cs_slid = FALSE
	var/cs_ticks = 0
	for (cs_ticks = 1 to 400)
		CS.steer_last = world.time - world.tick_lag
		CS.vehicle_offset_tick()
		if (!CS.moving)
			break
		var/cs_top = 0
		var/cs_left = 999
		for (var/obj/structure/vehicleparts/frame/F in cs_frames)
			var/list/box = vehicle_offset_probe_px(F)
			cs_top = max(cs_top, F.y)
			cs_left = min(cs_left, F.x)
			if (box[2] + 31 >= 19 * 32 && box[2] <= 19 * 32 + 31 && box[1] + 31 >= 36 * 32 && box[1] <= 44 * 32 + 31)
				cs_cut = TRUE
		if (cs_top == 18 && cs_left >= 43)
			cs_slid = TRUE
		if (cs_top >= 21)
			break
	var/cs_report = "[CS.x],[CS.y],[CS.moving],[CS.steer_angle()],[cs_ticks]"
	vehicle_offset_probe_assert(cs_slid, "frame_slide_along_a_wall ([cs_report])")
	vehicle_offset_probe_assert(CS.moving && CS.currentspeed == 1 && CS.x >= 45 && CS.y >= 19 && !cs_cut, "frame_slide_rounds_the_wall_end_without_cutting_it ([cs_report],[cs_cut])")
	// Turned off, the same car stops at the wall.
	vehicle_steer_slide = FALSE
	CS.steer_heading = 40
	CS.steer_float = 40
	for (var/wx = CS.x - 1 to CS.x + 3)
		new /obj/structure/vehicle_offset_probe_wall(locate(wx, CS.y + 5, 1))
	for (cs_ticks = 1 to 200)
		CS.steer_last = world.time - world.tick_lag
		CS.vehicle_offset_tick()
		if (!CS.moving)
			break
	vehicle_steer_slide = TRUE
	vehicle_offset_probe_assert(!CS.moving, "frame_slide_off_stops_at_the_wall ([CS.x],[CS.y],[cs_ticks])")
	CS.currentspeed = 0
	for (var/i = 1 to 60)
		if (!CS.vehicle_offset_tick())
			break

	// A hull-sized load: 1000 things on one offset, for the ship and train budget.
	var/datum/vehicle_offset/H = new(null)
	for (var/i = 0 to 999)
		H.carry(new /obj/structure/vehicle_offset_probe_crate(locate(1 + (i % 40), 30 + round(i / 400), 1)))
	vehicle_offset_probe_assert(H.carried.len == 1000, "hull_load")
	vehicle_offset_probe_receipt["hull_1000_ms_per_pulse"] = vehicle_offset_probe_time(H, 2000)

// Things that move a whole tile at a time on a deck under way: they stand square on her, not up to half a tile beside their tile.
/proc/vehicle_offset_probe_whole_tiles()
	var/datum/vehicle_offset/D = new(null)
	for (var/dx = 0 to 2)
		D.carry(new /obj/structure/vehicle_offset_probe_deck(locate(30 + dx, 14, 1)), TRUE)
	var/mob/living/human/vehicle_offset_probe_rider/passenger = new(locate(31, 14, 1))
	passenger.human_subtile_enabled = TRUE
	var/obj/structure/bed/chair/seat = new(locate(31, 14, 1))
	var/obj/structure/closet/crate/crate = new(locate(30, 14, 1))
	var/mob/living/human/vehicle_offset_probe_rider/upstairs = new(locate(30, 14, 1))
	for (var/atom/movable/A in list(passenger, seat, crate, upstairs))
		D.carry(A)
	D.speed_x = 4
	D.pulse()
	D.pulse()
	D.pulse()
	// Walked part way over the tile, then sat down on it.
	passenger.step_x += 6
	D.pulse()
	var/sat = seat.buckle_mob(passenger)
	// Dragged a tile along the deck.
	crate.forceMove(locate(31, 14, 1))
	crate.step_x = 0
	// A step up on her loft.
	upstairs.loft_glide_to(locate(31, 14, 1), 0)
	D.speed_x = 0
	D.pulse()
	vehicle_offset_probe_assert(D.ox, "whole_tiles_deck_moved ([D.ox])")
	vehicle_offset_probe_assert(sat && passenger.step_x == D.ox && crate.step_x == D.ox && upstairs.step_x == D.ox, "whole_tile_moves_stand_square (deck [D.ox], seat [seat.step_x], sitter [passenger.step_x], crate [crate.step_x], upstairs [upstairs.step_x])")
	D.snap()
	vehicle_offset_probe_assert(!passenger.step_x && !crate.step_x && !upstairs.step_x, "whole_tile_moves_end_square")
	for (var/atom/movable/A in D.carried.Copy())
		qdel(A)
	qdel(D)

/world/New()
	OpenPort("none")
	var/error = null
	try
		vehicle_offset_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	vehicle_offset_probe_receipt["checks"] = vehicle_offset_probe_checks
	vehicle_offset_probe_receipt["error"] = error
	vehicle_offset_probe_receipt["byond_build"] = byond_build
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(vehicle_offset_probe_receipt), "receipt.json")
	del(world)
