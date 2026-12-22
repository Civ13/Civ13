// Hunger Games tributes: who is in the arena, which district they come from,
// who has died, and who wins. The round itself is
// code/game/objects/map_metadata/hungergames.dm; the arena's events are in
// gamemaker.dm and the gifts of the dead in sponsors.dm.

#define ARENA_DISTRICTS 12
// With one tribute the gong waits this long for a second before the games are called off.
#define ARENA_WAIT_LIMIT (10 MINUTES)
// A tribute whose player leaves dies after this long.
#define ARENA_ABSENCE_LIMIT (3 MINUTES)
#define ARENA_CANNON 'sound/weapons/WW2/artillery_outgoing.ogg'

/datum/arena_tribute
	var/key
	var/district = 1
	var/alive = TRUE
	LAZY_VAR(/mob/living/human, body)
	// TRUE once they have stood on a pedestal.
	var/placed = FALSE
	// Playtime the player was first missed at, or null while they are here.
	var/absent_since = null
	// Playtime from which sponsors may send another gift.
	var/next_gift = 0

/datum/job/pirates/tribute
	title = "Tribute"
	en_meaning = ""
	rank_abbreviation = ""
	can_be_female = TRUE
	spawn_location = "JoinLateDM"
	allowed_maps = list(MAP_HUNGERGAMES)
	is_deathmatch = TRUE

	min_positions = 0
	max_positions = 0
	total_positions = 0

/datum/job/pirates/tribute/job_stats = list("strength" = STAT_NORMAL, "crafting" = STAT_NORMAL, "rifle" = STAT_NORMAL, "dexterity" = STAT_NORMAL, "swords" = STAT_NORMAL, "pistol" = STAT_NORMAL, "bows" = STAT_NORMAL, "medical" = STAT_NORMAL)

