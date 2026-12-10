// ============================================================
// Subsea cable, hull cable glands and cable landing stations
// (step 5 of the underwater bases plan)
// ------------------------------------------------------------
// Bare power cable laid on the open seabed shorts out in the sea and
// carries nothing. Subsea cable is armoured and sealed: it is laid like any
// cable (use the coil where you stand), on land, in shallow water or on the
// seabed by a diver, and it joins ordinary cable end to end.
//
// Where a run reaches open sea, a subsea cable laid on the surface and one
// on the seabed straight below join by themselves, the way a sealed data
// cable's feedthrough does (physical_data_lan.dm). Nothing about that link is
// saved: each end finds the other when it is laid or loaded.
//
// A hull cable gland, fitted to a habitat module's hull from inside or
// outside, carries a short piece of subsea cable through the panel without
// breaching it. Sealed data cable can be laid through a gland as well.
//
// A cable landing station on the shore joins every cable on its tile, so the
// subsea run comes ashore into the land's grid, and its board reports the
// run: supply and demand, its length, and any break.
//
// A dropped anchor, a dragged trawl or an explosion cuts a subsea cable. A
// cut piece carries nothing until a diver splices it with a piece of subsea
// cable. Wirecutters take a subsea cable up, slowly.
// ============================================================

#define SUBSEA_CABLE_COLOR "#3c4650"
#define SUBSEA_CABLE_CUT_COLOR "#8a4a2a"
#define SUBSEA_CABLE_SPLICE_TIME (5 SECONDS)
#define SUBSEA_CABLE_TAKE_UP_TIME (5 SECONDS)
#define HULL_GLAND_FIT_TIME (3 SECONDS)
// Most cable tiles a landing station's survey walks.
#define SUBSEA_SURVEY_LIMIT 2048

// TRUE where bare cable shorts out: open seabed, not under a vessel's frame.
/// Returns TRUE when T is uncovered sea layer water where a cable would short.
/proc/cable_shorted_at(turf/T)
	return istype(T, /turf/floor/beach/water/deep/saltwater/underwater/sea_layer) && !T.iscovered()

/// Returns TRUE when cable C shorts out where it lies: bare cable on the sea layer's open seabed or in the water storeys (storey_sea_works.dm). Subsea cable never does.
/proc/cable_shorted(obj/structure/cable/C)
	if (istype(C, /obj/structure/cable/subsea))
		return FALSE
	return cable_shorted_at(C.loc) || storey_in_open_water(C)

// Called once a coil has laid C (cables_types.dm). A landing station on the
// tile takes it into its junction.
/// Called after a cable is laid. Joins cables at a landing or interconnector station on the tile.
/obj/structure/cable/proc/cable_laid(mob/user)
	for (var/obj/structure/cable_landing/L in loc)
		L.join_cables()
		return
	// An interconnector station is a landing station too (subsea_interconnector.dm).
	for (var/obj/structure/civ_generator/interconnector/I in loc)
		cable_landing_join(loc)
		return

// ---------------------------------------------------------------- the cable

/obj/structure/cable/subsea
	name = "subsea cable"
	desc = "Armoured, sealed power cable for the seabed. It joins ordinary cable end to end."
	cable_color = "subsea"
	color = SUBSEA_CABLE_COLOR
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;severed"
	// Cut by an anchor, a trawl or a blast; nothing flows until it is spliced.
	var/severed = FALSE

/obj/structure/cable/subsea/New()
	..()
	cable_color = "subsea"
	update_icon()

/obj/structure/cable/subsea/update_icon()
	..()
	color = severed ? SUBSEA_CABLE_CUT_COLOR : SUBSEA_CABLE_COLOR

/obj/structure/cable/subsea/conducts()
	return !severed && (!wiring_frame || mounted_axis())

/obj/structure/cable/subsea/cable_laid(mob/user)
	..()
	feed_link()

/obj/structure/cable/subsea/on_runtime_spawn()
	..()
	update_icon()
	feed_link()

/obj/structure/cable/subsea/after_load()
	. = ..()
	update_icon()
	feed_link()

