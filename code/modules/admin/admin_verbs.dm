//admin verb groups - They can overlap if you so wish. Only one of each verb will exist in the verbs list regardless
var/list/admin_verbs_default = admin_verbs_default_table()

// Built in a proc: the engine puts every initialised global into one proc
// with a size limit, and this list is large.
/// Returns the list of admin verbs everyone with admin access gets.
/proc/admin_verbs_default_table()
	return list(
	/datum/admins/proc/show_player_panel,	//shows an interface for individual players, with various links (links require additional flags,
	/client/proc/player_panel,
	/client/proc/deadmin_self,			//destroys our own admin datum so we can play as a regular player,
	/client/proc/cmd_admin_say,			//talk in the admin chat with every online admin,
	/client/proc/admin_memo_write,
	/client/proc/admin_memo_show,
	/client/proc/admin_memo_delete,
	/client/proc/watchlist_show,
	/client/proc/hide_verbs,			//hides all our adminverbs,
	/client/proc/hide_most_verbs,		//hides all our hideable adminverbs,
	/client/proc/debug_variables,		//allows us to -see- the variables of any instance in the game. +VAREDIT needed to modify,
	/client/proc/cmd_mentor_check_new_players,
	/client/proc/see_world_realtime,
	/client/proc/see_processes,
	/client/proc/getserverlog,			//allows us to fetch server logs (diary) for other days,
	/client/proc/getruntimelog					 // allows us to access runtime logs to somebody,
	)
var/list/admin_verbs_admin = admin_verbs_admin_table()
/// Returns the list of admin verbs for the admin rank.
/proc/admin_verbs_admin_table()
	return list(
	/client/proc/player_memo_write,
	/client/proc/player_memo_delete,
	/client/proc/bug_reports_panel,
	/client/proc/crossroads_reroll_loot_pads,
	/client/proc/crossroads_loot_report,
	/client/proc/toggle_disruptive_votes,
	/client/proc/enable_fov,
	/client/proc/disable_fov,
	/client/proc/remove_dead_bodies,
	/client/proc/enable_approved_only,
	/client/proc/disable_approved_only,
	/client/proc/enable_whitelist,
	/client/proc/disable_whitelist,
	/client/proc/disable_campaign_whitelist,
	/datum/admins/proc/event_transfer,	//send players to an event region and back, characters kept safe
	/datum/admins/proc/house_staff_panel,	//see player houses; clear a rejoin cooldown or move a house
	/datum/admins/proc/nation_staff_panel,	//see nation governments; freeze, void a motion or revolt, or set a government by hand
	/datum/admins/proc/send_player_to_region,	//send players or their ship to another region with everything they carry, dry run first
	/datum/admins/proc/land_status,
	/datum/admins/proc/player_art,	//see every finished player painting, who painted it, and remove offensive ones	//see and set each land's settlement stage (frontier, colonised, settled)
	/datum/admins/proc/world_chart_panel,	//see the world chart for boat expeditions and reroll charted lands
	/client/proc/admin_map,	//live map of a level: every player, the weather systems and the air,
	/client/proc/admin_view_storage,	//see everything inside a container, who has searched it and which faction filled it
	/client/proc/admin_clothing_designs,	//list and rename player clothing designs
	/client/proc/cmd_admin_check_illnesses,	//read-only list of everyone who is ill,
	/client/proc/cmd_admin_check_research,	//read-only list of who knows which research,
	/client/proc/cmd_admin_show_research,	//read-only research knowledge of one character,
	/client/proc/cmd_admin_check_languages,	//read-only people, birthplace and language scores of one character,
	/client/proc/cmd_admin_check_language_drift,	//read-only drift of each nation's speech community (language/drift.dm),
	/client/proc/cmd_admin_force_language_split,	//make a nation's speech community ready to split and optionally name it (language/daughter.dm),
	/client/proc/cmd_admin_merge_language,	//undo a language split (language/daughter_admin.dm),
	/client/proc/cmd_admin_rename_language,	//rename a daughter language (language/daughter_admin.dm),
	/client/proc/cmd_admin_set_origin,	//move a character to another people,
	/client/proc/cmd_admin_check_peoples,	//read-only list of peoples that formed in this world (verbs/peoples_admin.dm),
	/client/proc/cmd_admin_found_people,	//record a new people by hand (verbs/peoples_admin.dm),
	/client/proc/cmd_admin_rename_people,	//rename a people that formed in this world (verbs/peoples_admin.dm),
	/client/proc/cmd_admin_merge_people,	//merge a formed people back into the one it grew from (verbs/peoples_admin.dm),
	/client/proc/cmd_admin_force_people_split,	//make a nation's people ready to split and optionally name it (verbs/peoples_admin.dm),
	/client/proc/cmd_admin_set_language_score,	//set a language score from 0 to 100,
	/client/proc/cmd_admin_restore_research,	//give back research and scholarship lost to a bug, adds only,
	/client/proc/cmd_admin_create_divine_book,	//write a god's one original book and entrust it to a player,
	/client/proc/cmd_admin_karma,	//a player's hidden karma: standing, who rated them, void and bar (code/modules/karma)
	/client/proc/accolades_admin,	//see, grant or remove a player's lifetime accolades (code/modules/accolades)
	/client/proc/province_blocs_admin,	//mark blocs, freeze claims, release provinces (code/modules/provinces/province_blocs.dm)
	/client/proc/courts_admin,	//faction courts: law allowances and requests (code/modules/admin/courts_admin.dm)
	/client/proc/cmd_admin_divine_patron,	//speak as a god: initiate followers, teach invocations, answer prayers,
	/client/proc/divine_sight,			//observe as a god: prayers, followers and bound spirits in one panel,
	/client/proc/cmd_admin_lift_sleep_protection,	//remove a logged-off sleeper's protection on request (persistence/offline_sleep_protection.dm),
	/client/proc/cmd_admin_magic_whitelist,	//who may follow a god and learn magic on persistent worlds (shared list),
	/client/proc/invisimin,				//allows our mob to go invisible/visible,
	/datum/admins/proc/toggleenter,		//toggles whether people can join the current game,
	/datum/admins/proc/toggleguests,	//toggles whether guests can join the current game,
	/client/proc/admin_ghost,			//allows us to ghost/reenter body at will,
	/client/proc/toggle_admin_ghost_sight,	// change the admin ghost's light and wall occlusion
	/client/proc/toggle_admin_ghost_hidden,	// hide the admin ghost from players and ghosts
	/client/proc/admin_view_player,		// share a player's camera
	/client/proc/admin_stop_player_view,
	/client/proc/toggle_view_range,		//changes how far we can see,
	/datum/admins/proc/view_txt_log,	//shows the server log (diary) for today,
	/client/proc/cmd_admin_pm_panel,	//admin-pm list,
	/client/proc/cmd_admin_subtle_message,	//send an message to somebody as a 'voice in their head',
	/client/proc/cmd_admin_delete,		//delete an instance/object/mob/etc,
	/client/proc/cmd_admin_clean_item,	//wash an item from its context menu,
	/client/proc/cmd_admin_clean_player,	//restore player hygiene without healing,
	/client/proc/cmd_admin_restore_mood,	//restore player morale without healing,
	/client/proc/cmd_admin_get,
	/client/proc/getserverlog,
	/client/proc/getruntimelog,
	/client/proc/cmd_admin_check_contents,	//displays the contents of an instance,
	/client/proc/Getmob,				//teleports a mob to our location,
	/client/proc/Getkey,				//teleports a mob with a certain ckey to our location,
	/client/proc/cmd_admin_direct_narrate,	//send text directly to a player with no padding. Useful for narratives and fluff-text,
	/client/proc/cmd_admin_world_narrate,	//sends text to all players with no padding,
	/client/proc/dsay,					//talk in deadchat using our ckey/fakekey,
	/datum/admins/proc/toggleooc,		//toggles ooc on/off for everyone,
	/datum/admins/proc/togglelooc,		//toggles looc on/off for everyone,
	/datum/admins/proc/toggleoocdead,	//toggles ooc on/off for everyone who is dead,
	/datum/admins/proc/toggledsay,		//toggles dsay on/off for everyone,
	/datum/admins/proc/get_world_values,
	/datum/admins/proc/set_radiation,
	/datum/admins/proc/set_pollution,
	/datum/admins/proc/set_faction1_supply_points,
	/datum/admins/proc/set_faction2_supply_points,
	/datum/admins/proc/PlayerNotes,
	/datum/admins/proc/show_player_info,
	/client/proc/free_slot,			//frees slot for chosen job,
	/client/proc/allow_character_respawn,	// Allows a ghost to respawn ,
	/datum/admins/proc/ic_announce,
	/datum/admins/proc/custom_faction_announce, //Allows for a custom faction announcement on TDM maps.
	/client/proc/change_human_appearance_admin,	// Allows an admin to change the basic appearance of human-based mobs ,
	/client/proc/change_human_appearance_self,	// Allows the human-based mob itself change its basic appearance ,
	/client/proc/end_all_grace_periods,
	/client/proc/reset_all_grace_periods,
	/client/proc/faction_species,
	/datum/admins/proc/paralyze_mob,
	/datum/admins/proc/punish,
	/client/proc/toggle_factions,
	/client/proc/forcibly_enable_faction,
	/client/proc/start_epochswap_vote,
	/client/proc/end_vote_early,
	/client/proc/force_vote_choice,
)

