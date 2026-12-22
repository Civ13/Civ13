// ============================================================
// The harbour office (docs/craft-core.md): contracts of the open sea
// ------------------------------------------------------------
// On the home island of an open-sea world stands a harbour office board. It
// offers the contracts (craft/contract.dm) the world itself has for crews:
//
//  - A survey: sail to a named island and anchor off it, then report back.
//    The office pays, and puts the island on every ship's chart for good.
//  - Salvage: bring one crate out of a named wreck back to the board. The
//    office keeps the crate as proof; what was in it is the crew's.
//
// The board is the poster, so the rewards are made when a contract is
// offered and lie in its record like any other. Nothing is a timer that has
// to outlast a save: the board fills its free places when somebody reads it.
// ============================================================

#define SEA_OFFICE_OFFERS 4
#define SEA_OFFICE_REFILL 6000
#define SEA_OFFICE_REACH 2

/obj/structure/sea_office
	name = "harbour office board"
	desc = "The board of the harbour office. It lists the surveys and salvage the office pays crews for."
	icon = 'icons/obj/structures.dmi'
	icon_state = "nboard05"
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/tmp/next_fill = 0
	var/tmp/last_refusal = ""

/obj/structure/sea_office/ex_act(severity)
	return

/obj/structure/sea_office/Destroy()
	for (var/obj/craft_contract/C in contents)
		qdel(C)
	return ..()

// The office board of this open-sea world, or null.
/// Returns the harbour office in the home waters, or null.
/proc/sea_office()
	if (!open_sea_world())
		return null
	var/turf/middle = sea_cell_centre(sea_home_cell())
	if (!middle)
		return null
	for (var/turf/T in range(6, middle))
		var/obj/structure/sea_office/O = locate(/obj/structure/sea_office) in T // any storey: there is one board on the island
		if (O && !QDELETED(O))
			return O
	return null

// Stands the board on the home island when it has none. Returns the board.
/// Returns the harbour office, placing one near the home waters centre if missing.
/proc/sea_office_place()
	var/obj/structure/sea_office/O = sea_office()
	if (O)
		return O
	var/turf/middle = sea_cell_centre(sea_home_cell())
	if (!middle)
		return null
	var/list/tries = list(locate(middle.x + 3, middle.y + 3, middle.z))
	for (var/turf/T in range(5, middle))
		tries += T
	for (var/turf/T in tries)
		if (!T || T.density || istype(T, /turf/floor/beach/water))
			continue
		if (get_dist(T, middle) <= 1)
			continue
		var/blocked = FALSE
		for (var/atom/movable/M in storey_contents_at(T, 0))
			if (M.density)
				blocked = TRUE
				break
		if (!blocked)
			return new /obj/structure/sea_office(T)
	return null

// ---------------------------------------------------------------- contracts

/obj/craft_contract/sea
	poster_name = "the harbour office"
	var/site_id = ""
	var/site_name = ""
	var/done = 0

/// Returns the open sea site this contract concerns.
/obj/craft_contract/sea/proc/site()
	return open_sea_site(site_id)

/// Returns the short text describing the job's site.
/obj/craft_contract/sea/proc/job_text()
	return "A job at [site_name]."

/obj/craft_contract/sea/describe(turf/from)
	. = "[job_text()] Reward: [reward_text()]."
	if (state == CONTRACT_TAKEN)
		. += " Taken by the [taker_craft] ([taker_name])[done ? ", done and waiting to be reported" : ""]."

/// Captures the displayed terms and exact sea site for a pending contract choice.
/obj/craft_contract/sea/proc/menu_terms()
	var/datum/chart_site/sea/S = site()
	return json_encode(list(contract_id, site_id, S ? REF(S) : null, S?.x, S?.y, state, taker_party, describe(null)))

/obj/craft_contract/sea/take_refusal(mob/living/human/H, datum/craft/C)
	. = ..()
	if (!. && !site())
		return "[site_name] is no longer on the chart"

/obj/craft_contract/sea/survey
	name = "survey contract"
	kind = "survey"

