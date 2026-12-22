// Space traffic control (code/modules/space_traffic/, docs/space-traffic.md)
// in a running orbit world: what radar reads of a craft with and without a
// transponder, the traffic console's calls, the needles a docking beacon
// gives, the autopilot that flies a ship in and out, what makes it break off,
// and the freighter that brings cargo to a port.
/obj/map_metadata/nomads/orbit/traffic_fixture
	lot_size = 64
/obj/map_metadata/nomads/orbit/traffic_fixture/New()
	return

/mob/living/human/traffic_probe/New()
	return

/obj/structure/traffic_probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

// The fixture has no cable grid: each machine's power is stood in for.
var/traffic_probe_beacon_power = TRUE
/obj/structure/ils/docking_beacon/ils_powered()
	return traffic_probe_beacon_power
/obj/structure/radar_station/radar_powered()
	return TRUE
/obj/structure/control_tower/tower_powered()
	return TRUE

/world
	hub = ""
	hub_password = ""
	maxx = 192
	maxy = 192
	maxz = 1
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Space traffic fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "space_traffic_result.txt")
	del(world)
	sleep(1)

/proc/st_check(condition, message)
	world.log << "[condition ? "pass" : "FAIL"]: [message]"
	if (!condition)
		text2file("FAIL: [message]", "space_traffic_result.txt")
		del(world)
		sleep(1)

/// Takes the autopilot's next turn now instead of when its timer is due.
/proc/st_turn(datum/dock_autopilot/A)
	A.stop_timer()
	A.turn_now()
	// Looking for a way may take more than a tick.
	while (A.thinking)
		sleep(1)

/// Flies the autopilot until it stops, reaches phase until, or has taken most turns. Returns the turns it took.
/proc/st_fly(datum/dock_autopilot/A, until = null, most = 400)
	. = 0
	while (A.running() && A.phase != until && . < most)
		st_turn(A)
		.++

/// Waits until freighter F has come into sight.
/proc/st_seen(obj/structure/space_freighter/F)
	for (var/i in 1 to 100)
		if (!F || F.density)
			return
		sleep(1)

/proc/st_blip(obj/structure/radar_station/R, obj/structure/A)
	var/list/data = R.scope_data(null)
	var/list/at = A.traffic_at()
	for (var/list/C in data["c"])
		if (C[1] == round(at[1]) - R.x && C[2] == round(at[2]) - R.y)
			return C
	return null

/proc/st_sweep(obj/structure/radar_station/R)
	R.scope_record(R.radar_contacts())

/proc/st_call(obj/structure/control_tower/T, id, obj/structure/A, label = null)
	T.tower_call_done()
	return T.tower_send(id, "\ref[A]", label, "probe")

// Puts the ship back in the clear with her hatch dx, dy tiles off the mate tile.
/proc/st_put(obj/structure/chart_helm/orbit/helm, obj/structure/docking_port/P, dx, dy)
	var/datum/dock_autopilot/ship/A = helm.autodock_set()
	A.switch_off()
	helm.tile_took = 0
	helm.thrust_left = 0
	var/turf/mate = P.approach_mate()
	A.hatch = A.hatches_for(P)[1]
	var/list/at = A.hatch_at()
	var/datum/craft_body/turfs/spacecraft/B = helm.ship.body
	var/turf/O = B.origin()
	return B.move_to(O.x + mate.x + dx - at[1], O.y + mate.y + dy - at[2], NORTH)

// Two arms, two tiles deep and three apart, joined at the south.
/datum/dock_autopilot/traffic_probe_u/hatch_at()
	return list(flown.x, flown.y - 12)

/datum/dock_autopilot/traffic_probe_u/hull()
	return list(list(0, 0), list(1, 0), list(2, 0), list(3, 0), list(4, 0), list(0, 1), list(4, 1))

