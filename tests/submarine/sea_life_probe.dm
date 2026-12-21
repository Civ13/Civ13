// Sea life and predators down the water storeys (code/modules/multiz/
// storey_sea_life.dm, storey_sea_predators.dm): swimming storey by storey in
// the zones of each kind, senses, each kind's behaviour, rams on a boat,
// butchering and spawning through the ecology cycle.
/world
	hub = ""
	hub_password = ""
	maxx = 60
	maxy = 30
	maxz = 1
	turf = /turf
	visibility = 0
	sleep_offline = FALSE

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/sea_life_probe_fixture/New()
	return

// A sealed diver (the fixture cannot build a full human).
/mob/living/sea_life_probe/New()
	return
/mob/living/sea_life_probe/can_walk_seabed()
	return TRUE

var/sea_life_failures = 0
var/sea_life_runtime_error = FALSE
/proc/sea_life_check(condition, label)
	if (!condition)
		sea_life_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	sea_life_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/// Puts a new animal of path on storey of T. Returns it.
/proc/sea_life_place(path, turf/T, storey)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, storey)
	if (!W)
		world.log << "no water at [T.x],[T.y] storey [storey] (seabed [sea_seabed_storey(T)])"
		return null
	var/mob/living/simple_animal/sea/A = new path(T)
	A.npc_loft_land_on(W)
	return A

/// Puts diver D in the water on storey of T.
/proc/sea_life_swim(mob/living/D, turf/T, storey)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, storey)
	D.forceMove(T)
	D.loft_floor = W
	return W

/// Lets n AI ticks play out.
/proc/sea_life_tick(mob/living/simple_animal/sea/A, n = 1)
	for (var/i = 1 to n)
		A.handle_ai()

/// Returns TRUE when A swims in open water of its own zones.
/proc/sea_life_in_waters(mob/living/simple_animal/sea/A)
	var/obj/structure/loft/sea_water/W = sea_storey_under(A)
	var/zone = sea_zone_for_storey(storey_of(A))
	return W && get_turf(W) == get_turf(A) && sea_storey_is_water(get_turf(A), W.storey) && zone >= A.zone_min && zone <= A.zone_max

/proc/sea_life_world()
	config = new
	config.webhook_can_fire = FALSE
	config.ToRban = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new
	GLOB.nanomanager = new /datum/nanomanager
	job_master = new /datum/controller/occupations()
	ticker = new
	ticker.current_state = GAME_STATE_PLAYING
	processes.time_of_day = new
	processes.weather = new
	movementMachine = new
	map = new /obj/map_metadata/sea_life_probe_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.times_of_day = list("Morning", "Evening")
	times_of_day = map.times_of_day
	season = "SUMMER"
	time_of_day = "Evening"
	game_id = "synthetic-sea-life"
	var/area/caribbean/nomads/semiarid/base = new
	// Land along the west edge; the sea shelves off eastward from the shelf to the abyss.
	for (var/turf/T in world)
		base.contents += T
		T.ChangeTurf(T.x == 1 ? /turf/floor/plating : /turf/floor/beach/water/deep/saltwater, FALSE, FALSE)
	sea_life_check(sea_storey_diving_on(), "the land has water storeys")