var/list/admin_verbs_trialadmin = admin_verbs_trialadmin_table()
/// Returns the list of admin verbs for the trial admin rank.
/proc/admin_verbs_trialadmin_table()
	return list(
	/client/proc/toggle_disruptive_votes,
	/client/proc/quickBan_person,
	/client/proc/quickBan_unban,
	/client/proc/cmd_admin_get,
	/client/proc/admin_map,	//live map of a level: every player, the weather systems and the air,
	/client/proc/admin_clothing_designs,	//list and rename player clothing designs
	/datum/admins/proc/toggleenter,		//toggles whether people can join the current game,
	/datum/admins/proc/toggleguests,	//toggles whether guests can join the current game,
	/client/proc/admin_ghost,			//allows us to ghost/reenter body at will,
	/client/proc/toggle_admin_ghost_hidden,	// hide the admin ghost from players and ghosts
	/client/proc/admin_view_player,		// share a player's camera
	/client/proc/admin_stop_player_view,
	/datum/admins/proc/toggleooc,		//toggles ooc on/off for everyone,
	/datum/admins/proc/togglelooc,		//toggles looc on/off for everyone,
	/datum/admins/proc/toggleoocdead,	//toggles ooc on/off for everyone who is dead,
	/datum/admins/proc/toggledsay,		//toggles dsay on/off for everyone,
	/client/proc/free_slot,			//frees slot for chosen job,
	/datum/admins/proc/spawn_player_as_job,
	/client/proc/respawn_character,
	/datum/admins/proc/immreboot,
	/client/proc/jumptocoord,
	/datum/admins/proc/ic_announce,
	/datum/admins/proc/custom_faction_announce,
	/client/proc/start_epochswap_vote,
	/client/proc/end_vote_early,
	/client/proc/force_vote_choice,
	)

var/list/admin_verbs_sounds = list(
	/client/proc/play_local_sound,
	/client/proc/play_sound,
	/client/proc/play_server_sound,
	/client/proc/play_world_sound
	)
var/list/admin_verbs_fun = list(
	/client/proc/object_talk,
	/client/proc/cmd_admin_gib_self,
	/client/proc/cmd_admin_crush_self,
	/datum/admins/proc/fantasy_races,
	/datum/admins/proc/zombiemechanic,
	/client/proc/make_sound,
	/client/proc/editappear,
	/client/proc/reset_custom_roundstart_tip
	)

var/list/admin_verbs_spawn = list(
	/datum/admins/proc/spawn_atom,
	/datum/admins/proc/spawn_player_as_job,
	/client/proc/game_panel,
	/client/proc/respawn_character,
	/client/proc/drop_bomb,
	/client/proc/drop_airstrike,
	/client/proc/radiation_emission,
	/client/proc/nuke
	)

var/list/admin_verbs_server = admin_verbs_server_table()
/// Returns the list of admin verbs for server management.
/proc/admin_verbs_server_table()
	return list(
	/client/proc/control_civilizationbot,
	/client/proc/set_recruitment_station_limit,
	/datum/admins/verb/startnow,
	/datum/admins/proc/restart,
	/datum/admins/proc/delay,
	/client/proc/toggle_round_ending,
	/client/proc/toggle_orbit_site_loading,
	/client/proc/toggle_log_hrefs,
	/datum/admins/proc/immreboot,
	/client/proc/cmd_admin_delete,		// delete an instance/object/mob/etc,
	/client/proc/cmd_debug_del_all,
	/datum/admins/proc/adrev,
	/datum/admins/proc/adspawn,
	/datum/admins/proc/adjump,
	/datum/admins/proc/loadmap,
	/datum/admins/proc/savemap,
	/datum/admins/proc/save_debug_lossy,
	/datum/admins/proc/save_restart_resume,
	/datum/admins/proc/save_and_shut_down,
	/datum/admins/proc/cancel_planned_shutdown,
	/datum/admins/proc/save_update_resume,
	/datum/admins/proc/host_controls,
	/datum/admins/proc/resume_pending_recovery
	)
