// Orders on the faction's work board that need no drawing and no chosen site
// (docs/faction-plans.md). They are plan rows like any other (faction_plans.dm):
//
//   a room       a ready drawing (room_plans.dm), or a house sheet posted without
//                pegs. Its row has no place until somebody pegs it out: a member
//                from a copy of the sheet, or a member working while away
//                (agent_control/faction_away_sites.dm).
//   a workshop   the row's kind is "works" and its code "C13WORKS/<key>": an
//                automobile workshop, an aircraft hangar and so on. It counts one
//                built when a member builds one.
//
// More in a row than faction_plans.dm lists:
//   "seek"    TRUE while members working while away may choose the place
//   "picked"  the name of the worker who chose it
//   "side"    tiles on a side a chosen place takes, for a workshop
//   "refused" places the faction turned down: list("x,y,z")
//   "room"    list(kind, size, stone, wooden) of a ready room, so its door can be turned
//   "again"   when (real time) workers may look for a place again after finding none
//   "note"    what the order is waiting for, as members read it
//   "auto"    why the faction needs it, when a worker proposed it
//
// The workshops a faction's members built are kept as places in
// recruitment_state()["works"], and are the faction's to build its plans at.

#define ORDER_REFUSED_TIME 2592000 // a workshop the faction turned down isn't proposed again for three days, in deciseconds of real time

/// The workshops that can be ordered: key -> list(name, type).
/proc/faction_works_kinds()
	var/static/list/kinds
	if (!kinds)
		kinds = list(
			"car" = list("automobile workshop", /obj/structure/car_workshop),
			"hangar" = list("aircraft hangar", /obj/structure/car_workshop/hangar),
			"airship" = list("airship yard", /obj/structure/car_workshop/airship_yard),
			"rover" = list("rover assembly bay", /obj/structure/car_workshop/rover_bay),
			"submarine" = list("submarine pen", /obj/structure/car_workshop/submarine_pen),
			"shipyard" = list("shipyard office", /obj/structure/car_workshop/shipyard),
			"slipway" = list("slipway", /obj/structure/slipway),
			"rail" = list("rail works", /obj/structure/rail_works))
	return kinds

/// The key of the workshop a plan's code orders, or null.
/proc/faction_works_key(code)
	if (design_code_kind(code) != "WORKS")
		return null
	var/key = copytext(code, findtext(code, "/") + 1)
	return faction_works_kinds()[key] ? key : null

/// The type of the workshop a plan's code orders, or null.
/proc/faction_works_type(code)
	var/key = faction_works_key(code)
	return key ? faction_works_kinds()[key][2] : null

/// What a plan is, as its line on the board says after its name.
/proc/faction_plan_sheet_name(list/row)
	if (faction_runway_size(row["code"]))
		return "runway"
	if (faction_rover_model(row["code"]))
		return "rover"
	var/list/K = draught_kinds[design_code_kind(row["code"])]
	return K ? K["name"] : "workshop"

/// TRUE when nobody has chosen where the plan goes and members working while away may.
/proc/faction_plan_unsited(list/row)
	return !!row["seek"] && !row["z"]

/// Adds an order for the workshop key, for the reason why when a worker proposes it. Returns its row, or why not.
/obj/map_metadata/proc/order_faction_works(faction, key, wanted, approved, by, by_owner, why = null)
	var/list/K = faction_works_kinds()[key]
	if (!K)
		return "Choose a workshop to order."
	var/list/row = add_faction_plan(faction, "works-[key]-[world.realtime]-[rand(1000, 9999)]", K[1], "C13WORKS/[key]", 0, 0, 0, wanted, approved, by, by_owner)
	if (islist(row))
		row["seek"] = TRUE
		if (why)
			row["auto"] = why
		announce_faction_plan(faction, row)
	return row

/// The faction's unfinished order for the workshop key, proposed ones included, or null.
/obj/map_metadata/proc/faction_works_ordered(faction, key)
	for (var/list/row in faction_plans(faction))
		if (faction_works_key(row["code"]) == key && row["built"] < row["wanted"])
			return row
	return null

