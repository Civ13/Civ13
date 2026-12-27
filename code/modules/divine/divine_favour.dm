// ============================================================
// Divine reserve, favour and disfavour (staff-played gods plan, PR 3).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Reserve: each god has one, in a shared file so every region spends the
// same pool. Only worship pays into it: GOD_BALANCE "reserve_share" (20%) of
// every charge that reaches one of its temples (ward_refill, repository.dm)
// and the full value of offerings left at an altar or holy site of one of its
// faiths (Offer to the god). It fills by at most "reserve_daily" (1000) a day
// and holds "reserve_capacity" (2000) times the god's might. Feeds gather in
// memory and are written every few minutes, and always before a spend.
//
// Favour and disfavour: a god grants one of four tiers to a mortal, paid from
// the reserve. Disfavour is the mirror at the same cost. Effects:
//   Favour         mood +2, a faint glow on examine for anyone with magic 20+
//   Strong         and learning and skill gains +10%
//   High           and half hunger and thirst, 10% less damage taken
//   True           and every stat +5 (Civ13 stats run near 100)
// Land era and the god's might scale strength and duration; land era also
// divides the cost, as for all magic. Never permanent, never deadly. One
// favour or disfavour on a character at a time; at most "favour_high_daily"
// (3) High or True a day per god. Never on the god's own characters, other
// staff, characters sharing an account, computer or address with the god's
// player, anyone in custody, or anyone not Discord-verified; persistent maps
// only. Disfavour only on the god's own followers, followers it renounced,
// its apostates, or anyone carrying its defiler mark (divine_marked_by).
// Saved on the character and carried by region travel (region_travel_faith.dm).
// ============================================================

#define DIVINE_RESERVE_FILE "data/divine_reserve.json"
#define DIVINE_RESERVE_FLUSH 3000 // deciseconds between writes of gathered feeds
#define DIVINE_DAY 864000
#define DIVINE_HOUR 36000

var/global/list/divine_reserve_data = null     // the shared reserve file, loaded on first use
var/global/list/divine_reserve_pending = null  // god -> charge gathered here, not yet written
var/global/divine_reserve_next_flush = 0

/mob/living/human
	var/list/divine_favour = null       // saved: list("god", "tier", "sign", "until", "power", "at")
	var/divine_renounced_by = null      // saved: the god that last renounced this character
	var/divine_offered_today = 0        // saved: offering value given today; travels
	var/divine_offered_day = 0          // saved: day number of divine_offered_today; travels

// ---- Tiers -----------------------------------------------------------------------

/proc/divine_favour_tiers()
	var/list/T = god_balance("favour_tiers")
	if (islist(T) && T.len == 4)
		return T
	return list(
		list("name" = "Favour", "hours" = 6, "cost" = 25),
		list("name" = "Strong favour", "hours" = 12, "cost" = 75),
		list("name" = "High favour", "hours" = 12, "cost" = 200),
		list("name" = "True favour", "hours" = 24, "cost" = 500),
	)

/proc/divine_favour_name(tier, sign)
	var/list/T = divine_favour_tiers()
	var/list/row = T[clamp(tier, 1, 4)]
	return sign < 0 ? replacetextEx(replacetextEx(row["name"], "Favour", "Disfavour"), "favour", "disfavour") : row["name"]

// What a tier costs god now. Ethos changes it (divine_domains.dm).
/proc/divine_favour_cost(god, tier, sign)
	var/list/T = divine_favour_tiers()
	var/list/row = T[clamp(tier, 1, 4)]
	return round(magic_era_cost(row["cost"]) * divine_ethos_mult(god, sign))

// ---- Reserve -----------------------------------------------------------------------

/proc/divine_reserve_path()
	return account_shared_whole_file("divine_reserve.json", DIVINE_RESERVE_FILE)

