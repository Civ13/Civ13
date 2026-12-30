/obj/structure/vehicle
	name = "vehicle"
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	desc = "A vehicle."
	icon_state = "motorcycle"
	var/list/ontop = list()
	var/list/ontop_o = list()
	LAZY_VAR(/mob/living/human, driver)
	var/lastmove = 0
	var/vehicle_m_delay = 15
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flammable = FALSE
	can_buckle = TRUE
	buckle_lying = FALSE
	var/wheeled = FALSE
	var/obj/item/vehicleparts/wheel/dwheel = null // owned
	var/moving = FALSE
	var/movement_processes = 0
	var/obj/structure/engine/internal/engine = null // carried
	var/obj/structure/vehicleparts/axis/axis = null // owned
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/fueltank = null // carried
	health = 100
	var/customcolor = "#FFFFFF"
	var/sails = FALSE
	var/sails_on = FALSE

	var/mobcapacity = 1
	var/storagecapacity = 0

	var/leave_time = 5

	mouse_drop_zone = TRUE

/obj/structure/vehicle/proc/check_sails()
	return
/obj/structure/vehicle/proc/updatepassdir()
	return
/obj/structure/vehicle/proc/do_color()
	return

/obj/structure/vehicle/proc/processmove(var/m_dir = null)
	if (!m_dir)
		return
	else
		if (do_vehicle_check() && lastmove+vehicle_m_delay <= world.time)
			do_move(m_dir)
			lastmove = world.time

/obj/structure/vehicle/proc/do_vehicle_check() //check if the vehicle can move.
	return TRUE

/obj/structure/vehicle/proc/update_overlay() //for the vehicles that have overlays (i.e. motorcycles)
	return

/obj/structure/vehicle/proc/check_engine()
	return

/obj/structure/vehicle/proc/do_move(var/m_dir = null, interval = null)
	// Riders and cargo glide with the vehicle for this leg (see the leases below).
	var/datum/carriage_glide_lease/lease = claim_ride_glides(m_dir, interval)
	try
		for (var/mob/living/ML in ontop)
			ML.forceMove(get_step(src, m_dir))
		for (var/obj/O in ontop_o)
			O.forceMove(get_step(src, m_dir))
			O.dir = dir
		var/turf/upkeep_start = loc
		forceMove(get_step(src, m_dir))
		update_icon()
		if (loc != upkeep_start)
			upkeep_step(upkeep_start)
			// Each tile ridden costs fuel (vehicle_fuel.dm).
			burn_drive_fuel()
	catch (var/exception/E)
		lease.release()
		throw E
	for (var/atom/movable/A in lease.members)
		A.carriage_glide_step = null
	return

/obj/structure/vehicle/update_icon()
	if (driver)
		var/was = dir
		dir = driver.dir
		buckle_dir = dir
		turn_swing_facing(was) // craft/turn_swing.dm
	..()
/obj/structure/vehicle/proc/running_sound()
	if (engine)
		if (engine.on)
			playsound(loc, engine.running_snd, 65, FALSE)
			spawn(27)
				running_sound()
				return
//ok so, there seems to be a lot of bugs whenre people fall off or get thrown out of vehicles and stay on them. So we add a regular check.
/obj/structure/vehicle/proc/safety_check()
	if (!src)
		return
	// The headlamp follows the engine even if it stalls while parked.
	if (light_range && engine && !engine.on)
		set_light(0)
	release_stale_ride_glides()
	if (driver)
		if (!(driver in range(2,src)))
			driver.release_carriage_glide()
			ontop -= driver
			driver.pixel_x = 0
			driver.pixel_y = 0
			driver.driver = FALSE
			unbuckle_mob()
			SET_LAZY_ON(driver, driver_vehicle, null)
			if (wheeled)
				if (driver.l_hand == dwheel)
					driver.remove_from_mob(dwheel)
					dwheel.forceMove(src)
					driver.l_hand = null
				else if (driver.r_hand == dwheel)
					driver.remove_from_mob(dwheel)
					dwheel.forceMove(src)
					driver.r_hand = null
			driver.update_icons()
			SET_LAZY(driver, null)
			update_overlay()
			update_icon()
	spawn(20)
		safety_check()

/obj/structure/vehicle/New()
	..()
	safety_check()

// The constructor leaves the controls alone during a load: they come back with the save.
/obj/structure/vehicle/persistence_restore_finished()
	..()
	if (dwheel && !dwheel.origin)
		SET_LAZY_ON(dwheel, origin, src)

/// Gives an engine of cc its rated power and fuel use again: loads used to size it once more each time, leaving it weaker and weaker.
/obj/structure/vehicle/proc/restore_engine_rating(cc)
	if (!engine || engine.enginesize != cc)
		return
	engine.maxpower = initial(engine.maxpower) * (cc / 1000)
	engine.fuelefficiency = initial(engine.fuelefficiency) * (cc / 1000)

/obj/structure/vehicle/proc/can_paddle_unpowered()
	return FALSE

/obj/structure/vehicle/proc/has_sleek_hull()
	return FALSE

/obj/structure/vehicle/proc/water_step_factor(turf/T)
	return 1.0

/obj/structure/vehicle/proc/driver_active_at_controls()
	return driver && !driver.stat && !driver.inducedSSD && !(driver.ckey && driver.ssd_check())

/obj/structure/vehicle/proc/update_step_delay()
	return

/obj/structure/vehicle/proc/has_free_hand_or_paddle(mob/living/human/M)
	return M && (!M.l_hand || !M.r_hand || istype(M.l_hand, /obj/item/weapon/paddle) || istype(M.r_hand, /obj/item/weapon/paddle))

/obj/structure/vehicle/proc/second_crew_paddler()
	if (!driver)
		return null
	for (var/mob/living/human/M in ontop)
		if (M == driver || M.stat != CONSCIOUS || M.incapacitated() || M.lying || M.loc != loc)
			continue
		if (!has_free_hand_or_paddle(M))
			continue
		if (M.stats && islist(M.stats["stamina"]) && M.stats["stamina"][1] < OAR_MIN_STAMINA)
			continue
		return M
	return null

////////MOVEMENT LOOP/////////
/obj/structure/vehicle/proc/startmovementloop()
	moving = TRUE
	movementloop()

/obj/structure/vehicle/proc/movementloop()
	if (moving && driver && !movement_processes)
		if (!driver_active_at_controls())
			moving = FALSE
			if (axis)
				axis.currentspeed = 0
			controls_released(driver)
			return
		movement_processes++
		var/interval = null
		if (do_vehicle_check() && (!axis || axis.currentspeed > 0))
			update_step_delay()
			interval = vehicle_m_delay + 1
			do_move(driver.dir, interval)
		else
			if (axis)
				axis.currentspeed = 0
			moving = FALSE
		spawn(vehicle_m_delay + 1)
			movement_processes--
			movementloop()
			return
	else
		return

/obj/structure/vehicle/proc/stopmovementloop()
	moving = FALSE
	if (axis)
		axis.currentspeed = 0
	return

