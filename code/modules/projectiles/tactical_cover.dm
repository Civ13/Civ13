// Unified tactical cover system for Extraction Survival (Tarkov), TDM, and Titanfall Frontier.
// Evaluates cardinal cover edges (Half vs. Full, with prone-behind-Half upgrading to Full),
// flanking detection, directional cover HUD grading, and projectile damage adjustment.
// Leaves Nomads, Civilizations, and RP worlds completely untouched.

/// Returns TRUE when the unified tactical cover rules apply to the current map.
/proc/tactical_cover_mode_active()
	if (!map)
		return FALSE
	if (istype(map, /obj/map_metadata/extraction_survival) || istype(map, /obj/map_metadata/eft_factory))
		return TRUE
	if (istype(map, /obj/map_metadata/train_raid))
		return TRUE
	if (map.nomads || map.civilizations || map.is_RP)
		return FALSE
	return shard_group.kind == "BATTLE" || map.ID == MAP_TDM_BARRACKS || map.gamemode == "Team Deathmatch" || findtext(map.gamemode, "(TDM)")

/// Evaluates the cover grade provided along cardinal edge edge_dir for turf T.
/// Returns TACTICAL_COVER_NONE (0), TACTICAL_COVER_HALF (1), or TACTICAL_COVER_FULL (2).
/proc/tactical_cover_edge_grade(turf/T, edge_dir, mob/viewer = null)
	if (!istype(T) || !(edge_dir in cardinal))
		return TACTICAL_COVER_NONE
	var/see_inv = viewer ? viewer.see_invisible : 0
	var/best = TACTICAL_COVER_NONE
	// 1. Directional cover standing on T itself along edge_dir.
	for (var/obj/structure/S in T) // any storey
		if (QDELETED(S) || S.loc != T || S.alpha <= 0 || S.invisibility > see_inv)
			continue
		if (istype(S, /obj/structure/frontier_barricade))
			var/obj/structure/frontier_barricade/FB = S
			if (FB.dir & edge_dir)
				best = max(best, FB.full_cover ? TACTICAL_COVER_FULL : TACTICAL_COVER_HALF)
			else
				best = max(best, FB.full_cover ? TACTICAL_COVER_FULL : TACTICAL_COVER_HALF)
		else if (istype(S, /obj/structure/window/barrier))
			var/obj/structure/window/barrier/B = S
			if (!B.incomplete && (B.dir & edge_dir))
				best = max(best, TACTICAL_COVER_HALF)
		else if (istype(S, /obj/structure/railing/built))
			var/obj/structure/railing/built/R = S
			if (R.dir & edge_dir)
				best = max(best, TACTICAL_COVER_HALF)
	if (best == TACTICAL_COVER_FULL)
		return best
	// 2. Adjacent tile toward edge_dir (walls, full bulkheads, sandbags, barricades, tables, crates).
	var/turf/adj = get_step(T, edge_dir)
	if (adj)
		if (adj.density || adj.opacity)
			return TACTICAL_COVER_FULL
		for (var/obj/structure/S in adj) // any storey
			if (QDELETED(S) || S.alpha <= 0 || S.invisibility > see_inv)
				continue
			if (istype(S, /obj/structure/frontier_barricade))
				var/obj/structure/frontier_barricade/FB2 = S
				best = max(best, FB2.full_cover ? TACTICAL_COVER_FULL : TACTICAL_COVER_HALF)
			else if (istype(S, /obj/structure/window/barrier))
				var/obj/structure/window/barrier/B2 = S
				var/back_dir = get_dir(adj, T)
				if (!B2.incomplete && (B2.dir & back_dir))
					best = max(best, TACTICAL_COVER_HALF)
			else if (S.opacity)
				return TACTICAL_COVER_FULL
			else if (S.density)
				best = max(best, TACTICAL_COVER_HALF)
	return best

/// Evaluates target's cover grade against attacker.
/// Lying or prone targets behind Half Cover upgrade to Full Cover.
/proc/tactical_cover_grade(mob/living/target, atom/attacker)
	if (!istype(target) || !attacker)
		return TACTICAL_COVER_NONE
	var/turf/T = get_turf(target)
	if (!T)
		return TACTICAL_COVER_NONE
	var/dir_to_enemy = get_dir(T, attacker)
	if (!dir_to_enemy)
		return TACTICAL_COVER_NONE
	var/grade = TACTICAL_COVER_NONE
	if (dir_to_enemy in cardinal)
		grade = tactical_cover_edge_grade(T, dir_to_enemy, target)
	else
		// Diagonal attacker: take the best protection from either component cardinal edge.
		for (var/c in cardinal)
			if (dir_to_enemy & c)
				grade = max(grade, tactical_cover_edge_grade(T, c, target))
	if (grade == TACTICAL_COVER_HALF)
		var/is_low = target.lying
		if (!is_low && ishuman(target))
			var/mob/living/human/H = target
			is_low = !!H.prone
		if (is_low)
			grade = TACTICAL_COVER_FULL
	return grade

/// Returns TRUE when target has cover on another cardinal edge but none facing attacker.
/proc/tactical_cover_flanked(mob/living/target, atom/attacker)
	if (!istype(target) || !attacker)
		return FALSE
	if (tactical_cover_grade(target, attacker) > TACTICAL_COVER_NONE)
		return FALSE
	var/turf/T = get_turf(target)
	if (!T)
		return FALSE
	for (var/d in cardinal)
		if (tactical_cover_edge_grade(T, d, target) > TACTICAL_COVER_NONE)
			return TRUE
	return FALSE

/// Applies unified tactical cover mitigation or flanking bonus to projectile P striking target.
/// Returns the adjusted hit zone (suppressing headshot zone on Full Cover).
/proc/tactical_cover_apply_projectile(mob/living/target, obj/item/projectile/P, zone = null)
	if (!istype(target) || !istype(P) || !isnum(P.damage) || P.damage <= 0)
		return zone
	var/atom/attacker = P.firer ? P.firer : P.starting
	if (!attacker || attacker == target)
		return zone
	var/grade = tactical_cover_grade(target, attacker)
	var/is_ap = (P.penetrating > 0)
	if (grade == TACTICAL_COVER_FULL)
		var/mult = is_ap ? 0.80 : 0.60
		P.damage = max(1, round(P.damage * mult))
		if (zone == "head")
			return "chest"
		return zone
	if (grade == TACTICAL_COVER_HALF)
		var/mult = is_ap ? 0.90 : 0.80
		P.damage = max(1, round(P.damage * mult))
		return zone
	if (tactical_cover_flanked(target, attacker))
		var/flank_mult = istype(map, /obj/map_metadata/train_raid) ? 1.35 : 1.25
		P.damage = round(P.damage * flank_mult)
		to_chat(target, SPAN_WARNING("Flanked!"))
	return zone
