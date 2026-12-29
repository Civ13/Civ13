// World metadata is opt-in by exact map profile. Its graph never constructs
// atom references: leaders resolve only to entries loaded by the normal world.
/map_storage
	var/datum/durable_save_graph/durable_export
	var/datum/durable_save_graph/durable_import
	var/list/durable_state
	var/loading_z = 0

/proc/durable_environment_schema()
	return list("season" = "text", "game_hour" = "number", "time_of_day" = "text", "weather" = "number", "weather_intensity" = "number", "global_radiation" = "number", "global_pollution" = "number", "global_export_tax" = "number", "global_import_tax" = "number", "abandonment_season_changes" = "number", "round_progressing" = "flag", "allow_vote_restart" = "flag", "daynight_on" = "flag", "seasons_on" = "flag", "tod_ticks" = "number", "tod_gate" = "flag", "research_clock" = "number", "win_hash" = "nullable_scalar")

/proc/durable_weather_schema()
	return list("enabled" = "flag", "mod_weather_interval" = "number", "change_weather_interval" = "number", "minimum_mod_weather_delay" = "number", "minimum_change_weather_delay" = "number", "next_can_mod_weather" = "realtime_deadline", "next_can_change_weather" = "realtime_deadline")

/map_storage/proc/capture_durable_world()
	durable_export = null
	if(!map.uses_durable_metadata()) return null
	if(map.nomads_recovery_required) throw EXCEPTION("World effects failed; restart recovery from the retained completed generation before saving")
	var/transition = durable_world_transition(map.durable_nomads_transients_active())
	if(transition)
		throw EXCEPTION("World metadata is transitioning ([transition]); retry saving after it settles")
	if(!processes.time_of_day || !processes.weather)
		throw EXCEPTION("World metadata processes are unavailable")
	var/list/topology = zone_export_state
	if(!topology) throw EXCEPTION("Zone capture was not admitted")
	durable_export = new
#ifdef CORE_HAS_ENV_OCEAN
	if(SSenv_ocean && !QDELETED(SSenv_ocean) && length(SSenv_ocean.grids))
		var/list/ocean_snapshot = list()
		for(var/zkey in SSenv_ocean.grids)
			var/datum/env_ocean_grid/OG = SSenv_ocean.grids[zkey]
			if(istype(OG) && !QDELETED(OG))
				var/list/og_data = OG.to_list()
				if(islist(og_data))
					ocean_snapshot["[OG.z]"] = json_encode(og_data)
		if(length(ocean_snapshot))
			map.ocean_state = ocean_snapshot
#endif
#ifdef CORE_HAS_ENV_WEATHER
	if(SSenv_weather && !QDELETED(SSenv_weather) && length(SSenv_weather.grids))
		var/list/weather_snapshot = list()
		for(var/zkey in SSenv_weather.grids)
			var/datum/env_field_grid/WG = SSenv_weather.grids[zkey]
			if(istype(WG) && !QDELETED(WG))
				var/list/wg_data = WG.to_list()
				if(islist(wg_data))
					weather_snapshot["[WG.z]"] = json_encode(wg_data)
		if(length(weather_snapshot))
			map.weather_state = weather_snapshot
