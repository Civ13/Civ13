// Orbit world fixture (tests/orbit_world/run.py): the lot registry on one
// level, lot geometry, the sparse save kind and the shard kind.
/world
	maxx = 24
	maxy = 16
	maxz = 1
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	hub = ""
	hub_password = ""

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/nomads/orbit/orbit_tester
	lot_size = 8

/obj/map_metadata/nomads/orbit/orbit_tester/New()
	return

// Lays the orbit level out as across by down lots of size tiles, with an
// empty registry in the new arrival lot. Sections that need room call it.
/proc/probe_orbit_layout(size, across, down)
	var/obj/map_metadata/nomads/orbit/M = map
	M.lot_size = size
	world.maxx = size * across
	world.maxy = size * down
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	R.owners = list()
	R.chart_spots = list()
	R.slot_owners = list()
	R.forceMove(orbit_lot_turf(orbit_arrival_lot(), 1, 1))
	return orbit_get_registry()

// The lots of the first sections' stations, used again further on.
var/global/probe_project_lot = 0
var/global/probe_deck_lot = 0
var/global/probe_modern_lot = 0

// Frees every lot the probe filled to make orbit full.
/proc/probe_release_fillers()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	for (var/key in R.owners.Copy())
		if (findtext("[R.owners[key]]", "filler:") == 1)
			R.owners -= key

// Where A stands inside its lot, as "x,y".
/proc/lxy(atom/A)
	var/turf/T = get_turf(A)
	return T ? "[orbit_lot_x(T)],[orbit_lot_y(T)]" : "none"

// The turf at x, y counted from 1 inside lot.
/proc/lt(lot, x, y)
	return orbit_lot_turf(lot, x, y)

// The last lot that belongs to a station, or 0.
/proc/probe_station_lot()
	. = 0
	for (var/lot in 1 to orbit_lot_count())
		if (orbit_station_party(lot))
			. = lot

// A tile two in from a side of lot that borders another owner or the map's edge.
/proc/probe_edge_turf(lot)
	var/list/sides = orbit_lot_neighbours(lot)
	var/size = orbit_lot_size()
	var/middle = round(size / 2)
	for (var/side in list("west", "east", "south", "north"))
		var/next = sides[side]
		if (next && orbit_lot_owner(next) == orbit_lot_owner(lot))
			continue
		switch (side)
			if ("west")
				return lt(lot, 2, middle)
			if ("east")
				return lt(lot, size - 1, middle)
			if ("south")
				return lt(lot, middle, 2)
			if ("north")
				return lt(lot, middle, size - 1)
	return null

// A vacuum tile in the arrival lot, on no station.
/proc/probe_off_station()
	return lt(orbit_arrival_lot(), orbit_lot_size() - 3, orbit_lot_size() - 3)

/mob/orbit_tester/New()
	return

/obj/map_metadata/nomads/flight_tester/New()
	return

/mob/living/human/eva_tester/New()
	return

/mob/living/human/eva_tester/update_icons()
	return

/mob/living/human/eva_tester/update_body(update_icons = 1, forced = FALSE)
	return

/mob/living/human/eva_tester/update_hair(update_icons = 1)
	return

/mob/living/human/eva_tester/update_inv_shoes(update_icons = 1)
	return

/mob/living/human/eva_tester/regenerate_icons()
	return

// Testers have no species to slow them; climbing between decks asks.
/mob/living/human/eva_tester/movement_delay()
	return 1

var/global/orbit_failures = 0
/proc/orbit_check(label, actual, expected)
	world.log << "ORBIT CHECK [label]: [actual] expected [expected] [actual == expected ? "PASS" : "FAIL"]"
	if (actual != expected)
		orbit_failures++

/world/New()
	// These checks are about passage, not weather (craft/chart_hazards.dm).
	chart_hazards_off = TRUE
	OpenPort("none")
	sleep(1)
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		orbit_check("not an orbit world yet", orbit_world() ? 1 : 0, 0)
		map = new /obj/map_metadata/nomads/orbit/orbit_tester
		orbit_check("orbit world", orbit_world() ? 1 : 0, 1)
		var/obj/structure/orbit_registry/R = orbit_get_registry()
		orbit_check("a 24 by 16 level is three by two lots of 8, the arrival lot in the middle", "[orbit_lots_across()]x[orbit_lots_down()]|[orbit_lot_count()]|[orbit_arrival_lot()]|[jointext(orbit_lot_box(5), ",")]", "3x2|6|5|9,9,16,16")
		orbit_check("registry made at the arrival lot's corner", R && R.loc == lt(5, 1, 1) ? 1 : 0, 1)
		orbit_check("arrival lot owned", orbit_lot_owner(5), "arrival")
		orbit_check("five free lots, nearest the arrival lot first", jointext(orbit_free_lots(), ","), "1,2,3,4,6")
		orbit_check("a turf knows its lot and where in it", "[orbit_lot_of(locate(10, 12, 1))]|[orbit_lot_x(locate(10, 12, 1))],[orbit_lot_y(locate(10, 12, 1))]|[orbit_lot_of(locate(24, 16, 1))]", "5|2,4|6")
		var/list/sides = orbit_lot_neighbours(5)
		orbit_check("a lot's neighbours by side", "[sides["north"]]|[sides["east"]]|[sides["south"]]|[sides["west"]]", "|6|2|4")
		orbit_check("no levels above or below on one level", "[multiz_level_above(1)]|[multiz_level_below(1)]", "0|0")

		var/a = orbit_claim_lot("civ:gaia:Alpha")
		var/b = orbit_claim_lot("civ:gaia:Alpha")
		var/c = orbit_claim_lot("civ:gaia:Beta")
		orbit_check("claims take the lots nearest the arrival lot", "[a],[b],[c]", "1,2,3")
		orbit_check("arrival cannot be claimed by name", orbit_claim_lot("arrival"), 0)
		orbit_check("two lots left", length(orbit_free_lots()), 2)
		orbit_check("owned lots", length(orbit_owned_lots("civ:gaia:Alpha")), 2)
		orbit_check("a claim near a lot takes the free lot nearest it", orbit_claim_lot("civ:gaia:Delta", 3), 6)
		orbit_release_lot(6)
		orbit_check("a lot claimed by name when free", orbit_claim_lot("civ:gaia:Delta", 4), 4)
		orbit_release_lot(4)

		// Saves: the whole level sparse against vacuum, with no lighting kept on vacuum.
		orbit_check("the orbit level saves sparse", map_storage.sparse_level_kind(1), "orbit")
		var/datum/sparse_baseline/vacuum_base = map_storage.sparse_level_baselines(1)[1]
		orbit_check("vacuum baseline", vacuum_base.turf_type, /turf/floor/space/orbit)
		orbit_check("registry fields are plain", R.owners["[a]"], "civ:gaia:Alpha")
		orbit_check("durable profile listed", (/obj/map_metadata/nomads/orbit in durable_nomads_profiles()) ? 1 : 0, 1)
		var/turf/vacuum = locate(3, 3, 1)
		orbit_check("vacuum is unbreathable and has no lighting of its own", "[vacuum.outside_air_breathable() ? 1 : 0]|[vacuum.lighting_never ? 1 : 0]|[vacuum.lighting_overlay ? 1 : 0]", "0|1|0")
		// An untouched vacuum cell is left out of the save: the level's baseline
		// area exists and the cell meets the sparse skip test (saving.dm).
		var/area/vacuum_area = vacuum_base.area
		orbit_check("vacuum keeps its compiled name", vacuum.name, "vacuum")
		var/turf/floor/bare = vacuum
		orbit_check("bare vacuum already looks finished", "[bare.icon_state]|[bare.floor_icon_settled]", "space|1")
		orbit_check("the boot's icon refresh passes bare vacuum by", refresh_deferred_floor_icons(1) < world.maxx * world.maxy ? 1 : 0, 1)
		orbit_check("and leaves it looking the same", "[bare.name]|[bare.icon_state]", "vacuum|space")
		orbit_check("vacuum baseline area found", vacuum_area == vacuum.loc ? 1 : 0, 1)
		orbit_check("bare vacuum skipped by the save", (vacuum.type == /turf/floor/space/orbit && vacuum.loc == vacuum_area && !vacuum.contents.len && orbit_cell_bare(vacuum)) ? 1 : 0, 1)

		// Release frees the lot; the arrival lot is never released.
		orbit_check("release", orbit_release_lot(b) ? 1 : 0, 1)
		orbit_check("released lot free", orbit_lot_owner(b) ? 1 : 0, 0)
		orbit_check("arrival lot cannot be released", orbit_release_lot(5) ? 1 : 0, 0)
		orbit_release_lot(a)
		orbit_release_lot(c)
		a = orbit_claim_lot("station:civ:gaia:Alpha")
		c = orbit_claim_lot("station:civ:gaia:Beta")

		// The orbit chart (orbit_chart.dm): a station token for every party
		// that owns a lot, at the chart square of its first lot.
		var/datum/chart/orbit/OC = orbit_chart()
		orbit_check("the orbit chart is steered, the beacon in its middle", OC ? "[OC.mode]|[OC.arrival.x],[OC.arrival.y]|[OC.arrival.name]" : "none", "steered|50,50|arrival beacon")
		orbit_check("one station token per party", OC.stations.len, 2)
		var/datum/chart_token/station/SA = orbit_chart_station("station:civ:gaia:Alpha")
		var/datum/chart_token/station/SB = orbit_chart_station("station:civ:gaia:Beta")
		orbit_check("a station is named for its party", SA ? SA.name : "none", "Alpha station")
		orbit_check("its spot is kept in the registry", R.chart_spots["station:civ:gaia:Alpha"], "[SA.x],[SA.y]")
		var/list/square = orbit_chart_square(orbit_lot_centre(a))
		orbit_check("its spot is the chart square of its lot", "[SA.x],[SA.y]", "[square[1]],[square[2]]")
		orbit_check("stations lie apart", (SA.x != SB.x || SA.y != SB.y) ? 1 : 0, 1)
		orbit_check("a station answers its neighbour from anywhere on the chart", (SB in OC.contacts_of(SA)) ? 1 : 0, 1)
		var/spot_was = "[SA.x],[SA.y]|[SB.x],[SB.y]"
		qdel(OC)
		OC = orbit_chart()
		SA = orbit_chart_station("station:civ:gaia:Alpha")
		SB = orbit_chart_station("station:civ:gaia:Beta")
		orbit_check("a chart made again puts the stations where they were", "[SA.x],[SA.y]|[SB.x],[SB.y]", spot_was)
		var/gamma = orbit_claim_lot("station:civ:gaia:Gamma")
		orbit_chart()
		var/datum/chart_token/station/SG = orbit_chart_station("station:civ:gaia:Gamma")
		orbit_check("a new party's first lot charts a third station", "[OC.stations.len]|[SG ? SG.name : "none"]", "3|Gamma station")
		orbit_check("a capsule's or the lanes' lot charts no station", (orbit_claim_lot("transit") && orbit_chart() && OC.stations.len == 3) ? 1 : 0, 1)
		orbit_release_lot(orbit_owned_lots("transit")[1])
		orbit_release_lot(gamma)
		orbit_chart()
		orbit_check("a party with no lot left has no station", "[OC.stations.len]|[isnull(R.chart_spots["station:civ:gaia:Gamma"]) ? 1 : 0]|[QDELETED(SG) ? 1 : 0]", "2|1|1")
		var/obj/structure/chart_helm/orbit/OH = new(locate(3, 3, 1))
		var/datum/chart_token/OT = OH.helm_token()
		orbit_check("an orbital helm outside a habitat module steers nothing (spacecraft_probe.dm)", OT ? "[OT.x],[OT.y]" : "none", "none")
		qdel(OH)

		// The lot pool (craft/plane_pool.dm): a cap on loaded sites, the
		// pause switch, slots of a shared lot and emptying a lot.
		var/datum/plane_pool/orbit/pool = orbit_pool()
		orbit_check("the orbit pool is one pool over the registry's lots", "[pool == orbit_pool() ? 1 : 0]|[length(pool.all_planes())]|[length(pool.free_planes())]", "1|5|3")
		pool.site_cap = 1
		var/wreck = pool.claim("site:wreck")
		orbit_check("a site takes the free lot nearest the arrival lot", "[wreck]|[pool.owner_of(wreck)]|[length(pool.site_planes())]", "3|site:wreck|1")
		orbit_check("a site holds one lot", pool.claim_refusal("site:wreck"), "that owner already holds 1 planes")
		orbit_check("sites share a cap so stations keep their share", "[pool.claim_refusal("site:hulk")]|[pool.claim("site:hulk")]|[isnull(pool.claim_refusal("station:civ:gaia:Beta")) ? 1 : 0]", "every encounter plane is in use|0|1")
		pool.set_paused(TRUE)
		orbit_check("the pause switch is kept in the registry and stops pool claims", "[R.pool_paused]|[pool.claim_refusal("station:civ:gaia:Beta")]", "1|loading is paused")
		var/beta_more = orbit_claim_lot("station:civ:gaia:Beta")
		orbit_check("a paused pool still lets a station claim its own lot", beta_more ? 1 : 0, 1)
		pool.set_paused(FALSE)
		orbit_release_lot(beta_more)
		pool.slot_size = 4
		orbit_check("an 8 by 8 lot has four slots of 4, in level coordinates", "[pool.slot_count()]|[jointext(pool.slot_box(wreck, 1), ",")]|[jointext(pool.slot_box(wreck, 4), ",")]|[isnull(pool.slot_box(wreck, 5)) ? 1 : 0]", "4|17,1,20,4,1|21,5,24,8,1|1")
		var/first_slot = pool.claim_slot("craft:one", wreck)
		var/second_slot = pool.claim_slot("craft:two", wreck)
		orbit_check("crafts take the lowest free slots", "[first_slot],[second_slot]|[pool.slot_owner(wreck, 2)]|[jointext(pool.slot_of("craft:two"), ",")]", "1,2|craft:two|3,2")
		orbit_check("an owner holds one slot, and the table is the registry's", "[pool.claim_slot("craft:one", wreck)]|[R.slot_owners["[wreck]:1"]]", "0|craft:one")
		orbit_check("a slot is given back", "[pool.release_slot(wreck, 1) ? 1 : 0]|[pool.release_slot(wreck, 1) ? 1 : 0]|[isnull(pool.slot_of("craft:one")) ? 1 : 0]|[pool.claim_slot("craft:three", wreck)]", "1|0|1|1")
		// Emptying a lot.
		var/turf/site_floor = lt(wreck, 4, 4)
		site_floor.ChangeTurf(/turf/floor/plating)
		new /obj/item/stack/material/steel(site_floor)
		var/obj/structure/bed/site_bunk = new(lt(wreck, 5, 4))
		site_bunk.persistence_bed_owner_ckey = "someone"
		orbit_check("a lot where somebody keeps a bunk as home is not emptied", "[pool.clear_refusal(wreck)]|[pool.clear(wreck) ? 1 : 0]|[pool.release(wreck, TRUE) ? 1 : 0]", "someone keeps a bunk there as home|0|0")
		site_bunk.persistence_bed_owner_ckey = null
		var/mob/living/human/eva_tester/sleeper = new(lt(wreck, 6, 4))
		sleeper.real_name = "Sleeper"
		orbit_check("nor one with a character on it", "[pool.clear_refusal(wreck)]|[orbit_lot_owner(wreck)]", "Sleeper is there|site:wreck")
		qdel(sleeper)
		orbit_check("the arrival lot is not the pool's to empty", pool.clear_refusal(5), "that is not one of this pool's planes")
		orbit_check("an unclaimed bunk, a floor and cargo are cleared away", "[orbit_lot_empty(wreck) ? 1 : 0]|[pool.release(wreck, TRUE) ? 1 : 0]|[orbit_lot_empty(wreck) ? 1 : 0]|[orbit_lot_owner(wreck) ? 1 : 0]", "0|1|1|0")
		orbit_check("a cleared vacuum tile builds no lighting", site_floor.lighting_overlay ? 1 : 0, 0)
		orbit_check("its slots go with it", "[length(R.slot_owners)]|[isnull(pool.slot_of("craft:two")) ? 1 : 0]", "0|1")
		pool.slot_size = initial(pool.slot_size)
		pool.site_cap = initial(pool.site_cap)
		orbit_release_lot(a)
		orbit_release_lot(c)
		orbit_chart()

		orbit_flight_checks()
		orbit_eva_checks()
		orbit_station_checks()
		orbit_project_checks()
		orbit_sortie_checks()
		orbit_pod_checks()
		orbit_deck_checks()
		orbit_upkeep_checks()
		orbit_attitude_checks()
		orbit_sky_checks()
		orbit_map_turn_checks()
		orbit_modern_checks()
		orbit_wear_checks()
		orbit_sector_checks()
		orbit_reusable_checks()
		orbit_two_deck_checks()
		orbit_network_checks()
		orbit_freight_checks()
		orbit_freight_flight_checks()
		orbit_rocket_cargo_checks()
		orbit_freight_route_checks()
		orbit_satellite_checks()
		orbit_docking_checks()
		orbit_berth_checks()
		orbit_lab_checks()
		orbit_refinery_checks()
		orbit_artillery_checks()
		orbit_defence_checks()
		orbit_asteroid_checks()
		orbit_plan_checks()
	catch (var/exception/E)
		world.log << "ORBIT EXCEPTION: [E.name] [E.file]:[E.line]"
		orbit_failures++
	text2file("[orbit_failures ? "FAIL" : "PASS"]: orbit world failures=[orbit_failures]", "result.txt")
	shutdown()

// Orbital flight (orbital_flight.dm): the launch side on a ground world, then
// the arrival, capsule and spending on the orbit world.
/proc/orbit_flight_checks()
	var/obj/map_metadata/orbit_map = map
	shard_group.enabled = TRUE
	shard_group.mainland = "gaia"
	shard_group.region = "gaia"
	shard_group.peers = list(
		"gaia" = list("name" = "Gaia", "kind" = "MAINLAND", "state" = "UP"),
		"orbit" = list("name" = "Orbit", "kind" = "ORBIT", "state" = "UP"),
		"moon" = list("name" = "Moon", "kind" = "BARREN", "state" = "UP"))
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 6
	orbit_check("orbit closed before 1969", space_flight_orbit_ok("orbit") ? 1 : 0, 0)
	map.ordinal_age = 7
	orbit_check("orbit open from 1969", space_flight_orbit_ok("orbit") ? 1 : 0, 1)
	orbit_check("the mainland is not orbit", space_flight_orbit_ok("gaia") ? 1 : 0, 0)
	orbit_check("a pad may lead to orbit", space_flight_destination_ok("orbit") ? 1 : 0, 1)
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(2, 2, 1))
	var/list/choices = pad.peer_choices()
	orbit_check("pad choices offer orbit", (choices.len && ("orbit" in list(choices[choices[1]]))) ? jointext(choices, ",") : "none", "Orbit (orbit)")
	var/obj/structure/trail_marker_probe = new /obj/structure/region_gate/trail_marker(locate(3, 2, 1))
	var/obj/structure/region_gate/trail_marker/TM = trail_marker_probe
	orbit_check("a trail never leads to orbit", ("Orbit (orbit)" in TM.peer_choices()) ? 1 : 0, 0)
	orbit_check("a trail on Earth never leads to the Moon", ("Moon (moon)" in TM.peer_choices()) ? 1 : 0, 0)
	orbit_check("a trail cannot be opened toward the Moon", TM.approve("moon", "admin") ? 1 : 0, 0)
	TM.destination = "moon"
	TM.approved = TRUE
	orbit_check("an old trail toward the Moon sends nobody", findtext(TM.travel_refusal(null), "only by rocket") ? 1 : 0, 1)
	var/datum/survey_map/pad_moon_map = new
	pad_moon_map.region = "moon"
	var/pad_had_map = space_survey_maps["moon"]
	space_survey_maps["moon"] = pad_moon_map
	orbit_check("a pad is set for the Moon by a player, with no admin", (pad.approve("moon", "player") && pad.approved && pad.destination == "moon" && !findtext(pad.closed_reason() || "", "choose")) ? 1 : 0, 1)
	if (pad_had_map)
		space_survey_maps["moon"] = pad_had_map
	else
		space_survey_maps -= "moon"
	orbit_check("world bodies", "[region_world_body("gaia")],[region_world_body("moon")],[region_world_body("moon2")],[region_world_body("barren")]", "earth,moon,moon,mars")
	shard_group.region = "moon"
	orbit_check("a Moon trail joins Moon lands only", (region_trail_same_world("moon2") && !region_trail_same_world("gaia") && !region_trail_same_world("barren")) ? 1 : 0, 1)
	shard_group.region = "barren"
	orbit_check("a Mars trail never leads to the Moon", region_trail_same_world("moon") ? 1 : 0, 0)
	shard_group.region = "gaia"
	qdel(TM)
	qdel(pad)
	var/obj/structure/crewed_lander/orbital_rocket/rocket = new(locate(2, 3, 1))
	var/obj/structure/crewed_lander/lander = new(locate(3, 3, 1))
	orbit_check("rocket size", "[rocket.seats],[rocket.cargo_max],[rocket.propellant_needed]", "3,10,600")
	orbit_check("rocket flies to orbit", isnull(rocket.vehicle_refusal("orbit")) ? 1 : 0, 1)
	orbit_check("rocket flies nowhere else", findtext(rocket.vehicle_refusal("moon"), "only flies to orbit") ? 1 : 0, 1)
	orbit_check("a lander cannot reach orbit", findtext(lander.vehicle_refusal("orbit"), "cannot reach orbit") ? 1 : 0, 1)
	orbit_check("a lander still flies to the Moon", isnull(lander.vehicle_refusal("moon")) ? 1 : 0, 1)
	shard_group.peers["orbit"]["free_planes"] = 0
	orbit_check("a full orbit refuses the rocket", findtext(rocket.vehicle_refusal("orbit"), "no free space") ? 1 : 0, 1)
	shard_group.peers["orbit"]["free_planes"] = 3
	if (!length(recipe_node_requirements))
		build_research_tree()
	orbit_check("orbital flight node follows crewed flight", get_research_node("orbital_flight") ? 1 : 0, 1)
	orbit_check("rocket recipe gated", get_recipe_node_req("/obj/structure/crewed_lander/orbital_rocket"), "orbital_flight")
	qdel(rocket)
	qdel(lander)
	orbit_check("orbit flight payload", space_flight_payload_ok(list("lander" = "gaia-1-1", "orbit" = 1)) ? 1 : 0, 1)
	orbit_check("orbit payload takes no landing", space_flight_payload_ok(list("lander" = "gaia-1-1", "orbit" = 1, "landing" = list(1, 1))) ? 1 : 0, 0)
	orbit_check("orbit payload is not a return", space_flight_payload_ok(list("lander" = "gaia-1-1", "orbit" = 1, "return" = 1)) ? 1 : 0, 0)
	orbit_check("orbit flag is 1", space_flight_payload_ok(list("lander" = "gaia-1-1", "orbit" = 2)) ? 1 : 0, 0)
	orbit_check("orbit flag needs a flight", space_flight_payload_ok(list("orbit" = 1)) ? 1 : 0, 0)

	// Arrival on the orbit world.
	del(map)
	map = orbit_map
	shard_group.region = "orbit"
	orbit_check("no orbit flight from orbit", space_flight_orbit_ok("orbit") ? 1 : 0, 0)
	orbit_check("orbit flies home", space_flight_return_ok("gaia") ? 1 : 0, 1)
	var/list/P = list("lander" = "gaia-1-1", "orbit" = 1)
	orbit_check("a refused flight builds nothing", isnull(space_flight_arrival_turf(P, FALSE)) ? 1 : 0, 1)
	var/turf/at = space_flight_arrival_turf(P, TRUE)
	var/obj/structure/landed_lander/capsule/C = space_landed_lander("gaia-1-1")
	orbit_check("capsule built", istype(C) && get_turf(C) == at ? 1 : 0, 1)
	var/capsule_lot = orbit_lot_of(at)
	orbit_check("capsule claims the free lot nearest the arrival lot", capsule_lot, 1)
	orbit_check("capsule in the middle", at ? "[orbit_lot_x(at)],[orbit_lot_y(at)]" : "none", "4,4")
	orbit_check("lot owned by the capsule", orbit_lot_owner(1), "capsule:gaia-1-1")
	orbit_check("the crew join one capsule", space_flight_arrival_turf(P, TRUE) == at ? 1 : 0, 1)
	var/decks = 0
	for (var/turf/floor/lander_deck/D in range(1, at))
		decks++
	var/obj/structure/bed/lander_bunk/bunk = locate() in range(1, at)
	orbit_check("capsule deck and bunk", decks == 9 && bunk ? 1 : 0, 1)
	orbit_check("cabin breathable", lt(1, 5, 5).outside_air_breathable() ? 1 : 0, 1)
	orbit_check("vacuum outside the cabin", lt(1, 6, 6).outside_air_breathable() ? 1 : 0, 0)
	orbit_check("capsule cools to vacuum", C.ambient_c(), -100)
	orbit_check("capsule deorbits with nobody aboard", isnull(C.deorbit_refusal(null)) ? 1 : 0, 1)
	bunk.persistence_bed_owner_ckey = "someone"
	orbit_check("a home bunk keeps the capsule", findtext(C.deorbit_refusal(null), "home") ? 1 : 0, 1)
	bunk.persistence_bed_owner_ckey = null
	C.spend()
	orbit_check("spent capsule gone", QDELETED(C) && !space_landed_lander("gaia-1-1") ? 1 : 0, 1)
	orbit_check("deck back to vacuum", istype(lt(1, 4, 4), /turf/floor/space/orbit) && istype(lt(1, 5, 5), /turf/floor/space/orbit) ? 1 : 0, 1)
	orbit_check("bunk removed", (locate(/obj/structure/bed/lander_bunk) in range(1, lt(1, 4, 4))) ? 1 : 0, 0)
	orbit_check("empty lot released", orbit_lot_owner(1) ? 1 : 0, 0)

	// A lot with something left on it stays claimed.
	var/turf/second = space_flight_arrival_turf(list("lander" = "gaia-1-2", "orbit" = 1), TRUE)
	var/obj/structure/landed_lander/capsule/C2 = space_landed_lander("gaia-1-2")
	var/second_lot = orbit_lot_of(second)
	new /obj/item(lt(second_lot, 6, 6))
	C2.spend()
	orbit_check("a lot with a leftover stays claimed", orbit_lot_owner(second_lot), "capsule:gaia-1-2")
	orbit_release_lot(second_lot)

	// With every lot taken, the capsule shares the arrival lot.
	while (orbit_claim_lot("filler:[length(orbit_free_lots())]"))
		continue
	orbit_check("pool empty", length(orbit_free_lots()), 0)
	var/turf/shared = space_flight_arrival_turf(list("lander" = "gaia-1-3", "orbit" = 1), TRUE)
	var/obj/structure/landed_lander/capsule/C3 = space_landed_lander("gaia-1-3")
	orbit_check("full orbit uses the arrival lot", orbit_lot_of(shared), 5)
	orbit_check("arrival-lot capsule owns no lot", C3 && isnull(C3.lot_owner) ? 1 : 0, 1)
	orbit_check("capsule site keeps clear of the lot's edges", shared && orbit_lot_x(shared) >= 3 && orbit_lot_y(shared) >= 3 && orbit_lot_x(shared) <= 6 && orbit_lot_y(shared) <= 6 ? 1 : 0, 1)
	C3.spend()
	orbit_check("the arrival lot is never released", orbit_lot_owner(5), "arrival")
	for (var/lot in 1 to 6)
		orbit_release_lot(lot)
	var/obj/structure/region_gate/capsule_hatch/hatch = new(locate(2, 6, 1))
	hatch.pending_flight = list("lander" = "gaia-1-3", "return" = 1)
	orbit_check("hatch carries the flight home", hatch.travel_extra(null)["return"], 1)
	orbit_check("hatch catches no arrivals", hatch.accepts_arrivals() ? 1 : 0, 0)
	qdel(hatch)

// EVA (orbit_eva.dm): handholds, push-off and drift, seams, unlinked edges and
// the safety tether. The drift loop needs clients, so steps are driven here.
/proc/orbit_eva_checks()
	for (var/turf/T in block(locate(1, 9, 1), locate(24, 16, 1)))
		for (var/obj/O in T)
			if (!istype(O, /obj/structure/orbit_registry))
				qdel(O)
	var/obj/structure/orbit_truss/truss = new(locate(2, 12, 1))
	orbit_check("truss is a handhold", locate(3, 12, 1).orbit_handhold() ? 1 : 0, 1)
	orbit_check("open space has none", locate(4, 12, 1).orbit_handhold() ? 1 : 0, 0)
	orbit_check("truss gated", get_recipe_node_req("/obj/structure/orbit_truss"), "orbital_flight")
	orbit_check("tether gated", get_recipe_node_req("/obj/item/eva_tether"), "orbital_flight")

	var/mob/living/human/eva_tester/H = new(locate(3, 12, 1))
	H.m_intent = "stealth"
	H.Move(locate(4, 12, 1), EAST)
	orbit_check("pushing off from a handhold drifts", orbit_drifters[H], EAST)
	var/turf/here = H.loc
	orbit_check("no steering while drifting", here.Exit(H, locate(4, 13, 1)) ? 1 : 0, 0)
	orbit_drift_step(H)
	orbit_check("drift moves one tile", "[H.x],[H.y],[H.z]", "5,12,1")
	for (var/i in 1 to 4)
		orbit_drift_step(H)
	orbit_check("drift carries on into the next lot", "[H.x],[H.y]|[orbit_lot_of(H)]", "9,12|5")
	orbit_check("still drifting", orbit_drifters[H], EAST)
	new /obj/structure/orbit_truss(locate(12, 12, 1))
	orbit_drift_step(H)
	orbit_drift_step(H)
	orbit_check("drifter catches hold", isnull(orbit_drifters[H]) && H.x == 11 ? 1 : 0, 1)
	for (var/obj/structure/orbit_truss/T in locate(12, 12, 1))
		qdel(T)

	orbit_start_drift(H, EAST)
	for (var/i in 1 to 16)
		orbit_drift_step(H)
	orbit_check("the map's edge stops the drift", isnull(orbit_drifters[H]) && H.x == 24 ? 1 : 0, 1)
	here = H.loc
	orbit_check("lost at the edge", here.Exit(H, locate(23, 12, 1)) ? 1 : 0, 0)
	orbit_check("no push-off from the edge", orbit_drifters[H] ? 1 : 0, 0)

	H.forceMove(locate(12, 14, 1))
	orbit_stop_drift(H)
	here = H.loc
	orbit_check("restored floater pushes off again", here.Exit(H, locate(12, 15, 1)) ? 1 : 0, 0)
	orbit_check("push-off direction", orbit_drifters[H], NORTH)
	orbit_stop_drift(H)

	var/obj/item/eva_tether/tether = new(H)
	H.forceMove(locate(3, 12, 1))
	tether.attack_self(H)
	orbit_check("tether clips to the truss", tether.anchor == get_turf(truss) ? 1 : 0, 1)
	orbit_check("tether anchor not saved", tether.persistence_runtime_var("anchor") ? 1 : 0, 1)
	tether.reach = 2
	H.Move(locate(4, 12, 1), EAST)
	orbit_drift_step(H)
	orbit_check("taut tether pulls back", "[H.x],[orbit_drifters[H] ? orbit_drifters[H] : 0]", "3,0")
	H.forceMove(locate(4, 12, 1))
	orbit_stop_drift(H)
	here = H.loc
	orbit_check("haul along the tether", here.Exit(H, locate(3, 12, 1)) ? 1 : 0, 1)
	orbit_check("no pushing away on the tether", here.Exit(H, locate(5, 12, 1)) ? 1 : 0, 0)
	orbit_stop_drift(H)
	tether.attack_self(H)
	orbit_check("tether unclips", tether.anchor ? 1 : 0, 0)
	qdel(H)
	qdel(truss)