/datum/job/pirates/tribute/equip(var/mob/living/human/H)
	if (!H)	return FALSE
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/leatherboots(H), slot_shoes)
	H.equip_to_slot_or_del(new /obj/item/clothing/under/squid_contestant(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/suit/storage/jacket/squid_coat(H), slot_wear_suit)
	H.add_note("Role", "Outlive every other district. Stay on your pedestal until the gong: the mines around it are live until then.")
	apply_job_stats(H)
	addtimer(CALLBACK(src, PROC_REF(show_arena_hud), H), 20)
	return TRUE

/// Puts the arena's area, closing zone and tributes left on H's screen.
/datum/job/pirates/tribute/proc/show_arena_hud(mob/living/human/H)
	if (QDELETED(H) || !H.client)
		return
	H.client.screen += new/obj/screen/areashow("Area Location","8,14", H, null, "")
	H.client.screen += new/obj/screen/areaclosing("Area Closing","1,14", H, null, "")
	H.client.screen += new/obj/screen/playersleft("Players Left","12,14", H, null, "")

/// Returns the tribute whose player has the account key, or null.
/obj/map_metadata/battleroyale/hunger_games/proc/tribute_by_key(key)
	for (var/datum/arena_tribute/T in tributes)
		if (T.key == key)
			return T
	return null

/// Enters the player with key as a tribute in the emptiest district, picked at random among equals. Returns the tribute.
/obj/map_metadata/battleroyale/hunger_games/proc/add_tribute(key, mob/living/human/body)
	var/datum/arena_tribute/T = tribute_by_key(key)
	if (T)
		SET_LAZY_ON(T, body, body)
		return T
	var/list/sizes = list()
	for (var/i in 1 to ARENA_DISTRICTS)
		sizes += 0
	for (var/datum/arena_tribute/other in tributes)
		sizes[other.district]++
	var/smallest = min(sizes)
	var/list/open = list()
	for (var/i in 1 to ARENA_DISTRICTS)
		if (sizes[i] == smallest)
			open += i
	T = new
	T.key = key
	SET_LAZY_ON(T, body, body)
	T.district = pick(open)
	tributes += T
	if (body)
		to_chat(body, "<font size=3>You are a tribute from <b>District [T.district]</b>.</font>")
		to_chat(body, SPAN_WARNING("Do not step off your pedestal before the gong. The mines around it are live."))
		if (district_victory)
			to_chat(body, SPAN_NOTICE("Anyone else from District [T.district] is on your side: you win together if you are the last ones alive."))
	return T

/// Returns the tributes still alive.
/obj/map_metadata/battleroyale/hunger_games/proc/living_tributes()
	. = list()
	for (var/datum/arena_tribute/T in tributes)
		if (T.alive)
			. += T

/// Runs the round at playtime now: the countdown, the deaths, the gamemakers' schedule and the win check.
/obj/map_metadata/battleroyale/hunger_games/proc/arena_tick(now)
	check_tributes(now)
	if (isnull(gong_at))
		guard_pedestals()
		if (now >= grace_wall_timer || admin_ended_all_grace_periods)
			try_gong(now)
		return
	if (check_victory())
		return
	run_schedule(now - gong_at)
	sponsor_tick(now)

/// Starts the games if at least two tributes stand ready, or calls them off after a long wait.
/obj/map_metadata/battleroyale/hunger_games/proc/try_gong(now)
	var/list/ready = living_tributes()
	if (length(ready) >= 2)
		gong_at = now
		disarm_mines()
		arena_sound('sound/effects/gong.ogg')
		to_chat(world, "<font size=4><b>The gong sounds. The Hunger Games have begun!</b></font>")
		return TRUE
	if (now >= ARENA_WAIT_LIMIT)
		end_games(list(), "The Hunger Games are called off: too few tributes came.")
		return FALSE
	if (!waiting_told)
		waiting_told = TRUE
		to_chat(world, "<big>The gong waits until at least two tributes have joined.</big>")
	return FALSE

/// Finds tributes who died or whose player left since the last check.
/obj/map_metadata/battleroyale/hunger_games/proc/check_tributes(now)
	for (var/datum/arena_tribute/T in living_tributes())
		if (QDELETED(T.body) || T.body.stat == DEAD)
			tribute_fell(T)
			continue
		if (T.body.client)
			T.absent_since = null
			continue
		if (isnull(T.absent_since))
			T.absent_since = now
		else if (now - T.absent_since >= ARENA_ABSENCE_LIMIT)
			T.body.death()
			tribute_fell(T)

/// Records T's death. During the games a cannon fires and the name waits for the next showing of the fallen.
/obj/map_metadata/battleroyale/hunger_games/proc/tribute_fell(datum/arena_tribute/T)
	if (!T.alive)
		return
	// death.dm records the place of a tribute whose player is here.
	var/recorded = FALSE
	for (var/list/award in awards)
		if (award[1] == T.key)
			recorded = TRUE
	if (!recorded)
		give_award(T.key, T.key, max(2, length(living_tributes())))
	T.alive = FALSE
	SET_LAZY_ON(T, body, null)
	unshown_fallen += T
	if (isnull(gong_at))
		return
	arena_sound(ARENA_CANNON)
	to_chat(world, "<big><b>A cannon fires.</b> [length(living_tributes())] tributes remain.</big>")

/// Shows everyone the names of the tributes who fell since the last showing.
/obj/map_metadata/battleroyale/hunger_games/proc/show_fallen()
	if (!length(unshown_fallen))
		return FALSE
	var/list/lines = list()
	for (var/datum/arena_tribute/T in unshown_fallen)
		lines += "District [T.district]: [T.key]"
	unshown_fallen = list()
	to_chat(world, "<big><b>The fallen appear in the sky:</b><br>[jointext(lines, "<br>")]</big>")
	return TRUE

/// Returns TRUE when all of alive win together.
/obj/map_metadata/battleroyale/hunger_games/proc/victors_decided(list/alive)
	if (length(alive) <= 1)
		return TRUE
	if (!district_victory)
		return FALSE
	var/datum/arena_tribute/first = alive[1]
	for (var/datum/arena_tribute/T in alive)
		if (T.district != first.district)
			return FALSE
	return TRUE

/// Ends the games when one tribute or one district is left. If the last ones fell together, the last to fall wins.
/obj/map_metadata/battleroyale/hunger_games/proc/check_victory()
	var/list/alive = living_tributes()
	if (!victors_decided(alive))
		return FALSE
	if (!length(alive) && length(unshown_fallen))
		alive = list(unshown_fallen[length(unshown_fallen)])
	end_games(alive)
	return TRUE

/// Ends the round with the given victors, or with text when nobody won.
/obj/map_metadata/battleroyale/hunger_games/proc/end_games(list/victors, text)
	if (games_over)
		return
	games_over = TRUE
	show_fallen()
	if (length(victors))
		var/list/names = list()
		var/datum/arena_tribute/first = victors[1]
		for (var/datum/arena_tribute/T in victors)
			names += "[T.key]"
			for (var/list/award in awards) // the last to fall already has a place
				if (award[1] == T.key)
					awards -= list(award)
			give_award(T.key, T.key, 1)
		winner_ckey = first.key
		winner_name = first.key
		message = "The Hunger Games are over! [length(victors) > 1 ? "The victors are" : "The victor is"] <b>[english_list(names)]</b> of District [first.district]!"
		arena_sound('sound/effects/siren_once.ogg')
	else
		message = text
	to_chat(world, "<font size=4 color='yellow'>[message]</font>")
	win_condition_spam_check = TRUE
	next_win = -1
	current_win_condition = no_winner
	ticker.finished = TRUE

/// Plays a sound for every player.
/obj/map_metadata/battleroyale/hunger_games/proc/arena_sound(file)
	for (var/mob/M in player_list)
		if (M.client)
			M << sound(file, repeat = FALSE, wait = FALSE, channel = 777)

#undef ARENA_DISTRICTS
#undef ARENA_WAIT_LIMIT
#undef ARENA_ABSENCE_LIMIT
#undef ARENA_CANNON
