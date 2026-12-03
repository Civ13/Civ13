// Wild feeding (code/modules/ecology/wild_feeding.dm): grazing grows back,
// seed eaters and desert grazers forage in the wild, and deaths are tallied by cause.

/proc/feeding_clear()
	for (var/mob/living/M in world)
		M.loc = null
	for (var/obj/structure/wild/W in world)
		qdel(W)
	for (var/turf/T in block(locate(1, 1, 1), locate(8, 8, 1)))
		T.ChangeTurf(/turf/floor/plating)

// Runs check_food until the animal eats or the tries run out (eating is a dice roll).
/proc/feeding_until_fed(mob/living/simple_animal/A, start_hunger = 100)
	A.simplehunger = start_hunger
	for (var/i = 1, i <= 60, i++)
		A.check_food()
		if (A.simplehunger > start_hunger)
			return TRUE
	return FALSE

/proc/combat_feeding_checks()
	// A grazer eats grass; the tile stays grass and grows back.
	feeding_clear()
	var/turf/floor/G = locate(4, 4, 1)
	G = G.ChangeTurf(/turf/floor/grass)
	var/mob/living/simple_animal/sheep/S = new(locate(3, 4, 1))
	S.stop_automated_movement = TRUE
	combat_assert(feeding_until_fed(S), "Sheep did not graze beside grass")
	G = locate(4, 4, 1)
	combat_assert(istype(G, /turf/floor/grass), "Grazing turned grass into [G.type]")
	combat_assert(!G.pasture_ready() && G.grazed_until > world.time, "Grazed grass was ready again at once")
	combat_assert(!feeding_until_fed(S), "Sheep grazed the same grass twice")
	G.grazed_until = world.time
	combat_assert(G.pasture_ready(), "Grazed grass did not grow back")

	// Winter grass is pasture too.
	feeding_clear()
	var/turf/floor/WG = locate(4, 4, 1)
	WG = WG.ChangeTurf(/turf/floor/winter/grass)
	var/mob/living/simple_animal/deer/D = new(locate(3, 4, 1))
	D.stop_automated_movement = TRUE
	combat_assert(feeding_until_fed(D), "Deer did not graze winter grass")

	// Seed eaters forage seeds in the grass with no crops anywhere.
	feeding_clear()
	G = locate(4, 4, 1)
	G = G.ChangeTurf(/turf/floor/grass)
	var/mob/living/simple_animal/rabbit/R = new(locate(3, 4, 1))
	R.stop_automated_movement = TRUE
	combat_assert(feeding_until_fed(R), "Rabbit found nothing to eat in the grass")
	G = locate(4, 4, 1)
	combat_assert(istype(G, /turf/floor/grass) && !G.pasture_ready(), "Rabbit foraging did not graze the grass down")

	// Wild plants feed seed eaters and grazers; berry bushes and dead plants do not.
	feeding_clear()
	var/obj/structure/wild/smallbush/B = new(locate(4, 4, 1))
	R = new(locate(3, 4, 1))
	R.stop_automated_movement = TRUE
	combat_assert(feeding_until_fed(R), "Rabbit did not browse a bush")
	qdel(B)
	new /obj/structure/wild/tree/cactus(locate(4, 4, 1))
	var/mob/living/simple_animal/camel/C = new(locate(3, 4, 1))
	C.stop_automated_movement = TRUE
	combat_assert(feeding_until_fed(C), "Camel did not browse a desert cactus")
	combat_assert(!wild_browse_plant(new /obj/structure/wild/berrybush(locate(6, 6, 1))), "Animals would strip a berry bush")
	combat_assert(!wild_browse_plant(new /obj/structure/wild/jungle/acacia/dead(locate(6, 7, 1))), "Animals would browse a dead tree")
	// Meat eaters do not browse.
	var/mob/living/simple_animal/hostile/wolf/W = new(locate(5, 4, 1))
	combat_assert(!W.forage_wild(), "A wolf browsed a plant")

	// Deaths are tallied by cause.
	feeding_clear()
	wildlife_deaths.causes = list()
	wildlife_deaths.starved = list()
	var/mob/living/simple_animal/sheep/starving = new(locate(2, 2, 1))
	starving.simplehunger = 0
	starving.adjustBruteLoss(starving.maxHealth - 1)
	starving.Life()
	combat_assert(starving.stat == DEAD, "Starving sheep did not die")
	var/mob/living/simple_animal/deer/prey = new(locate(4, 2, 1))
	var/mob/living/simple_animal/hostile/wolf/hunter = new(locate(5, 2, 1))
	hunter.melee_damage_lower = 500
	hunter.melee_damage_upper = 500
	hunter.npc_set_combat_target(prey)
	hunter.AttackingTarget()
	combat_assert(prey.stat == DEAD, "Wolf did not kill the prey")
	var/mob/living/human/H = new(locate(7, 7, 1))
	var/mob/living/simple_animal/rabbit/hunted = new(locate(6, 2, 1))
	hunted.lastattacker = H
	hunted.adjustBruteLoss(500)
	var/mob/living/simple_animal/rabbit/other = new(locate(7, 2, 1))
	other.adjustBruteLoss(500)
	combat_assert(wildlife_deaths.causes["starvation"] == 1 && wildlife_deaths.causes["predators"] == 1 && wildlife_deaths.causes["people"] == 1 && wildlife_deaths.causes["other"] == 1, "Death causes were miscounted: [json_encode(wildlife_deaths.causes)]")
	combat_assert(wildlife_deaths.starved.len == 1, "Starved species were miscounted: [json_encode(wildlife_deaths.starved)]")
	combat_assert(findtext(wildlife_deaths.summary(), "4 animal deaths"), "Summary left deaths out: [wildlife_deaths.summary()]")
	// The hourly report writes the tally and starts a new hour.
	wildlife_deaths.period_start = world.time - 36001
	combat_assert(wildlife_deaths.tick() && findtext(wildlife_deaths.last_report, "4 animal deaths") && !wildlife_deaths.causes.len, "Hourly report did not write and reset the tally")
	combat_assert(!wildlife_deaths.tick(), "Report repeated within the hour")
	feeding_clear()

