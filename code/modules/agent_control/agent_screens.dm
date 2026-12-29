// NanoUI and tgui screens for agent characters (docs/agent-control.md#screens).
//
// A player opens a machine screen (research bench, chemical dispenser,
// vending machine, faction creation, recruitment station) in a browser window
// and presses its buttons. An agent character has no client, so open() drew
// nothing and the topic states closed the screen. Here a clientless agent body
// keeps the screen open without a window: character_observe lists it with its
// data and allowed actions, and the screen action presses one action through
// the same status checks and gameplay Topic a player's button reaches.

#define AGENT_SCREEN_DATA 4000

// A UI may stay open for this mob: a connected player, or an agent character's body.
/// Returns TRUE when M can see NanoUI screens: a connected player or an agent-controlled mob.
/proc/nano_viewer_present(mob/M)
	if (!M)
		return FALSE
	if (M.client)
		return TRUE
	return (agent_characters.len && agent_character_for(M)) ? TRUE : FALSE

/// Returns the agent character of M when it is a clientless agent-controlled mob, otherwise a false value.
/proc/agent_screen_viewer(mob/M)
	return M && !M.client && agent_characters.len && agent_character_for(M)

/datum/nanoui/tgui/open()
	if (agent_screen_viewer(user))
		render_generation++
		frontend_ready = FALSE
		frontend_acknowledged = FALSE
		last_sent = null
		. = agent_open()
		var/datum/agent_character/discord/play = discord_play_session(user)
		if (play && state && status != STATUS_CLOSE)
			play.show_page(window_id, title, width, height, get_html(), !plain_page, src_object ? ref(src_object) : null)
		else if (!play && !plain_page)
			// No browser reports in for an agent: it reads the data itself.
			frontend_ready = TRUE
			frontend_acknowledged = TRUE
		return
	return ..()

// open() without a browser: the status check and the manager's bookkeeping,
// so updates, distance closing and Topic routing work as for a player.
/// Opens this NanoUI for an agent-controlled user without sending a browser window.
/datum/nanoui/proc/agent_open()
	if (!src_object)
		qdel(src)
		return
	update_status(0)
	if (status == STATUS_CLOSE)
		return
	agent_page = 1
	GLOB.nanomanager.ui_opened(src)

// The data the screen shows now.
/// Returns the data this screen shows to an agent.
/datum/nanoui/proc/agent_screen_data()
	return initial_data

/datum/nanoui/tgui/agent_screen_data()
	return latest_data

// Books, notes and almanacs keep their whole page beside the styled pieces a
// browser draws; the page reads better as plain text.
/datum/nanoui/tgui/snapshot/agent_screen_data()
	return legacy_snapshot ? list("text" = agent_page_text(legacy_snapshot)) : latest_data

/datum/nanoui
	var/tmp/agent_page = 1 // the part of a long screen an agent is reading

/// Returns the extra fields an agent may send with action on this screen.
/datum/nanoui/proc/agent_screen_fields(action)
	return src_object ? src_object.ui_action_fields(ui_key, action) : null

// The buttons the screen accepts: tgui lists them; a classic NanoUI accepts any key.
/// Returns the list of actions an agent may take on this screen, or null for no restriction.
/datum/nanoui/proc/agent_screen_actions()
	return null

/datum/nanoui/tgui/agent_screen_actions()
	return allowed_actions()

// The page's own request carries the document's revision and lease; an agent
// gives the text and what it is, and the rest comes from the open page.
/datum/nanoui/tgui/paper_editor/agent_screen_actions()
	return plain_page ? list() : list("write")

/datum/nanoui/tgui/paper_editor/agent_screen_fields(action)
	return list("kind", "language", "field")

/datum/nanoui/tgui/paper_editor/agent_topic(list/params)
	var/list/data = editor_data()
	if (!data || plain_page || user != usr || !params["write"])
		return FALSE
	var/list/languages = data["languages"]
	var/list/first = languages[1]
	var/list/request = list("operation" = "append", "lease" = data["lease"], "document_id" = data["document_id"], "revision" = data["revision"],
		"language_id" = params["language"] || data["default_language_id"] || first["id"], "kind" = params["kind"] || "body", "value" = params["write"])
	if (request["kind"] == "field_answer")
		request["target"] = params["field"]
	last_result = "rejected" // stands when the request is refused before the page sees it
	var/list/press = list("paper_edit" = json_encode(request))
	consume_topic(list2params(press), press)
	return last_result == "saved"

// Search words alone are enough; the page's own routes work as JSON.
/datum/nanoui/tgui/snapshot/crafting_atlas/agent_topic(list/params)
	var/route = params["atlas_navigate"]
	if (istext(route) && copytext(route, 1, 2) != "{")
		params["atlas_navigate"] = json_encode(list("route" = "open", "query" = route))
	return ..()

// The Topic a player's button reaches, after the same status and owner checks.
/// Handles an action sent by an agent for this screen. Returns TRUE when the user may interact.
/datum/nanoui/proc/agent_topic(list/params)
	update_status(0)
	if (status != STATUS_INTERACTIVE || user != usr)
		return FALSE
	var/href = list2params(params)
	if (consume_topic(href, params))
		return TRUE
	if (src_object && src_object.Topic(href, params, state))
		GLOB.nanomanager.update_uis(src_object)
	return TRUE

// A tgui screen offers the press to the owner's typed ui_act() first.
/datum/nanoui/tgui/agent_topic(list/params)
	update_status(0)
	if (status != STATUS_INTERACTIVE || user != usr || !params.len || !src_object)
		return FALSE
	var/action = params[1]
	var/list/typed = list("value" = agent_screen_value(params[action]))
	for (var/key in params)
		if (key != action)
			typed[key] = agent_screen_value(params[key])
	if (act_typed(action, typed))
		return TRUE
	return ..()

