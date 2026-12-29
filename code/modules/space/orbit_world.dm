// ============================================================
// Orbit world (orbital stations)
// ------------------------------------------------------------
// An orbit region (shard kind ORBIT, docs/orbital-stations-plan.md) is its
// own world: one large level of vacuum (maps/space/orbit.dmm, 2000 x 2000).
// Decks go up and down as storeys, never as levels.
//
// The level is cut into a grid of square lots (orbit_lot_size() tiles a
// side, ORBIT_LOT_SIZE on the real map). The lot registry hands lots out:
// a station, a capsule, a loaded encounter site or the transit lanes each
// hold whole lots. The arrival lot in the middle of the map is never
// released. The orbit chart (orbit_chart.dm) is the same map seen from
// afar: a chart square is orbit_chart_tiles() tiles, so a station's place
// on the chart is its place on the map.
//
// Open vacuum has no dynamic lighting (lighting_never): the sky
// (orbit_sky.dm) draws it, and a million lit vacuum tiles would cost about
// 500 MB and three minutes of startup on a 32-bit server. Its light comes from
// the sky's vacuum light on the light-only plane instead
// (/obj/screen/orbit_sky/vacuum_light, orbit_sky.dm); without it the
// light-only plane drew all of open space black.
//
// The level saves sparsely against vacuum (sparse kind "orbit",
// persistence/functions.dm). The registry is an ordinary saved object in
// the arrival lot whose fields are plain text and numbers.
// ============================================================

// Orbit stations: code/__defines/space.dm
#define ORBIT_VACUUM_C -100

// TRUE on an orbit world (the map, not the shard kind, so fixtures work).
/// Returns TRUE when the current map is the orbit world.
/proc/orbit_world()
	return istype(map, /obj/map_metadata/nomads/orbit)

// ---------------------------------------------------------------- ground

/turf/floor/space/orbit
	name = "vacuum"
	desc = "Open space. Nothing to stand on and nothing to breathe."
	is_diggable = FALSE
	lighting_never = TRUE
	// Under every other plane, so a client's turning sky (orbit_sky.dm) can
	// stand in for it; without one the space tile is drawn as usual.
	plane = SPACE_PLANE
	// Floors take their name from their flooring on creation. Plain space
	// flooring renamed every cell "space", so no cell matched the compiled
	// turf and the sparse save wrote all four million of them in full.
	initial_flooring = /decl/flooring/dirt/space/orbit
	// Laid with no flooring look of its own (make_plating), a vacuum cell
	// already looks as its icon refresh would leave it, so the boot's refresh
	// of four million floors (refresh_deferred_floor_icons) passes it by.
	base_name = "vacuum"
	base_desc = "Open space. Nothing to stand on and nothing to breathe."
	base_icon_state = "space"
	floor_icon_settled = TRUE

/decl/flooring/dirt/space/orbit
	name = /turf/floor/space/orbit::name
	desc = /turf/floor/space/orbit::desc

/turf/floor/space/orbit/outside_air_breathable(mob/breather = null)
	// Up on a station deck over open space (compartments.dm): that deck's room.
	var/storey = breather ? storey_of(breather) : 0
	return storey ? (compartment_breathable(storey) ? TRUE : FALSE) : FALSE

// The station lot quota, for code compiled before this file.
/// Returns how many lots each station may claim.
/proc/orbit_station_lot_quota()
	return ORBIT_STATION_LOT_QUOTA

// The cold of open space, for code compiled before this file.
/// Returns the ambient temperature in Celsius of open space.
/proc/orbit_ambient_c()
	return ORBIT_VACUUM_C

/turf/floor/space/orbit/outside_ambient_c(mob/breather = null)
	var/storey = breather ? storey_of(breather) : 0
	var/room = storey ? compartment_temperature_c(storey) : null
	return isnull(room) ? ORBIT_VACUUM_C : room

/area/caribbean/nomads/orbit
	name = "Orbit"
	base_turf = /turf/floor/space/orbit
	icon_state = "blue1"
	ambience = list()
	climate = "tundra"
	location = AREA_OUTSIDE

