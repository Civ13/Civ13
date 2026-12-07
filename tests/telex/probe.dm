/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/telex_probe/New()
	return

/mob/living/human/telex_probe/update_icons()
	return

// Cable power has its own tests; the probe switches power directly.
/obj/structure/telex/telex_probe
	var/probe_power = TRUE

/obj/structure/telex/telex_probe/telex_powered()
	return probe_power && !QDELETED(src) && anchored && isturf(loc)

// The transfer agent is not running in the fixture: relays on this line count
// as on the air when the probe relay says so.
/obj/structure/telex/telex_probe/telex_line_relays()
	var/list/relays = list()
	for (var/obj/structure/telecom/relay/R in telex_relays_near(src))
		if (R.on_air())
			relays += R
	return relays

/obj/structure/telecom/relay/telex_probe
	network_key = "north"

/obj/structure/telecom/relay/telex_probe/on_air()
	return condition > 0

var/telex_probe_failures = 0
var/telex_probe_runtime = FALSE

/proc/telex_probe_check(condition, label)
	if (!condition)
		telex_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	telex_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		telex_probe_run()
	catch (var/exception/e)
		telex_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = telex_probe_failures, "runtime_error" = telex_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/telex_probe_floor(x, y)
	var/turf/T = locate(x, y, 1)
	return T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/telex_probe_blank()
	return new /obj/item/weapon/paper(locate(1, 1, 1))

/proc/telex_probe_sheets(turf/T)
	var/list/sheets = list()
	for (var/obj/item/weapon/paper/P in T)
		sheets += P
	return sheets

/proc/telex_probe_run()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			telex_probe_floor(x, y)
	telex_probe_check(telex_code_text("Hello, world! 5 tons@noon <b>") == "HELLO, WORLD 5 TONSNOON B", "telex code keeps capitals, digits and plain punctuation only")
	telex_probe_check(length(telex_code_text(jointext(new /list(400), "A"))) <= 250, "telex code caps the message length")

	// A line of poles three tiles apart, with a branch going up.
	for (var/x = 5, x <= 50, x += 3)
		new /obj/structure/phoneline(locate(x, 5, 1))
	new /obj/structure/phoneline(locate(50, 8, 1))
	var/obj/structure/telex/telex_probe/A = new(locate(4, 6, 1))
	var/obj/structure/telex/telex_probe/B = new(locate(51, 9, 1))
	var/obj/structure/telex/telex_probe/C = new(locate(26, 6, 1))
	var/obj/structure/telex/telex_probe/off_line = new(locate(30, 11, 1))
	A.station_name = "ALPHA"
	B.station_name = "BRAVO"
	C.station_name = "CHARLIE"
	off_line.station_name = "DELTA"
	var/list/seen = A.line_stations()
	telex_probe_check((B in seen) && (C in seen) && !(A in seen) && !(off_line in seen), "the line reaches every wired station and not the sender or an unwired one")
	telex_probe_check(length(utility_line_stations(off_line, /obj/structure/telex)) == 0, "a machine away from any pole finds nothing")

	var/mob/living/human/telex_probe/H = new(locate(4, 7, 1))
	telex_probe_check(B.load_paper(telex_probe_blank(), H) && B.paper_sheets == 1, "a blank sheet loads")
	var/obj/item/weapon/paper/written = telex_probe_blank()
	written.info = "secret plans"
	telex_probe_check(!B.load_paper(written, H) && B.paper_sheets == 1 && !QDELETED(written), "a written sheet is refused and kept")

	telex_probe_check(B.receive_telex("ALPHA", "BRAVO", "ARRIVE MONDAY") && B.paper_sheets == 0, "a powered machine with paper prints")
	var/list/printed = telex_probe_sheets(B.loc)
	var/obj/item/weapon/paper/P = printed.len ? printed[1] : null
	telex_probe_check(P && findtext(P.info, "TELEX ALPHA TO BRAVO") && findtext(P.info, "ARRIVE MONDAY") && P.name == "telex from ALPHA", "the printed sheet carries the header and message")

	for (var/i = 1, i <= 5, i++)
		telex_probe_check(C.receive_telex("ALPHA", "ALL STATIONS", "HOLD [i]"), "held message [i] accepted without paper")
	telex_probe_check(length(C.held_messages) == 5 && !C.receive_telex("ALPHA", "ALL STATIONS", "HOLD 6"), "the holder stops at five messages and refuses the sixth")
	C.probe_power = FALSE
	telex_probe_check(!C.receive_telex("ALPHA", "CHARLIE", "NO POWER"), "an unpowered machine gives no answer-back")
	C.probe_power = TRUE
	for (var/i = 1, i <= 3, i++)
		C.load_paper(telex_probe_blank(), H)
	telex_probe_check(length(C.held_messages) == 2 && C.paper_sheets == 0 && telex_probe_sheets(C.loc).len == 3, "loading paper prints held messages in order until the paper runs out")
	var/list/c_sheets = telex_probe_sheets(C.loc)
	var/obj/item/weapon/paper/first = c_sheets.len ? c_sheets[1] : null
	telex_probe_check(first && findtext(first.info, "HOLD 1"), "the oldest held message prints first")

	telex_probe_save_roundtrip(C)
	telex_probe_radio(A, B, H)

	telex_probe_power_restore(H)

