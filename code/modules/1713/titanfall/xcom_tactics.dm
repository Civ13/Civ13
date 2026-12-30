// XCOM-inspired tactical layer for Titanfall Frontier:
// Cover evaluation (reusing tactical_ai.dm), flanking bonus, Overwatch reaction fire,
// suppression, destructible cover barricades, Downed/Bleedout + Revive, and wall med stations.

// Lazy global registry of units actively holding Overwatch (avoids scanning world on steps).
var/global/list/frontier_overwatch_units

/mob/living
	var/tmp/overwatch_active = FALSE
	var/tmp/overwatch_range = 10
	var/tmp/suppressed_until = 0
	var/tmp/frontier_downed = FALSE
	var/tmp/bleedout_until = 0

/// Returns TRUE when unit M is currently suppressed.
/proc/frontier_is_suppressed(mob/living/M)
	return istype(M) && world.time < M.suppressed_until

/// Applies tactical suppression penalty to target for duration_ds deciseconds.
/proc/frontier_apply_suppression(mob/living/target, duration_ds = 40)
	if (!istype(target) || target.stat == DEAD)
		return FALSE
	target.suppressed_until = max(target.suppressed_until, world.time + duration_ds)
	if (target.overwatch_active)
		frontier_clear_overwatch(target, "suppression")
	if (target.client)
		to_chat(target, SPAN_WARNING("You are suppressed! Find hard cover."))
	return TRUE

/// Evaluates XCOM cover level of target against attacker using the shared tactical cover engine.
/// Returns FRONTIER_COVER_NONE (0), FRONTIER_COVER_HALF (1), or FRONTIER_COVER_FULL (2).
/proc/frontier_cover_level(mob/living/target, atom/attacker)
	return tactical_cover_grade(target, attacker)

/// Returns TRUE when target has cover on another side but none facing attacker (flanked!).
/proc/frontier_is_flanked(mob/living/target, atom/attacker)
	return tactical_cover_flanked(target, attacker)

/// Applies XCOM cover mitigation or flanking bonus to raw_damage and returns adjusted damage.
/proc/frontier_tactical_damage(mob/living/target, atom/attacker, raw_damage, announce = TRUE)
	if (!isnum(raw_damage) || raw_damage <= 0 || !istype(target))
		return raw_damage
	var/cover = frontier_cover_level(target, attacker)
	if (cover == FRONTIER_COVER_FULL)
		return max(1, round(raw_damage * 0.60))
	if (cover == FRONTIER_COVER_HALF)
		return max(1, round(raw_damage * 0.80))
	if (frontier_is_flanked(target, attacker))
		if (announce)
			target.visible_message(SPAN_WARNING("[target] is flanked!"))
		return round(raw_damage * 1.35)
	return raw_damage

/// Human-readable cover label for HUD/TGUI displays.
/proc/frontier_cover_label(mob/living/M, atom/ref_enemy = null)
	if (!istype(M))
		return "None"
	if (ref_enemy)
		var/c = frontier_cover_level(M, ref_enemy)
		if (c == FRONTIER_COVER_FULL) return "Full"
		if (c == FRONTIER_COVER_HALF) return "Half"
		if (frontier_is_flanked(M, ref_enemy)) return "Flanked"
		return "Exposed"
	var/turf/T = get_turf(M)
	if (!T)
		return "None"
	var/best = FRONTIER_COVER_NONE
	for (var/d in list(NORTH, SOUTH, EAST, WEST))
		var/turf/adj = get_step(T, d)
		if (!adj) continue
		if (adj.density || adj.opacity)
			return "Full"
		for (var/obj/structure/S in storey_contents(adj, M))
			if (istype(S, /obj/structure/frontier_barricade))
				best = max(best, S:full_cover ? FRONTIER_COVER_FULL : FRONTIER_COVER_HALF)
			else if (S.density)
				best = max(best, FRONTIER_COVER_HALF)
	return best == FRONTIER_COVER_FULL ? "Full" : (best == FRONTIER_COVER_HALF ? "Half" : "Exposed")

