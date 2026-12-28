// Fields read and written by the stream save library itself.
//
// A save asks every thing on a level which of its fields differ from their
// default, then writes those. In DM that is a loop over some 200 vars, a
// scratch savefile and its text for each thing, which was most of the time a
// built-up land took to save. The library (core/tools/savestream) reads the
// vars through the engine's own interface and puts plain values straight into
// the level's batch. Whatever only the game can write (links, lists of things,
// appearances) comes back and takes the ordinary way.
//
// Without the library, or on an engine that lacks the interface, the handles
// below stay null and every caller goes on in DM with the same result.

// load_ext() handles, or null while DM does the work.
var/global/persistence_native_changed = null
var/global/persistence_native_put_fields = null
var/global/persistence_native_put_value = null
var/global/persistence_native_put_scalars = null
// Type -> number of its field table in the library, 0 where it has none.
var/global/list/persistence_native_tables = null
// TRUE once this world asked the library.
var/global/persistence_native_asked = FALSE
var/global/persistence_native_entry = null
var/global/persistence_native_restore = null
// FALSE keeps saves and loads in DM, for comparisons and tests.
var/global/persistence_native_allowed = TRUE

// How the library treats a field of a table (savestream_shim.c).
#define NATIVE_FIELD_RUNTIME 1
#define NATIVE_FIELD_ASK 2
#define NATIVE_FIELD_DEFAULT 4
#define NATIVE_FIELD_NO_NULL 8
#define NATIVE_FIELD_UNKNOWN 16
#define NATIVE_FIELD_LOAD_ASK 32

// Calls a load_ext() handle. The documentation parser knows only the form with
// a library and a name.
#ifdef SPACEMAN_DMM
#define NATIVE_CALL(handle) call_ext(handle, "")
#else
#define NATIVE_CALL(handle) call_ext(handle)
#endif

// Looks the library's functions up once per world. The tables of a world that
// ran in this process before name strings that are gone, so they are dropped.
/map_storage/start_native_fields(datum/save_stream/library)
	if(persistence_native_asked) return !isnull(persistence_native_changed)
	persistence_native_asked = TRUE
	native_library = library.lib
	if(!persistence_native_allowed) return FALSE
	var/datum/settings = ("config" in global.vars) ? global.vars["config"] : null
	if(settings && ("persistence_native_fields" in settings.vars) && !settings.vars["persistence_native_fields"]) return FALSE
	try
		var/version = library.lib_call("savestream_version", list())
		if(!findtext(version, "native=1")) return FALSE
		if(!call_ext(library.lib, "byond:savestream_native")()) return FALSE
		call_ext(library.lib, "byond:savestream_tables_reset")()
		persistence_native_tables = list()
		persistence_native_put_fields = load_ext(library.lib, "byond:savestream_put_fields")
		persistence_native_put_value = load_ext(library.lib, "byond:savestream_put_value")
		persistence_native_put_scalars = load_ext(library.lib, "byond:savestream_put_scalars")
		persistence_native_changed = load_ext(library.lib, "byond:savestream_changed")
		if(findtext(version, "shelf=1"))
			persistence_native_entry = load_ext(library.lib, "byond:savestream_entry")
			persistence_native_restore = load_ext(library.lib, "byond:savestream_restore")
		persistence_native_reader = /proc/persistence_native_changes
	catch(var/exception/error)
		stop_native_fields()
		world.log << "Stream saves and loads handle fields in DM: [error]"
	return !isnull(persistence_native_changed)

/proc/stop_native_fields()
	persistence_native_reader = null
	persistence_native_changed = null
	persistence_native_put_fields = null
	persistence_native_put_value = null
	persistence_native_put_scalars = null
	persistence_native_entry = null
	persistence_native_restore = null