/proc/divine_reserve_load(fresh = FALSE)
	var/path = divine_reserve_path()
	if (islist(divine_reserve_data) && !account_whole_file_stale(path, fresh))
		return divine_reserve_data
	divine_reserve_data = list()
	if (!fexists(path))
		return divine_reserve_data
	var/list/raw = null
	try
		raw = json_decode(file2text(path))
	catch
		raw = null
	if (!islist(raw))
		return divine_reserve_data
	for (var/god in raw)
		var/list/row = raw[god]
		if (istext(god) && islist(row) && isnum(row["charge"]))
			divine_reserve_data[god] = list("charge" = max(0, row["charge"]), "day" = isnum(row["day"]) ? row["day"] : 0, "fed" = isnum(row["fed"]) ? max(0, row["fed"]) : 0, "at" = isnum(row["at"]) ? row["at"] : world.realtime)
	return divine_reserve_data

/proc/divine_reserve_capacity(god)
	if (divine_minor_patron(god)) // divine_rising.dm
		return round(800 * magic_god_might(god))
	return round(god_balance_num("reserve_capacity", 2000) * magic_god_might(god))

// Writes the feeds gathered here into the shared file, under the daily cap.
/proc/divine_reserve_flush()
	divine_reserve_next_flush = world.time + DIVINE_RESERVE_FLUSH
	if (!islist(divine_reserve_pending) || !divine_reserve_pending.len)
		return FALSE
	var/list/L = divine_reserve_load(TRUE)
	var/today = round(world.realtime / DIVINE_DAY)
	var/daily = god_balance_num("reserve_daily", 1000)
	for (var/god in divine_reserve_pending)
		var/amount = divine_reserve_pending[god]
		var/list/row = islist(L[god]) ? L[god] : list("charge" = 0, "day" = today, "fed" = 0, "at" = world.realtime)
		if (isnum(row["at"]) && world.realtime > row["at"])
			row["charge"] = divine_reserve_soft_decay(row["charge"], divine_reserve_capacity(god), world.realtime - row["at"])
		if (row["day"] != today)
			row["day"] = today
			row["fed"] = 0
		var/room = min(daily - row["fed"], divine_reserve_capacity(god) - row["charge"])
		var/added = max(0, min(amount, room))
		row["charge"] += added
		row["fed"] += added
		row["at"] = world.realtime
		L[god] = row
	divine_reserve_pending = list()
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	return TRUE

// Gathers charge for a god. Written within a few minutes.
/proc/divine_reserve_feed(god, amount)
	god = divine_book_key(god)
	if (!god || !isnum(amount) || amount <= 0 || pantheon_god_fallen(god))
		return 0
	if (!islist(divine_reserve_pending))
		divine_reserve_pending = list()
	amount *= divine_council_feed_m() // divine_council.dm
	divine_reserve_pending[god] = (divine_reserve_pending[god] || 0) + amount
	if (world.time >= divine_reserve_next_flush)
		divine_reserve_flush()
	return amount

// A temple's share (ward_refill, repository.dm).
/proc/divine_reserve_from_temple(obj/repo, added)
	if (!istype(repo) || !repo.magic_repo_temple || !repo.magic_repo_deity || added <= 0)
		return 0
	return divine_reserve_feed(repo.magic_repo_deity, added * god_balance_num("reserve_share", 0.2))

/proc/divine_reserve_of(god)
	god = divine_book_key(god)
	divine_reserve_flush()
	var/list/L = divine_reserve_load()
	var/list/row = L[god]
	if (!islist(row))
		return 0
	var/elapsed = isnum(row["at"]) && world.realtime > row["at"] ? world.realtime - row["at"] : 0
	return divine_reserve_soft_decay(row["charge"], divine_reserve_capacity(god), elapsed)

// Takes amount from the reserve. FALSE (nothing taken) when it is short.
/proc/divine_reserve_spend(god, amount, actor, act, target)
	god = divine_book_key(god)
	if (!god || !isnum(amount) || amount < 0)
		return FALSE
	divine_reserve_flush()
	var/list/L = divine_reserve_load(TRUE)
	var/list/row = L[god]
	if (!islist(row))
		return FALSE
	var/elapsed = isnum(row["at"]) && world.realtime > row["at"] ? world.realtime - row["at"] : 0
	row["charge"] = divine_reserve_soft_decay(row["charge"], divine_reserve_capacity(god), elapsed)
	if (row["charge"] < amount)
		return FALSE
	row["charge"] -= amount
	row["at"] = world.realtime
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	divine_log_add(god, actor, act, target, amount, "reserve now [round(row["charge"])]")
	return TRUE

