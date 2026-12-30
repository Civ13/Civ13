//from https://github.com/Persistent-SS13/Persistent-SS13/blob/master/code/modules/world_save/Map%20Storage.dm
//7-september-2021

//////////////////////////////////
///PERSISTENCE STUFF/////////////
/////////////////////////////////

/obj/map_metadata/proc/reconcile_book_research_restore()
	if (!persistence || perschadplus || resourceresearch)
		return
	// The saved label identifies a book-mode generation. Other disabled clocks
	// may be intentional and must not be restarted from the flag alone.
	if (book_research_enabled())
		gamemode = "Persistent (Book Research)"
		if (hascall(src, "milestone_history_backfill"))
			call(src, "milestone_history_backfill")()
	else if (gamemode == "Persistent (Book Research)")
		gamemode = "Persistent (Auto-Research)"
		autoresearch = TRUE
		autoresearch_proc()

// age is the displayed epoch/date, not ordinal_age's technology tier. Only
// recognized BC epochs and canonical numeric years can be ordered here.
/obj/map_metadata/proc/apply_persistence_age_floor()
	if (!persistence)
		return
	// Book research climbs from 5000 B.C. by players alone: no floor, no clock.
	if (book_research_enabled())
		autoresearch = FALSE
		return
	if (age != "5000 B.C." && age != "313 B.C.")
		if (!istext(age))
			return
		var/year = text2num(age)
		if (isnull(year) || "[year]" != age || year >= 1943)
			return
	age = "1943"
	// Keep any independently advanced research tier. Mark the skipped epochs
	// complete so legacy research cannot send the displayed date backward.
	ordinal_age = max(ordinal_age, 6)
	age1_done = TRUE
	age2_done = TRUE
	age3_done = TRUE
	age4_done = TRUE
	age5_done = TRUE
	age6_done = TRUE

// The epoch names by ordinal age (0 = 5000 B.C. ... 9 = 2026), as the admin
// Set Custom Age verb offers them.
var/global/list/epoch_names = list("5000 B.C.", "313 B.C.", "1013", "1713", "1873", "1903", "1943", "1969", "2013", "2026")
var/global/list/epoch_default_research = list(0, 25, 50, 80, 105, 120, 145, 175, 210, 240)

// Sets the epoch to ordinal: its name, every earlier age marked done and the
// epoch's default research. Shared by Set Custom Age and regions following
// their mainland (shard_group.dm).
/obj/map_metadata/proc/set_epoch(ordinal)
	if (!isnum(ordinal) || ordinal < 0 || ordinal >= epoch_names.len)
		return FALSE
	ordinal_age = ordinal
	age = epoch_names[ordinal + 1]
	// Earlier ages count as done; a later age already done stays done, as the
	// Set Custom Age verb always did.
	if (ordinal >= 1) age1_done = TRUE
	if (ordinal >= 2) age2_done = TRUE
	if (ordinal >= 3) age3_done = TRUE
	if (ordinal >= 4) age4_done = TRUE
	if (ordinal >= 5) age5_done = TRUE
	if (ordinal >= 6) age6_done = TRUE
	if (ordinal >= 7) age7_done = TRUE
	if (ordinal >= 8) age8_done = TRUE
	if (ordinal >= 9) age9_done = TRUE
	if (ordinal >= 1)
		default_research = epoch_default_research[ordinal + 1]
	return TRUE

//needs to be defined for some atoms
/datum/proc/after_load()
	return
/datum/proc/before_save()
	return
// Called on import after every saved field is applied. saved_fields lists the
// field names the entry recorded, including runtime fields the loader skipped.
/datum/proc/persistence_import_fields(list/saved_fields)
	return

// Geographic metres, independent of native areas, climate and z-level height.
// Author fields are read once; the effective profile owns only copied scalars.
/obj/map_metadata
	var/elevation_default_metres = 0
	var/list/elevation_regions = null
	// Map-file form of elevation_regions for generated region maps, which
	// cannot carry nested lists: "x1 x2 y1 y2 z metres" rows joined by "|".
	// Used only when elevation_regions is unset.
	var/elevation_regions_text = null
	var/tmp/datum/elevation_profile/elevation_profile_cache

/proc/elevation_metres_valid(value)
	return isnum(value) && value >= -12000 && value <= 12000

/proc/elevation_coordinate_valid(value, limit)
	return isnum(value) && value >= 1 && value <= limit && value == round(value)

// Admission is O(R^2), with R <= 256; it never visits world turfs.
/proc/build_elevation_profile(default_metres, list/source_regions, maxx, maxy, maxz)
	if(!elevation_metres_valid(default_metres) || !islist(source_regions) || source_regions.len > 256)
		throw EXCEPTION("Invalid elevation profile")
	for(var/limit in list(maxx, maxy, maxz))
		if(!elevation_coordinate_valid(limit, 32767))
			throw EXCEPTION("Invalid elevation dimensions")
	var/datum/elevation_profile/profile = new
	profile.default_metres = default_metres
	for(var/entry in source_regions)
		if(!islist(entry) || !isnull(source_regions[entry]))
			throw EXCEPTION("Invalid elevation region record")
		var/list/row = entry
		if(row.len != 6)
			throw EXCEPTION("Invalid elevation region fields")
		for(var/key in list("x1", "x2", "y1", "y2", "z", "metres"))
			if(!(key in row))
				throw EXCEPTION("Missing elevation region field")
		if(!elevation_coordinate_valid(row["x1"], maxx) || !elevation_coordinate_valid(row["x2"], maxx) || !elevation_coordinate_valid(row["y1"], maxy) || !elevation_coordinate_valid(row["y2"], maxy) || !elevation_coordinate_valid(row["z"], maxz) || !elevation_metres_valid(row["metres"]) || row["x1"] > row["x2"] || row["y1"] > row["y2"])
			throw EXCEPTION("Invalid elevation region bounds")
		for(var/list/other in profile.regions)
			if(row["z"] == other["z"] && row["x1"] <= other["x2"] && row["x2"] >= other["x1"] && row["y1"] <= other["y2"] && row["y2"] >= other["y1"])
				throw EXCEPTION("Overlapping elevation regions")
		profile.regions += list(row.Copy())
	return profile

// Rows for build_elevation_profile, which still validates every bound.
/proc/elevation_regions_from_text(text)
	if(!istext(text))
		throw EXCEPTION("Invalid elevation region text")
	var/list/rows = list()
	if(!length(text))
		return rows
	var/list/records = splittext(text, "|")
	if(records.len > 256)
		throw EXCEPTION("Invalid elevation profile")
	for(var/record in records)
		var/list/fields = splittext(record, " ")
		if(fields.len != 6)
			throw EXCEPTION("Invalid elevation region fields")
		var/list/values = list()
		for(var/field in fields)
			var/value = text2num(field)
			if(!isnum(value) || "[value]" != field)
				throw EXCEPTION("Invalid elevation region number")
			values += value
		rows += list(list("x1" = values[1], "x2" = values[2], "y1" = values[3], "y2" = values[4], "z" = values[5], "metres" = values[6]))
	return rows

/datum/elevation_profile
	var/default_metres = 0
	var/list/regions = list()
	should_save = FALSE

// Bounded O(R) lookup, including edges. z selects a plane, never a height.
/datum/elevation_profile/proc/at(x, y, z)
	for(var/list/row in regions)
		if(z == row["z"] && x >= row["x1"] && x <= row["x2"] && y >= row["y1"] && y <= row["y2"])
			return row["metres"]
	return default_metres

/obj/map_metadata/proc/effective_elevation_profile()
	if(!elevation_profile_cache)
		var/list/source = elevation_regions
		if(isnull(source))
			source = list()
			if(!isnull(elevation_regions_text))
				source = elevation_regions_from_text(elevation_regions_text)
		elevation_profile_cache = build_elevation_profile(elevation_default_metres, source, world.maxx, world.maxy, world.maxz)
	return elevation_profile_cache

/proc/get_elevation(atom/location)
	var/turf/T = get_turf(location)
	if(!T || !map)
		return 0
	var/datum/elevation_profile/profile = map.effective_elevation_profile()
	return profile.at(T.x, T.y, T.z)

