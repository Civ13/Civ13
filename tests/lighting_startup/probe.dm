#define LIGHTING_COMPOSITION_V2 0
#define LIGHTING_MASK_PLANE 4
/turf/proc/sync_fullbright_coverage()
	return
/proc/sync_fullbright_coverage_world()
	return
// Isolated native geometry; production corner/overlay constructors are extracted.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 32
	maxz = 4
	turf = /turf/test
	area = /area/test
	tick_lag = 1
// Never TRUE here: only streamed ground (code/modules/streamed_ground) places tiles this way.
var/ground_placing = FALSE
var/probe_startup = FALSE
var/probe_overlays_ready = FALSE
var/probe_early = 0
var/probe_pauses = 0
var/probe_premature = 0
var/probe_errors = 0
var/probe_identity = 0
var/probe_activity_calls = 0
var/probe_new_callbacks = 0
var/probe_build_waiters = 0
var/probe_replacement_started = FALSE
var/probe_concurrent_scenario = FALSE
var/probe_inject_error = FALSE
var/probe_failure_waiter_done = FALSE
var/probe_clear_waiter_done = FALSE
var/probe_activity_waiter_done = FALSE
var/probe_activity_waiters = 0
var/probe_owner_activations = 0
var/probe_owner_duplicates = 0
var/probe_repeat_idempotent = TRUE
var/list/probe_activated_corners = list()
var/probe_failure_release = TRUE
var/probe_prestartup_contract = TRUE
var/list/probe_overlay_order = list()
var/list/probe_bulk_overlay_order = list()
var/list/probe_compatibility_overlay_order = list()
var/list/probe_expected_compatibility_order = list()
var/list/probe_snapshots = list()
var/time_of_day
var/datum/test_map/map = new
var/datum/test_ticker/ticker = new
var/list/lighting_overlay_list = list()
/datum/test_map
	var/list/zlevels_without_lighting = list(3,4)
/datum/test_ticker
	var/current_state = 0
/area
	var/dynamic_lighting = TRUE
	var/is_void_area = FALSE
/area/test
/turf
	var/has_opaque_atom = FALSE
	var/tmp/lighting_never = FALSE
	// The retained baseline keeps a sized corners list; the candidate keeps
	// four corner vars behind get_corner()/set_corner(). The probe reads
	// both through probe_corner()/probe_set_corner().
	var/list/corners = list(null,null,null,null)
	var/datum/lighting_corner/corner_ne
	var/datum/lighting_corner/corner_se
	var/datum/lighting_corner/corner_sw
	var/datum/lighting_corner/corner_nw
	var/atom/movable/lighting_overlay/lighting_overlay
/turf/proc/get_corner(i)
	switch(i)
		if (1)
			return corner_ne
		if (2)
			return corner_se
		if (3)
			return corner_sw
		if (4)
			return corner_nw
	return null
/turf/proc/set_corner(i, datum/lighting_corner/C)
	switch(i)
		if (1)
			corner_ne = C
		if (2)
			corner_se = C
		if (3)
			corner_sw = C
		if (4)
			corner_nw = C
/turf/proc/has_all_corners()
	return corner_ne && corner_se && corner_sw && corner_nw
/proc/probe_corner(turf/T, i)
#ifdef PROBE_CANDIDATE
	return T.get_corner(i)
#else
	return T.corners[i]
#endif
/proc/probe_set_corner(turf/T, i, datum/lighting_corner/C)
#ifdef PROBE_CANDIDATE
	T.set_corner(i, C)
#else
	T.corners[i] = C
#endif
/turf/test
/turf/test/replacement
/turf/wall
	var/list/damage_overlays = list()
/turf/wall/rockwall
/turf/wall/indestructable
/atom/movable/lighting_overlay
	var/needs_update = FALSE
	var/probe_render_calls = 0
	var/tmp/registry_index = 0 // production declares it on the type; New() fills it
/atom/movable/lighting_overlay/proc/update_overlay()
	probe_render_calls++
	return
/datum/light_source/proc/recalc_corner(datum/lighting_corner/C)
	return
