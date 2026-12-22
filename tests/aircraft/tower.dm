// Control tower console and cockpit TRAFFIC page cases
// (code/modules/1713/control_tower.dm, aircraft/aircraft_traffic.dm), run by
// probe.dm after the radar cases. The fixture has no cable grid, so the
// console's power is stood in for, as the radar station's is (radar.dm). The
// aircraft are the radar cases' bare axes, each with a one-frame airframe.
// The transponder aircraft keep to the fixture's strip of old open-air tiles
// (x 5 to 10), so both count the same ground level under them.

var/tower_probe_power = TRUE

/obj/structure/control_tower/tower_powered()
	return tower_probe_power

/proc/tower_probe_plane(x, y, name, height, transponder = TRUE)
	var/obj/structure/vehicleparts/axis/aircraft/A = radar_probe_contact(x, y)
	A.name = name
	A.dir = EAST
	A.altitude = height
	if (transponder)
		radar_probe_transponder(A)
	return A

/proc/tower_probe_entry(list/data, name)
	for (var/list/entry in data["c"])
		if (entry[5] == name)
			return entry
	return null

/proc/tower_probe_seen(list/contacts, name)
	for (var/list/entry in contacts)
		if (entry["name"] == name)
			return entry
	return null

/proc/tower_probe_clear(obj/structure/vehicleparts/axis/aircraft/A)
	airborne_aircraft -= A
	for (var/obj/structure/vehicleparts/frame/F in A.frames())
		F.loc = null
		qdel(F)
	A.loc = null
	qdel(A)

