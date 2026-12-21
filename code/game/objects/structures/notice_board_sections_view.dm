// Layout for notice_board_sections.dm: the notice board window (generic panel
// sections). A faction's board reads top to bottom as Start Here, Around town
// (the named landmarks near it), Notices, its work orders, then Credit; a plain
// board is the Notices section alone.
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
	return faction_work_order_name(row)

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
		var/detail = row["kind"] == "haul" ? "[row["remaining"]] units left, [faction_work_pay_text(row)]" : "[row["remaining"]] wanted, [faction_work_pay_text(row)]"
		items += list(panel_item("[fresh][noticeboard_order_label(row)]", detail))
	var/list/notes = list("Only members of [work_order_faction] deliver these and are paid. See Start Here to join.")
	return panel_section("[work_order_faction] work orders", notes = notes, items = items, empty = "There are no open work orders.")

// Credit (faction_credit.dm) reads as a ledger: what the faction owes, then
// what a stick buys here, then the reader's own stick, then the officers' price
// form. It stays off the board until the faction uses credit, except for the
// officers who start it and anyone who walks up holding a stick.
/// Returns the Credit section for user, or null when the board shows them none.
/obj/structure/noticeboard/proc/noticeboard_credit_section(mob/user)
	if (!work_order_faction)
		return null
	var/obj/item/tally_stick/stick = user.get_active_hand()
	if (!istype(stick))
		stick = user.get_inactive_hand()
	if (!istype(stick))
		stick = null
	var/officer = work_orders_officer(user)
	var/owed = credit_outstanding()
	if (!owed && !length(credit_prices) && !officer && !stick)
		return null

	var/list/notes = list(
		"[work_order_faction] owes [owed] credit[owed == 1 ? "" : "s"] on its tally sticks.",
		"One credit is worth one silver. Only this board honours [work_order_faction]'s sticks.")
	var/list/labels = credit_goods_list()
	var/list/items = list()
	var/list/priced = list()
	var/list/goods = list()
	for (var/id in labels)
		goods += list(panel_option(id, labels[id]))
		var/price = credit_prices ? credit_prices[id] : 0
		var/held = credit_goods_held(id)
		if (price)
			priced += list(panel_option(id, labels[id]))
		else if (held < 1)
			continue
		items += list(panel_item(labels[id], "[price ? "[price] credit[price == 1 ? "" : "s"] a unit" : "not for sale"], [held] held"))

	var/list/forms = list()
	if (stick)
		var/refusal = credit_refusal(stick)
		if (refusal)
			notes += "In hand: [stick.name]. [refusal]"
		else if (!priced.len)
			notes += "In hand: [stick.name]. Nothing is priced for credit yet."
		else
			notes += "In hand: [stick.name]. This board honours it. Any credit left over comes back as a new stick."
			forms += list(panel_form("Hand in a tally stick", "credit_redeem", 1, list(
				panel_field("commodity", "Item", priced[1]["id"], "choice", priced),
				panel_field("quantity", "Quantity", 1)), "Hand in"))
	if (officer)
		forms += list(panel_form("Set a credit price", "credit_price", 1, list(
			panel_field("commodity", "Item", goods[1]["id"], "choice", goods),
			panel_field("price", "Credits a unit (0 stops selling)", 1)), "Set price"))
	return panel_section("Credit", notes = notes, items = items, forms = forms.len ? forms : null, empty = "Nothing is priced or held for credit.")

// How many landmarks a board lists, nearest first.
#define NOTICEBOARD_LANDMARKS_SHOWN 8

// A newcomer's map in words: the named places near the board, nearest first,
// each with how far and which way it lies from the board itself, so a notice
// can say "meet at the Old Sawmill" and the reader finds it here.
/// Returns the Around town section for user, or null when no landmark is near the board.
/obj/structure/noticeboard/proc/noticeboard_landmark_section(mob/user)
	var/list/places = list()
	for (var/obj/structure/place_landmark/L in noticeboard_landmarks())
		if (places.len >= NOTICEBOARD_LANDMARKS_SHOWN)
			break
		places += list(place_landmark_panel_item(L, src, "By this board", user, "landmark_walk")) // room_descriptions_view.dm
	if (!places.len)
		return null
	return panel_section("Around town", notes = list("Named places near this board, counted from where it stands."), items = places)

/// Returns the Stockpiles section for faction members at this board.
/obj/structure/noticeboard/proc/noticeboard_stock_section(mob/user)
	var/mob/living/human/H = user
	if (!work_order_faction || !istype(H) || !noticeboard_member(H) || !map)
		return null
	map.faction_stockpiles_ensure_drawn(work_order_faction)
	var/list/records = map.faction_stockpile_records(work_order_faction)
	var/manager = map.faction_stockpile_manager(H)
	if (!records.len && !manager)
		return null
	var/list/items = list()
	for (var/datum/faction_stockpile/S in records)
		var/width = S.x2 - S.x1 + 1
		var/height = S.y2 - S.y1 + 1
		items += list(panel_item(S.name, "[faction_stockpile_kind_label(S.kind)] stockpile, [width]x[height] at ([S.x1], [S.y1]): [faction_stockpile_count_text(S.count())]"))
	var/list/buttons
	if (manager)
		buttons = list(panel_button("Post hauling orders", "work_haul_post"))
	return panel_section("Stockpiles", notes = list("Stockpiles are marked on the floor. Use the Stockpiles verb to see loose goods and mark out or remove a stockpile."), items = items, buttons = buttons, empty = "No stockpiles are marked out yet.")

/// Returns the Offline work section for faction members at this board.
/obj/structure/noticeboard/proc/noticeboard_labour_section(mob/user)
	var/mob/living/human/H = user
	if (!work_order_faction || !istype(H) || !noticeboard_member(H) || !map)
		return null
	var/enabled = map.faction_labour_enabled(work_order_faction)
	var/manager = map.faction_stockpile_manager(H)
	var/own_house = faction_house_key(H)
	var/list/rows = map.faction_labour_member_rows(work_order_faction)
	var/list/items = list()
	for (var/i = 1 to rows.len)
		var/list/row = rows[i]
		var/list/buttons
		if (manager || (own_house && faction_house_same(own_house, row["house"])))
			buttons = list(panel_button(row["resting"] ? "Allow work" : "Rest", "labour_house", i))
		items += list(panel_item(row["name"], row["resting"] ? "Rests while away." : "Works faction orders while away.", buttons))
	var/list/buttons
	if (manager)
		buttons = list(panel_button(enabled ? "Pause offline work" : "Allow offline work", "labour_toggle"))
	var/list/notes = list(enabled ? "Offline faction work orders are running." : "Offline faction work orders are paused.")
	if (own_house)
		notes += map.faction_labour_house_resting(work_order_faction, own_house) ? "Your house rests while away." : "Your house works faction orders while away."
	notes += "Personal study and workshop jobs are not affected."
	return panel_section("Offline work", notes = notes, items = items, buttons = buttons, empty = "Your faction has no member houses on its roster.")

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
		var/list/around = noticeboard_landmark_section(user)
		if (around)
			sections += list(around)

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
	var/list/stock = noticeboard_stock_section(user)
	if (stock)
		sections += list(stock)
	var/list/labour = noticeboard_labour_section(user)
	if (labour)
		sections += list(labour)
	var/list/credit = noticeboard_credit_section(user)
	if (credit)
		sections += list(credit)
	return sections

#undef NOTICEBOARD_LANDMARKS_SHOWN
