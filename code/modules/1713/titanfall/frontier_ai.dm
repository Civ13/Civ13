// Frontier AI Units: Enemy Pods (XCOM activation + scamper to cover), Drop-Pod Squad Spawners,
// Grunts, Officers (reinforcement caller), Spectres (+ Data Knife hacking), Stalkers, Reapers,
// Boss Auto-Titans, and VIP rescue targets.

// Lazy global counter for pod IDs.
var/global/frontier_next_pod_id = 1

/datum/frontier_enemy_pod
	var/pod_id = 0
	var/pod_kind = "grunt"
	var/warzone_faction = "imc"
	var/activated = FALSE
	var/alert_state = "patrol" // "patrol", "combat", "cleared"
	var/salvage_dropped = FALSE
	var/tmp/turf/patrol_origin
	var/tmp/turf/last_death_turf
	var/tmp/list/members

/datum/frontier_enemy_pod/New(turf/origin = null, kind = "grunt", faction_id = "imc")
	..()
	pod_id = frontier_next_pod_id++
	patrol_origin = origin
	pod_kind = kind
	warzone_faction = (faction_id in warzone_factions()) ? faction_id : "imc"
	LAZYINITLIST(members)

/// Returns TRUE when every member in this pod is dead or deleted.
/datum/frontier_enemy_pod/proc/is_cleared()
	if (!islist(members) || !members.len)
		return TRUE
	for (var/mob/living/simple_animal/hostile/human/frontier/M in members)
		if (!QDELETED(M) && M.stat != DEAD && !length(M.hacked_owner_ckey))
			return FALSE
	alert_state = "cleared"
	return TRUE

/// Activates the enemy pod (XCOM reveal): all members scamper to cover and engage.
/datum/frontier_enemy_pod/proc/activate_pod(mob/living/trigger)
	if (activated || !islist(members))
		return FALSE
	activated = TRUE
	alert_state = "combat"
	for (var/mob/living/simple_animal/hostile/human/frontier/M in members)
		if (QDELETED(M) || M.stat == DEAD)
			continue
		M.pod_alerted = TRUE
		if (trigger)
			var/turf/cov = M.find_best_cover(trigger)
			if (cov && !cov.density)
				M.frontier_walk_to(cov, exact = TRUE)
			M.visible_message(SPAN_DANGER("[M] spots [trigger] and scrambles for cover!"))
	return TRUE

/mob/living/simple_animal/hostile/human/frontier
	name = "Frontier Grunt"
	desc = "Regular Frontier infantry deployed via orbital drop-pod."
	health = 90
	maxHealth = 90
	stop_automated_movement = TRUE
	wander = FALSE
	last_pathfound = -30
	var/titan_meter_reward = 5
	var/warzone_faction = "imc"
	var/hacked_owner_ckey = ""
	var/pod_alerted = FALSE
	var/tmp/datum/frontier_enemy_pod/assigned_pod
	var/tmp/next_frontier_tick = 0
	var/tmp/next_frontier_shot = 0
	var/tmp/reinforcements_called = FALSE
	var/tmp/frontier_exact_goal = FALSE
	var/tmp/frontier_exact_cooldown = FALSE

/mob/living/simple_animal/hostile/human/frontier/Destroy()
	frontier_stop_movement()
	frontier_clear_overwatch(src)
	return ..()

/mob/living/simple_animal/hostile/human/frontier/do_behaviour(t_behaviour = null)
	return behaviour

/mob/living/simple_animal/hostile/human/frontier/do_human_behaviour()
	return null

/mob/living/simple_animal/hostile/human/frontier/MoveToTarget()
	return

/mob/living/simple_animal/hostile/human/frontier/proc/frontier_stop_movement()
	frontier_exact_goal = FALSE
	moving = FALSE
	move_gen++
	target_obj = null
	found_path = list()
	walk(src, 0)

