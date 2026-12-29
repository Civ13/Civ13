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
var/global/persistence_native_list = null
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
		if(findtext(version, "lists=1"))
			persistence_native_list = load_ext(library.lib, "byond:savestream_list")
		if(findtext(version, "things=1"))
			persistence_native_export = load_ext(library.lib, "byond:savestream_export")
			persistence_native_ground = load_ext(library.lib, "byond:savestream_ground")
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
	persistence_native_list = null
	persistence_native_export = null
	persistence_native_ground = null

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

// The library puts a link to a datum into its field by itself unless this says
// TRUE for the datum's type: a lazy reference has to learn its owner, which
// finish_entry_fields() sees to.
/proc/savestream_look_again(type)
	return ispath(type, /datum/lazy_ref)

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

// Saved list id with its items decoded, or null when it has to be read from a
// savefile. The list is known by its number before its items are, since they
// can lead back to it.
/map_storage/load_native_list(savefile/F, id)
	if(!loading_native || !persistence_native_list || (F != loading_native_file && !segment_reader.owns_file(F))) return null
	var/list/rows = NATIVE_CALL(persistence_native_list)(loading_native, isnum(id) ? id : text2num(id), loaded_lists)
	if(!islist(rows)) return null
	if(rows.len == 1) return rows[1] // plain values only, and in loaded_lists already
	. = list()
	loaded_lists["[id]"] = .
	var/list/L = .
	for(var/i = 1, i <= rows.len, i += 4)
		var/key = native_list_item(F, id, i, "key", rows[i], rows[i + 1])
		var/associated_value = native_list_item(F, id, i, "value", rows[i + 2], rows[i + 3])
		L.len++
		L[L.len] = key
		if(!isnum(key) && !isnull(associated_value))
			L[key] = associated_value

/map_storage/proc/native_list_item(savefile/F, id, row, half, kind, value)
	if(kind == "value") return value
	if(kind != "ask") return decode_saved_value(F, list("kind" = kind, "ref" = value))
	var/datum/level_segment_reader/stream/R = segment_reader
	return decode_saved_value(F, R.stream.get("/lists/[num2text(isnum(id) ? id : text2num(id), 12)]/[(row + 3) / 4]/[half]"))

/map_storage/load_native_entry_fields(ind, datum/object, list/saved_fields, nocontents, lag_fix)
	var/savefile/level_file = loading_native_file
	var/datum/level_segment_reader/stream/R = segment_reader
	var/ref = isnum(ind) ? ind : text2num(ind)
	var/nextContents = nocontents ? 2 : null
	var/table = persistence_native_tables[object.type] || persistence_native_table(object)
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
		if(v == "content")
			if(kind == "ask") value = R.stream.get("[entry_path(level_file, ref)]/[v]")
			else if(kind != "content") throw EXCEPTION("Invalid saved contents of entry [ind] ([object.type])")
			if(nocontents != 2)
				var/list/refs = clear_for_saved_contents(object, value, 3)
				for(var/x in refs)
					Load_Entry(level_file, x, null, object, nocontents = nextContents, lag_fix = lag_fix)
			TICK_CHECK
			continue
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
		if(!persistence_type_vars(object)[v])
			persistence_note_removed_field(object, v)
			continue
		if(kind == "ask")
			value = R.stream.get("[entry_path(level_file, ref)]/[v]")
		if(kind == "value")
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

// ---- Whole things ----
//
// The library writes a tile with everything on it, everything inside that and
// all their fields lead to in one call (savestream_things.h), as
// export_saved_entry() would: the same entries, numbers and order. It knows a
// type by what native_thing_type() says of it. People, animals and the types
// below stay in DM, and so does a single value only the game can write.

// load_ext() handle, or null while DM exports each entry.
var/global/persistence_native_export = null
var/global/persistence_native_ground = null

// What a type is to the library (savestream_things.h).
#define NATIVE_THING_GAME 1
#define NATIVE_THING_NEVER 2
#define NATIVE_THING_LISTED 4
#define NATIVE_THING_OBJ 8
#define NATIVE_THING_MOVABLE 16
#define NATIVE_THING_ATOM 32
#define NATIVE_THING_ASKS 64
#define NATIVE_THING_LISTS 128

// Types with a get_saved_vars() of their own: the library asks the thing.
// Turfs are not among them; native_thing_type() names what theirs add
// (tests/save_policy/test_native_things.py keeps both in step with the code).
/proc/persistence_native_asking_types()
	return list(
		"/obj/item/weapon/starterjar", "/obj/structure/oilwell", "/obj/structure/gas_works/gas_wellhead",
		"/obj/structure/oil_spring", "/obj/structure/oil_derrick", "/obj/item/weapon/geiger_counter", "/obj/effect",
		"/obj/structure/wild/tree/live_tree/willow", "/obj/structure/wild/flowers/wild_herb", "/obj/structure/drill",
		"/obj/structure/battery", "/obj/structure/stone_crusher", "/obj/structure/castle_overhang/hoarding",
		"/obj/structure/multiz/ladder/ww2/tunneltop", "/obj/machinery", "/obj/structure/wild/berrybush", "/obj/roof",
		"/obj/foraging_cell", "/obj/structure/wild/forage", "/obj/structure/wild/fern",
		"/obj/structure/wild/tree_stump/regrowing", "/obj/structure/wild/tree/cactus")

