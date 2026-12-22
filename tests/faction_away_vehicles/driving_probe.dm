// Native away driving probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_driving.dm: a worker plans a way for a
// whole truck round a wall, drives it there, and stops for people and goods.
#include "../faction_away_building/common.dm"

/obj/structure/car_workshop/probe/draw_cable_power()
	return TRUE

/proc/drive_p_wait(datum/agent_character/disconnect/away/worker, obj/structure/vehicleparts/axis/A, turf/goal)
	set waitfor = FALSE
	. = null
	drive_p_result = null
	drive_p_result = worker.drive_to(A, goal) ? "there" : "short"

var/drive_p_result

/proc/drive_p_items()
	. = 0
	for (var/obj/item/stack/material/wood/I in world)
		if (isturf(I.loc))
			.++

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_driving_probe/"
	var/obj/structure/car_workshop/probe/press = new(locate(6, 6, 1))
	var/datum/vehicle_draught/D = away_truck_design(list("goods" = 20, "far" = 40, "weight" = 60), list("diesel"))
	var/obj/structure/vehicleparts/axis/A = press.build_sheet_vehicle(D)
	if (istext(A) || !A)
		build_p_check(FALSE, "the truck is built: [A]")
		return
	A.engine.fueltank.reagents.clear_reagents()
	A.engine.fueltank.reagents.add_reagent("diesel", 50)
	var/turf/front = A.away_drive_front()
	var/list/cells = A.away_drive_cells()
	build_p_check(front && cells.len == 6, "the truck stands at [front?.x],[front?.y] on [length(cells)] tiles: [json_encode(cells)]")

	// A wall across the way with a gap at its east end.
	for (var/x in 1 to 20)
		new /obj/structure/barricade(locate(x, 16, 1))
	// The bed and stockpile of the common start are out of the way.
	var/turf/goal = locate(12, 23, 1)
	var/list/moves = away_drive_plan(A, goal)
	build_p_check(length(moves), "a way round the wall is found: [jointext(moves, "")]")
	build_p_check(!away_drive_plan(A, locate(2, 2, 1), 0), "none to the edge of the land")
	var/obj/item/stack/material/wood/log = new(locate(front.x, front.y + 2, 1), 5, FALSE)
	build_p_check(!away_drive_safe(A, "F", cells), "it does not roll towards goods lying ahead")
	var/list/round = away_drive_plan(A, goal)
	build_p_check(round && jointext(round, "") != jointext(moves, ""), "and plans round them: [jointext(round, "")]")

	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	if (!worker)
		// Anything to do will get them up.
		new /obj/item/stack/material/woodplank(locate(9, 20, 1), 5)
		if (processes?.away_work)
			processes.away_work.looked = list()
		worker = away_work_start(W)
	build_p_check(worker, "the member is up")
	if (!worker)
		return
	W.stat = CONSCIOUS
	SET_WEAK_ON(worker, haul_load, null)
	var/obj/structure/bed/chair/drivers/seat = away_driver_seat(A)
	for (var/obj/item/vehicle_key/K in get_turf(press))
		W.put_in_inactive_hand(K)
	W.forceMove(seat.loc)
	build_p_check(worker.take_the_wheel(A), "they take the wheel with the key in the other hand")
	if (!worker.at_the_wheel(A))
		return
	// Somebody steps into the way.
	var/mob/living/human/P = build_p_member("Cy Weaver", "cyweaver", 23, 14)
	var/brute = P.getBruteLoss()
	drive_p_wait(worker, A, goal)
	var/deadline = world.time + 60 SECONDS
	var/closest = 99
	var/walked = 0
	while (world.time < deadline && !drive_p_result)
		for (var/obj/structure/vehicleparts/frame/F in A.components)
			closest = min(closest, get_dist(F, P))
		if (walked < 1 && !A.moving && closest < 8 && world.time > deadline - 50 SECONDS)
			walked++
			P.forceMove(locate(27, 28, 1))
		sleep(1)
	front = A.away_drive_front()
	build_p_check(P && !QDELETED(P) && P.getBruteLoss() == brute, "nobody is hurt; the truck came within [closest] tiles")
	build_p_check(drive_p_result == "there" && get_dist(front, goal) <= 5, "the truck gets there: [drive_p_result], front at [front?.x],[front?.y] facing [dir2text(A.dir)]")
	build_p_check(!QDELETED(log) && isturf(log.loc) && log.amount == 5, "the goods it passed still lie there")
	build_p_check(!A.moving && !A.currentspeed, "it stands still")
	var/walls = 0
	for (var/obj/structure/barricade/B in world)
		walls++
	build_p_check(walls == 20, "the wall is whole: [walls]")
	worker.leave_the_wheel(A)
	build_p_check(!W.buckled && !A.engine.on && seat.wheel.loc == seat, "the engine is off, the wheel is back and they are up")

	// Back again, with the player coming back on the way.
	W.forceMove(seat.loc)
	build_p_check(worker.take_the_wheel(A), "they take the wheel again")
	drive_p_wait(worker, A, locate(8, 8, 1))
	sleep(30)
	build_p_check(A.moving, "it is on its way back")
	W.away_worker = null
	sleep(20)
	build_p_check(!A.moving && drive_p_result == "short", "and stops at once when the player takes over")
