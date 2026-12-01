/// Debug verb that picks a new time of day and relights the map.
/client/proc/change_time_of_day()
	set category = "Debug"
	set name = "Change Time of Day"
	set desc = "Pick a new time of day and relight the map."
	if (!processes.time_of_day || !processes.time_of_day.fires_at_gamestates.Find(ticker.current_state))
		to_chat(src, "<span class = 'warning'>You can't change the time of day right now.</span>")
		return
	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return
	to_chat(src, "<span class = 'warning'>Updating lights, please wait...</span>")
	progress_time_of_day(caller_ref = src, force = TRUE)

/// Debug verb that turns the day and night cycle on or off.
/client/proc/toggle_time_of_day()
	set category = "Debug"
	set name = "Toggle Time of Day"
	set desc = "Turn the day and night cycle on or off."
	if (config.daynight_on)
		config.daynight_on = FALSE
		to_chat(src, "<span class = 'good'>Time of Day is now <b>disabled.</span>")
		message_admins("[key_name(src)] disabled time of day change.", key_name(src))
	else
		config.daynight_on = TRUE
		to_chat(src, "<span class = 'good'>Time of Day is now <b>enabled.</span>")
		message_admins("[key_name(src)] enabled time of day change.", key_name(src))
		
/// Debug verb that picks a random wind direction. Editing map variables is preferred.
/client/proc/change_wind_dir()
	set category = "Debug"
	set name = "Change Wind Direction (USE VAR EDIT!)"
	set desc = "Pick a random wind direction. Prefer editing map variables."

	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return
	var/oldwind = map.winddirection
	map.winddirection = pick("North", "Northeast", "East", "Southeast", "South", "Southwest", "West", "Northwest")
	switch (map.windspeedvar)
		if (0)
			map.windspeed = "calm"
			map.winddesc = "No wind."
		if (1)
			map.windspeed = "a light breeze"
			map.winddesc = "A light [map.winddirection]ern breeze."
		if (2)
			map.windspeed = "a moderate breeze"
			map.winddesc = "A moderate [map.winddirection]ern breeze."
		if (3)
			map.windspeed = "a strong breeze"
			map.winddesc = "A strong [map.winddirection]ern breeze."
		if (4)
			map.windspeed = "a gale"
			map.winddesc = "A [map.winddirection]ern gale."

	if (map.winddirection != oldwind)
		to_chat(world, "<big>The wind changes direction. It is now blowing from the <b>[map.winddirection]</b>.</big>")

/// Debug verb that nudges the wind speed up or down. Editing map variables is preferred.
/client/proc/change_wind_spd()
	set category = "Debug"
	set name = "Change Wind Speed (USE VAR EDIT!)"
	set desc = "Nudge the wind speed up or down. Prefer editing map variables."

	if (!check_rights(R_ADMIN))
		to_chat(src, "<span class = 'danger'>You don't have the permissions.</span>")
		return

	var/oldspeed = map.windspeedvar
	map.windspeedvar += pick(-1,0,1)
	if (map.windspeedvar > 4)
		map.windspeedvar = 4
	if (map.windspeedvar < 0)
		map.windspeedvar = 0

	switch (map.windspeedvar)
		if (0)
			map.windspeed = "calm"
			map.winddesc = "No wind."
		if (1)
			map.windspeed = "a light breeze"
			map.winddesc = "A light [map.winddirection]ern breeze."
		if (2)
			map.windspeed = "a moderate breeze"
			map.winddesc = "A moderate [map.winddirection]ern breeze."
		if (3)
			map.windspeed = "a strong breeze"
			map.winddesc = "A strong [map.winddirection]ern breeze."
		if (4)
			map.windspeed = "a gale"
			map.winddesc = "A [map.winddirection]ern gale."

	if (map.windspeedvar != oldspeed)
		to_chat(world, "<big>The wind changes strength. It is now <b>[map.windspeed]</b>.</big>")
