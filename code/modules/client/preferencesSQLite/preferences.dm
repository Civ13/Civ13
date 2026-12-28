//This file was auto-corrected by findeclaration.exe on 25.5.2012 20:42:33
#define GLOBAL_SLOT 99

var/list/preferences_datums = list()

/datum/preferences

	//non-preference stuff
	var/muted = FALSE
	var/last_ip
	var/last_id

	//game-preferences
	var/ooccolor = "#010000"			//Whatever this is set to acts as 'reset' color and is thus unusable as an actual custom color
	// Only a value that differs from its default is saved, so players who never
	// picked a HUD style follow these defaults and a picked style stays picked.
	var/UI_style = "ConsoleStyle"
	var/UI_file = 'icons/mob/screen/ConsoleStyle.dmi'
	var/UI_useborder = FALSE
	var/UI_style_color = "#FFFFFF"
	var/UI_style_alpha = 255
	var/lobby_music_volume = 30
	// Chat translation (code/modules/chat/chat_translate.dm): "off", "demand" or
	// "auto", the reading language and the automatic speaker scope. "" until the player picks one.
	var/chat_translate_mode = ""
	var/chat_translate_lang = ""
	var/chat_translate_scope = ""
	var/client_fps = DEFAULT_CLIENT_FPS
	var/cursor = null

	//character preferences
	var/real_name = "John Doe"						//our character's name
	var/be_random_name = FALSE				//whether we are a random name every round
	var/be_random_body = FALSE				//whether we get a random body every round
	var/gender = MALE					//gender of character (well duh)

	var/body_build = "Default"			//character body build name
	var/age = 25						//age of character

	var/b_type = "A+"					//blood type (not-chooseable)
	var/h_style = "Short Hair"				//Hair type
	var/hair_color = "Black"
	var/facial_color = "Black"
	var/eye_color = "Black"
	var/r_hair = FALSE						//Hair color
	var/g_hair = FALSE						//Hair color
	var/b_hair = FALSE						//Hair color
	var/f_style = "Shaved"				//Face hair type
	var/r_facial = FALSE					//Face hair color
	var/g_facial = FALSE					//Face hair color
	var/b_facial = FALSE					//Face hair color
	var/s_tone = FALSE						//Skin tone

	var/r_skin = FALSE						//Skin color
	var/g_skin = FALSE						//Skin color
	var/b_skin = FALSE						//Skin color

	var/r_eyes = FALSE						//Eye color
	var/g_eyes = FALSE						//Eye color
	var/b_eyes = FALSE						//Eye color
	var/species = "Human"			   //Species datum to use.

	var/list/traits = list()
	var/birth_chart = "random" // a sign id, or "random" to be drawn at birth (birth_charts.dm)
	var/martial_school = "none" // a school id, or "none" (martial_setup.dm)

	//Mob preview
	var/list/preview_icons = list()
	var/list/preview_icons_front = list()
	var/list/preview_icons_back = list()
	var/list/preview_icons_east = list()
	var/list/preview_icons_west = list()

	var/client/client = null
	var/client_ckey = null
	var/tmp/discord_made = FALSE // made on the page inside Discord, whose players are all verified (agent_discord_lobby.dm)

	var/datum/category_collection/player_setup_collection/player_setup

	var/list/preferences_enabled = list("CHAT_OVERLAY","CHAT_TIPS","SOUND_MIDI", "SOUND_LOBBY", "SOUND_AMBIENCE",
		"CHAT_GHOSTEARS", "CHAT_GHOSTSIGHT", "CHAT_GHOSTANIMALS", "CHAT_GHOSTRADIO", "CHAT_SHOWICONS",
		"SHOW_TYPING", "SHOW_DYN_CROSS", "CHAT_OOC", "CHAT_LOOC", "CHAT_DEAD", "SHOW_PROGRESS",
		"FIT_VIEWPORT", "AMBIENT_OCCLUSION", "WATER_REFLECTIONS", "ROOT_LIT_TREES", "CHAT_DEBUGLOGS", "CHAT_PRAYER", "SOUND_ADMINHELP", "ORBIT_SKY")

	var/list/preferences_disabled = list()
	// The toggles that are on though they are off by default, as saved. The
	// other toggles that are on need no record: they are not in preferences_disabled.
	var/list/toggles_on = list()

	// The map's icon size and zoom mode in the skin (interface.dm). -1 and ""
	// until the player picks one, which leaves what their client has.
	var/map_icon_size = -1
	var/map_zoom_mode = ""

