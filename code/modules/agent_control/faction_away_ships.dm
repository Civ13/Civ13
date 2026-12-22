// Ships, for an away worker (faction_away_work.dm): a ship sheet posted on the
// faction's work board (faction_plans.dm) is built at the faction's slipway and
// launched, as a player does it (naval/slipway_draught.dm).
//
// The steps are those of the vehicle job (faction_away_vehicles.dm), which hands a
// slipway over to the procs here. The post is turned to the water with a wrench if
// it has to be, the sheet is drawn and pinned to it, and each piece is paid for at
// the post from the stockpiles, engines with their machine parts. When the last is
// fitted she is launched, once nobody stands on her. Workers don't sail her.
//
// A slipway itself is ordered like any workshop (faction_orders.dm). Its place is
// one with open water ahead for the biggest ship on the board.

#define AWAY_SLIP_SHORE 12 // tiles ahead of the post that may be land
#define AWAY_SLIP_TRIES 60 // places a ship is tried on, nearest first

// --- The berth ---------------------------------------------------------------------------

/// Why the ship D could not be built at a slipway standing on T and facing way, or null.
/proc/slipway_refusal_at(datum/ship_draught/D, turf/T, way)
	var/static/obj/structure/slipway/trial
	if (QDELETED(trial))
		trial = new(null)
		trial.should_save = FALSE
	// Set on the tile only while the slipway's own rules look round it, with no wait.
	trial.dir = way
	trial.loc = T
	. = trial.draught_refusal(D)
	trial.loc = null

/// The ways a slipway on T would face water, the way it is built facing first, or null.
/proc/slipway_water_ahead(turf/T)
	for (var/way in list(SOUTH, NORTH, EAST, WEST))
		var/turf/ahead = T
		for (var/i in 1 to AWAY_SLIP_SHORE)
			ahead = get_step(ahead, way)
			if (!ahead)
				break
			if (istype(ahead, /turf/floor/beach/water))
				LAZYADD(., way)
				break

/// The way a slipway on T must face for the ship D, or null.
/proc/slipway_way(datum/ship_draught/D, turf/T)
	for (var/way in slipway_water_ahead(T))
		if (!slipway_refusal_at(D, T, way))
			return way
	return null

/// The biggest ship on the faction's board, or a rowing galley when there is none. The caller deletes it.
/datum/agent_character/disconnect/away/proc/biggest_ship()
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization))
		var/datum/ship_draught/D = row["kind"] == "vehicle" && design_code_kind(row["code"]) == "SHIP" ? ship_draught_from_code(row["code"]) : null
		if (!D)
			continue
		var/datum/ship_draught/best = .
		if (best && best.hull_tiles() >= D.hull_tiles())
			qdel(D)
			continue
		qdel(best)
		. = D
	if (!.)
		var/list/examples = ship_draught_examples()
		. = examples[1]
		for (var/i in 2 to examples.len)
			qdel(examples[i])

/// The tile to build row's slipway on, or null.
/datum/agent_character/disconnect/away/proc/find_slipway_site(list/row)
	var/mob/living/human/H = body
	var/datum/away_ground/G = new(home, site_reach(), H.civilization)
	var/list/middles = store_middles()
	var/datum/ship_draught/D = biggest_ship()
	var/list/places = list()
	for (var/turf/T as anything in block(locate(G.x0, G.y0, G.z), locate(G.x0 + G.w - 1, G.y0 + G.h - 1, G.z)))
		if (!G.clear(T.x, T.y, T.x, T.y) || away_site_refused(row, T))
			continue
		if (slipway_water_ahead(T))
			places[T] = get_dist(away_nearest(middles, T), T)
		CHECK_TICK
	for (var/i in 1 to AWAY_SLIP_TRIES)
		var/turf/best
		for (var/turf/T as anything in places)
			if (!best || places[T] < places[best])
				best = T
		if (!best)
			break
		places -= best
		if (slipway_way(D, best) && site_open(best) && (best == get_turf(H) || plan_short_route(best, best)))
			. = best
			break
		CHECK_TICK
	qdel(D)

// --- The slipways ----------------------------------------------------------------------------

/// The faction's slipways within reach, nearest first: those its members built and those its plans name.
/datum/agent_character/disconnect/away/proc/faction_slipways()
	var/mob/living/human/H = body
	var/list/found = map.faction_works_standing(H.civilization, /obj/structure/slipway)
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] == "vehicle" && row["z"])
			for (var/obj/structure/slipway/S in locate(row["x"], row["y"], row["z"])) // any storey: slipway_usable() keeps to the ground
				found |= S
	. = list()
	for (var/obj/structure/slipway/S as anything in found)
		if (S.z != H.z)
			continue
		var/at = 1
		for (var/obj/structure/slipway/other as anything in .)
			if (get_dist(other, H) <= get_dist(S, H))
				at++
		. += null
		for (var/i = length(.), i > at, i--)
			.[i] = .[i - 1]
		.[at] = S

