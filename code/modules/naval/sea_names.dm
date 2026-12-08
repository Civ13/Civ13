// ============================================================
// A name at sea: piracy, letters of marque and bounties (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 3.
//
// - Piracy. Throwing grappling lines on a registered ship of another party,
//   or taking one as a prize (prizes.dm), is an act of piracy unless the one
//   who did it carries a letter of marque that covers her. It is counted on
//   the character (it travels between regions with them, like sea legs) and
//   on the ship they sailed in (saved with her). A ship's papers and other
//   ships' hail lists say when she is known for piracy.
// - Letters of marque. Anyone with a faction's papers power issues one, on
//   a blank sheet, to someone standing beside them, good for up to
//   SEA_MARQUE_DAYS_MAX days. It licenses its holder to take ships of any
//   party but the issuing faction's own: that is privateering, not piracy.
//   The letter is a thing carried, so it travels with its holder.
// - Bounties. A bounty board (wood, furniture) holds rewards that players
//   post from their own purse, in money they hold, for a pirate by name or a
//   ship by name. The board pays whoever brings proof: the pirate standing
//   beside it in cuffs, or the ship itself lying near the board with her
//   papers made out to the claimant's party. A poster may withdraw an
//   unclaimed bounty. No money is made or lost: the board pays what was put
//   up.
// ============================================================

#define SEA_MARQUE_DAYS_MAX 30
#define SEA_REAL_DAY 864000
#define SEA_BOUNTIES_MAX 10
#define SEA_BOUNTY_SHIP_REACH 12

/mob/living/human
	// Acts of piracy on record, and the last ship it was done to.
	var/piracy = 0
	var/piracy_last = ""

/datum/craft
	// Acts of piracy done from her (saved with a built hull).
	var/piracy = 0

// ---- Letters of marque ----

/obj/item/sea_letter_of_marque
	name = "letter of marque"
	desc = "A sealed commission from a faction, licensing its holder to take ships of any party but the faction's own."
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "paper_seal-gaul"
	w_class = ITEM_SIZE_TINY
	var/issuer_faction = ""
	var/issuer_party = ""
	var/issued_by = ""
	var/holder_name = ""
	var/holder_account = ""
	var/good_until = 0 // world.realtime

/obj/item/sea_letter_of_marque/examine(mob/user, distance = -1)
	. = ..()
	to_chat(user, SPAN_NOTICE("A letter of marque of [issuer_faction], issued by [issued_by] to [holder_name]. [world.realtime < good_until ? "It is good for [max(1, round((good_until - world.realtime) / SEA_REAL_DAY))] more day\s." : "It has run out."]"))

// The letter H carries that licenses taking a ship of party, or null.
/// Returns a valid letter of marque held by H that was not issued by party, or null.
/proc/sea_marque_of(mob/living/human/H, party)
	if (!istype(H))
		return null
	var/account = faction_roster_account(H)
	if (!account)
		return null
	for (var/obj/item/sea_letter_of_marque/L in H.contents)
		if (L.holder_account == account && world.realtime < L.good_until && L.issuer_party != party)
			return L
	return null

/// Issues a letter of marque from faction to someone beside this mob.
/mob/living/human/proc/sea_marque_issue_to(faction)
	var/list/people = list()
	for (var/mob/living/human/M in range(1, src))
		if (storey_out_of_reach(src, M))
			continue
		if (M.stat != DEAD && faction_roster_account(M))
			people["[M.real_name]"] = M
	if (!people.len)
		to_chat(src, SPAN_NOTICE("A letter of marque is issued to someone standing beside you."))
		return null
	var/pick = WWinput(src, "Issue a letter of marque to whom? Its holder may take ships of any party but [faction]'s own without being a pirate.", "Letter of marque", "Cancel", people + "Cancel")
	if (!pick || pick == "Cancel" || !(pick in people))
		return null
	var/days = player_input(src, "How many days is it good for (1 to [SEA_MARQUE_DAYS_MAX])?", "Letter of marque", 7, "num", null, TRUE)
	if (!isnum(days) || days < 1)
		return null
	days = min(round(days), SEA_MARQUE_DAYS_MAX)
	var/mob/living/human/M = people[pick]
	if (QDELETED(M) || M.stat == DEAD || !within_reach(src, M) || civilization != faction || !map.faction_power(src, faction, "papers"))
		return null
	var/list/paper = bill_blank_supply(src)
	if (!paper.len)
		to_chat(src, SPAN_WARNING("You need a blank sheet of paper in your hands or at your feet."))
		return null
	var/obj/item/weapon/paper/P = paper[1]
	drop_from_inventory(P)
	qdel(P)
	var/obj/item/sea_letter_of_marque/L = sea_marque_make(faction, real_name, M, days)
	if (!M.put_in_hands(L))
		L.forceMove(get_turf(M))
	visible_message(SPAN_NOTICE("[src] seals a letter of marque of [faction] for [M.real_name]."))
	log_game("[key_name(src)] issued a letter of marque of [faction] to [key_name(M)] for [days] days.")
	return L

