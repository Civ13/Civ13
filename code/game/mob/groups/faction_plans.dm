// Faction plans: what a faction means to build, and where, before it is built
// (docs/faction-plans.md).
//
// A plan is a design sheet (ship_draught.dm) posted on the faction's work board.
// A member holding the sheet at the board posts it. The leader, or an officer
// with the "plans" power (faction_offices.dm), posts and approves; a sheet any
// other member posts waits for approval. Members at the board read what is
// planned, where, and what is left, and copy a sheet to work from it.
//
// Four kinds:
//   "building"   a house, railway or waterworks already pegged out on its site
//                (build_markers.dm). The pegs are the record of what is to build
//                and the plan's id is their set_id. An approved plan shows its
//                pegs to the whole faction.
//   "vehicle"    a ship, submarine, land vehicle, plane, airship, train,
//                spacecraft or rocket. The sheet can name the place to build it
//                (its menu's "Mark this as the place to build it"). A member
//                claims it, so two crews don't build the same one.
//   "structure"  any other sheet, handled like a vehicle.
//   "works"      a workshop, ordered without a sheet (faction_orders.dm).
//
// A building is counted when a piece its pegs ask for is built, and when a member
// is near it while the board is read. A vehicle workshop, slipway or rail works
// counts one built when it finishes the sheet; other yards leave that to whoever
// claimed it, or an officer.
//
// Members working while away (agent_control/) read the same plans through
// faction_open_plans(), faction_plan_rank() and claim_faction_plan().
//
// State lives in map.faction_recruitment["plans"] (durable, renamed with the
// faction in recruitment_rename_faction()), in the leader's order:
//   faction -> list(list("id", "kind", "name", "code", "x", "y", "z", "ox", "oy",
//                "status", "by", "by_owner", "wanted", "built", "total", "left",
//                "claimed_by", "claimed_name", "claimed_at", "at", "done_at"), ...)

#define PLAN_LIMIT 20
#define PLAN_WANTED_MAX 20
#define PLAN_CLAIM_TIME 864000 // a claim lapses after a day, in deciseconds of real time
#define PLAN_DONE_TIME 2592000 // a finished plan leaves the board after three days
#define PLAN_NEAR 24           // tiles from a building's corner that count as being there
#define PLAN_WALK_RANGE 32
#define PLAN_LABELS_SHOWN 6

#define PLAN_PROPOSED "proposed"
#define PLAN_OPEN "open"
#define PLAN_PAUSED "paused"
#define PLAN_DONE "done"

// Where a sheet with no pegs is to be built, chosen from its menu.
/obj/item/ship_draught
	var/build_x = 0
	var/build_y = 0
	var/build_z = 0
	var/build_land = ""

/// The kind of plan a design code makes: "building", "vehicle" or "structure", or null for one no sheet carries.
/proc/faction_plan_kind(code)
	if (faction_works_key(code))
		return "works"
	if (faction_runway_size(code))
		return "building"
	if (faction_rover_model(code))
		return "vehicle"
	var/kind = design_code_kind(code)
	if (!kind || !draught_kinds[kind])
		return null
	if (kind in list("HOUSE", "RAIL", "WATER"))
		return "building"
	return (kind in list("SHIP", "SUB", "CAR", "AIR", "TRAIN", "CRAFT", "ROCKET")) ? "vehicle" : "structure"

// --- State --------------------------------------------------------------------

/proc/faction_plan_row_valid(list/row)
	if (!islist(row) || !istext(row["id"]) || !istext(row["code"]) || !istext(row["name"]) || !faction_plan_kind(row["code"]))
		return FALSE
	for (var/key in list("x", "y", "z", "wanted", "built", "total"))
		if (!isnum(row[key]))
			return FALSE
	return islist(row["left"]) && (row["status"] in list(PLAN_PROPOSED, PLAN_OPEN, PLAN_PAUSED, PLAN_DONE))

/// The faction's plan rows in the leader's order, dropping malformed ones and those finished long ago.
/obj/map_metadata/proc/faction_plans(faction)
	if (!istext(faction) || !length(faction) || faction == "none")
		return list()
	var/list/S = recruitment_state()
	if (!islist(S["plans"]))
		S["plans"] = list()
	var/list/plans = S["plans"]
	var/list/rows = plans[faction]
	if (!islist(rows))
		return list()
	for (var/list/row in rows.Copy())
		if (!faction_plan_row_valid(row) || (row["status"] == PLAN_DONE && world.realtime - row["done_at"] > PLAN_DONE_TIME))
			rows -= list(row)
	return rows

