// Lawful custody (binding law plan PR 2; docs/faction-justice.md).
//
// The built-in cell timer is gone: factions build and guard their own jails
// with ordinary doors, locks, bars and restraints. What the law adds is when
// holding someone is lawful.
// - Holding: someone with a live warrant from a court that binds where they
//   stand may be taken into custody by that court's members for up to
//   CUSTODY_HOLD_MINUTES of their play time, to await a hearing.
// - Custody sentence: a judge at a trial sentences the accused, who is
//   present, to at most CUSTODY_RULING_MAX minutes of play time.
// - Every court together: at most CUSTODY_DAY_MAX minutes per account per real
//   day. Only time the prisoner is playing counts (accolades_tick() counts
//   one minute of play each minute), so logging off does not run it down, and
//   dying or logging off never adds to it.
// - After the term, examining the prisoner says the holding is over. Keeping
//   them past it is unlawful detention under every court's law: staff are told
//   when they stay restrained CUSTODY_OVERSTAY_MINUTES of play past the term,
//   or when the prisoner demands release that long after it ends.
// - Custody ends with the body: the next character starts free.
//
// The custody itself is on the character (saved with the body), counted from
// human_mob_list once a minute. The daily
// tally is per account in map.faction_recruitment["justice_custody_day"]:
//   account -> list(real day number, minutes)

#define CUSTODY_HOLD_MINUTES 30
#define CUSTODY_RULING_MAX 30
#define CUSTODY_DAY_MAX 60
#define CUSTODY_OVERSTAY_MINUTES 10

/mob/living/human
	var/justice_custody_court = null // saved: the court holding this character
	var/justice_custody_kind = null  // saved: "holding" or "sentence"
	var/justice_custody_left = 0     // saved: minutes of play time left
	var/justice_custody_over = -1    // saved: minutes of play since the term ended, -1 when none ended
	var/tmp/justice_custody_pinged = FALSE

/// Returns the current day number used for custody records.
/proc/justice_custody_today()
	return round(world.realtime / 864000)

/obj/map_metadata/proc/justice_custody_days()
	var/list/S = recruitment_state()
	if (!islist(S["justice_custody_day"]))
		S["justice_custody_day"] = list()
	return S["justice_custody_day"]

// Minutes of custody this account may still be given today, across every court.
/obj/map_metadata/proc/justice_custody_room(account)
	var/list/D = justice_custody_days()
	var/list/row = D[account]
	if (!islist(row) || row.len != 2 || row[1] != justice_custody_today() || !isnum(row[2]))
		return CUSTODY_DAY_MAX
	return max(0, CUSTODY_DAY_MAX - row[2])

/obj/map_metadata/proc/justice_custody_spend(account, minutes)
	var/list/D = justice_custody_days()
	var/list/row = D[account]
	var/today = justice_custody_today()
	if (!islist(row) || row.len != 2 || row[1] != today || !isnum(row[2]))
		row = list(today, 0)
		D[account] = row
	row[2] += minutes
	// Old days carry nothing.
	for (var/other in D.Copy())
		var/list/R = D[other]
		if (!islist(R) || R.len != 2 || R[1] != today)
			D -= other

// Starts custody of H for this court. Returns the minutes given, 0 when none
// may be given (already held, or the day's custody is spent).
/// Places H in custody of court for the given minutes, as holding or sentence. Returns the minutes set, or 0 on failure.
/proc/justice_custody_start(mob/living/human/H, court, kind, minutes, by)
	if (!map || !istype(H) || H.stat == DEAD || !istext(court) || !(kind in list("holding", "sentence")) || H.justice_custody_left > 0)
		return 0
	var/account = faction_roster_account(H)
	if (!account)
		return 0
	var/cap = kind == "holding" ? CUSTODY_HOLD_MINUTES : CUSTODY_RULING_MAX
	minutes = min(round(minutes), cap, map.justice_custody_room(account))
	if (minutes <= 0)
		return 0
	map.justice_custody_spend(account, minutes)
	H.justice_custody_court = court
	H.justice_custody_kind = kind
	H.justice_custody_left = minutes
	H.justice_custody_over = -1
	H.justice_custody_pinged = FALSE
	map.justice_log(court, "[by] took [H.real_name] into [kind == "holding" ? "holding" : "custody"] for [minutes] minutes of play.")
	log_game("[by] took [key_name(H)] into [kind] for [court], [minutes] minutes.")
	to_chat(H, SPAN_WARNING("You are lawfully held by the court of [justice_court_name(court)] for [minutes] minutes of play. Only time you are playing counts."))
	return minutes

/// Releases H from custody, noting who did it. Returns TRUE when they were held.
/proc/justice_custody_release(mob/living/human/H, by)
	if (!istype(H) || H.justice_custody_left <= 0)
		return FALSE
	var/court = H.justice_custody_court
	H.justice_custody_left = 0
	H.justice_custody_over = 0
	if (map && court)
		map.justice_log(court, "[by] released [H.real_name] from custody.")
	to_chat(H, SPAN_NOTICE("Your custody is over. Holding you any longer is unlawful."))
	return TRUE

