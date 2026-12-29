// Human-powered ground transport. Keep fuel, engine and crash damage out of it.
// Ground bikes are registered on construction/restore and removed on deletion.
// Recovery can check uniqueness without sweeping all atoms in the loaded world.
var/global/list/region_edge_bikes

/// Returns the ratio of carried_weight to the carrying capacity of a rider with the given strength.
/proc/bicycle_load_ratio(carried_weight, strength)
	var/capacity = max(1, (((strength - 1) / 2) + 1) * 59)
	return max(0, carried_weight) / capacity

/// Returns the bicycle step delay for load_ratio, clamped between fastest and slowest.
/proc/bicycle_step_delay(load_ratio, fastest = 1.8, slowest = 6)
	return Clamp(fastest * (1 + max(0, load_ratio)), fastest, slowest)

/// Returns the stamina cost of one bicycle step for load_ratio.
/proc/bicycle_step_cost(load_ratio)
	return Clamp(0.5 + max(0, load_ratio) * 0.5, 0.5, 2)

// Natural ground (grass, dirt, sand, snowfields) is slower than built floors
// and roads, and lying snow drags further.
/// Returns step_delay adjusted for rough or snowy ground.
/proc/bicycle_ground_delay(step_delay, rough, snowy)
	if (rough)
		step_delay *= 1.25
	if (snowy)
		step_delay += 1
	return step_delay

// Coasting downhill is free. Rough ground and each level climbed cost more.
/// Returns step_cost adjusted for rough ground and climbing the given number of levels.
/proc/bicycle_ground_cost(step_cost, rough, levels)
	if (levels < 0)
		return 0
	if (rough)
		step_cost *= 1.25
	return step_cost + levels * 0.5

// Include worn items, pockets, holsters and nested bags. Guns and magazines
// already include their ammunition in get_weight(), so do not count it twice.
/// Returns the total weight of the items in container, counting nested contents.
/proc/bicycle_carried_weight(atom/container)
	var/total = 0
	for (var/obj/item/I in container.contents)
		total += max(0, I.get_weight())
		if (istype(I, /obj/item/weapon/gun/projectile) || istype(I, /obj/item/ammo_magazine))
			continue
		total += bicycle_carried_weight(I)
	return total

/obj/item/vehicleparts/wheel/handle/bicycle
	name = "bicycle handlebars"
	icon = 'icons/obj/vehicles/bicycle.dmi'
	icon_state = "bicycle_handlebars"
	desc = "Use to start or stop pedaling. The secondary action brakes. Direction keys steer."
	weight = 0

/obj/item/vehicleparts/wheel/handle/bicycle/attack_self(mob/living/human/H)
	if (istype(origin, /obj/structure/vehicle/bicycle))
		var/obj/structure/vehicle/bicycle/B = origin
		if (H != B.driver || loc != H)
			return
		if (B.moving)
			B.stopmovementloop()
			to_chat(H, SPAN_NOTICE("You stop pedaling."))
		else if (B.rider_ready())
			B.startmovementloop()
			if (B.moving)
				to_chat(H, SPAN_NOTICE("You start pedaling. Use direction keys to steer and the secondary action to brake."))

/obj/item/vehicleparts/wheel/handle/bicycle/secondary_attack_self(mob/living/human/H)
	if (istype(origin, /obj/structure/vehicle/bicycle))
		var/obj/structure/vehicle/bicycle/B = origin
		if (H == B.driver && loc == H)
			B.secondary_control(H)

/obj/structure/vehicle/bicycle
	name = "pedal bicycle"
	desc = "A pedal-powered bicycle. It is quickest on roads and built floors, and a heavy load slows it down and tires you sooner. Drag yourself onto it, use the handlebars to pedal, and use their secondary action to brake."
	icon = 'icons/obj/vehicles/bicycle.dmi'
	icon_state = "bicycle"
	density = TRUE
	wheeled = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	vehicle_m_delay = 1.8
	mobcapacity = 1
	storagecapacity = 0
	var/tmp/pedal_timer = null
	var/tmp/pedal_safety_timer = null
	var/tmp/pedal_next_move = 0
	var/tmp/pedal_busy = FALSE
	var/tmp/glaze_warn_at = 0
	var/tmp/skid_cooldown = 0
	// Handlebars, crank and nearest wheel, drawn in front of the rider.
	var/tmp/image/rider_overlay = null
	var/overlay_state = "bicycle_overlay"
	var/control_type = /obj/item/vehicleparts/wheel/handle/bicycle
	// Deciseconds per tile with no load, and the slowest a load can make it.
	var/pedal_fastest = 1.8
	var/pedal_slowest = 6
	// Pixels a seated rider is drawn above the ground, so the hips rest on the
	// saddle and the feet on the pedals (tests/pedal_bicycle/sprites.py).
	var/rider_lift = 6
	// Saved scalar, also carried in land travel records. Not a runtime ref.
	var/region_crossing_id = null