/// The faction's plan with this id, or null.
/obj/map_metadata/proc/faction_plan(faction, id)
	for (var/list/row in faction_plans(faction))
		if (row["id"] == id)
			return row
	return null

/// The faction that posted the pegs set_id as a plan, or null.
/obj/map_metadata/proc/faction_plan_owner(set_id)
	if (!length(set_id))
		return null
	var/list/S = recruitment_state()
	var/list/plans = S["plans"]
	if (!islist(plans))
		return null
	for (var/faction in plans)
		if (faction_plan(faction, set_id))
			return faction
	return null

/// Who may approve, order, pause and take down the faction's plans.
/obj/map_metadata/proc/can_manage_plans(mob/living/human/H, faction)
	return faction_power(H, faction, "plans")

/// The faction's approved, unfinished plans, first to build first.
/obj/map_metadata/proc/faction_open_plans(faction)
	. = list()
	for (var/list/row in faction_plans(faction))
		if (row["status"] == PLAN_OPEN)
			. += list(row)

/// The place of the pegs set_id among the faction's open plans, 0 when they are posted but not to be worked on, or null when they were never posted.
/obj/map_metadata/proc/faction_plan_rank(faction, set_id)
	var/n = 0
	for (var/list/row in faction_plans(faction))
		if (row["status"] == PLAN_OPEN)
			n++
		if (row["id"] == set_id)
			return row["status"] == PLAN_OPEN ? n : 0
	return null

/// Adds a plan for the faction. Returns its row, or why not.
/obj/map_metadata/proc/add_faction_plan(faction, id, name, code, x, y, z, wanted = 1, approved = TRUE, by = "", by_owner = null)
	if (!istext(faction) || !length(faction) || faction == "none")
		return "You belong to no faction."
	var/list/rows = faction_plans(faction)
	if (rows.len >= PLAN_LIMIT)
		return "The board already holds [PLAN_LIMIT] plans."
	var/kind = faction_plan_kind(code)
	if (!kind)
		return "There is nothing drawn on that sheet."
	if (faction_plan_owner(id))
		return "That plan is already posted."
	wanted = kind == "building" ? 1 : clamp(round(wanted), 1, PLAN_WANTED_MAX)
	var/list/row = list("id" = id, "kind" = kind, "name" = name, "code" = code, "x" = x, "y" = y, "z" = z, "ox" = 0, "oy" = 0,
		"status" = approved ? PLAN_OPEN : PLAN_PROPOSED, "by" = by, "by_owner" = by_owner, "wanted" = wanted, "built" = 0,
		"total" = 0, "left" = list(), "claimed_by" = null, "claimed_name" = null, "claimed_at" = 0, "at" = null, "done_at" = 0)
	var/list/S = recruitment_state()
	var/list/plans = S["plans"]
	if (!islist(plans[faction]))
		plans[faction] = list()
	var/list/kept = plans[faction]
	kept[++kept.len] = row
	return row

/// Sets a plan's status and shows or hides its pegs to match. A paused plan keeps its pegs in sight.
/obj/map_metadata/proc/set_faction_plan_status(faction, list/row, status)
	row["status"] = status
	if (status == PLAN_DONE)
		row["done_at"] = world.realtime
	if (row["kind"] == "building")
		build_markers_share(row["id"], status == PLAN_PROPOSED ? "" : faction)

/// Approves or resumes a plan, so it can be worked on.
/obj/map_metadata/proc/open_faction_plan(faction, list/row)
	set_faction_plan_status(faction, row, PLAN_OPEN)
	count_faction_plan(faction, row)

/// Takes a plan down. Its pegs stay for whoever drove them, unless a member working while away did.
/obj/map_metadata/proc/remove_faction_plan(faction, list/row)
	var/list/rows = faction_plans(faction)
	rows -= list(row)
	note_works_refused(faction, row)
	if (row["kind"] == "building")
		if (row["picked"])
			build_markers_pull(row["id"])
		else
			build_markers_share(row["id"], "")

/// Moves a plan one place up the faction's list.
/obj/map_metadata/proc/raise_faction_plan(faction, list/row)
	var/list/rows = faction_plans(faction)
	for (var/i in 2 to rows.len)
		if (rows[i] == row)
			rows.Swap(i, i - 1)
			return TRUE
	return FALSE

/// Shows the pegs of the faction's plans to it under its new name.
/obj/map_metadata/proc/reshare_faction_plans(faction)
	for (var/list/row in faction_plans(faction))
		if (row["kind"] == "building" && row["status"] != PLAN_PROPOSED)
			build_markers_share(row["id"], faction)

