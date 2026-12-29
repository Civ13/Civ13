// Tactical AI helpers for human NPCs

// Optimized LOS check for AI
/proc/ai_check_los(atom/source, atom/target)
	if(!source || !target) return FALSE
	var/turf/start = get_turf(source)
	var/turf/end = get_turf(target)
	if(!start || !end) return FALSE
	// Hills hide what is behind a ridge (los_terrain.dm).
	if(los_terrain_ray_blocked(source, target)) return FALSE
	
	var/list/turfs = getline2(start, end, FALSE)
	for(var/turf/T in turfs)
		if(T == end) break
		if(T.opacity) return FALSE
		for(var/atom/A in T) // any storey: nothing up on a storey is opaque
			if(A.opacity) return FALSE
	return TRUE

// Evaluates if a turf provides cover against an enemy at a specific location, on the storey who stands on
/proc/is_good_cover(turf/T, atom/enemy, mob/who)
	if(!T || !enemy) return FALSE
	if(T.opacity || T.density) return FALSE // Cannot stand inside a solid wall turf
	var/dir_to_enemy = get_dir(T, enemy)

	// Full-tile dense structures block standing on T; directional barriers on T protect toward enemy
	for(var/obj/structure/S in storey_contents(T, who))
		if(istype(S, /obj/structure/window/barrier))
			if(S.dir & dir_to_enemy) return TRUE
			continue
		if(S.density) return FALSE

	// Directional cover: a dense wall or structure positioned between T and enemy
	if(dir_to_enemy)
		var/turf/front = get_step(T, dir_to_enemy)
		if(front)
			if(front.density || front.opacity) return TRUE
			for(var/obj/structure/S in storey_contents(front, who))
				if(istype(S, /obj/structure/window/barrier))
					var/back_dir = get_dir(front, T)
					if(S.dir & back_dir) return TRUE
					continue
				if(S.density || S.opacity) return TRUE

	return FALSE

// Finds the best nearby cover relative to an enemy
/mob/living/simple_animal/hostile/human/proc/find_best_cover(atom/enemy)
	if(!enemy) return null
	
	var/turf/best_turf = null
	var/best_score = -9999
	// Decision-local only: candidates are within 3 tiles, so their 1/5-tile
	// ally searches fit within 4/8 tiles of src. The first cover uses its small
	// native searches; only repeated cover candidates justify the broad gather.
	var/list/nearby_allies
	var/list/nearby_officers
	var/cover_count = 0
	var/current_dir
	
	// Scan 7x7 area around self
	for(var/turf/T in range(3, src))
		if(T.density) continue
		
		var/score = 0
		var/dist = get_dist(src, T)
		score -= dist * 10 // Prefer closer cover
		
		// Check if it's actually cover relative to the enemy
		if(is_good_cover(T, enemy, src))
			cover_count++
			if(cover_count == 2)
				nearby_allies = list()
				nearby_officers = list()
				for(var/mob/living/simple_animal/hostile/human/H in range(role == "officer" ? 4 : 8, src))
					if(H.faction != faction) continue
					if(H != src && get_dist(src, H) <= 4)
						nearby_allies += H
					if(role != "officer" && H.role == "officer")
						nearby_officers += H
			score += 100
			
			// Flanking bonus: prefer positions that are at a different angle from current
			if(cover_count == 1)
				current_dir = get_dir(src, enemy)
			var/new_dir = get_dir(T, enemy)
			if(new_dir != current_dir)
				score += 40
			
			// Check LOS from cover to enemy (we want cover that breaks LOS or allows peeking)
			if(!ai_check_los(T, enemy))
				score += 50 // Good, breaks LOS
			else
				score -= 30 // Bad, enemy can still see us here
				
			// Penalty for being too close to other allies (avoid grenades/clumping)
			if(cover_count == 1)
				for(var/mob/living/simple_animal/hostile/human/H in range(1, T))
					if(H != src && H.faction == faction)
						score -= 60
				// Small bonus for being within sight of an officer (leadership)
				if(role != "officer")
					for(var/mob/living/simple_animal/hostile/human/H in range(5, T))
						if(H.role == "officer" && H.faction == faction)
							score += 20
							break
			else
				for(var/mob/living/simple_animal/hostile/human/H in nearby_allies)
					if(within_reach(T, H))
						score -= 60
				if(role != "officer")
					for(var/mob/living/simple_animal/hostile/human/H in nearby_officers)
						if(get_dist(T, H) <= 5)
							score += 20
							break
					
		if(score > best_score)
			best_score = score
			best_turf = T
			
	return best_turf

// Checks if there is a friendly unit between the source and the target
/mob/living/simple_animal/hostile/human/proc/check_friendly_fire(atom/target)
	if(!target) return FALSE
	var/turf/start = get_turf(src)
	var/turf/end = get_turf(target)
	if(!start || !end) return FALSE
	
	var/list/turfs = getline2(start, end, FALSE)
	for(var/turf/T in turfs)
		if(T == end) continue
		for(var/mob/living/L in T) // any storey: the storey is checked below
			if(L.stat == DEAD) continue
			// Only friends on the storey the shot leaves or the one it goes to can be hit.
			if(!same_storey(L, src) && !same_storey(L, target)) continue
			if(ishuman(L))
				var/mob/living/human/H = L
				if(H.faction_text == faction)
					return TRUE
			else if(istype(L, /mob/living/simple_animal/hostile/human))
				var/mob/living/simple_animal/hostile/human/HH = L
				if(HH.faction == faction)
					return TRUE
	return FALSE

// Combat-specific AI behaviors and stance handling

/mob/living/simple_animal
	var/predator_avoids_humans = TRUE
	var/predator_territorial_exception = FALSE
	var/predator_stalk_duration = 50
	var/predator_stalk_min_dist = 3
	var/predator_charge_windup = 30
	var/tmp/predator_stalk_until = 0
	var/tmp/predator_charge_until = 0
	var/tmp/predator_retreat_until = 0

