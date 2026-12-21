#define NOTICEBOARD_MAX_POSTS 5

/obj/structure/noticeboard
	name = "notice board"
	desc = "A board for pinning important notices upon."
	icon = 'icons/obj/structures.dmi'
	icon_state = "nboard00"
	density = FALSE
	anchored = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/board_mount_dir = 0
	var/board_glass = FALSE
	var/board_glass_closed = FALSE
	var/datum/lock/board_lock

/obj/structure/noticeboard/persistence_runtime_var(key)
	return key == "overlays" || key == "work_order_busy" || ..()

/obj/structure/noticeboard/initialize()
	..()
	if (!restoring && isturf(loc))
		// A mapped wall offset is a mount, so a wrench takes it down cleanly
		// instead of unanchoring a board that still floats on the wall.
		if (!board_mount_dir)
			if (pixel_y == 32 && !pixel_x)
				board_mount_dir = NORTH
			else if (pixel_y == -32)
				board_mount_dir = SOUTH
			else if (pixel_x == 32 && !pixel_y)
				board_mount_dir = EAST
			else if (pixel_x == -32 && !pixel_y)
				board_mount_dir = WEST
		// Only the map's startup pass takes same-tile papers as initial posts.
		if (!world_setup_finished)
			var/count = noticeboard_post_count()
			for (var/obj/item/weapon/paper/P in loc)
				if (count >= NOTICEBOARD_MAX_POSTS)
					break
				if (P.forceMove(src) && P.loc == src)
					count++
	update_icon()

/obj/structure/noticeboard/after_load()
	..()
	work_orders_register()
	letters_rearm()
	update_icon()

/obj/structure/noticeboard/Destroy()
	work_orders_salvage()
	return ..()

/// Returns TRUE when item I can be pinned to the noticeboard.
/obj/structure/noticeboard/proc/noticeboard_accepts(obj/item/I)
	return !QDELETED(I) && (istype(I, /obj/item/weapon/paper) || istype(I, /obj/item/weapon/photo) || istype(I, /obj/item/weapon/cartography_map) || istype(I, /obj/item/weapon/map) || istype(I, /obj/item/weapon/map_tdm))

/// Returns the number of posts currently on the noticeboard.
/obj/structure/noticeboard/proc/noticeboard_post_count()
	var/count = 0
	for (var/obj/item/I in contents)
		if (I.loc == src && noticeboard_accepts(I))
			count++
	return count

/// Returns TRUE when user is adjacent and able to read the noticeboard.
/obj/structure/noticeboard/proc/noticeboard_can_read(mob/user)
	return !QDELETED(src) && isliving(user) && !QDELETED(user) && user.Adjacent(src)

/// Returns TRUE when user can read and also handle posts on the noticeboard.
/obj/structure/noticeboard/proc/noticeboard_can_handle(mob/user)
	return noticeboard_can_read(user) && !user.stat && !user.restrained()

/// Returns TRUE when a closed glass cover blocks changes to the posts.
/obj/structure/noticeboard/proc/noticeboard_blocks_changes()
	return board_glass && board_glass_closed

/// Updates the noticeboard icon and refreshes its open interfaces.
/obj/structure/noticeboard/proc/noticeboard_refresh()
	update_icon()
	GLOB.nanomanager.update_uis(src)

/// Opens or closes the glass cover for user.
/obj/structure/noticeboard/proc/noticeboard_toggle_glass(mob/user)
	board_glass_closed = !board_glass_closed
	add_fingerprint(user)
	noticeboard_refresh()

/obj/structure/noticeboard/update_icon()
	..()
	icon_state = "nboard0[min(NOTICEBOARD_MAX_POSTS, noticeboard_post_count())]"
	overlays.Cut()
	if (noticeboard_blocks_changes())
		var/image/pane = image('icons/obj/windows.dmi', icon_state = "window_clear")
		pane.alpha = 105
		overlays += pane

