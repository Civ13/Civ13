// ============================================================
// Taboo powers, part two (taboo magic plan, PR 7): the Broken Vow and the
// Stolen Fire. Hidden mechanic: keep it out of changelog lines, the wiki and
// the public Crafting Atlas.
// ------------------------------------------------------------
// Same rules as part one (taboo_powers.dm): minor works that cost the body,
// Stain on Grasp and Dominion uses, Ruin after Dominion uses, strength and
// time scaled by the land's era.
//
//   Broken Vow   Glimpse  Two faces        for 30 minutes magic users get no faith or apostate tells
//                Grasp    Cut a thread     silently sever the ties on yourself, or one tie on a person beside you
//                Dominion False allegiance once a real day, for 10 minutes, the faction-only wards of the
//                                          place you stand treat you as a member; each border crossing
//                                          drains the ward double and its keepers feel it
//   Stolen Fire  Glimpse  Feel the weave   sense repositories and wards within 5 tiles
//                Grasp    Siphon           60 s still beside a repository you are not tied to moves up to
//                                          5% of its charge into your Hoard (max "hoard_max")
//                Dominion Burn the hoard   the Hoard pays for taboo powers in place of the body, or burns
//                                          against another god's ward over a lit fire like an Unbinding
//
// Deed titles (10 and 25 counted acts on a path) each add 10% to that path's
// powers (taboo_deed_mult()).
// ============================================================

#define TABOO_FACES_TIME 18000        // Two faces: 30 minutes
#define TABOO_ALLEGIANCE_TIME 6000    // False allegiance: 10 minutes
#define TABOO_SIPHON_TIME 600         // Siphon: a minute
#define TABOO_SIPHON_SHARE 0.05
#define TABOO_HOARD_USE 5             // Hoard charge that pays one power in place of the body
#define TABOO_HOARD_BURN 3            // ward charge each Hoard point burns away
#define TABOO_WEAVE_RANGE 5

/mob/living/human
	var/taboo_faces_until = 0          // saved: world.realtime Two faces ends
	var/taboo_allegiance_day = null    // saved: the real day False allegiance was last taken
	var/tmp/list/taboo_allegiance = null // list("courts" = courts fooled, "until" = world.realtime)

// 1.0, 1.1 or 1.2: each deed title on the path adds 10%.
/mob/living/human/proc/taboo_deed_mult(path)
	. = 1
	for (var/i in 1 to 2)
		if (islist(taboo_titles) && ("deeds[i]_[path]" in taboo_titles))
			. += 0.1

/proc/taboo_hoard_max()
	return max(0, round(taboo_balance_num("hoard_max", 50)))

// Pays for one power: the Hoard when Burn the hoard is held and it has enough,
// otherwise the body. FALSE when neither can.
/mob/living/human/proc/taboo_can_pay()
	if (taboo_unnamed()) // taboo_stain.dm: Name no god
		return TRUE
	if (taboo_has("fire", 3) && taboo_hoard >= TABOO_HOARD_USE)
		return TRUE
	return !islist(stats["stamina"]) || stats["stamina"][1] >= stats["stamina"][2] * 0.2

/mob/living/human/proc/taboo_pay()
	if (taboo_unnamed())
		return
	if (taboo_has("fire", 3) && taboo_hoard >= TABOO_HOARD_USE)
		taboo_hoard -= TABOO_HOARD_USE
		return
	divine_drain(src, magic_era_cost(0.15)) // the body pays

// ---- Broken Vow -------------------------------------------------------------------

// TRUE while Two faces hides this walker's faith from magic users.
/mob/living/human/proc/taboo_two_faces()
	return taboo_faces_until > world.realtime

/mob/living/human/proc/taboo_take_two_faces()
	taboo_faces_until = world.realtime + round(magic_era_power(TABOO_FACES_TIME * taboo_deed_mult("vow")))
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You fold your faith away where no one will feel it.</i></span>"))
	log_game("[key_name(src)] used the taboo power Two faces.")