// Station hardware (orbit_station.dm): the orbital day, solar in orbit, the
// fuel cell, module heat, radiators, the orbital workshop and debris.
/proc/orbit_station_checks()
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	orbit_check("orbit starts sunlit", R.sunlit, 1)
	orbit_check("sunlit part is twenty minutes", R.sun_left, 1200)
	orbit_check("day holds partway", orbit_day_step(1199) ? 1 : 0, 0)
	orbit_check("sunset", orbit_day_step(1) ? "[R.sunlit],[R.sun_left]" : "none", "0,600")
	orbit_check("sunrise", orbit_day_step(600) ? "[R.sunlit],[R.sun_left]" : "none", "1,1200")
	R.sun_left = -5
	orbit_day_step(1)
	orbit_check("bad day count repaired", R.sun_left, 1199)
	orbit_check("orbit ambient", space_world_base_ambient_c(), -100)
	orbit_check("no dust storms in orbit", space_world_has_dust_storms() ? 1 : 0, 0)

	var/lot = orbit_claim_lot("station")
	orbit_check("station lot", lot, 1)
	var/obj/structure/civ_generator/solar/wing/W = new(lt(lot, 7, 7))
	orbit_check("solar wing in sunlight", W.rated_output(), 20)
	R.sunlit = 0
	orbit_check("solar wing in shadow", W.rated_output(), 0)
	var/obj/structure/civ_generator/solar/panel/P = new(lt(lot, 7, 6))
	orbit_check("any panel follows the orbital day", P.rated_output(), 0)
	R.sunlit = 1
	orbit_check("panel in orbital sunlight", P.rated_output(), P.peak_output)
	qdel(W)
	qdel(P)
	var/obj/structure/civ_generator/fuel_cell/F = new(lt(lot, 7, 7))
	orbit_check("dry fuel cell gives nothing", F.rated_output(), 0)
	F.hydrogen = 10
	orbit_check("fuel cell needs oxygen too", F.rated_output(), 0)
	F.oxygen = 10
	orbit_check("fuel cell output", F.rated_output(), 15)
	qdel(F)

	var/datum/habitat_ledger/L = new(9)
	L.temperature = 20
	orbit_module_heat(L, 10)
	orbit_check("sun warms a module", L.temperature, 21.5)
	R.sunlit = 0
	orbit_module_heat(L, 10)
	orbit_check("no sun in shadow", L.temperature, 21.5)
	R.sunlit = 1
	var/obj/structure/life_support/heater/heater = new(lt(lot, 7, 7))
	orbit_machine_heat(L, heater, 10)
	orbit_check("working machines warm a module", round(L.temperature, 0.01), 21.9)
	var/obj/structure/life_support/radiator/rad = new(lt(lot, 7, 6))
	orbit_check("radiator idle without power", rad.work(L, 10) ? 1 : 0, 0)
	orbit_check("radiators add no heat", orbit_machine_heat(L, rad, 10) ? 1 : 0, 0)
	qdel(heater)
	qdel(rad)

	var/obj/structure/habitat_core/C = habitat_unfold(lt(lot, 4, 4), "orbital workshop")
	var/bunks = 0
	for (var/obj/structure/bed/lander_bunk/B in range(1, C))
		bunks++
	orbit_check("orbital workshop furnishing", "[bunks],[(locate(/obj/structure/table) in range(1, C)) ? 1 : 0],[(locate(/obj/structure/closet/crate) in range(1, C)) ? 1 : 0]", "2,1,1")
	orbit_check("workshop sealed", C.breaches(), 0)
	var/turf/hit = barren_meteor_strike(C)
	orbit_check("debris breaches to vacuum", istype(hit, /turf/floor/space/orbit) ? 1 : 0, 1)
	orbit_check("one breach", C.breaches(), 1)
	orbit_check("debris breach is patchable", habitat_patchable(hit) ? 1 : 0, 1)
	orbit_check("workshop kit gated", get_recipe_node_req("/obj/item/habitat_kit/orbital_workshop"), "orbital_flight")
	orbit_check("solar wing gated", get_recipe_node_req("/obj/structure/civ_generator/solar/wing"), "orbital_flight")
	orbit_check("fuel cell gated", get_recipe_node_req("/obj/structure/civ_generator/fuel_cell"), "orbital_flight")
	orbit_check("radiator gated", get_recipe_node_req("/obj/structure/life_support/radiator"), "orbital_flight")

// Starter stations (orbit_project.dm): the launch complex office on the
// ground, then founding, boarding, the console and recovery in orbit.
/proc/orbit_project_checks()
	var/party = "civ:gaia:Alpha"
	var/obj/map_metadata/orbit_map = map
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 7
	shard_group.region = "gaia"
	shard_group.kind = "MAINLAND"
	var/obj/structure/region_gate/launch_complex/office = new(locate(3, 3, 1))
	orbit_check("office needs an orbit pad", findtext(office.start_refusal(null, party), "launch pad") ? 1 : 0, 1)
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(5, 5, 1))
	pad.destination = "orbit"
	pad.approved = TRUE
	orbit_check("office beside an orbit pad", isnull(office.start_refusal(null, party)) ? 1 : 0, 1)
	map.ordinal_age = 6
	orbit_check("stations from 1969", findtext(office.start_refusal(null, party), "1969") ? 1 : 0, 1)
	map.ordinal_age = 7
	office.party = party
	var/obj/structure/region_gate/launch_complex/second = new(locate(2, 6, 1))
	orbit_check("one project per party", findtext(second.start_refusal(null, party), "already has") ? 1 : 0, 1)
	qdel(second)
	orbit_check("project shows progress", findtext(office.closed_reason(), "steel 0/180") ? 1 : 0, 1)
	for (var/kind in orbit_station_requirements)
		var/list/need = orbit_station_requirements[kind]
		office.delivered[kind] = need[2]
	orbit_check("nothing left to deliver", length(office.remaining()), 0)
	office.complete(null)
	orbit_check("project complete", office.completed ? 1 : 0, 1)
	shard_group.peers["orbit"]["free_planes"] = 0
	orbit_check("full orbit refuses before launch", findtext(office.closed_reason(), "no free space") ? 1 : 0, 1)
	office.boarded = TRUE
	orbit_check("a boarded party may fly to its station", findtext(office.closed_reason(), "taken") ? 1 : 0, 0)
	orbit_check("office leads to orbit", office.destination, "orbit")
	orbit_check("office trip is the party's", office.travel_party(null), party)
	orbit_check("home from the station lands at the office", party_train_arrival_turf(list("party" = party, "from" = "orbit")) == office.loc ? 1 : 0, 1)
	orbit_check("office gated", get_recipe_node_req("/obj/structure/region_gate/launch_complex"), "orbital_flight")
	orbit_check("console gated", get_recipe_node_req("/obj/structure/orbit_console"), "orbital_flight")
	qdel(office)
	qdel(pad)
	del(map)
	map = orbit_map
	shard_group.region = "orbit"
	shard_group.kind = "ORBIT"

	map.ordinal_age = 7
	// Lots big enough for the station layout.
	probe_orbit_layout(32, 4, 4)
	var/turf/at = party_train_arrival_turf(list("party" = party, "from" = "gaia"))
	var/obj/structure/region_gate/station_hatch/hatch = orbit_station_hatch(party)
	orbit_check("first arrival founds the station", hatch && at == hatch.loc ? 1 : 0, 1)
	var/lot = orbit_lot_of(at)
	probe_project_lot = lot
	orbit_check("station lot", lot && lot != orbit_arrival_lot() ? 1 : 0, 1)
	orbit_check("lot owned by the party", orbit_station_party(lot), party)
	orbit_check("hatch leads home", hatch && hatch.home_region, "gaia")
	orbit_check("station modules", length(orbit_station_modules(lot)), 4)
	var/sealed = 0
	var/list/kinds = list()
	for (var/obj/structure/habitat_core/C in orbit_station_modules(lot))
		kinds += C.kind
		if (!C.breaches())
			sealed++
	orbit_check("station sealed", sealed, 4)
	orbit_check("1969 workshop hub, quarters and airlock", ("station" in kinds) && ("quarters" in kinds) && ("airlock" in kinds) ? 1 : 0, 1)
	var/obj/structure/habitat_core/hub = locate() in lt(lot, 16, 16)
	orbit_check("workshop hub in the middle", hub ? hub.kind : "none", "station")
	orbit_check("quarters docked east", (locate(/obj/structure/habitat_core) in lt(lot, 20, 16)) && (locate(/obj/structure/simple_door/habitat_hatch) in lt(lot, 18, 16)) ? 1 : 0, 1)
	orbit_check("bunks in the quarters", length(orbit_find_all(/obj/structure/bed/lander_bunk, lot, 18, 14, 22, 18)), 2)
	orbit_check("airlock docked south", (locate(/obj/structure/habitat_core/airlock) in lt(lot, 16, 12)) && (locate(/obj/structure/simple_door/habitat_hatch) in lt(lot, 16, 10)) ? 1 : 0, 1)
	orbit_check("life support in the hub", length(orbit_find_all(/obj/structure/life_support, lot, 15, 17, 17, 17)), 3)
	orbit_check("hub doorways clear", orbit_blocked(lt(lot, 17, 16)) || orbit_blocked(lt(lot, 16, 15)) ? 1 : 0, 0)
	orbit_check("porch truss outside the outer hatch", (locate(/obj/structure/orbit_truss) in lt(lot, 16, 9)) ? 1 : 0, 1)
	orbit_check("wings on the cross boom", (locate(/obj/structure/civ_generator/solar/wing) in lt(lot, 13, 7)) && (locate(/obj/structure/civ_generator/solar/wing) in lt(lot, 19, 7)) ? 1 : 0, 1)
	orbit_check("boom is a handhold", (locate(/obj/structure/orbit_truss) in lt(lot, 14, 7)) && (locate(/obj/structure/orbit_truss) in lt(lot, 18, 7)) ? 1 : 0, 1)
	orbit_check("thruster at the aft end of the keel", (locate(/obj/structure/orbit_thruster) in lt(lot, 16, 4)) ? 1 : 0, 1)
	var/keel_holds = 0
	for (var/y = 9, y >= 4, y--)
		var/turf/K = lt(lot, 16, y)
		if (K.orbit_hold_point(null))
			keel_holds++
	orbit_check("every keel tile is a hold point", keel_holds, 6)
	orbit_check("nothing outside is out of reach", orbit_unreachable_hardware(lot), 0)
	var/wings = 0
	for (var/obj/structure/civ_generator/solar/wing/W in world)
		if (orbit_lot_of(W) != lot)
			continue
		W.settle_generation()
		if (W.output_power == 20)
			wings++
	orbit_check("two wings cabled and generating", wings, 2)
	var/obj/structure/life_support/heater/heater = orbit_find_on(/obj/structure/life_support/heater, lot)
	orbit_check("heater on the station grid", heater && heater.has_power() ? 1 : 0, 1)
	var/obj/structure/life_support/scrubber/scrubber = orbit_find_on(/obj/structure/life_support/scrubber, lot)
	orbit_check("scrubber on the station grid", scrubber && scrubber.has_power() ? 1 : 0, 1)
	var/obj/structure/civ_generator/fuel_cell/F = orbit_find_on(/obj/structure/civ_generator/fuel_cell, lot)
	orbit_check("fuel cell fuelled and off", F ? "[F.hydrogen],[F.oxygen],[F.enabled]" : "none", "200,200,0")
	var/obj/structure/closet/crate/crate = orbit_find_on(/obj/structure/closet/crate, lot)
	orbit_check("supplies stowed", crate && (locate(/obj/item/clothing/suit/pressure_suit) in crate) && (locate(/obj/item/habitat_sealant) in crate) ? 1 : 0, 1)
	orbit_check("later members board at the hatch", party_train_arrival_turf(list("party" = party, "from" = "gaia")) == at ? 1 : 0, 1)
	orbit_check("one lot per station", length(orbit_station_lots(party)), 1)
	orbit_check("hatch trip is the party's", hatch.travel_party(null), party)
	hatch.closed_reason()
	orbit_check("hatch flies home", hatch.destination, "gaia")

	var/obj/structure/orbit_console/console = orbit_find_on(/obj/structure/orbit_console, lot)
	orbit_check("console, crate and hatch in the workshop", console && console.loc == lt(lot, 17, 15) && crate.loc == lt(lot, 15, 15) && hatch.loc == lt(lot, 16, 15) ? 1 : 0, 1)
	orbit_check("console reports the owner", console && findtext(jointext(console.status_lines(), " "), "Station of Alpha") ? 1 : 0, 1)
	var/mob/living/human/eva_tester/H = new(locate(1, at.y - 2, 1))
	H.m_intent = "stealth"
	human_mob_list |= H
	orbit_stop_drift(H)
	orbit_check("lost at the map's edge", (H in orbit_lost_drifters()) ? 1 : 0, 1)
	orbit_check("console recovers the drifter", console.recover(H) ? 1 : 0, 1)
	orbit_check("recovered aboard", istype(H.loc, /turf/floor/habitat) && get_dist(H, console) <= 1 ? 1 : 0, 1)
	orbit_check("no longer lost", (H in orbit_lost_drifters()) ? 1 : 0, 0)
	human_mob_list -= H
	qdel(H)

	while (orbit_claim_lot("filler:[length(orbit_free_lots())]"))
		continue
	orbit_check("a full orbit founds no station", isnull(orbit_station_arrival_turf(list("party" = "civ:gaia:Beta", "from" = "gaia"))) ? 1 : 0, 1)
	probe_release_fillers()

/proc/orbit_find_on(type, lot)
	for (var/atom/movable/A in world)
		if (istype(A, type) && isturf(A.loc) && orbit_lot_of(A) == lot)
			return A
	return null

// Every instance of path in lot inside the box of lot coordinates, inclusive.
/proc/orbit_find_all(path, lot, x1, y1, x2, y2)
	var/list/found = list()
	for (var/turf/T in block(lt(lot, x1, y1), lt(lot, x2, y2)))
		for (var/atom/A in T)
			if (istype(A, path))
				found += A
	return found

// TRUE when something solid stands on T.
/proc/orbit_blocked(turf/T)
	if (!T || T.density)
		return TRUE
	for (var/atom/movable/A in T)
		if (A.density)
			return TRUE
	return FALSE

// Outside hardware in lot with no hold point within reach of the tiles
// beside it, which a suited crew member could only reach by drifting.
/proc/orbit_unreachable_hardware(lot)
	. = 0
	for (var/obj/structure/O in world)
		if (!isturf(O.loc) || orbit_lot_of(O) != lot || !istype(O.loc, /turf/floor/space/orbit) || istype(O, /obj/structure/orbit_truss) || istype(O, /obj/structure/cable))
			continue
		var/reachable = FALSE
		for (var/turf/T in orange(1, O))
			if (!orbit_blocked(T) && T.orbit_handhold(null))
				reachable = TRUE
				break
		if (!reachable)
			.++

// Moon gear (lander.dm): the sortie reserve, its payload flag, lifting off
// home from a landed lander, and the lunar surface kit.
/proc/orbit_sortie_checks()
	var/obj/map_metadata/orbit_map = map
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 7
	shard_group.region = "moon"
	shard_group.kind = "BARREN"
	var/obj/structure/crewed_lander/lander = new(locate(10, 10, 1))
	var/obj/structure/crewed_lander/orbital_rocket/rocket = new(locate(12, 10, 1))
	orbit_check("lander keeps an ascent reserve", lander.ascent_propellant, 150)
	orbit_check("rocket keeps none", rocket.ascent_propellant, 0)
	lander.propellant = 300
	orbit_check("a bare load is no sortie", lander.sortie_ready() ? 1 : 0, 0)
	lander.propellant = 450
	orbit_check("a full tank is a sortie", lander.sortie_ready() ? 1 : 0, 1)
	qdel(lander)
	qdel(rocket)
	orbit_check("sortie payload", space_flight_payload_ok(list("lander" = "gaia-1-9", "landing" = list(2, 2), "surveyed" = 1, "rough" = 0, "sortie" = 1)) ? 1 : 0, 1)
	orbit_check("sortie flag is 1", space_flight_payload_ok(list("lander" = "gaia-1-9", "landing" = list(2, 2), "surveyed" = 1, "rough" = 0, "sortie" = 2)) ? 1 : 0, 0)
	orbit_check("no sortie home", space_flight_payload_ok(list("lander" = "gaia-1-9", "return" = 1, "sortie" = 1)) ? 1 : 0, 0)
	orbit_check("no sortie to orbit", space_flight_payload_ok(list("lander" = "gaia-1-9", "orbit" = 1, "sortie" = 1)) ? 1 : 0, 0)
	orbit_check("no sortie without a flight", space_flight_payload_ok(list("sortie" = 1)) ? 1 : 0, 0)

	var/obj/structure/landed_lander/L = new(locate(10, 10, 1))
	L.lander_id = "gaia-1-9"
	L.deploy()
	orbit_check("a spent lander cannot lift off", findtext(L.deorbit_refusal(null), "propellant") ? 1 : 0, 1)
	L.ascent_ready = 1
	orbit_check("a sortie lander can lift off", L.can_lift_off() ? 1 : 0, 1)
	orbit_check("lift-off refusal is not about propellant", findtext("[L.deorbit_refusal(null)]", "propellant") ? 1 : 0, 0)
	L.spend()
	orbit_check("lifted-off lander gone", QDELETED(L) && !space_landed_lander("gaia-1-9") ? 1 : 0, 1)
	orbit_check("deck back to the ground", istype(locate(10, 10, 1), /turf/floor/dirt/dust/regolith) && istype(locate(11, 11, 1), /turf/floor/dirt/dust/regolith) ? 1 : 0, 1)

	var/obj/item/lunar_kit/kit = new(locate(14, 14, 1))
	orbit_check("lunar kit flies in the hold", space_cargo_kind(kit) ? 1 : 0, 1)
	orbit_check("lunar kit gated", get_recipe_node_req("/obj/item/lunar_kit"), "crewed_flight")
	var/mob/living/human/eva_tester/H = new(locate(14, 14, 1))
	H.m_intent = "stealth"
	kit.attack_self(H)
	var/suits = 0
	var/tanks = 0
	for (var/obj/item/clothing/suit/pressure_suit/S in locate(14, 14, 1))
		suits++
	for (var/obj/item/pressure_tank/T in locate(14, 14, 1))
		tanks++
	orbit_check("lunar kit unpacks", "[QDELETED(kit) ? 1 : 0],[suits],[tanks]", "1,2,4")
	qdel(H)
	del(map)
	map = orbit_map
	shard_group.region = "orbit"
	shard_group.kind = "ORBIT"

// Module pods and docking (orbit_pods.dm): release from a kit, the footprint,
// RCS steps, rams, hard docking, party checks, folding back and re-docking.
/proc/orbit_pod_checks()
	var/party = "civ:gaia:Alpha"
	var/lot = orbit_claim_lot(orbit_station_owner(party))
	orbit_check("pod lot is the station's second", length(orbit_station_lots(party)), 2)
	var/obj/structure/habitat_core/C = habitat_unfold(lt(lot, 8, 12), "workshop")
	var/mob/living/human/eva_tester/H = new(lt(lot, 14, 12))
	H.m_intent = "stealth"
	H.party_train_party = party
	H.dir = EAST
	var/mob/living/human/eva_tester/O = new(lt(lot, 20, 20))
	O.m_intent = "stealth"
	O.party_train_party = "civ:gaia:Beta"

	orbit_check("no room near a hull", orbit_pod_blocker(lt(lot, 12, 13), null), "hull")
	orbit_check("no room at the edge", orbit_pod_blocker(probe_edge_turf(lot), null), "edge")
	var/obj/item/habitat_kit/K = new(H)
	var/obj/structure/orbit_pod/P = orbit_pod_release(K, H)
	orbit_check("kit released as a pod ahead", lxy(P), "17,12")
	orbit_check("kit used up", QDELETED(K) ? 1 : 0, 1)
	orbit_check("pod answers to the party", P.party, party)
	orbit_check("pod kind", P.name, "quarters module pod")
	orbit_check("no second pod overlapping", orbit_pod_blocker(lt(lot, 19, 12), null), "pod")
	orbit_check("outsiders cannot steer", findtext("[P.burn_refusal(O)]", "Alpha") ? 1 : 0, 1)
	orbit_check("members can steer", isnull(P.burn_refusal(H)) ? 1 : 0, 1)
	orbit_check("not lined up yet", P.dock_core() ? 1 : 0, 0)
	for (var/i in 1 to 5)
		P.move_one(WEST)
	orbit_check("steered to the docking site", lxy(P), "12,12")
	orbit_check("a whole-tile move costs nothing", P.propellant, 20)
	orbit_check("lined up with the module", P.dock_core() == C ? 1 : 0, 1)
	orbit_check("a ram stops the pod", P.move_one(WEST) ? 1 : 0, 0)
	orbit_check("a ram damages the pod", P.integrity, 75)
	orbit_check("a ram costs nothing", P.propellant, 20)
	orbit_check("a push starts a drift", isnull(P.push(16, 90, H)) && P.under_way() ? 1 : 0, 1)
	orbit_check("a push costs a unit per 16 px/s", P.propellant, 19)
	orbit_check("docking waits for the pod to stop", findtext("[P.dock_refusal(H)]", "drifting") ? 1 : 0, 1)
	orbit_check("a brake stops it", isnull(P.brake(null, H)) && !P.under_way() ? 1 : 0, 1)
	orbit_check("the brake costs propellant too", P.propellant, 18)
	orbit_check("a turn costs a unit per 45 degrees", isnull(P.face(90, H)) ? P.propellant : -1, 16)
	P.orbit_body_drift.drift_step(10)
	orbit_check("the turn ends on the asked heading", P.orbit_heading, 90)
	P.set_orbit_heading(30)
	orbit_check("docking needs the pod square", findtext("[P.dock_refusal(H)]", "square") ? 1 : 0, 1)
	P.set_orbit_heading(90)
	orbit_check("outsiders cannot dock", findtext("[P.dock_refusal(O)]", "Alpha") ? 1 : 0, 1)
	orbit_check("stand clear of the new hull", findtext("[P.dock_refusal(H)]", "hull") ? 1 : 0, 1)
	H.forceMove(lt(lot, 13, 12))
	orbit_check("ready to dock", isnull(P.dock_refusal(H)) ? 1 : 0, 1)
	var/obj/structure/habitat_core/D = P.hard_dock(H)
	orbit_check("hard dock unfolds the module", D && lxy(D) == "12,12" ? 1 : 0, 1)
	orbit_check("pod gone", QDELETED(P) ? 1 : 0, 1)
	orbit_check("shared hatch", (locate(/obj/structure/simple_door/habitat_hatch) in lt(lot, 10, 12)) ? 1 : 0, 1)
	orbit_check("both modules sealed", "[C.breaches()],[D.breaches()]", "0,0")
	var/bunks = 0
	for (var/obj/structure/bed/lander_bunk/B in range(1, D))
		bunks++
	orbit_check("a kit pod is furnished", bunks, 2)
	orbit_check("fresh air aboard", round(D.air().pressure_kpa()), 100)

	var/obj/structure/simple_door/habitat_hatch/hatch = locate() in lt(lot, 10, 12)
	hatch.density = FALSE
	orbit_check("fold refused with a hatch open", findtext("[D.fold_refusal(H)]", "hatch") ? 1 : 0, 1)
	hatch.density = TRUE
	O.forceMove(lt(lot, 11, 13))
	orbit_check("fold refused with someone else inside", findtext("[D.fold_refusal(H)]", "Everyone") ? 1 : 0, 1)
	orbit_check("outsiders cannot fold", findtext("[D.fold_refusal(O)]", "Alpha") ? 1 : 0, 1)
	O.forceMove(lt(lot, 20, 20))
	var/obj/structure/cable/wire = new(lt(lot, 13, 13))
	orbit_check("fold refused with cables inside", findtext("[D.fold_refusal(H)]", "cables") ? 1 : 0, 1)
	qdel(wire)
	var/obj/structure/bed/lander_bunk/bunk = locate() in range(1, D)
	bunk.persistence_bed_owner_ckey = "someone"
	orbit_check("fold refused while a bunk is home", findtext("[D.fold_refusal(H)]", "home") ? 1 : 0, 1)
	bunk.persistence_bed_owner_ckey = null
	orbit_check("fold allowed", isnull(D.fold_refusal(H)) ? 1 : 0, 1)
	D.air().oxygen = 500
	D.store_air()
	var/obj/structure/orbit_pod/F = D.fold(H)
	orbit_check("folded into a pod", F && lxy(F) == "12,12" ? 1 : 0, 1)
	orbit_check("folded pod carries its furniture", length(F.contents), 2)
	orbit_check("folded pod keeps its air", F.air_oxygen, 500)
	orbit_check("folded pod is the station's", F.party, party)
	orbit_check("module gone", QDELETED(D) ? 1 : 0, 1)
	orbit_check("site open to vacuum", istype(lt(lot, 12, 12), /turf/floor/space/orbit) && istype(lt(lot, 14, 12), /turf/floor/space/orbit) ? 1 : 0, 1)
	orbit_check("shared wall sealed", istype(lt(lot, 10, 12), /turf/wall/habitat_shell) && !(locate(/obj/structure/simple_door/habitat_hatch) in lt(lot, 10, 12)) ? 1 : 0, 1)
	orbit_check("old module still sealed", C.breaches(), 0)

	H.forceMove(lt(lot, 13, 12))
	orbit_check("folded pod docks again", isnull(F.dock_refusal(H)) ? 1 : 0, 1)
	var/obj/structure/habitat_core/E = F.hard_dock(H)
	bunks = 0
	for (var/obj/structure/bed/lander_bunk/B in range(1, E))
		bunks++
	orbit_check("re-docked without new furniture", bunks, 2)
	orbit_check("re-docked with its air", E.air().oxygen, 500)
	orbit_check("re-docked sealed", E.breaches(), 0)

	var/obj/structure/orbit_console/console = new(lt(lot, 8, 13))
	H.forceMove(lt(lot, 20, 6))
	H.dir = WEST
	var/obj/item/habitat_kit/K2 = new(H)
	var/obj/structure/orbit_pod/P2 = orbit_pod_release(K2, H)
	orbit_check("second pod released", P2 ? 1 : 0, 1)
	orbit_check("console steers member pods", length(console.steerable_pods(H)), 1)
	orbit_check("console steers none for outsiders", length(console.steerable_pods(O)), 0)
	var/obj/structure/smart_hub/steward/pod_steward = new(lt(lot, 8, 12))
	orbit_check("the station steward steers member pods", length(pod_steward.station_pods(H)), 1)
	orbit_check("the station steward steers none for outsiders", length(pod_steward.station_pods(O)), 0)
	orbit_check("the station steward never steers by voice", findtext(pod_steward.station_command(H, SMART_RESIDENT, list("steer", "pod"), "steer pod", FALSE), "button press") ? 1 : 0, 1)
	qdel(pod_steward)

	// Magboots: clamp on and fly by key; never step off the last handhold.
	orbit_check("no clamping on without magboots", findtext("[P2.clamp_refusal(H)]", "magboots") ? 1 : 0, 1)
	var/obj/item/clothing/shoes/magboots/boots = new(H)
	boots.magpulse = TRUE
	H.shoes = boots
	orbit_check("magboots clamp onto the hull", P2.clamp_on(H) && H.buckled == P2 && H.loc == P2.loc ? 1 : 0, 1)
	P2.relaymove(H, NORTH)
	orbit_check("forward pushes the pod ahead", P2.under_way() && P2.orbit_body_drift.vel_y > 0 ? 1 : 0, 1)
	P2.last_key = -1000
	P2.relaymove(H, SOUTH)
	orbit_check("back brakes", P2.under_way() ? 0 : 1, 1)
	P2.last_key = -1000
	P2.relaymove(H, EAST)
	P2.orbit_body_drift.drift_step(2)
	orbit_check("right turns it", P2.orbit_heading, 15)
	P2.last_key = -1000
	orbit_check("ctrl and right strafes instead of turning", P2.rider_face(H, EAST) && P2.orbit_heading == 15 && P2.orbit_body_drift.vel_x > 0 && P2.orbit_body_drift.vel_y < 0 ? 1 : 0, 1)
	P2.last_key = -1000
	orbit_check("up keeps its facing meaning", P2.rider_face(H, NORTH) ? 1 : 0, 0)
	P2.orbit_body_drift.stop_dead()
	P2.push(32, 270, H)
	P2.orbit_body_drift.drift_step(0.25)
	orbit_check("the rider drifts with the pod", H.loc == P2.loc && H.step_x == P2.step_x && P2.step_x < 0 ? 1 : 0, 1)
	P2.orbit_body_drift.stop_dead()
	P2.unbuckle_mob()
	orbit_check("letting go frees the rider", !H.buckled && !(H in P2.orbit_body_drift.carried) ? 1 : 0, 1)
	var/turf/floor/space/orbit/rim = locate(P2.x + 3, P2.y, P2.z)
	H.forceMove(rim)
	orbit_check("the pod hull is a handhold", locate(P2.x + 2, P2.y + 2, P2.z).orbit_hold_point(H) ? 1 : 0, 1)
	orbit_check("magboots refuse a step off every handhold", !rim.Exit(H, locate(P2.x + 4, P2.y, P2.z)) && !orbit_drifters[H] ? 1 : 0, 1)
	orbit_check("but walk along the hull", rim.Exit(H, locate(P2.x + 3, P2.y + 1, P2.z)) ? 1 : 0, 1)
	boots.magpulse = FALSE
	orbit_check("without the mag-pulse a step off is allowed", rim.Exit(H, locate(P2.x + 4, P2.y, P2.z)) ? 1 : 0, 1)
	qdel(H)
	qdel(O)

