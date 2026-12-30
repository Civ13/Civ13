// What a square of streamed ground (streamed_ground.dm) keeps on disk: only the
// tiles that differ from what the seed makes there, each whole.
//
//   <folder>/map.json              version, map, ground source, width, height, seed
//   <folder>/<cx / 32>/<cx>_<cy>.json   {"v": 1, "tiles": {"<number>": tile}, "cars": [vehicle]}
//
// A tile is {"t": turf type, "f": the flooring laid on it when that is not its
// type's own ("" for none), "v": its changed fields, "m": [everything on it]}.
// Things are the records a ship's deck cargo travels as (region_travel_generic.dm).
// Vehicles in parts have records of their own (ground_vehicles.dm).
//
// A square holding something that cannot be written this way (a person, a
// grip) is held in memory instead: nothing is ever dropped. When it
// is written down without being unloaded, people are left out, and of anything
// else that cannot be written, what was last known about it is kept.

#define GROUND_RECORD_VERSION 1

/// Fields of a turf that its place, its light or the running world work out again.
var/global/list/ground_turf_skip = null
/// Turf type -> field -> default value, split by floored vs unfloored (avoids per-turf string key churn).
var/global/list/ground_turf_defaults_floor = null
var/global/list/ground_turf_defaults_plain = null
/// Turf type -> integer schema id registered in outbreak_shim for C-speed turf_dirty() checks.
var/global/list/ground_turf_schema_floor = null
var/global/list/ground_turf_schema_plain = null
var/global/ground_turf_schema_next = 0
/// /obj type -> integer schema id (1..511, or 0 for DM fallback) registered in outbreak_shim for Rev 4 C fingerprinting.
var/global/list/ground_obj_schema_map = null
var/global/ground_obj_schema_next = 0
/// Assoc list of always-ignored atom base types passed to Rev 4 C bulk scans (mirrors ground_ignores()).
var/global/list/ground_ignore_types_cache = null
/// Cached "1".."1024" tile index keys to avoid per-tile string allocations.
var/global/list/ground_index_keys_cache = null

/proc/ground_ignore_types()
	if (!ground_ignore_types_cache)
		ground_ignore_types_cache = list(
			/atom/movable/overlay = TRUE,
			/obj/chat_text = TRUE,
			/obj/effect = TRUE,
			/atom/movable/lighting_overlay = TRUE,
			/atom/movable/lighting_fullbright = TRUE,
			/mob/observer = TRUE,
			/obj/roof/canopy = TRUE,
			/obj/map_metadata = TRUE,
			/mob/living/simple_animal/hostile/human/zombie/walker = TRUE,
		)
	return ground_ignore_types_cache

/// Returns the settling field names stripped by ground_settled() for path, or null.
/proc/ground_settling_keys_of(path)
	if (ispath(path, /obj/item))
		if (ispath(path, /obj/item/ammo_casing))
			return list("value", "w_class", "bitesize", "biteamount", "amount_per_transfer_from_this", "pile_hidden", "info_links", "pixel_x", "pixel_y")
		return list("value", "w_class", "bitesize", "biteamount", "amount_per_transfer_from_this", "pile_hidden", "info_links")
	if (ispath(path, /obj/structure/table))
		return list("icon_state", "dir")
	if (ispath(path, /obj/structure/sink) || ispath(path, /obj/structure/toilet))
		return list("wall_mount_dir")
	if (ispath(path, /obj/structure/farming/plant))
		return list("plant_nutrition", "water")
	if (ispath(path, /obj/structure/light_fixture/electric))
		return list("icon_state", "lit")
	return null

/// Registers obj O's type in outbreak_shim for Rev 4 C fingerprinting. Returns schema_id (1..511) or 0 (DM fallback).
/proc/ground_obj_schema_id(obj/O)
	if (!outbreak_shim_has_v4 || !isobj(O))
		return 0
	if (!ground_obj_schema_map)
		ground_obj_schema_map = list()
	var/path = O.type
	var/sid = ground_obj_schema_map[path]
	if (!isnull(sid))
		return sid
	if (!region_travel_ground_type_ok(path) \
		|| ispath(path, /obj/structure/vehicleparts) \
		|| ispath(path, /obj/structure/simple_door) \
		|| ispath(path, /obj/structure/closet/crate/rover_trailer) \
		|| ispath(path, /obj/structure/outbreak_body) \
		|| ispath(path, /obj/covers) \
		|| ispath(path, /obj/structure/wild/berrybush) \
		|| ispath(path, /obj/item/weapon/reagent_containers/food) \
		|| ispath(path, /obj/item/ammo_casing) \
		|| ispath(path, /obj/structure/cutting_board) \
		|| ispath(path, /obj/structure/drill) \
		|| ispath(path, /obj/structure/loom) \
		|| ispath(path, /obj/structure/mill) \
		|| ispath(path, /obj/structure/dehydrator) \
		|| ispath(path, /obj/structure/oilwell) \
		|| ispath(path, /obj/structure/sawmill) \
		|| ispath(path, /obj/structure/vehicle/carriage) \
		|| ispath(path, /obj/structure/chart_helm) \
		|| ispath(path, /obj/structure/airship_helm) \
		|| ispath(path, /obj/structure/hull_tiller) \
		|| ispath(path, /obj/structure/vessel_helm) \
		|| ispath(path, /obj/structure/sea_registry) \
		|| ispath(path, /obj/structure/research_bench) \
		|| ispath(path, /obj/structure/orbit_registry) \
		|| path == /obj/roof/wood || path == /obj/roof/thatch || path == /obj/roof/palm)
		ground_obj_schema_map[path] = 0
		return 0
	if (!region_travel_generic_plain[path])
		region_travel_generic_sort_fields(O)
	var/list/fields = list()
	for (var/k in region_travel_generic_plain[path])
		fields += k
	for (var/k in region_travel_generic_other[path])
		fields += k
	var/list/settling = ground_settling_keys_of(path)
	if (settling)
		fields -= settling
	if (ground_obj_schema_next >= 511)
		ground_obj_schema_map[path] = 0
		return 0
	sid = ++ground_obj_schema_next
	if (!outbreak_shim_register_obj_schema(sid, fields))
		ground_obj_schema_map[path] = 0
		return 0
	ground_obj_schema_map[path] = sid
	return sid

