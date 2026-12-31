// ============================================================
// Building a ship's draught on the slipway (docs/ship-draught.md)
// ------------------------------------------------------------
// Use a ship's draught (ship_draught.dm) on an empty slipway post and the ship
// drawn on it is laid out on the berth in front of the post: her stern row on
// the tile before the post, her middle column on the post's line, her bow
// running the way the post faces. A ghost outline marks every tile to build.
//
// She is built piece by piece like the schooner, but each piece is one real
// thing on the berth: first her floors from stern to bow, then her fittings
// one kind at a time (helm, masts, benches, anchors, walls...). Each piece
// costs what building it by hand costs, and the floor or fitting appears as
// soon as it is paid for. Several shipwrights can work on her at once, each
// fitting the next piece in turn, and a worker keeps going while the stack in
// hand still pays for the next one.
//
// Her other decks are built last (below_deck.dm, built_body.dm): her hold is
// floored as a storey under her deck (what stands in it is a fitting of that
// storey and its ladders are deck hatches), her deck above is roofed over
// her hull with a floor on the level above, her second deck above is roofed
// over that, then what stands on those decks, then her ladders.
//
// The post keeps the draught as its design code (draught_code) beside the
// usual pieces_done and paid, so a half-built ship saves with the post. What
// is already built is ordinary floors and fittings that save on their own.
//
// When the last piece is fitted she is launched from the post: she slides
// down the ways along the post's facing until every tile of her floats on
// open water, carrying everyone aboard, and her tiller commissions her as a
// built hull under the name on her draught. The berth must have that water
// ahead of it before she is laid out.
// ============================================================

#define SLIPWAY_FLOOR_TIME 30 // ticks to lay one floor tile
#define SLIPWAY_FIT_TIME 50   // ticks to set one fitting
#define SLIPWAY_DRAUGHT_RUN 12 // tiles she may slide past her own length to float

// A ship's draught as a piece plan: one piece per floor tile, then one per
// fitting, then one per gunwale, then her other decks. order[i] is
// list(sheet key "x,y", "floor", the piece key or "gunwale"); a gunwale's
// entry adds its sheet direction. Her other decks are list(key, "hold"),
// list(key, "deck"), list(key, "top"), list(key, "storey", level) for any
// deck past those, list(key, "decked", level, piece) and
// list(key, "ladder", level) for a ladder standing on that level.
/datum/slipway_design/draught
	name = "ship"
	var/datum/ship_draught/draught
	var/list/order = list()
	var/list/floor_index = list() // sheet key -> piece index of its floor
	var/list/piece_index = list() // sheet key -> piece index of its fitting
	var/list/gunwale_index = list() // sheet key -> piece index of its last gunwale

/datum/slipway_design/draught/Destroy()
	if (draught)
		qdel(draught)
		draught = null
	return ..()

/datum/slipway_design/draught/progress_text(done, list/paid)
	var/list/next = next_piece(done)
	if (!next)
		return null
	var/list/stage = stages[next[1]]
	return "Building the [name] from her sheet: [done] of [total_pieces()] pieces fitted. Stage [next[1]] of [stages.len], [stage["name"]]: the next [stage["verb"]] ([next[2]] of [stage["pieces"]]) needs [piece_cost_text(still_needed(done, paid))]."

