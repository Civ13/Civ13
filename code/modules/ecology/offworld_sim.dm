// Eco-style off-world wildlife population simulation.
//
// Partitions each world level into ECO_ZONE_SIZE x ECO_ZONE_SIZE zones that
// hold only primitive coordinates, capacity caps, forage health, pollution
// averages, and integer population counts (never turf or mob references).
// Populations regrow, graze, interact across predator-prey trophic roles,
// respond to pollution, seasons, and hunting pressure, and migrate between
// cardinal neighbor zones without spawning animal instances until visitors
// arrive nearby (land_wildlife.dm).

/// Returns the remembered human hunting kills in the block matching zone Z.
/proc/eco_zone_hunt_kills(datum/eco_zone_state/Z)
	if (!istype(Z) || !land_wildlife_hunted)
		return 0
	var/key = "[Z.z]:[Z.zx - 1]:[Z.zy - 1]"
	var/list/entry = land_wildlife_hunted[key]
	if (!entry)
		return 0
	var/kills = entry[1] - round((world.time - entry[2]) / (30 MINUTES))
	if (kills <= 0)
		land_wildlife_hunted -= key
		return 0
	return kills

/// Per-zone off-world wildlife state. Stores zero turf or mob references.
/datum/eco_zone_state
	should_save = FALSE
	var/tmp/key
	var/tmp/z = 1
	var/tmp/zx = 1
	var/tmp/zy = 1
	var/tmp/min_x = 1
	var/tmp/max_x = ECO_ZONE_SIZE
	var/tmp/min_y = 1
	var/tmp/max_y = ECO_ZONE_SIZE
	var/tmp/forage_health = 1.0
	var/tmp/pollution_avg = 0
	var/tmp/pollution_from_turfs = FALSE
	var/tmp/dominant_climate = null
	var/tmp/habitat_tiles = 0
	var/tmp/last_sim_at = 0
	var/tmp/list/capacity
	var/tmp/list/offworld
	var/tmp/list/loaded
	var/tmp/list/frac
	var/tmp/list/eligible_species
	var/tmp/list/habitat_breakdown

/datum/eco_zone_state/New(_z = 1, _zx = 1, _zy = 1, _now = 0)
	..()
	z = max(1, round(_z))
	zx = max(1, round(_zx))
	zy = max(1, round(_zy))
	key = "[z]:[zx]:[zy]"
	min_x = (zx - 1) * ECO_ZONE_SIZE + 1
	min_y = (zy - 1) * ECO_ZONE_SIZE + 1
	var/raw_max_x = zx * ECO_ZONE_SIZE
	var/raw_max_y = zy * ECO_ZONE_SIZE
	max_x = (min_x <= world.maxx) ? min(world.maxx, raw_max_x) : raw_max_x
	max_y = (min_y <= world.maxy) ? min(world.maxy, raw_max_y) : raw_max_y
	last_sim_at = _now
	capacity = list()
	offworld = list()
	loaded = list()
	frac = list()
	eligible_species = list()
	habitat_breakdown = list()

/datum/eco_zone_state/persistence_runtime_var(var_key)
	switch (var_key)
		if ("key", "z", "zx", "zy", "min_x", "max_x", "min_y", "max_y", "forage_health", "pollution_avg", "pollution_from_turfs", "dominant_climate", "habitat_tiles", "last_sim_at", "capacity", "offworld", "loaded", "frac", "eligible_species", "habitat_breakdown")
			return TRUE
	return ..()

/datum/eco_zone_state/Destroy()
	capacity = null
	offworld = null
	loaded = null
	frac = null
	eligible_species = null
	habitat_breakdown = null
	return ..()

/// Returns total animals (off-world plus loaded) for species_key in this zone.
/datum/eco_zone_state/proc/total_for(species_key)
	return (offworld[species_key] || 0) + (loaded[species_key] || 0)

/// Returns the number of off-world animals of species_key available to materialize.
/datum/eco_zone_state/proc/available_to_load(species_key)
	return max(0, offworld[species_key] || 0)

/// Returns the combined off-world and loaded population across all species in this zone.
/datum/eco_zone_state/proc/total_population()
	. = 0
	var/list/seen = list()
	for (var/k in offworld)
		seen[k] = TRUE
		. += (offworld[k] || 0) + (loaded[k] || 0)
	for (var/k in loaded)
		if (!seen[k])
			. += loaded[k] || 0

