// Tactical cover, unlocked door handling, barricade breaching and unreachable
// target blacklisting for hostile human NPCs (tactical_ai.dm, human.dm).

#define NPC_BREACH_COOLDOWN (15)
#define NPC_PURSUIT_STALL_LIMIT 10
#define NPC_UNREACHABLE_COOLDOWN (30 SECONDS)
#define NPC_CALLOUT_COOLDOWN (12 SECONDS)

/mob/proc/npc_opens_doors()
	return FALSE

/mob/living/simple_animal/hostile/human
	var/tmp/list/unreachable_targets = null
	var/tmp/pursuit_target_ref = ""
	var/tmp/pursuit_last_dist = 0
	var/tmp/pursuit_last_x = 0
	var/tmp/pursuit_last_y = 0
	var/tmp/pursuit_stalled_ticks = 0
	var/tmp/next_breach_at = 0
	var/tmp/next_tactical_callout_at = 0

/mob/living/simple_animal/hostile/human/npc_opens_doors()
	return stat == CONSCIOUS && !client && !istype(src, /mob/living/simple_animal/hostile/human/zombie)

/mob/living/simple_animal/hostile/human/LoseTarget()
	pursuit_target_ref = ""
	pursuit_stalled_ticks = 0
	pursuit_last_x = 0
	pursuit_last_y = 0
	..()