var/list/admin_verbs_debug = admin_verbs_debug_table()
/// Returns the list of admin verbs for debugging.
/proc/admin_verbs_debug_table()
	return list(
	/client/proc/toggle_ecology_spawning,
	/client/proc/ecology_spawning_status,
	/client/proc/pollution_status,
	/client/proc/set_local_pollution,
	/client/proc/toggle_terrain_heights,
	/client/proc/river_flood_map,
	/client/proc/river_flood_set_stage,
	/client/proc/river_flood_spring,
	/client/proc/fishing_grounds_map,
	/client/proc/toggle_flood_thresholds,
	/client/proc/profile_dump,
	/client/proc/gc_outcomes,
	/client/proc/gc_inspect_owner_field,
	/client/proc/gc_deletion_costs,
	/client/proc/cmd_admin_list_open_jobs,
	/client/proc/Debug2,
	/datum/admins/proc/view_runtimes,
	/client/proc/toggle_gc_helper,
	/client/proc/run_gc_helper,
	/client/proc/check_null_atoms,
	/client/proc/debug_controller,
	/client/proc/cmd_admin_delete,
	/client/proc/cmd_debug_del_all,
	/client/proc/reload_admins,
	/client/proc/reload_craft_list,
	/client/proc/reload_bans,
//	/client/proc/start_forcelife,
	/client/proc/callproc_target,
	/client/proc/proc_browser_global,
	/client/proc/proc_browser_debug_menu,
	/client/proc/jumptocoord,
	/client/proc/dsay,
	/client/proc/change_time_of_day,
	/client/proc/toggle_time_of_day,
	/client/proc/change_wind_dir,
	/client/proc/change_wind_spd,
	/client/proc/randomly_change_weather,
	/client/proc/randomly_modify_weather,
	/client/proc/change_season,
	/client/proc/toggle_season,
	/client/proc/change_colour_filter,
	/datum/admins/proc/print_chemical_reactions,
	/datum/admins/proc/print_crafting_recipes,
	/datum/admins/proc/redirect_all_players,
	/client/proc/ticklag,
	/client/proc/underground_level_report,
	/client/proc/load_voyage_event,
	/client/proc/load_battle_ship,
	/client/proc/debug_variables_map,
	/datum/admins/proc/subcom13_panel,
	)

var/list/admin_verbs_paranoid_debug = list(
	/client/proc/callproc_target,
	/client/proc/proc_browser_global,
	/client/proc/debug_controller
	)

var/list/admin_verbs_permissions = list(
	/client/proc/edit_admin_permissions
	)
var/list/admin_verbs_rejuv = list(
	/client/proc/respawn_character,
	/client/proc/cmd_admin_cure_disease,
	/client/proc/cmd_admin_cure_all_diseases
	)

//verbs which can be hidden - needs work
var/list/admin_verbs_hideable = admin_verbs_hideable_table()
/// Returns the list of admin verbs that can be hidden with the hide most verbs command.
/proc/admin_verbs_hideable_table()
	return list(
	/client/proc/deadmin_self,
//	/client/proc/deadchat,
	/datum/admins/proc/toggleenter,
	/datum/admins/proc/toggleguests,
	/datum/admins/proc/announce,
	/datum/admins/proc/announce_all_regions,
	/datum/admins/proc/ic_announce,
	/client/proc/colorooc,
	/client/proc/admin_ghost,
	/client/proc/toggle_view_range,
	/datum/admins/proc/view_txt_log,
	/client/proc/cmd_admin_subtle_message,
	/client/proc/cmd_admin_check_contents,
	/client/proc/cmd_admin_direct_narrate,
	/client/proc/cmd_admin_world_narrate,
	/client/proc/play_local_sound,
	/client/proc/play_sound,
	/client/proc/play_server_sound,
	/client/proc/object_talk,
	/client/proc/cmd_admin_gib_self,
	/client/proc/cmd_admin_crush_self,
	/client/proc/drop_bomb,
	/client/proc/drop_airstrike,
	/client/proc/nuke,
	/datum/admins/proc/get_world_values,
	/datum/admins/proc/set_radiation,
	/datum/admins/proc/set_pollution,
	/datum/admins/proc/set_faction1_supply_points,
	/datum/admins/proc/set_faction2_supply_points,
	/client/proc/radiation_emission,
	/client/proc/make_sound,
	/datum/admins/verb/startnow,
	/datum/admins/proc/restart,
	/datum/admins/proc/delay,
	/datum/admins/proc/toggleaban,
	/client/proc/toggle_log_hrefs,
	/datum/admins/proc/immreboot,
	/datum/admins/proc/adrev,
	/datum/admins/proc/adspawn,
	/datum/admins/proc/adjump,
	/client/proc/cmd_admin_list_open_jobs,
	/client/proc/callproc_target,
	/client/proc/proc_browser_global,
	/client/proc/proc_browser_debug_menu,
	/client/proc/Debug2,
	/client/proc/reload_admins,
	/client/proc/debug_controller,
	/client/proc/cmd_debug_del_all,
	/datum/admins/proc/set_research,
	/datum/admins/proc/set_custom_research,
	/datum/admins/proc/set_research_speed,
	/datum/admins/proc/set_custom_age,
	/datum/admins/proc/persistent,
	/datum/admins/proc/persistent_chad,
//	/client/proc/roll_dices,
	)
var/list/admin_verbs_mod = admin_verbs_mod_table()
/// Returns the list of admin verbs for the moderator rank.
/proc/admin_verbs_mod_table()
	return list(
	/client/proc/goto_adminzone,
	/client/proc/who_invisimin,				//allows our mob to go invisible/visible in staffwho
	/client/proc/cmd_admin_rejuvenate,
	/client/proc/jumptocoord,			//we ghost and jump to a coordinate,
	/client/proc/jumptokey,				//allows us to jump to the location of a mob with a certain ckey,
	/client/proc/jumptoturf,			//allows us to jump to a specific turf,
	/client/proc/cmd_admin_pm_panel,	// admin-pm list,
	/client/proc/debug_variables,		// allows us to -see- the variables of any instance in the game.,
	/datum/admins/proc/PlayerNotes,
	/client/proc/admin_ghost,			// allows us to ghost/reenter body at will,
	/client/proc/toggle_admin_ghost_hidden,	// hide the admin ghost from players and ghosts
	/client/proc/admin_view_player,		// share a player's camera
	/client/proc/admin_stop_player_view,
	/datum/admins/proc/show_player_info,
	/client/proc/admin_map,	//live map of a level: every player, the weather systems and the air,
	/client/proc/admin_clothing_designs,	//list and rename player clothing designs
	/client/proc/dsay,
	/datum/admins/proc/announce,		//priority announce something to all clients,
	/datum/admins/proc/announce_all_regions,	//the same, to the players of every region in the group (region_announce.dm),
	/datum/admins/proc/show_player_panel,
	/client/proc/cmd_admin_subtle_message, // send an message to somebody as a 'voice in their head',
	/datum/admins/proc/paralyze_mob,
	/datum/admins/proc/punish,
	/client/proc/game_panel,			//game panel, allows to change game-mode etc,
	/client/proc/toggle_respawn_delays,
	/client/proc/see_battle_report,
	/client/proc/show_battle_report,
	/client/proc/quickBan_person,
	/client/proc/quickBan_unban,
	/client/proc/toggle_right_click,
)

var/list/admin_verbs_mentor = list(
	/client/proc/cmd_admin_pm_panel,
	/datum/admins/proc/PlayerNotes,
	/client/proc/admin_ghost,
	/datum/admins/proc/show_player_info,
//	/client/proc/dsay,
	/client/proc/cmd_admin_subtle_message
)

var/list/admin_verbs_manager = list(
	/client/proc/toggle_disruptive_votes,
	/client/proc/toggle_playing,
	/client/proc/start_epochswap_vote,
	/client/proc/end_vote_early,
	/client/proc/force_vote_choice,
)

var/list/admin_verbs_host = list(
)

