// Planned shutdown notices (Val, 2026-11-12): "Gaia should announce when it is planning to
// shut down." Every planned stop or restart counts down in chat and on the Status tab, and
// tells Discord (webhook method "shutdown_notice") when it is planned and if it is called off.
//
// kind says what happens at the end of the countdown:
//   "restart"     the world saves and restarts by itself (Save, Restart and Resume, the daily reboot)
//   "shutdown"    the world saves and stays down until it is started again (an admin's Save and Shut Down)
//   "maintenance" the host's Save and stop or Restart from the launcher, bot or host scripts
//   "update"      the host moves the world to an updated build (Save, update and restart)
//   "fresh"       a nonpersistent round saves for recovery and restarts fresh
//   "reboot"      an admin's or agent's plain restart, without a save first
//
// The shared core counts down (core/core/modules/host/host_countdown.dm); this file says what
// Civ13's players and Discord hear and holds the stop for vehicles in danger. Read or call off the
// countdown through host_countdown().
//
// restart_transaction.dm resolves planned_shutdown_countdown with text2path, because its
// standalone fixture (tests/world_save) compiles without this file.

/datum/host_countdown/civ13
	// Whether this countdown holds the stop while a piloted vehicle is in danger; set for each one.
	var/tmp/wait_for_vehicles = FALSE

/datum/host_countdown/civ13/headline(kind)
	return kind == "fresh" ? "The server will save and restart" : ..()

/datum/host_countdown/civ13/detail(kind)
	switch(kind)
		if("update")
			if(!persistence_round_active())
				var/link = world.rejoin_link()
				return link ? "Rejoin in about a minute: [link]" : "Rejoin from the BYOND pager in about a minute."
			return "You will be moved over automatically. Each level is held still for a moment while it saves, and anything done after your level is saved will not carry over."
		if("fresh") return "The next round starts fresh."
	return ..()

/datum/host_countdown/civ13/say(kind, seconds, first = FALSE)
	if(first)
		to_chat(world, "<font color='yellow' size=4><b>Attention - [headline(kind)] in [time_text(seconds)]. [detail(kind)]</b></font>")
	else
		to_chat(world, "<font color='yellow' size=4><b>Attention - Server [noun(kind)] in [time_text(seconds)].</b></font>")

/datum/host_countdown/civ13/say_cancelled(kind)
	to_chat(world, "<font color='yellow' size=4><b>The planned server [noun(kind)] was called off. Play on.</b></font>")

// Discord: "scheduled" (with the warning's length) or "cancelled". Delivery is asynchronous
// and a missing or failing sink never delays the countdown.
/datum/host_countdown/civ13/announce(event, kind, seconds, reason)
	if(event == "scheduled")
		world.log << "Planned [noun(kind)] ([kind]) in [seconds] s[istext(reason) ? ": [reason]" : ""]."
	planned_shutdown_webhook(event, kind, seconds, reason)
	if(event != "scheduled")
		return
	// discord_notices.dm tells owners asleep here who opted in; isolated countdown fixtures leave it out.
	var/notice_hook = text2path("/proc/discord_notice_planned_shutdown")
	if(notice_hook)
		try
			call(notice_hook)(kind, seconds)
		catch
			world.log << "Discord shutdown notices could not be queued."

/datum/host_countdown/civ13/before_stop(kind, my_serial)
	return !wait_for_vehicles || persistence_wait_for_safe_vehicle_state(my_serial)

/proc/planned_shutdown_webhook(event, kind, seconds = 0, reason = null)
	if(!webhook_enabled()) return
	var/list/query = list("event" = event, "kind" = kind, "seconds" = seconds, "round" = istext(game_id) ? game_id : "")
	if(istext(reason) && length(reason)) query["reason"] = copytext(reason, 1, 201)
	webhook_add_region(query)
	try
		webhook_send("shutdown_notice", query)
	catch
		world.log << "Shutdown notice could not be queued."

// Providers report a present hazard that needs an active pilot to respond,
// not vehicle movement alone. Isolated lifecycle fixtures omit the vehicle systems.
/proc/vehicle_scheduled_save_risk()
	var/static/capsize_risk = text2path("/proc/any_crew_at_capsize_risk")
	var/static/flight_risk = text2path("/proc/any_flight_at_disconnect_risk")
	if(flight_risk && call(flight_risk)()) return TRUE
	return capsize_risk && call(capsize_risk)()

// Take at most two more minutes so even a second vehicle entering danger cannot
// keep a routine save or shutdown waiting indefinitely. Call before any freeze.
/proc/persistence_wait_for_safe_vehicle_state(notice_serial = null)
	if(!vehicle_scheduled_save_risk()) return TRUE
	var/deadline = world.time + 1200
	var/datum/host_countdown/notice = isnull(notice_serial) ? null : host_countdown()
	if(notice)
		notice.at = deadline
	to_chat(world, "<font color='yellow'><b>Waiting up to two minutes for actively piloted vehicles to clear immediate danger before saving. Reach safety now.</b></font>")
	while(world.time < deadline)
		sleep(min(50, deadline - world.time))
		if(notice && notice.serial != notice_serial) return FALSE
		if(!vehicle_scheduled_save_risk()) break
	if(notice)
		notice.at = world.time
	return TRUE

// Counts down seconds and returns TRUE when the time is up, FALSE when it was called off or replaced
// by a newer countdown. With nobody online the caller passes 0: Discord still hears of it and the
// stop goes ahead at once.
// warn_players FALSE leaves the chat to the caller (the maintenance request has its own).
/proc/planned_shutdown_countdown(kind, seconds, reason = null, warn_players = TRUE, cancellable = TRUE, defer_for_vehicle_risk = FALSE)
	var/datum/host_countdown/civ13/notice = host_countdown()
	// A countdown this one replaces stops at its serial check, before it could read this.
	notice.wait_for_vehicles = defer_for_vehicle_risk
	return notice.countdown(kind, seconds, reason, warn_players, cancellable)

// Clears the Status tab line once a stop failed or was called off; the world keeps running.
/proc/planned_shutdown_clear()
	host_countdown().clear()

// Seconds left, or null when nothing is planned; the lifecycle status reports it to the host.
/proc/planned_shutdown_remaining()
	return host_countdown().remaining()

/datum/admins/proc/cancel_planned_shutdown()
	set category = "Server"
	set name = "Cancel Planned Restart"
	set desc = "Calls off a restart or shutdown that is still counting down"
	if(!check_rights(R_SERVER)) return
	var/datum/host_countdown/notice = host_countdown()
	if(isnull(notice.at))
		to_chat(usr, "No restart or shutdown is counting down.")
		return
	if(!notice.cancellable)
		to_chat(usr, "This [notice.noun(notice.kind)] is already under way and cannot be called off.")
		return
	if(WWinput(usr, "Call off the planned server [notice.noun(notice.kind)]?", "Cancel Planned Restart", "No", list("Yes", "No")) != "Yes") return
	if(!check_rights(R_SERVER)) return
	var/who = usr.client.holder.fakekey ? "an admin" : usr.key
	var/noun = notice.noun(notice.kind)
	if(notice.cancel(who))
		log_admin("[key_name(usr)] called off the planned server [noun].")
		message_admins("[key_name_admin(usr)] called off the planned server restart or shutdown.")
	else
		to_chat(usr, "The countdown already finished or was called off.")
