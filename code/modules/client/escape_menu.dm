// Escape menu, adapted from CM-SS13 (cmss13-devs/cmss13, AGPL-3.0)
// modules/escape_menu. Reimplemented for Civ13 as a plain browser window:
// Esc opens it, and F11 now toggles fullscreen (Esc's old job).

/datum/escape_menu
	var/client/owner

/datum/escape_menu/New(client/C)
	owner = C

/client/var/tmp/datum/escape_menu/escape_menu = null

// Each entry: action id = list(label, hint). Built per viewer so it only offers
// what that player can actually do right now.
/// Returns the menu entries as a list of id to label and description.
/datum/escape_menu/proc/entries()
	var/list/L = list()
	L["resume"] = list("Resume", "Close this menu.")
	var/mob/living/human/practice/P = owner.mob
	if (istype(P) && P.practice && !P.practice.ending)
		L["leave_practice"] = list("Leave practice room", "Return to the lobby. Your real character is not affected.")
	L["fullscreen"] = list(owner.fullscreen ? "Leave fullscreen" : "Fullscreen", "Also on F11.")
	L["fit"] = list("Fit viewport", "Resize the map to fill the window.")
	L["settings"] = list("Character and settings", "Character setup and game preferences.")
	L["controls"] = list("Controls and HUD", "Tap to step, hover text, HUD size and layout, key bindings.")
	L["hotkeys"] = list("Hotkeys", "List the default keys.")
	L["tutorial"] = list("Tutorial", "Show, start or reset the new-player tutorial.")
	L["changelog"] = list("What's new", "Recent changes in this version of the game.")
	L["help"] = list("Ask for help", "Ask a gameplay question.")
	L["mentorhelp"] = list("Mentorhelp", "Ask a mentor.")
	L["adminhelp"] = list("Adminhelp", "Contact an admin.")
	L["bug"] = list("Report bug", "Send a bug report.")
	if (shard_group && shard_group.enabled)
		L["regions"] = list("Regions", "See the other worlds in this group and how to travel.")
	var/mob/living/human/H = owner.mob
	if (escape_menu_persistent() && istype(H) && !istype(H, /mob/living/human/practice) && H.stat != DEAD && !H.sleeping)
		L["sleep"] = list("Sleep in this bed", "Assigns the bed you stand on as your return point.")
	if (escape_menu_cartographers_room_available() && !istype(owner.mob, /mob/living/human/practice))
		L["cartographers_room"] = list("Quit to Cartographer's Room", "Leave this land for the Cartographer's Room. Your character stays where you left it.")
	L["disconnect"] = list("Disconnect", "Close the game.")
	return L

/// Returns TRUE when the persistent world's bed return option is enabled.
/proc/escape_menu_persistent()
	return persistence_bed_return_enabled()

/// Returns TRUE when the escape menu can send the player to the gateway's cartographer's room.
/proc/escape_menu_cartographers_room_available()
	return escape_menu_persistent() && !!region_gateway_lobby_room_url()

/// Returns the HTML of the game menu.
/datum/escape_menu/proc/html()
	var/list/rows = list()
	var/list/L = entries()
	for (var/id in L)
		var/list/E = L[id]
		rows += "<a href='byond://?src=\ref[src];esc=[id]' style='display:block;margin:4px 0;padding:6px 10px;border:1px solid #777;text-decoration:none;color:#ddd;background:#2a2a2a'><b>[E[1]]</b><br><span style='font-size:10px;color:#aaa'>[E[2]]</span></a>"
	var/note = ""
	if (escape_menu_persistent())
		note = "<p style='color:#cfc;font-size:11px'>This world is persistent. When you disconnect your character stays where you left it, asleep and vulnerable. Sleep in a bed first so you wake up there.</p>"
	return "<html><head><title>Menu</title></head><body style='font-family:Verdana;font-size:12px;background:#1b1b1b;color:#ddd;margin:8px'>[note][jointext(rows, "")]</body></html>"

/// Shows the game menu to its owner.
/datum/escape_menu/proc/show()
	show_browse(owner, html(), "window=escape_menu;size=300x700;can_resize=0")

/// Closes the game menu for its owner.
/datum/escape_menu/proc/hide()
	show_browse(owner, null, "window=escape_menu")

/datum/escape_menu/Topic(href, list/href_list)
	if (!owner || usr != owner.mob)
		return
	var/action = href_list["esc"]
	if (!(action in entries()))
		return
	if (action in list("sleep", "leave_practice", "cartographers_room", "disconnect"))
		owner.agent_human_input()
	if (action != "fullscreen" && action != "fit")
		hide()
	switch (action)
		if ("fullscreen")
			owner.updateFullscreen()
			show()
		if ("fit")
			owner.fit_viewport()
		if ("settings")
			if (owner.prefs)
				owner.prefs.setup_open_tab = null
			owner.character_setup()
		if ("controls")
			if (owner.prefs)
				owner.prefs.setup_open_tab = "settings"
			owner.character_setup()
		if ("hotkeys")
			owner.hotkeys_help()
		if ("tutorial")
			owner.tutorial_menu()
		if ("changelog")
			owner.show_player_changelog()
		if ("help")
			owner.ask_player_help()
		if ("mentorhelp")
			owner.mentorhelp()
		if ("adminhelp")
			owner.adminhelp()
		if ("bug")
			owner.report_bug()
		if ("regions")
			owner.view_regions()
		if ("leave_practice")
			var/mob/living/human/practice/P = owner.mob
			if (istype(P) && P.practice)
				P.practice.leave()
		if ("sleep")
			var/mob/living/human/H = owner.mob
			if (istype(H))
				H.mob_sleep()
		if ("cartographers_room")
			region_gateway_room_return(owner)
		if ("disconnect")
			winset(owner, null, "command=.quit")

/// Player verb: opens the game menu with resume, settings, help and disconnect.
/client/verb/open_escape_menu()
	set name = "Game Menu"
	set desc = "Resume, settings, help and disconnect. Also opens with Esc."
	set category = "OOC"
	agent_human_input()
	if (!escape_menu || escape_menu.owner != src)
		escape_menu = new(src)
	// A second Esc closes the menu again.
	if (winget(src, "escape_menu", "is-visible") == "true")
		escape_menu.hide()
		return
	escape_menu.show()
