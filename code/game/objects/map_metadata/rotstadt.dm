/obj/map_metadata/rotstadt
	ID = MAP_ROTSTADT
	title = "Rotstadt Counter Insurgency"
	description = "The Blugoslavian Armed Forces are launching an counter-insurgency operation in the occupied city of Rotstadt.Their objective is to capture the RPR militia's Commanding..."
	lobby_icon = "icons/lobby/rotstadt.png"
	caribbean_blocking_area_types = list(/area/caribbean/no_mans_land/invisible_wall,/area/caribbean/no_mans_land/invisible_wall/temperate)
	respawn_delay = 1800
	no_winner = "The battle is still going on."
	victory_time = 24000
	grace_wall_timer = 4800
	mission_start_message = "<font size=4>The Blugoslavian Armed Forces are launching an counter-insurgency operation in the occupied city of Rotstadt.<br>Their objective is to capture the RPR militia's <b>Commanding Bunker</b> in the <b>North-West corner</b> of the map.<br>The operation will begin in <b>8 minutes</b>.</font>"

	roundend_condition_sides = list(
		list(REDFACTION) = /area/caribbean/japanese/land/inside,
		list(BLUEFACTION) = /area/caribbean/british,
		)

	faction_organization = list(
		REDFACTION,
		BLUEFACTION)

	age = "2023"
	ordinal_age = 8
	faction_distribution_coeffs = list(REDFACTION = 0.5, BLUEFACTION = 0.5)
	battle_name = "Battle of Rotstadt"
	faction1 = REDFACTION
	faction2 = BLUEFACTION
	valid_weather_types = list(WEATHER_WET, WEATHER_EXTREME)
	songs = list(
		"Noisia - Shellshock:1" = "sound/music/shellshock.ogg",)
	artillery_count = 0
	no_hardcore = TRUE
	var/list/squad_jobs_blue = list(
		"Squad 1" = list("Corpsman" = 2, "Machinegunner" = 1),
		"Squad 2" = list("Corpsman" = 2, "Machinegunner" = 1),
		"Squad 3" = list("Corpsman" = 2, "Machinegunner" = 1),
		"Recon" = list("Sniper" = 4),
		"Armored" = list("Crew" = 4),
		"AT" = list("Anti-Tank" = 3),
		"Engineer" = list("Engineer" = 3),
		"none" = list("Doctor" = 2, "Officer" = 3, "Commander" = 1)
	)
	var/list/squad_jobs_red = list(
		"none" = list("Doctor" = 2, "Commander" = 1)
	)

/obj/map_metadata/rotstadt/cross_message(faction)
	if (faction == REDFACTION)
		return "<font size = 4><font color='red'>The battle has begun!</font>"
	else if (faction == BLUEFACTION)
		return ""
	else
		return ""

/obj/map_metadata/rotstadt/faction2_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= grace_wall_timer || admin_ended_all_grace_periods)

/obj/map_metadata/rotstadt/faction1_can_cross_blocks()
	return (processes.ticker.playtime_elapsed >= grace_wall_timer || admin_ended_all_grace_periods)

/obj/map_metadata/rotstadt/check_caribbean_block(var/mob/living/human/H, var/turf/T)
	return check_faction_grace_wall(H, T, faction2, faction1, one_area = /area/caribbean/no_mans_land/invisible_wall/temperate/one, two_area = /area/caribbean/no_mans_land/invisible_wall/temperate/two)

/obj/map_metadata/rotstadt/short_win_time(faction)
	if (!(alive_n_of_side(faction1)) || !(alive_n_of_side(faction2)))
		return 1 MINUTES
	else
		return 2 MINUTES

/obj/map_metadata/rotstadt/long_win_time(faction)
	if (!(alive_n_of_side(faction1)) || !(alive_n_of_side(faction2)))
		return 1 MINUTES
	else
		return 5 MINUTES

///////////////////////////////////////////////////////////////////////
var/no_loop_rot = FALSE

