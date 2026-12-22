// The Art of the Deal seasons (Val, 2026-12-19): weeks build on each other without
// shutting new players out. A season is four weeks. Cash, gear, shares and rosters
// still reset every week; what carries over is the season table, a capped catch-up
// bonus for trailing companies, heat on the leader, deals left open on Friday, a
// wanted list that lasts one week, and each player's career record (by ckey).

/// Weeks in a season.
#define AOTD_SEASON_WEEKS 4
/// Season record format.
#define AOTD_SEASON_SCHEMA 1
/// Where the season record lives.
#define AOTD_SEASON_FILE "data/aotd/season.json"
/// Most deals carried over from one week to the next.
#define AOTD_CARRIED_DEALS 6

/obj/map_metadata/art_of_the_deal
	/// The season record, loaded when the week starts.
	var/datum/aotd_season/season_record = null
	/// Mission disks made this week, to find the deals still open on Friday.
	var/list/mission_disks = null

/obj/item/weapon/paper/police/warrant
	/// Set on a warrant carried over from last week, so it never carries again.
	var/carried = FALSE

/datum/aotd_season
	/// Season number, from 1.
	var/season = 1
	/// Week of this season being played, 1 to AOTD_SEASON_WEEKS.
	var/week = 1
	/// Company -> season points.
	var/list/standings = null
	/// ckey -> list("name", "reason", "week"): warrants still open at last Friday's close.
	var/list/wanted = null
	/// Deals left open at last Friday's close: list("owner", "buyer", "value").
	var/list/deals = null
	/// ckey -> list("weeks", "deals", "best", "betrayed", "season", "season_best").
	var/list/careers = null
	/// ckeys whose carried warrant was already issued this week (not saved).
	var/list/warned = null
	/// Last load or save problem, for admins.
	var/last_error = null

/datum/aotd_season/New()
	..()
	standings = list()
	wanted = list()
	deals = list()
	careers = list()
	warned = list()
	load()

/// Reads the season record. A missing or unreadable file starts season 1.
/datum/aotd_season/proc/load()
	if (!fexists(AOTD_SEASON_FILE))
		return
	var/list/R = null
	try
		R = json_decode(file2text(AOTD_SEASON_FILE))
	catch
		R = null
	if (!islist(R) || R["schema"] != AOTD_SEASON_SCHEMA || !isnum(R["season"]) || !isnum(R["week"]))
		last_error = "season record unreadable; starting a new season"
		return
	season = max(1, round(R["season"]))
	week = clamp(round(R["week"]), 1, AOTD_SEASON_WEEKS)
	if (islist(R["standings"]))
		for (var/company in aotd_companies())
			var/points = R["standings"][company]
			if (isnum(points))
				standings[company] = points
	if (islist(R["wanted"]))
		for (var/key in R["wanted"])
			var/list/W = R["wanted"][key]
			if (istext(key) && ckey(key) == key && islist(W) && istext(W["name"]) && istext(W["reason"]))
				wanted[key] = W
	if (islist(R["deals"]))
		for (var/list/D in R["deals"])
			if (islist(D) && (D["owner"] in aotd_companies()) && (D["buyer"] in aotd_companies()) && isnum(D["value"]))
				deals += list(D)
	if (islist(R["careers"]))
		for (var/key in R["careers"])
			var/list/C = R["careers"][key]
			if (istext(key) && ckey(key) == key && islist(C))
				careers[key] = C

/// Writes the season record through a temporary file. Returns TRUE when it reached the disk.
/datum/aotd_season/proc/save()
	var/list/R = list("schema" = AOTD_SEASON_SCHEMA, "season" = season, "week" = week, "standings" = standings, "wanted" = wanted, "deals" = deals, "careers" = careers)
	var/text = json_encode(R)
	var/temporary = "[AOTD_SEASON_FILE].new"
	fdel(temporary)
	if (!text2file(text, temporary) || copytext(file2text(temporary), 1, length(text) + 1) != text)
		fdel(temporary)
		last_error = "could not write [temporary]"
		return FALSE
	fdel(AOTD_SEASON_FILE)
	if (!fcopy(temporary, AOTD_SEASON_FILE))
		last_error = "could not replace [AOTD_SEASON_FILE]"
		return FALSE
	fdel(temporary)
	return TRUE