/// The faction the pegs of an approved plan are shown to, or "" (build_marker_place()).
/proc/faction_plan_shared_with(set_id)
	var/faction = map?.faction_plan_owner(set_id)
	if (!faction)
		return ""
	var/list/row = map.faction_plan(faction, set_id)
	return row["status"] == PLAN_PROPOSED ? "" : faction

/// TRUE, telling H why, while the pegs set_id belong to an unfinished posted plan and so must stay as they are.
/proc/faction_plan_site_locked(mob/H, set_id)
	var/faction = map?.faction_plan_owner(set_id)
	if (!faction)
		return FALSE
	var/list/row = map.faction_plan(faction, set_id)
	if (row["status"] == PLAN_DONE)
		return FALSE
	to_chat(H, SPAN_WARNING("These pegs mark a plan on [faction]'s work board. Have it taken down there first."))
	return TRUE

/// TRUE, telling H why, when the drawing code is no longer the one posted for the pegs set_id.
/proc/faction_plan_redrawn(mob/H, set_id, code)
	var/faction = map?.faction_plan_owner(set_id)
	if (!faction)
		return FALSE
	var/list/row = map.faction_plan(faction, set_id)
	if (row["code"] == code || row["status"] == PLAN_DONE)
		return FALSE
	to_chat(H, SPAN_WARNING("This drawing differs from the plan on [faction]'s work board. Have the plan taken down and post this sheet instead."))
	return TRUE

// --- Claims -------------------------------------------------------------------

/// The owner key of whoever has claimed the plan, or null once the claim has lapsed.
/proc/faction_plan_claimant(list/row)
	return row["claimed_by"] && world.realtime - row["claimed_at"] <= PLAN_CLAIM_TIME ? row["claimed_by"] : null

/// Claims an open vehicle or structure plan for the character saved under owner. Returns TRUE when it is theirs.
/obj/map_metadata/proc/claim_faction_plan(faction, id, owner, name)
	var/list/row = faction_plan(faction, id)
	if (!row || row["kind"] == "building" || row["status"] != PLAN_OPEN || !istext(owner) || !length(owner))
		return FALSE
	var/claimant = faction_plan_claimant(row)
	if (claimant && claimant != owner)
		return FALSE
	row["claimed_by"] = owner
	row["claimed_name"] = name
	row["claimed_at"] = world.realtime
	return TRUE

/// Gives up owner's claim on a plan.
/obj/map_metadata/proc/release_faction_plan(faction, id, owner)
	var/list/row = faction_plan(faction, id)
	if (!row || !owner || row["claimed_by"] != owner)
		return FALSE
	row["claimed_by"] = null
	return TRUE

// --- Progress -----------------------------------------------------------------

/// Counts what a building plan still asks for into its row, and finishes the plan when nothing is left.
/obj/map_metadata/proc/count_faction_plan(faction, list/row)
	if (row["kind"] != "building")
		return
	var/list/left = list()
	var/n = 0
	if (design_code_kind(row["code"]) == "HOUSE")
		// From the drawing: storeys nobody can stand on yet have no pegs.
		var/datum/house_plan/D = house_plan_from_code(row["code"])
		if (!D)
			return
		var/list/box = D.extent()
		var/total = 0
		for (var/s = 0, box && s <= D.top_storey(), s++)
			var/list/at = D.place(s, row["z"])
			for (var/y = box[2], y <= box[4], y++)
				for (var/x = box[1], x <= box[3], x++)
					for (var/want in D.tile_wants(s, x, y))
						total++
						var/turf/T = at ? locate(row["ox"] + x, row["oy"] - y, at[1]) : null
						if (!T || !build_marker_built(build_marker_want_kind(want), T, at[2]))
							left[build_marker_want_label(want)]++
							n++
		qdel(D)
		row["total"] = total
	else if (faction_runway_size(row["code"]) && !row["z"])
		// Nothing is marked out yet (faction_runways.dm).
		var/list/R = faction_runway_size(row["code"])
		n = R[1] * R[2]
		left["runway tile"] = n
		row["total"] = n
	else
		left = build_markers_left(row["id"])
		for (var/label in left)
			n += left[label]
		row["total"] = max(row["total"], n)
	row["left"] = left
	if (!n && row["status"] != PLAN_PROPOSED && row["status"] != PLAN_DONE)
		set_faction_plan_status(faction, row, PLAN_DONE)

