// ============================================================
// Traitor (Station Crew antagonist)
// ------------------------------------------------------------
// A crew member secretly working against the station. Modelled on
// /tg/station's traitor but written for Civ13's antagonist framework
// (code/modules/antagonists): objectives from a station pool, code phrases
// shared by every traitor this round, and an uplink (uplink.dm) hidden in
// the crew Messenger.
//
// A round mode hands traitors out with traitor_pick(); admins can make one
// from the antagonists panel. Heads of Security, Captains and security
// officers are never picked.
// ============================================================

#define TRAITOR_CREW_PER_TRAITOR 6
#define TRAITOR_KILL_OR_STEAL 2

/datum/antagonist/traitor
	name = "Traitor"
	roundend_category = "traitors"
	hud_label = "T"
	incompatible = list(/datum/antagonist/traitor)
	var/datum/uplink/uplink = null

/datum/antagonist/traitor/Destroy()
	if (uplink)
		qdel(uplink)
	uplink = null
	return ..()

/datum/antagonist/traitor/on_gain()
	uplink = new /datum/uplink(src)
	if (!objectives.len)
		forge_objectives()
	antag_memory = traitor_memory_text()
	..()

/// Gives the traitor kill or steal objectives from the station pool and one to stay alive.
/datum/antagonist/traitor/proc/forge_objectives()
	for (var/i in 1 to TRAITOR_KILL_OR_STEAL)
		var/datum/objective/O = prob(50) ? new /datum/objective/assassinate : traitor_steal_objective(src)
		O.owner = owner
		if (istype(O, /datum/objective/assassinate) && !O.find_target())
			qdel(O)
			O = traitor_steal_objective(src)
			O.owner = owner
		add_objective(O, TRUE)
	// With a shift running the traitor must get away on the shuttle (station_shift.dm).
	var/datum/objective/S = station_shift() ? new /datum/objective/escape : new /datum/objective/survive
	S.owner = owner
	add_objective(S, TRUE)

/// Returns the uplink code and the code phrases as notes for the traitor.
/datum/antagonist/traitor/proc/traitor_memory_text()
	var/datum/traitor_codewords/C = traitor_codewords()
	return "Uplink code: [uplink.code]. Send it as a Messenger message on any crew computer to open the uplink there.<br>Code phrases: [english_list(C.phrases)].<br>Code responses: [english_list(C.responses)]."

/datum/antagonist/traitor/greet()
	var/mob/living/L = owner.current
	to_chat(L, SPAN_DANGER("<big>You are a traitor.</big>"))
	to_chat(L, SPAN_DANGER("Someone has paid you to work against this station. Do what they ask without being caught."))
	to_chat(L, SPAN_NOTICE("Your uplink code is <b>[uplink.code]</b>. Send it as a Messenger message on any crew computer and the uplink opens on that computer. You have [uplink.crystals] crystals to spend."))
	var/datum/traitor_codewords/C = traitor_codewords()
	to_chat(L, SPAN_NOTICE("Other agents may be aboard. They know these code phrases: <b>[english_list(C.phrases)]</b>. The answers are: <b>[english_list(C.responses)]</b>."))
	to_chat(L, SPAN_NOTICE("Your notes keep all of this."))

/datum/antagonist/traitor/roundend_report()
	. = ..()
	if (uplink && uplink.bought.len)
		. += "<br>Bought: [english_list(uplink.bought)] ([uplink.spent] crystals)."

/datum/antagonist/traitor/admin_panel_data()
	return uplink ? "Uplink code [uplink.code], [uplink.crystals] crystals left." : ""

// ---------------------------------------------------------------- picking

/// Returns TRUE when M may be picked as a traitor: crew, alive, and not in security or the Captain.
/proc/traitor_candidate(datum/mind/M)
	var/datum/crew_roster/R = crew_roster()
	var/datum/crew_member/C = R?.member(M)
	if (!C || !objective_mind_alive(M) || M.is_antagonist())
		return FALSE
	if (C.department?.id == "security")
		return FALSE
	if (C.head && C.department?.id == "command")
		return FALSE
	return TRUE

/// Returns how many traitors a crew of crew_count gets: one per six, none below four.
/proc/traitor_count_for(crew_count)
	if (crew_count < 4)
		return 0
	return max(1, round(crew_count / TRAITOR_CREW_PER_TRAITOR))

/// Makes up to count crew members traitors (only those with a player on board, when present_only). Returns the traitor roles made.
/proc/traitor_pick(count, present_only = FALSE)
	. = list()
	var/datum/crew_roster/R = crew_roster()
	if (!R || count <= 0)
		return
	var/list/pool = list()
	for (var/datum/crew_member/C in R.members)
		if (traitor_candidate(C.mind) && (!present_only || crew_member_present(C)) && antagonist_roles_wanted(C.mind.current)) // station_threats.dm
			pool += C.mind
	while (count > 0 && pool.len)
		var/datum/mind/M = pick_n_take(pool)
		var/datum/antagonist/traitor/T = M.add_antag_datum(/datum/antagonist/traitor)
		if (T)
			. += T
			count--

