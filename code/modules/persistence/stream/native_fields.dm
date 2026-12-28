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
// FALSE keeps saves in DM, for comparisons and tests.
var/global/persistence_native_allowed = TRUE

// How the library treats a field of a table (savestream_shim.c).
#define NATIVE_FIELD_RUNTIME 1
#define NATIVE_FIELD_ASK 2
#define NATIVE_FIELD_DEFAULT 4
#define NATIVE_FIELD_NO_NULL 8
#define NATIVE_FIELD_UNKNOWN 16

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
		if(!findtext(library.lib_call("savestream_version", list()), "native=1")) return FALSE
		if(!call_ext(library.lib, "byond:savestream_native")()) return FALSE
		call_ext(library.lib, "byond:savestream_tables_reset")()
		persistence_native_tables = list()
		persistence_native_put_fields = load_ext(library.lib, "byond:savestream_put_fields")
		persistence_native_put_value = load_ext(library.lib, "byond:savestream_put_value")
		persistence_native_put_scalars = load_ext(library.lib, "byond:savestream_put_scalars")
		persistence_native_changed = load_ext(library.lib, "byond:savestream_changed")
		persistence_native_reader = /proc/persistence_native_changes
	catch(var/exception/error)
		stop_native_fields()
		world.log << "Stream saves read fields in DM: [error]"
	return !isnull(persistence_native_changed)

/proc/stop_native_fields()
	persistence_native_reader = null
	persistence_native_changed = null
	persistence_native_put_fields = null
	persistence_native_put_value = null
	persistence_native_put_scalars = null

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

#undef NATIVE_FIELD_RUNTIME
#undef NATIVE_FIELD_ASK
#undef NATIVE_FIELD_DEFAULT
#undef NATIVE_FIELD_NO_NULL
#undef NATIVE_FIELD_UNKNOWN
#undef NATIVE_CALL
