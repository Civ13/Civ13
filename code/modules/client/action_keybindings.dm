// Discrete actions only. Movement and held-item activation retain their paired
// key-down/key-up macros. Commands and skin IDs are never supplied by players.
/// Returns the catalog of rebindable actions with their labels and default keys per input mode.
/proc/action_keybinding_catalog()
	var/static/list/catalog
	if(!catalog)
		catalog = list(
			"prone" = list("Prone / stand", "m-intent-prone", list(), list(",")),
			"crouch" = list("Crouch / stand", "m-intent-crouch", list(), list("SHIFT+,")),
			"aim" = list("Toggle aiming mode", "toggle-gun-mode", list(), list("J", "CTRL+J")),
			"sights" = list("Use sights / drone / tank gun", "on-press-spacebar", list("Space"), list("Space")),
			"run" = list("Toggle running", "m-intent-run", list(), list("M")),
			"sprint" = list("Toggle sprinting", "m-intent-sprint", list(), list("SHIFT+M")),
			"movement" = list("Cycle speed (walk, run, sprint)", "m-intent-change", list(), list(".")),
			"defense" = list("Cycle defense intent", "defense-intent-change", list(), list("V")),
			"secondary" = list("Cycle secondary intent", "secondary-intent-change", list(), list("U")),
			"tactics" = list("Cycle tactics", "tactic-intent", list(), list("N")),
			"face" = list("Face direction", "Face-Direction", list("F"), list("F")),
			"buckle" = list("Buckle / unbuckle", "try_to_buckle", list(), list("B")),
			"equip" = list("Quick equip", "quick-equip", list("CTRL+E"), list("E", "CTRL+E")),
			"holster" = list("Holster / draw", "toggle-worn-holster", list(), list("H", "CTRL+H")),
			"attack" = list("Attack in facing direction", "attack-direction", list(), list("L", "CTRL+L")),
			"storage" = list("Open worn storage (cycle)", "open-worn-storage", list("CTRL+I"), list("I", "CTRL+I")),
			"storage_back" = list("Open backpack / back storage", "open-back-storage", list("CTRL+P"), list("P", "CTRL+P")),
			"storage_belt" = list("Open belt storage", "open-belt-storage", list("CTRL+K"), list("K", "CTRL+K")),
			"storage_clothing" = list("Open harness / webbing / pockets", "open-clothing-storage", list("CTRL+SHIFT+I"), list("SHIFT+I", "CTRL+SHIFT+I")),
			"resist" = list("Resist (escape grab, cuffs, buckle, fire)", "Resist", list("CTRL+B"), list("CTRL+B")),
			"craft" = list("Craft with nearby materials", "craft-within-reach", list("CTRL+SHIFT+C"), list("SHIFT+C", "CTRL+SHIFT+C")),
			"floor_up" = list("Go up a level (ladder, stairs, ledge, surface)", "go-up", list(), list()),
			"floor_down" = list("Go down a level (ladder, edge, tree, dive)", "go-down", list(), list()))
	return catalog

// Actions added after players had already saved bindings. Their defaults give
// way to any key a player saved for another action, so an older saved layout
// (for example prone on K) is kept instead of failing validation and resetting.
/// Returns the actions that yield to other key handling instead of consuming the key.
/proc/action_keybinding_yielding()
	return list("storage", "storage_back", "storage_belt", "storage_clothing", "resist", "craft", "sprint", "crouch", "view_left", "view_right", "view_square", "voice_radio")

// Held actions: one key per mode, with a press macro and a matching KEY+UP
// release macro (skin IDs held_<action>_1 and held_<action>_1_up). They use
// their own key family, F4-F10 and Numpad0, which no discrete action or fixed
// macro uses. Their commands are the catalog command plus -down and -up.
/// Returns the catalog of hold-to-use actions such as voice talk, with default keys.
/proc/held_keybinding_catalog()
	var/static/list/catalog
	if(!catalog)
		catalog = list(
			"voice_radio" = list("Voice: handheld/station radio (hold)", "voice-radio", list("F4"), list("F4")),
			"voice_talk" = list("Voice: talk to players in sight (hold)", "voice-talk", list("F5"), list("F5")),
			"voice_team" = list("Voice: team radio (hold)", "voice-team", list("F6"), list("F6")),
			"view_left" = list("Turn the view left (hold)", "view-left", list("F7"), list("F7")),
			"view_right" = list("Turn the view right (hold)", "view-right", list("F8"), list("F8")),
			"view_square" = list("Square the view, then north up", "view-square", list("F9"), list("F9")))
	return catalog