/// Companies from most to fewest season points. Ties keep the usual company order.
/datum/aotd_season/proc/ranking()
	var/list/left = aotd_companies()
	var/list/ranked = list()
	while (left.len)
		var/top = left[1]
		for (var/company in left)
			if (standings[company] > standings[top])
				top = company
		ranked += top
		left -= top
	return ranked

/// Whether any company has season points yet.
/datum/aotd_season/proc/started()
	for (var/company in standings)
		if (standings[company] > 0)
			return TRUE
	return FALSE

/// Season leader, or null in a season's first week.
/datum/aotd_season/proc/leader()
	if (!started())
		return null
	var/list/ranked = ranking()
	return ranked[1]

/// Company last on the season table, or null in a season's first week.
/datum/aotd_season/proc/trailer()
	if (!started())
		return null
	var/list/ranked = ranking()
	return ranked[ranked.len]

/// Catch-up share of the opening capital for a company: 0 for the leader, up to a fifth for the last.
/datum/aotd_season/proc/catch_up(company)
	if (!started())
		return 0
	var/list/bonus = list(0, 0.1, 0.15, 0.2)
	var/list/ranked = ranking()
	var/place = ranked.Find(company)
	return place ? bonus[min(place, bonus.len)] : 0

/// The career record of key, created on first use.
/datum/aotd_season/proc/career(key)
	var/list/C = careers[key]
	if (!islist(C))
		C = list("weeks" = 0, "deals" = 0, "best" = 0, "betrayed" = 0, "season" = season, "season_best" = 0)
		careers[key] = C
	if (C["season"] != season)
		C["season"] = season
		C["season_best"] = 0
	return C

/// Adds amount to one career counter of key.
/datum/aotd_season/proc/count(key, field, amount = 1)
	if (!istext(key) || !length(key))
		return
	var/list/C = career(key)
	C[field] = (isnum(C[field]) ? C[field] : 0) + amount

/// The season record of the current map, or null off The Art of the Deal.
/proc/aotd_season()
	if (!istype(map, /obj/map_metadata/art_of_the_deal))
		return null
	var/obj/map_metadata/art_of_the_deal/AD = map
	if (!AD.season_record)
		AD.season_record = new /datum/aotd_season
	return AD.season_record

///////////////////////////// THE WEEK'S HOOKS /////////////////////////////

/// Monday's opening: season briefing, catch-up capital, heat on the leader, carried deals.
/obj/map_metadata/art_of_the_deal/proc/season_monday(base_capital)
	var/datum/aotd_season/S = aotd_season()
	var/list/lines = list("<font size=3 color='yellow'><b>Season [S.season], week [S.week] of [AOTD_SEASON_WEEKS].</b></font>")
	if (S.started())
		var/n = 0
		for (var/company in S.ranking())
			n++
			var/bonus = round(base_capital * S.catch_up(company))
			lines += "<font color='yellow'>[n]. [company]: [S.standings[company]] season points[bonus ? ", opens with $[bonus] extra" : ""]</font>"
	else
		lines += "<font color='yellow'>Every company starts the season level.</font>"
	to_chat(world, jointext(lines, "<br>"))
	for (var/company in aotd_companies())
		var/capital = base_capital + round(base_capital * S.catch_up(company))
		for (var/obj/structure/closet/safe/SF in aotd_company_safes(company))
			aotd_pay_dollars(SF.opened ? SF.loc : SF, capital)
			break
	var/leader = S.leader()
	if (leader)
		var/obj/item/weapon/paper_bin/police/PAR = first_police_paper_bin()
		if (PAR)
			var/obj/item/weapon/paper/police/searchwarrant/SW = new /obj/item/weapon/paper/police/searchwarrant(PAR.loc)
			SW.cmp = leader
		map.warrants |= leader
		global_broadcast(FREQP, "<big>[leader] leads the season and is under investigation. A search warrant for their HQ is at the station.</big>")
		aotd_mail_company(leader, "Under investigation", "You lead the season, so the Sheriff's Office has a search warrant for your HQ this week.", "friend@monkeysoft.ug")
	for (var/list/D in S.deals)
		vault_mission_disks(D["owner"], D["buyer"], D["value"])
		aotd_mail_company(D["owner"], "Unfinished deal", "Last week's deal is still open: the [aotd_company_colour(D["owner"])] disk in your vault is wanted by [D["buyer"]], worth $[D["value"]] to them.")
		aotd_mail_company(D["buyer"], "Unfinished deal", "Last week's deal is still open: [D["owner"]] holds a [aotd_company_colour(D["owner"])] disk meant for you. The real one is worth $[D["value"]] and [D["value"]] points in your computer.")
	S.deals = list()

