// The helm displays of a player-built hull (code/modules/naval/hull_mfd.dm,
// docs/vehicle-mfd.md): the pages a commissioned tiller offers, who may
// watch them, what HELM, HULL, WATCH and CHART read, and that the HELM keys
// order through the tiller menu's own words and refusals.
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 60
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

// Rock under everything, sand ashore (x 1-20) and deep sea beyond, sky above.
/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/R = locate(x, y, 1)
			R.ChangeTurf(/turf/wall/rockwall)
			var/turf/W = locate(x, y, 2)
			W.ChangeTurf(x <= 20 ? /turf/floor/beach/sand : /turf/floor/beach/water/deep/saltwater)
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

/proc/hull_planks(turf/T)
	. = 0
	for (var/obj/covers/C in T)
		.++

// The steps a half minute covers at her speed: a gliding hull makes one tile
// a step. TRUE when every step moved her.
/proc/hull_leg(datum/craft/C)
	var/steps = 0
	while (steps < C.speed * VESSEL_TILES_PER_STEP)
		if (!C.sail_tick())
			return FALSE
		steps++
	return steps > 0


/proc/naval_checks()
	naval_fixture()
	var/obj/structure/berth/quay/post = new(locate(20, 20, 2))

	// ---- A spare tiller offers nothing ----
	var/obj/structure/hull_tiller/loose = new(locate(60, 40, 2))
	naval_check(isnull(loose.mfd_pages(null)), "an uncommissioned tiller offers no display")
	qdel(loose)

	// ---- Two hulls ----
	for (var/x = 40, x <= 44, x++)
		hull_lay(x, 10)
		hull_lay(x, 11)
	var/obj/structure/hull_tiller/tiller = new(locate(42, 10, 2))
	naval_check(isnull(tiller.commission("Wren", EAST)), "the Wren is commissioned")
	var/datum/craft/C = tiller.craft
	for (var/x = 50, x <= 52, x++)
		hull_lay(x, 12)
	var/obj/structure/hull_tiller/tiller2 = new(locate(51, 12, 2))
	naval_check(isnull(tiller2.commission("Kite", EAST)), "the Kite is commissioned")

	// ---- Pages and who may watch ----
	var/list/pages = tiller.mfd_pages(null)
	naval_check(pages && pages.len == 4 && pages[1] == "HELM" && pages[2] == "HULL" && pages[3] == "WATCH" && pages[4] == "CHART", "the tiller offers HELM, HULL, WATCH and CHART")
	naval_check(tiller.mfd_kind() == "hull" && tiller.mfd_title(null) == "Wren", "her displays are drawn as a hull's and named for her")
	var/mob/living/human/naval_probe/ann = new(locate(43, 10, 2))
	ann.real_name = "Ann"
	ann.name = "Ann"
	var/mob/living/human/naval_probe/bob = new(locate(44, 11, 2))
	bob.real_name = "Bob"
	bob.name = "Bob"
	naval_check(tiller.mfd_usable(ann) && !tiller.mfd_usable(bob), "who stands at the tiller may watch; a hand two tiles off may not")
	naval_check(!tiller.mfd_usable(null) && !tiller2.mfd_usable(ann), "nor anyone at another ship's helm")

	// ---- HELM ----
	var/list/R = tiller.mfd_reading("HELM", ann, null)
	naval_check(R["telegraph"] == VESSEL_SPEED_STOP && R["best"] == VESSEL_SPEED_SLOW && R["heading"] == "east" && R["anchored"] && !R["dark"], "HELM reads all stop, slow ahead at best, bow east, anchor down ([json_encode(R)])")
	var/list/keys = R["controls"]
	naval_check(("Slow ahead" in keys) && ("All stop" in keys) && ("Head north" in keys) && ("Weigh anchor" in keys) && !("Full ahead" in keys) && !("Drop anchor" in keys), "HELM keys are the steps she can make, the headings and the anchor as it stands ([json_encode(keys)])")
	naval_check(istext(R["summary"]) && !findtext(R["summary"], "<"), "HELM carries her drives in plain words ([R["summary"]])")
	var/datum/vehicle_mfd/view = new
	naval_check(tiller.mfd_order("HELM", "control", "Full ahead", ann, view) == "That order is not to hand at the helm." && C.speed == VESSEL_SPEED_STOP, "a step she cannot make is no key")
	naval_check(tiller.mfd_order("HELM", "throttle", "1", ann, view) == "The display makes nothing of that.", "an order the page does not have is refused")
	naval_check(isnull(tiller.mfd_order("HULL", "control", "Slow ahead", ann, view)) && C.speed == VESSEL_SPEED_STOP, "a helm order pressed on the HULL page does nothing")
	naval_check(isnull(tiller.mfd_order("HELM", "control", "Head north", ann, view)) && !C.turning_to && C.body.heading() == EAST, "at anchor the menu's refusal stands: she does not come about")
	C.set_anchor(FALSE)
	naval_check(isnull(tiller.mfd_order("HELM", "control", "Slow ahead", ann, view)) && C.speed == VESSEL_SPEED_SLOW, "Slow ahead rings slow ahead ([C.speed])")
	R = tiller.mfd_reading("HELM", ann, null)
	naval_check(R["telegraph"] == VESSEL_SPEED_SLOW && !R["anchored"] && ("Drop anchor" in R["controls"]), "HELM reads slow ahead with her anchor up")
	naval_check(isnull(tiller.mfd_order("HELM", "control", "All stop", ann, view)) && C.speed == VESSEL_SPEED_STOP, "All stop stops her")
	naval_check(isnull(tiller.mfd_order("HELM", "control", "Drop anchor", ann, view)) && C.anchored, "Drop anchor lets it go")
	naval_check(tiller.mfd_order("HELM", "control", "Strike the hull", ann, view) == "That order is not to hand at the helm." && tiller.craft == C, "the displays never strike her")
	ann.stat = UNCONSCIOUS
	naval_check(tiller.mfd_order("HELM", "control", "Slow ahead", ann, view) == "You cannot work the helm like this." && C.speed == VESSEL_SPEED_STOP, "out cold, nobody works the helm")
	ann.stat = CONSCIOUS

	// ---- HULL ----
	R = tiller.mfd_reading("HULL", ann, null)
	naval_check(R["tiles"] == 10 && istext(R["class"]) && isnum(R["water"]) && isnum(R["capacity"]) && R["holes"] == 0 && islist(R["bays"]) && islist(R["notes"]), "HULL reads ten tiles, her class, bilge and holes ([json_encode(R)])")
	if (C.ledger)
		C.ledger.water = C.ledger.capacity() / 2
		C.ledger.holes = 2
		R = tiller.mfd_reading("HULL", ann, null)
		naval_check(R["holes"] == 2 && R["fill"] == 0.5 && R["depth"] == hull_depth_name(C.ledger.depth()), "HULL reads half full with two holes ([R["fill"]], [R["depth"]])")
		C.ledger.water = 0
		C.ledger.holes = 0

	// ---- WATCH ----
	R = tiller.mfd_reading("WATCH", ann, null)
	var/list/crew = R["crew"]
	var/found = FALSE
	for (var/list/hand in crew)
		if (hand["name"] == "Ann" && hand["station"] == "at the helm")
			found = TRUE
	naval_check(crew.len == 2 && found, "WATCH lists Ann at the helm and Bob aboard ([json_encode(crew)])")

	// ---- CHART ----
	R = tiller.mfd_reading("CHART", ann, null)
	naval_check(R["afloat"] && R["x"] == 42 && R["y"] == 10 && istext(R["square"]), "CHART reads her square and place ([json_encode(R)])")
	var/list/contacts = R["contacts"]
	var/list/kite = null
	for (var/list/M in contacts)
		if (M["dx"] == 9 && M["dy"] == 2)
			kite = M
	naval_check(kite && kite["tiles"] == 9, "the Kite is charted 9 east, 2 north of her ([json_encode(contacts)])")
	var/list/harbours = R["harbours"]
	naval_check(harbours.len == 1 && harbours[1]["dx"] == -22 && harbours[1]["dy"] == 10 && !isnull(harbours[1]["takes"]), "the mooring post is charted with whether it would take her ([json_encode(harbours)])")
	naval_check(R["controls"] && ("Make for a berth" in R["controls"]), "CHART has a key to make for a berth")
	// An aircraft flying over in the sky storey of her own level is charted too.
	var/obj/structure/vehicleparts/axis/aircraft/plane = new(locate(40, 8, tiller.z))
	plane.name = "scout plane"
	plane.flight_state = AIRCRAFT_LOW
	airborne_aircraft |= plane
	var/list/RA = tiller.mfd_reading("CHART", ann, null)
	var/list/flier = null
	for (var/list/M in RA["contacts"])
		if (M["kind"] == "aircraft")
			flier = M
	naval_check(plane.aloft_on_surface() && flier && flier["dx"] == -2 && flier["dy"] == -2 && flier["state"] == "low", "an aircraft flying over on her own level is charted ([json_encode(RA["contacts"])])")
	airborne_aircraft -= plane
	qdel(plane)
	naval_check(tiller.mfd_order("CHART", "control", "Slow ahead", ann, view) == "That order is not to hand at the helm." && C.speed == VESSEL_SPEED_STOP, "CHART keys give no helm orders")
	qdel(view)
	qdel(post)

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