/// TRUE when a living member of the faction is at the plan's building.
/proc/faction_plan_watched(faction, list/row)
	for (var/mob/living/human/H in human_mob_list)
		if (H.civilization != faction || H.stat == DEAD)
			continue
		var/turf/T = get_turf(H)
		if (T && T.z == row["z"] && abs(T.x - row["x"]) <= PLAN_NEAR && abs(T.y - row["y"]) <= PLAN_NEAR)
			return TRUE
	return FALSE

/// The marking-outs that had a piece built since they were last counted.
/proc/faction_plans_touched()
	var/static/list/touched
	if (!touched)
		touched = list()
	return touched

/// Hook (build_markers.dm look()): a piece the pegs set_id ask for was built.
/proc/faction_plan_touch(set_id)
	var/list/touched = faction_plans_touched()
	touched |= set_id

/// Hook (build_markers.dm sweep): counts the plans whose pegs had something built.
/proc/faction_plans_count_touched()
	var/list/touched = faction_plans_touched()
	if (!touched.len)
		return
	for (var/set_id in touched.Copy())
		touched -= set_id
		var/faction = map?.faction_plan_owner(set_id)
		if (faction)
			map.count_faction_plan(faction, map.faction_plan(faction, set_id))

/// The materials the pieces in left take by their usual recipes, as text, or "" when none is known.
/proc/faction_plan_materials_text(list/left)
	var/list/sum = list()
	for (var/list/table in list(house_plan_pieces(), house_plan_floors(), house_plan_roofs(), house_plan_furniture()))
		for (var/key in table)
			var/list/part = table[key]
			var/n = left[part["name"]]
			var/list/cost = part["cost"]
			if (!n || !cost)
				continue
			for (var/material in cost)
				sum[material] += cost[material] * n
	var/list/words = list()
	if (left["runway tile"])
		sum["stone"] += left["runway tile"]
	for (var/material in sum)
		words += "[CEILING(sum[material], 1)] [material]"
	return words.len ? english_list(words) : ""

// --- Workshops ----------------------------------------------------------------

/// list(pieces done, pieces in all) of the sheet code under way at workshop, or null when it is not building it.
/proc/faction_plan_press_progress(obj/structure/workshop, code)
	var/obj/structure/car_workshop/press = workshop
	if (istype(press) && press.sheet_project == code)
		var/datum/piece_plan/P = press.sheet_project_plan()
		return P ? list(press.project_done, P.total_pieces()) : null
	var/obj/structure/car_workshop/airship_yard/yard = workshop
	if (istype(yard) && yard.laying_code == code)
		return list(0, 1) // laid in one go
	var/obj/structure/rail_works/rail = workshop
	if (istype(rail) && rail.laying_code == code)
		return list(0, 1) // the same
	var/obj/structure/slipway/slip = workshop
	if (istype(slip) && slip.draught_code == code)
		var/datum/piece_plan/P = slip.get_design()
		return P ? list(slip.pieces_done, P.total_pieces()) : null
	return null

/// The progress of a plan laid down at a workshop, or null when it is not under way.
/proc/faction_plan_progress(list/row)
	var/list/at = row["at"]
	if (!islist(at) || at.len != 3)
		return null
	for (var/obj/structure/S in locate(at[1], at[2], at[3])) // any storey: the workshop is known by its sheet
		. = faction_plan_press_progress(S, row["code"])
		if (.)
			return
	row["at"] = null // abandoned, or the workshop is gone

/// Marks the faction's plan with this code as being built at workshop, by the character saved under owner.
/obj/map_metadata/proc/faction_plan_laid(faction, code, obj/structure/workshop, owner, name)
	var/list/found = null
	for (var/list/row in faction_open_plans(faction))
		if (row["code"] != code || row["kind"] == "building" || faction_plan_progress(row))
			continue
		var/here = row["x"] == workshop.x && row["y"] == workshop.y && row["z"] == workshop.z
		if (!found || here)
			found = row
		if (here)
			break
	if (!found)
		return FALSE
	found["at"] = list(workshop.x, workshop.y, workshop.z)
	claim_faction_plan(faction, found["id"], owner, name)
	return TRUE

/// Counts one of a plan as built, finishing the plan when that was the last.
/obj/map_metadata/proc/faction_plan_vehicle_built(faction, id)
	var/list/row = faction_plan(faction, id)
	if (!row || row["kind"] == "building" || row["status"] == PLAN_DONE || row["status"] == PLAN_PROPOSED)
		return FALSE
	row["built"]++
	row["at"] = null
	row["claimed_by"] = null
	if (row["built"] >= row["wanted"])
		set_faction_plan_status(faction, row, PLAN_DONE)
	return TRUE

