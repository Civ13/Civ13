// The vehicle job of an away worker (faction_away_work.dm): when the faction has
// more goods lying far from its stockpiles than is sensible to carry on foot,
// they design a truck for it, build it at the faction's workshop and record it
// (faction_vehicles.dm). Who does this is set in faction_work_details.dm.
//
// They work as a player does. The truck is drawn on a design sheet, must pass
// the sheet's own design checks (vehicle_draught_checks.dm), and is laid down and
// paid for piece by piece at an automobile workshop with its research, power and
// clear bay (vehicle_sheet_projects.dm). Steel, cable and the engine's machine
// parts come from the stockpiles; wheels are made from steel by their recipe.
//
// A vehicle plan posted on the faction's work board (faction_plans.dm) comes
// first: it is built as drawn, a land vehicle at an automobile workshop, a plane at
// an aircraft hangar and a submarine at a submarine pen. The board says what one is
// waiting for. Ships are built at a slipway (faction_away_ships.dm). Only when no land vehicle can be built do they design one.
//
// The design: hold enough for the goods, an engine that burns a fuel the
// faction has, pulling a quarter more than the loaded weight, and a tank for
// AWAY_TRUCK_TRIPS trips there and back. The one that takes the least steel is
// drawn. Nothing is laid down until the stockpiles hold all it takes.

#define AWAY_TRUCK_GOODS 20 // loads lying about before a truck is worth it
#define AWAY_TRUCK_TILES 1200 // tiles of carrying them on foot, there and back
#define AWAY_TRUCK_MARGIN 1.25
#define AWAY_TRUCK_TRIPS 3
#define AWAY_TRUCK_HOLD 20 // items in a cargo hold
#define AWAY_TRUCK_CC_STEP 250
#define AWAY_TRUCK_CC_MAX 8000
#define AWAY_WORKSHOP_SIGHT 10

/datum/agent_character/disconnect/away
	var/works_step // what the workshop needs: "sheet", "pay", "parts" or "roll out", or "turn" for a slipway
	var/works_want // for "pay" the material key, for "parts" the part type
	var/works_code // the design to lay down
	var/turf/works_stand // where they stand at the workshop, so parts set down stay in reach
	var/next_works_look = 0
	var/vehicles_built = 0

// --- Is a vehicle needed? --------------------------------------------------------------

/// What lies far from the faction's stockpiles on level z: list("goods", "tiles" on foot, "far" one way, "weight" of a full hold), or null when hands will do.
/proc/away_truck_need(faction, z)
	var/list/rows = list()
	for (var/list/row in map.faction_stockpiles(faction))
		if (row["z"] == z && !row["storey"] && !(row["kind"] in faction_work_area_kinds()))
			rows += list(row)
	var/goods = 0
	var/tiles = 0
	var/far = 0
	var/weight = 0
	for (var/obj/item/I in map.faction_haul_goods(faction, z))
		if (storey_of(I))
			continue // no truck gets up there
		var/dist = INFINITY
		for (var/list/row in rows)
			if (faction_stockpile_takes(row["kind"], I))
				dist = min(dist, get_dist(I, locate(row["x1"], row["y1"], z)))
		if (dist == INFINITY)
			continue
		goods++
		tiles += dist * 2
		far = max(far, dist)
		weight += I.vehicle_carried_weight()
	if (goods < AWAY_TRUCK_GOODS || tiles < AWAY_TRUCK_TILES)
		return null
	return list("goods" = goods, "tiles" = tiles, "far" = far, "weight" = weight / goods * AWAY_TRUCK_HOLD)

/// TRUE when the faction has a recorded vehicle with a cargo hold still standing on level z.
/proc/away_truck_owned(faction, z)
	for (var/list/row in map.faction_vehicles(faction))
		if (row["z"] != z || !faction_vehicle_axis(row))
			continue
		var/datum/vehicle_draught/D = row["code"] ? vehicle_draught_from_code(row["code"]) : null
		if (D?.count_parts("H") && !D.plane())
			qdel(D)
			return TRUE
		qdel(D)
	return FALSE

// --- The design --------------------------------------------------------------------------

/// A blank truck: engine and tank in front, the driver behind the engine, and one to three holds.
/proc/away_truck_plan(axis, holds)
	return vehicle_draught_from_rows("supply truck", axis, "gasoline", 2000, list("sWE sWY", "s.D s.H", "sW[holds > 2 ? "H" : "."] sW[holds > 1 ? "H" : "."]"))

