// Stream save sessions. World saves write level entries and lists through
// this (level_stream.dm) when the shim and helper sit beside the .dmb.
//
// A /datum/save_stream writes or reads the same logical path -> value tree a
// level /savefile holds, but through tools/savestream: a 32-bit call_ext shim
// forwards batches to a 64-bit helper process that owns the file, its index and
// structural validation. Dream Daemon never builds the savefile tree, which
// BYOND keeps resident at about 6x the file size and never returns to the OS.
//
//   var/datum/save_stream/S = new
//   if(!S.open_write("map_saves/2.stream")) CRASH(S.last_error)
//   S.put("/entries/0/1/type", /turf/floor/grass)   // absolute paths only
//   var/list/summary = S.finish()                    // helper JSON, decoded
//
//   S.open_read("map_saves/2.stream"); S.get(path); S.dir(path); S.close()
//
// Values with no native token (icons, sounds, appearances) are encoded as
// BYOND savefile text through a scratch savefile, so they round trip exactly as
// a savefile would store them. See tools/savestream/README.md.
// Scratch savefiles. An anonymous /savefile lives in BYOND's per-user cache,
// which every Dream Daemon on the host shares. Two regions loading at once can
// pick the same cache file there, and Windows then refuses it ("file is in
// use"), stopping the load. On Windows each world uses its own folder under
// data/scratch-saves instead. Files nothing else references any more are
// closed and deleted as new ones are made and a few seconds after a stream
// closes (deleting a file BYOND still has open erases the live savefile), and
// folders from runs over a day old go at the first use. The one-node value
// files and their templates live in the same folder, so a world that dies
// mid-save leaves them where the day-old sweep finds them, not in the world's
// root folder.
// Private names new_scratch_savefile() tries before the shared cache.
#define PERSISTENCE_SCRATCH_OPEN_ATTEMPTS 8
var/global/persistence_scratch_run
var/global/persistence_scratch_base
var/global/persistence_scratch_serial = 0
var/global/list/persistence_scratch_files = list()
var/global/persistence_scratch_sweep_pending

// Normalizes an opt-in PERSISTENCE_SCRATCH_DIR value to an absolute directory
// path ending in "/", or returns null when relative, containing "..", or
// holding invalid path characters.
/proc/persistence_normalize_scratch_dir(raw)
	if(!istext(raw)) return null
	var/path = trim(raw)
	if(!length(path)) return null
	if(findtext(path, "..")) return null
	for(var/i = 1, i <= length(path), i++)
		if(text2ascii(path, i) < 32) return null
	for(var/bad in list("\"", "*", "?", "<", ">", "|"))
		if(findtext(path, bad)) return null
	path = replacetext(path, "\\", "/")
	var/drive = FALSE
	if(length(path) >= 3 && copytext(path, 2, 3) == ":" && copytext(path, 3, 4) == "/")
		var/letter = text2ascii(copytext(path, 1, 2))
		if((letter >= 65 && letter <= 90) || (letter >= 97 && letter <= 122))
			drive = TRUE
	var/posix = (copytext(path, 1, 2) == "/" && copytext(path, 1, 3) != "//")
	if(!drive && !posix) return null
	while(length(path) > 1 && copytext(path, length(path)) == "/")
		if(drive && length(path) == 3) break
		path = copytext(path, 1, length(path))
	if(copytext(path, length(path)) != "/") path += "/"
	return path

// Base folder holding per-run scratch savefile directories, ending in "/".
/proc/persistence_scratch_root()
	if(persistence_scratch_base) return persistence_scratch_base
	var/default_root = "data/scratch-saves/"
	var/datum/settings = ("config" in global.vars) ? global.vars["config"] : null
	var/configured = (settings && ("persistence_scratch_dir" in settings.vars)) ? settings.vars["persistence_scratch_dir"] : null
	if(!configured)
		persistence_scratch_base = default_root
		return persistence_scratch_base
	var/normalized = persistence_normalize_scratch_dir(configured)
	if(!normalized)
		world.log << "PERSISTENCE_SCRATCH_DIR '[configured]' rejected (must be an absolute path without '..'); using [default_root]."
		persistence_scratch_base = default_root
		return persistence_scratch_base
	var/probe_path = "[normalized].civ13_scratch_probe_[world.port]_[rand(100000, 999999)]"
	var/writable = FALSE
	try
		if(fexists(probe_path)) fdel(probe_path)
		if(text2file("ok", probe_path) && fexists(probe_path))
			writable = TRUE
			fdel(probe_path)
	catch(var/exception/probe_error)
		world.log << "PERSISTENCE_SCRATCH_DIR '[normalized]' is not writable ([probe_error]); using [default_root]."
		writable = FALSE
	if(!writable)
		world.log << "PERSISTENCE_SCRATCH_DIR '[normalized]' is not writable; using [default_root]."
		persistence_scratch_base = default_root
		return persistence_scratch_base
	persistence_scratch_base = normalized
	return persistence_scratch_base

