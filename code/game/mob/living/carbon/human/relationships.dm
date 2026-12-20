// Relationships (docs/relationships.md), after Dwarf Fortress's relationships
// and Pocket Stronghold 13's port of them (PS13 #92 and #130).
//
// Two characters grow a bond by talking: saying something with someone awake
// beside you, the Talk to someone choice of the Relationships verb (IC tab), or
// sharing a game of cards, a football or a drink at a table. The same pair only
// counts once a minute. Standing near someone without talking does nothing.
// A talk is worth twice as much between members of the same faction, and twice
// again in a tavern: both at a table, one of them drinking in company there.
// Past each threshold the bond has a name: acquaintance, friend, close friend,
// kindred spirit.
//
// Civ13 has traits where Dwarf Fortress has personality facets. Two characters
// whose temperaments clash (relationship_trait_clashes) can fall out when they
// talk while they are still less than friends: a grudge. Talking to someone you
// hold a grudge against sours the mood and never grows a bond.
//
// - Friends or a spouse nearby raise the level mood settles at.
// - When a character dies, the people in this world who knew them grieve, more
//   the closer they were; a grudge gives a small bad turn.
// - Kindred spirits can marry (Relationships): the other must say yes.
//
// Everything is kept on each character, keyed by the hidden identity token
// (recognition.dm), so it is saved with the body and travels between regions.
// A relationships entry is a list:
//   "b"   bond strength, 0 to BOND_MAX
//   "g"   1 while they hold a grudge
//   "s"   1 for a spouse; "ls" 1 for a late spouse
//   "n"   the name or look they were last talked to under, for the report
//   "gu"  grieving until this time (recognition_now minutes); "gw" how much

/mob/living/human
	/// identity token -> relationship entry. Saved with the body.
	var/list/relationships = null
	/// identity token -> world.time the pair's talk may count again; transient.
	var/tmp/list/relationship_chat_next = null

/mob/living/human/persistence_runtime_var(key)
	return key == "relationship_chat_next" || ..()

/// Trait pairs that clash into grudges, as lists of two trait names.
/proc/relationship_trait_clashes()
	var/static/list/clashes
	if (isnull(clashes))
		clashes = list(
			list("Introverted", "Extroverted"),
			list("Menacing", "Empathetic"),
			list("Hardened Fighter", "Squeamish"),
			list("Recluse Scholar", "Rallying Voice"),
			list("Vegan", "Carnivore"),
			list("Glutton", "Light Eater"))
	return clashes

/// TRUE when this character keeps relationships: in their own body, where the map runs survival needs.
/mob/living/human/proc/relationships_active()
	return needs_active() // needs_focus.dm: same maps and the same bodies

/// The entry for token, made when create is set, or null.
/mob/living/human/proc/relationship_entry(token, create = FALSE)
	if (!recognition_token_valid(token))
		return null
	if (!islist(relationships))
		if (!create)
			return null
		relationships = list()
	var/list/entry = relationships[token]
	if (!islist(entry) && create)
		entry = list("b" = 0)
		relationships[token] = entry
	return islist(entry) ? entry : null

/// The bond this character has with token.
/mob/living/human/proc/bond_with(token)
	var/list/entry = relationship_entry(token)
	return entry && isnum(entry["b"]) ? entry["b"] : 0

/// The relationship's name from this character's side, or null for strangers. A grudge comes before any friendship.
/mob/living/human/proc/relationship_words(token)
	var/list/entry = relationship_entry(token)
	if (!entry)
		return null
	if (entry["s"])
		return "spouse"
	if (entry["g"])
		return "grudge"
	if (entry["ls"])
		return "late spouse"
	var/bond = isnum(entry["b"]) ? entry["b"] : 0
	if (bond >= BOND_KINDRED)
		return "kindred spirit"
	if (bond >= BOND_CLOSE_FRIEND)
		return "close friend"
	if (bond >= BOND_FRIEND)
		return "friend"
	if (bond >= BOND_ACQUAINTANCE)
		return "acquaintance"
	return null

