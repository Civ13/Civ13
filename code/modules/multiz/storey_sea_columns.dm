// Water columns: deep water goes down storey by storey to a seabed
// (docs/rock-storeys.md, "Ocean depths"; phase 2b, slice 1).
//
// Under a deep-water tile every storey from -1 down to its seabed storey is
// open water; the seabed storey is the bottom, where a diver would stand, and
// the rock storeys go on below it. Nothing is laid for the water: it is worked
// out from the tile when asked, so an ocean costs nothing until something
// goes down into it.
//
// How deep: deep salt water goes by distance to the nearest tile that is not
// deep water, so the coast shelves off into open water, the deep and the
// abyss far out. The land's seeded noise moves the bottom up or down a little
// for banks, seamounts and trenches. Deep lakes and rivers go down one to three
// storeys.

// Storeys of the seabed at the near and far edge of each zone.
#define SEA_SHELF_TOP -2
#define SEA_SHELF_BOTTOM -4
#define SEA_OPEN_TOP -5
#define SEA_OPEN_BOTTOM -12
#define SEA_DEEP_TOP -13
#define SEA_DEEP_BOTTOM -24
#define SEA_ABYSS_TOP -25
#define SEA_ABYSS_BOTTOM -33
// Distance (tiles from the nearest non-deep-water tile) at which the abyss bottoms out.
#define SEA_ABYSS_FAR 48
// How far a seamount or trench moves the bottom, in storeys either way.
#define SEA_NOISE_STOREYS 2
// The deepest a lake or river goes, and the distance from its shore at which it does.
#define SEA_LAKE_BOTTOM -3
#define SEA_LAKE_FAR 6

// Runtime only, worked out when first asked: 0 not yet, 1 no water column,
// otherwise the seabed storey (negative).
/turf/var/tmp/sea_seabed_cache = 0

/obj/map_metadata
	// The deepest a worked-out seabed goes on this map (negative storey), 0 for no limit. Authored boxes still go deeper.
	var/sea_seabed_floor = 0

/// Returns TRUE when T is deep water on the surface that has a water column under it.
/proc/sea_column_water(turf/T)
	return T ? sea_column_water_type(T.type) : FALSE

/// Returns TRUE when a turf of this type has a deep water column under it.
/proc/sea_column_water_type(path)
	if (ispath(path, /turf/floor/beach/water/ice/deep) || ispath(path, /turf/floor/beach/water/ice/salty/deep))
		return TRUE // frozen over, but the column under the ice is the same
	return ispath(path, /turf/floor/beach/water/deep) && !ispath(path, /turf/floor/beach/water/deep/saltwater/underwater)

/// Returns TRUE when T's water column is salt (the sea), open or frozen over.
/proc/sea_column_salt(turf/T)
	// A box a mapper set (storey_sea_authored.dm) says for itself.
	var/list/A = sea_authored_at(T)
	if (A && A[6])
		return A[8]
	return istype(T, /turf/floor/beach/water/deep/saltwater) || istype(T, /turf/floor/beach/water/ice/salty/deep)

/// Returns TRUE when T counts as water, not land, for how far the land is: deep water, or ice that froze over deep water (so the bottom stays put as the sea freezes and thaws). Ice over shallows counts as land, as the shallows do.
/proc/sea_distance_water(turf/T)
	return sea_column_water(T)

/// Returns how many 4-way steps T lies from the nearest tile on its level that is not water (sea_distance_water), up to SEA_ABYSS_FAR.
/proc/sea_land_distance(turf/T)
	for (var/r in 1 to SEA_ABYSS_FAR)
		for (var/dx in -r to r)
			var/x = T.x + dx
			if (x < 1 || x > world.maxx)
				continue
			var/dy = r - abs(dx)
			if (T.y + dy <= world.maxy && !sea_distance_water(locate(x, T.y + dy, T.z)))
				return r
			if (dy && T.y - dy >= 1 && !sea_distance_water(locate(x, T.y - dy, T.z)))
				return r
	return SEA_ABYSS_FAR

/// Returns the seabed storey of salt water distance tiles out from land, before the noise.
/proc/sea_seabed_for_distance(distance)
	if (distance <= SEA_ZONE_SHELF_MAX)
		return sea_band_lerp(SEA_SHELF_TOP, SEA_SHELF_BOTTOM, distance, 1, SEA_ZONE_SHELF_MAX)
	if (distance <= SEA_ZONE_OPEN_MAX)
		return sea_band_lerp(SEA_OPEN_TOP, SEA_OPEN_BOTTOM, distance, SEA_ZONE_SHELF_MAX + 1, SEA_ZONE_OPEN_MAX)
	if (distance <= SEA_ZONE_DEEP_MAX)
		return sea_band_lerp(SEA_DEEP_TOP, SEA_DEEP_BOTTOM, distance, SEA_ZONE_OPEN_MAX + 1, SEA_ZONE_DEEP_MAX)
	return sea_band_lerp(SEA_ABYSS_TOP, SEA_ABYSS_BOTTOM, distance, SEA_ZONE_DEEP_MAX + 1, SEA_ABYSS_FAR)

