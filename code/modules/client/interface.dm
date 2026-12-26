/// Player verb: changes the screen size.
/client/verb/icons_dmf()
	set name = "Change Size"
	set category = "OOC"
	set desc = "Changes screen size."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!user)
		return
	var/list/sizes = list("Auto" = 0, "128x128" = 128, "96x96" = 96, "64x64" = 64, "48x48" = 48, "32x32" = 32)
	var/current = text2num(winget(src, "mapwindow.map", "icon-size"))
	if (!preference_choice_current(user, owner))
		return
	var/choice = pick_preference_choice(user, "Choose the map tile size.", "Change Size", sizes, current)
	if (!(choice in sizes) || !preference_choice_current(user, owner))
		return
	var/now = text2num(winget(src, "mapwindow.map", "icon-size"))
	if (now == current && preference_choice_current(user, owner))
		set_map_icon_size(sizes[choice])

/// Player verb: changes the image scaling algorithm.
/client/verb/icons_scale()
	set name = "Change Scale"
	set category = "OOC"
	set desc = "Changes the image compression algorithm."

	var/mob/user = mob
	var/datum/preferences/owner = prefs
	if (!user)
		return
	var/list/modes = list("Auto" = "normal", "Nearest neighbor method" = "distort", "Blur" = "blur")
	var/current = winget(src, "mapwindow.map", "zoom-mode")
	if (!preference_choice_current(user, owner))
		return
	var/choice = pick_preference_choice(user, "Choose the map scaling algorithm.", "Change Scale", modes, current)
	if (!(choice in modes) || !preference_choice_current(user, owner))
		return
	var/now = winget(src, "mapwindow.map", "zoom-mode")
	if (now == current && preference_choice_current(user, owner))
		winset(src, "mapwindow.map", "zoom-mode=[modes[choice]]")
		owner.map_zoom_mode = modes[choice]
		owner.save_preferences()
