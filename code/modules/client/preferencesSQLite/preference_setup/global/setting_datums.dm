var/list/_client_preferences
var/list/_client_preferences_by_key
var/list/_client_preferences_by_type

/// Returns the list of all client preference datums, building it on first use.
/proc/get_client_preferences()
	if (!_client_preferences)
		_client_preferences = list()
		for (var/ct in subtypesof(/datum/client_preference))
			var/datum/client_preference/client_type = ct
			if (initial(client_type.description))
				_client_preferences += new client_type()
	return _client_preferences

/// Returns the client preference datum with the given key.
/proc/get_client_preference_by_key(var/preference)
	if (!_client_preferences_by_key)
		_client_preferences_by_key = list()
		for (var/ct in get_client_preferences())
			var/datum/client_preference/client_pref = ct
			_client_preferences_by_key[client_pref.key] = client_pref
	return _client_preferences_by_key[preference]

/// Returns the client preference datum of the given type.
/proc/get_client_preference_by_type(var/preference)
	if (!_client_preferences_by_type)
		_client_preferences_by_type = list()
		for (var/ct in get_client_preferences())
			var/datum/client_preference/client_pref = ct
			_client_preferences_by_type[client_pref.type] = client_pref
	return _client_preferences_by_type[preference]

/datum/client_preference
	var/description
	var/key
	var/enabled_by_default = TRUE
	var/enabled_description = "Yes"
	var/disabled_description = "No"

/// Returns TRUE when preference_mob may toggle this preference. Always allowed by default.
/datum/client_preference/proc/may_toggle(var/mob/preference_mob)
	return TRUE

/// Hook called after this preference is toggled for preference_mob. Does nothing by default.
/datum/client_preference/proc/toggled(var/mob/preference_mob, var/enabled)
	return

/*********************
* Player Preferences *
*********************/

/datum/client_preference/show_chat_overlays
	description ="Show chat overlays"
	key = "CHAT_OVERLAY"

/datum/client_preference/show_tips
	description ="Show tips"
	key = "CHAT_TIPS"

/datum/client_preference/play_admin_midis
	description ="Play admin midis"
	key = "SOUND_MIDI"

/datum/client_preference/play_admin_midis/toggled(var/mob/new_player/preference_mob, var/enabled)
	if (!enabled)
		preference_mob << sound(null, channel = 777)

/datum/client_preference/play_lobby_music
	description ="Play lobby music"
	key = "SOUND_LOBBY"

/datum/client_preference/play_lobby_music/toggled(var/mob/new_player/preference_mob, var/enabled)
	if (!preference_mob || !preference_mob.client)
		return

	if (enabled)
		if (istype(preference_mob))
			preference_mob.client.playtitlemusic()
	else
		preference_mob.client.stoptitlemusic()

/*
/datum/client_preference/play_ambiance
	description ="Play ambience"
	key = "SOUND_AMBIENCE"

/datum/client_preference/play_ambiance/toggled(var/mob/preference_mob, var/enabled)
	if (!enabled)
		preference_mob << sound(null, repeat = FALSE, wait = FALSE, volume = FALSE, channel = 1)
		preference_mob << sound(null, repeat = FALSE, wait = FALSE, volume = FALSE, channel = 2)
*/
/datum/client_preference/play_danger_music
	description ="Play music that follows the danger (Outbreak)"
	key = "SOUND_AMBIENCE"

/datum/client_preference/play_danger_music/toggled(var/mob/preference_mob, var/enabled)
	if (!enabled)
		outbreak_music_stop(preference_mob?.client)

/datum/client_preference/ghost_ears
	description ="Ghost ears"
	key = "CHAT_GHOSTEARS"
	enabled_description = "All Speech"
	disabled_description = "Nearby"

/datum/client_preference/ghost_sight
	description ="Ghost sight"
	key = "CHAT_GHOSTSIGHT"
	enabled_description = "All Emotes"
	disabled_description = "Nearby"

// Wild and farm animals bark, moo and chirp all over the map. Ghosts who
// see all emotes can keep player emotes while hearing animals only nearby.
/datum/client_preference/ghost_animals
	description ="Ghost animal noises"
	key = "CHAT_GHOSTANIMALS"
	enabled_description = "All Animals"
	disabled_description = "Nearby"

