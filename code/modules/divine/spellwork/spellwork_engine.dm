// ============================================================
// Composable Spellwork DAGs (threshold-chime realized) & C13SPELL/1 Grimoires
// (Track 2 Phase 3). Hidden mechanic: keep out of changelog lines, the wiki
// and the public Crafting Atlas.
// ------------------------------------------------------------
// Bounded non-Turing 4-stage DAG:
//   1 Trigger -> 0-2 Filters -> 1 Selector -> 1 Effect
// Max 5 nodes, max depth 4, zero loops, zero mutable RAM, zero cross-spell
// chaining (spellwork_dispatch_depth > 0), 16-entry runtime dedup ring,
// global budget world_budget_take("spellwork", 32).
// ============================================================

#define SPELLWORK_VERSION 1
#define SPELLWORK_PREFIX "C13SPELL/1/"
#define SPELLWORK_MAX_BYTES 4096
#define SPELLWORK_MAX_NODES 5
#define SPELLWORK_MAX_DEPTH 4
#define SPELLWORK_MAX_FILTERS 2
#define SPELLWORK_DEDUP_CAP 16
#define SPELLWORK_TICK_BUDGET 32
#define SPELLWORK_CD_OBJ 20
#define SPELLWORK_CD_MOB 100
#define SPELLWORK_REPO_RANGE 7
#define SPELLWORK_LIFT_RANGE 3
#define SPELLWORK_LIFT_IMMUNE_DS 300      // 30 seconds
#define SPELLWORK_DRAFTS_MAX 8

var/global/spellwork_dispatch_depth = 0
var/global/list/spellwork_dedup_ring = null
var/global/list/spellwork_active_bindings = null

/mob/living/human
	var/list/spellwork_drafts = null          // saved: up to 8 C13SPELL/1 strings; travels
	var/tmp/spellwork_lift_immune_until = 0   // world.time immunity after Lift/Hold

/proc/spellwork_triggers()
	var/static/list/T
	if (!T)
		T = list("door_opened", "direct_phrase", "container_open", "crit_enter", "reagent_poured", "border_crossed", "crime_attempt")
	return T

/proc/spellwork_filters()
	var/static/list/F
	if (!F)
		F = list("has_talisman", "spoken_passphrase", "has_papers", "has_oath", "not_caster", "night_only")
	return F

/proc/spellwork_selectors()
	var/static/list/S
	if (!S)
		S = list("local_object", "triggering_mob", "caster_self", "nearby_mobs_2")
	return S

/proc/spellwork_effects()
	var/static/list/E
	if (!E)
		E = list("chime", "glimmer", "seal_door", "soothe", "mark_omen", "lift_hold")
	return E

/proc/spellwork_binding_cap(mob/living/human/H)
	if (!istype(H))
		return 0
	if (H.magic_repos_kept().len)
		return 12
	if (H.faith_sanctified())
		return 8
	return 4

/proc/spellwork_repo_era_allowed(tier, age = null)
	if (!isnum(age))
		age = map ? map.ordinal_age : 3
	if (tier >= 5)
		return age >= 3
	if (tier == 4)
		return age >= 2
	if (tier == 3)
		return age >= 1
	return TRUE

// Mundane counterplay: iron/fire deals 1.25x damage to warded doors/altars.
/proc/arcane_mundane_damage_mult(obj/item/W)
	if (!istype(W))
		return 1
	if (W.damtype == "fire")
		return 1.25
	var/t = lowertext("[W.type] [W.name]")
	if (findtext(t, "iron") || findtext(t, "steel") || findtext(t, "torch"))
		return 1.25
	return 1

// Age 0-1 mundane detection: lit flame item or salt/ash reagents on same storey double drain.
/proc/spellwork_mundane_disrupt(turf/T, atom/anchor = null)
	if (!istype(T))
		return FALSE
	var/atom/ref = anchor ? anchor : T
	for (var/obj/item/I in range(2, T))
		if (storey_out_of_reach(ref, I))
			continue
		if (istype(I, /obj/item/weapon/flame))
			var/obj/item/weapon/flame/FL = I
			if (FL.lit)
				return TRUE
		if (I.reagents && (I.reagents.has_reagent("salt") || I.reagents.has_reagent("ash") || I.reagents.has_reagent("wood_ash")))
			return TRUE
	return FALSE

// Portable unbound blueprint datum (zero world IDs/coords/ckeys/DM).
/datum/spellgraph
	should_save = FALSE
	var/title = "Untitled Work"
	var/trigger = null
	var/list/filters = null
	var/selector = null
	var/effect = null
	var/domain = "hearth"

/datum/spellgraph/proc/validate()
	if (!(trigger in spellwork_triggers()))
		return "unknown trigger"
	if (!(selector in spellwork_selectors()))
		return "unknown selector"
	if (!(effect in spellwork_effects()))
		return "unknown effect"
	var/list/F = islist(filters) ? filters : list()
	if (F.len > SPELLWORK_MAX_FILTERS)
		return "too many filters"
	for (var/fid in F)
		if (!(fid in spellwork_filters()))
			return "unknown filter"
	var/total_nodes = 3 + F.len
	if (total_nodes > SPELLWORK_MAX_NODES)
		return "exceeds max nodes"
	// Lift/Hold strictly requires Direct IC Phrase (never Door Opened or remote triggers).
	if (effect == "lift_hold" && trigger != "direct_phrase")
		return "lift_hold requires direct_phrase trigger"
	return null

