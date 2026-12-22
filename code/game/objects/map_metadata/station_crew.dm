// Station Crew: a traditional station round. The crew join a department,
// their head gives them a post, and the shift runs until the escape shuttle
// leaves (code/modules/station_shift). A few minutes in, one threat is drawn
// against the crew: usually traitors among them (code/modules/station_traitor),
// sometimes raiders after the reactor (code/modules/station_operatives), now
// and then a wizard from outside (code/modules/station_wizard), see
// code/modules/station_crew/station_threats.dm. The station is a sealed set of
// rooms in open space (compartments, open_space_eva), built by
// tests/station_crew/build_map.py into maps/EFT/station_crew.dmm.
// In the PvE map vote (code/processes/mapswap.dm). Not in civ13.dme: the map
// switch puts it there. Extended below is selected by name.

#define STATION_CREW_THREAT_DELAY (5 MINUTES)

/obj/map_metadata/station_crew
	ID = MAP_STATION_CREW
	title = "Station Crew"
	description = "Run a space station through one shift: join a department, take a post from its head, keep the reactor, air and crew going, and watch out for traitors until the escape shuttle leaves."
	lobby_icon = 'icons/lobby/station_crew.png'
	faction_organization = list(CIVILIAN)
	faction1 = CIVILIAN
	faction2 = CIVILIAN
	is_singlefaction = TRUE
	ordinal_age = 8
	age = "2050"
	respawn_delay = 0
	gamemode = "Station Crew"
	battle_name = "Station Crew"
	valid_weather_types = list(WEATHER_NONE)
	no_time_of_day_cycle = TRUE
	// People go by the badge they wear, or by a face you know (recognition_badges.dm).
	masked_names = TRUE
	var/tmp/shift_started = FALSE
	var/tmp/rooms_found = FALSE
	// The /datum/station_threat under way this shift, or null.
	var/tmp/datum/station_threat/threat = null

/obj/map_metadata/station_crew/New()
	..()
	crew_roster_start(station_crew_departments())

/obj/map_metadata/station_crew/room_compartments()
	return TRUE

/obj/map_metadata/station_crew/open_space_eva()
	return TRUE

// Her decks hang in open space: a wall taken out drops nothing from above.
/obj/map_metadata/station_crew/storeys_need_support()
	return FALSE

/obj/map_metadata/station_crew/decks_hidden_from_below()
	return TRUE

