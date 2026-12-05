// Native probe for waste contact through real inventory hand placement.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/hygiene_work/waste_contact_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 3
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/hygiene_probe/New()
	return
var/hw_failures = 0
var/hw_runtime_error = FALSE
/proc/hw_check(condition, label)
	if (!condition)
		hw_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	hw_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		map = new /obj/map_metadata/hygiene_probe
		hw_checks()
	catch(var/exception/e)
		hw_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = hw_failures, "runtime_error" = hw_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/mob/living/human/hw_tester
	var/glove_redraws = 0

/mob/living/human/hw_tester/New()
	return

/mob/living/human/hw_tester/adaptStat(statname, multiplier = 1, variety_key = null)
	if (statname == "farming")
		soil(1)

/mob/living/human/hw_tester/update_icons()
	return
/mob/living/human/hw_tester/update_inv_gloves(update_icons = TRUE)
	glove_redraws++
/mob/living/human/hw_tester/update_inv_shoes(update_icons = TRUE)
	return

/mob/living/human/hw_tester/update_inv_r_hand()
	return

/mob/living/human/hw_tester/update_inv_l_hand()
	return

/proc/hw_checks()
	var/turf/T = locate(2, 2, 1)
	var/mob/living/human/hw_tester/H = new(T)
	H.species = new /datum/species/human
	H.hygiene = HYGIENE_LEVEL_CLEAN
	var/obj/item/organ/external/hand/right/hand = new
	H.organs = list(hand)
	H.organs_by_name = list("r_hand" = hand)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/P = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/animal/M = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/night_soil/N = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer/F = new(T)
	hw_check(H.put_in_r_hand(F) && !H.dirty_hands, "processed fertilizer leaves bare hands clean")
	hw_check(!H.put_in_r_hand(P) && !H.dirty_hands && P.loc == T, "a failed pickup does not dirty a full hand")
	hw_check(H.put_in_l_hand(P) && H.dirty_hands == DIRTY_HANDS_WASTE && H.part_dirt_status(hand) == "dirty", "raw waste soils bare hands and self-examine reports it")
	H.wash_hands()
	hw_check(!H.dirty_hands, "washing clears bare-hand waste")
	H.r_hand = null
	H.l_hand = null
	var/obj/item/clothing/gloves/G = new(H)
	H.gloves = G
	hw_check(H.put_in_r_hand(M) && G.waste_soiled && !H.dirty_hands && findtext(H.part_dirt_status(hand), "soiled with waste"), "manure dirties worn gloves without dirtying skin")
	H.clean_blood()
	hw_check(!G.waste_soiled, "washing while wearing gloves clears waste")
	H.r_hand = null
	hw_check(H.put_in_r_hand(N) && G.waste_soiled, "night soil also dirties gloves")
	H.gloves = null
	G.hand_wash(null)
	hw_check(!G.waste_soiled, "laundering removed gloves clears waste")
