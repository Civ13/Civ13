// Settlement notice boards (docs/notice-boards.md). A faction's work board
// is the town's front door, read in three parts:
//
// - Start Here: who runs the faction, where its nearest recruitment station
//   stands and how it takes people, and the notes its officers pinned there
//   (a welcome, laws, announcements).
// - Notices: everything else pinned to the board. Officers may mark a notice
//   for members only; outsiders see that it is there but cannot read it.
// - Work orders: open to read for anyone at the board, so a newcomer finds the
//   work before joining. Only members deliver (faction_work_orders.dm).
//
// Every board remembers, per house, when it was last read, so posts and
// orders put up since then show as new. "When" is the board's own counter,
// not world.realtime: realtime is too large for BYOND's 32-bit numbers to
// tell apart two moments a minute or so apart. Nothing here moves coin or goods.
// The marks live on the pinned items and the board, and save with them.

#define NOTICEBOARD_VISITS_MAX 300

// Plain vars on items: they cost nothing until a post is pinned, and they
// travel with the paper so a reload keeps every mark.
/obj/item
	var/board_pinned_tick = 0 // the board's tick when it was pinned
	var/board_start_here = FALSE // an officer pinned it under Start Here
	var/board_members_only = FALSE // only members of the board's faction read it

/obj/structure/noticeboard
	var/board_tick = 0 // counts pins, posted orders and visits
	var/list/board_visits = null // house key -> board tick of the last opening
	var/tmp/list/board_seen_since = null // house key -> last visit before this opening

/obj/item/faction_work_order
	var/posted_tick = 0 // its board's tick when posted

/// Returns TRUE when H, at this board, may pin under Start Here and mark notices for members.
/obj/structure/noticeboard/proc/noticeboard_officer(mob/living/human/H)
	if (!work_order_faction || !work_orders_member(H))
		return FALSE
	return map.faction_power(H, work_order_faction, "works") || map.faction_power(H, work_order_faction, "treasury") || map.faction_power(H, work_order_faction, "registry")

/// Returns TRUE when H belongs to the faction whose board this is.
/obj/structure/noticeboard/proc/noticeboard_member(mob/user)
	var/mob/living/human/H = user
	return work_order_faction && istype(H) && H.civilization == work_order_faction && (work_order_faction in map?.custom_civs)

/// Advances and returns the board's own clock.
/obj/structure/noticeboard/proc/noticeboard_tick()
	board_tick++
	return board_tick

/// Marks a freshly pinned post.
/obj/structure/noticeboard/proc/noticeboard_on_pin(obj/item/I)
	I.board_pinned_tick = noticeboard_tick()
	I.board_start_here = FALSE
	I.board_members_only = FALSE

/// Clears the board marks from a post taken off.
/obj/structure/noticeboard/proc/noticeboard_on_unpin(obj/item/I)
	I.board_pinned_tick = 0
	I.board_start_here = FALSE
	I.board_members_only = FALSE

/// Returns null when user may take post I down, else the reason they cannot.
/obj/structure/noticeboard/proc/noticeboard_remove_refusal(mob/user, obj/item/I)
	if (I.board_start_here && !noticeboard_officer(user))
		return "Only the faction's officers take down a Start Here notice."
	if (I.board_members_only && !noticeboard_member(user))
		return "That notice is for members of [work_order_faction]."
	return null

/// Returns TRUE when user may read post I.
/obj/structure/noticeboard/proc/noticeboard_may_read(mob/user, obj/item/I)
	return !I.board_members_only || noticeboard_member(user)

/// Officer marks: toggles Start Here or members-only on post I. Returns TRUE on a change.
/obj/structure/noticeboard/proc/noticeboard_mark(mob/living/human/H, obj/item/I, mark)
	if (persistence_admission_blocked() || !noticeboard_officer(H) || !noticeboard_accepts(I) || I.loc != src)
		return FALSE
	switch (mark)
		if ("start")
			I.board_start_here = !I.board_start_here
			if (I.board_start_here)
				I.board_members_only = FALSE // a welcome is for everyone
		if ("members")
			I.board_members_only = !I.board_members_only
			if (I.board_members_only)
				I.board_start_here = FALSE
		else
			return FALSE
	add_fingerprint(H)
	noticeboard_refresh()
	return TRUE

/// Returns the key this board files a reader's visits under: their house.
/proc/noticeboard_reader_key(mob/user)
	var/mob/living/human/H = user
	if (istype(H))
		var/key = faction_house_key(H)
		if (length(key))
			return key
	return user?.ckey

