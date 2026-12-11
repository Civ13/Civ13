// ============================================================
// The seabed works (underwater bases step 4)
// ------------------------------------------------------------
// A party builds an underwater base from a base plan (seabase_plan.dm) the
// way it launches a station from a launch complex office: a seabed works
// office on a dock or a moored barge takes the plan sheet and the
// deliveries. A marker buoy floated on open sea within reach marks the site.
// Once every line is met, the office founds the base on the seabed under the
// buoy, exactly as drawn, with every module built to the plan's hull rating
// (habitat_water.dm). The command module comes with its life support, a
// bilge pump, a fuelled fuel cell on one cable, and a crate of diving gear.
//
// Divers reach it in a sealed suit, or down the buoy's diving line, and come
// in through a moon pool or a lock-out airlock. The office refuses a site
// whose seabed is deeper than the hull is built for, or where the base would
// not fit on open seabed.
//
// Nothing here stores world.time. The office's state saves through
// map_storage_saved_vars; the base itself is ordinary habitat modules.
// ============================================================

#define SEABED_WORKS_BUOY_RANGE 8
#define SEABED_WORKS_LINE_TIME (10 SECONDS)
#define SEABED_WORKS_LINE_REACH 4

// Material kind = list(stack type, label), the kinds a plan can cost.
/// Returns the static table of materials used by seabed works.
/proc/seabed_works_materials()
	var/static/list/table
	if (!table)
		table = list(
		"steel" = list(/obj/item/stack/material/steel, "steel"),
		"glass" = list(/obj/item/stack/material/glass, "glass"),
		"copper" = list(/obj/item/stack/material/copper, "copper"),
		"electronics" = list(/obj/item/stack/material/electronics, "electronics"),
		)
	return table

// ---------------------------------------------------------------- the buoy

/obj/structure/buoy/marker
	name = "marker buoy"
	desc = "A yellow marker buoy on a weighted line. Floated on open sea near a seabed works office, it marks where an underwater base is to be founded; once the base stands below, divers can climb down its line."
	icon_state = "buoy_y0"
	base_icon_state = "buoy_y"

// TRUE when the buoy floats on open sea with seabed (or a base) below it.
/// Returns TRUE when the buoy floats over open seabed or a base marked by it.
/obj/structure/buoy/marker/proc/over_seabed()
	var/turf/T = get_turf(src)
	// Down the water storeys, over deep water (storey_sea_works.dm).
	if (sea_storey_diving_on())
		return !!sea_storey_seabed_cell(T)
	if (!T || !sea_layer_open_surface(T))
		return FALSE
	var/z = sea_layer_z()
	if (!z || T.z != map.sea_layer_surface_z)
		return FALSE
	// Over open seabed, or over the base it marked.
	var/turf/below = locate(T.x, T.y, z)
	return sea_layer_cell(below) || istype(below, /turf/floor/habitat) || istype(below, /turf/wall/habitat_shell)

/obj/structure/buoy/marker/examine(mob/user)
	..()
	var/turf/T = get_turf(src)
	if (over_seabed() && sea_storey_diving_on())
		to_chat(user, SPAN_NOTICE(line_storeys_text()))
	else if (over_seabed())
		var/turf/below = locate(T.x, T.y, sea_layer_z())
		to_chat(user, SPAN_NOTICE(sea_layer_cell(below) ? "It marks [sea_zone_name(sea_zone_of(below))] below." : "Its line runs down to a base on the seabed."))
	else
		to_chat(user, SPAN_NOTICE("Float it on open sea to mark a site on the seabed."))

// A free seabed tile near the foot of the line, or null.
/// Returns a free seabed turf near the buoy where a line can be anchored, or null.
/obj/structure/buoy/marker/proc/line_foot()
	var/turf/T = get_turf(src)
	if (!over_seabed())
		return null
	var/turf/below = locate(T.x, T.y, sea_layer_z())
	for (var/r = 0, r <= SEABED_WORKS_LINE_REACH, r++)
		for (var/turf/S in range(r, below))
			if (get_dist(S, below) != r || !sea_layer_cell(S) || S.density)
				continue
			var/blocked = FALSE
			for (var/atom/movable/A in S)
				if (A.density)
					blocked = TRUE
					break
			if (!blocked)
				return S
	return null