// This world's scratch folder, ending in "/".
/proc/persistence_scratch_dir()
	if(!persistence_scratch_run)
		sweep_old_scratch_runs()
		persistence_scratch_run = "[num2text(world.realtime, 12)]-[world.port]-[rand(100000, 999999)]"
	return "[persistence_scratch_root()][persistence_scratch_run]/"

/proc/new_scratch_savefile()
	if(world.system_type != MS_WINDOWS) return new /savefile
	var/base_dir = persistence_scratch_dir()
	var/use_default = (base_dir == "data/scratch-saves/[persistence_scratch_run]/")
	if(!(persistence_scratch_serial % 32)) sweep_released_scratch_savefiles()
	// Windows can still refuse a brand-new file ("file is in use": a scanner
	// holding it, or BYOND's temporary copy colliding in the shared cache).
	// That stopped Gaia's load at 00:36 and 09:07 on 2026-11-14, so a refused
	// name is skipped for the next one instead of failing the load.
	for(var/attempt = 1, attempt <= PERSISTENCE_SCRATCH_OPEN_ATTEMPTS, attempt++)
		var/path = use_default ? "data/scratch-saves/[persistence_scratch_run]/[++persistence_scratch_serial].sav" : "[base_dir][++persistence_scratch_serial].sav"
		if(fexists(path)) fdel(path)
		try
			var/savefile/S = new(path)
			persistence_scratch_files[S] = path
			return S
		catch(var/exception/error)
			world.log << "Scratch savefile [path] could not be opened ([error]); trying another name."
			// On BYOND 516.1694 a failed new(path) leaks its LockEntry keyed
			// on the freed FILE*, so retrying immediately in the same tick
			// reuses that FILE* against the old locked .lk file.
			sleep(2)
	// Every private name was refused: the shared cache beats a failed load.
	world.log << "Scratch savefiles: [PERSISTENCE_SCRATCH_OPEN_ATTEMPTS] private names refused; using the BYOND cache."
	return new /savefile

/proc/sweep_released_scratch_savefiles()
	// A file only this list holds counts the same as an unreferenced datum
	// held the same way.
	var/list/probe = list(new /datum)
	var/unused
	for(var/datum/D in probe)
		unused = refcount(D)
	var/list/released = list()
	for(var/savefile/F in persistence_scratch_files)
		if(refcount(F) <= unused) released += F
	for(var/savefile/F in released)
		var/path = persistence_scratch_files[F]
		persistence_scratch_files -= F
		del(F)
		fdel(path)

// A load or save ends without making another scratch file, so the files of its
// last level stayed on disk until the next save (Gaia 2026-12-15: 142 files,
// 689 MB). Streams call this when they close; the sweep waits until the caller
// has let go of the stream and its files.
/proc/sweep_released_scratch_savefiles_soon()
	set waitfor = FALSE
	if(persistence_scratch_sweep_pending) return
	persistence_scratch_sweep_pending = TRUE
	sleep(50)
	persistence_scratch_sweep_pending = FALSE
	sweep_released_scratch_savefiles()

/proc/sweep_old_scratch_runs()
	var/root = persistence_scratch_root()
	var/oldest = world.realtime - 864000
	for(var/run in flist(root))
		var/started = text2num(copytext(run, 1, findtext(run, "-")))
		if(isnum(started) && started < oldest) fdel("[root][run]")

/datum/save_stream
	var/lib
	var/helper
	var/id
	var/mode
	var/last_error
	var/list/batch = list()
	// Finished call_ext arguments for the next write: joined plain tokens and,
	// on their own, tokens holding text macros (see encode()).
	var/list/segments = list()
	var/batch_bytes = 0
	var/encoded_macros = FALSE
	var/batch_limit = 262144
	var/records = 0
	var/value_files = 0
	var/savefile/scratch
	// The library holds records of its own for the next write (put with its byond: exports).
	var/native_writes = FALSE

/datum/save_stream/New(lib_path, helper_path)
	..()
	lib = lib_path || (world.system_type == MS_WINDOWS ? "savestream.dll" : "./libsavestream.so")
	// The shim resolves relative helper and file paths against its own directory.
	helper = helper_path || (world.system_type == MS_WINDOWS ? "savestream_helper.exe" : "savestream_helper")

/datum/save_stream/Destroy()
	close()
	scratch = null
	return ..()

// A dropped handle must not leave its helper running: the helper holds the
// file open, and Windows cannot replace an open file at the next save.
/datum/save_stream/Del()
	if(id) abort()
	..()

/datum/save_stream/proc/available()
	if(!fexists(lib) || !fexists(helper))
		last_error = "stream save library or helper is missing"
		return FALSE
	return TRUE

// TRUE when the library loads and answers; needs call_ext (a trusted daemon).
/datum/save_stream/proc/probe()
	if(!available()) return FALSE
	var/reply = lib_call("savestream_version", list())
	if(failed(reply)) return FALSE
	if(!length(reply))
		last_error = "stream save library gave no version"
		return FALSE
	return TRUE

