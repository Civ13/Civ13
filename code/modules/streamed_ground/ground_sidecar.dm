// Native 64-bit Sapphire sidecar bridge for streamed ground (tools/outbreak_world/).
// Lazy-probed: adds zero eagerly initialized global lists and fails closed to
// pure-DM JSON persistence when the library is absent or non-trusted.

var/global/outbreak_shim_dll_path = null
var/global/outbreak_world_helper_path = null
var/global/outbreak_shim_checked = FALSE
var/global/outbreak_shim_ok = FALSE
var/global/outbreak_shim_has_batch = FALSE
var/global/outbreak_shim_has_bridge = FALSE
var/global/outbreak_shim_has_v4 = FALSE
var/global/outbreak_shim_has_v5 = FALSE

/// Returns the path to the 32-bit outbreak_shim native library if present on disk, or null.
/proc/outbreak_shim_dll()
	if (outbreak_shim_dll_path)
		return outbreak_shim_dll_path
	var/explicit = world.params["outbreak_shim"]
	if (explicit && fexists(explicit))
		outbreak_shim_dll_path = explicit
		return explicit
	var/list/candidates
	if (world.system_type == MS_WINDOWS)
		candidates = list(
			"outbreak_shim.dll",
			"./outbreak_shim.dll",
			"tools/outbreak_world/bin/windows/outbreak_shim.dll",
		)
	else
		candidates = list(
			"./liboutbreak_shim.so",
			"liboutbreak_shim.so",
			"tools/outbreak_world/bin/linux/liboutbreak_shim.so",
		)
	for (var/path in candidates)
		if (fexists(path))
			outbreak_shim_dll_path = path
			return path
	return null

/// Returns the path to the 64-bit outbreak_world sidecar executable if present, or null.
/proc/outbreak_world_helper()
	if (outbreak_world_helper_path)
		return outbreak_world_helper_path
	var/explicit = world.params["outbreak_world"]
	if (explicit && fexists(explicit))
		outbreak_world_helper_path = explicit
		return explicit
	var/list/candidates
	if (world.system_type == MS_WINDOWS)
		candidates = list(
			"outbreak_world.exe",
			"./outbreak_world.exe",
			"tools/outbreak_world/bin/windows/outbreak_world.exe",
		)
	else
		candidates = list(
			"./outbreak_world",
			"outbreak_world",
			"tools/outbreak_world/bin/linux/outbreak_world",
		)
	for (var/path in candidates)
		if (fexists(path))
			outbreak_world_helper_path = path
			return path
	return null

/// Returns TRUE when outbreak_shim is present and answers world_info with the expected ABI tag.
/proc/outbreak_shim_available()
	if (outbreak_shim_checked)
		return outbreak_shim_ok
	outbreak_shim_checked = TRUE
	var/dll = outbreak_shim_dll()
	if (!dll)
		outbreak_shim_ok = FALSE
		return FALSE
	try
		var/raw = call_ext(dll, "byond:world_info")()
		if (!istext(raw) || !length(raw))
			outbreak_shim_ok = FALSE
			return FALSE
		var/list/info = json_decode(raw)
		if (islist(info) && info["abi"] == "civ13-outbreak-world-v1")
			outbreak_shim_ok = TRUE
			var/list/feats = info["features"]
			if (islist(feats))
				outbreak_shim_has_batch = ("batch_sim" in feats) ? TRUE : FALSE
				outbreak_shim_has_bridge = ("byond_bridge" in feats) ? TRUE : FALSE
				outbreak_shim_has_v4 = ("bulk_v4" in feats) ? TRUE : FALSE
				outbreak_shim_has_v5 = ("sim_v5" in feats) ? TRUE : FALSE
			return TRUE
	catch
		outbreak_shim_ok = FALSE
		outbreak_shim_has_batch = FALSE
		outbreak_shim_has_bridge = FALSE
		outbreak_shim_has_v4 = FALSE
		outbreak_shim_has_v5 = FALSE
	return FALSE