// The number of D's type's table, made on first use; 0 when it has none.
/proc/persistence_native_table(datum/D)
	. = persistence_native_tables[D.type]
	if(!isnull(.)) return
	var/list/names = list()
	var/list/defaults = list()
	var/list/flags = list()
	var/list/allowlist = D.persistence_field_allowlist()
	for(var/key in D.vars)
		switch(key)
			if("verbs", "locs", "group", "loc", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
				continue
		names += key
		defaults += list(initial(D.vars[key]))
		// Asking about every field of every type takes seconds, and few fields
		// ever change: the others are asked about when one first does.
		flags += allowlist && (key in allowlist) ? persistence_native_flag(D, key, allowlist) : NATIVE_FIELD_UNKNOWN
	. = 0
	if(names.len)
		. = call_ext(map_storage.native_library, "byond:savestream_table")(names, defaults, flags)
	persistence_native_tables[D.type] = .

/proc/persistence_native_flag(datum/D, key, list/allowlist)
	. = 0
	if(persistence_runtime_var_instance_keys[key]) . |= NATIVE_FIELD_ASK
	else if(persistence_runtime_field(D, key)) . |= NATIVE_FIELD_RUNTIME
	if(allowlist && (key in allowlist)) . |= NATIVE_FIELD_DEFAULT
	if(persistence_empty_engine_list_field(key)) . |= NATIVE_FIELD_NO_NULL
	// Its saved value may be from before it was a lazy field (lazy_fields.dm).
	if(key in lazy_fields_of(D)) . |= NATIVE_FIELD_LOAD_ASK

// D's changed fields from the library, or null when it cannot say.
/proc/persistence_native_changes(datum/D)
	var/table = persistence_native_table(D)
	if(!table) return null
	. = NATIVE_CALL(persistence_native_changed)(D, table)
	if(!islist(.) || !isnull(.[1])) return
	var/list/asked = .
	asked.Cut(1, 2)
	var/list/flags = list()
	var/list/allowlist = D.persistence_field_allowlist()
	for(var/key in asked)
		flags += persistence_native_flag(D, key, allowlist)
	call_ext(map_storage.native_library, "byond:savestream_flags")(table, asked, flags)
	. = NATIVE_CALL(persistence_native_changed)(D, table)
	if(islist(.) && isnull(.[1])) return null

/map_storage
	var/tmp/native_library = null

/map_storage/native_entry_allowed(savefile/F)
	if(!saving_native || moving_save_chunk || export_atomic || !saving_segments || F != saving_segments.current) return FALSE
	return !(persistence_active_operation && persistence_active_operation.debug_recovery)

/map_storage/put_native_node(path, value)
	return saving_native && NATIVE_CALL(persistence_native_put_value)(saving_native, path, value)

/map_storage/put_native_scalars(path, list/values)
	return saving_native && NATIVE_CALL(persistence_native_put_scalars)(saving_native, path, values)

// Writes A's type and every plain field in fields. Returns the fields left to
// DM, or null when the library wrote nothing and DM has them all.
/map_storage/put_native_fields(datum/A, entry_dir, list/fields)
	if(!saving_native) return null
	var/table = persistence_native_table(A)
	if(!table) return null
	var/left = NATIVE_CALL(persistence_native_put_fields)(saving_native, A, table, entry_dir, fields)
	if(isnull(left)) return list()
	return islist(left) ? left : null

// ---- Loading ----
//
// Load_Entry builds each thing; the library then puts its saved plain values,
// lists of them and links to things already loaded into it, in the order they
// were saved, and stops at every field the game has to handle. Without it the
// level's fields pass through scratch savefiles (loading.dm), with the same
// result.

/map_storage
	// Number of the open level stream while its entries load through the
	// library, and the level's index file.
	var/tmp/loading_native = null
	var/tmp/savefile/loading_native_file = null
	// Things the library restored on the last level loaded.
	var/tmp/entries_restored_natively = 0

// The library asks for a saved type by name.
/proc/savestream_type(name)
	return text2path(name)

/map_storage/start_native_load(savefile/F)
	stop_native_load()
	entries_restored_natively = 0
	var/datum/level_segment_reader/stream/R = level_segments(F)
	if(!istype(R) || !R.stream || !start_native_fields(R.stream) || !persistence_native_restore || !persistence_native_allowed) return
	if(persistence_counts_skips()) return
	loading_native = text2num(R.stream.id)
	loading_native_file = F
	R.one_by_one = TRUE

/map_storage/stop_native_load()
	loading_native = null
	loading_native_file = null
	var/datum/level_segment_reader/stream/R = segment_reader
	if(istype(R)) R.one_by_one = FALSE

// Entry ref's type and the names of its saved fields, or null when its fields
// have to be read from a savefile. Living things read more than their fields
// there as they are restored.
/map_storage/native_entry(savefile/F, ref)
	if(!loading_native || (F != loading_native_file && !segment_reader.owns_file(F))) return null
	. = NATIVE_CALL(persistence_native_entry)(loading_native, isnum(ref) ? ref : text2num(ref))
	if(. && ispath(.[1], /mob/living)) return null

/map_storage/load_native_entry_fields(ind, datum/object, list/saved_fields, nocontents, lag_fix)
	var/savefile/level_file = loading_native_file
	var/datum/level_segment_reader/stream/R = segment_reader
	var/ref = isnum(ind) ? ind : text2num(ind)
	var/nextContents = nocontents ? 2 : null
	var/table = persistence_native_table(object)
	if(!table) throw EXCEPTION("No field table for saved entry [ind] ([object.type])")
	entries_restored_natively++
	saved_fields.Cut(1, 2) // the type
	var/list/legacy_lazy_fields = null
	// Only a field set to a datum can hold a lazy reference of its own.
	var/list/linked_fields = list()
	var/place = 0
	while(TRUE)
		var/list/left = NATIVE_CALL(persistence_native_restore)(loading_native, object, table, ref, place, loaded_lists, existing_references)
		if(isnull(left)) break
		if(!islist(left)) throw EXCEPTION("Saved entry [ind] ([object.type]) could not be restored")
		place = left[1]
		var/v = left[2]
		var/kind = left[3]
		var/value = left[4]
		if(left[5])
			call_ext(native_library, "byond:savestream_flags")(table, list(v), list(persistence_native_flag(object, v, object.persistence_field_allowlist())))
		if(lazy_field_saved_raw(object, v, saved_fields))
			legacy_lazy_fields = (legacy_lazy_fields || list()) + v
			object.set_lazy_field(v, null) // drops a link its New() made
		else if(persistence_runtime_field(object, v))
			continue
		switch(v)
			if("type", "loc", "locs", "pixloc", "contents", "vars", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
				continue
		if(v != "content" && !persistence_type_vars(object)[v])
			persistence_note_removed_field(object, v)
			continue
		if(kind == "ask")
			value = R.stream.get("[entry_path(level_file, ref)]/[v]")
			if(v == "content") kind = "content"
		if(v == "content")
			if(kind != "content") throw EXCEPTION("Invalid saved contents of entry [ind] ([object.type])")
			if(nocontents != 2)
				var/list/refs = clear_for_saved_contents(object, value, 3)
				for(var/x in refs)
					Load_Entry(level_file, x, null, object, nocontents = nextContents, lag_fix = lag_fix)
		else if(kind == "value")
			object.vars[v] = value
		else if(kind == "ask" && is_level_link_value(value))
			// The target may be on a later level; assign after all levels load.
			loading_level_link_fields += list(list(object, v, level_link_row(value)))
		else
			if(kind == "entry") linked_fields += v
			object.vars[v] = decode_saved_value(level_file, kind == "ask" ? value : list("kind" = kind, "ref" = value))
		TICK_CHECK
	finish_entry_fields(object, saved_fields, linked_fields, legacy_lazy_fields)
	return object

#undef NATIVE_FIELD_RUNTIME
#undef NATIVE_FIELD_ASK
#undef NATIVE_FIELD_DEFAULT
#undef NATIVE_FIELD_NO_NULL
#undef NATIVE_FIELD_UNKNOWN
#undef NATIVE_FIELD_LOAD_ASK
#undef NATIVE_CALL