var/list/admin_verbs_magic = list(
	/datum/admins/proc/load_houses,
	/datum/admins/proc/save_houses,
	/datum/admins/proc/check_house,
	/datum/admins/proc/add_to_house,
	/datum/admins/proc/remove_from_house,
	/datum/admins/proc/change_house,
	/datum/admins/proc/check_level,
	/datum/admins/proc/change_level,
	/datum/admins/proc/set_house_points,
	/datum/admins/proc/assign_moldy_man,
	/datum/admins/proc/remove_moldy_man,
	/datum/admins/proc/check_moldy_men,
	/datum/admins/proc/award_sabotage_points,
	/datum/admins/proc/check_sabotage_progress,
	/datum/admins/proc/trigger_moldy_reveal,
)

/// Gives this client the admin verbs matching their rights.
/client/proc/add_admin_verbs()
	if (holder)
//		to_chat(world, "[src] getting [holder]([holder.rights]) admin verbs.")
		verbs += admin_verbs_default
	//	if (holder.rights & R_BUILDMODE)		verbs += /client/proc/togglebuildmodeself
		if (holder.rights & R_ADMIN)			verbs += admin_verbs_admin
		if (holder.rights & R_FUN)			verbs += admin_verbs_fun
		if (holder.rights & R_SERVER)		verbs += admin_verbs_server
		if (holder.rights & R_DEBUG)
			verbs += admin_verbs_debug
			if (config.debugparanoid && !(holder.rights & R_ADMIN))
				verbs.Remove(admin_verbs_paranoid_debug)			//Right now it's just callproc but we can easily add others later on.
//		if (holder.rights & R_POSSESS)		verbs += admin_verbs_possess
		if (holder.rights & R_PERMISSIONS)
			verbs += admin_verbs_permissions
			verbs += admin_verbs_manager
			verbs += /client/proc/colorooc
		if (holder.rights & R_STEALTH)		verbs += /client/proc/stealth
		if (holder.rights & R_REJUVINATE)	verbs += admin_verbs_rejuv
		if (holder.rights & R_SOUNDS)		verbs += admin_verbs_sounds
		if (holder.rights & R_SPAWN)			verbs += admin_verbs_spawn
		if (holder.rights & R_MOD)			verbs += admin_verbs_mod
		if (holder.rights & R_MENTOR)		verbs += admin_verbs_mentor
		if (holder.rights & R_TRIALADMIN)		verbs += admin_verbs_trialadmin
		if (holder.rights & R_HOST)
			verbs += admin_verbs_host
		if(map && map.nomads && (holder.rights & R_ADMIN))
			verbs += list(
				/datum/admins/proc/toggle_ores,
				/datum/admins/proc/set_research,
				/datum/admins/proc/set_custom_research,
				/datum/admins/proc/set_research_speed,
				/datum/admins/proc/set_custom_age,
				/datum/admins/proc/persistent,
				/datum/admins/proc/persistent_chad,
			)
		if(map && map.ID == MAP_WIZARD_BOY && (holder.rights & R_ADMIN))
			verbs += list(
				/datum/admins/proc/load_houses,
				/datum/admins/proc/save_houses,
				/datum/admins/proc/check_house,
				/datum/admins/proc/add_to_house,
				/datum/admins/proc/remove_from_house,
				/datum/admins/proc/change_house,
				/datum/admins/proc/check_level,
				/datum/admins/proc/change_level,
				/datum/admins/proc/set_house_points,
				/datum/admins/proc/assign_moldy_man,
				/datum/admins/proc/remove_moldy_man,
				/datum/admins/proc/check_moldy_men,
				/datum/admins/proc/award_sabotage_points,
				/datum/admins/proc/check_sabotage_progress,
				/datum/admins/proc/trigger_moldy_reveal,
			)
		if (map && map.ID == MAP_SUBCOM13 && (holder.rights & R_ADMIN))
			verbs += list(
				/datum/admins/proc/toggle_subcom_singleplayer,
				/datum/admins/proc/subcom13_panel
			)
/// Removes all admin verbs from this client.
/client/proc/remove_admin_verbs()
	verbs.Remove(
		admin_verbs_default,
		admin_verbs_admin,
		admin_verbs_trialadmin,
		admin_verbs_fun,
		admin_verbs_server,
		admin_verbs_debug,
		admin_verbs_mod,
		admin_verbs_mentor,
		admin_verbs_permissions,
		/client/proc/stealth,
		admin_verbs_rejuv,
		admin_verbs_sounds,
		admin_verbs_spawn,
		debug_verbs,
		admin_verbs_manager,
		admin_verbs_host,
		admin_verbs_magic
		)

/// Admin verb that hides most admin verbs but keeps a few.
/client/proc/hide_most_verbs()//Allows you to keep some functionality while hiding some verbs
	set name = "Adminverbs - Hide Most"
	set category = "Admin"

	verbs.Remove(/client/proc/hide_most_verbs, admin_verbs_hideable)
	verbs += /client/proc/show_verbs

	to_chat(src, "<span class='interface'>Most of your adminverbs have been hidden.</span>")

	return

/// Admin verb that hides almost all admin verbs.
/client/proc/hide_verbs()
	set name = "Adminverbs - Hide All"
	set category = "Admin"

	remove_admin_verbs()
	verbs += /client/proc/show_verbs

	to_chat(src, "<span class='interface'>Almost all of your adminverbs have been hidden.</span>")

	return

/// Admin verb that shows all admin verbs again.
/client/proc/show_verbs()
	set name = "Adminverbs - Show"
	set category = "Admin"

	verbs -= /client/proc/show_verbs
	add_admin_verbs()

	to_chat(src, "<span class='interface'>All of your adminverbs are now visible.</span>")


/// Admin verb that turns the admin into a ghost or returns them to their body.
/client/proc/admin_ghost()
	set category = "Admin"
	set name = "Aghost"
	if (!holder)	return
	if (isghost(mob))
		//re-enter
		var/mob/observer/ghost/ghost = mob
		if (!is_mentor(usr.client))
			ghost.can_reenter_corpse = TRUE
		if (ghost.can_reenter_corpse)
			ghost.reenter_corpse()
		else
			to_chat(ghost, "<font color='red'>Error:  Aghost:  Can't reenter corpse, mentors that use adminHUD while aghosting are not permitted to enter their corpse again.</font>")
			return



	else if (istype(mob,/mob/new_player))
		to_chat(src, "<font color='red'>Error: Aghost: Can't admin-ghost whilst in the lobby. Join or Observe first.</font>")
	else
		//ghostize
		if (ishuman(mob))
			var/mob/living/human/H = mob
			H.handle_look_stuff(TRUE)

		var/mob/body = mob
		var/mob/observer/ghost/ghost = body.ghostize(1)
		ghost.admin_ghosted = TRUE
		if (body)
			body.teleop = ghost
			if (!body.key)
				body.key = "@[key]"	//Haaaaaaaack. But the people have spoken. If it breaks; blame adminbus

/// Admin verb that toggles ghost-like invisibility on the admin's mob.
/client/proc/invisimin()
	set name = "Invisimin"
	set category = "Admin"
	set desc = "Toggles ghost-like invisibility (Don't abuse this)"
	if (holder && mob)
		if (istype(mob, /mob/observer))
			to_chat(mob, "<span class = 'warning'>You're already invisible!</span>")
			return
		if (mob.invisibility == INVISIBILITY_OBSERVER)
			mob.invisibility = initial(mob.invisibility)
			to_chat(mob, "<span class = 'red'><b>Invisimin off. Invisibility reset.</b></span>")
			mob.alpha = max(mob.alpha + 100, 255)
		else
			mob.invisibility = INVISIBILITY_OBSERVER
			to_chat(mob, "\green <b>Invisimin on. You are now as invisible as a ghost.</b>")
			mob.alpha = max(mob.alpha - 100, 0)

