// Sapphire SPK tile-pack ground source (tools/outbreak_world/): streams a
// pre-built 19,968 x 16,128 map (such as a converted Project Zomboid 78 x 63
// Knox County PZMC multi-layer pack of 256 x 256 cells) from the 64-bit sidecar
// behind the exact same /datum/ground_source interface as procedural Outbreak.

/area/caribbean/spk_pack
	name = "Knox County"

/area/caribbean/spk_pack/indoors
	name = "Knox County (indoors)"
	location = AREA_INSIDE

#define SPK_SQUARES_KEPT 8

/datum/ground_source/spk_pack
	var/area/outdoors
	var/area/indoors
	/// "cx,cy" -> list("t" = terrain_strip, "r" = roof_strip_or_null, "p" = list(idx_str -> list(prop_rec...)))
	var/list/squares_meta = list()
	var/here_strip = null
	var/here_roofs = null
	var/list/here_props = null
	var/left = 0
	var/bottom = 0

/datum/ground_source/spk_pack/New()
	..()
	outdoors = locate(/area/caribbean/spk_pack)
	if (!outdoors || outdoors.type != /area/caribbean/spk_pack)
		outdoors = new /area/caribbean/spk_pack
	indoors = new /area/caribbean/spk_pack/indoors

/datum/ground_source/spk_pack/prepare(datum/ground_square/S)
	left = S.world_left() - 1
	bottom = S.world_bottom() - 1
	var/key = "[S.cx],[S.cy]"
	var/list/cached = squares_meta[key]
	if (cached)
		squares_meta -= key
		squares_meta[key] = cached
		here_strip = cached["t"]
		here_roofs = cached["r"]
		here_props = cached["p"]
		return
	var/list/meta = streamed_ground ? (streamed_ground.sidecar_spk_square_meta_list(S.cx, S.cy) || streamed_ground.sidecar_spk_square_meta(S.cx, S.cy)) : null
	if (islist(meta) && istext(meta["t"]))
		here_strip = meta["t"]
		here_roofs = istext(meta["r"]) ? meta["r"] : null
		var/list/prop_map = null
		var/list/raw_props = meta["p"]
		if (islist(raw_props) && raw_props.len)
			var/list/idx_keys = ground_index_keys()
			prop_map = list()
			for (var/list/rec in raw_props)
				if (!islist(rec) || rec.len < 6)
					continue
				var/ridx = rec[1]
				if (ridx < 1 || ridx > idx_keys.len)
					continue
				var/pkey = idx_keys[ridx]
				if (!prop_map[pkey])
					prop_map[pkey] = list()
				prop_map[pkey] += list(rec)
		here_props = prop_map
		squares_meta[key] = list("t" = here_strip, "r" = here_roofs, "p" = here_props)
	else
		here_strip = streamed_ground?.sidecar_spk_square(S.cx, S.cy)
		here_roofs = null
		here_props = null
		if (here_strip)
			squares_meta[key] = list("t" = here_strip, "r" = null, "p" = null)
	while (squares_meta.len > SPK_SQUARES_KEPT)
		squares_meta.Cut(1, 2)

/// Returns the terrain code (0..63) at x, y from the cached SPK strip, defaulting to grass (1).
/datum/ground_source/spk_pack/proc/code_at(x, y)
	if (!here_strip)
		return 1
	var/idx = (y - bottom - 1) * GROUND_SQUARE + x - left
	if (idx < 1 || idx > length(here_strip))
		return 1
	return text2ascii(here_strip, idx) - 64

/// Returns the PZMC roof/indoor flag (0..63) at x, y, or 0 when absent.
/datum/ground_source/spk_pack/proc/roof_at(x, y)
	if (!here_roofs)
		return 0
	var/idx = (y - bottom - 1) * GROUND_SQUARE + x - left
	if (idx < 1 || idx > length(here_roofs))
		return 0
	return text2ascii(here_roofs, idx) - 64

/datum/ground_source/spk_pack/turf_path(x, y)
	switch (code_at(x, y))
		if (2)
			return /turf/floor/plating/road
		if (3)
			// The line goes on above or below it on a road that runs south to north.
			if (code_at(x, y + 1) == 3 || code_at(x, y - 1) == 3)
				return /turf/floor/plating/road/yellowline_center/upright
			return /turf/floor/plating/road/yellowline_center
		if (4)
			return /turf/floor/beach/water
		if (5)
			return /turf/floor/beach/sand
		if (6)
			return /turf/floor/gravel
		if (7)
			return /turf/floor/plating/concrete
		if (8)
			return /turf/floor/wood
		if (9)
			return /turf/wall/wood
		if (10)
			return /turf/floor/dirt
		if (11)
			return /turf/floor/dirt/ploughed
		if (12)
			return /turf/wall/cement
		if (13)
			return /turf/floor/plating/marble/tile
		if (14)
			return /turf/wall/concrete_blocks
	return /turf/floor/grass