/mob/living/simple_animal/proc/handle_predator_combat_stance()
	switch (stance)
		if (HOSTILE_STANCE_IDLE)
			if (target_mob || !is_natural_predator() || !predator_avoids_humans || !isturf(loc))
				return FALSE
			var/scan = idle_vision_range || 7
			for (var/mob/living/human/H in ListTargets(scan))
				if (H.stat == DEAD || !same_storey(src, H) || los_terrain_ray_blocked(src, H))
					continue
				if (predator_try_retreat(H))
					return TRUE
			return FALSE

		if (HOSTILE_STANCE_STALK)
			if (!target_mob || !SA_attackable(target_mob) || !can_reach_tree_climber(target_mob))
				LoseTarget()
				return TRUE
			if (storey_of(src) != storey_of(target_mob) || storey_blocks(src, target_mob))
				LoseTarget()
				return TRUE
			if (chase_give_up_distance > 0 && get_dist(src, target_mob) >= chase_give_up_distance)
				LoseTarget()
				return TRUE
			var/sight = aggro_vision_range || 9
			if (!(target_mob in view(sight, src)) || los_terrain_ray_blocked(src, target_mob))
				LoseTarget()
				return TRUE
			if (ishuman(target_mob) && target_mob != provoked_by && predator_has_alternative_food())
				LoseTarget()
				return TRUE
			if (health < maxHealth * 0.4 && !predator_territorial_exception && predator_try_retreat(target_mob))
				return TRUE
			set_dir(get_dir(src, target_mob))
			if (world.time >= predator_stalk_until)
				stance = HOSTILE_STANCE_ATTACK
				stance_step = 0
				custom_emote(1, "lunges at [target_mob]!")
				AttackTarget()
				return TRUE
			var/dist = get_dist(src, target_mob)
			if (dist > predator_stalk_min_dist && turns_since_move >= move_to_delay && isturf(loc) && !resting && !buckled && canmove && !(stop_automated_movement_when_pulled && pulledby))
				if (smart_step_towards(target_mob))
					turns_since_move = 0
			return TRUE

		if (HOSTILE_STANCE_ALERT)
			if (!is_natural_predator())
				return FALSE
			if (!target_mob || !SA_attackable(target_mob) || !can_reach_tree_climber(target_mob))
				LoseTarget()
				return TRUE
			if (storey_of(src) != storey_of(target_mob) || storey_blocks(src, target_mob))
				LoseTarget()
				return TRUE
			var/sight = aggro_vision_range || 9
			if (!(target_mob in view(sight, src)) || los_terrain_ray_blocked(src, target_mob))
				LoseTarget()
				return TRUE
			if (predator_territorial_exception)
				var/starving_hunt = ishuman(target_mob) && starves && simplehunger < predator_starving_hunger && !predator_has_alternative_food()
				if (!starving_hunt && get_dist(src, target_mob) > predator_encroach_range + 2)
					var/mob/living/backed_off = target_mob
					custom_emote(1, "drops back down with a low growl, letting [backed_off] go.")
					LoseTarget()
					return TRUE
				set_dir(get_dir(src, target_mob))
				if (world.time >= predator_charge_until)
					stance = HOSTILE_STANCE_ATTACK
					stance_step = 0
					visible_message(SPAN_DANGER("\The [src] charges at [target_mob]!"))
					AttackTarget()
				return TRUE
			else
				if (ishuman(target_mob) && !predator_will_hunt(target_mob))
					if (!predator_try_retreat(target_mob))
						LoseTarget()
					return TRUE
				set_dir(get_dir(src, target_mob))
				if (world.time >= predator_charge_until)
					stance = HOSTILE_STANCE_ATTACK
					stance_step = 0
					AttackTarget()
				return TRUE

		if (HOSTILE_STANCE_ATTACK)
			if (is_natural_predator() && target_mob && health < maxHealth * 0.4 && !predator_territorial_exception)
				if (predator_try_retreat(target_mob))
					return TRUE
	return FALSE

/mob/living/simple_animal/proc/npc_subtile_combat_wander(turf/destination)
	if (npc_subtile_enabled && npc_subtile_pursuit_enabled)
		return ai_step(destination, move_to_delay, TRUE)
	if (!npc_subtile_enabled && (npc_subtile_transaction || npc_subtile_pulse || (npc_subtile_offset_owned && (step_x || step_y))))
		return FALSE
	if (!npc_subtile_enabled && npc_subtile_pursuit)
		npc_subtile_stop_pursuit()
	return Move(destination)

/mob/living/simple_animal/handle_combat_behaviour(t_behaviour)
	if (stat == DEAD || stat == UNCONSCIOUS)
		return FALSE
	a_intent = I_HARM
	if (food_distraction_tick() || predator_feeding_tick())
		return t_behaviour

	if (t_behaviour == "hunt" || (t_behaviour == "defends" && target_mob))
		if(prob(50))
			if(!isemptylist(hostilesounds))
				playsound(src, pick(hostilesounds), 60)
		if (isturf(loc) && !resting && !buckled && canmove)
			turns_since_move++
			if (turns_since_move >= move_to_delay && stance == HOSTILE_STANCE_IDLE && world.time >= predator_retreat_until && !npc_subtile_flee)
				if (!(stop_automated_movement_when_pulled && pulledby))
					var/moved = FALSE
					if (istype(src, /mob/living/simple_animal/hostile/human/skeleton/attacker) || istype(src, /mob/living/simple_animal/hostile/wizard/moldy_man/attacker))
						if (prob(20) && get_dist(src, locate(/obj/effect/landmark/npctarget)) > 11)
							walk_to(src, locate(/obj/effect/landmark/npctarget), TRUE, move_to_delay)
							moved = TRUE
						else
							var/list/valid_dirs = get_valid_move_dirs()
							if (valid_dirs.len)
								var/moving_to = pick(valid_dirs)
								set_dir(moving_to)
								if (Move(get_step(src, moving_to)))
									moved = TRUE
					else
						var/list/valid_dirs = get_valid_move_dirs()
						if (valid_dirs.len)
							var/moving_to = pick(valid_dirs)
							set_dir(moving_to)
							if (npc_subtile_combat_wander(get_step(src, moving_to)))
								moved = TRUE
					if (moved)
						turns_since_move = 0
		switch(stance)
			if (HOSTILE_STANCE_IDLE)
				if (!target_mob || !(target_mob in view(idle_vision_range, src)) || target_mob.stat != CONSCIOUS)
					npc_set_combat_target(FindTarget())
					stance_step = 0
				if (!target_mob)
					handle_predator_combat_stance()
			if (HOSTILE_STANCE_TIRED)
				stance_step++
				if (stance_step >= 5)
					if (target_mob && (target_mob in view(idle_vision_range, src)))
						stance = HOSTILE_STANCE_ATTACK
					else
						stance = HOSTILE_STANCE_IDLE

			if (HOSTILE_STANCE_STALK)
				handle_predator_combat_stance()

			if (HOSTILE_STANCE_ALERT)
				if (handle_predator_combat_stance())
					return t_behaviour
				var/found_mob = FALSE
				if (target_mob && (target_mob in view(aggro_vision_range, src)))
					if ((SA_attackable(target_mob)))
						stance_step = max(0, stance_step)
						stance_step++
						found_mob = TRUE
						set_dir(get_dir(src, target_mob))

						if (stance_step in list(0, 3, 5))
							var/action = pick("stares alertly at [target_mob].", "closely watches [target_mob].")
							if (action)
								custom_emote(1, action)
								if(!isemptylist(hostilesounds))
									playsound(src, pick(hostilesounds), 60)
				if (!found_mob)
					stance_step--

				if (stance_step <= -10)
					stance = HOSTILE_STANCE_IDLE
				if (stance_step >= 1 || (behaviour == "hostile"))
					stance = HOSTILE_STANCE_ATTACK
					AttackTarget()

			if (HOSTILE_STANCE_ATTACK)
				if (handle_predator_combat_stance())
					return t_behaviour
				if (destroy_surroundings)
					DestroySurroundings()
				AttackTarget()
				if (stance_step >= 20)
					custom_emote(1, "is worn out and needs to rest.")
					stance = HOSTILE_STANCE_TIRED
					stance_step = 0
					walk(src, 0)

	else if (t_behaviour == "hostile")
		if (isturf(loc) && !resting && !buckled && canmove)
			turns_since_move++
			if (turns_since_move >= move_to_delay && stance == HOSTILE_STANCE_IDLE && world.time >= predator_retreat_until && !npc_subtile_flee)
				var/moved = FALSE
				if(istype(src, /mob/living/simple_animal/hostile))
					var/mob/living/simple_animal/hostile/H = src
					if(H.pathfind_target)
						if(get_dist(src, H.pathfind_target) > 2)
								// Mobs without targeting use do_movement() directly
							if(!targeting)
								src.do_movement(H.pathfind_target)
							moved = TRUE
						else
							H.pathfind_target = null
				
				if(!moved)
					var/list/valid_dirs = get_valid_move_dirs()
					if (valid_dirs.len)
						var/moving_to = pick(valid_dirs)
						var/turf/move_to_turf = get_step(src, moving_to)
						if (!(istype(loc, /turf/floor/trench) && !istype(move_to_turf, /turf/floor/trench)))
							set_dir(moving_to)
							if (npc_subtile_combat_wander(move_to_turf))
								moved = TRUE
				
				if (moved)
					turns_since_move = 0
		switch(stance)
			if (HOSTILE_STANCE_IDLE)
				if (!target_mob || !(target_mob in view(idle_vision_range, src)) || target_mob.stat != CONSCIOUS)
					npc_set_combat_target(FindTarget())
					if (target_mob)
						walk(src, 0) // Stop the pathfinding walk before entering combat
						if (stance == HOSTILE_STANCE_IDLE)
							stance = HOSTILE_STANCE_ATTACK
						if (stance == HOSTILE_STANCE_ATTACK && target_mob && !within_reach(target_mob, src))
							AttackTarget()
					else if (is_natural_predator())
						handle_predator_combat_stance()
			if (HOSTILE_STANCE_STALK)
				handle_predator_combat_stance()
			if (HOSTILE_STANCE_ALERT)
				if (handle_predator_combat_stance())
					return t_behaviour
				if (target_mob && (target_mob in view(aggro_vision_range, src)))
					if ((SA_attackable(target_mob)))
						set_dir(get_dir(src, target_mob))
						stance = HOSTILE_STANCE_ATTACK
						AttackTarget()
					else
						npc_set_combat_target(FindTarget())
				else
					npc_set_combat_target(FindTarget())
			if (HOSTILE_STANCE_TIRED)
				if (target_mob && (target_mob in view(aggro_vision_range, src)))
					if ((SA_attackable(target_mob)))
						set_dir(get_dir(src, target_mob))
						stance = HOSTILE_STANCE_ATTACK
						AttackTarget()
					else
						npc_set_combat_target(FindTarget())
				else
					npc_set_combat_target(FindTarget())
			if (HOSTILE_STANCE_ATTACK)
				if (handle_predator_combat_stance())
					return t_behaviour
				if (destroy_surroundings)
					DestroySurroundings()
				AttackTarget()
		return t_behaviour
	return FALSE

