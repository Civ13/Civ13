// Native preserves probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives code/modules/1713/preserves.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/preserve_probe/New()
	map = src
/mob/living/human/preserve_probe/New()
	icon_update = FALSE // no species: skip body overlays when held items change
	return
var/preserve_failures = 0
var/preserve_checks_run = 0
var/preserve_runtime_error = FALSE
/proc/preserve_check(condition, label)
	preserve_checks_run++
	if (!condition)
		preserve_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	preserve_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/preserve_probe
		initialize_chemical_reactions()
		season = "SUMMER"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		preserve_kiln_checks()
		preserve_vinegar_checks()
		preserve_pickle_checks()
		preserve_jam_checks()
		preserve_jam_bread_freshness_checks()
		preserve_jam_storey_checks()
		preserve_sandwich_checks()
		preserve_sandwich_filling_checks()
		preserve_reseal_checks()
	catch(var/exception/e)
		preserve_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = preserve_checks_run, "failures" = preserve_failures, "runtime_error" = preserve_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/preserve_kiln_checks()
	var/obj/item/weapon/clay/crock/U = new
	preserve_check(U.result == /obj/item/weapon/reagent_containers/glass/crock, "unfired crock fires into a crock")
	qdel(U)

/proc/preserve_vinegar_checks()
	var/obj/item/weapon/reagent_containers/glass/crock/C = new(locate(3, 3, 1))
	C.reagents.add_reagent("wine", 10)
	preserve_check(C.icon_state == "crock" && C.overlays.len == 1, "open crock shows its fill")
	preserve_check(!C.crock_work() && C.reagents.get_reagent_amount("wine") == 10, "an open crock does nothing")
	C.flags &= ~OPENCONTAINER
	C.update_icon()
	preserve_check(C.icon_state == "crock_closed" && C.crock_has_work(), "closed crock with wine has work")
	preserve_check(C.crock_work() && C.reagents.get_reagent_amount("vinegar") == 6 && C.reagents.get_reagent_amount("wine") == 4, "one spell sours six wine")
	C.crock_work()
	preserve_check(C.reagents.get_reagent_amount("vinegar") == 10 && !C.reagents.get_reagent_amount("wine"), "all the wine turns to vinegar")
	preserve_check(!C.crock_has_work(), "nothing left to do")
	C.reagents.add_reagent("water", 10)
	preserve_check(!C.crock_has_work(), "water does not sour")
	preserve_check(C.persistence_runtime_var("crock_timer") && !C.persistence_runtime_var("pickle_progress") && !C.persistence_runtime_var("pot_progress"), "work timer is runtime, pickle progress is saved")
	qdel(C)

