// Native probe for whaling and sealing (code/modules/naval/whaling.dm): the
// on-demand population, whale movement, the hull hook, floating carcasses,
// butchering onto a dry tile and the harpoon gun.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/whaling/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 70
	maxy = 40
	maxz = 1
	turf = /turf/floor/beach/sand
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/whaling_probe/New()
	return
/mob/living/whaling_probe/New()
	return
/obj/covers/whaling_probe_hull
	name = "probe hull"
var/wh_failures = 0
var/wh_runtime_error = FALSE
/proc/wh_check(condition, label)
	if (!condition)
		wh_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	wh_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/wh_count(path)
	. = 0
	for (var/mob/living/A in living_mob_list)
		if (istype(A, path) && A.stat != DEAD)
			.++

/proc/wh_checks()
	// Sand at x 1-10, shallow saltwater at x 11, deep saltwater from x 12.
	for (var/x = 11, x <= world.maxx, x++)
		for (var/y = 1, y <= world.maxy, y++)
			locate(x, y, 1).ChangeTurf(x == 11 ? /turf/floor/beach/water/shallowsaltwater : /turf/floor/beach/water/deep/saltwater)
	wh_check(whale_water(locate(30, 20, 1)) && !whale_water(locate(11, 20, 1)) && !whale_water(locate(5, 20, 1)), "whale water is open deep salt water only")
	wh_check(seal_shore(locate(10, 20, 1)) && seal_shore(locate(9, 20, 1)) && !seal_shore(locate(5, 20, 1)), "seals haul out only within two tiles of salt water")

	// ---- A whale moves only through open deep salt water ----
	var/mob/living/simple_animal/sea_mammal/whale/W = new(locate(14, 20, 1))
	wh_check(W.should_save == FALSE, "a whale is never saved")
	var/stayed = TRUE
	for (var/i = 1, i <= 6, i++)
		W.mammal_step(WEST)
		sleep(W.swim_interval + 2)
		if (!whale_water(get_turf(W)))
			stayed = FALSE
	wh_check(stayed && W.x >= 12, "a whale pushed toward the shore stays in deep water (x [W.x])")

	// ---- The hull hook ----
	var/mob/living/simple_animal/sea_mammal/whale/W2 = new(locate(40, 20, 1))
	var/turf/hull = locate(42, 20, 1)
	new /obj/covers/whaling_probe_hull(hull)
	wh_check(hull.iscovered() && !whale_water(hull), "a hull tile is not whale water")
	wh_check(W2.mammal_nearest_hull() == hull, "a whale notices a hull 2 tiles away")
	W2.handle_ai()
	sleep(W2.swim_interval + 2)
	wh_check(W2.flee_from == hull && W2.x < 40, "it shies away from the hull (x [W2.x])")

	// ---- Blowing ----
	W2.next_blow = 0
	W2.handle_ai()
	wh_check(W2.next_blow > world.time, "a whale blows and waits before blowing again")

	// ---- The harpoon gun ----
	var/mob/living/whaling_probe/hunter = new(locate(37, 25, 1))
	var/obj/item/weapon/harpoon_gun/G = new(hunter)
	var/obj/item/weapon/material/harpoon/iron/H = new(G)
	G.loaded = H
	var/before = W2.getBruteLoss()
	H.fired_at = world.time
	W2.hitby(H, 4)
	var/gun_damage = W2.getBruteLoss() - before
	var/obj/item/weapon/material/harpoon/iron/H2 = new(locate(38, 25, 1))
	before = W2.getBruteLoss()
	W2.hitby(H2, 4)
	var/thrown_damage = W2.getBruteLoss() - before
	wh_check(gun_damage >= thrown_damage + 60, "a gun-fired harpoon strikes a whale far harder ([gun_damage] against [thrown_damage] thrown)")
	wh_check(H.fired_at == 0, "the gun bonus applies once")

	// ---- A dead whale floats and is butchered onto a dry tile ----
	var/mob/living/simple_animal/sea_mammal/whale/W3 = new(locate(12, 10, 1))
	W3.death()
	var/turf/water = get_turf(W3)
	water.Entered(W3)
	sleep(80)
	wh_check(!QDELETED(W3) && W3.loc == water, "a dead whale floats instead of sinking")
	W3.harvest_products(water, FALSE)
	var/blubber = 0
	for (var/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/B in locate(11, 10, 1))
		blubber++
	for (var/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/B in locate(11, 9, 1))
		blubber++
	for (var/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/B in locate(11, 11, 1))
		blubber++
	var/turf/dry = W3.dry_site(water)
	for (var/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/B in dry)
		blubber++
	wh_check(blubber >= 8 && dry != water, "a whale cuts up into blubber on a dry tile ([blubber] pieces)")
	var/obj/item/weapon/reagent_containers/food/snacks/animalfat/blubber/one = locate() in dry
	wh_check(one && one.reagents.get_reagent_amount("lard") >= 30, "blubber holds three times the lard of animal fat")

	for (var/mob/living/simple_animal/sea_mammal/M in living_mob_list)
		qdel(M)

	// ---- The on-demand population ----
	var/datum/on_demand_population/sea_mammals/P = on_demand_population(/datum/on_demand_population/sea_mammals)
	wh_check(istype(P), "whales and seals are an on-demand population")
	var/mob/living/whaling_probe/sailor = new(locate(35, 20, 1))
	wh_check(P.visitor_at(sailor) == get_turf(sailor), "a player at sea is a visitor")
	var/mob/living/whaling_probe/inland = new(locate(1, 1, 1))
	locate(1, 1, 1).ChangeTurf(/turf/floor/dirt)
	wh_check(!P.visitor_at(inland), "a player far from salt water is not")
	var/placed = 0
	for (var/i = 1, i <= 6, i++)
		placed += P.cycle(list(get_turf(sailor)))
	var/whales = wh_count(/mob/living/simple_animal/sea_mammal/whale)
	var/seals = wh_count(/mob/living/simple_animal/sea_mammal/seal)
	wh_check(whales >= 1 && whales <= 6, "whales come around a visitor at sea ([whales])")
	var/good = TRUE
	for (var/mob/living/simple_animal/sea_mammal/whale/A in living_mob_list)
		if (!whale_water(get_turf(A)))
			good = FALSE
	for (var/mob/living/simple_animal/sea_mammal/seal/S in living_mob_list)
		if (!seal_shore(get_turf(S)))
			good = FALSE
	wh_check(good, "every whale is in open deep water and every seal on the shore ([seals] seals)")
	wh_check(whales + seals <= P.local_share, "no more than the local share ([whales + seals])")
	var/mob/living/whaling_probe/beach = new(locate(8, 20, 1))
	// Seals are rare (a 15% try each cycle), so give them plenty of cycles.
	for (var/i = 1, i <= 80, i++)
		P.cycle(list(get_turf(beach)))
	var/beach_seals = wh_count(/mob/living/simple_animal/sea_mammal/seal)
	wh_check(beach_seals >= 1 && beach_seals <= 4, "seals come around a visitor on the beach, but only a few ([beach_seals])")
	P.cycle(list())
	wh_check(!wh_count(/mob/living/simple_animal/sea_mammal), "with no visitor left they are all gone")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/whaling_probe
	catch(var/exception/e)
		wh_check(FALSE, "exception [e] [e.file]:[e.line]")
	spawn(0)
		try
			wh_checks()
		catch(var/exception/e2)
			wh_check(FALSE, "exception [e2] [e2.file]:[e2.line] [e2.desc]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = wh_failures, "runtime_error" = wh_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)
