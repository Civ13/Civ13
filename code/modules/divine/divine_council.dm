// ============================================================
// The council of the gods (playable gods expansion, step 6). Hidden mechanic:
// keep it out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Once a week ("council_days") one awake god may put a matter to the whole
// pantheon. Every awake god has one yes or no, for "council_vote_days" or until
// all have answered. It passes with more yes than no and at least
// "council_quorum" gods answering. What passes holds for "council_rule_days":
//   truce     no holy war can be declared
//   plenty    offerings and worship feed every god's reserve a quarter more
//   ease      domain acts cost a fifth less
//   words     a decision in the gods' own words, with no effect on the game
// Votes are by god, never by player, and are known to every god. The last
// council is kept in the shared pantheon file ("council"). Persistent worlds
// only; kill switch: "council" (config/god_balance.json).
// ============================================================

#define COUNCIL_DAY 864000
#define COUNCIL_WORDS_MAX 200

/proc/divine_council_matters()
	return list("truce" = "A truce: no holy war can be declared", "plenty" = "Plenty: gifts and worship feed every reserve a quarter more", "ease" = "Ease: domain acts cost a fifth less", "words" = "A decision in your own words")

// The council as read from the shared file, or null (pantheon_load).
/proc/divine_council_clean(list/C)
	if (!islist(C) || !istext(C["id"]) || !(C["matter"] in divine_council_matters()) || !istext(C["by"]) || !isnum(C["at"]) || !isnum(C["until"]))
		return null
	. = list("id" = C["id"], "matter" = C["matter"], "by" = C["by"], "at" = C["at"], "until" = C["until"])
	if (istext(C["words"]))
		.["words"] = copytext(C["words"], 1, COUNCIL_WORDS_MAX + 1)
	var/list/votes = list()
	if (islist(C["votes"]))
		for (var/god in C["votes"])
			if (istext(god) && (C["votes"][god] in list("yes", "no")))
				votes[god] = C["votes"][god]
	.["votes"] = votes
	if (C["result"] in list("passed", "failed"))
		.["result"] = C["result"]
		if (isnum(C["rule_until"]))
			.["rule_until"] = C["rule_until"]

// list(yes, no)
/proc/divine_council_count(list/C)
	. = list(0, 0)
	var/list/votes = C["votes"]
	for (var/god in votes)
		.[votes[god] == "yes" ? 1 : 2]++

/proc/divine_council_text(list/C)
	return C["matter"] == "words" ? "\"[C["words"]]\"" : divine_council_matters()[C["matter"]]

// The last council, or null. Closes one whose time is up.
/proc/divine_council()
	var/list/L = pantheon_load()
	var/list/C = L["council"]
	if (!islist(C))
		return null
	if (!C["result"] && C["until"] <= world.realtime)
		return divine_council_close()
	return C

/proc/divine_council_open()
	var/list/C = divine_council()
	return C && !C["result"] ? C : null

// Counts the votes and records what came of it. Returns the council.
/proc/divine_council_close()
	var/list/L = pantheon_load(TRUE)
	var/list/C = L["council"]
	if (!islist(C) || C["result"])
		return C
	var/list/count = divine_council_count(C)
	var/passed = count[1] > count[2] && count[1] + count[2] >= god_balance_num("council_quorum", 2)
	C["result"] = passed ? "passed" : "failed"
	if (passed && C["matter"] != "words")
		C["rule_until"] = world.realtime + god_balance_num("council_rule_days", 7) * COUNCIL_DAY
	pantheon_save()
	divine_log_add(C["by"], null, "council [C["result"]]", null, 0, "[divine_council_text(C)] ([count[1]] to [count[2]])")
	divine_council_tell("The council has [passed ? "agreed" : "refused"], [count[1]] to [count[2]]: [divine_council_text(C)].")
	return C

/proc/divine_council_tell(text)
	for (var/god in pantheon_all_gods())
		if (length(divine_online_operators(god))) // covenant.dm
			faith_god_tell(god, text)

// Whether what the council agreed on, of kind matter, holds now.
/proc/divine_council_rule(matter)
	var/list/L = pantheon_load()
	var/list/C = L["council"]
	if (!islist(C) || C["matter"] != matter || !god_feature_enabled("council") || !magic_access_applies())
		return FALSE
	C = divine_council()
	return C["result"] == "passed" && isnum(C["rule_until"]) && C["rule_until"] > world.realtime

// divine_act_cost (divine_domains.dm) and divine_reserve_feed (divine_favour.dm).
/proc/divine_council_act_m()
	return divine_council_rule("ease") ? 0.8 : 1

/proc/divine_council_feed_m()
	return divine_council_rule("plenty") ? 1.25 : 1

// Why god can't call a council now, or null.
/proc/divine_council_refusal(god)
	if (!magic_access_applies())
		return "the council meets only on persistent worlds"
	if (!god_feature_enabled("council"))
		return "the council is switched off in config/god_balance.json"
	if (!pantheon_god_awake(god))
		return "your god is [pantheon_status(god)]"
	var/list/C = divine_council()
	if (C)
		if (!C["result"])
			return "a council is already open"
		var/wait = C["at"] + god_balance_num("council_days", 7) * COUNCIL_DAY - world.realtime
		if (wait > 0)
			return "the gods met less than [god_balance_num("council_days", 7)] days ago"
	return null

// god puts matter to the pantheon and votes yes itself. Returns the council, or null.
/proc/divine_council_call(god, matter, words, actor)
	god = divine_book_key(god)
	if (!(matter in divine_council_matters()) || divine_council_refusal(god))
		return null
	words = istext(words) ? trim(copytext(words, 1, COUNCIL_WORDS_MAX + 1)) : null
	if (matter == "words" && !length(words))
		return null
	var/list/L = pantheon_load(TRUE)
	var/list/C = list("id" = "[rand(100000, 999999)]-[rand(1000, 9999)]", "matter" = matter, "by" = god, "at" = world.realtime,
		"until" = world.realtime + god_balance_num("council_vote_days", 2) * COUNCIL_DAY, "votes" = list())
	C["votes"][god] = "yes"
	if (matter == "words")
		C["words"] = words
	L["council"] = C
	pantheon_save()
	divine_log_add(god, actor, "called a council", null, 0, divine_council_text(C))
	divine_council_tell("[divine_label_for(god)] has called a council: [divine_council_text(C)]. Vote under Other gods.")
	return C

// A god may change its vote until the council closes. TRUE when counted.
/proc/divine_council_vote(god, answer, actor)
	god = divine_book_key(god)
	if (!(answer in list("yes", "no")) || !pantheon_god_awake(god) || !god_feature_enabled("council") || !divine_council_open())
		return FALSE
	var/list/L = pantheon_load(TRUE)
	var/list/C = L["council"]
	if (!islist(C) || C["result"])
		return FALSE
	C["votes"][god] = answer
	pantheon_save()
	divine_log_add(god, actor, "voted [answer] in council", null, 0, null)
	for (var/other in pantheon_all_gods())
		if (pantheon_god_awake(other) && !C["votes"][other])
			return TRUE
	divine_council_close() // everyone has answered
	return TRUE

#undef COUNCIL_DAY
#undef COUNCIL_WORDS_MAX