// The plan for building draught D. The plan keeps D.
/// Builds a slipway design from the ship draught D, listing its hull tiles from stern to bow.
/proc/slipway_draught_plan(datum/ship_draught/D)
	var/datum/slipway_design/draught/P = new
	P.name = D.name
	P.draught = D
	P.blurb = "[D.hull_tiles()] tiles of hull drawn on a ship sheet"
	var/list/B = D.extent()
	if (!B)
		return P
	// Her tiles from stern (the bottom of the sheet) to bow.
	var/list/keys = list()
	for (var/y = B[2], y <= B[4], y++)
		for (var/x = B[1], x <= B[3], x++)
			if (D.cell(x, y))
				keys += "[x],[y]"
	for (var/floor in ship_draught_floors())
		var/list/F = ship_draught_floors()[floor]
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[1] == floor)
				P.order += list(list(key, "floor"))
				P.floor_index[key] = P.order.len
				n++
		if (n)
			P.stages += list(list("name" = slipway_draught_plural(F["name"]), "pieces" = n, "cost" = F["cost"], "part" = "floor", "verb" = F["name"]))
	for (var/piece in ship_draught_pieces())
		var/list/F = ship_draught_pieces()[piece]
		if (F["ladder"])
			continue // stood up with the deck it climbs to
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[2] == piece)
				P.order += list(list(key, piece))
				P.piece_index[key] = P.order.len
				n++
		if (n)
			P.stages += list(list("name" = slipway_draught_plural(F["name"]), "pieces" = n, "cost" = F["cost"], "part" = "fitting", "verb" = F["name"]))
	// Last her gunwales along every open side (docs/ship-edges.md), stern to bow.
	var/list/sides = D.gunwale_sides()
	for (var/floor in list("w", "s"))
		var/n = 0
		for (var/key in keys)
			var/list/C = D.cells[key]
			if (C[1] != floor)
				continue
			for (var/list/side in sides)
				if (side[1] == key)
					P.order += list(list(key, "gunwale", side[2]))
					P.gunwale_index[key] = P.order.len
					n++
		if (n)
			var/what = floor == "s" ? "steel bulwark" : "wooden gunwale"
			var/list/cost = list()
			cost[floor == "s" ? "steel" : "wood"] = 2
			P.stages += list(list("name" = slipway_draught_plural(what), "pieces" = n, "cost" = cost, "part" = "gunwale", "verb" = what))
	// Her decks in the order the code lists them, each resting on one already
	// down: her hold and the decks under it, then her deck above and the decks
	// over it, each tile from stern to bow. Decks past her hold and her second
	// deck above are storeys like those a berth adds (hull_storey_upgrade.dm).
	var/list/deck_kind = list("-1" = "hold", "1" = "deck", "2" = "top")
	var/list/deck_stage = list("-1" = "Hold floors", "1" = "Deck above", "2" = "Second deck above")
	for (var/level in ship_draught_decks)
		var/list/deck = ship_draught_decks[level]
		var/n = 0
		for (var/key in keys)
			if (D.decks[level] && D.decks[level][key])
				P.order += list(deck_kind[level] ? list(key, deck_kind[level]) : list(key, "storey", text2num(level)))
				n++
		if (n)
			P.stages += list(list("name" = deck_stage[level] || capitalize(deck["name"]), "pieces" = n, "cost" = deck["cost"], "part" = "floor", "verb" = level == "-1" ? "hold floor" : "tile of [deck["name"]]"))
	// What stands on them, kind by kind; ladders last, once every deck they join is down.
	for (var/piece in ship_draught_pieces())
		var/list/F = ship_draught_pieces()[piece]
		if (!F["decks"] || F["ladder"])
			continue
		var/n = 0
		for (var/level in ship_draught_levels())
			var/list/L = D.decks["[level]"]
			if (!L)
				continue
			for (var/key in keys)
				var/list/T = L[key]
				if (T && T[1] == piece)
					P.order += list(list(key, "decked", level, piece))
					n++
		if (n)
			P.stages += list(list("name" = "[slipway_draught_plural(F["name"])] below and above", "pieces" = n, "cost" = F["cost"], "part" = "fitting", "verb" = F["name"]))
	// A ladder climbs from the deck it stands on to the one above it: lowest
	// first, so each deck it leaves is down.
	var/ladders = 0
	var/list/ladder_levels = ship_draught_levels()
	var/main = 1
	while (main <= ladder_levels.len && ladder_levels[main] < 0)
		main++
	ladder_levels.Insert(main, 0)
	for (var/level in ladder_levels)
		if (!ship_draught_decks["[level + 1]"] && level + 1 != 0)
			continue
		for (var/key in keys)
			var/list/xy = splittext(key, ",")
			var/list/T = D.deck_cell(level, text2num(xy[1]), text2num(xy[2]))
			if (T && (level ? T[1] : T[2]) == "X")
				P.order += list(list(key, "ladder", level))
				ladders++
	if (ladders)
		var/list/X = ship_draught_pieces()["X"]
		P.stages += list(list("name" = "Ladders", "pieces" = ladders, "cost" = X["cost"], "part" = "fitting", "verb" = "ladder"))
	return P

// "Rowing benches", "Killicks": a stage's name from what it builds.
/// Returns the capitalized plural of text, adding es after ch, sh or s and s otherwise.
/proc/slipway_draught_plural(text)
	var/end = copytext(text, -2)
	return capitalize(text) + ((end == "ch" || end == "sh" || copytext(text, -1) == "s") ? "es" : "s")