// Decks (orbit_decks.dm): node modules, deck hatches, building a deck above,
// shared air through open hatches, refusals and power risers.
/proc/orbit_deck_checks()
	var/party = "civ:gaia:Alpha"
	var/lot = orbit_claim_lot(orbit_station_owner(party))
	probe_deck_lot = lot
	orbit_check("deck station lot is the station's third", length(orbit_station_lots(party)), 3)
	var/obj/structure/habitat_core/node/N = habitat_unfold(lt(lot, 12, 12), "node", /obj/structure/habitat_core/node)
	var/obj/structure/deck_hatch/hatch = N.deck_hatch()
	orbit_check("node has a deck hatch", hatch ? lxy(hatch) : "none", "13,11")
	orbit_check("node sealed with the hatch shut", N.breaches(), 0)
	var/mob/living/human/eva_tester/H = new(lt(lot, 12, 13))
	H.m_intent = "stealth"
	H.party_train_party = party
	var/mob/living/human/eva_tester/O = new(lt(lot, 11, 13))
	O.m_intent = "stealth"
	O.party_train_party = "civ:gaia:Beta"
	orbit_check("a deck needs the hatch open", findtext("[orbit_deck_refusal(hatch, "up", H)]", "Open") ? 1 : 0, 1)
	hatch.open = TRUE
	orbit_check("an open hatch to nothing is a breach", N.breaches(), 1)
	orbit_check("outsiders cannot build decks", findtext("[orbit_deck_refusal(hatch, "up", O)]", "Alpha") ? 1 : 0, 1)
	orbit_check("members can build a deck", isnull(orbit_deck_refusal(hatch, "up", H)) ? 1 : 0, 1)
	O.forceMove(lt(lot, 20, 20))
	var/obj/structure/habitat_core/node/U = orbit_add_deck(hatch, "up")
	orbit_check("the new deck's node stands over the node, a storey up", U ? "[lxy(U)]|[U.z]|[U.storey_fitting]" : "none", "12,12|1|1")
	orbit_check("its floor and hull are pieces of that storey", (habitat_storey_floor_at(lt(lot, 11, 12), 1) && habitat_storey_wall_at(lt(lot, 10, 12), 1)) ? 1 : 0, 1)
	orbit_check("the main deck under it is untouched", (istype(lt(lot, 11, 12), /turf/floor/habitat) && istype(lt(lot, 10, 12), /turf/wall/habitat_shell)) ? 1 : 0, 1)
	orbit_check("the deck is the station's lot still", orbit_station_party(U), party)
	var/obj/structure/deck_hatch/upper = U.deck_hatch()
	orbit_check("hatches pair through the shaft", upper && hatch.partner("up") == upper && upper.partner("down") == hatch && upper.storey_fitting == 1 ? 1 : 0, 1)
	orbit_check("a hatch shut above seals the shaft", "[N.breaches()],[U.breaches()]", "0,0")
	orbit_check("climbing needs both hatches open", findtext("[hatch.climb(H, "up")]", "both") ? 1 : 0, 1)
	var/datum/habitat_ledger/below = N.air()
	below.oxygen = 0
	N.store_air()
	N.step_air(2, 0)
	orbit_check("no mixing through a shut hatch", round(N.air().oxygen), 0)
	upper.open = TRUE
	orbit_check("open shaft joins the nodes", (U in N.deck_neighbours()) ? 1 : 0, 1)
	N.step_air(2, 0)
	orbit_check("air mixes between decks", N.air().oxygen > 50 ? 1 : 0, 1)
	orbit_check("both decks sealed", "[N.breaches()],[U.breaches()]", "0,0")
	// Through the shaft: up onto the deck's floor at the hatch, and back.
	orbit_check("up through the shaft", H.orbit_deck_move(1, get_turf(upper)) && storey_of(H) == 1 && H.loc == get_turf(upper) && habitat_core_of(H) == U ? 1 : 0, 1)
	orbit_check("the node below counts only its own deck", (H in N.breathers_list()) ? 1 : 0, 0)
	orbit_check("down through the shaft", H.orbit_deck_move(0, get_turf(hatch)) && storey_of(H) == 0 && habitat_core_of(H) == N ? 1 : 0, 1)
	// Someone lying down, pulled, comes up and down the shaft too, as up a ladder.
	var/mob/living/human/eva_tester/hurt = new(lt(lot, 13, 12))
	hurt.lying = TRUE
	H.forceMove(get_turf(hatch))
	H.pulling = hurt
	hurt.pulledby = H
	orbit_check("the one pulled comes up the shaft", H.orbit_deck_move(1, get_turf(upper), TRUE) && storey_of(hurt) == 1 && hurt.loc == H.loc && H.pulling == hurt && hurt.pulledby == H ? 1 : 0, 1)
	orbit_check("and back down", H.orbit_deck_move(0, get_turf(hatch), TRUE) && storey_of(hurt) == 0 && H.pulling == hurt ? 1 : 0, 1)
	H.orbit_deck_move(1, get_turf(upper))
	orbit_check("moved any other way they let go", storey_of(hurt) == 0 && !H.pulling ? 1 : 0, 1)
	H.orbit_deck_move(0, get_turf(hatch))
	qdel(hurt)
	orbit_check("one deck each way", findtext("[orbit_deck_refusal(hatch, "up", H)]", "already") ? 1 : 0, 1)
	orbit_check("a deck may go down too", isnull(orbit_deck_refusal(hatch, "down", H)) ? 1 : 0, 1)
	orbit_check("decks stop three up", findtext("[orbit_deck_refusal_at(lt(lot, 12, 12), 4, "node", H)]", "at most 3") ? 1 : 0, 1)
	orbit_check("a deck module needs a module under it", findtext("[orbit_deck_refusal_at(lt(lot, 16, 12), 1, "quarters", H)]", "right over") ? 1 : 0, 1)
	var/obj/structure/habitat_core/quarters = habitat_unfold(lt(lot, 16, 12), "quarters")
	orbit_check("airlocks stay on the main deck", findtext("[orbit_deck_refusal_at(lt(lot, 16, 12), 1, "airlock", H)]", "main deck") ? 1 : 0, 1)
	// A kit unfolded up on the deck docks beside its module, over the quarters below.
	H.orbit_deck_move(1, get_turf(upper))
	var/turf/site = orbit_deck_site(get_turf(H), 1)
	orbit_check("a kit on the deck docks beside its module", site ? lxy(site) : "none", "16,12")
	orbit_check("and may unfold there", isnull(orbit_deck_refusal_at(site, 1, "storage", H)) ? 1 : 0, 1)
	var/obj/structure/habitat_core/Q = orbit_deck_unfold(site, 1, "storage")
	orbit_check("the deck module docks with a hatch on its storey", (Q && habitat_storey_hatch_at(lt(lot, 14, 12), 1)) ? 1 : 0, 1)
	orbit_check("both deck modules sealed", "[U.breaches()],[Q.breaches()]", "0,0")
	var/crates = 0
	for (var/obj/structure/closet/crate/crate in range(1, Q))
		if (storey_of(crate) == 1)
			crates++
	orbit_check("its furniture stands on its storey", crates, 2)
	orbit_check("the module under the deck will not fold", findtext("[quarters.fold_refusal(H)]", "stands on this one") ? 1 : 0, 1)
	orbit_check("nor the node under the shaft", findtext("[N.fold_refusal(H)]", "stands on this one") ? 1 : 0, 1)
	H.forceMove(lt(lot, 16, 13))
	H.orbit_deck_move(1, lt(lot, 16, 13))
	orbit_check("a deck module folds", isnull(Q.fold_refusal(H)) ? 1 : 0, 1)
	var/obj/item/habitat_kit/packed = Q.deck_fold(H)
	orbit_check("back into its kit, its crates packed inside", packed ? "[packed.kind]|[packed.packed]|[length(packed.contents)]" : "none", "storage|1|2")
	orbit_check("its floor is gone and its neighbour's wall closes the gap", (!habitat_storey_floor_at(lt(lot, 16, 12), 1) && habitat_storey_wall_at(lt(lot, 14, 12), 1) && !habitat_storey_hatch_at(lt(lot, 14, 12), 1)) ? 1 : 0, 1)
	orbit_check("the deck it joined is sealed", U.breaches(), 0)
	orbit_check("whoever folded it steps down to the deck below", "[storey_of(H)]|[habitat_core_of(H) == quarters ? 1 : 0]", "0|1")
	qdel(packed)
	// The module under a deck module blown apart: the deck module breaks loose next tick.
	var/obj/structure/habitat_core/loose = orbit_deck_unfold(lt(lot, 16, 12), 1, "storage")
	var/mob/living/human/eva_tester/aboard = new(lt(lot, 17, 12))
	aboard.orbit_deck_move(1, lt(lot, 17, 12))
	orbit_check("someone stands on the deck module", (loose && storey_of(aboard) == 1) ? 1 : 0, 1)
	qdel(quarters)
	orbit_check("it hangs on until the next tick", (orbit_deck_core_on(lt(lot, 16, 12), 1) == loose) ? 1 : 0, 1)
	orbit_deck_support_check(lt(lot, 16, 12), 1)
	var/obj/item/habitat_kit/fallen = locate() in lt(lot, 16, 12)
	orbit_check("then breaks loose and folds into its kit on the main deck", (QDELETED(loose) && fallen && fallen.kind == "storage" && !storey_of(fallen)) ? 1 : 0, 1)
	orbit_check("whoever stood on it drops to the main deck", storey_of(aboard), 0)
	orbit_check("its floor is gone", habitat_storey_floor_at(lt(lot, 16, 12), 1) ? 1 : 0, 0)
	qdel(fallen)
	qdel(aboard)
	var/obj/structure/orbit_console/console = new(lt(lot, 11, 12))
	orbit_check("console reports every deck", findtext(jointext(console.status_lines(), " "), "Node module (deck +1)") ? 1 : 0, 1)
	var/obj/item/connector/riser/R1 = new(lt(lot, 11, 13))
	var/obj/item/connector/riser/R2 = new(lt(lot, 11, 13))
	R2.loft_item_put_up(1)
	R1.anchored = TRUE
	R2.anchored = TRUE
	orbit_check("risers carry power between decks", (R2 in R1.riser_partners()) ? 1 : 0, 1)
	orbit_check("node kit gated", get_recipe_node_req("/obj/item/habitat_kit/node"), "orbital_flight")
	hatch.open = FALSE
	upper.open = FALSE
	qdel(H)
	qdel(O)

// Upkeep (orbit_upkeep.dm): orbit decay by band, drag heating, the floor and
// ceiling, the hazard clock hook, the reboost thruster and the console.
/proc/orbit_upkeep_checks()
	var/party = "civ:gaia:Alpha"
	orbit_check("stations listed", ("[party]" in orbit_station_parties()) ? 1 : 0, 1)
	var/obj/structure/orbit_thruster/starter = orbit_find_on(/obj/structure/orbit_thruster, probe_project_lot)
	orbit_check("starter station has a fuelled thruster", starter ? starter.propellant : 0, 60)
	orbit_set_station_altitude(party, 400)
	orbit_upkeep_step(600, FALSE)
	orbit_check("orbit decays with play", round(orbit_station_altitude(party), 0.01), 395.02)
	orbit_check("high orbit band", orbit_altitude_band(orbit_station_altitude(party)), "high")
	barren_hazards_step(60, FALSE)
	orbit_check("hazard clock drives decay", round(orbit_station_altitude(party), 0.01), 394.52)
	var/obj/structure/habitat_core/node/N = locate() in lt(probe_deck_lot, 12, 12)
	orbit_set_station_altitude(party, 260)
	var/before = N.air().temperature
	orbit_upkeep_step(60, FALSE)
	orbit_check("no drag heat in low orbit", N.air().temperature - before, 0)
	orbit_set_station_altitude(party, 250.2)
	orbit_upkeep_step(60, FALSE)
	orbit_check("drag band", orbit_altitude_band(orbit_station_altitude(party)), "drag")
	orbit_check("drag heats the station", round(N.air().temperature - before, 0.01), 3)
	orbit_set_station_altitude(party, 190)
	before = N.air().temperature
	orbit_upkeep_step(10, FALSE)
	orbit_check("skimming heats hard", round(N.air().temperature - before, 0.01), 2)
	orbit_set_station_altitude(party, 151)
	orbit_upkeep_step(1000, FALSE)
	orbit_check("orbit floor", orbit_station_altitude(party), 150)
	orbit_set_station_altitude(party, 999)
	orbit_check("orbit ceiling", orbit_station_altitude(party), 420)

	var/mob/living/human/eva_tester/H = new(lt(probe_deck_lot, 20, 21))
	H.m_intent = "stealth"
	H.party_train_party = party
	var/mob/living/human/eva_tester/O = new(lt(probe_deck_lot, 21, 21))
	O.m_intent = "stealth"
	O.party_train_party = "civ:gaia:Beta"
	var/obj/structure/orbit_thruster/T = new(lt(probe_deck_lot, 20, 20))
	orbit_set_station_altitude(party, 300)
	orbit_check("thruster needs propellant", findtext("[T.reboost_refusal(H)]", "propellant") ? 1 : 0, 1)
	T.propellant = 40
	orbit_check("outsiders cannot reboost", findtext("[T.reboost_refusal(O)]", "Alpha") ? 1 : 0, 1)
	orbit_check("members can reboost", isnull(T.reboost_refusal(H)) ? 1 : 0, 1)
	orbit_set_attitude(party, 0, 0) // pods knocked it earlier (orbit_attitude.dm)
	orbit_check("reboost climbs", T.reboost(), 320)
	orbit_check("reboost burns propellant", T.propellant, 20)
	orbit_set_station_altitude(party, 415)
	orbit_check("reboost stops at the ceiling", T.reboost(), 420)
	T.propellant = 40
	orbit_check("no reboost above the ceiling", findtext("[T.reboost_refusal(H)]", "high") ? 1 : 0, 1)
	var/obj/structure/orbit_console/console = new(lt(probe_deck_lot, 22, 22))
	orbit_set_station_altitude(party, 240)
	orbit_check("console shows altitude and drag", findtext(jointext(console.status_lines(), " "), "Altitude 240 km, in drag") ? 1 : 0, 1)
	orbit_check("thruster gated", get_recipe_node_req("/obj/structure/orbit_thruster"), "orbital_flight")
	qdel(H)
	qdel(O)

// A gyroscope that counts as spun up, so the probe needs no cable grid.
/obj/structure/orbit_gyroscope/probe_spun/spinning()
	return TRUE

// Attitude hold (orbit_attitude.dm): turning with the hold off, the badly-off
// line, sun and reboost shares, RCS jets and gyroscopes, knocks, the steward.
/proc/orbit_attitude_checks()
	var/party = "civ:gaia:Alpha"
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	R.sunlit = 1
	orbit_set_attitude(party, 0, 0)
	orbit_set_attitude_hold(party, FALSE)
	orbit_check("a steady station keeps nothing in the registry", "[orbit_attitude_error(party)]|[orbit_attitude_rate(party)]|[orbit_attitude_bad(party) ? 1 : 0]|[isnull(R.attitude_error[party]) ? 1 : 0]", "0|0|0|1")
	orbit_set_attitude(party, 0, 12)
	orbit_upkeep_step(2, FALSE)
	orbit_check("with nothing holding it the spin bleeds off by itself", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "0.4|10")
	orbit_upkeep_step(12, FALSE)
	orbit_check("and it ends turned off its facing but steady", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "2.4|0")
	orbit_set_attitude(party, 18, 0)
	orbit_check("past 15 degrees off it is badly off", orbit_attitude_bad(party) ? 1 : 0, 1)
	orbit_check("but a station with nothing fitted keeps its berths open", isnull(orbit_attitude_docking_refusal(party)) ? 1 : 0, 1)
	var/obj/structure/orbit_rcs_jets/J = new(lt(probe_deck_lot, 19, 20))
	orbit_check("with gear fitted, being badly off turns docking away", findtext("[orbit_attitude_docking_refusal(party)]", "18 degrees off its facing") ? 1 : 0, 1)
	orbit_check("a fast spin alone is badly off too", "[orbit_set_attitude(party, 2, 12) && orbit_attitude_bad(party) ? 1 : 0]", "1")
	orbit_set_attitude(party, 18, 0)
	var/obj/structure/civ_generator/solar/wing/W = new(lt(probe_deck_lot, 7, 7))
	var/obj/structure/civ_generator/solar/wing/tracking/TW = new(lt(probe_deck_lot, 7, 8))
	orbit_check("a fixed wing loses the sun with the error, a tracking array keeps it", "[round(W.rated_output(), 0.01)]|[TW.rated_output()]", "19.02|35")
	orbit_set_attitude(party, 60, 0)
	orbit_check("a tracking array loses it past 45 degrees", "[round(TW.rated_output(), 0.01)]", "33.81")
	orbit_set_attitude(party, 18, 0)
	orbit_check("a reboost climbs less off its facing", "[round(orbit_attitude_boost_share(party) * 20, 0.01)]", "19.02")
	qdel(W)
	qdel(TW)

	orbit_set_attitude_hold(party, TRUE)
	orbit_set_attitude(party, 18, 6)
	orbit_upkeep_step(1, FALSE)
	orbit_check("empty jets hold nothing, so it settles by itself", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "18.1|5")
	J.propellant = 10
	orbit_set_attitude(party, 18, 6)
	orbit_upkeep_step(1, FALSE)
	orbit_check("jets kill the spin and turn back, burning propellant", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]|[round(J.propellant, 0.1)]|[J.icon_state]", "16.1|0|9.2|rcs_jets_firing")
	orbit_upkeep_step(10, FALSE)
	orbit_check("and bring it back to its facing", "[orbit_attitude_error(party)]|[orbit_attitude_rate(party)]|[orbit_attitude_bad(party) ? 1 : 0]|[round(J.propellant, 0.1)]", "0|0|0|7.6")
	J.propellant = 0

	var/obj/structure/orbit_gyroscope/G = new(lt(probe_deck_lot, 19, 19))
	orbit_set_attitude(party, 10, 12)
	orbit_upkeep_step(1, FALSE)
	orbit_check("an unpowered gyroscope does nothing, so it settles by itself", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "10.2|11")
	qdel(G)
	var/obj/structure/orbit_gyroscope/probe_spun/GS = new(lt(probe_deck_lot, 19, 19))
	orbit_set_attitude(party, 10, 12)
	orbit_upkeep_step(1, FALSE)
	orbit_check("a spun-up gyroscope damps and turns back for free", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "9.7|6")
	orbit_set_attitude_hold(party, FALSE)
	orbit_upkeep_step(1, FALSE)
	orbit_check("with the hold off the gear stands idle", "[round(orbit_attitude_error(party), 0.1)]|[round(orbit_attitude_rate(party), 0.1)]", "9.8|5")
	orbit_check("a knock sets it turning faster or slower by its size", abs(orbit_attitude_knock(party, 8, "the probe") - 5), 8)

	var/mob/living/human/eva_tester/H = new(lt(probe_deck_lot, 20, 21))
	H.m_intent = "stealth"
	H.party_train_party = party
	var/obj/structure/smart_hub/steward/S = new(lt(probe_deck_lot, 8, 12))
	orbit_set_attitude(party, 20, 0)
	orbit_check("the steward reports the attitude by voice", findtext("[S.station_command(H, SMART_RESIDENT, list("attitude"), "attitude", FALSE)]", "20 degrees off its facing") ? 1 : 0, 1)
	orbit_check("but never switches the hold by voice", findtext("[S.station_command(H, SMART_RESIDENT, list("attitude", "hold", "on"), "attitude hold on", FALSE)]", "steward console") ? 1 : 0, 1)
	orbit_check("and warns when it is badly off", findtext("[S.station_issues()["attitude"]]", "20 degrees off its facing with the attitude hold off") ? 1 : 0, 1)
	orbit_check("RCS jets gated", get_recipe_node_req("/obj/structure/orbit_rcs_jets"), "orbital_flight")
	orbit_check("gyroscope gated", get_recipe_node_req("/obj/structure/orbit_gyroscope"), "orbital_flight")
	orbit_set_attitude(party, 0, 0)
	orbit_set_attitude_hold(party, TRUE)
	qdel(S)
	qdel(H)
	qdel(J)
	qdel(GS)

// A transform as text, to two places.
/proc/orbit_sky_matrix_text(matrix/M)
	return "[round(M.a, 0.01)],[round(M.b, 0.01)],[round(M.c, 0.01)],[round(M.d, 0.01)],[round(M.e, 0.01)],[round(M.f, 0.01)]"

/proc/orbit_sky_ref_text(mob/M)
	var/list/ref = orbit_sky_reference(M)
	return ref ? "[ref["mode"]]|[ref["heading"]]|[isnull(ref["drift"]) ? "none" : ref["drift"]]" : "none"

/// Returns how many tiles within reach tiles past the edges of the plane none of images covers from the edge turf nearest that tile (which is in any view that shows the tile).
/proc/orbit_sky_edge_uncovered(list/images, reach)
	. = 0
	var/list/by_turf = list()
	for (var/image/I in images)
		var/turf/T = I.loc
		var/key = "[T.x],[T.y]"
		if (!by_turf[key])
			by_turf[key] = list()
		by_turf[key] += I
	for (var/x in (1 - reach) to (world.maxx + reach))
		for (var/y in (1 - reach) to (world.maxy + reach))
			if (x >= 1 && x <= world.maxx && y >= 1 && y <= world.maxy)
				continue
			var/tx = clamp(x, 1, world.maxx)
			var/ty = clamp(y, 1, world.maxy)
			var/found = FALSE
			for (var/image/I in by_turf["[tx],[ty]"])
				var/matrix/M = I.transform
				// The middle of the black, in tiles from the turf, and half its size.
				if (abs(x - tx - M.c / 32) <= M.a / 2 && abs(y - ty - M.f / 32) <= M.e / 2)
					found = TRUE
					break
			if (!found)
				.++