/// Puts unit M on Overwatch, watching within range_tiles for moving hostiles.
/proc/frontier_set_overwatch(mob/living/M, range_tiles = 10)
	if (!istype(M) || M.stat != CONSCIOUS || M.frontier_downed)
		return FALSE
	LAZYINITLIST(frontier_overwatch_units)
	M.overwatch_active = TRUE
	M.overwatch_range = max(3, range_tiles)
	frontier_overwatch_units |= M
	M.visible_message(SPAN_NOTICE("[M] goes on Overwatch."))
	return TRUE

/// Clears Overwatch on unit M.
/proc/frontier_clear_overwatch(mob/living/M, reason = "")
	if (!istype(M))
		return FALSE
	M.overwatch_active = FALSE
	if (frontier_overwatch_units)
		frontier_overwatch_units -= M
	if (length(reason) && M.client)
		to_chat(M, "Overwatch cleared ([reason]).")
	return TRUE

/// Returns TRUE if watcher considers mover a hostile target.
/proc/frontier_units_hostile(mob/living/watcher, mob/living/mover)
	if (!istype(watcher) || !istype(mover) || watcher == mover)
		return FALSE
	if (watcher.stat != CONSCIOUS || mover.stat == DEAD)
		return FALSE
	if (istype(watcher, /mob/living/simple_animal/hostile/human/frontier/commando))
		if (istype(mover, /mob/living/simple_animal/hostile/human/frontier/commando))
			return FALSE
		if (istype(mover, /mob/living/simple_animal/hostile/human/frontier/vip))
			return FALSE
		if (istype(mover, /mob/living/human))
			return warzone_is_hostile_scav(mover)
		if (istype(mover, /mob/living/simple_animal/hostile/human/frontier))
			var/mob/living/simple_animal/hostile/human/frontier/F = mover
			return !length(F.hacked_owner_ckey) && F.warzone_faction != "militia"
		return istype(mover, /mob/living/simple_animal/hostile)
	if (istype(watcher, /mob/living/simple_animal/hostile/human/frontier))
		var/mob/living/simple_animal/hostile/human/frontier/FW = watcher
		if (length(FW.hacked_owner_ckey))
			if (istype(mover, /mob/living/human))
				return warzone_is_hostile_scav(mover)
			if (istype(mover, /mob/living/simple_animal/hostile/human/frontier/commando) || istype(mover, /mob/living/simple_animal/hostile/human/frontier/vip))
				return FALSE
			if (istype(mover, /mob/living/simple_animal/hostile/human/frontier))
				var/mob/living/simple_animal/hostile/human/frontier/FM = mover
				return !length(FM.hacked_owner_ckey) && FM.warzone_faction != "militia"
		else
			if (istype(mover, /mob/living/simple_animal/hostile/human/frontier))
				var/mob/living/simple_animal/hostile/human/frontier/FM = mover
				if (istype(mover, /mob/living/simple_animal/hostile/human/frontier/commando) || istype(mover, /mob/living/simple_animal/hostile/human/frontier/vip))
					return FW.warzone_faction != "militia"
				if (length(FM.hacked_owner_ckey))
					return FW.warzone_faction != "militia"
				return FW.warzone_faction != FM.warzone_faction
			if (istype(mover, /mob/living/human))
				if (FW.warzone_faction == "militia")
					return warzone_is_hostile_scav(mover)
				return TRUE
		return FALSE
	if (istype(watcher, /mob/living/human))
		if (istype(mover, /mob/living/simple_animal/hostile/human/frontier/commando) || istype(mover, /mob/living/simple_animal/hostile/human/frontier/vip))
			return warzone_is_hostile_scav(watcher)
		if (istype(mover, /mob/living/simple_animal/hostile/human/frontier))
			var/mob/living/simple_animal/hostile/human/frontier/FM = mover
			return !length(FM.hacked_owner_ckey) && FM.warzone_faction != "militia"
		if (istype(mover, /mob/living/human))
			if (warzone_is_pilot(watcher) && warzone_is_hostile_scav(mover))
				return TRUE
			if (warzone_is_hostile_scav(watcher) && warzone_is_pilot(mover))
				return TRUE
			return FALSE
		return istype(mover, /mob/living/simple_animal/hostile)
	return FALSE