/client/var/visible_in_who = TRUE
/// Admin verb that toggles whether the admin is visible in the staff who list.
/client/proc/who_invisimin()
	set name = "Toggle Staffwho Visibility"
	set category = "Admin"
	set desc = "Toggle your visibility in Staffwho."
	if (holder && mob)
		visible_in_who = !visible_in_who
		if (visible_in_who)
			to_chat(mob, "<span class = 'notice'>You are now <b>visible</b> in Staffwho.</span>")
		else
			to_chat(mob, "<span class = 'notice'>You are <b>no longer visible</b> in Staffwho.</span>")

/// Admin verb that opens the searchable player panel.
/client/proc/player_panel()
	set name = "Player Panel"
	set category = "Admin"
	set desc = "Everyone with a key: search, filter, and open their player panel."
	if (holder)
		holder.player_panel_new()

/// Admin verb that opens the game panel.
/client/proc/game_panel()
	set name = "Game Panel"
	set category = "Admin"
	if (holder)
		holder.game_panel()
	return

/// Admin verb that sets the color of the admin's OOC text.
/client/proc/colorooc()
	set category = "Fun"
	set name = "OOC Text Color"
	if (!holder)	return
	var/response = WWinput(src, "Please choose a distinct color that is easy to read and doesn't mix with all the other chat and radio frequency colors.", "Change own OOC color", "Pick new color", list("Pick new color", "Reset to default", "Cancel"))
	if (response == "Pick new color")
		prefs.ooccolor = WWinput(src, "Please select your OOC color.", "OOC color", null, "color")
	else if (response == "Reset to default")
		prefs.ooccolor = initial(prefs.ooccolor)
	prefs.save_preferences()


	return

/// Admin verb that toggles stealth mode with a fake display name.
/client/proc/stealth()
	set category = "Admin"
	set name = "Stealth Mode"
	if (holder)
		if (holder.fakekey)
			holder.fakekey = null
		else
			var/new_key = ckeyEx(input("Enter your desired display name.", "Fake Key", key) as text|null)
			if (!new_key)	return
			if (length(new_key) >= 26)
				new_key = copytext(new_key, 1, 26)
			holder.fakekey = new_key
		log_admin("[key_name(usr)] has turned stealth mode [holder.fakekey ? "ON" : "OFF"]")
		message_admins("[key_name_admin(usr)] has turned stealth mode [holder.fakekey ? "ON" : "OFF"]", key_name_admin(usr))


/// Admin verb that causes an explosion of chosen strength at the admin's location.
/client/proc/drop_bomb() // Some admin dickery that can probably be done better -- TLE
	set category = "Special"
	set name = "Drop Bomb"
	set desc = "Cause an explosion of varying strength at your location."
	if (!check_rights(R_SPAWN))
		return
	if (!mob || !mob.loc)
		to_chat(src, "<span class = 'warning'>You can't drop a bomb here.</span>")
		return

	if (!processes.explosion || !processes.explosion.fires_at_gamestates.Find(ticker.current_state))
		to_chat(src, "<span class = 'warning'>You can't drop a bomb right now.</span>")
		return

	var/turf/epicenter = mob.loc
	var/list/choices = list("Cancel", "Small Bomb", "Medium Bomb", "Big Bomb", "Custom Bomb")
	var/choice = WWinput(src, "What size explosion would you like to produce?", "Drop Bomb", choices[1], choices)
	switch(choice)
		if ("Cancel")
			return
		if ("Small Bomb")
			explosion(epicenter, 1, 2, 3, 3)
		if ("Medium Bomb")
			explosion(epicenter, 2, 3, 4, 4)
		if ("Big Bomb")
			explosion(epicenter, 3, 5, 7, 5)
		if ("Custom Bomb")
			var/devastation_range = WWinput(src, "Devastation range (in tiles):", "Drop Bomb", 1, "num")
			var/heavy_impact_range = WWinput(src, "Heavy impact range (in tiles):", "Drop Bomb", 1, "num")
			var/light_impact_range = WWinput(src, "Light impact range (in tiles):", "Drop Bomb", 1, "num")
			var/flash_range = WWinput(src, "Flash range (in tiles):", "Drop Bomb", 1, "num")
			if (max(devastation_range, heavy_impact_range, light_impact_range, flash_range) >= 10)
				if (!check_rights(R_PERMISSIONS, 0))
					to_chat(src, "<span class = 'danger'>You need Manager+ permissions to drop a custom bomb this big.</span>")
					return
			explosion(epicenter, devastation_range, heavy_impact_range, light_impact_range, flash_range)
	message_admins("[key] creating an admin explosion at [epicenter.loc].", key)

/// Admin verb that causes an airstrike of chosen strength at the admin's location.
/client/proc/drop_airstrike()
	set category = "Special"
	set name = "Drop Airstrike"
	set desc = "Cause an airstrike of varying strength at your location."
	if (!check_rights(R_SPAWN))
		return
	if (!mob || !mob.loc)
		to_chat(src, "<span class = 'warning'>You can't drop an airstrike here.</span>")
		return

	if (!processes.explosion || !processes.explosion.fires_at_gamestates.Find(ticker.current_state))
		to_chat(src, "<span class = 'warning'>You can't drop an airstrike right now.</span>")
		return

	var/turf/epicenter = mob.loc

	var/list/aircrafts = list("Cancel", "F-16", "Su-25", "Ju 87 Stuka", "IL-2")
	var/aircraft = WWinput(src, "What kind of aircraft should use the airstrike", "Drop Airstrike", aircrafts[1], aircrafts)
	if (aircraft == "Cancel")
		return

	var/list/payloads = list("Cancel", "Rockets", "50 kg Bomb", "250 kg Bomb")
	var/payload = WWinput(src, "What kind of airstrike do you want to call in?", "Drop Airstrike", payloads[1], payloads)
	if (payload == "Cancel")
		return

	var/list/directions = list("Cancel", "NORTH", "EAST", "SOUTH", "WEST")
	var/direction = WWinput(src, "What direction do you want the airstrike to go?", "Drop Airstrike", directions[1], directions)
	if (direction == "Cancel")
		return

	epicenter.try_airstrike(key_name_admin(usr), null, aircraft, direction, payload, null, TRUE)

/// Admin verb that shows a message to everyone who can hear the object O.
/client/proc/make_sound(var/obj/O in range(7)) // -- TLE
	set category = "Special"
	set name = "Make Sound"
	set desc = "Display a message to everyone who can hear the target"
	if (O)
		var/message = sanitize(input("What do you want the message to be?", "Make Sound") as text|null)
		if (!message)
			return
		for (var/mob/V in hearers(O))
			V.show_message(message, 2)
		log_admin("[key_name(usr)] made [O] at [O.x], [O.y], [O.z]. make a sound")
		message_admins("<span class = 'notice'>[key_name_admin(usr)] made [O] at [O.x], [O.y], [O.z]. make a sound.</span>", key_name_admin(usr))


