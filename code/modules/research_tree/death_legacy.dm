// Gameplay balance. What a dead character knew is kept with the world for a
// day, per account. The account's next character gets it back, less a loss
// set by the cause of death, when it starts close to where the last one died:
// beside its faction's recruitment station, or at the account's own
// long-held bed. Anywhere else, or too late, it starts fresh as before.
// Every death also leaves the account's next character weakened in combat
// for a while (animals excepted, so it can still hunt).
// Saved in round.json "death_legacy" (valid_death_legacy_record, functions.dm).

// Tiles (x and y only) between the death and the station or bed.
#define DEATH_LEGACY_RANGE 150
// Real hours a record lasts, and a bed must have been held before the death.
#define DEATH_LEGACY_HOURS 24
#define DEATH_LEGACY_BED_HOURS 24
// A bed start costs like this many more returns: one doubles the loss.
#define DEATH_LEGACY_BED_EXTRA 1
// A weakness nobody came back to collect is dropped after a week.
#define DEATH_LEGACY_WEAK_HOURS 168
#define DEATH_LEGACY_LIMIT 500
// Seconds of play the next character is weakened, and its damage to people.
#define DEATH_WEAKNESS_SECONDS 1800
#define DEATH_WEAKNESS_SCALE 0.5
// Deciseconds a violent death's knowledge waits before settling (3 minutes).
#define DEATH_LEGACY_PENDING_DS 1800
// Non-lethal brain trauma amnesia fog thresholds (hysteresis).
#define AMNESIA_FOG_ENTER 40
#define AMNESIA_FOG_CLEAR 20

// account -> record. "at" and "used" are death_legacy_now() hours.
var/global/list/death_legacies = list()
// Tests move the clock; always 0 in play.
var/global/death_legacy_test_hours = 0

/mob/living/human
	// Seconds of play left of the weakness a death left behind; saved.
	var/death_weakness_left = 0
	var/tmp/death_weakness_checked = 0
	var/tmp/started_with_faction = FALSE // set by the member start (job_controller.dm)
	var/tmp/died_by_own_hand = FALSE
	var/tmp/death_method_override = null
	var/tmp/amnesia_fog = FALSE
	var/burial_death_id = null // saved: links corpse to death_legacies[account]["death_id"]
	var/pending_legacy_id = null // saved: unsettled violent death id awaiting 3m window
	var/pending_legacy_at = 0 // saved: world.realtime when pending legacy settles

// When this account was assigned the bed (death_legacy_now() hours). Null on a
// bed assigned before this was recorded, which counts as long held.
/obj/structure/bed/var/persistence_bed_assigned_at

/// Returns TRUE when death legacy is enabled on this map.
/proc/death_legacy_enabled()
	return map && map.recipe_knowledge_enabled()

// Whole real hours since 2000: small enough to survive every save format.
/// Returns the current time in hours used for death legacy records.
/proc/death_legacy_now()
	return round(world.realtime / 36000) + death_legacy_test_hours

/// Returns the account key that H's death legacy record is stored under, or null for guests.
/proc/death_legacy_account(mob/living/human/H)
	if (!istype(H))
		return null
	// The owner key: each character slot keeps its own record (player_reclaim.dm).
	var/account = H.client ? H.client.owner_key() : (H.persistence_owner_ckey || H.ckey)
	return istext(account) && length(account) && copytext(account, 1, 6) != "guest" ? account : null

/// Returns TRUE when turf T is near where the legacy record was made.
/proc/death_legacy_near(list/record, turf/T)
	return T && isnum(record["x"]) && max(abs(T.x - record["x"]), abs(T.y - record["y"])) <= DEATH_LEGACY_RANGE

// TRUE when the bed was this account's for long enough before hour `at`.
/// Returns TRUE when account has owned this anchored bed long enough, as of time at.
/obj/structure/bed/proc/legacy_established(account, at)
	if (persistence_bed_owner_ckey != account || !anchored || !isturf(loc))
		return FALSE
	return !isnum(persistence_bed_assigned_at) || persistence_bed_assigned_at <= at - DEATH_LEGACY_BED_HOURS

/// Returns TRUE when H has an unsettled deferred death legacy awaiting its window.
/mob/living/human/proc/has_pending_death_legacy()
	return istext(pending_legacy_id) && length(pending_legacy_id) && pending_legacy_at > world.realtime