// An offset on the sheet (x across, y towards the bow) as it lies on the
// ground with her bow to heading.
/// Rotates the offset ox, oy to the given heading and returns it as a list.
/proc/slipway_draught_turn(ox, oy, heading)
	switch (heading)
		if (EAST)
			return list(oy, -ox)
		if (SOUTH)
			return list(-ox, -oy)
		if (WEST)
			return list(-oy, ox)
	return list(ox, oy)

// ---- The post ----

/obj/structure/slipway
	var/draught_code = ""           // the ship's draught being built, as its design code
	var/tmp/datum/slipway_design/draught/draught_cache
	var/tmp/list/working = list()   // shipwrights at work on her now

// The plan for the draught being built, made once per code.
/// Returns the plan decoded from the sheet laid on the slipway, using a cache.
/obj/structure/slipway/proc/draught_plan()
	if (!draught_code)
		return null
	if (draught_cache && draught_cache.draught && draught_cache.draught.to_code() == draught_code)
		return draught_cache
	if (draught_cache)
		qdel(draught_cache)
		draught_cache = null
	var/datum/ship_draught/D = ship_draught_from_code(draught_code)
	if (!D)
		return null
	draught_cache = slipway_draught_plan(D)
	return draught_cache

// The tile of the berth under sheet tile (x, y) of D, or null off the map.
/// Returns the berth turf for the sheet cell at x, y, turned to the slipway's direction.
/obj/structure/slipway/proc/draught_turf(datum/ship_draught/D, x, y)
	var/turf/front = get_step(src, dir)
	var/list/B = D.extent()
	if (!front || !B)
		return null
	var/list/R = slipway_draught_turn(x - round((B[1] + B[3]) / 2), y - B[2], dir)
	return locate(front.x + R[1], front.y + R[2], z)

// The berth for D: turf -> sheet key. Null when any tile is off the map.
/// Returns an assoc list of berth turfs to sheet cell keys for draught D, or null.
/obj/structure/slipway/proc/draught_berth(datum/ship_draught/D)
	. = list()
	for (var/key in D.cells)
		var/list/xy = splittext(key, ",")
		var/turf/T = draught_turf(D, text2num(xy[1]), text2num(xy[2]))
		if (!T)
			return null
		.[T] = key

// A piece's facing on the sheet as it stands on the berth.
/// Returns sheet_dir turned to match the slipway's direction.
/obj/structure/slipway/proc/draught_dir(sheet_dir)
	return (sheet_dir in cardinal) ? turn(sheet_dir, craft_turn_angle(NORTH, dir)) : dir

// Why draught D could not be laid out here, or null.
/// Returns why draught D cannot be laid on this slipway, or null when it can.
/obj/structure/slipway/proc/draught_refusal(datum/ship_draught/D)
	if (!isturf(loc))
		return "The slipway must stand on the ground."
	if (design)
		return "The [design] is already on the berth."
	if (!D)
		return "The sheet is blank."
	var/list/P = D.problems()
	if (P.len)
		return "The [D.name] cannot be built as drawn: [jointext(P, " ")]"
	var/list/berth = draught_berth(D)
	if (!berth)
		return "The [D.name] runs off the edge of the world [dir2text(dir)] of the slipway."
	for (var/turf/T in berth)
		if (!slipway_ground(T))
			return "The berth must be open ground, trench or water: [T.name] at [T.x],[T.y] is in the way."
		if (vessel_at(T))
			return "A ship lies on the berth."
		for (var/atom/movable/M in T) // any storey: a ship needs open sky over her berth
			if (M.loc != T || !M.simulated || isliving(M))
				continue
			if (istype(M, /obj/structure/slipway_frame))
				return "Another ship is being built across this berth."
			if (istype(M, /obj/covers))
				return "\The [M] at [T.x],[T.y] already floors part of the berth."
			if (M.density)
				return "\The [M] is in the way on the berth at [T.x],[T.y]."
	var/decks_refusal = draught_decks_refusal(D, berth)
	if (decks_refusal)
		return decks_refusal
	if (draught_landing(berth, draught_length(D)) < 0)
		return "There is no open water for the [D.name] within [draught_length(D) + SLIPWAY_DRAUGHT_RUN] tiles [dir2text(dir)] of the slipway. Face the slipway to the water with a wrench."
	return null