/// Ensures Rev 4 schema maps are allocated before passing them to C bulk scans.
/proc/ground_ensure_schema_maps()
	if (!ground_turf_schema_floor)
		ground_turf_schema_floor = list()
	if (!ground_turf_schema_plain)
		ground_turf_schema_plain = list()
	if (!ground_obj_schema_map)
		ground_obj_schema_map = list()

/// Returns the 1024 expected seed turf typepaths for square S in block() order.
/datum/streamed_ground/proc/expected_square_types(datum/ground_square/S)
	source.turn_to(S)
	var/x0 = S.world_left()
	var/y0 = S.world_bottom()
	var/list/out = new /list(GROUND_SQUARE * GROUND_SQUARE)
	var/idx = 0
	for (var/y = y0 to y0 + GROUND_SQUARE - 1)
		for (var/x = x0 to x0 + GROUND_SQUARE - 1)
			out[++idx] = source.turf_path(x, y)
	return out

/proc/ground_index_keys()
	if (!ground_index_keys_cache)
		var/n = GROUND_SQUARE * GROUND_SQUARE
		ground_index_keys_cache = new /list(n)
		for (var/i in 1 to n)
			ground_index_keys_cache[i] = "[i]"
	return ground_index_keys_cache

/// Deep-copies a JSON-plain record list without calling json_encode()/json_decode() (zero string-table bloat).
/proc/ground_deep_copy_list(list/L)
	if (!islist(L))
		return L
	var/list/out = list()
	for (var/k in L)
		if (isnum(k))
			out += k
		else if (islist(k))
			out += list(ground_deep_copy_list(k))
		else
			var/v = L[k]
			if (!isnull(v))
				out[k] = islist(v) ? ground_deep_copy_list(v) : v
			else
				out += k
	return out

/// Returns TRUE when turf T is a /turf/floor with active flooring, without allocating/calling get_flooring_data().
/proc/ground_turf_has_flooring(turf/T)
	if (!istype(T, /turf/floor))
		return FALSE
	var/turf/floor/F = T
	return (F.flooring || (F.initial_flooring && !F.flooring_stripped)) ? TRUE : FALSE

/// Returns the fields of turf T's type worth keeping, each with the type's own value.
/proc/ground_turf_fields(turf/T, floor = null)
	if (!ground_turf_skip)
		ground_turf_skip = list()
		for (var/key in list(
			"window_coeff", "luminosity", "affecting_lights", "corner_ne", "corner_se", "corner_sw", "corner_nw",
			"grass_registry_index", "water_registry_index", "calcborders", "last_state", "opacity", "density", "level", "icon_old",
			// The same on every turf of a type: nothing in play sets them.
			"load_contents", "should_save", "map_storage_saved_vars", "safe_list_vars", "irrigation_save_version", "dmm_preloader",
			"base_name", "base_desc", "base_icon", "base_icon_state", "initial_flooring", "flooring_stripped", "initial_opacity", "floor_icon_settled",
			"initial_material", "busy", "cooldowns", "extensions", "move_delay", "heat_capacity", "pathweight", "simulated", "allow_spin", "mergewith",
			"interior", "stepsound", "mouse_drop_zone", "deadicon", "uses_winter_overlay", "gender", "suffix", "text", "infra_luminosity",
			"pixel_z", "pixel_w", "icon_w", "icon_z", "maptext", "maptext_x", "maptext_y", "maptext_width", "maptext_height",
			"blend_mode", "vis_flags", "appearance_flags", "render_source", "render_target"))
			ground_turf_skip[key] = TRUE
	. = list()
	// update_icon() / check_relatives() work these out from the flooring or wall material.
	if (isnull(floor))
		floor = ground_turf_has_flooring(T)
	var/derived_look = floor || (istype(T, /turf/wall) && !istype(T, /turf/wall/rockwall))
	for (var/key in region_travel_generic_fields_of(T))
		if (ground_turf_skip[key] || (derived_look && (key in list("name", "desc", "icon", "icon_state"))))
			continue
		.[key] = initial(T.vars[key])

/// Returns the compiled C schema id for turf T's type (0 if byondapi bridge is unavailable or full).
/proc/ground_turf_schema_id(turf/T, has_floor)
	if (!outbreak_shim_has_bridge)
		return 0
	var/list/schemas
	var/list/table
	if (has_floor)
		if (!ground_turf_schema_floor)
			ground_turf_schema_floor = list()
		if (!ground_turf_defaults_floor)
			ground_turf_defaults_floor = list()
		schemas = ground_turf_schema_floor
		table = ground_turf_defaults_floor
	else
		if (!ground_turf_schema_plain)
			ground_turf_schema_plain = list()
		if (!ground_turf_defaults_plain)
			ground_turf_defaults_plain = list()
		schemas = ground_turf_schema_plain
		table = ground_turf_defaults_plain
	var/sid = schemas[T.type]
	if (!isnull(sid))
		return sid
	var/list/defaults = table[T.type]
	if (!defaults)
		defaults = ground_turf_fields(T, has_floor)
		table[T.type] = defaults
	if (ground_turf_schema_next >= 255)
		schemas[T.type] = 0
		return 0
	sid = ++ground_turf_schema_next
	if (!outbreak_shim_register_turf_schema(sid, defaults))
		schemas[T.type] = 0
		return 0
	schemas[T.type] = sid
	return sid

