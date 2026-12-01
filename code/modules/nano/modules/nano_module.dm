/datum/nano_module
	var/name
	var/datum/host
//	var/datum/computer_file/program/program = null	// Program-Based computer program that runs this nano module. Defaults to null.

/datum/nano_module/New(var/_host, var/program)
	//program = program
	// Machinery-based computers wouldn't work w/o this as nano will assume they're items inside containers.
	host = _host

/datum/nano_module/Topic(href, href_list)
	// Calls forwarded to PROGRAM itself should begin with "PRG_"
	// Calls forwarded to COMPUTER running the program should begin with "PC_"
//	if (program && program.Topic(href, href_list))
	//	return TRUE
	return ..()

/datum/nano_module/nano_host()
	return host ? host : src

/// Returns TRUE when the user can still interact with this module under state.
/datum/nano_module/proc/can_still_topic(var/datum/topic_state/state = default_state)
	return CanUseTopic(usr, state) == STATUS_INTERACTIVE

/// Returns the initial data for an interface. Empty by default.
/datum/proc/initial_data()
	return list()

/// Returns TRUE when the interface layout must be updated. FALSE by default.
/datum/proc/update_layout()
	return FALSE
