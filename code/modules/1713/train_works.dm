// ============================================================
// The rail works (docs/train-sheets.md)
// ------------------------------------------------------------
// An erecting shop for whole trains. Build it facing the track with one
// tile between it and the rails, like the rail warehouse office. Feed it
// iron, steel, wood, glass and cloth, then use a train sheet (train_draught.dm)
// on it: it refuses a sheet whose checks fail, research it lacks, stock it
// lacks and track that is not straight and clear for the whole train, and
// otherwise, after the work is done, lays the train out on the track with
// its front car on the rail tile in front of the works, heading the way the
// builder chose along the line, and couples the cars together in order.
//
// With a blank sheet of paper in hand, "Draw the train on the track" draws
// the train standing on the track in front of the works onto it.
// ============================================================

#define RAIL_WORKS_REACH 6 // track tiles either side of the works' rail tile it looks along for a train to draw

/obj/structure/rail_works
	name = "rail works"
	desc = "An erecting shop for whole trains. Build it facing the track with one tile between it and the rails. Feed it iron, steel, wood, glass and cloth, then use a train sheet on it: it builds the train on the track in front of it, front car first, and couples it up."
	icon = 'icons/obj/vehicle_presses.dmi' // tests/sprites/create_vehicle_presses.py
	icon_state = "rail_works"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/list/stock = list("iron" = 0, "steel" = 0, "wood" = 0, "glass" = 0, "cloth" = 0)
	var/tmp/busy = FALSE
	var/tmp/laying_code = null // the sheet whose train is being built now

/obj/structure/rail_works/persistence_runtime_var(key)
	return key == "busy" || key == "laying_code" || ..(key)

/obj/structure/rail_works/after_load()
	..()
	busy = FALSE
	icon = initial(icon)
	icon_state = initial(icon_state)

// The rail tile the train's front car is built on.
/// Returns the turf two steps in front of the works, where the train is built.
/obj/structure/rail_works/proc/centre()
	return get_step(get_step(src, dir), dir)

// The two ways along the track a train can be built heading.
/// Returns the two directions a train can be built heading in, to the sides of the works.
/obj/structure/rail_works/proc/headings()
	return list(turn(dir, 90), turn(dir, -90))

/// Returns the stock key for the item I (iron, steel, wood, glass or cloth), or null when it is not stocked.
/obj/structure/rail_works/proc/stock_key(obj/item/I)
	if (istype(I, /obj/item/stack/material/iron)) return "iron"
	if (istype(I, /obj/item/stack/material/steel)) return "steel"
	if (istype(I, /obj/item/stack/material/wood)) return "wood"
	if (istype(I, /obj/item/stack/material/glass)) return "glass"
	if (is_cloth_sheet(I)) return "cloth"
	return null

/// Returns the stock capacity for the material key.
/obj/structure/rail_works/proc/stock_cap(key)
	return key == "cloth" ? 400 : 1500

/// Returns a text listing the materials in stock.
/obj/structure/rail_works/proc/stock_text()
	var/list/parts = list()
	for (var/key in stock)
		parts += "[stock[key] || 0] [key]"
	return english_list(parts)

/obj/structure/rail_works/examine(mob/user)
	..()
	to_chat(user, "It holds [stock_text()].")

/obj/structure/rail_works/attackby(obj/item/I, mob/living/human/H)
	if (busy || QDELETED(I) || !istype(H) || !Adjacent(H))
		return ..()
	var/obj/item/ship_draught/S = I
	if (istype(S) && S.train_draught_kind())
		build_from_sheet(H, S)
		return
	var/key = stock_key(I)
	if (key)
		var/obj/item/stack/ST = I
		if ((stock[key] || 0) >= stock_cap(key))
			to_chat(H, SPAN_WARNING("\The [src] holds all the [key] it can."))
			return
		var/payment = take_stock(ST, key)
		if (payment)
			to_chat(H, SPAN_NOTICE("You stock \the [src] with [payment] [key]. It holds [stock_text()]."))
		return
	return ..()

/// Puts up to most of the stack S into the stock as key, as far as there is room. Returns the amount taken.
/obj/structure/rail_works/proc/take_stock(obj/item/stack/S, key, most = INFINITY)
	var/payment = min(S.amount, stock_cap(key) - (stock[key] || 0), most)
	if (payment <= 0 || !S.use(payment))
		return 0
	stock[key] = (stock[key] || 0) + payment
	return payment