/proc/combat_arctic_fox_checks()
	feeding_clear()
	var/mob/living/simple_animal/hostile/fox/arctic/F = new(locate(4, 4, 1))
	var/mob/living/simple_animal/rabbit/arctic_hare/H = new(locate(5, 4, 1))
	F.see_in_dark = 8
	F.do_behaviour()
	combat_assert(!F.target_mob, "Fed arctic fox hunted")
	F.simplehunger = F.predator_hunting_hunger - 1
	F.do_behaviour()
	combat_assert(F.target_mob == H && F.stance == HOSTILE_STANCE_ATTACK, "Hungry arctic fox did not hunt an arctic hare")
	F.LostTarget()
	combat_assert(!F.target_mob && F.stance == HOSTILE_STANCE_IDLE, "Fox kept a lost food target for generic hostile reacquisition")
	F.simplehunger = 100
	F.check_food()
	combat_assert(F.target_mob == H, "Desperate fox lost its hunt to the empty food scan")
	F.stance = HOSTILE_STANCE_TIRED
	F.stance_step = 4
	F.check_food()
	combat_assert(F.stance == HOSTILE_STANCE_ATTACK, "Desperate fox could not recover after a chase")

	F.melee_damage_lower = 20
	F.melee_damage_upper = 20
	F.next_melee_attack = 0
	F.AttackTarget()
	combat_assert(H.stat == DEAD && F.feeding_on == H, "Fox did not eat its kill")
	F.next_melee_attack = 0
	F.predator_feeding_tick()
	combat_assert(F.simplehunger > 100, "Hare did not restore fox hunger")

	feeding_clear()
	F = new(locate(4, 4, 1))
	F.see_in_dark = 8
	F.simplehunger = F.predator_hunting_hunger - 1
	H = new(locate(6, 4, 1))
	var/mob/living/simple_animal/rabbit/arctic_hare/other = new(locate(1, 4, 1))
	F.do_behaviour()
	combat_assert(F.target_mob == H, "Fox did not start with the nearer hare")
	F.chase_give_up()
	combat_assert(F.chase_cooling_down(H) && !F.target_mob, "Fox did not enter the shared chase cooldown")
	F.do_behaviour()
	combat_assert(F.target_mob == other, "Fox immediately picked the hare it had given up chasing")
	F.LoseTarget()
	F.chase_given_up_until = world.time
	F.do_behaviour()
	combat_assert(F.target_mob == H, "Fox could not hunt that hare again after the cooldown")

	feeding_clear()
	F = new(locate(4, 4, 1))
	F.simplehunger = 100
	var/mob/living/simple_animal/rabbit/pet = new(locate(5, 4, 1))
	var/mob/living/human/P = new(locate(3, 4, 1))
	pet.friends += P
	F.npc_subtile_enabled = FALSE
	F.npc_subtile_species_enabled = FALSE
	F.turns_since_move = F.move_to_delay
	var/turf/before_roaming = get_turf(F)
	F.check_food()
	combat_assert(!F.target_mob && get_turf(F) != before_roaming, "Empty food scan did not roam, or targeted a person or a tame rabbit")

	feeding_clear()
	var/turf/floor/WG = locate(4, 4, 1)
	WG = WG.ChangeTurf(/turf/floor/winter/grass)
	var/turf/snow = locate(6, 4, 1)
	snow = snow.ChangeTurf(/turf/floor/winter)
	var/list/species = ecology_default_species()
	var/datum/ecology_species/S = ecology_match_species(/mob/living/simple_animal/rabbit/arctic_hare, species)
	combat_assert(S && S.name == "arctic hare", "Arctic hares did not get independent ecology targets")
	combat_assert((ecology_habitat_ground(WG) & S.grounds) && !(ecology_habitat_ground(snow) & S.grounds), "Arctic hare habitat includes bare snow or excludes edible winter grass")
	H = new(locate(3, 4, 1))
	combat_assert(feeding_until_fed(H), "Arctic hare could not feed on the winter grass it spawns on")

	var/original_id = map.ID
	map.ID = MAP_NOMADS_EARTH_ANTARCTICA
	species = ecology_default_species()
	map.ID = original_id
	combat_assert(!ecology_match_species(/mob/living/simple_animal/rabbit/arctic_hare, species) && !ecology_match_species(/mob/living/simple_animal/hostile/fox/arctic, species), "Antarctica admitted northern animals through a parent species")
	feeding_clear()

