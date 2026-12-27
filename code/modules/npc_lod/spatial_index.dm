// Shared 16x16 spatial mob and POI cell index, 32x32 observer macro-cell
// tracker, and storey/LOS-aware perception query for NPC AI.
// All global registries stay null until first use (no eager global lists).

var/global/list/npc_mob_spatial_cells = null
var/global/list/npc_mob_spatial_pos = null
var/global/list/npc_poi_spatial_cells = null
var/global/list/npc_poi_spatial_pos = null
var/global/list/npc_observer_macro_cells = null
var/global/list/npc_observer_macro_turfs = null
var/global/npc_lod_wake_timer_pending = FALSE

/proc/npc_spatial_cell_key(z, x, y, cell_size = NPC_LOD_CELL_SIZE)
	return "[z]:[round((x - 1) / cell_size)]:[round((y - 1) / cell_size)]"

/proc/npc_spatial_index_mob(mob/living/M)
	if (!istype(M) || QDELETED(M))
		return FALSE
	var/turf/T = M.loc
	if (!isturf(T) || M.stat == DEAD)
		npc_spatial_unindex_mob(M)
		return FALSE
	if (!npc_mob_spatial_cells)
		npc_mob_spatial_cells = list()
		npc_mob_spatial_pos = list()
	var/new_key = npc_spatial_cell_key(T.z, T.x, T.y, NPC_LOD_CELL_SIZE)
	var/old_key = npc_mob_spatial_pos[M]
	if (old_key == new_key)
		return TRUE
	if (old_key)
		var/list/old_bucket = npc_mob_spatial_cells[old_key]
		if (old_bucket)
			old_bucket -= M
			if (!length(old_bucket))
				npc_mob_spatial_cells -= old_key
	var/list/new_bucket = npc_mob_spatial_cells[new_key]
	if (!new_bucket)
		new_bucket = list()
		npc_mob_spatial_cells[new_key] = new_bucket
	new_bucket[M] = TRUE
	npc_mob_spatial_pos[M] = new_key
	if (istype(M, /mob/living/simple_animal))
		npc_lod_track_live_id(M)
	return TRUE

/proc/npc_spatial_unindex_mob(mob/living/M)
	if (istype(M, /mob/living/simple_animal))
		npc_lod_untrack_live_id(M)
	if (npc_lod_tier1_queue && !isnull(M))
		npc_lod_tier1_queue.cancel(M)
	if (!npc_mob_spatial_pos || isnull(M))
		return FALSE
	var/old_key = npc_mob_spatial_pos[M]
	if (!old_key)
		return FALSE
	npc_mob_spatial_pos -= M
	var/list/old_bucket = npc_mob_spatial_cells[old_key]
	if (old_bucket)
		old_bucket -= M
		if (!length(old_bucket))
			npc_mob_spatial_cells -= old_key
	return TRUE

/proc/npc_spatial_index_poi(atom/A, kind = "poi")
	if (!A || QDELETED(A))
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		npc_spatial_unindex_poi(A)
		return FALSE
	if (!npc_poi_spatial_cells)
		npc_poi_spatial_cells = list()
		npc_poi_spatial_pos = list()
	var/new_key = npc_spatial_cell_key(T.z, T.x, T.y, NPC_LOD_CELL_SIZE)
	var/old_key = npc_poi_spatial_pos[A]
	if (old_key && old_key != new_key)
		var/list/old_bucket = npc_poi_spatial_cells[old_key]
		if (old_bucket)
			old_bucket -= A
			if (!length(old_bucket))
				npc_poi_spatial_cells -= old_key
	var/list/new_bucket = npc_poi_spatial_cells[new_key]
	if (!new_bucket)
		new_bucket = list()
		npc_poi_spatial_cells[new_key] = new_bucket
	new_bucket[A] = kind
	npc_poi_spatial_pos[A] = new_key
	return TRUE

/proc/npc_spatial_unindex_poi(atom/A)
	if (!npc_poi_spatial_pos || isnull(A))
		return FALSE
	var/old_key = npc_poi_spatial_pos[A]
	if (!old_key)
		return FALSE
	npc_poi_spatial_pos -= A
	var/list/old_bucket = npc_poi_spatial_cells[old_key]
	if (old_bucket)
		old_bucket -= A
		if (!length(old_bucket))
			npc_poi_spatial_cells -= old_key
	return TRUE

