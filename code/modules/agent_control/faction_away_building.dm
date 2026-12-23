// The building job of an away worker (faction_away_work.dm): they build what a
// plan's pegs ask for (build_markers.dm), when whoever pegged it out shows the
// pegs to the faction. Who builds is set in faction_work_details.dm.
//
// They work as a player does: they fetch the material from a stockpile, stand
// on the tile, and make the piece by its ordinary recipe, with its research,
// skill, time and price. A log wall is raised log by log, notched and chinked;
// a concrete wall is laid brick by brick; a roof is built from the tile beside.
//
// Plans posted on the work board (faction_plans.dm) come first, in the board's
// order, and one that is paused or not yet approved is left alone. Within a plan
// the order is floors, walls, doors, stairs, roofs, loft floors, furniture, and
// then what stands on the lofts: loft walls, doors, stairs and furniture. A loft
// is boarded from the storey under it, where stairs lead up. What they cannot
// make now is passed over. Digging out a cellar, ladders, buttresses, pipes and
// track are left to players, and so are things that stand loose, such as
// stools. They never build the last way home shut.

#define AWAY_BUILD_TRIES 12
#define AWAY_BUILD_WAY_OUT 400 // tiles of a loft looked over for a way down
#define AWAY_BUILD_UNPOSTED 100 // the place of pegs no plan was posted for, after every plan on the board

/datum/agent_character/disconnect/away
	var/obj/item/stock // the material in hand or being fetched, for building
	var/obj/item/spare_stock // what is left of a stack while the roofing made from it is in use
	var/build_want // what the peg at work_spot asks for: "kind=label"
	var/next_build_look = 0
	var/list/build_recipes // recipes already looked up: "<result>|<stack type>" -> /datum/stack_recipe
	var/list/raised_walls // log walls raised today that are not notched and chinked yet
	var/built = 0

// --- What a peg asks for -----------------------------------------------------------------

/// When a kind of work comes in the order of building, or 0 for work left to players. storey is the peg's.
/proc/away_build_order(kind, storey = 0)
	switch (kind)
		if ("floor", "runway")
			return 1
		if ("wall", "window", "pillar")
			return storey ? 8 : 2
		if ("door")
			return storey ? 9 : 3
		if ("stairs", "loftstairs")
			return storey ? 10 : 4
		if ("roof")
			return 5
		if ("loftfloor")
			return 6
	return copytext(kind, 1, 11) == "furniture_" ? (storey ? 11 : 7) : 0

/// The storey a worker stands on to build a kind of work for a peg on storey: a loft floor is laid from below.
/proc/away_build_from(kind, storey)
	return kind == "loftfloor" ? storey - 1 : storey

/// The house plan row of a peg's want: its type, and whether it stands in the way. A wall drawn on a loft is a loft wall.
/proc/away_build_row(want, storey = 0)
	var/kind = build_marker_want_kind(want)
	if (kind == "loftfloor")
		return list("name" = "loft floor", "type" = /obj/structure/loft/built)
	if (kind == "loftstairs")
		return list("name" = "loft stairs", "type" = /obj/structure/loft_stairs/built)
	if (storey && kind == "wall")
		var/masonry = build_marker_want_label(want) != "timber wall"
		return list("name" = "loft wall", "kind" = "wall", "solid" = TRUE, "type" = masonry ? /obj/structure/loft/wall/built/stone : /obj/structure/loft/wall/built)
	if (copytext(kind, 1, 11) == "furniture_")
		return house_plan_furniture()[copytext(kind, 11)]
	if (kind == "runway")
		return list("name" = "runway tile", "type" = /obj/covers/roads/modern/runway)
	var/label = build_marker_want_label(want)
	var/list/table = kind == "floor" ? house_plan_floors() : (kind == "roof" ? house_plan_roofs() : house_plan_pieces())
	for (var/key in table)
		var/list/row = table[key]
		if (row["name"] == label && (!row["kind"] || row["kind"] == kind))
			return row
	return null

