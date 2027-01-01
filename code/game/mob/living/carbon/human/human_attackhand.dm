/// Returns the unarmed attack this human uses on target at hit_zone, using the gentler variant when pulling punches.
/mob/living/human/proc/get_unarmed_attack(var/mob/living/human/target, var/hit_zone)
	for (var/datum/unarmed_attack/u_attack in species.unarmed_attacks)
		if (u_attack.is_usable(src, target, hit_zone))
			if (pulling_punches)
				var/datum/unarmed_attack/soft_variant = u_attack.get_sparring_variant()
				if (soft_variant)
					return soft_variant
			return u_attack
	return null

/mob/living/human/attack_hand(mob/living/human/M as mob)
	if (map && istype(map, /obj/map_metadata/football))
		return
	if (offline_sleep_refuses(M))
		return
	if (tree_melee_refused(M, src))
		return
	if (barracks_safe_room_refuses(M, src)) // barracks_safe_rooms.dm
		return
	if (M.a_intent == I_HARM && outbreak_truce(M, src)) // outbreak/survivor.dm
		return
	if (M.a_intent == I_HARM && M != src)
		M.pilot_break_cloak()
	var/mob/living/human/H = M
	if (istype(H))
		var/obj/item/organ/external/temp = H.organs_by_name["r_hand"]
		if (H.hand)
			temp = H.organs_by_name["l_hand"]
		if (!temp || !temp.is_usable())
			to_chat(H, SPAN_RED("You can't use your hand."))
			return
	// The zone doll, the random toggle or the combat stance (combat_stance.dm).
	var/attack_kind = COMBAT_ATTACK_PUNCH
	if (M.a_intent == I_GRAB)
		attack_kind = COMBAT_ATTACK_GRAB
	else if (M.a_intent == I_DISARM)
		attack_kind = COMBAT_ATTACK_SHOVE
	var/tgt = H.resolve_attack_zone(src, null, attack_kind)
	// Should this all be in Touch()?
	if (istype(H))
		if (H != src && check_shields(0, null, H, tgt, H.name))
			H.do_attack_animation(src)
			return FALSE
	// Taking out your own dentures (dentistry.dm).
	if (H == src && M.a_intent == I_HELP && tgt == "mouth" && take_out_dentures())
		return TRUE
	switch(M.a_intent)
		if (I_HELP)
			if (H != src && istype(H) && stat == DEAD && !on_fire)
				try_cpr_revival(H)
				return TRUE
			if (H != src && istype(H) && health < config.health_threshold_crit && health > config.health_threshold_dead && !on_fire)
				if (!H.check_has_mouth())
					to_chat(H, SPAN_WARNING("You don't have a mouth, you cannot perform CPR!"))
					return
				if (!check_has_mouth())
					to_chat(H, SPAN_WARNING("They don't have a mouth, you cannot perform CPR!"))
					return
				if ((H.head && (H.head.body_parts_covered & FACE)) || (H.wear_mask && (H.wear_mask.body_parts_covered & FACE)))
					to_chat(H, SPAN_NOTICE("Remove your mask!"))
					return FALSE
				if ((head && (head.body_parts_covered & FACE)) || (wear_mask && (wear_mask.body_parts_covered & FACE)))
					to_chat(H, SPAN_NOTICE("Remove [src]'s mask!"))
					return FALSE

				if (!cpr_time)
					return FALSE

				cpr_time = FALSE
				spawn(30)
					cpr_time = TRUE

				H.visible_message("<span class='danger'>\The [H] is trying perform CPR on \the [src]!</span>", "<span class ='notice'>You try to perform CPR on \the [src]!</span>", "You hear pumping.")

				if (!do_after(H, 30, src))
					return

				adjustOxyLoss(-(min(getOxyLoss(), 5)))
				updatehealth()
				H.visible_message("<span class='danger'>\The [H] performs CPR on \the [src]!</span>", "<span class ='notice'>You perform CPR on \the [src]! Repeat at least every <big>7</big> seconds.</span>", "You hear a gust of air going down a narrow tube.")
				if (stat != DEAD)
					to_chat(src, SPAN_NOTICE("You feel a breath of fresh air enter your lungs. It feels good."))
				to_chat(H, SPAN_WARNING("Repeat at least every 7 seconds."))
				if(is_asystole())
					if(prob(5/H.getStatCoeff("medical")))
						var/obj/item/organ/external/chest = get_organ("chest")
						if(chest)
							chest.fracture()

					var/obj/item/organ/heart/heart = internal_organs_by_name["heart"]
					if(heart)
						heart.external_pump = list(world.time, 0.4 + 0.1*H.getStatCoeff("medical") + rand(-0.1,0.1))

					if(stat != DEAD && prob(10 + 5 * H.getStatCoeff("medical")))
						resuscitate()

				if(!H.check_has_mouth())
					to_chat(H, SPAN_WARNING("You don't have a mouth, you cannot do mouth-to-mouth resuscitation!"))
					return
				if(!check_has_mouth())
					to_chat(H, SPAN_WARNING("They don't have a mouth, you cannot do mouth-to-mouth resuscitation!"))
					return
				if((H.head && (H.head.body_parts_covered & FACE)) || (H.wear_mask && (H.wear_mask.body_parts_covered & FACE)))
					to_chat(H, SPAN_WARNING("You need to remove your mouth covering for mouth-to-mouth resuscitation!"))
					return 0
				if((head && (head.body_parts_covered & FACE)) || (wear_mask && (wear_mask.body_parts_covered & FACE)))
					to_chat(H, SPAN_WARNING("You need to remove \the [src]'s mouth covering for mouth-to-mouth resuscitation!"))
					return 0
				if (!H.internal_organs_by_name["lungs"])
					to_chat(H, SPAN_WARNING("You need lungs for mouth-to-mouth resuscitation!"))
					return
				var/obj/item/organ/lungs/L = internal_organs_by_name["lungs"]
				if(L)
					to_chat(src, SPAN_NOTICE("You feel a breath of fresh air enter your lungs. It feels good."))
			help_shake_act(M)
			return TRUE

		if (I_GRAB)
			if (M == src)
				// Grabbing yourself presses a free hand on a bleeding wound,
				// or holds it in when aimed at the groin.
				return self_grab(H.targeted_organ == "random" ? null : tgt)
			if (anchored)
				return FALSE
			var/f1 = FALSE
			var/f2 = FALSE
			for (var/obj/structure/vehicleparts/frame/FR1 in get_turf(src))
				f1 = TRUE
			for (var/obj/structure/vehicleparts/frame/FR2 in get_turf(M))
				f2 = TRUE
			if (f1 != f2)
				return FALSE
			for (var/obj/structure/noose/N in storey_contents(get_turf(src), src))
				if (N.hanging == src)
					return
			for (var/obj/item/weapon/grab/G in grabbed_by)
				if (G.assailant == M)
					to_chat(M, SPAN_NOTICE("You already grabbed [src]."))
					return
			// A sprawl or a strike on the reaching arm (combat_reactions.dm).
			if (combat_reaction_try(H, COMBAT_TRIGGER_GRAB_REACH, tgt, null))
				H.do_attack_animation(src)
				return TRUE
			// The grab takes hold of the targeted part (grab_hand_hold.dm).
			var/grab_zone = grab_target_zone(tgt, H.targeted_organ == "random")
			if (!grab_zone)
				to_chat(M, SPAN_WARNING("[src] is missing that limb!"))
				return FALSE
			if (w_uniform)
				w_uniform.add_fingerprint(M)

			var/obj/item/weapon/grab/G = new /obj/item/weapon/grab(M, src)
			if (buckled)
				to_chat(M, SPAN_NOTICE("You cannot grab [src], \he is buckled in!"))
			if (!G || QDELETED(G))	//the grab will delete itself in New if affecting is anchored
				return
			M.put_in_active_hand(G)
			G.synch()
			G.grabbed_zone = grab_zone
			LAssailant = M

			H.do_attack_animation(src)
			playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
			if (G.try_hand_hold())
				M.visible_message("<span class='notice'>[M] takes [src]'s [parse_zone(grab_zone)].</span>", "<span class='notice'>You take [src]'s [parse_zone(grab_zone)].</span>")
				to_chat(src, SPAN_NOTICE("[M] is holding your hand. Drop it to let go."))
				return TRUE
			H.limb_hold("grip")
			var/grab_part = grab_zone_description(grab_zone, src)
			if (grab_part)
				M.visible_message("<span class='warning'>[M] has grabbed [src] by the [grab_part]!</span>", "<span class='notice'>You have grabbed [src] by the [grab_part].</span>")
			else
				M.visible_message("<span class='warning'>[M] has grabbed [src] passively!</span>", "<span class='notice'>You have grabbed [src] passively.</span>")
			return TRUE
		if (I_HARM)
			var/tgtm = tgt
			if (tgtm == "mouth" && wear_mask && istype(wear_mask, /obj/item/weapon/grenade))
				var/obj/item/weapon/grenade/G = wear_mask
				if (!G.active)
					M.visible_message("<span class='danger'>\The [M] <big>pulls the pin</big> from \the [src]'s [G.name]!</span>", "<span class='danger'>You <big>pull the pin</big> from \the [src]'s [G.name]!</span>", "You hear the distinct sound of a pin being pulled.")
					G.activate(M)
					update_inv_wear_mask()
				else
					to_chat(M, SPAN_WARNING("\The [G] is already primed! Run!"))
				return

			if (!istype(H))
				attack_generic(H,rand(1,3),"punched")
				return
			if (src != M)
				// Bong Sau, a slip, a block or a stop-hit (combat_reactions.dm).
				if (combat_reaction_try(H, COMBAT_TRIGGER_INCOMING, tgt, null))
					H.do_attack_animation(src)
					return TRUE
				if(attempt_dodge())//Trying to dodge it before they even have the chance to miss us.
					return 1

			var/rand_damage = rand(1, 5)
			var/block = FALSE
			var/accurate = FALSE
			var/hit_zone = tgt
			var/obj/item/organ/external/affecting = get_organ(hit_zone)
			if (H != src)
				if (justice_magic_check(H, "harm", src)) // faction_magic_law.dm
					return TRUE
				note_struck_by(H, hit_zone, H.attacking_arm())
				justice_magic_struck(H, src)
				justice_crime_signal(H, "harm", src) // faction_witness.dm

			if (!affecting || affecting.is_stump())
				to_chat(M, SPAN_WARNING("They are missing that limb!"))
				return TRUE

			switch(a_intent)
				if (I_HELP)
					// We didn't see this coming, so we get the full blow
					rand_damage = 5
					accurate = TRUE
				if (I_HARM, I_GRAB)
					// We're in a fighting stance, there's a chance we block
					if (canmove && src!=H && prob(physical_contest_chance(20, physical_contest_ratio(src, H, 0.3, 0.7))))
						block = TRUE

			if (M.grabbed_by.len)
				// Someone got a good grip on them, they won't be able to do much damage
				rand_damage = max(1, rand_damage - 2)

			if (grabbed_by.len || buckled || !canmove || src==H)
				accurate = TRUE // certain circumstances make it impossible for us to evade punches
				rand_damage = 5

			// Process evasion and blocking
			var/miss_type = FALSE
			var/attack_message
			if (!accurate)
				/* ~Hubblenaut
					This place is kind of convoluted and will need some explaining.
					ran_zone() will pick out of 11 zones, thus the chance for hitting
					our target where we want to hit them is circa 9.1%.

					Now since we want to statistically hit our target organ a bit more
					often than other organs, we add a base chance of 20% for hitting it.

					This leaves us with the following chances:

					If aiming for chest:
						27.3% chance you hit your target organ
						70.5% chance you hit a random other organ
						2.2% chance you miss

					If aiming for something else:
						23.2% chance you hit your target organ
						56.8% chance you hit a random other organ
						15.0% chance you miss

					Note: We don't use get_zone_with_miss_chance() here since the chances
						were made for projectiles.
					TODO: proc for melee combat miss chances depending on organ?
				*/
				if (prob(80))
					hit_zone = ran_zone(hit_zone)
				if (prob(physical_contest_chance(15, physical_contest_ratio(src, H, 0, 1))) && hit_zone != "chest") // Missed! A nimbler target dodges more.
					if (!lying)
						attack_message = "[H] attempted to strike [src], but missed!"
						adaptStat("dexterity", 1)
					else
						attack_message = "[H] attempted to strike [src], but \he rolled out of the way!"
						adaptStat("dexterity", 1)
						set_dir(pick(cardinal))
					miss_type = TRUE

			if (!miss_type && block)
				attack_message = "[H] went for [src]'s [affecting.name] but was blocked!"
				miss_type = 2
				adaptStat("dexterity", 1)

			// See what attack they use
			var/datum/unarmed_attack/attack = H.get_unarmed_attack(src, hit_zone)
			if (!attack)
				return FALSE

			H.limb_blow_next = attack.limb_blow
			H.do_attack_animation(src)
			if (!attack_message)
				attack.show_attack(H, src, hit_zone, rand_damage)
			else
				H.visible_message("<span class='danger'>[attack_message]</span>")

			playsound(loc, ((miss_type) ? (miss_type == TRUE ? attack.miss_sound : 'sound/weapons/thudswoosh.ogg') : attack.attack_sound), 25, TRUE, -1)
			H.append_attack_log(text("\[[time_stamp()]\] <font color='red'>[miss_type ? (miss_type == TRUE ? "Missed" : "Blocked") : "[pick(attack.attack_verb)]"] [name] ([ckey],[stat])</font>"))
			append_attack_log(text("\[[time_stamp()]\] <font color='orange'>[miss_type ? (miss_type == TRUE ? "Was missed by" : "Has blocked") : "Has Been [pick(attack.attack_verb)]"] by [H.name] ([H.ckey],[H.stat])</font>"))
			msg_admin_attack("[key_name(H)] [miss_type ? (miss_type == TRUE ? "has missed" : "was blocked by") : "has [pick(attack.attack_verb)]"] [key_name(src)]", key_name(H), key_name(src))

			if (miss_type)
				return FALSE

			// Only a landed, full-force strike can knock out teeth (#5324).
			if (!attack.deal_halloss)
				var/hitcheck = rand(0, 9)
				if (istype(affecting, /obj/item/organ/external/head) && prob(hitcheck * (hit_zone == "mouth" ? 5 : TRUE))) //MUCH higher chance to knock out teeth if you aim for mouth
					var/obj/item/organ/external/head/U = affecting
					if (U.knock_out_teeth(get_dir(H, src), round(rand(28, 38) * ((hitcheck*2)/100))))
						M.visible_message("<span class='danger'>Some of [src]'s teeth sail off in an arc!</span>", \
											"<span class='userdanger'>Some of your teeth sail off in an arc!</span>")

			var/real_damage = rand_damage
			real_damage += attack.get_unarmed_damage(H)
			real_damage *= damage_multiplier * death_weakness_scale(H, src)
			rand_damage *= damage_multiplier

			real_damage = max(1, real_damage)

			// Apply stat effects
			real_damage *= H.getStatCoeff("strength")
			real_damage /= getStatCoeff("strength")
			if (istype(attack, /datum/unarmed_attack/punch))
				real_damage *= H.unarmed_damage_mult()
				// A trained martial school adds its striking moves (martial_moves.dm).
				real_damage *= H.martial_punch_mult(hit_zone)
			if (tactic == "charge")
				real_damage *= 1.1
			var/armor = run_armor_check(affecting, hit_kind_for(attack.sharp, attack.edge))
			note_blow_by(H, "blunt", clamp(real_damage / 15, 0.3, 1.8), hit_zone) // before anything floors them (death_blow.dm)
			// Apply additional unarmed effects.
			attack.apply_effects(H, src, armor, rand_damage, hit_zone)

			// Finally, apply damage to target
			apply_damage(real_damage, (attack.deal_halloss ? HALLOSS : BRUTE), affecting, armor, sharp=attack.sharp, edge=attack.edge, toxic=H.lizard)
			body_motion_recoil(H)
			hand_struck(hit_zone, real_damage)
			if (H != src)
				combat_reaction_try(H, COMBAT_TRIGGER_AFTER_HIT, hit_zone, null)
			// A bare-knuckle punch can hurt the puncher's own hand (punch_injury.dm).
			if (H != src && istype(attack, /datum/unarmed_attack/punch) && !attack.deal_halloss)
				H.punch_hurts_hand(src, hit_zone, rand_damage, getarmor(affecting, HIT_BLUNT))
				// A real punch on a living person teaches the unarmed skill (hand_conditioning.dm),
				// more when it lands on a Master of the same school (martial_training.dm).
				if (stat != DEAD)
					H.practice_unarmed(0.5, src)

		if (I_DISARM)
			if (M == src)
				if (M.choked_by)
					M.setClickCooldown(20)
					M.resist_grab()
					return TRUE
				to_chat(M, SPAN_WARNING("I can't manage to shove myself."))
				return FALSE

			// Chest and untargeted Disarm make space; aimed disarms retain their
			// existing weapon/grip handling below. Do not randomize this choice.
			if (tgt == "chest" || tgt == "random")
				return try_deliberate_shove(M)
			M.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Disarmed [name] ([ckey])</font>"))
			append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been disarmed by [M.name] ([M.ckey])</font>"))

			msg_admin_attack("[key_name(M)] disarmed [name] ([ckey])", key_name(M), ckey)
			M.do_attack_animation(src)

			if (w_uniform)
				w_uniform.add_fingerprint(M)
			var/tgtm = tgt
			if (tgtm == "random")
				tgtm = pick(combat_random_zones)
			var/obj/item/organ/external/affecting = get_organ(ran_zone(tgtm))

			var/list/holding = list(get_active_hand() = 40, get_inactive_hand() = 20)

			//See if they have any guns that might go off
			for (var/obj/item/weapon/gun/W in holding)
				if (W && prob(holding[W]))
					var/list/turfs = list()
					for (var/turf/T in view())
						turfs += T
					if (turfs.len)
						var/turf/target = pick(turfs)
						visible_message("<span class='danger'>[src]'s [W] goes off during the struggle!</span>")
						return W.afterattack(target,src)

			// 25% push and 35% disarm between equals; strength drives the push,
			// dexterity the disarm (physical_contest.dm).
			var/push_chance = physical_contest_chance(25, physical_contest_ratio(M, src, 0.7, 0.3))
			var/disarm_chance = physical_contest_chance(35, physical_contest_ratio(M, src, 0.3, 0.7)) * firm_hold_share()
			var/randn = rand(1, 100)
			if (!(species.flags & NO_SLIP) && randn <= push_chance)
				var/armor_check = run_armor_check(affecting, HIT_BLUNT)
				apply_effect(3, WEAKEN, armor_check)
				playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
				if (armor_check < 2)
					M.visible_message("<span class= 'danger'>[M] has pushed [src]!</span>", "<span class = 'danger'>You have pushed [src]!</span>")
				else
					M.visible_message("<span class='warning'>[M] attempted to push [src]!</span>", "<span class = 'danger'>You attempt to push [src]!</span>")
				return

			if (randn <= push_chance + disarm_chance)
				//See about breaking grips or pulls
				if (break_all_grabs(M))
					playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
					return

				//Actually disarm them
				for (var/obj/item/I in holding)
					if (I)
						if (I.grip_tightened)
							I.set_grip(src, FALSE, silent = TRUE)
							M.visible_message(SPAN_WARNING("[M] breaks [src]'s grip on \the [I]!"), SPAN_WARNING("You break [src]'s grip on \the [I]!"))
							playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
							return
						if (I.jostle_drop_chance)
							I.knocked_from_hand(src)
						else
							drop_from_inventory(I)
						M.visible_message("<span class='danger'>[M] has disarmed [src]!</span>", "<span class='danger'>You have disarmed [src]!</span>")
						playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
						return

			playsound(loc, 'sound/weapons/punchmiss.ogg', 25, TRUE, -1)
			M.visible_message("<span class = 'red'><b>[M] attempted to disarm [src]!</b></span>", "<span class = 'red'><b>You attempt to disarm [src]!</b></span>")
	return