/// TRUE when this NPC is mid-reload on a sidearm or ranged weapon.
/mob/living/simple_animal/hostile/human/proc/npc_is_reloading()
	if (istype(src, /mob/living/simple_animal/hostile/human/nomad_raider))
		var/mob/living/simple_animal/hostile/human/nomad_raider/NR = src
		if (NR.reload_at > world.time)
			return TRUE
	if (istype(gun, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/PG = gun
		if (PG.getAmmo() <= 0)
			return TRUE
	return FALSE

/// TRUE when this NPC is an actively assaulting nomad raider.
/mob/living/simple_animal/hostile/human/proc/npc_raider_assaulting()
	if (!istype(src, /mob/living/simple_animal/hostile/human/nomad_raider))
		return FALSE
	var/mob/living/simple_animal/hostile/human/nomad_raider/NR = src
	return NR.party && NR.party.hostile && NR.party.state == "assault"

/// Side-effect-free door passability check for cover evaluation (never drains arcane ward charges).
/mob/living/simple_animal/hostile/human/proc/npc_door_passable_readonly(obj/structure/simple_door/D)
	if (!istype(D))
		return FALSE
	if (D.state)
		return TRUE
	if (!npc_opens_doors() || D.isSwitchingStates || D.locked || D.door_lock?.blocks())
		return FALSE
	if (boards_over(get_turf(D), storey_of(D)) || D.door_barred() || D.door_braced_against(src))
		return FALSE
	if (D.arcane_ward_charges >= 1 && islist(D.arcane_ward_owners) && arcane_wardable(D))
		return FALSE
	if (D.brig_held || D.req_access || D.escape_dock || D.airlock_id)
		return FALSE
	return D.door_route_passable(src)

/// TRUE when T on this NPC's storey can actually be stood on in combat.
/mob/living/simple_animal/hostile/human/proc/npc_tile_walkable(turf/T)
	if (!T || T.density || istype(T, /turf/floor/broken_floor) || istype(T, /turf/floor/beach/water/deep))
		return FALSE
	for (var/obj/O in storey_contents(T, src))
		if (!O.density)
			continue
		if (istype(O, /obj/structure/window/barrier))
			continue
		if (istype(O, /obj/structure/simple_door))
			if (!npc_door_passable_readonly(O))
				return FALSE
			continue
		if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (!C.passable)
				return FALSE
			continue
		return FALSE
	return TRUE

/// Returns 0 for exposed open ground, 1 for low firing cover, or 2 for solid directional cover against enemy.
/mob/living/simple_animal/hostile/human/proc/npc_directional_cover_kind(turf/T, atom/enemy)
	if (!T || !enemy)
		return 0
	var/dir_to_enemy = get_dir(T, enemy)
	if (istype(T, /turf/floor/trench))
		return 1
	for (var/obj/structure/window/barrier/B in storey_contents(T, src))
		if (B.dir & dir_to_enemy)
			return 1
	if (!dir_to_enemy)
		return 0
	var/turf/front = get_step(T, dir_to_enemy)
	if (!front)
		return 0
	if (front.density || front.opacity)
		return 2
	var/low_cover = FALSE
	for (var/obj/O in storey_contents(front, src))
		if (istype(O, /obj/structure/window/barrier))
			var/obj/structure/window/barrier/WB = O
			if (WB.dir & get_dir(front, T))
				low_cover = TRUE
			continue
		if (istype(O, /obj/covers))
			var/obj/covers/C = O
			if (C.density && C.opacity)
				return 2
			if (C.density || !C.passable)
				low_cover = TRUE
			continue
		if (istype(O, /obj/structure/barricade) || istype(O, /obj/structure/wild/tree))
			low_cover = TRUE
			continue
		if (O.density && O.opacity)
			return 2
		if (O.density)
			low_cover = TRUE
	return low_cover ? 1 : 0

/// Walkable, directional cover selector: wounded or reloading fighters break LOS; healthy gunners favor firing cover.
/mob/living/simple_animal/hostile/human/proc/find_tactical_cover(atom/enemy)
	if (!enemy)
		return null
	var/turf/best_turf = null
	var/best_score = -9999
	var/current_dir = get_dir(src, enemy)
	var/want_hide = (health < maxHealth * 0.6) || npc_is_reloading()
	for (var/turf/T in range(3, src))
		if (!npc_tile_walkable(T))
			continue
		var/cover_kind = is_good_cover(T, enemy, src) ? 2 : 0
		var/extra_kind = npc_directional_cover_kind(T, enemy)
		if (extra_kind > cover_kind)
			cover_kind = extra_kind
		if (extra_kind == 1 && cover_kind == 2 && ai_check_los(T, enemy))
			cover_kind = 1
		var/score = -(get_dist(src, T) * 10)
		if (cover_kind > 0)
			score += 100
			if (get_dir(T, enemy) != current_dir)
				score += 40
			var/has_los = ai_check_los(T, enemy)
			if (want_hide)
				score += has_los ? -35 : 70
			else if (ranged)
				score += has_los ? (cover_kind == 1 ? 45 : 20) : 15
			else
				score += has_los ? -20 : 50
			for (var/mob/living/simple_animal/hostile/human/H in range(1, T))
				if (H != src && H.faction == faction)
					score -= 60
			if (role != "officer")
				for (var/mob/living/simple_animal/hostile/human/H in range(5, T))
					if (H.role == "officer" && H.faction == faction)
						score += 20
						break
		if (score > best_score)
			best_score = score
			best_turf = T
	return best_turf

/// Opens an unlocked, unbarred, unboarded simple_door for a conscious human NPC.
/mob/living/simple_animal/hostile/human/proc/npc_try_open_door(obj/structure/simple_door/D)
	if (!istype(D) || !npc_opens_doors())
		return FALSE
	if (D.state || D.isSwitchingStates || D.locked || D.door_lock?.blocks())
		return FALSE
	if (boards_over(get_turf(D), storey_of(D)) || D.door_barred() || D.arcane_ward_refuses(src))
		return FALSE
	if (!D.door_route_passable(src) || !D.canOpen(src))
		return FALSE
	if (last_bumped > world.time)
		last_bumped = 0
	if (last_bumped && world.time - last_bumped <= 60)
		return FALSE
	last_bumped = world.time
	D.Open()
	return TRUE

/// Batters wooden boards or field barricades blocking an active assault path.
/mob/living/simple_animal/hostile/human/proc/npc_try_breach_barricade(atom/A)
	if (!A || stat != CONSCIOUS || client || world.time < next_breach_at)
		return FALSE
	var/in_assault = (stance == HOSTILE_STANCE_ATTACK && target_mob) || npc_raider_assaulting()
	if (!in_assault || stuck_ticks < 2)
		return FALSE
	var/dmg = max(6, rand(melee_damage_lower, melee_damage_upper))
	if (istype(A, /obj/structure/boards))
		var/obj/structure/boards/B = A
		next_breach_at = world.time + NPC_BREACH_COOLDOWN
		do_attack_animation(B)
		B.batter(dmg)
		return TRUE
	if (istype(A, /obj/structure/barricade) && !istype(A, /obj/structure/barricade/ship) && !istype(A, /obj/structure/barricade/velvet_rope) && !istype(A, /obj/structure/barricade/magic))
		var/obj/structure/barricade/BR = A
		if (!npc_damage_barricade(src, BR, dmg))
			return FALSE
		next_breach_at = world.time + NPC_BREACH_COOLDOWN
		return TRUE
	return FALSE

/mob/living/simple_animal/hostile/human/Bump(atom/A)
	..()
	if (QDELETED(src) || QDELETED(A) || stat != CONSCIOUS || client)
		return
	if (istype(A, /obj/structure/simple_door))
		if (npc_try_open_door(A))
			return
		var/obj/structure/boards/B = storey_locate(/obj/structure/boards, get_turf(A), src)
		if (B)
			npc_try_breach_barricade(B)
		return
	npc_try_breach_barricade(A)

/// TRUE while A is temporarily blacklisted as unreachable and out of attack range/LOS.
/mob/living/simple_animal/hostile/human/proc/npc_target_unreachable(atom/A)
	if (!A || !islist(unreachable_targets))
		return FALSE
	var/key = "\ref[A]"
	var/until = unreachable_targets[key]
	if (!until)
		return FALSE
	if (world.time >= until)
		unreachable_targets -= key
		return FALSE
	if (within_reach(src, A) || (ranged && get_dist(src, A) <= 12 && ai_check_los(src, A) && !storey_blocks(src, A)))
		unreachable_targets -= key
		return FALSE
	return TRUE

/// Tracks stalled pursuit against an unreachable target and drops it after NPC_PURSUIT_STALL_LIMIT ticks.
/mob/living/simple_animal/hostile/human/proc/note_pursuit_progress(atom/explicit_target = null)
	var/atom/tracked = explicit_target || target_mob
	if (!tracked)
		pursuit_target_ref = ""
		pursuit_stalled_ticks = 0
		pursuit_last_x = 0
		pursuit_last_y = 0
		return FALSE
	var/ref = "\ref[tracked]"
	var/dist = get_dist(src, tracked)
	var/turf/here = get_turf(src)
	var/here_x = here ? here.x : 0
	var/here_y = here ? here.y : 0
	var/can_engage = within_reach(src, tracked) || (ranged && dist <= 12 && (tracked in view(14, src)) && !los_terrain_ray_blocked(src, tracked) && !storey_blocks(src, tracked))
	if (ref != pursuit_target_ref || can_engage)
		pursuit_target_ref = ref
		pursuit_last_dist = dist
		pursuit_last_x = here_x
		pursuit_last_y = here_y
		pursuit_stalled_ticks = 0
		return FALSE
	if (dist < pursuit_last_dist)
		pursuit_last_dist = dist
		pursuit_last_x = here_x
		pursuit_last_y = here_y
		pursuit_stalled_ticks = 0
		return FALSE
	if (here_x != pursuit_last_x || here_y != pursuit_last_y)
		pursuit_last_x = here_x
		pursuit_last_y = here_y
	pursuit_stalled_ticks++
	if (pursuit_stalled_ticks < NPC_PURSUIT_STALL_LIMIT)
		return FALSE
	if (!unreachable_targets)
		unreachable_targets = list()
	unreachable_targets[ref] = world.time + NPC_UNREACHABLE_COOLDOWN
	pursuit_target_ref = ""
	pursuit_stalled_ticks = 0
	if (target_mob == tracked)
		LoseTarget()
	walk(src, 0)
	target_obj = null
	found_path = list()
	moving = FALSE
	pathfind_target = null
	if (!explicit_target)
		var/atom/alt = FindTarget()
		if (alt)
			npc_set_combat_target(alt)
			stance = HOSTILE_STANCE_ATTACK
	return TRUE

/// Rate-limited combat callouts for officers directing focus fire or gunners reloading.
/mob/living/simple_animal/hostile/human/proc/npc_tactical_callout(kind)
	if (stat != CONSCIOUS || world.time < next_tactical_callout_at)
		return
	if (kind == "reload" && !isemptylist(messages["reloading"]))
		next_tactical_callout_at = world.time + NPC_CALLOUT_COOLDOWN
		say(pick(messages["reloading"]), language)
	else if (kind == "focus" && role == "officer" && target_mob)
		next_tactical_callout_at = world.time + NPC_CALLOUT_COOLDOWN
		visible_message("<span class='warning'>\The [src] calls out, \"Focus on [target_mob]!\"</span>")
		for (var/mob/living/simple_animal/hostile/human/ally in range(7, src))
			if (ally != src && ally.stat == CONSCIOUS && ally.faction == faction && !ally.target_mob)
				ally.npc_set_combat_target(target_mob)
				ally.stance = HOSTILE_STANCE_ATTACK

#undef NPC_BREACH_COOLDOWN
#undef NPC_PURSUIT_STALL_LIMIT
#undef NPC_UNREACHABLE_COOLDOWN
#undef NPC_CALLOUT_COOLDOWN