/datum/save_stream/proc/lib_call(fn, list/arguments)
	try
		return call_ext(lib, fn)(arglist(arguments))
	catch(var/exception/error)
		last_error = "call_ext [fn] failed: [error]"
		return "ERR:[last_error]"

/datum/save_stream/proc/failed(reply)
	if(!istext(reply) || copytext(reply, 1, 5) == "ERR:")
		last_error = istext(reply) ? copytext(reply, 5) : "no reply"
		return TRUE
	return FALSE

/datum/save_stream/proc/open_session(new_mode, file)
	if(id)
		last_error = "session already open"
		return FALSE
	if(!available()) return FALSE
	var/reply = lib_call("savestream_open", list(new_mode, "[file]", helper))
	if(failed(reply)) return FALSE
	id = reply
	mode = new_mode
	records = 0
	return TRUE

/datum/save_stream/proc/open_write(file)
	return open_session("write", file)

/datum/save_stream/proc/open_read(file)
	return open_session("read", file)

/datum/save_stream/proc/put(path, value)
	if(mode != "write") CRASH("save stream is not writing")
	encoded_macros = FALSE
	var/token = "W[num2text(length(path), 12)]:[path]" + encode(value)
	batch_bytes += length(token)
	records++
	if(encoded_macros)
		// jointext() would drop the macros: send this token unjoined.
		if(batch.len)
			segments += jointext(batch, "")
			batch.Cut()
		segments += token
	else
		batch += token
	if(batch_bytes >= batch_limit) return flush()
	return TRUE

// Largest savefile text sent as one T token. DM numbers are 32-bit floats,
// exact only up to 2^24: past that, length() rounds and the declared length
// misses the bytes sent by a few, so the helper refuses the batch ("truncated
// token", Gaia's /lists, 2026-11-11). Half the bound leaves room for the base.
#define SAVE_STREAM_TEXT_LIMIT 8388608

// Converter path: one node's BYOND savefile text (savefile.ExportText(base)).
// Text at or past SAVE_STREAM_TEXT_LIMIT is refused: use put_savefile_text().
/datum/save_stream/proc/put_text(base, text)
	if(mode != "write") CRASH("save stream is not writing")
	if(length(text) >= SAVE_STREAM_TEXT_LIMIT)
		last_error = "savefile text of [base] is too long for one token ([num2text(length(text), 12)] bytes)"
		return FALSE
	var/body = "[base]|[text]"
	var/token = "T[num2text(length(body), 12)]:[body]"
	batch += token
	batch_bytes += length(token)
	records++
	if(batch_bytes >= batch_limit) return flush()
	return TRUE

// Text handed to the helper per T token when a subtree is split.
#define SAVE_STREAM_TEXT_PIECE 1048576

// A top-level line of exported savefile text: a newline not followed by a
// tab. Strings escape their newlines, so only resource data can break this.
var/global/regex/save_stream_child_break = regex(@"\n(?!\t)")

// Sends the subtree of S at path as savefile text. Text at or past
// SAVE_STREAM_TEXT_LIMIT is cut between the node's children and sent as
// several T tokens for the same base, about SAVE_STREAM_TEXT_PIECE each (the
// node's own value goes natively). The children come from the text itself:
// walking a savefile directory (for(x in S.dir), S.dir.Copy()) costs time
// with the square of its size, about 9 s for 40,000 children and 325 s for
// 200,000, which froze live Gaia for 14 minutes on one /lists subtree
// (2026-11-11). Only a single child too long for a token is exported again
// on its own. Leaves S.cd at "/"; text_pieces counts the T tokens sent.
/datum/save_stream/var/text_pieces = 0
/datum/save_stream/proc/put_savefile_text(savefile/S, path, max_text = SAVE_STREAM_TEXT_LIMIT)
	var/text = S.ExportText(path)
	S.cd = "/"
	if(length(text) < max_text)
		text_pieces++
		return put_text(path, text)
	// Resource data spans raw lines; such a subtree is split by directory.
	if(findtext(text, "filedata("))
		text = null
		return put_savefile_children(S, path, max_text)
	var/list/children = splittext(text, save_stream_child_break)
	text = null
	var/piece = min(SAVE_STREAM_TEXT_PIECE, max_text)
	var/list/group = list()
	var/group_bytes = 0
	var/sent = FALSE
	var/first = TRUE
	for(var/i = 1, i <= children.len, i++)
		var/child = children[i]
		children[i] = null
		var/size = length(child) + 1
		if(size <= 1) continue
		var/own_value = first && (child == "." || copytext(child, 1, 5) == ". = ")
		first = FALSE
		if(own_value)
			// The node's own value: natively, as the directory split sends it.
			var/value = S[path]
			S.cd = "/"
			if(!isnull(value) && !put(path, value)) return FALSE
			sent = TRUE
			continue
		if(group.len && group_bytes + size > piece)
			if(!put_text_group(path, group)) return FALSE
			group = list()
			group_bytes = 0
		if(size >= max_text)
			// One child too long for a token: export it again on its own.
			var/name = save_stream_child_name(child)
			child = null
			if(isnull(name)) return put_savefile_children(S, path, max_text)
			if(!put_savefile_text(S, "[path]/[name]", max_text)) return FALSE
			sent = TRUE
			continue
		group += child
		group_bytes += size
		sent = TRUE
	if(group.len && !put_text_group(path, group)) return FALSE
	if(!sent)
		last_error = "savefile text of [path] is too long for one token and has no children"
		return FALSE
	return TRUE

