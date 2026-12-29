// ============================================================
// Research Tree - Active Trials, Soft Competence & Reference-to-Mastery
// ------------------------------------------------------------
// Computes trial odds, handles passive Bench/Desk Props (former AFK
// practice tools), 1-click [Log Findings], 15s [Inspect Nearby Structure],
// Inspired sleep charges, and Reference-to-Mastery crafting directly
// from verified books.
// ============================================================

#define INSPIRED_MAX_CHARGES 5
#define REFERENCE_STUDY_GAIN 0.30
#define REFERENCE_STUDY_TRIVIAL 0.10
#define BODY_SKILL_FLOOR_CAP 30
#define INSPECT_STRUCTURE_TIME 150

/// Returns the expected scholarship competence for node_id under the 4-State Milestone Proof Model.
/proc/expected_competence_for(node_id, mob/living/human/H = null)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return 0
	var/base = SCHOLAR_EXPECTED_PER_ERA * max(0, N.era_tier)
	switch (milestone_state_for(node_id, H))
		if (MILESTONE_SPREADING, MILESTONE_COMMON)
			return 0
		if (MILESTONE_DIFFUSION)
			return max(0, base - 10)
		if (MILESTONE_CONTACT)
			return max(0, base - 20)
	return base

/// Returns this human's highest trained body skill that teaches discipline, or 100 when none is above average.
/mob/living/human/proc/best_body_skill(discipline)
	. = 100
	if (!islist(stats))
		return
	for (var/statname in skill_mastery_disciplines)
		if (skill_mastery_disciplines[statname] != discipline || !islist(stats[statname]))
			continue
		var/value = stats[statname][1]
		if (isnum(value))
			. = max(., value)

/// Returns H's effective competence for node_id (max of scholarship and body-skill floor capped at 30).
/mob/living/human/proc/effective_competence_for(node_id)
	var/disc = node_discipline(node_id)
	var/floor_val = clamp(round((best_body_skill(disc) - 100) / 5), 0, BODY_SKILL_FLOOR_CAP)
	return max(scholar_level(disc), floor_val)

/// Returns the key H's next bench experiment on node_id is recorded under. Failures keep the key, so their lessons count.
/proc/trial_record_key(mob/living/human/H, node_id)
	var/trial_num = islist(H.exp_recipes_credited) ? length(H.exp_recipes_credited[node_id]) + 1 : 1
	return "trial:[node_id]:[trial_num]"

/// Returns how many points this human's scholarship adds to (or takes from) the odds of an experiment on node_id.
/mob/living/human/proc/scholar_odds_shift(node_id)
	return clamp(effective_competence_for(node_id) - expected_competence_for(node_id, src), -SCHOLAR_ODDS_PENALTY, SCHOLAR_ODDS_BONUS)

/// Warns H and returns TRUE when they can't add to the bench's draft now: its groundwork is unknown to them, or the bench is dark.
/obj/structure/research_bench/proc/draft_work_refused(mob/living/human/H)
	if (!H.knows_research_prereqs(assigned_node))
		to_chat(H, SPAN_WARNING("You don't know the groundwork for <b>[get_research_node(assigned_node).name]</b> yet."))
		return TRUE
	return bench_too_dark(H)

/// Warns H and returns TRUE when the bench is too dark to work at.
/obj/structure/research_bench/proc/bench_too_dark(mob/living/human/H)
	if (research_lit())
		return FALSE
	to_chat(H, SPAN_WARNING("It's too dark to work at the bench. Bring a candle, lamp or torch, or wait for daylight."))
	return TRUE

/// Returns the passive trial-odds bonus (percent) from practice props within 2 tiles of the bench.
/obj/structure/research_bench/proc/practice_prop_bonus()
	var/best = 0
	for (var/obj/item/I in range(2, src))
		if (storey_out_of_reach(src, I))
			continue
		if (istype(I, /obj/item/weapon/abacus) || istype(I, /obj/item/weapon/drafting_set))
			best = max(best, 15)
		else if (istype(I, /obj/item/weapon/scholar_practice))
			best = max(best, 10)
	return best

/// Computes experimental trial success odds (5..98%) for H working on node_id at bench B.
/proc/research_trial_odds(mob/living/human/H, obj/structure/research_bench/B, node_id, recipe_path = null)
	if (!istype(H) || !valid_recipe_node_id(node_id))
		return 30
	var/odds = 30
	var/target = max(1, milestone_dp_target(node_id, H))
	var/dp = (B && B.placed_book()) ? B.placed_book().research_ticks(node_id) : 0
	odds += round(40 * clamp(dp / target, 0, 1))
	odds += H.scholar_odds_shift(node_id)
	if (istype(B))
		if (length(B.library_chapters(node_id)))
			odds += 10
		if (B.has_research_instrument(node_id, H))
			odds += 15
		odds += B.practice_prop_bonus()
	if (recipe_path && islist(H.scholar_lessons))
		var/fails = H.scholar_lessons["fail:[recipe_path]"] || 0
		odds += min(20, fails * 10)
	if (H.inspired_charges > 0)
		odds += 10
	if (H.has_amnesia_fog())
		odds -= 25
	return clamp(odds, 5, 98)

