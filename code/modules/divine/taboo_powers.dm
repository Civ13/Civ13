// ============================================================
// Taboo powers, part one (taboo magic plan, PR 6): the Severed Thread, the
// Open Grave and the Gnawing Hunger. Hidden mechanic: keep it out of
// changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// Powers need no god's click; that is what makes them forbidden. They are
// minor works: each use costs the body (stamina), never a repository. Grasp
// uses add 1 Stain and Dominion uses 2 (halved where the god tolerates the
// path, taboo_thresholds.dm); each Dominion use leaves a Ruin for one real
// hour. Strength, duration and body cost follow the land's era (magic_era.dm).
//
//   Severed Thread  Glimpse  Read the wound   examine shows how near death someone is
//                   Grasp    Drink the fading  10 s on a bleeding, downed person moves stamina to you
//                   Dominion Refuse the end    once a real day a killing blow leaves you at the edge
//   Open Grave      Glimpse  Hear the last breath  touching a corpse tells how it died, never who
//                   Grasp    Keep the vessel   a corpse you touch does not rot for a real day
//                   Dominion Borrowed eyes     during a communion, a spirit that agrees lends its sight
//   Gnawing Hunger  Glimpse  Lean belly        hunger and thirst fall 20% slower
//                   Grasp    Bitter blood      illness and poison progress 30% slower
//                   Dominion Feast of the fallen  human meat restores stamina and closes small wounds
//
// Ruin and Lean belly ride the magical-sentence multipliers in
// faction_magic_law.dm (justice_ward_hunger/pool/dull) and never pass the
// caps a court's sentence uses, so a sentenced walker never goes past them.
// ============================================================

#define TABOO_RUIN_TIME 36000          // deciseconds of real time: an hour
#define TABOO_RUIN_MAX 3
#define TABOO_RUIN_HUNGER 1.5          // JUSTICE_WARD_HUNGER
#define TABOO_RUIN_POOL 0.75           // JUSTICE_WARD_POOL_BANE
#define TABOO_RUIN_DULL 20             // JUSTICE_WARD_DULL: two skill levels
#define TABOO_DRINK_TIME 100           // Drink the fading: 10 seconds
#define TABOO_FEAST_GAP 6000           // Feast of the fallen: once every 10 minutes
#define TABOO_DAY_TIME 864000

/mob/living/human
	var/taboo_refused_end_day = null    // saved: the real day Refuse the end last held
	var/taboo_vessel_until = 0          // saved: world.realtime this corpse stops being kept from rot
	var/tmp/taboo_feast_at = 0
	var/tmp/taboo_bitter_progress = -1
	var/tmp/taboo_bitter_tox = -1
	var/tmp/taboo_gazing = FALSE

/mob/living/human/proc/taboo_has(path, tier)
	return !taboo_sealed && taboo_holds(path, tier) // taboo_law.dm: a court's Seal

// Held, sealed or not.
/mob/living/human/proc/taboo_holds(path, tier)
	return islist(taboo_nodes) && (taboo_node_id(path, tier) in taboo_nodes) && taboo_enabled(path) // taboo_thresholds.dm

// After a Grasp or Dominion use: Stain, and Ruin for a Dominion.
/mob/living/human/proc/taboo_used(path, tier, what)
	var/stain = taboo_stance_stain(path, tier >= 3 ? 2 : (tier == 2 ? 1 : 0))
	if (stain > 0)
		taboo_add_stain(stain)
	if (tier >= 3 && !taboo_unnamed()) // taboo_stain.dm: Name no god leaves no Ruin
		taboo_add_ruin(path)
	taboo_use_noticed(path, tier, what) // taboo_stain.dm
	log_game("[key_name(src)] used the taboo power [what].")

/proc/taboo_ruin_kind(path)
	var/static/list/kinds
	if(!kinds)
		kinds = list("severed" = "weariness", "grave" = "dullness", "vow" = "dullness", "hunger" = "hunger", "fire" = "weariness")
	return kinds[path]

/mob/living/human/proc/taboo_ruins_now()
	. = list()
	for (var/kind in taboo_ruin)
		if (isnum(taboo_ruin[kind]) && taboo_ruin[kind] > world.realtime)
			. += kind

