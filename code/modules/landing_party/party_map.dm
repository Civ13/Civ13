// Sol Zero (landing party mode): one crew comes down on Mars together in one Kettle lander,
// builds a sealed outpost with the Loom, survives Martian hazards, and either launches home
// to orbit or establishes a self-sustaining colony (docs/landing-party.md).

// Base map hooks so Kettle, Loom and air units can notify Sol Zero cleanly.
/// Records a Sol Zero mission milestone when running on the landing party map.
/obj/map_metadata/proc/sol_zero_milestone(key, crew_id = null)
	return FALSE

/// Completes a standalone Sol Zero orbital ascent victory for lander L and its strapped riders.
/obj/map_metadata/proc/sol_zero_ascent_victory(obj/structure/landed_lander/L, list/riders)
	return FALSE

/// Returns short status lines (Sol count, hazards, milestones) for the Kettle UI and Status tab.
/obj/map_metadata/proc/sol_zero_status_lines()
	return list()

/obj/map_metadata/nomads/barren/landing_party
	ID = MAP_LANDING_PARTY
	title = "Sol Zero"
	description = "One crew, one lander and a long way down. Land on Mars together, print a sealed habitat, mine water ice and ore, and either launch back to orbit or build a lasting outpost."
	battle_name = "Sol Zero"
	mission_start_message = "<big>Your Kettle lander is in orbit over Mars. Pick a pilot, ready up and talk them down.</big>"
	gamemode = "Landing party"
	gamemode_vote = FALSE
	age = "2026"
	ordinal_age = 9
	age1_done = TRUE
	age2_done = TRUE
	age3_done = TRUE
	age4_done = TRUE
	age5_done = TRUE
	age6_done = TRUE
	age7_done = TRUE
	age8_done = TRUE
	age9_done = TRUE
	default_research = 240
	research_active = FALSE
	availablefactions = list("Lander crew")
	tilted_view = TRUE
	respawn_delay = 600
	var/lives_per_crew = SOL_ZERO_LIVES
	/// Number of simultaneous lander crews/squads (1 = classic single crew; 2..SOL_ZERO_MAX_LANDERS = competing drops).
	var/max_landers = 1
	/// The primary lander on its way down, until it has landed.
	var/tmp/obj/structure/descent_craft/descent = null
	/// The primary landed Kettle.
	var/tmp/obj/structure/landed_lander/kettle/lander = null
	/// TRUE once the primary Kettle has touched down; prevents spawning a second orbital lander mid-round.
	var/tmp/landed_once = FALSE
	/// Where the primary Kettle touched down, used to locate nearby sealed rooms if the lander is lost.
	var/tmp/turf/landing_turf = null
	/// People who have joined and are about to be put aboard: each has a seat kept.
	var/tmp/list/boarding = list()
	/// People who joined while the lander was full and wake automatically on touchdown.
	var/tmp/list/waiting_for_landing = list()
	/// Multi-lander per-squad state keyed by squad id ("alpha", "bravo", "charlie").
	var/tmp/list/squad_crafts = list()
	var/tmp/list/squad_landers = list()
	var/tmp/list/squad_landed_once = list()
	var/tmp/list/squad_landing_turfs = list()
	var/tmp/list/squad_boarding = list()
	var/tmp/list/squad_waiting = list()
	var/tmp/list/squad_milestones = list()
	/// ckey -> assigned squad id for this round (sticky across respawns).
	var/tmp/list/crew_squads = list()
	/// Squad id that won a competing-crew race, or null.
	var/tmp/winner_squad = null
	/// Current Martian Sol number (starts at 1, increments each Early Morning).
	var/tmp/sol = 1
	var/tmp/last_tod = "Morning"
	/// Milestone key -> Sol completed (first crew to achieve each milestone).
	var/tmp/list/milestones = list()
	/// ckey -> remaining lives for this round.
	var/tmp/list/lives = list()
	/// ckey -> TRUE after first spawn, so respawns receive the emergency spare kit.
	var/tmp/list/spawned_once = list()
	var/tmp/game_over = FALSE

