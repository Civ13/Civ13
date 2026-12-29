// Saves all of the turfs and objects within turfs to their own directories withn
// the specifeid savefile name. If objects or turfs have variables to keep track
// of, it will check to see if those variables have been modified and record the
// new values of any modified variables along with the object. It uses an object
// reference, which records each object type as a position in a list so that it
// can be references using a number instead of a fully written out type class.
// You can also specify a name and password for the map, along with any extra
// variables (in params format) that you want saved along with the map file.
// Experimental duty-cycle policy, not an equivalent-budget optimization.
// Native copies, hooks and writes remain nonpreemptible.
// Export frames deep before a field reference is deferred (BuildVarDirectory).
// One frame costs about five Dream Daemon calls; the stack ends near 400.
#define PERSISTENCE_EXPORT_DEFER_DEPTH 24

// Set by bounded exporters whose capture must finish within one tick.
/map_storage/var/tmp/export_atomic = FALSE

// Atomic exporters may omit renderer output their restore rebuilds.
/map_storage/proc/export_omits_field(datum/A, field)
	return FALSE

// TRUE while every connected player is held on the level being saved
// (restart_transaction.dm).
/map_storage/var/tmp/saving_everyone_held = FALSE

/map_storage/proc/save_work_check()
	var/datum/persistence_world_operation/operation = persistence_active_operation
	// Progress for the stall watchdog (save_watchdog.dm).
	if(operation) operation.progress_at = world.time
	if(moving_save_chunk)
		moving_save_chunk.check()
		return
	// The watchdog gave up on a save that stopped advancing: fail it here so
	// the ordinary failure path cleans up and a later save can run.
	if(operation && operation.abort_reason)
		throw EXCEPTION("World save stopped by the stall watchdog: [operation.abort_reason]")
	saving_work++
	// Shutdown save: the server stops right after it and players were warned,
	// so yield only to queued work instead of giving up whole ticks (about
	// 20-40% faster on Gaia's busiest level).
	// An unattended save (no client connected when its level started) has
	// nobody to keep responsive either, so it yields the same way.
	var/shutdown = operation && (operation.shutdown_save || saving_unattended)
	// With everybody held still on the level being saved, the last part of a tick
	// is of no use to anyone, and leaving it idle only makes the hold longer.
	var/limit = saving_everyone_held ? 95 : 80
	if(saving_work >= 8192 || (!shutdown && (world.tick_usage - saving_slice_start >= 20 || world.tick_usage >= limit)))
		saving_work = 0
		if(!shutdown && world.tick_usage >= limit)
			sleep(world.tick_lag)
		else
			sleep(0)
		saving_slice_start = world.tick_usage

// Called while the save waits for the disk. It counts as no progress, so the
// watchdog can still stop a save whose disk never answers.
/map_storage/proc/save_disk_wait()
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(operation && operation.abort_reason)
		throw EXCEPTION("World save stopped by the stall watchdog: [operation.abort_reason]")

// Copies one saved file. The copy runs on a thread when the stream save library
// is there (code/_helpers/async_files.dm; fixtures compile without it), so a
// level of 90 MB on a busy disk does not stop the world: Gaia never came back
// from this copy on 2026-12-21.
/map_storage/proc/copy_save_file(source, target)
	var/background = text2path("/proc/async_file_copy")
	if(background)
		var/copied = call(background)(source, target, src, "save_disk_wait")
		if(!isnull(copied)) return copied
	return fcopy(source, target)

// TRUE when no client is connected: the world has no one to keep responsive.
/proc/persistence_save_unattended()
	for(var/client/C)
		return FALSE
	return TRUE

/map_storage/proc/Save_World()
	return run_world_operation("save")

/map_storage/proc/save_world_contents(datum/persistence_world_operation/operation)
	if(!operation || !operation.enter_contents(src, "save")) return FALSE
	var/datum/save_debug_recovery/debug_policy = operation.debug_recovery
	var/candidate_validated = FALSE
	var/list/handover_roofs
	// A handover's candidate record also carries each full level's turf types.
	var/list/handover_turfs = handover_candidate ? list() : null
	// Debug recovery starts only after a failed capture has removed the current
	// marker. Never let its retry path replace an existing completed backup.
	if(debug_policy && (fexists("map_saves/save_complete.txt") || !debug_backup_identity_valid() || !operation.current(src, "save"))) throw EXCEPTION("Debug recovery requires an unchanged failed capture and retained backup")
	if(debug_policy && fexists("map_saves/save_complete.txt")) throw EXCEPTION("Debug recovery refuses a newly completed generation")
	operation.diagnostic_phase = "capture"
	var/save_started = world.timeofday
	var/save_phase_started = save_started
	if(building_allocating_z || dimension_recovery_required)
		throw EXCEPTION("Cannot save an incomplete building level; finish allocation or restart recovery")
	// Heteromorph forms put their human bodies back so only humans are saved.
	heteromorph_return_all("The world holds still, and your human shape returns.") // heteromorph_form.dm
	// Flush buffered divine reserve feeds before world save completes.
	divine_reserve_flush() // divine_favour.dm
	// A seat whose character is gone would refuse the whole save (durable_faction_seats.dm).
	if(map.uses_durable_metadata()) map.release_unsaved_faction_seats()
	prepare_player_ownership()
	var/generation_nonce = md5("[world.realtime]-[world.time]-[rand(1, 1000000000)]")
	var/generation = "round-v2:[generation_nonce]"
	if(map.uses_durable_metadata()) begin_zone_export(generation)
	var/list/world_state = capture_durable_world()
	if(debug_policy && (!world_state || !zone_export_state)) throw EXCEPTION("Debug lossy save requires durable candidate validation")
	var/prefix = world_state ? "round-v2" : "round-v1"
	generation = "[prefix]:[generation_nonce]"
	operation.diagnostic_save_id = "save-[generation_nonce]"
	operation.diagnostic_generation = generation
	if(zone_export_state && !world_state) throw EXCEPTION("Admitted zone capture lost its metadata profile")
	var/list/round_state = capture_round_state(generation)
	// Before any cell is read, so the map can hold still what the two share.
	var/list/map_record = map_record_capture()
	if(map_record) round_state["map_record"] = map_record
	if(world_state)
		round_state["version"] = 2
		round_state["world_state"] = world_state
	clear_bookkeeping()
	prepare_moving_save_roster()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	prepare_human_save_roster(operation)
#endif
	saving_candidate_structure = null
	// ***** MAP SECTION *****
	// Segmented levels bound the resident savefile tree; see the low-memory
	// section of loading.dm. Builds before it reject format 4, so the last
	// full-file generation is kept in map_rollback/ before the first one.
	var/low_memory = plan_low_memory("save")
	// Stream-backed levels (format 5) keep entries and lists in a helper-written
	// stream; without the shim and helper the save stays on /savefile levels.
	var/stream_writer = stream_level_writer_type()
	if(stream_writer) low_memory = TRUE
	if(low_memory) preserve_full_file_rollback()
	var/backup_dir = "map_backups/"
	// Back up the whole previous completed generation before overwriting any
	// level. A per-level rolling backup mixed old and new levels after failures.
	if(debug_policy && fexists("map_saves/save_complete.txt")) throw EXCEPTION("Debug recovery refuses to replace a completed backup")
	if(fexists("map_saves/save_complete.txt"))
		if(fexists("map_backups/save_complete.txt"))
			if(!fdel("map_backups/save_complete.txt"))
				throw EXCEPTION("Could not invalidate backup marker; existing save retained")
		// Segments of the replaced backup are not named by the copied indexes.
		for(var/backup_z = 1, backup_z <= world.maxz, backup_z++)
			delete_level_segment_files(backup_dir, backup_z)
		for(var/name in flist("map_saves/"))
			save_work_check()
			if(name == "map.txt" || name == "round.json" || copytext(name, max(1, length(name)-3)) == ".sav")
				if(!copy_save_file("map_saves/[name]", "[backup_dir][name]"))
					throw EXCEPTION("Could not back up [name]; existing save retained")
		if(!fcopy("map_saves/save_complete.txt", "[backup_dir]save_complete.txt"))
			throw EXCEPTION("Could not mark completed backup; existing save retained")
	// Remove the completion marker first: if this save dies partway through, the
	// marker's absence tells the startup autoload not to trust map_saves/.
	if (fexists("map_saves/save_complete.txt"))
		if(!fdel("map_saves/save_complete.txt"))
			throw EXCEPTION("Could not invalidate completion marker; existing save retained")
	clear_validation_record()
	var/F0 = "map_saves/map.txt"
	if (fexists(F0))
		if(!fdel(F0))
			throw EXCEPTION("Could not replace save metadata")
	var/list/metadata = list(map.ID, "[map.age]", "[map.ordinal_age]", "[map.default_research]", "[map.autoresearch]", "[map.autoresearch_mult]", "[map.chad_mode]", "[map.chad_mode_plus]", "[map.gamemode]", time2text(world.realtime,"YYYY-MM-DD-(hh-mm-ss)"))
	// Preserve the legacy fields and timestamp; append ordinary round-mode flags.
	metadata += list("[map.persistence]", "[map.research_active]", "[map.resourceresearch]", "[map.perschadplus]")
	if(!text2file(jointext(metadata, "\n"), F0))
		throw EXCEPTION("Could not write world-save metadata")
	round_state["metadata"] = md5(file2text(F0))
	log_startup_progress("	Saved metadata.")
	save_phase_started = persistence_save_phase_log("metadata and backup", save_phase_started)
	for(var/A = 1, A <= world.maxz, A++)
		if(operation.abandoned) throw EXCEPTION("World save was abandoned by the stall watchdog")
		saving_z = A
		saving_skipped_wildlife = list()
		saving_unattended = persistence_save_unattended()
		// Freeze this level's players only while it is captured (restart_transaction.dm).
		persistence_freeze_level(A)
		saving_content_owners = alist()
		saving_lists = alist()
		saving_reference_pins = list()
		saving_list_pins = list()
		saving_references = alist()
		existing_references = alist()
		found_types = list()
		saving_rows = null
		if(fexists("map_saves/[A].sav"))
			if(!fdel("map_saves/[A].sav"))
				throw EXCEPTION("Could not replace saved level [A]")
		delete_level_segment_files("map_saves/", A)
		var/savefile/savefile = new("map_saves/[A].sav")
		savefile["/format_version"] << 3
		if(low_memory) savefile["/format_version"] << (stream_writer ? 5 : 4)
		// Value format 2: raw scalar fields and single-node scalar lists.
		// Readers accept format 1 envelopes too; the marker is for tools.
		savefile["/value_format"] << 2
		savefile["/generation"] << generation
		savefile["/maxx"] << world.maxx
		savefile["/maxy"] << world.maxy
		savefile["/maxz"] << world.maxz
		// A sparse level keeps only the cells that differ from its baseline
		// (functions.dm); the header tells the loader what to regenerate.
		var/list/baselines = sparse_level_baselines(A)
		var/datum/sparse_baseline/base = baselines ? baselines[1] : null
		saving_base = base
		var/sparse_turf = base ? base.turf_type : null
		var/area/sparse_area = base ? base.area : null
		var/sparse_cells = 0
		var/sparse_zone = null
		if(sparse_turf)
			sparse_zone = zone_export_state && sparse_area ? capture_zone_descriptor(sparse_area) : null
			write_sparse_header(savefile, base, sparse_zone)
		// Read by name: fixtures compile this file without zone_topology.dm.
		var/list/sparse_anchors = sparse_zone && ("zone_export_anchors" in vars) ? vars["zone_export_anchors"] : null
		if(stream_writer)
			saving_segments = new stream_writer(src, savefile, "map_saves/[A].sav", A, generation, segment_budget())
			if(!debug_policy) start_saved_rows()
		else
			saving_segments = low_memory ? new /datum/level_segment_writer(src, savefile, "map_saves/[A].sav", A, generation, segment_budget()) : null
		var/list/turf_grid = handover_turfs ? list() : null
		if(turf_grid) handover_turfs["[A]"] = turf_grid
		// A sleeping open-air cell of a building level (building_lighting.dm) was
		// never constructed or woken, so it is the baseline without the field
		// comparison that cost an empty Gaia level several seconds per save.
		// Bare orbit vacuum (space/orbit_world.dm) is the baseline the same way:
		// the orbit level is four million cells, nearly all of them untouched.
		var/cell_asleep = base && base.cell_asleep ? text2path(base.cell_asleep) : null
		// Plain cells (functions.dm): empty ground turfs whose saved fields are
		// scalars go into a run-length grid of templates instead of full entries.
		// Without zone export (fixtures) templates carry no zone.
		var/datum/plain_cell_writer/plain = base && base.plain_cells && sparse_area && (!sparse_zone || sparse_anchors) && !debug_policy ? new /datum/plain_cell_writer(src, sparse_anchors) : null
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		plain = null // Spatial candidate checks read every saved turf's density.
#endif
		// The library passes over bare ground by itself where every cell of the
		// baseline is alike, and stops at the cells below (native_fields.dm).
		var/passes_ground = base && !base.per_cell && !base.keeps_map && baselines.len == 1 && !debug_policy && native_ground_ready()
		// Visit each coordinate once, without rescanning other levels.
		for(var/y = 1, y <= world.maxy, y++)
			for(var/x = 1, x <= world.maxx, x++)
				var/why = 2
				if(passes_ground)
					var/list/passed_ground = pass_native_ground(A, y, x, base, plain)
					why = passed_ground[2]
					for(var/i = 3, i <= passed_ground.len, i += 2)
						if(plain) plain.add_run(passed_ground[i], passed_ground[i + 1])
						if(sparse_anchors && !passed_ground[i] && !sparse_anchors[sparse_zone]) sparse_anchors[sparse_zone] = list("x" = x, "y" = y, "z" = A)
						if(!turf_grid)
							x += passed_ground[i + 1]
							continue
						for(var/end = x + passed_ground[i + 1], x < end, x++)
							var/turf/alike = locate(x, y, A)
							turf_grid += alike.type
					if(!why) continue // the row's end
				var/turf/T = locate(x, y, A)
				if(why == 1)
					// Something on it is saved: neither of the two below.
				else if(sparse_turf && ((cell_asleep && T.type == sparse_turf && T.loc == sparse_area && !T.contents.len && call(cell_asleep)(T)) || base.untouched(T)))
					if(turf_grid) turf_grid += T.type
					if(plain) plain.add(0)
					// A zone with no saved turf (an untouched sky level) still
					// needs an anchor cell, or its area row is never written.
					if(sparse_anchors && base.keeps_map) sparse_zone = capture_zone_descriptor(T.loc)
					if(sparse_anchors && !sparse_anchors[sparse_zone]) sparse_anchors[sparse_zone] = list("x" = T.x, "y" = T.y, "z" = T.z)
					continue // Regenerated on load; yields once per row below.
				else if(plain && ((baselines.len > 1 && plain.add_later(T, baselines)) || plain.add_turf(T)))
					if(turf_grid) turf_grid += T.type
					if(passes_ground) learn_native_ground(plain.run_template)
					continue
				if(plain) plain.add(0)
				var/ref = 0
				if(why == 1 && !saving_deferred_entries.len && native_entry_allowed(saving_segments.current))
					ref = export_native_things(saving_segments.current, T)
					if(saving_deferred_entries.len) drain_deferred_save_entries()
				if(!ref) ref = BuildVarDirectory(savefile, T, 1)
				if(!ref)
					throw EXCEPTION("Turf [x],[y],[A] could not be saved")
				sparse_cells++
				var/saved_turf_type = T.type
				put_saved_cell(savefile, x, y, A, ref)
				save_work_check()
				if(turf_grid) turf_grid += saved_turf_type
				if(saving_segments) saving_segments.rotate_if_full()
			if(sparse_turf) save_work_check()
			// A save the watchdog released may wake here; stop before another row.
			if(operation.abandoned) throw EXCEPTION("World save was abandoned by the stall watchdog")
		if(base && base.keeps_map)
			// Whatever moved onto a cell the walk had passed, and what is linked to
			// it. Again until a whole turn adds no cell: somebody adrift in space
			// goes on moving, and the count below is checked against the cells written.
			var/passed
			do
				passed = base.passed_cells
				drain_moving_save_roster(savefile)
				sweep_uncaptured_animals(savefile)
				base.finish_save(savefile)
			while(base.passed_cells != passed)
			sparse_cells += passed
			if(plain) plain.forget(base.passed_index)
		if(sparse_turf)
			savefile["/sparse/cells"] << sparse_cells
			if(plain && plain.write(savefile, sparse_turf))
				log_startup_progress("	Sparse z-level [A]: [sparse_cells] of [world.maxx * world.maxy] cells saved in full, [plain.plain_cells] as [plain.templates.len] plain templates, the rest [sparse_turf].")
			else
				log_startup_progress("	Sparse z-level [A]: [sparse_cells] of [world.maxx * world.maxy] cells differ from [sparse_turf].")
			world.log << "World save: level [A] wrote [sparse_cells] cells in full and [plain ? plain.plain_cells : 0] as templates of [world.maxx * world.maxy]."
		if(!base || !base.keeps_map) // done above, before the cells were counted
			drain_moving_save_roster(savefile)
			sweep_uncaptured_animals(savefile)
		if(saving_skipped_wildlife.len)
			log_startup_progress("	Z-level [A]: left out [saving_skipped_wildlife.len] wild animals where no player has been.")
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		drain_human_save_roster(savefile, operation)
#endif
		// Nothing reserved on this level may be left unwritten.
		drain_deferred_save_entries()
		write_saved_rows(savefile)
		// A stream level's candidate check reads this summary of the pinned
		// objects instead of walking the published file back (loading.dm).
		if(stream_writer && !debug_policy && !candidate_readback_required()) record_candidate_level_structure(A, base && base.keeps_map ? null : sparse_turf, sparse_area)
		saving_base = null
		if(saving_segments)
			saving_segments.finish()
			saving_segments = null
		savefile.Flush()
		savefile = null // Close the candidate level before consistency validation.
		persistence_release_level(A)
		sleep(world.tick_lag)
		log_startup_progress("	Saved z-level [A].")
		save_phase_started = persistence_save_phase_log("level [A]", save_phase_started)
	// Bind every cross-level link before candidate validation reads round state.
	var/list/level_links = finish_level_links()
	if(level_links.len) round_state["level_links"] = level_links
	clear_bookkeeping()
	if(world_state)
		if(zone_export_state) finalize_zone_export(world_state)
		world_state["nodes"] = durable_export.finish_export()
		durable_export = null
		save_phase_started = persistence_save_phase_log("links and durable metadata", save_phase_started)
		if(zone_export_state)
			if(debug_policy) round_state["debug_recovery"] = debug_policy.audit(generation, operation)
			operation.diagnostic_phase = "candidate_validation"
			log_startup_progress("	Checking the saved levels.")
			if(!validate_captured_world_save(round_state)) throw EXCEPTION("Captured candidate is inconsistent; completed backup retained: [last_error]")
			candidate_validated = TRUE
			// A handover keeps the roofs its check projected for the candidate record.
			if(handover_candidate) handover_roofs = validation_record_roofs()
			save_phase_started = persistence_save_phase_log("candidate check", save_phase_started)
			clear_saved_zones()
			release_durable_world()
			clear_zone_export()
	if(debug_policy) round_state["debug_recovery"] = debug_policy.audit(generation, operation)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	inspect_human_saved_origins(operation)
	inspect_human_present_saved_slots(operation)
	inspect_human_saved_tile_and_links(operation)
	inspect_human_saved_owners(operation, generation)
	operation.seal_human_containment_proof()