/// Returns turf T's changed fields as key -> plain value, or null.
/proc/ground_turf_changes(turf/T, has_floor = null)
	. = null
	if (isnull(has_floor))
		has_floor = ground_turf_has_flooring(T)
	var/list/table
	if (has_floor)
		if (!ground_turf_defaults_floor)
			ground_turf_defaults_floor = list()
		table = ground_turf_defaults_floor
	else
		if (!ground_turf_defaults_plain)
			ground_turf_defaults_plain = list()
		table = ground_turf_defaults_plain
	var/list/defaults = table[T.type]
	if (!defaults)
		defaults = ground_turf_fields(T, has_floor)
		table[T.type] = defaults
	var/list/now = T.vars
	for (var/key in defaults)
		var/value = now[key]
		if (value == defaults[key] || isdatum(value) || (islist(value) && !length(value)))
			continue
		if (!region_travel_generic_value_ok(value))
			continue
		if (!.)
			. = list()
		.[key] = value

/// Returns the type of the flooring on turf T when it is not the one its type comes with, "" when that one was taken up, or null.
/proc/ground_turf_laid(turf/T)
	if (!istype(T, /turf/floor))
		return null
	var/turf/floor/F = T
	// Clean streamed floors leave flooring null and flooring_stripped FALSE -> always matches initial_flooring.
	if (!F.flooring && !F.flooring_stripped)
		return null
	var/decl/flooring/FL = F.effective_flooring()
	return FL?.type == F.initial_flooring ? null : "[FL?.type]"

/// Returns TRUE when turf T, of the type the seed makes there, has nothing worth writing down: only the pattern its making picked.
/proc/ground_turf_fresh(list/changes, turf/T)
	for (var/key in changes)
		if (key == "soil_nutrition" && (locate(/obj/structure/farming/plant) in T)) // any storey
			continue // what grows there eats it
		if (key != "flooring_override" && key != "deadicon_state")
			return FALSE
	return TRUE

/// Returns TRUE when AM is never written down and never holds a square: light, effects, ghosts, the map's own marker and the dead, who are counted (outbreak/the_dead.dm).
/proc/ground_ignores(atom/movable/AM)
	if (istype(AM, /mob/living/simple_animal))
		var/mob/living/simple_animal/A = AM
		if (A.stat != DEAD && A.on_demand_temporary())
			return TRUE // it is only there while somebody is near
	// A canopy brings the roof under it along (nomadstuff.dm).
	return region_travel_ignorable(AM) || istype(AM, /obj/roof/canopy) || istype(AM, /obj/map_metadata) || istype(AM, /mob/living/simple_animal/hostile/human/zombie/walker) || streamed_ground?.aboard[AM]

/// Returns TRUE for people and whatever else lives that no record takes, nor what they carry.
/proc/ground_leaves_out(atom/movable/AM)
	return ismob(AM) && !region_travel_generic_type_ok(AM.type, REGION_TRAVEL_ROOT_GROUND)

/// Returns the record of one tile, or null when something on it cannot be written.
/// With staying set nothing stops it: people are left out, and a thing that cannot be written goes in as it was in the record was, or as new.
/datum/streamed_ground/proc/tile_record(turf/T, staying = FALSE, list/was = null)
	var/list/record = list("t" = "[T.type]")
	var/laid = ground_turf_laid(T)
	if (!isnull(laid))
		record["f"] = laid
	var/list/changes = ground_turf_changes(T)
	if (changes)
		record["v"] = changes
	var/list/things = null
	for (var/atom/movable/AM as anything in T.contents) // any storey
		if (AM.loc != T || ground_ignores(AM) || QDELETED(AM))
			continue
		var/can_be = region_travel_generic_type_ok(AM.type, REGION_TRAVEL_ROOT_GROUND) && !ground_vehicle_bound(AM)
		if (staying && ground_leaves_out(AM))
			continue
		var/list/thing = ground_vehicle_bound(AM) ? null : region_travel_generic_capture(AM, 0, null, null, staying ? REGION_TRAVEL_ROOT_GROUND_LEFT : REGION_TRAVEL_ROOT_GROUND)
		if (!thing)
			if (!staying)
				return null
			unwritable = "[AM.type] at [T.x],[T.y]"
			if (!can_be)
				continue
			log_game("Streamed ground: [unwritable] cannot be written as it is; the record keeps what was last known of it.")
			thing = list("t" = "[AM.type]")
			for (var/list/known in was?["m"])
				if (known["t"] == thing["t"])
					thing = known
					break
		if (!things)
			things = list()
		things += list(thing)
	if (things)
		record["m"] = things
	return record

/// Returns TRUE when turf T's own fields are compared with what they were when it was made. A laid floor's never change but by hand.
/proc/ground_turf_compared(turf/T)
	return !ground_turf_has_flooring(T)

