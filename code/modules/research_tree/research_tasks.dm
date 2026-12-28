// ============================================================
// Research Tree - Unified Zero-Timer Active Discovery Engine
// ------------------------------------------------------------
// Covers all 184 nodes across Eras 0-9 via proc-built lazy tables
// (zero eager global lists). Drives the 4-State Milestone Proof Model
// and the 4 unified active pillars:
//   A. Practical Deeds & Fieldwork (note_research_event -> draft / field_findings)
//   B. Experimental Builds (distinct recipes from 0 DP, capped)
//   C. Reverse-Engineering & Physical Contact (+35 DP/kind, set-union Compare Notes)
//   D. Capstone Physical Proof (bills + live demonstration / 60s observation)
// ============================================================

#define MILESTONE_FRONTIER 0
#define MILESTONE_CONTACT 1
#define MILESTONE_DIFFUSION 2
#define MILESTONE_SPREADING 3
#define MILESTONE_COMMON 4

#define PILLAR_A_STD_CAP 75
#define PILLAR_A_CAP_CAP 70
#define PILLAR_B_STD_CAP 50
#define PILLAR_B_CAP_CAP 60
#define PILLAR_B_RECIPE_DP 15
#define PILLAR_B_TRIVIAL_DP 5
#define PILLAR_B_FAIL_DP 5
#define PILLAR_B_FAIL_MAX 15
#define PILLAR_C_KIND_DP 35
#define PILLAR_C_CAP_SHARE 0.70
#define COMPARE_NOTES_UNION_BONUS 15

#define CHAPTER_POINTS_KEPT 50 // how long chapter_points_needed() keeps an answer, in deciseconds
#define RESEARCH_DP_STD_FRONTIER 100
#define RESEARCH_DP_CAP_FRONTIER 150
#define RESEARCH_DP_STD_DIFFUSION 65
#define RESEARCH_DP_CAP_DIFFUSION 90
#define RESEARCH_DP_STD_SPREADING 40
#define RESEARCH_DP_CAP_SPREADING 50

#define FIELD_FINDINGS_MAX_KEYS 64
#define DIFFUSION_MIN_COPY_DIST 30
#define DIFFUSION_MIN_HOURS_DS (6 * 36000)

/mob/living/human
	var/list/field_findings = null // bounded <= 64 event_id -> amount for 1-click [Log Findings]
	var/list/contact_nodes = null // node_id -> list of distinct physical contact kinds
	var/list/exp_recipes_credited = null // node_id -> list of distinct Pillar B recipe keys credited
	var/list/exp_fail_dp = null // node_id -> Pillar B failure DP credited (capped at PILLAR_B_FAIL_MAX)
	var/list/exp_pillar_b_dp = null // node_id -> total Pillar B DP credited (capped at pillar_b_cap)
	var/inspired_charges = 0 // 1-5 charges from comfortable sleep (+25% DP, +10% trial odds)

/// Normalizes field_work.dm activity IDs onto canonical research_event_nodes() event IDs.
/proc/normalize_research_event_id(event_id)
	if (!istext(event_id))
		return null
	switch (event_id)
		if ("forage", "harvests")
			return "foraging"
		if ("mining")
			return "ores"
		if ("butchering")
			return "hunt"
		if ("firing")
			return "kiln"
		if ("shots")
			return "blackpowder"
		if ("diagnosis")
			return "clinic"
		if ("samples", "meteorite_analysis", "winter_over", "ice_core")
			return "polar_study"
		if ("deed:municipal_survey", "deed:municipal_filter", "deed:municipal_trial")
			return "water_treat"
	return event_id

/// Returns ALL node ids (explicit + fallback) associated with event_id across all 184 nodes.
/proc/research_event_all_nodes(event_id)
	var/norm = normalize_research_event_id(event_id)
	if (!norm)
		return list()
	var/static/list/rev_index
	if (!rev_index)
		rev_index = list()
		for (var/nid in research_nodes)
			var/list/task = research_task_for_node(nid)
			if (!islist(task) || !islist(task["events"]))
				continue
			for (var/ev in task["events"])
				var/list/bucket = rev_index[ev]
				if (!islist(bucket))
					bucket = list()
					rev_index[ev] = bucket
				bucket |= nid
	var/list/found = rev_index[norm]
	return islist(found) ? found : list()

