// Native lye work probe (code/modules/1713/lye_work.dm), included by
// tests/ecology_spawning/run_linux.py, never by the game DME. The procs run;
// only the do_after wait and the probe mob's hands and knowledge are stood in for.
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
/obj/map_metadata/lye_probe/New()
	return
/mob/living/human/lye_probe
	var/knows = TRUE
	var/wait_ok = TRUE
	var/obj/item/stolen = null // moved away during the wait
/mob/living/human/lye_probe/New()
	return
/mob/living/human/lye_probe/update_icons()
	return
/mob/living/human/lye_probe/incapacitated(incapacitation_flags)
	return FALSE
/mob/living/human/lye_probe/canUnEquip(obj/item/I)
	return TRUE
/mob/living/human/lye_probe/hide_research_allowed(warn = FALSE)
	return knows
/mob/living/human/lye_probe/lye_paper_known()
	return knows
/mob/living/human/lye_probe/put_in_any_hand_if_possible(obj/item/W, del_on_fail, disable_warning, redraw_mob, prioritize_active_hand)
	return FALSE
/mob/living/human/lye_probe/drop_from_inventory(obj/item/W, atom/Target)
	W.loc = loc
	if (l_hand == W)
		l_hand = null
	return TRUE
/mob/living/human/lye_probe/get_inactive_hand()
	return r_hand
/mob/living/human/lye_probe/lye_work_wait(delay, atom/vessel)
	if (stolen)
		stolen.loc = null
	return wait_ok
var/lye_failures = 0
var/lye_runtime_error = FALSE
/proc/lye_check(condition, label)
	if (!condition)
		lye_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	lye_runtime_error = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/proc/lye_near(a, b)
	return abs(a - b) < 0.01

/proc/lye_bucket(lye, water)
	var/obj/item/weapon/reagent_containers/glass/bucket/B = new(locate(5, 4, 1))
	B.reagents.maximum_volume = 200
	if (lye)
		B.reagents.add_reagent("lye", lye)
	if (water)
		B.reagents.add_reagent("water", water)
	return B

/proc/lye_hold(mob/living/human/lye_probe/H, path, amount)
	var/obj/item/I = amount ? new path(H, amount, FALSE) : new path(H)
	I.loc = H
	H.l_hand = I
	return I

/proc/lye_count(path)
	. = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		for (var/obj/item/I in T)
			if (I.type == path)
				var/obj/item/stack/S = I
				. += istype(S) ? S.amount : 1
				qdel(I)

/proc/lye_hide_checks(mob/living/human/lye_probe/H)
	var/hairless = /obj/item/stack/material/hairlesshide
	var/obj/item/weapon/reagent_containers/glass/bucket/B = lye_bucket(4, 40)
	var/obj/item/stack/material/pelt/P = lye_hold(H, /obj/item/stack/material/pelt, 7)
	H.knows = FALSE
	B.attackby(P, H)
	lye_check(P.amount == 7 && !lye_count(hairless), "hides need toolmaking knowledge")
	H.knows = TRUE
	H.wait_ok = FALSE
	B.attackby(P, H)
	H.wait_ok = TRUE
	lye_check(P.amount == 7 && B.reagents.get_reagent_amount("lye") == 4, "an interrupted soak uses nothing")
	B.attackby(P, H)
	lye_check(P.amount == 2 && lye_count(hairless) == 5, "five pelts lose their hair at once")
	lye_check(lye_near(B.reagents.get_reagent_amount("lye"), 1.5) && lye_near(B.reagents.get_reagent_amount("water"), 30), "five pelts use 2.5 lye and 10 water")
	H.stolen = B
	B.attackby(P, H)
	H.stolen = null
	lye_check(P.amount == 2 && !lye_count(hairless), "a vessel carried off during the soak gives nothing")
	qdel(B)
	B = lye_bucket(0.4, 40)
	B.attackby(P, H)
	lye_check(P.amount == 2 && !lye_count(hairless), "too little lye gives nothing")
	qdel(B)
	B = lye_bucket(1, 40)
	qdel(P)
	var/obj/item/stack/material/rawhide/R = lye_hold(H, /obj/item/stack/material/rawhide, 2)
	B.attackby(R, H)
	lye_check(QDELETED(R) && lye_count(hairless) == 2, "raw hides lose their hair too")
	qdel(B)