/// Recursively hashes a DM value tree in-process via byondapi.h without interning json_encode() strings.
/proc/outbreak_shim_hash_value(val)
	if (!outbreak_shim_has_bridge)
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		return call_ext(dll, "byond:hash_value")(val)
	catch
		return null

/// Recursively compares two DM value trees in-process via byondapi.h without interning json_encode() strings.
/proc/outbreak_shim_values_equal(a, b)
	if (!outbreak_shim_has_bridge)
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		return call_ext(dll, "byond:values_equal")(a, b) ? TRUE : FALSE
	catch
		return null

/// Registers a turf type's saved-field defaults assoc list under schema_id for C-speed turf_dirty() checks.
/proc/outbreak_shim_register_turf_schema(schema_id, list/defaults)
	if (!outbreak_shim_has_bridge)
		return FALSE
	var/dll = outbreak_shim_dll()
	if (!dll)
		return FALSE
	try
		return call_ext(dll, "byond:register_turf_schema")(schema_id, defaults) ? TRUE : FALSE
	catch
		return FALSE

/// Returns TRUE if turf T has any non-fresh modified saved field under schema_id, FALSE if clean, or null if unavailable.
/proc/outbreak_shim_turf_dirty(turf/T, schema_id)
	if (!outbreak_shim_has_bridge || !schema_id)
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		return call_ext(dll, "byond:turf_dirty")(T, schema_id) ? TRUE : FALSE
	catch
		return null

/// Registers an /obj type's saved field names under schema_id (1..511) for C-speed tile fingerprinting.
/proc/outbreak_shim_register_obj_schema(schema_id, list/field_names)
	if (!outbreak_shim_has_v4 || !schema_id || !islist(field_names))
		return FALSE
	var/dll = outbreak_shim_dll()
	if (!dll)
		return FALSE
	try
		return call_ext(dll, "byond:register_obj_schema")(schema_id, field_names) ? TRUE : FALSE
	catch
		return FALSE

/// Bulk C print_square() pass over square_turfs: returns list(c_prints, changed_indices, dm_fallback_indices) or null.
/proc/outbreak_shim_print_square(list/square_turfs, list/saved_map, list/made_list, base_mark, list/turf_schema_floor, list/turf_schema_plain, list/obj_schema_map, list/ignore_types, list/aboard_map)
	if (!outbreak_shim_has_v4 || !islist(square_turfs))
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		var/list/res = call_ext(dll, "byond:print_square")(square_turfs, saved_map, made_list, base_mark, turf_schema_floor, turf_schema_plain, obj_schema_map, ignore_types, aboard_map)
		return islist(res) && res.len == 3 ? res : null
	catch
		return null

/// Bulk C write_square() dirty scan over square_turfs: returns list(dirty_indices, unlight_indices) or null.
/proc/outbreak_shim_scan_square_dirty(list/square_turfs, list/expected_types, list/saved_map, list/prints_map, list/c_prints, list/turf_schema_floor, list/turf_schema_plain, list/obj_schema_map, list/ignore_types, list/aboard_map)
	if (!outbreak_shim_has_v4 || !islist(square_turfs))
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		var/list/res = call_ext(dll, "byond:scan_square_dirty")(square_turfs, expected_types, saved_map, prints_map, c_prints, turf_schema_floor, turf_schema_plain, obj_schema_map, ignore_types, aboard_map)
		return islist(res) && res.len == 2 ? res : null
	catch
		return null

/// Single-tile C fingerprint verification for tile_fresh() fallback on a c_prints tile.
/proc/outbreak_shim_tile_c_match(turf/T, expected_h1, expected_h2, expected_h3, list/turf_schema_floor, list/turf_schema_plain, list/obj_schema_map, list/ignore_types, list/aboard_map, list/extra_ignore_atoms = null)
	if (!outbreak_shim_has_v4 || !T)
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		return call_ext(dll, "byond:tile_c_match")(T, expected_h1, expected_h2, expected_h3, turf_schema_floor, turf_schema_plain, obj_schema_map, ignore_types, aboard_map, extra_ignore_atoms) ? TRUE : FALSE
	catch
		return null

