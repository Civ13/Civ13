
/// Creates an explosion at epicenter with the given devastation, heavy, light and flash ranges, optionally logging it for admins and spreading to other levels.
/proc/explosion(turf/epicenter, devastation_range, heavy_impact_range, light_impact_range, flash_range, adminlog = TRUE, z_transfer = UP|DOWN, is_rec = config.use_recursive_explosions, sound = "explosion", create_smoke = TRUE, datum/durable_nomads_event/event = null)
/*
	// TODO: splits explosions bigger than 5x5 into sub-explosions
	var/num_explosions = devastation_range/5
	var/explosion_epicenters_locations = list()

	for (var/v in 1 to num_explosions)
		// do data for first explosion
		// epicenter = locate(epicenter.x+devestation_range)

*/

	var/datum/explosiondata/data = new
	if(!event && processes.explosion) event = processes.explosion.nomads_event
	// Damage hooks also enqueue blasts directly from delayed nuke/fire phases,
	// outside the explosion processor. Conservatively join every blast while
	// the map has an active event; avoid a mutable dynamic callback context.
	if(!event && map) event = map.nomads_active_event
	data.nomads_event = event
	if(event) event.retain()
	data.epicenter = epicenter
	data.devastation_range = devastation_range
	data.heavy_impact_range = heavy_impact_range
	data.light_impact_range = light_impact_range
	data.flash_range = flash_range
	data.adminlog = adminlog
	data.z_transfer = z_transfer
	data.is_rec = is_rec
	data.rec_pow = max(0,devastation_range) * 2 + max(0,heavy_impact_range) + max(0,light_impact_range)
	if (sound)
		data.sound = sound
	data.create_smoke = create_smoke
	// queue work
	processes.callproc.queue(processes.explosion, TYPE_PROC_REF(/process/explosion, queue), list(data), 1)

	return data

/// Sets creatures on target on fire, burning them for damage, and creates a fire lasting duration seconds.
/proc/ignite_turf(turf/target, duration, damage)
	for (var/mob/living/HM in target)
		HM.adjustBurnLoss(damage)
		HM.fire_stacks += rand(1,3)
		HM.IgniteMob()
	var/obj/effect/fire/F = new /obj/effect/fire(target)
	F.timer = duration * 10 // So it's in seconds
	return

/// Like ignite_turf, but the effects only happen with some chance.
/proc/ignite_turf_lowchance(turf/target, duration, damage)
	for (var/mob/living/HM in target)
		HM.adjustBurnLoss(damage)
		if (prob(30))
			HM.fire_stacks += rand(1)
		HM.IgniteMob()
	if (prob(30))
		var/obj/effect/fire/F = new /obj/effect/fire(target)
		F.timer = duration * 10 // So it's in seconds
	return

/turf
	var/explosion_resistance

/turf/floor
	explosion_resistance = TRUE

/turf/wall
	explosion_resistance = 10
