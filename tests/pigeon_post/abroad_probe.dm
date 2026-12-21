// Homing pigeons that fly home from another land (persistence/pigeon_flights.dm),
// with a relay played by a local fixture: no network, no real agent.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/abroad_probe/New()
	return

/mob/living/simple_animal/pigeon/New()
	return

/mob/living/human/abroad_probe/New()
	return

/mob/living/human/abroad_probe/update_icons()
	return

var/abroad_failures = 0
var/abroad_runtime = FALSE

/proc/abroad_check(condition, label)
	if (!condition)
		abroad_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	abroad_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

// Answers like the agent: refuses, loses its reply, or records the departure.
/datum/transfer_bridge/abroad_probe
	var/response = "accept"
	var/escrows = 0
	var/dispatches = 0
	var/held_at_dispatch = TRUE
	var/list/sent

/datum/transfer_bridge/abroad_probe/request(path, list/body, list/http_meta)
	if (path == "/freight/safehouse/dispatch")
		dispatches++
		held_at_dispatch = !!length(pigeon_flights())
		return list("ok" = TRUE, "result" = list("dispatched" = TRUE))
	if (path != "/escrow")
		CRASH("unexpected fixture request [path]")
	escrows++
	abroad_check(!body["fast"], "the relay is asked for a tentative receipt first")
	if (response == "lost")
		return null
	sent = body["payloads"]
	return list("ok" = TRUE, "result" = list("effect_id" = "fixture[escrows]:remove"))

/proc/abroad_floor(x, y)
	var/turf/T = locate(x, y, 1)
	var/area/A = T.loc
	A.location = AREA_OUTSIDE
	return T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/abroad_hold(mob/living/human/H, mob/living/simple_animal/pigeon/P, obj/item/I)
	H.pulling = P
	P.pulledby = H
	I.forceMove(H)
	H.r_hand = I

/proc/abroad_count(path)
	. = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		for (var/atom/movable/A in T)
			if (istype(A, path))
				.++

