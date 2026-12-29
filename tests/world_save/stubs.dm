// Offline adapters: no game startup, players, network, SQL, or production files.
// The isolated serializer fixtures model an empty pull registry only. Any
// populated registry or invalid save owner is refused, never settled here.
#ifndef SPAN_WARNING
#define SPAN_WARNING(X) (X)
#endif
// Minimal fixtures use immediate del(), not the production garbage collector.
// Expose both retirement markers so the real loader's defensive gate compiles.
#ifndef QDELING
#define QDELING(X) (X.gc_destroyed)
#endif
#ifndef QDELETED
#define QDELETED(X) (!X || QDELING(X))
#endif
/datum/var/gcDestroyed = 0
/datum/var/gc_destroyed
// Empty by default; moving-save fixtures explicitly populate the shared list.
var/list/mob_list = list()
/datum/world_save_idle_pull_registry
	var/list/owners = list()
	proc/resolve_quiet(reason, datum/persistence_world_operation/operation)
		return reason == "save_admission" && operation && operation.current(operation.storage, "save") && !length(owners)
	proc/save_ready()
		return !length(owners)
var/global/datum/world_save_idle_pull_registry/subtile_pull_ownership = new
// Minimal serializer fixtures do not exercise wounds. Keep the loader's type
// contract declared, but fail closed if one is introduced into these probes.
// The --wounds full-source fixture tests actual constructor/state restoration.
/datum/wound/lost_limb
/datum/wound/lost_limb/proc/validate_restored_state()
	throw EXCEPTION("Lost-limb restoration requires the production wound fixture")

#ifndef BUILDING_MAX_Z
#define BUILDING_MAX_Z 32
#define BUILDING_EXTRA_LEVELS 15
#define BUILDING_MAX_LEVEL_CELLS 2000000
var/building_allocating_z = 0
/proc/building_base_maxz()
	return world.maxz
/proc/building_allocate_level(target_z, bootstrap = FALSE)
	return FALSE // Ordinary legacy fixtures never expand a level.
#endif
// Practice rooms (code/modules/1713/practice_rooms.dm) never exist in fixtures.
// No one is shape-changed in a fixture (code/modules/divine/heteromorph_form.dm).
/proc/heteromorph_return_all(reason)
	return 0
// No worship feeds a reserve in a fixture (code/modules/divine/divine_favour.dm).
/proc/divine_reserve_flush()
	return

// Old-save refusal of a map that cut its retired levels (retired_level_cut.dm); the fixture maps cut none.
/proc/retired_level_cut_dimension_check(list/R)
	return

#ifndef PRACTICE_ROOM_WIDTH
var/practice_room_z = 0
/proc/practice_rooms_close_for_save()
	return TRUE
/datum/world_z_budget/proc/practice_admitted(target_z)
	return FALSE
// Nor is a fixture ever a tutorial region (code/modules/1713/tutorial_region.dm).
/proc/tutorial_region_here()
	return FALSE
#endif
var/TimeOfGame = 0
// Declared with the save vote in code/datums/vote.dm, which fixtures omit.
var/last_persistence_save_time = 0
// Ordinary serializer probes do not execute reboot effects. Transaction tests
// compile the complete production state machine with their own adapters.
var/datum/persistence_restart_transaction/persistence_restart = new
/datum/persistence_restart_transaction
	var/startup_hold = FALSE
	var/standby = FALSE
	var/busy = FALSE
	var/import_started = FALSE
	var/expected_generation
/datum/persistence_restart_transaction/proc/current_identity()
	return list()
/datum/persistence_restart_transaction/proc/matches(list/A, list/B)
	return FALSE
/datum/persistence_restart_transaction/proc/exists()
	return FALSE
var/obj/map_metadata/map
// ClearMap preserves the production view singleton; focused probes have none.
var/mob/dview_mob
var/list/errors = list()
var/list/clients = list()
// Minimal serializer worlds have no roof/season workers. Reject use of those
// unsupported effects instead of pretending to establish their native behavior.
var/list/area_list = list()
/area/caribbean/roofed
	New()
		throw EXCEPTION("Roof topology requires the production roof fixture")