/// Creates a letter of marque for M from faction, good for the given days.
/proc/sea_marque_make(faction, issuer_name, mob/living/human/M, days)
	var/obj/item/sea_letter_of_marque/L = new(get_turf(M))
	L.issuer_faction = faction
	L.issuer_party = party_train_faction_party(faction)
	L.issued_by = issuer_name
	L.holder_name = M.real_name
	L.holder_account = faction_roster_account(M)
	L.good_until = world.realtime + days * SEA_REAL_DAY
	L.name = "letter of marque ([faction])"
	return L

// ---- Piracy ----

// H did something to victim from the ship from. Returns TRUE when it was
// piracy and is now on record.
/// Records H attacking victim craft, as piracy unless covered by a marque. Returns TRUE when it counted.
/proc/sea_piracy_act(mob/living/human/H, datum/craft/victim, datum/craft/from = null, what = "attacked")
	if (!istype(H) || !victim || !victim.register || !victim.register.party)
		return FALSE
	var/owner = victim.register.party
	if (party_train_party_of(H) == owner || victim.register.is_crew(H))
		return FALSE
	var/obj/item/sea_letter_of_marque/L = sea_marque_of(H, owner)
	if (L)
		log_game("[key_name(H)] [what] the [victim.name] as a privateer of [L.issuer_faction].")
		return FALSE
	H.piracy++
	H.piracy_last = victim.name
	if (from)
		from.piracy++
	log_game("[key_name(H)] [what] the [victim.name] ([owner]): piracy, [H.piracy] on record.")
	to_chat(H, SPAN_WARNING("That is piracy: the [victim.name] is not yours, and no letter of marque covers her. It goes on your name."))
	return TRUE

// What other ships and her papers say of her.
/// Returns text noting the craft is known for piracy, or empty text.
/datum/craft/proc/piracy_text()
	return piracy ? ", known for piracy" : ""

// ---- Bounties ----

/obj/structure/sea_bounty_board
	name = "bounty board"
	desc = "A board for rewards posted against pirates and their ships. Post one with money in hand; claim one with the pirate in cuffs beside it, or the ship lying near it under your papers."
	icon = 'icons/obj/structures.dmi'
	icon_state = "nboard00"
	density = FALSE
	anchored = TRUE
	// JSON list of bounties: list("kind", "target", "party", "money", "amount", "by").
	var/bounty_state = ""

/// Returns the list of bounties decoded from the board's saved state.
/obj/structure/sea_bounty_board/proc/bounties()
	. = list()
	if (!bounty_state)
		return
	var/list/L = null
	try
		L = json_decode(bounty_state)
	catch
		return
	if (!islist(L))
		return
	for (var/list/B in L)
		if (islist(B) && (B["kind"] in list("pirate", "ship")) && istext(B["target"]) && istext(B["money"]) && isnum(B["amount"]) && B["amount"] > 0 && ispath(text2path(B["money"]), /obj/item/stack/money))
			. += list(B)

/// Stores the bounty list L as the board's saved state.
/obj/structure/sea_bounty_board/proc/set_bounties(list/L)
	bounty_state = L.len ? json_encode(L) : ""

/// Returns the display text for bounty B.
/obj/structure/sea_bounty_board/proc/bounty_text(list/B)
	var/obj/item/stack/money/M = text2path(B["money"])
	return "[B["amount"]] [initial(M.name)] for [B["kind"] == "ship" ? "the ship [B["target"]]" : "the pirate [B["target"]]"], posted by [B["by"]]"

/obj/structure/sea_bounty_board/examine(mob/user, distance = -1)
	. = ..()
	var/list/L = bounties()
	if (!L.len)
		to_chat(user, SPAN_NOTICE("No bounties are posted."))
		return
	for (var/list/B in L)
		to_chat(user, SPAN_NOTICE(bounty_text(B)))

