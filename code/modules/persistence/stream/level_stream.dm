// Stream-backed levels (level format 5).
//
// A format-5 level is a small index savefile, map_saves/<z>.sav, plus one
// stream file, map_saves/<z>.stream.sav, written and read by the 64-bit
// helper in tools/savestream. The index holds what a format-4 index holds
// (turf grid, zone capture, header); every entry and list lives in the
// stream. Dream Daemon only ever holds one small scratch savefile at a time
// on save and a few on load, so the level's savefile tree (about 6x the file
// size, never returned to the OS) is never built in the 32-bit process.
//
// It reuses the format-4 seams: the save writes each segment into a scratch
// savefile and hands it to the helper when the segment closes, and the
// reader materialises one entry shard (512 entries) or list block (512 lists)
// on demand behind level_entry_file()/level_list_file(), each with a single
// helper request rendered as savefile text and one native ImportText(). Without the shim and helper
// (no call_ext, or the files are missing) saves stay on /savefile levels.

// Most scratch savefiles a normal-memory stream load keeps open at once. Each
// is a temporary file in the BYOND cache; the Windows C runtime allows 512
// open files per process, which the whole world shares.
#define PERSISTENCE_STREAM_SCRATCH_FILE_CAP 96
// Entry shards (or list blocks) a normal-memory load imports into one scratch
// file, so the cache keeps more of a level without holding more files open.
#define PERSISTENCE_STREAM_SHARDS_PER_FILE 4
// Entries or lists read one at a time before their shard or block is unpacked.
#define PERSISTENCE_STREAM_SINGLE_READS 8

/map_storage
	var/stream_level_saves_state = null // TRUE/FALSE once probed this boot.
	var/stream_level_saves_override = null // TRUE/FALSE pins the choice for admins and fixtures.
	var/last_stream_level_plan

/map_storage/stream_level_writer_type()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// The human spatial prototype reads level files directly; keep it on format 3.
	last_stream_level_plan = "off (human spatial prototype)"
	return null
#else
	if(!isnull(stream_level_saves_override))
		last_stream_level_plan = stream_level_saves_override ? "on (override)" : "off (override)"
		return stream_level_saves_override ? /datum/level_segment_writer/stream : null
	var/datum/settings = ("config" in global.vars) ? global.vars["config"] : null
	if(settings && ("persistence_stream_saves" in settings.vars) && !settings.vars["persistence_stream_saves"])
		last_stream_level_plan = "off (PERSISTENCE_NO_STREAM_SAVES)"
		return null
	if(isnull(stream_level_saves_state))
		var/datum/save_stream/probe = new
		stream_level_saves_state = probe.probe()
		last_stream_level_plan = stream_level_saves_state ? "on" : "off ([probe.last_error])"
		world.log << "Stream level saves: [last_stream_level_plan]."
		persistence_game_log("Stream level saves: [last_stream_level_plan].")
	return stream_level_saves_state ? /datum/level_segment_writer/stream : null
#endif

/map_storage/new_stream_level_reader(savefile/F, cache_limit)
	return new /datum/level_segment_reader/stream(F, cache_limit)

/map_storage/stream_level_entries(datum/level_segment_reader/R)
	var/datum/level_segment_reader/stream/S = R
	return S.entry_refs()

/map_storage/stream_level_preflight(savefile/F, expected_generation = null)
	if(F["/format_version"] != 5) return null
	var/datum/level_segment_reader/R = level_segments(F)
	if(!istype(R, /datum/level_segment_reader/stream)) return null
	var/datum/level_segment_reader/stream/S = R
	return S.preflight(expected_generation)

// map_saves/2.sav -> map_saves/2.stream.sav, beside its index like segments.
/proc/level_stream_path(index_path)
	index_path = "[index_path]"
	if(copytext(index_path, max(1, length(index_path) - 3)) != ".sav") throw EXCEPTION("Stream level index has no .sav name")
	return "[copytext(index_path, 1, length(index_path) - 3)].stream.sav"

/proc/level_stream_name(index_path)
	var/path = level_stream_path(index_path)
	var/cut = findlasttext(path, "/")
	return cut ? copytext(path, cut + 1) : path

// A level's stream yields between the pieces of a split subtree, like the
// drain does between subtrees. A moving-save chunk must finish within its tick.
/datum/save_stream/level
	var/map_storage/storage

