// ============================================================
// Weather and sickness rites (staff-played gods plan, after PR 6). Hidden
// mechanic: keep it out of changelog lines, the wiki and the public Crafting
// Atlas.
// ------------------------------------------------------------
// A god spends its reserve (divine_favour.dm) on the sky over one of its
// faiths' temples or holy sites in this land, or on one mortal's sickness:
//   Send rain        a storm that reaches the place in about 3 minutes
//   Send a tempest   a severe storm (blizzard, monsoon or sandstorm by climate)
//   Send a heat wave a heat system over the place
//   Clear the sky    disperses the storms over the place now
//   Lift a sickness  cures one living person's illness (no wounds healed)
//   Send a sickness  a flu, only on those the god may curse (as disfavour)
// Costs and the daily cap ("rite_daily", shared by all six) live in
// config/god_balance.json under "rite_costs"; land era divides the cost, as for
// all magic. Persistent worlds only; a sleeping or fallen god can't; the kill
// switch is "rites". Every rite is written to the divine log. Followers near
// the place only see the weather; nothing names the god.
// ============================================================

#define DIVINE_RITE_ARRIVE 1800 // deciseconds until a called storm reaches the place

/proc/divine_rite_kinds()
	return list("rain" = "Send rain", "tempest" = "Send a tempest", "heat" = "Send a heat wave", "clear" = "Clear the sky", "cure" = "Lift a sickness", "sicken" = "Send a sickness")

// A god of the storms or the sky pays half for the weather, and a god of
// healing half for sickness. Ethos prices the sickness rites (divine_domains.dm).
/proc/divine_rite_cost(kind, god)
	var/list/C = god_balance("rite_costs")
	var/base = islist(C) && isnum(C[kind]) ? C[kind] : list("rain" = 100, "tempest" = 300, "heat" = 150, "clear" = 75, "cure" = 60, "sicken" = 150)[kind]
	if (!isnum(base))
		return 0
	var/sickness = kind == "cure" || kind == "sicken"
	if (god && (sickness ? divine_has_domain(god, "healing") : (divine_has_domain(god, "storms") || divine_has_domain(god, "sky"))))
		base *= 0.5
	if (sickness)
		base *= divine_ethos_mult(god, kind == "cure" ? 1 : -1)
	return max(0, round(magic_era_cost(base))) // magic_era.dm

// Why god can't work any rite now, or null.
/proc/divine_rite_refusal(god, kind)
	if (!magic_access_applies())
		return "rites work only on persistent worlds"
	if (!god_feature_enabled("rites"))
		return "rites are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (!(kind in divine_rite_kinds()))
		return "no such rite"
	if (pantheon_daily_count(god, "rite") >= god_balance_num("rite_daily", 3))
		return "you have worked [god_balance_num("rite_daily", 3)] rites today already"
	if (divine_means_of(god) < divine_rite_cost(kind, god)) // divine_alliances.dm
		return "your reserve holds less than [divine_rite_cost(kind, god)]"
	return null

// The temples and holy sites of god's faiths in this land, by a label naming the faith and place.
/proc/divine_rite_altars(god)
	god = divine_book_key(god)
	. = list()
	if (!god)
		return
	for (var/faith in faith_god_faiths(god)) // faith_gods.dm
		var/obj/R = faith_temple_here(faith) // faith_temples.dm
		if (R && isturf(R.loc))
			.["[faith] temple at [R.x],[R.y] (level [R.z])"] = R
	for (var/obj/structure/altar/A in faith_site_markers) // faith_holy_sites.dm
		if (!QDELETED(A) && isturf(A.loc) && istext(A.religion) && faith_god_of(A.religion) == god)
			.["[A.religion] holy site at [A.x],[A.y] (level [A.z])"] = A

// Spends and counts one rite. TRUE when paid.
/proc/divine_rite_pay(god, kind, actor, target)
	if (divine_rite_refusal(god, kind))
		return FALSE
	if (!pantheon_daily_use(god, "rite", god_balance_num("rite_daily", 3)))
		return FALSE
	var/list/names = divine_rite_kinds()
	return divine_spend_shared(god, divine_rite_cost(kind, god), actor, lowertext(names[kind]), target)

// The sky rites over A, a temple or holy site from divine_rite_altars(). TRUE when the sky answers.
/proc/divine_rite_sky(god, kind, obj/A, actor)
	if (!istype(A) || QDELETED(A) || !isturf(A.loc) || !(kind in list("rain", "tempest", "heat", "clear")))
		return FALSE
	var/list/places = divine_rite_altars(god)
	var/found = FALSE
	for (var/label in places)
		if (places[label] == A)
			found = TRUE
	if (!found)
		return FALSE
	if (kind != "clear" && weather_systems.len >= WEATHER_SYSTEM_MAX)
		return FALSE
	if (!divine_rite_pay(god, kind, actor, "[A.name] at [A.x],[A.y],[A.z]"))
		return FALSE
	switch (kind)
		if ("rain")
			weather_system_spawn(WEATHER_SYSTEM_STORM, FALSE, A.x, A.y, DIVINE_RITE_ARRIVE) // weather_systems.dm
		if ("tempest")
			weather_system_spawn(WEATHER_SYSTEM_STORM, TRUE, A.x, A.y, DIVINE_RITE_ARRIVE)
		if ("heat")
			weather_system_spawn(WEATHER_SYSTEM_HEAT, FALSE, A.x, A.y, DIVINE_RITE_ARRIVE)
		if ("clear")
			weather_disperse(A)
	log_game("Divine rite: [actor] worked [kind] for [god] over [A.name] at [A.x],[A.y],[A.z].")
	return TRUE

// Why god can't lift or send a sickness on H, or null.
/proc/divine_rite_sickness_refusal(god, mob/living/human/H, kind, player_ckey)
	if (kind == "sicken")
		var/why = divine_favour_refusal(god, H, -1, player_ckey) // divine_favour.dm: who may be cursed
		if (why && !findtext(why, "already carry"))
			return why
		if (H.disease)
			return "they are already ill"
		return null
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return "they are not alive"
	if (!H.disease && H.disease_type == "none")
		return "they are not ill"
	if (H.divine_is_own_god() || (H.client && admin_datums[H.client.ckey]))
		return "they are staff or a god's own character"
	if (player_ckey && H.ckey == ckey(player_ckey))
		return "that is your own character"
	return null

/proc/divine_rite_sickness(god, mob/living/human/H, kind, actor)
	if (!(kind in list("cure", "sicken")) || divine_rite_sickness_refusal(god, H, kind, actor))
		return FALSE
	if (!divine_rite_pay(god, kind, actor, H.real_name))
		return FALSE
	if (kind == "cure")
		H.admin_cure_disease() // random_verbs.dm: the illness only, no wounds
		to_chat(H, SPAN_NOTICE("The fever leaves you all at once."))
	else
		H.disease = TRUE
		H.disease_type = "flu"
		H.disease_progression = 0
		to_chat(H, SPAN_WARNING("A chill settles in your bones."))
	log_game("Divine rite: [actor] worked [kind] for [god] on [key_name(H)].")
	return TRUE

#undef DIVINE_RITE_ARRIVE