/// What a worker can build of M now: a floor before anything on it, then the piece, then a roof and furniture.
/proc/away_build_wants(obj/effect/build_marker/M)
	. = list()
	var/first = INFINITY
	for (var/want in M.want_list())
		var/kind = build_marker_want_kind(want)
		if (kind == "dig" || kind == "shaft")
			return list() // the ground itself is not ready
		var/order = away_build_order(kind, M.storey)
		if (!order || build_marker_built(kind, M.loc, M.storey))
			continue
		.[want] = order
		first = min(first, order)
	if (first < 5 || M.storey)
		for (var/want in .)
			if (.[want] != first)
				. -= want

/// The type to craft for a plan's row: a log wall starts with its sill log.
/proc/away_build_result(list/row)
	return row["type"] == /obj/covers/wood_wall/log ? /obj/covers/wood_wall/log_build : row["type"]

/// Material type -> units it takes to make result, by H's own recipe list.
/proc/away_build_materials(mob/living/human/H, result)
	var/static/list/found
	if (!found)
		found = list()
	var/catalog = crafting_catalog_key(H)
	var/key = "[catalog]|[result]"
	if (!found[key])
		var/list/materials = list()
		for (var/list/line in craftlist_lists[catalog])
			if (line.len >= 4 && line[3] == "[result]")
				var/units = text2num(line[4])
				materials[line[1]] = materials[line[1]] ? min(materials[line[1]], units) : units
		found[key] = materials
	return found[key]

/// The roofing item that builds roof_type, or null.
/proc/away_roofing_for(roof_type)
	for (var/path in typesof(/obj/item/weapon/roofbuilder))
		var/obj/item/weapon/roofbuilder/R = path
		if (initial(R.target_type) == roof_type)
			return path
	return null

/// The half-built wall on T, or null.
/proc/away_half_built(turf/T)
	for (var/obj/covers/C in T)
		if (C.incomplete && C.wall && !QDELETED(C))
			return C
	return null

// --- Material -------------------------------------------------------------------------------

/// The worker's recipe for result from the stack S, or null when they cannot make one from it now.
/datum/agent_character/disconnect/away/proc/build_recipe(obj/item/stack/material/S, result)
	var/mob/living/human/H = body
	if (!istype(S) || !S.material)
		return null
	var/units = away_build_materials(H, result)["[S.material.type]/"]
	if (!units || S.amount < units || !crafting_recipe_allowed(H, "[result]"))
		return null
	var/key = "[result]|[S.type]"
	var/datum/stack_recipe/known = build_recipes?[key]
	if (known)
		return S.recipe_makeable_now(H, known) ? known : null
	agent_refresh_recipes(S, H)
	for (var/entry in S.recipes)
		var/datum/stack_recipe_list/group = entry
		for (var/datum/stack_recipe/R in (istype(group) ? group.recipes : list(entry)))
			if (R.result_type == result && S.recipe_makeable_now(H, R))
				LAZYINITLIST(build_recipes)
				build_recipes[key] = R
				return R
	return null

/// TRUE when I is material for want on storey of T now.
/datum/agent_character/disconnect/away/proc/stock_fits(obj/item/I, want, turf/T, storey = 0)
	var/list/row = away_build_row(want, storey)
	if (!row || QDELETED(I) || has_failed(I))
		return FALSE
	var/result = away_build_result(row)
	if (ispath(result, /obj/roof))
		var/obj/item/weapon/roofbuilder/R = I
		if (istype(R))
			return R.target_type == result && !R.done
		return !!build_recipe(I, away_roofing_for(result))
	var/obj/covers/half = storey ? null : away_half_built(T)
	if (istype(half, /obj/covers/wood_wall/log_build))
		return istype(I, /obj/item/stack/material/wood)
	if (result == /obj/covers/cement_wall)
		return istype(I, /obj/item/weapon/clay/advclaybricks/fired/cement) && (!half || istype(half, /obj/covers/cement_wall/incomplete))
	return !half && !!build_recipe(I, result)

/// Material for want on storey of T: in hand, else the nearest in a stockpile.
/datum/agent_character/disconnect/away/proc/find_stock(want, turf/T, storey = 0)
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (stock_fits(I, want, T, storey))
			return I
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		var/dist = away_dist(I, H)
		if (dist < best && !claimed(I) && stock_fits(I, want, T, storey))
			best = dist
			. = I

