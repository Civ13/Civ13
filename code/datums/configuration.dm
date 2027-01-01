
/datum/configuration

	var/server_name = null				// server name (for world name / status)
	var/server_suffix = FALSE				// generate numeric suffix based on server port

	var/lobby_countdown = 90
	var/round_end_countdown = 90

	var/log_ooc = FALSE						// log OOC channel
	var/log_access = FALSE					// log login/logout
	var/log_say = FALSE						// log client say
	var/log_admin = FALSE					// log admin actions
	var/log_debug = TRUE					// log debug output
	var/log_game = FALSE					// log game events
	var/log_vote = FALSE					// log voting
	var/log_whisper = FALSE					// log client whisper
	var/log_emote = FALSE					// log emotes
	var/log_attack = FALSE					// log attack messages
	var/log_adminchat = FALSE				// log admin chat messages
	var/log_adminwarn = FALSE				// log warnings admins get about bomb construction and such
	var/log_hrefs = FALSE					// logs all links clicked in-game. Could be used for debugging and tracking down exploits
	var/admin_href_tokens_enforced = FALSE	// refuse admin links without a valid token; off until every link carries one (href_token.dm)
	var/log_runtimes = FALSE				// logs world.log to a file
	var/log_world_output = FALSE			// log world.log << messages
	var/allow_vote_restart = TRUE 			// allow votes to restart
	var/ert_admin_call_only = FALSE
	var/allow_vote_mode = TRUE				// allow votes to change mode
	var/allow_admin_jump = TRUE				// allows admin jumping
	var/allow_admin_spawning = TRUE			// allows admin item spawning
	var/allow_admin_rev = TRUE				// allows admin revives
	var/vote_delay = 6000					// minimum time between voting sessions (deciseconds, 10 minute default)
	var/vote_period = 600					// length of voting period (deciseconds, default 1 minute)
	var/vote_autogamemode_timeleft = 45 	// Length of time before round start when autogamemode vote is called (in seconds, default 45).
	var/vote_no_default = FALSE				// vote does not default to nochange/norestart (tbi)
	var/vote_no_dead = FALSE				// dead people can't vote (tbi)
//	var/enable_authentication = FALSE		// goon authentication
	var/objectives_disabled = FALSE 		//if objectives are disabled or not
	var/protect_roles_from_antagonist = FALSE// If security and such can be traitor/cult/other
	var/popup_admin_pm = FALSE				//adminPMs to non-admins show in a pop-up 'reply' window when set to 1.
	var/Ticklag = 0.9
	var/Tickcomp = FALSE