/// Lays draught D as the build on this slipway.
/obj/structure/slipway/proc/lay_draught(datum/ship_draught/D)
	draught_code = D.to_code()
	design = D.name
	update_icon()
	pieces_done = 0
	paid = list()
	update_frames()

// Using a ship's draught on an empty post lays her out on the berth.
/// Offers the sheet S to the slipway for H, laying it as a build when allowed.
/obj/structure/slipway/proc/offer_draught(mob/living/human/H, obj/item/ship_draught/S)
	if (!istype(H) || busy || !Adjacent(H))
		return
	if (S.sub_draught_kind())
		to_chat(H, SPAN_WARNING("A submarine is not built on a slipway: float her hull sections on the water and assemble her there."))
		return
	var/datum/ship_draught/D = S.draught()
	var/refusal = draught_refusal(D) || draught_research_refusal(D, H)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		if (D)
			qdel(D)
		return
	var/datum/slipway_design/draught/P = slipway_draught_plan(D)
	var/text = "Lay out the [D.name] on the berth? Her stern goes before the post and her bow runs [dir2text(dir)]. She takes [P.total_pieces()] pieces: [piece_cost_text(P.total_cost())] in all."
	qdel(P) // also deletes D
	if (WWinput(H, text, name, "No", list("Yes", "No")) != "Yes" || QDELETED(S) || S.loc != H || !Adjacent(H))
		return
	D = S.draught()
	refusal = draught_refusal(D) || draught_research_refusal(D, H)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		if (D)
			qdel(D)
		return
	pin_draught(H, D)
	qdel(D)

/// H lays draught D out on the berth, once nothing refuses it.
/obj/structure/slipway/proc/pin_draught(mob/living/human/H, datum/ship_draught/D)
	lay_draught(D)
	faction_plan_laid_by(src, draught_code, H) // faction_plans.dm
	log_game("[key_name(H)] laid out the ship sheet [D.name] ([D.hull_tiles()] tiles) on [src] at [x],[y],[z].")
	to_chat(H, SPAN_NOTICE("You pin the sheet to the post and mark the [D.name] out on the berth. [status_text()] Bring the materials to the post or to any marked tile; more hands build her faster."))

// Builds piece index i of the draught on the berth.
/// Returns the placement of piece i of plan P, or null when out of range.
/obj/structure/slipway/proc/draught_place(datum/slipway_design/draught/P, i)
	if (!P || i < 1 || i > P.order.len)
		return null
	var/list/entry = P.order[i]
	var/list/C = P.draught.cells[entry[1]]
	var/list/xy = splittext(entry[1], ",")
	var/turf/T = draught_turf(P.draught, text2num(xy[1]), text2num(xy[2]))
	if (!T)
		return null
	var/path
	if (entry[2] in list("hold", "deck", "top", "storey", "decked", "ladder"))
		. = draught_place_deck(P, entry, T)
		refresh_draught_tile(P, T, entry[1])
		return
	if (entry[2] == "gunwale")
		path = C[1] == "s" ? /obj/structure/railing/built/gunwale/bulwark : /obj/structure/railing/built/gunwale
		var/obj/structure/railing/R = new path(T)
		R.set_dir(draught_dir(entry[3]))
		refresh_draught_tile(P, T, entry[1])
		return R
	if (entry[2] == "floor")
		var/list/F = ship_draught_floors()[C[1]]
		path = F["path"]
	else
		var/list/F = ship_draught_pieces()[entry[2]]
		path = F["path"]
	var/atom/movable/M = new path(T)
	if (entry[2] != "floor")
		M.set_dir(draught_dir(C[3]))
		draught_fit_piece(M, ship_draught_pieces()[entry[2]])
	refresh_draught_tile(P, T, entry[1])
	return M

// An engine piece is built at the size its row names, as the engine maker
// would make it (engines.dm).
/// Sets engine E to cc cubic centimetres, scaling its power, fuel use and weight.
/proc/draught_size_engine(obj/structure/engine/internal/E, cc)
	if (!istype(E) || cc <= 0)
		return
	E.enginesize = cc
	var/per_litre = istype(E, /obj/structure/engine/internal/gasoline/efficient) ? 40 : 20
	E.weight = per_litre * (cc / 1000)
	E.maxpower = initial(E.maxpower) * (cc / 1000)
	E.fuelefficiency = initial(E.fuelefficiency) * (cc / 1000)
	E.name = "[cc]cc [initial(E.name)]"