#endif
	var/list/fields = durable_metadata_snapshot_fields(map, durable_metadata_map_schema())
	var/list/encoded_fields = list()
	// Name the map field in a refusal, so a log says which list held the atom.
	for(var/key in fields)
		try
			encoded_fields[key] = durable_export.encode(fields[key])
		catch(var/exception/E)
			throw EXCEPTION("[E.name] (map field [key])")
	var/list/environment = list("season" = season, "game_hour" = game_hour, "time_of_day" = time_of_day, "weather" = weather, "weather_intensity" = weather_intensity, "global_radiation" = global_radiation, "global_pollution" = global_pollution, "global_export_tax" = global_export_tax, "global_import_tax" = global_import_tax, "abandonment_season_changes" = abandonment_season_changes, "round_progressing" = round_progressing, "allow_vote_restart" = config.allow_vote_restart, "daynight_on" = config.daynight_on, "seasons_on" = config.seasons_on, "tod_ticks" = processes.time_of_day.TOD_ticks, "tod_gate" = TOD_may_automatically_change, "research_clock" = map.research_time(), "win_hash" = map.win_condition ? map.win_condition.hash : null)
	durable_metadata_validate_fields(environment, durable_environment_schema())
	var/list/areas = list()
	var/list/symbols = list()
	for(var/faction in map.faction_symbol_icon)
		var/icon/I = map.faction_symbol_icon[faction]
		if(!I) continue
		if(!isicon(I) || I.Width() != 32 || I.Height() != 32)
			throw EXCEPTION("Unsupported active faction symbol")
		var/list/pixels = list()
		for(var/y = 1, y <= 32, y++)
			for(var/x = 1, x <= 32, x++) pixels += list(I.GetPixel(x, y))
		symbols[faction] = pixels
	var/datum/durable_timer_queue/Q = map.durable_timer_queue()
	var/list/result = list("schema" = 2, "map_fields_version" = 10, "topology" = topology, "map_type" = "[map.type]", "fields" = encoded_fields, "environment" = environment, "times" = durable_export.encode(times_of_day), "areas" = areas, "symbols" = symbols, "weather_process" = durable_metadata_snapshot_fields(processes.weather, durable_weather_schema()), "timers" = Q.snapshot(), "nodes" = null)
	if(map.durable_nomads_extension()) result["nomads_profile"] = capture_durable_nomads()
	return result