// --- Finding work -----------------------------------------------------------------------------

/// Finds the next piece to build, or a raised log wall to finish. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_building()
	var/mob/living/human/H = body
	SET_WEAK(work_spot, null)
	build_want = null
	var/list/scores = list()
	var/list/places = list() // set_id -> its plan's place on the work board
	for (var/obj/effect/build_marker/M in build_marker_registry())
		if (M.share_civ != H.civilization || M.storey < 0 || M.z != H.z || QDELETED(M) || has_failed(M) || !within_leash(M))
			continue
		if (!(M.set_id in places))
			var/rank = map.faction_plan_rank(H.civilization, M.set_id)
			places[M.set_id] = isnull(rank) ? AWAY_BUILD_UNPOSTED : rank
		var/place = places[M.set_id]
		if (!place)
			continue
		var/list/wants = away_build_wants(M)
		for (var/want in wants)
			scores[list(M, want)] = place * 100000 + wants[want] * 1000 + get_dist(M, H)
	var/list/short = list() // wants with no material to hand
	var/tries = AWAY_BUILD_TRIES
	var/tried_set
	while (scores.len)
		var/list/pick
		var/best = INFINITY
		for (var/list/site in scores)
			if (scores[site] < best)
				best = scores[site]
				pick = site
		scores -= list(pick)
		var/obj/effect/build_marker/M = pick[1]
		var/want = pick[2]
		if (M.set_id != tried_set) // a plan nobody can work on now does not hold up the next
			tried_set = M.set_id
			tries = AWAY_BUILD_TRIES
		if (tries <= 0)
			continue
		var/half = M.storey ? "up" : !!away_half_built(M.loc)
		if (short["[want]|[half]"])
			continue
		if (!find_stock(want, M.loc, M.storey))
			short["[want]|[half]"] = TRUE
			continue
		tries--
		if (!site_open(M) || !build_site_ready(M.loc, want, M.storey))
			continue
		SET_WEAK(work_spot, M)
		build_want = want
		task = "build"
		return TRUE
	return find_finishing()

/// TRUE when want can go up on storey of T: somewhere to stand, and for a roof or a loft floor something to hold it.
/datum/agent_character/disconnect/away/proc/build_site_ready(turf/T, want, storey = 0)
	var/kind = build_marker_want_kind(want)
	if (kind == "roof" && building_roof_error(T, body))
		return FALSE
	if (kind == "loftfloor" && (!(locate(/obj/roof) in T) || !storey_floor_reachable(T, storey, storey - 1) || storey_support_error(T, storey)))
		return FALSE
	if (kind == "stairs" && storey) // drawn as steps to a further loft: that takes "loftstairs"
		return FALSE
	return length(build_stands(T, want, storey)) > 0

/// The tiles to stand on to build want on storey of T.
/datum/agent_character/disconnect/away/proc/build_stands(turf/T, want, storey = 0)
	var/from = away_build_from(build_marker_want_kind(want), storey)
	if (storey)
		return stands_on(T, from) || route_step_safe(T, from) ? list(T) : list()
	if (stands_on(T) && build_marker_want_kind(want) != "roof")
		return list(T)
	if (build_marker_want_kind(want) == "roof")
		return roof_stands(T)
	if (away_half_built(T))
		return fireside_tiles(T)
	return route_step_safe(T) && !tile_build_refusal(T, away_build_result(away_build_row(want)), body) ? list(T) : list()

/// The tiles beside T to build its roof from, nearest first. An open doorway will do.
/datum/agent_character/disconnect/away/proc/roof_stands(turf/T)
	. = fireside_tiles(T)
	for (var/direction in cardinal)
		var/turf/N = get_step(T, direction)
		if (N && !(N in .) && route_step_safe(N) && storey_locate_at(/obj/structure/simple_door, N, 0) && storey_route_ground_step(body, T, N))
			. += N

/// TRUE when a route from one tile to another keeps off avoid.
/datum/agent_character/disconnect/away/proc/route_past(turf/from, turf/goal, turf/avoid)
	if (from == goal)
		return TRUE
	var/list/path = click_route_plan(body, from, goal, avoid = avoid)
	return islist(path) && !(avoid in path)

