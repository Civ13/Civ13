

/// One tile of the map. Every location is exactly one turf, and movable things sit in its contents.
///
/// Floors are [/turf/floor] and walls are [/turf/wall]. Change a tile's type with ChangeTurf rather than creating a new turf over it.
/turf
	// Temporary reservation while coupled vehicle parts are being transformed.
	var/tmp/obj/structure/vehicleparts/axis/vehicle_transforming = null
	name = "turf"
	icon = 'icons/turf/floors.dmi'
	level = TRUE

	///Properties for airtight tiles (/wall)
	var/heat_capacity = TRUE

	///Properties for both
	var/temperature = T20C	  // Initial turf temperature.

	// General properties.
	var/icon_old = null
	var/pathweight = TRUE		  // How much does it cost to pathfind over this turf?

	var/list/decals
	var/move_delay = 0

	var/calcborders = FALSE //if borders were calculated already. To prevent both sides creating borders over each other.

	var/wet = FALSE
	var/water_level = 0 // For flooding
	var/is_diggable = FALSE //can be digged with a shovel?
	var/is_plowed = FALSE // ready to be farmed?
	var/is_mineable = FALSE //can be mined with a pickaxe?
	var/mining_in_progress = FALSE //Is it being mined actually?
	//Mining resources (for the large drills).
//	var/has_resources
//	var/list/resources

	var/to_be_destroyed = FALSE //Used for fire, if a melting temperature was reached, it will be destroyed
	var/dirt = FALSE

//	var/datum/scheduled_task/flooding_task
	var/interior = TRUE
	var/stepsound = null
	var/floor_type= null

	// for digging out dirt
	var/available_dirt = 0
	var/available_sand = 0
	var/available_snow = 0
	var/bullethole_count = 0

	map_storage_saved_vars = "icon_state;name"

/turf/CanPass(atom/movable/mover, turf/target, height=1.5,air_group=0)
	if (!target) return FALSE

	if (istype(mover)) // turf/Enter(...) will perform more advanced checks
		return !density

	else // Now, doing more detailed checks for air movement and air group formation
	/*	if (target.blocks_air||blocks_air)
			return FALSE*/

		for (var/obj/obstacle in src)
			if (!obstacle.CanPass(mover, target, height, air_group))
				return FALSE
		if (target != src)
			for (var/obj/obstacle in target) // any storey: air fills the whole tile
				if (!obstacle.CanPass(mover, src, height, air_group))
					return FALSE

		return TRUE

/// Hook for refreshing the turf icon. Does nothing by default.
/turf/proc/update_icon()
	return

/// Returns a list of the turfs within one tile of this turf, including itself.
/turf/proc/neighbors()
	var/list/l = list()
	for (var/turf/t in range(1, src))
		l += t
	return l

/turf/Destroy()
	snowfall_ground_unregister()
	turfs -= src
	turf_registry_remove(src)
	for (var/obj/o in contents)
		if (o.special_id == "seasons")
			if (overlays.Find(o))
				overlays -= o
			qdel(o)
	..()

/turf/ex_act(severity)
	return FALSE

/mob/var/next_push = -1

/turf/attack_hand(mob/user)
	if (!(user.canmove) || user.restrained() || !(user.pulling))
		return FALSE
	if (user.pulling.anchored || !isturf(user.pulling.loc))
		return FALSE
	if (user.pulling.loc != user.loc && get_dist(user, user.pulling) > 1)
		return FALSE
	if (istype(src, /turf/floor/dirt/underground) && ishuman(user))
		var/turf/floor/dirt/underground/U = src
		var/mob/living/human/H = user
		if (H.ant && !quarry_hardness())
			if(src.mining_in_progress)
				to_chat(user, SPAN_WARNING("You are already trying to break the rocky floor."))
				return
			// Set mining_in_progress to TRUE to indicate the process has started.
			src.mining_in_progress = TRUE
			user.visible_message(SPAN_NOTICE("[user] starts to break the rock with their hands..."), SPAN_NOTICE("You start to break the rock with the your hands..."))
			playsound(src,'sound/effects/pickaxe.ogg',100,1)
			if (!do_after(user, (160/(H.getStatCoeff("strength"))/1.5)))
				src.mining_in_progress = FALSE // In case we abort mid-way.
				return
			U.collapse_check()
			if (istype(src, /turf/floor/dirt/underground/empty))
				var/turf/floor/dirt/underground/empty/T = src
				T.mining_clear_debris()
				src.mining_in_progress = FALSE // Reset the variable after the process has finished.
				return
			else if (!istype(src, /turf/floor/dirt/underground/empty))
				mining_proc(H)
				src.mining_in_progress = FALSE
			return TRUE

	if (world.time >= user.next_push)
		if (ismob(user.pulling))
			var/mob/M = user.pulling
			var/atom/movable/t = M.pulling
			M.stop_pulling()
			step(user.pulling, get_dir(user.pulling.loc, src))
			M.start_pulling(t)
		else
			step(user.pulling, get_dir(user.pulling.loc, src))
		user.next_push = world.time + 20
	return TRUE

