//Updates the mob's health from organs and mob damage variables
/mob/living/human/updatehealth()

	next_calculate_tally = world.time - 1

	if (status_flags & GODMODE)
		health = maxHealth
		set_stat(CONSCIOUS)
		return

	var/total_burn  = FALSE
	var/total_brute = FALSE
	for (var/obj/item/organ/external/O in organs)	//hardcoded to streamline things a bit
		total_brute += O.brute_dam
		total_burn  += O.burn_dam

	var/oxy_l = ((species.flags & NO_BREATHE) ? FALSE : getOxyLoss())
	var/tox_l = ((species.flags & NO_POISON) ? FALSE : getToxLoss())
	var/clone_l = getCloneLoss()

	health = maxHealth - oxy_l - tox_l - clone_l - total_burn - total_brute


	return

/mob/living/human/adjustBrainLoss(var/amount)

	if (status_flags & GODMODE)	return FALSE	//godmode
	if (amount > 0 && offline_sleep_protected())	return FALSE

	if (species && species.has_organ["brain"])
		var/obj/item/organ/brain/sponge = internal_organs_by_name["brain"]
		if (sponge)
			sponge.take_damage(amount)
			brainloss = sponge.damage
		else
			brainloss = 200
	else
		brainloss = FALSE

/mob/living/human/setBrainLoss(var/amount)

	if (status_flags & GODMODE)	return FALSE	//godmode

	if (species && species.has_organ["brain"])
		var/obj/item/organ/brain/sponge = internal_organs_by_name["brain"]
		if (sponge)
			sponge.damage = min(max(amount, FALSE),(maxHealth*2))
			brainloss = sponge.damage
		else
			brainloss = 200
	else
		brainloss = FALSE

/mob/living/human/getBrainLoss()

	if (status_flags & GODMODE)	return FALSE	//godmode

	if (species && species.has_organ["brain"])
		var/obj/item/organ/brain/sponge = internal_organs_by_name["brain"]
		if (sponge)
			brainloss = min(sponge.damage,maxHealth*2)
		else
			brainloss = 200
	else
		brainloss = FALSE
	return brainloss

//Straight pain values, not affected by painkillers etc
/mob/living/human/getHalLoss()
	var/amount = 0
	for(var/obj/item/organ/external/E in organs)
		amount += E.get_pain()
	return amount

/mob/living/human/setHalLoss(var/amount)
	adjustHalLoss(getHalLoss()-amount)

/mob/living/human/adjustHalLoss(var/amount)
	var/heal = (amount < 0)
	amount = abs(amount)
	// Unconscious bodies heal pain every Life tick. With no damage and no pain on
	// any limb, healing changes nothing, so skip copying and walking the limbs.
	if (heal)
		var/hurt = FALSE
		for (var/obj/item/organ/external/E in organs)
			if (E.brute_dam || E.burn_dam || E.pain || E.damage)
				hurt = TRUE
				break
		if (!hurt)
			return
	var/list/pick_organs = organs.Copy()
	while(amount > 0 && pick_organs.len)
		var/obj/item/organ/external/E = pick(pick_organs)
		pick_organs -= E
		if(!istype(E))
			continue

		if(heal)
			amount -= E.remove_pain(amount)
		else
			amount -= E.add_pain(amount)

//These procs fetch a cumulative total damage from all organs
/mob/living/human/getBruteLoss()
	var/amount = FALSE
	for (var/obj/item/organ/external/O in organs)
		amount += O.brute_dam
	return amount

/mob/living/human/getBurnLoss()
	var/amount = FALSE
	for (var/obj/item/organ/external/O in organs)
		amount += O.burn_dam
	return amount


/mob/living/human/adjustBruteLoss(var/amount)
	amount = amount*species.brute_mod
	if (amount > 0)
		take_overall_damage(amount, FALSE)
	else
		heal_overall_damage(-amount, FALSE)

/mob/living/human/adjustBurnLoss(var/amount)
	amount = amount*species.burn_mod
	if (amount > 0)
		take_overall_damage(0, amount)
	else
		heal_overall_damage(0, -amount)

/// Applies amount of brute damage to the organ named organ_name, scaled by the species brute modifier.
/mob/living/human/proc/adjustBruteLossByPart(var/amount, var/organ_name, var/obj/damage_source = null)
	amount = amount*species.brute_mod
	if (organ_name in organs_by_name)
		var/obj/item/organ/external/O = get_organ(organ_name)

		if (amount > 0)
			O.take_damage(amount, 0, sharp=is_sharp(damage_source), edge = damage_source ? damage_source.edge : 0, used_weapon=damage_source)
		else
			O.heal_damage(-amount, 0, internal=0,)

/// Applies amount of burn damage to the organ named organ_name, scaled by the species burn modifier.
/mob/living/human/proc/adjustBurnLossByPart(var/amount, var/organ_name, var/obj/damage_source = null)
	amount = amount*species.burn_mod
	if (organ_name in organs_by_name)
		var/obj/item/organ/external/O = get_organ(organ_name)
		if (O)
			if (amount > 0)
				O.take_damage(0, amount, sharp=is_sharp(damage_source), edge=damage_source ? damage_source.edge : 0, used_weapon=damage_source)
			else
				O.heal_damage(0, -amount, internal=0,)