/// Returns the record of a thing without what it works out by itself a moment after it is made, which is no change either.
/proc/ground_settled(list/thing)
	. = thing
	var/list/inside = thing["c"]
	if (length(inside))
		var/list/settled = list()
		for (var/list/held in inside)
			settled += list(ground_settled(held))
		. = thing.Copy()
		.["c"] = settled
	var/list/fields = thing["v"]
	if (!length(fields) && !length(thing["n"]))
		return
	var/path = text2path(thing["t"])
	var/list/settling = null
	if (ispath(path, /obj/item))
		settling = list("value", "w_class", "bitesize", "biteamount", "amount_per_transfer_from_this", "pile_hidden", "info_links")
		if (ispath(path, /obj/item/ammo_casing))
			settling += list("pixel_x", "pixel_y") // rounds are thrown about anew inside their magazine
	else if (ispath(path, /obj/structure/table))
		settling = list("icon_state", "dir") // from the tables beside it
	else if (ispath(path, /obj/structure/simple_door) && dd_hassuffix("[fields?["name"]]", " door"))
		settling = list("name")
	else if (ispath(path, /obj/structure/sink) || ispath(path, /obj/structure/toilet))
		settling = list("wall_mount_dir") // the wall behind them
	else if (ispath(path, /obj/structure/farming/plant))
		settling = list("plant_nutrition", "water") // it eats and dries out
	else if (ispath(path, /obj/structure/light_fixture/electric))
		settling = list("icon_state", "lit") // whether there is power
	if (!settling)
		return
	// Whole numbers and text are under "v", other numbers under "n".
	for (var/part in list("v", "n"))
		fields = thing[part]
		if (!length(fields) || !length(settling & fields))
			continue
		if (. == thing)
			. = thing.Copy()
		fields = fields - settling
		if (fields.len)
			.[part] = fields
		else
			. -= part

/// Returns one text that stays the same while tile T does, or null when nothing is on it or it cannot be written.
/datum/streamed_ground/proc/tile_print(turf/T, list/record = null)
	if (!record)
		record = tile_record(T, TRUE)
	if (!record)
		return null
	var/list/m_list = record["m"]
	var/laid = record["f"]
	var/has_v = record["v"] && ground_turf_compared(T)
	if (!length(m_list) && isnull(laid) && !has_v)
		return null
	if (outbreak_shim_has_bridge)
		var/list/parts = list()
		for (var/list/thing in m_list)
			var/list/fields = thing["v"]
			if (fields?["ground_stock"] && !ground_opened_in(thing))
				thing = thing.Copy()
				thing -= "c"
				if (fields["ground_unstocked"])
					var/list/clean_fields = fields.Copy()
					clean_fields -= "ground_unstocked"
					if (clean_fields.len)
						thing["v"] = clean_fields
					else
						thing -= "v"
			parts += list(ground_settled(thing))
		if (!isnull(laid))
			parts += "f[laid]"
		if (has_v)
			parts += list(record["v"])
		var/digest = outbreak_shim_hash_value(parts)
		if (digest)
			return digest
	var/text = ""
	for (var/list/thing in m_list)
		var/list/fields = thing["v"]
		if (fields?["ground_stock"] && !ground_opened_in(thing))
			// Nobody has opened it, so what its stock does by itself in there (food ages) or deferred stocking is no change.
			thing = thing.Copy()
			thing -= "c"
			if (fields["ground_unstocked"])
				var/list/clean_fields = fields.Copy()
				clean_fields -= "ground_unstocked"
				if (clean_fields.len)
					thing["v"] = clean_fields
				else
					thing -= "v"
		text += json_encode(ground_settled(thing))
	if (!isnull(laid))
		text += "f[laid]"
	if (has_v)
		text += json_encode(record["v"])
	return length(text) > 200 ? md5(text) : (text || null)

/// Notes what the seed made on S, before anyone near can change it. A tile that something came to or left since is noted as changed.
/// Unless it has to be done at_once, the rest of the game gets its turn in between.
/datum/streamed_ground/proc/print_square(datum/ground_square/S, at_once = TRUE)
	var/list/prints = list()
	var/list/idx_keys = ground_index_keys()
	note_cars(S)
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/list/square_turfs = block(x0, y0, z, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, z)
	if (outbreak_shim_has_v4)
		ground_ensure_schema_maps()
		var/list/ign = ground_ignore_types()
		var/list/res = outbreak_shim_print_square(square_turfs, S.saved, S.made, S.mark, ground_turf_schema_floor, ground_turf_schema_plain, ground_obj_schema_map, ign, aboard)
		if (islist(res))
			var/list/dm_fb = res[3]
			if (length(dm_fb) > 16)
				var/newly_reg = 0
				for (var/fi in dm_fb)
					var/turf/T = square_turfs[fi]
					var/has_fl = ground_turf_has_flooring(T)
					var/list/tmap = has_fl ? ground_turf_schema_floor : ground_turf_schema_plain
					if (isnull(tmap[T.type]) && ground_turf_schema_id(T, has_fl))
						newly_reg++
					for (var/atom/movable/AM as anything in T.contents) // any storey
						if (AM.loc == T && isobj(AM) && !ground_ignores(AM) && isnull(ground_obj_schema_map[AM.type]))
							if (ground_obj_schema_id(AM))
								newly_reg++
				if (newly_reg)
					var/list/res2 = outbreak_shim_print_square(square_turfs, S.saved, S.made, S.mark, ground_turf_schema_floor, ground_turf_schema_plain, ground_obj_schema_map, ign, aboard)
					if (islist(res2))
						res = res2
						dm_fb = res[3]
			var/list/cp = res[1]
			S.c_prints = length(cp) ? cp : null
			for (var/ci in res[2])
				prints[idx_keys[ci]] = "changed"
			for (var/fi in dm_fb)
				var/turf/T = square_turfs[fi]
				var/key = idx_keys[fi]
				if (S.made && !tile_as_made(S, T, fi))
					prints[key] = "changed"
					continue
				var/has_fl = ground_turf_has_flooring(T)
				var/list/tmap = has_fl ? ground_turf_schema_floor : ground_turf_schema_plain
				if (isnull(tmap[T.type]))
					ground_turf_schema_id(T, has_fl)
				for (var/atom/movable/AM as anything in T.contents) // any storey
					if (AM.loc == T && isobj(AM) && !ground_ignores(AM) && isnull(ground_obj_schema_map[AM.type]))
						ground_obj_schema_id(AM)
				if (T.contents.len || ground_turf_compared(T))
					var/print = tile_print(T)
					if (print)
						prints[key] = print
				if (!at_once)
					breathe(S)
			S.prints = prints
			S.made = null
			return
	S.c_prints = null
	var/index = 0
	for (var/turf/T as anything in square_turfs)
		index++
		var/key = idx_keys[index]
		if (S.saved[key])
			continue
		if (S.made && !tile_as_made(S, T, index))
			prints[key] = "changed" // no print reads so
		else if (T.contents.len || ground_turf_compared(T))
			var/print = tile_print(T)
			if (print)
				prints[key] = print
			if (!at_once)
				breathe(S)
	S.prints = prints
	S.made = null