/// Grants count Inspired charges (capped at 5) from comfortable sleep.
/mob/living/human/proc/gain_inspired_charges(count)
	if (count <= 0)
		return 0
	var/before = inspired_charges
	inspired_charges = clamp(inspired_charges + round(count), 0, INSPIRED_MAX_CHARGES)
	return inspired_charges - before

/// Consumes one Inspired charge if available. Returns TRUE when a charge was spent.
/mob/living/human/proc/consume_inspired_charge()
	if (inspired_charges <= 0 || inducedSSD || sleeping || stat != CONSCIOUS)
		return FALSE
	inspired_charges--
	return TRUE

/// One-click dump of H's accumulated field_findings into the bench's active draft (zero wait).
/obj/structure/research_bench/proc/log_findings_to_bench(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.incapacitated())
		return 0
	var/obj/item/weapon/book/B = placed_book()
	if (!B || !assigned_node || B.has_research_chapter(assigned_node))
		to_chat(H, SPAN_WARNING("Place a book on the bench and choose an unfinished subject before logging findings."))
		return 0
	if (draft_work_refused(H))
		return 0
	if (!islist(H.field_findings) || !H.field_findings.len)
		to_chat(H, SPAN_NOTICE("You have no unlogged field findings right now."))
		return 0
	var/list/task = research_task_for_node(assigned_node)
	var/list/events = task ? task["events"] : list()
	var/total = 0
	for (var/ev in H.field_findings.Copy())
		if (!(ev in events))
			continue
		var/cap = task["pillar_a_cap"]
		var/target = milestone_dp_target(assigned_node, H)
		var/room = max(0, min(cap, target) - B.research_ticks(assigned_node))
		if (room <= 0)
			continue
		var/amt = H.field_findings[ev]
		H.field_findings -= ev
		var/gain = min(room, max(1, round(amt * 10 * (H.consume_inspired_charge() ? 1.25 : 1))))
		B.add_research_work(assigned_node, gain, FALSE, H)
		total += gain
	if (total > 0)
		B.note_research_access()
		to_chat(H, SPAN_NOTICE("You log your field findings into [B], adding [total] discovery point\s."))
		book_refresh_ui()
	else
		to_chat(H, SPAN_NOTICE("None of your saved findings apply to this subject."))
	return total

/// 15s inspection of a nearby built structure for Pillar C Physical Contact & reverse-engineering DP.
/obj/structure/research_bench/proc/inspect_nearby_structure(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.incapacitated())
		return FALSE
	var/obj/item/weapon/book/B = placed_book()
	if (!B || !assigned_node || B.has_research_chapter(assigned_node))
		to_chat(H, SPAN_WARNING("Place a book on the bench and choose an unfinished subject to inspect for."))
		return FALSE
	if (draft_work_refused(H))
		return FALSE
	var/obj/target = null
	var/already = FALSE
	for (var/obj/O in range(4, src))
		if (O == src || QDELETED(O) || storey_out_of_reach(src, O) || !research_node_makes(assigned_node, O))
			continue
		if (research_inspectable(H, O, assigned_node))
			target = O
			break
		already = TRUE
	if (!target)
		to_chat(H, SPAN_WARNING(already ? "You have already inspected every matching kind of thing within 4 tiles." : "No matching built structure or device is within 4 tiles to inspect. Drag the bench onto yourself to fold it up and carry it to one."))
		return FALSE
	var/started_node = assigned_node
	if (!research_inspection_wait(H, target, src) || QDELETED(src) || !H.Adjacent(src))
		return FALSE
	if (placed_book() != B || assigned_node != started_node || B.has_research_chapter(started_node) || get_dist(src, target) > 4 || storey_out_of_reach(src, target))
		return FALSE
	if (bench_too_dark(H))
		return FALSE
	var/dp = research_inspection_record(H, target, B, started_node)
	book_refresh_ui()
	return dp > 0

/// Returns TRUE when O is one of the things subject node_id makes.
/proc/research_node_makes(node_id, obj/O)
	for (var/ptype in get_node_recipe_paths(node_id))
		if (istype(O, ptype))
			return TRUE
	return FALSE

