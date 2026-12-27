// Versioned, explicit field inventory. This is NOT map.vars enumeration.
// New map subtypes require an extension inventory and timer acceptance before
// claiming complete recovery. Gaia and Europe add no subtype data fields.
/proc/durable_metadata_map_schema()
	var/list/groups = list(
		"flag" = list("admin_ended_all_grace_periods", "availablefactions_run", "admins_triggered_roundend", "admins_triggered_noroundend", "win_condition_spam_check", "can_spawn_on_base_capture", "round_finished", "no_time_of_day_cycle", "blizzard", "heat_wave", "sandstorm", "triggered_heatwave", "triggered_blizzard", "triggered_sandstorm", "chad_mode", "chad_mode_plus", "research_active", "perschadplus", "autoresearch", "resourceresearch", "persistence", "age1_done", "age2_done", "age3_done", "age4_done", "age5_done", "age6_done", "age7_done", "age8_done"),
		"number" = list("respawn_delay", "victory_time", "grace_wall_timer", "faction1_points", "faction2_points", "required_players", "ordinal_age", "default_research", "autoresearch_mult", "age1_lim", "age1_top", "age2_lim", "age2_top", "age2_timer", "age3_lim", "age3_top", "age3_timer", "age4_lim", "age4_top", "age4_timer", "age5_lim", "age5_top", "age5_timer", "age6_lim", "age6_top", "age6_timer", "age7_lim", "age7_top", "age7_timer", "age8_lim", "age8_timer", "windspeedvar", "artillery_count", "artillery_timer", "ar_to_close_timeleft"),
		"text" = list("faction1", "faction2", "current_win_condition", "age", "gamemode", "winddirection", "windspeed", "winddesc", "ar_to_close", "ar_to_close_string"),
		"nullable_text" = list("current_winner", "current_loser"),
		"nullable_scalar" = list("last_win_condition"),
		"alist" = list("faction1_squads", "faction2_squads", "faction1_squad_leaders", "faction2_squad_leaders"),
		"list" = list("last_crossing_block_status", "availablefactions", "faction_organization", "initial_faction_organization", "faction_distribution_coeffs", "roundend_condition_sides", "faction_targets", "awards", "scores", "warrants", "vehicle_registrations", "gun_registrations", "times_of_day", "custom_faction_nr", "custom_civs", "custom_religions", "custom_religion_nr", "custom_company", "custom_company_nr", "custom_company_value", "custom_company_fiat_value", "sales_registry", "custom_company_colors", "civa_research", "civb_research", "civc_research", "civd_research", "cive_research", "civf_research", "facl", "globalmarketplace", "marketplaceaccounts", "pending_warrants", "emails", "assign_precursors", "precursor_stocks", "berryeffects", "human", "faction_research", "faction_bench_cap_bonus", "faction_forge_progress", "faction_research_director", "faction_director_title", "faction_baseline_era", "faction_motto", "faction_flavour", "faction_symbol_grid", "faction_renames", "faction_recruitment", "river_flood_state", "fishing_grounds_state", "language_lineage_state", "era_records_state", "player_houses_state", "ocean_state", "weather_state", "milestone_history"),
		// These are offsets, never imported as raw old-runtime clock values.
		"world_time_deadline" = list("next_win"),
		"world_time_origin" = list("artillery_last"),
		"realtime_deadline" = list("lastcheck")
	)
	var/list/schema = list()
	for(var/kind in groups)
		for(var/key in groups[kind])
			if(key in schema) throw EXCEPTION("Duplicate durable metadata field [key]")
			schema[key] = kind
	return schema

/proc/durable_metadata_area_schema()
	return list("climate" = "text", "weather" = "number", "weather_intensity" = "number", "capturable" = "flag", "artillery_integrity" = "artillery_integrity", "has_gravity" = "flag", "no_air" = "nullable_number")

// Field versions are independent of topology and the round generation. Writers
// before #3560 have exactly v1's 131 fields; #3560 wrote 132 without a marker
// (v2, later also declared). v3 adds faction_recruitment and is always declared.
// v4 adds river_flood_state (river_flood.dm).
// v5 adds fishing_grounds_state (fishing_grounds.dm).
// v6 adds language_lineage_state (language/drift.dm).
// v7 adds era_records_state (research_tree/era_loss.dm).
// v8 adds player_houses_state (groups/player_houses.dm).
// v9 adds ocean_state and weather_state (_map_metadata.dm).
// v10 adds milestone_history (research_tree/era_loss.dm).
// Only those known additions have defaults. Never infer arbitrary missing fields.
/proc/durable_metadata_map_read_schema(list/state)
	if(!islist(state) || !(state["schema"] in list(1, 2)))
		throw EXCEPTION("Unsupported durable map schema envelope")
	var/list/fields = state["fields"]
	var/version = state["map_fields_version"]
	if(!("map_fields_version" in state))
		version = islist(fields) && !("faction_renames" in fields) ? 1 : 2
	if(!(version in list(1, 2, 3, 4, 5, 6, 7, 8, 9, 10))) throw EXCEPTION("Unsupported durable map field version")
	var/list/schema = durable_metadata_map_schema()
	// A future inventory change needs its own reviewed version/default policy.
	if(schema.len != 141 || schema["faction_renames"] != "list" || schema["faction_recruitment"] != "list" || schema["river_flood_state"] != "list" || schema["fishing_grounds_state"] != "list" || schema["language_lineage_state"] != "list" || schema["era_records_state"] != "list" || schema["player_houses_state"] != "list" || schema["ocean_state"] != "list" || schema["weather_state"] != "list" || schema["milestone_history"] != "list")
		throw EXCEPTION("Unversioned durable map schema change")
	if(version <= 9) schema -= "milestone_history"
	if(version <= 8)
		schema -= "ocean_state"
		schema -= "weather_state"
	if(version <= 7) schema -= "player_houses_state"
	if(version <= 6) schema -= "era_records_state"
	if(version <= 5) schema -= "language_lineage_state"
	if(version <= 4) schema -= "fishing_grounds_state"
	if(version <= 3) schema -= "river_flood_state"
	if(version <= 2) schema -= "faction_recruitment"
	if(version == 1) schema -= "faction_renames"
	return schema

