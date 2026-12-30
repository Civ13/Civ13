// Because we can control each corner of every lighting overlay.
// And corners get shared between multiple turfs (unless you're on the corners of the map, then TRUE corner doesn't).
// For the record: these should never ever ever be deleted, even if the turf doesn't have dynamic lighting.

// This list is what the code that assigns corners listens to, the order in this list is the order in which corners are added to the /turf/corners list.
/var/list/LIGHTING_CORNER_DIAGONAL = list(NORTHEAST, SOUTHEAST, SOUTHWEST, NORTHWEST)

// A corner sits between up to four turfs (its masters). Their identity and the
// direction from the corner to each follow from the corner's position, so no
// per-corner list is kept: Gaia has 292k corners and a four-entry turf-keyed
// list cost about 400 bytes each.
/datum/lighting_corner
	var/list/datum/light_source/affecting // Light sources affecting us.
	var/active							= FALSE  // TRUE if one of our masters has dynamic lighting.

	var/x	 = 0
	var/y	 = 0
	var/z	 = 0

	// luminosity values based on lights
	var/lum_r = 0.0
	var/lum_g = 0.0
	var/lum_b = 0.0

	// luminosity values based on the time of day
	var/window_coeff = 0.25

// Direction from this corner to the master turf T (one of the four turfs
// around the corner). This is what the masters list used to store per turf.
/// Returns the direction from this corner to turf T.
/datum/lighting_corner/proc/master_direction(var/turf/T)
	return ((T.x > x) ? EAST : WEST) | ((T.y > y) ? NORTH : SOUTH)

// The master turf in the given LIGHTING_CORNER_DIAGONAL direction (NE, SE,
// SW, NW), or null past the map border.
/// Returns the turf touching this corner at position i (1 to 4), or null.
/datum/lighting_corner/proc/master_turf(var/i)
	switch(i)
		if (1)
			return locate(x + 0.5, y + 0.5, z)
		if (2)
			return locate(x + 0.5, y - 0.5, z)
		if (3)
			return locate(x - 0.5, y - 0.5, z)
		if (4)
			return locate(x - 0.5, y + 0.5, z)
	return null

// The master a light source attributes this corner to. Startup creates each
// corner from the lowest turf index that touches it, which is the south-west
// master; use that turf whenever it exists so the choice is deterministic.
/// Returns the first existing turf touching this corner, or null if none.
/datum/lighting_corner/proc/first_master()
	var/turf/T = master_turf(3)
	if (T)
		return T
	T = master_turf(2)
	if (T)
		return T
	T = master_turf(4)
	if (T)
		return T
	return master_turf(1)

/// Returns how many of the four turfs touching this corner exist.
/datum/lighting_corner/proc/master_count()
	. = 0
	for (var/i = 1, i <= 4, i++)
		if (master_turf(i))
			.++

/datum/lighting_corner/New(var/turf/new_turf, var/diagonal, var/defer_activity = FALSE)
	. = ..()

	var/tx = new_turf.x
	var/ty = new_turf.y
	var/tz = new_turf.z
	z = tz
	var/turf/T
	switch (diagonal)
		if (NORTHEAST)
			x = tx + 0.5
			y = ty + 0.5
			T = locate(tx + 1, ty + 1, tz)
			if (T)
				T.corner_sw = src
			T = locate(tx + 1, ty, tz)
			if (T)
				T.corner_nw = src
			T = locate(tx, ty + 1, tz)
			if (T)
				T.corner_se = src
		if (SOUTHEAST)
			x = tx + 0.5
			y = ty - 0.5
			T = locate(tx + 1, ty - 1, tz)
			if (T)
				T.corner_nw = src
			T = locate(tx + 1, ty, tz)
			if (T)
				T.corner_sw = src
			T = locate(tx, ty - 1, tz)
			if (T)
				T.corner_ne = src
		if (SOUTHWEST)
			x = tx - 0.5
			y = ty - 0.5
			T = locate(tx - 1, ty - 1, tz)
			if (T)
				T.corner_ne = src
			T = locate(tx - 1, ty, tz)
			if (T)
				T.corner_se = src
			T = locate(tx, ty - 1, tz)
			if (T)
				T.corner_nw = src
		if (NORTHWEST)
			x = tx - 0.5
			y = ty + 0.5
			T = locate(tx - 1, ty + 1, tz)
			if (T)
				T.corner_se = src
			T = locate(tx - 1, ty, tz)
			if (T)
				T.corner_ne = src
			T = locate(tx, ty + 1, tz)
			if (T)
				T.corner_sw = src

	// Ordinary runtime construction keeps its deferred callback. Startup owns
	// activation explicitly after the overlay barrier, because discovery yields.
	if (!defer_activity)
		var/startup_activity = lighting_startup_in_progress
		spawn()
			while (lighting_startup_in_progress)
				startup_activity = TRUE
				sleep(world.tick_lag)
			if (!startup_activity || created_lighting_corners_and_overlays)
				update_active()

/// Marks this corner active and starts updating it, waiting out lighting startup when needed.
/datum/lighting_corner/proc/update_active(var/startup_owner = FALSE)
	// Direct clear/area-change requests also respect the startup barrier.
	var/startup_request = FALSE
	while (lighting_startup_in_progress && !startup_owner)
		startup_request = TRUE
		sleep(world.tick_lag)
	if (startup_request && !created_lighting_corners_and_overlays)
		return
	active = FALSE
	for (var/i = 1, i <= 4, i++)
		var/turf/T
		switch (i)
			if (1)
				T = locate(x + 0.5, y + 0.5, z)
			if (2)
				T = locate(x + 0.5, y - 0.5, z)
			if (3)
				T = locate(x - 0.5, y - 0.5, z)
			if (4)
				T = locate(x - 0.5, y + 0.5, z)
		if (T && (T.lighting_overlay || T.omit_reserved_lighting_overlay()))
			active = TRUE
			return

// God that was a mess, now to do the rest of the corner code! Hooray!
/// Adds the red, green and blue deltas to this corner's light and queues it for update.
/datum/lighting_corner/proc/update_lumcount(var/delta_r, var/delta_g, var/delta_b)
//(time_of_day2luminosity[time_of_day] * window_coeff
	lum_r += delta_r
	lum_g += delta_g
	lum_b += delta_b

	for (var/i in 1 to 4)
		var/turf/T = master_turf(i)
		if (!T)
			continue
		var/atom/movable/lighting_overlay/overlay = T.lighting_overlay
		if (overlay)
			#ifdef LIGHTING_INSTANT_UPDATES
			overlay.update_overlay()
			#else
			if (!overlay.needs_update)
				#if CIV13_ROOT_TREE_PRESENTATION
				root_tree_light_changed(T)
				#endif
				overlay.needs_update = TRUE
				lighting_update_overlays += overlay
			#endif
		else if (streamed_ground && (delta_r > 0 || delta_g > 0 || delta_b > 0))
			streamed_ground.light_tile(T) // ground_daylight.dm
		else if (lazy_daylight_instance && (delta_r > 0 || delta_g > 0 || delta_b > 0) && lazy_daylight_instance.manages_z(T.z))
			lazy_daylight_instance.light_tile(T)
