// Memory extraction: a copy of a live object and what it links to, taken out of the running
// world for a tool to keep (docs/memory-extraction.md, tools/agent-control/extract.py).
//
// "extract" starts from one target and walks outwards, nearest things first, through contents
// and variables, up to a depth and a number of objects. It only reads. The rows wait here until
// "extract_read" has fetched them part by part, or ten minutes have passed. Each row also says
// whether a world save would keep the object, and which of its shown variables a save would drop.
//
// A long walk rests between objects so the game keeps running, and each row carries the tick it
// was read at. frozen = TRUE reads everything in one go, for at most 200 objects.

#define AGENT_EXTRACT_MAX_DEPTH 8
#define AGENT_EXTRACT_MAX_OBJECTS 5000
#define AGENT_EXTRACT_MAX_FROZEN 200
#define AGENT_EXTRACT_MAX_BYTES 8000000
// A reply holds 60000 bytes; a part stays well under it, its wrapping included.
#define AGENT_EXTRACT_PART_BYTES 40000
#define AGENT_EXTRACT_MAX_VALUE 30000
#define AGENT_EXTRACT_MAX_LIST 1000
#define AGENT_EXTRACT_LIST_DEPTH 4
#define AGENT_EXTRACT_KEEP 4
#define AGENT_EXTRACT_LIFETIME 6000

/datum/agent_extract
	should_save = FALSE
	var/id
	var/agent
	var/root_text
	var/depth = 2
	var/limit = 500
	var/all_vars = FALSE
	var/follow_vars = TRUE
	var/frozen = FALSE

	var/done = FALSE
	// Why the copy is not complete: "objects", "size" or "error".
	var/stopped
	var/error
	var/objects = 0
	var/bytes = 0
	var/first_tick
	var/last_tick
	var/finished = 0

	var/list/parts = list(list())
	var/part_bytes = 0
	// Things still to read: list(thing, depth, owner's ref, field).
	var/list/waiting = list()
	var/list/seen = list()
	// The row being filled, for the things its variables name.
	var/row_depth = 0
	var/row_ref
	var/row_field

/datum/agent_extract/persistence_runtime_var(key)
	return (key in list("parts", "waiting", "seen")) || ..()

/// What a reader needs to know before it fetches the parts.
/datum/agent_extract/proc/report()
	var/list/out = list("extract" = id, "target" = root_text, "done" = done, "objects" = objects, "parts" = parts.len, "bytes" = bytes, "depth" = depth, "limit" = limit, "first_tick" = first_tick, "last_tick" = last_tick)
	out["one_moment"] = done && first_tick == last_tick
	if (stopped)
		out["stopped"] = stopped
	if (error)
		out["error"] = error
	return out

/// Walks everything within reach of the target, resting between objects unless frozen.
/datum/agent_extract/proc/run_copy()
	set waitfor = FALSE
	first_tick = world.time
	last_tick = world.time
	try
		var/next = 1
		while (next <= waiting.len)
			if (objects >= limit)
				stopped = "objects"
				break
			if (bytes >= AGENT_EXTRACT_MAX_BYTES)
				stopped = "size"
				break
			var/list/entry = waiting[next]
			waiting[next] = null // Never hold on to a thing for longer than its turn.
			next++
			var/datum/D = entry[1]
			if (!D || (isdatum(D) && QDELETED(D)))
				continue
			last_tick = world.time
			read_thing(D, entry[2], entry[3], entry[4])
			if (!frozen)
				CHECK_TICK
	catch (var/exception/E)
		stopped = "error"
		error = istype(E) ? "[E.name] ([E.file]:[E.line])" : "[E]"
	waiting = list()
	seen = list()
	done = TRUE
	finished = world.time

/// Puts a thing in line unless it has been, or is one that a copy never enters.
/datum/agent_extract/proc/want(datum/D, field)
	if (row_depth >= depth || !istype(D) || QDELETED(D))
		return
	// Ground, areas and the round's own managers lead to the whole world.
	if (isturf(D) || isarea(D) || istype(D, /obj/map_metadata) || istype(D, /datum/controller) || istype(D, /map_storage) || agent_protected_target(D))
		return
	var/ref = agent_ref(D)
	if (seen[ref])
		return
	seen[ref] = TRUE
	waiting += list(list(D, row_depth + 1, row_ref, field))

/datum/agent_extract/proc/add_row(list/row, size)
	if (part_bytes && part_bytes + size > AGENT_EXTRACT_PART_BYTES)
		parts += list(list())
		part_bytes = 0
	var/list/part = parts[parts.len]
	part += list(row)
	part_bytes += size
	bytes += size