/mob/living/human/proc/taboo_cut_thread()
	var/list/whom = list("Myself" = src)
	for (var/mob/living/human/M in range(1, src))
		if (M != src && !storey_out_of_reach(src, M))
			whom["[M.name]"] = M
	var/pick = whom.len == 1 ? "Myself" : player_input(src, "Whose thread do you cut?", "Cut a thread", null, "anything", whom, TRUE)
	var/mob/living/human/T = whom[pick]
	if (!T || (T != src && !Adjacent(T)))
		return FALSE
	var/list/ties = magic_ties_on(T) // repository_ties.dm
	if (!ties.len)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("<i>No thread runs from [T == src ? "you" : T].</i>")))
		return FALSE
	var/cut = 0
	if (T == src)
		for (var/obj/repo in ties)
			if (magic_tie_sever(repo, src))
				cut++
	else
		var/list/threads = list()
		for (var/obj/repo in ties)
			threads["A thread to a [magic_repo_tier_name(repo.magic_repo_tier)] repository of [divine_label_for(repo.magic_repo_deity)]"] = repo
		var/obj/repo = threads.len == 1 ? threads[threads[1]] : threads[player_input(src, "Which thread?", "Cut a thread", null, "anything", threads, TRUE)]
		if (!repo || !Adjacent(T) || !magic_tie_sever(repo, T))
			return FALSE
		cut = 1
	if (!cut)
		return FALSE
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Something thin parts under your fingers.</i></span>"))
	log_admin("Cut a thread: [key_name(src)] silently severed [cut] tie\s on [T == src ? "themselves" : key_name(T)].")
	return TRUE

/mob/living/human/proc/taboo_false_allegiance()
	var/today = taboo_today()
	if (taboo_allegiance_day == today)
		to_chat(src, SPAN_WARNING("You have worn a false face once today already."))
		return FALSE
	var/list/courts = justice_courts_at(get_turf(src)) // faction_law_books.dm
	if (!courts.len)
		to_chat(src, SPAN_WARNING("No law holds here for you to fool."))
		return FALSE
	taboo_allegiance_day = today
	taboo_allegiance = list("courts" = courts.Copy(), "until" = world.realtime + round(magic_era_power(TABOO_ALLEGIANCE_TIME * taboo_deed_mult("vow"))))
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>For a while, this land will take you for one of its own.</i></span>"))
	log_admin("False allegiance: [key_name(src)] passes as a member of [english_list(courts)].")
	return TRUE

// Read by the warded laws and border wards (faction_magic_law.dm): TRUE when a
// ward that spares members takes this walker for one.
/mob/living/human/proc/taboo_allegiance_fools(court, binds)
	if (!islist(taboo_allegiance) || !(binds in list("everyone but members", "everyone without its papers")))
		return FALSE
	if (!isnum(taboo_allegiance["until"]) || taboo_allegiance["until"] <= world.realtime)
		taboo_allegiance = null
		return FALSE
	var/list/courts = taboo_allegiance["courts"]
	return islist(courts) && (court in courts)

// A border ward let a false member through: it pays double and its keepers feel it.
/mob/living/human/proc/taboo_allegiance_crossed(court, turf/at)
	var/obj/repo = justice_court_ward(court, at, 4) // faction_magic_law.dm
	if (!repo)
		return
	ward_drain(repo, justice_magic_cost("border") * 2, src)
	for (var/client/C in clients)
		var/mob/living/human/K = C.mob
		if (istype(K) && K != src && K.magic_allowed() && repo.magic_repo_is_keeper(K))
			to_chat(K, CHAT_TYPED(CHAT_PRAYER, SPAN_WARNING("\The [repo] strains: something it should have held has passed.")))
	log_admin("False allegiance: [key_name(src)] crossed the border ward of [court] at [at.x],[at.y],[at.z]; [repo.magic_repo_id] paid double.")

// ---- Stolen Fire ------------------------------------------------------------------

/proc/taboo_weave_band(obj/repo)
	var/cap = max(1, repo.magic_repo_capacity)
	var/share = ward_charge(repo) / cap
	if (share >= 0.75)
		return "strong"
	if (share >= 0.25)
		return "steady"
	return "faint"

/mob/living/human/proc/taboo_feel_weave()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/list/lines = list()
	for (var/id in magic_repo_index)
		var/obj/repo = magic_repo_find(id)
		var/turf/T = repo ? get_turf(repo) : null
		if (!T || T.z != here.z || get_dist(here, T) > TABOO_WEAVE_RANGE || repo.magic_repo_dormant())
			continue
		var/where = T == here ? "right here" : "to the [dir2text(get_dir(here, T))]"
		lines += "a [taboo_weave_band(repo)] pull [where]"
	var/guarded = 0
	for (var/obj/O in arcane_warded) // arcane_ward.dm
		var/turf/T = get_turf(O)
		if (T && T.z == here.z && get_dist(here, T) <= TABOO_WEAVE_RANGE && O.arcane_ward_live())
			guarded++
	if (guarded)
		lines += "[guarded] guarded thing\s close by"
	var/over = length(wards_at(here)) // repository_wards.dm
	if (over)
		lines += "[over] ward\s lying over this place"
	if (taboo_hoard > 0)
		lines += "your own hoard, holding [taboo_hoard]"
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>[lines.len ? "You feel [english_list(lines)]." : "You feel nothing woven here."]</i></span>"))