// The turning sky (orbit_sky.dm): what a player's sky turns by in open space,
// on a station and clamped to a pod, the compass hands, the size of the sky,
// and the sky going away off the orbit world.
/proc/orbit_sky_checks()
	var/party = "civ:gaia:Alpha"
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	var/was_sunlit = R.sunlit
	var/mob/living/human/eva_tester/H = new(locate(20, 20, 1))
	H.m_intent = "stealth"
	H.party_train_party = party
	orbit_check("in open space the sky stands square", orbit_sky_ref_text(H), "eva|0|none")
	// No border: the client adds one for a large icon that reaches past the view counting whole tiles only, and a
	// map with a border is stretched smaller into the pane (seen in Dream Seeker: 21x15 drawn as part of 25x22).
	orbit_check("the old sky placing made a border of 4 by 7 tiles", "[jointext(orbit_sky_spill("CENTER:-224,CENTER:-224", 480, 480, "21x15"), ",")]|[jointext(orbit_sky_spill("CENTER:-224,CENTER:-224", 480, 480, "15x15"), ",")]", "4,7|7,7")
	var/sky_borders = 0
	for (var/sky_type in list(/obj/screen/orbit_sky/stars, /obj/screen/orbit_sky/limb, /obj/screen/orbit_sky/sun, /obj/screen/orbit_compass, /obj/screen/orbit_compass/drift, /obj/screen/orbit_compass/needle))
		var/obj/screen/part = new sky_type()
		var/list/part_px = part.hud_icon_px()
		for (var/sky_view in list("21x15", "15x15", "27x27", "23x23", "20x16", "35x29"))
			var/list/spill = orbit_sky_spill(part.screen_loc, part_px[1], part_px[2], sky_view)
			sky_borders += spill[1] + spill[2]
			// Moved in for a grown view, it makes none either.
			spill = orbit_sky_spill(orbit_map_turn_loc_shift(part.screen_loc, 96, 192), part_px[1], part_px[2], "27x27")
			sky_borders += spill[1] + spill[2]
		qdel(part)
	orbit_check("no part of the sky or compass makes a border, in any view or moved in", sky_borders, 0)
	orbit_check("border sums: tile numbers, edge words and plain tiles", "[jointext(orbit_sky_spill("CENTER-7,CENTER-7", 480, 480, "21x15"), ",")]|[jointext(orbit_sky_spill("EAST,NORTH-1:-6", 64, 64, "21x15"), ",")]|[jointext(orbit_sky_spill("20:5,15", 96, 32, "21x15"), ",")]|[jointext(orbit_sky_spill("WEST:300,SOUTH+2", 32, 32, "21x15"), ",")]", "0,0|1,0|1,0|0,0")
	H.forceMove(lt(probe_deck_lot, 20, 21))
	orbit_set_attitude(party, 18.4, 0)
	orbit_check("on a station the sky turns by its attitude error", orbit_sky_ref_text(H), "station|18|none")
	orbit_set_attitude(party, -20, 0)
	orbit_check("an error the other way round is a heading too", orbit_sky_ref_text(H), "station|340|none")
	orbit_set_attitude(party, 0, 0)
	orbit_check("a station on its facing has a square sky and still a compass", orbit_sky_ref_text(H), "station|0|none")

	H.forceMove(locate(20, 20, 1))
	var/obj/structure/orbit_pod/P = new(locate(20, 20, 1))
	var/obj/item/clothing/shoes/magboots/boots = new(H)
	boots.magpulse = TRUE
	H.shoes = boots
	P.set_orbit_heading(30)
	orbit_check("beside a pod the sky is still square", orbit_sky_ref_text(H), "eva|0|none")
	orbit_check("clamped to a pod the sky turns by the pod's heading", "[P.clamp_on(H) ? 1 : 0]|[orbit_sky_ref_text(H)]", "1|pod|30|none")
	var/datum/vehicle_offset/drift/D = P.drift_body()
	D.vel_x = 16
	D.vel_y = 0
	orbit_check("a pod drifting east shows its drift at 90", orbit_sky_ref_text(H), "pod|30|90")
	D.vel_x = -8
	D.vel_y = -8
	orbit_check("and south-west at 225", orbit_sky_ref_text(H), "pod|30|225")
	D.vel_x = 0.5
	D.vel_y = 0
	orbit_check("a crawl shows no drift", orbit_sky_ref_text(H), "pod|30|none")
	D.vel_x = 16

	orbit_check("the sky covers the view at any turn in whole steps", "[orbit_sky_scale("21x15")]|[orbit_sky_scale("15x15")]|[orbit_sky_scale(7)]|[orbit_sky_scale("35x25")]", "2|2|2|3")
	orbit_check("the stars turn against the heading", orbit_sky_matrix_text(orbit_sky_stars_matrix(90, 2)), "0,-2,0,2,0,0")
	orbit_check("the sun is carried round the middle of the view", orbit_sky_matrix_text(orbit_sky_sun_matrix(90, 672, 480)), "0,-1,-130,1,0,161")
	orbit_check("the limb keeps its height when square", orbit_sky_matrix_text(orbit_sky_limb_matrix(0, 2, 480)), "2,0,0,0,2,36")
	orbit_check("the world below turns with the stars", orbit_sky_matrix_text(orbit_sky_limb_matrix(90, 2, 480)), "0,-2,-36,2,0,0")
	orbit_check("a compass hand points at its heading", orbit_sky_matrix_text(orbit_sky_hand_matrix(90)), "0,1,0,-1,0,0")
	// Far-off asteroids (orbit_sky_rocks.dm).
	var/obj/screen/orbit_sky/rocks/rock_holder = new
	var/rocks_in = TRUE
	for (var/obj/screen/orbit_sky_rock/one_rock in rock_holder.bodies)
		var/obj/screen/orbit_sky_rock_body/spinner = one_rock.body
		if (!(one_rock in rock_holder.vis_contents) || !spinner || !(spinner in one_rock.vis_contents) || one_rock.icon || spinner.spin_time < 80 || spinner.spin_time > 600 || spinner.scale < 1.2 || spinner.scale > 3 || one_rock.mouse_opacity || spinner.mouse_opacity || one_rock.plane != PARALLAX_PLANE || spinner.plane != PARALLAX_PLANE || !(spinner.vis_flags & VIS_INHERIT_PLANE))
			rocks_in = FALSE
	orbit_check("a sky has three to six far-off rocks, each a mover carrying a body that spins at its own speed, on the sky's masked plane and never in the way of a click", "[rock_holder.bodies.len >= 3 && rock_holder.bodies.len <= 6 ? 1 : 0]|[rocks_in ? 1 : 0]|[rock_holder.mouse_opacity]", "1|1|0")
	orbit_check("the rocks turn against the heading with the stars", orbit_sky_matrix_text(orbit_sky_rocks_matrix(90)), "0,-1,0,1,0,0")
	orbit_check("the rock holder draws its rocks as one picture, so its turn reaches them", "[(rock_holder.appearance_flags & KEEP_TOGETHER) ? 1 : 0]", "1")
	var/started = rock_holder.drift_on(672, 480)
	var/again = rock_holder.drift_on(672, 480)
	var/obj/screen/orbit_sky_rock/first_rock = rock_holder.bodies[1]
	first_rock.next_cross = 0
	var/one_more = rock_holder.drift_on(672, 480)
	var/relaid = rock_holder.drift_on(1120, 800)
	orbit_check("all set off at once; only a rock whose crossing is done sets off again; a new view lays them all out", "[started == rock_holder.bodies.len ? 1 : 0]|[again]|[one_more]|[relaid == rock_holder.bodies.len ? 1 : 0]", "1|0|1|1")
	var/out_of_sight = TRUE
	for (var/n in 1 to 20)
		var/took = first_rock.cross(672, 480)
		if (took < 150 || took > 600 || first_rock.next_cross < world.time + took)
			out_of_sight = FALSE
	orbit_check("a crossing takes fifteen seconds to a minute", out_of_sight ? "yes" : "no", "yes")
	var/datum/orbit_sky/rock_sky = new(null)
	orbit_check("the rocks are part of the sky", (rock_sky.rocks in rock_sky.sky_parts()) ? "yes" : "no", "yes")
	qdel(rock_sky)
	qdel(rock_holder)

	// Coverage (seen in Dream Seeker, 2026-12-07: parts of the pane black): the stars, the limb and the body under it reach every edge of the view at any turn.
	var/list/bare = list()
	for (var/cover_view in list("21x15", "15x15"))
		for (var/cover_heading in list(0, 45, 90))
			bare += orbit_sky_bare(cover_view, cover_heading)
	orbit_check("the sky covers the 21x15 and 15x15 views at 0, 45 and 90 degrees", jointext(bare, "|"), "0|0|0|0|0|0")
	var/bare_any = 0
	var/bare_limb_only = 0
	for (var/cover_heading in 0 to 359)
		for (var/cover_view in list("21x15", "15x15", "35x25", "29x29", "25x25"))
			bare_any += orbit_sky_bare(cover_view, cover_heading)
		bare_limb_only += orbit_sky_bare("35x25", cover_heading, FALSE)
	orbit_check("and every view at every heading, which the limb's sprite alone did not for a wide one", "[bare_any]|[bare_limb_only > 0 ? 1 : 0]", "0|1")
	orbit_check("a point beside the world below or past the stars is not covered", "[orbit_sky_covers("21x15", 0, 0, 0) ? 1 : 0]|[orbit_sky_covers("21x15", 0, 500, 0) ? 1 : 0]|[orbit_sky_covers("21x15", 0, 0, -450) ? 1 : 0]|[orbit_sky_covers("21x15", 0, 0, -450, FALSE) ? 1 : 0]", "1|0|1|0")
	var/obj/screen/orbit_sky/limb/world_below = new()
	var/obj/screen/orbit_sky/body/world_body = new()
	orbit_check("the world's body is its own sprite (an underlay's offset is not turned with it), under the limb, and adds no border", "[world_below.underlays.len]|[world_body.icon_state]|[world_body.layer < world_below.layer ? 1 : 0]|[("body" in icon_states(world_body.icon)) ? 1 : 0]|[world_body.screen_loc]", "0|body|1|1|CENTER-7,CENTER-7")
	qdel(world_below)
	qdel(world_body)
	orbit_check("the body is placed one sprite under the limb, scaled and turned with it", "[orbit_sky_matrix_text(orbit_sky_body_matrix(0, 2, 480))]|[orbit_sky_matrix_text(orbit_sky_body_matrix(90, 2, 480))]", "2,0,0,0,2,-924|0,-2,924,2,0,0")
	// Past the edge of a plane there are no turfs to mask the sky to: images on the edge turfs carry the vacuum on.
	var/list/edge_counts = list()
	for (var/turf/edge_turf in list(locate(1, 1, 1), locate(world.maxx, world.maxy, 1), locate(5, 1, 1), locate(world.maxx, 6, 1), locate(5, 6, 1)))
		edge_counts += length(orbit_sky_edge_sides(edge_turf))
	orbit_check("a corner turf carries vacuum three ways, an edge turf one, an inner turf none", jointext(edge_counts, "|"), "3|3|1|1|0")
	orbit_check("east of an edge turf: a tile wide, forty out; a corner: forty each way", "[orbit_sky_matrix_text(orbit_sky_edge_matrix(1, 0))]|[orbit_sky_matrix_text(orbit_sky_edge_matrix(-1, -1))]", "40,0,656,0,1,0|40,0,-656,0,40,-656")
	var/list/edge_images = orbit_sky_edge_images(1)
	var/list/edge_masks = list()
	for (var/image/edge_image in edge_images)
		if (edge_image.plane == SPACE_PLANE)
			edge_masks += edge_image
	var/image/edge_first = edge_masks[1]
	orbit_check("a plane's edge images: one a side of every edge turf, all black on the vacuum's plane, no mouse, made once", "[edge_masks.len]|[edge_masks.len == edge_images.len ? 1 : 0]|[edge_first.mouse_opacity]|[edge_first.color]|[isturf(edge_first.loc) ? 1 : 0]|[orbit_sky_edge_table(1) == orbit_sky_edge_table(1) ? 1 : 0]|[isnull(orbit_sky_edge_images(0)) ? 1 : 0]", "[2 * (world.maxx + world.maxy) + 4]|1|0|#000000|1|1|1")
	orbit_check("every tile past the plane within a grown view of an eye by the edge is covered from an edge turf nearer the eye", "[orbit_sky_edge_uncovered(edge_masks, 17)]", "0")
	// A client is given only the edge turfs near its eye: out in open space, none (16,008 images a client before).
	var/turf/edge_mid = locate(round(world.maxx / 2), round(world.maxy / 2), 1)
	var/list/near_corner = orbit_sky_edge_images_near(locate(1, 1, 1), 3)
	var/near_far = 0
	for (var/image/near_image in near_corner)
		var/turf/near_turf = near_image.loc
		if (near_turf.x > 4 || near_turf.y > 4)
			near_far++
	orbit_check("near an edge only the edge turfs within reach; in open space none; a reach past the plane gives them all", "[length(orbit_sky_edge_images_near(edge_mid, 2))]|[near_corner.len]|[near_far]|[length(orbit_sky_edge_images_near(edge_mid, max(world.maxx, world.maxy)))]", "0|[3 + 6]|0|[edge_masks.len]")
	// The light the vacuum and the part past an edge are given (vacuum_light): the cell over unlit open ground.
	var/list/vacuum_light = orbit_sky_edge_light()
	orbit_check("open vacuum's cell is the one a lighting overlay draws over unlit open ground: no light of its own, daylight in the constant row, full alpha", "[vacuum_light.len]|[vacuum_light[1] + vacuum_light[6] + vacuum_light[11] + vacuum_light[16]]|[max(vacuum_light[17], vacuum_light[18], vacuum_light[19]) <= (daylight_on_client() ? 0 : min(1, daylight_lum())) ? 1 : 0]|[vacuum_light[20]]", "20|0|1|1")
	var/datum/orbit_sky/sky = orbit_sky_step(null, null, H, "21x15", TRUE)
	orbit_check("with no client nobody is given edge images", "[isnull(sky.edges) ? 1 : 0]", "1")
	orbit_check("a rider gets a sky with a compass", sky ? "[sky.mode]|[sky.heading]|[sky.drift_heading]|[sky.compass_on ? 1 : 0]|[sky.sun.alpha]|[sky.drift.alpha]" : "none", "pod|30|90|1|255|255")
	orbit_check("the stars are drawn turned against the pod", orbit_sky_matrix_text(sky.stars.transform), orbit_sky_matrix_text(orbit_sky_stars_matrix(30, 2)))
	orbit_check("the needle and the drift arrow point their ways", "[orbit_sky_matrix_text(sky.needle.transform)]|[orbit_sky_matrix_text(sky.drift.transform)]", "[orbit_sky_matrix_text(orbit_sky_hand_matrix(30))]|[orbit_sky_matrix_text(orbit_sky_hand_matrix(90))]")
	orbit_check("the limb is drawn turned against the pod", orbit_sky_matrix_text(sky.limb.transform), orbit_sky_matrix_text(orbit_sky_limb_matrix(30, 2, 480)))
	orbit_check("and the world's body with it", orbit_sky_matrix_text(sky.body.transform), orbit_sky_matrix_text(orbit_sky_body_matrix(30, 2, 480)))
	// Open vacuum has no lighting overlay, so without a light cell the light-only plane would draw the sky black.
	var/obj/screen/orbit_sky/vacuum_light/VL = sky.vacuum_light
	var/list/vl_colour = VL ? VL.color : null
	orbit_check("the vacuum is given daylight on the light-only plane, under the overlays and cut to where vacuum is drawn", VL ? "[(VL in sky.sky_parts()) ? 1 : 0]|[VL.plane == LIGHTING_MASK_PLANE ? 1 : 0]|[VL.layer < 13 ? 1 : 0]|[VL.screen_loc]|[VL.filters.len]|[jointext(vl_colour, ",") == jointext(orbit_sky_edge_light(), ",") ? 1 : 0]|[VL.mouse_opacity]" : "none", "1|1|1|SOUTHWEST to NORTHEAST|1|1|0")
	var/obj/screen/orbit_sky/vacuum_light/VLT = /obj/screen/orbit_sky/vacuum_light
	orbit_check("the vacuum light starts hidden, for builds with no light to give it", initial(VLT.invisibility), 101)
	orbit_check("nothing is sent while nothing changes", sky.aim(orbit_sky_reference(H), "21x15", TRUE) ? 1 : 0, 0)
	P.set_orbit_heading(200)
	orbit_check("a long turn ends on the new heading", "[orbit_sky_step(sky, null, H, "21x15", TRUE) == sky ? 1 : 0]|[sky.heading]|[orbit_sky_matrix_text(sky.stars.transform)]", "1|200|[orbit_sky_matrix_text(orbit_sky_stars_matrix(200, 2))]")
	orbit_sky_step(sky, null, H, "21x15", FALSE)
	orbit_check("in the world's shadow the sun is gone", "[sky.sunlit ? 1 : 0]|[sky.sun.alpha]", "0|0")
	orbit_sky_step(sky, null, H, "35x25", FALSE)
	orbit_check("a wider view lays the sky out again", "[sky.view]|[orbit_sky_matrix_text(sky.stars.transform)]", "35x25|[orbit_sky_matrix_text(orbit_sky_stars_matrix(200, 3))]")
	D.stop_dead()
	P.unbuckle_mob()
	orbit_sky_step(sky, null, H, "21x15", TRUE)
	orbit_check("letting go squares the sky and drops the compass", "[sky.mode]|[sky.heading]|[sky.compass_on ? 1 : 0]|[sky.drift.alpha]|[orbit_sky_matrix_text(sky.stars.transform)]", "eva|0|0|0|2,0,0,0,2,0")
	H.forceMove(lt(probe_deck_lot, 20, 21))
	orbit_set_attitude(party, 12, 0)
	orbit_sky_step(sky, null, H, "21x15", TRUE)
	orbit_check("aboard a station the compass is back, without a drift", "[sky.mode]|[sky.heading]|[sky.compass_on ? 1 : 0]|[sky.drift.alpha]", "station|12|1|0")
	orbit_check("a player who turned the sky off has none", "[isnull(orbit_sky_step(sky, null, H, "21x15", TRUE, FALSE)) ? 1 : 0]|[QDELETED(sky) ? 1 : 0]", "1|1")
	sky = orbit_sky_step(null, null, H, "21x15", TRUE)
	var/obj/map_metadata/orbit_map = map
	map = new /obj/map_metadata/nomads/flight_tester
	orbit_check("off the orbit world nobody has a sky", "[orbit_sky_ref_text(H)]|[isnull(orbit_sky_step(sky, null, H, "21x15", TRUE)) ? 1 : 0]|[QDELETED(sky) ? 1 : 0]", "none|1|1")
	qdel(map)
	map = orbit_map
	orbit_check("vacuum is drawn under everything, for the sky to stand in", "[initial(H.loc.plane) == SPACE_PLANE ? 1 : 0]", "1")
	orbit_set_attitude(party, 0, 0)
	R.sunlit = was_sunlit
	qdel(P)
	qdel(H)

// The 2013 layout and hardware: tracking arrays, the radioisotope generator,
// the extra node and greenhouse, six reboost burns and a node kit.
/proc/orbit_modern_checks()
	var/party = "civ:gaia:Gamma"
	map.ordinal_age = 8
	var/turf/at = party_train_arrival_turf(list("party" = party, "from" = "gaia"))
	var/lot = orbit_lot_of(at)
	probe_modern_lot = lot
	orbit_check("2013 station founded on its own lot", orbit_station_party(lot), party)
	var/sealed = 0
	var/list/kinds = list()
	for (var/obj/structure/habitat_core/C in orbit_station_modules(lot))
		kinds += C.kind
		if (!C.breaches())
			sealed++
	orbit_check("2013 modules", length(kinds), 6)
	orbit_check("2013 modules sealed", sealed, 6)
	orbit_check("2013 node, greenhouse and quarters", ("node" in kinds) && ("greenhouse" in kinds) && ("quarters" in kinds) ? 1 : 0, 1)
	var/obj/structure/habitat_core/node/hub = locate() in lt(lot, 16, 16)
	orbit_check("node hub in the middle", hub ? 1 : 0, 1)
	orbit_check("hub deck hatch free", hub && hub.deck_hatch() && !orbit_blocked(hub.deck_hatch().loc) ? 1 : 0, 1)
	orbit_check("hub doorways clear", orbit_blocked(lt(lot, 15, 16)) || orbit_blocked(lt(lot, 17, 16)) || orbit_blocked(lt(lot, 16, 15)) || orbit_blocked(lt(lot, 16, 17)) ? 1 : 0, 0)
	orbit_check("life support in the hub corners", length(orbit_find_all(/obj/structure/life_support, lot, 15, 15, 17, 17)), 3)
	orbit_check("arms on four sides", (locate(/obj/structure/habitat_core) in lt(lot, 20, 16)) && (locate(/obj/structure/habitat_core) in lt(lot, 12, 16)) && (locate(/obj/structure/habitat_core) in lt(lot, 16, 20)) && (locate(/obj/structure/habitat_core/airlock) in lt(lot, 16, 12)) ? 1 : 0, 1)
	orbit_check("2013 hatch home in the workshop", lxy(at), "20,15")
	orbit_check("bench, crate and console in the workshop", (locate(/obj/structure/table) in lt(lot, 20, 17)) && (locate(/obj/structure/closet/crate) in lt(lot, 19, 15)) && (locate(/obj/structure/orbit_console) in lt(lot, 21, 15)) ? 1 : 0, 1)
	orbit_check("2013 keel", (locate(/obj/structure/orbit_truss) in lt(lot, 16, 9)) && (locate(/obj/structure/civ_generator/isotope) in lt(lot, 16, 6)) && (locate(/obj/structure/civ_generator/fuel_cell) in lt(lot, 16, 5)) && (locate(/obj/structure/orbit_thruster) in lt(lot, 16, 4)) ? 1 : 0, 1)
	orbit_check("2013 nothing outside is out of reach", orbit_unreachable_hardware(lot), 0)
	var/arrays = 0
	for (var/obj/structure/civ_generator/solar/wing/tracking/W in world)
		if (orbit_lot_of(W) != lot)
			continue
		W.settle_generation()
		if (W.output_power == 35)
			arrays++
	orbit_check("two tracking arrays generating", arrays, 2)
	var/obj/structure/civ_generator/isotope/I = orbit_find_on(/obj/structure/civ_generator/isotope, lot)
	I.settle_generation()
	orbit_check("isotope generator on the grid", I ? I.output_power : 0, 10)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	R.sunlit = 0
	orbit_check("isotope generator ignores the shade", I.rated_output(), 10)
	R.sunlit = 1
	var/obj/structure/orbit_thruster/T = orbit_find_on(/obj/structure/orbit_thruster, lot)
	orbit_check("six reboost burns", T ? T.propellant : 0, 120)
	var/obj/structure/closet/crate/crate = orbit_find_on(/obj/structure/closet/crate, probe_modern_lot)
	orbit_check("node kit in the crate", crate && (locate(/obj/item/habitat_kit/node) in crate) ? 1 : 0, 1)
	orbit_check("tracking array gated", get_recipe_node_req("/obj/structure/civ_generator/solar/wing/tracking"), "orbital_flight")
	orbit_check("isotope generator gated", get_recipe_node_req("/obj/structure/civ_generator/isotope"), "orbital_flight")
	map.ordinal_age = 7
	orbit_check("no isotope power before 2013", civ_generation_era(/obj/structure/civ_generator/isotope) ? 1 : 0, 0)

// Wear (orbit_wear.dm): scrubber sorbent and its cartridge, panel wear in
// sunlight only, its cap and output loss, glass repairs, starter spares.
/proc/orbit_wear_checks()
	var/mob/living/human/eva_tester/H = new(lt(probe_modern_lot, 3, 3))
	H.m_intent = "stealth"
	var/obj/structure/life_support/scrubber/S = new(lt(probe_modern_lot, 3, 4))
	orbit_check("fresh sorbent bed", S.sorbent, 100)
	orbit_sorbent_use(S, 100)
	orbit_check("scrubbing wears the bed", S.sorbent, 90)
	orbit_check("a part-used bed still works", orbit_sorbent_ready(S) ? 1 : 0, 1)
	orbit_sorbent_use(S, 5000)
	orbit_check("bed runs out", S.sorbent, 0)
	orbit_check("a spent bed stops the scrubber", orbit_sorbent_ready(S) ? 1 : 0, 0)
	var/obj/item/sorbent_cartridge/cart = new(H)
	S.attackby(cart, H)
	orbit_check("a cartridge refills the bed", "[S.sorbent],[QDELETED(cart) ? 1 : 0]", "100,1")
	var/obj/structure/civ_generator/solar/wing/tracking/W = orbit_find_on(/obj/structure/civ_generator/solar/wing/tracking, probe_modern_lot)
	var/obj/structure/orbit_registry/R = orbit_get_registry()
	R.sunlit = 1
	W.wear = 0
	orbit_wear_step(3600)
	orbit_check("cells wear in sunlight", round(W.wear, 0.01), 3)
	orbit_check("worn cells give less", W.rated_output(), 34)
	R.sunlit = 0
	orbit_wear_step(3600)
	orbit_check("no wear in the shade", round(W.wear, 0.01), 3)
	R.sunlit = 1
	orbit_wear_step(3600 * 100)
	orbit_check("wear stops at half", W.wear, 50)
	orbit_check("half output at worst", W.rated_output(), 18)
	var/obj/item/stack/material/glass/G = new(H, 2)
	W.attackby(G, H)
	orbit_check("glass replaces cells", W.wear, 25)
	var/obj/structure/closet/crate/crate = orbit_find_on(/obj/structure/closet/crate, probe_modern_lot)
	var/carts = 0
	for (var/obj/item/sorbent_cartridge/C in crate)
		carts++
	orbit_check("starter spares", carts, 2)
	orbit_check("cartridge gated", get_recipe_node_req("/obj/item/sorbent_cartridge"), "life_support")
	qdel(H)

// Sectors (orbit_sectors.dm): the 2026 gate, reach, party, claiming the lot
// beside the station's, the quota, and modules across the line between a
// station's own lots but never into someone else's.
/proc/orbit_sector_checks()
	var/party = "civ:gaia:Gamma"
	var/lot = probe_modern_lot
	var/size = orbit_lot_size()
	var/mob/living/human/eva_tester/H = new(lt(lot, 16, size - 2))
	H.m_intent = "stealth"
	H.party_train_party = party
	var/mob/living/human/eva_tester/O = new(lt(lot, 17, size - 2))
	O.m_intent = "stealth"
	O.party_train_party = "civ:gaia:Beta"
	var/turf/edge = H.loc
	orbit_check("nearest edge", orbit_sector_side(edge), "north")
	orbit_check("no edge from the middle", orbit_sector_side(lt(lot, 16, 16)) ? 1 : 0, 0)
	map.ordinal_age = 8
	orbit_check("no sectors before 2026", findtext("[orbit_sector_refusal(edge, "north", H)]", "2026") ? 1 : 0, 1)
	map.ordinal_age = 9
	orbit_check("outsiders cannot claim", findtext("[orbit_sector_refusal(edge, "north", O)]", "Gamma") ? 1 : 0, 1)
	orbit_check("too far from the edge", findtext("[orbit_sector_refusal(lt(lot, 16, 16), null, H)]", "edge") ? 1 : 0, 1)
	orbit_check("members can claim", isnull(orbit_sector_refusal(edge, "north", H)) ? 1 : 0, 1)
	var/north = orbit_lot_neighbours(lot)["north"]
	var/sector = orbit_add_sector(lot, "north")
	orbit_check("the sector is the lot to the north", sector && sector == north ? 1 : 0, 1)
	orbit_check("sector owned by the station", orbit_station_party(sector), party)
	orbit_check("one sector per side", findtext("[orbit_sector_refusal(edge, "north", H)]", "already") ? 1 : 0, 1)
	orbit_check("a module may stand across the line into the station's own sector", "[habitat_module_refusal(lt(lot, 8, size), null)]", "")
	orbit_check("but not into space nobody holds", findtext("[habitat_module_refusal(lt(lot, size, 16), null)]", "edge of this stretch of space") ? 1 : 0, 1)
	orbit_check("pods keep out of space nobody holds too", orbit_pod_blocker(lt(lot, size, 16), null), "edge")
	var/list/more = list()
	while (length(orbit_station_lots(party)) < ORBIT_STATION_LOT_QUOTA)
		var/extra = orbit_claim_lot(orbit_station_owner(party))
		if (!extra)
			break
		more += extra
	var/list/beside = orbit_lot_neighbours(lot)
	var/side = null
	for (var/candidate in list("east", "west", "south"))
		if (beside[candidate] && !orbit_lot_owner(beside[candidate]))
			side = candidate
			break
	orbit_check("no more than six lots", side ? (findtext("[orbit_sector_refusal(edge, side, H)]", "6 sectors") ? 1 : 0) : 1, 1)
	for (var/extra in more)
		orbit_release_lot(extra)
	orbit_check("beacon gated", get_recipe_node_req("/obj/item/sector_beacon"), "orbital_flight")
	map.ordinal_age = 7
	qdel(H)
	qdel(O)

// Reusable launch (orbit_reusable.dm): the 2026 gate, the crew ship's seats
// and flight field, booster wear and return, refurbishment, and an
// eight-seat capsule in orbit.
/proc/orbit_reusable_checks()
	var/obj/map_metadata/orbit_map = map
	shard_group.region = "gaia"
	shard_group.peers["orbit"]["free_planes"] = 3
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 8
	var/obj/structure/crewed_lander/orbital_rocket/reusable/R = new(locate(2, 3, 1))
	orbit_check("crew ship seats", R.seats, 8)
	orbit_check("no reusable rockets before 2026", findtext("[R.vehicle_refusal("orbit")]", "2026") ? 1 : 0, 1)
	map.ordinal_age = 9
	orbit_check("reusable rocket flies to orbit", isnull(R.vehicle_refusal("orbit")) ? 1 : 0, 1)
	orbit_check("reusable rocket flies nowhere else", findtext("[R.vehicle_refusal("moon")]", "only flies to orbit") ? 1 : 0, 1)
	var/list/flight = list("lander" = "gaia-2-1", "orbit" = 1)
	R.flight_extras(flight)
	orbit_check("crew ship flight carries its seats", flight["seats"], 8)
	orbit_check("seats payload valid", space_flight_payload_ok(flight) ? 1 : 0, 1)
	orbit_check("too many seats refused", space_flight_payload_ok(list("lander" = "gaia-2-1", "orbit" = 1, "seats" = 9)) ? 1 : 0, 0)
	orbit_check("seats only on orbit flights", space_flight_payload_ok(list("lander" = "gaia-2-1", "return" = 1, "seats" = 8)) ? 1 : 0, 0)
	var/turf/T = get_turf(R)
	qdel(R)
	var/obj/structure/crewed_lander/orbital_rocket/reusable/B = orbit_booster_return(T, 100 - ORBIT_BOOSTER_WEAR)
	orbit_check("booster lands back worn and empty", B ? "[B.condition],[B.propellant],[get_turf(B) == T ? 1 : 0]" : "none", "80,0,1")
	B.condition = 10
	orbit_check("a worn booster will not fly", findtext("[B.vehicle_refusal("orbit")]", "worn") ? 1 : 0, 1)
	var/mob/living/human/eva_tester/H = new(locate(3, 3, 1))
	H.m_intent = "stealth"
	var/obj/item/stack/material/steel/S = new(H, 50)
	B.attackby(S, H)
	orbit_check("steel refurbishes the booster", "[B.condition],[S.amount]", "100,27")
	orbit_check("reusable rocket gated", get_recipe_node_req("/obj/structure/crewed_lander/orbital_rocket/reusable"), "orbital_flight")
	qdel(B)
	qdel(H)
	del(map)
	map = orbit_map
	map.ordinal_age = 7
	shard_group.region = "orbit"
	space_flight_arrival_turf(list("lander" = "gaia-2-2", "orbit" = 1, "seats" = 8), TRUE)
	var/obj/structure/landed_lander/capsule/C = space_landed_lander("gaia-2-2")
	orbit_check("crew ship capsule seats eight home", C ? C.lift_seats : 0, 8)
	if (C)
		C.spend()

// The 2026 starter station (orbit_project.dm): two decks joined through open
// deck hatches, the upper deck's modules sealed and powered through a riser,
// and a sector beacon in the crate.
/proc/orbit_two_deck_checks()
	var/party = "civ:gaia:Delta"
	map.ordinal_age = 9
	var/turf/at = party_train_arrival_turf(list("party" = party, "from" = "gaia"))
	var/lot = orbit_lot_of(at)
	orbit_check("2026 station founded", orbit_station_party(lot), party)
	orbit_check("2026 station's two decks share one lot", length(orbit_station_lots(party)), 1)
	var/kinds = list()
	var/sealed = 0
	for (var/obj/structure/habitat_core/C in orbit_station_modules(lot))
		if (C.storey_fitting != 1)
			continue
		kinds += C.kind
		if (!C.breaches())
			sealed++
	orbit_check("upper deck modules", length(kinds), 3)
	orbit_check("upper deck sealed", sealed, 3)
	orbit_check("upper deck has quarters and storage", ("quarters" in kinds) && ("storage" in kinds) ? 1 : 0, 1)
	var/obj/structure/habitat_core/node/N = orbit_deck_core_on(lt(lot, 16, 16), 0)
	var/obj/structure/deck_hatch/H = N ? N.deck_hatch() : null
	orbit_check("lower hub sealed with its hatch open", N ? N.breaches() : -1, 0)
	orbit_check("deck hatches open and joined", H && H.open && H.partner("up") && H.partner("up").open ? 1 : 0, 1)
	var/obj/item/connector/riser/R = null
	for (var/obj/item/connector/riser/candidate in lt(lot, 16, 16))
		if (storey_of(candidate) == 1)
			R = candidate
	orbit_check("upper deck powered through a riser", R && length(R.riser_partners()) ? 1 : 0, 1)
	var/obj/structure/cable/up_cable = null
	var/obj/structure/cable/down_cable = null
	for (var/obj/structure/cable/cable in lt(lot, 16, 16))
		if (cable.storey_fitting == 1)
			up_cable = cable
		else if (!cable.storey_fitting)
			down_cable = cable
	orbit_check("upper cables join the lower spine", up_cable && down_cable && up_cable.riser_links && (down_cable in up_cable.riser_links) ? 1 : 0, 1)
	var/obj/structure/life_support/scrubber/S = null
	for (var/obj/structure/life_support/scrubber/candidate in lt(lot, 15, 15))
		if (candidate.storey_fitting == 1)
			S = candidate
	orbit_check("upper scrubber cabled on its own deck", S && S.powersource && S.powersource.storey_fitting == 1 ? 1 : 0, 1)
	// The station steward on the lower hub watches both decks (station_steward.dm).
	var/obj/structure/smart_hub/steward/steward = new(lt(lot, 16, 16))
	steward.powersource = down_cable
	down_cable.connections |= steward
	steward.owner_ckey = "owner"
	steward.operational()
	S.draw_cable_power()
	var/upper_modules = 0
	for (var/obj/structure/habitat_core/C in steward.station_cores())
		if (C.storey_fitting == 1)
			upper_modules++
	orbit_check("the steward finds the modules on the deck above", upper_modules, 3)
	orbit_check("the steward watches both decks", jointext(steward.station_decks(), ","), "0,1")
	orbit_check("the steward reaches the upper scrubber through the riser", steward.reaches(S) && (S in steward.pairable()) ? 1 : 0, 1)
	orbit_check("the module list names the deck above", findtext(steward.module_report(), "deck above") ? 1 : 0, 1)
	qdel(steward)
	var/obj/structure/closet/crate/crate = orbit_find_on(/obj/structure/closet/crate, lot)
	orbit_check("sector beacon in the crate", crate && (locate(/obj/item/sector_beacon) in crate) ? 1 : 0, 1)
	map.ordinal_age = 7

// The wider network (orbit_network.dm): flights from orbit down to the Moon
// and from the Moon up to orbit, and the station transceiver's built-in dish.
/proc/orbit_network_checks()
	var/obj/map_metadata/orbit_map = map
	map.ordinal_age = 9
	shard_group.region = "orbit"
	// The probe runs without the shipped survey maps, so the Moon gets one.
	var/datum/survey_map/moon_map = new
	moon_map.region = "moon"
	var/had_map = space_survey_maps["moon"]
	space_survey_maps["moon"] = moon_map
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(3, 3, 1))
	var/list/choices = pad.peer_choices()
	orbit_check("a station pad leads to the Moon", ("Moon (moon)" in choices) ? 1 : 0, 1)
	orbit_check("a station pad leads home", ("Gaia (gaia)" in choices) ? 1 : 0, 1)
	orbit_check("a station pad never leads to orbit", ("Orbit (orbit)" in choices) ? 1 : 0, 0)
	qdel(pad)
	var/obj/structure/crewed_lander/lander = new(locate(4, 4, 1))
	orbit_check("a lander flies from orbit to the Moon", isnull(lander.vehicle_refusal("moon")) ? 1 : 0, 1)
	qdel(lander)
	if (had_map)
		space_survey_maps["moon"] = had_map
	else
		space_survey_maps -= "moon"
	shard_group.region = "moon"
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 9
	orbit_check("the Moon can fly up to orbit", space_flight_orbit_ok("orbit") ? 1 : 0, 1)
	del(map)
	map = orbit_map
	shard_group.region = "orbit"
	var/obj/structure/telecom/relay/station/T = new(locate(5, 5, 1))
	orbit_check("transceiver has its own dish", T.has_antenna() ? 1 : 0, 1)
	orbit_check("transceiver gated like a relay", get_recipe_node_req("/obj/structure/telecom/relay/station"), get_recipe_node_req("/obj/structure/telecom/relay"))
	qdel(T)
	map.ordinal_age = 7