/// Updates non-lethal brain trauma amnesia fog (enters at >=40, clears at <20).
/mob/living/human/proc/update_amnesia_fog()
	var/brain = getBrainLoss()
	if (!amnesia_fog && brain >= AMNESIA_FOG_ENTER)
		amnesia_fog = TRUE
		to_chat(src, SPAN_WARNING("Your head swims. You can't hold complex notes clearly until your mind recovers."))
	else if (amnesia_fog && brain < AMNESIA_FOG_CLEAR)
		amnesia_fog = FALSE
		to_chat(src, SPAN_NOTICE("Your thoughts clear again."))

/// Returns TRUE while H is impaired by non-lethal brain trauma amnesia fog.
/mob/living/human/proc/has_amnesia_fog()
	return amnesia_fog || getBrainLoss() >= AMNESIA_FOG_ENTER

// Returns the Tier 0-5 forgetting tier for a death (decoupled from killer_kind).
/// Classifies a death into forgetting tier 0 through 5.
/proc/death_legacy_tier_for(cause, method = null, mob/living/human/H = null, gibbed = FALSE)
	if (gibbed || (H && (H.died_by_own_hand || H.justice_executed || H.offered_to_god)) || (method in list("gibbed", "butchered", "brain_burned", "executed", "self", "offered")))
		return 5
	if (cause == "sacrificed" || (method in list("cremated", "staked", "sacrificed", "desecrated")))
		return 4
	if ((method in list("beheaded", "decapitated")) || (H && !H.get_organ("head")))
		return 3
	if ((method in list("hanging", "brain_trauma", "combat_burn", "head_destroyed")) || (H && H.getBrainLoss() >= 45) || (cause == "burned" && H && H.getBurnLoss() >= 120))
		return 2
	if (cause == "player")
		return 1
	return 0

// Upgrades an existing death legacy record monotonically when the corpse is
// decapitated, cremated, desecrated, or gibbed post-mortem.
/// Raises the forgetting tier of corpse's matching death legacy record if new_tier is higher.
/proc/death_legacy_upgrade(mob/living/human/corpse, new_tier, new_method = null)
	if (!istype(corpse) || !corpse.burial_account || !corpse.burial_death_id)
		return FALSE
	var/list/record = death_legacies[corpse.burial_account]
	if (!islist(record) || record["death_id"] != corpse.burial_death_id)
		return FALSE
	var/old_tier = isnum(record["forget_tier"]) ? record["forget_tier"] : 0
	if (new_tier <= old_tier)
		return FALSE
	record["forget_tier"] = clamp(round(new_tier), 0, 5)
	if (istext(new_method) && length(new_method))
		record["method"] = new_method
	if (new_tier >= 3)
		corpse.strip_last_rites()
	if (new_tier >= 4 && islist(record["rites"]))
		record["rites"]["desecrated"] = 1
	if (new_tier >= 5)
		record["kept"] = 0
		record -= list("nodes", "scholarship", "reading", "lessons", "mastery", "skills")
	return TRUE

// Iteratively drops highest-era leaf nodes (zero remaining known dependents)
// so known_recipe_nodes stays a valid DAG prefix.
/// Drops up to drop_count leaf nodes (highest era first), optionally dropping frontier capstones first.
/proc/death_legacy_prune_nodes(list/nodes, drop_count, drop_frontier_capstones = 0)
	var/list/kept = clean_recipe_node_ids(nodes)
	if (drop_count <= 0 && drop_frontier_capstones <= 0)
		return kept
	var/dropped_caps = 0
	var/dropped_total = 0
	while (kept.len && (dropped_total < drop_count || dropped_caps < drop_frontier_capstones))
		var/list/dependents = list()
		for (var/nid in kept)
			var/datum/research_node/N = get_research_node(nid)
			if (!N || !islist(N.prereqs))
				continue
			for (var/req in N.prereqs)
				if (req in kept)
					dependents[req] = TRUE
		var/pick_id = null
		var/pick_tier = -1
		var/want_cap = dropped_caps < drop_frontier_capstones
		for (var/nid in kept)
			if (dependents[nid])
				continue
			var/datum/research_node/N = get_research_node(nid)
			if (!N)
				continue
			if (want_cap && (N.mode != RESEARCH_MODE_PROTOTYPE || N.era_tier <= 0))
				continue
			if (N.era_tier >= pick_tier)
				pick_tier = N.era_tier
				pick_id = nid
		if (!pick_id && want_cap)
			// No leaf capstones left to drop.
			dropped_caps = drop_frontier_capstones
			continue
		if (!pick_id)
			// Safety fallback if malformed cycle ever exists.
			pick_id = kept[kept.len]
		var/datum/research_node/PN = get_research_node(pick_id)
		kept -= pick_id
		dropped_total++
		if (PN && PN.mode == RESEARCH_MODE_PROTOTYPE && PN.era_tier > 0)
			dropped_caps++
	return kept

