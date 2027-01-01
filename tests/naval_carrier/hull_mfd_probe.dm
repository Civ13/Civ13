// The helm displays of a player-built hull (code/modules/naval/hull_mfd.dm,
// docs/vehicle-mfd.md): the pages a commissioned tiller offers, who may
// watch them, what HELM, HULL, WATCH and CHART read, that the HELM keys
// order through the tiller menu's own words and refusals, and that a line
// laid on the CHART is drawn, carried on, followed and left.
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


/datum/craft/max_speed()
	return drives.len ? ..() : VESSEL_SPEED_SLOW

// A bench of oars, manned.
/datum/craft_drive/probe_oars
	kind = "oars"
/datum/craft_drive/probe_oars/ready()
	return TRUE
/datum/craft_drive/probe_oars/push()
	return 100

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
	var/datum/mfd/view = new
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
	// ---- A line on the CHART (sea_passage.dm) ----
	R = tiller.mfd_reading("CHART", ann, null)
	naval_check(R["lays"] && isnull(R["line"]) && !("Follow the line" in R["controls"]), "CHART takes a line and shows none yet")
	naval_check(tiller.mfd_order("HELM", "lay", "0,12", ann, view) == "The display makes nothing of that." && tiller.mfd_order("CHART", "lay", "here", ann, view) == "The chart makes nothing of that." && tiller.mfd_order("CHART", "lay", "400,0", ann, view) == "That lies off the chart.", "a line is laid only from the CHART, in tiles, on the plot")
	naval_check(isnull(tiller.mfd_order("CHART", "lay", "0,14", ann, view)) && C.chart_plan && !C.passage && isnull(C.steer_spot), "a press on the chart lays a line she does not follow yet")
	R = tiller.mfd_reading("CHART", ann, null)
	var/list/line = R["line"]
	var/list/legs = line ? line["legs"] : null
	naval_check(length(legs) && line["draft"] && legs[legs.len]["dy"] == 14 && legs[1]["seconds"] > 0 && legs[1]["off"] > 0 && line["by_eye"] && line["doubt"] == 22.5, "the line reads its legs, their time and, steered by eye, how far off it she may be ([json_encode(line)])")
	var/eye_off = length(legs) ? legs[legs.len]["off"] : 0
	var/obj/item/navigation_instrument/gyrocompass/gyro = new(tiller.loc)
	C.precision_at = null
	R = tiller.mfd_reading("CHART", ann, null)
	line = R["line"]
	legs = line ? line["legs"] : null
	naval_check(line && !line["by_eye"] && line["doubt"] == 0.5 && legs[legs.len]["off"] < eye_off / 5, "a gyrocompass aboard narrows it ([legs ? legs[legs.len]["off"] : "-"] of [eye_off])")
	qdel(gyro)
	tiller.chart_laid_at = null
	naval_check(isnull(tiller.mfd_order("CHART", "add", "8,14", ann, view)) && C.chart_plan.goals.len == 2, "another place carries the line on")
	naval_check(tiller.mfd_order("CHART", "control", "Follow the line", ann, view) == "Weigh anchor before steering for a spot." && C.chart_plan, "at anchor the helm's refusal stands")
	C.set_anchor(FALSE)
	naval_check(isnull(tiller.mfd_order("CHART", "control", "Anchor at the end", ann, view)) && C.chart_plan.anchor_at_end, "she can be told to anchor at the end")
	naval_check(isnull(tiller.mfd_order("CHART", "control", "Follow the line", ann, view)) && C.passage && !C.chart_plan && C.passage.goals.len == 2 && C.passage.anchor_at_end && C.steer_spot, "Follow the line gives it to the helm")
	R = tiller.mfd_reading("HELM", ann, null)
	naval_check(R["line"] && R["line"]["off"] == 0 && R["line"]["legs"] == C.passage.points.len && isnum(R["pace_best"]) && R["pace"] == 0, "HELM reads her place on the line ([json_encode(R["line"])])")
	R = tiller.mfd_reading("CHART", ann, null)
	naval_check(R["line"] && !R["line"]["draft"] && ("Leave the line" in R["controls"]), "CHART shows the line she follows")
	// A place added while she follows it lays a new line; she keeps to the old one until told otherwise.
	var/datum/sea_passage/old = C.passage
	tiller.chart_laid_at = null
	naval_check(isnull(tiller.mfd_order("CHART", "add", "2,20", ann, view)) && C.passage == old && C.chart_plan && C.chart_plan.goals.len == 3 && C.chart_plan.anchor_at_end, "a place added to the line she follows is laid beside it, to end at anchor as it did ([C.chart_plan ? C.chart_plan.goals.len : "none"])")
	R = tiller.mfd_reading("CHART", ann, null)
	naval_check(R["line"]["draft"] && length(R["followed"]) == old.points.len + 1 && ("Follow the line" in R["controls"]) && ("Clear the line" in R["controls"]) && ("Leave the line" in R["controls"]), "CHART shows both lines and has the keys for both ([json_encode(R["followed"])], [json_encode(R["controls"])])")
	naval_check(isnull(tiller.mfd_order("CHART", "control", "Clear the line", ann, view)) && !C.chart_plan && C.passage == old && isnull(tiller.mfd_reading("CHART", ann, null)["followed"]), "cleared, the new line is gone and she follows the old one still")
	old.channel = "Sable Sound"
	tiller.chart_laid_at = null
	naval_check(isnull(tiller.mfd_order("CHART", "add", "0,14", ann, view)) && C.chart_plan && C.chart_plan.goals.len == 1 && !C.chart_plan.anchor_at_end, "a run in by a channel is not added to: the place starts a new line")
	old.channel = null
	C.chart_clear()
	naval_check(isnull(tiller.mfd_order("CHART", "control", "Leave the line", ann, view)) && !C.passage && isnull(C.steer_spot), "Leave the line takes the helm back")
	tiller.chart_laid_at = null
	naval_check(tiller.mfd_order("CHART", "lay", "-34,0", ann, view) == "No clear way there for a hull her size." && !C.chart_plan, "no line is laid to a place ashore")
	// ---- Under sail: the wind on HELM (course_reckoning.dm) ----
	var/obj/structure/vehicleparts/movement/sail/mast = new(tiller.loc)
	mast.sails = TRUE
	map.winddirection = "West"
	C.fit_drives()
	var/wind_from = dir2angle(weather_wind_dir_at(tiller.loc))
	R = tiller.mfd_reading("HELM", ann, null)
	var/list/ring = R["ring"]
	naval_check(length(ring) == 36 && ring[wind_from / 10 + 1] < 0.15 && ring[((wind_from + 90) % 360) / 10 + 1] == 1, "HELM reads the wind drives her best across it and not at all into it (from [wind_from], [json_encode(ring)])")
	naval_check(R["wind_off"] == orbit_heading_delta(C.course_angle(), wind_from) && ("Tack" in R["controls"]) == !!isnum(C.tack_course()) && !("Slow astern" in R["controls"]), "HELM reads the wind off her bow, with a key to tack and none to back her ([R["wind_off"]])")
	var/datum/craft_drive/probe_oars/oars = new
	C.add_drive(oars)
	C.course = orbit_heading_normal(wind_from + 60)
	C.course_float = C.course
	naval_check(!C.sails_only() && ("Tack" in tiller.mfd_reading("HELM", ann, null)["controls"]) && isnull(tiller.mfd_order("HELM", "control", "Tack", ann, view)) && C.steer_to == C.tack_course(), "with her oars manned as well she can still go about from the display, as from the menu ([C.steer_to])")
	C.steer_to = null
	C.remove_drive(oars)
	qdel(oars)
	C.set_speed(VESSEL_SPEED_SLOW)
	C.course = wind_from
	C.course_float = wind_from
	C.luff_cue()
	R = tiller.mfd_reading("HELM", ann, null)
	var/luff_pace = R["pace"]
	naval_check(C.luffing && isnum(C.luff_told) && R["luffing"] && luff_pace < 20, "pointed into the wind her sails luff and her crew are told ([luff_pace])")
	C.course = orbit_heading_normal(wind_from + 90)
	C.course_float = C.course
	C.luff_cue()
	var/beam_pace = tiller.mfd_reading("HELM", ann, null)["pace"]
	naval_check(!C.luffing && luff_pace < beam_pace / 4, "off the wind they draw again ([luff_pace] vs [beam_pace])")
	C.course_square()
	C.set_speed(VESSEL_SPEED_STOP)
	mast.sails = FALSE
	qdel(mast)
	C.fit_drives()
	C.set_anchor(TRUE)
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
