// ============================================================
// Houses of worship and faith points (clergy rebuild, PR 10).
// ------------------------------------------------------------
// A faith's house is measured from one of its altars: the game walks the
// floor under one roof until it meets walls and doors (up to 400 tiles), or,
// for an altar in the open, takes the tiles within 3 tiles as its precinct.
// Size, the material quality of walls and floors, furnishings (to a cap) and
// repair give a score: sqrt(size) x quality x repair x furnishings. The
// faith's grade is the best of its houses in every land, kept in the shared
// faiths file. A house nobody of the faith has worshipped in, built, repaired
// or cleaned for 14 days counts one grade lower. Houses are measured when
// clergy Survey the house and again by worship there once a day; the result
// is cached, so nothing is walked every tick.
// Grades (Shrine, Chapel, Church, Great church, Cathedral) lengthen the
// Uplifted mood of worship, give every member a standing Pride mood, and let
// clergy keep their vigil a little faster.
// Faith points are personal: building walls, floors, doors and windows of a
// measured house (1 x material tier, once per tile per 30 days, taken back if
// the piece is taken down), furnishing it (2), repairing it (1 per quarter of
// a wall restored) and cleaning it (half a point a mess), at most 20 a day.
// They travel with the character, freeze on leaving the faith and start again
// from 0 in another. They give roster titles (Benefactor 50, Patron 200,
// Pillar of the faith 500) and a novice needs 25 to join the clergy unless
// the head waives it.
// ============================================================

#define FAITH_HOUSE_MAX_TILES 144
#define FAITH_HOUSE_OPEN_RANGE 3
#define FAITH_HOUSE_OPEN_CLEAN_RANGE 6
#define FAITH_HOUSE_NEGLECT 12096000       // 14 days, deciseconds
#define FAITH_HOUSE_RESURVEY 720000        // 20 hours
#define FAITH_HOUSE_FORGET 25920000        // 30 days without a survey
#define FAITH_HOUSE_MAX 20
#define FAITH_POINTS_DAILY 20
#define FAITH_ALMS_DAILY 8
#define FAITH_ALMS_CD 864000               // 24 hours per recipient
#define FAITH_CORNERSTONE_WINDOW 12096000  // 14 days to consecrate & survey
#define FAITH_POINTS_TILE_DAYS 30
#define FAITH_POINTS_NOVICE 25
#define FAITH_WEEK_DS 6048000              // 7 days
#define FAITH_DAY_DS 864000

/mob/living/human
	// saved: list("faith", "points", "day", "today", "alms_day", "alms_today", "tiles" = list("x,y,z" = realtime)); travels
	var/list/faith_points = null

/obj
	var/faith_credit_by = null      // saved: ckey credited faith points for building this piece
	var/faith_credit_points = 0     // saved

// ---- Grades ----------------------------------------------------------------------------

/proc/faith_house_grade_names()
	return list("Shrine", "Chapel", "Church", "Great church", "Cathedral")

/proc/faith_house_grade_of_score(score)
	if (score >= 40)
		return 4
	if (score >= 30)
		return 3
	if (score >= 20)
		return 2
	if (score >= 12)
		return 1
	return 0

/proc/faith_house_grade_name(grade)
	return faith_house_grade_names()[clamp(grade, 0, 4) + 1]

/proc/faith_house_land()
	return shard_group && shard_group.enabled && istext(shard_group.region) && length(shard_group.region) ? shard_group.region : "here"

// The faith's grade: the best of its houses, one lower for a neglected house. -1 with none.
/proc/faith_house_grade(name)
	var/list/F = istext(name) ? faith_get(name) : null
	return F && isnum(F["grade"]) ? F["grade"] : -1

// Called from faith_clean() (faith_registry.dm).
/proc/faith_clean_houses(list/F, list/clean)
	if (!islist(F["houses"]))
		return
	var/list/H = list()
	var/best = -1
	for (var/key in F["houses"])
		var/list/row = F["houses"][key]
		if (!istext(key) || length(key) > 96 || !islist(row) || !isnum(row["at"]) || world.realtime - row["at"] > FAITH_HOUSE_FORGET || H.len >= FAITH_HOUSE_MAX)
			continue
		var/list/box = row["box"]
		if (!islist(box) || box.len != 5)
			continue
		var/list/kept = list("land" = faith_text_ok(row["land"], 64) ? row["land"] : "here", "x" = round(row["x"]), "y" = round(row["y"]), "z" = round(row["z"]), \
			"score" = isnum(row["score"]) ? clamp(row["score"], 0, 1000) : 0, "size" = isnum(row["size"]) ? clamp(round(row["size"]), 0, FAITH_HOUSE_MAX_TILES) : 0, \
			"at" = row["at"], "tended" = isnum(row["tended"]) ? row["tended"] : row["at"], "box" = list(round(box[1]), round(box[2]), round(box[3]), round(box[4]), round(box[5])))
		if (row["open_air"])
			kept["open_air"] = 1
		for (var/measure in list("quality", "repair", "furnish", "artistry"))
			if (isnum(row[measure]))
				kept[measure] = clamp(round(row[measure], 0.01), 0, 3)
		if (islist(row["worshippers"]))
			var/list/W = list()
			for (var/acc in row["worshippers"])
				if (account_file_account_valid(acc) && isnum(row["worshippers"][acc]) && world.realtime - row["worshippers"][acc] < FAITH_WEEK_DS && W.len < 20)
					W[acc] = row["worshippers"][acc]
			if (W.len)
				kept["worshippers"] = W
		kept["grade"] = faith_house_grade_of_score(kept["score"])
		H[key] = kept
		var/grade = kept["grade"] - (world.realtime - kept["tended"] > FAITH_HOUSE_NEGLECT ? 1 : 0)
		best = max(best, max(0, grade))
	if (H.len)
		clean["houses"] = H
		clean["grade"] = best
	if (islist(F["cornerstones"]))
		var/list/CS = list()
		for (var/land in F["cornerstones"])
			var/list/C = F["cornerstones"][land]
			if (!faith_text_ok(land, 64) || !islist(C) || !account_file_account_valid(C["by"]) || !isnum(C["at"]) || CS.len >= 12)
				continue
			if (world.realtime - C["at"] > FAITH_CORNERSTONE_WINDOW)
				continue
			CS[land] = list("x" = round(C["x"]), "y" = round(C["y"]), "z" = round(C["z"]), "by" = C["by"], "points" = isnum(C["points"]) ? clamp(round(C["points"]), 0, 20) : 0, "at" = C["at"])
		if (CS.len)
			clean["cornerstones"] = CS
	if (islist(F["alms_cd"]))
		var/list/AC = list()
		for (var/acc in F["alms_cd"])
			if (account_file_account_valid(acc) && isnum(F["alms_cd"][acc]) && world.realtime - F["alms_cd"][acc] < FAITH_ALMS_CD && AC.len < 100)
				AC[acc] = F["alms_cd"][acc]
		if (AC.len)
			clean["alms_cd"] = AC
	if (islist(F["givers"]))
		var/list/G = list()
		for (var/account in F["givers"])
			var/list/row = F["givers"][account]
			if (account_file_account_valid(account) && islist(row) && faith_text_ok(row["name"], 64) && isnum(row["points"]) && G.len < 100)
				G[account] = list("name" = row["name"], "points" = clamp(round(row["points"]), 0, 1000000))
		if (G.len)
			clean["givers"] = G