// Returns the proc-built static mapping of event_id -> list of node_ids.
// Covers every era 0-9 node through explicit deeds plus discipline/era fallbacks.
/// Returns the static mapping of research event ids to node ids.
/proc/research_event_nodes()
	var/static/list/by_event
	if (!by_event)
		by_event = list(
			// Era 0: Stone
			"foraging" = list("basic_tools", "primitive_construction", "basic_furniture", "pottery_storage", "weaving", "ritual_worship", "regalia", "herbalism", "basic_agriculture"),
			"woodworking" = list("primitive_construction", "basic_tools", "basic_furniture"),
			"flint" = list("basic_tools", "stone_arms"),
			"hunt" = list("stone_arms", "furriery"),
			"kiln" = list("pottery_storage", "brickmaking", "clay_lime_fire"),
			"first_aid" = list("first_line_care", "herbalism"),
			"charting" = list("early_economy", "papermaking"),
			// Era 1: Classical
			"mold_cast" = list("bronze_working", "alloys"),
			"smelting" = list("bronze_working", "iron_smithing", "crucible_steel", "blast_furnaces"),
			"ores" = list("resource_processing", "ore_dressing", "bronze_working"),
			"masonry" = list("stone_masonry", "brickmaking"),
			"anatomy" = list("apothecary", "surgery"),
			// Era 2: Medieval
			"waterwheel" = list("watermills", "mechanical_power"),
			"shaft_torque" = list("watermills", "factory_automation"),
			"bloomery" = list("iron_smithing", "tatara_smelting"),
			"poison" = list("apothecary", "pharmacology"),
			// Era 3: Imperial
			"seal_press" = list("printing_currency", "papermaking"),
			"coin_mint" = list("printing_currency", "early_economy"),
			"blackpowder" = list("gunpowder", "gunsmithing", "field_artillery"),
			"optics" = list("optics_instruments", "glassworking"),
			"cipher" = list("printing_currency", "digital_computing", "digital_networks"),
			// Era 4: Industrial
			"steam_engine" = list("steam_power", "mechanical_power"),
			"lathe" = list("steam_power", "machined_tools"),
			"crop_cross" = list("mendelian_genetics", "crop_breeding", "hybrid_seed"),
			"reactions" = list("pharmacology", "synthetics", "explosives_chemistry"),
			"surgery" = list("surgery", "germ_theory", "modern_medicine"),
			// Era 5: Early Modern
			"power_grid" = list("electricity", "hv_transmission", "power_electronics"),
			"electrolysis" = list("aluminium_refining", "electricity"),
			"flight" = list("powered_flight", "aviation_rocketry"),
			"gun_design" = list("gunsmithing", "automatic_weapons", "selfloading_firearms"),
			"clinic" = list("modern_medicine", "emergency_medicine"),
			// Era 6: WW2
			"radio_link" = list("modern_telecom", "digital_networks"),
			"armour_trial" = list("mechanized_war", "composite_armour"),
			"convoy" = list("mechanized_war", "internal_combustion"),
			"water_treat" = list("water_treatment", "germ_theory"),
			"twin_flight" = list("aviation_rocketry", "rocketry"),
			// Era 7: Cold War
			"reactor_run" = list("nuclear_power", "atomic_piles", "research_reactors"),
			"wiremod_circuit" = list("digital_computing", "power_electronics", "factory_automation"),
			"radiation_breed" = list("mutation_breeding", "genetic_engineering"),
			"helicopter" = list("aviation_rocketry", "orbital_flight"),
			// Era 8: Modern
			"auto_fabricator" = list("digital_computing", "factory_automation"),
			"laser_optics" = list("digital_computing", "optics_instruments"),
			"gene_lab" = list("genetic_engineering", "gene_editing"),
			// Era 9: Digital / Space
			"cell_call" = list("digital_networks", "modern_telecom"),
			"orbital_dock" = list("orbital_flight", "planetary_survey", "digital_networks"),
			"polar_study" = list("polar_programme", "local_resources"),
			"crispr" = list("gene_editing", "digital_networks"))
	return by_event

