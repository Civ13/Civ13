// Trains built by members working while away (docs/faction-plans.md). A train
// sheet posted on the faction's work board is built at a rail works
// (1713/train_works.dm) by the works' own rules: its stock is filled from the
// stockpiles with what the sheet costs, then the train is laid out on the track
// in front of it. An ordered rail works is built beside straight track the
// longest posted train fits on. The train is left where it is built, cold and empty.
// Only posted sheets are built; workers never choose to build a train.

#define AWAY_RAIL_TRIES 60 // places a train is tried on, nearest first

// --- The track -------------------------------------------------------------------------------

/// The way along the track to build the train D from the works W, or null.
/proc/rail_works_heading(datum/train_draught/D, obj/structure/rail_works/W)
	for (var/heading in W.headings())
		if (!W.track_problem(D, heading))
			return heading
	return null

/// The way a rail works on T must face for a train like code, or null.
/proc/rail_works_way(code, turf/T)
	var/static/obj/structure/rail_works/trial
	if (QDELETED(trial))
		trial = new(null)
		trial.should_save = FALSE
	var/datum/train_draught/D = train_draught_from_code(code)
	if (!D)
		return null
	// Set on the tile only while the works' own rules look along the track, with no wait.
	trial.loc = T
	for (var/way in list(SOUTH, NORTH, EAST, WEST))
		trial.dir = way
		if (rail_works_heading(D, trial))
			. = way
			break
	trial.loc = null
	qdel(D)

/// The code of the longest train on the faction's board, or of a ready-made one when there is none.
/datum/agent_character/disconnect/away/proc/longest_train()
	var/mob/living/human/H = body
	var/most = 0
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] != "vehicle" || design_code_kind(row["code"]) != "TRAIN")
			continue
		var/datum/train_draught/D = train_draught_from_code(row["code"])
		if (D && D.total_tiles() > most)
			most = D.total_tiles()
			. = row["code"]
		qdel(D)
	if (.)
		return
	var/list/examples = train_draught_examples()
	var/datum/train_draught/first = examples[1]
	. = first.to_code()
	for (var/datum/train_draught/D in examples)
		qdel(D)

/// The tile to build row's rail works on, or null.
/datum/agent_character/disconnect/away/proc/find_rail_site(list/row)
	var/mob/living/human/H = body
	var/datum/away_ground/G = new(home, site_reach(), H.civilization)
	var/list/middles = store_middles()
	var/code = longest_train()
	var/list/places = list()
	for (var/turf/railed as anything in block(locate(G.x0, G.y0, G.z), locate(G.x0 + G.w - 1, G.y0 + G.h - 1, G.z)))
		if (!(locate(/obj/structure/rails) in railed)) // any storey: track_problem() keeps to the ground
			continue
		for (var/way in cardinal)
			var/turf/T = get_step(get_step(railed, way), way)
			if (T && !places[T] && G.clear(T.x, T.y, T.x, T.y) && !away_site_refused(row, T))
				places[T] = get_dist(away_nearest(middles, T), T) + 1
		CHECK_TICK
	for (var/i in 1 to AWAY_RAIL_TRIES)
		var/turf/best
		for (var/turf/T as anything in places)
			if (!best || places[T] < places[best])
				best = T
		if (!best)
			return null
		places -= best
		if (rail_works_way(code, best) && site_open(best) && (best == get_turf(H) || plan_short_route(best, best)))
			return best
		CHECK_TICK
	return null

// --- The works -------------------------------------------------------------------------------

/// The faction's rail works in this land: those its members built and those its plans name.
/datum/agent_character/disconnect/away/proc/faction_rail_works()
	var/mob/living/human/H = body
	var/list/found = map.faction_works_standing(H.civilization, /obj/structure/rail_works)
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] == "vehicle" && row["z"])
			for (var/obj/structure/rail_works/W in locate(row["x"], row["y"], row["z"])) // any storey: rail_works_usable() keeps to the ground
				found |= W
	. = list()
	for (var/obj/structure/rail_works/W as anything in found)
		if (W.z == H.z)
			. += W

/// TRUE when a worker may use the works W.
/datum/agent_character/disconnect/away/proc/rail_works_usable(obj/structure/rail_works/W)
	return !QDELETED(W) && !W.busy && !storey_of(W) && site_open(W) && length(workshop_stands(W))

/// The posted train to build at W now, or null. The caller owns it. Sets works_code and works_row.
/datum/agent_character/disconnect/away/proc/wanted_train(obj/structure/rail_works/W)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization)) // faction_plans.dm
		if (row["kind"] != "vehicle" || design_code_kind(row["code"]) != "TRAIN" || !faction_plan_place_fits(row, W) || faction_plan_progress(row))
			continue
		var/claimant = faction_plan_claimant(row)
		if (claimant && claimant != owner)
			continue
		var/datum/train_draught/D = train_draught_from_code(row["code"])
		var/refusal = W.draught_refusal(H, D)
		if (!refusal && !rail_works_heading(D, W))
			refusal = W.track_problem(D, W.headings()[1])
		if (!refusal)
			var/lack = yard_lack(W, W.stock, D.costs())
			refusal = lack ? "Waiting for [lack] in the stockpiles." : null
		row["note"] = refusal
		if (!refusal)
			works_code = row["code"]
			works_row = row
			return D
		qdel(D)
	return null

/// Sets works_step for the works W. Returns FALSE when there is nothing for this member to do.
/datum/agent_character/disconnect/away/proc/rail_works_step(obj/structure/rail_works/W)
	works_step = null
	works_want = null
	var/datum/train_draught/D = wanted_train(W)
	if (!D)
		return FALSE
	var/list/costs = D.costs()
	qdel(D)
	var/filled = yard_filled(W.type, W.stock, costs)
	if (!filled)
		return !isnull(filled)
	works_step = "sheet"
	return !!find_works_item()

/// Does the step at the works W. Returns TRUE when it was done.
/datum/agent_character/disconnect/away/proc/rail_works_action(obj/structure/rail_works/W)
	var/mob/living/human/H = body
	switch (works_step)
		if ("load")
			var/datum/train_draught/D = train_draught_from_code(works_code)
			var/list/costs = D?.costs()
			qdel(D)
			return length(costs) && W.take_stock(stock, works_want, costs[works_want] - (W.stock[works_want] || 0)) > 0
		if ("sheet")
			var/obj/item/ship_draught/sheet = drawn_sheet_in_hand()
			var/datum/train_draught/D = sheet?.train_draught()
			var/heading = D ? rail_works_heading(D, W) : null
			var/blocked = FALSE
			for (var/turf/T in heading ? W.train_turfs(D, heading) : null)
				for (var/turf/under in train_platform_tiles(T, heading))
					if (locate(/mob/living) in under) // any storey: nobody is built into a car
						blocked = TRUE
			qdel(D)
			if (blocked)
				works_row["note"] = "It can be built once everybody stands clear of the track."
				return FALSE
			if (!heading)
				return FALSE
			var/obj/structure/trains/head = W.lay_train_sheet(H, sheet, heading)
			if (!still_registered())
				return !!head
			if (head)
				vehicles_built++
			SET_WEAK(stock, null)
			stash_anywhere(sheet)
			return !!head
	return FALSE

#undef AWAY_RAIL_TRIES