/// Bulk C square_untouched() scan over square_turfs: returns 1 (untouched), 0 (touched), or null/-1 (DM fallback).
/proc/outbreak_shim_scan_square_untouched(list/square_turfs, list/expected_types, list/made_list, list/saved_map, base_mark, expected_things, list/ignore_types, list/aboard_map)
	if (!outbreak_shim_has_v4 || !islist(square_turfs))
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		var/res = call_ext(dll, "byond:scan_square_untouched")(square_turfs, expected_types, made_list, saved_map, base_mark, expected_things, ignore_types, aboard_map)
		return isnum(res) ? res : null
	catch
		return null

/// Bulk C draw_floors() 8-neighbor edge scan: returns list(update_turfs, override_turfs, unknown_turfs) or null.
/proc/outbreak_shim_scan_floor_edges(list/grid_turfs, across, filler_type, list/floor_info_map)
	if (!outbreak_shim_has_v4 || !islist(grid_turfs))
		return null
	var/dll = outbreak_shim_dll()
	if (!dll)
		return null
	try
		var/list/res = call_ext(dll, "byond:scan_floor_edges")(grid_turfs, across, filler_type, floor_info_map)
		return islist(res) && res.len == 3 ? res : null
	catch
		return null

/// Returns decoded metadata from outbreak_shim, or null when unavailable.
/proc/outbreak_shim_info()
	if (!outbreak_shim_available())
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:world_info")()
		if (istext(raw) && length(raw))
			return json_decode(raw)
	catch
		return null
	return null

/// Returns live 32-bit virtual address space telemetry as an associative list, or null when unavailable.
/proc/outbreak_va_pressure()
	if (!outbreak_shim_available())
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:va_pressure")()
		if (istext(raw) && length(raw))
			return json_decode(raw)
	catch
		return null
	return null

/datum/streamed_ground
	/// TRUE when the 64-bit Sapphire sidecar is open for square KKV storage and spatial simulation.
	var/sidecar_open = FALSE
	/// TRUE once the sidecar opened in this session (preserved across crash/reopen retries to prevent loose-JSON split-brain).
	var/sidecar_was_open = FALSE
	/// Optional path to a mounted Sapphire SPK tile pack archive (e.g. converted Knox County 78 x 63 cells).
	var/sidecar_spk = null
	/// world.time when 32-bit VA pressure was last sampled.
	var/va_checked_at = 0
	/// TRUE while 32-bit VA free headroom or contiguous low-2G space is below safety thresholds.
	var/va_tight = FALSE
	var/last_va_free_mb = 0
	var/last_va_below2g_mb = 0
	/// world.time when periodic WAL compaction was last checked.
	var/sidecar_compact_at = 0
	/// world.time when a sidecar reopen retry was last attempted.
	var/sidecar_reopened_at = 0
	/// TRUE once a persistent sidecar transport error has been logged.
	var/sidecar_fail_logged = FALSE

/// Starts the 64-bit Sapphire sidecar if both outbreak_shim and outbreak_world are available.
/datum/streamed_ground/proc/open_sidecar()
	if (sidecar_open || !outbreak_shim_available())
		return sidecar_open
	var/helper = outbreak_world_helper()
	if (!helper)
		return FALSE
	var/spk = sidecar_spk || map?.streamed_spk || world.params["spk"] || ""
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:open_world")(folder, width, height, seed, spk, helper)
		if (istext(raw) && length(raw))
			var/list/info = json_decode(raw)
			if (islist(info) && info["ok"])
				sidecar_open = TRUE
				sidecar_was_open = TRUE
				sidecar_spk = spk
				sidecar_fail_logged = FALSE
				world.log << "Streamed ground sidecar: opened 64-bit Sapphire KKV ([info["live"]] live squares, spk=[info["spk"]], entries=[info["spk_entries"]])."
				return TRUE
			world.log << "Streamed ground sidecar: open refused ([raw]); continuing in pure-DM mode."
	catch (var/exception/E)
		world.log << "Streamed ground sidecar: open failed ([E.name]); continuing in pure-DM mode."
	sidecar_open = FALSE
	return FALSE