/// Returns TRUE when O is a thing subject node_id makes, of a kind H has not inspected for it yet.
/proc/research_inspectable(mob/living/human/H, obj/O, node_id)
	if (!research_node_makes(node_id, O))
		return FALSE
	var/list/seen = islist(H.contact_nodes) ? H.contact_nodes[node_id] : null
	return !islist(seen) || !("inspect:[O.type]" in seen)

/// Has H look target over for 15 seconds, the wait tied to anchor. Returns TRUE when they finished and target is still there.
/proc/research_inspection_wait(mob/living/human/H, obj/target, atom/anchor)
	to_chat(H, SPAN_NOTICE("You begin inspecting \the [target] closely..."))
	return do_after(H, INSPECT_STRUCTURE_TIME, anchor) && !QDELETED(target) && !H.incapacitated()

/// Writes H's inspection of target into book B. Returns the discovery points gained.
/proc/research_inspection_record(mob/living/human/H, obj/target, obj/item/weapon/book/B, node_id)
	. = note_physical_contact(H, B, node_id, "inspect:[target.type]")
	to_chat(H, SPAN_NOTICE("You sketch notes from \the [target][. > 0 ? ", gaining [.] discovery point\s" : ""]."))

/// Active Pillar B bench experiment unlocking Discovery Points from 0 DP on any Frontier node.
/obj/structure/research_bench/proc/run_experimental_trial(mob/living/human/H)
	if (!istype(H) || !H.Adjacent(src) || H.incapacitated())
		return FALSE
	var/obj/item/weapon/book/B = placed_book()
	if (!B || !assigned_node || B.has_research_chapter(assigned_node))
		to_chat(H, SPAN_WARNING("Place a book on the bench and choose an unfinished subject to experiment on."))
		return FALSE
	if (draft_work_refused(H))
		return FALSE
	var/started_node = assigned_node
	var/list/task = research_task_for_node(started_node)
	var/b_cap = task ? task["pillar_b_cap"] : 50
	var/b_used = islist(H.exp_pillar_b_dp) ? (H.exp_pillar_b_dp[started_node] || 0) : 0
	if (b_used >= b_cap)
		to_chat(H, SPAN_WARNING("You have reached the [b_cap]-point trial limit for <b>[get_research_node(started_node).name]</b>. Use Log Findings, Inspect Nearby Structure, samples or prototypes for the rest."))
		return FALSE
	var/rkey = trial_record_key(H, started_node)
	var/odds = research_trial_odds(H, src, started_node, rkey)
	to_chat(H, SPAN_NOTICE("You begin an experimental trial for <b>[get_research_node(started_node).name]</b> ([odds]% odds)..."))
	if (!do_after(H, 60, src) || QDELETED(src) || !H.Adjacent(src) || H.incapacitated())
		return FALSE
	if (placed_book() != B || assigned_node != started_node || B.has_research_chapter(started_node))
		return FALSE
	if (bench_too_dark(H))
		return FALSE
	var/ok = prob(odds)
	var/dp = note_experimental_craft(H, B, started_node, rkey, ok)
	if (ok)
		to_chat(H, SPAN_NOTICE("Your trial succeeds[dp > 0 ? ", adding [dp] discovery point\s" : ""]."))
	else
		to_chat(H, SPAN_WARNING("Your trial falls short[dp > 0 ? ", still teaching [dp] discovery point\s" : ""]."))
	book_refresh_ui()
	return dp > 0

/// Credits Reference-to-Mastery study progress when crafting directly from a verified book.
/mob/living/human/proc/note_reference_craft(node_id, trivial = FALSE, foreign_lang = FALSE)
	if (!map?.book_research_enabled() || !valid_recipe_node_id(node_id) || knows_recipe_node(node_id))
		return FALSE
	var/gain = (trivial || foreign_lang) ? REFERENCE_STUDY_TRIVIAL : REFERENCE_STUDY_GAIN
	var/next_frac = study_fraction(node_id) + gain
	if (next_frac >= 1)
		if (learn_recipe_node(node_id))
			to_chat(src, SPAN_NOTICE("By crafting from the book, you master <b>[get_research_node(node_id).name]</b>."))
			return TRUE
	note_study_progress(node_id, next_frac)
	to_chat(src, SPAN_NOTICE("Working from the book sharpens your grasp of <b>[get_research_node(node_id).name]</b> ([study_percent(node_id)]%)."))
	return TRUE

#undef INSPIRED_MAX_CHARGES
#undef REFERENCE_STUDY_GAIN
#undef REFERENCE_STUDY_TRIVIAL
#undef BODY_SKILL_FLOOR_CAP
#undef INSPECT_STRUCTURE_TIME
