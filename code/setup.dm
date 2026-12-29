/// Runs world startup: creates the job controller and the other controllers and systems needed before the round, using the optional startup context.
/proc/setup_everything(datum/persistence_area_startup/startup)
	var/game_ready_hook = text2path("/proc/game_ready_startup_event")
	var/datum/startup_context = game_ready_hook ? call(game_ready_hook)("setup_context", startup) : null

	// job_master
	if (!job_master)
		job_master = new /datum/controller/occupations()
		job_master.SetupOccupations()
		job_master.occupations_fresh = TRUE
	//	job_master.LoadJobs("config/jobs.txt")
		admin_notice("<span class='danger'>Job setup complete.</span>", R_DEBUG)

	// ticklag

	world.tick_lag = config.Ticklag

	// objects (sticker registry initializes lazily on first sticker access)

	admin_notice("<span class='danger'>Initializing objects...</span>", R_DEBUG)
	if (world_init_movables)
		var/init_idx = 1
		while (init_idx <= world_init_movables.len)
			var/atom/movable/object = world_init_movables[init_idx++]
			if (object && !object.gcDestroyed)
				object.initialize()
		world_init_movables = null
	world_init_movables_done = TRUE

	admin_notice("<span class='danger'>Initializing areas...</span>", R_DEBUG)
#ifdef CIV13_ZONE_PERSISTENCE
	if(!startup) throw EXCEPTION("Initial area pass capability missing")
	startup.initialize_areas()
#else
	for (var/area/area in area_list)
		area.initialize()
#endif

	if (gateway_access_enabled())
		admin_notice("<span class='danger'>Initializing gateway verified-access snapshot...</span>", R_DEBUG)
		if (!reload_gateway_verified_access(TRUE))
			admin_notice("<span class='danger'>Gateway verified-access snapshot unavailable; protected grants are disabled.</span>", R_DEBUG)
	else
		admin_notice("<span class='danger'>Initializing approved list...</span>", R_DEBUG)
		if (!reload_verified_access_list("approved"))
			admin_notice("<span class='danger'>Failed to load approved list; prior membership and readiness retained.</span>", R_DEBUG)

		admin_notice("<span class='danger'>Initializing whitelist...</span>", R_DEBUG)
		if (!reload_verified_access_list("whitelist"))
			admin_notice("<span class='danger'>Failed to load whitelist; prior membership and readiness retained.</span>", R_DEBUG)
	watch_verified_access_lists() // picks up verifications made while the world runs

	admin_notice("<span class='danger'>Initializing factionlist...</span>", R_DEBUG)
	var/F6 = file("SQL/factionlist.txt")
	if (fexists(F6))
		var/list/flist_temp = file2list(F6,"\n")
		for (var/i in flist_temp)
			if (findtext(i, ";"))
				var/list/current = splittext(i, ";")
				switch (current[2])
					if ("Blue Faction")
						faction_list_blue += current[1]
					if ("Red Faction")
						faction_list_red += current[1]
					if ("Faction Organizer")
						faction_list_organizer += current[1]
	else
		admin_notice("<span class='danger'>Failed to load factionlist!</span>", R_DEBUG)
	
	admin_notice("<span class='danger'>Initializing ban list...</span>", R_DEBUG)
	if (load_bans())
	else
		admin_notice("<span class='danger'>Failed to load ban list!</span>", R_DEBUG)

	admin_notice("<span class='danger'>Initializing crafting recipes...</span>", R_DEBUG)
	sleep(-1)

	var/all_craft_lists = flist("config/crafting/")
	// The gateway hosts no play, so nobody crafts there: it skips the recipes to start sooner.
	if (region_gateway_here())
		all_craft_lists = list()

	for (var/i in all_craft_lists)
		// This directory also contains non-recipe configuration such as joinery.
		if (!findtext(i, "material_recipes"))
			continue
		var/safe_craft_filename = html_encode(replacetext(replacetext(i, "\n", "\\n"), ascii2text(13), "\\r"))
		var/current_list = "global"
		var/F3 = file("config/crafting/[i]")
		current_list = replacetext(i,"material_recipes_","")
		current_list = replacetext(current_list,".txt","")
		if (!fexists(F3))
			admin_notice("<span class='danger'>Failed to load crafting recipes from [safe_craft_filename]: file not found.</span>", R_DEBUG)
			continue
		// Match file2list's read/split behavior, but report read failures here.
		var/craftlist_text = file2text(F3)
		if (!istext(craftlist_text) || !length(craftlist_text))
			admin_notice("<span class='danger'>Failed to load crafting recipes from [safe_craft_filename]: empty or unreadable file.</span>", R_DEBUG)
			continue
		var/list/craftlist_temp = splittext(craftlist_text, "\n")
		var/craft_line = 0
		var/list/target_rows = null
		for (var/j in craftlist_temp)
			craft_line++
			if (findtext(j, "RECIPE: ") && !(findtext(j, "//")))
				var/tmpj = replacetext(j, "RECIPE: ", "")
				var/list/current = splittext(tmpj, ",")
				// Preserve registration/order, including legacy malformed comma rows.
				if (current.len > 1)
					if (!target_rows)
						target_rows = craftlist_lists[current_list]
						if (!target_rows)
							target_rows = list()
							craftlist_lists[current_list] = target_rows
					target_rows += list(current)
				if (current.len != 13)
					world.log << "Error! Crafting recipe file [safe_craft_filename], row [craft_line]: expected 13 fields, got [current.len]."

	admin_notice("<span class='danger'>Initializing dictionary...</span>", R_DEBUG)
	var/F4 = file("config/dictionary.txt")
	if (fexists(F4))
		var/list/dictionary_temp = file2list(F4,"\n")
		load_speech_dictionary(dictionary_temp)
	else
		admin_notice("<span class='danger'>Failed to load the dictionary!</span>", R_DEBUG)
	sleep(-1)
