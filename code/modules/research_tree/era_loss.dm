// ============================================================
// Research Tree - each land's era follows its books (Val, 2026-11-12, 2026-11-23)
// ------------------------------------------------------------
// A land needs both a written capstone and a living character there who
// personally knows that same capstone. A living sleeper in the land counts.
// Books, manuals, compendiums and torn chapters all count as written copies.
//
// - The records are checked every ERA_RECORD_CHECK_INTERVAL.
// - If the current era's capstone (or a later one) no longer has both a
//   written copy and a local scholar, the land keeps its era for
//   ERA_RECORD_RETURN_WINDOW. Restoring the pair resets the clock. After
//   the window it falls back one era, and more every ERA_RECORD_STEP.
// - A later capstone can raise the land one era after ERA_RECORD_SETTLE_TIME,
//   then one more every ERA_RECORD_STEP. Each step needs a matched pair at
//   the time of the advance; the book can settle while nobody knows it.
// - Writing a capstone can advance the land immediately only if a local
//   character already knows it.
// - Characters keep what they studied. The Stone Age is never lost.
// - The clocks are real time and saved with the world (era_records_state), so
//   a restart or a sleeping land does not reset them.
// ============================================================

// Every book and torn chapter, so the check never scans the world.
var/global/list/era_record_items = list()

// Runtime only: world.time restarts at boot.
var/global/era_loss_next_check = 0

// Saved (durable map field version 7): when this land first lost a matching
// record and scholar ("missing_since"), when a later capstone first arrived
// ("above_since") and when the era last moved by this file ("last_step"),
// each as world.realtime written as text, which JSON keeps exactly.
/obj/map_metadata/var/list/era_records_state = list()

/obj/item/weapon/book/New()
	..()
	era_record_items += src

/obj/item/weapon/book/Destroy()
	era_record_items -= src
	return ..()

/obj/item/weapon/paper/research_page/New()
	..()
	era_record_items += src

/obj/item/weapon/paper/research_page/Destroy()
	era_record_items -= src
	return ..()

// The research node ids an item records in writing.
/// Returns the research node ids this item serves as an era record for. Overridden by record items.
/obj/item/proc/era_record_node_ids()
	return null

/obj/item/weapon/book/era_record_node_ids()
	return research_chapter_list()

/obj/item/weapon/book/node_book/era_record_node_ids()
	return valid_recipe_node_id(node_id) ? list(node_id) : null

/obj/item/weapon/book/node_compendium/era_record_node_ids()
	return clean_recipe_node_ids(node_ids)

/obj/item/weapon/paper/research_page/era_record_node_ids()
	return valid_recipe_node_id(node_id) ? list(node_id) : null

// Capstone node id => the era it opens.
/// Returns the era tier of each capstone prototype node.
/proc/era_capstone_tiers()
	var/list/tiers = list()
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier > 0)
			tiers[node_id] = N.era_tier
	return tiers

/// Returns the capstone node of the given era, or null.
/proc/era_capstone_node(era)
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier == era)
			return N
	return null

/// Returns all capstone prototype nodes of the given era.
/proc/era_capstone_nodes(era)
	var/list/found = list()
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier == era)
			found += N
	return found

// The highest era whose capstone is still written down somewhere in this
// land (0 when none is). Deleted items and items outside the map don't count.
/// Returns the highest era tier of the era records that still survive in items.
/proc/surviving_era_record_tier(list/items = era_record_items)
	return era_record_tier_for(items)

// With known_ids supplied, return only exact book/character matches. The
// optional output also reports the highest written tier in the same scan.
/proc/era_record_tier_for(list/items, list/known_ids = null, list/record_state = null)
	var/list/tiers = era_capstone_tiers()
	. = 0
	var/written = 0
	for (var/obj/item/I in items)
		if (QDELETED(I) || !get_turf(I))
			continue
		for (var/node_id in I.era_record_node_ids())
			var/tier = tiers[node_id]
			if (tier > written)
				written = tier
			if (tier > . && (isnull(known_ids) || (node_id in known_ids)))
				. = tier
	if (record_state)
		record_state["written"] = written

// Match exact personally learned chapters. Recipe exemptions grant crafting,
// not the scholarship that makes a capstone take root. A sleeping body can
// count if it has not left the land.
/proc/era_local_capstone_subjects()
	var/list/known = list()
	var/list/tiers = era_capstone_tiers()
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !(H.ckey || H.persistence_owner_ckey) || !get_turf(H) || H.region_arrival_pending || H.travel_held() || H.recipe_knowledge_exempt() || !islist(H.known_recipe_nodes))
			continue
		for (var/node_id in tiers)
			if (node_id in H.known_recipe_nodes)
				known |= node_id
	return known

