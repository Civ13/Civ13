// Ships between worlds (code/modules/naval/ship_crossing.dm,
// docs/ship-crossing.md): a built hull is packed as a record, taken off the
// water, checked as a travel payload, and built again from the record off
// the far side of the map with her mast, chest and deck cargo; the crew of a
// voyage find her there.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe
	edge_crossing_z = 2
/obj/map_metadata/naval_probe/New()
	return
/obj/map_metadata/nomads/ocean/atlantic/probe/New()
	return
/obj/map_metadata/naval_probe/is_node_done(faction, node_id)
	return naval_research_done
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

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

/proc/count_in(turf/T, path)
	. = 0
	for (var/atom/movable/M in T)
		if (istype(M, path))
			.++

/proc/probe_payload(list/ship, voyage = "v-1")
	var/list/P = list("v" = 1, "kind" = "character", "owner" = "probeowner", "name" = "Probe Sailor", "gender" = MALE, "age" = 30,
		"look" = list(), "skills" = list(), "nutrition" = 400, "water" = 400, "items" = list(), "voyage" = voyage)
	if (ship)
		P["ship"] = ship
	return json_encode(P)

/proc/naval_checks()
	naval_fixture()
	// ---- The Gull: 4 x 3 planks on the deep sea, a rigged mast, a chest, a crowbar ----
	for (var/x = 40, x <= 43, x++)
		for (var/y = 30, y <= 32, y++)
			hull_lay(x, y)
	// Steered by a steering oar and rowed from a bench (rowing_bench.dm).
	var/obj/structure/hull_tiller/tiller = new /obj/structure/hull_tiller/steering_oar(locate(41, 31, 2))
	naval_check(isnull(tiller.commission("Gull", EAST)) && tiller.craft, "the Gull is commissioned")
	var/obj/structure/bed/chair/wood/rowing_bench/bench = new(locate(43, 31, 2))
	bench.set_dir(NORTH)
	var/obj/structure/vehicleparts/movement/sail/premade/mast = new(locate(42, 31, 2))
	naval_check(mast.sails, "her mast is rigged")
	var/obj/structure/closet/crate/chest = new(locate(40, 30, 2))
	for (var/atom/movable/A in chest)
		qdel(A)
	var/obj/item/stack/material/wood/planks = new(chest, 20)
	naval_check(planks.loc == chest, "twenty planks are stowed in the chest")
	new /obj/item/weapon/crowbar(locate(43, 32, 2))
	var/obj/item/stack/material/wood/water_planks = new(locate(46, 31, 2), 5)

	// ---- Packing ----
	// A structure goes whole (ship_crossing_cargo.dm); an animal somebody plays never does.
	var/obj/structure/probe_rock/rock = new(locate(43, 30, 2))
	var/mob/living/simple_animal/goat/played = new(locate(42, 30, 2))
	played.ckey = "probegoatplayer"
	var/refusal = sea_crossing_pack(tiller)
	naval_check(istext(refusal) && findtext(refusal, "is somebody") && !findtext(refusal, "probe rock"), "an animal somebody plays keeps her in port and is named, a rock does not ([refusal])")
	played.ckey = null
	qdel(played)
	qdel(rock)
	// Her ledger and how her sail is carried cross with her (hull_ledger.dm, hull_rigging.dm).
	var/datum/hull_ledger/ledger = tiller.craft.ledger
	naval_check(!isnull(ledger), "she keeps a hull ledger")
	if (ledger)
		ledger.water = 3
		ledger.seams = 0.5
		ledger.old_anchor = FALSE
	mast.canvas = SAIL_REEFED
	mast.torn = TRUE
	// Her rigging's chafe goes too: an eighth field the check once refused,
	// which failed every crossing by a ship with a mast (Val, 2026-12-02).
	mast.chafe = 0.4
	var/list/packed = sea_crossing_pack(tiller)
	naval_check(islist(packed), "with it ashore she packs ([istext(packed) ? packed : "ok"])")
	var/list/R = islist(packed) ? packed["record"] : list()
	var/list/crew = islist(packed) ? packed["crew"] : list()
	naval_check(length(R["tiles"]) == 12 && R["name"] == "Gull" && R["dir"] == EAST && !crew.len, "the record holds her 12 tiles, her name and heading, and no crew")
	naval_check(sea_crossing_record_ok(R), "the record is a valid record")
	var/text = json_encode(R)
	naval_check(findtext(text, "/obj/structure/vehicleparts/movement/sail/premade") && findtext(text, "stack:wood") && findtext(text, "/obj/item/weapon/crowbar"), "the mast, the planks in the chest and the crowbar are in it")
	naval_check(findtext(text, "/obj/structure/bed/chair/wood/rowing_bench") && R["helm"] == "/obj/structure/hull_tiller/steering_oar", "so are her rowing bench and her steering oar")

	// ---- Bad records ----
	var/list/bad = json_decode(text)
	for (var/list/tile in bad["tiles"])
		for (var/list/E in tile[3])
			if (E[1] == "s")
				E[8] = 2
	naval_check(!sea_crossing_record_ok(bad), "a record with a sail chafed past worn through is refused")
	bad = json_decode(text)
	var/list/first_tile = bad["tiles"][1]
	first_tile[3] = list(list("c", "/obj/structure/probe_rock", 2, 100))
	naval_check(!sea_crossing_record_ok(bad), "a record naming a type that is not a floor is refused")
	bad = json_decode(text)
	bad["tiles"] += list(list(0, 0, list(list("c", "/obj/covers/repairedfloor/ship", 2, 100))))
	naval_check(!sea_crossing_record_ok(bad), "a record with the same tile twice is refused")
	bad = json_decode(text)
	for (var/list/tile in bad["tiles"])
		for (var/list/E in tile[3])
			if (E[1] == "k")
				E[4] = list(list("stack:wood", 99999))
	naval_check(!sea_crossing_record_ok(bad), "a chest with more planks than a stack holds is refused")
	bad = json_decode(text)
	bad["helm"] = "/obj/structure/probe_rock"
	naval_check(!sea_crossing_record_ok(bad), "a helm that is not a tiller is refused")

	// ---- As a payload ----
	naval_check(islist(region_travel_decode(probe_payload(R))), "a crew member carrying her decodes")
	naval_check(islist(region_travel_decode(probe_payload(null))), "a crew member without her decodes")
	naval_check(!region_travel_decode(probe_payload(bad)), "a payload with a bad ship is refused")
	var/long_text = probe_payload(null)
	// Past a character's cap (128 KiB) but within a ship carrier's (384 KiB).
	long_text = copytext(long_text, 1, length(long_text)) + ",\"pad\":\"[jointext(new /list(140000), "x")]\"}"
	naval_check(!region_travel_decode(long_text), "a long payload without a ship is refused")

	// ---- Off the water ----
	var/turf/pivot = get_turf(tiller)
	sea_crossing_strip(tiller)
	qdel(tiller)
	var/left = 0
	for (var/x = 40, x <= 43, x++)
		for (var/y = 30, y <= 32, y++)
			var/turf/T = locate(x, y, 2)
			left += count_in(T, /obj/covers) + count_in(T, /obj/structure) + count_in(T, /obj/item)
	naval_check(!left && !crafts.len, "stripped, nothing of her is left on the water ([left])")
	naval_check(sea_crossing_water(pivot), "her water is open sea again")
	naval_check(water_planks.loc == locate(46, 31, 2), "planks floating beside her are not taken")

	// ---- The far side ----
	var/list/offsets = list()
	for (var/list/tile in R["tiles"])
		offsets += list(list(tile[1], tile[2]))
	var/turf/anchorage = sea_crossing_anchorage(offsets, list(EAST))
	naval_check(anchorage && anchorage.x >= world.maxx - 64 && anchorage.x > 50 && anchorage.z == 2, "an anchorage is found off the east edge ([anchorage ? "[anchorage.x],[anchorage.y],[anchorage.z]" : "none"])")
	var/turf/landward = sea_crossing_anchorage(offsets, list(WEST))
	naval_check(landward && landward.x > 20, "off the west the sand is passed over for the first deep water ([landward ? landward.x : "none"])")
	var/obj/structure/hull_tiller/built = sea_crossing_build(R, anchorage, "v-1")
	naval_check(built && built.craft && built.craft.name == "Gull" && built.craft.anchored, "she is built, named and at anchor")
	var/datum/craft_body/built/B = built ? built.body() : null
	naval_check(B && B.tile_count() == 12 && B.heading() == EAST, "her hull is 12 tiles, bow east")
	var/turf/mast_turf = locate(anchorage.x + 1, anchorage.y, 2)
	var/obj/structure/vehicleparts/movement/sail/new_mast = locate() in mast_turf
	naval_check(new_mast && new_mast.sails, "her mast stands rigged where it stood")
	naval_check(new_mast && new_mast.canvas == SAIL_REEFED && new_mast.torn, "its sail is still reefed and still torn")
	naval_check(new_mast && abs(new_mast.chafe - 0.4) < 0.001, "and its rigging is as chafed as it was ([new_mast ? new_mast.chafe : "no mast"])")
	var/datum/hull_ledger/arrived = built && built.craft ? built.craft.ledger : null
	naval_check(arrived && arrived.water == 3 && arrived.seams == 0.5 && !arrived.old_anchor, "her bilge water and her seams crossed with her ([arrived ? "[arrived.water] [arrived.seams]" : "no ledger"])")
	var/list/old_record = json_decode(json_encode(R))
	old_record -= "ledger"
	naval_check(sea_crossing_record_ok(old_record), "a record from before ledgers crossed is still a valid record")
	var/list/bad_ledger = json_decode(json_encode(R))
	bad_ledger["ledger"] = list("water" = "lots")
	naval_check(!sea_crossing_record_ok(bad_ledger), "a ledger that is not numbers is refused")
	var/turf/chest_turf = locate(anchorage.x - 1, anchorage.y - 1, 2)
	var/obj/structure/closet/crate/new_chest = locate() in chest_turf
	var/obj/item/stack/material/wood/new_planks = new_chest ? locate() in new_chest : null
	naval_check(new_planks && new_planks.amount == 20 && length(new_chest.contents) == 1, "her chest holds exactly the twenty planks")
	naval_check(locate(/obj/item/weapon/crowbar) in locate(anchorage.x + 2, anchorage.y + 1, 2), "the crowbar lies where it lay")
	var/obj/structure/bed/chair/wood/rowing_bench/new_bench = locate() in locate(anchorage.x + 2, anchorage.y, 2)
	naval_check(new_bench && new_bench.dir == NORTH && istype(built, /obj/structure/hull_tiller/steering_oar), "her bench is where it stood, facing as it faced, and she is steered by her oar")
	naval_check(sea_crossing_ship("v-1") == built && !sea_crossing_ship("v-2"), "her crew find her by the voyage")
	naval_check(isnull(sea_crossing_build(R, anchorage, "v-3")), "she is not built twice on the same water")

	// ---- Arrivals ----
	var/list/crewman = region_travel_decode(probe_payload(null))
	var/turf/aboard = sea_crossing_arrival_turf(crewman, TRUE)
	naval_check(aboard && B && B.contains(aboard), "a crew member of her voyage comes aboard her")
	var/list/carrier = region_travel_decode(probe_payload(R, "v-9"))
	var/turf/second = sea_crossing_arrival_turf(carrier, TRUE)
	var/obj/structure/hull_tiller/other = sea_crossing_ship("v-9")
	var/datum/craft_body/built/OB = other ? other.body() : null
	naval_check(other && other != built && second && second.z == 2 && OB && OB.contains(second), "the carrier of another voyage builds her ship on the surface and comes aboard")
	naval_check(isnull(sea_crossing_arrival_turf(list("name" = "x"), TRUE)), "a traveller of no voyage is left to the trails")