#endif
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	operation.validate_human_spatial_candidates()
#endif
	// Never publish a candidate whose operation the stall watchdog released.
	if(!operation.current(src, "save")) throw EXCEPTION("World save lost its operation before the completion marker")
	operation.diagnostic_phase = "write_marker"
	// Transfer effects applied in memory, so the committed save can confirm them.
	var/list/transfer_capture = transfer_capture(generation)
	if(transfer_capture) round_state["transfer"] = transfer_capture
	var/list/visited = visited_capture()
	if(visited) round_state["visited"] = visited
	var/list/death_legacy = death_legacy_capture()
	if(death_legacy) round_state["death_legacy"] = death_legacy
	// A save on a map whose file lost its retired levels says so (multiz/retired_level_cut.dm).
	if(map && map.cut_retired_levels) round_state["levels_cut"] = map.cut_retired_levels
	round_state["saved_at"] = persistence_save_stamp()
	if(fexists("map_saves/round.json") && !fdel("map_saves/round.json"))
		throw EXCEPTION("Could not replace round state")
	if(!text2file(json_encode(round_state), "map_saves/round.json"))
		throw EXCEPTION("Could not write round state")
	if(debug_policy) debug_policy.audit(generation, operation)
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	operation.validate_human_spatial_candidates()
#endif
	// Player actions can create transient work after initial metadata capture.
	// Never publish a candidate whose fire/explosion continuation is unrecorded.
	if(world_state)
		try
			require_durable_world_idle()
		catch(var/exception/effects_quiescence_error)
			throw EXCEPTION("World effects changed during capture; completed backup retained. [effects_quiescence_error]")
	if(!text2file(generation,"map_saves/save_complete.txt"))
		throw EXCEPTION("Could not write save completion marker")
	save_phase_started = persistence_save_phase_log("round state and marker", save_phase_started)
	// The record only speeds up later checks; without it they run in full. An
	// ordinary save's structural candidate check leaves the full walk to the
	// next preflight, which writes the record itself (validate_world_save).
	if(candidate_validated && last_validation_full && !debug_policy)
		try
			if(!write_validation_record(generation)) world.log << "Save validation record not written; the next load runs the full check."
		catch(var/exception/record_error)
			world.log << "Save validation record failed: [record_error]"
	else if(candidate_validated && !debug_policy)
		world.log << "World-save candidate: [last_validation_note]."
		// A handover's standby load is the validation (restart_transaction.dm):
		// record the structural check for the handover's own preflights only.
		if(handover_candidate && handover_roofs)
			try
				if(!write_validation_record(generation, world.maxz, "candidate", handover_roofs, handover_turfs)) world.log << "Handover candidate record not written; the handover's checks run in full."
			catch(var/exception/candidate_record_error)
				world.log << "Handover candidate record failed: [candidate_record_error]"
	if(transfer_capture) transfer_saved(transfer_capture)
	// Record the finished save's files (snapshot_custody.dm; fixtures omit it).
	var/custody_hook = text2path("/proc/snapshot_custody_saved")
	if(custody_hook)
		save_phase_started = world.timeofday
		call(custody_hook)(generation, world.maxz)
		persistence_save_phase_log("save record", save_phase_started)
	if(debug_policy)
		try
			world.log << "Debug lossy save committed: [json_encode(round_state["debug_recovery"])]"
		catch
			// The completion marker is already durable; logging cannot undo it.
			debug_policy.stop_reason = "commit_log_unavailable"
	log_startup_progress("Finished saving.")
	lazy_ref_report().flush()
	persistence_save_phase_log("total", save_started)
	persistence_last_save = list("generation" = generation, "stamp" = round_state["saved_at"])
	return 1

// Wall time of one save phase, for the server and game logs: the save runs
// across ticks, so world.timeofday, not world.cpu, measures what admins wait.
// Returns the start of the next phase.
/proc/persistence_save_phase_log(phase, started)
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(operation)
		operation.progress_at = world.time
		operation.phase_at = world.time
		operation.last_phase = phase
	var/now = world.timeofday
	var/elapsed = now - started
	if(elapsed < 0) elapsed += 864000 // midnight wrap
	var/text = "World save: [phase] took [round(elapsed / 10, 0.1)] s."
	world.log << text
	persistence_game_log(text)
	return now

/map_storage/proc/BuildVarDirectory(savefile/savefile, datum/A, var/contents = 0, traversal = FALSE, datum/human_request = null)
	// A segmented level's index holds only its grid; fields go to the open segment.
	if(saving_segments && savefile == saving_segments.index) savefile = saving_segments.current
	if(!A || istype(A, /client))
		return 0
	if(istype(A, /atom/movable) && save_debug_omits(A, null)) return 0
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// The registry is an initial omission check, not a fixed membership set.
	// New humans are registered on first traversal/reference below.
#endif
	if(!A.should_save)
		return 0
	if(istype(A, /obj/map_metadata))
		return 0
	if(ismob(A) && save_skips_wildlife(A))
		return 0
	for(var/ignored in ignore_types)
		if(istype(A, ignored))
			return 0
	if(istype(A, /atom/movable))
		var/atom/movable/movable = A
		var/list/previous = saving_world_movables[A]
		if(previous && previous["atom"] == A && previous["z"] != saving_z)
			if(traversal) return 0
			throw EXCEPTION("Captured object belongs to another saved level")
		if(movable.z && movable.z != saving_z)
			var/turf/location = get_turf(movable)
			var/datum/save_export_frame/owner = saving_export_stack.len ? saving_export_stack[saving_export_stack.len] : null
			var/valid_owner = istype(owner, /datum/save_export_frame)
			var/source_type = valid_owner && owner.source ? "[owner.source.type]" : "none"
			var/source_field = valid_owner && istext(owner.current_field) ? copytext("[owner.current_field]", 1, 81) : "contents"
			record_save_reference_failure("cross_level_object", A)
			throw EXCEPTION("Cross-level object reference cannot be represented in per-level save files: [A.type] saved_z=[saving_z] native_z=[movable.z] turf_z=[location ? location.z : 0] source_type=[source_type] source_field=[source_field]")
	if(!moving_save_chunk && istype(A, /atom/movable) && moving_save_roots["\ref[A]"])
		var/list/root = moving_save_roots["\ref[A]"]
		if(root["atom"] != A)
			// The admitted animal was hard-deleted during the save and Dream
			// Daemon reused its \ref for A, a different object. Throwing here
			// failed the whole Gaia save (2026-11-19 08:12 UTC). An uncaptured
			// record has nothing reserved, so it leaves the roster; a captured
			// one stays for the roster drain. A saves on the ordinary path.
			if(!root["ref"]) moving_save_roots -= root["identity"]
		else if(!saving_references[A])
			var/moving_ref = capture_moving_save_root(savefile, root)
			if(moving_ref) return moving_ref
			// Declined before any allocation: the root left the roster and
			// continues on the ordinary path below.
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	if(!human_request && !moving_save_chunk && ishuman(A))
		var/list/human_root = classify_human_save_entry(A, persistence_active_operation)
		if(human_root["mode"] == "spatial" && !saving_references[save_entry_identity(A)]) return capture_human_save_root(savefile, human_root)
#endif
	if(moving_save_chunk && istype(A, /atom/movable) && A != moving_save_chunk.root && !saving_references[A])
		var/datum/save_export_frame/chunk_owner = saving_export_stack.len ? saving_export_stack[saving_export_stack.len] : null
		var/chunk_field = istype(chunk_owner, /datum/save_export_frame) && istext(chunk_owner.current_field) ? copytext("[chunk_owner.current_field]", 1, 81) : "none"
		throw EXCEPTION("Moving save chunk references an uncaptured external movable: root=[moving_save_chunk.root ? moving_save_chunk.root.type : "null"] external=[A.type] field=[chunk_field]")
	var/identity = save_entry_identity(A)
	var/ind = saving_references[identity]
	var/ref = 0
	if(ind && saving_reference_pins[ind] == A)
		if(human_request) throw EXCEPTION("Human spatial request reached an existing saved entry")
		return ind
	if(contents && native_entry_allowed(savefile))
		ref = export_native_things(savefile, A)
		if(ref)
			if(!saving_export_stack.len && saving_deferred_entries.len) drain_deferred_save_entries()
			return ref
	if(moving_save_chunk) moving_save_chunk.reserve_node()
	ref = saving_reference_pins.len + 1
	saving_reference_pins += A
	saving_references[identity] = ref
	if(istype(A, /atom/movable))
		saving_world_movables[A] = list("atom" = A, "z" = saving_z, "ref" = ref, "turf" = get_turf(A), "storey" = storey_of(A))
		bind_level_link(A, ref)
	if(durable_export && istype(A, /atom/movable)) durable_export.bind_entry(A, saving_z, ref, src)
	// A field reference past PERSISTENCE_EXPORT_DEFER_DEPTH keeps its reserved
	// entry number but is exported after this top-level entry finishes, so long
	// reference chains (animal targets, owners, followers) cannot exhaust Dream
	// Daemon's ~400-call stack. Contents traversal stays depth-first.
	if(!traversal && !human_request && !moving_save_chunk && saving_export_stack.len >= PERSISTENCE_EXPORT_DEFER_DEPTH && !(persistence_active_operation && persistence_active_operation.debug_recovery))
		saving_deferred_entries += list(list(A, savefile, ref, identity))
		return ref
	. = export_saved_entry(savefile, A, contents, ref, identity, human_request)
	if(!saving_export_stack.len && saving_deferred_entries.len) drain_deferred_save_entries()

// Writes one reserved entry: its type, contents, fields and content list.
/map_storage/proc/export_saved_entry(savefile/savefile, datum/A, contents, ref, identity, datum/human_request)
	var/datum/save_export_frame/frame = new
	frame.exporter = src
	frame.file = savefile
	frame.source = A
	frame.source_identity = identity
	frame.entry = ref
	frame.entry_key = "[ref]"
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	if(ishuman(A))
		var/list/human_root = human_save_roots[save_entry_identity(A)]
		if(!human_root || human_root["atom"] != A || human_root["ref"] || (human_request && human_root["request"] != human_request) || (!human_request && human_root["mode"] != "legacy"))
			throw EXCEPTION("Human spatial root registration changed")
		human_root["ref"] = ref
		if(!human_request) frame.human_legacy_aligned = TRUE
#endif
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	if(human_request)
		bind_human_spatial_frame(frame, human_request)
#else
	if(human_request) throw EXCEPTION("Human spatial capture is unavailable")
#endif
	if(isturf(A))
		A:persistence_export_frame = frame
	frame.accepts_children = A.load_contents && contents && istype(A, /atom)
	saving_export_frames[frame.entry_key] = frame
	saving_export_stack += frame
	try
		A.before_save_context(src, frame)
		if(moving_save_chunk) moving_save_chunk.check()
		require_export_frame(frame)
		for(var/datum/save_transfer/ticket in frame.tickets)
			if(!ticket.committed)
				throw EXCEPTION("Save hook left a prepared transfer uncommitted")
		capture_zone_turf(savefile, frame)
		var/entry_dir = entry_path(savefile, ref)
		// The stream library writes this entry's type and plain fields below.
		var/native = native_entry_allowed(savefile)
		if(!native)
			savefile.cd = entry_dir
			record_save_capture_path(savefile, "type")
			savefile["type"] << A.type
		if(frame.accepts_children)
			var/atom/parent = A
			// Keep obj-before-mob order; only declared transfers extend discovery.
			for(var/obj/content in parent.contents)
				if(content.loc != parent) continue
				var/child_ref = BuildVarDirectory(savefile, content, 1, TRUE)
				require_export_frame(frame)
				if(child_ref && (!content || (content.loc != parent && !moving_save_root_edge(content, parent) && !settled_child_relocation(content, parent))))
					try
						record_save_child_failure(parent, content, child_ref)
					catch
						// Diagnostics must not replace the original refusal.
						last_save_reference_failure = null
					throw EXCEPTION("Child moved or disappeared during capture")
				add_export_content(frame, child_ref)
				save_work_check()
				require_export_frame(frame)
			for(var/mob/content in parent.contents)
				if(content.loc != parent) continue
				var/child_ref = BuildVarDirectory(savefile, content, 1, TRUE)
				require_export_frame(frame)
				if(child_ref && (!content || (content.loc != parent && !moving_save_root_edge(content, parent) && !settled_child_relocation(content, parent))))
					try
						record_save_child_failure(parent, content, child_ref)
					catch
						// Diagnostics must not replace the original refusal.
						last_save_reference_failure = null
					if(content) fail_save_on_animal(content, "turf contents")
					throw EXCEPTION("Child moved or disappeared during capture")
				add_export_content(frame, child_ref)
				save_work_check()
				require_export_frame(frame)
		var/list/native_managed = null
		var/list/changing_vars = A.get_saved_vars()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		// Keep actual parent and durable references; movement offsets are transient.
		if(frame.human_legacy_aligned)
			changing_vars -= list("step_x", "step_y", "human_subtile_position", "human_subtile_restore_schema")
			// Validate captured inventory slots for linked/contained bodies too.
			changing_vars |= human_spatial_slot_fields()
		if(frame.human_spatial_position)
			changing_vars |= human_spatial_link_fields()
			changing_vars |= human_spatial_slot_fields()
		if(isturf(A))
			// A later-enrolled human can refer to a previously saved tile.
			// Record its saved density, not a later live observation.
			changing_vars |= list("density")
		if(isobj(A))
			// A dense object directly on that tile may obstruct a centered body.
			changing_vars |= list("density")