// Types only DM exports: a before_save_context() that moves goods about as it
// is saved, and a fire, which must stop the save.
/proc/persistence_native_game_types()
	return list("/mob", "/area", "/obj/map_metadata", "/obj/structure/dehydrator", "/obj/effect/fire")

/proc/persistence_native_is_a(datum/D, list/names)
	for(var/name in names)
		if(istype(D, text2path(name))) return TRUE
	return FALSE

// Tells the library how things of D's type are saved.
/map_storage/proc/native_thing_type(datum/D, list/default_lists = null)
	var/kind = 0
	for(var/ignored in ignore_types)
		if(istype(D, ignored)) kind |= NATIVE_THING_NEVER
	if(persistence_native_is_a(D, persistence_native_game_types())) kind |= NATIVE_THING_GAME
	if(istype(D, /obj)) kind |= NATIVE_THING_OBJ
	if(istype(D, /atom/movable)) kind |= NATIVE_THING_MOVABLE
	if(istype(D, /atom)) kind |= NATIVE_THING_ATOM
	if(istype(D, /obj/item)) kind |= NATIVE_THING_LISTS
	if(persistence_native_is_a(D, persistence_native_asking_types())) kind |= NATIVE_THING_ASKS
	var/list/names = null
	var/list/extras = null
	if(D.persistence_uses_field_allowlist())
		kind |= NATIVE_THING_LISTED
		names = D.persistence_field_allowlist()
		if(istype(D, /atom/movable)) extras = list("persistent_id", "persistent_id")
		else if(isturf(D))
			extras = list()
			for(var/field in list("terrain_grade", "weather_snow", "pollution"))
				if(field in D.vars) extras += list(field, field)
			if("irrigation" in D.vars) extras += list("irrigation", null)
			if(istype(D, /turf/floor/dirt)) extras += list(null, "soil_nutrition")
	var/table = persistence_native_table(D)
	if(!table || !call_ext(native_library, "byond:savestream_type")(D, table, kind, names, extras, default_lists))
		throw EXCEPTION("The save library refused type [D.type]")

/map_storage/native_saves_ready()
	return !isnull(persistence_native_changed) && !(persistence_active_operation && persistence_active_operation.debug_recovery)

/map_storage/start_native_things()
	// The first save of a world lists the animals before the library is asked.
	if(native_saves_ready()) moving_save_roots = list()
	if(!persistence_native_export) return
	if(!call_ext(native_library, "byond:savestream_things")(saving_native, src, world.maxz > 1 ? saving_z : null)) persistence_native_export = null

/map_storage/proc/answer_native_question(list/asked)
	var/datum/D = asked[2]
	switch(asked[1])
		if("type") native_thing_type(D)
		if("lists")
			var/list/defaults = list()
			for(var/key in list("attack_verb", "armor", "basematerials", "item_state_slots"))
				var/list/expected = persistence_item_static_list_default(D, key)
				if(expected) defaults += list(key, expected)
			native_thing_type(D, defaults)
		if("flags")
			var/list/fields = asked.Copy(3)
			var/list/flags = list()
			var/list/allowlist = D.persistence_field_allowlist()
			for(var/key in fields) flags += persistence_native_flag(D, key, allowlist)
			call_ext(native_library, "byond:savestream_flags")(persistence_native_table(D), fields, flags)

/map_storage/native_ground_ready()
	return persistence_native_ground && saving_native && !saving_stopped_native_things && !moving_save_chunk && !export_atomic

/map_storage/pass_native_ground(z, y, x, datum/sparse_baseline/base, datum/plain_cell_writer/plain)
	while(TRUE)
		. = NATIVE_CALL(persistence_native_ground)(saving_native, z, y, x, world.maxx, base.turf_type, base.area, plain ? TRUE : null)
		if(!islist(.)) throw EXCEPTION("The save library could not read the ground at [x],[y],[z]")
		if(isnum(.[1])) return
		answer_native_question(.)

/map_storage/learn_native_ground(number)
	call_ext(native_library, "byond:savestream_template")(number)