// The handlebars' secondary action.
/// Brakes the bicycle for rider H, stopping its movement.
/obj/structure/vehicle/bicycle/proc/secondary_control(mob/living/human/H)
	stopmovementloop()
	to_chat(H, SPAN_NOTICE("You brake."))

/obj/structure/vehicle/bicycle/update_overlay()
	if (!rider_overlay)
		rider_overlay = image(icon, overlay_state)
		rider_overlay.layer = MOB_LAYER + 2.1
	overlays -= rider_overlay
	if (driver)
		overlays += rider_overlay
		driver.pixel_y = rider_lift

// What the next tile does to a step: list(rough, snowy, levels climbed).
/// Returns a list of whether the step from start to target is rough, snowy, and its step levels.
/obj/structure/vehicle/bicycle/proc/ground_ahead(turf/start, turf/target)
	var/rough = !target.terrain_smoothed()
	var/snowy = target.has_snow_cover() && !target.terrain_floor_covered()
	return list(rough, snowy, terrain_step_levels(start, target))

// Hills: the walking slope rule.
/// Returns the movement delay for the slope from start to target at the given interval.
/obj/structure/vehicle/bicycle/proc/slope_delay(turf/start, turf/target, interval)
	var/delta = terrain_slope_delay(start, target, interval)
	var/gmult = vehicle_glaze_delay_mult(target, FALSE)
	if (gmult > 1)
		delta += interval * (gmult - 1)
	return delta

/obj/structure/vehicle/bicycle/New()
	..()
	// Saved controls are restored with their holder and cyclic origin link.
	// Creating a second set here would leave duplicate handlebars after load.
	if (!persistence_saved_atom_construction)
		dwheel = new control_type(src)
		SET_LAZY_ON(dwheel, origin, src)

/obj/structure/vehicle/bicycle/on_runtime_spawn()
	..()
	ensure_region_crossing_id()