/proc/probe_pool(path, turf/T, defer = FALSE)
	var/result = new path(T,defer)
	if (probe_concurrent_scenario && probe_startup && !probe_replacement_started)
		probe_replacement_started = TRUE
		spawn()
			// Revisit a position already passed by the overlay sweep. Native turf
			// refs retarget; preserve corners exactly as ChangeTurf does.
			var/turf/old = locate(1,1,1)
			var/list/saved_corners = list(probe_corner(old,1), probe_corner(old,2), probe_corner(old,3), probe_corner(old,4))
			if (old.lighting_overlay)
				del(old.lighting_overlay)
			var/turf/replacement = new /turf/test/replacement(old)
			for (var/i = 1 to 4)
				probe_set_corner(replacement, i, saved_corners[i])
		spawn()
			var/turf/activity_turf = locate(2,2,1)
			var/datum/lighting_corner/C = probe_corner(activity_turf, 1)
			if (lighting_startup_in_progress)
				probe_activity_waiters++
			C.update_active()
			probe_activity_waiter_done = TRUE
	return result
/proc/probe_reverse(list/L)
	for (var/i = 1, i <= L.len / 2, i++)
		L.Swap(i, L.len - i + 1)
	return L
/proc/get_area(atom/A)
	return A.loc
/proc/qdel(atom/A)
	del(A)
/proc/qdel_list(list/L)
	L.Cut()
/proc/pick_TOD()
	return "Midday"
/proc/coord(turf/T)
	return "[T.x],[T.y],[T.z]"
/proc/environment_sweep_pause(work)
	if (probe_inject_error)
		probe_inject_error = FALSE
		spawn()
			var/turf/build_turf = locate(1,1,1)
			build_turf.lighting_build_overlay()
			probe_failure_waiter_done = TRUE
		spawn()
			var/turf/clear_turf = locate(2,2,1)
			clear_turf.lighting_clear_overlay()
			probe_clear_waiter_done = TRUE
		sleep(1)
		throw new /exception("deliberate startup interruption")
	if (work >= 64 || world.tick_usage >= 20)
		probe_pauses++
		if (probe_startup && (lighting_corners_initialised || created_lighting_corners_and_overlays))
			probe_premature++
		sleep(world.tick_lag)
		return TRUE
	return FALSE
/proc/probe_snapshot(label)
	var/list/rows = list()
	for (var/turf/T in world)
		var/area/test/A = get_area(T)
		if (!map.zlevels_without_lighting.Find(T.z) && A.dynamic_lighting && !istype(T,/turf/wall/rockwall) && !istype(T,/turf/wall/indestructable))
			var/overlay_count = 0
			for (var/atom/movable/lighting_overlay/O in T)
				overlay_count++
			// The standalone-only level has corners but intentionally no overlays.
			if (T.z != 4 && (overlay_count != 1 || !T.lighting_overlay))
				probe_identity++
			for (var/j = 1 to 4)
				if (!probe_corner(T, j))
					probe_identity++
		var/list/slots = list()
		for (var/i = 1 to 4)
			var/datum/lighting_corner/C = probe_corner(T, i)
			if (!C)
				slots += "none"
				continue
			var/list/masters = list()
			var/expected_active = FALSE
			for (var/mi = 1, mi <= 4, mi++)
				var/turf/M = C.master_turf(mi)
				if (!M)
					continue
				masters += "[coord(M)]:[C.master_direction(M)]"
				var/opposite = LIGHTING_CORNER_DIAGONAL.Find(turn(C.master_direction(M),180))
				if (probe_corner(M, opposite) != C)
					probe_identity++
				if (M.lighting_overlay)
					expected_active = TRUE
			if (C.active != expected_active)
				probe_identity++
			// Masters are reported in text order so the retained baseline's
			// insertion-ordered list and the position-derived walk compare equal.
			var/list/sorted_masters = list()
			for (var/m in masters)
				var/pos = 1
				while (pos <= sorted_masters.len && sorttext(sorted_masters[pos], m) != -1)
					pos++
				if (pos > sorted_masters.len)
					sorted_masters += m
				else
					sorted_masters.Insert(pos, m)
			slots += "[C.x],[C.y]:[C.active]:[jointext(sorted_masters,";")]"
		var/queued = !!lighting_overlay_list.Find(T.lighting_overlay)
		var/render_calls = T.lighting_overlay ? T.lighting_overlay.probe_render_calls : 0
		if (probe_expected_compatibility_order.Find(coord(T)) && (!queued || render_calls != 1))
			probe_identity++
		rows += "[coord(T)]:[T.type]:[!!T.lighting_overlay]:[queued]:[render_calls]:[jointext(slots,"|")]"
	probe_snapshots[label] = rows
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Error(exception/E)
	probe_errors++
	world.log << "runtime error: [E]"
	return