/mob/living/simple_animal/proc/FindTarget()
	var/atom/T = null
	if(!istype(src, /mob/living/simple_animal/hostile/human))
		stop_automated_movement = FALSE
	var/vision_range = (stance == HOSTILE_STANCE_IDLE) ? (idle_vision_range || 7) : (aggro_vision_range || 9)
	var/list/the_targets = ListTargets(vision_range)

	if (behaviour == "hostile" && !is_natural_predator())
		stance = HOSTILE_STANCE_ATTACK
	for (var/atom/A in the_targets)
		if (A == src)
			continue
		if (isliving(A))
			var/mob/living/L = A
			if (L.stat == DEAD)
				continue

			var/target_faction = null
			if (istype(L, /mob/living/human))
				var/mob/living/human/RH = L
				target_faction = RH.faction_text
			else if (istype(L, /mob/living/simple_animal))
				var/mob/living/simple_animal/SA = L
				target_faction = SA.faction

			if (!target_faction) continue
			// Only what is on its own storey: the floor between is in the way (storey_npcs.dm).
			if (storey_of(L) != storey_of(src)) continue

			if (target_faction == faction)
				continue

			// Special initiation rule: School and Ministry only attack Moldywart faction on sight.
			if (faction == "School" || faction == "Ministry")
				if (target_faction != "Moldywart")
					continue
			
			if (ishuman(L))
				var/mob/living/human/RH = L
				if (RH in friends) continue
				if (RH.wolfman && istype(src, /mob/living/simple_animal/hostile/wolf)) continue
				if (RH.lizard && istype(src, /mob/living/simple_animal/hostile/alligator)) continue
				// Wild predators leave people alone unless starving or crowded.
				if (!predator_will_hunt(RH)) continue
			else
				if (istype(L, /mob/living/simple_animal/civilian) && istype(src, /mob/living/simple_animal/hostile/human/redmenian_ng)) continue
				if (L in friends) continue
				if (map.ID == MAP_VOYAGE) continue
				// A fed predator lets other animals graze in peace.
				if (!predator_will_hunt_prey(L)) continue

			// Recently gave up chasing it.
			if (chase_cooling_down(L)) continue
			// Not seen behind a ridge (los_terrain.dm).
			if (los_terrain_ray_blocked(src, L)) continue
			// Out of reach up a tree (tree_climbing.dm).
			if (!can_reach_tree_climber(L)) continue

			T = L
			break
	if (T)
		if (!predator_enter_human_stance(T))
			if (!istype(src, /mob/living/simple_animal/hostile/human))
				custom_emote(1, "stares alertly at [T].")
			else
				var/mob/living/simple_animal/hostile/human/HM = src
				if (HM.messages["enemy_sighted"] && prob(25))
					HM.say(HM.messages["enemy_sighted"], HM.language)

			stance = HOSTILE_STANCE_ATTACK
	return T

/mob/living/simple_animal/proc/predator_enter_human_stance(mob/living/T)
	if (!istype(T) || !is_natural_predator() || !ishuman(T) || T == provoked_by || !predator_avoids_humans)
		return FALSE
	if (predator_territorial_exception)
		stance = HOSTILE_STANCE_ALERT
		stance_step = 0
		predator_charge_until = world.time + predator_charge_windup
		predator_stalk_until = 0
		set_dir(get_dir(src, T))
		visible_message(SPAN_DANGER("\The [src] rears up on its hind legs and roars a warning at [T]!"))
		if (!isemptylist(hostilesounds))
			playsound(src, pick(hostilesounds), 75)
		else if (istype(src, /mob/living/simple_animal/hostile/bear))
			playsound(src, 'sound/animals/bear/beargrowl.ogg', 75)
	else
		stance = HOSTILE_STANCE_STALK
		stance_step = 0
		predator_stalk_until = world.time + predator_stalk_duration
		predator_charge_until = 0
		set_dir(get_dir(src, T))
		custom_emote(1, "crouches low and begins stalking [T].")
		if (!isemptylist(hostilesounds))
			playsound(src, pick(hostilesounds), 60)
	return TRUE

// Staged pursuit adapter. No type enables it until every movement producer for
// that type has a safe handoff to and from owned partial positions.
/mob/living/simple_animal
	var/npc_subtile_pursuit_enabled = FALSE
	var/tmp/datum/npc_subtile_pursuit/npc_subtile_pursuit

/mob/living/simple_animal/proc/npc_subtile_pursuit_unsettled()
	return npc_subtile_offset_owned && (step_x || step_y)

/mob/living/simple_animal/proc/npc_subtile_stop_pursuit(cancel_pending = TRUE)
	if (cancel_pending)
		npc_subtile_cancel_pending("pursuit")
	var/datum/npc_subtile_pursuit/P = npc_subtile_pursuit
	if (!P)
		return
	P.cancelled = TRUE
	npc_subtile_pursuit = null
	if (move_gen == P.generation)
		npc_subtile_release_generation(P.generation, TRUE)
		moving = FALSE
		found_path = list()
		if (target_obj == P.target)
			target_obj = null

/mob/living/simple_animal/proc/npc_subtile_start_pursuit(mob/living/target, side_direction = 0)
	if (npc_subtile_can_defer())
		return npc_subtile_defer_intent("pursuit", target, null, null, null, side_direction)
	if (!npc_subtile_pursuit_enabled || !npc_subtile_enabled || !npc_subtile_ready() || !target || !SA_attackable(target) || target_mob != target || (side_direction && !(side_direction in alldirs)))
		return FALSE
	if (!((target in view(aggro_vision_range, src)) || (target in view(idle_vision_range, src))))
		return FALSE
	npc_subtile_pending_intent = null
	if (npc_subtile_pursuit && npc_subtile_pursuit.target == target && npc_subtile_pursuit.valid())
		if (side_direction in alldirs)
			npc_subtile_pursuit.pending_side = side_direction
			npc_subtile_pursuit.pending_side_origin = get_turf(src)
			npc_subtile_pursuit.pending_side_target = get_turf(target)
		return TRUE
	npc_subtile_stop_pursuit()
	// Pursuit takes the movement worker, never the durable leash relationship.
	npc_subtile_stop_follow()
	npc_subtile_stop_flee()
	npc_subtile_stop_pet_walk()
	npc_subtile_stop_wild_walk()
	// Stop the engine's flee walk before taking movement ownership.
	walk(src, 0)
	// Invalidate any older do_movement loop before taking its path state.
	move_gen++
	target_obj = target
	found_path = list()
	moving = TRUE
	var/datum/npc_subtile_pursuit/P = new
	P.actor = src
	P.target = target
	P.generation = move_gen
	P.expected_stance = stance
	if (side_direction in alldirs)
		P.pending_side = side_direction
		P.pending_side_origin = get_turf(src)
		P.pending_side_target = get_turf(target)
	npc_subtile_pursuit = P
	spawn(0)
		P.perform()
	return TRUE

