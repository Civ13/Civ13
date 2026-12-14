// Multi-deck spacecraft (multi-deck vehicles plan, Phase 6;
// code/modules/space/spacecraft.dm, orbit_decks.dm): a node shaft grows a
// deck a storey over or under a ship, modules on it stand over her own, her
// decks move in one step on her thrusters and go with her into the lanes and
// to wherever she arrives.
/world
	hub = ""
	hub_password = ""
	maxx = 192
	maxy = 192
	maxz = 1
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/nomads/orbit/probe
	lot_size = 64
/obj/map_metadata/nomads/orbit/probe/New()
	return
/mob/living/human/naval_probe/New()
	return
/mob/living/human/naval_probe/movement_delay()
	return 1
var/naval_failures = 0
var/naval_runtime_error = FALSE
/proc/naval_check(condition, label)
	if (!condition)
		naval_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	naval_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// Turfs of path in lot.
/proc/probe_count(lot, path)
	. = 0
	for (var/turf/T in block(orbit_lot_turf(lot, 1, 1), orbit_lot_turf(lot, orbit_lot_size(), orbit_lot_size())))
		if (istype(T, path))
			.++

// Deck floor pieces in lot.
/proc/probe_deck_floors(lot)
	. = 0
	for (var/turf/T in block(orbit_lot_turf(lot, 1, 1), orbit_lot_turf(lot, orbit_lot_size(), orbit_lot_size())))
		for (var/obj/structure/loft/habitat/orbit/F in T)
			.++

// Steps the chart until the ship has left the lanes or her token lies still.
/proc/probe_passage(obj/structure/chart_helm/orbit/H)
	var/datum/chart/C = orbit_chart()
	for (var/i = 1, i <= 3000, i++)
		if (!C.run_step())
			return i
	return 0

/proc/probe_hull(lot)
	return probe_count(lot, /turf/wall/habitat_shell) + probe_count(lot, /turf/floor/habitat)

