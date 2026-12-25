// Expedition route knowledge is separate from a local terrain sketch. A route
// identifies a particular generated island, not whichever island replaces it
// after a reroll. Only the navigator's observations or an actual chart teach it.
#define SEA_ROUTE_LIMIT 12

/mob/living/human/var/list/known_sea_routes
/obj/item/weapon/cartography_map/var/list/sea_routes
/obj/structure/hull_tiller/var/sea_route_key
/obj/structure/hull_tiller/var/sea_route_heading
/obj/structure/hull_tiller/var/sea_route_by
/obj/structure/hull_tiller/var/sea_route_short = FALSE
/obj/structure/hull_tiller/var/sea_route_abandon

/// Returns TRUE when key is a valid route coordinate string.
/proc/sea_route_key_valid(key)
	var/static/regex/coordinates = regex("^(0|\[1-9\]\[0-9\]{0,2}),(0|\[1-9\]\[0-9\]{0,2})$")
	return istext(key) && coordinates.Find(key)

/// Returns TRUE when routes is a valid list of sea routes within the limit.
/proc/sea_routes_valid(list/routes)
	if (!islist(routes) || length(routes) > SEA_ROUTE_LIMIT)
		return FALSE
	var/static/regex/seed_shape = regex("^\[0-9a-f\]{16}:\[0-9\]{1,3}:\[0-9\]{1,3}:r\[0-9\]{1,8}$")
	for (var/key in routes)
		if (!sea_route_key_valid(key) || !istext(routes[key]) || !seed_shape.Find(routes[key]))
			return FALSE
	return TRUE

/// Returns the chart template for the route key, or null if lost or unknown.
/proc/sea_route_template(key)
	var/list/tiles = world_chart["tiles"]
	var/list/row = islist(tiles) ? tiles[key] : null
	var/list/template = islist(row) && row["state"] != "LOST" ? row["template"] : null
	if (islist(template) && length(template["coast"]))
		return template
	return null

/// Returns the seed of the route key's template, or null.
/proc/sea_route_seed(key)
	var/list/template = sea_route_template(key)
	return template ? template["seed"] : null

/// Returns a display label for the route key.
/proc/sea_route_label(key)
	var/list/land = sea_route_template(key)
	return land ? "[capitalize(world_chart_tile_label(land))] ([key])" : "Unverified route ([key])"

/// Returns TRUE when H knows the route key and seed from their records, voyages or the chart.
/proc/sea_route_known(mob/living/human/H, key, seed)
	if (sea_routes_valid(H.known_sea_routes) && H.known_sea_routes[key] == seed)
		return TRUE
	var/list/coords = splittext(key, ",")
	if (voyage_seen(voyage_owner(H), text2num(coords[1]), text2num(coords[2])))
		return TRUE
	var/list/tiles = world_chart["tiles"]
	var/list/row = tiles[key]
	if (row["state"] == "SETTLED")
		return TRUE
	var/claim = island_access_claimant_at(key)
	return row["state"] == "CLAIMED" && claim && island_access_admits(H, claim)

/// Returns the cardinal direction from from toward the point x, y, or 0 when equal.
/proc/sea_route_bearing(list/from, x, y)
	var/dx = x - from[1]
	var/dy = y - from[2]
	if (!dx && !dy)
		return 0
	if (abs(dx) >= abs(dy))
		return dx > 0 ? EAST : WEST
	return dy > 0 ? NORTH : SOUTH

/// Adds the route key and seed to routes, dropping the oldest when full, and returns the list.
/proc/sea_route_remember(list/routes, key, seed)
	if (!sea_routes_valid(routes))
		routes = list()
	if (!(key in routes) && routes.len >= SEA_ROUTE_LIMIT)
		routes.Cut(1, 2)
	routes[key] = seed
	return routes

/obj/item/weapon/cartography_map/verb/study_sea_route()
	set name = "Study Sea Route"
	set category = null
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || loc != H || H.incapacitated() || travel_hold_refuses(H, src) || !length(sea_routes) || !sea_routes_valid(sea_routes))
		return
	var/list/options = list()
	for (var/key in sea_routes)
		options[sea_route_label(key)] = key
	var/choice = WWinput(H, "Remember which route? Your oldest entry is replaced if your memory is full.", "Sea routes", "Cancel", options + list("Cancel"))
	var/key = options[choice]
	if (!key || QDELETED(src) || QDELETED(H) || loc != H || H.incapacitated() || travel_hold_refuses(H, src) || !sea_routes_valid(sea_routes) || !sea_routes[key])
		return
	H.known_sea_routes = sea_route_remember(H.known_sea_routes, key, sea_routes[key])
	to_chat(H, SPAN_NOTICE("You memorize the route to [sea_route_label(key)]."))