/// Tries to restart the heart of this human in cardiac arrest, depending on the breaths given.
/mob/living/human/proc/resuscitate()
	if(!is_asystole())
		return
	var/obj/item/organ/heart/heart = internal_organs_by_name["heart"]
	if(istype(heart) && !(heart.status & ORGAN_DEAD))
		var/active_breaths = 0
		var/obj/item/organ/lungs/L = internal_organs_by_name["lungs"]
		if(L)
			active_breaths = L.active_breathing
		if(active_breaths)
			visible_message("\The [src] jerks and gasps for breath!")
		else
			visible_message("\The [src] twitches a bit as \his heart restarts!")
		shock_stage = min(shock_stage, 100) // 120 is the point at which the heart stops.
		if(getOxyLoss() >= 75)
			setOxyLoss(75)
		heart.pulse = PULSE_NORM
		heart.handle_pulse()
		return TRUE

/// Hook run after this human attacks target with an item. Does nothing by default.
/mob/living/human/proc/afterattack(atom/target as mob|obj|turf|area, mob/living/user as mob|obj, inrange, params)
	return

/mob/living/human/attack_generic(var/mob/user, var/damage, var/attack_message)

	if (!damage || !istype(user))
		return
	if (offline_sleep_protected())
		return

	user.append_attack_log(text("\[[time_stamp()]\] <font color='red'>attacked [name] ([ckey])</font>"))
	append_attack_log(text("\[[time_stamp()]\] <font color='orange'>was attacked by [user.name] ([user.ckey])</font>"))
	visible_message("<span class='danger'>[user] has [attack_message] [src]!</span>")
	user.do_attack_animation(src)

	var/dam_zone = pick(organs_by_name)
	var/obj/item/organ/external/affecting = get_organ(ran_zone(dam_zone))
	var/armor_block = run_armor_check(affecting, "melee")
	apply_damage(damage, BRUTE, affecting, armor_block)
	updatehealth()
	return TRUE