// The tile straight above or below where the run passes between open sea
// and the seabed, or null.
/// Returns the turf where this cable feeds the data riser, or null when not on a turf.
/obj/structure/cable/subsea/proc/feed_tile()
	if (!isturf(loc))
		return null
	// On the water storeys the surface and the bottom are the same tile (storey_sea_works.dm).
	if (sea_storey_diving_on())
		return sea_storey_seabed_cell(loc)
	return civ_data_lan_riser_tile(loc)

// Joins this cable to the subsea cable on its feed tile, both ways.
/// Links this cable to other subsea cables on its riser tile. Returns TRUE when it joined any.
/obj/structure/cable/subsea/proc/feed_link()
	var/turf/T = feed_tile()
	if (!T)
		return FALSE
	var/joined = FALSE
	for (var/obj/structure/cable/subsea/N in T)
		if (N == src || QDELETED(N))
			continue
		if (T == loc && !sea_storey_feed_pair(src, N))
			continue
		if (!riser_links)
			riser_links = list()
		if (!N.riser_links)
			N.riser_links = list()
		riser_links |= N
		N.riser_links |= src
		joined = TRUE
	if (joined)
		rebuild_supply()
	return joined

/// Cuts the cable and rebuilds the supply of its neighbours. Returns FALSE if already severed.
/obj/structure/cable/subsea/proc/sever()
	if (severed)
		return FALSE
	severed = TRUE
	update_icon()
	for (var/obj/structure/cable/C in connections)
		if (!QDELETED(C))
			C.rebuild_supply()
	for (var/obj/structure/cable/C in riser_links)
		if (!QDELETED(C))
			C.rebuild_supply()
	rebuild_supply()
	return TRUE

/// Repairs a severed cable. Returns TRUE when it was severed and is now spliced.
/obj/structure/cable/subsea/proc/splice()
	if (!severed)
		return FALSE
	severed = FALSE
	update_icon()
	rebuild_supply()
	return TRUE

/obj/structure/cable/subsea/ex_act(severity)
	if (severity <= 2)
		sever()

/obj/structure/cable/subsea/examine(mob/user)
	. = ..()
	if (severed)
		to_chat(user, SPAN_WARNING("It is cut through. Splice it with a piece of subsea cable."))
	if (feed_tile())
		to_chat(user, "Here it runs between the surface and the seabed[length(riser_links) ? "" : ", but no subsea cable meets it on the other side yet"].")

/obj/structure/cable/subsea/attackby(obj/item/W, mob/user, params)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(W) || H.z != z || !within_reach(H, src) || !isturf(loc))
		return
	if (istype(W, /obj/item/stack/cable_coil/subsea))
		var/obj/item/stack/cable_coil/subsea/S = W
		if (!severed)
			to_chat(H, "It is whole.")
			return
		to_chat(H, SPAN_NOTICE("You start splicing the cut cable..."))
		if (!do_after(H, SUBSEA_CABLE_SPLICE_TIME, src) || QDELETED(S) || S.amount < 1 || !severed)
			return
		S.use(1)
		splice()
		H.visible_message("[H] splices the subsea cable.", SPAN_NOTICE("You splice the cable. It carries power again."))
		return
	if (is_tool(W, TOOL_WIRECUTTER))
		to_chat(H, SPAN_NOTICE("You start working through the cable's armour..."))
		if (!do_after(H, SUBSEA_CABLE_TAKE_UP_TIME, src) || QDELETED(src))
			return
		var/turf/T = loc
		H.visible_message("[H] cuts the subsea cable.", SPAN_NOTICE("You cut the cable and take up the piece."))
		playsound(T, usesound, 100, FALSE)
		qdel(src)
		new /obj/item/stack/cable_coil/subsea(T, 1)
		return

// ---------------------------------------------------------------- the coil

/obj/item/stack/cable_coil
	// What a coil lays (cables_types.dm).
	var/cable_type = /obj/structure/cable

/obj/item/stack/cable_coil/subsea
	name = "subsea cable"
	singular_name = "subsea cable piece"
	desc = "A drum of armoured, sealed power cable for the seabed. Lay it where you stand like any cable; it also splices a cut subsea cable."
	cable_color = "subsea"
	color = SUBSEA_CABLE_COLOR
	cable_type = /obj/structure/cable/subsea
	sinkable = FALSE

/obj/item/stack/cable_coil/subsea/update_icon()
	..()
	name = amount < 3 ? "subsea cable piece" : "subsea cable"