/// TRUE when, with T built shut, the worker can get home and from there still out to a stockpile.
/datum/agent_character/disconnect/away/proc/way_home_past(turf/T)
	var/mob/living/human/H = body
	if (T == home)
		return FALSE
	var/out = FALSE
	for (var/list/row in map.faction_stockpiles(H.civilization))
		var/turf/S = locate(row["x1"], row["y1"], row["z"])
		if (!row["storey"] && S != T && S.z == home.z && within_leash(S) && route_past(home, S, T))
			out = TRUE
			break
	if (!out)
		return FALSE
	for (var/direction in cardinal)
		var/turf/N = get_step(T, direction)
		if (N && route_step_safe(N) && click_route_can_step(H, T, N) && route_past(N, home, T))
			return TRUE
	return FALSE

// --- Doing it ------------------------------------------------------------------------------------

/// TRUE while the chosen peg or wall still wants the work.
/datum/agent_character/disconnect/away/proc/building_wanted()
	if (QDELETED(work_spot) || !site_open(work_spot) || !may_do("building"))
		return FALSE
	if (task == "finish")
		return !!finishing_need(work_spot)
	var/mob/living/human/H = body
	var/obj/effect/build_marker/M = work_spot
	if (!istype(M) || map.faction_plan_rank(H.civilization, M.set_id) == 0) // paused or taken back meanwhile
		return FALSE
	return M.share_civ == H.civilization && (build_want in M.want_list()) && !build_marker_built(build_marker_want_kind(build_want), M.loc, M.storey)

/// One step of building: material, then the place, then the piece itself.
/datum/agent_character/disconnect/away/proc/work_building()
	var/mob/living/human/H = body
	var/turf/T = get_turf(work_spot)
	// A borrowed tool goes back before both hands are needed.
	if (task == "build" && tool && put_away_tool())
		return
	if (QDELETED(stock) && !QDELETED(spare_stock) && spare_stock.loc == H)
		SET_WEAK(stock, spare_stock)
		SET_WEAK(spare_stock, null)
	if (stock && (QDELETED(stock) || (stock.loc != H && !away_goods_loose(stock)) || !build_item_fits(stock, T)))
		var/obj/item/old = stock
		SET_WEAK(stock, null)
		if (!QDELETED(old) && old.loc == H && stash(old))
			return
	if (!stock)
		SET_WEAK(stock, task == "finish" ? find_finishing_item(work_spot) : find_stock(build_want, T, build_storey()))
	if (!stock)
		drop_site()
		return
	if (stock.loc != H)
		if (hand_free())
			fetch(stock)
		else
			drop_site()
		return
	if (!bring_to_hand(stock))
		note_failed(stock)
		return
	var/storey = build_storey()
	var/from = task == "finish" ? 0 : away_build_from(build_marker_want_kind(build_want), storey)
	var/list/stands = task == "finish" ? fireside_tiles(T) : build_stands(T, build_want, storey)
	if (!stands.len)
		drop_site()
	else if (storey_of(H) != from || !(get_turf(H) in stands))
		walk_short_route(stands, work_spot, null, from)
	else if (task == "finish")
		finish_wall(work_spot)
	else
		var/list/row = away_build_row(build_want, storey)
		if ((row["solid"] || row["kind"] == "wall") && !(storey ? loft_way_past(T, storey) : way_home_past(T)))
			drop_site()
			return
		build_piece(work_spot)

/// The storey of the peg they are building for.
/datum/agent_character/disconnect/away/proc/build_storey()
	var/obj/effect/build_marker/M = work_spot
	return istype(M) ? M.storey : 0

/// TRUE when I is what the present step needs.
/datum/agent_character/disconnect/away/proc/build_item_fits(obj/item/I, turf/T)
	return task == "finish" ? finishing_fits(I, work_spot) : stock_fits(I, build_want, T, build_storey())

