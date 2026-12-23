// Native away train servicing probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME: a worker oils the faction's train, fits new brake shoes and frees a
// seized axle and cleans the fire at the firebox door, with goods from the stockpile, and leaves another train be.
#include "until.dm"

/proc/service_p_train(x)
	for (var/y in 1 to 30)
		var/obj/structure/rails/R = new(locate(x, y, 1))
		R.dir = NORTH
	var/obj/structure/rail_works/works = new(locate(x + 2, 12, 1))
	works.set_dir(WEST)
	var/datum/train_draught/D = new
	D.name = "local"
	D.add_car("loco_steam")
	D.add_car("coach")
	var/obj/structure/trains/head = works.build_train(D, NORTH, null)
	qdel(works)
	return head

/// What a train's cars want done.
/proc/service_p_needs(obj/structure/trains/head)
	. = 0
	for (var/obj/structure/trains/car in head.inspect_cars())
		. += length(car.service_needs())
/proc/service_p_list(obj/structure/trains/head)
	var/list/left = list()
	for (var/obj/structure/trains/car in head.inspect_cars())
		left += "[car]: [json_encode(car.service_needs())]"
	return jointext(left, ", ")
/proc/service_p_sound(obj/structure/trains/head)
	return !service_p_needs(head)
/proc/service_p_wear(obj/structure/trains/head)
	var/list/cars = head.inspect_cars()
	for (var/obj/structure/trains/car in cars)
		car.axle_oil = 0
	var/obj/structure/trains/last = cars[cars.len]
	last.axle_seized = TRUE
	last.brake_shoes = 0
	var/obj/structure/trains/locomotive/coal/engine = cars[1]
	engine.clinker = 100
	new /obj/structure/rail_ash_pit(get_turf(engine))

/proc/build_p_checks()
	var/mob/living/human/W = build_p_worker()
	map.set_faction_work_mode("Eagles", "hauling", "nobody")
	var/obj/structure/trains/head = service_p_train(4)
	var/obj/structure/trains/other = service_p_train(24)
	if (!istype(head) || !istype(other))
		build_p_check(FALSE, "two trains are built: [head], [other]")
		return
	var/list/row = map.record_faction_train("Eagles", head, "local", null, W)
	service_p_wear(head)
	service_p_wear(other)
	var/wants = service_p_needs(head)
	build_p_check(faction_train_car(row) == head && wants == 4, "the faction's train wants [wants] jobs done")
	var/datum/agent_character/disconnect/away/idle = until_p_idle(W)
	build_p_check(!idle.find_repair(), "without goods nothing is started")
	var/obj/item/weapon/reagent_containers/glass/bucket/oil = new(locate(13, 21, 1))
	oil.reagents.clear_reagents()
	oil.reagents.add_reagent(train_axle_oils[1], 50)
	var/obj/item/weapon/wrench/wrench = new(locate(14, 21, 1))
	new /obj/item/train_brake_shoes(locate(15, 21, 1))
	new /obj/item/train_fire_rake(locate(16, 21, 1))
	head.train_head().roll_speed = 1
	build_p_check(!idle.find_repair(), "nor on a train that is rolling")
	head.train_head().roll_speed = 0
	build_p_check(until_p(W, 150, CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(service_p_sound), head)), "a member services it, left is [service_p_list(head)]: [until_p_state(W)]")
	until_p(W, 15, null)
	build_p_check(service_p_needs(other) == wants, "a train that is not the faction's is left as it was")
	build_p_check(isturf(wrench.loc) && map.faction_stockpile_stored_at("Eagles", wrench.loc, 0) && isturf(oil.loc) && map.faction_stockpile_stored_at("Eagles", oil.loc, 0), "wrench and oil are back in the stockpile: [wrench.loc], [oil.loc]")
