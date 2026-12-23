// The orders of an away worker (faction_away_work.dm): a building or workshop on
// the faction's work board that nobody has chosen a place for (faction_orders.dm).
//
// They look over the ground within their leash for open, dry land near the
// stockpiles, with a tile to walk round it: off roads, fields, stockpiles, pegs
// and other people's registered plots, and clear of another faction's stores. A
// building is then pegged out as a player does it, from a sheet they draw, and
// the building job (faction_away_building.dm) goes on from there. A workshop is
// made by its ordinary recipe beside a laid power cable, with its bay clear and
// a way out for what it builds.
//
// Without an order they build no workshop. When a posted vehicle plan has no
// workshop to be built at, or the faction needs a truck, has the fuel for one and no
// workshop, a worker proposes one on the board, and it waits for the leader or an
// officer like any member's proposal.

#define AWAY_ORDER_LOOK (15 SECONDS)
#define AWAY_ORDER_AGAIN 6000 // ten minutes of real time, in deciseconds, before a place is looked for again
#define AWAY_SITE_TRIES 6 // places a way is looked for to
#define AWAY_SEA_TRIES 12
#define AWAY_SITE_APART 5 // tiles between a place turned down and the next one tried
#define AWAY_SITE_FOREIGN 6 // tiles kept from another faction's stockpiles
#define AWAY_SITE_WAY 10 // tiles of open ground a vehicle rolls out over
#define AWAY_SITE_BAY 7 // tiles a chosen workshop is taken to need until it stands
#define AWAY_CAR_WORKS_NEAR 8 // from a stockpile's middle: the vehicle job looks for its workshop in plain sight of one

/datum/agent_character/disconnect/away
	var/order_id // the plan being given a place, or "propose"
	var/order_code // the drawing to peg out, or the way a runway runs
	var/next_order_look = 0
	var/searching = FALSE // looking over the ground, which takes a moment
	var/sites_pegged = 0
	var/works_built = 0

// --- The ground -------------------------------------------------------------------------

/// What can be built on round a place: a square of ground with the tiles in use counted.
/datum/away_ground
	var/x0
	var/y0
	var/w
	var/h
	var/z
	var/list/sum // tiles in use from the south-west corner to (x, y), one row and column of zeros first

/// TRUE when T is open ground nobody uses. Cables count as use unless wires is set.
/proc/away_ground_open(turf/T, wires)
	if (!istype(T, /turf/floor) || T.density)
		return FALSE
	if (!(istype(T, /turf/floor/grass) || istype(T, /turf/floor/winter) || istype(T, /turf/floor/beach/sand) || istype(T, /turf/floor/gravel) || istype(T, /turf/floor/rocky) || istype(T, /turf/floor/tamped_earth)) \
		&& !(istype(T, /turf/floor/dirt) && !istype(T, /turf/floor/dirt/ploughed) && !istype(T, /turf/floor/dirt/underground) && !istype(T, /turf/floor/dirt/flooded)) \
		&& !(wires && istype(T, /turf/floor/plating) && !istype(T, /turf/floor/plating/road)))
		return FALSE
	var/area/A = T.loc
	if (A.location == AREA_INSIDE)
		return FALSE
	for (var/obj/O in T) // any storey: ground under something built is in use
		if (istype(O, /obj/structure))
			if (istype(O, /obj/structure/cable) ? !wires : (O.density || !istype(O, /obj/structure/wild)))
				return FALSE
		else if (istype(O, /obj/covers) || istype(O, /obj/roof) || istype(O, /obj/effect/build_marker) || (O.density && O.anchored && O.simulated))
			return FALSE
	return TRUE

