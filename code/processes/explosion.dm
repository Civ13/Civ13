/process/explosion
	var/list/work_queue
	var/ticks_without_work = 0
	var/list/explosion_turfs
	var/explosion_in_progress
	var/powernet_update_pending = FALSE
	var/datum/durable_nomads_event/nomads_event
	var/nomads_work_active = 0 // blasts under way: one that sleeps does not hold up the next
	var/nomads_work_failed = FALSE

/process/explosion/setup()
	name = "explosion"
	schedule_interval = 0.1 SECONDS
	work_queue = list()
	fires_at_gamestates = list(GAME_STATE_PLAYING, GAME_STATE_FINISHED)
	priority = PROCESS_PRIORITY_HIGH
	always_runs = TRUE
	processes.explosion = src

/process/explosion/fire()
	if(persistence_save_in_progress && map && map.uses_durable_metadata()) return
	if (!work_queue)
		setup()	// fix for process failing to re-init after termination

	if (!(work_queue.len))
		ticks_without_work++
/*		if (powernet_update_pending && ticks_without_work > 5)
			makepowernets()
			powernet_update_pending = FALSE*/
		return

	ticks_without_work = 0
	powernet_update_pending = TRUE

	for (current in work_queue)
		var/datum/explosiondata/data = current
		// A death in a blast sleeps, and the scheduler runs this process again
		// meanwhile: a blast leaves the queue before it goes off, so it goes off once.
		if (!work_queue.Remove(data))
			continue

		var/datum/durable_nomads_event/event = data.nomads_event
		nomads_event = event
		nomads_work_active++
		try
			if(!event || event.valid())
				if (data.is_rec)
					explosion_rec(data.epicenter, data.rec_pow)
				else
					explosion(data)
		catch(var/exception/E)
			nomads_work_failed = TRUE
			if(map && map.uses_durable_metadata()) map.durable_nomads_fail("explosion processor failure")
			if(!event)
				work_queue += data // tried again on the next run
				throw E
			event.failed = TRUE
			event.release()
			nomads_event = null
			data.nomads_event = null
			throw E
		if(event) event.release()
		nomads_work_active--
		nomads_event = null
		data.nomads_event = null

		PROCESS_TICK_CHECK

// this process does not use current_list, which will be == null
/process/explosion/reset_current_list()
	return