//Used to attack a joint through grabbing
/// Handles user twisting this human's joint at def_zone while holding them by the neck.
/mob/living/human/proc/grab_joint(var/mob/living/user, var/def_zone)
	var/has_grab = FALSE
	for (var/obj/item/weapon/grab/G in list(user.l_hand, user.r_hand))
		if (G.affecting == src && G.state == GRAB_NECK)
			has_grab = TRUE
			break

	if (!has_grab)
		return FALSE
	var/tgt = user.targeted_organ
	if (user.targeted_organ == "random")
		tgt = pick("l_foot","r_foot","l_leg","r_leg","chest","groin","l_arm","r_arm","l_hand","r_hand","eyes","mouth","head")
	if (!def_zone) def_zone = tgt
	if (def_zone == "random")
		def_zone = pick("l_foot","r_foot","l_leg","r_leg","chest","groin","l_arm","r_arm","l_hand","r_hand","eyes","mouth","head")
	var/target_zone = check_zone(def_zone)
	if (!target_zone)
		return FALSE
	var/obj/item/organ/external/organ = get_organ(check_zone(target_zone))
	if (!organ || organ.is_dislocated() || organ.dislocated == -1)
		return FALSE

	user.visible_message("<span class='danger'>[user] begins to dislocate [src]'s [organ.joint]!</span>", "<span class = 'danger'>You begin to dislocate [src]'s [organ.joint]!</span>")
	if (do_after(user, 100, progress = FALSE))
		organ.dislocate(1)
		user.visible_message("<span class='danger'>[src]'s [organ.joint] [pick("gives way","caves in","crumbles","collapses","dislocates")]!</span>", "<span class = 'danger'>You [pick("cave in","crumble","collapse","dislocate")] [src]'s [organ.joint]!</span>")
		return TRUE
	return FALSE

