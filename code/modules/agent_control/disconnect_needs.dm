// Scripted needs for a body under disconnect protection (disconnect_protection.dm).
// No language model takes part: the order comes from Pocket Stronghold's dwarf AI
// (dwarfs/code/modules/dwarf_ai/dwarf_ai.dm) and the needs from Ada's needs list
// (tools/agent-control/needs.py). It runs only while the lease's own checks pass
// (can_drive) and stops at the next think after the player reconnects or acts.
//
// Each think, in this order:
// 1. danger: step away from a hostile animal hunting the body. Never strike back.
// 2. thirst: drink a safe carried drink when the water bar is low.
// 3. hunger: eat safe carried food when the hunger bar is low.
// 4. warmth: when cold, walk to a lit fire, brazier or fireplace in sight.
// 5. rest: walk to the slot's own assigned bed nearby and settle into ordinary sleep.
// A target that could not be reached is skipped for a minute, as the dwarves do.

#define DISCONNECT_THINK_DELAY 5
#define DISCONNECT_NEED_DELAY (1 SECOND)
#define DISCONNECT_FLEE_RANGE 7
#define DISCONNECT_HOSTILE_RANGE 4
#define DISCONNECT_SIGHT 7
#define DISCONNECT_ROUTE_MAX 40
#define DISCONNECT_FAIL_TIME (1 MINUTE)
#define DISCONNECT_ROUTE_TRIES 4 // detours planned around things in the way
// The same levels Ada treats as critical (needs.py CRITICAL): thirst 25, hunger 20, warmth band 300 K.
#define DISCONNECT_THIRSTY 0.25
#define DISCONNECT_HUNGRY 0.2
#define DISCONNECT_COLD 300

/datum/agent_character/disconnect/var/next_need_at = 0
/datum/agent_character/disconnect/var/list/failed_targets
// An away worker (faction_away_work.dm) walks farther, eats sooner and needs no host setting.
/datum/agent_character/disconnect/var/route_max = DISCONNECT_ROUTE_MAX
/datum/agent_character/disconnect/var/thirsty_at = DISCONNECT_THIRSTY
/datum/agent_character/disconnect/var/hungry_at = DISCONNECT_HUNGRY

/// Reads the host's settings again before a step that depends on them.
/datum/agent_character/disconnect/proc/refresh_authority()
	agent_control.reload()

/datum/agent_character/disconnect/proc/note_failed(atom/target)
	if (!target)
		return
	LAZYINITLIST(failed_targets)
	failed_targets["\ref[target]"] = world.time + DISCONNECT_FAIL_TIME

/datum/agent_character/disconnect/proc/has_failed(atom/target)
	var/key = "\ref[target]"
	if (!failed_targets || !(key in failed_targets))
		return FALSE
	if (world.time < failed_targets[key])
		return TRUE
	failed_targets -= key
	return FALSE

// ---- danger ----------------------------------------------------------------------

/// Finds a living non-player animal which just attempted a paced bite against this body.
/datum/agent_character/disconnect/proc/attacking_animal()
	var/mob/living/human/H = body
	for (var/mob/living/simple_animal/A in view(1, H))
		if (A.stat != CONSCIOUS || A.client || A.target_mob != H || !A.uses_paced_bites() || !A.Adjacent(H))
			continue
		if (!(A.behaviour in list("hostile", "hunt", "defends")))
			continue
		var/attack_at = A.next_melee_attack - A.melee_attack_cooldown()
		if (A.next_melee_attack > world.time && world.time >= attack_at && world.time - attack_at <= 2 SECONDS)
			return A
	return null

