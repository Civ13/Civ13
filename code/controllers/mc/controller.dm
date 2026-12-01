/datum/controller
	var/name
	/// The object used for the clickable stat() button.
	var/obj/effect/statclick/statclick

/// Sets up the controller. Overridden by subtypes.
/datum/controller/proc/Initialize()

//cleanup actions
/// Shuts the controller down. Overridden by subtypes.
/datum/controller/proc/Shutdown()

///when we enter dmm_suite.load_map
/datum/controller/proc/StartLoadingMap()

///when we exit dmm_suite.load_map
/datum/controller/proc/StopLoadingMap()

/// Recovers the controller after a master controller restart. Overridden by subtypes.
/datum/controller/proc/Recover()

/// Adds the controller's line to the statistics panel. Overridden by subtypes.
/datum/controller/proc/stat_entry(msg)