/obj/structure/vehicle/MouseDrop_T(atom/A, mob/living/human/user)
	if (istype(A, /mob/living/human))
		var/mob/living/human/M = A
		if (M.anchored == FALSE && M.driver == FALSE && !(M in ontop) && ontop.len < mobcapacity)
			user.visible_message(SPAN_NOTICE("[M] starts getting on \the [src]..."), SPAN_NOTICE("You start getting on \the [src]..."))
			if (do_after(M, 40, src))
				if (QDELETED(src) || QDELETED(M) || M.anchored || M.driver || (M in ontop) || ontop.len >= mobcapacity)
					return
				user.visible_message(SPAN_NOTICE("[M] sucessfully climbs onto \the [src]."), SPAN_NOTICE("You sucessfully climb onto \the [src]."))
				M.plane = GAME_PLANE
				M.forceMove(get_turf(src))
				M.settle_on_tile()
				if (!driver)
					if (wheeled)
						if (M.put_in_active_hand(dwheel) == FALSE)
							to_chat(M, "Your hands are full!")
							return

					M.driver = TRUE
					SET_LAZY_ON(M, driver_vehicle, src)
					SET_LAZY(driver, M)
					buckle_mob(driver)
					ontop += M
				else
					ontop += M
				update_overlay()
				update_icon()
				return
	else if (istype(A, /obj/structure) && storagecapacity >= 1)
		if (src == A)
			return
		var/obj/structure/O = A
		if (O != src && ontop_o.len < storagecapacity && !(O.anchored) && !(O in ontop_o))
			user.visible_message(SPAN_NOTICE("[user] starts putting \the [O] on \the [src]..."), SPAN_NOTICE("You start putting \the [O] on \the [src]..."))
			if (do_after(user, 40, src) && !QDELETED(O) && !O.anchored && !(O in ontop_o) && ontop_o.len < storagecapacity)
				if (!O.persistence_set_loc(get_turf(src))) return FALSE
				user.visible_message(SPAN_NOTICE("[user] sucessfully puts \the [O] on \the [src]."), SPAN_NOTICE("You sucessfully put \the [O] on \the [src]."))
				O.pixel_x = pixel_x + 16
				O.pixel_y = pixel_y + 16
				ontop_o += O
				O.anchored = TRUE
				O.density = FALSE
				O.dir = dir
				if (istype(O, /obj/structure/cannon))
					O.x = x
					O.y = y
					O.pixel_x = pixel_x
					O.pixel_y = pixel_y
				update_overlay()
				update_icon()
				return

/obj/structure/vehicle/attack_hand(mob/living/human/user as mob)
	if (retake_controls(user))
		return
	if ((user in ontop))
		user.visible_message(SPAN_NOTICE("[user] start leaving \the [src]..."), SPAN_NOTICE("You start getting off \the [src]..."))
		if (do_after(user, leave_time, src))
			user.visible_message(SPAN_NOTICE("[user] sucessfully leaves \the [src]."), SPAN_NOTICE("You leave \the [src]."))
			user.release_carriage_glide()
			ontop -= user
			user.pixel_x = 0
			user.pixel_y = 0
			if (user == driver)
				user.driver = FALSE
				unbuckle_mob()
				SET_LAZY_ON(user, driver_vehicle, null)
				SET_LAZY(driver, null)
				if (wheeled)
					if (user.l_hand == dwheel)
						user.remove_from_mob(dwheel)
						dwheel.forceMove(src)
						user.l_hand = null
					else if (user.r_hand == dwheel)
						user.remove_from_mob(dwheel)
						dwheel.forceMove(src)
						user.r_hand = null
					user.update_icons()
			update_overlay()
			update_icon()
			return
	else if (ontop_o.len > 0)
		for (var/obj/O in ontop_o)
			if (do_after(user, 15, src))
				if (!O.persistence_set_loc(get_turf(user))) return FALSE
				O.anchored = FALSE
				if (initial(O.density))
					O.density = TRUE
				O.release_carriage_glide()
				ontop_o -= O
				O.pixel_x = 0
				O.pixel_y = 0
				user.visible_message(SPAN_NOTICE("[user] takes \the [O] from \the [src]."), SPAN_NOTICE("You take \the [O] from \the [src]."))
		return

/obj/structure/vehicle/attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
	// Wheels, chains, frames, tanks and harness (craft/vehicle_upkeep.dm).
	if (upkeep_attackby(W, user))
		return TRUE
	if (istype(W, /obj/item/vehicleparts/wheel))
		if ((user in ontop))
			if (user == driver && engine)
				if (engine.on)
					engine.on = FALSE
					engine.power_off_connections()
					engine.currentspeed = 0
					engine.currentpower = 0
					to_chat(user, "You turn off the engine.")
					set_light(0)
					playsound(loc, engine.ending_snd, 65, FALSE, 2)
					return

			user.visible_message("<div class='notice'>[user] start leaving \the [src]...</div>","<div class='notice'>You start leaving \the [src]...</div>")
			if (do_after(user, leave_time, src))
				user.visible_message("<div class='notice'>[user] sucessfully leaves \the [src].</div>","<div class='notice'>You leave \the [src].</div>")
				user.release_carriage_glide()
				ontop -= user
				user.pixel_x = 0
				user.pixel_y = 0
				if (user == driver)
					user.driver = FALSE
					unbuckle_mob()
					SET_LAZY_ON(user, driver_vehicle, null)
					SET_LAZY(driver, null)
					if (wheeled)
						if (user.l_hand == dwheel)
							user.remove_from_mob(dwheel)
							dwheel.forceMove(src)
							user.l_hand = null
						else if (user.r_hand == dwheel)
							user.remove_from_mob(dwheel)
							dwheel.forceMove(src)
							user.r_hand = null
				update_overlay()
				update_icon()
				return
	else
		..()
///////////////////////////////////////////////////////
/obj/structure/vehicle/raft
	name = "raft"
	desc = "A simple wood raft. Can be used to cross water."
	icon = 'icons/obj/vehicles/raft.dmi'
	icon_state = "raft"
	anchored = FALSE
	density = FALSE
	opacity = FALSE
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	wheeled = FALSE
	vehicle_m_delay = 1.8
	mobcapacity = 2
	health = 50

/obj/structure/vehicle/raft/can_paddle_unpowered()
	return TRUE

/obj/structure/vehicle/raft/water_step_factor(turf/T)
	if (!istype(T))
		return 1.0
	if (istype(T, /turf/floor/trench/flooded))
		return 1.1
	if (istype(T, /turf/floor/beach/water/deep))
		return has_sleek_hull() ? 0.95 : 1.05
	return 1.0

/obj/structure/vehicle/raft/update_step_delay()
	if (driver)
		vehicle_m_delay = effective_step_delay(driver.dir)

/obj/structure/vehicle/raft/proc/can_travel_open_sea()
	return FALSE

