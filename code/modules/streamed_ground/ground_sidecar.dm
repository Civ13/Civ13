// Native 64-bit Sapphire sidecar bridge for streamed ground (tools/outbreak_world/).
// Lazy-probed: adds zero eagerly initialized global lists and fails closed to
// pure-DM JSON persistence when the library is absent or non-trusted.

var/global/outbreak_shim_dll_path = null
var/global/outbreak_world_helper_path = null
var/global/outbreak_shim_checked = FALSE
var/global/outbreak_shim_ok = FALSE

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
			return TRUE
	catch
		outbreak_shim_ok = FALSE
	return FALSE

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
	/// Optional path to a mounted Sapphire SPK tile pack archive (e.g. converted Knox County 78 x 63 cells).
	var/sidecar_spk = null
	/// world.time when 32-bit VA pressure was last sampled.
	var/va_checked_at = 0
	/// TRUE while 32-bit VA free headroom or contiguous low-2G space is below safety thresholds.
	var/va_tight = FALSE
	var/last_va_free_mb = 0
	var/last_va_below2g_mb = 0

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
				sidecar_spk = spk
				world.log << "Streamed ground sidecar: opened 64-bit Sapphire KKV ([info["live"]] live squares, spk=[info["spk"]], entries=[info["spk_entries"]])."
				return TRUE
			world.log << "Streamed ground sidecar: open refused ([raw]); continuing in pure-DM mode."
	catch (var/exception/E)
		world.log << "Streamed ground sidecar: open failed ([E.name]); continuing in pure-DM mode."
	sidecar_open = FALSE
	return FALSE

/// Closes the 64-bit sidecar cleanly.
/datum/streamed_ground/proc/close_sidecar()
	if (!sidecar_open || !outbreak_shim_available())
		sidecar_open = FALSE
		return
	try
		call_ext(outbreak_shim_dll(), "byond:close_world")()
	catch
		return
	sidecar_open = FALSE

/// Polls 32-bit VA pressure periodically and sets va_tight when headroom drops below safe bounds.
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
	last_va_free_mb = vp["free_mb"]
	last_va_below2g_mb = vp["largest_free_below_2g_mb"]
	va_tight = (last_va_free_mb > 0 && last_va_free_mb < GROUND_VA_LOW_MB) || (last_va_below2g_mb > 0 && last_va_below2g_mb < GROUND_VA_BELOW2G_MIN_MB)

/// Returns TRUE when loaded squares should evict aggressively due to count or 32-bit VA pressure.
/datum/streamed_ground/proc/memory_tight()
	return va_tight || squares.len > GROUND_PLENTY

/// Stores square cx, cy JSON record in the 64-bit Sapphire LZ4+CRC32C KKV WAL. Returns TRUE on success.
/datum/streamed_ground/proc/sidecar_write_square(cx, cy, text)
	if (!sidecar_open)
		return FALSE
	try
		var/res = call_ext(outbreak_shim_dll(), "byond:put_square")(cx, cy, text)
		return res == "OK"
	catch
		return FALSE

/// Reads square cx, cy JSON record from the 64-bit Sapphire KKV WAL, or null if absent.
/datum/streamed_ground/proc/sidecar_read_square(cx, cy)
	if (!sidecar_open)
		return null
	try
		var/raw = call_ext(outbreak_shim_dll(), "byond:get_square")(cx, cy)
		return istext(raw) && length(raw) ? raw : null
	catch
		return null

/// Flushes the 64-bit Sapphire WAL to durable storage. Returns TRUE on success.
/datum/streamed_ground/proc/sidecar_flush()
	if (!sidecar_open)
		return FALSE
	try
		return call_ext(outbreak_shim_dll(), "byond:flush_world")() == "OK"
	catch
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

/// Adds heat (in thousandths of a unit) to square cx, cy in the 64-bit sidecar grid.
/datum/streamed_ground/proc/sidecar_warm(cx, cy, amount)
	if (!sidecar_open)
		return 0
	try
		return call_ext(outbreak_shim_dll(), "byond:sim_warm")(cx, cy, round(amount * 1000), world.time, GROUND_HEAT_HALF)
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
