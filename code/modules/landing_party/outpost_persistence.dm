// ============================================================
// Sol Zero Outpost & Room-Air Persistence
// ------------------------------------------------------------
// Deterministic pure-scalar JSON save/load for Sol Zero expeditions:
// printed rooms (floors, walls, windows, broken frames, hatches, roofs),
// air units, Looms, Kettle landers (tanks, hull panels, solar leaves,
// upkeep, cabin air, crew/squad ownership), Colony Beacons, printed
// outpost fixtures, Sol counter & milestones (single and multi-crew),
// and sealed room atmosphere under BOTH env_sim and compartments.
//
// Zero eager global lists, zero datum references or world.time stamps
// in JSON, zero direct ChangeTurf calls (reuses printed_turf_set/clear
// and Kettle deploy/spend), and strictly storey-aware tile lookups.
// ============================================================

#define SOL_ZERO_OUTPOST_SCHEMA 1
#define SOL_ZERO_OUTPOST_SAVE_DIR "data/landing_party"
#define SOL_ZERO_KETTLE_RADIUS 2
#define SOL_ZERO_LEAF_OFFSET 3

/// Returns the default JSON file path for Sol Zero outpost slot.
/proc/sol_zero_default_save_path(slot = "default")
	var/safe = istext(slot) ? ckey(slot) : "default"
	if (!length(safe))
		safe = "default"
	return "[SOL_ZERO_OUTPOST_SAVE_DIR]/outpost_[safe].json"

/// Returns TRUE when (x, y, z) lies inside the current world bounds.
/proc/sol_zero_coords_valid(x, y, z)
	return isnum(x) && isnum(y) && isnum(z) && x >= 1 && x <= world.maxx && y >= 1 && y <= world.maxy && z >= 1 && z <= world.maxz

/// Captures a pure-scalar list representing an associative string->value map.
/proc/sol_zero_copy_scalar_map(list/src_map)
	var/list/out = list()
	if (!islist(src_map))
		return out
	for (var/k in src_map)
		if (!istext(k))
			continue
		var/v = src_map[k]
		if (isnum(v) || istext(v))
			out[k] = v
	return out

/// Captures a pure-scalar list representing a Kettle lander's full state.
/proc/sol_zero_capture_kettle(obj/structure/landed_lander/kettle/K)
	if (!istype(K) || QDELETED(K) || !isturf(K.loc))
		return null
	K.cabin()
	K.store_cabin()
	var/list/systems = list()
	for (var/id in K.systems_on)
		if (istext(id))
			systems += id
	var/list/tanks = list()
	for (var/dy in list(-SOL_ZERO_KETTLE_RADIUS, SOL_ZERO_KETTLE_RADIUS))
		for (var/dx in list(-SOL_ZERO_KETTLE_RADIUS, SOL_ZERO_KETTLE_RADIUS))
			var/obj/structure/bulk_tank/T = K.part_at(dx, dy, /obj/structure/bulk_tank)
			if (T && !QDELETED(T))
				tanks += list(list(
					"dx" = dx,
					"dy" = dy,
					"holds" = T.holds,
					"level" = T.level(),
					"condition" = T.condition
				))
	var/list/panels = list()
	var/list/ring = K.hull_ring()
	for (var/turf/PT in ring)
		if (!PT)
			continue
		var/obj/structure/lander_hull/P = K.panel_on(PT)
		panels += list(list(
			"dx" = PT.x - K.x,
			"dy" = PT.y - K.y,
			"condition" = P ? P.condition : 0
		))
	var/list/leaves = list()
	for (var/dx in list(-SOL_ZERO_LEAF_OFFSET, SOL_ZERO_LEAF_OFFSET))
		var/obj/structure/lander_leaf/L = K.part_at(dx, 0, /obj/structure/lander_leaf)
		if (L && !QDELETED(L))
			leaves += dx
	return list(
		"x" = K.x,
		"y" = K.y,
		"z" = K.z,
		"lander_id" = K.lander_id,
		"crew_id" = K.crew_id,
		"crew_name" = K.crew_name,
		"leg_condition" = K.leg_condition,
		"bell_condition" = K.bell_condition,
		"power_seconds" = K.power_seconds,
		"oxygen_reserve" = K.oxygen_reserve,
		"scrubber_reserve" = K.scrubber_reserve,
		"ascent_ready" = K.ascent_ready,
		"cell_emergency" = K.cell_emergency ? 1 : 0,
		"systems_on" = systems,
		"cabin" = list(
			"oxygen" = K.cabin_oxygen,
			"co2" = K.cabin_co2,
			"inert" = K.cabin_inert,
			"temperature" = K.cabin_temperature
		),
		"tanks" = tanks,
		"panels" = panels,
		"leaves" = leaves
	)