/// Copies one thing into a row, or into several with "more" when it is large.
/datum/agent_extract/proc/read_thing(datum/D, at_depth, owner_ref, owner_field)
	objects++
	row_depth = at_depth
	row_ref = D == "global" ? "global" : agent_ref(D)
	var/list/row = list("ref" = row_ref, "type" = D == "global" ? "global" : "[D.type]", "tick" = world.time, "depth" = at_depth)
	if (owner_ref)
		row["from"] = list(owner_ref, owner_field)
	var/list/kept = null
	if (istype(D))
		row["saved"] = agent_extract_saved(D)
		if (row["saved"])
			kept = agent_extract_kept_vars(D)
	if (isatom(D))
		var/atom/A = D
		row["name"] = A.name
		var/turf/T = get_turf(A)
		if (T)
			row["at"] = list(T.x, T.y, T.z)
		if (length(A.contents) && !isarea(A))
			row["contents"] = list("list_len" = A.contents.len)
			row_field = "contents"
			var/list/inside = list()
			for (var/atom/movable/thing in A.contents)
				if (inside.len >= AGENT_EXTRACT_MAX_LIST)
					break
				inside += agent_ref(thing)
				want(thing, "contents")
			row["contents"]["list"] = inside
	var/list/shown = list()
	var/list/dropped = list()
	var/size = length(json_encode(row)) + 60
	var/list/values = D == "global" ? global.vars : D.vars
	for (var/name in values)
		if (agent_protected_field(D, name) || (name in list("vars", "contents", "type", "parent_type", "verbs", "locs", "vis_locs", "overlays", "underlays", "appearance")))
			continue
		var/value
		var/same = FALSE
		row_field = name
		var/list/copy = null
		try
			value = values[name]
			if (name == "filters" || name == "vis_contents")
				// The engine's own lists refuse most looks (persistence copies them too).
				var/list/live = value
				value = length(live) ? live.Copy() : null
				if (!value)
					continue
			if (!all_vars && D != "global" && !istype(value, /datum) && !islist(value))
				same = value == initial(D.vars[name])
			if (!same && !(!all_vars && islist(value) && !length(value)))
				copy = list(agent_conceals(name, value) ? list("protected" = TRUE) : take(value, 0))
		catch
			copy = list(list("unreadable" = TRUE)) // Some of the engine's own values refuse a look.
		if (!copy)
			continue
		var/value_size = length(json_encode(copy)) + length(name) + 4
		if (value_size > AGENT_EXTRACT_MAX_VALUE)
			copy = list(list("too_large" = value_size))
			value_size = length(name) + 30
		if (size + value_size > AGENT_EXTRACT_PART_BYTES)
			row["vars"] = shown
			if (dropped.len)
				row["dropped"] = dropped
			add_row(row, size)
			row = list("ref" = row_ref, "more" = TRUE)
			shown = list()
			dropped = list()
			size = 100
		shown[name] = copy[1]
		size += value_size
		if (kept && !kept[name] && !(name in list("loc", "x", "y", "z", "pixloc", "client", "key", "ckey")))
			dropped += name
			size += length(name) + 3
	row["vars"] = shown
	if (dropped.len)
		row["dropped"] = dropped
	add_row(row, size)

/// value as JSON-safe data. Things it names are put in line to be read themselves.
/datum/agent_extract/proc/take(value, list_depth)
	if (isnull(value) || isnum(value) || istext(value) || ispath(value))
		return agent_encode(value)
	if (islist(value))
		var/list/L = value
		var/list/out = list("list_len" = length(L))
		if (list_depth >= AGENT_EXTRACT_LIST_DEPTH)
			return out
		var/keyed = istype(L, /alist)
		var/list/items = list()
		for (var/key in L)
			if (items.len >= AGENT_EXTRACT_MAX_LIST)
				out["truncated"] = TRUE
				break
			var/held = null
			if (keyed || !isnum(key))
				held = L[key]
			items += list(list(take(key, list_depth + 1), isnull(held) ? null : (agent_conceals(key, held) ? list("protected" = TRUE) : take(held, list_depth + 1)), !isnull(held)))
		var/pairs = keyed
		for (var/list/item in items)
			if (item[3])
				pairs = TRUE
				break
		var/list/flat = list()
		for (var/list/item in items)
			flat += list(pairs ? list(item[1], item[2]) : item[1])
		out[pairs ? "assoc" : "list"] = flat
		return out
	if (istype(value, /client) || value == world)
		return agent_encode(value)
	if (istype(value, /datum))
		var/datum/D = value
		if (follow_vars && row_field != "loc")
			want(D, row_field)
		return list("ref" = agent_ref(D), "type" = "[D.type]")
	return "[value]"