// Methane-oxygen fuel (methalox.dm) and the uncrewed cargo freighter
// (orbit_freight.dm): chemistry, the plant's CO2, booster wear on methalox,
// freight payloads, arrival beside the party's station hatch, a refused
// flight coming back, and journal replays.
/proc/orbit_freight_checks()
	var/party = "civ:gaia:Delta"
	map.ordinal_age = 9
	// The probe world skips startup, which builds the reaction tables.
	if (!length(chemical_reagents_list))
		initialize_chemical_reagents()
	if (!length(chemical_reactions_list))
		initialize_chemical_reactions()
	var/obj/item/weapon/reagent_containers/glass/beaker/large/G = new(locate(3, 3, 1))
	G.reagents.add_reagent("carbon_dioxide", 10)
	G.reagents.add_reagent("hydrogen", 40)
	// Reactions normally run on the chemistry process, which the probe lacks.
	G.reagents.process_reactions()
	orbit_check("CO2 and hydrogen make methane", round(G.reagents.get_reagent_amount("methane")), 10)
	G.reagents.add_reagent("oxygen", 20)
	G.reagents.process_reactions()
	orbit_check("methane and oxygen make methalox", round(G.reagents.get_reagent_amount("methalox")), 30)
	var/obj/structure/crewed_lander/orbital_rocket/reusable/R = new(locate(4, 3, 1))
	orbit_check("booster takes methalox", R.add_propellant(G.reagents), 30)
	orbit_check("methalox in the tank", R.fuel_kind, "methalox")
	orbit_check("methalox halves booster wear", R.flight_wear(), ORBIT_BOOSTER_WEAR / 2)
	G.reagents.add_reagent("rocket_propellant", 10)
	orbit_check("one fuel at a time", R.add_propellant(G.reagents), 0)
	var/obj/structure/crewed_lander/lander = new(locate(5, 3, 1))
	orbit_check("a lander burns no methalox", lander.fuel_offered(G.reagents) && lander.fuel_in(G.reagents) == "rocket_propellant" ? 1 : 0, 1)
	qdel(lander)
	qdel(R)
	qdel(G)

	// The plant finds CO2 inside a module, never in open orbit.
	var/obj/structure/reagent_dispensers/propellant_plant/methalox/P = new(locate(6, 3, 1))
	orbit_check("no CO2 in open orbit", P.co2_source() ? 1 : 0, 0)
	var/obj/structure/region_gate/station_hatch/hatch = orbit_station_hatch(party)
	orbit_check("Delta's station hatch for freight", hatch ? 1 : 0, 1)
	if (!hatch)
		return
	var/turf/floor/habitat/F = null
	for (var/turf/floor/habitat/HT in orange(1, get_turf(hatch)))
		if (HT.habitat_core())
			F = HT
			break
	P.forceMove(F)
	var/datum/habitat_ledger/L = P.co2_source()
	orbit_check("plant takes CO2 from the module", istype(L) ? 1 : 0, 1)
	if (istype(L))
		L.co2 = 0.5
		orbit_check("too little CO2 for a batch", P.feedstock_ready() ? 1 : 0, 0)
		L.co2 = 3
		orbit_check("enough CO2 for a batch", P.feedstock_ready() ? 1 : 0, 1)
		P.use_feedstock()
		orbit_check("a batch scrubs the module", L.co2, 2)
	orbit_check("methalox plant gated", get_recipe_node_req("/obj/structure/reagent_dispensers/propellant_plant/methalox"), "local_resources")
	qdel(P)

	// Freight payloads.
	var/obj/structure/crewed_lander/freighter/FR = new(locate(7, 3, 1))
	map.ordinal_age = 7
	orbit_check("no freighters before 2013", findtext("[FR.vehicle_refusal("gaia")]", "2013") ? 1 : 0, 1)
	map.ordinal_age = 8
	orbit_check("freighter takes methalox and propellant", ("methalox" in FR.fuels) && ("rocket_propellant" in FR.fuels) ? 1 : 0, 1)
	orbit_check("freighter has no seats", FR.seats, 0)
	orbit_check("freighter has an id", istext(FR.freight_id) ? 1 : 0, 1)
	orbit_check("freighter gated", get_recipe_node_req("/obj/structure/crewed_lander/freighter"), "orbital_flight")
	var/list/cargo = list(list("stack:steel", 30), list("/obj/item/pressure_tank", 1))
	var/payload = orbit_freight_payload(FR.freight_id, party, locate(7, 3, 1), cargo, "tester")
	var/list/decoded = orbit_freight_decode(payload)
	orbit_check("freight payload round trip", decoded ? "[decoded["party"]],[length(decoded["cargo"])]" : "null", "[party],2")
	orbit_check("freight payloads detected", orbit_freight_payloads(list(payload)) ? 1 : 0, 1)
	orbit_check("characters are not freight", orbit_freight_payloads(list(json_encode(list("v" = 1, "kind" = "character")))) ? 1 : 0, 0)
	var/list/extra = json_decode(payload)
	extra["seats"] = 3
	orbit_check("unknown freight fields refused", orbit_freight_decode(json_encode(extra)) ? 1 : 0, 0)
	var/list/big = list()
	for (var/i in 1 to 21)
		big += list(list("stack:steel", 1))
	orbit_check("an overfull hold refused", orbit_freight_decode(orbit_freight_payload("x", party, locate(7, 3, 1), big, null)) ? 1 : 0, 0)
	orbit_check("unknown goods refused", orbit_freight_decode(orbit_freight_payload("x", party, locate(7, 3, 1), list(list("/obj/item/weapon/gun/energy", 1)), null)) ? 1 : 0, 0)

	// Arrival beside the hatch, and a refused flight back where it left.
	var/before = length(orbit_find_all(/obj/structure/closet/crate, orbit_lot_of(hatch), orbit_lot_x(hatch) - 1, orbit_lot_y(hatch) - 1, orbit_lot_x(hatch) + 1, orbit_lot_y(hatch) + 1))
	orbit_freight_arrive(list(payload), TRUE)
	var/list/crates = orbit_find_all(/obj/structure/closet/crate, orbit_lot_of(hatch), orbit_lot_x(hatch) - 1, orbit_lot_y(hatch) - 1, orbit_lot_x(hatch) + 1, orbit_lot_y(hatch) + 1)
	orbit_check("freight lands beside the station hatch", length(crates) - before, 1)
	var/obj/structure/closet/crate/delivered = null
	for (var/obj/structure/closet/crate/C in crates)
		if (C.name == "freight crate")
			delivered = C
	var/obj/item/stack/material/steel/steel = delivered ? locate() in delivered : null
	orbit_check("freight crate holds the cargo", steel ? "[steel.amount],[(locate(/obj/item/pressure_tank) in delivered) ? 1 : 0]" : "none", "30,1")
	orbit_check("crate off the hatch tile", delivered && get_turf(delivered) != get_turf(hatch) ? 1 : 0, 1)
	orbit_freight_arrive(list(payload), FALSE)
	var/obj/structure/closet/crate/back = locate() in locate(7, 3, 1)
	orbit_check("refused freight comes back where it left", back ? back.name : "none", "returned freight crate")
	if (back)
		qdel(back)

	// Journal replays: a departure finds the freighter by its id, and an
	// arrival unpacks again.
	var/obj/item/pressure_tank/tank = new(FR)
	transfer_bridge.replay(list(list("effect_id" = "probe-freight:remove", "kind" = "remove", "payloads" = list(payload))))
	orbit_check("replayed departure sends the freighter again", QDELETED(FR) && QDELETED(tank) ? 1 : 0, 1)
	transfer_bridge.replay(list(list("effect_id" = "probe-freight:return", "kind" = "return", "payloads" = list(payload))))
	back = locate() in locate(7, 3, 1)
	orbit_check("replayed return unpacks the crate", back ? back.name : "none", "returned freight crate")
	if (back)
		qdel(back)
	transfer_bridge.applied -= list("probe-freight:remove", "probe-freight:return")
	if (delivered)
		qdel(delivered)
	map.ordinal_age = 7

// A stand-in transfer agent: it answers the bridge's requests the way the
// real agent does (tools/transfer_storage/region.py), so a freighter's
// launch and arrival run through the real bridge code. Everything it was sent
// for escrow comes back as one pending incoming freight transfer.
/datum/transfer_bridge/probe_agent
	var/list/sent = list()
	var/list/paths = list()
	var/list/fast = list()

/datum/transfer_bridge/probe_agent/request(path, list/body)
	paths += path
	if (islist(body) && !isnull(body["fast"]))
		fast += body["fast"]
	switch (path)
		if ("/escrow")
			sent += body["payloads"]
			return list("ok" = 1, "result" = list("transfer_id" = "probe-out", "effect_id" = "probe-out:remove"))
		if ("/status")
			if (!length(sent))
				return list("ok" = 1, "result" = list("pending_transfers" = list(), "active" = list()))
			return list("ok" = 1, "result" = list(
				"pending_transfers" = list("probe-in"),
				"active" = list(list("transfer_id" = "probe-in", "direction" = "in")),
				"pending_kinds" = list("probe-in" = list("freight"))))
		if ("/import")
			return list("ok" = 1, "result" = list("effect_id" = "probe-in:credit", "payloads" = sent.Copy()))
	return null

// A freighter flies from a station pad down to Gaia through the bridge,
// then the same freight arrives back in orbit through the bridge's poll and
// lands beside the party's station hatch.
/proc/orbit_freight_flight_checks()
	var/party = "civ:gaia:Delta"
	var/datum/transfer_bridge/real_bridge = transfer_bridge
	var/datum/transfer_bridge/probe_agent/agent = new
	agent.port = 1
	agent.token = "probe"
	agent.ledger_base = 0
	agent.peers = list("gaia")
	transfer_bridge = agent
	var/list/real_gaia = shard_group.peers["gaia"]
	shard_group.peers["gaia"] = list("kind" = "NOMADS", "name" = "Gaia", "state" = "UP")
	map.ordinal_age = 8
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(11, 3, 1))
	pad.destination = "gaia"
	pad.approved = TRUE
	var/obj/structure/crewed_lander/freighter/F = new(locate(10, 3, 1))
	var/fid = F.freight_id
	var/mob/living/human/eva_tester/H = new(locate(10, 4, 1))
	H.party_train_party = party
	var/obj/item/stack/material/steel/S = new(F, 25)
	new /obj/item/pressure_tank(F)
	F.propellant = 200
	F.fuel_kind = "methalox"
	orbit_check("pad open for freight", "[pad.closed_reason()]", "")
	orbit_check("freighter launch refusal", "[F.freight_refusal(H)]", "Only players with a BYOND account can launch a freighter.")
	var/reason = F.launch_freight(pad, H)
	orbit_check("freighter launched through the bridge", "[reason]", "")
	orbit_check("freighter spent", QDELETED(F) && QDELETED(S) ? 1 : 0, 1)
	orbit_check("one fast escrow sent", "[jointext(agent.paths, ",")]|[length(agent.sent)]", "/escrow|1")
	var/list/P = length(agent.sent) ? orbit_freight_decode(agent.sent[1]) : null
	orbit_check("escrowed freight payload", P ? "[P["id"] == fid ? 1 : 0],[P["party"]],[length(P["cargo"])]" : "null", "1,[party],2")
	var/obj/structure/region_gate/station_hatch/hatch = orbit_station_hatch(party)
	var/before = hatch ? length(orbit_find_all(/obj/structure/closet/crate, orbit_lot_of(hatch), orbit_lot_x(hatch) - 1, orbit_lot_y(hatch) - 1, orbit_lot_x(hatch) + 1, orbit_lot_y(hatch) + 1)) : 0
	agent.poll_once()
	orbit_check("poll routes freight to an import", ("/import" in agent.paths) ? 1 : 0, 1)
	orbit_check("escrow and import are both fast", jointext(agent.fast, ","), "1,1")
	orbit_check("import recorded", ("probe-in:credit" in agent.applied) ? 1 : 0, 1)
	var/list/crates = hatch ? orbit_find_all(/obj/structure/closet/crate, orbit_lot_of(hatch), orbit_lot_x(hatch) - 1, orbit_lot_y(hatch) - 1, orbit_lot_x(hatch) + 1, orbit_lot_y(hatch) + 1) : list()
	orbit_check("flown freight lands beside the hatch", length(crates) - before, 1)
	var/obj/structure/closet/crate/landed = null
	for (var/obj/structure/closet/crate/C in crates)
		if (C.name == "freight crate")
			landed = C
	var/obj/item/stack/material/steel/arrived = landed ? locate() in landed : null
	orbit_check("flown cargo intact", arrived ? "[arrived.amount],[(locate(/obj/item/pressure_tank) in landed) ? 1 : 0]" : "none", "25,1")
	var/imports = 0
	agent.poll_once()
	for (var/p in agent.paths)
		if (p == "/import")
			imports++
	orbit_check("a recorded import is not taken twice", imports, 1)
	if (landed)
		qdel(landed)
	qdel(pad)
	qdel(H)
	transfer_bridge = real_bridge
	shard_group.peers["gaia"] = real_gaia
	map.ordinal_age = 7

// A modular rocket's heavy cargo launch (rocket_missions.dm) flies its bays
// as the same freight payload, named by the rocket's own id, and a replayed
// departure finds the rocket by that id.
/proc/orbit_rocket_cargo_checks()
	var/party = "civ:gaia:Delta"
	var/datum/transfer_bridge/real_bridge = transfer_bridge
	var/datum/transfer_bridge/probe_agent/agent = new
	agent.port = 1
	agent.token = "probe"
	agent.ledger_base = 0
	agent.peers = list("gaia")
	transfer_bridge = agent
	var/list/real_gaia = shard_group.peers["gaia"]
	shard_group.peers["gaia"] = list("kind" = "NOMADS", "name" = "Gaia", "state" = "UP")
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(11, 5, 1))
	pad.destination = "gaia"
	pad.approved = TRUE
	var/datum/rocket_plan/D = rocket_plan_examples()[2]
	var/obj/structure/crewed_lander/modular_rocket/R = new(locate(10, 5, 1))
	R.plan_code = D.to_code()
	for (var/key in D.stack)
		new /obj/structure/rocket_section(R, key, D.frame)
	// The plan's strap-on boosters are part of a finished rocket too.
	for (var/i in 1 to D.boosters)
		new /obj/structure/rocket_section(R, "B", D.frame)
	R.refresh()
	orbit_check("a rocket with bays and no capsule flies cargo", R.mission_kind(), "cargo")
	var/mob/living/human/eva_tester/H = new(locate(10, 6, 1))
	H.party_train_party = party
	var/obj/item/stack/material/steel/S = new(R, 25)
	orbit_check("cargo rocket refuses without propellant", findtext("[R.cargo_refusal(H)]", "propellant") ? 1 : 0, 1)
	R.propellant = R.propellant_needed
	orbit_check("cargo rocket flies to orbit only", "[R.cargo_refusal(H)]", "A cargo rocket flies to orbit. Point the pad at an orbit to launch it.")
	var/rid = R.flight_id()
	var/reason = R.launch_cargo(pad, H)
	orbit_check("cargo rocket launched through the bridge", "[reason]", "")
	orbit_check("cargo rocket spent", QDELETED(R) && QDELETED(S) ? 1 : 0, 1)
	var/list/P = length(agent.sent) ? orbit_freight_decode(agent.sent[1]) : null
	orbit_check("cargo rocket's freight payload", P ? "[P["id"] == rid ? 1 : 0],[P["party"]],[length(P["cargo"])]" : "null", "1,[party],1")
	// A replayed departure finds a rocket by its id.
	var/obj/structure/crewed_lander/modular_rocket/again = new(locate(10, 5, 1))
	again.rocket_id = rid
	var/obj/item/pressure_tank/tank = new(again)
	if (P)
		transfer_bridge.replay(list(list("effect_id" = "probe-rocket:remove", "kind" = "remove", "payloads" = list(agent.sent[1]))))
	orbit_check("replayed departure sends the cargo rocket again", QDELETED(again) && QDELETED(tank) ? 1 : 0, 1)
	transfer_bridge.applied -= list("probe-rocket:remove")
	qdel(pad)
	qdel(H)
	transfer_bridge = real_bridge
	shard_group.peers["gaia"] = real_gaia

// Freight routes (orbit_freight_routes.dm): a dispatcher loads a freighter
// at its pad from the crates beside it and launches it with nobody there.
/proc/orbit_freight_route_checks()
	var/party = "civ:gaia:Delta"
	var/datum/transfer_bridge/real_bridge = transfer_bridge
	var/datum/transfer_bridge/probe_agent/agent = new
	agent.port = 1
	agent.token = "probe"
	agent.ledger_base = 0
	agent.peers = list("gaia")
	transfer_bridge = agent
	var/list/real_gaia = shard_group.peers["gaia"]
	shard_group.peers["gaia"] = list("kind" = "NOMADS", "name" = "Gaia", "state" = "UP")
	map.ordinal_age = 8
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(11, 7, 1))
	pad.destination = "gaia"
	pad.approved = TRUE
	var/obj/structure/crewed_lander/freighter/F = new(locate(10, 7, 1))
	var/obj/structure/freight_dispatcher/D = new(locate(9, 7, 1))
	var/obj/structure/closet/crate/C = new(locate(8, 7, 1))
	var/obj/item/stack/material/steel/S = new(C, 30)
	new /obj/item/pressure_tank(C)
	var/mob/living/human/eva_tester/H = new(locate(9, 8, 1))
	H.party_train_party = party
	H.m_intent = "stealth"
	orbit_check("no route until one is set", D.party ? 1 : 0, 0)
	D.process()
	orbit_check("an idle dispatcher loads nothing", length(F.hold()), 0)
	D.set_route(H, 2)
	orbit_check("route set for the party", "[D.party]|[D.load]", "[party]|2")
	orbit_check("dispatcher finds the freighter at the pad", D.freighter() == F ? 1 : 0, 1)
	orbit_check("loads from the crate beside it", D.load_freighter(F), 2)
	orbit_check("crate emptied into the hold", length(C.contents), 0)
	orbit_check("waits for propellant", findtext("[D.route_refusal(F)]", "propellant") ? 1 : 0, 1)
	F.propellant = 200
	shard_group.peers["gaia"]["state"] = "ASLEEP"
	var/sent_before = length(agent.paths)
	D.process()
	orbit_check("never wakes a sleeping world", D.waiting && !QDELETED(F) && length(agent.paths) == sent_before ? 1 : 0, 1)
	shard_group.peers["gaia"]["state"] = "UP"
	D.paused = TRUE
	D.process()
	orbit_check("a paused route does not launch", QDELETED(F) ? 1 : 0, 0)
	D.paused = FALSE
	var/fid = F.freight_id
	orbit_check("route launches with nobody at the pad", "[D.route_launch(F)]", "")
	orbit_check("freighter spent", QDELETED(F) && QDELETED(S) ? 1 : 0, 1)
	var/list/P = length(agent.sent) ? orbit_freight_decode(agent.sent[length(agent.sent)]) : null
	orbit_check("route freight flies for the party", P ? "[P["id"] == fid ? 1 : 0],[P["party"]],[length(P["cargo"])]" : "null", "1,[party],2")
	var/mob/living/human/eva_tester/O = new(locate(9, 6, 1))
	O.party_train_party = "civ:gaia:Other"
	O.m_intent = "stealth"
	orbit_check("dispatcher gated", get_recipe_node_req("/obj/structure/freight_dispatcher"), "orbital_flight")
	for (var/obj/O2 in list(D, C, pad, H, O))
		qdel(O2)
	transfer_bridge = real_bridge
	shard_group.peers["gaia"] = real_gaia
	map.ordinal_age = 7

// Satellites (satellites.dm): launches from a Gaia pad pointed at orbit, the
// ground station's satellites, the weather report, the comms link for
// relays, GPS fixes and bearings, the era gate, and a survey orbiter mapping
// the Moon for a mission console.
/proc/orbit_satellite_load(obj/structure/crewed_lander/satellite_launcher/L, path)
	var/obj/item/satellite/S = new path(L)
	L.propellant = 150
	return S

/datum/agent_character/gps_waypoint_probe
	var/obj/item/gps_receiver/receiver
	var/custom_label
	var/save_during_prompt = FALSE
	var/obj/structure/loft/move_to_loft

/datum/agent_character/gps_waypoint_probe/proc/choose(action)
	pending_choice = action
	pending_choice_until = world.time + 30
	receiver.attack_self(receiver.loc)

/datum/agent_character/gps_waypoint_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (title == "GPS receiver")
		if (kind == "text")
			if (save_during_prompt)
				save_during_prompt = FALSE
				var/mob/user = receiver.loc
				user.loc = locate(5, 1, 1)
				choose("Save waypoint")
			if (move_to_loft)
				var/mob/user = receiver.loc
				user.forceMove(get_turf(move_to_loft))
				user.loft_floor = move_to_loft
				move_to_loft = null
			return isnull(custom_label) ? default : custom_label
		if (message == "Steer to which waypoint?")
			return custom_label
		if (message == "Forget which waypoint?")
			return "Waypoint 2"
	return ..()

/proc/orbit_gps_waypoint_checks()
	var/mob/user = new /mob/orbit_tester(locate(1, 1, 1))
	var/datum/agent_character/gps_waypoint_probe/A = new
	var/obj/item/gps_receiver/receiver = new(user)
	A.receiver = receiver
	agent_characters[user] = A
	for (var/i in 1 to 3)
		user.loc = locate(i, 1, 1)
		A.choose("Save waypoint")
	orbit_check("accepting GPS defaults saves three destinations", length(receiver.waypoints), 3)
	A.choose("Forget waypoint")
	orbit_check("forgetting a waypoint frees its label", ("Waypoint 2" in receiver.waypoints), FALSE)
	user.loc = locate(4, 1, 1)
	A.choose("Save waypoint")
	orbit_check("the third waypoint keeps its original coordinates", receiver.waypoints["Waypoint 3"], "3,1,1,0")
	orbit_check("the new waypoint uses the vacated label", receiver.waypoints["Waypoint 2"], "4,1,1,0")
	A.custom_label = "Waypoint 3"
	A.choose("Save waypoint")
	orbit_check("typing an existing name updates that waypoint", receiver.waypoints["Waypoint 3"], "4,1,1,0")

	// Both open dialogs offer the same free label; the second save completes first.
	receiver.waypoints.Cut()
	A.custom_label = null
	A.save_during_prompt = TRUE
	A.choose("Save waypoint")
	orbit_check("a stale suggestion cannot overwrite a completed save", receiver.waypoints["Waypoint 1"], "5,1,1,0")
	receiver.waypoints.Cut()
	var/turf/ground = locate(7, 1, 1)
	var/obj/structure/loft/boards = new(ground)
	user.forceMove(ground)
	A.custom_label = "Ground"
	A.choose("Save waypoint")
	user.loft_floor = boards
	A.choose("Steer to waypoint")
	orbit_check("steering from the loft distinguishes the ground waypoint directly below", A.messages[A.messages.len]["text"], "Ground is 1 storey down.")
	user.loft_floor = null
	A.choose("Steer to waypoint")
	orbit_check("steering from the saved ground point reports arrival", A.messages[A.messages.len]["text"], "You are at Ground.")

	user.forceMove(locate(6, 1, 1))
	A.custom_label = "Loft after moving"
	A.move_to_loft = boards
	A.choose("Save waypoint")
	orbit_check("a unique name entered after moving saves the new turf and storey", receiver.waypoints[A.custom_label], "7,1,1,1")
	A.choose("Where am I")
	orbit_check("the receiver reports the current loft in its fix", A.messages[A.messages.len]["text"], "You are at 7, 1, level 1, storey 1.")
	A.choose("Steer to waypoint")
	orbit_check("steering from the newly saved loft reports arrival", A.messages[A.messages.len]["text"], "You are at Loft after moving.")
	user.loft_floor = null
	A.choose("Steer to waypoint")
	orbit_check("steering from the ground distinguishes the loft above", A.messages[A.messages.len]["text"], "Loft after moving is 1 storey up.")
	receiver.waypoints["Old cabin"] = "7,1,1"
	A.custom_label = "Old cabin"
	A.choose("Steer to waypoint")
	orbit_check("a three-field save gives its position without claiming a storey", A.messages[A.messages.len]["text"], "Old cabin is at these coordinates. Its storey was not recorded.")
	user.loft_floor = boards
	A.choose("Steer to waypoint")
	orbit_check("old waypoints remain usable unchanged on a loft", receiver.waypoints["Old cabin"] == "7,1,1" && A.messages[A.messages.len]["text"] == "Old cabin is at these coordinates. Its storey was not recorded.", TRUE)
	user.loft_floor = null
	qdel(boards)
	agent_characters -= user
	qdel(receiver)
	qdel(user)

// Every satellite, survey probe and orbital shell has a flat picture and one from every side, and one saved with the casing's gets its own.
/proc/orbit_payload_look_checks()
	var/list/named = icon_states('icons/obj/space_payloads.dmi')
	var/list/seen = list()
	for (var/T in typesof(/obj/item/satellite) + typesof(/obj/item/space_probe) + /obj/item/orbital_shell)
		var/obj/item/I = new T(locate(26, 5, 1))
		var/look = I.icon_state
		I.icon = 'icons/obj/ammo.dmi'
		I.icon_state = "rocketcasing_booster"
		I.color = "#c8e0ff"
		I.after_load()
		var/list/model = tilt_model(I)
		orbit_check("[T] has its own picture", (I.icon == 'icons/obj/space_payloads.dmi' && I.icon_state == look && !I.color && (look in named) && model && model[2] == look && held_shown_small(I)) ? 1 : 0, 1)
		if (T != /obj/item/satellite)
			orbit_check("[T] looks like no other", (look in seen) ? 1 : 0, 0)
			seen += look
		qdel(I)

