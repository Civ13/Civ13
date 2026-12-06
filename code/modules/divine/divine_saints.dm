// ============================================================
// Saints (staff-played gods plan, PR 7). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// A god may raise one of its dead to a saint: its fallen Champion, or a martyr
// who gave themselves at an altar of one of its faiths (faith_offering.dm).
// The saint is a named figure in the god's pantheon record: the faithful see
// it in the Pray list ("Saint <name>, of <god>") and at altars (Learn of the
// gods), and a prayer to a saint reaches the god, who answers it. A saint has
// no player and no powers. At most GOD_BALANCE "saints_max" (5) per god; the
// kill switch is "saints". Raising a saint is written to the divine log; the
// record keeps the name, the kind, the faith and the date, never an account.
// ============================================================

/proc/divine_saints_clean(list/S)
	if (!islist(S))
		return null
	. = list()
	var/list/names = list()
	for (var/list/row in S)
		var/name = divine_clean_name(row["name"], 40)
		if (!name || (name in names) || length(.) >= 10)
			continue
		names += name
		var/list/clean = list("name" = name, "kind" = row["kind"] == "champion" ? "champion" : "martyr")
		if (istext(row["faith"]) && length(row["faith"]) <= 64)
			clean["faith"] = row["faith"]
		if (isnum(row["at"]))
			clean["at"] = row["at"]
		. += list(clean)
	var/list/L = .
	if (!L.len)
		return null

/proc/divine_saints_of(god)
	var/list/row = pantheon_god(god, FALSE)
	var/list/S = row ? divine_saints_clean(row["saints"]) : null
	return S || list()

// The dead god may raise now: label -> list(name, kind, faith, body).
/proc/divine_saint_candidates(god)
	god = divine_book_key(god)
	. = list()
	if (!god)
		return
	var/list/faiths = faith_god_faiths(god) // faith_gods.dm
	var/list/taken = list()
	for (var/list/S in divine_saints_of(god))
		taken += S["name"]
	var/list/champion = divine_champion_of(god) // divine_trials.dm
	for (var/mob/living/human/H in human_mob_list)
		if (QDELETED(H) || H.stat != DEAD)
			continue
		var/list/M = H.offering_memorial
		if (H.offered_to_god && islist(M) && (M["faith"] in faiths) && !M["saint"] && !(M["name"] in taken))
			.["[M["name"]] (martyr of [M["faith"]])"] = list("name" = M["name"], "kind" = "martyr", "faith" = M["faith"], "body" = H)
		else if (islist(champion) && champion["name"] == H.real_name && champion["account"] == H.magic_key() && !(H.real_name in taken))
			.["[H.real_name] (your fallen Champion)"] = list("name" = H.real_name, "kind" = "champion", "faith" = H.religion, "body" = H)

// Why god can't raise a saint now, or null.
/proc/divine_saint_refusal(god)
	if (!magic_access_applies())
		return "saints are raised only on persistent worlds"
	if (!god_feature_enabled("saints"))
		return "saints are switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (length(divine_saints_of(god)) >= god_balance_num("saints_max", 5))
		return "you have [god_balance_num("saints_max", 5)] saints already"
	return null

// Raises candidate C (from divine_saint_candidates()). TRUE when raised.
/proc/divine_saint_raise(god, list/C, actor)
	god = divine_book_key(god)
	if (!islist(C) || divine_saint_refusal(god))
		return FALSE
	var/mob/living/human/H = C["body"]
	if (!istype(H) || QDELETED(H) || H.stat != DEAD)
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return FALSE
	var/list/S = divine_saints_clean(row["saints"]) || list()
	for (var/list/old in S)
		if (old["name"] == C["name"])
			return FALSE
	S += list(list("name" = C["name"], "kind" = C["kind"], "faith" = C["faith"], "at" = world.realtime))
	row["saints"] = S
	if (C["kind"] == "champion")
		row -= "champion" // the Champion's place is free again
	pantheon_save()
	if (C["kind"] == "martyr" && islist(H.offering_memorial))
		H.offering_memorial["saint"] = 1
	divine_log_add(god, actor, "raised a saint", null, 0, "[C["name"]], [C["kind"]]")
	for (var/mob/living/human/M in human_mob_list)
		if (!QDELETED(M) && M.client && M.stat != DEAD && (divine_book_key(M.divine_patron) == god || (M.religion in faith_god_faiths(god))))
			to_chat(M, SPAN_NOTICE("<i>You feel that [C["name"]] has been taken up among the saints of [divine_label_for(god)].</i>"))
	log_game("Saints: [actor] raised [C["name"]] ([C["kind"]]) as a saint of [god].")
	return TRUE

// Takes a saint from the god's record. TRUE when removed.
/proc/divine_saint_remove(god, name, actor)
	god = divine_book_key(god)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row))
		return FALSE
	var/list/S = divine_saints_clean(row["saints"]) || list()
	for (var/list/old in S)
		if (old["name"] == name)
			S -= list(old)
			if (S.len)
				row["saints"] = S
			else
				row -= "saints"
			pantheon_save()
			divine_log_add(god, actor, "let a saint go", null, 0, name)
			return TRUE
	return FALSE

// divine_god_choices() (identity.dm): Pray list labels for god's saints -> the god's name.
/proc/divine_saint_choices(god, god_name, god_label)
	. = list()
	for (var/list/S in divine_saints_of(god))
		.["Saint [S["name"]], of [god_label]"] = god_name

// pantheon_public_lines() (pantheon.dm).
/proc/divine_saints_line(god)
	var/list/names = list()
	for (var/list/S in divine_saints_of(god))
		names += "Saint [S["name"]]"
	return names.len ? "; saints: [english_list(names)]" : ""
