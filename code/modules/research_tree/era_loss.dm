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

// Saved (durable map field version 10): node_id -> list("at" = realtime_text, "active" = 0/1)
/obj/map_metadata/var/list/milestone_history = list()

// Substantive-use staleness windows (deciseconds).
#define ERA_RECORD_STALE_DS (14 * 864000)
#define ERA_RECORD_SHELVED_STALE_DS (30 * 864000)
// Active scholar windows (deciseconds).
#define ERA_SCHOLAR_GAIA_ACTIVE_DS (7 * 864000)
#define ERA_SCHOLAR_SLEEPER_WINDOW_DS (48 * 36000)
#define ERA_SCHOLAR_SLEEPER_MIN_AWAKE_DS (15 * 600)

/mob/living/human
	var/awake_play_window_start = 0 // saved: world.realtime start of current 48h window
	var/awake_play_window_ds = 0 // saved: awake deciseconds logged in current 48h window
	var/tmp/awake_play_last_tick = 0

/// Logs awake player time for protected-sleeper era-sustenance checks.
/mob/living/human/proc/note_awake_play()
	if (!client || stat != CONSCIOUS || inducedSSD)
		awake_play_last_tick = 0
		return
	var/now = world.realtime
	if (!awake_play_window_start || now - awake_play_window_start > ERA_SCHOLAR_SLEEPER_WINDOW_DS || awake_play_window_start > now)
		awake_play_window_start = now
		awake_play_window_ds = 0
	if (awake_play_last_tick > 0 && now >= awake_play_last_tick)
		awake_play_window_ds = min(ERA_SCHOLAR_SLEEPER_WINDOW_DS, awake_play_window_ds + min(50, now - awake_play_last_tick))
	awake_play_last_tick = now

/// Returns TRUE when H has logged at least 15 minutes of awake play in the past 48 hours.
/mob/living/human/proc/awake_play_within_48h(now = world.realtime)
	if (client && stat == CONSCIOUS && !inducedSSD)
		return TRUE
	if (!isnum(awake_play_window_start) || awake_play_window_start <= 0 || awake_play_window_start > now)
		return FALSE
	if (now - awake_play_window_start > ERA_SCHOLAR_SLEEPER_WINDOW_DS)
		return FALSE
	return awake_play_window_ds >= ERA_SCHOLAR_SLEEPER_MIN_AWAKE_DS

/obj/item/weapon/book/var/last_accessed_realtime = 0
/obj/item/weapon/paper/research_page/var/last_accessed_realtime = 0

/obj/item/weapon/book/on_runtime_spawn()
	. = ..()
	last_accessed_realtime = world.realtime

/obj/item/weapon/paper/research_page/on_runtime_spawn()
	. = ..()
	last_accessed_realtime = world.realtime

/// Records substantive research use of this item (never called on examine or bare pickup/drop).
/obj/item/proc/note_research_access()
	return

/obj/item/weapon/book/note_research_access()
	last_accessed_realtime = world.realtime

/obj/item/weapon/paper/research_page/note_research_access()
	last_accessed_realtime = world.realtime

/// Returns TRUE when this era record item has seen substantive use within its staleness window.
/obj/item/proc/era_record_fresh(now = world.realtime)
	var/stamp = 0
	if (istype(src, /obj/item/weapon/book))
		var/obj/item/weapon/book/BK = src
		stamp = BK.last_accessed_realtime
	else if (istype(src, /obj/item/weapon/paper/research_page))
		var/obj/item/weapon/paper/research_page/PG = src
		stamp = PG.last_accessed_realtime
	else
		return TRUE
	if (!isnum(stamp) || stamp <= 0 || stamp > now)
		return TRUE // unstamped legacy item until backfilled by after_load()
	var/limit = ERA_RECORD_STALE_DS
	if (istype(loc, /obj/structure/bookcase))
		var/obj/structure/bookcase/BC = loc
		if (locate(/obj/structure/research_bench) in range(3, BC))
			limit = ERA_RECORD_SHELVED_STALE_DS
	return (now - stamp) <= limit

/// Records a milestone node in durable milestone_history.
/obj/map_metadata/proc/milestone_record(node_id, now = world.realtime)
	if (!valid_recipe_node_id(node_id))
		return
	if (!islist(milestone_history))
		milestone_history = list()
	milestone_history[node_id] = list("at" = num2text(now, 20), "active" = 1)

/// Backfills milestone_history on pre-v10 saves with ordinal_age > 0.
/obj/map_metadata/proc/milestone_history_backfill(now = world.realtime)
	if (!persistence || !book_research_enabled() || ordinal_age <= 0)
		return 0
	if (!islist(milestone_history))
		milestone_history = list()
	if (milestone_history.len)
		return 0
	var/added = 0
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (N && N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier > 0 && N.era_tier <= ordinal_age)
			milestone_history[node_id] = list("at" = num2text(now, 20), "active" = 1)
			added++
	for (var/obj/item/I in era_record_items)
		if (QDELETED(I) || !get_turf(I))
			continue
		for (var/node_id in I.era_record_node_ids())
			if (!(node_id in milestone_history))
				milestone_history[node_id] = list("at" = num2text(now, 20), "active" = 1)
				added++
	return added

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
/proc/era_record_tier_for(list/items, list/known_ids = null, list/record_state = null, now = world.realtime)
	var/list/tiers = era_capstone_tiers()
	. = 0
	var/written = 0
	for (var/obj/item/I in items)
		if (QDELETED(I) || !get_turf(I))
			continue
		// Exclude books carried inside invulnerable protected sleepers (at any container depth).
		var/mob/living/human/carrier = null
		var/atom/A = I.loc
		while (A && !isturf(A))
			if (ishuman(A))
				carrier = A
				break
			A = A.loc
		if (carrier && carrier.offline_sleep_protected())
			continue
		// Exclude stale forgotten archives that saw no substantive use.
		if (!I.era_record_fresh(now))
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
// count only while within its active-play window.
/proc/era_local_capstone_subjects(now = world.realtime)
	var/list/known = list()
	var/list/tiers = era_capstone_tiers()
	var/is_gaia = map && map.ID == MAP_NOMADS_GAIA
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat == DEAD || !(H.ckey || H.persistence_owner_ckey) || !get_turf(H) || H.region_arrival_pending || H.travel_held() || H.recipe_knowledge_exempt() || !islist(H.known_recipe_nodes))
			continue
		if (is_gaia)
			if (!H.client && (!isnum(H.last_played_realtime) || H.last_played_realtime <= 0 || now - H.last_played_realtime > ERA_SCHOLAR_GAIA_ACTIVE_DS))
				continue
		else if (H.offline_sleep_protected() && !H.awake_play_within_48h(now))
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
	var/held = era_record_tier_for(items, era_local_capstone_subjects(now), records, now)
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

#undef ERA_RECORD_STALE_DS
#undef ERA_RECORD_SHELVED_STALE_DS
#undef ERA_SCHOLAR_GAIA_ACTIVE_DS
#undef ERA_SCHOLAR_SLEEPER_WINDOW_DS
#undef ERA_SCHOLAR_SLEEPER_MIN_AWAKE_DS