// Moves charge between gods (holy war outcome, staff gods plan PR 6).
/proc/divine_reserve_move(from_god, to_god, share, actor)
	from_god = divine_book_key(from_god)
	to_god = divine_book_key(to_god)
	var/amount = round(divine_reserve_of(from_god) * share)
	if (amount <= 0 || !divine_reserve_spend(from_god, amount, actor, "paid", to_god))
		return 0
	var/list/L = divine_reserve_load(TRUE)
	var/list/row = islist(L[to_god]) ? L[to_god] : list("charge" = 0, "day" = round(world.realtime / DIVINE_DAY), "fed" = 0)
	row["charge"] = min(divine_reserve_capacity(to_god), row["charge"] + amount)
	L[to_god] = row
	account_whole_file_save(divine_reserve_path(), json_encode(L))
	return amount

// ---- Offerings at altars and holy sites ------------------------------------------------

// Value of one offered thing for a god, or 0 when it is worth nothing.
/proc/divine_offering_value(atom/A)
	if (istype(A, /mob/living/simple_animal))
		var/mob/living/simple_animal/M = A
		if (M.stat != DEAD)
			return 0
		return clamp(round(M.maxHealth / 10), 1, god_balance_num("carcass_max", 40))
	if (!istype(A, /obj/item))
		return 0
	if (istype(A, /obj/item/stack/money))
		var/obj/item/stack/money/C = A
		return C.is_metal_coin() ? C.value * C.amount * god_balance_num("coin_offering_rate", 1) : 0 // coin_mint.dm: metal coins only, by metal content
	var/list/values = god_balance("offering_values")
	if (!islist(values))
		return 0
	var/best_len = 0
	var/value = 0
	for (var/path_text in values)
		var/path = text2path(path_text)
		if (path && istype(A, path) && length(path_text) > best_len && isnum(values[path_text]))
			best_len = length(path_text)
			value = values[path_text]
	if (!value)
		return 0
	var/obj/item/stack/S = A
	if (istype(S))
		value *= S.amount
	return value

/obj/structure/altar/verb/offer_to_the_god()
	set name = "Offer to the god"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated() || !Adjacent(H))
		return
	H.divine_offer_at(src)

/mob/living/human/proc/divine_offer_at(obj/structure/altar/A)
	var/god = (istext(A.religion) && A.religion != "none") ? faith_god_of(A.religion) : null
	if (!god || pantheon_god_fallen(god) || !magic_access_applies())
		to_chat(src, SPAN_NOTICE("You sense no god here to take it."))
		return FALSE
	var/atom/movable/gift = get_active_hand()
	if (!gift && istype(pulling, /mob/living/simple_animal))
		gift = pulling
	var/value = gift ? divine_offering_value(gift) : 0
	if (!value)
		to_chat(src, SPAN_WARNING("Hold something of worth to offer, or drag a dead animal to the altar."))
		return FALSE
	var/today = round(world.realtime / DIVINE_DAY)
	if (divine_offered_day != today)
		divine_offered_day = today
		divine_offered_today = 0
	var/cap = god_balance_num("offering_daily_each", 200)
	if (divine_offered_today >= cap)
		to_chat(src, SPAN_NOTICE("The altar seems to want nothing more from you today."))
		return FALSE
	value = min(value, cap - divine_offered_today)
	to_chat(src, SPAN_NOTICE("You lay [gift] on [A] and bow your head."))
	if (!do_after(src, 50, A) || QDELETED(gift) || QDELETED(A) || !A.Adjacent(src) || (gift != get_active_hand() && gift != pulling))
		return FALSE
	divine_offered_today += value
	divine_reserve_feed(god, value)
	divine_trial_note(src, "offer", value, A) // divine_trials.dm
	log_game("[key_name(src)] offered [gift] ([gift.type]) worth [value] to [god] at [A] ([A.x],[A.y],[A.z]).")
	if (ismob(gift))
		stop_pulling()
	qdel(gift)
	to_chat(src, SPAN_NOTICE("You leave it on [A]. <i>It is taken.</i>"))
	return TRUE

// ---- Favour on the character ------------------------------------------------------------

