// ============================================================
// Rising to godhood (playable gods expansion, step 7). Hidden mechanic: keep it
// out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// A Champion who has served "rise_days" and fulfilled "rise_trials" of its god's
// trials (one a day counts) can become a minor god under that god:
//   1. the god calls them (Champion in the god's window);
//   2. the Champion answers (IC > Answer your god's call) with a name and a domain;
//   3. staff with permission rights approve or refuse (Pantheon > Answer a rising).
// Approval costs the patron "rise_cost". The player then plays the new god and has
// the god verbs, as if staff had given them the God rank (divine_god_role.dm). Their
// character lives on as an ordinary person, no longer Champion.
//
// A minor god has one domain and a reserve of at most "minor_reserve", and can't
// raise gods of its own. A god has at most "minor_gods_max" of them. Staff take one
// away with Retire a god, which also ends its player's god verbs. Kill switch:
// "rising" (config/god_balance.json): no new minor gods, and those there are can't
// be played until it is on again.
// ============================================================

#define RISING_DAY 864000
#define RISING_OPEN_DAYS 30

// The rising in a god's record, or null (pantheon_clean_god). With "god" the
// Champion has answered and staff decide.
/proc/divine_rising_clean(list/R)
	if (!islist(R) || !istext(R["account"]) || !istext(R["name"]) || !isnum(R["at"]) || R["at"] + RISING_OPEN_DAYS * RISING_DAY <= world.realtime)
		return null
	. = list("account" = R["account"], "name" = R["name"], "at" = R["at"])
	var/name = istext(R["god"]) ? divine_clean_name(R["god"], 40) : null
	if (name && (R["domain"] in pantheon_domains()))
		.["god"] = name
		.["domain"] = R["domain"]

/proc/divine_rising_of(god)
	var/list/row = pantheon_god(god, FALSE)
	return row ? divine_rising_clean(row["rising"]) : null

// The god a minor god serves, or null for any other god.
/proc/divine_minor_patron(god)
	var/list/row = pantheon_god(god, FALSE)
	return row && istext(row["patron"]) ? row["patron"] : null

/proc/divine_minor_gods_of(god)
	. = list()
	god = divine_book_key(god)
	for (var/other in pantheon_all_gods())
		if (divine_minor_patron(other) == god && !pantheon_god_fallen(other))
			. += other

// divine_god_role_has (divine_god_role.dm): whether who plays a minor god that stands.
/proc/divine_minor_player(who)
	var/list/entry = divine_identity_of(who)
	if (!entry || !god_feature_enabled("rising"))
		return FALSE
	var/list/row = pantheon_god(entry["name"], FALSE)
	return row && istext(row["patron"]) && row["status"] != "fallen"

// divine_trial_reward (divine_trials.dm): H fulfilled a trial of god.
/proc/divine_rising_note(god, mob/living/human/H)
	if (H.divine_champion_god() != god)
		return
	var/list/L = pantheon_load(TRUE)
	var/list/C = L["gods"][god]["champion"]
	if (!islist(C) || C["counted"] == pantheon_today())
		return
	C["counted"] = pantheon_today()
	C["trials"] = (C["trials"] || 0) + 1
	pantheon_save()

// "4 of 10 trials, 12 of 30 days"
/proc/divine_rising_progress(god)
	var/list/C = divine_champion_of(god)
	if (!C)
		return null
	var/days = max(0, round((world.realtime - C["since"]) / RISING_DAY))
	return "[C["trials"] || 0] of [god_balance_num("rise_trials", 10)] trials, [days] of [god_balance_num("rise_days", 30)] days"

// Why god's Champion can't rise now, or null.
/proc/divine_rising_refusal(god)
	god = divine_book_key(god)
	if (!magic_access_applies())
		return "a Champion rises only on persistent worlds"
	if (!god_feature_enabled("rising"))
		return "rising is switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	if (divine_minor_patron(god))
		return "a minor god can't raise another"
	var/list/C = divine_champion_of(god)
	if (!C)
		return "you have no Champion"
	if ((C["trials"] || 0) < god_balance_num("rise_trials", 10) || world.realtime - C["since"] < god_balance_num("rise_days", 30) * RISING_DAY)
		return "your Champion has more to do: [divine_rising_progress(god)]"
	if (divine_identity_of(C["account"]) || divine_identity_is_staff(C["account"]))
		return "their player plays a god or is staff"
	if (!magic_key_allowed(C["account"]))
		return "they are not Discord-verified"
	if (divine_minor_gods_of(god).len >= god_balance_num("minor_gods_max", 2))
		return "you have [god_balance_num("minor_gods_max", 2)] minor gods already"
	if (divine_reserve_of(god) < god_balance_num("rise_cost", 500))
		return "your reserve holds less than [god_balance_num("rise_cost", 500)]"
	return null