/datum/save_stream/proc/put_text_group(path, list/group)
	text_pieces++
	if(!put_text(path, jointext(group, "\n"))) return FALSE
	between_pieces()
	return TRUE

// Called after each piece of a split subtree; a level writer yields here.
/datum/save_stream/proc/between_pieces()
	return

// The plain name that starts a top-level child's text, or null when the name
// is quoted or escaped and cannot be used in a path as written.
/proc/save_stream_child_name(text)
	var/stop = findtext(text, "\n")
	var/assign = findtext(text, " = ")
	if(assign && (!stop || assign < stop)) stop = assign
	var/name = stop ? copytext(text, 1, stop) : text
	if(!length(name) || findtext(name, "\\") || findtext(name, "\"") || findtext(name, "/")) return null
	return name

// Directory split: each child exported on its own. Correct for any subtree,
// but listing a large directory is slow (see put_savefile_text).
/datum/save_stream/var/directory_splits = 0
/datum/save_stream/proc/put_savefile_children(savefile/S, path, max_text = SAVE_STREAM_TEXT_LIMIT)
	directory_splits++
	S.cd = path
	var/list/children = S.dir.Copy()
	var/value = S[path]
	S.cd = "/"
	if(!children.len)
		last_error = "savefile text of [path] is too long for one token and has no children"
		return FALSE
	if(!isnull(value) && !put(path, value)) return FALSE
	for(var/child in children)
		var/child_path = "[path]/[child]"
		var/text = S.ExportText(child_path)
		S.cd = "/"
		if(length(text) < max_text)
			text_pieces++
			if(!put_text(child_path, text)) return FALSE
		else
			text = null
			if(!put_savefile_children(S, child_path, max_text)) return FALSE
		between_pieces()
	return TRUE

// Hands the batch to the helper. Writes are pipelined: an error in one batch
// is reported by the next flush or by finish().
/datum/save_stream/proc/flush()
	if(!batch.len && !segments.len && !native_writes) return TRUE
	// The shim joins its arguments into one batch.
	if(batch.len)
		segments += jointext(batch, "")
		batch.Cut()
	// The helper takes a batch only after it wrote the one before.
	wait_for_helper()
	if(!id)
		last_error = "the session was closed while it waited for the disk"
		return FALSE
	var/list/arguments = list(id) + segments
	segments.Cut()
	batch_bytes = 0
	return !failed(lib_call("savestream_write", arguments))

// Publishes the file when its structure validates (or force is set) and closes
// the session. Returns the helper's summary, or null with last_error set.
/datum/save_stream/proc/finish(force = FALSE)
	if(mode != "write") CRASH("save stream is not writing")
	var/flushed = flush()
	var/reply
	if(!id)
		reply = "ERR:[last_error]"
	else if(may_wait())
		wait_for_helper()
		reply = lib_call("savestream_finish_begin", list(id, force ? "1" : "0"))
		if(reply == "OK")
			wait_for_helper()
			reply = lib_call("savestream_finish_result", list(id))
	else
		reply = lib_call("savestream_finish", list(id, force ? "1" : "0"))
	close()
	if(!flushed) return null
	if(failed(reply)) return null
	var/list/summary = json_decode(reply)
	if(!summary["published"])
		last_error = "stream save was not published: [reply]"
	return summary

// TRUE when this stream may sleep until the helper has answered, so a slow disk
// holds up the save and not the world. An older library cannot be asked.
/datum/save_stream/proc/may_wait()
	return FALSE

// TRUE when the library can say whether the helper has answered.
/datum/save_stream/var/library_can_wait = null
/datum/save_stream/var/library_can_preflight = null
/datum/save_stream/var/library_can_seed_blobs = null
/datum/save_stream/var/preflight_supported = TRUE
/datum/save_stream/var/blob_seed_supported = TRUE

/datum/save_stream/proc/helper_can_wait()
	if(isnull(library_can_wait))
		library_can_wait = findtext(lib_call("savestream_version", list()), "files=1") ? TRUE : FALSE
	return library_can_wait

/datum/save_stream/proc/helper_can_preflight()
	if(!preflight_supported) return FALSE
	if(isnull(library_can_preflight))
		library_can_preflight = findtext(lib_call("savestream_version", list()), "preflight=1") ? TRUE : FALSE
		if(!library_can_preflight) preflight_supported = FALSE
	return library_can_preflight