// ---------------------------------------------------------------- cuts

/obj/structure/cable/subsea/var/tmp/last_cause = null

// Cuts every whole subsea cable on seabed tile B. Returns how many.
/// Snags and breaks the subsea cable on seabed turf B because of cause. Returns the number of cables affected.
/proc/subsea_cable_snag(turf/B, cause)
	. = 0
	if (!B)
		return
	// On the water storeys only cable lying on the bottom is snagged.
	var/bottom = sea_storey_diving_on() ? sea_seabed_storey(B) : null
	for (var/obj/structure/cable/subsea/C in B)
		if (bottom && storey_of(C) != bottom)
			continue
		if (C.sever())
			C.last_cause = cause
			.++

// The seabed tile under open sea at surface tile T, or null.
/// Returns the seabed turf under surface turf T, or null when T is not open sea surface.
/proc/subsea_seabed_under(turf/T)
	// On the water storeys the bottom lies under the same tile (storey_sea_works.dm).
	if (sea_storey_diving_on())
		return sea_storey_seabed_cell(T)
	var/z = sea_layer_z()
	if (!T || !z || !map || T.z != map.sea_layer_surface_z || !sea_layer_open_surface(T))
		return null
	var/turf/B = locate(T.x, T.y, z)
	return sea_layer_cell(B) ? B : null

// Called when a hull's anchor is called down (craft/under_way.dm): each of
// her anchors that falls on subsea cable cuts it.
/// Drops the anchor of craft C onto the seabed, snagging any cable below. Returns the number of cables snagged.
/proc/subsea_cable_anchor_drop(datum/craft/C)
	. = 0
	if (!C || !sea_layer_z())
		return
	for (var/obj/structure/hull_anchor/A in hull_anchors)
		var/turf/T = get_turf(A)
		if (!T || QDELETED(A) || craft_at(T) != C)
			continue
		. += subsea_cable_snag(subsea_seabed_under(T), "anchor")

// Called when a trawl is dragged over surface tile T (fishing_grounds.dm).
/// Snags the cable under the surface turf T from trawling. Returns the number of cables affected.
/proc/subsea_cable_trawled(turf/T)
	return subsea_cable_snag(subsea_seabed_under(T), "trawl")

// ---------------------------------------------------------------- the gland

/obj/item/hull_gland
	name = "hull cable gland"
	desc = "A sealed, bolted fitting that carries a cable through a habitat module's hull. Stand beside a hull panel, inside the module or outside it, and use the gland on the panel."
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "connector"
	color = "#8a96a0"
	w_class = ITEM_SIZE_SMALL
	sinkable = FALSE

/obj/structure/hull_gland
	name = "hull cable gland"
	desc = "A sealed fitting carrying cable through the hull without breaching it. Unbolt it with a wrench."
	icon = 'icons/obj/machines/power.dmi'
	icon_state = "connector"
	color = "#8a96a0"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	flammable = FALSE
	layer = 3.92

/// Returns the hull gland on turf T, or null.
/proc/hull_gland_at(turf/T)
	return T ? (locate(/obj/structure/hull_gland) in T) : null

// Fits the gland to hull panel W from where H stands. Returns the gland.
/// Tries to fit the gland onto hull panel W for H. Returns null when it cannot be fitted.
/obj/item/hull_gland/proc/fit(turf/wall/habitat_shell/W, mob/living/human/H)
	if (!istype(W) || !istype(H) || H.stat != CONSCIOUS || !H.can_use_hands() || !H.item_is_in_hands(src) || !isturf(H.loc) || H.z != W.z || get_dist(H, W) != 1)
		return null
	var/d = get_dir(W, H)
	if (!(d in cardinal))
		to_chat(H, SPAN_WARNING("Stand square in front of the panel."))
		return null
	if (hull_gland_at(W))
		to_chat(H, SPAN_WARNING("That panel already has a gland."))
		return null
	var/turf/across = get_step(W, turn(d, 180))
	if (!across || (!istype(H.loc, /turf/floor/habitat) && !istype(across, /turf/floor/habitat)))
		to_chat(H, SPAN_WARNING("A gland goes through a panel between a module's floor and the outside, or between two modules."))
		return null
	to_chat(H, SPAN_NOTICE("You start fitting the gland..."))
	if (!do_after(H, HULL_GLAND_FIT_TIME, W) || QDELETED(src) || !H.item_is_in_hands(src) || hull_gland_at(W) || get_dist(H, W) != 1)
		return null
	H.drop_from_inventory(src)
	qdel(src)
	return hull_gland_fit(W, d)