/datum/away_ground/New(turf/centre, reach, faction, wires = FALSE)
	if (!centre) // made without a place, as a save being read does
		return
	x0 = max(1, centre.x - reach)
	y0 = max(1, centre.y - reach)
	z = centre.z
	w = min(world.maxx, centre.x + reach) - x0 + 1
	h = min(world.maxy, centre.y + reach) - y0 + 1
	var/list/used = new(w * h)
	for (var/turf/T as anything in block(locate(x0, y0, z), locate(x0 + w - 1, y0 + h - 1, z)))
		if (!away_ground_open(T, wires))
			used[(T.y - y0) * w + T.x - x0 + 1] = 1
		CHECK_TICK
	keep_off(used, faction)
	sum = new((w + 1) * (h + 1))
	for (var/i in 1 to sum.len)
		sum[i] = 0
	for (var/y in 1 to h)
		var/line = 0
		for (var/x in 1 to w)
			line += used[(y - 1) * w + x] ? 1 : 0
			sum[y * (w + 1) + x + 1] = sum[(y - 1) * (w + 1) + x + 1] + line

/// Marks land that is spoken for: stockpiles, other people's plots, the bays of the faction's workshops, and places chosen for new ones.
/datum/away_ground/proc/keep_off(list/used, faction)
	var/list/stores = map.stockpile_state()
	for (var/other in stores)
		for (var/list/row in map.faction_stockpiles(other))
			var/margin = other == faction ? 1 : AWAY_SITE_FOREIGN
			if (row["z"] == z)
				mark(used, row["x1"] - margin, row["y1"] - margin, row["x2"] + margin, row["y2"] + margin)
	var/list/land = map.land_state()
	for (var/other in land)
		var/list/plots = map.land_plots(other)
		for (var/id in plots)
			var/list/row = plots[id]
			// The faction's own land that nobody holds may be built on.
			if (land_row_valid(row) && row[6] == z && (other != faction || length(row[10])))
				mark(used, row[2], row[3], row[4], row[5])
	for (var/list/row in map.faction_plans(faction))
		if (row["kind"] == "works" && row["z"] == z && row["built"] < row["wanted"])
			mark(used, row["x"] - 1, row["y"] - 1, row["x"] + AWAY_SITE_BAY, row["y"] + AWAY_SITE_BAY)
	for (var/obj/structure/car_workshop/W in map.faction_works_standing(faction))
		if (W.z == z)
			mark(used, W.x - 1, W.y - 1, W.x + AWAY_SITE_BAY, W.y + AWAY_SITE_BAY)

/datum/away_ground/proc/mark(list/used, x1, y1, x2, y2)
	for (var/y in max(y1, y0) to min(y2, y0 + h - 1))
		for (var/x in max(x1, x0) to min(x2, x0 + w - 1))
			used[(y - y0) * w + x - x0 + 1] = 1

/// TRUE when every tile from x1, y1 to x2, y2 was looked at and is free.
/datum/away_ground/proc/clear(x1, y1, x2, y2)
	x1 -= x0
	y1 -= y0
	x2 -= x0 - 1
	y2 -= y0 - 1
	if (x1 < 0 || y1 < 0 || x2 > w || y2 > h)
		return FALSE
	var/line = w + 1
	return sum[y2 * line + x2 + 1] - sum[y1 * line + x2 + 1] - sum[y2 * line + x1 + 1] + sum[y1 * line + x1 + 1] == 0

/// TRUE when T is one of the places row's order was turned down for, or close to one.
/proc/away_site_refused(list/row, turf/T)
	for (var/place in row["refused"])
		var/list/at = splittext(place, ",")
		if (at.len == 3 && text2num(at[3]) == T.z && max(abs(text2num(at[1]) - T.x), abs(text2num(at[2]) - T.y)) < AWAY_SITE_APART)
			return TRUE
	return FALSE

// --- Choosing a place ---------------------------------------------------------------------

/// The middles of the faction's goods stockpiles on the worker's ground, or their home without any.
/datum/agent_character/disconnect/away/proc/store_middles()
	var/mob/living/human/H = body
	. = list()
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (!row["storey"] && row["z"] == home.z && !(row["kind"] in faction_work_area_kinds()))
			. += locate(round((row["x1"] + row["x2"]) / 2), round((row["y1"] + row["y2"]) / 2), row["z"])
	if (!length(.))
		. += home

