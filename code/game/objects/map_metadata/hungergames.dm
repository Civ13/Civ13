/obj/map_metadata/battleroyale/hunger_games
	ID = MAP_HUNGERGAMES
	title = "Hunger Games"
	description = "Tributes from twelve districts fight in a forest arena until one district is left. Dead players can sponsor the living."
	// The gamemaker schedule closes the zones (code/modules/hunger_games/gamemaker.dm).
	zone_auto_close = FALSE
	zone_max_closed = 6
	announces_ghosts = FALSE
	// Mines hold the tributes on their pedestals, not an invisible wall.
	caribbean_blocking_area_types = list()
	age = "2013"
	ordinal_age = 8
	gamemode = "Hunger Games"
	battle_name = "The Hunger Games"
	mission_start_message = "<font size=4>Welcome to the <b>Hunger Games</b>. The gong sounds in <b>2 minutes</b>. <b>Step off your pedestal before it and the mines around it will kill you.</b><br>The last district with a living tribute wins.</font>"
	required_players = 4
	grace_wall_timer = 2 MINUTES

	// Every tribute of the round, living or dead: /datum/arena_tribute.
	var/list/tributes = list()
	// Playtime the gong sounded at, or null while the tributes stand on their pedestals.
	var/gong_at = null
	// How many steps of gamemaker_schedule() have run.
	var/schedule_step = 0
	// The fallen whose names have not been shown yet.
	var/list/unshown_fallen = list()
	// TRUE: tributes of one district win together. FALSE: only the last tribute alive wins.
	var/district_victory = TRUE
	// Loot table name -> its entries not drawn yet (code/modules/hunger_games/loot.dm).
	var/list/loot_left = list()
	var/waiting_told = FALSE
	var/games_over = FALSE
	// Sponsor account key -> list("points", "next" playtime of the next point).
	var/list/sponsors = list()
	// Level the arena is on, below its upper floors and above its caves.
	var/arena_z = 0

/obj/map_metadata/battleroyale/hunger_games/New()
	arena_z = z
	..()

/obj/map_metadata/battleroyale/hunger_games/job_enabled_specialcheck(var/datum/job/J)
	. = istype(J, /datum/job/pirates/tribute)
	if (.)
		J.total_positions = 40
		J.min_positions = 40
		J.max_positions = 40

/// The games start when the gong sounds, not on the clock.
/obj/map_metadata/battleroyale/hunger_games/faction1_can_cross_blocks()
	return !isnull(gong_at)

/obj/map_metadata/battleroyale/hunger_games/faction2_can_cross_blocks()
	return !isnull(gong_at)

/obj/map_metadata/battleroyale/hunger_games/cross_message(faction)
	return ""

/obj/map_metadata/battleroyale/hunger_games/reverse_cross_message(faction)
	return ""

/// Joining: tributes enter before the gong, once.
/obj/map_metadata/battleroyale/hunger_games/late_spawn_refusal(mob/new_player/P, rank)
	if (!isnull(gong_at) || games_over)
		return "The Hunger Games have begun. Observe the arena and you can sponsor a tribute."
	if (P && P.client && tribute_by_key(P.client.ckey))
		return "You have already entered these Hunger Games."
	return null

/// Joining: puts H in a district. The name others see carries the district.
/obj/map_metadata/battleroyale/hunger_games/battleroyale_name(mob/living/human/H)
	var/datum/arena_tribute/T = add_tribute(H.ckey, H)
	return "[H.ckey] (District [T.district])"

/obj/map_metadata/battleroyale/hunger_games/update_win_condition()
	if (games_over || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		return FALSE
	arena_tick(processes.ticker.playtime_elapsed)
	return FALSE
