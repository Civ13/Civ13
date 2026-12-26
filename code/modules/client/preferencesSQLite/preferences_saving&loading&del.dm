// Runtime state a load must not reset: an admin mute and the last address stay
// while a cached datum reloads for a player back from another region.
var/list/forbidden_pref_save_varnames = list("client_ckey", "last_id", "last_ip", "muted")

// Every region of a shard group keeps one preferences file per account beside
// the region folders, so settings, tutorial progress and HUD choices travel with
// the player from region to region. A lone server keeps SQL/charprefs.txt.
/// Returns the shared preferences location for account, or null when sharing is unavailable.
/proc/shared_prefs_path(account)
	if (!istext(account) || !length(account) || account != ckey(account))
		return null
	if (!shard_group || !shard_group.enabled || !region_id_valid(shard_group.region))
		return null
	return "../shared-prefs/[copytext(account, 1, 2)]/[account].txt"

// The gateway writes too: players open Settings and character setup there.
// Only the fresh preferences it makes for an account it finds nothing of are
// not written on their own (preferences/New()).
/// Returns TRUE when this server may write shared preferences.
/proc/shared_prefs_writable()
	return shard_group && shard_group.enabled

/// Returns TRUE when this server only passes players on to their lands.
/proc/shared_prefs_gateway()
	return shard_group && shard_group.enabled && shard_group.kind == "GATEWAY"

// The rows of one account's file in the shape the loaders walk: the row, then
// an empty end (they stop one short of the last entry, as for charprefs.txt).
/// Returns the preference rows parsed from shared preferences text.
/proc/shared_prefs_rows(text)
	if (!istext(text) || !length(text))
		return list()
	text = replacetext(replacetext(text, ascii2text(13), ""), "\n", "")
	var/end = findtext(text, "|||")
	if (end)
		text = copytext(text, 1, end)
	if (!length(text))
		return list()
	return list(text, "")

/// Returns the preference rows stored in the file at path.
/proc/charprefs_file_rows(path)
	if (!fexists(path))
		return list()
	var/text = file2text(path)
	if (!istext(text) || !length(text))
		return list()
	return splittext(replacetext(text, ascii2text(13), ""), "|||\n")

/// Returns the row in rows that belongs to account, or null.
/proc/charprefs_row_for(list/rows, account)
	for (var/i = 1, i < rows.len, i++)
		var/list/fields = splittext(rows[i], ";")
		if (fields[1] == account)
			return rows[i]
	return null

// Replaces the account's file without ever leaving it missing, so another
// region reading it mid-write never falls back to an older regional copy.
/// Writes row as the shared preferences of account. Returns TRUE on success.
/proc/write_shared_prefs(account, row)
	var/path = shared_prefs_path(account)
	if (!path || !shared_prefs_writable() || !istext(row))
		return FALSE
	return account_file_write(path, "[row]|||")

// Before an account has its shared file, its settings are in each region's own
// SQL/charprefs.txt, searched in account_region_copies order.
/// Returns this player's preferences row from another region's copy, or null.
/datum/preferences/proc/regional_charprefs_row()
	for (var/path in account_region_copies("SQL/charprefs.txt"))
		var/row = charprefs_row_for(charprefs_file_rows(path), client_ckey)
		if (row)
			return row
	return null

// The stored rows this account loads from: its shared file in a shard group
// (seeded from a regional row until it is first written), else charprefs.txt.
/// Returns the stored preference rows, from shared storage when available.
/datum/preferences/proc/stored_charprefs()
	var/path = shared_prefs_path(client_ckey)
	if (!path)
		return charprefs_file_rows("SQL/charprefs.txt")
	if (fexists(path))
		return shared_prefs_rows(file2text(path))
	var/row = regional_charprefs_row()
	return row ? list(row, "") : list()

/// Returns TRUE when saved preferences exist for this player in l_charprefs.
/datum/preferences/proc/preferences_exist(var/list/l_charprefs = list())
	if (isemptylist(l_charprefs))
		return FALSE
	return !!charprefs_row_for(l_charprefs, client_ckey)

