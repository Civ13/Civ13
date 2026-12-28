/mob/living/human
	name = "unknown"
	real_name = "unknown"
	voice_name = "unknown"
	icon = 'icons/mob/human.dmi'
	icon_state = "human_m_s"
	var/can_mutate = FALSE //from high rads, into ant etc
	var/tmp/looking = FALSE
	var/look_amount = 3
	var/can_defib = TRUE //Horrible damage (like beheadings) will prevent defibbing organics.
	var/spawned_at_fob = FALSE // For spawning in at an FOB or your normal job spawnpoint
	var/tmp/obj/structure/barbwire/immune_to_barbwire = null

/mob/living/human/New(var/new_loc, var/new_species = null)

	if (original_job_title && !client)
		if (job_master)
			for (var/datum/job/J in job_master.occupations)
				if (J.title == original_job_title)
					original_job = J
					break

	body_build = get_body_build(gender)

	if (!dna)
		dna = new /datum/dna(null)
		// Species name is handled by set_species()

	if (!species)
		if (new_species)
			set_species(new_species,1)
		else
			set_species()

	if (species)
		real_name = species.get_random_name(gender)
		name = real_name
		if (mind)
			mind.name = real_name

	hud_list[BASE_FACTION]	  = image('icons/mob/hud_1713.dmi', src, "")
	hud_list[FACTION_TO_ENEMIES]	  = image('icons/mob/hud_1713.dmi', src, "")
	hud_list[SQUAD_FACTION]	  = image('icons/mob/hud_1713.dmi', src, "")
	human_mob_list |= src

	..()
	if (isturf(loc))
		npc_spatial_index_mob(src)

	var/obj/item/organ/external/head/U = locate() in organs
	if (istype(U))
		U.teeth_list.Cut() //Clear out their mouth of teeth
		U.reset_dental_state()
		var/obj/item/stack/teeth/T = new species.teeth_type(U)
		U.max_teeth = T.max_amount //Set max teeth for the head based on teeth spawntype
		T.amount = T.max_amount
		U.teeth_list += T

	if (dna)
		dna.ready_dna(src)
		dna.real_name = real_name
		sync_organ_dna()

	make_blood()
	if (map)
		if (map.civilizations == TRUE && map.ID != MAP_PEPELSIBIRSK)
			nutrition = rand(max_nutrition * 0.45, max_nutrition * 0.55) // 270 to 330
			water = round(rand(max_water * 0.45, max_water * 0.55)) // 225 to 275
		if (map.ID == MAP_GULAG13 || map.ID == MAP_BAGNE13)
			spawn(10)
				if (istype(original_job, /datum/job/civilian/prisoner))
					nutrition = max_nutrition*0.1
					calories = CALORIE_LEAN // prisoners arrive underfed (diet/calories.dm)
					water = max_water*0.2
		else if (map.ID == MAP_ANTARCTICA)
			spawn(10)
				if (istype(original_job, /datum/job/civilian/prisoner))
					nutrition = max_nutrition*0.5
					water = max_water*0.5
		else
			nutrition = max_nutrition
			water = max_water
	else
		nutrition = max_nutrition
		water = max_water
	for (var/hairstyle in hair_styles_list)
		var/datum/sprite_accessory/S = hair_styles_list[hairstyle]
		if (S.name == h_style)
			h_growth = hair_styles_list[hairstyle].growth

	for (var/facialstyle in facial_hair_styles_list)
		var/datum/sprite_accessory/S = facial_hair_styles_list[facialstyle]
		if (S.name == f_style)
			f_growth = facial_hair_styles_list[facialstyle].growth

	spawn (10)
		if (client)
			human_clients_mob_list |= src
			if (config.allow_selfheal)
				verbs |= /mob/living/human/proc/selfheal
				verbs |= /mob/living/human/proc/selfrevive
	// Capture Gaia's birthplace before the player can walk across a biome edge.
	var/area/birth_area = null
	if (map && map.ID == MAP_NOMADS_GAIA)
		birth_area = get_area(new_loc)
	if (!persistence_restored)
		spawn(5)
			nomads_spawn(birth_area)
/mob/living/human/Destroy()
	close_faction_symbol_editor()
	limb_rig_drop() // dancing.dm
	faction_seat_departs() // faction_seat_hold.dm
	QDEL_NULL(evidence_board)
	var/mob/living/simple_animal/old_mount = riding_mob
	riding = FALSE
	SET_LAZY(riding_mob, null)
	if (!QDELETED(old_mount) && old_mount.rider == src)
		old_mount.npc_subtile_pending_intent = null
		old_mount.ride = FALSE
		SET_LAZY_ON(old_mount, rider, null)
		old_mount.stop_automated_movement = FALSE
		old_mount.update_icons()
	cancel_exercise()
	unregister_corpse_decay()
	human_mob_list -= src
	human_clients_mob_list -= src
	faction_hud_users -= src
	for (var/organ in organs)
		qdel(organ)
	destroy_carbon_contents()
	return ..()

// A stat coefficient for the Stat panel with exactly two decimals: 3 reads
// "3.00" and 0.8 reads "0.80". The old padding appended a "0" to any value on
// a list of tenths, so whole numbers such as 3 read "30".
/proc/stat_coeff_text(coeff)
	var/cents = round(max(0, coeff) * 100, 1)
	var/frac = cents % 100
	return "[(cents - frac) / 100].[frac < 10 ? "0" : ""][frac]"