// One minute of play for everyone in or just out of custody (accolades_tick()).
/// Periodic update that counts down custody time for held humans.
/proc/justice_custody_tick()
	justice_binding_tick() // faction_binding.dm
	for (var/mob/living/human/H in human_mob_list)
		if (H.justice_custody_left <= 0 && H.justice_custody_over < 0)
			continue
		if (QDELETED(H))
			continue
		if (H.stat == DEAD)
			H.justice_custody_left = 0 // custody ends with the body
			H.justice_custody_over = -1
			continue
		if (!H.client)
			continue
		if (H.justice_custody_left > 0)
			taboo_custody_check(H) // taboo_law.dm: fleeing a served sentence
			H.justice_custody_left--
			if (H.justice_custody_left <= 0)
				H.justice_custody_over = 0
				if (map && H.justice_custody_court)
					map.justice_log(H.justice_custody_court, "[H.real_name] served their [H.justice_custody_kind == "holding" ? "holding" : "custody"].")
				to_chat(H, SPAN_NOTICE("Your lawful custody is over. Holding you any longer is unlawful detention."))
			continue
		H.justice_custody_over++
		if (H.justice_custody_over >= CUSTODY_OVERSTAY_MINUTES && !H.justice_custody_pinged && (H.handcuffed || H.legcuffed))
			justice_custody_overstay(H, "is still restrained")
		if (H.justice_custody_over >= CUSTODY_OVERSTAY_MINUTES * 3)
			H.justice_custody_over = -1

/// Alerts admins that H why long after their custody ended.
/proc/justice_custody_overstay(mob/living/human/H, why)
	H.justice_custody_pinged = TRUE
	var/court = H.justice_custody_court
	message_admins("[key_name_admin(H)] [why] [H.justice_custody_over] minutes after their custody by [html_encode(justice_court_name(court))] ended: possible unlawful detention.")
	log_game("[key_name(H)] [why] [H.justice_custody_over] minutes after custody by [court] ended.")

/// Verb to declare that your lawful custody is over.
/mob/living/human/verb/demand_release()
	set name = "Demand Release"
	set category = "IC"
	set desc = "Say your lawful custody is over."
	if (stat != CONSCIOUS && stat != UNCONSCIOUS)
		return
	if (justice_custody_left > 0)
		to_chat(src, SPAN_NOTICE("You are lawfully held for [justice_custody_left] more minutes of play."))
		return
	if (justice_custody_over < 0)
		to_chat(src, SPAN_NOTICE("No court holds you."))
		return
	visible_message(SPAN_WARNING("[src] demands to be released: the court's term is over."))
	if (justice_custody_over >= CUSTODY_OVERSTAY_MINUTES && !justice_custody_pinged)
		justice_custody_overstay(src, "demands release")
	else
		to_chat(src, SPAN_NOTICE("Staff will be told if you are still held [CUSTODY_OVERSTAY_MINUTES] minutes of play after your term ended."))

/// Returns the examine line saying H is held by a court, or null.
/proc/justice_custody_examine_line(mob/living/human/H)
	if (!istype(H))
		return null
	if (H.justice_custody_left > 0)
		return "[H.real_name] is lawfully held by the court of [justice_court_name(H.justice_custody_court)] for [H.justice_custody_left] more minutes."
	if (H.justice_custody_over >= 0)
		return "[H.real_name]'s custody by the court of [justice_court_name(H.justice_custody_court)] is over."
	return null

// Faction Justice > Take into custody: a restrained person beside you with a
// live warrant from your court, where your court binds.
/// Lets this human take a nearby restrained person into custody for faction.
/mob/living/human/proc/justice_take_into_custody(faction)
	var/list/people = list()
	for (var/mob/living/human/M in range(1, src))
		if (storey_out_of_reach(src, M))
			continue
		if (M == src || M.stat == DEAD || !(M.handcuffed || M.legcuffed))
			continue
		var/account = faction_roster_account(M)
		if (account && (justice_warrant_honoured(faction, account) || justice_outlaw_at(M, get_turf(M)) == faction)) // outlaws and overstaying exiles: faction_binding.dm
			people[M.real_name] = M
	if (!people.len)
		to_chat(src, SPAN_NOTICE("Restrain someone your court has a warrant for, or its outlaw on its land, and stand beside them."))
		return
	var/pick = WWinput(src, "Take whom into holding to await a hearing? At most [CUSTODY_HOLD_MINUTES] minutes of their play.", "Custody", "Cancel", people + "Cancel")
	if (!(pick in people))
		return
	var/mob/living/human/M = people[pick]
	if (QDELETED(M) || !within_reach(src, M) || civilization != faction || !(M.handcuffed || M.legcuffed))
		return
	if (!justice_binds(faction, get_turf(M)))
		to_chat(src, SPAN_WARNING("The court of [faction] does not bind here. Bring [M] onto its land first."))
		return
	if (M.justice_custody_left > 0)
		to_chat(src, SPAN_NOTICE("[M] is already held."))
		return
	var/given = justice_custody_start(M, faction, "holding", CUSTODY_HOLD_MINUTES, real_name)
	if (!given)
		to_chat(src, SPAN_WARNING("[M] has been held as long as the law allows today."))
		return
	visible_message(SPAN_NOTICE("[src] takes [M] into the custody of [faction] to await a hearing."))

#undef CUSTODY_HOLD_MINUTES
#undef CUSTODY_RULING_MAX
#undef CUSTODY_DAY_MAX
#undef CUSTODY_OVERSTAY_MINUTES