// Like wall-mounted paintings, the object stays on the accessible floor tile.
/// Mounts the noticeboard on the wall in front of user if the spot is valid.
/obj/structure/noticeboard/proc/noticeboard_mount(mob/user)
	var/turf/T = loc
	var/facing = user.dir
	if (!isturf(T) || T.density || !(facing in cardinal) || !painting_is_wall_turf(get_step(T, facing)))
		to_chat(user, SPAN_WARNING("Face a solid wall beside the board to hang it."))
		return
	for (var/obj/structure/noticeboard/B in T)
		if (B != src && B.board_mount_dir == facing)
			to_chat(user, SPAN_WARNING("A noticeboard already hangs there."))
			return
	for (var/obj/structure/banner/B in T)
		if (B.banner_mount_dir == facing)
			to_chat(user, SPAN_WARNING("A banner already hangs there."))
			return
	if (painting_frame_occupies(T, facing))
		to_chat(user, SPAN_WARNING("A frame already hangs there."))
		return
	board_mount_dir = facing
	anchored = TRUE
	pixel_x = facing == EAST ? 32 : (facing == WEST ? -32 : 0)
	pixel_y = facing == NORTH ? 32 : (facing == SOUTH ? -32 : 0)
	add_fingerprint(user)
	noticeboard_refresh()
	to_chat(user, SPAN_NOTICE("You hang \the [src] on the wall."))

/// Shatters the board's glass cover for user.
/obj/structure/noticeboard/proc/noticeboard_shatter(mob/user)
	if (!board_glass)
		return
	// The lock stays on the frame. No item is moved, copied or destroyed.
	board_glass = FALSE
	board_glass_closed = FALSE
	add_fingerprint(user)
	playsound(src, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
	user.visible_message(SPAN_WARNING("[user] smashes the glass on \the [src]!"), SPAN_NOTICE("You smash the glass. The notices stay pinned."))
	noticeboard_refresh()

/obj/structure/noticeboard/attackby(obj/item/W, mob/user)
	var/mob/living/H = user
	if (!istype(H) || !noticeboard_can_handle(H) || QDELETED(W) || W.loc != H || !H.item_is_in_hands(W))
		return
	if (board_glass && H.a_intent == I_HARM && is_tool(W, TOOL_HAMMER))
		noticeboard_shatter(H)
		return
	if (board_glass && board_lock && (istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain)))
		if (!board_lock.matching_key(W))
			to_chat(H, SPAN_WARNING("That key does not fit the noticeboard."))
			return
		noticeboard_toggle_glass(H)
		to_chat(H, SPAN_NOTICE(board_glass_closed ? "You lock the glass cover." : "You unlock and open the glass cover."))
		return
	if (noticeboard_blocks_changes())
		to_chat(H, SPAN_WARNING("Open the glass cover before changing the notices."))
		return
	if (noticeboard_accepts(W))
		if (noticeboard_post_count() >= NOTICEBOARD_MAX_POSTS)
			to_chat(H, SPAN_NOTICE("There is no room for another notice."))
			return
		if (!H.transfer_held_item_to(W, src) || QDELETED(W) || W.loc != src)
			return
		noticeboard_on_pin(W) // notice_board_sections.dm
		W.add_fingerprint(H)
		add_fingerprint(H)
		noticeboard_refresh()
		to_chat(H, SPAN_NOTICE("You pin \the [W] to \the [src]."))
		return
	if (istype(W, /obj/item/stack/material/glass))
		if (board_glass)
			to_chat(H, SPAN_NOTICE("The board already has a glass cover."))
			return
		var/obj/item/stack/material/glass/G = W
		if (!G.use(1))
			return
		board_glass = TRUE
		board_glass_closed = FALSE
		add_fingerprint(H)
		noticeboard_refresh()
		to_chat(H, SPAN_NOTICE("You fit an open glass cover. Fit a keyed lock to secure it."))
		return
	if (istype(W, /obj/item/fitted_lock))
		var/obj/item/fitted_lock/F = W
		if (!board_glass || board_lock)
			to_chat(H, SPAN_NOTICE(board_lock ? "The board already has a lock." : "Fit a glass cover first."))
			return
		if (!F.family || !F.key_taken || !F.code)
			to_chat(H, SPAN_WARNING("Use a keyed lock and take its key out first."))
			return
		if (!H.transfer_held_item_to(F, src) || QDELETED(F) || F.loc != src)
			return
		board_lock = F.make_lock(H)
		qdel(F)
		add_fingerprint(H)
		noticeboard_refresh()
		to_chat(H, SPAN_NOTICE("You fit the lock. Use its key to close and lock the glass."))
		return
	if (is_tool(W, TOOL_HAMMER) && H.a_intent != I_HARM)
		noticeboard_mount(H)
		return
	if (is_tool(W, TOOL_WRENCH))
		if (work_order_faction)
			to_chat(H, SPAN_NOTICE("The faction's work board stays fastened in place."))
			return
		if (powersource)
			to_chat(H, SPAN_NOTICE("Remove the cables first."))
			return
		if (!do_ship_fixture_after(H, 15, src) || !noticeboard_can_handle(H) || noticeboard_blocks_changes() || QDELETED(W) || W.loc != H || !H.item_is_in_hands(W))
			return
		if (!board_mount_dir)
			toggle_anchor(H)
			return
		board_mount_dir = 0
		pixel_x = initial(pixel_x)
		pixel_y = initial(pixel_y)
		add_fingerprint(H)
		noticeboard_refresh()
		to_chat(H, SPAN_NOTICE("You take \the [src] down from the wall."))
		return
	return ..()

