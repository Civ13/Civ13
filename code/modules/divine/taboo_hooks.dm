// ============================================================
// Taboo act hooks (taboo magic plan, PR 4). Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Each act reaches taboo_record_act() (taboo_core.dm) from a hook the base
// code already calls:
//   human death (death.dm)          kill_helpless, kinslaying, ritual_sacrifice of an NPC
//   animal death (simple_animal.dm)  ritual_sacrifice
//   digging up a grave (religious.dm) open_grave
//   eating human meat (snacks.dm)    eat_forbidden (Gnawing Hunger's only act)
//   re-dedicating an altar (arcane_altars.dm) desecrate_altar
//   an Unbinding (arcane_unbind.dm)  unbinding
//   renouncing (arcane_apostate.dm)  renounce
//   burning a torn capstone chapter (paper.dm, bundle.dm) burn_word
// Siphon (taboo_powers_vow_fire.dm) records rob_repository. Later PRs and the
// clergy plan call it for bargain_dead, sworn_deed, rob_repository (only when
// the drawer's god forbids the draw) and desecrate_dead. Everything here is a no-op off persistent worlds or with the
// kill switch off (taboo_enabled()).
// ============================================================

#define TABOO_KILL_WINDOW (60 SECONDS)

/mob/living/human

/obj/structure/religious/grave
	var/taboo_buried_by = null // ckey of whoever last filled it in

// ---- Deaths -------------------------------------------------------------------------

// Who dealt the last recent blow, or null.
/proc/taboo_killer_of(mob/living/L)
	var/mob/living/human/K = L.lastattacker
	if (!istype(K) || K == L || QDELETED(K))
		return null
	if (ishuman(L))
		var/mob/living/human/V = L
		if (V.round_fact_hit_time < 0 || world.time - V.round_fact_hit_time > TABOO_KILL_WINDOW)
			return null
	return K

// Called from /mob/living/human/death() before a court's death mark is settled.
/proc/taboo_on_death(mob/living/human/V)
	if (!istype(V) || !taboo_enabled())
		return
	var/mob/living/human/K = taboo_killer_of(V)
	if (!K)
		return
	if (!taboo_victim_ckey(V))
		taboo_try_sacrifice(K, V) // an NPC: only a sacrifice on an altar counts
		return
	if (V.justice_death_until > recruitment_now())
		return // a court's sentence carried out is no taboo
	if (V.offering_sacrificed)
		return // offering_unwilling.dm already counted it as an unwilling offering
	if (V.restrained() || (V.sleeping > 0 && V.health > 0))
		taboo_record_act(K, "kill_helpless", V)
	var/kin = K.civilization && K.civilization != "none" && K.civilization == V.civilization
	if (!kin && istext(K.divine_patron) && length(K.divine_patron))
		kin = divine_book_key(K.divine_patron) == divine_book_key(V.divine_patron)
	if (kin)
		taboo_record_act(K, "kinslaying", V)

// Called from /mob/living/simple_animal/death().
/proc/taboo_on_animal_death(mob/living/simple_animal/A)
	if (!istype(A) || !taboo_enabled("severed"))
		return
	var/mob/living/human/K = A.lastattacker
	if (istype(K) && K != A)
		taboo_try_sacrifice(K, A)

// A held or bound animal or NPC killed beside an altar is a sacrifice.
/proc/taboo_try_sacrifice(mob/living/human/K, mob/living/L)
	if (!istype(K) || !istype(L) || !within_reach(K, L))
		return FALSE
	var/held = L.buckled || K.pulling == L
	if (!held && ishuman(L))
		held = L.restrained()
	if (!held)
		return FALSE
	for (var/obj/O in range(1, L))
		if (O.arcane_altar_deity && O.arcane_altar_live() && !storey_out_of_reach(L, O)) // arcane_altars.dm
			return taboo_record_act(K, "ritual_sacrifice", L, "altar:[O.arcane_altar_spot]")
	return FALSE

// ---- Graves --------------------------------------------------------------------------

// Called from the grave's shovel work just before it is uncovered.
/proc/taboo_on_grave_dug(mob/living/human/user, obj/structure/religious/grave/G)
	if (!istype(user) || !istype(G) || !taboo_enabled("grave") || (user.ckey && G.taboo_buried_by == user.ckey))
		return FALSE
	var/holds_body = FALSE
	for (var/atom/movable/A in G)
		if (ishuman(A) || istype(A, /obj/structure/religious/remains))
			holds_body = TRUE
		else if (istype(A, /obj/structure/closet/coffin))
			for (var/mob/living/human/M in A)
				holds_body = TRUE
		if (holds_body)
			break
	if (!holds_body)
		return FALSE
	return taboo_record_act(user, "open_grave", null, "grave:[G.x],[G.y],[G.z]")

// ---- The body --------------------------------------------------------------------------

// Called from a bite of food (On_Consume).
/proc/taboo_on_eat(mob/living/human/H, obj/item/F, source_type = null)
	var/human_meat = istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat/human) || ispath(source_type, /obj/item/weapon/reagent_containers/food/snacks/meat/human)
	if (istype(H) && human_meat && taboo_enabled("hunger"))
		taboo_record_act(H, "eat_forbidden")
	if (istype(H) && length(H.taboo_nodes))
		if (source_type)
			H.taboo_feast(F, source_type) // taboo_powers.dm
		else
			H.taboo_feast(F) // taboo_powers.dm
	if (istype(H) && H.divine_patron)
		H.god_conduct_eat(F) // god_might.dm

// Called when a book, sheet or bundle burns to ash (book.dm, paper.dm,
// bundle.dm): any chapter matching a current-era capstone counts as the
// written word burned.
/proc/taboo_on_word_burned(mob/user, obj/item/I)
	var/mob/living/human/H = user
	if (!istype(H) || !istype(I) || !map || map.ordinal_age <= 0 || !taboo_enabled("fire"))
		return FALSE
	var/list/caps = era_capstone_nodes(map.ordinal_age) // era_loss.dm
	if (!caps.len)
		return FALSE
	var/list/cap_ids = list()
	for (var/datum/research_node/cap in caps)
		cap_ids[cap.id] = TRUE
	var/list/items = list(I)
	for (var/obj/item/inside in I)
		items += inside
	var/recorded = FALSE
	var/list/seen = list()
	for (var/obj/item/item in items)
		var/list/ids = item.era_record_node_ids()
		if (!islist(ids))
			continue
		for (var/node_id in ids)
			if (cap_ids[node_id] && !seen[node_id])
				seen[node_id] = TRUE
				if (taboo_record_act(H, "burn_word", null, "word:[node_id]"))
					recorded = TRUE
	return recorded

#undef TABOO_KILL_WINDOW
