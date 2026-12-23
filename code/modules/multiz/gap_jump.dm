// Jumping across a gap to the same storey on the other side, and catching an
// edge when a body comes up short or steps off one.
//
// - Jump Across (IC): face open air from solid footing on an upper floor, or
//   from a loft, and leap to the same storey across the gap. A standing jump
//   clears one open tile and a running jump two; great strength adds one. A
//   jump costs stamina, and a broken or missing leg can't jump. A gap one tile
//   wider than you can clear is still worth a try: you come up short and may
//   catch the far edge. Anything wider is refused.
// - Catching an edge needs a free hand and a body able to climb. The chance
//   is lower when running, with broken arms or out of breath. A railing on
//   the far side stops the jump, but it can be caught.
// - Walking (or being shoved) off an upper floor's edge, a body tries to
//   catch the edge it stepped off. A deliberate Jump Down never does.
// - Hanging: move toward the edge (or Climb Up) to pull yourself up, move
//   away (or Let Go / Jump Down) to drop with control. The grip lasts a while
//   and costs stamina; stunned, out of breath or with no hand free, you drop.
// - From a loft, coming up short and catching the far loft's edge hauls you
//   straight up onto it; missing drops you to the room below.

#define GAP_JUMP_MAX 3
#define GAP_JUMP_STAMINA 15
#define GAP_JUMP_STEP_TIME 3
#define EDGE_HANG_GRIP 150
#define EDGE_HANG_CLIMB_TIME 30
#define EDGE_HANG_CLIMB_STAMINA 10

// The edge being held (solid footing) and the open tile hung over. These
// belong to the moment, not the character save.
/mob/living/human/var/tmp/turf/edge_hang_from
/mob/living/human/var/tmp/turf/edge_hang_turf
/mob/living/human/var/tmp/edge_hang_until = 0
/mob/living/human/var/tmp/edge_hang_climbing = FALSE
/mob/living/human/var/tmp/edge_hang_token = 0
/mob/living/human/var/tmp/edge_grab_skip = FALSE

// Probes set this to TRUE or FALSE to fix the catch roll; null rolls.
var/edge_grab_roll

/// Returns the lower turf something on open turf T drops to, or null.
/proc/edge_drop_below(turf/T)
	if (!T)
		return null
	if (istype(T, /turf/floor/broken_floor))
		var/turf/floor/broken_floor/hole = T
		return hole.push_dir ? null : locate(T.x, T.y, T.z - 1)
	var/level = multiz_level_below(T.z)
	return level ? locate(T.x, T.y, level) : null

/// Returns H's stamina now, or 0.
/proc/edge_stamina(mob/living/human/H)
	var/list/stamina = H && islist(H.stats) ? H.stats["stamina"] : null
	return islist(stamina) && stamina.len ? stamina[1] : 0

/// Takes amount of stamina from H, never below zero.
/proc/edge_spend_stamina(mob/living/human/H, amount)
	var/list/stamina = H && islist(H.stats) ? H.stats["stamina"] : null
	if (islist(stamina) && stamina.len)
		stamina[1] = max(0, stamina[1] - amount)

// A stat coefficient kept to a sane range; 1 when the stat is missing.
/// Returns H's statname coefficient clamped between low and high.
/proc/edge_stat_coeff(mob/living/human/H, statname, low = 0.5, high = 2)
	var/coeff = H.getStatCoeff(statname)
	return clamp(coeff ? coeff : 1, low, high)

/// Returns the percent chance H catches an edge now, or 0 when H can't.
/proc/edge_grab_chance(mob/living/human/H, running = FALSE)
	if (!istype(H) || ledge_climber_problem(H))
		return 0
	var/chance = (running ? 65 : 85) * edge_stat_coeff(H, "dexterity", 0.5, 1.3)
	for (var/part in list("l_arm", "r_arm", "l_hand", "r_hand"))
		var/obj/item/organ/external/O = H.get_organ(part)
		if (!O || O.is_broken())
			chance -= 20
	var/list/stamina = H.stats["stamina"]
	if (islist(stamina) && stamina.len >= 2 && stamina[2] && stamina[1] < stamina[2] * 0.15)
		chance /= 2
	return clamp(round(chance), 5, 95)