/obj/structure/vehicle/raft/do_vehicle_check()
	if (!driver || swamped_refusal())
		return FALSE
	if (boat_moored_refusal())
		return FALSE
	var/turf/DT = get_turf(get_step(src,driver.dir))
	// Against a linked edge she goes on across (naval/strait_boats.dm).
	if (!DT && strait_edge_reached())
		return FALSE
	if (!DT)
		return FALSE
	if (canal_step_blocked(get_turf(src), DT))
		to_chat(driver, SPAN_WARNING("The canal steps here. Work a pound lock to pass."))
		return FALSE
	if (istype(DT, /turf/floor/beach/water) || istype(DT, /turf/floor/trench/flooded))
		if (istype(DT, /turf/floor/beach/water/deep/saltwater) && istype(DT.loc, /area/caribbean/sea) && !can_travel_open_sea())
			to_chat(driver, "<span class='danger'>You can't go further into the sea with a raft!</span>")
			return FALSE
		if (driver in get_turf(src))
			return TRUE
		else
			driver.driver = FALSE
			SET_LAZY_ON(driver, driver_vehicle, null)
			to_chat(driver, "You leave the [src].")
			unbuckle_mob()
			update_overlay()
			update_icon()
			ontop -= driver
			SET_LAZY(driver, null)
	else
		if (istype(DT, /turf/floor/beach/sand))
			small_craft_beach_feedback(DT)
		return FALSE

/obj/structure/vehicle/raft/attackby(obj/item/O as obj, mob/user as mob)
	if (istype(O,/obj/item/weapon/hammer) && !not_disassemblable)
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, SPAN_NOTICE("You begin dismantling \the [src]."))
		if (do_after(user,25,src))
			to_chat(user, SPAN_NOTICE("You dismantle \the [src].")) //We lose some materials in the process. Some wood and rope is no longer useful as raw.)
			var /obj/item/stack/material/woodplank/W = new /obj/item/stack/material/woodplank(get_turf(src))
			new /obj/item/stack/material/rope(get_turf(src))
			W.amount += 4 //adds 4 boards to the stack, making it 5
			qdel(src)
			return
	else
		..()

///////////////////////////////////////////////////////
//dirs:
//S: 23,33; 10,33
//N: 10,11; 25,11
//E: 5,31; 5,19
//W: 31,10; 31,20
/obj/structure/vehicle/boat
	name = "outrigger raft"
	desc = "A simple wood boat. Can be powered by a motor."
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "outrigger_frame3"
	anchored = FALSE
	density = FALSE
	opacity = FALSE
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	vehicle_m_delay = 1.4
	layer = 2.95
	health = 90
	axis = new/obj/structure/vehicleparts/axis/boat
	wheeled = TRUE
	dwheel = new/obj/item/vehicleparts/wheel/rudder
	var/image/cover_overlay = null
	var/image/cover_overlay_c = null
	LAZY_VAR(/mob/living/human, currentcap)
	var/tmp/sail_step_interval = 40
	bound_width = 64
	bound_height = 64
	mobcapacity = 2
	storagecapacity = 1
	plane = GAME_PLANE
	New()
		..()
		if (!persistence_saved_atom_construction)
			SET_LAZY_ON(dwheel, origin, src)

/obj/structure/vehicle/boat/b400
	name = "diesel outrigger"
	desc = "A 400cc, diesel-powered outrigger. Has a 125u fueltank."
	icon_state = "outrigger_frame3"
	health = 130

/obj/structure/vehicle/boat/b400/New()
	..()
	// A save or crossing rebuild brings her own engine and tank (crossing_rebuilt).
	if (persistence_saved_atom_construction)
		return
	engine = new/obj/structure/engine/internal/diesel(src)
	fueltank = new/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small(src)
	spawn(1)
		engine.enginesize = 400
		engine.weight = 20*(engine.enginesize/1000)
		engine.name = "400cc diesel engine"
		engine.maxpower *= (engine.enginesize/1000)
		engine.fuelefficiency *= (engine.enginesize/1000)
		spawn(1)
			SET_LAZY_ON(engine, fueltank, fueltank)
			engine.connections += axis
			dwheel.forceMove(src)

/obj/structure/vehicle/boat/b400/persistence_restore_finished()
	..()
	restore_engine_rating(400)

/obj/structure/vehicle/boat/rhib
	name = "rigid hull inflatable boat"
	desc = "A 400cc, gasoline-powered Ridgid Inflatable Boat. Has a 180u fueltank."
	icon_state = "rib_frame3"
	health = 300
	axis = new/obj/structure/vehicleparts/axis/boat/fast

/obj/structure/vehicle/boat/rhib/premade/New()
	..()
	// A save or crossing rebuild brings her own engine and tank (crossing_rebuilt).
	if (persistence_saved_atom_construction)
		return
	engine = new/obj/structure/engine/internal/gasoline(src)
	fueltank = new/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank(src)
	spawn(1)
		engine.enginesize = 400
		engine.weight = 20*(engine.enginesize/1000)
		engine.name = "400cc gasoline engine"
		engine.maxpower *= (engine.enginesize/1000)
		engine.fuelefficiency *= (engine.enginesize/1000)
		fueltank.reagents.add_reagent("gasoline",180)
		spawn(1)
			SET_LAZY_ON(engine, fueltank, fueltank)
			engine.connections += axis
			dwheel.forceMove(src)

/obj/structure/vehicle/boat/rhib/premade/persistence_restore_finished()
	..()
	restore_engine_rating(400)

/obj/structure/vehicle/boat/sailboat
	name = "sailing outrigger"
	desc = "A sailing boat. Powered by the wind."
	icon_state = "outrigger_frame1"
	health = 130
	sails = TRUE
	dwheel = new/obj/item/vehicleparts/wheel/rudder_sails

	New()
		..()
		if (!persistence_saved_atom_construction)
			SET_LAZY_ON(dwheel, origin, src)
		cover_overlay = image(icon, "sail1")
		cover_overlay.layer = MOB_LAYER + 2.11
		cover_overlay_c = image(icon, "sail2")
		cover_overlay_c.layer = MOB_LAYER + 2.12
		add_overlay(cover_overlay)
		update_overlay()
		update_icon()
/obj/structure/vehicle/boat/can_paddle_unpowered()
	return !engine

/obj/structure/vehicle/boat/has_sleek_hull()
	return TRUE

/obj/structure/vehicle/boat/water_step_factor(turf/T)
	if (!istype(T))
		return 1.0
	if (istype(T, /turf/floor/trench/flooded))
		return 1.1
	if (istype(T, /turf/floor/beach/water/deep))
		return 0.95
	return 1.0

/obj/structure/vehicle/boat/proc/unpowered_paddle_delay()
	return second_crew_paddler() ? 1.0 : 1.4

/obj/structure/vehicle/boat/update_step_delay()
	if (!engine && can_paddle_unpowered())
		vehicle_m_delay = max(0.4, round(unpowered_paddle_delay() * water_step_factor(loc), 0.2))
	else if (axis && axis.currentspeed > 0)
		var/spd = axis.get_speed()
		if (spd > 0)
			vehicle_m_delay = max(0.2, round(spd * water_step_factor(loc), 0.2))

/obj/structure/vehicle/boat/startmovementloop()
	if (!engine && can_paddle_unpowered() && axis && axis.currentspeed <= 0)
		axis.currentspeed = 1
	update_step_delay()
	..()