/turf/Enter(atom/movable/mover as mob|obj, atom/forget as mob|obj|turf|area)
	if (!persistence_movement_allowed(mover, src))
		return FALSE
	if (streamed_ground && !streamed_ground.may_enter(mover, src))
		return FALSE
	if (vehicle_transforming && !QDELETED(vehicle_transforming) && !isobserver(mover))
		return FALSE
	if (movement_disabled && usr.ckey != movement_disabled_exception)
		to_chat(usr, "<span class='warning'>Movement is admin-disabled.</span>") //This is to identify lag problems
		return

	..()

	if (!mover || !isturf(mover.loc) || isobserver(mover))
		return TRUE

	//First, check objects to block exit that are not on the border
	for (var/obj/obstacle in mover.loc)
		if (!(obstacle.flags & ON_BORDER) && (mover != obstacle) && (forget != obstacle))
			if (storey_apart(obstacle, mover)) // storey_fittings.dm: built on a storey over or under the mover
				continue
			if (!obstacle.CheckExit(mover, src))
				mover.Bump(obstacle, TRUE)
				return FALSE

	//Now, check objects to block exit that are on the border
	for (var/obj/border_obstacle in mover.loc)
		if ((border_obstacle.flags & ON_BORDER) && (mover != border_obstacle) && (forget != border_obstacle))
			if (storey_apart(border_obstacle, mover))
				continue
			if (!border_obstacle.CheckExit(mover, src))
				mover.Bump(border_obstacle, TRUE)
				return FALSE

	//Next, check objects to block entry that are on the border
	for (var/obj/border_obstacle in src)
		if (border_obstacle.flags & ON_BORDER)
			if (storey_apart(border_obstacle, mover))
				continue
			if (!border_obstacle.CanPass(mover, mover.loc, TRUE, FALSE) && (forget != border_obstacle))
				mover.Bump(border_obstacle, TRUE)
				return FALSE

	//Then, check the turf itself
	if (!CanPass(mover, src))
		mover.Bump(src, TRUE)
		return FALSE

	//Finally, check objects/mobs to block entry that are not on the border.
	//For a free-moving body, a tree fitted to its trunk blocks only where the
	//boxes meet (its Cross). Whole-tile movers still find the tile blocked.
	var/trunk_mover = trunk_collision_mover(mover)
	for (var/atom/movable/obstacle in src)
		if (!(obstacle.flags & ON_BORDER))
			if (storey_apart(obstacle, mover))
				continue
			if (trunk_mover && istype(obstacle, /obj/structure/wild))
				var/obj/structure/wild/W = obstacle
				if (W.trunk_fitted)
					continue
			if (!obstacle.CanPass(mover, mover.loc, TRUE, FALSE) && (forget != obstacle))
				mover.Bump(obstacle, TRUE)
				return FALSE
	// Collision callbacks can yield or start saving; recheck at admission.
	return persistence_movement_allowed(mover, src)