/datum/preferences/New(client/C)

	player_setup = new(src)
	if (istype(C))
		client = C
		client_ckey = C.ckey

		var/list/charprefs = stored_charprefs()
		if (preferences_exist(charprefs))
			load_preferences(charprefs)
			// The first visit after the shared file: seed it from the regional row.
			var/shared = shared_prefs_path(client_ckey)
			if (shared && !fexists(shared))
				save_preferences()
		else
			real_name = random_name(gender, species)
			// Only brand new players are walked through the tutorial.
			tutorial_state = TUTORIAL_ACTIVE
			arrange_toggles()
			if (!shared_prefs_gateway())
				save_preferences(charprefs)

/datum/preferences/Del()
	save_preferences()
	..()

/// Puts every toggle in the enabled or the disabled list, by its default when it is in neither, and drops toggles that no longer exist.
/datum/preferences/proc/arrange_toggles()
	var/list/known = list()
	for (var/datum/client_preference/toggle in get_client_preferences())
		known += toggle.key
		if ((toggle.key in preferences_enabled) || (toggle.key in preferences_disabled))
			continue
		if (toggle.enabled_by_default)
			preferences_enabled += toggle.key
		else
			preferences_disabled += toggle.key
	preferences_enabled &= known
	preferences_disabled &= known

/// Returns the keys of the toggles that are on though they are off by default.
/datum/preferences/proc/toggles_turned_on()
	var/list/turned_on = list()
	for (var/datum/client_preference/toggle in get_client_preferences())
		if (!toggle.enabled_by_default && (toggle.key in preferences_enabled))
			turned_on += toggle.key
	return turned_on

// Files are saved as their path, which is only text when it is read back.
/// Turns the saved cursor and HUD style back into their files after a load.
/datum/preferences/proc/restore_picture_settings()
	if (istext(cursor))
		var/saved = cursor
		cursor = null
		for (var/file in list('icons/effects/red_cursors.dmi', 'icons/effects/green_cursors.dmi', 'icons/effects/white_cursors.dmi', 'icons/misc/pointer.dmi'))
			if ("[file]" == saved)
				cursor = file
				break
	var/datum/hud/style = global.HUDdatums ? global.HUDdatums[UI_style] : null
	if (style)
		UI_file = style.icon

/// Updates every part of the player setup.
/datum/preferences/proc/update_setup()
	player_setup.update_setup()

/// Opens the character setup window for user.
/datum/preferences/proc/ShowChoices(mob/user)
	if (!user || !user.client)	return

	if (!get_mob_by_key(client_ckey))
		to_chat(user, "<span class='danger'>No mob exists for the given client!</span>")
		return

	ui_interact(user)

/// Handles a link click from the preferences window sent by a new player.
/datum/preferences/proc/process_link(mob/user, list/href_list)
	if (!user)	return

	if (!istype(user, /mob/new_player))	return

	ShowChoices(usr)
	return TRUE

/datum/preferences/Topic(href, list/href_list)
	if (..())
		return TRUE

	// after global prefs are reloaded
	spawn (1.1)
		ShowChoices(usr)

	return TRUE

/// Copies these preferences onto human character. Returns FALSE when the trait selection is invalid.
/datum/preferences/proc/copy_to(mob/living/human/character, safety = FALSE)
	if (get_trait_selection_error(traits))
		return FALSE
	// Sanitizing rather than saving as someone might still be editing when copy_to occurs.
	player_setup.sanitize_setup()
	if (be_random_name)
		real_name = random_name(gender,species)

	character.real_name = real_name

	if (character.dna)
		character.dna.real_name = character.real_name

	character.gender = gender
	character.age = age
	character.b_type = b_type

	character.r_eyes = r_eyes
	character.g_eyes = g_eyes
	character.b_eyes = b_eyes

	character.r_hair = r_hair
	character.g_hair = g_hair
	character.b_hair = b_hair

	character.r_facial = r_facial
	character.g_facial = g_facial
	character.b_facial = b_facial

	character.r_skin = r_skin
	character.g_skin = g_skin
	character.b_skin = b_skin

	character.s_tone = s_tone

	// Copy choices so regional runtime changes cannot rewrite saved preferences.
	character.traits = traits.Copy()
	character.traits_dirty = TRUE
	// A chosen birth sign counts only for a verified account, checked now (birth_charts.dm).
	character.birth_chart_wish = birth_chart_choice_allowed(client, birth_chart) || discord_made && birth_chart_valid(birth_chart) ? birth_chart : null
	// A martial school to follow from birth, if its era has come (martial_setup.dm).
	character.martial_school_wish = martial_setup_choice_valid(martial_school) && martial_school != "none" ? martial_school : null
	character.h_style = h_style
	character.f_style = f_style
	if (character.find_trait("Baldness"))
		character.h_style = "Bald"
		character.h_growth = 0
	else
		character.h_growth = hair_styles_list[h_style].growth
	if(character.gender == MALE)
		character.f_growth = facial_hair_styles_list[f_style].growth



	//Debugging report to track down a bug, which randomly assigned the plural gender to people.
	if (character.gender in list(PLURAL, NEUTER))
		if (isliving(src)) //Ghosts get neuter by default
			message_admins("[character] ([character.ckey]) has spawned with their gender as plural or neuter. Please notify coders.", character.ckey)
			character.gender = MALE

	return TRUE