/// Returns TRUE while just the things S's making put on T, its tile index, stand there: none has come or gone.
/datum/streamed_ground/proc/tile_as_made(datum/ground_square/S, turf/T, index)
	var/left = S.made[index] || 0
	var/mark = S.mark + index
	for (var/atom/movable/AM as anything in T) // any storey
		if (AM.loc == T && !ground_ignores(AM))
			if (AM.ground_mark != mark)
				return FALSE
			left--
	return !left

/// Returns how many things that count stand on T.
/datum/streamed_ground/proc/tile_things(turf/T)
	. = 0
	for (var/atom/movable/AM as anything in T.contents) // any storey
		// Something wider than a tile is in the contents of each it lies over; it counts on its own.
		if (AM.loc == T && !ground_ignores(AM))
			.++

/// Returns how many things that count stand on S.
/datum/streamed_ground/proc/count_things(datum/ground_square/S)
	. = 0
	for (var/turf/T as anything in block(S.left(), S.bottom(), z, S.left() + GROUND_SQUARE - 1, S.bottom() + GROUND_SQUARE - 1, z))
		if (T.contents.len)
			. += tile_things(T)

/// Returns TRUE when S was never near anyone and shows no sign that something reached it from afar.
/datum/streamed_ground/proc/square_untouched(datum/ground_square/S, list/square_turfs = null, list/expected_types = null)
	if (S.prints || !cars_as_made(S))
		return FALSE
	if (!square_turfs)
		var/x0 = S.left()
		var/y0 = S.bottom()
		square_turfs = block(x0, y0, z, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, z)
	if (!S.possibly_dirty && !S.saved.len && !S.parked.len)
		// Fast O(N) C contents-count check (or 1-pass DM count without turf_path/laid) catches direct raw .loc = T assignments too!
		var/cnt = 0
		for (var/turf/T as anything in square_turfs)
			if (T.contents.len)
				for (var/atom/movable/AM as anything in T.contents) // any storey
					if (AM.loc == T && !ground_ignores(AM))
						if (!AM.ground_mark)
							S.possibly_dirty = TRUE
							return FALSE
						cnt++
		if (cnt == S.things)
			clean_unloads++
			return TRUE
		S.possibly_dirty = TRUE
		return FALSE
	if (outbreak_shim_has_v4)
		if (!expected_types)
			expected_types = expected_square_types(S)
		var/c_unt = outbreak_shim_scan_square_untouched(square_turfs, expected_types, S.made, S.saved, S.mark, S.things, ground_ignore_types(), aboard)
		if (c_unt == 1)
			return TRUE
		if (c_unt == 0)
			return FALSE
	source.turn_to(S)
	var/list/idx_keys = ground_index_keys()
	var/list/made = S.made
	var/list/saved = S.saved
	var/has_saved = saved.len
	var/mark = S.mark
	var/total_things = 0
	var/index = 0
	for (var/turf/T as anything in square_turfs)
		index++
		var/key = has_saved ? idx_keys[index] : null
		var/list/rec = key ? saved[key] : null
		if (T.contents.len)
			var/tile_cnt = 0
			var/want_mark = mark + index
			var/mark_ok = TRUE
			for (var/atom/movable/AM as anything in T.contents) // any storey
				if (AM.loc == T && !ground_ignores(AM))
					tile_cnt++
					if (AM.ground_mark != want_mark)
						mark_ok = FALSE
			total_things += tile_cnt
			if (made && !rec && (!mark_ok || tile_cnt != (made[index] || 0)))
				return FALSE
		else if (made && !rec && (made[index] || 0))
			return FALSE
		var/laid = ground_turf_laid(T)
		var/exp_type = expected_types ? expected_types[index] : source.turf_path(S.world_left() + (index - 1) % GROUND_SQUARE, S.world_bottom() + round((index - 1) / GROUND_SQUARE))
		if (T.type != exp_type || !isnull(laid))
			if (!rec || rec["t"] != "[T.type]" || rec["f"] != laid)
				return FALSE
	return total_things == S.things

/// Returns TRUE when T, tile index of S, is still what the seed makes there. record is T's own.
/datum/streamed_ground/proc/tile_fresh(datum/ground_square/S, turf/T, index, list/record)
	var/wx = S.world_left() + (index - 1) % GROUND_SQUARE
	var/wy = S.world_bottom() + round((index - 1) / GROUND_SQUARE)
	if (T.type != source.turf_path(wx, wy) || (!ground_turf_compared(T) && !ground_turf_fresh(record["v"], T)))
		return FALSE
	if (!S.prints)
		return FALSE
	var/dm_print = S.prints[ground_index_keys()[index]]
	if (!isnull(dm_print))
		return tile_print(T, record) == dm_print
	if (S.c_prints && outbreak_shim_has_v4)
		var/list/cp = S.c_prints
		var/cp_len = cp.len
		for (var/i = 1, i <= cp_len, i += 4)
			if (cp[i] == index)
				var/list/extra_ign = null
				for (var/atom/movable/AM as anything in T.contents) // any storey
					if (AM.loc == T && istype(AM, /mob/living/simple_animal) && ground_ignores(AM))
						if (!extra_ign)
							extra_ign = list()
						extra_ign += AM
				ground_ensure_schema_maps()
				var/m = outbreak_shim_tile_c_match(T, cp[i + 1], cp[i + 2], cp[i + 3], ground_turf_schema_floor, ground_turf_schema_plain, ground_obj_schema_map, ground_ignore_types(), aboard, extra_ign)
				if (!isnull(m))
					return m
				break
	return isnull(tile_print(T, record))