var/game_id = "fixture-round"
var/round_start_time = 0
var/round_elapsed_offset = 0
var/roundstart_time = 0
var/next_duration_update = 0
var/next_duration_update_days = 0
var/last_roundduration2text = 0
var/last_roundduration2text_days = 0
var/datum/controller/gameticker/ticker
// Ordinary serializer fixtures exclude occupations. Round-state mode opts out
// and supplies extracted production job-limit logic instead.
#ifndef WORLD_SAVE_JOB_ADAPTER
var/datum/world_save_fixture_jobs/job_master = new
/datum/world_save_fixture_jobs/proc/initialize_position_limits()
	return
#endif
var/datum/fixture_processes/processes = new
/datum/fixture_processes
	var/datum/fixture_ticker_process/ticker = new
	// Isolated serializer worlds never start the lag monitor. Keep its
	// optional slot declared for production load admission's null guard.
	var/datum/fixture_time_track_process/time_track
/datum/fixture_time_track_process/proc/ignore_load_dilation()
	throw EXCEPTION("Lag monitoring requires the production time-track process")
/datum/fixture_ticker_process
	var/playtime_elapsed = 0
// Production applies restored daylight in the lighting module; fixtures have no overlays.
/proc/apply_restored_lighting()
	return FALSE
#ifndef WORLD_SAVE_MUSIC_ADAPTER
/proc/TOD_loop()
	return
/proc/stop_lobby_music()
	return
#endif
/proc/trim(value)
	var/list/lines = splittext(value, "\n")
	return lines[1]
// Standalone storage fixtures have no gateway or browser picker. The
// dedicated character-return fixture supplies an adapted real predicate.
#ifndef CHARACTER_RETURN_GATEWAY_FIXTURE
/client/var/gateway_expected_slot = 0
/proc/region_gateway_expected_slot_ok(client/C)
	return !C || !C.gateway_expected_slot
/client/proc/open_character_sleep_picker()
	return
#endif

/client/proc/quickBan_isbanned(kind)
	return FALSE
// The raw-key form used by client/New, including web guests.
/proc/IsGuestKey(key)
	if(findtext(key, "Guest-", TRUE, 7) != TRUE) return FALSE
	var/start = copytext(key, 7, 8) == "W" ? 8 : 7
	for(var/i = start, i <= length(key), i++)
		var/character = text2ascii(key, i)
		if(character < 48 || character > 57) return FALSE
	return TRUE
/proc/get_turf(atom/A)
	while(A && !isturf(A))
		A = A.loc
	return A
var/delete_failure_path = null
var/list/mutate_on_tick = null
/proc/fixture_tick_check()
	if(mutate_on_tick)
		mutate_on_tick.Cut()
		mutate_on_tick = null
	return world.tick_usage > 80 ? stoplag() : 0
/proc/delete_file_adapter(path)
	if("[path]" == delete_failure_path)
		return 0
	return fdel(path)
/proc/to_chat(target, message)
	world.log << message
/proc/message_admins(message)
	errors += message
	world.log << message
/proc/qdel(datum/D)
	del(D)
/proc/ishuman(D)
	return istype(D, /mob/living/human)
/atom/movable/lighting_overlay
/atom/proc/update_light()
	// Focused serializer adapter; the lighting regression uses production lighting.
	return
/turf/proc/recalc_atom_opacity()
	return
// These relocatable serializer fixtures own clear ground, not generated snow.
// Production icon rebuilding needs snow assets/overlays; never substitute this
// adapter for snowfall acceptance. Reject snow state on both export and import.
/turf/var/weather_snow = 0
/turf/proc/snowfall_ground_icon()
	if(!isnum(weather_snow) || weather_snow != 0)
		throw EXCEPTION("Generated snow requires the production snowfall fixture")
	return
/turf/before_save()
	snowfall_ground_icon()
	return ..()
/turf/after_load()
	..()
	snowfall_ground_icon()

// The focused serializer fixture has no irrigation simulation or overlays.
// Keep the production scalar preflight and reset behavior for ordinary floors;
// active channels must use the full production trench fixture instead.
/turf/floor
	var/irrigation = FALSE
	var/flooded = FALSE
	var/salty = FALSE
	var/image/irrigation_overlay = null
	var/irrigation_save_version = 1

/turf/floor/proc/irrigation_prepare_load()
	if (irrigation_overlay)
		overlays -= irrigation_overlay
	irrigation_overlay = null
	irrigation = initial(irrigation)
	flooded = initial(flooded)
	salty = initial(salty)
	irrigation_save_version = initial(irrigation_save_version)

