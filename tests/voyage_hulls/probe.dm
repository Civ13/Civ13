// Native check of the hulls round the Voyage ships (voyage_hull.dm), with no client.
/world
	hub = ""
	hub_password = ""
	maxx = 75
	maxy = 75
	maxz = 2
	turf = /turf/floor/beach/water/deep/saltwater
	area = /area/caribbean/sea/sea
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/voyage/hull_probe/New()
	return

/// The ships' maps, copied out beside the test world, where load_map() looks for them.
/proc/hull_ship_maps()
	return list(
		"north/ship1_pirates.dmm" = 'maps/zones/voyage/north/ship1_pirates.dmm',
		"north/ship1_spanish.dmm" = 'maps/zones/voyage/north/ship1_spanish.dmm',
		"north/ship2_pirates.dmm" = 'maps/zones/voyage/north/ship2_pirates.dmm',
		"north/ship2_slavers.dmm" = 'maps/zones/voyage/north/ship2_slavers.dmm',
		"north/ship2_spanish.dmm" = 'maps/zones/voyage/north/ship2_spanish.dmm',
		"north/ship3_spanish.dmm" = 'maps/zones/voyage/north/ship3_spanish.dmm',
		"north/ship5_spanish.dmm" = 'maps/zones/voyage/north/ship5_spanish.dmm',
		"north/ship6_spanish.dmm" = 'maps/zones/voyage/north/ship6_spanish.dmm',
		"south/ship1_pirates.dmm" = 'maps/zones/voyage/south/ship1_pirates.dmm',
		"south/ship1_spanish.dmm" = 'maps/zones/voyage/south/ship1_spanish.dmm',
		"south/ship2_pirates.dmm" = 'maps/zones/voyage/south/ship2_pirates.dmm',
		"south/ship2_slavers.dmm" = 'maps/zones/voyage/south/ship2_slavers.dmm',
		"south/ship2_spanish.dmm" = 'maps/zones/voyage/south/ship2_spanish.dmm',
		"south/ship3_spanish.dmm" = 'maps/zones/voyage/south/ship3_spanish.dmm',
		"south/ship5_spanish.dmm" = 'maps/zones/voyage/south/ship5_spanish.dmm',
		"south/ship6_spanish.dmm" = 'maps/zones/voyage/south/ship6_spanish.dmm',
		"north/island1.dmm" = 'maps/zones/voyage/north/island1.dmm')

var/hull_failures = 0
var/hull_checks = 0
var/hull_runtime_errors = 0
/proc/hull_check(result, description)
	hull_checks++
	if (!result)
		hull_failures++
	world.log << "[result ? "PASS" : "FAIL"]: [description]"
/world/Error(exception/e)
	hull_runtime_errors++
	if (hull_runtime_errors < 20)
		world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new
		movementMachine = new
		hull_probe_run()
	catch(var/exception/e)
		hull_check(FALSE, "exception [e] [e.file]:[e.line]")
	world.log << "[hull_checks] checks, [hull_failures] failed"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = hull_checks, "failures" = hull_failures, "runtime_error" = hull_runtime_errors, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/// Counts the open tiles beside a ship's decks in these rows with no hull on them, and the decks with a hull on them.
/proc/hull_gaps(south, north)
	var/bare = 0
	var/buried = 0
	for (var/z = 1 to 2)
		for (var/turf/T in block(locate(1, south, z), locate(75, north, z)))
			var/deck = voyage_ship_deck(T)
			var/hull = locate(/obj/effect/ship_hull) in T
			if (deck)
				var/obj/effect/ship_hull/H = hull
				buried += H && !findtext(H.icon_state, "_spar_")
				continue
			if (hull)
				continue
			// The open sea to the south shows the side; the other three sides show her rail.
			var/turf/up = get_step(T, NORTH)
			if (up && voyage_ship_deck(up) && T.y < 74 && isnull(hull_inside(T, south, north)))
				bare++
	return list(bare, buried)

/// Returns TRUE when T is a hatch or ladder well: decks lie on every side of it.
/proc/hull_inside(turf/T, south, north)
	for (var/dir in list(NORTH, SOUTH, EAST, WEST))
		var/turf/at = T
		var/found = FALSE
		while ((at = get_step(at, dir)) && at.y >= south && at.y <= north)
			if (voyage_ship_deck(at))
				found = TRUE
				break
		if (!found)
			return null
	return TRUE

/proc/hull_count(south = 1, north = 75)
	. = 0
	for (var/z = 1 to 2)
		for (var/turf/T in block(locate(1, south, z), locate(75, north, z)))
			for (var/obj/effect/ship_hull/H in T)
				.++

