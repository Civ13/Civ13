/// Static More... reader. Stored flavor/editor/preview semantics are unchanged.
/mob/proc/present_character_flavor_ui(mob/viewer, legacy_snapshot)
	if (!nano_viewer_present(viewer) || !(src in view(viewer)))
		return FALSE
	var/encoded_name = html_encode("[name]")
	var/shown = shown_flavor_text()
	// Editor output is already encoded. Imported markup or noncanonical text
	// keeps the complete existing browser snapshot, never a repaired subset.
	var/modern = istext(shown) && length(shown) + length(encoded_name) <= 65536
	if (modern)
		modern = strip_improper(shown) == shown && html_encode(html_decode(shown)) == shown
	if (modern)
		var/list/lines = splittext(shown, "\n")
		if (lines.len > 2048)
			modern = FALSE
	if (findtext("[name]", "<") || findtext("[name]", "&") || strip_improper("[name]") != "[name]")
		modern = FALSE
	var/ui_key = "character_flavor"
	var/datum/nanoui/tgui/snapshot/character_flavor/ui = open_reader_ui(viewer, src, ui_key, /datum/nanoui/tgui/snapshot/character_flavor, /datum/topic_state/reader/character_flavor)
	if (!ui)
		var/datum/topic_state/reader/character_flavor/reader_state = new(src, viewer)
		ui = new /datum/nanoui/tgui/snapshot/character_flavor(viewer, src, ui_key, "character_flavor.tmpl", "[name]", 500, 200, _state = reader_state)
		ui.use_on_close_logic(FALSE)
	ui.legacy_snapshot = legacy_snapshot
	if (!modern)
		ui.plain_page = TRUE
		ui.set_initial_data(list())
	else
		ui.set_initial_data(list("name" = encoded_name, "text" = shown))
	ui.open()
	return TRUE

/// The classic renderer is the complete existing browser snapshot. The content
/// is a snapshot: walking away does not recollect or erase it. Only an explicit
/// More... rechecks view and refreshes content.
/datum/nanoui/tgui/snapshot/character_flavor
	fixed_classic_page = TRUE

/datum/topic_state/reader/character_flavor