// ---- Measuring a house -----------------------------------------------------------------

/proc/faith_house_tier(atom/A)
	var/text = lowertext("[A.type]")
	if (istype(A, /obj/covers))
		var/obj/covers/C = A
		text += " [lowertext("[C.material]")]"
	for (var/word in list("marble", "obsidian", "stained", "dressed", "tiled", "gold", "granite", "volcanic glass"))
		if (findtext(text, word))
			return 3
	for (var/word in list("stone", "brick", "sandstone", "cement", "concrete", "iron", "steel", "plating", "cobble", "rock", "metal", "bronze", "copper"))
		if (findtext(text, word))
			return 2
	return isturf(A) && A.density ? 2 : 1

/proc/faith_house_furnishing(atom/movable/A)
	return istype(A, /obj/structure/bed/chair) || istype(A, /obj/structure/religious) || istype(A, /obj/item/weapon/flame/candle) \
		|| istype(A, /obj/structure/banner) || istype(A, /obj/item/weapon/book/holybook) || istype(A, /obj/structure/altar) || istype(A, /obj/structure/faith_offering_box) \
		|| istype(A, /obj/structure/bell_stand) || istype(A, /obj/structure/bell)

/proc/faith_house_art_piece(atom/A)
	if (istype(A, /obj/structure/painting_frame) || istype(A, /obj/structure/rock_art) || istype(A, /obj/structure/mosaic_floor))
		return TRUE
	if (istype(A, /obj/structure/window/classic/stained))
		return stained_glass_is_art(A)
	if (istype(A, /obj/structure/religious/statue) || istype(A, /obj/structure/religious/monument) || istype(A, /obj/item/statue_figurine))
		return TRUE
	if (istype(A, /obj/structure/bell_stand) || istype(A, /obj/structure/bell))
		return TRUE
	return FALSE

/proc/faith_house_liturgy_category(atom/movable/A)
	if (istype(A, /obj/structure/bed/chair))
		return "seating"
	if (istype(A, /obj/item/weapon/flame/candle) || istype(A, /obj/structure/altar/holy_site/fire_altar))
		return "light"
	if (istype(A, /obj/structure/banner) || istype(A, /obj/structure/painting_frame) || istype(A, /obj/structure/religious/statue))
		return "iconography"
	if (istype(A, /obj/item/weapon/book/holybook) || istype(A, /obj/structure/faith_offering_box) || istype(A, /obj/structure/religious))
		return "relic"
	if (istype(A, /obj/structure/bell_stand) || istype(A, /obj/structure/bell))
		return "music_box"
	return null

/proc/faith_house_megalith(atom/A)
	return istype(A, /obj/structure/altar/holy_site/menhir) || istype(A, /obj/structure/religious/monument/megalith) \
		|| istype(A, /obj/structure/religious/runestone) || istype(A, /obj/structure/religious/monument/obelisk)

/proc/faith_house_open_clean(turf/start)
	for (var/turf/T in range(FAITH_HOUSE_OPEN_CLEAN_RANGE, start))
		if (province_ring_wall(T))
			return FALSE
		for (var/obj/O in T) // any storey
			if (istype(O, /obj/machinery))
				return FALSE
	return TRUE

/proc/faith_house_indoors(turf/T)
	return T && (province_indoors(T) || door_turf_indoors(T))

/proc/faith_house_piece_condition(atom/A)
	if (!istype(A, /obj))
		return 1
	var/obj/O = A
	if (istype(O, /obj/covers))
		var/obj/covers/C = O
		return C.maxhealth > 0 ? clamp(C.health / C.maxhealth, 0, 1) : 1
	if (("maxhealth" in O.vars) && isnum(O.vars["maxhealth"]) && O.vars["maxhealth"] > 0 && isnum(O.vars["health"]))
		return clamp(O.vars["health"] / O.vars["maxhealth"], 0, 1)
	return 1

