// Liminal Facility finite escape round, played on the maps in maps/liminal
// (python3 -m tools.liminal_maps ready). The PvE map vote offers all three.
// Deliberately does not reuse the Lights Out constructor (jungle hazards,
// piranhas, extraction-area deletion) or its poll-count extraction timer.

// The round types of the vote at the start (round_types). Team Escape is the
// default; Scattered needs a few people and has room for more.
#define LIMINAL_TEAM "Team Escape"
#define LIMINAL_SCATTERED "Scattered"

/obj/map_metadata/liminal_facility
	ID = MAP_LIMINAL_FACILITY
	title = "Backrooms: The Pool Hall"
	description = "Find the route marker, reset the service panel and leave through the egress before the facility closes in."
	no_winner = "The team is still inside."
	faction_organization = list(CIVILIAN)
	faction1 = CIVILIAN
	faction2 = CIVILIAN
	roundend_condition_sides = list(list(CIVILIAN) = /area/caribbean/liminal/extraction)
	faction_distribution_coeffs = list(CIVILIAN = 1)
	age = "1990"
	ordinal_age = 7
	is_singlefaction = TRUE
	is_RP = TRUE
	gamemode_vote = FALSE
	gamemode = LIMINAL_TEAM
	battle_name = "the facility"
	mission_start_message = "<font size=4>Find the route marker, reset the service panel, then escape through the egress.</font>"
	respawn_delay = 36000
	valid_weather_types = list(WEATHER_NONE)
	no_time_of_day_cycle = TRUE
	times_of_day = list("Night")
	ambience = list()
	research_active = FALSE
	override_global_recipes = "liminal" // no recipe list: only the utensil fallback
	// Tunables, validated by /datum/liminal_round/proc/configure.
	var/hold_seconds = 20
	var/deadline_minutes = 15
	var/team_cap = 12
	var/scattered_cap = 24
	var/scattered_least = 5 // players for the vote to offer it
	var/scattered_window = 3000 // 5 min to join it
	var/scenario_year = 1990
	var/threat_enabled = TRUE
	var/threat_type = /mob/living/simple_animal/hostile/echofiend/listener
	var/threat_clearance = 7 // no participant this close to the site, or seeing it
	var/mob/living/threat // the latest
	var/list/turf/open_tiles = null // where people and later threats may appear
	var/datum/liminal_round/liminal
	var/datum/liminal_era_policy/era_policy
	var/announced = FALSE

/obj/map_metadata/liminal_facility/second
	ID = MAP_LIMINAL_FACILITY_2
	title = "Backrooms: The Car Park"
	threat_type = /mob/living/simple_animal/hostile/prowler/attendant

/obj/map_metadata/liminal_facility/third
	ID = MAP_LIMINAL_FACILITY_3
	title = "Backrooms: The Birthday Party"
	threat_type = /mob/living/simple_animal/hostile/prowler/guest

/obj/map_metadata/liminal_facility/New()
	..()
	liminal = new
	era_policy = new(scenario_year)
	if (!liminal.configure(hold_seconds, deadline_minutes, team_cap))
		liminal.fail("CONFIG")
	spawn(0)
		liminal_loop()

/obj/map_metadata/liminal_facility/round_types()
	. = list()
	.[LIMINAL_TEAM] = 0
	.[LIMINAL_SCATTERED] = scattered_least

/obj/map_metadata/liminal_facility/default_round_type(players)
	return players > team_cap ? LIMINAL_SCATTERED : LIMINAL_TEAM

/// Prepares the facility run, validating its state and the era policy. Returns TRUE when it is ready or under way.
/obj/map_metadata/liminal_facility/proc/prepare()
	if (liminal.state != "VALIDATED")
		return liminal.state == "READY" || liminal.state == "EXPLORING"
	if (!era_policy.admit_z(z))
		liminal.fail("ERA_POLICY")
		log_game("Liminal era policy refused: [jointext(era_policy.refused, ", ")]")
		return FALSE
	if (gamemode == LIMINAL_SCATTERED)
		liminal.scatter(scattered_cap, scattered_window)
	return liminal.ready(era_policy)

/obj/map_metadata/liminal_facility/late_spawn_refusal(mob/new_player/player, rank)
	if (liminal && liminal.joined >= liminal.max_participants)
		return "This round is full: it has room for [liminal.max_participants] players."
	return ..()

/// Returns TRUE when someone can stand on T. Props stop a walker even without density.
/obj/map_metadata/liminal_facility/proc/open_tile(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/obj/O in T) // any storey: the facility has one
		if (O.density || istype(O, /obj/structure/props))
			return FALSE
	return TRUE

/// Returns the open tiles of the facility on this side of the sealed exit.
/obj/map_metadata/liminal_facility/proc/facility_tiles()
	if (!open_tiles)
		open_tiles = list()
		for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
			if (istype(T.loc, /area/caribbean/liminal) && !istype(T.loc, /area/caribbean/liminal/extraction) && open_tile(T))
				open_tiles += T
	return open_tiles