/// Returns the active discovery task metadata for node_id (always non-null for valid nodes).
/proc/research_task_for_node(node_id)
	var/static/list/registry
	if (!registry)
		registry = list()
		var/list/by_event = research_event_nodes()
		for (var/nid in research_nodes)
			var/datum/research_node/N = research_nodes[nid]
			if (!N)
				continue
			var/list/events = list()
			for (var/ev in by_event)
				if (nid in by_event[ev])
					events |= ev
			if (!events.len)
				var/disc = node_discipline(nid)
				switch (disc)
					if ("mathematics")
						events = list("cipher", "charting", "wiremod_circuit")
					if ("natural_science")
						events = list("ores", "reactions", "optics")
					if ("medicine")
						events = list("first_aid", "anatomy", "surgery", "clinic")
					if ("agriculture")
						events = list("foraging", "crop_cross", "water_treat")
					if ("military")
						events = list("hunt", "blackpowder", "armour_trial", "gun_design")
					else
						events = N.era_tier == 0 ? list("foraging", "woodworking", "smelting") : list("woodworking", "smelting", "lathe", "power_grid", "auto_fabricator")
			var/is_cap = N.mode == RESEARCH_MODE_PROTOTYPE
			registry[nid] = list(
				"events" = events,
				"pillar_a_cap" = is_cap ? PILLAR_A_CAP_CAP : PILLAR_A_STD_CAP,
				"pillar_b_cap" = is_cap ? PILLAR_B_CAP_CAP : PILLAR_B_STD_CAP,
				"dp_frontier" = is_cap ? RESEARCH_DP_CAP_FRONTIER : RESEARCH_DP_STD_FRONTIER)
	return registry[node_id]

// Returns 0..4 (Frontier, Physical Contact, Regional Diffusion, Spreading, Common).
/// Computes the 4-State Milestone Proof state for node_id (optionally personalised to H's physical contact).
/proc/milestone_state_for(node_id, mob/living/human/H = null)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N || !map)
		return MILESTONE_FRONTIER
	if (map.ordinal_age - N.era_tier >= 4)
		return MILESTONE_COMMON
	if (map.ordinal_age - N.era_tier >= 2)
		return MILESTONE_SPREADING
	// Regional Diffusion (1b): milestone active and >= 3 living knowers or >= 3 spread copies after 6h.
	if (islist(map.milestone_history) && (node_id in map.milestone_history))
		var/list/entry = map.milestone_history[node_id]
		if (islist(entry) && entry["active"])
			if (N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier <= map.ordinal_age)
				return MILESTONE_DIFFUSION
			var/at = text2num(entry["at"])
			var/knowers = 0
			for (var/mob/living/human/M in human_mob_list)
				if (!QDELETED(M) && M.stat != DEAD && islist(M.known_recipe_nodes) && (node_id in M.known_recipe_nodes))
					knowers++
					if (knowers >= 3)
						return MILESTONE_DIFFUSION
			if (isnum(at) && world.realtime - at >= DIFFUSION_MIN_HOURS_DS)
				var/list/spots = list()
				for (var/obj/item/I in era_record_items)
					if (QDELETED(I))
						continue
					var/turf/T = get_turf(I)
					if (!T || !(node_id in I.era_record_node_ids()))
						continue
					var/far = TRUE
					for (var/turf/prev in spots)
						if (prev.z == T.z && get_dist(prev, T) < DIFFUSION_MIN_COPY_DIST)
							far = FALSE
							break
					if (far)
						spots += T
						if (spots.len >= 3)
							return MILESTONE_DIFFUSION
	// Physical Contact (1a): H has touched/inspected/dismantled a real artifact or working machine.
	if (istype(H) && islist(H.contact_nodes) && (node_id in H.contact_nodes))
		return MILESTONE_CONTACT
	return MILESTONE_FRONTIER