/// Returns whether the preference (a key or type) is enabled for this client.
/client/proc/is_preference_enabled(var/preference)

	if (ispath(preference))
		var/datum/client_preference/cp = get_client_preference_by_type(preference)
		preference = cp.key
	if (prefs)
		return (preference in prefs.preferences_enabled)
	else
		return FALSE

// Keep the supported targets in one place for stored values and the chooser.
/// Returns the frame rates a client may choose.
/proc/client_fps_choices()
	return list(30, 60, 100, 120, 144, 165, 240)

/// Returns value if it is an allowed frame rate, otherwise the default.
/proc/sanitize_client_fps(value)
	if (!isnum(value) || !(value in client_fps_choices()))
		return DEFAULT_CLIENT_FPS
	return value

/// Applies the player's chosen frame rate to the client.
/client/proc/apply_client_fps_preference()
	if (prefs)
		prefs.client_fps = sanitize_client_fps(prefs.client_fps)
		fps = prefs.client_fps
	else
		fps = DEFAULT_CLIENT_FPS

/// Gives the map the icon size and zoom mode this player picked, in whichever region that was.
/client/proc/apply_map_scale_preferences()
	if (!prefs)
		return
	if (prefs.map_icon_size in list(0, 32, 48, 64, 96, 128))
		winset(src, "mapwindow.map", "icon-size=[prefs.map_icon_size]")
	if (prefs.map_zoom_mode in list("normal", "distort", "blur"))
		winset(src, "mapwindow.map", "zoom-mode=[prefs.map_zoom_mode]")

/// Sets the preference (a key or type) to set_preference for this client and saves it.
/client/proc/set_preference(var/preference, var/set_preference)
	var/datum/client_preference/cp
	if (ispath(preference))
		cp = get_client_preference_by_type(preference)
	else
		cp = get_client_preference_by_key(preference)

	if (!cp)
		return FALSE
	// The lists hold keys (is_preference_enabled() looks a key up): a type stored here was never found again.
	preference = cp.key

	var/enabled
	if (set_preference && !(preference in prefs.preferences_enabled))
		prefs.preferences_enabled  += preference
		prefs.preferences_disabled -= preference
		enabled = TRUE
		. = TRUE
	else if (!set_preference && (preference in prefs.preferences_enabled))
		prefs.preferences_enabled  -= preference
		prefs.preferences_disabled |= preference
		enabled = FALSE
		. = TRUE
	if (.)
		cp.toggled(mob, enabled)

	for (var/client/C in clients)
		if (C.ckey == prefs.client_ckey)
			C.onload_preferences(preference)

	prefs.save_preferences()

/// Returns whether the preference is enabled for this mob's client. FALSE without a client.
/mob/proc/is_preference_enabled(var/preference)
	if (!client)
		return FALSE
	return client.is_preference_enabled(preference)

/// Sets the preference for this mob's client. Returns FALSE without a client or preferences.
/mob/proc/set_preference(var/preference, var/set_preference)
	if (!client)
		return FALSE
	if (!client.prefs)
		log_debug("Client prefs found to be null for mob [src] and client [ckey], this should be investigated.")
		return FALSE

	return client.set_preference(preference, set_preference)

/client/var/initially_loaded_preferences = FALSE
/// Applies the effects of a preference after it loads, such as starting lobby music.
/client/proc/onload_preferences(var/preference)
	if (initially_loaded_preferences)
		if (preference == "SOUND_LOBBY")
			var/datum/client_preference/cp = get_client_preference_by_type(/datum/client_preference/play_lobby_music)
			if (isnewplayer(mob))
				if (is_preference_enabled(cp.key))
					playtitlemusic()
				else
					stoptitlemusic()
	else
		initially_loaded_preferences = TRUE