/mob/living/human/Stat()
	. = ..()
	if (.)
		// the loc.density short circuits 95% of the time and bypasses an expensive typecheck - Kachnov
		if (client.status_tabs && (client.add_stat_tab("Character") || client.statpanel_tab == "Character"))
			if (map && istype(map, /obj/map_metadata/football))
				var/obj/map_metadata/football/FM = map
				client.add_stat("<h3>Football Match</h3>", "")
				var/clr1 = FM.teams[FM.team1][FM.team1_kit]["shirt_color"]
				var/clr2 = FM.teams[FM.team2][FM.team2_kit]["shirt_color"]
				client.add_stat("<font style='color:[clr1]'><b>[FM.team1]:</b></font>", "[FM.teams[FM.team1][2]]")
				client.add_stat("<font style='color:[clr2]'><b>[FM.team2]:</b></font>", "[FM.teams[FM.team2][2]]")
				
				var/time_left = FM.match_duration - processes.ticker.playtime_elapsed
				if (time_left < 0)
					time_left = 0
				var/seconds = round(time_left / 10)
				var/minutes = round(seconds / 60)
				seconds = seconds % 60
				var/seconds_text = "[seconds]"
				if (seconds < 10)
					seconds_text = "0[seconds]"
				client.add_stat("<b>Time Remaining:</b>", "[minutes]:[seconds_text]")
				if (FM.stopped)
					var/stopped_time_left = FM.stopped_until - world.time
					if (stopped_time_left < 0)
						stopped_time_left = 0
					var/stopped_sec = round(stopped_time_left / 10)
					client.add_stat("<b>Restarting in:</b>", "[stopped_sec] seconds")
				else if (processes.ticker.playtime_elapsed < 1200 && !map.admin_ended_all_grace_periods)
					var/grace_time_left = 1200 - processes.ticker.playtime_elapsed
					if (grace_time_left < 0)
						grace_time_left = 0
					var/grace_sec = round(grace_time_left / 10)
					client.add_stat("<b>Grace Period:</b>", "[grace_sec] seconds")
			client.add_stat("<h3>Character</h3>", "")
			client.add_stat("<b>Attack Intent:</b>", a_intent)
			if (death_weakness_left > 0)
				client.add_stat("<b>Shaken by death:</b>", "half damage to people for [max(1, round(death_weakness_left / 60))] more min")
			client.add_stat("<b>Move Mode:</b>", sprint_mode_name())
			client.add_stat("<b>Wetness:</b>", get_wetness_description())
			if (stats["stamina"] && stats["stamina"][2] > 0)
				client.add_stat("<b>Stamina:</b> ", "[round((getStat("stamina")/stats["stamina"][2]) * 100)]%")
				client.add_stat("<b>Diet energy:</b> ", "+[round(diet_capacity_bonus() * 100)]% capacity")
			client.add_stat("<h3>Factions</h3>", "")
			client.add_stat("<b>Religion:</b>", religion)
			client.add_stat("<b>Civilization:</b>", civilization)
			if (map)
				client.add_stat("<b>Epoch:</b>", map.age)
			if (original_job_title == "Civilization A Citizen")
				client.add_stat("<b>Industrial Research:", "[map.civa_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:", "[map.civa_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:", "[map.civa_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Civilization B Citizen")
				client.add_stat("<b>Industrial Research:", "[map.civb_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:", "[map.civb_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civb_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Civilization C Citizen")
				client.add_stat("<b>Industrial Research:</b>", "[map.civc_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.civc_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civc_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Civilization D Citizen")
				client.add_stat("<b>Industrial Research:</b>", "[map.civd_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.civd_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civd_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Civilization E Citizen")
				client.add_stat("<b>Industrial Research:</b>", "[map.cive_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.cive_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.cive_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Civilization F Citizen")
				client.add_stat("<b>Industrial Research:</b>", "[map.civf_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.civf_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civf_research[3]]/[civmax_research[3]]")

			if (original_job_title == "Redmenian Civilian")
				client.add_stat("<b>Industrial Research:</b>", "[map.civa_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.civa_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civa_research[3]]/[civmax_research[3]]")
			if (original_job_title == "Blugoslavian Civilian")
				client.add_stat("<b>Industrial Research:</b>", "[map.civb_research[1]]/[civmax_research[1]]")
				client.add_stat("<b>Military Research:</b>", "[map.civb_research[2]]/[civmax_research[2]]")
				client.add_stat("<b>Health Research:</b>", "[map.civb_research[3]]/[civmax_research[3]]")
			else if (original_job_title == "Nomad")
				if (civilization != null && civilization != "none")
					client.add_stat("<b>Industrial Research:</b>", "[map.custom_civs[civilization][1]]/[civmax_research[1]]")
					client.add_stat("<b>Military Research:</b>", "[map.custom_civs[civilization][2]]/[civmax_research[2]]")
					client.add_stat("<b>Health Research:</b>", "[map.custom_civs[civilization][3]]/[civmax_research[3]]")
			client.add_stat("<h3>Stats</h3>", "")
			client.add_stat("<b>How to raise them:</b>", "IC tab, Skills Guide")

			for (var/statname in stats)

				var/coeff = stat_coeff_text(getStatCoeff(statname))

				if (statname != "stamina")
					client.add_stat("<b>[capitalize(statname)]:</b> ", "[coeff]x average")
			if (needs_active())
				client.add_stat("<h3>Needs</h3>", "")
				client.add_stat("<b>Focus:</b>", "[need_focus()]% ([focus_words(need_focus())])")
				for (var/need_id in personality_needs())
					var/datum/personality_need/N = personality_need(need_id)
					client.add_stat("<b>[capitalize(N.met_word)]:</b>", "[need_value_word(get_need(need_id))] (weight [need_weight(need_id)])")


// RuCiv13 3c1ee1fa: forced relocation bypasses living.Move's cone refresh.
// Preserve forceMove's result; vehicle transactions refresh after final geometry.
/mob/living/human/forceMove(atom/destination, var/special_event, list/throw_hop_token = null)
	var/atom/cover_origin = loc
	var/turf/origin = get_turf(src)
	. = ..(destination, special_event, throw_hop_token)
	if (. && loc != cover_origin)
		update_directional_cover()
	var/turf/target = get_turf(src)
	if (!. || !target || origin == target)
		return .
	process_static_roofs()
	room_description_step() // room_descriptions.dm
	var/obj/structure/vehicleparts/axis/vehicle = target.vehicle_transforming
	if (!vehicle && origin)
		vehicle = origin.vehicle_transforming
	if (vehicle && !QDELETED(vehicle) && vehicle.transforming_vehicle && (src in vehicle.transporting))
		return .
	update_vision_cone()
	return .

/mob/living/human/ex_act(severity)
	if (offline_sleep_protected())
		return
	if (!blinded)
		if (HUDtech.Find("flash"))
			flick("flash", HUDtech["flash"])

	var/b_loss = null
	var/f_loss = null
	switch (severity)
		if (1.0)
			b_loss += 750
			if (!prob(getarmor(null, "bomb")))
				maim()
				maim()
				return
			else
				var/atom/target = get_edge_target_turf(src, get_dir(src, get_step_away(src, src)))
				throw_at(target, 8, 4)

		if (2.0)
			b_loss += 60
			f_loss += 70

			if (prob(getarmor(null, "bomb")))
				b_loss = b_loss/1.5
				f_loss = f_loss/1.5

			if (!istype(l_ear, /obj/item/clothing/ears/earmuffs) && !istype(r_ear, /obj/item/clothing/ears/earmuffs))
				ear_damage += 30
				ear_deaf += 120
			if (prob(70))
				Paralyse(10)

		if (3.0)
			b_loss += 30
			f_loss += 30
			if (prob(getarmor(null, "bomb")))
				b_loss = b_loss/2
			if (!istype(l_ear, /obj/item/clothing/ears/earmuffs) && !istype(r_ear, /obj/item/clothing/ears/earmuffs))
				ear_damage += 15
				ear_deaf += 60
			if (prob(50))
				Paralyse(10)

	var/update = FALSE

	// factor in armour
	var/protection = blocked_mult(getarmor(null, "bomb"))
	b_loss *= protection
	f_loss *= protection

	// focus most of the blast on one organ
	var/obj/item/organ/external/take_blast = pick(organs)
	update |= take_blast.take_damage(b_loss * 0.9, f_loss * 0.9, used_weapon = "Explosive blast")

	// distribute the remaining 10% on all limbs equally
	b_loss *= 0.1
	f_loss *= 0.1

	var/weapon_message = "Explosive Blast"

	for (var/obj/item/organ/external/temp in organs)
		switch(temp.limb_name)
			if ("head")
				update |= temp.take_damage(b_loss * 0.2, f_loss * 0.2, used_weapon = weapon_message)
			if ("chest")
				update |= temp.take_damage(b_loss * 0.4, f_loss * 0.4, used_weapon = weapon_message)
			if ("l_arm")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("r_arm")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("l_leg")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("r_leg")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("r_foot")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("l_foot")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("r_hand")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
			if ("l_hand")
				update |= temp.take_damage(b_loss * 0.05, f_loss * 0.05, used_weapon = weapon_message)
	if (update)	UpdateDamageIcon()


/mob/living/human/restrained()
	if (handcuffed)
		return TRUE
	return FALSE

/mob/living/human/var/co2overloadtime = null
/mob/living/human/var/temperature_resistance = T0C+75


/mob/living/human/show_inv(mob/user as mob)
	if (user.incapacitated()  || !user.Adjacent(src))
		return
	if (offline_sleep_refuses(user))
		return

	var/obj/item/clothing/under/suit = null
	if (istype(w_uniform, /obj/item/clothing/under))
		suit = w_uniform

	user.set_using_object(src)
	var/dat = "<B><HR><FONT size=3>[name]</FONT></B><BR><HR>"

	for (var/entry in species.hud.gear)
		var/slot = species.hud.gear[entry]
		if (slot in list(slot_l_store, slot_r_store))
			continue
		var/obj/item/thing_in_slot = get_equipped_item(slot)
		dat += "<BR><B>[entry]:</b> <a href='?src=\ref[src];item=[slot]'>[istype(thing_in_slot) ? thing_in_slot : "nothing"]</a>"

	dat += "<BR><HR>"

	if (species.hud.has_hands)
		dat += "<BR><b>Left hand:</b> <A href='?src=\ref[src];item=[slot_l_hand]'>[istype(l_hand) ? l_hand : "nothing"]</A>"
		dat += "<BR><b>Right hand:</b> <A href='?src=\ref[src];item=[slot_r_hand]'>[istype(r_hand) ? r_hand : "nothing"]</A>"

	// Other incidentals.