/// Returns the distance from T to the nearest living person other than skip, or to the nearest threat if that is less.
/obj/map_metadata/liminal_facility/proc/company_distance(turf/T, mob/living/skip)
	. = 1000
	for (var/mob/living/human/H in human_mob_list)
		var/turf/there = get_turf(H)
		if (H != skip && H.stat != DEAD && there && there.z == T.z)
			. = min(., get_dist(T, there))
	for (var/mob/living/M in mob_list)
		if (istype(M, threat_type) && M.stat != DEAD && M.z == T.z)
			. = min(., get_dist(T, M))

// A team starts together, each on a tile of their own beside the start. In a
// Scattered round everyone starts far from everyone else.
/obj/map_metadata/liminal_facility/join_spot(mob/living/human/H)
	if (liminal && liminal.scattered)
		var/list/tiles = facility_tiles()
		var/farthest = -1
		for (var/i = 1 to min(30, tiles.len))
			var/turf/T = pick(tiles)
			var/distance = company_distance(T, H)
			if (distance > farthest)
				farthest = distance
				. = T
		return .
	var/list/starts = latejoin_turfs["JoinLateLiminal"]
	if (!length(starts))
		return null
	var/list/queue = list(pick(starts))
	for (var/i = 1, i <= queue.len && i <= 60, i++)
		var/turf/T = queue[i]
		if (!(locate(/mob/living) in T)) // any storey
			return T
		for (var/D in cardinal)
			var/turf/N = get_step(T, D)
			if (open_tile(N))
				queue |= N
	return queue[1]

/// Admits H to the facility run if it is prepared. Returns FALSE on failure.
/obj/map_metadata/liminal_facility/proc/join(mob/living/human/H)
	if (!prepare())
		return FALSE
	return liminal.admit(H, world.time)

/// Counts the participants who are alive, conscious in the exit, and alive with their player connected. Returns the three counts as a list.
/obj/map_metadata/liminal_facility/proc/survey()
	var/alive = 0
	var/in_zone = 0
	var/present = 0
	for (var/mob/living/human/H in liminal.participants)
		if (QDELETED(H) || H.stat == DEAD)
			continue
		alive++
		if (H.client || !H.mind || agent_characters[H])
			present++
		if (H.stat == CONSCIOUS && istype(get_area(H), /area/caribbean/liminal/extraction))
			in_zone++
	return list(alive, in_zone, present)

/// Lets everyone who is in the open exit of a Scattered round out: they watch the rest of the round.
/obj/map_metadata/liminal_facility/proc/let_out()
	for (var/mob/living/human/H in liminal.participants.Copy())
		if (QDELETED(H) || !istype(get_area(H), /area/caribbean/liminal/extraction) || !liminal.get_out(H))
			continue
		to_chat(world, "<font size=3><span class='notice'>[H.real_name] got out.</span></font>")
		H.ghostize(FALSE)
		qdel(H)

/// Advances the facility run state at time now using the current participant counts.
/obj/map_metadata/liminal_facility/proc/advance(now)
	if (liminal.scattered)
		let_out()
	var/before = liminal.state
	var/list/counts = survey()
	liminal.advance(now, counts[1], counts[2], counts[3])
	if (liminal.state == before)
		return
	switch (liminal.state)
		if ("EXTRACTING")
			to_chat(world, "<font size=3><span class='notice'>Hold the egress for [hold_seconds] seconds!</span></font>")
		if ("TASKS_DONE")
			if (before == "EXTRACTING")
				to_chat(world, "<font size=3><span class='warning'>Too few people are holding the egress.</span></font>")
	if (liminal.terminal())
		finish()

// The exported threat site, or null. The exporter places at most one
// LiminalThreat landmark; like other named landmarks it leaves only its turf.
/// Returns a threat spawn turf on this level, or null if there is none.
/obj/map_metadata/liminal_facility/proc/threat_site()
	var/list/sites = latejoin_turfs["LiminalThreat"]
	if (!islist(sites))
		return null
	for (var/turf/T in sites)
		if (T.z == z)
			return T
	return null

// Clear when no living human (participant or late explorer, wherever they
// stand, even inside a locker) is within threat_clearance tiles or has an
// unblocked line to the site within a screen. hearers() checks opacity only,
// so a dark corridor does not count as hiding the site.
/// Returns TRUE when no living player can see the threat site.
/obj/map_metadata/liminal_facility/proc/threat_site_clear(turf/site)
	var/list/sightline = hearers(world.view, site)
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD)
			continue
		var/turf/T = get_turf(H)
		if (!T || T.z != site.z)
			continue
		if (get_dist(T, site) <= threat_clearance || (H in sightline))
			return FALSE
	return TRUE