/obj/structure/noticeboard/attack_hand(mob/user)
	examine(user)

/obj/structure/noticeboard/examine(mob/user)
	if (!user)
		user = usr
	if (noticeboard_can_read(user))
		ui_interact(user)
	else
		..()

/obj/structure/noticeboard/ui_actions(ui_key)
	return list("read", "remove", "cover", "mark_start", "mark_members", "work_designate", "work_post", "work_research_post", "work_deliver", "work_cancel", "work_collect", "work_haul_post", "labour_toggle", "labour_house", "credit_price", "credit_redeem", "landmark_walk")

/obj/structure/noticeboard/ui_action_fields(ui_key, action)
	if (action == "work_post" || action == "work_research_post")
		return list("commodity", "quantity", "denomination", "pay", "priority")
	if (action == "credit_price")
		return list("commodity", "price")
	if (action == "credit_redeem")
		return list("commodity", "quantity")
	return ..()

/obj/structure/noticeboard/ui_act(action, list/params, mob/user, datum/nanoui/ui)
	var/mob/living/human/H = user
	var/succeeded = FALSE
	switch (action)
		if ("mark_start", "mark_members")
			var/obj/item/I = locate(params["value"]) in src
			if (!noticeboard_mark(H, I, action == "mark_start" ? "start" : "members"))
				to_chat(user, SPAN_WARNING("Only the faction's officers, at the board, can mark its notices."))
			return TRUE
		if ("landmark_walk") // place_landmarks.dm
			var/obj/structure/place_landmark/L = locate(params["value"])
			if (istype(L) && (L in noticeboard_landmarks()))
				place_landmark_walk(H, L)
			return TRUE
		if ("credit_price") // faction_credit.dm
			succeeded = credit_set_price(H, params["commodity"], text2num("[params["price"]]"))
		if ("credit_redeem")
			var/obj/item/tally_stick/T = istype(H?.get_active_hand(), /obj/item/tally_stick) ? H.get_active_hand() : H?.get_inactive_hand()
			var/refusal = credit_refusal(T)
			if (refusal)
				to_chat(user, SPAN_WARNING(refusal))
				return TRUE
			var/count = credit_redeem(H, T, params["commodity"], text2num("[params["quantity"]]"))
			if (count)
				to_chat(H, SPAN_NOTICE("You hand in the tally stick for [count] unit(s)."))
				return TRUE
			to_chat(user, SPAN_WARNING("The board can't honour that: check the price, the credits on your stick and the goods it holds."))
			return TRUE
		if ("work_designate")
			succeeded = work_orders_designate(H)
		if ("work_haul_post")
			if (!istype(H) || !work_orders_member(H))
				to_chat(user, SPAN_WARNING("Only faction members at the work board can post hauling orders."))
				return TRUE
			var/refusal = work_orders_post_hauling_refusal(H)
			if (refusal)
				to_chat(user, SPAN_WARNING(refusal))
				return TRUE
			var/posted = work_orders_post_hauling(H)
			if (posted)
				to_chat(H, SPAN_NOTICE("You post hauling orders on the work board: [posted] posted."))
				noticeboard_refresh()
			else
				to_chat(H, SPAN_NOTICE("Nothing loose needs hauling, or every stockpile already has an open hauling order or the board is full."))
			return TRUE
		if ("labour_toggle")
			if (!istype(H) || !work_orders_member(H))
				to_chat(user, SPAN_WARNING("Only faction members at the work board can change offline work."))
				return TRUE
			if (!map.faction_stockpile_manager(H))
				to_chat(user, SPAN_WARNING("Only the faction leader or an officer with works, treasury or registry power can change offline work."))
				return TRUE
			if (persistence_admission_blocked())
				to_chat(user, SPAN_WARNING("This land is saving or closing. Try again later."))
				return TRUE
			var/now = !map.faction_labour_enabled(work_order_faction)
			if (map.faction_labour_set_enabled(work_order_faction, now))
				to_chat(H, SPAN_NOTICE(now ? "Offline faction work orders are allowed again." : "Offline faction work orders are paused."))
				noticeboard_refresh()
			return TRUE
		if ("labour_house")
			if (!istype(H) || !work_orders_member(H))
				to_chat(user, SPAN_WARNING("Only faction members at the work board can change offline work."))
				return TRUE
			var/list/rows = map.faction_labour_member_rows(work_order_faction)
			var/index = text2num("[params["value"]]")
			if (!isnum(index) || index != round(index) || index < 1 || index > rows.len)
				return TRUE
			var/list/row = rows[index]
			var/house = row["house"]
			if (!map.faction_labour_can_manage_house(H, work_order_faction, house))
				to_chat(H, SPAN_WARNING("Only the faction leader, an officer, or the house itself at the board can change that house's offline work."))
				return TRUE
			if (persistence_admission_blocked())
				to_chat(H, SPAN_WARNING("This land is saving or closing. Try again later."))
				return TRUE
			var/rest = !row["resting"]
			if (map.faction_labour_set_house_rest(work_order_faction, house, rest))
				to_chat(H, SPAN_NOTICE(rest ? "[row["name"]] rests from faction work orders while away." : "[row["name"]] works faction orders while away."))
				noticeboard_refresh()
			return TRUE
		if ("work_post", "work_research_post")
			var/commodity = params["commodity"]
			if (action == "work_research_post" && work_orders_officer(H))
				var/client/requester = H.client
				var/datum/admission = persistence_admission_identity
				commodity = faction_research_order_choice(H, commodity)
				if (!commodity || QDELETED(src) || QDELETED(H) || H.client != requester || persistence_admission_changed(admission))
					return TRUE
			succeeded = work_orders_post(H, commodity, text2num("[params["quantity"]]"), params["denomination"], text2num("[params["pay"]]"), params["priority"] == "urgent")
		if ("work_deliver")
			var/id = text2num("[params["value"]]")
			if (work_orders_member(H))
				var/obj/item/I = H.get_active_hand()
				var/obj/item/faction_work_order/O = work_order_find(id)
				if (O && !faction_work_item_units(I, O.commodity))
					I = H.get_inactive_hand()
				var/count = work_orders_deliver(H, id, I)
				if (count)
					to_chat(H, SPAN_NOTICE("You delivered [count] unit(s) and were paid."))
					succeeded = TRUE
		if ("work_cancel")
			succeeded = work_orders_cancel(H, text2num("[params["value"]]"))
		if ("work_collect")
			succeeded = work_orders_collect(H)
		else
			return ..()
	if (!succeeded)
		to_chat(user, SPAN_WARNING("The work board could not complete that action. Check your access, held goods, board space and available coins in your faction's closed treasury."))
	return TRUE