// Fits a gland and its piece of cable, running across the panel along d.
/// Fits a hull gland and its cable stub into habitat shell wall W facing direction d.
/proc/hull_gland_fit(turf/wall/habitat_shell/W, d)
	var/obj/structure/hull_gland/G = new(W)
	var/obj/structure/cable/subsea/gland/C = new(W)
	C.set_cable_shape(d, turn(d, 180))
	C.link_end_neighbors()
	C.rebuild_supply()
	return G

/turf/wall/habitat_shell/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/hull_gland))
		var/obj/item/hull_gland/G = W
		if (G.fit(src, user))
			user.visible_message("[user] fits a cable gland to the hull.", SPAN_NOTICE("You fit the gland. Lay cable up to it from either side."))
		return
	return ..()

/obj/structure/hull_gland/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || !is_tool(W, TOOL_WRENCH) || H.stat != CONSCIOUS || !H.can_use_hands() || !within_reach(H, src) || H.z != z)
		return ..()
	var/turf/T = loc
	to_chat(H, SPAN_NOTICE("You start unbolting the gland..."))
	if (!do_after(H, HULL_GLAND_FIT_TIME, src) || QDELETED(src))
		return
	for (var/obj/structure/cable/subsea/gland/C in T)
		qdel(C)
	for (var/obj/structure/data_lan_cable/D in T)
		new D.coil_type(get_turf(H), 1)
		qdel(D)
	new /obj/item/hull_gland(get_turf(H))
	qdel(src)
	to_chat(H, SPAN_NOTICE("You take the gland out of the hull."))

/obj/structure/hull_gland/examine(mob/user)
	. = ..()
	var/obj/structure/cable/subsea/gland/C = locate() in loc
	to_chat(user, C ? "Its cable carries [power_text(C.powerflow)] of supply." : "It has no cable through it.")

// The piece through a gland comes out with the gland, not on its own.
/obj/structure/cable/subsea/gland
	name = "gland cable"
	desc = "Subsea cable sealed through a hull cable gland."

/obj/structure/cable/subsea/gland/attackby(obj/item/W, mob/user, params)
	if (is_tool(W, TOOL_WIRECUTTER))
		to_chat(user, SPAN_WARNING("It is sealed into the gland. Unbolt the gland with a wrench."))
		return
	return ..()

// ---------------------------------------------------------------- the station

/obj/structure/cable_landing
	name = "cable landing station"
	desc = "A shore station where a subsea cable comes ashore. Every cable laid onto its tile joins the others there, and its board reports the run out to sea."
	icon = 'icons/obj/computers.dmi'
	icon_state = "power_screen"
	density = TRUE
	anchored = TRUE
	not_movable = TRUE
	flammable = FALSE

/obj/structure/cable_landing/New()
	..()
	join_cables()

/obj/structure/cable_landing/after_load()
	. = ..()
	join_cables()

// Map-placed and loaded wiring joins once everything is in (cable_shapes.dm).
/obj/structure/cable_landing/map_cable_attach(obj/structure/cable/C)
	join_cables()

// Joins every cable on the tile to every other, both ways.
/// Joins the cables at this landing station.
/obj/structure/cable_landing/proc/join_cables()
	return cable_landing_join(loc)

// Joins every cable on landing tile T to every other, both ways, and
// returns how many there are (also used by subsea_interconnector.dm).
/// Joins the cable pieces at landing turf T together. Returns the number joined, or 0 when T is not a turf.
/proc/cable_landing_join(turf/T)
	if (!isturf(T))
		return 0
	var/list/here = list()
	for (var/obj/structure/cable/C in T)
		if (!QDELETED(C))
			here += C
	for (var/obj/structure/cable/A in here)
		for (var/obj/structure/cable/B in here)
			if (A != B)
				A.connections |= B
	if (here.len)
		var/obj/structure/cable/first = here[1]
		first.rebuild_supply()
	return here.len