//	var/socket_talk	= FALSE					// use socket_talk to communicate with other processes
	var/list/modes = list()					// allowed modes
	var/list/probabilities = list()			// relative probability of each mode
	var/guest_jobban = TRUE
	var/useapprovedlist = FALSE
	var/use_job_whitelist =  FALSE
	var/show_mods = FALSE
	var/show_mentors = FALSE
	var/mods_can_tempban = FALSE
	var/mods_can_job_tempban = FALSE
	var/disable_fov = FALSE
	var/mod_tempban_max = 1440
	var/mod_job_tempban_max = 1440
	var/ToRban = FALSE
	var/automute_on = FALSE					//enables automuting/spam prevention

	var/guests_allowed = TRUE
	var/device_login = TRUE // players may have a computer remembered (code/modules/accounts/device_login.dm)
	var/debugparanoid = FALSE

	var/ssd_invisibility_timer = 10

	var/serverurl
	var/server
	var/banappeals
	var/wikiurl
	var/websiteurl
	var/donationurl
	var/rulesurl
	var/discordurl
	var/githuburl

	//game_options.txt configs

	var/health_threshold_softcrit = FALSE
	var/health_threshold_crit = -60
	var/health_threshold_dead = -80

	var/organ_health_multiplier = 0.75
	var/organ_regeneration_multiplier = 0.7
	var/organs_decay
	var/default_brain_health = 200

	///Paincrit knocks someone down once they hit 60 shock_stage, so by default make it so that close to 100 additional damage needs to be dealt,
	///so that it's similar to HALLOSS. Lowered it a bit since hitting paincrit takes much longer to wear off than a halloss stun.
	var/organ_damage_spillover_multiplier = 0.5

	var/bones_can_break = 1
	var/limbs_can_break = 1

	var/defib_timer = 8 // How long until someone can't be defibbed anymore, in minutes.
	var/defib_braindamage_timer = 2 // How long until someone will get brain damage when defibbed, in minutes. The closer to the end of the above timer, the more brain damage they get.

	var/no_click_cooldown = FALSE
	var/body_motion = BODY_MOTION_FULL // whole-body motion level (body_motion.dm)
	var/death_falls = TRUE // whether people fall and lie each in their own way (death_falls.dm)

	var/use_recursive_explosions //Defines whether the server uses recursive or circular explosions.

	var/ghost_interaction = FALSE

	var/enter_allowed = TRUE

	var/abandon_allowed = TRUE
	var/ooc_allowed = TRUE
	var/looc_allowed = TRUE
	var/tooc_allowed = TRUE // Team OOC (team_ooc.dm)
	var/dooc_allowed = TRUE
	var/dsay_allowed = TRUE

	var/list/language_prefixes = list(",","#","-")//Default language prefixes

	var/ghosts_can_possess_animals = FALSE

	var/no_respawn_delays = FALSE
	var/unprivileged_scripts = FALSE
	var/allowedgamemodes = "ALL"
	/// TDM shard groups: the battle map every round uses, with no epoch or map vote (BATTLE_FIXED_MAP).
	var/battle_fixed_map = null
	/// Enables Overwatch-style deathcam clips on TDM rounds (TDM_DEATHCAM_ENABLED).
	var/tdm_deathcam_enabled = FALSE
	/// Lookback window in seconds for TDM deathcams (TDM_DEATHCAM_SECONDS).
	var/tdm_deathcam_seconds = 10
	/// Optional HTTPS web replay viewer URL for saved clips (RECORDING_VIEWER_BASE_URL).
	var/recording_viewer_base_url = ""
	var/region_map = null // the land a shared build lays (code/modules/region_maps)

	var/error_cooldown = 600 // The "cooldown" time for each occurrence of a unique error
	var/error_limit = 50 // How many occurrences before the next will silence them
	var/error_silence_time = 6000 // How long a unique error will be silenced for
	var/error_msg_delay = 50 // How long to wait between messaging admins about occurrences of a unique error

	// hub stuff

	var/hub = FALSE
	var/testing_port = -1
	var/hubtesting_port = -2
	var/open_hub_discord_in_new_window = TRUE
	var/hub_body = ""
	var/hub_banner_url = "https://i.imgur.com/napac0L.png"

	var/list/slog = list()

	// testing
	var/use_hunger = TRUE
	var/use_thirst = TRUE
	var/allow_selfheal = FALSE

	// python
	var/scripts_directory = null

	var/daynight_on = TRUE
	/// Day/night as one tint on each client's light mask plane instead of a
	/// rewrite of every lighting overlay (2026-11-07); needs visual sign-off.
	var/daynight_client_tint = FALSE
	var/seasons_on = TRUE
	var/season_duration_minutes = DEFAULT_SEASON_DURATION_MINUTES
	var/season_duration_configured = FALSE // Distinguishes an explicit calendar from the shared default for lineage dates.
	var/faction_member_limit = 50 // Most accounts any faction's roster may hold (faction_roster.dm, faction_hall.dm).
	var/faction_roster_idle_days = 14 // Days without playing a member before an account leaves the roster.
	var/knowledge_spreading_eras = 2 // Eras behind the world at which a subject is quicker to learn (knowledge_spread.dm).
	var/knowledge_common_eras = 4 // Eras behind the world at which everyone knows a subject.
	var/recruitment_expiry_days = 7 // Faction recruitment applications and approved offers (faction_recruitment.dm).
	var/recruitment_queue_limit = 50 // Pending applications per faction.
	var/recruitment_cooldown_minutes = 5 // Between one player's applications.
	var/recruitment_station_limit = 3 // Stations one faction may have designated in a world (recruitment_station.dm).
	var/shard_immunization_records = FALSE // Enable only after all receiving worlds can preserve vaccine records.
	var/birth_chart_records = FALSE // Enable new birth records only after upgrading all worlds in a region group.
	var/skip_persistence_saving = FALSE
	var/persistence_reboot_hour = -1 // server-clock hour (0-23) at which a persistent world saves and reboots to reclaim memory. -1 disables.
	var/persistence_memory_limit_mb = 0 // world saves/loads switch to segmented low-memory levels when projected memory passes this; 0 disables.
	var/persistence_low_memory_always = FALSE
	var/persistence_segment_size = 4096 // saved entries plus lists per low-memory level segment.
	var/persistence_stream_saves = TRUE // write levels through the savestream helper when its files are present.
	var/persistence_native_fields = TRUE // let that library read things' fields straight from the engine.
	var/persistence_scratch_dir = null // optional absolute path for Windows stream scratch savefiles; unset uses data/scratch-saves/.
	var/persistence_candidate_readback = FALSE // walk every stream level back from disk during a save's candidate check instead of checking the pinned objects.
	// Asset streaming (core/core_assets.dme, code/modules/client/asset_streaming.dm).
	var/asset_cdn_base_url = null // optional http(s):// CDN base URL for hashed preload_rsc packs and UI webroot files; "" disables CDN.
	var/asset_manifest_path = null // optional relative path to manifest.json built by core/tools/assets/build_packs.py.
	var/asset_preload_policy = 1 // fallback client.preload_rsc policy (0, 1, or 2) when no CDN pack applies.
	var/asset_ui_mode = null // optional UI delivery override ("auto", "browse_rsc", or "webroot").
	/// Mirrors the accepted allocator settings; the controller enforces hard bounds.
	var/new_z_cell_budget = 11500000
	var/new_z_roof_levels = 1
	var/new_z_instance_reserve = 0
	var/new_z_safehouse_reserve = 0

	// webhook stuff
	var/bot_service_control = FALSE
	var/webhook_can_fire = TRUE
	var/webhook_address = null
	var/voice_token_url = null // public CivilizationBot /voice/token URL launchers fetch voice tokens from
	var/webhook_key = null
	var/discord_bot_address = null // non-broadcast bot query endpoint (discord_entry, discord_link, discord_verify)
	var/discord_bot_key = null
	/// Startup observation is separately opt-in and uses the existing bridge.
	var/webhook_game_ready = FALSE
	/// Player activity recorder (code/modules/player_activity). Off by default.
	var/player_activity = FALSE
	var/webhook_game_ready_server = null
	/// Server-side chat translation (code/modules/chat/chat_translate.dm): the
	/// host's Edge translator service (tools/edge-translator). Off unless set.
	var/chat_translate_url = null
	var/coingecko_api_key = null // free Demo key for live exchange rates; works without one

	// In-game bug reports (code/modules/bug_reports). The token is deliberately not kept here.
	var/bug_report_github_repo = "Civ13/Civ13"
	var/bug_report_github_labels = "bug"
	var/bug_report_screenshot_repo = "" // owner/name that holds uploaded screenshots; empty keeps them on the server
	
	var/topic_filtering_whitelist = list("127.0.0.1")