/datum/ground_source/spk_pack/area_at(x, y)
	if (roof_at(x, y))
		return indoors
	var/code = code_at(x, y)
	return (code == 8 || code == 9 || code == 12 || code == 14) ? indoors : outdoors

/// Maps a PZMC numeric loot table id (1..6) to a zombie_city_roll_loot table name.
/datum/ground_source/spk_pack/proc/loot_table_name(table_id)
	switch (table_id)
		if (1)
			return "residential"
		if (2)
			return "grocery"
		if (3)
			return "hardware"
		if (4)
			return "medical"
		if (5)
			return "police"
		if (6)
			return "garage"
	return "residential"

/// Places PZMC roofs, doors, windows, furniture, and deferred-loot containers on tile T.
/datum/ground_source/spk_pack/furnish(turf/T)
	var/wx = streamed_ground ? streamed_ground.world_x(T) : T.x
	var/wy = streamed_ground ? streamed_ground.world_y(T) : T.y
	var/rf = roof_at(wx, wy)
	if (rf && !istype(T, /turf/wall))
		if (rf == 1)
			if (streamed_ground)
				streamed_ground.spawn_roof(/obj/roof/wood/zombie_city, T)
			else
				new /obj/roof/wood/zombie_city(T)
		else if (rf == 2)
			if (streamed_ground)
				streamed_ground.spawn_roof(/obj/roof/concrete/zombie_city, T)
			else
				new /obj/roof/concrete/zombie_city(T)
	if (!here_props)
		return
	var/idx = (wy - bottom - 1) * GROUND_SQUARE + wx - left
	var/list/recs = here_props[ground_index_keys()[idx]]
	if (!recs)
		return
	for (var/list/rec in recs)
		var/prop_id = rec[2]
		var/way = rec[3]
		var/loot_tbl = rec[4]
		var/atom/movable/AM = null
		switch (prop_id)
			if (1)
				AM = new /obj/structure/simple_door/key_door/anyone/singledoor/housedoor(T)
			if (2)
				AM = new /obj/structure/simple_door/key_door/anyone/doubledoor/steel/store_door(T)
			if (3)
				AM = new /obj/structure/simple_door/key_door/anyone/singledoor/privacy(T)
			if (4)
				AM = new /obj/structure/window/classic/metal(T)
			if (5)
				var/obj/structure/window_frame/metal/WF = new(T)
				WF.jagged = TRUE
				AM = WF
			if (6)
				AM = new /obj/structure/closet/cabinet(T)
			if (7)
				AM = new /obj/structure/closet/fridge(T)
			if (8)
				AM = new /obj/structure/closet/crate(T)
			if (9)
				AM = new /obj/structure/bed(T)
			if (10)
				AM = new /obj/structure/table/wood(T)
			if (11)
				AM = new /obj/structure/bed/chair(T)
			if (12)
				var/obj/structure/oven/stove/ST = new(T)
				ST.fuel = 0
				AM = ST
			if (13)
				AM = streamed_ground ? streamed_ground.spawn_live_tree(T) : new /obj/structure/wild/tree/live_tree(T)
			if (14)
				AM = new /obj/structure/props/car_wreck/vertical(T)
			if (15)
				AM = new /obj/structure/closet/cabinet/first_aid(T)
		if (!AM)
			continue
		if (way in list(NORTH, SOUTH, EAST, WEST))
			AM.set_dir(way)
		if (loot_tbl && (istype(AM, /obj/structure/closet) || istype(AM, /obj/item/weapon/storage)))
			stock_first(AM)

/// Stocks a deferred PZMC container O on first interaction using its recorded loot table and tier.
/datum/ground_source/spk_pack/stock(obj/O)
	var/wx = streamed_ground ? streamed_ground.world_x(O) : O.x
	var/wy = streamed_ground ? streamed_ground.world_y(O) : O.y
	var/datum/ground_square/S = streamed_ground?.square_at(wx, wy)
	if (!S)
		return
	turn_to(S)
	var/tbl = "residential"
	var/tier = 1
	if (here_props)
		var/idx = (wy - bottom - 1) * GROUND_SQUARE + wx - left
		var/list/recs = here_props[ground_index_keys()[idx]]
		if (recs)
			for (var/list/rec in recs)
				if (rec[4])
					tbl = loot_table_name(rec[4])
					tier = clamp(rec[5] || 1, 1, 3)
					break
	for (var/obj/item/I in zombie_city_roll_loot(O, tbl, tier))
		I.should_save = initial(I.should_save)

#undef SPK_SQUARES_KEPT
