// Underwater bases step 2: water in habitat modules on the seabed
// (code/modules/space/habitat_water.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/underwater_probe/New()
	return
var/underwater_failures = 0
var/underwater_runtime_error = FALSE
/proc/underwater_check(condition, label)
	if (!condition)
		underwater_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	underwater_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/proc/underwater_near(a, b, tolerance = 0.01)
	return abs(a - b) < tolerance

// A bare crew member: the full human constructor needs a running game.
/mob/living/human/underwater_probe_crew/New(newloc)
	loc = newloc
	human_mob_list |= src
	species = new /datum/species/human
/mob/living/human/underwater_probe_crew/adjustOxyLoss(amount)
	oxyloss += amount

/obj/structure/life_support/bilge_pump/underwater_test
	var/test_power = TRUE
/obj/structure/life_support/bilge_pump/underwater_test/has_power()
	return test_power
/obj/structure/life_support/electrolyser/underwater_test/has_power()
	return TRUE

/proc/underwater_gas(obj/structure/habitat_core/C)
	var/datum/habitat_ledger/L = C.air()
	return L.oxygen + L.co2 + L.inert

// Steps a module's air and water n times, two seconds each.
/proc/underwater_steps(obj/structure/habitat_core/C, n)
	for (var/i in 1 to n)
		C.step_air(2, 0)

// The seabed: shelf west of x 11, open water to x 20, the deep beyond.
/proc/underwater_seabed()
	for (var/turf/T in block(locate(1, 1, 1), locate(world.maxx, world.maxy, 1)))
		var/turf/floor/beach/water/deep/saltwater/underwater/sea_layer/S = T.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer, FALSE, FALSE)
		S.depth_zone = S.x <= 10 ? SEA_ZONE_SHELF : (S.x <= 20 ? SEA_ZONE_OPEN : SEA_ZONE_DEEP)

/proc/underwater_breach_checks()
	var/obj/structure/habitat_core/Q = habitat_unfold(locate(5, 5, 1), "quarters")
	underwater_check(Q && Q.sea_zone == SEA_ZONE_SHELF && Q.submerged() && Q.hull_rating == SEA_ZONE_SHELF, "a module unfolded on the seabed remembers its depth zone")
	underwater_check(Q.water == 0 && !Q.flooded() && Q.breaches() == 0 && underwater_near(Q.air().pressure_kpa(), 100), "a new seabed module is dry and at one atmosphere")
	var/turf/floor/habitat/F = locate(4, 4, 1)
	underwater_check(F.outside_air_breathable() && F.outside_ambient_c() == 20 && Q.outside_c() == sea_zone_temperature_c(SEA_ZONE_SHELF), "it is breathable and warm inside, against the cold of the shelf outside")
	underwater_steps(Q, 3)
	underwater_check(Q.water == 0 && Q.air().temperature < 20, "a sealed module stays dry and cools toward the sea")

	var/gas = underwater_gas(Q)
	var/turf/hole = locate(5, 3, 1)
	hole.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer, FALSE, FALSE)
	underwater_check(Q.breaches() == 1, "a missing hull panel is a breach")
	Q.step_air(2, 0)
	underwater_check(Q.water > 0 && Q.water < 1 && underwater_near(underwater_gas(Q), gas), "under water a breach lets the sea in without losing the air")
	underwater_check(Q.air().pressure_kpa() > 100, "the water squeezes the air pocket and raises its pressure")
	underwater_steps(Q, 80)
	underwater_check(underwater_near(Q.water, 6, 0.05) && underwater_near(Q.air().pressure_kpa(), 300, 5) && !Q.flooded(), "on the shelf the water stops where the squeezed air holds back the sea, leaving a pocket")
	underwater_check(F.move_delay > initial(F.move_delay), "a floor more than half flooded slows people wading through it")
	underwater_check(F.outside_air_breathable(), "the pocket can still be breathed")
	hole.ChangeTurf(/turf/wall/habitat_shell, FALSE, FALSE)

	var/obj/structure/life_support/bilge_pump/underwater_test/P = new(locate(6, 6, 1))
	P.test_power = FALSE
	underwater_check(P.drain(2) == 0, "an uncabled bilge pump drains nothing by itself")
	P.test_power = TRUE
	var/before = Q.water
	Q.step_air(2, 0)
	underwater_check(Q.water < before && underwater_near(underwater_gas(Q), gas), "a powered pump drains the patched module and the air keeps its gas")
	underwater_steps(Q, 70)
	underwater_check(Q.water == 0 && underwater_near(Q.air().pressure_kpa(), 100, 1) && F.move_delay == initial(F.move_delay), "pumped dry, the air is back at one atmosphere and the floor is clear")
	qdel(P)
	Q.set_water(2)
	Q.set_water(-5)
	underwater_check(Q.water == 0, "water never goes below dry")
	Q.set_water(100)
	underwater_check(underwater_near(Q.water, Q.max_water()) && Q.pocket_volume() >= Q.volume() * 0.1, "a flooded module always keeps a small pocket")
	Q.set_water(0)
	var/obj/structure/life_support/bilge_pump/dry = new(locate(4, 6, 1))
	underwater_check(dry.core() == Q && dry.drain(2) == 0, "a pump in a dry module has nothing to drain")
	qdel(dry)