/mob/living/human/proc/taboo_add_ruin(path)
	var/kind = taboo_ruin_kind(path)
	if (!kind)
		return
	var/list/now = taboo_ruins_now()
	var/most = TABOO_RUIN_MAX - (islist(taboo_titles) && ("crossing" in taboo_titles) ? 1 : 0) // the Crossing waives one slot
	if (!(kind in now) && now.len >= most)
		return
	if (!islist(taboo_ruin))
		taboo_ruin = list()
	for (var/k in taboo_ruin.Copy())
		if (!(k in now))
			taboo_ruin -= k
	taboo_ruin[kind] = world.realtime + TABOO_RUIN_TIME
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='warning'><i>Something in you frays. It will take a while to mend.</i></span>"))

// Called once a minute from justice_magic_tick() (faction_magic_law.dm), after
// the court's own effects are set, for every living walker.
/proc/taboo_ward_tick()
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat == DEAD || !H.client || (!length(H.taboo_nodes) && !length(H.taboo_ruin) && H.taboo_stain < 25))
			continue
		H.taboo_body_tick()

/mob/living/human/proc/taboo_body_tick()
	taboo_stain_tick() // taboo_stain.dm: bands
	var/list/ruins = taboo_ruins_now()
	if (taboo_has("hunger", 1) && justice_ward_hunger <= 1)
		justice_ward_hunger *= 0.8 // Lean belly
	if ("hunger" in ruins)
		justice_ward_hunger = max(justice_ward_hunger, TABOO_RUIN_HUNGER)
	if ("weariness" in ruins)
		justice_ward_pool = min(justice_ward_pool, TABOO_RUIN_POOL)
		if (islist(stats["stamina"]))
			stats["stamina"][1] = min(stats["stamina"][1], diet_stamina_cap())
	if ("dullness" in ruins)
		justice_ward_dull = max(justice_ward_dull, TABOO_RUIN_DULL)
	if (!ruins.len && length(taboo_ruin))
		taboo_ruin = null
	// Bitter blood: undo some of the last minute's illness and poison.
	if (taboo_has("hunger", 2))
		if (disease && taboo_bitter_progress >= 0 && disease_progression > taboo_bitter_progress)
			disease_progression -= round((disease_progression - taboo_bitter_progress) * 0.3)
		taboo_bitter_progress = disease ? disease_progression : -1
		var/tox = getToxLoss()
		if (taboo_bitter_tox >= 0 && tox > taboo_bitter_tox)
			adjustToxLoss(-((tox - taboo_bitter_tox) * 0.3))
		taboo_bitter_tox = getToxLoss()

// ---- Severed Thread --------------------------------------------------------------

// Called from human examine (examine.dm): Read the wound.
/mob/living/human/proc/taboo_examine(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H == src || stat == DEAD)
		return ""
	. = taboo_eyes_examine(H) + divine_favour_examine(H) // taboo_stain.dm, divine_favour.dm
	if (!H.taboo_has("severed", 1))
		return
	var/share = species && species.total_health ? health / species.total_health : 1
	var/word
	if (share > 0.75)
		word = "far from death"
	else if (share > 0.4)
		word = "hurt, but not near the end"
	else if (share > 0)
		word = "close to the end"
	else
		word = "at the very edge of death"
	return . + "<br><i>You sense that [src] is [word].</i>"

/mob/living/human/proc/taboo_drink_fading(mob/living/human/V)
	if (!istype(V) || V == src || !Adjacent(V) || V.stat == DEAD || V.stat == CONSCIOUS)
		to_chat(src, SPAN_WARNING("You need someone downed beside you."))
		return
	var/bleeding = FALSE
	for (var/obj/item/organ/external/E in V.organs)
		if (E.status & ORGAN_BLEEDING)
			bleeding = TRUE
			break
	if (!bleeding)
		to_chat(src, SPAN_WARNING("Nothing flows from [V] for you to take."))
		return
	if (!do_after(src, TABOO_DRINK_TIME, V))
		return
	if (!islist(stats["stamina"]) || !islist(V.stats["stamina"]))
		return
	var/list/mine = stats["stamina"]
	var/list/theirs = V.stats["stamina"]
	var/take = min(theirs[1], round(magic_era_power(mine[2] * 0.3 * taboo_deed_mult("severed"))))
	theirs[1] -= take
	mine[1] = min(mine[2], mine[1] + take)
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Warmth runs from [V] into you.</i></span>"))
	to_chat(V, SPAN_WARNING("A cold weight settles on you."))
	taboo_used("severed", 2, "Drink the fading on [key_name(V)]")