/// Attempts one throttled clean reopen after a sidecar RPC transport failure.
/datum/streamed_ground/proc/reopen_sidecar()
	if (!outbreak_shim_available())
		return FALSE
	if (sidecar_reopened_at && world.time - sidecar_reopened_at < 5 SECONDS)
		return FALSE
	sidecar_reopened_at = world.time
	close_sidecar(FALSE)
	return open_sidecar()

/// Closes the 64-bit sidecar cleanly. Intentional closes also clear sidecar_was_open.
/datum/streamed_ground/proc/close_sidecar(intentional = TRUE)
	if (intentional)
		sidecar_was_open = FALSE
	if (!sidecar_open)
		return
	sidecar_open = FALSE
	if (!outbreak_shim_available())
		return
	try
		call_ext(outbreak_shim_dll(), "byond:close_world")()
	catch
		return

/// Polls 32-bit VA pressure periodically and updates va_tight with hysteresis to avoid thrashing.
/datum/streamed_ground/proc/check_va_pressure()
	if (!outbreak_shim_available())
		va_tight = FALSE
		return
	if (va_checked_at && world.time - va_checked_at < GROUND_VA_CHECK_EVERY)
		return
	va_checked_at = world.time
	var/list/vp = outbreak_va_pressure()
	if (!islist(vp))
		return
	var/free_mb = vp["free_mb"]
	var/below2g_mb = vp["largest_free_below_2g_mb"]
	if (!isnum(free_mb) || !isnum(below2g_mb))
		return
	last_va_free_mb = free_mb
	last_va_below2g_mb = below2g_mb
	if (va_tight)
		if (last_va_free_mb >= GROUND_VA_RECOVER_MB && last_va_below2g_mb >= GROUND_VA_BELOW2G_RECOVER_MB)
			va_tight = FALSE
	else
		if (last_va_free_mb < GROUND_VA_LOW_MB || last_va_below2g_mb < GROUND_VA_BELOW2G_MIN_MB)
			va_tight = TRUE

/// Returns TRUE when loaded squares should evict aggressively due to count or 32-bit VA pressure.
/datum/streamed_ground/proc/memory_tight()
	return va_tight || squares.len > GROUND_PLENTY

/// Stores square cx, cy JSON record in the 64-bit Sapphire LZ4+CRC32C KKV WAL. Returns TRUE on success.
/datum/streamed_ground/proc/sidecar_write_square(cx, cy, text)
	if (!sidecar_open && (!sidecar_was_open || !reopen_sidecar()))
		return FALSE
	var/res = null
	try
		res = call_ext(outbreak_shim_dll(), "byond:put_square")(cx, cy, text)
	catch
		res = "ERR:rpc"
	if (res == "OK")
		sidecar_fail_logged = FALSE
		return TRUE
	if ((res == "ERR:rpc" || res == "ERR:not open") && reopen_sidecar())
		try
			res = call_ext(outbreak_shim_dll(), "byond:put_square")(cx, cy, text)
		catch
			res = "ERR:rpc"
		if (res == "OK")
			sidecar_fail_logged = FALSE
			return TRUE
	if (!sidecar_fail_logged)
		sidecar_fail_logged = TRUE
		log_game("Streamed ground sidecar: put_square([cx],[cy]) failed ([res || "null"]); keeping squares in memory.")
	return FALSE

