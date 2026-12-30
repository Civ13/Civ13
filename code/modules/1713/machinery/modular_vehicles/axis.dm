var/global/list/tank_names_german = list("Lute", "Greta", "Erika", "Sieg", "Teufel", "Charlotte", "Hundertmark", "Tigerkind", "Eisenschwein","Sturmgeist","Schattenblitz","Ritter","Blitzwachter")
var/global/list/tank_names_soviet = tank_names_soviet_table()
/// Returns the list of Soviet tank names.
/proc/tank_names_soviet_table()
	return list("Slavianka", "Katya", "Rodina", "Vernyi", "Krasavets", "Grom","Gvozdika","Tyulpan","Krokodil","Grach","Bereza","Zhuravl","Topol","Bogatyr","Yenot","Orel","Natasha","Molodets","Rusalka","Volga","Molot","Serp","Zubr","Kazak")
var/global/list/tank_names_japanese = list("Banzai", "Satsu-Jin", "Koroshite", "Sakura", "Chibi Chi-to", "I-Go","Bushido","Hinomaru","Shuriken")
var/global/list/tank_names_usa = tank_names_usa_table()
/// Returns the list of American tank names.
/proc/tank_names_usa_table()
	return list("Charlie", "Alpha", "Foxtrot", "Tango", "Echo", "Zipper-maker", "Uncle Sam", "Steel Coffin", "Crusader","Iron Maiden","Thunderbolt","Hellcat","Black Baron","Raging Bull","Bulldog","Whiskey","Fury","Warthog","Sentinel","Cobra","Raptor","Steel Phantom")
var/global/list/tank_names_nato = tank_names_nato_table()
/// Returns the list of NATO phonetic tank names.
/proc/tank_names_nato_table()
	return list("Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Golf", "Hotel", "India", "Juliet", "Kilo", "Lima", "Mike", "November", "Oscar", "Papa", "Quebec", "Romeo", "Sierra", "Tango", "Uniform", "Victor", "Whiskey", "X-ray", "Yankee", "Zulu", "Avalanche", "Bandit", "Cyclone", "Defender", "Eagle", "Falcon", "Guardian", "Havoc", "Ironclad", "Jaguar", "Kodiak", "Lightning", "Maverick", "Nomad", "Panther", "Phantom", "Quicksilver", "Renegade", "Specter", "Sentinel", "Thunderbolt", "Viper", "Warlock", "Xenoh", "Yeti", "Zephyr")


// Gives a vehicle a crew nickname from a per-round list. A restored vehicle
// keeps its saved name, and an exhausted list leaves the name plain instead of
// failing the constructor (which would abort a world load).
/// Returns a crew name for a vehicle, picking from names and removing it when consume is set.
/proc/vehicle_crew_name(base_name, list/names, consume = TRUE)
	if (persistence_saved_atom_construction || !length(names))
		return base_name
	var/picked = pick(names)
	if (consume)
		names -= picked
	return "[base_name] \'[picked]\'"

////////AXIS: MOVEMENT LOOP/////////
/obj/structure/vehicleparts/axis
	var/maxdist = 5 //the highest of length and width
	var/turntimer = 15
	var/doorcode = 0
	var/non_dismantlable = FALSE
	var/movement_processes = 0
	var/amphibious = FALSE
	var/tmp/amphibious_flooded = FALSE
	var/tmp/glaze_warn_at = 0
	var/tmp/fog_warn_at = 0
	var/tmp/skid_cooldown = 0
	var/tmp/had_driver = FALSE
	var/tmp/transforming_vehicle = FALSE
	var/tmp/list/transform_tiles = null
/obj/structure/vehicleparts/axis/ex_act(severity)
	switch(severity)
		if (1.0)
			return
		if (2.0)
			return
		if (3.0)
			return
/*
/obj/structure/vehicleparts/axis/Destroy()
	for(var/obj/structure/vehicleparts/frame/F in components)
		F.axis = null
	wheel = null
	visible_message(SPAN_DANGER("The [name] axis gets wrecked!"))
	qdel(src)
*/
/// Starts the vehicle's movement loop and engine sound, unless a loop was just started.
/obj/structure/vehicleparts/axis/proc/startmovementloop()
	// One that has just run into something has no loop left and may start again at once.
	if (world.time <= lastmovementloop && movement_processes)
		return FALSE
	lastmovementloop = world.time+15
	apply_speed_class()
	if (isemptylist(corners))
		check_corners()
	if (isemptylist(matrix))
		check_matrix()
	moving = TRUE
	movementloop()
	movementsound()

/// Plays the track movement sound repeatedly while the vehicle is moving on tracks.
/obj/structure/vehicleparts/axis/proc/movementsound()
	if (!moving)
		return
	if (istype(wheels[1],/obj/structure/vehicleparts/movement/tracks))
		playsound(loc, 'sound/machines/tank_moving.ogg',100, TRUE)
		spawn(30)
			movementsound()

/// Runs one step of the vehicle movement loop, stopping it if a wheel is broken.
/// Returns the step delay in deciseconds for an amphibious vehicle swimming over open water.
/obj/structure/vehicleparts/axis/proc/water_propulsion_delay()
	return VEHICLE_AMPHIBIOUS_SWIM_DELAY

/// Returns TRUE when turf T carries a non-dense cover bridge or deck over water.
/obj/structure/vehicleparts/axis/proc/turf_has_water_cover(turf/T)
	if (!T)
		return FALSE
	for (var/obj/covers/CV in T)
		if (!CV.density)
			return TRUE
	return FALSE

/// Returns TRUE when every hull frame of this amphibious vehicle has closed doors/ramps, no breaches, and > 25% wall integrity.
/obj/structure/vehicleparts/axis/proc/amphibious_hull_sealed()
	if (joints_out > 0)
		return FALSE
	var/total_hp = 0
	var/total_max = 0
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (FR.axis != src)
			continue
		if (FR.broken || FR.doors_open() || length(FR.breached_walls))
			return FALSE
		for (var/side in list("front", "back", "left", "right"))
			var/list/W = FR.wall_list(side)
			if (!W || !W[1])
				continue
			if (W[5] <= 0 || W[7])
				return FALSE
			var/full = max(1, FR.wall_full_health(side))
			total_hp += max(0, W[5])
			total_max += full
	if (total_max > 0 && (total_hp * 100 / total_max) <= 25)
		return FALSE
	return TRUE

/// Returns TRUE when any hull frame is currently floating over uncovered deep water.
/obj/structure/vehicleparts/axis/proc/amphibious_over_deep_water()
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (FR.axis != src)
			continue
		var/turf/T = get_turf(FR)
		if (T && istype(T, /turf/floor/beach/water/deep) && !turf_has_water_cover(T))
			return TRUE
	return FALSE

/// Returns TRUE when any hull frame is currently on uncovered open water.
/obj/structure/vehicleparts/axis/proc/amphibious_in_water()
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (FR.axis != src)
			continue
		var/turf/T = get_turf(FR)
		if (T && is_open_water(T) && !istype(T, /turf/floor/trench/flooded) && !turf_has_water_cover(T))
			return TRUE
	return FALSE

/// Returns TRUE when this amphibious axis can safely enter water turf T.
/obj/structure/vehicleparts/axis/proc/can_enter_water(turf/T)
	if (!T || T.density)
		return FALSE
	if (turf_has_water_cover(T))
		return TRUE
	if (!is_open_water(T))
		return FALSE
	if (istype(T, /turf/floor/beach/water/deep/saltwater/breakers))
		return FALSE
	if (!amphibious || amphibious_flooded)
		return FALSE
	if (!amphibious_hull_sealed())
		return FALSE
	return TRUE

/// Stalls propulsion and evacuates occupants if an amphibious hull floods in deep water.
/obj/structure/vehicleparts/axis/proc/amphibious_flood_fail()
	if (!amphibious || amphibious_flooded || !amphibious_over_deep_water())
		return FALSE
	amphibious_flooded = TRUE
	moving = FALSE
	currentspeed = 0
	if (engine && engine.on)
		engine.on = FALSE
		engine.update_icon()
	stopmovementloop()
	visible_message(SPAN_DANGER("\The [name] floods and stalls in deep water!"))
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (FR.axis == src && length(FR.opening_walls()))
			FR.set_doors_open(TRUE)
	var/list/occupants = list()
	for (var/mob/living/M in transporting)
		if (!QDELETED(M))
			occupants |= M
	for (var/obj/structure/vehicleparts/frame/FR in components)
		var/turf/FT = get_turf(FR)
		if (!FT)
			continue
		for (var/mob/living/M in storey_contents(FT, src))
			if (!QDELETED(M))
				occupants |= M
	if (driver && !QDELETED(driver))
		occupants |= driver
	for (var/mob/living/M in occupants)
		if (M.buckled)
			if (istype(M.buckled, /obj/structure/bed))
				var/obj/structure/bed/B = M.buckled
				B.user_unbuckle_mob(M)
			else
				SET_LAZY_ON(M, buckled, null)
		var/turf/eject_turf = null
		for (var/turf/cand in range(2, get_turf(M)))
			if (!cand || cand.density || istype(cand, /turf/floor/beach/water/deep/saltwater/breakers))
				continue
			if (locate(/obj/structure/vehicleparts/frame) in cand)
				continue
			var/blocked = FALSE
			for (var/obj/O in storey_contents(cand, src))
				if (O.density)
					blocked = TRUE
					break
			if (blocked)
				continue
			if (!is_open_water(cand))
				eject_turf = cand
				break
			if (!eject_turf)
				eject_turf = cand
		if (eject_turf)
			M.forceMove(eject_turf)
		to_chat(M, SPAN_DANGER("Water rushes into \the [name]! You scramble free of the flooding hull!"))
	SET_LAZY(driver, null)
	return TRUE