/obj/structure/rail_works/attack_hand(mob/living/human/H)
	var/datum/vehicle_bay_use/use = new(src, H)
	if (busy || !use.current())
		return
	var/facing = dir
	var/materials = stock_text()
	var/obj/structure/trains/head = train_in_front()
	var/turf/train_tile = get_turf(head)
	var/list/rows = list(
		picker_option("Draw the train on the track", head ? "Draw the [head.name] and its train onto blank paper in hand." : "A train on the track and blank paper in hand are needed.", /obj/item/ship_draught, value = "draw"),
		picker_option("Unload stock", "Set every material down in stacks by the works.", /obj/item/stack/material/steel, value = "unload"))
	var/classic_message = "It holds [materials]. Use a train sheet on the works to build its train on the track in front of it: the front car is built on the rail tile two tiles out, and the rest of the train behind it along the line. Draw one on a design sheet with \"Draw a train on the sheet\"."
	var/choice = pick_option(H, "It holds [materials]. Use a train sheet here to build its front car on the rail tile two tiles out.", name, rows, classic_message = classic_message)
	if (!choice || !use.current() || busy || dir != facing)
		return
	if (choice == "unload" && stock_text() == materials)
		unload()
	else if (choice == "draw" && train_in_front() == head && get_turf(head) == train_tile)
		draw_train(use, head)

/// Drops all stocked materials as stacks on the turf.
/obj/structure/rail_works/proc/unload()
	var/list/paths = list("iron" = /obj/item/stack/material/iron, "steel" = /obj/item/stack/material/steel, "wood" = /obj/item/stack/material/wood, "glass" = /obj/item/stack/material/glass, "cloth" = /obj/item/stack/material/cloth)
	var/turf/site = get_turf(src)
	if (!site)
		return
	for (var/key in paths)
		var/obj/item/stack/path = paths[key]
		while ((stock[key] || 0) > 0)
			// Set the amount before spawning: construction may merge it into an existing pile.
			var/count = min(stock[key], initial(path.max_amount))
			var/obj/item/stack/S = new path(site, count)
			stock[key] -= count
			if (!QDELETED(S))
				S.update_icon()

/obj/structure/rail_works/Destroy()
	busy = FALSE
	return ..()

/// Returns the list of research names H lacks to build the draught D.
/obj/structure/rail_works/proc/missing_research(mob/living/human/H, datum/train_draught/D)
	. = list()
	if ((istype(src, /obj/structure/rail_works/practice)) && tutorial_workshop_access(H, src))
		return
	for (var/node_id in D.nodes())
		if (!H || !map || !research_node_known(H, node_id))
			var/datum/research_node/N = get_research_node(node_id)
			. += N ? N.name : node_id

/// Returns the list of material shortages for building the draught D.
/obj/structure/rail_works/proc/shortages(datum/train_draught/D)
	. = list()
	var/list/costs = D.costs()
	for (var/key in costs)
		if ((stock[key] || 0) < costs[key])
			. += "[costs[key] - (stock[key] || 0)] more [key]"

// Why the works will not take on this sheet at all, or null.
/// Returns text saying why the sheet cannot be built by H whatever is in stock, or null when it can.
/obj/structure/rail_works/proc/draught_refusal(mob/living/human/H, datum/train_draught/D)
	if (istype(src, /obj/structure/rail_works/practice) && !tutorial_workshop_access(H, src))
		return "Only your own practice rail works can build here."
	if (!D)
		return "The sheet cannot be read."
	var/list/errors = D.problems()
	if (errors.len)
		var/list/first = list()
		for (var/i = 1, i <= min(errors.len, 3), i++)
			var/t = errors[i]
			if (copytext(t, -1) == ".")
				t = copytext(t, 1, -1)
			first += t
		return "The sheet's checks fail, so the works will not build it: [jointext(first, "; ")][errors.len > 3 ? "; and [errors.len - 3] more" : ""]. Fix the drawing first."
	var/list/research = missing_research(H, D)
	if (research.len)
		return "[english_list(research)] research [research.len == 1 ? "is" : "are"] required to build the [D.name]."
	return null

/// Returns text saying why the sheet cannot be built by H, or null when it can.
/obj/structure/rail_works/proc/sheet_refusal(mob/living/human/H, datum/train_draught/D)
	. = draught_refusal(H, D)
	if (.)
		return
	var/list/short = shortages(D)
	if (short.len)
		return "The [D.name] costs [D.costs_text()]. The works needs [english_list(short)]."
	return null

// The rail tiles the whole train covers, front first, or null when the
// track runs out.
/// Returns the list of turfs the train of draught D would cover heading in heading, or null when it runs off the map.
/obj/structure/rail_works/proc/train_turfs(datum/train_draught/D, heading)
	. = list()
	var/turf/T = centre()
	var/tiles = D.total_tiles()
	for (var/i in 1 to tiles)
		if (!T)
			return null
		. += T
		T = get_step(T, OPPOSITE_DIR(heading))