/// Called whenever a unit steps to a new tile; triggers matching Overwatch reaction shots.
/proc/frontier_check_overwatch_triggers(mob/living/mover)
	if (!istype(mover) || !frontier_overwatch_units || !frontier_overwatch_units.len)
		return 0
	if (mover.stat == DEAD || mover.frontier_downed)
		return 0
	var/turf/mt = get_turf(mover)
	if (!mt)
		return 0
	var/fired = 0
	var/list/snapshot = frontier_overwatch_units.Copy()
	for (var/mob/living/watcher in snapshot)
		if (QDELETED(watcher) || !watcher.overwatch_active || watcher.stat != CONSCIOUS || watcher.frontier_downed)
			frontier_overwatch_units -= watcher
			continue
		if (watcher.z != mover.z)
			continue
		var/eff_range = watcher.overwatch_range
		if (istype(watcher, /mob/living/simple_animal/hostile/human/frontier) && !istype(watcher, /mob/living/simple_animal/hostile/human/frontier/commando))
			eff_range = min(eff_range, warzone_detection_range(mover))
		if (get_dist(watcher, mover) > eff_range)
			continue
		if (!frontier_units_hostile(watcher, mover))
			continue
		if (!ai_check_los(watcher, mover))
			continue
		frontier_clear_overwatch(watcher)
		var/base_dmg = istype(watcher, /mob/living/simple_animal/hostile/human/frontier/commando) ? 28 : 22
		if (frontier_is_suppressed(watcher))
			base_dmg = round(base_dmg * 0.65)
		var/dmg = frontier_tactical_damage(mover, watcher, base_dmg)
		watcher.dir = get_dir(watcher, mover)
		watcher.visible_message(SPAN_DANGER("[watcher] snaps off an Overwatch shot at [mover]!"))
		var/mob/living/simple_animal/hostile/human/frontier/soldier = watcher
		if (istype(soldier))
			soldier.shot_drawn(mover)
		mover.adjustBruteLoss(dmg)
		mover.updatehealth()
		frontier_apply_suppression(mover, 30)
		fired++
	return fired

/// Places a Pilot or allied Commando into the XCOM/Republic Commando Downed/Bleedout state.
/proc/frontier_down_unit(mob/living/M, bleedout_ds = FRONTIER_BLEEDOUT_TIME)
	if (!istype(M) || M.stat == DEAD || M.frontier_downed)
		return FALSE
	M.frontier_downed = TRUE
	M.bleedout_until = world.time + bleedout_ds
	frontier_clear_overwatch(M)
	var/mob/living/simple_animal/hostile/human/frontier/soldier = M
	if (istype(soldier))
		soldier.fall_drawn()
	M.visible_message(SPAN_DANGER("[M] goes down! Squadmates have [round(bleedout_ds / 10)] seconds to revive them!"))
	addtimer(CALLBACK(GLOBAL_PROC, /proc/frontier_check_bleedout, M, M.bleedout_until), bleedout_ds + 5)
	return TRUE

/// Completes bleedout if the downed unit was not revived in time.
/proc/frontier_check_bleedout(mob/living/M, expected_until)
	if (QDELETED(M) || !M.frontier_downed || M.bleedout_until != expected_until || M.stat == DEAD)
		return
	M.frontier_downed = FALSE
	M.bleedout_until = 0
	M.visible_message(SPAN_DANGER("[M] bleeds out!"))
	M.death()

