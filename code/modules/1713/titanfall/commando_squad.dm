// Republic Commando 4-Pilot Fireteam, Allied AI Commandos, Tactical Orders,
// Contextual Maneuver Spots, and XCOM Rank/XP Persistence.

// Lazy global list of active AI commandos by leader key.
var/global/list/frontier_squads

/proc/frontier_rank_for_xp(xp)
	if (xp >= 400) return "Captain"
	if (xp >= 250) return "Sergeant"
	if (xp >= 120) return "Corporal"
	if (xp >= 50) return "Squaddie"
	return "Rookie"

/proc/frontier_default_roster()
	return list(
		list("callsign" = "Anvil", "role" = "breacher", "xp" = 0, "rank" = "Rookie"),
		list("callsign" = "Needle", "role" = "sniper", "xp" = 0, "rank" = "Rookie"),
		list("callsign" = "Wrench", "role" = "slicer", "xp" = 0, "rank" = "Rookie"))

/mob/living/human
	var/tmp/frontier_squad_order = "form_up"
	var/tmp/list/frontier_commando_roster

/// Returns the player's persisted/in-memory Commando roster (initializing defaults lazily).
/proc/frontier_get_commando_roster(mob/living/human/H)
	if (!istype(H))
		return frontier_default_roster()
	if (!islist(H.frontier_commando_roster) || !H.frontier_commando_roster.len)
		H.frontier_commando_roster = frontier_default_roster()
	return H.frontier_commando_roster

/// Awards XP to all surviving squad members and recalculates XCOM ranks.
/proc/frontier_award_squad_xp(mob/living/human/leader, amount, reason = "mission")
	if (!istype(leader) || !isnum(amount) || amount <= 0)
		return list()
	var/list/roster = frontier_get_commando_roster(leader)
	var/list/promotions = list()
	for (var/list/entry in roster)
		var/old_rank = entry["rank"] || frontier_rank_for_xp(entry["xp"] || 0)
		var/new_xp = (entry["xp"] || 0) + amount
		var/new_rank = frontier_rank_for_xp(new_xp)
		entry["xp"] = new_xp
		entry["rank"] = new_rank
		if (new_rank != old_rank)
			promotions += "[entry["callsign"]] promoted to [new_rank]"
	var/list/squad = frontier_get_leader_squad(leader)
	for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
		if (C.stat != DEAD)
			C.commando_xp += amount
			C.commando_rank = frontier_rank_for_xp(C.commando_xp)
			C.maxHealth = 120 + round(C.commando_xp / 10)
			C.health = min(C.maxHealth, C.health + 15)
	if (promotions.len && leader.client)
		to_chat(leader, SPAN_NOTICE("Squad promotions ([reason]): [jointext(promotions, ", ")]"))
	return promotions

/// Returns the list of live AI Commandos belonging to leader.
/proc/frontier_get_leader_squad(mob/living/human/leader)
	if (!istype(leader) || !frontier_squads)
		return list()
	var/key = leader.ckey ? leader.ckey : "\ref[leader]"
	var/list/raw = frontier_squads[key]
	if (!islist(raw))
		return list()
	var/list/clean = list()
	for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in raw)
		if (!QDELETED(C))
			clean += C
	frontier_squads[key] = clean
	return clean

// ---------------------------------------------------------------------------
// Allied AI Commando Unit
// ---------------------------------------------------------------------------

/mob/living/simple_animal/hostile/human/frontier/commando
	name = "Vanguard Commando"
	desc = "Allied Republic Commando-style tactical AI squadmate."
	behaviour = "friendly"
	health = 130
	maxHealth = 130
	titan_meter_reward = 0
	var/callsign = "Anvil"
	var/commando_role = "breacher" // "breacher", "sniper", "slicer", "heavy"
	var/commando_xp = 0
	var/commando_rank = "Rookie"
	var/leader_key = ""
	var/tmp/mob/living/human/leader_mob
	var/current_order = "form_up" // "form_up", "search_destroy", "hold_overwatch", "revive", "maneuver"
	var/tmp/atom/order_target
	var/tmp/next_ai_tick = 0
	var/tmp/next_shot_time = 0

/mob/living/simple_animal/hostile/human/frontier/commando/Destroy()
	frontier_clear_overwatch(src)
	if (frontier_squads && length(leader_key) && islist(frontier_squads[leader_key]))
		frontier_squads[leader_key] -= src
	return ..()