/proc/sea_life_checks()
	sea_life_world()
	var/turf/shelf = locate(4, 15, 1)
	var/turf/open = locate(14, 15, 1)
	var/turf/deep = locate(28, 15, 1)
	var/turf/abyss = locate(56, 15, 1)
	sea_life_check(sea_zone_for_storey(-1) == SEA_ZONE_SHELF && sea_seabed_storey(open) <= -6 && sea_seabed_storey(deep) <= -15 && sea_seabed_storey(abyss) <= -28, "the fixture has shelf, open water, the deep and the abyss ([sea_seabed_storey(open)], [sea_seabed_storey(deep)], [sea_seabed_storey(abyss)])")

	// ---- Moving in the water ----
	var/mob/living/simple_animal/sea/shoal/F = sea_life_place(/mob/living/simple_animal/sea/shoal, shelf, -1)
	sea_life_check(F && sea_life_in_waters(F) && F.invisibility == storey_hide_level(-1) && storey_of(F) == -1, "a shoal swims on its storey of the water, hidden from the surface")
	sea_life_check(!F.sea_can_enter(locate(1, 15, 1), -1) && !F.sea_can_enter(shelf, sea_seabed_storey(shelf) - 1) && !F.sea_can_enter(shelf, 0), "it never swims into land, under the bottom or onto the surface")
	var/obj/structure/submersible/sub = new(locate(5, 16, 1))
	sub.storey_fitting = -1
	sea_life_check(sub.submerged() && !F.sea_can_enter(locate(5, 16, 1), -1) && F.sea_can_enter(locate(5, 16, 1), -2), "it never swims into a submersible, only past it on another storey")
	qdel(sub)
	var/mob/living/simple_animal/sea/kelp_turtle/K = sea_life_place(/mob/living/simple_animal/sea/kelp_turtle, locate(5, 6, 1), -1)
	sea_life_check(K.sea_can_enter(locate(5, 7, 1), -1) && !K.sea_can_enter(open, -6), "a kelp turtle keeps to the shelf storeys")
	var/stayed = TRUE
	var/moves = 0
	var/storeys_seen = list()
	for (var/i = 1 to 12)
		var/turf/was = get_turf(F)
		var/was_storey = storey_of(F)
		sea_life_tick(F)
		if (get_turf(F) != was || storey_of(F) != was_storey)
			moves++
		storeys_seen |= storey_of(F)
		if (!sea_life_in_waters(F))
			stayed = FALSE
	sea_life_check(moves > 0 && stayed, "a shoal swims about and stays in its waters (moved [moves] times, storeys [jointext(storeys_seen, ",")])")

	// Out of its waters, it heads back up to them.
	var/mob/living/simple_animal/sea/kelp_turtle/lost = sea_life_place(/mob/living/simple_animal/sea/kelp_turtle, open, -6)
	sea_life_check(lost && !lost.sea_in_waters() && lost.sea_can_enter(open, -5) && !lost.sea_can_enter(locate(28, 15, 1), -14), "a turtle carried down to open water may swim up, never down into the deep")
	sea_life_tick(lost, 6)
	sea_life_check(sea_zone_for_storey(storey_of(lost)) == SEA_ZONE_SHELF, "and it does swim back up to the shelf (storey [storey_of(lost)])")
	qdel(lost)

	// ---- Senses ----
	var/mob/living/simple_animal/sea/shoal/G = sea_life_place(/mob/living/simple_animal/sea/shoal, locate(14, 20, 1), -3)
	var/mob/living/sea_life_probe/D = new(null)
	sea_life_swim(D, locate(18, 20, 1), -3)
	sea_life_check(sea_diver(D) && sea_life_visitor_storey(D) == -3, "a person in the water counts as a diver, down at their storey")
	sea_life_check(!G.sea_scare(), "a diver four tiles off without a lamp does not scare a shoal")
	D.light_range = 4
	var/list/scare = G.sea_scare()
	sea_life_check(scare && scare[1] == get_turf(D), "a diver with a lit lamp does")
	sea_life_swim(D, locate(18, 20, 1), -5)
	sea_life_check(!G.sea_scare(), "but not two storeys down")
	D.light_range = 0
	sea_life_swim(D, locate(16, 20, 1), -3)
	scare = G.sea_scare()
	sea_life_check(scare && scare[1] == get_turf(D), "a diver two tiles off on its storey scares it too")
	var/before = get_dist(G, D)
	sea_life_tick(G, 2)
	sea_life_check(get_dist(G, D) > before || storey_of(G) != storey_of(D), "the shoal scatters away from the diver ([before] -> [get_dist(G, D)])")
	sea_life_swim(D, locate(28, 28, 1), -3)
	G.flee_from = null
	var/turf/noise_at = locate(G.x + 3, G.y, 1)
	sea_noise(noise_at, 20, storey_of(G) - 2)
	var/list/heard = sea_noise_heard(get_turf(G), storey_of(G))
	sea_life_check(heard && heard[1] == noise_at, "a sonar ping is heard within its range, a couple of storeys off")
	sea_life_check(!sea_noise_heard(get_turf(G), storey_of(G) + 4), "but not from many storeys away")
	sea_life_check(!sea_noise_heard(locate(G.x + 25, G.y, 1), storey_of(G)), "nor beyond its range")
	for (var/list/N in sea_noises)
		N[6] = world.time - 7 SECONDS
	sea_life_check(!sea_noise_heard(get_turf(G), storey_of(G)), "a noise fades after a few seconds")
	qdel(G)

	// ---- Shoals keep together ----
	var/mob/living/simple_animal/sea/shoal/darters/A1 = sea_life_place(/mob/living/simple_animal/sea/shoal/darters, locate(4, 24, 1), -1)
	var/mob/living/simple_animal/sea/shoal/darters/A2 = sea_life_place(/mob/living/simple_animal/sea/shoal/darters, locate(8, 24, 1), -1)
	sea_life_tick(A1, 2)
	sea_life_check(get_dist(A1, A2) <= 3, "a darter swims back to its school ([get_dist(A1, A2)] tiles)")
	qdel(A1)
	qdel(A2)

	// ---- Kelp turtle ----
	var/mob/living/sea_life_probe/D2 = new(null)
	sea_life_swim(D2, locate(6, 6, 1), -1)
	K.sea_hurt_by(D2, 10)
	sea_life_tick(K, 3)
	sea_life_check((get_dist(K, D2) > 1 || storey_of(K) != -1) && sea_zone_for_storey(storey_of(K)) == SEA_ZONE_SHELF, "a hurt kelp turtle hurries away, staying on the shelf ([get_dist(K, D2)] tiles)")
	qdel(D2)

	// ---- Reef eel ----
	var/turf/crevice = locate(2, 12, 1)
	var/mob/living/simple_animal/sea/reef_eel/E = sea_life_place(/mob/living/simple_animal/sea/reef_eel, crevice, -1)
	sea_life_check(sea_crevice(crevice, -1) && !sea_crevice(locate(10, 12, 1), -1), "a reef eel's home is water against the rock")
	var/mob/living/sea_life_probe/prey = new(null)
	sea_life_swim(prey, locate(7, 12, 1), -1)
	sea_life_tick(E)
	sea_life_check(E.den == crevice && E.icon_state == "reef_eel_hidden" && !prey.getBruteLoss(), "it waits hidden in its crevice while divers pass at a distance")
	sea_life_swim(prey, locate(3, 12, 1), -2)
	sea_life_tick(E, 3)
	sea_life_check(!prey.getBruteLoss(), "a diver a storey below it is left alone")
	sea_life_swim(prey, locate(4, 12, 1), -1)
	for (var/i = 1 to 4)
		if (prey.getBruteLoss())
			break
		sea_life_tick(E)
	sea_life_check(prey.getBruteLoss() > 0, "it lunges and bites a diver who swims close on its storey ([prey.getBruteLoss()] damage)")
	sea_life_swim(prey, locate(20, 25, 1), -1)
	E.rest_until = 0
	sea_life_tick(E, 4)
	sea_life_check(get_turf(E) == E.den && E.icon_state == "reef_eel_hidden", "then it goes back into its crevice")

	// ---- Drift jelly ----
	var/mob/living/simple_animal/sea/drift_jelly/J = sea_life_place(/mob/living/simple_animal/sea/drift_jelly, open, -6)
	sea_life_check(J && !J.light_range, "a drift jelly gives off no light that would show on the surface")
	var/mob/living/sea_life_probe/below = new(null)
	sea_life_swim(below, open, -7)
	var/mob/living/sea_life_probe/stung = new(null)
	sea_life_swim(stung, open, -6)
	J.handle_ai()
	sea_life_check(stung.getBurnLoss() > 0 && !below.getBurnLoss(), "it stings a diver it touches on its storey, not one below ([stung.getBurnLoss()] burn)")
	J.death()
	sea_life_check(J.icon_state == "drift_jelly_dead" && !QDELETED(J) && J.loc == open, "a dead jelly stays in the water instead of sinking out of the world")
	sleep(70)
	sea_life_check(!QDELETED(J) && J.loc == open, "and it is still there a while later")
	qdel(below)
	qdel(stung)

	// ---- Butchering ----
	var/mob/living/simple_animal/sea/shoal/catch_fish = sea_life_place(/mob/living/simple_animal/sea/shoal, locate(10, 25, 1), -1)
	catch_fish.death()
	sea_life_check(catch_fish.icon == 'icons/mob/sea_life.dmi' && catch_fish.icon_state == "shoal_dead", "a dead shoal shows dead fish")
	var/turf/site = locate(1, 25, 1)
	catch_fish.harvest_products(site, FALSE)
	var/fish = 0
	var/other = 0
	for (var/obj/item/I in site)
		if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/rawfish))
			fish++
		else
			other++
	sea_life_check(fish == 2 && !other, "butchering it gives raw fish and nothing else ([fish] fish, [other] other)")

	// ---- Art ----
	var/art = TRUE
	for (var/s in list("kelp_turtle", "kelp_turtle_dead", "reef_eel", "reef_eel_hidden", "reef_eel_dead", "drift_jelly", "drift_jelly_dead", "shoal_dead"))
		if (!(s in icon_states('icons/mob/sea_life.dmi')))
			art = FALSE
	for (var/s in list("hunter_shark", "hunter_shark_dead", "bone_crab", "bone_crab_dead"))
		if (!(s in icon_states('icons/mob/sea_predators.dmi')))
			art = FALSE
	for (var/s in list("deep_ray", "deep_ray_dead", "abyssal_hunter", "abyssal_hunter_dead"))
		if (!(s in icon_states('icons/mob/sea_predators_large.dmi')))
			art = FALSE
	sea_life_check(art && ("fish1" in icon_states('icons/mob/fish.dmi')) && ("fish2" in icon_states('icons/mob/fish.dmi')), "every sea animal has its art")

	for (var/mob/living/simple_animal/sea/S in world)
		qdel(S)
	sea_life_predators()
	sea_life_hunters()
	sea_life_spawning()