/// Stores square cx, cy record list directly via C JSON serializer (zero BYOND 32-bit string-table allocation).
/datum/streamed_ground/proc/sidecar_write_square_list(cx, cy, list/record)
	if (!outbreak_shim_has_bridge)
		return sidecar_write_square(cx, cy, json_encode(record))
	if (!sidecar_open && (!sidecar_was_open || !reopen_sidecar()))
		return FALSE
	var/dll = outbreak_shim_dll()
	if (!dll)
		return sidecar_write_square(cx, cy, json_encode(record))
	var/res = null
	try
		res = call_ext(dll, "byond:put_square_list")(cx, cy, record)
	catch
		res = "ERR:rpc"
	if (res == "OK")
		sidecar_fail_logged = FALSE
		return TRUE
	if ((res == "ERR:rpc" || res == "ERR:not open") && reopen_sidecar())
		try
			res = call_ext(dll, "byond:put_square_list")(cx, cy, record)
		catch
			res = "ERR:rpc"
		if (res == "OK")
			sidecar_fail_logged = FALSE
			return TRUE
	if (!sidecar_fail_logged)
		sidecar_fail_logged = TRUE
		log_game("Streamed ground sidecar: put_square_list([cx],[cy]) failed ([res || "null"]); keeping squares in memory.")
	return FALSE

/// Reads square cx, cy JSON record from the 64-bit Sapphire KKV WAL, or null if absent.
/datum/streamed_ground/proc/sidecar_read_square(cx, cy)
	if (!sidecar_open && (!sidecar_was_open || !reopen_sidecar()))
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:get_square")(cx, cy)
		return istext(raw) && length(raw) ? raw : null
	catch
		return null

/// Reads and decodes square cx, cy record directly in C into a DM list (zero whole-square JSON string interning), or null.
/datum/streamed_ground/proc/sidecar_read_square_list(cx, cy)
	if (!outbreak_shim_has_v4)
		return null
	if (!sidecar_open && (!sidecar_was_open || !reopen_sidecar()))
		return null
	try
		var/list/parsed = call_ext(outbreak_shim_dll(), "byond:get_square_list")(cx, cy)
		return islist(parsed) ? parsed : null
	catch
		return null

/// Flushes the 64-bit Sapphire WAL to durable storage. Returns TRUE on success.
/datum/streamed_ground/proc/sidecar_flush()
	if (!sidecar_open && (!sidecar_was_open || !reopen_sidecar()))
		return FALSE
	var/res = null
	try
		res = call_ext(outbreak_shim_dll(), "byond:flush_world")()
	catch
		res = "ERR:rpc"
	if (res == "OK")
		return TRUE
	if ((res == "ERR:rpc" || res == "ERR:not open") && reopen_sidecar())
		try
			return call_ext(outbreak_shim_dll(), "byond:flush_world")() == "OK"
		catch
			return FALSE
	return FALSE

/// Runs atomic WAL compaction on the 64-bit Sapphire sidecar. Returns decoded stats list, or null.
/datum/streamed_ground/proc/sidecar_compact()
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:compact_world")()
		if (istext(raw) && length(raw))
			var/list/info = json_decode(raw)
			if (islist(info) && info["ok"])
				return info
	catch
		return null
	return null

/// Checks WAL bloat periodically (or on shutdown when force=TRUE) and compacts when >= 16 MiB and >= 50% dead.
/datum/streamed_ground/proc/sidecar_maybe_compact(force = FALSE)
	if (!sidecar_open)
		return FALSE
	if (!force && sidecar_compact_at && world.time - sidecar_compact_at < GROUND_SIDECAR_COMPACT_EVERY)
		return FALSE
	sidecar_compact_at = world.time
	var/list/st = sidecar_stats()
	if (!islist(st) || !st["opened"])
		return FALSE
	var/wal_bytes = st["wal_bytes"] || 0
	var/dead_bytes = st["dead_bytes"] || 0
	if (wal_bytes < GROUND_SIDECAR_COMPACT_MIN_BYTES || dead_bytes * 2 < wal_bytes)
		return FALSE
	var/list/res = sidecar_compact()
	if (islist(res) && res["ok"])
		log_game("Streamed ground sidecar: compacted WAL ([res["before_bytes"]] -> [res["after_bytes"]] B, reclaimed [res["reclaimed_bytes"]] B, cleared [res["tombstones_cleared"]] tombstones).")
		return TRUE
	return FALSE

