/// Returns the external organ for the zone, defaulting to the chest, or null when missing.
/mob/living/human/proc/get_bodypart(zone)
	if(!zone)
		zone = "chest"
	for(var/X in organs)
		var/obj/item/organ/external/L = X
		if(L.limb_name == zone)
			return L

/// Returns the list of body zones this mob is missing a limb for.
/mob/living/human/proc/get_missing_limbs()
	var/list/full = list("head", "chest", "groin", "l_arm", "r_arm", "r_leg", "l_leg","l_hand","r_hand", "l_foot", "r_foot")
	for(var/zone in full)
		if(get_bodypart(zone))
			full -= zone
	return full