/// Returns the region crossing id for this bicycle, creating it if allowed, or null.
/obj/structure/vehicle/bicycle/proc/ensure_region_crossing_id()
	if (!region_edge_bike_ok(type))
		return null
	if (!region_edge_bikes)
		region_edge_bikes = list()
	region_edge_bikes |= src
	if (!region_edge_bike_id_valid(region_crossing_id))
		region_crossing_id = md5("bicycle|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return region_crossing_id

/obj/structure/vehicle/bicycle/persistence_restore_finished()
	..()
	// Legacy saves gain an ID for a future checkpoint, not the old journal ID.
	ensure_region_crossing_id()
	stopmovementloop()
	update_overlay()
	if (!istype(dwheel, control_type))
		dwheel = new control_type(src)
	SET_LAZY_ON(dwheel, origin, src)
	if (!pedal_safety_timer)
		safety_check()

/obj/structure/vehicle/bicycle/safety_check()
	pedal_safety_timer = null
	if (gcDestroyed || persistence_saved_atom_construction)
		return
	if (driver && (driver.loc != loc || driver.buckled != src || driver.driver_vehicle != src))
		unbuckle_mob()
	else if (moving && !rider_ready())
		stopmovementloop()
	release_stale_ride_glides()
	pedal_safety_timer = addtimer(CALLBACK(src, PROC_REF(safety_check)), 20, TIMER_STOPPABLE)

/obj/structure/vehicle/bicycle/controls_released(mob/living/human/H)
	stopmovementloop()

/// Returns TRUE when the rider is able to keep pedalling.
/obj/structure/vehicle/bicycle/proc/rider_ready()
	// ssd_check() lets agent-run bodies ride; a disconnected player stops.
	if (!driver || driver.ssd_check() || driver.stat != CONSCIOUS || health <= 0 || !isturf(loc) || anchored)
		return FALSE
	if (driver.driver_vehicle != src || !driver.driver || driver.buckled != src || driver.loc != loc || !(driver in ontop))
		return FALSE
	if (persistence_input_frozen(driver.client) || driver.incapacitated(INCAPACITATION_DISABLED|INCAPACITATION_RESTRAINED) || driver.legcuffed)
		return FALSE
	if (!dwheel || dwheel.loc != driver || (driver.l_hand != dwheel && driver.r_hand != dwheel))
		return FALSE
	for (var/part in list("l_leg", "r_leg", "l_foot", "r_foot"))
		var/obj/item/organ/external/E = driver.get_organ(part)
		if (!E || E.is_stump())
			return FALSE
	return TRUE

/obj/structure/vehicle/bicycle/MouseDrop_T(atom/A, mob/living/human/user)
	if (A != user || !istype(user) || driver || ontop.len || user.driver || user.buckled || user.anchored || !user.Adjacent(src) || user.incapacitated())
		return
	if (!do_after(user, 20, src))
		return
	// Another rider, restraint or movement may have changed during the wait.
	if (driver || ontop.len || user.driver || user.buckled || user.anchored || !user.Adjacent(src) || user.incapacitated())
		return
	if (!user.put_in_active_hand(dwheel) && !user.put_in_inactive_hand(dwheel))
		to_chat(user, SPAN_WARNING("You need a free hand for the handlebars."))
		return
	user.stop_pulling()
	user.forceMove(get_turf(src))
	if (!buckle_mob(user))
		user.remove_from_mob(dwheel)
		dwheel.forceMove(src)
		return
	SET_LAZY(driver, user)
	user.driver = TRUE
	SET_LAZY_ON(user, driver_vehicle, src)
	ontop += user
	update_overlay()
	update_icon()
	user.visible_message(SPAN_NOTICE("[user] gets on \the [src]."), SPAN_NOTICE("You get on \the [src]. [mount_hint()]"))

/// Returns the hint text shown to riders about pedalling and dismounting.
/obj/structure/vehicle/bicycle/proc/mount_hint()
	return "Use the handlebars to pedal; click the bicycle to get off."

/obj/structure/vehicle/bicycle/startmovementloop()
	if (moving || pedal_busy || !rider_ready())
		return
	moving = TRUE
	movement_processes = 1
	// Retain the paid interval across rapid brake/start clicks, but never
	// bank time spent stopped.
	pedal_next_move = max(pedal_next_move, world.time)
	pedal_timer = addtimer(CALLBACK(src, PROC_REF(movementloop)), max(world.tick_lag, pedal_next_move - world.time), TIMER_STOPPABLE)

/obj/structure/vehicle/bicycle/movementloop()
	pedal_timer = null
	if (!moving || pedal_busy || !rider_ready())
		stopmovementloop()
		return
	pedal_busy = TRUE
	var/success = FALSE
	try
		success = do_move(driver.dir)
	catch (var/exception/E)
		pedal_busy = FALSE
		stopmovementloop()
		throw E
	pedal_busy = FALSE
	if (!success || !moving)
		stopmovementloop()
		return
	pedal_timer = addtimer(CALLBACK(src, PROC_REF(movementloop)), max(world.tick_lag, pedal_next_move - world.time), TIMER_STOPPABLE)

/obj/structure/vehicle/bicycle/stopmovementloop()
	moving = FALSE
	movement_processes = 0
	if (pedal_timer)
		deltimer(pedal_timer)
		pedal_timer = null
	release_carriage_glides()

/obj/structure/vehicle/bicycle/do_vehicle_check()
	if (!rider_ready())
		return FALSE
	var/turf/T = get_step(src, driver.dir)
	if (!istype(T, /turf/floor) || T.density || istype(T, /turf/floor/broken_floor))
		return FALSE
	// No buoyancy: water needs a real, non-dense bridge/cover.
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench/flooded))
		var/bridged = FALSE
		for (var/obj/covers/C in T)
			if (!C.density)
				bridged = TRUE
		if (!bridged)
			return FALSE
	var/area/A = get_area(T)
	if (map && A && map.caribbean_blocking_area_types.Find(A.type))
		if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			return FALSE
	if (map && map.check_caribbean_block(driver, T))
		return FALSE
	glaze_skid_check(T)
	return TRUE

