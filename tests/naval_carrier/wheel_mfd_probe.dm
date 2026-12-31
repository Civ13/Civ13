// The HELM and CHART displays of a frame ship's wheel
// (code/modules/naval/wheel_mfd.dm): what they read under sail and under
// power, that every key gives the wheel's own orders with its refusals, and
// that a line laid on the chart is followed.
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
// Nobody has a client here: the probe's sailor walks as their own player.
/mob/living/human/naval_probe/human_subtile_authority(client/owner)
	return TRUE
var/naval_sailing = FALSE
// Nobody has a client here: a player is always near.
var/naval_unwatched = FALSE
/datum/vehicle_offset/axis/watched()
	return !naval_unwatched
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

/obj/structure/vehicleparts/axis/ship/probe
/datum/transfer_bridge/probe/New()
	return
/datum/transfer_bridge/probe/ready()
	return TRUE
/mob/living/human/naval_probe/agent

// A 2 by 3 ship of frames facing north with a wheel and one rigged mast, her south-west corner at x,y on the sea.
/proc/steer_ship(x, y)
	for (var/dx = 0, dx < 2, dx++)
		for (var/dy = 0, dy < 3, dy++)
			new /obj/structure/vehicleparts/frame/ship(locate(x + dx, y + dy, 2))
	var/obj/structure/vehicleparts/shipwheel/W = new(locate(x + 1, y, 2))
	W.anchored = TRUE
	new /obj/structure/vehicleparts/movement/sail/premade(locate(x, y + 1, 2))
	var/obj/structure/vehicleparts/axis/ship/A = new(locate(x, y, 2))
	var/why = A.assemble(NORTH)
	naval_check(isnull(why), "ship assembled ([why])")
	return A

/proc/steer_sail(obj/structure/vehicleparts/axis/ship/S, ticks)
	for (var/i = 1 to ticks)
		S.movement_processes = 0
		S.steer_last = world.time - world.tick_lag
		S.movementloop()