/datum/spellgraph/proc/encode_code()
	var/err = validate()
	if (err)
		return null
	var/list/payload = list(
		"v" = SPELLWORK_VERSION,
		"t" = copytext(sanitize("[title]", 48), 1, 49),
		"tr" = trigger,
		"f" = islist(filters) ? filters.Copy() : list(),
		"s" = selector,
		"e" = effect,
		"d" = istext(domain) ? copytext(domain, 1, 24) : "hearth",
	)
	var/json = json_encode(payload)
	var/code = "[SPELLWORK_PREFIX][json]"
	return length(code) <= SPELLWORK_MAX_BYTES ? code : null

/proc/spellgraph_decode(raw_code)
	if (!istext(raw_code) || length(raw_code) > SPELLWORK_MAX_BYTES)
		return null
	if (findtext(raw_code, SPELLWORK_PREFIX) != 1)
		return null
	var/body = copytext(raw_code, length(SPELLWORK_PREFIX) + 1)
	var/list/P = null
	try
		P = json_decode(body)
	catch
		return null
	if (!islist(P) || P["v"] != SPELLWORK_VERSION)
		return null
	// Reject any world IDs, coordinates, ckeys, or raw DM references.
	for (var/banned in list("ckey", "persistent_id", "x", "y", "z", "ref", "dm"))
		if (banned in P)
			return null
	var/datum/spellgraph/G = new()
	G.title = istext(P["t"]) ? copytext(sanitize(P["t"], 48), 1, 49) : "Untitled Work"
	G.trigger = P["tr"]
	G.filters = islist(P["f"]) ? P["f"].Copy() : list()
	G.selector = P["s"]
	G.effect = P["e"]
	G.domain = istext(P["d"]) ? copytext(P["d"], 1, 24) : "hearth"
	if (G.validate())
		return null
	return G

// Runtime dedup ring (max 16 entries) preventing duplicate/re-entrant firing.
/proc/spellwork_dedup_seen(key)
	LAZYINITLIST(spellwork_dedup_ring)
	if (key in spellwork_dedup_ring)
		return TRUE
	spellwork_dedup_ring += key
	while (spellwork_dedup_ring.len > SPELLWORK_DEDUP_CAP)
		spellwork_dedup_ring.Cut(1, 2)
	return FALSE

// Hardened Lift/Hold: controlled descent (0 fall damage, max Stun(1) if disrupted), 30s immunity.
/proc/spellwork_try_lift_hold(mob/living/human/caster, mob/living/human/target, disrupted = FALSE)
	if (!istype(caster) || !istype(target) || QDELETED(caster) || QDELETED(target))
		return FALSE
	if (caster.stat != CONSCIOUS || target.stat == DEAD)
		return FALSE
	if (caster.z != target.z || get_dist(caster, target) > SPELLWORK_LIFT_RANGE)
		return FALSE
	if (!(target in view(SPELLWORK_LIFT_RANGE, caster)) || storey_blocks(caster, target))
		return FALSE
	if (world.time < target.spellwork_lift_immune_until)
		return FALSE
	var/turf/origin = get_turf(target)
	if (!istype(origin) || origin.density)
		return FALSE
	target.spellwork_lift_immune_until = world.time + SPELLWORK_LIFT_IMMUNE_DS
	// Controlled descent: never triggers resolve_lower_level_impact(), 0 fall damage.
	target.forceMove(origin)
	if (disrupted)
		target.Stun(1)
	target.visible_message(SPAN_NOTICE("[target] is gently lifted and set back down."))
	return TRUE

/proc/spellwork_filters_pass(list/filters, mob/living/human/actor, mob/living/human/caster, obj/repo)
	if (!islist(filters) || !filters.len)
		return TRUE
	for (var/fid in filters)
		switch (fid)
			if ("not_caster")
				if (actor && caster && actor == caster)
					return FALSE
			if ("night_only")
				if (!(time_of_day == "Night" || time_of_day == "Dark Night"))
					return FALSE
			if ("has_talisman")
				var/ok = FALSE
				if (istype(actor))
					for (var/obj/item/I in list(actor.l_hand, actor.r_hand))
						if (istype(I, /obj/item/clothing/accessory/armband/talisman))
							ok = TRUE
							break
				if (!ok)
					return FALSE
			if ("has_oath")
				var/ok = FALSE
				if (istype(actor))
					for (var/obj/item/weapon/paper/P in list(actor.l_hand, actor.r_hand))
						if (P.oath_witnessed)
							ok = TRUE
							break
				if (!ok)
					return FALSE
	return TRUE

