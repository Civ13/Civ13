// Native probe: raw ham ages like other raw meat, cured ham keeps, and neither
// salting nor grinding makes spoiled meat fresh (complex_production.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/ham_rot/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/hr_probe/New()
	return
/mob/living/human/hr_probe/New()
	icon_update = FALSE
/mob/living/human/hr_probe/update_icons()
	return
// A mild room everywhere, so the ages below do not depend on the weather.
/obj/item/weapon/pigleg/food_keeping_temperature()
	return 20
/obj/structure/salting_container/hr_probe
	var/started = 0
/obj/structure/salting_container/hr_probe/salting()
	started++

var/hr_failures = 0
var/hr_runtime_error = FALSE
/proc/hr_check(condition, label)
	if (!condition)
		hr_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hr_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		makeDatumRefLists()
		initialize_chemical_reactions()
		populate_material_list()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/hr_probe
		hr_ageing()
		hr_salting()
		hr_grinding()
	catch(var/exception/e)
		hr_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hr_failures, "runtime_error" = hr_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Lets a food live through minutes of its current step, then runs its wake.
/proc/hr_pass(obj/item/weapon/reagent_containers/food/F, minutes)
	F.food_decay_recheck()
	F.decaytimer += F.decay_step * minutes
	F.food_decay_wake(F.decay_chain)

/proc/hr_ageing()
	var/turf/T = locate(3, 3, 1)
	var/obj/item/weapon/pigleg/ham = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/meat = new(T)
	hr_check(ham.type == /obj/item/weapon/pigleg, "the ham keeps its saved path")
	hr_check(ham.decay == meat.decay && ham.rots, "raw ham keeps as long as raw meat")
	hr_check(ham.food_decay_step() == 600, "a ham on the ground ages at the loose rate ([ham.food_decay_step()])")
	hr_pass(ham, 7)
	hr_check(!ham.rotten && ham.icon_state == "bloody_ham", "after 7 minutes it is still fresh")
	hr_pass(ham, 1)
	hr_check(ham.rotten && ham.name == "rotten raw ham" && ham.icon_state == "rotten_ham", "after 8 minutes it is rotten ([ham.name], [ham.icon_state])")
	hr_check("rotten_ham" in icon_states(ham.icon), "the rotten picture exists")
	hr_pass(ham, 7)
	hr_check(QDELETED(ham), "after 15 minutes it is gone")

	var/obj/item/weapon/pigleg/bloodless/drained = new(T)
	hr_check(drained.decay == 9000 && drained.rots, "bloodless ham rots too")
	var/obj/structure/closet/crate/freezer/cold = new(T)
	drained.forceMove(cold)
	hr_check(drained.food_decay_step() == 50, "a freezer slows it ([drained.food_decay_step()])")

	for (var/kept in list(/obj/item/weapon/pigleg/salted, /obj/item/weapon/pigleg/salted/dried, /obj/item/weapon/pigleg/salted/dried/packaged, /obj/item/weapon/reagent_containers/food/snacks/curedham))
		var/obj/item/weapon/reagent_containers/food/F = new kept(T)
		hr_pass(F, 600)
		hr_check(!QDELETED(F) && !F.rotten && F.food_age() == 0, "[F] keeps")

/proc/hr_salting()
	var/turf/T = locate(6, 3, 1)
	var/mob/living/human/hr_probe/H = new(locate(6, 2, 1))
	H.stat = CONSCIOUS
	var/obj/structure/salting_container/hr_probe/box = new(T)
	var/obj/item/weapon/pigleg/bad = new(H.loc)
	bad.rot()
	box.attackby(bad, H)
	hr_check(!box.contents.len && !QDELETED(bad), "rotten ham is refused")

	var/obj/item/weapon/pigleg/stale = new(H.loc)
	var/obj/item/weapon/pigleg/fresh = new(H.loc)
	box.attackby(stale, H)
	box.attackby(fresh, H)
	hr_check(box.contents.len == 2, "fresh hams go in")
	stale.rot()
	var/obj/item/weapon/reagent_containers/food/condiment/saltpile/salt = new(H.loc, 10)
	box.attackby(salt, H)
	hr_check(stale.loc == T && fresh.loc == box && box.saltamount == 10, "a ham that rotted inside is thrown out and the other is salted")
	hr_check(box.icon_state == "salting_container_ham_1", "the container shows one ham ([box.icon_state])")
	qdel(fresh)
	box.attackby(new /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod(H.loc), H)
	hr_check(box.contents.len == 1 && box.producttype_name == "cod", "an emptied container takes another product")

/proc/hr_grinding()
	var/turf/T = locate(9, 3, 1)
	var/mob/living/human/hr_probe/H = new(locate(9, 2, 1))
	H.stat = CONSCIOUS
	var/obj/structure/meat_grinder/grinder = new(T)
	for (var/path in list(/obj/item/weapon/pigleg, /obj/item/weapon/reagent_containers/food/snacks/meat, /obj/item/weapon/reagent_containers/food/snacks/rawfish, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet))
		var/obj/item/weapon/reagent_containers/food/F = new path(H.loc)
		F.rot()
		grinder.attackby(F, H)
		hr_check(isnull(grinder.input) && !QDELETED(F), "[F] is refused")
	var/obj/item/weapon/chicken_carcass/C = new(H.loc)
	C.rotten = TRUE
	grinder.attackby(C, H)
	hr_check(isnull(grinder.input) && !QDELETED(C), "a rotten chicken carcass is refused")

	var/obj/item/weapon/pigleg/ham = new(H.loc)
	ham.decaytimer = ham.decay / 4
	grinder.attackby(ham, H)
	hr_check(grinder.output_amount == 4 && grinder.input_age == 0.25, "a fresh enough ham goes in ([grinder.input_age])")
	grinder.attack_hand(H)
	var/count = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/mince/M in T)
		count++
		hr_check(M.decaytimer == M.decay / 4 && !M.rotten, "the mince is as far gone as the ham was")
	hr_check(count == 4 && isnull(grinder.input) && !grinder.input_age, "a ham makes four mince ([count])")
