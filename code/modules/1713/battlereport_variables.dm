#define BATTLEREPORT_VARIABLE_CHECK(_mob) if (!istype(_mob, /mob/living/human/corpse) && (!get_area(_mob) || !istype(get_area(_mob), /area/caribbean/admin)))

var/list/alive_british = list()
var/list/alive_pirates = list()
var/list/alive_civilians = list()
var/list/alive_french = list()
var/list/alive_spanish = list()
var/list/alive_portuguese = list()
var/list/alive_indians = list()
var/list/alive_dutch = list()
var/list/alive_greek = list()
var/list/alive_roman = list()
var/list/alive_arab = list()
var/list/alive_japanese = list()
var/list/alive_russian = list()
var/list/alive_chechen = list()
var/list/alive_finnish = list()
var/list/alive_norwegian = list()
var/list/alive_swedish = list()
var/list/alive_danish = list()
var/list/alive_german = list()
var/list/alive_american = list()
var/list/alive_vietnamese = list()
var/list/alive_chinese = list()
var/list/alive_filipino = list()
var/list/alive_polish = list()
var/list/alive_italian = list()
var/list/alive_bluefaction = list()
var/list/alive_redfaction = list()
var/list/alive_cafr = list()
var/list/alive_tsfsr = list()

var/list/heavily_injured_british = list()
var/list/heavily_injured_pirates = list()
var/list/heavily_injured_civilians = list()
var/list/heavily_injured_french = list()
var/list/heavily_injured_spanish = list()
var/list/heavily_injured_portuguese = list()
var/list/heavily_injured_indians = list()
var/list/heavily_injured_dutch = list()
var/list/heavily_injured_roman = list()
var/list/heavily_injured_greek = list()
var/list/heavily_injured_arab = list()
var/list/heavily_injured_japanese = list()
var/list/heavily_injured_russian = list()
var/list/heavily_injured_chechen = list()
var/list/heavily_injured_german = list()
var/list/heavily_injured_finnish = list()
var/list/heavily_injured_norwegian = list()
var/list/heavily_injured_swedish = list()
var/list/heavily_injured_danish = list()
var/list/heavily_injured_american = list()
var/list/heavily_injured_vietnamese = list()
var/list/heavily_injured_chinese = list()
var/list/heavily_injured_filipino = list()
var/list/heavily_injured_polish = list()
var/list/heavily_injured_italian = list()
var/list/heavily_injured_bluefaction = list()
var/list/heavily_injured_redfaction = list()
var/list/heavily_injured_cafr = list()
var/list/heavily_injured_tsfsr = list()

var/list/dead_british = list()
var/list/dead_pirates = list()
var/list/dead_civilians = list()
var/list/dead_french = list()
var/list/dead_spanish = list()
var/list/dead_portuguese = list()
var/list/dead_indians = list()
var/list/dead_dutch = list()
var/list/dead_greek = list()
var/list/dead_roman = list()
var/list/dead_arab = list()
var/list/dead_japanese = list()
var/list/dead_russian = list()
var/list/dead_chechen = list()
var/list/dead_finnish = list()
var/list/dead_norwegian = list()
var/list/dead_swedish = list()
var/list/dead_danish = list()
var/list/dead_german = list()
var/list/dead_american = list()
var/list/dead_vietnamese = list()
var/list/dead_chinese = list()
var/list/dead_filipino = list()
var/list/dead_polish = list()
var/list/dead_italian = list()
var/list/dead_bluefaction = list()
var/list/dead_redfaction = list()
var/list/dead_cafr = list()
var/list/dead_tsfsr = list()

var/list/recently_died = list()