// Pack on one coast and use the production region arrival on the other.
/// Exercises a powered two-deck hull and a refusal without altering its source.
/proc/naval_wired_crossing()
	for (var/x in 49 to 51)
		for (var/y in 17 to 19)
			hull_lay(x, y)
	var/turf/source = locate(49, 17, 2)
	var/obj/structure/hull_tiller/helm = new(locate(50, 18, 2))
	var/refusal = helm.commission("Wired Gull", EAST)
	var/datum/craft_body/built/hull = helm.body()
	new /obj/structure/roof_support(source)
	var/obj/roof/roof = building_construct_roof(source, /obj/roof/wood, null)
	naval_check(!refusal && hull && roof && loft_at(source, 1) && hull.upper_tile_count() == 1, "the wired hull has an upper deck, a storey of her own tile ([refusal])")
	if (refusal || !roof)
		return
	// A spare barrel and an unconnected engine occupy the upper deck, not
	// the fuel port at the same coordinates on the main deck.
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/spare = new(source)
	spare.loft_item_put_up(1)
	var/obj/structure/engine/internal/diesel/spare_engine = new(source)
	spare_engine.anchored = TRUE
	spare_engine.storey_fitting_put(1)
	var/obj/structure/engine/internal/diesel/engine = new(source)
	engine.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(source)
	tank.reagents.add_reagent("diesel", 61, safety = TRUE)
	engine.fueltank = tank
	// The lamp and its cable are fittings of her upper deck, on the same tile.
	var/obj/structure/lamp/lamp_small/lamp = new(source)
	lamp.storey_fitting_put(1)
	var/obj/structure/cable/base = new(source)
	var/obj/structure/cable/head = new(source)
	head.storey_fitting_put(1)
	base.connections |= engine
	engine.connections |= base
	head.connections |= lamp
	lamp.powersource = head
	// Only a pair of cable risers joins her deck's cable to her upper deck's.
	var/obj/item/connector/riser/deck_riser = new(source)
	deck_riser.anchored = TRUE
	var/obj/item/connector/riser/upper_riser = new(source)
	upper_riser.loft_item_put_up(1)
	upper_riser.anchored = TRUE
	deck_riser.connect_cables()
	upper_riser.connect_cables()
	naval_check(!(head in base.connections) && (head in base.riser_links), "a riser pair joins the deck cable to the upper deck cable")
	var/mob/living/human/H = new /mob/living/human/naval_probe(source)
	engine.turn_on(H)
	lamp.do_light()
	naval_check(engine.on && lamp.light_range && base.powerflow == engine.maxpower, "her fueled engine powers the lamp on her upper deck")
	qdel(H)

	var/obj/structure/cable/foreign = new(locate(48, 17, 2))
	foreign.connections |= base
	base.connections |= foreign
	var/refused = sea_crossing_pack(helm)
	naval_check(istext(refused) && findtext(refused, "off-ship") && lamp.draw_cable_power() && (foreign in base.connections), "a shore lead causes refusal and leaves the source circuit intact")
	qdel(foreign)
	engine.on = FALSE
	engine.power_off_connections()
	var/packed = sea_crossing_pack(helm)
	var/list/record = islist(packed) ? packed["record"] : null
	naval_check(record && record["v"] == 2 && sea_crossing_record_ok(record), "the powered hull packs with a validated electrical graph ([istext(packed) ? packed : "ok"])")
	if (!record)
		return
	var/list/missing_graph = record.Copy()
	missing_graph -= "wiring"
	naval_check(!sea_crossing_record_ok(missing_graph), "a wired record cannot pass validation without its circuit")
	var/list/wired_offsets = list()
	for (var/list/tile in record["tiles"])
		wired_offsets += list(list(tile[1], tile[2]))
	var/turf/obstruction = locate(59, 17, 3)
	obstruction.ChangeTurf(/turf/wall/rockwall)
	naval_check(sea_crossing_fits(wired_offsets, 60, 18, 2), "rock on the level above no longer refuses her a berth: her upper deck is on her own tiles")
	var/list/P = region_travel_decode(probe_payload(record, "wired-voyage"))
	var/turf/arrival = sea_crossing_arrival_turf(P, TRUE)
	var/obj/structure/hull_tiller/new_helm = sea_crossing_ship("wired-voyage")
	naval_check(arrival && new_helm && new_helm != helm && helm.body()?.contains(source), "ordinary destination arrival commissions another hull and leaves the test source untouched")
	if (!new_helm)
		return
	var/turf/new_source = locate(new_helm.x - 1, new_helm.y - 1, new_helm.z)
	var/obj/structure/engine/internal/diesel/new_engine
	var/obj/structure/engine/internal/diesel/new_spare_engine
	for (var/obj/structure/engine/internal/diesel/E in new_source)
		if (storey_of(E) == 1)
			new_spare_engine = E
		else
			new_engine = E
	var/obj/structure/lamp/lamp_small/new_lamp = locate() in new_source
	var/obj/structure/cable/new_base = null
	var/obj/structure/cable/new_head = null
	for (var/obj/structure/cable/K in new_source)
		if (storey_of(K) == 1)
			new_head = K
		else
			new_base = K
	naval_check(new_engine && new_engine.fueltank?.reagents?.total_volume == 61 && !new_engine.on && new_lamp && storey_of(new_lamp) == 1 && !new_lamp.draw_cable_power(), "arriving engine retains its actual fuel and must be started again, and the lamp is on her upper deck")
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/new_spare
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/B in new_source)
		if (storey_of(B) == 1)
			new_spare = B
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/new_tank = new_engine?.fueltank
	naval_check(new_spare_engine && !new_spare_engine.fueltank && new_spare && !new_spare.anchored && new_tank && storey_of(new_tank) == 0 && new_tank.reagents.total_volume == 61, "arrival couples only the recorded engine to the tank on its own storey")
	naval_check(new_head && new_base && (new_head in new_base.riser_links) && (new_base in new_head.riser_links), "both cables arrived on their own decks, still joined through their risers")
	H = new /mob/living/human/naval_probe(new_source)
	new_engine?.turn_on(H)
	new_lamp?.do_light()
	naval_check(new_engine?.on && new_lamp?.light_range && new_head?.powerflow == new_engine.maxpower && new_head.currentflow == new_lamp.powerneeded, "starting the arriving engine powers the upper deck lamp exactly once")
	return record