/obj/map_metadata/rotstadt/update_win_condition()
	if (world.time >= victory_time || round_finished)
		if (win_condition_spam_check)
			return FALSE
		ticker.finished = TRUE
		var/message = "The <b>Rotstadt People's Republic</b> has successfully defended the city! The battle is over!"
		to_chat(world, "<font size = 4><span class = 'notice'>[message]</span></font>")
		show_global_battle_report(null)
		win_condition_spam_check = TRUE
		return FALSE
	if ((current_winner && current_loser && world.time > next_win) && no_loop_rot == FALSE)
		ticker.finished = TRUE
		var/message = "The <b>Blugoslavians</b> have succeeded in their latest counter-terrorist operation in Rotstadt! The battle is over!"
		to_chat(world, "<font size = 4><span class = 'notice'>[message]</span></font>")
		show_global_battle_report(null)
		win_condition_spam_check = TRUE
		no_loop_rot = TRUE
		return FALSE
	else if (!capture_step(1, 2, 1.33, FALSE, BLUEFACTION, 1) && \
		!capture_step(1, 2, 1.01, FALSE, BLUEFACTION, 1) && \
		!capture_step(2, 1, 1.33, FALSE, BLUEFACTION, 1) && \
		!capture_step(2, 1, 1.01, FALSE, BLUEFACTION, 1))
		if (current_win_condition != no_winner && current_winner && current_loser)
			to_chat(world, "<font size = 3>The <b>Redmenians</b> have recaptured their stronghold!</font>")
			current_winner = null
			current_loser = null
		next_win = -1
		current_win_condition = no_winner
		win_condition.hash = 0
	last_win_condition = win_condition.hash
	return TRUE

/obj/map_metadata/rotstadt/capture_message(id)
	switch (id)
		if (1)
			return "The <b>Blugoslavians</b> have captured the Redmenian stronghold! They will win in {time} minutes."

/// Shows the late join job list for this map to the new player.
/mob/new_player/proc/LateChoicesRotstadt()
	var/obj/map_metadata/rotstadt/MR = map
	var/list/join_jobs = list()
	for (var/datum/job/job in job_master.faction_organized_occupations)
		if (istype(job, /datum/job/bluefaction))
			if(!findtext(job.title, "BAF"))
				continue
			if(findtext(job.title, "BAF Doctor") && MR.squad_jobs_blue["none"]["Doctor"]<= 0)
				continue
			if(findtext(job.title, "BAF Officer") && MR.squad_jobs_blue["none"]["Officer"]<= 0)
				continue
			if(findtext(job.title, "BAF Commander") && MR.squad_jobs_blue["none"]["Commander"]<= 0)
				continue
			if(findtext(job.title, "BAF Squad [job.squad] Squadleader") && MR.faction2_squad_leaders[job.squad])
				continue
			if(findtext(job.title, "BAF Armored Squadleader") && MR.faction2_squad_leaders[job.squad])
				continue
			if(findtext(job.title, "BAF Armored Crew") && MR.squad_jobs_blue["Armored"]["Crew"]<= 0)
				continue
			if(findtext(job.title, "BAF Recon") && MR.squad_jobs_blue["Recon"]["Sniper"]<= 0)
				continue
			if(findtext(job.title, "BAF Anti-Tank") && MR.squad_jobs_blue["AT"]["Anti-Tank"]<= 0)
				continue
			if(findtext(job.title, "BAF Engineer") && MR.squad_jobs_blue["Engineer"]["Engineer"]<= 0)
				continue
			if(findtext(job.title, "BAF Squad [job.squad] Machinegunner") && MR.squad_jobs_blue["Squad [job.squad]"]["Machinegunner"]<= 0)
				continue
		if (istype(job, /datum/job/redfaction))
			if (!job.is_rotstadt)
				continue
			if(findtext(job.title, "RPR Commander") && MR.squad_jobs_red["none"]["Commander"]<= 0)
				continue
			if(findtext(job.title, "RPR Doctor") && MR.squad_jobs_red["none"]["Doctor"]<= 0)
				continue

		join_jobs[job.title] = job

	return show_latechoices_window(join_jobs)