/proc/orbit_satellite_checks()
	orbit_payload_look_checks()
	var/obj/map_metadata/orbit_map = map
	shard_group.region = "gaia"
	map = new /obj/map_metadata/nomads/flight_tester
	map.ordinal_age = 7
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = new(locate(20, 3, 1))
	pad.destination = "orbit"
	pad.approved = TRUE
	var/obj/structure/satellite_station/G = new(locate(24, 3, 1))
	var/obj/structure/telecom/relay/R = new(locate(26, 3, 1))
	orbit_check("relay without antenna or satellite", R.has_antenna() ? 1 : 0, 0)
	orbit_check("no GPS fix without a satellite", satellite_service("navigation") ? 1 : 0, 0)
	var/obj/structure/crewed_lander/satellite_launcher/L = new(locate(20, 4, 1))
	orbit_check("launcher wants a satellite", "[L.satellite_refusal()]", "Load a satellite first.")
	orbit_check("launcher takes only satellites", "[L.stow_refusal(new /obj/item/pressure_tank(locate(21, 4, 1)))]", "Only a satellite fits the fairing.")
	orbit_satellite_load(L, /obj/item/satellite/navigation)
	orbit_check("no navigation satellites before 2013", findtext("[L.satellite_refusal()]", "later age") ? 1 : 0, 1)
	for (var/obj/item/I in L.hold())
		qdel(I)
	orbit_satellite_load(L, /obj/item/satellite/weather)
	L.propellant = 100
	orbit_check("launcher needs fuel", findtext("[L.satellite_refusal()]", "150") ? 1 : 0, 1)
	L.propellant = 150
	orbit_check("weather satellite goes up", "[L.launch_satellite(null)]", "")
	orbit_check("launcher spent", QDELETED(L) ? 1 : 0, 1)
	orbit_check("ground station talks to the weather satellite", ("weather" in G.satellites) ? 1 : 0, 1)
	var/list/report = satellite_weather_report()
	orbit_check("weather report", length(report) >= 2 && findtext(report[1], "Weather:") && findtext(report[2], "Forecast:") ? 1 : 0, 1)
	L = new(locate(20, 4, 1))
	orbit_satellite_load(L, /obj/item/satellite/weather)
	orbit_check("one satellite of a kind per station", findtext("[L.satellite_refusal()]", "already") ? 1 : 0, 1)
	for (var/obj/item/I in L.hold())
		qdel(I)
	orbit_satellite_load(L, /obj/item/satellite/comms)
	orbit_check("comms satellite goes up", "[L.launch_satellite(null)]", "")
	orbit_check("relay linked through the satellite", R.has_antenna() ? 1 : 0, 1)
	map.ordinal_age = 8
	L = new(locate(20, 4, 1))
	orbit_satellite_load(L, /obj/item/satellite/navigation)
	orbit_check("navigation satellite goes up", "[L.launch_satellite(null)]", "")
	orbit_check("GPS fix with a navigation satellite", satellite_service("navigation") ? 1 : 0, 1)
	orbit_check("GPS bearing", gps_bearing(locate(5, 5, 1), "9,2,1", "Home"), "Home is 4 tiles southeast.")
	orbit_check("GPS bearing across levels", gps_bearing(locate(5, 5, 1), "5,5,2", "Deck"), "Deck is at these coordinates. It is 1 level up.")
	orbit_check("GPS at a legacy waypoint has no storey", gps_bearing(locate(5, 5, 1), "5,5,1", "Camp"), "Camp is at these coordinates. Its storey was not recorded.")
	orbit_check("GPS bearing includes a different logical storey along a diagonal", gps_bearing(locate(5, 5, 1), "9,2,1,-2", "Cellar"), "Cellar is 4 tiles southeast. It is 2 storeys down.")
	orbit_check("GPS bearing across engine levels keeps the destination storey", gps_bearing(locate(5, 5, 1), "5,5,2,1", "Loft"), "Loft is at these coordinates. It is 1 level up. Destination: storey 1.")
	orbit_check("GPS distinguishes the sky from numbered storeys", gps_bearing(locate(5, 5, 1), "5,5,1,[AIRCRAFT_SKY_STOREY]", "Air"), "Air is at these coordinates. Destination: in the sky.")
	orbit_gps_waypoint_checks()
	// Raids: a station belongs to the party that launches to it, and another
	// party can take it over or cut a satellite's link.
	var/obj/structure/satellite_station/G2 = new(locate(30, 10, 1))
	var/mob/living/human/eva_tester/owner = new(locate(30, 11, 1))
	owner.m_intent = "stealth"
	owner.civilization = "Foxtrot"
	var/mob/living/human/eva_tester/raider = new(locate(31, 10, 1))
	raider.m_intent = "stealth"
	raider.civilization = "Golf"
	var/fox = party_train_party_of(owner)
	var/golf = party_train_party_of(raider)
	qdel(G)
	var/obj/structure/region_gate/trail_marker/launch_pad/pad2 = new(locate(26, 10, 1))
	pad2.destination = "orbit"
	pad2.approved = TRUE
	L = new(locate(27, 10, 1))
	orbit_satellite_load(L, /obj/item/satellite/navigation)
	L.propellant = 150
	orbit_check("owned navigation satellite goes up", "[L.launch_satellite(owner)]", "")
	orbit_check("station claimed by its first launch", G2.owner, fox)
	orbit_check("GPS fix for the owners", satellite_service("navigation", fox) ? 1 : 0, 1)
	orbit_check("no GPS fix for others", satellite_service("navigation", golf) ? 1 : 0, 0)
	L = new(locate(27, 10, 1))
	orbit_satellite_load(L, /obj/item/satellite/weather)
	L.propellant = 150
	orbit_check("others cannot launch to it", findtext("[L.satellite_refusal(raider)]", "Take it over") ? 1 : 0, 1)
	orbit_check("owners need no break-in", findtext("[G2.hack_refusal(owner)]", "already") ? 1 : 0, 1)
	orbit_check("raider may break in", "[G2.hack_refusal(raider)]", "")
	G2.hack(raider, "navigation")
	orbit_check("cut link silences the satellite", ("navigation" in G2.satellites) ? 1 : 0, 0)
	orbit_check("cut satellite is lost, not gone", ("navigation" in G2.lost) ? 1 : 0, 1)
	orbit_check("raiders cannot reacquire it", findtext(G2.relink(raider, "navigation"), "no longer") ? 1 : 0, 1)
	orbit_check("nothing left to raid", findtext("[G2.hack_refusal(raider)]", "no satellite") ? 1 : 0, 1)
	orbit_check("owners reacquire it", findtext(G2.relink(owner, "navigation"), "locks on") ? 1 : 0, 1)
	orbit_check("reacquired satellite serves again", satellite_service("navigation", fox) && !length(G2.lost) ? 1 : 0, 1)
	G2.hack(raider, "navigation")
	orbit_check("weather satellite goes up for the owners", "[L.launch_satellite(owner)]", "")
	G2.hack(raider)
	orbit_check("raid takes the station over", G2.owner, golf)
	orbit_check("the raiders read it now", G2.serves(golf) && !G2.serves(fox) ? 1 : 0, 1)
	// A spy satellite shows its owners rivals outdoors on this level.
	var/obj/structure/satellite_station/G3 = new(locate(30, 14, 1))
	G3.owner = golf
	L = new(locate(27, 10, 1))
	orbit_satellite_load(L, /obj/item/satellite/spy)
	L.propellant = 150
	orbit_check("spy satellite flies in 1969", "[L.satellite_refusal(raider)]", "")
	var/obj/structure/vehicleparts/axis/car = new(locate(12, 12, 1))
	orbit_check("vehicle axes are tracked", (car in vehicle_axes) ? 1 : 0, 1)
	var/area/A = get_area(locate(30, 11, 1))
	human_mob_list |= list(owner, raider)
	var/old_location = A.location
	A.location = AREA_OUTSIDE
	var/spy_report = jointext(satellite_spy_report(golf, 1), " ")
	orbit_check("spy imagery shows rival ground stations", findtext(spy_report, "at 30, 14") ? 1 : 0, 0)
	orbit_check("spy imagery shows launch pads", findtext(spy_report, "26, 10") ? 1 : 0, 1)
	orbit_check("spy imagery shows vehicles", findtext(spy_report, "12, 12") ? 1 : 0, 1)
	orbit_check("spy imagery shows rivals outdoors", findtext(spy_report, "1 near 32, 16") ? 1 : 0, 1)
	spy_report = jointext(satellite_spy_report(fox, 1), " ")
	orbit_check("spy imagery shows the other party's station", findtext(spy_report, "at 30, 14") ? 1 : 0, 1)
	orbit_check("spy imagery counts one rival beside you", findtext(spy_report, "1 near 32, 16") ? 1 : 0, 1)
	spy_report = jointext(satellite_spy_report(null, 1), " ")
	orbit_check("an unowned station sees everyone", findtext(spy_report, "2 near 32, 16") ? 1 : 0, 1)
	A.location = AREA_INSIDE
	spy_report = jointext(satellite_spy_report(golf, 1), " ")
	orbit_check("spy imagery cannot see indoors", findtext(spy_report, "people outdoors:</b> none seen") && findtext(spy_report, "vehicles:</b> none seen") ? 1 : 0, 1)
	A.location = old_location
	human_mob_list -= list(owner, raider)
	qdel(car)
	orbit_check("destroyed axes drop out", (car in vehicle_axes) ? 1 : 0, 0)
	qdel(G3)
	for (var/obj/item/I in L.hold())
		qdel(I)
	qdel(L)
	qdel(owner)
	qdel(raider)
	qdel(pad2)
	qdel(G2)
	L = new(locate(20, 4, 1))
	orbit_satellite_load(L, /obj/item/satellite/comms)
	orbit_check("a satellite needs a ground station", findtext("[L.satellite_refusal()]", "ground station") ? 1 : 0, 1)
	for (var/obj/item/I in L.hold())
		qdel(I)

	// A survey orbiter flies to the Moon and maps it for a mission console.
	var/datum/survey_map/moon_map = new
	moon_map.region = "moon"
	moon_map.seed = "probe"
	moon_map.width = 4
	moon_map.height = 2
	moon_map.rows = list("..^.", "~...")
	var/had_map = space_survey_maps["moon"]
	space_survey_maps["moon"] = moon_map
	pad.destination = "moon"
	orbit_satellite_load(L, /obj/item/satellite/survey)
	orbit_check("survey orbiter needs a mission console", findtext("[L.satellite_refusal()]", "mission console") ? 1 : 0, 1)
	var/obj/structure/survey_console/C = new(locate(22, 5, 1))
	orbit_check("survey orbiter goes to the Moon", "[L.launch_satellite(null)]", "")
	orbit_check("orbiter maps the whole Moon", C.map_region == "moon" && C.revealed == "11111111" ? 1 : 0, 1)
	orbit_check("orbiter marks every flat site it can", length(C.landing_sites_for("moon")), 6)
	if (had_map)
		space_survey_maps["moon"] = had_map
	else
		space_survey_maps -= "moon"
	for (var/path in list("/obj/structure/crewed_lander/satellite_launcher", "/obj/structure/satellite_station", "/obj/item/satellite/weather", "/obj/item/satellite/survey", "/obj/item/satellite/spy"))
		orbit_check("[path] gated", get_recipe_node_req(path), "orbital_flight")
	// The receiver is a heading instrument on the era ladder (#9878).
	orbit_check("/obj/item/gps_receiver gated", get_recipe_node_req("/obj/item/gps_receiver"), "digital_computing")
	qdel(C)
	qdel(R)
	qdel(pad)
	del(map)
	map = orbit_map
	map.ordinal_age = 7
	shard_group.region = "orbit"

// Berths for rockets (orbit_docking.dm): a station's docking airlock port,
// what the orbit world tells other worlds, choosing a berth, docking a
// capsule there, sealing, bars from either side and freeing the berth.
/proc/orbit_berth_checks()
	var/obj/structure/docking_port/port = null
	for (var/obj/structure/docking_port/P in orbit_docking_ports)
		if (!QDELETED(P) && P.owner() && P.outward() && P.berth_free())
			port = P
			break
	orbit_check("a starter station has a docking port with a free berth", port ? 1 : 0, 1)
	if (!port)
		return
	var/owner = port.owner()
	var/visitor = "civ:gaia:Berthvisitor"
	orbit_check("its berth lies beyond the outer hatch", port.outward(), EAST)
	var/list/ads = orbit_docking_advertisements()
	var/listed = 0
	for (var/list/A in ads)
		if (A["id"] == port.port_id)
			listed = 1
	orbit_check("the free berth is advertised", listed, 1)
	var/list/clean = orbit_docking_clean_advertisements(json_decode(json_encode(ads)))
	orbit_check("advertisements survive the trip", length(clean), length(ads))
	orbit_check("forged advertisements are dropped", length(orbit_docking_clean_advertisements(list(list("id" = "bad id!", "party" = owner, "welcome" = "everyone")))), 0)
	var/list/old_peers = shard_group.peers
	shard_group.peers = list("orbitx" = list("docking_ports" = clean))
	port.welcome = "owners"
	shard_group.peers["orbitx"]["docking_ports"] = orbit_docking_clean_advertisements(orbit_docking_advertisements())
	orbit_check("owners may choose their own berth", orbit_docking_berth_listed("orbitx", port.port_id, owner) ? 1 : 0, 1)
	orbit_check("strangers are not offered a closed port", orbit_docking_berth_listed("orbitx", port.port_id, visitor) ? 1 : 0, 0)
	port.welcome = "everyone"
	shard_group.peers["orbitx"]["docking_ports"] = orbit_docking_clean_advertisements(orbit_docking_advertisements())
	orbit_check("an open port is offered to anyone", orbit_docking_berth_listed("orbitx", port.port_id, visitor) ? 1 : 0, 1)
	shard_group.peers = old_peers
	orbit_check("a docking flight is well formed", space_flight_payload_ok(list("lander" = "dock-1", "orbit" = 1, "port" = port.port_id)) ? 1 : 0, 1)
	orbit_check("only a flight to orbit docks", space_flight_payload_ok(list("lander" = "dock-1", "return" = 1, "port" = port.port_id)) ? 1 : 0, 0)
	orbit_check("a bad port id is refused", space_flight_payload_ok(list("lander" = "dock-1", "orbit" = 1, "port" = "../x")) ? 1 : 0, 0)
	var/port_lot = orbit_lot_of(port)
	var/lot_owner = orbit_lot_owner(port_lot)
	var/turf/at = orbit_capsule_arrival_turf(list("lander" = "dock-1", "orbit" = 1, "port" = port.port_id))
	orbit_check("the capsule docks at the berth", at && at == port.berth_turf() ? 1 : 0, 1)
	var/obj/structure/landed_lander/capsule/C = space_landed_lander("dock-1")
	orbit_check("the station keeps its lot", orbit_lot_owner(port_lot), lot_owner)
	orbit_check("its deck touches the hatch", istype(get_step(port.loc, port.outward()), /turf/floor/lander_deck) ? 1 : 0, 1)
	orbit_check("the berth is taken", port.berth_free() ? 1 : 0, 0)
	orbit_check("a taken berth is not advertised", findtext(json_encode(orbit_docking_advertisements()), port.port_id) ? 1 : 0, 0)
	var/obj/structure/habitat_core/lock = locate() in get_step(get_step(port.loc, turn(port.outward(), 180)), turn(port.outward(), 180))
	var/obj/structure/simple_door/habitat_hatch/H = locate() in port.loc
	orbit_check("the outer hatch onto a docked capsule is sealed", lock && habitat_hatch_on_capsule(port.loc, lock) ? 1 : 0, 1)
	var/turf/second = orbit_capsule_arrival_turf(list("lander" = "dock-2", "orbit" = 1, "port" = port.port_id))
	orbit_check("a second rocket for a taken berth flies its own capsule", second && second != port.berth_turf() ? 1 : 0, 1)
	var/obj/structure/landed_lander/capsule/C2 = space_landed_lander("dock-2")
	if (C2)
		C2.spend()
	// Bars: the station's crew bar it from inside, a docked crew from outside.
	var/turf/inside = get_step(port.loc, turn(port.outward(), 180))
	var/turf/outside = get_step(port.loc, port.outward())
	var/mob/living/human/eva_tester/crew = new(inside)
	var/mob/living/human/eva_tester/guest = new(outside)
	orbit_check("each side bars its own way", "[port.bar_side(crew)]|[port.bar_side(guest)]", "inside|outside")
	orbit_check("an unbarred port lets both through", port.CanPass(crew, inside) && port.CanPass(guest, outside) ? 1 : 0, 1)
	port.set_bar(null, "inside", TRUE)
	orbit_check("barred from inside: nobody comes aboard", "[port.CanPass(guest, outside) ? 1 : 0],[port.CanPass(crew, inside) ? 1 : 0]", "0,1")
	port.set_bar(null, "inside", FALSE)
	port.set_bar(null, "outside", TRUE)
	orbit_check("barred from outside: nobody comes into the capsule", "[port.CanPass(guest, outside) ? 1 : 0],[port.CanPass(crew, inside) ? 1 : 0]", "1,0")
	port.set_bar(null, "outside", FALSE)
	qdel(crew)
	qdel(guest)
	if (H && C)
		C.spend()
	orbit_check("a spent capsule frees the berth", port.berth_free() ? 1 : 0, 1)
	orbit_check("and leaves the station's lot", orbit_lot_owner(port_lot), lot_owner)
	port.welcome = "owners"

// A port whose owners count as online when crew is set.
/obj/structure/docking_port/probe_crew
	var/crew = FALSE

/obj/structure/docking_port/probe_crew/crew_aboard()
	return crew

// Station visits (orbit_docking.dm): ports belong to their lot's station,
// who may dock, ferrying across and home again, and parcels.
/proc/orbit_docking_checks()
	var/host = "civ:gaia:Delta"
	var/visitor = "civ:gaia:Echo"
	map.ordinal_age = 8
	var/turf/echo_at = party_train_arrival_turf(list("party" = visitor, "from" = "gaia"))
	if (!echo_at || orbit_station_party(echo_at) != visitor)
		visitor = null
	orbit_check("two stations to visit between", visitor ? 1 : 0, 1)
	if (!visitor)
		return
	map.ordinal_age = 8
	var/obj/structure/region_gate/station_hatch/HA = orbit_station_hatch(host)
	var/obj/structure/region_gate/station_hatch/HB = orbit_station_hatch(visitor)
	var/obj/structure/docking_port/probe_crew/A = new(orbit_freight_beside(get_turf(HA)))
	var/obj/structure/docking_port/B = new(orbit_freight_beside(get_turf(HB)))
	orbit_check("ports belong to their stations", "[A.owner()]|[B.owner()]", "[host]|[visitor]")
	var/obj/structure/docking_port/stray = new(probe_off_station())
	orbit_check("a port off any station is idle", stray.owner() ? 1 : 0, 0)
	qdel(stray)
	var/mob/living/human/eva_tester/V = new(get_turf(B))
	V.party_train_party = visitor
	V.m_intent = "stealth"
	orbit_check("visitor may use their port", "[B.use_refusal(V)]", "")
	map.ordinal_age = 7
	orbit_check("no ferries before 2013", orbit_docking_visits_open() ? 1 : 0, 0)
	map.ordinal_age = 8
	orbit_check("a closed station is not offered", length(B.ferry_choices(visitor)), 0)
	orbit_check("owners always welcome", A.welcomes(host) ? 1 : 0, 1)
	A.welcome = "guests"
	orbit_check("guests only once invited", A.welcomes(visitor) ? 1 : 0, 0)
	orbit_check("invite a guest", A.add_guest(visitor) ? 1 : 0, 1)
	orbit_check("owners cannot be their own guests", A.add_guest(host) ? 1 : 0, 0)
	var/label = "Station of [party_train_party_name(host)]"
	orbit_check("guest station offered", (label in B.ferry_choices(visitor)) ? 1 : 0, 1)
	orbit_check("ferry across", "[B.cross(V, label)]", "")
	orbit_check("visitor aboard the host station", orbit_station_party(V), host)
	orbit_check("way home offered", ("Home: your station" in A.ferry_choices(visitor)) ? 1 : 0, 1)
	orbit_check("ferry home", "[A.cross(V, "Home: your station")]", "")
	orbit_check("visitor home again", orbit_station_party(V), visitor)

	// Boarding raids: only while some of the owners are online.
	A.welcome = "owners"
	A.guests -= visitor
	var/raid_label = "Board [party_train_party_name(host)]"
	A.crew = FALSE
	orbit_check("no boarding while the owners are away", (raid_label in B.ferry_choices(visitor, TRUE)) ? 1 : 0, 0)
	orbit_check("the crew check asks who is online", B.crew_aboard() ? 1 : 0, 0)
	A.crew = TRUE
	orbit_check("boarding offered while the owners are aboard", (raid_label in B.ferry_choices(visitor, TRUE)) ? 1 : 0, 1)
	orbit_check("raiders board by force", "[B.cross(V, raid_label, TRUE)]", "")
	orbit_check("raider aboard the host station", orbit_station_party(V), host)
	orbit_check("raider can still ferry home", ("Home: your station" in A.ferry_choices(visitor)) ? 1 : 0, 1)
	A.cross(V, "Home: your station")
	A.crew = FALSE
	orbit_check("boarding refused once the crew leaves", findtext("[B.cross(V, raid_label, TRUE)]", "crew has left") ? 1 : 0, 1)
	A.welcome = "everyone"
	A.crew = TRUE
	orbit_check("no boarding a welcoming station", (raid_label in B.ferry_choices(visitor, TRUE)) ? 1 : 0, 0)
	A.welcome = "owners"

	// Parcels: anyone welcome leaves one for the station; owners for guests.
	var/obj/item/stack/material/steel/S = new(get_turf(A), 12)
	orbit_check("visitor leaves a parcel", "[A.leave_parcel(null, S, host)]", "")
	orbit_check("parcel waits for the owners", "[length(A.parcels(host))],[length(A.parcels(visitor))]", "1,0")
	orbit_check("no parcels for strangers", findtext("[A.leave_parcel(null, new /obj/item/pressure_tank(get_turf(A)), "civ:gaia:Nobody")]", "does not send") ? 1 : 0, 1)
	var/mob/living/human/eva_tester/O = new(get_turf(A))
	O.party_train_party = host
	O.m_intent = "stealth"
	orbit_check("owners collect their parcels", A.collect_parcels(O), 1)
	orbit_check("collected cargo at their feet", S.loc == get_turf(O) && S.amount == 12 ? 1 : 0, 1)
	A.welcome = "everyone"
	orbit_check("an open port welcomes anyone", A.welcomes("civ:gaia:Nobody") ? 1 : 0, 1)
	orbit_check("docking port gated", get_recipe_node_req("/obj/structure/docking_port"), "orbital_flight")
	qdel(S)
	for (var/obj/item/pressure_tank/T in get_turf(A))
		qdel(T)
	qdel(O)
	qdel(V)
	qdel(A)
	qdel(B)
	map.ordinal_age = 7

// A lab that is always on the grid, so the checks need no generators.
/obj/structure/zero_g_lab/probe_powered/draw_cable_power()
	return TRUE

// Zero-g manufacturing (orbit_lab.dm): where the lab works, feeding, batches,
// programmes and the empty-world pause.
/proc/orbit_lab_checks()
	var/obj/structure/zero_g_lab/stray = new(probe_off_station())
	orbit_check("lab refuses outside a module", findtext("[stray.work_refusal()]", "habitat") ? 1 : 0, 1)
	qdel(stray)
	var/lot = probe_station_lot()
	orbit_check("a station lot for the lab", lot ? 1 : 0, 1)
	if (!lot)
		return
	var/turf/centre = lt(lot, orbit_lot_size() - 5, orbit_lot_size() - 5)
	var/obj/structure/habitat_core/C = habitat_unfold(centre, "laboratory")
	orbit_check("lab module sealed", C.breaches(), 0)
	var/obj/structure/zero_g_lab/probe_powered/L = new(locate(centre.x + 1, centre.y, centre.z))
	orbit_check("lab gated", get_recipe_node_req("/obj/structure/zero_g_lab"), "orbital_flight")
	orbit_check("lab wants a cable", findtext("[L.work_refusal()]", "cable") ? 1 : 0, 1)
	var/obj/structure/cable/wire = new(get_turf(L))
	L.powersource = wire
	orbit_check("lab ready once cabled", "[L.work_refusal()]", "")
	orbit_check("lab idle unfed", L.step_work() || L.progress ? 1 : 0, 0)

	var/obj/item/stack/material/glass/G = new(get_turf(L), 50)
	var/obj/item/stack/material/copper/Cu = new(get_turf(L), 3)
	var/obj/item/stack/material/steel/St = new(get_turf(L), 10)
	orbit_check("lab takes glass", L.load(G), 50)
	orbit_check("lab takes copper", L.load(Cu), 3)
	orbit_check("lab refuses steel", L.load(St), 0)
	orbit_check("lab fed", L.fed() ? 1 : 0, 1)
	var/out = 0
	for (var/i in 1 to 30)
		if (L.step_work())
			out++
	orbit_check("one batch in thirty steps", out, 1)
	var/obj/item/stack/material/electronics/E = locate() in get_turf(L)
	orbit_check("semiconductors out", E ? E.amount : 0, 3)
	orbit_check("feed used", "[L.feed["glass"]]|[L.feed["copper"]]", "44|2")

	L.programme = "gems"
	L.progress = 0
	orbit_check("gems need coal", L.fed() ? 1 : 0, 0)
	var/obj/item/stack/ore/coal/coal = new(get_turf(L), 20)
	L.load(coal)
	L.progress = 29
	orbit_check("gem batch", L.step_work() ? 1 : 0, 1)
	orbit_check("diamond out", (locate(/obj/item/stack/ore/diamond) in get_turf(L)) ? 1 : 0, 1)
	orbit_check("coal used up", isnull(L.feed["coal"]) ? 1 : 0, 1)

	L.programme = "proteins"
	var/obj/item/stack/medical/bruise_pack/BP = new(get_turf(L), 5)
	L.load(BP)
	L.progress = 29
	orbit_check("protein batch", L.step_work() ? 1 : 0, 1)
	orbit_check("advanced packs out", (locate(/obj/item/stack/medical/advanced/bruise_pack) in get_turf(L)) ? 1 : 0, 1)

	L.programme = "semiconductors"
	L.progress = 5
	L.process()
	orbit_check("no work with nobody online", L.progress, clients.len ? 6 : 5)
	for (var/turf/T in range(2, centre))
		if (istype(T, /turf/wall/habitat_shell))
			T.ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE)
			break
	orbit_check("breach stops the lab", findtext("[L.work_refusal()]", "breached") ? 1 : 0, 1)
	qdel(L)
	qdel(wire)

// A turret that is always powered and in fire control range.
/obj/structure/point_defence/probe_ready/ready()
	return isturf(loc)

// Station defences (orbit_defences.dm): armour plates soak strikes, turrets
// shoot them down and slow forced dockings.
/proc/orbit_defence_checks()
	var/lot = probe_station_lot()
	if (!lot)
		orbit_check("a station lot for defences", 0, 1)
		return
	var/turf/centre = lt(lot, orbit_lot_size() - 5, 6)
	var/obj/structure/habitat_core/C = habitat_unfold(centre, "armoury")
	var/mob/living/human/eva_tester/H = new(locate(centre.x, centre.y + 1, centre.z))
	H.m_intent = "stealth"
	for (var/i in 1 to 4)
		var/obj/item/hull_plate/P = new(get_turf(H))
		H.put_in_active_hand(P)
		C.attackby(P, H)
	orbit_check("three plates at most", C.armour, 3)
	orbit_check("armour soaks a strike", barren_meteor_strike(C) ? 1 : 0, 0)
	orbit_check("a plate used up", C.armour, 2)
	orbit_check("hull still sealed", C.breaches(), 0)
	var/obj/structure/point_defence/probe_ready/D = new(locate(centre.x - 4, centre.y, centre.z))
	D.intercept_chance = 100
	orbit_check("turret shoots the strike down", barren_meteor_strike(C) ? 1 : 0, 0)
	orbit_check("turret spares the armour", C.armour, 2)
	D.intercept_chance = 0
	barren_meteor_strike(C)
	barren_meteor_strike(C)
	orbit_check("armour gone after two more", C.armour, 0)
	orbit_check("the next strike holes the hull", barren_meteor_strike(C) ? 1 : 0, 1)
	orbit_check("breached", C.breaches() > 0 ? 1 : 0, 1)
	var/obj/structure/docking_port/port = new(locate(centre.x - 3, centre.y + 2, centre.z))
	orbit_check("one turret slows a boarding", orbit_point_defence_delay(port), 150)
	var/obj/structure/point_defence/probe_ready/D2 = new(locate(centre.x - 3, centre.y - 2, centre.z))
	var/obj/structure/point_defence/probe_ready/D3 = new(locate(centre.x - 2, centre.y - 2, centre.z))
	orbit_check("two turrets count at most", orbit_point_defence_delay(port), 300)
	var/obj/structure/point_defence/plain = new(lt(lot, 3, 3))
	orbit_check("an uncabled turret is not ready", plain.ready() ? 1 : 0, 0)
	for (var/path in list("/obj/item/hull_plate", "/obj/structure/point_defence"))
		orbit_check("[path] gated", get_recipe_node_req(path), "orbital_flight")
	for (var/obj/O in list(D, D2, D3, plain, port, H))
		qdel(O)

// Asteroid mining (orbit_asteroids.dm): arrival, drift, tethering and mining.
/proc/orbit_asteroid_checks()
	var/lot = probe_station_lot()
	if (!lot)
		orbit_check("a station lot for asteroids", 0, 1)
		return
	var/obj/structure/orbit_asteroid/A = orbit_asteroid_arrive(lot)
	orbit_check("an asteroid arrives in open space", A && istype(A.loc, /turf/floor/space/orbit) ? 1 : 0, 1)
	if (!A)
		return
	orbit_check("it carries ore", A.lumps_left() >= 20 ? 1 : 0, 1)
	orbit_check("it is counted on its lot", (A in orbit_asteroids_on(lot)) ? 1 : 0, 1)
	orbit_asteroid_step(600, FALSE)
	orbit_check("still drifting after ten minutes", QDELETED(A) ? 0 : 1, 1)
	orbit_check("drift counted down", A.drift_left, 1200)
	var/mob/living/human/eva_tester/H = new(get_step(A, WEST))
	H.m_intent = "stealth"
	var/obj/item/eva_tether/T = new(get_turf(H))
	H.put_in_active_hand(T)
	A.attackby(T, H)
	orbit_check("tethered", A.tethered ? 1 : 0, 1)
	orbit_check("tether used up", QDELETED(T) ? 1 : 0, 1)
	orbit_asteroid_step(3600, FALSE)
	orbit_check("a tethered asteroid stays", QDELETED(A) ? 0 : 1, 1)
	var/before = A.lumps_left()
	var/got = A.mine_once(get_turf(H))
	orbit_check("a swing frees ore", got && A.lumps_left() < before ? 1 : 0, 1)
	var/found = 0
	for (var/obj/item/stack/ore/O in get_turf(H))
		found += O.amount
	orbit_check("ore at the miner's feet", found, before - A.lumps_left())
	var/swings = 0
	while (!QDELETED(A) && swings < 200)
		A.mine_once(get_turf(H))
		swings++
	orbit_check("worked out and crumbled", QDELETED(A) ? 1 : 0, 1)
	var/obj/structure/orbit_asteroid/B = orbit_asteroid_arrive(lot)
	orbit_asteroid_step(1800, FALSE)
	orbit_check("an untethered asteroid drifts on", QDELETED(B) ? 1 : 0, 1)
	for (var/obj/item/stack/ore/O in get_turf(H))
		qdel(O)
	qdel(H)

/obj/structure/zero_g_lab/refinery/probe_powered/draw_cable_power()
	return TRUE

// Orbital refinery (orbit_refinery.dm): where it works, ore it takes, steel
// and ingots per batch, belts feeding it, and no fuel.
/proc/orbit_refinery_checks()
	var/obj/structure/zero_g_lab/refinery/stray = new(probe_off_station())
	orbit_check("refinery refuses outside a module", findtext("[stray.work_refusal()]", "habitat") ? 1 : 0, 1)
	qdel(stray)
	var/lot = probe_station_lot()
	orbit_check("a station lot for the refinery", lot ? 1 : 0, 1)
	if (!lot)
		return
	var/turf/centre = lt(lot, orbit_lot_size() - 12, orbit_lot_size() - 5)
	var/obj/structure/habitat_core/C = habitat_unfold(centre, "laboratory")
	orbit_check("refinery module sealed", C.breaches(), 0)
	var/obj/structure/zero_g_lab/refinery/probe_powered/R = new(locate(centre.x + 1, centre.y, centre.z))
	orbit_check("refinery gated", get_recipe_node_req("/obj/structure/zero_g_lab/refinery"), "orbital_flight")
	orbit_check("refinery wants a cable", findtext("[R.work_refusal()]", "cable") ? 1 : 0, 1)
	var/obj/structure/cable/wire = new(get_turf(R))
	R.powersource = wire
	orbit_check("refinery ready once cabled", "[R.work_refusal()]", "")
	orbit_check("refinery idle unfed", R.step_work() || R.progress ? 1 : 0, 0)
	var/turf/T = get_turf(R)
	var/obj/item/stack/ore/iron/Fe = new(T, 9)
	var/obj/item/stack/ore/gold/Au = new(T, 2)
	var/obj/item/stack/ore/ice/Ice = new(T, 3)
	var/obj/item/stack/ore/coal/Coal = new(T, 3)
	orbit_check("refinery takes iron ore", R.load(Fe), 9)
	orbit_check("belts feed it gold ore", R.factory_insert(Au), 2)
	orbit_check("refinery takes no ice", R.load(Ice), 0)
	orbit_check("refinery takes no coal", R.factory_accepts(Coal), 0)
	var/out = 0
	for (var/i in 1 to 10)
		if (R.step_work())
			out++
	orbit_check("one batch in ten steps", out, 1)
	var/obj/item/stack/material/steel/St = locate() in T
	orbit_check("two lumps of iron make a steel sheet", St ? St.amount : 0, 4)
	orbit_check("iron left after a batch", R.feed["iron"], 1)
	orbit_check("belts take its metal", R.factory_offer() == St ? 1 : 0, 1)
	qdel(St)
	R.progress = 9
	orbit_check("gold batch", R.step_work() ? 1 : 0, 1)
	var/obj/item/stack/material/gold/G = locate() in T
	orbit_check("one lump of gold makes one ingot", G ? G.amount : 0, 2)
	orbit_check("a single lump of iron waits for another", R.fed() ? 1 : 0, 0)
	for (var/obj/item/I in T)
		qdel(I)
	qdel(R)
	qdel(wire)

// A strike that records where its shells land instead of exploding.
/obj/effect/orbital_strike/probe
	var/list/blasts = list()

/obj/effect/orbital_strike/probe/blast(turf/T)
	blasts += T

// A transfer bridge that keeps strikes in a list instead of an agent.
/datum/transfer_bridge/probe_strikes
	var/list/fired = list()
	var/list/incoming = list()
	var/list/claimed = list()
	var/list/finished = list()
	var/refuse_prepare = FALSE
	var/miss_commit = FALSE
	var/list/committed = list()

/datum/transfer_bridge/probe_strikes/request(path, list/body)
	switch (path)
		if ("/orbit-actions/prepare")
			if (refuse_prepare)
				return null
			var/list/envelope = body["envelope"]
			envelope["id"] = body["id"]
			fired += list(envelope)
			return list("ok" = 1, "result" = list("state" = "prepared"))
		if ("/orbit-actions/commit")
			committed += body["id"]
			if (miss_commit)
				return null
			return list("ok" = 1, "result" = list("state" = "queued"))
		if ("/orbit-actions/inbox")
			var/list/due = incoming
			incoming = list()
			return list("ok" = 1, "result" = list("actions" = due))
		if ("/orbit-actions/claim")
			var/id = body["id"]
			var/granted = id && !(id in claimed)
			if (granted)
				claimed += id
			return list("ok" = 1, "result" = list("granted" = granted))
		if ("/orbit-actions/finish")
			finished[body["id"]] = body["state"]
			return list("ok" = 1, "result" = list("state" = body["state"]))
	return list("ok" = 1, "result" = list())

