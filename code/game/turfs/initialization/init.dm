/// Hook for initialising turf T. Does nothing by default.
/datum/turf_initializer/proc/initialize(var/turf/T)
	return

/area
	var/datum/turf_initializer/turf_initializer = null

/// Initialises every turf in this area, running its turf initializer on each one.
/area/proc/initialize(datum/persistence_area_startup/startup)
#ifdef CIV13_ZONE_PERSISTENCE
	var/datum/persistence_area_registry_epoch/registry_epoch = persistence_area_epoch
	if(startup) startup.require_owner()
	else require_persistence_area_snapshot(registry_epoch)
#endif
	if (!turf_initializer)
		return
	for (var/turf/T in src)
#ifdef CIV13_ZONE_PERSISTENCE
		if(startup) startup.require_owner()
		else require_persistence_area_snapshot(registry_epoch)
#endif
		T.initialize()
#ifdef CIV13_ZONE_PERSISTENCE
		if(startup) startup.require_owner()
		else require_persistence_area_snapshot(registry_epoch)
#endif
		if (turf_initializer)
			turf_initializer.initialize(T)
#ifdef CIV13_ZONE_PERSISTENCE
			if(startup) startup.require_owner()
			else require_persistence_area_snapshot(registry_epoch)
#endif
