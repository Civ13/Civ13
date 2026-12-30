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
	turf_base_new()
	if (ground_placing && !floortype && initial_flooring)
		return // Leave instance vars unmodified; effective_flooring() resolves initial_flooring lazily (streamed_ground.dm).
	if (floor_icon_updates_deferred && !floortype && initial_flooring)
		// Brand-new map turf: floor_icon.dm's New() immediately sets name/desc/icon/icon_state,
		// and /turf/New() already ran levelupdate() if contents were present.
		flooring = get_flooring_data(initial_flooring)
		return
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
	var/mx = world.maxx
	var/my = world.maxy
	var/z_start = z ? z : 1
	var/z_end = z ? z : world.maxz
	var/list/looks = list() // the overlays drawn so far, by a floor's flooring and its neighbours'
	for (var/level = z_start, level <= z_end, level++)
		for (var/y0 = 1, y0 <= my, y0 += 64)
			var/y1 = min(my, y0 + 63)
			var/by0 = max(1, y0 - 1)
			var/by1 = min(my, y1 + 1)
			var/list/slab = block(1, by0, level, mx, by1, level)
			var/slab_len = slab.len
			var/list/kinds = new /list(slab_len)
			var/list/drawn = kinds // the flooring each floor shows: kinds, and what one that has none yet will be given
			for (var/i = 1 to slab_len)
				var/turf/T = slab[i]
				if (istype(T, /turf/floor))
					var/turf/floor/FT = T
					kinds[i] = FT.flooring
					if (!FT.flooring && FT.initial_flooring && !FT.flooring_stripped)
						if (drawn == kinds)
							drawn = new /list(slab_len)
						drawn[i] = get_flooring_data(FT.initial_flooring)
			if (drawn != kinds)
				for (var/i = 1 to slab_len)
					if (kinds[i])
						drawn[i] = kinds[i]
			for (var/y = y0 to y1)
				var/row_base = (y - by0) * mx
				var/y_inner = (y > 1 && y < my)
				for (var/x = 1 to mx)
					var/idx = row_base + x
					var/turf/T = slab[idx]
					if (!istype(T, /turf/floor))
						continue
					var/turf/floor/F = T
					var/look_key = null
					var/list/look = null
					if (F.floor_icon_settled && !F.decals && !F.overlays.len && F.icon_state == F.base_icon_state)
						continue
					if (!istype(F, /turf/floor/broken_floor) && !istype(F, /turf/floor/dirt/dust/regolith/asteroid) \
						&& !(F.decals && F.decals.len) \
						&& !F.weather_snow && !F.weather_snow_overlay && !F.snowfall_snowy_index \
						&& isnull(F.broken) && isnull(F.burnt) && F.radiation <= 15 \
						&& !F.terrain_shade_overlay && !F.terrain_terrace_overlay \
						&& !(F.irrigation && F.irrigation_overlay))
						var/decl/flooring/FL = F.flooring
						if (!FL)
							if (!F.initial_flooring)
								continue
						else if (F.icon == FL.icon && F.name == FL.name && (isnull(F.set_update_icon) || F.icon_state == F.set_update_icon))
							if (!(FL.flags & TURF_HAS_EDGES) && !F.overlays.len)
								continue
							if (y_inner && x > 1 && x < mx)
								var/decl/flooring/k_w = kinds[idx - 1]
								var/decl/flooring/k_e = kinds[idx + 1]
								var/decl/flooring/k_s = kinds[idx - mx]
								var/decl/flooring/k_n = kinds[idx + mx]
								// Tier 0 ground (cave floor) edges against its own kind too (floor_icon.dm).
								if ((FL.tier || (FL.flags & SMOOTH_ONLY_WITH_ITSELF)) && k_w == FL && k_e == FL && k_s == FL && k_n == FL \
									&& kinds[idx - mx - 1] == FL && kinds[idx - mx + 1] == FL \
									&& kinds[idx + mx - 1] == FL && kinds[idx + mx + 1] == FL && !F.overlays.len)
									continue
								if (!(FL.flags & SMOOTH_ONLY_WITH_ITSELF) && isnull(F.set_update_icon) && FL.tier > 0 && k_w && k_e && k_s && k_n)
									var/ft = FL.tier
									if (k_w.tier > 0 && k_e.tier > 0 && k_s.tier > 0 && k_n.tier > 0 \
										&& k_w.tier <= ft && k_e.tier <= ft && k_s.tier <= ft && k_n.tier <= ft \
										&& (ft != 3 || (k_w.tier != 2 && k_e.tier != 2 && k_s.tier != 2 && k_n.tier != 2)) \
										&& (FL.liquid || !((k_n.liquid || k_s.liquid) && (k_e.liquid || k_w.liquid))) && !F.overlays.len)
										continue
								// What is drawn on a floor follows from its flooring and how those of its eight
								// neighbours meet it, except where water joins across a corner.
								if (isnull(F.set_update_icon) && (FL.flags & TURF_HAS_EDGES))
									k_w = drawn[idx - 1]
									k_e = drawn[idx + 1]
									k_s = drawn[idx - mx]
									k_n = drawn[idx + mx]
									var/decl/flooring/k_sw = drawn[idx - mx - 1]
									var/decl/flooring/k_se = drawn[idx - mx + 1]
									var/decl/flooring/k_nw = drawn[idx + mx - 1]
									var/decl/flooring/k_ne = drawn[idx + mx + 1]
									var/alist/meets = FL.look_meets || FL.start_look_meets()
									var/w = k_w ? (meets[k_w] || FL.look_meeting(k_w)) : FLOOR_LOOK_NONE
									var/e = k_e ? (meets[k_e] || FL.look_meeting(k_e)) : FLOOR_LOOK_NONE
									var/s = k_s ? (meets[k_s] || FL.look_meeting(k_s)) : FLOOR_LOOK_NONE
									var/n = k_n ? (meets[k_n] || FL.look_meeting(k_n)) : FLOOR_LOOK_NONE
									// Another floor's edge on this one turns its corner where a floor of its name is there too;
									// else only whether there is ground or water in the corners matters.
									var/sw = k_sw ? (meets[k_sw] || FL.look_meeting(k_sw)) : FLOOR_LOOK_NONE
									var/se = k_se ? (meets[k_se] || FL.look_meeting(k_se)) : FLOOR_LOOK_NONE
									var/nw = k_nw ? (meets[k_nw] || FL.look_meeting(k_nw)) : FLOOR_LOOK_NONE
									var/ne = k_ne ? (meets[k_ne] || FL.look_meeting(k_ne)) : FLOOR_LOOK_NONE
									if (k_sw)
										if (sw >= FLOOR_LOOK_NAMED && k_sw.tier)
											sw = k_sw.liquid ? FLOOR_LOOK_WATER : FLOOR_LOOK_GROUND
										if ((w > FLOOR_LOOK_NAMED && k_w.name == k_sw.name) || (e > FLOOR_LOOK_NAMED && k_e.name == k_sw.name) || (s > FLOOR_LOOK_NAMED && k_s.name == k_sw.name) || (n > FLOOR_LOOK_NAMED && k_n.name == k_sw.name))
											sw = "[k_sw.name][sw]"
									if (k_se)
										if (se >= FLOOR_LOOK_NAMED && k_se.tier)
											se = k_se.liquid ? FLOOR_LOOK_WATER : FLOOR_LOOK_GROUND
										if ((w > FLOOR_LOOK_NAMED && k_w.name == k_se.name) || (e > FLOOR_LOOK_NAMED && k_e.name == k_se.name) || (s > FLOOR_LOOK_NAMED && k_s.name == k_se.name) || (n > FLOOR_LOOK_NAMED && k_n.name == k_se.name))
											se = "[k_se.name][se]"
									if (k_nw)
										if (nw >= FLOOR_LOOK_NAMED && k_nw.tier)
											nw = k_nw.liquid ? FLOOR_LOOK_WATER : FLOOR_LOOK_GROUND
										if ((w > FLOOR_LOOK_NAMED && k_w.name == k_nw.name) || (e > FLOOR_LOOK_NAMED && k_e.name == k_nw.name) || (s > FLOOR_LOOK_NAMED && k_s.name == k_nw.name) || (n > FLOOR_LOOK_NAMED && k_n.name == k_nw.name))
											nw = "[k_nw.name][nw]"
									if (k_ne)
										if (ne >= FLOOR_LOOK_NAMED && k_ne.tier)
											ne = k_ne.liquid ? FLOOR_LOOK_WATER : FLOOR_LOOK_GROUND
										if ((w > FLOOR_LOOK_NAMED && k_w.name == k_ne.name) || (e > FLOOR_LOOK_NAMED && k_e.name == k_ne.name) || (s > FLOOR_LOOK_NAMED && k_s.name == k_ne.name) || (n > FLOOR_LOOK_NAMED && k_n.name == k_ne.name))
											ne = "[k_ne.name][ne]"
									look_key = "[F.layer]|[FL.look_number]|[w]|[e]|[s]|[n]|[sw]|[se]|[nw]|[ne]"
									look = looks[look_key]
					if (look)
						// What update_icon() drew on a floor like it.
						F.draw_floor_base()
						F.overlays = look
					else
						var/joins_before = water_joins_drawn
						F.update_icon()
						if (look_key && water_joins_drawn == joins_before)
							looks[look_key] = F.overlays.Copy()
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
			else if (flooring)
				flooring = null
		return
	make_plating(defer_icon_update = TRUE)
	flooring = newflooring
	flooring_stripped = (!newflooring && initial_flooring) ? TRUE : FALSE
	if (!ground_placing && streamed_ground)
		ground_mark_turf_dirty(src)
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
	if (!ground_placing && streamed_ground)
		ground_mark_turf_dirty(src)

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

