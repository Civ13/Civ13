// Factory Extraction Survival: upgrades maps/EFT/factory.dmm into a full
// Extraction Survival raid map while keeping legacy eft_factory.dm unchanged.

/obj/map_metadata/extraction_survival/factory
	ID = MAP_EXTRACTION_FACTORY
	title = "Factory Extraction"
	description = "Close-quarters extraction raid in Chemical Plant No. 16. Survive scavengers and rival raiders, grab parts and gear, and extract before closure."
	gamemode = "Factory Extraction"
	round_duration = 20 MINUTES

/obj/map_metadata/extraction_survival/factory/mission_z(level)
	return level == 1

/obj/map_metadata/extraction_survival/factory/round_briefing()
	return "Twenty-minute close-quarters raid at Chemical Plant No. 16. Extract or ship gear before closure."

/obj/map_metadata/extraction_survival/factory/hub_map_catalog()
	var/list/catalog = ..()
	catalog[MAP_EXTRACTION_FACTORY] = 0
	return catalog

/datum/job/civilian/extraction_survival/factory
	title = "Factory Raider"
	allowed_maps = list(MAP_EXTRACTION_FACTORY)

/// Explicitly activates the staged surface loot service for this map when requested by a host or mode setup.
/obj/map_metadata/extraction_survival/proc/activate_surface_loot(allow_extended_pools = FALSE)
	if (!surface_service)
		surface_service = new(src)
	if (surface_service.locked || surface_service.discovery_locked)
		return FALSE
	surface_service.extended_pools = !!allow_extended_pools
	surface_service.enabled = TRUE
	return TRUE
