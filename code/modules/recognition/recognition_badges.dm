// Names on ID badges. A round map with masked_names (Station Crew) hides names
// the way persistent worlds do, but its people wear ID badges
// (access/access.dm), and a badge in the ID slot is read by everyone: it
// names its wearer, face covered or not. A badge that is somebody else's, or
// an agent badge, is therefore a disguise. Take the badge off and only people
// who know your face know you; reading a badge under a bare face is how they
// come to know it.
//
// Everything here answers null or does nothing on a map without masked_names,
// so persistent worlds never read a name off a badge.

/obj/map_metadata
	// TRUE on a round map that hides names until a badge or a known face gives them.
	var/masked_names = FALSE

/// Returns the ID badge this character wears where everyone can read it, or null.
/mob/living/human/proc/badge_in_sight()
	if (!map?.masked_names)
		return null
	var/obj/item/weapon/id_badge/B = wear_id
	return istype(B) && length(B.registered_name) ? B : null

/// Returns the name on the badge this character wears in plain sight, or null.
/mob/living/human/proc/badge_name()
	var/obj/item/weapon/id_badge/B = badge_in_sight()
	return B ? B.registered_name : null

/// Returns the name and job on the badge this character wears in plain sight, such as "Ann Hart (Doctor)", or null.
/mob/living/human/proc/badge_title()
	var/obj/item/weapon/id_badge/B = badge_in_sight()
	if (!B)
		return null
	return length(B.assignment) ? "[B.registered_name] ([B.assignment])" : B.registered_name

/// Returns what this mob calls H when looking right at them: known_name_of, with the job when a badge gives it.
/mob/proc/known_title_of(mob/living/human/H, article = TRUE)
	if (istype(H) && H != src && !sees_real_names())
		. = H.badge_title()
	return . || known_name_of(H, article)

/// Gives this character the name others see at once when the badge they wear changes. Life keeps it up to date otherwise.
/mob/living/human/proc/badge_changed()
	if (map?.masked_names)
		name = badge_name() || appearance_name()

/// Puts the name on H's badge to H's bare face. Does nothing for mobs that remember nobody.
/mob/proc/read_badge(mob/living/human/H)
	return FALSE

/// Puts the name on H's badge to H's bare face, for someone who knows no name for that face yet. Returns TRUE when they learned it.
/mob/living/human/read_badge(mob/living/human/H)
	var/written = H?.badge_name()
	if (!written || H == src || H.face_hidden() || recalled_name_of(H))
		return FALSE
	if (stat != CONSCIOUS || is_blind(src) || !(H in view(src)))
		return FALSE
	return learn_name(H, "n", written, TRUE)

/// Makes people who set out together know each other by name, even behind the masks they already wear. For a crew from outside with no badges.
/proc/recognition_acquaint(list/people)
	if (!map?.masked_names)
		return
	for (var/mob/living/human/A in people)
		for (var/mob/living/human/B in people)
			if (A == B)
				continue
			A.recognition_merge(B.get_identity_token(), list("n" = B.real_name, "nt" = recognition_now(), "s" = recognition_now()))
			var/list/entry = A.acquaintance_entry(B)
			if (entry && B.mask_event)
				entry["m"] = B.mask_event

/// Returns the name someone leaves on an order or a record at a console: the one on the badge they use it with.
/proc/badge_signature(mob/user)
	if (!map?.masked_names)
		return user?.real_name
	for (var/obj/item/weapon/id_badge/B in access_badges_of(user)) // access.dm
		if (length(B.registered_name))
			return B.registered_name
	return "someone without a badge"

/// Returns TRUE when this ghost must hear people under the names others see: a player's ghost on a round map that hides names.
/mob/proc/ghost_names_masked()
	return map?.masked_names && !sees_real_names()
