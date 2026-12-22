/datum/progressbar
	var/goal = 1
	var/image/bar
	var/shown = FALSE
	var/mob/user
	var/client/client
	// What the bar times, for the context display's WORK page (context_work.dm).
	var/started = 0
	var/datum/weakref/work_target = null

/datum/progressbar/New(mob/_user, goal_number, atom/target)
	. = ..()
	if (!target) target = _user
	if (!istype(target))
		EXCEPTION("Invalid target given")
	if (goal_number)
		goal = goal_number
	bar = new /image/map_mark('icons/effects/progessbar.dmi', target, "prog_bar_0")
	bar.appearance_flags = APPEARANCE_UI_IGNORE_ALPHA
	bar.pixel_z = 32
	bar.layer = 1000
	bar.plane = HUD_PLANE
	user = _user
	if (user)
		client = user.client
		user.context_work_bar = src
	started = world.time
	work_target = WEAKREF(target)

/datum/progressbar/Destroy()
	if (user && user.context_work_bar == src)
		user.context_work_bar = null
	if (client)
		client.images -= bar
	qdel(bar)
	. = ..()

/// Updates the progress bar to progress out of its goal and shows it to the user.
/datum/progressbar/proc/update(progress)
	//to_chat(world, "Update [progress] - [goal] - [(progress / goal)] - [((progress / goal) * 100)] - [round(((progress / goal) * 100), 5)]")
	if (!user || !user.client)
		shown = FALSE
		return
	if (user.client != client)
		if (client)
			client.images -= bar
			shown = FALSE
		client = user.client

	progress = Clamp(progress, FALSE, goal)
	bar.icon_state = "prog_bar_[round(((progress / goal) * 100), 5)]"
	var/plane = client.map_mark_plane()
	if (bar.plane != plane)
		bar.plane = plane
	if (!shown && user.is_preference_enabled(/datum/client_preference/show_progress_bar))
		user.client.images += bar
		shown = TRUE
		if (client.free_view)
			client.free_view.stand_text(bar)