/// Admin verb that makes the controlled object say msg to everyone who can hear it.
/client/proc/object_talk(var/msg as text) // -- TLE
	set category = "Special"
	set name = "oSay"
	set desc = "Display a message to everyone who can hear the target"
	if (mob.control_object)
		if (!msg)
			return
		for (var/mob/V in hearers(mob.control_object))
			V.show_message("<b>[mob.control_object.name]</b> says: \"" + msg + "\"", 2)

/// Admin verb that restores the admin rights this client gave up.
/client/proc/readmin_self()
	set name = "Readmin self"
	set category = "Admin"

	if (deadmin_holder)
		deadmin_holder.reassociate()
		log_admin("[src] re-admined themselves.")
		message_admins("[src] re-admined themselves.", src)
		verbs -= /client/proc/readmin_self

/// Admin verb that gives up admin rights for the round after confirmation.
/client/proc/deadmin_self()
	set name = "Deadmin self"
	set category = "Admin"

	if (holder)
		if (WWinput(src, "Confirm self-deadmin for the round? You can re-admin yourself at any time.", "Deadmin Self", "Yes", list("Yes","No")) == "Yes")
			log_admin("[src] deadmined themselves.")
			message_admins("[src] deadmined themselves.")
			deadmin()
			verbs |= /client/proc/readmin_self

/// Admin verb that toggles href logging.
/client/proc/toggle_log_hrefs()
	set name = "Toggle href logging"
	set category = "Server"
	if (!holder)	return
	if (config)
		if (config.log_hrefs)
			config.log_hrefs = FALSE
			to_chat(src, "<b>Stopped logging hrefs</b>")
		else
			config.log_hrefs = TRUE
			to_chat(src, "<b>Started logging hrefs</b>")

/// Admin verb that opens the appearance editor for a chosen human.
/client/proc/change_human_appearance_admin()
	set name = "Change Mob Appearance - Admin"
	set desc = "Allows you to change the mob appearance"
	set category = "Admin"

	if (!check_rights(R_FUN)) return

	var/mob/living/human/H = input("Select mob.", "Change Mob Appearance - Admin") as null|anything in human_mob_list
	if (!H) return

	log_and_message_admins("is altering the appearance of [H].")
	H.change_appearance(APPEARANCE_ALL, usr, usr, check_species_whitelist = FALSE, _state = admin_state)


/// Admin verb that lets a chosen human with a client change their own appearance.
/client/proc/change_human_appearance_self()
	set name = "Change Mob Appearance - Self"
	set desc = "Allows the mob to change its appearance"
	set category = "Admin"

	if (!check_rights(R_FUN)) return

	var/mob/living/human/H = input("Select mob.", "Change Mob Appearance - Self") as null|anything in human_mob_list
	if (!H) return

	if (!H.client)
		to_chat(usr, "Only mobs with clients can alter their own appearance.")
		return

	switch(WWinput(src, "Do you wish for [H] to be allowed to select whitelisted races?", "Alter Mob Appearance", "No", list("Yes","No","Cancel")))
		if ("Yes")
			log_and_message_admins("has allowed [H] to change \his appearance, including races that requires whitelisting")
			H.change_appearance(APPEARANCE_ALL, H.loc, check_species_whitelist = FALSE)
		if ("No")
			log_and_message_admins("has allowed [H] to change \his appearance, excluding races that requires whitelisting.")
			H.change_appearance(APPEARANCE_ALL, H.loc, check_species_whitelist = TRUE)


//---- bs12 verbs ----

/// Admin verb that opens the moderator panel.
/client/proc/mod_panel()
	set name = "Moderator Panel"
	set category = "Admin"
/*	if (holder)
		holder.mod_panel()*/

	return

/// Admin verb that edits the appearance of a chosen human.
/client/proc/editappear()
	set name = "Edit Appearance"
	set category = "Fun"

	if (!check_rights(R_FUN))	return

	var/mob/living/human/M = WWinput(src, "Select a mob.", "Edit Appearance", WWinput_first_choice(human_mob_list), WWinput_list_or_null(human_mob_list))

	if (!istype(M, /mob/living/human))
		to_chat(usr, "<span class = 'red'>You can only do this to humans!</span>")
		return

	switch(WWinput(src, "Are you sure you wish to edit this mob's appearance?", "Edit Appearance", "Yes", list("Yes","No")))
		if ("No")
			return
	var/new_facial = WWinput(src, "Please select a facial hair color.", "Character Generation", null, "color")
	if (new_facial)
		M.r_facial = hex2num(copytext(new_facial, 2, 4))
		M.g_facial = hex2num(copytext(new_facial, 4, 6))
		M.b_facial = hex2num(copytext(new_facial, 6, 8))

	var/new_hair = WWinput(src, "Please select a hair color.", "Character Generation", null, "color")
	if (new_facial)
		M.r_hair = hex2num(copytext(new_hair, 2, 4))
		M.g_hair = hex2num(copytext(new_hair, 4, 6))
		M.b_hair = hex2num(copytext(new_hair, 6, 8))

	var/new_eyes = WWinput(src, "Please select an eye color.", "Character Generation", null, "color")
	if (new_eyes)
		M.r_eyes = hex2num(copytext(new_eyes, 2, 4))
		M.g_eyes = hex2num(copytext(new_eyes, 4, 6))
		M.b_eyes = hex2num(copytext(new_eyes, 6, 8))
		M.update_eyes()

	var/new_tone = WWinput(src, "Please select a skin tone level: 1-220 (1=albino, 35=caucasian, 150=black, 220='very' black)", "Character Generation", null, "text")

	if (new_tone)
		M.s_tone = max(min(round(text2num(new_tone)), 220), 1)
		M.s_tone =  -M.s_tone + 35

	// hair
	var/new_hstyle = WWinput(usr, "Please select a hair style.", "Grooming", WWinput_first_choice(hair_styles_list), WWinput_list_or_null(hair_styles_list))
	if (new_hstyle)
		M.h_style = new_hstyle

	// facial hair
	var/new_fstyle = WWinput(usr, "Please select a facial hair style.", "Grooming", WWinput_first_choice(facial_hair_styles_list), WWinput_list_or_null(facial_hair_styles_list))
	if (new_fstyle)
		M.f_style = new_fstyle

	var/new_gender = WWinput(usr, "Please select a gender.", "Character Generation", "Male", list("Male", "Female"))
	if (new_gender)
		if (new_gender == "Male")
			M.gender = MALE
		else
			M.gender = FEMALE
	M.update_hair()
	M.update_body()
	M.check_dna(M)

/// Admin verb that shows the player notes list.
/client/proc/playernotes()
	set name = "Show Player Info"
	set category = "Admin"
	if (holder)
		holder.PlayerNotes()