/*	if (istype(suit) && suit.has_sensor == TRUE)
		dat += "<BR><A href='?src=\ref[src];item=sensors'>Set sensors</A>"*/
	if (handcuffed)
		dat += "<BR><A href='?src=\ref[src];item=[slot_handcuffed]'>Handcuffed</A>"
	if (legcuffed)
		dat += "<BR><A href='?src=\ref[src];item=[slot_legcuffed]'>Legcuffed</A>"

	if (suit && suit.accessories.len)
		dat += "<BR><A href='?src=\ref[src];item=tie'>Remove accessory</A>"
	dat += "<BR><A href='?src=\ref[src];item=splints'>Remove splints</A>"
	dat += "<BR><A href='?src=\ref[src];item=pockets'>Empty pockets</A>"
	dat += "<BR><A href='?src=\ref[user];refresh=1'>Refresh</A>"
	dat += "<BR><A href='?src=\ref[user];mach_close=inventory'>Close</A>"

	show_browse(user, dat, "window=inventory;size=340x540")
	onclose(user, "inventory")
	return

//repurposed proc. Now it combines get_id_name() and get_face_name() to determine a mob's name variable. Made into a separate proc as it'll be useful elsewhere
/// Returns the name others see for this human, or Unknown when their face is hidden.
/mob/living/human/proc/get_visible_name()
	if ((wear_mask && (wear_mask.flags_inv&HIDEFACE)) || (head && (head.flags_inv&HIDEFACE)) || (werewolf && body_build.name != "Default"))	//Wearing a mask which hides our face, use id-name if possible	//Likewise for hats
		return "Unknown"
	if (title && title != "")
		if (religious_title && religious_title != "")
			return "[title] [religious_title] [real_name]"
		else
			return "[title] [real_name]"
	if (religious_title && religious_title != "")
		return "[religious_title] [real_name]"
	return real_name


//Removed the horrible safety parameter. It was only being used by ninja code anyways.
//Now checks siemens_coefficient of the affected area by default
/mob/living/human/electrocute_act(var/shock_damage, var/obj/source, var/base_siemens_coeff = 1.0, var/def_zone = null)
	if (status_flags & GODMODE)	return FALSE	//godmode

	if (!def_zone)
		def_zone = pick("l_hand", "r_hand")

	var/obj/item/organ/external/affected_organ = get_organ(check_zone(def_zone))
	var/siemens_coeff = base_siemens_coeff * get_siemens_coefficient_organ(affected_organ)

	return ..(shock_damage, source, siemens_coeff, def_zone)


/mob/living/human/Topic(href, href_list)

	if (href_list["refresh"])
		if (usr == src && (ismob(using_object)) && (in_range(src, usr)))
			var/mob/M = using_object
			M.show_inv(src)

	if (href_list["mach_close"])
		if (usr == src)
			var/t1 = text("window=[]", href_list["mach_close"])
			unset_using_object()
			show_browse(src, null, t1)

	if (href_list["item"])
		handle_strip(href_list["item"],usr)

	if (href_list["lookitem"])
		if (usr == src)
			var/obj/item/I = locate(href_list["lookitem"])
			if (istype(I, /obj/item) && ((I in view(src)) || (I in GetAllContents())))
				examinate(I)

	if (href_list["lookmob"])
		if (usr == src)
			var/mob/M = locate(href_list["lookmob"])
			if (istype(M, /mob) && (M in view(src)))
				examinate(M)

	..()
	return

///eyecheck()
///Returns a number between -1 to 2
/mob/living/human/eyecheck()
	if (!species.has_organ["eyes"]) //No eyes, can't hurt them.
		return FLASH_PROTECTION_MAJOR

	if (internal_organs_by_name["eyes"]) // Eyes are fucked, not a 'weak point'.
		var/obj/item/organ/I = internal_organs_by_name["eyes"]
		if (I && I.status & ORGAN_CUT_AWAY)
			return FLASH_PROTECTION_MAJOR

	return flash_protection

//Used by various things that knock people out by applying blunt trauma to the head.
//Checks that the species has a "head" (brain containing organ) and that hit_zone refers to it.
/// Returns TRUE when a hit on target_zone reaches the organ named brain_tag, with a chance of missing it when its parent organ is much larger.
/mob/living/human/proc/headcheck(var/target_zone, var/brain_tag = "brain")
	if (!species.has_organ[brain_tag])
		return FALSE

	var/obj/item/organ/affecting = internal_organs_by_name[brain_tag]

	target_zone = check_zone(target_zone)
	if (!affecting || affecting.parent_organ != target_zone)
		return FALSE

	//if the parent organ is significantly larger than the brain organ, then hitting it is not guaranteed
	var/obj/item/organ/parent = get_organ(target_zone)
	if (!parent)
		return FALSE

	if (parent.w_class > affecting.w_class + 1)
		return prob(100 / 2**(parent.w_class - affecting.w_class - 1))

	return TRUE

/mob/living/human/IsAdvancedToolUser(var/silent)
	if (species.has_fine_manipulation)
		return TRUE
	if (!silent)
		to_chat(src, SPAN_WARNING("You don't have the dexterity to use that!"))
	return FALSE

/mob/living/human/abiotic(var/full_body = FALSE)
	if (full_body && ((l_hand && !( l_hand.abstract )) || (r_hand && !( r_hand.abstract )) || (back || wear_mask || head || shoes || w_uniform || wear_suit || l_ear || r_ear || gloves)))
		return TRUE

	if ( (l_hand && !l_hand.abstract) || (r_hand && !r_hand.abstract) )
		return TRUE

	return FALSE


/// Checks that this human's DNA record is still consistent.
/mob/living/human/proc/check_dna()
	dna.check_integrity(src)
	return

/// Returns TRUE when this human has a head with a mouth to eat, drink or vomit with.
/mob/living/human/proc/check_has_mouth()
	// Todo, check stomach organ when implemented.
	var/obj/item/organ/external/head/H = get_organ("head")
	if (istype(H, /obj/item/organ/external/stump))
		return FALSE
	if (!H || !H.can_intake_reagents)
		return FALSE
	return TRUE

// Share of the stomach (reagents not yet absorbed) that one bout of vomiting
// brings back up. Poisons still in the stomach leave with it.
#define VOMIT_STOMACH_PURGE 0.6
// Toxin damage eased by emptying the stomach, more when it held poison.
#define VOMIT_TOX_RELIEF 3
#define VOMIT_TOX_RELIEF_POISONED 8

/// Makes this human vomit, if they have a mouth and are alive.
/mob/living/human/proc/vomit()

	if (!check_has_mouth())
		return
	if (stat == DEAD)
		return
	if (!lastpuke)
		lastpuke = TRUE
		to_chat(src, "<span class='warning'>You feel nauseous...</span>")
		spawn(150)	//15 seconds until second warning
			to_chat(src, "<span class='warning'>You feel like you are about to throw up!</span>")
			spawn(100)	//and you have 10 more for mad dash to the bucket
				throw_up()
				spawn(1200)	//wait 2 minutes before next volley
					lastpuke = FALSE