/proc/lye_food_checks(mob/living/human/lye_probe/H)
	var/obj/item/weapon/reagent_containers/glass/bucket/B = lye_bucket(10, 40)
	var/list/foods = list(
		/obj/item/weapon/reagent_containers/food/snacks/grown/corn = /obj/item/weapon/reagent_containers/food/snacks/hominy,
		/obj/item/weapon/reagent_containers/food/snacks/grown/olives = /obj/item/weapon/reagent_containers/food/snacks/cured_olives,
		/obj/item/weapon/reagent_containers/food/snacks/driedfish = /obj/item/weapon/reagent_containers/food/snacks/lutefisk,
		/obj/item/weapon/reagent_containers/food/snacks/doughslice = /obj/item/weapon/reagent_containers/food/snacks/rawpretzel)
	for (var/path in foods)
		var/obj/item/weapon/reagent_containers/food/snacks/F = lye_hold(H, path)
		F.reagents.add_reagent("food_poisoning", 1)
		B.attackby(F, H)
		var/made = foods[path]
		var/obj/item/weapon/reagent_containers/food/snacks/M = locate(made) in H.loc
		lye_check(QDELETED(F) && M && M.reagents.get_reagent_amount("nutriment") >= 1, "[path] becomes [made]")
		lye_check(M && M.reagents.get_reagent_amount("food_poisoning") == 1, "[made] keeps the poison of its ingredient")
		qdel(M)
	lye_check(lye_near(B.reagents.get_reagent_amount("lye"), 8), "each food uses half a unit of lye")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/corn/C = lye_hold(H, /obj/item/weapon/reagent_containers/food/snacks/grown/corn)
	C.rotten = TRUE
	B.attackby(C, H)
	lye_check(!QDELETED(C) && !lye_count(/obj/item/weapon/reagent_containers/food/snacks/hominy), "rotten corn is refused")
	C.rotten = FALSE
	qdel(B)
	B = lye_bucket(2, 0)
	B.attackby(C, H)
	lye_check(B.reagents.get_reagent_amount("cornoil") > 0 || lye_count(/obj/item/weapon/soap) > 0, "corn in lye without water is still pressed for oil")
	qdel(B)
	var/datum/station_dish/D = station_dish_for("oven", new /obj/item/weapon/reagent_containers/food/snacks/rawpretzel(H.loc))
	lye_check(D && D.output == /obj/item/weapon/reagent_containers/food/snacks/cooked_dish/pretzel, "an oven bakes a raw pretzel")
	lye_count(/obj/item/weapon/reagent_containers/food/snacks/rawpretzel)

/proc/lye_paper_checks(mob/living/human/lye_probe/H)
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(locate(5, 4, 1))
	P.reagents.add_reagent("ash", 5)
	P.reagents.add_reagent("lye", 0.5)
	P.reagents.add_reagent("water", 10)
	var/obj/item/stack/material/rags/R = lye_hold(H, /obj/item/stack/material/rags, 4)
	H.knows = FALSE
	P.attackby(R, H)
	H.knows = TRUE
	lye_check(R.amount == 4 && !P.reagents.has_reagent("paper_fibre"), "paper needs its knowledge")
	P.attackby(R, H)
	lye_check(QDELETED(R) && P.reagents.get_reagent_amount("paper_fibre") == 16, "four rags give 16 fibre")
	var/obj/structure/oven/O = new(locate(8, 6, 1))
	O.finish_small_pot(P)
	lye_check(lye_near(P.reagents.get_reagent_amount("paper_pulp"), 12) && lye_near(P.reagents.get_reagent_amount("paper_fibre"), 4), "1.5 lye boils 12 fibre and leaves the rest")
	lye_check(lye_near(P.reagents.get_reagent_amount("lye"), 0) && lye_near(P.reagents.get_reagent_amount("water"), 4), "boiling uses the lye and 6 water")
	var/obj/item/stack/material/cloth/C = lye_hold(H, /obj/item/stack/material/cloth, 1)
	P.attackby(C, H)
	lye_check(lye_count(/obj/item/weapon/paper) == 5 && C.amount == 1, "cloth presses five sheets and is kept")
	P.attackby(C, H)
	lye_check(lye_count(/obj/item/weapon/paper) == 1 && !P.reagents.get_reagent_amount("paper_pulp"), "the last pulp gives one sheet")
	qdel(C)
	qdel(P)
	qdel(O)