/// The most a vehicle drawn as D weighs with every seat and hold filled, a full hold weighing hold_weight.
/proc/away_truck_loaded(datum/vehicle_draught/D, hold_weight)
	return D.crewed_weight() + D.count_parts("H") * hold_weight

/// Tiles D drives on a full tank, less what must stay in it to start.
/proc/away_truck_range(datum/vehicle_draught/D)
	var/burn = D.tile_burn() + D.running_burn() * D.top_interval() / 10
	return burn > 0 ? max(0, D.fuel_capacity() - D.start_fuel()) / burn : 0

/// The cheapest truck in steel that does the job in need with one of fuels, which must pass every design check. Null when there is none.
/proc/away_truck_design(list/need, list/fuels)
	var/datum/vehicle_draught/best
	var/best_steel = INFINITY
	var/holds = min(3, max(1, -round(-need["goods"] / AWAY_TRUCK_HOLD)))
	for (var/axis in list("car", "heavy"))
		for (var/engine in vehicle_draught_engines)
			var/list/E = vehicle_draught_engines[engine]
			if (E["marine"] || !length(E["fuels"] & fuels) || !engine_age_allowed(E["path"]))
				continue
			var/datum/vehicle_draught/D = away_truck_plan(axis, holds)
			if (away_truck_fit(D, engine, need) && !length(D.problems()))
				var/list/cost = D.costs()
				if (cost["steel"] < best_steel)
					best_steel = cost["steel"]
					qdel(best)
					best = D
					continue
			qdel(D)
	return best

/// Sizes D's engine and tank for need. Returns FALSE when this kind of engine or axis cannot do it.
/proc/away_truck_fit(datum/vehicle_draught/D, engine, list/need)
	var/list/E = vehicle_draught_engines[engine]
	for (var/tank in list("Y", "M", "T", "X"))
		D.set_part(2, 1, tank)
		var/limit = away_truck_loaded(D, need["weight"]) * AWAY_TRUCK_MARGIN
		var/fits = FALSE
		for (var/cc = max(E["min"], AWAY_TRUCK_CC_STEP), cc <= min(E["max"], AWAY_TRUCK_CC_MAX), cc += AWAY_TRUCK_CC_STEP)
			if (!D.set_engine(engine, cc))
				continue
			// The engine's own weight grows with its size.
			limit = away_truck_loaded(D, need["weight"]) * AWAY_TRUCK_MARGIN
			if (D.move_limit() >= limit)
				fits = TRUE
				break
		if (fits && away_truck_range(D) >= need["far"] * 2 * AWAY_TRUCK_TRIPS)
			return TRUE
	return FALSE

// --- The workshop --------------------------------------------------------------------------

/// The faction's vehicle workshops within reach, nearest first: those it built, those its plans name, and those in plain sight of a stockpile.
/datum/agent_character/disconnect/away/proc/faction_presses()
	var/mob/living/human/H = body
	var/list/found = list()
	for (var/obj/structure/car_workshop/W as anything in map.faction_works_standing(H.civilization))
		if (W.z == H.z)
			found |= W
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] == "vehicle" && row["z"] == H.z)
			for (var/obj/structure/car_workshop/W in locate(row["x"], row["y"], row["z"])) // any storey: workshop_usable() keeps to the ground
				found |= W
	for (var/list/row in map.faction_stockpiles(H.civilization))
		if (row["storey"] || row["z"] != H.z || (row["kind"] in faction_work_area_kinds()))
			continue
		for (var/obj/structure/car_workshop/W in view(AWAY_WORKSHOP_SIGHT, locate(round((row["x1"] + row["x2"]) / 2), round((row["y1"] + row["y2"]) / 2), row["z"])))
			found |= W
	var/list/sorted = list()
	for (var/obj/structure/car_workshop/W as anything in found)
		var/at = 1
		for (var/obj/structure/car_workshop/other as anything in sorted)
			if (get_dist(other, H) <= get_dist(W, H))
				at++
		sorted.Insert(at, W)
	return sorted