// A diver beside the buoy climbs down its line to the seabed.
/obj/structure/buoy/marker/attack_hand(mob/living/human/user)
	if (!istype(user) || !over_seabed() || !in_range(src, user))
		return ..()
	if (!user.can_walk_seabed())
		to_chat(user, SPAN_WARNING("You need a sealed diving suit with air to go down the line."))
		return
	// Down the water storeys to the bottom of its own tile (storey_sea_works.dm).
	if (sea_storey_diving_on())
		line_down_storeys(user, SEABED_WORKS_LINE_TIME)
		return
	var/turf/foot = line_foot()
	if (!foot)
		to_chat(user, SPAN_WARNING("The seabed at the foot of the line is blocked."))
		return
	if (!user.seabed_zone_allowed(foot))
		to_chat(user, SPAN_WARNING("The seabed below is deeper than you can free dive."))
		return
	user.visible_message(SPAN_NOTICE("[user] takes hold of the buoy's line and starts down."))
	if (!do_after(user, SEABED_WORKS_LINE_TIME, src))
		return
	foot = line_foot()
	if (!foot || !in_range(src, user) || !user.can_walk_seabed())
		return
	user.forceMove(foot)
	to_chat(user, SPAN_NOTICE("You reach the seabed in [sea_zone_name(sea_zone_of(foot))]."))

// ---------------------------------------------------------------- the office

/obj/structure/seabed_works
	name = "seabed works office"
	desc = "A diving superintendent's office with a winch house and a stores shed. Give it a base plan and the materials, float a marker buoy over the site, and it founds an underwater base on the seabed below."
	icon = 'icons/obj/computers.dmi'
	icon_state = "solar_screen"
	density = TRUE
	anchored = TRUE
	not_movable = TRUE
	flammable = FALSE
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;party;delivered;plan_code;founded;founded_at"
	var/party = null
	var/list/delivered = list()
	// The base plan it builds, as a design code (seabase_plan.dm), or "".
	var/plan_code = ""
	var/founded = FALSE
	var/founded_at = null // realtime text, for players and logs

// Every office in the world. A proc with a static list, not a global: the
// world's global init proc has no room for more.
/// Returns the static list of seabed works offices.
/proc/seabed_works_offices()
	var/static/list/offices
	if (!offices)
		offices = list()
	return offices

/obj/structure/seabed_works/New()
	..()
	if (!islist(delivered))
		delivered = list()
	var/list/offices = seabed_works_offices()
	offices |= src

/obj/structure/seabed_works/Destroy()
	var/list/offices = seabed_works_offices()
	offices -= src
	return ..()

/obj/structure/seabed_works/ex_act(severity)
	return

/// Returns the seabase plan chosen for the works, or null.
/obj/structure/seabed_works/proc/plan()
	return plan_code ? seabase_plan_from_code(plan_code) : null

// The marker buoy over seabed within reach, nearest first, or null.
/// Returns the nearest marker buoy over the seabed in range, or null.
/obj/structure/seabed_works/proc/buoy()
	var/obj/structure/buoy/marker/best = null
	for (var/obj/structure/buoy/marker/B in range(SEABED_WORKS_BUOY_RANGE, src))
		if (!B.over_seabed())
			continue
		if (!best || get_dist(B, src) < get_dist(best, src))
			best = B
	return best

// kind = list(stack type, amount needed, label) for the plan, or an empty list.
/// Returns the materials the base project needs for its plan.
/obj/structure/seabed_works/proc/requirements()
	. = list()
	var/datum/seabase_plan/D = plan()
	if (!D)
		return
	var/list/costs = D.costs()
	qdel(D)
	var/list/M = seabed_works_materials()
	for (var/kind in M)
		var/list/row = M[kind]
		if (costs[kind])
			.[kind] = list(row[1], costs[kind], row[2])