// Computes tier-based loss parameters:
// list(body_frac, schol_frac, craft_frac, drop_nodes, drop_caps, clear_reading)
/// Returns the Tier 0-5 loss specification for a record, respecting burial caps.
/proc/death_legacy_tier_loss(tier, cause, total_nodes, returns = 0, burial = 0)
	var/share = burial_loss_share(burial)
	var/times = 2 ** clamp(returns, 0, 6)
	switch (clamp(round(tier), 0, 5))
		if (0)
			var/list/base = death_legacy_loss(cause, returns, burial)
			return list(base[1], base[2], base[3], base[4], 0, FALSE)
		if (1)
			var/eff_share = max(0.10, share) // full funeral leaves a 10% floor
			var/drop = max(1, round(3 * times * eff_share))
			return list(0, min(1, 0.15 * times * eff_share), 0, drop, 0, FALSE)
		if (2)
			var/eff_share = max(0.50, share) // max 50% burial reduction
			var/base_drop = clamp(round(total_nodes * 0.15), 3, 8)
			return list(0, min(1, 0.25 * eff_share), 0, max(1, round(base_drop * eff_share)), 0, TRUE)
		if (3)
			var/eff_share = max(0.75, share) // max 25% burial reduction
			var/base_drop = max(1, round(total_nodes * 0.35))
			return list(0, min(1, 0.40 * eff_share), 0, max(1, round(base_drop * eff_share)), 1, TRUE)
		if (4)
			var/base_drop = max(1, round(total_nodes * 0.60))
			return list(0.10, 0.60, 0.10, base_drop, total_nodes, TRUE)
	return list(1, 1, 1, total_nodes, total_nodes, TRUE)

// What a cause of death costs on return: list(fraction of body skill gains,
// fraction of scholarship, fraction of crafting and dexterity gains, subjects).
// Each earlier return in the same day doubles it.
/// Returns the list of loss fractions for a death cause, adjusted for returns.
/proc/death_legacy_loss(cause, returns = 0, burial = 0)
	var/list/loss
	switch (cause)
		if ("starved", "thirst", "cold", "heat", "disease", "poison")
			loss = list(0.2, 0, 0, 0)
		if ("drowned", "suffocated")
			loss = list(0, 0.2, 0, 0)
		if ("burned")
			loss = list(0, 0, 0.2, 0)
		if ("player")
			loss = list(0, 0.2, 0, 3)
		if ("sacrificed") // offering_unwilling.dm: double a death at another's hands
			loss = list(0, 0.4, 0, 6)
		else
			loss = list(0.1, 0, 0, 0)
	var/times = 2 ** clamp(returns, 0, 6)
	var/share = burial_loss_share(burial) // death_burial.dm: burial lightens the loss
	return list(min(1, loss[1] * times * share), min(1, loss[2] * times * share), min(1, loss[3] * times * share), round(loss[4] * times * share))

/// Returns a word for a fraction, such as all or a tenth.
/proc/death_legacy_share_text(fraction)
	if (fraction >= 1)
		return "all"
	switch (round(fraction * 100))
		if (10)
			return "a tenth"
		if (20)
			return "a fifth"
		if (40)
			return "two fifths"
		if (80)
			return "four fifths"
	return "[round(fraction * 100)]%"

/// Returns the wording of a death cause.
/proc/death_legacy_cause_text(cause)
	switch (cause)
		if ("starved")
			return "starved"
		if ("thirst")
			return "died of thirst"
		if ("cold")
			return "froze"
		if ("heat")
			return "died of heat"
		if ("disease")
			return "died of illness"
		if ("poison")
			return "was poisoned"
		if ("drowned")
			return "drowned"
		if ("suffocated")
			return "suffocated"
		if ("burned")
			return "burned"
		if ("player")
			return "was killed by another person"
		if ("sacrificed")
			return "was offered at an altar against their will"
	return "died of wounds"

