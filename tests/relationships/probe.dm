// Relationships (relationships.dm) on a synthetic 8x6x1 world.
/obj/map_metadata/relationships_fixture
	has_hunger = TRUE

/obj/map_metadata/relationships_fixture/New()
	return
/proc/rel_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "relationships_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 6
	maxz = 1
	fps = 20
	turf = /turf
/world/Topic(T, addr, master, key)
	return "Relationships fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "relationships_result.txt")
	del(world)
	sleep(1)
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	map = new /obj/map_metadata/relationships_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	var/mob/living/human/A = new(locate(2,2,1))
	var/mob/living/human/B = new(locate(3,2,1))
	var/mob/living/human/C = new(locate(6,5,1))
	for(var/mob/living/human/M in list(A, B, C))
		M.traits = list()
		M.traits_dirty = TRUE
		M.civilization = "none"
	rel_check(A.relationships_active(), "relationships run on a hunger-enabled map for an ordinary human")
	var/token_a = A.get_identity_token()
	var/token_b = B.get_identity_token()

	// Standing beside someone without a word grows nothing.
	var/list/parts = list()
	A.collect_mood_rest_parts(parts)
	B.collect_mood_rest_parts(list())
	rel_check(A.bond_with(token_b) == 0 && B.bond_with(token_a) == 0, "standing near someone does not bond ([A.bond_with(token_b)])")

	// A talk grows the bond on both sides, once a minute per pair.
	rel_check(relationship_chat(A, B) == 1, "a plain talk adds 1")
	rel_check(A.bond_with(token_b) == 1 && B.bond_with(token_a) == 1, "both sides keep the bond ([A.bond_with(token_b)] [B.bond_with(token_a)])")
	rel_check(relationship_chat(A, B) == 0 && relationship_chat(B, A) == 0, "the same pair does not count again within the gap")
	rel_check(relationship_chat(A, C) == 0, "someone across the room is too far to talk to")
	rel_check(A.get_need(NEED_SOCIAL) == NEED_VALUE_MAX, "talking meets the company need")

	// The same faction doubles, a tavern doubles again.
	A.relationship_chat_next = null
	B.relationship_chat_next = null
	A.civilization = "Rome"
	B.civilization = "Rome"
	rel_check(relationship_chat(A, B) == 2, "the same faction doubles a talk")
	A.relationship_chat_next = null
	B.relationship_chat_next = null
	new /obj/structure/table(locate(2,3,1))
	rel_check(!relationship_in_tavern(A, B), "a table without a drink is no tavern")
	A.mood_leisure_next = list("a drink in company" = world.time + 9000)
	rel_check(relationship_in_tavern(A, B), "a table and a drink shared in company is a tavern")
	rel_check(relationship_chat(A, B) == 4, "a tavern doubles it again")
	A.mood_leisure_next = null
	A.civilization = "none"
	B.civilization = "none"

	// Saying something aloud talks with whoever is beside you; emotes and radio do not.
	A.relationship_chat_next = null
	B.relationship_chat_next = null
	var/before = A.bond_with(token_b)
	A.relationship_spoke("*waves")
	A.relationship_spoke(";over the radio")
	rel_check(A.bond_with(token_b) == before, "emotes and radio lines are not talk")
	A.relationship_spoke("Good morning")
	rel_check(A.bond_with(token_b) == before + 1, "saying something beside someone talks with them ([A.bond_with(token_b)])")
	B.traits = list("Deaf")
	B.traits_dirty = TRUE
	A.relationship_chat_next = null
	B.relationship_chat_next = null
	A.relationship_spoke("Can you hear me")
	rel_check(A.bond_with(token_b) == before + 1, "a deaf listener does not hear the talk")
	B.traits = list()
	B.traits_dirty = TRUE

	// Thresholds name the bond.
	rel_check(isnull(A.relationship_words(C.get_identity_token())), "a stranger has no relationship")
	A.relationship_entry(token_b)["b"] = BOND_ACQUAINTANCE
	rel_check(A.relationship_words(token_b) == "acquaintance", "10 is an acquaintance")
	A.relationship_entry(token_b)["b"] = BOND_FRIEND - 1
	B.relationship_entry(token_a)["b"] = BOND_FRIEND - 1
	A.relationship_chat_next = null
	B.relationship_chat_next = null
	relationship_chat(A, B)
	rel_check(A.relationship_words(token_b) == "friend" && B.relationship_words(token_a) == "friend", "40 is a friend ([A.relationship_words(token_b)])")
	A.relationship_entry(token_b)["b"] = BOND_CLOSE_FRIEND
	rel_check(A.relationship_words(token_b) == "close friend", "100 is a close friend")
	A.relationship_entry(token_b)["b"] = BOND_KINDRED
	rel_check(A.relationship_words(token_b) == "kindred spirit", "200 is a kindred spirit")
	A.relationship_entry(token_b)["b"] = BOND_FRIEND
	B.relationship_entry(token_a)["b"] = BOND_FRIEND

	// Friends nearby lift where mood settles.
	parts = list()
	A.relationship_mood_parts(parts)
	rel_check(parts["friends nearby"] == 3, "a friend nearby raises the resting level ([parts["friends nearby"]])")
	parts = list()
	C.relationship_mood_parts(parts)
	rel_check(isnull(parts["friends nearby"]), "nobody nearby, no lift")

	// Clashing traits fall out into a grudge; equal ones and friends never do.
	var/mob/living/human/D = new(locate(5,2,1))
	var/mob/living/human/E = new(locate(6,2,1))
	D.traits = list("Introverted")
	E.traits = list("Introverted")
	D.traits_dirty = TRUE
	E.traits_dirty = TRUE
	var/token_e = E.get_identity_token()
	for(var/i in 1 to 100)
		D.relationship_chat_next = null
		E.relationship_chat_next = null
		relationship_chat(D, E)
	rel_check(D.relationship_words(token_e) != "grudge", "the same temperament never clashes")
	D.relationships = null
	E.relationships = null
	E.traits = list("Extroverted")
	E.traits_dirty = TRUE
	rel_check(relationship_traits_clash(D, E), "Introverted and Extroverted clash")
	var/fell_out = FALSE
	for(var/i in 1 to 300)
		D.relationship_chat_next = null
		E.relationship_chat_next = null
		relationship_chat(D, E)
		if(D.relationship_words(token_e) == "grudge")
			fell_out = TRUE
			break
	rel_check(fell_out && E.relationship_words(D.get_identity_token()) == "grudge", "clashing traits fall out into a grudge on both sides")
	var/grudge_bond = D.bond_with(token_e)
	D.relationship_chat_next = null
	E.relationship_chat_next = null
	rel_check(relationship_chat(D, E) == 0 && D.bond_with(token_e) == grudge_bond, "talking to a grudge grows nothing")
	D.relationships = list()
	E.relationships = list()
	D.relationship_entry(token_e, TRUE)["b"] = BOND_FRIEND
	E.relationship_entry(D.get_identity_token(), TRUE)["b"] = BOND_FRIEND
	for(var/i in 1 to 200)
		D.relationship_chat_next = null
		E.relationship_chat_next = null
		relationship_chat(D, E)
	rel_check(D.relationship_words(token_e) != "grudge", "friends do not fall out")

	// Marriage takes kindred spirits who are both unmarried.
	rel_check(istext(relationship_can_marry(A, B)), "friends cannot marry yet")
	A.relationship_entry(token_b)["b"] = BOND_KINDRED
	B.relationship_entry(token_a)["b"] = BOND_KINDRED
	rel_check(relationship_can_marry(A, B) == TRUE, "kindred spirits can marry")
	relationship_marry(A, B)
	rel_check(A.relationship_words(token_b) == "spouse" && B.spouse_token() == token_a, "married they are spouses")
	rel_check(istext(relationship_can_marry(A, D)), "a married character cannot marry again")

	// A death: the spouse grieves most and becomes a late spouse; a grudge feels a small turn.
	var/mob/living/human/G = new(locate(4,4,1))
	G.relationship_entry(token_b, TRUE)["b"] = BOND_FRIEND
	E.relationships = list()
	E.relationship_entry(token_b, TRUE)["g"] = 1
	var/grudge_mood = E.mood
	B.stat = DEAD
	B.relationship_on_death()
	rel_check(A.relationship_words(token_b) == "late spouse" && !A.spouse_token(), "a widow keeps a late spouse and may marry again")
	parts = list()
	A.relationship_mood_parts(parts)
	rel_check(parts["grieving"] == -8, "a spouse grieves most ([parts["grieving"]])")
	parts = list()
	G.relationship_mood_parts(parts)
	rel_check(parts["grieving"] == -3, "a friend grieves ([parts["grieving"]])")
	rel_check(E.mood < grudge_mood || E.mood == 0, "a grudge feels a small turn ([E.mood] from [grudge_mood])")
	A.relationship_entry(token_b)["gu"] = recognition_now() - 1
	parts = list()
	A.relationship_mood_parts(parts)
	rel_check(isnull(parts["grieving"]) && isnull(A.relationship_entry(token_b)["gu"]), "grief ends with its time")

	// Travel carries a cleaned copy.
	var/list/P = list()
	A.relationships_travel_pack(P)
	var/mob/living/human/F = new(locate(7,5,1))
	F.relationships_travel_restore(P)
	rel_check(F.relationship_words(token_b) == "late spouse" && F.bond_with(token_b) == BOND_KINDRED, "relationships travel ([F.relationship_words(token_b)])")
	F.relationships_travel_restore(list("relationships" = list("not a token!" = list("b" = 5), "abcdefgh12" = "junk", "abcdefgh34" = list("b" = 99999, "s" = 7))))
	rel_check(F.relationships.len == 1 && F.bond_with("abcdefgh34") == BOND_MAX && F.relationships["abcdefgh34"]["s"] == 1, "junk is cleaned on arrival")
	F.relationships_travel_restore(list("relationships" = "junk"))
	rel_check(isnull(F.relationships), "a malformed list is dropped")

	// A droid keeps no relationships.
	var/mob/living/human/R = new(locate(7,4,1))
	R.droid = TRUE
	var/mob/living/human/S = new(locate(7,3,1))
	rel_check(relationship_chat(R, S) == 0 && isnull(R.relationships), "a droid keeps no relationships")

	text2file("PASS: relationships follow their rules", "relationships_result.txt")
	del(world)