/obj/item/weapon/cartography_map/verb/transcribe_sea_route()
	set name = "Transcribe Sea Route"
	set category = null
	set src in usr
	var/mob/living/human/H = usr
	if (!istype(H) || !sea_chart_writable(H))
		return
	if (!world_chart_refresh() || QDELETED(src) || QDELETED(H) || !sea_chart_writable(H))
		return
	var/list/options = list()
	var/list/available = list()
	var/list/tiles = world_chart["tiles"]
	if (islist(tiles))
		for (var/key in tiles)
			var/list/T = sea_route_template(key)
			if (!T || !sea_route_key_valid(key))
				continue
			if (sea_route_known(H, key, T["seed"]))
				options[sea_route_label(key)] = key
				available[key] = T["seed"]
	if (!length(options))
		to_chat(H, SPAN_NOTICE("You know no sea routes to transcribe. Study a chart or scout unknown waters."))
		return
	var/choice = WWinput(H, "Copy one known route onto this chart. A full chart replaces its oldest route.", "Sea routes", "Cancel", options + list("Cancel"))
	var/key = options[choice]
	if (!key || QDELETED(src) || QDELETED(H) || !sea_chart_writable(H) || sea_route_seed(key) != available[key] || !sea_route_known(H, key, available[key]))
		return
	sea_routes = sea_route_remember(sea_routes, key, available[key])
	H.known_sea_routes = sea_route_remember(H.known_sea_routes, key, available[key])
	to_chat(H, SPAN_NOTICE("You transcribe the route to [sea_route_label(key)]."))

/// Returns TRUE when H holds this chart and a pen and can write on it.
/obj/item/weapon/cartography_map/proc/sea_chart_writable(mob/living/human/H)
	if (loc != H || H.incapacitated() || travel_hold_refuses(H, src) || chart_land || length(contents))
		return FALSE
	var/obj/item/pen = H.l_hand == src ? H.r_hand : (H.r_hand == src ? H.l_hand : null)
	return istype(pen, /obj/item/weapon/pen) && cartography_copy_light(H)

// The chart shelf is part of the ship's tiller, so there is exactly one
// place that determines the course. The chart itself stays a physical item.
/// Returns the chart held in the tiller, or null.
/obj/structure/hull_tiller/proc/sea_chart()
	for (var/obj/item/weapon/cartography_map/M in contents)
		if (!QDELETED(M))
			return M
	return null

/// Returns TRUE when H may use the chart station at the tiller.
/obj/structure/hull_tiller/proc/sea_chart_access(mob/living/human/H, underway = FALSE)
	var/datum/craft_body/built/B = body()
	return istype(H) && H.client && !IsGuestKey(H.client.key) && !H.incapacitated() && H.Adjacent(src) && H.z == z && B && B.contains(get_turf(H)) && craft.helm_access(H) == CRAFT_HELM_FREE && (underway || !voyage) && !crossing_hold_current() && !travel_hold_refuses(H, src) && !persistence_save_active()

/obj/structure/hull_tiller/attackby(obj/item/I, mob/living/human/H)
	if (!istype(I, /obj/item/weapon/cartography_map))
		return ..()
	var/obj/item/weapon/cartography_map/M = I
	if (!sea_chart_access(H) || sea_chart() || M.loc != H || M.chart_land || length(M.contents) || (!isnull(M.sea_routes) && !sea_routes_valid(M.sea_routes)))
		to_chat(H, SPAN_WARNING("At the helm, use a blank or sea-route map in the empty chart station."))
		return
	if (H.transfer_held_item_to(M, src))
		sea_chart_clear_course()
		to_chat(H, SPAN_NOTICE("You slot the map into the ship's chart station. Choose a course at the tiller."))

/// Takes chart M out of the tiller into H's hands and clears the course.
/obj/structure/hull_tiller/proc/sea_chart_eject(mob/living/human/H, obj/item/weapon/cartography_map/M)
	if (!M || M != sea_chart() || !sea_chart_access(H, TRUE))
		return
	sea_chart_clear_course()
	M.forceMove(get_turf(src))
	H.put_in_hands(M)