/process/explosion/proc/explosion(var/datum/explosiondata/data)
	var/turf/epicenter = data.epicenter
	var/devastation_range = data.devastation_range
	var/heavy_impact_range = data.heavy_impact_range
	var/light_impact_range = data.light_impact_range
	var/flash_range = data.flash_range
	var/adminlog = data.adminlog
	var/z_transfer = data.z_transfer
	var/power = data.rec_pow
	var/sound = data.sound
	var/create_smoke = data.create_smoke

	if (!sound)
		sound = get_sfx("explosion")
	if (config.use_recursive_explosions)
		explosion_rec(epicenter, power, sound)
		return

	epicenter = get_turf(epicenter)
	if (!epicenter) return

	// Handles recursive propagation of explosions.
	if (devastation_range > 2 || heavy_impact_range > 2)
		if (HasAbove(epicenter.z) && z_transfer & UP)
			call(/proc/explosion)(GetAbove(epicenter), max(0, devastation_range - 2), max(0, heavy_impact_range - 2), max(0, light_impact_range - 2), max(0, flash_range - 2), FALSE, UP, data.is_rec, data.sound, data.create_smoke, data.nomads_event)
		if (HasBelow(epicenter.z) && z_transfer & DOWN)
			call(/proc/explosion)(GetBelow(epicenter), max(0, devastation_range - 2), max(0, heavy_impact_range - 2), max(0, light_impact_range - 2), max(0, flash_range - 2), FALSE, DOWN, data.is_rec, data.sound, data.create_smoke, data.nomads_event)


	// Play sounds; we want sounds to be different depending on distance so we will manually do it ourselves.
	// Stereo users will also hear the direction of the explosion!
	// Calculate far explosion sound range. Only allow the sound effect for heavy/devastating explosions.
	// 3/7/14 will calculate to 80 + 35
	var/far_dist = 0
	far_dist += heavy_impact_range * 5
	far_dist += devastation_range * 20

	playsound(epicenter, sound, 100, TRUE, round(power*5,1))
	for (var/mob/living/human/M in range(10, epicenter))
		var/dist = max(1, get_dist(get_turf(M), epicenter))
		shake_camera(M, min(60,max(2,(power*18*0.25) / dist)), min(3.5,((power*3*0.25) / dist)),0.05)
	

	if (adminlog)
		message_admins("Explosion with size ([devastation_range], [heavy_impact_range], [light_impact_range]) in area [epicenter.loc.name] ([epicenter.x],[epicenter.y],[epicenter.z]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[epicenter.x];Y=[epicenter.y];Z=[epicenter.z]'>JMP</a>)")
		log_game("Explosion with size ([devastation_range], [heavy_impact_range], [light_impact_range]) in area [epicenter.loc.name] ")

	if (heavy_impact_range > 0)
		var/datum/effect/system/explosion/E = new/datum/effect/system/explosion(create_smoke)
		E.set_up(epicenter)
		E.start()

	var/x0 = epicenter.x
	var/y0 = epicenter.y

	// Only turfs inside the light impact radius take damage; flash_range is not
	// used below, so walking trange(flash_range) only skipped turfs (a range-200
	// flash visited ~160k turfs for a ~2k-turf blast).
	var/damage_range = max(devastation_range, heavy_impact_range, light_impact_range)

	for (var/turf/T in trange(damage_range, epicenter))
		var/real_dist = sqrt((T.x - x0)**2 + (T.y - y0)**2)
		var/dist = real_dist

		if (dist < devastation_range)		dist = 1
		else if (dist < heavy_impact_range)	dist = 2
		else if (dist < light_impact_range)	dist = 3
		else								continue
		// Rechecked per turf: an earlier turf's ex_act can destroy the epicenter frame.
		// A plane up in the sky storey is not a vehicle standing on these tiles.
		var/sky = aloft_any()
		var/found_epicenter = sky ? explosion_ground_frame(epicenter) : ((locate(/obj/structure/vehicleparts/frame) in epicenter) ? TRUE : FALSE)
		var/found_target = sky ? explosion_ground_frame(T) : ((locate(/obj/structure/vehicleparts/frame) in T) ? TRUE : FALSE)
		if (data.aloft || found_target == found_epicenter)
			// The ground storey's floor is shielded from a blast upstairs; walls stand through every storey.
			var/turf_dist = (data.storey && !T.density) ? storey_blast_severity(T, real_dist, data.storey, null, devastation_range, heavy_impact_range, light_impact_range) : dist
			// Which floors shield what is decided before anything breaks, so the order of T's contents does not matter.
			var/list/storey_dists = null
			if (length(loft_pieces) && loft_at(T))
				storey_dists = list()
				for (var/atom/movable/S in T) // any storey: each thing takes the blast by its own storey
					storey_dists[S] = storey_blast_severity(T, real_dist, data.storey, S, devastation_range, heavy_impact_range, light_impact_range)
			if (turf_dist && !data.aloft)
				T.ex_act(turf_dist)
			if (T && !data.objects_with_immunity.Find(T))
				for (var/something in T.contents)	//bypass type checking since only atom/movable can be contained by turfs anyway // any storey: each thing takes the blast by its own storey
					var/atom/movable/AM = something
					if (data.objects_with_immunity.Find(AM))
						continue
					// The ground and the sky storey over it take each other's blasts only by falling debris.
					if (sky && (aloft_aboard(AM) ? AM.aloft_in : null) != data.aloft)
						continue
					var/am_dist = (storey_dists && (AM in storey_dists)) ? storey_dists[AM] : dist
					if (!am_dist)
						continue
					if (ishuman(AM))
						var/mob/living/human/struck = AM
						struck.note_blast(epicenter, am_dist) // which way it throws them (death_blow.dm)
					if (AM && AM.simulated)	AM.ex_act(am_dist)
					if (istype(AM, /mob/living/human))
						var/mob/living/human/H = AM
						if (H)
							switch(am_dist)
								if (1)
									if (H)
										H.maim()
								if (2)
									if (H)
										if (prob(50))
											H.maim()
										H.adjustBurnLoss(rand(25,35))
								if (3)
									if (H)
										if (prob(50))
											H.adjustBurnLoss(rand(15,20))
	if (prob(25))
		// On the blast's own storey, never that of whoever is usr (fire_storeys.dm).
		new/obj/effect/fire(epicenter, data.storey ? data.storey : 0)