/proc/naval_checks()
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/beta = orbit_claim_lot("station:civ:gaia:Beta")
	naval_check(alpha == 1 && beta == 2, "two stations hold lots 1 and 2")
	var/datum/chart/orbit/C = orbit_chart()
	var/datum/chart_token/station/SB = orbit_chart_station("station:civ:gaia:Beta")
	var/datum/plane_pool/orbit/pool = orbit_pool()

	// ---- A ship with a node grows a deck a storey over her ----
	var/obj/structure/habitat_core/node/N = habitat_unfold(orbit_lot_turf(alpha, 20, 20), "node", /obj/structure/habitat_core/node)
	var/obj/structure/habitat_core/Q = habitat_unfold(orbit_lot_turf(alpha, 24, 20), "quarters")
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(alpha, 19, 19))
	helm.helm_token()
	var/datum/craft_body/turfs/spacecraft/B = helm.ship ? helm.ship.body : null
	naval_check(B && !length(B.fault) && B.deck_count() == 1 && B.tile_count() == 45, "a node in her hull is no longer a fault ([B ? B.fault : "no ship"])")
	var/obj/structure/deck_hatch/H = N.deck_hatch()
	naval_check(H && findtext(orbit_deck_refusal(H, "up", null), "Open the deck hatch"), "her node has a shut deck hatch")
	H.open = TRUE
	naval_check(spacecraft_carrying(get_turf(H)) == helm && isnull(orbit_deck_refusal(H, "up", null)), "an open hatch aboard her may grow a deck")
	var/obj/structure/habitat_core/node/upper = orbit_add_deck(H, "up")
	naval_check(upper && upper.storey_fitting == 1 && get_turf(upper) == get_turf(N) && orbit_lot_of(upper) == alpha, "the new deck is a storey over her node, where the node is")
	naval_check(length(orbit_station_lots("civ:gaia:Alpha")) == 1, "the station's lots are unchanged")
	var/obj/structure/deck_hatch/UH = upper.deck_hatch()
	UH.open = TRUE
	naval_check(findtext(orbit_deck_refusal_at(orbit_lot_turf(alpha, 16, 20), 1, "storage", null), "right over"), "a module on her upper deck may not hang over open space")
	var/obj/structure/habitat_core/S = orbit_deck_unfold(get_turf(Q), 1, "storage")
	var/obj/structure/closet/crate/crate = new(orbit_lot_turf(alpha, 25, 20))
	crate.storey_fitting_put(1)
	var/mob/living/human/naval_probe/crew = new(get_turf(upper))
	naval_check(S && crew.orbit_deck_move(1, orbit_lot_turf(alpha, 21, 21)) && storey_of(crew) == 1, "a storage module stands over her quarters, and her crew climbs up")
	helm.helm_token()
	B = helm.ship.body
	naval_check(!length(B.fault) && B.deck_count() == 2 && B.cores.len == 4 && B.tile_count() == 45 && B.core_decks[upper] == 1 && B.core_decks[S] == 1, "the deck and the module on it join her: 2 decks, 4 modules, her hull still the 45 tiles of her main deck ([B.fault])")
	naval_check(craft_at(orbit_lot_turf(alpha, 24, 20)) == helm.ship && !craft_at(orbit_lot_turf(alpha, 16, 20)), "she is found from her hull and not from the space beside it")
	naval_check(findtext(helm.read_text(), "Decks: 2"), "the console counts her decks")
	orbit_chart()
	naval_check(C.stations.len == 2, "her decks chart nothing")
	naval_check(UH.partner("down") == H && length(upper.deck_neighbours()), "her decks share air through the open shaft")

	// ---- Thrusters move both decks ----
	helm.propellant = 60
	naval_check(isnull(helm.thrust(EAST, 2)), "a burn of two tiles is ordered")
	var/moved = 0
	while (helm.thrust_left > 0 && moved < 10)
		if (!helm.thrust_one())
			break
		moved++
	naval_check(moved == 2 && N.x == 22 && Q.x == 26 && upper.x == 22 && upper.storey_fitting == 1 && S.x == 26 && crate.x == 27 && crate.storey_fitting == 1 && crew.x == 23 && storey_of(crew) == 1, "both decks move two tiles east with what stands on them")
	naval_check(probe_hull(alpha) == 45 && !(locate(/obj/structure/loft/habitat/orbit) in orbit_lot_turf(alpha, 18, 20)) && (locate(/obj/structure/loft/habitat/orbit) in orbit_lot_turf(alpha, 27, 20)), "space closes behind her and her upper deck's floor is over her hull")
	naval_check(UH.partner("down") == H, "her shaft still lines up")
	var/obj/structure/probe_rock/rock = new(orbit_lot_turf(alpha, 29, 21))
	helm.thrust(EAST, 3)
	naval_check(!helm.thrust_one() && N.x == 22 && findtext(B.last_refusal, "probe rock"), "a rock beside her stops her ([B.last_refusal])")
	qdel(rock)

	// ---- The lanes ----
	var/datum/chart_token/T = helm.helm_token()
	naval_check(T.lay_course(SB.x, SB.y, "Beta station") && helm.in_lanes(), "a course takes her into the lanes")
	var/lanes = orbit_lot_of(helm)
	var/list/slot = pool.slot_of(helm.ship_id)
	naval_check(orbit_lot_owner(lanes) == "transit" && slot && slot[1] == lanes, "she holds a slot in the lanes' lot ([lanes])")
	naval_check(orbit_lot_of(upper) == lanes && upper.storey_fitting == 1 && orbit_lot_of(S) == lanes && orbit_lot_of(crew) == lanes && storey_of(crew) == 1 && orbit_lot_of(crate) == lanes && crate.storey_fitting == 1 && orbit_lot_of(Q) == lanes, "both decks, crew and cargo went with her")
	naval_check(!probe_hull(alpha) && !probe_deck_floors(alpha), "the station is empty behind her")

	// ---- A single-deck ship shares the lanes ----
	var/obj/structure/habitat_core/solo = habitat_unfold(orbit_lot_turf(alpha, 40, 40), "quarters")
	var/obj/structure/chart_helm/orbit/helm2 = new(orbit_lot_turf(alpha, 40, 39))
	helm2.propellant = 30
	helm2.helm_token()
	naval_check(isnull(helm2.depart()) && helm2.in_lanes() && orbit_lot_of(solo) == orbit_lot_of(helm2), "a ship of one deck still leaves for the lanes")
	var/list/slot2 = pool.slot_of(helm2.ship_id)
	naval_check(slot2 && !(slot2[1] == slot[1] && slot2[2] == slot[2]), "in a slot of her own")

	// ---- Arriving ----
	probe_passage(helm)
	var/obj/structure/habitat_core/station = habitat_unfold(orbit_lot_turf(beta, 33, 33), "station")
	var/obj/structure/docking_port/port = new(orbit_lot_turf(beta, 33, 34))
	port.welcome = "everyone"
	helm.party = "civ:gaia:Alpha"
	var/arrived = helm.arrive()
	naval_check(arrived && orbit_lot_of(helm) == beta && orbit_lot_of(upper) == beta && upper.storey_fitting == 1 && storey_of(crew) == 1, "welcomed, she lies off the station with her upper deck over her ([B.last_refusal])")
	naval_check(isnull(pool.slot_of(helm.ship_id)), "and gives back her slot")
	naval_check(probe_hull(beta) == 45 + 25 && probe_deck_floors(beta) && !station.breaches() && N.x == upper.x && N.y == upper.y, "she lies off the station with her decks one over the other")

	// ---- A restart ----
	helm.drop_ship()
	helm.helm_token()
	B = helm.ship.body
	naval_check(B.deck_count() == 2 && B.tile_count() == 45 && !length(B.fault), "her decks are found again from the helm where she lies")

	// ---- Rules ----
	var/obj/structure/habitat_core/node/top = orbit_add_deck(UH, "up")
	var/obj/structure/deck_hatch/TH = top ? top.deck_hatch() : null
	if (TH)
		TH.open = TRUE
	var/obj/structure/habitat_core/node/top2 = TH ? orbit_add_deck(TH, "up") : null
	var/obj/structure/deck_hatch/T2H = top2 ? top2.deck_hatch() : null
	if (T2H)
		T2H.open = TRUE
	naval_check(top2 && T2H && findtext(orbit_deck_refusal(T2H, "up", null), "at most 3 decks above"), "a ship grows at most three decks above her main deck")
	var/obj/structure/habitat_core/node/below = orbit_add_deck(H, "down")
	var/obj/structure/deck_hatch/BH = below ? below.deck_hatch() : null
	if (BH)
		BH.open = TRUE
	helm.helm_token()
	B = helm.ship.body
	naval_check(below && B.deck_count() == 5 && findtext(B.fault, "at most 4") && findtext(helm.depart(), "at most 4"), "five decks are too many to fly ([B.fault])")
	if (below)
		qdel(below)
	helm.helm_token()
	B = helm.ship.body
	naval_check(B.deck_count() == 4 && !length(B.fault), "four decks fly ([B.fault])")
	for (var/i = 1, i <= 4, i++)
		habitat_unfold(locate(N.x, N.y - HABITAT_MODULE_SPACING * i, N.z), "storage")
	helm.helm_token()
	B = helm.ship.body
	naval_check(findtext(B.fault, "on one deck") && findtext(B.fault, "a station, not a ship"), "six modules on one deck are a station ([B.fault])")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	// These checks are about passage, not weather (craft/chart_hazards.dm).
	chart_hazards_off = TRUE
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/nomads/orbit/probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