// The favour or disfavour on this character, or null once it has passed.
/mob/living/human/proc/divine_favour_now()
	if (!islist(divine_favour))
		return null
	if (!isnum(divine_favour["until"]) || world.realtime >= divine_favour["until"])
		divine_favour = null
		if (client)
			to_chat(src, SPAN_NOTICE("<i>The feeling that someone was watching you has passed.</i>"))
		return null
	return divine_favour

/mob/living/human/proc/divine_favour_tier(sign)
	var/list/F = divine_favour_now()
	return (F && F["sign"] == sign) ? F["tier"] : 0

/mob/living/human/proc/divine_favour_power()
	var/list/F = divine_favour_now()
	return F && isnum(F["power"]) ? F["power"] : 1

// collect_mood_rest_parts (via faith_uplift_mood, faith_worship.dm).
/mob/living/human/proc/divine_favour_mood(list/parts)
	divine_relic_mood(parts) // divine_relics.dm
	var/list/F = divine_favour_now()
	if (!F)
		return
	var/amount = max(1, round(2 * F["power"]))
	if (F["sign"] > 0)
		parts["a strange good fortune"] = amount
	else
		parts["a creeping ill fortune"] = -amount

// trait_skill_gain_mult and trait_scholarship_gain_mult (playstyle_traits.dm).
/mob/living/human/proc/divine_favour_learning_m()
	var/list/F = divine_favour_now()
	. = divine_relic_learning_m() // divine_relics.dm
	if (!F || F["tier"] < 2)
		return
	return . * (1 + F["sign"] * min(0.25, 0.1 * F["power"]))

// justice_ward_hunger_m (faction_magic_law.dm): food and water drain.
/mob/living/human/proc/divine_favour_hunger_m()
	var/list/F = divine_favour_now()
	if (!F || F["tier"] < 3)
		return 1
	return F["sign"] > 0 ? max(0.25, 1 - 0.5 * F["power"]) : 1 + min(1, 0.5 * F["power"])

// organ take_damage (organ_external.dm): damage taken.
/mob/living/human/proc/divine_favour_damage_m()
	var/list/F = divine_favour_now()
	if (!F || F["tier"] < 3)
		return 1
	return 1 - F["sign"] * min(0.25, 0.1 * F["power"])

// getStat (human_stats.dm): added to every stat.
/mob/living/human/proc/divine_favour_stat()
	if (!islist(divine_favour)) // cheap: getStat runs often
		return 0
	var/list/F = divine_favour_now()
	if (!F || F["tier"] < 4)
		return 0
	return F["sign"] * max(1, round(god_balance_num("true_stat_bonus", 5) * F["power"]))

// Close examine (taboo_examine(), taboo_powers.dm): seen only by those with magic 20+.
/mob/living/human/proc/divine_favour_examine(mob/living/human/viewer)
	. = divine_champion_examine(viewer) + divine_marks_examine(viewer) // divine_trials.dm, divine_holy_war.dm
	if (!istype(viewer) || viewer == src || !islist(divine_favour) || viewer.getStatCoeff("magic") <= 0)
		return
	var/list/F = divine_favour_now()
	if (!F || viewer.stats["magic"][1] < 20)
		return
	return . + (F["sign"] > 0 ? "<br><i>A faint light seems to rest on [src].</i>" : "<br><i>A faint shadow seems to cling to [src].</i>")

// Region travel (region_travel_faith.dm): a clean copy of a carried favour, or null.
/proc/divine_favour_clean(list/F)
	if (!islist(F) || !istext(F["god"]) || !length(F["god"]) || length(F["god"]) > 64)
		return null
	if (!isnum(F["tier"]) || !isnum(F["sign"]) || !isnum(F["until"]) || F["until"] <= world.realtime)
		return null
	var/power = isnum(F["power"]) ? clamp(F["power"], 0.35, 2.45) : 1
	var/until = min(F["until"], world.realtime + 48 * DIVINE_HOUR)
	return list("god" = F["god"], "tier" = clamp(round(F["tier"]), 1, 4), "sign" = F["sign"] < 0 ? -1 : 1, "until" = until, "power" = power, "at" = isnum(F["at"]) ? F["at"] : world.realtime)

// ---- Granting ------------------------------------------------------------------------------