/// Returns an open tile where a further threat can appear unseen, or null when a few tries found none.
/obj/map_metadata/liminal_facility/proc/hidden_tile()
	var/list/tiles = facility_tiles()
	for (var/i = 1 to min(10, tiles.len))
		var/turf/T = pick(tiles)
		if (company_distance(T) > threat_clearance && threat_site_clear(T))
			return T
	return null

// Places the first threat once its grace has passed and its site is out of
// sight; a map without a site, or with threats disabled, never gets one. The
// others of a bigger round, and all in a Scattered one, come one by one
// wherever nobody is looking.
/// Places the threat at time now if one is due and its site is usable. Returns FALSE if not placed.
/obj/map_metadata/liminal_facility/proc/place_threat(now)
	var/list/counts = survey()
	if (!liminal.threat_due(now, liminal.threats_wanted(counts[1])))
		return FALSE
	var/turf/site = threat_enabled ? threat_site() : null
	if (!site)
		liminal.threat_placed(0)
		return FALSE
	if (!liminal.threats)
		// A restored world restarts the round datum, but not its mobs.
		var/restored = 0
		for (var/mob/living/M in mob_list)
			if (istype(M, threat_type) && M.z == site.z)
				threat = M
				restored++
		if (restored)
			liminal.threat_placed(restored, now)
			return FALSE
	if (liminal.threats || liminal.scattered) // someone scattered may stand at the site
		site = hidden_tile()
	if (!site || !threat_site_clear(site))
		return FALSE
	threat = new threat_type(site)
	liminal.threat_placed(1, now)
	log_game("Liminal threat [threat] placed at [site.x],[site.y],[site.z]")
	return TRUE

/// Announces the end of the facility run once.
/obj/map_metadata/liminal_facility/proc/finish()
	if (announced)
		return
	announced = TRUE
	var/message = liminal.left.len ? "[liminal.left.len] of [liminal.joined] got out of the facility: [english_list(liminal.left)]." : liminal.state == "ESCAPED" ? "The team has escaped the facility!" : "The facility has claimed everyone ([liminal.end_reason == "DEADLINE" ? "time ran out" : "no one survived"])."
	to_chat(world, "<font size=4><span class='notice'>[message]</span></font>")
	win_condition_spam_check = TRUE
	ticker.finished = TRUE

/// Loops while the run is active, preparing the facility and placing threats.
/obj/map_metadata/liminal_facility/proc/liminal_loop()
	while (!liminal.terminal())
		sleep(10)
		if (ticker && ticker.current_state == GAME_STATE_PLAYING)
			prepare()
			place_threat(world.time)
			advance(world.time)
			offer_creatures()
	finish()

/obj/map_metadata/liminal_facility/update_win_condition()
	if (liminal && liminal.terminal())
		finish()
		return FALSE
	next_win = -1
	current_win_condition = no_winner
	win_condition.hash = 0
	last_win_condition = win_condition.hash
	return TRUE

/datum/job/civilian/liminal_surveyor
	loadout_preview = FALSE // equip() issues kit through the facility's era policy
	title = "Facility Surveyor"
	spawn_location = "JoinLateLiminal"
	allowed_maps = list(MAP_LIMINAL_FACILITY, MAP_LIMINAL_FACILITY_2, MAP_LIMINAL_FACILITY_3)
	min_positions = 24
	max_positions = 24
	can_be_female = TRUE

/datum/job/civilian/liminal_surveyor/equip(mob/living/human/H)
	var/obj/map_metadata/liminal_facility/M = map
	if (!H || !istype(M))
		return FALSE
	var/datum/liminal_era_policy/P = M.era_policy
	P.issue(/obj/item/clothing/shoes/laceup, H, slot_shoes)
	P.issue(/obj/item/clothing/under/mechanic_outfit, H, slot_w_uniform)
	P.issue(/obj/item/flashlight/flashlight, H, slot_belt)
	if (!M.join(H))
		H.add_note("Role", "You arrived after the others set out. You can explore, but only those who came first can escape.")
	else if (M.liminal.scattered)
		H.add_note("Role", "You are on your own. Somebody has to find the route marker and then reset the service panel to unlock the egress. After that, everyone who walks into the egress gets out. You have [M.deadline_minutes] minutes.")
		to_chat(H, "<font size=3><span class='notice'>You are alone. The others are somewhere else in here.</span></font>")
	else
		H.add_note("Role", "Find the route marker, reset the service panel, then hold the egress for [M.hold_seconds] seconds with at least half of your living team. You have [M.deadline_minutes] minutes.")
	H.setStat("strength", STAT_NORMAL)
	H.setStat("crafting", STAT_NORMAL)
	H.setStat("rifle", STAT_NORMAL)
	H.setStat("dexterity", STAT_NORMAL)
	H.setStat("swords", STAT_NORMAL)
	H.setStat("pistol", STAT_NORMAL)
	H.setStat("bows", STAT_NORMAL)
	H.setStat("medical", STAT_NORMAL)
	return TRUE

#undef LIMINAL_TEAM
#undef LIMINAL_SCATTERED
