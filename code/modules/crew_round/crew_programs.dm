// ============================================================
// Crew computer programs (round maps with crews, such as a station)
// ------------------------------------------------------------
// While a crew roster runs, every modular computer (desktop, laptop, terminal,
// smartphone) also offers two programs:
// - Crew Manifest: each department, its head and its members with their posts.
// - Messenger: short messages from one crew member to another. Messages are
//   kept by the roster and shown to whoever is using the computer, so any
//   crew computer reads your own inbox; the person written to hears a beep.
// Hooks: installed_programs(), ui_data(), ui_actions(), ui_action_fields()
// and computer_action() (computer_ui.dm) call the crew_program_* procs.
// ============================================================

#define CREW_MESSAGE_MAX_CHARS 300
#define CREW_MESSAGES_KEPT 200
#define CREW_INBOX_SHOWN 20

/datum/computer_program/crew_manifest
	id = "manifest"
	name = "Crew Manifest"
	desc = "Every department, its head and its crew with their posts."

/datum/computer_program/messenger
	id = "messenger"
	name = "Messenger"
	desc = "Send short messages to anyone in the crew."

/datum/crew_roster
	// Messenger messages, oldest first: list("from", "to", "text", "time").
	var/list/messages = list()

/// Returns the program ids a running crew roster adds to every computer.
/proc/crew_computer_programs()
	return crew_roster() ? list("manifest", "messenger") : list()

/// Returns the window actions of the crew programs.
/proc/crew_program_actions()
	return list("messenger_send")

/// Returns the form fields of a crew program action, or null.
/proc/crew_program_action_fields(action)
	return action == "messenger_send" ? list("to", "body", "draft_id") : null

/// Adds the active crew program's data to a computer window's data list.
/proc/crew_program_ui_data(list/data, active, mob/user)
	if (active == "manifest")
		data["manifest"] = crew_manifest_data()
	else if (active == "messenger")
		data["messenger"] = crew_messenger_data(user)

/// Returns the manifest for the window: one entry per department with its head and members.
/proc/crew_manifest_data()
	. = list()
	var/datum/crew_roster/R = crew_roster()
	if (!R)
		return
	for (var/id in R.departments)
		var/datum/department/D = R.departments[id]
		var/head = null
		var/list/crew = list()
		for (var/datum/crew_member/M in R.members)
			if (M.department != D)
				continue
			var/name = M.mind?.name || "Unknown"
			if (M.head)
				head = name
			crew += list(list("name" = name, "post" = M.head ? D.head_title : (M.post || "Waiting for a post"), "head" = M.head ? 1 : 0, "present" = crew_member_present(M) ? 1 : 0))
		. += list(list("id" = D.id, "name" = D.name, "colour" = D.colour, "head_title" = D.head_title, "head" = head, "crew" = crew))

/// Returns the messenger for user: who they are, who they can write to and their latest messages.
/proc/crew_messenger_data(mob/user)
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/me = R?.member(user?.mind)
	var/list/contacts = list()
	var/list/inbox = list()
	if (R && me)
		var/myref = "\ref[me.mind]"
		for (var/datum/crew_member/M in R.members)
			if (M != me && M.mind)
				contacts += list(list("name" = M.mind.name, "post" = M.post || M.department.name))
		// Kept by mind, not name, so two crew members sharing a name never read each other's messages.
		for (var/i = R.messages.len, i >= 1 && inbox.len < CREW_INBOX_SHOWN, i--)
			var/list/msg = R.messages[i]
			if (msg["to_mind"] == myref || msg["from_mind"] == myref)
				inbox += list(list("from" = msg["from"], "to" = msg["to"], "text" = msg["text"], "time" = msg["time"], "mine" = msg["from_mind"] == myref ? 1 : 0))
	return list("me" = me ? me.mind.name : null, "contacts" = contacts, "messages" = inbox, "max_chars" = CREW_MESSAGE_MAX_CHARS)

/// Runs a crew program action for H. Returns the computer's status line.
/proc/crew_program_action(action, list/params, mob/living/human/H, obj/structure/modular_computer/computer = null)
	if (action != "messenger_send")
		return "Choose something on the screen."
	if (computer_muted(H)) // lan_programs.dm
		return "You cannot send messages (muted)."
	return crew_message_send(H?.mind, params ? params["to"] : null, params ? params["body"] : null, computer)

/// Sends text from the crew member with mind sender to the crew member named recipient, from computer. Returns the status line.
/proc/crew_message_send(datum/mind/sender, recipient, text, obj/structure/modular_computer/computer = null)
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/me = R?.member(sender)
	if (!me)
		return "Only crew members can send messages."
	text = trim(sanitize(copytext("[text]", 1, CREW_MESSAGE_MAX_CHARS + 1)))
	if (!length(text))
		return "Write a message first."
	// A traitor's uplink code opens their uplink here instead (uplink.dm).
	if (traitor_uplink_try_unlock(sender, text, computer))
		return "Message sent."
	var/datum/crew_member/target = null
	for (var/datum/crew_member/M in R.members)
		if (M.mind && M.mind.name == recipient && M != me)
			if (target)
				return "More than one crew member has that name. Ask them to tell you their post."
			target = M
	if (!target)
		return "Nobody in the crew by that name."
	R.messages += list(list("from" = me.mind.name, "to" = target.mind.name, "from_mind" = "\ref[me.mind]", "to_mind" = "\ref[target.mind]", "text" = text, "time" = station_time_text()))
	if (R.messages.len > CREW_MESSAGES_KEPT)
		R.messages.Cut(1, R.messages.len - CREW_MESSAGES_KEPT + 1)
	var/mob/living/L = target.mind.current
	if (L)
		to_chat(L, SPAN_NOTICE("<b>Message from [me.mind.name]:</b> [text]"))
		L.playsound_local(get_turf(L), 'sound/machines/ping.ogg', 30)
	refresh_computers_running("messenger") // chassis.dm
	return "Message sent to [target.mind.name]."

/// Returns the round time as hours and minutes, for message stamps.
/proc/station_time_text()
	var/minutes = round(world.time / 600)
	return "[pad_time_part(round(minutes / 60))]:[pad_time_part(minutes % 60)]"

/// Returns n as two digits.
/proc/pad_time_part(n)
	return n < 10 ? "0[n]" : "[n]"

#undef CREW_MESSAGE_MAX_CHARS
#undef CREW_MESSAGES_KEPT
#undef CREW_INBOX_SHOWN