/datum/save_stream/proc/helper_can_seed_blobs()
	if(!blob_seed_supported) return FALSE
	if(isnull(library_can_seed_blobs))
		library_can_seed_blobs = findtext(lib_call("savestream_version", list()), "blobseed=1") ? TRUE : FALSE
		if(!library_can_seed_blobs) blob_seed_supported = FALSE
	return library_can_seed_blobs

// Sleeps while the helper still owes the reply to the last request.
/datum/save_stream/proc/wait_for_helper()
	if(!may_wait()) return
	while(id && lib_call("savestream_waiting", list(id)) == "1")
		disk_wait()
		sleep(world.tick_lag)

// Called before each sleep of wait_for_helper(); may throw to give up.
/datum/save_stream/proc/disk_wait()
	return

/datum/save_stream/proc/abort()
	if(id)
		batch.Cut()
		segments.Cut()
		batch_bytes = 0
		lib_call("savestream_abort", list(id))
	close()

/datum/save_stream/proc/stats()
	if(!id) return null
	var/reply = lib_call("savestream_stats", list(id))
	if(failed(reply)) return null
	return json_decode(reply)

/datum/save_stream/proc/close()
	if(id)
		lib_call("savestream_close", list(id))
	id = null
	mode = null
	forget_value_tokens()
	decoded_values = null
	sweep_released_scratch_savefiles_soon()

// Resource files and appearances cannot change, and a level repeats the same
// few hundred of them thousands of times; exporting one costs about 7 ms
// (icon bytes included). Each is encoded once per stream: a text token is
// reused, and a value file is copied from a kept template, because the helper
// deletes every value file it reads.
/datum/save_stream/var/list/value_tokens
/datum/save_stream/var/list/value_templates
/datum/save_stream/var/value_token_bytes = 0
/datum/save_stream/var/value_token_limit = 16777216

/datum/save_stream/proc/forget_value_tokens()
	for(var/value in value_templates)
		fdel(value_templates[value])
	value_tokens = null
	value_templates = null
	value_token_bytes = 0

/datum/save_stream/proc/remember_value_token(value, token, file_name)
	if(value_token_bytes + length(token) > value_token_limit) return
	if(file_name)
		var/template = "[persistence_scratch_dir()]savestream_template_[copytext("\ref[src]", 4, -1)]_[value_files].sav"
		if(!fcopy(file_name, template)) return
		if(!value_templates) value_templates = list()
		value_templates[value] = template
	if(!value_tokens) value_tokens = list()
	value_tokens[value] = token
	value_token_bytes += length(token)

// Returns the stored value; `found` is set FALSE for a missing path.
/datum/save_stream/var/found = FALSE
// In write mode this reads back the last value written to path.
/datum/save_stream/proc/get(path)
	if(mode != "read" && mode != "write") CRASH("save stream is not open")
	if(mode == "write" && !flush()) CRASH("stream write failed before reading [path]: [last_error]")
	var/reply = lib_call("savestream_get", list(id, path))
	found = FALSE
	if(failed(reply)) CRASH("stream read failed at [path]: [last_error]")
	if(reply == "?") return null
	found = TRUE
	var/list/cursor = list(1)
	return decode(reply, cursor)

/datum/save_stream/proc/dir(path)
	if(mode != "read") CRASH("save stream is not reading")
	var/reply = lib_call("savestream_dir", list(id, path))
	if(failed(reply)) CRASH("stream dir failed at [path]: [last_error]")
	var/list/cursor = list(1)
	return decode(reply, cursor)

// Reads up to `max` nodes in path order from index position `start`. Keep
// batches small: DM's positional text procs slow down on long replies. Returns
// a flat list (path, value, path, value, ...); next_index is the next start
// and equals node_count() once the stream is exhausted.
/datum/save_stream/var/next_index = 0
/datum/save_stream/proc/iterate(start, max = 256)
	if(mode != "read") CRASH("save stream is not reading")
	var/reply = lib_call("savestream_iter", list(id, "[start];[max]"))
	if(failed(reply)) CRASH("stream iterate failed at [start]: [last_error]")
	var/semi = findtext(reply, ";")
	next_index = text2num(copytext(reply, 1, semi))
	var/list/nodes = list()
	var/list/cursor = list(semi + 1)
	var/n = length(reply)
	while(cursor[1] <= n)
		var/i = cursor[1]
		var/colon = findtext(reply, ":", i)
		var/plen = text2num(copytext(reply, i + 1, colon))
		nodes += copytext(reply, colon + 1, colon + 1 + plen)
		cursor[1] = colon + 1 + plen
		nodes += list(decode(reply, cursor))
	return nodes

// Index position of the first node at or after path.
/datum/save_stream/proc/seek(path)
	if(mode != "read") CRASH("save stream is not reading")
	var/reply = lib_call("savestream_seek", list(id, path))
	if(failed(reply)) CRASH("stream seek failed at [path]: [last_error]")
	return text2num(reply)

