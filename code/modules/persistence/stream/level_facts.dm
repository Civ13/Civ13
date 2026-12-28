// Checks a stream level from what the save helper found in it.
//
// The full preflight used to read every entry of a level back into the game to
// look at its type, contents and values: some 20 seconds on a built-up land,
// on the first start of each new build. The helper reads the same file in
// a fraction of a second, so it checks the format and lists what only the game
// can judge, each once: types, areas, zones, links, and the entries with a
// field that has a rule of its own (irrigation, owners, roofs).
//
// This only ever accepts a level early. When the helper finds anything odd, or
// is too old to answer, the entry walk in validate_world_save() runs as before
// and says what is wrong.

// Fields the walk looks at by name.
#define LEVEL_FACT_FIELDS "irrigation_save_version,irrigation,irrigation_overlay,persistence_owner_ckey,human_subtile_restore_schema,switch_area,current_area_type"

// FALSE sends every level through the entry walk, to compare the two.
/map_storage/var/tmp/judge_by_facts = TRUE
/map_storage/var/tmp/levels_judged_by_facts = 0

/map_storage/judge_stream_level(savefile/F, z, list/turf_refs, list/turf_grid, list/player_owners, list/level_links, list/durable_targets, list/pending_areas, project_roofs)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	return FALSE // The prototype checks more in the walk.
#endif
	if(!judge_by_facts) return FALSE
	var/datum/level_segment_reader/stream/R = level_segments(F)
	if(!istype(R) || !R.stream) return FALSE
	var/text = R.stream.lib_call("savestream_preflight", list(R.stream.id, "facts=[LEVEL_FACT_FIELDS]"))
	if(!istext(text) || copytext(text, 1, 3) != "X\t") return FALSE

	var/list/types = list()
	var/list/areas = list()
	var/list/zones = list()
	var/list/links = list()
	var/list/fields = list()
	var/list/runs = null
	var/turf_root = /turf
	for(var/line in splittext(text, "\n"))
		var/list/part = splittext(line, "\t")
		switch(part[1])
			if("X")
				if(text2num(part[2]) > world.maxx || text2num(part[3]) > world.maxy || text2num(part[4]) > save_validation_maxz()) return FALSE
			if("T")
				var/type = text2path(part[3])
				// A type removed from the code passes as a plain movable, see the walk.
				if(isnull(type)) type = /atom/movable
				if(!ispath(type, /datum) || ispath(type, /area)) return FALSE
				if(part[2] == "1" && !ispath(type, /atom/movable)) return FALSE
				types += type
			if("A") areas += list(list(text2num(part[2]), text2num(part[3]), text2num(part[4]), text2path(part[5])))
			if("Z") zones += list(list(part[2], text2path(part[3])))
			if("L") links += text2num(part[2])
			if("F") fields[part[2]] = splittext(part[3], ",")
			if("E") runs = splittext(part[2], ",")
			else return FALSE
	if(!runs || fields["human_subtile_restore_schema"]) return FALSE

	// The type of each entry by its number, and how many are ground.
	var/list/by_ref = list()
	var/turfs = 0
	for(var/run in runs)
		var/star = findtext(run, "*")
		var/type = text2num(run)
		var/times = star ? text2num(copytext(run, star + 1)) : 1
		if(type) type = types[type]
		else type = null
		if(ispath(type, turf_root)) turfs += times
		if(times == 1) by_ref += type
		else
			var/first = by_ref.len
			by_ref.len += times
			if(type)
				for(var/i = first + 1, i <= by_ref.len, i++) by_ref[i] = type
		TICK_CHECK
	// Every cell of the grid is ground, and no other entry is.
	if(turfs != turf_refs.len) return FALSE
	for(var/key in turf_refs)
		var/ref = text2num(key)
		var/type = ref <= by_ref.len ? by_ref[ref] : null
		if(!ispath(type, turf_root)) return FALSE
		var/cell = turf_refs[key]
		turf_grid[(round(cell / 4096) - 1) * world.maxx + cell % 4096] = type
		TICK_CHECK
	for(var/list/row in areas)
		if(!ispath(row[4], /area)) return FALSE
	for(var/id in links)
		if(!level_links || id > level_links.len) return FALSE

	// What holds the roofs and the durable targets of this level.
	var/list/roofs = list()
	var/list/targets = list()
	var/list/asked = list()
	if(project_roofs)
		var/list/switches = list()
		for(var/row in fields["switch_area"])
			var/cut = findtext(row, "=")
			if(cut) switches[copytext(row, 1, cut)] = text2num(copytext(row, cut + 1))
		var/list/bases = list()
		for(var/row in fields["current_area_type"])
			var/cut = findtext(row, "=")
			if(cut) bases[copytext(row, 1, cut)] = text2path(copytext(row, cut + 1))
		var/roof_root = text2path("/obj/roof")
		// Last to first, as the walk meets them.
		for(var/ref = by_ref.len, ref >= 1, ref--)
			if(ref % 4096 == 0) TICK_CHECK
			if(!ispath(by_ref[ref], roof_root)) continue
			var/key = num2text(ref, 12)
			if(!(key in switches) || !(key in bases)) return FALSE
			roofs[key] = list(by_ref[ref], switches[key], bases[key])
			asked += key
	var/level_prefix = "[z]:"
	for(var/key in durable_targets)
		if(findtext(key, level_prefix) != 1) continue
		var/ref = copytext(key, length(level_prefix) + 1)
		targets[key] = ref
		asked += ref
	var/list/parent_of = alist()
	if(asked.len)
		var/parents = R.stream.lib_call("savestream_preflight", list(R.stream.id, "parents=[jointext(asked, ",")]"))
		if(!istext(parents) || findtext(parents, "ERR:") == 1) return FALSE
		for(var/pair in splittext(parents, ";"))
			var/comma = findtext(pair, ",")
			if(comma) parent_of[copytext(pair, 1, comma)] = copytext(pair, comma + 1)
			TICK_CHECK

	// From here on it is the walk's own rules, which reject the save themselves.
	for(var/list/row in zones)
		validate_zone_reference(row[1], row[2])
	var/list/watered = list()
	for(var/field in list("irrigation_save_version", "irrigation", "irrigation_overlay"))
		if(fields[field]) watered |= fields[field]
	var/list/checked = list()
	for(var/row in watered)
		var/ref = text2num(row)
		var/key = num2text(ref, 12)
		if(checked[key] || !ispath(by_ref[ref], /turf/floor)) continue
		checked[key] = TRUE
		var/savefile/E = level_entry_file(F, ref)
		E.cd = entry_path(E, ref)
		validate_saved_irrigation(E, 3)
		TICK_CHECK
	for(var/row in fields["persistence_owner_ckey"])
		var/ref = text2num(row)
		if(ispath(by_ref[ref], /mob/living/human)) validate_saved_player_owner(level_entry_file(F, ref), num2text(ref, 12), player_owners)
	for(var/key in roofs)
		var/parent = parent_of[key]
		if(!parent || parent == "0") continue
		validate_saved_content_edge(z, key, roofs[key][1], turf_refs[parent], roofs)
		TICK_CHECK
	for(var/list/row in areas)
		pending_areas["[row[1]],[row[2]],[row[3]]|[row[4]]"] = row
	// A target whose holders lead to a cell of the grid is reachable. What a
	// removed type (a plain movable here) held is not restored.
	var/screen_root = text2path("/obj/screen")
	var/hud_root = text2path("/datum/hud")
	for(var/key in targets)
		var/cursor = targets[key]
		var/steps = 0
		while(cursor && !turf_refs[cursor])
			cursor = parent_of[cursor]
			var/type = cursor && cursor != "0" ? by_ref[text2num(cursor)] : null
			if(!type || type == /atom/movable || (screen_root && ispath(type, screen_root)) || (hud_root && ispath(type, hud_root)) || ++steps > by_ref.len) cursor = null
		if(cursor) validated_reachable_entries[key] = TRUE
	levels_judged_by_facts++
	return TRUE

#undef LEVEL_FACT_FIELDS