/proc/preserve_pickle_checks()
	var/turf/stand = locate(10, 10, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/crock/C = new(locate(11, 10, 1))
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/T1 = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/cabbage/T2 = new(stand)
	preserve_check(C.pack_food(T1, H) && C.pack_food(T2, H) && C.crock_food().len == 2, "two vegetables packed")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/R = new(stand)
	R.rotten = TRUE
	preserve_check(!C.pack_food(R, H), "rotten food is refused")
	qdel(R)
	C.flags &= ~OPENCONTAINER
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/T3 = new(stand)
	preserve_check(!C.pack_food(T3, H), "a closed crock takes nothing")
	qdel(T3)
	preserve_check(!C.crock_has_work(), "no brine, no work")
	C.reagents.add_reagent("vinegar", 10)
	C.reagents.add_reagent("sodiumchloride", 3)
	preserve_check(!C.crock_has_work(), "too little salt for two")
	C.reagents.add_reagent("sodiumchloride", 1)
	preserve_check(C.crock_has_work(), "enough brine for two")
	C.crock_work()
	C.crock_work()
	preserve_check(C.pickle_progress == 2 && T1.decay > 0, "pickling takes time")
	C.crock_work()
	preserve_check(T1.decay == 0 && T2.decay == 0 && findtext(T1.name, "pickled ") == 1 && !T1.rots, "both are pickled and will keep")
	preserve_check(!C.reagents.get_reagent_amount("vinegar") && !C.reagents.get_reagent_amount("sodiumchloride"), "the brine is used up")
	preserve_check(!C.crock_has_work(), "pickles are not pickled twice")
	preserve_check(!C.take_food(H), "lid must come off to take food")
	C.flags |= OPENCONTAINER
	preserve_check(C.take_food(H) && C.crock_food().len == 1, "a pickle comes out")
	qdel(C)
	for (var/obj/item/I in H)
		qdel(I)
	for (var/obj/item/I in stand)
		qdel(I)
	qdel(H)

/proc/preserve_jam_checks()
	var/turf/stand = locate(20, 20, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/J = new(locate(21, 20, 1))
	J.reagents.add_reagent("berryjuice", 10)
	J.reagents.add_reagent("sugar", 5)
	J.reagents.process_reactions() // the chemistry process does this in game
	preserve_check(J.reagents.get_reagent_amount("jam") == 10 && !J.reagents.get_reagent_amount("berryjuice"), "berry juice and sugar set into jam")
	preserve_check(J.icon_state == "jam_jar" && J.overlays.len == 1, "the jar shows its jam")
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(stand)
	B.reagents.add_reagent("applejuice", 10)
	B.reagents.add_reagent("honey", 5)
	B.reagents.process_reactions()
	preserve_check(B.reagents.get_reagent_amount("jam") == 10, "apple juice and honey set into jam")
	qdel(B)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/S = new(stand)
	S.reagents.add_reagent("nutriment", 3)
	S.reagents.add_reagent("toxin", 2) // as if added with a dropper
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/plain = new(stand)
	var/plain_nutriment = plain.reagents.get_reagent_amount("nutriment")
	qdel(plain)
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/T = J.spread_jam(S, H)
	preserve_check(istype(T) && QDELETED(S) && J.reagents.get_reagent_amount("jam") == 5, "jam spreads on bread")
	preserve_check(abs(T.reagents.get_reagent_amount("toxin") - 2) < 0.01, "the toast keeps what was added to the slice")
	preserve_check(abs(T.reagents.get_reagent_amount("nutriment") - (plain_nutriment + 3)) < 0.01, "the toast keeps the slice's own food on top of its jam")
	J.reagents.remove_reagent("jam", 5)
	preserve_check(J.icon_state == "preserve_jar" && !J.overlays.len, "an empty jar is clear")
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/S2 = new(stand)
	preserve_check(!J.spread_jam(S2, H) && !QDELETED(S2), "no jam, no toast")
	qdel(J)
	for (var/obj/item/I in stand)
		qdel(I)
	qdel(H)

/proc/preserve_jam_storey_checks()
	var/turf/stand = locate(15, 15, 1)
	var/turf/next_tile = locate(16, 15, 1)
	var/obj/structure/loft/standing_floor = new(stand)
	var/obj/structure/loft/next_floor = new(next_tile)
	standing_floor.storey = 2
	next_floor.storey = 2
	standing_floor.hide_level = storey_hide_level(2)
	next_floor.hide_level = storey_hide_level(2)
	var/mob/living/human/preserve_probe/H = new(stand)
	H.loft_floor = standing_floor
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/J = new(stand)
	J.reagents.add_reagent("jam", 10)
	H.put_in_active_hand(J)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/loose = new(next_tile)
	loose.loft_item_put_up(next_floor.storey)
	preserve_check(J.loc == H && H.Adjacent(loose) && storey_of(loose) == 2, "the player holds jam and can reach a loose upstairs slice")
	var/handled = J.resolve_attackby(loose, H)
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/serving = locate() in next_tile
	preserve_check(handled && QDELETED(loose) && serving && J.reagents.get_reagent_amount("jam") == 5, "using the held jam jar makes exactly one serving from the upstairs slice")
	preserve_check(serving && storey_of(serving) == 2 && H.Adjacent(serving), "the jam toast stays on the same loft and within reach")
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/held = new(stand)
	H.put_in_inactive_hand(held)
	handled = J.resolve_attackby(held, H)
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/hand_serving = H.get_inactive_hand()
	preserve_check(handled && QDELETED(held) && istype(hand_serving) && hand_serving.loc == H && !J.reagents.get_reagent_amount("jam"), "bread held in the other hand returns as toast and pays the last serving")
	qdel(H)
	qdel(standing_floor)
	qdel(next_floor)

// Spreading jam forms a new item, but it does not cook or preserve the bread.
/proc/preserve_jam_bread_freshness_checks()
	var/turf/stand = locate(22, 20, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/preserve_jar/J = new(locate(23, 20, 1))
	J.reagents.add_reagent("jam", 15)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/old_slice = new(stand)
	old_slice.decaytimer = old_slice.decay - 1 MINUTE
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/old_toast = J.spread_jam(old_slice, H)
	preserve_check(old_toast && old_toast.decay - old_toast.decaytimer == 1 MINUTE && J.reagents.get_reagent_amount("jam") == 10, "jam does not give bread more time before it spoils")

	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/fresh_slice = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/jelliedtoast/fresh_toast = J.spread_jam(fresh_slice, H)
	preserve_check(fresh_toast && !fresh_toast.decaytimer && J.reagents.get_reagent_amount("jam") == 5, "fresh bread still makes toast with its usual shelf life")

	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/spoiled_slice = new(stand)
	spoiled_slice.decaytimer = spoiled_slice.decay
	preserve_check(!J.spread_jam(spoiled_slice, H) && !QDELETED(spoiled_slice) && J.reagents.get_reagent_amount("jam") == 5, "a slice past its expiration cannot take another serving of jam")
	qdel(J)
	qdel(H)
	for (var/obj/item/I in stand)
		qdel(I)

// A slice used as the base of a sandwich keeps its share of the loaf.
/proc/preserve_sandwich_checks()
	var/turf/stand = locate(7, 7, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/slice = new(stand)
	slice.reagents.add_reagent("nutriment", 3)
	var/obj/item/weapon/reagent_containers/food/snacks/cheesewedge/cheese = new(stand)
	cheese.reagents.add_reagent("protein", 2)
	slice.attackby(cheese, H)
	var/obj/item/weapon/reagent_containers/food/snacks/csandwich/sandwich = locate() in stand
	preserve_check(sandwich && QDELETED(slice), "the slice becomes a sandwich")
	preserve_check(sandwich && sandwich.reagents.get_reagent_amount("nutriment") == 3, "the base slice's food stays in the sandwich")
	preserve_check(sandwich && sandwich.reagents.get_reagent_amount("protein") == 2 && cheese.loc == sandwich, "the sandwich keeps the filling and its food")

/proc/preserve_sandwich_filling_checks()
	var/turf/stand = locate(8, 7, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/slice = new(stand)
	slice.reagents.add_reagent("nutriment", 3)
	var/obj/item/weapon/reagent_containers/food/snacks/csandwich/sandwich
	var/obj/item/weapon/reagent_containers/food/snacks/cooked_dish/grilled_steak/filling
	H.hand = 0
	for (var/layer in 1 to 4)
		filling = new(H)
		filling.reagents.add_reagent("protein", 15) // The ordinary grilled steak output.
		H.r_hand = filling
		if (layer == 1)
			filling.resolve_attackby(slice, H)
			sandwich = locate() in stand
			if (!sandwich)
				preserve_check(FALSE, "the first held filling makes a sandwich")
				return
		else
			filling.resolve_attackby(sandwich, H)
		if (layer == 3)
			preserve_check(sandwich.reagents.get_reagent_amount("protein") == 45, "three steaks fit within the original sandwich capacity")
	preserve_check(sandwich.ingredients.len == 4 && filling.loc == sandwich && !H.get_active_hand(), "the fourth held steak is accepted as a filling")
	var/protein = sandwich.reagents.get_reagent_amount("protein")
	preserve_check(protein == 60 && sandwich.reagents.get_reagent_amount("nutriment") == 3, "four steaks and the bread keep all their food in the sandwich (protein [protein])")
	preserve_check(!filling.reagents.total_volume, "none of the last filling remains stranded in the consumed ingredient")

// Run the real timer subsystem without bringing up the game master loop.
/proc/preserve_run_timers_until(deadline)
	while (world.time < deadline)
		sleep(world.tick_lag)
		SStimer.state = SS_RUNNING
		SStimer.fire()

/proc/preserve_reseal_checks()
	var/turf/stand = locate(15, 15, 1)
	var/mob/living/human/preserve_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/crock/C = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/tomato/T = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = new(stand)
	M.raw = FALSE
	preserve_check(C.pack_food(T, H) && C.pack_food(M, H), "reseal fixture packs a tomato and cooked meat")
	C.reagents.add_reagent("wine", 10)
	C.reagents.add_reagent("vinegar", 5)
	C.reagents.add_reagent("sodiumchloride", 2)
	C.reagents.add_reagent("butter", 5)
	C.pickle_progress = 1 // One completed working spell before these lid actions.
	C.pot_progress = 1

	var/first_close = world.time
	C.attack_self(H)
	var/first_timer = C.crock_timer
	var/first_deadline = first_close + 2 MINUTES
	preserve_check(first_timer && timeleft(first_timer) >= 2 MINUTES - world.tick_lag, "closing schedules a full work interval")
	preserve_run_timers_until(first_close + 5 SECONDS)
	C.attack_self(H)
	preserve_check(C.is_open_container() && !C.crock_timer && isnull(timeleft(first_timer)), "opening cancels the unfinished interval")
	C.attack_self(H)
	var/second_timer = C.crock_timer
	var/second_deadline = world.time + 2 MINUTES
	preserve_check(second_timer && second_timer != first_timer && timeleft(second_timer) >= 2 MINUTES - world.tick_lag, "resealing schedules a new full interval")

	preserve_run_timers_until(first_deadline + 1 SECOND)
	preserve_check(C.reagents.get_reagent_amount("wine") == 10 && C.pickle_progress == 1 && C.pot_progress == 1, "the stale deadline cannot sour, pickle, or pot")
	preserve_run_timers_until(second_deadline + 1 SECOND)
	preserve_check(C.reagents.get_reagent_amount("wine") == 4 && C.reagents.get_reagent_amount("vinegar") == 11 && C.pickle_progress == 2 && C.pot_progress == 2, "the new deadline advances all three jobs exactly once")
	var/follow_up_timer = C.crock_timer
	preserve_check(follow_up_timer && follow_up_timer != second_timer, "unfinished work schedules the next interval")
	qdel(C)
	preserve_check(isnull(timeleft(follow_up_timer)), "destroying the crock cancels its timer")
	qdel(H)