/// The best of places (turf -> score, least first) that can be walked to, or null.
/datum/agent_character/disconnect/away/proc/reachable_site(list/places)
	for (var/i in 1 to AWAY_SITE_TRIES)
		var/turf/best
		for (var/turf/T as anything in places)
			if (!best || places[T] < places[best])
				best = T
		if (!best)
			return null
		if (site_open(best) && (stands_on(best) || plan_short_route(best)))
			return best
		for (var/turf/T as anything in places.Copy())
			if (get_dist(T, best) < AWAY_SITE_APART)
				places -= T
		CHECK_TICK
	return null

/// The south-west tile to peg row's building out from, or null. Sets order_code: a ready room's door is turned towards the stockpiles where there is a choice.
/datum/agent_character/disconnect/away/proc/find_building_site(list/row)
	var/mob/living/human/H = body
	var/datum/away_ground/G = new(home, site_reach(), H.civilization)
	var/list/middles = store_middles()
	var/list/places = list()
	var/list/codes = list()
	var/list/room = row["room"]
	for (var/side in (islist(room) ? list("S", "N", "E", "W") : list("")))
		var/datum/house_plan/D = side ? room_plan(room[1], room[2], 0, side, room[3], room[4]) : house_plan_from_code(row["code"])
		var/list/box = D?.extent()
		if (!box)
			qdel(D)
			continue
		var/code = side ? D.to_code() : row["code"]
		var/wide = box[3] - box[1]
		var/deep = box[4] - box[2]
		qdel(D)
		for (var/x in G.x0 + 1 to G.x0 + G.w - 2 - wide)
			for (var/y in G.y0 + 1 to G.y0 + G.h - 2 - deep)
				if (!G.clear(x - 1, y - 1, x + wide + 1, y + deep + 1))
					continue
				var/turf/T = locate(x, y, G.z)
				if (away_site_refused(row, T))
					continue
				var/turf/centre = locate(x + round(wide / 2), y + round(deep / 2), G.z)
				var/turf/near = away_nearest(middles, centre)
				var/score = get_dist(centre, near)
				if (side && !(get_dir(centre, near) & away_side_dir(side)))
					score += 2
				if (isnull(places[T]) || score < places[T])
					places[T] = score
					codes[T] = code
			CHECK_TICK
	var/turf/found = reachable_site(places)
	order_code = found ? codes[found] : null
	return found

/// The south-west tile of the ground row's runway goes on, or null: near a hangar the faction built, else near the stockpiles. Sets order_code to "ns" or "ew", the way it runs.
/datum/agent_character/disconnect/away/proc/find_runway_site(list/row)
	var/mob/living/human/H = body
	var/datum/away_ground/G = new(home, site_reach(), H.civilization)
	var/list/near = list()
	for (var/obj/structure/car_workshop/W as anything in map.faction_works_standing(H.civilization, /obj/structure/car_workshop/hangar))
		if (W.z == G.z)
			near += get_turf(W)
	if (!near.len)
		near = store_middles()
	var/list/size = faction_runway_size(row["code"])
	var/list/places = list()
	var/list/ways = list()
	for (var/way in list("ew", "ns"))
		var/wide = way == "ew" ? size[2] : size[1]
		var/high = way == "ew" ? size[1] : size[2]
		for (var/x in G.x0 + 1 to G.x0 + G.w - 1 - wide)
			for (var/y in G.y0 + 1 to G.y0 + G.h - 1 - high)
				if (!G.clear(x - 1, y - 1, x + wide, y + high))
					continue
				var/turf/T = locate(x, y, G.z)
				if (away_site_refused(row, T))
					continue
				var/turf/centre = locate(x + round(wide / 2), y + round(high / 2), G.z)
				var/score = get_dist(centre, away_nearest(near, centre))
				if (isnull(places[T]) || score < places[T])
					places[T] = score
					ways[T] = way
			CHECK_TICK
	var/turf/found = reachable_site(places)
	order_code = found ? ways[found] : null
	return found

/// The direction of a room plan's door side.
/proc/away_side_dir(side)
	switch (side)
		if ("N")
			return NORTH
		if ("E")
			return EAST
		if ("W")
			return WEST
	return SOUTH

