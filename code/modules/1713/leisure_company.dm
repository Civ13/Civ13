// Pleasures shared with other people: a game of cards, a kick-about with a
// football and a drink in company at a table. Each lifts the mood of everyone
// taking part through mood_leisure() (mood_living.dm), at most once per gap.
// The hooks are called from cards.dm (deal_at), football.dm (football_pass)
// and the ethanol reagent's affect_ingest.

#define LEISURE_CARDS 3
#define LEISURE_CARDS_GAP 6000 // ten minutes
#define LEISURE_FOOTBALL 3
#define LEISURE_FOOTBALL_GAP 6000
#define LEISURE_DRINK 2
#define LEISURE_DRINK_GAP 9000 // fifteen minutes
#define LEISURE_DRINK_COMPANY 2 // tiles to a drinking companion

// Both players have to be awake for a game to count for the company need.
/// Whether a and b are humans who are both awake.
/proc/leisure_company_awake(mob/living/human/a, mob/living/human/b)
	return istype(a) && istype(b) && a.stat == CONSCIOUS && b.stat == CONSCIOUS

// A card dealt from one player to another is a game for both.
/// Has dealer and target play a card game, improving both moods. Returns TRUE if it counted.
/proc/leisure_card_game(mob/living/human/dealer, mob/living/human/target)
	if (!istype(dealer) || !istype(target) || dealer == target)
		return FALSE
	. = dealer.mood_leisure("a game of cards", LEISURE_CARDS, LEISURE_CARDS_GAP)
	target.mood_leisure("a game of cards", LEISURE_CARDS, LEISURE_CARDS_GAP)
	if (leisure_company_awake(dealer, target))
		dealer.need_note_company() // needs_focus.dm
		target.need_note_company()
		relationship_chat(dealer, target, LEISURE_DRINK_COMPANY) // relationships.dm: a game is a talk

// A pass between two players is a game for both.
/// Has kicker and receiver play football, improving both moods. Returns TRUE if it counted.
/proc/leisure_football(mob/living/human/kicker, mob/living/human/receiver)
	if (!istype(kicker) || !istype(receiver) || kicker == receiver)
		return FALSE
	. = kicker.mood_leisure("a game of football", LEISURE_FOOTBALL, LEISURE_FOOTBALL_GAP)
	receiver.mood_leisure("a game of football", LEISURE_FOOTBALL, LEISURE_FOOTBALL_GAP)
	if (leisure_company_awake(kicker, receiver))
		kicker.need_note_company() // needs_focus.dm
		receiver.need_note_company()

// Drinking alcohol at a table with someone else awake beside you. Called on
// every metabolism step, so the gap is checked before any scan.
/// Improves this human's mood for drinking in company, subject to a cooldown. Returns TRUE if it counted.
/mob/living/human/proc/leisure_drink_in_company()
	if (stat != CONSCIOUS || !client)
		return FALSE
	if (islist(mood_leisure_next) && isnum(mood_leisure_next["a drink in company"]) && world.time < mood_leisure_next["a drink in company"])
		return FALSE
	if (!(locate(/obj/structure/table) in range(1, src)))
		return FALSE
	for (var/mob/living/human/H in range(LEISURE_DRINK_COMPANY, src))
		if (H != src && H.stat == CONSCIOUS && H.client && !storey_out_of_reach(src, H))
			. = mood_leisure("a drink in company", LEISURE_DRINK, LEISURE_DRINK_GAP)
			if (.)
				need_note_company() // needs_focus.dm
				relationship_chat(src, H, LEISURE_DRINK_COMPANY) // relationships.dm: a shared drink is a talk
			return .
	return FALSE

#undef LEISURE_CARDS
#undef LEISURE_CARDS_GAP
#undef LEISURE_FOOTBALL
#undef LEISURE_FOOTBALL_GAP
#undef LEISURE_DRINK
#undef LEISURE_DRINK_GAP
#undef LEISURE_DRINK_COMPANY
