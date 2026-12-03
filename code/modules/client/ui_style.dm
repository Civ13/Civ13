/var/list/all_ui_styles = list(
	"ConsoleStyle",
	"1713Style",
	"NewStyle",
	"LiteWebStyle",
	"FoFStyle",
	)

/// Player verb: choose the user interface style. Only usable as a human.
/client/verb/change_ui()
	set name = "ChangeHUD"
	set category = "OOC"
	set desc = "Configure your user interface."

	if (!ishuman(usr))
		to_chat(usr, SPAN_WARNING("You must be human to use this verb."))
		return
	var/mob/living/human/H = usr
	var/datum/preferences/owner = prefs
	if (!owner || mob != H || H.client != src)
		return
	var/original_style = owner.UI_style
	var/UI_style_new
	if (all_ui_styles.len > 2)
		var/list/labels = list()
		for (var/label in first_choice_hud)
			labels[first_choice_hud[label]] = label
		var/list/rows = list()
		for (var/style in all_ui_styles)
			rows += list(picker_option(labels[style] || style, value = style))
		UI_style_new = pick_option(H, "Select a style.", "Change HUD", rows, original_style)
	else
		if (all_ui_styles[1] == original_style)
			UI_style_new = all_ui_styles[2]
		else
			UI_style_new = all_ui_styles[1]
	if (!H || mob != H || H.client != src || prefs != owner || owner.UI_style != original_style)
		return
	set_ui_style(UI_style_new)


/// Player verb: choose the mouse cursor.
/client/verb/change_cursor()
	set name = "Change Cursor"
	set category = "OOC"
	set desc = "Configure your mouse cursor."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!user || user.client != src || usr != user || !owner)
		return
	var/original_cursor = owner.cursor
	var/list/cursors = owner.setup_cursors()
	cursors["Alternative White Crosshair"] = 'icons/misc/pointer.dmi'
	var/list/rows = list()
	var/current = first_choice_current(cursors, original_cursor)
	for (var/name in cursors)
		rows += list(picker_option(name))
	var/choice = pick_option(user, "Which style?", "Mouse Cursor", rows, current)
	if (!user || mob != user || user.client != src || prefs != owner || owner.cursor != original_cursor || !(choice in cursors))
		return
	mouse_pointer_icon = cursors[choice] || initial(mouse_pointer_icon)
	owner.cursor = mouse_pointer_icon
	owner.save_preferences()
