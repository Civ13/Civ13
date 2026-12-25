// ============================================================
// Sealed storeys: diving a hull with decks above and below her main deck
// (phase 1 of the multi-storey submarine plan)
// ------------------------------------------------------------
// Her decks are storeys of her own tiles (hull_storeys.dm, below_deck.dm), so
// they ride down and up with her when she dives (hull_diving.dm) like
// anything else on her deck. Each storey is mapped into rooms the same way
// her main deck is (hull_pressure.dm):
//
// - Above her main deck, a storey's floor must be plated with steel (or be
//   the top of a concrete roof). Plated planking is also the ceiling of the
//   storey under it, so plating her upper deck seals her main deck's
//   ceiling. A storey with none over it needs a plated deckhead too. Stand on
//   the storey and use two sheets of steel on its planking: the floor first,
//   then the deckhead.
// - Below her main deck, her hull is the floor and the sides; the ceiling is
//   her main deck's steel plating, or the plated floor of the storey above.
// - Rooms are parted by bulkheads and watertight doors built on that storey
//   (its fittings, storey_fittings.dm), or by its own steel walls. A room on
//   a storey above her main deck is only sealed when walled in all round: an
//   edge open to the air leaves it open. A ladder or hatch joins the rooms
//   it climbs between into one, unless it is a watertight hatch or scuttle
//   dogged shut.
// - Each person breathes the room of the storey they stand on.
// - To dive, her main deck and every storey under it must be sealed. A room
//   above her main deck need not be: one that is not sealed is
//   free-flooding, open to the sea while she is down, like the casing of a
//   real submarine. Its floor must still be plated, as the ceiling under it.
//
// The storey system has no cap: she may have as many storeys as she is
// built with, and each is sealed and mapped the same way.
// ============================================================

#define SUB_STOREY_PLATE_SHEETS 2
#define SUB_STOREY_PLATE_TIME (6 SECONDS)
#define SUB_STOREY_LID_TIME (2 SECONDS)

/obj/structure/loft
	// Steel plating laid on this storey's planking: it holds pressure, and is
	// the sealed ceiling of the storey under it.
	var/pressure_tight = FALSE
	// The deckhead over this storey's planking is plated: the sealed ceiling
	// of a storey with no storey above it.
	var/overhead_sealed = FALSE

// A hold's floor and bulkheads are steel already.
/obj/structure/loft/below_deck/hold
	pressure_tight = TRUE

/obj/structure/loft/below_deck/bulkhead
	pressure_tight = TRUE

/// Returns a name for storey of a ship: her main deck, upper deck, a deck below.
/proc/sub_storey_name(storey)
	switch (storey)
		if (0)
			return "main deck"
		if (1)
			return "upper deck"
		if (2)
			return "second deck"
		if (-1)
			return "deck below"
	if (storey > 0)
		return "deck [storey] above her main deck"
	return "deck [-storey] below her main deck"

/// Returns the floor piece (not a wall) of storey on T, else any piece of that storey, or null.
/proc/storey_deck_piece(turf/T, storey)
	if (!T)
		return null
	var/obj/structure/loft/any = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey || istype(L, /obj/structure/loft/sea_water))
			continue
		if (!L.blocks)
			return L
		any = L
	return any

/// Returns 2 for a steel wall piece of storey on T, 1 for a bulkhead or shut watertight door built on that storey, else 0.
/proc/storey_pressure_wall(turf/T, storey)
	if (!T)
		return 0
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == storey && L.blocks && L.pressure_tight)
			return 2
	return hull_pressure_barrier(T, storey) ? 1 : 0

/// Returns TRUE when storey on T has a sealed ceiling: plated planking of the storey above, or its own plated deckhead.
/proc/storey_ceiling_sealed(turf/T, storey)
	if (!T)
		return FALSE
	if (storey == -1)
		// Her main deck's steel plating.
		var/obj/covers/steelplating/F = locate() in T
		return F && !QDELETED(F) && F.loc == T && F.health >= F.maxhealth * 0.75 && !istype(F, /obj/covers/steelplating/hold/breach)
	var/obj/structure/loft/up = storey_deck_piece(T, storey + 1)
	if (up && storey_floor_plated(up))
		return TRUE
	if (storey == 0 || up)
		return FALSE
	var/obj/structure/loft/here = storey_deck_piece(T, storey)
	return here && here.overhead_sealed ? TRUE : FALSE