/// Manages off-world ecological simulation across all habitat zones.
/datum/eco_population_sim
	should_save = FALSE
	var/tmp/list/zones
	var/tmp/list/zone_keys
	var/tmp/list/global_species_total
	var/tmp/list/species_ceilings
	var/tmp/list/species_table
	var/tmp/list/species_by_name
	var/tmp/synced_indexed_at = -1
	var/tmp/sim_cursor = 1
	var/tmp/last_pollution_sync = -1
	var/tmp/total_offworld_births = 0
	var/tmp/total_offworld_deaths = 0
	var/tmp/total_offworld_migrations = 0
	var/tmp/total_loads = 0
	var/tmp/total_unloads = 0
	var/tmp/total_loaded_births = 0
	var/tmp/total_loaded_deaths = 0
	var/tmp/total_claims = 0

/datum/eco_population_sim/New()
	..()
	zones = list()
	zone_keys = list()
	global_species_total = list()
	species_ceilings = list()
	species_table = list()
	species_by_name = list()

/datum/eco_population_sim/persistence_runtime_var(var_key)
	switch (var_key)
		if ("zones", "zone_keys", "global_species_total", "species_ceilings", "species_table", "species_by_name", "synced_indexed_at", "sim_cursor", "last_pollution_sync", "total_offworld_births", "total_offworld_deaths", "total_offworld_migrations", "total_loads", "total_unloads", "total_loaded_births", "total_loaded_deaths", "total_claims")
			return TRUE
	return ..()

/datum/eco_population_sim/Destroy()
	if (zones)
		for (var/k in zones)
			var/datum/eco_zone_state/Z = zones[k]
			if (Z)
				qdel(Z)
		zones.Cut()
	zones = null
	zone_keys = null
	global_species_total = null
	species_ceilings = null
	species_table = null
	species_by_name = null
	return ..()

/// Ensures a zone exists for grid coordinates (z, zx, zy) and returns it.
/datum/eco_population_sim/proc/get_or_create_zone(z, zx, zy)
	var/zkey = "[z]:[zx]:[zy]"
	var/datum/eco_zone_state/Z = zones[zkey]
	if (!Z)
		Z = new /datum/eco_zone_state(z, zx, zy, world.time)
		zones[zkey] = Z
		zone_keys += zkey
	return Z

/// Registers an externally constructed zone (used by benchmarks and unit probes).
/datum/eco_population_sim/proc/register_zone(datum/eco_zone_state/Z)
	if (!istype(Z))
		return null
	if (!zones[Z.key])
		zone_keys += Z.key
	zones[Z.key] = Z
	return Z

/// Adjusts offworld count for species_key in Z and updates global_species_total in O(1).
/datum/eco_population_sim/proc/adjust_offworld(datum/eco_zone_state/Z, species_key, delta)
	if (!Z || !species_key || !delta)
		return 0
	var/before = Z.offworld[species_key] || 0
	var/after = max(0, before + delta)
	var/actual = after - before
	if (!actual)
		return 0
	Z.offworld[species_key] = after
	global_species_total[species_key] = max(0, (global_species_total[species_key] || 0) + actual)
	return actual

/// Adjusts loaded count for species_key in Z and updates global_species_total in O(1).
/datum/eco_population_sim/proc/adjust_loaded(datum/eco_zone_state/Z, species_key, delta)
	if (!Z || !species_key || !delta)
		return 0
	var/before = Z.loaded[species_key] || 0
	var/after = max(0, before + delta)
	var/actual = after - before
	if (!actual)
		return 0
	Z.loaded[species_key] = after
	global_species_total[species_key] = max(0, (global_species_total[species_key] || 0) + actual)
	return actual

/// Recomputes global_species_total across all zones. Called after index rebuilds.
/datum/eco_population_sim/proc/recompute_global_totals()
	global_species_total = list()
	for (var/datum/ecology_species/S in species_table)
		global_species_total[S.name] = 0
	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		var/list/seen = list()
		for (var/sk in Z.offworld)
			seen[sk] = TRUE
			var/sum = (Z.offworld[sk] || 0) + (Z.loaded[sk] || 0)
			if (sum > 0)
				global_species_total[sk] = (global_species_total[sk] || 0) + sum
		for (var/sk in Z.loaded)
			if (!seen[sk])
				var/lval = Z.loaded[sk] || 0
				if (lval > 0)
					global_species_total[sk] = (global_species_total[sk] || 0) + lval

/// Refreshes species lookup caches and ceilings from sp_list.
/datum/eco_population_sim/proc/sync_species_table(list/sp_list)
	species_table = sp_list ? sp_list : list()
	species_by_name = list()
	species_ceilings = list()
	for (var/datum/ecology_species/S in species_table)
		species_by_name[S.name] = S
		species_ceilings[S.name] = max(0, S.target)