/proc/telex_probe_power_restore(mob/living/human/telex_probe/H)
	var/turf/site = locate(60, 12, 1)
	var/obj/structure/telex/telex_probe/T = new(site)
	telex_probe_check(T.receive_telex("ALPHA", "HOTEL", "FIRST MESSAGE"), "the powered telex holds a message while out of paper")
	T.probe_power = FALSE
	T.load_paper(telex_probe_blank(), H)
	telex_probe_check(T.paper_sheets == 1 && length(T.held_messages) == 1 && !length(telex_probe_sheets(site)), "loading paper during an outage preserves the sheet and the held message")
	T.probe_power = TRUE
	telex_probe_check(T.receive_telex("BRAVO", "HOTEL", "SECOND MESSAGE"), "after power returns the next message is accepted")
	var/list/sheets = telex_probe_sheets(site)
	var/obj/item/weapon/paper/printed = length(sheets) == 1 ? sheets[1] : null
	telex_probe_check(printed && findtext(printed.info, "FIRST MESSAGE") && length(T.held_messages) == 1 && findtext(T.held_messages[1], "SECOND MESSAGE"), "the first powered delivery prints the older message before the new one")
	T.load_paper(telex_probe_blank(), H)
	sheets = telex_probe_sheets(site)
	var/obj/item/weapon/paper/new_print = length(sheets) == 2 ? sheets[2] : null
	telex_probe_check(new_print && findtext(new_print.info, "SECOND MESSAGE") && !length(T.held_messages), "another sheet prints the second message only once")

/proc/telex_probe_save_roundtrip(obj/structure/telex/telex_probe/C)
	var/turf/home = get_turf(C)
	var/savefile/F = new("telex-test.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = home.z
	C.next_send = world.time + 100
	var/ref = map_storage.BuildVarDirectory(F, C, 1)
	telex_probe_check(ref, "the real exporter saves a telex")
	if (!ref)
		return
	F.Flush()
	qdel(C)
	map_storage.clear_bookkeeping()
	var/savefile/restored = new("telex-test.sav")
	var/obj/structure/telex/telex_probe/R = map_storage.Load_Entry(restored, ref, starting_loc = home)
	telex_probe_check(R && R.station_name == "CHARLIE" && length(R.held_messages) == 2 && findtext(R.held_messages[1], "HOLD 4") && R.next_send == 0, "station name and held messages survive save and load; the send cooldown does not")

/proc/telex_probe_radio(obj/structure/telex/telex_probe/A, obj/structure/telex/telex_probe/B, mob/living/human/H)
	var/obj/structure/telecom/relay/telex_probe/near_a = new(locate(6, 6, 1))
	var/obj/structure/telecom/relay/telex_probe/off_line = new(locate(40, 11, 1))
	var/list/relays = A.telex_line_relays()
	telex_probe_check((near_a in relays) && !(off_line in relays), "a relay beside a pole on the line serves the telex; one away from the line does not")
	civ_relay_outbound_queue.Cut()
	var/list/via = A.telex_send_radio(H, "BRAVO", "SHIP COAL")
	var/list/envelope = civ_relay_outbound_queue.len ? civ_relay_outbound_queue[1] : null
	telex_probe_check(via.len == 1 && envelope && envelope["frequency"] == TELEX_RADIO_CHANNEL && envelope["key"] == "north" && envelope["name"] == "ALPHA" && envelope["verb"] == "BRAVO" && envelope["message"] == "SHIP COAL", "radiotelex queues one envelope on the telex channel with station, address and text")
	civ_relay_outbound_queue.Cut()
	// Arrival: the relay here prints at the addressed station on its line only.
	for (var/obj/item/weapon/paper/P in B.loc)
		qdel(P)
	B.paper_sheets = 2
	A.paper_sheets = 2
	telex_probe_check(telex_receive_radio(list(near_a), list("name" = "OSLO", "verb" = "BRAVO", "message" = "ship coal <b>"), "Northlands") == 1 && B.paper_sheets == 1 && A.paper_sheets == 2, "an arrival prints once, at the addressed station only")
	var/list/sheets = telex_probe_sheets(B.loc)
	var/obj/item/weapon/paper/P = sheets.len ? sheets[1] : null
	telex_probe_check(P && findtext(P.info, "TELEX OSLO (NORTHLANDS) TO BRAVO") && findtext(P.info, "SHIP COAL B") && !findtext(P.info, "<b>"), "the arrival names the far station and land, in teleprinter characters only")
	telex_probe_check(telex_receive_radio(list(near_a, near_a), list("name" = "OSLO", "verb" = "ALL", "message" = "TEST"), "Northlands") >= 2 && B.paper_sheets == 0 && A.paper_sheets == 1, "ALL reaches every station on the line, each machine once")
	telex_probe_check(!telex_receive_radio(list(near_a), list("name" = "<>", "verb" = "BRAVO", "message" = "X"), "Northlands"), "an arrival without a usable station name is dropped")
