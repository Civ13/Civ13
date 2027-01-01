////////AXIS: MOVEMENT LOOP/////////
/obj/structure/vehicleparts/axis
	var/list/masts = list()
	var/anchor = TRUE
	var/ship = FALSE
/obj/structure/vehicleparts/axis/ship
	name = "ship rudder control"
	desc = "An axis connecting the rudder to the ship's wheel."
	currentspeed = 0
	speeds = 3
	maxpower = 1200
	speedlist = alist(1=1.4,2=1.0,3=0.6)
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	ship = TRUE
	var/bilge_water = 0
	var/max_bilge = 100
	var/tmp/bilge_warn_cooldown = 0
	var/tmp/shoal_warn_cooldown = 0
	var/tmp/rigging_step_ticks = 0
	var/tmp/driver_had_client = FALSE
	var/tmp/dead_slow = FALSE

/obj/structure/vehicleparts/axis/ship/heavy
	name = "heavy rudder control"
	speeds = 3
	maxpower = 2500
	speedlist = alist(1=1.6,2=1.2,3=0.8)

/// Cuts propulsion immediately if a seated helmsman disconnected, died or became incapacitated.
/obj/structure/vehicleparts/axis/ship/proc/ship_driver_cutoff()
	if (!driver)
		driver_had_client = FALSE
		return FALSE
	if (driver.client)
		driver_had_client = TRUE
	if (QDELETED(driver) || driver.stat != CONSCIOUS || ((driver_had_client || driver.ckey) && !driver.client))
		var/mob/lost = driver
		SET_LAZY(driver, null)
		driver_had_client = FALSE
		if (lost && !QDELETED(lost) && lost.buckled && istype(lost.buckled, /obj/structure/bed/chair/drivers))
			var/obj/structure/bed/chair/drivers/seat = lost.buckled
			if (seat.axis == src)
				seat.unbuckle_mob()
		if (engine && engine.on && !runs_on_unmanned(lost))
			engine.on = FALSE
			engine.power_off_connections()
			engine.currentspeed = 0
			engine.currentpower = 0
			engine.update_icon()
		moving = FALSE
		stopmovementloop()
		if (offset_mover)
			vehicle_offset_release()
		visible_message(SPAN_WARNING("\The [src] loses its helmsman and stops."))
		return TRUE
	return FALSE

/// Adds amount of leak water to the ship's bilge and stops the vessel if swamped.
/obj/structure/vehicleparts/axis/ship/proc/add_hull_leak(amount)
	if (!isnum(amount) || amount <= 0 || max_bilge <= 0)
		return 0
	var/before = bilge_water
	bilge_water = min(max_bilge, bilge_water + amount)
	var/added = bilge_water - before
	if (bilge_water >= max_bilge)
		moving = FALSE
		stopmovementloop()
		if (bilge_warn_cooldown <= 0)
			bilge_warn_cooldown = 15
			visible_message(SPAN_DANGER("\The [src] is swamped with bilge water and loses way."))
	else if (bilge_water >= max_bilge * 0.5 && bilge_warn_cooldown <= 0)
		bilge_warn_cooldown = 15
		visible_message(SPAN_WARNING("Bilge water is rising in \the [src]. Pump it out before she loses way."))
	return added

/// Pumps up to amount of water from the ship's bilge. Returns the amount removed.
/obj/structure/vehicleparts/axis/ship/proc/pump_bilge(amount)
	if (!isnum(amount) || amount <= 0 || bilge_water <= 0)
		return 0
	var/removed = min(bilge_water, amount)
	bilge_water -= removed
	if (bilge_water < max_bilge * 0.5)
		bilge_warn_cooldown = 0
	return removed

/// Returns the number of intact hull frames belonging to this ship.
/obj/structure/vehicleparts/axis/ship/proc/hull_frame_count()
	. = 0
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (!QDELETED(FR) && FR.axis == src)
			.++

/// Returns TRUE when this ship has a heavy or deep-draft hull (12+ hull cells or heavy class).
/obj/structure/vehicleparts/axis/ship/proc/is_deep_draft()
	return istype(src, /obj/structure/vehicleparts/axis/ship/heavy) || hull_frame_count() >= 12

