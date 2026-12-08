// Native probe for the Green Revolution (code/modules/1713/green_revolution.dm):
// spraying a crop, herbicide on wild growth, the fertilizer sack, the
// chemistry, and the crop duster hopper refusing to spray on the ground.
// Full production sources with ordinary startup disabled; run with
//   python3 tests/ecology_spawning/run_linux.py . tests/green_revolution/probe.dm 300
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
/obj/map_metadata/green_probe/New()
	return
var/green_failures = 0
var/green_runtime_error = FALSE
/proc/green_check(condition, label)
	if (!condition)
		green_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	green_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/green_probe
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(20, 20, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		season = SEASON_SUMMER
		initialize_chemical_reactions()
		green_chemistry_checks()
		green_spray_checks()
		green_herbicide_checks()
		green_fertilizer_checks()
		green_closed_container_checks()
		green_hopper_checks()
	catch(var/exception/e)
		green_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = green_failures, "runtime_error" = green_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/green_crop(x, y)
	var/turf/T = locate(x, y, 1)
	var/obj/structure/farming/plant/P = new /obj/structure/farming/plant/wheat(T)
	P.stage = P.readyStageMin
	return P

/proc/green_chemistry_checks()
	var/obj/item/weapon/reagent_containers/glass/beaker/large/B = new(locate(1, 1, 1))
	B.reagents.add_reagent("ammonia", 10)
	B.reagents.add_reagent("nitric_acid", 10)
	B.reagents.process_reactions()
	green_check(B.reagents.get_reagent_amount("synthetic_fertilizer") == 20, "ammonia and nitric acid make synthetic fertilizer")
	B.reagents.clear_reagents()
	B.reagents.add_reagent("benzene", 5)
	B.reagents.add_reagent("chlorine", 10)
	B.reagents.add_reagent("ethanol", 5)
	B.reagents.process_reactions()
	green_check(B.reagents.get_reagent_amount("pesticide") == 10, "benzene, chlorine and ethanol make pesticide")
	B.reagents.clear_reagents()
	B.reagents.add_reagent("benzene", 5)
	B.reagents.add_reagent("chlorine", 5)
	B.reagents.add_reagent("ethanoic_acid", 5)
	B.reagents.process_reactions()
	green_check(B.reagents.get_reagent_amount("herbicide") == 10, "benzene, chlorine and acetic acid make herbicide")
	qdel(B)

/proc/green_spray_checks()
	// A jug protects the one crop it is used on.
	var/obj/structure/farming/plant/P = green_crop(5, 5)
	var/obj/item/weapon/reagent_containers/glass/farm_chemical/pesticide/J = new(locate(1, 1, 1))
	J.reagents.add_reagent("pesticide", 10)
	var/used = J.treat_area(get_turf(P))
	green_check(P.pest_proof && used == 2 && J.reagents.get_reagent_amount("pesticide") == 8, "a pesticide jug protects the crop it is used on")
	green_check(!J.treat_area(get_turf(P)), "a protected crop takes no second dose")
	var/obj/structure/mouse_nest/N = new /obj/structure/mouse_nest/burrow(locate(5, 3, 1))
	var/found = FALSE
	for (var/list/entry in N.forage_scan())
		if (entry[1] == P)
			found = TRUE
	green_check(!found, "mice do not count a sprayed ripe crop as food")
	green_check(!P.rodent_strip_harvest() && P.readyHarvest(), "mice cannot strip a sprayed crop")
	var/obj/structure/farming/plant/U = green_crop(15, 15)
	found = FALSE
	for (var/list/entry in N.forage_scan())
		if (entry[1] == U)
			found = TRUE
	green_check(!found || U.rodent_strip_harvest(), "an unsprayed ripe crop is still fair game")
	qdel(N)
	// The knapsack sprayer covers the crop tile and the crops around it.
	var/list/crops = list()
	for (var/x in 9 to 11)
		for (var/y in 9 to 11)
			crops += green_crop(x, y)
	var/obj/structure/farming/plant/far = green_crop(13, 10)
	var/obj/item/weapon/reagent_containers/glass/farm_chemical/sprayer/S = new(locate(1, 1, 1))
	S.reagents.add_reagent("pesticide", 60)
	used = S.treat_area(locate(10, 10, 1))
	var/all = TRUE
	for (var/obj/structure/farming/plant/C in crops)
		if (!C.pest_proof)
			all = FALSE
	green_check(all && used == 18 && S.reagents.get_reagent_amount("pesticide") == 42, "the sprayer protects the crop tile and the eight around it")
	green_check(!far.pest_proof, "the sprayer does not reach two tiles off")
	var/obj/structure/farming/plant/W = green_crop(13, 13)
	W.make_wild()
	green_check(!W.pesticide_treat(), "wild plants are not sprayed")

/proc/green_herbicide_checks()
	var/turf/T = locate(3, 15, 1)
	var/obj/structure/wild/tallgrass/G = new(T)
	var/obj/structure/wild/smallbush/B = new(T)
	var/obj/structure/farming/plant/wildcrop = new /obj/structure/farming/plant/wheat(T)
	wildcrop.make_wild()
	var/turf/T2 = locate(4, 15, 1)
	var/obj/structure/farming/plant/sown = green_crop(4, 15)
	var/obj/item/weapon/reagent_containers/glass/farm_chemical/herbicide/H = new(locate(1, 1, 1))
	H.reagents.add_reagent("herbicide", 10)
	var/used = H.treat_area(T)
	green_check(QDELETED(G) && QDELETED(B) && QDELETED(wildcrop) && used == 2, "herbicide kills the grass, bush and wild crop on a tile")
	green_check(!H.treat_area(T2) && !QDELETED(sown), "herbicide spares a sown crop")
	green_check(H.reagents.get_reagent_amount("herbicide") == 8, "herbicide is spent only where it killed something")

/proc/green_fertilizer_checks()
	var/turf/centre = locate(10, 3, 1)
	for (var/turf/T in range(1, centre))
		T.ChangeTurf(/turf/floor/dirt/ploughed, FALSE, FALSE)
	for (var/turf/floor/dirt/D in range(1, centre))
		D.soil_nutrition = 20
	var/obj/item/weapon/reagent_containers/glass/fertilizer_sack/F = new(locate(1, 1, 1))
	green_check(!F.spread(centre), "an empty sack spreads nothing")
	F.reagents.add_reagent("synthetic_fertilizer", 20)
	var/fed = F.spread(centre)
	var/turf/floor/dirt/C = centre
	green_check(fed == 9 && C.soil_nutrition == 120 && F.reagents.get_reagent_amount("synthetic_fertilizer") == 10, "a dose feeds the 3x3 plot by 100 each")
	var/obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer/compost = new(locate(1, 1, 1))
	green_check(100 > compost.fertilizer_value, "synthetic fertilizer is stronger than compost ([compost.fertilizer_value])")
	F.spread(centre)
	green_check(C.soil_nutrition == C.max_soil_nutrition, "the soil is capped at its maximum")
	green_check(!F.spread(centre) && F.reagents.get_reagent_amount("synthetic_fertilizer") == 0, "a rich plot takes no more")
	qdel(compost)

/proc/green_hopper_checks()
	var/obj/item/crop_duster_hopper/H = new(locate(1, 1, 1))
	green_check(is_aircraft_store(H), "the hopper is an aircraft store")
	var/obj/item/weapon/reagent_containers/glass/beaker/large/B = new(locate(1, 1, 1))
	B.reagents.add_reagent("pesticide", 30)
	B.reagents.add_reagent("water", 30)
	H.attackby(B, null)
	green_check(H.reagents.get_reagent_amount("pesticide") == 30 && !H.reagents.has_reagent("water") && B.reagents.get_reagent_amount("water") == 30, "the hopper takes pesticide and leaves water behind")
	var/obj/structure/vehicleparts/axis/aircraft/A = new(locate(18, 18, 1))
	A.flight_state = AIRCRAFT_GROUND
	var/why = A.crop_dust_refusal(list(H))
	green_check(why == "Spray crops from the air, not the ground.", "the hopper refuses to spray on the ground ([why])")
	A.flight_state = AIRCRAFT_CRUISE
	why = A.crop_dust_refusal(list(H))
	green_check(why == "Too high to spray: descend to low flight first.", "the hopper refuses to spray at cruise height ([why])")
	A.flight_state = AIRCRAFT_GROUND
	green_check(A.crop_dust_refusal(list()) == "There is no crop duster hopper under her.", "no hopper, no spraying")
	var/obj/item/crop_duster_hopper/E = new(locate(1, 1, 1))
	green_check(A.crop_dust_refusal(list(E)) == "The hoppers are empty: fill them with pesticide or fertilizer.", "an empty hopper refuses")
	green_check(A.spray_crops(null) && !H.spraying, "spray_crops on the ground opens nothing")
	// A pass treats crops and feeds ploughed soil.
	var/obj/structure/farming/plant/P = green_crop(16, 5)
	green_check(H.dust_tile(get_turf(P)) && P.pest_proof && H.reagents.get_reagent_amount("pesticide") == 28, "the hopper protects a crop it passes over")
	var/turf/floor/dirt/D = locate(16, 7, 1)
	D.ChangeTurf(/turf/floor/dirt/ploughed, FALSE, FALSE)
	D = locate(16, 7, 1)
	D.soil_nutrition = 0
	H.reagents.add_reagent("synthetic_fertilizer", 10)
	green_check(H.dust_tile(D) && D.soil_nutrition == 50, "the hopper feeds ploughed soil it passes over")
	var/turf/grass = locate(17, 7, 1)
	green_check(!H.dust_tile(grass), "it spends nothing on bare grass")

/mob/living/human/green_container_fixture/New()
	return

/mob/living/human/green_container_fixture/update_icons()
	return

/proc/green_closed_container_checks()
	var/mob/living/human/green_container_fixture/H = new(locate(15, 15, 1))
	H.a_intent = I_HELP
	var/obj/structure/farming/plant/P = green_crop(16, 15)
	var/obj/item/weapon/reagent_containers/glass/farm_chemical/pesticide/J = new
	J.reagents.add_reagent("pesticide", 8)
	green_check(H.put_in_active_hand(J), "farmer holds the treatment jug")
	J.attack_self(H)
	J.attack_obj(P, H, 0, 0)
	green_check(!J.is_open_container() && !P.pest_proof && J.reagents.get_reagent_amount("pesticide") == 8, "a capped jug neither treats a plant nor spends its contents")
	var/obj/structure/farming/plant/other = green_crop(15, 16)
	J.attack_self(H)
	spawn(3)
		J.attack_self(H)
	J.attack_obj(other, H, 0, 0)
	green_check(!J.is_open_container() && !other.pest_proof && J.reagents.get_reagent_amount("pesticide") == 8, "closing the lid while aiming cancels the treatment")
	var/obj/structure/farming/plant/control = green_crop(15, 14)
	var/spray_before = J.reagents.get_reagent_amount("pesticide")
	J.attack_self(H)
	J.attack_obj(control, H, 0, 0)
	green_check(J.is_open_container() && control.pest_proof && J.reagents.get_reagent_amount("pesticide") == spray_before - 2, "reopening the jug lets the farmer treat a crop once")
	H.drop_from_inventory(J)
	var/turf/soil = locate(14, 15, 1)
	soil.ChangeTurf(/turf/floor/dirt/ploughed, FALSE, FALSE)
	var/turf/floor/dirt/D = locate(14, 15, 1)
	D.soil_nutrition = 20
	var/obj/item/weapon/reagent_containers/glass/fertilizer_sack/S = new
	S.reagents.add_reagent("synthetic_fertilizer", 20)
	green_check(H.put_in_active_hand(S), "farmer holds the fertilizer sack")
	S.attack_self(H)
	S.attack_turf(D, H, 0, 0)
	green_check(!S.is_open_container() && D.soil_nutrition == 20 && S.reagents.get_reagent_amount("synthetic_fertilizer") == 20, "a closed sack neither feeds soil nor spends fertilizer")
	D.soil_nutrition = 20
	var/fertilizer_before = S.reagents.get_reagent_amount("synthetic_fertilizer")
	S.attack_self(H)
	spawn(3)
		S.attack_self(H)
	S.attack_turf(D, H, 0, 0)
	green_check(!S.is_open_container() && D.soil_nutrition == 20 && S.reagents.get_reagent_amount("synthetic_fertilizer") == fertilizer_before, "closing the sack during work cancels spreading")
	D.soil_nutrition = 20
	fertilizer_before = S.reagents.get_reagent_amount("synthetic_fertilizer")
	S.attack_self(H)
	S.attack_turf(D, H, 0, 0)
	green_check(S.is_open_container() && D.soil_nutrition == 120 && S.reagents.get_reagent_amount("synthetic_fertilizer") == fertilizer_before - 10, "an open sack feeds the plot at the normal rate")
