// Divine Patron > Offerings of the self (staff): the kill switch and an
// account's offerings (code/game/mob/groups/faith_offering.dm).

// Staff: recent offerings in this land's log and the kill switch (Divine Patron).
/client/proc/offering_admin_menu()
	if (!check_rights(R_ADMIN))
		return
	var/state = offering_enabled() ? "held" : "not held"
	var/list/actions = list("List offerings by account")
	actions += offering_switch == FALSE ? "Allow offerings again" : "Stop all offerings"
	var/action = input(src, "The offering of the self is [state] here (config enabled: [offering_balance("enabled") == TRUE ? "yes" : "no"]).", "Offerings") as null|anything in actions
	if (!action || !check_rights(R_ADMIN))
		return
	switch (action)
		if ("Stop all offerings")
			offering_switch = FALSE
			log_admin("[key_name(src)] stopped all offerings of the self.")
			message_admins("[key_name_admin(src)] stopped all offerings of the self.")
		if ("Allow offerings again")
			offering_switch = null
			log_admin("[key_name(src)] allowed offerings of the self again.")
			message_admins("[key_name_admin(src)] allowed offerings of the self again.")
		if ("List offerings by account")
			var/who = ckey(input(src, "Which account (ckey)?", "Offerings") as text|null)
			if (!who)
				return
			var/list/lines = list()
			for (var/list/record in offering_records(who))
				var/list/body = record["body"]
				if (islist(body))
					lines += "[time2text(body["at"], "YYYY-MM-DD hh:mm")] [body["land"]]: [body["character"]] to [body["faith"]] ([body["subjects"]] subjects, [body["scholarship"]] scholarship)"
			to_chat(src, "<b>Offerings of [who]:</b><br>[lines.len ? jointext(lines, "<br>") : "none"]")
