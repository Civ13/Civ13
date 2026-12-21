// ============================================================
// Crew life: articles, the duty tally, shanties, swinging across
// (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 5.
//
// - The duty tally. Every job of the ship's work (hull_duty_done: bailing,
//   pumping, swabbing, splicing, caulking, the capstan, trimming) and every
//   half minute standing lookout counts points for the sailor on the ship
//   they did it aboard, double when it counts most: in a storm, or while
//   lines hold her. The tally is kept on the character, by ship name, and
//   travels with them between regions until the haul is shared out.
// - Ship's articles (on her papers, saved with the register): how many
//   shares a captain, an officer (helmsman, engineer, gunner) and a hand
//   draw, and how much of the haul goes by the tally rather than by rank.
//   The captain's say holds back or adds up to SEA_SAY_MAX shares to any
//   sailor's draw, written in the papers' log for the crew to read.
// - Sharing out. At the tiller her captain or an owner shares out the coin
//   in an open chest or crate beside the tiller among her crew aboard, by
//   the articles and the tally. The share-out is logged on the papers, and
//   the tallies for her are spent.
// - Shanties. While an instrument is played aboard, her capstan, sail
//   handling and pumps go SEA_SHANTY_FACTOR times as long for everyone
//   aboard.
// - Swinging across. While lines hold her, someone beside her mast can
//   swing on a line to the other ship's deck within SEA_SWING_REACH tiles:
//   quicker than walking the boarding lines.
// ============================================================

#define SEA_TALLY_LOOKOUT 1
#define SEA_SHANTY_FACTOR 0.8
#define SEA_SHANTY_LINGER 100
#define SEA_SWING_REACH 4
#define SEA_SWING_TIME 10
#define SEA_SAY_MAX 1
#define SEA_SHARE_LOG_MAX 6
#define SEA_TALLY_SHIPS_MAX 10

/mob/living/human
	// Duty tally by ship name: points not yet shared out.
	var/list/sea_tally = null

/datum/craft
	var/tmp/shanty_until = 0

/datum/craft_register
	// Shares by rank and the weight of the tally (0 to 100 per cent).
	var/list/articles = null
	// The captain's say: character name -> shares held back or added.
	var/list/say = null
	var/list/share_log = null

// ---- The articles ----

/// Returns the shares or tally setting of the given article key, using the default if none is set.
/datum/craft_register/proc/article(key)
	var/list/defaults = list("captain" = 2, "officer" = 1.5, "hand" = 1, "tally" = 50)
	if (islist(articles) && isnum(articles[key]))
		return articles[key]
	return defaults[key]

/// Returns the rank name, captain, officer or hand, for a crew role.
/datum/craft_register/proc/rank_of_role(role)
	if (role == CRAFT_ROLE_CAPTAIN)
		return "captain"
	if (role in list(CRAFT_ROLE_HELMSMAN, CRAFT_ROLE_ENGINEER, CRAFT_ROLE_GUNNER))
		return "officer"
	return "hand"

// Shares this sailor draws by rank and the captain's say.
/// Returns the number of shares H is due, from their rank and any extra say granted by the captain.
/datum/craft_register/proc/rank_shares(mob/living/human/H)
	var/role = role_of(H)
	if (isnull(role) && is_owner(H))
		role = crew.len ? CRAFT_ROLE_HAND : CRAFT_ROLE_CAPTAIN
	. = article(rank_of_role(role))
	if (islist(say) && isnum(say[H.real_name]))
		. = max(0, . + say[H.real_name])

/// Returns the articles of the ship as readable text.
/datum/craft_register/proc/articles_text()
	return "Articles: a captain draws [article("captain")] share\s, an officer [article("officer")], a hand [article("hand")]; [article("tally")]% of a haul goes by the duty tally."

/// Adds a line to the share log, dropping the oldest when it is full.
/datum/craft_register/proc/log_share(text)
	LAZYADD(share_log, text)
	while (share_log.len > SEA_SHARE_LOG_MAX)
		share_log.Cut(1, 2)

// Fields for register_state() and back (craft_register.dm).
/// Writes the articles, say and share log into the saved state list.
/datum/craft_register/proc/articles_state(list/state)
	if (islist(articles))
		state["articles"] = articles
	if (LAZYLEN(say))
		state["say"] = say
	if (LAZYLEN(share_log))
		state["share_log"] = share_log