/// Returns the storey from top to bottom as distance goes from near to far (whole storeys).
/proc/sea_band_lerp(top, bottom, distance, near, far)
	if (far <= near)
		return top
	var/t = clamp((distance - near) / (far - near), 0, 1)
	return round(top + (bottom - top) * t, 1)

/// Returns the seabed storey under T (negative), or 0 when T has no water column.
/proc/sea_seabed_storey(turf/T)
	if (!T)
		return 0
	if (T.sea_seabed_cache)
		return T.sea_seabed_cache == 1 ? 0 : T.sea_seabed_cache
	var/seabed = sea_seabed_work_out(T)
	T.sea_seabed_cache = seabed || 1
	return seabed

/// Works out the seabed storey under T with no cache: see sea_seabed_storey.
/proc/sea_seabed_work_out(turf/T)
	// A bottom a mapper set wins, under water or under land (storey_sea_authored.dm).
	var/list/A = sea_authored_at(T)
	if (A && A[6])
		return A[6]
	if (!sea_column_water(T))
		return 0
	var/distance = sea_land_distance(T)
	var/salt = sea_column_salt(T)
	if (!salt)
		return sea_band_lerp(-1, SEA_LAKE_BOTTOM, distance, 1, SEA_LAKE_FAR)
	var/seabed = sea_seabed_for_distance(distance)
	// Banks and seamounts lift the bottom, trenches drop it; never shallower than the shelf.
	var/noise = dug_underground_noise("seabed", T.x, T.y)
	seabed += round((noise - 0.5) * 2 * SEA_NOISE_STOREYS, 1)
	var/floor = map ? map.sea_seabed_floor : 0
	return clamp(seabed, (isnum(floor) && floor < 0) ? max(SEA_ABYSS_BOTTOM, floor) : SEA_ABYSS_BOTTOM, SEA_SHELF_TOP)

/// Returns TRUE when storey under T is open water: from -1 (or under an authored rock ceiling) down to the seabed storey. A gallery dug there stays dry whatever the bottom works out to later.
/proc/sea_storey_is_water(turf/T, storey)
	if (!isnum(storey) || storey >= 0 || rock_dug(T, storey))
		return FALSE
	// Rock overhead a cave a mapper set stays rock (storey_sea_authored.dm).
	var/ceiling = sea_ceiling_storey(T)
	if (ceiling && storey >= ceiling)
		return FALSE
	var/seabed = sea_seabed_storey(T)
	return seabed && storey >= seabed

/// Returns the sea zone (SEA_ZONE_*) the seabed storey lies in, or 0 for none.
/proc/sea_zone_for_storey(seabed)
	if (!isnum(seabed) || seabed >= 0)
		return 0
	if (seabed >= SEA_SHELF_BOTTOM)
		return SEA_ZONE_SHELF
	if (seabed >= SEA_OPEN_BOTTOM)
		return SEA_ZONE_OPEN
	if (seabed >= SEA_DEEP_BOTTOM)
		return SEA_ZONE_DEEP
	return SEA_ZONE_ABYSS

/// Returns a line saying how deep the water over T goes, or null when T has no water column.
/proc/sea_depth_text(turf/T)
	var/seabed = sea_seabed_storey(T)
	if (!seabed)
		return null
	if (!sea_column_salt(T))
		return "The bottom lies [-seabed] storey\s down."
	return "The seabed lies [-seabed] storeys down: [sea_zone_name(sea_zone_for_storey(seabed))]."

/// Returns TRUE when the rock face of storey at T holds back the water of a column (the sea or a lake).
/proc/sea_face_weeps(turf/T, storey)
	return sea_storey_is_water(T, storey)

#undef SEA_SHELF_TOP
#undef SEA_SHELF_BOTTOM
#undef SEA_OPEN_TOP
#undef SEA_OPEN_BOTTOM
#undef SEA_DEEP_TOP
#undef SEA_DEEP_BOTTOM
#undef SEA_ABYSS_TOP
#undef SEA_ABYSS_BOTTOM
#undef SEA_ABYSS_FAR
#undef SEA_NOISE_STOREYS
#undef SEA_LAKE_BOTTOM
#undef SEA_LAKE_FAR