// Every node at path or beneath it, in path order, as a flat (path, value)
// list. Sorted paths keep a subtree contiguous: "/" sorts before digits, so
// /lists/12 and /lists/12/... come before /lists/120.
/datum/save_stream/proc/subtree(path, batch_size = 64)
	var/list/found_nodes = list()
	var/prefix = "[path]/"
	var/prefix_length = length(prefix)
	var/start = seek(path)
	while(TRUE)
		var/list/nodes = iterate(start, batch_size)
		if(!nodes.len) break
		for(var/i = 1, i <= nodes.len, i += 2)
			var/node = nodes[i]
			if(node != path && copytext(node, 1, prefix_length + 1) != prefix) return found_nodes
			found_nodes += node
			found_nodes += list(nodes[i + 1])
		start = next_index
		batch_size = min(batch_size * 2, 512)
	return found_nodes

// Builds the subtree at base (or, with first and last, base's numeric
// children first..last) inside S with one native ImportText() call. The
// helper renders the nodes as savefile text and names the few with no exact
// text form (text macros, value files, inf/nan), which are fetched one by one.
// Decoding every wire token in DM instead made a Gaia-sized load take tens of
// minutes. Returns the number of nodes, or null when the shim or helper
// predates the text request; the caller then falls back to subtree().
/datum/save_stream/var/text_supported = TRUE
/datum/save_stream/proc/import_text(savefile/S, base, first, last)
	if(mode != "read") CRASH("save stream is not reading")
	if(!text_supported) return null
	var/request = isnull(first) ? "[base]" : "[base]\n[first]\n[last]"
	var/reply = lib_call("savestream_text", list(id, request))
	if(failed(reply))
		// An older shim has no savestream_text export, an older helper no OP_TEXT.
		if(findtext(last_error, "call_ext savestream_text failed") == 1 || last_error == "unknown op")
			text_supported = FALSE
			return null
		CRASH("stream text read failed at [base]: [last_error]")
	var/semi = findtext(reply, ";")
	var/missing_count = text2num(copytext(reply, 1, semi))
	var/position = semi + 1
	var/list/missing = list()
	for(var/i = 1, i <= missing_count, i++)
		var/colon = findtext(reply, ":", position)
		var/path_length = text2num(copytext(reply, position + 1, colon))
		missing += copytext(reply, colon + 1, colon + 1 + path_length)
		position = colon + 1 + path_length
	if(position <= length(reply))
		S.ImportText(base, copytext(reply, position))
	for(var/path in missing)
		var/value = get(path)
		if(found) S[path] << value
	return missing_count

// Runs 64-bit helper structural preflight on an open read stream without
// materialising scratch savefiles in Dream Daemon. Returns decoded JSON list,
// or null when the shim/helper predates OP_PREFLIGHT (caller falls back).
/datum/save_stream/proc/preflight(expected_generation = null, deep = TRUE)
	if(mode != "read") CRASH("save stream is not reading")
	if(!helper_can_preflight()) return null
	var/opts = deep ? "deep=1" : "deep=0"
	if(istext(expected_generation) && length(expected_generation) && !findtext(expected_generation, "\n"))
		opts = "generation=[expected_generation]\n[opts]"
	var/reply = lib_call("savestream_preflight", list(id, opts))
	if(failed(reply))
		if(findtext(last_error, "call_ext savestream_preflight failed") == 1 || last_error == "unknown op")
			preflight_supported = FALSE
			return null
		CRASH("stream preflight failed: [last_error]")
	return json_decode(reply)

// Seeds cross-save blob deduplication metadata from a previous format-1 stream
// file. Non-fatal: returns null when unsupported or the seed file is unusable.
/datum/save_stream/proc/seed_blobs(prev_stream_path)
	if(mode != "write") CRASH("save stream is not writing")
	if(!prev_stream_path || !fexists(prev_stream_path) || !helper_can_seed_blobs()) return null
	var/reply = lib_call("savestream_seed_blobs", list(id, "[prev_stream_path]"))
	if(failed(reply))
		if(findtext(last_error, "call_ext savestream_seed_blobs failed") == 1 || last_error == "unknown op")
			blob_seed_supported = FALSE
			return null
		world.log << "Stream blob seed skipped for [prev_stream_path]: [last_error]"
		return null
	return json_decode(reply)