// Screen presses arrive as text; a typed handler gets numbers as numbers.
/// Converts value to a number when it is a plain number string, otherwise returns it unchanged.
/proc/agent_screen_value(value)
	var/n = text2num("[value]")
	return (isnum(n) && "[n]" == "[value]") ? n : value

/// Returns a text name for a NanoUI status value: interactive, view_only, disabled or closed.
/proc/agent_screen_status(status)
	switch (status)
		if (STATUS_INTERACTIVE)
			return "interactive"
		if (STATUS_UPDATE)
			return "view_only"
		if (STATUS_DISABLED)
			return "disabled"
	return "closed"

// Open screens of an agent body, newest last.
/// Returns the list of NanoUI screens open for mob M.
/proc/agent_open_screens(mob/M)
	. = list()
	if (!length(M.open_uis))
		return
	for (var/datum/nanoui/ui in M.open_uis.Copy())
		if (ui.state && ui.src_object && ui.user == M)
			ui.update_status(0) // walking away or losing the paper closes it
		if (ui.state && ui.src_object && ui.user == M)
			. += ui

/// Returns summary rows (number, title, template, status, actions) for each screen open for mob M.
/proc/agent_screen_rows(mob/M)
	. = list()
	var/n = 0
	for (var/datum/nanoui/ui in agent_open_screens(M))
		n++
		var/list/row = list("screen" = n, "title" = "[ui.title]", "template" = "[ui.templates["main"]]", "status" = agent_screen_status(ui.status))
		var/atom/A = ui.src_object
		if (istype(A))
			row["ref"] = agent_ref(A)
		var/list/actions = ui.agent_screen_actions()
		if (islist(actions))
			row["actions"] = actions
		var/list/data = ui.agent_screen_data()
		if (islist(data))
			if (row["template"] == "research_bench.tmpl" && data["book_mode"] && ui.status == STATUS_INTERACTIVE)
				row["basic_toolmaking"] = agent_basic_toolmaking_screen(data)
				row["study"] = agent_study_row(A, M)
			var/text = json_encode(data)
			var/pages = ceil(length(text) / AGENT_SCREEN_DATA)
			if (pages > 1)
				row["data_truncated"] = TRUE
				ui.agent_page = clamp(ui.agent_page, 1, pages)
				row["page"] = ui.agent_page
				row["pages"] = pages
				text = copytext(text, (ui.agent_page - 1) * AGENT_SCREEN_DATA + 1, ui.agent_page * AGENT_SCREEN_DATA + 1)
			row["data"] = text
		. += list(row)

// This chapter can sit beyond the generic JSON clipping point. Read it from
// the screen the player has open, with the reader state the screen already shows.
/proc/agent_basic_toolmaking_screen(list/data)
	var/list/out = list("lit" = data["lit"])
	var/list/assigned = data["assigned"]
	if (assigned && assigned["id"] == "basic_tools")
		out["percent"] = assigned["percent"]
		out["working"] = assigned["working"]
	for (var/list/book in data["books"])
		for (var/list/chapter in book["chapters"])
			if (chapter["id"] == "basic_tools")
				out["chapter"] = chapter["state"]
				return out
	return out

/// Finds one of M's open screens by number, title or template name. Returns null when none matches.
/proc/agent_find_screen(mob/M, which)
	var/list/screens = agent_open_screens(M)
	var/n = text2num("[which]")
	if (isnum(n) && n >= 1 && n <= screens.len)
		return screens[n]
	for (var/datum/nanoui/ui in screens)
		if (lowertext("[ui.title]") == lowertext("[which]") || lowertext("[ui.templates["main"]]") == lowertext("[which]"))
			return ui
	return null

// Press one action of an open screen, as the matching button does; or close it.
/// Agent request handler: closes or acts on an open screen of the character C.
/datum/agent_control/proc/agent_screen(datum/agent_character/C, list/req, from_queue)
	var/mob/living/M = C.body
	var/datum/nanoui/ui = agent_find_screen(M, req["screen"])
	if (!ui)
		agent_fail("not_found", "no open screen [req["screen"]]; see screens in character_observe")
	if (req["close"] == TRUE || req["close"] == 1)
		ui.close()
		return "closed [ui.title]"
	if (req["page"])
		ui.agent_page = req["page"]
		return "[ui.title]: page [req["page"]]"
	var/action = agent_text_arg(req, "act", 32)
	var/list/allowed = ui.agent_screen_actions()
	if (islist(allowed) && !(action in allowed))
		agent_fail("bad_args", "[ui.title] accepts [allowed.len ? jointext(allowed, ", ") : "no actions"]")
	var/list/params = list()
	params[action] = isnull(req["value"]) ? "1" : "[req["value"]]"
	// The extra fields the tgui transport lets a painting action carry, plus
	// the ones the window's owner declares for this action (a form's boxes).
	var/list/extra = list("x", "y", "cells", "stroke_continue")
	var/list/declared = ui.agent_screen_fields(action)
	if (islist(declared))
		extra |= declared
	for (var/key in extra)
		if (!isnull(req[key]))
			params[key] = "[req[key]]"
	// A gameplay Topic may prompt (an amount, a name), which sleeps.
	agent_queue_only("press a screen button", from_queue)
	if (!ui.agent_topic(params))
		agent_fail("cannot_act", "[ui.title] is [agent_screen_status(ui.status)] and refused [action] for this character right now")
	C.next_action = world.time + 2
	return "[ui.title]: [action] [params[action]]"

#undef AGENT_SCREEN_DATA