/obj/map_metadata/nomads/orbit
	building_levels = 0 // no open sky over orbit (building_admission.dm)
	season_dry_min_z = 1
	title = "Orbit"
	description = "Open space above the world. Crews live in sealed stations they launch, dock and keep alive themselves."
	battle_name = "orbit"
	mission_start_message = "<big>Open space above the world. Crews live in sealed stations they launch, dock and keep alive themselves.</big>"
	valid_weather_types = list(WEATHER_NONE)
	ambience = list()
	// The side of a lot in tiles (orbit_lot_size()); fixtures use smaller lots.
	var/lot_size = ORBIT_LOT_SIZE

/obj/map_metadata/nomads/orbit/New()
	..()
	orbit_sky_ensure_timer()

/obj/map_metadata/nomads/orbit/sparse_baselines(z)
	return list(/datum/sparse_baseline/orbit)

// ---------------------------------------------------------------- lots

// The side of a lot in tiles. The real map uses ORBIT_LOT_SIZE; a fixture's
// map settings may use smaller lots.
/// Returns the side of an orbit lot in tiles.
/proc/orbit_lot_size()
	var/obj/map_metadata/nomads/orbit/M = map
	if (istype(M) && isnum(M.lot_size) && M.lot_size >= 8)
		return M.lot_size
	return ORBIT_LOT_SIZE

/// Returns how many lots fit across the orbit level.
/proc/orbit_lots_across()
	return max(1, round(world.maxx / orbit_lot_size()))

/// Returns how many lots fit down the orbit level.
/proc/orbit_lots_down()
	return max(1, round(world.maxy / orbit_lot_size()))

/// Returns how many lots the orbit level holds.
/proc/orbit_lot_count()
	return orbit_lots_across() * orbit_lots_down()

/// Returns TRUE when lot is a valid lot number.
/proc/orbit_valid_lot(lot)
	return isnum(lot) && lot == round(lot) && lot >= 1 && lot <= orbit_lot_count()

// Lots count from the south-west corner, row by row.
/// Returns the lot at grid column i and row j (from 0), or 0 off the grid.
/proc/orbit_lot_at_grid(i, j)
	if (!isnum(i) || !isnum(j) || i < 0 || j < 0 || i >= orbit_lots_across() || j >= orbit_lots_down())
		return 0
	return 1 + i + j * orbit_lots_across()

/// Returns list(column, row) of lot, from 0.
/proc/orbit_lot_grid(lot)
	return list((lot - 1) % orbit_lots_across(), round((lot - 1) / orbit_lots_across()))

/// Returns the tiles of lot as list(x1, y1, x2, y2), or null for an invalid lot.
/proc/orbit_lot_box(lot)
	if (!orbit_valid_lot(lot))
		return null
	var/size = orbit_lot_size()
	var/list/g = orbit_lot_grid(lot)
	return list(g[1] * size + 1, g[2] * size + 1, (g[1] + 1) * size, (g[2] + 1) * size)

// x and y count from 1 at the lot's south-west corner.
/// Returns the turf at x, y inside lot, or null outside it.
/proc/orbit_lot_turf(lot, x, y)
	var/list/box = orbit_lot_box(lot)
	if (!box || !isnum(x) || !isnum(y) || x < 1 || y < 1 || x > orbit_lot_size() || y > orbit_lot_size())
		return null
	return locate(box[1] + x - 1, box[2] + y - 1, 1)

/// Returns every turf of lot.
/proc/orbit_lot_turfs(lot)
	var/list/box = orbit_lot_box(lot)
	if (!box)
		return list()
	return block(locate(box[1], box[2], 1), locate(box[3], box[4], 1))

/// Returns the turf in the middle of lot, or null.
/proc/orbit_lot_centre(lot)
	var/half = round(orbit_lot_size() / 2)
	return orbit_lot_turf(lot, half, half)

/// Returns the lot that turf or atom A lies in, or 0.
/proc/orbit_lot_of(atom/A)
	var/turf/T = get_turf(A)
	if (!T || !orbit_world())
		return 0
	var/size = orbit_lot_size()
	return orbit_lot_at_grid(round((T.x - 1) / size), round((T.y - 1) / size))

/// Returns the x of turf T counted from 1 inside its lot.
/proc/orbit_lot_x(turf/T)
	return T ? (T.x - 1) % orbit_lot_size() + 1 : 0