var/const/enterloopsanity = 100
/turf/Entered(atom/atom as mob|obj)

	if (movement_disabled)
		to_chat(usr, "<span class='warning'>Movement is admin-disabled.</span>") //This is to identify lag problems
		return
	..()

	if (!istype(atom, /atom/movable))
		return

	var/atom/movable/A = atom

	if (ismob(A))
		var/mob/M = A
		if (!M.lastarea)
			M.lastarea = get_area(M.loc)

	var/objects = FALSE
	if (A && (A.flags & PROXMOVE))
		for (var/atom/movable/thing in range(1))
			if (objects > enterloopsanity) break
			objects++
	return

/// Returns TRUE when this turf is plating. FALSE by default.
/turf/proc/is_plating()
	return FALSE

/// Hides or reveals objects on this turf that hide under flooring, depending on whether it is plating.
/turf/proc/levelupdate()
	for (var/obj/O in src)
		O.hide(O.hides_under_flooring() && !is_plating())

/// Returns the pathing cost to adjacent turf t, weighted by both turfs' path weights, or the plain distance otherwise.
/turf/proc/Distance(turf/t)
	if (get_dist(src,t) == TRUE)
		var/cost = (x - t.x) * (x - t.x) + (y - t.y) * (y - t.y)
		cost *= (pathweight+t.pathweight)/2
		return cost
	else
		return get_dist(src,t)

/// Turf processing hook. Stops processing immediately by default.
/turf/proc/process()
	return PROCESS_KILL

/// Returns TRUE when this turf or anything on it blocks movement, ignoring border-only objects.
/turf/proc/contains_dense_objects()
	if (density)
		return TRUE
	for (var/atom/A in src)
		if (A.density && !(A.flags & ON_BORDER))
			return TRUE
	return FALSE

///expects an atom containing the reagents used to clean the turf
/turf/proc/clean(atom/source, mob/user)
	if (source.reagents.has_reagent("water", TRUE) || source.reagents.has_reagent("cleaner", TRUE))
		var/messes = dirt ? 1 : 0
		clean_blood()
		if (istype(src, /turf))
			var/turf/T = src
			T.dirt = FALSE
		for (var/obj/effect/O in src)
			if (istype(O,/obj/effect/decal/cleanable) || istype(O,/obj/effect/overlay))
				qdel(O)
				messes++
		faith_house_cleaned(user, src, messes) // faith_houses.dm
	else
		to_chat(user, "<span class='warning'>\The [source] is too dry to wash that.</span>")
	source.reagents.trans_to_turf(src, TRUE, 10)	//10 is the multiplier for the reaction effect. probably needed to wet the floor properly.

/turf/clean_blood()
	for (var/obj/effect/decal/cleanable/blood/B in contents)
		B.clean_blood()
	..()

/// Shared constructor work for real turfs (/turf/floor, /turf/wall, and runtime ChangeTurf(/turf/sky)).
/// Kept off /turf/New() so /turf/sky/building cells created by native grid growth run zero DM code.
/turf/proc/turf_base_new()
	if (persistence_saved_atom_construction)
		restoring = TRUE
	if (light_power && light_range)
		update_light()
	// Streamed ground (streamed_ground.dm) keeps its own tiles.
	if (ground_placing)
		if (opacity && !has_opaque_atom)
			has_opaque_atom = TRUE
		if (contents.len)
			levelupdate()
		return
	if (contents.len)
		for (var/atom/movable/AM as mob|obj in src)
			spawn( FALSE )
				Entered(AM)
				return
	if (ticker && ticker.current_state == GAME_STATE_PLAYING)
		new_turfs |= src
	// Preserve distinct registration without scanning the entire map per tile.
	if (turf_registry_add(src))
		turfs += src

	if (contents.len)
		levelupdate()
	calculate_window_coeff()
	lighting_turf_init()

/// Initialisation hook for turfs. Does nothing by default.
/turf/proc/initialize()
	return

/// Adds or extends a tracks decal of typepath on this turf, recording blood DNA, entry and exit directions and colour.
/turf/proc/AddTracks(var/typepath,var/bloodDNA,var/comingdir,var/goingdir,var/bloodcolor="#A10808")
	var/obj/effect/decal/cleanable/blood/tracks/tracks = locate(typepath) in src
	if (!tracks)
		tracks = new typepath(src)
	tracks.AddTracks(bloodDNA,comingdir,goingdir,bloodcolor)