// The research a draught's pieces wait on that H does not know, or null.
// Only pieces whose row names a "node" are checked: her engines and fuel
// tanks, and the later fittings a hand could not make without it either.
/// Returns why H cannot lay out draught D for want of research, or null.
/proc/draught_research_refusal(datum/ship_draught/D, mob/living/human/H)
	if (!D || !istype(H))
		return null
	var/list/seen = list()
	for (var/key in D.cells)
		var/list/C = D.cells[key]
		if (!C[2] || (C[2] in seen))
			continue
		seen += C[2]
		var/list/P = ship_draught_pieces()[C[2]]
		// Mode-only fittings are built only where the map turns them on (hull_gun.dm).
		if (P && P["mode"] && !map_part_family_on(P["mode"]))
			return "Her [P["name"]] is not built in this world."
		if (!P || !P["node"])
			continue
		if (!map || !research_node_known(H, P["node"]))
			var/datum/research_node/N = get_research_node(P["node"])
			return "Her [P["name"]] needs [N ? N.name : P["node"]] research."
	for (var/level in D.decks)
		var/list/L = D.decks[level]
		for (var/key in L)
			var/list/T = L[key]
			if (!T[1] || (T[1] in seen))
				continue
			seen += T[1]
			var/list/P2 = ship_draught_pieces()[T[1]]
			if (P2 && P2["mode"] && !map_part_family_on(P2["mode"]))
				return "Her [P2["name"]] is not built in this world."
			if (!P2 || !P2["node"])
				continue
			if (!map || !research_node_known(H, P2["node"]))
				var/datum/research_node/N2 = get_research_node(P2["node"])
				return "Her [P2["name"]] needs [N2 ? N2.name : P2["node"]] research."
	return null

// Builds one piece of her other decks over or under berth tile T.
/// Places the deck piece described by entry on turf T for plan P.
/obj/structure/slipway/proc/draught_place_deck(datum/slipway_design/draught/P, list/entry, turf/T)
	switch (entry[2])
		if ("hold")
			// Her hold is a storey under her deck (below_deck.dm).
			return below_deck_hold_lay(T)
		if ("deck", "top")
			// A roof over the deck below, its top this deck: a storey of her
			// own tiles (hull_storeys.dm).
			var/level = entry[2] == "top" ? 2 : 1
			if (loft_at(T, level) || (level == 2 && !loft_at(T, 1)))
				return null
			hull_storey_roof_build(T, level, /obj/roof/wood)
			return loft_at(T, level)
		if ("storey")
			// A deck past her hold or her second deck above (hull_storey_upgrade.dm).
			return hull_storey_lay_piece(T, entry[3])
		if ("decked")
			var/level = entry[3]
			// A piece on another deck stands on her deck tile, a fitting of that storey.
			var/turf/L = T
			var/list/xy = splittext(entry[1], ",")
			var/list/C = P.draught.deck_cell(level, text2num(xy[1]), text2num(xy[2]))
			var/list/F = ship_draught_pieces()[entry[4]]
			if (!L || !C || !F)
				return null
			var/path = F["path"]
			// A wall or floor on another deck is that storey's own (hull_storeys.dm).
			if (level && ispath(path, /obj/covers))
				return hull_storey_cover_piece(L, level, path)
			var/atom/movable/M = new path(L)
			M.set_dir(draught_dir(C[2]))
			draught_fit_piece(M, F)
			if (level && istype(M, /obj/structure))
				var/obj/structure/S = M
				S.storey_fitting_put(level)
			else if (level && istype(M, /obj/item))
				var/obj/item/I = M
				I.loft_item_put_up(level)
			return M
		if ("ladder")
			// From her hold, a hatch in her deck; from her deck or upper deck,
			// a ladder up to the storey above (hull_storeys.dm).
			if (entry[3] == -1)
				return below_deck_hatch_fit(T)
			// Under her hold, a hatch in the deck above leads down to it.
			if (entry[3] < -1)
				return hull_storey_hatch_fit(T, entry[3])
			return hull_storey_ladder_fit(T, entry[3] + 1)
	return null

