// The orbit instrument panel (code/_onclick/hud/hud_orbit.dm): who gets which
// panel, what each tile shows from the docking view's reading, and the
// buttons working the helm's and the pod's own controls.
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

// A HUD without a client: the real New() puts plane masters on a screen.
/datum/hud/orbit_probe/New(mob/owner)
	mymob = owner

/proc/probe_person(turf/T, party)
	var/mob/living/human/naval_probe/H = new(T)
	H.hud_used = new /datum/hud/orbit_probe(H)
	H.party_train_party = party
	return H

/proc/probe_tile(mob/living/human/H, tile_type)
	for (var/obj/screen/orbit_panel/T in H.hud_used.orbit_panel)
		if (T.type == tile_type)
			return T
	return null

/proc/probe_press(mob/living/human/H, tile_type)
	var/obj/screen/orbit_panel/control/T = probe_tile(H, tile_type)
	usr = H
	var/obj/structure/craft = T ? T.worked_craft() : null
	return craft ? T.work(craft) : "no craft"

/proc/naval_checks()
	shard_group.enabled = TRUE
	shard_group.kind = "ORBIT"
	var/alpha = orbit_claim_lot("station:civ:gaia:Alpha")
	var/party = "civ:gaia:Alpha"
	naval_check(alpha == 1, "a station lot")

	// ---- Nobody at a station ----
	var/mob/living/human/naval_probe/ann = probe_person(orbit_lot_turf(alpha, 30, 30), party)
	ann.hud_used.watch_orbit_station(ann)
	naval_check(isnull(orbit_panel_station(ann)) && !ann.hud_used.orbit_panel.len, "floating in open space puts up no panel")

	// ---- The helm ----
	var/obj/structure/habitat_core/Q = habitat_unfold(orbit_lot_turf(alpha, 20, 40), "quarters")
	var/obj/structure/habitat_core/A = habitat_unfold(orbit_lot_turf(alpha, 24, 40), "airlock", /obj/structure/habitat_core/airlock, EAST)
	var/obj/structure/chart_helm/orbit/helm = new(orbit_lot_turf(alpha, 20, 39))
	naval_check(Q && A && helm.helm_token() && helm.ship, "a ship of two modules")
	helm.party = party
	helm.propellant = 60
	ann.forceMove(orbit_lot_turf(alpha, 21, 39))
	ann.dir = EAST
	naval_check(isnull(orbit_panel_station(ann)), "beside the helm with her back to it, no panel")
	ann.dir = WEST
	var/list/S = orbit_panel_station(ann)
	naval_check(S && S[1] == "helm" && S[2] == helm, "facing the helm, she is at it")
	ann.hud_used.watch_orbit_station(ann)
	naval_check(ann.hud_used.orbit_panel.len == 10 && ann.hud_used.orbit_panel_craft == helm, "the helm's panel is ten tiles ([ann.hud_used.orbit_panel.len])")
	var/obj/screen/orbit_panel/propellant/gauge = probe_tile(ann, /obj/screen/orbit_panel/propellant)
	var/obj/screen/orbit_panel/range/range_tile = probe_tile(ann, /obj/screen/orbit_panel/range)
	var/obj/screen/orbit_panel/dock/lamp = probe_tile(ann, /obj/screen/orbit_panel/dock)
	var/obj/screen/orbit_panel/thrusters/quad = probe_tile(ann, /obj/screen/orbit_panel/thrusters)
	var/obj/screen/orbit_panel/notes/notes = probe_tile(ann, /obj/screen/orbit_panel/notes)
	naval_check(gauge && gauge.shown_overlays == "needle_5" && findtext(gauge.maptext, ">60<"), "half a tank reads half way, with the units under it ([gauge ? gauge.shown_overlays : ""])")
	naval_check(range_tile && findtext(range_tile.maptext, ">--<") && findtext(notes.maptext, "NO PORT NEAR") && lamp.shown_overlays == "dock_0", "with no port near there is no range and the lamp is dark")
	naval_check(quad.shown_overlays == "thrusters_0", "sound thrusters show green")

	// ---- A port to read against ----
	var/obj/structure/habitat_core/airlock/dock = habitat_unfold(orbit_lot_turf(alpha, 40, 40), "airlock", /obj/structure/habitat_core/airlock, WEST)
	var/obj/structure/docking_port/port = new(orbit_lot_turf(alpha, 38, 40))
	naval_check(dock && port, "a station airlock with a port")
	ann.hud_used.refresh_orbit_panel()
	naval_check(findtext(range_tile.maptext, ">11<") && findtext(notes.maptext, "11 E  0 N") && findtext(notes.maptext, "NOT LINED UP") && lamp.shown_overlays == "dock_1", "the port reads 11 m east, not lined up, with most lamps lit ([lamp.shown_overlays])")

	// ---- Her thrusters from the panel ----
	naval_check(isnull(probe_press(ann, /obj/screen/orbit_panel/control/thrust/east)) && helm.thrust_left == 1 && helm.thrust_dir == EAST, "the east button fires her thrusters a tile east")
	naval_check(length(probe_press(ann, /obj/screen/orbit_panel/control/thrust/north)), "a second press waits for her to stop")
	naval_check(helm.thrust_one() && helm.propellant == 59, "the tile is run and paid for")
	ann.hud_used.watch_orbit_station(ann)
	naval_check(ann.hud_used.orbit_panel_craft == helm && findtext(range_tile.maptext, ">10<") && findtext(gauge.maptext, ">59<"), "the panel follows her: 10 m to run")
	for (var/i in 1 to 10)
		helm.thrust_left = 1
		helm.thrust_dir = EAST
		helm.thrust_one()
	ann.hud_used.refresh_orbit_panel()
	naval_check(lamp.shown_overlays == "dock_2" && findtext(notes.maptext, "HATCH TO HATCH"), "run in, the lamp turns green")
	helm.thruster_condition = 30
	helm.propellant = 10
	ann.hud_used.refresh_orbit_panel()
	naval_check(quad.shown_overlays == "thrusters_1" && findtext(notes.maptext, "PROPELLANT LOW") && findtext(notes.maptext, "THRUSTERS WORN"), "worn thrusters and a low tank are warned of")
	helm.thruster_condition = 5
	naval_check(helm.thruster_state() == 2, "and nearly spent thrusters read as failing")

	// ---- Leaving the helm ----
	var/mob/living/human/naval_probe/bob = probe_person(orbit_lot_turf(alpha, 21, 41), "civ:gaia:Beta")
	usr = bob
	var/obj/screen/orbit_panel/control/east = probe_tile(ann, /obj/screen/orbit_panel/control/thrust/east)
	naval_check(isnull(east.worked_craft()), "nobody else can press her tiles")
	ann.forceMove(orbit_lot_turf(alpha, 22, 41))
	usr = ann
	naval_check(isnull(east.worked_craft()), "nor can she, once she has stepped away")
	ann.hud_used.watch_orbit_station(ann)
	naval_check(!ann.hud_used.orbit_panel.len && isnull(ann.hud_used.orbit_panel_craft) && QDELETED(east), "and the panel comes down")

	// ---- A pod ----
	var/obj/structure/habitat_core/C = habitat_unfold(orbit_lot_turf(alpha, 20, 20), "workshop")
	var/obj/structure/orbit_pod/P = new(orbit_lot_turf(alpha, 30, 23))
	P.party = party
	ann.forceMove(get_turf(P))
	ann.buckled = P
	P.buckled_mob = ann
	S = orbit_panel_station(ann)
	naval_check(C && S && S[1] == "pod" && S[2] == P, "clamped to a pod, she is at its panel")
	ann.hud_used.watch_orbit_station(ann)
	var/obj/screen/orbit_panel/compass/compass = probe_tile(ann, /obj/screen/orbit_panel/compass)
	gauge = probe_tile(ann, /obj/screen/orbit_panel/propellant)
	range_tile = probe_tile(ann, /obj/screen/orbit_panel/range)
	lamp = probe_tile(ann, /obj/screen/orbit_panel/dock)
	notes = probe_tile(ann, /obj/screen/orbit_panel/notes)
	naval_check(ann.hud_used.orbit_panel.len == 10 && compass && compass.shown_overlays == "head_0", "the pod's panel is ten tiles, its nose north ([compass ? compass.shown_overlays : ""])")
	naval_check(gauge.shown_overlays == "needle_3" && findtext(gauge.maptext, ">20<") && findtext(range_tile.maptext, ">6.7<") && findtext(notes.maptext, "6 W  3 S"), "a third of a tank, 6.7 m to the nearest site ([gauge.shown_overlays])")
	naval_check(lamp.shown_overlays == "dock_1" && findtext(notes.maptext, "NOT LINED UP"), "at rest and square but not lined up: amber")
	naval_check(isnull(probe_press(ann, /obj/screen/orbit_panel/control/ahead)) && P.orbit_body_drift.vel_y == 8, "push ahead is one key press of thrust")
	ann.hud_used.refresh_orbit_panel()
	naval_check(compass.shown_overlays == "drift_0 head_0" && findtext(notes.maptext, "DRIFT 0.25 M/S") && findtext(notes.maptext, "NOT REST"), "the compass shows the drift and the notes its speed ([compass.shown_overlays])")
	P.orbit_body_drift.push(8, 270)
	ann.hud_used.refresh_orbit_panel()
	naval_check(compass.shown_overlays == "drift_14 head_0", "drifting north-west, the amber mark is north-west ([compass.shown_overlays])")
	naval_check(isnull(probe_press(ann, /obj/screen/orbit_panel/control/brake)) && !P.under_way(), "the brake stops it")
	var/before = P.propellant
	naval_check(isnull(probe_press(ann, /obj/screen/orbit_panel/control/turn_right)) && abs(before - P.propellant - 15 / 45) < 0.001, "a turn button is one key press of turn")
	P.orbit_body_drift.drift_step(5)
	P.set_orbit_heading(90)
	ann.hud_used.refresh_orbit_panel()
	naval_check(compass.shown_overlays == "head_4", "turned east, her nose points east ([compass.shown_overlays])")
	P.orbit_body_drift.stop_dead()
	P.loc = orbit_lot_turf(alpha, 24, 20)
	ann.forceMove(get_turf(P))
	P.buckled_mob = null
	ann.buckled = null
	ann.forceMove(orbit_lot_turf(alpha, 30, 30))
	var/list/R = orbit_panel_reading("pod", P, ann)
	naval_check(R["dock"] == 2 && !length(R["fault"]), "on its site with nobody clamped on, the reading is ready to dock")
	P.propellant = 0
	R = orbit_panel_reading("pod", P, ann)
	naval_check(R["propellant"] == 0, "an empty tank reads empty")
	ann.hud_used.watch_orbit_station(ann)
	naval_check(!ann.hud_used.orbit_panel.len, "letting go takes the panel down")
	naval_check(length(orbit_panel_layout("helm")) == 10 && length(orbit_panel_layout("pod")) == 10 && !length(orbit_panel_layout("deck chair")), "only the helm and the pod have a panel")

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