// Dual-track sanctuary survey (Indoor S*Q*F*U cap 144t + Artistry; Open-Air Megalithic Grades 1-4).
/proc/faith_house_survey(atom/anchor, weekly_worshippers = 0)
	var/turf/start = get_turf(anchor)
	if (!start)
		return null
	var/list/tiles = list()
	var/list/pieces = list()
	var/open_air = !faith_house_indoors(start)
	if (open_air)
		for (var/turf/T in range(FAITH_HOUSE_OPEN_RANGE, start))
			if (!T.density)
				tiles += T
	else
		var/list/seen = list()
		seen[start] = TRUE
		var/list/queue = list(start)
		var/i = 1
		while (i <= queue.len && tiles.len < FAITH_HOUSE_MAX_TILES)
			var/turf/T = queue[i]
			i++
			tiles += T
			for (var/d in cardinal)
				var/turf/N = get_step(T, d)
				if (!N || seen[N])
					continue
				seen[N] = TRUE
				var/atom/door = province_ring_door(N)
				if (door)
					pieces += door
					continue
				var/atom/W = province_ring_wall(N)
				if (W)
					pieces += W
					continue
				if (faith_house_indoors(N))
					queue += N
	var/tiers = 0
	var/counted = 0
	var/art_count = 0
	var/mess = 0
	var/megaliths = 0
	var/has_ritual_focus = FALSE
	var/list/categories = list()
	var/minx = start.x
	var/miny = start.y
	var/maxx = start.x
	var/maxy = start.y
	for (var/turf/T in tiles)
		minx = min(minx, T.x)
		miny = min(miny, T.y)
		maxx = max(maxx, T.x)
		maxy = max(maxy, T.y)
		var/obj/covers/floor = null
		for (var/obj/covers/C in T)
			if (!C.density)
				floor = C
				break
		tiers += faith_house_tier(floor || T)
		counted++
		for (var/atom/movable/A in storey_contents(T, anchor))
			var/cat = faith_house_liturgy_category(A)
			if (cat)
				categories |= cat
			if (faith_house_art_piece(A))
				art_count++
				has_ritual_focus = TRUE
			if (faith_house_megalith(A))
				megaliths++
			if (istype(A, /obj/structure/altar/holy_site/fire_altar) || istype(A, /obj/structure/religious/torii))
				has_ritual_focus = TRUE
			if (istype(A, /obj/effect/decal/cleanable))
				mess++
		if (T.dirt)
			mess++
	var/condition = 0
	for (var/atom/A in pieces)
		tiers += faith_house_tier(A)
		counted++
		condition += faith_house_piece_condition(A)
		if (faith_house_art_piece(A))
			art_count++
	var/size = tiles.len
	var/quality = counted ? tiers / counted : 1
	var/repair = pieces.len ? condition / pieces.len : 1
	repair *= max(0.5, 1 - mess / max(10, size / 4))
	var/artistry = min(0.3, 0.06 * art_count)
	var/S = min(12, 2.5 * log(2, 1 + size / 4))
	var/Q = quality * (1 + artistry)
	var/F = 1 + 0.1 * min(5, categories.len)
	var/use_mult = 0.7 + 0.55 * min(max(0, weekly_worshippers), 10) / 10
	var/U = clamp(repair * use_mult, 0.7, 1.25)
	var/score = round(S * Q * F * U, 0.1)
	if (open_air)
		var/clean_grove = faith_house_open_clean(start)
		if (!clean_grove || megaliths < 1 || !has_ritual_focus)
			score = min(score, 19.9) // untouched wild grove or polluted site capped at Grade 1
		else
			var/mega_score = 12 + min(18, megaliths * 4) + (art_count > 0 ? 4 : 0) + min(10, max(0, weekly_worshippers) * 2)
			score = round(mega_score * repair, 0.1)
	return list("size" = size, "quality" = round(quality, 0.01), "repair" = round(repair, 0.01), "furnish" = round(F, 0.01), \
		"artistry" = round(artistry, 0.01), "open_air" = open_air, "score" = score, "box" = list(minx, miny, maxx, maxy, start.z))

/proc/faith_house_key(atom/anchor)
	var/turf/T = get_turf(anchor)
	return T ? "[faith_house_land()]:[T.x],[T.y],[T.z]" : null

/proc/faith_house_set(list/F, key, list/row)
	var/list/H = islist(F["houses"]) ? F["houses"] : list()
	if (row)
		var/list/old = H[key]
		if (islist(old))
			if (isnum(old["tended"]) && !isnum(row["tended"]))
				row["tended"] = old["tended"]
			if (islist(old["worshippers"]) && !islist(row["worshippers"]))
				row["worshippers"] = old["worshippers"]
		H[key] = row
	else
		H -= key
	F["houses"] = H
	return TRUE

// Surveys the house at a faith altar and records it. Returns the survey.
/proc/faith_house_record(obj/structure/altar/A, tended = FALSE)
	if (!istype(A) || !istext(A.religion) || A.religion == "none" || !faith_get(A.religion))
		return null
	var/key = faith_house_key(A)
	var/list/F = faith_get(A.religion)
	var/list/old = F && islist(F["houses"]) ? F["houses"][key] : null
	var/weekly = 0
	if (islist(old) && islist(old["worshippers"]))
		for (var/acc in old["worshippers"])
			if (isnum(old["worshippers"][acc]) && world.realtime - old["worshippers"][acc] < FAITH_WEEK_DS)
				weekly++
	var/list/S = faith_house_survey(A, weekly)
	if (!S)
		return null
	var/turf/T = get_turf(A)
	var/list/row = list("land" = faith_house_land(), "x" = T.x, "y" = T.y, "z" = T.z, "score" = S["score"], "size" = S["size"], "at" = world.realtime, "box" = S["box"], \
		"quality" = S["quality"], "repair" = S["repair"], "furnish" = S["furnish"], "artistry" = S["artistry"]) // the measures: god_ledger.dm
	if (S["open_air"])
		row["open_air"] = 1
	if (tended)
		row["tended"] = world.realtime
	faith_change(A.religion, /proc/faith_house_set, key, row)
	// Vest an active cornerstone in this region once the sanctuary reaches Grade >= 1.
	if (faith_house_grade_of_score(S["score"]) >= 1)
		faith_cornerstone_vest(A.religion, faith_house_land())
	return S

