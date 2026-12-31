// Cooperative mining: multiple miners swinging pickaxes at the same rock wall,
// gallery rock face, mountain seam, rich province seam, quarry cluster, rocky
// floor or boulder pool their work rates (1 / solo_delay per tick) into one
// shared progress total. Progress bars and the context WORK display stay in
// step across the crew; if one miner steps away, the rest keep the progress
// already chipped out, and when the rock gives way only one load is produced.

// Lazy runtime registry of active non-wall cooperative mining sessions, keyed
// by site string. Cleared back to null whenever the last session ends.
var/global/list/coop_mining_sessions

/// Synchronizes a miner's progress bar with shared cooperative progress (0..1).
/datum/pickaxe_mining_action/sync_coop_progressbar(progress, start_time)
	if (!progressbar || QDELETED(progressbar))
		return
	var/p = clamp(progress, 0.01, 1)
	var/elapsed = max(0.1, world.time - start_time)
	progressbar.goal = max(0.1, elapsed / p)

/// Returns TRUE when candidate_tool has a higher mining tier than current_tool (e.g. steel-or-better for deep pitchblende).
/datum/pickaxe_mining_action/coop_pickaxe_upgrades(obj/item/candidate_tool, obj/item/current_tool)
	if (!candidate_tool || QDELETED(candidate_tool))
		return FALSE
	if (!current_tool || QDELETED(current_tool))
		return TRUE
	if (is_steel_or_better_pickaxe(candidate_tool) && !is_steel_or_better_pickaxe(current_tool))
		return TRUE
	return FALSE

/// Credits an assisting miner with proportional tool wear, strength training and stamina recovery when a rock breaks.
/datum/pickaxe_mining_action/coop_on_assisted_finish(mob/living/human/finisher, target_label = "the rock")
	if (!actor || QDELETED(actor) || actor.incapacitated())
		return
	if (tool && !QDELETED(tool) && tool.loc == actor)
		tool_apply_work_wear(tool, clamp(coop_contributed, 0.25, 1), actor)
	actor.adaptStat("strength", min(coop_contributed, 1))
	resource_work_finished(actor)
	if (finisher && finisher != actor)
		to_chat(actor, SPAN_NOTICE("Together with [finisher], you break through [target_label]."))

// ============================================================
// Generic cooperative mining worker context (/datum/pickaxe_mining_action/coop)
// Used by rock faces, rock steps, mountain seams, rich seams, quarry clusters,
// rocky mining floors and surface boulders via do_after(..., mining_context = coop).
// ============================================================

/datum/pickaxe_mining_action/coop
	var/session_key = null
	var/atom/coop_target = null // holder
	var/expected_storey = 0
	var/check_facing = FALSE
	var/expected_dir = 0
	var/joined_existing = FALSE
	var/crew_has_steel_pick = FALSE
	var/crew_recognizes_uranium = FALSE

/// Builds a coordinate-and-storey key for a cooperative mining site without raw ref strings.
/proc/coop_mining_site_key(kind, atom/target, extra = null)
	var/turf/T = get_turf(target)
	if (!T)
		return null
	var/s = isturf(target) ? 0 : storey_of_own(target)
	return isnull(extra) ? "[kind]:[T.x],[T.y],[T.z]:[s]" : "[kind]:[T.x],[T.y],[T.z]:[s]:[extra]"

/// Returns the active lead worker for session key (matching target when given), or null.
/proc/coop_mining_lead(key, atom/target = null)
	if (!key || !coop_mining_sessions)
		return null
	var/datum/pickaxe_mining_action/coop/lead = coop_mining_sessions[key]
	if (!istype(lead) || lead.committed || !islist(lead.coop_crew) || !lead.coop_crew.len)
		coop_mining_sessions -= key
		if (!length(coop_mining_sessions))
			coop_mining_sessions = null
		return null
	if (target && lead.coop_target != target)
		return null
	return lead

/// Returns TRUE when an uncommitted cooperative mining session is currently running at key.
/proc/coop_mining_active(key, atom/target = null)
	return !isnull(coop_mining_lead(key, target))

/// Returns TRUE when H is already one of the miners in session key.
/proc/coop_mining_has_actor(key, mob/living/human/H, atom/target = null)
	var/datum/pickaxe_mining_action/coop/lead = coop_mining_lead(key, target)
	if (!lead || !H)
		return FALSE
	for (var/datum/pickaxe_mining_action/W in lead.coop_crew)
		if (W && W.actor == H)
			return TRUE
	return FALSE