/// Rolls whether H catches an edge. Returns TRUE on a catch.
/proc/edge_grab_succeeds(mob/living/human/H, running = FALSE)
	if (!edge_grab_chance(H, running))
		return FALSE
	if (!isnull(edge_grab_roll))
		return edge_grab_roll
	return prob(edge_grab_chance(H, running))

//////// Catching the edge you walked off ////////

// Called by fall_to_lower_level before an uncontrolled drop. old_loc is where
// the body stepped from. Returns TRUE when the body keeps its place on the
// open tile: it caught the edge, or it already hangs there.
/// Tries to catch the edge this human just stepped off. Returns TRUE when they hang on instead of falling.
/mob/living/human/proc/edge_grab_on_walk_off(turf/old_loc)
	if (edge_hang_from)
		return edge_hang_turf == loc
	if (edge_grab_skip || !isturf(loc) || !isturf(old_loc) || old_loc.z != z || get_dist(old_loc, loc) != 1)
		return FALSE
	if (edge_open_air(old_loc) || !ledge_landing_clear(old_loc, TRUE))
		return FALSE
	if (ledge_climber_problem(src))
		return FALSE
	if (!edge_grab_succeeds(src, m_intent == "run"))
		to_chat(src, SPAN_DANGER("You grab at the edge and miss!"))
		return FALSE
	edge_hang_start(old_loc, loc)
	visible_message(SPAN_WARNING("[src] slips off the edge and catches it!"), SPAN_WARNING("You slip off the edge and catch it! Move toward it to climb up, or away to let go."))
	return TRUE

//////// Hanging ////////

/// Starts this human hanging from edge over the open tile over.
/mob/living/human/proc/edge_hang_start(turf/edge, turf/over)
	edge_hang_from = edge
	edge_hang_turf = over
	edge_hang_climbing = FALSE
	edge_hang_until = world.time + round(EDGE_HANG_GRIP * edge_stat_coeff(src, "strength"))
	var/toward = get_dir(over, edge)
	if (toward)
		set_dir(toward)
	addtimer(CALLBACK(src, PROC_REF(edge_hang_watch), ++edge_hang_token), 10)

/// Lets go of the edge state without moving this human.
/mob/living/human/proc/edge_hang_clear()
	edge_hang_from = null
	edge_hang_turf = null
	edge_hang_climbing = FALSE
	edge_hang_token++

// Why the grip fails now, or null while it holds.
/// Returns the reason this human loses their grip on the edge, or null.
/mob/living/human/proc/edge_hang_slip_reason()
	if (stat || lying || weakened || stunned || paralysis || restrained() || buckled)
		return "You lose your grip!"
	if (!has_empty_hand())
		return "With no hand free, you lose your grip!"
	if (!edge_hang_from || edge_open_air(edge_hang_from) || edge_hang_from.density)
		return "The edge gives way under your hand!"
	if (!edge_hang_climbing && world.time >= edge_hang_until)
		return "Your grip gives out!"
	if (edge_stamina(src) <= 0)
		return "Too tired to hold on, you let go!"
	return null

/// Once a second while hanging: holding on costs stamina, and a failed grip drops this human.
/mob/living/human/proc/edge_hang_watch(token)
	if (token != edge_hang_token || !edge_hang_from || QDELETED(src))
		return
	if (loc != edge_hang_turf)
		edge_hang_clear() // Moved off by other means.
		return
	var/why = edge_hang_slip_reason()
	if (why)
		edge_hang_drop(why)
		return
	if (!edge_hang_climbing)
		edge_spend_stamina(src, 1)
	addtimer(CALLBACK(src, PROC_REF(edge_hang_watch), token), 10)