// The recorded house of this faith whose bounds hold turf T in this land, or null.
/proc/faith_house_at(name, turf/T)
	var/list/F = T && istext(name) ? faith_get(name) : null
	if (!F || !islist(F["houses"]))
		return null
	var/land = faith_house_land()
	for (var/key in F["houses"])
		var/list/row = F["houses"][key]
		var/list/box = row["box"]
		if (row["land"] == land && box[5] == T.z && T.x >= box[1] && T.x <= box[3] && T.y >= box[2] && T.y <= box[4])
			return key
	return null

/proc/faith_house_tend_set(list/F, key)
	if (!islist(F["houses"]) || !islist(F["houses"][key]))
		return FALSE
	F["houses"][key]["tended"] = world.realtime
	return TRUE

// Worship, building, repair or cleaning by a member keeps the house from neglect.
/proc/faith_house_tended(name, turf/T)
	var/key = faith_house_at(name, T)
	if (!key)
		return null
	var/list/F = faith_get(name)
	var/list/row = F["houses"][key]
	if (world.realtime - row["tended"] > FAITH_DAY_DS) // at most one write a day
		faith_change(name, /proc/faith_house_tend_set, key)
	return key

// After a worship session (faith_worship.dm): tends, logs attendees, and measures again once a day.
/proc/faith_house_after_worship(obj/structure/altar/A, list/attendees = null)
	var/key = faith_house_key(A)
	var/list/F = faith_get(A.religion)
	var/list/row = F && islist(F["houses"]) ? F["houses"][key] : null
	if (islist(attendees) && attendees.len)
		var/list/accs = list()
		for (var/mob/living/human/M in attendees)
			if (M.ckey)
				accs |= M.ckey
		if (accs.len)
			faith_change(A.religion, /proc/faith_house_worshippers_add, key, accs)
	if (!row || world.realtime - row["at"] > FAITH_HOUSE_RESURVEY)
		faith_house_record(A, TRUE)
	else
		faith_house_tended(A.religion, get_turf(A))

/proc/faith_house_worshippers_add(list/F, key, list/accs)
	if (!islist(F["houses"]) || !islist(F["houses"][key]))
		return FALSE
	var/list/row = F["houses"][key]
	var/list/W = islist(row["worshippers"]) ? row["worshippers"] : list()
	for (var/acc in accs)
		if (account_file_account_valid(acc) && W.len < 20)
			W[acc] = world.realtime
	row["worshippers"] = W
	row["tended"] = world.realtime
	return TRUE

// Manage Faith > Survey the house: clergy beside one of the faith's altars.
/mob/living/human/proc/faith_survey_house()
	var/obj/structure/altar/A = null
	for (var/obj/structure/altar/B in orange(1, src))
		if (B.religion == religion)
			A = B
			break
	if (!A || !(faith_rank_now() in list("clergy", "head")))
		to_chat(src, SPAN_WARNING("Stand beside one of your faith's altars."))
		return FALSE
	to_chat(src, SPAN_NOTICE("You walk the house and take its measure..."))
	if (!do_after(src, 100, A))
		return FALSE
	var/list/S = faith_house_record(A, TRUE)
	if (!S)
		return FALSE
	var/grade = faith_house_grade_of_score(S["score"])
	var/kind = S["open_air"] ? "open-air sanctuary" : "house"
	to_chat(src, SPAN_NOTICE("<b>A [lowertext(faith_house_grade_name(grade))]</b> ([kind]): [S["size"]] tile\s, material [S["quality"]] of 3, artistry +[round(S["artistry"] * 100)]%, repair [round(S["repair"] * 100)]%, furnishings x[S["furnish"]] (score [S["score"]]). The faith's best house is a [lowertext(faith_house_grade_name(max(0, faith_house_grade(religion))))]."))
	return TRUE

// ---- What the grade gives -------------------------------------------------------------

/mob/living/human/proc/faith_my_grade()
	if (!istext(religion) || religion == "none" || !faith_may_worship())
		return -1
	return faith_house_grade(religion)

// How long worship uplifts (faith_worship.dm): 2 hours, half an hour more each grade.
/mob/living/human/proc/faith_uplift_length(base)
	return base * (1 + 0.25 * max(0, faith_my_grade()))

// Called from faith_uplift_mood (faith_worship.dm).
/mob/living/human/proc/faith_pride_mood(list/parts)
	var/grade = faith_my_grade()
	if (grade > 0)
		parts["pride in our [lowertext(faith_house_grade_name(grade))]"] = grade

// ---- Faith points ------------------------------------------------------------------------