/// Clears the plotted sea route and its settings.
/obj/structure/hull_tiller/proc/sea_chart_clear_course()
	sea_route_key = null
	sea_route_heading = 0
	sea_route_by = null
	sea_route_short = FALSE
	sea_route_abandon = null

/// Returns the chart station status text: empty, no course, or the plotted course.
/obj/structure/hull_tiller/proc/sea_chart_status()
	if (!sea_chart())
		return "Chart station empty."
	if (!sea_route_heading)
		return "No course plotted."
	return "Course: [sea_route_key ? sea_route_label(sea_route_key) : "scouting"] ([dir2text(sea_route_heading)])."

/// Opens the chart station orders menu for H at the tiller.
/obj/structure/hull_tiller/proc/sea_chart_orders(mob/living/human/H)
	if (!sea_chart_access(H))
		return
	var/obj/item/weapon/cartography_map/M = sea_chart()
	if (!M)
		to_chat(H, SPAN_NOTICE("Insert a blank map to plot a scouting bearing, or a sea chart to plot an expedition." ))
		return
	if (!world_chart_refresh() || QDELETED(src) || QDELETED(H) || M != sea_chart() || !sea_chart_access(H))
		return
	var/list/from = voyage_origin()
	if (!from)
		to_chat(H, SPAN_WARNING("These waters are not on the expedition chart."))
		return
	var/list/scout = list("Scout north" = NORTH, "Scout south" = SOUTH, "Scout east" = EAST, "Scout west" = WEST)
	var/list/options = list()
	if (sea_routes_valid(M.sea_routes))
		for (var/key in M.sea_routes)
			if (sea_route_seed(key) == M.sea_routes[key])
				options[sea_route_label(key)] = key
	var/short_order = sea_route_short ? "Require full rations" : "Allow short rations"
	var/list/actions = list("Clear course", "Remove chart", short_order)
	if (sea_route_key && expedition_land_unsettled())
		actions += sea_route_abandon ? "Keep this land" : "Abandon this land on departure"
	var/choice = WWinput(H, sea_chart_status(), "Chart station", "Cancel", options + scout + actions + list("Cancel"))
	if (QDELETED(src) || QDELETED(H) || M != sea_chart() || !sea_chart_access(H) || !choice || choice == "Cancel")
		return
	if (choice == "Remove chart")
		sea_chart_eject(H, M)
		return
	if (choice == "Clear course")
		sea_chart_clear_course()
		return
	if (choice == short_order)
		sea_route_short = !sea_route_short
		return
	if (choice == "Keep this land")
		sea_route_abandon = null
		return
	if (choice == "Abandon this land on departure")
		var/expected = sea_route_key
		var/land = expedition_land_key()
		if (expected && land && abandon_choice(H) && !QDELETED(src) && !QDELETED(H) && M == sea_chart() && sea_chart_access(H) && expected == sea_route_key && land == expedition_land_key() && expedition_land_unsettled())
			sea_route_abandon = land
		return
	var/key = options[choice]
	var/heading = scout[choice]
	if (key)
		var/list/coords = splittext(key, ",")
		if (sea_routes_valid(M.sea_routes) && sea_route_seed(key) == M.sea_routes[key])
			heading = sea_route_bearing(from, text2num(coords[1]), text2num(coords[2]))
	if (!heading)
		return
	sea_route_abandon = null
	sea_route_key = key
	sea_route_heading = heading
	sea_route_by = H.client.ckey
	// What lies that way (voyage_waters.dm), read before she sails.
	var/list/target = key ? splittext(key, ",") : voyage_scout_target(from, heading)
	var/list/at = target ? list(text2num("[target[1]]"), text2num("[target[2]]")) : null
	var/tiles = key && at ? voyage_distance(from, at[1], at[2]) : voyage_scout_length()
	var/list/W = voyage_waters_toward(heading, at)
	to_chat(H, SPAN_NOTICE("[sea_chart_status()] Sail straight out through that edge to depart."))
	to_chat(H, SPAN_NOTICE(voyage_waters_text(W, length(voyage_crew()), tiles)))