/world/New()
	OpenPort("none")
	spawn()
		if (world.port || OpenPort(0) || world.port)
			world.log << "PORT_OPEN"
			del(world)
			return
		new /turf/wall/rockwall(locate(8,8,1))
		new /turf/wall/indestructable(locate(12,12,1))
		var/area/test/void_area = new
		void_area.is_void_area = TRUE
		void_area.contents += locate(12,12,1)
		var/area/test/dark_area = new
		dark_area.dynamic_lighting = FALSE
		dark_area.contents += locate(20,20,1)
		var/area/test/standalone_area = new
		standalone_area.dynamic_lighting = FALSE
		for (var/turf/T in block(locate(1,1,4),locate(world.maxx,world.maxy,4)))
			standalone_area.contents += T
		// Expected default-constructor sites, recorded in native world traversal order.
		for (var/turf/compatibility_turf in world)
			var/area/compatibility_area = get_area(compatibility_turf)
			if (compatibility_area.dynamic_lighting && (map.zlevels_without_lighting.Find(compatibility_turf.z) || (compatibility_area.is_void_area && istype(compatibility_turf,/turf/wall/indestructable))))
				probe_expected_compatibility_order += coord(compatibility_turf)
		probe_startup = TRUE
		create_lighting()
		probe_startup = FALSE
		sleep(2)
		sleep(8)
		#ifdef PROBE_CANDIDATE
		// A visibility update attributes a shared corner to the first existing master.
		var/datum/lighting_corner/interior_corner = probe_corner(locate(3,3,1), 1)
		var/datum/lighting_corner/west_edge_corner = probe_corner(locate(1,4,1), 3)
		var/datum/lighting_corner/south_edge_corner = probe_corner(locate(5,1,1), 3)
		var/datum/lighting_corner/southwest_corner = probe_corner(locate(1,1,1), 3)
		if (!interior_corner || interior_corner.first_master() != locate(3,3,1))
			probe_identity++
		if (!west_edge_corner || west_edge_corner.first_master() != locate(1,3,1))
			probe_identity++
		if (!south_edge_corner || south_edge_corner.first_master() != locate(4,1,1))
			probe_identity++
		if (!southwest_corner || southwest_corner.first_master() != locate(1,1,1))
			probe_identity++
		#endif
		probe_snapshot("initial")
		probe_overlays_ready = FALSE
		probe_startup = TRUE
		create_lighting()
		probe_startup = FALSE
		sleep(2)
		probe_snapshot("repeat")
		// Ordinary constructors still defer activity instead of running inline.
		var/datum/lighting_corner/runtime_corner = new(locate(1,1,1), SOUTHWEST)
		if (runtime_corner.active)
			probe_identity++
		sleep(2)
		if (!runtime_corner.active)
			probe_identity++
		probe_snapshot("runtime")
		// Existing standalone entry points retain default constructor scheduling.
		map.zlevels_without_lighting = list(3)
		standalone_area.dynamic_lighting = TRUE
		var/activity_before = probe_activity_calls
		create_lighting_corners_zlevel(4)
		create_all_lighting_corners()
		sleep(2)
		if (probe_activity_calls <= activity_before)
			probe_identity++
		probe_snapshot("standalone")
		// Freeze equal-workload observations before the candidate-only race case.
		var/list/parity_snapshots = probe_snapshots.Copy()
		var/list/parity_overlay_order = probe_overlay_order.Copy()
		var/list/parity_bulk_order = probe_bulk_overlay_order.Copy()
		var/list/parity_compatibility_order = probe_compatibility_overlay_order.Copy()
		var/list/concurrent_snapshot = list()
		var/list/concurrent_overlay_order = list()
		#ifdef PROBE_CANDIDATE
		#ifndef PROBE_ORDER_CONTROL
		// Force a new overlay at an already visited position during a bounded pass.
		var/concurrent_order_start = probe_overlay_order.len + 1
		var/turf/concurrent_turf = locate(1,1,1)
		del(concurrent_turf.lighting_overlay)
		probe_concurrent_scenario = TRUE
		probe_overlays_ready = FALSE
		probe_startup = TRUE
		create_lighting()
		probe_startup = FALSE
		sleep(8)
		probe_concurrent_scenario = FALSE
		probe_snapshot("concurrent")
		concurrent_snapshot = probe_snapshots["concurrent"]
		concurrent_overlay_order = probe_overlay_order.Copy(concurrent_order_start)
		if (!probe_replacement_started || !istype(locate(1,1,1), /turf/test/replacement))
			probe_identity++
		// A settled repeat must preserve active shared corners and overlay owners.
		var/repeat_owner_count = probe_owner_activations
		var/repeat_overlay_count = probe_overlay_order.len
		probe_overlays_ready = FALSE
		probe_startup = TRUE
		create_lighting()
		probe_startup = FALSE
		sleep(2)
		probe_snapshot("idempotent")
		probe_repeat_idempotent = probe_owner_activations == repeat_owner_count && probe_overlay_order.len == repeat_overlay_count && json_encode(probe_snapshots["idempotent"]) == json_encode(concurrent_snapshot)
		var/turf/failure_turf = locate(2,2,1)
		var/datum/lighting_corner/failure_corner = probe_corner(failure_turf, 1)
		failure_corner.active = FALSE
		probe_inject_error = TRUE
		var/caught = FALSE
		try
			create_lighting()
		catch (var/exception/E)
			// Only the injected pause failure proves the cleanup path was exercised.
			caught = E.name == "deliberate startup interruption"
		sleep(2)
		probe_failure_release = caught && !failure_corner.active && probe_failure_waiter_done && probe_clear_waiter_done && !lighting_startup_in_progress && !lighting_corners_initialised && !created_lighting_corners_and_overlays
		// Both direct APIs still work when startup has never begun (or is idle).
		var/turf/prestartup_turf = locate(40,32,4)
		var/datum/lighting_corner/prestartup_corner = new(prestartup_turf,NORTHEAST)
		probe_set_corner(prestartup_turf, 1, prestartup_corner)
		prestartup_turf.lighting_build_overlay()
		sleep(2)
		probe_prestartup_contract = !!prestartup_turf.lighting_overlay && prestartup_corner.active
		#endif
		#endif
		text2file(json_encode(list("snapshots"=parity_snapshots,"overlay_order"=parity_overlay_order,"bulk_overlay_order"=parity_bulk_order,"compatibility_overlay_order"=parity_compatibility_order,"expected_compatibility_order"=probe_expected_compatibility_order,"order_scope"="strict bulk parity; candidate compatibility native world traversal; candidate race isolated","concurrent_snapshot"=concurrent_snapshot,"concurrent_overlay_order"=concurrent_overlay_order,"replacement_started"=probe_replacement_started,"early_activations"=probe_early,"identity_failures"=probe_identity,"pauses"=probe_pauses,"premature_flags"=probe_premature,"new_callbacks"=probe_new_callbacks,"build_waiters"=probe_build_waiters,"prestartup_contract"=probe_prestartup_contract,"activity_waiter_done"=probe_activity_waiter_done,"activity_waiters"=probe_activity_waiters,"owner_activations"=probe_owner_activations,"owner_duplicates"=probe_owner_duplicates,"repeat_idempotent"=probe_repeat_idempotent,"failure_release"=probe_failure_release,"port_closed"=!world.port,"runtime_errors"=probe_errors,"native_loop_checks"=world.loop_checks)),"result.json")
		del(world)
		return