/datum/save_stream/level/between_pieces()
	if(storage && !storage.moving_save_chunk) storage.save_work_check()

// Only between tiles and at the end of a level (waits): a read-back in the
// middle of an entry must answer at once.
/datum/save_stream/level/var/waits = FALSE

/datum/save_stream/level/may_wait()
	return waits && storage && !storage.moving_save_chunk && helper_can_wait()

/datum/save_stream/level/disk_wait()
	storage.save_disk_wait()

// Told of each part of a level as it is saved, while a handover's new world follows the save
// (live_handoff.dm).
/datum/level_part_sender
	should_save = FALSE

/datum/level_part_sender/proc/begin(datum/save_stream/stream, generation)
	return

/datum/level_part_sender/proc/part_finished(datum/save_stream/stream)
	return

/map_storage/var/tmp/datum/level_part_sender/live_sender

/datum/level_segment_writer/stream
	var/datum/save_stream/level/stream
	var/stream_path
	var/list/late_loaded = list()
	var/drained = 0
	// Largest scratch segment of this level, for the save log: entries plus
	// lists, and the first entry it holds.
	var/largest_nodes = 0
	var/largest_start
	var/first_entry = 0

/datum/level_segment_writer/stream/New(map_storage/storage, savefile/F, path, level, generation_id, segment_budget)
	stream_path = level_stream_path(path)
	if(fexists(stream_path) && !fdel(stream_path)) throw EXCEPTION("Could not replace level stream [stream_path]")
	if(fexists("[stream_path].tmp")) fdel("[stream_path].tmp")
	stream = new
	stream.storage = storage
	if(!stream.open_write(stream_path)) throw EXCEPTION("Could not start level stream [stream_path]: [stream.last_error]")
	if(copytext(path, 1, 11) == "map_saves/")
		var/backup_stream = "map_backups/[level_stream_name(path)]"
		if(fexists(backup_stream) && stream.helper_can_seed_blobs())
			stream.seed_blobs(backup_stream)
	stream.put("/generation", generation_id)
	stream.put("/level", level)
	if(storage.start_native_fields(stream))
		stream.native_writes = TRUE
		storage.saving_native = text2num(stream.id)
		storage.start_native_things()
	..()
	if(storage.live_sender) storage.live_sender.begin(stream, generation_id)

/datum/level_segment_writer/stream/open_next()
	close_current()
	number++
	current = new_scratch_savefile()
	current["/format_version"] << 3
	// The exporter notes nodes whose value does not survive savefile text while this segment is open.
	owner.saving_stream_native_paths = list()
	start_nodes = owner.saving_reference_pins.len + owner.saving_list_pins.len
	first_entry = owner.saving_reference_pins.len + 1

/datum/level_segment_writer/stream/close_current()
	if(!current) return
	entry_last += owner.saving_reference_pins.len
	list_last += owner.saving_list_pins.len
	var/nodes = owner.saving_reference_pins.len + owner.saving_list_pins.len - start_nodes
	if(nodes > largest_nodes)
		largest_nodes = nodes
		largest_start = describe_segment_start()
	drain(current, owner.saving_stream_native_paths)
	owner.saving_stream_native_paths = null
	current = null
	if(owner.live_sender) owner.live_sender.part_finished(stream)

// What the open segment starts with: a segment only rotates between tiles
// and roster members, so one far past the budget is a single connected group.
/datum/level_segment_writer/stream/proc/describe_segment_start()
	if(first_entry < 1 || first_entry > owner.saving_reference_pins.len) return "no entry"
	var/datum/D = owner.saving_reference_pins[first_entry]
	if(!D) return "a deleted entry"
	var/atom/A = D
	if(istype(A) && A.z) return "[A.type] at [A.x],[A.y],[A.z]"
	return "[D.type]"

