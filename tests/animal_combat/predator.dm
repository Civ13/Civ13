// Predator temperament, bite pacing and bite fractures, using the production
// AI procs on a real human. No normal world startup or client.

/proc/predator_reset(mob/living/simple_animal/hostile/sabertooth/lion/L, mob/living/human/H, lx, hx)
	L.LoseTarget()
	L.simplehunger = 1000
	L.provoked_by = null
	L.end_food_distraction()
	L.stop_feeding()
	L.next_melee_attack = 0
	L.stance = HOSTILE_STANCE_IDLE
	L.chase_forgive()
	L.chase_target = null
	L.forceMove(locate(lx, 4, 1))
	H.forceMove(locate(hx, 4, 1))

/proc/predator_bitten_total(mob/living/human/H)
	return H.getBruteLoss() + H.getBurnLoss()

/proc/predator_broken_limbs(mob/living/human/H)
	var/broken = 0
	for (var/obj/item/organ/external/E in H.organs)
		if (E.status & ORGAN_BROKEN)
			broken++
	return broken

/proc/combat_predator_food_floor_checks()
	world.maxz = 2
	var/turf/upper_floor = locate(7, 4, 2)
	var/mob/living/human/H = new(locate(1, 4, 1))
	var/mob/living/simple_animal/hostile/sabertooth/lion/L = new(locate(6, 4, 1))
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	var/obj/item/weapon/reagent_containers/food/snacks/meat/bait = new(locate(8, 4, 1))
	combat_assert(L.distract_with_food(bait, H) && L.moving && L.target_obj == bait, "Fixture predator did not start walking to bait")
	var/hunger_before = L.simplehunger
	bait.persistence_set_loc(upper_floor)
	var/bait_busy = L.food_distraction_tick()
	var/bait_preserved = !QDELETED(bait) && bait.loc == upper_floor && L.simplehunger == hunger_before
	var/bait_route_cleared = !L.distracted_by && !L.moving && !L.target_obj && !L.found_path.len
	qdel(bait)

	predator_reset(L, H, 6, 1)
	L.simplehunger = 300
	var/mob/living/simple_animal/deer/carcass = new(locate(7, 4, 1))
	carcass.adjustBruteLoss(carcass.maxHealth * 2)
	combat_assert(L.start_feeding(carcass), "Fixture predator did not start eating a carcass on its floor")
	carcass.persistence_set_loc(locate(8, 4, 1))
	combat_assert(L.predator_feeding_tick() && L.moving && L.target_obj == carcass, "Fixture predator did not follow a carcass moved on its floor")
	carcass.persistence_set_loc(upper_floor)
	var/carcass_busy = L.predator_feeding_tick()
	var/carcass_preserved = !QDELETED(carcass) && carcass.loc == upper_floor && !carcass.carcass_eaten && L.simplehunger == 300
	var/carcass_route_cleared = !L.feeding_on && !L.moving && !L.target_obj && !L.found_path.len
	combat_assert(!bait_busy && bait_preserved && bait_route_cleared && !carcass_busy && carcass_preserved && carcass_route_cleared, "Predator fed across floors (bait busy/preserved/route cleared: [bait_busy]/[bait_preserved]/[bait_route_cleared]; carcass: [carcass_busy]/[carcass_preserved]/[carcass_route_cleared])")
	combat_assert(!L.start_feeding(carcass) && !L.feeding_on, "Predator started another meal on the other floor")

