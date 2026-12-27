/// Returns TRUE when this animal considers M an enemy or not a friend.
/mob/living/simple_animal/complex_animal/proc/assess_hostility(var/mob/M)
	return (enemies.Find(M) || !assess_friendlyness(M))

// return values: TRUE = M is a neutral mob, FALSE = M is a hostile mob
/// Returns whether M is neutral toward this animal, treating members of its own base type as friendly.
/mob/living/simple_animal/complex_animal/proc/assess_neutrality(var/mob/M)
	if (friendly_to_base_type && M.vars.Find("base_type") && M:base_type == base_type)
		if (!enemies.Find(M))
			return TRUE
		else
			return FALSE
	else
		var/M_faction = null
		if (ishuman(M))
			var/mob/living/human/H = M
			if (map.civilizations)
				M_faction = H.civilization
			else
				M_faction = H.faction_text

		for (var/_type in unfriendly_types)
			if (istype(M, _type))
				if (friendly_factions.Find(M_faction))
					if (enemies.Find(M))
						return FALSE
					return TRUE
				else if (friends.Find(M))
					return TRUE
		// we aren't an unfriendly type, so ignore them
		return TRUE

// return values: TRUE = M is a friendly mob, FALSE = M is a hostile mob
/// Returns whether this animal is friendly toward M.
/mob/living/simple_animal/complex_animal/proc/assess_friendlyness(var/mob/M)
	. = assess_neutrality(M)
	if (. == FALSE)
		return .
	else

		var/M_faction = null
		if (ishuman(M))
			var/mob/living/human/H = M
			if (map.civilizations)
				M_faction = H.civilization
			else
				M_faction = H.faction_text

		if (friendly_factions.Find(M_faction))
			if (!enemies.Find(M))
				return TRUE
		else if (friends.Find(M))
			return TRUE

/// Makes the animal nap when nothing known to it is a threat. Returns FALSE when it is a bad time.
/mob/living/simple_animal/complex_animal/proc/nap()
	for (var/entry in knows_about_mobs.Copy())
		var/mob/M = istype(entry, /datum/weakref) ? entry:resolve() : (ismob(entry) ? entry : null)
		if (!M || QDELETED(M))
			knows_about_mobs -= entry
			continue
		if (!assess_friendlyness(M)) // bad time to nap
			return FALSE
		else // we're going to nap so stop knowing about them
			knows_about_mobs -= entry
	resting = TRUE
	wander = FALSE
	update_icon()

/// Wakes the animal from napping and restores its wandering. Returns FALSE when it was not resting.
/mob/living/simple_animal/complex_animal/proc/stop_napping()
	if (!resting)
		return FALSE
	resting = FALSE
	wander = initial(wander)
	update_icon()

/// Sets the animal's icon to its resting or normal state.
/mob/living/simple_animal/complex_animal/proc/update_icon()
	gait_stop()
	if (resting)
		icon_state = resting_state
	else
		icon_state = initial(icon_state)