/proc/probe_ocean_landings(list/wired_record)
	// A blocked surface must not send a surface ship into the sea below it.
	for (var/x = 1, x <= world.maxx; x++)
		for (var/y = 1, y <= world.maxy; y++)
			var/turf/below = locate(x, y, 1)
			var/turf/surface = locate(x, y, 2)
			below.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer)
			surface.ChangeTurf(/turf/wall/rockwall)
	var/list/hull = list(list(0, 0), list(1, 0), list(0, 1))
	naval_check(sea_crossing_water(locate(world.maxx - 4, 5, 1)), "the lower sea layer would pass the deep-water check")
	naval_check(!sea_crossing_anchorage(hull, list(EAST)), "fallback anchoring cannot build a surface ship on the lower sea layer")
	// Only one surface footprint is open, and something stands in it.
	// Preflight must not commit to a lower or flattened hull.
	for (var/x = 7, x <= 9, x++)
		for (var/y = 7, y <= 9, y++)
			locate(x, y, 2).ChangeTurf(/turf/floor/beach/water/deep/saltwater)
			locate(x, y, 3).ChangeTurf(/turf/wall/rockwall)
	var/turf/pivot = locate(8, 8, 2)
	var/obj/structure/probe_rock/snag = new(locate(7, 7, 2))
	var/list/wired_passenger = region_travel_decode(probe_payload(wired_record, "wired-preview"))
	if (wired_passenger)
		wired_passenger["sea_edge"] = list("west", 7 / (world.maxy - 1))
	naval_check(wired_passenger?["ship"] && !sea_crossing_arrival_anchorage(wired_record, wired_passenger, TRUE) && !sea_crossing_ship("wired-preview") && !hull_floor_in(pivot), "wired arrival preview refuses the only blocked footprint without placing cargo or a hull")
	var/list/crew_member = region_travel_decode(probe_payload(null, "wired-preview"))
	crew_member["owner"] = "probecrewmember"
	var/list/passengers = list(json_encode(wired_passenger), json_encode(crew_member))
	naval_check(!sea_crossing_place_claim(passengers) && !sea_crossing_ship("wired-preview") && !hull_floor_in(pivot) && !region_travel_waiting_body("probecrewmember"), "a blocked claimed arrival neither salvages the hull nor lands passengers")
	var/list/unwired = wired_record.Copy()
	unwired["wiring"] = null
	naval_check(!sea_crossing_arrival_anchorage(unwired, wired_passenger, TRUE, intact = TRUE), "an unwired ship over a blocked footprint must wait intact too")
	qdel(snag)
	var/turf/free = wired_passenger ? sea_crossing_arrival_anchorage(wired_record, wired_passenger, TRUE) : null
	naval_check(free == pivot && !sea_crossing_ship("wired-preview") && !hull_floor_in(pivot), "the same wired manifest has an intact berth after clearing the obstruction, rock on the level above or not, without building it early")

	// Shift the linked arrival one cell along the coast. Only the original
	// footprint still fits; it now lies on the other parity of the old search.
	var/list/wired_offsets = list()
	for (var/list/tile in wired_record["tiles"])
		wired_offsets += list(list(tile[1], tile[2]))
	var/turf/offset_berth = sea_edge_anchorage(wired_offsets, list("west", 6 / (world.maxy - 1)), wired_passenger["from"], sea_crossing_hold_offsets(wired_record), sea_crossing_upper_offsets(wired_record))
	naval_check(offset_berth == pivot, "linked edge finds a legal wired berth one tile off the old two-tile sampling grid")

	var/list/arrival = sea_crossing_place_claim(passengers)
	var/obj/structure/hull_tiller/inbound = arrival?["helm"]
	var/list/crew = arrival?["crew"]
	var/mob/living/human/passenger = crew?.len >= 2 ? crew[2] : null
	naval_check(inbound && get_turf(inbound) == pivot && crew?.len == 2 && passenger?.z == pivot.z, "clearing the berth lands the same hull and both crew together")
	naval_check(inbound?.pending_arrival_save && passenger?.pending_ship_arrival_save && !region_travel_waiting_body("probecrewmember"), "the hull and crew wait for destination save acknowledgement")
	naval_check(!sea_crossing_place_claim(passengers), "retrying an already placed voyage cannot rebuild it")
	if (passenger)
		var/map_storage/return_policy = new
		naval_check(!return_policy.return_player_eligible(passenger, "probecrewmember"), "bed return cannot admit an unsaved ship passenger")
		passenger.pending_ship_arrival_save = FALSE
		naval_check(return_policy.return_player_eligible(passenger, "probecrewmember"), "bed return can admit the same passenger after the save flag clears")

	// A one-tile authored landing has no dry walk four tiles away.
	var/turf/landing = locate(20, 20, 1)
	landing = landing.ChangeTurf(/turf/floor/beach/sand)
	var/area/caribbean/nomads/ocean/open_sea = new
	open_sea.contents += landing
	latejoin_turfs = list("JoinLateCiv" = list(landing))
	var/obj/map_metadata/nomads/ocean/atlantic/probe/ocean = new
	map = ocean
	naval_check(ocean.new_player_ground(landing) && !ocean.new_player_has_exit(landing), "the authored rock is safe without meeting the continental egress rule")
	naval_check(ocean.pick_new_player_ground() == landing && region_travel_arrival_turf() == landing, "new and transferred ocean players use the authored landing")
	new /obj/structure/probe_rock(landing)
	naval_check(!ocean.pick_new_player_ground(), "an obstructed ocean landing refuses a new start")

/proc/naval_run()
	try
		naval_checks()
		var/list/wired = naval_wired_crossing()
		probe_ocean_landings(wired)
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