/datum/npc_subtile_pursuit
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/mob/living/target
	var/generation
	var/expected_stance
	var/pending_side = 0
	var/turf/pending_side_origin
	var/turf/pending_side_target
	var/cancelled = FALSE

/datum/npc_subtile_pursuit/proc/valid()
	return !cancelled && actor && !isDeleted(actor) && actor.npc_subtile_pursuit == src && actor.npc_subtile_pursuit_enabled && actor.npc_subtile_enabled && actor.npc_subtile_ready() && !actor.npc_subtile_pet_walk && actor.moving && actor.move_gen == generation && target && !isDeleted(target) && actor.target_obj == target && actor.target_mob == target && actor.stance == expected_stance && actor.SA_attackable(target) && ((target in view(actor.aggro_vision_range, actor)) || (target in view(actor.idle_vision_range, actor)))

/datum/npc_subtile_pursuit/proc/try_direction(direction, interval)
	if (!valid() || !(direction in alldirs))
		return FALSE
	return actor.ai_step_wait(get_step(actor, direction), interval, src)

// A cancelled pulse can cross a turf boundary before reaching its endpoint.
// Recover one owned axis through native collision before an adjacent attack.
/datum/npc_subtile_pursuit/proc/settle_axis()
	if (!valid() || !actor.npc_subtile_pursuit_unsettled())
		return
	actor.npc_subtile_settle_axis(src, actor.move_to_delay)

// The latest AI-tick side choice waits for the current pulse instead of moving
// concurrently with it. The choice itself is made only by MoveToTarget.
/datum/npc_subtile_pursuit/proc/perform_side(direction, interval)
	if (!valid())
		return
	var/started = world.time
	var/deadline = started + interval
	var/list/before = actor.npc_subtile_snapshot()
	if (!try_direction(direction, interval) && valid() && world.time == started && human_subtile_same(before, actor.npc_subtile_snapshot()))
		try_direction(turn(direction, 180), interval)
	if (valid() && world.time < deadline)
		sleep(deadline - world.time)
	else if (valid() && world.time == started)
		sleep(0)

/datum/npc_subtile_pursuit/proc/perform()
	try
		perform_loop()
	catch (var/exception/npc_pursuit_error)
		finish()
		throw npc_pursuit_error
	finish()

/datum/npc_subtile_pursuit/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_pursuit == src)
		actor.npc_subtile_stop_pursuit(FALSE)
	actor = null
	target = null

/datum/npc_subtile_pursuit/proc/perform_loop()
	while (valid() && (get_dist(actor, target) > 1 || actor.npc_subtile_pursuit_unsettled()))
		if (get_dist(actor, target) <= 1 && actor.npc_subtile_pursuit_unsettled())
			settle_axis()
			continue
		var/side_direction = pending_side
		var/turf/side_origin = pending_side_origin
		var/turf/side_target = pending_side_target
		pending_side = 0
		pending_side_origin = null
		pending_side_target = null
		if ((side_direction in alldirs) && get_turf(actor) == side_origin && get_turf(target) == side_target)
			perform_side(side_direction, actor.move_to_delay)
			continue
		if (actor.loc == actor.last_loc)
			actor.stuck_ticks++
		else
			actor.stuck_ticks = 0
			actor.last_loc = actor.loc
		if (actor.stuck_ticks >= 6 && actor.destroy_surroundings)
			actor.DestroySurroundings()
			if (!valid())
				break
			actor.stuck_ticks = 0
		else if (actor.stuck_ticks >= 4)
			actor.found_path = list()
		if (actor.found_path.len)
			var/turf/path_end = actor.found_path[actor.found_path.len]
			if (get_dist(path_end, get_turf(target)) > 2)
				actor.found_path = list()
		var/direction = 0
		if (actor.found_path.len)
			var/turf/next = actor.found_path[1]
			if (actor.loc == next)
				actor.found_path.Cut(1, 2)
				next = actor.found_path.len ? actor.found_path[1] : get_turf(target)
			else if (get_dist(actor, next) > 1)
				actor.found_path = list()
			if (next)
				direction = get_dir(actor, next)
		else
			var/path_found = actor.get_path()
			if (!valid())
				break
			if (!path_found)
				direction = get_dir(actor, target)
		if (!valid())
			break
		var/delay = actor.found_path.len ? actor.move_to_delay : max(actor.move_to_delay, 10)
		var/started = world.time
		var/deadline = started + delay
		if (direction && valid())
			var/list/before = actor.npc_subtile_snapshot()
			var/arrived = try_direction(direction, delay)
			// Only an immediately blocked attempt may try the legacy side choices
			// in the same interval. Partial progress never buys a second interval.
			if (!arrived && valid() && world.time == started && human_subtile_same(before, actor.npc_subtile_snapshot()))
				if (actor.stuck_ticks < 3)
					var/side_dir = pick(turn(direction, 90), turn(direction, -90))
					if (!try_direction(side_dir, delay) && valid() && world.time == started && human_subtile_same(before, actor.npc_subtile_snapshot()))
						try_direction(turn(side_dir, 180), delay)
				else
					actor.DestroySurroundings()
		if (valid() && world.time < deadline)
			sleep(deadline - world.time)
		else if (valid() && world.time == started)
			sleep(0)

/mob/living/simple_animal/proc/MoveToTarget()
	if (!target_mob || !SA_attackable(target_mob))
		if (npc_subtile_pursuit_enabled)
			npc_subtile_stop_pursuit()
		stance = HOSTILE_STANCE_IDLE
		walk(src, 0)
		return
	if (!npc_subtile_enabled && (npc_subtile_transaction || npc_subtile_pulse || (npc_subtile_offset_owned && (step_x || step_y))))
		return
	if (!npc_subtile_enabled && npc_subtile_pursuit)
		npc_subtile_stop_pursuit()
	// On a storey, the way there follows its floor and stairs (storey_npcs.dm).
	if (loft_floor && npc_storey_chase())
		return
	if (npc_subtile_enabled && npc_subtile_pursuit_enabled)
		// Match the legacy AI-tick stuck observation and random side choice.
		// Physical execution remains serialized with the active pulse.
		if (loc == last_loc)
			stuck_ticks++
		else
			stuck_ticks = 0
			last_loc = loc
		if (target_mob in view(aggro_vision_range, src))
			stance = HOSTILE_STANCE_ATTACK
			if (stuck_ticks >= 3)
				var/dir_to_target = get_dir(src, target_mob)
				var/side_step_dir = pick(turn(dir_to_target, 90), turn(dir_to_target, -90))
				npc_subtile_start_pursuit(target_mob, side_step_dir)
				if (stuck_ticks >= 6 && destroy_surroundings)
					DestroySurroundings()
				stuck_ticks = 0
			else
				npc_subtile_start_pursuit(target_mob)
		else if (target_mob in view(idle_vision_range, src))
			npc_subtile_start_pursuit(target_mob)
		else
			npc_subtile_stop_pursuit()
		return

	// Stuck detection
	if (loc == last_loc)
		stuck_ticks++
	else
		stuck_ticks = 0
		last_loc = loc

	if (target_mob in view(aggro_vision_range, src))
		stance = HOSTILE_STANCE_ATTACK
		
		if (stuck_ticks >= 3)
			// Try to find a way around by stepping perpendicular to target
			var/dir_to_target = get_dir(src, target_mob)
			var/side_step_dir = pick(turn(dir_to_target, 90), turn(dir_to_target, -90))
			if (!step(src, side_step_dir))
				step(src, turn(side_step_dir, 180))
			
			// If really stuck, maybe try to break things
			if (stuck_ticks >= 6 && destroy_surroundings)
				DestroySurroundings()
				
			stuck_ticks = 0 // Reset counter after attempt
		else
			src.do_movement(target_mob) // Use do_movement for consistent pathfinding

	else if (target_mob in view(idle_vision_range, src))
		src.do_movement(target_mob) // Use do_movement for consistent pathfinding

