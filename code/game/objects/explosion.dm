
/// Creates an explosion at epicenter with the given devastation, heavy, light and flash ranges, optionally logging it for admins and spreading to other levels.
/proc/explosion(turf/epicenter, devastation_range, heavy_impact_range, light_impact_range, flash_range, adminlog = TRUE, z_transfer = UP|DOWN, is_rec = config.use_recursive_explosions, sound = "explosion", create_smoke = TRUE, datum/durable_nomads_event/event = null, storey = null)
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
	// A blast keeps the storey of what set it off (a grenade on a loft, a mine
	// under the floorboards); a bare turf is the ground storey
	// unless the caller names another.
	if (length(loft_pieces) && isatom(epicenter) && !isturf(epicenter))
		data.storey = storey_of(epicenter)
	else if (storey && length(loft_pieces))
		data.storey = storey
	// Set off aboard an aircraft in the sky storey (aircraft_surface_flight.dm).
	if (aloft_any() && ismovable(epicenter) && aloft_aboard(epicenter))
		var/atom/movable/up = epicenter
		data.aloft = up.aloft_in
	data.epicenter = isatom(epicenter) && !isturf(epicenter) ? get_turf(epicenter) : epicenter
	outbreak_noise(data.epicenter, 60 + 10 * (heavy_impact_range + light_impact_range))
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

// Storeys and blasts mirror z-levels (code/processes/explosion.dm): a blast
// only reaches another z-level when its devastation or heavy range is over 2,
// and arrives there with every range 2 shorter. A solid storey floor between
// the blast and the target (storey_open_above) is such a z-level boundary;
// open loft floor is open space and lets it through unchanged, and loft
// stairs belong to both storeys. A floor piece is part of its own storey.
/// Returns the severity band (1-3) for distance dist from a blast with these ranges, or 0 outside them.
/proc/blast_band(dist, dev, heavy, light)
	if (dist < dev)
		return 1
	if (dist < heavy)
		return 2
	if (dist < light)
		return 3
	return 0

/// Returns the severity (1-3) a blast on storey from with ranges dev/heavy/light deals at distance dist to A on turf T (null A: the turf), or 0 when storey floors stop it.
/proc/storey_blast_severity(turf/T, dist, from, atom/A, dev, heavy, light)
	if (!length(loft_pieces) || !T || istype(A, /obj/structure/loft_stairs))
		return blast_band(dist, dev, heavy, light)
	var/dest = A && !isturf(A) ? storey_of(A) : 0
	while (from != dest)
		var/next = from + (dest > from ? 1 : -1)
		if (!storey_open_above(T, min(from, next)))
			if (dev <= 2 && heavy <= 2)
				return 0
			dev = max(0, dev - 2)
			heavy = max(0, heavy - 2)
			light = max(0, light - 2)
		from = next
	return blast_band(dist, dev, heavy, light)

// storey: the storey of the tile the flames are on (fire_storeys.dm); left
// out, that of whoever set them. They burn the creatures of that storey only.
/// Sets creatures on target on fire, burning them for damage, and creates a fire lasting duration seconds.
/proc/ignite_turf(turf/target, duration, damage, storey = null)
	var/obj/effect/fire/F = new /obj/effect/fire(target, storey)
	if (QDELETED(F))
		return // solid earth, a wall of the storey or open water: nothing burns
	for (var/mob/living/HM in target) // any storey: the storey is checked below
		if (!fire_reaches(HM, F))
			continue
		HM.adjustBurnLoss(damage)
		HM.fire_stacks += rand(1,3)
		HM.IgniteMob()
	F.timer = duration * 10 // So it's in seconds
	return

/// Like ignite_turf, but the effects only happen with some chance.
/proc/ignite_turf_lowchance(turf/target, duration, damage, storey = null)
	if (isnull(storey))
		storey = storey_fire_lit_from(target)
	for (var/mob/living/HM in target) // any storey: the storey is checked below
		if (length(loft_pieces) && storey_of(HM) != storey)
			continue
		HM.adjustBurnLoss(damage)
		if (prob(30))
			HM.fire_stacks += rand(1)
		HM.IgniteMob()
	if (prob(30))
		var/obj/effect/fire/F = new /obj/effect/fire(target, storey)
		F.timer = duration * 10 // So it's in seconds
	return

/turf
	var/explosion_resistance

/turf/floor
	explosion_resistance = TRUE

/turf/wall
	explosion_resistance = 10