/// TRUE when other is this character's friend or better, or spouse, with no grudge.
/mob/living/human/proc/is_friend_of(mob/living/human/other)
	var/list/entry = relationship_entry(other.get_identity_token())
	if (!entry || entry["g"])
		return FALSE
	return entry["s"] || (isnum(entry["b"]) && entry["b"] >= BOND_FRIEND)

/// The token of this character's living spouse, or null.
/mob/living/human/proc/spouse_token()
	for (var/token in relationships)
		var/list/entry = relationships[token]
		if (islist(entry) && entry["s"])
			return token
	return null

/// TRUE when the two characters' traits clash on any pair of relationship_trait_clashes.
/proc/relationship_traits_clash(mob/living/human/A, mob/living/human/B)
	for (var/list/pair in relationship_trait_clashes())
		if ((A.find_trait(pair[1]) && B.find_trait(pair[2])) || (A.find_trait(pair[2]) && B.find_trait(pair[1])))
			return TRUE
	return FALSE

/// TRUE when H can take part in a talk: awake, in their own body, on a map that keeps relationships.
/proc/relationship_can_talk(mob/living/human/H)
	return istype(H) && H.stat == CONSCIOUS && !H.inducedSSD && H.relationships_active()

/// TRUE when H sits at a table with a drink shared in company there lately (leisure_company.dm), the tavern's company.
/proc/relationship_at_tavern(mob/living/human/H)
	if (!islist(H.mood_leisure_next) || !isnum(H.mood_leisure_next["a drink in company"]))
		return FALSE
	// mood_leisure sets the cause's next time a full gap ahead, so a time still ahead means a recent drink.
	return world.time < H.mood_leisure_next["a drink in company"] && (locate(/obj/structure/table) in range(1, H))

/// TRUE when A and B are at a table together and one of them has been drinking in company there.
/proc/relationship_in_tavern(mob/living/human/A, mob/living/human/B)
	if (!(locate(/obj/structure/table) in range(1, A)) || !(locate(/obj/structure/table) in range(1, B)))
		return FALSE
	return relationship_at_tavern(A) || relationship_at_tavern(B)

/// A and B talk. The pair grow a bond, or fall into a grudge if their temperaments clash, or sour
/// if they already hold one. max_dist lets drinkers at a table talk across it. Returns the bond added.
/proc/relationship_chat(mob/living/human/A, mob/living/human/B, max_dist = RELATIONSHIP_CHAT_RANGE)
	if (A == B || !relationship_can_talk(A) || !relationship_can_talk(B))
		return 0
	if (A.z != B.z || get_dist(A, B) > max_dist || storey_out_of_reach(A, B))
		return 0
	var/token_a = A.get_identity_token()
	var/token_b = B.get_identity_token()
	if (islist(A.relationship_chat_next) && isnum(A.relationship_chat_next[token_b]) && world.time < A.relationship_chat_next[token_b])
		return 0
	if (!islist(A.relationship_chat_next))
		A.relationship_chat_next = list()
	if (!islist(B.relationship_chat_next))
		B.relationship_chat_next = list()
	A.relationship_chat_next[token_b] = world.time + RELATIONSHIP_CHAT_GAP
	B.relationship_chat_next[token_a] = world.time + RELATIONSHIP_CHAT_GAP
	var/list/entry_a = A.relationship_entry(token_b, TRUE)
	var/list/entry_b = B.relationship_entry(token_a, TRUE)
	entry_a["n"] = A.known_name_of(B, FALSE)
	entry_b["n"] = B.known_name_of(A, FALSE)
	// Talking is company, even with someone you cannot stand (needs_focus.dm).
	A.need_note_company()
	B.need_note_company()
	if (entry_a["g"] || entry_b["g"])
		A.adjust_mood(-2, "talking to someone you cannot stand")
		B.adjust_mood(-2, "talking to someone you cannot stand")
		return 0
	// Clashing temperaments can fall out before they become friends.
	if (relationship_traits_clash(A, B) && max(entry_a["b"], entry_b["b"]) < BOND_FRIEND && prob(RELATIONSHIP_GRUDGE_CHANCE))
		entry_a["g"] = 1
		entry_b["g"] = 1
		A.adjust_mood(-3, "falling out with [entry_a["n"]]")
		B.adjust_mood(-3, "falling out with [entry_b["n"]]")
		to_chat(A, SPAN_WARNING("You and [entry_a["n"]] have had words. You cannot stand each other now."))
		to_chat(B, SPAN_WARNING("You and [entry_b["n"]] have had words. You cannot stand each other now."))
		return 0
	var/amount = 1
	if (A.civilization && A.civilization != "none" && A.civilization == B.civilization)
		amount *= 2
	if (relationship_in_tavern(A, B))
		amount *= 2
	A.relationship_add_bond(entry_a, amount)
	B.relationship_add_bond(entry_b, amount)
	A.mood_leisure("a good talk", 1, 3000)
	B.mood_leisure("a good talk", 1, 3000)
	return amount