/// Builds the lists of alive, injured and dead people for the battle report.
/mob/living/human/proc/get_battle_report_lists()

	var/list/alive = list()
	var/list/injured = list()
	var/list/dead = list()
	if (original_job)
		switch (original_job.base_type_flag())
			if (BRITISH)
				dead = dead_british
				injured = heavily_injured_british
				alive = alive_british
			if (PIRATES)
				dead = dead_pirates
				injured = heavily_injured_pirates
				alive = alive_pirates
			if (CIVILIAN)
				dead = dead_civilians
				injured = heavily_injured_civilians
				alive = alive_civilians
			if (FRENCH)
				dead = dead_french
				injured = heavily_injured_french
				alive = alive_french
			if (PORTUGUESE)
				dead = dead_portuguese
				injured = heavily_injured_portuguese
				alive = alive_portuguese
			if (SPANISH)
				dead = dead_spanish
				injured = heavily_injured_spanish
				alive = alive_spanish
			if (INDIANS)
				dead = dead_indians
				injured = heavily_injured_indians
				alive = alive_indians
			if (DUTCH)
				dead = dead_dutch
				injured = heavily_injured_dutch
				alive = alive_dutch
			if (ROMAN)
				dead = dead_roman
				injured = heavily_injured_roman
				alive = alive_roman
			if (GREEK)
				dead = dead_greek
				injured = heavily_injured_greek
				alive = alive_greek
			if (ARAB)
				dead = dead_arab
				injured = heavily_injured_arab
				alive = alive_arab
			if (RUSSIAN)
				dead = dead_russian
				injured = heavily_injured_russian
				alive = alive_russian
			if (CHECHEN)
				dead = dead_chechen
				injured = heavily_injured_chechen
				alive = alive_chechen
			if (FINNISH)
				dead = dead_finnish
				injured = heavily_injured_finnish
				alive = alive_finnish
			if (NORWEGIAN)
				dead = dead_norwegian
				injured = heavily_injured_norwegian
				alive = alive_norwegian
			if (SWEDISH)
				dead = dead_swedish
				injured = heavily_injured_swedish
				alive = alive_swedish
			if (DANISH)
				dead = dead_danish
				injured = heavily_injured_danish
				alive = alive_danish
			if (JAPANESE)
				dead = dead_japanese
				injured = heavily_injured_japanese
				alive = alive_japanese
			if (GERMAN)
				dead = dead_german
				injured = heavily_injured_german
				alive = alive_german
			if (AMERICAN)
				dead = dead_american
				injured = heavily_injured_american
				alive = alive_american
			if (VIETNAMESE)
				dead = dead_vietnamese
				injured = heavily_injured_vietnamese
				alive = alive_vietnamese
			if (CHINESE)
				dead = dead_chinese
				injured = heavily_injured_chinese
				alive = alive_chinese
			if (FILIPINO)
				dead = dead_filipino
				injured = heavily_injured_filipino
				alive = alive_filipino
			if (POLISH)
				dead = dead_polish
				injured = heavily_injured_polish
				alive = alive_polish
			if (ITALIAN)
				dead = dead_italian
				injured = heavily_injured_italian
				alive = alive_italian
			if (BLUEFACTION)
				dead = dead_bluefaction
				injured = heavily_injured_bluefaction
				alive = alive_bluefaction
			if (REDFACTION)
				dead = dead_redfaction
				injured = heavily_injured_redfaction
				alive = alive_redfaction
			if (CAFR)
				dead = dead_cafr
				injured = heavily_injured_cafr
				alive = alive_cafr
			if (TSFSR)
				dead = dead_tsfsr
				injured = heavily_injured_tsfsr
				alive = alive_tsfsr
	return list(alive, dead, injured)

/mob/living/human/death()
	if (stat != DEAD && taboo_refuse_end(length(args) ? args[1] : FALSE)) // taboo_powers.dm, before any death bookkeeping
		return FALSE
	if (original_job_title == "Nomad" && map)
		map.clear_faction_leader(src, civilization)
	BATTLEREPORT_VARIABLE_CHECK(src)
		if (!istype(src, /mob/living/human/corpse))
			var/list/lists = get_battle_report_lists()
			var/list/alive = lists[1]
			var/list/dead = lists[2]
			var/list/injured = lists[3]

			alive -= getRoundUID()
			injured -= getRoundUID()
			dead |= getRoundUID()

			// prevent one last Life() from potentially undoing this
			var/storedRoundUID = getRoundUID() // in case we're getting gibbed
			recently_died += storedRoundUID
			spawn (200)
				recently_died -= storedRoundUID
	..()
	do_rotting()


/mob/living/human/Life()

	var/list/lists = get_battle_report_lists()
	var/list/alive = lists[1]
	var/list/dead = lists[2]
	var/list/injured = lists[3]

	..()

	BATTLEREPORT_VARIABLE_CHECK(src)
		if (istype(src, /mob/living/human/corpse))
			return

		if (recently_died.Find(getRoundUID()))
			return

		if (stat == DEAD)
			return

		alive -= getRoundUID()
		injured -= getRoundUID()
		dead -= getRoundUID()

		// give these lists starting values to prevent runtimes.
		if (stat == CONSCIOUS)
			alive |= getRoundUID()
		else if (stat == UNCONSCIOUS || (health <= 0 && stat != DEAD))
			injured |= getRoundUID()

// Persistence reports are a census, not a reconstruction of lifetime casualties.
// These local counts never modify the event-driven battle lists: they may contain
// old round UIDs after a reload, and missing/deleted bodies cannot be recovered.
/// Counts alive, injured and dead people per faction for the battle report. Returns the list keyed by faction.
/proc/persistence_battle_report_counts()
	var/list/factions = list()
	for (var/mob/living/human/H in human_mob_list)
		if (!H.loc || H.restoring || !H.original_job || istype(H, /mob/living/human/corpse) || istype(get_area(H), /area/caribbean/admin))
			continue
		var/faction = H.original_job.base_type_flag()
		if (!istext(faction) || !length(faction))
			continue
		var/list/counts = factions[faction]
		if (!counts)
			// Living, dead bodies, injured (a subset of living).
			counts = list(0, 0, 0)
			factions[faction] = counts
		if (H.stat == DEAD)
			counts[2] += 1
		else
			counts[1] += 1
			if (H.stat == UNCONSCIOUS || H.health <= 0)
				counts[3] += 1
	return factions

/// Returns one battle report line for faction summarising how many are alive, injured and dead.
/proc/persistence_battle_report_line(faction_name, faction, list/factions)
	var/list/counts = factions[faction]
	if (!counts)
		counts = list(0, 0, 0)
	return "[faction_name]: [counts[1]] alive ([counts[3]] heavily injured or unconscious), [counts[2]] dead."