// Orbital artillery (orbit_artillery.dm): the battery on a station lot, its
// refusals and salvo, then the target world taking the strike: a spotter's
// mark, the spy satellite's view, warnings and the impact.
/proc/orbit_artillery_checks()
	var/datum/transfer_bridge/real_bridge = transfer_bridge
	var/datum/transfer_bridge/probe_strikes/agent = new
	agent.port = 1
	agent.token = "probe"
	agent.ledger_base = 0
	transfer_bridge = agent
	var/list/real_peers = shard_group.peers
	var/real_region = shard_group.region
	var/real_enabled = shard_group.enabled
	shard_group.enabled = TRUE
	shard_group.region = "orbit"
	shard_group.peers = list(
		"gaia" = list("name" = "Gaia", "kind" = "MAINLAND", "state" = "UP"),
		"railyard" = list("name" = "Rail Yard", "kind" = "RAILYARD", "state" = "UP"),
		"moon" = list("name" = "Moon", "kind" = "BARREN", "state" = "ASLEEP"))
	var/obj/structure/orbital_battery/stray = new(probe_off_station())
	orbit_check("battery refuses off a station", findtext("[stray.mount_refusal(null)]", "station") ? 1 : 0, 1)
	qdel(stray)
	var/lot = probe_station_lot()
	orbit_check("a station lot for the battery", lot ? 1 : 0, 1)
	if (!lot)
		transfer_bridge = real_bridge
		shard_group.peers = real_peers
		shard_group.region = real_region
		shard_group.enabled = real_enabled
		return
	var/party = orbit_station_party(lot)
	var/obj/structure/orbital_battery/B = new(lt(lot, orbit_lot_size() - 20, orbit_lot_size() - 5))
	orbit_check("battery gated", get_recipe_node_req("/obj/structure/orbital_battery"), "orbital_flight")
	orbit_check("shells gated", get_recipe_node_req("/obj/item/orbital_shell"), "orbital_flight")
	orbit_check("designator gated", get_recipe_node_req("/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars/rangefinder/target_designator"), "orbital_flight")
	orbit_check("battery wants a cable", findtext("[B.mount_refusal(null)]", "cable") ? 1 : 0, 1)
	var/obj/structure/cable/wire = new(get_turf(B))
	B.powersource = wire
	orbit_check("battery mounted once cabled", "[B.mount_refusal(null)]", "")
	var/list/worlds = B.targets()
	orbit_check("battery fires only on awake ground worlds", jointext(worlds, ","), "Gaia")
	orbit_check("battery wants shells", findtext("[B.fire(null, "spotter", "gaia", 30, 12)]", "shells") ? 1 : 0, 1)
	B.shells = 6
	orbit_check("battery refuses a sleeping world", findtext("[B.fire(null, "spotter", "moon", 30, 12)]", "not below") ? 1 : 0, 1)
	orbit_check("battery refuses the rail yard", findtext("[B.fire(null, "imagery", "railyard", 30, 12)]", "not below") ? 1 : 0, 1)
	agent.refuse_prepare = TRUE
	orbit_check("lost prepare response spends no ammo", findtext("[B.fire(null, "spotter", "gaia", 30, 12)]", "No shells") && B.shells == 6 ? 1 : 0, 1)
	agent.refuse_prepare = FALSE
	agent.miss_commit = TRUE
	orbit_check("spotter salvo fires", "[B.fire(null, "spotter", "gaia", 30, 12)]", "")
	orbit_check("lost commit response keeps a pending action", B.strike_needs_commit ? 1 : 0, 1)
	agent.miss_commit = FALSE
	B.process()
	orbit_check("commit retry keeps the same ID", agent.committed[1] == agent.committed[2] && !B.strike_needs_commit ? 1 : 0, 1)
	orbit_check("a salvo spends three shells", B.shells, 3)
	orbit_check("spotter cooldown", B.cooldown, 600)
	orbit_check("battery cools before firing again", findtext("[B.fire(null, "imagery", "gaia", 30, 12)]", "cooling") ? 1 : 0, 1)
	var/list/sent = length(agent.fired) ? agent.fired[1] : list()
	orbit_check("strike names its world, aim and party", "[sent["target"]]|[sent["mode"]]|[sent["x"]],[sent["y"]]|[sent["party"]]|[sent["shells"]]", "gaia|spotter|30,12|[party]|3")
	B.cooldown = 0
	orbit_check("imagery salvo fires", "[B.fire(null, "imagery", "gaia", 12, 12)]", "")
	orbit_check("imagery cooldown is twice as long", B.cooldown, 1200)
	var/mob/living/human/eva_tester/stranger = new(get_turf(B))
	stranger.civilization = "Golf"
	orbit_check("only the station's crew fires it", findtext("[B.mount_refusal(stranger)]", "crew") ? 1 : 0, 1)
	qdel(stranger)
	qdel(B)
	qdel(wire)

	// The ground world: a spotter's mark, then a spy satellite's view.
	shard_group.region = "gaia"
	var/area/A = get_area(locate(30, 12, 1))
	var/old_location = A.location
	A.location = AREA_OUTSIDE
	var/list/spotter = agent.fired[1]
	var/list/imagery = agent.fired[2]
	spotter = spotter.Copy()
	imagery = imagery.Copy()
	spotter["source"] = "orbit"
	imagery["source"] = "orbit"
	orbit_check("no mark, no spotter strike", findtext("[orbit_artillery_aim(spotter)]", "painted") ? 1 : 0, 1)
	var/mob/living/human/eva_tester/spot = new(locate(28, 12, 1))
	spot.party_train_party = party
	var/real_spot_party = party_train_party_of(spot)
	orbit_artillery_marks += list(list(party, locate(31, 13, 1), world.time))
	var/list/aim = orbit_artillery_aim(spotter)
	orbit_check("a mark within three tiles takes the strike", islist(aim) ? "[aim[2]]|[aim[3]]|[aim[1] == locate(31, 13, 1)]" : "[aim]", "30|1|1")
	orbit_artillery_marks = list(list(party, locate(31, 13, 1), world.time - 3001))
	orbit_check("an old mark has faded", findtext("[orbit_artillery_aim(spotter)]", "painted") ? 1 : 0, 1)
	orbit_check("a spotter's party paints marks", real_spot_party ? 1 : 0, 1)
	orbit_check("imagery needs a spy satellite", findtext("[orbit_artillery_aim(imagery)]", "spy satellite") ? 1 : 0, 1)
	var/obj/structure/satellite_station/G = new(locate(20, 20, 1))
	G.owner = party
	G.satellites = list("spy")
	aim = orbit_artillery_aim(imagery)
	orbit_check("the party's spy satellite aims an imagery strike", islist(aim) ? "[aim[2]]|[aim[3]]" : "[aim]", "60|3")
	A.location = AREA_INSIDE
	orbit_check("imagery cannot aim indoors", findtext("[orbit_artillery_aim(imagery)]", "cannot see") ? 1 : 0, 1)
	A.location = AREA_OUTSIDE
	G.owner = "civ:gaia:Golf"
	orbit_check("another party's spy satellite does not aim it", findtext("[orbit_artillery_aim(imagery)]", "no spy satellite") ? 1 : 0, 1)
	qdel(G)
	orbit_artillery_marks = list(list(party, locate(30, 12, 1), world.time))
	agent.incoming = list(spotter)
	orbit_artillery_next_poll = 0
	orbit_artillery_tick()
	var/obj/effect/orbital_strike/S = locate() in locate(30, 12, 1)
	orbit_check("the strike arrives and starts its warning", S ? S.left : 0, 30)
	orbit_check("scheduling is acknowledged", agent.finished[spotter["id"]], "scheduled")
	agent.incoming = list(spotter)
	orbit_artillery_next_poll = 0
	orbit_artillery_tick()
	var/strikes = 0
	for (var/obj/effect/orbital_strike/duplicate in locate(30, 12, 1))
		strikes++
	orbit_check("repeat claim does not schedule again", strikes, 1)
	if (S)
		processing_objects -= S
		qdel(S)
	var/obj/effect/orbital_strike/probe/P = new(locate(30, 12, 1))
	P.left = 4
	P.process()
	orbit_check("nothing lands during the warning", P.blasts.len, 0)
	P.process()
	orbit_check("the salvo lands at the end of the warning", "[P.blasts.len]|[QDELETED(P) ? 1 : 0]", "3|1")
	var/near = TRUE
	for (var/turf/T in P.blasts)
		if (get_dist(T, locate(30, 12, 1)) > 1)
			near = FALSE
	orbit_check("a spotter salvo lands within a tile", near ? 1 : 0, 1)
	agent.incoming = list(list("mode" = "nuke", "party" = party, "x" = 40, "y" = 50))
	orbit_artillery_next_poll = 0
	orbit_artillery_tick()
	orbit_check("a garbled strike burns up", (locate(/obj/effect/orbital_strike) in range(5, locate(30, 12, 1))) ? 1 : 0, 0)
	orbit_artillery_marks = list()
	qdel(spot)
	A.location = old_location
	transfer_bridge = real_bridge
	shard_group.peers = real_peers
	shard_group.region = real_region
	shard_group.enabled = real_enabled

// Station plans (space/station_plan.dm): the sheet, its checks, the office
// building a plan, and the station founded from it.
/proc/orbit_plan_relative(datum/station_plan/D)
	var/list/C = splittext(D.piece_cells("C")[1], ",")
	. = list()
	for (var/at in D.cells)
		var/list/xy = splittext(at, ",")
		. += "[text2num(xy[1]) - text2num(C[1])],[text2num(xy[2]) - text2num(C[2])],[D.cells[at]]"
	. = sortList(.)

/proc/orbit_plan_checks()
	map.ordinal_age = 7
	var/list/examples = station_plan_examples()
	var/fine = 0
	for (var/datum/station_plan/D in examples)
		if (!length(D.problems()))
			fine++
		var/datum/station_plan/again = station_plan_from_code(D.to_code())
		orbit_check("plan [D.name] survives its code", again && again.to_code() == D.to_code() ? 1 : 0, 1)
	orbit_check("every ready-made plan can be launched", fine, length(examples))
	var/datum/station_plan/starter = examples[1]
	var/list/C = starter.costs()
	orbit_check("a plan the size of the starter costs what it does", "[C["steel"]],[C["glass"]],[C["copper"]],[C["electronics"]]", "180,40,40,60")
	var/datum/station_plan/big = examples[3]
	orbit_check("a bigger plan pays for its extra modules", big.costs()["steel"], 180 + (big.module_count() - 4) * 60)
	orbit_check("bad codes are refused", isnull(station_plan_from_code("C13STATION/1/x/9,9,C")) && isnull(station_plan_from_code("C13STATION/1/x/4,4,Z")) && isnull(station_plan_from_code("C13STATION/1/x/4,4,C;4,4,Q")) ? 1 : 0, 1)
	var/datum/station_plan/P = station_plan_from_rows("bad", list("CQP", "K.."))
	orbit_check("a plan with its parts is fine", length(P.problems()), 0)
	P.set_piece(4, 2, "C")
	orbit_check("two command modules are refused", findtext(jointext(P.problems(), " "), "command modules") ? 1 : 0, 1)
	P.set_piece(4, 2, null)
	P.set_piece(7, 7, "S")
	orbit_check("a loose module is refused", findtext(jointext(P.problems(), " "), "does not dock") ? 1 : 0, 1)
	P.set_piece(7, 7, null)
	var/list/K = splittext(P.piece_cells("K")[1], ",")
	P.set_piece(text2num(K[1]), text2num(K[2]) + 2, "S")
	P.set_piece(text2num(K[1]), text2num(K[2]) + 1, "S")
	orbit_check("a module on the keel is refused", findtext(jointext(P.problems(), " "), "dock to exactly one") || findtext(jointext(P.problems(), " "), "in its way") ? 1 : 0, 1)
	var/datum/station_plan/nokeel = station_plan_from_rows("bad", list("CQP"))
	orbit_check("no keel airlock is refused", findtext(jointext(nokeel.problems(), " "), "keel airlock") ? 1 : 0, 1)
	// Docking airlocks (Val, 2026-11-23): at least one, its berth left clear.
	var/datum/station_plan/nodock = station_plan_from_rows("bad", list("CQ", "K."))
	orbit_check("no docking airlock is refused", findtext(jointext(nodock.problems(), " "), "no docking airlock") ? 1 : 0, 1)
	var/datum/station_plan/dock = station_plan_from_rows("dock", list("CQP.", "K..."))
	orbit_check("a docking airlock with a clear berth is fine", length(dock.problems()), 0)
	var/list/PD = splittext(dock.piece_cells("P")[1], ",")
	orbit_check("its berth is the slot beyond its outer hatch", dock.berth_slot(dock.piece_cells("P")[1]), "[text2num(PD[1]) + 1],[PD[2]]")
	dock.set_piece(text2num(PD[1]) + 1, text2num(PD[2]), "S")
	orbit_check("a module in the berth is refused", findtext(jointext(dock.problems(), " "), "berth") ? 1 : 0, 1)
	qdel(nodock)
	qdel(dock)
	var/datum/design_report/R = big.check_design()
	orbit_check("a big plan notes its extra steel", findtext(jointext(R.texts(DESIGN_NOTE), " "), "60 more steel") ? 1 : 0, 1)
	qdel(R)
	orbit_check("every plan part is described", length(design_part_help_for("station_plan")) >= length(station_plan_pieces()) + 1 ? 1 : 0, 1)

	// The station designer (space/station_designer.dm): its page, pictures and answer.
	orbit_check("the designer page takes one block of data", length(splittext(station_designer_page(), "@@DATA@@")), 2)
	var/pictured = 0
	for (var/key in station_plan_pieces())
		if (station_designer_sprites()["mod_[key]"])
			pictured++
	orbit_check("every module has a picture in the designer", pictured, length(station_plan_pieces()))
	var/list/window = json_decode(json_encode(station_designer_data(null, starter)))
	orbit_check("the designer is given the grid, the modules and the part book", "[window["SIDE"]],[length(window["PIECES"])],[length(window["EXAMPLES"])],[length(window["HELP"]) >= length(window["PIECES"]) + 1 ? 1 : 0]", "[STATION_PLAN_SIDE],[length(station_plan_pieces())],[length(examples)],1")
	orbit_check("the designer opens on the sheet's own plan", length(window["START"][2]), starter.module_count())
	var/list/answer = json_decode(json_encode(station_designer_answer(starter)))
	var/list/drawn_keel = answer["keel"]
	orbit_check("the designer draws the keel out from the keel airlock", "[length(drawn_keel)],[drawn_keel[1][3]],[drawn_keel[2][3]],[drawn_keel[5][3]]", "5,truss,wing,thruster")
	var/list/keel_first = splittext(starter.keel_slots()[1], ",")
	orbit_check("the drawn keel lies on the plan's keel slots", "[drawn_keel[1][1]],[drawn_keel[1][2]]", "[keel_first[1]],[keel_first[2]]")
	orbit_check("the designer's figures are the plan's", "[answer["count"]],[answer["steel"]],[answer["bunks"]],[length(answer["checks"])]", "[starter.module_count()],[starter.costs()["steel"]],[starter.bunks()],[length(starter.check_design().data())]")
	answer = station_designer_answer(nokeel)
	orbit_check("no keel airlock, no keel drawn", length(answer["keel"]), 0)
	var/datum/station_plan/edge = station_plan_from_code("C13STATION/1/edge/1,1,C;1,2,K")
	orbit_check("a keel running off the sheet is drawn only on it", length(station_designer_keel(edge)), 4)
	qdel(edge)

	// The office takes the plan's materials and sends it up with the crew.
	var/obj/structure/region_gate/launch_complex/office = new(locate(3, 3, 1))
	office.party = "civ:gaia:Plan"
	office.plan_code = big.to_code()
	orbit_check("the office asks for the plan's steel", findtext(office.progress_text(), "steel 0/[big.costs()["steel"]]") ? 1 : 0, 1)
	var/list/extra = office.travel_extra(null)
	orbit_check("the plan rides with the crew", islist(extra) && extra["station_plan"] == big.to_code() ? 1 : 0, 1)
	office.plan_code = ""
	orbit_check("without a plan it asks for the starter's", findtext(office.progress_text(), "steel 0/180") ? 1 : 0, 1)
	var/obj/item/ship_draught/sheet = new(locate(3, 4, 1))
	sheet.take_station(big)
	orbit_check("a sheet carries the plan", sheet.station_plan_kind() ? 1 : 0, 1)
	office.party = null
	orbit_check("a plan waits for the project", findtext(office.plan_refusal(null, big), "Start the station project") ? 1 : 0, 1)
	qdel(sheet)
	qdel(office)

	// Founded from the plan in a free lot: lots of 64 so the whole plan fits,
	// the lots over the earlier sections' tiles held back.
	probe_orbit_layout(64, 4, 4)
	for (var/kept in list(1, 2, 5, 6))
		orbit_claim_lot("keep", kept)
	var/party = "civ:gaia:Planned"
	var/turf/at = party_train_arrival_turf(list("party" = party, "from" = "gaia", "station_plan" = big.to_code()))
	var/plan_lot = at ? orbit_lot_of(at) : 0
	orbit_check("a plan founds the station in the free lot nearest the arrival lot", "[plan_lot]|[orbit_station_party(plan_lot)]", "7|[party]")
	var/list/kinds = list()
	var/sealed = 0
	for (var/obj/structure/habitat_core/M in orbit_station_modules(plan_lot))
		kinds += M.kind
		if (!M.breaches())
			sealed++
	orbit_check("every module of the plan is built", length(kinds), big.module_count())
	orbit_check("and sealed", sealed, big.module_count())
	orbit_check("her command module and keel", (locate(/obj/structure/orbit_console) in orange(2, at)) && orbit_find_on(/obj/structure/orbit_thruster, plan_lot) && orbit_find_on(/obj/structure/civ_generator/fuel_cell, plan_lot) ? 1 : 0, 1)
	orbit_check("plan station: nothing outside is out of reach", orbit_unreachable_hardware(plan_lot), 0)
	var/wings = 0
	for (var/obj/structure/civ_generator/solar/wing/W in world)
		if (orbit_lot_of(W) != plan_lot)
			continue
		W.settle_generation()
		if (W.output_power > 0)
			wings++
	orbit_check("plan station: both wings generating", wings, 2)
	var/obj/structure/life_support/heater/heater = orbit_find_on(/obj/structure/life_support/heater, plan_lot)
	var/obj/structure/life_support/scrubber/scrubber = orbit_find_on(/obj/structure/life_support/scrubber, plan_lot)
	orbit_check("plan station: life support on the grid", heater && heater.has_power() && scrubber && scrubber.has_power() ? 1 : 0, 1)
	var/survey = station_plan_survey(plan_lot)
	var/datum/station_plan/drawn = istext(survey) ? null : survey
	orbit_check("her plan drawn at the console matches", drawn ? jointext(orbit_plan_relative(drawn), " ") : survey, jointext(orbit_plan_relative(big), " "))
	orbit_check("later members board at her hatch", party_train_arrival_turf(list("party" = party, "from" = "gaia", "station_plan" = big.to_code())) == at ? 1 : 0, 1)

/proc/orbit_map_turn_tile_text(sx, sy, view, heading, cam_x = 0, cam_y = 0, pivot_x = 0, pivot_y = 0)
	var/list/at = orbit_map_turn_tile(sx, sy, view, orbit_map_turn_angle(list("mode" = "pod", "heading" = heading)), cam_x, cam_y, pivot_x, pivot_y)
	return "[at[1]],[at[2]],[at[3]],[at[4]]"

// Where matrix M draws the point (x, y) pixels from the middle of the view, to a tenth of a pixel.
/proc/orbit_map_turn_drawn_text(matrix/M, x, y)
	return "[round(M.a * x + M.b * y + M.c, 0.1)],[round(M.d * x + M.e * y + M.f, 0.1)]"

/proc/orbit_map_turn_found_text(list/found)
	var/turf/seen = found["seen"]
	var/turf/flat = found["flat"]
	var/atom/target = found["target"]
	return "[found["verdict"]]|[seen ? "[seen.x],[seen.y]" : "none"]|[flat ? "[flat.x],[flat.y]" : "none"]|[target ? "[target.type]@[target.x],[target.y]" : "none"]|[found["moved"] ? 1 : 0]"

// Tiles whose middle, drawn turned for heading in view (21x15 unless given) by the map's own matrix about a pod (pivot_x, pivot_y) pixels from the middle, is not found again from the screen pixel it lands on.
/proc/orbit_map_turn_round_trip(heading, view = "21x15", pivot_x = 0, pivot_y = 0)
	var/angle = orbit_map_turn_angle(list("mode" = "pod", "heading" = heading))
	var/list/V = getviewsize(view)
	var/matrix/M = orbit_map_turn_matrix(angle, pivot_x, pivot_y)
	var/reach = round(min(V[1], V[2]) / 2)
	var/missed = 0
	for (var/dx in -reach to reach)
		for (var/dy in -reach to reach)
			var/x = dx * 32
			var/y = dy * 32
			var/sx = round(M.a * x + M.b * y + M.c + V[1] * 16 + 0.5, 1)
			var/sy = round(M.d * x + M.e * y + M.f + V[2] * 16 + 0.5, 1)
			var/list/at = orbit_map_turn_tile(sx, sy, view, angle, 0, 0, pivot_x, pivot_y)
			if (at[1] != dx || at[2] != dy)
				missed++
	return missed