/mob/living/simple_animal/hostile/human/frontier/commando/proc/step_toward_tactical(atom/dest)
	if (!dest || QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		return FALSE
	var/turf/next_t = get_step_towards(src, dest)
	if (!next_t || next_t.density)
		return FALSE
	var/d = get_dir(src, next_t)
	if (!d)
		return FALSE
	return step(src, d)

/mob/living/simple_animal/hostile/human/frontier/commando/proc/find_nearest_hostile(sight_range = 10)
	var/mob/living/best = null
	var/best_dist = 999
	for (var/mob/living/M in view(sight_range, src))
		if (!frontier_units_hostile(src, M))
			continue
		var/d = get_dist(src, M)
		if (d < best_dist)
			best_dist = d
			best = M
	return best

/mob/living/simple_animal/hostile/human/frontier/commando/proc/fire_at_hostile(mob/living/target)
	if (!istype(target) || target.stat == DEAD || world.time < next_shot_time)
		return FALSE
	if (!ai_check_los(src, target))
		return FALSE
	next_shot_time = world.time + 15
	dir = get_dir(src, target)
	var/base_dmg = commando_role == "sniper" ? 30 : (commando_role == "heavy" ? 24 : 20)
	if (frontier_is_suppressed(src))
		base_dmg = round(base_dmg * 0.65)
	var/dmg = frontier_tactical_damage(target, src, base_dmg)
	visible_message(SPAN_WARNING("[callsign] fires a tactical burst at [target]!"))
	shot_drawn(target)
	target.adjustBruteLoss(dmg)
	target.updatehealth()
	if (commando_role == "heavy")
		frontier_apply_suppression(target, 35)
	return TRUE

/mob/living/simple_animal/hostile/human/frontier/commando/proc/run_commando_tick()
	if (QDELETED(src) || stat != CONSCIOUS || frontier_downed || inside)
		frontier_stop_movement()
		return
	if (world.time < next_ai_tick)
		return
	next_ai_tick = world.time + 10

	// Priority 1: revive order or critically downed leader.
	if (current_order == "revive" && istype(order_target, /mob/living))
		var/mob/living/downed = order_target
		if (!downed.frontier_downed || downed.stat == DEAD)
			SET_WEAK(order_target, null)
			frontier_stop_movement()
			current_order = "form_up"
		else if (get_dist(src, downed) <= 1)
			frontier_stop_movement()
			frontier_revive_unit(downed, src, TRUE)
			SET_WEAK(order_target, null)
			current_order = "form_up"
			return
		else
			frontier_walk_to(downed)
			return

	// Priority 2: contextual maneuver spot execution.
	if (current_order == "maneuver" && istype(order_target, /obj/effect/frontier_maneuver_spot))
		var/obj/effect/frontier_maneuver_spot/spot = order_target
		if (spot.completed)
			SET_WEAK(order_target, null)
			frontier_stop_movement()
			current_order = "form_up"
		else if (get_dist(src, spot) <= 1)
			frontier_stop_movement()
			spot.execute_maneuver(src)
			SET_WEAK(order_target, null)
			current_order = "form_up"
			return
		else
			frontier_walk_to(spot)
			return

	var/mob/living/hostile = find_nearest_hostile(10)
	if (current_order == "hold_overwatch")
		if (hostile)
			var/turf/cov = find_best_cover(hostile)
			if (cov && cov != loc)
				if (!moving || !frontier_exact_goal || !isturf(target_obj) || !is_good_cover(target_obj, hostile, src))
					frontier_walk_to(cov, exact = TRUE)
		if (!overwatch_active)
			frontier_set_overwatch(src, 10)
		return

	if (current_order == "search_destroy")
		if (hostile)
			if (get_dist(src, hostile) <= 8 && ai_check_los(src, hostile))
				fire_at_hostile(hostile)
				var/turf/cov = find_best_cover(hostile)
				if (cov && cov != loc)
					if (!moving || !frontier_exact_goal || !isturf(target_obj) || !is_good_cover(target_obj, hostile, src))
						frontier_walk_to(cov, exact = TRUE)
			else
				frontier_walk_to(hostile)
			return
		if (leader_mob && !QDELETED(leader_mob) && leader_mob.z == z)
			if (get_dist(src, leader_mob) > 3)
				frontier_walk_to(leader_mob)
			else if (moving && target_obj == leader_mob)
				frontier_stop_movement()
		return

	// Default: form_up around leader while returning fire on threats.
	if (leader_mob && !QDELETED(leader_mob) && leader_mob.z == z && get_dist(src, leader_mob) > 2)
		frontier_walk_to(leader_mob)
	else if (moving && target_obj == leader_mob)
		frontier_stop_movement()
	if (hostile && get_dist(src, hostile) <= 8)
		fire_at_hostile(hostile)

/mob/living/simple_animal/hostile/human/frontier/commando/Life()
	. = ..()
	run_commando_tick()
	return .

/// Ensures leader has a full 4-Pilot fireteam (leader + up to 3 AI Commandos).
/proc/frontier_ensure_squad_fill(mob/living/human/leader)
	if (!istype(leader))
		return list()
	var/turf/T = get_turf(leader)
	if (!T)
		return list()
	LAZYINITLIST(frontier_squads)
	var/key = leader.ckey ? leader.ckey : "\ref[leader]"
	var/list/squad = frontier_get_leader_squad(leader)
	var/list/roster = frontier_get_commando_roster(leader)
	var/needed = 3 - squad.len
	if (needed <= 0)
		return squad
	var/idx = squad.len + 1
	for (var/i in 1 to needed)
		var/list/entry = idx <= roster.len ? roster[idx] : list("callsign" = "Delta-[idx]", "role" = "heavy", "xp" = 0, "rank" = "Rookie")
		idx++
		var/turf/spot = T
		for (var/turf/cand in range(1, T))
			if (!cand.density && cand != T)
				spot = cand
				break
		var/mob/living/simple_animal/hostile/human/frontier/commando/C = new(spot)
		C.callsign = entry["callsign"]
		C.commando_role = entry["role"]
		C.dress_for_role()
		C.commando_xp = entry["xp"] || 0
		C.commando_rank = entry["rank"] || frontier_rank_for_xp(C.commando_xp)
		C.name = "[C.callsign] ([capitalize(C.commando_role)])"
		C.leader_key = key
		SET_WEAK_ON(C, leader_mob, leader)
		C.faction = leader.faction
		squad += C
	frontier_squads[key] = squad
	if (leader.client)
		to_chat(leader, SPAN_NOTICE("Fireteam assembled: [squad.len] Commando\s ready for orders."))
	return squad

/// Issues a Republic Commando tactical order to leader's AI fireteam.
/// Orders: "form_up", "search_destroy", "hold_overwatch", "revive", "maneuver".
/proc/frontier_issue_squad_order(mob/living/human/leader, order, atom/target = null)
	if (!istype(leader))
		return FALSE
	var/list/squad = frontier_get_leader_squad(leader)
	if (!squad.len)
		return FALSE
	leader.frontier_squad_order = order
	switch (order)
		if ("form_up")
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C.stat == DEAD) continue
				frontier_clear_overwatch(C)
				C.frontier_stop_movement()
				C.current_order = "form_up"
				SET_WEAK_ON(C, order_target, leader)
			if (leader.client)
				to_chat(leader, SPAN_NOTICE("Squad: \"Forming up on your six, boss!\""))
			return TRUE
		if ("search_destroy")
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C.stat == DEAD) continue
				frontier_clear_overwatch(C)
				C.frontier_stop_movement()
				C.current_order = "search_destroy"
				SET_WEAK_ON(C, order_target, target)
			if (leader.client)
				to_chat(leader, SPAN_NOTICE("Squad: \"Weapons free, moving to flank!\""))
			return TRUE
		if ("hold_overwatch")
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C.stat == DEAD) continue
				C.frontier_stop_movement()
				C.current_order = "hold_overwatch"
				SET_WEAK_ON(C, order_target, target)
				frontier_set_overwatch(C, 10)
			if (leader.client)
				to_chat(leader, SPAN_NOTICE("Squad: \"Locking down sectors on Overwatch.\""))
			return TRUE
		if ("revive")
			var/mob/living/downed = istype(target, /mob/living) && target:frontier_downed ? target : null
			if (!downed && leader.frontier_downed)
				downed = leader
			if (!downed)
				for (var/mob/living/simple_animal/hostile/human/frontier/commando/M in squad)
					if (M.frontier_downed && M.stat != DEAD)
						downed = M
						break
			if (!downed)
				if (leader.client)
					to_chat(leader, "No downed squadmate needs revival.")
				return FALSE
			var/mob/living/simple_animal/hostile/human/frontier/commando/rescuer = null
			var/best_dist = 999
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C == downed || C.stat != CONSCIOUS || C.frontier_downed) continue
				var/d = get_dist(C, downed)
				if (d < best_dist)
					best_dist = d
					rescuer = C
			if (!rescuer)
				return FALSE
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C == rescuer)
					frontier_clear_overwatch(C)
					C.frontier_stop_movement()
					C.current_order = "revive"
					SET_WEAK_ON(C, order_target, downed)
				else if (C.stat == CONSCIOUS && !C.frontier_downed)
					C.frontier_stop_movement()
					C.current_order = "hold_overwatch"
					frontier_set_overwatch(C, 10)
			if (leader.client)
				to_chat(leader, SPAN_NOTICE("[rescuer.callsign]: \"Moving to revive [downed]! Squad, cover me!\""))
			return TRUE
		if ("maneuver")
			var/obj/effect/frontier_maneuver_spot/spot = target
			if (!istype(spot) || spot.completed)
				return FALSE
			var/mob/living/simple_animal/hostile/human/frontier/commando/best = null
			for (var/mob/living/simple_animal/hostile/human/frontier/commando/C in squad)
				if (C.stat != CONSCIOUS || C.frontier_downed) continue
				if (C.commando_role == spot.required_role)
					best = C
					break
				if (!best)
					best = C
			if (!best)
				return FALSE
			frontier_clear_overwatch(best)
			best.frontier_stop_movement()
			best.current_order = "maneuver"
			SET_WEAK_ON(best, order_target, spot)
			if (leader.client)
				to_chat(leader, SPAN_NOTICE("[best.callsign]: \"Copy that, moving to [spot.name]!\""))
			return TRUE
	return FALSE