/mob/living/simple_animal/forage_probe
	var/atom/forage_target
	var/empty_searches = 0

/mob/living/simple_animal/forage_probe/smart_step_towards(atom/target)
	forage_target = target
	return TRUE

/mob/living/simple_animal/forage_probe/seek_hunting_food()
	empty_searches++
	return FALSE

/proc/combat_forage_scan_checks()
	feeding_clear()
	var/mob/living/simple_animal/forage_probe/A = new(locate(1, 4, 1))
	A.herbivore = TRUE
	var/obj/structure/wild/smallbush/too_far = new(locate(8, 4, 1))
	A.check_food()
	combat_assert(!A.forage_target && A.empty_searches == 1, "Empty pasture scanned beyond six tiles or skipped the fallback")
	var/obj/structure/wild/smallbush/nearby = new(locate(7, 4, 1))
	A.check_food()
	combat_assert(A.forage_target == nearby && A.empty_searches == 1, "Browse search missed a new bush after an empty pass")
	var/turf/floor/grass/pasture = locate(6, 4, 1).ChangeTurf(/turf/floor/grass)
	A.check_food()
	combat_assert(A.forage_target == pasture, "Browse overrode available pasture")
	var/obj/structure/hay_bale/bale = new(locate(4, 4, 1))
	A.check_food()
	combat_assert(A.forage_target == pasture, "Distant hay overrode available pasture")
	pasture.graze_down()
	A.check_food()
	combat_assert(A.forage_target == bale, "No pasture available, but animal ignored distant hay")
	qdel(bale)
	A.check_food()
	combat_assert(A.forage_target == nearby, "Grazed-down pasture masked a browsable bush")
	qdel(too_far)
	qdel(nearby)

	qdel(A)
	feeding_clear()

/proc/combat_pet_prey_interruption_checks()
	feeding_clear()
	var/mob/living/simple_animal/pet/cat/C = new(locate(4, 4, 1))
	var/mob/living/simple_animal/mouse/first = new(locate(6, 4, 1))
	C.turns_since_scan = 5
	C.Life()
	combat_assert(C.movement_target == first && C.stop_automated_movement, "Cat did not begin hunting the visible live mouse")
	var/mob/living/simple_animal/mouse/second = new(locate(4, 6, 1))
	C.turns_since_scan = 5
	C.Life()
	combat_assert(C.movement_target == first, "Cat did not keep pursuing the first mouse while it was alive")

	first.splat()
	combat_assert(first.stat == DEAD && first.loc == locate(6, 4, 1), "First mouse did not leave a visible corpse")
	C.turns_since_scan = 5
	C.Life()
	combat_assert(C.movement_target == second && C.stop_automated_movement, "Cat kept pursuing the dead mouse instead of switching to live prey")

	second.splat()
	C.turns_since_scan = 5
	C.Life()
	combat_assert(!C.movement_target && !C.stop_automated_movement, "Cat did not resume ordinary movement after its last prey died")
	walk(C, 0)
	feeding_clear()