/proc/hull_probe_run()
	var/obj/map_metadata/voyage/hull_probe/M = new
	map = M
	var/dmm_suite/suite = new
	suite.read_map(file2text('maps/special/voyage.dmm'), 1, 1, 1)
	M.dress_own_ship()
	var/own = hull_count()
	hull_check(own > 200, "the players' ship has a hull ([own] pieces)")
	var/list/G = hull_gaps(26, 50)
	hull_check(!G[1], "her side shows under every south edge ([G[1]] bare)")
	hull_check(!G[2], "no hull lies on her decks ([G[2]] do)")
	var/spars = 0
	var/bare_spars = 0
	for (var/obj/covers/wood_wall/bowsprit/B in world)
		spars++
		bare_spars += !findtext(B.icon_state, "_spar_")
		if (B.opacity || !B.density)
			bare_spars++
	hull_check(spars == 7 && !bare_spars, "her bowsprit is drawn along its walls ([bare_spars] of [spars] empty)")

	var/waves = 0
	var/still = 0
	for (var/obj/effect/sailing_effect/S in world)
		waves++
		S.icon_state = "sailing_effect"
		S.update_icon()
		still += !(S.icon_state in icon_states(S.icon)) || !findtext(S.icon_state, "_foam_")
	hull_check(waves > 50 && !still, "the bow wave and wake run while she sails ([still] of [waves] do not)")
	var/running = 0
	for (var/obj/effect/sailing_effect/S in world)
		S.icon_state = "sailing_effect_stopped"
		S.update_icon()
		running += S.icon_state != ""
	hull_check(!running, "they stop with her")

	// In a turned view (free_view/) her hull and masts lie as they do on the map.
	var/datum/free_view/civ13/V = new(null)
	var/obj/effect/ship_hull/piece = locate() in world
	var/obj/effect/mast/sails = locate() in world
	for (var/quarter in list(0, 90, 180, 270))
		V.quarter = quarter
		var/image/I = V.lying_picture(piece)[1]
		hull_check(!I.pixel_w && !I.pixel_z && !turned_ground_blank(icon(I.icon)), "a piece of her hull stays on its tile with [quarter] at the top")
		I = V.lying_picture(sails)[1]
		var/list/off = list()
		var/list/want = list()
		for (var/entry in I.overlays)
			var/mutable_appearance/P = new(entry)
			off += "[I.pixel_w + P.pixel_w + 16],[I.pixel_z + P.pixel_z + 208]"
		// The middle of the yard is 16 pixels left of the middle of her mast's lower left tile and 16 up, that of the sail 48 right.
		for (var/x in list(-16, 48))
			var/list/at = free_view_screen_offset(x, 16, quarter)
			want += "[at[1]],[at[2]]"
		hull_check(jointext(off, " ") == jointext(want, " "), "her yard and sail stay on the mast with [quarter] at the top ([jointext(off, " ")])")
	qdel(V)
	var/datum/side_view/view = new(null, null)
	var/obj/covers/wood_wall/bowsprit/spar = locate() in world
	hull_check(spar && !length(view.tile_parts(spar.loc, 0)[1]), "the views that show height raise no wall for her bowsprit")
	new /obj/covers/wood_wall(locate(3, 70, 1))
	hull_check(length(view.tile_parts(locate(3, 70, 1), 0)[1]) == 1, "but they do for a wooden wall")
	for (var/obj/covers/wood_wall/W in locate(3, 70, 1))
		qdel(W)

	// A wall of the lower deck shot away under the hull's side.
	var/turf/low = locate(20, 30, 1)
	var/turf/high = locate(20, 30, 2)
	hull_check(locate(/obj/effect/ship_hull) in high, "her side covers the lower deck's wall")
	for (var/obj/structure/barricade/ship/W in low)
		qdel(W)
	hull_check(!(locate(/obj/effect/ship_hull) in high), "a wall shot away leaves a hole in her side")
	own = hull_count()

	var/list/ships = hull_ship_maps()
	for (var/name in ships)
		fcopy(ships[name], "maps/zones/voyage/[name]")
	for (var/name in ships - "north/island1.dmm")
		var/list/N = splittext(name, "/")
		var/side = N[1]
		var/from = side == "north" ? 51 : 1
		M.load_map(copytext(N[2], 1, -4), side)
		G = hull_gaps(from, from + 24)
		var/met = length(M.met_ship_hull)
		hull_check(met > 60 && !G[1] && !G[2], "[name] has her hull ([met] pieces, [G[1]] bare, [G[2]] on her decks)")
		M.undress_met_ship()
		hull_check(hull_count() == own, "[name] takes her hull with her")
		for (var/z = 1 to 2)
			for (var/turf/T in block(locate(1, from, z), locate(75, from + 24, z)))
				for (var/atom/movable/A in T)
					qdel(A)
				T.ChangeTurf(/turf/floor/beach/water/deep/saltwater)
	M.load_map("island1", "north")
	hull_check(hull_count() == own && !length(M.met_ship_hull), "an island has no hull")