/proc/faith_points_clean(list/P)
	if (!islist(P) || !faith_text_ok(P["faith"], 64))
		return null
	. = list("faith" = P["faith"], "points" = isnum(P["points"]) ? clamp(round(P["points"], 0.5), 0, 1000000) : 0, "day" = isnum(P["day"]) ? round(P["day"]) : 0, "today" = isnum(P["today"]) ? clamp(P["today"], 0, FAITH_POINTS_DAILY) : 0)
	if (isnum(P["alms_day"]))
		.["alms_day"] = round(P["alms_day"])
	if (isnum(P["alms_today"]))
		.["alms_today"] = clamp(round(P["alms_today"]), 0, FAITH_ALMS_DAILY)
	if (islist(P["tiles"]))
		var/list/tiles = list()
		for (var/key in P["tiles"])
			if (istext(key) && length(key) <= 96 && isnum(P["tiles"][key]) && world.realtime - P["tiles"][key] < FAITH_POINTS_TILE_DAYS * FAITH_DAY_DS && tiles.len < 200)
				tiles[key] = P["tiles"][key]
		if (tiles.len)
			.["tiles"] = tiles

/mob/living/human/proc/faith_points_now()
	return islist(faith_points) && faith_points["faith"] == religion && isnum(faith_points["points"]) ? faith_points["points"] : 0

/proc/faith_points_title(points)
	if (points >= 500)
		return "Pillar of the faith"
	if (points >= 200)
		return "Patron"
	if (points >= 50)
		return "Benefactor"
	return null

/proc/faith_points_roster(list/F, account, name, points)
	var/list/G = islist(F["givers"]) ? F["givers"] : list()
	G[account] = list("name" = name, "points" = points)
	F["givers"] = G
	return TRUE

// Adds earned points within the daily cap. tile is a "land:x,y,z" key credited once per 30 days.
/mob/living/human/proc/faith_points_add(amount, why, tile = null, past_cap = FALSE)
	if (!isnum(amount) || amount <= 0 || !istext(religion) || religion == "none" || !faith_may_worship() || !ckey)
		return 0
	if (!islist(faith_points) || faith_points["faith"] != religion)
		faith_points = list("faith" = religion, "points" = 0, "day" = 0, "today" = 0) // a new faith starts again from 0
	var/day = round(world.realtime / FAITH_DAY_DS)
	if (faith_points["day"] != day)
		faith_points["day"] = day
		faith_points["today"] = 0
	if (tile)
		var/list/tiles = islist(faith_points["tiles"]) ? faith_points["tiles"] : list()
		if (isnum(tiles[tile]) && world.realtime - tiles[tile] < FAITH_POINTS_TILE_DAYS * FAITH_DAY_DS)
			return 0
		tiles[tile] = world.realtime
		while (tiles.len > 200)
			tiles.Cut(1, 2)
		faith_points["tiles"] = tiles
	if (!past_cap) // divine_trials.dm: a trial reward is not daily work
		amount = min(amount, FAITH_POINTS_DAILY - faith_points["today"])
	if (amount <= 0)
		return 0
	var/before = faith_points["points"]
	if (!past_cap)
		faith_points["today"] += amount
	faith_points["points"] = before + amount
	faith_penance_work(amount) // faith_sanctity.dm: work as a penance act
	if (faith_points_title(faith_points["points"]) != faith_points_title(before))
		faith_change(religion, /proc/faith_points_roster, ckey, real_name, faith_points["points"])
		to_chat(src, SPAN_NOTICE("<big>You are counted among the [faith_points_title(faith_points["points"])]s of the [religion] faith.</big>"))
	if (why)
		to_chat(src, SPAN_NOTICE("[why] (+[amount] faith point\s)."))
	return amount

// A piece built (stack.dm) on a measured house of the builder's faith.
/proc/faith_house_built(mob/living/human/H, atom/O)
	if (!istype(H) || !istype(O, /obj) || !istext(H.religion) || H.religion == "none")
		return 0
	var/turf/T = get_turf(O)
	if (!T || !faith_house_at(H.religion, T))
		return 0
	var/obj/piece = O
	if (faith_house_furnishing(piece))
		faith_house_tended(H.religion, T)
		return H.faith_points_add(2, "You furnish the house of worship", "f:[faith_house_land()]:[T.x],[T.y],[T.z]")
	if (!istype(piece, /obj/covers) && !istype(piece, /obj/structure/window) && !istype(piece, /obj/structure/simple_door))
		return 0
	var/points = faith_house_tier(piece)
	. = H.faith_points_add(points, "You build on the house of worship", "b:[faith_house_land()]:[T.x],[T.y],[T.z]")
	if (.)
		piece.faith_credit_by = H.ckey
		piece.faith_credit_points = .
		faith_house_tended(H.religion, T)

// /obj/Destroy (objs.dm): a credited piece taken down takes its points back.
/obj/proc/faith_credit_take_back()
	if (!faith_credit_by || !faith_credit_points)
		return
	for (var/mob/living/human/H in human_mob_list)
		if (H.ckey == faith_credit_by && islist(H.faith_points) && isnum(H.faith_points["points"]))
			H.faith_points["points"] = max(0, H.faith_points["points"] - faith_credit_points)
			break
	faith_credit_by = null
	faith_credit_points = 0

// A wall repaired (wall_decay.dm): 1 point for each quarter of its health restored.
/proc/faith_house_repaired(mob/living/human/H, obj/covers/C, before)
	if (!istype(H) || !istype(C) || C.maxhealth <= 0 || !istext(H.religion))
		return 0
	var/turf/T = get_turf(C)
	if (!T || !faith_house_at(H.religion, T))
		return 0
	faith_house_tended(H.religion, T)
	var/quarters = round((C.health - before) / C.maxhealth * 4)
	return quarters > 0 ? H.faith_points_add(quarters, "You repair the house of worship") : 0