// Why the train cannot be laid out heading that way, or null.
/// Returns text saying why the train of draught D cannot be built heading in heading, or null when the track is fine.
/obj/structure/rail_works/proc/track_problem(datum/train_draught/D, heading)
	if (!isturf(loc))
		return "The works must stand on the ground."
	if (!(heading in cardinal))
		return "Choose a way along the track."
	var/list/turfs = train_turfs(D, heading)
	if (!turfs)
		return "The track in front of the works runs off the map before the [D.total_tiles()] tiles the train needs."
	for (var/i in 1 to turfs.len)
		var/turf/T = turfs[i]
		if (!rail_straight_along(T, heading))
			return "The [D.name] needs [turfs.len] tiles of straight track running [dir2text(heading)] from the rail tile in front of the works; tile [i] is not straight track that way."
		for (var/obj/structure/trains/TR in storey_contents(T, src))
			return "\The [TR] is on the track the train would be built on."
		for (var/turf/S in train_platform_tiles(T, heading))
			if (!S || S.density)
				return "The train needs a clear tile either side of the track all along it; tile [i] is blocked."
			for (var/atom/movable/AM in storey_contents(S, src))
				if (AM == src)
					continue
				if (istype(AM, /obj/structure/trains) || istype(AM, /obj/structure/train_part) || istype(AM, /obj/structure/train_car_kit) || (AM.density && !isliving(AM)))
					return "\The [AM] is in the way of the train's deck."
	return null

/// Has H choose a heading and build the train described by the sheet S. Returns null when refused.
/obj/structure/rail_works/proc/build_from_sheet(mob/living/human/H, obj/item/ship_draught/S)
	var/datum/vehicle_bay_use/use = new(src, H)
	if (busy || !use.current() || QDELETED(S) || S.loc != H)
		return null
	var/facing = dir
	var/code = S.draught_code
	var/datum/train_draught/D = S.train_draught()
	var/refusal = sheet_refusal(H, D)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		qdel(D)
		return null
	var/list/rows = list()
	for (var/heading in headings())
		var/problem = track_problem(D, heading)
		rows += list(picker_option("Build it heading [dir2text(heading)]", problem ? problem : "Track clear. The front car starts ahead of the works. Engines start cold and empty.", S, value = heading))
	var/cost = "Build the [D.name], [D.cars.len] car\s and [D.total_tiles()] tiles long, for [D.costs_text()]?"
	var/heading_help = "Its front car is built on the rail tile in front of the works and the rest of it behind, along the line, coupled up and with its engines cold and empty."
	var/heading = pick_option(H, "Build [D.name], [D.cars.len] car\s and [D.total_tiles()] tiles?\n[D.costs_text()].", name, rows, classic_message = "[cost] [heading_help]")
	qdel(D)
	if (!heading || !use.current() || dir != facing || QDELETED(S) || S.draught_code != code)
		return null
	return lay_train_sheet(H, S, heading)

/// Has H build the train on sheet S, in hand, heading in heading without asking. Returns its front car, or null when refused.
/obj/structure/rail_works/proc/lay_train_sheet(mob/living/human/H, obj/item/ship_draught/S, heading)
	var/datum/vehicle_bay_use/use = new(src, H)
	if (busy || !use.current() || QDELETED(S) || S.loc != H)
		return null
	var/facing = dir
	var/code = S.draught_code
	var/datum/train_draught/D = S.train_draught()
	var/refusal = sheet_refusal(H, D) || track_problem(D, heading)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		qdel(D)
		return null
	busy = TRUE
	laying_code = code
	faction_plan_laid_by(src, code, H) // faction_plans.dm
	icon_state = "rail_works_on"
	H.visible_message("[H] sets the rail works to building \the [D.name]...", "You set the works to building the [D.name]...")
	var/completed = do_after(H, trade_time(H, 60 + 20 * D.cars.len, "mechanic"), src)
	icon_state = initial(icon_state)
	laying_code = null
	if (QDELETED(src))
		qdel(D)
		return null
	var/obj/structure/trains/head = null
	if (completed && use.current() && dir == facing && !QDELETED(S) && S.loc == H && S.draught_code == code)
		refusal = sheet_refusal(H, D) || track_problem(D, heading)
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
		else
			var/result = build_train(D, heading, H)
			if (istext(result))
				to_chat(H, SPAN_WARNING("The works could not build the [D.name]: [result]."))
			else
				head = result
				var/faction = faction_plan_finished_at(src, code, H) // faction_plans.dm
				if (faction)
					map.record_faction_train(faction, head, D.name, code, H) // faction_vehicles.dm
				log_game("[key_name(H)] built the train [D.name] ([D.cars.len] cars) at the rail works at [x],[y],[z].")
				to_chat(H, SPAN_NOTICE("The [D.name] stands on the track, coupled up and heading [dir2text(heading)]. Its engines are cold and empty: fuel and water them before driving."))
	busy = FALSE
	qdel(D)
	return head