/// The closest non-player animal on this storey that hunts this body, or a hostile one close by.
/datum/agent_character/disconnect/proc/threat_animal()
	var/mob/living/human/H = body
	. = attacking_animal()
	if (.)
		return
	var/best = INFINITY
	for (var/mob/living/simple_animal/A in view(DISCONNECT_FLEE_RANGE, H))
		if (A.stat != CONSCIOUS || A.client || !same_storey(A, H))
			continue
		var/dist = get_dist(A, H)
		var/hunting = A.target_mob == H && (A.behaviour in list("hostile", "hunt", "defends"))
		if (!hunting && !(A.behaviour == "hostile" && dist <= DISCONNECT_HOSTILE_RANGE))
			continue
		if (dist < best)
			best = dist
			. = A

/// One safe step that takes the body further from A. Never follows or strikes.
/datum/agent_character/disconnect/proc/flee_from(mob/living/simple_animal/A)
	var/mob/living/human/H = body
	var/turf/from = get_turf(H)
	var/turf/best
	var/best_dist = get_dist(from, A)
	var/storey = storey_of(H)
	for (var/direction in alldirs)
		var/turf/T = get_step(from, direction)
		var/dist = get_dist(T, A)
		if (T && dist > best_dist && route_step_safe(T, storey) && route_way_open(from, T, storey))
			best = T
			best_dist = dist
	return best ? route_move(best) : FALSE

/// Kept for callers of the older one-step rescue: the same safe step away.
/datum/agent_character/disconnect/proc/retreat_from_attack(mob/living/simple_animal/A)
	return flee_from(A)

// ---- carried food and drink --------------------------------------------------------

/// TRUE when every reagent is an ordinary food or drink ingredient: anything else (poison, germs,
/// acid, spirits, medicine, chemistry) means the body leaves it for its player.
/proc/disconnect_reagents_safe(datum/reagents/R, drink = FALSE)
	if (!R || R.total_volume <= 0)
		return FALSE
	for (var/datum/reagent/X in R.reagent_list)
		if (istype(X, /datum/reagent/toxin) || (X.id in germ_reagent_disease))
			return FALSE
		if (X.type == /datum/reagent/water || istype(X, /datum/reagent/drink))
			continue
		if (drink)
			return FALSE
		if (istype(X, /datum/reagent/capsaicin/condensed))
			return FALSE
		if (!istype(X, /datum/reagent/nutriment) && !istype(X, /datum/reagent/sugar) && !istype(X, /datum/reagent/sodiumchloride) && !istype(X, /datum/reagent/blackpepper) && !istype(X, /datum/reagent/capsaicin) && !istype(X, /datum/reagent/enzyme) && !istype(X, /datum/reagent/hops) && !istype(X, /datum/reagent/agave) && !istype(X, /datum/reagent/fish))
			return FALSE
	return TRUE

/// TRUE when the body may eat or drink I as its own player would choose to.
/datum/agent_character/disconnect/proc/consumable(obj/item/I)
	var/mob/living/human/H = body
	if (QDELETED(I) || has_failed(I))
		return FALSE
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks))
		var/obj/item/weapon/reagent_containers/food/snacks/F = I
		if (F.raw || F.rotten || F.dry || !disconnect_reagents_safe(F.reagents))
			return FALSE
		return H.can_eat(F, FALSE) && H.can_eat_solid_food_diet(F.non_vegetarian) && H.get_fullness() <= H.food_fullness_limit()
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks))
		var/obj/item/weapon/reagent_containers/food/drinks/D = I
		// A mask or helmet over the mouth stays on: the drink waits for the player.
		if (!H.check_has_mouth() || H.check_mouth_coverage())
			return FALSE
		return D.is_open_container() && disconnect_reagents_safe(D.reagents, TRUE)
	return FALSE

/// Something of type the body carries in a hand, a pocket or a worn bag, hands first.
/datum/agent_character/disconnect/proc/carried_item(type)
	var/mob/living/human/H = body
	var/list/places = list(H.get_active_hand(), H.get_inactive_hand(), H.l_store, H.r_store)
	for (var/obj/item/weapon/storage/S in H.get_equipped_items())
		places += S.contents
	for (var/obj/item/I in places)
		if (istype(I, type) && consumable(I))
			return I
	return null