/// Makes this human vomit blood, if they have a mouth and are alive.
/mob/living/human/proc/vomit_blood()

	if (!check_has_mouth())
		return
	if (stat == DEAD)
		return
	if (!lastpuke)
		lastpuke = TRUE
		to_chat(src, "<span class='warning'>You feel nauseous...</span>")
		spawn(150)	//15 seconds until second warning
			to_chat(src, "<span class='warning'>You feel like you are about to throw up!</span>")
			spawn(100)	//and you have 10 more for mad dash to the bucket
				throw_up(TRUE)
				spawn(1200)	//wait 2 minutes before next volley
					lastpuke = FALSE

// TRUE if the stomach holds a poison that has not been absorbed yet.
/// Returns TRUE when this human's stomach holds a poisonous reagent.
/mob/living/human/proc/stomach_holds_poison()
	if (!ingested)
		return FALSE
	for (var/datum/reagent/R in ingested.reagent_list)
		if (istype(R, /datum/reagent/toxin) && R.volume > 0)
			return TRUE
	return FALSE

// One bout of vomiting, right now. Empties part of the stomach (or all of it
// with purge = 1), so poisons not yet absorbed leave with the food, and eases
// some toxin damage. Returns TRUE if anything happened.
/// Stuns this human and empties their stomach, bloody if requested. Returns FALSE when they cannot vomit.
/mob/living/human/proc/throw_up(var/bloody = FALSE, var/purge = VOMIT_STOMACH_PURGE)
	if (!check_has_mouth() || stat == DEAD)
		return FALSE
	limb_act("vomit")
	Stun(5)
	if (bloody)
		visible_message("<span class='warning'>[src] throws up blood!</span>","<span class='warning'>You throw up blood!</span>")
	else
		visible_message("<span class='warning'>[src] throws up!</span>","<span class='warning'>You throw up!</span>")
	playsound(loc, 'sound/effects/splat.ogg', 50, TRUE)

	var/turf/location = loc
	if (istype(location, /turf))
		if (bloody)
			location.add_vomit_floor_bloody(src, TRUE)
		else
			location.add_vomit_floor(src, TRUE)
		leave_stomach_sample(location) // stomach_samples.dm
	var/poisoned = stomach_holds_poison()
	if (ingested && ingested.total_volume)
		ingested.remove_any(ingested.total_volume * Clamp(purge, 0, 1))
	adjust_hygiene(-25)
	nutrition -= 40
	adjustToxLoss(-(poisoned ? VOMIT_TOX_RELIEF_POISONED : VOMIT_TOX_RELIEF))
	if (bloody)
		adjust_mood(-(8), "vomiting blood")
		vessel.remove_reagent("blood",10)
	else
		adjust_mood(-(3), "vomiting")
	return TRUE

// Force-fed past what the stomach holds: bring the excess (the whole stomach)
// straight back up, with some food and water already absorbed.
/// Makes this human gag and vomit from being fed too much by feeder. Returns FALSE when they cannot vomit.
/mob/living/human/proc/overfed_vomit(var/mob/feeder)
	if (!check_has_mouth() || stat == DEAD)
		return FALSE
	visible_message("<span class='warning'>[src] gags, too full to keep it down!</span>", "<span class='danger'>You are too full! You gag on it...</span>")
	if (!throw_up(FALSE, 1))
		return FALSE
	water = max(water - 30, -max_water)
	if (feeder && feeder != src)
		to_chat(feeder, "<span class='warning'>[src] was too full to keep it down.</span>")
	return TRUE

/// Returns the gender others see, which is neuter when clothing hides it.
/mob/living/human/proc/get_visible_gender()
	if (wear_suit && wear_suit.flags_inv & HIDEJUMPSUIT && ((head && head.flags_inv & HIDEMASK) || wear_mask))
		return NEUTER
	return gender



/mob/living/human/revive(staff = FALSE)
	if (stat == DEAD && !staff && body_unrevivable()) // death_burial.dm: only staff can
		return FALSE
	if (managed_source_death && (!managed_death_revival_allowed() || (!staff && body_unrevivable())))
		return FALSE
	unregister_corpse_decay()
	reset_corpse_decay_age()
	start_to_rot = FALSE

	if (species && !(species.flags & NO_BLOOD))
		vessel.add_reagent("blood",species.blood_volume-vessel.total_volume)
		fixblood()

	// Fix up all organs. Fitted prostheses and artificial organs are kept
	// through the rebuild (region_travel_fitted.dm), repaired.
	var/list/fitted = region_travel_fitted()
	species.create_organs(src)
	if (fitted)
		region_travel_restore_fitted(fitted, TRUE)

	never_set_faction_huds = TRUE
	losebreath = FALSE
	rotting_stage = 0
	shock_stage = 0
	nutrition = max_nutrition
	calories = max(calories, CALORIE_START)
	malnourishment = 0
	water = max_water
	for (var/obj/item/organ/external/E in bad_external_organs)
		E.wounds.Cut()
		E.update_health()
		bad_external_organs -= E
	for (var/obj/item/organ/O in contents) // probably fixes slowdown bug - Kachnov
		O.status = 0
	var/obj/item/organ/external/head/U = locate() in organs
	if (istype(U))
		U.teeth_list.Cut() //Clear out their mouth of teeth
		U.reset_dental_state()
		var/obj/item/stack/teeth/T = new species.teeth_type(U)
		U.max_teeth = T.max_amount //Set max teeth for the head based on teeth spawntype
		T.amount = T.max_amount
		U.teeth_list += T
	ingested.add_reagent("nutriment",50)

	..()

/// Returns TRUE when this human's lungs are ruptured.
/mob/living/human/proc/is_lung_ruptured()
	var/obj/item/organ/lungs/L = internal_organs_by_name["lungs"]
	return L && L.is_bruised()

/// Ruptures this human's lungs, causing sharp chest pain.
/mob/living/human/proc/rupture_lung()
	var/obj/item/organ/lungs/L = internal_organs_by_name["lungs"]

	if (L && !L.is_bruised())
		custom_pain("You feel a stabbing pain in your chest!", 110)
		L.bruise()

/*
/// Debug verb that simulates how wound damage develops into infection and logs the result.
/mob/living/human/verb/simulate()
	set name = "sim"
	set background = TRUE

	var/damage = player_input(usr, "Wound damage", "Wound damage", null, "num", null, FALSE)

	var/germs = FALSE
	var/tdamage = FALSE
	var/ticks = FALSE
	while (germs < 2501 && ticks < 100000 && round(damage/10)*20)
		log_misc("VIRUS TESTING: [ticks] : germs [germs] tdamage [tdamage] prob [round(damage/10)*20]")
		ticks++
		if (prob(round(damage/10)*20))
			germs++
		if (germs == 100)
			to_chat(world, "Reached stage TRUE in [ticks] ticks")
		if (germs > 100)
			if (prob(10))
				damage++
				germs++
		if (germs == 1000)
			to_chat(world, "Reached stage 2 in [ticks] ticks")
		if (germs > 1000)
			damage++
			germs++
		if (germs == 2500)
			to_chat(world, "Reached stage 3 in [ticks] ticks")
	to_chat(world, "Mob took [tdamage] tox damage")
*/
//returns TRUE if made bloody, returns FALSE otherwise

/mob/living/human/add_blood(mob/living/human/M as mob)
	if (!..())
		return FALSE
	//if this blood isn't already in the list, add it
	if (istype(M))
		if (!blood_DNA[M.dna.unique_enzymes])
			blood_DNA[M.dna.unique_enzymes] = M.dna.b_type
	hand_blood_color = blood_color
	update_inv_gloves()	//handles bloody hands overlays and updating
//	verbs += /mob/living/human/proc/bloody_doodle
	return TRUE //we applied blood to the item

/// Returns this human's fingerprint hash, derived from their DNA.
/mob/living/human/proc/get_full_print()
	if (!dna ||!dna.uni_identity)
		return
	return md5(dna.uni_identity)