// The last section of the car or engine whose front is front.
/// Returns the last car of the unit that starts at front.
/proc/train_unit_last(obj/structure/trains/front)
	var/obj/structure/trains/last = front
	var/list/seen = list(front)
	while (last.connected && last.connected.car_id && last.connected.car_id == front.car_id && !(last.connected in seen))
		last = last.connected
		seen += last
	return last

// Lays D out on the track and couples it: its front car, or why it could not
// be done. Spends the stock only on success.
/// Builds the train of draught D heading in heading from the stock. Returns a problem text when it cannot.
/obj/structure/rail_works/proc/build_train(datum/train_draught/D, heading, mob/living/human/builder)
	var/problem = track_problem(D, heading)
	if (problem)
		return problem
	var/list/made = list()
	var/obj/structure/trains/head = null
	var/obj/structure/trains/behind = null // the last section built so far
	var/turf/T = centre()
	for (var/kind in D.cars)
		var/list/stock_row = train_draught_stock()[kind]
		var/kit_path = stock_row ? stock_row["kit"] : /obj/structure/train_car_kit
		var/obj/structure/train_car_kit/K = new kit_path(T)
		K.set_kind(kind)
		K.furnished = TRUE
		problem = K.assembly_problem(heading)
		if (problem)
			qdel(K)
			break
		var/obj/structure/trains/front = K.assemble(heading, builder)
		if (!front)
			problem = "a car would not go together"
			break
		var/obj/structure/trains/last = train_unit_last(front)
		var/obj/structure/trains/section = front
		while (section)
			made += section
			if (section == last)
				break
			section = section.connected
		if (behind)
			behind.join_trains(FALSE, front, TRUE)
		else
			head = front
		behind = last
		T = get_step(last.loc, OPPOSITE_DIR(heading))
	if (problem)
		for (var/obj/structure/trains/M in made)
			if (!QDELETED(M))
				qdel(M)
		return problem
	var/list/costs = D.costs()
	for (var/key in costs)
		stock[key] -= costs[key]
	return head

// "Draw the train on the track": the train standing in front of the works,
// onto a blank sheet of paper in hand.
/// Returns the head of the train standing in front of the works, or null.
/obj/structure/rail_works/proc/train_in_front()
	var/turf/C = centre()
	if (!C)
		return null
	for (var/obj/structure/trains/TR in storey_contents(C, src))
		return TR.train_head()
	for (var/heading in headings())
		var/turf/T = C
		for (var/i in 1 to RAIL_WORKS_REACH)
			T = get_step(T, heading)
			if (!T)
				break
			for (var/obj/structure/trains/TR in storey_contents(T, src))
				return TR.train_head()
	return null

/// Has the operator draw the selected train on a blank sheet of paper.
/obj/structure/rail_works/proc/draw_train(datum/vehicle_bay_use/use, obj/structure/trains/head)
	var/mob/living/human/H = use.operator
	var/obj/item/weapon/paper/P = H.get_active_hand()
	if (!recipe_blank_paper(P))
		P = H.get_inactive_hand()
	if (!recipe_blank_paper(P))
		to_chat(H, SPAN_WARNING("Hold a blank sheet of paper to draw the train on."))
		return
	if (!head)
		to_chat(H, SPAN_WARNING("There is no train on the track in front of the works."))
		return
	var/survey = train_draught_survey(head)
	if (istext(survey))
		to_chat(H, SPAN_WARNING(survey))
		return
	var/datum/train_draught/D = survey
	var/facing = dir
	var/turf/train_tile = get_turf(head)
	if (!do_after(H, 50, src) || !use.current() || dir != facing || QDELETED(head) || get_turf(head) != train_tile || train_in_front() != head || !recipe_blank_paper(P) || !recipe_held(H, P))
		qdel(D)
		return
	var/obj/item/ship_draught/S = new(get_turf(H))
	S.take_train(D)
	H.drop_from_inventory(P)
	qdel(P)
	H.put_in_hands(S)
	to_chat(H, SPAN_NOTICE("You draw the [D.name] on the sheet: [D.cars.len] car\s from the front[D.left_off ? ". [D.left_off] one-tile wagon\s or engine\s are left off" : ""]."))
	qdel(D)

#undef RAIL_WORKS_REACH