// A floor cleaned (turf.dm clean()): half a point for each mess cleared.
/proc/faith_house_cleaned(mob/living/human/H, turf/T, messes)
	if (!istype(H) || !T || messes <= 0 || !istext(H.religion) || !faith_house_at(H.religion, T))
		return 0
	faith_house_tended(H.religion, T)
	return H.faith_points_add(messes * 0.5, "You clean the house of worship")

// religions.dm faith_appoint(): a novice needs 25 points to join the clergy, unless the head waives it.
/mob/living/human/proc/faith_points_ready_for_clergy(mob/living/human/M)
	var/points = M.faith_points_now()
	if (points >= FAITH_POINTS_NOVICE)
		return TRUE
	return WWinput(src, "[M.real_name] has [points] of the [FAITH_POINTS_NOVICE] faith points a novice needs to join the clergy. Waive it?", "Appoint clergy", "No", list("Yes", "No")) == "Yes"

/proc/faith_givers_lines(list/F)
	. = list()
	if (!islist(F["givers"]))
		return
	for (var/title in list("Pillar of the faith", "Patron", "Benefactor"))
		var/list/names = list()
		for (var/account in F["givers"])
			var/list/row = F["givers"][account]
			if (faith_points_title(row["points"]) == title)
				names += html_encode(row["name"])
		if (names.len)
			. += "[title]s: [jointext(names, ", ")]"

// ---- The offering box -------------------------------------------------------------------

/obj/structure/faith_offering_box
	name = "offering box"
	desc = "A box for offerings to a faith's house of worship. Fit a lock to keep its lid shut."
	icon = 'icons/obj/holy_sites.dmi'
	icon_state = "offering_box"
	anchored = TRUE
	density = FALSE
	flammable = TRUE
	breakable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	health = 80
	maxhealth = 80
	var/religion = null // saved
	var/datum/lock/fitted_lock = null // saved: fitted_locks.dm
	var/tmp/image/lock_image = null

/obj/structure/faith_offering_box/after_load()
	..()
	host_lock_overlay(src)

/obj/structure/faith_offering_box/Destroy()
	var/turf/T = get_turf(src)
	if (T)
		for (var/obj/item/I in contents.Copy())
			I.forceMove(T)
	return ..()

/obj/structure/faith_offering_box/examine(mob/user)
	..()
	lock_examine(src, user)

/obj/structure/faith_offering_box/lock_host_lock()
	return fitted_lock

/obj/structure/faith_offering_box/lock_host_set(datum/lock/L)
	fitted_lock = L
	host_lock_overlay(src)

/obj/structure/faith_offering_box/lock_host_refusal(kind)
	return null

/obj/structure/faith_offering_box/verb/work_lock()
	set name = "Lock or Unlock"
	set category = null
	set src in view(1)
	lock_verb_use(src, usr)

/obj/structure/faith_offering_box/verb/take_off_lock()
	set name = "Remove Lock"
	set category = null
	set src in view(1)
	if (ishuman(usr) && !usr.incapacitated() && usr.Adjacent(src))
		remove_lock(src, usr)

// Only round maps gate opening by faith rank; persistent worlds use physical locks.
/obj/structure/faith_offering_box/proc/offering_box_membership_gate()
	return !real_life_parity_world()

/obj/structure/faith_offering_box/attackby(obj/item/I, mob/living/human/user)
	if (!istype(user))
		return ..()
	if (lock_attackby(src, I, user))
		return TRUE
	if (user.a_intent == I_HARM)
		weapon_structure_damage(I, user, flammable ? 1 : 0.25, 0.5, 'sound/effects/wood_cutting.ogg')
		return TRUE
	if (is_tool(I, TOOL_WRENCH) || is_tool(I, TOOL_HAMMER))
		if (fitted_lock && fitted_lock.blocks())
			to_chat(user, SPAN_WARNING("\The [src] is locked."))
			return TRUE
		return ..()
	if (!religion && istext(user.religion) && user.religion != "none" && (user.faith_rank_now() in list("clergy", "head")))
		religion = user.religion
		name = "offering box of [religion]"
		to_chat(user, SPAN_NOTICE("You set the box out for offerings to [religion]."))
		return TRUE
	var/value = faith_offering_value(I)
	var/is_alms = faith_alms_item_ok(I)
	if (!religion || (value <= 0 && !is_alms))
		if (religion && istype(I, /obj/item/stack/money))
			to_chat(user, SPAN_WARNING("Only metal coins or precious metals can be placed in \the [src]."))
			return TRUE
		return ..()
	user.drop_from_inventory(I)
	I.forceMove(src)
	user.visible_message(SPAN_NOTICE("[user] puts \the [I] into \the [src]."), SPAN_NOTICE("You put \the [I] into \the [src]."))
	return TRUE

/obj/structure/faith_offering_box/attack_hand(mob/living/human/user)
	if (!istype(user))
		return ..()
	if (fitted_lock && !lock_hand_access(src, user))
		to_chat(user, SPAN_WARNING("\The [src] is locked."))
		return
	if (offering_box_membership_gate() && (!religion || user.religion != religion || user.faith_rank_now() != "head"))
		return ..()
	if (!contents.len)
		to_chat(user, SPAN_NOTICE("\The [src] is empty."))
		return
	var/obj/item/I = contents[contents.len]
	I.forceMove(get_turf(src))
	user.put_in_hands(I)
	to_chat(user, SPAN_NOTICE("You take \the [I] from \the [src]."))