/// Puts the season's last company where a mission pays out, for the first mission of each day.
/obj/map_metadata/art_of_the_deal/proc/mission_companies(slot)
	var/list/companies = shuffle(aotd_companies())
	if (missions_today != 1)
		return companies
	var/datum/aotd_season/S = aotd_season()
	var/trailer = S.trailer()
	var/at = companies.Find(trailer)
	if (at && slot <= companies.len)
		companies.Swap(at, slot)
	return companies

/// Friday's close: season points, records, the wanted list and open deals, then saves.
/obj/map_metadata/art_of_the_deal/proc/season_friday(list/worth)
	var/datum/aotd_season/S = aotd_season()
	var/list/left = aotd_companies()
	var/points = left.len
	while (left.len)
		var/top = left[1]
		for (var/company in left)
			if (company_valuation(company) > company_valuation(top))
				top = company
		S.standings[top] = (S.standings[top] || 0) + points
		points--
		left -= top
	for (var/mob/living/human/H in player_list)
		if (!H.ckey || !(H.civilization in aotd_companies()))
			continue
		S.count(H.ckey, "weeks")
		var/list/C = S.career(H.ckey)
		var/total = worth[H.real_name] || 0
		C["best"] = max(C["best"], total)
		C["season_best"] = max(C["season_best"], total)
	S.wanted = list()
	for (var/obj/item/weapon/paper/police/warrant/W in map.pending_warrants)
		if (W.carried || !W.tgt_mob || !W.tgt_mob.ckey)
			continue
		S.wanted[W.tgt_mob.ckey] = list("name" = W.tgt, "reason" = W.reason, "week" = S.week)
	S.deals = list()
	for (var/obj/item/weapon/disk/D in mission_disks)
		if (QDELETED(D) || !D.mission_buyer || D.used || D.fake || !D.faction || S.deals.len >= AOTD_CARRIED_DEALS)
			continue
		S.deals += list(list("owner" = D.faction, "buyer" = D.mission_buyer, "value" = D.mission_value))
	if (S.week >= AOTD_SEASON_WEEKS)
		var/list/ranked = S.ranking()
		var/champion = ranked[1]
		to_chat(world, SPAN_NOTICE("<font size=4>Season [S.season] is over. [champion] wins the season with [S.standings[champion]] points!</font>"))
		announce_season_best(S)
		S.season++
		S.week = 1
		S.standings = list()
		S.deals = list()
	else
		var/list/lines = list("<font size=3 color='yellow'><b>Season [S.season] after week [S.week]:</b></font>")
		var/n = 0
		for (var/company in S.ranking())
			n++
			lines += "<font color='yellow'>[n]. [company]: [S.standings[company]] points</font>"
		to_chat(world, jointext(lines, "<br>"))
		S.week++
	if (!S.save())
		log_admin("AOTD season: [S.last_error]")

