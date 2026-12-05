// Layout for room_descriptions.dm: the Look Around / Describe This Room window
// (generic panel sections) and the chat line shown on walking in. Laid out by Fable 5.2.

/// Returns the window title: the room's name, the region's where no described room is being read, or a plain default.
/datum/room_view/proc/room_view_title(obj/structure/room_description/D)
	if (D && length(D.room_name))
		return D.room_name
	if (editing)
		return "Describe This Room"
	if (!D || !D.has_text())
		var/list/region = region_look_around()
		if (region && length(region[1]))
			return region[1]
	return "Look Around"

// Reading: one section with the room's name, its text and a button per detail;
// the detail being looked at opens in its own section underneath, so the
// buttons never move. Editing: name and description, then the details, then
// the way back. Someone who asked to edit but may not gets the reading view
// and the reason. Outdoors, or in a room nobody has described, the region's
// own Look Around text is the main content.
/// Returns the panel sections for the room the viewer stands in, for reading or editing.
/datum/room_view/proc/room_view_sections(list/tiles, obj/structure/room_description/D, refusal)
	var/list/sections = list()
	var/described = D && D.has_text()
	var/list/names = D ? D.detail_names() : list()
	var/list/exits = room_description_exits(tiles)

	if (editing && !refusal)
		var/list/basics = list(
			panel_item("Name", (D && length(D.room_name)) ? D.room_name : "Not named yet.", list(panel_button("Edit", "set_name"))),
			panel_item("Description", (D && length(D.room_text)) ? D.room_text : "Not written yet.", list(panel_button("Edit", "set_text"))))
		sections += list(panel_section("Describe this room", notes = list("Visitors see this when they walk in, and can read it again with Look Around."), items = basics))

		var/list/details = list()
		for (var/detail in names)
			details += list(panel_item(detail, D.room_details[detail], list(panel_button("Edit", "edit_detail", detail), panel_button("Remove", "remove_detail", detail))))
		var/list/detail_buttons
		if (names.len < 3)
			detail_buttons = list(panel_button("Add detail", "add_detail"))
		sections += list(panel_section("Details - [names.len] of 3", notes = list("Small things a visitor can look at more closely. Put a detail's name in \[brackets\] in the description to point it out."), items = details, buttons = detail_buttons, empty = "No details yet."))

		var/list/ways = list()
		for (var/key in exits)
			var/list/exit = exits[key]
			var/shown = D ? D.exit_name(key, exit[1]) : exit[1]
			ways += list(panel_item(shown, (shown != exit[1]) ? "Plain name: [exit[1]]" : null, list(panel_button("Rename", "rename_exit", key))))
		sections += list(panel_section("Exits", notes = list("Exits come from the room's real doors, ladders and stairs. You can rename them; visitors click one to walk there."), items = ways, empty = "This room has no doors, ladders or stairs."))

		var/list/closing = list(panel_button("Done - read it as a visitor", "edit_mode"))
		if (described)
			closing += list(panel_button("Clear description", "clear"))
		sections += list(panel_section(null, buttons = closing))
		return sections

	var/list/region
	if (!islist(tiles) || !described)
		region = region_look_around()
	if (region)
		sections += list(panel_section(length(region[1]) ? region[1] : "Around you", notes = list(region[2])))

	if (!islist(tiles))
		// The refusal already says where to stand; say it once. With the
		// region's text shown, the closed-room note is only for someone who asked to edit.
		if (!region)
			sections += list(panel_section(null, empty = (editing && refusal) ? refusal : "You are not inside a closed room. A room has walls, a roof and a door."))
		else if (editing && refusal)
			sections += list(panel_section("Describe this room", buttons = list(panel_button("Just look around", "edit_mode")), empty = refusal))
		return sections

	// One button per way out, under whatever the room has to say.
	var/list/leave = list()
	for (var/key in exits)
		var/list/exit = exits[key]
		leave += list(panel_button(D ? D.exit_name(key, exit[1]) : exit[1], "exit", key))

	if (!described)
		var/list/offer
		if (!refusal)
			offer = list(panel_button("Describe this room", "edit_mode"))
		sections += list(panel_section(null, buttons = offer, empty = "Nobody has described this room yet."))
		if (leave.len)
			sections += list(panel_section("Exits", buttons = leave))
	else
		var/list/looks = list()
		for (var/detail in names)
			looks += list(panel_button(detail, "detail", detail, FALSE, selected_detail == detail))
		var/list/text = list()
		if (length(D.room_text))
			text += D.room_text
		if (names.len)
			text += "Look closer at:"
		sections += list(panel_section(length(D.room_name) ? D.room_name : "This room", notes = text, buttons = looks))
		if (selected_detail && (selected_detail in names))
			sections += list(panel_section(selected_detail, notes = list(D.room_details[selected_detail])))
		if (leave.len)
			sections += list(panel_section("Exits", buttons = leave))
		if (!refusal)
			sections += list(panel_section(null, buttons = list(panel_button("Edit this description", "edit_mode"))))

	if (editing && refusal)
		sections += list(panel_section("Describe this room", buttons = list(panel_button("Just look around", "edit_mode")), empty = refusal))
	return sections

// The name in bold, the description under it, one quiet line naming the
// details, then the exits as bracketed links that walk the reader there.
// The fields hold plain text, so they are encoded here.
/// Returns the Flavor chat line shown to someone walking into the described room D.
/proc/room_description_chat_line(obj/structure/room_description/D)
	var/list/lines = list()
	if (length(D.room_name))
		lines += "<b>[html_encode(D.room_name)]</b>"
	if (length(D.room_text))
		lines += html_encode(D.room_text)
	var/list/names = D.detail_names()
	if (names.len)
		lines += "<small>Look Around to look closer at: [html_encode(jointext(names, ", "))].</small>"
	var/list/exits = room_description_exits(D.room_tiles)
	if (length(exits))
		var/list/links = list()
		for (var/key in exits)
			var/list/exit = exits[key]
			links += "\[<a href='byond://?src=\ref[D];room_exit=[url_encode(key)]'>[html_encode(D.exit_name(key, exit[1]))]</a>\]"
		lines += "Exits: [jointext(links, " ")]"
	return CHAT_TYPED(CHAT_FLAVOR, "<span class='room_description'>[jointext(lines, "<br>")]</span>")