/// Checks whether a canal step blocks the boat from moving onto destination without using a second literal get_turf(src) call.
/obj/structure/vehicle/boat/proc/boat_canal_blocked(turf/destination)
	var/turf/origin = get_turf(src)
	return canal_step_blocked(origin, destination)

/obj/structure/vehicle/boat/check_sails()
	if (!sails || !sails_on || !sail_step_destination())
		return
	var/delay = small_craft_sail_time(src, dir)
	sail_step_interval = delay >= 40 ? delay : max(1.6, round((delay + 1) * water_step_factor(loc), 0.4))
	// A fresh hoist replaces the old wake even if the wind changed the delay.
	addtimer(CALLBACK(src, PROC_REF(sail_step)), sail_step_interval, TIMER_UNIQUE | TIMER_OVERRIDE | TIMER_NO_HASH_WAIT)

/// Returns the water ahead, or furls the sails when swamped, moored, or blocked by a canal step, land or the map edge.
/obj/structure/vehicle/boat/proc/sail_step_destination()
	if (boat_moored_refusal() || swamped_refusal())
		sails_on = FALSE
		update_overlay()
		return null
	var/turf/destination = get_step(src, dir)
	if (!destination)
		strait_edge_reached()
		sails_on = FALSE
		update_overlay()
		return null
	if (boat_canal_blocked(destination))
		if (driver)
			to_chat(driver, SPAN_WARNING("The canal steps here. Work a pound lock to pass."))
		sails_on = FALSE
		update_overlay()
		return null
	var/area/A = get_area(destination)
	if (map && A && map.caribbean_blocking_area_types.Find(A.type))
		if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
			sails_on = FALSE
			update_overlay()
			return null
	if (map && driver && map.check_caribbean_block(driver, destination))
		visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
		sails_on = FALSE
		update_overlay()
		return null
	if (istype(destination, /turf/floor/beach/water) || istype(destination, /turf/floor/trench/flooded))
		return destination
	if (istype(destination, /turf/floor/beach/sand))
		visible_message(SPAN_NOTICE("\The [src] runs aground on the sand and furls her sails."))
	else
		visible_message("<span class='notice'>\The [src] cannot sail any farther in this direction.</span>")
	sails_on = FALSE
	update_overlay()
	return null

/// Moves the boat, crew and cargo one tile if the sails and current heading still allow it.
/obj/structure/vehicle/boat/proc/sail_step()
	if (!sails || !sails_on)
		return FALSE
	var/turf/destination = sail_step_destination()
	if (!destination)
		return FALSE
	var/datum/carriage_glide_lease/lease = claim_ride_glides(dir, sail_step_interval)
	try
		for (var/mob/living/ML in ontop)
			ML.forceMove(destination)
		for (var/obj/O in ontop_o)
			O.forceMove(destination)
			O.dir = dir
		var/turf/upkeep_start = loc
		forceMove(destination)
		updatepassdir()
		update_icon()
		if (loc != upkeep_start)
			upkeep_step(upkeep_start)
			small_craft_storm_step()
			if (prob(leak_chance()))
				ship_water()
	catch (var/exception/E)
		lease.release()
		throw E
	for (var/atom/movable/A in lease.members)
		A.carriage_glide_step = null
	check_sails()
	return TRUE
/obj/structure/vehicle/boat/updatepassdir()
	if (driver)
		driver.pixel_x = pixel_x
		driver.pixel_y = pixel_y
		switch (dir)
			if (SOUTH)
				driver.pixel_x += 24
				driver.pixel_y += 32
			if (NORTH)
				driver.pixel_x += 8
				driver.pixel_y += 0
			if (EAST)
				driver.pixel_x += 0
				driver.pixel_y += 24
			if (WEST)
				driver.pixel_x += 32
				driver.pixel_y += 8
		if (!(driver in range(1,src)))
			ontop -= driver
			driver.anchored = FALSE
			driver.driver = FALSE
			driver.pixel_x = 0
			driver.pixel_y = 0
			unbuckle_mob()
			SET_LAZY_ON(driver, buckled, null)
			SET_LAZY_ON(driver, driver_vehicle, null)
			if (wheeled)
				if (driver.l_hand == dwheel)
					driver.remove_from_mob(dwheel)
					dwheel.forceMove(src)
					driver.l_hand = null
				else if (driver.r_hand == dwheel)
					driver.remove_from_mob(dwheel)
					dwheel.forceMove(src)
					driver.r_hand = null
				driver.update_icons()
				SET_LAZY(driver, null)
	if (currentcap)
		currentcap.pixel_x = pixel_x
		currentcap.pixel_y = pixel_y
		switch (dir)
			if (SOUTH)
				currentcap.pixel_x += 8
				currentcap.pixel_y += 32
			if (NORTH)
				currentcap.pixel_x += 24
				currentcap.pixel_y += 0
			if (EAST)
				currentcap.pixel_x += 0
				currentcap.pixel_y += 8
			if (WEST)
				currentcap.pixel_x += 32
				currentcap.pixel_y += 24
		if (!(currentcap in range(1,src)))
			ontop -= currentcap
			currentcap.anchored = FALSE
			currentcap.pixel_x = 0
			currentcap.pixel_y = 0
			unbuckle_mob()
			SET_LAZY_ON(currentcap, buckled, null)
			SET_LAZY(currentcap, null)
	if (ontop_o.len > 0)
		for (var/obj/OB in ontop_o)
			OB.pixel_x = pixel_x
			OB.pixel_y = pixel_y
			OB.dir = dir
			switch (dir)
				if (NORTH)
					OB.pixel_x += 16
					OB.pixel_y += 38
				if (SOUTH)
					OB.pixel_x += 16
					OB.pixel_y += 10
				if (EAST)
					OB.pixel_x += 32
					OB.pixel_y += 24
				if (WEST)
					OB.pixel_x += 0
					OB.pixel_y += 24

/obj/structure/vehicle/boat/sailboat/attackby(obj/item/O as obj, mob/user as mob)
	if (istype(O,/obj/item/weapon/hammer) && !not_disassemblable)
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, SPAN_NOTICE("You begin dismantling \the [src]."))
		if (do_after(user,25,src))
			to_chat(user, SPAN_NOTICE("You dismantle \the [src].")) //We lose some materials in the process. Some wood is no longer useful as raw.)
			new /obj/item/sail(get_turf(src))
			var /obj/item/stack/material/woodplank/W = new /obj/item/stack/material/woodplank(get_turf(src))
			W.amount += 9 //adds 9 boards to the stack, making it 10
			qdel(src)
			return
	else
		..()