/// Returns TRUE when storey piece F is plated, or is her upper deck on a concrete roof.
/proc/storey_floor_plated(obj/structure/loft/F)
	if (F.pressure_tight)
		return TRUE
	if (F.storey != 1 || F.blocks)
		return FALSE
	for (var/obj/roof/concrete/R in F.loc)
		if (!QDELETED(R))
			return TRUE
	return FALSE

/// Returns TRUE when storey (not her main deck) on T has a sealed floor and ceiling.
/proc/storey_pressure_shell(turf/T, storey)
	var/obj/structure/loft/F = storey_deck_piece(T, storey)
	if (!F)
		return FALSE
	// Below her deck her hull is the floor.
	if (storey > 0 && !storey_floor_plated(F))
		return FALSE
	return storey_ceiling_sealed(T, storey)

/// Maps the sealed rooms of every storey on her deck tiles main, joined through ladders and hatches.
/datum/hull_ledger/proc/pressure_scan_storeys(list/main)
	storey_segs = list()
	storey_seg_of = list()
	var/list/index = list()
	var/list/levels = list("0" = 0)
	for (var/i = 1, i <= main.len, i++)
		var/turf/T = main[i]
		if (!T)
			continue
		index[T] = i
		// Open water a sea creature left on her tile is not one of her decks.
		for (var/obj/structure/loft/L in T)
			if (!QDELETED(L) && !istype(L, /obj/structure/loft/sea_water))
				levels["[L.storey]"] = L.storey
	var/list/nodes = list()
	var/list/shell = list()
	var/list/walls = list()
	var/list/wet = list()
	var/split = depth_disabled && bays_split()
	for (var/level in levels)
		var/s = levels[level]
		for (var/turf/T in index)
			if (s && !sea_hull_deck_loft(T, s))
				continue
			var/key = pressure_key(T, s)
			if (!key)
				continue
			nodes[key] = list(T, s)
			if (s)
				var/wall = storey_pressure_wall(T, s)
				walls[key] = wall
				shell[key] = wall == 2 || storey_pressure_shell(T, s)
			else
				walls[key] = hull_pressure_barrier(T)
				shell[key] = hull_pressure_shell(T)
			// Water fills her from the bottom: her deck and what is under it.
			if (s <= 0 && depth_disabled && hull_depth_underwater(T))
				var/bay = split ? cell_bay[index[T]] : (bay_water.len ? 1 : 0)
				var/cap = bay ? bay_capacity(bay) : 0
				wet[key] = cap <= 0 || (split ? (bay_water[bay] >= cap * 0.98) : (water >= cap * 0.98))
	// Ladders and hatches join the rooms they climb between.
	var/list/links = list()
	for (var/turf/T in index)
		for (var/obj/structure/loft_stairs/St in T) // any storey: the stairs join two storeys, checked in the loop
			// A watertight hatch shut and dogged parts the rooms it would join.
			if (QDELETED(St) || St.lid_shut)
				continue
			var/turf/top = St.top_turf()
			var/a = pressure_key(T, St.from_storey)
			var/b = index[top] ? pressure_key(top, St.storey) : null
			if (!a || !b || !nodes[a] || !nodes[b] || walls[a] || walls[b])
				continue
			LAZYADD(links[a], b)
			LAZYADD(links[b], a)
	var/list/visited = list()
	for (var/seed in nodes)
		if (visited[seed] || walls[seed])
			continue
		var/list/open = list(seed)
		var/list/keys = list()
		var/intact = TRUE
		visited[seed] = TRUE
		for (var/i = 1, i <= open.len, i++)
			var/key = open[i]
			var/list/node = nodes[key]
			var/turf/T = node[1]
			var/s = node[2]
			keys += key
			if (!shell[key] || wet[key])
				intact = FALSE
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				var/nkey = (N && index[N]) ? pressure_key(N, s) : null
				if (!nkey || !nodes[nkey])
					if (s < 0)
						// Under her deck, her hull closes the space in.
						continue
					// A docking collar on that deck seals the edge (hull_docking.dm).
					if (!pressure_docked_edge(T, N, s))
						intact = FALSE
					continue
				if (walls[nkey])
					if (!shell[nkey])
						intact = FALSE
					continue
				if (!visited[nkey])
					visited[nkey] = TRUE
					open += nkey
			for (var/nkey in links[key])
				if (!visited[nkey])
					visited[nkey] = TRUE
					open += nkey
		if (intact)
			for (var/key in keys)
				pressure_rooms[key] = keys
		else
			for (var/key in keys)
				pressure_open += list(nodes[key])
		// The room's floor on each storey above her deck holds water of its own (sub_storey_water.dm).
		var/list/by_storey = null
		for (var/key in keys)
			var/list/node = nodes[key]
			if (node[2] > 0)
				LAZYINITLIST(by_storey)
				LAZYADD(by_storey["[node[2]]"], key)
		for (var/level in by_storey)
			storey_segs += list(list(by_storey[level], text2num(level), intact))
			for (var/key in by_storey[level])
				storey_seg_of[key] = storey_segs.len
	storey_links = links
	storey_nodes = nodes
	storey_wet = wet