// A saved clock, or null when unset or unreadable.
/// Returns the stored timestamp for the era record clock key, or null when unset.
/obj/map_metadata/proc/era_record_clock(key)
	if (!islist(era_records_state))
		era_records_state = list()
	var/value = era_records_state[key]
	if (istext(value))
		value = text2num(value)
	return isnum(value) ? value : null

/// Sets the era record clock key to value, or clears it when value is null.
/obj/map_metadata/proc/set_era_record_clock(key, value)
	if (!islist(era_records_state))
		era_records_state = list()
	if (isnull(value))
		era_records_state -= key
	else
		era_records_state[key] = num2text(value, 20)

// Time since a clock started, starting it now when unset. A clock that reads
// later than now (the host's clock went back) starts again.
/// Returns how long the era record clock key has run as of now, starting it if it was unset.
/obj/map_metadata/proc/era_record_elapsed(key, now)
	var/since = era_record_clock(key)
	if (isnull(since) || since > now)
		set_era_record_clock(key, now)
		return 0
	return now - since

/// Returns TRUE when enough time has passed since the last era step as of now.
/obj/map_metadata/proc/era_record_step_ready(now)
	var/last = era_record_clock("last_step")
	return isnull(last) || last > now || now - last >= ERA_RECORD_STEP

// The land's era now matches its records (a capstone was just written).
/// Clears the clocks tracking missing and surplus era records.
/obj/map_metadata/proc/era_records_settled()
	set_era_record_clock("missing_since", null)
	set_era_record_clock("above_since", null)

/// Periodic check that runs the era record check when its interval has elapsed.
/obj/map_metadata/proc/era_loss_tick()
	if (world.time < era_loss_next_check)
		return FALSE
	era_loss_next_check = world.time + ERA_RECORD_CHECK_INTERVAL
	return check_era_records()

// Returns TRUE when this check moved the land's era, down or up.
/// Compares the surviving era records in items against the current era and steps the era down or up when the window has passed. Returns TRUE when the era changed.
/obj/map_metadata/proc/check_era_records(list/items = era_record_items, now = world.realtime)
	// The clocks wait through a save or a load rather than starting over.
	if (!persistence || !book_research_enabled() || persistence_save_in_progress || !persistence_player_restore_ready)
		return FALSE
	var/list/records = list()
	var/held = era_record_tier_for(items, era_local_capstone_subjects(), records)
	var/written = records["written"]
	var/above_elapsed = 0
	if (written > ordinal_age)
		above_elapsed = era_record_elapsed("above_since", now)
	else
		set_era_record_clock("above_since", null)
	if (held < ordinal_age)
		if (era_record_elapsed("missing_since", now) < ERA_RECORD_RETURN_WINDOW || !era_record_step_ready(now))
			return FALSE
		if (!lose_era())
			return FALSE
		set_era_record_clock("last_step", now)
		// The era below may be missing too; it goes a step later.
		if (held >= ordinal_age)
			set_era_record_clock("missing_since", null)
		return TRUE
	set_era_record_clock("missing_since", null)
	if (held <= ordinal_age || above_elapsed < ERA_RECORD_SETTLE_TIME || !era_record_step_ready(now))
		return FALSE
	if (!gain_era())
		return FALSE
	set_era_record_clock("last_step", now)
	if (written <= ordinal_age)
		set_era_record_clock("above_since", null)
	return TRUE

/// Drops the map back one era and resets its era flags. Returns FALSE when already at the first era.
/obj/map_metadata/proc/lose_era()
	if (ordinal_age <= 0)
		return FALSE
	var/lost = ordinal_age
	ordinal_age = lost - 1
	var/year = ordinal_age_year(ordinal_age)
	if (year)
		age = year
	for (var/i = ordinal_age + 1, i <= 9, i++)
		if ("age[i]_done" in vars)
			vars["age[i]_done"] = FALSE
	log_game("Book research: no matching written capstone and living local scholar have supported era [lost] for too long; it falls back to era [ordinal_age].")
	to_chat(world, "<big><font color='#8a4b2d'>These lands have gone too long without both a written capstone and a living local scholar who knows it. They fall back into the <b>[ordinal_age_name(ordinal_age)]</b>.</font></big>")
	return TRUE