/obj/structure/vehicle/boat/MouseDrop_T(atom/A, mob/living/human/user)
	if (istype(A, /mob/living/human))
		if (!driver || !currentcap)
			var/mob/living/human/M = A
			if (M.anchored == FALSE && M.driver == FALSE && !(M in ontop))
				user.visible_message(SPAN_NOTICE("[M] starts getting on \the [src]..."), SPAN_NOTICE("You start getting on \the [src]..."))
				if (do_after(M, 25, src))
					user.visible_message(SPAN_NOTICE("[M] climbs onto \the [src]."), SPAN_NOTICE("You climb onto \the [src]."))
					M.plane = GAME_PLANE
					M.forceMove(get_turf(src))
					M.settle_on_tile()
					if (!driver)
						if (wheeled)
							if (M.put_in_active_hand(dwheel) == FALSE)
								to_chat(M, SPAN_WARNING("Your hands are full!"))
								return

						M.driver = TRUE
						SET_LAZY_ON(M, driver_vehicle, src)
						SET_LAZY(driver, M)
						ontop += M
						buckle_mob(driver)
						updatepassdir()
					else if (!currentcap)
						SET_LAZY(currentcap, M)
						ontop += M
						buckle_mob(currentcap)
						updatepassdir()
					update_overlay()
					update_icon()
					return
		else
			to_chat(user, SPAN_WARNING("\The [src] is full!"))
			return

	else if (istype(A, /obj/structure) || istype(A, /obj/item/weapon/gun/projectile/automatic/stationary) && storagecapacity >= 1)
		if (src == A)
			return
		var/obj/structure/O = A
		if (O.anchored == FALSE && !(O in ontop_o) && ontop_o.len < storagecapacity)
			user.visible_message(SPAN_NOTICE("[user] starts putting \the [O] on \the [src]..."), SPAN_NOTICE("You start putting \the [O] on \the [src]..."))
			if (do_after(user, 40, src) && !QDELETED(O) && !O.anchored && !(O in ontop_o) && ontop_o.len < storagecapacity)
				if (!O.persistence_set_loc(get_turf(src))) return FALSE
				user.visible_message(SPAN_NOTICE("[user] sucessfully puts \the [O] on \the [src]."), SPAN_NOTICE("You sucessfully put \the [O] on \the [src]."))
				O.pixel_x = pixel_x + 16
				O.pixel_y = pixel_y + 16
				ontop_o += O
				O.sinkable = FALSE
				O.anchored = TRUE
				O.density = FALSE
				O.dir = dir
				if (istype(O, /obj/structure/cannon))
					O.x = x
					O.y = y
					O.pixel_x = pixel_x
					O.pixel_y = pixel_y
				update_overlay()
				update_icon()
				return

/obj/structure/vehicle/boat/attack_hand(mob/living/human/user as mob)
	if (retake_controls(user))
		return
	if ((user in ontop))
		user.visible_message("<div class='notice'>[user] starts leaving \the [src]...</div>","<div class='notice'>You start leaving \the [src]...</div>")
		if (do_after(user, leave_time, src))
			user.visible_message("<div class='notice'>[user] leaves \the [src].</div>","<div class='notice'>You leave \the [src].</div>")
			ontop -= user
			user.pixel_x = 0
			user.pixel_y = 0
			if (user == driver)
				user.driver = FALSE
				unbuckle_mob()
				SET_LAZY_ON(user, driver_vehicle, null)
				SET_LAZY(driver, null)
				updatepassdir()
				if (wheeled)
					if (user.l_hand == dwheel)
						user.remove_from_mob(dwheel)
						dwheel.forceMove(src)
						user.l_hand = null
					else if (user.r_hand == dwheel)
						user.remove_from_mob(dwheel)
						dwheel.forceMove(src)
						user.r_hand = null
					user.update_icons()
			if (user == currentcap)
				unbuckle_mob()
				SET_LAZY(currentcap, null)
				ontop -= user
				user.anchored = FALSE
				SET_LAZY_ON(user, buckled, null)
				updatepassdir()
			update_overlay()
			update_icon()
			return
	else if (ontop_o.len > 0)
		for (var/obj/O in ontop_o)
			if (do_after(user, 15, src))
				if (!O.persistence_set_loc(get_turf(user))) return FALSE
				O.anchored = FALSE
				if (initial(O.density))
					O.density = TRUE
				ontop_o -= O
				O.sinkable = TRUE
				O.pixel_x = 0
				O.pixel_y = 0
				O.dir = dir
				user.visible_message(SPAN_NOTICE("[user] takes \the [O] from \the [src]."), SPAN_NOTICE("You take \the [O] from \the [src]."))
		return

/obj/structure/vehicle/boat/attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/GC = W
		if (fueltank && fueltank.reagents && fueltank.reagents.total_volume < fueltank.reagents.maximum_volume)
			var/found = FALSE
			for (var/i in engine.fuels)
				if (GC && GC.reagents && GC.reagents.has_reagent(i))
					found = TRUE
			if (!found)
				to_chat(user, "\The [W] has no acceptable fuel in it.")
				update_customdesc()
				return
			for (var/i in engine.fuels)
				if (GC.reagents.has_reagent(i))
					if (GC.reagents.get_reagent_amount(i)<= fueltank.reagents.maximum_volume-fueltank.reagents.total_volume)
						fueltank.reagents.add_reagent(i,GC.reagents.get_reagent_amount(i))
						GC.reagents.del_reagent(i)
						to_chat(user, "You empty \the [W] into the fueltank.")
						update_customdesc()
						return
					else
						var/amttransf = fueltank.reagents.maximum_volume-fueltank.reagents.total_volume
						fueltank.reagents.add_reagent(i,amttransf)
						GC.reagents.remove_reagent(i,amttransf)
						to_chat(user, "You fill the fueltank completly with \the [W].")
						update_customdesc()
						return
		else
			to_chat(user, "The fueltank is full already.")
			update_customdesc()
			return
	else if (istype(W, /obj/item/vehicleparts/wheel))
		if ((user in ontop))
			if (user == driver && engine)
				if (engine.on)
					engine.on = FALSE
					engine.power_off_connections()
					engine.currentspeed = 0
					engine.currentpower = 0
					to_chat(user, "You turn off the engine.")
					moving = FALSE
					set_light(0)
					playsound(loc, engine.ending_snd, 65, FALSE, 2)
					stopmovementloop()
					return

			user.visible_message("<div class='notice'>[user] starts leaving \the [src]...</div>","<div class='notice'>You start leaving \the [src]...</div>")
			if (do_after(user, leave_time, src))
				user.visible_message("<div class='notice'>[user] sucessfully leaves \the [src].</div>","<div class='notice'>You leave \the [src].</div>")
				ontop -= user
				user.pixel_x = 0
				user.pixel_y = 0
				if (user == driver)
					user.driver = FALSE
					unbuckle_mob()
					SET_LAZY_ON(user, driver_vehicle, null)
					SET_LAZY(driver, null)
					updatepassdir()
					if (wheeled)
						if (user.l_hand == dwheel)
							user.remove_from_mob(dwheel)
							dwheel.forceMove(src)
							user.l_hand = null
						else if (user.r_hand == dwheel)
							user.remove_from_mob(dwheel)
							dwheel.forceMove(src)
							user.r_hand = null
					SET_LAZY_ON(user, buckled, null)
				update_overlay()
				update_icon()
				return
	else
		..()

