// Inspect train (docs/vehicle-maintenance.md part 7b, 1713/train_inspection.dm):
// the window's cars, rows and jobs over the existing train servicing.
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

/obj/map_metadata/train_inspection_probe/New()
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
	var/obj/structure/trains/locomotive/coal/L = new(locate(5, 10, 1))
	L.dir = NORTH
	var/obj/structure/trains/storage/S = new(locate(5, 9, 1))
	S.dir = NORTH
	L.connected = S
	var/list/cars = S.inspect_cars()
	body_check(cars.len == 2 && cars[1] == L && cars[2] == S, "the window lists the engine and its car, front first ([cars.len])")
	body_check(!length(L.service_needs()) && !length(S.service_needs()), "a fresh train needs nothing")
	var/list/sec = S.train_sections(null)
	body_check(sec.len == 3, "the window has Condition and a section per car ([sec.len])")

	S.axle_oil = 50
	S.brake_shoes = 10
	body_check(("oil" in S.service_needs()) && ("shoes" in S.service_needs()), "dry axles and thin shoes are asked for")
	var/list/rows = S.service_rows()
	body_check(rows.len == 2 && rows[1][1] == "Axles" && rows[1][3] == "warn" && rows[1][4] == "oil", "the axle row says running dry and offers oil")
	body_check(rows[2][4] == "shoes", "the shoe row offers new shoes")
	S.axle_seized = TRUE
	body_check(("bearing" in S.service_needs()) && !("oil" in S.service_needs()), "a seized axle asks for a bearing, not oil")
	body_check(S.service_rows()[1][3] == "bad", "a seized axle shows red")

	L.mileage = 4000
	L.clinker = 30
	L.scale = 30
	var/list/ln = L.service_needs()
	body_check(("overhaul" in ln) && ("fire" in ln) && ("washout" in ln), "the engine asks for an overhaul, a clean fire and a washout")
	body_check(L.service_rows().len == 5, "the engine shows axles, shoes, engine, fire and boiler")
	body_check(L.overhaul_refusal() == "the engine in the bay of a rail warehouse", "an overhaul wants a shed: [L.overhaul_refusal()]")
	body_check(L.fire_job_refusal() == "the engine stood over an ash pit", "cleaning the fire wants an ash pit")
	new /obj/structure/rail_ash_pit(locate(5, 10, 1))
	body_check(!L.fire_job_refusal(), "over an ash pit the fire can be cleaned")
	body_check(L.firebox_tile() == locate(5, 10, 1), "an engine worked from one place has its firebox on its own tile")

	body_check(S.parse_train_job("oil:2")[2] == S && S.parse_train_job("fire:1")[2] == L, "window job ids name the right car")
	body_check(!S.parse_train_job("oil:3") && !S.parse_train_job("explode:1") && !S.parse_train_job("oil"), "bad job ids are refused")

	var/datum/vehicle_jobs/train/Q = new(null, null, S)
	S.axle_seized = FALSE
	body_check(Q.missing(list("oil", S, null)) == "an open vessel of oil or lard", "oiling names what it needs")
	body_check(Q.missing(list("shoes", S, null)) == "a set of brake shoes", "shoes name what they need")
	S.handbrake = TRUE
	body_check(Q.missing(list("shoes", S, null)) == "the handbrake off", "shoes want the handbrake off")
	body_check(Q.missing(list("fire", L, null)) == "a fire rake", "the fire wants a rake")
	body_check(Q.missing(list("overhaul", L, null)) == "the engine in the bay of a rail warehouse", "the overhaul wants the shed first")
	S.axle_oil = 600
	body_check(Q.missing(list("oil", S, null)) == "nothing to do", "a job no longer needed is skipped")
	body_check(Q.job_label(list("fire", L, null)) == "cleaning the fire of \the [L]", "the queue names the job")
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(locate(5, 9, 1))
	B.reagents.add_reagent("lard", 10)
	S.axle_oil = 50
	body_check(Q.missing(list("oil", S, null)) == "an open vessel of oil or lard", "with nobody working nothing is reached")
	var/list/jobs = S.train_jobs(null)
	body_check(islist(jobs), "the fix-everything list builds without a worker")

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
		map = new /obj/map_metadata/train_inspection_probe
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	catch(var/exception/e)
		body_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		body_run()