/// TRUE when the faction took down its workers' proposal of the workshop key not long ago.
/obj/map_metadata/proc/faction_works_refused(faction, key)
	var/list/S = recruitment_state()
	var/list/refused = S["works_refused"]
	var/list/mine = islist(refused) ? refused[faction] : null
	return islist(mine) && mine[key] && world.realtime - mine[key] < ORDER_REFUSED_TIME

/// The key of the workshop that builds the sheet code, when members working while away can build it there, or null.
/proc/faction_works_for(code)
	switch (design_code_kind(code))
		if ("SUB")
			return "submarine"
		if ("SHIP")
			return "slipway"
		if ("AIR")
			return "airship"
		if ("TRAIN")
			return "rail"
		if ("ROVER")
			return "rover"
		if ("CAR")
			var/datum/vehicle_draught/D = vehicle_draught_from_code(code)
			. = D ? (D.plane() ? "hangar" : "car") : null
			qdel(D)

/// The workshop of any kind that can be ordered on T, or null.
/proc/faction_works_on(turf/T)
	return (locate(/obj/structure/car_workshop) in T) || (locate(/obj/structure/slipway) in T) || (locate(/obj/structure/rail_works) in T) // any storey: a workshop is known by its place

/// The workshops of type still standing that members of the faction built.
/obj/map_metadata/proc/faction_works_standing(faction, type = /obj/structure/car_workshop)
	. = list()
	var/list/S = recruitment_state()
	var/list/works = S["works"]
	var/list/places = islist(works) ? works[faction] : null
	if (!islist(places))
		return
	for (var/place in places.Copy())
		var/list/at = splittext(place, ",")
		var/turf/T = locate(text2num(at[1]), text2num(at[2]), text2num(at[3]))
		var/obj/structure/W = faction_works_on(T)
		if (istype(W, type))
			. += W
		else if (!W)
			places -= place

/// Keeps in mind that the faction took down the proposal row.
/obj/map_metadata/proc/note_works_refused(faction, list/row)
	if (!row["auto"] || row["status"] == "done")
		return
	var/list/S = recruitment_state()
	if (!islist(S["works_refused"]))
		S["works_refused"] = list()
	if (!islist(S["works_refused"][faction]))
		S["works_refused"][faction] = list()
	S["works_refused"][faction][faction_works_key(row["code"])] = world.realtime

/// Hook (stack.dm): H built O. Keeps a workshop as the faction's and counts it for H's faction's order of it, one ordered for this place first.
/proc/faction_works_built(mob/living/human/H, obj/structure/O)
	if (!(istype(O, /obj/structure/car_workshop) || istype(O, /obj/structure/slipway) || istype(O, /obj/structure/rail_works)) || QDELETED(O) || !istype(H) || !map || !length(H.civilization) || H.civilization == "none")
		return
	var/list/S = map.recruitment_state()
	if (!islist(S["works"]))
		S["works"] = list()
	if (!islist(S["works"][H.civilization]))
		S["works"][H.civilization] = list()
	S["works"][H.civilization] |= "[O.x],[O.y],[O.z]"
	var/list/found = null
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["kind"] != "works" || faction_works_type(row["code"]) != O.type)
			continue
		var/here = row["x"] == O.x && row["y"] == O.y && row["z"] == O.z
		if (!found || here)
			found = row
		if (here)
			break
	if (!found)
		return
	map.faction_plan_vehicle_built(H.civilization, found["id"])
	if (found["built"] < found["wanted"])
		faction_plan_forget_site(found)

/// Clears a plan's place, so another is looked for.
/proc/faction_plan_forget_site(list/row)
	row["x"] = 0
	row["y"] = 0
	row["z"] = 0
	row["picked"] = null
	row["note"] = null
	row["again"] = 0

/// TRUE when the place a worker chose for the plan can still be turned down: nothing stands there yet.
/proc/faction_plan_can_move(list/row)
	if (!row["picked"] || !row["z"] || row["status"] == "done")
		return FALSE
	if (row["kind"] != "building")
		return TRUE
	var/n = 0
	var/list/left = row["left"]
	for (var/label in left)
		n += left[label]
	return n >= row["total"]