/proc/underwater_flood_checks()
	var/obj/structure/habitat_core/O = habitat_unfold(locate(15, 5, 1), "storage")
	underwater_check(O.sea_zone == SEA_ZONE_OPEN && O.sea_leaks(0) == 1, "a shelf hull in open water counts as a leak")
	underwater_steps(O, 5)
	underwater_check(O.water > 0 && O.breaches() == 0, "a hull rated shallower than its seabed leaks with no breach")
	O.hull_rating = SEA_ZONE_OPEN
	O.set_water(0)
	underwater_steps(O, 5)
	underwater_check(O.water == 0 && O.sea_leaks(0) == 0, "a hull built for its zone holds")
	var/obj/item/sub_hull_plating/plate = new(locate(15, 6, 1))
	underwater_check(istype(plate), "deep hull plating exists to raise a module's rating")
	qdel(plate)

	var/turf/hole = locate(15, 3, 1)
	hole.ChangeTurf(/turf/floor/beach/water/deep/saltwater/underwater/sea_layer, FALSE, FALSE)
	underwater_steps(O, 60)
	var/turf/floor/habitat/F = locate(14, 4, 1)
	underwater_check(O.flooded() && underwater_near(O.water, O.max_water()), "in open water a breach floods the module almost to the ceiling")
	underwater_check(!F.outside_air_breathable() && F.outside_ambient_c() == sea_zone_temperature_c(SEA_ZONE_OPEN), "a flooded module cannot be breathed and is as cold as the sea")
	var/mob/living/human/underwater_probe_crew/H = new(F)
	var/oxy = H.oxyloss
	underwater_check(H.outside_exposure_step(F) && H.oxyloss > oxy, "someone without a sealed suit drowns in a flooded module")
	H.loc = null
	hole.ChangeTurf(/turf/wall/habitat_shell, FALSE, FALSE)

	// Two docked modules in open water, built for it.
	var/obj/structure/habitat_core/M1 = habitat_unfold(locate(15, 12, 1), "quarters")
	var/obj/structure/habitat_core/M2 = habitat_unfold(locate(19, 12, 1), "workshop")
	M1.hull_rating = SEA_ZONE_OPEN
	M2.hull_rating = SEA_ZONE_OPEN
	var/obj/structure/simple_door/habitat_hatch/hatch = locate() in locate(17, 12, 1)
	underwater_check(hatch && M1.neighbour_through(locate(17, 12, 1)) == M2, "docked seabed modules share a hatch")
	M1.set_water(6)
	underwater_steps(M1, 5)
	underwater_check(M1.water == 6 && M2.water == 0, "a shut hatch holds the water back")
	hatch.density = FALSE
	underwater_steps(M1, 20)
	underwater_check(underwater_near(M1.water, M2.water, 0.2) && underwater_near(M1.water + M2.water, 6, 0.01), "an open hatch lets the water level out between modules")
	hatch.density = TRUE

	// Under water the electrolyser draws the sea.
	var/obj/structure/life_support/electrolyser/underwater_test/E = new(locate(14, 13, 1))
	var/datum/habitat_ledger/L = M1.air()
	L.oxygen = 0
	underwater_check(E.water == 0 && E.work(L, 2) && L.oxygen > 0 && E.water == 0, "under water an electrolyser makes oxygen from the sea without being filled")
	qdel(E)
	var/report = M1.water_report()
	underwater_check(findtext(report, "open water") && findtext(report, "% of the floor"), "the core reports its depth zone, hull rating and water")

