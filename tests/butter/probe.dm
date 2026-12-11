// Native butter probe, included by tests/ecology_spawning/run_linux.py, never
// by the game DME. It drives code/modules/1713/butter.dm and the crock potting hooks in preserves.dm.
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
/obj/map_metadata/butter_probe/New()
	map = src
/mob/living/human/butter_probe/New()
	icon_update = FALSE // no species: skip body overlays when held items change
	return
var/butter_failures = 0
var/butter_runtime_error = FALSE
/proc/butter_check(condition, label)
	if (!condition)
		butter_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	butter_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/butter_probe
		initialize_chemical_reactions()
		season = "SUMMER"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		butter_churn_checks()
		butter_churn_loft_check(FALSE)
		butter_churn_loft_check(TRUE)
		butter_salt_checks()
		butter_spread_checks()
		butter_spread_loft_checks()
		butter_pot_checks()
	catch(var/exception/e)
		butter_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = butter_failures, "runtime_error" = butter_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


var/butter_wait_ok = TRUE
var/mob/butter_second_worker
var/butter_second_result
var/butter_wait_calls = 0
/obj/item/weapon/reagent_containers/glass/butter_churn/probe/churn_wait(mob/user)
	butter_wait_calls++
	if (butter_second_worker)
		var/mob/second = butter_second_worker
		butter_second_worker = null
		butter_second_result = churn(second)
	return butter_wait_ok

/proc/butter_count(turf/T, path)
	. = 0
	for (var/obj/O in T)
		if (O.type == path)
			.++

/proc/butter_churn_checks()
	var/turf/stand = locate(3, 3, 1)
	var/mob/living/human/butter_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/butter_churn/probe/C = new(locate(4, 3, 1))
	var/turf/CT = get_turf(C)
	C.reagents.add_reagent("milk", 25)
	C.flags &= ~OPENCONTAINER
	C.update_icon()
	butter_check(C.icon_state == "butter_churn_closed", "closed churn shows its lid")
	butter_check(!C.churn(H) && C.reagents.get_reagent_amount("milk") == 25, "25 milk is not enough to churn")
	C.flags |= OPENCONTAINER
	C.reagents.add_reagent("milk", 35)
	butter_check(!C.churn(H), "an open churn will not churn")
	C.flags &= ~OPENCONTAINER
	butter_wait_ok = FALSE
	butter_check(!C.churn(H) && C.reagents.get_reagent_amount("milk") == 60, "an interrupted churn makes nothing")
	butter_wait_ok = TRUE
	var/mob/living/human/butter_probe/second = new(locate(4, 4, 1))
	butter_second_worker = second
	var/waits_before = butter_wait_calls
	butter_check(C.churn(H), "the first worker can finish the batch")
	butter_check(!butter_second_result && butter_wait_calls == waits_before + 1, "a second worker cannot start while the first churns")
	qdel(second)
	butter_check(butter_count(CT, /obj/item/weapon/reagent_containers/food/snacks/butter) == 2, "60 milk churns two pats")
	butter_check(!C.reagents.get_reagent_amount("milk") && C.reagents.get_reagent_amount("buttermilk") == 40, "40 buttermilk is left")
	for (var/obj/item/weapon/reagent_containers/food/snacks/butter/B in CT)
		butter_check(B.reagents.get_reagent_amount("butter") == 10 && !B.salted_meat, "a fresh pat holds 10 butter")
		qdel(B)
	C.reagents.clear_reagents()
	C.reagents.add_reagent("cream", 30)
	C.reagents.add_reagent("sodiumchloride", 1)
	butter_check(C.churn(H), "the churn is available again after completion")
	butter_check(butter_count(CT, /obj/item/weapon/reagent_containers/food/snacks/butter/salted) == 1 && butter_count(CT, /obj/item/weapon/reagent_containers/food/snacks/butter) == 1, "30 cream with 1 salt gives one salted and one fresh pat")
	butter_check(!C.reagents.get_reagent_amount("sodiumchloride") && C.reagents.get_reagent_amount("buttermilk") == 10, "salt used, 10 buttermilk left")
	var/obj/item/weapon/reagent_containers/food/snacks/butter/salted/S = locate() in CT
	var/obj/item/weapon/reagent_containers/food/snacks/butter/F = new
	butter_check(S && S.decay == F.decay * 4, "salted butter keeps four times as long")
	qdel(F)
	for (var/obj/item/I in CT)
		qdel(I)
	qdel(C)
	qdel(H)

