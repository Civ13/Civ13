// Balance checks (code/modules/craft/design_balance.dm, docs/design-checks.md):
// the centre of mass of a vehicle sheet, a ship's draught, a submarine sheet
// and an airship sheet is noted on its tile, and weight far off the middle
// is warned of. The ready-made designs stay free of balance warnings.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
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

/proc/naval_fixture()
	for (var/x = 1, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			var/turf/T = locate(x, y, 1)
			T.ChangeTurf(/turf/floor/beach/sand)


/proc/balance_texts(datum/D, level)
	var/datum/design_report/R
	if (istype(D, /datum/vehicle_draught))
		var/datum/vehicle_draught/V = D
		R = V.check_design()
	else if (istype(D, /datum/ship_draught))
		var/datum/ship_draught/S = D
		R = S.check_design()
	else if (istype(D, /datum/sub_draught))
		var/datum/sub_draught/U = D
		R = U.check_design()
	else if (istype(D, /datum/air_draught))
		var/datum/air_draught/A = D
		R = A.check_design()
	. = jointext(R.texts(level), " | ")
	qdel(R)

/proc/balance_note_cell(datum/D)
	var/datum/design_report/R
	if (istype(D, /datum/vehicle_draught))
		var/datum/vehicle_draught/V = D
		R = V.check_design()
	else if (istype(D, /datum/ship_draught))
		var/datum/ship_draught/S = D
		R = S.check_design()
	. = null
	for (var/datum/design_finding/F in R.findings)
		if (F.level == DESIGN_NOTE && findtext(F.text, "centre of mass") && F.cells && F.cells.len == 1)
			. = F.cells[1]
	qdel(R)

/proc/naval_checks()
	naval_fixture()

	// ---- Vehicle sheets ----
	var/datum/vehicle_draught/car = new("car", 2, 3)
	for (var/row = 1, row <= 3, row++)
		for (var/col = 1, col <= 2, col++)
			car.set_frame(col, row, "s")
	var/datum/design_balance/even = car.balance()
	naval_check(abs(even.cx() - 1.5) < 0.001 && abs(even.cy() - 2) < 0.001, "bare frames balance in the middle ([even.cx()], [even.cy()])")
	naval_check(!findtext(balance_texts(car, DESIGN_WARNING), "side"), "bare frames draw no side warning")
	naval_check(balance_note_cell(car) == "2,2", "the note marks the centre tile ([balance_note_cell(car)])")
	car.set_part(1, 1, "E")
	car.set_part(1, 2, "X")
	car.set_part(1, 3, "D")
	var/datum/design_balance/left = car.balance()
	naval_check(left.cx() < 1.5, "engine, tank and seat down the left pull the centre left ([left.cx()])")
	naval_check(findtext(balance_texts(car, DESIGN_WARNING), "heavy on its left side"), "a car loaded down one side is warned it can tip ([balance_texts(car, DESIGN_WARNING)])")
	naval_check(balance_note_cell(car) == "1,2", "the marker moves to the heavy side ([balance_note_cell(car)])")

	for (var/datum/vehicle_draught/E in vehicle_draught_examples())
		naval_check(!findtext(balance_texts(E, DESIGN_WARNING), "tip over") && !findtext(balance_texts(E, DESIGN_WARNING), "take-off roll") && !findtext(balance_texts(E, DESIGN_WARNING), "pitch over") && !findtext(balance_texts(E, DESIGN_WARNING), "wing ("), "the ready-made [E.name] draws no balance warning ([balance_texts(E, DESIGN_WARNING)])")

	// ---- Ships ----
	var/datum/ship_draught/boat = new
	for (var/x = 0, x <= 1, x++)
		for (var/y = 0, y <= 1, y++)
			boat.set_floor(x, y, "w")
	naval_check(!findtext(balance_texts(boat, DESIGN_WARNING), "lists to"), "an empty hull does not list")
	boat.set_piece(0, 0, "H")
	boat.set_piece(0, 1, "H")
	naval_check(findtext(balance_texts(boat, DESIGN_WARNING), "lists to port"), "cannon down her port side list her to port ([balance_texts(boat, DESIGN_WARNING)])")
	for (var/datum/ship_draught/S in ship_draught_examples())
		naval_check(!findtext(balance_texts(S, DESIGN_WARNING), "lists to") && !findtext(balance_texts(S, DESIGN_WARNING), "sits down by"), "the ready-made [S.name] neither lists nor trims ([balance_texts(S, DESIGN_WARNING)])")

	// ---- Submarines ----
	var/datum/sub_draught/sub = new(5)
	naval_check(!findtext(balance_texts(sub, DESIGN_WARNING), "lists to"), "a bare submarine does not list")
	sub.set_fitting(1, 2, "T")
	sub.set_fitting(1, 3, "T")
	sub.set_fitting(1, 4, "T")
	naval_check(findtext(balance_texts(sub, DESIGN_WARNING), "lists to starboard"), "torpedo tubes down column 1 list her to starboard ([balance_texts(sub, DESIGN_WARNING)])")
	for (var/datum/sub_draught/U in sub_draught_examples())
		naval_check(!findtext(balance_texts(U, DESIGN_WARNING), "lists to") && !findtext(balance_texts(U, DESIGN_WARNING), "is heavy at"), "the ready-made [U.name] neither lists nor trims ([balance_texts(U, DESIGN_WARNING)])")

	// ---- Airships ----
	var/datum/air_draught/air = new(3, 5)
	for (var/row = 1, row <= 5, row++)
		for (var/col = 1, col <= 3, col++)
			air.set_deck(col, row, "p")
			air.set_gas_cell(col, row, "c")
	naval_check(!findtext(balance_texts(air, DESIGN_WARNING), "hangs"), "an even deck under even cells hangs level")
	for (var/row = 1, row <= 2, row++)
		for (var/col = 1, col <= 3, col++)
			air.set_gas_cell(col, row, null)
	air.set_part(2, 1, "E")
	air.set_part(1, 1, "X")
	air.set_part(3, 1, "X")
	naval_check(findtext(balance_texts(air, DESIGN_WARNING), "bow-down"), "engine and tanks at the bow with her gas cells aft hang her bow-down ([balance_texts(air, DESIGN_WARNING)])")
	for (var/datum/air_draught/A in air_draught_examples())
		naval_check(!findtext(balance_texts(A, DESIGN_WARNING), "hangs"), "the ready-made [A.name] hangs level ([balance_texts(A, DESIGN_WARNING)])")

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
