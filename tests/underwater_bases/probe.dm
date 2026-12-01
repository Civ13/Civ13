// Underwater bases step 2: water in habitat modules on the seabed
// (code/modules/space/habitat_water.dm).
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 40
	maxz = 2
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/underwater_probe
	sea_layer_surface_z = 2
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

// Step 4: the seabed works office, the marker buoy and founding from a plan.
/proc/underwater_works_checks()
	for (var/turf/T in block(locate(1, 1, 2), locate(world.maxx, world.maxy, 2)))
		T.ChangeTurf(/turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	var/turf/dock = locate(6, 30, 2)
	dock = dock.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	underwater_check(sea_layer_z() == 1, "the fixture's sea layer lies under its surface")
	var/obj/structure/buoy/marker/B = new(locate(14, 30, 2))
	var/obj/structure/buoy/marker/dry = new(dock)
	underwater_check(B.over_seabed() && !dry.over_seabed(), "a marker buoy marks seabed only floating on open sea")
	qdel(dry)
	var/obj/structure/seabed_works/W = new(dock)
	underwater_check(W in seabed_works_offices(), "the office joins the lazy office registry")
	underwater_check(W.buoy() == B && !length(W.requirements()) && W.progress_text() == "no plan yet", "the office finds the buoy in reach and needs a plan first")
	var/datum/seabase_plan/D = seabase_plan_examples()[2]
	W.party = "probe party"
	W.plan_code = D.to_code()
	var/list/needs = W.requirements()
	var/list/costs = D.costs()
	underwater_check(needs["steel"] && needs["steel"][2] == costs["steel"] && length(W.remaining()) == length(needs), "the plan sets what the office needs")
	for (var/kind in needs)
		W.delivered[kind] = needs[kind][2]
	underwater_check(!length(W.remaining()), "once everything is handed over nothing remains")

	var/datum/seabase_plan/shelf_only = seabase_plan_from_code(D.to_code())
	shelf_only.set_rating(SEA_ZONE_SHELF)
	underwater_check(findtext(seabase_site_refusal(shelf_only, locate(14, 30, 1)), "deeper than her hull"), "a hull built for the shelf is refused over open water")
	underwater_check(findtext(seabase_site_refusal(D, locate(26, 30, 1)), "deeper"), "a base that would reach into deeper water than its rating is refused")
	underwater_check(findtext(seabase_site_refusal(D, locate(14, 38, 1)), "edge") || findtext(seabase_site_refusal(D, locate(14, 38, 1)), "fit"), "a base that would run off the seabed is refused")
	qdel(shelf_only)

	var/mob/living/human/underwater_probe_crew/boss = new(locate(7, 30, 2))
	var/obj/structure/habitat_core/C = W.found(boss)
	underwater_check(istype(C) && W.founded && C.x == 14 && C.z == 1, "the office founds the base under the buoy, command module in the middle")
	var/count = 0
	var/rated = TRUE
	var/pool = FALSE
	var/lock = FALSE
	for (var/obj/structure/habitat_core/M in habitat_cores)
		if (M.z != 1 || M.y < 21)
			continue
		count++
		if (M.hull_rating != D.hull_rating || !M.submerged())
			rated = FALSE
		if (istype(M, /obj/structure/habitat_core/moon_pool))
			pool = TRUE
		if (istype(M, /obj/structure/habitat_core/airlock))
			lock = TRUE
	underwater_check(count == D.module_count() && rated && pool && lock, "every module of the plan is built on the seabed to the plan's hull rating")
	var/list/kit = list()
	for (var/turf/T in C.interior())
		for (var/obj/O in T)
			kit |= O.type
	underwater_check((/obj/structure/life_support/heater in kit) && (/obj/structure/life_support/scrubber in kit) && (/obj/structure/life_support/electrolyser in kit) && (/obj/structure/life_support/bilge_pump in kit) && (/obj/structure/civ_generator/fuel_cell in kit) && (/obj/structure/closet/crate in kit), "the command module comes with life support, a bilge pump, a fuel cell and a crate")
	var/obj/structure/life_support/heater/H = locate() in locate(C.x - 1, C.y + 1, 1)
	var/obj/structure/life_support/bilge_pump/P = locate() in locate(C.x, C.y - 1, 1)
	underwater_check(H && H.powersource && P && P.powersource, "the command module's machines are cabled")
	underwater_check(C.breaches() == 0 && C.water == 0 && C.air().breathable(), "the new base is sealed, dry and breathable")
	underwater_check(B.line_foot() && sea_layer_cell(B.line_foot()), "the buoy's line comes down onto open seabed beside the base")
	underwater_check(!W.buoy() || W.founded, "a founded office stays founded")
	boss.loc = null

	build_research_tree()
	underwater_check(get_recipe_node_req("/obj/structure/seabed_works") == "sealed_habitats" && get_recipe_node_req("/obj/structure/buoy/marker") == "sealed_habitats", "the office and the marker buoy are gated on Sealed Habitats")

// Step 3: base plan sheets, codes, checks and costs.
/proc/underwater_plan_has(datum/seabase_plan/D, text)
	for (var/line in D.problems())
		if (findtext(line, text))
			return TRUE
	return FALSE

/proc/underwater_plan_checks()
	build_research_tree()
	var/list/examples = seabase_plan_examples()
	var/all_clear = examples.len == 3
	for (var/datum/seabase_plan/E in examples)
		if (length(E.problems()))
			all_clear = FALSE
			world.log << "example [E.name]: [jointext(E.problems(), " | ")]"
	underwater_check(all_clear, "every ready-made base plan can be built as drawn")
	var/datum/seabase_plan/shelf = examples[1]
	var/datum/seabase_plan/deep = examples[3]
	var/code = deep.to_code()
	var/datum/seabase_plan/back = seabase_plan_from_code(code)
	underwater_check(findtext(code, "C13SEABASE/1/deep_research_base/3/") == 1 && back && back.to_code() == code && back.hull_rating == SEA_ZONE_DEEP, "a plan travels as a C13SEABASE code with its hull rating and reads back the same")
	underwater_check(!seabase_plan_from_code("C13SEABASE/1/x/0/4,4,C") && !seabase_plan_from_code("C13SEABASE/1/x/5/4,4,C") && !seabase_plan_from_code("C13SEABASE/1/x/1/4,4,Z") && !seabase_plan_from_code("C13SEABASE/1/x/1/9,4,C") && !seabase_plan_from_code("C13SEABASE/1/x/1/4,4,C;4,4,Q") && !seabase_plan_from_code("C13STATION/1/x/4,4,C"), "bad ratings, unknown pieces, slots off the grid, doubled slots and other kinds are refused")
	var/list/many = list()
	for (var/i in 1 to 13)
		many += "[((i - 1) % 7) + 1],[round((i - 1) / 7) + 1],Q"
	underwater_check(!seabase_plan_from_code("C13SEABASE/1/x/1/[jointext(many, ";")]"), "a code with more than 12 modules is refused")
	var/datum/seabase_plan/D = seabase_plan_from_code("C13SEABASE/1/x/1/4,4,Q")
	underwater_check(D && underwater_plan_has(D, "no command module") && underwater_plan_has(D, "no way in"), "a plan needs a command module and a way in")
	D.set_piece(4, 4, "C")
	D.set_piece(5, 4, "C")
	underwater_check(underwater_plan_has(D, "2 command modules"), "a base has one command module")
	D.set_piece(5, 4, "M")
	D.set_piece(7, 7, "Q")
	underwater_check(underwater_plan_has(D, "does not dock"), "a module standing apart does not dock")
	D.set_piece(7, 7, null)
	D.set_piece(4, 5, "A")
	D.set_piece(3, 5, "Q")
	underwater_check(underwater_plan_has(D, "airlock must dock to exactly one module"), "an airlock docked on two sides has no outer hatch to the sea")
	D.set_piece(3, 5, null)
	underwater_check(!length(D.problems()), "with those fixed the plan is ready")
	var/datum/design_report/R = D.check_design()
	underwater_check(R.count(DESIGN_WARNING) == 1 && findtext(jointext(R.texts(DESIGN_WARNING), ""), "no quarters"), "a base without quarters is warned it has no bunk")
	qdel(R)
	var/steel = D.costs()["steel"]
	D.set_rating(SEA_ZONE_DEEP)
	underwater_check(D.costs()["steel"] == steel + 3 * 2 * 20 && !D.set_rating(0) && !D.set_rating(SEA_ZONE_ABYSS + 1) && D.hull_rating == SEA_ZONE_DEEP, "a deeper hull costs 20 steel per module per zone and ratings stay on the scale")
	var/list/N = shelf.nodes()
	underwater_check(("life_support" in N) && ("sealed_habitats" in N), "a base needs Sealed Habitats and Life Support")
	var/list/book = design_part_help_for("seabase_plan")
	var/described = TRUE
	for (var/key in seabase_plan_pieces())
		if (!book[key])
			described = FALSE
	underwater_check(described, "every module a plan can hold is described")
	var/list/K = draught_kinds["SEABASE"]
	underwater_check(K && K["read"] == /proc/seabase_plan_from_code && design_code_kind_name("SEABASE") == "an underwater base plan", "the ship's draught carries base plans and names their codes")
	var/obj/item/ship_draught/sheet = new(locate(1, 1, 1))
	sheet.take_seabase(shelf)
	var/datum/seabase_plan/on_sheet = sheet.seabase_plan()
	underwater_check(sheet.seabase_plan_kind() && on_sheet && on_sheet.to_code() == shelf.to_code() && findtext(sheet.name, "shelf habitat"), "a plan drawn on a sheet reads back from it")
	qdel(sheet)

// Step 5: subsea cable, hull cable glands and the cable landing station.
/obj/structure/civ_generator/underwater_test_source/available_output()
	return 1000
/obj/structure/life_support/heater/underwater_cable_load
	powerneeded = 100

/proc/underwater_subsea(path, turf/T, end_a, end_b)
	var/obj/structure/cable/C = new path(T)
	C.set_cable_shape(end_a, end_b)
	C.link_end_neighbors()
	return C

/proc/underwater_cable_checks()
	// Shore at x 6 on the surface; open sea beyond it, seabed below.
	var/turf/shore = locate(22, 8, 2)
	shore = shore.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/habitat_core/Q0 = null
	for (var/obj/structure/habitat_core/M in habitat_cores)
		if (M.z == 1 && M.y >= 21)
			Q0 = M
	var/obj/structure/cable/bare_seabed = underwater_subsea(/obj/structure/cable, locate(28, 9, 1), EAST, WEST)
	var/obj/structure/cable/bare_floor = underwater_subsea(/obj/structure/cable, locate(Q0.x, Q0.y, 1), EAST, WEST)
	underwater_check(!bare_seabed.conducts() && bare_floor.conducts(), "bare cable shorts on the open seabed but not on a base's floor")
	for (var/obj/structure/habitat_core/M in habitat_cores)
		qdel(bare_seabed)
	qdel(bare_floor)

	var/obj/structure/cable/land = underwater_subsea(/obj/structure/cable, shore, NORTH, SOUTH)
	var/obj/structure/civ_generator/underwater_test_source/G = new(shore)
	G.powersource = land
	land.connections |= G
	var/obj/structure/cable/subsea/S0 = underwater_subsea(/obj/structure/cable/subsea, shore, EAST, WEST)
	var/obj/structure/cable_landing/L = new(shore)
	underwater_check(L.join_cables() == 2 && (S0 in land.connections) && (land in S0.connections), "the landing station joins the land cable and the subsea cable on its tile")
	var/obj/structure/cable/subsea/S1 = underwater_subsea(/obj/structure/cable/subsea, locate(23, 8, 2), EAST, WEST)
	var/obj/structure/cable/subsea/S2 = underwater_subsea(/obj/structure/cable/subsea, locate(24, 8, 2), EAST, WEST)
	var/obj/structure/cable/subsea/S3 = underwater_subsea(/obj/structure/cable/subsea, locate(24, 8, 1), EAST, WEST)
	underwater_check(S2.feed_tile() == S3.loc && S3.feed_link() && !length(S1.riser_links) && (S2 in S3.riser_links) && (S3 in S2.riser_links), "subsea cable on open sea joins the subsea cable on the seabed straight below")
	var/obj/structure/cable/subsea/S4 = underwater_subsea(/obj/structure/cable/subsea, locate(25, 8, 1), EAST, WEST)
	var/obj/structure/cable/P = underwater_subsea(/obj/structure/cable, locate(26, 8, 1), EAST, WEST)
	underwater_check(S4.rebuild_supply() == 1000 && S0.powerflow == 1000, "the shore's supply reaches the seabed through the subsea cable")
	var/obj/structure/life_support/heater/underwater_cable_load/on_subsea = new(locate(25, 8, 1))
	on_subsea.powersource = S4
	S4.connections |= on_subsea
	var/obj/structure/life_support/heater/underwater_cable_load/on_bare = new(locate(26, 8, 1))
	on_bare.powersource = P
	P.connections |= on_bare
	underwater_check(on_subsea.draw_cable_power() && !on_bare.draw_cable_power(), "a load on subsea cable is powered and one on bare seabed cable is not")
	var/list/survey = L.survey()
	underwater_check(survey["subsea"] == 5 && !length(survey["breaks"]) && survey["shorted"] == 1, "the station's board counts the subsea run and the shorted bare cable")

	// A hull cable gland through the west wall of the workshop.
	var/obj/structure/habitat_core/Q = null
	for (var/obj/structure/habitat_core/M in habitat_cores)
		if (M.z == 1 && M.y >= 21 && M.kind == "workshop")
			Q = M
	var/turf/wall/habitat_shell/W = Q ? locate(Q.x - 2, Q.y, 1) : null
	underwater_check(istype(W) && sea_layer_cell(locate(Q.x - 3, Q.y, 1)), "the workshop's west hull panel faces the sea")
	var/sealed_before = Q && Q.breaches() == 0
	var/obj/structure/hull_gland/gland = hull_gland_fit(W, WEST)
	var/obj/structure/cable/subsea/gland/GC = locate() in W
	underwater_check(gland && GC && GC.cable_ends().Find(EAST) && GC.cable_ends().Find(WEST) && sealed_before && Q.breaches() == 0, "a gland carries cable through the hull without breaching it")
	var/obj/structure/cable/subsea/out_run = underwater_subsea(/obj/structure/cable/subsea, locate(Q.x - 3, Q.y, 1), EAST, WEST)
	var/obj/structure/cable/in_run = underwater_subsea(/obj/structure/cable, locate(Q.x - 1, Q.y, 1), EAST, WEST)
	underwater_check((out_run in GC.connections) && (in_run in GC.connections), "the gland's cable joins the runs on both sides of the hull")
	underwater_check(civ_data_lan_site(W, TRUE) && !civ_data_lan_site(locate(Q.x - 2, Q.y + 1, 1), TRUE), "sealed data cable can be laid through a gland and not through bare hull")

	// Cuts and splicing.
	underwater_check(S3.sever() && !S3.conducts() && S4.rebuild_supply() == 0 && S1.rebuild_supply() == 1000, "a cut subsea cable splits the run")
	survey = L.survey()
	underwater_check(length(survey["breaks"]) == 1 && findtext(L.board_text(), "1 break"), "the station's board reports the break")
	underwater_check(S3.splice() && S4.rebuild_supply() == 1000, "a spliced cable carries power again")
	underwater_check(subsea_cable_trawled(locate(25, 8, 2)) == 1 && S4.severed && subsea_cable_trawled(locate(25, 8, 2)) == 0, "a trawl dragged over subsea cable cuts it, once")
	S4.splice()
	S3.ex_act(3)
	underwater_check(!S3.severed, "a distant blast leaves subsea cable whole")
	S3.ex_act(2)
	underwater_check(S3.severed && !QDELETED(S3), "a near blast cuts subsea cable without taking it away")
	S3.splice()
	underwater_check(findtext(S3.map_storage_saved_vars, "severed") && !findtext(land.map_storage_saved_vars, "severed"), "whether a subsea cable is cut is saved")
	underwater_check(subsea_seabed_under(locate(24, 8, 2)) == S3.loc && !subsea_seabed_under(shore), "an anchor or trawl reaches the seabed only under open sea")

	build_research_tree()
	underwater_check(get_recipe_node_req("/obj/item/stack/cable_coil/subsea") == "sealed_habitats" && get_recipe_node_req("/obj/item/hull_gland") == "sealed_habitats" && get_recipe_node_req("/obj/structure/cable_landing") == "sealed_habitats", "subsea cable, the gland and the landing station are gated on Sealed Habitats")

// Step 7: an interconnector station trading power with another land
// (code/modules/space/subsea_interconnector.dm), on a shore at y 36.
/proc/underwater_interconnector_checks()
	var/turf/shore = locate(26, 36, 2)
	shore = shore.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/cable/land = underwater_subsea(/obj/structure/cable, shore, NORTH, SOUTH)
	var/obj/structure/civ_generator/underwater_test_source/G = new(shore)
	G.powersource = land
	land.connections |= G
	var/obj/structure/life_support/heater/underwater_cable_load/load = new(shore)
	load.powersource = land
	land.connections |= load
	var/obj/structure/cable/subsea/S0 = underwater_subsea(/obj/structure/cable/subsea, shore, EAST, WEST)
	var/obj/structure/civ_generator/interconnector/I = new(shore)
	I.powersource = land
	land.connections |= I
	underwater_check((I in subsea_interconnectors) && I.connected() && (S0 in land.connections), "an interconnector station joins the registry and the cables on its tile")
	underwater_check(!I.interconnector_ready() && !I.exchange(), "a station switched off with no key does not trade")
	I.enabled = TRUE
	I.link_key = "northsea"
	underwater_check(!I.exchange() && !I.reaches_edge, "a station whose subsea cable stops short of the edge of the world does not trade")
	for (var/x in 27 to 30)
		underwater_subsea(/obj/structure/cable/subsea, locate(x, 36, 2), EAST, WEST)
	underwater_check(load.draw_cable_power(), "the land's own supply powers its load")
	civ_relay_outbound_queue.Cut()
	underwater_check(I.exchange() && I.reaches_edge && I.offer == 300 && I.want == 0, "with the cable at the edge it offers what its grid can spare, up to the cable's rating ([I.offer] / [I.want])")
	var/list/sent = civ_relay_outbound_queue.len ? civ_relay_outbound_queue[civ_relay_outbound_queue.len] : null
	underwater_check(islist(sent) && sent["frequency"] == SUBSEA_INTERCONNECTOR_CHANNEL && sent["key"] == "northsea" && sent["message"] == "300\t0", "it sends its offer on its key over the interconnector channel")
	underwater_check(!I.interconnector_peer() && I.import == 0 && I.export == 0, "with no word from another land nothing flows")
	underwater_check(!subsea_interconnector_receive(list("key" = "other", "message" = "0\t120"), "far") && subsea_interconnector_receive(list("key" = "northsea", "message" = "0\t120"), "far"), "only a station on the same key hears an offer")
	underwater_check(!subsea_interconnector_receive(list("key" = "northsea", "message" = "lots"), "far"), "a malformed offer is refused")
	I.next_exchange = 0
	I.output_epoch = -1
	I.settle_generation()
	underwater_check(I.interconnector_peer() == "far" && I.export == 120 && I.import == 0 && I.exporting && land.currentflow >= 220, "the other land's want is drawn from this grid like a load ([I.export], [land.currentflow])")
	// The land loses its own supply and buys power instead.
	land.connections -= G
	G.powersource = null
	qdel(G)
	land.rebuild_supply()
	subsea_interconnector_receive(list("key" = "northsea", "message" = "200\t0"), "far")
	underwater_check(!load.draw_cable_power(), "without its supply the load goes dark")
	I.next_exchange = 0
	I.output_epoch = -1
	I.settle_generation()
	underwater_check(I.want == 100 && I.import == 100 && I.export == 0, "the station asks for what its grid lacks and takes the other land's offer ([I.want] / [I.import])")
	underwater_check(load.draw_cable_power(), "power from the other land runs the load")
	I.peer_at = -1
	I.next_exchange = 0
	I.output_epoch = -1
	I.settle_generation()
	underwater_check(!I.interconnector_peer() && I.import == 0, "when the other land falls silent the flow stops")
	I.condition = 0
	underwater_check(!I.interconnector_ready(), "a worn-out station does not trade")
	I.condition = 100
	underwater_check(findtext(I.board_text(), "reaches the edge of the world") && subsea_interconnector_listening(), "its board reports the run, and a keyed station listens for offers")
	build_research_tree()
	underwater_check(get_recipe_node_req("/obj/structure/civ_generator/interconnector") == "sealed_habitats", "the interconnector station is gated on Sealed Habitats")

// The cable drum lays subsea cable on the seabed as a ship carries it.
/obj/structure/subsea_cable_drum/underwater_test/pay_out_trouble()
	return null

/proc/underwater_cable_at(turf/T)
	return locate(/obj/structure/cable/subsea) in T

/proc/underwater_drum_checks()
	var/obj/structure/subsea_cable_drum/plain = new(locate(2, 12, 2))
	plain.stored = 5
	underwater_check(plain.start_paying() == "It pays out only from a ship's deck.", "a drum pays out only from a ship's deck")
	qdel(plain)
	var/obj/structure/subsea_cable_drum/underwater_test/D = new(locate(3, 10, 2))
	underwater_check(D.start_paying() == "There is no cable on the drum.", "an empty drum does not pay out")
	D.stored = 6
	underwater_check(!D.start_paying() && D.paying && D.run_start == locate(3, 10, 1), "a wound drum over open sea starts a run on the seabed below")
	D.forceMove(locate(5, 10, 2))
	D.craft_carried(list())
	var/obj/structure/cable/subsea/A = underwater_cable_at(locate(3, 10, 1))
	var/obj/structure/cable/subsea/B = underwater_cable_at(locate(4, 10, 1))
	var/obj/structure/cable/subsea/C = underwater_cable_at(locate(5, 10, 1))
	underwater_check(A && B && C && D.stored == 3 && (A in B.connections) && (C in B.connections) && D.tail == C, "carried two tiles east, it lays a joined run from where it started")
	D.forceMove(locate(5, 11, 2))
	D.pay_out_step()
	var/obj/structure/cable/subsea/E = underwater_cable_at(locate(5, 11, 1))
	underwater_check(E && C.tiledir == "corner" && (NORTH in C.cable_ends()) && (WEST in C.cable_ends()) && (E in C.connections) && (B in C.connections), "when she turns the run turns with her")
	D.forceMove(locate(5, 10, 2))
	D.pay_out_step()
	underwater_check(!D.paying && D.stored == 2, "sailing back over her own cable ends the run")

	var/obj/structure/cable/subsea/top = underwater_subsea(/obj/structure/cable/subsea, locate(8, 10, 2), EAST, WEST)
	D.stored = 5
	D.forceMove(locate(8, 10, 2))
	underwater_check(!D.start_paying(), "the drum starts a second run")
	D.forceMove(locate(9, 11, 2))
	D.pay_out_step()
	var/obj/structure/cable/subsea/F = underwater_cable_at(locate(8, 10, 1))
	underwater_check(F && (top in F.riser_links) && underwater_cable_at(locate(9, 10, 1)) && underwater_cable_at(locate(9, 11, 1)) && D.stored == 2, "a run begun under a surface cable joins it, and a diagonal move is laid square")
	D.forceMove(locate(9, 16, 2))
	D.pay_out_step()
	underwater_check(D.paying && D.run_start == locate(9, 16, 1) && !D.tail && !underwater_cable_at(locate(9, 13, 1)), "a swing too far at once parts the cable and starts a new run")
	D.stored = 1
	D.forceMove(locate(9, 15, 2))
	D.pay_out_step()
	underwater_check(!D.paying && D.stored == 0 && underwater_cable_at(locate(9, 16, 1)), "the drum stops when it runs out of cable")
	underwater_check(get_recipe_node_req("/obj/structure/subsea_cable_drum") == "sealed_habitats", "the cable drum is gated on Sealed Habitats")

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
		underwater_plan_checks()
		underwater_works_checks()
		underwater_cable_checks()
		underwater_interconnector_checks()
		underwater_drum_checks()
	catch(var/exception/e)
		underwater_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = underwater_failures, "runtime_error" = underwater_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