/// Adds amount to a bond and tells the player when it reaches a new name.
/mob/living/human/proc/relationship_add_bond(list/entry, amount)
	var/before = isnum(entry["b"]) ? entry["b"] : 0
	entry["b"] = clamp(before + amount, 0, BOND_MAX)
	for (var/threshold in list(BOND_KINDRED, BOND_CLOSE_FRIEND, BOND_FRIEND, BOND_ACQUAINTANCE))
		if (before < threshold && entry["b"] >= threshold)
			var/words = relationship_bond_words(threshold)
			to_chat(src, SPAN_NOTICE("You and [entry["n"]] are [words == "acquaintance" ? "acquainted" : "[words]s"] now."))
			break

/// The name of a bond threshold.
/proc/relationship_bond_words(threshold)
	switch (threshold)
		if (BOND_KINDRED)
			return "kindred spirit"
		if (BOND_CLOSE_FRIEND)
			return "close friend"
		if (BOND_FRIEND)
			return "friend"
	return "acquaintance"

/// Called after this character says something aloud: everyone awake beside them who heard it talks with them.
/mob/living/human/proc/relationship_spoke(message)
	if (!istext(message) || !relationship_can_talk(src) || silent || find_trait("Mute"))
		return
	message = trim(message)
	if (!length(message) || (copytext(message, 1, 2) in list("*", ";", ":", ".", "#")))
		return
	for (var/mob/living/human/H in range(RELATIONSHIP_CHAT_RANGE, src))
		if (H == src || H.find_trait("Deaf") || H.ear_deaf || (H.sdisabilities & DEAF))
			continue
		relationship_chat(src, H)

// ---- mood ------------------------------------------------------------------------

/// Adds friends nearby and grief to the conditions mood settles by (mood_living.dm).
/mob/living/human/proc/relationship_mood_parts(list/parts)
	if (!islist(relationships) || !relationships.len || !relationships_active())
		return
	var/now = recognition_now()
	var/grief = 0
	for (var/token in relationships)
		var/list/entry = relationships[token]
		if (islist(entry) && isnum(entry["gu"]))
			if (entry["gu"] > now)
				grief = max(grief, entry["gw"])
			else
				entry -= "gu"
				entry -= "gw"
	if (grief)
		parts["grieving"] = -grief
	for (var/mob/living/human/H in range(RELATIONSHIP_NEAR_RANGE, src))
		if (H != src && H.stat == CONSCIOUS && !storey_out_of_reach(src, H) && is_friend_of(H))
			parts["friends nearby"] = 3
			return

