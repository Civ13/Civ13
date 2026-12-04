// The native world stays closed to clients. Supply only the signed-in-player
// boundary and the existing private agent's custody receipt.
/datum/sleep_sailing/boat_probe/owner_refusal()
	return null

/datum/transfer_bridge/boat_sleep_sailing/request(path, list/body, list/http_meta)
	boat_check(path == "/lobby/account-status" && body["ckey"] == "berthsailor", "assisted sailing only asks for exact-slot read-only custody")
	if (path != "/lobby/account-status")
		return null
	return list("ok" = TRUE, "result" = list("state" = "CLEAR", "epoch" = "fixture", "region" = "berthsource", "home" = "berthsource", "group" = "fixture"))

/proc/boat_sleep_order(obj/structure/hull_tiller/T, mob/living/human/H, obj/structure/bed/B)
	H.inducedSSD = FALSE
	H.sleeping = 0
	var/datum/sleep_sailing/boat_probe/V = new(T, H, B, "berthdestination")
	V.owner = H.persistence_owner_ckey
	var/why = V.arm()
	boat_check(!why && V.installed() && !T.craft.speed, "one assisted order arms on the exact hull and berth without moving: [why]")
	if (why)
		return null
	H.inducedSSD = TRUE
	H.sleeping = 66
	V.start(B)
	boat_check(V.sailing && T.craft.speed == VESSEL_SPEED_SLOW, "assigned berth sleep starts the ordinary low-speed helm")
	return V

/proc/boat_sleep_sailing()
	// A short direct route whose authored crossing is on this fixture's north edge.
	shard_group.enabled = TRUE
	shard_group.edge_travel_oceans = TRUE
	shard_group.group = "fixture"
	shard_group.region = "berthsource"
	shard_group.peers = list("berthdestination" = list("name" = "Fixture coast", "state" = "UP"))
	world_sea_links["berthsource"] = list("north" = list("berthdestination" = list(0, 1)))
	transfer_bridge = new /datum/transfer_bridge/boat_sleep_sailing
	transfer_bridge.port = 14000
	transfer_bridge.token = "fixture-only"
	transfer_bridge.ledger_base = 0
	for (var/x in 25 to 32)
		for (var/y in 32 to 40)
			var/turf/water = locate(x, y, 1)
			water.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)
	for (var/x in 27 to 29)
		for (var/y in 33 to 35)
			var/obj/covers/repairedfloor/ship/F = new(locate(x, y, 1))
			F.updateturf()
	var/obj/structure/hull_tiller/T = new(locate(28, 34, 1))
	var/why = T.commission("Fixture berth hull", NORTH)
	boat_check(!why && T.craft, "the fixture commissions the built hull: [why]")
	if (!T.craft)
		return
	var/datum/craft/C = T.craft
	var/mob/living/human/H = new(locate(27, 34, 1))
	H.take_persistence_ownership("berthsailor")
	var/obj/structure/bed/B = new(H.loc)
	B.anchored = TRUE
	B.persistence_bed_owner_ckey = H.persistence_owner_ckey
	C.set_anchor(FALSE)
	var/datum/sleep_sailing/boat_probe/V = boat_sleep_order(T, H, B)
	if (!V)
		return
	var/mob/living/human/manual = new(locate(28, 33, 1))
	T.sleep_sailing_helm_input(manual)
	boat_check(!V.installed() && !C.speed && !C.hop_timer && !C.sail_hop(), "ordinary helm input stops assisted motion before a manual order")
	qdel(manual)

	V = boat_sleep_order(T, H, B)
	if (!V)
		return
	var/turf/before_wake = get_turf(T)
	H.finish_wake_up()
	boat_check(!C.sail_hop() && !V.installed() && !C.speed && get_turf(T) == before_wake, "waking invalidates the order before any further movement")

	V = boat_sleep_order(T, H, B)
	if (!V)
		return
	shard_group.peers["berthdestination"]["transfers_held"] = TRUE
	var/start_y = T.y
	boat_check(!C.sail_hop() && !V.installed() && !C.speed && T.y == start_y, "a refused destination stops at the last safe tile")
	shard_group.peers["berthdestination"]["transfers_held"] = FALSE

	V = boat_sleep_order(T, H, B)
	if (!V)
		return
	for (var/x in 27 to 29)
		var/turf/block = locate(x, 36, 1)
		block.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	boat_check(!C.sail_hop() && !V.installed() && !C.speed && T.y == start_y, "obstructed water stops the same hull without forcing movement")
	for (var/x in 27 to 29)
		var/turf/clear_water = locate(x, 36, 1)
		clear_water.ChangeTurf(/turf/floor/beach/water/deep, FALSE, FALSE)

	V = boat_sleep_order(T, H, B)
	if (!V)
		return
	boat_check(C.sail_hop() && T.y == start_y + 1 && B.loc == H.loc && C.sleep_sailing == V, "ordinary movement carries the exact assigned berth and sleeper")
	C.sail_hop()
	boat_check(!C.sail_hop() && !V.installed() && !C.speed && !C.hop_timer && findtext(H.sleep_sailing_status, "Use the ordinary helm to cross"), "the selected crossing stops the hull and leaves manual handoff")
	boat_check(C.body == V.hull && B == V.berth && H.inducedSSD && H.sleeping && !T.crossing_hold && !T.voyage, "the arrival at the approach preserves the bed and sleeper without opening any crossing")