/// The turf in list nearest T.
/proc/away_nearest(list/turfs, turf/T)
	var/best = INFINITY
	for (var/turf/other as anything in turfs)
		if (get_dist(other, T) < best)
			best = get_dist(other, T)
			. = other

/// The side of the bay that the faction's open plans for the workshop with key need.
/datum/agent_character/disconnect/away/proc/planned_bay_size(code)
	. = 0
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] != "vehicle" || "C13WORKS/[faction_works_for(row["code"])]" != code)
			continue
		if (design_code_kind(row["code"]) == "AIR")
			var/datum/air_draught/D = air_draught_from_code(row["code"])
			if (D)
				. = max(., D.width, D.length)
				qdel(D)
			continue
		var/datum/piece_plan/sheet/P = sheet_project_plan_for(row["code"])
		if (P)
			. = max(., P.size)
			qdel(P)

/// The tile to build row's workshop on, or null.
/datum/agent_character/disconnect/away/proc/find_works_site(list/row)
	var/mob/living/human/H = body
	if (faction_works_type(row["code"]) == /obj/structure/slipway)
		return find_slipway_site(row) // faction_away_ships.dm
	if (faction_works_type(row["code"]) == /obj/structure/rail_works)
		return find_rail_site(row) // faction_away_trains.dm
	var/obj/structure/car_workshop/P = car_workshop_prototype(faction_works_type(row["code"]))
	var/datum/away_ground/G = new(home, site_reach(), H.civilization, TRUE)
	var/list/middles = store_middles()
	var/by_sea = P.builds_afloat()
	var/size = max(P.largest_model_size(), planned_bay_size(row["code"]))
	var/list/places = list()
	var/list/looked = list()
	var/list/seen = list()
	for (var/turf/T as anything in middles)
		for (var/turf/S in view(AWAY_CAR_WORKS_NEAR, T))
			seen[S] = TRUE
	for (var/turf/wired as anything in block(locate(G.x0, G.y0, G.z), locate(G.x0 + G.w - 1, G.y0 + G.h - 1, G.z)))
		if (!(locate(/obj/structure/cable) in wired)) // any storey: build_refusal() asks the same way
			continue
		for (var/turf/T in range(1, wired))
			if (looked[T])
				continue
			looked[T] = TRUE
			if (away_site_refused(row, T))
				continue
			if (by_sea)
				if (!G.clear(T.x, T.y, T.x, T.y) || !away_deep_bay(T, size))
					continue
			else if (!G.clear(T.x - 1, T.y - 1, T.x + size + 1, T.y + size + 1) || (!istype(P, /obj/structure/car_workshop/airship_yard) && !away_way_out(G, T, size))) // an airship rises off her bay
				continue
			var/turf/near = away_nearest(middles, T)
			var/score = get_dist(near, T)
			// The vehicle job must find its workshop from the stockpile.
			if (P.type == /obj/structure/car_workshop && !(T in seen))
				continue
			places[T] = score
		CHECK_TICK
	for (var/i in 1 to AWAY_SEA_TRIES)
		var/turf/found = reachable_site(places)
		if (!found || !P.build_refusal(H, found))
			return found
		places -= found
	return null

/// TRUE when what is built in the bay north-east of T can roll out north or east over open ground.
/proc/away_way_out(datum/away_ground/G, turf/T, size)
	return G.clear(T.x + 1, T.y + size + 1, T.x + size, T.y + size + AWAY_SITE_WAY) || G.clear(T.x + size + 1, T.y + 1, T.x + size + AWAY_SITE_WAY, T.y + size)

/// TRUE when the size x size square northeast of T is all deep water.
/proc/away_deep_bay(turf/T, size)
	for (var/dx in 1 to size)
		for (var/dy in 1 to size)
			if (!istype(locate(T.x + dx, T.y + dy, T.z), /turf/floor/beach/water/deep))
				return FALSE
	return TRUE

// --- Finding an order ------------------------------------------------------------------------

