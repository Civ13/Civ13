// Native away repair probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives faction_away_repairs.dm: a worker mends the faction's
// worn truck with tools and material from the stockpile, and leaves other vehicles be.
#include "../faction_away_building/common.dm"

/proc/repair_p_truck(x, y, mob/living/human/W)
	var/obj/structure/car_workshop/press = new(locate(x, y, 1))
	var/datum/vehicle_draught/D = away_truck_design(list("goods" = 20, "far" = 40, "weight" = 60), list("diesel"))
	var/obj/structure/vehicleparts/axis/A = press.build_sheet_vehicle(D)
	if (istext(A) || !A)
		build_p_check(FALSE, "a truck is built: [A]")
		return null
	A.vehicle_sheet_code = D.to_code()
	if (W)
		map.record_faction_vehicle("Eagles", A, W)
	return A

/// The worn wheels, walls and holes left on A.
/proc/repair_p_faults(obj/structure/vehicleparts/axis/A)
	. = A.engine.broken ? 1 : 0
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.mwheel && F.mwheel.part_condition() < 60)
			.++
		. += length(F.worn_wall_sides())
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in A.inspect_tanks())
		. += T.holes

/proc/repair_p_wear(obj/structure/vehicleparts/axis/A)
	var/wheels = 0
	var/walls = 0
	A.engine.broken = TRUE
	A.check_corners()
	for (var/obj/structure/vehicleparts/frame/F in A.components)
		if (F.mwheel && wheels < 2)
			F.mwheel.condition = 30
			wheels++
		var/list/open = F.open_body_sides()
		if (!open.len || walls >= 2)
			continue
		var/side = open[1]
		var/path = walls ? /obj/item/vehicle_body_part/glass : /obj/item/vehicle_body_part
		var/obj/item/vehicle_body_part/P = new path(null)
		F.fit_body_part(P, side)
		qdel(P)
		F.update_icon()
		var/list/wall = F.wall_list(side)
		wall[5] = max(1, wall[5] - 20)
		walls++
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in A.inspect_tanks())
		T.holes = 1

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	W.recipe_knowledge_initialized = TRUE
	vehicle_key_service = new
	vehicle_key_service.store.root = "data/away_repair_probe/"
	var/obj/structure/vehicleparts/axis/A = repair_p_truck(4, 6, W)
	var/obj/structure/vehicleparts/axis/other = repair_p_truck(20, 6, null)
	if (!A || !other)
		return
	repair_p_wear(A)
	repair_p_wear(other)
	var/faults = repair_p_faults(A)
	build_p_check(faults == 6, "the truck has [faults] faults")
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	build_p_check(!idle.find_repair(), "without tools or material nothing is started")
	var/obj/item/weapon/weldingtool/welder = new(locate(14, 21, 1))
	var/obj/item/stack/steel = build_p_stock(/obj/item/stack/material/steel, 10, 15, 21)
	var/obj/item/stack/cloth = build_p_stock(/obj/item/stack/material/cloth, 5, 16, 21)
	var/obj/item/stack/glass = build_p_stock(/obj/item/stack/material/glass, 5, 13, 22)
	A.driver = map.custom_civs["Eagles"][4]
	build_p_check(!idle.find_repair(), "nor on a vehicle somebody drives")
	A.driver = null
	build_p_check(idle.find_repair(), "standing empty, it is")
	map.set_faction_work_mode("Eagles", "vehicles", "nobody")
	W.away_up = FALSE
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	build_p_check(worker?.task != "repair", "nor when the work details say nobody does vehicles")
	worker?.stop()
	map.set_faction_work_mode("Eagles", "vehicles", "everybody")
	W.away_up = FALSE
	worker = away_work_start(W)
	build_p_check(worker?.task == "repair", "a member gets up to mend it: [worker?.task]")
	if (!worker)
		return
	W.stat = CONSCIOUS
	var/deadline = world.time + 210 SECONDS
	var/quiet = 0
	var/last = faults
	var/doing = ""
	while (world.time < deadline && W.away_worker && quiet < 25)
		worker.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		if (worker.repair_job && json_encode(worker.repair_job) != doing)
			doing = json_encode(worker.repair_job)
			world.log << "job [doing] with [worker.stock] and [worker.tool]"
		var/now = repair_p_faults(A)
		if (now != last)
			world.log << "faults [now] at [world.time / 10]s, [W.x],[W.y]"
			last = now
		quiet = (worker.busy || worker.route_running || worker.work_spot || worker.haul_load) ? 0 : quiet + 1
		sleep(2)
	build_p_check(!repair_p_faults(A), "it is sound again: [repair_p_faults(A)] faults left")
	build_p_check(repair_p_faults(other) == faults, "a vehicle that is not the faction's is left as it was")
	build_p_check(steel.amount == 9 && cloth.amount == 4 && glass.amount == 4, "a sheet each of steel, glass and cloth was paid: [steel.amount], [glass.amount], [cloth.amount]")
	build_p_check(isturf(welder.loc) && map.faction_stockpile_stored_at("Eagles", welder.loc, 0) && isturf(steel.loc) && isturf(cloth.loc), "everything is back in the stockpile")
	build_p_check(worker.mended == faults && findtext(worker.done_text(), "repair"), "the player is told: [worker.done_text()]")
	repair_p_plane(W)
	if (build_p_failures)
		world.log << "stuck: [worker.task] job [json_encode(worker.repair_job)] stock [worker.stock] tool [worker.tool] load [worker.haul_load] at [W.x],[W.y] truck [A.x],[A.y] failed [json_encode(worker.failed_targets)]"

/// A plane with torn wings is welded, on the ground only.
/proc/repair_p_plane(mob/living/human/W)
	var/obj/structure/car_workshop/hangar/hangar = new(locate(20, 14, 1))
	var/datum/vehicle_draught/D = vehicle_draught_from_rows("bare plane", "plane", "gasoline", 3000, list("aWE a.. aWT", "a.. a.D a..", "a.. a.. a..", "aW. a.. aW."))
	var/obj/structure/vehicleparts/axis/aircraft/P = hangar.build_sheet_vehicle(D)
	if (!istype(P))
		build_p_check(FALSE, "a plane is built: [P]")
		return
	map.record_faction_vehicle("Eagles", P, W)
	P.damage_section("wings", 40)
	W.away_worker?.stop()
	W.away_up = FALSE
	var/datum/agent_character/disconnect/away/idle = new
	idle.body = W
	idle.home = get_turf(W)
	idle.owner = W.persistence_owner_ckey
	build_p_check(idle.find_repair() && idle.work_spot == P && idle.repair_job[1] == "weld_airframe", "a torn plane is to be welded")
	W.away_up = TRUE
	var/datum/agent_character/disconnect/away/worker = away_work_start(W)
	if (!worker)
		build_p_check(FALSE, "a member goes to the plane")
		return
	var/deadline = world.time + 60 SECONDS
	while (world.time < deadline && W.away_worker && P.airframe_damage > 0)
		worker.think()
		W.nutrition = W.max_nutrition
		W.water = W.max_water
		sleep(2)
	build_p_check(!P.airframe_damage, "and is whole again: [P.airframe_damage]")