/// Called from death(): the people in this world who knew this character grieve.
/mob/living/human/proc/relationship_on_death()
	if (!recognition_token_valid(identity_token))
		return
	for (var/mob/living/human/H in human_mob_list)
		if (H == src || H.stat == DEAD)
			continue
		var/list/entry = H.relationship_entry(identity_token)
		if (!entry)
			continue
		var/words = H.relationship_words(identity_token)
		var/weight = 0
		var/minutes = 20
		switch (words)
			if ("spouse")
				weight = 8
				minutes = 40
			if ("kindred spirit", "close friend")
				weight = 5
			if ("friend")
				weight = 3
			if ("grudge")
				H.adjust_mood(-2, "the death of someone you could not stand")
				continue
		if (!weight)
			continue
		if (entry["s"])
			entry -= "s"
			entry["ls"] = 1
		entry["gu"] = recognition_now() + minutes
		entry["gw"] = weight
		H.adjust_mood(-weight * 2, "the death of your [words]")
		to_chat(H, SPAN_WARNING("Word reaches you: your [words] [entry["n"]] is dead."))
		H.next_mood_rest_check = 0

// ---- marriage --------------------------------------------------------------------

/// TRUE when A and B can marry, or a reason they cannot.
/proc/relationship_can_marry(mob/living/human/A, mob/living/human/B)
	if (A == B || !relationship_can_talk(A) || !relationship_can_talk(B))
		return "Only two living people who are awake can marry."
	if (A.spouse_token() || B.spouse_token())
		return "One of you is married already."
	var/list/entry_a = A.relationship_entry(B.get_identity_token())
	var/list/entry_b = B.relationship_entry(A.get_identity_token())
	if (!entry_a || !entry_b || entry_a["g"] || entry_b["g"] || entry_a["b"] < BOND_KINDRED || entry_b["b"] < BOND_KINDRED)
		return "You do not know each other well enough yet."
	return TRUE

/// Marries A and B.
/proc/relationship_marry(mob/living/human/A, mob/living/human/B)
	var/list/entry_a = A.relationship_entry(B.get_identity_token(), TRUE)
	var/list/entry_b = B.relationship_entry(A.get_identity_token(), TRUE)
	entry_a["s"] = 1
	entry_b["s"] = 1
	entry_a -= "ls"
	entry_b -= "ls"
	A.adjust_mood(10, "getting married")
	B.adjust_mood(10, "getting married")

// ---- the verb --------------------------------------------------------------------

/// This character's relationships, as chat lines.
/mob/living/human/proc/relationships_report()
	var/list/lines = list()
	for (var/token in relationships)
		var/list/entry = relationships[token]
		var/words = relationship_words(token)
		if (!words || !islist(entry))
			continue
		var/label = istext(entry["n"]) ? entry["n"] : "someone"
		var/known = recalled_token_name(token)
		if (known)
			label = known
		lines += "<b>[html_encode(capitalize(label))]</b>: [words]"
	return lines

/// The name this character remembers for token (recognition.dm), or null.
/mob/living/human/proc/recalled_token_name(token)
	if (!islist(acquaintances) || !islist(acquaintances[token]))
		return null
	var/list/entry = acquaintances[token]
	if (!recognition_fresh(entry))
		return null
	return recognition_entry_name(entry)

