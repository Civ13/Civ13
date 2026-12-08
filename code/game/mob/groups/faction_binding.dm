// Binding effects in a court's territory (binding law plan PR 5;
// docs/faction-justice.md). Only where the court binds (justice_courts_at()).
//
// - Exile (1-7 days): the account cannot claim a bed there, its bed there
//   gives no province stake, faction doors refuse it, and it cannot build or
//   trade there. Entering gives a warning to leave within a minute; still
//   inside after that, the exile counts as an outlaw there until they leave.
//   No invisible walls.
// - Outlawry: the outlaw cannot sue before that court, and the court may post
//   a bounty from coin in hand (player money only), paid to whoever brings the
//   outlaw in alive and restrained to the court's gavel block.
// - Brand and court mark: a court that knows iron smithing brands a present
//   convict with a heated branding iron. The brand stays on that body; the
//   account carries a court mark for 14 days, seen by the court's members
//   and citizens only.
// - Fines unpaid JUSTICE_FINE_DAYS after they were set become a warrant.
// - Era: fines need the judge to know metal coinage (bronze working); brands
//   need iron smithing; written summonses need papermaking.
//
// Never removing a player from the game: exile and outlawry cover one court's
// territory, never a whole land; Gaia's new-player spawns are never territory.
//
// State, in the court's record: "exiles" (faction_justice.dm), "marks" =
// list(account -> list(name, charge, until)), "bounties" = list(account ->
// list(name, silver, posted by)), "fine_due" = list(account -> realtime set).

#define JUSTICE_MARK_DAYS 14
#define JUSTICE_FINE_DAYS 3
#define JUSTICE_EXILE_GRACE 1 // minutes of play inside before an exile counts as an outlaw there

/mob/living/human
	var/justice_brand = null // saved: the court that branded this body
	var/tmp/justice_exile_court = null // the court whose land the exile was last warned to leave
	var/tmp/justice_exile_minutes = 0

/obj/map_metadata/proc/justice_binding_normalize(list/R)
	for (var/key in list("marks", "bounties", "fine_due"))
		if (!islist(R[key]))
			R[key] = list()
	var/list/M = R["marks"]
	for (var/account in M.Copy())
		var/list/row = M[account]
		if (!islist(row) || row.len != 3 || !isnum(row[3]) || row[3] <= recruitment_now())
			M -= account
	var/list/B = R["bounties"]
	for (var/account in B.Copy())
		var/list/row = B[account]
		if (!islist(row) || row.len != 3 || !isnum(row[2]) || row[2] <= 0 || !islist(R["outlaws"][account]))
			B -= account
	var/list/D = R["fine_due"]
	for (var/account in D.Copy())
		if (!isnum(D[account]) || !islist(R["fines"][account]))
			D -= account

// --- Who is barred where -----------------------------------------------------------------

/// Returns TRUE when the timestamp at index in row has not yet passed.
/proc/justice_row_live(list/row, index)
	return islist(row) && isnum(row[index]) && row[index] > recruitment_now()

// The court that exiled account and binds at T, or null.
/// Returns the court that has account exiled from the land at T, or null.
/proc/justice_exiled_at(account, turf/T)
	if (!map || !account || !T)
		return null
	for (var/court in justice_courts_at(T))
		for (var/exiler in list(court) + justice_extradition_partners(court)) // treaty partners honour exiles (faction_death.dm)
			var/list/R = map.justice_record(exiler)
			if (justice_row_live(R["exiles"][account], 3) && !justice_paused(exiler, account)) // appeals: faction_appeals.dm
				return exiler
	return null

// The court whose outlaw account is at T (an exile overstaying counts), or null.
/// Returns the court that has declared H an outlaw at T, or null.
/proc/justice_outlaw_at(mob/living/human/H, turf/T)
	var/account = faction_roster_account(H)
	if (!account)
		return null
	for (var/court in justice_courts_at(T))
		if (justice_paused(court, account))
			continue
		var/list/R = map.justice_record(court)
		if (islist(R["outlaws"][account]))
			return court
		if (H.justice_exile_court == court && H.justice_exile_minutes > JUSTICE_EXILE_GRACE)
			return court
	return null

// Faction doors (key_door.dm): an exile is refused at the doors of the court
// that exiled them, papers or not.
/// Returns TRUE when the court of faction refuses H entry through its doors.
/proc/justice_door_refuses(mob/living/human/H, faction)
	var/account = faction_roster_account(H)
	if (!account || !map)
		return FALSE
	for (var/exiler in list(faction) + justice_extradition_partners(faction))
		var/list/R = map.justice_record(exiler)
		if (justice_row_live(R["exiles"][account], 3) && !justice_paused(exiler, account))
			return TRUE
	return FALSE

// Building, stalls (faction_permits.dm), beds (bed_return.dm) and province stake.
/// Returns a refusal message when H is exiled from the land at T, or null.
/proc/justice_exile_refusal(mob/living/human/H, turf/T)
	var/account = faction_roster_account(H)
	var/court = justice_exiled_at(account, T)
	return court ? "you are exiled from the land of [justice_court_name(court)]" : null