/obj/structure/noticeboard/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	if (!noticeboard_can_read(user))
		return
	// Opening the board (not a refresh) is a visit; new marks compare with the one before.
	if (!ui && force_open)
		noticeboard_visit(user)
	open_panel(user, work_order_faction ? "[work_order_faction] notice board" : "Notices", 460, 520, noticeboard_sections(user), ui = ui, force_open = force_open) // notice_board_sections_view.dm

/obj/structure/noticeboard/Topic(href, href_list)
	if (..())
		return
	var/mob/user = usr
	if (!noticeboard_can_read(user))
		return
	user.set_using_object(src)
	if (href_list["cover"])
		if (noticeboard_can_handle(user) && board_glass && !board_lock)
			noticeboard_toggle_glass(user)
		return
	if (href_list["remove"])
		// A stale panel is not permission to take a notice through closed glass.
		if (!noticeboard_can_handle(user) || noticeboard_blocks_changes())
			return
		var/obj/item/P = locate(href_list["remove"]) in src
		var/turf/T = get_turf(src)
		if (!noticeboard_accepts(P) || P.loc != src || !T)
			return
		var/refusal = noticeboard_remove_refusal(user, P)
		if (refusal)
			to_chat(user, SPAN_WARNING(refusal))
			return
		if (!P.forceMove(T) || QDELETED(P) || P.loc != T)
			return
		noticeboard_on_unpin(P)
		P.add_fingerprint(user)
		add_fingerprint(user)
		noticeboard_refresh()
		return
	if (href_list["read"])
		var/obj/item/I = locate(href_list["read"]) in src
		if (noticeboard_accepts(I) && I.loc == src)
			if (!noticeboard_may_read(user, I))
				to_chat(user, SPAN_WARNING("That notice is sealed for members of [work_order_faction]."))
				return
			noticeboard_read_post(user, I)