/// Returns the player-facing badge text for a milestone state.
/proc/milestone_state_label(state)
	switch (state)
		if (MILESTONE_COMMON)
			return "Common"
		if (MILESTONE_SPREADING)
			return "Spreading"
		if (MILESTONE_DIFFUSION)
			return "Regional Diffusion"
		if (MILESTONE_CONTACT)
			return "Known (Physical Contact)"
	return "Frontier (World-First)"

/// Returns the Discovery Points target for node_id under the 4-State Milestone Proof Model.
/proc/milestone_dp_target(node_id, mob/living/human/H = null)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return RESEARCH_DP_STD_FRONTIER
	var/is_cap = N.mode == RESEARCH_MODE_PROTOTYPE
	switch (milestone_state_for(node_id, H))
		if (MILESTONE_COMMON)
			return 0
		if (MILESTONE_SPREADING)
			return is_cap ? RESEARCH_DP_CAP_SPREADING : RESEARCH_DP_STD_SPREADING
		if (MILESTONE_DIFFUSION)
			return is_cap ? RESEARCH_DP_CAP_DIFFUSION : RESEARCH_DP_STD_DIFFUSION
	return is_cap ? RESEARCH_DP_CAP_FRONTIER : RESEARCH_DP_STD_FRONTIER

// What the chapter windows and messages measure a draft against. On
// book-research worlds that is the discovery point target add_research_work()
// finishes on, never the node's old tick cost. Whole screens ask about every
// subject at once, so an answer is kept for a few seconds.
/// Returns the points a chapter on node_id takes to write, for display and for thresholds that are a share of the chapter.
/proc/chapter_points_needed(node_id)
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return 0
	if (!map?.book_research_enabled())
		return N.cost_ticks
	var/static/list/kept
	if (!kept)
		kept = list()
	var/list/entry = kept[node_id]
	if (entry && entry[2] == map.ordinal_age && world.time - entry[3] < CHAPTER_POINTS_KEPT)
		return entry[1]
	var/needed = milestone_dp_target(node_id)
	kept[node_id] = list(needed, map.ordinal_age, world.time)
	return needed

/// Returns how much of a chapter points out of needed make, as a whole percent from 0 to 100.
/proc/chapter_percent(points, needed)
	if (needed <= 0)
		return points > 0 ? 100 : 0
	return clamp(round(points / needed * 100), 0, 100)

/// Returns the written points of a chapter as "97 of 100", never more than it needs.
/proc/chapter_points_text(points, needed)
	return "[round(min(points, needed), 0.1)] of [needed]"

/// Returns the effective bill scale multiplier for node_id under the 4-State Milestone Proof Model.
/proc/milestone_bill_scale(node_id, mob/living/human/H = null)
	switch (milestone_state_for(node_id, H))
		if (MILESTONE_COMMON)
			return 0
		if (MILESTONE_SPREADING)
			return 0.20
		if (MILESTONE_DIFFUSION, MILESTONE_CONTACT)
			return 0.50
	return 1.0

// Finds the best book carrying an active draft that accepts event_id (held or adjacent bench).
/// Finds a carried or adjacent-bench book with an unfinished research draft matching node_id.
/proc/find_active_draft_book(mob/living/human/user, node_id)
	if (!istype(user))
		return null
	for (var/obj/item/weapon/book/B in list(user.l_hand, user.r_hand))
		if (B && B.can_hold_research() && !B.has_research_chapter(node_id) && (node_id in B.research_progress_map()))
			return B
	for (var/obj/item/weapon/storage/backpack/field_research_kit/F in list(user.l_hand, user.r_hand, user.back))
		if (F.assigned_node == node_id && F.inspection_node())
			return F.packed_book()
	for (var/obj/structure/research_bench/RB in range(1, user))
		if (storey_out_of_reach(user, RB))
			continue
		var/obj/item/weapon/book/B = RB.placed_book()
		if (B && RB.assigned_node == node_id && !B.has_research_chapter(node_id))
			return B
	return null