// Only an outward attempt against the actual bound is a departure. In
// particular a hull touching two edges cannot take the other edge's course.
/// Returns the sea chart boundary the craft is heading for, or null when it has no helm and chart.
/datum/craft/proc/sea_chart_boundary()
	var/datum/craft_body/built/B = body
	if (!istype(B) || !B.placed() || istype(B, /datum/craft_body/built/air))
		return null
	var/obj/structure/hull_tiller/T = locate(/obj/structure/hull_tiller) in locate(B.px, B.py, B.z) // any storey: the helm is found by its craft
	if (!T || T.craft != src || T.sea_route_heading != body.heading() || !T.sea_chart())
		return null
	var/list/box = B.sea_edge_bounds()
	if (!length(box))
		return null
	switch (T.sea_route_heading)
		if (NORTH) if (box[4] == world.maxy) return T
		if (SOUTH) if (box[2] == 1) return T
		if (EAST) if (box[3] == world.maxx) return T
		if (WEST) if (box[1] == 1) return T
	return null

/// Sets the ship off along the plotted sea route, sending a crewman to start the voyage.
/obj/structure/hull_tiller/proc/sea_chart_depart(tile_time)
	set waitfor = FALSE
	if (QDELETED(src) || !craft || !sea_route_heading || voyage)
		return
	var/obj/item/weapon/cartography_map/M = sea_chart()
	var/mob/living/human/H
	for (var/mob/living/human/R in voyage_crew())
		if (sea_route_by && R.client && R.client.ckey == sea_route_by && craft.helm_access(R) == CRAFT_HELM_FREE)
			H = R
			break
	if (!M || !H)
		craft.crew_message(SPAN_WARNING("The plotted voyage needs its chart and the navigator who plotted it aboard."))
		return
	var/why = voyage_refusal(H) || craft.gangplank_refusal()
	var/list/from = voyage_origin()
	var/owner = voyage_owner(H)
	if (why || !from || !owner)
		to_chat(H, SPAN_WARNING(why || "These waters are not on the expedition chart."))
		return
	var/key = sea_route_key
	var/heading = sea_route_heading
	var/list/target = key ? splittext(key, ",") : voyage_scout_target(from, heading)
	if (!target)
		return
	var/x = text2num("[target[1]]")
	var/y = text2num("[target[2]]")
	var/seed
	var/tiles = voyage_scout_length()
	var/label = "unknown waters to the [dir2text(heading)]"
	if (key)
		seed = sea_routes_valid(M.sea_routes) ? M.sea_routes[key] : null
		if (!seed || seed != sea_route_seed(key) || sea_route_bearing(from, x, y) != heading)
			to_chat(H, SPAN_WARNING("This route is stale or does not lead from this edge. Plot a new course."))
			return
		why = landfall_rest_refusal() || voyage_island_refusal(x, y)
		if (why)
			to_chat(H, SPAN_WARNING(why))
			return
		tiles = voyage_distance(from, x, y)
		label = sea_route_label(key)
	else if (x == from[1] && y == from[2])
		to_chat(H, SPAN_WARNING("The chart does not reach any farther on that bearing."))
		return
	// The waters out over this edge (voyage_waters.dm), at the place she crossed it.
	var/list/waters = voyage_waters_toward(heading, list(x, y))
	if (!sea_route_short && length(voyage_rations()) < voyage_rations_needed(length(voyage_crew()), tiles, waters))
		to_chat(H, SPAN_WARNING("Not enough rations. Stock the ship or allow short rations at the chart station."))
		return
	var/abandon = key && sea_route_abandon && sea_route_abandon == expedition_land_key() && expedition_land_unsettled()
	if (set_out(H, key ? "course" : "scout", x, y, owner, tiles, label, seed, tile_time, waters))
		sea_chart_clear_course()
		if (voyage && abandon)
			voyage["abandon"] = TRUE

/// Returns TRUE when R is a valid saved sea chart record.
/proc/sea_chart_record_valid(list/R)
	return islist(R) && R.len == 2 && istext(R["name"]) && length(R["name"]) <= MAX_NAME_LEN && (isnull(R["routes"]) || sea_routes_valid(R["routes"]))

/// Recreates a saved sea chart item at where from record R.
/proc/sea_chart_restore(list/R, atom/where)
	if (!sea_chart_record_valid(R))
		return
	var/obj/item/weapon/cartography_map/M = new(where)
	M.name = R["name"]
	var/list/routes = R["routes"]
	M.sea_routes = routes?.Copy()

#undef SEA_ROUTE_LIMIT