// Why her other decks cannot be built at this berth, or null. All her decks are
// storeys of her own tiles now (below_deck.dm, hull_storeys.dm), so none: the
// hook stays for kinds of berth that may refuse one.
/// Returns why the deck levels of draught D cannot be built on the berth, or null.
/obj/structure/slipway/proc/draught_decks_refusal(datum/ship_draught/D, list/berth)
	return null

// The engines piece index of plan P makes, each list(path, cc), for the
// machine parts its fitter brings (engines.dm). Empty for any other piece.
/// Returns the engines piece index of plan P makes.
/proc/draught_piece_engines(datum/slipway_design/draught/P, index)
	. = list()
	if (!P || index < 1 || index > P.order.len)
		return
	var/list/entry = P.order[index]
	var/list/F = null
	if (entry[2] == "decked")
		F = ship_draught_pieces()[entry[4]]
	else if (!(entry[2] in list("hold", "deck", "top", "storey", "ladder", "gunwale", "floor")))
		F = ship_draught_pieces()[entry[2]]
	if (F && F["cc"] && ispath(F["path"], /obj/structure/engine/internal))
		. += list(list(F["path"], F["cc"]))

// A shipwright brings materials to the berth: they fit the next piece and
// keep on while the stack in hand pays for the next. Others may work beside them.
/// Adds a piece from stack S by H toward the drawn plan. Returns TRUE when handled.
/obj/structure/slipway/proc/add_draught_piece(mob/living/human/H, obj/item/stack/S, atom/target)
	var/datum/slipway_design/draught/P = draught_plan()
	if (!P)
		return TRUE
	if (H in working)
		to_chat(H, SPAN_WARNING("You are already at work on the [P.name]."))
		return TRUE
	var/code = draught_code
	var/fitted = 0
	working += H
	while (TRUE)
		var/list/next = P.next_piece(pieces_done)
		if (!next)
			if (!fitted)
				to_chat(H, SPAN_NOTICE("The [P.name] is finished on the berth."))
			break
		var/key = piece_material(S)
		var/list/needed = still_needed()
		if (!key || !needed[key])
			to_chat(H, fitted ? SPAN_NOTICE(status_text()) : SPAN_WARNING("The next piece needs [piece_cost_text(needed)], not [S.name]."))
			break
		var/list/stage = P.stages[next[1]]
		// An engine takes metal machine parts from its fitter (engines.dm).
		var/list/engine_parts = engine_parts_total(draught_piece_engines(P, pieces_done + 1))
		var/parts_refusal = machine_parts_refusal(H, engine_parts)
		if (parts_refusal)
			to_chat(H, SPAN_WARNING(parts_refusal))
			break
		if (!fitted)
			to_chat(H, SPAN_NOTICE("You start work on the [stage["verb"]]..."))
		if (!do_after(H, yard_time(src, stage["part"] == "fitting" ? SLIPWAY_FIT_TIME : SLIPWAY_FLOOR_TIME), target || src) || QDELETED(src) || QDELETED(S) || draught_code != code || S.loc != H)
			break
		parts_refusal = machine_parts_refusal(H, engine_parts)
		if (parts_refusal)
			to_chat(H, SPAN_WARNING(parts_refusal))
			break
		var/before = pieces_done
		var/took = pay(S, H)
		if (!took)
			break
		if (pieces_done > before && length(engine_parts))
			take_machine_parts(H, engine_parts)
		if (pieces_done == before)
			to_chat(H, SPAN_NOTICE("You set out [took] [key] for the next piece; it still needs [piece_cost_text(still_needed())]."))
			break
		fitted += pieces_done - before
	working -= H
	if (fitted)
		log_game("[key_name(H)] fitted [fitted] piece\s of the [P.name] at [x],[y],[z] ([pieces_done]/[P.total_pieces()]).")
		H.visible_message(SPAN_NOTICE("[H] works on the [P.name]."), SPAN_NOTICE("You fit [fitted] piece\s. [status_text()]"))
	return TRUE

// ---- The launch ----

// Her length from stern to bow, in tiles.
/// Returns the length of draught D from stern to bow in tiles, or 0 when it is empty.
/proc/draught_length(datum/ship_draught/D)
	var/list/B = D.extent()
	return B ? B[4] - B[2] + 1 : 0