/mob/living/human/Stun(amount)
	handle_look_stuff(1)
	var/was_stunned = stunned
	..()
	if (stunned > was_stunned)
		jostle_held_items(FALSE)

/mob/living/human/Weaken(amount)
	// failing that, addition 50%/77% chance to get less weakened
	if (prob(5 + ceil(getStatCoeff("strength") * 9)))
		amount /= pick(2,3)
	var/was_weakened = weakened
	..()
	get_up_hint(was_weakened)
	if (weakened > was_weakened)
		jostle_held_items(TRUE)

/mob/living/human/Paralyse(amount)
	var/was_paralysed = paralysis
	..()
	if (paralysis > was_paralysed)
		jostle_held_items(TRUE)

// Defined here solely to take species flags into account without having to recast at mob/living level.
/mob/living/human/getOxyLoss()
	if (species.flags & NO_BREATHE)
		oxyloss = FALSE
	return ..()

/mob/living/human/adjustOxyLoss(var/amount)
	if (species.flags & NO_BREATHE)
		oxyloss = FALSE
	else
		amount = amount*species.oxy_mod
		..(amount)

/mob/living/human/setOxyLoss(var/amount)
	if (species.flags & NO_BREATHE)
		oxyloss = FALSE
	else
		..()

/mob/living/human/getToxLoss()
	if (species.flags & NO_POISON)
		toxloss = FALSE
	return ..()

/mob/living/human/adjustToxLoss(var/amount)
	if (species.flags & NO_POISON)
		toxloss = FALSE
	else
		amount = amount*species.toxins_mod
		..(amount)

/mob/living/human/setToxLoss(var/amount)
	if (species.flags & NO_POISON)
		toxloss = FALSE
	else
		..()

////////////////////////////////////////////

//Returns a list of damaged organs
/// Returns the external organs that have brute damage when brute is set, or burn damage when burn is set.
/mob/living/human/proc/get_damaged_organs(var/brute, var/burn)
	var/list/obj/item/organ/external/parts = list()
	for (var/obj/item/organ/external/O in organs)
		if ((brute && O.brute_dam) || (burn && O.burn_dam))
			parts += O
	return parts

//Returns a list of damageable organs
/// Returns the external organs that can still take damage.
/mob/living/human/proc/get_damageable_organs()
	var/list/obj/item/organ/external/parts = list()
	for (var/obj/item/organ/external/O in organs)
		if (O.is_damageable())
			parts += O
	return parts

//Heals ONE external organ, organ gets randomly selected from damaged ones.
//It automatically updates damage overlays if necessary
//It automatically updates health status
/mob/living/human/heal_organ_damage(var/brute, var/burn)
	var/list/obj/item/organ/external/parts = get_damaged_organs(brute,burn)
	if (!parts.len)	return
	var/obj/item/organ/external/picked = pick(parts)
	if (picked.heal_damage(brute,burn))
		UpdateDamageIcon()
	updatehealth()


/*
In most cases it makes more sense to use apply_damage() instead! And make sure to check armor if applicable.
*/
//Damages ONE external organ, organ gets randomly selected from damagable ones.
//It automatically updates damage overlays if necessary
//It automatically updates health status
/mob/living/human/take_organ_damage(var/brute, var/burn, var/sharp = FALSE, var/edge = FALSE)
	var/list/obj/item/organ/external/parts = get_damageable_organs()
	if (!parts.len)	return
	var/obj/item/organ/external/picked = pick(parts)
	if (picked.take_damage(brute,burn,sharp,edge))
		UpdateDamageIcon()
	updatehealth()
	speech_problem_flag = TRUE
	instadeath_check()

//Heal MANY external organs, in random order
/mob/living/human/heal_overall_damage(var/brute, var/burn)
	var/list/obj/item/organ/external/parts = get_damaged_organs(brute,burn)

	var/update = FALSE
	while (parts.len && (brute>0 || burn>0) )
		var/obj/item/organ/external/picked = pick(parts)

		var/brute_was = picked.brute_dam
		var/burn_was = picked.burn_dam

		update |= picked.heal_damage(brute,burn)

		brute -= (brute_was-picked.brute_dam)
		burn -= (burn_was-picked.burn_dam)

		parts -= picked
	updatehealth()
	speech_problem_flag = TRUE
	if (update)	UpdateDamageIcon()

// damage MANY external organs, in random order
/mob/living/human/take_overall_damage(var/brute, var/burn, var/sharp = FALSE, var/edge = FALSE, var/used_weapon = null)
	if (status_flags & GODMODE)	return	//godmode
	if (offline_sleep_protected())	return
	var/list/obj/item/organ/external/parts = get_damageable_organs()
	var/update = FALSE
	while (parts.len && (brute>0 || burn>0) )
		var/obj/item/organ/external/picked = pick(parts)

		var/brute_was = picked.brute_dam
		var/burn_was = picked.burn_dam

		update |= picked.take_damage(brute,burn,sharp,edge,used_weapon)
		brute	-= (picked.brute_dam - brute_was)
		burn	-= (picked.burn_dam - burn_was)

		parts -= picked
	updatehealth()
	instadeath_check()
	if (update)	UpdateDamageIcon()


