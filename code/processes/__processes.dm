/// index of all processes
var/datum/process_list/processes = new

/datum/process_list

	// SSUtility members
	var/process/nanoUI/nanoUI = null
	var/process/scheduler/scheduler = null
	var/process/vote/vote = null
	var/process/time_track/time_track = null
	var/process/ping_track/ping_track = null
	var/process/client/client = null
	var/process/visibility/visibility = null

	// SSEnvironment members
	var/process/time_of_day/time_of_day = null
	var/process/time_of_day_change/time_of_day_change = null
	var/process/weather/weather = null
	var/process/snowfall_ground/snowfall_ground = null
	var/process/decal_decay/decal_decay = null
	var/process/object_wake/object_wake = null
	var/process/cleanable_piles/cleanable_piles = null
	var/process/mouse_nests/mouse_nests = null
	var/process/soil_recovery/soil_recovery = null
	var/process/self_cleaning/self_cleaning = null

	// SSGame members
	var/process/ticker/ticker = null
	var/process/gamemode/gamemode = null
	var/process/job_data/job_data = null
	var/process/mapswap/mapswap = null
	var/process/epochswap/epochswap = null
	var/process/map/map = null
	var/process/battle_report/battle_report = null

	// SSCombat members
	var/process/projectile/projectile = null
	var/process/throwing/throwing = null
	var/process/explosion/explosion = null

	// SSLife members
	var/process/mob/mob = null
	var/process/obj/obj = null
	var/process/dog/dog = null
	var/process/chemistry/chemistry = null

	// SSCleanup members
	var/process/abandoned_items/abandoned_items = null
	var/process/human_corpse_decay/human_corpse_decay = null
	var/process/seasonal_construction/seasonal_construction = null
	var/process/garbage/garbage = null
	var/process/python/python = null
	var/process/player_help/player_help = null

	// --- Standalone processes (run directly by the main scheduler) ---
	// (processes not yet migrated to a subsystem remain here)
	var/process/callproc/callproc = null
	var/process/submarine/submarine = null
	var/process/research_tree/research_tree = null

	// Lighting members are separate because they run too often
	var/process/lighting_sources/lighting_sources = null
	var/process/lighting_overlays/lighting_overlays = null

	// --- Internal tracking ---
	var/next_get_num_processes = -1
	var/last_num_processes = 0

/// Returns the number of processes in this list, cached for a short time.
/datum/process_list/proc/get_num_processes()
	if (world.time >= next_get_num_processes)
		. = 0
		for (var/varname in vars)
			if (istype(vars[varname], /process))
				++.
		last_num_processes = .
		next_get_num_processes = world.time + 50
	else
		return last_num_processes
/datum/process_list/var/process/civ_telecom/civ_telecom = null
/datum/process_list/var/process/civ_radio_relay/civ_radio_relay = null
/datum/process_list/var/process/civ_generation/civ_generation = null
