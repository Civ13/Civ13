// Station cargo (code/modules/station_cargo/station_cargo.dm) in a running
// world: requests, approval paid from the budget, the freighter's call
// delivering crates and buying what is left on the pads.
/obj/map_metadata/cargo_fixture/New()
	return

/proc/cargo_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "cargo_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 6
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Cargo fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "cargo_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/cargo_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)


	var/datum/station_cargo/office = station_cargo()
	for (var/id in station_cargo_packs())
		var/datum/cargo_pack/P = station_cargo_packs()[id]
		for (var/path in P.contents)
			cargo_check(ispath(path, /obj/item) && P.contents[path] > 0 && P.cost > 0, "pack [id] holds real goods and has a price")
	var/start = office.budget
	var/obj/structure/cargo_pad/pad = new(locate(2, 2, 1))
	var/obj/structure/cargo_pad/pad2 = new(locate(3, 2, 1))
	var/obj/structure/budget_display/D = new(locate(4, 4, 1))
	cargo_check(office.pads.len == 2 && (D in office.displays), "pads and displays join the office")
	cargo_check(office.request("nonsense", "Tester") == "There is no such crate.", "an unknown crate is refused")
	cargo_check(isnull(office.request("steel", "Tester", "hull repairs")) && office.requests.len == 1, "anyone can ask for a crate")
	cargo_check(isnull(office.request("tools", "Tester")), "a second request is taken")
	cargo_check(!office.freighter_timer && office.budget == start, "asking costs nothing and calls no freighter")
	var/datum/cargo_request/R = office.requests[1]
	cargo_check(isnull(office.approve(R, "Quartermaster")) && office.budget == start - 400 && (R in office.approved), "approving pays from the budget")
	cargo_check(office.freighter_timer && !isnull(office.freighter_eta()), "approving calls the freighter")
	office.budget = 10
	cargo_check(findtext(office.approve(office.requests[1], "Quartermaster"), "budget"), "a request the budget cannot cover is refused")
	office.budget = start - 400
	office.deny(office.requests[1], "Quartermaster")
	cargo_check(!office.requests.len, "a request can be turned down")

	var/obj/structure/closet/crate/old = new(pad2.loc)
	new /obj/item/stack/material/steel(old)
	var/obj/item/stack/material/steel/S = locate() in old
	S.amount = 10
	var/obj/item/flashlight/junk = new(pad2.loc)
	var/before = office.budget
	office.freighter_arrives()
	var/obj/structure/closet/crate/C = locate() in pad.loc
	cargo_check(C && (locate(/obj/item/stack/material/steel) in C), "the freighter leaves the crate on a pad")
	var/obj/item/stack/material/steel/delivered = locate() in C
	cargo_check(delivered.amount == 50, "a stack comes in its full amount")
	cargo_check(QDELETED(old) && office.budget == before + 50 + 20, "the freighter buys what is left on the pads ([office.budget - before])")
	cargo_check(!QDELETED(junk) && junk.loc == pad2.loc, "things it cannot sell stay on the pad")
	cargo_check(!office.approved.len && !office.freighter_timer, "the freighter goes home with nothing left to bring")
	cargo_check(findtext(D.maptext, ">[round(office.budget / 1000, 0.1)]k<"), "the budget display shows the budget")

	text2file("PASS: crates are asked for, paid for, delivered and sold", "cargo_result.txt")
	del(world)