/// Records that user opened the board now. Returns the time of their visit before it (0 for never).
/obj/structure/noticeboard/proc/noticeboard_visit(mob/user)
	var/key = noticeboard_reader_key(user)
	if (!length(key))
		return 0
	var/before = board_visits ? board_visits[key] : 0
	if (!isnum(before))
		before = 0
	LAZYINITLIST(board_visits)
	// Re-adding moves the key to the end, so the oldest readers drop off first.
	board_visits -= key
	board_visits[key] = noticeboard_tick()
	while (board_visits.len > NOTICEBOARD_VISITS_MAX)
		board_visits.Cut(1, 2)
	LAZYINITLIST(board_seen_since)
	board_seen_since[key] = before
	return before

/// Returns the visit time new marks are measured against for user while the window stays open.
/obj/structure/noticeboard/proc/noticeboard_since(mob/user)
	var/key = noticeboard_reader_key(user)
	if (!length(key) || !board_seen_since || isnull(board_seen_since[key]))
		return null
	return board_seen_since[key]

/// Returns TRUE when something put up at time `at` is new to a reader last here at `since`.
/proc/noticeboard_is_new(at, since)
	return isnum(since) && isnum(at) && at > 0 && at > since

/// Returns the nearest designated recruitment station of faction on the board's level, or null.
/obj/structure/noticeboard/proc/noticeboard_station()
	var/obj/structure/recruitment_station/best
	var/best_dist
	for (var/obj/structure/recruitment_station/S in recruitment_stations)
		if (QDELETED(S) || S.faction != work_order_faction || S.z != z || !S.valid_for_recruitment())
			continue
		var/d = get_dist(src, S)
		if (!best || d < best_dist)
			best = S
			best_dist = d
	return best

/// Returns the named landmarks around this board, nearest first (place_landmarks.dm).
/obj/structure/noticeboard/proc/noticeboard_landmarks()
	return place_landmarks_near(src, PLACE_LANDMARK_NEARBY)

/// Returns the text lines naming who runs the board's faction.
/obj/structure/noticeboard/proc/noticeboard_rulers()
	var/list/lines = list()
	var/mob/living/human/L = office_leader_mob(work_order_faction)
	if (L)
		lines += "Leader: [L.real_name]"
	else if (map.faction_seat_blocks_claim(work_order_faction, null)) // faction_seat_hold.dm
		lines += "Leader away; seat held for their house"
	else
		lines += "Leader: vacant"
	var/list/R = map.office_record(work_order_faction)
	for (var/office in R["offices"])
		var/list/row = map.office_holder_row(work_order_faction, office)
		if (row)
			lines += "[office]: [row[2]]"
	return lines

/// Returns the text line telling a reader where and how to join.
/obj/structure/noticeboard/proc/noticeboard_joining(mob/user)
	if (noticeboard_member(user))
		return "You are a member of [work_order_faction]."
	var/obj/structure/recruitment_station/S = noticeboard_station()
	if (!S)
		return "[work_order_faction] has no recruitment station nearby. Ask a member how to join."
	var/where = get_dist(src, S) <= 1 ? "beside this board" : "[get_dist(src, S)] steps [dir2text(get_dir(src, S))] of this board"
	return "Join at the recruitment station [where]: [recruitment_policy_summary(map.recruitment_policy(work_order_faction))]."

/// Returns the posts pinned to the board, Start Here ones first, oldest first within each.
/obj/structure/noticeboard/proc/noticeboard_posts()
	var/list/start = list()
	var/list/rest = list()
	for (var/obj/item/I in contents)
		if (I.loc != src || !noticeboard_accepts(I))
			continue
		if (I.board_start_here && work_order_faction)
			start += I
		else
			rest += I
	return list(start, rest)

/// Reads the board's open work orders for anyone standing at it, without exposing escrow.
/obj/structure/noticeboard/proc/work_orders_public(mob/living/human/H)
	if (!work_order_faction || !work_orders_local(H))
		return null
	var/list/rows = list()
	for (var/obj/item/faction_work_order/O in contents)
		if (O.order_id > 0 && O.remaining > 0 && !QDELETED(O))
			rows += list(list("id" = O.order_id, "item" = O.commodity, "remaining" = O.remaining, "pay" = O.unit_pay, "coin" = O.denomination, "urgent" = O.urgent, "kind" = faction_work_order_kind(O), "stockpile" = O.stockpile_name, "posted_tick" = O.posted_tick))
	return rows

#undef NOTICEBOARD_VISITS_MAX