/// Returns a map of the materials still missing for the base project.
/obj/structure/seabed_works/proc/remaining()
	. = list()
	var/list/needs = requirements()
	for (var/kind in needs)
		var/list/need = needs[kind]
		var/missing = need[2] - (delivered[kind] || 0)
		if (missing > 0)
			.[kind] = missing

/// Returns text showing delivered and needed amounts of each material.
/obj/structure/seabed_works/proc/progress_text()
	var/list/parts = list()
	var/list/needs = requirements()
	for (var/kind in needs)
		var/list/need = needs[kind]
		parts += "[need[3]] [delivered[kind] || 0]/[need[2]]"
	return parts.len ? jointext(parts, ", ") : "no plan yet"

/// Returns the unfounded seabed works office of party, excluding exclude, or null.
/proc/seabed_works_office_of(party, exclude = null)
	for (var/obj/structure/seabed_works/S in seabed_works_offices())
		if (S != exclude && S.party == party && !S.founded && !QDELETED(S))
			return S
	return null

// Null when user's party may start a base here, otherwise why not.
/// Returns a text reason user cannot start a base project for new_party here, or null.
/obj/structure/seabed_works/proc/start_refusal(mob/living/human/user, new_party)
	if (!map || map.ordinal_age < ORBIT_MIN_AGE)
		return "Underwater bases can be built from 1969."
	if (!sea_layer_z() && !sea_storey_diving_on())
		return "This land has no seabed to build on."
	if (!new_party)
		return "You have no party to build for."
	var/obj/structure/seabed_works/other = seabed_works_office_of(new_party, src)
	if (other)
		return "[party_train_party_name(new_party)] already has a base project at [other.x],[other.y]."
	return null

/obj/structure/seabed_works/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client)
		return
	if (founded)
		to_chat(user, SPAN_NOTICE("It founded the base of [party_train_party_name(party)] (since [founded_at])."))
		return
	if (!party)
		start(user)
		return
	if (!plan_code)
		to_chat(user, SPAN_NOTICE("[party_train_party_name(party)] is building a base here. Give the office a base plan."))
		return
	if (length(remaining()))
		to_chat(user, SPAN_NOTICE("[party_train_party_name(party)] is building a base here: [progress_text()]."))
		return
	if (!party_train_may_board(user, party))
		to_chat(user, SPAN_WARNING("This base belongs to [party_train_party_name(party)]."))
		return
	found(user)

/// Starts an underwater base project for user's party after confirmation.
/obj/structure/seabed_works/proc/start(mob/living/human/user)
	if (IsGuestKey(user.client.key))
		to_chat(user, SPAN_WARNING("Only players with a BYOND account can build an underwater base."))
		return
	var/new_party = party_train_party_of(user)
	var/reason = start_refusal(user, new_party)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	if (player_alert(user, "Start building [party_train_party_name(new_party)]'s underwater base here? Give the office a base plan, then bring what it costs.", "Underwater base", list("Start", "Cancel")) != "Start")
		return
	// The prompt slept: check again.
	if (QDELETED(src) || party || !user.client || !Adjacent(user) || party_train_party_of(user) != new_party)
		return
	reason = start_refusal(user, new_party)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	party = new_party
	log_game("Seabed works: [key_name(user)] started a base for [party] at [x],[y],[z].")
	visible_message(SPAN_NOTICE("[user] starts an underwater base project for [party_train_party_name(party)]."))

/obj/structure/seabed_works/attackby(obj/item/W, mob/user)
	var/obj/item/ship_draught/sheet = W
	if (istype(sheet) && sheet.seabase_plan_kind())
		take_plan(user, sheet)
		return TRUE
	if (!istype(W, /obj/item/stack) || founded || !party || !plan_code)
		return ..()
	var/obj/item/stack/S = W
	var/list/needs = requirements()
	for (var/kind in needs)
		var/list/need = needs[kind]
		if (!stack_matches_recipe_material(S, need[1]))
			continue
		var/missing = need[2] - (delivered[kind] || 0)
		if (missing <= 0)
			to_chat(user, SPAN_NOTICE("The base needs no more [need[3]]."))
			return TRUE
		var/amount = min(missing, S.amount)
		if (amount < 1 || !S.use(amount))
			return TRUE
		delivered[kind] = (delivered[kind] || 0) + amount
		to_chat(user, SPAN_NOTICE("You hand over [amount] [need[3]]. [progress_text()]."))
		if (!length(remaining()))
			to_chat(user, SPAN_NOTICE("Everything is in. Float a marker buoy over the site and use the office to found the base."))
		return TRUE
	return ..()