/mob/living/simple_animal/hostile/human/frontier/do_movement(atom/tgt = null)
	if (stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return FALSE
	return ..()

/mob/living/simple_animal/hostile/human/frontier/Move(atom/newloc, direct = 0, step_x = 0, step_y = 0)
	if (moving && (stat != CONSCIOUS || frontier_downed || inside))
		frontier_stop_movement()
		return FALSE
	var/atom/from = loc
	. = ..()
	if (. && !(direct & (direct - 1)) && loc != from && isturf(loc))
		frontier_check_overwatch_triggers(src)
		if (frontier_exact_goal && isturf(target_obj) && loc != target_obj && get_dist(src, target_obj) == 1)
			addtimer(CALLBACK(src, PROC_REF(frontier_exact_step), target_obj, move_gen), move_to_delay, TIMER_UNIQUE | TIMER_OVERRIDE)

/mob/living/simple_animal/hostile/human/frontier/proc/frontier_exact_cooldown_clear()
	frontier_exact_cooldown = FALSE

/mob/living/simple_animal/hostile/human/frontier/proc/step_frontier_final(turf/dest)
	if (!isturf(dest) || dest.density || QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		return FALSE
	if (loc == dest)
		return TRUE
	if (get_dist(src, dest) != 1 || frontier_exact_cooldown)
		return FALSE
	var/d = get_dir(src, dest)
	if (!d)
		return FALSE
	frontier_exact_cooldown = TRUE
	addtimer(CALLBACK(src, PROC_REF(frontier_exact_cooldown_clear)), move_to_delay, TIMER_UNIQUE | TIMER_OVERRIDE)
	return step(src, d)

/mob/living/simple_animal/hostile/human/frontier/proc/frontier_exact_step(turf/dest, expected_gen)
	if (QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return FALSE
	if (!frontier_exact_goal || move_gen != expected_gen || !isturf(dest))
		return FALSE
	frontier_exact_goal = FALSE
	if (loc == dest)
		return TRUE
	return step_frontier_final(dest)

/mob/living/simple_animal/hostile/human/frontier/proc/frontier_walk_to(atom/dest, exact = FALSE)
	if (!dest || QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return FALSE
	if (loc == dest)
		frontier_stop_movement()
		return TRUE
	var/dist = get_dist(src, dest)
	if (dist <= 1)
		frontier_stop_movement()
		if (exact && isturf(dest))
			return step_frontier_final(dest)
		return TRUE
	if (moving && target_obj == dest && frontier_exact_goal == exact)
		return TRUE
	frontier_exact_goal = exact
	return do_movement(dest)

/mob/living/simple_animal/hostile/human/frontier/proc/step_frontier_towards(atom/dest)
	if (!dest || QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		return FALSE
	var/turf/next_t = get_step_towards(src, dest)
	if (!next_t || next_t.density)
		return FALSE
	var/d = get_dir(src, next_t)
	if (!d)
		return FALSE
	return step(src, d)

/mob/living/simple_animal/hostile/human/frontier/proc/run_frontier_ai_tick()
	if (QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return
	if (istype(src, /mob/living/simple_animal/hostile/human/frontier/commando))
		return
	if (istype(src, /mob/living/simple_animal/hostile/human/frontier/vip))
		return
	if (world.time < next_frontier_tick)
		return
	next_frontier_tick = world.time + 15
	// Find closest hostile target within its stealth/threat-profile detection range.
	var/mob/living/target = null
	var/best_dist = 999
	for (var/mob/living/M in view(10, src))
		if (!frontier_units_hostile(src, M))
			continue
		var/d = get_dist(src, M)
		if (d > warzone_detection_range(M))
			continue
		if (d < best_dist)
			best_dist = d
			target = M
	if (!target)
		return
	// Activate assigned XCOM enemy pod on first contact.
	if (assigned_pod && !assigned_pod.activated)
		assigned_pod.activate_pod(target)
	pod_alerted = TRUE
	// Seek tactical cover if exposed.
	if (frontier_cover_level(src, target) == FRONTIER_COVER_NONE)
		var/turf/cov = find_best_cover(target)
		if (cov && cov != loc)
			if (!moving || !frontier_exact_goal || !isturf(target_obj) || !is_good_cover(target_obj, target, src))
				frontier_walk_to(cov, exact = TRUE)
	else if (moving && frontier_exact_goal && loc == target_obj)
		frontier_stop_movement()
	// Officer reinforcement drop-pod call once per engagement.
	if (role == "officer" && !reinforcements_called && get_dist(src, target) <= 9)
		reinforcements_called = TRUE
		var/turf/drop_t = get_turf(src)
		if (drop_t)
			visible_message(SPAN_DANGER("[src] pops a red flare, calling drop-pod reinforcements!"))
			var/obj/structure/frontier_drop_pod/pod = new(drop_t)
			pod.squad_kind = "grunt"
			pod.warzone_faction = warzone_faction
			pod.deploy_squad(2)
	// Fire with cover mitigation / flanking bonus or set Overwatch.
	if (world.time >= next_frontier_shot && ai_check_los(src, target) && get_dist(src, target) <= 9)
		next_frontier_shot = world.time + 20
		dir = get_dir(src, target)
		var/base_dmg = istype(src, /mob/living/simple_animal/hostile/human/frontier/reaper) ? 24 : 14
		var/dmg = frontier_tactical_damage(target, src, base_dmg)
		visible_message(SPAN_DANGER("[src] fires at [target]!"))
		shot_drawn(target)
		if (target.frontier_downed)
			return
		target.lastattacker = src
		target.adjustBruteLoss(dmg)
		target.updatehealth()
		if (target.health <= 10 && target.stat != DEAD && (istype(target, /mob/living/human) || istype(target, /mob/living/simple_animal/hostile/human/frontier/commando)))
			frontier_down_unit(target)
		else if (prob(25))
			frontier_apply_suppression(target, 30)
	else if (!overwatch_active && prob(30))
		frontier_set_overwatch(src, 9)

/mob/living/simple_animal/hostile/human/frontier/Life()
	. = ..()
	run_frontier_ai_tick()
	return .

/mob/living/simple_animal/hostile/human/frontier/death()
	frontier_stop_movement()
	var/mob/living/human/killer = lastattacker
	var/turf/death_t = get_turf(src)
	if (istype(killer) && warzone_faction != "militia")
		pilot_charge_titan_meter(killer, titan_meter_reward, "[name] kill")
	. = ..()
	if (assigned_pod)
		if (isturf(death_t))
			assigned_pod.last_death_turf = death_t
		if (assigned_pod.is_cleared() && !assigned_pod.salvage_dropped)
			warzone_drop_pod_salvage(assigned_pod)
	warzone_director().prune_dead_pods()
	var/datum/frontier_mission/M = frontier_current_mission()
	if (M)
		M.check_pods_cleared()
	if (stat == DEAD)
		fall_drawn()

/mob/living/simple_animal/hostile/human/frontier/grunt
	name = "IMC Grunt"
	desc = "Armored Frontier rifleman operating in drop-pod fireteams."
	health = 90
	maxHealth = 90
	titan_meter_reward = 5

/mob/living/simple_animal/hostile/human/frontier/officer
	name = "IMC Field Officer"
	desc = "Squad leader who coordinates flanking and calls orbital drop-pod reinforcements."
	role = "officer"
	health = 120
	maxHealth = 120
	titan_meter_reward = 10

/mob/living/simple_animal/hostile/human/frontier/vip
	name = "Frontier Chief Engineer (VIP)"
	desc = "Allied engineer awaiting rescue. Escort them to the evacuation beacon."
	behaviour = "friendly"
	health = 100
	maxHealth = 100
	titan_meter_reward = 0
	var/rescued = FALSE
	var/tmp/mob/living/human/escort_mob

/mob/living/simple_animal/hostile/human/frontier/vip/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (!rescued)
		rescued = TRUE
		SET_WEAK(escort_mob, H)
		faction = H.faction
		to_chat(H, SPAN_NOTICE("[src]: \"Thank goodness you are here! Lead me to the evac beacon!\""))
		var/datum/frontier_mission/M = frontier_current_mission()
		if (M && M.contract_id == "vip_rescue")
			M.advance_primary(H, 1)

/mob/living/simple_animal/hostile/human/frontier/vip/Life()
	. = ..()
	if (QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return .
	if (rescued && escort_mob && !QDELETED(escort_mob) && escort_mob.z == z)
		if (get_dist(src, escort_mob) > 1)
			frontier_walk_to(escort_mob)
		else
			frontier_stop_movement()
	else
		frontier_stop_movement()
	return .

/mob/living/simple_animal/hostile/human/frontier/spectre
	name = "Spectre combat droid"
	desc = "Robotic Frontier infantry unit. Vulnerable to Data Knife hacking."
	health = 135
	maxHealth = 135
	titan_meter_reward = 8

/mob/living/simple_animal/hostile/human/frontier/spectre/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/weapon/data_knife) && istype(user, /mob/living/human) && stat != DEAD)
		var/mob/living/human/H = user
		var/h_key = H.ckey ? H.ckey : "\ref[H]"
		if (hacked_owner_ckey == h_key)
			to_chat(H, "[src] is already linked to your IFF.")
			return TRUE
		H.visible_message("<span class='notice'>[H] jams a Data Knife into [src]'s cortical port!</span>")
		if (!do_after(H, 20, src))
			return TRUE
		if (QDELETED(src) || stat == DEAD)
			return TRUE
		hacked_owner_ckey = h_key
		faction = H.faction
		name = "Hacked Spectre"
		take_look("spectre-hacked", gun_look)
		pilot_charge_titan_meter(H, 10, "Spectre hack")
		var/datum/frontier_mission/M = frontier_current_mission()
		if (M)
			M.mark_spectre_hacked(H)
			M.check_pods_cleared()
		to_chat(H, "<span class='notice'>[src] IFF overwritten! It now fights for your side.</span>")
		return TRUE
	return ..()

/mob/living/simple_animal/hostile/human/frontier/stalker
	name = "Stalker assault droid"
	desc = "Heavy robotic infantry with an unstable power pack that detonates on destruction."
	health = 190
	maxHealth = 190
	move_to_delay = 5
	titan_meter_reward = 10

/mob/living/simple_animal/hostile/human/frontier/stalker/death()
	var/turf/T = get_turf(src)
	if (T)
		visible_message("<span class='danger'>[src]'s power pack overloads and explodes!</span>")
		for (var/mob/living/M in range(1, T))
			if (M != src)
				M.adjustBurnLoss(35)
	return ..()

/mob/living/simple_animal/hostile/human/frontier/reaper
	name = "Frontier Reaper"
	desc = "Heavy jump-capable autonomous mini-Titan armed with twin plasma cannons."
	health = 380
	maxHealth = 380
	move_to_delay = 5
	titan_meter_reward = 18

/mob/living/simple_animal/hostile/human/frontier/reaper/death()
	warzone_drop_salvage_at(get_turf(src), "reaper")
	if (assigned_pod)
		assigned_pod.salvage_dropped = TRUE
	return ..()

/mob/living/simple_animal/hostile/human/frontier/boss_titan
	name = "Apex Boss Auto-Titan"
	desc = "Autonomous mercenary Titan guarding the Frontier sector."
	health = 650
	maxHealth = 650
	move_to_delay = 5
	titan_meter_reward = 35

/mob/living/simple_animal/hostile/human/frontier/boss_titan/death()
	var/mob/living/human/killer = lastattacker
	warzone_drop_salvage_at(get_turf(src), "titan")
	if (assigned_pod)
		assigned_pod.salvage_dropped = TRUE
	var/datum/frontier_mission/M = frontier_current_mission()
	if (M && M.contract_id == "titan_hunt")
		M.advance_primary(istype(killer) ? killer : null, 1)
	return ..()

// Orbital Drop-Pod Squad Spawner
/obj/structure/frontier_drop_pod
	name = "orbital drop-pod"
	desc = "Charred orbital infantry drop-pod."
	anchored = TRUE
	density = TRUE
	var/squad_kind = "grunt"
	var/warzone_faction = "imc"
	var/deployed = FALSE
	var/auto_deploy = FALSE
	var/tmp/datum/frontier_enemy_pod/spawned_pod

/obj/structure/frontier_drop_pod/New()
	..()
	fall_in()
	if (auto_deploy)
		addtimer(CALLBACK(src, PROC_REF(deploy_squad), 3), 20)

/// Spawns a Frontier AI squad beside this drop-pod inside an XCOM enemy pod datum.
/obj/structure/frontier_drop_pod/proc/deploy_squad(count = 3)
	if (deployed)
		return 0
	deployed = TRUE
	var/turf/T = get_turf(src)
	if (!T)
		return 0
	var/resolved_faction = (warzone_faction in warzone_factions()) ? warzone_faction : "imc"
	var/datum/frontier_enemy_pod/pod = new(T, squad_kind, resolved_faction)
	var/unit_path = /mob/living/simple_animal/hostile/human/frontier/grunt
	switch (squad_kind)
		if ("spectre") unit_path = /mob/living/simple_animal/hostile/human/frontier/spectre
		if ("stalker") unit_path = /mob/living/simple_animal/hostile/human/frontier/stalker
		if ("reaper") unit_path = /mob/living/simple_animal/hostile/human/frontier/reaper
		if ("officer_squad") unit_path = /mob/living/simple_animal/hostile/human/frontier/grunt
	var/spawned = 0
	for (var/i in 1 to count)
		var/turf/spot = T
		for (var/turf/cand in range(1, T))
			if (cand != T && !cand.density && !storey_locate(/mob/living, cand, src))
				spot = cand
				break
		var/spawn_type = (squad_kind == "officer_squad" && i == 1) ? /mob/living/simple_animal/hostile/human/frontier/officer : unit_path
		var/mob/living/simple_animal/hostile/human/frontier/unit = new spawn_type(spot)
		unit.warzone_faction = resolved_faction
		if (resolved_faction == "militia")
			unit.behaviour = "friendly"
			unit.name = replacetext(unit.name, "IMC ", "Militia ")
		else if (resolved_faction == "scav_raider")
			unit.name = replacetext(unit.name, "IMC ", "Raider ")
		unit.wear_side()
		unit.assigned_pod = pod
		pod.members += unit
		lets_out(unit)
		spawned++
	opened()
	spawned_pod = pod
	warzone_director().register_pod(pod)
	var/datum/frontier_mission/M = frontier_current_mission()
	if (M)
		LAZYINITLIST(M.active_pods)
		M.active_pods += pod
	visible_message("<span class='warning'>[src] blows its hatches, deploying [spawned] [warzone_faction_label(resolved_faction)] unit\s!</span>")
	return spawned