/// Takes I into the active hand the way a player would. Returns TRUE when it is there.
/datum/agent_character/disconnect/proc/bring_to_hand(obj/item/I)
	var/mob/living/human/H = body
	if (H.get_active_hand() == I)
		return TRUE
	// A gum-stuck wand turns a hand swap into a timed job that could finish after the lease.
	for (var/obj/item/weapon/material/magic/wand/W in list(H.get_active_hand(), H.get_inactive_hand()))
		if (W.chewing_gum_sticky)
			return FALSE
	if (H.get_inactive_hand() == I || (H.get_active_hand() && !H.get_inactive_hand()))
		H.swap_hand()
		if (H.get_active_hand() == I)
			return TRUE
	if (H.get_active_hand())
		return FALSE
	usr = H
	H.use_by_hand(I)
	return H.get_active_hand() == I && can_drive(controller)

/// Eats or drinks I once, through the same procs as a player clicking their own mouth.
/datum/agent_character/disconnect/proc/consume(obj/item/weapon/reagent_containers/I)
	var/mob/living/human/H = body
	if (H.next_move > world.time)
		return TRUE // still swallowing the last bite: wait
	if (!bring_to_hand(I))
		note_failed(I)
		return FALSE
	usr = H
	var/before = I.reagents?.total_volume
	var/zone = H.targeted_organ
	H.targeted_organ = "mouth"
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks))
		I.attack(H, H)
	else
		I.standard_feed_mob(H, H)
	H.targeted_organ = zone
	// Nothing went down (refused, blocked, full): move on to the next need.
	if (!QDELETED(I) && I.reagents?.total_volume == before)
		note_failed(I)
		return FALSE
	return TRUE

/datum/agent_character/disconnect/proc/tend_thirst()
	var/mob/living/human/H = body
	if (H.water >= H.max_water * thirsty_at)
		return FALSE
	var/obj/item/I = carried_item(/obj/item/weapon/reagent_containers/food/drinks)
	return I ? consume(I) : FALSE

/datum/agent_character/disconnect/proc/tend_hunger()
	var/mob/living/human/H = body
	if (H.calories >= CALORIE_HEALTHY || H.nutrition >= H.max_nutrition * hungry_at)
		return FALSE
	var/obj/item/I = carried_item(/obj/item/weapon/reagent_containers/food/snacks)
	return I ? consume(I) : FALSE

// ---- warmth ----------------------------------------------------------------------

/// TRUE for a lit brazier, campfire-style heat source or fireplace: the ones nearby_heat_source() counts.
/proc/disconnect_heat_lit(obj/structure/S)
	if (istype(S, /obj/structure/brazier))
		var/obj/structure/brazier/B = S
		return B.on
	if (istype(S, /obj/structure/heatsource))
		var/obj/structure/heatsource/HS = S
		return HS.on
	if (istype(S, /obj/structure/oven/fireplace))
		var/obj/structure/oven/fireplace/FP = S
		return FP.on
	return FALSE

/// A lit heat source in sight on this level, nearest first, that has not failed.
/datum/agent_character/disconnect/proc/visible_heat_source()
	var/mob/living/human/H = body
	var/best = INFINITY
	for (var/obj/structure/S in view(DISCONNECT_SIGHT, H))
		if (!disconnect_heat_lit(S) || !same_storey(S, H) || has_failed(S))
			continue
		var/dist = get_dist(S, H)
		if (dist < best)
			best = dist
			. = S

/// The safe open tiles beside S on its storey, nearest to the body first.
/datum/agent_character/disconnect/proc/fireside_tiles(atom/S)
	var/mob/living/human/H = body
	var/storey = storey_of(S)
	var/list/tiles = list()
	for (var/direction in cardinal)
		var/turf/T = get_step(S, direction)
		if (!route_step_safe(T, storey))
			continue
		var/blocked = FALSE
		for (var/atom/movable/AM in storey_contents_at(T, storey))
			if (AM.density && AM != H)
				blocked = TRUE
				break
		if (blocked)
			continue
		// Keep the list nearest first: insert before the first farther tile.
		var/at = tiles.len + 1
		for (var/i in 1 to tiles.len)
			if (get_dist(tiles[i], H) > get_dist(T, H))
				at = i
				break
		tiles.Insert(at, T)
	return tiles

