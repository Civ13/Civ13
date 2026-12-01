// Extra blood a fed, watered patient kept warm in bed rebuilds each tick.
#define BED_REST_BLOOD_REGEN 0.1
/obj/item/organ/heart
	name = "heart"
	icon_state = "heart-on"
	organ_tag = "heart"
	parent_organ = "chest"
	dead_icon = "heart-off"
	var/pulse = PULSE_NORM
	var/heartbeat = FALSE
	var/beat_sound = 'sound/effects/singlebeat.ogg'
	var/tmp/next_blood_squirt = 0
	var/efficiency = 1.0
	w_class = ITEM_SIZE_SMALL
	relative_size = 15
	max_damage = 45
	var/open
	var/list/external_pump

/obj/item/organ/heart/process()
	if (owner)
		handle_pulse()
		if (pulse)	handle_heartbeat()
		handle_blood()
	..()

/// Updates the owner's pulse from their condition and organ state.
/obj/item/organ/heart/proc/handle_pulse()
	if (owner.stat == DEAD)
		pulse = PULSE_NONE	//that's it, you're dead (or your metal heart is), nothing can influence your pulse
		return
	if (owner.life_tick % 5 == 0)//update pulse every 5 life ticks (~1 tick/sec, depending on server load)
		pulse = PULSE_NORM

		// Blood is compared as a percentage of a full body's worth (#6229).
		if (owner.get_blood_volume() <= BLOOD_VOLUME_BAD)
			pulse = PULSE_THREADY	//not enough :(

		if (owner.status_flags & FAKEDEATH || owner.chem_effects[CE_NOPULSE])
			pulse = PULSE_NONE		//pretend that we're dead. unlike actual death, can be influenced by meds

		// Only a pulse-adjusting drug moves the pulse, so a stopped heart stays
		// stopped and severe blood loss stays thready without one (#6228, #6229).
		var/chem_pulse = owner.chem_effects[CE_PULSE]
		if (chem_pulse)
			pulse = Clamp(pulse + chem_pulse, PULSE_SLOW, PULSE_2FAST)

/// Plays the heartbeat sound to the owner when the pulse is fast or they are in shock.
/obj/item/organ/heart/proc/handle_heartbeat()
	if (pulse >= PULSE_2FAST || owner.shock_stage >= 10)
		//PULSE_THREADY - maximum value for pulse, currently it 5.
		//High pulse value corresponds to a fast rate of heartbeat.
		//Divided by 2, otherwise it is too slow.
		var/rate = (PULSE_THREADY - pulse)/2

		if (heartbeat >= rate)
			heartbeat = FALSE
			//owner << sound(beat_sound,0,0,0,50)//Heartbeating sounds are really fucking annoying.
		else
			heartbeat++