/// The faction whose plan of the sheet code is laid down at workshop, or null.
/proc/faction_plan_builder(obj/structure/workshop, code)
	var/list/plans = map?.recruitment_state()["plans"]
	if (!islist(plans) || !length(code))
		return null
	for (var/faction in plans)
		for (var/list/row in map.faction_plans(faction))
			var/list/at = row["at"]
			if (row["code"] == code && islist(at) && at.len == 3 && at[1] == workshop.x && at[2] == workshop.y && at[3] == workshop.z)
				return faction
	return null

/// Hook (workshops): H finished the sheet code at workshop. Counts it for the plan laid down there, else for H's faction's plan of it. Returns the faction whose plan it was, or null.
/proc/faction_plan_finished_at(obj/structure/workshop, code, mob/living/human/H)
	if (!map || !length(code))
		return
	var/list/S = map.recruitment_state()
	var/list/plans = S["plans"]
	if (!islist(plans))
		return
	for (var/faction in plans)
		for (var/list/row in map.faction_plans(faction))
			var/list/at = row["at"]
			if (row["code"] == code && islist(at) && at.len == 3 && at[1] == workshop.x && at[2] == workshop.y && at[3] == workshop.z)
				map.faction_plan_vehicle_built(faction, row["id"])
				return faction
	if (!istype(H))
		return
	for (var/list/row in map.faction_open_plans(H.civilization))
		if (row["code"] == code && row["kind"] != "building" && !islist(row["at"]))
			map.faction_plan_vehicle_built(H.civilization, row["id"])
			return H.civilization

/// Hook (workshops): H laid the sheet code down at workshop.
/proc/faction_plan_laid_by(obj/structure/workshop, code, mob/living/human/H)
	if (map && istype(H) && length(H.civilization) && H.civilization != "none")
		return map.faction_plan_laid(H.civilization, code, workshop, H.persistence_owner_ckey, H.real_name)
	return FALSE

// --- The sheet ----------------------------------------------------------------

/// The menu line that marks where the sheet is to be built, or null for a sheet that is pegged out instead.
/obj/item/ship_draught/proc/build_place_label(mob/living/human/H)
	var/kind = faction_plan_kind(draught_code)
	return kind && kind != "building" && istype(H) && loc == H ? "Mark this as the place to build it" : null