/// Captures Sol Zero map-level mission state (Sol clock, milestones, multi-crew tables, lives).
/proc/sol_zero_capture_map_state()
	var/obj/map_metadata/nomads/barren/landing_party/LP = map
	if (!istype(LP))
		return null
	var/list/squad_ms = list()
	if (islist(LP.squad_milestones))
		for (var/sid in LP.squad_milestones)
			if (istext(sid) && islist(LP.squad_milestones[sid]))
				squad_ms[sid] = sol_zero_copy_scalar_map(LP.squad_milestones[sid])
	var/list/squad_turfs = list()
	if (islist(LP.squad_landing_turfs))
		for (var/sid in LP.squad_landing_turfs)
			var/turf/ST = LP.squad_landing_turfs[sid]
			if (istext(sid) && isturf(ST))
				squad_turfs[sid] = list("x" = ST.x, "y" = ST.y, "z" = ST.z)
	return list(
		"sol" = LP.sol,
		"last_tod" = LP.last_tod,
		"landed_once" = LP.landed_once ? 1 : 0,
		"game_over" = LP.game_over ? 1 : 0,
		"max_landers" = LP.max_landers,
		"winner_squad" = LP.winner_squad,
		"landing_turf" = isturf(LP.landing_turf) ? list("x" = LP.landing_turf.x, "y" = LP.landing_turf.y, "z" = LP.landing_turf.z) : null,
		"milestones" = sol_zero_copy_scalar_map(LP.milestones),
		"squad_milestones" = squad_ms,
		"squad_landed_once" = sol_zero_copy_scalar_map(LP.squad_landed_once),
		"squad_landing_turfs" = squad_turfs,
		"crew_squads" = sol_zero_copy_scalar_map(LP.crew_squads),
		"lives" = sol_zero_copy_scalar_map(LP.lives),
		"spawned_once" = sol_zero_copy_scalar_map(LP.spawned_once)
	)

/// Returns the deterministic room identity key for deduplicating saved room air at (T, storey).
/proc/sol_zero_room_key_at(turf/T, storey = 0)
	if (!isturf(T))
		return null
	if (core_hooks().env_sim_enabled(T.z))
		var/datum/env_zone/Z = env_zone_at(T, storey, TRUE)
		return (Z && !QDELETED(Z)) ? "\ref[Z]" : null
	if (compartments_enabled())
		var/datum/compartment/R = compartment_at(T, storey)
		return (R && !R.gone) ? "\ref[R]" : null
	return null

