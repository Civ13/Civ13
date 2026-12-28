// A handover's new world loads while the old one still saves (scripts/shard-group/README.md,
// "Handover"). The old world saves to disk exactly as always; after each finished part of its
// level it adds a checkpoint to the stream, which its save helper publishes beside the file as
// map_saves/1.stream.sav.live. The new world follows that file (core/tools/savestream/README.md)
// and restores each part's tiles as it arrives, so the world is walked once and nothing waits
// for the finished file. When the stream ends and the host has checked the save, the ordinary
// load runs over the finished files: its preflight, the same turf and tile passes, and all that
// follows. What the parts already restored is found there and kept; anything missing is read.
//
// Only a world of one level can do this. Every other handover, and one between builds of which
// either predates it, loads the finished save as before. Any fault here ends the standby's load
// and never touches the save: the host then boots another standby and loads the ordinary way.
#define LIVE_HANDOFF_VERSION 1
#define LIVE_HANDOFF_PATH "map_saves/1.stream.sav"
// As the ordinary reader's (level_stream.dm): many open scratch files stop a Windows world.
#define LIVE_HANDOFF_SCRATCH_FILES 96
#define LIVE_HANDOFF_SHARDS_PER_FILE 4

/map_storage
	var/tmp/datum/live_handoff_sender/live_sender
	var/tmp/datum/live_handoff_load/live_load
	var/tmp/live_handoff_state = null // TRUE/FALSE once probed this boot.

// Whether this world could take either side of such a handover. The host asks both.
/map_storage/proc/live_handoff_possible()
	if(world.maxz != 1 || !map || level_keeps_map(1)) return FALSE
	if(isnull(live_handoff_state))
		live_handoff_state = !!stream_level_writer_type() && live_handoff_probe()
		world.log << "Loading while the old world saves: [live_handoff_state ? "available" : "not available"]."
	return live_handoff_state

// An older helper refuses a checkpoint, which would fail the save it is in: ask it first.
/map_storage/proc/live_handoff_probe()
	var/datum/save_stream/probe = new
	var/path = "[persistence_scratch_dir()]live_probe.sav"
	text2file("probe", path) // makes the folder, which the helper does not
	if(!probe.open_write(path)) return FALSE
	probe.put("/generation", "probe")
	probe.checkpoint("probe")
	// A batch's refusal comes back with the next one.
	. = probe.flush() && probe.put("/probe", 1) && probe.flush()
	if(!.) world.log << "The save helper cannot send a save on: [probe.last_error]"
	probe.abort()
	fdel("[path].live")
	fdel(path)

/map_storage/proc/start_live_sender(operation)
	live_sender = new(src, operation)

/map_storage/proc/stop_live_sender()
	live_sender = null

/map_storage/proc/start_live_load(operation)
	live_load = new(src, operation)

// The followed save is loaded; its checkpoints have served.
/map_storage/proc/stop_live_load()
	live_load = null
	load_followed_save = FALSE
	drop_live_file()

/map_storage/proc/drop_live_file()
	if(fexists("[LIVE_HANDOFF_PATH].live")) fdel("[LIVE_HANDOFF_PATH].live")

// Everything written so far becomes readable to whoever follows the stream, with note.
/datum/save_stream/proc/checkpoint(note)
	if(mode != "write") CRASH("save stream is not writing")
	// Apart from the batch: joining it would drop text macros and leave the length wrong.
	if(batch.len)
		segments += jointext(batch, "")
		batch.Cut()
	segments += "C[num2text(length(note), 12)]:[note]"
	batch_bytes += length(note)

// ---------- the old world ----------

/datum/live_handoff_sender
	should_save = FALSE
	var/operation
	var/map_storage/storage
	var/last_entry = 0

/datum/live_handoff_sender/New(map_storage/S, operation_id)
	storage = S
	operation = operation_id

/datum/live_handoff_sender/persistence_runtime_var(key)
	return key == "storage" || ..()

