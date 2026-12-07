// Native probe for farm machinery (code/modules/1713/farm_machinery.dm).
// Full production sources with ordinary startup disabled; run with
// python3 tests/ecology_spawning/run_linux.py . tests/farm_machinery/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 15
	maxy = 15
	maxz = 1
	turf = /turf/floor/grass
	area = /area/caribbean/forest
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/farm_failures = 0
var/farm_checks = 0
var/farm_runtime_error = FALSE
/proc/farm_check(condition, label)
	farm_checks++
	if (!condition)
		farm_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	farm_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	farm_check(!port && !OpenPort(0), "probe refuses to open a port")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.event_listen_count = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		movementMachine = new
		farm_probe_run()
		farm_reaper_ground_piles()
	catch(var/exception/e)
		farm_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = farm_checks, "failures" = farm_failures, "runtime_error" = farm_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/farm_field(x1, y1, x2, y2)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		T.till_into_field(/turf/floor/dirt/ploughed)

/proc/farm_ripe_wheat(turf/T)
	var/obj/structure/farming/plant/wheat/P = new(T)
	P.stage = P.readyStageMin
	return P

/proc/farm_count_plants(x1, y1, x2, y2)
	. = 0
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		for (var/obj/structure/farming/plant/P in T)
			.++

/proc/farm_probe_run()
	// Swaths
	var/list/three = farm_swath(locate(5, 5, 1), EAST, 3)
	var/turf/s1 = locate(5, 4, 1)
	var/turf/s2 = locate(5, 6, 1)
	farm_check(three.len == 3 && (s1 in three) && (s2 in three), "a three-tile swath runs across the way of travel")
	var/list/five = farm_swath(locate(5, 5, 1), NORTH, 5)
	var/turf/f1 = locate(3, 5, 1)
	var/turf/f2 = locate(7, 5, 1)
	farm_check(five.len == 5 && (f1 in five) && (f2 in five), "a five-tile swath reaches two tiles each side")

	// Seed drill: sows only while hitched and closed, from its box, and feeds the soil.
	farm_field(2, 2, 6, 4)
	var/obj/structure/closet/crate/cart/seed_drill/D = new(locate(3, 3, 1))
	var/obj/item/stack/farming/seeds/wheat/seed = new(D, 5)
	D.opened = FALSE
	farm_check(D.drill(EAST) == 0, "an unhitched drill sows nothing")
	var/mob/living/simple_animal/horse/H = new(locate(4, 3, 1))
	D.hitched_to = H
	var/mob/living/human/farmer = new(locate(2, 3, 1))
	var/obj/item/weapon/reagent_containers/glass/bucket/fertilizer = new(get_turf(farmer))
	farmer.put_in_active_hand(fertilizer)
	fertilizer.reagents.add_reagent("superphosphate", 70)
	fertilizer.attack_self(farmer)
	D.attackby(fertilizer, farmer)
	farm_check(!D.opened && !fertilizer.is_open_container() && fertilizer.reagents.get_reagent_amount("superphosphate") == 70 && !D.reagents.total_volume, "a sealed fertilizer bucket cannot fill the drill")
	fertilizer.attack_self(farmer)
	D.attackby(fertilizer, farmer)
	farm_check(!D.opened && fertilizer.is_open_container() && fertilizer.reagents.get_reagent_amount("superphosphate") == 10 && D.reagents.get_reagent_amount("superphosphate") == 60, "an open bucket fills only the hopper space without opening the seed box")
	D.attackby(fertilizer, farmer)
	farm_check(fertilizer.reagents.get_reagent_amount("superphosphate") == 10 && D.reagents.get_reagent_amount("superphosphate") == 60, "a full hopper leaves the remaining fertilizer in the bucket")
	var/turf/floor/dirt/ploughed/F = locate(3, 2, 1)
	F.soil_nutrition = 50
	farm_check(D.drill(EAST) == 3, "a hitched drill sows the three tiles of its swath")
	farm_check(farm_count_plants(3, 2, 3, 4) == 3 && seed.amount == 2, "each tile takes one seed from the box")
	farm_check(F.soil_nutrition >= 80, "superphosphate from the hopper feeds the soil it sows")
	farm_check(D.drill(EAST) == 0, "sown tiles are not sown again")
	D.forceMove(locate(4, 3, 1))
	farm_check(D.drill(EAST) == 2 && QDELETED(seed), "the drill stops when its box runs out of seed")
	// A roof covers the center only; turnips can still grow on both sides.
	farm_field(5, 5, 5, 7)
	var/turf/covered = locate(5, 6, 1)
	new /obj/roof(covered)
	D.forceMove(covered)
	var/obj/item/stack/farming/seeds/turnip/turnips = new(D, 3)
	farm_check(turnips.planting_error(covered) && !turnips.planting_error(locate(5, 5, 1)) && !turnips.planting_error(locate(5, 7, 1)), "only the covered center rejects turnips")
	farm_check(D.drill(EAST) == 2, "one unsuitable plot does not skip the rest of the swath")
	farm_check(!(locate(/obj/structure/farming/plant) in covered) && farm_count_plants(5, 5, 5, 7) == 2 && turnips.amount == 1, "only the two suitable plots take a seed")

	D.opened = TRUE

	// Reaping machine: reaps ripe crops into its box, never unripe or trees.
	farm_field(8, 2, 10, 4)
	var/obj/structure/closet/crate/cart/reaper/R = new(locate(9, 3, 1))
	R.opened = FALSE
	farm_ripe_wheat(locate(9, 2, 1))
	farm_ripe_wheat(locate(9, 3, 1))
	var/obj/structure/farming/plant/wheat/green = new(locate(9, 4, 1))
	green.stage = 1
	R.hitched_to = H
	farm_check(farm_machine_reap(R, EAST, 3, R.storagecap) == 2, "the reaper takes the two ripe crops of its swath")
	farm_check(!QDELETED(green), "an unripe crop is left standing")
	var/held = 0
	for (var/obj/item/I in R)
		held++
	farm_check(held >= 4, "seed and crop go into the reaper's box")

	// Scythe sweep reaps the ripe crops either side.
	farm_field(2, 8, 4, 10)
	var/obj/structure/farming/plant/wheat/W1 = farm_ripe_wheat(locate(3, 8, 1))
	var/obj/structure/farming/plant/wheat/W2 = farm_ripe_wheat(locate(3, 9, 1))
	var/obj/structure/farming/plant/wheat/W3 = farm_ripe_wheat(locate(3, 10, 1))
	var/mob/living/simple_animal/horse/reaper_man = new(locate(2, 9, 1))
	var/list/sweep = scythe_sweep_targets(W2, reaper_man)
	farm_check(sweep.len == 2 && (W1 in sweep) && (W3 in sweep), "a scythe stroke also takes the ripe crops either side of the one struck")
	var/obj/item/weapon/material/scythe/old/S = new(locate(1, 1, 1))
	farm_check(istype(S), "the wooden-handled scythe can be made")

	// Gang plough: ploughs a three-tile swath of grass or dirt.
	var/obj/structure/closet/crate/rover_trailer/gang_plough/G = new(locate(12, 8, 1))
	farm_check(G.plough_swath(NORTH) == 3, "the gang plough ploughs three tiles")
	var/turf/side = locate(11, 8, 1)
	farm_check(istype(side, /turf/floor/dirt/ploughed), "the ploughed tiles are fields")
	farm_check(G.plough_swath(NORTH) == 0, "fields are not ploughed again")

	// Combine: five tiles wide into its tank.
	farm_field(8, 12, 12, 12)
	for (var/x = 8 to 12)
		farm_ripe_wheat(locate(x, 12, 1))
	var/obj/structure/closet/crate/rover_trailer/combine/C = new(locate(10, 12, 1))
	C.opened = FALSE
	farm_check(farm_machine_reap(C, NORTH, 5, C.storagecap) == 5, "the combine reaps a five-tile swath")

	// Superphosphate reaction
	var/datum/chemical_reaction/superphosphate/SR = new
	farm_check(SR.required_reagents["bone_ash"] == 2 && SR.required_reagents["sacid"] == 1 && SR.result == "superphosphate", "superphosphate comes from bone ash and sulphuric acid")