// Why the office will not build plan D for user, or null.
/// Returns a text reason user cannot use the base plan D, or null.
/obj/structure/seabed_works/proc/plan_refusal(mob/living/human/user, datum/seabase_plan/D)
	if (!D)
		return "That base plan cannot be read."
	if (founded)
		return "This base is already built; add to it on the seabed with module kits."
	if (!party)
		return "Start the base project here first."
	var/list/problems = D.problems()
	if (problems.len)
		return "The [D.name] cannot be built as drawn: [problems[1]]"
	var/list/missing = list()
	for (var/node_id in D.nodes())
		if (!research_node_known(user, node_id))
			var/datum/research_node/N = get_research_node(node_id)
			missing += N ? N.name : node_id
	if (missing.len)
		return "Your people have not researched what the [D.name] needs: [english_list(missing)]."
	return null

// The office builds the base drawn on sheet S from now on. What has been
// handed over counts toward it.
/// Sets the base plan from draught S for user's project. Returns TRUE when it was accepted.
/obj/structure/seabed_works/proc/take_plan(mob/living/human/user, obj/item/ship_draught/S)
	var/datum/seabase_plan/D = S.seabase_plan()
	var/reason = plan_refusal(user, D)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		if (D)
			qdel(D)
		return FALSE
	plan_code = D.to_code()
	log_game("Seabed works: [key_name(user)] set the base of [party] at [x],[y],[z] to the plan [D.name] ([plan_code]).")
	to_chat(user, SPAN_NOTICE("The office will build the [D.name]. Bring [progress_text()]."))
	qdel(D)
	return TRUE

// Founds the base under the buoy. Returns the command core, or null with a
// reason told to user and nothing built.
/// Founds the underwater base at the marker buoy for user. Returns the new base or null.
/obj/structure/seabed_works/proc/found(mob/living/human/user)
	var/obj/structure/buoy/marker/B = buoy()
	if (!B)
		to_chat(user, SPAN_WARNING("Float a marker buoy on open sea within [SEABED_WORKS_BUOY_RANGE] tiles of the office to mark the site."))
		return null
	var/datum/seabase_plan/D = plan()
	var/turf/T = get_turf(B)
	// Down the water storeys the base is founded on the bottom under the buoy (storey_sea_habitats.dm).
	var/result = sea_storey_diving_on() ? seabase_storey_found(D, T, user) : seabase_found(D, locate(T.x, T.y, sea_layer_z()), user)
	qdel(D)
	if (istext(result))
		to_chat(user, SPAN_WARNING(result))
		return null
	founded = TRUE
	founded_at = time2text(world.realtime, "YYYY-MM-DD hh:mm")
	log_game("Seabed works: [key_name(user)] founded the base of [party] under [T.x],[T.y],[T.z].")
	visible_message(SPAN_NOTICE("The divers report the base of [party_train_party_name(party)] founded on the seabed under the marker buoy."))
	return result

// ---------------------------------------------------------------- founding