// Drops from the edge to the level below. controlled is a deliberate let go,
// which lands like Jump Down.
/// Drops this human from the edge they hang from. Returns TRUE when they dropped.
/mob/living/human/proc/edge_hang_drop(why, controlled = FALSE)
	var/turf/over = edge_hang_turf
	if (!over)
		return FALSE
	edge_hang_clear()
	if (loc != over)
		return FALSE
	if (why)
		to_chat(src, controlled ? SPAN_NOTICE(why) : SPAN_DANGER(why))
	if (!controlled)
		visible_message(SPAN_DANGER("[src] loses hold of the edge and falls!"))
	var/turf/below = edge_drop_below(over)
	if (!below)
		return FALSE
	if (controlled)
		jump_down_edge_target = over
	fall_to_lower_level(below, istype(over, /turf/floor/broken_floor))
	jump_down_edge_target = null
	return TRUE

/// Pulls this human up from the edge they hang from onto it. Returns TRUE when they made it.
/mob/living/human/proc/edge_hang_climb()
	if (!edge_hang_from || edge_hang_climbing || !may_do_after)
		return FALSE
	var/turf/edge = edge_hang_from
	var/turf/over = edge_hang_turf
	if (!ledge_landing_clear(edge, FALSE, TRUE))
		to_chat(src, SPAN_WARNING("Something up there is in the way."))
		return FALSE
	if (edge_stamina(src) < EDGE_HANG_CLIMB_STAMINA)
		to_chat(src, SPAN_WARNING("You're too tired to pull yourself up."))
		return FALSE
	edge_spend_stamina(src, EDGE_HANG_CLIMB_STAMINA)
	edge_hang_climbing = TRUE
	visible_message(SPAN_NOTICE("[src] pulls up onto the edge."), SPAN_NOTICE("You start pulling yourself up..."))
	var/time = round(EDGE_HANG_CLIMB_TIME / edge_stat_coeff(src, "strength"))
	var/datum/storey_climb/by_hand/climb = hand_climb(get_dir(over, edge), TRUE, time, 0, HAND_CLIMB_LOW)
	var/climbed = do_after(src, time, over)
	if (edge_hang_from != edge)
		hand_climb_back(climb)
		return FALSE // Dropped while climbing.
	edge_hang_climbing = FALSE
	if (!climbed || loc != over)
		hand_climb_back(climb)
		return FALSE
	if (!ledge_landing_clear(edge, FALSE, TRUE) || (map && map.check_caribbean_block(src, edge)) || !persistence_movement_allowed(src, edge))
		to_chat(src, SPAN_WARNING("You can't climb up there right now."))
		hand_climb_back(climb)
		return FALSE
	edge_hang_clear()
	if (trench_climb_place(src, edge, climb))
		visible_message(SPAN_NOTICE("[src] climbs up onto the edge."), SPAN_NOTICE("You climb up onto the edge."))
		return TRUE
	// Could not get up after all: nothing holds a body over open air.
	var/turf/below = edge_drop_below(over)
	if (below && loc == over)
		fall_to_lower_level(below, istype(over, /turf/floor/broken_floor))
	return FALSE

// A movement key while hanging: toward the edge climbs, away lets go.
/// Handles a movement key in direct while this human hangs from an edge.
/mob/living/human/proc/edge_hang_move(direct)
	set waitfor = FALSE
	if (!edge_hang_from || edge_hang_climbing)
		return
	var/toward = get_dir(edge_hang_turf, edge_hang_from)
	if (direct & toward)
		edge_hang_climb()
	else if (direct & turn(toward, 180))
		edge_hang_drop("You let go.", TRUE)
	else
		to_chat(src, SPAN_WARNING("You hang from the edge. Move toward it to climb up, or away to let go."))

/// Drops from the edge you hang from, landing as a controlled jump.
/mob/living/human/verb/let_go_of_edge()
	set name = "Let Go"
	set category = "IC"
	set desc = "Let go of the edge you hang from and drop to the level below."
	if (!edge_hang_from)
		to_chat(src, SPAN_WARNING("You aren't hanging from anything."))
		return
	edge_hang_drop("You let go.", TRUE)

//////// Jump Across ////////

/// Returns how many open tiles H can clear in one jump right now.
/proc/gap_jump_reach(mob/living/human/H)
	. = H.m_intent == "run" ? 2 : 1
	if (H.getStatCoeff("strength") >= 1.5)
		.++
	. = min(., GAP_JUMP_MAX)