// One sentence naming what a return costs.
/// Returns the text describing what is lost on a death from cause.
/proc/death_legacy_loss_text(cause, returns = 0, burial = 0)
	var/list/loss = death_legacy_loss(cause, returns, burial)
	var/list/parts = list()
	if (loss[1] > 0)
		parts += "[death_legacy_share_text(loss[1])] of what their body skills had gained"
	if (loss[3] > 0)
		parts += "[death_legacy_share_text(loss[3])] of what their crafting and dexterity had gained"
	if (loss[4] > 0)
		parts += "the [loss[4]] subjects they learned last"
	if (loss[2] > 0)
		parts += "[death_legacy_share_text(loss[2])] of their scholarship"
	return english_list(parts, "nothing")

// The account's record if it still holds knowledge, else null.
/// Returns the unexpired death legacy record for account, or null.
/proc/death_legacy_record(account)
	var/list/record = account ? death_legacies[account] : null
	if (!islist(record) || !record["kept"] || death_legacy_now() - record["at"] >= burial_record_hours(record, DEATH_LEGACY_HOURS))
		return null
	return record

/// Returns the player-readable loss description for a Tier 1-5 loss spec.
/proc/death_legacy_tier_loss_text(list/tloss)
	var/list/parts = list()
	if (tloss[1] > 0)
		parts += "[death_legacy_share_text(tloss[1])] of what their body skills had gained"
	if (tloss[3] > 0)
		parts += "[death_legacy_share_text(tloss[3])] of what their crafting and dexterity had gained"
	if (tloss[4] > 0)
		parts += "[tloss[4]] subject\s"
	if (tloss[5] > 0)
		parts += "up to [tloss[5]] major capstone\s"
	if (tloss[2] > 0)
		parts += "[death_legacy_share_text(tloss[2])] of their scholarship"
	if (tloss[6])
		parts += "unfinished reading progress"
	return english_list(parts, "nothing")

// Called by death() before the dead forget what they knew.
/// Records the death legacy of H, noting its cause and place.
/proc/death_legacy_note(mob/living/human/H, gibbed)
	if (!death_legacy_enabled() || !istype(H) || istype(H, /mob/living/human/corpse))
		return
	var/account = death_legacy_account(H)
	var/turf/T = get_turf(H)
	if (!account || !T)
		return
	// Dying again during the 3m pending window settles immediately with max tier
	// and a repeat-return penalty (blocks corpse laundering).
	if (H.pending_legacy_id)
		var/list/prev_pending = death_legacies[account]
		if (islist(prev_pending) && prev_pending["death_id"] == H.pending_legacy_id)
			death_legacy_settle_pending(H, TRUE)
	var/now = death_legacy_now()
	var/list/before = death_legacies[account]
	var/returns = islist(before) && isnum(before["used"]) && now - before["used"] < DEATH_LEGACY_HOURS ? before["returns"] : 0
	var/death_id = "[account]-[round(world.realtime)]-[rand(1000, 9999)]"
	var/list/cause = player_activity_death_cause(H)
	var/method = player_activity_death_method(H)
	if (H.offering_sacrificed) // offering_unwilling.dm
		cause = list("sacrificed", cause[2])
		method = "sacrificed"
	var/tier = death_legacy_tier_for(cause[1], method, H, gibbed)
	var/list/record = list("at" = now, "weak" = 1, "kept" = 0, "returns" = returns, "death_id" = death_id, "forget_tier" = tier, "method" = method, "settle_at" = tier >= 1 ? world.realtime + DEATH_LEGACY_PENDING_DS : 0)
	if (islist(before) && isnum(before["used"]))
		record["used"] = before["used"]
	death_legacies[account] = record
	H.burial_death_id = death_id
	if (tier >= 3)
		H.strip_last_rites()
	if (H.offered_to_god) // faith_offering.dm: a chosen reset, kept apart from a plain suicide, without the weakness
		record["offered"] = 1
		record["weak"] = 0
		to_chat(H, SPAN_NOTICE("You gave everything you knew. Nothing of it remains."))
		return
	if (gibbed || H.died_by_own_hand || H.justice_executed || tier >= 5) // faction_death.dm: a court's death mark wipes the character
		to_chat(H, SPAN_WARNING("Nothing of what you knew can be recovered from this death."))
		return
	record["kept"] = 1
	record["x"] = T.x
	record["y"] = T.y
	record["z"] = T.z
	record["cause"] = cause[1]
	record["name"] = "[H.real_name]"
	if (istext(H.origin_id) && length(H.origin_id) <= 40)
		record["people"] = H.origin_id // the next character returning here keeps it (peoples.dm)
	record["nodes"] = clean_recipe_node_ids(H.known_recipe_nodes)
	record["scholarship"] = clean_scholarship(H.scholarship)
	record["reading"] = clean_study_progress(H.study_progress)
	record["lessons"] = clean_scholar_lessons(H.scholar_lessons)
	record["mastery"] = clean_skill_mastery(H.skill_mastery)
	var/list/skills = list()
	for (var/stat in H.stats)
		var/list/pair = H.stats[stat]
		if (stat != "magic" && islist(pair) && pair.len == 2 && isnum(pair[1]) && isnum(pair[2]))
			skills[stat] = list(pair[1], pair[2])
	record["skills"] = skills
	var/obj/structure/bed/B = region_home_bed(account)
	record["bed"] = B && B.legacy_established(account, now) && death_legacy_near(record, get_turf(B)) ? 1 : 0
	burial_note_death(H, account, record) // death_burial.dm
	to_chat(H, SPAN_NOTICE("What you knew is not lost yet. For one day, a new character who starts within [DEATH_LEGACY_RANGE] tiles of here, beside your faction's recruitment station[record["bed"] ? " or at your own bed" : " or at a bed you had held for a day"], keeps it, less [death_legacy_loss_text(cause[1], returns)]."))