/// Rebuilds zone capacities and habitat profiles from an ecology spawner index.
/datum/eco_population_sim/proc/rebuild_from_index(datum/ecology_spawner/E)
	var/list/sp_list = (E && E.species) ? E.species : ecology_species_list()
	sync_species_table(sp_list)
	synced_indexed_at = E ? E.indexed_at : world.time

	var/map_cap = map ? map.ecology_wildlife_cap : 450
	if (map_cap <= 0)
		for (var/datum/ecology_species/S in species_table)
			species_ceilings[S.name] = 0
		for (var/k in zone_keys)
			var/datum/eco_zone_state/Z = zones[k]
			if (!Z)
				continue
			Z.capacity = list()
			Z.eligible_species = list()
			for (var/sk in Z.offworld)
				Z.offworld[sk] = 0
		recompute_global_totals()
		return

	if (streamed_ground)
		for (var/k in zone_keys)
			var/datum/eco_zone_state/Z = zones[k]
			if (Z)
				sync_lazy_zone_species(Z)
		recompute_global_totals()
		return

	if (!E || !E.habitat_cells || !E.habitat_cells.len)
		recompute_global_totals()
		return

	// Reset per-zone breakdown and capacity while preserving offworld/loaded populations.
	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		Z.habitat_breakdown = list()
		Z.capacity = list()
		Z.eligible_species = list()
		Z.habitat_tiles = 0
		Z.dominant_climate = null

	var/cells_per_zone = max(1, round(ECO_ZONE_SIZE / ECO_CELL_SIZE))
	var/tile_per_cell = ECO_CELL_SIZE * ECO_CELL_SIZE
	var/list/climate_counts = list()
	var/list/cells_seen = list()
	for (var/hg_key in E.habitat_cells)
		var/list/parts = splittext(hg_key, "|")
		var/climate = parts[1]
		var/list/cells = E.habitat_cells[hg_key]
		for (var/list/cell in cells)
			var/cz = cell[1]
			var/cx = cell[2]
			var/cy = cell[3]
			var/zx = round((cx - 1) / cells_per_zone) + 1
			var/zy = round((cy - 1) / cells_per_zone) + 1
			var/datum/eco_zone_state/Z = get_or_create_zone(cz, zx, zy)
			Z.habitat_breakdown[hg_key] = (Z.habitat_breakdown[hg_key] || 0) + 1
			var/list/cc = climate_counts[Z.key]
			if (!cc)
				cc = list()
				climate_counts[Z.key] = cc
			cc[climate] = (cc[climate] || 0) + 1
			var/list/cs = cells_seen[Z.key]
			if (!cs)
				cs = list()
				cells_seen[Z.key] = cs
			cs["[cx]:[cy]"] = TRUE

	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		var/list/cs = cells_seen[k]
		if (cs)
			Z.habitat_tiles = min(ECO_ZONE_SIZE * ECO_ZONE_SIZE, cs.len * tile_per_cell)
		var/list/cc = climate_counts[k]
		if (cc)
			var/best_clim = null
			var/best_cnt = -1
			for (var/cl in cc)
				if (cc[cl] > best_cnt)
					best_cnt = cc[cl]
					best_clim = cl
			Z.dominant_climate = best_clim

	// Largest-remainder capacity allocation preserves rare species (target 4..8)
	// without rounding down to 0 or exceeding S.target across zones.
	for (var/datum/ecology_species/S in species_table)
		var/target = max(0, S.target)
		if (target <= 0)
			continue
		var/list/matching = list()
		var/list/weights = list()
		var/total_weight = 0
		for (var/k in zone_keys)
			var/datum/eco_zone_state/Z = zones[k]
			if (!Z || !Z.habitat_breakdown.len)
				continue
			var/w = 0
			for (var/hg_key in Z.habitat_breakdown)
				var/list/parts = splittext(hg_key, "|")
				if ((parts[1] in S.biomes) && (text2num(parts[2]) & S.grounds))
					w += Z.habitat_breakdown[hg_key]
			if (w > 0)
				matching += Z
				weights[Z.key] = w
				total_weight += w
		if (total_weight <= 0)
			continue

		var/list/remainders = list()
		var/assigned = 0
		for (var/datum/eco_zone_state/Z in matching)
			var/exact = target * weights[Z.key] / total_weight
			var/base = round(exact) // floor in DM
			Z.capacity[S.name] = base
			remainders[Z.key] = exact - base
			assigned += base

		var/left = target - assigned
		if (left > 0)
			// Sort matching zone indices by descending remainder.
			var/list/ordered = matching.Copy()
			var/n = ordered.len
			for (var/i = 1, i <= n && i <= left, i++)
				var/best_idx = i
				var/datum/eco_zone_state/best_z = ordered[i]
				var/best_r = remainders[best_z.key]
				for (var/j = i + 1, j <= n, j++)
					var/datum/eco_zone_state/cand = ordered[j]
					var/cand_r = remainders[cand.key]
					if (cand_r > best_r || (cand_r == best_r && weights[cand.key] > weights[best_z.key]))
						best_idx = j
						best_z = cand
						best_r = cand_r
				if (best_idx != i)
					ordered.Swap(i, best_idx)
				best_z.capacity[S.name] = (best_z.capacity[S.name] || 0) + 1

		var/seed_budget = min(target, max(1, round(target * 0.7, 1)))
		var/z_idx = 0
		for (var/datum/eco_zone_state/Z in matching)
			var/cap = Z.capacity[S.name] || 0
			if (cap <= 0)
				continue
			z_idx++
			Z.eligible_species |= S.name
			var/ld = Z.loaded[S.name] || 0
			if ((S.name in Z.offworld) || (S.name in Z.loaded))
				Z.offworld[S.name] = clamp(Z.offworld[S.name] || 0, 0, max(0, cap - ld))
			else
				var/seed = 0
				if (seed_budget > 0 && cap > ld)
					if (cap == 1)
						if (z_idx == 1 || ((z_idx * 7) % 10) < 7)
							seed = 1
					else
						seed = min(cap - ld, max(1, round(cap * 0.7, 1)), seed_budget)
				Z.offworld[S.name] = seed
				seed_budget = max(0, seed_budget - seed)

	// Clamp any pre-existing species entries in zones that lost capacity.
	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		for (var/sk in Z.offworld)
			var/cap = Z.capacity[sk] || 0
			var/ld = Z.loaded[sk] || 0
			if ((Z.offworld[sk] || 0) > max(0, cap - ld))
				Z.offworld[sk] = max(0, cap - ld)

	recompute_global_totals()