/proc/npc_spatial_pois_near(atom/center, radius = NPC_LOD_CELL_SIZE, kind = null)
	. = list()
	if (!npc_poi_spatial_cells || !center)
		return
	var/turf/CT = get_turf(center)
	if (!CT)
		return
	var/min_cx = round((max(1, CT.x - radius) - 1) / NPC_LOD_CELL_SIZE)
	var/max_cx = round((min(world.maxx, CT.x + radius) - 1) / NPC_LOD_CELL_SIZE)
	var/min_cy = round((max(1, CT.y - radius) - 1) / NPC_LOD_CELL_SIZE)
	var/max_cy = round((min(world.maxy, CT.y + radius) - 1) / NPC_LOD_CELL_SIZE)
	var/cz = CT.z
	for (var/cx = min_cx, cx <= max_cx, cx++)
		for (var/cy = min_cy, cy <= max_cy, cy++)
			var/key = "[cz]:[cx]:[cy]"
			var/list/bucket = npc_poi_spatial_cells[key]
			if (!bucket)
				continue
			for (var/atom/A in bucket.Copy())
				if (QDELETED(A))
					bucket -= A
					npc_poi_spatial_pos -= A
					if (!length(bucket))
						npc_poi_spatial_cells -= key
					continue
				if (kind && bucket[A] != kind)
					continue
				var/turf/AT = get_turf(A)
				if (!AT || AT.z != cz)
					continue
				if (max(abs(AT.x - CT.x), abs(AT.y - CT.y)) <= radius)
					. += A

/// Returns nearby living mobs within dist tiles from observer, pre-filtering
/// cell bounds, z, dead state, and storey before running LOS raycasts.
/proc/npc_perceive_mobs(mob/living/observer, dist = 14, require_los = TRUE, same_storey_only = TRUE)
	. = list()
	if (!istype(observer) || QDELETED(observer) || !npc_mob_spatial_cells)
		return
	var/turf/OT = get_turf(observer)
	if (!OT)
		return
	var/min_cx = round((max(1, OT.x - dist) - 1) / NPC_LOD_CELL_SIZE)
	var/max_cx = round((min(world.maxx, OT.x + dist) - 1) / NPC_LOD_CELL_SIZE)
	var/min_cy = round((max(1, OT.y - dist) - 1) / NPC_LOD_CELL_SIZE)
	var/max_cy = round((min(world.maxy, OT.y + dist) - 1) / NPC_LOD_CELL_SIZE)
	var/cz = OT.z
	var/check_storey = same_storey_only && length(loft_pieces)
	for (var/cx = min_cx, cx <= max_cx, cx++)
		for (var/cy = min_cy, cy <= max_cy, cy++)
			var/key = "[cz]:[cx]:[cy]"
			var/list/bucket = npc_mob_spatial_cells[key]
			if (!bucket)
				continue
			for (var/mob/living/M in bucket.Copy())
				if (M == observer)
					continue
				if (QDELETED(M) || M.stat == DEAD)
					bucket -= M
					npc_mob_spatial_pos -= M
					if (!length(bucket))
						npc_mob_spatial_cells -= key
					continue
				var/turf/MT = M.loc
				if (!isturf(MT) || MT.z != cz)
					continue
				if (max(abs(MT.x - OT.x), abs(MT.y - OT.y)) > dist)
					continue
				if (check_storey && storey_blocks(observer, M))
					continue
				if (require_los && !outbreak_sees(OT, MT))
					continue
				. += M

/proc/npc_nearest_observer_dist(turf/T)
	if (!T)
		return INFINITY
	var/list/turfs = npc_observer_macro_turfs
	if (!length(turfs))
		turfs = ecology_observer_turfs
	if (!length(turfs))
		return INFINITY
	var/best = INFINITY
	var/tz = T.z
	var/tx = T.x
	var/ty = T.y
	for (var/turf/O in turfs)
		if (!O || abs(O.z - tz) > 1)
			continue
		var/d = max(abs(O.x - tx), abs(O.y - ty))
		if (d < best)
			best = d
			if (best <= NPC_LOD_T2_ENTER)
				return best
	return best

/// Tracks observer movement across 32x32 macro-cells and schedules a debounced
/// wakeup check whenever the occupied macro-cell set changes.
/proc/npc_check_observer_cell_changes()
	var/list/new_cells = list()
	var/list/turfs = ecology_observer_turfs
	npc_observer_macro_turfs = length(turfs) ? turfs.Copy() : null
	if (length(turfs))
		for (var/turf/T in turfs)
			if (!T)
				continue
			new_cells[npc_spatial_cell_key(T.z, T.x, T.y, NPC_LOD_OBSERVER_CELL_SIZE)] = TRUE
	var/changed = FALSE
	if (!npc_observer_macro_cells)
		changed = length(new_cells) > 0
	else if (length(new_cells) != length(npc_observer_macro_cells))
		changed = TRUE
	else
		for (var/k in new_cells)
			if (!npc_observer_macro_cells[k])
				changed = TRUE
				break
	npc_observer_macro_cells = length(new_cells) ? new_cells : null
	if (changed && !npc_lod_wake_timer_pending)
		npc_lod_wake_timer_pending = TRUE
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(npc_lod_on_observer_cells_changed)), 2, TIMER_UNIQUE)