/// Loads settings from the file named filename into this configuration, using the config or game options format given by type.
/datum/configuration/proc/load(filename, type = "config") //the type can also be game_options, in which case it uses a different switch. not making it separate to not copypaste code - Urist

	var/list/Lines = file2list(filename)

	for (var/t in Lines)
		if (!t)	continue

		t = trim(t)
		if (length(t) == 0)
			continue
		else if (copytext(t, 1, 2) == "#")
			continue

		var/pos = findtext(t, " ")
		var/name = null
		var/value = null

		if (pos)
			name = lowertext(copytext(t, 1, pos))
			value = copytext(t, pos + 1)
		else
			name = lowertext(t)

		if (!name)
			continue

		if (type == "config")
			switch (name)
				if ("season_duration_minutes")
					var/minutes = text2num(value)
					if (isnum(minutes) && minutes >= 1 && minutes <= 1440 && "[minutes]" == trim(value))
						season_duration_minutes = minutes
						season_duration_configured = TRUE

				if ("faction_member_limit", "faction_roster_idle_days")
					var/number = text2num(value)
					var/list/bounds = list("faction_member_limit" = list(2, 500), "faction_roster_idle_days" = list(1, 90))
					if (isnum(number) && number == round(number) && number >= bounds[name][1] && number <= bounds[name][2] && "[number]" == trim(value))
						vars[name] = number

				if ("knowledge_spreading_eras", "knowledge_common_eras")
					var/number = text2num(value)
					if (isnum(number) && number == round(number) && number >= 1 && number <= 10 && "[number]" == trim(value))
						vars[name] = number

				if ("recruitment_expiry_days", "recruitment_queue_limit", "recruitment_cooldown_minutes", "recruitment_station_limit")
					var/number = text2num(value)
					var/list/bounds = list("recruitment_expiry_days" = list(1, 60), "recruitment_queue_limit" = list(1, 500), "recruitment_cooldown_minutes" = list(0, 1440), "recruitment_station_limit" = list(1, 50))
					if (isnum(number) && number == round(number) && number >= bounds[name][1] && number <= bounds[name][2] && "[number]" == trim(value))
						vars[name] = number

				if ("allowed_gamemodes")
					allowedgamemodes = value

				if ("battle_fixed_map")
					battle_fixed_map = uppertext(trim(value))

				if ("region_map")
					region_map = trim(value)

				if ("unprivileged_scripts")
					unprivileged_scripts = TRUE

				if ("no_respawn_delays")
					no_respawn_delays = text2num(value)

				// Obsolete server TTS switch in existing host configurations.
				if ("tts_on")
					continue

				if ("scripts_directory")
					if (!list("null", "Null", "NULL", "nil", "Nil", "NILL").Find(value))
						config.scripts_directory = value
					else
						config.scripts_directory = null
				// allows the global_config to override us with YES/NO
				if ("hub")
					if (!value || !list("yes", "Yes", "YES", "no", "No", "NO").Find(value))
						config.hub = TRUE
					else
						switch (lowertext(value))
							if ("yes")
								config.hub = TRUE
							if ("no")
								config.hub = FALSE
				if ("testing_port")
					config.testing_port = text2num(value)
				if ("hubtesting_port")
					config.hubtesting_port = text2num(value)
				if ("open_hub_discord_in_new_window")
					config.open_hub_discord_in_new_window = text2num(value)
				if ("hub_body")
					config.hub_body = value
				if ("hub_banner_url")
					config.hub_banner_url = value

				if ("use_recursive_explosions")
					use_recursive_explosions = TRUE

				if ("log_ooc")
					config.log_ooc = TRUE

				if ("log_access")
					config.log_access = TRUE

				if ("log_say")
					config.log_say = TRUE

				if ("debug_paranoid")
					config.debugparanoid = TRUE

				if ("log_admin")
					config.log_admin = TRUE

				if ("log_debug")
					config.log_debug = text2num(value)

				if ("log_game")
					config.log_game = TRUE

				if ("log_vote")
					config.log_vote = TRUE

				if ("log_whisper")
					config.log_whisper = TRUE

				if ("log_attack")
					config.log_attack = TRUE

				if ("log_emote")
					config.log_emote = TRUE

				if ("log_adminchat")
					config.log_adminchat = TRUE

				if ("log_adminwarn")
					config.log_adminwarn = TRUE

				if ("log_world_output")
					config.log_world_output = TRUE

				if ("log_hrefs")
					config.log_hrefs = TRUE

				// Refuses admin links without a valid token (href_token.dm). Off by default;
				// the line (no value, or a value of 1) turns enforcement on.
				if ("admin_href_tokens_enforced")
					config.admin_href_tokens_enforced = value ? (text2num(value) == 1) : TRUE

				if ("log_runtimes")
					config.log_runtimes = TRUE


				if ("no_click_cooldown")
					config.no_click_cooldown = TRUE

				if ("body_motion")
					switch (lowertext(trim("[value]")))
						if ("off", "0")
							config.body_motion = BODY_MOTION_OFF
						if ("reduced", "1")
							config.body_motion = BODY_MOTION_REDUCED
						else
							config.body_motion = BODY_MOTION_FULL

				if ("death_falls")
					config.death_falls = text2num(value) != 0

				if ("allow_vote_restart")
					config.allow_vote_restart = TRUE

				if ("allow_vote_mode")
					config.allow_vote_mode = TRUE

				if ("allow_admin_jump")
					config.allow_admin_jump = TRUE

				if ("allow_admin_rev")
					config.allow_admin_rev = TRUE

				if ("allow_admin_spawning")
					config.allow_admin_spawning = TRUE

				if ("no_dead_vote")
					config.vote_no_dead = TRUE

				if ("default_no_vote")
					config.vote_no_default = TRUE

				if ("vote_delay")
					config.vote_delay = text2num(value)

				if ("vote_period")
					config.vote_period = text2num(value)

				if ("vote_autogamemode_timeleft")
					config.vote_autogamemode_timeleft = text2num(value)

				if ("ert_admin_only")
					config.ert_admin_call_only = TRUE

				if ("server_name")
					config.server_name = value

				if ("serversuffix")
					config.server_suffix = TRUE

				if ("serverurl")
					config.serverurl = value

				if ("server")
					config.server = value

				if ("banappeals")
					config.banappeals = value

				if ("wikiurl")
					config.wikiurl = wiki_page_url(value)

				if ("websiteurl")
					config.websiteurl = value

				if ("donationurl")
					config.donationurl = value

				if ("rulesurl")
					config.rulesurl = wiki_page_url(value)

				if ("discordurl")
					config.discordurl = value

				if ("githuburl")
					config.githuburl = value

				if ("ghosts_can_possess_animals")
					config.ghosts_can_possess_animals = value

				if ("guest_jobban")
					config.guest_jobban = TRUE

				if ("guest_ban")
					config.guests_allowed = FALSE

				if ("no_device_login")
					config.device_login = FALSE

				if ("disable_ooc")
					config.ooc_allowed = FALSE
					config.looc_allowed = FALSE
					config.tooc_allowed = FALSE

				if ("disable_entry")
					GLOB.enter_allowed = FALSE

				if ("disable_dead_ooc")
					config.dooc_allowed = FALSE

				if ("disable_dsay")
					config.dsay_allowed = FALSE

				if ("disable_respawn")
					GLOB.abandon_allowed = FALSE

				if ("useapprovedlist")
					config.useapprovedlist = TRUE

				if ("use_job_whitelist")
					config.use_job_whitelist = TRUE

				if ("objectives_disabled")
					config.objectives_disabled = TRUE

				if ("protect_roles_from_antagonist")
					config.protect_roles_from_antagonist = TRUE

				if ("probability")
					var/prob_pos = findtext(value, " ")
					var/prob_name = null
					var/prob_value = null

					if (prob_pos)
						prob_name = lowertext(copytext(value, 1, prob_pos))
						prob_value = copytext(value, prob_pos + 1)
						if (prob_name in config.modes)
							config.probabilities[prob_name] = text2num(prob_value)
						else
							log_misc("Unknown game mode probability configuration definition: [prob_name].")
					else
						log_misc("Incorrect probability configuration definition: [prob_name]  [prob_value].")

				if ("show_mods")
					config.show_mods = TRUE

				if ("show_mentors")
					config.show_mentors = TRUE

				if ("mods_can_tempban")
					config.mods_can_tempban = TRUE

				if ("mods_can_job_tempban")
					config.mods_can_job_tempban = TRUE

				if ("mod_tempban_max")
					config.mod_tempban_max = text2num(value)

				if ("mod_job_tempban_max")
					config.mod_job_tempban_max = text2num(value)

				if ("popup_admin_pm")
					config.popup_admin_pm = TRUE

				if ("ticklag")
					Ticklag = text2num(value)

				if ("tickcomp")
					Tickcomp = TRUE

				if ("tor_ban")
					ToRban = TRUE

				if ("daynight_client_tint")
					daynight_client_tint = TRUE

				if ("automute_on")
					automute_on = TRUE

				if ("ghost_interaction")
					config.ghost_interaction = TRUE

				if ("default_language_prefixes")
					var/list/values = splittext(value, " ")
					if (values.len > 0)
						language_prefixes = values

				if ("lobby_countdown")
					config.lobby_countdown = text2num(value)

				if ("round_end_countdown")
					config.round_end_countdown = text2num(value)

				if ("disable_fov")
					config.disable_fov = TRUE

				if ("redirect_all_players")
					redirect_all_players = value

				if ("shard_immunization_records")
					config.shard_immunization_records = (value == "1")
				if ("birth_chart_records")
					config.birth_chart_records = (value == "1")

				if ("skip_persistence_saving")
					config.skip_persistence_saving = TRUE

				if ("new_z_cell_budget", "new_z_roof_levels", "new_z_instance_reserve", "new_z_safehouse_reserve")
					if (world_z_budget.configure(name, value))
						config.vars[name] = text2num(value)
					else
						log_misc("Configuration: '[name]' rejected; use a bounded decimal integer while no level reservation is active. Existing allocator policy retained.")

				if ("persistence_memory_limit_mb")
					var/limit_mb = text2num(value)
					config.persistence_memory_limit_mb = (isnum(limit_mb) && limit_mb > 0) ? round(limit_mb) : 0

				if ("persistence_low_memory_always")
					config.persistence_low_memory_always = TRUE

				if ("persistence_no_stream_saves")
					config.persistence_stream_saves = FALSE

				if ("persistence_no_native_fields")
					config.persistence_native_fields = FALSE

				if ("persistence_scratch_dir")
					var/scratch_path = trim(value)
					var/scratch_valid = length(scratch_path) && !findtext(scratch_path, "..")
					if (scratch_valid)
						for (var/i = 1, i <= length(scratch_path), i++)
							if (text2ascii(scratch_path, i) < 32)
								scratch_valid = FALSE
								break
					if (scratch_valid)
						for (var/bad in list("\"", "*", "?", "<", ">", "|"))
							if (findtext(scratch_path, bad))
								scratch_valid = FALSE
								break
					if (scratch_valid)
						scratch_path = replacetext(scratch_path, "\\", "/")
						var/scratch_drive = (length(scratch_path) >= 3 && copytext(scratch_path, 2, 3) == ":" && copytext(scratch_path, 3, 4) == "/")
						if (scratch_drive)
							var/letter = text2ascii(copytext(scratch_path, 1, 2))
							scratch_drive = ((letter >= 65 && letter <= 90) || (letter >= 97 && letter <= 122))
						var/scratch_posix = (copytext(scratch_path, 1, 2) == "/" && copytext(scratch_path, 1, 3) != "//")
						scratch_valid = scratch_drive || scratch_posix
					if (scratch_valid)
						while (length(scratch_path) > 1 && copytext(scratch_path, length(scratch_path)) == "/")
							if (length(scratch_path) == 3 && copytext(scratch_path, 2, 3) == ":")
								break
							scratch_path = copytext(scratch_path, 1, length(scratch_path))
						if (copytext(scratch_path, length(scratch_path)) != "/")
							scratch_path += "/"
						config.persistence_scratch_dir = scratch_path
					else
						config.persistence_scratch_dir = null
						log_misc("Configuration: PERSISTENCE_SCRATCH_DIR '[value]' rejected (must be an absolute path without '..'); using data/scratch-saves/.")

				if ("persistence_candidate_readback")
					config.persistence_candidate_readback = TRUE

				if ("persistence_segment_size")
					var/segment_size = text2num(value)
					if (isnum(segment_size) && segment_size >= 256 && segment_size <= 1000000)
						config.persistence_segment_size = round(segment_size)
					else
						log_misc("Configuration: PERSISTENCE_SEGMENT_SIZE '[value]' must be 256-1000000; keeping [config.persistence_segment_size].")

				if ("persistence_reboot_hour")
					var/reboot_hour = text2num(value)
					if (isnum(reboot_hour) && reboot_hour >= 0 && reboot_hour <= 23)
						config.persistence_reboot_hour = reboot_hour
					else
						config.persistence_reboot_hour = -1
						log_misc("Configuration: PERSISTENCE_REBOOT_HOUR '[value]' is not an hour (0-23); daily maintenance reboot disabled.")

				if ("bot_service_control")
					bot_service_control = text2num(value) == 1

				if ("webhook_can_fire")
					config.webhook_can_fire = TRUE
				if ("player_activity")
					config.player_activity = text2num(value) == 1
				if ("webhook_game_ready")
					config.webhook_game_ready = text2num(value) == 1
				if ("webhook_game_ready_server")
					config.webhook_game_ready_server = value
				if ("webhook_address")
					config.webhook_address = value
				if ("webhook_key")
					config.webhook_key = value
				if ("discord_bot_address")
					config.discord_bot_address = value
				if ("discord_bot_key")
					config.discord_bot_key = value
				if ("voice_token_url")
					config.voice_token_url = value
				if ("chat_translate_url")
					config.chat_translate_url = value
				if ("asset_cdn_base_url")
					var/cdn_val = trim(value)
					if (!length(cdn_val) || lowertext(cdn_val) == "none" || lowertext(cdn_val) == "off")
						config.asset_cdn_base_url = ""
					else