/// Populates species capacities on a lazily created zone (streamed_ground or unindexed probes).
/datum/eco_population_sim/proc/sync_lazy_zone_species(datum/eco_zone_state/Z, list/species = null)
	if (!Z)
		return
	var/list/sp_list = species ? species : (species_table.len ? species_table : ecology_species_list())
	if (!species_table.len && sp_list.len)
		sync_species_table(sp_list)
	var/map_cap = map ? map.ecology_wildlife_cap : 450
	if (map_cap <= 0)
		Z.capacity = list()
		Z.eligible_species = list()
		return
	for (var/datum/ecology_species/S in sp_list)
		if (!(S.name in species_by_name))
			species_by_name[S.name] = S
			species_ceilings[S.name] = max(0, S.target)
		var/t = max(0, S.target)
		species_ceilings[S.name] = t
		if (t <= 0)
			continue
		if (Z.dominant_climate && !(Z.dominant_climate in S.biomes))
			continue
		Z.capacity[S.name] = t
		Z.eligible_species |= S.name
		if (!(S.name in Z.offworld) && !(S.name in Z.loaded))
			var/headroom = max(0, t - (global_species_total[S.name] || 0))
			var/want = min(headroom, max(0, round(t * 0.7, 1)))
			if (!want && headroom > 0 && t == 1)
				want = 1
			if (want > 0)
				adjust_offworld(Z, S.name, want)
			else
				Z.offworld[S.name] = 0

/// Lazily creates or returns the zone containing turf T (for streamed_ground and probes).
/datum/eco_population_sim/proc/ensure_zone_at(turf/T, list/species = null)
	if (!isturf(T))
		return null
	var/zx = round((T.x - 1) / ECO_ZONE_SIZE) + 1
	var/zy = round((T.y - 1) / ECO_ZONE_SIZE) + 1
	var/zkey = "[T.z]:[zx]:[zy]"
	var/datum/eco_zone_state/Z = zones[zkey]
	if (Z)
		return Z
	Z = get_or_create_zone(T.z, zx, zy)
	var/climate = ecology_outdoor_climate(T)
	if (!climate)
		var/area/A = get_area(T)
		if (A && A.climate)
			climate = A.climate
	Z.dominant_climate = climate
	Z.habitat_tiles = (Z.max_x - Z.min_x + 1) * (Z.max_y - Z.min_y + 1)
	sync_lazy_zone_species(Z, species)
	return Z

/// Returns the zone containing turf T, or null if not initialized.
/datum/eco_population_sim/proc/zone_for_turf(turf/T)
	if (!isturf(T))
		return null
	var/zx = round((T.x - 1) / ECO_ZONE_SIZE) + 1
	var/zy = round((T.y - 1) / ECO_ZONE_SIZE) + 1
	return zones["[T.z]:[zx]:[zy]"]

/// Returns all initialized zones on T.z intersecting the square of half-size radius around T.
/datum/eco_population_sim/proc/zones_near_turf(turf/T, radius = ECO_ZONE_SIZE)
	. = list()
	if (!isturf(T))
		return
	var/zx_min = max(1, round((max(1, T.x - radius) - 1) / ECO_ZONE_SIZE) + 1)
	var/zx_max = max(zx_min, round((max(1, T.x + radius) - 1) / ECO_ZONE_SIZE) + 1)
	var/zy_min = max(1, round((max(1, T.y - radius) - 1) / ECO_ZONE_SIZE) + 1)
	var/zy_max = max(zy_min, round((max(1, T.y + radius) - 1) / ECO_ZONE_SIZE) + 1)
	for (var/zx = zx_min, zx <= zx_max, zx++)
		for (var/zy = zy_min, zy <= zy_max, zy++)
			var/datum/eco_zone_state/Z = zones["[T.z]:[zx]:[zy]"]
			if (Z)
				. += Z