/// Returns a 1024-character encoded tile strip from the mounted Sapphire SPK archive, or null.
/datum/streamed_ground/proc/sidecar_spk_square(cx, cy)
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:spk_square")(cx, cy)
		return istext(raw) && length(raw) ? raw : null
	catch
		return null

/// Returns decoded PZMC multi-layer metadata list {"t", "r"?, "p"} for square cx, cy from SPK, or null.
/datum/streamed_ground/proc/sidecar_spk_square_meta(cx, cy)
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:spk_square_meta")(cx, cy)
		return istext(raw) && length(raw) ? json_decode(raw) : null
	catch
		return null

/// Returns binary-decoded PZMC multi-layer metadata list {"t", "r"?, "p"} directly from C (zero JSON encode/decode), or null.
/datum/streamed_ground/proc/sidecar_spk_square_meta_list(cx, cy)
	if (!sidecar_open || !outbreak_shim_has_v4)
		return null
	try
		var/list/parsed = call_ext(outbreak_shim_dll(), "byond:spk_square_meta_list")(cx, cy)
		return islist(parsed) ? parsed : null
	catch
		return null

/// Sets virtual dead count for square cx, cy in the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_set_dead(cx, cy, count)
	if (!sidecar_open)
		return FALSE
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_set_dead")(cx, cy, count) ? TRUE : FALSE
	catch
		return FALSE

/// Reads virtual dead count for square cx, cy from the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_get_dead(cx, cy)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_get_dead")(cx, cy)
	catch
		return 0

/// Adds a signed delta to square cx, cy in the 64-bit dead-moved grid and returns the new delta.
/datum/streamed_ground/proc/sidecar_add_dead_delta(cx, cy, delta)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_add_dead_delta")(cx, cy, delta)
	catch
		return 0

/// Reads the signed dead-moved delta for square cx, cy from the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_get_dead_delta(cx, cy)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_get_dead_delta")(cx, cy)
	catch
		return 0

/// Returns all non-zero 64-bit dead-moved deltas as an associative list ("cx,cy" -> delta).
/datum/streamed_ground/proc/sidecar_dead_deltas_dump()
	if (!sidecar_open)
		return list()
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:sim_dead_deltas_dump")()
		if (istext(raw) && length(raw))
			var/list/parsed = json_decode(raw)
			if (islist(parsed))
				return parsed
	catch
		return list()
	return list()

/// Loads an associative list ("cx,cy" -> delta) into the 64-bit dead-moved grid.
/datum/streamed_ground/proc/sidecar_dead_deltas_load(list/deltas)
	if (!sidecar_open)
		return FALSE
	try
		var/payload = islist(deltas) && deltas.len ? json_encode(deltas) : "{}"
		return call_ext(outbreak_shim_dll(), "byond:sim_dead_deltas_load")(payload) == "OK"
	catch
		return FALSE

/// Runs the 64-bit Sapphire dead return sweep over all squares, skipping warm squares and home_csv.
/datum/streamed_ground/proc/sidecar_dead_come_back(return_milli, seed_v, home_csv = "")
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_dead_come_back")(world.time, GROUND_HEAT_HALF, return_milli, seed_v, home_csv || "")
	catch
		return 0

/// Sums virtual dead counts across rectangle x0..x1 by y0..y1 in the 64-bit grid.
/datum/streamed_ground/proc/sidecar_dead_sum_rect(x0, y0, x1, y1)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_dead_sum_rect")(x0, y0, x1, y1)
	catch
		return 0

/// Runs the 64-bit Sapphire ring horde pull toward cx, cy across rings with share_milli (0..1000).
/datum/streamed_ground/proc/sidecar_horde_pull(cx, cy, rings, share_milli)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_horde_pull")(cx, cy, rings, share_milli)
	catch
		return 0

