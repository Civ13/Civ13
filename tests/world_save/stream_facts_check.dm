// Format 5 preflight: a level judged from the save helper's facts
// (stream/level_facts.dm) must give what the entry walk gives, on the save as
// written and on copies with one or two values changed. Stream fixture only;
// roundtrip.dm reaches it through text2path.
/proc/check_stream_facts_match_walk()
	var/list/first = stream_facts_nodes(1)
	// A held thing and its holder, a plain cell, and two more entries to change.
	var/savefile/index = new("map_saves/1.sav")
	var/list/saved_cells = map_storage.saved_level_cells(index, 1, map_storage.sparse_level_header(index))
	var/cell = saved_cells["refs"]["1"][1]
	index = null
	var/held
	var/list_id
	var/list/things = list()
	for(var/path in first)
		var/list/part = splittext(path, "/")
		if(part.len == 5 && part[2] == "entries" && part[5] == "content" && !held)
			var/list/chunks = first[path]
			held = text2num(chunks[1])
		if(part.len == 5 && part[2] == "entries" && part[5] == "type" && ispath(first[path], /obj/item/test)) things += text2num(part[4])
		if(part.len == 5 && part[2] == "lists" && part[5] == "key" && !list_id) list_id = part[3]
	check(held && list_id && things.len >= 2, "facts check found no held entry, list or things")
	var/thing = "/entries/[round((things[1] - 1) / 512)]/[things[1]]"
	var/other = "/entries/[round((things[2] - 1) / 512)]/[things[2]]"
	var/ground = "/entries/[round((cell - 1) / 512)]/[cell]"
	var/held_path = "/entries/[round((held - 1) / 512)]/[held]"
	// name = list(judged by facts, accepted, changes); null accepted: only compared.
	var/list/cases = list(
		"unchanged" = list(TRUE, TRUE, list()),
		"turf reference inside the world" = list(TRUE, TRUE, list("[thing]/spare" = list("kind" = "turf", "x" = world.maxx, "y" = world.maxy, "z" = 1))),
		"turf reference outside the world" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "turf", "x" = world.maxx + 1, "y" = 1, "z" = 1))),
		"fractional turf reference" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "turf", "x" = 1.5, "y" = 1, "z" = 1))),
		"area of the map" = list(TRUE, TRUE, list("[thing]/spare" = list("kind" = "area", "x" = 1, "y" = 1, "z" = 1, "type" = world.area))),
		"area not of the map" = list(TRUE, FALSE, list("[thing]/spare" = list("kind" = "area", "x" = 1, "y" = 1, "z" = 1, "type" = /area/caribbean/roofed))),
		"area of a wrong type" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "area", "x" = 1, "y" = 1, "z" = 1, "type" = /obj/item))),
		"unknown zone" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "zone", "id" = "none", "type" = /area))),
		"unknown level link" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "level_link", "id" = 400))),
		"unknown kind" = list(FALSE, FALSE, list("[thing]/spare" = list("kind" = "bogus", "ref" = 1))),
		"list without a kind" = list(FALSE, FALSE, list("[thing]/spare" = list("a", "b"))),
		"unknown kind in a list" = list(FALSE, null, list("/lists/[list_id]/1/key" = list("kind" = "bogus"))),
		"held turf" = list(FALSE, FALSE, list("[held_path]/type" = /turf/test)),
		"area entry" = list(FALSE, FALSE, list("[held_path]/type" = /area)),
		"held datum" = list(FALSE, FALSE, list("[held_path]/type" = /datum)),
		"removed held type" = list(FALSE, TRUE, list("[held_path]/type" = null)),
		"object as ground" = list(FALSE, FALSE, list("[ground]/type" = /obj/item/test)),
		"other ground" = list(TRUE, TRUE, list("[ground]/type" = /turf/test/edge)),
		"channel" = list(TRUE, FALSE, list("[ground]/type" = /turf/floor, "[ground]/irrigation_save_version" = 1, "[ground]/irrigation" = 1, "[ground]/flooded" = 0, "[ground]/salty" = 0)),
		"channel with half its fields" = list(TRUE, FALSE, list("[ground]/type" = /turf/floor, "[ground]/irrigation_save_version" = 1, "[ground]/irrigation" = 1)),
		"channel of another version" = list(TRUE, FALSE, list("[ground]/type" = /turf/floor, "[ground]/irrigation_save_version" = 7, "[ground]/irrigation" = 1, "[ground]/flooded" = 0, "[ground]/salty" = 0)),
		"channel without a version" = list(TRUE, FALSE, list("[ground]/type" = /turf/floor, "[ground]/irrigation" = 1)),
		"one owner" = list(TRUE, TRUE, list("[thing]/type" = /mob/living/human, "[thing]/persistence_owner_ckey" = "someone")),
		"bad owner" = list(TRUE, FALSE, list("[thing]/type" = /mob/living/human, "[thing]/persistence_owner_ckey" = "Not A Key")),
		"same owner twice" = list(TRUE, FALSE, list("[thing]/type" = /mob/living/human, "[thing]/persistence_owner_ckey" = "someone", "[other]/type" = /mob/living/human, "[other]/persistence_owner_ckey" = "someone")),
		"spatial schema" = list(FALSE, FALSE, list("[thing]/type" = /mob/living/human, "[thing]/human_subtile_restore_schema" = 1)),
		"stray node" = list(FALSE, null, list("[thing]/spare/deeper" = 1)))
	check(fcopy("map_saves/1.stream.sav", "facts_original.sav"), "facts check kept no copy")
	for(var/name in cases)
		var/list/row = cases[name]
		if(length(row[3])) stream_facts_rewrite(first, row[3])
		var/list/by_walk = stream_facts_outcome(FALSE)
		var/list/by_facts = stream_facts_outcome(TRUE)
		check(by_walk[1] == by_facts[1], "[name]: the walk [by_walk[1] ? "accepts" : "rejects"] ([by_walk[2]]) and the facts differ ([by_facts[2]])")
		check(by_walk[2] == by_facts[2], "[name]: the walk says '[by_walk[2]]', the facts '[by_facts[2]]'")
		check(!by_walk[1] || by_walk[3] == by_facts[3], "[name]: the walk and the facts leave other results")
		check(isnull(row[2]) || by_walk[1] == row[2], "[name]: expected [row[2] ? "acceptance" : "rejection"], got '[by_walk[2]]'")
		check(!by_walk[4], "[name]: the walk was not used")
		// Every fixture level is judged by facts, or only those before the changed one.
		check(row[1] ? (by_facts[1] ? by_facts[4] == world.maxz : TRUE) : by_facts[4] < world.maxz, "[name]: [by_facts[4]] levels judged by facts")
		fdel("map_saves/1.stream.sav")
		check(fcopy("facts_original.sav", "map_saves/1.stream.sav"), "facts check could not restore the stream")
	fdel("facts_original.sav")
	world.log << "Stream facts match the entry walk on [cases.len] saves."