// ---------------------------------------------------------------------------
// Contextual Republic Commando Maneuver Spots
// ---------------------------------------------------------------------------

/obj/effect/frontier_maneuver_spot
	name = "tactical maneuver spot"
	desc = "Contextual squad position. Click to dispatch the best-suited Commando."
	icon = 'icons/effects/frontier_marks.dmi'
	icon_state = "breach"
	layer = TURF_LAYER + 0.45
	anchored = TRUE
	var/required_role = "breacher" // "breacher", "sniper", "slicer", "heavy"
	var/completed = FALSE
	var/completed_text = "Maneuver complete."

/obj/effect/frontier_maneuver_spot/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS)
		return
	if (completed)
		to_chat(H, "[src] has already been completed.")
		return
	if (!frontier_issue_squad_order(H, "maneuver", src))
		to_chat(H, "No squadmates available. Performing maneuver yourself.")
		execute_maneuver(H)

/obj/effect/frontier_maneuver_spot/proc/execute_maneuver(mob/living/actor)
	if (completed)
		return FALSE
	completed = TRUE
	icon_state = "done"
	var/turf/T = get_turf(src)
	if (istype(actor, /mob/living/simple_animal/hostile/human/frontier/commando))
		var/mob/living/simple_animal/hostile/human/frontier/commando/C = actor
		visible_message(SPAN_NOTICE("[C.callsign]: \"[completed_text]\""))
		if (C.leader_mob)
			pilot_charge_titan_meter(C.leader_mob, 10, "[name]")
			frontier_award_squad_xp(C.leader_mob, 20, name)
	else if (istype(actor, /mob/living/human))
		visible_message(SPAN_NOTICE("[actor] completes [name]."))
		pilot_charge_titan_meter(actor, 10, "[name]")
	// Clear adjacent destructible cover on breach/demo spots.
	if ((required_role == "breacher" || required_role == "heavy") && T)
		for (var/obj/structure/frontier_barricade/B in range(1, T))
			B.take_cover_damage(300)
	return TRUE

/obj/effect/frontier_maneuver_spot/breach
	name = "breach charge spot"
	desc = "Place a breach charge to blow open adjacent cover or doors."
	required_role = "breacher"
	completed_text = "Charge detonated! Breach clear!"

/obj/effect/frontier_maneuver_spot/sniper
	name = "sniper perch"
	desc = "High-angle overwatch perch giving clear firing lines across the sector."
	icon_state = "perch"
	required_role = "sniper"
	completed_text = "On the perch. Going on Overwatch."

/obj/effect/frontier_maneuver_spot/sniper/execute_maneuver(mob/living/actor)
	. = ..()
	if (. && istype(actor))
		frontier_set_overwatch(actor, 14)

/obj/effect/frontier_maneuver_spot/slice
	name = "slicer terminal spot"
	desc = "Hack security systems and disable enemy reinforcements."
	icon_state = "slice"
	required_role = "slicer"
	completed_text = "Firewall bypassed! Security grid offline!"

/obj/effect/frontier_maneuver_spot/demo
	name = "demolition charge spot"
	desc = "Plant heavy demolition charges against armored targets."
	icon_state = "blast"
	required_role = "heavy"
	completed_text = "Demolition charge away! Target neutralized!"