/////////////////PERSISTENCE STUFF/////////////////////
	/// An intended or incomplete startup restore must resolve before a notice.
	var/startup_round_pending = persistence_restart.startup_hold
/*	var/Fp = file("set_persistent.py")
	if (fexists(Fp))
		shell("sudo python3 /home/1713/rescue.py &")
		log_debug("Executing python3 command 'rescue.py'")
		shell("sudo python3 set_persistent.py")
		log_debug("Executing python3 command 'set_persistent.py'")
		spawn(150)
			map.persistence = TRUE
			map.research_active = FALSE
			if (!map.autoresearch)
				map.autoresearch = TRUE
				spawn(100)
					map.autoresearch_proc()
			map.autoresearch_mult = 0.006
			if (map.default_research < 19)
				map.default_research = 19
			map.gamemode = "Persistent (Auto-Research)"
			config.allow_vote_restart = FALSE
			to_chat(world, "<big><b>The current round has been set as a Persistent Round.</b></big>")
*/
	if (config.allowedgamemodes == "PERSISTENCE")
		map.persistence = TRUE
		map.apply_persistence_age_floor()
		map.start_book_research_world()
		map.research_active = FALSE
		if (!map.autoresearch && !map.book_research_enabled())
			map.autoresearch = TRUE
			spawn(100)
				map.autoresearch_proc()
		map.autoresearch_mult = 0.006
		if (map.default_research < 19)
			map.default_research = 19
		map.gamemode = map.book_research_enabled() ? "Persistent (Book Research)" : "Persistent (Auto-Research)"
		config.allow_vote_restart = FALSE
		map.persistent_world_begins()
		to_chat(world, "<big><b>The current round has been set as a Persistent Round.</b></big>")

		// Resume from the last completed save for this map, if any. The daily
		// save+reboot cycle (see start_persistence_loop()) relies on this to
		// carry the world across restarts.
		// A save interrupted by a crash left files without a marker; put the
		// completed generation from map_backups/ back before deciding.
		if (!persistence_restart.startup_hold && !fexists("map_saves/save_complete.txt"))
			try
				if (map_storage.recover_interrupted_save())
					admin_notice("<span class='danger'>An interrupted save was replaced by the last completed generation from map_backups/.</span>", R_DEBUG)
			catch(var/exception/recovery_error)
				world.log << "Interrupted-save recovery failed: [recovery_error]"
		if (!persistence_restart.startup_hold && fexists("map_saves/map.txt"))
			// Any existing save needs resolution, even if its header is unreadable
			// or for another map. Do not announce a provisional fresh identity.
			startup_round_pending = TRUE
			persistence_startup_recovery_status = "unresolved"
			var/saved_metadata_text
			try
				saved_metadata_text = file2text("map_saves/map.txt")
			catch
				world.log << "Saved map metadata could not be read; round announcement remains pending."
			var/list/saved_meta = istext(saved_metadata_text) ? splittext(saved_metadata_text, "\n") : list()
			if (saved_meta.len && saved_meta[1] == map.ID)
				if (fexists("map_saves/save_complete.txt"))
					startup_round_pending = TRUE
					persistence_startup_recovery_status = "pending"
					nextsave = world.realtime + persistence_idle_save_interval() // don't immediately resave what we are about to load
					var/datum/ready_ticket = game_ready_hook ? call(game_ready_hook)("reserve_restore", startup_context, null) : null
					spawn(5)
						persistence_await_setup()
						if (ticker)
							to_chat(world, "<big><b>Restoring the world from the last persistent save...</b></big>")
							try
								shared_records.refresh() // saved bodies ask whose they are (discord_adoption.dm)
								if(ticker.loadmap(null, null, ready_ticket)) announce_restored_round_once()
								else persistence_startup_recovery_status = "unresolved"
							catch(var/exception/automatic_load_error)
								if(game_ready_hook) call(game_ready_hook)("initialization_failed", startup_context)
								persistence_startup_recovery_status = "unresolved"
								throw automatic_load_error
						else
							persistence_startup_recovery_status = "unresolved"
				else
					startup_round_pending = TRUE
					admin_notice("<span class='danger'>A map save exists but has no completion marker (interrupted save?). Not auto-loading; restore map_saves/ from map_backups/ and use the Load Map verb if needed.</span>", R_DEBUG)
			else
				admin_notice("<span class='danger'>Found a map save for '[saved_meta.len ? saved_meta[1] : "unknown"]' but the current map is '[map.ID]'. Not auto-loading.</span>", R_DEBUG)
		else if (!persistence_restart.startup_hold && fexists("map_saves/save_complete.txt"))
			startup_round_pending = TRUE
			persistence_startup_recovery_status = "unresolved"
			admin_notice("<span class='danger'>A save completion marker exists without map metadata. Not auto-loading or announcing a round.</span>", R_DEBUG)

		// A fresh world on a fixed map: what stands now is what its saves leave out.
		// A load takes the same note itself, before it changes anything.
		if (!startup_round_pending)
			map_storage.record_authored_map_soon()

	// All constructors/configuration are initialized before importing. An intent
	// applies independently of the PERSISTENCE gamemode configuration above.
	if(persistence_restart.startup_hold)
		if(game_ready_hook) call(game_ready_hook)("reserve_restore", startup_context, persistence_restart)
		nextsave = 0 // the save loop counts a full interval from when the hold ends
		// A standby world holds until the host names the save (nomads_lifecycle standby_load),
		// doing the load's map clearing and turf work meanwhile (standby_prepare.dm).
		if(persistence_restart.standby)
			persistence_restart.standby_boot_ready = TRUE
			map_storage.prepare_standby_world()
		else
			spawn(5)
				persistence_await_setup()
				if(ticker && persistence_restart.resume_startup() && persistence_restart.players_ready)
					announce_restored_round_once()
	if(!startup_round_pending)
		announce_round_start_once()
		if(game_ready_hook) call(game_ready_hook)("fresh", startup_context, game_id)
	//////////////////////////////////////////////////////
	admin_notice("<span class='danger'>Initializations complete.</span>", R_DEBUG)
	sleep(-1)
