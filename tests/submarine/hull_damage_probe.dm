// Breaches on any deck of a built hull, shoring, welding from inside and
// outside, over-depth breaches and lock-out doors (crew submarine plan,
// wave 3: code/modules/naval/hull_storey_breaches.dm, hull_lockout.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 24
	maxy = 10
	maxz = 4
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/mob/living/human/damage_probe/New()
	return

/obj/map_metadata/damage_probe_fixture
	building_levels = TRUE
/obj/map_metadata/damage_probe_fixture/New()
	return

var/damage_failures = 0
var/damage_runtime_error = FALSE
/proc/damage_probe_check(condition, label)
	if (!condition)
		damage_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	damage_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/damage_probe_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	map = new /obj/map_metadata/damage_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-hull-damage"
	var/area/caribbean/nomads/semiarid/base = new
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.z <= 2 ? /turf/wall/rockwall : (T.z == 3 ? /turf/floor/beach/water/deep/saltwater : /turf/sky/building), FALSE, FALSE)
	initialize_persistence_zones()
	map_storage.record_compiled_dimensions()
	hull_ledger_timer_off = TRUE
	damage_probe_check(sea_storey_diving_on() && sea_storey_seabed_cell(locate(4, 4, 3)) && building_open_turf(locate(4, 4, 4)), "deep water storeys lie under the hull")



// A 5x5 steel hull: every tile plated and under a concrete slab, the rim
// watertight bulkheads round a 3x3 compartment.
/proc/damage_probe_hull()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			var/obj/covers/steelplating/F = new(T)
			F.updateturf()
	for (var/x = 3 to 7)
		for (var/y = 3 to 7)
			var/turf/T = locate(x, y, 3)
			// Nearby pillars also support slabs; one pillar per tile would
			// exceed the crossing cargo limit before testing the circuit.
			if (building_design_error(T))
				var/obj/structure/roof_support/S = new(T)
				S.density = FALSE
			building_construct_roof(T, /obj/roof/concrete, null)
			if (x == 7 && y == 5)
				new /obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight(T)
			else if (x == 3 || x == 7 || y == 3 || y == 7)
				new /obj/structure/hull_bulkhead(T)
	var/obj/structure/hull_tiller/H = new(locate(5, 5, 3))
	damage_probe_check(isnull(H.commission("Damage test", NORTH)) && H.craft && H.craft.ledger, "a sealed steel hull commissions")
	return H



var/damage_probe_power = TRUE
/obj/structure/hull_gun/damage_probe/draw_cable_power()
	return damage_probe_power

/mob/living/human/damage_probe/can_walk_seabed()
	return TRUE
// The fixture's human has no species to work out a step from.
/mob/living/human/damage_probe/movement_delay()
	return 1