/obj/map_metadata/nomads/barren/landing_party/New()
	..()
	barren_hazards_reset()
	last_tod = "Morning"

/obj/map_metadata/nomads/barren/landing_party/room_compartments()
	return TRUE

/obj/map_metadata/nomads/barren/landing_party/rooms_start_aired()
	return FALSE

/obj/map_metadata/nomads/barren/landing_party/env_sim_enabled(z = 0)
	return TRUE

/obj/map_metadata/nomads/barren/landing_party/env_ambient_profile_at(turf/T, storey = 0)
	return ENV_AMBIENT_MARS_THIN

/obj/map_metadata/nomads/barren/landing_party/starting_time_of_day()
	return "Morning"

/obj/map_metadata/nomads/barren/landing_party/joins_at_start(mob/new_player/lobby)
	return FALSE

/obj/map_metadata/nomads/barren/landing_party/update_win_condition()
	return game_over

/obj/map_metadata/nomads/barren/landing_party/current_stat_message()
	if (max_landers > 1)
		return "Sol [sol] | [barren_hazard_status()] | [sol_zero_scoreboard()]"
	return "Sol [sol] | [barren_hazard_status()] | [milestone_summary()]"

/obj/map_metadata/nomads/barren/landing_party/tick()
	if (game_over || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	if (last_tod == "Night" && time_of_day == "Early Morning")
		sol++
		to_chat(world, SPAN_NOTICE("<font size=3>Sol [sol] begins on Mars.</font>"))
	last_tod = time_of_day
	check_wipe()

/// Returns the ordered list of Sol Zero squad identifiers.
/proc/sol_zero_squad_ids()
	var/static/list/ids
	if (!ids)
		ids = list("alpha", "bravo", "charlie")
	return ids

/// Returns the display name for squad id (e.g. "alpha" -> "Alpha").
/proc/sol_zero_squad_name(id)
	switch (id)
		if ("alpha") return "Alpha"
		if ("bravo") return "Bravo"
		if ("charlie") return "Charlie"
	return istext(id) && length(id) ? capitalize(id) : "Alpha"

/// Returns the active squad ids for the current max_landers setting.
/obj/map_metadata/nomads/barren/landing_party/proc/active_squad_ids()
	var/list/all_ids = sol_zero_squad_ids()
	var/count = clamp(max_landers, 1, length(all_ids))
	. = list()
	for (var/i in 1 to count)
		. += all_ids[i]

/// Sets how many competing lander squads are active (1 to SOL_ZERO_MAX_LANDERS).
/obj/map_metadata/nomads/barren/landing_party/proc/configure_squads(count)
	max_landers = clamp(round(count), 1, SOL_ZERO_MAX_LANDERS)
	return max_landers

/// Picks an orbital starting turf for squad sid over a distinct sector of Mars.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_orbit_turf(sid)
	var/x_min = 35
	var/x_max = 65
	var/y_min = 35
	var/y_max = 60
	if (max_landers > 1)
		switch (sid)
			if ("alpha")
				x_min = 32
				x_max = 42
				y_min = 48
				y_max = 60
			if ("bravo")
				x_min = 58
				x_max = 68
				y_min = 48
				y_max = 60
			if ("charlie")
				x_min = 44
				x_max = 56
				y_min = 32
				y_max = 42
	return locate(round(world.maxx * rand(x_min, x_max) / 100), round(world.maxy * rand(y_min, y_max) / 100), 1)

/// Returns whether squad sid has already touched down this round.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_has_landed(sid)
	if (max_landers <= 1 && sid == "alpha")
		return landed_once
	return !!squad_landed_once[sid]

/// Returns the landed Kettle for squad sid if still standing, or null.
/obj/map_metadata/nomads/barren/landing_party/proc/lander_for(sid = "alpha")
	if (max_landers <= 1 && sid == "alpha")
		return (istype(lander) && !QDELETED(lander)) ? lander : null
	var/obj/structure/landed_lander/kettle/K = squad_landers[sid]
	if (istype(K) && !QDELETED(K))
		return K
	return null

/// Returns how many players are currently queued for boarding on squad sid.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_boarding_count(sid)
	if (max_landers <= 1 && sid == "alpha")
		return length(boarding)
	var/list/B = squad_boarding[sid]
	return islist(B) ? length(B) : 0

/// Returns the lander on its way down for squad sid (default primary/first open), or null once that squad has landed.
/obj/map_metadata/nomads/barren/landing_party/proc/craft(sid = null)
	if (!sid)
		if (max_landers <= 1)
			sid = "alpha"
		else
			for (var/id in active_squad_ids())
				var/obj/structure/descent_craft/open_c = craft(id)
				if (open_c && open_c.has_room(squad_boarding_count(id)))
					return open_c
			for (var/id in active_squad_ids())
				var/obj/structure/descent_craft/any_c = squad_crafts[id]
				if (istype(any_c) && !QDELETED(any_c))
					return any_c
			return null
	if (max_landers <= 1 && sid == "alpha")
		if (lander || landed_once)
			return null
		if (!landed_once)
			squad_landed_once -= "alpha"
			if (!lander)
				squad_landers -= "alpha"
	else if (lander_for(sid) || squad_landed_once[sid])
		return null
	var/obj/structure/descent_craft/C = squad_crafts[sid]
	if (istype(C) && !QDELETED(C))
		if (sid == "alpha" && !descent)
			SET_WEAK(descent, C)
		return C
	if (sid == "alpha" && istype(descent) && !QDELETED(descent))
		squad_crafts["alpha"] = descent
		return descent
	var/turf/T = squad_orbit_turf(sid)
	C = new /obj/structure/descent_craft(T)
	C.crew_id = sid
	C.crew_name = max_landers > 1 ? sol_zero_squad_name(sid) : null
	squad_crafts[sid] = C
	if (sid == "alpha")
		SET_WEAK(descent, C)
	return C

/// Records the landed Kettle K, wakes anyone waiting for its touchdown and starts surface hazards after first grace.
/obj/map_metadata/nomads/barren/landing_party/proc/register_lander(obj/structure/landed_lander/kettle/K)
	if (!istype(K) || QDELETED(K))
		return FALSE
	var/sid = K.crew_id || "alpha"
	K.crew_id = sid
	if (max_landers > 1 && !K.crew_name)
		K.crew_name = sol_zero_squad_name(sid)
	var/first_touchdown = !landed_once
	squad_landers[sid] = K
	squad_landed_once[sid] = TRUE
	squad_landing_turfs[sid] = get_turf(K)
	squad_crafts -= sid
	if (sid == "alpha" || !lander)
		SET_WEAK(lander, K)
		landing_turf = get_turf(K)
	landed_once = TRUE
	sol_zero_milestone("touchdown", sid)
	if (first_touchdown)
		barren_hazards_set_grace()
	barren_hazards_clock()
	var/turf/dest = get_turf(K)
	var/list/waiting = list()
	if (islist(squad_waiting[sid]))
		waiting += squad_waiting[sid]
		squad_waiting -= sid
	if (sid == "alpha" || max_landers <= 1)
		waiting |= waiting_for_landing
		waiting_for_landing = list()
	for (var/mob/living/human/H in waiting)
		if (!QDELETED(H) && H.stat != DEAD)
			H.forceMove(dest)
			to_chat(H, SPAN_NOTICE("You arrive at the landed Kettle."))
	return TRUE

/// Resolves the squad id associated with a human, lander, craft or nearby surface turf.
/obj/map_metadata/nomads/barren/landing_party/proc/crew_id_for(atom/A)
	if (!A)
		return null
	if (istype(A, /mob/living/human))
		var/key = crew_key(A)
		if (key && crew_squads[key])
			return crew_squads[key]
		var/mob/living/human/H = A
		if (istype(H.loc, /obj/structure/descent_craft))
			var/obj/structure/descent_craft/C = H.loc
			return C.crew_id
	if (istype(A, /obj/structure/landed_lander/kettle))
		var/obj/structure/landed_lander/kettle/K = A
		return K.crew_id
	if (istype(A, /obj/structure/descent_craft))
		var/obj/structure/descent_craft/DC = A
		return DC.crew_id
	var/turf/T = get_turf(A)
	if (!T)
		return null
	var/best_sid = null
	var/best_dist = INFINITY
	for (var/sid in squad_landing_turfs)
		var/turf/LT = squad_landing_turfs[sid]
		if (!LT || LT.z != T.z)
			continue
		var/d = get_dist(T, LT)
		if (d < best_dist)
			best_dist = d
			best_sid = sid
	return best_sid

/// Assigns human H to squad sid for the duration of the round.
/obj/map_metadata/nomads/barren/landing_party/proc/assign_squad(mob/living/human/H, sid)
	if (!istype(H) || !istext(sid) || !(sid in active_squad_ids()))
		return null
	var/key = crew_key(H)
	if (key)
		crew_squads[key] = sid
	return sid

/// Returns how many players are assigned to squad sid.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_member_count(sid)
	. = 0
	for (var/key in crew_squads)
		if (crew_squads[key] == sid)
			.++
	var/obj/structure/descent_craft/C = squad_crafts[sid]
	if (istype(C) && !QDELETED(C))
		. = max(., length(C.crew()) + squad_boarding_count(sid))

/// Returns whether squad sid can currently accept a joining player.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_can_join(sid)
	if (lander_for(sid))
		return TRUE
	if (squad_has_landed(sid))
		return !!find_pressurized_spawn(sid)
	var/obj/structure/descent_craft/C = craft(sid)
	return C && C.has_room(squad_boarding_count(sid))

/// Picks the squad for human H (sticky if already assigned, preferred if valid, else least-populated open squad).
/obj/map_metadata/nomads/barren/landing_party/proc/pick_squad_for(mob/living/human/H = null, preferred = null)
	if (max_landers <= 1)
		return "alpha"
	var/key = istype(H) ? crew_key(H) : null
	if (key && crew_squads[key])
		return crew_squads[key]
	if (preferred && (preferred in active_squad_ids()) && squad_can_join(preferred))
		return preferred
	var/best = null
	var/best_n = INFINITY
	for (var/sid in active_squad_ids())
		if (!squad_can_join(sid))
			continue
		var/n = squad_member_count(sid)
		if (n < best_n)
			best_n = n
			best = sid
	return best || active_squad_ids()[1]

/// Returns a breathable printed floor near squad sid's landing site when its Kettle is gone, or null.
/obj/map_metadata/nomads/barren/landing_party/proc/find_pressurized_spawn(sid = null)
	var/turf/base = (sid && squad_landing_turfs[sid]) ? squad_landing_turfs[sid] : landing_turf
	if (!isturf(base))
		return null
	for (var/turf/floor/printed/F in range(30, base))
		if (!F.density && F.outside_air_breathable() && !(storey_locate(/obj/structure/simple_door, F, src)))
			return F
	return null

/obj/map_metadata/nomads/barren/landing_party/nomad_role()
	return "Lander crew"

/// Returns the ckey used to track lives for human H, or null.
/obj/map_metadata/nomads/barren/landing_party/proc/crew_key(mob/living/human/H)
	if (!istype(H))
		return null
	if (H.client)
		return H.client.ckey
	if (H.ckey)
		return H.ckey
	if (H.mind && H.mind.key)
		return ckey(H.mind.key)
	return null

/// Returns how many lives the player with key has remaining.
/obj/map_metadata/nomads/barren/landing_party/proc/lives_of(key)
	return isnull(lives[key]) ? lives_per_crew : lives[key]

/// Returns a refusal reason if key is out of lives, or null.
/obj/map_metadata/nomads/barren/landing_party/proc/lives_refusal(key)
	if (key && !isnull(lives[key]) && lives[key] <= 0)
		return "You are out of lives for this mission. Watch the rest as a ghost."
	return null

/// Returns a refusal reason for joining squad sid, or null when joinable.
/obj/map_metadata/nomads/barren/landing_party/proc/squad_join_refusal(sid)
	if (lander_for(sid))
		return null
	if (squad_has_landed(sid))
		if (!find_pressurized_spawn(sid))
			return "The lander is gone and no sealed habitat remains."
		return null
	var/obj/structure/descent_craft/C = craft(sid)
	if (C && (C.phase == DESCENT_DOWN || (C.phase == DESCENT_FLYING && C.height < DESCENT_BOARD_MIN_HEIGHT)))
		return "The lander is on final approach. Try again once it is down."
	if (C && !C.has_room(squad_boarding_count(sid)))
		return "The lander is full. You can join once it is down."
	return null

/obj/map_metadata/nomads/barren/landing_party/late_spawn_refusal(mob/new_player/P, rank)
	. = ..()
	if (.)
		return
	if (game_over)
		return "This mission has ended."
	var/key = P?.client?.ckey
	var/refusal = lives_refusal(key)
	if (refusal)
		return refusal
	if (max_landers <= 1)
		return squad_join_refusal("alpha")
	if (key && crew_squads[key])
		return squad_join_refusal(crew_squads[key])
	for (var/sid in active_squad_ids())
		if (!squad_join_refusal(sid))
			return null
	return "All landers are full or on final approach. Try again once one is down."

/// The crew start aboard their squad's lander. Whoever comes after touchdown starts at their Kettle or sealed printed room.
/obj/map_metadata/nomads/barren/landing_party/join_spot(mob/living/human/H)
	var/sid = pick_squad_for(H)
	if (max_landers > 1 && istype(H))
		assign_squad(H, sid)
	var/obj/structure/landed_lander/kettle/K = lander_for(sid)
	if (K)
		return get_turf(K)
	if (squad_has_landed(sid))
		return find_pressurized_spawn(sid) || squad_landing_turfs[sid] || landing_turf || locate(round(world.maxx / 2), round(world.maxy / 2), 1)
	boarding |= H
	if (!islist(squad_boarding[sid]))
		squad_boarding[sid] = list()
	squad_boarding[sid] |= H
	addtimer(CALLBACK(src, PROC_REF(take_aboard), H, sid), 1)
	return get_turf(craft(sid))

/// Puts H aboard their squad's lander once they are dressed, or queues them for touchdown wakeup when full.
/obj/map_metadata/nomads/barren/landing_party/proc/take_aboard(mob/living/human/H, sid = "alpha")
	boarding -= H
	if (islist(squad_boarding[sid]))
		squad_boarding[sid] -= H
	if (QDELETED(H) || H.stat == DEAD)
		return
	var/obj/structure/descent_craft/C = craft(sid)
	if (C?.board(H))
		return
	var/obj/structure/landed_lander/kettle/K = lander_for(sid)
	if (K)
		H.forceMove(get_turf(K))
		return
	if (squad_has_landed(sid))
		var/turf/safe = find_pressurized_spawn(sid) || squad_landing_turfs[sid] || landing_turf
		if (safe)
			H.forceMove(safe)
		return
	if (!islist(squad_waiting[sid]))
		squad_waiting[sid] = list()
	squad_waiting[sid] |= H
	if (sid == "alpha" || max_landers <= 1)
		waiting_for_landing |= H
	to_chat(H, SPAN_NOTICE("The lander has no room on its way down. You will be brought to it once it lands."))

/// Tears a dead crewmember's suit and vents their tank so suicide cannot duplicate gear, and updates lives.
/obj/map_metadata/nomads/barren/landing_party/proc/crew_died(mob/living/human/H)
	if (!istype(H))
		return
	var/obj/item/clothing/suit/pressure_suit/S = H.wear_suit
	if (istype(S))
		S.integrity = 0
	var/obj/item/pressure_tank/A = H.back
	if (istype(A))
		A.air_seconds = 0
	var/key = crew_key(H)
	if (!key)
		return
	lives[key] = max(0, lives_of(key) - 1)
	var/left = lives[key]
	if (left > 0)
		to_chat(H, SPAN_WARNING("You have [left] [left == 1 ? "life" : "lives"] left. You will return in an emergency spare suit with ten minutes of air."))
	else
		to_chat(H, SPAN_WARNING("You are out of lives for this mission."))
	check_wipe()

/// Ends the mission in defeat when all joined crew are dead and out of lives.
/obj/map_metadata/nomads/barren/landing_party/proc/check_wipe()
	if (game_over || !landed_once || !length(lives))
		return FALSE
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.stat != DEAD && H.original_job_title == nomad_role())
			return FALSE
	for (var/key in lives)
		if (lives[key] > 0)
			return FALSE
	end_mission("All crew are lost on Mars on Sol [sol].", FALSE)
	return TRUE