/// Returns TRUE when any hull frame rests in or steps onto shallow water.
/obj/structure/vehicleparts/axis/ship/proc/in_shallow_water()
	if (moves_apart())
		return FALSE
	var/m_dir = reverse ? OPPOSITE_DIR(dir) : dir
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (QDELETED(FR) || FR.axis != src)
			continue
		var/turf/here = get_turf(FR)
		if (here && ((istype(here, /turf/floor/beach/water) && !istype(here, /turf/floor/beach/water/deep)) || istype(here, /turf/floor/trench/flooded)))
			return TRUE
		var/turf/next = here ? get_step(here, m_dir) : null
		if (next && ((istype(next, /turf/floor/beach/water) && !istype(next, /turf/floor/beach/water/deep)) || istype(next, /turf/floor/trench/flooded)))
			return TRUE
	return FALSE

/obj/structure/vehicleparts/axis/ship/movementsound()
	if (!moving)
		return
	playsound(loc, 'sound/machines/wood_boat.ogg',100, TRUE)
	spawn(100)
		movementsound()

/obj/structure/vehicleparts/axis/ship/movementloop()
	if (ship_driver_cutoff())
		return FALSE
	// With someone near she sails by pixels (craft/vehicle_offset_ship.dm).
	if (ship_offset_movementloop())
		return TRUE
	if (moving && !movement_processes)
		get_weight()
		movement_processes++
		if (masts.len)
			check_sails()
		if (do_vehicle_check() && currentspeed > 0)
			for (var/obj/structure/vehicleparts/movement/sail/S in masts)
				if (!S.sails || S.broken)
					moving = FALSE
					movement_processes--
					stopmovementloop()
					return FALSE
				else
					S.update_icon()
			if (!do_move())
				stopmovementloop()
				movement_processes--
				return FALSE
			// Her wiping and degaussing coil (naval/degaussing.dm), then the
			// mines near the water she just crossed (naval/naval_mines.dm).
			if (craft || naval_mines.len)
				var/datum/craft/MC = craft_of_axis(src)
				if (MC)
					MC.magnetic_moved(1)
					if (naval_mines.len)
						MC.check_naval_mines()
				if (QDELETED(src))
					return FALSE
		else
			currentspeed = 0
			moving = FALSE
			movement_processes--
			stopmovementloop()
			return FALSE
		spawn(ship_medium_step_time())
			movement_processes--
			movementloop()
	else
		return TRUE

/// Returns the tile-step interval in deciseconds including river and sea current coupling.
/obj/structure/vehicleparts/axis/ship/proc/ship_medium_step_time()
	var/total = ship_step_delay() + 1
	var/turf/T = get_turf(src)
	if (T)
		var/is_sub = FALSE
		if (istype(src, /obj/structure/vehicleparts/axis/ship/submarine))
			var/obj/structure/vehicleparts/axis/ship/submarine/Sub = src
			is_sub = Sub.submerged
		var/factor = water_medium_speed_factor(T, ship_sail_angle(), 10 / max(1, total), is_sub)
		if (factor && factor != 1)
			total = max(0.8, round(total / factor, 0.1))
	return total

/obj/structure/vehicleparts/axis/ship/stopmovementloop()
	moving = FALSE
	currentspeed = 0
	dead_slow = FALSE
	glide_rest()
	for (var/obj/structure/vehicleparts/movement/sail/S in masts)
		S.update_icon()
	return