/turf/Entered(atom/A, atom/OL)
	if (movement_disabled && usr.ckey != movement_disabled_exception)
		to_chat(usr, "<span class='danger'>Movement is admin-disabled.</span>") //This is to identify lag problems
		return

	if (istype(A,/mob/living))
		var/mob/living/M = A
		if (M.lying)
			return ..()


		if (istype(M, /mob/living/human))
			var/mob/living/human/H = M
			// Walking onto stairs the way they climb goes up (edge_climbing.dm).
			stairs_step_on(H, src, OL)
			// Walking onto loft stairs goes up a storey on this level (loft_storeys.dm).
			loft_stairs_step_on(H, src, OL)
			// Walking off a hill onto a storey at its height (storey_building.dm).
			storey_hill_step_on(H, src, OL)
			// Hauling a lifting stone or barbell is a workout (training_gear.dm).
			if (H.l_hand || H.r_hand)
				H.exercise_carry_step()
			if (!istype(src, /turf/floor/beach/water) && !istype(src, /turf/floor/trench/flooded) && !H.on_fire)
				if (H.overlays_standing[25])
					H.overlays_standing[25] = null
					H.update_fire(1)
			var/footstepsound
			// Tracking blood
			var/list/bloodDNA = null
			var/bloodcolor=""

			if (H.shoes)
				var/obj/item/clothing/shoes/S = H.shoes
				if (istype(S))
					S.handle_movement(src,(H.m_intent == "run" ? TRUE : FALSE))
					if (S.track_blood && S.blood_DNA)
						bloodDNA = S.blood_DNA
						bloodcolor=S.blood_color
						S.track_blood--
			else
				if (H.track_blood && H.feet_blood_DNA)
					bloodDNA = H.feet_blood_DNA
					bloodcolor = H.feet_blood_color
					H.track_blood--

			if (bloodDNA)
				AddTracks(/obj/effect/decal/cleanable/blood/tracks/footprints,bloodDNA,H.dir,0,bloodcolor) // Coming
				var/turf/from = get_step(H,reverse_direction(H.dir))
				if (istype(from) && from)
					from.AddTracks(/obj/effect/decal/cleanable/blood/tracks/footprints,bloodDNA,0,H.dir,bloodcolor) // Going

				bloodDNA = null

			//Shoe sounds
			if (type == /turf/floor/plating)
				footstepsound = "erikafootsteps"
			else if (has_snow_cover())
				footstepsound = "snowfootsteps"
			else if (istype(src, /turf/floor/grass))
				footstepsound = "grassfootsteps"
			else if (istype(src, /turf/floor/winter))
				footstepsound = "snowfootsteps"
			else if (istype(src, /turf/floor/blue_ice))
				footstepsound = "icefootsteps"
			else 	if (istype(src, /turf/floor/beach/water) && src.water_level > 0)
				if (!istype(src, /turf/floor/beach/water/ice))
					footstepsound = "waterfootsteps"
				else
					footstepsound = "icefootsteps"
			else	if (istype(src, /turf/floor/beach/sand))
				footstepsound = "sandfootsteps"
			else	if (istype(src, /turf/floor/plating/road))
				footstepsound = "roadfootsteps"
			else	if (istype(src, /turf/floor/plating/tiled/woodv))
				footstepsound = "woodfootsteps"
			else	if (istype(src, /turf/floor/plating/tiled))
				footstepsound = "woodfootsteps"
			else	if (istype(src, /turf/floor/wood))
				footstepsound = "woodfootsteps"
			else 	if (istype(src, /turf/floor/carpet))
				footstepsound = "carpetfootsteps"
			else 	if (istype(src, /turf/floor/dirt))
				footstepsound = "dirtfootsteps"
			else 	if (istype(src, /turf/floor/trench))
				if (istype(src, /turf/floor/trench/flooded))
					footstepsound = "waterfootsteps"
				else
					footstepsound = "dirtfootsteps"
			else
				footstepsound = "erikafootsteps"

			for(var/obj/structure/multiz/ladder/ww2/LADDER in src)
				footstepsound = "platingfootsteps"
				break
			for(var/obj/covers/CV in src)
				if (istype(CV, /obj/covers/carpet))
					footstepsound = "carpetfootsteps"
					break
				else if (istype(CV, /obj/covers/wood))
					footstepsound = "woodfootsteps"
					for(var/obj/effect/flooding/FLD in src)
						footstepsound = "waterfootsteps"
						break
					break
				else
					footstepsound = "erikafootsteps"
					break

			// The virtual floor emits its own step, not the terrain beneath it.
			if (!H.loft_floor && H.m_intent != "stealth" && H.m_intent != "proning")
				var/fsvol = 60
				if (istype(H.shoes, /obj/item/clothing/shoes))
					fsvol = 100 //shoes make more noise than bare feet
				// Riders and passengers are carried, not walking (vehicle_offset_ride.dm).
				if (movementMachine.ticks >= H.next_footstep_sound_at_movement_tick && !H.carried_by_vehicle())
					playsound(src, footstepsound, fsvol, TRUE, footstep_storey = storey_of(H))
					switch (H.m_intent)
						if ("run")
							H.next_footstep_sound_at_movement_tick = movementMachine.ticks + (movementMachine.interval*(H.is_sprinting() ? 30 : 40)*(0.3/movementMachine.interval))
						if ("walk")
							H.next_footstep_sound_at_movement_tick = movementMachine.ticks + (movementMachine.interval*53*(0.3/movementMachine.interval))
		if (wet)

			if (M.buckled || (wet == TRUE && M.m_intent == "walk"))
				return

			var/slip_dist = TRUE
			var/slip_stun = 6
			var/floor_type = "wet"

			switch(wet)
				if (2) // Lube
					floor_type = "slippery"
					slip_dist = 4
					slip_stun = 10
				if (3) // Ice
					floor_type = "icy"
					slip_stun = 4

			if (M.slip("the [floor_type] floor",slip_stun))
				for (var/i = FALSE;i<slip_dist;i++)
					step(M, M.dir)
					sleep(1)
			else
				M.inertia_dir = FALSE
		else
			M.inertia_dir = FALSE

	..()