// Inspect encoded field roots without decoding references to atoms which have
// not been loaded yet. All graph edges and entry identities are checked first.
/map_storage/proc/validate_durable_world(list/state, generation)
	durable_import = null
	durable_state = null
	if(!map.uses_durable_metadata() || !islist(state))
		throw EXCEPTION("Unsupported durable world profile")
	var/datum/durable_save_graph/G = new
	var/list/keys = list("schema", "map_type", "fields", "environment", "times", "areas", "symbols", "weather_process", "timers", "nodes")
	if(state["schema"] == 2) keys += "topology"
	if("map_fields_version" in state) keys += "map_fields_version"
	if(map.durable_nomads_extension() || ("nomads_profile" in state)) keys += "nomads_profile"
	G.check_fields(state, keys)
	if(!(state["schema"] in list(1, 2)) || state["map_type"] != "[map.type]")
		throw EXCEPTION("Durable world profile differs")
	G.validate(state["nodes"], generation)
	validate_durable_nomads(state, G)
	var/list/fields = state["fields"]
	var/list/schema = durable_metadata_map_read_schema(state)
	if(!islist(fields) || fields.len != schema.len)
		throw EXCEPTION("Durable map field inventory differs")
	for(var/key in schema)
		if(!(key in fields)) throw EXCEPTION("Missing durable map field [key]")
		G.check_index(fields[key])
		var/list/node = G.nodes[fields[key]]
		var/kind = schema[key]
		if(kind in list("list", "alist"))
			if(node["kind"] != kind) throw EXCEPTION("Invalid durable collection field [key]")
		else
			if(node["kind"] != "value") throw EXCEPTION("Invalid durable scalar field [key]")
			var/list/value = list()
			value[key] = node["value"]
			durable_metadata_validate_fields(value, list("[key]" = kind))
	durable_metadata_validate_fields(state["environment"], durable_environment_schema())
	var/list/environment = state["environment"]
	if(!(environment["season"] in map.durable_nomads_seasons_allowed()) || !(environment["time_of_day"] in time_of_day2luminosity) || environment["tod_ticks"] < 0 || environment["research_clock"] < 0)
		throw EXCEPTION("Invalid durable environment phase")
	G.check_index(state["times"])
	var/list/times_node = G.nodes[state["times"]]
	if(times_node["kind"] != "list") throw EXCEPTION("Invalid durable time cycle")
	var/list/time_keys = times_node["keys"]
	if(!time_keys.len || time_keys.len > 16) throw EXCEPTION("Invalid durable time cycle size")
	for(var/id in time_keys)
		var/list/node = G.nodes[id]
		if(node["kind"] != "value" || !(node["value"] in time_of_day2luminosity)) throw EXCEPTION("Invalid durable time cycle phase")
	var/list/areas = state["areas"]
	if(!islist(areas)) throw EXCEPTION("Invalid durable area inventory")
	var/list/seen = list()
	for(var/list/row in areas)
		G.check_fields(row, list("x", "y", "z", "type", "fields"))
		for(var/axis in list("x", "y", "z"))
			if(!isnum(row[axis]) || row[axis] != round(row[axis]) || row[axis] < 1) throw EXCEPTION("Invalid durable area coordinate")
		var/area_key = save_validation_area_key(row["x"], row["y"], row["z"])
		if(!area_key || "[save_validation_area_type(row["x"], row["y"], row["z"])]" != row["type"] || seen[area_key]) throw EXCEPTION("Invalid or duplicate durable area")
		seen[area_key] = TRUE
		durable_metadata_validate_fields(row["fields"], durable_metadata_area_schema())
		if(validated_zone_state)
			var/list/zone = validated_zones[saved_zone_id(row["x"], row["y"], row["z"])]
			var/list/zone_fields = zone["fields"]
			var/list/area_fields = row["fields"]
			for(var/key in area_fields)
				if(area_fields[key] != zone_fields[key]) throw EXCEPTION("Durable area fields differ from topology")
	if(validated_roof_areas.len || validated_zone_state)
		// A base area can lose its last turf to saved roofs. Validate the
		// prospective inventory, including every uncovered base-map turf.
		if(validated_zone_state)
			// Every cell's key is "zone:<its grid id>": check each distinct id
			// once instead of building a key for all of a world's cells.
			var/list/checked = list()
			var/cells = world.maxx * world.maxy * save_validation_maxz()
			var/last
			for(var/i = 1, i <= cells, i++)
				if(!(i % 512)) TICK_CHECK
				if(validated_zone_grid[i] == last) continue
				last = validated_zone_grid[i]
				var/id = "[last]"
				if(checked[id]) continue
				checked[id] = TRUE
				if(!seen["zone:[id]"]) throw EXCEPTION("Missing prospective durable area")
				TICK_CHECK
		else
			for(var/z = 1, z <= save_validation_maxz(), z++)
				for(var/y = 1, y <= world.maxy, y++)
					for(var/x = 1, x <= world.maxx, x++)
						if(!seen[save_validation_area_key(x, y, z)]) throw EXCEPTION("Missing prospective durable area")
						TICK_CHECK
	else
		for(var/area/A in world)
			var/turf/T = locate(/turf) in A
			if(T && !seen["\ref[A]"]) throw EXCEPTION("Missing durable area")
		if(save_validation_maxz() > world.maxz && !seen[save_validation_area_key(1, 1, save_validation_maxz())])
			throw EXCEPTION("Missing prospective durable area")
	var/list/symbols = state["symbols"]
	if(!islist(symbols) || symbols.len > 1024) throw EXCEPTION("Invalid durable faction symbols")
	for(var/faction in symbols)
		var/list/pixels = symbols[faction]
		if(!istext(faction) || !length(faction) || !islist(pixels) || pixels.len != 1024) throw EXCEPTION("Invalid durable faction symbol")
		for(var/color in pixels)
			if(isnull(color)) continue
			if(!istext(color) || !(length(color) in list(7, 9)) || copytext(color, 1, 2) != "#") throw EXCEPTION("Invalid durable symbol color")
			for(var/i = 2, i <= length(color), i++)
				if(!findtext("0123456789abcdef", lowertext(copytext(color, i, i+1)))) throw EXCEPTION("Invalid durable symbol color digit")
	durable_metadata_validate_fields(state["weather_process"], durable_weather_schema())
	var/list/policy = state["weather_process"]
	if(policy["mod_weather_interval"] <= 0 || policy["change_weather_interval"] <= 0) throw EXCEPTION("Invalid durable weather interval")
	var/list/callbacks = map.durable_callback_names()
	callbacks += map.durable_nomads_callbacks()
	var/datum/durable_timer_queue/Q = new(map, callbacks)
	Q.validate(state["timers"])
	Q.owner = null
	validate_durable_reachability(G)
	durable_import = G
	durable_state = state
	return TRUE