/// Runs a batched ring horde pull directly against the 64-bit dead_moved grid in 1 RPC (triples = list(cx, cy, base_count, ...)).
/datum/streamed_ground/proc/sidecar_horde_pull_deltas(cx, cy, rings, share_milli, seed_v, list/triples)
	if (!sidecar_open || !outbreak_shim_has_batch || !length(triples))
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_horde_pull_deltas")(cx, cy, rings, share_milli, seed_v, triples)
	catch
		return 0

/// Adds heat (in thousandths of a unit) to square cx, cy in the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_warm(cx, cy, amount)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_warm")(cx, cy, round(amount * 1000), world.time, GROUND_HEAT_HALF)
	catch
		return 0

/// Adds heat to many squares in 1 RPC (triples = list(cx, cy, amount_milli, ...)).
/datum/streamed_ground/proc/sidecar_warm_batch(list/triples)
	if (!sidecar_open || !outbreak_shim_has_batch || !length(triples))
		return FALSE
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_warm_batch")(triples, world.time, GROUND_HEAT_HALF) ? TRUE : FALSE
	catch
		return FALSE

/// Reads decayed heat (in thousandths of a unit) for square cx, cy from the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_heat_get(cx, cy)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_heat_get")(cx, cy, world.time, GROUND_HEAT_HALF)
	catch
		return 0

/// Reads decayed heats (in thousandths of a unit) for many squares in 1 RPC (coords = list(cx, cy, ...)).
/datum/streamed_ground/proc/sidecar_heat_batch(list/coords)
	if (!sidecar_open || !outbreak_shim_has_batch || !length(coords))
		return null
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_heat_batch")(coords, world.time, GROUND_HEAT_HALF)
	catch
		return null

/// Sets heat (in thousandths of a unit) and timestamp for square cx, cy in the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_heat_set(cx, cy, amount, ts = world.time)
	if (!sidecar_open)
		return FALSE
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_heat_set")(cx, cy, round(amount * 1000), ts) ? TRUE : FALSE
	catch
		return FALSE

/// Batch-decays all 64-bit heat cells, zeroing those below min_milli, returning active hot cell count.
/datum/streamed_ground/proc/sidecar_heat_decay(min_milli = 1000)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_heat_decay")(world.time, GROUND_HEAT_HALF, min_milli)
	catch
		return 0

/// Queries the Sapphire 64-bit spatial scan for the warmest square within radius_sq squares of cx, cy.
/datum/streamed_ground/proc/sidecar_hottest(cx, cy, radius_sq)
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:sim_hottest")(cx, cy, radius_sq, world.time, GROUND_HEAT_HALF)
		return istext(raw) && length(raw) ? json_decode(raw) : null
	catch
		return null

/// Returns decoded sidecar statistics JSON, or null.
/datum/streamed_ground/proc/sidecar_stats()
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:world_stats")()
		return istext(raw) && length(raw) ? json_decode(raw) : null
	catch
		return null

/// Computes a batch of ground_hash(seed_v, a, b, salt_v) values via the 64-bit Sapphire ow_ground_hash_batch kernel in 1 RPC (ab_pairs = list(a1, b1, a2, b2, ...)).
/datum/streamed_ground/proc/sidecar_hash_batch(seed_v, salt_v, list/ab_pairs)
	if (!sidecar_open || !outbreak_shim_has_v5 || !length(ab_pairs))
		return null
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_hash_batch")(seed_v, salt_v, ab_pairs)
	catch
		return null

/// Populates 1,024-tile country codes and flora props lists in-place in C via byond:country_square. Returns TRUE on success.
/proc/outbreak_shim_country_square(seed_v, cx, cy, left_v, bottom_v, list/codes_out, list/props_out, list/palette)
	if (!outbreak_shim_has_v5)
		return FALSE
	var/dll = outbreak_shim_dll()
	if (!dll)
		return FALSE
	try
		return call_ext(dll, "byond:country_square")(seed_v, cx, cy, left_v, bottom_v, codes_out, props_out, palette) ? TRUE : FALSE
	catch
		return FALSE