#ifdef CORE_HAS_ASSETS
						var/norm_cdn = asset_normalize_base_url(cdn_val)
						if (norm_cdn)
							config.asset_cdn_base_url = norm_cdn
						else
							log_misc("Configuration: ASSET_CDN_BASE_URL '[value]' rejected (must be a valid http(s):// URL without query/fragment).")
#else
						config.asset_cdn_base_url = cdn_val
#endif
				if ("asset_manifest_path")
					var/mpath = replacetext(trim(value), "\\", "/")
#ifdef CORE_HAS_ASSETS
					if (asset_rel_path_valid(mpath))
						config.asset_manifest_path = mpath
					else
						log_misc("Configuration: ASSET_MANIFEST_PATH '[value]' rejected (must be a safe relative path without '..').")
#else
					if (length(mpath) && !findtext(mpath, ".."))
						config.asset_manifest_path = mpath
#endif
				if ("asset_preload_policy")
					var/pp = text2num(trim(value))
					if (isnum(pp) && (pp == 0 || pp == 1 || pp == 2) && "[pp]" == trim(value))
						config.asset_preload_policy = pp
					else
						log_misc("Configuration: ASSET_PRELOAD_POLICY '[value]' must be 0, 1, or 2; keeping [config.asset_preload_policy].")
				if ("asset_ui_mode")
					var/umode = lowertext(trim(value))
					if (umode in list("auto", "browse_rsc", "webroot"))
						config.asset_ui_mode = umode
					else
						log_misc("Configuration: ASSET_UI_MODE '[value]' must be auto, browse_rsc, or webroot.")
				if ("coingecko_api_key")
					config.coingecko_api_key = value

				if ("bug_report_github_repo")
					config.bug_report_github_repo = value
				if ("bug_report_github_labels")
					config.bug_report_github_labels = value ? value : ""
				if ("bug_report_screenshot_repo")
					config.bug_report_screenshot_repo = value ? value : ""
				if ("bug_report_github_token")
					continue // read from the file only while filing an issue, so it never sits in a variable
				if ("bug_report_screenshot_token")
					continue // the same, while uploading a screenshot

				if ("tdm_deathcam_enabled")
					config.tdm_deathcam_enabled = TRUE
				if ("tdm_deathcam_seconds")
					var/dcam_s = text2num(value)
					if (isnum(dcam_s))
						config.tdm_deathcam_seconds = clamp(round(dcam_s), 3, 30)
				if ("recording_viewer_base_url")
					config.recording_viewer_base_url = value ? trim(value) : ""
				

				if("error_cooldown")
					error_cooldown = text2num(value)
				if("error_limit")
					error_limit = text2num(value)
				if("error_silence_time")
					error_silence_time = text2num(value)
				if("error_msg_delay")
					error_msg_delay = text2num(value)

				else
					log_misc("Unknown setting in configuration: '[name]'")

	// A standby world (-params standby=PORT on its own port) stays off the hub until a
	// handover opens the region's port (nomads_lifecycle.dm standby_open).
	if (config.hub && !persistence_standby_launch(islist(world.params) ? world.params["standby"] : null, world.port))
		world.visibility = TRUE
	else
		world.visibility = FALSE
