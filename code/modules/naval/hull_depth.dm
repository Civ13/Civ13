// Physical foundering for a commissioned hull. The tiller and the actual
// fittings, cargo and occupants are moved; no parallel wreck inventory exists.

/datum/hull_ledger
	var/depth_disabled = FALSE
	var/tmp/depth_blocked = FALSE

/// Capsizes the hull in a storm, sinking it away from the wind. Returns FALSE if a save is in progress.
/datum/hull_ledger/proc/storm_capsize()
	if (depth_disabled || persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	var/obj/structure/hull_tiller/T = helm()
	var/turf/at = get_turf(T)
	return at && sink(turn(weather_wind_dir_at(at), 180))

// The pivot normally is the tiller, but a restored or concave hull can have
// its pivot off the decks. Sample an occupied XY cell instead of open water.
/// Returns the deck cell used to judge the hull's depth, the helm's tile if it is on the hull.
/datum/hull_ledger/proc/depth_reference_cell(datum/craft_body/built/B)
	var/turf/T = get_turf(helm())
	if (B.contains(T))
		return T
	for (var/turf/D in B.cells())
		return D
	return null

/// Steps a foundering hull: she floats again once pumped out, or goes down the water storeys with her water and holes. Returns FALSE if nothing happened.
/datum/hull_ledger/proc/step_hull_depth()
	if (dive_storey)
		return sea_step_sunk() // hull_sea_storeys.dm: she lies on the bottom of the water storeys
	if (!depth_disabled || !craft || persistence_save_active() || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	var/datum/craft_body/built/B = craft.body
	if (!istype(B) || !B.placed())
		return FALSE
	var/turf/at = depth_reference_cell(B)
	if (!at)
		return FALSE
	var/rising = !holes && fill() < 0.40
	if (rising && is_liquid_water(at))
		pressure_clear()
		depth_disabled = FALSE
		depth_blocked = FALSE
		craft.crew_message(SPAN_NOTICE("The [craft.name] floats again. Check the machinery before making way."))
		return TRUE
	// She goes down the water storeys (hull_sea_storeys.dm).
	if (!rising && sea_storey_founder())
		return TRUE
	if (!depth_blocked && is_liquid_water(at))
		craft.crew_message(SPAN_WARNING("The [craft.name] cannot go down here. She is waterlogged and cannot make way; patch and pump her out."))
	depth_blocked = TRUE
	return FALSE

/// Returns TRUE when T is the deck of a submarine down the water storeys (hull_sea_storeys.dm).
/proc/hull_depth_underwater(turf/T)
	return !!sea_dived_ledger_at(T)

/// Returns the sea zone of T, or 0 if it is not under the sea.
/proc/hull_depth_zone(turf/T)
	var/datum/hull_ledger/L = sea_dived_ledger_at(T) // hull_sea_storeys.dm
	return L ? sea_zone_for_storey(L.dive_storey) : 0

// A cover over submerged water doesn't make a surface ship a pressure hull.
/// Returns TRUE when T is the deck of a built hull that has sunk below the surface.
/proc/submerged_built_hull_deck(turf/T)
	if (!hull_depth_underwater(T))
		return FALSE
	var/datum/craft/C = craft_holding(T)
	return C && C.ledger && C.ledger.depth_disabled