// One tile along the ways: list(dx, dy).
/// Returns the x, y step along the ways in the slipway's direction.
/obj/structure/slipway/proc/ways_step()
	switch (dir)
		if (EAST)
			return list(1, 0)
		if (WEST)
			return list(-1, 0)
		if (SOUTH)
			return list(0, -1)
	return list(0, 1)

// The slide, in tiles, that puts every tile of the berth on open water with
// nothing in the way and no other floor alongside; -1 when there is none.
/// Returns how far the hull must run down the ways to land in open water, or a negative value.
/obj/structure/slipway/proc/draught_landing(list/berth, length)
	var/list/W = ways_step()
	var/list/hull = list()
	for (var/turf/T in berth)
		hull[T] = TRUE
	for (var/k = 1, k <= length + SLIPWAY_DRAUGHT_RUN, k++)
		var/list/dest = list()
		var/ok = TRUE
		for (var/turf/T in berth)
			var/turf/D = locate(T.x + W[1] * k, T.y + W[2] * k, z)
			if (!D || !istype(D, /turf/floor/beach/water))
				ok = FALSE
				break
			if (!hull[D] && (hull_floor_in(D) || vessel_at(D) || craft_at(D) || slipway_dense_in(D)))
				ok = FALSE
				break
			dest[D] = TRUE
		if (!ok)
			continue
		// She must float free, not joined to a jetty or another hull.
		for (var/turf/D in dest)
			for (var/d in cardinal)
				var/turf/N = get_step(D, d)
				if (N && !dest[N] && !hull[N] && hull_floor_in(N))
					ok = FALSE
			if (!ok)
				break
		if (ok)
			return k
	return -1

// TRUE when something solid stands on T.
/// Returns TRUE when turf T is dense or holds a dense simulated non-living object.
/proc/slipway_dense_in(turf/T)
	if (T.density)
		return TRUE
	for (var/atom/movable/M in T) // any storey: a building over the water is in the way, but not works under it
		if (M.loc == T && M.simulated && M.density && !isliving(M) && !storey_in_open_water(M))
			return TRUE
	return FALSE

/// Returns TRUE when turf T contains a hull floor, vessel, or craft.
/proc/slipway_hull_in(turf/T)
	return hull_floor_in(T) || vessel_at(T) || craft_at(T)

/// Returns TRUE when turf T contains a dense obstruction, an unflooded trench, or a hull.
/proc/slipway_launch_blocked(turf/T)
	return slipway_dense_in(T) || (istype(T, /turf/floor/trench) && !istype(T, /turf/floor/trench/flooded)) || slipway_hull_in(T)

// Launches the finished draught. Returns her tiller, or the reason she stayed.
/// Launches the finished drawn ship. Returns an error string when it cannot.
/obj/structure/slipway/proc/launch_draught()
	var/datum/slipway_design/draught/P = draught_plan()
	if (!P)
		return "No ship is being built here."
	if (!finished())
		return "The [P.name] is not finished: [status_text()]"
	var/hull_name = P.name
	var/list/berth = draught_berth(P.draught)
	if (!berth)
		return "The berth runs off the edge of the world."
	var/list/hull = list()
	for (var/turf/T in berth)
		if (istype(T, /turf/floor/trench) && !istype(T, /turf/floor/trench/flooded))
			return "The dry dock is not flooded: open it to the water first."
		if (hull_floor_in(T))
			hull += T
	var/list/helms = P.draught.helms()
	var/list/xy = splittext(helms[1], ",")
	var/turf/helm_at = draught_turf(P.draught, text2num(xy[1]), text2num(xy[2]))
	var/obj/structure/hull_tiller/tiller = locate() in helm_at // any storey: her helm is on her deck, not the slipway
	if (!tiller || !(helm_at in hull))
		var/list/helm_cell = P.draught.cell(text2num(xy[1]), text2num(xy[2]))
		return "Her helm is gone: set her [helm_cell[2] == "O" ? "steering oar" : "tiller"] back on its floor where the sheet shows it."
	var/k = draught_landing(berth, draught_length(P.draught))
	if (k < 0)
		return "There is no open water for her within [draught_length(P.draught) + SLIPWAY_DRAUGHT_RUN] tiles [dir2text(dir)] of the slipway."
	// The ways: every tile she slides over must be clear.
	var/list/W = ways_step()
	for (var/step = 1, step < k, step++)
		for (var/turf/T in hull)
			var/turf/D = locate(T.x + W[1] * step, T.y + W[2] * step, z)
			if (!D || (D in berth))
				continue
			if (slipway_launch_blocked(D))
				return "[capitalize(D.name)] at [D.x],[D.y] is in the way down the ways."
	// Each engine takes the fuel tank drawn beside it (ship_fittings.dm).
	couple_draught_tanks(P.draught)
	// She slides as one hull, everyone aboard with her (craft/built_body.dm).
	var/datum/craft_body/built/B = new
	B.hull_name = hull_name
	B.adopt(hull, helm_at, dir)
	var/list/box = B.box(B.offsets)
	B.slide_time = glide_dock_time(k)
	var/moved = B.move_to(B.px + box[1] + W[1] * k, B.py + box[2] + W[2] * k, dir)
	B.slide_time = 0
	if (!moved)
		B.set_afloat(FALSE)
		return "The launch failed: [B.last_refusal]."
	faction_plan_finished_at(src, draught_code)
	design = null
	update_icon()
	draught_code = ""
	pieces_done = 0
	paid = list()
	clear_frames()
	helm_at = get_turf(tiller)
	helm_at.visible_message(SPAN_NOTICE("The [hull_name] slides down the ways and into the water with a great splash!"))
	var/problem = tiller.commission(hull_name, dir)
	if (problem)
		log_game("Slipway: the [hull_name] launched at [helm_at.x],[helm_at.y],[helm_at.z] but was not commissioned: [problem]")
		return "She is afloat, but her tiller could not commission her: [problem]"
	return tiller

