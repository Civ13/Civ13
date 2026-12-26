#define TRUE 1
#define FALSE 0
#define SPAN_WARNING(T) T
#define SPAN_NOTICE(T) T
#define DEFAULT_CLIENT_FPS 100
/world
	maxx = 1
	maxy = 1
	maxz = 1
	visibility = 0
	hub = ""
	hub_password = ""
var/list/keybinding_failures = list()
var/datum/shard_group/shard_group
/datum/shard_group
	var/enabled = FALSE
	var/region
	var/mainland
	var/kind
	var/list/order
	var/list/peers
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return 0
/world/IsBanned(key, address, computer_id, type, real_bans_only)
	return TRUE
/world/Error(exception/e)
	world.log << "FAIL runtime: [e] [e.file]:[e.line]"
	del(world)
/proc/isemptylist(list/L)
	return !islist(L) || !L.len
/proc/dd_hassuffix(text, suffix)
	return copytext(text, length(text) - length(suffix) + 1) == suffix
/proc/sanitize_client_fps(value)
	return value
/proc/get_trait_selection_error(list/traits)
	return null
/proc/to_chat(target, text)
	return
/proc/capitalize(text)
	return text
/proc/random_name(gender, species)
	return "Tester"
/datum/preferences
	var/datum/keybinding_client/client
	var/client_ckey = "keybinding_test"
	var/real_name = "Tester"
	var/client_fps = 100
	var/list/traits = list()
	var/list/preferences_disabled = list()
	var/list/preferences_enabled = list()
	var/list/toggles_on = list()
	var/cursor
	var/gender
	var/species
/datum/preferences/proc/arrange_toggles()
	return
/datum/preferences/proc/toggles_turned_on()
	return list()
/datum/preferences/proc/restore_picture_settings()
	return
/datum/preferences/proc/update_setup()
	return
/datum/keybinding_client
	var/key = "keybinding_test"
	var/datum/preferences/prefs
	var/list/controls = list()
	var/list/held_until = list()
	var/datum/keybinding_player/mob
	var/restore_answer = "Cancel"
/datum/keybinding_player
	var/datum/keybinding_client/client
	var/list/answers
	var/transfer_at_key = FALSE
	var/edit_at_key = FALSE
/proc/picker_option(name, value)
	return list("name" = name, "value" = isnull(value) ? name : value)
/proc/pick_option(datum/keybinding_player/user, message, title, list/rows)
	if (findtext(message, "Choose a key.") == 1)
		for (var/list/row in rows)
			check(!(row["value"] in list("J", "CTRL+C")), "other actions and reserved keys omitted")
		if (user.edit_at_key)
			user.client.prefs.set_action_keybinding("macro", "aim", "CTRL+0")
		if (user.transfer_at_key)
			user.client = null
	if (!user.answers.len)
		return null
	var/answer = user.answers[1]
	user.answers.Cut(1, 2)
	if (isnull(answer))
		return null
	for (var/list/row in rows)
		if (row["value"] == answer)
			return answer
	check(FALSE, "expected editor answer [answer] in [title]")
	return null
/proc/confirm_restore(datum/keybinding_client/C, message, title, accept_label, cancel_label)
	return C.restore_answer
/datum/keybinding_client/proc/apply_client_fps_preference()
	return
/proc/record_winset(datum/keybinding_client/C, id, list/params)
	var/list/old = C.controls[id]
	if (!old)
		old = list()
		C.controls[id] = old
	for (var/key in params)
		old[key] = params[key]
/proc/check(value, message)
	if (!value)
		keybinding_failures += message
