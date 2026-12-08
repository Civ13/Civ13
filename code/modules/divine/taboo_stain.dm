// ============================================================
// Stain consequences, Absolution and the Unspoken (taboo magic plan, PR 8).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// Stain bands:
//   25+  pets shy from the walker (the minute tick, taboo_powers.dm)
//   50+  the god is told of each Grasp or Dominion use on a forbidden path;
//        Mercy and Vigil heal half (covenant.dm); what they feed a repository
//        counts half (ward_refill(), repository.dm)
//   75+  blessings fail: Bless will not take for them (arcane_bless via
//        divine_problem) and a nation's blessings do not reach them; no
//        repository takes them as a resident or new target (repository.dm,
//        repository_ties.dm); wards that spare members treat them as
//        outsiders (faction_magic_law.dm); close examine shows a tell
//   100  the Unspoken is offered (Beseech > Look inward) and the god is told
//
// Absolve: a god-given invocation at one of the god's altars, on another
// follower of that god beside the caster. Grant takes 25 Stain and 10% of the
// ceiling of a repository the caster keeps. taboo_absolve() is the shared
// entry point (the clergy plan's penance and petitions call it too).
//
// Return: getting from 75+ back under 25 through Absolution earns the title
// and lets the walker set aside one deed title (Look inward).
//
// The Unspoken: offered at Stain 100 or with three Dominions. Its power, Name
// no god, once a real day for a real hour: taboo powers cost no body and leave
// no Ruin.
// ============================================================

#define TABOO_ABSOLVE_STAIN 25
#define TABOO_ABSOLVE_SHARE 0.1
#define TABOO_UNNAMED_TIME 36000 // a real hour
#define TABOO_SHY_RANGE 4

/mob/living/human
	var/taboo_return_state = null      // saved: "deep" once at Stain 75+, "pending" when a deed title may be set aside
	var/taboo_unnamed_day = null       // saved: the real day Name no god was last taken
	var/taboo_unnamed_until = 0        // saved: world.realtime Name no god ends
	var/tmp/taboo_absolve_repo = null  // the repository id an Absolve is asked against

// ---- Bands --------------------------------------------------------------------------

/mob/living/human/proc/taboo_band()
	if (taboo_stain >= 100)
		return 100
	if (taboo_stain >= 75)
		return 75
	if (taboo_stain >= 50)
		return 50
	if (taboo_stain >= 25)
		return 25
	return 0

// Mercy and Vigil (covenant.dm): half at 50+.
/mob/living/human/proc/taboo_mercy_mult()
	return taboo_stain >= 50 ? 0.5 : 1

// What this person feeds a repository (ward_refill(), repository.dm): half at 50+.
/mob/living/human/proc/taboo_feed_mult()
	return taboo_stain >= 50 ? 0.5 : 1

// 75+: no repository takes them as a resident or new target; Bless fails.
/mob/living/human/proc/taboo_shunned()
	return taboo_stain >= 75

/mob/living/human/proc/taboo_tell_god(text)
	if (!istext(divine_patron) || !length(divine_patron))
		return
	for (var/client/C in divine_online_operators(divine_patron)) // covenant.dm
		to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='warning'>[divine_patron]: [real_name] ([ckey]) [text]</span>"))

// Called from taboo_add_stain() (taboo_core.dm) after Stain changes.
/mob/living/human/proc/taboo_stain_changed(before)
	if (taboo_stain >= 75 && !taboo_return_state)
		taboo_return_state = "deep"
	if (before < 100 && taboo_stain >= 100)
		taboo_tell_god("is wholly stained.")
		taboo_staff_note("[key_name(src)] reached Stain 100.")

// Called from taboo_used() (taboo_powers.dm).
/mob/living/human/proc/taboo_use_noticed(path, tier, what)
	if (tier >= 2 && taboo_stain >= 50 && taboo_my_stance(path) == "forbidden")
		taboo_tell_god("used [what].")

// Close examine (taboo_examine(), taboo_powers.dm).
/mob/living/human/proc/taboo_eyes_examine(mob/user)
	if (!taboo_shunned() || stat == DEAD || !user || !within_reach(user, src))
		return ""
	return "<br><i>Something in [src]'s eyes is hard to meet.</i>"

// The minute tick (taboo_body_tick(), taboo_powers.dm).
/mob/living/human/proc/taboo_stain_tick()
	if (taboo_stain >= 25)
		for (var/mob/living/simple_animal/pet/P in oview(TABOO_SHY_RANGE, src))
			if (!P.client && P.stat != DEAD && P.flee_target != src)
				P.set_flee_target(src)
	if (taboo_shunned()) // a nation's blessings do not reach them
		justice_ward_hunger = max(1, justice_ward_hunger)
		justice_ward_pool = min(1, justice_ward_pool)
		justice_ward_dull = max(0, justice_ward_dull)