/proc/sea_life_predators()
	// ---- Grey hunter shark ----
	var/turf/water = locate(14, 8, 1)
	var/mob/living/simple_animal/sea/predator/hunter_shark/S = sea_life_place(/mob/living/simple_animal/sea/predator/hunter_shark, water, -6)
	var/mob/living/sea_life_probe/lone = new(null)
	sea_life_swim(lone, locate(18, 8, 1), -6)
	var/list/found = S.pick_prey()
	sea_life_check(found && found[1] == lone && found[2], "a shark closes in on a diver who is alone")
	var/mob/living/sea_life_probe/buddy = new(null)
	sea_life_swim(buddy, locate(19, 8, 1), -8)
	found = S.pick_prey()
	sea_life_check(found && found[2], "a buddy two storeys down is no cover")
	sea_life_swim(buddy, locate(19, 8, 1), -6)
	found = S.pick_prey()
	sea_life_check(found && !found[2], "a buddy beside them on their storey is: it only circles")
	qdel(buddy)
	for (var/i = 1 to 8)
		if (lone.getBruteLoss())
			break
		S.bite_next = 0
		sea_life_tick(S)
	sea_life_check(lone.getBruteLoss() > 0, "it swims in and bites the lone diver ([lone.getBruteLoss()] damage)")
	qdel(lone)
	S.prey = null
	var/turf/ping_at = locate(S.x + 6, S.y, 1)
	sea_noise(ping_at, 14, -7)
	var/was = get_dist(S, ping_at)
	sea_life_tick(S, 2)
	sea_life_check(get_dist(S, ping_at) < was || storey_of(S) == -7, "a sonar ping draws it in to look")
	qdel(S)

	// ---- Bone crab ----
	var/turf/deep = locate(28, 8, 1)
	var/mob/living/simple_animal/sea/predator/bone_crab/C = sea_life_place(/mob/living/simple_animal/sea/predator/bone_crab, deep, -14)
	var/mob/living/simple_animal/sea/drift_jelly/dead = sea_life_place(/mob/living/simple_animal/sea/drift_jelly, locate(30, 8, 1), -14)
	dead.death()
	var/mob/living/sea_life_probe/body = new(null)
	sea_life_swim(body, locate(27, 8, 1), -14)
	body.death()
	sea_life_check(C.find_meal() == dead, "a bone crab picks over a dead sea animal, never a person's body")
	for (var/i = 1 to 4)
		sea_life_tick(C)
	C.eat_until = world.time
	sea_life_tick(C)
	sea_life_check(QDELETED(dead), "and picks it clean")
	qdel(body)
	var/mob/living/sea_life_probe/still = new(null)
	sea_life_swim(still, get_step(C, EAST), -14)
	for (var/i = 1 to 5)
		if (still.getBruteLoss())
			break
		sea_life_tick(C)
	sea_life_check(still.getBruteLoss() > 0, "it nips a diver who keeps still beside it")
	qdel(still)
	qdel(C)

	// ---- Deep ray and a lit submersible ----
	var/mob/living/simple_animal/sea/predator/great/deep_ray/R = sea_life_place(/mob/living/simple_animal/sea/predator/great/deep_ray, locate(28, 20, 1), -14)
	sea_life_check(R && !R.light_range, "a deep ray gives off no light that would show on the surface")
	var/obj/structure/submersible/P = new(locate(32, 20, 1))
	P.storey_fitting = -15
	P.lamps = TRUE
	sea_life_check(R.sense_hull() && R.sense_hull()[1] == P, "it senses a lit submersible a storey below")
	P.lamps = FALSE
	sea_life_check(!R.sense_hull(), "not a dark, quiet one")
	P.lamps = TRUE
	var/hull_before = P.health
	for (var/i = 1 to 24)
		if (P.health < hull_before)
			break
		sea_life_tick(R)
	sea_life_check(P.health < hull_before && storey_of(R) == -15, "it swims down to the lit submersible and rams it ([hull_before] -> [P.health])")
	R.ram_next = 0
	sea_life_tick(R)
	sea_life_check(!R.target_hull && R.rest_until > world.time, "after two rams it leaves the boat be for a while")
	sea_life_check(P.health >= 25, "rams alone never break a fresh hull open ([P.health])")
	qdel(P)
	qdel(R)

	// ---- Abyssal hunter ----
	var/turf/abyss = locate(56, 15, 1)
	var/mob/living/simple_animal/sea/predator/great/abyssal_hunter/H = sea_life_place(/mob/living/simple_animal/sea/predator/great/abyssal_hunter, abyss, -27)
	var/mob/living/sea_life_probe/victim = new(null)
	sea_life_swim(victim, locate(53, 15, 1), -27)
	for (var/i = 1 to 6)
		if (victim.getBruteLoss())
			break
		H.bite_next = 0
		sea_life_tick(H)
	sea_life_check(victim.getBruteLoss() > 0, "the abyssal hunter hunts a diver on sight ([victim.getBruteLoss()] damage)")
	qdel(victim)
	qdel(H)