/// TRUE when W builds sheets piece by piece, H can work it, and nothing private is being built in it.
/datum/agent_character/disconnect/away/proc/workshop_usable(obj/structure/car_workshop/W)
	if (istype(W, /obj/structure/slipway))
		return slipway_usable(W) // faction_away_ships.dm
	if (istype(W, /obj/structure/car_workshop/airship_yard) || istype(W, /obj/structure/car_workshop/rover_bay))
		return yard_usable(W) // faction_away_airships.dm
	if (istype(W, /obj/structure/rail_works))
		return rail_works_usable(W) // faction_away_trains.dm
	var/mob/living/human/H = body
	if (QDELETED(W) || W.busy || storey_of(W) || !W.piece_projects || !(length(W.sheet_axes()) || W.sub_sheets()) || W.project || !W.allowed(H) || !site_open(W) || !length(workshop_stands(W)))
		return FALSE
	return !W.sheet_project || W.sheet_project_faction == H.civilization

/// The tiles beside W to work from, nearest first, never in its bay.
/datum/agent_character/disconnect/away/proc/workshop_stands(obj/structure/W)
	. = fireside_tiles(W)
	if (istype(W, /obj/structure/slipway))
		. -= get_step(W, W.dir)
		return
	if (istype(W, /obj/structure/rail_works)) // its front row is under the train's deck
		. -= list(get_step(W, W.dir), get_step(W, turn(W.dir, 45)), get_step(W, turn(W.dir, -45)))
		return
	for (var/turf/T in .)
		if (T.x > W.x && T.y > W.y)
			. -= T

/// Everything lying in the stockpiles that pays for a truck: material key or machine part type -> amount.
/datum/agent_character/disconnect/away/proc/works_stores()
	. = list()
	for (var/obj/item/I in stored_items())
		var/obj/item/stack/S = I
		if (istype(I, /obj/item/machine_part))
			if (away_metal_part(I, I.type))
				.[I.type] += 1
			continue
		var/key = istype(S) ? piece_material(S) : null
		if (key)
			.[key] += S.amount

/// The fuels in the stockpiles that would fill an empty tank enough to start and make a trip: a list of reagent names.
/datum/agent_character/disconnect/away/proc/stored_fuels()
	. = list()
	var/list/units = list()
	for (var/obj/item/weapon/reagent_containers/glass/barrel/B in stored_items())
		for (var/datum/reagent/R in B.reagents?.reagent_list)
			units[R.id] += R.volume
	for (var/fuel in list("gasoline", "diesel", "biodiesel", "ethanol"))
		if (units[fuel] >= 20)
			. += fuel

/// What the stockpiles lack of all that building the sheet code takes, as text, or null when they hold it.
/datum/agent_character/disconnect/away/proc/stores_lack(code)
	var/list/cost
	var/list/engines = list()
	if (design_code_kind(code) == "SHIP")
		var/datum/ship_draught/D = ship_draught_from_code(code)
		if (!D)
			return "a sheet that can be read"
		var/datum/slipway_design/draught/ship = slipway_draught_plan(D)
		cost = ship.total_cost()
		for (var/i in 1 to ship.order.len)
			engines += draught_piece_engines(ship, i)
		qdel(ship) // and D with it
	else
		var/datum/piece_plan/sheet/P = sheet_project_plan_for(code)
		if (!P)
			return "a sheet that can be read"
		cost = P.total_cost()
		cost["steel"] += cost["wheels"] // made from a steel each
		cost -= "wheels"
		for (var/i in 1 to P.order.len)
			engines += P.piece_engines(i)
		qdel(P)
	cost += engine_parts_total(engines)
	var/list/stores = works_stores()
	var/list/short = list()
	for (var/key in cost)
		var/n = cost[key] - stores[key]
		if (n <= 0)
			continue
		if (ispath(key))
			var/obj/item/machine_part/part = key
			short += "[n] metal [initial(part.part_noun)][n > 1 ? "s" : ""]"
		else
			short += "[n] [key]"
	return short.len ? english_list(short) : null

/// TRUE when W is the kind of workshop that builds the sheet code.
/proc/faction_press_builds(obj/structure/car_workshop/W, code)
	switch (design_code_kind(code))
		if ("SUB")
			return W.sub_sheets()
		if ("CAR")
			var/datum/vehicle_draught/D = vehicle_draught_from_code(code)
			. = D && (D.axis in W.sheet_axes())
			qdel(D)