/proc/butter_salt_checks()
	var/turf/stand = locate(8, 8, 1)
	var/mob/living/human/butter_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/butter/B = new(stand)
	var/base = B.decay
	B.decaytimer = 600
	var/obj/item/weapon/reagent_containers/food/condiment/saltshaker/Sh = new(stand)
	Sh.afterattack(B, H, TRUE)
	butter_check(B.salted_meat && B.decay == base * 4 && B.decaytimer == 2400 && B.name == "salted butter" && B.icon_state == "butter_salted", "salting a pat keeps it four times as long")
	var/d = B.decay
	Sh.afterattack(B, H, TRUE)
	butter_check(B.decay == d, "a pat is not salted twice")
	B.rot()
	butter_check(B.rotten && B.icon_state == "butter_rancid" && B.name == "rancid salted butter", "spoiled butter goes rancid")
	for (var/obj/item/I in stand)
		qdel(I)
	qdel(H)

/proc/butter_spread_checks()
	var/turf/stand = locate(12, 12, 1)
	var/mob/living/human/butter_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/butter/B = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/S1 = new(stand)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/S2 = new(stand)
	var/bread = S1.reagents.total_volume
	S1.decaytimer = S1.decay - 1 MINUTE
	var/obj/item/weapon/reagent_containers/food/snacks/buttered_bread/BB = B.spread_butter(S1, H)
	butter_check(istype(BB) && QDELETED(S1) && BB.reagents.get_reagent_amount("butter") == 5 && BB.reagents.total_volume == bread + 5, "butter spreads on bread, keeping the bread")
	butter_check(!QDELETED(B) && B.reagents.get_reagent_amount("butter") == 5, "half the pat is left")
	butter_check(BB && BB.decay - BB.decaytimer == 1 MINUTE, "buttering an old slice does not extend its remaining shelf life")
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/spoiled = new(stand)
	spoiled.decaytimer = spoiled.decay
	butter_check(!B.spread_butter(spoiled, H) && !QDELETED(spoiled) && !QDELETED(B) && B.reagents.get_reagent_amount("butter") == 5, "a spoiled slice and the remaining butter are left alone")
	if (!QDELETED(B))
		var/obj/item/weapon/reagent_containers/food/snacks/buttered_bread/fresh = B.spread_butter(S2, H)
		butter_check(fresh && !fresh.decaytimer && QDELETED(B), "fresh bread keeps its normal shelf life and uses the last serving")
	for (var/obj/item/I in stand)
		qdel(I)
	qdel(H)

/proc/butter_spread_loft_checks()
	var/turf/stand = locate(14, 14, 1)
	var/turf/next_tile = locate(15, 14, 1)
	var/obj/structure/loft/standing_floor = new(stand)
	var/obj/structure/loft/next_floor = new(next_tile)
	standing_floor.storey = 2
	next_floor.storey = 2
	standing_floor.hide_level = storey_hide_level(2)
	next_floor.hide_level = storey_hide_level(2)
	var/mob/living/human/butter_probe/H = new(stand)
	H.loft_floor = standing_floor
	var/obj/item/weapon/reagent_containers/food/snacks/butter/pat = new(stand)
	H.put_in_hands(pat)
	var/obj/item/weapon/reagent_containers/food/snacks/breadslice/slice = new(next_tile)
	slice.loft_item_put_up(next_floor.storey)
	butter_check(pat.loc == H && H.Adjacent(slice) && storey_of(slice) == 2, "the butter and loose upstairs bread are reachable")
	var/handled = pat.resolve_attackby(slice, H)
	var/obj/item/weapon/reagent_containers/food/snacks/buttered_bread/serving = locate() in next_tile
	butter_check(handled && QDELETED(slice) && serving && serving.reagents.get_reagent_amount("butter") == 5, "the normal action butters the loose slice")
	butter_check(serving && storey_of(serving) == 2 && H.Adjacent(serving), "the finished slice stays on the source loft and in reach")
	qdel(H)
	qdel(standing_floor)
	qdel(next_floor)
	if (serving)
		qdel(serving)
	if (pat)
		qdel(pat)