/// Returns the keys that can be bound to hold-to-use actions.
/proc/held_keybinding_candidates()
	return list("F4", "F5", "F6", "F7", "F8", "F9", "F10", "Numpad0")

/// Returns TRUE when action is a hold-to-use action.
/proc/action_keybinding_held(action)
	return !isnull(held_keybinding_catalog()[action])

// Every rebindable action, discrete first.
/// Returns every rebindable action, normal and hold-to-use.
/proc/action_keybinding_actions()
	return action_keybinding_catalog() + held_keybinding_catalog()

/// Returns the catalog entry for action, or null when unknown.
/proc/action_keybinding_entry(action)
	var/list/entry = action_keybinding_catalog()[action]
	return entry ? entry : held_keybinding_catalog()[action]

/// Returns TRUE when key may be bound to action in the given input mode.
/proc/action_keybinding_allowed(mode, action, key)
	if (action_keybinding_held(action))
		return key in held_keybinding_candidates()
	return key in action_keybinding_candidates(mode)

/// Returns the input modes that have separate keybindings: macro and hotkeymode.
/proc/action_keybinding_modes()
	return list("macro", "hotkeymode")

/// Returns a copy of the default keys for action in the given input mode.
/proc/action_keybinding_defaults(mode, action)
	var/list/entry = action_keybinding_entry(action)
	if (!entry || !(mode in action_keybinding_modes()))
		return list()
	var/list/keys = entry[mode == "macro" ? 3 : 4]
	return keys.Copy()