/datum/client_preference/ghost_radio
	description ="Ghost radio"
	key = "CHAT_GHOSTRADIO"
	enabled_description = "All Chatter"
	disabled_description = "Nearby"

/datum/client_preference/chat_tags
	description ="Chat tags"
	key = "CHAT_SHOWICONS"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_typing_indicator
	description ="Typing indicator"
	key = "SHOW_TYPING"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_typing_indicator/toggled(var/mob/preference_mob, var/enabled)
	if (!enabled)
		preference_mob.set_typing_indicator(0)

/datum/client_preference/dynamic_aiming_cross
	description = "Dynamic aiming cross"
	key = "SHOW_DYN_CROSS"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_ooc
	description ="OOC chat"
	key = "CHAT_OOC"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_looc
	description ="LOOC chat"
	key = "CHAT_LOOC"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_tooc
	description ="Team OOC chat"
	key = "CHAT_TOOC"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_dsay
	description ="Dead chat"
	key = "CHAT_DEAD"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/show_progress_bar
	description ="Progress Bar"
	key = "SHOW_PROGRESS"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/fit_viewport
	description = "Auto-adjust game screen"
	key = "FIT_VIEWPORT"
	enabled_description = "Yes"
	disabled_description = "No"

// Off by default, so every player starts on the widescreen view.
/datum/client_preference/square_view
	description = "Square game view (small monitors)"
	key = "SQUARE_VIEW"
	enabled_by_default = FALSE
	enabled_description = "Yes"
	disabled_description = "No"

/datum/client_preference/square_view/toggled(var/mob/preference_mob, var/enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.apply_default_view()

// The soft drop shadow is a full-viewport filter redrawn every client frame.
// Turning it off is the cheapest graphics saving for slower computers.
/datum/client_preference/ambient_occlusion
	description = "Ambient occlusion (turn off for higher FPS)"
	key = "AMBIENT_OCCLUSION"
	enabled_description = "On"
	disabled_description = "Off"

/datum/client_preference/ambient_occlusion/toggled(var/mob/preference_mob, var/enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.refresh_ambient_occlusion()

/datum/client_preference/water_reflections
	description = "Water reflections in the 2.5D view (turn off for higher FPS)"
	key = "WATER_REFLECTIONS"
	enabled_description = "On"
	disabled_description = "Off"

// Root-lit trees composite the game, lighting, roof and weather planes through
// extra full-screen passes. Off falls back to per-tree presentation.
/datum/client_preference/root_lit_trees
	description = "Root-lit tree shading (turn off for higher FPS)"
	key = "ROOT_LIT_TREES"
	enabled_description = "On"
	disabled_description = "Off"

/datum/client_preference/root_lit_trees/toggled(var/mob/preference_mob, var/enabled)
	if (preference_mob && preference_mob.client)
		preference_mob.client.los_dirty = TRUE
		preference_mob.client.reconcile_geometric_los()

/********************
* Admin Preferences *
********************/
/datum/client_preference/admin/may_toggle(var/mob/preference_mob)
	return check_rights(R_ADMIN, FALSE, preference_mob)

/datum/client_preference/admin/show_attack_logs
	description = "Attack Log Messages"
	key = "CHAT_ATTACKLOGS"
	enabled_description = "Show"
	disabled_description = "Hide"
	enabled_by_default = FALSE

/datum/client_preference/admin/show_debug_logs
	description = "Debug Log Messages"
	key = "CHAT_DEBUGLOGS"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/admin/show_chat_prayers
	description = "Chat Prayers"
	key = "CHAT_PRAYER"
	enabled_description = "Show"
	disabled_description = "Hide"

/datum/client_preference/holder/may_toggle(var/mob/preference_mob)
	return preference_mob && preference_mob.client && preference_mob.client.holder

/datum/client_preference/holder/play_adminhelp_ping
	description = "Adminhelps"
	key = "SOUND_ADMINHELP"
	enabled_description = "Hear"
	disabled_description = "Silent"