/// The design to lay down at W now, or null: a vehicle plan posted on the work board, else a truck when one is needed. The stockpiles must hold all it takes.
/datum/agent_character/disconnect/away/proc/wanted_design(obj/structure/car_workshop/W)
	var/mob/living/human/H = body
	if (!(locate(/obj/structure/cable) in range(1, W)))
		return null
	for (var/list/row in map.faction_open_plans(H.civilization)) // faction_plans.dm
		if (row["kind"] != "vehicle" || !faction_plan_place_fits(row, W) || faction_plan_progress(row) || !faction_press_builds(W, row["code"]))
			continue
		var/claimant = faction_plan_claimant(row)
		if (claimant && claimant != owner)
			continue
		var/refusal = W.sheet_project_refusal(H, row["code"])
		var/lack = refusal ? null : stores_lack(row["code"])
		row["note"] = refusal || (lack ? "Waiting for [lack] in the stockpiles." : null)
		if (!row["note"])
			return row["code"]
	if (!("car" in W.sheet_axes()))
		return null
	var/list/need = away_truck_need(H.civilization, H.z)
	if (!need || away_truck_owned(H.civilization, H.z))
		return null
	var/list/fuels = stored_fuels()
	var/datum/vehicle_draught/D = fuels.len ? away_truck_design(need, fuels) : null
	var/code = D?.to_code()
	qdel(D)
	return code && !stores_lack(code) && !W.sheet_project_refusal(H, code) ? code : null

/// TRUE when a vehicle plan may be built at W: it is marked there, or for no workshop in particular.
/proc/faction_plan_place_fits(list/row, obj/structure/W)
	if (!row["z"] || (row["x"] == W.x && row["y"] == W.y && row["z"] == W.z))
		return TRUE
	var/turf/marked = locate(row["x"], row["y"], row["z"])
	// any storey: a marked workshop is a workshop on any storey
	return row["z"] == W.z && !faction_works_on(marked)

/// Works out the next step at the faction's workshops. Returns TRUE when site is set.
/datum/agent_character/disconnect/away/proc/find_vehicle_work()
	SET_WEAK(work_spot, null)
	for (var/obj/structure/W as anything in faction_presses() + faction_slipways() + faction_rail_works())
		if (!workshop_usable(W) || !workshop_step(W))
			continue
		SET_WEAK(work_spot, W)
		task = "vehicle"
		return TRUE
	return FALSE

/// Sets works_step for W: what it needs next that this member can bring. Returns FALSE when there is nothing.
/datum/agent_character/disconnect/away/proc/workshop_step(obj/structure/car_workshop/W)
	if (istype(W, /obj/structure/slipway))
		return slipway_step(W)
	if (istype(W, /obj/structure/car_workshop/airship_yard))
		return airship_yard_step(W)
	if (istype(W, /obj/structure/car_workshop/rover_bay))
		return rover_bay_step(W) // faction_away_rovers.dm
	if (istype(W, /obj/structure/rail_works))
		return rail_works_step(W)
	works_step = null
	works_want = null
	if (!W.sheet_project)
		works_code = wanted_design(W)
		if (!works_code)
			return FALSE
		works_step = "sheet"
		return !!find_works_item()
	if (W.project_finished())
		works_step = "roll out"
		return TRUE
	return works_bring(W, engine_parts_total(W.sheet_piece_engines(W.project_done + 1)), W.project_needed())

/// Sets works_step for the next piece at W, which takes parts from its fitter and the materials in needed. Returns FALSE when this member can bring nothing for it.
/datum/agent_character/disconnect/away/proc/works_bring(obj/structure/W, list/parts, list/needed)
	for (var/part in parts)
		if (works_parts_near(W, part) < parts[part])
			works_step = "parts"
			works_want = part
			return !!find_works_item()
	works_step = "pay"
	for (var/key in needed)
		works_want = key
		if (find_works_item())
			return TRUE
	return FALSE

/// TRUE when I is a metal machine part of type path, which an engine takes.
/proc/away_metal_part(obj/item/machine_part/I, path)
	return istype(I, path) && I.part_is_metal()

/// How many metal parts of this type lie at the workshop stand or are carried.
/datum/agent_character/disconnect/away/proc/works_parts_near(obj/structure/W, part)
	. = 0
	var/turf/T = works_turf(W)
	for (var/obj/item/I in (T ? T.contents : list()) + body.contents)
		if (away_metal_part(I, part))
			.++

/// The tile they work from: the same one each time while it stays free.
/datum/agent_character/disconnect/away/proc/works_turf(obj/structure/W)
	var/list/stands = workshop_stands(W)
	if (!(works_stand in stands))
		works_stand = stands.len ? stands[1] : null
	return works_stand

