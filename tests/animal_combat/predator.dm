// Predator temperament, bite pacing and bite fractures, using the production
// AI procs on a real human. No normal world startup or client.

/proc/predator_reset(mob/living/simple_animal/L, mob/living/human/H, lx, hx)
	L.LoseTarget()
	L.simplehunger = 1000
	L.provoked_by = null
	L.end_food_distraction()
	L.stop_feeding()
	L.next_melee_attack = 0
	L.predator_stalk_until = 0
	L.predator_charge_until = 0
	L.predator_retreat_until = 0
	L.health = L.maxHealth
	L.stance = HOSTILE_STANCE_IDLE
	L.chase_forgive()
	L.chase_target = null
	walk(L, 0)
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
	combat_assert(L.stance == HOSTILE_STANCE_STALK && L.target_mob == H, "Hunter stayed idle when its quarry returned to view")
	// The same returning person is no longer eligible once the lion is fed.
	H.forceMove(locate(1, 4, 1))
	L.AttackTarget()
	L.simplehunger = 1000
	H.forceMove(locate(2, 4, 1))
	L.turns_since_move = 0
	L.do_behaviour()
	combat_assert(L.stance == HOSTILE_STANCE_IDLE && !L.target_mob, "Hunter reacquired a person it would no longer hunt")
	L.aggro_vision_range = 7

	// Fed predator avoids humans even at close range and prefers to retreat.
	predator_reset(L, H, 6, 1)
	combat_assert(!L.predator_will_hunt(H) && !L.FindTarget(), "Fed predator hunted a distant person")
	predator_reset(L, H, 4, 1)
	combat_assert(!L.predator_will_hunt(H) && !L.FindTarget(), "Fed predator hunted an unprovoked person three tiles away")
	combat_assert(L.predator_should_retreat(H) && L.predator_try_retreat(H) && L.predator_retreat_until > world.time, "Fed predator did not retreat when an escape route existed")
	walk(L, 0)
	// Starving with no alternative food: stalks instead of immediately attacking.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	combat_assert(L.FindTarget() == H && L.stance == HOSTILE_STANCE_STALK, "Starving predator without alternative food did not enter stalk stance")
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

	combat_predator_restraint_checks()

