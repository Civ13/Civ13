/// A walkable tile: ground, flooring, water, roads and decks.
///
/// Tracks its flooring, damage, terrain and what may be built, dug or planted on it.
/turf/floor
	name = "plating"
	icon = 'icons/turf/floors.dmi'
	icon_state = "plating"

	// Damage to flooring.
	var/broken
	var/burnt

	// Plating data.
	var/base_name = "plating"
	var/base_desc = "A destroyed floor."
	var/base_icon = 'icons/turf/floors.dmi'
	var/base_icon_state = "dirtnew"

	// Flooring data.
	var/flooring_override
	var/initial_flooring
	var/decl/flooring/flooring
	/// TRUE when a floor's initial_flooring was stripped off (kept separate so streamed ground leaves flooring null until mutated).
	var/flooring_stripped = FALSE
	var/set_update_icon
	heat_capacity = 10000
//	var/lava = FALSE
	var/overrided_icon_state

	var/season = SEASON_SPRING
	var/uses_winter_overlay = FALSE

	var/muddy = FALSE
	var/may_become_muddy = FALSE
	var/watertile = FALSE
	plane = FLOOR_PLANE

/// Returns the active flooring datum, resolving initial_flooring lazily when streamed ground left the tile unmodified.
/turf/floor/proc/effective_flooring()
	if (flooring)
		return flooring
	if (initial_flooring && !flooring_stripped)
		return get_flooring_data(initial_flooring)
	return null

/turf/floor/is_plating()
	return !effective_flooring()

/turf/floor/New(var/newloc, var/floortype)
	..(newloc)
	if (ground_placing && !floortype && initial_flooring)
		return // Leave instance vars unmodified; effective_flooring() resolves initial_flooring lazily (streamed_ground.dm).
	if (!floortype && initial_flooring)
		floortype = initial_flooring
	if (floortype)
		set_flooring(get_flooring_data(floortype))

/// Returns TRUE when nothing dense, no structure and no cover sits on this floor.
/turf/floor/proc/isemptyfloor()
	for(var/obj/O in src)
		if (O.density || istype(O, /obj/structure) || istype(O, /obj/covers))
			return FALSE
	return TRUE

// Map instantiation and world loads place every floor of a level in one batch;
// refreshing the eight neighbours of each placement repeats each floor's icon
// nine times over (2.9 million update_icon calls for a Gaia boot). While
// deferred, set_flooring leaves the icon to refresh_deferred_floor_icons, which
// rebuilds every floor once after the batch, from its final neighbours.
var/global/floor_icon_updates_deferred = TRUE

// TRUE for a floor whose bare look (make_plating) is already its whole look,
// such as orbit vacuum: the deferred refresh skips it unless something was
// laid on it.
/turf/floor/var/floor_icon_settled = FALSE

/// Updates the icons of floors on level z, or all levels if z is 0, optionally yielding to the server.
/proc/refresh_deferred_floor_icons(z = 0, yield = FALSE)
	var/count = 0
	for (var/level = (z ? z : 1), level <= (z ? z : world.maxz), level++)
		for (var/turf/floor/F in block(locate(1, 1, level), locate(world.maxx, world.maxy, level)))
			if (F.floor_icon_settled && !F.decals && !F.overlays.len && F.icon_state == F.base_icon_state)
				continue
			F.update_icon()
			count++
			if (yield && (count % 4096 == 0) && world.tick_usage > 80)
				sleep(world.tick_lag)
	return count

/// Replaces this floor's flooring with newflooring and updates its look.
/turf/floor/proc/set_flooring(var/decl/flooring/newflooring)
	if (ground_placing)
		if (!newflooring)
			flooring = null
			if (initial_flooring)
				flooring_stripped = TRUE
		else
			if (flooring_stripped)
				flooring_stripped = FALSE
			if (newflooring.type != initial_flooring)
				flooring = newflooring
		return
	make_plating(defer_icon_update = TRUE)
	flooring = newflooring
	flooring_stripped = !newflooring && initial_flooring
	if (!floor_icon_updates_deferred && !ground_placing)
		update_icon(1)
	levelupdate()

///This proc will set floor_type to null and the update_icon() proc will then change the icon_state of the turf
///This proc auto corrects the grass tiles' siding.
/turf/floor/proc/make_plating(var/place_product, var/defer_icon_update)

	overlays.Cut()
	if (islist(decals))
		decals.Cut()
		decals = null

	name = base_name
	desc = base_desc
	icon = base_icon
	icon_state = base_icon_state

	var/decl/flooring/current_flooring = effective_flooring()
	if (current_flooring)
		if (current_flooring.build_type && place_product)
			new current_flooring.build_type(src)
		flooring = null
	if (initial_flooring)
		flooring_stripped = TRUE

	set_light(0)
	broken = null
	burnt = null
	flooring_override = null
	levelupdate()

	if (!defer_icon_update)
		update_icon(1)

/// Turns this floor into plain grass, clearing its overlays and decals.
/turf/floor/proc/make_grass()

	overlays.Cut()
	if (islist(decals))
		decals.Cut()
		decals = null

	set_light(0)
	levelupdate()
	
	become_destroyed_turf()

/turf/floor/levelupdate()
	var/has_flooring = effective_flooring()
	for (var/obj/O in src)
		O.hide(O.hides_under_flooring() && has_flooring)