/// Admin verb that frees a slot of a fully staffed job.
/client/proc/free_slot()
	set name = "Free Job Slot"
	set category = "Admin"
	if (holder)
		var/list/jobs = list()
		for (var/datum/job/J in job_master.occupations)
			if (J.current_positions >= J.total_positions && J.total_positions != -1)
				jobs += J.title
		if (!jobs.len)
			to_chat(usr, "There are no fully staffed jobs.")
			return
		var/job = input("Please select job slot to free", "Free job slot")  as null|anything in jobs
		if (job)
			job_master.FreeRole(job)
			message_admins("A job slot for [job] has been opened by [key_name_admin(usr)]", key_name_admin(usr))
			return

var/global/list/global_colour_matrix = null

/// Admin verb that applies a colour filter to every player's screen.
/client/proc/change_colour_filter()
	set name = "Color Filter"
	set category = "Debug"
	set desc = "Apply cool colour filter to players' screens."
	var/input = input("Choose filter", "Filter") in list("normal", "black and white", "bloody", "bloody2", "sepia", "special")
	switch(input)
		if("normal")
			global_colour_matrix = null
		if("black and white")
			global_colour_matrix = list(0.33, 0.33, 0.33,\
										0.33, 0.33, 0.33,\
										0.33, 0.33, 0.33)
		if("bloody")
			global_colour_matrix = list(1, 0.33, 0.33,\
										0, 0.33, 0.33,\
										0, 0.33, 0.33)
		if("bloody2")
			global_colour_matrix = list(1, 0, 0,\
										0, 0.5, 0.5,\
										0, 0.5, 0.5)
		if("sepia")
			global_colour_matrix = list(1.3, -0.3, 1.1,\
										0, 1.3, 0.2,\
										0, 0, 0.8)
		if("special")
			global_colour_matrix = list()
			var/global_colour_matrix_temp = list()
			to_chat(src, "<span class='notice'>Input num between 0 and 1.</span>")
			for(var/i = 0, i <= 9, i++)
				switch(i)
					if(1)
						global_colour_matrix_temp += CLAMP01(input("Red to Red") as num)
					if(2)
						global_colour_matrix_temp += CLAMP01(input("Red to Green") as num)
					if(3)
						global_colour_matrix_temp += CLAMP01(input("Red to Blue") as num)
					if(4)
						global_colour_matrix_temp += CLAMP01(input("Green to Red") as num)
					if(5)
						global_colour_matrix_temp += CLAMP01(input("Green to Green") as num)
					if(6)
						global_colour_matrix_temp += CLAMP01(input("Green to Blue") as num)
					if(7)
						global_colour_matrix_temp += CLAMP01(input("Blue to Red") as num)
					if(8)
						global_colour_matrix_temp += CLAMP01(input("Blue to Green") as num)
					if(9)
						global_colour_matrix_temp += CLAMP01(input("Blue to Blue") as num)
			global_colour_matrix = global_colour_matrix_temp

/// Admin verb that restricts the server to approved players after confirmation.
/client/proc/enable_approved_only()
	set name = "Enable Approved Only"
	set category = "Server"

	if (config.useapprovedlist == TRUE)
		to_chat(src, "Server is already \"Approved Only\".")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/conf_1 = input("Are you sure you wan't to restrict the server to Approved players?") in list ("Yes", "No")
	if (conf_1 == "No")
		return
	else
		config.useapprovedlist = TRUE

/// Admin verb that opens the server to everyone after confirmation.
/client/proc/disable_approved_only()
	set name = "Disable Approved Only"
	set category = "Server"

	if (config.useapprovedlist == FALSE)
		to_chat(src, "Server is already open to everyone.")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/conf_1 = input("Are you sure you wan't to open the server to everyone?") in list ("Yes", "No")
	if (conf_1 == "No")
		return
	else
		config.useapprovedlist = FALSE

/// Admin verb that restricts whitelisted jobs to whitelisted players after confirmation.
/client/proc/enable_whitelist()
	set name = "Enable Job Whitelists"
	set category = "Server"

	if (config.use_job_whitelist == TRUE)
		to_chat(src, "Whitelisted Jobs are already restricted.")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/conf_1 = input("Are you sure you wan't to restrict the whitelisted jobs to whitelisted players?") in list ("Yes", "No")
	if (conf_1 == "No")
		return
	else
		world << SPAN_NOTICE("<font size=3>Job whitelists have been <b>enabled</b>.</font>")
		config.use_job_whitelist = TRUE

/// Admin verb that opens whitelisted jobs to everyone after confirmation.
/client/proc/disable_whitelist()
	set name = "Disable Job Whitelists"
	set category = "Server"

	if (config.use_job_whitelist == FALSE)
		to_chat(src, "Whitelisted jobs are already open to everyone.")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/conf_1 = input("Are you sure you wan't to open the whitelisted jobs to everyone?") in list ("Yes", "No")
	if (conf_1 == "No")
		return
	else
		world << SPAN_NOTICE("<font size=3>Job whitelists have been <b>disabled</b>.</font>")
		config.use_job_whitelist = FALSE


/// Admin verb that toggles unrestricted campaign joining after confirmation.
/client/proc/disable_campaign_whitelist()
	set name = "Disable Campaign Whitelist"
	set category = "Server"

	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/new_state = !disable_campaign_whitelist
	var/conf_1 = input("Are you sure you want to [new_state ? "enable" : "disable"] unrestricted campaign joining?") in list ("Yes", "No")
	if (conf_1 != "Yes")
		return
	else
		disable_campaign_whitelist = new_state
		to_chat(world, "<font size=3>Campaign faction whitelist has been <b>[new_state ? "disabled" : "enabled"]</b>. Anyone can now [new_state ? "pick their campaign faction." : "only join as whitelisted factions."]</font>")


/// Admin verb that enables the field of view mechanic.
/client/proc/enable_fov()
	set name = "Enable FOV"
	set category = "Special"

	if (config.disable_fov == FALSE)
		to_chat(src, "Field of View mechanic is already enabled.")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	config.disable_fov = FALSE
	to_chat(world, "<font size = 3>Fields of view are now <b>enabled</b>.</font>")
	return
/// Admin verb that disables the field of view mechanic.
/client/proc/disable_fov()
	set name = "Disable FOV"
	set category = "Special"

	if (config.disable_fov == TRUE)
		to_chat(src, "Field of View mechanic is already disabled.")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return
	config.disable_fov = TRUE
	to_chat(world, "<font size = 3>Fields of view are now <b>disabled</b>.</font>")
	return


/// Admin verb that deletes dead humans that have no client.
/client/proc/remove_dead_bodies()
	set name = "Remove Dead Bodies"
	set category = "Special"

	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return
	var/count=0
	for(var/mob/living/human/H in world)
		if (H.stat == DEAD && !H.client)
			qdel(H)
			count++

	message_admins("[key_name_admin(usr)] removed all the dead bodies ([count] total).", key_name_admin(usr))
	return