/proc/stream_facts_outcome(by_facts)
	fdel("map_saves/validated.json")
	map_storage.judge_by_facts = by_facts
	map_storage.levels_judged_by_facts = 0
	var/ok = map_storage.validate_world_save()
	map_storage.judge_by_facts = TRUE
	var/error = map_storage.last_error
	var/cut = findtext(error, " on ")
	. = list(ok, cut ? copytext(error, 1, cut) : error, json_encode(list(map_storage.validated_turf_grids, map_storage.validated_reachable_entries, map_storage.validated_roof_areas, map_storage.validated_roof_entries)), map_storage.levels_judged_by_facts)
	fdel("map_saves/validated.json")

/proc/stream_facts_nodes(z)
	var/savefile/index = new("map_saves/[z].sav")
	var/datum/level_segment_reader/stream/R = new(index, 1)
	var/list/nodes = list()
	for(var/root in R.stream.dir("/"))
		var/list/found = R.stream.subtree("/[root]", 256)
		for(var/i = 1, i <= found.len, i += 2)
			nodes[found[i]] = found[i + 1]
	R.close()
	return nodes

/proc/stream_facts_rewrite(list/nodes, list/changes)
	fdel("map_saves/1.stream.sav")
	var/datum/save_stream/S = new
	check(S.open_write("map_saves/1.stream.sav"), "facts check could not write a stream: [S.last_error]")
	for(var/path in nodes)
		if(!(path in changes)) S.put(path, nodes[path])
	for(var/path in changes)
		S.put(path, changes[path])
	var/list/summary = S.finish(TRUE)
	check(summary && summary["published"], "facts check could not publish a stream: [S.last_error]")