// A metadata atom must belong to the saved spatial ownership tree, not merely
// exist as an orphan entry. This mirrors normal contents loading from turfs.
// The preflight walk proves most targets as it reads each level
// (validated_reachable_entries); a stream save's candidate check proved its
// targets from the pinned objects (record_candidate_level_structure); the
// validation record stands for a full walk this build already made. Only a
// target none of those settled is followed through the file here.
/map_storage/proc/validate_durable_reachability(datum/durable_save_graph/G)
	if(validated_entries_trusted) return
	for(var/z = 1, z <= save_validation_maxz(), z++)
		var/list/wanted = list()
		for(var/key in G.entry_targets)
			var/list/parts = splittext(key, ":")
			if(text2num(parts[1]) != z || validated_reachable_entries[key]) continue
			wanted[parts[2]] = TRUE
		if(!wanted.len) continue
		var/list/structure = candidate_structure_record(z)
		if(structure)
			var/list/reachable = structure["durable_reachable"]
			for(var/ref in wanted)
				if(!islist(reachable) || !reachable[ref]) throw EXCEPTION("Durable metadata references an unreachable world entry")
			continue
		var/savefile/F = new("map_saves/[z].sav")
		var/list/queue = level_turf_refs(F, z)
		var/list/seen = list()
		var/cursor = 1
		while(cursor <= queue.len && wanted.len)
			TICK_CHECK
			var/ref = "[queue[cursor++]]"
			if(seen[ref]) continue
			seen[ref] = TRUE
			wanted -= ref
			var/type = level_entry_value(F, ref, "type")
			if(ispath(type, /obj/screen) || ispath(type, /datum/hud)) continue
			for(var/child in saved_content_refs(level_entry_value(F, ref, "content"), level_content_version(F))) queue += child
		if(wanted.len) throw EXCEPTION("Durable metadata references an unreachable world entry")

// What keeps world metadata from being captured or replaced, or null when idle.
// Names every blocker so admins can tell a short wait from a stuck one.
/map_storage/proc/durable_world_transition(transients)
	var/list/reasons = list()
	if(map.season_busy) reasons += "season change"
	if(map.season_queue.len) reasons += "queued season change"
	if(map.nomads_active_event) reasons += "world event [map.nomads_active_event.type]"
	else if(map.nomads_event_busy) reasons += "world event starting or ending"
	if(map.nomads_recovery_required) reasons += "world event recovery required"
	if(map.durable_nomads_lava_active()) reasons += "spreading or drying lava"
	// Callers pass the transient check so each boundary owns its own guard.
	if(transients)
		var/failed = 0
		for(var/datum/nomads_fire_callback/C in nomads_fire_callbacks)
			if(C.failed) failed++
		if(nomads_fire_callbacks.len) reasons += "[nomads_fire_callbacks.len] fire callback\s[failed ? ", [failed] failed and stuck" : ""]"
		var/process/explosion/P = processes.explosion
		if(P && P.nomads_work_failed) reasons += "failed explosion work"
		else if(!nomads_fire_callbacks.len) reasons += "explosion work"
	if(environment_weather_running) reasons += "weather sweep"
	if(processes.time_of_day_change && processes.time_of_day_change.updating_lighting) reasons += "time-of-day lighting update"
	return reasons.len ? jointext(reasons, ", ") : null

// True when a blocker cannot clear by waiting: a failed fire callback, failed
// explosion work or required event recovery. Anything else settles on its own.
/map_storage/proc/durable_world_effects_stuck()
	if(map.nomads_recovery_required) return TRUE
	for(var/datum/nomads_fire_callback/C in nomads_fire_callbacks)
		if(C.failed) return TRUE
	var/process/explosion/P = processes.explosion
	return P && P.nomads_work_failed

// Read-only rejection before player ownership or timer state is changed.
/map_storage/proc/require_durable_world_idle()
	// A legacy incoming generation does not make active current-world work safe.
	if(!durable_state && !map.uses_durable_metadata()) return
	if(map.nomads_recovery_required) throw EXCEPTION("World effects failed; restart recovery from the retained completed generation before loading")
	var/transition = durable_world_transition(map.durable_nomads_transients_active())
	if(transition)
		throw EXCEPTION("World metadata is transitioning ([transition]); retry loading after it settles")