/datum/agent_character/disconnect/proc/tend_warmth()
	var/mob/living/human/H = body
	if (H.bodytemperature >= DISCONNECT_COLD || nearby_heat_source(H))
		return FALSE
	var/obj/structure/S = visible_heat_source()
	if (!S)
		return FALSE
	var/list/goals = fireside_tiles(S)
	if (!goals.len)
		note_failed(S)
		return FALSE
	walk_short_route(goals, S)
	return TRUE

// ---- routes ------------------------------------------------------------------------

/// Starts a short walk to goal (a turf, or a list tried nearest first) in the background.
/// It ends on storey, or on the target's own when that is left out.
/// The target is skipped for the minute when none of them has a safe route.
/datum/agent_character/disconnect/proc/walk_short_route(goal, atom/target, obj/structure/bed/bed, storey = null)
	set waitfor = FALSE
	if (route_running || queue.len || queue_running || !route_can_move())
		return
	route_running = TRUE
	try
		if (!run_short_route(goal, target, bed, isnull(storey) ? storey_of(target) : storey))
			note_failed(target)
	catch (var/exception/E)
		route_running = FALSE
		throw E
	route_running = FALSE
	if (bed && assigned_bed_here() == bed)
		start_bed_settling()

/// A planned route of at most route_max safe steps to goal on storey, or null. Up and down stairs on the way,
/// storeys_out and stairs_out get each tile's storey and the stairs taken onto it (storey_routes.dm).
/datum/agent_character/disconnect/proc/plan_short_route(turf/goal, storey = 0, list/storeys_out = null, list/stairs_out = null)
	var/mob/living/human/H = body
	var/start_storey = storey_of(H)
	var/list/barred = list()
	for (var/attempt in 1 to DISCONNECT_ROUTE_TRIES)
		var/list/attempt_storeys = list()
		var/list/attempt_stairs = list()
		var/list/path = click_route_plan(H, get_turf(H), goal, storey, attempt_storeys, attempt_stairs, barred)
		if (!islist(path) || !path.len || path.len > route_max || path[path.len] != goal)
			return null
		var/turf/stopped
		for (var/i in 1 to path.len)
			if (!route_step_safe(path[i], attempt_storeys.len ? attempt_storeys[i] : 0))
				stopped = path[i]
				break
		if (!stopped)
			if (storeys_out)
				storeys_out += attempt_storeys
			if (stairs_out)
				stairs_out += attempt_stairs
			return path
		// Someone asleep on the way or a snare: go around it, where a way around can be planned.
		var/uses_storey = !!storey || !!start_storey
		if (!uses_storey)
			for (var/step_storey in attempt_storeys)
				if (step_storey)
					uses_storey = TRUE
					break
		if (uses_storey || stopped == goal)
			return null
		barred += stopped
	return null

/// Walks the first plannable route among goals. Returns TRUE on arrival.
/datum/agent_character/disconnect/proc/run_short_route(goals, atom/target, obj/structure/bed/bed, storey = 0)
	var/mob/living/human/H = body
	var/turf/target_at = get_turf(target)
	var/assignment = bed?.persistence_bed_assigned_at
	var/turf/goal
	var/list/path
	var/list/storeys
	var/list/stairs
	for (var/turf/candidate in (islist(goals) ? goals : list(goals)))
		storeys = list()
		stairs = list()
		path = plan_short_route(candidate, storey, storeys, stairs)
		if (path)
			goal = candidate
			break
	if (!path)
		return FALSE
	var/last_health = H.health
	for (var/i in 1 to path.len)
		if (route_reached(path, storeys, i))
			continue // the step before already carried them up the stairs
		if (next_action > world.time)
			sleep(min(next_action, expires_at) - world.time)
		refresh_authority()
		if (!route_can_move() || QDELETED(target) || get_turf(target) != target_at)
			return FALSE
		if (bed && (bed.persistence_bed_owner_ckey != owner || bed.persistence_bed_assigned_at != assignment))
			return FALSE
		// Danger ends the walk; the next think runs from it.
		if (active_threat())
			return TRUE
		if (H.health < last_health - 0.5 || length(click_route_hostiles_near(H)))
			return FALSE
		var/obj/structure/loft_stairs/S = stairs.len ? stairs[i] : null
		if (S ? !route_take_stairs(S, storeys[i] == S.storey) : (!route_move(path[i]) && !(i < path.len && route_reached(path, storeys, i + 1))))
			return FALSE
		last_health = H.health
	return get_turf(H) == goal && storey_of(H) == storey