// Hands every node of a scratch segment to the helper. The helper keeps the
// last value written to a path, so a late rewrite of a node replaces it.
//
// Each top-level subtree goes as one piece of BYOND savefile text
// (ExportText), which the helper parses natively: one call per subtree
// instead of a cd, directory copy, read, encode and put per node, which cost
// about a third of a level's save. The text drops text macros such as
// \improper (rare: a few dozen names on a Gaia level) and renders infinities
// and resources in forms the helper does not take, so the nodes the exporter
// noted while the segment was open (persistence_stream_text_unsafe) are
// rewritten natively after the text; the helper keeps the last value written
// to a path. Finite numbers are rendered at full precision, strings escaped,
// and type paths and lists in the syntax the converter path (put_text) has
// always used.
/datum/level_segment_writer/stream/proc/drain(savefile/S, list/native_paths)
	stream.waits = TRUE
	S.cd = "/"
	var/list/top = S.dir.Copy()
	for(var/key in top)
		if(key == "format_version") continue
		// Splits a subtree whose text would pass 2^24 bytes (save_stream.dm).
		if(!stream.put_savefile_text(S, "/[key]")) throw EXCEPTION("Stream save of level [z] failed: [stream.last_error]")
		if(!owner.moving_save_chunk) owner.save_work_check()
	for(var/path in native_paths)
		if(!stream.put(path, native_paths[path])) throw EXCEPTION("Stream save of level [z] failed: [stream.last_error]")
	S.cd = "/"
	if(!stream.flush()) throw EXCEPTION("Stream save of level [z] failed: [stream.last_error]")
	stream.waits = FALSE

// Node-by-node drain (the previous path): kept for the converter and tests.
/datum/level_segment_writer/stream/proc/drain_nodes(savefile/S)
	S.cd = "/"
	var/list/top = S.dir.Copy()
	for(var/key in top)
		if(key == "format_version") continue
		drain_node(S, "/[key]")
	S.cd = "/"
	if(!stream.flush()) throw EXCEPTION("Stream save of level [z] failed: [stream.last_error]")

/datum/level_segment_writer/stream/proc/drain_node(savefile/S, path)
	S.cd = path
	var/list/children = S.dir.Copy()
	var/value = S[path]
	if(!isnull(value) || !children.len)
		if(!stream.put(path, value)) throw EXCEPTION("Stream save of level [z] failed: [stream.last_error]")
		if(++drained % 256 == 0 && !owner.moving_save_chunk) owner.save_work_check()
	for(var/child in children)
		drain_node(S, "[path]/[child]")

// The only late writes (roster drain, animal sweep) append to a saved turf's
// content. Bring that one node back from the stream into a scratch file.
/datum/level_segment_writer/stream/file_for_entry(ref)
	if(!isnum(ref)) ref = text2num("[ref]")
	var/closed = entry_last.len ? entry_last[entry_last.len] : 0
	if(!isnum(ref) || ref < 1) throw EXCEPTION("Invalid saved entry for a level segment")
	if(ref > closed) return current
	if(!late_file)
		late_file = new_scratch_savefile()
		late_file["/format_version"] << 3
	var/key = "[ref]"
	if(!late_loaded[key])
		late_loaded[key] = TRUE
		var/path = "[owner.entry_path(late_file, ref)]/content"
		var/value = stream.get(path)
		if(stream.found) late_file[path] << value
	return late_file

/datum/level_segment_writer/stream/finish()
	close_current()
	if(late_file)
		drain(late_file, list()) // Late writes rewrite content lists: no text.
		if(owner.live_sender) owner.live_sender.part_finished(stream)
	late_file = null
	late_loaded = list()
	stream.waits = TRUE
	owner.saving_native = null
	var/list/summary = stream.finish()
	var/error = stream.last_error
	stream = null
	if(!summary || !summary["published"])
		throw EXCEPTION("Stream save of level [z] was not published: [error ? error : json_encode(summary)]")
	index["/stream/file"] << level_stream_name(index_path)
	index["/stream/nodes"] << summary["nodes"]
	index["/stream/bytes"] << summary["bytes"]
	var/blob_note = ""
	if(isnum(summary["blob_reused"]) && summary["blob_reused"] > 0)
		blob_note = ", [summary["blob_reused"]] blobs reused ([summary["blob_reused_bytes"]] bytes)"
	var/report = "Stream level [z]: [number] segments, largest [largest_nodes] entries and lists (budget [budget]) starting with [largest_start ? largest_start : "nothing"]; [summary["nodes"]] nodes, [summary["bytes"]] bytes[blob_note]."
	world.log << report
	persistence_game_log(report)