/obj/structure/vehicle/boat/do_vehicle_check()
	update_customdesc()
	if (!driver)
		moving = FALSE
		stopmovementloop()
		return FALSE
	if (boat_moored_refusal())
		moving = FALSE
		stopmovementloop()
		return FALSE
		
	var/turf/T = get_turf(get_step(src,driver.dir))
	if (canal_step_blocked(get_turf(src), T))
		to_chat(driver, SPAN_WARNING("The canal steps here. Work a pound lock to pass."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	var/area/A = get_area(T)
	if (map && A && map.caribbean_blocking_area_types.Find(A.type))
		if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
			moving = FALSE
			stopmovementloop()
			return FALSE
	if (map && map.check_caribbean_block(driver,T))
		visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
		moving = FALSE
		stopmovementloop()
		return FALSE

	if (driver.stat == UNCONSCIOUS || driver.stat == DEAD)
		visible_message("<span class='warning'>[driver] falls from \the [src]!</span>","<span class='warning'>You fall from \the [src]!</span>")
		stopmovementloop()
		var/mob/living/human/fallen = driver
		fallen.driver = FALSE
		SET_LAZY_ON(fallen, driver_vehicle, null)
		fallen.pixel_x = 0
		fallen.pixel_y = 0
		unbuckle_mob()
		ontop -= fallen
		SET_LAZY(driver, null)
		update_overlay()
		update_icon()
		return FALSE

	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/trench/flooded))
		if (driver in get_turf(src))
			return TRUE
		else
			to_chat(driver, "You fall off \the [src].")
			stopmovementloop()
			driver.driver = FALSE
			SET_LAZY_ON(driver, driver_vehicle, null)
			driver.pixel_x = 0
			driver.pixel_y = 0
			unbuckle_mob()
			update_overlay()
			update_icon()
			ontop -= driver
			SET_LAZY(driver, null)
			return FALSE
	else
		if (istype(T, /turf/floor/beach/sand))
			small_craft_beach_feedback(T)
		moving = FALSE
		axis.currentspeed = 0
		stopmovementloop()
		return FALSE

/obj/structure/vehicle/boat/New()
	..()
	spawn(3)
		if (engine)
			update_customdesc()

/obj/structure/vehicle/boat/proc/update_customdesc()
	if (!engine || !fueltank?.reagents)
		return
	desc = "A boat with a [engine.enginesize]cc engine. Has [fueltank.reagents.total_volume] of [fueltank.reagents.maximum_volume] units of fuel left."
	return
/obj/structure/vehicle/boat/update_overlay()
	if (sails)
		if (sails_on)
			add_overlay(cover_overlay_c)
			update_icon()
			return
		else
			overlays -= cover_overlay_c
			update_icon()
			return
	else
		overlays -= cover_overlay_c

///////////////////////////////////////////////////////
/obj/structure/vehicle/motorcycle
	name = "motorcycle"
	desc = "A motorcycle."
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "motorcycle"
	anchored = FALSE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	vehicle_m_delay = 3
	var/image/cover_overlay = null
	var/image/cover_overlay_c = null
	var/image/cover_overlay_base = null
	axis = new/obj/structure/vehicleparts/axis/bike
	wheeled = TRUE
	dwheel = new/obj/item/vehicleparts/wheel/handle
	light_color = "#e2ac53"
	New()
		..()
		if (!persistence_saved_atom_construction)
			SET_LAZY_ON(dwheel, origin, src)
/obj/structure/vehicle/motorcycle/m125
	name = "125cc motorcycle"
	desc = "A 125cc, 4-stroke gasoline motorcycle."
	icon_state = "motorcycleX"
	health = 130
/obj/structure/vehicle/motorcycle/m125/New()
	..()
	// A save or crossing rebuild brings its own engine, tank and controls.
	if (persistence_saved_atom_construction)
		return
	engine = new/obj/structure/engine/internal/gasoline(src)
	spawn(1)
		engine.enginesize = 125
		engine.weight = 20*(engine.enginesize/1000)
		engine.name = "125cc gasoline engine"
		engine.maxpower *= (engine.enginesize/1000)
		engine.fuelefficiency *= (engine.enginesize/1000)
		spawn(1)
			SET_LAZY_ON(engine, fueltank, fueltank)
			engine.connections += axis
			dwheel.forceMove(src)

	fueltank = new/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike(src)

/obj/structure/vehicle/motorcycle/m125/persistence_restore_finished()
	..()
	restore_engine_rating(125)

/obj/structure/vehicle/motorcycle/m125/full/New()
	name = "Yamasaki M125"
	..()
	if (persistence_saved_atom_construction)
		return
	qdel(fueltank)
	fueltank = new/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike/full(src)

/obj/structure/vehicle/motorcycle/New()
	..()
	//TODO: assign axis, fueltank, engine and connect them
	cover_overlay_base = image(icon, "[icon_state]_frame2_mask")//"bike_cover")
	cover_overlay = image(icon, "[icon_state]_overlay")//"bike_cover")
	cover_overlay.layer = MOB_LAYER + 2.1
	cover_overlay_c = image(icon, "[icon_state]_overlay_mask")//"bike_cover")
	cover_overlay_c.layer = MOB_LAYER + 2.11
	spawn(3)
		cover_overlay_c.color = customcolor
		cover_overlay_base.color = customcolor
		overlays += cover_overlay_base
		update_customdesc()

/obj/structure/vehicle/motorcycle/proc/update_customdesc()
	if(engine && fueltank?.reagents)
		desc = "A [engine.enginesize]cc motorcycle. Has [fueltank.reagents.total_volume] of [fueltank.reagents.maximum_volume] units of fuel left."
	return
/obj/structure/vehicle/motorcycle/update_overlay()
	if (driver)
		add_overlay(cover_overlay)
		add_overlay(cover_overlay_c)
		return
	else
		overlays -= cover_overlay
		overlays -= cover_overlay_c
		return