/// Admin verb that emits radiation at the admin's location for a set duration.
/client/proc/radiation_emission()
	set category = "Special"
	set name = "Radiation Emission"
	set desc = "Emits radiation for a set duration."
	if (!check_rights(R_SPAWN))
		return
	if (!mob || !mob.loc)
		to_chat(src, "<span class = 'warning'>You can't create a radiation emission here.</span>")
		return

	if (!processes.explosion || !processes.explosion.fires_at_gamestates.Find(ticker.current_state))
		to_chat(src, "<span class = 'warning'>You can't create a radiation emission now.</span>")
		return

	var/turf/epicenter = mob.loc
	var/range = WWinput(src, "Range (in tiles):", "Radiation Emission", 1, "num")
	var/severity = WWinput(src, "Severity (in mSv per second):", "Radiation Emission", 1, "num")
	var/duration = WWinput(src, "Duration (in seconds):", "Radiation Emission", 1, "num")

	radiation_pulse(epicenter, range, severity, duration, 0)
	message_admins("[key] created a radiation emission with size ([range]) and severity [severity] mSv in area [epicenter.loc.name], for [duration].", key)
	log_game("[key] created a radiation emission with size ([range]) and severity [severity] mSv in area [epicenter.loc.name], for [duration].")

/// Admin verb that explodes the whole map into a wasteland after confirmation.
/client/proc/nuke()
	set category = "Fun"
	set name = "Nuke the Map"
	set desc = "Spawns a large explosion and turns the whole map into a wasteland."
	if (!check_rights(R_SPAWN))
		return
	var/conf_1 = input("Are you absolutely positively sure you want to NUKE THE WHOLE MAP? This is irreversible!") in list ("Yes", "No")
	if (conf_1 == "No")
		return

	var/conf_2 = input("Seriously? THIS WILL LAG THE GAME FOR A WHILE!") in list ("Yes", "No")
	if (conf_2 == "No")
		return
	var/warning = input("Do you want to give a 30 second warning before the nuke hits?") in list ("Yes", "No")

	if (!mob || !mob.loc)
		to_chat(src, "<span class = 'warning'>You can't create a radiation emission here.</span>")
		return

	if (!processes.explosion || !processes.explosion.fires_at_gamestates.Find(ticker.current_state))
		to_chat(src, "<span class = 'warning'>You can't create a radiation emission now.</span>")
		return

	var/turf/epicenter = mob.loc
	var/warningtimer = 5
	if (warning == "Yes")
		to_chat(world, "<font size=3 color='red'><center>ATTENTION<br>A nuclear missile is incoming! Take cover!</center></font>")
		var/warning_sound = sound('sound/misc/siren.ogg', repeat = FALSE, wait = TRUE, channel = 777)
		for (var/mob/M in player_list)
			M.client << warning_sound
		warningtimer = 330
	spawn(warningtimer)
		to_chat(world, "<font size=4 color='red'>A nuclear explosion has happened! <br><i>(Game might freeze/lag for a while while processing, please wait)</i></font>")
		nuke_map(epicenter, 200, 180, 0)
		message_admins("[key] nuked the map at ([epicenter.x],[epicenter.y],[epicenter.z]) in area [epicenter.loc.name].", key)
		log_game("[key] nuked the map at ([epicenter.x],[epicenter.y],[epicenter.z]) in area [epicenter.loc.name].")


///////////////////////GC STUFF////////////////////////////////

/// Admin verb that shows a table of the time spent deleting objects by type.
/client/proc/gc_deletion_costs()
	set category = "Debug"
	set name = "GC Deletion Costs"
	set desc = "Table of time spent deleting objects, by type."
	if (!check_rights(R_DEBUG) || !processes.garbage)
		return
	var/list/snapshot = processes.garbage.profile_snapshot()
	var/html = "<html><body><h2>GC deletion costs</h2><p>Elapsed wall deciseconds (10 ds = 1 second), coarse clock; waits and nested costs included. First 128 types plus overflow. Completed qdel Destroy and collector/immediate del only; no failure classification.</p><table border='1'><tr><th>Type</th><th>Cleanup count</th><th>Total ds</th><th>Max ds</th><th>Crossed tick</th><th>Forced count</th><th>Total ds</th><th>Max ds</th><th>Crossed tick</th></tr>"
	for (var/type_name in snapshot)
		var/list/row = snapshot[type_name]
		html += "<tr><td>[html_encode(type_name)]</td>"
		for (var/field in list("cleanup_count", "cleanup_total_ds", "cleanup_max_ds", "cleanup_yielded", "forced_count", "forced_total_ds", "forced_max_ds", "forced_yielded"))
			html += "<td>[row[field]]</td>"
		html += "</tr>"
	html += "</table></body></html>"
	src << browse(html, "window=gc_deletion_costs;size=1000x600")

var/global/gc_helper_on = FALSE

/// Schedules the garbage helper to run again periodically while it is on.
/proc/start_gc_helper()
	spawn(18000)
		if (gc_helper_on)
			gc_helper()
		start_gc_helper()

/// Returns a list of deletable atoms that sit at a null location.
/proc/check_null_atoms_proc()
	if (fexists("nullobj.txt"))
		fdel("nullobj.txt")
	var/list/tmplist = list()
	for(var/obj/AM)
		if (AM.loc==null)
			if (istype(AM, /obj/covers) || istype(AM, /obj/item) || istype(AM, /obj/structure) || istype(AM, /obj/roof))
				tmplist += AM
	for(var/mob/living/AL)
		if (AL.loc==null)
			tmplist += AL
	for(var/atom/movable/M in tmplist)
		text2file("[M.type]","nullobj.txt")
	return tmplist

/// Deletes atoms at a null location, from origin if given or by searching the world.
/proc/gc_helper(var/list/origin = list())
	world.log << "Garbage Helper running..."
	var/numb = 0
	if (isemptylist(origin))
		for(var/obj/AM)
			if (AM.loc==null)
				if (istype(AM, /obj/covers) || istype(AM, /obj/item) || istype(AM, /obj/structure) || istype(AM, /obj/roof))
					del(AM)
					numb++
		for(var/mob/living/AL)
			if (AL.loc==null)
				del(AL)
				numb++
	else
		for(var/atom/movable/M in origin)
			del(M)
			numb++
	world.log << "Garbage Helper done. Deleted [numb] atoms."
	return

/// Admin verb that turns the background garbage helper on or off.
/client/proc/toggle_gc_helper()
	set category = "Debug"
	set name = "Toggle GC Helper"
	set desc = "Turn the background GC helper on or off."
	if (!check_rights(R_DEBUG))	return

	message_admins("[key_name(src)] toggled the GC helper [gc_helper_on ? "OFF" : "ON"].", key_name(src))
	log_admin("[key_name(src)] toggled the GC helper [gc_helper_on ? "OFF" : "ON"].")
	gc_helper_on = !gc_helper_on
	if (gc_helper_on)
		gc_helper()
		start_gc_helper()

/// Admin verb that runs the garbage helper once now.
/client/proc/run_gc_helper()
	set category = "Debug"
	set name = "Run GC Helper"
	set desc = "Run the GC helper once now."
	if (!check_rights(R_DEBUG))	return

	gc_helper()

/// Admin verb that finds deletable atoms at a null location and offers to remove them.
/client/proc/check_null_atoms()
	set category = "Debug"
	set name = "Check null Atoms"
	set desc = "Find deletable atoms sitting at a null location and offer to remove them."
	if (!check_rights(R_DEBUG))	return

	var/list/result = check_null_atoms_proc()
	var/resp = WWinput(src, "Found [result.len] deletable atoms at null. Remove them?", "Atoms at null", "No", list("Yes","No"))
	if (resp == "No")
		return
	else
		gc_helper(result)