/// Returns total off-world animals of species_key within radius of visitor turf T.
/datum/eco_population_sim/proc/available_for_visitor(turf/T, species_key, radius = 33)
	. = 0
	if (!isturf(T) || !species_key)
		return
	for (var/datum/eco_zone_state/Z in zones_near_turf(T, radius))
		. += Z.available_to_load(species_key)

/// Returns the best zone near T that has available off-world stock for species_key, or null.
/datum/eco_population_sim/proc/find_zone_to_load(turf/T, species_key, radius = 36)
	if (!isturf(T) || !species_key)
		return null
	var/datum/eco_zone_state/direct = zone_for_turf(T)
	if (direct && direct.available_to_load(species_key) > 0)
		return direct
	var/datum/eco_zone_state/best = null
	var/best_avail = 0
	for (var/datum/eco_zone_state/Z in zones_near_turf(T, radius))
		var/avail = Z.available_to_load(species_key)
		if (avail > best_avail)
			best_avail = avail
			best = Z
	return best

/// Moves 1 animal of species_key from off-world to loaded in Z (or nearest zone to T). Returns the zone used, or null.
/datum/eco_population_sim/proc/record_load(turf/T, species_key, datum/eco_zone_state/Z = null, radius = 36)
	if (!species_key)
		return null
	if (!Z && isturf(T))
		Z = find_zone_to_load(T, species_key, radius)
	if (!Z || Z.available_to_load(species_key) <= 0)
		return null
	Z.offworld[species_key] = max(0, (Z.offworld[species_key] || 0) - 1)
	Z.loaded[species_key] = (Z.loaded[species_key] || 0) + 1
	total_loads++
	return Z

/// Moves 1 loaded animal back to off-world in zone_key. Returns TRUE when reconciled.
/datum/eco_population_sim/proc/record_unload(zone_key, species_key)
	var/datum/eco_zone_state/Z = istype(zone_key, /datum/eco_zone_state) ? zone_key : zones[zone_key]
	if (!Z || !species_key)
		return FALSE
	var/cur_loaded = Z.loaded[species_key] || 0
	if (cur_loaded <= 0)
		return FALSE
	Z.loaded[species_key] = cur_loaded - 1
	Z.offworld[species_key] = (Z.offworld[species_key] || 0) + 1
	total_unloads++
	return TRUE

/// Records a birth beside a loaded transient animal in zone_key. Returns TRUE when counted.
/datum/eco_population_sim/proc/record_loaded_birth(zone_key, species_key)
	var/datum/eco_zone_state/Z = istype(zone_key, /datum/eco_zone_state) ? zone_key : zones[zone_key]
	if (!Z || !species_key)
		return FALSE
	adjust_loaded(Z, species_key, 1)
	total_loaded_births++
	return TRUE

/// Records the death or non-unload removal of a loaded transient animal in zone_key.
/datum/eco_population_sim/proc/record_loaded_removed(zone_key, species_key, is_death = TRUE)
	var/datum/eco_zone_state/Z = istype(zone_key, /datum/eco_zone_state) ? zone_key : zones[zone_key]
	if (!Z || !species_key)
		return FALSE
	var/removed = -adjust_loaded(Z, species_key, -1)
	if (removed > 0 && is_death)
		total_loaded_deaths += removed
	return removed > 0

/// Records a transient animal being claimed/tamed, leaving transient accounting.
/datum/eco_population_sim/proc/record_claim(zone_key, species_key)
	var/datum/eco_zone_state/Z = istype(zone_key, /datum/eco_zone_state) ? zone_key : zones[zone_key]
	if (!Z || !species_key)
		return FALSE
	var/removed = -adjust_loaded(Z, species_key, -1)
	if (removed > 0)
		total_claims += removed
	return removed > 0

/// Returns total off-world non-predator prey near turf T (for trap unseen-game checks).
/datum/eco_population_sim/proc/offworld_prey_near(turf/T, radius = 0)
	if (!isturf(T))
		return 0
	var/list/check_zones
	if (radius > 0)
		check_zones = zones_near_turf(T, radius)
	else
		var/datum/eco_zone_state/Z = zone_for_turf(T)
		if (!Z)
			return 0
		check_zones = list(Z)
	. = 0
	for (var/datum/eco_zone_state/Z in check_zones)
		for (var/sk in Z.offworld)
			var/count = Z.offworld[sk] || 0
			if (count <= 0)
				continue
			var/datum/ecology_species/S = species_by_name[sk]
			if (!S || S.trophic_role != ECO_TROPHIC_PREDATOR)
				. += count