/// Returns the keys that may be assigned to actions in the given input mode, excluding reserved families.
/proc/action_keybinding_candidates(mode)
	var/list/keys = list()
	// Reserve whole key families used for movement or held activation. In
	// particular a modified binding must not shadow their release macros.
	var/list/bases = list("B", "C", "E", "F", "G", "H", "I", "J", "K", "L", "M", "N", "P", "U", "V", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", ",", ".", "Space")
	for (var/base in bases)
		for (var/modifier in list("", "CTRL+", "SHIFT+", "CTRL+SHIFT+"))
			if (mode == "macro" && modifier == "SHIFT+")
				continue
			// Typing mode gains no new unmodified text shortcuts. Existing F
			// and Space defaults are retained, including when restoring them.
			if (mode == "macro" && !length(modifier) && !(base in list("F", "Space")))
				continue
			keys += "[modifier][base]"
	return keys

/// Returns the fixed key macros in the given mode that actions may not use.
/proc/action_keybinding_reserved(mode)
	// Fixed macros whose base is also an available action key. The offline
	// skin audit fails if this set drifts. All other fixed key families are
	// excluded by action_keybinding_candidates().
	var/list/keys = list("CTRL+C", "CTRL+F", "CTRL+G", "CTRL+SHIFT+G", "CTRL+1", "CTRL+2", "CTRL+3", "CTRL+4", "5", "6", "7", "8", "9")
	if (mode == "hotkeymode")
		keys += list("C", "G", "1", "2", "3", "4")
	return keys

/datum/preferences
	// Flat, delimiter-safe records fit the existing account preferences format.
	// Missing records mean defaults; NONE explicitly unbinds a mode/action.
	var/list/action_keybindings = list()

/// Returns a sanitised map of mode and action to bound keys built from saved records, or null when invalid.
/datum/preferences/proc/action_keybinding_map(list/records)
	var/list/bindings = list()
	for (var/mode in action_keybinding_modes())
		for (var/action in action_keybinding_actions())
			bindings["[mode]/[action]"] = action_keybinding_defaults(mode, action)
	if (!islist(records) || records.len > bindings.len)
		return null
	var/list/seen = list()
	for (var/record in records)
		if (!istext(record) || length(record) > 100)
			return null
		var/list/parts = splittext(record, "/")
		if (parts.len != 3)
			return null
		var/mode = parts[1]
		var/action = parts[2]
		var/key = parts[3]
		var/slot = "[mode]/[action]"
		if (!(slot in bindings) || (slot in seen))
			return null
		seen += slot
		if (key != "NONE" && !action_keybinding_allowed(mode, action, key))
			return null
		bindings[slot] = key == "NONE" ? list() : list(key)
	var/list/claimed = list()
	for (var/slot in seen)
		var/list/slot_parts = splittext(slot, "/")
		for (var/key in bindings[slot])
			claimed += "[slot_parts[1]]/[key]"
	for (var/mode in action_keybinding_modes())
		for (var/action in action_keybinding_yielding())
			var/slot = "[mode]/[action]"
			if (slot in seen)
				continue
			var/list/kept = list()
			for (var/key in bindings[slot])
				if (!("[mode]/[key]" in claimed))
					kept += key
			bindings[slot] = kept
	for (var/mode in action_keybinding_modes())
		var/list/used = action_keybinding_reserved(mode)
		for (var/action in action_keybinding_actions())
			for (var/key in bindings["[mode]/[action]"])
				if (key in used)
					return null
				used += key
	return bindings

/// Resets saved action keybindings if they are invalid.
/datum/preferences/proc/sanitize_action_keybindings()
	if (!action_keybinding_map(action_keybindings))
		action_keybindings = list()

/// Binds key to action in the given mode, replacing conflicting bindings. Returns TRUE on success.
/datum/preferences/proc/set_action_keybinding(mode, action, key)
	if (!(mode in action_keybinding_modes()) || !(action in action_keybinding_actions()))
		return FALSE
	sanitize_action_keybindings()
	var/list/updated = action_keybindings.Copy()
	var/prefix = "[mode]/[action]/"
	for (var/record in action_keybindings)
		if (findtext(record, prefix) == 1)
			updated -= record
	// null restores defaults; NONE is an explicit unbind.
	if (!isnull(key))
		updated += "[prefix][key]"
	if (!action_keybinding_map(updated))
		return FALSE
	action_keybindings = updated
	return TRUE

// Held state, set by each held action's press and release verbs. A hold
// lapses after HELD_ACTION_MAX even if the release macro never arrives.
#define HELD_ACTION_MAX 1200 // deciseconds, two minutes

/client/var/tmp/list/held_until = list() // held action -> world.time it lapses

/// Marks a hold-to-use action as pressed or released for this client.
/client/proc/hold_action(action, down)
	if (!action_keybinding_held(action))
		return
	if (down)
		held_until[action] = world.time + HELD_ACTION_MAX
	else
		held_until -= action

/// Returns TRUE while the client is holding the given hold-to-use action.
/client/proc/action_held(action)
	var/until = held_until[action]
	return isnum(until) && world.time < until && world.time >= until - HELD_ACTION_MAX

/// Clears all held actions for this client.
/client/proc/release_held_actions()
	held_until = list()

#undef HELD_ACTION_MAX

// Held slots: the press and release macros move together. Any hold in
// progress is released first, because its old release macro is about to go.
/// Assigns the hold-to-use key macros in the skin from bindings.
/client/proc/apply_held_keybindings(list/bindings)
	release_held_actions()
	for (var/mode in action_keybinding_modes())
		for (var/action in held_keybinding_catalog())
			winset(src, "[mode].held_[action]_1", list("name" = "", "is-disabled" = "true"))
			winset(src, "[mode].held_[action]_1_up", list("name" = "", "is-disabled" = "true"))
	for (var/mode in action_keybinding_modes())
		for (var/action in held_keybinding_catalog())
			var/list/keys = bindings["[mode]/[action]"]
			if (!keys.len)
				continue
			winset(src, "[mode].held_[action]_1", list("name" = keys[1], "is-disabled" = "false"))
			winset(src, "[mode].held_[action]_1_up", list("name" = "[keys[1]]+UP", "is-disabled" = "false"))

/// Applies the player's saved action keybindings to the skin's key macros.
/client/proc/apply_action_keybindings()
	if (!prefs)
		return
	prefs.sanitize_action_keybindings()
	var/list/bindings = prefs.action_keybinding_map(prefs.action_keybindings)
	// Disable every managed slot before assigning keys, so swaps never leave
	// duplicate active names. Never replace the macro set or change UI focus.
	for (var/mode in action_keybinding_modes())
		for (var/action in action_keybinding_catalog())
			for (var/i = 1, i <= 2, i++)
				winset(src, "[mode].action_[action]_[i]", list("name" = "", "is-disabled" = "true"))
	for (var/mode in action_keybinding_modes())
		for (var/action in action_keybinding_catalog())
			var/list/keys = bindings["[mode]/[action]"]
			for (var/i = 1, i <= keys.len, i++)
				winset(src, "[mode].action_[action]_[i]", list("name" = keys[i], "is-disabled" = "false"))
	apply_held_keybindings(bindings)

/// Player verb: opens the window to change and save action keys for typing and hotkey modes.
/client/verb/configure_action_keybindings()
	set name = "Keybindings"
	set category = "OOC"
	set desc = "Change and save action keys for typing and hotkey modes."
	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!user || user.client != src || !owner || action_keybinding_editor_open)
		return
	action_keybinding_editor_open = TRUE
	edit_action_keybindings(user, owner)
	action_keybinding_editor_open = FALSE

