// ============================================================
// Prizes and colours (docs/hull-ledger.md)
// ------------------------------------------------------------
// Pirate-age sailing, phase 2.
//
// - Colours. At her tiller a ship hoists her owners' colours, a plain
//   ensign or the black flag (any crew may fly any of them: false colours
//   are an old trick). Other ships read them in their hail list, and her
//   lookout calls a ship's colours when she first comes in sight or changes
//   them. Running dark hides them with her name. They are saved with her.
// - Striking the colours. Her crew strike her colours to surrender: she
//   stops and will not sail, her guns fall silent, and her crew cannot cut
//   or cast off grappling lines. Her crew and every ship in sight hear it.
//   Her crew hoist them again once no lines hold her. It is not saved.
// - Prizes. A stranger at the tiller of a registered ship can take her as a
//   prize: the papers are rewritten to their party, with them as captain.
//   She must have struck (PRIZE_STRUCK_TIME at the tiller), or none of her
//   crew may stand free aboard while they hold the tiller for
//   PRIZE_HOLD_TIME. Like all shared property, only while one of her owners
//   is in the world.
// ============================================================

#define PRIZE_STRUCK_TIME 100
#define PRIZE_HOLD_TIME 1200

/datum/craft
	// What she flies at the masthead: "" for nothing.
	var/colours = ""
	var/tmp/struck = FALSE

/datum/hull_ledger
	// What her lookout last called for each ship in sight: craft = colours.
	var/tmp/list/colours_seen

// ---- Colours ----

// What the other ship sees at her masthead.
/// Returns text describing the colours the craft is flying.
/datum/craft/proc/colours_text()
	if (struck)
		return "her colours struck"
	return colours ? "flying [colours]" : "flying no colours"

// The colours this sailor may hoist: label = colours.
/// Returns the list of colours H may hoist, mapping menu labels to flag text.
/datum/craft/proc/colours_choices(mob/living/human/H)
	. = list()
	var/party = party_train_party_of(H)
	if (party)
		var/owner = party_train_party_name(party)
		.["The colours of [owner]"] = "the colours of [owner]"
	.["A plain ensign"] = "a plain ensign"
	.["The black flag"] = "the black flag"
	.["Haul down her flag"] = ""

/// Sets the colours the craft flies and tells the crew. Returns FALSE when she has struck.
/datum/craft/proc/set_colours(text, mob/who = null)
	if (struck)
		return FALSE
	colours = text
	crew_message(SPAN_NOTICE(colours ? "[who ? who : "Her crew"] run[who ? "s" : ""] up [colours] at the [name]'s masthead." : "[who ? who : "Her crew"] haul[who ? "s" : ""] down the [name]'s flag."))
	return TRUE

// One ledger step: her lookout calls the colours of ships in sight.
/// Lets the lookout note the colours of nearby ships and report changes.
/datum/hull_ledger/proc/step_colours()
	if (!craft || !craft.body || !craft.body.placed())
		return 0
	var/mob/living/human/watch = lookout()
	if (!watch)
		colours_seen = null
		return 0
	var/list/was = colours_seen
	colours_seen = list()
	var/turf/here = craft.centre()
	var/called = 0
	for (var/datum/craft/C in crafts)
		if (C == craft || !C.centre() || !craft.sights(C) || !craft.knows(C))
			continue
		var/now = C.colours_text()
		colours_seen[C] = now
		if (was && was[C] == now)
			continue
		craft.crew_message(SPAN_NOTICE("[watch] calls from the bow: \"The [C.name], [get_dist(here, C.centre())] tile\s [submarine_bearing(here, C.centre())], [now]!\""))
		called++
	return called

// ---- Striking ----

// Strikes her colours (or hoists them again). Returns TRUE when it changed.
/// Strikes or rehoists the craft's colours according to state. Returns TRUE when it changed.
/datum/craft/proc/strike_colours(state, mob/who = null)
	state = state ? TRUE : FALSE
	if (struck == state)
		return FALSE
	if (!state && grapple)
		last_refusal = "lines still hold her"
		return FALSE
	struck = state
	if (struck)
		set_speed(VESSEL_SPEED_STOP)
	var/turf/here = centre()
	for (var/datum/craft/C in crafts)
		if (C == src || !C.centre() || !C.sights(src))
			continue
		var/what = C.knows(src) ? "The [name]" : "An unknown ship"
		C.crew_message(SPAN_NOTICE("<b>[what], [get_dist(C.centre(), here)] tile\s [submarine_bearing(C.centre(), here)], [struck ? "strikes her colours" : "hoists her colours again"].</b>"))
	crew_message(SPAN_DANGER(struck ? "<b>[who ? who : "Her crew"] strike[who ? "s" : ""] the [name]'s colours.</b> She yields: she lies stopped, her guns are silent and her lines cannot be cut." : "<b>[who ? who : "Her crew"] hoist[who ? "s" : ""] the [name]'s colours again.</b>"))
	return TRUE

// Why this ship's guns will not fire, or null.
/// Returns a message when the craft holding gun has struck her colours and the guns are silent, or null.
/proc/craft_guns_refusal(atom/gun)
	var/datum/craft/C = craft_at(get_turf(gun))
	if (C && C.struck)
		return "The [C.name] has struck her colours: her guns are silent."
	return null