/// Returns TRUE when nobody and nothing on S has to stay in memory; otherwise sets S.held.
/datum/streamed_ground/proc/can_leave(datum/ground_square/S, list/square_turfs = null)
	S.held = null
	if (!square_turfs)
		var/x0 = S.left()
		var/y0 = S.bottom()
		square_turfs = block(x0, y0, z, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, z)
	for (var/turf/T as anything in square_turfs)
		if (!T.contents.len)
			continue
		for (var/atom/movable/AM as anything in T.contents) // any storey
			if (AM.loc != T || ground_ignores(AM))
				continue
			if (!region_travel_generic_type_ok(AM.type, REGION_TRAVEL_ROOT_GROUND) || AM.pulledby || AM.throwing || ground_vehicle_bound(AM))
				S.held = "[AM.type]"
				return FALSE
	return TRUE

/// Reads tile index of S into tiles, unless it is still what the seed makes there. Returns FALSE when S is leaving and it cannot be written. Tiles read before that hold something now read here go into moved.
/datum/streamed_ground/proc/read_tile(datum/ground_square/S, turf/T, index, list/tiles, list/seen, leaving, list/moved = null)
	var/key = ground_index_keys()[index]
	unwritable = null
	var/list/record = tile_record(T, !leaving, S.saved[key])
	if (!record)
		S.held = "contents of tile [T.x],[T.y]"
		return FALSE
	if (unwritable)
		S.held = unwritable
	for (var/atom/movable/AM as anything in T.contents) // any storey
		if (AM.loc == T && !ground_ignores(AM))
			note_seen(AM, index, seen, moved)
	if (S.saved[key] || !tile_fresh(S, T, index, record))
		tiles[key] = record
	return TRUE

/// Returns tile index of S.
/datum/streamed_ground/proc/tile_of(datum/ground_square/S, index)
	return locate(S.left() + (index - 1) % GROUND_SQUARE, S.bottom() + round((index - 1) / GROUND_SQUARE), z)

/// Notes in seen that AM and everything in it was read on tile index. What people carry was not read.
/datum/streamed_ground/proc/note_seen(atom/movable/AM, index, list/seen, list/moved)
	if (moved && seen[AM] && seen[AM] != index)
		moved |= seen[AM]
	seen[AM] = index
	if (ground_leaves_out(AM))
		return
	for (var/atom/movable/inside as anything in AM.contents)
		note_seen(inside, index, seen, moved)

/// Returns TRUE when AM or something in it was not read on tile index.
/datum/streamed_ground/proc/newly_there(atom/movable/AM, index, list/seen)
	if (seen[AM] != index)
		return TRUE
	if (ground_leaves_out(AM))
		return FALSE
	for (var/atom/movable/inside as anything in AM.contents)
		if (newly_there(inside, index, seen))
			return TRUE
	return FALSE

/// Returns the tile AM lies on or inside something on, or null when it is nowhere or somebody carries it.
/datum/streamed_ground/proc/written_on(atom/movable/AM)
	while (istype(AM.loc, /atom/movable))
		AM = AM.loc
		if (ground_leaves_out(AM))
			return null
	return isturf(AM.loc) && !ground_ignores(AM) ? AM.loc : null