/proc/lye_cloth_checks(mob/living/human/lye_probe/H)
	var/obj/item/weapon/reagent_containers/glass/bucket/B = lye_bucket(10, 60)
	var/list/bodies = tailoring_bodies()
	var/body = null
	for (var/id in bodies)
		if (tailoring_body_fits(id, "cloth") && tailoring_body_fits(id, "woolcloth"))
			body = id
			break
	lye_check(body, "a cloth and wool garment shape exists")
	var/obj/item/clothing/G = lye_hold(H, /obj/item/clothing/under/tailored)
	G.design_body = body
	G.design_fabric = "cloth"
	var/list/colors = tailoring_colors(body, null)
	for (var/i in 1 to colors.len)
		colors[i] = "#aa3322"
	G.design_colors = jointext(colors, "|")
	lye_check(B.lye_vat_apply(G, H, "indigo navy") && G.design_colors != jointext(colors, "|") && tailoring_design_valid(body, G.design_colors, G.design_pieces), "the vat dyes over red linen")
	lye_check(B.lye_vat_apply(G, H, "bleach") && G.design_colors == replacetext(jointext(colors, "|"), "#aa3322", "#ffffff"), "bleaching turns linen white")
	lye_check(lye_near(B.reagents.get_reagent_amount("lye"), 6) && lye_near(B.reagents.get_reagent_amount("water"), 40), "each garment uses 2 lye and 10 water")
	B.lye_vat_apply(G, H, "bleach")
	lye_check(lye_near(B.reagents.get_reagent_amount("lye"), 6), "white linen is not bleached again")
	lye_check(B.lye_vat_apply(G, H, "woad blue") && findtext(G.design_colors, "#3e5a86") == 1, "white linen takes the true blue")
	G.design_fabric = "woolcloth"
	lye_check(!B.lye_vat_apply(G, H, "bleach"), "wool is not bleached")
	lye_check(B.lye_vat_apply(G, H, "indigo navy"), "wool is dyed")
	G.design_fabric = "leather"
	lye_check(!B.lye_vat_apply(G, H, "indigo navy"), "leather is refused")
	G.design_fabric = "cloth"
	lye_check(!B.lye_vat_apply(G, H, "#123456"), "an unknown dye is refused")
	H.r_hand = B
	lye_check(G.hand_wash(H) == B && lye_near(B.reagents.get_reagent_amount("lye"), 1) && G.dirt_resist_left > 0, "a hand wash uses 1 lye")
	H.r_hand = null
	qdel(G)
	qdel(B)

/proc/lye_trough_checks(mob/living/human/lye_probe/H)
	var/obj/structure/converter/retting_trough/T = new(locate(4, 5, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/B = lye_bucket(12, 30)
	T.attackby(B, H)
	lye_check(T.lye_store == 10 && B.reagents.get_reagent_amount("lye") == 2, "the trough takes up to 10 lye")
	lye_check(B.reagents.get_reagent_amount("water") == 0, "the water in the same bucket goes in too")
	T.lye_store = 0.7
	T.filled = TRUE
	T.queue_retting_batch()
	var/before = T.soak_timer
	lye_check(T.quicken_with_lye() && lye_near(T.lye_store, 0.2) && T.soak_timer && T.soak_timer != before, "a batch uses half a unit and is queued again sooner")
	lye_check(!T.quicken_with_lye(), "too little lye leaves the soak alone")
	qdel(T)
	qdel(B)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/lye_probe
		map.ordinal_age = 3
		populate_material_list()
		initialize_chemical_reactions()
		var/mob/living/human/lye_probe/H = new(locate(4, 4, 1))
		lye_check(!world.port, "fixture has no listening port")
		lye_hide_checks(H)
		lye_food_checks(H)
		lye_paper_checks(H)
		lye_cloth_checks(H)
		lye_trough_checks(H)
	catch(var/exception/e)
		lye_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = lye_failures, "runtime_error" = lye_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