/// Shows user the contents of post I without changing it.
/obj/structure/noticeboard/proc/noticeboard_read_post(mob/user, obj/item/I)
	// Only read-only per-type viewers; a chart's attack_self would redraw it.
	if (istype(I, /obj/item/weapon/paper))
		var/obj/item/weapon/paper/P = I
		P.show_document(user, FALSE, "noticeboard", src)
	else if (istype(I, /obj/item/weapon/photo))
		var/obj/item/weapon/photo/P = I
		if (P.img)
			P.show(user)
	else if (istype(I, /obj/item/weapon/cartography_map))
		var/obj/item/weapon/cartography_map/M = I
		M.read_map(user)
	else if (istype(I, /obj/item/weapon/map))
		var/obj/item/weapon/map/M = I
		M.examine(user)
	else if (istype(I, /obj/item/weapon/map_tdm))
		var/obj/item/weapon/map_tdm/M = I
		M.examine(user)

#undef NOTICEBOARD_MAX_POSTS

////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////MAIL//SYSTEM/////////////////////////////////
/obj/structure/mailbox
	name = "mail bag"
	desc = "A bag of mail, to be distributed to other colonial administrations."
	icon = 'icons/obj/storage.dmi'
	icon_state = "mailbag"
	density = FALSE
	anchored = TRUE
	var/faction = FALSE
	var/receive_only = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
/obj/structure/mailbox/processor
	invisibility = 101

/obj/structure/mailbox/received
	name = "received mail bag"
	desc = "A bag of mail, with received objects from other colonies."
	icon = 'icons/obj/storage.dmi'
	icon_state = "mailbag"
	density = FALSE
	anchored = TRUE
	receive_only = TRUE

/obj/structure/mailbox/spanish
	name = "Spanish mail bag"
	desc = "A bag of mail, to be delivered to the Spanish colonial administration."
	faction = "spanish"

/obj/structure/mailbox/dutch
	name = "Dutch mail bag"
	desc = "A bag of mail, to be delivered to the Dutch colonial administration."
	faction = "dutch"

/obj/structure/mailbox/portuguese
	name = "Portuguese mail bag"
	desc = "A bag of mail, to be delivered to the Dutch colonial administration."
	faction = "portuguese"

/obj/structure/mailbox/french
	name = "French mail bag"
	desc = "A bag of mail, to be delivered to the French colonial administration."
	faction = "french"

/obj/structure/mailbox/british
	name = "British mail bag"
	desc = "A bag of mail, to be delivered to the British colonial administration."
	faction = "british"

/obj/structure/mailbox/attackby(var/obj/item/weapon/paper/W as obj, var/mob/living/human/H as mob)
	if (receive_only == TRUE)
		to_chat(H, "This is only for received letters! It won't be delivered if you put it here!")
		return
	if (!istype(W, /obj/item/weapon/paper))
		to_chat(H, "You cannot send this by mail. Only paper is accepted.")
		return
	if (copy_paper_delivery(W, H))
		to_chat(H, "Your message has been sent and will be delivered soon.")
	else
		to_chat(H, "Your letter could not be sent.")
	return