// The god calls its Champion.
/proc/divine_rising_call(god, actor)
	god = divine_book_key(god)
	if (divine_rising_refusal(god) || divine_rising_of(god))
		return FALSE
	var/list/C = divine_champion_of(god)
	var/list/L = pantheon_load(TRUE)
	L["gods"][god]["rising"] = list("account" = C["account"], "name" = C["name"], "at" = world.realtime)
	pantheon_save()
	divine_log_add(god, actor, "called its Champion to rise", C["account"], 0, C["name"])
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.divine_champion_god() == god)
			H.divine_champion_refresh_verbs()
			to_chat(H, SPAN_NOTICE("<big><i>[divine_label_for(god)] calls you to stand beside it as a god. Use Answer your god's call in the IC tab.</i></big>"))
	return TRUE

// Ends a rising without a new god. staff: refused by staff.
/proc/divine_rising_drop(god, actor, staff = FALSE)
	god = divine_book_key(god)
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][god]
	if (!islist(row) || !row["rising"])
		return FALSE
	var/list/R = row["rising"]
	row -= "rising"
	pantheon_save()
	divine_log_add(god, actor, staff ? "rising refused by staff" : "called off a rising", R["account"], 0, R["name"])
	if (staff)
		faith_god_tell(god, "Staff did not approve the rising of [R["name"]].")
	for (var/mob/living/human/H in human_mob_list)
		if (!QDELETED(H) && H.magic_key() == R["account"] && H.real_name == R["name"])
			H.divine_champion_refresh_verbs()
			to_chat(H, SPAN_NOTICE("<i>The call of [divine_label_for(god)] fades. You remain its Champion.</i>"))
	return TRUE

// Why name can't be a new god's name, or null.
/proc/divine_rising_name_refusal(name)
	name = divine_clean_name(name, 40)
	if (!name || !divine_book_key(name))
		return "that is no name for a god"
	if (pantheon_god(name, FALSE) || (divine_book_key(name) in pantheon_all_gods()))
		return "a god has that name"
	return null

// The Champion's answer: the name and domain it would have.
/mob/living/human/proc/divine_rising_answer(name, domain)
	var/god = divine_champion_god()
	var/list/R = god ? divine_rising_of(god) : null
	if (!R || R["account"] != magic_key() || R["name"] != real_name || R["god"] || divine_rising_name_refusal(name) || !(domain in pantheon_domains()))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	R["god"] = divine_clean_name(name, 40)
	R["domain"] = domain
	L["gods"][god]["rising"] = R
	pantheon_save()
	divine_champion_refresh_verbs()
	divine_log_add(god, null, "Champion answered the call", magic_key(), 0, "[R["god"]], of [domain]")
	faith_god_tell(god, "[real_name] has answered: [R["god"]], of [domain]. Staff will decide.")
	message_admins("[key_name_admin(src)], Champion of [divine_label_for(god)], asks to become the minor god [R["god"]] (of [domain]). Someone with permission rights can answer in Divine Patron > Pantheon > Answer a rising.")
	return TRUE

// Staff approve: the Champion's player has a god of their own from now on.
/proc/divine_rising_approve(god, actor)
	god = divine_book_key(god)
	var/list/R = divine_rising_of(god)
	if (!R || !R["god"] || divine_rising_refusal(god) || divine_rising_name_refusal(R["god"]))
		return FALSE
	var/list/C = divine_champion_of(god)
	if (C["account"] != R["account"] || C["name"] != R["name"])
		return FALSE
	var/key = divine_book_key(R["god"])
	if (!divine_reserve_spend(god, god_balance_num("rise_cost", 500), actor, "raised a minor god", R["account"]))
		return FALSE
	if (!divine_set_identity(R["account"], R["god"], null) || !pantheon_god(key))
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/row = L["gods"][key]
	row["patron"] = god
	row["domains"] = list(R["domain"])
	row["domains_at"] = world.realtime
	L["gods"][god] -= "rising"
	pantheon_save()
	divine_champion_set(god, null, actor)
	pantheon_want_relation(god, key, "allied", actor)
	pantheon_want_relation(key, god, "allied", actor)
	divine_log_add(key, actor, "rose to godhood", R["account"], 0, "[R["name"]], under [divine_label_for(god)]")
	divine_god_role_refresh_clients()
	faith_god_tell(god, "[R["name"]] has risen. [divine_label_for(key)] stands beside you, and you have no Champion now.")
	var/client/C2 = directory[R["account"]]
	if (C2)
		to_chat(C2, SPAN_NOTICE("<big>You have become the god [divine_label_for(key)], under [divine_label_for(god)].</big> Use Divine Patron, then Speak as a god, to take it up. Your character lives on as an ordinary person, and you can't use your powers on it."))
	return TRUE

#undef RISING_DAY
#undef RISING_OPEN_DAYS