/mob/living/simple_animal/proc/AttackTarget()
	// Its prey is down: a predator stops to eat instead of looking for the next one.
	if (isliving(target_mob) && target_mob.stat == DEAD && within_reach(src, target_mob) && start_feeding(target_mob))
		return FALSE
	if (!target_mob || !SA_attackable(target_mob) || !can_reach_tree_climber(target_mob))
		LoseTarget()
		return FALSE
	// Gone up or down the stairs: follow them, or give up (storey_npcs.dm).
	if (storey_of(src) != storey_of(target_mob))
		if (!npc_storey_chase())
			LoseTarget()
		return FALSE
	// A fed predator lets a person who never hurt it back away.
	if (ishuman(target_mob) && !predator_will_hunt(target_mob) && get_dist(src, target_mob) > predator_chase_range)
		LoseTarget()
		return FALSE
	if (is_natural_predator() && health < maxHealth * 0.4 && !predator_territorial_exception && predator_try_retreat(target_mob))
		return FALSE
	// A long chase that never lands a bite, or a target that got far enough
	// away, ends the chase; the animal wanders off.
	if (chase_note_progress())
		return FALSE
	if (!(target_mob in view(aggro_vision_range, src)))
		LostTarget()
		return FALSE
	// Gone through a storey floor: lost, as on another z-level.
	if (storey_blocks(src, target_mob))
		LostTarget()
		return FALSE
	if (within_reach(src, target_mob))
		// Turf adjacency alone is insufficient after an interrupted owned pulse.
		if (npc_subtile_pursuit_enabled && npc_subtile_pursuit_unsettled())
			if (!npc_subtile_pursuit)
				npc_subtile_start_pursuit(target_mob)
			return FALSE
		// AI continues to decide attacks on its normal ticks, after an owned step.
		if (npc_subtile_pursuit_enabled && npc_subtile_pursuit && npc_subtile_transaction)
			return FALSE
		// One bite per cooldown, however many callers reach this in a tick.
		if (uses_paced_bites())
			if (world.time < next_melee_attack)
				return TRUE
			next_melee_attack = world.time + melee_attack_cooldown()
		AttackingTarget()
		chase_reset()
		return TRUE
	else
		MoveToTarget()

/mob/living/simple_animal/proc/AttackingTarget()
	if (!Adjacent(target_mob) || storey_out_of_reach(src, target_mob))
		return
	playsound(src.loc, attack_sound, 100, TRUE, 2)
	custom_emote(1, "[attack_verb] [target_mob]!")

	// This path applies damage directly, bypassing attack_generic's audit logs.
	// Keep the same attempted-attack semantics, independent of armor or Help.
	if (isliving(target_mob))
		append_attack_log(text("\[[time_stamp()]\] <font color='red'>attacked [target_mob.name] ([target_mob.ckey])</font>"))
		target_mob.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>was attacked by [name] ([ckey])</font>"))
	var/damage = rand(melee_damage_lower, melee_damage_upper)
	if (ishuman(target_mob))
		var/mob/living/human/H = target_mob
		var/obj/item/organ/external/affecting = H.get_organ(animal_bite_zone())
		if (!affecting || affecting.is_stump())
			affecting = H.get_organ("chest")
		// Observe before damage: the same blow may incapacitate the victim.
		// Never disclose an unseen animal or infer injury from the attack emote.
		var/client/observing_client = H.client
		var/observed_attack = observing_client && observing_client.mob == H && observing_client.eye == H && H.stat == CONSCIOUS && H.sleeping <= 0 && !H.blinded && !H.eye_blind && !(H.sdisabilities & BLIND) && !H.find_trait("Blind") && !H.paralysis && H.see_invisible >= invisibility && (src in view(H))
		var/previous_damage = H.getBruteLoss() + H.getBurnLoss()
		var/attached_before = affecting && affecting.owner == H
		var/injury_limb = affecting ? affecting.limb_name : null
		if (istype(src, /mob/living/simple_animal/mouse))
			try_infect(H, 3, "plague")

		if (prob(95) || !can_bite_limbs_off)
			// Bites tear more than they crush: one heavy enough to break a bone
			// only sometimes does. The guard expires by itself after this tick.
			if (!prob(bite_fracture_chance))
				H.bite_fracture_guard = world.time + 1
			H.apply_damage(damage, BRUTE, affecting, H.run_armor_check(affecting, HIT_CUT), sharp=1, edge=1)
			H.bite_fracture_guard = 0
		else
			affecting.droplimb(FALSE, DROPLIMB_EDGE)
			visible_message("\The [src] bites off [H]'s limb!")
			for(var/mob/living/human/NB in view(6, src))
				NB.adjust_mood(-(10), "seeing someone maimed")
		var/lost_limb = attached_before && (!affecting || affecting.owner != H)
		if (observed_attack && (lost_limb || H.getBruteLoss() + H.getBurnLoss() > previous_damage))
			civ13_player_help().record_animal_injury(observing_client, H, src, injury_limb, lost_limb)
		do_attack_animation(H)
		if (H.stat == DEAD)
			start_feeding(H)
	else if (isliving(target_mob))
		var/mob/living/L = target_mob
		if (istype(L, /mob/living/simple_animal))
			var/mob/living/simple_animal/prey = L
			prey.note_harm("predators")
		L.adjustBruteLoss(damage)
		do_attack_animation(L)
		if (L.stat == DEAD)
			start_feeding(L)
			return L
		if (istype(target_mob, /mob/living/simple_animal))
			var/mob/living/simple_animal/SA = target_mob
			if (SA.behaviour == "defends" || SA.behaviour == "hunt")
				if (SA.stance != HOSTILE_STANCE_ATTACK)
					SA.stance = HOSTILE_STANCE_ATTACK
					SA.stance_step = 7
					SA.npc_set_combat_target(src)
		return L

// Torso-weighted, so a run of bites wounds rather than wrecks every limb.
/mob/living/simple_animal/proc/animal_bite_zone()
	return pickweight(list("chest" = 29, "groin" = 15, "l_arm" = 9, "r_arm" = 9, "l_leg" = 9, "r_leg" = 9, "l_hand" = 4, "r_hand" = 4, "l_foot" = 4, "r_foot" = 4, "head" = 4))

// Animals that fight through the generic AttackTarget path. Human NPCs,
// wizard-school NPCs and the beetle keep their own attack timing.
/mob/living/simple_animal/proc/uses_paced_bites()
	return !istype(src, /mob/living/simple_animal/hostile/human) && !istype(src, /mob/living/simple_animal/wizard) && !istype(src, /mob/living/simple_animal/hostile/wizard) && !istype(src, /mob/living/simple_animal/hostile/phosphor_beetle)

