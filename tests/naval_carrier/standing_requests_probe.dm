// Standing requests (code/modules/naval/standing_requests.dm,
// docs/standing-requests.md): a player posts wanted goods at a freight depot
// with their own pay; anyone fills it in part; the goods go into the store and
// the request shrinks by exactly what was taken. No client connects, so the
// menus are not exercised.
/world
	hub = ""
	hub_password = ""
	maxx = 200
	maxy = 24
	maxz = 3
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/naval_research_done = FALSE
/obj/map_metadata/naval_probe/New()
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

// Rock under everything, sand on the land level with a strip of sea along
// the north edge, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(y >= 21 ? /turf/floor/beach/water/deep/saltwater : /turf/floor/beach/sand)
			var/turf/S = locate(x, y, 3)
			S.ChangeTurf(/turf/sky/building)

/datum/craft_drive/probe_push
	thrust = 1000

/obj/structure/probe_gun
	name = "probe gun"
	anchored = TRUE
/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// A plank laid the way a player lays one, with its first update already run.
/proc/hull_lay(x, y)
	var/turf/T = locate(x, y, 2)
	var/obj/covers/repairedfloor/ship/C = new(T)
	C.updateturf()
	return C

// The fixture's people have no body to redraw: hands are plain fields.
/mob/living/human/naval_probe/remove_from_mob(var/obj/O)
	if (l_hand == O)
		l_hand = null
	if (r_hand == O)
		r_hand = null
	O.forceMove(loc)
	return TRUE
/mob/living/human/naval_probe/update_icons()
	return
/mob/living/human/naval_probe/update_eyes()
	return
/mob/living/human/naval_probe/put_in_hands(var/obj/item/W)
	W.forceMove(src)
	return TRUE

// A registered vehicle stood in for by the one tile it is parked on.
/datum/craft_body/probe_spot
	var/turf/at
/datum/craft_body/probe_spot/placed()
	return !isnull(at)
/datum/craft_body/probe_spot/cells()
	return at ? list(at) : list()
/datum/craft_body/probe_spot/origin()
	return at

/proc/freight_person(char_name, faction, turf/T)
	var/mob/living/human/naval_probe/H = new(T)
	H.real_name = char_name
	H.name = char_name
	H.civilization = faction
	return H

// A closed crate with a wrench in it.
/proc/freight_crate(x, y)
	var/obj/structure/closet/crate/C = new(locate(x, y, 2))
	new /obj/item/weapon/wrench(C)
	return C

// Puts a fresh hammer in a character's active hand, as a reward to offer.
/proc/freight_reward(mob/living/human/H)
	var/obj/item/weapon/hammer/I = new(H)
	if (H.hand)
		H.l_hand = I
	else
		H.r_hand = I
	return I