/// TRUE when the body stands on step i of a planned route, on its storey.
/datum/agent_character/disconnect/proc/route_reached(list/path, list/storeys, i)
	return get_turf(body) == path[i] && storey_of(body) == (storeys.len ? storeys[i] : 0)

// ---- rest --------------------------------------------------------------------------

/// Settles at the assigned bed here, or walks to the one nearby.
/datum/agent_character/disconnect/proc/tend_rest()
	if (agent_control.disconnect_bed_settling?[account])
		return TRUE
	if (assigned_bed_here())
		return start_bed_settling()
	var/obj/structure/bed/B = visible_assigned_bed()
	if (!B || has_failed(B))
		return FALSE
	walk_short_route(get_turf(B), B, B)
	return TRUE

/// Kept for the grace check's older entry point: one rest attempt.
/datum/agent_character/disconnect/proc/return_to_assigned_bed()
	if (!route_running && !queue.len && !queue_running && route_can_move())
		tend_rest()

// ---- the planner -------------------------------------------------------------------

/// One decision, in the dwarf order. Danger is checked every think; the needs once a second.
/datum/agent_character/disconnect/proc/think()
	// A walk checks for itself.
	if (route_running || !still_registered())
		return
	var/datum/agent_bed_settling/settling = agent_control.disconnect_bed_settling?[account]
	if (settling)
		// A settling body only gets up for an animal hunting it; the lease stays.
		var/mob/living/simple_animal/hunter = threat_animal()
		if (!hunter || hunter.target_mob != body)
			return
		agent_control.reload()
		if (!can_drive(controller))
			return
		settling.yielded = TRUE
		agent_control.disconnect_bed_settling -= account
		flee_from(hunter)
		return
	agent_control.reload()
	if (!can_drive(controller))
		return
	var/mob/living/simple_animal/threat = threat_animal()
	if (threat)
		flee_from(threat)
		return
	if (world.time < next_need_at || queue.len || queue_running || !route_can_move())
		return
	next_need_at = world.time + DISCONNECT_NEED_DELAY
	if (tend_thirst() || tend_hunger() || tend_warmth())
		return
	tend_rest()

/// Runs the planner for the whole lease. Reconnecting, acting or any failed lease check ends it.
/datum/agent_character/disconnect/proc/guard_lease()
	set waitfor = FALSE
	if (guarding)
		return
	guarding = TRUE
	try
		while (still_registered() && world.time < expires_at)
			think()
			sleep(DISCONNECT_THINK_DELAY)
	catch (var/exception/E)
		guarding = FALSE
		throw E
	guarding = FALSE

#undef DISCONNECT_THINK_DELAY
#undef DISCONNECT_NEED_DELAY
#undef DISCONNECT_FLEE_RANGE
#undef DISCONNECT_HOSTILE_RANGE
#undef DISCONNECT_SIGHT
#undef DISCONNECT_ROUTE_MAX
#undef DISCONNECT_FAIL_TIME
#undef DISCONNECT_ROUTE_TRIES
#undef DISCONNECT_THIRSTY
#undef DISCONNECT_HUNGRY
#undef DISCONNECT_COLD
