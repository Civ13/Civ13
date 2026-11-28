/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 40
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/flora_probe
	flora_regrowth = TRUE
/obj/map_metadata/flora_probe/New()
	return
/mob/living/human/flora_probe/New()
	icon_update = FALSE // no species: skip body overlays when held items change
	return
var/flora_failures = 0
var/flora_runtime_error = FALSE
/proc/flora_check(condition, label)
	if (!condition)
		flora_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	flora_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/flora_probe
		season = "SUMMER"
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(40, 40, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		flora_site_checks()
		flora_plant_checks()
		flora_seed_coverage_checks()
		flora_palm_checks()
		flora_stump_checks()
		flora_clearance_checks()
		flora_persistence_checks()
	catch(var/exception/e)
		flora_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = flora_failures, "runtime_error" = flora_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/flora_new_worker()
	var/datum/flora_regrowth/F = new
	F.enabled = TRUE
	F.started_at = world.time - 10 MINUTES
	return F

/proc/flora_site_checks()
	var/datum/flora_regrowth/F = flora_new_worker()
	var/turf/T = locate(20, 20, 1)
	flora_check(isnull(F.plant_site_error(T)), "open outdoor grass is a wild plant site")
	var/obj/structure/S = new /obj/structure(locate(22, 20, 1))
	flora_check(F.plant_site_error(T) == "settled", "a built structure within three tiles keeps plants away")
	qdel(S)
	var/turf/P = locate(18, 21, 1)
	P = P.ChangeTurf(/turf/floor/dirt/ploughed, FALSE, FALSE)
	flora_check(F.plant_site_error(T) == "settled", "a nearby field keeps plants away")
	P.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	var/obj/structure/wild/smallbush/B = new(locate(21, 21, 1))
	flora_check(isnull(F.plant_site_error(T)), "wild bushes nearby do not count as a settlement")
	qdel(B)
	var/obj/roof/R = new(locate(19, 19, 1))
	flora_check(F.plant_site_error(T) == "settled", "a roof nearby keeps plants away")
	qdel(R)
	var/obj/item/I = new /obj/item(T)
	flora_check(F.plant_site_error(T) == "occupied", "a tile with an item is refused")
	qdel(I)
	var/area/A = get_area(T)
	A.location = AREA_INSIDE
	flora_check(F.plant_site_error(T) == "habitat", "indoor areas are refused")
	A.location = AREA_OUTSIDE
	var/turf/W = locate(2, 2, 1)
	W = W.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	flora_check(F.plant_site_error(W) == "ground", "water is refused")
	W.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/flora_plant_checks()
	var/datum/flora_regrowth/F = flora_new_worker()
	wild_plant_list = list()
	F.started_at = world.time
	flora_check(F.cycle() == 0 && !wild_plant_list.len, "nothing grows during warm-up")
	F.started_at = world.time - 10 MINUTES
	F.cycle()
	flora_check(F.plant_target == 4, "target is 2.5 plants per 1000 tiles of habitat (1600 tiles -> 4), got [F.plant_target]")
	flora_check(wild_plant_list.len == 4, "a cycle grows plants up to the target, got [wild_plant_list.len]")
	F.cycle()
	flora_check(wild_plant_list.len == 4, "no plants grow above the target")
	var/all_fit = TRUE
	for (var/obj/structure/farming/plant/P in wild_plant_list)
		if (!P.wild || !P.readyHarvest() || !("temperate" in P.biomes) || !(season in P.seasons) || !istype(get_turf(P), /turf/floor/grass) || !findtext(P.name, "wild "))
			all_fit = FALSE
	flora_check(all_fit, "wild plants are ripe, named wild, on grass and suit the biome and season")
	var/obj/structure/farming/plant/P = wild_plant_list[1]
	var/stage_before = P.stage
	var/water_before = P.water
	P.growth()
	flora_check(P.stage == stage_before && P.water == water_before, "a wild plant does not grow or dry out")
	// Harvest returns produce and seeds like a farmed crop.
	var/turf/PT = get_turf(P)
	var/obj/structure/farming/plant/wheat/H = new(locate(5, 5, 1))
	H.make_wild()
	var/items_before = 0
	for (var/obj/item/I in H.loc)
		items_before++
	H.spawn_seeds()
	H.spawn_produce()
	var/items_after = 0
	for (var/obj/item/I in H.loc)
		items_after++
	flora_check(items_after > items_before, "harvesting a wild plant gives produce and seeds")
	qdel(H)
	flora_check(!(H in wild_plant_list), "a destroyed wild plant leaves the registry")
	for (var/obj/item/I in locate(5, 5, 1))
		qdel(I)
	// Winter withers plants that are out of season.
	season = "WINTER"
	F.wither_plants()
	var/out_of_season = 0
	for (var/obj/structure/farming/plant/W in wild_plant_list)
		if (!(season in W.seasons))
			out_of_season++
	flora_check(out_of_season == 0, "out-of-season wild plants wither")
	season = "SUMMER"
	flora_check(PT != null, "plant tile existed")
	for (var/obj/structure/farming/plant/W in wild_plant_list.Copy())
		qdel(W)
	// More than one scan budget of in-season plants must not hide later plants.
	for (var/i = 1, i <= 32, i++)
		var/obj/structure/farming/plant/wheat/retained = new(locate(6, 6, 1))
		retained.make_wild()
		retained.seasons = list("SUMMER")
	var/obj/structure/farming/plant/wheat/expired = new(locate(6, 6, 1))
	expired.make_wild()
	expired.seasons = list("WINTER")
	F.wither_plants()
	flora_check(!QDELETED(expired), "bounded first scan leaves the later plant")
	F.wither_plants()
	flora_check(QDELETED(expired), "later out-of-season plant is visited on the next scan")
	flora_check(wild_plant_list.len == 32, "in-season plants remain registered")
	for (var/obj/structure/farming/plant/W in wild_plant_list.Copy())
		qdel(W)

/proc/flora_seed_coverage_checks()
	var/turf/T = locate(8, 8, 1)
	var/area/A = get_area(T)
	var/turf/C = locate(9, 9, 1)
	C = C.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
	var/area/caribbean/void/caves/cave = new
	cave.contents += C
	var/datum/flora_regrowth/F = flora_new_worker()
	flora_check(isnull(F.plant_site_error(C)), "natural cave soil admits wild plants")
	var/list/surface = wild_plant_pool()
	var/list/deep = wild_cave_plant_pool()
	var/list/full = list()
	for (var/path in (surface + deep))
		full[path] = 1
	for (var/seed_path in subtypesof(/obj/item/stack/farming/seeds))
		var/obj/item/stack/farming/seeds/S = new seed_path(null)
		var/plant_path = text2path("/obj/structure/farming/plant/[S.plant]")
		A.climate = "temperate"
		if (S.plant == "tree")
			flora_check(seed_path in foraging_finds(T, "seeds"), "tree seed has renewable foraging without a wild seedling")
		else
			var/underground = (plant_path in deep)
			// Make this species the only one not already represented. Production
			// selection still has to accept its real climate, season and habitat.
			var/list/counts = full.Copy()
			counts -= plant_path
			if (S.biomes.len)
				A.climate = S.biomes[1]
			season = SEASON_SUMMER
			var/turf/site = underground ? C : T
			var/obj/structure/farming/plant/P = F.grow_plant(site, counts)
			var/valid = P && P.type == plant_path && P.wild && P.readyHarvest()
			flora_check(valid, "[S.plant] has a ripe wild source in its habitat")
			if (valid)
				P.spawn_seeds()
				P.spawn_produce()
				if (S.plant == "herbs")
					flora_check((locate(/obj/item/stack/medical/advanced/herbs) in site), "wild herbs yield plantable herbs instead of placeholder seeds")
				else
					flora_check((locate(seed_path) in site), "wild [S.plant] returns its matching seed")
			if (P)
				qdel(P)
			for (var/obj/item/I in site)
				qdel(I)
		qdel(S)
	A.climate = "jungle"
	flora_check(/obj/item/stack/farming/seeds/tea in foraging_finds(T, "seeds"), "tea can be foraged in jungle")
	A.climate = "temperate"
	flora_check(!(/obj/item/stack/farming/seeds/tea in foraging_finds(T, "seeds")) && (/obj/item/stack/farming/seeds/flax in foraging_finds(T, "seeds")), "temperate seed searches offer flax, not tea")
	var/list/cave_seeds = foraging_finds(C, "seeds")
	flora_check(cave_seeds.len == 2 && (/obj/item/stack/farming/seeds/cave_wheat in cave_seeds) && (/obj/item/stack/farming/seeds/plump_helmet in cave_seeds), "natural cave soil offers exactly the two cave seed types")
	flora_check(!(/obj/item/stack/farming/seeds/cave_wheat in foraging_finds(T, "seeds")), "cave wheat seeds do not appear on open surface soil")
	A.contents += C
	C.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/flora_palm_checks()
	var/turf/T = locate(15, 15, 1)
	var/mob/living/human/flora_probe/H = new(T)
	var/obj/structure/wild/palm/P = new(locate(16, 15, 1))
	var/obj/item/knife = new(H)
	var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/pot = new(H)
	var/obj/item/replacement = new(H)
	H.r_hand = knife
	H.l_hand = replacement
	var/datum/epoch = persistence_admission_identity
	flora_check(!P.finish_sap_extraction(H, knife, pot, TRUE, epoch) && !QDELETED(replacement) && !P.cooldown_sap, "replaced pot cannot be consumed or yield sap")
	H.l_hand = pot
	var/datum/old_epoch = new
	flora_check(!P.finish_sap_extraction(H, knife, pot, TRUE, old_epoch) && !QDELETED(pot), "changed persistence identity cancels extraction")
	flora_check(P.finish_sap_extraction(H, knife, pot, TRUE, epoch) && QDELETED(pot) && P.cooldown_sap, "valid extraction consumes the retained pot and claims cooldown")
	var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot/second = new(H)
	H.l_hand = second
	flora_check(!P.finish_sap_extraction(H, knife, second, TRUE, epoch) && !QDELETED(second), "a competing extraction cannot consume a second pot")
	qdel(P)
	qdel(H)

/proc/flora_stump_checks()
	var/datum/flora_regrowth/F = flora_new_worker()
	regrowing_stump_list = list()
	var/turf/T = locate(10, 30, 1)
	var/obj/structure/wild/tree/live_tree/pine/tree = new(T)
	tree.health = 0
	tree.try_destroy()
	var/obj/structure/wild/tree_stump/regrowing/S = locate() in T
	flora_check(S && S.regrow_type == /obj/structure/wild/tree/live_tree/pine, "a chopped pine leaves a stump that remembers it")
	flora_check(S && (S in regrowing_stump_list), "the stump registers for regrowth")
	var/turf/T2 = locate(12, 30, 1)
	var/obj/structure/wild/tree/live_tree/burnt = new(T2)
	qdel(burnt)
	flora_check(!(locate(/obj/structure/wild/tree_stump) in T2), "a tree destroyed at full health (fire, shell, load) leaves no stump")
	var/obj/structure/wild/smallbush/bush = new(T2)
	bush.health = 0
	bush.try_destroy()
	flora_check(!(locate(/obj/structure/wild/tree_stump) in T2), "bushes leave no stump")
	map.stump_regrowth_minutes = 1 // every visit regrows
	season = "WINTER"
	F.regrow_stumps()
	flora_check(!QDELETED(S) && (locate(/obj/structure/wild/tree_stump/regrowing) in T), "stumps do not regrow in winter")
	season = "SUMMER"
	var/obj/structure/blocker = new /obj/structure(T)
	blocker.density = FALSE
	F.regrow_stumps()
	flora_check(!QDELETED(S), "a stump under a non-dense structure does not regrow")
	qdel(blocker)
	var/list/items = list()
	for (var/i = 1, i <= 33, i++)
		var/obj/item/created = new(T)
		items += created
	F.regrow_stumps()
	var/obj/structure/wild/tree/live_tree/pine/back = locate() in T
	flora_check(QDELETED(S) && back && !(locate(/obj/structure/wild/tree_stump) in T), "the stump ignores itself and regrows despite harmless items")
	for (var/obj/item/I in items)
		qdel(I)
	flora_check(!(S in regrowing_stump_list), "the regrown stump leaves the registry")
	flora_check(F.trees_regrown == 1, "regrown trees are counted")
	var/obj/structure/wild/palm/palm = new(T2)
	palm.health = 0
	palm.try_destroy()
	var/obj/structure/wild/tree_stump/regrowing/S2 = locate() in T2
	flora_check(S2 && S2.regrow_type == /obj/structure/wild/palm, "a chopped palm leaves a palm stump")
	S2.health = 0
	S2.try_destroy()
	flora_check(!(locate(/obj/structure/wild/tree_stump) in T2), "chopping a stump clears it without another stump")
	var/turf/T3 = locate(20, 30, 1)
	var/obj/structure/wild/tree_stump/regrowing/S3 = new(T3)
	S3.health = 0
	S3.try_destroy()
	var/obj/item/stack/material/wood/stump_logs = locate() in T3
	flora_check(stump_logs && stump_logs.amount == 2, "clearing a stump gives two logs from its roots")
	if (stump_logs)
		qdel(stump_logs)
	var/obj/structure/wild/tree_stump/mapped = new(T3)
	var/obj/item/stack/material/wood/dug = mapped.drop_stump_wood()
	flora_check(dug && dug.amount == 2 && !mapped.drop_stump_wood(), "a mapped stump gives its root wood once")
	if (dug)
		qdel(dug)
	qdel(mapped)
	map.stump_regrowth_minutes = 240
	qdel(back)

/proc/flora_clearance_checks()
	var/datum/flora_regrowth/F = flora_new_worker()
	regrowing_stump_list = list()
	var/turf/far = locate(36, 10, 1)
	flora_check(!tree_site_crowded(far), "open grass is not crowded")
	var/turf/rock = locate(30, 10, 1)
	rock.ChangeTurf(/turf/wall/rockwall, FALSE, FALSE)
	flora_check(tree_site_crowded(locate(32, 10, 1)) && tree_site_crowded(locate(32, 12, 1)), "two tiles from a cave wall, straight or diagonal, is crowded")
	flora_check(!tree_site_crowded(locate(33, 10, 1)), "three tiles from a cave wall is clear")
	rock.ChangeTurf(/turf/floor/dirt/underground, FALSE, FALSE)
	flora_check(tree_site_crowded(locate(32, 10, 1)), "underground rock crowds trees too")
	var/turf/floor/near_rock = locate(31, 10, 1)
	near_rock.plant_tree(/obj/structure/wild/tree/live_tree)
	flora_check(!(locate(/obj/structure/wild/tree) in near_rock), "map seeding plants no tree beside underground rock")
	var/turf/floor/open = locate(36, 12, 1)
	open.plant_tree(/obj/structure/wild/tree/live_tree)
	var/obj/structure/wild/tree/seeded = locate() in open
	flora_check(seeded, "map seeding still plants trees on open ground")
	if (seeded)
		qdel(seeded)
	rock.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	flora_check(!tree_site_crowded(locate(32, 10, 1)), "grass where the rock was no longer crowds")
	var/turf/door_turf = locate(30, 20, 1)
	var/obj/structure/simple_door/door = new(door_turf)
	var/turf/stump_turf = locate(32, 21, 1)
	var/obj/structure/wild/tree_stump/regrowing/S = new(stump_turf)
	flora_check(tree_site_crowded(stump_turf), "two tiles from a door is crowded")
	map.stump_regrowth_minutes = 1
	F.regrow_stumps()
	flora_check(!QDELETED(S) && !(locate(/obj/structure/wild/tree) in stump_turf), "a stump beside a door does not regrow")
	qdel(door)
	var/obj/covers/saloon_door/saloon = new(door_turf)
	flora_check(tree_site_crowded(stump_turf), "a doorway cover counts as a door")
	qdel(saloon)
	F.regrow_stumps()
	flora_check(QDELETED(S) && (locate(/obj/structure/wild/tree) in stump_turf), "the stump regrows once the door is gone")
	flora_check(!tree_clearance_type(/obj/structure/wild/smallbush) && tree_clearance_type(/obj/structure/wild/palm) && tree_clearance_type(/obj/structure/wild/jungle/acacia), "bushes are not trees; palms and acacias are")
	map.stump_regrowth_minutes = 240
	for (var/obj/structure/wild/W in stump_turf)
		qdel(W)

/proc/flora_persistence_checks()
	var/obj/structure/wild/tree_stump/regrowing/S = new(locate(30, 30, 1))
	S.regrow_type = /obj/structure/wild/jungle/medpine
	var/list/saved = S.get_saved_vars()
	flora_check(("regrow_type" in saved), "the stump saves the tree it regrows as")
	regrowing_stump_list -= S
	S.after_load()
	flora_check((S in regrowing_stump_list), "a loaded stump registers again")
	S.regrow_type = null
	S.after_load()
	flora_check(S.regrow_type == /obj/structure/wild/tree/live_tree, "a missing regrow type falls back to a broadleaf tree")
	qdel(S)
	var/obj/structure/farming/plant/oat/P = new(locate(31, 31, 1))
	P.make_wild()
	var/list/plant_saved = P.get_saved_vars()
	flora_check(("wild" in plant_saved) && ("stage" in plant_saved), "a wild plant saves its wild flag and stage")
	wild_plant_list -= P
	P.after_load()
	flora_check((P in wild_plant_list), "a loaded wild plant registers again")
	qdel(P)
	var/datum/flora_regrowth/F = new
	flora_check(F.persistence_runtime_var("plant_fit") && F.persistence_runtime_var("enabled") && !F.should_save, "worker state is runtime only")
	flora_check(map.persistence_runtime_var("flora_regrowth") && map.persistence_runtime_var("stump_regrowth_minutes"), "map flora policy is not saved")
	var/obj/map_metadata/nomads/N = /obj/map_metadata/nomads
	var/obj/map_metadata/M = /obj/map_metadata
	flora_check(initial(N.flora_regrowth) && !initial(M.flora_regrowth), "nomads maps opt in; other maps do not")