/// Unified event hook crediting active deeds/fieldwork toward a carried draft or bounded field_findings.
/proc/note_research_event(mob/living/human/user, event_id, ctx = null, amt = 1)
	if (!istype(user) || !map || !map.book_research_enabled() || !istext(event_id) || !length(event_id) || amt <= 0)
		return 0
	var/norm_event = normalize_research_event_id(event_id)
	var/list/nodes = research_event_all_nodes(norm_event)
	if (!islist(nodes) || !nodes.len)
		return 0
	var/credited = 0
	var/amnesia_mult = user.has_amnesia_fog() ? 0.5 : 1
	for (var/nid in nodes)
		var/obj/item/weapon/book/B = find_active_draft_book(user, nid)
		if (!B)
			continue
		var/list/task = research_task_for_node(nid)
		var/cap = task ? task["pillar_a_cap"] : PILLAR_A_STD_CAP
		var/gain = max(1, round(amt * 10 * amnesia_mult * (user.consume_inspired_charge() ? 1.25 : 1)))
		var/have = B.research_ticks(nid)
		var/target = milestone_dp_target(nid, user)
		var/room = max(0, min(cap, target) - have)
		if (room <= 0)
			continue
		var/applied = min(gain, room)
		B.add_research_work(nid, applied, FALSE, user)
		B.note_research_access()
		user.gain_active_scholarship(nid, applied, "event:[norm_event]:[ctx || nid]")
		credited += applied
	if (credited <= 0)
		if (!islist(user.field_findings))
			user.field_findings = list()
		if ((norm_event in user.field_findings) || user.field_findings.len < FIELD_FINDINGS_MAX_KEYS)
			user.field_findings[norm_event] = min(20, (user.field_findings[norm_event] || 0) + amt)
	return credited

/// Records Pillar B experimental build DP (distinct recipes only, failure-capped).
/proc/note_experimental_craft(mob/living/human/user, obj/item/weapon/book/B, node_id, recipe_path, succeeded = TRUE, trivial = FALSE)
	if (!istype(user) || !istype(B) || !map?.book_research_enabled() || !valid_recipe_node_id(node_id))
		return 0
	var/list/task = research_task_for_node(node_id)
	var/cap = task ? task["pillar_b_cap"] : PILLAR_B_STD_CAP
	var/target = milestone_dp_target(node_id, user)
	if (!islist(user.exp_pillar_b_dp))
		user.exp_pillar_b_dp = list()
	var/b_used = user.exp_pillar_b_dp[node_id] || 0
	var/b_room = max(0, cap - b_used)
	if (b_room <= 0)
		return 0
	var/dp = 0
	if (succeeded)
		if (!islist(user.exp_recipes_credited))
			user.exp_recipes_credited = list()
		var/list/seen = user.exp_recipes_credited[node_id]
		if (!islist(seen))
			seen = list()
			user.exp_recipes_credited[node_id] = seen
		var/rkey = "[recipe_path]"
		if (rkey in seen)
			return 0
		seen |= rkey
		dp = trivial ? PILLAR_B_TRIVIAL_DP : PILLAR_B_RECIPE_DP
	else
		if (!islist(user.exp_fail_dp))
			user.exp_fail_dp = list()
		var/fail_used = user.exp_fail_dp[node_id] || 0
		var/fail_room = max(0, PILLAR_B_FAIL_MAX - fail_used)
		if (fail_room <= 0)
			return 0
		dp = min(PILLAR_B_FAIL_DP, fail_room)
		// Recipe-scoped failure lesson (+10% each, max +20% on this recipe only).
		if (!islist(user.scholar_lessons))
			user.scholar_lessons = list()
		var/key = "fail:[recipe_path]"
		user.scholar_lessons[key] = min(2, (user.scholar_lessons[key] || 0) + 1)
	if (user.consume_inspired_charge())
		dp = round(dp * 1.25)
	if (user.has_amnesia_fog())
		dp = max(1, round(dp * 0.5))
	var/room = min(b_room, max(0, target - B.research_ticks(node_id)))
	var/applied = min(dp, room)
	if (applied > 0)
		user.exp_pillar_b_dp[node_id] = b_used + applied
		if (!succeeded)
			user.exp_fail_dp[node_id] = (user.exp_fail_dp[node_id] || 0) + applied
		B.add_research_work(node_id, applied, FALSE, user)
		B.note_research_access()
		user.gain_active_scholarship(node_id, applied, "exp:[node_id]:[recipe_path]")
	return applied