// Called at the start of death() (death.dm). TRUE when death is refused.
/mob/living/human/proc/taboo_refuse_end(gibbed)
	if (gibbed || !client || !taboo_has("severed", 3))
		return FALSE
	var/today = time2text(world.realtime, "YYYYMMDD")
	if (taboo_refused_end_day == today)
		return FALSE
	if (justice_death_until > recruitment_now())
		return FALSE // a court's death mark is not refused (faction_death.dm)
	taboo_refused_end_day = today
	if (getBrainLoss() > 50)
		adjustBrainLoss(50 - getBrainLoss())
	adjustOxyLoss(-getOxyLoss())
	var/need = (config.health_threshold_crit - 5) - health
	if (need > 0)
		heal_overall_damage(need, 0)
	updatehealth()
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='danger'><i>The thread holds. You refuse the end, barely.</i></span>"))
	taboo_used("severed", 3, "Refuse the end")
	return TRUE

// ---- Open Grave -------------------------------------------------------------------

/mob/living/human/proc/taboo_hear_breath(mob/living/human/C)
	if (!istype(C) || C.stat != DEAD || !Adjacent(C))
		to_chat(src, SPAN_WARNING("You need a body beside you."))
		return
	var/list/kinds = list("wounds" = C.getBruteLoss(), "burns" = C.getBurnLoss(), "poison or sickness" = C.getToxLoss(), "want of air" = C.getOxyLoss(), "a broken mind" = C.getBrainLoss())
	var/worst = "wounds"
	for (var/k in kinds)
		if (kinds[k] > kinds[worst])
			worst = k
	var/by_hand = ishuman(C.lastattacker) && C.lastattacker != C
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>The last breath of [C] whispers of [worst][by_hand ? ", and of a hand that did it" : ""].</i></span>"))

/mob/living/human/proc/taboo_keep_vessel(mob/living/human/C)
	if (!istype(C) || C.stat != DEAD || !Adjacent(C))
		to_chat(src, SPAN_WARNING("You need a body beside you."))
		return
	C.taboo_vessel_until = world.realtime + round(magic_era_power(TABOO_DAY_TIME * taboo_deed_mult("grave")))
	C.reset_corpse_decay_age() // human_corpse_decay.dm
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You lay a hand on [C]. It will keep.</i></span>"))
	taboo_used("grave", 2, "Keep the vessel on [C]")

// Read by the corpse decay process: TRUE while a body is kept.
/mob/living/human/proc/taboo_vessel_kept()
	return taboo_vessel_until > world.realtime

/mob/living/human/proc/taboo_borrowed_eyes()
	var/datum/arcane_communion/C = arcane_communing // arcane_spirits.dm
	if (!C || !C.current() || !C.spirit)
		to_chat(src, SPAN_WARNING("No spirit is with you."))
		return
	var/mob/observer/ghost/G = C.spirit
	var/answer = WWinput(G, "[real_name] asks to see through you while you stay near. You can end it at any time (End the Communion).", "Borrowed eyes", "No", list("Yes", "No"))
	if (answer != "Yes" || !C || !C.current() || !client)
		to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("<i>The spirit keeps its sight to itself.</i>")))
		return
	taboo_gazing = TRUE
	client.perspective = EYE_PERSPECTIVE
	client.eye = G
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>You see as the dead see.</i></span>"))
	log_admin("Borrowed eyes: [key_name(src)] sees through the spirit [key_name(G)].")
	taboo_used("grave", 3, "Borrowed eyes through [key_name(G)]")

// Called when a communion finishes (arcane_spirits.dm).
/mob/living/human/proc/taboo_end_gaze()
	if (!taboo_gazing)
		return
	taboo_gazing = FALSE
	if (client)
		client.eye = client.mob
		client.perspective = MOB_PERSPECTIVE

// ---- Gnawing Hunger ----------------------------------------------------------------

// Called from taboo_on_eat() (taboo_hooks.dm): Feast of the fallen.
/mob/living/human/proc/taboo_feast(obj/item/weapon/reagent_containers/food/snacks/F, source_type = null)
	if (!taboo_has("hunger", 3) || world.realtime < taboo_feast_at)
		return
	if (!ispath(source_type, /obj/item/weapon/reagent_containers/food/snacks/meat/human))
		if (!istype(F, /obj/item/weapon/reagent_containers/food/snacks/meat/human)) // human meat only (Val, 2026-12-02)
			return
	taboo_feast_at = world.realtime + TABOO_FEAST_GAP
	var/mult = taboo_deed_mult("hunger")
	divine_drain(src, -magic_era_power(0.25 * mult))
	heal_overall_damage(round(magic_era_power(10 * mult)), round(magic_era_power(5 * mult)))
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, "<span class='notice'><i>Strength runs back into you with every bite.</i></span>"))
	taboo_used("hunger", 3, "Feast of the fallen")