/proc/naval_checks()
	naval_fixture()
	var/obj/structure/berth/quay/depot/D = new(locate(10, 10, 2))
	D.harbour = "Mill Yard"
	var/mob/living/human/naval_probe/ann = freight_person("Ann", "Reds", locate(10, 9, 2))
	var/mob/living/human/naval_probe/bob = freight_person("Bob", "Blues", locate(11, 9, 2))
	var/reds = party_train_party_of(ann)

	// ---- Posting ----
	naval_check(findtext(D.standing_requests_text(), "No standing requests"), "an empty board says so")
	var/obj/item/stack/money/dollar/coins = new(ann)
	coins.amount = 100
	ann.r_hand = coins
	var/obj/standing_request/steel = D.post_standing_request(ann, "steel", 50, coins)
	naval_check(steel && steel.asked == 50 && steel.wanted == 50 && steel.pay_total == 100 && steel.pay_stack() == coins && steel.poster_party == reds && !ann.r_hand, "a request holds the pay its poster put in")
	naval_check(!D.post_standing_request(ann, "gold", 5) && !D.post_standing_request(ann, "steel", 0) && !D.post_standing_request(ann, "steel", 999999), "only listed goods, in a sane quantity")
	var/obj/item/weapon/reagent_containers/glass/barrel/full = new(ann)
	full.reagents.add_reagent("water", 10)
	naval_check(!D.post_standing_request(ann, "gasoline", 50, null, full) && !D.post_standing_request(ann, "gasoline", 50), "a fuel request needs an empty container")
	full.reagents.clear_reagents()
	var/obj/standing_request/fuel = D.post_standing_request(ann, "gasoline", 99999, null, full)
	naval_check(fuel && fuel.asked == round(full.reagents.maximum_volume) && fuel.fuel_container() == full && !fuel.pay_total, "it asks no more fuel than its container holds, unpaid")
	var/obj/standing_request/third = D.post_standing_request(ann, "cloth", 5)
	naval_check(third && !D.post_standing_request(ann, "brass", 5) && findtext(D.standing_request_refusal(ann), "already"), "a party posts three requests at one depot at most")

	// ---- Filling, in part ----
	var/obj/item/stack/material/wood/wood = new(bob)
	naval_check(!steel.fill(bob, wood), "the wrong goods are not taken")
	var/obj/item/stack/material/steel/sheets = new(bob)
	sheets.amount = 20
	bob.r_hand = sheets
	naval_check(steel.fill(bob, sheets) == 20 && steel.wanted == 30 && steel.received() == 20 && steel.paid == 40 && coins.amount == 60, "twenty sheets are taken, counted and paid their share")
	var/paid_bob = 0
	for (var/obj/item/stack/money/dollar/M in bob.contents)
		paid_bob += M.amount
	naval_check(paid_bob == 40, "the deliverer holds the pay ([paid_bob])")
	naval_check(sheets.loc == steel.store(), "the sheets went into the store")
	var/obj/item/stack/material/steel/more = new(bob)
	more.amount = 45
	var/took = steel.fill(bob, more)
	naval_check(took == 30 && more.amount == 15 && !QDELETED(more) && steel.wanted == 0 && steel.received() == 50, "a bigger stack fills only what is wanted ([took], [more.amount] left, [steel.received()] in store)")
	naval_check(steel.paid == 100 && coins.loc == bob && !steel.pay_stack(), "the last share empties the pay ([steel.paid])")
	naval_check(!steel.fill(bob, more), "a filled request takes nothing more")
	naval_check(findtext(steel.describe(), "filled") && findtext(steel.describe(), "50 waiting"), "the board shows it filled and waiting")

	// ---- Fuel ----
	var/obj/item/weapon/reagent_containers/glass/barrel/can = new(bob)
	can.reagents.add_reagent("gasoline", 30)
	can.reagents.add_reagent("diesel", 5)
	naval_check(fuel.fill(bob, can) == 30 && can.reagents.get_reagent_amount("diesel") == 5 && !can.reagents.get_reagent_amount("gasoline") && fuel.received() == 30 && fuel.wanted == fuel.asked - 30, "only the asked fuel is poured over, and exactly that much")

	// ---- Collecting and withdrawing ----
	var/before = 0
	for (var/obj/item/stack/material/steel/S in ann.contents)
		before += S.amount
	naval_check(steel.collect(ann) && !steel.received(), "the poster collects the store")
	var/got = 0
	for (var/obj/item/stack/material/steel/S in ann.contents)
		got += S.amount
	naval_check(got - before == 50, "exactly what was handed in comes out: no more, no less")
	naval_check(!fuel.collect(ann) && fuel.fuel_container() == full, "a running fuel request keeps its container")
	fuel.withdraw(ann)
	naval_check(QDELETED(fuel) && full.loc == ann && full.reagents.get_reagent_amount("gasoline") == 30, "withdrawn, the container comes back with the fuel in it")
	var/obj/item/stack/money/dollar/pay2 = new(ann)
	pay2.amount = 7
	var/obj/standing_request/brass = D.post_standing_request(ann, "brass", 3, pay2)
	var/obj/item/stack/material/brass/ingot = new(bob)
	ingot.amount = 1
	naval_check(brass.fill(bob, ingot) == 1 && brass.paid == 2, "shares round down")
	var/obj/item/stack/material/brass/rest = new(bob)
	rest.amount = 2
	naval_check(brass.fill(bob, rest) == 2 && brass.paid == 7, "and the last delivery gets the rest")

	// ---- A destroyed depot spills, nothing vanishes ----
	var/obj/item/stack/money/dollar/pay3 = new(ann)
	pay3.amount = 9
	qdel(brass)
	var/obj/standing_request/last = D.post_standing_request(ann, "rubber", 10, pay3)
	var/obj/item/stack/material/rubber/r = new(bob)
	r.amount = 4
	last.fill(bob, r)
	var/turf/T = get_turf(D)
	qdel(D)
	var/rubber = 0
	var/money = 0
	for (var/obj/item/stack/material/rubber/R in T)
		rubber += R.amount
	for (var/obj/item/stack/money/dollar/M in T)
		money += M.amount
	naval_check(rubber == 4 && money == 9 - last.paid, "a destroyed depot leaves the goods and the pay left on the ground")

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