/// The faction's plan whose ship lies on S's berth, or null.
/datum/agent_character/disconnect/away/proc/slipway_plan(obj/structure/slipway/S)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization))
		var/list/at = row["at"]
		if (islist(at) && at.len == 3 && at[1] == S.x && at[2] == S.y && at[3] == S.z && row["code"] == S.draught_code)
			return row
	return null

/// TRUE when a worker may use S: free, or building a ship for the faction.
/datum/agent_character/disconnect/away/proc/slipway_usable(obj/structure/slipway/S)
	if (QDELETED(S) || S.busy || storey_of(S) || !site_open(S) || !length(workshop_stands(S)))
		return FALSE
	return S.design ? (S.draught_code && slipway_plan(S)) : !S.hauled_hull()

/// The ship sheet to lay down at S now, or null. Sets works_step to "turn" when S must face another way first.
/datum/agent_character/disconnect/away/proc/wanted_ship(obj/structure/slipway/S)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] != "vehicle" || design_code_kind(row["code"]) != "SHIP" || !faction_plan_place_fits(row, S) || faction_plan_progress(row))
			continue
		var/claimant = faction_plan_claimant(row)
		if (claimant && claimant != owner)
			continue
		var/datum/ship_draught/D = ship_draught_from_code(row["code"])
		var/refusal = D ? draught_research_refusal(D, H) || S.draught_refusal(D) : "The sheet cannot be read."
		var/way = refusal && D && !draught_research_refusal(D, H) ? slipway_way(D, get_turf(S)) : null
		qdel(D)
		var/lack = refusal && !way ? null : stores_lack(row["code"])
		if (lack)
			row["note"] = "Waiting for [lack] in the stockpiles."
			continue
		if (way)
			works_step = "turn"
			if (find_works_item())
				row["note"] = null
				return row["code"]
			row["note"] = "Waiting for a wrench in a stockpile, to turn the slipway to face [dir2text(way)]."
			continue
		row["note"] = refusal
		if (!refusal)
			works_step = "sheet"
			return row["code"]
	return null

/// Sets works_step for S: what it needs next that this member can bring. Returns FALSE when there is nothing.
/datum/agent_character/disconnect/away/proc/slipway_step(obj/structure/slipway/S)
	works_step = null
	works_want = null
	if (!S.design)
		works_code = wanted_ship(S)
		return works_code && !!find_works_item()
	if (S.finished())
		works_step = "roll out"
		return TRUE
	return works_bring(S, engine_parts_total(draught_piece_engines(S.draught_plan(), S.pieces_done + 1)), S.still_needed())

/// Does the step at the slipway. Returns TRUE when it was done.
/datum/agent_character/disconnect/away/proc/slipway_action(obj/structure/slipway/S)
	var/mob/living/human/H = body
	switch (works_step)
		if ("turn")
			var/way = S.dir
			S.attackby(stock, H)
			return S.dir != way
		if ("sheet")
			var/obj/item/ship_draught/sheet = drawn_sheet_in_hand()
			var/datum/ship_draught/D = sheet?.draught()
			if (!D || S.draught_refusal(D) || draught_research_refusal(D, H))
				qdel(D)
				return FALSE
			S.pin_draught(H, D)
			qdel(D)
			SET_WEAK(stock, null)
			stash_anywhere(sheet)
			return TRUE
		if ("pay")
			var/done = S.pieces_done
			var/before = S.paid[works_want]
			S.add_draught_piece(H, stock)
			return S.pieces_done > done || S.paid[works_want] > before
		if ("roll out")
			return launch_ship(S)
	return FALSE

/// Launches the finished ship on S and records her for the faction. Returns TRUE when she is afloat.
/datum/agent_character/disconnect/away/proc/launch_ship(obj/structure/slipway/S)
	var/mob/living/human/H = body
	var/list/row = slipway_plan(S)
	var/datum/slipway_design/draught/P = S.draught_plan()
	var/list/berth = P ? S.draught_berth(P.draught) : null
	for (var/turf/T in berth)
		if (away_player_near(T) || (locate(/mob/living) in T)) // any storey: she would carry off whoever is aboard, on any deck
			row["note"] = "She is finished, and waits for everybody to stand clear of her before she is launched."
			return FALSE
	var/code = S.draught_code
	var/obj/structure/hull_tiller/tiller = S.launch() // or the reason she stayed
	if (S.draught_code) // still on the ways
		row["note"] = istext(tiller) ? tiller : null
		return FALSE
	vehicles_built++
	if (istype(tiller))
		map.record_faction_ship(H.civilization, tiller, code, H)
		log_game("[key_name(H)] launched the [tiller.craft?.name] from [S] at [S.x],[S.y],[S.z] while away.")
	return TRUE

#undef AWAY_SLIP_SHORE
#undef AWAY_SLIP_TRIES