/mob/living/simple_animal/proc/melee_attack_cooldown()
	if (melee_attack_delay > 0)
		return melee_attack_delay
	return max(20, min(40, move_to_delay * 10))

/mob/living/simple_animal/proc/is_natural_predator()
	return (predatory_carnivore || carnivore) && uses_paced_bites()

// Returns TRUE when reachable non-human food exists within FindTarget() perception range.
/mob/living/simple_animal/proc/predator_has_alternative_food()
	if (!isturf(loc))
		return FALSE
	var/scan = (stance == HOSTILE_STANCE_IDLE) ? (idle_vision_range || 7) : (aggro_vision_range || 9)
	for (var/atom/A in range(scan, src))
		if (A == src)
			continue
		if (istype(A, /obj/item/weapon/reagent_containers/food/snacks))
			var/obj/item/weapon/reagent_containers/food/snacks/FD = A
			if (!isturf(FD.loc) || !same_storey(FD, src) || storey_blocks(src, FD) || los_terrain_ray_blocked(src, FD))
				continue
			if (FD.is_predator_bait())
				return TRUE
			if (scavenger && !istype(FD, /obj/item/weapon/reagent_containers/food/snacks/poo))
				return TRUE
		else if (isliving(A))
			var/mob/living/ML = A
			if (!isturf(ML.loc) || !same_storey(ML, src) || storey_blocks(src, ML) || los_terrain_ray_blocked(src, ML) || !can_reach_tree_climber(ML))
				continue
			if (ML.stat == DEAD)
				if (ML.carcass_eaten < carcass_food_value(ML))
					return TRUE
			else if (!ishuman(ML))
				if (ML == provoked_by || chase_cooling_down(ML))
					continue
				if (istype(ML, type) || istype(src, ML.type))
					continue
				if (istype(ML, /mob/living/simple_animal))
					var/mob/living/simple_animal/SA = ML
					if ((SA in friends))
						continue
					if (SA.mob_size > mob_size && istype(SA, /mob/living/simple_animal/hostile))
						continue
					if (SA.faction == faction && istype(SA, /mob/living/simple_animal/hostile))
						continue
				if (predator_will_hunt_prey(ML))
					return TRUE
		else if ((herbivore || granivore) && istype(A, /turf/floor))
			var/turf/floor/GT = A
			if (GT.pasture_ready() && storey_of(src) == 0 && !los_terrain_ray_blocked(src, GT))
				return TRUE
		else if ((herbivore || granivore) && istype(A, /obj/structure/wild))
			var/obj/structure/wild/W = A
			if (wild_browse_plant(W) && same_storey(W, src) && !storey_blocks(src, W) && !los_terrain_ray_blocked(src, W))
				return TRUE
		else if (granivore && istype(A, /obj/structure/farming/plant))
			var/obj/structure/farming/plant/PL = A
			if (isturf(PL.loc) && animal_can_eat(PL) && same_storey(PL, src) && !storey_blocks(src, PL) && !los_terrain_ray_blocked(src, PL))
				return TRUE
	return FALSE

// Wild predators avoid hunting people unless desperate with no alternative food, or territorially encroached.
/mob/living/simple_animal/proc/predator_will_hunt(mob/living/L)
	if (ishuman(L) && L != provoked_by && uses_paced_bites())
		var/mob/living/human/H = L
		if (H.divine_gift("wilds")) // divine_domains.dm
			return FALSE
	if (!ishuman(L) || !is_natural_predator() || L == provoked_by)
		return TRUE
	// Busy with thrown meat: people are left alone until it is eaten or gone.
	if (is_food_distracted())
		return FALSE
	if (!predator_avoids_humans)
		return TRUE
	if (predator_territorial_exception && get_dist(src, L) <= predator_encroach_range)
		return TRUE
	if (starves && simplehunger < predator_starving_hunger && !predator_has_alternative_food())
		return TRUE
	return FALSE

/mob/living/simple_animal/proc/predator_should_retreat(mob/living/H)
	if (!istype(H) || H.stat == DEAD || !isturf(loc) || !isturf(H.loc) || z != H.z)
		return FALSE
	if (client || stat != CONSCIOUS || !is_natural_predator() || !predator_avoids_humans)
		return FALSE
	if (feeding_on || is_food_distracted() || !canmove || resting || buckled)
		return FALSE
	if ((H in friends))
		return FALSE
	if (ishuman(H))
		var/mob/living/human/HM = H
		if (HM.wolfman && istype(src, /mob/living/simple_animal/hostile/wolf))
			return FALSE
		if (HM.lizard && istype(src, /mob/living/simple_animal/hostile/alligator))
			return FALSE
	if (health < maxHealth * 0.4 && !predator_territorial_exception)
		return TRUE
	if (ishuman(H) && H != provoked_by && !predator_will_hunt(H))
		return TRUE
	return FALSE

/mob/living/simple_animal/proc/predator_try_retreat(mob/living/H)
	if (!predator_should_retreat(H) || world.time < predator_retreat_until)
		return FALSE
	var/cur_dist = get_dist(src, H)
	var/can_escape = FALSE
	for (var/d in get_valid_move_dirs())
		var/turf/step_turf = get_step(src, d)
		if (step_turf && get_dist(step_turf, H) > cur_dist)
			can_escape = TRUE
			break
	if (!can_escape)
		return FALSE
	var/was_provoked = (H == provoked_by)
	end_food_distraction()
	stop_feeding()
	if (target_mob == H || stance != HOSTILE_STANCE_IDLE)
		LoseTarget()
	if (!was_provoked && chase_applies() && (!predator_territorial_exception || health < maxHealth * 0.4))
		SET_WEAK(chase_given_up_on, H)
		chase_given_up_until = world.time + chase_give_up_cooldown
	predator_stalk_until = 0
	predator_charge_until = 0
	predator_retreat_until = world.time + 50
	custom_emote(1, "backs away warily from [H].")
	var/flee_distance = chase_give_up_distance + 5
	if (npc_subtile_flee_enabled && npc_subtile_enabled)
		var/list/flee_receipt = list()
		if (npc_subtile_start_flee(H, flee_distance, npc_subtile_native_interval(2), flee_receipt))
			var/list/flee_ticket = flee_receipt["ticket"]
			var/flee_remaining = max(0, flee_ticket["expires_at"] - world.time)
			addtimer(CALLBACK(src, PROC_REF(npc_subtile_stop_flee_ticket), flee_ticket), flee_remaining)
	else if (npc_subtile_enabled || npc_subtile_continuous_legacy_ready("flee"))
		walk_away(src, H, flee_distance, 2)
		schedule_native_flee_stop()
	return TRUE

// A hunting or defending animal that gets hurt turns on its attacker and,
// when it is in reach and its bite is ready, bites back at once.
/mob/living/simple_animal/proc/animal_provoked(mob/living/attacker)
	if (!uses_paced_bites() || client || stat != CONSCIOUS || !istype(attacker) || attacker == src || attacker == rider || attacker.stat == DEAD)
		return FALSE
	if (!(behaviour == "hunt" || behaviour == "defends" || behaviour == "hostile") || uses_defensive_retaliation())
		return FALSE
	if (istype(attacker, /mob/living/simple_animal))
		var/mob/living/simple_animal/SA = attacker
		if (SA.faction == faction)
			return FALSE
	// Hurt from chase_give_up_distance or further away (shot from range): it
	// runs from the attacker instead of charging.
	if (chase_applies() && chase_give_up_distance > 0 && get_dist(src, attacker) >= chase_give_up_distance)
		animal_flee_attacker(attacker)
		return FALSE
	predator_stalk_until = 0
	predator_charge_until = 0
	predator_retreat_until = 0
	SET_WEAK(provoked_by, attacker)
	// Being hurt starts a fresh chase, even of a target it gave up on.
	if (chase_given_up_on == attacker)
		chase_forgive()
	SET_WEAK(chase_target, null)
	end_food_distraction()
	stop_feeding()
	if (!target_mob || target_mob.stat == DEAD || !within_reach(src, target_mob))
		npc_set_combat_target(attacker)
	stance = HOSTILE_STANCE_ATTACK
	stance_step = max(stance_step, 6)
	if (target_mob == attacker && within_reach(src, attacker) && world.time >= next_melee_attack && canmove && !resting && !buckled && isturf(loc))
		AttackTarget()
	return TRUE