// Metal coins or precious metals, by their trade value (never fiat paper money).
/proc/faith_offering_value(obj/item/I)
	if (!istype(I))
		return 0
	if (istype(I, /obj/item/stack/money))
		var/obj/item/stack/money/M = I
		return M.is_metal_coin() ? M.amount * M.value : 0
	if (istype(I, /obj/item/stack/material/gold) || istype(I, /obj/item/stack/material/silver) || istype(I, /obj/item/stack/material/diamond))
		var/obj/item/stack/S = I
		return S.amount * 10
	return 0

// ---- Outgoing Alms (food, medicine, clothing only; 8 pts/day sub-cap) -----------------

/obj/structure/faith_offering_box/verb/give_alms()
	set name = "Give Alms"
	set category = null
	set src in view(1)
	if (!ishuman(usr) || usr.incapacitated() || !usr.Adjacent(src))
		return
	var/mob/living/human/giver = usr
	if (!religion || giver.religion != religion || !contents.len)
		to_chat(giver, SPAN_WARNING("There is nothing in \the [src] to give as alms."))
		return
	if (fitted_lock && !lock_hand_access(src, giver))
		to_chat(giver, SPAN_WARNING("\The [src] is locked."))
		return
	var/list/targets = list()
	for (var/mob/living/human/M in orange(3, src))
		if (faith_alms_eligible_recipient(giver, M))
			targets[M.real_name] = M
	if (!targets.len)
		to_chat(giver, SPAN_NOTICE("No hungry, hurt, or newly arrived person stands nearby."))
		return
	var/pick_name = WWinput(giver, "Give alms to whom?", "Give Alms", "Cancel", list("Cancel") + targets)
	if (pick_name == "Cancel" || !(pick_name in targets))
		return
	if (QDELETED(src) || QDELETED(giver) || giver.incapacitated() || !giver.Adjacent(src))
		return
	if (fitted_lock && !lock_hand_access(src, giver))
		to_chat(giver, SPAN_WARNING("\The [src] is locked."))
		return
	var/mob/living/human/recipient = targets[pick_name]
	if (QDELETED(recipient) || get_dist(src, recipient) > 3)
		return
	var/obj/item/chosen = null
	for (var/obj/item/I in contents)
		if (faith_alms_item_ok(I))
			chosen = I
			break
	if (!chosen || chosen.loc != src)
		to_chat(giver, SPAN_WARNING("Alms must be food, medicine, or clothing."))
		return
	faith_alms_give(src, giver, recipient, chosen)

// Outgoing alms: food, medicine, or clothing only (never coins or valuables).
/proc/faith_alms_item_ok(obj/item/I)
	if (!istype(I) || istype(I, /obj/item/stack/money))
		return FALSE
	return istype(I, /obj/item/weapon/reagent_containers/food) || istype(I, /obj/item/stack/medical) || istype(I, /obj/item/clothing)

/proc/faith_alms_eligible_recipient(mob/living/human/giver, mob/living/human/recipient)
	if (!istype(giver) || !istype(recipient) || giver == recipient || recipient.stat != CONSCIOUS)
		return FALSE
	if (!giver.ckey || !recipient.ckey || giver.ckey == recipient.ckey)
		return FALSE
	if (giver.client && recipient.client)
		if (giver.client.computer_id && giver.client.computer_id == recipient.client.computer_id)
			return FALSE
		if (giver.client.address && giver.client.address == recipient.client.address)
			return FALSE
	var/hungry = recipient.calories < CALORIE_LOW
	var/hurt = (recipient.getBruteLoss() + recipient.getBurnLoss()) >= 20
	var/newcomer = recipient.offering_played < 7200
	return hungry || hurt || newcomer

/proc/faith_alms_cd_set(list/F, recipient_ckey)
	var/list/AC = islist(F["alms_cd"]) ? F["alms_cd"] : list()
	if (isnum(AC[recipient_ckey]) && world.realtime - AC[recipient_ckey] < FAITH_ALMS_CD)
		return FALSE
	AC[recipient_ckey] = world.realtime
	F["alms_cd"] = AC
	return TRUE

/proc/faith_alms_give(obj/structure/faith_offering_box/box, mob/living/human/giver, mob/living/human/recipient, obj/item/I)
	if (!istype(box) || !faith_alms_item_ok(I) || !faith_alms_eligible_recipient(giver, recipient))
		return FALSE
	var/list/F = faith_get(box.religion)
	if (!F)
		return FALSE
	if (islist(F["alms_cd"]) && isnum(F["alms_cd"][recipient.ckey]) && world.realtime - F["alms_cd"][recipient.ckey] < FAITH_ALMS_CD)
		to_chat(giver, SPAN_NOTICE("[recipient.real_name] has already received alms today."))
		return FALSE
	if (!islist(giver.faith_points) || giver.faith_points["faith"] != giver.religion)
		giver.faith_points = list("faith" = giver.religion, "points" = 0, "day" = 0, "today" = 0)
	var/day = round(world.realtime / FAITH_DAY_DS)
	if (giver.faith_points["alms_day"] != day)
		giver.faith_points["alms_day"] = day
		giver.faith_points["alms_today"] = 0
	if (giver.faith_points["alms_today"] >= FAITH_ALMS_DAILY)
		to_chat(giver, SPAN_NOTICE("You have reached today's alms credit limit."))
		return FALSE
	if (!faith_change(box.religion, /proc/faith_alms_cd_set, recipient.ckey))
		return FALSE
	I.forceMove(get_turf(recipient))
	recipient.put_in_hands(I)
	giver.faith_points["alms_today"] += 1
	giver.faith_points_add(1, "You give alms from the chest")
	giver.visible_message(SPAN_NOTICE("[giver] gives \the [I] to [recipient] as alms."), SPAN_NOTICE("You give \the [I] to [recipient] as alms."))
	return TRUE