// Why god may not touch H with sign (1 favour, -1 disfavour), or null when it may.
/proc/divine_favour_refusal(god, mob/living/human/H, sign, player_ckey)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return "they are not alive"
	if (!magic_access_applies())
		return "favour works only on persistent worlds"
	if (!god_feature_enabled("favour"))
		return "favour is switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	var/why = divine_person_refusal(H, player_ckey)
	if (why)
		return why
	if (pantheon_player(god) == H.magic_key())
		return "that is your own character"
	if (H.divine_favour_now())
		return "they already carry a [H.divine_favour["sign"] > 0 ? "favour" : "disfavour"]"
	if (sign < 0)
		var/theirs = divine_book_key(H.divine_patron)
		if (theirs != god && divine_book_key(H.divine_renounced_by) != god && divine_book_key(H.arcane_apostate_of) != god && !H.divine_marked_by(god))
			return "a god may curse only its own followers, those it renounced, its apostates and those who carry its mark"
	return null

// Why no god played by player_ckey may touch H at all, or null. Every act on a
// person asks this (divine_domains.dm too).
/proc/divine_person_refusal(mob/living/human/H, player_ckey)
	if (!istype(H) || QDELETED(H))
		return "they are not alive"
	var/key = H.magic_key()
	if (!key || !magic_key_allowed(key))
		return "they are not Discord-verified"
	if (H.divine_is_own_god() || divine_is_admin_staff(key) || admin_datums[key])
		return "they are staff or a god's own character"
	if (player_ckey && key == ckey(player_ckey))
		return "that is your own character"
	if (player_ckey && H.client)
		var/client/P = directory[ckey(player_ckey)]
		if (P && (P.computer_id == H.client.computer_id || P.address == H.client.address))
			return "they share a computer or address with you"
	if (H.justice_custody_kind)
		return "they are in custody"
	return null

// Lays the favour on H. Returns TRUE once paid and laid. cost_m: a price
// multiplier, below 1 when an avatar gives it by touch (divine_avatar_touch.dm).
/proc/divine_favour_lay(god, mob/living/human/H, tier, sign, actor, cost_m = 1)
	god = divine_book_key(god)
	tier = clamp(round(tier), 1, 4)
	sign = sign < 0 ? -1 : 1
	if (divine_favour_refusal(god, H, sign, actor))
		return FALSE
	var/list/T = divine_favour_tiers()
	var/list/row = T[tier]
	var/cost = round(divine_favour_cost(god, tier, sign) * cost_m)
	if (tier >= 3 && pantheon_daily_count(god, "favour_high") >= god_balance_num("favour_high_daily", 3))
		return FALSE
	if (!divine_reserve_spend(god, cost, actor, sign > 0 ? "favoured" : "disfavoured", H.magic_key()))
		return FALSE
	if (tier >= 3)
		pantheon_daily_use(god, "favour_high", god_balance_num("favour_high_daily", 3))
	var/power = clamp(magic_god_power(1, god), 0.35, 2.45)
	var/hours = row["hours"] * min(power, 1.5)
	H.divine_favour = list("god" = god, "tier" = tier, "sign" = sign, "until" = world.realtime + round(hours * DIVINE_HOUR), "power" = round(power, 0.01), "at" = world.realtime)
	if (H.client)
		to_chat(H, sign > 0 ? SPAN_NOTICE("<i>A warmth settles on you, as if someone were watching you kindly.</i>") : SPAN_WARNING("<i>A chill settles on you, as if someone were watching you.</i>"))
	return TRUE

/mob/living/human/proc/divine_favour_lift(god, actor)
	var/list/F = divine_favour_now()
	if (!F || F["god"] != divine_book_key(god))
		return FALSE
	divine_favour = null
	divine_log_add(god, actor, "lifted", magic_key(), 0, "[divine_favour_name(F["tier"], F["sign"])] on [real_name]")
	if (client)
		to_chat(src, SPAN_NOTICE("<i>The feeling that someone was watching you has passed.</i>"))
	return TRUE

#undef DIVINE_RESERVE_FILE
#undef DIVINE_RESERVE_FLUSH
#undef DIVINE_DAY
#undef DIVINE_HOUR