/// Returns a short milestone summary for a milestone map (or global milestones when omitted).
/obj/map_metadata/nomads/barren/landing_party/proc/milestone_summary(list/source = null)
	var/list/M = islist(source) ? source : milestones
	var/list/done = list()
	if (M["touchdown"])
		done += "Landed"
	if (M["first_breath"])
		done += "Habitat"
	if (M["outpost"])
		done += "Outpost"
	if (M["beacon"])
		done += "Colony"
	if (M["ascent"])
		done += "Ascent"
	return length(done) ? jointext(done, " -> ") : "In orbit"

/// Returns a concise competing-crew scoreboard across all active squads.
/obj/map_metadata/nomads/barren/landing_party/proc/sol_zero_scoreboard()
	var/list/parts = list()
	for (var/sid in active_squad_ids())
		var/list/sm = islist(squad_milestones[sid]) ? squad_milestones[sid] : list()
		parts += "[sol_zero_squad_name(sid)]: [milestone_summary(sm)]"
	return jointext(parts, " | ")

/obj/map_metadata/nomads/barren/landing_party/sol_zero_status_lines()
	. = list(
		"Sol [sol] ([time_of_day])",
		"Surface: [barren_hazard_status()]",
		"Progress: [milestone_summary()]"
	)
	if (max_landers > 1)
		. += "Crews: [sol_zero_scoreboard()]"