/map_storage/export_native_things(savefile/F, datum/A, given = 0)
	if(!persistence_native_export || saving_stopped_native_things || (saving_base && saving_base.keeps_map)) return 0
	var/first = saving_reference_pins.len + 1
	var/list/got
	while(TRUE)
		got = NATIVE_CALL(persistence_native_export)(saving_native, A, given || null, saving_reference_pins, saving_reference_pins.len, saving_list_pins, saving_list_pins.len, saving_export_stack.len)
		if(!islist(got))
			if(got) note_native_refusal(A)
			return 0
		if(islist(got[1])) break
		// Nothing was written: the library first has to know this of a type.
		answer_native_question(got)
	// The game's own books of what is saved.
	var/list/things = got[1]
	saving_reference_pins += things
	var/ref = first
	var/on_level = saving_z
	// Where things stood is only asked for by links from another level.
	var/one_level = world.maxz == 1
	// Which things the world's own records name. Read by name: fixtures compile this file with a graph of their own.
	var/datum/graph = durable_export
	var/alist/nodes = graph && ("atom_nodes" in graph.vars) ? graph.vars["atom_nodes"] : null
	for(var/datum/thing in things)
		saving_references[thing] = ref
		if(istype(thing, /atom/movable))
			if(!one_level) saving_world_movables[thing] = list("atom" = thing, "z" = on_level, "ref" = ref, "turf" = get_turf(thing), "storey" = storey_of(thing))
			if(saving_level_link_ids.len) bind_level_link(thing, ref)
			if(durable_export && (!nodes || nodes[thing])) durable_export.bind_entry(thing, on_level, ref, src)
		ref++
	if(ref != saving_reference_pins.len + 1) throw EXCEPTION("The save library numbered a thing that is gone")
	var/list/lists = got[2]
	ref = saving_list_pins.len
	saving_list_pins += lists
	for(var/i = 1, i <= lists.len, i++) saving_lists[lists[i]] = ref + i
	var/list/owners = got[3]
	for(var/i = 1, i <= owners.len, i += 2) saving_content_owners["[owners[i]]"] = owners[i + 1]
	. = given || first
	if(isturf(A)) capture_zone_cell(saving_segments ? saving_segments.index : F, A, .)
	var/list/put_off = got[4]
	for(var/i = 1, i <= put_off.len, i += 2)
		saving_deferred_entries += list(list(put_off[i], F, put_off[i + 1], save_entry_identity(put_off[i])))
	for(var/list/left in got[5]) export_left_fields(F, left)
	save_work_check()

// The library could not read or write something of A or of what A leads to, or a
// proc it called failed. It has taken back all it wrote of A, so DM writes A and
// raises the error itself if there is one. Logged once per type.
/map_storage/var/tmp/native_refusals = 0
/map_storage/var/tmp/list/native_refusals_logged = null

/map_storage/proc/note_native_refusal(datum/A)
	native_refusals++
	if(!native_refusals_logged) native_refusals_logged = list()
	if(native_refusals_logged[A.type]) return
	native_refusals_logged[A.type] = TRUE
	world.log << "World save: the save library could not write [A.type]; the game writes it instead."

// The fields of an entry that only DM can write, and its contents after them.
/map_storage/proc/export_left_fields(savefile/F, list/left)
	var/entry = left[1]
	var/datum/A = left[2]
	var/list/contents = left[3]
	if(!A) throw EXCEPTION("A thing disappeared during its capture")
	var/entry_dir = entry_path(F, entry)
	var/datum/save_export_frame/frame = new
	frame.exporter = src
	frame.file = F
	frame.source = A
	frame.source_identity = save_entry_identity(A)
	frame.entry = entry
	frame.entry_key = "[entry]"
	saving_export_frames[frame.entry_key] = frame
	saving_export_stack += frame
	try
		for(var/i = 4, i <= left.len, i++)
			var/v = left[i]
			var/raw = A.vars[v]
			if(v == "transform" && persistence_identity_matrix(raw) && persistence_default_transform_is_identity(A)) continue
			if(persistence_empty_engine_list_field(v) && (isnull(raw) || length(raw) == 0)) continue
			frame.current_field = v
			var/value
			if(persistence_default_scalar(raw)) value = raw
			else if(level_link_target(A, v, raw)) value = encode_level_link(raw)
			else if(v == "filters")
				var/list/live_filters = raw
				value = encode_saved_value(F, live_filters.Copy())
			else value = encode_saved_value(F, raw)
			if(islist(value) && value["kind"] == "value" && persistence_default_scalar(value["value"])) value = value["value"]
			frame.current_field = null
			require_export_frame(frame)
			put_saved_node(F, "[entry_dir]/[v]", value)
		if(contents)
			var/list/chunks = list()
			for(var/start = 1, start <= contents.len, start += 500)
				var/list/keys = list()
				for(var/child in contents.Copy(start, min(start + 500, contents.len + 1))) keys += "[child]"
				chunks += list2params(keys)
			put_saved_node(F, "[entry_dir]/content", chunks)
	catch(var/exception/e)
		release_export_frame(frame)
		throw e
	release_export_frame(frame)

// TRUE makes a save export every entry in DM, for comparisons and tests.
/map_storage/var/saving_stopped_native_things = FALSE

#undef NATIVE_THING_GAME
#undef NATIVE_THING_NEVER
#undef NATIVE_THING_LISTED
#undef NATIVE_THING_OBJ
#undef NATIVE_THING_MOVABLE
#undef NATIVE_THING_ATOM
#undef NATIVE_THING_ASKS
#undef NATIVE_THING_LISTS
#undef NATIVE_FIELD_RUNTIME
#undef NATIVE_FIELD_ASK
#undef NATIVE_FIELD_DEFAULT
#undef NATIVE_FIELD_NO_NULL
#undef NATIVE_FIELD_UNKNOWN
#undef NATIVE_FIELD_LOAD_ASK
#undef NATIVE_CALL