// The level is held still while it is captured, so its turf types and zones now are those
// the capture meets. The new world needs all of them before it makes the first object.
/datum/live_handoff_sender/proc/begin(datum/save_stream/stream, generation)
	last_entry = 0
	var/list/turfs = list()
	var/list/zones = list()
	var/area/last_area
	var/zone
	for(var/y = 1, y <= world.maxy, y++)
		for(var/x = 1, x <= world.maxx, x++)
			var/turf/T = locate(x, y, 1)
			turfs += T.type
			if(T.loc != last_area)
				last_area = T.loc
				zone = storage.capture_zone_descriptor(last_area)
			zones += zone
		storage.save_work_check()
	stream.checkpoint(json_encode(list(
		"version" = LIVE_HANDOFF_VERSION, "operation" = operation, "generation" = generation, "map" = map.ID,
		"maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "elevation" = map.elevation_snapshot(),
		"zones" = storage.zone_export_state["zones"], "zone_grid" = turf_grid_runs(zones), "turfs" = turf_grid_runs(turfs))))

// A part is finished: names the turfs and roofs among its entries, which the new world must
// know before anything in the part refers to them.
/datum/live_handoff_sender/proc/part_finished(datum/save_stream/stream)
	var/list/pins = storage.saving_reference_pins
	var/list/turfs = list()
	var/list/roofs = list()
	for(var/ref = last_entry + 1, ref <= pins.len, ref++)
		var/datum/D = pins[ref]
		if(isturf(D))
			var/turf/T = D
			turfs += num2text((T.y - 1) * world.maxx + T.x, 12)
			turfs += num2text(ref, 12)
		else if(istype(D, /obj/roof))
			var/obj/roof/R = D
			if(isturf(R.loc))
				roofs += list(list("x" = R.x, "y" = R.y, "entry" = num2text(ref, 12), "type" = "[R.type]", "switch" = R.switch_area, "base" = "[R.current_area_type]"))
	last_entry = pins.len
	stream.checkpoint(json_encode(list("entries" = num2text(pins.len, 12), "lists" = num2text(storage.saving_list_pins.len, 12), "turfs" = jointext(turfs, " "), "roofs" = roofs)))

// ---------- the new world ----------

// Reads entries and lists out of a stream that is still growing: a shard or block already in a
// scratch file is topped up when more of it has arrived.
/datum/level_segment_reader/stream/live
	var/entry_end = 0
	var/list_end = 0

/datum/level_segment_reader/stream/live/New(datum/save_stream/follow, generation_id, cache_limit)
	index = new_scratch_savefile()
	index["/format_version"] << 5
	index["/generation"] << generation_id
	base_path = "[index.name]"
	part_prefix = "\n"
	generation = generation_id
	limit = LIVE_HANDOFF_SCRATCH_FILES
	shards_per_file = LIVE_HANDOFF_SHARDS_PER_FILE
	stream = follow

/datum/level_segment_reader/stream/live/proc/part(kind, base, number, available)
	if(!isnum(number)) number = text2num("[number]")
	if(!isnum(number) || number < 1 || number != round(number) || number > available) throw EXCEPTION("The stream has not brought [kind == "e" ? "entry" : "list"] [number] yet")
	var/shard = round((number - 1) / 512)
	var/key = "[kind][round(shard / shards_per_file)]"
	var/savefile/S = scratch(key)
	var/list/parts = file_parts[key]
	var/have = parts["[shard]"] || shard * 512
	if(number > have)
		var/last = min(available, shard * 512 + 512)
		if(isnull(stream.import_text(S, kind == "e" ? "[base]/[shard]" : base, have + 1, last))) throw EXCEPTION("The save helper cannot send parts of a level")
		parts["[shard]"] = last
	return S

/datum/level_segment_reader/stream/live/entry_file(ref)
	return part("e", "/entries", ref, entry_end)

/datum/level_segment_reader/stream/live/list_file(id)
	return part("l", "/lists", id, list_end)

/datum/live_handoff_load
	should_save = FALSE
	var/operation
	var/map_storage/storage
	var/datum/save_stream/stream
	var/datum/level_segment_reader/stream/live/reader
	var/generation
	var/save_checked = FALSE // The host has checked the finished save (standby_finish).
	var/followed = FALSE // Every part is restored; the ordinary load may run over them.
	var/parts = 0
	var/note // The last checkpoint's note.
	var/list/rewritten = list() // Paths whose earlier value it replaced.

/datum/live_handoff_load/New(map_storage/S, operation_id)
	storage = S
	operation = operation_id

/datum/live_handoff_load/persistence_runtime_var(key)
	return (key in list("storage", "stream", "reader")) || ..()

