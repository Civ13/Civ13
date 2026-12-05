/// Flashes the strongest pain effect on the mob's screen.
/mob/living/proc/flash_pain()
	if (HUDtech.Find("pain"))
		flick("dark128",HUDtech["pain"])
	return
/// Flashes a weaker pain effect on the mob's screen.
/mob/living/proc/flash_weak_pain()//Why the fuck wasn't that there before?
	if (HUDtech.Find("pain"))
		flick("dark64",HUDtech["pain"])
	return
/// Flashes the weakest pain effect on the mob's screen.
/mob/living/proc/flash_weakest_pain()
	if (HUDtech.Find("pain"))
		flick("dark32",HUDtech["pain"])
	return
/mob/var/list/pain_stored = list()
/mob/var/last_pain_message = ""
/mob/var/next_pain_time = FALSE

// Pain only eases while a living body sleeps: no new pain, no rising shock and
// no slow wounds from heat, cold or a sweaty coat until it wakes up.
/// Returns TRUE when a living human is asleep or in induced SSD, which holds off pain.
/mob/living/human/proc/sleep_pain_hold()
	return stat != DEAD && (sleeping > 0 || inducedSSD)




// message is the custom message to be displayed
// power decides how much painkillers will stop the message
// force means it ignores anti-spam timer
/// Shows the pain message to the mob and applies pain effects scaled by power. Returns 0 when painkillers or state block it.
/mob/living/human/proc/custom_pain(var/message, var/power = 0, var/force = FALSE, var/obj/item/organ/external/affecting, var/nohalloss = FALSE, var/flash_pain = 0)
	if(!message || stat || chem_effects[CE_PAINKILLER] > power)
		return 0

	// Excessive halloss is horrible, just give them enough to make it visible.
	if(!nohalloss && (power || flash_pain))//Flash pain is so that handle_pain actually makes use of this proc to flash pain.
		if(affecting)
			affecting.add_pain(ceil(power/2))
		else
			adjustHalLoss(ceil(power/2))

		var/actual_flash = max(power,flash_pain)

		switch(actual_flash)
			if(1 to 10)
				flash_weakest_pain()
			if(11 to 90)
				flash_weak_pain()
				if(stuttering < 10)
					stuttering += 5
			if(91 to INFINITY)
				flash_pain()
				if(stuttering < 10)
					stuttering += 10

	// Anti message spam checks
	if(force || (message != last_pain_message) || (world.time >= next_pain_time))
		last_pain_message = message
		if(power >= 50)
			to_chat(src, "<b><font size=3>[message]</font></b>")
		else
			to_chat(src, "<b>[message]</b>")
	next_pain_time = world.time + (100-power)

/// Returns the remaining damage to living organs inside this body part.
/obj/item/organ/external/proc/internal_ache_damage()
	. = 0
	for (var/obj/item/organ/I in internal_organs)
		if (I.damage > 0 && !(I.status & ORGAN_DEAD))
			. += I.damage

/// Describes where an internal ache is felt without naming the injured organ.
/obj/item/organ/proc/ache_location(obj/item/organ/external/body_part)
	switch (organ_tag)
		if ("heart")
			return "behind your breastbone"
		if ("lungs")
			return "beneath your ribs"
		if ("liver")
			return "under your right ribs"
		if ("kidneys")
			return "in your sides near your lower back"
		if ("appendix")
			return "in the lower right side of your belly"
		if ("eyes")
			return "behind your eyes"
	if (body_part.limb_name == "chest")
		return "in your chest"
	if (body_part.limb_name == "groin")
		return "in your lower abdomen"
	return "in your [body_part.limb_name == "head" ? "head" : body_part.name]"

/// Returns the location of the strongest living internal ache in this body part.
/obj/item/organ/external/proc/internal_ache_location()
	var/obj/item/organ/strongest
	for (var/obj/item/organ/I in internal_organs)
		if (I.damage > 0 && !(I.status & ORGAN_DEAD) && (!strongest || I.damage > strongest.damage))
			strongest = I
	return strongest?.ache_location(src)

/// Periodic pain check that gives pain messages for damaged organs.
/mob/living/human/proc/handle_pain()
	if(stat)
		return
	if(!can_feel_pain())
		return
	if(world.time < next_pain_time)
		return

	var/maxdam = 0
	var/deep_ache = FALSE
	var/obj/item/organ/external/damaged_organ = null
	for(var/obj/item/organ/external/E in organs)
		if(!E.can_feel_pain())
			continue
		var/surface_damage = E.get_damage()
		// Pain follows remaining living tissue damage, including recovering bruises.
		var/internal_damage = E.internal_ache_damage()
		var/dam = surface_damage + internal_damage
		// make the choice of the organ depend on damage,
		// but also sometimes use one of the less damaged ones
		if(dam > maxdam && (maxdam == 0 || prob(70)))
			damaged_organ = E
			deep_ache = internal_damage > surface_damage
			maxdam = dam
	if(damaged_organ && chem_effects[CE_PAINKILLER] < maxdam)
		if(maxdam > 10 && paralysis)
			paralysis = max(0, paralysis - round(maxdam/10))
		/*
		if(maxdam > 50 && prob(maxdam / 5))
			drop_item()
		*/
		var/burning = damaged_organ.burn_dam > damaged_organ.brute_dam
		var/msg
		if (prob(10))
			if (deep_ache)
				msg = "You feel a deep ache [damaged_organ.internal_ache_location()]."
			else
				switch(maxdam)
					if(1 to 40)
						msg = "Your [damaged_organ.name] [burning ? "burns" : "hurts"]."

					if(41 to 80)
						msg = "<font size=2>Your [damaged_organ.name] [burning ? "burns" : "hurts"] badly!</font>"

					if(81 to INFINITY)
						msg = "<font size=3>OH GOD! Your [damaged_organ.name] is [burning ? "on fire" : "hurting terribly"]!</font>"
		custom_pain(msg, maxdam, prob(10), damaged_organ, TRUE, flash_pain = maxdam)

	// Damage to internal organs hurts a lot.
	for(var/obj/item/organ/I in internal_organs)
		if((I.status & ORGAN_DEAD)) continue
		if(I.damage > 0 && prob(2))
			var/obj/item/organ/external/parent = get_organ(I.parent_organ)
			if(parent)
				// Existing damage can ache, but reporting it must not inflict fresh pain or roll a scream.
				src.custom_pain("You feel a deep ache [I.ache_location(parent)].", min(50, I.damage), affecting = parent, nohalloss = TRUE)

	if(prob(2))
		var/poison_damage = getToxLoss()
		var/sickness = "You feel sick all over, not just where you might have a wound."
		switch(poison_damage)
			if(10 to 25)
				custom_pain("Your body stings slightly. [sickness]", poison_damage)
			if(25 to 45)
				custom_pain("Your whole body hurts badly. [sickness]", poison_damage)
			if(61 to INFINITY)
				custom_pain("Your body aches terribly all over. [sickness]", poison_damage)

/// Checks the mob's state for pain effects, skipping the dead, painless and those on painkillers.
/mob/living/human/proc/painchecks()
	if (stat >= 2)
		return
	if (species.flags & NO_PAIN)
		return
	if (reagents.has_reagent("paracetamol"))
		return
	if (reagents.has_reagent("tramadol"))
		return
	if (reagents.has_reagent("oxycodone"))
		return
	if (reagents.has_reagent("opium"))
		return
	if (analgesic)
		return
	else
		return TRUE