/client/var/tmp/action_keybinding_editor_open = FALSE

/// Checks that the character session and the displayed bindings are still current.
/client/proc/action_keybinding_editor_current(mob/user, datum/preferences/owner, list/records)
	return user && mob == user && user.client == src && prefs == owner && owner.action_keybindings == records

/// Opens the keybinding lists for this client and saves confirmed changes immediately.
/client/proc/edit_action_keybindings(mob/user, datum/preferences/owner)
	var/list/modes = list("hotkeymode" = "Hotkey mode", "macro" = "Typing mode")
	var/list/mode_rows = list()
	for (var/mode_id in modes)
		mode_rows += list(picker_option(modes[mode_id], value = mode_id))
	mode_rows += list(picker_option("Restore all defaults", value = "restore_all"))
	var/list/operations = list(
		picker_option("Change key", value = "change"),
		picker_option("Unbind", value = "unbind"),
		picker_option("Restore defaults", value = "restore"))
	while (user && mob == user && user.client == src && prefs == owner)
		owner.sanitize_action_keybindings()
		var/list/records = owner.action_keybindings
		var/mode = pick_option(user, "Choose the mode to edit. Changes save immediately. Movement, chat, menu and held activation keys are reserved.", "Keybindings", mode_rows)
		if (!mode || !action_keybinding_editor_current(user, owner, records))
			return
		if (mode == "restore_all")
			var/answer = alert(src, "Restore all action keys in both modes?", "Keybindings", "Restore", "Cancel")
			if (!action_keybinding_editor_current(user, owner, records))
				return
			if (answer == "Restore")
				owner.action_keybindings = list()
				apply_action_keybindings()
				owner.save_preferences()
			continue
		var/list/bindings = owner.action_keybinding_map(records)
		var/list/action_rows = list()
		var/list/action_labels = list()
		for (var/action in action_keybinding_actions())
			var/list/entry = action_keybinding_entry(action)
			var/list/keys = bindings["[mode]/[action]"]
			var/label = "[entry[1]] ([keys.len ? jointext(keys, ", ") : "Unbound"])"
			action_labels[action] = label
			action_rows += list(picker_option(label, value = action))
		var/action = pick_option(user, "Choose an action. Current keys are shown in parentheses.", "Keybindings: [modes[mode]]", action_rows)
		if (!action_keybinding_editor_current(user, owner, records))
			return
		if (!action)
			continue
		var/label = action_labels[action]
		var/operation = pick_option(user, "Changing a key replaces this action's aliases in this mode. Unbind another action first to free its key.", label, operations)
		if (!action_keybinding_editor_current(user, owner, records))
			return
		if (!operation)
			continue
		var/key = null
		if (operation == "change")
			var/list/available = action_keybinding_held(action) ? held_keybinding_candidates() : action_keybinding_candidates(mode)
			available -= action_keybinding_reserved(mode)
			for (var/other in action_keybinding_actions())
				if (other != action)
					available -= bindings["[mode]/[other]"]
			var/list/key_rows = list()
			for (var/available_key in available)
				key_rows += list(picker_option(available_key))
			key = pick_option(user, "Choose a key. Reserved keys and keys assigned to another action are omitted.", label, key_rows)
			if (!action_keybinding_editor_current(user, owner, records))
				return
			if (!key)
				continue
		else if (operation == "unbind")
			key = "NONE"
		// The preference setter revalidates the selected key against the other actions.
		if (!owner.set_action_keybinding(mode, action, key))
			to_chat(src, SPAN_WARNING("That key conflicts with another action. Unbind it first, or restore all defaults."))
			continue
		apply_action_keybindings()
		owner.save_preferences()
		to_chat(src, SPAN_NOTICE("Action keybindings saved. Use OOC > Keybindings to view or change them."))