// Takes in the next checkpoint: "C" a part, "F" the finished save, null when there is none yet.
/datum/live_handoff_load/proc/poll()
	var/reply = stream.lib_call("savestream_get", list(stream.id, "@next"))
	if(stream.failed(reply)) throw EXCEPTION("The old world's save could not be followed: [stream.last_error]")
	if(reply == "W") return null
	var/kind = copytext(reply, 1, 2)
	var/line = findtext(reply, "\n")
	var/count = text2num(copytext(reply, 2, line))
	rewritten = list()
	for(var/i = 1, i <= count, i++)
		var/end = findtext(reply, "\n", line + 1)
		rewritten += copytext(reply, line + 1, end)
		line = end
	note = copytext(reply, line + 1)
	if(kind != "C" && kind != "F") throw EXCEPTION("The old world abandoned its save")
	return kind

/datum/live_handoff_load/proc/next()
	while(TRUE)
		. = poll()
		if(.) return
		sleep(world.tick_lag)

// Waits until this handover's save has begun. A file an earlier one left names another operation.
/datum/live_handoff_load/proc/open()
	while(TRUE)
		if(fexists("[LIVE_HANDOFF_PATH].live"))
			stream = new
			if(stream.open_read("[LIVE_HANDOFF_PATH].live"))
				var/list/start = null
				try
					if(poll() == "C") start = json_decode(note)
				catch
					start = null
				if(islist(start) && start["operation"] == operation) return start
				stream.close()
			stream = null
		sleep(2)

/datum/live_handoff_load/proc/zone_grid(list/encoded)
	var/list/ids = encoded["types"]
	var/list/runs = encoded["runs"]
	var/list/grid = list()
	for(var/i = 1, i <= runs.len, i += 2)
		var/id = ids[runs[i]]
		if(!storage.validated_zones[id]) throw EXCEPTION("The old world's layout names an unknown zone")
		for(var/n = 1, n <= runs[i + 1], n++) grid += id
	if(grid.len != world.maxx * world.maxy) throw EXCEPTION("The old world's zones do not cover this map")
	return grid

// Readies the map as a load does before its first object: zones, turf types, cleared contents.
/datum/live_handoff_load/proc/prepare(datum/persistence_world_operation/P, list/start)
	if(start["version"] != LIVE_HANDOFF_VERSION || start["map"] != map.ID || start["maxx"] != world.maxx || start["maxy"] != world.maxy || start["maxz"] != world.maxz || !islist(start["zones"]))
		throw EXCEPTION("The old world's layout does not fit this one")
	generation = start["generation"]
	var/list/turfs = decode_turf_grid_runs(start["turfs"])
	if(!turfs) throw EXCEPTION("The old world has turfs this build does not know")
	storage.clear_saved_roof_areas()
	storage.clear_saved_zones()
	for(var/list/zone in start["zones"])
		if(!ispath(text2path(zone["type"]), /area)) throw EXCEPTION("The old world has a zone this build does not know: [zone["type"]]")
		durable_metadata_validate_fields(zone["fields"], persistence_zone_schema())
		storage.validated_zones[zone["id"]] = zone
	storage.validated_zone_grid = zone_grid(start["zone_grid"])
	storage.validate_current_zone_identities()
	storage.validated_zone_state = list("schema" = 2, "zones" = start["zones"])

	P.mutation_started = TRUE
	P.diagnostic_phase = "restore"
	if(P.restart_transaction) P.restart_transaction.import_started = TRUE
	map.restore_elevation_snapshot(start, world.maxx, world.maxy, world.maxz)
	storage.begin_zone_restore(P)
	storage.reset_player_restoration()
	storage.stop_durable_timers()
	invalidate_persistence_area_snapshots()
	storage.ClearMap()
	P.zone_restore.clearing_old_world = FALSE
	set_floor_icon_updates_deferred(TRUE)
	var/cell = 0
	for(var/y = 1, y <= world.maxy, y++)
		for(var/x = 1, x <= world.maxx, x++)
			var/turf/T = locate(x, y, 1)
			var/type = turfs[++cell]
			if(T.type != type) T.ChangeTurf(type, FALSE, FALSE)
		TICK_CHECK
	storage.materialize_saved_roof_areas()
	storage.restoring_roof_areas = TRUE // each part names its own roofs
	storage.loading_z = 1
	storage.existing_references = alist()
	storage.all_loaded = list()
	storage.loaded_lists = alist()
	storage.saved_turfs = alist()
	storage.begin_level_link_import()
	reader = new(stream, generation)
	storage.drop_segment_reader()
	storage.segment_reader = reader