#define CIV13_WIKI_ROOT "https://civ13.github.io/Civ13/wiki/"
/// The old MediaWiki at civ13.com/wiki is gone: civ13.com/wiki redirects to the
/// GitHub Pages wiki but drops the path and query, so deep links landed on a
/// broken page. Rewrite old-style links to the page's real path on the new wiki,
/// and links to the wiki's previous civ13.github.io/civ13-wiki address to the same page.
/proc/wiki_page_url(url)
	if (!istext(url) || !length(url))
		return url
	var/lowered = lowertext(url)
	// The wiki's own old address (before it moved into the game repository).
	var/old_root = findtext(lowered, "civ13.github.io/civ13-wiki")
	if (old_root)
		var/rest = copytext(url, old_root + length("civ13.github.io/civ13-wiki"))
		if (copytext(rest, 1, 2) == "/")
			rest = copytext(rest, 2)
		return "[CIV13_WIKI_ROOT][rest]"
	if (!findtext(lowered, "civ13.com/wiki"))
		return url
	var/title_at = findtext(lowered, "title=")
	if (!title_at)
		return CIV13_WIKI_ROOT
	var/title = copytext(url, title_at + 6)
	var/cut = findtext(title, "&")
	if (cut)
		title = copytext(title, 1, cut)
	cut = findtext(title, "#")
	if (cut)
		title = copytext(title, 1, cut)
	title = replacetext(url_decode(title), " ", "_")
	var/static/list/known_pages
	if(!known_pages)
		known_pages = list(
			"rules" = "rules/Rules.html",
			"server_rules" = "rules/Rules.html",
			"main_page" = "",
			"new_player_guide" = "New_Player_Guide.html",
			"starter_guide" = "Starter_Guide.html",
			"hotkeys" = "Hotkeys.html",
			"mission_and_community_standards" = "Mission_and_Community_Standards.html"
		)
	var/page = known_pages[lowertext(title)]
	if (!isnull(page))
		return "[CIV13_WIKI_ROOT][page]"
	if (!length(title))
		return CIV13_WIKI_ROOT
	// Unknown titles open the wiki's search for that page name.
	return "[CIV13_WIKI_ROOT]?search=[url_encode(replacetext(title, "_", " "))]"
#undef CIV13_WIKI_ROOT

/// Hook called after the configuration has loaded. Does nothing by default.
/datum/configuration/proc/post_load()
	return