/// Names the three best weekly net worths of the season.
/obj/map_metadata/art_of_the_deal/proc/announce_season_best(datum/aotd_season/S)
	var/list/best = list()
	for (var/key in S.careers)
		var/list/C = S.careers[key]
		if (C["season"] == S.season && C["season_best"] > 0)
			best[key] = C["season_best"]
	if (!best.len)
		return
	var/list/lines = list("<font size=3 color='yellow'><b>Best weeks of the season:</b></font>")
	for (var/n = 1, n <= 3 && best.len, n++)
		var/top = null
		for (var/key in best)
			if (!top || best[key] > best[top])
				top = key
		lines += "<font color='yellow'>[n]. [top]: $[best[top]]</font>"
		best -= top
	to_chat(world, jointext(lines, "<br>"))

/// Called when someone joins The Art of the Deal: Career verb, and last week's warrant if they are still wanted.
/proc/aotd_season_join(mob/living/human/H)
	if (!istype(H) || !H.ckey)
		return
	H.verbs |= /mob/living/human/proc/aotd_career
	var/datum/aotd_season/S = aotd_season()
	if (!S)
		return
	var/list/W = S.wanted[H.ckey]
	if (!islist(W) || (H.ckey in S.warned))
		return
	S.warned += H.ckey
	addtimer(CALLBACK(GLOBAL_PROC, /proc/aotd_issue_carried_warrant, H, W["reason"]), 100)

/// Puts a joining player who was still wanted last Friday back on the warrant list.
/proc/aotd_issue_carried_warrant(mob/living/human/H, reason)
	if (!istype(H) || QDELETED(H) || H.stat == DEAD)
		return
	var/obj/item/weapon/paper/police/warrant/AW = new /obj/item/weapon/paper/police/warrant(null)
	SET_LAZY_ON(AW, tgt_mob, H)
	AW.tgt = H.real_name
	AW.tgtcmp = H.civilization
	AW.reason = "Still wanted from last week: [reason]"
	AW.carried = TRUE
	map.pending_warrants += AW
	map.warrants |= H.real_name
	global_broadcast(FREQP, "<big>Attention, [H.real_name] is still wanted from last week ([reason]). Detain the suspect.</big>")
	to_chat(H, SPAN_WARNING("You are still wanted from last week ([reason]). The Sheriff's Office has a warrant out for you."))

/// Notes a mission disk so Friday can carry its deal over if it is still open.
/obj/map_metadata/art_of_the_deal/proc/track_mission_disk(obj/item/weapon/disk/D)
	LAZYADD(mission_disks, D)

/// Records a closed deal for the player who put the disk in.
/proc/aotd_count_deal(mob/living/human/H)
	var/datum/aotd_season/S = aotd_season()
	if (S && istype(H) && H.ckey)
		S.count(H.ckey, "deals")

/// Records a betrayal: a player killed by someone from their own company.
/proc/aotd_count_betrayal(mob/living/human/victim, mob/living/human/killer)
	var/datum/aotd_season/S = aotd_season()
	if (S && istype(victim) && istype(killer) && victim != killer && victim.ckey && victim.civilization == killer.civilization)
		S.count(victim.ckey, "betrayed")

/// Shows your career record and the season table.
/mob/living/human/proc/aotd_career()
	set category = "IC"
	set name = "Career"
	set desc = "Your record in The Art of the Deal and the season table."
	var/datum/aotd_season/S = aotd_season()
	if (!S || !ckey)
		return
	var/list/C = S.career(ckey)
	var/list/lines = list("<b>Your career</b>",
		"Weeks worked: [C["weeks"]]",
		"Deals closed: [C["deals"]]",
		"Best week: $[C["best"]]",
		"Best week this season: $[C["season_best"]]",
		"Killed by your own company: [C["betrayed"]]",
		"",
		"<b>Season [S.season], week [S.week] of [AOTD_SEASON_WEEKS]</b>")
	var/n = 0
	for (var/company in S.ranking())
		n++
		lines += "[n]. [company]: [S.standings[company] || 0] points"
	to_chat(src, jointext(lines, "<br>"))

#undef AOTD_SEASON_WEEKS
#undef AOTD_SEASON_SCHEMA
#undef AOTD_SEASON_FILE
#undef AOTD_CARRIED_DEALS