// PROTOTYPE, the map turned around the crew (orbit_map_turn.dm): how far it
// turns, which tile a screen point shows at several headings and at the edges
// of the view, which picture a reported click was resolved on, where a click
// is sent, and the plane masters that carry the turn.
/proc/orbit_map_turn_checks()
	orbit_check("the map turns against a pod's heading, the short way", "[orbit_map_turn_angle(list("mode" = "pod", "heading" = 30))]|[orbit_map_turn_angle(list("mode" = "pod", "heading" = 200))]|[orbit_map_turn_angle(list("mode" = "pod", "heading" = 180))]|[orbit_map_turn_angle(list("mode" = "pod", "heading" = -30))]|[orbit_map_turn_angle(list("mode" = "pod", "heading" = 0))]", "-30|160|180|30|0")
	orbit_check("aboard a station and in open space the map stays square", "[orbit_map_turn_angle(list("mode" = "station", "heading" = 18))]|[orbit_map_turn_angle(list("mode" = "eva", "heading" = 0))]|[orbit_map_turn_angle(null)]", "0|0|0")
	orbit_check("every choice of the debug verb has a typed command", "[orbit_map_turn_choice_command("Off")]|[orbit_map_turn_choice_command("Turn about: the pod (camera follows offsets)")]|[orbit_map_turn_choice_command("Upright pod: image with its own offsets")]|[orbit_map_turn_choice_command("Report the map pane")]|[isnull(orbit_map_turn_choice_command("Nonsense")) ? 1 : 0]", "off|about eye|pod offset|pane|1")
	orbit_check("the map's plane turns the same way as the stars", orbit_sky_matrix_text(orbit_map_turn_matrix(orbit_map_turn_angle(list("mode" = "pod", "heading" = 90)))), orbit_sky_matrix_text(orbit_sky_stars_matrix(90, 1)))

	// A 21x15 view is 672 by 480 px; the eye's tile is the 11th across and the 8th up.
	orbit_check("square: the middle, the first pixel and the last", "[orbit_map_turn_tile_text(336, 240, "21x15", 0)]|[orbit_map_turn_tile_text(1, 1, "21x15", 0)]|[orbit_map_turn_tile_text(672, 480, "21x15", 0)]", "0,0,16,16|-10,-7,1,1|10,7,32,32")
	orbit_check("square: the eye's own tile corner to corner", "[orbit_map_turn_tile_text(321, 225, "21x15", 0)]|[orbit_map_turn_tile_text(352, 256, "21x15", 0)]|[orbit_map_turn_tile_text(353, 257, "21x15", 0)]", "0,0,1,1|0,0,32,32|1,1,1,1")
	// Two tiles above the middle of the screen.
	orbit_check("heading 45: up the screen is north-east on the map", orbit_map_turn_tile_text(336, 304, "21x15", 45), "1,1,29,30")
	orbit_check("heading 90: up the screen is east on the map", orbit_map_turn_tile_text(336, 304, "21x15", 90), "2,0,16,17")
	orbit_check("heading 180: up the screen is south on the map", orbit_map_turn_tile_text(336, 304, "21x15", 180), "0,-2,17,17")
	orbit_check("heading 270: up the screen is west on the map", orbit_map_turn_tile_text(336, 304, "21x15", 270), "-2,0,17,16")
	orbit_check("a negative heading is the same turn as its positive twin", "[orbit_map_turn_tile_text(336, 304, "21x15", -90)]|[orbit_map_turn_tile_text(500, 100, "21x15", -30)]", "[orbit_map_turn_tile_text(336, 304, "21x15", 270)]|[orbit_map_turn_tile_text(500, 100, "21x15", 330)]")
	orbit_check("every tile is found again from where it is drawn", "[orbit_map_turn_round_trip(0)]|[orbit_map_turn_round_trip(45)]|[orbit_map_turn_round_trip(90)]|[orbit_map_turn_round_trip(180)]|[orbit_map_turn_round_trip(270)]|[orbit_map_turn_round_trip(-30)]|[orbit_map_turn_round_trip(17)]", "0|0|0|0|0|0|0")
	// The edges: at 90 the picture is 15 wide and 21 tall, so the top and bottom of it are off the screen and the sides are empty.
	orbit_check("heading 90: the top edge of the screen is a tile seven east", orbit_map_turn_tile_text(336, 480, "21x15", 90), "7,0,32,17")
	var/list/side = orbit_map_turn_tile(672, 240, "21x15", -90)
	var/list/corner = orbit_map_turn_tile(672, 480, "21x15", -45)
	orbit_check("heading 90: the right edge is past the sent tiles", "[side[1]],[side[2]]|[orbit_map_turn_sent(side[1], side[2], "21x15") ? 1 : 0]", "0,-10|0")
	orbit_check("heading 45: a screen corner is past the sent tiles", "[corner[1]],[corner[2]]|[orbit_map_turn_sent(corner[1], corner[2], "21x15") ? 1 : 0]", "13,-2|0")
	orbit_check("the sent tiles end at the view's edge", "[orbit_map_turn_sent(10, 7, "21x15") ? 1 : 0]|[orbit_map_turn_sent(-10, -7, "21x15") ? 1 : 0]|[orbit_map_turn_sent(11, 0, "21x15") ? 1 : 0]|[orbit_map_turn_sent(0, -8, "21x15") ? 1 : 0]|[orbit_map_turn_sent(3, 3, 3) ? 1 : 0]|[orbit_map_turn_sent(4, 0, 3) ? 1 : 0]", "1|1|0|0|1|0")
	orbit_check("a shifted camera shifts the tile", orbit_map_turn_tile_text(336, 240, "21x15", 0, 32, -32), "1,-1,16,16")

	// The grown view: a square that covers the view's diagonal at any turn, the same number of tiles added on both sides.
	orbit_check("the view grows to a square of its diagonal", "[orbit_map_turn_view("21x15")]|[orbit_map_turn_view("15x15")]|[orbit_map_turn_view(7)]|[orbit_map_turn_view("20x15")]", "29x29|25x25|25x25|28x29")
	orbit_check("a view that is already wide is not grown", "[isnull(orbit_map_turn_view("31x25")) ? 1 : 0]|[isnull(orbit_map_turn_view("25x19")) ? 1 : 0]", "1|0")
	// A pane wider than the view stretched to fit shows map past the view once the view grows at that zoom; a 25x15
	// view in a pane showing 30x17 tiles grew to 33x33 and left black wedges in the corners (Dream Seeker, 2026-12-19).
	var/list/wide_pane = orbit_map_turn_pane("1920x1088", 64)
	orbit_check("the pane's tiles come from its size and the drawn tile size", "[wide_pane[1]]|[wide_pane[2]]|[isnull(orbit_map_turn_pane(null, 64)) ? 1 : 0]|[isnull(orbit_map_turn_pane("1920x1088", 0)) ? 1 : 0]", "30|17|1|1")
	orbit_check("a wide pane grows the view to its own diagonal", "[orbit_map_turn_view("25x15")]|[orbit_map_turn_view("25x15", wide_pane)]|[orbit_map_turn_view("25x15", list(20, 10))]", "33x33|39x39|33x33")
	orbit_check("a view a turn grew is known again for tidying", "[orbit_map_turn_grown_from("39x39", "25x15") ? 1 : 0]|[orbit_map_turn_grown_from("28x29", "20x15") ? 1 : 0]|[orbit_map_turn_grown_from("31x25", "21x15") ? 1 : 0]|[orbit_map_turn_grown_from("21x15", "21x15") ? 1 : 0]", "1|1|0|0")
	var/datum/orbit_map_turn/seen_turn = new(null)
	seen_turn.base_view = "25x15"
	seen_turn.grown_view = "39x39"
	seen_turn.pane = wide_pane
	var/seen_wide = seen_turn.seen_view()
	seen_turn.pane = list(25, 15)
	var/seen_fit = seen_turn.seen_view()
	seen_turn.grown_view = null
	seen_turn.pane = wide_pane
	var/seen_square = seen_turn.seen_view()
	qdel(seen_turn)
	orbit_check("the sky is laid out for the whole pane while a grown view fills a wide one, and for the view otherwise", "[seen_wide]|[isnull(seen_fit) ? 1 : 0]|[isnull(seen_square) ? 1 : 0]", "30x17|1|1")
	orbit_check("a view is known again however it is written", "[orbit_map_turn_same_view(7, "15x15") ? 1 : 0]|[orbit_map_turn_same_view("27x27", 13) ? 1 : 0]|[orbit_map_turn_same_view("21x15", "27x27") ? 1 : 0]|[orbit_map_turn_same_view("21x15", null) ? 1 : 0]", "1|1|0|0")
	var/list/pad = orbit_map_turn_pad("21x15", "27x27")
	orbit_check("three tiles are added left and right, six below and above", "[pad[1]]|[pad[2]]", "96|192")
	orbit_check("grown: the middle of the screen is still the eye's tile", "[orbit_map_turn_tile_text(432, 432, "27x27", 0)]|[orbit_map_turn_tile_text(432, 496, "27x27", 90)]", "0,0,16,16|2,0,16,17")
	// The corner of the part the player sees (21x15 in the middle of 27x27) at heading 45: empty before, a sent tile now.
	var/list/grown_corner = orbit_map_turn_tile(96 + 672, 192 + 480, "27x27", -45)
	orbit_check("grown: the corner of what the player sees is a sent tile", "[grown_corner[1]],[grown_corner[2]]|[orbit_map_turn_sent(grown_corner[1], grown_corner[2], "27x27") ? 1 : 0]|[orbit_map_turn_sent(grown_corner[1], grown_corner[2], "21x15") ? 1 : 0]", "13,-2|1|0")
	var/uncovered = 0
	for (var/turn in 0 to 359 step 3)
		for (var/list/point in list(list(97, 193), list(768, 193), list(97, 672), list(768, 672), list(432, 193), list(97, 432)))
			// A pod half a tile off its tile, which is as far as a drift offset goes.
			var/list/there = orbit_map_turn_tile(point[1], point[2], "27x27", turn, 0, 0, 15, -16)
			if (!orbit_map_turn_sent(there[1], there[2], "27x27"))
				uncovered++
	orbit_check("grown: every edge of what the player sees is covered at every turn", uncovered, 0)
	// The same about a pod left where it is drawn, which carries the map twice as far off the middle: what the spare tiles are for.
	var/list/left_pad = orbit_map_turn_pad("21x15", orbit_map_turn_view("21x15"))
	var/uncovered_left = 0
	var/uncovered_tight = 0
	for (var/turn in 0 to 359 step 3)
		for (var/list/off in list(list(15, 15), list(-16, 15), list(15, -16), list(-16, -16)))
			for (var/list/point in list(list(1, 1), list(672, 1), list(1, 480), list(672, 480), list(336, 1), list(1, 240)))
				var/list/there = orbit_map_turn_tile(left_pad[1] + point[1], left_pad[2] + point[2], "29x29", turn, 0, 0, off[1], off[2], off[1], off[2])
				if (!orbit_map_turn_sent(there[1], there[2], "29x29"))
					uncovered_left++
				there = orbit_map_turn_tile(96 + point[1], 192 + point[2], "27x27", turn, 0, 0, off[1], off[2], off[1], off[2])
				if (!orbit_map_turn_sent(there[1], there[2], "27x27"))
					uncovered_tight++
	orbit_check("grown: about a pod left where it is drawn every edge is covered, which a tile to spare did not do", "[left_pad[1]]|[left_pad[2]]|[uncovered_left]|[uncovered_tight > 0 ? 1 : 0]", "128|224|0|1")
	orbit_check("grown: every tile is found again from where it is drawn", "[orbit_map_turn_round_trip(0, "27x27")]|[orbit_map_turn_round_trip(45, "27x27")]|[orbit_map_turn_round_trip(200, "27x27")]|[orbit_map_turn_round_trip(-30, "23x23")]", "0|0|0|0")
	orbit_check("the map control's zoom is read from the size the map is drawn at", "[orbit_map_turn_zoom("21x15", "1400x960", "1344x960")]|[orbit_map_turn_zoom("21x15", "1000x960", null)]|[orbit_map_turn_zoom("21x15", "1344x960", "1500x960")]|[orbit_map_turn_zoom("21x15", null, null)]", "2|[1000 / 672]|2|0")

	// The HUD in a grown view: what names an edge moves in by the tiles added there, the rest stays.
	orbit_check("an edge word moves in from its edge", "[orbit_map_turn_loc_shift("WEST+1:8,SOUTH", 96, 192)]|[orbit_map_turn_loc_shift("EAST-1:28,NORTH-1:-6", 96, 192)]|[orbit_map_turn_loc_shift("WEST:104,SOUTH:5", 96, 192)]", "WEST+3:40,SOUTH+5:32|EAST-5:60,NORTH-9:58|WEST+5:40,SOUTH+5:37")
	orbit_check("a strip from edge to edge covers what the player sees", orbit_map_turn_loc_shift("WEST,SOUTH to EAST,NORTH", 96, 192), "WEST+2:32,SOUTH+5:32 to EAST-4:32,NORTH-7:32")
	orbit_check("the middle, tile numbers and other maps are left alone", "[orbit_map_turn_loc_shift("CENTER", 96, 192)]|[orbit_map_turn_loc_shift("CENTER-7,CENTER-7", 96, 192)]|[orbit_map_turn_loc_shift("7:5,2:4", 96, 192)]|[orbit_map_turn_loc_shift("map2:1,1", 96, 192)]|[orbit_map_turn_loc_shift("NORTHWEST", 96, 192)]|[orbit_map_turn_loc_shift("WEST+1,SOUTH", 0, 0)]", "CENTER|CENTER-7,CENTER-7|7:5,2:4|map2:1,1|NORTHWEST|WEST+1,SOUTH")
	orbit_check("a word a tile into a border is not pushed a tile further out", orbit_map_turn_loc_shift("WEST:-70,SOUTH", 96, 192), "WEST+0:26,SOUTH+5:32")
	var/obj/screen/orbit_compass/dial = new()
	orbit_check("the compass is HUD: never on a turned plane, and moved in under the top of what the player sees", "[dial.plane == HUD_PLANE ? 1 : 0]|[(dial.plane in orbit_map_turn_planes()) ? 1 : 0]|[orbit_map_turn_loc_shift(dial.screen_loc, 96, 192)]", "1|0|CENTER:-16,NORTH-9:58")

	// The pod the map turns about.
	orbit_check("the turn brings the pod's drawn place to the middle", "[orbit_map_turn_drawn_text(orbit_map_turn_matrix(-90, 10, -6), 10, -6)]|[orbit_map_turn_drawn_text(orbit_map_turn_matrix(-90, 10, -6), 10, 26)]|[orbit_map_turn_drawn_text(orbit_map_turn_matrix(40, 10, -6, 3, 4), 10, -6)]", "0,0|-32,0|3,4")
	orbit_check("a square map is not shifted, a turned one wholly", "[orbit_map_turn_blend(0)]|[orbit_map_turn_blend(-6)]|[orbit_map_turn_blend(15)]|[orbit_map_turn_blend(170)]", "0|0.4|1|1")
	orbit_check("the middle of the screen is the pod", "[orbit_map_turn_tile_text(336, 240, "21x15", 90, 0, 0, 10, -6)]|[orbit_map_turn_tile_text(336, 240, "21x15", 0, 0, 0, 32, 0)]", "0,0,26,11|1,0,16,16")
	// Left where it is drawn: the pod's own place is under the same screen point at every turn, and nothing fades in.
	var/list/kept = list()
	for (var/turn in list(0, 90, 200, -45))
		var/list/there = orbit_map_turn_tile(336 + 40, 240 - 6, "21x15", turn, 0, 0, 40, -6, 40, -6)
		kept += "[there[1]],[there[2]]"
	orbit_check("a pod left where it is drawn stays under the same screen point", jointext(kept, "|"), "1,0|1,0|1,0|1,0")
	orbit_check("a turn that leaves the pod in place is not faded in, one that moves it is", "[orbit_map_turn_share(-6, 10, -5, 10, -5)]|[orbit_map_turn_share(0, 10, -5, 10, -5)]|[orbit_map_turn_share(-6, 10, -5, 0, 0)]", "1|1|0.4")
	orbit_check("the rider sees the pod upright once the map carries its whole turn", "[orbit_map_turn_shows_upright(-40, -40, 40) ? 1 : 0]|[orbit_map_turn_shows_upright(0, 0, 0) ? 1 : 0]|[orbit_map_turn_shows_upright(-40, -20, 40) ? 1 : 0]|[orbit_map_turn_shows_upright(0, 0, 40) ? 1 : 0]|[orbit_map_turn_shows_upright(180, 180, 180) ? 1 : 0]", "1|1|0|0|1")
	orbit_check("about a pod off its tile every tile is still found again", "[orbit_map_turn_round_trip(60, "21x15", 15, -16)]|[orbit_map_turn_round_trip(200, "27x27", -16, 9)]", "0|0")

	// Which picture a click was resolved on, and where it is sent.
	var/mob/living/human/eva_tester/H = new(locate(14, 14, 1))
	var/turf/eye = get_turf(H)
	var/turf/seen = locate(16, 14, 1)
	var/turf/flat = locate(14, 16, 1)
	orbit_check("a click the client read on a square picture is sent to the tile drawn there", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, flat, 336, 304)), "flat|16,14|14,16|[seen.type]@16,14|1")
	orbit_check("a click the client read on the turned picture is left alone", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, seen, 336, 304)), "client|16,14|14,16|[seen.type]@16,14|0")
	orbit_check("the client mode never moves a click", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "client", 0, 0, flat, 336, 304)), "flat|16,14|14,16|[flat.type]@14,16|0")
	orbit_check("at the middle both readings agree and nothing moves", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, eye, 336, 240)), "same|14,14|14,14|[eye.type]@14,14|0")
	var/turf/far_off = probe_off_station()
	orbit_check("a click matching neither reading is left alone", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, far_off, 336, 304)), "neither|16,14|14,16|[eye.type]@[far_off.x],[far_off.y]|0")
	var/obj/item/clothing/shoes/magboots/boots = new(seen)
	orbit_check("a moved click goes to the top thing on the tile", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, flat, 336, 304)), "flat|16,14|14,16|[boots.type]@16,14|1")
	orbit_check("the server mode remaps even a click the client got right", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "server", 0, 0, seen, 336, 304)), "client|16,14|14,16|[boots.type]@16,14|1")
	orbit_check("a thing reported on the seen tile counts as the turned picture", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, boots, 336, 304)), "client|16,14|14,16|[boots.type]@16,14|0")
	boots.mouse_opacity = 0
	orbit_check("a thing the mouse passes through is not picked", "[orbit_map_turn_pick(H, seen) == seen ? 1 : 0]", "1")
	qdel(boots)
	var/obj/structure/orbit_pod/P = new(locate(18, 13, 1))
	orbit_check("a pod's hull over the tile is picked", "[orbit_map_turn_pick(H, seen) == P ? 1 : 0]", "1")
	orbit_check("a pod reported from its far side still counts as the turned picture", orbit_map_turn_verdict(P, seen, flat), "client")
	P.step_x = 5
	P.step_y = -3
	var/list/pod_at = orbit_map_turn_pod_offset(locate(17, 13, 1), P)
	var/list/pod_followed = orbit_map_turn_pod_offset(locate(18, 13, 1), P, 5, -3)
	var/list/pod_far = orbit_map_turn_pod_offset(null, P)
	orbit_check("a pod is drawn its tile and its drift offset from the eye", "[pod_at[1]],[pod_at[2]]|[pod_followed[1]],[pod_followed[2]]|[pod_far[1]],[pod_far[2]]", "37,-3|0,0|0,0")
	var/list/no_pod = orbit_map_turn_pod_offset(eye, null)
	orbit_check("with no pod the map turns about the middle", "[no_pod[1]],[no_pod[2]]", "0,0")
	orbit_check("a click is worked out about the pod", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -90, "auto", 0, 0, flat, 336, 304, 64, 0)), "flat|18,14|14,16|[P.type]@18,13|1")
	qdel(P)
	var/turf/far = locate(24, 21, 1)
	orbit_check("a click in an empty corner goes to nothing", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "21x15", -45, "auto", 0, 0, far, 672, 480)), "flat|none|24,21|none|1")
	var/turf/grown_seen = locate(14 + 13, 14 - 2, 1)
	orbit_check("in a grown view a click in that corner goes to the tile drawn there", orbit_map_turn_found_text(orbit_map_turn_resolve(H, eye, "27x27", -45, "auto", 0, 0, far, 768, 672)), "flat|27,12|24,21|[grown_seen.type]@27,12|1")

	// The plane masters. With no HUD every world plane gets one of its own.
	var/datum/orbit_map_turn/T = new(null)
	orbit_check("the turn is drawn on every world plane", "[T.draw(H, -30, 0) ? 1 : 0]|[T.angle]|[T.own.len]|[T.turned.len]", "1|-30|[length(orbit_map_turn_planes())]|[length(orbit_map_turn_planes())]")
	var/obj/screen/game = T.own["[GAME_PLANE]"]
	var/obj/screen/space = T.own["[SPACE_PLANE]"]
	orbit_check("each master carries the same turn and keeps the mouse", "[orbit_sky_matrix_text(game.transform)]|[orbit_sky_matrix_text(space.transform)]|[game.mouse_opacity]|[game.plane]|[(game.appearance_flags & PLANE_MASTER) ? 1 : 0]", "[orbit_sky_matrix_text(orbit_map_turn_matrix(-30))]|[orbit_sky_matrix_text(orbit_map_turn_matrix(-30))]|1|[GAME_PLANE]|1")
	orbit_check("the sky's own plane, the HUD and the backdrop are not turned", "[(PARALLAX_PLANE in orbit_map_turn_planes()) ? 1 : 0]|[(HUD_PLANE in orbit_map_turn_planes()) ? 1 : 0]|[(VOID_BACKDROP_PLANE in orbit_map_turn_planes()) ? 1 : 0]|[(WEATHER_ROOF_PLANE in orbit_map_turn_planes()) ? 1 : 0]", "0|0|0|0")
	orbit_check("nothing is sent while nothing changes", "[T.draw(H, -30, 10) ? 1 : 0]|[T.draw(H, 330, 10) ? 1 : 0]", "0|0")
	orbit_check("a long turn ends on the new angle", "[T.draw(H, 150, 10) ? 1 : 0]|[T.angle]|[T.angle_now()]|[orbit_sky_matrix_text(game.transform)]", "1|150|-30|[orbit_sky_matrix_text(orbit_map_turn_matrix(150))]")
	orbit_check("a turn in hand ends where it was aimed", "[T.draw(H, 150, 10, 9, -4) ? 1 : 0]|[T.pivot_x]", "0|0")
	orbit_check("a turn with no time is there at once", "[T.draw(H, 0, 0) ? 1 : 0]|[T.angle_now()]|[orbit_sky_matrix_text(game.transform)]", "1|0|1,0,0,0,1,0")
	// The pod's own turn has no animation, so the map follows it tick by tick: no time, about the pod.
	orbit_check("the map turns about the pod at once", "[T.draw(H, -30, 0, 8, -4) ? 1 : 0]|[T.angle_now()]|[orbit_sky_matrix_text(game.transform)]", "1|-30|[orbit_sky_matrix_text(orbit_map_turn_matrix(-30, 8, -4))]")
	orbit_check("a pod that only drifted is drawn at once, whatever time a turn would take", "[T.draw(H, -30, 10, 9, -4) ? 1 : 0]|[T.angle_now()]|[orbit_sky_matrix_text(game.transform)]|[orbit_sky_matrix_text(space.transform)]", "1|-30|[orbit_sky_matrix_text(orbit_map_turn_matrix(-30, 9, -4))]|[orbit_sky_matrix_text(orbit_map_turn_matrix(-30, 9, -4))]")
	orbit_check("a slight turn shifts the map a share of the way", "[T.draw(H, -6, 0, 10, -5) ? 1 : 0]|[orbit_sky_matrix_text(game.transform)]", "1|[orbit_sky_matrix_text(orbit_map_turn_matrix(-6, 4, -2))]")
	orbit_check("a turn that leaves the pod off the middle is drawn so", "[T.draw(H, -30, 0, 8, -4, 8, -4) ? 1 : 0]|[orbit_map_turn_drawn_text(game.transform, 8, -4)]", "1|8,-4")
	// The HUD while the view is grown (no client here, so on a list standing for its screen).
	var/obj/screen/slot = new()
	slot.screen_loc = "WEST:104,SOUTH:5"
	var/obj/screen/worn = new()
	var/obj/screen/cross = new()
	cross.screen_loc = "12:3,9:-4"
	// A pod's panel is laid out in tile numbers; it keeps its corner of the view the player sees.
	var/obj/screen/orbit_panel/panel_tile = new()
	panel_tile.screen_loc = "14,14"
	T.pad_x = 96
	T.pad_y = 192
	var/first_sweep = T.shift_hud(list(slot, cross, dial, panel_tile))
	worn.screen_loc = slot.screen_loc // An item put in the slot takes the slot's place as it stands.
	var/second_sweep = T.shift_hud(list(slot, worn, cross, dial, panel_tile))
	orbit_check("a sweep moves the HUD in once, and what follows the pointer not at all", "[first_sweep]|[second_sweep]|[slot.screen_loc]|[worn.screen_loc]|[cross.screen_loc]|[dial.screen_loc]|[panel_tile.screen_loc]", "3|0|WEST+5:40,SOUTH+5:37|WEST+5:40,SOUTH+5:37|12:3,9:-4|CENTER:-16,NORTH-9:58|17,20")
	T.restore_hud(list(worn))
	orbit_check("dropping the view back puts the HUD back", "[slot.screen_loc]|[worn.screen_loc]|[dial.screen_loc]|[panel_tile.screen_loc]|[T.hud_shifts.len]|[T.hud_moved.len]", "WEST:104,SOUTH:5|WEST:104,SOUTH:5|CENTER:-16,NORTH-1:-6|14,14|0|0")
	qdel(panel_tile)
	T.pad_x = 0
	T.pad_y = 0
	// Switching off (seen in Dream Seeker, 2026-12-07: the map drawn smaller, black down the right). What follows the pointer is
	// written in tile numbers of the grown view; left there when the view drops, it lies past the smaller view and the client adds a border.
	orbit_check("a label left at the pointer in the grown view is two tiles past the 21x15 view", jointext(orbit_sky_spill("23:5,14:3", 32, 32, "21x15"), ","), "2,0")
	orbit_check("tile numbers move by the tiles a grown view adds, and back", "[orbit_map_turn_loc_tiles("19:5,7:3", 4, 7, "29x29")]|[orbit_map_turn_loc_tiles("23:5,14:3", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("20,9 to 26,9", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("29:31,2", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("3,29", -4, -7, "21x15")]", "23:5,14:3|19:5,7:3|16,2 to 21,2|21:31,1|1,15")
	orbit_check("edge words, the middle and other maps are not tile numbers", "[orbit_map_turn_loc_tiles("WEST+3:40,SOUTH+5:32", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("CENTER-7,CENTER-7", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("map2:1,1", -4, -7, "21x15")]|[orbit_map_turn_loc_tiles("7:5,2:4", 0, 0)]", "WEST+3:40,SOUTH+5:32|CENTER-7,CENTER-7|map2:1,1|7:5,2:4")
	var/list/off_results = list()
	for (var/off_view in list("21x15", "15x15"))
		var/off_grown = orbit_map_turn_view(off_view)
		var/list/off_pad = orbit_map_turn_pad(off_view, off_grown)
		var/list/off_grown_size = getviewsize(off_grown)
		var/datum/orbit_map_turn/off_turn = new(null)
		off_turn.pad_x = off_pad[1]
		off_turn.pad_y = off_pad[2]
		off_turn.base_view = off_view
		off_turn.grown_view = off_grown
		var/list/off_screen = list()
		// The HUD as a sweep left it, the sky, and three things written at the pointer by the far corner of what the player sees.
		for (var/off_loc in list("EAST-1:28,SOUTH:5", "WEST:4,NORTH-1", initial(dial.screen_loc), "WEST:2,NORTH:-2"))
			var/obj/screen/off_tile = new()
			off_tile.screen_loc = off_loc
			off_screen += off_tile
		off_turn.shift_hud(off_screen)
		off_screen += new /obj/screen/orbit_sky/stars()
		off_screen += new /obj/screen/orbit_sky/limb()
		var/off_x = off_grown_size[1] - off_pad[1] / 32
		var/off_y = off_grown_size[2] - off_pad[2] / 32
		for (var/off_loc in list("[off_x - 2]:5,[off_y - 1]:3", "[off_x]:0,[off_y]:0", "[off_x - 3],[off_y] to [off_x],[off_y]"))
			var/obj/screen/off_tile = new()
			off_tile.screen_loc = off_loc
			off_screen += off_tile
		var/off_before = length(orbit_map_turn_borders(off_screen, off_view))
		var/off_in_grown = length(orbit_map_turn_borders(off_screen, off_grown))
		off_turn.restore_hud(off_screen)
		var/obj/screen/off_first = off_screen[1]
		var/obj/screen/off_label = off_screen[off_screen.len - 2]
		var/list/off_base = getviewsize(off_view)
		off_results += "[off_in_grown]|[off_before]|[length(orbit_map_turn_borders(off_screen, off_view))]|[off_first.screen_loc]|[off_label.screen_loc == "[off_base[1] - 2]:5,[off_base[2] - 1]:3" ? 1 : 0]|[off_turn.hud_shifts.len]"
		for (var/obj/screen/off_tile in off_screen)
			qdel(off_tile)
		qdel(off_turn)
	orbit_check("switched off, nothing on the screen lies past the 21x15 or the 15x15 view: no border, so the map stretches to fit again", jointext(off_results, " / "), "0|3|0|EAST-1:28,SOUTH:5|1|0 / 0|3|0|EAST-1:28,SOUTH:5|1|0")
	var/datum/orbit_map_turn/direct = new(null)
	direct.hold = TRUE
	direct.angle = 30
	qdel(direct)
	orbit_check("deleted directly with nobody to tell, a turn leaves nothing in hand", "[isnull(direct.owner) ? 1 : 0]|[isnull(direct.grown_view) ? 1 : 0]|[isnull(direct.sweep_timer) ? 1 : 0]|[direct.own.len]", "1|1|1|0")
	qdel(slot)
	qdel(worn)
	qdel(cross)
	qdel(dial)
	orbit_check("the view is only grown for a client, and the modes are named", "[isnull(T.grown_view) ? 1 : 0]|[T.centre]|[T.grow]|[findtext(T.report(), "Turning about: the pod") ? 1 : 0]", "1|tile|1|1")
	var/obj/structure/orbit_pod/ridden = new(locate(20, 20, 1))
	ridden.set_orbit_heading(40)
	ridden.orbit_drift_drawn()
	orbit_map_turn_follow(H, TRUE)
	orbit_check("a pod with no rider, and a rider with no client, turn nobody's map", "[ridden.orbit_heading]|[isnull(H.client) ? 1 : 0]", "40|1")
	orbit_map_turn_rider(H)
	orbit_check("a turn made by hand is never dropped as a rider's own, and a body with no client gets none", "[T.auto ? 1 : 0]|[isnull(H.client) ? 1 : 0]", "0|1")
	// The pod as its rider sees it: an image in place of the sprite, on a plane nothing turns, that ignores the pod's own turn.
	T.show_pod(ridden)
	var/image/upright = T.pod_image
	orbit_check("the rider's pod is an image over the pod in place of its sprite", "[upright.loc == ridden ? 1 : 0]|[upright.override]|[upright.icon_state]|[upright.layer]|[upright.pixel_x],[upright.pixel_y]", "1|1|module_pod|[ridden.layer]|0,0")
	orbit_check("it takes no turn: not the pod's, and its plane has no master", "[(upright.appearance_flags & RESET_TRANSFORM) ? 1 : 0]|[orbit_sky_matrix_text(upright.transform)]|[orbit_sky_matrix_text(ridden.transform) == orbit_sky_matrix_text(matrix()) ? 1 : 0]|[upright.plane]|[(upright.plane in orbit_map_turn_planes()) ? 1 : 0]|[upright.plane < HUD_PLANE && upright.plane > PARALLAX_PLANE && upright.plane < FLOOR_PLANE ? 1 : 0]", "1|1,0,0,0,1,0|0|[ORBIT_POD_UPRIGHT_PLANE]|0|1")
	ridden.firing_until = world.time + 6
	ridden.update_icon()
	T.show_pod(ridden)
	orbit_check("it shows the thrusters firing, and is the same image", "[upright.icon_state]|[T.pod_image == upright ? 1 : 0]", "module_pod_firing|1")
	T.pod_mode = "offset"
	T.show_pod(ridden)
	orbit_check("asked to, the image carries the pod's pixel offsets itself", "[upright.pixel_x],[upright.pixel_y]|[T.pod_image == upright ? 1 : 0]", "[ridden.pixel_x],[ridden.pixel_y]|1")
	T.pod_mode = "image"
	T.show_pod(ridden)
	orbit_check("and by default leaves them to the pod", "[upright.pixel_x],[upright.pixel_y]", "0,0")
	// The rider as they see themselves: an image in place of their mob, on the upright pod's plane over it, on its middle.
	H.loc = ridden.loc
	H.set_dir(EAST)
	var/rider_plane = H.plane
	T.show_rider(H, ridden)
	var/image/stood = T.rider_image
	orbit_check("the rider is an image over their own mob in place of its sprite", "[stood.loc == H ? 1 : 0]|[stood.override]|[stood.plane]|[stood.layer > upright.layer ? 1 : 0]|[stood.pixel_x],[stood.pixel_y]|[T.rider_timer ? 1 : 0]", "1|1|[ORBIT_POD_UPRIGHT_PLANE]|1|0,0|1")
	orbit_check("it takes no turn and faces the pod's forward, and the mob itself is as it was", "[(stood.appearance_flags & RESET_TRANSFORM) ? 1 : 0]|[orbit_sky_matrix_text(stood.transform)]|[stood.dir]|[H.dir]|[H.plane == rider_plane ? 1 : 0]|[(stood.plane in orbit_map_turn_planes()) ? 1 : 0]", "1|1,0,0,0,1,0|[NORTH]|[EAST]|1|0")
	orbit_check("it has the mob's look", "[stood.icon == H.icon ? 1 : 0]|[stood.icon_state == H.icon_state ? 1 : 0]|[stood.overlays.len == H.overlays.len ? 1 : 0]|[T.rider_look == H.appearance ? 1 : 0]", "1|1|1|1")
	var/rider_was = T.rider_look
	T.show_rider(H, ridden)
	orbit_check("a look that has not changed is not taken again", "[T.rider_look == rider_was ? 1 : 0]|[T.rider_image == stood ? 1 : 0]", "1|1")
	var/rider_overlays = H.overlays.len
	H.overlays += image('icons/obj/orbit_pod.dmi', "module_pod")
	H.set_dir(SOUTH)
	var/rider_stale = (T.rider_look != H.appearance)
	T.show_rider(H, ridden)
	orbit_check("a new look (something worn, another facing) is taken at the next look, still upright and facing forward", "[rider_stale ? 1 : 0]|[T.rider_look == H.appearance ? 1 : 0]|[stood.overlays.len - rider_overlays]|[stood.dir]|[stood.override]|[stood.plane]|[(stood.appearance_flags & RESET_TRANSFORM) ? 1 : 0]|[T.rider_image == stood ? 1 : 0]", "1|1|1|[NORTH]|1|[ORBIT_POD_UPRIGHT_PLANE]|1|1")
	H.overlays.Cut(rider_overlays + 1)
	// On the pod's middle: the mob's own offsets are taken back, and the two drift as one.
	H.pixel_x = 5
	H.pixel_y = -3
	ridden.step_x = 7
	H.step_x = 7
	T.show_rider(H, ridden)
	orbit_check("it stands on the pod's middle whatever the mob's own offsets", "[stood.pixel_x],[stood.pixel_y]|[jointext(orbit_map_turn_rider_offset(H, ridden), ",")]", "-5,3|-5,3")
	H.step_x = 0
	H.loc = get_step(ridden.loc, WEST)
	T.show_rider(H, ridden)
	orbit_check("and wherever the mob is filed", "[stood.pixel_x],[stood.pixel_y]|[jointext(orbit_map_turn_rider_offset(null, ridden), ",")]", "34,3|0,0")
	H.pixel_x = 0
	H.pixel_y = 0
	H.loc = ridden.loc
	ridden.step_x = 0
	T.rider_mode = FALSE
	T.show_rider(H, ridden)
	orbit_check("switched off alone, the rider is their own sprite and nothing looks for a new one", "[isnull(T.rider_image) ? 1 : 0]|[isnull(stood.loc) ? 1 : 0]|[isnull(T.rider_timer) ? 1 : 0]|[isnull(T.rider_look) ? 1 : 0]|[findtext(T.report(), "upright rider: off") ? 1 : 0]", "1|1|1|1|1")
	T.rider_mode = TRUE
	T.show_rider(H, ridden)
	stood = T.rider_image
	T.show_rider(H, null)
	orbit_check("it goes when the pod's image does", "[isnull(T.rider_image) ? 1 : 0]|[isnull(stood.loc) ? 1 : 0]|[isnull(T.rider_timer) ? 1 : 0]", "1|1|1")
	T.show_rider(H, ridden)
	stood = T.rider_image
	// No client here, as when one leaves: the look that runs on a timer takes the image away itself.
	T.rider_look_again()
	orbit_check("and when nobody is left to see it", "[isnull(T.rider_image) ? 1 : 0]|[isnull(stood.loc) ? 1 : 0]|[isnull(T.rider_timer) ? 1 : 0]", "1|1|1")
	T.show_rider(H, ridden)
	stood = T.rider_image
	T.show_pod(null)
	orbit_check("let go, the image is gone and the pod is its own sprite again", "[isnull(T.pod_image) ? 1 : 0]|[isnull(upright.loc) ? 1 : 0]", "1|1")
	// The view is kept for a whole ride, square to the map or not.
	var/datum/orbit_map_turn/still = new(null)
	var/list/keeps = list(still.wants_view())
	still.hold = TRUE
	keeps += still.wants_view()
	still.grow = FALSE
	keeps += still.wants_view()
	still.grow = TRUE
	still.hold = FALSE
	still.angle = 90
	keeps += still.wants_view()
	still.angle = 0
	orbit_check("the view stays grown for a whole ride, even square, and while the map is turned", jointext(keeps, "|"), "0|1|0|1")
	orbit_check("with no client no turn waits for a view", "[still.view_pending() ? 1 : 0]", "0")
	qdel(still)
	qdel(ridden)
	orbit_check("with no client nothing asks for a test heading", "[isnull(orbit_map_turn_test_heading(H)) ? 1 : 0]|[isnull(H.client) ? 1 : 0]", "1|1")
	qdel(T)
	orbit_check("switched off it leaves no master behind", "[T.own.len]|[T.turned.len]", "0|0")
	orbit_check("nor the rider's image", "[isnull(T.rider_image) ? 1 : 0]|[isnull(stood.loc) ? 1 : 0]|[isnull(T.rider_timer) ? 1 : 0]", "1|1|1")
	qdel(H)