// Thrown meat draws a starving predator off a person it is chasing or watching.
// An animal anyone has hurt is not fooled, and a fed one has no interest.
/// Returns TRUE when this food can lure predators, such as meat.
/obj/item/weapon/reagent_containers/food/snacks/proc/is_predator_bait()
	return non_vegetarian || istype(src, /obj/item/weapon/reagent_containers/food/snacks/meat) || istype(src, /obj/item/weapon/reagent_containers/food/snacks/rawfish)

/obj/item/weapon/reagent_containers/food/snacks/throw_impact(atom/hit_atom, speed)
	var/mob/living/human/H = thrower
	..()
	if (isturf(hit_atom) && ishuman(H) && !QDELETED(src) && isturf(loc))
		lure_starving_predators(H)

/// Lures nearby hungry predators toward this food thrown by thrower. Returns how many were lured.
/obj/item/weapon/reagent_containers/food/snacks/proc/lure_starving_predators(mob/living/human/thrower)
	var/turf/T = get_turf(src)
	if (!T || !isturf(loc) || !is_predator_bait())
		return 0
	var/lured = 0
	for (var/mob/living/simple_animal/SA in range(9, T))
		if (SA.distract_with_food(src, thrower))
			lured++
	return lured

/mob/living/simple_animal/proc/distract_with_food(obj/item/weapon/reagent_containers/food/snacks/food, mob/living/human/thrower)
	if (client || stat != CONSCIOUS || !is_natural_predator() || provoked_by || !istype(food) || !isturf(food.loc))
		return FALSE
	if (!starves || simplehunger >= predator_starving_hunger)
		return FALSE
	// Only an animal already after a person: chasing, closing in or watching.
	if (!ishuman(target_mob) || target_mob.stat == DEAD)
		return FALSE
	var/turf/T = food.loc
	var/sight = aggro_vision_range || 9
	if (get_dist(src, T) > sight || !(T in view(sight, src)))
		return FALSE
	var/mob/living/prey = target_mob
	LoseTarget()
	distracted_by = food
	distracted_until = world.time + food_distraction_time
	set_dir(get_dir(src, T))
	visible_message("<span class='notice'>\The [src] turns away from [prey] toward \the [food].</span>")
	if (get_dist(src, T) > 1)
		do_movement(food)
	return TRUE

/mob/living/simple_animal/proc/is_food_distracted()
	if (!distracted_by)
		return FALSE
	if (QDELETED(distracted_by) || !isturf(distracted_by.loc) || distracted_by.z != z || world.time > distracted_until || stat != CONSCIOUS)
		end_food_distraction()
		return FALSE
	return TRUE

/mob/living/simple_animal/proc/end_food_distraction()
	if (!distracted_by)
		return
	if (target_obj == distracted_by)
		target_obj = null
		found_path = list()
		move_gen++
		moving = FALSE
	distracted_by = null
	distracted_until = 0

// Each AI tick while distracted: walk to the meat, then eat it. TRUE while busy.
/mob/living/simple_animal/proc/food_distraction_tick()
	if (!is_food_distracted())
		return FALSE
	var/obj/item/weapon/reagent_containers/food/snacks/F = distracted_by
	if (get_dist(src, F) <= 1)
		end_food_distraction()
		npc_subtile_stop_continuous_walk()
		set_dir(get_dir(src, F))
		visible_message("<span class='notice'>\The [src] wolfs down \the [F].</span>")
		finish_eating(400)
		qdel(F)
		return TRUE
	if (!moving || target_obj != F)
		do_movement(F)
	return TRUE

// Natural predators only hunt other animals when hungry. One that is eating, going
// for thrown meat or fed leaves them alone, unless the animal hurt it or is after it.
/mob/living/simple_animal/proc/predator_will_hunt_prey(mob/living/L)
	if (!is_natural_predator() || !starves || L == provoked_by)
		return TRUE
	if (feeding_on || is_food_distracted())
		return FALSE
	if (istype(L, /mob/living/simple_animal))
		var/mob/living/simple_animal/SA = L
		if (SA.target_mob == src)
			return TRUE
	return simplehunger < predator_hunting_hunger

// How much hunger a whole carcass can restore before only bones are left.
/mob/living/simple_animal/proc/carcass_food_value(mob/living/C)
	if (ishuman(C))
		return 600
	return butcher_yield(C) * 200

// A natural predator that brings its prey down stays with the kill and eats.
/mob/living/simple_animal/proc/start_feeding(mob/living/C)
	if (!istype(C) || C.stat != DEAD || C == src || !isturf(C.loc) || C.z != z || storey_blocks(src, C))
		return FALSE
	if (feeding_on == C)
		return TRUE
	if (client || stat != CONSCIOUS || !is_natural_predator() || !starves || simplehunger >= predator_sated_hunger)
		return FALSE
	if (C.carcass_eaten >= carcass_food_value(C))
		return FALSE
	LoseTarget()
	end_food_distraction()
	feeding_on = C
	set_dir(get_dir(src, C))
	visible_message("<span class='notice'>\The [src] stands over \the [C] and starts to eat.</span>")
	return TRUE

/mob/living/simple_animal/proc/stop_feeding()
	if (!feeding_on)
		return
	if (target_obj == feeding_on)
		target_obj = null
		found_path = list()
		move_gen++
		moving = FALSE
	feeding_on = null

// Each AI tick while eating a kill: one bite per bite cooldown until it is full
// or only bones are left. TRUE while busy, so it does not hunt in the meantime.
/mob/living/simple_animal/proc/predator_feeding_tick()
	if (!feeding_on)
		return FALSE
	var/mob/living/C = feeding_on
	if (QDELETED(C) || C.stat != DEAD || !isturf(C.loc) || C.z != z || storey_blocks(src, C) || stat != CONSCIOUS || client || simplehunger >= predator_sated_hunger)
		stop_feeding()
		return FALSE
	var/distance = get_dist(src, C)
	if (distance > 7)
		stop_feeding()
		return FALSE
	if (distance > 1)
		if (!moving || target_obj != C)
			do_movement(C)
		return TRUE
	if (world.time < next_melee_attack)
		return TRUE
	next_melee_attack = world.time + melee_attack_cooldown()
	npc_subtile_stop_continuous_walk()
	set_dir(get_dir(src, C))
	var/value = carcass_food_value(C)
	var/gain = min(predator_feed_bite, value - C.carcass_eaten)
	if (gain > 0)
		C.carcass_eaten += gain
		finish_eating(gain)
	if (C.carcass_eaten >= value)
		stop_feeding()
		finish_carcass(C)
	else if (simplehunger >= predator_sated_hunger)
		stop_feeding()
		visible_message("<span class='notice'>\The [src] has eaten its fill and leaves the rest of \the [C].</span>")
	return TRUE