/proc/irrigation_saved_scalar(savefile/F, field, version)
	var/value = F[field]
	if (version == 2)
		if (!islist(value))
			throw EXCEPTION("Invalid irrigation scalar envelope")
		var/list/scalar = value
		if (scalar.len != 2 || scalar["kind"] != "value" || !("value" in scalar))
			throw EXCEPTION("Invalid irrigation scalar envelope")
		return scalar["value"]
	// Format 3 fields are envelopes, or raw scalars under value format 2.
	value = persistence_saved_scalar(value)
	if (islist(value))
		throw EXCEPTION("Invalid irrigation scalar envelope")
	return value

/proc/fixture_validate_saved_irrigation(savefile/F, version)
	var/list/fields = F.dir
	if (!fields.Find("irrigation_save_version"))
		// Old ordinary floors never reliably saved channel flags. Do not guess
		// freshwater or salinity from a name, artwork or the live destination.
		if (fields.Find("irrigation") || fields.Find("irrigation_overlay"))
			throw EXCEPTION("Unversioned irrigation entry requires explicit review")
		// Only legacy version-2 files can hold a named channel without flags; a
		// filled-in channel in a current save keeps its name and is not one.
		if (version == 2 && fields.Find("name"))
			var/saved_name = irrigation_saved_scalar(F, "name", version)
			if (list("irrigation channel", "flooded irrigation channel", "flooded saltwater irrigation channel").Find(saved_name))
				throw EXCEPTION("Legacy named irrigation channel has no durable state")
		return TRUE
	var/schema = irrigation_saved_scalar(F, "irrigation_save_version", version)
	if (!isnum(schema) || schema != 1)
		throw EXCEPTION("Unsupported irrigation entry version")
	for (var/field in list("irrigation", "flooded", "salty"))
		if (!fields.Find(field))
			throw EXCEPTION("Incomplete irrigation entry")
		var/value = irrigation_saved_scalar(F, field, version)
		if (!isnum(value) || (value != FALSE && value != TRUE))
			throw EXCEPTION("Invalid irrigation Boolean")
	var/active = irrigation_saved_scalar(F, "irrigation", version)
	var/wet = irrigation_saved_scalar(F, "flooded", version)
	var/salt = irrigation_saved_scalar(F, "salty", version)
	if (active != TRUE || (salt && !wet))
		throw EXCEPTION("Contradictory irrigation entry")
	return TRUE

/proc/validate_saved_irrigation(savefile/F, version)
	if (F.dir.Find("irrigation_save_version"))
		throw EXCEPTION("Irrigation channels require the production trench fixture")
	return fixture_validate_saved_irrigation(F, version)

/turf/var/tmp/lighting_reserved = FALSE
/turf/proc/activate_reserved_lighting()
	// Only ordinary turfs are supported by this serializer-only adapter.
	// Reserved lighting tests compile the real module without these stubs.
	if (lighting_reserved)
		CRASH("Reserved lighting requires the production lighting fixture")
	return
/atom/movable
	var/load_datums = FALSE
/obj
	var/datum/reagents/reagents
/datum/reagents
	var/my_atom
/obj/structure/wild
/obj/item
/obj/covers
/mob
	var/stat = FALSE // Production mob_defines.dm default; states from predefines.dm.
	var/real_name = null // Named in player_reclaim.dm's ownership log lines.
	var/inducedSSD = FALSE
	var/datum/hud/hud_used
	var/list/HUDneed = list()
	var/list/HUDinventory = list()
	var/list/HUDfrippery = list()
	var/list/HUDprocess = list()
	var/list/HUDtech = list()
	var/obj/screen/hands
	var/obj/screen/pullin
	var/obj/screen/purged
	var/obj/screen/i_select
	var/obj/screen/m_select
	var/obj/screen/zone_sel
/obj/screen
/datum/hud
// player_reclaim.dm logs a dead body giving up its claim; fixtures keep no game log.
/proc/log_game(text)
	return
// Reduced persistence fixtures contain no delegated character jobs.
var/datum/agent_control/agent_control = new
/datum/agent_control/proc/reclaim_inactive_slot(owner)
	return
// loading.dm notes a saved field the current code no longer has (code/world.dm).
/proc/log_world(text)
	world.log << text
/mob/new_player
	var/spawning = FALSE
/mob/new_player/proc/close_spawn_windows()
	return