/// Restores the articles, say and share log from the saved state list, limiting values to their allowed range.
/datum/craft_register/proc/articles_restore(list/state)
	if (islist(state["articles"]))
		articles = list()
		for (var/key in list("captain", "officer", "hand", "tally"))
			if (isnum(state["articles"][key]))
				articles[key] = clamp(state["articles"][key], 0, key == "tally" ? 100 : 10)
	if (islist(state["say"]))
		for (var/who in state["say"])
			if (istext(who) && isnum(state["say"][who]))
				LAZYSET(say, who, clamp(state["say"][who], -SEA_SAY_MAX, SEA_SAY_MAX))
	if (islist(state["share_log"]))
		for (var/line in state["share_log"])
			if (istext(line))
				log_share(copytext(line, 1, 300))

// ---- The duty tally ----

// TRUE while the work aboard her counts double.
/// Returns TRUE when duty on this craft counts double: grappled, struck or in a storm warning.
/datum/craft/proc/tally_hot()
	return grapple || struck || (ledger && ledger.storm_warned)

/// Adds duty tally points for H on the craft they stand on, doubled when the craft is hot. Returns the points added.
/proc/sea_tally_add(mob/living/human/H, points = 1)
	if (!istype(H))
		return 0
	var/datum/craft/C = craft_at(get_turf(H))
	if (!C || !C.ledger)
		return 0
	if (C.tally_hot())
		points *= 2
	LAZYINITLIST(H.sea_tally)
	if (!(C.name in H.sea_tally) && H.sea_tally.len >= SEA_TALLY_SHIPS_MAX)
		H.sea_tally.Cut(1, 2)
	H.sea_tally[C.name] = min(100000, (H.sea_tally[C.name] || 0) + points)
	return points

/// Returns the duty tally points this mob has earned on the named ship.
/mob/living/human/proc/tally_for(ship_name)
	return (islist(sea_tally) && isnum(sea_tally[ship_name])) ? sea_tally[ship_name] : 0

// The tally of everyone aboard her, as her tiller shows it.
/// Returns text listing the duty tally of everyone aboard.
/datum/craft/proc/tally_text()
	if (!body)
		return ""
	var/list/lines = list()
	for (var/mob/living/human/H in body.aboard())
		var/points = H.tally_for(name)
		if (points > 0)
			lines += "[H.real_name] [round(points)]"
	return lines.len ? "Duty tally: [jointext(lines, ", ")]." : "No duty is tallied aboard her yet."

// One ledger step: whoever stands her lookout earns a little.
/// Awards duty tally points to the current lookout.
/datum/hull_ledger/proc/tally_lookout()
	var/mob/living/human/watch = lookout()
	return watch ? sea_tally_add(watch, SEA_TALLY_LOOKOUT) : 0

// ---- Sharing out ----

// The money in open chests and crates beside her tiller.
/// Returns the money stacks lying in open crates and chests near at.
/proc/sea_haul_money(atom/at)
	. = list()
	for (var/obj/structure/closet/crate/C in range(1, at))
		if (C.opened && !storey_out_of_reach(C, at))
			for (var/obj/item/stack/money/M in storey_contents(get_turf(C), C))
				. |= M

// Splits the money among her crew aboard by the articles and the tally.
// Returns list(name = list(path = amount)) of what each drew, or a text why not.
/// Shares the coin in open chests beside at among the crew by the ship's articles. Returns a refusal text or the result.
/datum/craft/proc/share_out(mob/living/human/by, atom/at)
	var/datum/craft_register/R = register
	if (!R || !R.party)
		return "she has no papers and so no articles"
	var/list/money = sea_haul_money(at)
	if (!money.len)
		return "there is no coin in an open chest or crate beside the tiller"
	var/list/crew_aboard = list()
	for (var/mob/living/human/H in body.aboard())
		if (H.stat != DEAD && R.is_crew(H))
			crew_aboard += H
	if (!crew_aboard.len)
		return "none of her crew are aboard"
	var/rank_total = 0
	var/tally_total = 0
	for (var/mob/living/human/H in crew_aboard)
		rank_total += R.rank_shares(H)
		tally_total += H.tally_for(name)
	var/w = tally_total > 0 ? R.article("tally") / 100 : 0
	var/list/weight = list()
	for (var/mob/living/human/H in crew_aboard)
		var/by_rank = rank_total > 0 ? R.rank_shares(H) / rank_total : 1 / crew_aboard.len
		var/by_tally = tally_total > 0 ? H.tally_for(name) / tally_total : 0
		weight[H] = (1 - w) * by_rank + w * by_tally
	// Sum the coin by kind.
	var/list/totals = list()
	for (var/obj/item/stack/money/M in money)
		totals[M.type] = (totals[M.type] || 0) + M.amount
		qdel(M)
	. = list()
	for (var/kind in totals)
		var/total = totals[kind]
		var/paid = 0
		for (var/mob/living/human/H in crew_aboard)
			var/amount = round(total * weight[H])
			if (amount <= 0)
				continue
			paid += amount
			sea_pay(H, kind, amount)
			LAZYINITLIST(.[H.real_name])
			.[H.real_name][kind] = amount
		// What does not divide goes to whoever shares it out.
		if (total - paid > 0)
			sea_pay(by, kind, total - paid)
	var/list/parts = list()
	for (var/mob/living/human/H in crew_aboard)
		parts += "[H.real_name] [round(weight[H] * 100)]%"
		if (islist(H.sea_tally))
			H.sea_tally -= name
	R.log_share("[by.real_name] shared out a haul: [jointext(parts, ", ")].")
	crew_message(SPAN_NOTICE("<b>[by] shares out the haul by the articles:</b> [jointext(parts, ", ")]."))
	log_game("[key_name(by)] shared out a haul aboard the [name]: [jointext(parts, ", ")].")