///returns TRUE if made bloody, returns FALSE otherwise
/turf/add_blood(mob/living/human/M as mob)
	if (!..())
		return FALSE

	if (istype(M))
		for (var/obj/effect/decal/cleanable/blood/B in contents)
			return TRUE //we bloodied the floor
		blood_splatter(src,M.get_blood(M.vessel),1)
		return TRUE //we bloodied the floor
	return FALSE


/// Logs and announces an airstrike called on this turf by ckey, then schedules it with the given aircraft, direction and payload.
/turf/proc/try_airstrike(var/ckey, var/faction_text, var/aircraft_name, var/direction = "NORTH", var/payload = "Rockets", var/payload_class = 1, var/admin = FALSE)
	var/turf/T = src

	if (admin)
		message_admins("ADMIN [ckey] called in an airstrike at ([T.x],[T.y],[T.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[T.x];Y=[T.y];Z=[T.z]'>JMP towards</a>)", ckey)
		log_game("ADMIN [ckey] called in an airstrike at ([T.x],[T.y],[T.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[T.x];Y=[T.y];Z=[T.z]'>JMP</a>)")
	else
		message_admins("[ckey] ([faction_text]) called in an airstrike at ([T.x],[T.y],[T.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[T.x];Y=[T.y];Z=[T.z]'>JMP towards</a>)", ckey)
		log_game("[ckey] ([faction_text]) called in an airstrike at ([T.x],[T.y],[T.z])(<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[T.x];Y=[T.y];Z=[T.z]'>JMP</a>)")

	var/dive_text = "cuts through"
	var/drop_delay = 1 SECONDS // Drop delay determines how long it takes for the payload to arive after the airstrike has been called .
	if (aircraft_name)	switch(aircraft_name) // Check what faction has called in the airstrike and select an aircraft.
		if ("F-16")
			new /obj/effect/plane_flyby/f16_no_message(T)
			drop_delay = 1 SECONDS
		if ("Su-25")
			new /obj/effect/plane_flyby/su25_no_message(T)
			drop_delay = 1 SECONDS
		if ("P-47 Thunderbolt")
			new /obj/effect/plane_flyby/p47_no_message(T)
			dive_text = "dives down"
			drop_delay = 8 SECONDS
		if ("Ju 87 Stuka")
			new /obj/effect/plane_flyby/ju87_no_message(T)
			dive_text = "dives down"
			drop_delay = 18 SECONDS
		if ("IL-2")
			new /obj/effect/plane_flyby/il2_no_message(T)
			dive_text = "dives down"
			drop_delay = 5 SECONDS
	
	to_chat(world, SPAN_DANGER("<font size=4>The clouds open up as a [aircraft_name] [dive_text].</font>"))

	if (!admin)
		var/faction_num
		if (map.faction1 == faction_text) // Check which faction is using the airstrike
			faction_num = 1
		else if (map.faction2 == faction_text)
			faction_num = 2
		
		switch (faction_num)
			if (1)
				faction1_airstrikes_remaining[payload_class]--
			if (2)
				faction2_airstrikes_remaining[payload_class]--

		var/anti_air_in_range = FALSE
		for (var/obj/structure/milsim/anti_air/AA in range(60, T)) // Check if there's anti air within 60 tiles
			if (AA.faction_text != faction_text)
				anti_air_in_range++

		if (anti_air_in_range) // If there's anti air nearby try to shoot down the jet
			spawn(3 SECONDS)
				var/sound/sam_sound = sound('sound/effects/aircraft/sa6_sam_site.ogg', repeat = FALSE, wait = FALSE, channel = 780)
				sam_sound.priority = 250

				for (var/mob/M in player_list)
					if (!new_player_mob_list.Find(M))
						to_chat(M, SPAN_DANGER("<big>A SAM site fires at \the [aircraft_name]!</big>"))
						M.client << sam_sound

				spawn(5 SECONDS)
					if (prob(95)) // Shoot down the jet
						var/sound/uploaded_sound = sound((pick('sound/effects/aircraft/effects/metal1.ogg','sound/effects/aircraft/effects/metal2.ogg')), repeat = FALSE, wait = FALSE, channel = 780)
						uploaded_sound.priority = 250

						for (var/mob/M in player_list)
							if (!new_player_mob_list.Find(M))
								to_chat(M, SPAN_DANGER("<big>The SAM directly hits \the [aircraft_name], shooting it down!</big>"))
								if (M.client)
									M.client << uploaded_sound
						
						switch (faction_num) // Send the jet to re-arm, it is unavailible for 5 minutes
							if (1)
								faction1_aircraft_rearming = TRUE
								faction1_aircraft_cooldown = world.time + 5 MINUTES
							if (2)
								faction2_aircraft_rearming = TRUE
								faction2_aircraft_cooldown = world.time + 5 MINUTES
					
						message_admins("[map.roundend_condition_def2name(faction_text)] Aircraft [aircraft_name] has been shot down.")
						log_game("Aircraft [aircraft_name] has been shot down.")
						return

					else // Evade the Anti-Air
						var/sound/uploaded_sound = sound((pick('sound/effects/aircraft/effects/missile1.ogg','sound/effects/aircraft/effects/missile2.ogg')), repeat = FALSE, wait = FALSE, channel = 780)
						uploaded_sound.priority = 250

						for (var/mob/M in player_list)
							if (!new_player_mob_list.Find(M))
								to_chat(M, SPAN_NOTICE("<big><b>The [aircraft_name] evades the SAM!</b></big>"))
								if (M.client)
									M.client << uploaded_sound
						air_support_jet_pass(src, direction, aircraft_name, drop_delay + AIR_SUPPORT_FIRST_RELEASE)
						airstrike(direction, payload, drop_delay)
		else
			air_support_jet_pass(src, direction, aircraft_name, 3 SECONDS + drop_delay + AIR_SUPPORT_FIRST_RELEASE)
			spawn(3 SECONDS)
				airstrike(direction, payload, drop_delay)
	else
		air_support_jet_pass(src, direction, aircraft_name, 3 SECONDS + drop_delay + AIR_SUPPORT_FIRST_RELEASE)
		spawn(3 SECONDS)
			airstrike(direction, payload, drop_delay)
	return