/proc/wheel_checks()
	naval_fixture()
	map.winddirection = "East"
	map.windspeedvar = 3
	var/obj/structure/vehicleparts/axis/ship/S = steer_ship(40, 10)
	var/obj/structure/vehicleparts/shipwheel/W = locate(/obj/structure/vehicleparts/shipwheel) in locate(41, 10, 2)
	var/mob/living/human/naval_probe/ann = new(get_turf(W))
	S.anchor = TRUE
	S.moving = FALSE
	S.currentspeed = 0
	naval_check(W.mfd_kind() == "hull" && json_encode(W.mfd_pages(ann)) == json_encode(list("HELM", "CHART")) && W.mfd_usable(ann), "her wheel offers a HELM and a CHART page to whoever stands at it")
	var/mob/living/human/naval_probe/far = new(locate(5, 5, 2))
	naval_check(!W.mfd_usable(far), "and to nobody further off")

	// ---- HELM under sail ----
	var/list/R = W.mfd_reading("HELM", ann, null)
	naval_check(isnull(R["telegraph"]) && R["best"] == 0 && R["anchored"] && R["heading"] == "north" && R["pace"] == 0, "at anchor under sail she has no telegraph, no way on and her sails drive nothing yet ([json_encode(R["best"])])")
	naval_check(R["drives"].len == 1 && R["drives"][1]["kind"] == "sail" && !R["drives"][1]["ready"], "her sail is listed, not ready while it is furled")
	naval_check(("Hoist the sails" in R["controls"]) && ("Weigh anchor" in R["controls"]) && ("Hard to port" in R["controls"]) && !("Slow ahead" in R["controls"]) && !("Go astern" in R["controls"]), "the keys are those a ship under sail has ([json_encode(R["controls"])])")
	naval_check(W.mfd_order("HELM", "control", "Slow ahead", ann, null) == "That order is not to hand at the wheel.", "a telegraph step is no key without an engine")
	naval_check(isnull(W.mfd_order("HELM", "control", "Hoist the sails", ann, null)) && W.sails_on, "Hoist the sails hoists them")
	naval_check(W.mfd_order("HELM", "control", "Lower the sails", ann, null) == "Wait a moment before adjusting the sails." && W.sails_on, "the wheel's own wait between them stands")
	naval_check(isnull(W.mfd_order("HELM", "control", "Hard to port", ann, null)) && S.rudder == -2, "a rudder key sets the rudder")
	naval_check(isnull(W.mfd_order("HELM", "control", "Weigh anchor", ann, null)) && !S.anchor && S.moving, "Weigh anchor gets her under way")
	S.currentspeed = 1
	S.check_sails()
	R = W.mfd_reading("HELM", ann, null)
	naval_check(R["best"] == 1 && R["pace"] > 0 && R["pace"] <= R["pace_best"] + 0.2 && R["swing"] < 0 && R["rudder_at"] == -2, "under way it reads her pace, her best and her bow swinging to port ([R["pace"]] of [R["pace_best"]], [R["swing"]])")
	naval_check(abs(orbit_heading_delta(0, R["course"])) <= 3 && length(R["ring"]) == 36 && abs(R["wind_off"] - 90) <= 3 && !R["luffing"] && R["wind_from"] == "east", "the rose has her course, the wind on her beam and what it gives on each heading ([R["wind_off"]], [length(R["ring"])])")
	var/list/ring = R["ring"]
	naval_check(ring[10] < 0.5 && max(ring) == 1, "she is slowest with her bow into the wind ([ring[10]])")
	S.set_rudder(0)

	// ---- CHART: a line laid, carried on and followed ----
	R = W.mfd_reading("CHART", ann, null)
	naval_check(R["afloat"] && R["lays"] && !R["line"] && isnum(R["sees"]) && R["sees"] > 0, "the chart shows her afloat, with no line on it")
	var/datum/craft/papers = craft_of_axis(S)
	naval_check(papers.centre() == S.ship_middle() && papers.centre() != papers.body.origin(), "her lookout sees from her middle, not from a corner of her deck")
	var/sees_deck = R["sees"]
	var/obj/structure/vehicleparts/movement/sail/own_mast = S.masts[1]
	var/mob/living/human/naval_probe/topman = new(get_turf(own_mast))
	topman.go_aloft(own_mast)
	var/sees_aloft = S.ship_lookout()
	own_mast.crows_nest = TRUE
	naval_check(own_mast.mast_aloft() == topman && sees_aloft == sees_deck + 4 && S.ship_lookout() == sees_deck + 8, "someone up her mast sees farther, and farther still from a crow's nest ([sees_deck], [sees_aloft], [S.ship_lookout()])")
	own_mast.crows_nest = FALSE
	topman.climb_down_tree()
	naval_check(S.ship_lookout() == sees_deck, "and no farther once down again")
	qdel(topman)
	var/obj/structure/vehicleparts/axis/ship/other = steer_ship(50, 30)
	R = W.mfd_reading("CHART", ann, null)
	naval_check(length(R["contacts"]) == 1 && R["contacts"][1]["kind"] == "boat" && R["contacts"][1]["dx"] > 5, "another boat in sight is on it, and she herself is not ([json_encode(R["contacts"])])")
	naval_check(W.mfd_order("HELM", "lay", "0,12", ann, null) == "The display makes nothing of that." && W.mfd_order("CHART", "lay", "here", ann, null) == "The chart makes nothing of that." && W.mfd_order("CHART", "lay", "400,0", ann, null) == "That lies off the chart.", "a line is laid only from the CHART, in tiles, on the plot")
	naval_check(isnull(W.mfd_order("CHART", "lay", "0,14", ann, null)) && S.chart_plan && !S.passage && !S.steer_goal, "a press lays a line she does not follow yet")
	W.chart_laid_at = null
	naval_check(isnull(W.mfd_order("CHART", "add", "-8,20", ann, null)) && S.chart_plan.goals.len == 2, "another press carries it on")
	R = W.mfd_reading("CHART", ann, null)
	var/list/line = R["line"]
	naval_check(line && line["draft"] && length(line["legs"]) == 2 && line["seconds"] > 0 && line["anchor"] && line["length"] == 3 && line["beam"] == 2, "the line shows its legs, her time over it and that she anchors at its end ([json_encode(line)])")
	naval_check(!("Anchor at the end" in R["controls"]) && !("Only stop at the end" in R["controls"]), "under sail there is no choice about that")
	S.anchor = TRUE
	naval_check(W.mfd_order("CHART", "control", "Follow the line", ann, null) == "Weigh anchor before following the line." && S.chart_plan, "at anchor she does not follow it")
	S.anchor = FALSE
	S.moving = TRUE
	naval_check(isnull(W.mfd_order("CHART", "control", "Follow the line", ann, null)) && S.passage && !S.chart_plan && S.steer_goal && S.passage.goals.len == 2, "Follow the line has the helm take it")
	R = W.mfd_reading("HELM", ann, null)
	naval_check(R["line"] && R["line"]["legs"] == 2 && R["line"]["left"] > 5, "the HELM page reads her place on it")
	R = W.mfd_reading("CHART", ann, null)
	naval_check(("Leave the line" in R["controls"]) && !R["line"]["draft"] && R["line"]["seconds"] > 0, "the CHART page shows it followed")
	var/datum/sea_passage/old = S.passage
	W.chart_laid_at = null
	naval_check(isnull(W.mfd_order("CHART", "add", "-4,22", ann, null)) && S.passage == old && S.chart_plan && S.chart_plan.goals.len == 3, "a place added to it is laid beside it")
	R = W.mfd_reading("CHART", ann, null)
	naval_check(R["line"]["draft"] && length(R["followed"]) == old.points.len + 1 && ("Follow the line" in R["controls"]) && ("Leave the line" in R["controls"]), "the CHART page shows both lines, with the keys for both ([json_encode(R["controls"])])")
	S.chart_clear()
	naval_check(isnull(W.mfd_order("CHART", "control", "Leave the line", ann, null)) && !S.passage && !S.steer_goal, "Leave the line gives the helm back")
	S.chart_lay(list(locate(40, 30, 2)))
	naval_check(S.chart_plan && isnull(W.mfd_order("CHART", "control", "Clear the line", ann, null)) && !S.chart_plan, "Clear the line takes it off the chart")
	var/obj/structure/leading_mark/front = new(locate(18, 30, 2))
	var/obj/structure/leading_mark/rear = new(locate(10, 30, 2))
	front.lead_name("Sable Sound")
	rear.lead_name("Sable Sound")
	S.channels_known = null
	R = W.mfd_reading("CHART", ann, null)
	naval_check(length(R["channels"]) == 1 && ("Come in by Sable Sound" in R["controls"]), "a channel is drawn, with a key for it")
	naval_check(isnull(W.mfd_order("CHART", "control", "Come in by Sable Sound", ann, null)) && S.passage && S.passage.channel == "Sable Sound", "the key takes her in by it")
	S.passage.finish(null)
	qdel(front)
	qdel(rear)

	// ---- Under power ----
	S.stopmovementloop()
	S.moving = FALSE
	S.currentspeed = 0
	S.engine = new /obj/structure/engine/internal/diesel(locate(41, 11, 2))
	S.engine.anchored = TRUE
	var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/wheel_tank = new(locate(41, 11, 2))
	wheel_tank.anchored = TRUE
	wheel_tank.reagents.add_reagent("diesel", 100, safety = TRUE)
	S.engine.fueltank = wheel_tank
	S.engine.on = TRUE
	S.speeds = 3
	S.speedlist = list(12, 8, 6)
	R = W.mfd_reading("HELM", ann, null)
	naval_check(R["telegraph"] == 0 && R["best"] == 3 && ("Full ahead" in R["controls"]) && ("Stop the engine" in R["controls"]) && ("Go astern" in R["controls"]) && !R["ring"], "with an engine running she has a telegraph")
	naval_check(isnull(W.mfd_order("HELM", "control", "Half ahead", ann, null)) && S.currentspeed == 2 && S.moving && S.vehicle_m_delay == 8, "Half ahead takes two pulls of the lever ([S.currentspeed], [S.vehicle_m_delay])")
	R = W.mfd_reading("HELM", ann, null)
	naval_check(R["telegraph"] == 2 && R["pace"] > 0 && R["pace_best"] > R["pace"], "and reads half ahead, short of her best ([R["pace"]] of [R["pace_best"]])")
	naval_check(isnull(W.mfd_order("HELM", "control", "All stop", ann, null)) && !S.currentspeed && !S.moving && S.engine.on, "All stop stops her with the engine idling")
	naval_check(isnull(W.mfd_order("HELM", "control", "Drop anchor", ann, null)) && S.anchor && W.mfd_order("HELM", "control", "Slow ahead", ann, null) == "Weigh anchor first." && !S.currentspeed, "at anchor the telegraph is refused")
	naval_check(isnull(W.mfd_order("HELM", "control", "Go astern", ann, null)) && S.reverse && W.reversed, "Go astern backs her")
	S.chart_lay(list(locate(30, 30, 2)))
	S.engine.on = FALSE
	naval_check(!("Anchor at the end" in W.mfd_chart_controls()) && S.chart_plan.anchors_at_end(), "with the engine off her sails drive her, and she anchors at the end")
	S.engine.on = TRUE
	naval_check(isnull(W.mfd_order("CHART", "control", "Anchor at the end", ann, null)) && S.chart_plan.anchor_at_end, "with an engine she may only stop at the end, or anchor")
	S.anchor = FALSE
	naval_check(isnull(W.mfd_order("CHART", "control", "Follow the line", ann, null)) && S.passage && S.passage.anchor_at_end && !S.reverse && !W.reversed, "following it she goes ahead again")
	S.passage.finish(null)
	S.stopmovementloop()
	S.moving = FALSE
	S.anchor = TRUE
	S.chart_lay(list(locate(30, 30, 2)))
	ann.stat = UNCONSCIOUS
	naval_check(W.mfd_order("HELM", "control", "Weigh anchor", ann, null) == "You cannot work the wheel like this." && S.anchor, "out cold, nobody works the wheel")
	var/datum/sea_passage/plan = S.chart_plan
	qdel(other)
	qdel(S)
	naval_check(QDELETED(plan), "the line goes with her")

/proc/naval_run()
	try
		wheel_checks()
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = naval_failures, "runtime_error" = naval_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		initialize_chemical_reagents()
		map = new /obj/map_metadata/naval_probe
		naval_check(!world.port, "fixture has no listening port")
	catch(var/exception/e)
		naval_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		naval_run()