// One value as a wire token. DM's jointext() and "[]" embedding drop text
// macros (\improper and friends) from saved names, so text that holds one is
// joined with + instead and sets encoded_macros.
/datum/save_stream/proc/encode(value)
	if(isnull(value)) return "N"
	if(isnum(value)) return "F[num2text(value, 9)];"
	if(istext(value))
		if(length("[value]") == length(value)) return "S[num2text(length(value), 12)]:[value]"
		encoded_macros = TRUE
		return "S[num2text(length(value), 12)]:" + value
	if(ispath(value))
		var/path_text = "[value]"
		return "P[num2text(length(path_text), 12)]:[path_text]"
	if(islist(value))
		var/list/L = value
		var/list/parts = list("L[num2text(L.len, 12)];")
		var/had_macros = encoded_macros
		encoded_macros = FALSE
		for(var/i = 1, i <= L.len, i++)
			var/key = L[i]
			parts += encode(key)
			var/assoc = (isnum(key) || isnull(key)) ? null : L[key]
			if(isnull(assoc))
				parts += "."
			else
				parts += "="
				parts += encode(assoc)
		if(!encoded_macros)
			encoded_macros = had_macros
			return jointext(parts, "")
		var/joined = ""
		for(var/part in parts)
			joined += part
		return joined
	// Icons, sounds, appearances: BYOND's own savefile text for the value.
	// Icons, images, mutable appearances and sounds are datums: never reused.
	var/reusable = !istype(value, /datum)
	if(reusable && value_tokens)
		var/cached = value_tokens[value]
		if(cached)
			var/template = value_templates ? value_templates[value] : null
			if(!template) return cached
			var/copy_name = "[persistence_scratch_dir()]savestream_value_[++value_files]_[world.timeofday].sav"
			if(fcopy(template, copy_name)) return "Y[num2text(length(copy_name), 12)]:[copy_name]"
	if(!scratch) scratch = new_scratch_savefile()
	scratch["v"] << value
	var/text = scratch.ExportText("v")
	scratch.dir.Cut()
	// BYOND cannot import its own text for mutable appearances or saved
	// objects (object(".0") with child nodes), so such a value
	// travels as a one-node savefile file that the helper reads and deletes.
	if(findtext(text, "mutable_appearance(") || findtext(text, "object(\""))
		var/file_name = "[persistence_scratch_dir()]savestream_value_[++value_files]_[world.timeofday].sav"
		var/savefile/value_file = new(file_name)
		value_file["v"] << value
		del(value_file)
		var/file_token = "Y[num2text(length(file_name), 12)]:[file_name]"
		if(reusable) remember_value_token(value, file_token, file_name)
		return file_token
	if(copytext(text, 1, 5) == ". = ") text = copytext(text, 5)
	while(length(text) && copytext(text, length(text)) == "\n") text = copytext(text, 1, length(text))
	var/text_token = "X[num2text(length(text), 12)]:[text]"
	if(reusable) remember_value_token(value, text_token)
	return text_token

// cursor is a one-element list holding the next byte position.
/datum/save_stream/proc/decode(text, list/cursor)
	var/i = cursor[1]
	var/t = copytext(text, i, i + 1)
	switch(t)
		if("N")
			cursor[1] = i + 1
			return null
		if("F")
			var/stop = findtext(text, ";", i)
			var/number_text = copytext(text, i + 1, stop)
			cursor[1] = stop + 1
			return decode_number(number_text)
		if("S", "P", "X", "Y")
			var/colon = findtext(text, ":", i)
			var/n = text2num(copytext(text, i + 1, colon))
			var/body = copytext(text, colon + 1, colon + 1 + n)
			cursor[1] = colon + 1 + n
			if(t == "S") return body
			if(t == "P") return text2path(body)
			if(t == "Y") return decode_value_file(body)
			return decode_savefile_text(body)
		if("L")
			var/stop = findtext(text, ";", i)
			var/count = text2num(copytext(text, i + 1, stop))
			cursor[1] = stop + 1
			var/list/L = list()
			for(var/k = 1, k <= count, k++)
				var/key = decode(text, cursor)
				var/marker = copytext(text, cursor[1], cursor[1] + 1)
				cursor[1] = cursor[1] + 1
				if(marker == "=")
					var/assoc = decode(text, cursor)
					L[key] = assoc
				else
					L += list(key)
			return L
	CRASH("bad stream token '[t]' at [i]")

/datum/save_stream/proc/decode_number(number_text)
	switch(number_text)
		if("inf") return 1.#INF
		if("-inf") return -1.#INF
		if("nan") return 1.#INF - 1.#INF
	return text2num(number_text)

// A level reads the same few hundred appearances thousands of times, and the
// helper writes each one out as its own value file (about 4 ms to open and
// decode). Appearances are immutable, so one decode per distinct file body is
// reused for the rest of the stream; datums (mutable appearances, saved
// objects) are always decoded fresh.
/datum/save_stream/var/list/decoded_values