// Repositories beside the walker that they are not tied to.
/mob/living/human/proc/taboo_siphon_targets()
	. = list()
	for (var/obj/O in orange(1, src))
		if (O.magic_repo_finished() && !O.magic_repo_dormant() && !storey_out_of_reach(src, O) && !(islist(magic_registered_repos) && (O.magic_repo_id in magic_registered_repos)) && !O.magic_repo_is_keeper(src))
			. += O

/mob/living/human/proc/taboo_siphon()
	var/room = taboo_hoard_max() - taboo_hoard
	if (room <= 0)
		to_chat(src, SPAN_WARNING("Your hoard can hold no more."))
		return FALSE
	var/list/targets = list()
	for (var/obj/O in taboo_siphon_targets())
		targets["[O.name]"] = O
	if (!targets.len)
		to_chat(src, SPAN_WARNING("Nothing beside you holds a power that is not yours."))
		return FALSE
	var/obj/repo = targets.len == 1 ? targets[targets[1]] : targets[player_input(src, "What do you drink from?", "Siphon", null, "anything", targets, TRUE)]
	if (!repo || !(repo in taboo_siphon_targets()))
		return FALSE
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You hold still and draw.</i></span>"))
	if (!do_after(src, TABOO_SIPHON_TIME, repo) || !(repo in taboo_siphon_targets()))
		return FALSE
	room = taboo_hoard_max() - taboo_hoard
	var/before = ward_charge(repo)
	var/want = min(room, round(before * TABOO_SIPHON_SHARE * taboo_deed_mult("fire")))
	if (want <= 0)
		to_chat(src, SPAN_WARNING("There is too little left in it to take."))
		return FALSE
	ward_drain(repo, want, src)
	var/taken = max(0, before - repo.magic_repo_charge)
	if (!taken)
		return FALSE
	taboo_hoard = min(taboo_hoard_max(), taboo_hoard + taken)
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Something that was not yours settles in you. Your hoard holds [taboo_hoard].</i></span>"))
	log_admin("Siphon: [key_name(src)] took [taken] from [repo.magic_repo_id] of [repo.magic_repo_deity] ([repo.magic_repo_charge] left).")
	taboo_record_act(src, "rob_repository", null, "repo:[repo.magic_repo_id]") // taboo_core.dm
	taboo_used("fire", 2, "Siphon on [repo.magic_repo_id]")
	return TRUE

// Burn the hoard against another god's ward over a lit fire: an Unbinding with
// no materials, no vigil and no god's grant.
/mob/living/human/proc/taboo_burn_hoard()
	if (taboo_hoard < TABOO_HOARD_USE)
		to_chat(src, SPAN_WARNING("Your hoard is nearly empty."))
		return FALSE
	var/list/fires = arcane_fires_beside() // arcane_unbind.dm
	if (!fires.len)
		to_chat(src, SPAN_WARNING("You need a lit fire beside you."))
		return FALSE
	var/obj/fire = fires[1]
	if (!arcane_unbind_pick(fire))
		return FALSE
	var/obj/repo = arcane_unbind_repo
	arcane_unbind_repo = null
	if (!repo || QDELETED(repo) || !arcane_unbind_fire(fire) || !(repo in arcane_unbind_wards(fire)))
		return FALSE
	var/spent = taboo_hoard
	taboo_hoard = 0
	var/before = repo.magic_repo_charge
	ward_drain(repo, magic_era_power(spent * TABOO_HOARD_BURN), src)
	var/drained = max(0, before - repo.magic_repo_charge)
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You feed what you stole to the fire. Something gives way.</i></span>"))
	log_admin("Burn the hoard: [key_name(src)] burned [spent] hoard in [fire] at [arcane_enchant_place(fire)] against [repo.magic_repo_id] of [repo.magic_repo_deity]: [drained] charge drained.")
	if (drained > 0)
		taboo_record_act(src, "unbinding", null, "repo:[repo.magic_repo_id]")
	taboo_used("fire", 3, "Burn the hoard against [repo.magic_repo_id]")
	return TRUE

#undef TABOO_FACES_TIME
#undef TABOO_ALLEGIANCE_TIME
#undef TABOO_SIPHON_TIME
#undef TABOO_SIPHON_SHARE
#undef TABOO_HOARD_USE
#undef TABOO_HOARD_BURN
#undef TABOO_WEAVE_RANGE
