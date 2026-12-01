/// Debug verb that rolls new weather, which may send a storm in from upwind.
/client/proc/randomly_change_weather()
	set category = "Debug"
	set name = "Randomly Change the Weather"
	set desc = "Roll new weather; a wet or extreme roll sends a storm in from upwind."
	change_weather_somehow()
	to_chat(src, "<span class = 'good'>Rolled the weather. A wet or extreme roll sends a storm in from upwind; see the Admin Map.</span>")
	message_admins("[key_name(src)] randomly changed the weather.", key_name(src))
	log_admin("[key_name(src)] randomly changed the weather.")

/// Debug verb that randomly changes the intensity of the current weather.
/client/proc/randomly_modify_weather()
	set category = "Debug"
	set name = "Randomly Modify the Weather"
	set desc = "Randomly change the current weather's intensity."
	var/old_intensity = weather_intensity
	modify_weather_somehow()
	to_chat(src, "<span class = 'good'>Successfully modified the weather from [old_intensity] to [weather_intensity]!</span>")
	message_admins("[key_name(src)] randomly modified the weather.", key_name(src))
	log_admin("[key_name(src)] randomly modified the weather.")

/// Debug verb that moves to the next season, optionally ageing abandoned debris by a season.
/client/proc/change_season()
	set category = "Debug"
	set name = "Change the Season"
	set desc = "Move to the next season, optionally ageing abandoned debris by a season."

	if (!map)
		return
	var/decay_choice = alert(src, "Should this forced season change also advance abandoned debris decay by one season?", "Change the Season", "Keep decay age", "Advance decay age", "Cancel")
	if (!decay_choice || decay_choice == "Cancel")
		return
	var/advance_decay = decay_choice == "Advance decay age"
	map.seasons(FALSE, TRUE, advance_decay)
	var/decay_action = advance_decay ? "with debris aging enabled" : "without advancing debris age"
	to_chat(src, "<span class = 'good'>Requested a season change [decay_action].</span>")
	message_admins("[key_name(src)] requested a season change [decay_action].", key_name(src))
	log_admin("[key_name(src)] requested a season change [decay_action].")

/// Debug verb that turns automatic season change on or off.
/client/proc/toggle_season()
	set category = "Debug"
	set name = "Toggle Season Change"
	set desc = "Turn automatic season change on or off."

	if (config.seasons_on)
		config.seasons_on = FALSE
		to_chat(src, "<span class = 'good'>Seasons are now <b>disabled.</span>")
		log_admin("[key_name(src)] disabled season change.")
		
	else
		config.seasons_on = TRUE
		to_chat(src, "<span class = 'good'>Seasons are now <b>enabled.</span>")
		message_admins("[key_name(src)] enabled season change.", key_name(src))