/datum/live_handoff_load/proc/restore_part()
	var/list/part = json_decode(note)
	reader.entry_end = text2num(part["entries"])
	reader.list_end = text2num(part["lists"])
	for(var/list/roof in part["roofs"])
		storage.prepare_zone_roof(null, roof["x"], roof["y"], 1, roof["entry"], text2path(roof["type"]), roof["switch"], text2path(roof["base"]))
	var/list/turfs = length(part["turfs"]) ? splittext(part["turfs"], " ") : list()
	for(var/i = 1, i <= turfs.len, i += 2)
		var/cell = text2num(turfs[i]) - 1
		storage.saved_turfs["[text2num(turfs[i + 1])]"] = locate(cell % world.maxx + 1, round(cell / world.maxx) + 1, 1)
	for(var/i = 2, i <= turfs.len, i += 2)
		var/ref = text2num(turfs[i])
		storage.Load_Entry(reader.index, ref, storage.saved_turfs["[ref]"])
		TICK_CHECK
	storage.drain_deferred_load_entries()
	restore_late_contents()
	parts++

// What moved while the level was captured is added at the end to the contents of turfs that
// are already here.
/datum/live_handoff_load/proc/restore_late_contents()
	for(var/path in rewritten)
		var/list/names = splittext(path, "/") // "", entries, shard, entry, field
		if(names.len != 5 || names[2] != "entries" || names[5] != "content") continue
		var/atom/holder = storage.existing_references["[text2num(names[4])]"]
		if(!isturf(holder)) throw EXCEPTION("A saved holder that is no turf was written twice")
		for(var/ref in storage.saved_content_refs(stream.get(path), 3))
			var/atom/movable/thing = storage.existing_references["[ref]"]
			if(!thing || thing.loc != holder) storage.Load_Entry(reader.index, ref, null, holder)
		storage.drain_deferred_load_entries()

/datum/live_handoff_load/proc/follow(datum/persistence_world_operation/P)
	var/list/start = open()
	var/started = world.timeofday
	prepare(P, start)
	started = persistence_load_phase_log("readying the map for the old world's save", started)
	while(next() != "F")
		restore_part()
	started = persistence_load_phase_log("[parts] parts while the old world saved", started)
	storage.segment_reader = null
	reader.close()
	reader = null
	stream = null
	while(!save_checked)
		sleep(world.tick_lag)
	followed = TRUE
	storage.load_followed_save = TRUE
	persistence_load_phase_log("waiting for the finished save", started)

// For the host's status: how far the load has come.
/datum/live_handoff_load/proc/progress()
	return followed ? "checked" : (stream || !generation ? "parts:[parts]" : "waiting")

/datum/live_handoff_load/proc/close()
	if(reader) reader.close()
	else if(stream) stream.close()
	if(storage.segment_reader == reader) storage.segment_reader = null
	reader = null
	stream = null

// The finished files are now checked as in any load. The check replaces the layout with what
// the files say, and starts from no zones: the ones made here are put back under it, and must
// be the same ones.
/map_storage/proc/live_check_finished_save(list/expected_intent, datum/persistence_world_operation/P)
	var/list/zones = restored_zones
	var/datum/persistence_zone_restore/staging = P.zone_restore
	P.zone_restore = null
	. = prepare_saved_dimensions(expected_intent, P) && validate_world_save()
	P.zone_restore = staging
	restored_zones = zones
	if(!.) return
	var/list/round_state = read_round_state()
	if(round_state["generation"] != live_load.generation) throw EXCEPTION("The finished save is not the one that was followed")
	if(validated_zones.len != zones.len) throw EXCEPTION("The old world's zones changed while it saved")
	for(var/id in validated_zones)
		if(!zones[id]) throw EXCEPTION("The old world's zones changed while it saved")
	restoring_roof_areas = !!validated_roof_areas.len
	if(durable_import)
		for(var/key in durable_import.entry_targets)
			var/datum/thing = existing_references[copytext(key, findtext(key, ":") + 1)]
			if(thing) durable_import.accept_entry(1, copytext(key, findtext(key, ":") + 1), thing)

#undef LIVE_HANDOFF_VERSION
#undef LIVE_HANDOFF_PATH
#undef LIVE_HANDOFF_SCRATCH_FILES
#undef LIVE_HANDOFF_SHARDS_PER_FILE