/datum/level_segment_writer/stream/abort()
	owner.saving_native = null
	if(stream) stream.abort()
	stream = null
	current = null
	late_file = null
	owner.saving_stream_native_paths = null

/datum/level_segment_reader/stream
	format_version = 5
	var/datum/save_stream/stream
	var/list/scratch_names = list()
	var/list/list_filled = list()
	var/shards_per_file = 1
	var/tmp/part_needs_import = FALSE // Set by part_file(): the part is not in its file yet.
	var/list/file_parts = list() // Cache key -> shards/blocks already imported into that file.
	// TRUE while the library restores entries itself: the few left to DM are
	// read on their own instead of with the 512 around them.
	var/tmp/one_by_one = FALSE
	// Shard or block -> how often one node of it was read on its own. Most of
	// a load comes through the library, and what is left needs a node here and
	// there: the 512 around it take some ten milliseconds to unpack.
	var/tmp/list/read_alone = list()
	var/tmp/last_entry_shard = -1
	var/tmp/savefile/last_entry_file

/datum/level_segment_reader/stream/New(savefile/F, cache_limit)
	index = F
	base_path = "[F.name]"
	part_prefix = "\n" // No segment files: scratch files are matched by name.
	generation = F["/generation"]
	if(isnum(cache_limit) && cache_limit >= 1) limit = cache_limit
	// Entry shards and list blocks share the cache; both are small (a few
	// hundred KB of savefile tree each), and a refill re-reads a whole block.
	limit = max(8, limit * 4)
	// A normal-memory load keeps most of a level: with 24 files, Gaia's 572
	// shards and blocks were imported 3050 times across the preflight walk
	// and the load. Low-memory plans keep the small cache.
	// Each scratch file is a temporary savefile held open in the BYOND cache,
	// and evicted ones stay open while an entry frame still holds them. 256
	// went past the Windows C runtime's 512 open-file limit on Gaia: the
	// preflight failed with errno 24 and the world came up without its save.
	// Load time flattens past about 128 files (24: 748 s, 128: 584 s, 256: 559 s
	// on a Gaia copy); 96 keeps most of that gain well clear of the limit.
	// 6 is PERSISTENCE_SEGMENT_CACHE_NORMAL (loading.dm, undefined here).
	// Grouping shards keeps the file count at the cap while about four times
	// as many shards stay resident (Gaia: imports fall toward one per shard).
	if(isnum(cache_limit) && cache_limit >= 6)
		limit = PERSISTENCE_STREAM_SCRATCH_FILE_CAP
		shards_per_file = PERSISTENCE_STREAM_SHARDS_PER_FILE
	var/path = level_stream_path(base_path)
	if(F["/stream/file"] != level_stream_name(base_path)) throw EXCEPTION("Stream level index does not name [path]")
	if(!fexists(path)) throw EXCEPTION("Missing level stream [path]")
	stream = new
	if(!stream.open_read(path)) throw EXCEPTION("Could not read level stream [path]: [stream.last_error]")
	if(stream.get("/generation") != generation) throw EXCEPTION("Level stream [path] belongs to another generation")

/datum/level_segment_reader/stream/Del()
	close()
	..()

/datum/level_segment_reader/stream/close()
	if(stream) stream.close()
	stream = null
	scratch_names = list()
	file_parts = list()
	last_entry_shard = -1
	last_entry_file = null
	..()

/datum/level_segment_reader/stream/owns_file(savefile/F)
	return F && scratch_names["[F.name]"]

/datum/level_segment_reader/stream/proc/scratch(key)
	var/savefile/S = open_files[key]
	if(S)
		if(!open_order.len || open_order[open_order.len] != key)
			open_order -= key
			open_order += key
		return S
	S = new_scratch_savefile()
	S["/format_version"] << 3
	S["/generation"] << generation
	scratch_names["[S.name]"] = TRUE
	open_files[key] = S
	file_parts[key] = list()
	open_order += key
	while(open_order.len > limit)
		var/oldest = open_order[1]
		open_order.Cut(1, 2)
		if(last_entry_file && open_files[oldest] == last_entry_file)
			last_entry_shard = -1
			last_entry_file = null
		// Keep the evicted file's name: an entry frame may still hold it and
		// must keep routing its list lookups through this reader.
		open_files -= oldest
		file_parts -= oldest
	return S