/// Refreshes per-zone pollution averages boundedly from polluted_turfs.
/datum/eco_population_sim/proc/refresh_pollution(max_turfs = 512)
	last_pollution_sync = world.time
	if (!polluted_turfs || !polluted_turfs.len)
		for (var/k in zone_keys)
			var/datum/eco_zone_state/Z = zones[k]
			if (Z && Z.pollution_from_turfs)
				Z.pollution_avg = 0
				Z.pollution_from_turfs = FALSE
		return
	var/list/sums = list()
	var/limit = min(polluted_turfs.len, max_turfs)
	var/step_n = polluted_turfs.len > max_turfs ? max(1, round(polluted_turfs.len / max_turfs)) : 1
	for (var/i = 1, i <= polluted_turfs.len && limit > 0, i += step_n)
		var/turf/T = polluted_turfs[i]
		if (!istype(T) || T.pollution <= 0)
			continue
		var/zx = round((T.x - 1) / ECO_ZONE_SIZE) + 1
		var/zy = round((T.y - 1) / ECO_ZONE_SIZE) + 1
		var/zkey = "[T.z]:[zx]:[zy]"
		sums[zkey] = (sums[zkey] || 0) + T.pollution * step_n
		limit--
	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		if (k in sums)
			var/denom = max(1, Z.habitat_tiles ? Z.habitat_tiles : (Z.max_x - Z.min_x + 1) * (Z.max_y - Z.min_y + 1))
			Z.pollution_avg = clamp(sums[k] / denom, 0, 100)
			Z.pollution_from_turfs = TRUE
		else if (Z.pollution_from_turfs)
			Z.pollution_avg = 0
			Z.pollution_from_turfs = FALSE

/// Returns player heatmap pressure at the center of zone Z, or 0 when unavailable.
/datum/eco_population_sim/proc/zone_player_pressure(datum/eco_zone_state/Z)
	if (!Z || !ecology_spawner || !ecology_spawner.heatmap || !ecology_spawner.heatmap.coverage_valid)
		return 0
	var/cx = round((round((Z.min_x + Z.max_x) / 2) - 1) / ECO_CELL_SIZE) + 1
	var/cy = round((round((Z.min_y + Z.max_y) / 2) - 1) / ECO_CELL_SIZE) + 1
	var/p = ecology_spawner.heatmap.pressure(ecology_spawner.now_seconds(), list(Z.z, cx, cy), ecology_spawner.heatmap.epoch)
	return isnum(p) ? clamp(p, 0, 1) : 0

/// Computes relative habitat suitability score for species S in zone Z.
/datum/eco_population_sim/proc/zone_suitability_score(datum/eco_zone_state/Z, datum/ecology_species/S, temp_c = null)
	if (!Z)
		return 0
	var/poll_f = clamp(1 - (Z.pollution_avg / ECO_POLLUTION_BLOCK), 0, 1)
	var/hunt_f = 1 - min(0.9, eco_zone_hunt_kills(Z) * 0.2)
	var/player_f = 1 - min(0.8, zone_player_pressure(Z))
	var/therm_f = S ? clamp(land_wildlife_migration_weight(S, temp_c), 0.1, 3) : 1
	return Z.forage_health * poll_f * hunt_f * player_f * therm_f

/// Runs a bounded simulation slice of up to max_zones zones at time now. Returns zones stepped.
/datum/eco_population_sim/proc/step_slice(now = world.time, max_zones = ECO_SIM_ZONE_BATCH)
	if (!zone_keys || !zone_keys.len)
		return 0
	if (map && map.ecology_wildlife_cap <= 0)
		return 0
	if (last_pollution_sync != now)
		refresh_pollution(512)
	var/count = min(max_zones, zone_keys.len)
	var/processed = 0
	for (var/i = 1, i <= count, i++)
		if (sim_cursor > zone_keys.len)
			sim_cursor = 1
		var/k = zone_keys[sim_cursor]
		sim_cursor++
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		var/dt = Z.last_sim_at ? clamp(now - Z.last_sim_at, 0, ECO_SIM_MAX_DT) : ECO_SIM_INTERVAL
		Z.last_sim_at = now
		if (dt > 0 && step_zone(Z, dt))
			processed++
	return processed