/// Writes down what changed on S, if anything did. Returns FALSE when the disk refuses it.
/// With leaving set, it also gives up, unwritten, when something on it cannot be written or a visitor comes near before it is done.
/datum/streamed_ground/proc/write_square(datum/ground_square/S, leaving = FALSE)
	S.checked_at = world.time
	var/began_at = S.wanted_at
	note_cars(S)
	var/x0 = S.left()
	var/y0 = S.bottom()
	var/list/square_turfs = block(x0, y0, z, x0 + GROUND_SQUARE - 1, y0 + GROUND_SQUARE - 1, z)
	var/list/expected_types = null
	if (!S.prints)
		if (outbreak_shim_has_v4)
			expected_types = expected_square_types(S)
		if (square_untouched(S, square_turfs, expected_types))
			S.held = null
			return TRUE
	S.held = null
	if (leaving && !can_leave(S, square_turfs))
		return FALSE
	var/list/tiles = list()
	// Thing, or thing inside another -> the number of the tile it was read on.
	var/list/seen = list()
	// The numbers of tiles to read again, because something moved while it was read.
	var/list/moved = list()
	var/list/idx_keys = ground_index_keys()
	var/list/prints = S.prints
	var/list/saved = S.saved
	var/has_saved = saved.len
	var/used_c_dirty = FALSE
	var/c_scan_t = world.time
	if (outbreak_shim_has_v4 && prints)
		if (!expected_types)
			expected_types = expected_square_types(S)
		ground_ensure_schema_maps()
		var/list/ign = ground_ignore_types()
		c_scan_t = world.time
		var/list/scan = outbreak_shim_scan_square_dirty(square_turfs, expected_types, saved, prints, S.c_prints, ground_turf_schema_floor, ground_turf_schema_plain, ground_obj_schema_map, ign, aboard)
		if (islist(scan))
			used_c_dirty = TRUE
			for (var/ui in scan[2])
				var/turf/UT = square_turfs[ui]
				if (UT.lighting_overlay)
					unlight_tile(UT)
			var/list/dirty = scan[1]
			var/d_count = 0
			for (var/di in dirty)
				if (d_count && !(d_count % 32))
					breathe(S)
					if (leaving && S.wanted_at > began_at)
						return FALSE
					source.turn_to(S)
				d_count++
				if (!read_tile(S, square_turfs[di], di, tiles, seen, leaving, moved))
					return FALSE
	var/index = 0
	if (!used_c_dirty)
		var/shim_dll = outbreak_shim_has_bridge ? outbreak_shim_dll() : null
		for (var/turf/T as anything in square_turfs)
			if (T.x == x0)
				breathe(S)
				if (leaving && S.wanted_at > began_at)
					return FALSE
				source.turn_to(S)
			if (T.lighting_overlay)
				unlight_tile(T)
			index++
			// Fast-path clean empty tiles with no saved record and no print.
			if (!T.contents.len && prints)
				var/key = idx_keys[index]
				var/wx = S.world_left() + (index - 1) % GROUND_SQUARE
				var/wy = S.world_bottom() + round((index - 1) / GROUND_SQUARE)
				if ((!has_saved || !saved[key]) && !prints[key] && T.type == source.turf_path(wx, wy))
					var/has_floor = ground_turf_has_flooring(T)
					if (has_floor && isnull(ground_turf_laid(T)))
						if (shim_dll)
							var/sid = ground_turf_schema_id(T, TRUE)
							if (sid && !call_ext(shim_dll, "byond:turf_dirty")(T, sid))
								continue
						var/list/changes = ground_turf_changes(T, TRUE)
						if (!changes || ground_turf_fresh(changes, T))
							continue
			if (!read_tile(S, T, index, tiles, seen, leaving, moved))
				return FALSE
	// Those tiles are read again, all in one go, and the vehicles are read now.
	source.turn_to(S)
	note_cars(S)
	var/list/parked = read_cars(S, leaving)
	if (!parked)
		return FALSE
	if (!used_c_dirty)
		index = 0
		for (var/turf/T as anything in square_turfs)
			index++
			if (T.contents.len > (T.lighting_overlay ? 1 : 0))
				for (var/atom/movable/AM as anything in T.contents) // any storey
					if (AM.loc == T && !ground_ignores(AM) && newly_there(AM, index, seen))
						moved |= index
		for (var/atom/movable/AM as anything in seen)
			index = seen[AM]
			if (written_on(AM) != tile_of(S, index))
				moved |= index
	else if (world.time != c_scan_t)
		var/list/rescan = outbreak_shim_scan_square_dirty(square_turfs, expected_types, saved, prints, S.c_prints, ground_turf_schema_floor, ground_turf_schema_plain, ground_obj_schema_map, ground_ignore_types(), aboard)
		if (islist(rescan))
			for (var/ui in rescan[2])
				var/turf/UT = square_turfs[ui]
				if (UT.lighting_overlay)
					unlight_tile(UT)
			for (var/di in rescan[1])
				moved |= di
		else
			index = 0
			for (var/turf/T as anything in square_turfs)
				index++
				if (T.contents.len > (T.lighting_overlay ? 1 : 0))
					for (var/atom/movable/AM as anything in T.contents) // any storey
						if (AM.loc == T && !ground_ignores(AM) && newly_there(AM, index, seen))
							moved |= index
		for (var/atom/movable/AM as anything in seen)
			index = seen[AM]
			if (written_on(AM) != tile_of(S, index))
				moved |= index
	for (index in moved)
		tiles -= idx_keys[index]
		if (!read_tile(S, tile_of(S, index), index, tiles, seen, leaving))
			return FALSE
	if (leaving && S.wanted_at > began_at)
		return FALSE
	var/changed = tiles.len != S.saved.len
	if (!changed)
		if (outbreak_shim_has_bridge)
			var/eq_p = outbreak_shim_values_equal(parked, S.parked)
			changed = isnull(eq_p) ? (json_encode(parked) != json_encode(S.parked)) : !eq_p
		else
			changed = json_encode(parked) != json_encode(S.parked)
	if (!changed)
		for (var/key in tiles)
			if (!S.saved[key])
				changed = TRUE
				break
			if (outbreak_shim_has_bridge)
				var/eq_t = outbreak_shim_values_equal(S.saved[key], tiles[key])
				if (isnull(eq_t) ? (json_encode(S.saved[key]) != json_encode(tiles[key])) : !eq_t)
					changed = TRUE
					break
			else if (json_encode(S.saved[key]) != json_encode(tiles[key]))
				changed = TRUE
				break
	if (!changed)
		return TRUE
	if (!write_raised()) // upper_floors.dm
		S.held = "disk"
		return FALSE
	var/list/file = list("v" = GROUND_RECORD_VERSION, "tiles" = tiles)
	if (parked.len)
		file["cars"] = parked
	if (sidecar_open || sidecar_was_open)
		if (!sidecar_write_square_list(S.cx, S.cy, file))
			S.held = "disk"
			log_game("Streamed ground: square [S.cx],[S.cy] could not be written to the sidecar; it stays in memory.")
			return FALSE
		if (!leaving)
			S.saved = ground_deep_copy_list(tiles)
			S.parked = ground_deep_copy_list(parked)
	else
		var/text = json_encode(file)
		var/path = square_file(S.cx, S.cy)
		// The new file is whole before the old one is touched.
		fdel("[path].new")
		if (!text2file(text, "[path].new") || !fcopy("[path].new", path))
			S.held = "disk"
			log_game("Streamed ground: square [S.cx],[S.cy] could not be written; it stays in memory.")
			return FALSE
		fdel("[path].new")
		if (!leaving)
			// Read back from the text: the records share lists with the things they were taken from, which go on changing.
			file = json_decode(text)
			S.saved = file["tiles"]
			S.parked = file["cars"] || list()
	written++
	return TRUE