/process/explosion/proc/explosion_rec(turf/epicenter, power, sound)
	if (power <= 0) return
	epicenter = get_turf(epicenter)
	if (!epicenter) return

	message_admins("Explosion with size ([power]) in area [epicenter.loc.name] ([epicenter.x],[epicenter.y],[epicenter.z])")
	log_game("Explosion with size ([power]) in area [epicenter.loc.name] ")

	playsound(epicenter, sound, 100, TRUE, round(power*2,1) )
	playsound(epicenter, sound, 100, TRUE, round(power,1) )

	explosion_in_progress = TRUE
	explosion_turfs = list()

	explosion_turfs[epicenter] = power

	//This steap handles the gathering of turfs which will be ex_act() -ed in the next step. It also ensures each turf gets the maximum possible amount of power dealt to it.
	for (var/direction in cardinal)
		var/turf/T = get_step(epicenter, direction)
		explosion_spread(T, power - epicenter.explosion_resistance, direction)

	//This step applies the ex_act effects for the explosion, as planned in the previous step.
	var/severity_divisor = max(3,(power/3))
	for (var/turf in explosion_turfs)
		var/turf/T = turf
		if (explosion_turfs[T] <= 0) continue
		if (!T) continue

		//Wow severity looks confusing to calculate... Fret not, I didn't leave you with any additional instructions or help. (just kidding, see the line under the calculation)
		var/severity = 4 - round(max(min( 3, ((explosion_turfs[T] - T.explosion_resistance) / severity_divisor) ) ,1), TRUE)								//sanity			effective power on tile				divided by either 3 or one third the total explosion power
								//															One third because there are three power levels and I
								//															want each one to take up a third of the crater
		var/x = T.x
		var/y = T.y
		var/z = T.z
		T.ex_act(severity)
		if (!T)
			T = locate(x,y,z)
		for (var/something in T.contents) // any storey: this blast fills the whole tile
			var/atom/movable/AM = something
			if (ishuman(AM))
				var/mob/living/human/struck = AM
				struck.note_blast(epicenter, severity) // which way it throws them (death_blow.dm)
			AM.ex_act(severity)

	explosion_in_progress = FALSE

/process/explosion/proc/explosion_spread(turf/s, power, direction)
	if (!s || power <= 0)
		return

	if (explosion_turfs[s] >= power)
		return //The turf already sustained and spread a power greated than what we are dealing with. No point spreading again.
	explosion_turfs[s] = power

	var/spread_power = power - s.explosion_resistance //This is the amount of power that will be spread to the tile in the direction of the blast

	for (var/obj/O in s) // any storey: this blast fills the whole tile
		if (O.explosion_resistance)
			spread_power -= O.explosion_resistance

	var/turf/T = get_step(s, direction)
	explosion_spread(T, spread_power, direction)
	var/side_direction = turn(direction,90)
	T = get_step(s, side_direction)
	explosion_spread(T, spread_power, side_direction)
	side_direction = turn(direction,-90)
	T = get_step(s, side_direction)
	explosion_spread(T, spread_power, side_direction)

/process/explosion/proc/queue(var/datum/explosiondata/data)
	if (!data) return
	if(islist(work_queue))
		work_queue += data

/process/explosion/statProcess(client/C)
	..(C)
	C.add_stat("[work_queue.len] datums in explosion queue")

/process/explosion/htmlProcess()
	return ..() + "[work_queue.len] datums in explosion queue"

/// Returns TRUE when a vehicle frame stands on T on the ground, not up in the sky storey.
/proc/explosion_ground_frame(turf/T)
	for (var/obj/structure/vehicleparts/frame/F in T)
		if (!aloft_aboard(F))
			return TRUE
	return FALSE

/datum/explosiondata
	var/datum/durable_nomads_event/nomads_event
	var/turf/epicenter
	var/devastation_range
	var/heavy_impact_range
	var/light_impact_range
	var/flash_range
	var/adminlog
	var/z_transfer
	var/is_rec
	var/rec_pow
	var/list/objects_with_immunity = list()
	var/sound = null
	var/create_smoke = TRUE
	// The storey the blast went off on (storey_blast_severity).
	var/storey = 0
	// Set off aboard an aircraft or airship in the sky storey: only what is aboard her takes it (aircraft_surface_flight.dm).
	var/aloft = null