/obj/map_metadata/station_crew/tick()
	// Every room is found while people are still in the lobby, not as they walk into it.
	if (!rooms_found)
		rooms_found = TRUE
		compartments_find_all() // compartments.dm
	if (shift_started || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	start_shift()

/// Starts the shift and, a few minutes in, draws a threat against whoever has joined.
/obj/map_metadata/station_crew/proc/start_shift()
	shift_started = TRUE
	station_shift_start()
	station_events_start()
	arming_key_stow_spare() // station_operatives/arming_key.dm
	addtimer(CALLBACK(src, PROC_REF(pick_threat)), STATION_CREW_THREAT_DELAY)
	to_chat(world, "<font size=3>The shift has begun. Report to your department.</font>")

/// Draws this shift's threat and starts it, trying another when one cannot start and again later when none can. Returns the threat.
/obj/map_metadata/station_crew/proc/pick_threat()
	var/datum/station_shift/S = station_shift()
	if (threat || !S || S.over || S.shuttle == "gone")
		return threat
	var/list/tried = list()
	while (TRUE)
		var/crew = station_crew_aboard()
		var/datum/station_threat/T = station_threat_draw(crew, tried) // station_threats.dm
		if (!T)
			break
		tried += T.type
		if (T.begin(crew))
			threat = T
			message_admins(T.admin_note())
			log_game(T.admin_note())
			return T
	addtimer(CALLBACK(src, PROC_REF(pick_threat)), STATION_CREW_THREAT_DELAY)
	return null

/obj/map_metadata/station_crew/station_wizard_allowed()
	return TRUE

// Maintenance A and B (storeys 1 and 3) lie between the decks, out of a radiation storm. So does a wizard's den.
/obj/map_metadata/station_crew/station_storm_shelter(storey)
	return storey == 1 || storey == 3 || storey == STATION_WIZARD_DEN_STOREY

// The Captain guards an arming key whatever the threat turns out to be.
/obj/map_metadata/station_crew/arming_keys()
	return TRUE

/obj/map_metadata/station_crew/update_win_condition()
	var/datum/station_shift/S = station_shift()
	return S && S.over

// ---------------------------------------------------------------- Extended

// The Extended station: the same station with no antagonists and no end. A
// station shuttle comes and goes every few minutes and takes away anyone
// still aboard when it leaves, and posts are hired by department heads (the Head of Personnel, then the
// Captain, for departments without one aboard). Selected by name
// (station_extended, a copy of the station map with this metadata).
/obj/map_metadata/station_crew/extended
	ID = MAP_STATION_EXTENDED
	title = "Extended Station"
	description = "Live and work aboard a space station with no shift end and no traitors: get hired into a department, keep the station running, and leave on the station shuttle when you are done."
	gamemode = "Extended Station"
	battle_name = "Extended Station"

/obj/map_metadata/station_crew/extended/New()
	..()
	var/datum/crew_roster/R = crew_roster()
	if (R)
		R.hire_only = TRUE

/obj/map_metadata/station_crew/extended/start_shift()
	// A saved station goes on where it was, once it is all back (station_persistence).
	if (persistence && persistence_admission_blocked())
		return
	shift_started = TRUE
	station_shift_start(TRUE)
	station_events_start()
	to_chat(world, "<font size=3>The station is open. Report to your department to be hired.</font>")

// On a persistent server a save holds what the crew changed: cells still as the
// shipped station has them are left out, and a cell taken down to open space
// costs one number (docs/persistent-station.md).
/obj/map_metadata/station_crew/extended/sparse_baselines(z)
	return list(/datum/sparse_baseline/authored, /datum/sparse_baseline/orbit)

/obj/map_metadata/station_crew/extended/pick_threat()
	return null

/obj/map_metadata/station_crew/extended/arming_keys()
	return FALSE

/obj/map_metadata/station_crew/extended/station_wizard_allowed()
	return FALSE

/obj/map_metadata/station_crew/extended/update_win_condition()
	return FALSE

// ---------------------------------------------------------------- jobs

// The parent is not a lobby job itself; each department job admits itself.
/datum/job/civilian/crew_round/station
	spawn_location = "JoinLateStation"
	min_positions = 1
	max_positions = 12
	// The department's work clothes.
	var/uniform = /obj/item/clothing/under/mechanic_outfit
	var/shoes = /obj/item/clothing/shoes/black

/datum/job/civilian/crew_round/station/equip(mob/living/human/H)
	if (!H)
		return FALSE
	H.equip_to_slot_or_del(new uniform(H), slot_w_uniform)
	H.equip_to_slot_or_del(new shoes(H), slot_shoes)
	H.equip_to_slot_or_del(new /obj/item/weapon/storage/backpack/satchel(H), slot_back)
	give_random_name(H)
	if (H.mind)
		H.mind.name = H.real_name // the roster, records and reports use the name on the badge
	join_roster(H)
	station_shift_arrival_note(H) // station_shift.dm
	H.setStat("crafting", STAT_NORMAL)
	H.setStat("medical", STAT_NORMAL)
	H.setStat("pistol", STAT_NORMAL)
	return TRUE

/datum/job/civilian/crew_round/station/captain
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Captain"
	department_id = "command"
	head = TRUE
	max_positions = 1
	uniform = /obj/item/clothing/under/generic_officer

/datum/job/civilian/crew_round/station/captain/equip(mob/living/human/H)
	. = ..()
	if (.)
		arming_key_for_captain(H) // station_operatives/arming_key.dm

/datum/job/civilian/crew_round/station/command
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Command crew"
	department_id = "command"
	max_positions = 4
	uniform = /obj/item/clothing/under/generic_officer

/datum/job/civilian/crew_round/station/hop
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Head of Personnel"
	department_id = "service"
	head = TRUE
	max_positions = 1
	uniform = /obj/item/clothing/under/bartender

/datum/job/civilian/crew_round/station/service
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Service crew"
	department_id = "service"
	uniform = /obj/item/clothing/under/bartender

/datum/job/civilian/crew_round/station/hos
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Head of Security"
	department_id = "security"
	head = TRUE
	max_positions = 1
	uniform = /obj/item/clothing/under/police
	shoes = /obj/item/clothing/shoes/combat

/datum/job/civilian/crew_round/station/security
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Security crew"
	department_id = "security"
	max_positions = 6
	uniform = /obj/item/clothing/under/police
	shoes = /obj/item/clothing/shoes/combat

/datum/job/civilian/crew_round/station/ce
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Chief Engineer"
	department_id = "engineering"
	head = TRUE
	max_positions = 1

/datum/job/civilian/crew_round/station/engineering
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Engineering crew"
	department_id = "engineering"

/datum/job/civilian/crew_round/station/cmo
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Chief Medical Officer"
	department_id = "medical"
	head = TRUE
	max_positions = 1
	uniform = /obj/item/clothing/under/doctor

/datum/job/civilian/crew_round/station/medical
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Medical crew"
	department_id = "medical"
	uniform = /obj/item/clothing/under/scrubs/blue

/datum/job/civilian/crew_round/station/rd
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Research Director"
	department_id = "science"
	head = TRUE
	max_positions = 1
	uniform = /obj/item/clothing/under/cleansuit

/datum/job/civilian/crew_round/station/science
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Science crew"
	department_id = "science"
	uniform = /obj/item/clothing/under/cleansuit

/datum/job/civilian/crew_round/station/qm
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Quartermaster"
	department_id = "supply"
	head = TRUE
	max_positions = 1

/datum/job/civilian/crew_round/station/supply
	allowed_maps = list(MAP_STATION_CREW, MAP_STATION_EXTENDED)
	title = "Supply crew"
	department_id = "supply"

#undef STATION_CREW_THREAT_DELAY