/// Checks whether a floating amphibious APC has lost watertight integrity over deep water.
/obj/structure/vehicleparts/axis/proc/check_amphibious_flooding()
	if (!amphibious || amphibious_flooded)
		return FALSE
	if (!amphibious_over_deep_water())
		return FALSE
	if (amphibious_hull_sealed())
		return FALSE
	return amphibious_flood_fail()

/// Pure predicate: returns TRUE when this vehicle may continue running without a seated driver.
/obj/structure/vehicleparts/axis/proc/can_run_unmanned()
	return FALSE

/// Returns TRUE when an active ground driver is missing, dead, unconscious, or disconnected.
/obj/structure/vehicleparts/axis/proc/driver_lost_control()
	if (can_run_unmanned())
		return FALSE
	if (driver)
		if (QDELETED(driver) || driver.stat != CONSCIOUS || (driver.ckey && driver.ssd_check()))
			return TRUE
		if (!steer_any_driver && wheel?.drivingchair && driver.buckled != wheel.drivingchair)
			return TRUE
		return FALSE
	if (had_driver && !ship)
		return TRUE
	return FALSE

/// Cuts propulsion immediately on driver incapacitation or disconnect.
/obj/structure/vehicleparts/axis/proc/enforce_driver_cutoff()
	if (driver && !QDELETED(driver))
		had_driver = TRUE
	if (!driver_lost_control())
		return FALSE
	had_driver = FALSE
	if (engine && engine.on && !can_run_unmanned())
		engine.on = FALSE
		engine.update_icon()
	currentspeed = 0
	moving = FALSE
	stopmovementloop()
	return TRUE

/// Returns TRUE if any wheel or frame currently rests on black ice / glazed surface.
/obj/structure/vehicleparts/axis/proc/on_glaze_surface()
	var/is_tracked = running_gear() == "tracks"
	for (var/obj/structure/vehicleparts/movement/MV in wheels)
		var/turf/WT = get_turf(MV)
		if (WT && vehicle_glaze_traction(WT, MV.is_track()) == "glaze")
			return TRUE
	for (var/obj/structure/vehicleparts/frame/FR in components)
		var/turf/FT = get_turf(FR)
		if (FT && vehicle_glaze_traction(FT, is_tracked) == "glaze")
			return TRUE
	return FALSE

/// Checks black-ice warning and safe-checked 1-tile lateral skid at high gear on wheeled/halftrack axes.
/obj/structure/vehicleparts/axis/proc/glaze_lateral_skid_check()
	if (ship || !uses_load_factor() || istype(src, /obj/structure/vehicleparts/axis/aircraft) || tipped || transforming_vehicle || ground_edge_asking)
		return FALSE
	if (currentspeed <= 0 || amphibious_in_water())
		return FALSE
	if (!on_glaze_surface())
		return FALSE
	var/gear = running_gear()
	if (gear == "tracks")
		if (driver && world.time >= glaze_warn_at)
			glaze_warn_at = world.time + 100
			to_chat(driver, SPAN_WARNING("Black ice! Your tracks grip better than tyres, but turns and braking stay slick."))
		return FALSE
	if (driver && world.time >= glaze_warn_at)
		glaze_warn_at = world.time + 80
		to_chat(driver, SPAN_WARNING("Black ice! Ease off the throttle before \the [name] skids sideways!"))
	if (currentspeed < 3 || world.time < skid_cooldown)
		return FALSE
	if (!prob(VEHICLE_GLAZE_SKID_CHANCE))
		return FALSE
	var/side_dir = pick(turn(dir, 90), turn(dir, -90))
	add_transporting()
	for (var/atom/movable/M in (transporting | components))
		if (QDELETED(M) || !isturf(M.loc))
			return FALSE
		if (!get_step(M.loc, side_dir))
			return FALSE
	for (var/obj/structure/vehicleparts/frame/FR in components)
		if (QDELETED(FR) || FR.axis != src)
			continue
		var/turf/ST = get_turf(FR)
		var/turf/DT = get_step(ST, side_dir)
		if (!DT || DT.x <= 1 || DT.x >= world.maxx || DT.y <= 1 || DT.y >= world.maxy)
			return FALSE
		if (DT.density || canal_step_blocked(ST, DT))
			return FALSE
		var/area/A = get_area(DT)
		if (map && A && map.caribbean_blocking_area_types.Find(A.type) && !map.faction1_can_cross_blocks() && !map.faction2_can_cross_blocks())
			return FALSE
		if (map && map.check_caribbean_block(driver, DT))
			return FALSE
		if (is_open_water(DT) && !turf_has_water_cover(DT) && !istype(DT, /turf/floor/trench/flooded))
			if (!amphibious || !can_enter_water(DT))
				return FALSE
		for (var/obj/O in storey_contents(DT, src))
			if (vehicle_ground_leaves(O, DT, src))
				continue
			if ((O in transporting) || (O in components) || (O in wheels))
				continue
			if (O.density)
				return FALSE
		if (map && map.terrain_height_file && abs(terrain_height_at(DT) - terrain_height_at(ST)) > 1)
			return FALSE
	if (can_tip() && slope_tip_chance() > 0)
		return FALSE
	skid_cooldown = world.time + 50
	if (offset_drive)
		vehicle_offset_square()
	for (var/atom/movable/M in (transporting | components))
		if (QDELETED(M) || !isturf(M.loc))
			continue
		var/turf/DT = get_step(M.loc, side_dir)
		if (DT)
			M.forceMove(DT)
	visible_message(SPAN_WARNING("\The [name] skids sideways on the black ice!"))
	return TRUE

/// Checks whether a low-clearance car fording deep floodwater or surf floods its air intake and stalls. Returns TRUE when stalled.
/obj/structure/vehicleparts/axis/proc/check_fording_stall(force_stall = FALSE)
	// Amphibious APCs, high-clearance heavy vehicles, tanks, half-tracks, steam engines and electric rovers ford without intake stall.
	if (amphibious)
		return FALSE
	if (!istype(src, /obj/structure/vehicleparts/axis/car) || istype(src, /obj/structure/vehicleparts/axis/car/halftrack))
		return FALSE
	if (!engine || !engine.on || runs_on_steam() || istype(engine, /obj/structure/engine/internal/electric_drive))
		return FALSE
	if (running_gear() != "wheels")
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!isturf(F.loc))
			continue
		var/turf/T = F.loc
		// Bridges and laid floors carry the car dry above the water.
		if (locate(/obj/covers) in T)
			continue
		var/deep_ford = is_open_water(T)
		if (!deep_ford && standing_water_delay(T) >= 3)
			deep_ford = TRUE
		if (deep_ford && currentspeed >= 3 && (force_stall || prob(20)))
			engine.on = FALSE
			engine.currentspeed = 0
			engine.currentpower = 0
			engine.update_icon()
			offset_quiet_stop = TRUE
			moving = FALSE
			currentspeed = 0
			visible_message(SPAN_WARNING("Water splashes into \the [engine]'s intake as \the [src] hits the deep water at speed, stalling it!"))
			return TRUE
	return FALSE

/obj/structure/vehicleparts/axis/proc/movementloop()
	if (enforce_driver_cutoff())
		return
	if (check_amphibious_flooding())
		return
	if (moving && !movement_processes)
		// check_engine() weighs the vehicle for this step.
		movement_processes++
		var/speed_before = currentspeed
		if (do_vehicle_check() && currentspeed > 0)
			for (var/obj/structure/vehicleparts/movement/W in wheels)
				if (W.broken)
					moving = FALSE
					movement_processes--
					stopmovementloop()
					return
				else
					W.update_icon()
			hull_run(TRUE)
			fog_headlight_warning()
			if (do_move())
				// Every tile driven wears the running gear (vehicle_wear.dm).
				wear_running_gear()
				check_fording_stall()
				outbreak_heard()
				glaze_lateral_skid_check()
			// Boarding or unloading on the way changes the pace (vehicle_load.dm).
			if (amphibious && amphibious_in_water())
				vehicle_m_delay = water_propulsion_delay()
			else if (uses_load_factor() && currentspeed > 0)
				var/loaded_delay = get_speed()
				if (loaded_delay > 0)
					vehicle_m_delay = loaded_delay
		else
			// A crash or a stall at speed throws riders off the roof.
			if (speed_before >= 2)
				deck_jolt(speed_before >= 3 ? 100 : 50, reverse ? OPPOSITE_DIR(dir) : dir, "The sudden stop throws you off!")
			currentspeed = 0
			moving = FALSE
			movement_processes--
			stopmovementloop()
			return
		spawn(vehicle_m_delay+1)
			movement_processes--
			movementloop()
			return
	else
		// Braked to a stop, or the driver left the wheel.
		if (!moving)
			had_driver = FALSE
			hull_run(FALSE)
		return