// Only bones are left of an eaten animal. A person's body is never removed.
/mob/living/simple_animal/proc/finish_carcass(mob/living/C)
	if (ishuman(C))
		visible_message("<span class='notice'>\The [src] leaves what is left of \the [C].</span>")
		return
	var/turf/T = get_turf(C)
	visible_message("<span class='notice'>\The [src] finishes \the [C], leaving only bones.</span>")
	var/bones = butcher_yield(C) - 2
	if (bones >= 1 && T)
		var/obj/item/stack/material/bone/B = new/obj/item/stack/material/bone(T)
		B.name = "[C.name] bone"
		B.amount = bones
	qdel(C)

// Chase give-up: animals (not human NPCs) count the tiles they move after one
// target and give up once chase_give_up_tiles pass without a bite, or once the
// target is chase_give_up_distance tiles or more away. They then
// leave that target alone for chase_give_up_cooldown unless it hurts them.
// Commanded animals chase whoever their owner sets them on.
/mob/living/simple_animal/proc/chase_applies()
	return chase_give_up_tiles > 0 && uses_paced_bites() && !client && !istype(src, /mob/living/simple_animal/hostile/commanded)

/mob/living/simple_animal/proc/chase_reset()
	SET_WEAK(chase_target, target_mob)
	chase_last_turf = get_turf(src)
	chase_tiles = 0

// Adds the tiles moved since the last check. Returns TRUE when it gave up.
/mob/living/simple_animal/proc/chase_note_progress()
	if (!chase_applies() || !target_mob)
		return FALSE
	// Got far enough away: chase_give_up_distance tiles or more.
	if (chase_give_up_distance > 0 && get_dist(src, target_mob) >= chase_give_up_distance)
		chase_give_up()
		return TRUE
	var/turf/T = get_turf(src)
	if (chase_target != target_mob || !chase_last_turf || !T || chase_last_turf.z != T.z)
		chase_reset()
		return FALSE
	chase_tiles += get_dist(chase_last_turf, T)
	chase_last_turf = T
	if (chase_tiles < chase_give_up_tiles || within_reach(src, target_mob))
		return FALSE
	chase_give_up()
	return TRUE

/mob/living/simple_animal/proc/chase_give_up()
	SET_WEAK(chase_given_up_on, target_mob)
	chase_given_up_until = world.time + chase_give_up_cooldown
	SET_WEAK(chase_target, null)
	chase_last_turf = null
	chase_tiles = 0
	custom_emote(1, "gives up the chase.")
	LoseTarget()
	// The step-based route can still be asleep after the combat target is cleared.
	if (chase_given_up_on && target_obj == chase_given_up_on)
		move_gen++
		moving = FALSE
		target_obj = null
		found_path = list()

// TRUE while this animal is leaving a target it recently gave up on alone.
/mob/living/simple_animal/proc/chase_cooling_down(atom/A)
	return A && A == chase_given_up_on && world.time < chase_given_up_until && chase_applies()

// Runs from a distant attacker and leaves it alone for the chase cooldown.
/mob/living/simple_animal/proc/animal_flee_attacker(mob/living/attacker)
	predator_stalk_until = 0
	predator_charge_until = 0
	end_food_distraction()
	stop_feeding()
	if (target_mob == attacker)
		LoseTarget()
	SET_WEAK(chase_given_up_on, attacker)
	chase_given_up_until = world.time + chase_give_up_cooldown
	SET_WEAK(chase_target, null)
	var/flee_distance = chase_give_up_distance + 5
	if (npc_subtile_flee_enabled && npc_subtile_enabled)
		var/list/flee_receipt = list()
		if (npc_subtile_start_flee(attacker, flee_distance, npc_subtile_native_interval(2), flee_receipt))
			var/list/flee_ticket = flee_receipt["ticket"]
			var/flee_remaining = max(0, flee_ticket["expires_at"] - world.time)
			spawn(flee_remaining)
				npc_subtile_stop_flee_ticket(flee_ticket)
	else if (npc_subtile_enabled || npc_subtile_continuous_legacy_ready("flee"))
		walk_away(src, attacker, flee_distance, 2)
		schedule_native_flee_stop()
	return TRUE

/mob/living/simple_animal/proc/chase_forgive()
	SET_WEAK(chase_given_up_on, null)
	chase_given_up_until = 0

/mob/living/simple_animal/proc/LoseTarget()
	if (npc_subtile_pursuit_enabled)
		npc_subtile_stop_pursuit()
	SET_WEAK(provoked_by, null)
	SET_WEAK(chase_target, null)
	predator_stalk_until = 0
	predator_charge_until = 0
	stance = HOSTILE_STANCE_IDLE
	npc_set_combat_target(null)
	walk(src, FALSE)

/mob/living/simple_animal/proc/LostTarget()
	if (npc_subtile_pursuit_enabled)
		npc_subtile_stop_pursuit()
	// Hunters scan for eligible prey from idle. A stale target can suppress that scan.
	if (behaviour == "hunt")
		npc_set_combat_target(null)
	predator_stalk_until = 0
	predator_charge_until = 0
	stance = HOSTILE_STANCE_IDLE
	walk(src, FALSE)

/mob/living/simple_animal/proc/ListTargets(var/dist = 7)
	if (npc_mob_spatial_cells)
		return npc_perceive_mobs(src, dist, TRUE, TRUE)
	var/list/seen = view(dist, src)
	// Nothing is seen through a storey floor, as across z-levels (storey_blocks, loft_storeys.dm).
	if (!length(loft_pieces))
		return seen
	var/list/filtered = list()
	for (var/atom/A in seen)
		if (!ismovable(A) || !storey_blocks(src, A))
			filtered += A
	return filtered

/mob/living/simple_animal/proc/SA_attackable(target_mob)
	if (isliving(target_mob))
		var/mob/living/L = target_mob
		if (L.stat != DEAD)
			return TRUE
	return FALSE

/// Applies health-based melee damage from an NPC to a damageable field barricade.
/proc/npc_damage_barricade(mob/living/attacker, obj/structure/barricade/B, dmg)
	if (!istype(B) || QDELETED(B) || !B.can_damage || dmg <= 0)
		return FALSE
	if (istype(B, /obj/structure/barricade/ship) || istype(B, /obj/structure/barricade/velvet_rope) || istype(B, /obj/structure/barricade/magic))
		return FALSE
	B.health -= dmg
	var/turf/T = get_turf(B)
	if (T)
		playsound(T, 'sound/weapons/smash.ogg', 100)
	if (istype(attacker))
		attacker.do_attack_animation(B)
	B.try_destroy()
	return TRUE

/mob/living/simple_animal/proc/DestroySurroundings()
	if (prob(break_stuff_probability))
		for (var/dir in cardinal)
			for (var/obj/structure/window/obstacle in storey_contents(get_step(src, dir), src))
				if (obstacle.dir == reverse_dir[dir])
					obstacle.attack_generic(src, rand(melee_damage_lower, melee_damage_upper), attacktext)
					return
			var/obj/structure/obstacle = storey_locate(/obj/structure, get_step(src, dir), src)
			if (istype(obstacle, /obj/structure/boards))
				var/obj/structure/boards/B = obstacle
				B.batter(rand(melee_damage_lower, melee_damage_upper))
			else if (istype(obstacle, /obj/structure/barricade))
				npc_damage_barricade(src, obstacle, max(6, rand(melee_damage_lower, melee_damage_upper)))
			else if (istype(obstacle, /obj/structure/window) || istype(obstacle, /obj/structure/closet) || istype(obstacle, /obj/structure/table) || istype(obstacle, /obj/structure/grille))
				obstacle.attack_generic(src, rand(melee_damage_lower, melee_damage_upper), attacktext)
			else if (istype(obstacle, /obj/structure/simple_door))
				var/obj/structure/simple_door/SD = obstacle
				if (istype(src, /mob/living/simple_animal/hostile/human))
					var/mob/living/simple_animal/hostile/human/HH = src
					if (HH.npc_try_open_door(SD))
						return
				SD.Bumped(src)
