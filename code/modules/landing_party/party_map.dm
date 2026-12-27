// Sol Zero (landing party mode): one crew comes down on Mars together in one Kettle lander,
// builds a sealed outpost with the Loom, survives Martian hazards, and either launches home
// to orbit or establishes a self-sustaining colony (docs/landing-party.md).

// Base map hooks so Kettle, Loom and air units can notify Sol Zero cleanly.
/// Records a Sol Zero mission milestone when running on the landing party map.
/obj/map_metadata/proc/sol_zero_milestone(key)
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
	/// The lander on its way down, until it has landed.
	var/tmp/obj/structure/descent_craft/descent = null
	/// The landed Kettle.
	var/tmp/obj/structure/landed_lander/kettle/lander = null
	/// TRUE once the Kettle has touched down; prevents spawning a second orbital lander mid-round.
	var/tmp/landed_once = FALSE
	/// Where the Kettle touched down, used to locate nearby sealed rooms if the lander is lost.
	var/tmp/turf/landing_turf = null
	/// People who have joined and are about to be put aboard: each has a seat kept.
	var/tmp/list/boarding = list()
	/// People who joined while the lander was full and wake automatically on touchdown.
	var/tmp/list/waiting_for_landing = list()
	/// Current Martian Sol number (starts at 1, increments each Early Morning).
	var/tmp/sol = 1
	var/tmp/last_tod = "Morning"
	/// Milestone key -> Sol completed.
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

/obj/map_metadata/nomads/barren/landing_party/starting_time_of_day()
	return "Morning"

/obj/map_metadata/nomads/barren/landing_party/joins_at_start(mob/new_player/lobby)
	return FALSE

/obj/map_metadata/nomads/barren/landing_party/update_win_condition()
	return game_over

/obj/map_metadata/nomads/barren/landing_party/current_stat_message()
	return "Sol [sol] | [barren_hazard_status()] | [milestone_summary()]"