/// Returns TRUE when H can start or join the cooperative mining session at key on target.
/proc/coop_mining_can_join(key, mob/living/human/H, atom/target = null)
	if (!key || !istype(H) || H.pickaxe_mining_action || !H.may_do_after || !H.pickaxe_mining_ready())
		return FALSE
	if (coop_mining_sessions && coop_mining_sessions[key])
		var/datum/pickaxe_mining_action/coop/existing = coop_mining_lead(key, null)
		if (existing)
			if (target && existing.coop_target != target)
				return FALSE
			if (existing.committed || existing.coop_finished || !existing.coop_can_join(H))
				return FALSE
	return TRUE

/// Enrolls H with tool P on target into session key for solo_duration ticks and returns the worker context.
/proc/coop_mining_join(key, mob/living/human/H, obj/item/P, atom/target, solo_duration, need_active_hand = TRUE, lock_facing = FALSE)
	if (!key || !istype(H) || !target)
		return null
	var/datum/pickaxe_mining_action/coop/W = new
	W.session_key = key
	W.actor = H
	W.coop_target = target
	W.tool = P
	W.origin = H.loc
	W.sx = H.step_x
	W.sy = H.step_y
	W.active_tool = need_active_hand
	W.expected_storey = storey_of(H)
	W.check_facing = lock_facing
	W.expected_dir = H.dir
	H.pickaxe_mining_action = W
	var/datum/pickaxe_mining_action/coop/lead = coop_mining_lead(key, target)
	if (lead && !lead.committed && !lead.coop_finished && lead.coop_can_join(H))
		W.joined_existing = TRUE
		lead.coop_add_worker(W)
	else
		W.coop_lead = W
		W.coop_crew = list(W)
		W.coop_last_tick = world.time
		LAZYSET(coop_mining_sessions, key, W)
	W.coop_begin_wait(solo_duration)
	return W

/datum/pickaxe_mining_action/coop/coop_work_target()
	return coop_target

/datum/pickaxe_mining_action/coop/physical_valid(mob/user, atom/target)
	if (!actor || user != actor || target != coop_target || !coop_target || QDELETED(coop_target))
		return FALSE
	if (!coop_lead || coop_lead.committed || !islist(coop_lead.coop_crew) || !(src in coop_lead.coop_crew))
		return FALSE
	if (!session_key || !coop_mining_sessions || coop_mining_sessions[session_key] != coop_lead)
		return FALSE
	if (actor.pickaxe_mining_action != src || !actor.pickaxe_mining_ready())
		return FALSE
	if (actor.loc != origin || actor.step_x != sx || actor.step_y != sy)
		return FALSE
	if (check_facing && actor.dir != expected_dir)
		return FALSE
	if (storey_of(actor) != expected_storey)
		return FALSE
	if (!tool || QDELETED(tool) || tool.loc != actor || (actor.l_hand != tool && actor.r_hand != tool))
		return FALSE
	if (active_tool && actor.get_active_hand() != tool)
		return FALSE
	if (!within_reach(actor, coop_target) || committed)
		return FALSE
	return TRUE

/datum/pickaxe_mining_action/coop/valid(mob/user, atom/target)
	if (!physical_valid(user, target))
		return FALSE
	var/datum/pickaxe_mining_action/lead = coop_lead
	if (wait_started)
		lead.coop_step(src)
		if (lead.coop_finished)
			return !lead.coop_had_helpers
		if (lead.coop_had_helpers || joined_existing)
			sync_coop_progressbar(lead.coop_progress, coop_started_at)
		return TRUE
	if (lead.coop_finished)
		return lead.coop_finisher == src
	return TRUE

/// Evaluates wait completion after do_after() returns; returns TRUE only for the single worker that should commit the yield.
/datum/pickaxe_mining_action/coop/proc/finish_wait(do_after_done)
	if (do_after_done)
		coop_note_natural_finish()
	else if (coop_won())
		do_after_done = TRUE
	if (!do_after_done || !valid(actor, coop_target))
		return FALSE
	var/datum/pickaxe_mining_action/coop/lead = coop_lead
	if (!istype(lead) || lead.committed)
		return FALSE
	coop_seal_crew()
	committed = TRUE
	lead.committed = TRUE
	lead.coop_finished = TRUE
	crew_has_steel_pick = is_steel_or_better_pickaxe(tool)
	crew_recognizes_uranium = ishuman(actor) && uranium_miner_recognizes(actor)
	if (islist(lead.coop_crew))
		for (var/datum/pickaxe_mining_action/coop/W in lead.coop_crew)
			if (!W || W == src)
				continue
			if (W.actor && !W.actor.incapacitated() && W.tool && !QDELETED(W.tool) && W.tool.loc == W.actor)
				if (is_steel_or_better_pickaxe(W.tool))
					crew_has_steel_pick = TRUE
				if (coop_pickaxe_upgrades(W.tool, coop_best_tool || tool))
					coop_best_tool = W.tool
				if (ishuman(W.actor) && uranium_miner_recognizes(W.actor))
					crew_recognizes_uranium = TRUE
	return TRUE