/obj/map_metadata/nomads/barren/landing_party/sol_zero_milestone(key, crew_id = null)
	var/static/list/labels
	if (!labels)
		labels = list(
			"touchdown" = "Touchdown on Mars.",
			"first_breath" = "First sealed printed habitat pressurized.",
			"outpost" = "Outpost life support and power online.",
			"beacon" = "Colony beacon online - the outpost is self-sustaining. Keep building or lift off in the Kettle to finish the round.",
			"ascent" = "Orbital ascent achieved."
		)
	if (!istext(key) || !(key in labels))
		return FALSE
	var/sid = istype(crew_id, /atom) ? crew_id_for(crew_id) : (istext(crew_id) ? crew_id : null)
	var/newly_recorded = FALSE
	if (sid)
		if (!islist(squad_milestones[sid]))
			squad_milestones[sid] = list()
		if (!squad_milestones[sid][key])
			squad_milestones[sid][key] = sol
			newly_recorded = TRUE
	if (!milestones[key])
		milestones[key] = sol
		newly_recorded = TRUE
	if (!newly_recorded)
		return FALSE
	var/prefix = (max_landers > 1 && sid) ? " (Crew [sol_zero_squad_name(sid)])" : ""
	to_chat(world, SPAN_NOTICE("<font size=3><b>Sol [sol] milestone[prefix]:</b> [labels[key]]</font>"))
	log_game("Sol Zero milestone [key][prefix] reached on Sol [sol].")
	return TRUE