// TRUE when a character starting on T this way would get the record back.
/// Returns TRUE when the death legacy of account can be reached at turf T.
/proc/death_legacy_reachable(account, turf/T, by_station)
	var/list/record = death_legacy_record(account)
	if (!record || !T || !death_legacy_near(record, T))
		return FALSE
	if (by_station)
		return TRUE
	if (!record["bed"])
		return FALSE
	var/obj/structure/bed/B = region_home_bed(account)
	return B && B.legacy_established(account, record["at"]) && get_dist(T, get_turf(B)) <= 1 && T.z == B.z

// For the lobby's starting place question: what each choice keeps.
/// Returns the lobby preview text of this player's death legacy, or empty text.
/mob/new_player/proc/death_legacy_preview(list/factions, wilds)
	if (!client || !death_legacy_enabled())
		return ""
	var/account = client.owner_key()
	var/list/record = death_legacy_record(account)
	if (!record)
		return ""
	var/list/keeps = list()
	for (var/faction in factions)
		if (death_legacy_reachable(account, map.faction_start_turf(faction), TRUE))
			keeps += "with [faction]"
	var/obj/structure/bed/B = region_home_bed(account)
	var/bed = region_home_enabled() && B && B.valid_character_bed(null) && death_legacy_reachable(account, get_turf(B), FALSE)
	var/burial = burial_level(record) // death_burial.dm
	var/who = "[record["name"]] [death_legacy_cause_text(record["cause"])][burial ? " and was [burial_level_text(burial)]" : ""]"
	var/cost = death_legacy_loss_text(record["cause"], record["returns"], burial)
	var/bed_cost = death_legacy_loss_text(record["cause"], record["returns"] + DEATH_LEGACY_BED_EXTRA, burial)
	var/others = english_list(keeps, "", " or ")
	if (bed && keeps.len)
		return "\n\n[who]. Starting [others] keeps what they knew, less [cost]. Starting at your bed (the choice '[wilds]') keeps it less [bed_cost]."
	if (bed)
		return "\n\n[who]. Starting at your bed (the choice '[wilds]') keeps what they knew, less [bed_cost]."
	if (keeps.len)
		return "\n\n[who]. Starting [others] keeps what they knew, less [cost]. Any other start begins with nothing."
	return "\n\n[who] too far from your faction's station or a bed you had held for a day, so this character starts with nothing they knew."

