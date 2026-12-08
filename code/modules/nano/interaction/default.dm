/var/global/datum/topic_state/default/default_state = new()

/datum/topic_state/default/href_list(var/mob/user)
	return list()

/datum/topic_state/default/can_use_topic(var/src_object, var/mob/user)
	return user.default_can_use_topic(src_object)

/// Returns the interface status this mob has for src_object. Closed by default.
/mob/proc/default_can_use_topic(var/src_object)
	return STATUS_CLOSE // By default no mob can do anything with NanoUI

/mob/observer/ghost/default_can_use_topic(var/src_object)
	if (can_admin_interact())
		return STATUS_INTERACTIVE							// Admins are more equal
	if (!client || get_dist(src_object, src) > max(getviewsize(client.view)) / 2)	// Preventing ghosts from having a million windows open by limiting to objects in range
		return STATUS_CLOSE
	return STATUS_UPDATE									// Ghosts can view updates

//Some atoms such as vehicles might have special rules for how mobs inside them interact with NanoUI.
/// Returns the interface status user has for an object in the contents of this atom.
/atom/proc/contents_nano_distance(var/src_object, var/mob/living/user)
	return user.shared_living_nano_distance(src_object)

/// Returns the interface status this living mob has for src_object, based on distance and visibility.
/mob/living/proc/shared_living_nano_distance(var/atom/movable/src_object)
	if (!(src_object in view(4, src))) 	// If the src object is not in visible, disable updates
		return STATUS_CLOSE

	var/dist = get_dist(src_object, src)
	// On another storey (loft_storeys.dm): seen, never worked from here.
	if (dist <= 2 && storey_out_of_reach(src_object, src))
		dist = 3
	if (dist <= 1)
		return STATUS_INTERACTIVE	// interactive (green visibility)
	else if (dist <= 2)
		return STATUS_UPDATE 		// update only (orange visibility)
	else if (dist <= 4)
		return STATUS_DISABLED 		// no updates, completely disabled (red visibility)
	return STATUS_CLOSE

/mob/living/default_can_use_topic(var/src_object)
	. = shared_nano_interaction(src_object)
	if (. != STATUS_CLOSE)
		if (loc)
			. = min(., loc.contents_nano_distance(src_object, src))
	else
		return STATUS_UPDATE

/mob/living/human/default_can_use_topic(var/src_object)
	. = shared_nano_interaction(src_object)
	if (. != STATUS_CLOSE)
		. = min(., shared_living_nano_distance(src_object))