// Why plan D cannot be founded centred on seabed tile centre, or null.
/// Returns the reason seabase plan D cannot be founded at centre, or null when it can.
/proc/seabase_site_refusal(datum/seabase_plan/D, turf/centre)
	if (!D || length(D.problems()))
		return "The base plan cannot be built as drawn."
	if (!sea_layer_cell(centre))
		return "There is no open seabed under the buoy."
	var/zone = sea_zone_of(centre)
	if (zone > D.hull_rating)
		return "The seabed under the buoy is [sea_zone_name(zone)], deeper than her hull is built for ([sea_zone_name(D.hull_rating)]). Move the buoy or raise her hull rating."
	for (var/at in D.cells)
		var/list/xy = splittext(at, ",")
		var/turf/C = station_plan_turf(centre, text2num(xy[1]), text2num(xy[2]))
		if (!C)
			return "The base would run off the edge of the seabed."
		if (habitat_module_refusal(C, null))
			return "Something on the seabed is in the way of her [seabase_plan_pieces()[D.cells[at]]["name"]]."
		for (var/turf/S in range(2, C))
			if (!sea_layer_cell(S) && !habitat_shared_hull(S))
				return "Her [seabase_plan_pieces()[D.cells[at]]["name"]] would stand on rock; the whole base must stand on open seabed."
			if (sea_zone_of(S) > D.hull_rating)
				return "Part of the base would stand in [sea_zone_name(sea_zone_of(S))], deeper than her hull is built for."
	return null

// Builds plan D centred on seabed tile centre. Returns the command core, or
// the reason it cannot be built (nothing is built then).
/// Founds seabase plan D at centre. Returns the refusal reason when the site is not acceptable.
/proc/seabase_found(datum/seabase_plan/D, turf/centre, mob/builder)
	var/reason = seabase_site_refusal(D, centre)
	if (reason)
		return reason
	var/list/hops = D.hops()
	var/obj/structure/habitat_core/command = null
	// Nearest the command module first, so each docks to those built.
	for (var/at in hops)
		var/list/xy = splittext(at, ",")
		var/list/P = seabase_plan_pieces()[D.cells[at]]
		var/turf/T = station_plan_turf(centre, text2num(xy[1]), text2num(xy[2]))
		var/obj/structure/habitat_core/C = habitat_unfold(T, P["kind"], P["core"], D.outer_dir(at) || SOUTH, D.cells[at] != "C", builder)
		C.hull_rating = D.hull_rating
		if (D.cells[at] == "C")
			command = C
	seabase_fit_command(command, builder)
	return command

// The command module's machines: bunks and a crate (the "station" layout),
// then life support along the north row and a bilge pump and fuel cell on
// the south row, all on one cable.
/// Builds out the base around habitat core C according to its plan.
/proc/seabase_fit_command(obj/structure/habitat_core/C, mob/builder)
	var/cx = C.x
	var/cy = C.y
	var/z = C.z
	habitat_furnish(C, "station", builder)
	var/list/spine = orbit_station_cable_run(cx - 1, cy + 1, cx + 1, cy + 1, z)
	orbit_station_cable_run(cx + 1, cy + 1, cx + 1, cy - 1, z)
	orbit_station_cable_run(cx, cy - 1, cx + 1, cy - 1, z)
	orbit_station_place(/obj/structure/life_support/heater, cx - 1, cy + 1, z)
	orbit_station_place(/obj/structure/life_support/scrubber, cx, cy + 1, z)
	orbit_station_place(/obj/structure/life_support/electrolyser, cx + 1, cy + 1, z)
	orbit_station_place(/obj/structure/life_support/bilge_pump, cx, cy - 1, z)
	var/obj/structure/civ_generator/fuel_cell/F = orbit_station_place(/obj/structure/civ_generator/fuel_cell, cx + 1, cy - 1, z)
	F.hydrogen = F.tank_max
	F.oxygen = F.tank_max
	var/obj/structure/cable/joint = spine[1]
	joint.rebuild_supply()
	var/obj/structure/closet/crate/crate = locate() in locate(cx - 1, cy - 1, z)
	if (crate)
		for (var/path_type in list(/obj/item/habitat_sealant, /obj/item/habitat_sealant, /obj/item/stack/cable_coil/yellow, /obj/item/sorbent_cartridge, /obj/item/sorbent_cartridge))
			new path_type(crate)
		for (var/i in 1 to 4)
			new /obj/item/weapon/reagent_containers/food/snacks/MRE/generic(crate)
		for (var/i in 1 to 2)
			new /obj/item/weapon/reagent_containers/food/drinks/bottle/canteen(crate)

#undef SEABED_WORKS_BUOY_RANGE
#undef SEABED_WORKS_LINE_TIME
#undef SEABED_WORKS_LINE_REACH