/// Carries out an airstrike run on this turf, dropping the chosen payload along direction after drop_delay.
/turf/proc/airstrike(var/direction = "NORTH", var/payload = "Rockets", var/drop_delay = 3 SECONDS, var/has_message = TRUE)
	var/turf/T = src

	var/strikenum = 5
	var/interval = 5
	var/min_length_offset = 0
	var/max_length_offset = 0

	var/min_sway_offset = 0
	var/max_sway_offset = 0

	var/direction_offset = 0
	var/turn_degree = 45
	var/easing_type = SINE_EASING | EASE_IN
	var/to_spawn
	switch (payload)
		if ("Rockets")
			to_spawn = /obj/structure/payload/missile
			strikenum = 5

			min_length_offset = 0
			max_length_offset = 1
			min_sway_offset = -2
			max_sway_offset = 2

			direction_offset = 3

			easing_type = LINEAR_EASING
			turn_degree = 20

			if (has_message)
				to_chat(world, SPAN_DANGER("<font size=4>And fires off a burst of rockets!</font>"))
		if ("50 kg Bomb")
			to_spawn = /obj/structure/payload/bomb/kg50
			strikenum = 1

			min_length_offset = -1
			max_length_offset = 3
			min_sway_offset = -2
			max_sway_offset = 2

			direction_offset = 0

			easing_type = SINE_EASING | EASE_IN
			turn_degree = 45
		if ("250 kg Bomb")
			to_spawn = /obj/structure/payload/bomb/kg250
			strikenum = 1

			min_length_offset = -1
			max_length_offset = 3
			min_sway_offset = -2
			max_sway_offset = 2

			direction_offset = 0

			easing_type = SINE_EASING | EASE_IN
			turn_degree = 45

	spawn(drop_delay)
		var/cur_xdirection_offset = 0
		var/cur_ydirection_offset = 0
		for (var/i = 1, i <= strikenum, i++)
			var/obj/structure/payload/P = new to_spawn(T)
			
			var/xoffset
			var/yoffset
			switch (direction)
				if ("NORTH")
					cur_ydirection_offset += direction_offset
					xoffset = rand(min_sway_offset, max_sway_offset)
					yoffset = rand(min_length_offset, max_length_offset)

					P.dir = NORTH
					P.pixel_y = -12*32 // 12 tiles and 32 pixels per tile
				if ("EAST")
					cur_xdirection_offset += direction_offset
					xoffset = rand(min_length_offset, max_length_offset)
					yoffset = rand(min_sway_offset, max_sway_offset)

					P.dir = EAST
					P.pixel_y = 8*32 // 8 tiles and 32 pixels per tile
					P.pixel_x = -12*32 // 12 tiles and 32 pixels per tile
					animate(P, transform = turn(P.transform, turn_degree), time = 10)
				if ("SOUTH")
					cur_ydirection_offset -= direction_offset
					xoffset = -rand(min_sway_offset, max_sway_offset)
					yoffset = -rand(min_length_offset, max_length_offset)

					P.dir = SOUTH
					P.pixel_y = 12*32 // 12 tiles and 32 pixels per tile
				if ("WEST")
					cur_xdirection_offset -= direction_offset
					xoffset = -rand(min_length_offset, max_length_offset)
					yoffset = -rand(min_sway_offset, max_sway_offset)
					
					P.dir = WEST
					P.pixel_y = 8*32 // 8 tiles and 32 pixels per tile
					P.pixel_x = 12*32 // 12 tiles and 32 pixels per tile
					animate(P, transform = turn(P.transform, -turn_degree), time = 10)

			spawn(i*interval)
				P.loc = locate((T.x + xoffset + cur_xdirection_offset), (T.y + yoffset + cur_ydirection_offset), T.z)
				if (istype(P, /obj/structure/payload/missile))
					air_support_smoke_trail(P.loc, P.pixel_x, P.pixel_y, 15)
				animate(P, time = 15, pixel_y = 0, easing = easing_type)
				animate(P, time = 15, pixel_x = 0, easing = easing_type)
				P.drop()