/obj/structure/cable_landing/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/C = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (C)
			join_cables()
			to_chat(user, SPAN_NOTICE("You run the cable into the station."))
		return
	return ..()

// The run through the station: every cable reached through connections and
// feed links, whole or cut. list("tiles", "subsea", "breaks" (cables),
// "shorted", "truncated", "edge").
/// Returns a survey of the cable run from this landing station.
/obj/structure/cable_landing/proc/survey()
	return cable_landing_survey(loc)

// The same for the cable on any landing tile T. "edge" is TRUE when whole
// subsea cable on the run lies within edge_reach tiles of the world's edge.
/// Surveys the cable network reachable from landing turf T, up to edge_reach, and reports what it connects to.
/proc/cable_landing_survey(turf/T, edge_reach = 0)
	var/list/pending = list()
	var/list/seen = list()
	var/edge = FALSE
	for (var/obj/structure/cable/C in T)
		pending += C
		seen[C] = TRUE
	var/subsea = 0
	var/shorted = 0
	var/list/breaks = list()
	var/truncated = FALSE
	var/i = 1
	while (i <= pending.len)
		var/obj/structure/cable/C = pending[i++]
		if (istype(C, /obj/structure/cable/subsea))
			subsea++
			var/obj/structure/cable/subsea/S = C
			if (S.severed)
				breaks += S
			else if (edge_reach > 0 && !edge && (S.x <= edge_reach || S.y <= edge_reach || S.x > world.maxx - edge_reach || S.y > world.maxy - edge_reach))
				edge = TRUE
		else if (cable_shorted(C))
			shorted++
		for (var/obj/structure/cable/N in C.connections | (C.riser_links || list()))
			if (seen[N] || QDELETED(N) || !isturf(N.loc))
				continue
			if (pending.len >= SUBSEA_SURVEY_LIMIT)
				truncated = TRUE
				break
			seen[N] = TRUE
			pending += N
	return list("tiles" = pending.len, "subsea" = subsea, "breaks" = breaks, "shorted" = shorted, "truncated" = truncated, "edge" = edge)

/// Returns the status board text for this landing station: grid supply, demand and cable breaks.
/obj/structure/cable_landing/proc/board_text()
	var/obj/structure/cable/C = locate() in loc
	if (!C)
		return "No cable runs into the station. Use a coil of cable or subsea cable on it."
	C.rebuild_supply()
	var/list/S = survey()
	var/list/lines = list("Grid at the station: supply [power_text(C.powerflow)], demand [power_text(C.currentflow)].")
	lines += "Cable on this run: [S["tiles"]] tiles[S["truncated"] ? " or more" : ""], [S["subsea"]] of them subsea cable."
	var/list/breaks = S["breaks"]
	if (!breaks.len)
		lines += "No breaks on the run."
	else
		lines += "[breaks.len] break\s on the run:"
		var/shown = 0
		for (var/obj/structure/cable/subsea/B in breaks)
			if (++shown > 3)
				lines += "...and [breaks.len - 3] more."
				break
			var/where = B.z == z ? "[get_dist(src, B)] tiles [dir2text(get_dir(src, B))]" : "on the seabed, [get_dist(src, locate(B.x, B.y, z))] tiles [dir2text(get_dir(src, locate(B.x, B.y, z)))]"
			lines += "- [where][B.last_cause ? ", cut by \a [B.last_cause]" : ""]."
	if (S["shorted"])
		lines += "[S["shorted"]] tile\s of bare cable lie on the open seabed and short out. Use subsea cable there."
	return jointext(lines, "\n")

/obj/structure/cable_landing/attack_hand(mob/user)
	if (!ishuman(user) || !within_reach(user, src))
		return ..()
	to_chat(user, board_text())

/obj/structure/cable_landing/examine(mob/user)
	. = ..()
	if (within_reach(user, src))
		to_chat(user, "Use it to read its board.")

#undef SUBSEA_CABLE_COLOR
#undef SUBSEA_CABLE_CUT_COLOR
#undef SUBSEA_CABLE_SPLICE_TIME
#undef SUBSEA_CABLE_TAKE_UP_TIME
#undef HULL_GLAND_FIT_TIME
#undef SUBSEA_SURVEY_LIMIT