/obj/structure/vehicleparts/axis/ship/do_vehicle_check()
	if (ship_driver_cutoff())
		return FALSE
	if (bilge_warn_cooldown > 0)
		bilge_warn_cooldown--
	if (shoal_warn_cooldown > 0)
		shoal_warn_cooldown--
	if (max_bilge > 0 && bilge_water >= max_bilge)
		visible_message(SPAN_DANGER("\The [name] can't move, the bilge is flooded! Pump her dry first."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	if (anchor)
		visible_message("<span class = 'warning'>\The [name] can't move, the anchor is down!</span>")
		moving = FALSE
		stopmovementloop()
		return FALSE
	var/enginestate = check_engine()
	if (enginestate)
		if (enginestate == 1) //sails
			var/any_set = FALSE
			for(var/obj/structure/vehicleparts/movement/sail/MV in masts)
				if (!engine || (engine && !engine.on))
					if (MV.broken)
						visible_message("<span class = 'warning'>\The [name] can't move, a [MV.ntype] is broken!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
					else if (!MV.sails)
						visible_message("<span class = 'warning'>\The [name] can't move, a [MV.ntype] has no sail!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
					else if (!MV.sails_on)
						visible_message("<span class = 'warning'>\The [name] can't move, the sails are down!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
					else if (anchor)
						visible_message("<span class = 'warning'>\The [name] can't move, the anchor is down!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
					if (MV.canvas != SAIL_FURLED)
						any_set = TRUE
			if (!any_set)
				visible_message("<span class = 'warning'>\The [name] can't move, the sails are furled!</span>")
				moving = FALSE
				stopmovementloop()
				return FALSE
		else //engine
			if (!engine || !engine.on)
				return FALSE
			else if (anchor)
				visible_message("<span class = 'warning'>\The [name] can't move, the anchor is down!</span>")
				moving = FALSE
				stopmovementloop()
				return FALSE
		if (is_deep_draft() && in_shallow_water() && shoal_warn_cooldown <= 0)
			shoal_warn_cooldown = 15
			visible_message(SPAN_WARNING("\The [src] scrapes the shoals in shallow water and loses speed."))
		// Apart from the ground under her (a submarine down the water storeys,
		// submarine_storeys.dm), her own check has looked at the way ahead.
		if (moves_apart())
			return TRUE
		var/m_dir = reverse ? OPPOSITE_DIR(dir) : dir
		for(var/obj/structure/vehicleparts/frame/FR in components)
			var/turf/T = get_turf(get_step(FR.loc, m_dir))
			var/area/A = get_area(T)
			if (map && A && map.caribbean_blocking_area_types.Find(A.type))
				if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
					visible_message("<span class = 'danger'>You cannot cross the grace wall yet!</span>")
					moving = FALSE
					stopmovementloop()
					return FALSE
			if (!T)
				// Off a linked sea edge she sails on (ship_frame_crossing.dm).
				if (!reverse)
					ship_edge_sail_on(FR, dir)
				moving = FALSE
				stopmovementloop()
				return FALSE
			if (istype(T, /turf/floor/beach/water/deep/saltwater/breakers))
				if (!reverse && ship_edge_sail_on(FR, dir))
					moving = FALSE
					stopmovementloop()
					return FALSE
			for (var/obj/item/mine/at/MAT in storey_contents(T, src))
				if (MAT.anchored)
					MAT.trigger(FR)
			var/turf/TT = get_turf(get_step(T, m_dir))
			if (!TT)
				if (!reverse)
					ship_edge_sail_on(FR, dir)
				moving = FALSE
				stopmovementloop()
				return FALSE
			if (istype(TT, /turf/floor/beach/water/deep/saltwater/breakers))
				if (!reverse && ship_edge_sail_on(FR, dir))
					moving = FALSE
					stopmovementloop()
					return FALSE
			for(var/mob/living/L in TT) // any storey: vehicle_ground_leaves() checks the storey
				if (L.loc == TT && sea_wildlife_in_water(L, TT))
					continue
				// Nobody up on a building's storey or down in the water storeys under her is hit (vehicle_ground.dm).
				if (vehicle_ground_leaves(L, TT, src))
					continue
				var/protec = FALSE
				for (var/obj/structure/vehicleparts/frame/FRR in L.loc)
					protec = TRUE
				if (!protec)
					hit_body(L, FR)
			for(var/obj/structure/O in T) // any storey: vehicle_ground_leaves() checks the storey
				if (istype(O, /obj/structure/cable))
					continue
				// A building's upper storey over the water: her masts and upperworks can't pass under it.
				if (ship_storey_overhead_blocks(O))
					visible_message("<span class='warning'>\the [src] hits \the [O]!</span>","<span class='warning'>You hit \the [O]!</span>")
					moving = FALSE
					stopmovementloop()
					return FALSE
				// The water storeys under her, a diver's water and a seabed habitat, and what stands in them stay (vehicle_ground.dm).
				if (vehicle_ground_leaves(O, T, src))
					continue
				var/done = FALSE
				for (var/obj/structure/vehicleparts/frame/FM in O.loc)
					done = TRUE
					if (FM.axis != src)
						visible_message("<span class='warning'>\the [src] hits \the [O]!</span>","<span class='warning'>You hit \the [O]!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
				if (!done)
					if (O.density == TRUE && !(O in transporting))
						if (current_weight >= 400 && !istype(O, /obj/structure/mailbox) && !istype(O, /obj/structure/barricade/antitank) && !istype(O, /obj/structure/barricade/stone_h/cliffside) && !istype(O, /obj/structure/vehicleparts/frame)&& !istype(O, /obj/structure/vehicleparts/movement))
							visible_message("<span class='warning'>\the [src] crushes \the [O]!</span>","<span class='warning'>You crush \the [O]!</span>")
							qdel(O)
						else
							visible_message("<span class='warning'>\the [src] hits \the [O]!</span>","<span class='warning'>You hit \the [O]!</span>")
							return FALSE
					else if (O.density == FALSE && !(O in transporting) && !O.craft_left_behind())
						if (!istype(O, /obj/structure/sign/traffic/zebracrossing) && !istype(O, /obj/structure/sign/traffic/side) && !istype(O, /obj/structure/sign/traffic/central) && !istype(O, /obj/structure/rails))
	//						visible_message("<span class='warning'>\the [src] crushes \the [O]!</span>","<span class='warning'>You crush \the [O]!</span>")
							qdel(O)
			if (T.density == TRUE)
				visible_message("<span class='warning'>\the [src] hits \the [T]!</span>","<span class='warning'>You hit \the [T]!</span>")
				moving = FALSE
				stopmovementloop()
				return FALSE
			var/own_tt_frame = FALSE
			for (var/obj/structure/vehicleparts/frame/own_fr in TT)
				if (own_fr.axis == src)
					own_tt_frame = TRUE
					break
			if (!own_tt_frame)
				for(var/obj/covers/CV in TT)
					if  (!(CV in transporting))
						visible_message("<span class='warning'>\the [src] hits \the [CV]!</span>","<span class='warning'>You hit \the [CV]!</span>")
						moving = FALSE
						stopmovementloop()
						return FALSE
			for(var/obj/item/I in TT) // any storey: vehicle_ground_leaves() checks the storey
				if (istype(I, /obj/item/connector) && I.anchored)
					continue
				if (vehicle_ground_leaves(I, TT, src))
					continue
				if ((!(I in transporting) || istype(I, /obj/item/ammo_casing)) && !istype(I, /obj/item/weapon/grenade))
					qdel(I)

			// Low water bares the flats by the shore (flood_tides.dm): she takes the ground.
			if (sea_flats_bare(T))
				visible_message("<span class='warning'>\The [src] takes the ground on the flats. She must wait for the tide.</span>")
				moving = FALSE
				stopmovementloop()
				return FALSE
			// A landing craft runs her bow up onto the beach (ships/landing_ramp.dm).
			if (!is_open_water(T) && !beach_landing_ok(FR, T))
				moving = FALSE
				stopmovementloop()
				return FALSE
		return TRUE
	else if (enginestate == 0)
		moving = FALSE
		stopmovementloop()
		return FALSE
	else
		moving = FALSE
		stopmovementloop()
		return FALSE

/obj/structure/vehicleparts/axis/ship/check_engine()
	if (!engine)
		if (masts.len <= 0)
			return FALSE
		else if (masts.len >= 1)
			if (get_weight() > maxpower)
				visible_message("<span class='warning'>\The [src] is too overloaded!</span>")
				return FALSE
			return 1

	else if (engine && engine.engine_propulsion_ready(TRUE))
		if (istype(engine, /obj/structure/engine/internal) && !engine.fueltank)
			engine.on = FALSE
			return FALSE
		else if (engine && istype(engine, /obj/structure/engine/internal) && engine.fueltank && engine.fueltank.reagents && engine.fueltank.reagents.total_volume <= 0)
			engine.fueltank.reagents.total_volume = 0
			engine.on = FALSE
			return FALSE
		else
			if (istype(engine, /obj/structure/engine/external))
				if (get_weight() > engine.maxpower*20 || get_weight() > maxpower)
					visible_message("<span class='warning'>\The [engine] struggles and stalls!</span>")
					return FALSE
			else
				if (get_weight() > engine.maxpower*2 || get_weight() > maxpower)
					visible_message("<span class='warning'>\The [engine] struggles and stalls!</span>")
					return FALSE
			if (engine && engine.on)
				return 2
			else if (engine && !engine.on)
				return FALSE
			return FALSE
	else
		if (masts.len <= 0)
			return FALSE
		else if (masts.len >= 1)
			if (get_weight() > maxpower)
				visible_message("<span class='warning'>\The [src] is too overloaded!</span>")
				return FALSE
			return 1

	return 1

/obj/structure/vehicleparts/axis/ship/add_transporting(var/trigger_mines=TRUE)
	transporting = list()
	prune_turning_placeholders()
	var/turf/here = get_turf(src)
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!F || F.axis != src || !here || F.z != here.z || get_dist(F, here) >= VEHICLE_MAX_TURNING_SQUARE)
			components -= F
			continue
		var/turf/T = get_turf(F)
		for (var/atom/movable/M in T) // any storey: the vehicle frame carries its whole tile
			if (M.loc != T || QDELETED(M))
				continue
			if (istype(M, /obj/item/weapon/grenade))
				var/obj/item/weapon/grenade/G = M
				if (G.is_vehicle_exterior(src))
					continue
			// Naval mines stay where they were laid (naval/naval_mines.dm);
			// the craft sets them off after the move.
			if (!M.craft_cargo() || !M.modular_cargo_on(F))
				continue
			if ((istype(M, /mob/living) || istype(M, /obj/structure) || istype(M, /obj/item) || istype(M, /obj/machinery)) && !(M in transporting))
				if (istype(M, /obj/structure/vehicleparts/frame))
					var/obj/structure/vehicleparts/frame/other = M
					if (other.axis != src)
						continue
				if (istype(M, /obj/structure/vehicleparts/movement))
					var/obj/structure/vehicleparts/movement/other = M
					if (other.axis && other.axis != src)
						continue
				transporting += M
	// Her tile step under the pixel offset moves only what the offset carries.
	if (offset_committing)
		return vehicle_offset_filter_transporting()
	return transporting.len


//basically, a matrix works like this:
//matrix_l gives the horizontal length, matrix_h gives the vertical height, assuming its facing NORTH.
//so if we have a 3x4 vehicle, the matrix will look like this:
//
//|	1,1	|	1,2	|	1,3	|	1,4	|
//|	2,1	|	2,2	|	2,3	|	2,4	|
//|	3,1	|	3,2	|	3,3	|	3,4	|
//|	4,1	|	4,2	|	4,3	|	4,4	|
//
//the matrix always has to be a square with the sides being the value of largest between the length and height.
//in this case, 1,1 is the FL, 1,3 is the FR, 4,1 is the BL, 4,3 is the BR.
//so if we turn LEFT: we will be facing EAST, and it will change to:

// Assembly, its survey and taking a boat apart: craft/vehicle_assembly.dm.

/// Checks the ship's sails and mast state while it is moving, stopping it if it would run aground when reversing.
/obj/structure/vehicleparts/axis/ship/proc/check_sails()
	if (!masts.len || !moving)
		return
	if(reverse)
		var/turf/back_turf = get_turf(get_step(src, OPPOSITE_DIR(dir)))
		if (!is_open_water(back_turf) || canal_step_blocked(get_turf(src), back_turf))
			visible_message("<span class='notice'>\The [src] crashes into \the [back_turf]!</span>")
			moving = FALSE
			stopmovementloop()
			return
	else
		if ((!istype(get_turf(get_step(src,dir)), /turf/floor/beach/water) && !istype(get_turf(get_step(src,dir)), /turf/floor/trench/flooded)) || canal_step_blocked(get_turf(src), get_turf(get_step(src,dir))))
			visible_message("<span class='notice'>\The [src] crashes into \the [get_turf(get_step(src,dir))]!</span>")
			moving = FALSE
			stopmovementloop()
			return
	step_ship_rigging()
	// A running engine drives her and sets her own gear (ships/wheels.dm).
	if (engine && engine.on)
		return
	// currentspeed is her gear, never a delay: under sail she has the one.
	currentspeed = 1
	sail_pace() // naval/ship_free_steer.dm