/obj/map_metadata/nomads/barren/landing_party/sol_zero_ascent_victory(obj/structure/landed_lander/L, list/riders)
	if (game_over)
		return TRUE
	var/sid = istype(L, /obj/structure/landed_lander/kettle) ? L:crew_id : null
	sol_zero_milestone("ascent", sid)
	if (sid)
		winner_squad = sid
	var/list/names = list()
	for (var/mob/living/human/H in riders)
		if (!QDELETED(H))
			names += H.real_name
	var/crew_text = length(names) ? jointext(names, ", ") : "the crew"
	if (max_landers > 1 && sid)
		end_mission("Crew [sol_zero_squad_name(sid)] wins on Sol [sol]! Their Kettle lifts off for orbit with [crew_text] aboard.", TRUE)
	else
		end_mission("The Kettle lifts off for orbit on Sol [sol] with [crew_text] aboard.", TRUE)
	return TRUE

/// Ends the Sol Zero round with a mission summary.
/obj/map_metadata/nomads/barren/landing_party/proc/end_mission(text, victory = FALSE)
	if (game_over)
		return
	game_over = TRUE
	var/tag = victory ? "Mission complete" : "Mission failed"
	to_chat(world, "<font size=4><b>[tag]:</b> [text] Progress: [milestone_summary()].</font>")
	log_game("Sol Zero ended ([tag]): [text]")
	round_finished = TRUE
	if (ticker)
		ticker.finished = TRUE