////////////////////////////////////////////

/*
This function restores the subjects blood to max.
*/
/// Refills this human's blood to their species' full volume.
/mob/living/human/proc/restore_blood()
	if (species.flags & NO_BLOOD)
		return
	if (vessel.total_volume < species.blood_volume)
		vessel.add_reagent("blood", species.blood_volume - vessel.total_volume)

/*
This function restores all organs.
*/
/mob/living/human/restore_all_organs()
	for (var/obj/item/organ/external/current_organ in organs)
		current_organ.rejuvenate()



/// Returns the external organ for zone, treating eyes and mouth as the head and defaulting to the chest.
/mob/living/human/proc/get_organ(var/zone)
	if (!zone)	zone = "chest"
	var/static/list/face_zones
	if(!face_zones)
		face_zones = list( "eyes", "mouth" )
	if (zone in face_zones)
		zone = "head"
	return organs_by_name[zone]

/mob/living/human/apply_damage(var/damage = FALSE, var/damagetype = BRUTE, var/def_zone = null, var/blocked = FALSE, var/obj/used_weapon = null, var/sharp = FALSE, var/edge = FALSE, var/toxic = FALSE)
	if (damage > 0 && offline_sleep_protected())
		return FALSE
	if (damage > 0)
		pilot_break_cloak()
		note_harm(damage, def_zone, used_weapon, sharp, edge) // death_blow.dm
	if (damage > 0 && (damagetype == BRUTE || damagetype == BURN))
		rise_from_ground(TRUE)
	if (damage > 0 && !client)
		discord_notice_hurt(src, damage, damagetype) // discord_notices.dm: tells an away owner who opted in

	//visible_message("Hit debug. [damage] | [damagetype] | [def_zone] | [blocked] | [sharp] | [used_weapon]")

	//Handle other types of damage
	if (damagetype != BRUTE && damagetype != BURN)
		if (!stat && damagetype == HALLOSS && !(species && (species.flags & NO_PAIN)))
			if ((damage > 25 && prob(20)) || (damage > 50 && prob(60)))
				emote("painscream")

		..(damage, damagetype, def_zone, blocked)
		return TRUE

	//Handle BRUTE and BURN damage
	handle_suit_punctures(damagetype, damage, def_zone)

	if (blocked >= 2)	return FALSE

	var/obj/item/organ/external/organ = null
	if (isorgan(def_zone))
		organ = def_zone
	else
		if (!def_zone)	def_zone = ran_zone(def_zone)
		organ = get_organ(check_zone(def_zone))
	if (!organ)	return FALSE

	if (blocked)
		damage = (damage/(blocked+1))

	if(damage > 15)
		make_adrenaline(round(damage/10))
	var/datum/wound/created_wound
	switch(damagetype)
		if(BRUTE)
			damage = damage*species.brute_mod
			created_wound = organ.take_damage(damage, 0, sharp, edge, used_weapon)
			receive_damage()
		if(BURN)
			damage = damage*species.burn_mod
			created_wound = organ.take_damage(0, damage, sharp, edge, used_weapon)
	if (toxic)
		adjustToxLoss(rand(3,5))
	// Will set our damageoverlay icon to the next level, which will then be set back to the normal level the next mob.Life().
	updatehealth()
	return created_wound

// Find out in how much pain the mob is at the moment.


// proc to find out in how much pain the mob is at the moment
/// Recomputes this human's traumatic shock from their damage and pain.
/mob/living/human/proc/updateshock()

	traumatic_shock = 			\
	1	* getOxyLoss() + 		\
	0.7	* getToxLoss() + 		\
	1.5	* getBurnLoss() + 		\
	1.7	* getBruteLoss() + 		\
	1.7	* getCloneLoss() + 		\
	0.5	* halloss + 			\
	-1	* analgesic

	// broken or ripped off organs will add quite a bit of pain
	for (var/obj/item/organ/external/organ in organs)
		if (organ && (organ.is_broken() || organ.open))
			traumatic_shock += 30

	if (bloodstr)
		for (var/datum/reagent/ethanol/E in ingested.reagent_list)
			traumatic_shock -= E.volume
		for (var/datum/reagent/adrenaline/A in ingested.reagent_list)
			traumatic_shock -= A.volume*2
			shock_stage -= A.volume/2
		for (var/datum/reagent/opium/O in ingested.reagent_list)
			traumatic_shock -= O.volume/2
			shock_stage -= O.volume/4
	traumatic_shock *= leader_order_hold_mult()
	traumatic_shock *= trait_pain_mult()
	if (traumatic_shock < 0)
		traumatic_shock = FALSE

	return traumatic_shock