/proc/check_editor(datum/keybinding_client/C)
	var/datum/preferences/P = C.prefs
	var/datum/keybinding_player/user = new
	user.client = C
	C.mob = user
	user.answers = list("hotkeymode", "prone", "change", null)
	C.configure_action_keybindings()
	check(!P.action_keybindings.len && !C.action_keybinding_editor_open, "cancel key leaves defaults and closes editor")
	user.answers = list("hotkeymode", "prone", "change", "0")
	C.configure_action_keybindings()
	check("hotkeymode/prone/0" in P.action_keybindings, "chosen key applied using stable action ID")
	user.answers = list("hotkeymode", "prone", "unbind")
	C.configure_action_keybindings()
	check("hotkeymode/prone/NONE" in P.action_keybindings, "editor unbinds action")
	user.answers = list("restore_all")
	C.configure_action_keybindings()
	check("hotkeymode/prone/NONE" in P.action_keybindings, "cancelling restore leaves overrides")
	C.restore_answer = "Restore"
	user.answers = list("restore_all")
	C.configure_action_keybindings()
	check(!P.action_keybindings.len, "confirmed restore clears overrides")
	user.answers = list("hotkeymode", "prone", "change", "0")
	user.edit_at_key = TRUE
	C.configure_action_keybindings()
	check(P.action_keybindings.len == 1 && ("macro/aim/CTRL+0" in P.action_keybindings), "stale key answer does not replace a newer edit")
	user.edit_at_key = FALSE
	user.transfer_at_key = TRUE
	user.answers = list("hotkeymode", "prone", "change", "0")
	C.configure_action_keybindings()
	check(P.action_keybindings.len == 1 && !C.action_keybinding_editor_open, "discard key answer after losing the player")