/proc/damage_probe()
	damage_probe_world()
	var/obj/structure/hull_tiller/H = damage_probe_hull()
	var/datum/craft/C = H.craft
	var/datum/hull_ledger/L = C.ledger
	new /obj/structure/hull_dive_station(locate(4, 4, 3))
	new /obj/structure/hull_ballast(locate(6, 6, 3))
	L.survey()
	damage_probe_check(L.holes == 0 && L.hold_breaches() == 0, "a sound hull has no holes")

	// ---- Breaches on her deck ----
	var/obj/structure/hull_breach/B = L.open_storey_breach(locate(12, 5, 3), 0, "A test")
	damage_probe_check(B && get_turf(B) == locate(7, 5, 3) && !B.storey_fitting && L.holes == 1 && L.hold_breaches() == 1, "a strike from outside tears a breach in her nearest edge tile, counted as a hole ([B ? "[B.x],[B.y]" : "none"] holes [L.holes])")
	damage_probe_check(L.open_storey_breach(locate(12, 5, 3), 0) == B && L.holes == 1, "a second strike there does not open it wider")
	var/obj/structure/hull_breach/U = L.open_storey_breach(locate(12, 5, 3), 2)
	damage_probe_check(U && U.storey_fitting < 2, "a strike on a deck she does not have there lands on the highest deck she has ([U ? U.storey_fitting : "none"])")
	if (U && U != B)
		hull_storey_breach_shut(U)
	L.survey()
	damage_probe_check(L.holes == 1, "a survey counts the breach")
	var/before = L.water
	L.flood_holes(25)
	damage_probe_check(L.water > before, "the breach floods her")
	L.water = 0
	damage_probe_check(hull_storey_breach_shore_now(B) && B.shored && L.holes == 0 && L.hold_breaches() == 0, "shored, it no longer counts as a hole")
	L.step_storey_breaches(60)
	damage_probe_check(L.water > 0 && L.water < 25, "a shored breach lets in a trickle ([L.water])")
	L.water = 0
	L.open_storey_breach(locate(12, 5, 3), 0)
	damage_probe_check(!B.shored && L.holes == 1, "the next strike knocks the shores out")
	damage_probe_check(hull_storey_breach_shut(B) && QDELETED(B) && L.holes == 0, "welded shut, the hole is gone")

	// A mine under her strikes her lowest deck.
	C.body.mine_damage(locate(5, 2, 3))
	var/obj/structure/hull_breach/M = locate() in locate(5, 3, 3)
	damage_probe_check(M && L.holes == 1, "a mine tears a breach in her bottom")
	hull_storey_breach_shut(M)
	var/obj/structure/naval_mine/torpedo/T = new(locate(20, 2, 3))
	T.run_storey = -2
	damage_probe_check(T.strike_storey() == -2, "a torpedo strikes at the storey it runs at")
	T.run_storey = 0
	damage_probe_check(isnull(T.strike_storey()), "one on the surface strikes her lowest deck")
	qdel(T)

	// Welding needs a man beside it on its deck, steel and a lit tool.
	var/mob/living/human/damage_probe/hand = new(locate(6, 5, 3))
	hand.m_intent = "stealth"
	var/obj/structure/hull_breach/W = L.open_storey_breach(locate(12, 5, 3), 0)
	var/obj/item/stack/material/steel/S = new(locate(6, 5, 3))
	S.amount = 5
	damage_probe_check(findtext(hull_storey_breach_refusal(hand, S, W), "welding tool"), "welding needs a welding tool ([hull_storey_breach_refusal(hand, S, W)])")
	hand.loc = locate(4, 5, 3)
	damage_probe_check(findtext(hull_storey_breach_refusal(hand, S, W), "beside"), "and standing beside it")
	hand.loc = locate(6, 5, 3)
	hull_storey_breach_shut(W)

	// ---- Dived ----
	damage_probe_check(isnull(L.dive()) && L.dived && L.dive_storey == -1, "she dives ([L.dive_refusal()])")
	var/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight/D = locate() in locate(7, 5, 3)
	damage_probe_check(D && D.density && isnull(L.lockout_door_at(locate(7, 5, 3), 0)), "a shut watertight door is no way out")
	D.density = FALSE
	damage_probe_check(L.lockout_door_at(locate(7, 5, 3), 0) == D, "opened, her edge door is a lock-out door")
	L.water = 0
	L.step_lockouts(10)
	damage_probe_check(L.water > 0, "the open lock-out door lets the sea in ([L.water])")
	L.water = 0
	hand.forceMove(locate(7, 5, 3))
	aloft_mark(hand, C)
	// Under way dived: her motors' pace, and her crew's sight of the ground under her.
	damage_probe_check(C.sea_dived() && C.course_sea_speed() == 1, "dived, the sea's set and swell leave her pace alone ([C.course_sea_speed()])")
	var/list/floor = sea_dived_floor_hidden(hand, locate(7, 5, 3), 7)
	damage_probe_check(floor[locate(7, 5, 3)] && floor[locate(3, 3, 3)] && !floor[locate(8, 5, 3)] && floor.len <= length(C.body.cells()), "her crew do not see the ground under her own tiles, and still see past her side ([floor.len] tiles)")
	// Walking her decks dived, a wall stops them as it does on the surface.
	hand.forceMove(locate(5, 5, 3))
	aloft_mark(hand, C)
	var/obj/structure/hull_bulkhead/wall = new(locate(6, 5, 3))
	aloft_mark(wall, C)
	damage_probe_check(wall.density && !hand.sea_dived_step(EAST) && hand.loc == locate(5, 5, 3), "dived, her crew cannot walk into a wall")
	// Drawn off her tiles, a wall one tile over lies across this one too: it is not in the way.
	wall.forceMove(locate(6, 6, 3))
	wall.step_y = -14
	damage_probe_check((wall in locate(6, 5, 3)) && hand.sea_dived_step(EAST) && hand.loc == locate(6, 5, 3), "a wall that only overhangs from the next tile does not stop them")
	hand.forceMove(locate(5, 5, 3))
	aloft_mark(hand, C)
	qdel(wall)
	damage_probe_check(hand.sea_dived_step(EAST) && hand.loc == locate(6, 5, 3), "and walk on once it is gone")
	hand.forceMove(locate(7, 5, 3))
	aloft_mark(hand, C)
	// A gliding wall is listed on the next tile over as well: it hides things from its own tile only.
	var/list/deck = list()
	deck[hand] = list(0, 0)
	damage_probe_check(los_deck_overhang(deck, hand, locate(7, 6, 3)) && !los_deck_overhang(deck, hand, locate(7, 5, 3)) && !los_deck_overhang(null, hand, locate(7, 6, 3)), "what a gliding hull carries blocks sight from its own tile only")
	damage_probe_check(hand.sea_lockout_cross(locate(7, 5, 3), locate(8, 5, 3)) && hand.loc == locate(8, 5, 3) && istype(hand.loft_floor, /obj/structure/loft/sea_water) && hand.loft_floor.storey == -1 && !hand.aloft_in, "a sealed diver goes out through it into the water at her depth")
	damage_probe_check(hand.sea_lockout_cross(locate(8, 5, 3), locate(7, 5, 3)) && hand.loc == locate(7, 5, 3) && !hand.loft_floor && hand.aloft_in == C, "and swims back in")
	// A diver outside welds a breach from the water.
	var/obj/structure/hull_breach/O = L.open_storey_breach(locate(12, 5, 3), 0)
	hand.sea_lockout_cross(locate(7, 5, 3), locate(8, 5, 3))
	hand.loc = locate(8, 6, 3)
	damage_probe_check(get_turf(O) == locate(7, 5, 3) && isnull(hull_storey_breach_reach(hand, O)), "a diver in the water at her depth can reach a breach in her side ([hull_storey_breach_reach(hand, O)])")
	hand.loft_floor = sea_storey_piece(locate(8, 6, 3), -3)
	damage_probe_check(findtext(hull_storey_breach_reach(hand, O), "depth"), "but not from another depth")
	hull_storey_breach_shut(O)
	D.density = TRUE
	// Water left lying inside her is no way in past a shut door.
	var/turf/inside_door = locate(7, 5, 3)
	var/obj/structure/loft/sea_water/stale = new(inside_door)
	stale.storey = -1
	hand.loc = locate(8, 5, 3)
	hand.loft_floor = sea_storey_piece(locate(8, 5, 3), -1)
	damage_probe_check(isnull(sea_storey_piece(inside_door, -1)) && !hand.loft_step(WEST, 1) && hand.loc == locate(8, 5, 3), "water left lying inside her is no way in past a shut door")
	D.density = FALSE
	damage_probe_check(hand.loft_step(WEST, 1) && hand.loc == inside_door && hand.aloft_in == C, "through the open lock-out door it boards her")
	D.density = TRUE
	qdel(stale)
	L.water = 0

	// A breach above her main deck floods that room while she is dived.
	var/obj/structure/hull_breach/up = L.open_storey_breach(locate(12, 5, 3), 1)
	if (up && up.storey_fitting == 1)
		damage_probe_check(L.holes == 0, "a breach above her main deck is not a hole in her bottom")
		var/turf/up_at = get_turf(up)
		var/roofed = sea_hull_deck_loft(up_at, 2)
		damage_probe_check(sea_dived_holds_storey(up_at, L.dive_storey + 1) == roofed, roofed ? "dived, a roofed room on her upper deck fills its water storey" : "dived, open deck on top of her does not fill the water storey above her")
		L.step_storey_breaches(4)
		damage_probe_check(L.storey_water_at(get_turf(up), 1) > 0, "dived, it floods its room on that deck ([L.storey_water_at(get_turf(up), 1)])")
		hull_storey_breach_shut(up)
		L.storey_water = null
		// Roofed over, her upper deck holds its water storey even over water left there: no way in but a lock-out door.
		var/obj/structure/loft/roof_over = roofed ? null : new /obj/structure/loft/upper_deck(up_at)
		if (roof_over)
			roof_over.storey = 2
		var/held_storey = L.dive_storey
		L.dive_storey = -2
		var/obj/structure/loft/sea_water/left = new(up_at)
		left.storey = -1
		var/turf/beside_up = get_step(up_at, EAST)
		hand.loc = beside_up
		hand.aloft_in = null
		hand.loft_floor = sea_storey_piece(beside_up, -1)
		damage_probe_check(sea_dived_holds_storey(up_at, -1) && isnull(sea_storey_piece(up_at, -1)), "roofed over, her upper deck fills its water storey, over water left there too")
		damage_probe_check(hand.loft_floor && !hand.loft_step(WEST, 1) && hand.loc == beside_up, "with no lock-out door there a diver cannot swim into it")
		qdel(left)
		if (roof_over)
			qdel(roof_over)
		L.dive_storey = held_storey
	else
		damage_probe_check(FALSE, "the test hull has an upper deck at her edge")

	// ---- Hull guns (mode only) ----
	damage_probe_check(!map_part_family_on("hull_guns"), "hull guns are off unless the map turns them on")
	var/obj/structure/hull_gun/damage_probe/G = new(locate(7, 6, 3))
	G.dir = EAST
	aloft_mark(G, C)
	damage_probe_check(findtext(G.gun_refusal(), "not loaded"), "an empty gun will not fire ([G.gun_refusal()])")
	G.attackby(new /obj/item/hull_gun_slug(locate(7, 6, 3)), hand)
	G.attackby(new /obj/item/hull_gun_slug(locate(7, 6, 3)), hand)
	damage_probe_check(G.ammo == 2 && isnull(G.gun_refusal()), "loaded and powered while dived, it is ready ([G.gun_refusal()])")
	var/turf/far = locate(11, 6, 3)
	var/obj/structure/loft/sea_water/SW = sea_storey_piece(far, -1)
	var/mob/living/simple_animal/sea/predator/hunter_shark/shark = new(far)
	shark.npc_loft_land_on(SW)
	var/list/line = G.line_target()
	damage_probe_check(line && line[1] == shark, "the shark in its line at her depth is its target")
	var/hp = shark.health
	damage_probe_check(isnull(G.fire(hand)) && G.ammo == 1 && shark.health < hp, "a slug wounds the shark ([shark.health] of [hp])")
	damage_probe_check(!G.pixel_x && !G.pixel_y, "the barrel's kick ends where it began ([G.pixel_x],[G.pixel_y])")
	var/list/crossed = G.shot_line(far)
	damage_probe_check(length(crossed) && crossed[length(crossed)] == far && !C.body.contains(crossed[1]), "the slug crosses the water from her side to the shark ([length(crossed)] tiles)")
	sleep(length(crossed) + 2)
	var/bubbled = 0
	var/struck = FALSE
	for (var/turf/crossing in crossed)
		for (var/obj/effect/hull_gun_water/seen in crossing)
			if (findtext(seen.icon_state, "trail") && storey_of(seen) == G.fire_storey() && seen.invisibility == storey_hide_level(G.fire_storey()))
				bubbled++
			if (seen.icon_state == "strike" && crossing == far)
				struck = TRUE
	damage_probe_check(bubbled == length(crossed) - 1, "it leaves bubbles on each of them past her bow, at her depth ([bubbled])")
	damage_probe_check(struck, "and the strike shows on the shark")
	G.next_shot = world.time + 10
	damage_probe_check(findtext(G.fire(hand), "reloading"), "it must reload between shots")
	G.next_shot = 0
	G.auto_fire = TRUE
	G.friend_codes = list(5)
	damage_probe_check(G.auto_step() && G.ammo == 0, "set to fire on its own, it fires at an animal whatever the friend codes")
	var/obj/structure/hull_sonar_station/sonar = new(locate(5, 6, 3))
	aloft_mark(sonar, C)
	sonar.iff_code = 5
	damage_probe_check((5 in hull_iff_codes(C)) && G.friendly(C) && !G.friendly(shark), "a submarine answers with her transponder's code; an animal never does")
	qdel(shark)
	qdel(sonar)
	qdel(G)
	var/datum/ship_draught/gd = new
	gd.set_floor(0, 0, "s")
	gd.set_piece(0, 0, "HG", EAST)
	var/mob/living/human/damage_probe/drafter = new(locate(20, 2, 3))
	damage_probe_check(findtext(draught_research_refusal(gd, drafter), "not built in this world"), "the slipway refuses a hull gun where the map has them off ([draught_research_refusal(gd, drafter)])")
	map.part_families = list("hull_guns")
	damage_probe_check(!findtext("[draught_research_refusal(gd, drafter)]", "not built in this world"), "and builds it where the map turns them on")
	map.part_families = null
	qdel(drafter)

	// Deeper than her rating, she springs breaches.
	L.dive_rating = 0
	L.next_crush = 0
	L.step_crush(1)
	var/list/sprung = L.storey_breaches()
	damage_probe_check(L.holes == 1 && length(sprung) == 1 && sprung[1]:aloft_in == C, "deeper than she is built for, the sea springs a breach, aboard her")
	L.step_crush(1)
	damage_probe_check(length(L.storey_breaches()) == 1, "and not again at once")
	L.dive_rating = SEA_ZONE_OPEN

	// Authored sea depths and rock ceilings (storey_sea_authored.dm).
	var/turf/deep_box = locate(20, 8, 3)
	sea_author_box(18, 7, 22, 9, 3, -6, -2, FALSE)
	damage_probe_check(sea_seabed_storey(deep_box) == -6, "a sea depth marker sets the bottom ([sea_seabed_storey(deep_box)])")
	damage_probe_check(!sea_column_salt(deep_box), "and can make the water fresh")
	damage_probe_check(!sea_storey_is_water(deep_box, -1) && !sea_storey_is_water(deep_box, -2) && sea_storey_is_water(deep_box, -3) && sea_storey_is_water(deep_box, -6) && !sea_storey_is_water(deep_box, -7), "the storeys down to its rock ceiling stay rock, the water lies under it down to the bottom")
	damage_probe_check(sea_storey_is_water(locate(17, 8, 3), -1), "outside the box the sea is open to the surface")
	var/turf/land = locate(23, 2, 3)
	land.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	sea_author_box(23, 2, 23, 2, 3, -4, -1)
	damage_probe_check(sea_seabed_storey(land) == -4 && !sea_storey_is_water(land, -1) && sea_storey_is_water(land, -2), "a box under land makes a cave of water under the rock ([sea_seabed_storey(land)])")
	damage_probe_check(!findtext("[L.sea_storey_room(-2)]", "Rock"), "with no rock overhead, rock does not stop her")
	sea_author_box(1, 1, world.maxx, world.maxy, 3, 0, -3)
	damage_probe_check(findtext("[L.sea_storey_room(-2)]", "Rock hangs"), "rock overhead stops her diving where her decks would not clear it ([L.sea_storey_room(-2)])")
	var/saved_storey = L.dive_storey
	L.dive_storey = -1
	damage_probe_check(findtext("[L.sea_dived_tile_refusal(locate(17, 5, 3))]", "rock overhead"), "under way, she cannot run under rock lower than her decks ([L.sea_dived_tile_refusal(locate(17, 5, 3))])")
	var/saved_dived = L.dived
	var/top = L.sea_highest_deck()
	L.dived = TRUE
	L.dive_storey = -3 - top
	damage_probe_check(findtext("[L.sea_rise()]", "Rock lies over her") && L.dive_storey == -3 - top, "under rock, she cannot rise into it ([L.sea_ceiling_refusal(-2 - top)])")
	damage_probe_check(isnull(L.sea_ceiling_refusal(-4 - top)), "a storey deeper her decks clear the rock")
	L.dived = saved_dived
	L.dive_storey = saved_storey
	sea_authored_columns = null
	for (var/turf/T2 in block(locate(1, 1, 3), locate(world.maxx, world.maxy, 3)))
		T2.sea_seabed_cache = 0
		T2.sea_ceiling_cache = 0

/world/New()
	OpenPort("none")
	try
		damage_probe_check(!world.port, "fixture has no listening port")
		damage_probe()
	catch (var/exception/e)
		damage_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = damage_failures, "runtime_error" = damage_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