/// TRUE when another worker is on the order id.
/datum/agent_character/disconnect/away/proc/order_taken(id)
	var/mob/living/human/worker = body
	for (var/mob/living/human/H in human_mob_list)
		if (H.away_worker && H.away_worker != src && H.away_worker.order_id == id && H.civilization == worker.civilization)
			var/datum/agent_character/disconnect/away/other = H.away_worker
			if (other.searching || (other.work_spot && (other.task == "order" || other.task == "propose")))
				return TRUE
	return FALSE

/// Finds an order that wants a place this member can give it. Returns TRUE when site is set, or when a member not up yet has one to see to.
/datum/agent_character/disconnect/away/proc/find_order()
	var/mob/living/human/H = body
	SET_WEAK(work_spot, null)
	order_id = null
	next_order_look = world.time + AWAY_ORDER_LOOK
	for (var/list/row in map.faction_open_plans(H.civilization))
		var/works = row["kind"] == "works"
		if (!(works ? row["seek"] : faction_plan_unsited(row)) || order_taken(row["id"]))
			continue
		var/claimant = works ? faction_plan_claimant(row) : null
		if (claimant && claimant != owner)
			continue
		if (works && row["z"] && row["z"] != home.z)
			continue
		if (row["again"] > world.realtime && !row["z"])
			continue
		order_id = row["id"]
		order_code = row["code"]
		var/short = order_shortage(row)
		if (short)
			row["note"] = short
			continue
		var/turf/T
		if (works)
			T = row["z"] ? locate(row["x"], row["y"], row["z"]) : null
			if (T && !within_leash(T))
				continue // another member's to build
			if (T && !works_site_fits(row, T))
				faction_plan_forget_site(row)
				T = null
			if (!T)
				if (!still_registered())
					return TRUE // they choose the place once they are up
				searching = TRUE
				T = find_works_site(row)
				searching = FALSE
				if (T && order_still_open(row))
					row["x"] = T.x
					row["y"] = T.y
					row["z"] = T.z
					row["picked"] = H.real_name
		else
			if (!still_registered())
				return TRUE
			searching = TRUE
			T = faction_runway_size(row["code"]) ? find_runway_site(row) : find_building_site(row)
			searching = FALSE
		if (!can_drive(controller) || !order_still_open(row))
			order_id = null
			return FALSE // the player came back, or the plan went, during the search
		if (!T)
			row["again"] = world.realtime + AWAY_ORDER_AGAIN
			row["note"] = works ? "No room for it was found near the stockpiles. It needs [works_ground(faction_works_type(row["code"]))]." : "No open ground for it was found near the stockpiles."
			continue
		if (!site_open(T))
			continue
		row["note"] = null
		SET_WEAK(work_spot, T)
		task = "order"
		return TRUE
	order_id = null
	return find_proposal()

/// TRUE when row's workshop can still be built on T.
/datum/agent_character/disconnect/away/proc/works_site_fits(list/row, turf/T)
	var/type = faction_works_type(row["code"])
	if (type == /obj/structure/rail_works)
		return !!rail_works_way(longest_train(), T)
	if (type != /obj/structure/slipway)
		return !car_workshop_prototype(type).build_refusal(body, T)
	var/datum/ship_draught/D = biggest_ship()
	. = !!slipway_way(D, T)
	qdel(D)

/// What a workshop of type must stand by, as the board says it.
/proc/works_ground(type)
	if (type == /obj/structure/slipway)
		return "a shore with open water ahead"
	if (type == /obj/structure/rail_works)
		return "straight, clear track as long as the train, with a clear tile either side of it"
	return "a laid power cable beside [car_workshop_prototype(type).builds_afloat() ? "deep sea" : "open, dry ground"]"

/// TRUE when row is still an approved order of the worker's faction with a place to be given or a workshop to be built.
/datum/agent_character/disconnect/away/proc/order_still_open(list/row)
	var/mob/living/human/H = body
	for (var/list/open in map.faction_open_plans(H.civilization))
		if (open == row)
			return row["kind"] == "works" || faction_plan_unsited(row)
	return FALSE

