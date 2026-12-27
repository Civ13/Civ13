// ============================================================
// Offering the unwilling (docs/ritual-offering-plan.md, PR 5). Hidden mechanic:
// keep it out of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Clergy may lead the rite over another player's character who is helpless
// beside the altar: bound, held, downed or asleep. No consent is asked. The
// same vigil is kept; the victim must stay helpless and beside the altar.
//  - It is an ordinary killing for the death legacy, recorded as cause
//    "sacrificed": double a death at another's hands on return. Never a full
//    wipe, never revival refused, never Offering rank for anyone.
//  - It is the taboo act "unwilling_offering" (Severed Thread), always: it is
//    on the stance_exempt list, so no god's stance lessens its stain.
//  - A god whose stance sanctions the Severed Thread gains half the temple
//    charge a willing offering gives; never martyr might.
// A court's death sentence may be carried out this way: the death mark wipes
// the character as it always does, there is no taboo, and a god that accepts
// offerings of the self gains the full temple charge (no martyr, no rank).
// ============================================================

#define OFFERING_UNWILLING_SHARE 0.5

/mob/living/human
	var/tmp/offering_sacrificed = FALSE // dying of an unwilling offering (death_legacy.dm cause "sacrificed")

// Bound, held, downed or asleep.
/proc/offering_helpless(mob/living/human/V)
	if (!istype(V) || V.stat == DEAD)
		return FALSE
	return V.restrained() || length(V.grabbed_by) || V.stat != CONSCIOUS || V.lying || V.sleeping > 0

// A court's death mark that would take if V died here now.
/proc/offering_court_mark(mob/living/human/V)
	if (!istype(V) || !map || V.justice_death_until <= recruitment_now())
		return FALSE
	if (V.justice_death_key && !justice_binds(V.justice_death_key, get_turf(V))) // faction_law_books.dm
		return FALSE
	return justice_death_mark_stands(V, faction_roster_account(V)) // faction_death.dm

// Why the leader can't offer V against their will, or null.
/mob/living/human/proc/offering_unwilling_refusal(mob/living/human/V)
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		return "only clergy of the faith lead an offering"
	if (faith_sanct_blocks(TRUE))
		return "you are not sanctified"
	if (!istype(V) || V == src || !V.ckey || istype(V, /mob/living/human/corpse))
		return "only another person can be offered"
	if (V.divine_is_own_god())
		return "a god's own character can't be offered"
	if (!offering_helpless(V))
		return "they must be bound, held or down"
	return null

// Picked in Lead an offering while helpless: the unwilling rite.
/mob/living/human/proc/offering_unwilling_rite(mob/living/human/V, obj/structure/altar/A)
	var/why = offering_unwilling_refusal(V)
	if (why)
		to_chat(src, SPAN_WARNING("[V.real_name] can't be offered: [why]."))
		return FALSE
	var/vigil = max(10, offering_balance_num("vigil_seconds", 60))
	if (player_alert(src, "[V.real_name] has not consented. Offer them to [religion] against their will? Keep them helpless beside the altar for [vigil] seconds.", "Offering", list("Stop", "Begin")) != "Begin")
		return FALSE
	if (offering_unwilling_refusal(V) || !within_reach(V, A))
		return FALSE
	var/turf/leader_at = get_turf(src)
	A.visible_message("<span class='danger'>[real_name] begins to offer <b>[V.real_name]</b> at the altar of [religion].</span>")
	to_chat(V, SPAN_DANGER("[real_name] means to offer you at the altar of [religion]."))
	log_game("[key_name(src)] began an unwilling offering of [key_name(V)] at [A.x],[A.y],[A.z] ([religion]).")
	for (var/i in 1 to vigil)
		sleep(10)
		if (QDELETED(A) || QDELETED(V) || QDELETED(src) || stat != CONSCIOUS || get_turf(src) != leader_at || !within_reach(V, A) || !offering_helpless(V))
			if (!QDELETED(A))
				A.visible_message("<span class='notice'>The offering is broken off.</span>")
			return FALSE
	if (offering_unwilling_refusal(V))
		return FALSE
	return offering_unwilling_complete(V, A, src)

/proc/offering_unwilling_complete(mob/living/human/V, obj/structure/altar/A, mob/living/human/leader)
	var/list/K = V.offering_knowledge()
	var/faith = leader.religion
	var/court = offering_court_mark(V)
	var/god = faith_god_of(faith) // faith_gods.dm
	if (god && pantheon_god_fallen(god))
		god = null
	var/share = 0
	if (court)
		share = offering_god_accepting(faith) ? 1 : 0
	else
		taboo_record_act(leader, "unwilling_offering", V) // taboo_core.dm: always taboo, whatever the god's stance
		if (god && taboo_stance(god, "severed") == "sanctioned")
			share = OFFERING_UNWILLING_SHARE
	V.offering_sacrificed = !court
	if (!court)
		V.death_method_override = "sacrificed"
	A.visible_message("<span class='danger'><b>[V.real_name]</b> is offered to [faith] at the altar. Their breath leaves them.</span>")
	log_game("Offering: [key_name(leader)] offered [key_name(V)] against their will to [faith] at [A.x],[A.y],[A.z][court ? " (a court's death sentence)" : ""].")
	message_admins("[key_name_admin(leader)] offered [key_name_admin(V)] to [faith] against their will[court ? " (a court's death sentence)" : ""].")
	V.death()
	if (V.stat != DEAD)
		V.offering_sacrificed = FALSE
		return FALSE
	if (share > 0 && god)
		var/gained = 0
		var/obj/R = faith_temple_here(faith) // faith_temples.dm
		if (R)
			var/amount = min(round(offering_temple_charge(K[1], K[2]) * share, 1), round(R.magic_repo_capacity * 0.25, 1))
			if (amount >= 1)
				gained = ward_refill(R, amount, "martyr")
		divine_log_add(god, null, court ? "received a sentenced life at the altar" : "received an unwilling offering", faith, 0, "[gained] charge to the temple")
		for (var/client/C in divine_staff_for(god))
			to_chat(C, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>[divine_label_for(god)] receives [court ? "a sentenced life" : "an unwilling offering"] at [faith].</i></span>"))
		log_game("Offering: [god] gained [gained] temple charge from an unwilling offering at [faith].")
	return TRUE

#undef OFFERING_UNWILLING_SHARE