/// Handles blood circulation, regeneration and loss for the owner each tick.
/obj/item/organ/heart/proc/handle_blood()
	if (!owner)
		return
	if (owner.stat == DEAD && owner.bodytemperature >= 170)	//Dead or cryosleep people do not pump the blood.
		return

	var/blood_volume_raw = owner.vessel.get_reagent_amount("blood")
	var/blood_volume = round((blood_volume_raw/species.blood_volume)*100) // Percentage.

	blood_volume *= efficiency
	// Damaged heart virtually reduces the blood volume, as the blood isn't
	// being pumped properly anymore.
	if (is_broken())
		blood_volume *= 0.7
	else if (is_bruised())
		blood_volume *= 0.8

	//Effects of bloodloss
	switch(blood_volume)
		if (BLOOD_VOLUME_OKAY to BLOOD_VOLUME_SAFE)
			if (prob(1))
				to_chat(owner, SPAN_WARNING("You feel [pick("dizzy","woozy","faint")]."))
			if (owner.getOxyLoss() < 20 && prob(30))
				owner.adjustOxyLoss(1.0)
		if (BLOOD_VOLUME_BAD to BLOOD_VOLUME_OKAY)
			if (prob(15))
				owner.eye_blurry = max(owner.eye_blurry,6)
				if (owner.getOxyLoss() < 50)
					owner.adjustOxyLoss(3.0)
				owner.adjustOxyLoss(6.0)
				owner.Paralyse(rand(1,3))
				to_chat(owner, SPAN_WARNING("You feel extremely [pick("dizzy","woozy","faint")]."))
		if (BLOOD_VOLUME_SURVIVE to BLOOD_VOLUME_BAD)
			if (prob(15))
				to_chat(owner, SPAN_WARNING("You feel extremely [pick("dizzy","woozy","faint")]."))
				owner.adjustOxyLoss(10.0)
				owner.adjustToxLoss(7.0)
		if (-100 to BLOOD_VOLUME_SURVIVE)
			owner.death()

	//Blood regeneration if there is some space
	if (blood_volume_raw < species.blood_volume)
		var/datum/reagent/blood/B = owner.get_blood(owner.vessel)
		B.volume += 0.1 // regenerate blood VERY slowly
		if (owner.nutrition >= 150 && owner.water >= 150)
			B.volume += 0.1 // well fed and watered bodies rebuild blood twice as fast
			// ...and a third faster again kept warm in bed (era medicine phase 3)
			if (owner.resting_in_bed() && owner.bodytemperature >= species.body_temperature - 5)
				B.volume += BED_REST_BLOOD_REGEN
		if (CE_BLOODRESTORE in owner.chem_effects)
			B.volume += owner.chem_effects[CE_BLOODRESTORE]

	if(pulse != PULSE_NONE)
		//Bleeding out
		var/blood_max = 0
		var/list/do_spray = list()
		for(var/obj/item/organ/external/temp in owner.organs)
			var/tourniquet_grade = temp.tourniquet_grade()
			if(tourniquet_grade == TOURNIQUET_FULL)
				continue // nothing bleeds below a tourniquet
			if(tourniquet_grade == TOURNIQUET_MAKESHIFT && temp.applied_pressure)
				continue // a makeshift tourniquet plus a hand on the wound holds it shut
			var/limb_bleed_start = blood_max

			var/open_wound
			if(temp.status & ORGAN_BLEEDING)

				for(var/datum/wound/W in temp.wounds)

					if(!open_wound && (W.damage_type == CUT || W.damage_type == PIERCE) && W.damage && !W.is_treated())
						open_wound = TRUE

					if(W.bleeding())
						if(temp.applied_pressure)
							if(ishuman(temp.applied_pressure))
								var/mob/living/human/H = temp.applied_pressure
								H.bloody_hands(src, 0)
							//somehow you can apply pressure to every wound on the organ at the same time
							//you're basically forced to do nothing at all, so let's make it pretty effective
							var/min_eff_damage = max(0, W.damage - 10) / 6 //still want a little bit to drip out, for effect
							blood_max += max(min_eff_damage, W.damage - 30) / 40
						else
							blood_max += W.damage / 40

			if(tourniquet_grade == TOURNIQUET_MAKESHIFT)
				blood_max = limb_bleed_start + (blood_max - limb_bleed_start) / 2 // a makeshift tourniquet halves it

			if(temp.status & ORGAN_ARTERY_CUT)
				var/bleed_amount = Floor((owner.vessel.total_volume / (temp.applied_pressure ? 500 : 250))*temp.arterial_bleed_severity)
				if(bleed_amount && temp.has_bandaged_wound())
					bleed_amount = max(1, Floor(bleed_amount / 2)) // pressure bandage
				if(bleed_amount && tourniquet_grade == TOURNIQUET_MAKESHIFT)
					bleed_amount = max(1, Floor(bleed_amount / 2))
				if(bleed_amount)
					var/dmod = 1
					if (owner.find_trait("Hemophilia"))
						dmod = 1.25
					if(open_wound)
						blood_max += bleed_amount
						do_spray += "the [temp.artery_name] in \the [owner]'s [temp.name]"
					else
						owner.vessel.remove_reagent("blood", bleed_amount*dmod)

		switch(pulse)
			if(PULSE_SLOW)
				blood_max *= 0.8
			if(PULSE_FAST)
				blood_max *= 1.25
			if(PULSE_2FAST, PULSE_THREADY)
				blood_max *= 1.5

		if(CE_STABLE in owner.chem_effects) // E.G; something like 'Inaprovaline' would affect this.
			blood_max *= 0.8

		if(world.time >= next_blood_squirt && istype(owner.loc, /turf) && do_spray.len)
			owner.visible_message(SPAN_DANGER("Blood squirts from [pick(do_spray)]!"))
			playsound(owner, 'sound/effects/gore/blood_splat.ogg', 100, 0)
			// It becomes very spammy otherwise. Arterial bleeding will still happen outside of this block, just not the squirt effect.
			next_blood_squirt = world.time + 100
			var/turf/sprayloc = get_turf(owner)
			blood_max -= owner.drip(ceil(blood_max/3), sprayloc)
			if(blood_max > 0)
				blood_max -= owner.blood_squirt(blood_max, sprayloc)
				if(blood_max > 0)
					owner.drip(blood_max, get_turf(owner))
		else
			owner.drip(blood_max)

/// Returns TRUE when the heart is usable and pumping, or the owner is faking death.
/obj/item/organ/heart/proc/is_working()
	if(!is_usable())
		return FALSE

	return pulse > PULSE_NONE || (owner.status_flags & FAKEDEATH)

#undef BED_REST_BLOOD_REGEN