/proc/farm_reaper_ground_piles()
	farm_field(8, 7, 10, 7)
	var/turf/plot = locate(9, 7, 1)
	var/obj/structure/closet/crate/cart/reaper/R = new(locate(8, 7, 1))
	var/mob/living/simple_animal/horse/H = new(plot)
	var/obj/structure/farming/plant/hemp/P = new(plot)
	P.stage = P.readyStageMin
	P.plant_nutrition = 50 // deterministic base harvest
	var/obj/item/stack/farming/seeds/hemp/old_seed = new(plot, 5)
	var/obj/item/stack/material/hemp/old_hemp = new(plot, 3)
	R.opened = FALSE
	farm_check(R.hitch_to(H), "the closed reaper hitches to a real draft horse")
	H.set_dir(EAST)
	farm_check(H.Move(locate(10, 7, 1), EAST), "the draft horse steps onto the next plot")
	farm_check(R.loc == plot && QDELETED(P), "the horse's move pulls the reaper into the plot and cuts the ripe hemp")
	var/obj/item/stack/farming/seeds/hemp/new_seed = locate() in R
	var/obj/item/stack/material/hemp/new_hemp = locate() in R
	farm_check(old_seed.loc == plot && old_seed.amount == 5 && new_seed?.amount == 2, "the box takes its two new seeds and leaves the five old seeds (box [new_seed?.amount], ground [old_seed.amount])")
	farm_check(old_hemp.loc == plot && old_hemp.amount == 3 && new_hemp?.amount == 1, "the box takes its one new hemp and leaves the three old hemp (box [new_hemp?.amount], ground [old_hemp.amount])")

	// When the box is full, the same swath may cut but must leave the crop on the ground.
	var/turf/next_plot = locate(10, 7, 1)
	var/obj/structure/farming/plant/hemp/Q = new(next_plot)
	Q.stage = Q.readyStageMin
	Q.plant_nutrition = 50
	R.storagecap = R.contents.len
	farm_check(H.Move(locate(11, 7, 1), EAST) && R.loc == next_plot && QDELETED(Q), "the full reaper still cuts the next crop")
	var/obj/item/stack/farming/seeds/hemp/overflow_seed = locate() in next_plot
	var/obj/item/stack/material/hemp/overflow_hemp = locate() in next_plot
	farm_check(overflow_seed?.amount == 2 && overflow_hemp?.amount == 1, "a full box leaves both new seeds and the hemp on the plot")