/obj/craft_contract/sea/survey/job_text()
	return "Survey [site_name]: anchor off it, then report here."

/obj/craft_contract/sea/salvage
	name = "salvage contract"
	kind = "salvage"

/obj/craft_contract/sea/salvage/job_text()
	return "Salvage from [site_name]: bring one of her crates to this board."

// A crate out of a wreck remembers which.
/obj/structure/closet/crate
	var/salvage_of = ""

/obj/structure/closet/crate/examine(mob/user)
	. = ..()
	if (length(salvage_of))
		var/datum/chart_site/sea/S = open_sea_site(salvage_of)
		if (S)
			to_chat(user, SPAN_NOTICE("It is branded as cargo of [S.name]."))

// ---------------------------------------------------------------- the board

/// Returns the contracts held by this office, optionally filtered by state and taker party.
/obj/structure/sea_office/proc/contracts(with_state = null, party = null)
	. = list()
	for (var/obj/craft_contract/sea/C in contents)
		if (!isnull(with_state) && C.state != with_state)
			continue
		if (party && C.taker_party != party)
			continue
		. += C

/// Returns the contract for the given site id, or null.
/obj/structure/sea_office/proc/contract_for(site_id)
	for (var/obj/craft_contract/sea/C in contents)
		if (C.site_id == site_id)
			return C
	return null

// Offers one contract for a site. Returns it, or null when the site has one.
/// Posts a contract for sea site S on the board. Returns the contract or null.
/obj/structure/sea_office/proc/offer(datum/chart_site/sea/S)
	var/datum/chart/open_sea/chart = open_sea_chart()
	if (!S || !chart || !chart.home || contract_for(S.id))
		return null
	var/far = round(chart_distance(S.x, S.y, chart.home.x, chart.home.y))
	var/obj/craft_contract/sea/C = null
	var/pay = 0
	if (istype(S, /datum/chart_site/sea/wreck))
		C = new /obj/craft_contract/sea/salvage(src)
		pay = 20 + far
	else if (istype(S, /datum/chart_site/sea/island))
		if (S.charted)
			return null
		C = new /obj/craft_contract/sea/survey(src)
		pay = 10 + far
	else
		return null
	C.contract_id = craft_contract_new_id()
	C.site_id = S.id
	C.site_name = S.name
	var/obj/item/stack/money/real/coins = new(C)
	coins.amount = pay
	coins.update_icon()
	return C

// Fills the free places on the board. Returns how many contracts were added.
/// Tops up the office's board when due or when force is set. Returns the number added.
/obj/structure/sea_office/proc/fill(force = FALSE)
	. = 0
	if (!npc_jobs_enabled)
		return
	if (!force && world.time < next_fill)
		return
	var/datum/chart/open_sea/chart = open_sea_chart()
	if (!chart)
		return
	var/list/free = list()
	for (var/datum/chart_site/sea/S in chart.sites)
		if (!contract_for(S.id) && !S.charted)
			free += S
	while (contracts(CONTRACT_OPEN).len < SEA_OFFICE_OFFERS && free.len)
		if (offer(pick_n_take(free)))
			.++
	if (.)
		next_fill = world.time + SEA_OFFICE_REFILL

// The registered ship this character crews that lies in the home waters.
/// Returns a craft in the home waters that H crews, or null.
/proc/sea_office_crew_craft(mob/living/human/H)
	if (!istype(H))
		return null
	for (var/datum/craft/C in crafts)
		if (!C.register || !C.register.party || !C.register.is_crew(H))
			continue
		var/turf/P = C.centre()
		if (P && sea_cell_of(P) == sea_home_cell())
			return C
	return null

/// Returns the board text listing the office's contracts.
/obj/structure/sea_office/proc/board_text(plain = FALSE)
	var/list/all = contracts()
	if (!all.len)
		return "The harbour office has no work on the board just now."
	var/list/lines = list(plain ? "The harbour office pays for:" : "<b>The harbour office pays for:</b>")
	for (var/obj/craft_contract/sea/C in all)
		lines += C.describe(get_turf(src))
	return jointext(lines, plain ? "\n" : "<br>")

