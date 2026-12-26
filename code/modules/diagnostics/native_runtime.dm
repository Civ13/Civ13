// Native runtime diagnostics bridge (tools/native_runtime/src/civ13_runtime.cpp).
// Lazy-probed: never adds an eagerly initialised global list and fails closed
// when the library is absent or the world is not running with -trusted.

var/global/native_runtime_dll_path = null
var/global/native_runtime_checked = FALSE
var/global/native_runtime_ok = FALSE

/// Returns the path to the native runtime library if found on disk, or null.
/proc/native_runtime_dll()
	if (native_runtime_dll_path)
		return native_runtime_dll_path
	var/list/candidates
	if (world.system_type == MS_WINDOWS)
		candidates = list(
			"civ13_runtime.dll",
			"./civ13_runtime.dll",
			"tools/native_runtime/bin/windows/civ13_runtime.dll",
		)
	else
		candidates = list(
			"./libciv13_runtime.so",
			"libciv13_runtime.so",
			"tools/native_runtime/bin/linux/libciv13_runtime.so",
		)
	for (var/path in candidates)
		if (fexists(path))
			native_runtime_dll_path = path
			return path
	return null

/// Returns TRUE if the native runtime DLL is present and responds to runtime_info.
/proc/native_runtime_available()
	if (native_runtime_checked)
		return native_runtime_ok
	native_runtime_checked = TRUE
	var/dll = native_runtime_dll()
	if (!dll)
		native_runtime_ok = FALSE
		return FALSE
	try
		var/raw = call_ext(dll, "byond:runtime_info")()
		if (!istext(raw) || !length(raw))
			native_runtime_ok = FALSE
			return FALSE
		var/list/info = json_decode(raw)
		if (islist(info) && info["abi"] == "civ13-native-runtime-v1")
			native_runtime_ok = TRUE
			return TRUE
	catch
		native_runtime_ok = FALSE
	return FALSE

/// Returns decoded metadata from the native runtime library, or null if unavailable.
/proc/native_runtime_info()
	if (!native_runtime_available())
		return null
	try
		var/raw = call_ext(native_runtime_dll(), "byond:runtime_info")()
		if (istext(raw) && length(raw))
			return json_decode(raw)
	catch
		return null
	return null

/// Resolves up to limit keys in processes.garbage.destroyed and audits their live refcounts via civ13_runtime.
/proc/native_gc_census(limit = 1000)
	if (!native_runtime_available() || !processes || !processes.garbage)
		return null
	var/max_scan = isnum(limit) ? round(limit) : 1000
	if (max_scan < 1)
		max_scan = 1
	else if (max_scan > 10000)
		max_scan = 10000

	var/list/queue = processes.garbage.destroyed
	if (!islist(queue))
		return null
	var/list/live_refs = list()
	var/unresolved = 0
	var/sampled = 0
	for (var/ref_id in queue)
		if (sampled >= max_scan)
			break
		sampled++
		var/datum/target = locate(ref_id)
		if (target)
			live_refs += target
		else
			unresolved++

	var/list/report
	try
		var/raw = call_ext(native_runtime_dll(), "byond:audit_refcounts")(live_refs, max_scan)
		live_refs.Cut()
		if (!istext(raw) || !length(raw))
			return null
		report = json_decode(raw)
	catch
		live_refs.Cut()
		return null
	if (!islist(report))
		return null
	report["unresolved"] = unresolved
	report["queue_total"] = queue.len
	report["queue_sampled"] = sampled
	return report

/// Bounded native BFS reference scan over roots for target, returning decoded JSON or null.
/proc/native_find_refs(datum/target, list/roots, max_depth = 6, max_slots = 2048)
	if (!target || !islist(roots) || !native_runtime_available())
		return null
	var/depth_cap = isnum(max_depth) ? max(1, min(round(max_depth), 16)) : 6
	var/slot_cap = isnum(max_slots) ? max(1, min(round(max_slots), 8192)) : 2048
	try
		var/raw = call_ext(native_runtime_dll(), "byond:scan_object_refs")(roots, target, depth_cap, slot_cap)
		if (istext(raw) && length(raw))
			return json_decode(raw)
	catch
		return null
	return null

/// Debug verb showing a native refcount census of queued GC targets.
/client/proc/native_gc_census_verb()
	set category = "Debug"
	set name = "Native GC Census"
	set desc = "Inspect live refcounts of queued GC targets using the native runtime library."
	if (!check_rights(R_DEBUG))
		return
	var/list/report = native_gc_census()
	if (!islist(report))
		to_chat(src, "Native GC census unavailable (civ13_runtime missing, world not -trusted, or garbage process not running).")
		return
	if (report["error"])
		to_chat(src, "Native GC census error: [html_encode(report["error"])]")
		return
	var/html = "<html><body><h2>Native GC Census</h2>"
	html += "<p>Queue total: [report["queue_total"]], sampled: [report["queue_sampled"]], unresolved: [report["unresolved"]], alive: [report["alive"]], invalid: [report["invalid"]], non_ref: [report["non_ref"]], refcounts: [report["min_refcount"]]..[report["max_refcount"]], truncated: [report["truncated"] ? "yes" : "no"].</p>"
	html += "<table border='1'><tr><th>Type</th><th>Alive Count</th><th>Max Refcount</th></tr>"
	var/list/rows = report["by_type"]
	if (islist(rows))
		for (var/list/row in rows)
			if (!islist(row))
				continue
			html += "<tr><td>[html_encode(row["type"])]</td><td>[row["count"]]</td><td>[row["max_refcount"]]</td></tr>"
	html += "</table></body></html>"
	show_browse(src, html, "window=native_gc_census;size=720x520")