/proc/butter_pot_checks()
	var/turf/stand = locate(20, 20, 1)
	var/mob/living/human/butter_probe/H = new(stand)
	var/obj/item/weapon/reagent_containers/glass/crock/C = new(locate(21, 20, 1))
	var/obj/item/weapon/reagent_containers/food/snacks/meat/raw = new(stand)
	butter_check(!C.pack_food(raw, H), "raw meat is refused")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M1 = new(stand)
	M1.raw = FALSE
	M1.roasted = TRUE
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M2 = new(stand)
	M2.raw = FALSE
	butter_check(C.pack_food(M1, H) && C.pack_food(M2, H), "two cooked meats packed")
	var/obj/item/weapon/reagent_containers/food/snacks/butter/B = new(stand)
	C.flags &= ~OPENCONTAINER
	butter_check(!C.press_butter(B, H), "butter needs an open crock")
	C.flags |= OPENCONTAINER
	butter_check(C.press_butter(B, H) && QDELETED(B) && C.reagents.get_reagent_amount("butter") == 10, "a pat melts into the crock")
	C.flags &= ~OPENCONTAINER
	butter_check(C.crock_has_work(), "enough butter seals two pieces")
	C.flags |= OPENCONTAINER
	C.reagents.remove_reagent("butter", 5)
	C.reagents.add_reagent("lard", 4)
	C.flags &= ~OPENCONTAINER
	butter_check(!C.crock_has_work(), "9 fat cannot seal two")
	C.reagents.add_reagent("lard", 1)
	butter_check(C.crock_has_work(), "butter and lard seal together")
	C.crock_work()
	C.crock_work()
	butter_check(C.pot_progress == 2 && !M1.potted, "potting takes time")
	C.crock_work()
	butter_check(M1.potted && M2.potted && findtext(M1.name, "potted ") == 1, "both pieces are potted")
	butter_check(!C.crock_fat_amount() && !C.crock_has_work(), "the fat is used up")
	butter_check(crock_food_decay_step(M1, C) == 50, "potted food in a closed crock barely ages")
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M3 = new(stand)
	M3.raw = FALSE
	butter_check(crock_food_decay_step(M3, C) == 300, "unpotted food ages as stored food")
	C.flags |= OPENCONTAINER
	butter_check(crock_food_decay_step(M1, C) == 300, "an open crock breaks the seal")
	var/obj/item/left = new /obj/item(stand)
	var/obj/item/right = new /obj/item(stand)
	butter_check(H.put_in_l_hand(left) && H.put_in_r_hand(right), "fill both hands before taking food")
	butter_check(!C.take_food(H), "taking food with both hands full is refused")
	butter_check(M1.loc == C && M2.loc == C && C.crock_food().len == 2, "both meats stay in the crock with no free hand")
	H.drop_from_inventory(left)
	butter_check(C.take_food(H) && H.l_hand == M2 && M2.loc == H && M1.loc == C, "one free hand takes only the last packed meat")
	butter_check(C.pack_food(M2, H) && M2.loc == C, "potted food can go back in")
	qdel(C)
	for (var/obj/item/I in stand)
		qdel(I)
	qdel(H)

/proc/butter_churn_loft_check(held)
	var/turf/stand = locate(20, held ? 21 : 20, 1)
	var/turf/site = held ? stand : get_step(stand, EAST)
	var/obj/structure/loft/standing_floor = new(stand)
	standing_floor.storey = 2
	standing_floor.hide_level = storey_hide_level(2)
	if (!held)
		var/obj/structure/loft/churn_floor = new(site)
		churn_floor.storey = standing_floor.storey
		churn_floor.hide_level = standing_floor.hide_level
	var/mob/living/human/butter_probe/worker = new(stand)
	worker.loft_floor = standing_floor
	var/obj/item/weapon/reagent_containers/glass/butter_churn/churn = new(site)
	if (held)
		worker.put_in_hands(churn)
	else
		churn.loft_item_put_up(standing_floor.storey)
	churn.reagents.add_reagent("cream", 30)
	churn.reagents.add_reagent("sodiumchloride", 1)
	churn.attack_self(worker)
	var/position = held ? "held" : "placed"
	butter_check((!held || churn.loc == worker) && storey_of(churn) == 2 && worker.Adjacent(churn) && !churn.is_open_container(), "[position] churn is closed and reachable upstairs")
	churn.AltClick(worker)
	var/obj/item/weapon/reagent_containers/food/snacks/butter/salted/salted = locate() in site
	var/obj/item/weapon/reagent_containers/food/snacks/butter/plain
	for (var/obj/item/weapon/reagent_containers/food/snacks/butter/pat in site)
		if (!pat.salted_meat)
			plain = pat
			break
	butter_check(salted && plain && !churn.reagents.get_reagent_amount("cream") && churn.reagents.get_reagent_amount("buttermilk") == 10, "[position] churn completes the normal timed batch")
	butter_check(salted && plain && storey_of(salted) == 2 && storey_of(plain) == 2 && worker.Adjacent(salted) && worker.Adjacent(plain), "[position] churn leaves both pats within reach on its floor")