// A ship has anchored off a site: her party's survey of it is done.
/// Marks a survey contract done when craft C arrives at site S. Returns TRUE when one was completed.
/proc/sea_office_arrived(datum/craft/C, datum/chart_site/sea/S)
	var/obj/structure/sea_office/O = sea_office()
	if (!O || !C || !S || !C.register || !C.register.party)
		return FALSE
	for (var/obj/craft_contract/sea/survey/V in O.contracts(CONTRACT_TAKEN, C.register.party))
		if (V.site_id == S.id && !V.done)
			V.done = 1
			C.crew_message(SPAN_NOTICE("The survey of [S.name] is done. Report it at the harbour office in the home waters to be paid."))
			return TRUE
	return FALSE

// Pays every finished survey of this character's party. Returns how many.
/// Pays H's party for finished surveys. Returns the number reported.
/obj/structure/sea_office/proc/report(mob/living/human/H)
	. = 0
	var/party = party_train_party_of(H)
	last_refusal = "your party has no finished survey to report"
	if (!party)
		return
	for (var/obj/craft_contract/sea/survey/V in contracts(CONTRACT_TAKEN, party))
		if (!V.done)
			last_refusal = "the [V.taker_craft] has not anchored off [V.site_name] yet"
			continue
		var/datum/chart_site/sea/S = V.site()
		if (S)
			S.charted = 1
		log_game("[key_name(H)] reported the survey of [V.site_name] ([V.reward_text()]).")
		V.pay(H)
		qdel(V)
		.++

/// Finds the first salvage crate due here from the named site.
/obj/structure/sea_office/proc/nearby_salvage(site_id, list/claimed)
	for (var/obj/structure/closet/crate/K in range(SEA_OFFICE_REACH, src))
		if (K.salvage_of == site_id && isturf(K.loc) && (!claimed || !(K in claimed)))
			return K
	return null

// Takes in one crate for each salvage contract of this character's party.
/// Accepts H's party's salvage crates near the office and pays out. Returns the number handed in.
/obj/structure/sea_office/proc/hand_in(mob/living/human/H)
	. = 0
	var/party = party_train_party_of(H)
	last_refusal = "your party has no salvage contract"
	if (!party)
		return
	for (var/obj/craft_contract/sea/salvage/V in contracts(CONTRACT_TAKEN, party))
		var/obj/structure/closet/crate/found = nearby_salvage(V.site_id)
		if (!found)
			last_refusal = "no crate out of [V.site_name] stands within [SEA_OFFICE_REACH] tiles of the board"
			continue
		// What is in her is the crew's: it stays where the crate stood.
		var/turf/T = get_turf(found)
		for (var/atom/movable/A in found)
			A.forceMove(T)
		qdel(found)
		log_game("[key_name(H)] handed in salvage from [V.site_name] ([V.reward_text()]).")
		V.pay(H)
		qdel(V)
		.++

// A crew gives a contract up: it goes back on offer.
/// Lets H's party give up taken contract V, reopening it. Returns TRUE on success.
/obj/structure/sea_office/proc/give_up(mob/living/human/H, obj/craft_contract/sea/V)
	if (!istype(V) || V.loc != src || V.state != CONTRACT_TAKEN || V.taker_party != party_train_party_of(H))
		return FALSE
	V.state = CONTRACT_OPEN
	V.taker_party = ""
	V.taker_name = ""
	V.taker_craft = ""
	V.done = 0
	return TRUE

/// Records the completed surveys or exact salvage crates the office would pay for.
/obj/structure/sea_office/proc/payout_snapshot(party, survey)
	var/list/ready = list()
	var/list/claimed = list()
	if (party)
		for (var/obj/craft_contract/sea/C in contracts(CONTRACT_TAKEN, party))
			if (survey)
				if (istype(C, /obj/craft_contract/sea/survey) && C.done)
					ready += list(list(REF(C), C.menu_terms()))
			else if (istype(C, /obj/craft_contract/sea/salvage))
				var/obj/structure/closet/crate/K = nearby_salvage(C.site_id, claimed)
				if (K)
					claimed += K
					ready += list(list(REF(C), REF(K), C.menu_terms()))
	return json_encode(ready)