/// Builds one step of the peg's want in the background. Danger moves the worker, which ends it.
/datum/agent_character/disconnect/away/proc/build_piece(obj/effect/build_marker/M)
	set waitfor = FALSE
	var/want = build_want
	var/turf/T = M.loc
	var/storey = M.storey
	busy = TRUE
	try
		var/done = build_step(want, T, storey, M.set_id)
		if (still_registered())
			if (build_marker_built(build_marker_want_kind(want), T, storey))
				built++
				if (!storey)
					remember_raised_wall(T)
				step_clear(T, storey)
			else if (!done)
				note_failed(M)
		if (!QDELETED(M))
			M.look()
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Makes the piece, or the next part of it, the way a player's click would. Returns TRUE when something was done.
/datum/agent_character/disconnect/away/proc/build_step(want, turf/T, storey = 0, set_id = null)
	var/mob/living/human/H = body
	usr = H
	var/result = away_build_result(away_build_row(want, storey))
	// Stairs climb the way their builder faces.
	if (ispath(result, /obj/structure/loft_stairs))
		var/way = loft_stairs_way(T, storey, set_id)
		if (!way)
			return FALSE
		H.set_dir(way)
	if (ispath(result, /obj/roof))
		if (!istype(stock, /obj/item/weapon/roofbuilder))
			return make_roofing(away_roofing_for(result))
		H.set_dir(get_dir(H, T))
		stock.attack_self(H)
		return !!(locate(/obj/roof) in T)
	var/obj/covers/half = storey ? null : away_half_built(T)
	if (istype(half, /obj/covers/wood_wall/log_build))
		var/obj/covers/wood_wall/log_build/L = half
		return L.add_log(stock, H)
	if (result == /obj/covers/cement_wall)
		if (half)
			H.use_by_hand(half, stock)
			return QDELETED(half)
		stock.attack_self(H)
		return !!away_half_built(T)
	var/obj/item/stack/S = stock
	var/datum/stack_recipe/R = build_recipe(S, result)
	if (!R)
		return FALSE
	S.produce_recipe(R, 1, H)
	return (!storey && away_half_built(T)) || build_marker_built(build_marker_want_kind(want), T, storey)

/// Makes one roofing from the stack in hand and takes it up. Returns TRUE when it is in hand.
/datum/agent_character/disconnect/away/proc/make_roofing(path)
	var/mob/living/human/H = body
	var/obj/item/stack/S = stock
	var/datum/stack_recipe/R = build_recipe(S, path)
	if (!R || !hand_free())
		return FALSE
	S.produce_recipe(R, 1, H)
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()) + H.loc.contents)
		if (I.type != path || (I.loc != H && !bring_to_hand(I)))
			continue
		SET_WEAK(spare_stock, S)
		SET_WEAK(stock, I)
		return TRUE
	return FALSE

/// The way stairs from storey of T climb: toward the loft its plan pegs beside it, with open floor to come from behind. 0 when there is none.
/datum/agent_character/disconnect/away/proc/loft_stairs_way(turf/T, storey, set_id)
	for (var/d in cardinal)
		var/turf/top = get_step(T, d)
		var/obj/effect/build_marker/M = top ? build_marker_at(top, set_id, storey + 1) : null
		var/led = loft_at(top, storey + 1)
		for (var/want in M?.want_list())
			if (build_marker_want_kind(want) == "loftfloor")
				led = TRUE
		if (led && route_step_safe(get_step(T, turn(d, 180)), storey))
			return d
	return 0

/// The tiles of storey someone can walk to from the stairs down, with T built shut: a list, empty when T is the only way.
/datum/agent_character/disconnect/away/proc/loft_reached(turf/T, storey)
	. = list()
	for (var/obj/structure/loft_stairs/S in range(AWAY_BUILD_TRIES, T))
		var/turf/top = S.storey == storey ? S.top_turf() : null
		if (top && top != T && storey_route_floor(top, storey))
			. |= top
	for (var/i = 1, i <= length(.) && i <= AWAY_BUILD_WAY_OUT, i++)
		var/turf/at = .[i]
		for (var/d in cardinal)
			var/turf/N = get_step(at, d)
			if (N && N != T && !(N in .) && storey_route_step(body, at, N, storey))
				. += N