// Called once a new character stands at its start. Returns TRUE when it took
// the record back.
/// Applies the death legacy of H's account when they return. Returns FALSE if none applies.
/proc/death_legacy_return(mob/living/human/H)
	if (!istype(H) || !H.client || IsGuestKey(H.client.key))
		return FALSE
	return death_legacy_apply(H, H.client.owner_key())

/// Applies the death legacy record of account to H. Returns TRUE when applied.
/proc/death_legacy_apply(mob/living/human/H, account)
	if (!death_legacy_enabled() || !istype(H) || !account)
		return FALSE
	var/list/record = death_legacies[account]
	if (!islist(record))
		return FALSE
	if (record["weak"])
		record["weak"] = 0
		H.death_weakness_left = DEATH_WEAKNESS_SECONDS
		to_chat(H, SPAN_WARNING("You are still shaken by your last death. For [round(DEATH_WEAKNESS_SECONDS / 60)] minutes of play you deal half damage to people. Animals are not affected."))
	var/by_station = H.started_with_faction
	H.started_with_faction = FALSE
	if (!death_legacy_reachable(account, get_turf(H), by_station))
		return FALSE
	var/tier = isnum(record["forget_tier"]) ? clamp(round(record["forget_tier"]), 0, 5) : death_legacy_tier_for(record["cause"], record["method"])
	// Violent deaths hold knowledge back for a 3-minute window while the corpse
	// can still be tampered with; the new body is playable immediately.
	var/settle_at = isnum(record["settle_at"]) ? record["settle_at"] : 0
	if (tier >= 1 && settle_at > world.realtime)
		H.pending_legacy_id = record["death_id"]
		H.pending_legacy_at = settle_at
		record["pending_by_station"] = by_station ? 1 : 0
		if (istext(record["people"]))
			H.legacy_people = record["people"]
		to_chat(H, SPAN_NOTICE("Your past memories are still settling. They will return in about [max(1, round((settle_at - world.realtime) / 600))] minute\s."))
		return TRUE
	return death_legacy_commit(H, account, record, by_station)

/// Settles a character's deferred death legacy once its pending window has elapsed (or immediately when force is TRUE).
/proc/death_legacy_settle_pending(mob/living/human/H, force = FALSE)
	if (!istype(H) || !H.pending_legacy_id)
		return FALSE
	if (!force && world.realtime < H.pending_legacy_at)
		return FALSE
	var/account = death_legacy_account(H)
	var/list/record = account ? death_legacies[account] : null
	var/expected_id = H.pending_legacy_id
	H.pending_legacy_id = null
	H.pending_legacy_at = 0
	if (!islist(record) || !record["kept"] || record["death_id"] != expected_id)
		return FALSE
	return death_legacy_commit(H, account, record, !!record["pending_by_station"])