/// Turns down the place a worker chose for the plan. Its pegs come up, and workers look for another.
/proc/faction_plan_move(list/row)
	if (!faction_plan_can_move(row))
		return FALSE
	if (!islist(row["refused"]))
		row["refused"] = list()
	row["refused"] |= "[row["x"]],[row["y"]],[row["z"]]"
	if (row["kind"] == "building")
		build_markers_pull(row["id"])
	faction_plan_forget_site(row)
	return TRUE

/// TRUE when H may peg out the plan their sheet was copied from: it has no place yet and is drawn the same.
/proc/faction_plan_awaits_pegs(mob/living/human/H, set_id, code)
	var/faction = map?.faction_plan_owner(set_id)
	if (!faction || !istype(H) || H.civilization != faction)
		return FALSE
	var/list/row = map.faction_plan(faction, set_id)
	return faction_plan_unsited(row) && row["code"] == code

/// Hook (pegging out): the pegs set_id were driven with the sheet's corner at ox, oy. Gives a plan that had no place its own.
/proc/faction_plan_sited(set_id, ox, oy, turf/corner, picked = null)
	var/faction = map?.faction_plan_owner(set_id)
	if (!faction || !corner)
		return
	var/list/row = map.faction_plan(faction, set_id)
	if (!faction_plan_unsited(row))
		return
	row["ox"] = ox
	row["oy"] = oy
	row["x"] = corner.x
	row["y"] = corner.y
	row["z"] = corner.z
	row["picked"] = picked
	row["note"] = null
	map.count_faction_plan(faction, row)

// --- The board ----------------------------------------------------------------

/// The rooms that can be ordered, as form options: ready drawings of one storey.
/proc/faction_room_options()
	. = list()
	for (var/list/K in room_plan_choices()["kinds"])
		if (K[3] == 1)
			. += list(panel_option(K[1], lowertext(K[2])))

/proc/faction_room_sizes()
	. = list()
	for (var/list/S in room_plan_choices()["sizes"])
		. += list(panel_option(S[1], "[lowertext(S[2])] ([S[3]] by [S[4]])"))

/proc/faction_room_styles()
	return list(panel_option("timber", "timber"), panel_option("stone", "stone"),
		panel_option("timber_plain", "timber, with a campfire and wooden shelves"), panel_option("stone_plain", "stone, with a campfire and wooden shelves"))

/// Posts an order for a ready room with no site. Returns why not, or null once posted.
/obj/structure/noticeboard/proc/plans_order_room(mob/living/human/H, kind, size, style)
	var/list/K = room_plan_kind(kind)
	if (!K || K["storeys"] != 1)
		return "Choose a room to order."
	var/stone = findtext(style, "stone") == 1
	var/wooden = !!findtext(style, "_plain")
	var/datum/house_plan/D = room_plan(kind, size, 0, "S", stone, wooden)
	if (!D)
		return "Choose a size for the room."
	var/list/row = map.add_faction_plan(work_order_faction, "house-[build_marker_key(H)]-[world.realtime]-[rand(1000, 9999)]", D.name, D.to_code(), 0, 0, 0, 1, map.can_manage_plans(H, work_order_faction), H.real_name, H.persistence_owner_ckey)
	qdel(D)
	if (!islist(row))
		return row
	row["seek"] = TRUE
	row["room"] = list(kind, size, stone, wooden)
	map.count_faction_plan(work_order_faction, row)
	map.announce_faction_plan(work_order_faction, row)
	return null

/// The board's forms for orders that need no sheet.
/proc/faction_order_forms(manager)
	var/list/works = list()
	for (var/key in faction_works_kinds())
		works += list(panel_option(key, faction_works_kinds()[key][1]))
	return list(
		panel_form("Order a room", "plan_room", 1, list(
			panel_field("room", "Room", "living", "select", faction_room_options()),
			panel_field("size", "Size inside", "small", "select", faction_room_sizes()),
			panel_field("style", "Built of", "timber", "select", faction_room_styles())), manager ? "Order" : "Propose"),
		panel_form("Order a workshop", "plan_works", 1, list(
			panel_field("works", "Workshop", "car", "select", works),
			panel_field("wanted", "How many", 1)), manager ? "Order" : "Propose"),
		faction_rover_form(manager),
		faction_runway_form(manager))

#undef ORDER_REFUSED_TIME