// The legacy serializer/reclaim fixture does not enable bed return. Its dedicated
// offline suite projects bed_return.dm; these adapters are not bed acceptance.
/proc/persistence_bed_return_enabled()
	return FALSE
// Fixtures hold no players, so the per-level save freeze of
// restart_transaction.dm has nothing to hold or release.
/proc/persistence_freeze_level(z)
	return
/proc/persistence_release_level(z)
	return
/proc/persistence_release_all_levels()
	return
/map_storage/proc/prepare_character_return(mob/living/human/H)
	return TRUE
/map_storage/proc/finish_character_return(mob/living/human/H)
	return
/map_storage/proc/character_recovery_unready()
	return TRUE
/map_storage/proc/local_character_bodies(account)
	return list()
/map_storage/proc/return_player_eligible(mob/living/human/H, account)
	return FALSE
/mob/living/human
	var/scholar_life_id = null
	var/tmp/rejuvenate_calls = 0
/mob/living/human/proc/human_subtile_prepare_import(savefile/F)
	// This minimal fixture has no physical sub-tile movement implementation.
	if ("human_subtile_position" in F.dir)
		throw EXCEPTION("Sub-tile restoration requires the full-source human fixture")
	return
/mob/living/simple_animal/proc/npc_subtile_prepare_import(savefile/F)
	if ("npc_subtile_position" in F.dir)
		throw EXCEPTION("NPC sub-tile restoration requires the full-source fixture")
	return
/mob/living/human/proc/rejuvenate()
	rejuvenate_calls++
	stat = CONSCIOUS
/datum/controller/gameticker
	// Fixture saves model a running round; savemap refuses lobby/setup states.
	var/current_state = GAME_STATE_PLAYING
	var/finished = FALSE
	var/list/minds = list()
/datum/controller/gameticker/proc/collect_minds()
	return
/obj/map_metadata
	var/ID = "TEST"
	var/age = "test epoch"
	var/ordinal_age = 2
	var/default_research = 42
	var/autoresearch = 1
	var/autoresearch_mult = 2
	var/chad_mode = 0
	var/chad_mode_plus = 0
	var/gamemode = "test"
	var/persistence = FALSE
	var/research_active = FALSE
	var/resourceresearch = FALSE
	var/perschadplus = FALSE
	var/age1_done
	var/age2_done
	var/age3_done
	var/age4_done
	var/age5_done
	var/age6_done
	var/age7_done
	var/age8_done
	var/age9_done
	var/cut_retired_levels = 0
// Ordinary-map fixture only. Surface admission is tested by extraction probes;
// accidental activation here must fail instead of supplying synthetic success.
/obj/map_metadata/extraction_survival
	var/datum/extraction_surface_service/surface_service
/datum/extraction_surface_service
	var/world_inventory_complete = FALSE
	proc/begin_world_inventory(levels)
		throw EXCEPTION("Surface service outside ordinary world-save fixture")
	proc/feed_loaded_level(level, list/objects)
		throw EXCEPTION("Surface service outside ordinary world-save fixture")
	proc/discovery_fail()
		throw EXCEPTION("Surface service outside ordinary world-save fixture")
	proc/finish_world_inventory()
		throw EXCEPTION("Surface service outside ordinary world-save fixture")
/turf/proc/ChangeTurf(path, tell_universe, force_lighting_update)
	return new path(src)

// This legacy serializer fixture has no supported world metadata profile.
// Actual round-v2 integration is tested by run-durable-world.py instead.
/map_storage
	var/datum/durable_save_graph/durable_export
	var/datum/durable_save_graph/durable_import
	var/loading_z = 0
/datum/durable_save_graph/proc/bind_entry(datum/A, z, ref)
	return
/datum/durable_save_graph/proc/accept_entry(z, ref, datum/A)
	return
/datum/durable_save_graph/proc/finish_export()
	return null
/map_storage/proc/capture_durable_world()
	return null
/map_storage/proc/validate_durable_world(list/state, generation)
	throw EXCEPTION("Unsupported fixture metadata profile")
#ifndef WORLD_SAVE_REAL_DURABLE_IDLE
// Serializer-only fixtures omit metadata transitions, like suspension below.
// The operation probe opts out and includes the production predicate instead.
/map_storage/proc/require_durable_world_idle()
	return
#endif
/map_storage/proc/suspend_durable_world()
	return
/map_storage/proc/restore_durable_world()
	return