//Breaks all grips and pulls that the mob currently has.
/// Breaks every grab this human holds or is held in, as done by user. Returns TRUE if any was broken.
/mob/living/human/proc/break_all_grabs(mob/living/human/user)
	var/success = FALSE
	if (pulling)
		if (pulling != user)
			visible_message("<span class='danger'>[user] has broken [src]'s grip on [pulling]!</span>")
			success = TRUE
			stop_pulling()
		else
			user.visible_message("<span class = 'danger'>[user] has broken [src]'s grip on them!</span>", "<span class = 'danger'>You have broken [src]'s grip on you!</span>")
			success = TRUE
			stop_pulling()

	if (istype(l_hand, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/lgrab = l_hand
		if (lgrab.affecting)
			user.visible_message("<span class='danger'>[user] has broken [src]'s grip on [lgrab.affecting]!</span>", "<span class = 'danger'>You have broken [src]'s grip on [lgrab.affecting]!</span>")
			success = TRUE
		spawn(1)
			qdel(lgrab)

	if (istype(r_hand, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/rgrab = r_hand
		if (rgrab.affecting)
			user.visible_message("<span class='danger'>[user] has broken [src]'s grip on [rgrab.affecting]!</span>", "<span class = 'danger'>You have broken [src]'s grip on [rgrab.affecting]!</span>")
			success = TRUE
		spawn(1)
			qdel(rgrab)
	return success


/*
	We want to ensure that a mob may only apply pressure to one organ of one mob at any given time. Currently this is done mostly implicitly through
	the behaviour of do_after() and the fact that applying pressure to someone else requires a grab:

	If you are applying pressure to yourself and attempt to grab someone else, you'll change what you are holding in your active hand which will stop do_mob()
	If you are applying pressure to another and attempt to apply pressure to yourself, you'll have to switch to an empty hand which will also stop do_mob()
	Changing targeted zones should also stop do_mob(), preventing you from applying pressure to more than one body part at once.
*/
/// Starts user pressing on a bleeding wound at target_zone to slow the bleeding.
/mob/living/human/proc/apply_pressure(mob/living/user, var/target_zone)
	var/obj/item/organ/external/organ = get_organ(target_zone)
	if(!organ || !(organ.status & ORGAN_BLEEDING))
		return 0

	if(organ.applied_pressure)
		var/message = "<span class='warning'>[ismob(organ.applied_pressure)? "Someone" : "\A [organ.applied_pressure]"] is already applying pressure to [user == src? "your [organ.name]" : "[src]'s [organ.name]"].</span>"
		to_chat(user, "[message]")
		return 0

	if(user == src)
		user.visible_message("\The [user] starts applying pressure to \his [organ.name]!", "You start applying pressure to your [organ.name]!")
	else
		user.visible_message("\The [user] starts applying pressure to [src]'s [organ.name]!", "You start applying pressure to [src]'s [organ.name]!")
	var/pressing_hand = user.hand ? "l_hand" : "r_hand"
	organ.applied_pressure = user
	if (user == src)
		set_self_pressure_hand(pressing_hand, organ)
	spawn(10)
		check_pressure(user, target_zone, pressing_hand)
	return 1

// Pressure lasts while the user keeps a free hand on the wound (their own empty
// hand, or a grab on the patient) and ends once the limb stops bleeding.
/// Checks that user is still pressing on the wound at target_zone with pressing_hand. Returns TRUE while they are.
/mob/living/human/proc/check_pressure(mob/living/user, var/target_zone, pressing_hand)
	var/obj/item/organ/external/organ = get_organ(target_zone)
	if(!organ || organ.applied_pressure != user)
		return FALSE
	if(!(organ.status & ORGAN_BLEEDING))
		organ.applied_pressure = null
		if (user == src && self_pressure_hand_limb(pressing_hand) == null)
			set_self_pressure_hand(pressing_hand, null)
		to_chat(user, SPAN_NOTICE("The bleeding from [user == src ? "your" : "[src]'s"] [organ.name] has stopped."))
		// A hand on a broken limb keeps holding the bone still.
		if (user == src && self_brace_reachable(organ, pressing_hand) && self_hand_free(pressing_hand))
			self_brace(organ, pressing_hand)
		return FALSE
	if (!still_pressing(user, pressing_hand, organ))
		organ.applied_pressure = null
		if (user == src && (pressing_hand == "l_hand" ? self_pressure_l : self_pressure_r) == organ)
			set_self_pressure_hand(pressing_hand, null)
		if (QDELETED(user))
			return FALSE
		if(user == src)
			user.visible_message("\The [user] stops applying pressure to \his [organ.name]!", "You stop applying pressure to your [organ.name]!")
		else
			user.visible_message("\The [user] stops applying pressure to [src]'s [organ.name]!", "You stop applying pressure to [src]'s [organ.name]!")
		return FALSE
	spawn(10)
		check_pressure(user, target_zone, pressing_hand)
	return TRUE
// Deliberate human-to-human separation. Aimed Disarm and martial arts retain
// their existing dispatch. These deadlines are transient, never save data.
/mob/living/human
	var/tmp/next_deliberate_shove = 0
	var/tmp/shove_recovery_until = 0

/// Returns TRUE when this human is in a state where they can be shoved: standing, free and not hanging.
/mob/living/human/proc/shove_body_ready()
	for (var/obj/structure/noose/N in storey_contents(loc, src))
		if (N.hanging == src)
			return FALSE
	return shove_free_movement_ready() && human_subtile_shape() && !stat && !lying && !prone && !anchored && !driver && !transforming && !throwing && !(status_flags & LEAPING) && (!pinned || !pinned.len) && human_subtile_unlinked() && !pulling && !other_mobs && !subtile_pull_ownership.owners[src]

// A body nobody has walked yet (fresh spawn, idle player, NPC) still waits
// for its first input to switch on free movement. It can be shoved too: the
// shove adopts the default profile first, exactly as that first step would.
/// Returns TRUE when this human's position allows free movement for a shove.
/mob/living/human/proc/shove_free_movement_ready()
	return human_subtile_enabled || (human_subtile_default_pending && ((!step_x && !step_y) || human_subtile_offset_owned))

/// Lets user try to deliberately shove this human. Returns TRUE when the shove happened.
/mob/living/human/proc/try_deliberate_shove(mob/living/human/user)
	if (!user || user == src || user.stat || !user.canmove || user.lying || user.prone || user.restrained() || user.buckled || !isturf(user.loc) || !isturf(loc) || z != user.z || !Adjacent(user))
		return FALSE
	if (user.pacifist || user.next_deliberate_shove > world.time)
		return FALSE
	if (shove_recovery_until > world.time)
		to_chat(user, SPAN_WARNING("[src] is already recovering from a shove."))
		return FALSE
	if (user.stats["stamina"][1] < 10)
		to_chat(user, SPAN_WARNING("You need to catch your breath!"))
		return FALSE
	user.next_deliberate_shove = world.time + 20
	user.setClickCooldown(20)
	user.stats["stamina"][1] = max(0, user.stats["stamina"][1] - 10)
	user.do_attack_animation(src)
	// Freeing a grip is the whole action, not a free disarm plus displacement.
	if (break_all_grabs(user))
		playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
		return TRUE
	if (human_subtile_pulse || istype(human_subtile_transaction, /datum/human_subtile_transaction/shove) || !shove_body_ready() || mob_size > user.mob_size)
		to_chat(user, SPAN_WARNING("You cannot shove [src] back from this position."))
		return FALSE
	var/dx = (x - user.x) * 32 + step_x - user.step_x
	var/dy = (y - user.y) * 32 + step_y - user.step_y
	if (!dx && !dy)
		return FALSE
	// A cardinal shove cannot cut a diagonal corner or travel sqrt(2) tiles.
	var/direction = abs(dx) >= abs(dy) ? (dx > 0 ? EAST : WEST) : (dy > 0 ? NORTH : SOUTH)
	var/turf/destination = get_step(src, direction)
	if (!destination || !persistence_movement_allowed(src, destination) || persistence_save_in_progress)
		return FALSE
	// Cancel a sleeping walk at its last exact position, never an in-flight pulse.
	if (human_subtile_transaction)
		human_subtile_transaction.cancelled = TRUE
		human_subtile_transaction.release_visuals()
		human_subtile_transaction.finish()
	if (isDeleted(src) || !user || isDeleted(user) || user.stat || !user.canmove || user.restrained() || !Adjacent(user) || z != user.z || !shove_body_ready() || human_subtile_transaction || human_subtile_pulse)
		return FALSE
	if (!human_subtile_enabled && !set_human_subtile(TRUE))
		return FALSE
	var/datum/human_subtile_transaction/shove/T = new
	T.actor = src
	T.expected = human_subtile_snapshot()
	human_subtile_transaction = T
	var/moved = FALSE
	try
		moved = T.perform(direction)
	catch (var/exception/shove_error)
		T.finish()
		throw shove_error
	T.finish()
	if (isDeleted(src) || !user || isDeleted(user))
		return FALSE
	if (!moved)
		to_chat(user, SPAN_WARNING("There is no room to shove [src] back."))
		return FALSE
	// Brief action stagger only after displacement. No knockdown, wall damage,
	// item drop or movement stun; the target can immediately retreat.
	shove_recovery_until = world.time + 30
	setClickCooldown(4)
	body_motion_knockback(user)
	user.append_attack_log("\[[time_stamp()]\] Shoved [name] ([ckey])")
	append_attack_log("\[[time_stamp()]\] Shoved by [user.name] ([user.ckey])")
	msg_admin_attack("[key_name(user)] shoved [key_name(src)]", key_name(user), key_name(src))
	user.visible_message(SPAN_DANGER("[user] shoves [src] back!"), SPAN_DANGER("You shove [src] back!"))
	playsound(loc, 'sound/weapons/thudswoosh.ogg', 50, TRUE, -1)
	return TRUE