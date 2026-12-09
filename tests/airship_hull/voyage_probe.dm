// Isolated airship-voyage probe. No world listener, remote peer or real save.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/voyage_probe_failures = 0
var/voyage_probe_runtime = FALSE

/world/Error(exception/e)
	voyage_probe_runtime = TRUE
	world.log << "Runtime: [e] [e.file]:[e.line]"

/obj/map_metadata/voyage_probe/New()
	return

/proc/voyage_probe_check(condition, label)
	if (!condition)
		voyage_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/voyage_probe_run()
	try
		voyage_probe_scenarios()
	catch(var/exception/e)
		voyage_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = voyage_probe_failures, "runtime_error" = voyage_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	movementMachine = new
	map = new /obj/map_metadata/voyage_probe
	initialize_chemical_reagents()
	initialize_chemical_reactions()
	spawn(0)
		voyage_probe_run()

/proc/voyage_probe_scenarios()
	voyage_probe_check(!world.port, "the fixture has no listener")
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/dirt(locate(x, y, 1))
			new /turf/sky/building(locate(x, y, 2))
			// Open air on the top level too: the open-air search, not the sky storey (air_hull_sky.dm).
			new /turf/sky/building(locate(x, y, 3))
	voyage_probe_wiring()
	var/turf/T = locate(5, 20, 2)
	var/turf/W = get_step(T, WEST)
	var/turf/E = get_step(T, EAST)
	var/obj/covers/airship_deck/D = new(W)
	D.health -= 25
	new /obj/covers/airship_deck/aluminium(T)
	new /obj/covers/airship_deck/steel(E)
	var/obj/structure/airship_helm/helm = new(T)
	voyage_probe_check(!helm.commission("Halcyon", EAST), "a mixed hull commissions with the helm inside the deck")
	var/obj/structure/airship_gas_cell/rubber/G = new(W)
	G.gas = "helium"
	G.gas_amount = 37
	G.holes = 1
	G.health = 95
	G.update_icon()
	var/datum/craft/air/flying = helm.craft
	flying.update_views()
	var/obj/effect/air_hull_shadow/first_shadow = flying.shadow
	var/turf/first_anchor = flying.shadow_anchor
	voyage_probe_check(first_shadow && first_anchor && (first_shadow in first_anchor.vis_contents), "the ground shows one linked shadow")
	voyage_probe_check(first_shadow && !length(first_shadow.vis_contents) && !(first_shadow in W.vis_locs) && !(first_shadow in T.vis_locs) && !(first_shadow in E.vis_locs), "the shadow does not display or hold live deck turfs")
	voyage_probe_check(first_shadow && length(first_shadow.overlays) == 4, "all three deck tiles and the gas cell have isolated shadow sprites")
	var/list/deck_positions = list()
	for (var/P in first_shadow?.overlays)
		if (P:pixel_y == 0)
			deck_positions |= P:pixel_x
	voyage_probe_check(length(deck_positions) == 3 && (0 in deck_positions) && (world.icon_size in deck_positions) && ((2 * world.icon_size) in deck_positions), "the shadow sprites preserve the three tiles' positions")
	flying.clear_views()
	voyage_probe_check(!flying.shadow && !flying.shadow_anchor && !(first_shadow in first_anchor.vis_contents) && !length(first_shadow.overlays) && !length(first_shadow.vis_contents), "clearing a shadow releases its anchor and its sprites")
	flying.update_views()
	voyage_probe_check(flying.shadow && flying.shadow != first_shadow && (flying.shadow in first_anchor.vis_contents), "recreating the shadow does not leave the retired shadow attached")
	var/obj/effect/air_hull_shadow/retired = flying.shadow
	qdel(retired)
	voyage_probe_check(!(retired in first_anchor.vis_contents), "directly retiring a shadow detaches it from the ground")
	flying.update_views()
	voyage_probe_check(flying.shadow != retired && (flying.shadow in first_anchor.vis_contents), "the next refresh replaces a retired shadow on the same ground tile")
	var/obj/structure/closet/crate/chest = new(E)
	var/obj/item/stack/material/rope/rope = new(chest, 3)
	var/obj/item/weapon/reagent_containers/glass/barrel/tank = new(E)
	tank.create_reagents(100)
	tank.reagents.add_reagent("water", 18, safety = TRUE)
	var/obj/structure/engine/internal/engine = new(T)
	engine.fueltank = tank
	var/list/ready = list()
	var/list/packed = helm.airship_voyage_pack(ready, WEST, 0.5)
	voyage_probe_check(islist(packed), "an actual mixed deck, partly filled damaged cell, tank, engine and nested cargo pack: [istext(packed) ? packed : "OK"]")
	if (!islist(packed))
		return
	var/list/R = packed["record"]
	voyage_probe_check(R["v"] == 1 && !R["wiring"], "an unwired airship keeps the legacy voyage format")
	var/obj/structure/region_gate/airship_voyage/helper = new(T)
	var/list/after_gate = helm.airship_voyage_pack(ready, WEST, 0.5)
	voyage_probe_check(islist(after_gate) && json_encode(after_gate["record"]) == json_encode(R) && !(helper in after_gate["objects"]), "the temporary departure gate leaves the hull and cargo manifest unchanged")
	qdel(helper)
	voyage_probe_check(get_turf(G) == W && get_turf(helm) == T && rope.loc == chest && engine.fueltank == tank && tank.reagents.total_volume == 18, "packing does not move, refuel, heal or delete the source")
	voyage_probe_check(helm.airship_voyage_near(WEST) && !helm.airship_voyage_near(EAST), "the selected edge must be the edge ahead")
	var/datum/craft/air/flyer = helm.craft
	voyage_probe_check(flyer.air_approach_helm() == helm, "the helm's reckoning finds her own helm")
	flyer.sea_approach = list("state" = "READY")
	flyer.sea_approach_hops = 2
	flyer.sea_approach_notice()
	voyage_probe_check(isnull(flyer.sea_approach) && !flyer.sea_approach_hops, "with no linked edges the helm reckons nothing ahead")
	var/list/deck_bounds = flyer.body:sea_edge_bounds()
	voyage_probe_check(islist(deck_bounds) && edge_approach_distance(deck_bounds, "west") == 3 && edge_approach_distance(deck_bounds, "east") == world.maxx - 6, "the edge ahead is measured from her deck: [json_encode(deck_bounds)]")
	var/obj/structure/airship_bomb_hatch/unsupported = new(W)
	voyage_probe_check(istext(helm.airship_voyage_pack(ready, WEST, null)) && get_turf(unsupported) == W, "unsupported fixtures stop the complete pack without moving them")
	qdel(unsupported)
	var/turf/new_pivot = locate(30, 20, 2)
	var/turf/wing = get_step(new_pivot, WEST)
	var/obj/item/stack/material/rope/obstacle = new(wing, 1)
	voyage_probe_check(!airship_voyage_clear(R, new_pivot) && !airship_voyage_build(R, new_pivot, null), "a loose item at a non-pivot tile blocks the whole footprint and nothing is built")
	qdel(obstacle)
	var/list/wire = json_decode(json_encode(R))
	var/flight = md5("voyage probe")
	var/list/P = list("airship_flight" = flight, "airship" = wire, "airship_seat" = list(-1, 0), "owner" = "probe")
	voyage_probe_check(airship_voyage_payload_ok(P), "a JSON round-trip preserves a valid flight record")
	var/list/bad = wire.Copy()
	var/list/tiles = bad["tiles"]
	var/list/disconnected = list(list(0, 0, "[/obj/covers/airship_deck]", NORTH, 10, list()), list(2, 0, "[/obj/covers/airship_deck]", NORTH, 10, list()))
	bad["tiles"] = disconnected
	voyage_probe_check(!airship_voyage_record_ok(bad), "a disconnected hull cannot be restored")
	bad["tiles"] = tiles + list(tiles[1])
	voyage_probe_check(!airship_voyage_record_ok(bad), "two records for one tile are refused")
	var/lift = G.lift()
	var/health = D.health
	var/gas_health = G.health
	// A chest can spill during the escrow wait. The originals still go once.
	rope.forceMove(E)
	airship_voyage_remove(helm, packed["objects"])
	voyage_probe_check(QDELETED(helm) && QDELETED(rope) && QDELETED(chest) && QDELETED(G), "confirmed removal leaves no spilled cargo or structural copy")
	var/turf/seat = airship_voyage_arrival(P, FALSE, locate(10, 10, 1))
	var/obj/structure/airship_helm/arrived = airship_voyage_find(flight)
	voyage_probe_check(istype(arrived) && get_turf(arrived) == T && seat == W, "a turned-back pilot takes the original deck position")
	if (!istype(arrived))
		return
	var/list/rider = list("airship_flight" = flight, "airship_seat" = list(1, 0))
	voyage_probe_check(airship_voyage_arrival(rider, FALSE, locate(10, 10, 1)) == E, "the other crew member goes to their own tile on the same ship")
	rider["airship_seat"] = list(0, 1)
	voyage_probe_check(airship_voyage_arrival(rider, FALSE, null) == T, "a seat outside the deck never drops a passenger")
	var/obj/structure/airship_gas_cell/rubber/new_cell = locate() in W
	var/obj/covers/airship_deck/new_deck = locate() in W
	var/obj/structure/closet/crate/new_chest = locate() in E
	var/obj/item/stack/material/rope/new_rope = locate() in new_chest
	var/obj/structure/engine/internal/new_engine = locate() in T
	voyage_probe_check(new_cell?.lift() == lift && new_cell?.health == gas_health && new_cell.gas_amount == 37 && new_cell.gas == "helium" && new_cell.holes == 1 && new_deck?.health == health, "the deck and gas cell retain damage, gas volume and lifting capacity")
	voyage_probe_check(new_rope?.amount == 3 && new_rope.loc == new_chest, "the original quantity of rope stays inside the chest")
	voyage_probe_check(new_engine && !new_engine.on && new_engine.fueltank?.reagents?.total_volume == 18, "the stopped engine is recoupled to the same barrel with its liquid")
	voyage_probe_check(arrived.craft.anchored && arrived.craft.name == "Halcyon" && arrived.voyage_hull_id == wire["id"], "the original hull identity and name return with the ship holding position")
	var/turf/away = airship_voyage_anchorage(wire, TRUE)
	voyage_probe_check(away && away.z == 2 && away.x == 8, "the incoming flight searches the matching coast on the open-air level ([away?.x],[away?.z])")
	// Block the whole search plane except for the three cells of a depth-9 berth.
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			if (y != 21 || x < 8 || x > 10)
				new /turf/floor/dirt(locate(x, y, 2))
	voyage_probe_check(airship_voyage_anchorage(wire, TRUE) == locate(9, 21, 2), "a berth in between the preferred old depth steps is found")
	// The next level remains usable after the lower berth is filled.
	new /turf/floor/dirt(locate(9, 21, 2))
	var/turf/high = airship_voyage_anchorage(wire, TRUE)
	voyage_probe_check(high && high.z == 3, "a clear higher berth works when all lower ones are blocked")
	// No open-air level: she arrives in the sky storey of the surface, over
	// whatever stands on the ground, aboard with only what she carried.
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/dirt(locate(x, y, 2))
			new /turf/floor/dirt(locate(x, y, 3))
	var/turf/surface = airship_voyage_anchorage(wire, TRUE)
	voyage_probe_check(surface && surface.z == 3 && surface.x == 8, "with no open air she arrives in the surface's sky storey ([surface?.x],[surface?.z])")
	if (surface)
		var/obj/item/stack/material/rope/ground_rope = new(surface)
		var/obj/structure/airship_helm/sky_helm = airship_voyage_build(wire, surface, md5("voyage sky probe"))
		var/datum/craft/air/sky_craft = sky_helm?.craft
		voyage_probe_check(sky_craft && sky_craft.in_sky_storey() && sky_helm.aloft_in == sky_craft, "she is built aboard in the sky storey")
		voyage_probe_check(!ground_rope.aloft_in && !(ground_rope in sky_craft?.body?.aboard()), "the ground under her is not taken aboard")
		var/obj/structure/airship_gas_cell/sky_cell = locate() in get_step(surface, WEST)
		voyage_probe_check(sky_cell && sky_cell.aloft_in == sky_craft, "her gas cell is aboard")
		var/mob/living/sky_crew = new(get_step(surface, EAST))
		var/list/sky_payload = list("airship_flight" = md5("voyage sky probe"), "airship_seat" = list(1, 0))
		airship_voyage_arrived(sky_crew, sky_payload, TRUE)
		voyage_probe_check(sky_crew.aloft_in == sky_craft && aloft_aboard(sky_crew), "her arriving crew come aboard in the sky storey")
		sky_crew.loc = null
		ground_rope.loc = null
		if (sky_helm)
			var/list/sky_parts = list()
			for (var/turf/sky_tile in sky_craft.body.cells())
				for (var/atom/movable/M in sky_tile)
					if (M.aloft_in == sky_craft)
						sky_parts += M
			sky_helm.decommission()
			for (var/atom/movable/M in sky_parts)
				if (!QDELETED(M))
					M.loc = null
	// A cliff over the whole surface: do not lose the credited ship.
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/wall/rockwall(locate(x, y, 3))
	P["airship_flight"] = md5("voyage reserve probe")
	var/turf/fallback = locate(10, 10, 1)
	voyage_probe_check(airship_voyage_arrival(P, TRUE, fallback) == fallback, "without sky crew arrive on solid ground")
	var/obj/structure/airship_recovery/cache = locate() in fallback
	voyage_probe_check(cache && cache.airship_owner == "probe" && cache.airship_record == json_encode(wire), "the pilot's recovery berth retains the entire original record")

