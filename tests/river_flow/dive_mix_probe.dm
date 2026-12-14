// Native probe for diver gas mixes: nitrox, helitrox, narcosis, oxygen fits,
// the helium deep stop and the gas blending panel (ships/dive_gas_mixes.dm,
// ships/scuba.dm, multiz/storey_sea_diving.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/river_flow/dive_mix_probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 20
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/dive_mix_probe
	building_levels = TRUE
/obj/map_metadata/dive_mix_probe/New()
	return
/mob/living/human/dive_mix_probe/update_icons()
	return
/mob/living/human/dive_mix_probe/update_hair(update_icons = 1)
	return
/mob/living/human/dive_mix_probe/update_inv_head(update_icons = 1)
	return
/mob/living/human/dive_mix_probe/handle_hud_list()
	return
/mob/living/human/dive_mix_probe/update_inv_wear_mask(update_icons = 1)
	return
/mob/living/human/dive_mix_probe/update_inv_wear_suit(update_icons = 1)
	return
/mob/living/human/dive_mix_probe/update_inv_back(update_icons = 1)
	return
/mob/living/human/dive_mix_probe/New()
	species = new /datum/species/human
	return
/obj/covers/dive_mix_probe_raft
	name = "probe raft"
var/mix_failures = 0
var/mix_runtime_error = FALSE
/proc/mix_check(condition, label)
	if (!condition)
		mix_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	mix_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/dive_mix_probe
		mix_checks()
	catch(var/exception/e)
		mix_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = mix_failures, "runtime_error" = mix_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mix_put(mob/living/human/H, turf/T, storey = 0)
	if (H.loft_floor)
		H.loft_leave(null, "moved")
	H.loc = T
	if (!storey)
		return null
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, storey)
	if (W)
		H.loft_board(W)
	return W

