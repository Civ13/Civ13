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
	speedlist = alist(1=15,2=11,3=7)
	icon = 'icons/obj/vehicles/vehicleparts.dmi'
	icon_state = "axis_powered"
	ship = TRUE

/obj/structure/vehicleparts/axis/ship/heavy
	name = "heavy rudder control"
	speeds = 3
	maxpower = 2500
	speedlist = alist(1=18,2=14,3=10)

/obj/structure/vehicleparts/axis/ship/movementsound()
	if (!moving)
		return
	playsound(loc, 'sound/machines/wood_boat.ogg',100, TRUE)
	spawn(100)
		movementsound()

/obj/structure/vehicleparts/axis/ship/movementloop()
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
		spawn(vehicle_m_delay+1)
			movement_processes--
			movementloop()
	else
		return TRUE

/obj/structure/vehicleparts/axis/ship/stopmovementloop()
	moving = FALSE
	currentspeed = 0
	glide_rest()
	for (var/obj/structure/vehicleparts/movement/sail/S in masts)
		S.update_icon()
	return


/obj/structure/vehicleparts/axis/ship/do_vehicle_check()
	if (anchor)
		visible_message("<span class = 'warning'>\The [name] can't move, the anchor is down!</span>")
		moving = FALSE
		stopmovementloop()
		return FALSE
	var/enginestate = check_engine()
	if (enginestate)
		if (enginestate == 1) //sails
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
		else //engine
			if (!engine || !engine.on)
				return FALSE
			else if (anchor)
				visible_message("<span class = 'warning'>\The [name] can't move, the anchor is down!</span>")
				moving = FALSE
				stopmovementloop()
				return FALSE
		// Apart from the ground under her (a submarine down the water storeys,
		// submarine_storeys.dm), her own check has looked at the way ahead.
		if (moves_apart())
			return TRUE
		for(var/obj/structure/vehicleparts/frame/FR in components)
			var/turf/T = get_turf(get_step(FR.loc,dir))
			var/area/A = get_area(T)
			if (map && A && map.caribbean_blocking_area_types.Find(A.type))
				if (!map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
					visible_message("<span class = 'danger'>You cannot cross the grace wall yet!</span>")
					moving = FALSE
					stopmovementloop()
					return FALSE
			if (reverse)
				T = get_turf(get_step(FR.loc,OPPOSITE_DIR(dir)))
			if (!T)
				// Off a linked sea edge she sails on (ship_frame_crossing.dm).
				if (!reverse)
					ship_edge_sail_on(FR, dir)
				moving = FALSE
				stopmovementloop()
				return FALSE
			for (var/obj/item/mine/at/MAT in storey_contents(T, src))
				if (MAT.anchored)
					MAT.trigger(FR)
			var/turf/TT = get_turf(get_step(T, dir))
			if (reverse)
				TT = get_turf(get_step(T,OPPOSITE_DIR(dir)))
			if (!TT)
				if (!reverse)
					ship_edge_sail_on(FR, dir)
				moving = FALSE
				stopmovementloop()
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
					if (current_weight >= 800)
						visible_message("<span class='warning'>\the [src] goes over \the [L]!</span>","<span class='warning'>You go over \the [L]!</span>")
						L.crush()
						if (L)
							qdel(L)
					else
						if (ishuman(L))
							var/mob/living/human/HH = L
							HH.adjustBruteLoss(rand(7,16)*abs(currentspeed))
							HH.Weaken(rand(2,5))
							visible_message("<span class='warning'>\the [src] hits \the [L]!</span>","<span class='warning'>You hit \the [L]!</span>")
							L.forceMove(get_turf(get_step(TT,dir)))
						else if (istype(L,/mob/living/simple_animal))
							var/mob/living/simple_animal/SA = L
							SA.adjustBruteLoss(rand(7,16)*abs(currentspeed))
							if (SA.mob_size >= 30)
								visible_message("<span class='warning'>\the [src] hits \the [SA]!</span>","<span class='warning'>You hit \the [SA]!</span>")
								L.forceMove(get_turf(get_step(TT,dir)))
							else
								visible_message("<span class='warning'>\the [src] runs over \the [SA]!</span>","<span class='warning'>You run over \the [SA]!</span>")
								SA.crush()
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

	else if (engine && engine.on)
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
	var/timer = sail_step_delay(1)
	if (!masts.len || !moving)
		return
	if(reverse)
		if (!is_open_water(get_turf(get_step(src,OPPOSITE_DIR(dir)))))
			visible_message("<span class='notice'>\The [src] crashes into \the [get_turf(get_step(src,dir))]!</span>")
			moving = FALSE
			stopmovementloop()
			return
	else
		if ((!istype(get_turf(get_step(src,dir)), /turf/floor/beach/water) && !istype(get_turf(get_step(src,dir)), /turf/floor/trench/flooded)) || canal_step_blocked(get_turf(src), get_turf(get_step(src,dir))))
			visible_message("<span class='notice'>\The [src] crashes into \the [get_turf(get_step(src,dir))]!</span>")
			moving = FALSE
			stopmovementloop()
			return
	// A running engine drives her and sets her own gear (ships/wheels.dm).
	if (engine && engine.on)
		return
	var/found = FALSE
	for(var/obj/structure/vehicleparts/movement/sail/SL in masts)
		found = TRUE
		break
	if (found)
		// How the wind stands to her bow sets the pace (naval/points_of_sail.dm).
		timer = sail_step_time(src, reverse ? OPPOSITE_DIR(dir) : dir, ship_sail_angle())
	// currentspeed is her gear, never a delay: under sail she has the one.
	currentspeed = 1
	vehicle_m_delay = timer
	speedlist[1] = timer