/datum/save_stream/proc/decode_value_file(file_name)
	var/key
	var/list/known
	for(var/attempt = 1, attempt <= 10, attempt++)
		try
			key = md5(file(file_name))
		catch
			key = null
		if(key) break
		if(attempt < 10) sleep(1)
	if(key && decoded_values)
		known = decoded_values[key]
		if(known)
			fdel(file_name)
			return known[1]
	var/savefile/value_file
	var/active_copy
	var/last_open_error
	for(var/attempt = 1, attempt <= 20, attempt++)
		if(!key)
			try
				key = md5(file(file_name))
			catch
				key = null
			if(key && decoded_values)
				known = decoded_values[key]
				if(known)
					fdel(file_name)
					return known[1]
		if(attempt <= 3 || (attempt % 4) == 0)
			try
				value_file = new(file_name)
				if(value_file) break
			catch(var/exception/open_error)
				last_open_error = open_error
		if(!value_file && attempt >= 4)
			// Windows Defender/AV can hold a newly written value file with no
			// write share, blocking new(file_name) while fcopy() may succeed
			// with read-only access. On FILE_SHARE_NONE, fcopy() returns 0 and
			// still leaves a 0-byte copy, so delete copy_name unconditionally
			// whenever it is not opened as active_copy.
			var/copy_name = "[persistence_scratch_dir()]savestream_read_[++persistence_scratch_serial]_[attempt].sav"
			if(fexists(copy_name)) fdel(copy_name)
			if(fcopy(file_name, copy_name))
				try
					value_file = new(copy_name)
					if(value_file)
						active_copy = copy_name
						break
				catch(var/exception/copy_open_error)
					last_open_error = copy_open_error
			if(!active_copy && fexists(copy_name)) fdel(copy_name)
		if(!value_file && attempt < 20)
			sleep(attempt <= 3 ? 2 : (attempt <= 10 ? 5 : 15))
	if(!value_file)
		world.log << "decode_value_file failed for [file_name] after 20 attempts (exists=[fexists(file_name)] key=[key ? "yes" : "no"] err=[last_open_error])"
		fdel(file_name)
		if(last_open_error) throw last_open_error
		throw EXCEPTION("Could not open stream value file [file_name]; another process may hold it")
	var/value
	var/read_error
	try
		var/list/rebuilt = decode_inline_appearance(value_file.ExportText("v"))
		if(rebuilt)
			value = rebuilt[1]
		else
			value_file["v"] >> value
	catch(var/exception/err)
		read_error = err
	del(value_file)
	fdel(file_name)
	if(active_copy) fdel(active_copy)
	if(read_error) throw read_error
	if(key && !isnull(value) && !istype(value, /datum))
		if(!decoded_values) decoded_values = list()
		decoded_values[key] = list(value)
	return value

// BYOND 516.1688 reads an icon-less appearance saved in its inline
// mutable_appearance(...) form (a text overlay such as a syringe's "draw" or a
// rail car's end cap) with one reference too few on its text: dropping the
// value frees text the world still uses ("BUG: Bad ref (6:...)" from then on).
// Such a value of plain text and number fields is rebuilt here instead, and is
// saved again in the ordinary appearance() form. Returns list(value), or null
// for every other form, which is read natively.
/datum/save_stream/proc/decode_inline_appearance(text)
	var/prefix = ". = mutable_appearance("
	if(!istext(text) || copytext(text, 1, length(prefix) + 1) != prefix) return null
	while(length(text) && copytext(text, length(text)) == "\n") text = copytext(text, 1, length(text))
	if(copytext(text, length(text)) != ")") return null
	var/body = copytext(text, length(prefix) + 1, length(text))
	var/mutable_appearance/rebuilt = new
	var/list/fields = list()
	var/position = 1
	var/body_length = length(body)
	while(position <= body_length)
		var/equals = findtext(body, " = ", position)
		if(!equals) return null
		var/field = copytext(body, position, equals)
		if(!(field in rebuilt.vars) || (field in list("appearance", "type", "parent_type", "vars", "icon", "overlays", "underlays", "filters", "transform"))) return null
		position = equals + 3
		var/field_value
		if(copytext(body, position, position + 1) == "\"")
			field_value = ""
			position++
			while(TRUE)
				if(position > body_length) return null
				var/character = copytext(body, position, position + 1)
				if(character == "\"")
					position++
					break
				if(character == "\\")
					var/escaped = copytext(body, position + 1, position + 2)
					switch(escaped)
						if("\"", "\\", "\[", "]")
							character = escaped
						if("n")
							character = "\n"
						else
							return null // a text macro or other escape: read natively
					position++
				field_value += character
				position++
		else
			var/stop = findtext(body, ", ", position)
			var/number_text = copytext(body, position, stop ? stop : 0)
			field_value = text2num(number_text)
			if(!isnum(field_value) || "[field_value]" != number_text) return null
			position = stop ? stop : body_length + 1
		fields[field] = field_value
		if(position <= body_length)
			if(copytext(body, position, position + 2) != ", ") return null
			position += 2
	if(!fields.len) return null
	for(var/field in fields)
		rebuilt.vars[field] = fields[field]
	return list(rebuilt.appearance)

/datum/save_stream/proc/decode_savefile_text(body)
	if(!scratch) scratch = new_scratch_savefile()
	scratch.ImportText("v", ". = [body]")
	var/value
	scratch["v"] >> value
	scratch.dir.Cut()
	return value