/// Returns the first spot of her (list(turf, storey)) on her main deck or under it outside a sealed room, or null when they are all sealed. With free_flooding, the rooms above her main deck count too.
/datum/hull_ledger/proc/unsealed_spot(free_flooding = FALSE)
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return null
	pressure_scan()
	if (!pressure_open)
		var/list/main = B.cells()
		return main.len ? list(main[1], 0) : null
	for (var/list/spot in pressure_open)
		if (free_flooding || spot[2] <= 0)
			return spot
	return null

/// Returns a text naming where spot (list(turf, storey)) is on her.
/proc/sub_storey_spot_text(list/spot)
	var/turf/T = spot[1]
	return "[T.x],[T.y] on her [sub_storey_name(spot[2])]"

// ---------------------------------------------------------------- plating

// A sea crossing (ship_crossing.dm) carries the plating as flags on the piece's
// entry: 1 planking or wall, 2 deckhead.
/// Returns the plating flags of storey piece L for a crossing record.
/proc/sub_storey_plating_flags(obj/structure/loft/L)
	. = 0
	if (L.pressure_tight && L.pressure_tight != initial(L.pressure_tight))
		. |= 1
	if (L.overhead_sealed)
		. |= 2

/// Puts back on storey piece L the plating flags from a crossing record.
/proc/sub_storey_plating_restore(obj/structure/loft/L, flags)
	if (flags & 1)
		L.pressure_tight = TRUE
	if (flags & 2)
		L.overhead_sealed = TRUE

/obj/structure/loft/examine(mob/user)
	. = ..()
	storey_water_examine(user)
	// A cable or pipe in a storey wall's chase (multiz/storey_wall_services.dm).
	storey_wall_service_examine(user)
	if (!hull_storey_hull_at(get_turf(src)))
		return
	if (blocks)
		to_chat(user, SPAN_NOTICE(pressure_tight ? "It is a steel wall: it holds pressure." : "It is not steel: it would not hold pressure under water."))
		return
	if (storey > 0)
		to_chat(user, SPAN_NOTICE(pressure_tight ? "The planking is plated with steel." : "The planking is bare wood: plate it with steel to hold pressure."))
	if (storey > 0 && !storey_deck_piece(get_turf(src), storey + 1))
		to_chat(user, SPAN_NOTICE(overhead_sealed ? "The deckhead overhead is plated." : "Nothing is plated overhead."))