/proc/underwater_moon_pool_checks()
	var/obj/structure/habitat_core/moon_pool/P = habitat_unfold(locate(5, 15, 1), "moon pool", /obj/structure/habitat_core/moon_pool)
	underwater_check(istype(P) && P.submerged() && P.breaches() == 0, "a moon pool module unfolds sealed on the seabed")
	underwater_steps(P, 10)
	underwater_check(P.water == 0, "a moon pool stays dry while its air holds the water down")
	var/datum/habitat_ledger/L = P.air()
	L.oxygen *= 0.5
	L.inert *= 0.5
	underwater_steps(P, 40)
	underwater_check(P.water > 3 && !P.flooded(), "losing half its air lets the water rise until the air holds it again")
	L.oxygen = 0
	L.co2 = 0
	L.inert = 0
	underwater_steps(P, 60)
	underwater_check(P.flooded(), "with its air gone the moon pool floods")
	L.add_gas(21 * 9, 0, 79 * 9)
	underwater_steps(P, 60)
	underwater_check(P.water == 0, "air pumped back in pushes the water out")
	underwater_check(P.dive_exit() && sea_layer_cell(P.dive_exit()) && istype(P.dive_entry(), /turf/floor/habitat), "the pool leads out to the seabed and back up inside")

/proc/underwater_airlock_checks()
	var/obj/structure/habitat_core/B = habitat_unfold(locate(15, 17, 1), "quarters")
	var/obj/structure/habitat_core/airlock/A = habitat_unfold(locate(19, 17, 1), "airlock", /obj/structure/habitat_core/airlock)
	B.hull_rating = SEA_ZONE_OPEN
	A.hull_rating = SEA_ZONE_OPEN
	var/obj/structure/simple_door/habitat_hatch/outer = locate() in locate(21, 17, 1)
	underwater_check(outer && A.breaches() == 0, "a seabed airlock has its outer hatch away from the base")
	underwater_check(isnull(A.pump("down")) && A.air().pressure_kpa() < 0.01, "the lock-out is pumped down before the outer hatch opens")
	outer.density = FALSE
	underwater_steps(A, 60)
	underwater_check(A.flooded() && B.water == 0, "the open outer hatch floods the lock and only the lock")
	outer.density = TRUE
	underwater_check(isnull(A.pump("up")) && A.water == 0 && A.air().pressure_kpa() > 90 && !A.flooded(), "pressurising blows the lock dry")

/proc/underwater_space_checks()
	underwater_check(issaved(B_water_probe.water) && issaved(B_water_probe.sea_zone) && issaved(B_water_probe.hull_rating) && !issaved(B_water_probe.wading_applied), "water, depth zone and hull rating save as plain numbers on the core")
	B_water_probe.set_water(4)
	B_water_probe.store_air()
	B_water_probe.ledger = null
	underwater_check(underwater_near(B_water_probe.air().volume, B_water_probe.pocket_volume()), "the air rebuilds into the pocket the water leaves")
	B_water_probe.set_water(0)
	B_water_probe.air()
	var/turf/land = locate(25, 3, 1)
	for (var/turf/T in block(locate(23, 1, 1), locate(world.maxx, 6, 1)))
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/habitat_core/D = habitat_unfold(locate(26, 3, 1), "storage")
	underwater_check(D && !D.submerged() && D.water_report() == null && D.sea_leaks(3) == 0, "a module on dry ground takes no water")
	var/turf/hole = locate(26, 1, 1)
	hole.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/gas = underwater_gas(D)
	D.step_air(2, 0)
	underwater_check(underwater_gas(D) < gas && D.water == 0, "out of the water a breach still vents the air")
	underwater_check(land, "dry ground sits beside the seabed")

	build_research_tree()
	var/datum/research_node/support = get_research_node("life_support")
	underwater_check(support && get_recipe_node_req("/obj/item/habitat_kit/moon_pool") == "sealed_habitats" && get_recipe_node_req("/obj/structure/life_support/bilge_pump") == "life_support", "the moon pool kit and bilge pump are gated on their nodes")

var/obj/structure/habitat_core/B_water_probe

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/underwater_probe
		map.ordinal_age = 9
		underwater_check(!world.port, "fixture has no listening port")
		underwater_seabed()
		underwater_breach_checks()
		underwater_flood_checks()
		underwater_moon_pool_checks()
		underwater_airlock_checks()
		B_water_probe = locate(/obj/structure/habitat_core) in locate(15, 17, 1)
		underwater_space_checks()
	catch(var/exception/e)
		underwater_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = underwater_failures, "runtime_error" = underwater_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