/proc/abroad_run()
	for (var/x in 1 to 20)
		for (var/y in 1 to 5)
			abroad_floor(x, y)
	var/turf/home = locate(3, 3, 1)
	var/turf/field = locate(15, 3, 1)
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	shard_group.peers = list("europe" = list("name" = "Europe", "state" = "UP", "pigeon_post" = TRUE), "gaia" = list("name" = "Gaia", "state" = "UP", "pigeon_post" = TRUE), "asia" = list("name" = "Asia", "state" = "UP", "pigeon_post" = TRUE))
	var/datum/transfer_bridge/abroad_probe/relay = new
	relay.port = 1
	relay.token = "fixture"
	relay.ledger_base = 0
	transfer_bridge = relay

	// A world that just loaded: the save it came from is not one that holds a new bird.
	text2file("round-0", "map_saves/save_complete.txt")
	abroad_check(pigeon_flight_last_save() == "round-0", "the save this world loaded counts as the last one from the start")
	fdel("map_saves/save_complete.txt")
	abroad_check(pigeon_home_valid(list("home-land_2", "loft", 1, 1, 1)), "a land's id may hold a hyphen or underscore")

	// Trained on Gaia.
	var/obj/structure/pigeon_loft/L = new(home)
	var/mob/living/simple_animal/pigeon/P = new(field)
	P.pigeon_post_train(L)
	abroad_check(P.pigeon_home_region == "gaia" && !P.pigeon_home_abroad() && P.pigeon_post_destination() == L, "a bird in its home land still flies straight to its loft")

	// Led over the land's edge it keeps its home, but only toward a build that can read it.
	var/mob/living/human/abroad_probe/H = new(field)
	H.pulling = P
	P.pulledby = H
	var/list/led = region_edge_led_record(H, "europe")
	abroad_check(islist(led) && led.len == 4 && region_edge_mount_valid(json_decode(json_encode(led)), TRUE), "a led bird takes its home with it")
	shard_group.peers["europe"]["pigeon_post"] = FALSE
	var/list/plain = region_edge_led_record(H, "europe")
	abroad_check(islist(plain) && plain.len == 3, "a land on an older build is sent the record it can read")
	shard_group.peers["europe"]["pigeon_post"] = TRUE
	abroad_check(!region_edge_mount_valid(list("/mob/living/simple_animal/pigeon", "pigeon", 5, list("gaia", "", 3, 3, 1)), TRUE), "a broken home record is refused")
	abroad_check(!region_edge_mount_valid(list("/mob/living/simple_animal/chicken", "hen", 1, led[4]), TRUE), "only a pigeon has a home record")
	// A bird on a ship's deck crosses as a whole record.
	var/list/deck = region_travel_generic_capture(P, 0, null, null, TRUE)
	var/mob/living/simple_animal/pigeon/aboard = region_travel_make_generic("item:[json_encode(deck)]", field, TRUE)
	abroad_check(istype(aboard) && json_encode(aboard.pigeon_home_record()) == json_encode(P.pigeon_home_record()), "a bird carried on deck keeps its home")
	qdel(aboard)
	qdel(P)

	// In Europe: the same bird, a letter in a sealed envelope.
	shard_group.region = "europe"
	persistence_last_save = list("generation" = "round-1")
	P = region_edge_mount_build(led, field, TRUE)
	abroad_check(P && P.pigeon_home_abroad() == "gaia" && !P.pigeon_post_destination(), "abroad, the bird knows its home is in another land")
	var/obj/item/weapon/storage/envelope/E = new(field)
	var/obj/item/weapon/paper/letter = new(E)
	letter.info = "Meet the boat at noon."
	E.opened = FALSE
	E.sealed = TRUE
	E.addressee = "Ada"
	abroad_hold(H, P, E)
	shard_group.region = "asia"
	abroad_check(findtext(P.pigeon_flight_leave(H, E), "too far") && !QDELETED(P) && E.loc == H, "a land across the world is too far and the letter stays in hand")
	shard_group.region = "europe"
	abroad_check(P.pigeon_flight_leave(H, E) && !QDELETED(P) && E.loc == H, "a relay that cannot carry pigeons keeps the bird here")
	relay.pigeon_route = TRUE
	shard_group.peers["gaia"]["pigeon_post"] = FALSE
	abroad_check(P.pigeon_flight_leave(H, E) && !QDELETED(P) && E.loc == H, "a running home land on an older build keeps the bird here")
	shard_group.peers["gaia"]["pigeon_post"] = TRUE
	E.nodrop = TRUE
	abroad_check(P.pigeon_flight_leave(H, E) && !QDELETED(P) && E.loc == H && !length(pigeon_flights()), "a letter that cannot leave the hand keeps the bird here")
	E.nodrop = FALSE
	var/refused = P.pigeon_flight_leave(H, E)
	abroad_check(!refused && QDELETED(P) && QDELETED(E) && !H.r_hand && !H.pulling && length(pigeon_flights()) == 1, "the bird leaves with the letter ([refused])")

	// It is sent once: not before its time, nor before a save holds it, nor to a sleeping land.
	pigeon_flight_poll(relay)
	abroad_check(!relay.escrows, "the bird is on the wing for a while")
	var/list/flight = pigeon_flights()[1]
	abroad_check(flight["due"] > world.realtime + 600, "the flight takes longer than a minute")
	flight["due"] = world.realtime - 1000
	pigeon_flight_poll(relay)
	abroad_check(!relay.escrows, "a bird no save holds yet is not sent")
	persistence_last_save = list("generation" = "round-2")
	var/saved = json_encode(pigeon_flights())
	shard_group.peers["gaia"]["state"] = "ASLEEP"
	pigeon_flight_poll(relay)
	abroad_check(!relay.escrows && length(pigeon_flights()) == 1, "a sleeping land's bird waits on this side")
	shard_group.peers["gaia"]["state"] = "UP"
	relay.response = "lost"
	pigeon_flight_poll(relay)
	abroad_check(relay.escrows == 1 && !relay.dispatches && length(pigeon_flights()) == 1, "a lost reply keeps the bird for another try")
	relay.response = "accept"
	pigeon_flight_poll(relay)
	abroad_check(relay.escrows == 2 && relay.dispatches == 1 && !relay.held_at_dispatch && !length(pigeon_flights()), "the relay may send it only once it is gone from here")
	pigeon_flight_poll(relay)
	abroad_check(relay.escrows == 2, "it is not sent again")
	var/list/payloads = relay.sent
	abroad_check(orbit_freight_payloads(payloads) && !safehouse_forward_decode(payloads[1]) && !orbit_freight_decode(payloads[1]), "the flight counts as freight and reads as nothing else")

	// The sending world reloads the save that still holds the bird.
	map.recruitment_state()["pigeon_flights"] = json_decode(saved)
	relay.applied = list()
	relay.replay(list(list("effect_id" = "fixture2:remove", "kind" = "remove", "payloads" = payloads)))
	abroad_check(!length(pigeon_flights()) && !abroad_count(/mob/living/simple_animal/pigeon), "a reloaded land lets the same bird go again without a copy")

	// Gaia: it lands at its own loft once, however often the credit is replayed.
	shard_group.region = "gaia"
	var/list/credit = list(list("effect_id" = "fixture2:credit", "kind" = "credit", "payloads" = payloads))
	relay.replay(credit)
	relay.replay(credit)
	var/mob/living/simple_animal/pigeon/back = locate() in home
	var/obj/item/weapon/storage/envelope/got = locate() in home
	var/obj/item/weapon/paper/read = got ? locate(/obj/item/weapon/paper) in got : null
	abroad_check(abroad_count(/mob/living/simple_animal/pigeon) == 1 && back && !back.pigeon_home_abroad(), "one bird lands at its loft")
	abroad_check(abroad_count(/obj/item/weapon/storage/envelope) == 1 && got.sealed && !got.opened && got.addressee == "Ada" && read && read.info == "Meet the boat at noon.", "the envelope is still sealed, addressed and holds the same letter")
	back.forceMove(field)
	abroad_check(back.pigeon_post_destination() == L, "the bird can be carried away and sent home again")
	qdel(back)
	qdel(got)

	// A loft that was roofed over: clear ground beside it. A refused flight comes back.
	var/obj/structure/barrier = new /obj/structure(home)
	barrier.density = TRUE
	pigeon_flight_arrive(payloads[1], TRUE)
	back = locate() in range(2, home)
	abroad_check(back && back.loc != home && (locate(/obj/item/weapon/storage/envelope) in back.loc), "with the loft blocked, bird and letter land beside it")
	qdel(locate(/obj/item/weapon/storage/envelope) in back.loc)
	qdel(back)
	orbit_freight_arrive(payloads, FALSE)
	abroad_check((locate(/mob/living/simple_animal/pigeon) in field) && (locate(/obj/item/weapon/storage/envelope) in field), "a flight its home land refused comes back to where it was let go")

	// A payload that was changed on the way is not built.
	abroad_check(!pigeon_flight_decode(replacetext(payloads[1], "simple_animal/pigeon", "simple_animal/cow")) && !pigeon_flight_decode(replacetext(payloads[1], "storage/envelope", "storage/backpack")), "only a pigeon with a letter can land")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/abroad_probe
		abroad_run()
	catch (var/exception/e)
		abroad_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = abroad_failures, "runtime_error" = abroad_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