/// Creates a money stack of kind and amount and gives it to H, dropping it if their hands are full.
/proc/sea_pay(mob/living/human/H, kind, amount)
	var/obj/item/stack/money/M = new kind(get_turf(H), amount)
	if (!H.put_in_hands(M))
		M.forceMove(get_turf(H))
	return M

// ---- Papers and the tiller ----

/// Returns extra paper menu choices for the captain or owner: setting the articles and the captain's say.
/datum/craft/proc/articles_papers_extra(mob/living/human/H, datum/craft_register/R)
	. = list()
	if (R.party && (R.is_owner(H) || R.role_of(H) == CRAFT_ROLE_CAPTAIN))
		. += list("Set the articles", "The captain's say")

/// Handles the papers menu choices for setting the articles or the captain's say. Returns TRUE when it handled the choice.
/datum/craft/proc/articles_papers_action(mob/living/human/H, datum/craft_register/R, choice, atom/at)
	if (!(choice in list("Set the articles", "The captain's say")) || !papers_still_valid(H, R, at))
		return FALSE
	if (choice == "Set the articles")
		var/list/keys = list("A captain's shares" = "captain", "An officer's shares" = "officer", "A hand's shares" = "hand", "The tally's weight" = "tally")
		var/pick = WWinput(H, R.articles_text(), papers_title, "Cancel", keys + list("Cancel"))
		if (isnull(keys[pick]))
			return TRUE
		var/key = keys[pick]
		var/value = player_input(H, key == "tally" ? "How much of a haul goes by the duty tally, in per cent (0 to 100)?" : "How many shares (0 to 10)?", papers_title, R.article(key), "num", null, TRUE)
		if (!isnum(value) || !papers_still_valid(H, R, at))
			return TRUE
		LAZYINITLIST(R.articles)
		R.articles[key] = clamp(round(value, key == "tally" ? 1 : 0.5), 0, key == "tally" ? 100 : 10)
		R.log_share("[H.real_name] set the articles: [pick] [R.articles[key]].")
		crew_message(SPAN_NOTICE("[H] sets the [name]'s articles. [R.articles_text()]"))
		return TRUE
	var/list/names = list()
	for (var/who in R.crew)
		names += who
	if (!names.len)
		to_chat(H, SPAN_WARNING("No crew are listed."))
		return TRUE
	var/who = WWinput(H, "Whose share do you hold back or add to?", papers_title, "Cancel", names + list("Cancel"))
	if (!(who in names))
		return TRUE
	var/list/steps = list("Hold back a share" = -1, "Hold back half a share" = -0.5, "As the articles say" = 0, "Add half a share" = 0.5, "Add a share" = 1)
	var/pick = WWinput(H, "[who]'s draw, by your say as captain. The crew can read it in the papers.", papers_title, "Cancel", steps + list("Cancel"))
	if (isnull(steps[pick]) || !papers_still_valid(H, R, at))
		return TRUE
	if (steps[pick])
		LAZYSET(R.say, who, steps[pick])
	else if (R.say)
		R.say -= who
	R.log_share("[H.real_name]: [who] - [lowertext(pick)].")
	crew_message(SPAN_NOTICE("[H] puts [who]'s share down in the papers: [lowertext(pick)]."))
	return TRUE