/// Loads this player's saved preferences. Returns FALSE when they cannot be loaded.
/datum/preferences/proc/load_preferences(var/list/charprefs = list())

	if (!client_ckey)
		return FALSE
	if (isemptylist(charprefs))
		charprefs = stored_charprefs()

	var/done1 = FALSE
	var/table = 0
	for (var/i=1;i<charprefs.len;i++)
		var/list/charprefs2 = splittext(charprefs[i], ";")
		if (charprefs2[1] == client_ckey)
			done1 = TRUE
			table = charprefs2[2]

	if (!done1)
		return FALSE

	var/list/key_val_pairs = splittext(table, "&")

	for (var/key_val_pair in key_val_pairs)
		var/keyval_list = splittext(key_val_pair, "=")
		var/key = keyval_list[1]
		var/val = keyval_list[2]
		if (key != "clientprefs_enabled" && key != "clientprefs_disabled")
			key_val_pairs -= key_val_pair
			if (findtext(val, "{"))
				key_val_pairs[key] = list()
				var/list = replacetext(replacetext(val, "{", ""), "}", "")
				list = (key == "traits" && !length(list)) ? list() : splittext(list, "|")
				for (var/something in list)
					key_val_pairs[key] += something
			else
				key_val_pairs[key] = val

	// A cached datum still holds what this world last knew. The loop below only
	// puts numbers and text back to their defaults, so clear the rest here.
	preferences_enabled = list()
	preferences_disabled = list()
	toggles_on = list()
	cursor = null

	for (var/varname in vars)
		if (key_val_pairs.Find(varname))
			if (isnum(vars[varname])) // if the initial var is a num
				vars[varname] = text2num(key_val_pairs[varname])
			else
				vars[varname] = key_val_pairs[varname]
		else // reset to default, getting rid of previous setting
			if ((isnum(vars[varname]) || istext(vars[varname])) && !forbidden_pref_save_varnames.Find(varname))
				vars[varname] = initial(vars[varname])

	preferences_enabled = toggles_on - preferences_disabled
	arrange_toggles()
	restore_picture_settings()
	client_fps = sanitize_client_fps(client_fps)
	if (client && client.prefs == src)
		client.apply_client_fps_preference()

	var/trait_error = get_trait_selection_error(traits)
	if (trait_error && client)
		to_chat(client, SPAN_WARNING("Character traits need attention: [trait_error] Your saved choices have been preserved."))

	sanitize_action_keybindings()
	if (client && client.prefs == src)
		client.apply_action_keybindings()

	update_setup()

	return TRUE

/// Saves this player's preferences. Returns FALSE when they cannot be saved.
/datum/preferences/proc/save_preferences(var/list/charprefs = list())

	if (!client || !client_ckey || !client.key)
		return FALSE

	if (real_name == "PLACEHOLDER")
		real_name = "[capitalize(client.key)]"

	if (client && real_name == capitalize(client.key))
		real_name = random_name(gender,species)

	toggles_on = toggles_turned_on()
	var/list/vars_to_save = list("preferences_disabled", "toggles_on", "map_icon_size", "map_zoom_mode", "UI_style", "UI_file", "UI_useborder", "UI_style_color", "UI_style_alpha", "hud_scale", "hud_layout", "hover_text_scale", "hover_text_enabled", "hover_text_bottom", "context_display_login", "tap_step", "tap_step_told", "craft_makeable_only", "craft_pinned", "first_choices_done", "tutorial_state", "tutorial_done", "survival_hints_seen", "lobby_music_volume", "chat_translate_mode", "chat_translate_lang", "chat_translate_scope", "client_fps", "cursor", "real_name", "be_random_name", "be_random_body", "gender", "age", "b_type", "h_style", "hair_color", "facial_color", "eye_color", "r_hair", "g_hair", "b_hair", "f_style", "r_facial", "g_facial", "b_facial", "s_tone", "r_skin", "g_skin", "b_skin", "r_eyes", "g_eyes", "b_eyes", "traits", "crew_posts", "birth_chart", "martial_school")

	vars_to_save += "action_keybindings"
	// Preserve legacy choices, including invalid entries, until explicitly edited.

	var/params = ""
	for (var/key in vars_to_save)
		if (!vars.Find(key))
			continue
		var/val = vars[key]
		if (vars[key] == initial(vars[key]))
			continue
		if (params != "")
			params += "&"
		if (islist(val))
			params += "[key]={"
			if (key == "traits")
				// Value comparison loses separators for duplicate legacy choices.
				for (var/i = 1, i <= val:len, i++)
					params += "[val[i]]"
					if (i < val:len)
						params += "|"
			else
				for (var/x in val)
					params += "[x]"
					if (x != val[val:len])
						params += "|"
			params += "}"
		else
			params += "[key]=[val]"

	if (dd_hassuffix(params, ";"))
		params = copytext(params, 1, length(params))


	if (dd_hassuffix(params, ";"))
		params = copytext(params, 1, length(params))
	if (shared_prefs_path(client_ckey))
		return write_shared_prefs(client_ckey, "[client_ckey];[params]")
	var/F = file("SQL/charprefs.txt")
	var/done1 = FALSE
	if (isemptylist(charprefs))
		charprefs = splittext(file2text(F), "|||\n")
	for (var/i=1;i<charprefs.len;i++)
		var/list/charprefs2 = splittext(charprefs[i], ";")
		if (charprefs2[1] == client_ckey)
			charprefs[i] = "[client_ckey];[params]"
			done1 = TRUE
	if (!done1)
		text2file("[client_ckey];[params]|||",F)
	else
		fdel(F)
		for (var/i=1;i<charprefs.len;i++)
			text2file("[charprefs[i]]|||", F)
	return