/proc/mix_checks()
	// Land x 1-3, shallows x 4, the sea from x 5 down the water storeys; open air above.
	for (var/turf/T in world)
		if (T.z == 2)
			T.ChangeTurf(/turf/sky/building, FALSE, FALSE)
		else if (T.x <= 3)
			T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
		else if (T.x == 4)
			T.ChangeTurf(/turf/floor/beach/water/shallowsaltwater, FALSE, FALSE)
		else
			T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/turf/far_top = locate(35, 10, 1)
	mix_check(sea_storey_is_water(far_top, -13) && sea_zone_for_storey(-13) == SEA_ZONE_DEEP && sea_zone_for_storey(-5) == SEA_ZONE_OPEN, "the fixture has open water and the deep down the storeys ([sea_seabed_storey(far_top)])")

	map.nomads = TRUE
	var/mob/living/human/dive_mix_probe/H = new(locate(2, 10, 1))
	agent_characters[H] = new /datum/agent_character
	H.stats["swimming"] = list(100, 100)
	var/obj/item/clothing/mask/dive_mask/mask = new
	var/obj/item/pressure_tank/scuba/scuba_set = new
	H.wear_mask = mask
	H.back = scuba_set

	// Tanks and their mix.
	mix_check(scuba_set.gas_mix == DIVE_MIX_AIR && scuba_set.name == "scuba set", "a new scuba set holds air")
	mix_check(H.free_dive_zone_limit() == SEA_ZONE_OPEN, "scuba on air reaches open water")
	scuba_set.set_gas_mix(DIVE_MIX_HELITROX)
	mix_check(scuba_set.name == "scuba set (helitrox)" && scuba_set.icon_state == "scuba_set_helitrox" && scuba_set.item_state == "scuba_set", "a helitrox set is named and banded but worn the same ([scuba_set.name] [scuba_set.icon_state])")
	mix_check(H.free_dive_zone_limit() == SEA_ZONE_DEEP && isnull(H.sea_storey_dive_refusal(far_top, -13)), "scuba on helitrox reaches the deep")
	var/obj/item/pressure_tank/air_hose/hose = new
	hose.set_gas_mix(DIVE_MIX_NITROX)
	mix_check(hose.gas_mix == DIVE_MIX_AIR, "an air hose never takes a mix")
	scuba_set.air_seconds = 900
	scuba_set.refill(scuba_set.refill_need())
	mix_check(scuba_set.gas_mix == DIVE_MIX_AIR && scuba_set.name == "scuba set" && scuba_set.air_seconds == 1800, "topping a mixed set up with plain air turns it back to air")

	// Nitrox loads half the nitrogen in open water.
	scuba_set.set_gas_mix(DIVE_MIX_NITROX)
	mix_put(H, far_top, -5)
	H.free_diving = TRUE
	H.swim_breath = -1
	for (var/i = 1, i <= 60, i++)
		H.handle_drowning()
	mix_check(H.free_diving && H.nitrogen_load == 45 && !H.helium_load, "a minute in open water on nitrox: 45 nitrogen, half of air's ([H.nitrogen_load] [H.helium_load])")
	mix_check(H.free_dive_surface(TRUE) && !H.bends, "45 nitrogen surfaces without the bends")
	H.adjustOxyLoss(-200)

	// Helitrox in the deep: helium and a little nitrogen, no narcosis.
	scuba_set.set_gas_mix(DIVE_MIX_HELITROX)
	scuba_set.air_seconds = 1800
	mix_put(H, far_top, -13)
	H.free_diving = TRUE
	H.swim_breath = -1
	H.slurring = 0
	for (var/i = 1, i <= 40, i++)
		H.handle_drowning()
		H.sea_storey_exposure_step()
	mix_check(H.free_diving && H.helium_load == 60 && H.nitrogen_load == 40 && !H.getOxyLoss(), "forty seconds in the deep on helitrox: 60 helium and 40 nitrogen ([H.helium_load] [H.nitrogen_load] [H.getOxyLoss()])")
	mix_check(!H.slurring, "helitrox keeps the head clear in the deep")
	// Open water lets the helium go (the deep stop) while nitrogen still builds.
	mix_put(H, far_top, -5)
	for (var/i = 1, i <= 20, i++)
		H.handle_drowning()
	mix_check(H.helium_load == 30 && H.nitrogen_load == 60, "twenty seconds in open water release 30 helium and add 20 nitrogen ([H.helium_load] [H.nitrogen_load])")
	// Surfacing with both loads above safe gives the bends from each.
	H.helium_load = 50
	H.nitrogen_load = 70
	mix_check(H.free_dive_surface(TRUE) && H.bends == 30 && !H.helium_load && !H.nitrogen_load, "surfacing with 50 helium and 70 nitrogen gives bends of 30 ([H.bends])")
	H.bends = 0
	H.stat = CONSCIOUS
	H.health = H.maxHealth
	H.adjustOxyLoss(-200)

	// Air in the deep (a hard dive suit, say) brings narcosis.
	scuba_set.set_gas_mix(DIVE_MIX_AIR)
	mix_put(H, far_top, -13)
	H.free_diving = TRUE
	H.slurring = 0
	for (var/i = 1, i <= 200 && !H.slurring, i++)
		H.dive_gas_step(SEA_ZONE_DEEP)
	mix_check(H.slurring > 0, "breathing air in the deep slurs the diver")
	H.slurring = 0
	for (var/i = 1, i <= 100, i++)
		H.dive_gas_step(SEA_ZONE_OPEN)
	mix_check(!H.slurring, "no narcosis in open water")
	// Nitrox in the deep can bring an oxygen fit.
	scuba_set.set_gas_mix(DIVE_MIX_NITROX)
	H.adjustOxyLoss(-200)
	for (var/i = 1, i <= 400 && !H.getOxyLoss(), i++)
		H.dive_gas_step(SEA_ZONE_DEEP)
		H.SetWeakened(0)
		H.stat = CONSCIOUS
	mix_check(H.getOxyLoss() >= 15, "nitrox in the deep brings an oxygen fit ([H.getOxyLoss()])")
	H.adjustOxyLoss(-200)
	// The atmospheric diving suit: rated for the abyss, one atmosphere inside.
	var/obj/item/clothing/suit/pressure_suit/diving/atmospheric/ads = new
	var/obj/item/clothing/head/pressure_helmet/diving/atmospheric/dome = new
	var/obj/item/pressure_tank/diving/bottle = new
	mix_check(ads.depth_rating == SEA_ZONE_ABYSS && ads.one_atmosphere && ads.has_heater && ads.heater_charge == 7200, "the atmospheric suit is rated for the abyss with a charged heater")
	H.wear_mask = null
	H.wear_suit = ads
	H.head = dome
	H.back = bottle
	mix_check(H.pressure_suit_sealed() && H.seabed_diving_rating() == SEA_ZONE_ABYSS && !H.scuba_ready(), "sealed in it, the diver is rated for the abyss")
	H.slurring = 0
	for (var/i = 1, i <= 200, i++)
		H.dive_gas_step(SEA_ZONE_ABYSS)
	mix_check(!H.slurring && !H.getOxyLoss(), "plain air at one atmosphere brings no narcosis in the abyss")
	var/obj/item/clothing/suit/pressure_suit/diving/hard/hard = new
	H.wear_suit = hard
	for (var/i = 1, i <= 200 && !H.slurring, i++)
		H.dive_gas_step(SEA_ZONE_DEEP)
	mix_check(H.slurring > 0, "a hard dive suit on air in the deep does bring narcosis")
	H.wear_suit = null
	H.head = null
	H.back = scuba_set
	H.wear_mask = mask
	H.slurring = 0
	H.adjustOxyLoss(-200)
	H.nitrogen_load = 0
	H.helium_load = 0
	H.free_diving = FALSE
	mix_put(H, locate(2, 10, 1))

	// The gas blending panel.
	var/obj/structure/gas_blending_panel/P = new(locate(2, 11, 1))
	var/obj/item/weapon/reagent_containers/gas_vessel/cylinder/oxy = new
	oxy.reagents.add_reagent("oxygen", 100)
	var/obj/item/weapon/reagent_containers/gas_vessel/cylinder/he = new
	he.reagents.add_reagent("helium", 100)
	var/obj/item/weapon/reagent_containers/gas_vessel/cylinder/hydrogen = new
	hydrogen.reagents.add_reagent("hydrogen", 50)
	P.attackby(hydrogen, H)
	mix_check(!P.reagents.get_reagent_amount("hydrogen") && hydrogen.reagents.get_reagent_amount("hydrogen") == 50, "the panel refuses hydrogen")
	P.attackby(oxy, H)
	P.attackby(he, H)
	mix_check(P.reagents.get_reagent_amount("oxygen") == 100 && P.reagents.get_reagent_amount("helium") == 100, "oxygen and helium empty into the panel")
	mix_check(P.mix == DIVE_MIX_NITROX, "a new panel is set to nitrox")
	P.attack_hand(H)
	mix_check(P.mix == DIVE_MIX_HELITROX, "an empty hand turns it to helitrox")
	P.attack_hand(H)
	mix_check(P.mix == DIVE_MIX_HELIOX, "then to heliox")
	P.attack_hand(H)
	mix_check(P.mix == DIVE_MIX_AIR, "and on round to air")
	var/list/nitrox_cost = P.mix_cost(DIVE_MIX_NITROX)
	var/list/helitrox_cost = P.mix_cost(DIVE_MIX_HELITROX)
	mix_check(nitrox_cost[1] == 20 && !nitrox_cost[2] && !helitrox_cost[1] && helitrox_cost[2] == 40, "a full tank costs 20 oxygen for nitrox or 40 helium for helitrox")
	P.mix = DIVE_MIX_NITROX
	var/obj/item/pressure_tank/suit_tank = new
	mix_check(!P.fill(suit_tank, H), "a space suit tank does not fit the panel")
	mix_check(!P.fill(scuba_set, H) && scuba_set.gas_mix == DIVE_MIX_NITROX, "without power the panel fills nothing")

	// Heliox (saturation_diving.dm): helium and no nitrogen for a scuba diver who is not saturated.
	var/list/heliox_cost = P.mix_cost(DIVE_MIX_HELIOX)
	mix_check(heliox_cost[1] == 5 && heliox_cost[2] == 60, "a full heliox fill costs 5 oxygen and 60 helium")
	scuba_set.set_gas_mix(DIVE_MIX_HELIOX)
	scuba_set.air_seconds = 1800
	mix_check(scuba_set.name == "scuba set (heliox)" && H.free_dive_zone_limit() == SEA_ZONE_DEEP, "a heliox set takes scuba to the deep")
	mix_put(H, far_top, -13)
	H.free_diving = TRUE
	H.swim_breath = -1
	for (var/i = 1, i <= 10, i++)
		H.handle_drowning()
	mix_check(H.helium_load == 20 && !H.nitrogen_load, "ten seconds in the deep on heliox: 20 helium and no nitrogen ([H.helium_load] [H.nitrogen_load])")
	mix_check(H.speech_gas_verb("says") in list("squeaks", "chirps"), "heliox makes the voice squeak")
	// Saturated: no loads, any sealed suit holds at their depth.
	H.helium_load = 0
	H.saturation_zone = SEA_ZONE_ABYSS
	for (var/i = 1, i <= 10, i++)
		H.handle_drowning()
	mix_check(!H.helium_load && !H.nitrogen_load && H.saturation_zone == SEA_ZONE_ABYSS, "a saturated diver in the sea builds no loads and stays saturated")
	var/obj/item/clothing/suit/pressure_suit/diving/dress = new
	var/obj/item/clothing/head/pressure_helmet/diving/brass = new
	var/obj/item/pressure_tank/diving/sat_bottle = new
	H.wear_mask = null
	H.wear_suit = dress
	H.head = brass
	H.back = sat_bottle
	mix_check(H.seabed_diving_rating() == SEA_ZONE_ABYSS, "saturated at the abyss, a diving dress holds there")
	H.saturation_zone = 0
	mix_check(H.seabed_diving_rating() == SEA_ZONE_SHELF, "out of saturation it is back to the shelf")
	mix_check(H.speech_gas_verb("says") == "says", "plain air leaves the voice alone")
	// Coming up out of saturation anywhere but at depth blows the diver apart.
	H.saturation_zone = SEA_ZONE_DEEP
	H.free_diving = FALSE
	mix_put(H, locate(2, 10, 1))
	H.bends = 0
	H.handle_drowning()
	mix_check(!H.saturation_zone && H.bends >= 195, "a saturated diver on dry land gets the bends at once ([H.bends])")
	H.bends = 0
	H.stat = CONSCIOUS
	// The chamber only works in a base on the seabed.
	var/obj/structure/saturation_chamber/C = new(locate(2, 12, 1))
	mix_check(!C.depth_zone() && !C.press_down(H) && !H.saturation_zone, "a saturation chamber on land presses nobody down")
	he = new
	he.reagents.add_reagent("helium", 50)
	C.attackby(he, H)
	mix_check(C.reagents.get_reagent_amount("helium") == 50, "helium empties into the chamber")
	mix_check(saturation_decompress_time(SEA_ZONE_DEEP) == 1200 && saturation_decompress_time(SEA_ZONE_ABYSS) == 2400, "decompression takes two minutes from the deep and four from the abyss")

	// The recompression chamber (recompression.dm) needs power and cures the bends.
	var/obj/structure/recompression_chamber/R = new(locate(3, 12, 1))
	H.bends = 50
	mix_check(!R.treat(H, H) && H.bends == 50, "an unpowered recompression chamber treats nobody")
	mix_check(recompression_time(40) == 200 && recompression_time(200) == 1000, "treatment takes 20 seconds at least, half a second a point of bends")
	H.saturation_zone = SEA_ZONE_DEEP
	mix_check(!R.treat(H, H), "it will not take a saturated diver")
	H.saturation_zone = 0
	H.bends = 0
	// The dive computer.
	H.back = scuba_set
	scuba_set.set_gas_mix(DIVE_MIX_NITROX)
	H.nitrogen_load = 70
	var/list/lines = H.dive_computer_lines()
	mix_check(length(lines) >= 3 && findtext(lines[1], "surface") && findtext(lines[2], "nitrox") && findtext(lines[3], "Safety stop"), "the dive computer reads depth, gas and stops ([jointext(lines, " | ")])")
	H.nitrogen_load = 0
	H.saturation_zone = SEA_ZONE_ABYSS
	lines = H.dive_computer_lines()
	mix_check(findtext(lines[3], "Saturated at the abyss"), "and says when you are saturated")
	H.bends = 10
	lines = H.dive_computer_lines()
	mix_check(findtext(jointext(lines, " "), "bends"), "and still warns of the bends when saturated ([jointext(lines, " | ")])")
	H.bends = 0
	H.saturation_zone = 0
	H.nitrogen_load = 30
	lines = H.dive_computer_lines()
	mix_check(findtext(lines[3], "No stops needed"), "a load you can surface with owes no stop ([jointext(lines, " | ")])")
	H.nitrogen_load = 0
	scuba_set.air_seconds = 1800
	lines = H.dive_computer_lines()
	mix_check(findtext(lines[2], "about 30 minute"), "a sealed suit breathes a tank second a second ([lines[2]])")
	var/worn_helmet = H.head
	H.head = null
	lines = H.dive_computer_lines()
	mix_check(findtext(lines[2], "about 10 minute"), "an unsealed suit over a scuba set breathes at the scuba rate ([lines[2]])")
	H.head = worn_helmet
	var/worn_suit = H.wear_suit
	H.wear_suit = null
	var/expected = round(1800 / H.scuba_air_rate() / 60)
	lines = H.dive_computer_lines()
	mix_check(expected < 30 && findtext(lines[2], "about [expected] minute"), "scuba minutes follow the diver's breathing rate ([lines[2]], expected [expected])")
	H.wear_suit = worn_suit