/obj/structure/loft/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/steel) && ishuman(user) && hull_storey_hull_at(get_turf(src)))
		sub_storey_plate(W, user)
		return TRUE
	// A carpet or tiles over land storey boards come up first (multiz/storey_floor_finish.dm).
	if (storey_floor_finish_attack(W, user))
		return TRUE
	// Chases for cables and pipes in a storey wall (multiz/storey_wall_services.dm).
	if (storey_wall_service_attack(W, user))
		return TRUE
	return ..()

/// Returns what plating user would lay on this piece next ("floor", "overhead" or "wall"), or a refusal text prefixed with "!".
/obj/structure/loft/proc/sub_storey_plate_job(mob/user)
	if (!user.loft_floor || user.loft_floor.storey != storey)
		return "!Stand on this deck to plate it."
	if (blocks)
		return pressure_tight ? "!This wall is steel already." : "wall"
	if (storey > 0 && !pressure_tight)
		return "floor"
	if (storey < 0 && !pressure_tight)
		// The floor of a deck below is what the deck under it has overhead.
		if (storey_deck_piece(get_turf(src), storey - 1))
			return "floor"
	if (storey_deck_piece(get_turf(src), storey + 1))
		return storey > 0 || pressure_tight ? "!It is plated. The deck above is this deck's ceiling: plate that from up there." : "!The deck above is this deck's ceiling."
	if (storey < 0)
		return "!Her main deck is the ceiling here."
	return overhead_sealed ? "!The floor and deckhead here are plated already." : "overhead"

/// Plates this storey piece with steel sheets S for user, if the job allows.
/obj/structure/loft/proc/sub_storey_plate(obj/item/stack/material/steel/S, mob/living/human/user)
	var/job = sub_storey_plate_job(user)
	if (copytext(job, 1, 2) == "!")
		to_chat(user, SPAN_WARNING(copytext(job, 2)))
		return
	if (S.amount < SUB_STOREY_PLATE_SHEETS)
		to_chat(user, SPAN_WARNING("You need [SUB_STOREY_PLATE_SHEETS] sheets of steel to plate that."))
		return
	var/what = job == "overhead" ? "the deckhead overhead" : (job == "wall" ? "the wall" : "the planking")
	user.visible_message(SPAN_NOTICE("[user] starts plating [what] with steel."), SPAN_NOTICE("You start plating [what] with steel."))
	if (!do_after(user, SUB_STOREY_PLATE_TIME, src) || QDELETED(src) || QDELETED(S) || S.amount < SUB_STOREY_PLATE_SHEETS)
		return
	if (sub_storey_plate_job(user) != job)
		return
	S.use(SUB_STOREY_PLATE_SHEETS)
	if (job == "overhead")
		overhead_sealed = TRUE
	else
		pressure_tight = TRUE
	to_chat(user, SPAN_NOTICE("You finish plating [what]."))
	hull_pressure_changed(get_turf(src))

// ---------------------------------------------------------------- watertight hatches

// A hatch or scuttle between storeys with a steel lid. Shut and dogged it
// parts the rooms above and below it (pressure_scan_storeys): air in one does
// not reach the other, and nobody climbs through it. Alt-click it from either
// end to shut or open it.

/obj/structure/loft_stairs
	// It has a lid that can be shut watertight.
	var/watertight = FALSE
	// Its lid is shut and dogged.
	var/lid_shut = FALSE

/obj/structure/loft_stairs/below_deck/hatch/watertight
	name = "watertight hatch"
	desc = "A steel hatch in the deck with a ladder straight down, its lid dogged shut by a wheel. Stand on it and click it to climb; alt-click it to shut or open it."
	icon = 'icons/obj/sub_fittings.dmi'
	icon_state = "wt_hatch"
	view_icon = 'icons/obj/sub_fittings.dmi'
	view_state = "wt_hatch_below"
	watertight = TRUE

/obj/structure/loft_stairs/below_deck/hatch/watertight/climb_refusal(mob/living/human/H)
	return lid_shut ? "The hatch is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/below_deck/hatch/watertight/descent_refusal(mob/living/human/H)
	return lid_shut ? "The hatch is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/deck_ladder/watertight
	name = "watertight scuttle"
	desc = "A ladder up through a steel scuttle in the deck above, its lid dogged shut by a wheel. Alt-click it to shut or open it."
	icon = 'icons/obj/sub_fittings.dmi'
	icon_state = "wt_scuttle"
	watertight = TRUE