/// Simulates ecological progression for zone Z over elapsed deciseconds dt.
/datum/eco_population_sim/proc/step_zone(datum/eco_zone_state/Z, dt, temp_c = null)
	if (!istype(Z) || dt <= 0)
		return FALSE
	if (map && map.ecology_wildlife_cap <= 0)
		return FALSE
	var/minutes = dt / (1 MINUTE)
	if (minutes <= 0)
		return FALSE

	// Pick up local turf pollution when step_zone is called directly in probes.
	if (polluted_turfs && polluted_turfs.len && last_pollution_sync != world.time && polluted_turfs.len <= 256)
		var/p_sum = 0
		for (var/turf/T in polluted_turfs)
			if (istype(T) && T.pollution > 0 && T.z == Z.z && T.x >= Z.min_x && T.x <= Z.max_x && T.y >= Z.min_y && T.y <= Z.max_y)
				p_sum += T.pollution
		if (p_sum > 0)
			var/denom = max(1, Z.habitat_tiles ? Z.habitat_tiles : (Z.max_x - Z.min_x + 1) * (Z.max_y - Z.min_y + 1))
			Z.pollution_avg = clamp(p_sum / denom, 0, 100)
			Z.pollution_from_turfs = TRUE
		else if (Z.pollution_from_turfs)
			Z.pollution_avg = 0
			Z.pollution_from_turfs = FALSE

	if (isnull(temp_c))
		var/turf/center = locate(round((Z.min_x + Z.max_x) / 2), round((Z.min_y + Z.max_y) / 2), Z.z)
		if (isturf(center))
#ifdef CORE_HAS_ENV_WEATHER
			temp_c = env_weather_temp_c_at(center)