// ---- Absolution ------------------------------------------------------------------------

// Removes up to amount Stain, never below floor (the clergy plan's bands 0,
// 10, 30 or 50). With repo, that repository pays a tenth of its ceiling first,
// and nothing happens when it can't. Returns the Stain removed.
/proc/taboo_absolve(mob/living/human/H, amount, floor = null, source = "absolve", by_ckey = null, obj/repo = null)
	if (!istype(H) || QDELETED(H) || !isnum(amount) || amount <= 0)
		return 0
	H.taboo_stain_decay() // taboo_core.dm
	var/low = isnum(floor) ? clamp(round(floor), 0, 100) : 0
	var/target = max(low, H.taboo_stain - round(amount))
	if (target >= H.taboo_stain)
		return 0
	if (repo)
		var/cost = taboo_absolve_cost(repo)
		if (!repo.magic_repo_finished() || repo.magic_repo_dormant() || !ward_spend(repo, cost, "blessings", by_ckey)) // repository_theft.dm
			return 0
	var/removed = H.taboo_stain - target
	H.taboo_stain = target
	if (H.taboo_return_state == "deep" && H.taboo_stain < 25)
		H.taboo_grant_title("return")
		H.taboo_return_state = H.taboo_deed_titles().len ? "pending" : null
	taboo_staff_note("[key_name(H)] was absolved of [removed] Stain ([source][by_ckey ? " by [by_ckey]" : ""]); now [H.taboo_stain].")
	H.taboo_journal("Absolved", "On [time2text(world.realtime, "DD Month YYYY")], [removed] Stain lifted ([source]). Stain [H.taboo_stain].") // taboo_thresholds.dm
	to_chat(H, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Something heavy lifts from you.</i></span>"))
	return removed

/proc/taboo_absolve_cost(obj/repo)
	return max(1, round(repo.magic_repo_capacity * TABOO_ABSOLVE_SHARE))

/mob/living/human/proc/taboo_deed_titles()
	. = list()
	for (var/id in taboo_titles)
		if (findtext(id, "deeds") == 1)
			. += id

// Repositories of their own god this caster keeps that could pay an Absolve now.
/mob/living/human/proc/taboo_absolve_repos()
	. = list()
	var/god = divine_book_key(divine_patron)
	for (var/obj/O in magic_repos_kept()) // repository.dm
		if (O.magic_repo_deity == god && O.magic_repo_finished() && !O.magic_repo_dormant() && ward_charge(O) >= taboo_absolve_cost(O))
			. += O

// divine_problem("absolve") (covenant.dm).
/mob/living/human/proc/taboo_absolve_problem()
	var/god = divine_book_key(divine_patron)
	var/at_altar = FALSE
	for (var/obj/O in arcane_altar_beside()) // arcane_altars.dm
		if (O.arcane_altar_live() == god)
			at_altar = TRUE
			break
	if (!at_altar)
		return "You need to stand at an altar of your god."
	if (taboo_absolve_repo)
		var/obj/repo = magic_repo_find(taboo_absolve_repo)
		if (!repo || !(repo in taboo_absolve_repos()))
			return "What you would pay with can't bear it."
	else if (!length(taboo_absolve_repos()))
		return "Nothing you keep holds enough to pay for it."
	return null

// divine_target_legal("absolve") (covenant.dm): another follower of the same god, stained.
/proc/taboo_absolve_target(mob/living/human/caster, mob/living/human/target)
	return target != caster && target.client && target.taboo_stain > 0 && !target.arcane_apostate_of && divine_book_key(target.divine_patron) == divine_book_key(caster.divine_patron)

// Beseech (covenant.dm): pick the repository that pays.
/mob/living/human/proc/taboo_absolve_choose()
	taboo_absolve_repo = null
	var/list/repos = list()
	for (var/obj/O in taboo_absolve_repos())
		repos["[O.name] ([O.magic_repo_id])"] = O.magic_repo_id
	if (!repos.len)
		to_chat(src, SPAN_WARNING("Nothing you keep holds enough to pay for it."))
		return FALSE
	var/id = repos.len == 1 ? repos[repos[1]] : repos[player_input(src, "What pays for it?", "Absolve", null, "anything", repos, TRUE)]
	if (!id)
		return FALSE
	taboo_absolve_repo = id
	return TRUE

/mob/living/human/proc/taboo_absolve_scope(mob/living/human/target)
	var/obj/repo = magic_repo_find(taboo_absolve_repo)
	if (!repo || !istype(target))
		return null
	return "absolve-v1: lift up to [TABOO_ABSOLVE_STAIN] Stain from [target.real_name] (now [target.taboo_stain]); costs [taboo_absolve_cost(repo)] charge from the [magic_repo_tier_name(repo.magic_repo_tier)] repository [repo.magic_repo_id]; costs the slot, one pouch item"

// On Grant (divine_dispatch(), covenant.dm).
/mob/living/human/proc/taboo_absolve_granted(mob/living/human/target)
	var/obj/repo = magic_repo_find(taboo_absolve_repo)
	taboo_absolve_repo = null
	var/removed = taboo_absolve(target, TABOO_ABSOLVE_STAIN, null, "Absolve", ckey, repo)
	if (!removed)
		to_chat(src, SPAN_WARNING("Nothing takes. What you would pay with could not bear it."))
		return FALSE
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You feel something give way in [target].</i></span>"))
	return TRUE

// Look inward (taboo_core.dm): after a Return, set aside one deed title.
/mob/living/human/proc/taboo_offer_return()
	if (taboo_return_state != "pending")
		return
	var/list/held = list()
	for (var/id in taboo_deed_titles())
		var/name = taboo_title_name(id)
		if (name)
			held[name] = id
	if (!held.len)
		taboo_return_state = null
		return
	var/pick = player_input(src, "You came back. You may set aside one name you earned on the way.", "Look inward", null, "anything", held + "Not now", TRUE)
	var/id = held[pick]
	if (!id || taboo_return_state != "pending" || !(id in taboo_titles))
		return
	taboo_titles -= id
	taboo_return_state = null
	taboo_staff_note("[key_name(src)] set aside the title [pick] on returning.")
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You set [pick] down and leave it behind.</i></span>"))

// ---- The Unspoken ------------------------------------------------------------------------

/mob/living/human/proc/taboo_dominions()
	. = 0
	for (var/path in taboo_paths())
		if (islist(taboo_nodes) && (taboo_node_id(path, 3) in taboo_nodes))
			.++

/mob/living/human/proc/taboo_unspoken_ready()
	if (!taboo_follower() || !taboo_enabled() || (islist(taboo_nodes) && ("unspoken" in taboo_nodes)))
		return FALSE
	return taboo_stain >= 100 || taboo_dominions() >= 3

/mob/living/human/proc/taboo_has_unspoken()
	return islist(taboo_nodes) && ("unspoken" in taboo_nodes) && taboo_enabled()

// Look inward (taboo_offer_thresholds(), taboo_thresholds.dm).
/mob/living/human/proc/taboo_offer_unspoken()
	if (!taboo_unspoken_ready())
		return
	var/answer = WWinput(src, "The Unspoken waits for you. Nothing comes after it.", "Look inward", "Not now", list("Take it", "Not now"))
	if (answer != "Take it")
		if (!islist(taboo_refused))
			taboo_refused = list()
		taboo_refused |= "unspoken"
		return
	if (!taboo_unspoken_ready())
		return
	if (!islist(taboo_nodes))
		taboo_nodes = list()
	taboo_nodes += "unspoken"
	if (islist(taboo_refused))
		taboo_refused -= "unspoken"
		if (!taboo_refused.len)
			taboo_refused = null
	taboo_grant_title("unspoken")
	taboo_journal("The Unspoken", "Taken on [time2text(world.realtime, "DD Month YYYY")]. Stain [taboo_stain].")
	taboo_staff_note("[key_name(src)] took the Unspoken (Stain [taboo_stain]).")
	taboo_tell_god("has taken the Unspoken.")
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You no longer need to say anyone's name.</i></span>"))
	taboo_refresh_verbs() // taboo_powers.dm

/mob/living/human/proc/taboo_unnamed()
	return taboo_unnamed_until > world.realtime && taboo_has_unspoken()

/mob/living/human/proc/taboo_name_no_god()
	var/today = taboo_today()
	if (taboo_unnamed_day == today)
		to_chat(src, SPAN_WARNING("You have already gone unnamed once today."))
		return FALSE
	taboo_unnamed_day = today
	taboo_unnamed_until = world.realtime + TABOO_UNNAMED_TIME
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>For an hour you belong to no one, and nothing you do will cost you.</i></span>"))
	log_game("[key_name(src)] used the taboo power Name no god.")
	return TRUE

#undef TABOO_ABSOLVE_STAIN
#undef TABOO_ABSOLVE_SHARE
#undef TABOO_UNNAMED_TIME
#undef TABOO_SHY_RANGE