// ---- The outline on the berth ----

// Shows what is still to build on tile T (sheet key): the cradle where her
// floor goes, then a faint fitting where one is still to stand. No marker
// once the tile is built.
/// Rebuilds the frame marker and floor state of one berth tile for plan P.
/obj/structure/slipway/proc/refresh_draught_tile(datum/slipway_design/draught/P, turf/T, key)
	for (var/obj/structure/slipway_frame/F in T) // any storey: frames are picked by slipway
		if (F.slipway == src)
			F.slipway = null
			frames -= F
			qdel(F)
	var/list/C = P.draught.cells[key]
	var/floor_done = pieces_done >= P.floor_index[key]
	var/piece_done = !C[2] || pieces_done >= P.piece_index[key]
	var/sides_done = !P.gunwale_index[key] || pieces_done >= P.gunwale_index[key]
	if (floor_done && piece_done && sides_done)
		return
	var/obj/structure/slipway_frame/F = new(T)
	F.slipway = src
	frames += F
	var/list/piece = C[2] ? ship_draught_pieces()[C[2]] : null
	if (!floor_done)
		F.icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
		F.icon_state = "grid"
		F.alpha = 110
		F.name = "slipway cradle"
		F.desc = "Part of the [P.name] marked out on a slipway: her [ship_draught_floors()[C[1]]["name"]] goes here[piece ? ", with a [piece["name"]] on it" : ""]. Bring the materials here or to the slipway post."
		return
	if (piece_done)
		var/obj/G = C[1] == "s" ? /obj/structure/railing/built/gunwale/bulwark : /obj/structure/railing/built/gunwale
		F.icon = initial(G.icon)
		F.icon_state = initial(G.icon_state)
		F.alpha = 110
		F.name = "marked place for a [initial(G.name)]"
		F.desc = "The [P.name]'s sheet closes this edge of her deck with a [initial(G.name)]. Bring the materials here or to the slipway post."
		return
	var/obj/O = piece["path"]
	F.icon = initial(O.icon)
	F.icon_state = initial(O.icon_state)
	F.dir = draught_dir(C[3])
	F.alpha = 110
	F.name = "marked place for a [piece["name"]]"
	F.desc = "The [P.name]'s sheet puts a [piece["name"]] here. Bring the materials here or to the slipway post."

/// Rebuilds all frame markers for the drawn plan.
/obj/structure/slipway/proc/draught_frames()
	var/datum/slipway_design/draught/P = draught_plan()
	if (!P || !isturf(loc))
		return
	var/list/berth = draught_berth(P.draught)
	if (!berth)
		return
	for (var/turf/T in berth)
		refresh_draught_tile(P, T, berth[T])

#undef SLIPWAY_FLOOR_TIME
#undef SLIPWAY_FIT_TIME
#undef SLIPWAY_DRAUGHT_RUN
