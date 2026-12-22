// Civ13's answers to the shared core (core/datums/hooks.dm), which asks the game through one datum.
/datum/core_hooks/civ13

// Set while globals initialise: map objects are made, and may be qdel()d, before /world/New().
var/global/civ13_core_hooks_set = civ13_core_hooks_choose()

/proc/civ13_core_hooks_choose()
	core_hook_type = /datum/core_hooks/civ13
	world_topic_router_type = /datum/world_topic_router/civ13
	host_countdown_type = /datum/host_countdown/civ13
	return TRUE

/datum/core_hooks/civ13/world_id()
	return game_id || "w"

/datum/core_hooks/civ13/log_core(message)
	log_game(message)

/datum/core_hooks/civ13/caught_error(exception/E, where)
	if (!istype(E))
		return ..()
	log_game("[where] failed; the error follows.")
	world.Error(E)

/datum/core_hooks/civ13/alert_staff(message)
	log_game(message)
	message_admins(html_encode(message))

// ---------------------------------------------------------------- saving

/datum/core_hooks/civ13/load_in_progress()
	return persistence_load_holds_life()

/datum/core_hooks/civ13/save_in_progress()
	return persistence_save_active()

// ---------------------------------------------------------------- destroying things (code/processes/garbage.dm)

/datum/core_hooks/civ13/qdel_destroy(datum/D, force)
	return garbage_destroy(D, force)

/datum/core_hooks/civ13/qdel_finish(datum/D, hint)
	garbage_finish(D, hint)

// ---------------------------------------------------------------- storeys (code/modules/multiz/loft_storeys.dm)

/datum/core_hooks/civ13/storeys_in_use()
	return length(loft_pieces) || aloft_any()

/datum/core_hooks/civ13/storey_of(atom/movable/A)
	return civ_storey_of(A)

/datum/core_hooks/civ13/storey_range(turf/T)
	var/low = 0
	var/high = 0
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L))
			low = min(low, L.storey)
			high = max(high, L.storey)
	return list(low, high)

// The floor of the upper storey is the barrier: a loft piece of storey s + 1 for s >= 0, the
// crawlspace piece itself (its floorboards) for s < 0.
/datum/core_hooks/civ13/storey_floor_between(turf/T, storey)
	return length(loft_pieces) && loft_at(T, storey >= 0 ? storey + 1 : storey) ? TRUE : FALSE

// Stairs belong to both ends, and a trapdoor over stairs is in reach of whoever stands on them (storey_trapdoors.dm).
/datum/core_hooks/civ13/storey_connector(atom/A, atom/other)
	return istype(A, /obj/structure/loft_stairs) || storey_trapdoor_reach(A, other)