/// Revives a downed Pilot or allied Commando with partial health.
/proc/frontier_revive_unit(mob/living/target, mob/living/rescuer, instant = FALSE)
	if (!istype(target) || !target.frontier_downed || target.stat == DEAD)
		return FALSE
	if (rescuer && !instant)
		if (!istype(rescuer) || rescuer.stat != CONSCIOUS || rescuer.frontier_downed || get_dist(rescuer, target) > 2)
			return FALSE
		rescuer.visible_message(SPAN_NOTICE("[rescuer] injects a stim into [target] to stabilize them."))
		if (!do_after(rescuer, FRONTIER_REVIVE_TIME, target))
			return FALSE
		if (QDELETED(target) || !target.frontier_downed || target.stat == DEAD)
			return FALSE
	target.frontier_downed = FALSE
	target.bleedout_until = 0
	var/heal_amt = round(target.maxHealth * 0.50)
	if (istype(target, /mob/living/human))
		var/mob/living/human/H = target
		H.adjustBruteLoss(-heal_amt)
		H.adjustOxyLoss(-heal_amt)
		H.updatehealth()
	else
		target.health = min(target.maxHealth, max(round(target.maxHealth * 0.50), target.health + heal_amt))
		var/mob/living/simple_animal/hostile/human/frontier/soldier = target
		if (istype(soldier))
			soldier.fall_drawn(FALSE)
	target.visible_message(SPAN_NOTICE("[target] is back on their feet!"))
	return TRUE

/// Pilot verb to hold Overwatch in the current position.
/mob/living/human/verb/frontier_overwatch_verb()
	set name = "Overwatch"
	set category = "Frontier"
	set desc = "Hold your position and automatically fire at the first moving enemy in sight."
	if (stat != CONSCIOUS || frontier_downed)
		return
	if (overwatch_active)
		frontier_clear_overwatch(src, "cancelled")
		return
	frontier_set_overwatch(src, 10)

// ---------------------------------------------------------------------------
// Destructible Tactical Cover & Wall-Mounted Med Dispenser
// ---------------------------------------------------------------------------

/obj/structure/frontier_barricade
	name = "tactical cover barricade"
	desc = "Reinforced deployable barrier providing tactical cover. Heavy fire and explosives can shred it."
	anchored = TRUE
	density = TRUE
	var/full_cover = FALSE
	health = 120
	var/max_health = 120

/obj/structure/frontier_barricade/full
	name = "armored bulkhead cover"
	desc = "Tall ballistic bulkhead granting full cover against frontal fire."
	full_cover = TRUE
	opacity = TRUE
	health = 220
	max_health = 220

/obj/structure/frontier_barricade/proc/take_cover_damage(amount)
	if (!isnum(amount) || amount <= 0)
		return FALSE
	health = max(0, health - amount)
	if (health <= 0)
		visible_message(SPAN_WARNING("[src] shatters into debris!"))
		break_drawn()
		qdel(src)
		return TRUE
	wear_drawn()
	return FALSE

/obj/structure/frontier_barricade/ex_act(severity)
	switch (severity)
		if (1) take_cover_damage(250)
		if (2) take_cover_damage(120)
		if (3) take_cover_damage(60)

/obj/structure/frontier_barricade/bullet_act(obj/item/projectile/P)
	take_cover_damage(P ? P.damage : 15)
	return ..()

/obj/structure/frontier_med_dispenser
	name = "field med dispenser"
	desc = "Wall-mounted restorative bacta station. Restores health and clears downed bleedout risk."
	anchored = TRUE
	density = FALSE
	var/charges = 3
	var/max_charges = 3
	var/last_recharge = 0

/obj/structure/frontier_med_dispenser/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !Adjacent(H))
		return
	if (charges < max_charges && world.time - last_recharge >= 300)
		charges = min(max_charges, charges + 1)
		last_recharge = world.time
		charges_drawn()
	if (charges <= 0)
		to_chat(H, SPAN_WARNING("[src] is recharging its medical canister."))
		return
	charges--
	charges_drawn()
	last_recharge = world.time
	H.adjustBruteLoss(-45)
	H.adjustBurnLoss(-30)
	H.adjustOxyLoss(-25)
	H.updatehealth()
	to_chat(H, SPAN_NOTICE("[src] restores your health ([charges]/[max_charges] charges left)."))
