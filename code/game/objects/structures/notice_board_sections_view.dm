// Layout for notice_board_sections.dm: the notice board window (generic panel
// sections). A faction's board reads top to bottom as Start Here, Notices,
// then its work orders; a plain board is the Notices section alone.
// Laid out by Fable 5.2.

// One pinned post as a line of the board. A notice sealed for members shows an
// outsider that it is there and nothing more. New posts lead with "New - " so
// the mark reads in the name itself, where the eye lands first.
/// Returns the panel item for post I as user sees it, given the visit time new marks compare with.
/obj/structure/noticeboard/proc/noticeboard_post_item(mob/user, obj/item/I, since, can_change, officer)
	var/fresh = noticeboard_is_new(I.board_pinned_tick, since) ? "New - " : ""
	if (!noticeboard_may_read(user, I))
		return panel_item("[fresh]Sealed notice for members of [work_order_faction]")
	var/list/buttons = list(panel_button("Read", "read", "\ref[I]"))
	if (can_change)
		if (!noticeboard_remove_refusal(user, I))
			buttons += list(panel_button("Remove", "remove", "\ref[I]"))
		if (officer)
			buttons += list(panel_button(I.board_start_here ? "Unpin from Start Here" : "Pin to Start Here", "mark_start", "\ref[I]"))
			buttons += list(panel_button(I.board_members_only ? "Open to all" : "Members only", "mark_members", "\ref[I]", FALSE, I.board_members_only))
	return panel_item("[fresh][I.name]", I.board_members_only ? "Members only" : null, buttons)

/// Returns the shown name of a work order row from work_orders_public().
/proc/noticeboard_order_label(list/row)
	var/list/labels = faction_work_commodities()
	var/label = labels[row["item"]]
	if (!label)
		var/datum/research_work_good/good = faction_research_order_good(row["item"])
		label = good?.label || "Unavailable research good"
	return "#[row["id"]] [label][row["urgent"] ? " (Urgent)" : ""]"

// Members get the working section from faction_work_orders.dm, with one line
// naming the orders posted since their last visit. Anyone else at the board
// reads the same orders without buttons, and is told who may deliver.
/// Returns the work orders section for user, or null when the board shows them none.
/obj/structure/noticeboard/proc/noticeboard_work_section(mob/user, since)
	var/list/work = work_orders_panel(user)
	var/list/orders = work_orders_public(user)
	if (work)
		var/list/fresh = list()
		for (var/list/row in orders)
			if (noticeboard_is_new(row["posted_tick"], since))
				fresh += "#[row["id"]]"
		if (fresh.len)
			work["notes"] = list("New since your last visit: [jointext(fresh, ", ")].")
		return work
	if (!islist(orders))
		return null
	var/list/items = list()
	for (var/list/row in orders)
		var/fresh = noticeboard_is_new(row["posted_tick"], since) ? "New - " : ""
		items += list(panel_item("[fresh][noticeboard_order_label(row)]", "[row["remaining"]] wanted, [row["pay"]] [row["coin"]] coin(s) per unit"))
	var/list/notes = list("Only members of [work_order_faction] deliver these and are paid. See Start Here to join.")
	return panel_section("[work_order_faction] work orders", notes = notes, items = items, empty = "There are no open work orders.")

/// Returns the panel sections of the notice board window as user sees it.
/obj/structure/noticeboard/proc/noticeboard_sections(mob/user)
	var/can_handle = noticeboard_can_handle(user)
	var/closed = noticeboard_blocks_changes()
	var/can_change = can_handle && !closed
	var/officer = can_change && noticeboard_officer(user)
	var/since = noticeboard_since(user)
	var/list/posts = noticeboard_posts()
	var/list/sections = list()

	if (work_order_faction)
		var/list/welcome = list()
		for (var/obj/item/I in posts[1])
			welcome += list(noticeboard_post_item(user, I, since, can_change, officer))
		var/list/about = noticeboard_rulers()
		about += noticeboard_joining(user)
		sections += list(panel_section("Start Here", notes = about, items = welcome, empty = "The officers have not pinned a welcome yet."))

	var/list/items = list()
	for (var/obj/item/I in posts[2])
		items += list(noticeboard_post_item(user, I, since, can_change, officer))
	var/list/cover_buttons
	if (can_handle && board_glass && !board_lock)
		cover_buttons = list(panel_button(closed ? "Open Glass" : "Close Glass", "cover"))
	var/cover_text = !board_glass ? "Open board: anyone nearby can pin or remove notices." : (closed ? "Glass closed: you can still read the notices." : "Glass open: notices can be pinned or removed.")
	if (board_glass && board_lock)
		cover_text += " Use its key to [closed ? "open" : "close"] the glass."
	sections += list(panel_section("Notices", notes = list(cover_text), items = items, buttons = cover_buttons, empty = "Nothing is pinned here."))

	var/list/work = noticeboard_work_section(user, since)
	if (work)
		sections += list(work)
	return sections