// Why her crew cannot let the lines go, or null.
/// Returns a refusal message if a struck craft's crew try to cut lines, or null.
/datum/craft/proc/struck_grapple_refusal()
	return struck ? "The [name] has struck her colours: her crew cannot cut or cast off the lines." : null

// ---- Prizes ----

// TRUE when one of her crew stands free aboard: alive, awake and not bound.
/// Returns TRUE when a conscious, free registered crew member is aboard.
/datum/craft/proc/crew_aboard_free()
	if (!register || !body)
		return FALSE
	for (var/mob/living/human/M in body.aboard())
		if (M.stat == CONSCIOUS && !M.restrained() && register.is_crew(M))
			return TRUE
	return FALSE

// Why H cannot take her as a prize, or null.
/// Returns the reason H cannot take this craft as a prize, or null when they can.
/datum/craft/proc/prize_refusal(mob/living/human/H)
	if (!register || !register.party)
		return "she is not registered to anyone: register her in the papers instead"
	if (register.is_crew(H))
		return "she is already yours"
	if (!party_train_party_of(H))
		return "you have no one to enter her papers for"
	if (!register.owners_online())
		return "none of her owners are in the world to answer for her"
	if (!struck && crew_aboard_free())
		return "her crew still hold her and she has not struck"
	return null

// The papers pass to H's party with H as captain.
/// Has H take the craft as a prize and enter her papers. Returns TRUE on success.
/datum/craft/proc/take_prize(mob/living/human/H)
	if (prize_refusal(H))
		return FALSE
	var/old = party_train_party_name(register.party)
	// Unlicensed, it is piracy (sea_names.dm).
	sea_piracy_act(H, src, null, "took as a prize")
	register.give_up()
	if (!register.claim(H))
		return FALSE
	struck = FALSE
	colours = ""
	log_game("[key_name(H)] took the [name] ([old]) as a prize for [register.party].")
	crew_message(SPAN_DANGER("<b>[H] takes the [name] as a prize.</b> Her papers are made out to [party_train_party_name(register.party)]."))
	return TRUE

// Extra orders at a hull's tiller.
/// Returns the colours and prize options H sees in the helm menu.
/datum/craft/proc/prize_helm_options(mob/living/human/H)
	. = list()
	if (!register || !register.party || register.is_crew(H))
		. += list("Hoist colours", struck ? "Hoist her colours again" : "Strike her colours")
	else
		. += "Take her as a prize"

// Handles a tiller order. Returns TRUE when it was handled or refused.
/// Handles a colours or prize choice from the helm menu. Returns TRUE when handled.
/datum/craft/proc/prize_helm_action(mob/living/human/H, atom/at, choice)
	if (struck && (choice in list("Make for a berth", "Full ahead", "Half ahead", "Slow ahead", "Head north", "Head east", "Head south", "Head west", "Weigh anchor", "Leave these waters", "Sail over the horizon", "Set out on a voyage", "Grapple a ship")))
		to_chat(H, SPAN_WARNING("The [name] has struck her colours and lies stopped. Hoist them again first."))
		return TRUE
	if (!(choice in prize_helm_options(H)))
		return FALSE
	switch (choice)
		if ("Hoist colours")
			if (struck)
				to_chat(H, SPAN_WARNING("Her colours are struck. Hoist them again first."))
				return TRUE
			var/list/flags = colours_choices(H)
			var/pick = WWinput(H, "What does she fly at the masthead? Ships in sight read it.", name, "Cancel", flags + list("Cancel"))
			if (isnull(flags[pick]) || QDELETED(src) || QDELETED(at) || !within_reach(H, at))
				return TRUE
			set_colours(flags[pick], H)
			return TRUE
		if ("Strike her colours")
			if (WWinput(H, "Strike her colours and yield? She stops, her guns fall silent and her lines cannot be cut until you hoist them again.", name, "No", list("Yes", "No")) != "Yes" || QDELETED(src) || !within_reach(H, at))
				return TRUE
			if (strike_colours(TRUE, H))
				log_game("[key_name(H)] struck the colours of the [name].")
			return TRUE
		if ("Hoist her colours again")
			if (!strike_colours(FALSE, H))
				to_chat(H, SPAN_WARNING("She cannot fight on: [last_refusal]."))
			return TRUE
		if ("Take her as a prize")
			var/why = prize_refusal(H)
			if (why)
				to_chat(H, SPAN_WARNING("You cannot take her: [why]."))
				return TRUE
			var/wait = struck ? PRIZE_STRUCK_TIME : PRIZE_HOLD_TIME
			crew_message(SPAN_DANGER("<b>[H] is making out the [name]'s papers as a prize!</b>"))
			to_chat(H, SPAN_NOTICE("You start writing her papers over to your own. Hold the [at.name] [wait >= 600 ? "two minutes" : "a few moments"]."))
			if (!do_after(H, wait, at) || QDELETED(src) || QDELETED(at))
				return TRUE
			if (!take_prize(H))
				to_chat(H, SPAN_WARNING("You cannot take her: [prize_refusal(H) || "her papers would not change hands"]."))
			return TRUE
	return FALSE

#undef PRIZE_STRUCK_TIME
#undef PRIZE_HOLD_TIME