// ---- Escrowed Sanctuary Cornerstones --------------------------------------------------

/obj/structure/sanctuary_cornerstone
	name = "sanctuary cornerstone"
	desc = "A dressed foundation stone marking ground pledged to a new house of worship."
	icon = 'icons/obj/holy_sites.dmi'
	icon_state = "menhir"
	anchored = TRUE
	density = FALSE
	breakable = TRUE
	health = 100
	maxhealth = 100
	var/religion = null     // saved
	var/founder_ckey = null // saved
	var/escrow_points = 0   // saved
	var/placed_at = 0       // saved

/obj/structure/sanctuary_cornerstone/Destroy()
	if (religion && founder_ckey && escrow_points > 0)
		faith_cornerstone_clawback(religion, faith_house_land(), founder_ckey, escrow_points)
	return ..()

/proc/faith_cornerstone_set(list/F, land, list/row)
	var/list/CS = islist(F["cornerstones"]) ? F["cornerstones"] : list()
	if (row)
		if (land in CS)
			return FALSE
		CS[land] = row
	else
		if (!(land in CS))
			return FALSE
		CS -= land
	F["cornerstones"] = CS
	return TRUE

/mob/living/human/proc/faith_place_cornerstone()
	if (!istext(religion) || religion == "none" || !ckey || !(faith_rank_now() in list("clergy", "head")))
		to_chat(src, SPAN_WARNING("Only clergy of a faith may lay a sanctuary cornerstone."))
		return null
	var/land = faith_house_land()
	var/list/F = faith_get(religion)
	if (islist(F) && islist(F["cornerstones"]) && (land in F["cornerstones"]))
		to_chat(src, SPAN_WARNING("Your faith already has an active cornerstone in this region."))
		return null
	var/escrow = min(10, faith_points_now())
	var/turf/T = get_turf(src)
	for (var/obj/structure/altar/OA in range(6, T))
		if (OA.religion && OA.religion != "none" && OA.religion != religion)
			to_chat(src, SPAN_WARNING("Another faith's altar stands too close to lay a cornerstone here."))
			return null
	for (var/obj/structure/sanctuary_cornerstone/OC in range(6, T))
		if (OC.religion && OC.religion != religion)
			to_chat(src, SPAN_WARNING("Another faith's cornerstone stands too close to lay one here."))
			return null
	var/list/row = list("x" = T.x, "y" = T.y, "z" = T.z, "by" = ckey, "points" = escrow, "at" = world.realtime)
	if (!faith_change(religion, /proc/faith_cornerstone_set, land, row))
		return null
	if (escrow > 0 && islist(faith_points))
		faith_points["points"] = max(0, faith_points["points"] - escrow)
	var/obj/structure/sanctuary_cornerstone/S = new(T)
	S.religion = religion
	S.founder_ckey = ckey
	S.escrow_points = escrow
	S.placed_at = world.realtime
	S.name = "cornerstone of [religion]"
	visible_message(SPAN_NOTICE("[src] lays a cornerstone for [religion]."))
	return S

/proc/faith_cornerstone_vest(religion, land)
	var/list/F = faith_get(religion)
	if (!islist(F) || !islist(F["cornerstones"]) || !(land in F["cornerstones"]))
		return FALSE
	var/list/C = F["cornerstones"][land]
	if (!islist(C) || world.realtime - C["at"] > FAITH_CORNERSTONE_WINDOW)
		return FALSE
	var/refund = isnum(C["points"]) ? C["points"] : 0
	var/by = C["by"]
	var/turf/ST = locate(C["x"], C["y"], C["z"])
	if (!faith_change(religion, /proc/faith_cornerstone_set, land, null))
		return FALSE
	if (ST)
		for (var/obj/structure/sanctuary_cornerstone/S in ST) // any storey
			if (S.religion == religion && S.founder_ckey == by)
				S.escrow_points = 0
	for (var/mob/living/human/H in human_mob_list)
		if ((H.persistence_owner_ckey || H.ckey) == by && H.religion == religion)
			H.faith_points_add(refund + 5, "Your sanctuary cornerstone is consecrated", past_cap = TRUE)
			break
	return TRUE

/proc/faith_cornerstone_clawback(religion, land, founder_ckey, escrow_points)
	var/list/F = faith_get(religion)
	if (islist(F) && islist(F["cornerstones"]) && (land in F["cornerstones"]))
		var/list/C = F["cornerstones"][land]
		if (islist(C) && C["by"] == founder_ckey)
			faith_change(religion, /proc/faith_cornerstone_set, land, null)
	for (var/mob/living/human/H in human_mob_list)
		if ((H.persistence_owner_ckey || H.ckey) == founder_ckey && islist(H.faith_points) && isnum(H.faith_points["points"]))
			H.faith_points["points"] = max(0, H.faith_points["points"] - min(escrow_points, 5))
			break
	return TRUE

#undef FAITH_HOUSE_MAX_TILES
#undef FAITH_HOUSE_OPEN_RANGE
#undef FAITH_HOUSE_OPEN_CLEAN_RANGE
#undef FAITH_HOUSE_NEGLECT
#undef FAITH_HOUSE_RESURVEY
#undef FAITH_HOUSE_FORGET
#undef FAITH_HOUSE_MAX
#undef FAITH_POINTS_DAILY
#undef FAITH_ALMS_DAILY
#undef FAITH_ALMS_CD
#undef FAITH_CORNERSTONE_WINDOW
#undef FAITH_POINTS_TILE_DAYS
#undef FAITH_POINTS_NOVICE
#undef FAITH_WEEK_DS
#undef FAITH_DAY_DS