// Safe non-reentrant DAG execution against a Repository anchor.
/proc/spellwork_execute(datum/spellgraph/G, obj/repo, mob/living/human/actor, atom/target_atom = null, mob/living/human/caster = null)
	if (!istype(G) || G.validate())
		return FALSE
	if (spellwork_dispatch_depth > 0)
		return FALSE // zero cross-spell chaining
	if (!spellwork_filters_pass(G.filters, actor, caster, repo))
		return FALSE
	// Pre-validate lift_hold before spending budget or draining charge.
	if (G.effect == "lift_hold")
		if (!istype(caster) || !istype(actor) || caster.stat != CONSCIOUS || actor.stat == DEAD)
			return FALSE
		if (caster.z != actor.z || get_dist(caster, actor) > SPELLWORK_LIFT_RANGE || !(actor in view(SPELLWORK_LIFT_RANGE, caster)) || storey_blocks(caster, actor))
			return FALSE
		if (world.time < actor.spellwork_lift_immune_until)
			return FALSE
	if (!world_budget_take("spellwork", SPELLWORK_TICK_BUDGET, 1))
		return FALSE
	if (istype(repo))
		var/turf/RT = get_turf(repo)
		var/turf/AT = target_atom ? get_turf(target_atom) : (actor ? get_turf(actor) : null)
		// Suspend silently if endpoint moved, broke, or crossed regions (never relink).
		if (!RT || !AT || RT.z != AT.z || get_dist(RT, AT) > SPELLWORK_REPO_RANGE)
			return FALSE
		if (!spellwork_repo_era_allowed(repo.magic_repo_tier))
			return FALSE
	var/dedup_key = "[G.trigger]|[G.effect]|[actor ? actor.real_name : ""]|[round(world.time / 10)]"
	if (spellwork_dedup_seen(dedup_key))
		return FALSE
	var/cost = 5
	if (G.effect == "lift_hold")
		cost = 15
	else if (G.effect == "seal_door")
		cost = 10
	if (istype(repo) && spellwork_mundane_disrupt(get_turf(repo), repo))
		cost *= 2 // salt/ash/lit torch doubles drain
	cost = magic_era_cost(cost, (G.effect == "soothe" || G.effect == "chime"))
	if (istype(repo) && !ward_drain(repo, cost, actor))
		return FALSE
	spellwork_dispatch_depth++
	. = TRUE
	try
		switch (G.effect)
			if ("chime")
				if (target_atom)
					target_atom.visible_message(SPAN_NOTICE("<i>A soft chime echoes from \the [target_atom].</i>"))
			if ("glimmer")
				if (target_atom)
					target_atom.visible_message(SPAN_NOTICE("<i>A faint glimmer flickers across \the [target_atom].</i>"))
			if ("soothe")
				if (istype(actor))
					actor.adjust_mood(1, "a calming presence")
			if ("seal_door")
				if (istype(target_atom, /obj/structure/simple_door))
					var/obj/structure/simple_door/D = target_atom
					if (D.state)
						D.Close()
					D.visible_message(SPAN_NOTICE("<i>\The [D] shuts firmly on its own.</i>"))
			if ("mark_omen")
				if (istype(actor))
					to_chat(actor, SPAN_WARNING("<i>A quiet chill marks the moment.</i>"))
			if ("lift_hold")
				. = spellwork_try_lift_hold(caster, actor, FALSE)
	catch(var/exception/e)
		log_debug("spellwork_execute error: [e]")
		. = FALSE
	spellwork_dispatch_depth--

// Grimoire & memorized drafts (<=8, wiped on non-funeral death / Offering of the Self).
/mob/living/human/proc/spellwork_save_draft(raw_code)
	var/datum/spellgraph/G = spellgraph_decode(raw_code)
	if (!G)
		return FALSE
	var/clean = G.encode_code()
	if (!clean)
		return FALSE
	LAZYINITLIST(spellwork_drafts)
	if (clean in spellwork_drafts)
		return TRUE
	if (spellwork_drafts.len >= SPELLWORK_DRAFTS_MAX)
		return FALSE
	spellwork_drafts += clean
	return TRUE

/mob/living/human/proc/spellwork_wipe_drafts()
	spellwork_drafts = null

/proc/spellwork_clean_drafts(list/raw)
	if (!islist(raw))
		return null
	. = list()
	for (var/code in raw)
		if (length(.) >= SPELLWORK_DRAFTS_MAX)
			break
		var/datum/spellgraph/G = spellgraph_decode(code)
		if (G)
			var/clean = G.encode_code()
			if (clean)
				. += clean
	return length(.) ? . : null

#undef SPELLWORK_VERSION
#undef SPELLWORK_PREFIX
#undef SPELLWORK_MAX_BYTES
#undef SPELLWORK_MAX_NODES
#undef SPELLWORK_MAX_DEPTH
#undef SPELLWORK_MAX_FILTERS
#undef SPELLWORK_DEDUP_CAP
#undef SPELLWORK_TICK_BUDGET
#undef SPELLWORK_CD_OBJ
#undef SPELLWORK_CD_MOB
#undef SPELLWORK_REPO_RANGE
#undef SPELLWORK_LIFT_RANGE
#undef SPELLWORK_LIFT_IMMUNE_DS
#undef SPELLWORK_DRAFTS_MAX