/// Applies a resolved death legacy record onto H using Tier 0-5 leaf-first pruning.
/proc/death_legacy_commit(mob/living/human/H, account, list/record, by_station = FALSE)
	var/tier = isnum(record["forget_tier"]) ? clamp(round(record["forget_tier"]), 0, 5) : death_legacy_tier_for(record["cause"], record["method"])
	// Bed extra doubles loss only on Tier 0-1 (never wipes Tier 2-4 solo players).
	var/bed_extra = (by_station || tier >= 2) ? 0 : DEATH_LEGACY_BED_EXTRA * province_rank_bed_extra(account, get_turf(H))
	var/charged = record["returns"] + bed_extra
	var/burial = burial_level(record) // death_burial.dm
	var/list/legacy_loss = death_legacy_loss(record["cause"], charged, burial)
	var/list/nodes = clean_recipe_node_ids(record["nodes"])
	var/list/tloss = tier >= 1 ? death_legacy_tier_loss(tier, record["cause"], nodes.len, charged, burial) : list(legacy_loss[1], legacy_loss[2], legacy_loss[3], legacy_loss[4], 0, FALSE)
	if (tloss[4] > 0 || tloss[5] > 0)
		nodes = death_legacy_prune_nodes(nodes, tloss[4], tloss[5])
	H.known_recipe_nodes = nodes
	H.recipe_knowledge_initialized = TRUE
	var/list/scholarship = clean_scholarship(record["scholarship"])
	for (var/discipline in scholarship)
		scholarship[discipline] = round(scholarship[discipline] * (1 - tloss[2]), 0.01)
	H.scholarship = clean_scholarship(scholarship)
	H.study_progress = tloss[6] ? list() : clean_study_progress(record["reading"])
	H.scholar_lessons = clean_scholar_lessons(record["lessons"])
	H.skill_mastery = clean_skill_mastery(record["mastery"])
	var/list/skills = record["skills"]
	if (islist(skills))
		for (var/stat in skills)
			var/list/pair = skills[stat]
			if (!(stat in H.stats) || !islist(pair) || pair.len != 2 || !isnum(pair[1]) || !isnum(pair[2]))
				continue
			var/fraction = max(tloss[1], (stat in list("crafting", "dexterity")) ? tloss[3] : 0)
			var/list/kept = list()
			for (var/value in pair)
				kept += value > STAT_NORMAL ? round(value - (value - STAT_NORMAL) * fraction, 0.01) : value
			H.stats[stat] = kept
	H.refresh_recipe_knowledge_menus()
	if (istext(record["people"]))
		H.legacy_people = record["people"] // read once by choose_origin (origins.dm)
	to_chat(H, "<big><font color='#3d9e3d'><b>You remember what [record["name"]] knew.</b></font></big>")
	if (burial)
		to_chat(H, SPAN_NOTICE("[record["name"]] was [burial_level_text(burial)], and less was lost."))
	var/loss_summary = tier >= 1 ? death_legacy_tier_loss_text(tloss) : death_legacy_loss_text(record["cause"], charged, burial)
	to_chat(H, SPAN_NOTICE("Lost with that death: [loss_summary][by_station || tier >= 2 ? "" : ", [round(2 ** bed_extra, 0.01)] times for starting at a bed instead of your faction's station"]. [burial >= 2 ? "This return does not count towards doubling." : "Another return within a day costs double."]"))
	death_legacies[account] = list("at" = record["at"], "weak" = 0, "kept" = 0, "returns" = record["returns"] + (burial >= 2 ? 0 : 1), "used" = death_legacy_now())
	return TRUE

// ---------- Weakness after a death ----------

// Counts down only while the character is controlled and awake.
/// Counts down the death weakness of this mob over time.
/mob/living/human/proc/handle_death_weakness()
	death_legacy_settle_pending(src)
	update_amnesia_fog()
	note_awake_play()
	if (death_weakness_left <= 0)
		return
	var/last = death_weakness_checked
	death_weakness_checked = world.time
	if (inducedSSD || stat == DEAD || !last)
		return
	if (!client)
		var/datum/agent_character/C = agent_character_for(src)
		if (!C || (C.session_agent ? !C.handover_current(C.queue_generation) : !C.owner_agent))
			return
	var/played = min(5, (death_weakness_checked - last) / 10) // seconds; a stalled tick counts five at most
	death_weakness_left = max(0, death_weakness_left - played)
	if (death_weakness_left <= 0)
		to_chat(src, SPAN_NOTICE("You have found your strength again. You deal full damage to people."))

// Multiplier on combat damage this attacker deals to target.
/// Returns the damage scale for an attacker still weakened from a death against target.
/proc/death_weakness_scale(mob/living/attacker, mob/living/target)
	var/mob/living/human/H = attacker
	if (!istype(H) || H.death_weakness_left <= 0 || !istype(target, /mob/living/human) || target == attacker)
		return 1
	return DEATH_WEAKNESS_SCALE

// ---------- Saved with the world ----------

/// Returns a cleaned copy of a saved death legacy record, or null if invalid.
/proc/death_legacy_clean(list/one)
	if (!islist(one) || !isnum(one["at"]) || one["at"] <= 0)
		return null
	var/list/record = list("at" = round(one["at"]), "weak" = one["weak"] ? 1 : 0, "kept" = one["kept"] ? 1 : 0, "returns" = clamp(round(isnum(one["returns"]) ? one["returns"] : 0), 0, 6))
	if (isnum(one["used"]))
		record["used"] = round(one["used"])
	if (istext(one["death_id"]) && length(one["death_id"]) <= 96)
		record["death_id"] = one["death_id"]
	if (isnum(one["forget_tier"]))
		record["forget_tier"] = clamp(round(one["forget_tier"]), 0, 5)
	if (istext(one["method"]) && length(one["method"]) <= 24)
		record["method"] = one["method"]
	if (isnum(one["settle_at"]) && one["settle_at"] > 0)
		record["settle_at"] = round(one["settle_at"])
	if (one["pending_by_station"])
		record["pending_by_station"] = 1
	if (!record["kept"])
		return record
	if (!isnum(one["x"]) || !isnum(one["y"]) || !isnum(one["z"]) || !istext(one["cause"]) || length(one["cause"]) > 20)
		record["kept"] = 0
		return record
	record["x"] = round(one["x"])
	record["y"] = round(one["y"])
	record["z"] = round(one["z"])
	record["cause"] = one["cause"]
	record["name"] = istext(one["name"]) ? sanitize(copytext(one["name"], 1, 65)) : "Your last character"
	record["bed"] = one["bed"] ? 1 : 0
	record["nodes"] = clean_recipe_node_ids(one["nodes"])
	record["scholarship"] = clean_scholarship(one["scholarship"])
	record["reading"] = clean_study_progress(one["reading"])
	record["lessons"] = clean_scholar_lessons(one["lessons"])
	record["mastery"] = clean_skill_mastery(one["mastery"])
	var/list/skills = list()
	if (islist(one["skills"]))
		for (var/stat in one["skills"])
			var/list/pair = one["skills"][stat]
			if (istext(stat) && length(stat) <= 20 && skills.len < 40 && islist(pair) && pair.len == 2 && isnum(pair[1]) && isnum(pair[2]))
				skills[stat] = list(clamp(pair[1], 0, 1000), clamp(pair[2], 0, 1000))
	record["skills"] = skills
	var/list/rites = burial_rites_clean(one["rites"]) // death_burial.dm
	if (rites)
		record["rites"] = rites
	return record

// Drops what is spent: a record past its day keeps only a weakness still
// owed (for a week) and the count of returns (for its own day).
/// Removes expired or invalid death legacy records.
/proc/death_legacy_prune()
	var/now = death_legacy_now()
	for (var/account in death_legacies.Copy())
		var/list/record = death_legacies[account]
		if (!islist(record) || !isnum(record["at"]))
			death_legacies -= account
			continue
		var/age = now - record["at"]
		if (age >= burial_record_hours(record, DEATH_LEGACY_HOURS) && record["kept"])
			record["kept"] = 0
			record -= list("x", "y", "z", "cause", "name", "bed", "nodes", "scholarship", "reading", "lessons", "mastery", "skills", "rites")
		var/used_lately = isnum(record["used"]) && now - record["used"] < DEATH_LEGACY_HOURS
		if (age >= burial_record_hours(record, DEATH_LEGACY_HOURS) && !used_lately && !(record["weak"] && age < DEATH_LEGACY_WEAK_HOURS))
			death_legacies -= account
	while (death_legacies.len > DEATH_LEGACY_LIMIT)
		death_legacies.Cut(1, 2)

/map_storage/death_legacy_capture()
	death_legacy_prune()
	if (!death_legacies.len)
		return null
	return list("version" = 2, "accounts" = death_legacies.Copy())

// The loaded save's records replace nothing newer: a death since this world
// started (none before the load in practice) wins.
/map_storage/death_legacy_loaded(list/round_state)
	var/list/saved = islist(round_state) ? round_state["death_legacy"] : null
	if (!valid_death_legacy_record(saved))
		return
	var/list/accounts = saved["accounts"]
	for (var/account in accounts)
		if (account in death_legacies)
			continue
		var/list/record = death_legacy_clean(accounts[account])
		if (record)
			death_legacies[account] = record
	death_legacy_prune()

#undef DEATH_LEGACY_RANGE
#undef DEATH_LEGACY_HOURS
#undef DEATH_LEGACY_BED_HOURS
#undef DEATH_LEGACY_BED_EXTRA
#undef DEATH_LEGACY_WEAK_HOURS
#undef DEATH_LEGACY_LIMIT
#undef DEATH_WEAKNESS_SECONDS
#undef DEATH_WEAKNESS_SCALE
#undef DEATH_LEGACY_PENDING_DS
#undef AMNESIA_FOG_ENTER
#undef AMNESIA_FOG_CLEAR

/obj/item/projectile/var/tmp/death_weakened = FALSE