/// Records physical contact (State 1a) and grants Pillar C reverse-engineering DP.
/proc/note_physical_contact(mob/living/human/user, obj/item/weapon/book/B, node_id, kind)
	if (!istype(user) || !map?.book_research_enabled() || !valid_recipe_node_id(node_id) || !istext(kind))
		return 0
	if (!islist(user.contact_nodes))
		user.contact_nodes = list()
	var/list/seen = user.contact_nodes[node_id]
	if (!islist(seen))
		seen = list()
		user.contact_nodes[node_id] = seen
	if (kind in seen)
		return 0
	seen |= kind
	if (!istype(B) || B.has_research_chapter(node_id))
		return 0
	var/datum/research_node/N = get_research_node(node_id)
	var/target = milestone_dp_target(node_id, user)
	var/cap = N?.mode == RESEARCH_MODE_PROTOTYPE ? round(target * PILLAR_C_CAP_SHARE) : target
	var/room = max(0, cap - B.research_ticks(node_id))
	var/applied = min(PILLAR_C_KIND_DP, room)
	if (applied > 0)
		B.add_research_work(node_id, applied, FALSE, user)
		B.note_research_access()
		user.gain_active_scholarship(node_id, applied, "contact:[node_id]:[kind]")
	return applied

/// Set-union merge of two drafts for node_id plus one flat peer-review bonus (+15 DP).
/proc/book_compare_notes_union(obj/item/weapon/book/A, obj/item/weapon/book/B, node_id, mob/living/human/user = null)
	if (!istype(A) || !istype(B) || A == B || !valid_recipe_node_id(node_id))
		return 0
	var/best = max(A.research_ticks(node_id), B.research_ticks(node_id))
	var/target = milestone_dp_target(node_id, user)
	var/merged = min(target, best + COMPARE_NOTES_UNION_BONUS)
	var/gain = max(0, merged - A.research_ticks(node_id))
	if (gain > 0)
		A.add_research_work(node_id, gain, FALSE, user)
		A.note_research_access()
		B.note_research_access()
	return gain

#undef CHAPTER_POINTS_KEPT
#undef PILLAR_A_STD_CAP
#undef PILLAR_A_CAP_CAP
#undef PILLAR_B_STD_CAP
#undef PILLAR_B_CAP_CAP
#undef PILLAR_B_RECIPE_DP
#undef PILLAR_B_TRIVIAL_DP
#undef PILLAR_B_FAIL_DP
#undef PILLAR_B_FAIL_MAX
#undef PILLAR_C_KIND_DP
#undef PILLAR_C_CAP_SHARE
#undef COMPARE_NOTES_UNION_BONUS
#undef RESEARCH_DP_STD_FRONTIER
#undef RESEARCH_DP_CAP_FRONTIER
#undef RESEARCH_DP_STD_DIFFUSION
#undef RESEARCH_DP_CAP_DIFFUSION
#undef RESEARCH_DP_STD_SPREADING
#undef RESEARCH_DP_CAP_SPREADING
#undef FIELD_FINDINGS_MAX_KEYS
#undef DIFFUSION_MIN_COPY_DIST
#undef DIFFUSION_MIN_HOURS_DS