/// TRUE when, with a loft wall on T, the worker can step off it to the stairs, and from there to their bed when it is up there.
/datum/agent_character/disconnect/away/proc/loft_way_past(turf/T, storey)
	var/list/open = loft_reached(T, storey)
	if (bed && storey_of(bed) == storey && get_dist(bed, T) <= AWAY_BUILD_TRIES && !(get_turf(bed) in open))
		return FALSE
	for (var/d in cardinal)
		if (get_step(T, d) in open)
			return TRUE
	return FALSE

/// Steps off a tile that has just been built shut.
/datum/agent_character/disconnect/away/proc/step_clear(turf/T, storey = 0)
	if (get_turf(body) != T)
		return
	if (storey)
		if (storey_of(body) != storey || storey_route_floor(T, storey))
			return
		var/list/open = loft_reached(T, storey)
		for (var/direction in cardinal)
			var/turf/up = get_step(T, direction)
			if ((up in open) && route_move(up))
				return
		return
	var/shut = FALSE
	for (var/obj/O in storey_contents(T, body))
		if (O.density && !istype(O, /obj/structure/simple_door))
			shut = TRUE
			break
	if (!shut)
		return
	for (var/direction in cardinal)
		var/turf/N = get_step(T, direction)
		if (N && route_step_safe(N) && click_route_can_step(body, T, N) && route_past(N, home, T) && route_move(N))
			return

/// Puts back what is left of the material. Returns TRUE while there is something to carry back.
/datum/agent_character/disconnect/away/proc/put_away_stock()
	for (var/obj/item/I in list(stock, spare_stock))
		if (stash(I))
			if (I == stock)
				SET_WEAK(stock, null)
			else
				SET_WEAK(spare_stock, null)
			return TRUE
	SET_WEAK(stock, null)
	SET_WEAK(spare_stock, null)
	return FALSE

// --- Finishing a log wall --------------------------------------------------------------------------

/// Keeps a log wall just raised on T in mind until its corners are notched and its gaps chinked.
/datum/agent_character/disconnect/away/proc/remember_raised_wall(turf/T)
	var/obj/covers/wood_wall/log/L = locate() in T
	if (L && finishing_need(L))
		LAZYINITLIST(raised_walls)
		raised_walls |= "\ref[L]"

/// "notch", "chink" or null when the wall is finished.
/datum/agent_character/disconnect/away/proc/finishing_need(obj/covers/wood_wall/log/L)
	if (!istype(L) || QDELETED(L))
		return null
	return !L.notched ? "notch" : (!L.chinked ? "chink" : null)

/datum/agent_character/disconnect/away/proc/finishing_fits(obj/item/I, obj/covers/wood_wall/log/L)
	if (QDELETED(I) || has_failed(I))
		return FALSE
	if (finishing_need(L) == "notch")
		return is_tool(I, TOOL_HATCHET)
	var/obj/item/stack/S = I
	return istype(S) && L.chinking_cost(S) && S.amount >= L.chinking_cost(S)

/datum/agent_character/disconnect/away/proc/find_finishing_item(obj/covers/wood_wall/log/L)
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (finishing_fits(I, L))
			return I
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		var/dist = away_dist(I, H)
		if (dist < best && !claimed(I) && finishing_fits(I, L))
			best = dist
			. = I

/// Finds a log wall raised today that still wants notching or chinking.
/datum/agent_character/disconnect/away/proc/find_finishing()
	for (var/key in raised_walls?.Copy())
		var/obj/covers/wood_wall/log/L = locate(key)
		if (!finishing_need(L))
			raised_walls -= key
			continue
		if (!site_open(L) || !length(fireside_tiles(L)) || !find_finishing_item(L))
			continue
		SET_WEAK(work_spot, L)
		task = "finish"
		return TRUE
	return FALSE

/// Notches or chinks the wall in the background.
/datum/agent_character/disconnect/away/proc/finish_wall(obj/covers/wood_wall/log/L)
	set waitfor = FALSE
	busy = TRUE
	try
		usr = body
		if (!(finishing_need(L) == "notch" ? L.notch(stock, body) : L.chink(stock, body)))
			note_failed(L)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

#undef AWAY_BUILD_TRIES
#undef AWAY_BUILD_WAY_OUT