/obj/map_metadata/nomads/barren/landing_party/tick()
	if (game_over || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		return
	if (last_tod == "Night" && time_of_day == "Early Morning")
		sol++
		to_chat(world, SPAN_NOTICE("<font size=3>Sol [sol] begins on Mars.</font>"))
	last_tod = time_of_day
	check_wipe()

/// Returns the lander on its way down, made on first use, or null once a landing has occurred.
/obj/map_metadata/nomads/barren/landing_party/proc/craft()
	if (lander || landed_once)
		return null
	if (!descent)
		// Somewhere in the middle of the map, so that there is ground to choose from on every side.
		var/turf/T = locate(round(world.maxx * rand(35, 65) / 100), round(world.maxy * rand(35, 60) / 100), 1)
		SET_WEAK(descent, new /obj/structure/descent_craft(T))
	return descent

/// Records the landed Kettle K, wakes anyone waiting for touchdown and starts surface hazards after grace.
/obj/map_metadata/nomads/barren/landing_party/proc/register_lander(obj/structure/landed_lander/kettle/K)
	if (!istype(K) || QDELETED(K))
		return FALSE
	SET_WEAK(lander, K)
	landed_once = TRUE
	landing_turf = get_turf(K)
	sol_zero_milestone("touchdown")
	barren_hazards_set_grace()
	barren_hazards_clock()
	var/list/waiting = waiting_for_landing.Copy()
	waiting_for_landing = list()
	for (var/mob/living/human/H in waiting)
		if (!QDELETED(H) && H.stat != DEAD)
			H.forceMove(landing_turf)
			to_chat(H, SPAN_NOTICE("You arrive at the landed Kettle."))
	return TRUE

/// Returns a breathable printed floor near the landing site when the Kettle is gone, or null.
/obj/map_metadata/nomads/barren/landing_party/proc/find_pressurized_spawn()
	if (!isturf(landing_turf))
		return null
	for (var/turf/floor/printed/F in range(30, landing_turf))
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

/obj/map_metadata/nomads/barren/landing_party/late_spawn_refusal(mob/new_player/P, rank)
	. = ..()
	if (.)
		return
	if (game_over)
		return "This mission has ended."
	var/refusal = lives_refusal(P?.client?.ckey)
	if (refusal)
		return refusal
	if (lander)
		return null
	if (landed_once)
		if (!find_pressurized_spawn())
			return "The lander is gone and no sealed habitat remains."
		return null
	var/obj/structure/descent_craft/C = craft()
	if (C && (C.phase == DESCENT_DOWN || (C.phase == DESCENT_FLYING && C.height < DESCENT_BOARD_MIN_HEIGHT)))
		return "The lander is on final approach. Try again once it is down."
	if (C && !C.has_room(length(boarding)))
		return "The lander is full. You can join once it is down."

/// The crew start aboard. Whoever comes after the landing starts at the lander or a sealed printed room.
/obj/map_metadata/nomads/barren/landing_party/join_spot(mob/living/human/H)
	if (lander)
		return get_turf(lander)
	if (landed_once)
		return find_pressurized_spawn() || landing_turf || locate(round(world.maxx / 2), round(world.maxy / 2), 1)
	boarding |= H
	addtimer(CALLBACK(src, PROC_REF(take_aboard), H), 1)
	return get_turf(craft())

/// Puts H aboard the lander once they are dressed, or queues them for touchdown wakeup when full.
/obj/map_metadata/nomads/barren/landing_party/proc/take_aboard(mob/living/human/H)
	boarding -= H
	if (QDELETED(H) || H.stat == DEAD)
		return
	var/obj/structure/descent_craft/C = craft()
	if (C?.board(H))
		return
	if (lander)
		H.forceMove(get_turf(lander))
		return
	if (landed_once)
		var/turf/safe = find_pressurized_spawn() || landing_turf
		if (safe)
			H.forceMove(safe)
		return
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

/// Returns a short milestone summary for the Kettle panel and Status tab.
/obj/map_metadata/nomads/barren/landing_party/proc/milestone_summary()
	var/list/done = list()
	if (milestones["touchdown"])
		done += "Landed"
	if (milestones["first_breath"])
		done += "Habitat"
	if (milestones["outpost"])
		done += "Outpost"
	if (milestones["beacon"])
		done += "Colony"
	if (milestones["ascent"])
		done += "Ascent"
	return length(done) ? jointext(done, " -> ") : "In orbit"

/obj/map_metadata/nomads/barren/landing_party/sol_zero_status_lines()
	return list(
		"Sol [sol] ([time_of_day])",
		"Surface: [barren_hazard_status()]",
		"Progress: [milestone_summary()]"
	)

/obj/map_metadata/nomads/barren/landing_party/sol_zero_milestone(key)
	var/static/list/labels
	if (!labels)
		labels = list(
			"touchdown" = "Touchdown on Mars.",
			"first_breath" = "First sealed printed habitat pressurized.",
			"outpost" = "Outpost life support and power online.",
			"beacon" = "Colony beacon online - the outpost is self-sustaining. Keep building or lift off in the Kettle to finish the round.",
			"ascent" = "Orbital ascent achieved."
		)
	if (!istext(key) || !(key in labels) || milestones[key])
		return FALSE
	milestones[key] = sol
	to_chat(world, SPAN_NOTICE("<font size=3><b>Sol [sol] milestone:</b> [labels[key]]</font>"))
	log_game("Sol Zero milestone [key] reached on Sol [sol].")
	return TRUE

/obj/map_metadata/nomads/barren/landing_party/sol_zero_ascent_victory(obj/structure/landed_lander/L, list/riders)
	if (game_over)
		return TRUE
	sol_zero_milestone("ascent")
	var/list/names = list()
	for (var/mob/living/human/H in riders)
		if (!QDELETED(H))
			names += H.real_name
	var/crew_text = length(names) ? jointext(names, ", ") : "the crew"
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
	H.add_note("Role", "You are part of the <b>lander crew</b> (lives left: [left]). Land the Kettle, unfold the Loom and build a sealed outpost. Use your radio headset with ; to talk across the site. Toggle your helmet visor lamp in the dark, and refuel the Kettle to return to orbit or power a Colony Beacon.")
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