// What her papers show the crew.
/// Returns the articles and share log text shown on the ship's papers.
/datum/craft/proc/articles_papers_text(datum/craft_register/R)
	if (!R.party)
		return ""
	. = " [R.articles_text()]"
	if (LAZYLEN(R.share_log))
		. += " Log: [jointext(R.share_log, " ")]"

/// Returns the helm menu choices for H: the duty tally, plus sharing out the haul for the captain or owner.
/datum/craft/proc/articles_helm_options(mob/living/human/H)
	. = list("The duty tally")
	if (register && register.party && (register.is_owner(H) || register.role_of(H) == CRAFT_ROLE_CAPTAIN))
		. += "Share out the haul"

/// Handles the helm menu choices for the duty tally and sharing out the haul. Returns TRUE when it handled the choice.
/datum/craft/proc/articles_helm_action(mob/living/human/H, atom/at, choice)
	if (choice == "The duty tally")
		to_chat(H, SPAN_NOTICE(tally_text()))
		return TRUE
	if (choice != "Share out the haul" || !(choice in articles_helm_options(H)))
		return FALSE
	if (WWinput(H, "Share out the coin in the open chests and crates beside the tiller among her crew aboard, by the articles and the tally? Their tallies for her are spent.", name, "No", list("Yes", "No")) != "Yes" || QDELETED(at) || !within_reach(H, at))
		return TRUE
	var/result = share_out(H, at)
	if (istext(result))
		to_chat(H, SPAN_WARNING("You cannot share it out: [result]."))
	return TRUE

// ---- Shanties ----

// A note played at T: the work of the ship it is played on goes quicker.
/// Notes that a sea shanty is being sung at T, extending the shanty bonus on that craft. Returns the craft.
/proc/sea_shanty_note(turf/T)
	var/datum/craft/C = T ? craft_at(T) : null
	if (C && C.ledger)
		C.shanty_until = world.time + SEA_SHANTY_LINGER
	return C

// How long work aboard takes against the usual, for H now.
/// Returns the shanty bonus factor for H if a shanty is sounding on their craft, otherwise 1.
/proc/sea_shanty_factor(mob/living/H)
	var/datum/craft/C = H ? craft_at(get_turf(H)) : null
	return (C && world.time < C.shanty_until) ? SEA_SHANTY_FACTOR : 1

// ---- Swinging across ----

// The other ship's deck tile H can swing to from mast M, or null.
/// Returns the turf on a grappled enemy craft that H could swing to from this sail, or null.
/obj/structure/vehicleparts/movement/sail/proc/swing_target(mob/living/human/H)
	var/datum/craft/C = craft_at(get_turf(src))
	if (!C || !C.grapple || axis)
		return null
	var/datum/craft/other = C.grapple.other(C)
	if (!other || !other.body)
		return null
	var/turf/best = null
	var/best_dist = INFINITY
	for (var/turf/T in other.body.cells())
		if (T.z != z || !other.boardable(T) || get_dist(T, src) > SEA_SWING_REACH)
			continue
		var/d = get_dist(T, H)
		if (d < best_dist)
			best = T
			best_dist = d
	return best

/// Returns the menu choices for swinging across to a grappled craft, empty when no target exists.
/obj/structure/vehicleparts/movement/sail/proc/swing_choices(mob/living/human/H)
	return swing_target(H) ? list("Swing across on a line") : list()

/// Makes H swing across a line to the grappled craft. Returns FALSE when it cannot be done.
/obj/structure/vehicleparts/movement/sail/proc/swing_across(mob/living/human/H)
	var/turf/T = swing_target(H)
	if (!T || H.restrained() || H.incapacitated())
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] grabs a line from \the [src] and swings out over the water!"))
	if (!hull_wait(H, SEA_SWING_TIME, src) || !within_reach(H, src))
		return FALSE
	T = swing_target(H)
	if (!T)
		return FALSE
	H.forceMove(T)
	H.visible_message(SPAN_DANGER("[H] swings in on a line and lands on the deck!"))
	return TRUE

#undef SEA_TALLY_LOOKOUT
#undef SEA_SHANTY_FACTOR
#undef SEA_SHANTY_LINGER
#undef SEA_SWING_REACH
#undef SEA_SWING_TIME
#undef SEA_SAY_MAX
#undef SEA_SHARE_LOG_MAX
#undef SEA_TALLY_SHIPS_MAX