/// TRUE when I is what the present step takes.
/datum/agent_character/disconnect/away/proc/works_item_fits(obj/item/I)
	if (QDELETED(I) || has_failed(I))
		return FALSE
	switch (works_step)
		if ("turn")
			return is_tool(I, TOOL_WRENCH)
		if ("sheet")
			var/obj/item/ship_draught/S = I
			return istype(S) ? (!S.draught_code || S.draught_code == works_code) : !!build_recipe(I, /obj/item/ship_draught)
		if ("parts")
			return away_metal_part(I, works_want)
		if ("load")
			return works_want == "wheels" ? !!build_recipe(I, /obj/structure/vehicleparts/movement) : away_stock_key(works_type, I) == works_want
		if ("pay")
			if (works_want == "wheels")
				return !!build_recipe(I, /obj/structure/vehicleparts/movement)
			return istype(I, /obj/item/stack) && piece_material(I) == works_want
	return FALSE

/// What the step takes: in hand, else the nearest in a stockpile.
/datum/agent_character/disconnect/away/proc/find_works_item()
	var/mob/living/human/H = body
	for (var/obj/item/I in list(H.get_active_hand(), H.get_inactive_hand()))
		if (works_item_fits(I))
			return I
	var/best = INFINITY
	var/turf/stand = works_stand
	for (var/obj/item/I in stored_items())
		var/dist = away_dist(I, H)
		if (dist < best && I.loc != stand && !claimed(I) && works_item_fits(I))
			best = dist
			. = I

// --- Doing it --------------------------------------------------------------------------------

/// TRUE while the workshop still has a step for this member.
/datum/agent_character/disconnect/away/proc/vehicle_wanted()
	return !QDELETED(work_spot) && may_do("vehicles") && workshop_usable(work_spot) && works_step

/// One step of vehicle building: fetch, walk to the workshop, then use it.
/datum/agent_character/disconnect/away/proc/work_vehicle()
	var/mob/living/human/H = body
	var/obj/structure/W = work_spot
	if (tool && put_away_tool())
		return
	if (works_step == "roll out")
		// The key needs a free hand.
		if (put_away_stock())
			return
	else
		if (stock && (QDELETED(stock) || (stock.loc != H && !away_goods_loose(stock)) || !works_item_fits(stock)))
			var/obj/item/old = stock
			SET_WEAK(stock, null)
			if (!QDELETED(old) && old.loc == H && stash(old))
				return
		if (!stock)
			SET_WEAK(stock, find_works_item())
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
	var/turf/stand = works_turf(W)
	if (!stand)
		drop_site()
	else if (!stands_on(stand))
		walk_short_route(stand, W)
	else
		use_workshop(W)

/// Does the step at the workshop in the background. Danger moves the worker, which ends it.
/datum/agent_character/disconnect/away/proc/use_workshop(obj/structure/W)
	set waitfor = FALSE
	busy = TRUE
	try
		usr = body
		var/done = workshop_action(W)
		if (still_registered())
			if (!done)
				note_failed(W)
			else if (!QDELETED(W) && !workshop_step(W))
				SET_WEAK(work_spot, null)
	catch (var/exception/E)
		busy = FALSE
		throw E
	busy = FALSE

/// Returns TRUE when the step was done.
/datum/agent_character/disconnect/away/proc/workshop_action(obj/structure/car_workshop/W)
	var/mob/living/human/H = body
	if (works_step == "parts")
		var/obj/item/I = stock
		SET_WEAK(stock, null)
		return H.unEquip(I) && I.loc == get_turf(H)
	if (istype(W, /obj/structure/slipway))
		return slipway_action(W)
	if (istype(W, /obj/structure/car_workshop/airship_yard))
		return airship_yard_action(W)
	if (istype(W, /obj/structure/car_workshop/rover_bay))
		return rover_bay_action(W)
	if (istype(W, /obj/structure/rail_works))
		return rail_works_action(W)
	switch (works_step)
		if ("sheet")
			return draw_and_lay_down(W)
		if ("pay")
			if (works_want == "wheels")
				return fit_wheel(W)
			var/done = W.project_done
			var/list/before = W.project_paid.Copy()
			W.project_add(H, stock)
			return W.project_done > done || W.project_paid[works_want] > before[works_want]
		if ("roll out")
			var/obj/structure/vehicleparts/axis/A = W.roll_out_sheet_project(H)
			if (!A)
				return FALSE
			vehicles_built++
			take_vehicle_key(A, get_turf(W))
			return TRUE
	return FALSE

