// Layout for room_descriptions.dm: the Look Around / Describe This Room window
// (generic panel sections) and the chat line shown on walking in. Also the
// named landmarks of place_landmarks.dm, as Look Around lists them and as chat
// reads one on walking up to it. Laid out by Fable 5.2.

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

// How many landmarks Look Around lists, nearest first.
#define ROOM_VIEW_LANDMARKS_SHOWN 6

// One landmark as a line of a list: its name, then how far and which way it
// lies from atom from, then its own line. A "Walk there" button sending
// walk_action is added only when walker can be routed there.
/// Returns the panel item for landmark L as read from atom from.
/proc/place_landmark_panel_item(obj/structure/place_landmark/L, atom/from, here_text, mob/walker, walk_action)
	var/where = place_landmark_bearing(from, L)
	if (where == "here")
		where = here_text
	var/list/buttons
	if (place_landmark_walkable(walker, L) && get_turf(walker) != get_turf(L))
		buttons = list(panel_button("Walk there", walk_action, "\ref[L]"))
	return panel_item(L.place_name, length(L.place_text) ? "[where] - [L.place_text]" : where, buttons)

// Reading only: the named places near the viewer, nearest first, each with its
// bearing and a walk button when it is close enough, then the way to name the
// spot underfoot. Places can only be named on persistent worlds, so elsewhere
// the section is left out rather than offering a button that always refuses.
/// Returns the Look Around section listing landmarks near the viewer, or null for none.
/datum/room_view/proc/room_view_landmark_section()
	var/list/near = place_landmarks_near(viewer, PLACE_LANDMARK_NEARBY)
	var/can_name = map && map.persistence
	if (!near.len && !can_name)
		return null
	var/list/places = list()
	for (var/obj/structure/place_landmark/L in near)
		if (places.len >= ROOM_VIEW_LANDMARKS_SHOWN)
			break
		places += list(place_landmark_panel_item(L, viewer, "You are here", viewer, "landmark"))
	var/list/naming
	if (can_name)
		naming = list(panel_button("Name this place", "name_place"))
	return panel_section("Named places nearby", items = places, buttons = naming, empty = "No named places nearby.")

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

	var/list/exits = room_description_exits(tiles, storey_of(viewer))
	var/list/leave = list()
	for (var/key in exits)
		var/list/exit = exits[key]
		leave += list(panel_button(room_view_exit_name(markers, key, exit[1]), "exit", key))
	if (leave.len)
		sections += list(panel_section("Exits", buttons = leave))

	if (editing)
		sections += list(panel_section(refusal ? "Describe this room" : null, buttons = list(panel_button("Just look around", "edit_mode")), empty = refusal))
	else
		var/list/landmarks = room_view_landmark_section()
		if (landmarks)
			sections += list(landmarks)
	return sections

// Reading: one section with the room's name, its text and a button per detail;
// the detail being looked at opens in its own section underneath, so the
// buttons never move. Editing: name and description, then the details, then
// the way back. Someone who asked to edit but may not gets the reading view
// and the reason. Outdoors, or in a room nobody has described, the region's
// own Look Around text is the main content. A reader, indoors or out, gets
// the named places nearby last, under the room's own content and exits.
/// Returns the panel sections for the room the viewer stands in, for reading or editing.
/datum/room_view/proc/room_view_sections(list/tiles, list/markers, refusal)
	if (length(markers) > 1 && islist(tiles))
		return room_view_joined_sections(tiles, markers, refusal)
	var/obj/structure/room_description/D = length(markers) ? markers[1] : null
	var/list/sections = list()
	var/described = D && D.has_text()
	var/list/names = D ? D.detail_names() : list()
	var/list/exits = room_description_exits(tiles, storey_of(viewer))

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

	var/list/landmarks = editing ? null : room_view_landmark_section()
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
		if (landmarks)
			sections += list(landmarks)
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
	if (landmarks)
		sections += list(landmarks)
	return sections

/// Returns the chat link that reads detail (a key of D.room_details) to whoever clicks it, shown as the plain text shown.
/proc/room_description_detail_link(obj/structure/room_description/D, detail, shown)
	return "<a href='byond://?src=\ref[D];room_detail=[url_encode(detail)]'>[html_encode(shown)]</a>"

// A detail named in \[brackets\] in the description is a link, brackets left
// outside it as the exits have them. The name keeps the casing the builder
// typed; brackets around anything else stay as written.
/// Returns plain text `text` encoded for chat, with each bracketed name of a detail in names linking to that detail of D.
/proc/room_description_linked_text(obj/structure/room_description/D, text, list/names)
	if (!length(names))
		return html_encode(text)
	var/list/by_lower = list()
	for (var/detail in names)
		by_lower[lowertext(detail)] = detail
	var/list/out = list()
	var/at = 1
	while (TRUE)
		var/open = findtext(text, "\[", at)
		var/close = open ? findtext(text, "]", open + 1) : 0
		if (!close)
			break
		var/inner = copytext(text, open + 1, close)
		var/detail = by_lower[lowertext(inner)]
		if (detail)
			out += html_encode(copytext(text, at, open))
			out += "\[[room_description_detail_link(D, detail, inner)]\]"
			at = close + 1
		else
			// Not a detail: keep this bracket and look again from the next one.
			out += html_encode(copytext(text, at, open + 1))
			at = open + 1
	out += html_encode(copytext(text, at))
	return jointext(out, "")

// Read by clicking a detail in the walk-in text: its name in bold and its
// text under it, as the room itself reads.
/// Returns the Flavor chat line for detail `name` of description D.
/proc/room_description_detail_line(obj/structure/room_description/D, name)
	var/text = D.room_details ? D.room_details[name] : null
	return CHAT_TYPED(CHAT_FLAVOR, "<span class='room_description'><b>[html_encode(name)]</b>[length(text) ? "<br>[html_encode(text)]" : ""]</span>")

// The name in bold, the description under it with its bracketed details as
// links, one quiet line linking every detail, then the exits as bracketed
// links that walk the reader there. The fields hold plain text, so they are
// encoded here.
/// Returns the untyped chat HTML for description D; with_exits adds the exits line, named from name_from (default D alone).
/proc/room_description_chat_body(obj/structure/room_description/D, with_exits = TRUE, list/name_from)
	var/list/lines = list()
	if (length(D.room_name))
		lines += "<b>[html_encode(D.room_name)]</b>"
	var/list/names = D.detail_names()
	if (length(D.room_text))
		lines += room_description_linked_text(D, D.room_text, names)
	if (names.len)
		var/list/looks = list()
		for (var/detail in names)
			looks += room_description_detail_link(D, detail, detail)
		lines += "<small>Look closer at: [jointext(looks, ", ")].</small>"
	var/list/exits = with_exits ? room_description_exits(D.room_tiles, D.room_storey) : null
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

// Walking up to a landmark reads like walking into a described room: its name
// in bold and its line under it, in the same quiet block.
/// Returns the Flavor chat line shown to someone walking up to landmark L.
/proc/place_landmark_chat_line(obj/structure/place_landmark/L)
	return CHAT_TYPED(CHAT_FLAVOR, "<span class='room_description'><b>[html_encode(L.place_name)]</b>[length(L.place_text) ? "<br>[html_encode(L.place_text)]" : ""]</span>")

#undef ROOM_VIEW_LANDMARKS_SHOWN