/// Why row's order cannot be started, as the board says it, or null.
/datum/agent_character/disconnect/away/proc/order_shortage(list/row)
	var/mob/living/human/H = body
	if (row["kind"] != "works")
		if (faction_runway_size(row["code"]) && !crafting_recipe_allowed(H, "[/obj/covers/roads/modern/runway]"))
			return "Waiting for a member who knows how to lay a runway."
		return find_order_item(row) ? null : "Waiting for a blank design sheet, or planks to make one, in a stockpile."
	var/type = faction_works_type(row["code"])
	var/list/missing = ispath(type, /obj/structure/car_workshop) ? car_workshop_prototype(type).missing_research(H) : null
	if (length(missing))
		return "Waiting for [english_list(missing)] research."
	if (!crafting_recipe_allowed(H, "[type]"))
		return "Waiting for a member who knows how to build it."
	if (find_order_item(row))
		return null
	var/list/materials = away_build_materials(H, type)
	for (var/key in materials)
		var/material/M = text2path(copytext(key, 1, length(key)))
		return "Waiting for one stack of [materials[key]] [M ? initial(M.name) : "material"] in a stockpile."
	return "It cannot be built here."

/// TRUE when I is what row's order takes: a sheet or planks for a building, a whole stack of the material for a workshop.
/datum/agent_character/disconnect/away/proc/order_item_fits(obj/item/I, list/row)
	if (QDELETED(I) || has_failed(I))
		return FALSE
	if (row["kind"] != "works")
		var/obj/item/ship_draught/S = I
		return istype(S) ? !S.draught_code : !!build_recipe(I, /obj/item/ship_draught)
	var/obj/item/stack/material/S = I
	if (!istype(S) || !S.material)
		return FALSE
	var/units = away_build_materials(body, faction_works_type(row["code"]))["[S.material.type]/"]
	return units && S.amount >= units

/// What the order takes: in hand, else the nearest in a stockpile.
/datum/agent_character/disconnect/away/proc/find_order_item(list/row)
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (order_item_fits(I, row))
			return I
	var/best = INFINITY
	for (var/obj/item/I in stored_items())
		var/dist = away_dist(I, H)
		if (dist < best && !claimed(I) && order_item_fits(I, row))
			best = dist
			. = I

// --- Proposing a workshop -----------------------------------------------------------------------

/// TRUE when the faction has a workshop of the kind key.
/datum/agent_character/disconnect/away/proc/works_stand(key)
	if (key == "slipway")
		return !!length(faction_slipways())
	if (key == "rail")
		return !!length(faction_rail_works())
	var/type = faction_works_kinds()[key][2]
	for (var/obj/structure/car_workshop/W as anything in faction_presses())
		if (key == "car" ? ("car" in W.sheet_axes()) : istype(W, type))
			return TRUE
	return FALSE

/// The workshop the faction needs, has none of and has not been asked about: list(key, why), or null. One is needed for a posted vehicle plan, and for a truck when there is fuel to run it.
/datum/agent_character/disconnect/away/proc/works_needed()
	var/mob/living/human/H = body
	if (!may_do("vehicles"))
		return null
	var/list/needs = list()
	for (var/list/row in map.faction_open_plans(H.civilization))
		var/key = row["kind"] == "vehicle" ? faction_works_for(row["code"]) : null
		if (key && !needs[key])
			needs[key] = "It is needed to build [row["name"]]."
	if (!needs["car"] && away_truck_need(H.civilization, H.z) && !away_truck_owned(H.civilization, H.z) && length(stored_fuels()))
		needs["car"] = "The faction has more goods to fetch than its members can carry on foot, and no workshop to build a truck in."
	for (var/key in needs)
		if (map.faction_works_ordered(H.civilization, key) || map.faction_works_refused(H.civilization, key) || works_stand(key))
			continue
		var/type = faction_works_kinds()[key][2]
		if (ispath(type, /obj/structure/car_workshop) ? car_workshop_prototype(type).allowed(H) : crafting_recipe_allowed(H, "[type]"))
			return list(key, needs[key])
	return null