#endif
			if (isnull(temp_c) && weather_air)
				temp_c = weather_air_temp_at(center)

	// Step A: Habitat suitability & forage regrowth/depletion.
	var/pollution_factor = clamp(1 - (Z.pollution_avg / ECO_POLLUTION_BLOCK), 0, 1)
	var/graze_demand = 0
	var/total_herb_cap = 0
	for (var/k in Z.eligible_species)
		var/datum/ecology_species/S = species_by_name[k]
		if (!S || S.trophic_role == ECO_TROPHIC_PREDATOR || S.forage_weight <= 0)
			continue
		graze_demand += Z.total_for(k) * S.forage_weight
		total_herb_cap += (Z.capacity[k] || 0) * S.forage_weight
	var/graze_load = graze_demand / max(1, total_herb_cap)
	var/season_mod = 1.0
	if (season == SEASON_WINTER && !(Z.dominant_climate in list("tundra", "taiga")))
		season_mod = 0.35
	var/forage_balance = 1 - graze_load
	var/forage_delta = 0
	if (forage_balance > 0)
		forage_delta = ECO_FORAGE_REGROW_RATE * forage_balance * pollution_factor * season_mod * minutes
	else
		forage_delta = ECO_FORAGE_REGROW_RATE * forage_balance * minutes
	if (Z.pollution_avg > 0)
		forage_delta -= 0.02 * (Z.pollution_avg / 100) * minutes
	Z.forage_health = clamp(Z.forage_health + forage_delta, ECO_FORAGE_MIN, 1.0)

	// Step B: Effective capacity and inter-zone migration before attrition.
	var/hunt_pressure = min(0.9, eco_zone_hunt_kills(Z) * 0.2)
	var/player_pressure = zone_player_pressure(Z)
	var/list/k_eff_map = list()

	for (var/k in Z.eligible_species)
		var/datum/ecology_species/S = species_by_name[k]
		if (!S)
			continue
		var/base_cap = Z.capacity[k] || 0
		var/thermal_w = land_wildlife_migration_weight(S, temp_c)
		var/suitability = thermal_w ? clamp(thermal_w, 0.25, 1.5) : 0
		var/k_eff = 0
		if (base_cap > 0 && pollution_factor > 0 && suitability > 0)
			k_eff = max(1, round(base_cap * Z.forage_health * pollution_factor * suitability, 1))
		k_eff_map[k] = k_eff

	var/disturbed = (hunt_pressure >= 0.4 || player_pressure > 0.2 || Z.forage_health < 0.35)
	var/list/neighbors = list()
	for (var/list/offset in list(list(1, 0), list(-1, 0), list(0, 1), list(0, -1)))
		var/nzx = Z.zx + offset[1]
		var/nzy = Z.zy + offset[2]
		if (nzx < 1 || nzy < 1)
			continue
		var/datum/eco_zone_state/NZ = zones["[Z.z]:[nzx]:[nzy]"]
		if (NZ)
			neighbors += NZ
	if (neighbors.len)
		for (var/k in Z.eligible_species)
			var/n_off = Z.offworld[k] || 0
			if (n_off <= 0)
				continue
			var/k_eff = k_eff_map[k]
			var/surplus = max(0, n_off - k_eff)
			if (surplus <= 0 && !disturbed)
				continue
			var/datum/ecology_species/S = species_by_name[k]
			var/z_score = zone_suitability_score(Z, S, temp_c)
			var/datum/eco_zone_state/best_n = null
			var/best_score = -1
			for (var/datum/eco_zone_state/NZ in neighbors)
				var/n_cap = NZ.capacity[k] || 0
				if (NZ.total_for(k) >= n_cap)
					continue
				var/n_score = zone_suitability_score(NZ, S, temp_c)
				if (n_score > best_score && (surplus > 0 || n_score > z_score))
					best_score = n_score
					best_n = NZ
			if (best_n)
				var/headroom = max(0, (best_n.capacity[k] || 0) - best_n.total_for(k))
				var/want_move = surplus > 0 ? min(surplus, max(1, round(n_off * ECO_MIGRATION_SHARE, 1))) : max(1, round(n_off * ECO_MIGRATION_SHARE, 1))
				var/move_n = min(want_move, n_off, headroom)
				if (move_n > 0)
					var/moved = -adjust_offworld(Z, k, -move_n)
					if (moved > 0)
						adjust_offworld(best_n, k, moved)
						total_offworld_migrations += moved

	// Step C: Predator-prey dynamics, logistic regrowth, and attrition.
	var/prey_biomass = 0
	var/pred_biomass = 0
	for (var/k in Z.eligible_species)
		var/datum/ecology_species/S = species_by_name[k]
		var/tot = Z.total_for(k)
		if (S && S.trophic_role == ECO_TROPHIC_PREDATOR)
			pred_biomass += tot
		else
			prey_biomass += tot

	for (var/k in Z.eligible_species)
		var/datum/ecology_species/S = species_by_name[k]
		if (!S)
			continue
		var/base_cap = Z.capacity[k] || 0
		var/k_eff = k_eff_map[k]
		var/n_off = Z.offworld[k] || 0
		var/n_loaded = Z.loaded[k] || 0
		var/off_cap = max(0, k_eff - n_loaded)
		var/delta = 0

		if (S.trophic_role != ECO_TROPHIC_PREDATOR)
			if (k_eff <= 0)
				delta = -max(0.1, n_off * 0.15) * minutes
			else if (n_off < off_cap)
				var/r_birth = 0.12 * (1 - hunt_pressure) * (1 - min(0.8, player_pressure))
				var/eff_n = max(0.5, n_off)
				delta = r_birth * eff_n * (1 - (n_off / max(1, off_cap))) * minutes
			else if (n_off > off_cap)
				delta = -0.10 * (n_off - off_cap) * minutes
			if (pred_biomass > 0 && n_off > 0 && prey_biomass > 0)
				delta -= 0.08 * pred_biomass * S.predation_vulnerability * (n_off / (prey_biomass + 4)) * minutes
		else
			if (k_eff <= 0)
				delta = -max(0.1, n_off * 0.15) * minutes
			else if (prey_biomass >= max(2, pred_biomass * 2) && n_off < off_cap)
				var/r_pred = 0.08 * (1 - hunt_pressure) * (1 - min(0.8, player_pressure))
				var/eff_p = max(0.4, n_off)
				delta = r_pred * eff_p * (1 - (n_off / max(1, off_cap))) * minutes
			else if (prey_biomass < pred_biomass && n_off > 0)
				var/scarcity = (pred_biomass - prey_biomass) / max(1, pred_biomass)
				delta = -0.15 * max(0.5, n_off) * scarcity * minutes
			else if (n_off > off_cap)
				delta = -0.08 * (n_off - off_cap) * minutes

		var/acc = (Z.frac[k] || 0) + delta
		if (acc >= 1)
			var/births = round(acc)
			var/ceiling = (k in species_ceilings) ? species_ceilings[k] : base_cap
			var/global_now = global_species_total[k] || 0
			var/allowed = min(births, max(0, off_cap - n_off), max(0, ceiling - global_now))
			if (allowed > 0)
				adjust_offworld(Z, k, allowed)
				total_offworld_births += allowed
			acc -= births
		else if (acc <= -1)
			var/deaths = round(-acc)
			var/actual_loss = -adjust_offworld(Z, k, -deaths)
			if (actual_loss > 0)
				total_offworld_deaths += actual_loss
			acc += deaths
		Z.frac[k] = clamp(acc, -0.99, 0.99)
	return TRUE

/// Returns a short human-readable summary of off-world simulation state.
/datum/eco_population_sim/proc/status_summary()
	var/off_sum = 0
	var/loaded_sum = 0
	for (var/k in zone_keys)
		var/datum/eco_zone_state/Z = zones[k]
		if (!Z)
			continue
		for (var/sk in Z.offworld)
			off_sum += Z.offworld[sk] || 0
		for (var/sk in Z.loaded)
			loaded_sum += Z.loaded[sk] || 0
	return "[zone_keys.len] zones, [off_sum] off-world / [loaded_sum] loaded (+[total_offworld_births] -[total_offworld_deaths] ~[total_offworld_migrations] migrated)"