/// Returns the reason H can't jump across right now, or null.
/proc/gap_jump_problem(mob/living/human/H)
	if (!istype(H) || !isturf(H.loc) || H.stat || !H.canmove || H.incapacitated())
		return "You can't jump right now."
	if (H.edge_hang_from)
		return "You're hanging from an edge. Climb up or let go."
	if (H.lying || H.restrained() || H.buckled || H.climbed_tree || H.vehicle_deck || H.jump_down_edge_target || H.lower_level_fall)
		return "You can't jump from here."
	if (H.pulling || H.pulledby)
		return "You can't jump while pulling something or being pulled."
	for (var/part in list("l_leg", "r_leg", "l_foot", "r_foot"))
		var/obj/item/organ/external/O = H.get_organ(part)
		if (!O || O.is_broken())
			return "You can't jump on a broken or missing leg."
	if (edge_stamina(H) < GAP_JUMP_STAMINA)
		return "You're too tired to jump."
	if (persistence_save_in_progress)
		return "You can't jump while the world is saving."
	return null

/// Returns TRUE when T is open to jump over on storey (0: an upper floor's open air).
/proc/gap_jump_open(turf/T, storey)
	if (!T || T.density)
		return FALSE
	if (storey > 0)
		return !loft_at(T, storey)
	return edge_open_air(T)

/// Returns TRUE when H can land on T on storey.
/proc/gap_jump_footing(turf/T, mob/living/human/H, storey)
	if (!T || (map && map.check_caribbean_block(H, T)) || !persistence_movement_allowed(H, T))
		return FALSE
	if (storey > 0)
		return !!loft_walkable(T, H, storey)
	return !edge_open_air(T) && ledge_landing_clear(T, FALSE, TRUE)

// What a jump from H toward direction does: list(outcome, turf, edge) where
// outcome is "land" (turf: the far side), "catch" (turf: the last open tile,
// edge: the far side to catch) or "slam" (turf: the last open tile, edge:
// what stopped the jump). Null, with why[1] saying why, when there is no jump.
/// Returns what a jump across from H toward direction would do, or null. Fills why with the reason.
/proc/gap_jump_plan(mob/living/human/H, direction, list/why)
	. = null
	var/problem = gap_jump_problem(H)
	var/storey = (!problem && H.loft_floor) ? H.loft_floor.storey : 0
	var/turf/here = problem ? null : get_turf(H)
	if (!problem && !(direction in cardinal))
		problem = "Face straight across the gap."
	if (!problem && storey < 0)
		problem = "There's no room to jump here."
	if (!problem && !storey && edge_open_air(here))
		problem = "You need solid footing to jump from."
	if (!problem)
		var/reach = gap_jump_reach(H)
		var/turf/prev = here
		var/list/gaps = list()
		problem = "There's nothing to land on within jumping distance."
		for (var/i = 1 to GAP_JUMP_MAX + 2)
			var/turf/T = get_step(prev, direction)
			if (!T)
				break
			var/blocked = storey > 0 ? storey_fitting_edge_blocks(prev, T, storey) : (railing_climb_delay(prev, direction, H) || railing_climb_delay(T, turn(direction, 180), H))
			if (!blocked && gap_jump_open(T, storey))
				if ((map && map.check_caribbean_block(H, T)) || !persistence_movement_allowed(H, T))
					problem = "You can't jump there right now."
					break
				gaps += T
				prev = T
				continue
			if (!gaps.len)
				problem = blocked ? "Something is in the way." : "There is no gap to jump across there."
				break
			if (gaps.len > reach + 1)
				problem = "That's too far to jump. You can clear [reach] open tile\s[H.m_intent == "run" ? "" : "; run to jump farther"]."
				break
			var/turf/last = gaps[gaps.len]
			var/footing = gap_jump_footing(T, H, storey)
			if (footing && !blocked && gaps.len <= reach)
				return list("land", T, null)
			if (footing)
				return list("catch", last, T) // One tile short, or a railing to catch.
			return list("slam", last, T)
	if (islist(why))
		why.Cut()
		why += problem

/// Leaps across the gap this human faces.
/mob/living/human/verb/jump_across()
	set name = "Jump Across"
	set category = "IC"
	set desc = "Face open air and leap to the same floor on the other side. Run to jump farther; keep a hand free to catch the edge if you come up short."
	try_jump_across(dir)

