// The docking view (code/modules/space/docking_view.dm, docs/docking-view.md):
// the sums behind the readouts, the docking sites a pod is offered and what it
// reads against them, the lamps a hard dock asks for, the scope's picture,
// the orders the window sends a pod, and a spacecraft's hatches, the ports
// near her and her run in until she lies hatch to hatch.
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
/obj/map_metadata/nomads/orbit/probe
	lot_size = 64
/obj/map_metadata/nomads/orbit/probe/New()
	return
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

/obj/structure/probe_rock
	name = "probe rock"
	anchored = TRUE
	density = TRUE

/proc/probe_lamp(list/reading, label)
	for (var/list/L in reading["lamps"])
		if (L[1] == label)
			return L[2]
	return -1

/proc/probe_lamps_lit(list/reading)
	var/list/lamps = reading["lamps"]
	if (!length(lamps))
		return FALSE
	for (var/list/L in lamps)
		if (!L[2])
			return FALSE
	return TRUE

/proc/naval_checks()
	// Parties are the ones a crew came up with (persistence/party_train.dm).
	shard_group.enabled = TRUE
	shard_group.kind = "ORBIT"
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/beta = orbit_claim_lot("station:civ:gaia:Beta")
	naval_check(alpha == 1 && beta == 2, "two stations hold lots 1 and 2")

	// ---- The sums ----
	var/list/sol = docking_view_solution(0, 0, 3, 0, 10, 0)
	naval_check(sol[1] == 10 && sol[2] == 0 && sol[3] == 10 && sol[4] == 3, "a mover heading straight for a point closes it at its own speed")
	sol = docking_view_solution(0, 0, 0, 2, 3, -4)
	naval_check(sol[3] == 5 && abs(sol[4] + 1.6) < 0.001, "and one heading away opens the gap by the share of its speed along the line ([sol[4]])")
	sol = docking_view_solution(5, 5, 1, 1, 5, 5)
	naval_check(sol[3] == 0 && sol[4] == 0, "on the point there is no closing speed to read")
	naval_check(docking_view_square_error(30) == -30 && docking_view_square_error(50) == 40 && docking_view_square_error(350) == 10 && docking_view_square_error(180) == 0, "a heading reads its error to the nearest of the four sides")

	// ---- A pod and its sites ----
	var/party = "civ:gaia:Alpha"
	var/obj/structure/habitat_core/C = habitat_unfold(orbit_lot_turf(alpha, 20, 20), "workshop")
	var/mob/living/human/naval_probe/H = new(orbit_lot_turf(alpha, 30, 26))
	H.party_train_party = party
	var/mob/living/human/naval_probe/O = new(orbit_lot_turf(alpha, 40, 26))
	O.party_train_party = "civ:gaia:Beta"
	var/obj/structure/orbit_pod/P = new(orbit_lot_turf(alpha, 30, 23))
	P.party = party
	naval_check(C && P, "a module and a pod near it")
	var/list/sites = P.docking_sites()
	var/list/first = length(sites) ? sites[1] : list("", "", null, 0)
	naval_check(length(sites) == 4 && first[1] == "24,20" && first[4] == EAST && findtext(first[2], "workshop module, east side"), "a lone module offers a site on each side, the nearest first ([length(sites)], [first[1]], [first[2]])")
	var/obj/structure/probe_rock/rock = new(orbit_lot_turf(alpha, 20, 26))
	naval_check(length(P.docking_sites()) == 3, "a site with something in the way is not offered")
	qdel(rock)

	var/list/R = P.docking_reading(H)
	var/list/T = R["target"]
	naval_check(R["kind"] == "pod" && R["tank"] == 60 && R["propellant"] == 20 && R["speed"] == 0 && R["heading"] == 0, "a pod at rest reads its tank, its propellant and no drift")
	naval_check(T && T["id"] == "24,20" && T["dx"] == -6 && T["dy"] == -3 && abs(T["range"] - 6.7) < 0.01 && T["closing"] == 0, "and the nearest site: 6 m west, 3 m south, 6.7 m off ([T ? T["dx"] : "none"], [T ? T["dy"] : ""], [T ? T["range"] : ""])")
	naval_check(probe_lamp(R, "REST") == 1 && probe_lamp(R, "SQUARE") == 1 && probe_lamp(R, "ON TILE") == 1 && probe_lamp(R, "LINED UP") == 0 && probe_lamp(R, "STEADY") == 1 && !probe_lamps_lit(R), "at rest and square, but not lined up")
	R = P.docking_reading(H, "20,24")
	T = R["target"]
	naval_check(T && T["id"] == "20,24" && T["dx"] == -10 && T["dy"] == 1, "another site can be picked to read against")
	R = P.docking_reading(H, "nowhere")
	T = R["target"]
	naval_check(T && T["id"] == "24,20", "a site that is not offered falls back to the nearest")

	// ---- Drift ----
	var/pushed = P.push(32, 270, H)
	naval_check(isnull(pushed), "a push west ([pushed])")
	R = P.docking_reading(H)
	T = R["target"]
	naval_check(R["vx"] == -1 && R["vy"] == 0 && R["speed"] == 1 && T["closing"] > 0.85 && T["closing"] < 0.95, "32 px/s reads as a metre a second, most of it closing the site ([T["closing"]])")
	naval_check(R["ram"] == 0.75 && length(R["warn"]) && findtext(jointext(R["warn"], " "), "Closing too fast") && probe_lamp(R, "REST") == 0, "closing faster than a bump the frame can take is warned of")
	P.orbit_body_drift.drift_step(1)
	R = P.docking_reading(H)
	T = R["target"]
	naval_check(abs(T["dx"] + 5) < 0.05 && T["dy"] == -3, "a second of drift brings the site a metre nearer ([T["dx"]])")
	naval_check(isnull(P.brake(null, H)) && P.docking_reading(H)["speed"] == 0, "braked, it reads no drift")

	// ---- The lamps ----
	P.orbit_body_drift.stop_dead()
	P.loc = orbit_lot_turf(alpha, 24, 20)
	R = P.docking_reading(H)
	T = R["target"]
	naval_check(T["id"] == "24,20" && T["dx"] == 0 && T["dy"] == 0 && T["range"] == 0, "on its site the offsets read nothing")
	naval_check(probe_lamps_lit(R) && isnull(P.dock_refusal(H)), "every lamp is lit exactly when the pod may hard dock")
	P.set_orbit_heading(30)
	R = P.docking_reading(H)
	naval_check(probe_lamp(R, "SQUARE") == 0 && R["square"] == -30 && !isnull(P.dock_refusal(H)), "off square, the lamp is dark and the error reads -30")
	P.set_orbit_heading(0)
	H.forceMove(orbit_lot_turf(alpha, 26, 21))
	R = P.docking_reading(H)
	naval_check(probe_lamp(R, "CLEAR") == 0 && findtext("[P.dock_refusal(H)]", "hull"), "someone standing where the hull unfolds darkens the last lamp")
	H.forceMove(orbit_lot_turf(alpha, 30, 26))

	// ---- The context display (code/modules/mfd/context_mfd.dm) ----
	naval_check(P.mfd_kind() == "spacecraft" && isnull(P.mfd_pages(H)) && !length(P.mfd_reading("DOCK", H, null)), "a pod out of reach shows no DOCK page")
	naval_check(isnull(mfd_context_source(H)), "standing off a pod, the context display does not follow it")
	P.buckled_mob = H
	H.buckled = P
	var/list/pages = P.mfd_pages(H)
	R = P.mfd_reading("DOCK", H, null)
	naval_check(pages && pages.len == 2 && pages[1] == "DOCK" && pages[2] == "TRAFFIC" && R["kind"] == "pod" && R["clamped"] == 1 && R["can_open"] == 1 && islist(R["lamps"]), "clamped on, the pod's DOCK page reads the docking view's own numbers")
	naval_check(mfd_context_source(H) == P, "clamped on, the context display follows the pod")
	naval_check(istext(P.mfd_order("DOCK", "brake", null, H, null)) && istext(P.mfd_order("HELM", "open", null, H, null)), "the pod's DOCK page only opens the docking view; flying stays there")
	P.buckled_mob = null
	H.buckled = null

	// ---- The scope ----
	var/list/rows = docking_view_scan(orbit_lot_turf(alpha, 24, 20), 4, null)
	naval_check(length(rows) == 9 && length(rows[1]) == 9 && rows[5] == "__#      " && rows[3] == "###      " && rows[1] == "         ", "the scope's picture reads deck, hull and open space, north first ('[length(rows) >= 5 ? rows[5] : ""]')")
	var/list/bodies = docking_view_bodies(orbit_lot_turf(alpha, 20, 20), 8, null)
	var/list/body = length(bodies) ? bodies[1] : list("", 0, 0, 0)
	naval_check(length(bodies) == 1 && body[1] == "pod" && body[2] == 128 && body[3] == 0, "a pod near is sent apart, by pixels from the centre")
	naval_check(!length(docking_view_bodies(orbit_lot_turf(alpha, 20, 20), 8, P)), "the viewer's own pod is left out")

	// ---- Orders ----
	var/datum/docking_view/V = new
	V.viewer = H
	V.pod = P
	naval_check(!V.usable(), "a view with nobody at a window is not usable")
	var/list/kept = V.reading()
	var/obj/structure/probe_rock/late = new(orbit_lot_turf(alpha, 20, 26))
	naval_check(length(kept["targets"]) == 4 && length(V.reading()["targets"]) == 4 && length(V.reading(TRUE)["targets"]) == 3, "the view looks for sites again only with each picture of the scope")
	qdel(late)
	V.reading(TRUE)
	naval_check(isnull(V.pod_order(H, "push", "e")) && P.under_way() && P.orbit_body_drift.vel_x == 8, "a push from the window is one key press of thrust")
	naval_check(isnull(V.pod_order(H, "nudge", "w")) && P.orbit_body_drift.vel_x == 6, "a fine push is a quarter of it")
	naval_check(isnull(V.pod_order(H, "brake", null)) && P.orbit_body_drift.speed() == 0, "the brake stops it")
	var/before = P.propellant
	naval_check(isnull(V.pod_order(H, "turn", "15")) && abs(before - P.propellant - 15 / 45) < 0.001, "a turn costs what the pod's own turn costs")
	P.orbit_body_drift.drift_step(5)
	naval_check(P.orbit_heading == 15 && isnull(V.pod_order(H, "square", null)), "square up turns it to the nearest side")
	P.orbit_body_drift.drift_step(5)
	naval_check(P.orbit_heading == 0, "and it comes to rest facing north")
	naval_check(isnull(V.pod_order(H, "face", "90")), "face takes a heading")
	P.orbit_body_drift.drift_step(10)
	naval_check(P.orbit_heading == 90, "and turns to it")
	naval_check(length(V.pod_order(H, "push", "up")) && length(V.pod_order(H, "turn", "400")) && length(V.pod_order(H, "open the pod bay doors", null)), "orders the thrusters do not know are refused")
	before = P.propellant
	naval_check(length(V.pod_order(O, "push", "n")) && P.propellant == before && !P.under_way(), "another party's orders are refused by the pod itself")
	R = P.docking_reading(O)
	naval_check(length(R["dead"]), "and their window says why")
	orbit_pod_steer(P, H)
	naval_check(!length(docking_views()), "nobody without a window has a view kept open")
	qdel(V)

	// ---- A spacecraft: hatches and ports ----
	var/obj/structure/habitat_core/airlock/dock = habitat_unfold(orbit_lot_turf(beta, 40, 40), "airlock", /obj/structure/habitat_core/airlock, WEST)
	var/obj/structure/docking_port/port = new(orbit_lot_turf(beta, 38, 40))
	naval_check(dock && port.outward() == WEST && docking_view_port_way(port) == WEST, "a station airlock with a port on its outer hatch")
	var/obj/structure/habitat_core/Q = habitat_unfold(orbit_lot_turf(beta, 20, 40), "quarters")
	var/obj/structure/habitat_core/A = habitat_unfold(orbit_lot_turf(beta, 24, 40), "airlock", /obj/structure/habitat_core/airlock, EAST)
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(beta, 20, 39))
	naval_check(Q && A && helm.helm_token() && helm.ship, "a ship of two modules lies off the station")
	helm.party = party
	helm.propellant = 60
	var/mob/living/human/naval_probe/crew = new(orbit_lot_turf(beta, 21, 39))
	crew.party_train_party = party
	var/list/hatches = helm.docking_hatches()
	var/list/hatch = length(hatches) ? hatches[1] : list("", "", null, 0)
	naval_check(length(hatches) == 1 && hatch[1] == "6,1" && hatch[4] == EAST && findtext(hatch[2], "airlock module, east hatch"), "her one outer hatch is her airlock's, facing east ([length(hatches)], [hatch[1]])")
	var/list/ports = helm.docking_ports_near()
	var/list/near = length(ports) ? ports[1] : list("", "", null, 0, null)
	var/turf/mate = near[3]
	naval_check(length(ports) == 1 && near[5] == port && mate && mate == orbit_lot_turf(beta, 37, 40) && near[4] == EAST, "the port is listed with the tile her hatch must stand on and the way it must face")
	R = helm.docking_reading(crew)
	T = R["target"]
	naval_check(R["kind"] == "ship" && R["tank"] == 120 && R["propellant"] == 60 && T && T["dx"] == 11 && T["dy"] == 0 && T["range"] == 11 && T["welcome"] == 0, "she reads 11 m to run, to a port shut to her")
	naval_check(probe_lamp(R, "REST") == 1 && probe_lamp(R, "FACING") == 1 && probe_lamp(R, "LINED UP") == 0 && probe_lamp(R, "WELCOME") == 0 && probe_lamp(R, "STEADY") == 1, "her lamps say so")
	port.welcome = "everyone"
	R = helm.docking_reading(crew)
	naval_check(probe_lamp(R, "WELCOME") == 1, "a port open to everyone lights the welcome lamp")
	var/list/helm_pages = helm.mfd_pages(crew)
	R = helm.mfd_reading("DOCK", crew, null)
	naval_check(helm.mfd_kind() == "spacecraft" && helm_pages && helm_pages[1] == "DOCK" && R["kind"] == "ship" && R["can_open"] == 1 && !R["lanes"], "at her helm, the DOCK page reads the docking view's own numbers")
	naval_check(isnull(mfd_context_source(crew)), "standing by her helm, the context display does not take it")
	mfd_context_station_used(crew, helm)
	naval_check(mfd_context_source(crew) == helm, "once her helm is worked, the context display follows it")
	crew.mfd_station_used = null

	// ---- Her thrusters from the window ----
	var/datum/docking_view/W = new
	W.viewer = crew
	W.helm = helm
	naval_check(length(W.helm_order(crew, "turn", "15")) && length(W.helm_order(crew, "push", "f")), "a ship takes only pushes along the plane")
	naval_check(isnull(W.helm_order(crew, "push", "e")) && helm.thrust_left == 1 && helm.thrust_dir == EAST, "a push from the window fires her thrusters for a tile")
	R = helm.docking_reading(crew)
	T = R["target"]
	naval_check(R["speed"] == 2 && T["closing"] == 2 && probe_lamp(R, "REST") == 0 && !length(R["dead"]), "under way she reads her pace, all of it closing")
	naval_check(length(W.helm_order(crew, "push", "e")), "and takes no second order until she stops")
	naval_check(helm.thrust_one() && helm.thrust_left == 0 && helm.propellant == 59, "the tile costs a unit")
	// She glides over the tile for as long as it took her.
	helm.thrust_tile_at = world.time - helm.tile_took - 2
	R = helm.docking_reading(crew)
	T = R["target"]
	naval_check(T["dx"] == 10 && R["speed"] == 0, "and leaves 10 m to run")
	var/moved = 0
	for (var/i in 1 to 10)
		helm.thrust_left = 1
		helm.thrust_dir = EAST
		if (helm.thrust_one())
			moved++
	R = W.reading(TRUE)
	T = R["target"]
	naval_check(moved == 10 && T["dx"] == 0 && T["dy"] == 0 && probe_lamps_lit(R), "run in, she lies hatch to hatch with every lamp lit ([moved], [T["dx"]])")
	port.storey_fitting = 1
	naval_check(!probe_lamps_lit(helm.docking_reading(crew)) && probe_lamp(helm.docking_reading(crew), "LINED UP") == 0, "a port on another deck than her hatch does not read as lined up")
	port.storey_fitting = 0
	rows = R["scan"]
	var/row = length(rows) == 33 ? rows[17] : ""
	naval_check(R["radius"] == 16 && copytext(row, 17, 19) == "OD" && copytext(row, 16, 17) == "o" && copytext(row, 19, 20) == "_", "the scope is centred on her hatch, hard against the port ('[copytext(row, 14, 21)]')")
	var/list/at = R["at"]
	var/list/sc = R["sc"]
	var/turf/pictured = orbit_lot_turf(beta, 37, 40)
	naval_check(at[1] == pictured.x && at[2] == pictured.y && sc[1] == pictured.x && sc[2] == pictured.y && R["helm"][1] == -6 && R["helm"][2] == -1, "and the reading says where its picture was taken")
	naval_check(!port.outward() && docking_view_port_way(port) == WEST, "the port still knows its way out with her hull against it")
	helm.thrust_left = 1
	helm.thrust_dir = EAST
	naval_check(!helm.thrust_one(), "she cannot push on through the station")
	text2file(json_encode(W.reading(TRUE)), "reading_ship_docked.json")
	for (var/i in 1 to 4)
		helm.thrust_left = 1
		helm.thrust_dir = WEST
		helm.thrust_one()
	helm.thrust_left = 1
	helm.thrust_dir = SOUTH
	helm.thrust_one()
	port.welcome = "owners"
	helm.thrust_left = 1
	helm.thrust_dir = EAST
	text2file(json_encode(W.reading(TRUE)), "reading_ship_closing.json")
	helm.thrust_left = 0
	qdel(W)

	// ---- Readings for the window's pictures (tests/orbit_world/README.md) ----
	var/obj/structure/habitat_core/C2 = habitat_unfold(orbit_lot_turf(alpha, 16, 20), "quarters")
	var/obj/structure/orbit_pod/other = new(orbit_lot_turf(alpha, 31, 12))
	other.set_orbit_heading(40)
	V = new
	V.viewer = H
	V.pod = P
	P.orbit_body_drift.stop_dead()
	P.loc = orbit_lot_turf(alpha, 24, 20)
	P.set_orbit_heading(90)
	text2file(json_encode(V.reading(TRUE)), "reading_pod_ready.json")
	P.loc = orbit_lot_turf(alpha, 31, 24)
	P.set_orbit_heading(290)
	P.propellant = 7.4
	P.orbit_body_drift.push(26, 262)
	P.orbit_body_drift.drift_step(0.3)
	text2file(json_encode(V.reading(TRUE)), "reading_pod_closing.json")
	naval_check(C2 && fexists("reading_pod_closing.json") && fexists("reading_ship_docked.json"), "the readings are written out for the window's pictures")
	qdel(V)

/proc/naval_run()
	try
		naval_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	// These checks are about passage, not weather (craft/chart_hazards.dm).
	chart_hazards_off = TRUE
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/nomads/orbit/probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