/// Returns the y of turf T counted from 1 inside its lot.
/proc/orbit_lot_y(turf/T)
	return T ? (T.y - 1) % orbit_lot_size() + 1 : 0

// The lot in the middle of the map: the arrival beacon's.
/// Returns the arrival lot.
/proc/orbit_arrival_lot()
	return orbit_lot_at_grid(round(orbit_lots_across() / 2), round(orbit_lots_down() / 2)) || 1

/// Returns the lots beside lot to the north, east, south and west, keyed by side.
/proc/orbit_lot_neighbours(lot)
	. = list()
	if (!orbit_valid_lot(lot))
		return
	var/list/g = orbit_lot_grid(lot)
	var/list/steps = list("north" = list(0, 1), "east" = list(1, 0), "south" = list(0, -1), "west" = list(-1, 0))
	for (var/side in steps)
		var/list/d = steps[side]
		var/other = orbit_lot_at_grid(g[1] + d[1], g[2] + d[2])
		if (other)
			.[side] = other

// ---------------------------------------------------------------- registry

var/global/obj/structure/orbit_registry/orbit_registry = null

// One per orbit world, in the arrival lot. Saved fields are text keys with
// number or text values only: owners["lot"] = owner id.
/obj/structure/orbit_registry
	name = "orbit registry"
	invisibility = 101
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/list/owners = list()
	// Where each party's station lies on the orbit chart (orbit_chart.dm):
	// chart_spots[owner id] = "x,y".
	var/list/chart_spots = list()
	// The lot pool (craft/plane_pool.dm): who holds which slot of a shared
	// lot, slot_owners["lot:n"] = owner id, and the admin switch that stops
	// sites being loaded (1 or 0).
	var/list/slot_owners = list()
	var/pool_paused = 0
	// The orbital day (orbit_station.dm): sunlit or not, and the seconds
	// left in this part of the orbit. Plain numbers, never a world.time.
	var/sunlit = 1
	var/sun_left = 1200

/obj/structure/orbit_registry/New()
	..()
	orbit_registry = src

/obj/structure/orbit_registry/Destroy()
	if (orbit_registry == src)
		orbit_registry = null
	return ..()

/obj/structure/orbit_registry/ex_act(severity)
	return

/// Returns the orbit registry that stores lot owners, creating it if needed, or null outside orbit.
/proc/orbit_get_registry()
	if (!orbit_world())
		return null
	if (!orbit_registry || QDELETED(orbit_registry))
		var/turf/T = orbit_lot_turf(orbit_arrival_lot(), 1, 1)
		if (!T)
			return null
		orbit_registry = locate(/obj/structure/orbit_registry) in T // any storey: the one registry object on its tile
		if (!orbit_registry)
			orbit_registry = new /obj/structure/orbit_registry(T)
	if (!islist(orbit_registry.owners))
		orbit_registry.owners = list()
	if (!islist(orbit_registry.chart_spots))
		orbit_registry.chart_spots = list()
	if (!islist(orbit_registry.slot_owners))
		orbit_registry.slot_owners = list()
	orbit_registry.owners["[orbit_arrival_lot()]"] = "arrival"
	return orbit_registry

/// Returns the owner key of lot, or null when it is free.
/proc/orbit_lot_owner(lot)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !orbit_valid_lot(lot))
		return null
	var/owner = R.owners["[lot]"]
	return istext(owner) && length(owner) ? owner : null

/// Returns the list of free lots, nearest the arrival lot first.
/proc/orbit_free_lots()
	var/list/free = list()
	if (!orbit_get_registry())
		return free
	var/list/middle = orbit_lot_grid(orbit_arrival_lot())
	var/list/by_ring = list()
	for (var/lot = 1, lot <= orbit_lot_count(), lot++)
		if (orbit_lot_owner(lot))
			continue
		var/list/g = orbit_lot_grid(lot)
		var/ring = max(abs(g[1] - middle[1]), abs(g[2] - middle[2]))
		if (!by_ring["[ring]"])
			by_ring["[ring]"] = list()
		by_ring["[ring]"] += lot
	for (var/ring = 0, ring <= max(orbit_lots_across(), orbit_lots_down()), ring++)
		if (by_ring["[ring]"])
			free += by_ring["[ring]"]
	return free

