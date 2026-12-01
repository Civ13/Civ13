/// Returns the datum that hosts this interface. Itself by default.
/datum/proc/nano_host()
	return src

/// Returns the datum that contains this interface. Itself by default.
/datum/proc/nano_container()
	return src

/// Returns the interface status user has for this datum under state.
/datum/proc/CanUseTopic(var/mob/user, var/datum/topic_state/state)
	var/datum/src_object = nano_host()
	return state.can_use_topic(src_object, user)

/// Returns the link parameters this state adds for user. Empty by default.
/datum/topic_state/proc/href_list(var/mob/user)
	return list()

/// Returns the interface status user has for src_object. Closed by default.
/datum/topic_state/proc/can_use_topic(var/src_object, var/mob/user)
	return STATUS_CLOSE

/// Returns the interface status this mob has from its condition: closed, update only, or interactive.
/mob/proc/shared_nano_interaction()
	if (stat || !nano_viewer_present(src)) // a player, or an agent character's body (agent_screens.dm)
		return STATUS_CLOSE						// no updates, close the interface
	else if (incapacitated())
		return STATUS_UPDATE					// update only (orange visibility)
	return STATUS_INTERACTIVE