/map_storage/proc/suspend_durable_world()
	if(!durable_state) return
	require_durable_world_idle()
	stop_durable_timers()

/map_storage/proc/stop_durable_timers()
	map.durable_timer_queue().cancel_all()
	map.season_epoch++
	map.season_loop_scheduled = FALSE

/map_storage/proc/restore_durable_world()
	if(!durable_state) return
	var/list/values = durable_import.decode()
	var/list/fields = list()
	var/list/encoded_fields = durable_state["fields"]
	for(var/key in encoded_fields) fields[key] = values[encoded_fields[key]]
	fields = durable_metadata_default_map_fields(fields, durable_state)
	durable_metadata_restore_fields(map, fields, durable_metadata_map_schema())
#ifdef CORE_HAS_ENV_OCEAN
	if(SSenv_ocean && !QDELETED(SSenv_ocean))
		SSenv_ocean.clear_grids()
	if(islist(map.ocean_state) && length(map.ocean_state))
		if("schema_version" in map.ocean_state)
			if(isnum(map.ocean_state["cols"]) && map.ocean_state["cols"] >= 1 && isnum(map.ocean_state["rows"]) && map.ocean_state["rows"] >= 1)
				var/gz = isnum(map.ocean_state["z"]) && map.ocean_state["z"] >= 1 ? round(map.ocean_state["z"]) : 1
				var/datum/env_ocean_grid/OG = new(gz, map.ocean_state["cell_size"], map.ocean_state["cols"], map.ocean_state["rows"], map.ocean_state["wrap_x"])
				if(OG.from_list(map.ocean_state))
					env_ocean_ss().register_grid(OG)
				else
					qdel(OG)
		else
			for(var/zkey in map.ocean_state)
				if(!istext(zkey))
					continue
				var/raw_grid = map.ocean_state[zkey]
				var/list/grid_data = null
				if(istext(raw_grid))
					try
						grid_data = json_decode(raw_grid)
					catch
						grid_data = null
				else if(islist(raw_grid))
					grid_data = raw_grid
				if(!islist(grid_data) || !isnum(grid_data["cols"]) || grid_data["cols"] < 1 || !isnum(grid_data["rows"]) || grid_data["rows"] < 1)
					continue
				var/gz = isnum(grid_data["z"]) && grid_data["z"] >= 1 ? round(grid_data["z"]) : text2num(zkey)
				if(!isnum(gz) || gz < 1)
					gz = 1
				var/datum/env_ocean_grid/OG = new(round(gz), grid_data["cell_size"], grid_data["cols"], grid_data["rows"], grid_data["wrap_x"])
				if(OG.from_list(grid_data))
					env_ocean_ss().register_grid(OG)
				else
					qdel(OG)