/// Goes to propose a workshop when one is needed. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_proposal()
	var/mob/living/human/H = body
	var/obj/structure/noticeboard/B = faction_work_board(H.civilization)
	if (!B || B.z != H.z || !site_open(B) || order_taken("propose") || !works_needed())
		return FALSE
	order_id = "propose"
	SET_WEAK(work_spot, B)
	task = "propose"
	return TRUE

// --- Doing it --------------------------------------------------------------------------------------

/// TRUE while the order still wants what the worker is about to do.
/datum/agent_character/disconnect/away/proc/order_wanted()
	if (QDELETED(work_spot) || !site_open(work_spot) || !may_do("building"))
		return FALSE
	if (task == "propose")
		return !!works_needed()
	var/list/row = open_order()
	if (!row)
		return FALSE
	if (row["kind"] != "works")
		return faction_plan_unsited(row)
	return row["x"] == work_spot.x && row["y"] == work_spot.y && row["z"] == work_spot.z

/// The open plan the worker is on, or null.
/datum/agent_character/disconnect/away/proc/open_order()
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["id"] == order_id)
			return row
	return null

/// One step of an order: material, then the place, then the pegs or the workshop.
/datum/agent_character/disconnect/away/proc/work_order()
	var/mob/living/human/H = body
	if (task == "propose")
		if (get_dist(H, work_spot) > 1 || storey_of(H))
			walk_short_route(fireside_tiles(work_spot), work_spot)
			return
		var/list/need = works_needed()
		if (!need) // somebody asked first
			SET_WEAK(work_spot, null)
			return
		if (islist(map.order_faction_works(H.civilization, need[1], 1, FALSE, H.real_name, owner, need[2])))
			H.visible_message(SPAN_NOTICE("[H] pins a note to \the [work_spot]."))
		else
			note_failed(work_spot)
		SET_WEAK(work_spot, null)
		return
	var/list/row = open_order()
	if (tool && put_away_tool())
		return
	if (stock && (QDELETED(stock) || (stock.loc != H && !away_goods_loose(stock)) || !order_item_fits(stock, row)))
		var/obj/item/old = stock
		SET_WEAK(stock, null)
		if (!QDELETED(old) && old.loc == H && stash(old))
			return
	if (!stock)
		SET_WEAK(stock, find_order_item(row))
	if (!stock)
		drop_site()
	else if (stock.loc != H)
		if (hand_free())
			fetch(stock)
		else
			drop_site()
	else if (!bring_to_hand(stock))
		note_failed(stock)
	else if (!stands_on(work_spot))
		walk_short_route(work_spot, work_spot)
	else
		carry_out_order(row, work_spot)

/// Pegs the building out or builds the workshop in the background. Danger moves the worker, which ends it.
/datum/agent_character/disconnect/away/proc/carry_out_order(list/row, turf/T)
	set waitfor = FALSE
	busy = TRUE
	try
		usr = body
		var/done = FALSE
		if (row["kind"] == "works")
			done = build_works(row, T)
		else if (faction_runway_size(row["code"]))
			done = peg_out_runway(row, T)
		else
			done = peg_out_order(row, T)
		if (still_registered())
			if (!done)
				note_failed(T)
			SET_WEAK(work_spot, null)
			if (done)
				step_clear(T)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Builds row's workshop from the stack in hand by its recipe. Returns TRUE when it stands.
/datum/agent_character/disconnect/away/proc/build_works(list/row, turf/T)
	var/mob/living/human/H = body
	var/type = faction_works_type(row["code"])
	var/obj/item/stack/S = stock
	var/datum/stack_recipe/R = build_recipe(S, type)
	if (!R)
		row["note"] = "Waiting for a member who can build it there."
		return FALSE
	if (type == /obj/structure/slipway) // what is built faces the way its builder does
		var/datum/ship_draught/D = biggest_ship()
		H.set_dir(slipway_way(D, T) || H.dir)
		qdel(D)
	else if (type == /obj/structure/rail_works)
		H.set_dir(rail_works_way(longest_train(), T) || H.dir)
	S.produce_recipe(R, 1, H)
	for (var/obj/structure/W in storey_contents(T, H))
		if (W.type == type)
			works_built++
			return TRUE
	return FALSE

