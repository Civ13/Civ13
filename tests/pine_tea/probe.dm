// Native pine bark tea probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/pine_tea.dm.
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
/obj/map_metadata/pine_tea_probe/New()
	map = src
/mob/living/human/pine_tea_probe/New()
	icon_update = FALSE // no species: skip body overlays when held items change
	return
/obj/structure/wild/tree/live_tree/pine/pine_strip_wait(mob/living/human/H)
	return TRUE
var/pine_tea_failures = 0
var/pine_tea_runtime_error = FALSE
/proc/pine_tea_check(condition, label)
	if (!condition)
		pine_tea_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pine_tea_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/pine_tea_probe
		initialize_chemical_reactions()
		season = "WINTER"
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		pine_tea_strip_checks()
		pine_tea_pickup_checks()
		pine_tea_vessel_checks()
		pine_tea_brew_checks()
		pine_tea_drink_checks()
	catch(var/exception/e)
		pine_tea_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pine_tea_failures, "runtime_error" = pine_tea_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pine_tea_strip_checks()
	var/obj/structure/wild/tree/live_tree/pine/snow/P = new(locate(5, 5, 1))
	var/mob/living/human/pine_tea_probe/H = new(locate(5, 4, 1))
	var/obj/item/weapon/material/kitchen/utensil/knife/K = new(locate(5, 4, 1))
	H.put_in_active_hand(K)
	pine_tea_check(H.get_active_hand() == K, "the stripper holds a knife")
	H.a_intent = I_HARM
	pine_tea_check(!pine_strip_attackby(P, K, H), "harm intent keeps the knife's chopping")
	H.a_intent = I_HELP
	var/obj/item/weapon/reagent_containers/glass/small_pot/R = new(locate(5, 4, 1))
	pine_tea_check(!pine_strip_attackby(P, R, H), "only a knife strips a pine")
	qdel(R)
	pine_tea_check(pine_strip_attackby(P, K, H), "a knife strips a pine in winter")
	var/total = 0
	for (var/obj/item/stack/pine_needles/N in H.contents + locate(5, 4, 1).contents)
		total += N.amount
	pine_tea_check(total == 2, "one stripping gives two handfuls")
	pine_tea_check(pine_strip_attackby(P, K, H) && P.pine_stripped_recently(), "a stripped pine must rest")
	var/again = 0
	for (var/obj/item/stack/pine_needles/N in H.contents + locate(5, 4, 1).contents)
		again += N.amount
	pine_tea_check(again == total, "a resting pine gives nothing more")
	P.pine_stripped_at = world.time - 6001
	pine_tea_check(!P.pine_stripped_recently(), "the pine can be stripped again after ten minutes")
	var/obj/structure/wild/tree/live_tree/B = new(locate(7, 5, 1))
	pine_tea_check(!pine_strip_attackby(B, K, H), "broadleaf trees give no pine needles")
	P.radiation = 20
	pine_tea_check(!P.pine_strippable(), "a dead pine gives nothing")
	for (var/obj/item/I in H.contents + locate(5, 4, 1).contents)
		qdel(I)
	qdel(P)
	qdel(B)
	qdel(H)

/proc/pine_tea_vessel_checks()
	var/mob/living/human/pine_tea_probe/H = new(locate(9, 9, 1))
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(locate(9, 9, 1))
	var/obj/item/stack/pine_needles/N = new(locate(9, 9, 1), 2)
	pine_tea_check(N.put_in_vessel(H, P) && N.amount == 1 && P.reagents.get_reagent_amount("pine_needles") == 2, "a handful puts 2 units of needles in a pot")
	P.reagents.add_reagent("water", P.reagents.get_free_space())
	pine_tea_check(!N.put_in_vessel(H, P) && N.amount == 1, "a full pot takes no needles")
	qdel(P)
	qdel(N)
	qdel(H)

/proc/pine_tea_brew_checks()
	var/obj/item/weapon/reagent_containers/glass/small_pot/P = new(locate(11, 11, 1))
	P.reagents.add_reagent("pine_needles", 2)
	P.reagents.add_reagent("water", 12)
	var/made = P.reagents.brew_pine_tea()
	pine_tea_check(made == 10 && P.reagents.get_reagent_amount("pine_tea") == 10 && P.reagents.get_reagent_amount("water") == 4 && !P.reagents.get_reagent_amount("pine_needles"), "2 needles and 8 water brew 10 tea, extra water stays")
	P.reagents.clear_reagents()
	P.reagents.add_reagent("pine_needles", 2)
	P.reagents.add_reagent("water", 4)
	P.reagents.brew_pine_tea()
	pine_tea_check(P.reagents.get_reagent_amount("pine_tea") == 5 && P.reagents.get_reagent_amount("pine_needles") == 1, "too little water leaves needles")
	P.reagents.clear_reagents()
	P.reagents.add_reagent("pine_needles", 2)
	pine_tea_check(!P.reagents.brew_pine_tea(), "no water, no tea")
	qdel(P)
	var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood/M = new(locate(11, 11, 1))
	M.reagents.add_reagent("water", 8)
	M.reagents.add_reagent("pine_needles", 2)
	pine_tea_check(islist(M.stone_boil_mixture()), "a wooden mug of water and needles can be stone-boiled")
	pine_tea_check(M.reagents.brew_pine_tea() == 10, "the mug brews pine bark tea")
	qdel(M)

/proc/pine_tea_drink_checks()
	var/mob/living/human/pine_tea_probe/H = new(locate(13, 13, 1))
	H.diet_ensure()
	H.diet_reserves["vitamins"] = 5
	var/obj/item/weapon/reagent_containers/glass/beaker/B = new(locate(13, 13, 1))
	B.reagents.add_reagent("pine_tea", 30)
	var/datum/reagent/drink/pine_tea/T
	for (var/datum/reagent/R in B.reagents.reagent_list)
		if (R.id == "pine_tea")
			T = R
	T.affect_ingest(H, null, 10)
	pine_tea_check(H.diet_reserves["vitamins"] == 20, "10 units of tea restore 15 vitamins")
	T.affect_ingest(H, null, 100)
	pine_tea_check(H.diet_reserves["vitamins"] == 50, "tea stops at just past adequate")
	H.diet_reserves["vitamins"] = 120
	T.affect_ingest(H, null, 10)
	pine_tea_check(H.diet_reserves["vitamins"] == 120, "tea never takes vitamins away")
	H.scurvy = 4000
	pine_tea_check(H.has_scurvy() && handbook_scurvy_lines(null, H).len >= 2, "the handbook names scurvy and its care")
	H.scurvy = 0
	pine_tea_check(!handbook_scurvy_lines(null, H).len, "no scurvy, no handbook line")
	qdel(B)
	qdel(H)

/proc/pine_tea_pickup_checks()
	var/turf/site = locate(18, 6, 1)
	var/obj/structure/wild/tree/live_tree/pine/snow/P = new(locate(18, 7, 1))
	var/mob/living/human/pine_tea_probe/H = new(site)
	var/obj/item/stack/pine_needles/loose = new(site, 9)
	pine_strip_by(P, H) // the bare-hand Strip Needles and Bark verb
	pine_tea_check(P.pine_stripped_recently(), "the player strips a pine by hand beside a loose needle pile")
	var/obj/item/stack/pine_needles/held = locate() in H
	pine_tea_check(held && held.amount == 2 && held != loose, "the two newly gathered handfuls go to a hand")
	pine_tea_check(loose.loc == site && loose.amount == 9, "the existing floor pile is not changed by handing over the harvest")
