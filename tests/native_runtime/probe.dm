// Full-source probe for Milestone 2: portable byondapi 516 runtime diagnostics,
// profile_dump sendmaps controls, and before/after ref-scan benchmark.
/world
	hub = ""
	visibility = 0
	maxx = 16
	maxy = 16
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/datum/native_probe_item
	var/label = ""
	var/held = null
	var/self_ref = null

var/list/native_runtime_probe_log = list()

/proc/native_runtime_probe_check(ok, label)
	native_runtime_probe_log += label
	if (!ok)
		throw EXCEPTION(label)

// Pure-DM BFS matching inspect_queue_reference's list traversal without the 256-slot cap,
// used as the 2,000-slot apples-to-apples DM baseline against native_find_refs.
/proc/native_probe_dm_bfs(datum/target, root_val, max_slots = 4096)
	var/matches = 0
	var/slots = 0
	var/truncated = FALSE
	if (root_val == target)
		return list("matches" = 1, "slots" = 1, "truncated" = FALSE)
	if (!islist(root_val))
		return list("matches" = 0, "slots" = 1, "truncated" = FALSE)
	var/list/work = list(root_val)
	var/list/seen = list()
	var/cursor = 1
	while (cursor <= work.len)
		var/list/current = work[cursor++]
		if (current in seen)
			continue
		seen += list(current)
		for (var/key in current)
			if (slots >= max_slots)
				truncated = TRUE
				break
			slots++
			var/associated
			if (!isnum(key))
				associated = current[key]
			if (key == target)
				matches++
			if (associated == target)
				matches++
			if (islist(key))
				work += list(key)
			if (islist(associated))
				work += list(associated)
		if (slots >= max_slots)
			break
	return list("matches" = matches, "slots" = slots, "truncated" = truncated)

/proc/native_runtime_probe_build_tree(sublists, items_per_sublist, datum/target)
	var/list/root = list()
	for (var/i = 1 to sublists)
		var/list/sub = list()
		for (var/j = 1 to items_per_sublist)
			if (i == sublists && j == items_per_sublist)
				sub += target
			else
				sub += "slot_[i]_[j]"
		root += list(sub)
	return root