// ---------------------------------------------------------------- objectives

// Things worth stealing from a station: the path, how to name it, and an
// access word a badge must carry (for heads' badges), or null.
/proc/traitor_steal_targets()
	var/static/list/targets = null
	if (!targets)
		targets = list(
			list(/obj/item/weapon/id_badge, "the Captain's ID badge", "command_head"),
			list(/obj/item/weapon/id_badge, "the Head of Security's ID badge", "security_head"),
			list(/obj/item/reactor_fuel_element/fuel_salt, "a canister of reactor fuel salt", null),
			list(/obj/item/weapon/melee/stunbaton, "a stun baton", null),
			list(/obj/item/arming_key, "an arming key, the Captain's or the spare in the safe in their office", null),
		)
	return targets

/// TRUE when something the steal list entry names is aboard: a badge issued, an arming key handed out.
/proc/traitor_steal_offered(list/entry)
	if (entry[3])
		return !!traitor_badge_for(entry[3])
	return entry[1] != /obj/item/arming_key || world_arming_keys().len > 0 // arming_key.dm

/// Returns a steal objective for traitor T on something no other objective of theirs names.
/proc/traitor_steal_objective(datum/antagonist/traitor/T)
	var/list/choices = list()
	for (var/list/entry in traitor_steal_targets())
		if (!traitor_steal_offered(entry))
			continue
		var/taken = FALSE
		for (var/datum/objective/steal/S in T.objectives)
			if (S.steal_name == entry[2])
				taken = TRUE
		if (!taken)
			choices += list(entry)
	if (!choices.len)
		for (var/list/entry in traitor_steal_targets())
			if (!entry[3] && traitor_steal_offered(entry))
				choices += list(entry)
	var/list/entry = pick(choices)
	var/datum/objective/steal/station/O = new
	O.access_word = entry[3]
	if (entry[3])
		var/obj/item/weapon/id_badge/B = traitor_badge_for(entry[3])
		O.target_badge = B ? WEAKREF(B) : null
	O.set_item(entry[1], entry[2])
	return O

/// An issued badge (registered to someone, not an agent copy) that carries word, or null.
/proc/traitor_badge_for(word)
	for (var/obj/item/weapon/id_badge/B in world_id_badges())
		if (B.owner && !istype(B, /obj/item/weapon/id_badge/agent) && (word in B.access))
			return B
	return null

// A steal objective that can ask for a badge carrying an access word.
/datum/objective/steal/station
	name = "steal (station)"
	admin_addable = FALSE
	var/access_word = null
	// The very badge to take, when one was issued at the time; copies don't count.
	var/tmp/datum/weakref/target_badge = null

/datum/objective/steal/station/check()
	if (!steal_type)
		return TRUE
	var/obj/item/weapon/id_badge/wanted = target_badge?.resolve()
	for (var/datum/mind/M in get_owners())
		if (!objective_mind_alive(M))
			continue
		if (wanted)
			if (traitor_holds_exact(M.current, wanted))
				return TRUE
		else if (traitor_holds(M.current, steal_type, access_word))
			return TRUE
	return FALSE

/// TRUE when holder carries thing, searching five containers deep.
/proc/traitor_holds_exact(atom/holder, atom/movable/thing, depth = 5)
	if (!holder || !thing)
		return FALSE
	var/atom/A = thing.loc
	for (var/i in 1 to depth + 1)
		if (!A || isturf(A))
			return FALSE
		if (A == holder)
			return TRUE
		A = A.loc
	return FALSE

/// TRUE when holder carries an object of path (a badge with access_word, when given), searching five containers deep.
/proc/traitor_holds(atom/holder, path, access_word, depth = 5)
	if (!holder || depth <= 0)
		return FALSE
	for (var/atom/movable/A in holder.contents)
		if (istype(A, path))
			if (!access_word)
				return TRUE
			var/obj/item/weapon/id_badge/B = A
			if (istype(B) && !istype(B, /obj/item/weapon/id_badge/agent) && (access_word in B.access))
				return TRUE
		if (A.contents.len && traitor_holds(A, path, access_word, depth - 1))
			return TRUE
	return FALSE

// ---------------------------------------------------------------- code phrases

// Phrases and answers every traitor this round knows, so agents can find
// each other in ordinary talk.
/datum/traitor_codewords
	var/list/phrases = list()
	var/list/responses = list()

/datum/traitor_codewords/New()
	..()
	var/list/words = list("orchid", "copper", "lantern", "harbour", "velvet", "comet", "juniper", "anvil", "saffron", "glacier", "raven", "tangerine", "marble", "thistle", "beacon", "cobalt", "pepper", "willow", "falcon", "cinder")
	for (var/i in 1 to 3)
		phrases += pick_n_take(words)
	for (var/i in 1 to 3)
		responses += pick_n_take(words)

/// Returns this round's code phrases, made on first use.
/proc/traitor_codewords()
	var/static/datum/traitor_codewords/codewords = null
	if (!codewords)
		codewords = new
	return codewords

#undef TRAITOR_CREW_PER_TRAITOR
#undef TRAITOR_KILL_OR_STEAL