/proc/combat_predator_checks()
	// Earlier fixtures leave animals and testers on this small map.
	for (var/mob/living/M in world)
		M.loc = null
	var/mob/living/human/H = new(locate(1, 4, 1))
	H.faction_text = "predator_fixture"
	var/mob/living/simple_animal/hostile/sabertooth/lion/L = new(locate(6, 4, 1))
	L.see_in_dark = 8
	L.idle_vision_range = 7
	L.aggro_vision_range = 7

	// A hunter loses sight for one AI tick and the prey returns before the next.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.aggro_vision_range = 3
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	L.AttackTarget()
	combat_assert(L.stance == HOSTILE_STANCE_IDLE && !L.chase_cooling_down(H), "Losing sight should end the attack without imposing a chase cooldown")
	H.forceMove(locate(5, 4, 1))
	L.turns_since_move = 0
	L.do_behaviour()
	combat_assert(L.stance == HOSTILE_STANCE_ATTACK && L.target_mob == H, "Hunter stayed idle when its quarry returned to view")
	// The same returning person is no longer eligible once the lion is fed
	// and they stay beyond its encroachment range.
	H.forceMove(locate(1, 4, 1))
	L.AttackTarget()
	L.simplehunger = 1000
	H.forceMove(locate(2, 4, 1))
	L.turns_since_move = 0
	L.do_behaviour()
	combat_assert(L.stance == HOSTILE_STANCE_IDLE && !L.target_mob, "Hunter reacquired a person it would no longer hunt")
	L.aggro_vision_range = 7

	// Fed and not crowded: the person is ignored.
	predator_reset(L, H, 6, 1)
	combat_assert(!L.predator_will_hunt(H) && !L.FindTarget(), "Fed predator hunted a distant person")
	// Encroached upon: three tiles or closer.
	predator_reset(L, H, 4, 1)
	combat_assert(L.predator_will_hunt(H) && L.FindTarget() == H, "Predator ignored a person three tiles away")
	// Starving: hunts at any distance it can see.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	combat_assert(L.FindTarget() == H, "Starving predator ignored a person")
	// Other animals are prey only while the predator is hungry.
	var/mob/living/simple_animal/deer/D = new(locate(8, 8, 1))
	predator_reset(L, H, 6, 1)
	combat_assert(L.predator_will_hunt(D), "Temperament rule touched animal prey")
	combat_assert(!L.predator_will_hunt_prey(D) && !L.FindTarget(), "Fed predator hunted a grazing animal")
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_hunting_hunger - 1
	combat_assert(L.predator_will_hunt_prey(D) && L.FindTarget() == D, "Hungry predator ignored animal prey")

	// Once its prey is down it stops and eats instead of hunting the next one.
	predator_reset(L, H, 6, 1)
	L.simplehunger = 300
	D.forceMove(locate(7, 4, 1))
	L.npc_set_combat_target(D)
	L.stance = HOSTILE_STANCE_ATTACK
	D.adjustBruteLoss(D.maxHealth * 2)
	combat_assert(D.stat == DEAD, "Fixture deer did not die")
	L.AttackTarget()
	combat_assert(L.feeding_on == D && !L.target_mob && L.stance == HOSTILE_STANCE_IDLE, "Predator did not stop to eat its kill")
	var/mob/living/simple_animal/deer/D2 = new(locate(8, 8, 1))
	combat_assert(!L.predator_will_hunt_prey(D2) && L.FindTarget() != D2, "Eating predator went after another animal")
	combat_assert(L.do_behaviour() && L.feeding_on == D, "Hunting behaviour pulled a predator off its kill")
	for (var/i = 1, i <= 20 && L.feeding_on, i++)
		L.next_melee_attack = 0
		L.predator_feeding_tick()
	combat_assert(!L.feeding_on && L.simplehunger >= L.predator_sated_hunger, "Predator stopped eating before it was full")
	combat_assert(!QDELETED(D) && D.carcass_eaten > 0 && D.carcass_eaten < L.carcass_food_value(D), "Full predator did not leave the rest of its kill")
	combat_assert(!L.predator_will_hunt_prey(D2) && !L.FindTarget(), "Fed predator went straight back to hunting")

	// A hungry predator finishes the remains down to the bones.
	predator_reset(L, H, 6, 1)
	L.simplehunger = 300
	combat_assert(L.start_feeding(D), "Hungry predator would not eat a carcass beside it")
	for (var/i = 1, i <= 20 && L.feeding_on, i++)
		L.next_melee_attack = 0
		L.predator_feeding_tick()
	combat_assert(QDELETED(D) && !L.feeding_on && (locate(/obj/item/stack/material/bone) in locate(7, 4, 1)), "Eaten carcass did not leave bones")
	combat_assert(L.simplehunger < L.predator_sated_hunger && !L.start_feeding(D), "Eaten-out carcass still fed the predator")

	// Hurting an eating predator ends the meal; a person's body is never removed.
	var/mob/living/simple_animal/deer/D3 = new(locate(7, 4, 1))
	D3.adjustBruteLoss(D3.maxHealth * 2)
	predator_reset(L, H, 6, 1)
	L.simplehunger = 300
	L.start_feeding(D3)
	L.animal_provoked(H)
	combat_assert(!L.feeding_on && L.target_mob == H, "Hurt predator kept eating")
	L.finish_carcass(H)
	combat_assert(!QDELETED(H) && H.loc, "Predator removed a person's body")
	qdel(D2)
	qdel(D3)

	// An unprovoked, fed predator gives up a person who backs away...
	predator_reset(L, H, 8, 1)
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	L.AttackTarget()
	combat_assert(!L.target_mob && L.stance == HOSTILE_STANCE_IDLE, "Fed predator kept chasing a retreating person")
	// ...but never the person who hurt it.
	predator_reset(L, H, 8, 1)
	combat_assert(L.animal_provoked(H) && L.target_mob == H && L.provoked_by == H && L.stance == HOSTILE_STANCE_ATTACK, "Hurt predator did not turn on its attacker")
	L.AttackTarget()
	combat_assert(L.target_mob == H, "Predator forgave its attacker")

	// A long chase without a bite ends, and the target is left alone for a while.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	combat_assert(L.chase_applies() && !L.chase_note_progress(), "Chase did not start counting")
	var/chase_gave_up_early = FALSE
	for (var/i = 1, i < L.chase_give_up_tiles, i++)
		L.forceMove(locate((i % 2) ? 5 : 6, 4, 1))
		if (L.chase_note_progress())
			chase_gave_up_early = TRUE
	combat_assert(!chase_gave_up_early && L.target_mob == H && L.chase_tiles == L.chase_give_up_tiles - 1, "Predator gave up before chase_give_up_tiles")
	L.forceMove(locate((L.chase_give_up_tiles % 2) ? 5 : 6, 4, 1))
	combat_assert(L.chase_note_progress() && !L.target_mob && L.stance == HOSTILE_STANCE_IDLE && L.chase_given_up_on == H, "Predator kept chasing past chase_give_up_tiles")
	combat_assert(L.FindTarget() != H, "Predator went straight back after a person it gave up on")
	L.chase_given_up_until = world.time
	combat_assert(L.FindTarget() == H, "Chase cooldown never ended")
	// Through AttackTarget: one more tile out of reach ends the chase there too.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	L.chase_note_progress()
	L.chase_tiles = L.chase_give_up_tiles - 1
	L.forceMove(locate(5, 4, 1))
	combat_assert(!L.AttackTarget() && !L.target_mob && L.chase_given_up_on == H, "AttackTarget did not end a long chase")
	// A target that gets chase_give_up_distance away is given up at once.
	// The fixture map is 8 tiles wide, so the distance is lowered to 5 here.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	combat_assert(L.chase_give_up_distance == 10, "Chase give-up distance is not ten tiles")
	L.chase_give_up_distance = 6
	combat_assert(!L.chase_note_progress() && L.target_mob == H, "Predator gave up a target closer than chase_give_up_distance")
	L.chase_give_up_distance = 5
	combat_assert(!L.AttackTarget() && !L.target_mob && L.stance == HOSTILE_STANCE_IDLE && L.chase_given_up_on == H, "Predator kept chasing a target chase_give_up_distance away")
	combat_assert(L.FindTarget() != H, "Distance give-up skipped the cooldown")
	L.chase_give_up_distance = initial(L.chase_give_up_distance)
	L.forceMove(locate(5, 4, 1))
	// Hurt by an attacker chase_give_up_distance or more away, it flees instead.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.chase_give_up_distance = 5
	combat_assert(!L.animal_provoked(H) && !L.target_mob && L.provoked_by != H && L.chase_cooling_down(H) && L.FindTarget() != H, "Predator hurt from range charged instead of fleeing")
	L.chase_give_up_distance = initial(L.chase_give_up_distance)
	walk(L, 0)
	L.forceMove(locate(5, 4, 1))
	// Hurting it starts a fresh chase despite the cooldown.
	L.forceMove(locate(5, 4, 1))
	combat_assert(L.animal_provoked(H) && L.target_mob == H && !L.chase_cooling_down(H), "Hurt predator ignored an attacker it gave up on")
	// A bite resets the count.
	predator_reset(L, H, 2, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	L.chase_note_progress()
	L.chase_tiles = L.chase_give_up_tiles - 1
	combat_assert(L.AttackTarget() && L.chase_tiles == 0 && L.target_mob == H, "A bite did not reset the chase")

	// One bite per cooldown, however many callers reach it in one tick.
	predator_reset(L, H, 2, 1)
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	var/before = predator_bitten_total(H)
	L.AttackTarget()
	var/after_first = predator_bitten_total(H)
	L.AttackTarget()
	L.do_behaviour()
	combat_assert(after_first > before && predator_bitten_total(H) == after_first, "Bite pacing allowed more than one bite per cooldown")
	combat_assert(L.next_melee_attack == world.time + 30, "Lion bite cooldown is not three seconds: [L.next_melee_attack - world.time]")
	var/mob/living/simple_animal/hostile/alligator/A = new(locate(8, 1, 1))
	combat_assert(A.melee_attack_cooldown() == 40, "Slow walker cooldown not capped at four seconds")
	qdel(A)

	// A hungry predator in a fight keeps fighting instead of foraging.
	predator_reset(L, H, 2, 1)
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	L.simplehunger = 100
	clients += "predator_fixture"
	before = predator_bitten_total(H)
	L.handle_ai()
	clients -= "predator_fixture"
	combat_assert(predator_bitten_total(H) > before, "Hungry predator foraged instead of biting")

	// Provoked within reach: bites back at once, then waits out its cooldown.
	predator_reset(L, H, 2, 1)
	before = predator_bitten_total(H)
	L.animal_provoked(H)
	combat_assert(predator_bitten_total(H) > before, "Provoked predator did not bite back")
	before = predator_bitten_total(H)
	L.animal_provoked(H)
	combat_assert(predator_bitten_total(H) == before, "Repeated provocation bypassed the bite cooldown")

	// Damage spans the whole range, not only the two ends.
	var/list/seen = list()
	for (var/i = 1, i <= 200, i++)
		seen["[rand(L.melee_damage_lower, L.melee_damage_upper)]"] = TRUE
	combat_assert(seen.len > 2, "Bite damage only picks the extremes")

	// Guarded bites wound without breaking bone; unguarded heavy hits still break.
	// A fresh body, so earlier random bites cannot cap the damage a limb takes.
	H = new(locate(1, 2, 1))
	var/obj/item/organ/external/leg = H.get_organ("l_leg")
	H.bite_fracture_guard = world.time + 1
	H.apply_damage(leg.min_broken_damage + 5, BRUTE, leg, 0, sharp=1, edge=1)
	H.bite_fracture_guard = 0
	combat_assert(!(leg.status & ORGAN_BROKEN), "Fracture guard did not hold")
	var/obj/item/organ/external/arm = H.get_organ("r_arm")
	H.apply_damage(arm.min_broken_damage + 5, BRUTE, arm, 0, sharp=1, edge=1)
	combat_assert(arm.status & ORGAN_BROKEN, "Unguarded heavy hit no longer breaks bone")

	// Four heavy bites with no fracture roll leave every bone whole.
	var/mob/living/human/V = new(locate(1, 6, 1))
	V.faction_text = "predator_fixture"
	var/mob/living/simple_animal/hostile/sabertooth/S = new(locate(2, 6, 1))
	S.bite_fracture_chance = 0
	S.melee_damage_lower = 44
	S.npc_set_combat_target(V)
	for (var/i = 1, i <= 4, i++)
		S.AttackingTarget()
	combat_assert(!predator_broken_limbs(V), "Bites broke bones with a zero fracture chance")
	var/list/zones = list()
	for (var/i = 1, i <= 400, i++)
		var/z = S.animal_bite_zone()
		zones[z] = (zones[z] || 0) + 1
	combat_assert(zones["chest"] > zones["l_foot"] * 3 && zones.len == 11, "Bite zones are not torso-weighted across the body")

	// Thrown meat draws a starving, unhurt predator off the person it is after.
	H = new(locate(1, 4, 1))
	H.faction_text = "predator_fixture"
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	L.stance = HOSTILE_STANCE_ATTACK
	var/obj/item/weapon/reagent_containers/food/snacks/meat/bait = new(locate(8, 4, 1))
	combat_assert(bait.lure_starving_predators(H) == 1 && L.distracted_by == bait && !L.target_mob && L.stance == HOSTILE_STANCE_IDLE, "Thrown meat did not distract a starving predator")
	combat_assert(!L.predator_will_hunt(H) && !L.FindTarget(), "Distracted predator still hunted the thrower")
	L.forceMove(locate(7, 4, 1))
	L.food_distraction_tick()
	combat_assert(QDELETED(bait) && !L.distracted_by && L.simplehunger >= L.predator_starving_hunger, "Distracted predator did not eat the meat")
	combat_assert(!L.predator_will_hunt(H), "Fed predator still hunted a distant person after eating")

	// Hurting it while it goes for the meat ends the distraction.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	bait = new(locate(8, 4, 1))
	bait.lure_starving_predators(H)
	L.animal_provoked(H)
	combat_assert(!L.distracted_by && L.target_mob == H, "Hurt predator kept going for the meat")
	qdel(bait)

	// An animal you have hurt is not fooled.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.animal_provoked(H)
	bait = new(locate(8, 4, 1))
	combat_assert(!bait.lure_starving_predators(H) && L.target_mob == H && !L.distracted_by, "Thrown meat distracted a predator the thrower hurt")
	qdel(bait)

	// A fed predator closing in has no interest, and plant food is no bait.
	predator_reset(L, H, 4, 1)
	L.npc_set_combat_target(H)
	bait = new(locate(8, 4, 1))
	combat_assert(!bait.lure_starving_predators(H) && L.target_mob == H, "Thrown meat distracted a fed predator")
	qdel(bait)
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.npc_set_combat_target(H)
	var/obj/item/weapon/reagent_containers/food/snacks/grown/wheat/W = new(locate(8, 4, 1))
	combat_assert(!W.is_predator_bait() && !W.lure_starving_predators(H) && L.target_mob == H, "Plant food distracted a predator")
	qdel(W)