/// Credits assisting miners by their share of the work and closes the session. Call only once the work has succeeded.
/// The flags match what the finishing miner gets at that site, so helpers never earn more than working alone would.
/datum/pickaxe_mining_action/coop/proc/reward_helpers(target_label = "the rock", apply_wear = TRUE, strength_practice = TRUE, stamina_paid = TRUE)
	var/datum/pickaxe_mining_action/coop/lead = coop_lead
	if (!istype(lead) || !islist(lead.coop_crew))
		return
	for (var/datum/pickaxe_mining_action/coop/W in lead.coop_crew)
		if (!W || W == src)
			continue
		if (W.actor && !QDELETED(W.actor) && !W.actor.incapacitated())
			if (apply_wear && W.tool && !QDELETED(W.tool) && W.tool.loc == W.actor)
				tool_apply_work_wear(W.tool, clamp(W.coop_contributed, 0.25, 1), W.actor)
			if (strength_practice)
				W.actor.adaptStat("strength", min(W.coop_contributed, 1))
			if (stamina_paid)
				resource_work_finished(W.actor)
			if (actor && W.actor != actor)
				to_chat(W.actor, SPAN_NOTICE("Together with [actor], you finish working [target_label]."))
		W.committed = TRUE
	if (session_key && coop_mining_sessions && coop_mining_sessions[session_key] == lead)
		coop_mining_sessions -= session_key
		if (!length(coop_mining_sessions))
			coop_mining_sessions = null

/// Returns the highest-tier pickaxe used by the finishing crew, falling back to fallback_tool.
/datum/pickaxe_mining_action/coop/proc/best_pickaxe(obj/item/fallback_tool = null)
	return coop_best_tool || fallback_tool || tool

/datum/pickaxe_mining_action/coop/release()
	if (work_animation)
		work_animation.stop()
		work_animation = null
	if (progressbar)
		qdel(progressbar)
		progressbar = null
	if (wait_started && actor && actor.pickaxe_mining_action == src)
		wait_started = FALSE
		if (wait_repeat_lock)
			wait_repeat_lock = FALSE
			actor.may_do_after = TRUE
		actor.survival_action_finished(wait_workload)
		wait_workload = 0
	if (actor && actor.pickaxe_mining_action == src)
		actor.pickaxe_mining_action = null
	var/datum/pickaxe_mining_action/coop/lead = coop_lead
	if (istype(lead))
		if (!committed && !lead.committed)
			lead.coop_step()
			if (islist(lead.coop_crew))
				lead.coop_crew -= src
			if (lead == src)
				var/datum/pickaxe_mining_action/coop/next_lead = null
				if (islist(coop_crew))
					for (var/datum/pickaxe_mining_action/coop/W in coop_crew)
						if (W && W != src && W.actor && !W.committed)
							next_lead = W
							break
				if (next_lead)
					next_lead.coop_crew = coop_crew
					next_lead.coop_progress = (coop_finisher == src) ? min(coop_progress, 0.999) : coop_progress
					next_lead.coop_last_tick = coop_last_tick
					next_lead.coop_finished = (coop_finisher == src) ? FALSE : coop_finished
					next_lead.coop_finisher = (coop_finisher == src) ? null : coop_finisher
					next_lead.coop_had_helpers = TRUE
					for (var/datum/pickaxe_mining_action/coop/member in next_lead.coop_crew)
						if (member)
							member.coop_lead = next_lead
					if (session_key && coop_mining_sessions && coop_mining_sessions[session_key] == src)
						coop_mining_sessions[session_key] = next_lead
				else if (session_key && coop_mining_sessions && coop_mining_sessions[session_key] == src)
					coop_mining_sessions -= session_key
					if (!length(coop_mining_sessions))
						coop_mining_sessions = null
			else
				if (lead.coop_finisher == src)
					lead.coop_finished = FALSE
					lead.coop_finisher = null
					lead.coop_progress = min(lead.coop_progress, 0.999)
				if (!islist(lead.coop_crew) || !lead.coop_crew.len)
					if (session_key && coop_mining_sessions && coop_mining_sessions[session_key] == lead)
						coop_mining_sessions -= session_key
						if (!length(coop_mining_sessions))
							coop_mining_sessions = null
		else if (session_key && coop_mining_sessions && coop_mining_sessions[session_key] == lead)
			coop_mining_sessions -= session_key
			if (!length(coop_mining_sessions))
				coop_mining_sessions = null
	actor = null
	coop_target = null
	tool = null
	origin = null
	coop_lead = null
	coop_crew = null
	coop_finisher = null
	coop_best_tool = null