// --- The minute tick: exiles inside, overdue fines ---------------------------------------------

// Called once a minute from justice_custody_tick().
/// Periodic update of court sentences such as exile and outlawry.
/proc/justice_binding_tick()
	if (!map)
		return
	justice_signal_tick() // faction_witness.dm
	justice_ledger_tick() // faction_death.dm
	justice_magic_tick() // faction_magic_law.dm
	var/list/exiled = list()
	var/list/S = map.justice_state()
	for (var/court in S)
		var/list/R = map.justice_record(court)
		for (var/account in R["exiles"])
			if (justice_row_live(R["exiles"][account], 3))
				exiled[account] = TRUE
		map.justice_fines_overdue(court)
	if (!exiled.len)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (!H.client || H.stat == DEAD)
			continue
		var/account = faction_roster_account(H)
		if (!account || !exiled[account])
			continue
		var/court = justice_exiled_at(account, get_turf(H))
		if (!court)
			if (H.justice_exile_court)
				to_chat(H, SPAN_NOTICE("You have left the land of [justice_court_name(H.justice_exile_court)]."))
			H.justice_exile_court = null
			H.justice_exile_minutes = 0
			continue
		if (H.justice_exile_court != court)
			H.justice_exile_court = court
			H.justice_exile_minutes = 0
			to_chat(H, SPAN_DANGER("You are exiled from the land of [justice_court_name(court)]. Leave within a minute, or you count as an outlaw here until you do."))
			continue
		H.justice_exile_minutes++
		if (H.justice_exile_minutes == JUSTICE_EXILE_GRACE + 1)
			to_chat(H, SPAN_DANGER("You stayed on the land of [justice_court_name(court)] in exile: you count as an outlaw here until you leave."))
			map.justice_log(court, "[H.real_name] stayed on its land in exile and counts as an outlaw there.")

/obj/map_metadata/proc/justice_fines_overdue(court)
	var/list/R = justice_record(court)
	var/list/D = R["fine_due"]
	for (var/account in R["fines"])
		if (!isnum(D[account]))
			D[account] = recruitment_now()
		else if (D[account] < recruitment_now() - JUSTICE_FINE_DAYS * 864000 && !islist(R["warrants"][account]))
			var/list/row = R["fines"][account]
			justice_warrant(court, account, row[1], "an unpaid fine of [row[2]] silver", "the court")
			D[account] = recruitment_now() // one warrant per period
	for (var/account in D.Copy())
		if (!islist(R["fines"][account]))
			D -= account

// --- Outlaws and bounties -------------------------------------------------------------------

/// Lets this human post a bounty on one of faction's outlaws.
/mob/living/human/proc/justice_post_bounty(faction)
	var/list/R = map.justice_record(faction)
	var/list/options = list()
	for (var/account in R["outlaws"])
		options[R["outlaws"][account][1]] = account
	if (!options.len)
		to_chat(src, SPAN_NOTICE("[faction] has no outlaws."))
		return
	var/obj/item/stack/money/M = get_active_hand()
	if (!istype(M) || !M.is_metal_coin() || M.amount < 1)
		to_chat(src, SPAN_NOTICE("Hold the coins for the bounty in your hand. Bounties are paid in players' own money."))
		return
	var/pick = WWinput(src, "A bounty on which outlaw, of the coins in your hand? It is paid to whoever brings them in alive.", "Bounty", "Cancel", options + "Cancel")
	if (!(pick in options) || get_active_hand() != M || !justice_can_judge(faction, src, "criminal"))
		return
	var/account = options[pick]
	var/worth = round(M.amount * M.value, 0.1)
	drop_from_inventory(M)
	qdel(M)
	var/list/row = R["bounties"][account]
	if (islist(row))
		row[2] += worth
	else
		R["bounties"][account] = list(pick, worth, real_name)
	map.justice_log(faction, "[real_name] posted a bounty of [weighed_silver_text(worth)] on [pick], to be paid when brought in alive.")
	map.office_announce(faction, "[faction] offers [weighed_silver_text(worth)] for [pick], brought in alive.")
	if (research_node_known(src, "papermaking"))
		put_in_hands(justice_paper(get_turf(src), "bounty: [pick]", "<center><b>REWARD</b><hr>by order of [html_encode(faction)]</center><br>[weighed_silver_text(worth)] to whoever brings [html_encode(pick)], an outlaw, alive before the court of [html_encode(faction)].<br><br>[faction_seal_date(recruitment_now())]."))