#endif
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
		if(frame.human_spatial_position)
			// Frozen origin determines the saved turf edge. Do not persist
			// movement fractions or the prior exact-offset restore schema.
			changing_vars -= list("step_x", "step_y", "glide_size", "human_subtile_position", "human_subtile_restore_schema")
#endif
		var/list/type_vars = persistence_type_vars(A)
		if(istype(A, /atom/movable))
			var/atom/movable/AM = A
			if(contents && AM.load_datums && type_vars["reagents"] && !isnull(AM.vars["reagents"]))
				changing_vars |= "reagents"
		// Allowlisted fields still at their compiled default are not written;
		// the loader restores missing allowlisted fields to that default.
		var/list/default_fields = A.persistence_field_allowlist()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		// Spatial candidate checks read saved turf and object density directly.
		default_fields = null
#endif
		var/rebuilt_fields = saving_base && saving_base.keeps_map
		if(native)
			require_export_frame(frame)
			if(rebuilt_fields)
				for(var/v in changing_vars & persistence_map_rebuilt_fields())
					if(A.persistence_map_rebuilt_var(v)) changing_vars -= v
			var/list/left = put_native_fields(A, entry_dir, changing_vars)
			if(left)
				// A person's fields that decide who may return to the body.
				if(ishuman(A)) native_managed = changing_vars & list("managed_destination_receipt", "managed_source_death", "persistence_owner_ckey", "agent_memory_incarnation", "stat")
				changing_vars = left
			else
				put_saved_node(savefile, "[entry_dir]/type", A.type)
		// The runtime-field filter answers from the type and field alone, except
		// for persistence_runtime_var_instance_keys (functions.dm): ask it once
		// per type and field, and every time for those.
		var/list/runtime_cache = persistence_runtime_var_type_cache(A, changing_vars)
		// Scalars need no envelope or encoder; moving chunks and debug
		// recovery still count every value through encode_saved_value.
		var/datum/persistence_world_operation/field_operation = persistence_active_operation
		var/plain_scalars = !moving_save_chunk && !(field_operation && field_operation.debug_recovery)
		var/list/managed_fields
		if(field_operation && ishuman(A))
			if((("managed_destination_receipt" in A.vars) && A.vars["managed_destination_receipt"]) || (!field_operation.debug_recovery && ("managed_source_death" in A.vars) && A.vars["managed_source_death"]))
				managed_fields = list()
				for(var/v in native_managed)
					if(!A.persistence_runtime_var(v)) managed_fields[v] = A.vars[v]
		save_work_check()
		require_export_frame(frame)
		if(!native) savefile.cd = entry_dir
		var/plain_written = 0
		for(var/v in changing_vars)
			if(!plain_scalars)
				save_work_check()
				require_export_frame(frame)
			var/cached_runtime = runtime_cache[v]
			if(cached_runtime) continue
			if(isnull(cached_runtime))
				if(A.persistence_runtime_var(v))
					continue
			if(export_atomic && export_omits_field(A, v))
				continue
			if(rebuilt_fields && A.persistence_map_rebuilt_var(v))
				continue
			switch(v)
				if("loc", "locs", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
					continue
			if(type_vars[v])
				var/raw = A.vars[v]
				var/raw_scalar = persistence_default_scalar(raw)
				if(default_fields && raw_scalar && (v in default_fields) && raw == initial(A.vars[v]))
					continue
				if(v == "transform" && persistence_identity_matrix(raw) && persistence_default_transform_is_identity(A))
					continue
				if(persistence_empty_engine_list_field(v) && (isnull(raw) || length(raw) == 0))
					continue
				if(plain_scalars && !raw_scalar && persistence_item_static_list_matches_default(A, v, raw))
					continue
				frame.current_field = v
				var/value
				var/fast_scalar = plain_scalars && raw_scalar
				// tests/persistence_pointers/level_links patches the encode_level_link line.
				if(fast_scalar)
					value = raw
				else if(level_link_target(A, v, raw))
					value = encode_level_link(A.vars[v])
				else if(v == "filters")
					// The live filter list is no /list to istype() and refuses a lookup by member,
					// which stops the stream encoder ("bad index"): save a plain copy of it.
					var/list/live_filters = raw
					value = encode_saved_value(savefile, live_filters.Copy())
				else
					value = encode_saved_value(savefile, A.vars[v])
				// Value format 2: a scalar field is written raw, not enveloped.
				if(!fast_scalar && islist(value) && value["kind"] == "value" && persistence_default_scalar(value["value"]))
					value = value["value"]
				frame.current_field = null
				if(native)
					require_export_frame(frame)
					save_work_check()
					put_saved_node(savefile, "[entry_dir]/[v]", value)
					if(managed_fields && (v in native_managed)) managed_fields[v] = raw
					continue
				if(!fast_scalar)
					require_export_frame(frame)
					savefile.cd = entry_dir
					save_work_check()
				else if(++plain_written >= 32)
					plain_written = 0
					save_work_check()
					require_export_frame(frame)
					savefile.cd = entry_dir
				record_save_capture_path(savefile, v)
				if(saving_stream_native_paths) value = note_stream_native_value(savefile, v, value)
				savefile[v] << value
				if(managed_fields)
					switch(v)
						if("managed_destination_receipt", "managed_source_death", "persistence_owner_ckey", "agent_memory_incarnation", "stat")
							managed_fields[v] = raw
		// Saved-variable recursion can declare a sibling after direct traversal.
		drain_save_transfers(frame)
		if(frame.accepts_children)
			var/content_value = encode_saved_contents(savefile, frame)
			// Chunk encoding can yield after the first transfer drain. Recheck
			// paid children at publication, not only before that last yield.
			drain_save_transfers(frame)
			if(native)
				put_saved_node(savefile, "[entry_dir]/content", content_value)
			else
				savefile.cd = entry_dir
				record_save_capture_path(savefile, "content")
				savefile["content"] << content_value
		if(managed_fields)
			var/claim = managed_fields["managed_destination_receipt"]
			var/owner = managed_fields["persistence_owner_ckey"]
			var/life = managed_fields["agent_memory_incarnation"]
			if(istext(claim) && length(claim) == 32 && istext(owner) && istext(life))
				if(!field_operation.managed_join_effects)
					field_operation.managed_join_effects = list()
				field_operation.managed_join_effects |= "managed-join:[claim]:[md5("[owner]|[life]|[claim]")]"
			var/list/death = managed_fields["managed_source_death"]
			if(islist(death) && managed_fields["stat"] == DEAD && death["owner"] == owner && death["life"] == life)
				if(!field_operation.managed_saved_deaths)
					field_operation.managed_saved_deaths = list()
				// A 65th matching corpse closes publication for this generation.
				if(field_operation.managed_saved_deaths.len <= 64)
					field_operation.managed_saved_deaths += list(list("body" = A, "record" = death))
		if(!native) savefile.cd = ".."
	catch(var/exception/e)
		release_export_frame(frame)
		throw e
	release_export_frame(frame)
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
	if(human_request)
		var/datum/human_subtile_save_request/completed_request = human_request
		if(!completed_request.operation || !completed_request.operation.current(src, "save")) throw EXCEPTION("Human spatial operation ended before serialization")
		completed_request.serialized = TRUE
#endif
	return ref

// Number of the open level stream the stream save library may write to, or null.
/map_storage/var/tmp/saving_native = null

// Hooks of that library (stream/native_fields.dm): FALSE or null where DM has
// to write the node, the list or the fields itself.
/map_storage/proc/start_native_fields(datum/save_stream/library)
	return FALSE
/map_storage/proc/put_native_node(path, value)
	return FALSE
/map_storage/proc/put_native_scalars(path, list/values)
	return FALSE
/map_storage/proc/put_native_fields(datum/A, entry_dir, list/fields)
	return null
// TRUE when an entry of this file may go through them. Bounded captures and
// debug recovery count every value they write, so they stay in DM.
/map_storage/proc/native_entry_allowed(savefile/F)
	return FALSE

// Writes A with everything it holds and leads to, and returns its entry number,
// or 0 when the library left it all to DM. given: the number it already has.
/map_storage/proc/export_native_things(savefile/F, datum/A, given = 0)
	return 0
// What the library says of the cells of row y from x on (savestream_ground).
/map_storage/proc/native_ground_ready()
	return FALSE
/map_storage/proc/pass_native_ground(z, y, x, datum/sparse_baseline/base, datum/plain_cell_writer/plain)
	return list(x, 2)
// The library's last cell is ground of template number.
/map_storage/proc/learn_native_ground(number)
	return
// The library follows a level's numbering from here on.
/map_storage/proc/start_native_things()
	return
// TRUE when the library is known to write this save.
/map_storage/proc/native_saves_ready()
	return FALSE

// One node of the open segment, by its absolute path.
/map_storage/proc/put_saved_node(savefile/F, path, value)
	if(put_native_node(path, value)) return
	record_save_capture_path(F, path)
	if(saving_stream_native_paths) value = note_stream_native_value(F, path, value)
	F[path] << value

// Exports the entries deferred by BuildVarDirectory, newest first. Each runs
// from an empty export stack; the ones it defers in turn join the queue.
/map_storage/proc/drain_deferred_save_entries()
	while(saving_deferred_entries.len)
		var/list/entry = saving_deferred_entries[saving_deferred_entries.len]
		saving_deferred_entries.len--
		var/datum/A = entry[1]
		var/ref = entry[3]
		if(!A || saving_reference_pins[ref] != A || saving_references[entry[4]] != ref)
			throw EXCEPTION("Deferred save entry changed before export")
		if(!native_entry_allowed(entry[2]) || !export_native_things(entry[2], A, ref))
			export_saved_entry(entry[2], A, 1, ref, entry[4], null)
		save_work_check()

// Typed envelopes preserve literal marker strings and associative/nested lists.
// Lists are indexed separately so aliases and cycles survive a round trip.
/map_storage/proc/encode_saved_value(savefile/F, value)
	var/datum/moving_save_capture/chunk = moving_save_chunk
	var/datum/persistence_world_operation/operation = persistence_active_operation
	var/datum/save_debug_recovery/debug_policy = operation ? operation.debug_recovery : null
	if(!chunk && !debug_policy) return encode_saved_value_contents(F, value)
	if(chunk && ++chunk.encoding_depth > 64) throw EXCEPTION("Moving save chunk exceeds its nesting bound")
	if(debug_policy) debug_policy.encoding_depth++
	try
		. = encode_saved_value_contents(F, value)
	catch(var/exception/error)
		if(chunk) chunk.encoding_depth--
		if(debug_policy) debug_policy.encoding_depth--
		throw error
	if(chunk) chunk.encoding_depth--
	if(debug_policy) debug_policy.encoding_depth--

// TRUE when every key and associated value is a scalar (null, number, text, path).
/proc/persistence_scalar_list(list/L)
	for(var/i = 1, i <= L.len, i++)
		var/key = L[i]
		if(!persistence_default_scalar(key)) return FALSE
		if(!isnum(key) && !isnull(key) && !persistence_default_scalar(L[key])) return FALSE
	return TRUE

/map_storage/proc/encode_saved_value_contents(savefile/F, value)
	if(moving_save_chunk && istext(value)) moving_save_chunk.reserve_bytes(4 * length(value))
	if(istype(value, /obj/map_metadata))
		return list("kind" = "map")
	if(istype(value, /area))
		var/area/AR = value
		if(zone_export_state) return encode_zone_reference(AR)
		var/turf/T = locate(/turf) in AR
		if(!T)
			throw EXCEPTION("Referenced area has no world turf: [AR.type]")
		return list("kind" = "area", "x" = T.x, "y" = T.y, "z" = T.z, "type" = AR.type)
	if(islist(value))
		var/list/L = value
		var/datum/persistence_world_operation/list_operation = persistence_active_operation
		var/datum/save_debug_recovery/policy = list_operation ? list_operation.debug_recovery : null
		var/id = saving_lists[L]
		if(!id || saving_list_pins[id] != L)
			id = saving_list_pins.len + 1
			saving_list_pins += list(L)
			saving_lists[L] = id
			if(moving_save_chunk)
				moving_save_chunk.reserve_node()
				moving_save_chunk.reserve_edges(L.len)
			var/native = native_entry_allowed(F)
			if(native && put_native_scalars("/lists/[id]", L)) return list("kind" = "list", "ref" = id)
			var/list/snapshot = L.Copy()
			// Value format 2: a list of only scalar keys and values is one node
			// instead of a length node plus a key and value envelope per edge.
			// Debug recovery and moving chunks keep per-edge accounting.
			if(!policy && !moving_save_chunk && persistence_scalar_list(snapshot))
				var/list/keys = list()
				var/list/values = list()
				keys.len = snapshot.len
				values.len = snapshot.len
				for(var/i = 1, i <= snapshot.len, i++)
					var/key = snapshot[i]
					keys[i] = key
					if(!isnum(key) && !isnull(key)) values[i] = snapshot[key]
				record_save_capture_path(F, "/lists/[id]")
				var/list/scalars = list("kind" = "scalars", "length" = snapshot.len, "keys" = keys, "values" = values)
				if(saving_stream_native_paths) scalars = note_stream_native_value(F, "/lists/[id]", scalars)
				F["/lists/[id]"] << scalars
				return list("kind" = "list", "ref" = id)
			if(native)
				put_saved_node(F, "/lists/[id]/length", snapshot.len)
			else
				record_save_capture_path(F, "/lists/[id]/length")
				F["/lists/[id]/length"] << snapshot.len
			for(var/i = 1, i <= snapshot.len, i++)
				save_work_check()
				// Atomic exporters (train bodies) must not yield mid-capture.
				if(!moving_save_chunk && !export_atomic)
					TICK_CHECK
				var/key = snapshot[i]
				var/encoded_key
				var/encoded_value
				if(policy)
					var/associated_value = (isnum(key) || isnull(key)) ? null : snapshot[key]
					if(policy.is_quarantined(key) && !isnull(associated_value)) throw EXCEPTION("Debug omission of an associated list key is unsupported")
					encoded_key = policy.encode_list_member(src, F, id, i, "key", key)
					encoded_value = policy.encode_list_member(src, F, id, i, "value", associated_value)
				else
					encoded_key = encode_saved_value(F, key)
					encoded_value = encode_saved_value(F, (isnum(key) || isnull(key)) ? null : snapshot[key])
				if(native)
					put_saved_node(F, "/lists/[id]/[i]/key", encoded_key)
					put_saved_node(F, "/lists/[id]/[i]/value", encoded_value)
					continue
				record_save_capture_path(F, "/lists/[id]/[i]/key")
				if(saving_stream_native_paths) encoded_key = note_stream_native_value(F, "/lists/[id]/[i]/key", encoded_key)
				F["/lists/[id]/[i]/key"] << encoded_key
				record_save_capture_path(F, "/lists/[id]/[i]/value")
				if(saving_stream_native_paths) encoded_value = note_stream_native_value(F, "/lists/[id]/[i]/value", encoded_value)
				F["/lists/[id]/[i]/value"] << encoded_value
		return list("kind" = "list", "ref" = id)
	if(isturf(value))
		var/turf/T = value
		return list("kind" = "turf", "x" = T.x, "y" = T.y, "z" = T.z)
	if(istype(value, /datum))
		if(istype(value, /atom/movable) && drop_cross_level_reference(value))
			// A field naming it is saved as a lazy reference (lazy_fields.dm), bound again on load.
			var/datum/lazy_ref/guarded = cross_level_field_ref(value)
			return list("kind" = "entry", "ref" = guarded ? BuildVarDirectory(F, guarded, 1) : 0)
		var/id = BuildVarDirectory(F, value, 1)
		return list("kind" = "entry", "ref" = id)
	return list("kind" = "value", "value" = value)

// A field or list member naming a movable that lives on another level, or one
// already captured by another level's file, cannot be represented in this
// per-level file. Such pointers are almost always combat, AI or bookkeeping
// memory (attack logs, stale targets, pulls broken by a level change). One of
// them must not abort the whole world save, so it is saved as null, which the
// loader restores as the field's empty value, and logged. Declared level links
// use their own codec before reaching here; contents traversal keeps the
// strict guard in BuildVarDirectory.
/map_storage/proc/drop_cross_level_reference(atom/movable/target)
	var/turf/target_turf = get_turf(target)
	var/target_z = target_turf ? target_turf.z : target.z
	if(!target_z || target_z == saving_z)
		var/list/previous = saving_world_movables[target]
		if(!previous || previous["atom"] != target || previous["z"] == saving_z)
			return FALSE
		target_z = previous["z"]
	var/datum/save_export_frame/owner = saving_export_stack.len ? saving_export_stack[saving_export_stack.len] : null
	var/valid_owner = istype(owner, /datum/save_export_frame)
	var/source_type = valid_owner && owner.source ? "[owner.source.type]" : "none"
	var/source_field = valid_owner && istext(owner.current_field) ? copytext("[owner.current_field]", 1, 81) : "list"
	world.log << "Map save found a cross-level reference: [source_type].[source_field] -> [target.type] saved_z=[saving_z] target_z=[target_z]; a field saves it as a lazy reference, a list member as null"
	return TRUE

// The lazy reference saved for a field that names a movable on another level, or null for a list
// member or a target that won't save. The save guard notes the field in lazy_ref_report().
/map_storage/proc/cross_level_field_ref(atom/movable/target)
	var/datum/save_export_frame/owner = saving_export_stack.len ? saving_export_stack[saving_export_stack.len] : null
	if(!istype(owner, /datum/save_export_frame) || !owner.source || !istext(owner.current_field) || !target.should_save)
		return null
	// Only the field's own value: a member of a list the field holds stays null.
	if(owner.source.vars[owner.current_field] != target)
		return null
	var/had_id = target.persistent_id
	var/datum/lazy_ref/guarded = lazy_ref_guard(owner.source, owner.current_field, target)
	if(!istype(guarded))
		return null
	// A target written earlier in this save without an id is found on load where its own level
	// wrote it, on the storey it stood on then, not where it stands now (its level was released
	// and it may have moved since).
	var/atom/movable/written_target = target
	var/list/previous = had_id ? null : saving_world_movables[written_target]
	var/turf/written = previous ? previous["turf"] : null
	if(written)
		guarded.last_x = written.x
		guarded.last_y = written.y
		guarded.last_z = written.z
		guarded.last_storey = previous["storey"] || 0
	return guarded

// Version 3 advertises dense chunks so version-2 readers reject before import.
// Direct callers writing version 2 retain the historical small-record format.
/map_storage/proc/encode_saved_contents(savefile/F, datum/save_export_frame/frame)
	if(F["/format_version"] != 3)
		if(frame.content_refs.len > 500)
			throw EXCEPTION("Dense contents require save format 3")
		return list2params(frame.content_refs)
	var/list/chunks = list()
	for(var/start = 1, start <= frame.content_refs.len, start += 500)
		chunks += list2params(frame.content_refs.Copy(start, min(start + 500, frame.content_refs.len + 1)))
		save_work_check()
		require_export_frame(frame)
	return chunks

// Cross-level links. A declared field whose movable target is placed on another
// level stores a link ID; round state maps each ID to the target's own level
// entry once that level is exported. A target which would not be saved encodes
// null, exactly as an unsaved same-level entry does. An unbound saved target
// fails closed instead of silently dropping the relationship.
/map_storage/proc/level_link_target(datum/source, field, value)
	if(!istype(value, /atom/movable) || !source.persistence_level_link_var(field))
		return FALSE
	var/turf/T = get_turf(value)
	return T && T.z != saving_z

/map_storage/proc/level_link_target_saved(atom/movable/target)
	if(!target.should_save || istype(target, /obj/map_metadata) || (ismob(target) && save_skips_wildlife(target)))
		return FALSE
	for(var/ignored in ignore_types)
		if(istype(target, ignored))
			return FALSE
	return TRUE

/map_storage/proc/encode_level_link(atom/movable/target)
	if(save_debug_omits(target, "level_link")) return list("kind" = "entry", "ref" = 0)
	if(!level_link_target_saved(target))
		return list("kind" = "entry", "ref" = 0)
	var/identity = target
	var/id = saving_level_link_ids[identity]
	if(id)
		var/list/existing = saving_level_links[id]
		if(existing["atom"] != target)
			throw EXCEPTION("Cross-level link identity changed during export")
		return list("kind" = "level_link", "id" = id)
	var/list/link = list("atom" = target, "z" = 0, "ref" = 0, "type" = "[target.type]")
	saving_level_links += list(link)
	id = saving_level_links.len
	saving_level_link_ids[identity] = id
	// The target's own level may already be complete.
	var/list/previous = saving_world_movables[identity]
	if(previous && previous["atom"] == target)
		link["z"] = previous["z"]
		link["ref"] = previous["ref"]
	return list("kind" = "level_link", "id" = id)

/map_storage/proc/bind_level_link(atom/movable/A, ref)
	var/id = saving_level_link_ids[A]
	if(!id)
		return
	var/list/link = saving_level_links[id]
	if(link["atom"] != A)
		throw EXCEPTION("Cross-level link identity changed during export")
	if(link["ref"] && (link["ref"] != ref || link["z"] != saving_z))
		record_save_reference_failure("duplicate_level_link", A, ref, link["z"], link["ref"])
		throw EXCEPTION("Cross-level link target was exported more than once: type=[A.type] first_z=[link["z"]] first_ref=[link["ref"]] current_z=[saving_z] current_ref=[ref]")
	link["z"] = saving_z
	link["ref"] = ref

// Returns JSON-safe rows without live objects, then releases the export pins.
/map_storage/proc/finish_level_links()
	var/list/rows = list()
	for(var/list/link in saving_level_links)
		if(!link["ref"])
			record_save_reference_failure("unbound_level_link", link["atom"])
			throw EXCEPTION("Cross-level link target is absent from the saved world: type=[link["type"]]")
		rows += list(list("z" = link["z"], "ref" = link["ref"], "type" = link["type"]))
	saving_level_links = list()
	saving_level_link_ids = list()
	return rows

// First cohort only: empty, direct-turf simple animals. Their audited save hooks
// have no sleeps or paid-child transfers. Humans and containers keep the existing
// serializer; do not expand this predicate without a field/hook ownership audit.
/map_storage
	var/tmp/list/moving_save_roots = list()
	var/tmp/datum/moving_save_capture/moving_save_chunk
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	var/tmp/list/human_save_roots = list()
#endif

/map_storage/proc/moving_save_root_supported(mob/living/simple_animal/A)
	if(!istype(A) || !A.should_save || A.client || !isturf(A.loc) || A.contents.len) return FALSE
	for(var/ignored in ignore_types)
		if(istype(A, ignored)) return FALSE
	#ifdef CIV13_SUBTILE_PULL_PAIRS
	if(subtile_pull_ownership.owners[A]) return FALSE
	#endif
	for(var/key in list("corpse_decay_record", "pulling", "pulledby", "buckled", "npc_subtile_pulse", "ride", "rider", "control_object", "handcuffed", "legcuffed", "following_mob", "origin"))
		if((key in A.vars) && A.vars[key]) return FALSE
	for(var/key in list("grab_list", "grabbed_by", "pinned", "friends"))
		if((key in A.vars) && length(A.vars[key])) return FALSE
	return TRUE

// Side-effect-free closure walk (see /datum/moving_save_preflight): TRUE when
// every saved value of A stays inside the chunk.
/map_storage/proc/moving_save_root_closed(mob/living/simple_animal/A)
	var/datum/moving_save_preflight/preflight = new
	preflight.exporter = src
	preflight.root = A
	preflight.start_tick = world.time
	preflight.start_usage = world.tick_usage
	preflight.timed = FALSE
	return preflight.accept(A)

/map_storage/proc/prepare_moving_save_roster()
	moving_save_roots = list()
	// Animals are held still while their level is saved, and the library writes one in
	// a fraction of a millisecond where a staged capture takes about 8.
	if(native_saves_ready()) return
	// Fixtures without the production registry retain the legacy path.
	var/list/registry = global.vars["mob_list"]
	if(!islist(registry)) return
	if(registry.len > 8192) return // Preserve legacy saving instead of adding a global refusal.
	var/list/roster = registry.Copy()
	for(var/mob/living/simple_animal/A in roster)
		if(save_debug_omits(A, "moving_roster")) continue
		if(!moving_save_root_supported(A)) continue
		var/datum/moving_save_preflight/preflight = new
		preflight.exporter = src
		preflight.root = A
		preflight.start_tick = world.time
		preflight.start_usage = world.tick_usage
		var/admitted = preflight.accept(A)
		if(!admitted)
			save_work_check()
			continue // No IDs or bindings allocated: unsupported stationary roots keep the legacy path.
		var/identity = "\ref[A]"
		if(moving_save_demoted[identity])
			save_work_check()
			continue // Overran its capture budget in an earlier save: keep the legacy path.
		moving_save_roots[identity] = list("atom" = A, "identity" = identity, "z" = A.z, "origin" = null, "ref" = 0)
		save_work_check()

// Side-effect-free eligibility walk. It neither invokes before_save nor allocates
// serializer IDs. Conservative limits leave headroom for the actual typed encoder.
// Source audit: admitted simple-animal and nonmovable datum getters/exclusion
// hooks do not yield; new overrides require extending that audit before admission.
#ifdef CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE
// Install only the detached value of an exact operation-owned handoff. The
// caller must still own roster admission and the frozen spatial edge.
/map_storage/proc/bind_human_spatial_frame(datum/save_export_frame/frame, datum/human_subtile_save_request/request)
	if(!frame || !request || !request.captured || !request.actor || request.actor.human_subtile_save_request != request || frame.source != request.actor || frame.exporter != src || !request.operation || !request.operation.current(src, "save") || !request.origin || !islist(request.position))
		throw EXCEPTION("Human spatial frame does not own a captured request")
	var/list/position = request.position.Copy()
	if(position.len != 5 || position["x"] != request.origin.x || position["y"] != request.origin.y || position["z"] != request.origin.z || !human_subtile_same(position, position) || position["sx"] != 0 || position["sy"] != 0)
		throw EXCEPTION("Human spatial frame has an invalid frozen origin")
	frame.human_spatial_request = request
	frame.human_spatial_position = position
	request.saved_ref = frame.entry
	request.saved_z = saving_z
	return TRUE

// Preparation only: this is not an admission to the moving-save roster and
// does not invoke hooks, reserve export IDs, or encode any values. Human save
// admission must remain disabled until field closure, handoff and mutation
// coverage are separately established. A returned group is a short-lived
// inventory for that future audit, never a durable snapshot or mutation lease.
/datum/moving_human_ownership_preflight
	should_save = FALSE
	var/mob/living/human/root
	var/turf/origin
	var/list/position
	var/start_tick
	var/list/members = list()
	var/list/parents = list()
	var/list/slots = list()

	proc/inspect(map_storage/exporter, mob/living/human/H)
		// A reused or partially failed inspection cannot accidentally authorize.
		root = null
		origin = null
		position = null
		members = list()
		parents = list()
		slots = list()
		if(!exporter || !H || isDeleted(H) || !H.should_save || !isturf(H.loc) || H.human_subtile_pulse) return FALSE
		start_tick = world.time
		var/turf/start = H.loc
		var/list/start_position = H.human_subtile_snapshot()
		var/datum/human_subtile_transaction/transaction = H.human_subtile_transaction
		if(transaction && (transaction.actor != H || transaction.cancelled || !human_subtile_same(transaction.expected, start_position))) return FALSE
		var/list/queue = list(H)
		var/list/seen = list()
		var/list/local_parents = list()
		var/list/local_slots = list()
		var/list/counts = list()
		var/list/slot_names = list("shoulder", "eyes", "l_hand", "r_hand", "back", "wear_mask", "handcuffed", "legcuffed", "wear_suit", "w_uniform", "shoes", "belt", "gloves", "head", "l_ear", "r_ear", "wear_id", "r_store", "l_store")
		seen["\ref[H]"] = H
		for(var/i = 1, i <= queue.len, i++)
			if(world.time != start_tick || queue.len > 128) return FALSE
			var/atom/movable/parent = queue[i]
			if(!parent || isDeleted(parent) || !parent.should_save) return FALSE
			for(var/ignored in exporter.ignore_types)
				if(istype(parent, ignored)) return FALSE
			if(parent.contents.len && !parent.load_contents) return FALSE
			if(parent.contents.len > 128 - queue.len) return FALSE
			counts["\ref[parent]"] = parent.contents.len
			for(var/atom/movable/child in parent.contents)
				if(!child || isDeleted(child) || child.loc != parent || seen["\ref[child]"]) return FALSE
				seen["\ref[child]"] = child
				local_parents["\ref[child]"] = parent
				queue += child
		for(var/key in slot_names)
			var/obj/item/item = H.vars[key]
			if(item)
				if(!istype(item) || item.loc != H || seen["\ref[item]"] != item) return FALSE
				local_slots[key] = item
		if(world.time != start_tick || H.loc != start || H.human_subtile_pulse || H.human_subtile_transaction != transaction || !human_subtile_same(start_position, H.human_subtile_snapshot())) return FALSE
		if(transaction && (transaction.actor != H || transaction.cancelled || !human_subtile_same(transaction.expected, start_position))) return FALSE
		for(var/key in slot_names)
			if(H.vars[key] != local_slots[key]) return FALSE
		for(var/atom/movable/member in queue)
			if(!member || isDeleted(member) || !member.should_save || (member.contents.len && !member.load_contents) || seen["\ref[member]"] != member || member.contents.len != counts["\ref[member]"]) return FALSE
			if(member != H && member.loc != local_parents["\ref[member]"]) return FALSE
		root = H
		origin = start
		position = start_position
		members = queue
		parents = local_parents
		slots = local_slots
		return TRUE
#endif

/datum/moving_save_preflight
	should_save = FALSE
	var/map_storage/exporter
	var/datum/root
	var/start_tick
	var/start_usage
	var/work = 0
	var/bytes = 0
	var/list/seen = list()
	// Admission spends at most 5% of a tick per animal. The capture-time
	// recheck is untimed: its work and depth bounds already cap the walk, and a
	// busy tick must not turn a closed animal away (it would only slow saves).
	var/timed = TRUE
	proc/accept(value, depth = 0)
		if(++work > 512 || depth > 32 || world.time != start_tick || (timed && world.tick_usage - start_usage > 5)) return FALSE
		if(istext(value))
			bytes += 4 * length(value)
			return bytes <= 262144
		if(islist(value))
			var/list/L = value
			var/key = L
			if(seen[key]) return TRUE
			if(L.len > 256 || seen.len >= 64) return FALSE
			seen[key] = TRUE
			for(var/i = 1, i <= L.len, i++)
				var/item = L[i]
				if(!accept(item, depth + 1) || !accept((isnum(item) || isnull(item)) ? null : L[item], depth + 1)) return FALSE
			return TRUE
		if(!istype(value, /datum) || isturf(value) || isarea(value) || istype(value, /obj/map_metadata)) return TRUE
		var/datum/D = value
		if(!D.should_save || istype(D, /client)) return TRUE
		for(var/ignored in exporter.ignore_types)
			if(istype(D, ignored)) return TRUE
		// Even already-written external movers stay legacy, avoiding mixed-root
		// physical relationships and successful-save regressions on stationary pets.
		if(istype(D, /atom/movable) && D != root) return FALSE
		var/key = exporter.save_entry_identity(D)
		if(seen[key]) return TRUE
		if(seen.len >= 64 || D.vars.len > 1024) return FALSE
		seen[key] = TRUE
		var/list/fields = D.get_saved_vars()
		if(istype(D, /atom/movable) && D:load_datums) fields |= "reagents"
		for(var/field in fields)
			if(D.persistence_runtime_var(field) || (field in list("loc", "locs", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey"))) continue
			if((field in D.vars) && !accept(D.vars[field], depth + 1)) return FALSE
		return world.time == start_tick && (!timed || world.tick_usage - start_usage <= 5)

/datum/moving_save_capture
	should_save = FALSE
	var/atom/movable/root
	var/start_tick
	var/start_usage
	var/admission_usage
	var/start_clock
	var/work = 0
	var/encoding_depth = 0
	var/nodes = 0
	var/edges = 0
	var/reserved_bytes = 0
	var/list/paths = list()
	// Highest tick share this capture used past its 40% share, or 0.
	var/overrun_usage = 0
	// Wall-clock deciseconds a slow capture took past one, or 0.
	var/overrun_elapsed_ds = 0
	proc/check()
		var/tick_delta = world.time - start_tick
		var/current_usage = world.tick_usage
		var/usage_delta = current_usage - start_usage
		var/elapsed_ds = (world.timeofday - start_clock + 864000) % 864000
		// The capture must stay inside one tick (tick_delta, elapsed_ds) and
		// within its logical bounds (work here, nodes, edges and bytes below):
		// those keep the snapshot consistent and its cost bounded.
		// Tick usage is wall-clock time, so it only measures cost and never
		// refuses the capture: nothing in a chunk sleeps (save_work_check only
		// calls check() here), and throwing after the time is spent wastes it
		// and fails the whole save. A 90% total line failed saves when an elk
		// was admitted at 76% (Gaia, 2026-11-09), and the 40% share failed one
		// when an ordinary buffalo (624 work units, about what a 10%-cost elk
		// takes) hit 40% while Gaia ran at 78-89% (round cIh-c7qU, 2026-11-09).
		// An overrun is noted instead; capture_moving_save_root keeps that
		// root on the turf path from the next save on.
		// elapsed_ds is the same wall-clock cost in coarser units: world.time
		// cannot move without a sleep, so only tick_delta proves a yield. A
		// 162-unit drift jelly took 2 ds on a host already at 133% tick usage
		// (2026-11-13) and the throw failed the whole save; note it instead.
		if(usage_delta > 40) overrun_usage = max(overrun_usage, usage_delta)
		if(elapsed_ds > 1) overrun_elapsed_ds = max(overrun_elapsed_ds, elapsed_ds)
		if(++work > 8192 || tick_delta)
			throw EXCEPTION("Moving save chunk exceeded its capture budget or yielded: root=[root ? root.type : "null"] work=[work] tick_delta=[tick_delta] usage_delta=[usage_delta] total_usage=[current_usage] elapsed_ds=[elapsed_ds] admission_usage=[admission_usage] start_usage=[start_usage]")
	proc/reserve_bytes(count)
		reserved_bytes += count
		if(reserved_bytes > 1048576) throw EXCEPTION("Moving save chunk exceeds its byte reservation")
		check()
	proc/reserve_node()
		reserve_bytes(256)
		if(++nodes > 128) throw EXCEPTION("Moving save chunk exceeds its node bound")
		check()
	proc/reserve_edges(count)
		reserve_bytes(128 * count)
		edges += count
		if(edges > 2048) throw EXCEPTION("Moving save chunk exceeds its list-edge bound")
		check()

/map_storage/proc/record_save_capture_path(savefile/F, path)
	if(moving_save_chunk)
		moving_save_chunk.check()
		var/absolute = copytext(path, 1, 2) == "/" ? path : "[F.cd]/[path]"
		moving_save_chunk.paths += absolute

// Stream level saves hand each scratch segment to the helper as savefile text
// (level_stream.dm). Note the absolute path of every node whose value does not
// survive that text (persistence_stream_text_unsafe), so the writer rewrites
// those nodes natively after the text. Only scalars and the lists written raw
// or as envelopes reach here.
// Returns the value to write into the scratch savefile: the value itself, or
// null for a resource or appearance, whose savefile text (multi-line file
// data, saved objects) the helper's text parser does not take; the stashed
// value reaches the stream natively and replaces the placeholder.
/map_storage/proc/note_stream_native_value(savefile/F, path, value)
	if(!persistence_stream_text_unsafe(value)) return value
	saving_stream_native_paths[copytext(path, 1, 2) == "/" ? path : "[F.cd]/[path]"] = value
	if(istext(value) || isnum(value)) return value
	return null

// TRUE for a value, or a value inside a saved list, that BYOND savefile text
// does not carry exactly: text with a text macro such as \improper
// (interpolating a string strips its macro bytes, so the lengths differ), an
// infinite or NaN number (rendered as 1.#INF), and anything that is neither a
// scalar nor a list (icons, sounds, appearances), which the stream's own
// encoder sends as a native token or value file. Saved lists reach a level
// file as typed envelopes: "value" wraps one scalar, "scalars" holds flat key
// and value lists, and the reference kinds hold only ids, coordinates and
// type paths. Other lists are walked a few levels deep.
// ExportText cuts a string at 65,535 characters without an error.
#define PERSISTENCE_TEXT_EXPORT_LIMIT 65535

/proc/persistence_stream_text_unsafe(value, depth = 0)
	if(isnull(value) || ispath(value)) return FALSE
	if(istext(value)) return length("[value]") != length(value) || length(value) >= PERSISTENCE_TEXT_EXPORT_LIMIT
	if(isnum(value)) return value != value || value == 1.#INF || value == -1.#INF
	if(!islist(value)) return TRUE
	var/list/L = value
	switch(L["kind"])
		if("value")
			return persistence_stream_text_unsafe(L["value"], depth + 1)
		if("scalars")
			return persistence_scalars_text_unsafe(L["keys"]) || persistence_scalars_text_unsafe(L["values"])
		if("entry", "list", "turf", "area", "map", "zone")
			return FALSE
	if(depth > 3) return FALSE
	for(var/i = 1, i <= L.len, i++)
		var/key = L[i]
		if(persistence_stream_text_unsafe(key, depth + 1)) return TRUE
		if(!isnum(key) && !isnull(key) && persistence_stream_text_unsafe(L[key], depth + 1)) return TRUE
	return FALSE

// The flat key or value list of a "scalars" envelope: scalars only, checked
// in one loop.
/proc/persistence_scalars_text_unsafe(list/L)
	if(!islist(L)) return FALSE
	for(var/i = 1, i <= L.len, i++)
		var/item = L[i]
		if(istext(item))
			if(length("[item]") != length(item) || length(item) >= PERSISTENCE_TEXT_EXPORT_LIMIT) return TRUE
		else if(isnum(item))
			if(item != item || item == 1.#INF || item == -1.#INF) return TRUE
	return FALSE

// PERSISTENCE_CANDIDATE_READBACK keeps the file read-back for stream
// candidates (validate_world_save walks the published files).
/map_storage/proc/candidate_readback_required()
	var/datum/settings = ("config" in global.vars) ? global.vars["config"] : null
	return settings && ("persistence_candidate_readback" in settings.vars) && settings.vars["persistence_candidate_readback"]

// Structural summary of the level just written, from the objects still pinned
// in memory, for the candidate check of a stream save (validate_world_save
// reads it instead of walking the published file back, which cost about as
// much as writing the level). It proves what the read-back proved: every entry
// is a datum that is not an area, turf entries are placed on this level, every
// content edge joins a movable to its container, player ownership is valid and
// unique across levels, and roofs sit once on a turf of this level. The helper
// proved on publish that every entry and list the file references exists, and
// the next preflight on disk walks the values in full.
/map_storage/proc/record_candidate_level_structure(z, sparse_turf, area/sparse_area)
	if(!saving_candidate_structure) saving_candidate_structure = list("player_owners" = list())
	var/list/player_owners = saving_candidate_structure["player_owners"]
	var/roof_root = text2path("/obj/roof")
	var/human_root = text2path("/mob/living/human")
	var/list/roofs = list()
	var/list/roof_turfs = list()
	var/count = saving_reference_pins.len
	for(var/ref = 1, ref <= count, ref++)
		var/datum/A = saving_reference_pins[ref]
		// A null pin is an entry deleted after it was written: the collector
		// force-deletes a queued object the save still pins once its grace
		// period passes, and del() clears every reference to it. Its record
		// is already in the level file as captured, so it is not checked here.
		if(isnull(A))
			if(ref % 4096 == 0) save_work_check()
			continue
		if(!istype(A, /datum) || isarea(A)) throw EXCEPTION("Unsupported saved entry [ref] on z=[z]")
		if(isturf(A))
			var/turf/T = A
			if(T.z != z) throw EXCEPTION("Unplaced saved turf entry [ref] on z=[z]")
		else if(human_root && istype(A, human_root))
			var/owner = ("persistence_owner_ckey" in A.vars) ? A.vars["persistence_owner_ckey"] : null
			if(!isnull(owner))
				if(!persistence_owner_valid(owner) || player_owners[owner]) throw EXCEPTION("Invalid or duplicate saved player ownership")
				player_owners[owner] = TRUE
		else if(roof_root && istype(A, roof_root))
			// Roofs are found through their turf's contents, as the read-back does.
			var/parent = saving_content_owners["[ref]"]
			var/turf/T = parent ? saving_reference_pins[parent] : null
			if(!isturf(T)) continue
			if(T.z != z) throw EXCEPTION("Saved roof is not placed on its level")
			var/key = "[T.x],[T.y],[z]"
			if(roof_turfs[key]) throw EXCEPTION("Ambiguous or multiply placed saved roof")
			roof_turfs[key] = TRUE
			roofs += list(list("x" = T.x, "y" = T.y, "entry" = ref, "type" = A.type, "switch" = A.vars["switch_area"], "base" = A.vars["current_area_type"]))
		if(ref % 4096 == 0) save_work_check()
	for(var/key in saving_content_owners)
		var/child = text2num(key)
		var/parent = saving_content_owners[key]
		if(!isnum(child) || child < 1 || child > count || !isnum(parent) || parent < 1 || parent > count) throw EXCEPTION("Saved content edge leaves the level z=[z]")
		var/datum/child_entry = saving_reference_pins[child]
		if(!isnull(child_entry) && !istype(child_entry, /atom/movable)) throw EXCEPTION("Non-movable entry in saved contents on z=[z]")
	// A durable metadata entry on this level must sit under a saved turf
	// through content edges, as validate_durable_reachability proves on disk
	// for a load; the pinned objects answer it here without reading the
	// level back (that read cost about as much as writing the level).
	var/list/reachable = list()
	// Read through vars: serializer fixtures compile without the durable graph.
	var/datum/graph = durable_export
	var/list/nodes = (graph && ("nodes" in graph.vars)) ? graph.vars["nodes"] : null
	if(islist(nodes))
		var/screen_root = text2path("/obj/screen")
		var/hud_root = text2path("/datum/hud")
		var/scanned = 0
		for(var/list/node in nodes)
			if(++scanned % 4096 == 0) save_work_check()
			if(!islist(node) || node["kind"] != "entry" || node["z"] != z || !node["ref"]) continue
			var/cursor = node["ref"]
			var/steps = 0
			while(TRUE)
				var/datum/entry = (isnum(cursor) && cursor >= 1 && cursor <= count) ? saving_reference_pins[cursor] : null
				if(isturf(entry))
					var/turf/T = entry
					if(T.z != z || (sparse_turf && sparse_baseline_cell(T, sparse_turf, sparse_area))) throw EXCEPTION("Durable metadata references an unreachable world entry")
					break
				var/parent = saving_content_owners["[cursor]"]
				if(!isnum(parent) || parent < 1 || parent > count || ++steps > count) throw EXCEPTION("Durable metadata references an unreachable world entry")
				var/datum/owner = saving_reference_pins[parent]
				if((screen_root && istype(owner, screen_root)) || (hud_root && istype(owner, hud_root))) throw EXCEPTION("Durable metadata references an unreachable world entry")
				cursor = parent
			reachable["[node["ref"]]"] = TRUE
	saving_candidate_structure["[z]"] = list("entries" = count, "roofs" = roofs, "durable_reachable" = reachable)

/map_storage/proc/capture_moving_save_root(savefile/destination, list/record)
	var/mob/living/simple_animal/A = record["atom"]
	// Reserve tick headroom before allocating a stage or any root identities.
	// This wait is bounded; it never occurs inside the synchronous capture.
	var/datum/save_export_frame/parent_frame = saving_export_stack.len ? saving_export_stack[saving_export_stack.len] : null
	var/no_headroom = FALSE
	if(world.tick_usage >= 80)
		sleep(world.tick_lag)
		if(parent_frame)
			require_export_frame(parent_frame)
			if(!saving_export_stack.len || saving_export_stack[saving_export_stack.len] != parent_frame)
				throw EXCEPTION("Moving save caller changed while awaiting capture headroom")
		else if(saving_export_stack.len)
			throw EXCEPTION("Moving save caller appeared while awaiting capture headroom")
		// A saturated world can stay above the threshold after the bounded wait.
		// Failing the whole save for one animal blocked every Gaia save and
		// handover (2026-11-09, time dilation 128%), so the animal is declined
		// to the ordinary path below once its identity is rechecked.
		if(world.tick_usage >= 80)
			no_headroom = TRUE
	if(!A || record["atom"] != A || "\ref[A]" != record["identity"] || !moving_save_root_supported(A) || A.z != record["z"] || A.z != saving_z)
		if(A && record["atom"] == A) fail_save_on_animal(A, "changed while the save waited for headroom")
		throw EXCEPTION("Admitted moving save root changed containment, level or identity")
	// Admission ran when the save began; a level can take minutes to reach
	// this animal. If it has since picked up a reference to another movable
	// (a target, a herd mate, a held item), the chunk cannot capture it.
	// Repeat the side-effect-free closure walk and hand the animal back to
	// the ordinary path instead (Gaia, 2026-11-09). Nothing is allocated yet.
	// A wild animal the save leaves out (no player near its chunk, #5127) is
	// declined too: BuildVarDirectory below would write no entry for it, and
	// the refusal failed every Gaia save from 2026-11-13 23:05 until the
	// retries ran Dream Daemon out of memory. The ordinary path skips it.
	if(no_headroom || save_skips_wildlife(A) || !moving_save_root_closed(A))
		moving_save_roots -= record["identity"]
		return 0
	var/turf/origin = A.loc
	var/admission_usage = world.tick_usage
	var/savefile/staged = new_scratch_savefile()
	staged["/format_version"] << 3
	var/datum/moving_save_capture/chunk = new
	chunk.root = A
	chunk.admission_usage = admission_usage
	chunk.start_tick = world.time
	chunk.start_usage = world.tick_usage
	chunk.start_clock = world.timeofday
	moving_save_chunk = chunk
	var/ref
	var/root_type = A.type
	try
		ref = BuildVarDirectory(staged, A, 1)
		chunk.check()
		if(!ref || !A || A.loc != origin || !moving_save_root_supported(A)) throw EXCEPTION("Moving save root changed during capture: root=[root_type] [moving_save_root_change(A, ref, origin)]")
	catch(var/exception/error)
		moving_save_chunk = null
		// IDs, durable bindings and list aliases may already be reserved. Abort
		// the entire candidate: ordinary operation cleanup owns their release.
		// Keep this animal on the ordinary turf path from the next save on, so
		// the same root cannot refuse every later save.
		if(findtext("[error]", "capture budget")) moving_save_demoted[record["identity"]] = TRUE
		// A save hook can still add an outside reference after the recheck.
		if(findtext("[error]", "uncaptured external movable")) moving_save_demoted[record["identity"]] = TRUE
		// A save hook changed the root itself (Gaia, 2026-11-14, a sea animal
		// during a handover save): the same root must not refuse the next save.
		if(findtext("[error]", "root changed during capture")) moving_save_demoted[record["identity"]] = TRUE
		// An animal must never fail a save (Val, 2026-11-14). One that moved or
		// changed although its level is held still is deleted; either way
		// savemap() saves again at once without it on the moving path.
		var/changed = !A || A.gcDestroyed || A.loc != origin || findtext("[error]", "root changed during capture")
		if(A) fail_save_on_animal(A, "moving-save capture", changed)
		else save_animal_failure = "[root_type] (deleted during moving-save capture)"
		throw error
	moving_save_chunk = null
	if(chunk.overrun_usage || chunk.overrun_elapsed_ds)
		// The snapshot is consistent (same tick, within its logical bounds), so
		// keep it; only its cost was high. Defer this animal to the turf path
		// in later saves so a slow root does not keep costing a tick.
		moving_save_demoted[record["identity"]] = TRUE
		world.log << "Moving save chunk overran its tick share and was kept: root=[A.type] work=[chunk.work] usage_delta=[chunk.overrun_usage] elapsed_ds=[chunk.overrun_elapsed_ds] admission_usage=[chunk.admission_usage] start_usage=[chunk.start_usage]"
	record["origin"] = origin
	record["ref"] = ref
	if(saving_segments && destination == saving_segments.index) destination = saving_segments.current
	// The native in-memory savefile is detached. Copy only paths written by this
	// chunk, retaining typed envelopes and global per-level entry/list IDs.
	for(var/path in chunk.paths)
		var/value = staged[path]
		// Values noted while the chunk was staged are already stashed for the
		// stream; the staged placeholder (null) copies over as it is.
		if(saving_stream_native_paths) value = note_stream_native_value(destination, path, value)
		destination[path] << value
		save_work_check()
	return ref

// What changed on a root during its capture, for the refusal message: the
// first failed condition of capture_moving_save_root's final check.
/map_storage/proc/moving_save_root_change(mob/living/simple_animal/A, ref, turf/origin)
	if(!ref) return "reason=no entry written"
	if(!A) return "reason=deleted"
	if(A.loc != origin)
		var/atom/now = A.loc
		return "reason=moved from=[origin ? "[origin.x],[origin.y],[origin.z]" : "null"] to=[now ? "[now.type] [now.x],[now.y],[now.z]" : "null"]"
	if(!A.should_save) return "reason=should_save cleared"
	if(A.client) return "reason=client attached"
	if(A.contents.len) return "reason=contents gained ([A.contents.len], first [A.contents[1]:type])"
	for(var/ignored in ignore_types)
		if(istype(A, ignored)) return "reason=ignored type"
	#ifdef CIV13_SUBTILE_PULL_PAIRS
	if(subtile_pull_ownership.owners[A]) return "reason=pull pair"
	#endif
	for(var/key in list("corpse_decay_record", "pulling", "pulledby", "buckled", "npc_subtile_pulse", "ride", "rider", "control_object", "handcuffed", "legcuffed", "following_mob", "origin", "grab_list", "grabbed_by", "pinned", "friends"))
		if(!(key in A.vars)) continue
		var/value = A.vars[key]
		if(islist(value) ? length(value) : value) return "reason=field [key] set"
	return "reason=unknown"

// An animal must never be why a save fails (Val, 2026-11-14). When its capture
// fails, the animal is deleted (remove = FALSE leaves it to the caller's
// demotion off the moving path) and save_animal_failure tells savemap() to save again at once, so the
// attempt never reaches the host as a failure. Only uncontrolled simple
// animals: a player's mob is never deleted and its failure stays a failure.
/map_storage/var/tmp/save_animal_failure

/map_storage/proc/fail_save_on_animal(mob/living/simple_animal/A, where, remove = TRUE)
	if(!istype(A) || A.client || A.ckey) return FALSE
	save_animal_failure = "[A.type] ([where])"
	if(remove) delete_unheld_save_animal(A, where)
	return TRUE

// Deletes an animal that moved or changed while its level was held still
// (ecology_animal_frozen), after its capture failed.
/map_storage/proc/delete_unheld_save_animal(mob/living/simple_animal/A, where)
	if(!istype(A) || A.gcDestroyed || A.client || A.ckey) return FALSE
	var/turf/T = get_turf(A)
	var/line = "World save: deleted [A.type] at [T ? "[T.x],[T.y],[T.z]" : "nowhere"]: it moved while its level was being saved ([where])."
	world.log << line
	persistence_game_log(line)
	qdel(A)
	return TRUE

/map_storage/proc/moving_save_root_edge(atom/movable/A, atom/parent)
	var/identity = "\ref[A]"
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	var/list/human_root = human_save_roots[identity]
	if(human_root && human_root["mode"] == "spatial" && human_root["atom"] == A && human_root["identity"] == identity && human_root["ref"] && saving_reference_pins[human_root["ref"]] == A)
		return isturf(parent) && isturf(A.loc) && isturf(human_root["origin"]) && A.z == human_root["z"]
#endif
	var/list/record = moving_save_roots[identity]
	// A pre-capture wait can move the root away from the traversed turf.
	// add_export_content defers that edge to its frozen actual origin; never
	// use this allowance for a container or an unsupported ownership change.
	return record && record["atom"] == A && record["identity"] == identity && record["ref"] && saving_reference_pins[record["ref"]] == A && isturf(parent) && isturf(record["origin"]) && moving_save_root_supported(A) && A.z == record["z"]

// A completed child that later steps to another tile keeps its first captured
// edge (add_export_content). Accept that same edge when the step lands while
// the child's own fields were being written: a wandering mob or a sliding item
// that stays on a turf of this level is a consistent snapshot of its origin.
// Deletion, containment changes and level changes still refuse the capture.
/map_storage/proc/settled_child_relocation(atom/movable/A, atom/parent)
	if(!istype(A) || A.gcDestroyed || !isturf(parent) || !isturf(A.loc)) return FALSE
	if(A.z != saving_z || parent.z != saving_z) return FALSE
	var/identity = save_entry_identity(A)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	if(human_save_roots[identity]) return FALSE // Human roots own their saved origin.
#endif
	if(moving_save_roots[identity]) return FALSE // Roster roots use moving_save_root_edge.
	var/ref = saving_references[identity]
	return ref && saving_reference_pins[ref] == A

// The tile walk visits each turf once, so a mob outside the roster that steps
// from an unvisited tile onto a visited one is never reached. This includes
// players, who keep walking during a save. Once every turf of the level is
// captured, give each such mob exactly one physical parent: the tile where
// this sweep finds it. An entry alone is not a parent, because a saved field
// (or an earlier sweep member) can capture a mob by reference without placing
// it. Roster roots are attached by the roster drain.
/map_storage/proc/sweep_uncaptured_animals(savefile/F)
	var/list/registry = global.vars["mob_list"]
	if(!islist(registry)) return
	var/list/animals = registry.Copy()
	for(var/mob/living/A in animals)
		save_work_check()
		// Mobs captured here would otherwise all join the level's last segment.
		if(saving_segments) saving_segments.rotate_if_full()
		if(!A || A.gcDestroyed || A.z != saving_z || !isturf(A.loc)) continue
		save_passed_cell(F, A.loc)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if(ishuman(A)) continue // The human roster drain owns every human edge.
#endif
		var/identity = save_entry_identity(A)
		// A record whose animal was hard-deleted can share A's reused \ref;
		// only A's own roster record hands it to the roster drain.
		var/list/roster_record = moving_save_roots[identity]
		if(roster_record && roster_record["atom"] == A) continue
		var/ref = saving_references[identity]
		if(ref && saving_reference_pins[ref] == A && saving_content_owners["[ref]"]) continue
		var/turf/origin = A.loc
		var/parent_ref = saving_references[save_entry_identity(origin)]
		if(!parent_ref || saving_reference_pins[parent_ref] != origin) continue
		if(!ref || saving_reference_pins[ref] != A)
			ref = BuildVarDirectory(F, A, 1, TRUE)
			if(!ref) continue // Omitted, unsaved, or already captured on another level.
			// Capture yields. Apply the traversal's post-child rule: only a
			// step to another tile of this level keeps the captured origin.
			if(!A || A.gcDestroyed || !isturf(A.loc) || A.z != saving_z || saving_reference_pins[ref] != A)
				if(A) fail_save_on_animal(A, "uncaptured animal sweep")
				throw EXCEPTION("Swept mob moved or disappeared during capture")
			if(saving_reference_pins[parent_ref] != origin)
				throw EXCEPTION("Uncaptured mob origin turf was replaced")
		var/key = "[ref]"
		if(saving_content_owners[key]) continue
		// A segmented level appends to the segment holding the origin turf.
		var/savefile/level_file = F
		F = level_entry_file(level_file, parent_ref)
		var/path = "[entry_path(F, parent_ref)]/content"
		var/list/chunks = F[path]
		if(!islist(chunks)) throw EXCEPTION("Uncaptured mob origin has no version-3 contents")
		chunks += list2params(list(key))
		F[path] << chunks
		F = level_file
		saving_content_owners[key] = parent_ref

/map_storage/proc/drain_moving_save_roster(savefile/F)
	// A root declined at capture leaves the roster; walk a copy.
	for(var/identity in moving_save_roots.Copy())
		var/list/record = moving_save_roots[identity]
		if(record["z"] != saving_z) continue
		var/mob/living/simple_animal/A = record["atom"]
		var/ref = record["ref"]
		// An uncaptured member that was deleted during the save has no state
		// left to persist; omitting it matches the live world.
		if(!ref && (!A || A.gcDestroyed)) continue
		if(!A || "\ref[A]" != identity || !moving_save_root_supported(A) || A.z != saving_z)
			// Not captured yet: nothing is reserved for it, so it leaves the
			// roster and the straggler sweep saves it like any other animal
			// instead of failing the save (Val, 2026-11-14).
			if(!ref)
				moving_save_roots -= identity
				continue
			if(A && record["atom"] == A) fail_save_on_animal(A, "moving-save roster")
			else if(!A || A.gcDestroyed) save_animal_failure = "a moving-save root deleted during the save (moving-save roster)"
			throw EXCEPTION("Moving save roster member disappeared or changed ownership")
		if(save_passed_cell(F, A.loc)) ref = record["ref"]
		if(!ref)
			ref = capture_moving_save_root(F, record)
			// Declined: no longer a roster root. The straggler sweep below
			// saves it on its tile like any other uncaptured animal.
			if(!ref) continue
		// Replay yields too: match the ordinary traversal post-capture refusal.
		if(!A || record["atom"] != A || "\ref[A]" != identity || !moving_save_root_supported(A) || A.z != saving_z)
			if(A && record["atom"] == A) fail_save_on_animal(A, "moving-save replay")
			else if(!A || A.gcDestroyed) save_animal_failure = "a moving-save root deleted during the save (moving-save replay)"
			throw EXCEPTION("Moving save roster member changed during chunk replay")
		var/turf/origin = record["origin"]
		var/parent_ref = origin ? saving_references[origin] : null
		if(!parent_ref || saving_reference_pins[parent_ref] != origin)
			throw EXCEPTION("Moving save origin turf was replaced or not captured")
		var/key = "[ref]"
		var/owner = saving_content_owners[key]
		if(owner && owner != parent_ref) throw EXCEPTION("Moving save root has conflicting saved owners")
		if(!owner)
			// A segmented level appends to the segment holding the origin turf.
			var/savefile/level_file = F
			F = level_entry_file(level_file, parent_ref)
			var/path = "[entry_path(F, parent_ref)]/content"
			var/list/chunks = F[path]
			if(!islist(chunks)) throw EXCEPTION("Moving save origin has no version-3 contents")
			chunks += list2params(list(key))
			F[path] << chunks
			F = level_file
			saving_content_owners[key] = parent_ref
		// Roster members would otherwise all join the level's last segment
		// (rotation yields; the check below covers it).
		if(saving_segments) saving_segments.rotate_if_full()
		save_work_check()
		// The work check can yield after attaching the saved edge. Keep the
		// existing strict roster invariant through that final checkpoint too.
		// Flag (and delete) a root that changed, ahead of the strict guard below.
		if(!A || A.gcDestroyed) save_animal_failure = "a moving-save root deleted during the save (moving-save drain checkpoint)"
		else if(record["atom"] == A && (!moving_save_root_supported(A) || A.z != saving_z)) fail_save_on_animal(A, "moving-save drain checkpoint")
		if(!A || record["atom"] != A || "\ref[A]" != identity || !moving_save_root_supported(A) || A.z != saving_z)
			throw EXCEPTION("Moving save roster member changed after drain checkpoint")

#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
// This opt-in source prototype has no production enablement. Its pre-marker
// gate deliberately refuses until encoded link and geometry checks exist.
/proc/human_spatial_link_fields()
	return list("buckled", "riding", "riding_mob", "using_drone", "control_object", "incorporeal_move", "pulledby", "using_object", "using_cannon", "football", "pulling", "driver", "driver_vehicle")

/proc/human_spatial_slot_fields()
	return list("shoulder", "eyes", "l_hand", "r_hand", "back", "wear_mask", "handcuffed", "legcuffed", "wear_suit", "w_uniform", "shoes", "belt", "gloves", "head", "l_ear", "r_ear", "wear_id", "r_store", "l_store")

/map_storage/proc/human_saved_entry_fields(savefile/F, ref)
	if(!isnum(ref) || ref < 1 || ref != round(ref)) throw EXCEPTION("Human candidate entry identity is invalid")
	F.cd = "/"
	if(!("entries" in F.dir)) throw EXCEPTION("Human candidate entries are missing")
	F.cd = "/entries"
	var/shard = round((ref - 1) / 512)
	if(!("[shard]" in F.dir)) throw EXCEPTION("Human candidate entry shard is missing")
	F.cd = "/entries/[shard]"
	if(!("[ref]" in F.dir)) throw EXCEPTION("Human candidate entry is missing")
	F.cd = entry_path(F, ref)
	return F.dir.Copy()

/proc/human_candidate_scalar(value)
	if(!islist(value)) return persistence_saved_scalar(value) // value format 2
	var/list/envelope = value
	if(envelope["kind"] == "entry" && ("ref" in envelope) && isnum(envelope["ref"]) && envelope["ref"] == 0) return null
	if(envelope["kind"] != "value" || !("value" in envelope)) throw EXCEPTION("Human candidate field is not a scalar")
	return envelope["value"]

/datum/human_candidate_reference_budget
	should_save = FALSE
	var/work = 0
	var/list/seen = list()

// Traverse only known physical fields. Ordinary AI target fields are not
// treated as physical ownership. Unknown encodings and cross-level physical
// links are refused, not decoded into live objects.
/map_storage/proc/human_candidate_mentions(savefile/F, value, list/targets, datum/human_candidate_reference_budget/budget, depth = 0)
	if(!islist(value) && budget && persistence_default_scalar(value)) return FALSE // value format 2 raw scalar
	if(!islist(value) || !budget || ++budget.work > 10000 || depth > 32) throw EXCEPTION("Human reciprocal reference budget or envelope is invalid")
	var/list/envelope = value
	switch(envelope["kind"])
		if("entry")
			if(!("ref" in envelope) || !isnum(envelope["ref"]) || envelope["ref"] < 0 || envelope["ref"] != round(envelope["ref"])) throw EXCEPTION("Human reciprocal entry is invalid")
			return !!targets["[envelope["ref"]]"]
		if("level_link")
			throw EXCEPTION("Human reciprocal cross-level link is unsupported")
		if("list")
			var/id = envelope["ref"]
			if(!isnum(id) || id < 1 || id != round(id)) throw EXCEPTION("Human reciprocal list identity is invalid")
			if(budget.seen["[id]"]) return FALSE
			budget.seen["[id]"] = TRUE
			F.cd = "/"
			if(!("lists" in F.dir)) throw EXCEPTION("Human reciprocal list root is missing")
			F.cd = "/lists"
			if(!("[id]" in F.dir)) throw EXCEPTION("Human reciprocal list is missing")
			F.cd = "/lists/[id]"
			if(!("length" in F.dir))
				if(saved_scalar_list(F, id)) return FALSE // Scalars name no entries.
				throw EXCEPTION("Human reciprocal list length is missing")
			var/count = F["length"]
			if(!isnum(count) || count < 0 || count != round(count) || count > 4096) throw EXCEPTION("Human reciprocal list length is invalid")
			for(var/i = 1, i <= count, i++)
				F.cd = "/lists/[id]"
				if(!("[i]" in F.dir)) throw EXCEPTION("Human reciprocal list element is missing")
				F.cd = "/lists/[id]/[i]"
				if(!("key" in F.dir) || !("value" in F.dir)) throw EXCEPTION("Human reciprocal list edge is missing")
				var/key = F["key"]
				var/item = F["value"]
				if(human_candidate_mentions(F, key, targets, budget, depth + 1) || human_candidate_mentions(F, item, targets, budget, depth + 1)) return TRUE
			return FALSE
		if("value", "turf", "area", "zone", "map")
			return FALSE
	throw EXCEPTION("Human reciprocal value kind is unsupported")

/map_storage/proc/human_candidate_scalar_field(savefile/F, ref, key)
	var/list/fields = human_saved_entry_fields(F, ref)
	if(!(key in fields)) throw EXCEPTION("Human candidate required field is missing")
	return human_candidate_scalar(F[key])

/map_storage/proc/human_candidate_map_ref(savefile/F, z, y, x)
	F.cd = "/"
	if(!("map" in F.dir)) throw EXCEPTION("Human candidate map is missing")
	F.cd = "/map"
	if(!("[z]" in F.dir)) throw EXCEPTION("Human candidate level is missing")
	F.cd = "/map/[z]"
	if(!("[y]" in F.dir)) throw EXCEPTION("Human candidate row is missing")
	F.cd = "/map/[z]/[y]"
	if(!("[x]" in F.dir)) throw EXCEPTION("Human candidate cell is missing")
	return F["[x]"]

// Read historical exact-offset capsules for format validation only.
/map_storage/proc/human_candidate_read_position(savefile/F, ref)
	var/list/fields = human_saved_entry_fields(F, ref)
	if(!("human_subtile_position" in fields)) return null
	var/list/envelope = F["human_subtile_position"]
	if(!islist(envelope) || envelope["kind"] != "list" || !isnum(envelope["ref"]) || envelope["ref"] < 1 || envelope["ref"] != round(envelope["ref"])) throw EXCEPTION("Human saved position envelope is invalid")
	var/id = envelope["ref"]
	F.cd = "/"
	if(!("lists" in F.dir)) throw EXCEPTION("Human saved position lists are missing")
	F.cd = "/lists"
	if(!("[id]" in F.dir)) throw EXCEPTION("Human saved position list is missing")
	F.cd = "/lists/[id]"
	var/list/position = list()
	if(!("length" in F.dir))
		var/list/node = saved_scalar_list(F, id)
		if(!node || node["length"] != 5) throw EXCEPTION("Human saved position length is invalid")
		var/list/keys = node["keys"]
		var/list/values = node["values"]
		for(var/i = 1, i <= 5, i++)
			if(!(keys[i] in list("x", "y", "z", "sx", "sy")) || (keys[i] in position) || !isnum(values[i]) || values[i] != round(values[i])) throw EXCEPTION("Human saved position field is invalid")
			position[keys[i]] = values[i]
		return position
	if(F["length"] != 5) throw EXCEPTION("Human saved position length is invalid")
	for(var/i = 1, i <= 5, i++)
		F.cd = "/lists/[id]"
		if(!("[i]" in F.dir)) throw EXCEPTION("Human saved position entry is missing")
		F.cd = "/lists/[id]/[i]"
		if(!("key" in F.dir) || !("value" in F.dir)) throw EXCEPTION("Human saved position field is missing")
		var/key = human_candidate_scalar(F["key"])
		var/value = human_candidate_scalar(F["value"])
		if(!(key in list("x", "y", "z", "sx", "sy")) || (key in position) || !isnum(value) || value != round(value)) throw EXCEPTION("Human saved position field is invalid")
		position[key] = value
	if(position.len != 5) throw EXCEPTION("Human saved position is incomplete")
	return position

// Validate the captured tile and the saved unlinked state. Inventory and
// reciprocal-parent checks remain separate; no fractional footprint is saved.
/map_storage/proc/inspect_human_saved_tile_and_links(datum/persistence_world_operation/operation)
	if(!operation || !operation.current(src, "save")) throw EXCEPTION("Human tile inspection lost its operation")
	var/list/files = list()
	var/deadline = world.time + 1200
	for(var/datum/human_subtile_save_request/request in operation.human_spatial_requests)
		if(world.time >= deadline || !request || !request.encoded_origin_checked || !request.reciprocal_links_checked || !request.serialized || !operation.current(src, "save")) throw EXCEPTION("Human tile inspection lacks its saved origin or links")
		var/list/position = request.position
		var/z = request.saved_z
		var/savefile/F = files["[z]"]
		if(!F)
			if(!fexists("map_saves/[z].sav")) throw EXCEPTION("Human tile level is missing")
			F = new("map_saves/[z].sav")
			files["[z]"] = F
		var/list/fields = human_saved_entry_fields(F, request.saved_ref)
		if(!("type" in fields) || F["type"] != /mob/living/human || ("human_subtile_position" in fields) || ("human_subtile_restore_schema" in fields)) throw EXCEPTION("Human tile candidate contains movement state")
		for(var/key in human_spatial_link_fields())
			var/link = human_candidate_scalar_field(F, request.saved_ref, key)
			if(!isnull(link) && (!isnum(link) || link != 0)) throw EXCEPTION("Human saved physical link is unsupported")
		var/turf_ref = human_candidate_map_ref(F, z, position["y"], position["x"])
		var/list/turf_fields = human_saved_entry_fields(F, turf_ref)
		if(!("type" in turf_fields) || !ispath(F["type"], /turf) || !("content" in turf_fields)) throw EXCEPTION("Human saved tile is invalid")
		var/list/occupants = saved_content_refs(F["content"], 3)
		if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human tile inspection lost its owner")
		var/density = human_candidate_scalar_field(F, turf_ref, "density")
		if(!isnum(density) || density != 0) throw EXCEPTION("Human saved tile is dense")
		for(var/occupant_ref in occupants)
			var/list/occupant_fields = human_saved_entry_fields(F, text2num("[occupant_ref]"))
			if(!("type" in occupant_fields)) throw EXCEPTION("Human saved tile occupant is invalid")
			if(ispath(F["type"], /obj))
				var/occupant_density = human_candidate_scalar_field(F, text2num("[occupant_ref]"), "density")
				if(!isnum(occupant_density) || occupant_density != 0) throw EXCEPTION("Human saved tile has a dense object")
			if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human tile inspection exceeded its budget")
			save_work_check()
		request.encoded_anchor_checked = TRUE
		request.encoded_links_checked = TRUE
		save_work_check()
	if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human tile inspection exceeded its budget")
	return TRUE

// The admission-time account scan predates late enrollment. Check the actual
// encoded accounts across all captured modes and levels before publication.
/map_storage/proc/inspect_human_saved_owners(datum/persistence_world_operation/operation, generation)
	if(!operation || !operation.current(src, "save") || !islist(operation.human_roster_records)) throw EXCEPTION("Human saved-owner inspection lacks its operation")
	var/list/files = list()
	var/list/owners = list()
	var/deadline = world.time + 1200
	for(var/identity in operation.human_roster_records)
		var/list/record = operation.human_roster_records[identity]
		if(!record["ref"]) continue
		var/z = record["z"]
		if(!isnum(z) || z < 1 || z > world.maxz || z != round(z)) throw EXCEPTION("Human saved-owner level is invalid")
		var/savefile/F = files["[z]"]
		if(!F)
			if(!fexists("map_saves/[z].sav")) throw EXCEPTION("Human saved-owner level is missing")
			F = new("map_saves/[z].sav")
			if(F["/generation"] != generation || F["/format_version"] != 3) throw EXCEPTION("Human saved-owner generation is invalid")
			files["[z]"] = F
		var/list/fields = human_saved_entry_fields(F, record["ref"])
		if(!("type" in fields) || !ispath(F["type"], /mob/living/human)) throw EXCEPTION("Human saved-owner entry is invalid")
		validate_saved_player_owner(F, record["ref"], owners)
		if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human saved-owner inspection exceeded its budget")
		save_work_check()
	if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human saved-owner inspection exceeded its budget")
	return TRUE

/map_storage/proc/prepare_human_save_roster(datum/persistence_world_operation/operation)
	if(!operation || !operation.current(src, "save")) throw EXCEPTION("Human roster has no save owner")
	var/list/registry = operation.human_initial_roster
	if(!operation.human_roster_sealed || !islist(registry) || registry.len > 8192) throw EXCEPTION("Human save roster is unavailable or over budget")
	human_save_roots = list()
	var/list/copy = registry.Copy()
	for(var/i = 1, i <= copy.len, i++)
		var/mob/living/human/H = copy[i]
		if(!istype(H) || isDeleted(H)) continue
		var/identity = save_entry_identity(H)
		if(human_save_roots[identity]) throw EXCEPTION("Human save roster identity is duplicated")
		var/saveable = !!H.should_save
		if(saveable)
			for(var/ignored in ignore_types)
				if(istype(H, ignored)) throw EXCEPTION("Saveable human matches an ignored type")
		var/turf/roster_turf = human_save_containment_turf(H)
		if(saveable && !roster_turf) throw EXCEPTION("Human save roster has no valid containment turf")
		human_save_roots[identity] = list("atom" = H, "identity" = identity, "saveable" = saveable, "initial" = TRUE, "z" = roster_turf ? roster_turf.z : 0, "origin" = null, "request" = null, "ref" = 0, "mode" = null)
		save_work_check()
	operation.human_roster_records = human_save_roots

// Legacy containment, links and non-owned offsets keep the existing serializer.
// No movement is stopped to enroll a newly discovered spatial actor.
/proc/human_save_containment_turf(atom/start)
	// A contained atom has native z=0. Resolve only an intact, bounded chain;
	// do not run hooks, yield, or guess a level for missing/cyclic containment.
	var/atom/current = start
	var/list/seen = list()
	for(var/i = 1, i <= 64 && current, i++)
		if(isDeleted(current)) return null
		var/key = "\ref[current]"
		if(seen[key]) return null
		seen[key] = TRUE
		if(isturf(current))
			var/turf/T = current
			if(T.z < 1 || T.z > world.maxz || locate(T.x, T.y, T.z) != T) return null
			return T
		if(!istype(current, /atom/movable)) return null
		current = current.loc
	return null

/map_storage/proc/human_save_parent_captured(atom/parent, saved_z, parent_ref)
	if(!parent || !parent_ref || saving_references[save_entry_identity(parent)] != parent_ref || saving_reference_pins[parent_ref] != parent) return FALSE
	if(istype(parent, /atom/movable))
		var/list/captured = saving_world_movables[parent]
		if(!captured || captured["atom"] != parent || captured["z"] != saved_z || captured["ref"] != parent_ref) return FALSE
	return TRUE

/map_storage/proc/human_save_spatial_supported(mob/living/human/H)
	return H && !isDeleted(H) && H.type == /mob/living/human && H.should_save && H.human_subtile_shape() && H.human_subtile_unlinked() && !H.pulling && !subtile_pull_ownership.owners[H]

/map_storage/proc/classify_human_save_entry(mob/living/human/H, datum/persistence_world_operation/operation)
	if(!H || isDeleted(H) || !operation || !operation.current(src, "save") || !islist(operation.human_roster_records)) throw EXCEPTION("Human save entry lacks its operation")
	var/identity = save_entry_identity(H)
	var/list/record = human_save_roots[identity]
	if(!record)
		if(human_save_roots.len >= 8192) throw EXCEPTION("Human save membership exceeds its budget")
		record = list("atom" = H, "identity" = identity, "saveable" = !!H.should_save, "initial" = FALSE, "z" = 0, "origin" = null, "request" = null, "ref" = 0, "mode" = null)
		human_save_roots[identity] = record
	if(record["atom"] != H || record["identity"] != identity) throw EXCEPTION("Human save entry identity changed")
	if(record["mode"])
		if(record["z"] != saving_z) throw EXCEPTION("Human saved entry belongs to another level")
		return record
	var/turf/current_turf = human_save_containment_turf(H)
	if(!current_turf || current_turf.z != saving_z) throw EXCEPTION("Human save entry has no valid same-level containment turf")
	record["saveable"] = !!H.should_save
	record["z"] = current_turf.z
	if(!human_save_spatial_supported(H))
		if(H.human_subtile_pulse || H.human_subtile_transaction) throw EXCEPTION("Human legacy save needs an idle movement boundary")
		var/atom/legacy_parent = H.loc
		if(!istype(legacy_parent) || human_save_containment_turf(legacy_parent) != current_turf) throw EXCEPTION("Human legacy save has no valid parent")
		record["origin"] = legacy_parent
		record["origin_identity"] = save_entry_identity(legacy_parent)
		record["mode"] = "legacy"
		return record
	var/datum/human_subtile_save_request/request = H.request_human_subtile_save_position(operation)
	if(!request) throw EXCEPTION("Human spatial enrollment failed")
	var/deadline = world.time + 100
	while(!request.captured)
		if(!operation.current(src, "save") || !H || isDeleted(H) || request.actor != H || H.human_subtile_save_request != request || world.time >= deadline) throw EXCEPTION("Human spatial enrollment did not reach a boundary")
		sleep(world.tick_lag)
	if(!request.origin || request.origin.z != record["z"]) throw EXCEPTION("Human spatial enrollment changed level")
	record["origin"] = request.origin
	record["request"] = request
	record["mode"] = "spatial"
	return record

/map_storage/proc/capture_human_save_root(savefile/F, list/record)
	var/mob/living/human/H = record["atom"]
	var/datum/persistence_world_operation/operation = persistence_active_operation
	if(!H || isDeleted(H) || save_entry_identity(H) != record["identity"] || H.z != record["z"] || H.z != saving_z || !operation || !operation.current(src, "save"))
		throw EXCEPTION("Human save root changed before capture")
	var/datum/human_subtile_save_request/request = record["request"]
	if(!request || !request.captured || request.actor != H || request.operation != operation || H.human_subtile_save_request != request || !request.origin || request.origin != record["origin"] || request.origin.z != saving_z)
		throw EXCEPTION("Human save position was not captured by the spatial pass")
	return BuildVarDirectory(F, H, 1, FALSE, request)

/map_storage/proc/drain_human_save_roster(savefile/F, datum/persistence_world_operation/operation)
	for(var/identity in human_save_roots)
		var/list/record = human_save_roots[identity]
		if(!record["saveable"]) continue
		if(record["z"] != saving_z) continue
		var/mob/living/human/H = record["atom"]
		if(!operation.current(src, "save")) throw EXCEPTION("Human save roster lost its owner")
		var/ref = record["ref"]
		if(!ref)
			// An unseen body destroyed before any encoded reference need not be
			// invented in the rolling candidate.
			if(!H || isDeleted(H) || !H.should_save)
				var/datum/human_subtile_save_request/unneeded = record["request"]
				if(unneeded && !unneeded.serialized)
					operation.human_spatial_requests -= unneeded
					unneeded.release()
					record["request"] = null
					record["mode"] = null
				continue
			var/turf/current_turf = human_save_containment_turf(H)
			if(save_entry_identity(H) != identity || !current_turf || current_turf.z != saving_z) throw EXCEPTION("Human save roster changed level before drain")
			ref = BuildVarDirectory(F, H, 1)
			if(!ref) throw EXCEPTION("Human save roster entry could not be serialized")
		if(record["mode"] == "legacy")
			if(record["parent_attached"]) continue
			var/atom/parent = record["origin"]
			var/turf/parent_turf = human_save_containment_turf(parent)
			if(!parent || isDeleted(parent) || save_entry_identity(parent) != record["origin_identity"] || !parent_turf || parent_turf.z != record["z"]) throw EXCEPTION("Legacy human has no captured parent")
			var/legacy_parent_ref = saving_references[save_entry_identity(parent)]
			if(!human_save_parent_captured(parent, record["z"], legacy_parent_ref)) throw EXCEPTION("Legacy human parent was not captured")
			var/legacy_path = "[entry_path(F, legacy_parent_ref)]/content"
			var/list/legacy_chunks = F[legacy_path]
			if(!islist(legacy_chunks)) throw EXCEPTION("Legacy human parent cannot accept its saved body")
			var/legacy_key = "[ref]"
			var/legacy_owner = saving_content_owners[legacy_key]
			if(legacy_owner && legacy_owner != legacy_parent_ref) throw EXCEPTION("Legacy human has conflicting saved parents")
			if(!legacy_owner)
				legacy_chunks += list2params(list(legacy_key))
				F[legacy_path] << legacy_chunks
				saving_content_owners[legacy_key] = legacy_parent_ref
			record["saved_parent_ref"] = legacy_parent_ref
			record["parent_attached"] = TRUE
			save_work_check()
			continue
		if(record["mode"] != "spatial") throw EXCEPTION("Human save entry has no capture mode")
		var/datum/human_subtile_save_request/request = record["request"]
		var/list/position = request ? request.position : null
		if(!request || !request.serialized || request.saved_ref != ref || request.saved_z != saving_z || !islist(position))
			throw EXCEPTION("Human saved origin or entry was not captured")
		var/parent_ref = human_candidate_map_ref(F, saving_z, position["y"], position["x"])
		if(!isnum(parent_ref) || parent_ref < 1 || parent_ref != round(parent_ref)) throw EXCEPTION("Human saved origin is absent")
		var/key = "[ref]"
		var/owner = saving_content_owners[key]
		if(owner && owner != parent_ref) throw EXCEPTION("Human save root has conflicting spatial owners")
		if(!owner)
			var/path = "[entry_path(F, parent_ref)]/content"
			var/list/chunks = F[path]
			if(!islist(chunks)) throw EXCEPTION("Human saved origin has no version-3 contents")
			chunks += list2params(list(key))
			F[path] << chunks
			saving_content_owners[key] = parent_ref
		request.spatial_attached = TRUE
		save_work_check()

// Read only fields whose directory membership is proven. This checks the
// encoded anchor edge; geometry and reciprocal links are checked separately
// before the operation can seal its candidate-ownership proof.
/map_storage/proc/inspect_human_saved_origins(datum/persistence_world_operation/operation)
	if(!operation || !operation.current(src, "save")) throw EXCEPTION("Human saved-origin inspection lost its operation")
	var/list/files = list()
	for(var/datum/human_subtile_save_request/request in operation.human_spatial_requests)
		if(!request || request.operation != operation || !request.serialized || !request.spatial_attached || !request.saved_ref || !request.saved_z || !islist(request.position))
			throw EXCEPTION("Human saved-origin inspection lacks a completed entry")
		var/z = request.saved_z
		var/x = request.position["x"]
		var/y = request.position["y"]
		if(!isnum(x) || !isnum(y) || !isnum(z) || x != round(x) || y != round(y) || z != round(z) || request.position["z"] != z || x < 1 || x > world.maxx || y < 1 || y > world.maxy || z < 1 || z > world.maxz)
			throw EXCEPTION("Human saved-origin coordinates are invalid")
		var/savefile/F = files["[z]"]
		if(!F)
			if(!fexists("map_saves/[z].sav")) throw EXCEPTION("Human saved-origin level is missing")
			F = new("map_saves/[z].sav")
			F.cd = "/"
			if(!("format_version" in F.dir) || F["format_version"] != 3 || !("map" in F.dir)) throw EXCEPTION("Human saved-origin format is invalid")
			files["[z]"] = F
		F.cd = "/map"
		if(!("[z]" in F.dir)) throw EXCEPTION("Human saved-origin level is absent")
		F.cd = "/map/[z]"
		if(!("[y]" in F.dir)) throw EXCEPTION("Human saved-origin row is absent")
		F.cd = "/map/[z]/[y]"
		if(!("[x]" in F.dir)) throw EXCEPTION("Human saved-origin cell is absent")
		var/parent_ref = F["[x]"]
		if(!isnum(parent_ref) || parent_ref < 1 || parent_ref != round(parent_ref)) throw EXCEPTION("Human saved-origin reference is invalid")
		F.cd = "/"
		if(!("entries" in F.dir)) throw EXCEPTION("Human saved-origin entries are absent")
		F.cd = "/entries"
		var/shard = round((parent_ref - 1) / 512)
		if(!("[shard]" in F.dir)) throw EXCEPTION("Human saved-origin shard is absent")
		F.cd = "/entries/[shard]"
		if(!("[parent_ref]" in F.dir)) throw EXCEPTION("Human saved-origin entry is absent")
		F.cd = entry_path(F, parent_ref)
		if(!("type" in F.dir) || !("content" in F.dir) || !ispath(F["type"], /turf)) throw EXCEPTION("Human saved-origin entry is invalid")
		var/list/contents = saved_content_refs(F["content"], 3)
		if(!operation.current(src, "save")) throw EXCEPTION("Human saved-origin inspection lost ownership")
		var/matches = 0
		for(var/child in contents)
			if("[child]" == "[request.saved_ref]") matches++
		if(matches != 1) throw EXCEPTION("Human saved-origin edge is missing or duplicated")
		var/ref = request.saved_ref
		if(!isnum(ref) || ref < 1 || ref != round(ref)) throw EXCEPTION("Human saved entry reference is invalid")
		F.cd = "/entries"
		var/human_shard = round((ref - 1) / 512)
		if(!("[human_shard]" in F.dir)) throw EXCEPTION("Human saved entry shard is absent")
		F.cd = "/entries/[human_shard]"
		if(!("[ref]" in F.dir)) throw EXCEPTION("Human saved entry is absent")
		F.cd = entry_path(F, ref)
		if(!("type" in F.dir) || !ispath(F["type"], /mob/living/human)) throw EXCEPTION("Human saved entry has an invalid type")
		request.encoded_origin_checked = TRUE
	files = list()

// A partial candidate check: explicit saved slot references must name direct
// saved children with a unique saved parent. Missing fields, constructor hooks,
// reciprocal links and collision geometry need independent proofs.
/map_storage/proc/inspect_human_present_saved_slots(datum/persistence_world_operation/operation)
	if(!operation || !operation.current(src, "save")) throw EXCEPTION("Human slot inspection lost its operation")
	var/list/files = list()
	var/list/parents_by_level = list()
	var/list/targets_by_level = list()
	var/deadline = world.time + 1200
	var/edge_count = 0
	var/list/slot_names = human_spatial_slot_fields()
	var/list/physical_fields = list("buckled_mob", "buckled", "rider", "riding_mob", "pulledby", "pulling", "driver", "driver_vehicle", "ontop", "riders", "passengers", "occupants", "control_object", "using_cannon", "using_drone", "football")
	for(var/datum/human_subtile_save_request/target in operation.human_spatial_requests)
		if(!target || !target.encoded_origin_checked || !target.saved_ref) throw EXCEPTION("Human reciprocal target is unavailable")
		var/z_key = "[target.saved_z]"
		var/list/targets = targets_by_level[z_key]
		if(!targets)
			targets = list()
			targets_by_level[z_key] = targets
		targets["[target.saved_ref]"] = TRUE
	for(var/identity in operation.human_roster_records)
		var/list/human_record = operation.human_roster_records[identity]
		if(!human_record["ref"]) continue
		var/datum/human_subtile_save_request/request = human_record["request"]
		if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human slot inspection lost its owner or exceeded its budget")
		if(human_record["mode"] == "spatial")
			if(!request || !request.encoded_origin_checked || request.saved_ref != human_record["ref"]) throw EXCEPTION("Human slot inspection lacks a verified origin")
		else if(human_record["mode"] != "legacy" || !human_record["parent_attached"])
			throw EXCEPTION("Human slot inspection lacks its captured parent")
		var/human_ref = human_record["ref"]
		var/z_key = "[human_record["z"]]"
		var/list/level_targets = targets_by_level[z_key]
		var/savefile/F = files[z_key]
		var/list/parents = parents_by_level[z_key]
		if(!F)
			if(!fexists("map_saves/[z_key].sav")) throw EXCEPTION("Human slot level is missing")
			F = new("map_saves/[z_key].sav")
			F.cd = "/"
			if(!("format_version" in F.dir) || F["format_version"] != 3 || !("entries" in F.dir)) throw EXCEPTION("Human slot format is invalid")
			F.cd = "/entries"
			var/list/shards = F.dir.Copy()
			if(shards.len > 4096) throw EXCEPTION("Human slot shard budget exceeded")
			parents = list()
			for(var/shard in shards)
				var/shard_number = text2num("[shard]")
				if(!isnum(shard_number) || shard_number < 0 || shard_number != round(shard_number) || "[shard_number]" != "[shard]") throw EXCEPTION("Human slot shard identity is invalid")
				F.cd = "/entries/[shard]"
				var/list/entries = F.dir.Copy()
				if(entries.len > 512) throw EXCEPTION("Human slot entry shard exceeds its bound")
				for(var/ref in entries)
					var/number = text2num("[ref]")
					if(!isnum(number) || number < 1 || number != round(number) || "[number]" != "[ref]" || round((number - 1) / 512) != shard_number) throw EXCEPTION("Human slot entry identity is invalid")
					F.cd = entry_path(F, number)
					var/list/entry_fields = F.dir.Copy()
					if(!("type" in entry_fields)) throw EXCEPTION("Human reciprocal entry type is missing")
					var/entry_type = F["type"]
					if("content" in F.dir)
						var/list/raw_contents = F["content"]
						if(!islist(raw_contents) || raw_contents.len > 256) throw EXCEPTION("Human slot parent content budget exceeded")
						var/list/children = saved_content_refs(raw_contents, 3)
						edge_count += children.len
						if(edge_count > 1000000) throw EXCEPTION("Human slot edge budget exceeded")
						for(var/child in children)
							var/key = "[child]"
							if(parents[key]) throw EXCEPTION("Human slot candidate has duplicate saved parents")
							parents[key] = "[ref]"
					if(ispath(entry_type, /atom/movable) && level_targets && level_targets.len)
						var/list/fields_to_check = physical_fields
						if(ispath(entry_type, /obj/item/football)) fields_to_check = physical_fields + list("owner")
						for(var/key in fields_to_check)
							if(!(key in entry_fields)) continue
							F.cd = entry_path(F, number)
							var/datum/human_candidate_reference_budget/budget = new
							if(human_candidate_mentions(F, F[key], level_targets, budget)) throw EXCEPTION("Human saved reciprocal physical link is unsupported")
					if(world.time >= deadline || !operation.current(src, "save")) throw EXCEPTION("Human slot inspection lost ownership or exceeded its budget")
					save_work_check()
			files[z_key] = F
			parents_by_level[z_key] = parents
		if(human_record["mode"] == "legacy" && (!human_record["saved_parent_ref"] || parents["[human_ref]"] != "[human_record["saved_parent_ref"]]"))
			throw EXCEPTION("Legacy human saved parent does not match captured parent")
		F.cd = entry_path(F, human_ref)
		var/list/fields = F.dir.Copy()
		for(var/key in slot_names)
			if(!(key in fields)) throw EXCEPTION("Human saved slot field is missing")
			F.cd = entry_path(F, human_ref)
			var/list/value = F[key]
			if(isnull(value)) continue // value format 2 raw null
			if(!islist(value)) throw EXCEPTION("Human saved slot encoding is invalid")
			if(value["kind"] == "value" && isnull(value["value"])) continue
			if(value["kind"] != "entry" || !isnum(value["ref"]) || value["ref"] < 0 || value["ref"] != round(value["ref"]))
				throw EXCEPTION("Human saved slot reference is invalid")
			if(value["ref"] && parents["[value["ref"]]"] != "[human_ref]")
				throw EXCEPTION("Human saved slot does not match direct containment")
		if(!operation.current(src, "save")) throw EXCEPTION("Human slot inspection lost ownership")
		if(request)
			request.encoded_present_slots_checked = TRUE
			request.reciprocal_links_checked = TRUE
		else
			human_record["slots_checked"] = TRUE
	files = list()
#endif

// The fields a full entry of T would hold, when T can be a plain cell instead
// (sparse_plain_level, functions.dm): nothing inside it is saved and every
// field the entry would write is a scalar. Mirrors BuildVarDirectory's field
// rule, as sparse_turf_at_baseline does for the baseline.
/map_storage/proc/plain_cell_fields(turf/T)
	if(!T.should_save || T.persistence_export_frame || !istype(T.loc, /area)) return null
	for(var/atom/movable/M in T) // any storey: the save covers the whole tile
		if(M.loc != T || !M.should_save || (ismob(M) && save_skips_wildlife(M))) continue
		var/ignored = FALSE
		for(var/type in ignore_types)
			if(istype(M, type))
				ignored = TRUE
				break
		if(!ignored) return null
	var/list/fields = list()
	var/list/default_fields = T.persistence_field_allowlist()
	var/list/type_vars = persistence_type_vars(T)
	for(var/v in T.get_saved_vars())
		if(persistence_runtime_field(T, v)) continue
		switch(v)
			if("loc", "locs", "pixloc", "contents", "vars", "type", "parent_type", "x", "y", "z", "vis_locs", "client", "key", "ckey")
				continue
		if(!type_vars[v]) continue
		var/raw = T.vars[v]
		if(!persistence_default_scalar(raw)) return null
		if(default_fields && (v in default_fields) && raw == initial(T.vars[v])) continue
		// Type paths stay in full entries: save_to_map reads template fields
		// as one list, where a path it was not compiled with cannot be read.
		if(ispath(raw)) return null
		fields[v] = raw
	return fields

// Collects one level's plain cells as the save walks it, row by row.
/datum/plain_cell_writer
	var/map_storage/storage
	var/list/anchors
	var/list/templates = list()
	var/list/template_numbers = list()
	var/list/runs = list()
	var/run_template = -1
	var/run_length = 0
	var/plain_cells = 0

/datum/plain_cell_writer/New(map_storage/S, list/zone_anchors)
	storage = S
	anchors = zone_anchors

/datum/plain_cell_writer/proc/add(template)
	if(template == run_template)
		run_length++
		return
	if(run_length) runs += list(run_template, run_length)
	run_template = template
	run_length = 1

// The same template for a stretch of cells, one the writer already has.
/datum/plain_cell_writer/proc/add_run(template, length)
	add(template)
	run_length += length - 1
	if(template) plain_cells += length

/datum/plain_cell_writer/proc/add_turf(turf/T)
	var/list/fields = storage.plain_cell_fields(T)
	if(!fields) return FALSE
	var/area/zone_area = T.loc
	var/list/parts = list("[T.type]", "\ref[zone_area]")
	for(var/key in fields)
		var/value = fields[key]
		parts += "[key]=[isnull(value) ? "x" : isnum(value) ? "n[num2text(value, 12)]" : ispath(value) ? "p[value]" : "t[value]"]"
	var/key = jointext(parts, "|")
	var/number = template_numbers[key]
	if(!number)
		if(templates.len >= SPARSE_PLAIN_TEMPLATE_LIMIT) return FALSE
		templates += list(list("type" = T.type, "zone" = anchors ? storage.capture_zone_descriptor(zone_area) : null, "fields" = fields))
		number = templates.len
		template_numbers[key] = number
	var/list/template = templates[number]
	// A zone whose every cell is plain still needs an anchor for its area row.
	if(anchors && !anchors[template["zone"]]) anchors[template["zone"]] = list("x" = T.x, "y" = T.y, "z" = T.z)
	add(number)
	plain_cells++
	return TRUE

// A cell one of the level's later baselines knows: one number, whatever the
// first baseline had there.
/datum/plain_cell_writer/proc/add_later(turf/T, list/baselines)
	for(var/i = 2, i <= baselines.len, i++)
		var/datum/sparse_baseline/B = baselines[i]
		if(!B.untouched(T)) continue
		var/key = "[B.kind]"
		var/number = template_numbers[key]
		if(!number)
			if(templates.len >= SPARSE_PLAIN_TEMPLATE_LIMIT) return FALSE
			templates += list(list("type" = B.turf_type, "zone" = anchors ? storage.capture_zone_descriptor(B.area) : null, "fields" = list(), "baseline" = B))
			number = templates.len
			template_numbers[key] = number
		var/list/template = templates[number]
		if(anchors && !anchors[template["zone"]]) anchors[template["zone"]] = list("x" = T.x, "y" = T.y, "z" = T.z)
		add(number)
		plain_cells++
		return TRUE
	return FALSE

// Cells given a template that were saved in full after all, by their number.
/datum/plain_cell_writer/proc/forget(list/saved)
	if(!length(saved)) return
	var/list/dropped = list()
	for(var/cell in saved) dropped["[cell]"] = TRUE
	if(run_length) runs += list(run_template, run_length)
	var/list/before = runs
	runs = list()
	run_template = -1
	run_length = 0
	var/cell = 0
	for(var/i = 1, i <= before.len, i += 2)
		for(var/n = 1, n <= before[i + 1], n++)
			cell++
			if(before[i] && dropped["[cell]"])
				plain_cells--
				add(0)
			else add(before[i])

/datum/plain_cell_writer/proc/write(savefile/F, baseline)
	if(!plain_cells) return FALSE
	if(run_length) runs += list(run_template, run_length)
	run_length = 0
	F["/sparse/turf"] << SPARSE_PLAIN_MARKER
	F["/sparse/baseline"] << baseline
	F["/sparse/plain/count"] << templates.len
	for(var/i = 1, i <= templates.len, i++)
		var/list/template = templates[i]
		F["/sparse/plain/[i]/type"] << template["type"]
		F["/sparse/plain/[i]/zone"] << template["zone"]
		F["/sparse/plain/[i]/fields"] << template["fields"]
		var/datum/sparse_baseline/later = template["baseline"]
		if(later)
			F["/sparse/plain/[i]/baseline"] << later.kind
			if(!isnull(later.seed)) F["/sparse/plain/[i]/seed"] << later.seed
	F["/sparse/plain/runs"] << runs
	return TRUE