/proc/combat_predator_restraint_checks()
	for (var/mob/living/M in world)
		M.loc = null
	for (var/obj/item/weapon/reagent_containers/food/F in world)
		if (isturf(F.loc))
			qdel(F)
	var/mob/living/human/H = new(locate(1, 4, 1))
	H.faction_text = "predator_fixture"
	var/mob/living/simple_animal/hostile/sabertooth/lion/L = new(locate(6, 4, 1))
	L.see_in_dark = 8
	L.idle_vision_range = 7
	L.aggro_vision_range = 7

	// Desperate predator with alternative food avoids hunting humans.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	var/mob/living/simple_animal/deer/D_alt = new(locate(8, 4, 1))
	combat_assert(L.predator_has_alternative_food() && !L.predator_will_hunt(H) && L.FindTarget() == D_alt, "Desperate predator with live prey hunted human instead of prey")
	qdel(D_alt)

	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	var/mob/living/simple_animal/deer/D_carcass = new(locate(8, 4, 1))
	D_carcass.adjustBruteLoss(D_carcass.maxHealth * 2)
	combat_assert(L.predator_has_alternative_food() && !L.predator_will_hunt(H) && L.FindTarget() != H, "Desperate predator with nearby carcass hunted human")
	qdel(D_carcass)

	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	var/obj/item/weapon/reagent_containers/food/snacks/meat/alt_meat = new(locate(8, 4, 1))
	combat_assert(L.predator_has_alternative_food() && !L.predator_will_hunt(H) && L.FindTarget() != H, "Desperate predator with meat bait hunted human")
	qdel(alt_meat)

	// Desperate predator with no alternative food stalks first without biting immediately,
	// aborts on retreat or bait, and lunges only after predator_stalk_duration (even when move_to_delay > 1).
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	combat_assert(L.FindTarget() == H && L.stance == HOSTILE_STANCE_STALK && L.predator_stalk_until > world.time, "Desperate predator with no alternative did not enter HOSTILE_STANCE_STALK")
	L.npc_set_combat_target(H)
	H.forceMove(locate(5, 4, 1))
	var/bite_before = predator_bitten_total(H)
	L.turns_since_move = 0
	clients += "predator_fixture"
	L.handle_ai()
	clients -= "predator_fixture"
	combat_assert(L.stance == HOSTILE_STANCE_STALK && predator_bitten_total(H) == bite_before, "Stalking predator bit immediately before stalk duration expired")

	// Bait appearing during stalk aborts the stalk.
	var/obj/item/weapon/reagent_containers/food/snacks/meat/stalk_bait = new(locate(7, 4, 1))
	L.do_behaviour()
	combat_assert(L.stance == HOSTILE_STANCE_IDLE && !L.target_mob, "Stalking predator did not abort when alternative food appeared")
	qdel(stalk_bait)

	// Human retreating past chase_give_up_distance aborts the stalk.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.FindTarget()
	L.npc_set_combat_target(H)
	L.chase_give_up_distance = 5
	L.do_behaviour()
	combat_assert(L.stance == HOSTILE_STANCE_IDLE && !L.target_mob, "Stalking predator did not abort when human retreated beyond chase_give_up_distance")
	L.chase_give_up_distance = initial(L.chase_give_up_distance)

	// After predator_stalk_duration expires, unthrottled handle_ai transitions to ATTACK and lunges.
	predator_reset(L, H, 6, 1)
	L.simplehunger = L.predator_starving_hunger - 1
	L.FindTarget()
	L.npc_set_combat_target(H)
	H.forceMove(locate(5, 4, 1))
	L.predator_stalk_until = world.time
	bite_before = predator_bitten_total(H)
	L.turns_since_move = 0
	clients += "predator_fixture"
	L.handle_ai()
	clients -= "predator_fixture"
	combat_assert(L.stance == HOSTILE_STANCE_ATTACK && predator_bitten_total(H) > bite_before, "Stalking predator did not lunge into ATTACK after stalk duration")

	// Bear territorial exception: scavenger snack counts as alternative food when starving,
	// encroachment triggers choreographed HOSTILE_STANCE_ALERT warning, stands down on back-off,
	// and charges after predator_charge_windup.
	var/mob/living/simple_animal/hostile/bear/boar/black/B = new(locate(7, 4, 1))
	B.see_in_dark = 8
	B.idle_vision_range = 7
	B.aggro_vision_range = 7
	predator_reset(B, H, 7, 1)
	B.simplehunger = B.predator_starving_hunger - 1
	var/obj/item/weapon/reagent_containers/food/snacks/snack = new(locate(8, 4, 1))
	combat_assert(B.predator_has_alternative_food() && !B.predator_will_hunt(H), "Scavenger predator with non-bait snack failed alternative food check")
	qdel(snack)

	predator_reset(B, H, 7, 2)
	combat_assert(!B.predator_will_hunt(H) && !B.FindTarget(), "Fed bear attacked human outside encroach range")
	predator_reset(B, H, 5, 2)
	combat_assert(B.predator_will_hunt(H) && B.FindTarget() == H && B.stance == HOSTILE_STANCE_ALERT && B.predator_charge_until > world.time, "Encroached bear did not enter choreographed HOSTILE_STANCE_ALERT warning")
	B.npc_set_combat_target(H)
	H.forceMove(locate(4, 4, 1))
	bite_before = predator_bitten_total(H)
	B.turns_since_move = 0
	clients += "predator_fixture"
	B.handle_ai()
	clients -= "predator_fixture"
	combat_assert(B.stance == HOSTILE_STANCE_ALERT && predator_bitten_total(H) == bite_before, "Alert bear bit before charge windup elapsed")

	// Backing off past predator_encroach_range + 2 stands the bear down.
	H.forceMove(locate(1, 4, 1))
	B.forceMove(locate(7, 4, 1))
	B.do_behaviour()
	combat_assert(B.stance == HOSTILE_STANCE_IDLE && !B.target_mob, "Bear did not stand down when human backed off")

	// Staying encroached through charge windup triggers the charge.
	predator_reset(B, H, 5, 2)
	B.FindTarget()
	B.npc_set_combat_target(H)
	H.forceMove(locate(4, 4, 1))
	B.predator_charge_until = world.time
	bite_before = predator_bitten_total(H)
	B.turns_since_move = 0
	clients += "predator_fixture"
	B.handle_ai()
	clients -= "predator_fixture"
	combat_assert(B.stance == HOSTILE_STANCE_ATTACK && predator_bitten_total(H) > bite_before, "Bear did not charge after predator_charge_windup")
	qdel(B)

	// Arena gladiator lion opts out of human avoidance.
	var/mob/living/simple_animal/hostile/sabertooth/lion/gladiator/G = new(locate(6, 4, 1))
	G.see_in_dark = 8
	G.idle_vision_range = 7
	G.aggro_vision_range = 7
	predator_reset(G, H, 6, 1)
	combat_assert(!G.predator_avoids_humans && G.predator_will_hunt(H) && G.FindTarget() == H && G.stance == HOSTILE_STANCE_ATTACK, "Gladiator lion did not retain immediate human aggression")
	qdel(G)
	qdel(L)
	qdel(H)

	combat_predator_idle_dispatch_and_retreat_regression()