/world/New()
	OpenPort("none")
	check(port == 0 && byond_version == 516 && byond_build == 1694, "pin and closed port")
	var/datum/preferences/P = new
	var/datum/keybinding_client/C = new
	P.client = C
	C.prefs = P
	var/list/defaults = P.action_keybinding_map(list())
	check(defaults && defaults.len == 56, "all defaults")
	check(!P.set_action_keybinding("hotkeymode", "prone", "J"), "conflict rejected")
	check(!P.action_keybindings.len, "rejected edit preserves preferences")
	check(P.set_action_keybinding("hotkeymode", "prone", "0"), "prone rebind")
	check(P.set_action_keybinding("hotkeymode", "aim", "NONE"), "unbind aliases")
	check(P.set_action_keybinding("macro", "aim", "CTRL+0"), "typing mode independent")
	check(!P.set_action_keybinding("macro", "prone", "0"), "typing text reserved")
	check(!P.set_action_keybinding("macro", "prone", "SHIFT+K"), "uppercase typing reserved")
	check(!P.set_action_keybinding("hotkeymode", "prone", "CTRL+W"), "movement family reserved")
	check(!P.set_action_keybinding("hotkeymode", "prone", "CTRL+Z"), "held family reserved")
	check(!P.set_action_keybinding("hotkeymode", "prone", "CTRL+F"), "fixed macro reserved")
	check(!P.set_action_keybinding("hotkeymode", "prone", "K;command=.quit"), "command injection rejected")
	C.apply_action_keybindings()
	var/expected_controls = 2 * action_keybinding_modes().len * (action_keybinding_catalog().len + held_keybinding_catalog().len)
	check(C.controls.len == expected_controls, "bounded skin slots")
	check(C.controls["hotkeymode.held_voice_talk_1"]["name"] == "F5" && C.controls["hotkeymode.held_voice_talk_1_up"]["name"] == "F5+UP", "held press and release slots")
	check(C.controls["macro.held_voice_team_1"]["name"] == "F6" && C.controls["macro.held_voice_team_1_up"]["name"] == "F6+UP", "held keys work in typing mode")
	check(P.set_action_keybinding("macro", "voice_talk", "F9"), "held key rebind")
	check(!P.set_action_keybinding("macro", "voice_talk", "F6"), "held keys cannot share a key")
	check(!P.set_action_keybinding("hotkeymode", "voice_talk", "J") && !P.set_action_keybinding("hotkeymode", "prone", "F7"), "held and discrete keys stay apart")
	check(!P.set_action_keybinding("hotkeymode", "voice_team", "F11") && !P.set_action_keybinding("hotkeymode", "voice_team", "F5+UP"), "fixed and release names rejected")
	C.hold_action("voice_talk", TRUE)
	C.hold_action("prone", TRUE)
	check(C.action_held("voice_talk") && !C.action_held("prone"), "only held actions hold")
	C.apply_action_keybindings()
	check(!C.action_held("voice_talk"), "rebinding releases a hold")
	check(C.controls["macro.held_voice_talk_1"]["name"] == "F9" && C.controls["macro.held_voice_talk_1_up"]["name"] == "F9+UP", "rebound release follows the press")
	C.hold_action("voice_team", TRUE)
	C.hold_action("voice_team", FALSE)
	check(!C.action_held("voice_team"), "release ends a hold")
	C.held_until["voice_team"] = world.time - 1
	check(!C.action_held("voice_team"), "a hold lapses on its own")
	check(P.set_action_keybinding("macro", "voice_talk", "NONE"), "held key unbind")
	C.apply_action_keybindings()
	check(C.controls["macro.held_voice_talk_1"]["is-disabled"] == "true" && C.controls["macro.held_voice_talk_1_up"]["is-disabled"] == "true", "unbound held slots disabled")
	check(P.set_action_keybinding("macro", "voice_talk", null), "held key restore")
	C.apply_action_keybindings()
	check(C.controls["hotkeymode.action_prone_1"]["name"] == "0", "rebound skin name")
	check(C.controls["hotkeymode.action_prone_2"]["is-disabled"] == "true", "unused alias disabled")
	check(C.controls["hotkeymode.action_aim_1"]["is-disabled"] == "true" && C.controls["hotkeymode.action_aim_2"]["is-disabled"] == "true", "all unbound aliases disabled")
	check(C.controls["macro.action_aim_1"]["name"] == "CTRL+0", "typing skin name")
	P.save_preferences()
	var/datum/preferences/Q = new
	var/datum/keybinding_client/D = new
	Q.client = D
	D.prefs = Q
	check(Q.load_preferences(), "production text save round trip")
	check(jointext(P.action_keybindings, "|") == jointext(Q.action_keybindings, "|"), "saved overrides round trip")
	check(D.controls["hotkeymode.action_prone_1"]["name"] == "0", "loaded skin installation")
	check(Q.set_action_keybinding("hotkeymode", "aim", "J"), "rebind after load")
	check(Q.set_action_keybinding("hotkeymode", "prone", "NONE"), "free assigned key")
	check(Q.set_action_keybinding("hotkeymode", "aim", ","), "assign freed default")
	check(!Q.set_action_keybinding("hotkeymode", "prone", null), "restore conflict rejected")
	check(Q.set_action_keybinding("hotkeymode", "aim", null), "restore aim aliases")
	check(Q.set_action_keybinding("hotkeymode", "prone", null), "restore prone default")
	for (var/bad in list(list("unknown/prone/K"), list("macro/unknown/K"), list("macro/aim/W"), list("macro/aim/CTRL+K", "macro/aim/CTRL+L"), list("hotkeymode/prone/J"), list(12), list("macro/aim/CTRL+K/extra")))
		Q.action_keybindings = bad
		Q.sanitize_action_keybindings()
		check(!Q.action_keybindings.len, "malformed save resets defaults: [jointext(bad, ",")]")
	var/list/older = Q.action_keybinding_map(list("hotkeymode/prone/K", "macro/aim/CTRL+I"))
	check(older && jointext(older["hotkeymode/prone"], ",") == "K", "older saved key kept")
	check(older && jointext(older["hotkeymode/storage_belt"], ",") == "CTRL+K", "new default yields to saved key")
	check(older && jointext(older["macro/storage"], ",") == "" && jointext(older["hotkeymode/storage"], ",") == "I,CTRL+I", "yielding is per mode")
	var/list/resist_saved = Q.action_keybinding_map(list("hotkeymode/aim/CTRL+B"))
	check(resist_saved && jointext(resist_saved["hotkeymode/resist"], ",") == "" && jointext(resist_saved["macro/resist"], ",") == "CTRL+B", "resist default yields to saved key")
	Q.action_keybindings = list()
	D.apply_action_keybindings()
	check(D.controls["hotkeymode.action_aim_1"]["name"] == "J" && D.controls["hotkeymode.action_aim_2"]["name"] == "CTRL+J", "restore alias skin names")
	check(D.controls["hotkeymode.action_prone_1"]["name"] == ",", "restore original prone skin")
	check(D.controls["macro.action_aim_1"]["is-disabled"] == "true", "restore empty mode")
	check_editor(D)
	if (keybinding_failures.len)
		world.log << "FAIL action keybindings: [jointext(keybinding_failures, "; ")]"
		del(world)
		return
	world.log << "PASS action keybindings: defaults, conflicts, rebinding, unbinding, aliases, mode isolation, skin updates, production text save/load, malformed saves, editor selection, cancellation and stale replies"
	del(world)
	return