/datum/dock_autopilot/traffic_probe_u/tile_blocked(turf/T)
	for (var/list/O in hull())
		if (T.x == flown.x + O[1] && T.y == flown.y - 12 + O[2])
			return "her own hull"
	return null

/proc/st_checks()
	shard_group.enabled = TRUE
	shard_group.kind = "ORBIT"
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/beta = orbit_claim_lot("station:civ:gaia:Beta")
	st_check(alpha == 1 && beta == 2 && open_space_eva(), "two stations hold lots 1 and 2")
	var/party = "civ:gaia:Beta"

	// ---- A station with a port to the west, and a ship of its party ----
	habitat_unfold(orbit_lot_turf(beta, 50, 40), "airlock", /obj/structure/habitat_core/airlock, WEST)
	var/obj/structure/docking_port/port = new(orbit_lot_turf(beta, 48, 40))
	habitat_unfold(orbit_lot_turf(beta, 14, 30), "quarters")
	habitat_unfold(orbit_lot_turf(beta, 18, 30), "airlock", /obj/structure/habitat_core/airlock, EAST)
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(beta, 14, 29))
	st_check(helm.helm_token() && helm.ship, "a ship of two modules lies off the station")
	helm.party = party
	helm.propellant = 120
	var/mob/living/human/traffic_probe/crew = new(orbit_lot_turf(beta, 15, 29))
	crew.party_train_party = party
	st_check(port.approach_way() == WEST && port.approach_label() == "W1" && port.approach_mate() == orbit_lot_turf(beta, 47, 40), "the port opens to the west and is called W1")

	// ---- The beacon and its needles ----
	st_check(!port.approach_beacon() && findtext(helm.autodock_in(crew), "docking beacon"), "with no docking beacon she cannot fly in by herself")
	var/obj/structure/ils/docking_beacon/beacon = new(orbit_lot_turf(beta, 49, 42))
	st_check(beacon.beacon_port() == port && port.approach_beacon() == beacon, "a docking beacon lights the nearest port")
	traffic_probe_beacon_power = FALSE
	st_check(!port.approach_beacon() && findtext(helm.autodock_in(crew), "docking beacon"), "without power it is dark")
	traffic_probe_beacon_power = TRUE
	var/turf/mate = port.approach_mate()
	var/list/G = port.approach_guidance(mate.x - 12, mate.y + 2, 1, 0)
	st_check(G["lit"] && G["along"] == 12 && G["cross"] == -2 && G["closing"] == 1 && G["limit"] == 2 && G["in"] && !G["fast"] && !G["off"], "the needles read 12 m out, 2 m left of the line and closing at 1 m/s ([G["along"]], [G["cross"]], [G["closing"]])")
	G = port.approach_guidance(mate.x - 6, mate.y - 4, 2, 0)
	st_check(G["cross"] == 4 && !G["in"] && G["off"] && !G["fast"], "4 m right of the line 6 m out is off the corridor")
	G = port.approach_guidance(mate.x - 6, mate.y, 2, 0)
	st_check(G["in"] && G["fast"] && G["limit"] == 1, "on the line, 2 m/s is too fast 6 m out")
	st_check(dock_speed_limit(2) == 0.5 && dock_speed_limit(10) == 1 && dock_speed_limit(11) == 2, "the safe closing speed falls on the way in")
	st_check(st_put(helm, port, -6, 0), "she lies on the centre line")
	helm.thrust_tile_at = world.time
	helm.tile_took = 5
	helm.thrust_dir = EAST
	var/list/reading = helm.docking_reading(crew)
	var/list/guide = reading["guide"]
	var/list/warnings = reading["warn"]
	st_check(islist(guide) && guide["along"] == 6 && guide["cross"] == 0 && guide["fast"] && findtext(jointext(warnings, " "), "too fast"), "her docking view carries the needles and the warning")

	// ---- Radar, with and without a transponder ----
	var/obj/structure/radar_station/radar = new(orbit_lot_turf(beta, 52, 44))
	st_check(st_put(helm, port, -20, -10), "she lies out in the open")
	st_check(radar.switch_on(null) && radar.scope_range() > 100, "the radar runs in orbit and sees farther than on land")
	st_sweep(radar)
	var/list/blip = st_blip(radar, helm)
	st_check(blip && isnull(blip[9]) && blip[5] == "" && findtext(blip[7], "Unidentified craft"), "with no transponder she is a bare blip")
	var/obj/item/aircraft_transponder/box = new(helm)
	helm.transponder_switch(TRUE)
	st_sweep(radar)
	blip = st_blip(radar, helm)
	var/list/tag = blip ? blip[9] : null
	st_check(tag && tag[1] == "spacecraft" && tag[2] > 20 && blip[5] == helm.traffic_name(null) && findtext(blip[7], " m "), "with one the scope reads her name, type and range")
	helm.thrust_dir = EAST
	st_check(helm.thrust_tile(5) && helm.thrust_tile(5), "she moves two tiles")
	st_sweep(radar)
	blip = st_blip(radar, helm)
	st_check(blip && blip[9][3] > 0 && findtext(blip[7], "closing at"), "and the radar measures how fast she closes ([blip ? blip[9][3] : "no blip"])")
	helm.transponder_switch(FALSE)
	st_sweep(radar)
	blip = st_blip(radar, helm)
	st_check(blip && isnull(blip[9]) && blip[5] == "" && !findtext(blip[7], helm.traffic_name(null)), "switched off she is a bare blip again")
	helm.transponder_switch(TRUE)
	st_sweep(radar)

	// ---- The traffic console ----
	var/obj/structure/control_tower/tower = new(orbit_lot_turf(beta, 51, 40))
	st_check(tower.switch_on(null) && tower.tower_port("W1") == port, "the traffic console knows the station's port")
	st_check(findtext(st_call(tower, "port", helm), "Pick a port"), "a port has to be picked before it is given")
	st_check(isnull(st_call(tower, "port", helm, "W1")) && findtext(helm.tower_call, "use port W1") && helm.tower_given_port() == port, "the controller gives her port W1")
	st_check(isnull(helm.traffic_answer("again", crew)) && helm.tower_answer == "say again" && tower.tower_replies[helm] == "say again", "her helm can ask to have it said again")
	st_check(isnull(st_call(tower, "dock", helm, "W1")) && findtext(helm.tower_call, "cleared to dock, port W1") && isnull(helm.tower_answer), "and clears her to dock there")
	st_check(isnull(helm.traffic_answer("unable", crew)) && helm.tower_answer == "unable" && isnull(helm.traffic_answer("wilco", crew)) && helm.tower_answer == "wilco", "she answers unable or wilco")
	st_check(isnull(helm.traffic_answer("dock", crew)) && helm.tower_answer == "request docking" && tower.tower_replies[helm] == "request docking", "a request to dock shows on her page as the console hears it")
	helm.traffic_answer("wilco", crew)
	var/obj/structure/orbit_pod/pod = new(orbit_lot_turf(beta, 40, 14))
	pod.party = party
	new /obj/item/aircraft_transponder(pod)
	pod.transponder_switch(TRUE)
	st_sweep(radar)
	st_check(findtext(st_call(tower, "port", pod, "W1"), "is given to"), "a port given to one craft is not given to another")
	var/list/page = helm.space_traffic_reading()
	st_check(page["xpdr"] == "on" && page["port"] == "W1" && findtext(page["call"], "cleared to dock") && page["answer"] == "wilco" && page["can_auto"] == "in", "her TRAFFIC page shows the call, her answer and the port")
	var/list/seen = page["contacts"]
	st_check(length(seen) == 1 && !seen[1]["bare"] && seen[1]["type"] == "module pod", "and the pod near her")

	// ---- Flying in ----
	var/datum/dock_autopilot/ship/pilot = helm.autodock_set()
	var/tank = helm.propellant
	st_check(isnull(helm.autodock_in(crew)) && pilot.phase == "lineup" && port.approach_claimed() == helm, "told to dock she sets off for the port")
	st_check(helm.traffic_plan() == "port W1" && helm.dock_pilot_offer() == "stop", "and says where she is bound")
	st_fly(pilot, "approach")
	var/list/hatch = pilot.hatch_at()
	var/list/at = port.approach_coords(hatch[1], hatch[2])
	st_check(pilot.phase == "approach" && at[2] == 0 && at[1] >= 10, "she joins the centre line with room to slow down ([at[1]] m out)")
	while (pilot.phase == "approach" && at[1] > 6)
		st_turn(pilot)
		hatch = pilot.hatch_at()
		at = port.approach_coords(hatch[1], hatch[2])
	st_check(!port.latched, "and is not docked yet")
	// What the game sends its windows, to picture them with (README.md).
	var/datum/docking_view/view = new
	view.viewer = crew
	view.helm = helm
	helm.set_ship_name("Morning Star")
	text2file(json_encode(view.reading(TRUE)), "reading_docking_view.json")
	view.viewer = null
	qdel(view)
	var/turns = st_fly(pilot)
	st_check(port.latched && port.hard_docked() && !pilot.running(), "she flies in and hard docks ([turns] turns)")
	st_check(helm.tile_took == 20 && helm.propellant < tank, "at half a metre a second for the last tiles, on her own propellant")
	st_check(!(helm in space_traffic(helm.z)), "docked she is off the radar")
	st_sweep(radar)
	tower.tower_ports()
	st_check(isnull(helm.tower_given_port()) && !length(tower.tower_replies), "and the console keeps no order or answer of hers")

	// ---- Out again, and a hand on the controls ----
	st_check(helm.dock_pilot_offer() == "out" && isnull(helm.autodock_out(crew)) && !port.latched && pilot.phase == "depart", "she undocks by herself")
	st_fly(pilot)
	hatch = pilot.hatch_at()
	at = port.approach_coords(hatch[1], hatch[2])
	st_check(!pilot.running() && at[1] >= 20 && at[2] == 0, "and flies out along the centre line ([at[1]] m out)")
	st_check(!port.approach_claimed(), "the port is free again once she is clear")
	st_check(isnull(helm.autodock_in(crew)), "sent in again")
	st_fly(pilot, "approach")
	st_turn(pilot)
	helm.thrust(WEST, 1)
	st_check(!pilot.running() && !port.approach_claimed() && helm.thrust_left == 1, "any order at the helm takes her back at once")
	helm.thrust_left = 0

	// ---- What makes her break off ----
	st_check(st_put(helm, port, -16, 0) && isnull(helm.autodock_in(crew)), "sent in from the centre line")
	st_fly(pilot, "approach")
	st_turn(pilot)
	helm.thrust_tile_at = world.time
	helm.tile_took = 3
	st_turn(pilot)
	st_check(pilot.phase == "backoff" && findtext(pilot.reason, "too fast"), "coming in too fast she breaks off")
	hatch = pilot.hatch_at()
	var/before = port.approach_coords(hatch[1], hatch[2])[1]
	st_fly(pilot)
	hatch = pilot.hatch_at()
	st_check(!pilot.running() && port.approach_coords(hatch[1], hatch[2])[1] > before && !port.latched, "and backs out along the line")

	st_check(st_put(helm, port, -16, 0) && isnull(helm.autodock_in(crew)), "sent in once more")
	st_fly(pilot, "approach")
	st_turn(pilot)
	var/obj/structure/traffic_probe_rock/rock = new(orbit_lot_turf(beta, 40, 41))
	st_fly(pilot, "backoff", 12)
	st_check(pilot.phase == "backoff" && findtext(pilot.reason, "probe rock"), "something in the corridor makes her break off ([pilot.phase], [pilot.reason])")
	hatch = pilot.hatch_at()
	st_check(rock.x - hatch[1] >= 3, "she sees it ahead and stops short of it ([rock.x - hatch[1]] m)")
	st_fly(pilot)
	qdel(rock)

	st_check(st_put(helm, port, -16, 0) && isnull(helm.autodock_in(crew)), "sent in while the port is free")
	st_fly(pilot, "approach")
	traffic_probe_beacon_power = FALSE
	st_turn(pilot)
	st_check(pilot.phase == "backoff" && findtext(pilot.reason, "dark"), "a beacon that goes dark makes her break off")
	traffic_probe_beacon_power = TRUE
	st_fly(pilot)

	// ---- What a controller's call does to her autopilot ----
	st_check(st_put(helm, port, -16, 0) && isnull(helm.autodock_in(crew)), "sent in under traffic control")
	st_fly(pilot, "approach")
	st_sweep(radar)
	st_check(isnull(st_call(tower, "hold", helm)) && pilot.phase == "hold", "told to hold she stops")
	hatch = pilot.hatch_at()
	st_turn(pilot)
	var/list/still = pilot.hatch_at()
	st_check(hatch[1] == still[1] && hatch[2] == still[2], "and stays where she is")
	st_check(isnull(st_call(tower, "dock", helm, "W1")) && pilot.phase == "approach", "cleared to dock she goes on")
	st_check(isnull(st_call(tower, "around", helm)) && pilot.phase == "backoff" && isnull(helm.tower_given_port()), "waved off she breaks off and gives the port back")
	st_fly(pilot)
	st_check(!port.latched, "and does not dock")
	st_check(st_put(helm, port, -16, 0) && isnull(helm.autodock_in(crew)), "sent in past another station's console")
	st_fly(pilot, "approach")
	st_sweep(radar)
	var/obj/structure/radar_station/far_radar = new(orbit_lot_turf(alpha, 50, 40))
	var/obj/structure/control_tower/far_tower = new(orbit_lot_turf(alpha, 50, 44))
	far_radar.switch_on(null)
	far_tower.switch_on(null)
	st_sweep(far_radar)
	var/far_call = st_call(far_tower, "hold", helm)
	st_check(isnull(far_call) && pilot.phase == "approach" && findtext(helm.tower_call, "hold"), "a call from the next station is heard but does not stop her")
	st_check(isnull(st_call(tower, "port", helm, "W1")) && far_tower.tower_orders[helm] && helm.tower_given_port() == port, "nor take away the port her own station gives her")
	var/list/consoles = control_towers()
	consoles.Swap(consoles.Find(tower), consoles.Find(far_tower))
	st_check(helm.tower_given_port() == port, "whichever console was switched on first")
	st_check(!(radar in far_tower.tower_stations()), "nor does its console read this station's radar")
	qdel(far_tower)
	qdel(far_radar)
	pilot.obey("hold")
	pilot.held_phase = "depart"
	pilot.obey("around")
	st_check(pilot.phase == "depart", "waved off while held on her way out she goes on out")
	pilot.switch_off()
	st_check(isnull(st_call(tower, "around", helm)) && isnull(helm.tower_given_port()), "waved off again she gives port W1 back")
	// A hull like a U: her other arm is not in her way.
	var/datum/dock_autopilot/traffic_probe_u/U = new(helm)
	st_check(isnull(U.blocked_ahead(EAST, 4)) && isnull(U.blocked_ahead(NORTH, 4)), "a hull with a gap does not take her own far side for an obstacle")
	qdel(U)
	// A port aboard a ship is not the station's.
	var/list/ship_hatch = helm.docking_hatches()[1]
	var/obj/structure/docking_port/aboard = new(ship_hatch[3])
	var/turf/port_at = port.loc
	st_check(space_freight_port(party) == port, "freight goes to the station's port")
	port.loc = null
	st_check(spacecraft_carrying(aboard.loc) == helm && isnull(space_freight_port(party)), "and never to a port aboard a ship")
	port.loc = port_at
	qdel(aboard)

	// ---- A freighter ----
	st_check(st_put(helm, port, -30, -16), "the ship clears the corridor")
	var/obj/structure/closet/crate/crate = new(orbit_lot_turf(beta, 50, 41))
	var/obj/structure/space_freighter/F = space_freight_load(crate, party, "earth-1-4821", port)
	st_seen(F)
	st_check(F && crate.loc == F && F.call_sign == "Freighter 4821", "cargo is loaded on a freighter")
	st_check(F.density && F.dir == EAST && get_dist(F, port) > 12, "that comes into sight out in open space ([F.x - port.x], [F.y - port.y])")
	st_check(findtext(helm.autodock_in(crew), "already flying in"), "no other craft can fly in to the port she is bound for")
	st_sweep(radar)
	blip = st_blip(radar, F)
	st_check(blip && blip[9] && blip[9][1] == "freighter" && blip[5] == "Freighter 4821", "radar reads her name and type")
	st_check(space_freighter_hull_at(locate(F.x + 4, F.y + 2, F.z)) == F && !space_freighter_hull_at(locate(F.x + 5, F.y, F.z)), "she covers five tiles by three")
	var/obj/structure/traffic_probe_rock/drifter = new(locate(F.x + 2, F.y - 1, F.z))
	drifter.density = TRUE
	st_check(!step(drifter, NORTH) || TRUE, "nothing breaks when something moves against her")
	qdel(drifter)
	st_fly(F.pilot, "approach")
	st_check(isnull(st_call(tower, "hold", F)) && F.tower_answer == "wilco" && F.pilot.phase == "hold", "she answers traffic control by herself")
	st_check(isnull(st_call(tower, "dock", F, "W1")) && F.pilot.phase == "approach", "and goes on when she is cleared")
	st_turn(F.pilot)
	st_turn(F.pilot)
	st_sweep(radar)
	st_call(tower, "hold", helm)
	helm.traffic_answer("wilco", crew)
	text2file(json_encode(helm.space_traffic_reading()), "reading_traffic.json")
	text2file(tower.tower_page(crew, tower.tower_terrain_text()), "traffic_console.html")
	st_fly(F.pilot)
	st_check(space_freighter_at(port) == F && findtext(port.approach_busy(), "freighter is docked"), "she docks, and the port is taken")
	st_check(findtext(helm.autodock_in(crew), "freighter is docked"), "so the ship may not come in")
	F.unload()
	st_check(crate.loc != F && istype(get_turf(crate), /turf/floor/habitat) && get_dist(crate, port) <= 2, "her crate goes in through the hatch")
	F.set_out()
	st_check(!space_freighter_at(port) && F.pilot.phase == "depart", "she sets out again")
	st_fly(F.pilot)
	st_check(!F.density && !(F in space_traffic(F.z)), "and is gone the way she came")

	crate = new(orbit_lot_turf(beta, 50, 41))
	F = space_freight_load(crate, party, "earth-1-4822", port)
	st_seen(F)
	rock = new(orbit_lot_turf(beta, 46, 41))
	for (var/i in 1 to 40)
		if (!F.density || F.pilot.phase == "depart")
			break
		if (F.pilot.running())
			st_turn(F.pilot)
		else
			F.try_again()
	st_check(crate.loc != F && isturf(crate.loc), "kept out, she drops her cargo off and turns back")
	qdel(rock)
	st_check(!space_freight_arrives(crate, party, "earth-1-4823"), "with nobody near to see one, none is sent")
	qdel(box)

/proc/st_run()
	st_checks()
	text2file("PASS: transponders, needles, autodock, traffic control and freighters work", "space_traffic_result.txt")
	del(world)

/world/New()
	OpenPort("none")
	chart_hazards_off = TRUE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	movementMachine = new
	map = new /obj/map_metadata/nomads/orbit/traffic_fixture
	spawn(0)
		st_run()