/proc/combat_predator_idle_dispatch_and_retreat_regression()
	for (var/mob/living/M in world)
		M.loc = null
	for (var/obj/item/weapon/reagent_containers/food/F in world)
		if (isturf(F.loc))
			qdel(F)

	var/mob/living/human/H = new(locate(1, 4, 1))
	H.faction_text = "predator_fixture"
	var/list/saved_observers = ecology_observer_turfs
	ecology_observer_turfs = list(get_turf(H))
	clients += "predator_fixture"

	// 1) Wolf & Lion from HOSTILE_STANCE_IDLE via Life()/handle_ai() (not FindTarget() directly):
	//    simplehunger < 150 at dist 2 (check_food Phase 1) and dist 5..6 must enter STALK (4),
	//    NEVER HOSTILE_STANCE_ATTACK (3) on tick 1.
	for (var/pred_type in list(/mob/living/simple_animal/hostile/wolf, /mob/living/simple_animal/hostile/sabertooth/lion))
		var/mob/living/simple_animal/P = new pred_type(locate(3, 4, 1))
		P.see_in_dark = 8
		P.idle_vision_range = 7
		P.aggro_vision_range = 7
		predator_reset(P, H, 3, 1)
		P.simplehunger = 100
		P.turns_since_move = P.move_to_delay
		P.ai_tick_delay = P.ai_tick_delay_max
		var/bite_before = predator_bitten_total(H)
		P.Life()
		combat_assert(P.stance == HOSTILE_STANCE_STALK && P.target_mob == H && P.stance != HOSTILE_STANCE_ATTACK && predator_bitten_total(H) == bite_before, "[pred_type] at dist 2 entered stance [P.stance] instead of STALK on tick 1")

		predator_reset(P, H, 6, 1)
		P.simplehunger = 100
		for (var/tick = 1, tick <= 3 && !P.target_mob, tick++)
			P.turns_since_move = P.move_to_delay
			P.ai_tick_delay = P.ai_tick_delay_max
			P.Life()
			combat_assert(P.stance != HOSTILE_STANCE_ATTACK, "[pred_type] at dist 5 entered ATTACK on idle acquisition tick [tick]")
		combat_assert(P.stance == HOSTILE_STANCE_STALK && P.target_mob == H, "[pred_type] at dist 5 did not enter STALK via Life()/handle_ai() (stance=[P.stance])")
		qdel(P)

	// 2) Bear from HOSTILE_STANCE_IDLE via Life()/handle_ai() with simplehunger=170 at dist 2
	//    and simplehunger=100 at dist 5..6 must enter ALERT (2), NEVER ATTACK (3) on tick 1.
	var/mob/living/simple_animal/hostile/bear/boar/black/B = new(locate(3, 4, 1))
	B.see_in_dark = 8
	B.idle_vision_range = 7
	B.aggro_vision_range = 7
	predator_reset(B, H, 3, 1)
	B.simplehunger = 170
	B.turns_since_move = B.move_to_delay
	B.ai_tick_delay = B.ai_tick_delay_max
	var/bear_bite_before = predator_bitten_total(H)
	B.Life()
	combat_assert(B.stance == HOSTILE_STANCE_ALERT && B.target_mob == H && B.stance != HOSTILE_STANCE_ATTACK && predator_bitten_total(H) == bear_bite_before, "Bear with simplehunger=170 at dist 2 entered stance [B.stance] instead of ALERT on tick 1")

	predator_reset(B, H, 6, 1)
	B.simplehunger = 100
	for (var/tick = 1, tick <= 3 && !B.target_mob, tick++)
		B.turns_since_move = B.move_to_delay
		B.ai_tick_delay = B.ai_tick_delay_max
		B.Life()
		combat_assert(B.stance != HOSTILE_STANCE_ATTACK, "Bear at dist 5 entered ATTACK on idle acquisition tick [tick]")
	combat_assert(B.stance == HOSTILE_STANCE_ALERT && B.target_mob == H, "Bear at dist 5 did not enter ALERT via Life()/handle_ai() (stance=[B.stance])")
	qdel(B)

	// 3) Multiple handle_ai() move ticks after predator_try_retreat() triggers must NOT
	//    wander back toward the human while world.time < predator_retreat_until.
	var/mob/living/simple_animal/hostile/sabertooth/lion/R = new(locate(4, 4, 1))
	R.see_in_dark = 8
	R.idle_vision_range = 7
	R.aggro_vision_range = 7
	predator_reset(R, H, 4, 1)
	combat_assert(R.predator_try_retreat(H) && world.time < R.predator_retreat_until, "Lion failed to enter retreat cooldown")
	walk(R, 0)
	R.npc_subtile_stop_flee()
	R.forceMove(locate(5, 4, 1))
	for (var/t = 1, t <= 8, t++)
		R.turns_since_move = R.move_to_delay
		R.ai_tick_delay = R.ai_tick_delay_max
		R.handle_ai()
		combat_assert(R.x == 5 && R.y == 4 && R.stance == HOSTILE_STANCE_IDLE && !R.target_mob, "Retreating predator wandered or re-aggroed during predator_retreat_until (tick [t], pos [R.x],[R.y], stance=[R.stance])")
	qdel(R)

	// 4) Hungry "defends" arctic fox and hungry "wander" carnivore (cat) must NOT enter
	//    HOSTILE_STANCE_STALK (4) or acquire a human target during check_food()/handle_ai()/Life(),
	//    even when walking toward distant food near a human.
	var/mob/living/simple_animal/deer/snack_corpse = new(locate(7, 4, 1))
	snack_corpse.adjustBruteLoss(snack_corpse.maxHealth * 2)
	var/mob/living/simple_animal/hostile/fox/arctic/AF = new(locate(3, 4, 1))
	AF.see_in_dark = 8
	AF.idle_vision_range = 7
	AF.aggro_vision_range = 7
	combat_assert(AF.behaviour == "defends", "Arctic fox fixture behaviour changed from defends: [AF.behaviour]")
	AF.simplehunger = 100
	for (var/t = 1, t <= 3, t++)
		AF.turns_since_move = AF.move_to_delay
		AF.ai_tick_delay = AF.ai_tick_delay_max
		if (t == 1)
			AF.Life()
		else
			AF.handle_ai()
		combat_assert(AF.stance != HOSTILE_STANCE_STALK && !AF.target_mob, "Defends arctic fox acquired human or stalked during food tick [t] (stance=[AF.stance], target=[AF.target_mob])")
	qdel(AF)

	var/mob/living/simple_animal/pet/cat/WC = new(locate(3, 4, 1))
	WC.see_in_dark = 8
	WC.idle_vision_range = 7
	WC.aggro_vision_range = 7
	combat_assert(WC.behaviour == "wander" && WC.carnivore, "Cat fixture defaults changed")
	WC.simplehunger = 100
	for (var/t = 1, t <= 3, t++)
		WC.turns_since_move = WC.move_to_delay
		WC.ai_tick_delay = WC.ai_tick_delay_max
		if (t == 1)
			WC.Life()
		else
			WC.handle_ai()
		combat_assert(WC.stance != HOSTILE_STANCE_STALK && !WC.target_mob, "Wander cat acquired human or stalked during food tick [t] (stance=[WC.stance], target=[WC.target_mob])")
	qdel(WC)
	qdel(snack_corpse)

	clients -= "predator_fixture"
	ecology_observer_turfs = saved_observers
	qdel(H)