// ---- The verb ---------------------------------------------------------------------

/mob/living/human/proc/taboo_refresh_verbs()
	var/active = taboo_holds("severed", 2) || taboo_has_unspoken()
	for (var/path in list("grave", "vow", "fire"))
		for (var/tier in 1 to 3)
			active = active || taboo_holds(path, tier)
	if (active)
		verbs |= /mob/living/human/proc/taboo_draw
	else
		verbs -= /mob/living/human/proc/taboo_draw

/mob/living/human/proc/taboo_draw()
	set name = "Draw Within"
	set category = "IC"
	set desc = "Reach for what you have become."

	if (usr != src || !client || client.mob != src || stat != CONSCIOUS || restrained())
		return
	if (taboo_sealed)
		to_chat(src, SPAN_WARNING("You reach inward and find it shut."))
		return
	var/list/choices = list()
	if (taboo_has("severed", 2))
		choices["Drink the fading"] = "drink"
	if (taboo_has("grave", 1))
		choices["Hear the last breath"] = "breath"
	if (taboo_has("grave", 2))
		choices["Keep the vessel"] = "vessel"
	if (taboo_has("grave", 3))
		choices["Borrowed eyes"] = "eyes"
	if (taboo_has("vow", 1))
		choices["Two faces"] = "faces"
	if (taboo_has("vow", 2))
		choices["Cut a thread"] = "cut"
	if (taboo_has("vow", 3))
		choices["False allegiance"] = "allegiance"
	if (taboo_has("fire", 1))
		choices["Feel the weave"] = "weave"
	if (taboo_has("fire", 2))
		choices["Siphon"] = "siphon"
	if (taboo_has("fire", 3))
		choices["Burn the hoard"] = "burn"
	if (taboo_has_unspoken())
		choices["Name no god"] = "unnamed"
	if (!choices.len)
		taboo_refresh_verbs()
		return
	var/pick = player_input(src, "What do you reach for?", "Draw Within", null, "anything", choices, TRUE)
	var/power = choices[pick]
	if (!power)
		return
	if (power == "unnamed")
		taboo_name_no_god() // taboo_stain.dm
		return
	if (power == "burn") // paid from the hoard itself
		taboo_burn_hoard() // taboo_powers_vow_fire.dm
		return
	if (!taboo_can_pay())
		to_chat(src, SPAN_WARNING("You are too spent."))
		return
	switch (power)
		if ("eyes")
			taboo_borrowed_eyes()
			return
		if ("faces")
			taboo_pay()
			taboo_take_two_faces()
			return
		if ("cut")
			if (taboo_cut_thread())
				taboo_pay()
				taboo_used("vow", 2, "Cut a thread")
			return
		if ("allegiance")
			if (taboo_false_allegiance())
				taboo_pay()
				taboo_used("vow", 3, "False allegiance")
			return
		if ("weave")
			taboo_pay()
			taboo_feel_weave()
			return
		if ("siphon")
			if (taboo_siphon())
				taboo_pay()
			return
	var/list/near = list()
	for (var/mob/living/human/M in range(1, src))
		if (storey_out_of_reach(src, M))
			continue
		if (M != src)
			near["[M.name]"] = M
	if (!near.len)
		to_chat(src, SPAN_WARNING("No one is beside you."))
		return
	var/who = player_input(src, "Whom?", "Draw Within", null, "anything", near, TRUE)
	var/mob/living/human/T = near[who]
	if (!T || !Adjacent(T))
		return
	taboo_pay() // taboo_powers_vow_fire.dm: the body, or the hoard
	switch (power)
		if ("drink")
			taboo_drink_fading(T)
		if ("breath")
			taboo_hear_breath(T)
		if ("vessel")
			taboo_keep_vessel(T)

#undef TABOO_RUIN_TIME
#undef TABOO_RUIN_MAX
#undef TABOO_RUIN_HUNGER
#undef TABOO_RUIN_POOL
#undef TABOO_RUIN_DULL
#undef TABOO_DRINK_TIME
#undef TABOO_FEAST_GAP
#undef TABOO_DAY_TIME
