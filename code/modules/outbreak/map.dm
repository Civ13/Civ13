// The Outbreak mode: people living on in a county of the dead, on one shared
// map that is made around them as they go (docs/outbreak.md).
//
// The map asks for streamed ground made by the county (county.dm). It is never
// saved as a whole: the ground writes down what changed on it, and
// survivors.dm and world_record.dm write down the people and the world.

/obj/map_metadata/nomads/outbreak
	ID = MAP_OUTBREAK
	title = "Outbreak"
	description = "A quiet county, a few weeks after the dead got up. Find food, find a door that locks, and see how long you last."
	lobby_icon = ""
	age = "2013"
	ordinal_age = 8
	age1_done = TRUE
	age2_done = TRUE
	age3_done = TRUE
	age4_done = TRUE
	age5_done = TRUE
	age6_done = TRUE
	age7_done = TRUE
	age8_done = TRUE
	default_research = 230
	research_active = FALSE
	gamemode = "Outbreak"
	gamemode_vote = FALSE
	battle_name = "Outbreak"
	availablefactions = list("Survivor")
	mission_start_message = "<big>The phones stopped a while ago. Whoever is still alive is on their own.</big>"
	ambience = list("sound/ambience/desert.ogg")
	songs = list()
	respawn_delay = 600
	tilted_view = TRUE
	tilted_bearing = 45
	foraging_enabled = TRUE
	fish_fights = TRUE
	streamed_width = OUTBREAK_CELL * OUTBREAK_CELLS_X
	streamed_height = OUTBREAK_CELL * OUTBREAK_CELLS_Y
	streamed_source = /datum/ground_source/outbreak

/// The upper floors of its houses are whole ceilings to the rooms under them.
/obj/map_metadata/nomads/outbreak/decks_hidden_from_below()
	return TRUE

/// A scenario is thrown away with its round.
/obj/map_metadata/nomads/outbreak/keeps_own_records()
	return streamed_ground && !streamed_fresh

/obj/map_metadata/nomads/outbreak/write_own_records()
	return outbreak().write_all() + streamed_ground.write_all()

/obj/map_metadata/nomads/outbreak/update_win_condition()
	return FALSE

/// Everyone joins from the lobby once the ground is there: a character put away has to be found first.
/obj/map_metadata/nomads/outbreak/joins_at_start(mob/new_player/lobby)
	return FALSE

/obj/map_metadata/nomads/outbreak/lobby_returns(mob/new_player/lobby)
	return outbreak() ? (outbreak().come_back(lobby) || outbreak().ask_who(lobby)) : FALSE

/obj/map_metadata/nomads/outbreak/late_spawn_refusal(mob/new_player/lobby, rank)
	. = ..()
	if (!. && !streamed_ground)
		return "The county is still being made. Try again in a moment."
	if (!. && outbreak()?.away(lobby?.client?.owner_key()))
		return "Your character is waiting for you. Press Join to go on as them."

/// Someone new starts in a house in one of the middle towns.
/obj/map_metadata/nomads/outbreak/join_spot(mob/living/human/H)
	return outbreak()?.starting_place(H.survivor ? outbreak_occupations()[H.survivor.occupation]["places"] : null)

// ---------------------------------------------------------------- the role

/datum/job/civilian/civnomad/survivor
	title = "Survivor"
	allowed_maps = list(MAP_OUTBREAK, MAP_OUTBREAK_SCENARIO)

/datum/job/civilian/civnomad/survivor/equip(mob/living/human/H, starter_kit_owner)
	if (!H)
		return FALSE
	var/datum/outbreak_choice/choice = outbreak()?.taken_choice(H.client?.owner_key() || starter_kit_owner)
	H.make_nomad()
	H.outbreak_become(choice?.occupation, choice ? choice.traits : list())
	H.outbreak_outfit()
	give_random_name(H)
	var/datum/outbreak_scenario/scenario = outbreak()?.scenario
	if (scenario)
		scenario.join(H, H.client?.owner_key() || starter_kit_owner)
	else
		H.add_note("Role", "You are a <b>Survivor</b>. Find water, food and somewhere to sleep. When you log out, your character leaves after a minute and is back in the same spot when you return.")
	H.apply_birth_chart()
	return TRUE
