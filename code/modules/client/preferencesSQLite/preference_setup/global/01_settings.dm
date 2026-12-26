/datum/category_item/player_setup_item/player_global/settings
	name = "Settings"
	sort_order = 2

/datum/category_item/player_setup_item/player_global/settings/sanitize_preferences()
	// Ensure our preferences are lists.
	if (!istype(pref.preferences_enabled, /list))
		pref.preferences_enabled = list()
	if (!istype(pref.preferences_disabled, /list))
		pref.preferences_disabled = list()
	pref.client_fps = sanitize_client_fps(pref.client_fps)

	pref.arrange_toggles()

//	pref.lastchangelog	= sanitize_text(pref.lastchangelog, initial(pref.lastchangelog))
//	pref.default_slot	= sanitize_integer(pref.default_slot, TRUE, config.character_slots, initial(pref.default_slot))