/obj/structure/sea_bounty_board/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/choice = WWinput(H, "Bounties against pirates and their ships.", name, "Cancel", list("Read the bounties", "Post a bounty", "Claim a bounty", "Withdraw your bounty", "Cancel"))
	if (!choice || choice == "Cancel" || !within_reach(H, src))
		return
	switch (choice)
		if ("Read the bounties")
			examine(H)
		if ("Post a bounty")
			var/obj/item/stack/money/M = H.get_active_hand()
			if (!istype(M))
				to_chat(H, SPAN_WARNING("Hold the money for the reward in your hand."))
				return
			var/kind = WWinput(H, "A bounty on whom?", name, "Cancel", list("A pirate, by name", "A ship, by name", "Cancel"))
			if (!kind || kind == "Cancel")
				return
			var/target = player_input(H, kind == "A ship, by name" ? "The name of the ship." : "The name of the pirate.", name, "", "text", null, TRUE)
			if (!target || !within_reach(H, src) || QDELETED(M) || H.get_active_hand() != M)
				return
			var/why = post_bounty(H, M, kind == "A ship, by name" ? "ship" : "pirate", sanitize(copytext(target, 1, 60)))
			if (why)
				to_chat(H, SPAN_WARNING(why))
		if ("Claim a bounty")
			var/paid = claim_bounties(H)
			if (!paid)
				to_chat(H, SPAN_WARNING("You bring no proof for any bounty here: the pirate in cuffs beside the board, or the ship lying near it under your papers."))
		if ("Withdraw your bounty")
			if (!withdraw_bounty(H))
				to_chat(H, SPAN_WARNING("You have no bounty posted here."))

// Posts a bounty from the money M. Returns null, or why it cannot be.
/// Posts a bounty from money M by H on a ship or pirate target. Returns an error string on refusal.
/obj/structure/sea_bounty_board/proc/post_bounty(mob/living/human/H, obj/item/stack/money/M, kind, target)
	var/list/L = bounties()
	if (L.len >= SEA_BOUNTIES_MAX)
		return "The board is full."
	if (!length(target))
		return "Name someone."
	var/list/B = list("kind" = kind, "target" = target, "party" = "", "money" = "[M.type]", "amount" = M.amount, "by" = H.real_name)
	if (kind == "ship")
		var/datum/craft/C = sea_bounty_ship(target)
		if (!C || !C.register || !C.register.party)
			return "No registered ship of that name sails these waters."
		B["party"] = C.register.party
	L += list(B)
	set_bounties(L)
	H.drop_from_inventory(M)
	qdel(M)
	visible_message(SPAN_NOTICE("[H] posts a bounty: [bounty_text(B)]."))
	log_game("[key_name(H)] posted a bounty at [x],[y],[z]: [bounty_text(B)].")
	return null

/// Returns the craft with the given ship name, or null.
/proc/sea_bounty_ship(ship_name)
	for (var/datum/craft/C in crafts)
		if (C.name == ship_name)
			return C
	return null

// Pays every bounty H brings proof for. Returns how many.
/// Pays H any bounties they can claim at the board. Returns the number claimed.
/obj/structure/sea_bounty_board/proc/claim_bounties(mob/living/human/H)
	. = 0
	var/list/L = bounties()
	var/list/kept = list()
	var/mine = party_train_party_of(H)
	for (var/list/B in L)
		var/proved = FALSE
		if (B["kind"] == "pirate")
			for (var/mob/living/human/P in range(1, src))
				if (storey_out_of_reach(src, P))
					continue
				if (P != H && P.real_name == B["target"] && P.restrained() && P.stat != DEAD)
					proved = TRUE
		else
			var/datum/craft/C = sea_bounty_ship(B["target"])
			var/turf/at = C ? C.centre() : null
			if (at && mine && C.register && C.register.party == mine && mine != B["party"] && at.z == z && get_dist(at, src) <= SEA_BOUNTY_SHIP_REACH)
				proved = TRUE
		if (!proved)
			kept += list(B)
			continue
		var/path = text2path(B["money"])
		new path(get_turf(H), B["amount"])
		.++
		visible_message(SPAN_NOTICE("[H] claims the bounty: [bounty_text(B)]."))
		log_game("[key_name(H)] claimed a bounty at [x],[y],[z]: [bounty_text(B)].")
	if (.)
		set_bounties(kept)

/// Lets H take down their own bounty and refunds the money. Returns TRUE when one was withdrawn.
/obj/structure/sea_bounty_board/proc/withdraw_bounty(mob/living/human/H)
	var/list/L = bounties()
	for (var/list/B in L)
		if (B["by"] == H.real_name)
			L -= list(B)
			set_bounties(L)
			var/path = text2path(B["money"])
			new path(get_turf(H), B["amount"])
			visible_message(SPAN_NOTICE("[H] takes down a bounty: [bounty_text(B)]."))
			return TRUE
	return FALSE

#undef SEA_MARQUE_DAYS_MAX
#undef SEA_REAL_DAY
#undef SEA_BOUNTIES_MAX
#undef SEA_BOUNTY_SHIP_REACH