/map_storage/proc/release_durable_world()
	durable_export = null
	durable_import = null
	loading_z = 0

// Disabled renderer coverage is runtime-only; minimal serializer fixtures have none.
/atom/movable/lighting_fullbright
/turf/proc/sync_fullbright_coverage()
	return

// These serializer-only worlds cannot import topology. Full-source prepared
// zone fixtures compile the production implementation instead.
/area/var/tmp/persistence_zone_id
/map_storage
	var/list/validated_zone_state
	var/list/validated_zones = list()
	var/list/restored_zones = list()
/map_storage/proc/clear_saved_zones()
	validated_zone_state = null
/map_storage/proc/saved_zone_id(x, y, z)
	return null
/map_storage/proc/capture_zone_topology(yielding = TRUE)
	return null
/map_storage/proc/prepare_saved_zones(list/state, generation)
	if(islist(state) && state["schema"] == 2) throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/prepare_zone_roof(savefile/F, x, y, z, child, type)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/restore_zone_topology()
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/restore_zone_spawns()
	return

/obj/map_metadata/proc/uses_durable_metadata()
	return FALSE
// Faction seats (code/modules/persistence/durable_faction_seats.dm) are outside these fixtures.
/obj/map_metadata/proc/release_unsaved_faction_seats()
	return 0
// Book research and the auto-research clock live outside these fixtures.
/obj/map_metadata/proc/book_research_enabled()
	return FALSE
/obj/map_metadata/proc/autoresearch_proc()
	return
/obj/map_metadata/proc/note_research_era()
	return
/datum/persistence_world_operation/var/datum/persistence_zone_restore/zone_restore
/datum/persistence_zone_restore
	var/clearing_old_world = FALSE
/map_storage
	var/list/zone_export_state
	var/zone_export_generation
	var/list/zone_candidate_validation
/map_storage/proc/clear_zone_export()
	return
/map_storage/proc/begin_zone_export(generation)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/finalize_zone_export(list/state)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/capture_zone_turf(savefile/F, datum/save_export_frame/frame)
	return
/map_storage/proc/capture_zone_cell(savefile/F, turf/T, entry)
	return
/map_storage/proc/encode_zone_reference(area/A)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/capture_zone_descriptor(area/A)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/validate_zone_reference(id, type)
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/begin_zone_restore(datum/persistence_world_operation/operation)
	// Legacy fixtures have null state; all topology or malformed values stay held.
	if(isnull(validated_zone_state)) return
	throw EXCEPTION("Topology needs the full-source fixture")
/map_storage/proc/validate_captured_world_save(list/candidate)
	throw EXCEPTION("Topology needs the full-source fixture")

/proc/invalidate_persistence_area_snapshots()
	return

// This persistence fixture does not include the rock-storey system.
// The full-source storey_rock_save probe tests actual face regeneration.
/proc/buried_sites_restore()
	return 0

/proc/rock_faces_restore_all()
	return 0
// The saver records the storey each movable was written on (code/modules/multiz/loft_storeys.dm); fixtures have no storeys.
/proc/storey_of(atom/A)
	return 0
// Lazy references (core/core/datums/lazy_ref.dm): the loader registers each restored
// entry. Fixtures that stage the real lazy_ref.dm define LAZY_REFS_INCLUDED.
#ifndef LAZY_REFS_INCLUDED
/atom/movable/var/persistent_id = null
/proc/lazy_ref_note_restored(datum/D)
	return
/proc/lazy_ref_settle_waiting(guess = TRUE)
	return
// The save guard (core/core/datums/lazy_fields.dm): without it a cross-level field saves as null.
/datum/lazy_ref
	var/last_x = 0
	var/last_y = 0
	var/last_z = 0
	var/last_storey = 0
/proc/lazy_ref_guard(datum/owner, field, value)
	return null
/proc/lazy_ref_guard_restore_fields(datum/D, list/fields)
	return
// No fixture type has a lazy field.
/proc/lazy_fields_of(datum/D)
	return list()
/proc/lazy_field_saved_raw(datum/D, field, list/saved_fields)
	return FALSE
/datum/proc/set_lazy_field(field, value)
	return
/proc/lazy_fields_adopt(datum/D, list/fields)
	return
/datum/lazy_ref_report_stub/proc/flush()
	return
/proc/lazy_ref_report()
	var/static/datum/lazy_ref_report_stub/report = new
	return report
#endif