/obj/map_metadata/proc/elevation_snapshot()
	var/datum/elevation_profile/profile = effective_elevation_profile()
	// Revalidate against current dimensions, and detach every row from live state.
	var/datum/elevation_profile/copy = build_elevation_profile(profile.default_metres, profile.regions, world.maxx, world.maxy, world.maxz)
	return list("version" = 1, "maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "default_metres" = copy.default_metres, "regions" = copy.regions)

/proc/elevation_profile_from_snapshot(list/snapshot, maxx, maxy, maxz)
	if(!islist(snapshot) || snapshot.len != 6)
		throw EXCEPTION("Invalid saved elevation snapshot")
	var/list/state = snapshot
	for(var/key in list("version", "maxx", "maxy", "maxz", "default_metres", "regions"))
		if(!(key in state))
			throw EXCEPTION("Missing saved elevation field")
	if(state["version"] != 1 || state["maxx"] != maxx || state["maxy"] != maxy || state["maxz"] != maxz)
		throw EXCEPTION("Saved elevation dimensions or version differ")
	return build_elevation_profile(state["default_metres"], state["regions"], maxx, maxy, maxz)

/obj/map_metadata/proc/restore_elevation_snapshot(list/round_state, maxx, maxy, maxz)
	var/datum/elevation_profile/profile
	if("elevation" in round_state)
		profile = elevation_profile_from_snapshot(round_state["elevation"], maxx, maxy, maxz)
	else
		// Legacy saves predate elevation, even if newer map defaults add it.
		profile = build_elevation_profile(0, list(), maxx, maxy, maxz)
	// Replace the effective profile only after the complete snapshot is valid.
	elevation_profile_cache = profile

// Nonzero only while the loader constructs a saved atom whose owner fields
// are not decoded yet. Orphan cleanup in constructors must wait for them.
var/global/persistence_saved_atom_construction = 0
// Latest completed save: generation and persistence_save_stamp() (last_save_status.dm).
var/global/list/persistence_last_save = null

// Custom persistence iterates vars, tmp ones included, so a field declared
// var/tmp is excluded here: it is process-local, as every author who declares
// it expects. Other runtime fields require explicit exclusion in overrides.
// Omit only known process-local state, on export and historical import, without
// mutating the live value. Unknown object links still require integrity validation;
// never drop a relationship merely because it points to another z-level.
/datum/proc/persistence_runtime_var(key)
	// Weak handles cache native references from this process, never durable IDs.
	// Pending timers belong to this process too: the core keeps them in a tmp var.
	return key == "persistence_export_frame" || key == "weak_reference" || persistence_declared_tmp(src, key)

// Engine built-ins that BYOND marks tmp. The saver and loader handle these
// themselves (position, appearance, bounds), so their treatment is unchanged.
var/global/list/persistence_builtin_tmp_vars = persistence_builtin_tmp_vars_table()
/proc/persistence_builtin_tmp_vars_table()
	return list(
	"loc" = TRUE, "x" = TRUE, "y" = TRUE, "z" = TRUE,
	"locs" = TRUE, "bound_x" = TRUE, "bound_y" = TRUE, "bound_width" = TRUE,
	"bound_height" = TRUE, "vis_locs" = TRUE, "pixloc" = TRUE, "visibility" = TRUE,
	"verbs" = TRUE, "group" = TRUE, "type" = TRUE,
	"parent_type" = TRUE, "vars" = TRUE, "key" = TRUE, "ckey" = TRUE, "client" = TRUE,
	"mouse_drag_pointer" = TRUE, "mouse_drop_pointer" = TRUE, "mouse_opacity" = TRUE,
	"mouse_over_pointer" = TRUE, "particles" = TRUE, "pixel_step_size" = TRUE)

// TRUE for a field declared var/tmp in game code. issaved() answers from the
// declaration, so the answer depends only on the type and key and is cached
// with the rest of persistence_runtime_var. A field the type no longer has
// (an old save's removed var) is not tmp.
/proc/persistence_declared_tmp(datum/D, key)
	if (persistence_builtin_tmp_vars[key] || !persistence_type_vars(D)[key])
		return FALSE
	return !issaved(D.vars[key])

// TRUE when value is an identity /matrix (no scale, shear, rotation or offset).
/proc/persistence_identity_matrix(value)
	if (!istype(value, /matrix))
		return FALSE
	var/matrix/M = value
	return M.a == 1 && M.b == 0 && M.c == 0 && M.d == 0 && M.e == 1 && M.f == 0

// Saveable types whose New() assigns a non-identity transform even under
// restore, so omitting an identity transform would rotate/scale them on load.
/proc/persistence_default_transform_is_identity(atom/A)
	var/init_transform = initial(A.vars["transform"])
	if (!isnull(init_transform) && !persistence_identity_matrix(init_transform))
		return FALSE
	var/static/list/non_identity_ctor_types = null
	if (!non_identity_ctor_types)
		non_identity_ctor_types = list()
		for (var/path_text in list(
			"/obj/structure/poster/religious",
			"/obj/item/weapon/cigbutt",
			"/obj/structure/payload",
			"/obj/structure/raider_engine"
		))
			var/resolved = text2path(path_text)
			if (resolved)
				non_identity_ctor_types += resolved
	for (var/T in non_identity_ctor_types)
		if (istype(A, T))
			return FALSE
	return TRUE

// Engine/forensic list fields whose compiled default is empty (null or len 0).
/proc/persistence_empty_engine_list_field(key)
	return key == "filters" || key == "vis_contents" || key == "fingerprintshidden"

// Lazily initialized per-type default snapshots for static /obj/item lists
// (kept null at boot for civ13-global-init-limit).
var/global/list/persistence_item_static_list_defaults = null

// TRUE when value matches the restore-constructor default of an /obj/item's
// static list field (attack_verb, armor, basematerials, item_state_slots).
// Skips types whose New() has unsafe async or noisy side effects when qdel'd.
/proc/persistence_item_static_list_matches_default(datum/A, key, value)
	if (key != "attack_verb" && key != "armor" && key != "basematerials" && key != "item_state_slots")
		return FALSE
	if (!istype(A, /obj/item) || !islist(value) || !persistence_scalar_list(value))
		return FALSE
	var/list/expected = persistence_item_static_list_default(A, key)
	if (!expected)
		return FALSE
	var/list/actual = value
	return actual ~= expected

// The list one of those fields of A's type starts with, or null.
/proc/persistence_item_static_list_default(datum/A, key)
	if (!persistence_item_static_list_defaults)
		persistence_item_static_list_defaults = list()
	var/T = A.type
	var/defaults = persistence_item_static_list_defaults[T]
	if (isnull(defaults))
		defaults = persistence_build_item_static_list_defaults(T)
		persistence_item_static_list_defaults[T] = defaults
	if (!islist(defaults))
		return null
	var/list/expected = defaults[key]
	return islist(expected) ? expected : null

/proc/persistence_build_item_static_list_defaults(T)
	var/static/list/unsafe_roots = null
	if (!unsafe_roots)
		unsafe_roots = list()
		for (var/path_text in list(
			"/obj/item/weapon/reagent_containers/food/snacks",
			"/obj/item/organ",
			"/obj/item/weapon/paper/official",
			"/obj/item/weapon/book/holybook",
			"/obj/item/weapon/poster",
			"/obj/item/weapon/can/filled",
			"/obj/item/weapon/can/JPNMRE",
			"/obj/item/weapon/telephone/mobile/mobilefaction",
			"/obj/item/stack/material/bone"
		))
			var/resolved = text2path(path_text)
			if (resolved)
				unsafe_roots += resolved
	for (var/root in unsafe_roots)
		if (ispath(T, root))
			return FALSE
	var/obj/item/proto = null
	persistence_saved_atom_construction++
	try
		proto = new T(null)
	catch
		persistence_saved_atom_construction--
		return FALSE
	persistence_saved_atom_construction--
	if (!istype(proto) || proto.gc_destroyed)
		return FALSE
	var/list/snap = list()
	for (var/field in list("attack_verb", "armor", "basematerials", "item_state_slots"))
		if (!persistence_type_vars(proto)[field])
			continue
		var/val = proto.vars[field]
		if (islist(val) && persistence_scalar_list(val))
			var/list/L = val
			snap[field] = L.Copy()
	qdel(proto)
	return snap

// Durable links which may point at a movable on another level. Only top-level
// fields named here use the cross-level codec; every other field keeps the
// per-level rejection. Same-level values still use ordinary entry encoding.
/datum/proc/persistence_level_link_var(key)
	return FALSE

// Turfs, wild plants and plain objects save only their map_storage_saved_vars
// allowlist. Other datums save every field that differs from its default.
// Keep this in step with the partial test in get_saved_vars below.
/datum/proc/persistence_uses_field_allowlist()
	if (istype(src, /turf))
		return TRUE
	if (!istype(src, /obj))
		return FALSE
	return istype(src, /obj/structure/wild) || (!istype(src, /obj/item) && !istype(src, /obj/structure) && !istype(src, /obj/map_metadata) && !istype(src, /obj/covers))

// A value that equals its compiled default can be omitted and restored as
// initial(). Lists, datums and resources keep their saved envelopes.
/proc/persistence_default_scalar(value)
	return isnull(value) || isnum(value) || istext(value) || ispath(value)

// Value format 2 writes a scalar field raw instead of as a "value" envelope.
// Readers accept both. Returns the scalar, or a non-scalar envelope unchanged
// for the caller to reject; a raw non-scalar node is never valid.
/proc/persistence_saved_scalar(value)
	if(!islist(value))
		if(!persistence_default_scalar(value)) throw EXCEPTION("Invalid raw saved value")
		return value
	var/list/envelope = value
	if(envelope["kind"] != "value") return envelope
	return envelope["value"]

var/global/list/persistence_field_allowlists = list()

// The parsed map_storage_saved_vars allowlist, or null for changed-field types.
// Shared per allowlist text; callers must not modify it. Only these fields may
// be omitted at their default: get_saved_vars overrides add fields that readers
// such as roof preflight require to be present.
/datum/proc/persistence_field_allowlist()
	if (!persistence_uses_field_allowlist())
		return null
	var/list/allowlist = persistence_field_allowlists[map_storage_saved_vars]
	if (!allowlist)
		allowlist = list()
		allowlist |= params2list(map_storage_saved_vars)
		persistence_field_allowlists[map_storage_saved_vars] = allowlist
	return allowlist

/datum/proc/get_saved_vars()
	var/list/to_save = list()
	var/partial = FALSE

	if (!istype(src, /mob) && ((istype(src, /turf) || istype(src, /obj/structure/wild) || (!istype(src, /obj/item) && !istype(src, /obj/structure) && !istype(src, /obj/map_metadata) && !istype(src, /obj/covers)))))
		partial = TRUE
	if (istype(src, /datum) && !istype(src, /mob) && !istype(src, /obj) && !istype(src, /turf))
		partial = FALSE
	if (partial)
		to_save |= params2list(map_storage_saved_vars)
		// Something holds a lazy reference to it (core/core/datums/lazy_ref.dm).
		if (istype(src, /atom/movable))
			var/atom/movable/linked = src
			if (linked.persistent_id)
				to_save |= "persistent_id"
	else if (!persistence_counts_skips())
		to_save = persistence_changed_fields(src)
	else
		var/list/runtime_cache = persistence_runtime_var_cache[type]
		if (!runtime_cache)
			runtime_cache = list()
			persistence_runtime_var_cache[type] = runtime_cache
		// The long way, for a save that counts the fields it skips.
		for (var/key in src.vars)
#ifdef CIV13_VARIABLE_OBSERVABILITY
			// Every field is classified here, so this check uses the cache too.
			var/observed = null
			var/observed_instance = persistence_runtime_var_instance_keys[key]
			if (!observed_instance)
				observed = runtime_cache[key]
			if (isnull(observed))
				if (persistence_runtime_var(key))
					observed = TRUE
				else
					observed = FALSE
				if (!observed_instance)
					runtime_cache[key] = observed
			if (observed)
				variable_observability_skipped(src.vars[key])
				continue
#endif
			// Most fields still hold their compiled default: compare first, and
			// ask the per-type runtime-field filter only about changed ones.
			if (src.vars[key] != initial(src.vars[key]) && key != "verbs" && key != "locs" && key != "group")
				// Answers per type and field (see persistence_runtime_var_cache below).
				var/instance_key = persistence_runtime_var_instance_keys[key]
				var/cached = null
				if (!instance_key)
					cached = runtime_cache[key]
				if (isnull(cached))
					if (persistence_runtime_var(key))
						cached = TRUE
					else
						cached = FALSE
					if (!instance_key)
						runtime_cache[key] = cached
				if (cached)
					continue
				to_save |= key
			to_save |= "name"
	return to_save

// Set around a comparison of a cell with the shipped map (authored_baseline.dm),
// which asks every thing on a level for its changed fields at each save: those
// questions are no part of what a save skips.
var/global/persistence_reads_changes = FALSE

// The proc that asks the stream save library for a thing's changed fields
// (stream/native_fields.dm), or null while the loop below does the work.
var/global/persistence_native_reader = null

// TRUE while a save counts the fields it skips (variable_observability.dm).
/proc/persistence_counts_skips()
#ifdef CIV13_VARIABLE_OBSERVABILITY
	return !persistence_reads_changes && persistence_active_operation && persistence_active_operation.observability_collecting
#else
	return FALSE
#endif

// The fields of D that differ from their compiled default and can be saved,
// "name" first. The stream save library answers when it is there
// (stream/native_fields.dm), eight times as fast as the loop below.
/proc/persistence_changed_fields(datum/D)
	if (persistence_native_reader)
		. = call(persistence_native_reader)(D)
		if (.)
			for (var/key in persistence_runtime_var_instance_keys)
				if ((key in .) && D.persistence_runtime_var(key))
					. -= key
			return
	// By type: the fields it can save, each with its compiled default.
	var/static/list/tables = null
	if (!tables)
		tables = list()
	var/list/table = tables[D.type]
	if (!table)
		table = list()
		tables[D.type] = table
		for (var/key in D.vars)
			if (key == "verbs" || key == "locs" || key == "group" || key == "name" || key == "vars")
				continue
			if (persistence_runtime_var_instance_keys[key] || !persistence_runtime_field(D, key))
				table[key] = initial(D.vars[key])
	. = list("name")
	for (var/key in table)
		if (D.vars[key] != table[key] && (!persistence_runtime_var_instance_keys[key] || !D.persistence_runtime_var(key)))
			. += key

// Fields a running map works out again by itself (which cables a cable joins),
// so on a level that keeps its shipped map (/datum/sparse_baseline keeps_map)
// they are no change to a cell and are left out of a saved one. The answer may
// read the object: a link someone made by hand is a change, one the map makes
// is not.
/datum/proc/persistence_map_rebuilt_var(key)
	return FALSE

// Every field an override above names: the export asks about no other
// (tests/save_policy/test_runtime_var_cache.py keeps the two in step).
var/global/list/persistence_map_rebuilt_keys = null
/proc/persistence_map_rebuilt_fields()
	if (!persistence_map_rebuilt_keys)
		persistence_map_rebuilt_keys = list("powersource", "powered", "connections", "power_consumers", "powerflow", "currentflow", "on", "light_range", "light_color", "icon_state", "state", "density", "opacity", "locked", "persistent_id", "dock_x", "dock_y", "maptext")
	return persistence_map_rebuilt_keys

// get_saved_vars and the export (BuildVarDirectory) cache persistence_runtime_var
// per type and field. Overrides whose answer reads the instance must name those fields here, and
// tests/save_policy/test_runtime_var_cache.py fails on any new override that
// reads more than its key.
var/global/list/persistence_runtime_var_cache = list()
var/global/list/persistence_runtime_var_instance_keys = list("glide_size" = TRUE, "step_x" = TRUE, "step_y" = TRUE, "mind" = TRUE)

// D's type's answers, filled for every field in fields first. Instance fields
// are never cached and read as null, so the caller asks D itself.
/proc/persistence_runtime_var_type_cache(datum/D, list/fields)
	var/list/cache = persistence_runtime_var_cache[D.type]
	if (!cache)
		cache = list()
		persistence_runtime_var_cache[D.type] = cache
	for (var/key in fields)
		if (persistence_runtime_var_instance_keys[key] || !isnull(cache[key])) continue
		cache[key] = D.persistence_runtime_var(key) ? TRUE : FALSE
	return cache

// One field's answer through the same cache, for loops over a single datum's
// fields (sparse checks and imports). Instance fields always ask D.
/proc/persistence_runtime_field(datum/D, key)
	if (persistence_runtime_var_instance_keys[key])
		return D.persistence_runtime_var(key)
	var/list/cache = persistence_runtime_var_cache[D.type]
	if (!cache)
		cache = list()
		persistence_runtime_var_cache[D.type] = cache
	var/cached = cache[key]
	if (isnull(cached))
		cached = D.persistence_runtime_var(key) ? TRUE : FALSE
		cache[key] = cached
	return cached

// Every instance of a type has the same var names. `key in D.vars` scans the
// whole vars list (about 2 microseconds a field on an object), so field loops
// over many datums ask this per-type name table instead.
var/global/list/persistence_type_var_names = list()
/proc/persistence_type_vars(datum/D)
	var/list/names = persistence_type_var_names[D.type]
	if (!names)
		names = list()
		for (var/key in D.vars)
			names[key] = TRUE
		persistence_type_var_names[D.type] = names
	return names

// The composite appearance is not a supported saved datum. Restoring its null
// envelope resets independently restored fields such as transform and color.
/atom/persistence_runtime_var(key)
	switch(key)
		if ("appearance", "light", "light_sources")
			return TRUE
	return ..()

// A throw's target belongs to the live throwing processor, not the saved world.
// Apply on import too so historical references cannot recreate a foreign owner.
// The target atom (including a roofbuilder) remains independently saveable.
/atom/movable/persistence_runtime_var(key)
	// Minimal serializer fixtures may omit carriage type declarations.
	if (key == "glide_size" && ("carriage_glide_owner" in vars) && vars["carriage_glide_owner"])
		return TRUE
	// A glide a sailing craft holds is her pace, not the thing's (craft/glide.dm).
	if (key == "glide_size" && ("craft_glide_was" in vars) && vars["craft_glide_was"])
		return TRUE
	return key == "original_target" || key == "craft_glide_was" || key == "woodwork_owner" || key == "carriage_glide_owner" || key == "carriage_glide_previous" || key == "carriage_glide_applied" || key == "carriage_glide_step" || key == "throw_launch_source" || key == "throw_launch_dx" || key == "throw_launch_dy" || key == "throw_launch_x" || key == "throw_launch_y" || key == "throw_flight_token" || ..()

// Lighting graphs belong to the current map/owners and are rebuilt after import.
// The custom serializer enumerates tmp fields as well as durable fields.
/datum/light_source
	should_save = FALSE

/datum/lighting_corner
	should_save = FALSE

/atom/movable/lighting_overlay
	should_save = FALSE

/turf/persistence_runtime_var(key)
	if (key == "area_change_owner")
		return TRUE
	if (key == "snowfall_ground_index" || key == "snowfall_ground_generation" || key == "weather_snow_overlay" || key == "snowfall_snowy_index")
		return TRUE
	if (key == "pickaxe_mining_owner" || key == "mining_in_progress")
		return TRUE
	switch(key)
		if ("lighting_reserved", "affecting_lights", "lighting_overlay", "corners", "has_opaque_atom", "window_coeff_dirty", "next_calculate_window_coeff")
			return TRUE
	return ..()

// Author policy is not restored from an ordinary or historical area payload.
/area/persistence_runtime_var(key)
	return key == "lighting_reserved_clearance_enabled" || key == "persistence_zone_id" || ..()

// HUD objects belong to a client session and are rebuilt by the normal HUD path.
// The custom saver visits tmp vars too; exclude these on both export and import.
// Click/move deadlines and in-flight action locks belong to the running process.
// LAssailant, lastattacker and lastattacked are attack-log pointers that can
// name a mob on another z-level, which per-level saves reject, so one stale
// attacker would block every save. attack_log is admin history that is not
// kept across saves (Val, 2026-11-04). teleop is an admin ghost session link.
// Ignoring historical values during import leaves new mobs at their defaults,
// without resetting cooldowns or active actions on an existing live mob.
/mob/persistence_runtime_var(key)
	if (key == "lower_level_fall" || key == "jump_down_edge_target")
		return TRUE
	if (key == "mouth_covered")
		return TRUE
	if (key == "actions" || key == "grab_list" || key == "grabbed_by")
		return TRUE
	// Window index: keeps older saves from restoring the windows they hold.
	if (key == "open_uis")
		return TRUE
	if (key == "pickaxe_mining_action" || key == "next_animal_retaliation" || key == "LAssailant")
		return TRUE
	if (key == "bump_chop_target")
		return TRUE
	if (key == "lastattacker" || key == "lastattacked" || key == "attack_log" || key == "teleop")
		return TRUE
	// A body left by abandon mob, ghosting or a mind transfer keeps its mind
	// pointer, but the mind now belongs to mind.current, possibly on another
	// level. Only the mind's current body saves it. Minimal fixtures may lack
	// mind declarations, so read through vars.
	if (key == "mind" && ("mind" in vars))
		var/datum/owned_mind = vars["mind"]
		if (owned_mind && ("current" in owned_mind.vars) && owned_mind.vars["current"] != src)
			return TRUE
	switch(key)
		if ("s_active", "next_click", "next_move", "may_do_after", "may_do_mob", "can_build_recipe", "blackout_click_owner", "blackout_click_client_ref", "blackout_click_counts", "blackout_click_started", "blackout_click_expires", "hud_used", "HUDneed", "HUDinventory", "HUDfrippery", "HUDprocess", "HUDtech", "hands", "pullin", "purged", "i_select", "m_select", "zone_sel")
			return TRUE
	return ..()

/obj/screen
	should_save = FALSE

/datum/hud
	should_save = FALSE

// Actions and grabs are live ownership graphs, not inventory or world assets.
// Exclude whole graphs as well as mob indexes; legacy import rejects their
// types before constructors can require a client, assailant or victim.
/datum/action
	should_save = FALSE

/obj/item/weapon/grab
	should_save = FALSE

// Open windows belong to a connected client and are rebuilt when reopened.
// A saved window also dragged in whatever it showed: one open Crafting Atlas
// put the whole static catalog (68,516 lists, 28 MB) in the level file, and
// each restore left another copy for the next save. The catalog is read from
// UI/crafting-atlas.json at boot.
/datum/nanoui
	should_save = FALSE

/datum/topic_state
	should_save = FALSE

/datum/crafting_atlas_reference
	should_save = FALSE

/mob/living/simple_animal/hostile/persistence_runtime_var(key)
	return key == "target" || ..()

/mob/living/simple_animal/pet/persistence_runtime_var(key)
	return key == "movement_target" || key == "flee_target" || ..()

/mob/observer/ghost/persistence_runtime_var(key)
	return key == "following" || ..()

// Dirt uses the turf allowlist rather than the object changed-vars encoder.
// Preserve finite fertility across exports without serializing recovery tokens.
/turf/floor/dirt/get_saved_vars()
	. = ..()
	. |= "soil_nutrition"

var/map_storage/map_storage = new("SS13")

/proc/string_explode(var/string, var/separator = "")
	//writepanic("[__FILE__].[__LINE__] \\/proc/string_explode() called tick#: [world.time]")
	if(istext(string) && (istext(separator) || isnull(separator)))
		return splittext(string, separator)
        
/proc/start_watch()
	return TimeOfGame

/proc/stop_watch(wh)
	return round(0.1 * (TimeOfGame - wh), 0.1)

/proc/log_startup_progress(var/message)
	to_chat(world, "<span class='danger'>[message]</span>")

// The load's phases, timed like the save's (persistence_save_phase_log): where a start or a handover's standby spends
// the time before and between the levels (2026-11-13, sizing the Gaia handover).
/proc/persistence_load_phase_log(phase, started)
	var/now = world.timeofday
	var/elapsed = now - started
	if(elapsed < 0) elapsed += 864000 // midnight wrap
	var/text = "World load: [phase] took [round(elapsed / 10, 0.1)] s."
	world.log << text
	persistence_game_log(text)
	return now

//Key thing that stops lag. Cornerstone of performance in ss13, Just sitting here, in unsorted.dm.
/proc/stoplag()
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(operation && (operation.unwatched_until == world.timeofday || operation.unwatched_works_on())) return 0
	. = 1
	sleep(world.tick_lag)
	if(world.tick_usage > TICK_LIMIT_TO_RUN) //woke up, still not enough tick, sleep for more.
		. += 2
		sleep(world.tick_lag*2)
		if(world.tick_usage > TICK_LIMIT_TO_RUN) //woke up, STILL not enough tick, sleep for more.
			. += 4
			sleep(world.tick_lag*4)
			//you might be thinking of adding more steps to this, or making it use a loop and a counter var
			//	not worth it.

/*************************************************************************
ATOM ADDITIONS
**************************************************************************/
datum
	var
		load_contents = 0
		should_save = 1
		map_storage_saved_vars = ""
		safe_list_vars = ""
atom
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;id"
	load_contents = 1
/*************************************************************************
MAP STORAGE DATUM
**************************************************************************/
map_storage

	var
		// These are atom types for the map saver to ignore. Objects of these type will
		// not be saved with everything else.
		list/ignore_types = list(/mob/new_player, /atom/movable/lighting_overlay, /atom/movable/lighting_fullbright)

		// This text string is tacked onto all saved passwords so that their md5 values
		// will be different than what the password's hash would normally be, providing
		// a bit of extra protection against md5 hash directories.
		game_id = "SS13"

		// INTERNAL VARIABLES - SHOULD NOT BE ALTERED BY USERS

		// List of object types. This will be converted to params and encrypted when saved.
		list/object_reference = list()
		list/obj_references = list()
		// Keyed tables that grow to one entry per saved object use alist: a plain
		// assoc list slows each insert as it grows (400k inserts 50 s vs 11 s,
		// lookups 9.4 s vs 0.2 s on 516). Positional pin lists stay plain lists.
		list/existing_references = alist()
		list/saving_references = alist()
		list/saving_export_frames = alist()
		list/saving_export_stack = list()
		list/saving_content_owners = alist()
		list/saving_world_movables = alist()
		// Cross-level links: export rows pin their target until it is bound to
		// its own level entry. Import rows come from the validated round state.
		list/saving_level_links = list()
		list/saving_level_link_ids = list()
		list/validated_level_links
		list/loading_level_links
		list/loading_level_link_targets = list()
		list/loading_level_link_fields = list()
		var/saving_work = 0
		// Set per level by save_world_contents; see save_work_check.
		var/saving_unattended = FALSE
		var/saving_slice_start = 0
		list/all_loaded = list()
		list/found_types = list()
		list/saved_turfs = list()
		list/saving_lists = alist()
		list/saving_reference_pins = list()
		// Field references reserved past the export depth bound (saving.dm).
		list/saving_deferred_entries = list()
		list/saving_list_pins = list()
		list/loaded_lists = list()
		// Entries whose fields wait past the import depth bound (loading.dm).
		list/loading_deferred_entries = list()
		loading_entry_depth = 0
		// Stream level saves (level_stream.dm) hand each scratch segment to the
		// helper as savefile text. While a segment is open this maps the
		// absolute path of each node whose value does not survive that text
		// (text macros, infinities, resources) to that value; the writer
		// rewrites them natively. Null otherwise.
		list/saving_stream_native_paths
		// Per-level structural summaries of a stream save (saving.dm,
		// record_candidate_level_structure), keyed by "[z]". Candidate
		// validation reads these instead of walking the files back.
		list/saving_candidate_structure
		var/saving_z = 0
		// Wild animals this level's save left out (visited_areas.dm), by \ref.
		var/list/saving_skipped_wildlife = list()
		var/last_error = null
		// The last_error a failed save export set. A save failure leaves the
		// world as it was, so it must not hold character recovery the way a
		// failed load does (player_restoration_blocked).
		var/last_export_error = null
		// Wandering animals whose atomic capture overran its tick budget, by
		// "\ref[]" (never the atom itself). Later saves keep them on the
		// ordinary turf path so one heavy animal cannot fail every save.
		var/list/moving_save_demoted = list()
		// Admin VV diagnostic snapshots only. Never retain live objects here.
		var/list/last_save_reference_failure
		var/consecutive_save_failures = 0
		var/round_restored = FALSE
		var/per_pause = 200
		var/so_far = 0
	New(game_id, backdoor, ignore)
		..()
		if(game_id)
			src.game_id = game_id
		if(ignore)
			src.ignore_types = ignore
		return

/map_storage/persistence_runtime_var(key)
	if(key in list("moving_save_roots", "moving_save_chunk", "moving_save_demoted", "last_export_error")) return TRUE
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	if(key == "human_save_roots") return TRUE
#endif
	if(key == "consecutive_save_failures") return TRUE
	if(key == "saving_skipped_wildlife") return TRUE
	if(key in list("saving_level_links", "saving_level_link_ids", "validated_level_links", "loading_level_links", "loading_level_link_targets", "loading_level_link_fields")) return TRUE
	if(key in list("validated_roof_areas", "validated_roof_entries", "validated_roof_types", "validated_roof_instances", "validated_roof_absent", "restoring_roof_areas", "validated_roof_walk_levels", "validated_reachable_entries", "validated_entries_trusted")) return TRUE
	if(key in list("validated_zone_state", "validated_zones", "validated_zone_grid", "restored_zones", "zone_export_state", "zone_export_zones", "zone_export_pins", "zone_export_anchors", "zone_id_reservations", "zone_high_water", "zone_namespace", "zone_next_counter", "zone_export_generation", "zone_export_maxz", "zone_candidate_validation")) return TRUE
	if(key in list("last_save_reference_failure", "restore_policy", "restore_cleanup_error", "debug_recovery_hold", "debug_recovery_session")) return TRUE
#ifdef CIV13_VARIABLE_OBSERVABILITY
	if(key in list("last_variable_failure", "last_variable_operation")) return TRUE
#endif
	return ..()

// Native lookup references are process-local hints, not durable IDs. Operators
// must compare type/location before acting: deletion can later recycle a ref.
/map_storage/proc/reference_failure_snapshot(datum/value)
	var/list/snapshot = list("type" = value ? "[value.type]" : "none", "lookup_ref" = value ? "\ref[value]" : null, "native_x" = 0, "native_y" = 0, "native_z" = 0, "turf_x" = 0, "turf_y" = 0, "turf_z" = 0)
	if(istype(value, /atom))
		var/atom/A = value
		snapshot["native_x"] = A.x
		snapshot["native_y"] = A.y
		snapshot["native_z"] = A.z
		// A malformed containment cycle must not hang failure reporting.
		var/turf/T
		var/atom/location = A
		for(var/i = 1 to 8)
			if(!location) break
			if(isturf(location))
				T = location
				break
			location = location.loc
		if(T)
			snapshot["turf_x"] = T.x
			snapshot["turf_y"] = T.y
			snapshot["turf_z"] = T.z
	return snapshot

// Capture fixed structural context only after an existing child check fails.
// Never retain live refs, names, keys, arbitrary variables or inventory data.
/map_storage/proc/record_save_child_failure(atom/parent, atom/movable/child, child_entry)
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(!operation || !operation.current(src, "save")) return FALSE
	if(operation.debug_recovery) operation.debug_recovery.observe(parent, child, operation)
	var/list/source = list("type" = parent ? "[parent.type]" : "unavailable", "field" = "contents", "native_z" = parent ? parent.z : null)
	var/list/target = list("type" = child ? "[child.type]" : "unavailable", "native_z" = child ? child.z : null)
	last_save_reference_failure = list("schema_version" = 1, "kind" = "child_moved_or_disappeared", "operation_id" = operation.diagnostic_save_id, "generation" = operation.diagnostic_generation, "stage" = "capture_children", "captured_realtime" = world.realtime, "captured_world_time" = world.time, "saved_z" = saving_z, "current_entry" = child_entry, "child_state" = child ? "reference_available" : "reference_unavailable", "source" = source, "target" = target)
	return TRUE

// Capture only bounded schema context, never values, names or client data. Keep
// this record through failed-operation cleanup so one admin VV field is enough.
/map_storage/proc/record_save_reference_failure(kind, datum/target, current_entry = 0, first_z = 0, first_entry = 0)
	var/list/chain = list()
	for(var/i = max(1, saving_export_stack.len - 7), i <= saving_export_stack.len, i++)
		var/datum/save_export_frame/frame = saving_export_stack[i]
		var/valid_frame = istype(frame, /datum/save_export_frame)
		var/list/frame_snapshot = reference_failure_snapshot(valid_frame ? frame.source : null)
		frame_snapshot["field"] = valid_frame ? (istext(frame.current_field) ? copytext(frame.current_field, 1, 81) : "contents") : "unavailable"
		frame_snapshot["entry"] = valid_frame ? frame.entry : 0
		chain += list(frame_snapshot)
	last_save_reference_failure = list("schema_version" = 1, "kind" = kind, "captured_at" = time2text(world.realtime, "YYYY-MM-DD hh:mm:ss"), "captured_realtime" = world.realtime, "captured_world_time" = world.time, "saved_z" = saving_z, "current_entry" = current_entry, "first_z" = first_z, "first_entry" = first_entry, "source" = chain.len ? chain[chain.len] : reference_failure_snapshot(null), "target" = reference_failure_snapshot(target), "owner_chain" = chain, "owner_chain_truncated" = saving_export_stack.len > 8)
#ifdef CIV13_VARIABLE_OBSERVABILITY
	// Diagnostics cannot replace the serializer's original rejection.
	try
		variable_observability_capture(target)
	catch
		last_variable_failure = list("schema" = 1, "partial" = TRUE, "error" = "capture_failed")
#endif

// Drops the save/load bookkeeping references so qdel'd atoms can be garbage
// collected - these lists otherwise pin every atom they touched until the next
// save/load runs. Called after a save or load finishes, successfully or not.
/map_storage/proc/clear_bookkeeping()
	// Release low-memory segment handles (loading.dm). Isolated fixtures that
	// compile this file without the loader have no such fields.
	// Stream-backed handles also stop their helper process.
	if(hascall(src, "drop_segment_writer")) call(src, "drop_segment_writer")()
	if(hascall(src, "drop_segment_reader")) call(src, "drop_segment_reader")()
	if("saving_segments" in vars) vars["saving_segments"] = null
	if("segment_reader" in vars) vars["segment_reader"] = null
	moving_save_roots = list()
	moving_save_chunk = null
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	human_save_roots = list()
#endif
	for(var/datum/save_export_frame/frame in saving_export_stack.Copy())
		release_export_frame(frame)
	saving_export_frames = alist()
	saving_export_stack = list()
	saving_content_owners = alist()
	saving_world_movables = alist()
	saving_level_links = list()
	saving_level_link_ids = list()
	loading_level_links = null
	loading_level_link_targets = list()
	loading_level_link_fields = list()
	saving_work = 0
	saving_unattended = FALSE
	saving_slice_start = world.tick_usage
	saving_references = alist()
	existing_references = alist()
	loading_deferred_entries = list()
	loading_entry_depth = 0
	found_types = list()
	all_loaded = list()
	saving_lists = alist()
	saving_reference_pins = list()
	saving_deferred_entries = list()
	saving_list_pins = list()
	loaded_lists = list()
	saved_turfs = list()

// Returns true if the value is purely numeric, return false if there are non-numeric
// characters contained within the text string.
/map_storage/proc/IsNumeric(text)
	if(isnum(text))
		return 1
	for(var/n in 1 to length(text))
		var/ascii = text2ascii(text, n)
		if(ascii < 45 || ascii > 57)
			return 0
		if(ascii == 47)
			return 0
	return 1

// If the value is numeric, convert it to a number and return the number value. If
// the value is text, then return it as it is.
/map_storage/proc/Numeric(text)
	if(islist(text))
		return text
	if(IsNumeric(text))
		return text2num(text)
	else
		if(findtext(text, "e+"))
			var/list/nums = string_explode(text, "e+")
			if(nums.len > 1 && nums.len < 3)
				var/integer = text2num(nums[1])
				var/exp = text2num(nums[2])
				if(isnum(integer) && isnum(exp))
					return integer*10**exp
		return text

	// This is called when loading a map after all the verification and
	// password stuff is completed so that the map can have a fresh template
	// to work with.
/map_storage/var/tmp/list/standby_kept_objects
/map_storage/proc/ClearMap()
	// What a standby's turf preparation made with its turfs (standby_prepare.dm):
	// the load's own turf pass would have made the same things after this clear.
	var/list/kept = standby_kept_objects
	standby_kept_objects = null
	var/list/in_place = kept_level_cells
	sleep(1)
	world.log << "Clearing mobs..."
	for (var/mob/mob in world)
		// Lighting's runtime view singleton must outlive map contents.
		if (!istype(mob, /mob/new_player) && mob != dview_mob && !(kept && kept[mob]) && !(in_place && kept_in_place(mob, in_place)))
			qdel(mob)
	sleep(1)
	world.log << "Clearing objects..."
	for (var/obj/object in world)
		if(istype(object, /obj/map_metadata) || istype(object, /atom/movable/lighting_overlay) || istype(object, /atom/movable/lighting_fullbright))
			continue
		if(kept && kept[object])
			continue
		if(in_place && kept_in_place(object, in_place))
			continue
		qdel(object)
	return

/datum/data/record
	var/name = "record"
	var/size = 5.0
	var/list/fields = list(  )
	map_storage_saved_vars = "fields"
	safe_list_vars = "fields"
//////////////////////////////////////////
//////////////////GAMETICKER/////////////
//////////////////////////////////////////

var/global/persistence_save_in_progress = FALSE
var/global/datum/persistence_world_operation/persistence_active_operation
var/global/persistence_load_recovery_required = FALSE
// Observational startup state; it never authorizes or releases recovery.
var/global/persistence_startup_recovery_status
// Runtime-only identity changes on each accepted save or load, even when the
// operation completes before a waiting gameplay action wakes.
var/global/datum/persistence_admission_identity

// A world with a save on disk that it did not load ("unresolved": the import
// failed, or the save is for another map or incomplete) stays closed to
// players and never saves, so a fresh map cannot overwrite the real save. An
// admin Load Map that succeeds clears it (Val, 2026-11-17: "It should stay
// down until it can be loaded").
/proc/persistence_import_held()
	return persistence_startup_recovery_status == "unresolved"

// Lobby joins wait for a restart handover and for a save that did not load.
/proc/persistence_join_held()
	return persistence_restart.startup_hold || persistence_restart.busy || persistence_import_held()

/proc/persistence_admission_blocked()
	return persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required

// Call after a wait as well as before committing: a completed operation changes the identity.
/proc/persistence_admission_changed(datum/identity)
	return persistence_admission_blocked() || identity != persistence_admission_identity

/proc/persistence_save_active()
	return persistence_active_operation && persistence_active_operation.kind == "save"

// Sleep transfers are forbidden even on the same z during owned preparation,
// serialization and cleanup. Retain the legacy load/recovery admission hold.
/proc/persistence_sleep_transfer_blocked()
	return persistence_save_in_progress || persistence_save_active()

// A world load or save with nobody connected has no one to keep the game smooth for. Yielding
// at 80% of each tick left a fifth of the machine idle, so it yields one tick a second
// instead, which still answers the host's status requests. The first client to connect
// brings the ordinary yields back.
/datum/persistence_world_operation
	var/tmp/last_unwatched_yield = null
	// The tenth of a second for which unwatched_works_on() last said TRUE: past
	// the end of a tick it is asked at every step.
	var/tmp/unwatched_until = null

/// TRUE while the operation may work on past the end of the tick; FALSE when it must yield now.
/datum/persistence_world_operation/proc/unwatched_works_on()
	for(var/client/C) return FALSE
	var/now = world.timeofday
	// The absolute difference: the clock starts again at midnight.
	if(!isnull(last_unwatched_yield) && abs(now - last_unwatched_yield) < 10)
		unwatched_until = now
		return TRUE
	unwatched_until = null
	last_unwatched_yield = now
	return FALSE

// One admission point for verbs, automatic saves, lifecycle recovery and direct
// lower-level calls. The identity, not the legacy busy flag, owns release.
// Future custody-changing transfers must share this exclusion and durable-state
// reconciliation. This local patch still admits save/load only.
/proc/begin_persistence_operation(map_storage/storage, kind, datum/persistence_restart_transaction/transaction)
	if(!storage || !(kind in list("save", "load")) || persistence_active_operation || persistence_load_recovery_required || storage.dimension_recovery_required || storage.dimension_budget_hold || world_z_budget.active)
		return null
	if(kind == "save" && storage.debug_recovery_hold)
		return null
	// Preserve the last complete checkpoint if a ship only partially built.
	if(kind == "save" && storage.ship_placement_fault)
		return null
	if(transaction && transaction != persistence_restart) return null
	var/restart_owner = transaction == persistence_restart && transaction
	if(kind == "save" && persistence_restart.startup_hold) return null
	if(persistence_save_in_progress && !(restart_owner && persistence_restart.startup_hold)) return null
	if((persistence_restart.startup_hold || persistence_restart.busy || persistence_restart.exists()) && !restart_owner) return null
	// A tutorial region never saves (tutorial_region.dm).
	if(kind == "save" && tutorial_region_here()) return null
	// Practice rooms are never saved: close them and remove their level first.
	if(kind == "save" && !practice_rooms_close_for_save()) return null
	var/datum/persistence_world_operation/operation = new
	operation.storage = storage
	operation.kind = kind
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// Save motion can be admitted during maintenance only by this operation's
	// already-authorized restart owner, not merely by observing a busy flag.
	if(kind == "save") operation.restart_transaction = transaction
#endif
#ifdef CIV13_VARIABLE_OBSERVABILITY
	operation.observability_id = "operation-[++variable_observability_operation_sequence]"
	operation.observability_started = world.time
	operation.observability_collecting = variable_observability_enabled()
#endif
	persistence_active_operation = operation
	// A whole load can occur between samples, so reset the monitor at admission.
	if(kind == "load" && processes && processes.time_track)
		processes.time_track.ignore_load_dilation()
	persistence_save_in_progress = TRUE
	persistence_admission_identity = operation.admission_identity
	// Reserve admission before settling quiet held pull pairs, so their
	// movement callbacks cannot begin or overlap another operation. A coupled
	// native intent, interrupted pair or orphaned partial survivor still holds
	// positions; the unstarted reservation is then withdrawn.
	try
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if(kind == "save")
			var/list/humans = global.vars["human_mob_list"]
			if(!islist(humans) || humans.len > 8192)
				operation.withdraw()
				return null
			// Seal before the single bounded copy, before any save-work yield.
			operation.human_roster_sealed = TRUE
			operation.human_initial_roster = humans.Copy()
#endif
#ifdef CIV13_SUBTILE_PULL_PAIRS
		if(kind == "save" && (!subtile_pull_ownership.resolve_quiet("save_admission", operation) || !operation.current(storage, kind) || !subtile_pull_ownership.save_ready()))
			operation.withdraw()
			to_chat(world, SPAN_WARNING("Map save held: a smooth pull requires an aligned checkpoint."))
			return null
#endif
		if(kind == "save")
			to_chat(world, "<FONT color='yellow'><B>SAVING THE MAP. Stairs, ladders and other level changes are blocked until it finishes, and you are held still while your own level saves.</B></FONT>")
	catch(var/exception/admission_error)
		operation.withdraw()
		throw admission_error
	return operation

/datum/persistence_world_operation
	should_save = FALSE
	var/list/managed_join_effects
	var/list/managed_saved_deaths
	var/datum/admission_identity
	var/shutdown_save = FALSE // set by savemap() for restart-time saves
	var/tmp/list/level_reads = list() // what level_read() has of a load's levels
	var/map_storage/storage
	var/kind
	var/backend_started = FALSE
	var/contents_started = FALSE
	var/mutation_started = FALSE
	var/restoring_players = FALSE
	// Observational only; never used for admission or recovery decisions.
	var/diagnostic_phase = "admitted"
	var/diagnostic_save_id
	var/diagnostic_generation
	// Stall watchdog (save_watchdog.dm). world.time of the last save work and
	// of the last finished phase; abort_reason makes the next work check throw;
	// abandoned marks an operation the watchdog released, so its proc, if it
	// ever wakes, stops without touching a later save's state.
	var/progress_at = 0
	var/phase_at = 0
	var/last_phase = "admitted"
	var/abort_reason
	var/abandoned = FALSE
	var/datum/save_debug_recovery/debug_recovery
	var/datum/persistence_restore_policy/restore_policy
	var/datum/persistence_restore_attempt/restore_attempt
	var/restore_reserved = FALSE
	var/datum/persistence_restart_transaction/restart_transaction
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	var/human_roster_sealed = FALSE
	var/human_roster_changed = FALSE
	var/list/human_initial_roster
	var/list/human_roster_records
	// Binds legacy capsule validation to the generation being imported.
	var/human_direct_preflight_generation
	// Proof concerns saved candidate ownership, not transient live history.
	var/human_containment_coverage_complete = FALSE
#endif
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	var/list/human_spatial_requests = list()
	proc/track_human_spatial_request(datum/human_subtile_save_request/request)
		if(!current(storage, "save") || !request || request.operation != src || human_spatial_requests.len >= 8192) return FALSE
		human_spatial_requests += request
		return TRUE
	proc/release_human_spatial_requests()
		var/list/owned = human_spatial_requests
		human_spatial_requests = list()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		human_initial_roster = null
		human_roster_records = null
#endif
		for(var/datum/human_subtile_save_request/request in owned)
			if(request && request.operation == src)
				try
					request.release()
				catch(var/exception/release_error)
					world.log << "Human save request cleanup failed: [release_error]"
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// The proof concerns completed candidate entries, not later live state.
	proc/seal_human_containment_proof()
		human_containment_coverage_complete = FALSE
		if(!current(storage, "save") || human_roster_changed || !islist(human_roster_records)) throw EXCEPTION("Human roster proof has no stable owner")
		var/list/owned = list()
		for(var/datum/human_subtile_save_request/request in human_spatial_requests)
			if(!request || request.operation != src || !request.serialized || !request.spatial_attached || !request.encoded_origin_checked || !request.encoded_present_slots_checked || !request.reciprocal_links_checked || !request.encoded_anchor_checked || !request.encoded_links_checked)
				throw EXCEPTION("Human roster proof lacks an encoded check")
			var/key = "\ref[request]"
			if(owned[key]) throw EXCEPTION("Human roster request is duplicated")
			owned[key] = request
		var/matched = 0
		for(var/identity in human_roster_records)
			var/list/record = human_roster_records[identity]
			var/mob/living/human/H = record["atom"]
			if(!record["mode"])
				if(record["initial"] && H && !isDeleted(H) && H.should_save) throw EXCEPTION("Initial human was not represented in the candidate")
			else if(record["mode"] == "legacy")
				if(!record["ref"] || !record["parent_attached"] || !record["slots_checked"]) throw EXCEPTION("Legacy human candidate lacks a saved parent or checked slots")
			else if(record["mode"] == "spatial")
				var/datum/human_subtile_save_request/request = record["request"]
				if(!request || owned["\ref[request]"] != request || request.saved_ref != record["ref"] || !record["ref"]) throw EXCEPTION("Human spatial candidate lacks its request")
				matched++
			else
				throw EXCEPTION("Human roster has an unknown capture mode")
			storage.save_work_check()
		if(matched != human_spatial_requests.len || human_roster_changed || !current(storage, "save")) throw EXCEPTION("Human roster proof changed before completion")
		human_containment_coverage_complete = TRUE
		return TRUE
#endif
	proc/validate_human_spatial_candidates()
		if(!current(storage, "save")) throw EXCEPTION("Human spatial validation lost its save operation")
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if(human_roster_changed) throw EXCEPTION("Human roster changed during capture")
		if(!islist(human_roster_records)) throw EXCEPTION("Human roster coverage is unavailable")
		if(!human_containment_coverage_complete) throw EXCEPTION("Human roster capture or containment proof is incomplete")
#endif
		for(var/datum/human_subtile_save_request/request in human_spatial_requests)
			if(!request || request.operation != src || !request.captured || !islist(request.position) || !human_subtile_same(request.position, request.position))
				throw EXCEPTION("Human spatial request was not captured")
			if(!request.serialized || !request.spatial_attached || !request.encoded_origin_checked || !request.encoded_present_slots_checked || !request.reciprocal_links_checked || !request.encoded_anchor_checked || !request.encoded_links_checked)
				throw EXCEPTION("Human spatial candidate validation is incomplete")
		return TRUE
#endif
	proc/authorize_restore_mutation(map_storage/expected_storage)
		var/datum/persistence_restore_policy/expected_policy = restore_policy
		var/datum/persistence_restore_attempt/expected_attempt = restore_attempt
		if(!current(expected_storage, "load") || map_storage != expected_storage || restore_policy != expected_policy || restore_attempt != expected_attempt || expected_storage.restore_policy != expected_policy || (restore_attempt && (restore_attempt.storage != storage || restore_attempt.policy != restore_policy)))
			throw EXCEPTION("Restore attempt binding changed before mutation")
		if(restore_attempt && !restore_reserved)
			if(restore_attempt.before_mutation() != TRUE)
				throw EXCEPTION("Restore recovery reservation unavailable")
			restore_reserved = TRUE
		// Reservation callbacks can yield or replace the owner: recheck afterward.
		if(!current(expected_storage, "load") || map_storage != expected_storage || restore_policy != expected_policy || restore_attempt != expected_attempt || expected_storage.restore_policy != expected_policy || (restore_attempt && (restore_attempt.storage != storage || restore_attempt.policy != restore_policy)))
			throw EXCEPTION("Restore attempt binding changed before mutation")
		return TRUE
	proc/current(map_storage/expected_storage, expected_kind)
		return persistence_active_operation == src && storage == expected_storage && kind == expected_kind
	proc/enter_backend(map_storage/expected_storage, expected_kind)
		if(!current(expected_storage, expected_kind) || backend_started) return FALSE
		backend_started = TRUE
		if(kind == "load") mutation_started = TRUE
		return TRUE
	proc/enter_contents(map_storage/expected_storage, expected_kind)
		if(!current(expected_storage, expected_kind) || !backend_started || contents_started) return FALSE
		contents_started = TRUE
		return TRUE
	// Release an admission that never entered the backend.
	proc/withdraw()
		if(persistence_active_operation != src || backend_started) return FALSE
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
		release_human_spatial_requests()
#endif
		persistence_active_operation = null
		persistence_save_in_progress = persistence_load_recovery_required || storage.dimension_recovery_required || storage.dimension_budget_hold || persistence_restart.startup_hold
		return TRUE
	proc/finish(success)
		if(persistence_active_operation != src) return FALSE
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
		release_human_spatial_requests()
#endif
#ifdef CIV13_VARIABLE_OBSERVABILITY
		try
			storage.variable_observability_finish(src, success)
		catch
			// Observability must never strand operation ownership.
			storage.last_variable_operation = null
#endif
		if(!success && kind == "load" && mutation_started)
			persistence_load_recovery_required = TRUE
		persistence_release_all_levels()
		persistence_active_operation = null
		persistence_save_in_progress = persistence_load_recovery_required || storage.dimension_recovery_required || storage.dimension_budget_hold || persistence_restart.startup_hold
		// Links whose targets never arrived in this load are gone (lazy_ref.dm).
		// A failed load keeps its waits: guessing identities in a half-loaded world is not safe.
		if(kind == "load")
			lazy_ref_settle_waiting(success)
		return TRUE

/datum/persistence_world_operation/New()
	..()
	progress_at = world.time
	phase_at = world.time
	admission_identity = new /datum

// Direct calls acquire their own operation. A wrapper explicitly passes its
// existing identity; a second backend entry is rejected even with that identity.
/map_storage/proc/run_world_operation(kind, datum/persistence_world_operation/operation)
	var/owns_operation = !operation
	if(owns_operation) operation = begin_persistence_operation(src, kind)
	if(!operation) return FALSE
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// Direct imports must establish the same source proof before mutation as the
	// ticker wrapper. Historical formats remain subject to existing validation.
	if(owns_operation && kind == "load")
		try
			if(!prepare_saved_dimensions(null, operation) || !validate_world_save())
				cleanup_world_operation()
				operation.withdraw()
				return FALSE
		catch(var/exception/direct_preflight_error)
			cleanup_world_operation()
			operation.withdraw()
			throw direct_preflight_error
#endif
	if(!operation.enter_backend(src, kind)) return FALSE
	// A busy/rejected request must not erase the active save's failure context.
	if(kind == "save") last_save_reference_failure = null
#ifdef CIV13_VARIABLE_OBSERVABILITY
	if(kind == "save") last_variable_failure = null
#endif
	var/success = FALSE
	if(kind == "save") notify_world_save("started", operation)
	try
		if(kind == "save") success = save_world_contents(operation)
		else success = load_world_contents(operation)
	catch(var/exception/e)
		if(kind == "save") record_save_outcome(FALSE)
		if(kind == "save") notify_world_save("finished", operation, FALSE)
		if(owns_operation)
			cleanup_world_operation()
			if(operation.finish(FALSE) && kind == "save")
				report_save_child_capture_failure(operation)
		throw e
	if(kind == "save") record_save_outcome(success)
	if(kind == "save") notify_world_save("finished", operation, success)
	if(owns_operation)
		if(!success) cleanup_world_operation()
		operation.finish(success)
	return success

// Notify only the owner of this failed capture, after it has released admission.
// The retained record contains scalars only; a stale or unrelated record is silent.
/map_storage/proc/report_save_child_capture_failure(datum/persistence_world_operation/operation)
	try
		var/list/failure = last_save_reference_failure
		if(!operation || !istext(operation.diagnostic_save_id) || !islist(failure)) return
		if(failure["kind"] != "child_moved_or_disappeared" || failure["operation_id"] != operation.diagnostic_save_id) return
		message_admins("Save capture diagnostic: operation=[failure["operation_id"]] generation=[failure["generation"]] stage=[failure["stage"]] saved_z=[failure["saved_z"]] state=[failure["child_state"]]. Inspect map_storage.last_save_reference_failure for structural details.")
	catch
		// Notification failure must never replace the original export exception.
		world.log << "Save capture diagnostic delivery unavailable."

// Discord save notices (webhooks.dm). Probe builds may omit the webhook module,
// so resolve it at runtime; a missing or failing sink never touches the save.
// The outcome notice carries the wall time since the matching start notice.
var/global/world_save_notice_started = null
/proc/notify_world_save(event, datum/persistence_world_operation/operation, success = FALSE)
	var/shutdown = operation && operation.shutdown_save
	var/started = world_save_notice_started
	if(event == "started")
		world_save_notice_started = world.timeofday
		started = null
	else
		world_save_notice_started = null
		event = success ? "completed" : "failed"
	var/lod_hook = text2path(event == "started" ? "/proc/npc_lod_pause_for_save" : "/proc/npc_lod_resume_after_save")
	if(lod_hook)
		try
			call(lod_hook)()
		catch
			world.log << "NPC LOD save pause hook unavailable."
	var/activity = text2path("/proc/player_activity_world_save")
	if(activity)
		var/seconds = null
		if(event != "started" && isnum(started))
			var/elapsed = world.timeofday - started
			if(elapsed < 0) elapsed += 864000 // midnight wrap
			seconds = round(elapsed / 10, 0.1)
		try
			call(activity)(event, success, seconds)
		catch
			world.log << "Player activity save note unavailable."
	var/hook = text2path("/proc/webhook_send_world_save")
	if(!hook) return
	// Three saves an hour in every land would bury the channel: of the checkpoint's own only a failure is
	// posted. Read through vars: fixtures compile without occupied_checkpoint.dm.
	if(event != "failed" && !shutdown && ("persistence_checkpoint_running" in global.vars) && global.vars["persistence_checkpoint_running"]) return
	try
		call(hook)(event, shutdown, started)
	catch
		world.log << "World save notice unavailable."

// Count only admitted backend attempts, including direct Save_World calls.
// Keep notifications bounded and use the existing log/admin destinations.
/map_storage/proc/save_failure_alert_due(success)
	if(success)
		src.consecutive_save_failures = 0
		return FALSE
	src.consecutive_save_failures++
	return src.consecutive_save_failures == 3 || src.consecutive_save_failures % 10 == 0

/map_storage/proc/record_save_outcome(success)
	if(!save_failure_alert_due(success)) return
	try
		var/context = "no reference diagnostic"
		var/list/failure = last_save_reference_failure
		if(islist(failure))
			var/list/source = failure["source"]
			var/list/target = failure["target"]
			if(islist(source) && islist(target))
				context = "kind=[failure["kind"]] source=[source["type"]] field=[source["field"]] target=[target["type"]] saved_z=[failure["saved_z"]] target_z=[target["native_z"]]"
		var/message = "World save has failed [consecutive_save_failures] consecutive times: [context]. Inspect map_storage.last_save_reference_failure."
		world.log << message
		message_admins(message)
	catch
		// An unavailable notification sink must not strand save admission or
		// replace the original export exception. No lookup refs are published.
		world.log << "World-save failure alert could not be delivered."

// Cleanup can dispatch subtype code. Keep admission until every attempted
// cleanup finishes, and contain cleanup exceptions so release still occurs.
/map_storage/proc/cleanup_world_operation()
	clear_saved_zones()
	clear_zone_export()
	clear_saved_roof_areas()
	try
		clear_bookkeeping()
	catch(var/exception/e)
		restore_cleanup_error = "[restore_cleanup_error]; [e]"
		world.log << "World-save bookkeeping cleanup failed: [e]"
	try
		release_durable_world()
	catch(var/exception/durable_error)
		world.log << "World-save durable cleanup failed: [durable_error]"

/map_storage
	var/compiled_maxz = 0
	var/validation_maxz = 0
	var/dimension_bootstrap_busy = FALSE
	var/dimension_recovery_required = FALSE
	var/dimension_budget_hold = FALSE
	var/datum/new_z_reservation/dimension_reservation

/map_storage/proc/record_compiled_dimensions()
	if(!compiled_maxz) compiled_maxz = building_base_maxz()
	world_z_budget.record_compiled_dimensions()

/map_storage/proc/save_validation_maxz()
	return validation_maxz ? validation_maxz : world.maxz

/map_storage/proc/save_validation_coordinate(x, y, z)
	return isnum(x) && isnum(y) && isnum(z) && x == round(x) && y == round(y) && z == round(z) && x >= 1 && x <= world.maxx && y >= 1 && y <= world.maxy && z >= 1 && z <= save_validation_maxz()

/map_storage/proc/save_validation_area_type(x, y, z)
	if(!save_validation_coordinate(x, y, z)) return null
	if(validated_zone_state)
		var/list/zone = validated_zones[saved_zone_id(x, y, z)]
		return text2path(zone["type"])
	var/list/roof = validated_roof_areas["[x],[y],[z]"]
	if(roof && roof["area"]) return roof["area"]
	if(z > world.maxz) return world.area
	var/turf/T = locate(x, y, z)
	return T ? T.loc.type : null

/map_storage/proc/save_validation_area_key(x, y, z)
	if(!save_validation_coordinate(x, y, z)) return null
	if(validated_zone_state) return "zone:[saved_zone_id(x, y, z)]"
	var/area_type = save_validation_area_type(x, y, z)
	if(validated_roof_types["[area_type]"]) return "roof:[area_type]"
	if(z <= world.maxz)
		var/turf/T = locate(x, y, z)
		return T ? "\ref[T.loc]" : null
	var/area/A = locate(world.area)
	return A ? "\ref[A]" : "prospective:[world.area]"

// Attempts one savemap() call makes when each failed one failed on an animal
// (fail_save_on_animal in saving.dm).
#define PERSISTENCE_ANIMAL_SAVE_ATTEMPTS 4
// Retries already made by the savemap() call in progress.
/map_storage/var/tmp/save_animal_retries = 0

// shutdown: the server stops right after this save (players were warned), so
// the export yields only to queued work instead of sleeping whole ticks.
/datum/controller/gameticker/proc/savemap(datum/persistence_restart_transaction/transaction, datum/save_debug_recovery/debug_policy, shutdown = FALSE)
	// A lobby/setting-up world has no round to persist; restored rounds are PLAYING.
	if(current_state < GAME_STATE_PLAYING)
		return FALSE
	// A standby world that has not loaded the save must never write over it.
	if(persistence_restart && persistence_restart.standby && persistence_restart.startup_hold)
		world.log << "World save refused: this standby world has not loaded the save yet."
		return FALSE
	// Nor may a world whose save failed to load (persistence_import_held).
	if(persistence_import_held())
		map_storage.last_error = "World save refused: the saved world did not load; it is kept as it was until it can be loaded."
		world.log << map_storage.last_error
		return FALSE
	map_storage.wait_for_durable_world_settle()
	map_storage.save_animal_failure = null
	var/datum/persistence_world_operation/operation = begin_persistence_operation(map_storage, "save", transaction)
	if(!operation)
		map_storage.save_animal_retries = 0
		return FALSE
	operation.shutdown_save = shutdown || !!transaction
	if(debug_policy)
		if(transaction || !debug_policy.bind(operation))
			operation.withdraw()
			return FALSE
		operation.debug_recovery = debug_policy
		map_storage.last_error = null
	// What happens from here on may miss this save (unplayed_since_load.dm).
	var/progress = ("persistence_progress" in global.vars) ? global.vars["persistence_progress"] : null
	try
		var/watch = start_watch()
		sleep(5)
		if(!map_storage.run_world_operation("save", operation))
			throw EXCEPTION("Save_World did not complete")
		log_startup_progress("	Saved the map in [stop_watch(watch)]s.")
		// A completed save supersedes an earlier failed export.
		if(map_storage.last_export_error && map_storage.last_error == map_storage.last_export_error)
			map_storage.last_error = null
		map_storage.last_export_error = null
	catch(var/exception/e)
		// Released by the stall watchdog: its cleanup and report already ran,
		// and a later save may own the bookkeeping now.
		if(operation.abandoned)
			world.log << "Abandoned world save stopped: [e] on [e.file]:[e.line]"
			map_storage.save_animal_failure = null // Never retried over the watchdog.
			map_storage.save_animal_retries = 0
			return 0
		var/cleanup_ok = TRUE
		if(debug_policy)
			cleanup_ok = map_storage.debug_cleanup_owned(operation)
		else
			map_storage.cleanup_world_operation()
		map_storage.last_error = "[e] on [e.file]:[e.line]"
		map_storage.last_export_error = map_storage.last_error
		var/released = operation.finish(FALSE)
		if(debug_policy) debug_policy.finish_failure(operation, e, cleanup_ok, released)
		world.log << "World-save export failed: [map_storage.last_error]"
		message_admins("EXCEPTION IN MAP SAVING!! [e] on [e.file]:[e.line]")
		try
			var/list/failure = map_storage.last_save_reference_failure
			if(islist(failure) && failure["kind"] == "child_moved_or_disappeared")
				message_admins("Save capture diagnostic: operation=[failure["operation_id"]] generation=[failure["generation"]] stage=[failure["stage"]] saved_z=[failure["saved_z"]] state=[failure["child_state"]]. Inspect map_storage.last_save_reference_failure for structural details.")
		catch
			world.log << "Save capture diagnostic delivery unavailable."
		// An animal is never why a save fails (Val, 2026-11-14): the failed
		// attempt deleted it or took it off the moving path, so save again at
		// once. Bounded: each failed attempt costs its scratch memory.
		var/animal = map_storage.save_animal_failure
		map_storage.save_animal_failure = null
		if(animal && !debug_policy && map_storage.save_animal_retries < PERSISTENCE_ANIMAL_SAVE_ATTEMPTS - 1)
			map_storage.save_animal_retries++
			var/retry_line = "World save: the attempt failed on an animal, [animal]; saving again (retry [map_storage.save_animal_retries])."
			world.log << retry_line
			persistence_game_log(retry_line)
			return savemap(transaction, debug_policy, shutdown)
		map_storage.save_animal_retries = 0
		return 0
	map_storage.save_animal_retries = 0
	var/released_success = operation.finish(TRUE)
	if(debug_policy && (!released_success || !debug_policy.finish_success(operation)))
		debug_policy.stop_reason = "commit_outcome_unknown_owner_lost"
		return FALSE
	last_persistence_save_time = world.time
	// Players still online mark the session unsaved again on the next loop.
	// Read through vars: persistence fixtures compile without world.dm.
	if("persistence_played_since_save" in global.vars) global.vars["persistence_played_since_save"] = FALSE
	if("persistence_progress_saved" in global.vars) global.vars["persistence_progress_saved"] = progress
	return 1

// A save started during a passing world transition (the time-of-day lighting
// sweep, a season change, a weather sweep) waits up to ten minutes for it to
// finish instead of failing at capture. Stuck effects never settle, so the
// capture still refuses those.
/map_storage/proc/wait_for_durable_world_settle()
	// Called by name: persistence fixtures compile without the durable modules.
	if(!map || !hascall(map, "uses_durable_metadata") || !call(map, "uses_durable_metadata")()) return TRUE
	if(!hascall(src, "durable_world_transition") || !hascall(map, "durable_nomads_transients_active")) return TRUE
	var/until = world.time + 6000
	while(call(src, "durable_world_transition")(call(map, "durable_nomads_transients_active")()))
		if(call(src, "durable_world_effects_stuck")() || world.time >= until) return FALSE
		sleep(10)
	return TRUE

/map_storage
	var/tmp/datum/persistence_restore_policy/restore_policy
	var/tmp/debug_recovery_hold = FALSE
	// A partial ship arrival must not replace the last complete checkpoint.
	var/tmp/ship_placement_fault = FALSE
	var/tmp/datum/save_debug_recovery/debug_recovery_session
	var/tmp/restore_cleanup_error

// Wrapper custody only. No production provider or full restore proof exists.
/datum/persistence_restore_policy
	should_save = FALSE
	// A provider owns cleanup until it returns an attempt bound to both arguments.
	proc/begin_attempt(map_storage/storage)
		return null

/datum/persistence_restore_attempt
	should_save = FALSE
	var/map_storage/storage
	var/datum/persistence_restore_policy/policy
	proc/before_mutation()
		return FALSE
	proc/fail(phase, original_failure, mutation_started)
		return null
	proc/release_transients()
		// This never authorizes releasing recovery custody or publishing success.
		return FALSE
	persistence_runtime_var(key)
		return (key in list("storage", "policy")) || ..()

/datum/persistence_restore_failure
	should_save = FALSE
	var/datum/persistence_restore_attempt/attempt
	var/recovery_retained = FALSE
	persistence_runtime_var(key)
		return key == "attempt" || ..()

// Admission and restart ownership enclose optional extraction recovery custody.
/datum/controller/gameticker/proc/loadmap(datum/persistence_restart_transaction/transaction, list/expected_intent, datum/startup_ready)
	var/map_storage/storage = map_storage
	var/datum/persistence_world_operation/operation = begin_persistence_operation(storage, "load", transaction)
	if(!operation) return FALSE
	var/game_ready_hook = text2path("/proc/game_ready_startup_event")
	var/datum/ready_ticket = game_ready_hook ? call(game_ready_hook)("claim_load", startup_ready, operation, storage, transaction) : null
	var/ready_round
	var/ready_generation
	operation.restart_transaction = transaction
	// A handover's load that follows the save while the old world writes it: every part is
	// restored first, and the finished files are then checked and loaded over them as below.
	// By name: fixtures omit stream/live_handoff.dm.
	var/datum/followed = ("live_load" in storage.vars) ? storage.vars["live_load"] : null
	if(followed)
		try
			operation.diagnostic_phase = "follow"
			call(followed, "follow")(operation)
			expected_intent = call(transaction, "adopt_intent")()
		catch(var/exception/follow_error)
			var/follow_failure = "[follow_error] on [follow_error.file]:[follow_error.line]"
			call(followed, "close")()
			storage.cleanup_world_operation()
			storage.last_error = follow_failure
			if(game_ready_hook && ready_ticket) call(game_ready_hook)("load_failed", ready_ticket, operation)
			operation.finish(FALSE)
			world.log << "Loading beside the old world's save failed: [follow_failure]"
			return FALSE
	// Checks the save's files against their record and prepares this restore's own
	// (snapshot_custody.dm; fixtures omit it).
	var/custody_hook = text2path("/proc/snapshot_custody_restore_starting")
	var/custody_refusal = custody_hook ? call(custody_hook)(storage) : null
	var/custody_end_hook = text2path("/proc/snapshot_custody_restore_ended")
	var/datum/persistence_restore_policy/policy = storage.restore_policy
	operation.restore_policy = policy
	var/datum/persistence_restore_attempt/attempt
	var/attempt_owned = FALSE
	var/release_attempted = FALSE
	var/phase = "preflight"
	operation.diagnostic_phase = "preflight"
	storage.restore_cleanup_error = null
	var/load_phase_started = world.timeofday
	try
		if(custody_refusal) throw EXCEPTION(custody_refusal)
		if(policy)
			attempt = policy.begin_attempt(storage)
			if(!istype(attempt) || attempt.storage != storage || attempt.policy != policy)
				throw EXCEPTION("Restore provider unavailable or returned an unowned attempt")
			attempt_owned = TRUE
			operation.restore_attempt = attempt
		if(operation.restore_policy != policy || storage.restore_policy != policy || !operation.current(storage, "load"))
			throw EXCEPTION("Restore attempt binding changed before preflight")
		if(followed)
			if(!call(storage, "live_check_finished_save")(expected_intent, operation))
				throw EXCEPTION(storage.last_error ? storage.last_error : "World-save preflight rejected")
		else if(!storage.prepare_saved_dimensions(expected_intent, operation) || (!operation || storage.exact_validation_operation != operation) && !storage.validate_world_save())
			throw EXCEPTION(storage.last_error ? storage.last_error : "World-save preflight rejected")
		// Validated just above: compare the files' identity without a second walk.
		if(expected_intent && (!transaction || !transaction.matches(expected_intent, transaction.current_identity(FALSE))))
			throw EXCEPTION("Restart intent does not match the completed generation")
		load_phase_started = persistence_load_phase_log("preflight", load_phase_started)
		var/watch = start_watch()
		log_startup_progress("Starting map load...")
		var/list/saved_round = storage.read_round_state()
		if(ready_ticket)
			ready_round = saved_round["game_id"]
			ready_generation = saved_round["generation"]
		if(transaction && saved_round["generation"] != transaction.expected_generation)
			throw EXCEPTION("Restart generation changed before import")
		if(!followed) storage.require_durable_world_idle()
		operation.authorize_restore_mutation(storage)
		phase = "clear"
		operation.diagnostic_phase = "restore"
		operation.mutation_started = TRUE
		if(transaction) transaction.import_started = TRUE
		// Validated geography must be authoritative before replacement constructors.
		map.restore_elevation_snapshot(saved_round, world.maxx, world.maxy, storage.save_validation_maxz())
		if(!followed) // else done before its first part
			storage.begin_zone_restore(operation)
			storage.reset_player_restoration()
			storage.suspend_durable_world()
			invalidate_persistence_area_snapshots()
			storage.ClearMap()
		load_phase_started = persistence_load_phase_log("clearing the map", load_phase_started)
		phase = "world"
		if(!storage.run_world_operation("load", operation))
			throw EXCEPTION(storage.last_error ? storage.last_error : "World-save restoration rejected")
		load_phase_started = persistence_load_phase_log("levels", load_phase_started)
		phase = "metadata"
		operation.diagnostic_phase = "metadata"
		if(storage.load_map_metadata() != TRUE)
			throw EXCEPTION("World metadata restoration rejected")
		storage.restore_durable_world()
		map.reconcile_book_research_restore()
		// Apply the date floor after both legacy and durable metadata restoration.
		map.apply_persistence_age_floor()
		storage.restore_round_state(src, saved_round)
		storage.restore_zone_spawns()
		storage.restore_dug_levels_after_load()
		storage.restore_rock_faces_after_load()
		storage.settle_kept_levels()
		storage.map_record_restore(saved_round)
		load_phase_started = persistence_load_phase_log("metadata, durable world and round state", load_phase_started)
		if(attempt_owned)
			phase = "release"
			release_attempted = TRUE
			if(attempt.release_transients() != TRUE)
				throw EXCEPTION("Restore transient release rejected")
		if(!transaction)
			phase = "players"
			operation.diagnostic_phase = "players"
			operation.restoring_players = TRUE
			if(!storage.finish_player_restoration())
				throw EXCEPTION("Player restoration readiness was not confirmed")
		log_startup_progress("\tLoaded the map in [stop_watch(watch)]s.")
	catch(var/exception/e)
		var/primary_failure = "[e] on [e.file]:[e.line]"
		if(attempt_owned)
			try
				var/datum/persistence_restore_failure/outcome = attempt.fail(phase, primary_failure, operation.mutation_started)
				if(!istype(outcome) || outcome.attempt != attempt || (operation.mutation_started && outcome.recovery_retained != TRUE))
					throw EXCEPTION("Restore failure did not confirm retained recovery custody")
			catch(var/exception/failure_error)
				storage.restore_cleanup_error = "[failure_error]"
			if(!release_attempted)
				release_attempted = TRUE
				try
					if(attempt.release_transients() != TRUE)
						throw EXCEPTION("Restore transient cleanup rejected")
				catch(var/exception/release_error)
					storage.restore_cleanup_error = "[storage.restore_cleanup_error]; [release_error]"
		storage.cleanup_world_operation()
		try
			if(operation.mutation_started)
				storage.reset_player_restoration()
		catch(var/exception/reset_error)
			world.log << "World-save player cleanup failed: [reset_error]"
		storage.last_error = primary_failure
		if(game_ready_hook && ready_ticket) call(game_ready_hook)("load_failed", ready_ticket, operation)
		operation.finish(FALSE)
		if(custody_end_hook) call(custody_end_hook)(storage, attempt, FALSE)
		world.log << "World-save import failed: [storage.last_error]"
		message_admins("Import failed during restoration; restart from the original map before retrying: [e]")
		return FALSE
	if(operation.finish(TRUE) != TRUE)
		if(custody_end_hook) call(custody_end_hook)(storage, attempt, FALSE)
		if(game_ready_hook && ready_ticket) call(game_ready_hook)("load_failed", ready_ticket, operation)
		storage.last_error = "World-save operation release was not confirmed."
		persistence_startup_recovery_status = "unresolved"
		return FALSE
	if(custody_end_hook) call(custody_end_hook)(storage, attempt, TRUE)
	persistence_startup_recovery_status = null
	if(game_ready_hook && ready_ticket) call(game_ready_hook)("loaded", ready_ticket, operation, storage, transaction, ready_round, ready_generation)
	// Restart recovery reclaims waiting clients after consuming its intent.
	return 1

// The completion marker and each level carry the same generation nonce. Legacy
// markers have no historical round identity/clock; owned bodies allow a bounded
// phase-only fallback after the rest of their world has loaded successfully.
/map_storage/proc/capture_round_state(generation)
	if(ticker && ticker.current_state == GAME_STATE_SETTING_UP)
		throw EXCEPTION("Cannot save during fresh round setup")
	var/elapsed = (round_start_time || round_elapsed_offset) ? max(0, world.time - round_start_time) + round_elapsed_offset : 0
	var/phase = ticker ? ticker.current_state : GAME_STATE_PREGAME
	return list("version" = 1, "generation" = generation, "map" = map.ID, "maxx" = world.maxx, "maxy" = world.maxy, "maxz" = world.maxz, "game_id" = global.game_id, "state" = phase, "elapsed" = phase == GAME_STATE_PREGAME ? 0 : elapsed, "roundstart_time" = phase == GAME_STATE_PREGAME ? 0 : roundstart_time, "elevation" = map.elevation_snapshot())

// When the save finished, for the Status tab's "Last save" line. timeofday is
// precise but wraps daily; realtime counts the days (wall_clock_elapsed).
/proc/persistence_save_stamp()
	return list("utc" = time2text(world.timeofday, "YYYY-MM-DD hh:mm", 0), "timeofday" = world.timeofday, "realtime" = world.realtime)

/proc/valid_persistence_save_stamp(list/stamp)
	if(!islist(stamp) || stamp.len != 3 || !istext(stamp["utc"]) || length(stamp["utc"]) != 16) return FALSE
	if(!isnum(stamp["timeofday"]) || stamp["timeofday"] < 0 || stamp["timeofday"] > 864000) return FALSE
	return isnum(stamp["realtime"]) && stamp["realtime"] > 0

// Transfer storage hooks (tools/transfer_storage). The game build overrides
// these in transfer_bridge.dm; isolated fixtures keep these inert stubs.
/map_storage/proc/transfer_capture(generation)
	return null

/map_storage/proc/transfer_saved(list/capture)
	return

/map_storage/proc/transfer_loaded(list/round_state)
	return

// Where players have been (visited_areas.dm); isolated fixtures keep these
// inert stubs and their saves carry no "visited" record.
/map_storage/proc/visited_capture()
	return null

/map_storage/proc/visited_loaded(list/round_state)
	return

// What dead characters knew (research_tree/death_legacy.dm); fixtures keep
// these inert stubs and their saves carry no "death_legacy" record.
/map_storage/proc/death_legacy_capture()
	return null

/map_storage/proc/death_legacy_loaded(list/round_state)
	return

// What the running map keeps besides its cells and its settings (map_record.dm):
// plain lists, numbers and texts. By name: fixtures compile this file without it.
/map_storage/proc/map_record_capture()
	return map && hascall(map, "capture_map_record") ? call(map, "capture_map_record")() : null

/map_storage/proc/map_record_restore(list/round_state)
	if(("map_record" in round_state) && hascall(map, "map_record_loaded")) call(map, "map_record_loaded")(round_state["map_record"])

// Shape only; death_legacy_clean() bounds each record's contents on load.
/proc/valid_death_legacy_record(list/record)
	if(!islist(record) || record.len != 2 || !(record["version"] in list(1, 2))) return FALSE
	var/list/accounts = record["accounts"]
	if(!islist(accounts) || !accounts.len || accounts.len > 500) return FALSE
	for(var/account in accounts)
		if(!istext(account) || !length(account) || length(account) > 64) return FALSE
		var/list/one = accounts[account]
		if(!islist(one) || one.len > 32 || !isnum(one["at"]) || one["at"] <= 0) return FALSE
	return TRUE

// TRUE for a wild animal the save leaves out because no player has been near
// its chunk (visited_areas.dm); fixtures keep every animal.
/map_storage/proc/save_skips_wildlife(atom/movable/A)
	return FALSE

#define VISITED_CHUNK 16
// Shape only: "levels" holds one "0"/"1" text per saved level, one character
// per VISITED_CHUNK x VISITED_CHUNK chunk, row by row.
/proc/valid_visited_record(list/record, maxx, maxy, maxz)
	if(!islist(record) || record.len != 4 || record["version"] != 1 || record["chunk"] != VISITED_CHUNK) return FALSE
	if(!isnum(record["since"]) || record["since"] <= 0) return FALSE
	var/list/levels = record["levels"]
	if(!islist(levels) || levels.len != maxz) return FALSE
	var/cells = -round(-maxx / VISITED_CHUNK) * -round(-maxy / VISITED_CHUNK)
	for(var/z = 1, z <= maxz, z++)
		var/row = levels["[z]"]
		if(!istext(row) || length(row) != cells) return FALSE
		if(length(replacetext(replacetext(row, "0", ""), "1", ""))) return FALSE
	return TRUE

// Dug cave levels (multiz/dug_underground.dm) rebuild their lighting after a
// load; isolated fixtures keep this inert stub.
/map_storage/proc/restore_dug_levels()
	// Called by name so this works whatever order civ13.dme lists the files in.
	if (hascall(src, "restore_dug_underground"))
		call(src, "restore_dug_underground")()

// After the saved zones are committed (restore_zone_spawns), so a cave area the
// rebuild constructs registers as a new zone instead of a surprise staged area.
// A failed rebuild leaves the cave unlit but never refuses the loaded world.
/map_storage/proc/restore_dug_levels_after_load()
	try
		restore_dug_levels()
	catch(var/exception/cave_error)
		world.log << "Dug underground lighting was not rebuilt: [cave_error]"

// Rock faces are rolled from the seed and not saved (storey_rock.dm): make them
// again round the dug rock once the era that gates their veins is restored. A
// failed rebuild leaves galleries without their faces but never refuses the
// loaded world: a gallery with no face beside it still has no floor to step on.
/map_storage/proc/restore_rock_faces_after_load()
	var/started = world.timeofday
	try
		var/made = rock_faces_restore_all()
		if(made)
			var/elapsed = world.timeofday - started
			if(elapsed < 0) elapsed += 864000 // midnight wrap
			log_startup_progress("\tMade [made] rock faces round the dug rock in [round(elapsed / 10, 0.1)]s.")
	catch(var/exception/rock_error)
		world.log << "Rock faces were not rebuilt: [rock_error]"
	try
		var/laid = buried_sites_restore()
		if(laid)
			log_startup_progress("\tLaid [laid] open buried site\s again.")
	catch(var/exception/site_error)
		world.log << "Buried sites were not laid again: [site_error]"

// Effect ids one save may list (transfer_bridge.dm keeps new effects to half,
// leaving room for a load's replay).
#define TRANSFER_CAPTURE_MAX 1024

/proc/valid_transfer_capture(list/capture)
	if(!islist(capture) || capture.len != 3 || !("generation" in capture) || !("effects" in capture) || !("ledger_seq" in capture)) return FALSE
	var/generation = capture["generation"]
	if(!istext(generation) || !length(generation) || length(generation) > 128) return FALSE
	var/seq = capture["ledger_seq"]
	if(!isnum(seq) || seq < 0 || seq != round(seq) || seq > 1e12) return FALSE
	var/list/effects = capture["effects"]
	if(!islist(effects) || effects.len > TRANSFER_CAPTURE_MAX) return FALSE
	for(var/effect in effects)
		if(!istext(effect) || !length(effect) || length(effect) > 96) return FALSE
	return TRUE

/map_storage/proc/read_round_state()
	var/marker = trim(file2text("map_saves/save_complete.txt"))
	var/version = copytext(marker, 1, 10) == "round-v2:" ? 2 : 1
	if(copytext(marker, 1, 10) != "round-v1:" && version != 2) return list()
	if(!fexists("map_saves/round.json"))
		throw EXCEPTION("Completed generation is missing round state")
	var/list/state = json_decode(file2text("map_saves/round.json"))
	var/has_elevation = islist(state) && ("elevation" in state)
	var/has_level_links = islist(state) && ("level_links" in state)
	var/has_debug_recovery = islist(state) && ("debug_recovery" in state)
	var/has_transfer = islist(state) && ("transfer" in state)
	var/has_saved_at = islist(state) && ("saved_at" in state)
	var/has_visited = islist(state) && ("visited" in state)
	var/has_death_legacy = islist(state) && ("death_legacy" in state)
	var/has_levels_cut = islist(state) && ("levels_cut" in state)
	var/has_map_record = islist(state) && ("map_record" in state)
	if(!islist(state) || state.len != (version == 2 ? 12 : 11) + has_levels_cut + has_elevation + has_level_links + has_debug_recovery + has_transfer + has_saved_at + has_map_record + has_visited + has_death_legacy || state["version"] != version || state["generation"] != marker || state["metadata"] != md5(file2text("map_saves/map.txt")) || state["map"] != map.ID || state["maxx"] != world.maxx || state["maxy"] != world.maxy || state["maxz"] != save_validation_maxz())
		throw EXCEPTION("Round state does not match completed generation")
	if(has_debug_recovery && !valid_debug_recovery_audit(state["debug_recovery"], marker)) throw EXCEPTION("Invalid debug recovery audit")
	if(has_transfer && !valid_transfer_capture(state["transfer"])) throw EXCEPTION("Invalid transfer capture")
	if(has_saved_at && !valid_persistence_save_stamp(state["saved_at"])) throw EXCEPTION("Invalid save time")
	if(has_visited && !valid_visited_record(state["visited"], world.maxx, world.maxy, save_validation_maxz())) throw EXCEPTION("Invalid visited areas record")
	if(has_death_legacy && !valid_death_legacy_record(state["death_legacy"])) throw EXCEPTION("Invalid death legacy record")
	if(has_map_record && !islist(state["map_record"])) throw EXCEPTION("Invalid map record")
	if(has_levels_cut && state["levels_cut"] != (map ? map.cut_retired_levels : 0)) throw EXCEPTION("Saved retired level cut does not match the map")
	if(has_elevation)
		elevation_profile_from_snapshot(state["elevation"], world.maxx, world.maxy, save_validation_maxz())
	if(has_level_links) validate_level_link_rows(state["level_links"])
	if(version == 2 && !islist(state["world_state"]))
		throw EXCEPTION("Completed generation is missing durable world state")
	if(!istext(state["game_id"]) || !length(state["game_id"]) || length(state["game_id"]) > 128)
		throw EXCEPTION("Invalid saved round identity")
	if(!(state["state"] in list(GAME_STATE_PREGAME, GAME_STATE_PLAYING, GAME_STATE_FINISHED)))
		throw EXCEPTION("Invalid saved round phase")
	for(var/key in list("elapsed", "roundstart_time"))
		var/value = state[key]
		if(!isnum(value) || value < 0 || value > 1e15)
			throw EXCEPTION("Invalid saved round clock")
	if(state["state"] == GAME_STATE_PREGAME && (state["elapsed"] || state["roundstart_time"]))
		throw EXCEPTION("Unstarted round has an active clock")
	return state

/map_storage/proc/restore_round_state(datum/controller/gameticker/target, list/state)
	if(!state.len)
		// Owned characters establish a previously playable legacy generation,
		// but cannot reconstruct its historical ID or elapsed time.
		var/legacy_player = FALSE
		for(var/account in persistence_restored_bodies)
			var/list/bodies = persistence_restored_bodies[account]
			if(bodies.len != 1) continue
			var/mob/living/human/H = bodies[1]
			if(H && H.persistence_restored && H.persistence_owner_ckey == account && get_turf(H) && H.stat != DEAD)
				legacy_player = TRUE
				break
		if(!legacy_player) return
		world.log << "Legacy player save: resuming active phase; historical round ID and duration unavailable."
		if(!round_start_time) round_start_time = world.time
		if(!roundstart_time) roundstart_time = world.realtime
		job_master.initialize_position_limits()
		round_restored = TRUE
		target.current_state = GAME_STATE_PLAYING
		stop_lobby_music()
		target.finished = FALSE
		target.minds = list()
		target.collect_minds()
		TOD_loop()
		// The daylight sweep yields per batch; let the load finish beside it.
		spawn(0)
			apply_restored_lighting()
		return
	global.game_id = state["game_id"]
	round_elapsed_offset = state["elapsed"]
	round_start_time = state["state"] == GAME_STATE_PREGAME ? 0 : world.time
	roundstart_time = state["roundstart_time"]
	next_duration_update = 0
	next_duration_update_days = 0
	last_roundduration2text = 0
	last_roundduration2text_days = 0
	if(processes.ticker) processes.ticker.playtime_elapsed = state["elapsed"]
	round_restored = state["state"] != GAME_STATE_PREGAME
	target.current_state = state["state"]
	if(round_restored) stop_lobby_music()
	target.finished = state["state"] == GAME_STATE_FINISHED
	if(round_restored)
		job_master.initialize_position_limits()
		target.minds = list()
		target.collect_minds()
		TOD_loop()
		// The daylight sweep yields per batch; let the load finish beside it.
		spawn(0)
			apply_restored_lighting()

// Returns TRUE. The save library takes anything else for an exception, which it
// can't see, and fails the save; an override ends with return ..()
/datum/proc/before_save_context(map_storage/exporter, datum/save_export_frame/frame)
	before_save()
	return TRUE

/turf/var/tmp/datum/save_export_frame/persistence_export_frame

/datum/save_export_frame
	var/map_storage/exporter
	var/savefile/file
	var/datum/source
	var/source_identity
	var/current_field
	var/entry
	// "[entry]", built once: require_export_frame runs before every saved field.
	var/entry_key
	var/accepts_children = FALSE
	var/active = TRUE
	var/list/content_refs = list()
	var/list/content_seen = list()
	var/list/declared_children = list()
	var/list/declared_seen = list()
	var/declared_cursor = 1
	var/list/tickets = list()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	var/human_legacy_aligned = FALSE
#endif
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	// Only a validated human save request may install these frame-local values.
	var/datum/human_subtile_save_request/human_spatial_request
	var/list/human_spatial_position
#endif

/datum/save_transfer
	var/datum/save_export_frame/producer
	var/datum/save_export_frame/parent
	var/atom/origin
	var/turf/destination
	var/list/items = list()
	var/committed = FALSE

// Native matrix reference-string conversion can consume an entire tick.
// Direct matrix keys retain identity; all other entry keys keep their contract.
// This key is process-local only: on-disk entries still use numeric IDs.
// The datum itself keys the export tables (alist keys may be references).
// A "\ref[A]" string per entry used to be retained for the whole level, and
// BYOND's string table slows superlinearly as live unique strings accumulate:
// 450k retained ref strings cost about 20 s against 0.5 s for datum keys, and
// on a Gaia save the identity strings alone cost over two minutes.
/map_storage/proc/save_entry_identity(datum/A)
	return A

// Runs before every saved field. The frame pins its source, so the identity
// computed at registration cannot change while frame.source is set; the pin and
// reference checks below reject any substituted source or key without building
// a fresh native reference string per field.
/map_storage/proc/require_export_frame(datum/save_export_frame/frame)
	if(!frame || !frame.active || frame.exporter != src || !frame.source || saving_references[frame.source_identity] != frame.entry || saving_reference_pins[frame.entry] != frame.source || saving_export_frames[frame.entry_key || "[frame.entry]"] != frame)
		throw EXCEPTION("Save export frame is no longer valid")
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	if(frame.human_spatial_request && (!frame.human_spatial_request.captured || !frame.human_spatial_request.actor || frame.human_spatial_request.actor != frame.source || frame.human_spatial_request.actor.human_subtile_save_request != frame.human_spatial_request || !frame.human_spatial_request.operation || !frame.human_spatial_request.operation.current(src, "save")))
		throw EXCEPTION("Human spatial request lost its operation owner")
#endif
	if(isturf(frame.source) && frame.source:persistence_export_frame != frame)
		throw EXCEPTION("Save export turf was replaced")
	return TRUE

/map_storage/proc/prepare_save_transfer(datum/save_export_frame/frame, atom/origin, turf/destination, list/items)
	require_export_frame(frame)
	if(saving_export_stack[saving_export_stack.len] != frame || !istype(frame.source, /atom/movable) || !origin || origin.loc != frame.source || !destination)
		throw EXCEPTION("Save transfer requires the current producer and its owned storage")
	var/atom/movable/producer = frame.source
	var/parent_ref = saving_references[destination]
	var/datum/save_export_frame/parent = saving_export_frames["[parent_ref]"]
	if(!parent || parent == frame || parent.file != frame.file || !parent.accepts_children || parent.source != destination || producer.loc != destination)
		throw EXCEPTION("Save transfer requires an active direct owning turf")
	require_export_frame(parent)
	if(frame.tickets.len || !islist(items) || !items.len || items.len > 12)
		throw EXCEPTION("Save transfer exceeds its twelve-item bound")
	var/datum/save_transfer/ticket = new
	ticket.producer = frame
	ticket.parent = parent
	ticket.origin = origin
	ticket.destination = destination
	var/list/seen = list()
	for(var/obj/item/I in items)
		if(!I || I.loc != origin || !I.should_save || saving_references[I])
			throw EXCEPTION("Save transfer item is unavailable or already captured")
		for(var/ignored in ignore_types)
			if(istype(I, ignored))
				throw EXCEPTION("Save transfer item is excluded from persistence")
		var/identity = "\ref[I]"
		if(!seen[identity])
			seen[identity] = TRUE
			ticket.items += I
	if(ticket.items.len != items.len)
		throw EXCEPTION("Save transfer requires unique item handles")
	frame.tickets += ticket
	return ticket

/map_storage/proc/commit_save_transfer(datum/save_transfer/ticket)
	if(!ticket)
		throw EXCEPTION("Missing save transfer ticket")
	require_export_frame(ticket.producer)
	require_export_frame(ticket.parent)
	if(saving_export_stack[saving_export_stack.len] != ticket.producer || ticket.producer.source:loc != ticket.destination || !(ticket in ticket.producer.tickets) || !ticket.origin || ticket.origin.loc != ticket.producer.source || ticket.destination != ticket.parent.source)
		throw EXCEPTION("Save transfer ticket is not owned by the current hook")
	for(var/obj/item/I in ticket.items)
		if(!I || I.loc != ticket.destination)
			throw EXCEPTION("Paid save transfer did not reach its declared turf")
	if(ticket.committed)
		return TRUE
	for(var/obj/item/I in ticket.items)
		var/identity = "\ref[I]"
		if(!ticket.parent.declared_seen[identity])
			ticket.parent.declared_seen[identity] = I
			ticket.parent.declared_children += I
	ticket.committed = TRUE
	return TRUE

/map_storage/proc/add_export_content(datum/save_export_frame/frame, ref)
	if(!ref) return
	var/datum/child = saving_reference_pins[ref]
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	var/list/human_root = child ? human_save_roots[save_entry_identity(child)] : null
	if(human_root && human_root["mode"] == "spatial" && human_root["ref"] == ref && frame.source != human_root["origin"])
		if(!isturf(frame.source)) throw EXCEPTION("Human save root entered a captured container")
		return // The saved origin receives the only spatial edge during drain.
	if(human_root && human_root["mode"] == "legacy" && human_root["ref"] == ref)
		var/atom/legacy_parent = human_root["origin"]
		var/turf/parent_turf = human_save_containment_turf(legacy_parent)
		if(!legacy_parent || isDeleted(legacy_parent) || save_entry_identity(legacy_parent) != human_root["origin_identity"] || !parent_turf || parent_turf.z != human_root["z"]) throw EXCEPTION("Legacy human captured parent changed")
		if(frame.source != legacy_parent) return // Drain attaches the captured parent.
		if(!human_save_parent_captured(legacy_parent, human_root["z"], frame.entry)) throw EXCEPTION("Legacy human parent was not captured")
		human_root["saved_parent_ref"] = frame.entry
#endif
	var/list/moving_root = child ? moving_save_roots["\ref[child]"] : null
	if(moving_root && moving_root["ref"] == ref && frame.source != moving_root["origin"])
		if(!isturf(frame.source)) throw EXCEPTION("Moving save root entered a captured container")
		return // The frozen origin owns this root; roster drain will attach it.
	var/key = "[ref]"
	// Keep the first captured edge if a completed child later moves.
	var/owner = saving_content_owners[key]
	if(owner && owner != frame.entry)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if(human_root && human_root["mode"] == "legacy") throw EXCEPTION("Legacy human has conflicting saved parents")
#endif
		return
	saving_content_owners[key] = frame.entry
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	if(human_root && human_root["mode"] == "legacy") human_root["parent_attached"] = TRUE
#endif
	if(!frame.content_seen[key])
		frame.content_seen[key] = TRUE
		frame.content_refs += key

/map_storage/proc/drain_save_transfers(datum/save_export_frame/frame)
	require_export_frame(frame)
	while(frame.declared_cursor <= frame.declared_children.len)
		var/obj/item/I = frame.declared_children[frame.declared_cursor++]
		if(!I || I.loc != frame.source)
			throw EXCEPTION("Declared paid child moved or disappeared during export")
		var/ref = BuildVarDirectory(frame.file, I, 1)
		require_export_frame(frame)
		if(!I || I.loc != frame.source || !ref)
			throw EXCEPTION("Declared paid child could not be saved in its owning turf")
		add_export_content(frame, ref)
	for(var/obj/item/I in frame.declared_children)
		if(!I || I.loc != frame.source)
			throw EXCEPTION("Declared paid child changed before content publication")
	return TRUE

/map_storage/proc/release_export_frame(datum/save_export_frame/frame)
	if(!frame) return
	if(isturf(frame.source) && frame.source:persistence_export_frame == frame)
		frame.source:persistence_export_frame = null
	if(saving_export_frames["[frame.entry]"] == frame)
		saving_export_frames -= "[frame.entry]"
	saving_export_stack -= frame
	for(var/datum/save_transfer/ticket in frame.tickets)
		ticket.producer = null
		ticket.parent = null
		ticket.origin = null
		ticket.destination = null
		ticket.items = list()
	frame.tickets = list()
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	frame.human_spatial_request = null
	frame.human_spatial_position = null
#endif
	frame.declared_children = list()
	frame.declared_seen = list()
	frame.content_refs = list()
	frame.content_seen = list()
	frame.active = FALSE
	frame.source = null
	frame.source_identity = null
	frame.current_field = null
	frame.file = null
	frame.exporter = null

// A candidate validation context describes prospective empty levels without
// allocating turfs. Normal validation continues to use actual world dimensions.
/map_storage/proc/saved_dimension_target()
	if(!fexists("map_saves/save_complete.txt") || !fexists("map_saves/map.txt"))
		throw EXCEPTION("Dimension bootstrap requires a completed generation")
	var/marker = trim(file2text("map_saves/save_complete.txt"))
	if(copytext(marker, 1, 10) != "round-v2:" && copytext(marker, 1, 10) != "round-v1:")
		return world.maxz // Historical map-only saves retain the exact old path.
	var/list/R = json_decode(file2text("map_saves/round.json"))
	if(!islist(R) || R["maxx"] != world.maxx || R["maxy"] != world.maxy)
		throw EXCEPTION("Saved horizontal dimensions differ from the compiled map")
	var/z = R["maxz"]
	// A save from before a retired level was cut from the map file boots only
	// for the cut itself (multiz/retired_level_cut.dm).
	retired_level_cut_dimension_check(R)
	if(z == world.maxz) return z // Matching saves need no expansion policy or allocator.
	if(!isnum(z) || z != round(z) || z < world.maxz || z > BUILDING_MAX_Z || !compiled_maxz || z > compiled_maxz + BUILDING_EXTRA_LEVELS)
		throw EXCEPTION("Saved level count exceeds the building expansion policy")
	if(z > world.maxz && world.maxx * world.maxy > BUILDING_MAX_LEVEL_CELLS)
		throw EXCEPTION("Saved added level exceeds the building cell budget")
	return z

/map_storage/proc/allocate_saved_level(target_z)
	return building_allocate_level(target_z, TRUE, dimension_reservation)

/map_storage/proc/prepare_saved_dimensions(list/expected_intent, datum/persistence_world_operation/operation)
	if(dimension_budget_hold)
		// Admission failed before native growth. Preserve its original diagnostic;
		// never let a failed automatic import later overwrite the saved world.
		return FALSE
	if(dimension_recovery_required)
		last_error = "Saved level allocation previously failed; restart from the original map before retrying"
		return FALSE
	if(!persistence_save_in_progress || dimension_bootstrap_busy || validation_maxz || building_allocating_z)
		last_error = "Dimension validation already owns recovery"
		return FALSE
	dimension_bootstrap_busy = TRUE
	exact_validation_operation = null
	var/target_z
	try
		if(expected_intent && (expected_intent["generation"] != trim(file2text("map_saves/save_complete.txt")) || expected_intent["metadata"] != md5(file2text("map_saves/map.txt")) || expected_intent["round"] != md5(file2text("map_saves/round.json"))))
			throw EXCEPTION("Restart intent differs before dimension allocation")
		target_z = saved_dimension_target()
		if(target_z == world.maxz)
			dimension_bootstrap_busy = FALSE
			return TRUE
		// Reserve the complete target before validation yields or any native growth.
		dimension_reservation = world_z_budget.reserve(target_z, "restore")
		if(!dimension_reservation)
			dimension_budget_hold = TRUE
			throw EXCEPTION("Saved world held without resizing or modifying files: [world_z_budget.last_error]")
		validation_maxz = target_z
		var/valid = validate_world_save()
		validation_maxz = 0
		if(!valid) throw EXCEPTION("Prospective saved world failed validation: [last_error]")
		// Full structural/coordinate/metadata validation has completed before the
		// first allocation. Allocation may append only, never replace mapped turfs.
		if(operation) operation.authorize_restore_mutation(src)
		dimension_recovery_required = TRUE
		if(operation)
			operation.mutation_started = TRUE
			operation.diagnostic_phase = "allocate_levels"
			if(operation.restart_transaction) operation.restart_transaction.import_started = TRUE
		for(var/z = world.maxz + 1, z <= target_z, z++)
			if(!allocate_saved_level(z) || world.maxz != z)
				throw EXCEPTION("Saved level allocation failed; preserve files and restart before retrying")
		if(operation) operation.diagnostic_phase = "preflight"
		if(!validate_world_save())
			throw EXCEPTION("Allocated saved world failed exact validation: [last_error]")
		// Nothing changes between this check and the restore preflight that
		// follows, which skips repeating it (about 20 s for Gaia).
		exact_validation_operation = operation
		if(!world_z_budget.finish(dimension_reservation, TRUE))
			throw EXCEPTION("Saved level reservation could not complete; restart recovery")
		dimension_reservation = null
		dimension_recovery_required = FALSE
		dimension_bootstrap_busy = FALSE
		return TRUE
	catch(var/exception/e)
		world_z_budget.finish(dimension_reservation, FALSE)
		dimension_reservation = null
		validation_maxz = 0
		dimension_bootstrap_busy = FALSE
		release_durable_world()
		last_error = "[e] on [e.file]:[e.line]"
		return FALSE

// Sparse levels. A level's file keeps only the cells that differ from what an
// untouched cell of that level is: a changed turf type, a non-default saved
// field, saveable contents or another area. The loader puts the untouched
// cells back and applies the saved cells on top. The marker in the level
// index, never the level number, says whether a file is sparse, so a restore
// reads a file written before the level was allocated.
//
// A baseline (docs/sparse-baselines.md) says what an untouched cell is. The
// map names its levels' baselines in sparse_baselines(z), in the order a cell
// is checked against them. A cell the first one knows is left out of the file;
// a cell a later one knows costs one number in the plain-cell grid below.
/map_storage
	// The operation whose allocated world prepare_saved_dimensions validated
	// last, with nothing changed since.
	var/tmp/datum/exact_validation_operation
	var/list/sparse_level_override // fixtures: "[z]" -> baseline turf type, or "ground"
	// While a level is saved: its first baseline.
	var/tmp/datum/sparse_baseline/saving_base
	// While a save is loaded: "[z]" -> one entry per cell, TRUE where the running
	// map's cell stays as it is (keeps_map).
	var/tmp/list/kept_level_cells

/datum/sparse_baseline
	should_save = FALSE
	// Its name in the level's header. Never change one that saves already use.
	var/kind
	var/map_storage/storage
	var/z = 0
	// What every untouched cell is. A baseline whose cells differ from each
	// other sets per_cell and answers cell_type() instead.
	var/turf_type
	var/area/area
	var/per_cell = FALSE
	// Untouched cells stay as the running map built them (authored_baseline.dm).
	var/keeps_map = FALSE
	// A proc that knows an empty cell of the baseline type is untouched without
	// looking at its fields.
	var/cell_asleep
	// Changed cells that hold nothing are written as templates (sparse_plain_level).
	var/plain_cells = FALSE
	// What a generated baseline's cells follow besides their coordinates. Kept
	// in the header: a level is never rebuilt from another seed.
	var/seed = null
	// keeps_map: the cells saved after the walk had passed them by.
	var/passed_cells = 0
	var/list/passed_index = list()

// Readies the baseline to save level z. FALSE when the level has no untouched
// cell to stand for the rest; it is then saved in full.
/datum/sparse_baseline/proc/prepare(map_storage/S, level)
	storage = S
	z = level
	turf_type = find_turf()
	if(!turf_type) return FALSE
	area = find_area()
	return TRUE

/datum/sparse_baseline/proc/find_turf()
	return turf_type

// The area the level's untouched cells share: that of the first one, or null
// when every cell differs (the level is then saved in full under its header).
/datum/sparse_baseline/proc/find_area()
	for(var/y = 1, y <= world.maxy, y++)
		for(var/x = 1, x <= world.maxx, x++)
			var/turf/T = locate(x, y, z)
			if(T.type == cell_type(x, y) && storage.sparse_turf_at_baseline(T, cell_fields(x, y)) && istype(T.loc, /area)) return T.loc
		TICK_CHECK
	return null

// The type of the untouched cell at x, y, from the coordinates and seed alone.
/datum/sparse_baseline/proc/cell_type(x, y)
	return turf_type

// The saved fields the untouched cell at x, y holds at other values than its
// type's defaults, or null.
/datum/sparse_baseline/proc/cell_fields(x, y)
	return null

// TRUE when the save may leave T out.
/datum/sparse_baseline/proc/untouched(turf/T)
	return storage.sparse_baseline_cell(T, cell_type(T.x, T.y), area, cell_fields(T.x, T.y))

// What the map painted on the floor at T, when a saved cell of saved_type keeps
// it, and laying it on the new turf. Only a baseline with a map has any.
/datum/sparse_baseline/proc/floor_markings(turf/T, saved_type)
	return null

/datum/sparse_baseline/proc/lay_markings(turf/T, list/markings)
	return

// The three below are only asked of a baseline that keeps_map.

// After the save walked every cell: saves the untouched cells that something
// saved cannot do without. Returns how many that were.
/datum/sparse_baseline/proc/finish_save(savefile/F)
	return 0

// Before a load clears anything: throws unless every kept cell is still as the
// map built it.
/datum/sparse_baseline/proc/check_kept(list/kept)
	return

// The saved zone the untouched cell at x, y belongs to.
/datum/sparse_baseline/proc/cell_zone(x, y)
	return null

// Open air of an added building level, one area on a new level. A dug cave
// level (multiz/dug_underground.dm) is unformed rock, the same native fill,
// around the cells players reached.
/datum/sparse_baseline/building
	kind = "building"
	turf_type = "/turf/sky/building"
	cell_asleep = "/proc/building_cell_asleep"

// Compiled vacuum (space/orbit_world.dm).
/datum/sparse_baseline/orbit
	kind = "orbit"
	turf_type = "/turf/floor/space/orbit"
	cell_asleep = "/proc/orbit_cell_bare"

// Fixtures compile this file without the building and space modules, so those
// types and procs are named in text.
/datum/sparse_baseline/building/find_turf()
	return istext(turf_type) ? text2path(turf_type) : turf_type

/datum/sparse_baseline/orbit/find_turf()
	return istext(turf_type) ? text2path(turf_type) : turf_type

/datum/sparse_baseline/fixture
	kind = "fixture"

/datum/sparse_baseline/fixture/find_turf()
	return storage.sparse_level_override["[z]"]

// A mapped ground level around its most common unchanged tile (cave rock, deep
// sea). The world clears every object before a load, so the loader rebuilds
// such a cell from its type alone.
/datum/sparse_baseline/ground
	kind = "ground"
	plain_cells = TRUE

// The turf type and area shared by the most unchanged cells of a 1-in-16
// sample (checking every cell cost about as much as the cells it spared), or
// null when no sampled cell is unchanged.
/datum/sparse_baseline/ground/find_turf()
	area = null
	var/list/counts = list()
	var/list/areas = list()
	for(var/y = 1, y <= world.maxy, y += 4)
		for(var/x = 1, x <= world.maxx, x += 4)
			var/turf/T = locate(x, y, z)
			if(!istype(T.loc, /area) || !storage.sparse_baseline_cell(T, T.type, T.loc)) continue
			var/key = "[T.type]\ref[T.loc]"
			counts[key] = counts[key] + 1
			areas[key] = T
		TICK_CHECK
	var/best
	for(var/key in counts)
		if(!best || counts[key] > counts[best]) best = key
	if(!best) return null
	var/turf/sample = areas[best]
	area = sample.loc
	return sample.type

/datum/sparse_baseline/ground/find_area()
	return area

// Cells that a generator lays: a game's subtype answers cell_type() (and
// cell_fields()) from the coordinates and seed, so cells that differ only by
// generated values are still untouched.
/datum/sparse_baseline/generated
	kind = "generated"
	per_cell = TRUE
	plain_cells = TRUE

/datum/sparse_baseline/generated/find_turf()
	return cell_type(1, 1)

// The baseline types of level z in the order they are checked, or null for a
// full level. A map that names none (and a fixture without map settings) has
// ground on its mapped levels and open air on the added ones.
/map_storage/proc/sparse_level_declared(z)
	if(islist(sparse_level_override))
		var/override = sparse_level_override["[z]"]
		if(!override) return null
		return list(override == "ground" ? /datum/sparse_baseline/ground : /datum/sparse_baseline/fixture)
	var/list/declared = map && hascall(map, "sparse_baselines") ? call(map, "sparse_baselines")(z) : null
	if(length(declared)) return declared
	return list(z <= building_base_maxz() ? /datum/sparse_baseline/ground : /datum/sparse_baseline/building)

// The kind of sparse level z is saved as, or null for a full level.
/map_storage/proc/sparse_level_kind(z)
	var/list/declared = sparse_level_declared(z)
	if(!length(declared)) return null
	var/datum/sparse_baseline/first = declared[1]
	return initial(first.kind)

// Level z's baselines, ready to check its cells, or null for a full level.
/map_storage/proc/sparse_level_baselines(z)
	var/list/ready
	for(var/type in sparse_level_declared(z))
		var/datum/sparse_baseline/B = new type
		if(!B.prepare(src, z))
			if(!ready) return null
			continue
		if(!ready) ready = list(B)
		else if(B.area) ready += B
	return ready

// TRUE when level z's untouched cells are the shipped map's own (authored_baseline.dm).
/map_storage/proc/level_keeps_map(z)
	var/list/declared = sparse_level_declared(z)
	if(!length(declared)) return FALSE
	var/datum/sparse_baseline/first = declared[1]
	return initial(first.keeps_map)

// The cells this load leaves as the running map has them, found before anything
// is cleared. Other checks of a save on disk keep nothing.
/map_storage/proc/find_kept_levels()
	kept_level_cells = null
	if(!persistence_active_operation || !persistence_active_operation.current(src, "load")) return
	for(var/z = 1, z <= world.maxz, z++)
		if(!level_keeps_map(z) || !fexists("map_saves/[z].sav")) continue
		var/savefile/F = open_saved_level(z)
		var/list/header = sparse_level_header(F)
		if(!header) continue
		var/datum/sparse_baseline/B = sparse_file_baseline(header, z)
		if(!B.keeps_map) continue
		var/list/kept = new /list(world.maxx * world.maxy)
		var/list/plain = sparse_plain_level(F, z, header)
		var/list/plain_cells = plain ? plain["cells"] : null
		for(var/cell = 1, cell <= kept.len, cell++)
			if(!plain_cells || !plain_cells[cell]) kept[cell] = TRUE
		var/list/cells = sparse_level_cells(F, z, header)
		for(var/row in cells)
			for(var/x in cells[row]) kept[(text2num(row) - 1) * world.maxx + x] = null
		B.check_kept(kept)
		if(!kept_level_cells) kept_level_cells = list()
		kept_level_cells["[z]"] = kept

// Once everything is back: lets the map join what it kept to what was loaded.
/map_storage/proc/settle_kept_levels()
	for(var/level in kept_level_cells)
		// By name: fixtures compile this file without authored_baseline.dm.
		if(hascall(map, "sparse_level_loaded")) call(map, "sparse_level_loaded")(text2num(level))
	kept_level_cells = null

// TRUE when A stands on a cell the load keeps, or is part of something that does.
/map_storage/proc/kept_in_place(atom/A, list/levels)
	var/turf/T = get_turf(A)
	if(!T) return TRUE
	var/list/kept = levels["[T.z]"]
	return kept && kept[(T.y - 1) * world.maxx + T.x]

// Saves T after the walk passed it by as untouched. Returns its entry.
/map_storage/proc/save_passed_cell(savefile/F, turf/T)
	var/ref = saving_references[save_entry_identity(T)]
	if(ref && saving_reference_pins[ref] == T) return ref
	if(!saving_base || !saving_base.keeps_map || T.z != saving_z) return 0
	ref = BuildVarDirectory(F, T, 1)
	if(!ref) throw EXCEPTION("Turf [T.x],[T.y],[T.z] could not be saved")
	put_saved_cell(F, T.x, T.y, T.z, ref)
	saving_base.passed_cells++
	saving_base.passed_index += (T.y - 1) * world.maxx + T.x
	return ref

// The baseline a saved level was written against. The kinds that are one turf
// type take it from the header, whatever the map names today; the others are
// only as good as the map that names them.
/map_storage/proc/sparse_file_baseline(list/header, z)
	var/kind = header["kind"]
	var/found
	for(var/type in sparse_level_declared(z))
		var/datum/sparse_baseline/named = type
		if(initial(named.kind) == kind) found = type
	if(!found)
		for(var/type in typesof(/datum/sparse_baseline))
			var/datum/sparse_baseline/known = type
			if(initial(known.kind) == kind && !initial(known.per_cell)) found = type
	if(!found) throw EXCEPTION("Level [z] was saved against a [kind] baseline, which this map does not have")
	var/datum/sparse_baseline/B = new found
	B.storage = src
	B.z = z
	B.turf_type = header["turf"]
	if(header["seed"] != B.seed) throw EXCEPTION("Level [z] was generated from another seed than this map's")
	return B

// A cell the loader regenerates exactly: the baseline turf in the baseline
// area, every saved field at its compiled default and nothing to save inside.
/map_storage/proc/sparse_baseline_cell(turf/T, baseline_type, area/baseline_area, list/generated = null)
	if(!T || T.type != baseline_type || !baseline_area || T.loc != baseline_area) return FALSE
	if(!sparse_turf_at_baseline(T, generated)) return FALSE
	for(var/atom/movable/M in T) // any storey: the save covers the whole tile
		if(M.loc != T || !M.should_save) continue
		var/ignored = FALSE
		for(var/type in ignore_types)
			if(istype(M, type))
				ignored = TRUE
				break
		if(!ignored) return FALSE
	return TRUE

// Mirrors the field rule of BuildVarDirectory: a field is written unless it
// is runtime-only, structural, or allowlisted and still at its default. A
// generated cell's fields (cell_fields) must hold their generated values.
/map_storage/proc/sparse_turf_at_baseline(turf/T, list/generated = null)
	if(!T.should_save) return TRUE
	if(T.persistence_export_frame) return FALSE
	for(var/v in generated)
		if(T.vars[v] != generated[v]) return FALSE
	var/list/default_fields = T.persistence_field_allowlist()
	for(var/v in T.get_saved_vars())
		if(persistence_runtime_field(T, v)) continue
		switch(v)
			if("loc", "locs", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
				continue
		if(!persistence_type_vars(T)[v]) continue
		if(generated && (v in generated)) continue
		if(default_fields && (v in default_fields) && persistence_default_scalar(T.vars[v]) && T.vars[v] == initial(T.vars[v])) continue
		return FALSE
	return TRUE

// Plain cells (sparse_plain_level below) mark their header with this turf.
#define SPARSE_PLAIN_MARKER "plain"
#define SPARSE_PLAIN_TEMPLATE_LIMIT 255

// The sparse header of a level index, or null for a full level. Presence is
// checked through the directory: reading an absent savefile key creates it.
/map_storage/proc/sparse_level_header(savefile/F)
	F.cd = "/"
	if(!("sparse" in F.dir)) return null
	F.cd = "/sparse"
	var/list/keys = F.dir.Copy()
	F.cd = "/"
	for(var/key in list("kind", "turf", "cells"))
		if(!(key in keys)) throw EXCEPTION("Incomplete sparse level header")
	// A level with plain cells (sparse_plain_level) or cells of more than one
	// type names its baseline in "baseline" and writes "plain" as its turf,
	// which builds that predate them reject as an invalid header instead of
	// misreading the level.
	var/plain = ("plain" in keys)
	var/marked = ("baseline" in keys)
	if((plain || marked) && (F["/sparse/turf"] != SPARSE_PLAIN_MARKER || !marked)) throw EXCEPTION("Invalid sparse level header")
	var/list/header = list("kind" = F["/sparse/kind"], "turf" = marked ? F["/sparse/baseline"] : F["/sparse/turf"], "cells" = F["/sparse/cells"], "zone" = ("zone" in keys) ? F["/sparse/zone"] : null, "plain" = plain, "seed" = ("seed" in keys) ? F["/sparse/seed"] : null)
	if(!istext(header["kind"]) || !ispath(header["turf"], /turf) || !isnum(header["cells"]) || header["cells"] < 0 || header["cells"] != round(header["cells"]) || (!isnull(header["zone"]) && !istext(header["zone"]))) throw EXCEPTION("Invalid sparse level header")
	return header

// ---- Saved cells ----
//
// A stream level names its saved cells row by row: /rows/<y> holds the column,
// the entry and the zone's number of each by turns, and /rows/zones the ids
// those numbers stand for. Other levels, and every level saved before this,
// have a node per cell (/map/<z>/<y>/<x>) and two for its zone
// (/zone_capture/<entry>), which took a save of Gaia some three seconds to
// write and read back.

/map_storage
	// Row -> its values while a level is saved this way, else null.
	var/tmp/list/saving_rows = null
	var/tmp/list/saving_row_zones = null
	// Entry -> number of its zone, from its capture until its cell is put.
	var/tmp/alist/saving_zone_of = null

/map_storage/proc/start_saved_rows()
	saving_rows = new /list(world.maxy)
	saving_row_zones = list()
	saving_zone_of = alist()

// FALSE when the level has a node per cell instead.
/map_storage/proc/note_saved_zone(entry, id)
	if(!saving_rows) return FALSE
	var/number = saving_row_zones[id]
	if(!number)
		number = saving_row_zones.len + 1
		saving_row_zones[id] = number
	saving_zone_of[entry] = number
	return TRUE

/map_storage/proc/put_saved_cell(savefile/F, x, y, z, ref)
	if(!saving_rows)
		F["/map/[z]/[y]/[x]"] << ref
		return
	var/list/row = saving_rows[y]
	if(!row)
		row = list()
		saving_rows[y] = row
	row += x
	row += ref
	row += saving_zone_of[ref] || 0
	saving_zone_of -= ref

/map_storage/proc/write_saved_rows(savefile/F)
	if(!saving_rows) return
	for(var/y = 1, y <= saving_rows.len, y++)
		var/list/row = saving_rows[y]
		if(!row) continue
		// Cells saved after the walk passed them come out of order.
		var/list/places = null
		for(var/i = 4, i <= row.len, i += 3)
			if(row[i] > row[i - 3]) continue
			places = new /list(world.maxx)
			break
		if(places)
			for(var/i = 1, i <= row.len, i += 3)
				if(places[row[i]]) throw EXCEPTION("Tile [row[i]],[y] was saved twice")
				places[row[i]] = i
			var/list/sorted = list()
			for(var/place in places)
				if(place) sorted += row.Copy(place, place + 3)
			row = sorted
		F["/rows/[y]"] << row
		save_work_check()
	var/list/zones = list()
	for(var/id in saving_row_zones) zones += id
	F["/rows/zones"] << zones
	saving_rows = null
	saving_row_zones = null
	saving_zone_of = null

// The saved cells of level z, whichever way it names them: "columns" has the
// column numbers of each row in ascending order, "refs" their entries and
// "zones" the ids of their zones, side by side, by the row's number as text.
// "zones" is null for a level with a node per cell. Every coordinate is checked
// against the world, and the count against the sparse header if there is one.
/map_storage/proc/saved_level_cells(savefile/F, z, list/header)
	var/key = "cells [z] [F["/generation"]]"
	. = level_read(key)
	if(.) return
	. = read_level_cells(F, z, header)
	keep_level_read(key, .)

// The preflight and each step of a load ask for the same parts of a level.
// What one read lasts as long as the load, whose files nothing changes.
/map_storage/proc/level_read(key)
	var/datum/persistence_world_operation/operation = persistence_active_operation
	return operation && operation.kind == "load" ? operation.level_reads[key] : null

/map_storage/proc/keep_level_read(key, value)
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(operation && operation.kind == "load") operation.level_reads[key] = value

/map_storage/proc/read_level_cells(savefile/F, z, list/header)
	var/list/columns_of = list()
	var/list/refs_of = list()
	var/list/zones_of = null
	var/count = 0
	F.cd = "/"
	var/list/top = F.dir.Copy()
	if("rows" in top)
		zones_of = list()
		F.cd = "/rows"
		var/list/present = list()
		for(var/row in F.dir.Copy())
			if(row == "zones") continue
			var/y = text2num(row)
			if(!isnum(y) || "[y]" != row || y < 1 || y > world.maxy || y != round(y)) throw EXCEPTION("Saved row outside the world on z=[z]")
			present[row] = TRUE
		F.cd = "/"
		var/list/ids = F["/rows/zones"]
		if(!islist(ids)) throw EXCEPTION("Saved rows without their zones on z=[z]")
		for(var/id in ids)
			if(!istext(id) || !length(id)) throw EXCEPTION("Invalid zone of the saved rows on z=[z]")
		for(var/y = 1, y <= world.maxy, y++)
			if(!present["[y]"]) continue
			var/list/row = F["/rows/[y]"]
			if(!islist(row) || !row.len || row.len % 3) throw EXCEPTION("Invalid saved row [y] on z=[z]")
			var/list/columns = list()
			var/list/refs = list()
			var/list/zones = list()
			var/last = 0
			for(var/i = 1, i <= row.len, i += 3)
				var/x = row[i]
				var/ref = row[i + 1]
				var/zone = row[i + 2]
				if(!isnum(x) || x <= last || x > world.maxx || x != round(x)) throw EXCEPTION("Saved column outside the world on z=[z]")
				if(!isnum(ref) || ref < 1 || ref != round(ref)) throw EXCEPTION("Invalid saved turf reference on z=[z]")
				if(!isnum(zone) || zone < 0 || zone > ids.len || zone != round(zone)) throw EXCEPTION("Invalid saved zone number on z=[z]")
				last = x
				columns += x
				refs += ref
				zones += list(zone ? ids[zone] : null)
			columns_of["[y]"] = columns
			refs_of["[y]"] = refs
			zones_of["[y]"] = zones
			count += columns.len
			TICK_CHECK
	else if("map" in top)
		F.cd = "/map"
		var/list/levels = F.dir.Copy()
		if(levels.len != 1 || !("[z]" in levels)) throw EXCEPTION("Unexpected z-level grid in [z].sav")
		F.cd = "/map/[z]"
		var/list/rows = list()
		for(var/row in F.dir.Copy())
			var/y = text2num(row)
			if(!isnum(y) || "[y]" != row || y < 1 || y > world.maxy || y != round(y)) throw EXCEPTION("Sparse level row outside the world on z=[z]")
			rows[row] = TRUE
		// Ascending order without a sort helper: the grids are small.
		for(var/y = 1, y <= world.maxy, y++)
			if(!rows["[y]"]) continue
			F.cd = "/map/[z]/[y]"
			var/list/present = list()
			for(var/column in F.dir.Copy())
				var/x = text2num(column)
				if(!isnum(x) || "[x]" != column || x < 1 || x > world.maxx || x != round(x)) throw EXCEPTION("Sparse level column outside the world on z=[z]")
				present[column] = TRUE
			var/list/columns = list()
			var/list/refs = list()
			for(var/x = 1, x <= world.maxx, x++)
				if(!present["[x]"]) continue
				columns += x
				refs += list(F["[x]"])
			columns_of["[y]"] = columns
			refs_of["[y]"] = refs
			count += columns.len
			TICK_CHECK
	F.cd = "/"
	if(header && header["cells"] != count) throw EXCEPTION("Sparse level cell count differs from its header on z=[z]")
	return list("columns" = columns_of, "refs" = refs_of, "zones" = zones_of)

/map_storage/proc/sparse_level_cells(savefile/F, z, list/header)
	var/list/saved = saved_level_cells(F, z, header)
	return saved["columns"]

// Writes what sparse_level_header reads, before the level's cells.
/map_storage/proc/write_sparse_header(savefile/F, datum/sparse_baseline/B, zone)
	F["/sparse/kind"] << B.kind
	F["/sparse/turf"] << (B.per_cell ? SPARSE_PLAIN_MARKER : B.turf_type)
	if(B.per_cell) F["/sparse/baseline"] << B.turf_type
	F["/sparse/zone"] << zone
	if(!isnull(B.seed)) F["/sparse/seed"] << B.seed

// Plain cells: an empty turf of a sparse ground level whose saved fields are
// all scalars is written as one of the level's templates (type, zone and
// fields) in a run-length grid instead of as a full entry. On Gaia on
// 2026-11-13 these were 169,272 of the 169,513 turf entries of level 1 and
// 96,703 of 112,366 on level 2, in 9 and 36 distinct templates.

// The level's plain cells, or null when it has none: "templates" lists each
// template as list("type", "zone", "fields"), and "cells" holds one template
// number (0 for none) per cell, row by row. Shape is checked here; each caller
// checks a plain cell is not also a saved cell. A template a later baseline of
// the level stands for has it in "baseline"; plain_cell_type() asks it.
/map_storage/proc/sparse_plain_level(savefile/F, z, list/header)
	if(!header || !header["plain"]) return null
	var/key = "plain [z] [F["/generation"]]"
	. = level_read(key)
	if(.) return
	. = read_plain_level(F, z, header)
	keep_level_read(key, .)

/map_storage/proc/read_plain_level(savefile/F, z, list/header)
	var/datum/sparse_baseline/base = sparse_file_baseline(header, z)
	if(!base.plain_cells) throw EXCEPTION("Plain cells on a [header["kind"]] level on z=[z]")
	F.cd = "/sparse/plain"
	var/list/keys = F.dir.Copy()
	F.cd = "/"
	if(!("count" in keys) || !("runs" in keys)) throw EXCEPTION("Incomplete plain cells on z=[z]")
	var/count = F["/sparse/plain/count"]
	if(!isnum(count) || count < 1 || count > SPARSE_PLAIN_TEMPLATE_LIMIT || count != round(count)) throw EXCEPTION("Invalid plain template count on z=[z]")
	var/list/templates = list()
	for(var/i = 1, i <= count, i++)
		var/type = F["/sparse/plain/[i]/type"]
		var/zone = F["/sparse/plain/[i]/zone"]
		var/list/fields = F["/sparse/plain/[i]/fields"]
		// A template has a zone exactly when the level names its baseline zone.
		if(!ispath(type, /turf) || !islist(fields) || (istext(header["zone"]) ? !istext(zone) || !length(zone) : !isnull(zone))) throw EXCEPTION("Invalid plain template [i] on z=[z]")
		for(var/key in fields)
			if(!istext(key) || !length(key) || !persistence_default_scalar(fields[key])) throw EXCEPTION("Invalid plain template [i] field on z=[z]")
			if(key in list("type", "content", "loc", "locs", "pixloc", "contents", "vars", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")) throw EXCEPTION("Structural plain template [i] field on z=[z]")
		var/list/template = list("type" = type, "zone" = zone, "fields" = fields)
		F.cd = "/sparse/plain/[i]"
		var/list/names = F.dir.Copy()
		F.cd = "/"
		if("baseline" in names) template["baseline"] = sparse_file_baseline(list("kind" = F["/sparse/plain/[i]/baseline"], "turf" = type, "seed" = ("seed" in names) ? F["/sparse/plain/[i]/seed"] : null), z)
		templates += list(template)
	var/list/runs = F["/sparse/plain/runs"]
	var/total = world.maxx * world.maxy
	if(!islist(runs) || !runs.len || runs.len % 2) throw EXCEPTION("Invalid plain cell runs on z=[z]")
	var/list/cells = new /list(total)
	var/cell = 0
	for(var/i = 1, i <= runs.len, i += 2)
		var/template = runs[i]
		var/length = runs[i + 1]
		if(!isnum(template) || template < 0 || template > count || template != round(template) || !isnum(length) || length < 1 || length != round(length) || cell + length > total) throw EXCEPTION("Invalid plain cell run on z=[z]")
		for(var/n = 1, n <= length, n++)
			cells[++cell] = template
		// A million-cell level is far past the engine's loop check without a yield.
		TICK_CHECK
	if(cell != total) throw EXCEPTION("Plain cell runs do not cover z=[z]")
	return list("templates" = templates, "cells" = cells)

// The turf type and the fields of the plain cell at x, y.
/map_storage/proc/plain_cell_type(list/template, x, y)
	var/datum/sparse_baseline/B = template["baseline"]
	return B ? B.cell_type(x, y) : template["type"]

/map_storage/proc/plain_cell_values(list/template, x, y)
	var/datum/sparse_baseline/B = template["baseline"]
	return B ? (B.cell_fields(x, y) || list()) : template["fields"]

// Every turf reference a level's grid holds, for reachability walks. Full
// levels list every cell; sparse levels list their saved cells only, since
// a regenerated cell holds nothing.
/map_storage/proc/level_turf_refs(savefile/F, z)
	var/list/refs = list()
	var/list/saved = saved_level_cells(F, z, sparse_level_header(F))
	var/list/rows = saved["refs"]
	for(var/row in rows) refs += rows[row]
	return refs