// The cached file for shard/block number part of kind ("e" or "l"), and
// whether that part still has to be imported into it.
/datum/level_segment_reader/stream/proc/part_file(kind, part)
	var/key = "[kind][round(part / shards_per_file)]"
	var/savefile/S = scratch(key)
	var/list/parts = file_parts[key]
	var/part_key = "[part]"
	part_needs_import = !parts[part_key]
	parts[part_key] = TRUE
	return S

/datum/level_segment_reader/stream/proc/fill(savefile/S, path, batch_size)
	if(!stream) throw EXCEPTION("Level stream [base_path] is closed")
	var/list/nodes = stream.subtree(path, batch_size)
	for(var/i = 1, i <= nodes.len, i += 2)
		S[nodes[i]] << nodes[i + 1]
	return nodes.len / 2

// A scratch file that holds child number of base and all below it.
/datum/level_segment_reader/stream/proc/one_node(base, number)
	var/savefile/S = scratch("n")
	var/path = "[base]/[num2text(number, 12)]"
	if(list_filled[path] != "[S.name]")
		list_filled[path] = "[S.name]"
		if(isnull(stream.import_text(S, base, number, number)))
			fill(S, path, 8)
	return S

// TRUE for the first few reads of a shard ("e") or block ("l") that isn't unpacked.
/datum/level_segment_reader/stream/proc/reads_alone(kind, part)
	if(one_by_one) return TRUE
	if(!stream || !stream.text_supported) return FALSE
	var/list/parts = file_parts["[kind][round(part / shards_per_file)]"]
	if(parts && parts["[part]"]) return FALSE
	return ++read_alone["[kind][part]"] <= PERSISTENCE_STREAM_SINGLE_READS

/datum/level_segment_reader/stream/entry_file(ref)
	if(!isnum(ref)) ref = text2num("[ref]")
	if(!isnum(ref) || ref < 1 || ref != round(ref)) throw EXCEPTION("Invalid saved entry [ref]")
	var/shard = round((ref - 1) / 512)
	if(shard == last_entry_shard && last_entry_file && !one_by_one)
		return last_entry_file
	if(reads_alone("e", shard))
		return one_node("/entries/[shard]", ref)
	var/savefile/S = part_file("e", shard)
	if(!part_needs_import)
		last_entry_shard = shard
		last_entry_file = S
		return S
	if(isnull(stream.import_text(S, "/entries/[shard]")))
		fill(S, "/entries/[shard]", 256)
	last_entry_shard = shard
	last_entry_file = S
	return S

/datum/level_segment_reader/stream/list_file(id)
	if(!isnum(id)) id = text2num("[id]")
	if(!isnum(id) || id < 1 || id != round(id)) throw EXCEPTION("Invalid saved list [id]")
	var/block = round((id - 1) / 512)
	if(reads_alone("l", block))
		return one_node("/lists", id)
	if(stream && stream.text_supported)
		var/savefile/B = part_file("l", block)
		if(!part_needs_import) return B
		// The whole block in one request: lists of one block are read together.
		if(!isnull(stream.import_text(B, "/lists", block * 512 + 1, block * 512 + 512))) return B
		// The helper predates text requests: fill this list on its own below.
	var/savefile/S = scratch("l[round(block / shards_per_file)]")
	var/filled_key = "[id]"
	if(list_filled[filled_key] != "[S.name]")
		list_filled[filled_key] = "[S.name]"
		fill(S, "/lists/[id]", 8)
	return S

/datum/level_segment_reader/stream/proc/preflight(expected_generation = null, deep = TRUE)
	if(!stream) return null
	return stream.preflight(expected_generation, deep)

/datum/level_segment_reader/stream/proc/entry_refs()
	if(!stream) throw EXCEPTION("Level stream [base_path] is closed")
	var/list/refs = list()
	for(var/shard in stream.dir("/entries"))
		var/shard_number = text2num(shard)
		for(var/ref in stream.dir("/entries/[shard]"))
			var/value = text2num(ref)
			if(!isnum(value) || value < 1 || round((value - 1) / 512) != shard_number) throw EXCEPTION("Saved entry [ref] is outside its shard")
			refs += ref
		TICK_CHECK
	return refs
