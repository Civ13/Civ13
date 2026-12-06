// ============================================================
// What a god gains from an offering of the self (docs/ritual-offering-plan.md,
// PR 3). Hidden mechanic: keep it out of changelog lines, the wiki and the
// public Crafting Atlas. The rite itself is public (faith_offering.dm).
// ------------------------------------------------------------
// Only when a god has taken up the faith and has set "I accept offerings of the
// self" in its requirements (a setting, weight 0). Then a willing offering:
//  - feeds the faith's temple in this land 1 charge per research subject given
//    up plus 1 per 10 scholarship, times the land's era, at most 25% of the
//    temple's capacity (source "martyr", never scaled by might);
//  - adds a martyr to the god's might for 30 days (god_might_martyr(): once per
//    account per god in that time; might counts at most 3 martyrs, +6);
//  - is told to the god's staff and written to the divine log, never naming
//    the offerer.
// A faith whose god does not accept offerings still holds the rite; the account
// still gains its rank, the god nothing.
// ============================================================

#define OFFERING_TEMPLE_SHARE 0.25

// Added to faith_god_catalogue() (faith_gods.dm).
/proc/offering_god_catalogue()
	return list(
		"accepts_offerings" = list("kind" = "Settings", "text" = "I accept offerings of the self", "weight" = 0, "scope" = "setting"),
	)

// The god that would gain from an offering in this faith, or null.
/proc/offering_god_accepting(faith)
	var/god = faith_god_of(faith)
	if (!god || pantheon_god_fallen(god))
		return null
	var/list/rules = faith_god_rules_of(god)
	return islist(rules) && ("accepts_offerings" in rules) ? god : null

// What a willing offering gives the faith's temple, before the cap.
/proc/offering_temple_charge(subjects, scholarship)
	return round((max(0, subjects) + max(0, scholarship) / 10) * magic_era_mult(), 1) // magic_era.dm

// Called by offering_complete() (faith_offering.dm) before the offerer dies.
// knowledge: list(subjects, scholarship). Returns the charge added.
/proc/offering_god_favour(mob/living/human/H, faith, list/knowledge, account)
	var/god = offering_god_accepting(faith)
	if (!god || !islist(knowledge))
		return 0
	. = 0
	var/obj/R = faith_temple_here(faith) // faith_temples.dm
	if (R)
		var/amount = min(offering_temple_charge(knowledge[1], knowledge[2]), round(R.magic_repo_capacity * OFFERING_TEMPLE_SHARE, 1))
		if (amount >= 1)
			. = ward_refill(R, amount, "martyr")
	var/martyr = god_might_martyr(god, owner_key_account(account)) // god_might.dm
	divine_log_add(god, null, "received an offering of the self", faith, 0, "[.] charge to the temple[martyr ? ", a martyr" : ""]") // pantheon.dm
	for (var/client/C in divine_staff_for(god))
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>[divine_label_for(god)] receives an offering of the self at [faith].</i></span>"))
	log_game("Offering: [god] gained [.] temple charge[martyr ? " and a martyr" : ""] from an offering at [faith].")

// faith_memorial.dm: an offered character's memorial was buried with rites (2)
// or given a full funeral (3). The god is told "a martyr was honoured".
/proc/offering_memorial_honoured(faith, level)
	var/god = offering_god_accepting(faith)
	if (!god)
		return FALSE
	divine_log_add(god, null, "a martyr was honoured", faith, 0, level >= 3 ? "a full funeral" : "a burial with rites")
	for (var/client/C in divine_staff_for(god))
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>A martyr of [faith] was honoured.</i></span>"))
	return TRUE

#undef OFFERING_TEMPLE_SHARE