/mob/living/human/verb/relationships_verb()
	set name = "Relationships"
	set category = "IC"
	set desc = "See who you know, talk to someone beside you, or propose marriage to a kindred spirit."
	if (!relationships_active())
		to_chat(src, SPAN_WARNING("Friendships and grudges are not kept on this map."))
		return
	var/choice = player_input(src, "What do you want to do?", "Relationships", null, "anything", list("See my relationships", "Talk to someone", "Propose marriage"), TRUE)
	switch (choice)
		if ("See my relationships")
			var/list/lines = relationships_report()
			if (!lines.len)
				to_chat(src, SPAN_INFO("You have not got to know anyone yet. Talk to people, at work or over a drink."))
				return
			to_chat(src, SPAN_INFO("<b>The people you know:</b>"))
			for (var/line in lines)
				to_chat(src, SPAN_INFO("&nbsp;&nbsp;[line]"))
		if ("Talk to someone")
			var/list/choices = list()
			for (var/mob/living/human/H in range(RELATIONSHIP_CHAT_RANGE, src))
				if (H != src && relationship_can_talk(H))
					choices[capitalize(known_name_of(H, FALSE))] = H
			if (!choices.len)
				to_chat(src, SPAN_WARNING("There is nobody beside you to talk to."))
				return
			var/picked = player_input(src, "Talk to whom?", "Talk", null, "anything", choices, TRUE)
			var/mob/living/human/other = choices[picked]
			if (!other || !relationship_can_talk(src) || get_dist(src, other) > RELATIONSHIP_CHAT_RANGE)
				return
			visible_message(SPAN_NOTICE("[src] talks with [other]."))
			if (!relationship_chat(src, other))
				to_chat(src, SPAN_INFO("You have talked with them just now; give it a minute."))
		if ("Propose marriage")
			var/list/choices = list()
			for (var/mob/living/human/H in range(RELATIONSHIP_NEAR_RANGE, src))
				if (H != src && H.client && relationship_can_marry(src, H) == TRUE)
					choices[capitalize(known_name_of(H, FALSE))] = H
			if (!choices.len)
				to_chat(src, SPAN_WARNING("No kindred spirit who could marry you is near."))
				return
			var/picked = player_input(src, "Propose to whom?", "Propose marriage", null, "anything", choices, TRUE)
			var/mob/living/human/other = choices[picked]
			if (!other)
				return
			to_chat(src, SPAN_NOTICE("You ask [known_name_of(other, FALSE)] to marry you."))
			if (player_alert(other, "[capitalize(other.known_name_of(src, FALSE))] asks you to marry them.", "Proposal", list("Yes", "No")) != "Yes")
				to_chat(src, SPAN_WARNING("[capitalize(known_name_of(other, FALSE))] says no."))
				return
			var/result = relationship_can_marry(src, other)
			if (istext(result))
				to_chat(src, SPAN_WARNING(result))
				return
			relationship_marry(src, other)
			visible_message(SPAN_NOTICE("[src] and [other] are married!"))

// ---- saving and travel -----------------------------------------------------------
// The relationships map is a plain list, so the body save writes it as it is.
// Travel carries a cleaned copy with the identity token (recognition.dm).

/// A cleaned copy of a relationships map, dropping anything malformed, or null.
/proc/relationships_clean(list/L)
	if (!islist(L))
		return null
	var/list/clean = list()
	for (var/token in L)
		var/list/entry = L[token]
		if (!recognition_token_valid(token) || !islist(entry))
			continue
		var/list/kept = list("b" = isnum(entry["b"]) ? clamp(round(entry["b"]), 0, BOND_MAX) : 0)
		for (var/flag in list("g", "s", "ls"))
			if (entry[flag])
				kept[flag] = 1
		var/label = recognition_clean_name(entry["n"])
		if (label)
			kept["n"] = label
		if (isnum(entry["gu"]) && isnum(entry["gw"]))
			kept["gu"] = round(entry["gu"])
			kept["gw"] = clamp(round(entry["gw"]), 0, 10)
		clean[token] = kept
		if (clean.len >= RECOGNITION_MEMORY_MAX)
			break
	return clean.len ? clean : null

/// Adds the relationships to a travel payload.
/mob/living/human/proc/relationships_travel_pack(list/P)
	var/list/kept = relationships_clean(relationships)
	if (kept)
		P["relationships"] = kept

/// Restores the relationships from a travel payload. Cleaned, never refused.
/mob/living/human/proc/relationships_travel_restore(list/P)
	relationships = relationships_clean(P["relationships"])