/// Death hook notifying Sol Zero when a lander crewmember dies.
/hook/death/proc/landing_party_death(mob/living/human/H, gibbed)
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	if (istype(M) && istype(H) && H.original_job_title == M.nomad_role())
		M.crew_died(H)
	return TRUE

// ---------------------------------------------------------------- the role

/datum/job/civilian/civnomad/lander_crew
	title = "Lander crew"
	allowed_maps = list(MAP_LANDING_PARTY)

/datum/job/civilian/civnomad/lander_crew/equip(mob/living/human/H, starter_kit_owner)
	if (!H)
		return FALSE
	H.make_nomad()
	var/obj/map_metadata/nomads/barren/landing_party/M = map
	var/key = istype(M) ? (M.crew_key(H) || starter_kit_owner) : null
	var/spare = FALSE
	if (istype(M) && key)
		if (M.spawned_once[key])
			spare = TRUE
		else
			M.spawned_once[key] = TRUE
			if (isnull(M.lives[key]))
				M.lives[key] = M.lives_per_crew
	H.lander_outfit(spare)
	give_random_name(H)
	H.apply_birth_chart()
	H.setStat("crafting", max(H.getStat("crafting"), STAT_MEDIUM_HIGH))
	H.setStat("medical", max(H.getStat("medical"), STAT_NORMAL))
	var/left = (istype(M) && key) ? M.lives_of(key) : SOL_ZERO_LIVES
	var/squad_note = ""
	if (istype(M) && M.max_landers > 1 && key)
		var/sid = M.pick_squad_for(H)
		M.assign_squad(H, sid)
		squad_note = " You are assigned to <b>Crew [sol_zero_squad_name(sid)]</b>."
	H.add_note("Role", "You are part of the <b>lander crew</b> (lives left: [left]).[squad_note] Land the Kettle, unfold the Loom and build a sealed outpost. Use your radio headset with ; to talk across the site. Toggle your helmet visor lamp in the dark, and refuel the Kettle to return to orbit or power a Colony Beacon.")
	return TRUE

/// Dresses this person for Mars: full suit, helmet, tank, headset and patch kit, or an emergency spare kit on respawn.
/mob/living/human/proc/lander_outfit(spare = FALSE)
	equip_to_slot_or_del(new /obj/item/clothing/under/modern1(src), slot_w_uniform)
	equip_to_slot_or_del(new /obj/item/clothing/shoes/laceup(src), slot_shoes)
	equip_to_slot_or_del(new /obj/item/clothing/suit/pressure_suit(src), slot_wear_suit)
	equip_to_slot_or_del(new /obj/item/clothing/head/pressure_helmet(src), slot_head)
	var/obj/item/pressure_tank/tank = new /obj/item/pressure_tank(src)
	if (spare)
		tank.air_seconds = 600
	equip_to_slot_or_del(tank, slot_back)
	equip_to_slot_or_del(new /obj/item/weapon/radio/walkietalkie/headset(src), slot_l_ear)
	if (!spare)
		equip_to_slot_or_del(new /obj/item/pressure_suit_patch(src), slot_l_store)