/// TRUE when a world save writes this thing at all (BuildVarDirectory in saving.dm).
/proc/agent_extract_saved(datum/D)
	if (!D.should_save || istype(D, /obj/map_metadata))
		return FALSE
	if (ismob(D) && map_storage.save_skips_wildlife(D))
		return FALSE
	for (var/ignored in map_storage.ignore_types)
		if (istype(D, ignored))
			return FALSE
	return TRUE

/// The variables of D that a world save writes, as name = TRUE.
/proc/agent_extract_kept_vars(datum/D)
	var/list/kept = list()
	for (var/name in D.get_saved_vars())
		if (!persistence_runtime_field(D, name))
			kept[name] = TRUE
	if (istype(D, /atom/movable))
		var/atom/movable/AM = D
		if (AM.load_datums && ("reagents" in D.vars))
			kept["reagents"] = TRUE
	return kept

/datum/agent_control
	var/list/extracts = list()
	var/next_extract = 1

/// Drops copies that are old, then the oldest finished ones beyond the number kept.
/datum/agent_control/proc/clear_old_extracts()
	for (var/id in extracts.Copy())
		var/datum/agent_extract/X = extracts[id]
		if (X.done && (world.time - X.finished > AGENT_EXTRACT_LIFETIME || extracts.len > AGENT_EXTRACT_KEEP))
			extracts -= id

/// Agent action that starts copying a target and what it links to out of the running world.
/datum/agent_control/proc/act_extract(datum/agent_identity/A, list/req)
	var/target = agent_resolve_target(req["target"])
	agent_vars_of(target) // Refuses what get_vars refuses.
	if (istype(target, /client))
		agent_fail("bad_target", "extract the player's mob instead of the client")
	for (var/id in extracts)
		var/datum/agent_extract/other = extracts[id]
		if (!other.done)
			agent_fail("busy", "extract [id] is still running")
	var/datum/agent_extract/X = new
	X.depth = agent_extract_number(req, "depth", 2, 0, AGENT_EXTRACT_MAX_DEPTH)
	X.frozen = !!req["frozen"]
	X.limit = agent_extract_number(req, "limit", X.frozen ? AGENT_EXTRACT_MAX_FROZEN : 500, 1, X.frozen ? AGENT_EXTRACT_MAX_FROZEN : AGENT_EXTRACT_MAX_OBJECTS)
	X.all_vars = !!req["all"]
	X.follow_vars = !req["contents_only"]
	X.id = "[next_extract++]"
	X.agent = A.name
	X.root_text = req["target"]
	audit_read(A, "extract", "[req["target"]] depth [X.depth], at most [X.limit] objects")
	extracts[X.id] = X
	clear_old_extracts()
	X.seen[target == "global" ? "global" : agent_ref(target)] = TRUE
	X.waiting += list(list(target, 0, null, null))
	X.run_copy()
	return X.report()

/proc/agent_extract_number(list/req, name, fallback, low, high)
	var/value = req[name]
	if (isnull(value))
		return fallback
	if (!isnum(value) || value != round(value) || value < low || value > high)
		agent_fail("bad_args", "[name] must be a whole number from [low] to [high]")
	return value

/// Agent action that returns one part of a copy. The copy is dropped once its last part is read with end.
/datum/agent_control/proc/act_extract_read(datum/agent_identity/A, list/req)
	clear_old_extracts()
	var/datum/agent_extract/X = istext(req["extract"]) ? extracts[req["extract"]] : null
	if (!X || X.agent != A.name)
		agent_fail("not_found", "no extract [req["extract"]]")
	var/list/out = X.report()
	if (!X.done)
		return out // The last part may still grow.
	if (!isnull(req["part"]))
		var/part = agent_extract_number(req, "part", 1, 1, X.parts.len)
		out["part"] = part
		out["rows"] = X.parts[part]
	if (req["end"])
		extracts -= X.id
	return out

/// Agent action that reports the record of saves and restores, and with verify checks the files on disk.
/datum/agent_control/proc/act_save_record(datum/agent_identity/A, list/req)
	audit_read(A, "save_record", req["verify"] ? "verify" : null)
	if (req["verify"] && persistence_admission_blocked())
		agent_fail("busy", "a save or load is running")
	return snapshot_custody().report(!!req["verify"])

#undef AGENT_EXTRACT_MAX_DEPTH
#undef AGENT_EXTRACT_MAX_OBJECTS
#undef AGENT_EXTRACT_MAX_FROZEN
#undef AGENT_EXTRACT_MAX_BYTES
#undef AGENT_EXTRACT_PART_BYTES
#undef AGENT_EXTRACT_MAX_VALUE
#undef AGENT_EXTRACT_MAX_LIST
#undef AGENT_EXTRACT_LIST_DEPTH
#undef AGENT_EXTRACT_KEEP
#undef AGENT_EXTRACT_LIFETIME
