// The landing party prototype: one crew comes down on Mars together in one lander and prints a room to live in
// (docs/landing-party.md). maps/landing_party/landing_party.dmm, made by tools/procedural_maps like Mars and the Moon. It is in no vote list.

/obj/map_metadata/nomads/barren/landing_party
	ID = MAP_LANDING_PARTY
	title = "Far Footing"
	description = "One crew, one lander and a long way down. Land on Mars together, then print yourselves a room to live in."
	battle_name = "landing on Mars"
	mission_start_message = "<big>Your lander is in orbit over Mars. Pick someone to fly it, and talk them down.</big>"
	gamemode = "Landing party"
	gamemode_vote = FALSE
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
	availablefactions = list("Lander crew")
	tilted_view = TRUE
	respawn_delay = 600
	/// The lander on its way down, until it has landed.
	var/tmp/obj/structure/descent_craft/descent = null
	/// The landed Kettle.
	var/tmp/obj/structure/landed_lander/kettle/lander = null
	/// People who have joined and are about to be put aboard: each has a seat kept.
	var/tmp/list/boarding = list()

/obj/map_metadata/nomads/barren/landing_party/room_compartments()
	return TRUE

/obj/map_metadata/nomads/barren/landing_party/rooms_start_aired()
	return FALSE

/// Returns the lander on its way down, made on first use, or null once it has landed.
/obj/map_metadata/nomads/barren/landing_party/proc/craft()
	if (lander)
		return null
	if (!descent)
		// Somewhere in the middle of the map, so that there is ground to choose from on every side.
		var/turf/T = locate(round(world.maxx * rand(35, 65) / 100), round(world.maxy * rand(35, 60) / 100), 1)
		SET_WEAK(descent, new /obj/structure/descent_craft(T))
	return descent

/obj/map_metadata/nomads/barren/landing_party/nomad_role()
	return "Lander crew"

/obj/map_metadata/nomads/barren/landing_party/late_spawn_refusal(mob/new_player/P, rank)
	. = ..()
	if (. || lander)
		return
	var/obj/structure/descent_craft/C = craft()
	if (C && C.phase == DESCENT_DOWN)
		return "The lander is setting down. Try again in a moment."
	if (C && !C.has_room(length(boarding)))
		return "The lander is full. You can join once it is down."

/// The crew start aboard. Whoever comes after the landing starts at the lander.
/obj/map_metadata/nomads/barren/landing_party/join_spot(mob/living/human/H)
	if (lander)
		return get_turf(lander)
	boarding |= H
	addtimer(CALLBACK(src, PROC_REF(take_aboard), H), 1)
	return get_turf(craft())

/// Puts H aboard the lander once they are dressed. Someone it has no room for any more is brought to it once it is down.
/obj/map_metadata/nomads/barren/landing_party/proc/take_aboard(mob/living/human/H, waited = FALSE)
	boarding -= H
	if (QDELETED(H) || H.stat == DEAD)
		return
	var/obj/structure/descent_craft/C = craft()
	if (C?.board(H))
		return
	if (lander)
		H.forceMove(get_turf(lander))
		return
	if (!waited)
		to_chat(H, SPAN_NOTICE("The lander has no room for you on its way down. You will be brought to it when it lands."))
	addtimer(CALLBACK(src, PROC_REF(take_aboard), H, TRUE), 10)

// ---------------------------------------------------------------- the role

/datum/job/civilian/civnomad/lander_crew
	title = "Lander crew"
	allowed_maps = list(MAP_LANDING_PARTY)

/datum/job/civilian/civnomad/lander_crew/equip(mob/living/human/H, starter_kit_owner)
	if (!H)
		return FALSE
	H.make_nomad()
	H.lander_outfit()
	give_random_name(H)
	H.add_note("Role", "You are one of a <b>lander crew</b>. Get the lander down in one piece, then unfold the Loom and print a room that holds air. Your suit has air for half an hour; the Kettle fills it up again.")
	H.apply_birth_chart()
	return TRUE

/// Dresses this person for a landing: a sealed suit with a full tank over plain clothes.
/mob/living/human/proc/lander_outfit()
	equip_to_slot_or_del(new /obj/item/clothing/under/modern1(src), slot_w_uniform)
	equip_to_slot_or_del(new /obj/item/clothing/shoes/laceup(src), slot_shoes)
	equip_to_slot_or_del(new /obj/item/clothing/suit/pressure_suit(src), slot_wear_suit)
	equip_to_slot_or_del(new /obj/item/clothing/head/pressure_helmet(src), slot_head)
	equip_to_slot_or_del(new /obj/item/pressure_tank(src), slot_back)
	equip_to_slot_or_del(new /obj/item/pressure_suit_patch(src), slot_l_store)
