// Layout for room_descriptions.dm: the Look Around / Describe This Room window
// (generic panel sections) and the chat line shown on walking in. Laid out by Fable 5.2.

/// Returns the window title: the room's name, the region's where no described room is being read, or a plain default.
/datum/room_view/proc/room_view_title(list/markers)
	if (length(markers) > 1)
		return editing ? "Describe This Room" : "Look Around"
	var/obj/structure/room_description/D = length(markers) ? markers[1] : null
	if (D && length(D.room_name))
		return D.room_name
	if (editing)
		return "Describe This Room"
	if (!D || !D.has_text())
		var/list/region = region_look_around()
		if (region && length(region[1]))
			return region[1]
	return "Look Around"

// A joined room has no single owner of its exit names: the first description
// that renamed an exit names it.
/// Returns the name shown for exit key of a room holding markers, given its plain name.
/proc/room_view_exit_name(list/markers, key, default_name)
	for (var/obj/structure/room_description/D in markers)
		var/shown = D.exit_name(key, default_name)
		if (shown != default_name)
			return shown
	return default_name

// Renovation joined rooms that each had a description. Reading and editing
// look alike here, since nothing can be edited until one is kept: a note
// saying why there are several, then each description as it reads alone (the
// detail being looked at opens under the description that has it), then the
// choice of which to keep for those allowed to make it, then the exits.
/// Returns the panel sections for a room holding more than one description.
/datum/room_view/proc/room_view_joined_sections(list/tiles, list/markers, refusal)
	var/list/sections = list()
	var/list/why = list("This room's walls have changed, and it now takes in [markers.len] rooms that each had a description. All of them are shown until one is kept for the whole room.")
	sections += list(panel_section("[markers.len] descriptions in one room", notes = why))

	var/list/choices = list()
	var/number = 0
	for (var/obj/structure/room_description/D in markers)
		number++
		var/label = length(D.room_name) ? D.room_name : "Description [number]"
		var/list/names = D.detail_names()
		var/list/looks = list()
		for (var/detail in names)
			looks += list(panel_button(detail, "detail", detail, FALSE, selected_detail == detail))
		var/list/text = list()
		if (length(D.room_text))
			text += D.room_text
		if (names.len)
			text += "Look closer at:"
		sections += list(panel_section(label, notes = text, buttons = looks, empty = text.len ? null : "Nothing is written here."))
		if (selected_detail && (selected_detail in names))
			sections += list(panel_section(selected_detail, notes = list(D.room_details[selected_detail])))
		choices += list(panel_item(label, null, list(panel_button("Keep this one", "keep", "\ref[D]"))))

	if (!refusal)
		sections += list(panel_section("Keep one for the whole room", notes = list("Keeping one erases the other[markers.len > 2 ? "s" : ""]. The room can be edited again once it has a single description."), items = choices))

	var/list/exits = room_description_exits(tiles)
	var/list/leave = list()
	for (var/key in exits)
		var/list/exit = exits[key]
		leave += list(panel_button(room_view_exit_name(markers, key, exit[1]), "exit", key))
	if (leave.len)
		sections += list(panel_section("Exits", buttons = leave))

	if (editing)
		sections += list(panel_section(refusal ? "Describe this room" : null, buttons = list(panel_button("Just look around", "edit_mode")), empty = refusal))
	return sections

// Reading: one section with the room's name, its text and a button per detail;
// the detail being looked at opens in its own section underneath, so the
// buttons never move. Editing: name and description, then the details, then
// the way back. Someone who asked to edit but may not gets the reading view
// and the reason. Outdoors, or in a room nobody has described, the region's
// own Look Around text is the main content.
/// Returns the panel sections for the room the viewer stands in, for reading or editing.
/datum/room_view/proc/room_view_sections(list/tiles, list/markers, refusal)
	if (length(markers) > 1 && islist(tiles))
		return room_view_joined_sections(tiles, markers, refusal)
	var/obj/structure/room_description/D = length(markers) ? markers[1] : null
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
/// Returns the untyped chat HTML for description D; with_exits adds the exits line, named from name_from (default D alone).
/proc/room_description_chat_body(obj/structure/room_description/D, with_exits = TRUE, list/name_from)
	var/list/lines = list()
	if (length(D.room_name))
		lines += "<b>[html_encode(D.room_name)]</b>"
	if (length(D.room_text))
		lines += html_encode(D.room_text)
	var/list/names = D.detail_names()
	if (names.len)
		lines += "<small>Look Around to look closer at: [html_encode(jointext(names, ", "))].</small>"
	var/list/exits = with_exits ? room_description_exits(D.room_tiles) : null
	if (length(exits))
		if (!name_from)
			name_from = list(D)
		var/list/links = list()
		for (var/key in exits)
			var/list/exit = exits[key]
			links += "\[<a href='byond://?src=\ref[D];room_exit=[url_encode(key)]'>[html_encode(room_view_exit_name(name_from, key, exit[1]))]</a>\]"
		lines += "Exits: [jointext(links, " ")]"
	return "<span class='room_description'>[jointext(lines, "<br>")]</span>"

/// Returns the Flavor chat line shown to someone walking into the described room D.
/proc/room_description_chat_line(obj/structure/room_description/D)
	return CHAT_TYPED(CHAT_FLAVOR, room_description_chat_body(D))

// A joined room reads as one Flavor message: each description in turn, the
// exits once under the last, then a quiet note on why there are several.
/// Returns the Flavor chat HTML shown to someone walking into the room holding markers, or null for none.
/proc/room_description_chat_lines(list/markers)
	if (!length(markers))
		return null
	if (markers.len == 1)
		return room_description_chat_line(markers[1])
	var/list/parts = list()
	var/number = 0
	for (var/obj/structure/room_description/D in markers)
		number++
		parts += room_description_chat_body(D, number == markers.len, markers)
	parts += "<span class='room_description'><small>This room holds [markers.len] descriptions since its walls changed. Look Around to read them.</small></span>"
	return CHAT_TYPED(CHAT_FLAVOR, jointext(parts, "<br>"))