/// Tries to jump across the gap in direction. Returns TRUE when this human jumped.
/mob/living/human/proc/try_jump_across(direction)
	var/list/why = list()
	var/list/plan = gap_jump_plan(src, direction, why)
	if (!plan)
		to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't jump across here."))
		return FALSE
	var/outcome = plan[1]
	var/turf/T = plan[2]
	var/turf/edge = plan[3]
	var/storey = loft_floor ? loft_floor.storey : 0
	var/running = m_intent == "run"
	var/time = GAP_JUMP_STEP_TIME * get_dist(get_turf(src), T)
	set_dir(direction)
	edge_spend_stamina(src, GAP_JUMP_STAMINA)
	switch (outcome)
		if ("land")
			visible_message(SPAN_NOTICE("[src] leaps across the gap!"), SPAN_NOTICE("You leap across the gap and land on the other side."))
			gap_jump_arrive(T, storey, time)
		if ("catch")
			if (edge_grab_succeeds(src, running))
				gap_jump_catch(T, edge, storey, time)
			else
				visible_message(SPAN_DANGER("[src] leaps, comes up short and misses the edge!"), SPAN_DANGER("You come up short and miss the edge!"))
				gap_jump_fall(T, storey)
		if ("slam")
			visible_message(SPAN_DANGER("[src] leaps and slams into [edge]!"), SPAN_DANGER("You slam into [edge] and fall!"))
			apply_damage(rand(2, 6), BRUTE, "chest")
			gap_jump_fall(T, storey)
	return TRUE

/// Lands this human on T, on storey, after a jump that took time.
/mob/living/human/proc/gap_jump_arrive(turf/T, storey, time)
	if (storey > 0)
		var/obj/structure/loft/L = loft_walkable(T, src, storey)
		if (!L)
			return gap_jump_fall(T, storey)
		loft_floor = L
		loft_glide_to(T, time)
		L.storey_stepped(src)
		loft_wall_sight_update()
		loft_under_sight_update()
		return TRUE
	loft_glide_to(T, time)
	return loc == T

// Short by a tile: hang over the last open tile from the far edge. From a
// loft, the catch hauls the jumper straight up if they have the breath.
/// Catches the far edge after a short jump to T, hanging from it (or climbing straight onto a loft).
/mob/living/human/proc/gap_jump_catch(turf/T, turf/edge, storey, time)
	if (storey > 0)
		if (edge_stamina(src) < EDGE_HANG_CLIMB_STAMINA)
			visible_message(SPAN_DANGER("[src] catches the edge of the loft but can't hold on!"), SPAN_DANGER("You catch the edge but you're too tired to haul yourself up!"))
			return gap_jump_fall(T, storey)
		edge_spend_stamina(src, EDGE_HANG_CLIMB_STAMINA)
		visible_message(SPAN_WARNING("[src] comes up short, catches the edge of the loft and hauls up!"), SPAN_WARNING("You come up short, catch the edge and haul yourself up!"))
		return gap_jump_arrive(edge, storey, time + GAP_JUMP_STEP_TIME)
	edge_hang_start(edge, T)
	loft_glide_to(T, time)
	if (loc != T)
		edge_hang_clear()
		return FALSE
	visible_message(SPAN_WARNING("[src] comes up short and catches the far edge!"), SPAN_WARNING("You come up short and catch the edge! Move toward it to climb up, or away to let go."))
	return TRUE

/// Drops this human over T after a jump that fell short.
/mob/living/human/proc/gap_jump_fall(turf/T, storey)
	if (storey > 0)
		loft_leave(T, "jump")
		if (loc == T)
			resolve_lower_level_impact(T, storey, FALSE)
		return FALSE
	edge_grab_skip = TRUE
	forceMove(T)
	edge_grab_skip = FALSE
	return FALSE

#undef GAP_JUMP_MAX
#undef GAP_JUMP_STAMINA
#undef GAP_JUMP_STEP_TIME
#undef EDGE_HANG_GRIP
#undef EDGE_HANG_CLIMB_TIME
#undef EDGE_HANG_CLIMB_STAMINA