/mob/living/human/clean_blood(var/clean_feet)
	.=..()
	gunshot_residue = null
	if (clean_feet && !shoes)
		feet_blood_color = null
		feet_blood_DNA = null
		update_inv_shoes(1)
		return TRUE

/// Player verb that counts someone's pulse approximately. You must stand still for several seconds.
/mob/living/human/verb/check_pulse()
	set category = null
	set name = "Check pulse"
	set desc = "Approximately count somebody's pulse. Requires you to stand still at least 6 seconds."
	set src in view(1)
	var/self = FALSE

	if (usr.stat || usr.restrained() || !isliving(usr)) return

	if (usr != src && loft_reach_refused(usr, src))
		return
	if (usr == src)
		self = TRUE
	if (!self)
		usr.visible_message("<span class='notice'>[usr] kneels down, puts \his hand on [src]'s wrist and begins counting their pulse.</span>",\
		"You begin counting [src]'s pulse.")
	else
		usr.visible_message("<span class='notice'>[usr] begins counting their pulse.</span>",\
		"You begin counting your pulse.")

	if (pulse())
		to_chat(usr, SPAN_NOTICE("[self ? "You have a" : "[src] has a"] pulse! Counting..."))
	else
		to_chat(usr, SPAN_DANGER("[src] has no pulse!"))	//it is REALLY UNLIKELY that a dead person would check his own pulse
		return

	to_chat(usr, "You must[self ? "" : " both"] remain still until counting is finished.")
	if (do_after(usr, 60, src) && !QDELETED(src) && (src in view(1, usr)) && !storey_out_of_reach(usr, src))
		to_chat(usr, "<span class='notice'>[self ? "Your" : "[src]'s"] pulse is [get_pulse(GETPULSE_HAND)].</span>")
	else
		to_chat(usr, "<span class='warning'>You failed to check the pulse. Try again.</span>")

/// Changes this human's species to new_species, keeping or setting the given default colour.
/mob/living/human/proc/set_species(var/new_species, var/default_colour)
//	to_chat(world, "set species")
	if (!dna)
		if (!new_species)
			new_species = "Human"
	else
		if (!new_species)
			new_species = dna.species
		else
			dna.species = new_species

	// No more invisible screaming wheelchairs because of set_species() typos.
	if (!all_species[new_species])
		new_species = "Human"

	if (species)

		if (species.name && species.name == new_species)
			return
		if (species.language)
			remove_language(species.language)
		if (species.default_language)
			remove_language(species.default_language)
		// Clear out their species abilities.
		species.remove_inherent_verbs(src)
	//	holder_type = null

	species = all_species[new_species]

	if (species.language)
		add_language(species.language)

	if (species.default_language)
		add_language(species.default_language)

	if (species.base_color && default_colour)
		//Apply colour.
		r_skin = hex2num(copytext(species.base_color,2,4))
		g_skin = hex2num(copytext(species.base_color,4,6))
		b_skin = hex2num(copytext(species.base_color,6,8))
	else
		r_skin = FALSE
		g_skin = FALSE
		b_skin = FALSE

	/*if (species.holder_type)
		holder_type = species.holder_type*/

	icon_state = lowertext(species.name)

	species.create_organs(src)
	sync_organ_dna()
	species.handle_post_spawn(src)

	maxHealth = species.total_health

	spawn(0)
		// The body can be deleted before this runs (made and removed in one tick).
		if (QDELETED(src))
			return
		regenerate_icons()
		if (vessel.total_volume < species.blood_volume)
			vessel.maximum_volume = species.blood_volume
			vessel.add_reagent("blood", species.blood_volume - vessel.total_volume)
		else if (vessel.total_volume > species.blood_volume)
			vessel.remove_reagent("blood", vessel.total_volume - species.blood_volume)
			vessel.maximum_volume = species.blood_volume
		fixblood()


	// Species can change the gear layout. Discard only these collections;
	// the deferred regeneration (or next login) rebuilds them once. Keep the
	// same body's renderer and auxiliary owners, including while disconnected.
	destroy_HUD()

	if (species)
		return TRUE
	else
		return FALSE
/*
/// Verb that uses blood on your hands to write a short message on the floor or a wall.
/mob/living/human/proc/bloody_doodle()
	set category = "IC"
	set name = "Write in blood"
	set desc = "Use blood on your hands to write a short message on the floor or a wall, murder mystery style."

	if (stat)
		return

	if (usr != src)
		return FALSE //something is terribly wrong

	if (!bloody_hands)
		verbs -= /mob/living/human/proc/bloody_doodle

	if (gloves)
		to_chat(src, "<span class='warning'>Your [gloves] are getting in the way.</span>")
		return

	var/turf/T = loc
	if (!istype(T)) //to prevent doodling out of mechs and lockers
		to_chat(src, "<span class='warning'>You cannot reach the floor.</span>")
		return

	var/direction = player_input(src, "Which way?", "Tile selection", null, "anything", list("Here","North","South","East","West"), FALSE)
	if (direction != "Here")
		T = get_step(T,text2dir(direction))
	if (!istype(T))
		to_chat(src, "<span class='warning'>You cannot doodle there.</span>")
		return

	var/num_doodles = FALSE
	for (var/obj/effect/decal/cleanable/blood/writing/W in T)
		num_doodles++
	if (num_doodles > 4)
		to_chat(src, "<span class='warning'>There is no space to write on!</span>")
		return

	var/max_length = bloody_hands * 30 //tweeter style

	var/message = sanitize(player_input(usr, "Write a message. It cannot be longer than [max_length] characters.", "Blood writing", "", "text", null, FALSE))

	if (message)
		var/used_blood_amount = round(length(message) / 30, TRUE)
		bloody_hands = max(0, bloody_hands - used_blood_amount) //use up some blood

		if (length(message) > max_length)
			message += "-"
			to_chat(src, "<span class='warning'>You ran out of blood to write with!</span>")

		var/obj/effect/decal/cleanable/blood/writing/W = new(T)
		W.basecolor = (hand_blood_color) ? hand_blood_color : "#A10808"
		W.update_icon()
		W.message = message
		W.add_fingerprint(src)
*/
/mob/living/human/can_inject(var/mob/user, var/error_msg, var/target_zone)
	. = TRUE

	if (!target_zone)
		if (!user)
			target_zone = pick("chest","chest","chest","l_leg","r_leg","l_arm","r_arm", "head")
		else
			target_zone = user.targeted_organ

	var/obj/item/organ/external/affecting = get_organ(target_zone)
	var/fail_msg
	if (!affecting)
		. = FALSE
		fail_msg = "They are missing that limb."
	else
		switch(target_zone)
			if ("head")
				if (head && head.item_flags & THICKMATERIAL)
					. = FALSE
			else
				if (wear_suit && wear_suit.item_flags & THICKMATERIAL)
					. = FALSE
	if (!. && error_msg && user)
		if (!fail_msg)
			fail_msg = "There is no exposed flesh or thin material [target_zone == "head" ? "on their head" : "on their body"] to inject into."
		to_chat(user, "<span class='alert'>[fail_msg]</span>")


/// Shows this human a report of their own injuries and condition.
/mob/living/human/proc/exam_self()
	var/organpain = FALSE
	if (istype(src, /mob/living/human))
		var/mob/living/human/H = usr
		if (!stat)
			visible_message("<span class = 'notice'>[src] examines [gender==MALE?"himself":"herself"].</span>")
		if (ishuman(H))
			var/feels_pain = H.painchecks()
			for (var/obj/item/organ/external/org in H.organs)
				var/status = ""

				if (feels_pain)//Can we feel pain? If we can then it tells us how much pain our limbs are in.
					organpain = org.get_damage()
					if (organpain > 0)
						status = " <small>pain</small>"
					if (organpain > 5)
						status = " pain"
					if (organpain > 20)
						status = " PAIN!"
					if (organpain > 40)
						status = "<large><b> PAIN!</b></large>"

				if (org.is_stump())//it missing
					status = " MISSING!"


				//This is all spaghetti.
				if (organpain && (org.status & ORGAN_BLEEDING))//Is the limb bleeding and hurt?
					status += " || <b>BLEEDING!</b>"

				if ((!organpain) && (org.status & ORGAN_BLEEDING))//Or just bleeding.
					status = "<b> BLEEDING!</b>"

				if ((!organpain) && (org.status & ORGAN_BROKEN) && (org.status & ORGAN_BLEEDING))//Or is it bleeding and broken but you're not hurt.
					status = "<b>BLEEDING! || BROKEN!</b>"


				if (organpain && (org.status & ORGAN_BROKEN))//Is the limb broken and hurt?
					status += " || <b>BROKEN!</b>"

				if ((!organpain) && (org.status & ORGAN_BROKEN))//Or just broken.
					status = "<b> IT'S BROKEN!</b>"


				if (organpain && (org.dislocated == 2))//Hurt and dislocated?
					status += " || <b>DISLOCATED!</b>"

				if ((!organpain) && (org.dislocated == 2))//Or just dislocated.
					status = "<b> DISLOCATED!</b>"


				if (org.status & ORGAN_DEAD)//it dead
					status = "</b> NECROTIC!</b>"

				if (!org.is_usable())//it useless
					status = "</b> USELESS!</b>"

				if (feels_pain && org.can_feel_pain())
					var/ache_location = org.internal_ache_location()
					if (ache_location)
						status = status ? "[status] || deep ache [ache_location]" : " deep ache [ache_location] (possible internal injury)"

				var/dirt = H.part_dirt_status(org)
				if (dirt)
					status = status ? "[status] || [dirt]" : " [dirt]"
				if (status == "")
					status = " OK"

				var/prefix = (status == " OK") ? "<span class='notice'>" : "<span class='warning'>"
				to_chat(src, "\t[prefix] [capitalize(org.name)]:[status] </span>")
			if (feels_pain && H.getToxLoss() >= 10)
				to_chat(src, SPAN_WARNING("You feel sick all over. Illness, poisoning or starvation can make you feel this way even when you see no injuries. If it persists, ask a medic."))


/mob/living/human/print_flavor_text(var/shrink = TRUE)
	var/list/equipment = list(head,wear_mask,w_uniform,wear_suit,gloves,shoes)

	for (var/obj/item/clothing/C in equipment)
		if (C.body_parts_covered & FACE)
			// Do not show flavor if face is hidden
			return

	return ..()

/mob/living/human/getDNA()
	if (species.flags & NO_SCAN)
		return null
	..()

/mob/living/human/setDNA()
	if (species.flags & NO_SCAN)
		return
	..()

/mob/living/human/has_brain()
	if (internal_organs_by_name["brain"])
		var/obj/item/organ/brain = internal_organs_by_name["brain"]
		if (brain && istype(brain))
			return TRUE
	return FALSE

/mob/living/human/has_eyes()
	if (internal_organs_by_name["eyes"])
		var/obj/item/organ/eyes = internal_organs_by_name["eyes"]
		if (eyes && istype(eyes) && !(eyes.status & ORGAN_CUT_AWAY))
			return TRUE
	return FALSE

/mob/living/human/slip(var/slipped_on, stun_duration=8)
	if ((species.flags & NO_SLIP) || (shoes && (shoes.item_flags & NOSLIP)))
		return FALSE
	return ..(slipped_on,stun_duration)

/// Verb that pops a dislocated joint back into place. Extremely painful.
/mob/living/human/proc/undislocate()
	set category = null
	set name = "Undislocate Joint"
	set desc = "Pop a joint back into place. Extremely painful."
	set src in view(1)

	if (!isliving(usr) || !usr.canClick())
		return

	usr.setClickCooldown(20)

	if (usr.stat > 0)
		to_chat(usr, "You are unconscious and cannot do that!")
		return

	if (usr.restrained())
		to_chat(usr, "You are restrained and cannot do that!")
		return

	if (loft_reach_refused(usr, src))
		return

	var/mob/S = src
	var/mob/U = usr
	var/self = null
	if (S == U)
		self = TRUE // Removing object from yourself.

	var/list/limbs = list()
	for (var/limb in organs_by_name)
		var/obj/item/organ/external/current_limb = organs_by_name[limb]
		if (current_limb && current_limb.dislocated == 2)
			limbs |= limb
	var/choice = player_input(usr, "Which joint do you wish to relocate?", null, null, "anything", limbs, TRUE)

	if (!choice)
		return

	var/obj/item/organ/external/current_limb = organs_by_name[choice]

	if (self)
		to_chat(src, "<span class='warning'>You brace yourself to relocate your [current_limb.joint]...</span>")
	else
		to_chat(U, "<span class='warning'>You begin to relocate [S]'s [current_limb.joint]...</span>")

	if (!do_after(U, 30, src))
		return
	if (!choice || !current_limb || !S || !U)
		return

	if (self)
		to_chat(src, "<span class='danger'>You pop your [current_limb.joint] back in!</span>")
	else
		to_chat(U, "<span class='danger'>You pop [S]'s [current_limb.joint] back in!</span>")
		to_chat(S, "<span class='danger'>[U] pops your [current_limb.joint] back in!</span>")
	current_limb.undislocate()

/mob/living/human/drop_from_inventory(var/obj/item/W, var/atom/Target = null)
	if (W in organs)
		return
	return ..()

/mob/living/human/reset_view(atom/A, update_hud = TRUE)
	..()
	if (update_hud)
		handle_regular_hud_updates()

//Puts the item into our active hand if possible. returns TRUE on success.
/mob/living/human/put_in_active_hand(var/obj/item/W)
	return (hand ? put_in_l_hand(W) : put_in_r_hand(W))

//Puts the item into our inactive hand if possible. returns TRUE on success.
/mob/living/human/put_in_inactive_hand(var/obj/item/W)
	return (hand ? put_in_r_hand(W) : put_in_l_hand(W))

/mob/living/human/put_in_hands(var/obj/item/W)
	if (!W)
		return FALSE
	if (put_in_active_hand(W))
		update_inv_l_hand()
		update_inv_r_hand()
		return TRUE
	// What a hand held on a wound is given would end the hold, so it falls at one's feet instead.
	else if (!hand_holds_injury(hand ? "r_hand" : "l_hand") && put_in_inactive_hand(W))
		update_inv_l_hand()
		update_inv_r_hand()
		return TRUE
	else
		return ..()

/mob/living/human/put_in_l_hand(var/obj/item/W)
	if (W?.extraction_surface_source && (!W.extraction_surface_source.service || !W.extraction_surface_source.service.movement_allowed(W, src))) return FALSE
	if (W && !prosthetic_hand_can_hold(W, "l_hand")) return FALSE
	if (!..() || l_hand)
		return FALSE
	if (W.loc != src && !W.forceMove(src)) return FALSE
	if (W.loc != src) return FALSE
	l_hand = W
	exercise_hand_equipped()
	W.equipped(src,slot_l_hand)
	W.add_fingerprint(src)
	W.on_changed_slot()
	update_inv_l_hand()
	return TRUE

/mob/living/human/put_in_r_hand(var/obj/item/W)
	if (W?.extraction_surface_source && (!W.extraction_surface_source.service || !W.extraction_surface_source.service.movement_allowed(W, src))) return FALSE
	if (W && !prosthetic_hand_can_hold(W, "r_hand")) return FALSE
	if (!..() || r_hand)
		return FALSE
	if (W.loc != src && !W.forceMove(src)) return FALSE
	if (W.loc != src) return FALSE
	r_hand = W
	exercise_hand_equipped()
	W.equipped(src,slot_r_hand)
	W.add_fingerprint(src)
	W.on_changed_slot()
	update_inv_r_hand()
	return TRUE

/// Player verb that toggles pulling your punches so you try not to hurt people.
/mob/living/human/verb/pull_punches()
	set name = "Pull Punches"
	set desc = "Try not to hurt them."
	set category = "IC"

	if (stat) return
	pulling_punches = !pulling_punches
	to_chat(src, "<span class='notice'>You are now [pulling_punches ? "pulling your punches" : "not pulling your punches"].</span>")
	return

//generates realistic-ish pulse output based on preset levels
/// Returns the pulse text for this human. method FALSE is by hand, TRUE is by machine and more accurate.
/mob/living/human/proc/get_pulse(var/method)	//method FALSE is for hands, TRUE is for machines, more accurate
	var/temp = FALSE
	switch(pulse())
		if (PULSE_NONE)
			return "0"
		if (PULSE_SLOW)
			temp = rand(40, 60)
		if (PULSE_NORM)
			temp = rand(60, 90)
		if (PULSE_FAST)
			temp = rand(90, 120)
		if (PULSE_2FAST)
			temp = rand(120, 160)
		if (PULSE_THREADY)
			return method ? ">250" : "extremely weak and fast, patient's artery feels like a thread"
	return "[method ? temp : temp + rand(-10, 10)]"
//			output for machines^	^^^^^^^output for people^^^^^^^^^

/// Returns this human's pulse level, or none when they have no heart.
/mob/living/human/proc/pulse()
	var/obj/item/organ/heart/H = internal_organs_by_name["heart"]
	if (!H)
		return PULSE_NONE
	else
		return H.pulse

/// Adds amount of adrenaline to this human if conscious.
/mob/living/human/proc/make_adrenaline(amount)
	if(stat == CONSCIOUS)
		reagents.add_reagent("adrenaline", amount)

/// Returns TRUE when this human is able to look into the distance or is using a stationary gun.
/mob/living/human/proc/using_look() //May not be necessary
	if(using_object && istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		return TRUE
	if(stat == CONSCIOUS)
		if (client && actions.len)
			if (client.pixel_x || client.pixel_y)
				if(looking)
					return TRUE
	return FALSE

/// Shows or hides this human's interface elements, closing open storage, while they are looking into the distance.
/mob/living/human/proc/handle_ui_visibility()
	var/mob/living/human/H = src
	if (H.client)
		if (H.using_look())
			// prevent scopes from bugging out opened storage objs in mob process//Copied from zoom.dm
			for (var/obj/item/weapon/storage/S in H.contents)
				S.close_all()
			for (var/obj/item/clothing/under/U in H.contents)
				for (var/obj/item/clothing/accessory/storage/S in U.accessories)
					S.hold.close_all()
			for (var/obj/O in H.client.screen)
				// Scope mode hides controls, not the renderer that draws the world.
				// Plane masters also route lighting/weather and exempt HUD buttons.
				if (istype(O, /obj/screen/plane_master) || istype(O, /obj/screen/void_backdrop) || istype(O, /obj/screen/root_scene_master) || istype(O, /obj/screen/root_scene_relay) || istype(O, /obj/screen/orbit_sky))
					if (O.scoped_invisible)
						O.invisibility = 0
						O.scoped_invisible = FALSE
					continue
				if (O.invisibility)
					continue
				if (istype(O, /obj/screen/movable/action_button))
					var/obj/screen/movable/action_button/A = O
					if (A.name == "Look into Distance ([src])" || (A.owner && istype(A.owner, /datum/action/toggle_scope)))
						continue
				if (istype(O, /obj/screen/aiming_cross))
					continue
				O.scoped_invisible = TRUE
				O.invisibility = 100
		else
			for (var/obj/O in H.client.screen)
				if (O.scoped_invisible)
					O.invisibility = 0
					O.scoped_invisible = FALSE
		if (CIV13_GEOMETRIC_LOS_CORE)
			H.client.los_dirty = TRUE
			H.client.reconcile_geometric_los()

/// Hides the other scope action buttons so that only the focused button stays visible.
/mob/living/human/proc/focus_distance_action(obj/screen/movable/action_button/focused_button)
	if (!focused_button || !focused_button.screen_loc)
		return
	for (var/obj/screen/movable/action_button/AB in client.screen)
		if (AB != focused_button && !AB.invisibility && istype(AB.owner, /datum/action/toggle_scope))
			AB.scoped_invisible = TRUE
			AB.invisibility = 101
	focused_button.UpdateIcon()

/// Returns TRUE when user is able to look into the distance now.
/mob/living/human/proc/can_look(mob/living/user)//Largely copied from zoom.dm
	var/mob/living/human/H = user
	if (H.using_drone)	return FALSE
	if(user.stat || !ishuman(user))
		to_chat(user, SPAN_WARNING("You are unable to look into the distance right now."))
		return FALSE
	else if (H.wear_mask && istype(H.wear_mask, /obj/item/clothing/mask))
		var/obj/item/clothing/mask/currmask = H.wear_mask
		if (currmask.blocks_scope)
			to_chat(user, "You can't see any farther whilst wearing \the [currmask]!")
			return FALSE
	if (global_hud.darkMask[1] in user.client.screen)
		to_chat(user, "Your visor gets in the way of seeing farther.")
		return FALSE
	else
		var/obj/item/organ/eyes/E = H.internal_organs_by_name["eyes"]
		if (!E || E.is_bruised() || E.is_broken() || H.eye_blind > 0)
			if (!silent) to_chat(user, SPAN_DANGER("Your eyes are injured! You can't see any farther!"))
			return FALSE
	return TRUE

/mob/living/var/dizzycheck = FALSE

/// Returns the active night-vision scope currently held or fitted to the active hand's gun, or null.
/mob/living/human/proc/active_nvs_scope()
	if (!looking || stat != CONSCIOUS)
		return null
	var/obj/item/held = get_active_hand()
	if (istype(held, /obj/item/weapon/attachment/scope))
		var/obj/item/weapon/attachment/scope/S = held
		if (findtext(S.name, "night") || findtext(S.name, "NVS") || findtext(S.icon_state, "nvs"))
			return S
	if (istype(held, /obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = held
		var/obj/item/weapon/attachment/scope/S = G.scope
		if (istype(S) && (findtext(S.name, "night") || findtext(S.name, "NVS") || findtext(S.icon_state, "nvs")))
			return S
	return null

/// Starts or stops looking into the distance, using a held scope or turret control when there is one.
/mob/living/human/proc/look_into_distance(mob/living/user, forced_look, var/bypass_can_look =  FALSE)//Largely copied from zoom.dm but made for zooming without weapons in hand
	var/obj/item/weapon/attachment/scope/adjustable/W = null
	var/obj/item/weapon/gun/G = null
	var/obj/item/turret_controls/C = null
	var/obj/item/weapon/gun/projectile/automatic/stationary/S = null
	if(user.using_object && istype(user.using_object, /obj/item/weapon/gun/projectile/automatic/stationary))
		S = user.using_object
		look_amount = S.zoom_amount
	else if(istype(get_active_hand(), /obj/item/weapon/attachment/scope/adjustable))
		W = get_active_hand()
		look_amount = W.zoom_amt//May cause issues
	else if(istype(get_active_hand(), /obj/item/turret_controls))
		C = get_active_hand()
		look_amount = C.get_zoom_amt()
	else if(istype(get_active_hand(), /obj/item/weapon/gun))
		G = get_active_hand()
		var/best_zoom = 0
		if (istype(G.scope, /obj/item/weapon/attachment/scope))
			var/obj/item/weapon/attachment/scope/GS = G.scope
			best_zoom = max(best_zoom, GS.zoom_amt)
		if (G.attachments && G.attachments.len)
			for (var/obj/item/weapon/attachment/scope/A in G.attachments)
				best_zoom = max(best_zoom, A.zoom_amt)
		if (best_zoom > 0)
			look_amount = best_zoom
	// Up a tree the eye looks out over the canopy (tree_climbing.dm).
	if (climbed_tree)
		look_amount = max(look_amount, istype(climbed_tree, /obj/structure/vehicleparts/movement/sail) ? mast_look_amount(climbed_tree) : 8)
	// On top of a vehicle the eye looks out over walls (vehicle_decks.dm).
	if (vehicle_deck || in_roof_hatch())
		look_amount = max(look_amount, 6)

	if(!user || !user.client)
		return

	var/old_camera_view = user.client.view
	switch(forced_look)
		if(FALSE)
			looking = FALSE
		if (TRUE)
			looking = TRUE
		else
			looking = !looking
	update_equipment_vision()
	handle_vision()

	if(looking)
		if(!can_look(user) && !bypass_can_look)//Look checks copied largely from zoom.dm
			looking = FALSE
			return
		else
			var/_x = 0
			var/_y = 0
			switch(user.dir)
				if(NORTH)
					_y = look_amount
				if(EAST)
					_x = look_amount
				if(SOUTH)
					_y = -look_amount
				if(WEST)
					_x = -look_amount
			if(look_amount > world.view && user && user.client)//So we can still see the player at the edge of the screen if the zoom amount is greater than the world view //Copied from zoom.dm
				var/view_offset = round((look_amount - world.view)/2, TRUE)
				user.client.widen_view(view_offset)
				switch(user.dir)
					if (NORTH)
						_y -= view_offset
					if (EAST)
						_x -= view_offset
					if (SOUTH)
						_y += view_offset
					if (WEST)
						_x += view_offset
				user.client.los_prepare_camera_pan(world.icon_size*_x, world.icon_size*_y, 3, old_camera_view)
				animate(user.client, pixel_x = world.icon_size*_x, pixel_y = world.icon_size*_y, time = 3, easing = SINE_EASING)
				user.client.pixel_x = world.icon_size*_x
				user.client.pixel_y = world.icon_size*_y
			else // Otherwise just slide the camera
				user.client.los_prepare_camera_pan(world.icon_size*_x, world.icon_size*_y, 3, old_camera_view)
				animate(user.client, pixel_x = world.icon_size*_x, pixel_y = world.icon_size*_y, time = 3, easing = SINE_EASING)
				user.client.pixel_x = world.icon_size*_x
				user.client.pixel_y = world.icon_size*_y
			user.visible_message("[user] looks into the distance.", "You look into the distance.")
			handle_ui_visibility()
			if (W && W.azoom && using_look())
				focus_distance_action(W.azoom.button)
			user.dizzycheck = TRUE
	else//Resets
		user.client.los_prepare_camera_pan(0, 0, 2, old_camera_view)
		animate(user.client, pixel_x = 0, pixel_y = 0, time = 2, easing = SINE_EASING)
		user.client.pixel_x = 0
		user.client.pixel_y = 0
		user.client.view = user.client.default_view()
		look_amount = initial(look_amount)
		handle_ui_visibility()
		for (var/datum/action/toggle_scope/A in actions)
			if (A.button)
				if (A.button.scoped_invisible)
					A.button.invisibility = 0
					A.button.scoped_invisible = FALSE
				A.button.UpdateIcon()
		user.dizzycheck = FALSE

	if (!S && !C)
		limb_look_far(W, G)
	if (user.aiming)
		user.aiming.update_aiming()
	// The camera moved: loft figures that came on screen are checked for line of sight (loft_storeys.dm).
	loft_sight_moved(user, get_turf(user))
	// And what storeys hide reaches as far as they look. Looking back, the wider hiding stays until the next step or Life tick, while the view slides home.
	if (looking)
		loft_wall_sight_update()
		loft_under_sight_update()
		storey_dug_water_update()

	if (W && W.A_attached)
		G = W.loc
		if (looking)
			if (G.shake_strength)
				G.shake_strength = round(G.shake_strength*(W.zoom_amt/5)+1) //shake_strength is worse when looking through a scope
		else
			G.shake_strength = initial(G.shake_strength)

/datum/action/toggle_scope
	name = "Look into Distance"
	check_flags = AB_CHECK_ALIVE|AB_CHECK_RESTRAINED|AB_CHECK_STUNNED|AB_CHECK_LYING
	button_icon_state = "sniper_zoom"
	var/obj/item/weapon/attachment/scope/scope = null
	var/boundto = null

/datum/action/toggle_scope/IsAvailable()
	. = ..()
	if (owner)
		var/mob/living/human/H = owner
		if (H.looking)
			return FALSE

/datum/action/toggle_scope/Trigger()
	..()
	if (owner)
		var/mob/living/human/H = owner
		H.look_into_distance(owner)

/datum/action/toggle_scope/Remove()
	if (owner)
		var/mob/living/human/H = owner
		if (H.looking)
			H.look_into_distance(owner, FALSE)
	..()

/mob/living/human/Move()
	var/atom/old_location = loc
	if (map && map.justice_border_live && length(args) && justice_border_stops(src, args[1])) // faction_magic_law.dm
		return FALSE
	. = ..()
	if (loc != old_location)
		reset_corpse_decay_age()
		process_static_roofs() // show or hide roofs on the step, not the next Life()
		update_directional_cover()
		room_description_step() // room_descriptions.dm
		water_line_step() // the water line slides over the step (water_line_slide.dm)
		human_tile_moved(old_location) // a dodge or shove slides like a walked step (subtile_movement.dm)
		if (football && football.owner == src) // the ball goes along, whoever or whatever moves its player
			football.update_movement()
	// A step turns the body; lying down it keeps showing front or back.
	if (posture_drawn_dir && dir != posture_drawn_dir)
		update_posture_transform()
	if (human_subtile_pulse)
		return .
	if (subtile_pull_ownership.owners[src])
		return .
	human_movement_completed()

/mob/living/human/proc/human_movement_completed()
	handle_looks_with_movement()

	if (phosphor_dye_timer > 0)
		var/turf/T = get_turf(src)
		if (is_liquid_water(T) && !T.iscovered())
			phosphor_dye_timer = 0
			set_light(0)
			visible_message("<span class='notice'>The water washes the glowing phosphor dye off of [src]!</span>")

	if (m_intent != "stealth")
		var/range_val = 6
		if (m_intent == "run")
			range_val = 12
		echofiends_hear(get_turf(src), range_val)

/// Cancels scoped weapons and looking into the distance when this human runs.
/mob/living/human/proc/handle_looks_with_movement()

	if (client && actions.len)
		if (client.pixel_x || client.pixel_y) //Cancel currently scoped weapons
			if(src.looking && m_intent=="run")
				shake_camera(src, 2, rand(1,3))

	// started_using() records the manned gun in using_object, so no scan is needed.
	var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
	if (istype(HMG) && HMG.used_by_mob == src && loc != get_turf(HMG))
		HMG.stopped_using(src)
		SET_WEAK_ON(HMG, used_by_mob, null)
// reset all zooms - called from Life(), Weaken(), ghosting and more

/// Resets all zooms and looking, such as scopes and stationary guns, when this human is knocked out, dead or forced to.
/mob/living/human/proc/handle_look_stuff(var/forced = FALSE)

	if (stat == UNCONSCIOUS || stat == DEAD || forced)
		if (client && actions.len)
			if (client.pixel_x || client.pixel_y) //Cancel currently scoped weapons
				if(ishuman(src))
					var/mob/living/human/H = src
					H.look_into_distance(src, FALSE)
					return

	var/obj/item/weapon/gun/projectile/automatic/stationary/HMG = using_object
	if (istype(HMG) && HMG.used_by_mob == src && (loc != get_turf(HMG) || forced))
		HMG.stopped_using(src)
		SET_WEAK_ON(HMG, used_by_mob, null)
		return
