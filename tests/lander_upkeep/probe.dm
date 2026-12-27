// Lander and rocket upkeep (docs/vehicle-maintenance.md part 8b,
// space/lander_upkeep.dm): landing wear, lift-off refusal, mends and the windows.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/body_failures = 0
var/body_runtime_error = FALSE

/world/Error(exception/e)
	body_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/obj/map_metadata/lander_upkeep_probe/New()
	return
/mob/living/human/upkeep_probe/New()
	return

/proc/body_check(condition, label)
	if (!condition)
		body_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/body_row_values(list/rows)
	. = list()
	for (var/list/R in rows)
		.[R["label"]] = R["value"]

/proc/body_checks()
	for (var/x = 1 to world.maxx)
		for (var/y = 1 to world.maxy)
			new /turf/floor/plating(locate(x, y, 1))
	// A landed lander.
	var/obj/structure/landed_lander/L = new(locate(10, 10, 1))
	L.ascent_ready = 1
	body_check(!L.upkeep_lift_refusal(), "a new lander may lift off")
	L.landing_wear(FALSE)
	body_check(L.leg_condition == 90 && L.bell_condition == 85 && !L.upkeep_lift_refusal(), "a smooth landing wears legs and bell a little")
	L.landing_wear(TRUE)
	body_check(L.leg_condition == 10 && L.bell_condition == 25, "a rough landing buckles the legs and cracks the bell ([L.leg_condition], [L.bell_condition])")
	body_check(findtext(L.upkeep_lift_refusal(), "buckled") && findtext(L.deorbit_refusal(null), "buckled"), "buckled legs keep it down")
	var/list/rows = L.lander_rows()
	body_check(rows.len == 5 && rows[1][3] == "bad" && rows[1][4] == "legs" && rows[2][4] == "bell", "the window shows legs and bell with mend buttons")
	var/list/sec = L.lander_sections(null)
	body_check(sec.len == 2, "the lander window has Condition and Parts")
	body_check(site_inspect_topic_state() == site_inspect_topic_state(), "site_inspect_topic_state reuses a single shared datum")
	var/mob/living/human/upkeep_probe/H = new(locate(10, 11, 1))
	var/datum/vehicle_jobs/lander/Q = new(H, null, L)
	body_check(Q.missing(list("legs", L, null)) == "2 steel sheets", "bracing wants steel ([Q.missing(list("legs", L, null))])")
	var/obj/item/stack/material/steel/S = new(locate(10, 11, 1))
	S.amount = 10
	body_check(Q.missing(list("legs", L, null)) == "a wrench", "and a wrench")
	body_check(Q.missing(list("bell", L, null)) == "a welder", "relining wants a welder")
	new /obj/item/engine_overhaul_kit(locate(10, 11, 1))
	body_check(!Q.missing(list("bell", L, null)), "or an overhaul kit")
	L.leg_condition = 30
	L.bell_condition = 30
	body_check(!L.upkeep_lift_refusal(), "mended past a quarter it may lift off again")
	qdel(Q)

	// Rocket sections by a launch stand.
	var/obj/structure/rocket_stand/stand = new(locate(5, 5, 1))
	var/obj/structure/rocket_section/T = new(locate(6, 5, 1), "T", "s")
	var/obj/structure/rocket_section/E = new(locate(5, 6, 1), "E", null)
	new /obj/structure/rocket_section(locate(15, 15, 1), "T", "s")
	body_check(stand.stand_sections().len == 2, "the stand lists the two sections beside it")
	body_check(!length(rocket_section_needs(T)), "a fresh section wants nothing")
	T.condition = 50
	T.inspected = FALSE
	E.condition = 20
	E.inspected = FALSE
	body_check(("repair" in rocket_section_needs(T)) && ("inspect" in rocket_section_needs(T)), "a flown section wants repair and inspection")
	var/list/job = stand.parse_stand_job("repair:6:5")
	body_check(job && job[2] == T, "the window's repair button names the section")
	body_check(!stand.parse_stand_job("repair:15:15") && !stand.parse_stand_job("launch:6:5"), "bad job ids are refused")
	var/datum/vehicle_jobs/rocket/R = new(H, null, stand)
	body_check(R.missing(list("repair", E, null)) == "an engine overhaul kit", "an engine wants an overhaul kit")
	body_check(R.missing(list("inspect", T, null)) == "a wrench", "inspection wants a wrench")
	var/obj/item/stack/material/steel/S2 = new(locate(5, 4, 1))
	S2.amount = 20
	H.loc = locate(6, 4, 1)
	body_check(!R.missing(list("repair", T, null)), "steel by the stand repairs a frame section")
	body_check(R.do_job(list("repair", T, null)) && T.condition == 100 && !T.inspected, "the repair job mends it and wants a fresh inspection")
	sec = stand.stand_sections_panel(H)
	body_check(sec.len == 2, "the stand window draws")
	qdel(R)

/proc/body_run()
	try
		body_checks()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = body_failures, "runtime_error" = body_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/lander_upkeep_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