// Normalize decoded values in memory only, after exact inventory/type checks.
// Use a fresh empty mapping, not the current world's possibly stale rename data.
/proc/durable_metadata_default_map_fields(list/fields, list/state)
	var/list/schema = durable_metadata_map_read_schema(state)
	durable_metadata_validate_fields(fields, schema)
	var/list/result = fields.Copy()
	if(!("faction_renames" in schema)) result["faction_renames"] = list()
	if(!("faction_recruitment" in schema)) result["faction_recruitment"] = list()
	if(!("river_flood_state" in schema)) result["river_flood_state"] = list()
	if(!("fishing_grounds_state" in schema)) result["fishing_grounds_state"] = list()
	if(!("language_lineage_state" in schema)) result["language_lineage_state"] = list()
	if(!("era_records_state" in schema)) result["era_records_state"] = list()
	if(!("player_houses_state" in schema)) result["player_houses_state"] = list()
	if(!("ocean_state" in schema)) result["ocean_state"] = list()
	if(!("weather_state" in schema)) result["weather_state"] = list()
	if(!("milestone_history" in schema)) result["milestone_history"] = list()
	return result

/proc/durable_metadata_scalar_valid(value, kind)
	switch(kind)
		if("artillery_integrity") return isnum(value) && (value == INFINITY || abs(value) <= 1e15)
		if("list") return islist(value) && !istype(value, /alist)
		if("alist") return istype(value, /alist)
		if("text") return istext(value) && length(value) <= 1048576
		if("nullable_scalar") return isnull(value) || (isnum(value) && abs(value) <= 1e15) || (istext(value) && length(value) <= 1048576)
		if("nullable_text") return isnull(value) || (istext(value) && length(value) <= 1048576)
		if("flag") return isnum(value) && (value == TRUE || value == FALSE)
		if("nullable_number") return isnull(value) || (isnum(value) && abs(value) <= 1e15)
		if("number", "world_time_deadline", "world_time_origin", "realtime_deadline") return isnum(value) && abs(value) <= 1e15
	return FALSE

/proc/durable_metadata_snapshot_fields(datum/source, list/schema)
	var/list/values = list()
	for(var/key in schema)
		if(!(key in source.vars)) throw EXCEPTION("Durable metadata field is absent: [key]")
		var/value = source.vars[key]
		var/kind = schema[key]
		if(!durable_metadata_scalar_valid(value, kind))
			throw EXCEPTION("Durable metadata field has an unsupported value: [key]")
		// JSON cannot represent native infinity. Only this gameplay field has
		// the invulnerable-area sentinel; all ordinary numbers remain bounded.
		if(kind == "artillery_integrity" && value == INFINITY) value = "positive_infinity"
		if(kind == "world_time_deadline") value = value == -1 ? null : max(0, value - world.time)
		if(kind == "world_time_origin") value = max(0, world.time - value)
		if(kind == "realtime_deadline") value = max(0, value - world.realtime)
		values[key] = value
	return values

/proc/durable_metadata_validate_fields(list/values, list/schema)
	if(!islist(values) || values.len != schema.len)
		throw EXCEPTION("Durable metadata field inventory differs")
	for(var/key in schema)
		if(!(key in values)) throw EXCEPTION("Durable metadata field is missing: [key]")
		var/kind = schema[key]
		var/value = values[key]
		if(kind == "artillery_integrity")
			if(value == "positive_infinity") continue
			if(!durable_metadata_scalar_valid(value, "number"))
				throw EXCEPTION("Invalid durable artillery integrity")
			continue
		if(kind == "world_time_deadline" && isnull(value)) continue
		if(!durable_metadata_scalar_valid(value, kind))
			throw EXCEPTION("Invalid durable metadata field: [key]")
		if((kind in list("world_time_deadline", "world_time_origin", "realtime_deadline")) && value < 0)
			throw EXCEPTION("Negative durable metadata clock remainder: [key]")
	return TRUE

/proc/durable_metadata_restore_fields(datum/target, list/values, list/schema)
	durable_metadata_validate_fields(values, schema)
	for(var/key in schema)
		var/kind = schema[key]
		var/value = values[key]
		if(kind == "artillery_integrity" && value == "positive_infinity") value = INFINITY
		if(kind == "world_time_deadline") value = isnull(value) ? -1 : world.time + value
		if(kind == "world_time_origin") value = world.time - value
		if(kind == "realtime_deadline") value = world.realtime + value
		target.vars[key] = value