// Court Summons > Claim a bounty: beside a gavel block with the restrained
// outlaw beside you.
/// Lets this human claim a bounty by bringing an outlaw to the court's gavel block.
/mob/living/human/proc/justice_claim_bounty()
	var/obj/item/weapon/gavelblock/G = justice_court_near(src)
	if (!G)
		to_chat(src, SPAN_WARNING("Bring the outlaw to the court's gavel block."))
		return
	for (var/mob/living/human/M in range(1, src))
		if (storey_out_of_reach(src, M))
			continue
		if (M == src || M.stat == DEAD || !(M.handcuffed || M.legcuffed))
			continue
		var/account = faction_roster_account(M)
		for (var/court in justice_courts_at(get_turf(G)))
			var/list/R = map.justice_record(court)
			var/list/row = R["bounties"][account]
			if (!islist(row) || !islist(R["outlaws"][account]) || justice_paused(court, account))
				continue
			R["bounties"] -= account
			var/paid = company_pay_coins(get_turf(src), row[2])
			justice_custody_start(M, court, "holding", 30, real_name)
			map.justice_log(court, "[real_name] brought in [M.real_name] alive and was paid the bounty of [paid] silver.")
			visible_message(SPAN_NOTICE("[src] brings [M] before the court of [justice_court_name(court)] and claims the bounty."))
			log_game("[key_name(src)] claimed a [paid] silver bounty on [key_name(M)] from [court].")
			return
	to_chat(src, SPAN_NOTICE("Stand beside a restrained outlaw with a bounty on them."))

// --- Brands and court marks ---------------------------------------------------------------------

/obj/item/weapon/branding_iron
	name = "branding iron"
	desc = "A long iron rod with a glyph at its end. Heat it in a fire, a torch or a flame before use."
	icon = 'icons/obj/branding_iron.dmi'
	icon_state = "branding_iron"
	item_state = "rods"
	force = 6
	throwforce = 5
	w_class = ITEM_SIZE_NORMAL
	flags = CONDUCT
	attack_verb = list("struck", "jabbed", "prodded")
	var/tmp/hot_until = 0

/obj/item/weapon/branding_iron/proc/is_branding_hot()
	return world.time < hot_until

/obj/item/weapon/branding_iron/proc/heat(mob/user)
	hot_until = world.time + 3 MINUTES
	icon_state = "branding_iron_hot"
	if (user)
		to_chat(user, SPAN_NOTICE("You heat \the [src] until its head glows."))
	addtimer(CALLBACK(src, PROC_REF(cool)), 3 MINUTES + 1)

/obj/item/weapon/branding_iron/proc/cool()
	if (!QDELETED(src) && !is_branding_hot())
		icon_state = "branding_iron"

/obj/item/weapon/branding_iron/attackby(obj/item/W, mob/user)
	var/obj/item/flashlight/F = W
	var/obj/item/weapon/flame/L = W
	if ((istype(F) && F.on) || (istype(L) && L.lit) || is_hot(W))
		heat(user)
		return
	return ..()

/obj/item/weapon/branding_iron/afterattack(atom/target, mob/user, proximity)
	var/obj/structure/oven/O = target
	if (proximity && istype(O) && O.on && O.open_flame)
		heat(user)
		return
	return ..()

/obj/item/weapon/branding_iron/examine(mob/user)
	. = ..()
	if (is_branding_hot())
		to_chat(user, SPAN_WARNING("Its head glows hot."))

// Brands A for court. Returns TRUE when done.
/// Brands A with court's mark using the hot branding iron in hand. Returns TRUE when it worked.
/mob/living/human/proc/justice_apply_brand(court, mob/living/human/A)
	var/obj/item/weapon/branding_iron/I = get_active_hand()
	if (!istype(I) || !I.is_branding_hot() || !istype(A))
		return FALSE
	A.justice_brand = court
	A.update_body()
	A.apply_damage(5, BURN, "head")
	A.emote("scream")
	visible_message(SPAN_DANGER("[src] presses \the [I] to [A]'s face. It hisses."))
	return TRUE

/obj/map_metadata/proc/justice_mark(court, account, name, charge)
	var/list/R = justice_record(court)
	R["marks"][account] = list(name, charge, recruitment_now() + JUSTICE_MARK_DAYS * 864000)

// Lines only a court's members and citizens see (faction_justice.dm examine).
/// Returns the list of justice marks (such as brands) on H that viewer can see.
/proc/justice_mark_lines(mob/living/human/H, mob/living/human/viewer)
	. = list()
	if (!map || !istype(H) || !istype(viewer))
		return
	var/account = faction_roster_account(H)
	if (account)
		var/list/S = map.justice_state()
		for (var/court in S)
			var/list/R = map.justice_record(court)
			if (!justice_row_live(R["marks"][account], 3) || justice_paused(court, account))
				continue
			if (viewer.civilization == court || papers_admit(viewer, court, PAPERS_ADMIT_CITIZENS))
				. += "[H.real_name] bears the court mark of [justice_court_name(court)] for [R["marks"][account][2]]."
	if (H.justice_brand)
		. += "[H.real_name] has a brand scarred into one cheek."
	. += justice_known_lines(H, viewer) // faction_death.dm

#undef JUSTICE_MARK_DAYS
#undef JUSTICE_FINE_DAYS
#undef JUSTICE_EXILE_GRACE
