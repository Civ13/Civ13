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

// Customs Extraction Survival: river crossings, warehouses, dormitories, and checkpoint exits.
/obj/map_metadata/extraction_survival/customs
	ID = MAP_EXTRACTION_CUSTOMS
	title = "Customs Extraction"
	description = "Industrial river corridor with warehouse yards, dormitories, and checkpoint exits. Fight scavengers and boss squads before closure."
	gamemode = "Customs Extraction"
	round_duration = 35 MINUTES

/obj/map_metadata/extraction_survival/customs/mission_z(level)
	return level == 1

/obj/map_metadata/extraction_survival/customs/round_briefing()
	return "Thirty-five-minute raid across the Customs river corridor and dormitories. Extract via Crossroads, ZB-1011, or the Dorms vehicle exit."

/datum/job/civilian/extraction_survival/customs
	title = "Customs Raider"
	allowed_maps = list(MAP_EXTRACTION_CUSTOMS)

// Woods Extraction Survival: forested sawmill, lumber camps, and long-range sightlines.
/obj/map_metadata/extraction_survival/woods
	ID = MAP_EXTRACTION_WOODS
	title = "Woods Extraction"
	description = "Forested timber reserve surrounding a central sawmill and convoy roads. Watch long sightlines and extract before dusk."
	gamemode = "Woods Extraction"
	round_duration = 40 MINUTES

/obj/map_metadata/extraction_survival/woods/mission_z(level)
	return level == 1

/obj/map_metadata/extraction_survival/woods/round_briefing()
	return "Forty-minute woodland raid around the sawmill. Extract at Outskirts, UN Roadblock, or the northern bridge vehicle exit."

/datum/job/civilian/extraction_survival/woods
	title = "Woods Raider"
	allowed_maps = list(MAP_EXTRACTION_WOODS)

// Reserve Extraction Survival: fortified depot, bunkers, helipad, and armored trainyard.
/obj/map_metadata/extraction_survival/reserve
	ID = MAP_EXTRACTION_RESERVE
	title = "Reserve Extraction"
	description = "Fortified military supply base with underground bunkers, a central helipad, and a guarded rail yard."
	gamemode = "Reserve Extraction"
	round_duration = 40 MINUTES

/obj/map_metadata/extraction_survival/reserve/mission_z(level)
	return level == 1

/obj/map_metadata/extraction_survival/reserve/round_briefing()
	return "Forty-minute depot raid. Catch the armored train, trigger the bunker hermetic exit, or slip out via the sewer manhole."

/datum/job/civilian/extraction_survival/reserve
	title = "Reserve Raider"
	allowed_maps = list(MAP_EXTRACTION_RESERVE)

// The Lab Extraction Survival: high-risk underground research facility with Raider squads.
/obj/map_metadata/extraction_survival/labs
	ID = MAP_EXTRACTION_LABS
	title = "The Lab Extraction"
	description = "Sealed underground research complex patrolled by heavily armed Raiders. High-tier medical, electronic, and weapon loot."
	gamemode = "The Lab Extraction"
	round_duration = 35 MINUTES

/obj/map_metadata/extraction_survival/labs/mission_z(level)
	return level == 1

/obj/map_metadata/extraction_survival/labs/round_briefing()
	return "Thirty-five-minute high-risk facility raid. Activate elevator or hangar gates and watch for Raider fireteams."

/datum/job/civilian/extraction_survival/labs
	title = "Lab Raider"
	allowed_maps = list(MAP_EXTRACTION_LABS)

/// Explicitly activates the staged surface loot service for this map when requested by a host or mode setup.
/obj/map_metadata/extraction_survival/proc/activate_surface_loot(allow_extended_pools = FALSE)
	if (!surface_service)
		surface_service = new(src)
	if (surface_service.locked || surface_service.discovery_locked)
		return FALSE
	surface_service.extended_pools = !!allow_extended_pools
	surface_service.enabled = TRUE
	return TRUE
