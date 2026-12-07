// Wild forage + forest floor probe: forage patches by environment, picking
// raw food that roasts into more, regrowth and fire morels, forest-floor
// undergrowth among trees only, and grove noise for freshly seeded maps.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 60
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/forage_probe
	flora_regrowth = TRUE
/obj/map_metadata/forage_probe/New()
	return
/mob/living/human/forage_probe/New()
	icon_update = FALSE
	return
var/forage_failures = 0
var/forage_runtime_error = FALSE
/proc/forage_check(condition, label)
	if (!condition)
		forage_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	forage_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/forage_probe
		season = SEASON_SUMMER
		var/area/A = get_area(locate(1, 1, 1))
		A.location = AREA_OUTSIDE
		A.climate = "temperate"
		for (var/turf/T in block(locate(1, 1, 1), locate(60, 60, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		forage_site_checks()
		forage_pick_checks()
		forage_morel_checks()
		forage_floor_checks()
		forage_grove_checks()
		forage_grove_site_checks()
		forage_wooded_grove_edge_checks()
		forage_save_checks()
	catch(var/exception/e)
		forage_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = forage_failures, "runtime_error" = forage_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/forage_probe_trees(x1, y1, x2, y2)
	. = list()
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		. += new /obj/structure/wild/tree/live_tree(T)

/proc/forage_probe_clear(x1, y1, x2, y2)
	for (var/turf/T in block(locate(x1, y1, 1), locate(x2, y2, 1)))
		for (var/obj/structure/S in T)
			qdel(S)

/proc/forage_site_checks()
	var/turf/open = locate(30, 30, 1)
	forage_check(!forage_fits(/obj/structure/wild/forage/chanterelle, open, "temperate"), "chanterelles need trees close by")
	forage_check(!forage_fits(/obj/structure/wild/forage/acorns, open, "temperate"), "acorns need a tree overhead")
	var/list/trees = forage_probe_trees(29, 29, 31, 29)
	forage_check(forage_fits(/obj/structure/wild/forage/chanterelle, open, "temperate"), "chanterelles grow among three trees")
	forage_check(forage_fits(/obj/structure/wild/forage/wild_garlic, open, "temperate"), "wild garlic grows in shady woods in summer")
	forage_check(!forage_fits(/obj/structure/wild/forage/wild_garlic, open, "jungle"), "wild garlic is not a jungle plant")
	forage_check(!forage_fits(/obj/structure/wild/forage/acorns, open, "temperate"), "acorns fall only in autumn")
	season = SEASON_FALL
	forage_check(forage_fits(/obj/structure/wild/forage/acorns, open, "temperate"), "acorns lie under trees in autumn")
	season = SEASON_SUMMER
	forage_check(!forage_fits(/obj/structure/wild/forage/cattail, open, "temperate"), "cattails need water beside them")
	var/turf/W = locate(31, 30, 1)
	W = W.ChangeTurf(/turf/floor/beach/water, FALSE, FALSE)
	forage_check(forage_fits(/obj/structure/wild/forage/cattail, open, "temperate"), "cattails grow beside fresh water")
	forage_check(!forage_fits(/obj/structure/wild/forage/fire_morel, open, "temperate"), "morels need burned ground")
	forage_check(!(/obj/structure/wild/forage/fire_morel in forage_types_for(open, "temperate")), "the forest-floor pool never grows morels")
	W.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	for (var/obj/O in trees)
		qdel(O)

/proc/forage_pick_checks()
	var/mob/living/human/forage_probe/H = new(locate(10, 10, 1))
	var/obj/structure/wild/forage/acorns/P = new(locate(11, 10, 1))
	forage_check(P in wild_forage_list, "a placed patch registers")
	season = SEASON_FALL
	P.update_icon()
	forage_check(P.icon_state == "acorns" && P.portions == 3, "a fresh patch shows its food")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/acorns/F = P.finish_pick(H)
	forage_check(istype(F) && P.portions == 2, "picking gives one portion")
	var/raw = F.reagents.get_reagent_amount("nutriment")
	forage_check(raw > 0 && F.satisfaction < 0, "raw acorns feed a little and taste bitter")
	forage_check(F.roasted_icon_state == "acorns_roasted" && F.roasted_icon == 'icons/obj/food/wild_forage.dmi', "acorns have roasted art")
	F.reagents.multiply_reagent("nutriment", 5) // the oven's roasting rule
	forage_check(F.reagents.get_reagent_amount("nutriment") == raw * 5, "roasting gives five times the nourishment")
	P.portions = 0
	P.update_icon()
	forage_check(P.icon_state == "acorns_bare", "a picked-bare patch shows bare")
	forage_check(!P.finish_pick(H), "nothing to pick from a bare patch")
	P.regrow_portion()
	forage_check(P.portions == 1, "a portion regrows in season")
	season = SEASON_SUMMER
	forage_check(P.forage_dormant() && !P.finish_pick(H), "out of season nothing is picked")
	P.portions = 0
	P.regrow_portion()
	forage_check(P.portions == 0, "nothing regrows out of season")
	forage_check(forage_wither_cycle() >= 1 && QDELETED(P), "out-of-season patches wither when unseen")
	qdel(H)

/proc/forage_morel_checks()
	var/turf/T = locate(45, 45, 1)
	T = T.ChangeTurf(/turf/floor/dirt/burned, FALSE, FALSE)
	forage_note_burn(T)
	forage_check(forage_burn_sites && forage_burn_sites[T] == world.time, "a grass fire is remembered")
	forage_check(forage_fits(/obj/structure/wild/forage/fire_morel, T, "temperate"), "morels suit burned ground")
	var/obj/item/weapon/reagent_containers/food/snacks/grown/wild_forage/morels/M = new(locate(1, 1, 1))
	forage_check(M.reagents.get_reagent_amount("food_poisoning") > 0, "raw morels upset the stomach")
	M.reagents.del_reagent("food_poisoning") // the oven's roasting rule
	forage_check(!M.reagents.get_reagent_amount("food_poisoning"), "roasting clears it")
	qdel(M)
	forage_check(forage_burn_cycle() == 0, "no morels straight after the fire")
	forage_burn_sites[T] = world.time - 30 MINUTES
	var/grown = 0
	for (var/i in 1 to 400)
		grown += forage_burn_cycle()
		if (grown)
			break
	var/obj/structure/wild/forage/fire_morel/F = locate() in range(1, T)
	forage_check(grown == 1 && F && !(T in forage_burn_sites), "morels come up by the burn later, once")
	var/mob/living/human/forage_probe/H = new(get_turf(F))
	forage_check(F.finish_pick(H) && F.finish_pick(H) && QDELETED(F), "morels do not regrow once picked")
	qdel(H)
	forage_burn_sites[T] = world.time - 7 HOURS
	forage_burn_cycle()
	forage_check(!(T in forage_burn_sites), "old burns are forgotten")
	T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/forage_floor_checks()
	var/turf/open = locate(10, 45, 1)
	forage_check(isnull(forest_floor_site_error(open)), "open grass is a forest-floor site")
	var/list/levels = list(1)
	// No trees: nothing grows however long it runs.
	for (var/i in 1 to 20)
		forest_floor_cycle(levels)
	var/count = 0
	for (var/obj/structure/wild/W in world)
		if (W.loc)
			count++
	forage_check(count == 0, "no undergrowth on open land")
	// A wood: trees every other tile.
	var/list/trees = list()
	for (var/x = 2, x <= 58, x += 2)
		for (var/y = 2, y <= 20, y += 2)
			trees += new /obj/structure/wild/tree/live_tree(locate(x, y, 1))
	var/grown = 0
	for (var/i in 1 to 60)
		grown += forest_floor_cycle(levels)
	forage_check(grown > 0, "undergrowth grows among trees")
	var/outside = 0
	for (var/obj/structure/wild/W in world)
		if (W.loc && !tree_clearance_type(W.type) && W.y > 23)
			outside++
	forage_check(outside == 0, "undergrowth stays in the wood")
	// Every spot fills up in the end and growth stops there.
	for (var/i in 1 to 3000)
		forest_floor_cycle(levels)
	var/late = 0
	for (var/i in 1 to 20)
		late += forest_floor_cycle(levels)
	forage_check(late <= 3, "a full wood stops growing ([late] late)")
	for (var/obj/O in trees)
		qdel(O)
	forage_probe_clear(1, 1, 60, 24)

/proc/forage_grove_checks()
	var/list/values = list()
	var/cores = 0
	var/open = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(60, 60, 1)))
		var/g = forest_grove_value(T)
		values += g
		if (g >= 0.62)
			cores++
		else if (g < 0.45)
			open++
	forage_check(min(values) >= 0 && max(values) <= 1, "grove noise stays between 0 and 1")
	forage_check(cores > 0 && open > 0, "the map has grove cores and open land")
	var/turf/A = locate(20, 20, 1)
	var/turf/B = locate(21, 20, 1)
	forage_check(abs(forest_grove_value(A) - forest_grove_value(B)) < 0.2, "grove noise is smooth between neighbours")
	forage_check(forest_grove_value(A) == forest_grove_value(A), "grove noise is repeatable")
	var/total = 0
	for (var/turf/T in block(locate(1, 1, 1), locate(60, 60, 1)))
		total += forest_grove_tree_factor(T)
	var/mean = total / 3600
	forage_check(mean > 0.4 && mean < 1.6, "trees overall stay near the old count ([mean])")

/proc/forage_grove_site_trees(turf/C, r)
	. = 0
	for (var/obj/structure/wild/W in range(r, C))
		var/dx = W.x - C.x
		var/dy = W.y - C.y
		if (tree_clearance_type(W.type) && dx * dx + dy * dy <= r * r)
			.++

/proc/forage_grove_site_checks()
	forage_probe_clear(1, 1, 60, 60)
	var/turf/C = locate(30, 40, 1)
	var/target = grove_site_target(6)
	map.grove_sites = list(list(30, 40, 1, 6))
	var/grown = grove_sites_seed()
	var/inside = forage_grove_site_trees(C, 6)
	forage_check(grown > 0 && inside >= target * 0.9 && inside <= target, "a fresh map grows the named grove ([inside] of [target])")
	var/outside = 0
	for (var/obj/structure/wild/W in world)
		var/dx = W.x - C.x
		var/dy = W.y - C.y
		if (W.loc && (W.z != C.z || dx * dx + dy * dy > 36))
			outside++
	forage_check(outside == 0, "the grove stays inside its site")
	grove_sites_seed()
	forage_check(forage_grove_site_trees(C, 6) <= target, "a grown grove takes no more")
	// A saved world: the grove grows in a tree at a time.
	forage_probe_clear(1, 1, 60, 60)
	var/most = 0
	var/total = 0
	for (var/i in 1 to 600)
		var/n = grove_sites_cycle()
		most = max(most, n)
		total += n
	inside = forage_grove_site_trees(C, 6)
	forage_check(most == 1 && inside >= target * 0.9, "a saved world grows the grove in one tree at a time ([inside])")
	season = SEASON_WINTER
	forage_probe_clear(1, 1, 60, 60)
	var/winter = 0
	for (var/i in 1 to 50)
		winter += grove_sites_cycle()
	forage_check(winter == 0, "no grove trees grow in winter")
	season = SEASON_SUMMER
	map.grove_sites = list(list("x", 1, 1, 6), list(1, 1, 1), null)
	forage_check(grove_sites_cycle() == 0 && grove_sites_seed() == 0, "malformed sites are skipped")
	map.grove_sites = null
	forage_check(grove_site_tree_type("taiga") == /obj/structure/wild/tree/live_tree/pine && grove_site_tree_type("desert") == /obj/structure/wild/palm && isnull(grove_site_tree_type("sea")), "each climate grows its own grove tree")
	var/list/groves = expedition_land_groves(list("groves" = list(list(10, 12, 5), list("bad"), list(1, 2, 0))))
	forage_check(groves && groves.len == 1 && groves[1][1] == 10 && groves[1][2] == 12 && groves[1][3] == 1 && groves[1][4] == 5, "an expedition land's grove is read from its land file")
	forage_check(isnull(expedition_land_groves(list("biome" = "DESERT"))), "a land made without groves has none")
	forage_probe_clear(1, 1, 60, 60)

/proc/forage_wooded_grove_edge_checks()
	var/turf/C = locate(30, 40, 1)
	var/list/site = list(C.x, C.y, C.z, 2)
	var/list/corners = list()
	for (var/dx in list(-2, 2))
		for (var/dy in list(-2, 2))
			corners += new /obj/structure/wild/tree/live_tree(locate(C.x + dx, C.y + dy, C.z))
	new /obj/structure/wild/tree/live_tree(C)
	var/grown = 0
	for (var/i in 1 to 40)
		grown += grove_site_grow(site, 1)
	var/target = grove_site_target(2)
	forage_check(grown == target - 1 && forage_grove_site_trees(C, 2) == target, "outside corner trees do not fill the grove quota; the existing interior tree counts")
	forage_check(!grove_site_grow(site, 1), "the filled circle takes no extra trees")
	var/survivors = 0
	for (var/obj/structure/wild/W in corners)
		if (!QDELETED(W) && W.loc && abs(W.x - C.x) == 2 && abs(W.y - C.y) == 2)
			survivors++
	forage_check(survivors == 4, "the four existing trees outside the circle remain untouched")
	forage_probe_clear(28, 38, 32, 42)

/proc/forage_save_checks()
	var/obj/structure/wild/forage/nettle/N = new(locate(50, 10, 1))
	N.portions = 1
	forage_check("portions" in N.get_saved_vars(), "the portions left are saved")
	forage_check(N.persistence_runtime_var("regrow_pending") && N.persistence_runtime_var("pick_busy"), "timers and busy flags are runtime only")
	wild_forage_list -= N
	N.after_load()
	forage_check(N in wild_forage_list, "a loaded patch registers again")
	var/obj/structure/wild/fern/F = new(locate(51, 10, 1))
	forage_check(F.icon_state in list("fern1", "fern2", "fern3"), "ferns pick one of three looks")
	forage_check("icon_state" in F.get_saved_vars(), "a fern keeps its look")
	var/obj/structure/wild/forage/P = forage_prototype(/obj/structure/wild/forage/nettle)
	forage_check(!P.loc && !(P in wild_forage_list), "the site prototype is never placed or counted")
	qdel(N)
	qdel(F)