/obj/structure/vehicle/motorcycle/do_vehicle_check()
	update_customdesc()
	var/upkeep_why = upkeep_move_refusal()
	if (upkeep_why)
		if (driver)
			to_chat(driver, SPAN_WARNING("\The [src] won't go: [upkeep_why]."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	// Banks and slopes ahead (modular_vehicles/vehicle_ground.dm).
	if (!terrain_grade_ok())
		return FALSE
	var/turf/T = get_turf(get_step(src,driver.dir))
	var/area/A = get_area(T)
	// Off a linked map edge the rider goes on (region_edge_motorbike.dm).
	if (!T && driver && check_engine() && driver.region_edge_step(driver.dir, TRUE))
		moving = FALSE
		stopmovementloop()
		return FALSE
	if (!check_engine() || !T)
		moving = FALSE
		stopmovementloop()
		return FALSE
	if (map && A && map.caribbean_blocking_area_types.Find(A.type))
		if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
			moving = FALSE
			stopmovementloop()
			return FALSE
	if (map && map.check_caribbean_block(driver,T))
		visible_message(SPAN_DANGER("You cannot cross the grace wall yet!"))
		moving = FALSE
		stopmovementloop()
		return FALSE
	var/blocked = 0
	for (var/obj/structure/O in T) // any storey: the storey is checked below
		// What is built up on a building's storey or down in its cellar is not in the way (vehicle_ground.dm).
		if (O.density == TRUE && !vehicle_ground_leaves(O, T))
			blocked = 1
			visible_message(SPAN_WARNING("\The [src] hits \the [O]!"), SPAN_WARNING("You hit \the [O]!"))
	if (T.density)
		blocked = 1
		visible_message(SPAN_WARNING("\The [src] hits \the [T]!"), SPAN_WARNING("You hit \the [T]!"))
	for (var/obj/covers/CV in T)
		if (CV.density == TRUE)
			blocked = 1
			visible_message("<span class='warning'>\The [src] hits \the [CV]!</span>","<span class='warning'>You hit \the [CV]!</span>")
	for (var/mob/living/L in T) // any storey: the storey is checked below
		// A rider's body can reach into the tile ahead; never hit our own.
		if (L == driver || (L in ontop))
			continue
		// Nobody up on a building's storey or down in its cellar is hit (vehicle_ground.dm).
		if (vehicle_ground_leaves(L, T))
			continue
		// A body on the ground doesn't stop it, nor does one so small.
		if (L.stat == DEAD || L.lying || L.prone || L.mob_size <= MOB_SMALL)
			if (L.stat != DEAD)
				var/how = L.vehicle_blow(axis.currentspeed, driver.dir, src)
				if (how == "over" || L.mob_size <= MOB_SMALL)
					visible_message(SPAN_WARNING("\The [src] runs over \the [L]!"), SPAN_WARNING("You run over \the [L]!"))
				else if (how == "stagger")
					visible_message(SPAN_WARNING("\The [src] bumps into \the [L]!"), SPAN_WARNING("You bump into \the [L]!"))
				else
					visible_message(SPAN_DANGER("\The [src] knocks \the [L] over!"), SPAN_DANGER("You knock \the [L] over!"))
			continue
		blocked = 1
		var/how = L.vehicle_blow(axis.currentspeed, driver.dir, src)
		if (how == "stagger")
			visible_message(SPAN_WARNING("\The [src] bumps into \the [L]!"), SPAN_WARNING("You bump into \the [L]!"))
		else
			visible_message(SPAN_DANGER("\The [src] knocks \the [L] over!"), SPAN_DANGER("You knock \the [L] over!"))
	if (blocked)
		moving = FALSE
		health -= rand(3,4)*axis.currentspeed
		driver.adjustBruteLoss(rand(3,4)*axis.currentspeed)
		if (axis.currentspeed >= 3 || (axis.currentspeed == 2 && prob(50)))
			visible_message("<span class='warning'>[driver] falls from \the [src]!</span>","<span class='warning'>You fall from \the [src]!</span>")
			stopmovementloop()
			driver.SpinAnimation(5,1)
			var/list/turf/emptyTurfs = new
			for(var/turf/TT in range(1,src))
				var/invalid = FALSE
				if (istype(TT, /turf/wall) || istype(TT, /turf/floor/dirt/underground) || istype (TT, /turf/floor/beach/water))
					invalid = TRUE
				for(var/obj/structure/OB in TT) // any storey: the storey is checked below
					if (!vehicle_ground_leaves(OB, TT))
						invalid = TRUE
				for(var/obj/covers/OB in TT)
					invalid = TRUE
				if (!invalid)
					emptyTurfs += TT
			if (!emptyTurfs.len)
				driver.forceMove(locate(x,y,z))
			else
				driver.forceMove((pick(emptyTurfs)))
			driver.Weaken(5)
			driver.adjustBruteLoss(rand(8,19))
			if (!driver.head)
				to_chat(driver, "<span class='warning'>Your head hits the ground!</span>")
				driver.adjustBrainLoss(rand(5,8))
			if (driver.head && !istype(driver.head, /obj/item/clothing/head/helmet))
				to_chat(driver, "<span class='warning'>Your head hits the ground!</span>")
				driver.adjustBrainLoss(rand(3,6))
			if (driver.l_hand == dwheel)
				driver.remove_from_mob(dwheel)
				dwheel.forceMove(src)
				driver.l_hand = null
			else if (driver.r_hand == dwheel)
				driver.remove_from_mob(dwheel)
				dwheel.forceMove(src)
				driver.r_hand = null
			driver.driver = FALSE
			SET_LAZY_ON(driver, driver_vehicle, null)
			driver.pixel_x = 0
			driver.pixel_y = 0
			unbuckle_mob()
			update_icon()
			ontop -= driver
			SET_LAZY(driver, null)
			update_overlay()
			return FALSE
		axis.currentspeed = 0
		stopmovementloop()
		return FALSE
	var/canpass = FALSE
	for (var/obj/covers/CVV in T)
		if (CVV.density == FALSE)
			canpass = TRUE
	if ((!istype(T, /turf/floor/beach/water/deep) ||  istype(T, /turf/floor/beach/water/deep) && canpass == TRUE)&& T.density == FALSE  || istype(T, /turf/floor/trench/flooded))
		if (driver in src.loc)
			return TRUE
		else
			driver.driver = FALSE
			SET_LAZY_ON(driver, driver_vehicle, null)
			to_chat(driver, "You leave the [src].")
			SET_LAZY_ON(driver, buckled, null)
			driver.pixel_x = 0
			driver.pixel_y = 0
			unbuckle_mob()
			update_icon()
			ontop -= driver
			if (driver.l_hand == dwheel)
				driver.remove_from_mob(dwheel)
				dwheel.forceMove(src)
				driver.l_hand = null
			else if (driver.r_hand == dwheel)
				driver.remove_from_mob(dwheel)
				dwheel.forceMove(src)
				driver.r_hand = null
			SET_LAZY(driver, null)
			update_overlay()
	else
		moving = FALSE
		stopmovementloop()
		return FALSE

/obj/structure/vehicle/motorcycle/check_engine()
	if (!engine || !fueltank)
		return FALSE
	if (fueltank.reagents.total_volume <= 0)
		fueltank.reagents.total_volume = 0
		return FALSE
	if (!engine.on)
		return FALSE
	return TRUE

/obj/structure/vehicle/motorcycle/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/glass))
		motorcycle_refuel(W, user)
		update_customdesc()
		return
	..()

// Pours every fuel the installed engine burns, up to the tank's free space.
// Other reagents stay in the container. Returns the units transferred.
/obj/structure/vehicle/motorcycle/proc/motorcycle_refuel(obj/item/weapon/reagent_containers/glass/GC, mob/user)
	if (!fueltank || !fueltank.reagents || !GC || !GC.reagents)
		return 0
	var/room = fueltank.reagents.maximum_volume - fueltank.reagents.total_volume
	if (room <= 0)
		to_chat(user, "The fueltank is full already.")
		return 0
	var/list/accepted = engine ? engine.fuels : list("gasoline")
	var/poured = 0
	for (var/fuel in accepted)
		if (room <= 0)
			break
		var/amount = min(room, GC.reagents.get_reagent_amount(fuel))
		if (amount <= 0)
			continue
		fueltank.reagents.add_reagent(fuel, amount)
		GC.reagents.remove_reagent(fuel, amount)
		room -= amount
		poured += amount
	if (poured <= 0)
		to_chat(user, "\The [GC] has no fuel this engine can burn.")
	else if (room <= 0)
		to_chat(user, "You fill the fueltank completely with \the [GC].")
	else
		to_chat(user, "You empty the fuel in \the [GC] into the fueltank.")
	return poured