/// Stops the vehicle, resets its speed and updates its wheel icons.
/obj/structure/vehicleparts/axis/proc/stopmovementloop()
	moving = FALSE
	currentspeed = 0
	glide_rest()
	hull_run(FALSE)
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		W.update_icon()
	return

/// Recalculates and returns the total weight of the vehicle from its frames.
/obj/structure/vehicleparts/axis/proc/get_weight()
	current_weight = 5
	for(var/obj/structure/vehicleparts/frame/FR in components)
		current_weight += FR.total_weight()
	return current_weight

/// Returns TRUE when the vehicle may move: it has a working engine and enough unbroken wheels.
// TRUE while she moves apart from what stands on the tiles under her (a
// submarine down the water storeys): nothing there is hit, crushed or carried.
/// Returns TRUE when the vehicle moves apart from the ground and what stands on it.
/obj/structure/vehicleparts/axis/proc/moves_apart()
	return FALSE

/obj/structure/vehicleparts/axis/proc/do_vehicle_check()
	if (ground_edge_asking)
		return FALSE
	// A corner standing on a jack holds the vehicle still (vehicle_electrics.dm).
	var/obj/structure/vehicleparts/frame/up = jacked_frame()
	if (up)
		visible_message(SPAN_WARNING("\The [name] can't move, it stands on a jack."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	// Rolled over onto its side (vehicle_tipping.dm).
	if (tipped)
		visible_message(SPAN_WARNING("\The [name] can't move, it lies on its side."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	// A ramp let down or another joint out holds it still (vehicle_joints.dm).
	if (joints_out > 0)
		visible_message(SPAN_WARNING("\The [name] can't move until its ramp is raised."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	// A padlock through a wheel holds it too (vehicle_part_locks.dm).
	if (chained_frame())
		visible_message(SPAN_WARNING("\The [name] can't move, a wheel is locked."))
		moving = FALSE
		stopmovementloop()
		return FALSE
	if (amphibious && !amphibious_in_water() && amphibious_flooded && amphibious_hull_sealed())
		amphibious_flooded = FALSE
	if (check_amphibious_flooding())
		return FALSE
	if (check_engine())
		if (wheels.len < 4)
			moving = FALSE
			stopmovementloop()
			return FALSE
		for(var/obj/structure/vehicleparts/movement/MV in wheels)
			if (MV.broken)
				visible_message(SPAN_WARNING("\The [name] can't move, a [MV.ntype] is broken!"))
				moving = FALSE
				stopmovementloop()
				return FALSE
			if (MV.ntype == "track")
				var/turf/TF = get_turf(MV)
				if (TF && !is_open_water(TF))
					if (istype(TF, /turf/floor/grass/jungle))
						TF.ChangeTurf (/turf/floor/dirt/jungledirt)
					else if (istype(TF, /turf/floor/grass))
						TF.ChangeTurf (/turf/floor/dirt)
					else if (istype(TF, /turf/floor/dirt/ploughed/flooded))
						TF.ChangeTurf (/turf/floor/dirt/flooded)
					else if (istype(TF, /turf/floor/dirt/ploughed))
						TF.ChangeTurf (/turf/floor/dirt)
		// Banks, cliffs and climbs too steep for the load (vehicle_ground.dm).
		var/grade_refusal = terrain_grade_refusal()
		if (grade_refusal)
			if (driver)
				to_chat(driver, SPAN_WARNING(grade_refusal))
			moving = FALSE
			stopmovementloop()
			return FALSE
		for(var/obj/structure/vehicleparts/frame/FR in components)
			var/turf/T = get_turf(get_step(FR.loc,dir))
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
			if (reverse)
				T = get_turf(get_step(FR.loc,OPPOSITE_DIR(dir)))
			outbreak_wake_cars(T)
			if (!T || canal_step_blocked(get_turf(FR), T))
				// Off a linked map edge it drives on into the land beyond (ground_crossing.dm).
				if (!T && !reverse)
					ground_edge_drive_on(FR, dir)
				moving = FALSE
				stopmovementloop()
				return FALSE
			// A mine laid up on a building's storey or down in its cellar is not under the wheels (vehicle_ground.dm).
			for (var/obj/item/mine/at/MAT in T) // any storey: vehicle_ground_leaves() checks the storey
				if (vehicle_ground_leaves(MAT, T, src))
					continue
				if (MAT.anchored)
					MAT.trigger(FR)
				else
					qdel(MAT)
					visible_message(SPAN_WARNING("\The [src] crushes \the [MAT]!"),SPAN_WARNING("You crush \the [MAT]!"))
			for (var/obj/item/mine/boobytrap/MAT in T) // any storey: vehicle_ground_leaves() checks the storey
				if (MAT.anchored && !vehicle_ground_leaves(MAT, T, src))
					qdel(MAT)
			for (var/obj/item/mine/ap/MAT in T) // any storey: vehicle_ground_leaves() checks the storey
				if (MAT.anchored && !vehicle_ground_leaves(MAT, T, src))
					qdel(MAT)
			var/turf/TT = get_turf(get_step(T, dir))
			if (reverse)
				TT = get_turf(get_step(T,OPPOSITE_DIR(dir)))
			// A linked edge can receive this step. Only the lookahead is
			// outside the map; the next movement check handles departure.
			if (!TT && (reverse || !driver || !ground_crossing_kind() || !ground_edge_destination(T, dir)))
				moving = FALSE
				stopmovementloop()
				return FALSE
			for (var/obj/item/weapon/grenade/G in storey_contents(TT, src))
				if (G.active)
					G.prime()
			for (var/obj/item/weapon/grenade/GG in storey_contents(T, src))
				if (GG.active)
					GG.prime()
			// Whoever stands on the tile it comes onto now, so that it is seen to touch them.
			var/turf/onto = get_step(FR, ram_dir())
			for(var/mob/living/L in onto) // any storey: the storey is checked below
				// Nobody up on a building's storey or down in its cellar is hit (vehicle_ground.dm).
				if (vehicle_ground_leaves(L, onto, src))
					continue
				var/protec = FALSE
				for (var/obj/structure/vehicleparts/frame/FRR in L.loc)
					protec = TRUE
				if (!protec)
					hit_body(L, FR)
					// No room beside it or ahead: whoever stays would ride along.
					if (!QDELETED(L) && L.loc == onto && !L.buckled)
						clear_body(L)
			clear_bodies(FR)

			// Walls, pillars and doors in the way take a ram (vehicle_ram.dm).
			if (!vehicle_ram(FR, T))
				moving = FALSE
				stopmovementloop()
				return FALSE
			for(var/obj/structure/O in T) // any storey: vehicle_ground_leaves() checks the storey
				if (vehicle_ground_leaves(O, T, src))
					continue
				var/done = FALSE
				for (var/obj/structure/vehicleparts/frame/FM in O.loc)
					done = TRUE
					// A folded wing section rides as cargo over its own frame (vehicle_joints.dm).
					if (FM.axis != src && !(FM in transporting))
						visible_message(SPAN_WARNING("\The [src] hits \the [O]!"),SPAN_WARNING("You hit \the [O]!"))
						moving = FALSE
						stopmovementloop()
						return FALSE
				if (!done)
					if (O.density && !(O in transporting))
						if (O.crushable && istype(src, /obj/structure/vehicleparts/axis/heavy))
							visible_message(SPAN_WARNING("\The [src] crushes \the [O]!"),SPAN_WARNING("You crush \the [O]!"))
							qdel(O)
						else
							visible_message(SPAN_WARNING("\The [src] hits \the [O]!"),SPAN_WARNING("You hit \the [O]!"))
							return FALSE
					else if (!O.density && !(O in transporting))
						if (O.crushable)
	//						visible_message(SPAN_WARNING("\the [src] crushes \the [O]!"),SPAN_WARNING("You crush \the [O]!"))
							qdel(O)

			if (T.density)
				visible_message(SPAN_WARNING("\The [src] hits \the [T]!"),SPAN_WARNING("You hit \the [T]!"))
				moving = FALSE
				stopmovementloop()
				return FALSE
			for(var/obj/covers/CV in T)
				if (CV.density)
					visible_message(SPAN_WARNING("\the [src] hits \the [CV]!"),SPAN_WARNING("You hit \the [CV]!"))
					moving = FALSE
					stopmovementloop()
					return FALSE
			for(var/obj/item/ammo_casing/AC in T) // any storey: vehicle_ground_leaves() checks the storey
				if(!AC.BB && !vehicle_ground_leaves(AC, T, src))
					qdel(AC) //to prevent the "empty empty empty empty"... spam
			// Items two tiles ahead are pushed aside, or crushed where there is no room, unless they ride on a frame of
			// this vehicle: a long hull's rear frames look ahead onto its own
			// nose before the first move has filled transporting.
			if (!(locate(/obj/structure/vehicleparts/frame) in TT))
				for(var/obj/item/I in TT) // any storey: vehicle_ground_leaves() checks the storey
					if (!(I in transporting) && !istype(I, /obj/item/weapon/grenade) && !vehicle_ground_leaves(I, TT, src) && !clear_way(I))
						qdel(I)
			for(var/obj/effect/fire/BO in T) // any storey: vehicle_ground_leaves() checks the storey
				if (!(BO in transporting) && !vehicle_ground_leaves(BO, T, src))
					qdel(BO)
			var/canpass = turf_has_water_cover(T)
			if (!canpass && is_open_water(T) && !istype(T, /turf/floor/trench/flooded))
				if (istype(T, /turf/floor/beach/water/deep/saltwater/breakers))
					if (driver)
						to_chat(driver, SPAN_WARNING("The surf breaks too hard there for \the [name] to enter."))
					moving = FALSE
					stopmovementloop()
					return FALSE
				if (amphibious)
					if (!can_enter_water(T))
						if (driver)
							if (amphibious_flooded)
								to_chat(driver, SPAN_WARNING("\The [name] is flooded and cannot swim!"))
							else if (!amphibious_hull_sealed())
								to_chat(driver, SPAN_WARNING("Seal all doors and hatches (hull integrity above 25%) before entering water!"))
						moving = FALSE
						stopmovementloop()
						return FALSE
					canpass = TRUE
				else if (!istype(T, /turf/floor/beach/water/deep) && T.density == FALSE)
					canpass = TRUE
				else
					moving = FALSE
					stopmovementloop()
					return FALSE
			else if (T.density == FALSE || istype(T, /turf/floor/trench/flooded))
				canpass = TRUE
			else
				moving = FALSE
				stopmovementloop()
				return FALSE
		return TRUE
	else
		moving = FALSE
		stopmovementloop()
		return FALSE

// The stall says what is too heavy, so a builder knows to fit a bigger
// engine (its examine text shows its pulling power) or lighten the load.
/// Returns why an engine pulling power cannot move weight on this vehicle, or null.
/obj/structure/vehicleparts/axis/proc/engine_load_refusal(weight, power)
	if (weight > power)
		return "\The [engine] struggles and stalls: the vehicle weighs [round(weight)], more than the [round(power)] its engine can pull. Fit a bigger engine or lighten the load."
	// What it tows rolls on its own wheels: the frame bears only its own weight.
	var/own = weight - towed_weight()
	if (own > maxpower)
		return "\The [engine] struggles and stalls: the vehicle weighs [round(own)], more than the [round(maxpower)] its frame can carry. Lighten the load."
	return null

// The weight engine E pulls on this vehicle: torque-scaled on land
// (vehicle_pull_power(), engines.dm).
/// Returns the pulling power of engine E, by default this vehicle's engine.
/obj/structure/vehicleparts/axis/proc/engine_pull_power(obj/structure/engine/E = engine)
	return E ? E.vehicle_pull_power() : 0

/// Says why the engine stalls under too much weight.
/obj/structure/vehicleparts/axis/proc/engine_overload_message(text)
	visible_message(SPAN_WARNING(text))

/// Returns TRUE when the running engine is left on as user gets whoever drives out of the driver's seat. On the ground it is switched off.
/obj/structure/vehicleparts/axis/proc/runs_on_unmanned(mob/user)
	return FALSE

/// Returns TRUE when the engine exists, has fuel and can pull the vehicle's weight.
/obj/structure/vehicleparts/axis/proc/check_engine()
	if (!engine)
		return FALSE
	if (engine && !engine.fueltank)
		engine.on = FALSE
		return FALSE
	var/weight = get_weight()
	var/overload = engine_load_refusal(weight, engine_pull_power())
	if (overload)
		engine_overload_message(overload)
		return FALSE
	else
		if (engine && engine.fueltank && engine.fueltank.reagents && engine.fueltank.reagents.total_volume <= 0)
			engine.fueltank.reagents.total_volume = 0
			engine.on = FALSE
			return FALSE
		else
			if (engine.on)
				return TRUE
			else
				return FALSE

/// Moves the whole vehicle and everything aboard one step in its direction.
/obj/structure/vehicleparts/axis/proc/do_move()
	if (transforming_vehicle)
		return FALSE
	// Tied down on a ship or a flatcar (craft/vehicle_lashing.dm).
	var/lashed_why = lashed_drive_refusal()
	if (lashed_why)
		visible_message(SPAN_WARNING(lashed_why))
		return FALSE
	add_transporting()
	var/m_dir = reverse ? OPPOSITE_DIR(dir) : dir
	var/list/origins = list()
	var/list/destinations = list()
	var/list/move_turfs = list()
	var/list/exterior_grenades = list()
	for (var/atom/movable/M in (transporting | components))
		if (QDELETED(M))
			continue
		if (!isturf(M.loc))
			return FALSE
		var/turf/destination = get_step(M.loc, m_dir)
		if (!destination)
			return FALSE
		origins[M] = M.loc
		destinations[M] = destination
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (QDELETED(F) || F.axis != src)
			continue
		var/turf/source_turf = origins[F]
		var/turf/destination = destinations[F]
		if ((source_turf.vehicle_transforming && !QDELETED(source_turf.vehicle_transforming)) || (destination.vehicle_transforming && !QDELETED(destination.vehicle_transforming)))
			return FALSE
		move_turfs |= source_turf
		move_turfs |= destination
		for (var/obj/item/weapon/grenade/G in storey_contents(destination, src))
			if (G.loc == destination && !(G in transporting) && !QDELETED(G))
				exterior_grenades[G] = destination
	transforming_vehicle = TRUE
	transform_tiles = move_turfs
	for (var/turf/T in move_turfs)
		T.vehicle_transforming = src
	// Its own step keeps the glide it holds on what it carries (craft/glide.dm).
	if (!glide_was)
		glide_was = list()
	var/list/was_holder = craft_glide_holder
	craft_glide_holder = glide_was
	var/list/wiring_carry = craft_rigid_begin(origins)
	try
		for (var/obj/item/weapon/grenade/G in exterior_grenades)
			G.mark_vehicle_exterior(src, exterior_grenades[G])
		for (var/atom/movable/M in transporting)
			if (QDELETED(M) || M.loc != origins[M])
				continue
			if ((istype(M, /obj/structure) || istype(M, /obj/item)) && (!istype(M, /obj/structure/vehicleparts/frame) || frame_rides_as_cargo(M)) && (!istype(M, /obj/structure/vehicleparts/movement) || istype(M, /obj/structure/vehicleparts/movement/sail)) && !istype(M, /obj/structure/wild))
				var/obj/MO = M
				MO.forceMove(destinations[MO])
				if (QDELETED(MO))
					continue
				if (vehicle_sync_part_dir(MO))
					MO.dir = dir
					MO.update_icon()
			if (istype(M, /obj/structure/vehicleparts/movement) && !istype(M, /obj/structure/vehicleparts/movement/sail))
				var/obj/structure/vehicleparts/movement/MV = M
				if (MV.reversed)
					MV.dir = OPPOSITE_DIR(dir)
				else
					MV.dir = dir
				MV.forceMove(destinations[MV])
				if (QDELETED(MV))
					continue
				MV.update_icon()
			if (istype(M, /mob/living))
				var/mob/living/ML = M
				ML.forceMove(destinations[ML])
				if (QDELETED(ML))
					continue
				if(ML.using_object && istype(ML.using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
					var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = ML.using_object
					HMG.update_pixels(ML)
		for (var/obj/F in components)
			if (QDELETED(F) || F.loc != origins[F])
				continue
			F.dir = dir
			F.forceMove(destinations[F])
			if (QDELETED(F))
				continue
			F.update_icon()

	catch(var/exception/e)
		craft_glide_holder = was_holder
		release_transform_tiles(move_turfs)
		craft_rigid_settle(wiring_carry)
		throw e
	craft_glide_holder = was_holder
	release_transform_tiles(move_turfs)
	craft_rigid_settle(wiring_carry)
	glide_step(origins)
	refresh_passenger_vision()
	deck_clearance(OPPOSITE_DIR(m_dir))
	if (rover_trailers.len)
		rover_trailers_follow(src)
	// Each tile driven costs fuel (vehicle_fuel.dm).
	burn_drive_fuel()
	// Across a steep slope it can roll downhill (vehicle_tipping.dm).
	slope_tip_check()
	return TRUE

// Move a modular vehicle within this world; flight/depth policy stays in callers.
// Validate the complete destination set before moving, then carry frames first.
// A failed move restores relocated participants where possible before releasing the guards.
/// Shifts the whole vehicle to target_z, offset by dx and dy. Returns FALSE if it cannot.
/obj/structure/vehicleparts/axis/proc/shift_vehicle_level(target_z, dx = 0, dy = 0)
	if (!target_z || transforming_vehicle)
		return FALSE
	add_transporting(FALSE)
	var/list/movers = list()
	var/list/destinations = list()
	var/list/tiles = list()
	for (var/atom/movable/M in (transporting | components))
		if (QDELETED(M) || !isturf(M.loc))
			continue
		var/turf/D = locate(M.x + dx, M.y + dy, target_z)
		var/turf/origin = M.loc
		if (!D || origin.vehicle_transforming || D.vehicle_transforming)
			return FALSE
		movers += M
		destinations[M] = D
		tiles |= M.loc
		tiles |= D
	var/list/ordered = list()
	for (var/obj/structure/vehicleparts/frame/F in movers)
		ordered += F
	for (var/atom/movable/M in movers)
		if (!istype(M, /obj/structure/vehicleparts/frame))
			ordered += M
	transforming_vehicle = TRUE
	transform_tiles = tiles
	for (var/turf/T in tiles)
		T.vehicle_transforming = src
	var/list/wiring_carry = craft_rigid_begin(movers)
	var/done = FALSE
	try
		done = level_load_transfer(ordered, destinations, TRUE)
	catch (var/exception/e)
		release_transform_tiles(tiles)
		craft_rigid_settle(wiring_carry)
		throw e
	release_transform_tiles(tiles)
	craft_rigid_settle(wiring_carry)
	if (!done)
		return FALSE
	for (var/obj/O in movers)
		O.update_icon()
	refresh_passenger_vision()
	return TRUE

/obj/structure/vehicleparts/axis/Destroy()
	vehicle_axes -= src
	core_destroy_assembly()
	stopmovementloop()
	steer_stop()
	shore_inlet?.unplug_shore()
	glide_give_back(glide_was, null)
	release_transform_tiles(transform_tiles)
	for (var/obj/O in components.Copy())
		if (istype(O, /obj/effect/pseudovehicle))
			var/obj/effect/pseudovehicle/PV = O
			if (PV.link == src)
				SET_LAZY_ON(PV, link, null)
			if (!QDELETED(PV))
				qdel(PV)
		else if (istype(O, /obj/structure/vehicleparts/frame))
			var/obj/structure/vehicleparts/frame/F = O
			if (F.axis == src)
				SET_LAZY_ON(F, axis, null)
	components.Cut()
	for (var/obj/structure/vehicleparts/movement/M in wheels.Copy())
		if (M.axis == src)
			SET_LAZY_ON(M, axis, null)
	wheels.Cut()
	for (var/obj/structure/vehicleparts/movement/sail/M in masts.Copy())
		if (M.axis == src)
			SET_LAZY_ON(M, axis, null)
	masts.Cut()
	if (engine)
		if (engine.key_axis == src)
			SET_LAZY_ON(engine, key_axis, null)
		SET_LAZY(engine, null)
	if (wheel)
		if (wheel.drivingchair && wheel.drivingchair.axis == src)
			SET_LAZY_ON(wheel.drivingchair, axis, null)
		SET_LAZY_ON(wheel, control, null)
		SET_LAZY(wheel, null)
	SET_LAZY(driver, null)
	transporting.Cut()
	corners = list(null, null, null, null)
	matrix.Cut()
	matrix_current_locs.Cut()
	return ..()

// The fork's per-seat movement hooks ran before this branch's final hull/facing.
// Rebuild cones only after a successful complete translation or rotation.
/// Updates the vision cone of every living passenger.
/obj/structure/vehicleparts/axis/proc/refresh_passenger_vision()
	for (var/mob/living/M in transporting)
		if (!QDELETED(M) && get_turf(M))
			M.update_vision_cone()

/// Releases the turfs claimed for a vehicle transformation and ends the transforming state.
/obj/structure/vehicleparts/axis/proc/release_transform_tiles(var/list/tiles)
	for (var/turf/T in tiles)
		if (T.vehicle_transforming == src)
			T.vehicle_transforming = null
	transform_tiles = null
	transforming_vehicle = FALSE

/// Removes turning placeholders outside this vehicle's current turning square.
/obj/structure/vehicleparts/axis/proc/prune_turning_placeholders()
	// Older assemblies filled the entire 5x5 assembler area with placeholders.
	// Keep only this vehicle's current turning square; never remove physical hull parts.
	var/turf/origin = get_turf(src)
	if (origin && maxdist >= 1 && maxdist <= VEHICLE_MAX_TURNING_SQUARE)
		var/end_x = origin.x + ((dir == EAST || dir == SOUTH) ? -1 : 1) * (maxdist - 1)
		var/end_y = origin.y + ((dir == EAST || dir == NORTH) ? -1 : 1) * (maxdist - 1)
		for (var/obj/effect/pseudovehicle/PV in components.Copy())
			if (PV.link == src && (PV.z != origin.z || PV.x < min(origin.x,end_x) || PV.x > max(origin.x,end_x) || PV.y < min(origin.y,end_y) || PV.y > max(origin.y,end_y)))
				components -= PV
				qdel(PV)

/// Rebuilds the list of things carried by the vehicle, optionally triggering mines.
/// Returns FALSE when M on one of the frames is not aboard (an aircraft in the sky, aircraft_surface_flight.dm).
/obj/structure/vehicleparts/axis/proc/cargo_aboard_ok(atom/movable/M)
	return TRUE

/obj/structure/vehicleparts/axis/proc/add_transporting(var/trigger_mines=TRUE)
	transporting = list()
	prune_turning_placeholders()
	var/turf/here = get_turf(src)
	var/list/aboard = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (!F || F.axis != src || !here || F.z != here.z || get_dist(F, here) >= VEHICLE_MAX_TURNING_SQUARE)
			components -= F
			continue
		var/turf/T = get_turf(F)
		for (var/atom/movable/M in T) // any storey: the vehicle frame carries its whole tile
			if (M.loc != T || QDELETED(M) || !M.craft_cargo() || !M.modular_cargo_on(F) || !cargo_aboard_ok(M))
				continue
			// A building's storey over a parked vehicle, and what is on it, stays put (vehicle_ground.dm).
			if (vehicle_ground_leaves(M, T, src))
				continue
			if (istype(M, /obj/item/weapon/grenade))
				var/obj/item/weapon/grenade/G = M
				if (G.is_vehicle_exterior(src))
					continue
			if (trigger_mines && istype(M, /obj/item/mine/at))
				var/obj/item/mine/at/MAT = M
				if (MAT.anchored)
					MAT.trigger(F)
				else
					qdel(MAT)
					visible_message(SPAN_WARNING("\The [src] crushes \the [MAT]!"),SPAN_WARNING("You crush \the [MAT]!"))
			if (trigger_mines && istype(M, /obj/item/mine/boobytrap))
				var/obj/item/mine/boobytrap/BAT = M
				if (BAT.anchored)
					qdel(BAT)
					visible_message(SPAN_WARNING("\The [src] crushes \the [BAT]!"),SPAN_WARNING("You crush \the [BAT]!"))
			if (trigger_mines && istype(M, /obj/item/mine/ap))
				var/obj/item/mine/ap/BAT = M
				if (BAT.anchored)
					qdel(BAT)
					visible_message(SPAN_WARNING("\The [src] crushes \the [BAT]!"),SPAN_WARNING("You crush \the [BAT]!"))
			if ((istype(M, /mob/living) || istype(M, /obj/structure) || istype(M, /obj/item) || istype(M, /obj/machinery)) && !aboard[M])
				if (!istype(M, /obj/structure/sign/traffic/zebracrossing) && !istype(M, /obj/structure/sign/traffic/side) && !istype(M, /obj/structure/sign/traffic/central) && !istype(M, /obj/structure/rails) && !istype(M, /obj/structure/redmailbox) && !istype(M, /obj/structure/gate) && !istype(M, /obj/structure/lamp/lamppost_small/) && !istype(M, /obj/structure/lamp/lamp_big/alwayson) && !istype(M, /obj/structure/lamp/lamp_small/alwayson) && !istype(M, /obj/structure/billboard) && !istype(M, /obj/structure/multiz) && !istype(M, /obj/structure/vessel_lever))
					if (istype(M, /obj/structure/vehicleparts/frame))
						var/obj/structure/vehicleparts/frame/other = M
						if (other.axis != src && !other.wing_folded)
							continue
					if (istype(M, /obj/structure/vehicleparts/movement))
						var/obj/structure/vehicleparts/movement/other = M
						if (other.axis && other.axis != src)
							continue
					aboard[M] = TRUE
					transporting += M
	return transporting.len

/obj/structure/vehicleparts/axis/MouseDrop(var/obj/structure/vehicleparts/frame/VP)
	if (istype(VP, /obj/structure/vehicleparts/frame) && !VP.axis)
		if (!persistence_movement_allowed(src, VP)) return FALSE
		playsound(loc, 'sound/effects/lever.ogg',100, TRUE)
		to_chat(usr, "You connect \the [src] to \the [VP].")
		SET_LAZY_ON(VP, axis, src)
		VP.anchored = TRUE
		components += VP
		VP.name = "[name] axis"
		if (!persistence_set_loc(VP)) return FALSE
		return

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

/// Computes the vehicle's turning matrix size from its corners. Returns FALSE if the corners are incomplete.
/obj/structure/vehicleparts/axis/proc/check_matrix()
	if (corners[1] == null || corners[2] == null || corners[3] == null || corners[4] == null)
		world.log << "ERROR BUILDING MATRIX! (Incomplete Corner List)"
		return FALSE
	if (dir == NORTH || dir == SOUTH)
		matrix_l = abs(corners[2].x-corners[1].x)+1
		matrix_h = abs(corners[4].y-corners[2].y)+1
	else if (dir == WEST || dir == EAST)
		matrix_l = abs(corners[2].y-corners[1].y)+1
		matrix_h = abs(corners[4].x-corners[2].x)+1
	var/mside = max(matrix_l, matrix_h)
	if (mside == 0)
		world.log << "ERROR BUILDING MATRIX! (No Size)"
		return FALSE
	else if (mside < 0)
		mside = abs(mside)
	var/locx = 1
	var/locy = 1
	for (locx in 1 to maxdist)
		for (locy in 1 to maxdist)
			matrix += list("[locx],[locy]" = list(null,locx,locy, "[locx],[locy]"))
			locy++
		locx++
	var/obj/FFL = corners[2]
	if (!istype(corners[2], /obj/structure/vehicleparts/frame) && !istype(corners[2], /obj/effect/pseudovehicle))

		world.log << "ERROR BUILDING MATRIX! (Front-Left doesn't exist)"
		return FALSE
	// Rows back and columns right from the front-left corner, whichever way it faces (do_matrix() reads them so).
	var/sideways = FFL.dir == EAST || FFL.dir == WEST
	for (var/obj/O in components)
		if (!istype(O, /obj/structure/vehicleparts/frame) && !istype(O, /obj/effect/pseudovehicle))
			continue
		var/back = abs(sideways ? O.x - FFL.x : O.y - FFL.y) + 1
		var/right = abs(sideways ? O.y - FFL.y : O.x - FFL.x) + 1
		matrix["[back],[right]"] = list(O, back, right, "[back],[right]")

	return TRUE

/// Finds the four corner frames of the vehicle.
/obj/structure/vehicleparts/axis/proc/check_corners()
	corners = list(null, null, null, null) //Front-Right, Front-Left, Back-Right,Back-Left; FR, FL, BR, BL
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/sides = ""
		var/turf/T1 = get_turf(get_step(F,NORTH))
		for (var/i in list(NORTH,SOUTH,EAST,WEST))
			T1 =  get_turf(get_step(F,i))
			for (var/obj/structure/vehicleparts/frame/FF in T1)
				// Between tiles a frame reaches into the next one and is listed there too.
				if (FF.loc == T1 && FF.axis == F.axis)
					sides = "[sides][i]"
		if (length(sides) == 2)
			if (findtext(sides,"1") && findtext(sides,"4")) //SW corner
				switch(dir)
					if (SOUTH) //FR
						corners[1] = F
					if (NORTH) //BL
						corners[4] = F
					if (WEST) //FL
						corners[2] = F
					if (EAST) // BR
						corners[3] = F
			if (findtext(sides,"1") && findtext(sides,"8")) //SE corner
				switch(dir)
					if (SOUTH) //FL
						corners[2] = F
					if (NORTH) //BR
						corners[3] = F
					if (WEST) //BL
						corners[4] = F
					if (EAST) // FR
						corners[1] = F
			if (findtext(sides,"2") && findtext(sides,"4")) //NW corner
				switch(dir)
					if (SOUTH) //BR
						corners[3] = F
					if (NORTH) //FL
						corners[2] = F
					if (WEST) //FR
						corners[1] = F
					if (EAST) // BL
						corners[4] = F
			if (findtext(sides,"2") && findtext(sides,"8")) //NE corner
				switch(dir)
					if (SOUTH) //BL
						corners[4] = F
					if (NORTH) //FR
						corners[1] = F
					if (WEST) //BR
						corners[3] = F
					if (EAST) // FL
						corners[2] = F
	if (corners[1] && corners[2] && corners[3])
		maxdist=1+max(abs(corners[1].x-corners[2].x),abs(corners[1].y-corners[3].y),abs(corners[1].y-corners[2].y),abs(corners[1].x-corners[3].x))
	for(var/obj/structure/vehicleparts/frame/FM in components)
		for(var/obj/structure/vehicleparts/movement/MV in wheels)
			if (!MV.axis && MV.x == FM.x && MV.y == FM.y && MV.z == FM.z)
				SET_LAZY_ON(MV, axis, src)
				SET_LAZY_ON(MV, connected, FM)
				SET_LAZY_ON(FM, mwheel, MV)
	
	for(var/obj/structure/vehicleparts/movement/MV in wheels)
		//Front-Right, Front-Left, Back-Right,Back-Left; FR, FL, BR, BL
		if (MV.connected == corners[1])
			MV.reversed = FALSE
		else if (MV.connected == corners[2])
			MV.reversed = FALSE
		else if (MV.connected == corners[3])
			if (MV.ntype == "wheel")
				MV.reversed = FALSE
			else
				MV.reversed = TRUE
		else if (MV.connected == corners[4])
			if (MV.ntype == "wheel")
				MV.reversed = FALSE
			else
				MV.reversed = TRUE
		
		// Immediately sync the direction
		if (MV.reversed)
			MV.dir = OPPOSITE_DIR(dir)
		else
			MV.dir = dir
		MV.update_icon()
	if (corners[1] != null && corners[2] != null && corners[3] != null && corners[4] != null)
		return TRUE
	else
		if (!istype(src,/obj/structure/vehicleparts/axis/ship))
			world.log << "ERROR BUILDING CORNER LIST!"
		else if (loc)
			if (!corners[1])
				for(var/obj/effect/pseudovehicle/PVV in locate(loc.x-1,loc.y+1,loc.z)) // any storey: ship corner pseudovehicle marker uses invisibility 101
					corners[1] = PVV
			if (!corners[2])
				for(var/obj/effect/pseudovehicle/PVV in locate(loc.x+3,loc.y+1,loc.z)) // any storey: ship corner pseudovehicle marker uses invisibility 101
					corners[2] = PVV
			if (!corners[3])
				for(var/obj/effect/pseudovehicle/PVV in locate(loc.x+3,loc.y-3,loc.z)) // any storey: ship corner pseudovehicle marker uses invisibility 101
					corners[3] = PVV
			if (!corners[4])
				for(var/obj/effect/pseudovehicle/PVV in locate(loc.x-1,loc.y-3,loc.z)) // any storey: ship corner pseudovehicle marker uses invisibility 101
					corners[4] = PVV
		return FALSE

/// Turns the vehicle from olddir to newdir, left or right per tdir, optionally for user. Returns FALSE if it cannot turn.
/obj/structure/vehicleparts/axis/proc/do_matrix(var/olddir = 0, var/newdir = 0, var/tdir = "none", var/mob/user = null)
	if (transforming_vehicle || tipped || joints_out > 0 || olddir == 0 || newdir == 0 || !(tdir in list("left", "right")))
		return FALSE
	if (isemptylist(corners) && !check_corners())
		return FALSE
	// One saved with its rows and columns swapped, as check_matrix() once wrote them facing east or west, is built anew.
	if (length(matrix) && islist(matrix["2,1"]) && matrix["2,1"][4] != "2,1")
		matrix = list()
	if (isemptylist(matrix) && !check_matrix())
		return FALSE
	if (maxdist < 1 || maxdist > VEHICLE_MAX_TURNING_SQUARE)
		return FALSE
	// Rotation collects membership without triggering movement-only mine effects.
	add_transporting(FALSE)
	var/list/turn_barrels = null
	if (ship)
		var/list/deck = list()
		for (var/obj/structure/vehicleparts/frame/F in components)
			if (F.axis == src)
				deck += get_turf(F)
		turn_barrels = craft_turn_barrels(deck)
		for (var/obj/item/weapon/reagent_containers/glass/barrel/B in transporting.Copy())
			if (!turn_barrels[B])
				transporting -= B
		for (var/obj/item/weapon/reagent_containers/glass/barrel/B in turn_barrels)
			transporting |= B
	matrix_current_locs = list()

	// The turning square is laid out from the front-left frame. The axis normally sits there (assemble()), but one
	// placed on another frame (a factory spawn facing north, a hand-built axis dropped on any frame) would lay the
	// square out from the wrong corner and leave a frame behind on the turn.
	var/turf/axis_turf = get_turf(loc)
	var/obj/structure/vehicleparts/frame/front_left = corners[2]
	if (istype(front_left) && front_left.axis == src && isturf(front_left.loc) && axis_turf && front_left.z == axis_turf.z)
		axis_turf = front_left.loc
	if (!axis_turf)
		return FALSE
	var/dx=1
	var/dy=1
	switch(dir)
		if(NORTH)
			dy = -1
		if(SOUTH)
			dx = -1
		if(EAST)
			dx = -1
			dy = -1

	var/i = 0
	var/j = 0
	for (var/locx=1; locx<=maxdist; locx++)
		for (var/locy=1; locy<=maxdist; locy++)
			var/loc2textv = "[locx],[locy]"
			var/turf/currloc = locate(axis_turf.x + i, axis_turf.y+j, axis_turf.z)
			var/list/tmplist = list()
			for (var/atom/movable/MV in currloc) // any storey: the vehicle frame carries its whole tile
				if (ship && istype(MV, /obj/item/weapon/reagent_containers/glass/barrel))
					if (turn_barrels[MV] == currloc)
						tmplist += MV
					continue
				// Multi-tile bounds appear in each covered turf's contents. Move the anchor once.
				if (MV.loc != currloc)
					continue
				if ((istype(MV, /mob/living) || istype(MV, /obj/structure) || istype(MV, /obj/item) || istype(MV, /obj/effect/pseudovehicle)))
					if ((MV in transporting) || (MV in components) || (MV in wheels))
						tmplist += MV
			matrix_current_locs += list(matrix[loc2textv][4] = list(currloc,tmplist, matrix[loc2textv][4]))
			if(dir == NORTH || dir == SOUTH)
				i+=dx
			else
				j+=dy

		if(dir == NORTH || dir == SOUTH)
			j+=dy
			i = 0
		else
			i+=dx
			j = 0

	// Validate every destination before deleting obstacles or moving any part.
	var/list/turn_destroy = list()
	var/list/turn_turfs = list()
	var/list/turn_exterior_grenades = list()
	var/list/turn_bodies = list()
	for (var/locx=1; locx<=maxdist; locx++)
		for (var/locy=1; locy<=maxdist; locy++)
			var/loc2textv = "[locx],[locy]"
			var/dlocfinding
			dlocfinding = vehicle_rotation_target(maxdist, tdir, loc2textv)
			var/turf/T = matrix_current_locs[dlocfinding][1]
			var/list/source_contents = matrix_current_locs[loc2textv][2]
			if (!T)
				if (source_contents.len)
					return FALSE
				continue
			var/has_hull = FALSE
			for (var/obj/structure/vehicleparts/frame/F in source_contents)
				if (F.axis == src)
					has_hull = TRUE
			if (!has_hull)
				continue
			var/turf/source_turf = matrix_current_locs[loc2textv][1]
			if ((T.vehicle_transforming && !QDELETED(T.vehicle_transforming)) || (source_turf.vehicle_transforming && !QDELETED(source_turf.vehicle_transforming)))
				return FALSE
			turn_turfs |= T
			turn_turfs |= source_turf
			if (T.density)
				return FALSE
			if (canal_step_blocked(source_turf, T))
				return FALSE
			if (ship && !is_open_water(T))
				return FALSE
			if (!ship && is_open_water(T) && !istype(T, /turf/floor/trench/flooded) && !turf_has_water_cover(T))
				if (amphibious)
					if (!can_enter_water(T))
						return FALSE
				else if (istype(T, /turf/floor/beach/water/deep))
					return FALSE
			var/list/todestroy = list()
			for (var/obj/O in T) // any storey: the vehicle frame carries its whole tile
				if (!(O in transporting) && !(O in components) && !(O in wheels))
					if (istype(O, /obj/structure/cable) || istype(O, /obj/item/connector))
						continue
					if (vehicle_ground_leaves(O, T, src))
						continue
					if (ship && istype(O, /obj/item/weapon/reagent_containers/glass/barrel))
						if (craft_barrel_footing(O) == T)
							if (user)
								to_chat(user, SPAN_WARNING("You can't turn in that direction, the way is blocked by [O]!"))
							return FALSE
						continue
					if (istype(O, /obj/item/weapon/grenade))
						turn_exterior_grenades[O] = T
						continue
					if (istype(O, /obj/structure/outbreak_body))
						turn_bodies |= O
						continue
					if (istype(O, /obj/structure/vehicleparts/frame/ship))
						var/obj/structure/vehicleparts/frame/ship/FRM = O
						if (FRM.axis != src)
							if (user)
								to_chat(user, SPAN_WARNING("You can't turn in that direction, the way is blocked by [FRM]!"))
							return FALSE
					if (istype(O, /obj/structure/vehicleparts/frame))
						var/obj/structure/vehicleparts/frame/FRM = O
						if (FRM.axis != src)
							if (user)
								to_chat(user, SPAN_WARNING("You can't turn in that direction, the way is blocked by [FRM]!"))
							return FALSE
					else if (istype(O, /obj/structure/barricade))
						var/obj/structure/barricade/B = O
						if(B.density > 0 && B.health > 600)
							if (user)
								to_chat(user, SPAN_WARNING("You can't turn in that direction, the way is blocked by [B]!"))
							return FALSE
					else if (istype(O, /obj/covers))
						if(O.density)
							if (user)
								to_chat(user, SPAN_WARNING("You can't turn in that direction, the way is blocked by [O]!"))
							return FALSE
					else
						todestroy += O
			for(var/obj/OM in todestroy)
				if (!istype(OM, /obj/structure/sign/traffic/zebracrossing) && !istype(OM, /obj/structure/sign/traffic/side) && !istype(OM, /obj/structure/sign/traffic/central) && !istype(OM, /obj/structure/rails) && !istype(OM, /obj/covers) && !istype(OM, /obj/structure/gate) && !istype(OM, /obj/structure/lamp/lamppost_small/) && !istype(OM, /obj/structure/lamp/lamp_big/alwayson) && !istype(OM, /obj/structure/lamp/lamp_small/alwayson) && !istype(OM, /obj/structure/redmailbox) && !istype(OM, /obj/structure/billboard) && !istype(OM, /obj/structure/multiz) && !istype(OM, /obj/structure/vessel_lever))
					turn_destroy |= OM
	var/list/was_at = list()
	for (var/cell in matrix_current_locs)
		var/list/entry = matrix_current_locs[cell]
		for (var/atom/movable/M in entry[2])
			was_at[M] = entry[1]
	// The swing is drawn by glide_turn(): the engine shows the moves at once.
	glide_turn_hold(was_at)
	var/list/was_glide_holder = craft_glide_holder
	craft_glide_holder = glide_was
	transforming_vehicle = TRUE
	transform_tiles = turn_turfs
	for (var/turf/T in turn_turfs)
		T.vehicle_transforming = src
	var/list/wiring_carry = craft_rigid_begin(was_at)
	// The views aboard turn once she has (naval/sea_view.dm).
	var/views_held = camera_align_hold()
	try
		for (var/obj/item/weapon/reagent_containers/glass/barrel/B in turn_barrels)
			if (B.loc != turn_barrels[B])
				vehicle_offset_refile(B)
		for (var/obj/item/weapon/grenade/G in turn_exterior_grenades)
			G.mark_vehicle_exterior(src, turn_exterior_grenades[G])
		for (var/obj/OM in turn_destroy)
			qdel(OM)
		for (var/obj/structure/outbreak_body/B in turn_bodies)
			clear_body(B)
		dir = newdir
		for (var/obj/structure/vehicleparts/movement/OBB in wheels)
			if (OBB.reversed)
				OBB.dir = OPPOSITE_DIR(dir)
			else
				OBB.dir = dir
		for (var/locx=1; locx<=maxdist; locx++)
			for (var/locy=1; locy<=maxdist; locy++)
				var/loc2textv = "[locx],[locy]"
				var/dlocfind
				dlocfind = vehicle_rotation_target(maxdist, tdir, loc2textv)
	//			world.log << "LOG: currloc: [loc2textv] ([matrix_current_locs[loc2textv][1].x],[matrix_current_locs[loc2textv][1].y]), moving to: [rotation_matrixes5[tdir][loc2textv][1]] ([matrix_current_locs[dlocfind][1].x],[matrix_current_locs[dlocfind][1].y])")
				if (islist(matrix_current_locs[loc2textv][2]))
					var/has_hull = FALSE
					for (var/obj/structure/vehicleparts/frame/F in matrix_current_locs[loc2textv][2])
						if (F.axis == src)
							has_hull = TRUE
					for (var/obj/effect/pseudovehicle/PV in matrix_current_locs[dlocfind][1])
						if (!has_hull)
							continue
						var/turf/toget = matrix_current_locs[dlocfind][1]
						for (var/mob/living/ML in toget) // any storey: the storey is checked below
							// Nobody up on a building's storey or down in its cellar is crushed (vehicle_ground.dm).
							if (!(ML in transporting) && !vehicle_ground_leaves(ML, toget, src))
								hit_body(ML)
								if (!QDELETED(ML) && ML.loc == toget)
									clear_body(ML)
						// Whoever that killed lies here now.
						for (var/obj/structure/outbreak_body/B in toget) // any storey: the storey is checked below
							if (!(B in transporting) && !vehicle_ground_leaves(B, toget, src))
								clear_body(B)
						for (var/obj/structure/ST in toget) // any storey: the storey is checked below
							// A building's storey floors, stairs and what stands on them stay (vehicle_ground.dm).
							if (!ST.density && !istype(ST, /obj/structure/cable) && !(ST in transporting) && !(ST in components) && !vehicle_ground_leaves(ST, toget, src))
								qdel(ST)
					for (var/atom/movable/M in matrix_current_locs[loc2textv][2])
						if (QDELETED(M) || M.loc != matrix_current_locs[loc2textv][1])
							continue
						if (istype(M, /obj/structure/cable))
							var/obj/structure/cable/C = M
							if (C.loc == matrix_current_locs[dlocfind][1] || C.forceMove(matrix_current_locs[dlocfind][1]))
								C.craft_turned(null, tdir == "left" ? 90 : -90)
							continue
						if (!istype(M, /obj/structure/sign/traffic/zebracrossing) && !istype(M, /obj/structure/sign/traffic/side) && !istype(M, /obj/structure/sign/traffic/central) && !istype(M, /obj/structure/rails) && !istype(M,/obj/covers) && !istype(M,/obj/structure/cable) && !istype(M,/obj/structure/gate) && !istype(M, /obj/structure/lamp/lamppost_small/) && !istype(M, /obj/structure/lamp/lamp_big/alwayson) && !istype(M, /obj/structure/lamp/lamp_small/alwayson) && !istype(M, /obj/structure/billboard) && !istype(M, /obj/structure/multiz) && !istype(M, /obj/structure/vessel_lever))
							if (istype(M, /obj/structure/turret/course))
								var/obj/structure/turret/course/C = M
								C.turn_to_dir(tdir)
							var/was_step_x = M.step_x
							var/was_step_y = M.step_y
							M.forceMove(matrix_current_locs[dlocfind][1])
							// Someone part way across a tile is carried to the same place on the turned tile, not left at the same compass offset.
							if (isliving(M) && (was_step_x || was_step_y))
								if (free_view_straights)
									free_view_raised_dirty = TRUE
								M.step_x = tdir == "left" ? -was_step_y : was_step_y
								M.step_y = tdir == "left" ? was_step_x : -was_step_x
							if (istype(M, /obj))
								var/obj/O = M
								// A railing runs along one side of its tile, so it turns with her instead of taking her facing.
								if (istype(O, /obj/structure/railing))
									O.dir = turn(O.dir, tdir == "left" ? 90 : -90)
								else if (!istype(O, /obj/structure/cannon))
									O.dir = dir
								O.deck_quartered(tdir == "left" ? 90 : -90) // 1713/sawmill_facing.dm
								if (istype(O, /obj/structure/vehicleparts/frame))
									var/obj/structure/vehicleparts/frame/FR = O
									if (FR.mwheel)
										FR.mwheel.update_icon()
								O.update_icon()

		for(var/obj/structure/vehicleparts/VP in components)
			VP.dir = dir
			VP.update_icon()

		// People keep their facing on the deck: turned by the same quarter, not set to her bow.
		for(var/mob/living/MB in transporting)
			MB.carried_round(tdir == "left" ? 90 : -90) // craft/craft.dm

	catch(var/exception/e)
		craft_glide_holder = was_glide_holder
		release_transform_tiles(turn_turfs)
		craft_rigid_settle(wiring_carry)
		if (views_held)
			camera_align_release()
		throw e
	craft_glide_holder = was_glide_holder
	release_transform_tiles(turn_turfs)
	craft_rigid_settle(wiring_carry)
	// The swing starts with the pictures of the new facing (vehicle_body_art.dm).
	if (body_pending)
		body_refresh()
	glide_turn(was_at)
	refresh_passenger_vision()
	// Crew cameras turn with her (naval/sea_view.dm).
	for (var/mob/living/rider in transporting)
		camera_align_update(rider)
	if (views_held)
		camera_align_release()
	// A hard turn at speed can fling riders off the outside of the turn.
	if (currentspeed >= 3)
		deck_jolt((currentspeed - 2) * 35, turn(olddir, tdir == "left" ? -90 : 90), "The turn flings you off!")
	deck_clearance(0)
	// Weight on the outside of a hard turn can roll it (vehicle_tipping.dm).
	turn_tip_check(tdir)
	// Hitched trailers track around the turn too (space/surface_rovers.dm).
	if (rover_trailers.len)
		rover_trailers_follow(src)
	return TRUE

/obj/effect/pseudovehicle
	name = ""
	desc = ""
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "black"
	invisibility = 101
	layer = 2
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	sinkable = FALSE
	LAZY_VAR(/obj/structure/vehicleparts/axis, link)
	get_saved_vars()
		. = ..()
		. |= "link_ref"

	New()
		..()
		spawn(1200)
			if (!link)
				qdel(src)


// Hand assembly, its survey and taking a vehicle apart: craft/vehicle_assembly.dm.

// Driving is runtime only: the loop, its guards and the gear do not survive a
// load, so a vehicle saved while driving reloads stopped instead of stuck moving.
/obj/structure/vehicleparts/axis/persistence_runtime_var(key)
	return key == "moving" || key == "currentspeed" || key == "lastmovementloop" || key == "movement_processes" || key == "amphibious_flooded" || key == "glaze_warn_at" || key == "fog_warn_at" || key == "skid_cooldown" || key == "had_driver" || ..(key)

/// Returns TRUE when M is a vehicle-mounted part whose facing tracks the axis on straight moves.
/proc/vehicle_sync_part_dir(atom/movable/M)
	return istype(M, /obj/structure/vehicleparts) \
		|| istype(M, /obj/structure/engine) \
		|| istype(M, /obj/structure/bed/chair/drivers) \
		|| istype(M, /obj/structure/bed/chair/carseat) \
		|| istype(M, /obj/structure/table/carboot) \
		|| istype(M, /obj/structure/emergency_lights) \
		|| istype(M, /obj/structure/vehicle_stairs) \
		|| istype(M, /obj/structure/lamp/lamp_small/tank) \
		|| istype(M, /obj/item/weapon/reagent_containers/glass/barrel/fueltank)

/// Shared canonical finalizer for assembled modular vehicles across hand, sheet, workshop, premade, hangar and pen builds.
/obj/structure/vehicleparts/axis/proc/vehicle_finalize_assembled(list/parts = null, hull = null, add_transport = FALSE)
	if (reg_number == "000")
		new_number()
	for (var/obj/structure/vehicleparts/frame/F in components)
		SET_LAZY_ON(F, axis, src)
		F.anchored = TRUE
		F.dir = dir
		if (length(name))
			F.name = name
		if (doorcode != 0)
			F.doorcode = doorcode
		F.wreck_since = 0
	if (engine)
		SET_LAZY_ON(engine, key_axis, src)
		engine.anchored = TRUE
		if (istype(engine, /obj/structure/engine/internal))
			engine.icon = 'icons/obj/vehicles/vehicleparts.dmi'
			if (istype(src, /obj/structure/vehicleparts/axis/car))
				engine.engineclass = "carengine"
				engine.density = TRUE
			else if (istype(src, /obj/structure/vehicleparts/axis/aircraft))
				engine.engineclass = "carengine"
			else
				engine.engineclass = "engine"
			if (engine.dir != dir)
				engine.dir = dir
		if (engine.fueltank)
			engine.fueltank.anchored = TRUE
			if (istype(src, /obj/structure/vehicleparts/axis/car))
				engine.fueltank.icon_state = "fueltank_incar"
	// Re-run corners after movement parts are mounted so rear wheels get canonical reversed = FALSE.
	check_corners()
	if (corners.len >= 2 && corners[2])
		var/turf/front_left = get_turf(corners[2])
		if (front_left && loc != front_left)
			loc = front_left
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/turf/T = get_turf(F)
		if (!T)
			continue
		for (var/obj/structure/lamp/lamp_small/tank/L in T) // any storey: the vehicle frame carries its whole tile
			SET_LAZY_ON(L, connection, engine)
		for (var/obj/structure/vehicleparts/license_plate/P in T) // any storey: the vehicle frame carries its whole tile
			SET_LAZY_ON(P, axis, src)
			P.reg_number = reg_number
			P.name = "[reg_number]"
			P.desc = "A vehicle registration plate reading <b>[P.reg_number]</b>."
		for (var/obj/structure/emergency_lights/EL in T) // any storey: the vehicle frame carries its whole tile
			SET_LAZY_ON(EL, control, F)
			SET_LAZY_ON(F, lights, EL)
	if (hull)
		set_hull(hull)
	check_matrix()
	if (add_transport)
		add_transporting(FALSE)
	for (var/obj/O in components)
		if (!QDELETED(O))
			O.update_icon()
	for (var/obj/O in parts)
		if (!QDELETED(O))
			O.update_icon()
	if (engine && !QDELETED(engine))
		engine.update_icon()
	sync_core_assembly()
	return src

/// Cleanly removes every part of a freshly assembled vehicle on rollback (e.g. failed key issuance).
/obj/structure/vehicleparts/axis/proc/destroy_assembled_vehicle()
	var/list/to_delete = list()
	for (var/obj/O in components)
		to_delete |= O
		if (istype(O, /obj/structure/vehicleparts/frame))
			var/turf/T = get_turf(O)
			if (T)
				for (var/atom/movable/M in T) // any storey: rollback removes every part assembled on the vehicle's tiles
					if (M != src && !(M in to_delete) && vehicle_breakdown_axis_part(M))
						to_delete |= M
	for (var/obj/O in wheels)
		to_delete |= O
	for (var/obj/O in masts)
		to_delete |= O
	if (engine)
		if (engine.fueltank)
			to_delete |= engine.fueltank
		to_delete |= engine
	if (wheel)
		if (wheel.drivingchair)
			to_delete |= wheel.drivingchair
		to_delete |= wheel
	for (var/atom/movable/M in to_delete)
		if (!QDELETED(M))
			qdel(M)
	if (!QDELETED(src))
		qdel(src)