/// Selects an exact contract whose office, party and displayed terms still match.
/obj/structure/sea_office/proc/pick_contract(datum/freight_board_menu/menu, message, with_state, party = null)
	var/list/rows = list()
	var/list/terms = list()
	for (var/obj/craft_contract/sea/C in contracts(with_state, party))
		terms[C] = C.menu_terms()
		var/sprite = istype(C, /obj/craft_contract/sea/survey) ? /obj/item/weapon/cartography_map : /obj/structure/closet/crate
		rows += list(picker_option("[length(rows) + 1]. [C.describe(null)]", "", sprite, value = C))
	var/obj/craft_contract/sea/C = pick_option(menu.user, message, "Harbour office", rows)
	if (QDELETED(C) || !menu.current() || C.loc != src || terms[C] != C.menu_terms())
		return null
	return C

/obj/structure/sea_office/examine(mob/user)
	. = ..()
	fill()
	to_chat(user, SPAN_NOTICE(board_text()))

/obj/structure/sea_office/attack_hand(mob/living/human/H)
	if (!istype(H))
		return
	var/datum/freight_board_menu/menu = new(src, H)
	if (!menu.current())
		return
	fill()
	var/party = menu.party
	var/list/rows = list()
	if (length(contracts(CONTRACT_OPEN)))
		rows += list(picker_option("Take a contract", "", src, value = "take"))
	var/survey_payout
	var/salvage_payout
	if (party && length(contracts(CONTRACT_TAKEN, party)))
		rows += list(picker_option("Report a survey", "", /obj/item/weapon/cartography_map, value = "survey"))
		rows += list(picker_option("Hand in salvage", "", /obj/structure/closet/crate, value = "salvage"))
		rows += list(picker_option("Give up a contract", "", src, value = "give_up"))
		survey_payout = payout_snapshot(party, TRUE)
		salvage_payout = payout_snapshot(party, FALSE)
	if (!length(rows))
		to_chat(H, SPAN_NOTICE(replacetext(html_encode(board_text(TRUE)), "\n", "<br>")))
		return
	var/action = pick_option(H, board_text(TRUE), "Harbour office", rows)
	if (!action || !menu.current())
		return
	switch (action)
		if ("take")
			var/datum/craft/crew_craft = sea_office_crew_craft(H)
			var/crew_party = crew_craft?.register?.party
			var/obj/craft_contract/sea/C = pick_contract(menu, "Take which contract? It goes to your ship's party.", CONTRACT_OPEN)
			if (!C || sea_office_crew_craft(H) != crew_craft || crew_craft?.register?.party != crew_party)
				return
			if (!C.take(H, crew_craft))
				to_chat(H, SPAN_WARNING("You cannot take it: [C.last_refusal]."))
				return
			log_game("[key_name(H)] took the [C.kind] contract for [C.site_name] for the [C.taker_craft].")
			visible_message(SPAN_NOTICE("[H] takes the [C.kind] contract for [C.site_name] for the [C.taker_craft]."))
		if ("survey", "salvage")
			var/survey = action == "survey"
			var/payout = survey ? survey_payout : salvage_payout
			if (payout_snapshot(party, survey) != payout)
				to_chat(H, SPAN_NOTICE("The work ready to hand in has changed. Open the harbour office again."))
				return
			var/paid = survey ? report(H) : hand_in(H)
			if (paid)
				var/work = survey ? "reports [paid] survey\s" : "hands in [paid] crate\s of salvage"
				visible_message(SPAN_NOTICE("[H] [work] and is paid by the harbour office."))
			else
				to_chat(H, SPAN_WARNING("Nothing is paid: [last_refusal]."))
		if ("give_up")
			var/obj/craft_contract/sea/C = pick_contract(menu, "Give up which contract? It goes back on the board for any crew.", CONTRACT_TAKEN, party)
			if (C && give_up(H, C))
				to_chat(H, SPAN_NOTICE("The contract goes back on the board."))