/obj/structure/vehicle/motorcycle/do_color(_color = null)
	var/tempcolor = customcolor
	if (_color != null)
		tempcolor = _color
	if (tempcolor)
		var/image/colorov = image("icon" = icon, "icon_state" = "[icon_state]_mask1")
		colorov.color = tempcolor
		overlays += colorov

// Appearance-only leases. No timer or physical movement is owned here.
/atom/movable
	var/tmp/datum/carriage_glide_lease/carriage_glide_owner
	var/tmp/carriage_glide_previous
	var/tmp/carriage_glide_applied
	var/tmp/list/carriage_glide_step

/atom/movable/proc/release_carriage_glide()
	var/datum/carriage_glide_lease/lease = carriage_glide_owner
	if (!lease)
		return
	carriage_glide_owner = null
	carriage_glide_step = null
	if (glide_size == carriage_glide_applied)
		glide_size = carriage_glide_previous
	carriage_glide_previous = null
	carriage_glide_applied = null
	lease.members -= src
	GLOB.moved_event.unregister(src, lease, /datum/carriage_glide_lease/proc/moved)
	GLOB.destroyed_event.unregister(src, lease, /datum/carriage_glide_lease/proc/destroyed)

/datum/carriage_glide_lease
	should_save = FALSE
	var/obj/structure/vehicle/carriage // the leasing vehicle, of any kind
	var/list/members = list()

/datum/carriage_glide_lease/Destroy()
	release()
	return ..()

/datum/carriage_glide_lease/proc/release()
	var/obj/structure/vehicle/C = carriage
	carriage = null // Retire before callbacks; an old listener never owns a new leg.
	if (C && C.carriage_glide == src)
		C.carriage_glide = null
	for (var/atom/movable/A in members.Copy())
		if (!A)
			continue
		if (A.carriage_glide_owner == src)
			A.release_carriage_glide()
		// Retire this listener even if a foreign owner replaced the pointer.
		GLOB.moved_event.unregister(A, src, /datum/carriage_glide_lease/proc/moved)
		GLOB.destroyed_event.unregister(A, src, /datum/carriage_glide_lease/proc/destroyed)
	members.Cut()

/datum/carriage_glide_lease/proc/moved(atom/movable/A, atom/old_loc, atom/new_loc)
	if (!carriage || !A || A.carriage_glide_owner != src)
		return
	var/list/expected = A.carriage_glide_step
	A.carriage_glide_step = null // One arrival only, including nested callbacks.
	if (expected && old_loc == expected[1] && new_loc == expected[2])
		return
	if (A == carriage)
		release()
	else
		A.release_carriage_glide()

/datum/carriage_glide_lease/proc/destroyed(atom/movable/A)
	if (!carriage || !A || A.carriage_glide_owner != src)
		return
	if (A == carriage)
		release()
	else
		A.release_carriage_glide()

/datum/carriage_glide_lease/proc/claim(atom/movable/A, interval, m_dir, turf/destination)
	if (!carriage || !A || isDeleted(A) || A.loc != carriage.loc)
		return
	// Retire the walking adapter's stack before recording the native prior value.
	if (ishuman(A))
		var/mob/living/human/H = A
		if (H.human_subtile_visual_owner && H.human_subtile_visual_owner.human_subtile_visual_actor == H)
			H.human_subtile_visual_owner.human_subtile_release_visuals()
		H.human_subtile_release_glide()
	A.release_carriage_glide()
	A.carriage_glide_owner = src
	A.carriage_glide_previous = A.glide_size
	A.carriage_glide_applied = 32 * world.tick_lag / max(interval, world.tick_lag)
	if ((m_dir & (m_dir - 1)) && !(A.appearance_flags & LONG_GLIDE))
		A.carriage_glide_applied *= ROOT2_FAST
	A.glide_size = A.carriage_glide_applied
	A.carriage_glide_step = list(A.loc, destination)
	members |= A
	GLOB.moved_event.register(A, src, /datum/carriage_glide_lease/proc/moved)
	GLOB.destroyed_event.register(A, src, /datum/carriage_glide_lease/proc/destroyed)

// Every vehicle (carriages, motorcycles, boats, rafts, mops) leases one glide
// to itself, its riders and its cargo for each leg, so a rider never keeps a
// walking glide and drifts off the seat while the vehicle moves.
/obj/structure/vehicle
	var/tmp/datum/carriage_glide_lease/carriage_glide

/obj/structure/vehicle/proc/release_carriage_glides()
	if (carriage_glide)
		carriage_glide.release()

/obj/structure/vehicle/proc/claim_ride_glides(m_dir, interval)
	if (isnull(interval))
		interval = vehicle_m_delay + 1
	release_carriage_glides()
	var/datum/carriage_glide_lease/lease = new
	lease.carriage = src
	carriage_glide = lease
	var/turf/destination = get_step(src, m_dir)
	if (destination)
		lease.claim(src, interval, m_dir, destination)
		for (var/mob/living/M in ontop)
			lease.claim(M, interval, m_dir, destination)
		for (var/obj/O in ontop_o)
			lease.claim(O, interval, m_dir, destination)
	return lease

/obj/structure/vehicle/proc/release_stale_ride_glides()
	var/datum/carriage_glide_lease/lease = carriage_glide
	if (lease)
		for (var/atom/movable/A in lease.members.Copy())
			if (A != src && (!(A in ontop) && !(A in ontop_o) || A.loc != loc))
				A.release_carriage_glide()
	if (!movement_processes)
		release_carriage_glides()

/obj/structure/vehicle/persistence_runtime_var(key)
	if (key == "bilge_water" || key == "storm_warn_at" || key == "beach_told_at" || key == "moor_told_at")
		return TRUE
	return key == "carriage_glide" || ..()

/obj/structure/vehicle/boat/persistence_runtime_var(key)
	return key == "sail_step_interval" || ..()

/obj/structure/vehicle/motorcycle/persistence_runtime_var(key)
	return key == "overlays" || key == "cover_overlay" || key == "cover_overlay_base" || key == "cover_overlay_c" || ..()

/obj/structure/vehicle/motorcycle/after_load()
	..()
	cover_overlay_base = image(icon, "[icon_state]_frame2_mask")
	cover_overlay = image(icon, "[icon_state]_overlay")
	cover_overlay.layer = MOB_LAYER + 2.1
	cover_overlay_c = image(icon, "[icon_state]_overlay_mask")
	cover_overlay_c.layer = MOB_LAYER + 2.11
	cover_overlay_c.color = customcolor
	cover_overlay_base.color = customcolor
	overlays.Cut()
	overlays += cover_overlay_base
	update_overlay()