/// Returns the list of lots owned by owner.
/proc/orbit_owned_lots(owner)
	var/list/owned = list()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!istext(owner) || !R)
		return owned
	for (var/key in R.owners)
		if (R.owners[key] == owner)
			var/lot = text2num(key)
			if (orbit_valid_lot(lot))
				owned += lot
	return sortList(owned)

// Gives owner a free lot, or 0 when none is free or the owner already holds
// its quota. near: a lot to stay close to (a station's next lot sits beside
// its first; a site's lot holds its chart spot). Without one the lot nearest
// the arrival lot is taken.
/// Gives a free lot to owner within their quota, near lot near when given. Returns the lot, or 0.
/proc/orbit_claim_lot(owner, near = 0)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !istext(owner) || !length(owner) || owner == "arrival")
		return 0
	if (findtext(owner, "station:") == 1 && length(orbit_owned_lots(owner)) >= ORBIT_STATION_LOT_QUOTA)
		return 0
	var/lot = orbit_valid_lot(near) && !orbit_lot_owner(near) ? near : 0
	if (!lot)
		var/list/free = orbit_free_lots()
		if (!free.len)
			return 0
		lot = free[1]
		if (orbit_valid_lot(near))
			var/list/at = orbit_lot_grid(near)
			var/best = -1
			for (var/candidate in free)
				var/list/g = orbit_lot_grid(candidate)
				var/d = max(abs(g[1] - at[1]), abs(g[2] - at[2]))
				if (best < 0 || d < best)
					best = d
					lot = candidate
	R.owners["[lot]"] = owner
	return lot

// Frees a lot. Clearing what stands on it is separate: orbit_pool().release(lot, TRUE)
// empties it first (craft/plane_pool.dm).
/// Frees lot. Returns TRUE when released.
/proc/orbit_release_lot(lot)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	if (!R || !orbit_valid_lot(lot) || lot == orbit_arrival_lot())
		return FALSE
	R.owners -= "[lot]"
	return TRUE

// TRUE when nothing but vacuum and passing effects is left on lot.
/// Returns TRUE when lot is open space with nothing on it but ghosts and effects.
/proc/orbit_lot_empty(lot)
	if (!orbit_valid_lot(lot))
		return FALSE
	for (var/turf/T in orbit_lot_turfs(lot))
		if (!istype(T, /turf/floor/space/orbit))
			return FALSE
		for (var/atom/movable/A in T) // any storey: the whole stretch of space must be empty
			if (isobserver(A) || istype(A, /obj/effect) || istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))
				continue
			return FALSE
	return TRUE

// ---------------------------------------------------------------- edges

// The side of the map edge this turf is on, or null. Nothing lies past it.
/// Returns the map edge side (north, south, east or west) this turf is on, or null.
/turf/proc/orbit_edge_side()
	if (y >= world.maxy) return "north"
	if (y <= 1) return "south"
	if (x >= world.maxx) return "east"
	if (x <= 1) return "west"
	return null

/turf/floor/space/orbit/Entered(atom/movable/A, atom/old_loc)
	..()
	if (!A || A.loc != src || isobserver(A) || istype(A, /obj/effect) || istype(A, /obj/item/projectile))
		return
	if (istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))
		return
	if (A.anchored)
		return
	if (ishuman(A))
		orbit_eva_entered(A, old_loc)

// A vacuum cell nobody touched, for the sparse save (persistence/saving.dm
// checks the type, the area and that nothing stands on it first).
/// Returns TRUE when vacuum turf T is untouched and can be regenerated on load.
/proc/orbit_cell_bare(turf/T)
	return !T.persistence_export_frame

// TRUE when turf T lies in lot, at least margin tiles in from its edges.
/// Returns TRUE when T is inside lot with margin tiles to spare from its edges.
/proc/orbit_lot_inside(turf/T, lot, margin = 0)
	if (!T || !lot || orbit_lot_of(T) != lot)
		return FALSE
	var/lx = orbit_lot_x(T)
	var/ly = orbit_lot_y(T)
	var/size = orbit_lot_size()
	return lx > margin && ly > margin && lx <= size - margin && ly <= size - margin