/// Warns the rider on black ice and performs a safe-checked 1-tile lateral skid at speed.
/obj/structure/vehicle/bicycle/proc/glaze_skid_check(turf/T)
	if (!driver || !T || vehicle_glaze_traction(T, FALSE) != "glaze")
		return FALSE
	if (world.time >= glaze_warn_at)
		glaze_warn_at = world.time + 80
		to_chat(driver, SPAN_WARNING("Black ice! Your tyres slip beneath \the [name]."))
	if (vehicle_m_delay > 2.4 || world.time < skid_cooldown || !prob(VEHICLE_GLAZE_SKID_CHANCE))
		return FALSE
	var/side_dir = pick(turn(driver.dir, 90), turn(driver.dir, -90))
	var/turf/ST = get_turf(src)
	var/turf/DT = get_step(ST, side_dir)
	if (!DT || DT.x <= 1 || DT.x >= world.maxx || DT.y <= 1 || DT.y >= world.maxy)
		return FALSE
	if (!istype(DT, /turf/floor) || DT.density || istype(DT, /turf/floor/broken_floor) || is_open_water(DT))
		return FALSE
	if (canal_step_blocked(ST, DT))
		return FALSE
	var/area/A = get_area(DT)
	if (map && A && map.caribbean_blocking_area_types.Find(A.type) && !map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
		return FALSE
	if (map && map.check_caribbean_block(driver, DT))
		return FALSE
	for (var/obj/O in storey_contents(DT, src))
		if (O.density)
			return FALSE
	if (map && map.terrain_height_file && abs(terrain_height_at(DT) - terrain_height_at(ST)) > 1)
		return FALSE
	skid_cooldown = world.time + 50
	var/rider_dense = driver.density
	driver.density = FALSE
	var/moved = Move(DT, side_dir)
	if (!QDELETED(driver))
		driver.density = rider_dense
	if (moved && loc == DT)
		driver.forceMove(DT)
		visible_message(SPAN_WARNING("\The [name] skids sideways on the black ice!"))
		return TRUE
	return FALSE

/obj/structure/vehicle/bicycle/do_move(m_dir = null, interval = null)
	if (!moving || world.time < pedal_next_move || !rider_ready() || !(m_dir in cardinal) || m_dir != driver.dir)
		return FALSE
	var/mob/living/human/H = driver
	var/turf/start = get_turf(src)
	var/turf/target = get_step(src, m_dir)
	if ((!target || target == start) && H.region_edge_step(m_dir, TRUE))
		return FALSE
	if (!do_vehicle_check())
		return FALSE
	var/list/ground = ground_ahead(start, target)
	var/load_ratio = bicycle_load_ratio(bicycle_carried_weight(H), H.getStatCoeff("strength"))
	var/cost = bicycle_ground_cost(bicycle_step_cost(load_ratio), ground[1], ground[3])
	if (H.getStat("stamina") < cost)
		to_chat(H, SPAN_WARNING("You are too tired to keep pedaling."))
		return FALSE
	interval = bicycle_ground_delay(bicycle_step_delay(load_ratio, pedal_fastest, pedal_slowest), ground[1], ground[2])
	// Hills: slower uphill, a little quicker coasting down.
	interval = Clamp(interval + slope_delay(start, target, interval), 1, max(10, pedal_slowest))
	// Worn wheels slow it; a worn chain slips (craft/vehicle_upkeep.dm).
	interval *= upkeep_pace_factor()
	if (chain_slips())
		to_chat(H, SPAN_WARNING("The chain of \the [src] slips and you stop. Work some oil into it."))
		return FALSE
	vehicle_m_delay = interval
	// Timers land on whole server ticks. Keep to the schedule while it is less
	// than one step behind, so late ticks do not stretch the average pace.
	var/due = pedal_next_move
	if (due < world.time - interval)
		due = world.time
	pedal_next_move = due + interval
	var/datum/carriage_glide_lease/lease = claim_ride_glides(m_dir, interval)
	// Native Move honors borders, doors, covers, mobs and turf collision.
	// Do not use legacy forceMove to drive through them or inflict engine damage.
	// The rider rides along at the bicycle's pixel offset: steering at an angle
	// it can reach over the next row or column, and must not block its own bicycle.
	var/rider_dense = H.density
	H.density = FALSE
	var/moved = Move(target, m_dir)
	if (!QDELETED(H))
		H.density = rider_dense
	if (!moved || loc != target)
		lease.release()
		to_chat(H, SPAN_WARNING("Something is in the way. You stop pedaling."))
		return FALSE
	if (gcDestroyed || !H || driver != H || H.loc != start || H.buckled != src)
		lease.release()
		return FALSE
	H.stats["stamina"][1] = max(0, H.stats["stamina"][1] - cost)
	H.forceMove(target)
	for (var/atom/movable/member in lease.members)
		member.carriage_glide_step = null
	update_icon()
	upkeep_step(start)
	return H && driver == H && H.loc == loc && H.buckled == src

/obj/structure/vehicle/bicycle/unbuckle_mob()
	stopmovementloop()
	if (driver)
		var/mob/living/human/H = driver
		if (dwheel && dwheel.loc == H)
			H.remove_from_mob(dwheel)
			dwheel.forceMove(src)
		H.driver = FALSE
		SET_LAZY_ON(H, driver_vehicle, null)
		ontop -= H
		SET_LAZY(driver, null)
		H.pixel_y = 0
		update_overlay()
	return ..()

/obj/structure/vehicle/bicycle/Destroy()
	if (region_edge_bikes)
		region_edge_bikes -= src
	unbuckle_mob()
	if (pedal_safety_timer)
		deltimer(pedal_safety_timer)
		pedal_safety_timer = null
	return ..()

/obj/structure/vehicle/bicycle/persistence_runtime_var(key)
	return key == "pedal_safety_timer" || key == "pedal_timer" || key == "pedal_next_move" || key == "pedal_busy" || key == "glaze_warn_at" || key == "skid_cooldown" || key == "rider_overlay" || key == "moving" || key == "movement_processes" || ..()