/// Draws the vehicle on a design sheet, made from the planks in hand if need be, and lays it down.
/datum/agent_character/disconnect/away/proc/draw_and_lay_down(obj/structure/car_workshop/W)
	var/mob/living/human/H = body
	var/obj/item/ship_draught/S = W.sheet_project_refusal(H, works_code) ? null : drawn_sheet_in_hand()
	if (!S)
		return FALSE
	W.lay_down_sheet(H, S.draught_code, H.civilization)
	SET_WEAK(stock, null)
	stash_anywhere(S)
	return TRUE

/// The design sheet in hand with works_code drawn on it, or null.
/datum/agent_character/disconnect/away/proc/drawn_sheet_in_hand()
	var/obj/item/ship_draught/S = blank_sheet_in_hand()
	if (!S || S.loc != body)
		return null
	if (!S.draught_code)
		var/list/K = draught_kinds[design_code_kind(works_code)]
		var/datum/D = call(K["read"])(works_code)
		call(S, K["take"])(D)
		qdel(D)
	return S

/// The design sheet in hand, made from the planks in hand if need be, or null.
/datum/agent_character/disconnect/away/proc/blank_sheet_in_hand()
	var/mob/living/human/H = body
	if (istype(stock, /obj/item/ship_draught))
		return stock
	var/obj/item/stack/wood = stock
	var/datum/stack_recipe/R = build_recipe(wood, /obj/item/ship_draught)
	if (!R || !hand_free())
		return null
	wood.produce_recipe(R, 1, H)
	for (var/obj/item/ship_draught/made in list(H.get_active_hand(), H.get_inactive_hand()) + H.loc.contents)
		if (!made.draught_code && (made.loc == H || bring_to_hand(made)))
			if (!QDELETED(wood))
				SET_WEAK(spare_stock, wood)
			SET_WEAK(stock, made)
			return made
	return null

/// Makes one wheel from the steel in hand and fits it.
/datum/agent_character/disconnect/away/proc/fit_wheel(obj/structure/car_workshop/W)
	var/mob/living/human/H = body
	var/obj/item/stack/S = stock
	var/datum/stack_recipe/R = build_recipe(S, /obj/structure/vehicleparts/movement)
	if (!R)
		return FALSE
	S.produce_recipe(R, 1, H)
	for (var/obj/structure/vehicleparts/movement/wheel in range(1, H))
		if (wheel.type == /obj/structure/vehicleparts/movement && !wheel.axis && !wheel.connected && !wheel.broken && !wheel.anchored)
			W.MouseDrop_T(wheel, H) // dragged onto the workshop
			return QDELETED(wheel)
	return FALSE

/// Takes up the new vehicle's key, for the nearest stockpile, where the next driver finds it.
/datum/agent_character/disconnect/away/proc/take_vehicle_key(obj/structure/vehicleparts/axis/A, turf/T)
	for (var/obj/item/vehicle_key/K in storey_contents(T, body))
		if (K.vehicle_id == A.keyed_vehicle_id && bring_to_hand(K))
			stash_anywhere(K)
			return

/// The nearest stockpile of any kind with room for I: for keys and design sheets, which no kind lists. Null when there is none.
/datum/agent_character/disconnect/away/proc/any_store_for(obj/item/I, ground = FALSE)
	var/mob/living/human/H = body
	var/best = INFINITY
	for (var/list/row in map.faction_stockpiles(H.civilization))
		var/dist = get_dist(H, locate(row["x1"], row["y1"], row["z"])) + away_stairs_dist(H, row["storey"])
		if ((ground && row["storey"]) || row["z"] != H.z || (row["kind"] in faction_work_area_kinds()) || dist >= best || !length(store_tiles(row, I)))
			continue
		best = dist
		. = row

/// Makes I, in hand, the load for the nearest stockpile of any kind.
/datum/agent_character/disconnect/away/proc/stash_anywhere(obj/item/I)
	var/list/row = any_store_for(I)
	if (row)
		store = row
		SET_WEAK(haul_load, I)
		stashing = TRUE

#undef AWAY_TRUCK_GOODS
#undef AWAY_TRUCK_TILES
#undef AWAY_TRUCK_MARGIN
#undef AWAY_TRUCK_TRIPS
#undef AWAY_TRUCK_HOLD
#undef AWAY_TRUCK_CC_STEP
#undef AWAY_TRUCK_CC_MAX
#undef AWAY_WORKSHOP_SIGHT