/proc/aircraft_tower_checks()
	var/obj/structure/control_tower/T = new(locate(5, 5, 1))
	aircraft_check(T.icon_state == "tower_off" && !T.on && !(T in control_towers()), "a new tower console is off")
	tower_probe_power = FALSE
	aircraft_check(!T.switch_on(null) && !T.on, "without power the console will not switch on")
	tower_probe_power = TRUE
	aircraft_check(T.switch_on(null) && T.on && T.icon_state == "tower_on" && (T in control_towers()), "powered, the console switches on")

	var/list/scale = T.tower_scale()
	aircraft_check(scale[1] == 1 && scale[2] == world.maxx && scale[3] == world.maxy && scale[4] == 5, "a small land is drawn a tile a cell at the scope's own scale")
	aircraft_check(length(T.tower_terrain_text()) == world.maxx * world.maxy, "the ground is sampled for the whole land")

	var/list/empty = T.tower_data(null)
	aircraft_check(!T.tower_stations().len && !length(empty["c"]) && !length(empty["m"]), "with no running radar station the picture shows no aircraft")

	var/obj/structure/vehicleparts/axis/aircraft/kestrel = tower_probe_plane(10, 40, "kestrel", 12)
	var/obj/structure/vehicleparts/axis/aircraft/ghost = tower_probe_plane(15, 25, "ghost", 9, FALSE)
	var/obj/structure/radar_station/first = new(locate(10, 10, 1))
	first.switch_on(null)
	first.scope_record(first.radar_contacts())
	first.scope_record(first.radar_contacts())
	var/obj/structure/radar_station/second = new(locate(12, 50, 1))
	second.switch_on(null)
	aircraft_check(T.tower_stations().len == 2, "the console links every running radar station of its land")

	var/list/data = T.tower_data(null)
	var/list/masts = data["m"]
	var/list/own = data["o"]
	aircraft_check(masts.len == 2 && own[1] == 5 && own[2] == 5, "the picture carries each linked mast and the console's own tile")
	var/list/entry = tower_probe_entry(data, "kestrel")
	var/list/track = entry ? entry[8] : list()
	aircraft_check(entry && entry[1] == 10 && entry[2] == 40 && entry[3] == EAST, "a contact is placed in the land's own tiles")
	aircraft_check(track.len == 6 && track[1] == 10 && track[2] == 40, "its track comes from the station that has followed it longest")
	aircraft_check(entry && findtext(entry[7], "Kestrel, aircraft: 35 tiles north"), "its readout is reckoned from the console")
	aircraft_check(entry && entry[10] == "\ref[kestrel]" && entry[11] == "" && entry[12] == "" && entry[13] == "", "with no plan filed it shows none")
	var/list/bare = tower_probe_entry(data, "")
	aircraft_check(bare && bare[1] == 15 && bare[2] == 25 && isnull(bare[9]) && bare[11] == "", "an aircraft without a transponder is a bare blip on the tower's picture too")

	kestrel.flight_plan = list("to" = flight_plan_here(), "place" = "this land", "runway" = "RWY 09", "land" = EAST, "tx" = 5, "ty" = 20, "legs" = list())
	entry = tower_probe_entry(T.tower_data(null), "kestrel")
	aircraft_check(entry && entry[11] == "RWY 09" && findtext(entry[7], "Bound for RWY 09.") && findtext(entry[12], "EN ROUTE"), "a transponder tells the tower the runway she is bound for")
	kestrel.flight_plan["to"] = "elsewhere"
	kestrel.flight_plan["place"] = "Saltmarsh"
	aircraft_check(kestrel.traffic_plan() == "RWY 09, Saltmarsh", "a plan that ends in another land names it")
	kestrel.flight_plan = null

	var/page = T.tower_page(null, T.tower_terrain_text())
	aircraft_check(findtext(page, "<canvas") && findtext(page, "Control tower") && findtext(page, "Cleared to land") && findtext(page, "id='twr'"), "the tower page carries the picture, the calls and the tower's panel")
	aircraft_check(!findtext(first.scope_page(null, first.scope_terrain_text()), "id='twr'"), "a station's own scope has no tower panel")

	// Calls.
	aircraft_check(T.tower_send("around", "\ref[ghost]", null, "probe") && !ghost.tower_call, "an aircraft without a transponder cannot be called")
	aircraft_check(T.tower_send("around", "nothing", null, "probe") && T.tower_send("sing", "\ref[kestrel]", null, "probe"), "a call needs an aircraft on the picture and a call the set has")
	aircraft_check(isnull(T.tower_send("around", "\ref[kestrel]", null, "probe")) && kestrel.tower_call == "Kestrel, go around.", "a call reaches the aircraft by name")
	aircraft_check(T.tower_send("hold", "\ref[kestrel]", null, "probe") && kestrel.tower_call == "Kestrel, go around.", "a second call waits for the first to finish")
	T.tower_call_done()
	var/list/strip = list()
	for (var/x in 6 to 13)
		for (var/y in 20 to 22)
			strip += new /obj/covers/roads/modern/runway(locate(x, y, 1))
	aircraft_check(("RWY 09" in T.tower_runway_names()) && ("RWY 27" in T.tower_runway_names()), "the land's runways can be named in a call")
	T.tower_send("land", "\ref[kestrel]", "RWY 09", "probe")
	aircraft_check(kestrel.tower_call == "Kestrel, cleared to land, RWY 09.", "a landing clearance names the runway picked")
	T.tower_call_done()
	T.tower_send("land", "\ref[kestrel]", "RWY 99", "probe")
	aircraft_check(kestrel.tower_call == "Kestrel, cleared to land.", "a runway the land does not have is left out")
	T.tower_call_done()
	var/list/strips = T.tower_strips()
	aircraft_check(length(strips[1]) >= 2, "the land's runways are drawn on the tower's picture")
	for (var/obj/covers/roads/modern/runway/C in strip)
		qdel(C)
		C.loc = null

	// Answers.
	aircraft_check(kestrel.traffic_tower() == T && isnull(kestrel.traffic_answer("wilco", null)) && kestrel.tower_answer == "wilco", "the pilot's answer goes to the tower that called")
	entry = tower_probe_entry(T.tower_data(null), "kestrel")
	aircraft_check(entry && entry[13] == "wilco", "the answer shows against her on the tower's picture")
	T.tower_send("climb", "\ref[kestrel]", null, "probe")
	T.tower_call_done()
	entry = tower_probe_entry(T.tower_data(null), "kestrel")
	aircraft_check(entry && entry[13] == "" && isnull(kestrel.tower_answer), "a new call clears the old answer")
	aircraft_check(kestrel.traffic_answer("sing", null) && ghost.traffic_answer("land", null), "an answer needs words the set has and a transponder")
	var/obj/structure/vehicleparts/axis/aircraft/osprey = tower_probe_plane(8, 42, "osprey", 13)
	first.scope_record(first.radar_contacts())
	aircraft_check(osprey.traffic_tower() == T && isnull(osprey.traffic_answer("land", null)) && T.tower_replies[osprey] == "request landing", "an aircraft no tower has called can still ask the one that has her on its picture")
	aircraft_check(osprey.traffic_answer("wilco", null) && isnull(osprey.tower_answer), "an aircraft no tower has called has no call to answer")

	// TRAFFIC page.
	aircraft_check(("TRAFFIC" in kestrel.mfd_pages(null)), "the cockpit display offers the TRAFFIC page")
	var/list/reading = kestrel.mfd_traffic()
	var/list/seen = tower_probe_seen(reading["contacts"], "osprey")
	aircraft_check(reading["xpdr"] && seen && seen["dx"] == -2 && seen["dy"] == 2 && seen["dist"] == 2 && seen["rel"] == 1 && seen["heading"] == "EAST" && !seen["bare"], "an aircraft with a transponder shows with its place and its height against hers")
	aircraft_check(seen && seen["level"] == 2 && reading["alert"] == 2, "one within five tiles at her height is close traffic")
	radar_probe_move(osprey, 10, 50)
	osprey.altitude = 15
	seen = tower_probe_seen(kestrel.traffic_contacts(), "osprey")
	aircraft_check(seen && seen["dist"] == 10 && seen["level"] == 1 && kestrel.traffic_alert() == 1, "one within twelve tiles and three levels is near traffic")
	var/list/crowd = list()
	for (var/n in 1 to 12)
		crowd += tower_probe_plane(5 + (n % 6), 36 + round(n / 6) * 2, "high [n]", 30)
	var/list/crowded = kestrel.mfd_traffic()
	seen = tower_probe_seen(crowded["contacts"], "osprey")
	aircraft_check(length(crowded["contacts"]) == 12 && crowded["alert"] == 1 && seen && seen["level"] == 1, "twelve harmless aircraft nearer do not hide the one that warns")
	for (var/obj/structure/vehicleparts/axis/aircraft/high in crowd)
		tower_probe_clear(high)
	osprey.altitude = 19
	aircraft_check(kestrel.traffic_alert() == 0, "one far above her raises no warning")
	var/list/passed = tower_probe_seen(reading["contacts"], "Unidentified")
	aircraft_check(reading["radar"] && passed && passed["bare"] && passed["dx"] == 5 && passed["dy"] == -15 && !passed["level"], "a radar station in reach passes her the aircraft that carry no transponder")
	aircraft_check(reading["call"] == "Kestrel, climb." && reading["tower"], "the page carries the tower's last call")
	first.switch_off(null)
	second.switch_off(null)
	reading = kestrel.mfd_traffic()
	aircraft_check(!reading["radar"] && !tower_probe_seen(reading["contacts"], "Unidentified") && tower_probe_seen(reading["contacts"], "osprey"), "with no radar in reach she sees only transponders")
	aircraft_check(!length(ghost.traffic_contacts()) && !ghost.mfd_traffic()["xpdr"], "without a transponder of her own she sees no one")
	aircraft_check(!T.tower_stations().len && !T.tower_sees(kestrel) && T.tower_send("around", "\ref[kestrel]", null, "probe"), "radar stations that switch off leave the tower's picture")

	tower_probe_power = FALSE
	T.tower_turn()
	aircraft_check(!T.on && T.icon_state == "tower_off" && !(T in control_towers()), "the console goes dark when its power fails")
	aircraft_check(isnull(kestrel.traffic_tower()) && kestrel.traffic_answer("wilco", null), "no tower answers once it is dark")
	aircraft_check(isnull(kestrel.tower_call) && isnull(kestrel.mfd_traffic()["call"]), "a call from a tower that went dark leaves her page")
	tower_probe_power = TRUE

	tower_probe_clear(kestrel)
	tower_probe_clear(ghost)
	tower_probe_clear(osprey)
	for (var/obj/structure/S in list(first, second, T))
		S.loc = null
		qdel(S)