/// Writes down every loaded square, without unloading any, and the homes. Returns how many files the disk refused.
/datum/streamed_ground/proc/write_all()
	. = 0
	for (var/key in squares)
		var/datum/ground_square/S = squares[key]
		if (S.clearing)
			continue // written down before it was cleared
		if (!S.ready)
			load_square(S.cx, S.cy, TRUE) // something may already be on it
		S.hurry = TRUE
		if (!write_square(S))
			.++
		S.hurry = FALSE
	if (sidecar_open || sidecar_was_open)
		if (!sidecar_flush())
			.++
		sidecar_maybe_compact(TRUE)
	if ((homes.len || homes_retry_at) && !write_homes())
		.++

/datum/streamed_ground/proc/square_file(cx, cy)
	return "[folder][round(cx / 32)]/[cx]_[cy].json"

/// Returns the tiles written down for S as number -> record. A file cut short by a crash has its copy beside it.
/datum/streamed_ground/proc/read_square(datum/ground_square/S)
	if (sidecar_open || sidecar_was_open)
		var/list/sdata = sidecar_read_square_list(S.cx, S.cy)
		if (!islist(sdata))
			var/raw = sidecar_read_square(S.cx, S.cy)
			if (raw)
				try
					sdata = json_decode(raw)
				catch
					sdata = null
		if (islist(sdata) && sdata["v"] == GROUND_RECORD_VERSION && islist(sdata["tiles"]))
			if (islist(sdata["cars"]))
				S.parked = sdata["cars"]
			return sdata["tiles"]
	var/path = square_file(S.cx, S.cy)
	var/found = FALSE
	for (var/name in list(path, "[path].new"))
		if (!fexists(name))
			continue
		found = TRUE
		var/list/data = null
		try
			data = json_decode(file2text(name))
		catch
			data = null
		if (islist(data) && data["v"] == GROUND_RECORD_VERSION && islist(data["tiles"]))
			if (islist(data["cars"]))
				S.parked = data["cars"]
			return data["tiles"]
	if (found)
		log_game("Streamed ground: the file of square [S.cx],[S.cy] cannot be read; its ground is made new and the file kept as .bad.")
		fcopy(path, "[path].bad")
	return list()

/// Puts a record's flooring and fields back on turf T.
/datum/streamed_ground/proc/restore_turf(turf/T, list/record)
	if (!isnull(record["f"]) && istype(T, /turf/floor))
		var/turf/floor/F = T
		var/laid = text2path(record["f"])
		F.flooring = laid ? get_flooring_data(laid) : null
		F.flooring_stripped = (!laid && F.initial_flooring) ? TRUE : FALSE
		if (!laid && F.initial_flooring && F.icon != F.base_icon)
			F.icon = F.base_icon
	var/list/fields = record["v"]
	for (var/key in fields)
		region_travel_generic_set(T, key, fields[key])

/// Puts back what was recorded on tile index of S.
/datum/streamed_ground/proc/restore_things(datum/ground_square/S, index)
	var/list/record = S.saved[ground_index_keys()[index]]
	var/turf/T = tile_of(S, index)
	for (var/list/thing in record["m"])
		var/atom/movable/AM = region_travel_make_record(thing, T)
		if (AM)
			S.things++
			restore_plain(AM, thing)
			if (isobj(AM))
				var/obj/O = AM
				if (istype(O, /obj/structure/tent) && !(locate(/obj/roof/canopy) in T))
					var/area/A = get_area(T)
					if (A && A.location == AREA_OUTSIDE)
						new /obj/roof/canopy(T)
				if (O.ground_stock)
					// Making it again may have moved things in and out of it.
					O.ground_opened = ground_opened_in(thing)
					if (!isnull(O.ground_opened))
						O.ground_unstocked = FALSE
					refill(O)
		else
			log_game("Streamed ground: [thing["t"]] at [T.x],[T.y] could not be made again.")
	if (record["v"] || !isnull(record["f"]))
		T.update_icon()

/// Sets the fields the record leaves out, because they held what their type gives them, back to that: making AM again may have picked others at random.
/datum/streamed_ground/proc/restore_plain(atom/movable/AM, list/record)
	if (istype(AM, /obj/item))
		return // an item's record holds every field its making can pick
	if (!region_travel_generic_plain[AM.type])
		region_travel_generic_sort_fields(AM)
	var/list/plain = region_travel_generic_plain[AM.type]
	var/list/written = list()
	for (var/part in list("v", "n", "y", "m", "l", "p"))
		written |= record[part]
	var/list/now = AM.vars
	for (var/key in plain)
		var/value = now[key]
		if (value != plain[key] && !(key in written) && (isnum(value) || istext(value) || isnull(value)))
			now[key] = plain[key]

/// Reads the map's seed, or writes it down with what the map is on the first start. Returns FALSE when the saved ground is another map's.
/datum/streamed_ground/proc/read_map_record(source_path)
	var/path = "[folder]map.json"
	if (!fexists(path))
		if (!seed)
			seed = rand(1, 16777215)
		return text2file(json_encode(list("v" = GROUND_RECORD_VERSION, "map" = "[map.type]", "source" = "[source_path]", "width" = width, "height" = height, "seed" = num2text(seed, 9), "floors" = 1)), path)
	var/list/data
	try
		data = json_decode(file2text(path))
	catch
		data = null
	if (!islist(data) || data["v"] != GROUND_RECORD_VERSION || data["map"] != "[map.type]" || data["source"] != "[source_path]" || data["width"] != width || data["height"] != height || !text2num(data["seed"]))
		world.log << "Streamed ground: [path] is not the record of a [width] x [height] [map.type] made by [source_path]. Nothing was started or changed."
		return FALSE
	seed = text2num(data["seed"])
	begun_low = !data["floors"]
	return TRUE

#undef GROUND_RECORD_VERSION