// Uses the real airship manifest and the same circuit reader as surface hulls.
/proc/voyage_probe_wiring()
	var/turf/source = locate(15, 33, 2)
	var/turf/site = get_step(source, EAST)
	new /obj/covers/airship_deck(source)
	new /obj/covers/airship_deck(site)
	new /obj/covers/airship_deck(get_step(source, WEST))
	var/obj/structure/airship_helm/helm = new(source)
	if (helm.commission("Wireflight", EAST))
		voyage_probe_check(FALSE, "the wired airship commissions")
		return
	var/obj/structure/engine/internal/diesel/E = new(source)
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank = new(source)
	tank.reagents.add_reagent("diesel", 45, safety = TRUE)
	E.fueltank = tank
	var/obj/structure/cable/feed = new(source)
	var/obj/structure/cable/load = new(site)
	var/obj/structure/lamp/lamp_small/lamp = new(site)
	feed.connections |= list(E, load)
	E.connections |= feed
	load.connections |= list(feed, lamp)
	lamp.powersource = load
	E.on = TRUE
	voyage_probe_check(lamp.draw_cable_power() && load.powerflow == E.maxpower, "the original airship's cable run powers its lamp")
	var/obj/structure/cable/external = new(locate(17, 33, 2))
	load.connections |= external
	external.connections |= load
	var/refusal = helm.airship_voyage_pack(list(), EAST, 0.5)
	voyage_probe_check(istext(refusal) && findtext(refusal, "off-ship") && lamp.powersource == load && lamp.draw_cable_power() && external in load.connections, "an off-hull cable refuses the voyage without severing the live circuit")
	qdel(external)
	E.on = FALSE
	var/packed = helm.airship_voyage_pack(list(), EAST, 0.5)
	voyage_probe_check(islist(packed), "the wired airship packs through the normal voyage ([istext(packed) ? packed : "ok"])")
	if (!islist(packed))
		return
	var/list/wire = json_decode(json_encode(packed["record"]))
	voyage_probe_check(wire["v"] == 2 && airship_voyage_record_ok(wire), "the wired manifest can be read after JSON transport")
	var/turf/arrival = locate(22, 33, 2)
	var/obj/structure/airship_helm/arrived = airship_voyage_build(wire, arrival, md5("wired airship"))
	voyage_probe_check(arrived && arrived.craft.anchored, "the other region can build and hold the wired airship")
	if (!arrived)
		return
	var/obj/structure/engine/internal/diesel/new_engine = locate() in arrival
	var/obj/structure/lamp/lamp_small/new_lamp = locate() in get_step(arrival, EAST)
	voyage_probe_check(new_engine?.fueltank?.reagents?.total_volume == 45 && !new_engine.on && new_lamp?.powersource && !new_lamp.draw_cable_power(), "the wiring and fuel arrive but cannot supply power while the engine is stopped")
	new_engine.on = TRUE
	voyage_probe_check(new_lamp.draw_cable_power() && new_lamp.powersource.powerflow == new_engine.maxpower && new_lamp.powersource.currentflow == new_lamp.powerneeded, "the arriving airship runs its lamp through both restored cables")