// Great hull hunters and nests, for crew submarine rounds only (storey_sea_hunters.dm).
/proc/sea_life_hunters()
	sea_life_check(!sea_hunters_on(), "the great hull hunters stay out unless the map lets them out")
	map.part_families = list("sea_hunters")
	sea_life_check(sea_hunters_on(), "a crew submarine round lets them out")
	map.part_families = null

	// ---- Plate leech on a submersible ----
	var/obj/structure/submersible/P = new(locate(32, 20, 1))
	P.storey_fitting = -14
	var/mob/living/simple_animal/sea/predator/great/plate_leech/L = sea_life_place(/mob/living/simple_animal/sea/predator/great/plate_leech, locate(28, 20, 1), -14)
	sea_life_check(L && L.sense_any_hull() && L.sense_any_hull()[1] == P, "a plate leech finds a boat even dark and quiet")
	for (var/i = 1 to 12)
		if (L.latched)
			break
		sea_life_tick(L)
	sea_life_check(L.latched == P, "it swims up and fastens on her")
	var/hull_before = P.health
	L.tear_next = 0
	sea_life_tick(L)
	sea_life_check(P.health < hull_before, "and rasps at her plating ([hull_before] -> [P.health])")
	sea_life_check(L.latched == P && L.tear_next > world.time, "then keeps at it, a while between tears")
	P.forceMove(locate(40, 20, 1))
	sea_life_tick(L)
	sea_life_check(!L.latched && L.rest_until > world.time, "when she pulls away it is shaken loose")
	sea_life_cycle(list())
	sea_life_check(!QDELETED(L), "a hunter the round put there stays when nobody is near")
	P.forceMove(locate(29, 20, 1))
	L.rest_until = 0
	L.fasten(P, -14)
	L.health = L.maxHealth * 0.3
	L.sea_alarm(null)
	sea_life_check(!L.latched, "badly hurt, it tears itself free")
	qdel(L)
	qdel(P)

	// ---- Trench brute ----
	var/mob/living/simple_animal/sea/predator/great/trench_brute/B = sea_life_place(/mob/living/simple_animal/sea/predator/great/trench_brute, locate(28, 20, 1), -14)
	var/mob/living/simple_animal/sea/predator/great/deep_ray/sample = /mob/living/simple_animal/sea/predator/great/deep_ray
	sea_life_check(B && B.ram_limit > initial(sample.ram_limit) && B.ram_breach_chance > initial(sample.ram_breach_chance), "a trench brute rams longer and tears breaches more often than a deep ray")
	qdel(B)

	// ---- Leech nest ----
	var/turf/bed = locate(28, 22, 1)
	var/obj/structure/sea_leech_nest/N = new(bed)
	sea_life_check(sea_storey_lay_on_bottom(N, bed) && storey_of(N) == sea_seabed_storey(bed), "a leech nest lies on the bottom ([storey_of(N)])")
	sea_life_check(!N.stirred(), "with nobody near it lies quiet")
	var/mob/living/sea_life_probe/diver = new(null)
	sea_life_swim(diver, locate(28, 24, 1), storey_of(N) + 1)
	sea_life_check(N.stirred(), "a diver nearby stirs it")
	N.process()
	sea_life_check(LAZYLEN(N.brood) == 1 && N.spawn_next > world.time, "it sends out a young leech, then waits")
	N.process()
	sea_life_check(LAZYLEN(N.brood) == 1, "not another at once")
	for (var/i = 1 to 4)
		N.brood_out()
	sea_life_check(LAZYLEN(N.brood) == 3, "it keeps at most three out")
	for (var/mob/living/simple_animal/sea/predator/great/plate_leech/Y in N.brood)
		qdel(Y)
	N.tear(1000, diver)
	sea_life_check(QDELETED(N), "torn apart, it is gone")
	qdel(diver)

