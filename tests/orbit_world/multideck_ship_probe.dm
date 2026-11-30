// Multi-deck spacecraft (multi-deck vehicles plan, Phase 6;
// code/modules/space/spacecraft.dm, code/modules/craft/turf_body.dm): a node
// shaft joins a deck above or below to a ship, her decks move in one step on
// her thrusters, in the lanes they hold the same slot on stacked planes, and
// where she arrives she is lent a berth plane for a deck the place lacks.
/world
	hub = ""
	hub_password = ""
	maxx = 64
	maxy = 64
	maxz = 12
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/nomads/orbit/probe/New()
	return
/mob/living/human/naval_probe/New()
	return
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

/proc/probe_count(z, path)
	. = 0
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		if (istype(T, path))
			.++

// Steps the chart until the ship has left the lanes or her token lies still.
/proc/probe_passage(obj/structure/chart_helm/orbit/H)
	var/datum/chart/C = orbit_chart()
	for (var/i = 1, i <= 3000, i++)
		if (!C.run_step())
			return i
	return 0

/proc/probe_hull(z)
	return probe_count(z, /turf/wall/habitat_shell) + probe_count(z, /turf/floor/habitat)

/proc/naval_checks()
	var/alpha = orbit_claim_plane("station:civ:gaia:Alpha")
	var/beta = orbit_claim_plane("station:civ:gaia:Beta")
	naval_check(alpha == 2 && beta == 3, "two stations hold planes 2 and 3")
	var/datum/chart/orbit/C = orbit_chart()
	var/datum/chart_token/station/SB = orbit_chart_station("station:civ:gaia:Beta")
	var/datum/plane_pool/orbit/pool = orbit_pool()

	// ---- A ship with a node grows a deck on a berth plane ----
	var/obj/structure/habitat_core/node/N = habitat_unfold(locate(20, 20, alpha), "node", /obj/structure/habitat_core/node)
	var/obj/structure/habitat_core/Q = habitat_unfold(locate(24, 20, alpha), "quarters")
	var/obj/structure/chart_helm/orbit/helm = new(locate(19, 19, alpha))
	helm.helm_token()
	var/datum/craft_body/turfs/spacecraft/B = helm.ship ? helm.ship.body : null
	naval_check(B && !length(B.fault) && B.deck_count() == 1 && B.tile_count() == 45, "a node in her hull is no longer a fault ([B ? B.fault : "no ship"])")
	var/obj/structure/deck_hatch/H = N.deck_hatch()
	naval_check(H && findtext(orbit_deck_refusal(H, "up", null), "Open the deck hatch"), "her node has a shut deck hatch")
	H.open = TRUE
	naval_check(spacecraft_carrying(get_turf(H)) == helm && isnull(orbit_deck_refusal(H, "up", null)), "an open hatch aboard her may grow a deck")
	var/obj/structure/habitat_core/node/upper = orbit_add_deck(H, "up")
	var/berth = orbit_plane_link(alpha, "up")
	naval_check(upper && upper.z == berth && upper.x == 20 && upper.y == 20 && orbit_plane_owner(berth) == SPACECRAFT_BERTHS, "the new deck is on a berth plane lent above the station, not one of the station's ([berth])")
	naval_check(!length(orbit_station_planes("civ:gaia:Alpha")) || orbit_station_planes("civ:gaia:Alpha").len == 1, "the station's planes are unchanged")
	var/obj/structure/deck_hatch/UH = upper.deck_hatch()
	UH.open = TRUE
	var/obj/structure/habitat_core/S = habitat_unfold(locate(16, 20, berth), "storage")
	var/obj/structure/closet/crate/crate = new(locate(17, 20, berth))
	var/mob/living/human/naval_probe/crew = new(locate(19, 21, berth))
	helm.helm_token()
	B = helm.ship.body
	naval_check(!length(B.fault) && B.deck_count() == 2 && B.cores.len == 4 && B.tile_count() == 90 && B.core_decks[upper] == 1 && B.core_decks[S] == 1, "the deck and the module docked to it join her: 2 decks, 4 modules, 90 tiles ([B.fault])")
	naval_check(craft_at(locate(16, 20, berth)) == helm.ship && craft_at(locate(24, 20, alpha)) == helm.ship && !craft_at(locate(24, 20, berth)), "she is found from either deck and not from the space beside her upper deck")
	naval_check(findtext(helm.read_text(), "Decks: 2"), "the console counts her decks")
	orbit_chart()
	naval_check(C.stations.len == 2 && isnull(orbit_chart_station(SPACECRAFT_BERTHS)), "a berth plane is not charted as a station")
	naval_check(UH.partner("down") == H && length(upper.deck_neighbours()), "her decks share air through the open shaft")

	// ---- Thrusters move both decks ----
	helm.propellant = 60
	naval_check(isnull(helm.thrust(EAST, 2)), "a burn of two tiles is ordered")
	var/moved = 0
	while (helm.thrust_left > 0 && moved < 10)
		if (!helm.thrust_one())
			break
		moved++
	naval_check(moved == 2 && N.x == 22 && Q.x == 26 && upper.x == 22 && upper.z == berth && S.x == 18 && crate.x == 19 && crew.x == 21 && crew.z == berth, "both decks move two tiles east with what stands on them")
	naval_check(probe_hull(alpha) == 45 && probe_hull(berth) == 45 && istype(locate(14, 20, berth), /turf/floor/space/orbit), "space closes behind her on both decks")
	naval_check(UH.partner("down") == H, "her shaft still lines up")
	var/obj/structure/probe_rock/rock = new(locate(25, 21, berth))
	helm.thrust(EAST, 3)
	naval_check(!helm.thrust_one() && N.x == 22 && findtext(B.last_refusal, "probe rock"), "a rock beside her upper deck stops her ([B.last_refusal])")
	qdel(rock)

	// ---- The lanes stack for her decks ----
	var/datum/chart_token/T = helm.helm_token()
	naval_check(T.lay_course(SB.x, SB.y, "Beta station") && helm.in_lanes(), "a course takes her into the lanes")
	var/lanes = helm.z
	var/lanes_up = orbit_plane_link(lanes, "up")
	var/list/slot = pool.slot_of(helm.ship_id)
	naval_check(orbit_plane_owner(lanes) == "transit" && lanes_up && orbit_plane_owner(lanes_up) == "transit", "her decks are on two stacked lanes planes ([lanes], [lanes_up])")
	naval_check(slot && pool.slot_owner(lanes_up, slot[2]) == "[helm.ship_id]#1", "her upper deck holds the same slot above")
	naval_check(upper.z == lanes_up && S.z == lanes_up && crew.z == lanes_up && crate.z == lanes_up && N.z == lanes && Q.z == lanes, "both decks, crew and cargo went with her")
	naval_check(!probe_hull(alpha) && isnull(orbit_plane_owner(berth)) && !orbit_plane_link(alpha, "up"), "the station is empty behind her and the berth plane is given back")

	// ---- A single-deck ship shares the lanes ----
	var/obj/structure/habitat_core/solo = habitat_unfold(locate(40, 40, alpha), "quarters")
	var/obj/structure/chart_helm/orbit/helm2 = new(locate(40, 39, alpha))
	helm2.propellant = 30
	helm2.helm_token()
	naval_check(isnull(helm2.depart()) && helm2.in_lanes() && solo.z == helm2.z, "a ship of one deck still leaves for the lanes")
	var/list/slot2 = pool.slot_of(helm2.ship_id)
	naval_check(slot2 && !(slot2[1] == slot[1] && slot2[2] == slot[2]), "in a slot of her own")

	// ---- Arriving lends a berth plane above ----
	probe_passage(helm)
	var/obj/structure/habitat_core/station = habitat_unfold(locate(33, 33, beta), "station")
	var/obj/structure/docking_port/port = new(locate(33, 34, beta))
	port.welcome = "everyone"
	helm.party = "civ:gaia:Alpha"
	var/arrived = helm.arrive()
	var/beta_up = orbit_plane_link(beta, "up")
	naval_check(arrived && helm.z == beta && beta_up && orbit_plane_owner(beta_up) == SPACECRAFT_BERTHS && upper.z == beta_up && crew.z == beta_up, "welcomed at a station with no deck above, she is lent a berth plane for her upper deck ([B.last_refusal])")
	naval_check(isnull(pool.slot_of(helm.ship_id)) && !pool.slot_owner(lanes_up, slot[2]), "and gives back the slots of both her decks")
	naval_check(probe_hull(beta) == 45 + 25 && probe_hull(beta_up) == 45 && !station.breaches() && N.x == upper.x && N.y == upper.y, "she lies off the station with her decks one over the other")

	// ---- A station deck refuses a berth plane in use ----
	var/obj/structure/habitat_core/node/SN = habitat_unfold(locate(48, 48, beta), "node", /obj/structure/habitat_core/node)
	var/obj/structure/deck_hatch/SH = SN.deck_hatch()
	SH.open = TRUE
	naval_check(!spacecraft_carrying(get_turf(SH)) && findtext(orbit_deck_refusal(SH, "up", null), "Wait until she leaves"), "a station node under a plane lent to a ship cannot grow a deck onto it")

	// ---- A restart ----
	helm.drop_ship()
	helm.helm_token()
	B = helm.ship.body
	naval_check(B.deck_count() == 2 && B.tile_count() == 90 && !length(B.fault), "her decks are found again from the helm where she lies")

	// ---- Rules ----
	var/obj/structure/habitat_core/node/top = orbit_add_deck(UH, "up")
	var/obj/structure/deck_hatch/TH = top ? top.deck_hatch() : null
	if (TH)
		TH.open = TRUE
	var/obj/structure/habitat_core/node/top2 = TH ? orbit_add_deck(TH, "up") : null
	var/obj/structure/deck_hatch/T2H = top2 ? top2.deck_hatch() : null
	if (T2H)
		T2H.open = TRUE
	var/obj/structure/habitat_core/node/top3 = T2H ? orbit_add_deck(T2H, "up") : null
	helm.helm_token()
	B = helm.ship.body
	naval_check(top3 && B.deck_count() == 5 && findtext(B.fault, "at most 4") && findtext(helm.depart(), "at most 4"), "five decks are too many to fly ([B.fault])")
	if (top3)
		qdel(top3)
	helm.helm_token()
	B = helm.ship.body
	naval_check(B.deck_count() == 4 && !length(B.fault), "four decks fly ([B.fault])")
	for (var/i = 1, i <= 5, i++)
		habitat_unfold(locate(upper.x, upper.y + 4 * i, upper.z), "storage")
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