/proc/native_runtime_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	if (!processes.garbage)
		processes.garbage = new /process/garbage()

	// 1. Runtime availability & metadata
	native_runtime_probe_check(native_runtime_available(), "native_runtime_available")
	var/list/info = native_runtime_info()
	native_runtime_probe_check(islist(info) && info["abi"] == "civ13-native-runtime-v1", "runtime_info_abi")
	native_runtime_probe_check(info["byond_major"] == 516 && (info["byond_build"] in list(1693, 1694)), "runtime_info_version")

	// 2. GC census (key "\ref[...]" resolution + audit_refcounts)
	var/datum/native_probe_item/p1 = new
	var/datum/native_probe_item/p2 = new
	var/datum/native_probe_item/p3 = new
	var/datum/native_probe_item/p_dead = new
	processes.garbage.AddTrash(p1)
	processes.garbage.AddTrash(p2)
	processes.garbage.AddTrash(p3)
	processes.garbage.AddTrash(p_dead)
	del(p_dead)

	var/list/census = native_gc_census(100)
	native_runtime_probe_check(islist(census) && !census["error"], "gc_census_ok")
	native_runtime_probe_check(census["alive"] == 3 && census["unresolved"] == 1 && census["queue_total"] == 4, "gc_census_counts")
	native_runtime_probe_check(census["min_refcount"] >= 1 && census["max_refcount"] >= census["min_refcount"], "gc_census_refcounts")

	var/list/mixed = list(p1, p2, p3, "scalar_text", 42, list(1, 2), null)
	var/list/direct_audit = json_decode(call_ext(native_runtime_dll(), "byond:audit_refcounts")(mixed, 100))
	native_runtime_probe_check(direct_audit["scanned"] == 7 && direct_audit["alive"] == 3 && direct_audit["non_ref"] == 4 && direct_audit["invalid"] == 0, "audit_refcounts_mixed")

	// 3. scan_object_refs (nested assoc list + datum var + self-referential cycle)
	var/datum/native_probe_item/leak_target = new
	var/datum/native_probe_item/holder = new
	holder.held = leak_target
	var/list/leaf = list("leak" = leak_target)
	var/list/branch = list("inner" = leaf)
	branch["self"] = branch
	var/datum/native_probe_item/cyclic = new
	cyclic.self_ref = cyclic
	cyclic.held = branch
	var/list/roots = list("holder" = holder, "cyclic" = cyclic)

	var/list/scan = native_find_refs(leak_target, roots, 6, 512)
	native_runtime_probe_check(islist(scan) && scan["found"] == 2 && scan["truncated"] == FALSE && scan["slots"] > 0, "scan_object_refs_found")
	var/list/paths = scan["paths"]
	native_runtime_probe_check(("root\[holder].held" in paths) && ("root\[cyclic].held\[inner]\[leak]" in paths), "scan_object_refs_paths")

	var/list/scan_trunc = native_find_refs(leak_target, roots, 6, 2)
	native_runtime_probe_check(islist(scan_trunc) && scan_trunc["truncated"] == TRUE && scan_trunc["slots"] == 2, "scan_object_refs_truncated")

	// 4. profile_dump sendmaps isolation & controls
	world.Profile(PROFILE_START)
	sleep(1)
	var/p_off = profile_dump_write(FALSE)
	native_runtime_probe_check(istext(p_off) && fexists(p_off), "profile_dump_proc_only")
	var/list/files_before = flist("data/profile/")
	var/has_sendmaps_before = FALSE
	for (var/fname in files_before)
		if (findtext(fname, "-sendmaps.json"))
			has_sendmaps_before = TRUE
	native_runtime_probe_check(!has_sendmaps_before, "profile_dump_sendmaps_not_started_by_default")

	world.Profile(PROFILE_START, "sendmaps")
	sendmaps_profile_running = TRUE
	sleep(1)
	var/p_on = profile_dump_write()
	native_runtime_probe_check(istext(p_on) && fexists(p_on), "profile_dump_with_sendmaps")
	world.Profile(PROFILE_STOP, "sendmaps")
	sendmaps_profile_running = FALSE
	world.Profile(PROFILE_STOP)

	// 4b. Ref-0 datum check ([0x21000000]) + newly created datum
	var/datum/ref0 = locate("\[0x21000000]")
	var/ref0_found_in_world = !isnull(ref0)
	if (ref0)
		var/list/ref0_audit = json_decode(call_ext(native_runtime_dll(), "byond:audit_refcounts")(list(ref0), 10))
		native_runtime_probe_check(ref0_audit["alive"] == 1 && ref0_audit["non_ref"] == 0, "ref0_audit_alive")
		var/list/ref0_scan = native_find_refs(ref0, list("box" = list("item" = ref0)), 4, 64)
		native_runtime_probe_check(islist(ref0_scan) && ref0_scan["found"] == 1, "ref0_scan_found")

	// 5. Refcount invariance across 5 calls + sleep(2) (no persistent refcount leaks)
	var/datum/native_probe_item/rc_target = new
	var/datum/native_probe_item/rc_holder = new
	var/list/rc_leaf = list("k" = rc_target)
	var/list/rc_sub = list(rc_leaf)
	rc_holder.held = rc_sub
	var/list/rc_roots = list("holder" = rc_holder)
	var/list/rc_audit_list = list(rc_holder, rc_target)

	native_find_refs(rc_target, rc_roots, 6, 512)
	call_ext(native_runtime_dll(), "byond:audit_refcounts")(rc_audit_list, 100)
	sleep(2)
	var/base_holder_rc = refcount(rc_holder)
	var/base_target_rc = refcount(rc_target)
	var/base_leaf_rc = refcount(rc_leaf)
	var/base_sub_rc = refcount(rc_sub)

	for (var/iter = 1 to 5)
		native_find_refs(rc_target, rc_roots, 6, 512)
		call_ext(native_runtime_dll(), "byond:audit_refcounts")(rc_audit_list, 100)
	sleep(2)

	var/after_holder_rc = refcount(rc_holder)
	var/after_target_rc = refcount(rc_target)
	var/after_leaf_rc = refcount(rc_leaf)
	var/after_sub_rc = refcount(rc_sub)
	native_runtime_probe_check(after_holder_rc == base_holder_rc && after_target_rc == base_target_rc && after_leaf_rc == base_leaf_rc && after_sub_rc == base_sub_rc, "refcount_invariant_after_5_calls")

	// 6. Before/After Benchmark (256-slot and 2,000-slot trees)
	var/datum/native_probe_item/target_256 = new
	var/datum/native_probe_item/holder_256 = new
	holder_256.held = native_runtime_probe_build_tree(14, 16, target_256)
	processes.garbage.AddTrash(target_256)
	var/ref_256 = "\ref[target_256]"
	var/h256_ref = "\ref[holder_256]"

	var/list/dm256_check = processes.garbage.inspect_queue_reference(ref_256, h256_ref, "held")
	var/list/nat256_check = native_find_refs(target_256, list(holder_256), 6, 512)
	native_runtime_probe_check(dm256_check["matches"] == 1 && dm256_check["truncated"] == FALSE, "bench_256_dm_parity")
	native_runtime_probe_check(nat256_check["found"] == 1 && nat256_check["truncated"] == FALSE, "bench_256_native_parity")

	var/datum/native_probe_item/target_2000 = new
	var/datum/native_probe_item/holder_2000 = new
	holder_2000.held = native_runtime_probe_build_tree(20, 100, target_2000)
	processes.garbage.AddTrash(target_2000)
	var/ref_2000 = "\ref[target_2000]"
	var/h2000_ref = "\ref[holder_2000]"

	var/list/dm2000_capped = processes.garbage.inspect_queue_reference(ref_2000, h2000_ref, "held")
	var/list/dm2000_full = native_probe_dm_bfs(target_2000, holder_2000.held, 4096)
	var/list/nat2000_check = native_find_refs(target_2000, list(holder_2000), 6, 4096)
	native_runtime_probe_check(dm2000_capped["truncated"] == TRUE && dm2000_capped["matches"] == 0, "bench_2000_triage_capped")
	native_runtime_probe_check(dm2000_full["matches"] == 1 && dm2000_full["truncated"] == FALSE, "bench_2000_dm_full_parity")
	native_runtime_probe_check(nat2000_check["found"] == 1 && nat2000_check["truncated"] == FALSE, "bench_2000_native_parity")

	var/iters_256 = 1000
	var/iters_2000 = 250
	var/list/roots_256 = list(holder_256)
	var/list/roots_2000 = list(holder_2000)

	sleep(1)
	var/t0_tod = world.timeofday
	var/t0_tu = world.tick_usage
	for (var/k = 1 to iters_256)
		processes.garbage.inspect_queue_reference(ref_256, h256_ref, "held")
	var/dm256_tu_ms = (world.tick_usage - t0_tu) * world.tick_lag
	var/dm256_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/k = 1 to iters_256)
		native_find_refs(target_256, roots_256, 6, 512)
	var/nat256_tu_ms = (world.tick_usage - t0_tu) * world.tick_lag
	var/nat256_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/k = 1 to iters_2000)
		native_probe_dm_bfs(target_2000, holder_2000.held, 4096)
	var/dm2000_tu_ms = (world.tick_usage - t0_tu) * world.tick_lag
	var/dm2000_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	sleep(1)
	t0_tod = world.timeofday
	t0_tu = world.tick_usage
	for (var/k = 1 to iters_2000)
		native_find_refs(target_2000, roots_2000, 6, 4096)
	var/nat2000_tu_ms = (world.tick_usage - t0_tu) * world.tick_lag
	var/nat2000_tod_ms = ((world.timeofday - t0_tod + 864000) % 864000) * 100

	var/list/bench = list(
		"tree_256" = list(
			"iterations" = iters_256,
			"slots" = nat256_check["slots"],
			"dm_tick_ms" = dm256_tu_ms,
			"dm_tod_ms" = dm256_tod_ms,
			"native_tick_ms" = nat256_tu_ms,
			"native_tod_ms" = nat256_tod_ms,
		),
		"tree_2000" = list(
			"iterations" = iters_2000,
			"slots" = nat2000_check["slots"],
			"dm_tick_ms" = dm2000_tu_ms,
			"dm_tod_ms" = dm2000_tod_ms,
			"native_tick_ms" = nat2000_tu_ms,
			"native_tod_ms" = nat2000_tod_ms,
		),
	)
	return list(
		"info" = info,
		"census" = census,
		"scan" = scan,
		"ref0_checked" = ref0_found_in_world,
		"refcount_invariance" = list(
			"before" = list("holder" = base_holder_rc, "target" = base_target_rc, "leaf" = base_leaf_rc, "sub" = base_sub_rc),
			"after" = list("holder" = after_holder_rc, "target" = after_target_rc, "leaf" = after_leaf_rc, "sub" = after_sub_rc),
		),
		"benchmark" = bench,
	)

/world/New()
	OpenPort("none")
	var/error = null
	var/list/details = null
	try
		details = native_runtime_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = native_runtime_probe_log.len, "log" = native_runtime_probe_log, "error" = error, "details" = details)), "receipt.json")
	del(world)