/proc/sea_life_spawning()
	var/datum/on_demand_population/sea_life/P = on_demand_population(/datum/on_demand_population/sea_life)
	sea_life_check(istype(P), "sea life is one of the on-demand populations")
	var/mob/living/simple_animal/sea/shoal/sample = /mob/living/simple_animal/sea/shoal
	sea_life_check(!initial(sample.should_save), "sea animals are never saved")
	P.sea_kinds = list(
		new /datum/on_demand_kind/sea("probe shoal", /mob/living/simple_animal/sea/shoal, SEA_ZONE_SHELF, SEA_ZONE_OPEN, 3, 2, 3),
		new /datum/on_demand_kind/sea("probe eel", /mob/living/simple_animal/sea/reef_eel, SEA_ZONE_SHELF, SEA_ZONE_OPEN, 1, 1, 1, TRUE),
		new /datum/on_demand_kind/sea("probe turtle", /mob/living/simple_animal/sea/kelp_turtle, SEA_ZONE_SHELF, SEA_ZONE_SHELF, 2, 2, 2))
	sea_life_check(sea_life_cycle(list()) == 0, "with nobody down in the sea, nothing spawns ([P.last_report])")
	var/turf/visitor = locate(8, 15, 1)
	var/list/visitors = list(list(visitor, -2))
	var/placed = 0
	for (var/i = 1 to 64)
		if (placed >= 6)
			break
		placed += sea_life_cycle(visitors)
	var/total = 0
	var/list/kinds = list()
	var/good = TRUE
	var/near = TRUE
	var/list/bad = list()
	for (var/mob/living/simple_animal/sea/S in world)
		if (QDELETED(S) || S.stat == DEAD)
			continue
		total++
		kinds["[S.type]"] += 1
		if (!sea_life_in_waters(S))
			good = FALSE
			bad += "[S] at [S.x],[S.y] storey [storey_of(S)]"
		if (istype(S, /mob/living/simple_animal/sea/reef_eel) && !sea_crevice(get_turf(S), storey_of(S)))
			good = FALSE
			bad += "eel off the rock at [S.x],[S.y]"
		if (get_dist(S, visitor) < 6 || get_dist(S, visitor) > 14 || abs(storey_of(S) + 2) > 2)
			near = FALSE
	sea_life_check(placed == 6 && total == 6, "a diver gets a small share of each kind around them ([total] placed): [P.last_report]")
	sea_life_check(kinds["[/mob/living/simple_animal/sea/shoal]"] == 3 && kinds["[/mob/living/simple_animal/sea/reef_eel]"] == 1 && kinds["[/mob/living/simple_animal/sea/kelp_turtle]"] == 2, "three shoal fish, one reef eel and two kelp turtles")
	sea_life_check(near, "they appear just out of sight in the water, a storey or two from the diver")
	sea_life_check(good, "every animal spawns in open water of its own zones, eels against rock [jointext(bad, "; ")]")
	sea_life_check(sea_life_cycle(visitors) == 0, "a full share spawns nothing more")
	var/kept = 0
	var/list/first = list()
	for (var/mob/living/simple_animal/sea/S in world)
		if (!QDELETED(S) && S.stat != DEAD)
			kept++
			first += S
	sea_life_check(kept == total, "animals near a diver are kept ([kept])")
	sea_life_cycle(list(list(visitor, -12)))
	var/left = 0
	for (var/mob/living/simple_animal/sea/S in first)
		if (!QDELETED(S))
			left++
	sea_life_check(!left, "a diver far below is too far for them: they are removed ([left] left)")
	sea_life_cycle(list())
	P.cap_limit = 4
	placed = 0
	for (var/i = 1 to 16)
		placed += sea_life_cycle(visitors)
	sea_life_check(placed == 4, "sea life stops at its own cap ([placed])")
	sea_life_cycle(list())
	P.cap_limit = initial(P.cap_limit)
	map.storey_diving = FALSE
	sea_life_check(!sea_life_cycle(visitors), "a land without water storeys has none")
	map.storey_diving = TRUE
	P.sea_kinds = null
	sea_life_check(length(P.kinds()) == 9, "the sea has nine kinds of animal")

/proc/sea_life_run()
	try
		sea_life_checks()
	catch (var/exception/e)
		sea_life_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = sea_life_failures, "runtime_error" = sea_life_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/world/New()
	OpenPort("none")
	sea_life_check(!world.port, "fixture has no listening port")
	spawn(0)
		sea_life_run()