/// Captures a deterministic, pure-scalar snapshot of all Sol Zero outposts on z_level.
/proc/sol_zero_capture_outpost(z_level = 1)
	var/z = clamp(round(isnum(z_level) ? z_level : 1), 1, world.maxz)
	if (core_hooks().env_sim_enabled(z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++
	else if (compartments_enabled())
		compartment_flush()

	var/list/floors = list()
	var/list/walls = list()
	var/list/windows = list()
	var/list/window_frames = list()
	var/list/hatches = list()
	var/list/roofs = list()
	var/list/air_units = list()
	var/list/looms = list()
	var/list/beacons = list()
	var/list/fixtures = list()
	var/list/rooms = list()
	var/list/seen_rooms = list()

	for (var/y in 1 to world.maxy)
		for (var/x in 1 to world.maxx)
			var/turf/T = locate(x, y, z)
			if (!T)
				continue
			var/is_printed_floor = istype(T, /turf/floor/printed)
			var/is_printed_wall = istype(T, /turf/wall/printed)
			if (is_printed_floor)
				var/turf/floor/printed/F = T
				floors += list(list(
					"x" = x,
					"y" = y,
					"ground_type" = "[F.ground_type]",
					"barren" = F.barren ? 1 : 0,
					"sill" = F.sill ? 1 : 0
				))
				if (!F.sill)
					var/rkey = sol_zero_room_key_at(T, 0)
					if (rkey && !seen_rooms[rkey])
						seen_rooms[rkey] = TRUE
						var/list/air_data = sol_zero_room_air_save(T, 0)
						if (islist(air_data))
							rooms += list(list("x" = x, "y" = y, "air" = air_data))
			else if (is_printed_wall)
				var/turf/wall/printed/W = T
				walls += list(list(
					"x" = x,
					"y" = y,
					"ground_type" = "[W.ground_type]",
					"barren" = W.barren ? 1 : 0,
					"sill" = W.sill ? 1 : 0
				))

			var/obj/roof/printed/R = locate(/obj/roof/printed) in T // any storey: roofs cover the whole tile
			if (R && !QDELETED(R))
				roofs += list(list(
					"x" = x,
					"y" = y,
					"auto_sill" = R.auto_sill ? 1 : 0
				))

			for (var/obj/O in storey_contents_at(T, 0))
				if (QDELETED(O))
					continue
				if (istype(O, /obj/structure/window/printed))
					var/obj/structure/window/printed/WP = O
					windows += list(list("x" = x, "y" = y, "dir" = WP.dir, "health" = WP.health))
				else if (istype(O, /obj/structure/window_frame/printed))
					var/obj/structure/window_frame/printed/WF = O
					window_frames += list(list("x" = x, "y" = y, "dir" = WF.dir, "health" = WF.health))
				else if (istype(O, /obj/structure/simple_door/habitat_hatch/printed))
					var/obj/structure/simple_door/habitat_hatch/printed/HD = O
					hatches += list(list(
						"x" = x,
						"y" = y,
						"dir" = HD.dir,
						"open" = !HD.density ? 1 : 0,
						"locked" = HD.locked ? 1 : 0,
						"health" = HD.health
					))
				else if (istype(O, /obj/structure/life_support/air_unit))
					var/obj/structure/life_support/air_unit/AU = O
					air_units += list(list(
						"x" = x,
						"y" = y,
						"dir" = AU.dir,
						"bottle" = AU.bottle,
						"battery" = AU.battery,
						"told" = AU.told
					))
				else if (istype(O, /obj/structure/print_loom))
					var/obj/structure/print_loom/PL = O
					looms += list(PL.to_outpost_list())
				else if (istype(O, /obj/structure/colony_beacon))
					var/obj/structure/colony_beacon/CB = O
					beacons += list(list(
						"x" = x,
						"y" = y,
						"dir" = CB.dir,
						"active" = CB.active ? 1 : 0,
						"crew_id" = CB.crew_id
					))
				else if (is_printed_floor || is_printed_wall)
					if (istype(O, /obj/structure/airlock_panel))
						var/obj/structure/airlock_panel/AP = O
						fixtures += list(list("kind" = "airlock_panel", "x" = x, "y" = y, "dir" = AP.dir, "airlock_id" = AP.airlock_id))
					else if (istype(O, /obj/structure/air_alarm))
						var/obj/structure/air_alarm/AA = O
						fixtures += list(list("kind" = "air_alarm", "x" = x, "y" = y, "dir" = AA.dir))
					else if (is_printed_floor && istype(O, /obj/structure/bed/lander_bunk))
						fixtures += list(list("kind" = "bunk", "x" = x, "y" = y, "dir" = O.dir))
					else if (is_printed_floor && istype(O, /obj/structure/closet/crate))
						fixtures += list(list("kind" = "crate", "x" = x, "y" = y, "dir" = O.dir, "name" = O.name))
					else if (is_printed_floor && istype(O, /obj/structure/table))
						fixtures += list(list("kind" = "table", "x" = x, "y" = y, "dir" = O.dir))
					else if (is_printed_floor && istype(O, /obj/structure/hydroponics_frame))
						fixtures += list(list("kind" = "hydroponics_frame", "x" = x, "y" = y, "dir" = O.dir))
					else if (is_printed_floor && istype(O, /obj/structure/hydroponics_tray))
						var/obj/structure/hydroponics_tray/HT = O
						fixtures += list(list(
							"kind" = "hydroponics_tray",
							"x" = x,
							"y" = y,
							"dir" = HT.dir,
							"crop" = HT.crop,
							"stage" = HT.stage,
							"water_units" = HT.water_units,
							"nutrient_units" = HT.nutrient_units,
							"cycle_progress" = HT.cycle_progress,
							"dry_time" = HT.dry_time
						))

	// Sort Kettles deterministically by (y, x) so repeated captures produce identical JSON.
	var/list/sorted_kettles = list()
	for (var/obj/structure/landed_lander/kettle/K in landed_landers)
		if (QDELETED(K) || K.z != z || !isturf(K.loc))
			continue
		var/inserted = FALSE
		for (var/i in 1 to sorted_kettles.len)
			var/obj/structure/landed_lander/kettle/other = sorted_kettles[i]
			if (K.y < other.y || (K.y == other.y && K.x < other.x))
				sorted_kettles.Insert(i, K)
				inserted = TRUE
				break
		if (!inserted)
			sorted_kettles += K
	var/list/kettles = list()
	for (var/obj/structure/landed_lander/kettle/K in sorted_kettles)
		var/list/kd = sol_zero_capture_kettle(K)
		if (islist(kd))
			kettles += list(kd)

	return list(
		"schema" = SOL_ZERO_OUTPOST_SCHEMA,
		"z" = z,
		"map_state" = sol_zero_capture_map_state(),
		"kettles" = kettles,
		"floors" = floors,
		"walls" = walls,
		"windows" = windows,
		"window_frames" = window_frames,
		"hatches" = hatches,
		"roofs" = roofs,
		"air_units" = air_units,
		"looms" = looms,
		"beacons" = beacons,
		"fixtures" = fixtures,
		"rooms" = rooms
	)

/// Removes all live Sol Zero outposts, Looms, printed rooms and Kettle landers on z_level.
/proc/sol_zero_wipe_outpost(z_level = 1)
	var/z = clamp(round(isnum(z_level) ? z_level : 1), 1, world.maxz)
	for (var/obj/structure/landed_lander/kettle/K in landed_landers.Copy())
		if (!QDELETED(K) && K.z == z)
			K.spend()
	for (var/y in 1 to world.maxy)
		for (var/x in 1 to world.maxx)
			var/turf/T = locate(x, y, z)
			if (!T)
				continue
			var/is_printed = istype(T, /turf/floor/printed) || istype(T, /turf/wall/printed)
			for (var/obj/roof/printed/R in T) // any storey: roofs cover the whole tile
				qdel(R)
			for (var/obj/O in storey_contents_at(T, 0))
				if (QDELETED(O))
					continue
				if (istype(O, /obj/structure/window/printed) || istype(O, /obj/structure/window_frame/printed) || istype(O, /obj/structure/simple_door/habitat_hatch/printed) || istype(O, /obj/structure/life_support/air_unit) || istype(O, /obj/structure/print_loom) || istype(O, /obj/structure/colony_beacon))
					qdel(O)
				else if (is_printed && (istype(O, /obj/structure/airlock_panel) || istype(O, /obj/structure/air_alarm) || istype(O, /obj/structure/bed/lander_bunk) || istype(O, /obj/structure/closet/crate) || istype(O, /obj/structure/table) || istype(O, /obj/structure/hydroponics_frame) || istype(O, /obj/structure/hydroponics_tray)))
					qdel(O)
			if (istype(T, /turf/wall/printed))
				var/turf/wall/printed/W = T
				W.sill = TRUE
				printed_turf_clear(W)
			else if (istype(T, /turf/floor/printed))
				printed_turf_clear(T)
	if (compartments_enabled())
		compartment_flush()
	if (core_hooks().env_sim_enabled(z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++
	var/obj/map_metadata/nomads/barren/landing_party/LP = map
	if (istype(LP))
		SET_WEAK_ON(LP, lander, null)
		LP.landed_once = FALSE
		LP.landing_turf = null
		LP.sol = 1
		LP.last_tod = "Morning"
		LP.milestones = list()
		LP.game_over = FALSE
		LP.winner_squad = null
		LP.squad_landers = list()
		LP.squad_landing_turfs = list()
		LP.squad_landed_once = list()
		LP.squad_milestones = list()
		LP.crew_squads = list()
		LP.lives = list()
		LP.spawned_once = list()
	return TRUE

/// Restores one saved Kettle lander record on z_level and returns it, or null on invalid coordinates.
/proc/sol_zero_restore_kettle(list/kd, z_level)
	if (!islist(kd) || !sol_zero_coords_valid(kd["x"], kd["y"], z_level))
		return null
	var/turf/center = locate(round(kd["x"]), round(kd["y"]), z_level)
	if (!center)
		return null
	var/obj/structure/landed_lander/kettle/K = new(center)
	K.lander_id = istext(kd["lander_id"]) ? kd["lander_id"] : null
	K.crew_id = istext(kd["crew_id"]) ? kd["crew_id"] : null
	K.crew_name = istext(kd["crew_name"]) ? kd["crew_name"] : null
	K.ascent_ready = kd["ascent_ready"] ? 1 : 0
	K.deploy()
	if (isnum(kd["leg_condition"]))
		K.leg_condition = clamp(kd["leg_condition"], 0, 100)
	if (isnum(kd["bell_condition"]))
		K.bell_condition = clamp(kd["bell_condition"], 0, 100)
	if (isnum(kd["power_seconds"]))
		K.power_seconds = max(0, kd["power_seconds"])
	if (isnum(kd["oxygen_reserve"]))
		K.oxygen_reserve = max(0, kd["oxygen_reserve"])
	if (isnum(kd["scrubber_reserve"]))
		K.scrubber_reserve = max(0, kd["scrubber_reserve"])
	K.cell_emergency = kd["cell_emergency"] ? TRUE : FALSE
	if (islist(kd["systems_on"]))
		var/list/valid_sys = kettle_systems()
		K.systems_on = list()
		for (var/id in kd["systems_on"])
			if (istext(id) && (id in valid_sys))
				K.systems_on |= id
	if (islist(kd["tanks"]))
		for (var/list/td in kd["tanks"])
			if (!islist(td) || !isnum(td["dx"]) || !isnum(td["dy"]))
				continue
			var/obj/structure/bulk_tank/T = K.part_at(round(td["dx"]), round(td["dy"]), /obj/structure/bulk_tank)
			if (!T || QDELETED(T))
				continue
			if (T.level() > 0)
				T.draw(T.level())
			if (istext(td["holds"]) && T.holds != td["holds"])
				T.label(td["holds"])
			else if (isnull(td["holds"]))
				T.label(null)
			if (istext(td["holds"]) && isnum(td["level"]) && td["level"] > 0)
				T.fill(td["holds"], td["level"])
			if (isnum(td["condition"]))
				T.condition = clamp(td["condition"], 0, 100)
			T.update_icon()
	if (islist(kd["panels"]))
		for (var/list/pd in kd["panels"])
			if (!islist(pd) || !isnum(pd["dx"]) || !isnum(pd["dy"]))
				continue
			var/turf/PT = locate(K.x + round(pd["dx"]), K.y + round(pd["dy"]), z_level)
			var/obj/structure/lander_hull/P = PT ? K.panel_on(PT) : null
			if (P && !QDELETED(P) && isnum(pd["condition"]))
				P.condition = clamp(pd["condition"], 0, 100)
				P.update_icon()
	var/list/old_leaves = K.leaves()
	if (islist(old_leaves))
		for (var/obj/L in old_leaves.Copy())
			qdel(L)
	if (islist(kd["leaves"]))
		for (var/dx in kd["leaves"])
			if (dx != -SOL_ZERO_LEAF_OFFSET && dx != SOL_ZERO_LEAF_OFFSET)
				continue
			var/turf/LT = locate(K.x + dx, K.y, z_level)
			if (LT)
				var/obj/structure/lander_leaf/L = new(LT)
				L.dir = dx > 0 ? EAST : WEST
	if (islist(kd["cabin"]))
		var/list/cab = kd["cabin"]
		if (isnum(cab["oxygen"]))
			K.cabin_oxygen = max(0, cab["oxygen"])
		if (isnum(cab["co2"]))
			K.cabin_co2 = max(0, cab["co2"])
		if (isnum(cab["inert"]))
			K.cabin_inert = max(0, cab["inert"])
		if (isnum(cab["temperature"]))
			K.cabin_temperature = cab["temperature"]
		var/vol = K.deck_volume()
		K.air = new /datum/habitat_ledger(vol)
		K.air.from_list(list("volume" = vol, "oxygen" = K.cabin_oxygen, "co2" = K.cabin_co2, "inert" = K.cabin_inert, "temperature" = K.cabin_temperature))
		K.air.settled_at = world.time
	K.ascent_ready = K.tank_level("methalox") >= 150 ? 1 : (kd["ascent_ready"] ? 1 : 0)
	K.invalidate_parts()
	K.update_lights()
	return K

/// Restores saved Sol Zero map state (Sol clock, milestones, multi-crew state, lives) and links restored Kettles.
/proc/sol_zero_restore_map_state(list/ms, list/restored_kettles, z_level)
	var/obj/map_metadata/nomads/barren/landing_party/LP = map
	if (!istype(LP))
		return
	if (islist(ms))
		if (isnum(ms["sol"]))
			LP.sol = max(1, round(ms["sol"]))
		if (istext(ms["last_tod"]))
			LP.last_tod = ms["last_tod"]
		LP.landed_once = ms["landed_once"] ? TRUE : FALSE
		LP.game_over = ms["game_over"] ? TRUE : FALSE
		if (isnum(ms["max_landers"]))
			LP.max_landers = clamp(round(ms["max_landers"]), 1, SOL_ZERO_MAX_LANDERS)
		LP.winner_squad = istext(ms["winner_squad"]) ? ms["winner_squad"] : null
		var/list/lt = ms["landing_turf"]
		if (islist(lt) && sol_zero_coords_valid(lt["x"], lt["y"], z_level))
			LP.landing_turf = locate(round(lt["x"]), round(lt["y"]), z_level)
		LP.milestones = sol_zero_copy_scalar_map(ms["milestones"])
		LP.squad_milestones = list()
		if (islist(ms["squad_milestones"]))
			for (var/sid in ms["squad_milestones"])
				if (istext(sid) && islist(ms["squad_milestones"][sid]))
					LP.squad_milestones[sid] = sol_zero_copy_scalar_map(ms["squad_milestones"][sid])
		LP.squad_landed_once = sol_zero_copy_scalar_map(ms["squad_landed_once"])
		LP.squad_landing_turfs = list()
		if (islist(ms["squad_landing_turfs"]))
			for (var/sid in ms["squad_landing_turfs"])
				var/list/st = ms["squad_landing_turfs"][sid]
				if (istext(sid) && islist(st) && sol_zero_coords_valid(st["x"], st["y"], z_level))
					LP.squad_landing_turfs[sid] = locate(round(st["x"]), round(st["y"]), z_level)
		LP.crew_squads = sol_zero_copy_scalar_map(ms["crew_squads"])
		LP.lives = sol_zero_copy_scalar_map(ms["lives"])
		LP.spawned_once = sol_zero_copy_scalar_map(ms["spawned_once"])
	if (islist(restored_kettles) && restored_kettles.len)
		var/obj/structure/landed_lander/kettle/first_k = restored_kettles[1]
		SET_WEAK_ON(LP, lander, first_k)
		if (!isturf(LP.landing_turf))
			LP.landing_turf = get_turf(first_k)
		LP.landed_once = TRUE
		for (var/obj/structure/landed_lander/kettle/K in restored_kettles)
			var/sid = istext(K.crew_id) ? K.crew_id : "alpha"
			LP.squad_landers[sid] = K
			if (!isturf(LP.squad_landing_turfs[sid]))
				LP.squad_landing_turfs[sid] = get_turf(K)
			LP.squad_landed_once[sid] = TRUE

/// Restores a complete Sol Zero outpost snapshot produced by sol_zero_capture_outpost(). Returns TRUE on success.
/proc/sol_zero_restore_outpost(list/data, z_override = null, wipe_first = TRUE)
	if (!islist(data) || data["schema"] != SOL_ZERO_OUTPOST_SCHEMA)
		return FALSE
	var/z = isnum(z_override) ? clamp(round(z_override), 1, world.maxz) : clamp(round(isnum(data["z"]) ? data["z"] : 1), 1, world.maxz)
	if (wipe_first)
		sol_zero_wipe_outpost(z)

	// 1. Kettles first so deck turfs & corner tanks stand in place.
	var/list/restored_kettles = list()
	if (islist(data["kettles"]))
		for (var/list/kd in data["kettles"])
			var/obj/structure/landed_lander/kettle/K = sol_zero_restore_kettle(kd, z)
			if (K)
				restored_kettles += K

	// 2. Printed floors then printed walls (reusing printed_turf_set so zero extra ChangeTurf sites exist).
	if (islist(data["floors"]))
		for (var/list/fd in data["floors"])
			if (!islist(fd) || !sol_zero_coords_valid(fd["x"], fd["y"], z))
				continue
			var/turf/T = locate(round(fd["x"]), round(fd["y"]), z)
			var/turf/floor/printed/F = printed_turf_set(T, /turf/floor/printed, fd["sill"] ? TRUE : FALSE)
			if (istype(F))
				var/gt = istext(fd["ground_type"]) ? text2path(fd["ground_type"]) : null
				if (ispath(gt, /turf))
					F.ground_type = gt
				F.barren = isnull(fd["barren"]) ? TRUE : (fd["barren"] ? TRUE : FALSE)
	if (islist(data["walls"]))
		for (var/list/wd in data["walls"])
			if (!islist(wd) || !sol_zero_coords_valid(wd["x"], wd["y"], z))
				continue
			var/turf/T = locate(round(wd["x"]), round(wd["y"]), z)
			var/turf/wall/printed/W = printed_turf_set(T, /turf/wall/printed, FALSE)
			if (istype(W))
				var/gt = istext(wd["ground_type"]) ? text2path(wd["ground_type"]) : null
				if (ispath(gt, /turf))
					W.ground_type = gt
				W.barren = isnull(wd["barren"]) ? TRUE : (wd["barren"] ? TRUE : FALSE)
				W.sill = isnull(wd["sill"]) ? TRUE : (wd["sill"] ? TRUE : FALSE)

	// 3. Windows, broken window frames, hatches and roofs.
	if (islist(data["windows"]))
		for (var/list/win in data["windows"])
			if (!islist(win) || !sol_zero_coords_valid(win["x"], win["y"], z))
				continue
			var/turf/T = locate(round(win["x"]), round(win["y"]), z)
			var/obj/structure/window/printed/WP = new(T)
			if (isnum(win["dir"]))
				WP.set_dir(round(win["dir"]))
			if (isnum(win["health"]))
				WP.health = clamp(win["health"], 1, WP.maxhealth)
			WP.update_icon()
	if (islist(data["window_frames"]))
		for (var/list/wf in data["window_frames"])
			if (!islist(wf) || !sol_zero_coords_valid(wf["x"], wf["y"], z))
				continue
			var/turf/T = locate(round(wf["x"]), round(wf["y"]), z)
			var/obj/structure/window_frame/printed/WF = new(T)
			if (isnum(wf["dir"]))
				WF.set_dir(round(wf["dir"]))
			if (isnum(wf["health"]))
				WF.health = max(1, wf["health"])
			WF.update_icon()
	if (islist(data["hatches"]))
		for (var/list/hd in data["hatches"])
			if (!islist(hd) || !sol_zero_coords_valid(hd["x"], hd["y"], z))
				continue
			var/turf/T = locate(round(hd["x"]), round(hd["y"]), z)
			var/obj/structure/simple_door/habitat_hatch/printed/HD = new(T)
			if (isnum(hd["dir"]))
				HD.set_dir(round(hd["dir"]))
			if (isnum(hd["health"]))
				HD.health = clamp(hd["health"], 1, HD.initial_health)
			HD.locked = hd["locked"] ? TRUE : FALSE
			if (hd["open"])
				HD.density = FALSE
				HD.opacity = FALSE
				HD.state = 1
				HD.icon_state = "hatchopen"
				compartment_barrier_changed(T, 0)
	if (islist(data["roofs"]))
		for (var/list/rd in data["roofs"])
			if (!islist(rd) || !sol_zero_coords_valid(rd["x"], rd["y"], z))
				continue
			var/turf/T = locate(round(rd["x"]), round(rd["y"]), z)
			if (!(locate(/obj/roof/printed) in T)) // any storey: roofs cover the whole tile
				var/obj/roof/printed/R = new(T)
				R.auto_sill = rd["auto_sill"] ? TRUE : FALSE

	// Flush room/zone topology before restoring air units, fixtures and gas.
	if (compartments_enabled())
		compartment_flush()
	if (core_hooks().env_sim_enabled(z))
		var/datum/subsystem/env_atmos/SSa = env_atmos_ss()
		var/guard = 0
		while (length(SSa.dirty_cells) && guard < 16)
			SSa.step_once(1)
			guard++

	// 4. Looms, Colony Beacons and printed outpost fixtures.
	if (islist(data["looms"]))
		for (var/list/ld in data["looms"])
			if (!islist(ld) || !sol_zero_coords_valid(ld["x"], ld["y"], z))
				continue
			var/turf/T = locate(round(ld["x"]), round(ld["y"]), z)
			var/obj/structure/print_loom/PL = new(T)
			PL.from_outpost_list(ld)
	if (islist(data["beacons"]))
		for (var/list/bd in data["beacons"])
			if (!islist(bd) || !sol_zero_coords_valid(bd["x"], bd["y"], z))
				continue
			var/turf/T = locate(round(bd["x"]), round(bd["y"]), z)
			var/obj/structure/colony_beacon/CB = new(T)
			if (isnum(bd["dir"]))
				CB.set_dir(round(bd["dir"]))
			CB.restore_state(bd["active"], bd["crew_id"])
	if (islist(data["fixtures"]))
		for (var/list/fx in data["fixtures"])
			if (!islist(fx) || !istext(fx["kind"]) || !sol_zero_coords_valid(fx["x"], fx["y"], z))
				continue
			var/turf/T = locate(round(fx["x"]), round(fx["y"]), z)
			var/obj/structure/S = null
			switch (fx["kind"])
				if ("airlock_panel")
					var/obj/structure/airlock_panel/AP = new(T)
					if (istext(fx["airlock_id"]))
						AP.airlock_id = fx["airlock_id"]
					AP.auto_pair()
					S = AP
				if ("air_alarm")
					S = new /obj/structure/air_alarm(T)
				if ("bunk")
					S = new /obj/structure/bed/lander_bunk(T)
				if ("crate")
					S = new /obj/structure/closet/crate(T)
					if (istext(fx["name"]))
						S.name = fx["name"]
				if ("table")
					S = new /obj/structure/table(T)
				if ("hydroponics_frame")
					S = new /obj/structure/hydroponics_frame(T)
				if ("hydroponics_tray")
					var/obj/structure/hydroponics_tray/HT = new(T)
					if (istext(fx["crop"]) && (fx["crop"] in HT.crops()))
						HT.crop = fx["crop"]
					if (isnum(fx["stage"]))
						HT.stage = clamp(round(fx["stage"]), 0, 8)
					if (isnum(fx["water_units"]))
						HT.water_units = clamp(fx["water_units"], 0, 60)
					if (isnum(fx["nutrient_units"]))
						HT.nutrient_units = clamp(fx["nutrient_units"], 0, max(0, 60 - HT.water_units))
					if (isnum(fx["cycle_progress"]))
						HT.cycle_progress = max(0, fx["cycle_progress"])
					if (isnum(fx["dry_time"]))
						HT.dry_time = max(0, fx["dry_time"])
					HT.update_icon()
					S = HT
			if (S)
				S.anchored = TRUE
				if (isnum(fx["dir"]))
					S.set_dir(round(fx["dir"]))

	// 5. Sealed room atmosphere (supports both env_sim zones and compartment ledgers).
	if (islist(data["rooms"]))
		for (var/list/rm in data["rooms"])
			if (!islist(rm) || !islist(rm["air"]) || !sol_zero_coords_valid(rm["x"], rm["y"], z))
				continue
			var/turf/T = locate(round(rm["x"]), round(rm["y"]), z)
			if (T)
				sol_zero_room_air_load(T, rm["air"], 0)

	// 5b. Air units restored after room atmosphere so they attach to pressurized rooms without draining bottle/battery.
	if (islist(data["air_units"]))
		for (var/list/au in data["air_units"])
			if (!islist(au) || !sol_zero_coords_valid(au["x"], au["y"], z))
				continue
			var/turf/T = locate(round(au["x"]), round(au["y"]), z)
			var/obj/structure/life_support/air_unit/AU = new(T)
			if (isnum(au["dir"]))
				AU.set_dir(round(au["dir"]))
			if (isnum(au["bottle"]))
				AU.bottle = clamp(au["bottle"], 0, air_unit_bottle_cap())
			if (isnum(au["battery"]))
				AU.battery = clamp(au["battery"], 0, air_unit_battery_cap())
			if (istext(au["told"]))
				AU.told = au["told"]

	// 6. Map mission state (applied last so saved Sol/milestones/squads are never clobbered).
	sol_zero_restore_map_state(data["map_state"], restored_kettles, z)
	return TRUE

/// Saves the Sol Zero outpost on z_level as deterministic JSON to path (default slot when omitted).
/proc/sol_zero_save_outpost(path = null, z_level = 1)
	var/target = istext(path) && length(path) ? path : sol_zero_default_save_path()
	var/list/snap = sol_zero_capture_outpost(z_level)
	if (!islist(snap))
		return FALSE
	var/encoded = json_encode(snap)
	if (!istext(encoded) || !length(encoded))
		return FALSE
	var/tmp_path = "[target].tmp"
	if (fexists(tmp_path))
		fdel(tmp_path)
	text2file(encoded, tmp_path)
	if (!fexists(tmp_path))
		return FALSE
	if (fexists(target))
		fdel(target)
	if (!fcopy(tmp_path, target))
		fdel(tmp_path)
		return FALSE
	fdel(tmp_path)
	return TRUE

/// Loads a saved Sol Zero outpost JSON from path and restores it onto the map. Returns TRUE on success.
/proc/sol_zero_load_outpost(path = null, z_override = null, wipe_first = TRUE)
	var/target = istext(path) && length(path) ? path : sol_zero_default_save_path()
	if (!fexists(target))
		return FALSE
	var/raw = file2text(target)
	if (!istext(raw) || !length(raw))
		return FALSE
	var/list/decoded = null
	try
		decoded = json_decode(raw)
	catch
		return FALSE
	if (!islist(decoded))
		return FALSE
	return sol_zero_restore_outpost(decoded, z_override, wipe_first)

#undef SOL_ZERO_OUTPOST_SCHEMA
#undef SOL_ZERO_OUTPOST_SAVE_DIR
#undef SOL_ZERO_KETTLE_RADIUS
#undef SOL_ZERO_LEAF_OFFSET