#endif
#ifdef CORE_HAS_ENV_WEATHER
	if(SSenv_weather && !QDELETED(SSenv_weather) && length(SSenv_weather.grids))
		var/list/old_wkeys = SSenv_weather.grids.Copy()
		for(var/old_zkey in old_wkeys)
			var/datum/env_field_grid/old_WG = SSenv_weather.grids ? SSenv_weather.grids[old_zkey] : null
			SSenv_weather.unregister_grid(istype(old_WG) ? old_WG.z : text2num(old_zkey))
			if(istype(old_WG) && !QDELETED(old_WG))
				qdel(old_WG)
	if(islist(map.weather_state) && length(map.weather_state))
		if("schema" in map.weather_state)
			if(isnum(map.weather_state["cols"]) && map.weather_state["cols"] >= 1 && isnum(map.weather_state["rows"]) && map.weather_state["rows"] >= 1)
				var/wgz = isnum(map.weather_state["z"]) && map.weather_state["z"] >= 1 ? round(map.weather_state["z"]) : 1
				var/wcsize = isnum(map.weather_state["cell_size"]) && map.weather_state["cell_size"] >= 1 ? round(map.weather_state["cell_size"]) : ENV_WEATHER_CELL_SIZE
				var/datum/env_field_grid/WG = new(wgz, map.weather_state["cols"] * wcsize, map.weather_state["rows"] * wcsize, wcsize, map.weather_state["wrap_x"])
				if(WG.from_list(map.weather_state))
					env_weather_ss().register_grid(WG)
				else
					qdel(WG)
		else
			for(var/zkey in map.weather_state)
				if(!istext(zkey))
					continue
				var/raw_wgrid = map.weather_state[zkey]
				var/list/wgrid_data = null
				if(istext(raw_wgrid))
					try
						wgrid_data = json_decode(raw_wgrid)
					catch
						wgrid_data = null
				else if(islist(raw_wgrid))
					wgrid_data = raw_wgrid
				if(!islist(wgrid_data) || !isnum(wgrid_data["cols"]) || wgrid_data["cols"] < 1 || !isnum(wgrid_data["rows"]) || wgrid_data["rows"] < 1)
					continue
				var/wgz = isnum(wgrid_data["z"]) && wgrid_data["z"] >= 1 ? round(wgrid_data["z"]) : text2num(zkey)
				if(!isnum(wgz) || wgz < 1)
					wgz = 1
				var/wcsize = isnum(wgrid_data["cell_size"]) && wgrid_data["cell_size"] >= 1 ? round(wgrid_data["cell_size"]) : ENV_WEATHER_CELL_SIZE
				var/datum/env_field_grid/WG = new(round(wgz), wgrid_data["cols"] * wcsize, wgrid_data["rows"] * wcsize, wcsize, wgrid_data["wrap_x"])
				if(WG.from_list(wgrid_data))
					env_weather_ss().register_grid(WG)
				else
					qdel(WG)
#endif
	restore_durable_nomads(durable_state, values)
	var/list/E = durable_state["environment"]
	season = E["season"]
	game_hour = E["game_hour"]
	time_of_day = E["time_of_day"]
	weather = E["weather"]
	weather_intensity = E["weather_intensity"]
	global_radiation = E["global_radiation"]
	global_pollution = E["global_pollution"]
	global_export_tax = E["global_export_tax"]
	global_import_tax = E["global_import_tax"]
	abandonment_season_changes = E["abandonment_season_changes"]
	round_progressing = E["round_progressing"]
	config.allow_vote_restart = E["allow_vote_restart"]
	config.daynight_on = E["daynight_on"]
	config.seasons_on = E["seasons_on"]
	processes.time_of_day.TOD_ticks = E["tod_ticks"]
	TOD_may_automatically_change = E["tod_gate"]
	world_calendar_restore()
	map.research_clock_offset = E["research_clock"] - world.time
	if(map.win_condition) map.win_condition.hash = E["win_hash"]
	times_of_day = values[durable_state["times"]]
	var/list/areas = durable_state["areas"]
	for(var/list/row in areas)
		var/turf/T = locate(row["x"], row["y"], row["z"])
		durable_metadata_restore_fields(T.loc, row["fields"], durable_metadata_area_schema())
	map.faction_symbol_icon = list()
	var/list/symbols = durable_state["symbols"]
	for(var/faction in symbols)
		var/list/pixels = symbols[faction]
		var/icon/I = icon('icons/obj/banners.dmi', "b_star")
		I.Blend("#00000000", ICON_MULTIPLY)
		for(var/y = 1, y <= 32, y++)
			for(var/x = 1, x <= 32, x++)
				var/color = pixels[(y-1)*32+x]
				if(color) I.DrawBox(color, x, y, x, y)
		map.faction_symbol_icon[faction] = I
	durable_metadata_restore_fields(processes.weather, durable_state["weather_process"], durable_weather_schema())
	var/list/timers = durable_state["timers"]
	map.season_loop_scheduled = ("season_loop" in timers)
	map.durable_timer_queue().restore(timers)
	durable_import = null
	durable_state = null
	loading_z = 0

/map_storage/proc/release_durable_world()
	durable_export = null
	durable_import = null
	durable_state = null
	loading_z = 0
