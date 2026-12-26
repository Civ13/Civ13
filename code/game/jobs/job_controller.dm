var/global/datum/controller/occupations/job_master

#define RETURN_TO_LOBBY 0
#define MEMBERS_PER_SQUAD 6
#define LEADERS_PER_SQUAD 1
#define SL_LIMIT 4

/// Sets up automatic balancing of job positions between factions for the round.
/proc/setup_autobalance(var/announce = TRUE)

	spawn (0)
		if (job_master)
			job_master.toggle_roundstart_autobalance(0, announce)

	var/list/faction_organized_occupations_separate_lists = list()
	if (job_master)
		for (var/datum/job/J in job_master.occupations)
			var/Jflag = J.base_type_flag()
			if (!faction_organized_occupations_separate_lists.Find(Jflag))
				faction_organized_occupations_separate_lists[Jflag] = list()
			faction_organized_occupations_separate_lists[Jflag] += J
	if (!map)
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[CIVILIAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[BRITISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[PIRATES]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[SPANISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[PORTUGUESE]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[FRENCH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[INDIANS]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[DUTCH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[ITALIAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[ROMAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[GERMAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[GREEK]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[ARAB]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[JAPANESE]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[RUSSIAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[CHECHEN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[FINNISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[NORWEGIAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[SWEDISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[DANISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[VIETNAMESE]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[CHINESE]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[AMERICAN]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[FILIPINO]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[POLISH]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[BLUEFACTION]
		job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[REDFACTION]
	else
		for (var/faction in map.faction_organization)
			if (job_master)
				job_master.faction_organized_occupations |= faction_organized_occupations_separate_lists[faction]

/datum/controller/occupations
		//List of all jobs
	var/list/occupations = list()
		//List of all jobs ordered by faction
	var/list/faction_organized_occupations = list()
		//TRUE right after boot's initial SetupOccupations() until first ResetOccupations().
	var/occupations_fresh = FALSE
		//Players who need jobs

/// Chooses the available tribe factions for the map. autobalance_nr is the number of players.
/datum/controller/occupations/proc/set_factions(var/autobalance_nr = 0)
	map.availablefactions = list("Human tribesman", "Crustacean tribesman", "Orc tribesman", "Lizard tribesman")
/*
//	var/list/randomfaction = list("Red Goose Tribesman","Blue Turkey Tribesman","Green Monkey Tribesman","Yellow Mouse Tribesman","White Wolf Tribesman","Black Bear Tribesman")
//	var/randomfaction_spawn = "Red Goose Tribesman"
//	//sets 2 factions for >=10ppl, 3 factions for >=15, 4 factions for >=20, 5 factions for >=25 and 6 factions for >=30
	var/list/randomfaction = list("Orc tribesman", "Ant tribesman", "Human tribesman", "Gorilla tribesman", "Lizard tribesman", "Wolf tribesman", "Crustacean tribesman")
	if (map.availablefactions_run == TRUE)
		if (autobalance_nr < 16)
			var/a = pick(randomfaction)
			var/b = pick(randomfaction-a)
			var/c = pick(randomfaction-a-b)
			map.availablefactions = list(a,b,c)
//			to_chat(world, "Three tribes are enabled: <b>[replacetext(a, " tribesman", "")], [replacetext(b, " tribesman", "")], [replacetext(c, " tribesman", "")]</b>.")
		else
			var/a = pick(randomfaction)
			var/b = pick(randomfaction-a)
			var/c = pick(randomfaction-a-b)
			var/d = pick(randomfaction-a-b-c)
			map.availablefactions = list(a,b,c,d)
//			to_chat(world, "Four tribes are enabled: <b>[replacetext(a, " tribesman", "")], [replacetext(b, " tribesman", "")], [replacetext(c, " tribesman", "")], [replacetext(d, " tribesman", "")]</b>.")
*/
	map.availablefactions_run = FALSE
	return

/// Chooses which civilizations are enabled for the map depending on the number of players, autobalance_nr.
/datum/controller/occupations/proc/set_factions2(var/autobalance_nr = 0)
	var/list/randomfaction = list("Civilization A Citizen","Civilization B Citizen","Civilization C Citizen","Civilization D Citizen","Civilization E Citizen","Civilization F Citizen")
	if (map.availablefactions_run == TRUE)
		switch(autobalance_nr)
			if (0 to 8)
				map.availablefactions = list("Civilization A Citizen")
				to_chat(world, "Only one civilization is enabled: <b>[civname_a]</b>.")
			if (9 to 16)
				map.availablefactions = list("Civilization A Citizen","Civilization B Citizen")
				to_chat(world, "Two civilizations are enabled: <b>[civname_a], [civname_b]</b>.")
			if (17 to 24)
				map.availablefactions = list("Civilization A Citizen","Civilization B Citizen","Civilization C Citizen")
				to_chat(world, "Three civilizations are enabled: <b>[civname_a], [civname_b], [civname_c]</b>.")
			if (25 to 30)
				map.availablefactions = list("Civilization A Citizen","Civilization B Citizen","Civilization C Citizen","Civilization D Citizen")
				to_chat(world, "Four civilizations are enabled: <b>[civname_a], [civname_b], [civname_c], [civname_d]</b>.")
			if (31 to 36)
				map.availablefactions = list("Civilization A Citizen","Civilization B Citizen","Civilization C Citizen","Civilization D Citizen","Civilization E Citizen")
				to_chat(world, "Five civilizations are enabled: <b>[civname_a], [civname_b], [civname_c], [civname_d], [civname_e]</b>.")
			if (37 to INFINITY)
				map.availablefactions = randomfaction
				to_chat(world, "All the 6 civilizations are enabled: <b>[civname_a], [civname_b], [civname_c], [civname_d], [civname_e], [civname_f]</b>.")

	map.availablefactions_run = FALSE
	return

/// Sets the available tribe factions for the map to a fixed list.
/datum/controller/occupations/proc/set_factions3(var/autobalance_nr = 0)
	map.availablefactions = list("Human tribesman", "Gorilla tribesman", "Crustacean tribesman")
	map.availablefactions_run = FALSE
	return

// Capacity initialization is also needed when a saved active round skips setup.
// Keep it separate from faction, squad and map changes in autobalance.
/// Sets the number of positions of each job from its minimum and maximum.
/datum/controller/occupations/proc/initialize_position_limits()
	for (var/datum/job/J in occupations)
		if (J.title != "N/A" && J.title != "generic job")
			var/positions = J.max_positions
			positions = max(positions, J.min_positions)
			positions = min(positions, J.max_positions)
			J.total_positions = positions
		else
			J.total_positions = 0

/// Adjusts squads and faction organization for the roundstart number of players.
/datum/controller/occupations/proc/toggle_roundstart_autobalance(var/_clients = 0)

	if (map)
		map.faction_organization = map.initial_faction_organization.Copy()
	switch(clients.len)
		if (0 to 12)
			map.squads = 1
		if (13 to 24)
			map.squads = 2
		if (25 to 36)
			map.squads = 3
		if (37 to 48)
			map.squads = 4
		if (49 to 60)
			map.squads = 5
		if (61 to 1000)
			map.squads = 6
	_clients = max(_clients, clients.len)

	var/autobalance_for_players = round(max(_clients, clients.len))

	if (map && map.civilizations && !map.tribes)
		if (map.ID == MAP_CIVILIZATIONS || map.ID == MAP_NATIONSRP || map.ID == MAP_NATIONSRPMED || map.ID == MAP_NATIONSRP_WW2 || map.ID == MAP_NATIONSRP_COLDWAR)
			set_factions2(16)
		else if (map.ID == MAP_NATIONSRP_TRIPLE)
			set_factions2(24)
		else
			set_factions2(autobalance_for_players)
	spawn(10)
		if (map && map.ID == MAP_TRIBES)
			set_factions(autobalance_for_players)
		if (map &&  map.ID == MAP_FOUR_KINGDOMS)
			set_factions(autobalance_for_players)
		if (map && map.ID == MAP_THREE_TRIBES)
			set_factions3(autobalance_for_players)
	initialize_position_limits()

	if (map && (map.ID == MAP_LITTLE_CREEK || map.ID == MAP_LITTLE_CREEK_TDM))
		civilians_forceEnabled = TRUE

	if (map && map.faction_organization.Find(INDIANS) && (map.ID == MAP_COLONY || map.ID == MAP_JUNGLE_COLONY))
		to_chat(world, SPAN_NOTICE("<font size = 3><i>All factions besides <b>Colonists</b> start disabled by default. Admins can enable them.</i></font>"))
		indians_toggled = FALSE
		pirates_toggled = FALSE
		spanish_toggled = FALSE
		civilians_forceEnabled = TRUE
	if (map && map.faction_organization.Find(INDIANS) && (map.ID == MAP_PIONEERS || map.ID == MAP_PIONEERS_WASTELAND_2))
		to_chat(world, SPAN_NOTICE("<font size = 3><i>All factions besides <b>Pioneers</b> start disabled by default. Admins can enable them.</i></font>"))
		indians_toggled = FALSE
		civilians_forceEnabled = TRUE
	if (map && map.faction_organization.Find(CIVILIAN) && (map.ID == MAP_FOREST))
		to_chat(world, SPAN_NOTICE("<font size = 3><i>All factions besides <b>UPA</b> start disabled by default. Admins can enable them.</i></font>"))
		civilians_toggled = FALSE
	if (map.civilizations)
		civilians_forceEnabled = TRUE

/// Holds new player np for the spawn delay of job j before they spawn.
/datum/controller/occupations/proc/spawn_with_delay(var/mob/new_player/np, var/datum/job/j)
	// for delayed spawning, wait the spawn_delay of the job
	// and lock up one job position while np is spawning
	if (!j.spawn_delay)
		return

	if (j.delayed_spawn_message)
		np << j.delayed_spawn_message

	np.delayed_spawning_as_job = j

	// occupy a position slot

	j.total_positions -= 1

	spawn (j.spawn_delay)
		if (np && np.delayed_spawning_as_job == j) // if np hasn't already spawned
			// if np did spawn, unoccupy the position slot
			np.AttemptLateSpawn(j.title)
			return


/// Moves H to their starting location for the round.
/datum/controller/occupations/proc/relocate(var/mob/living/human/H)

	if (!H)
		return
	// A member start (faction_start.dm) chose the destination: beside the
	// faction's station or colony charter.
	if (isturf(H.faction_start_turf))
		var/turf/start = H.faction_start_turf
		H.faction_start_turf = null
		H.started_with_faction = TRUE // death_legacy.dm
		H.forceMove(start)
		return TRUE
	// Gaia chose the destination before constructing the new body. EquipRank
	// and late join both call relocate; neither may reroll it or use landmarks.
	if (map && map.uses_random_new_player_spawn(H.original_job))
		var/area/birth_area = get_area(H)
		if (birth_area)
			birth_area.play_ambience(H)
		return TRUE

	// The map picks the spot, such as a tile of one's own (liminal_facility.dm).
	var/turf/spot = map ? map.join_spot(H) : null
	if (spot)
		H.forceMove(spot)
		var/area/spot_area = get_area(H)
		if (spot_area)
			spot_area.play_ambience(H)
		return TRUE

	// Broadside ships sail: a crewman joins his ship wherever she is now.
	if (broadside_spawn_aboard(H))
		var/area/ship_area = get_area(H)
		if (ship_area)
			ship_area.play_ambience(H)
		return TRUE

	if (H.original_job && H.original_job.uses_squads && !map.fob_spawns)
		var/mob/living/human/HSL = null
		if(H.original_job.is_squad_leader)
			spawn (10)
			for(var/mob/living/human/HM in human_mob_list)
				if(HM && !QDELETED(HM) && ishuman(HM) && HM.original_job && (HM.original_job.is_officer || HM.original_job.is_commander) && HM.stat == CONSCIOUS && HM.faction_text == H.faction_text)
					HSL = HM
					break
		else if (H.squad && H.faction_text == map.faction1)
			if (H.original_job.is_tanker)
				for(var/mob/living/human/HM in human_mob_list)
					if (HM && !QDELETED(HM) && ishuman(HM) && HM.original_job && HM.original_job.is_tankcom && HM.stat == CONSCIOUS && HM.faction_text == H.faction_text)
						HSL = HM
			else if (map.faction1_squad_leaders[H.squad] && !map.faction1_squad_leaders[H.squad].original_job.is_tankcom)
				HSL = map.faction1_squad_leaders[H.squad]
		else if (H.squad && H.faction_text == map.faction2)
			if (H.original_job.is_tanker)
				for(var/mob/living/human/HM in human_mob_list)
					if (HM && !QDELETED(HM) && ishuman(HM) && HM.original_job && HM.original_job.is_tankcom && HM.stat == CONSCIOUS && HM.faction_text == H.faction_text)
						HSL = HM
			else if (map.faction2_squad_leaders[H.squad] && !map.faction2_squad_leaders[H.squad].original_job.is_tankcom)
				HSL = map.faction2_squad_leaders[H.squad]
		
		if (HSL && HSL.stat == CONSCIOUS)
			var/found = FALSE
			for(var/mob/living/human/EN in range(6,HSL))
				if (EN.stat == CONSCIOUS && EN.faction_text != H.faction_text)
					found = TRUE
					continue
			if (!found)
				var/turf/spawnloc = get_turf(HSL)
				if (HSL.dir == NORTH && get_turf(locate(HSL.x, HSL.y-1, HSL.z)))
					spawnloc = get_turf(locate(HSL.x, HSL.y-1, HSL.z))
				else if (HSL.dir == EAST && get_turf(locate(HSL.x-1, HSL.y, HSL.z)))
					spawnloc = get_turf(locate(HSL.x-1, HSL.y, HSL.z))
				else if (HSL.dir == SOUTH && get_turf(locate(HSL.x, HSL.y+1, HSL.z)))
					spawnloc = get_turf(locate(HSL.x, HSL.y+1, HSL.z))
				else if (HSL.dir == WEST && get_turf(locate(HSL.x+1, HSL.y, HSL.z)))
					spawnloc = get_turf(locate(HSL.x+1, HSL.y, HSL.z))
				if (spawnloc.density)
					spawnloc = get_turf(HSL)
				else
					for(var/obj/O in storey_contents_at(spawnloc, 0))
						if (O.density)
							spawnloc = get_turf(HSL)
							break
				H.forceMove(spawnloc)
				to_chat(HSL, "<big><font color='green'>[H] has arrived at your squad.</font></big>")
				
				// make sure we have the right ambience for our new location
				spawn (1)
					var/area/H_area = get_area(H)
					if (H_area)
						H_area.play_ambience(H)
				return

	var/spawn_location = H.job_spawn_location

	if (map.fob_spawns)
		SpawnAtFob(H)
	if (!H.spawned_at_fob)
		if (map.ID == MAP_GULAG13)
			switch(H.nationality)
				if ("German")
					spawn_location = "JoinLateCivG"
				if ("Polish")
					spawn_location = "JoinLateCivP"
				if ("Ukrainian")
					spawn_location = "JoinLateCivU"
		if (map.tribes)
			if (H.original_job_title in map.availablefactions)
				switch(H.original_job_title)
					if ("Human tribesman")
						spawn_location = "JoinLateIND1"
					if ("Crustacean tribesman")
						spawn_location = "JoinLateIND2"
					if ("Orc tribesman")
						spawn_location = "JoinLateIND3"
					if ("Lizard tribesman")
						spawn_location = "JoinLateIND4"
			else
				spawn_location = "JoinLateIND5"
		
		if (!spawn_location && H.original_job)
			spawn_location = H.original_job.spawn_location

		var/turf/spawnpoint = null
		var/list/turfs = latejoin_turfs[spawn_location]
		if (!latejoin_turfs[spawn_location] || !latejoin_turfs[spawn_location].len)
			if(persistence_spawns_authoritative)
				to_chat(H, SPAN_WARNING("No saved spawn destination exists for this job. Ask an administrator to place one."))
				return FALSE
			spawnpoint = locate(48,50,1)
		else
			spawnpoint = pick(turfs)
		// A join point up on a storey wants a free floor there (storey_spawns.dm).
		var/spawn_storey = latejoin_storey_at(spawn_location, spawnpoint)
		if (!spawn_storey || loft_walkable(spawnpoint, null, spawn_storey))
			if (!H.persistence_set_loc(spawnpoint)) return FALSE
			if (spawn_storey)
				H.loft_wake_on(spawn_storey)
			if (map.battleroyale) // if its the DM map, remove the "used" spawnpoint from the list
				latejoin_turfs[spawn_location] -= spawnpoint
					
		// make sure we have the right ambience for our new location
		spawn (1)
			var/area/H_area = get_area(H)
			if (H_area)
				H_area.play_ambience(H)

/// Lets H pick a spawn point among their faction's forward bases and moves them there.
/datum/controller/occupations/proc/SpawnAtFob(var/mob/living/human/H)
	var/list/spawnable_points = list()
	spawnable_points += "Base"

	for(var/obj/structure/fob_spawnpoint/fob in world)
		if (fob.faction_text == H.faction_text)
			spawnable_points += fob
	if (!H.persistence_set_loc(null)) return FALSE
	var/input = WWinput(H, "Spawn where?", "Spawnpoint Selection", "Base", spawnable_points)
	if (!(input == "Base"))
		var/turf/fob_loc = get_turf(input)
		var/list/valid_spawns = list()
		var/blocked = FALSE // Is the spawn blocked because there is an enemy nearby?
		for (var/turf/T in circlerangeturfs(3, fob_loc))
			var/spawnable_turf = TRUE // Is the turf we're checking spawnable? (Nothing on it that would block us like walls)
			for (var/obj/O in storey_contents_at(T, 0))
				if (O.density)
					spawnable_turf = FALSE
					continue
			for (var/mob/living/human/M in T.contents) // any storey: an enemy upstairs is nearby too
				if (M.stat == CONSCIOUS && M.faction_text != H.faction_text)
					blocked = TRUE
				spawnable_turf = FALSE
				continue
			if (T.density)
				spawnable_turf = FALSE
			if (istype(T, /turf/floor/beach/water/deep))
				spawnable_turf = FALSE
			if (spawnable_turf && !blocked)
				valid_spawns += T

		if (blocked)
			to_chat(H, SPAN_WARNING("<big>Cannot spawn at this FOB because an enemy is nearby.</big>"))
			SpawnAtFob(H)
			return

		if (valid_spawns.len)
			H.spawned_at_fob = TRUE
			H.forceMove(pick(valid_spawns))
			spawn (1)
				var/area/H_area = get_area(H)
				if (H_area)
					H_area.play_ambience(H)
			return
		else
			to_chat(H, SPAN_WARNING("<big>No valid spawnpoints were found at this FOB.</big>"))
			SpawnAtFob(H)
			return

/// Creates the job datums for the given faction. Returns FALSE if none exist.
/datum/controller/occupations/proc/SetupOccupations(var/faction = "Human")
	occupations = list()
	var/list/all_jobs = typesof(/datum/job)
	if (!all_jobs.len)
		to_chat(world, SPAN_DANGER("Error setting up jobs, no job datums found."))
		return FALSE
	for (var/J in all_jobs)
		var/datum/job/JT = J
		if (initial(JT.faction) != faction)	continue
		var/datum/job/job = new J()
		if (!job)	continue
		occupations += job
	return TRUE

/// Returns the job with the title rank, or null. Where two modes share a title (a Captain), the one this map admits comes first.
/datum/controller/occupations/proc/GetJob(var/rank)
	if (!rank)	return null
	var/datum/job/first = null
	for (var/datum/job/J in occupations)
		if (!J)	continue
		if (J.title != rank)	continue
		if (map && length(J.allowed_maps) && (map.ID in J.allowed_maps))	return J
		first = first || J
	return first

/// Returns the job the player originally chose.
/datum/controller/occupations/proc/GetPlayerAltTitle(var/mob/new_player/player, rank)
	return player.original_job.title

/// Assigns the job rank to player if a position is free. Returns whether it worked.
/datum/controller/occupations/proc/AssignRole(var/mob/new_player/player, var/rank, var/latejoin = FALSE)
	if (player && rank)
		var/datum/job/job = GetJob(rank)
		if (!job)	return FALSE
		var/position_limit = job.total_positions
		if ((job.current_positions < position_limit) || position_limit == -1)
			if (player.mind)
				player.mind.assigned_role = rank
				player.mind.assigned_job = job
			player.original_job = job
			player.original_job_title = player.original_job.title
			job.current_positions++
			return TRUE
	return FALSE

/// Frees one filled position of job rank. Returns TRUE if one was freed.
/datum/controller/occupations/proc/FreeRole(var/rank)	//making additional slot on the fly
	var/datum/job/job = GetJob(rank)
	if (job && job.current_positions >= job.total_positions && job.total_positions != -1)
		--job.current_positions
		return TRUE
	return FALSE

/// Clears all players' assigned roles and sets up the jobs again.
/datum/controller/occupations/proc/ResetOccupations()

	for (var/mob/new_player/player in player_list)
		if ((player) && (player.mind))
			player.mind.assigned_role = null
			player.mind.special_role = null
	if (occupations_fresh && occupations.len)
		var/clean = TRUE
		for (var/datum/job/J in occupations)
			if (J.current_positions || J.total_positions != initial(J.total_positions))
				clean = FALSE
				break
		occupations_fresh = FALSE
		if (clean)
			return
	SetupOccupations()
	return

/// Equips H for job rank with their outfit and items. joined_late is TRUE for late joiners.
/datum/controller/occupations/proc/EquipRank(var/mob/living/human/H, var/rank, var/joined_late = FALSE)
	if (!H)	return null

	var/datum/job/job = GetJob(rank)

	if (job)
		var/admitted_name = H.character_slot_admitted_name
		H.character_slot_admitted_name = null

		//Equip job items.

		H.wipe_notes()

		var/datum/job/civilian/civnomad/nomad = job
		if (istype(nomad))
			nomad.equip(H, persistence_starter_kit_spawn_owner(H, admitted_name, joined_late))
		else
			job.equip(H)
		huey_give_note(H)
		if (istype(map, /obj/map_metadata/art_of_the_deal))
			aotd_season_join(H)

		#define SAFE_SPAWN_TIME 4
		// Add loadout items. spawn(SAFE_SPAWN_TIME) so it happens after our pockets are filled with default job item
		spawn (SAFE_SPAWN_TIME*2)
			if (istype(map, /obj/map_metadata/extraction_survival)) return
			for (var/obj/item/weapon/gun/projectile/gun in H.contents)
				if (gun.w_class == ITEM_SIZE_HUGE && gun.gun_type == GUN_TYPE_MG) // MG
					if (H.back && istype(H.back, /obj/item/weapon/storage/backpack))
						for (var/v in 1 to 3)
							H.back.contents += new gun.magazine_type(H)
					else if (H.l_hand && istype(H.l_hand, /obj/item/weapon/storage/backpack))
						for (var/v in 1 to 3)
							H.l_hand.contents += new gun.magazine_type(H)
					else if (H.r_hand && istype(H.r_hand, /obj/item/weapon/storage/backpack))
						for (var/v in 1 to 3)
							H.r_hand.contents += new gun.magazine_type(H)
				else if (gun.magazine_type)
					if (!H.r_store)
						H.equip_to_slot_or_del(new gun.magazine_type(H), slot_r_store)
					if (!H.l_store)
						H.equip_to_slot_or_del(new gun.magazine_type(H), slot_l_store)
					if (!H.belt)
						H.equip_to_slot_or_del(new gun.magazine_type(H), slot_belt)
				break // but only the first gun we find
			for (var/obj/item/weapon/gun/projectile/gun in H.contents)
				if (gun == H.belt)
					if (gun.w_class != 5 || gun.gun_type != GUN_TYPE_MG) // MG
						if (gun.magazine_type)
							if (!H.r_store)
								H.equip_to_slot_or_del(new gun.magazine_type(H), slot_r_store)
							if (!H.l_store)
								H.equip_to_slot_or_del(new gun.magazine_type(H), slot_l_store)
						break // but only the first gun we find
		#undef SAFE_SPAWN_TIME

		// get our new real name based on jobspecific language ( and more
		job.update_character(H)

		if (names_used[H.real_name])
			job.give_random_name(H)

		var/unranked_name = H.real_name
		if (job.rank_abbreviation)
			H.real_name = "[job.rank_abbreviation] [H.real_name]"
			H.name = H.real_name
		if (map.battleroyale && H.ckey)
			H.real_name = map.battleroyale_name(H)
			H.name = H.real_name

		if (admitted_name && H.client)
			// Role prefixes or the local duplicate-name fallback can change
			// the name after Join admitted it. Keep the already checked name
			// if that decoration would make it a sibling's name instead.
			if (H.real_name != admitted_name && character_slot_name_conflict(accolade_client_ckey(H.client), H.client.character_slot, H.real_name))
				H.real_name = admitted_name
				H.name = admitted_name
				if (H.dna)
					H.dna.real_name = admitted_name
				unranked_name = admitted_name
			H.character_slot_note_name()
		names_used[unranked_name] = TRUE

		job.apply_fingerprints(H)
		job.assign_faction(H)
					
		// removed /mob/living/job since it was confusing; it wasn't a job, but a job title
		H.original_job = job
		H.original_job_title = H.original_job.title
		H.make_tactical_map_user()

		// add us to the list of players for our job for quick player calculations
		if (!processes.job_data.job2players[H.original_job.title])
			processes.job_data.job2players[H.original_job.title] = list()
		processes.job_data.job2players[H.original_job.title] += H

		if (map && H && (H.faction_text in map.orc))
			H.orc = 1
		if (map && H && (H.faction_text in map.gorilla))
			H.gorillaman = 1
		if (map && H && (H.faction_text in map.ant))
			H.ant = 1
		if (map && H && (H.faction_text in map.lizard))
			H.lizard = 1
		if (map && H && (H.faction_text in map.wolfman))
			H.wolfman = 1
		if (map && H && (H.faction_text in map.crab))
			H.crab = 1
		if (map && H && (H.faction_text in map.goblin))
			H.goblin = 1
		if (map && H && (H.faction_text in map.droid))
			H.droid = 1
		var/spawn_location = H.original_job.spawn_location
		H.job_spawn_location = spawn_location

		if (!spawn_location)
			switch (H.original_job.base_type_flag())
				if (PIRATES)
					spawn_location = "JoinLatePirate"
				if (BRITISH)
					spawn_location = "JoinLateRN"
				if (INDIANS)
					spawn_location = "JoinLateIND"
				if (PORTUGUESE)
					spawn_location = "JoinLatePT"
				if (FRENCH)
					spawn_location = "JoinLateFR"
				if (SPANISH)
					spawn_location = "JoinLateSP"
				if (DUTCH)
					spawn_location = "JoinLateNL"
				if (ITALIAN)
					spawn_location = "JoinLateIT"
				if (JAPANESE)
					spawn_location = "JoinLateJP"
				if (RUSSIAN)
					spawn_location = "JoinLateRU"
				if (FINNISH)
					spawn_location = "JoinLateFI"
				if (NORWEGIAN)
					spawn_location = "JoinLateNO"
				if (SWEDISH)
					spawn_location = "JoinLateSE"
				if (DANISH)
					spawn_location = "JoinLateDK"
				if (CHECHEN)
					spawn_location = "JoinLateCC"
				if (GERMAN)
					spawn_location = "JoinLateGE"
				if (ROMAN)
					spawn_location = "JoinLateRO"
				if (GREEK)
					spawn_location = "JoinLateGR"
				if (ARAB)
					spawn_location = "JoinLateAR"
				if (GERMAN)
					spawn_location = "JoinLateGE"
				if (VIETNAMESE)
					spawn_location = "JoinLateJP"
				if (CHINESE)
					spawn_location = "JoinLateRU"
				if (AMERICAN)
					spawn_location = "JoinLateRN"
				if (FILIPINO)
					spawn_location = "JoinLateFP"
				if (POLISH)
					spawn_location = "JoinLatePOL"
				if (BLUEFACTION)
					spawn_location = "JoinLateBlue"
				if (REDFACTION)
					spawn_location = "JoinLateRed"
		// fixes spawning at 1,1,1

		if (!spawn_location)
			if (findtext(H.original_job.spawn_location, "JoinLatePirate"))
				spawn_location = "JoinLatePirate"
			else if (findtext(H.original_job.spawn_location, "JoinLateRN"))
				spawn_location = "JoinLateRN"
			else if (findtext(H.original_job.spawn_location, "JoinLateIND"))
				spawn_location = "JoinLateIND"
			else if (findtext(H.original_job.spawn_location, "JoinLatePT"))
				spawn_location = "JoinLatePT"
			else if (findtext(H.original_job.spawn_location, "JoinLateSP"))
				spawn_location = "JoinLateSP"
			else if (findtext(H.original_job.spawn_location, "JoinLateFR"))
				spawn_location = "JoinLateFR"
			else if (findtext(H.original_job.spawn_location, "JoinLateNL"))
				spawn_location = "JoinLateNL"
			else if (findtext(H.original_job.spawn_location, "JoinLateRO"))
				spawn_location = "JoinLateRO"
			else if (findtext(H.original_job.spawn_location, "JoinLateGR"))
				spawn_location = "JoinLateGR"
			else if (findtext(H.original_job.spawn_location, "JoinLateAR"))
				spawn_location = "JoinLateAR"
			else if (findtext(H.original_job.spawn_location, "JoinLatePOL"))
				spawn_location = "JoinLatePOL"
			else if (findtext(H.original_job.spawn_location, "JoinLateRed"))
				spawn_location = "JoinLateRed"
			else if (findtext(H.original_job.spawn_location, "JoinLateBlue"))
				spawn_location = "JoinLateBlue"
		H.job_spawn_location = spawn_location
		var/map_spawn = map ? map.job_spawn_override(H) : null
		if (map_spawn)
			H.job_spawn_location = map_spawn

		if (H.mind)
			H.mind.assigned_role = rank

		if (istype(H)) //give humans wheelchairs, if they need them.
			var/obj/item/organ/external/l_foot = H.get_organ("l_foot")
			var/obj/item/organ/external/r_foot = H.get_organ("r_foot")
			if ((!l_foot || l_foot.status & ORGAN_DESTROYED) && (!r_foot || r_foot.status & ORGAN_DESTROYED))
				var/obj/structure/bed/chair/wheelchair/W = new /obj/structure/bed/chair/wheelchair(H.loc)
				SET_LAZY_ON(H, buckled, W)
				H.update_canmove()
				W.set_dir(H.dir)
				SET_LAZY_ON(W, buckled_mob, H)
				W.add_fingerprint(H)

		if (!istype(H, /mob/living/human/corpse))
			relocate(H)
			if (istype(map, /obj/map_metadata/extraction_survival))
				var/obj/map_metadata/extraction_survival/extraction_map = map
				if (!extraction_map.admit(H))
					H.ghostize()
					qdel(H)
					return null
			if (H.client)
				H.client.remove_gun_icons()
		if (H)
			spawn(12)
				if(!map.campaign && map.ID != MAP_BATTLE_SHIPS)
					H.memory()

			return H

// this is a solution to 5 british and 1 pirates on lowpop.
/// Returns whether a side is locked out of joining because of the balance of living players.
/datum/controller/occupations/proc/side_is_hardlocked(side)

	// count number of each side
	var/pirates = alive_n_of_side(PIRATES)
	var/british = alive_n_of_side(BRITISH)
	var/civilians = alive_n_of_side(CIVILIAN)
	var/portuguese = alive_n_of_side(PORTUGUESE)
	var/french = alive_n_of_side(FRENCH)
	var/german = alive_n_of_side(GERMAN)
	var/indians = alive_n_of_side(INDIANS)
	var/spanish = alive_n_of_side(SPANISH)
	var/dutch = alive_n_of_side(DUTCH)
	var/italian = alive_n_of_side(ITALIAN)
	var/roman = alive_n_of_side(ROMAN)
	var/greek = alive_n_of_side(GREEK)
	var/arab = alive_n_of_side(ARAB)
	var/japanese = alive_n_of_side(JAPANESE)
	var/russian = alive_n_of_side(RUSSIAN)
	var/chechen = alive_n_of_side(CHECHEN)
	var/finnish = alive_n_of_side(FINNISH)
	var/norwegian = alive_n_of_side(NORWEGIAN)
	var/swedish = alive_n_of_side(SWEDISH)
	var/danish = alive_n_of_side(DANISH)
	var/american = alive_n_of_side(AMERICAN)
	var/vietnamese = alive_n_of_side(VIETNAMESE)
	var/chinese = alive_n_of_side(CHINESE)
	var/filipino = alive_n_of_side(FILIPINO)
	var/polish = alive_n_of_side(POLISH)
	var/bluefaction = alive_n_of_side(BLUEFACTION)
	var/redfaction = alive_n_of_side(REDFACTION)

	// by default no sides are hardlocked
	var/max_british = INFINITY
	var/max_pirates = INFINITY
	var/max_civilians = INFINITY
	var/max_spanish = INFINITY
	var/max_french = INFINITY
	var/max_portuguese = INFINITY
	var/max_indians = INFINITY
	var/max_dutch = INFINITY
	var/max_italian = INFINITY
	var/max_roman = INFINITY
	var/max_greek = INFINITY
	var/max_arab = INFINITY
	var/max_japanese = INFINITY
	var/max_russian = INFINITY
	var/max_chechen = INFINITY
	var/max_finnish = INFINITY
	var/max_norwegian = INFINITY
	var/max_swedish = INFINITY
	var/max_danish = INFINITY
	var/max_german = INFINITY
	var/max_american = INFINITY
	var/max_vietnamese = INFINITY
	var/max_chinese = INFINITY
	var/max_filipino = INFINITY
	var/max_polish = INFINITY
	var/max_bluefaction = INFINITY
	var/max_redfaction = INFINITY

	// see job_data.dm
	var/relevant_clients = clients.len

	if (map && !map.faction_distribution_coeffs.Find(INFINITY))

		if (map.faction_distribution_coeffs.Find(CIVILIAN))
			max_civilians = ceil(relevant_clients * map.faction_distribution_coeffs[CIVILIAN])


		if (map.faction_distribution_coeffs.Find(PIRATES))
			max_pirates = ceil(relevant_clients * map.faction_distribution_coeffs[PIRATES])

		if (map.faction_distribution_coeffs.Find(BRITISH))
			max_british = ceil(relevant_clients * map.faction_distribution_coeffs[BRITISH])

		if (map.faction_distribution_coeffs.Find(SPANISH))
			max_spanish = ceil(relevant_clients * map.faction_distribution_coeffs[SPANISH])

		if (map.faction_distribution_coeffs.Find(PORTUGUESE))
			max_portuguese = ceil(relevant_clients * map.faction_distribution_coeffs[PORTUGUESE])

		if (map.faction_distribution_coeffs.Find(FRENCH))
			max_french = ceil(relevant_clients * map.faction_distribution_coeffs[FRENCH])

		if (map.faction_distribution_coeffs.Find(INDIANS))
			max_indians = ceil(relevant_clients * map.faction_distribution_coeffs[INDIANS])

		if (map.faction_distribution_coeffs.Find(DUTCH))
			max_dutch = ceil(relevant_clients * map.faction_distribution_coeffs[DUTCH])
		
		if (map.faction_distribution_coeffs.Find(ITALIAN))
			max_italian = ceil(relevant_clients * map.faction_distribution_coeffs[ITALIAN])

		if (map.faction_distribution_coeffs.Find(JAPANESE))
			max_japanese = ceil(relevant_clients * map.faction_distribution_coeffs[JAPANESE])

		if (map.faction_distribution_coeffs.Find(RUSSIAN))
			max_russian = ceil(relevant_clients * map.faction_distribution_coeffs[RUSSIAN])

		if (map.faction_distribution_coeffs.Find(FINNISH))
			max_finnish = ceil(relevant_clients * map.faction_distribution_coeffs[FINNISH])

		if (map.faction_distribution_coeffs.Find(NORWEGIAN))
			max_norwegian = ceil(relevant_clients * map.faction_distribution_coeffs[NORWEGIAN])

		if (map.faction_distribution_coeffs.Find(SWEDISH))
			max_swedish = ceil(relevant_clients * map.faction_distribution_coeffs[SWEDISH])

		if (map.faction_distribution_coeffs.Find(DANISH))
			max_danish = ceil(relevant_clients * map.faction_distribution_coeffs[DANISH])

		if (map.faction_distribution_coeffs.Find(CHECHEN))
			max_chechen = ceil(relevant_clients * map.faction_distribution_coeffs[CHECHEN])

		if (map.faction_distribution_coeffs.Find(GERMAN))
			max_german = ceil(relevant_clients * map.faction_distribution_coeffs[GERMAN])

		if (map.faction_distribution_coeffs.Find(ROMAN))
			max_roman = ceil(relevant_clients * map.faction_distribution_coeffs[ROMAN])

		if (map.faction_distribution_coeffs.Find(GREEK))
			max_greek = ceil(relevant_clients * map.faction_distribution_coeffs[GREEK])

		if (map.faction_distribution_coeffs.Find(ARAB))
			max_arab = ceil(relevant_clients * map.faction_distribution_coeffs[ARAB])

		if (map.faction_distribution_coeffs.Find(AMERICAN))
			max_american = ceil(relevant_clients * map.faction_distribution_coeffs[AMERICAN])

		if (map.faction_distribution_coeffs.Find(VIETNAMESE))
			max_vietnamese = ceil(relevant_clients * map.faction_distribution_coeffs[VIETNAMESE])
		if (map.faction_distribution_coeffs.Find(CHINESE))
			max_chinese = ceil(relevant_clients * map.faction_distribution_coeffs[CHINESE])
		if (map.faction_distribution_coeffs.Find(FILIPINO))
			max_filipino = ceil(relevant_clients * map.faction_distribution_coeffs[FILIPINO])
		if (map.faction_distribution_coeffs.Find(POLISH))
			max_polish = ceil(relevant_clients * map.faction_distribution_coeffs[POLISH])
		if (map.faction_distribution_coeffs.Find(BLUEFACTION))
			max_bluefaction = ceil(relevant_clients * map.faction_distribution_coeffs[BLUEFACTION])
		if (map.faction_distribution_coeffs.Find(REDFACTION))
			max_redfaction = ceil(relevant_clients * map.faction_distribution_coeffs[REDFACTION])
	switch (side)
		if (CIVILIAN)
			if (civilians_forceEnabled)
				return FALSE
			if (civilians >= max_civilians)
				return TRUE
			return FALSE
		if (BRITISH)
			if (british_forceEnabled)
				return FALSE
			if ((british) >= max_british)
				return TRUE
		if (PIRATES)
			if (pirates_forceEnabled)
				return FALSE
			if (pirates >= max_pirates)
				return TRUE

		if (INDIANS)
			if (indians_forceEnabled)
				return FALSE
			if (indians >= max_indians)
				return TRUE

		if (FRENCH)
			if (french_forceEnabled)
				return FALSE
			if (french >= max_french)
				return TRUE

		if (SPANISH)
			if (spanish_forceEnabled)
				return FALSE
			if (spanish >= max_spanish)
				return TRUE

		if (PORTUGUESE)
			if (portuguese_forceEnabled)
				return FALSE
			if (portuguese >= max_portuguese)
				return TRUE

		if (DUTCH)
			if (dutch_forceEnabled)
				return FALSE
			if (dutch >= max_dutch)
				return TRUE
		
		if (ITALIAN)
			if (italian_forceEnabled)
				return FALSE
			if (italian >= max_italian)
				return TRUE

		if (JAPANESE)
			if (japanese_forceEnabled)
				return FALSE
			if (japanese >= max_japanese)
				return TRUE

		if (RUSSIAN)
			if (russian_forceEnabled)
				return FALSE
			if (russian >= max_russian)
				return TRUE

		if (CHECHEN)
			if (chechen_forceEnabled)
				return FALSE
			if (chechen >= max_chechen)
				return TRUE

		if (FINNISH)
			if (finnish_forceEnabled)
				return FALSE
			if (finnish >= max_finnish)
				return TRUE

		if (NORWEGIAN)
			if (norwegian_forceEnabled)
				return FALSE
			if (norwegian >= max_norwegian)
				return TRUE

		if (SWEDISH)
			if (swedish_forceEnabled)
				return FALSE
			if (swedish >= max_swedish)
				return TRUE

		if (DANISH)
			if (danish_forceEnabled)
				return FALSE
			if (danish >= max_danish)
				return TRUE

		if (GERMAN)
			if (german_forceEnabled)
				return FALSE
			if (german >= max_german)
				return TRUE

		if (ROMAN)
			if (roman_forceEnabled)
				return FALSE
			if (roman >= max_roman)
				return TRUE

		if (GREEK)
			if (greek_forceEnabled)
				return FALSE
			if (greek >= max_greek)
				return TRUE

		if (ARAB)
			if (arab_forceEnabled)
				return FALSE
			if (arab >= max_arab)
				return TRUE

		if (AMERICAN)
			if (american_forceEnabled)
				return FALSE
			if (american >= max_american)
				return TRUE

		if (VIETNAMESE)
			if (vietnamese_forceEnabled)
				return FALSE
			if (vietnamese >= max_vietnamese)
				return TRUE
		if (CHINESE)
			if (chinese_forceEnabled)
				return FALSE
			if (chinese >= max_chinese)
				return TRUE
		if (FILIPINO)
			if (filipino_forceEnabled)
				return FALSE
			if (filipino >= max_filipino)
				return TRUE

		if (POLISH)
			if (polish_forceEnabled)
				return FALSE
			if (polish >= max_polish)
				return TRUE
		
		if (BLUEFACTION)
			if (bluefaction_forceEnabled)
				return FALSE
			if (bluefaction >= max_bluefaction)
				return TRUE
		if (REDFACTION)
			if (redfaction_forceEnabled)
				return FALSE
			if (redfaction >= max_redfaction)
				return TRUE
	return FALSE