/// Marks where H stands, or the workshop or slipway beside them, as the place to build the sheet.
/obj/item/ship_draught/proc/mark_build_place(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (!T || !map)
		return
	var/obj/structure/yard = null
	for (var/turf/near in range(1, T))
		for (var/obj/structure/S in storey_contents(near, H))
			if (istype(S, /obj/structure/car_workshop) || istype(S, /obj/structure/slipway) || istype(S, /obj/structure/rail_works))
				yard = S
	build_x = yard ? yard.x : T.x
	build_y = yard ? yard.y : T.y
	build_z = T.z
	build_land = "[map.ID]"
	to_chat(H, SPAN_NOTICE("You note on the sheet that it is to be built [yard ? "at \the [yard]" : "here"]. Post it on your faction's work board to share it."))

// --- The board ----------------------------------------------------------------

/// The drawn or blank sheet in H's hands, or null.
/proc/faction_plan_held_sheet(mob/living/human/H, blank = FALSE)
	for (var/obj/item/ship_draught/S in list(H.get_active_hand(), H.get_inactive_hand()))
		if (blank == !length(S.draught_code))
			return S
	return null

/// Posts the sheet H holds as a plan. Returns why not, or null once posted.
/obj/structure/noticeboard/proc/plans_post(mob/living/human/H, wanted = 1, find_site = FALSE)
	if (persistence_admission_blocked())
		return "This land is saving or closing. Try again later."
	if (!work_orders_member(H))
		return "Only members of the faction, at the board, can post plans."
	var/obj/item/ship_draught/S = faction_plan_held_sheet(H)
	if (!S)
		return "Hold the design sheet you want to post."
	if (!isnum(wanted) || wanted != round(wanted) || wanted < 1 || wanted > PLAN_WANTED_MAX)
		return "The number to build must be a whole number from 1 to [PLAN_WANTED_MAX]."
	var/list/K = S.draught_kind_row()
	var/datum/D = K ? call(K["read"])(S.draught_code) : null
	if (!D)
		return "There is nothing drawn on that sheet."
	var/name = "[D:name]"
	var/datum/design_report/R = D:check_design()
	var/blocked = R && R.blocked()
	if (R)
		qdel(R)
	var/kind = faction_plan_kind(S.draught_code)
	var/water = design_code_kind(S.draught_code) == "WATER"
	var/list/box = kind == "building" && !water ? D:extent() : null
	qdel(D)
	if (blocked)
		return "That plan cannot be built as drawn. Examine the sheet for what is wrong."
	var/id = "[kind]-[build_marker_key(H)]-[world.realtime]-[rand(1000, 9999)]"
	var/x = 0
	var/y = 0
	var/z = 0
	var/seek = FALSE
	if (kind == "building" && find_site && design_code_kind(S.draught_code) == "HOUSE" && !length(build_markers_of(S.peg_set)))
		seek = TRUE
		id = "house-[build_marker_key(H)]-[world.realtime]-[rand(1000, 9999)]"
		S.peg_set = id
		S.peg_z = 0
	else if (kind == "building")
		id = water ? S.waterworks_peg_set : S.peg_set
		var/list/pegs = build_markers_of(id)
		if (!pegs.len)
			return "Peg the plan out where it is to be built first, from the sheet's menu.[design_code_kind(S.draught_code) == "HOUSE" ? " Or let members who work while away choose the place." : ""]"
		if (box)
			x = S.peg_x + box[1]
			y = S.peg_y - box[4]
			z = S.peg_z
		else
			for (var/obj/effect/build_marker/M in pegs)
				x = x ? min(x, M.x) : M.x
				y = y ? min(y, M.y) : M.y
				z = M.z
	else if (S.build_z && S.build_land == "[map.ID]")
		x = S.build_x
		y = S.build_y
		z = S.build_z
	var/approved = map.can_manage_plans(H, work_order_faction)
	var/list/row = map.add_faction_plan(work_order_faction, id, name, S.draught_code, x, y, z, wanted, approved, H.real_name, H.persistence_owner_ckey)
	if (!islist(row))
		return row
	if (seek)
		row["seek"] = TRUE
		map.count_faction_plan(work_order_faction, row)
	else if (kind == "building")
		row["ox"] = S.peg_x
		row["oy"] = S.peg_y
		map.set_faction_plan_status(work_order_faction, row, row["status"])
		map.count_faction_plan(work_order_faction, row)
	map.announce_faction_plan(work_order_faction, row)
	return null

/// Copies plan row onto the blank sheet H holds, with its site. Returns why not, or null once copied.
/obj/structure/noticeboard/proc/plans_copy(mob/living/human/H, list/row)
	var/obj/item/ship_draught/S = faction_plan_held_sheet(H, TRUE)
	if (!S || !ship_designer_pen(H))
		return "Hold a blank design sheet, and have a pen or pencil, to copy the plan."
	var/list/K = draught_kinds[design_code_kind(row["code"])]
	if (!K)
		return "A workshop needs no sheet."
	var/datum/D = call(K["read"])(row["code"])
	if (!D)
		return "The plan cannot be read."
	call(S, K["take"])(D)
	qdel(D)
	if (row["kind"] != "building")
		S.build_x = row["x"]
		S.build_y = row["y"]
		S.build_z = row["z"]
		S.build_land = "[map.ID]"
	else if (design_code_kind(row["code"]) == "WATER")
		S.waterworks_peg_set = row["id"]
	else
		S.peg_set = row["id"]
		S.peg_x = row["ox"]
		S.peg_y = row["oy"]
		S.peg_z = row["z"]
	return null

/// Starts H walking to a plan's place. Returns why not, or null.
/obj/structure/noticeboard/proc/plans_walk(mob/living/human/H, list/row)
	var/turf/T = row["z"] ? locate(row["x"], row["y"], row["z"]) : null
	if (!T)
		return "No place has been chosen for that plan."
	if (T.z != H.z || storey_of(H))
		return "That place is on another floor."
	if (get_dist(H, T) > PLAN_WALK_RANGE)
		return "That is too far to walk to in one go. Head [dir2text(get_dir(H, T))]."
	H.click_route_to(T)
	return null

/// Handles the plan buttons of the board window.
/obj/structure/noticeboard/proc/plans_act(mob/living/human/H, action, list/params)
	if (!work_orders_member(H))
		to_chat(H, SPAN_WARNING("Only members of the faction, at the board, can use its plans."))
		return TRUE
	var/refusal = null
	if (action == "plan_post")
		refusal = plans_post(H, text2num("[params["wanted"]]"), params["site"] == "find")
		if (refusal)
			to_chat(H, SPAN_WARNING(refusal))
		else
			to_chat(H, SPAN_NOTICE(map.can_manage_plans(H, work_order_faction) ? "You post the plan for your faction." : "You post the plan. It waits for the leader or an officer to approve it."))
		return TRUE
	var/faction = work_order_faction
	if (action == "plan_room" || action == "plan_runway" || action == "plan_rover" || action == "plan_works")
		if (persistence_admission_blocked())
			refusal = "This land is saving or closing. Try again later."
		else if (action == "plan_room")
			refusal = plans_order_room(H, "[params["room"]]", "[params["size"]]", "[params["style"]]")
		else if (action == "plan_runway")
			refusal = plans_order_runway(H, "[params["size"]]") // faction_runways.dm
		else
			var/wanted = text2num("[params["wanted"]]")
			if (!isnum(wanted) || wanted != round(wanted) || wanted < 1 || wanted > PLAN_WANTED_MAX)
				refusal = "The number to build must be a whole number from 1 to [PLAN_WANTED_MAX]."
			else if (action == "plan_rover")
				refusal = plans_order_rover(H, "[params["rover"]]", wanted) // faction_rovers.dm
			else
				var/list/ordered = map.order_faction_works(faction, "[params["works"]]", wanted, map.can_manage_plans(H, faction), H.real_name, H.persistence_owner_ckey)
				refusal = istext(ordered) ? ordered : null
		to_chat(H, refusal ? SPAN_WARNING(refusal) : SPAN_NOTICE(map.can_manage_plans(H, faction) ? "You post the order for your faction." : "You post the order. It waits for the leader or an officer to approve it."))
		return TRUE
	var/list/row = map.faction_plan(faction, "[params["value"]]")
	if (!row)
		to_chat(H, SPAN_WARNING("That plan is no longer on the board."))
		return TRUE
	var/manager = map.can_manage_plans(H, faction)
	var/owner = H.persistence_owner_ckey
	switch (action)
		if ("plan_copy")
			refusal = plans_copy(H, row)
			if (!refusal)
				to_chat(H, SPAN_NOTICE("You copy [row["name"]] onto your sheet."))
		if ("plan_walk")
			refusal = plans_walk(H, row)
		if ("plan_claim")
			if (!map.claim_faction_plan(faction, row["id"], owner, H.real_name))
				refusal = "You can't take that plan on now."
		if ("plan_release")
			if (!map.release_faction_plan(faction, row["id"], owner))
				refusal = "You haven't taken that plan on."
		if ("plan_built")
			if (!(manager || faction_plan_claimant(row) == owner) || !map.faction_plan_vehicle_built(faction, row["id"]))
				refusal = "Only whoever took the plan on, or an officer who keeps the plans, can mark one built."
		if ("plan_remove")
			if (!manager && !(row["status"] == PLAN_PROPOSED && owner && row["by_owner"] == owner))
				refusal = "Only the leader or an officer who keeps the plans can take that down."
			else
				map.remove_faction_plan(faction, row)
		if ("plan_move")
			if (!manager)
				refusal = "Only the leader or an officer who keeps the plans can do that."
			else if (!faction_plan_move(row))
				refusal = "Building has already started there."
		if ("plan_open", "plan_pause", "plan_up")
			if (!manager)
				refusal = "Only the leader or an officer who keeps the plans can do that."
			else if (action == "plan_up")
				map.raise_faction_plan(faction, row)
			else if (row["status"] != PLAN_DONE && action == "plan_open")
				map.open_faction_plan(faction, row)
			else if (row["status"] != PLAN_DONE)
				map.set_faction_plan_status(faction, row, PLAN_PAUSED)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
	return TRUE

/// What a plan's line says under its name.
/proc/faction_plan_text(list/row)
	var/list/lines = list()
	switch (row["status"])
		if (PLAN_PROPOSED)
			lines += "Waiting for approval. Proposed by [row["by"]]."
		if (PLAN_PAUSED)
			lines += "Paused."
		if (PLAN_DONE)
			lines += "Finished."
	if (row["z"])
		lines += "Site: [row["x"]], [row["y"]][row["picked"] ? ", chosen by [row["picked"]]" : ""]."
	else if (faction_plan_unsited(row) && row["status"] != PLAN_DONE)
		if (faction_runway_size(row["code"]))
			lines += "No site yet. Members who work while away will choose one."
		else
			lines += row["kind"] == "building" ? "No site yet. Peg it out from a copy of the sheet, or members who work while away will choose one." : "No site yet. Build it anywhere, or members who work while away will choose one."
	if (row["auto"] && row["status"] == PLAN_PROPOSED)
		lines += row["auto"]
	if (row["note"] && row["status"] != PLAN_DONE)
		lines += row["note"]
	if (row["kind"] == "building")
		var/list/left = row["left"]
		var/n = 0
		var/list/words = list()
		for (var/label in left)
			n += left[label]
			if (words.len < PLAN_LABELS_SHOWN)
				words += house_plan_count_text(left[label], label)
		lines += "[row["total"] - n] of [row["total"]] pieces built."
		if (words.len)
			if (left.len > words.len)
				words += "other pieces"
			lines += "Still to build: [english_list(words)]."
			var/materials = faction_plan_materials_text(left)
			if (materials)
				lines += "That takes about [materials]."
		return jointext(lines, " ")
	if (row["wanted"] > 1 || row["built"])
		lines += "[row["built"]] of [row["wanted"]] built."
	if (row["status"] == PLAN_DONE)
		return jointext(lines, " ")
	var/list/progress = faction_plan_progress(row)
	if (progress)
		lines += "Under way: [progress[1]] of [progress[2]] pieces fitted."
	if (faction_plan_claimant(row))
		lines += "Taken on by [row["claimed_name"]]."
	return jointext(lines, " ")

/// Returns the plans section of the board for user, or null when it shows them none.
/obj/structure/noticeboard/proc/plans_panel(mob/living/human/H)
	if (!work_orders_member(H))
		return null
	var/faction = work_order_faction
	var/manager = map.can_manage_plans(H, faction)
	var/owner = H.persistence_owner_ckey
	var/list/items = list()
	var/n = 0
	for (var/list/row in map.faction_plans(faction).Copy())
		if (row["kind"] == "building" && row["status"] != PLAN_DONE && faction_plan_watched(faction, row))
			map.count_faction_plan(faction, row)
		var/id = row["id"]
		var/status = row["status"]
		var/list/buttons = list()
		if (row["kind"] != "works" && !faction_runway_size(row["code"]) && !faction_rover_model(row["code"]))
			buttons += list(panel_button("Copy the sheet", "plan_copy", id))
		if (row["z"])
			buttons += list(panel_button("Walk there", "plan_walk", id))
		if (row["kind"] != "building" && status == PLAN_OPEN)
			var/claimant = faction_plan_claimant(row)
			if (!claimant)
				buttons += list(panel_button("Take it on", "plan_claim", id))
			else if (claimant == owner)
				buttons += list(panel_button("Give it up", "plan_release", id))
			if (manager || (claimant && claimant == owner))
				buttons += list(panel_button("Mark one built", "plan_built", id))
		if (manager)
			if (status == PLAN_PROPOSED)
				buttons += list(panel_button("Approve", "plan_open", id))
			else if (status == PLAN_PAUSED)
				buttons += list(panel_button("Resume", "plan_open", id))
			else if (status == PLAN_OPEN)
				buttons += list(panel_button("Pause", "plan_pause", id))
			if (faction_plan_can_move(row))
				buttons += list(panel_button("Choose another site", "plan_move", id))
			if (n)
				buttons += list(panel_button("Move up", "plan_up", id))
		if (manager || (status == PLAN_PROPOSED && owner && row["by_owner"] == owner))
			buttons += list(panel_button("Take down", "plan_remove", id))
		n++
		items += list(panel_item("[n]. [row["name"]] ([faction_plan_sheet_name(row)])", faction_plan_text(row), buttons))
	var/list/forms = list(panel_form("Post the design sheet in your hand", "plan_post", 1, list(
		panel_field("wanted", "How many to build (buildings: 1)", 1),
		panel_field("site", "A house goes", "pegs", "select", list(panel_option("pegs", "where its pegs are"), panel_option("find", "where members who work while away choose")))), manager ? "Post" : "Propose")) + faction_order_forms(manager)
	return panel_section("[faction] plans", items = items, forms = forms, empty = "Nothing is planned. Peg a building out from its sheet, or draw a vehicle, and post the sheet here.")

#undef PLAN_LIMIT
#undef PLAN_WANTED_MAX
#undef PLAN_CLAIM_TIME
#undef PLAN_DONE_TIME
#undef PLAN_NEAR
#undef PLAN_WALK_RANGE
#undef PLAN_LABELS_SHOWN
#undef PLAN_PROPOSED
#undef PLAN_OPEN
#undef PLAN_PAUSED
#undef PLAN_DONE