/obj/structure/loft_stairs/deck_ladder/watertight/climb_refusal(mob/living/human/H)
	return lid_shut ? "The scuttle is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/deck_ladder/watertight/descent_refusal(mob/living/human/H)
	return lid_shut ? "The scuttle is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/deck_ladder/upper/watertight
	name = "upper watertight scuttle"
	desc = "A ladder from her upper deck up through a steel scuttle, its lid dogged shut by a wheel. Alt-click it to shut or open it."
	icon = 'icons/obj/sub_fittings.dmi'
	icon_state = "wt_scuttle"
	watertight = TRUE

/obj/structure/loft_stairs/deck_ladder/upper/watertight/climb_refusal(mob/living/human/H)
	return lid_shut ? "The scuttle is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/deck_ladder/upper/watertight/descent_refusal(mob/living/human/H)
	return lid_shut ? "The scuttle is dogged shut. Alt-click it to open it." : ..()

/obj/structure/loft_stairs/examine(mob/user)
	. = ..()
	if (watertight)
		to_chat(user, SPAN_NOTICE(lid_shut ? "Its lid is dogged shut." : "Its lid stands open."))

/obj/structure/loft_stairs/AltClick(mob/user)
	if (!watertight || !ishuman(user))
		return ..()
	sub_storey_set_lid(!lid_shut, user)

/// Returns why user cannot work this lid from where they are, or null.
/obj/structure/loft_stairs/proc/sub_storey_lid_refusal(mob/living/human/user)
	if (!watertight)
		return "It has no lid."
	if (user.incapacitated() || user.restrained())
		return "You can't work the wheel like this."
	var/s = storey_of_own(user)
	var/turf/at = get_turf(user)
	// From its foot, beside it on its own storey, or from its top.
	if (s == from_storey && get_dist(at, src) <= 1)
		return null
	if (s == storey && get_dist(at, top_turf()) <= 1)
		return null
	return "You can't reach its wheel from here."

/// Shuts (shut TRUE) or opens this hatch's lid for user. Returns TRUE when it changed.
/obj/structure/loft_stairs/proc/sub_storey_set_lid(shut, mob/living/human/user = null)
	if (shut == lid_shut)
		return FALSE
	if (user)
		var/why = sub_storey_lid_refusal(user)
		if (why)
			to_chat(user, SPAN_WARNING(why))
			return FALSE
		if (!do_after(user, SUB_STOREY_LID_TIME, src) || QDELETED(src) || lid_shut == shut || sub_storey_lid_refusal(user))
			return FALSE
		user.visible_message(SPAN_NOTICE("[user] [shut ? "dogs [src] shut" : "opens [src]"]."), SPAN_NOTICE("You [shut ? "dog [src] shut" : "open [src]"]."))
	lid_shut = shut
	sub_storey_lid_icon()
	var/turf/T = get_turf(src)
	var/datum/hull_ledger/L = T ? hull_ledger_at(T) : null
	if (L)
		L.pressure_mapped_at = -1
	hull_pressure_changed(T)
	return TRUE

/// Draws this hatch's lid open or shut (from above, and from below for a deck hatch).
/obj/structure/loft_stairs/proc/sub_storey_lid_icon()
	if (!watertight)
		return
	var/base = istype(src, /obj/structure/loft_stairs/below_deck) ? "wt_hatch" : "wt_scuttle"
	icon_state = lid_shut ? "[base]_shut" : base
	var/obj/structure/loft_stairs/below_deck/B = src
	if (istype(B))
		B.view_state = lid_shut ? "wt_hatch_below_shut" : "wt_hatch_below"
		B.hatch_view_show()

/obj/structure/loft_stairs/after_load()
	..()
	sub_storey_lid_icon()

#undef SUB_STOREY_LID_TIME
#undef SUB_STOREY_PLATE_SHEETS
#undef SUB_STOREY_PLATE_TIME