/// Draws row's building on a sheet and pegs it out with its south-west corner on T, as a player does. Returns TRUE when the pegs stand.
/datum/agent_character/disconnect/away/proc/peg_out_order(list/row, turf/T)
	var/mob/living/human/H = body
	var/obj/item/ship_draught/S = blank_sheet_in_hand()
	var/datum/house_plan/D = house_plan_from_code(order_code)
	var/list/box = D?.extent()
	if (!S || !box)
		qdel(D)
		return FALSE
	. = FALSE
	H.visible_message(SPAN_NOTICE("[H] starts pegging a plan out on the ground."))
	if (do_after(H, house_peg_time(D), S) && !QDELETED(S) && S.loc == H && get_turf(H) == T && order_still_open(row))
		var/datum/away_ground/G = new(locate(T.x + round((box[3] - box[1]) / 2), T.y + round((box[4] - box[2]) / 2), T.z), HOUSE_PLAN_SIDE, H.civilization)
		if (G.clear(T.x, T.y, T.x + box[3] - box[1], T.y + box[4] - box[2]) && still_registered())
			. = peg_out_here(row, D, box, T)
	if (.)
		S.take_house(D)
		S.peg_set = row["id"]
		S.peg_x = row["ox"]
		S.peg_y = row["oy"]
		S.peg_z = row["z"]
	qdel(D)
	SET_WEAK(stock, null)
	stash_anywhere(S)

/// Pegs row's runway out with its south-west tile on T, from a design sheet as a building is. Returns TRUE when the pegs stand.
/datum/agent_character/disconnect/away/proc/peg_out_runway(list/row, turf/T)
	var/mob/living/human/H = body
	var/obj/item/ship_draught/S = blank_sheet_in_hand()
	var/list/size = faction_runway_size(row["code"])
	if (!S)
		return FALSE
	var/wide = order_code == "ew" ? size[2] : size[1]
	var/high = order_code == "ew" ? size[1] : size[2]
	. = FALSE
	H.visible_message(SPAN_NOTICE("[H] starts pegging a runway out on the ground."))
	if (do_after(H, house_peg_time_for(wide * high), S) && !QDELETED(S) && S.loc == H && get_turf(H) == T && order_still_open(row))
		var/datum/away_ground/G = new(locate(T.x + round(wide / 2), T.y + round(high / 2), T.z), max(wide, high), H.civilization)
		if (G.clear(T.x, T.y, T.x + wide - 1, T.y + high - 1) && still_registered() && faction_runway_peg_out(row, T, wide, high))
			faction_plan_sited(row["id"], T.x, T.y, T, H.real_name)
			sites_pegged++
			. = TRUE
	SET_WEAK(stock, null)
	stash_anywhere(S) // still blank: the pegs are the plan

/// Drives the pegs of D and gives row its place.
/datum/agent_character/disconnect/away/proc/peg_out_here(list/row, datum/house_plan/D, list/box, turf/T)
	var/mob/living/human/H = body
	var/ox = T.x - box[1]
	var/oy = T.y + box[4]
	var/list/result = house_plan_peg_out(D, 1, ox, oy, T.z, row["id"])
	if (!result || !result["pegs"] || result["full"])
		build_markers_pull(row["id"])
		row["note"] = result?["full"] ? "[row["by"]] has too many pegs in the ground already. Pull up an old plan first." : null
		return FALSE
	var/cellar = D.has_cellar() ? house_peg_cellar_level(T.z) : 0
	if (cellar)
		house_plan_peg_out(D, 0, ox, oy, cellar, row["id"])
	row["code"] = order_code
	faction_plan_sited(row["id"], ox, oy, T, H.real_name)
	sites_pegged++
	return TRUE

#undef AWAY_ORDER_LOOK
#undef AWAY_ORDER_AGAIN
#undef AWAY_SITE_TRIES
#undef AWAY_SEA_TRIES
#undef AWAY_SITE_APART
#undef AWAY_SITE_FOREIGN
#undef AWAY_SITE_WAY
#undef AWAY_SITE_BAY
#undef AWAY_CAR_WORKS_NEAR
