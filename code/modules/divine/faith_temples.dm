// ============================================================
// Temples (clergy rebuild, PR 6).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// A temple is a repository standing on or within 3 tiles of a faith altar,
// kept by a follower of the faith who holds the repository grant. The keeper
// marks it at the altar (Tend an Altar > Make this the faith's temple); a
// faith has at most one temple in each land, recorded in the faith registry
// with its tier. The mark is a repository field, so the move rite carries it
// into something greater and the temple keeps its id.
//
// Worship sessions, rites and offerings at the faith's altars, burial mounds
// raised over its members and feasts its members hold, all in this land, feed
// the temple (through ward_refill, under the usual daily caps). Breaking a
// faith altar near the temple drains it and, for anyone outside the faith, is
// the desecration of an altar. Totems, totem poles and religious statues
// near a faith altar whose faith a god has taken up can hold a repository of
// every tier, so the old totem bonus becomes a choice of form. The god's
// Faiths page lists each faith's temples and their tiers.
// ============================================================

#define FAITH_TEMPLE_RANGE 3
#define FAITH_TEMPLE_WORSHIP 10           // per unit of session weight at a Hallowed altar
#define FAITH_TEMPLE_BURIAL 30
#define FAITH_TEMPLE_FEAST 20
#define FAITH_TEMPLE_DESECRATE 0.15       // share of capacity a broken faith altar drains
#define FAITH_TEMPLE_LANDS 40

/obj/var/magic_repo_temple = null // saved: the faith this repository is the temple of; moves with the repository

/obj/structure/religious/grave/var/faith_temple_fed = FALSE // saved: a mound here already fed a temple

// The land a temple record belongs to.
/proc/faith_temple_land()
	var/region = magic_region_here()
	return region ? region : "here"

// Registry: F["temples"] = land -> list("id", "tier", "name").
/proc/faith_clean_temples(list/F, list/clean)
	if (!islist(F["temples"]))
		return
	var/list/temples = list()
	for (var/land in F["temples"])
		var/list/row = F["temples"][land]
		if (temples.len >= FAITH_TEMPLE_LANDS || !istext(land) || length(land) > 32 || !islist(row) || !istext(row["id"]) || length(row["id"]) > 32)
			continue
		var/tier = isnum(row["tier"]) ? clamp(round(row["tier"]), 1, 5) : 1
		var/name = istext(row["name"]) && length(row["name"]) <= 64 ? row["name"] : "temple"
		temples[land] = list("id" = row["id"], "tier" = tier, "name" = name)
	if (temples.len)
		clean["temples"] = temples

/proc/faith_temple_set(list/F, land, obj/R)
	var/list/temples = islist(F["temples"]) ? F["temples"] : list()
	if (R)
		temples[land] = list("id" = R.magic_repo_id, "tier" = R.magic_repo_tier, "name" = "[R.name]")
	else
		temples -= land
	F["temples"] = temples
	return TRUE

// The faith's temple in this land, or null.
/proc/faith_temple_here(name)
	var/god = faith_god_of(name) // faith_gods.dm
	var/list/F = faith_get(name)
	if (!god || !F || !islist(F["temples"]))
		return null
	var/land = faith_temple_land()
	var/list/row = F["temples"][land]
	if (!islist(row))
		return null
	var/obj/R = magic_repo_find(row["id"])
	if (!R || R.magic_repo_temple != name || R.magic_repo_deity != god || !R.magic_repo_finished())
		if (!R || R.magic_repo_temple != name)
			faith_change(name, /proc/faith_temple_set, land, null)
		return null
	if (row["tier"] != R.magic_repo_tier || row["name"] != "[R.name]")
		faith_change(name, /proc/faith_temple_set, land, R)
	return R.magic_repo_dormant() ? null : R

// Feeds the faith's temple here. Returns what was added.
/proc/faith_temple_feed(name, amount, source, obj/except = null)
	if (!istext(name) || name == "none" || !isnum(amount) || amount < 1)
		return 0
	var/obj/R = faith_temple_here(name)
	if (!R || R == except)
		return 0
	amount *= faith_stain_feed_mult(name) // faith_sanctity.dm
	amount *= 1 + 0.1 * max(0, faith_house_grade(name)) // faith_houses.dm: a finer house feeds its temple more
	. = ward_refill(R, round(amount, 1), source)
	if (.)
		log_game("The temple of [name] ([R.magic_repo_id]) took [.] charge from [source].")

// A follower's act at an altar of their faith's god feeds the faith's temple.
/mob/living/human/proc/faith_temple_from(obj/altar, amount, source, obj/except = null)
	var/god = altar ? altar.arcane_altar_live() : null
	if (!god || !istext(religion) || faith_god_of(religion) != god || !faith_may_worship())
		return 0
	return faith_temple_feed(religion, amount, source, except)

// ---- Marking a temple ------------------------------------------------------------

// Repositories this character keeps that could become the temple at this altar.
/mob/living/human/proc/faith_temple_candidates(obj/structure/altar/A)
	. = list()
	if (!istype(A) || !A.arcane_altar_fixed() || A.religion != religion || !A.faith_site_temple_ok() || !magic_has_grant() || faith_god_dormant() || !faith_may_worship())
		return
	var/god = A.arcane_altar_live()
	if (!god || divine_book_key(divine_patron) != god)
		return
	for (var/obj/R in range(FAITH_TEMPLE_RANGE, A))
		if (R.magic_repo_finished() && R.magic_repo_deity == god && !R.magic_repo_temple && R.magic_repo_is_keeper(src) && !R.magic_repo_dormant())
			. += R

/mob/living/human/proc/faith_temple_options(obj/O)
	. = list()
	var/obj/structure/altar/A = O
	if (!istype(A) || !A.arcane_altar_fixed() || A.religion != religion)
		return
	var/obj/T = faith_temple_here(religion)
	if (T && T.magic_repo_is_keeper(src))
		. += "Release the faith's temple"
	else if (!T && faith_temple_candidates(A).len)
		. += "Make this the faith's temple"

/mob/living/human/proc/faith_temple_mark(obj/structure/altar/A)
	var/list/found = faith_temple_candidates(A)
	if (!found.len)
		to_chat(src, SPAN_WARNING("Nothing you keep stands near enough."))
		return FALSE
	if (faith_temple_here(religion))
		to_chat(src, SPAN_WARNING("The [religion] faith already has a temple in this land."))
		return FALSE
	var/list/named = list()
	for (var/obj/R in found)
		named["[R.name] ([R.magic_repo_id])"] = R
	var/obj/R = named.len == 1 ? named[named[1]] : named[player_input(src, "Which one becomes the temple?", "Temple", null, "anything", named, TRUE)]
	if (!R || !(R in faith_temple_candidates(A)) || faith_temple_here(religion))
		return FALSE
	R.magic_repo_temple = religion
	faith_change(religion, /proc/faith_temple_set, faith_temple_land(), R)
	A.arcane_altar_worship(src)
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("You consecrate \the [R] to the [religion] faith. What its people do here will reach it.")))
	faith_god_tell(R.magic_repo_deity, "[real_name] made \the [R] the temple of [religion] in [faith_temple_land()].")
	log_game("[key_name(src)] made repository [R.magic_repo_id] the temple of [religion] in [faith_temple_land()].")
	return TRUE

/mob/living/human/proc/faith_temple_release()
	var/obj/R = faith_temple_here(religion)
	if (!R || !R.magic_repo_is_keeper(src))
		return FALSE
	if (WWinput(src, "Release \the [R] from being the [religion] faith's temple?", "Temple", "No", list("Yes", "No")) != "Yes")
		return FALSE
	if (QDELETED(R) || R.magic_repo_temple != religion)
		return FALSE
	R.magic_repo_temple = null
	faith_change(religion, /proc/faith_temple_set, faith_temple_land(), null)
	to_chat(src, SPAN_NOTICE("\The [R] is no longer the faith's temple."))
	log_game("[key_name(src)] released repository [R.magic_repo_id] from being the temple of [religion].")
	return TRUE

// ---- Forms --------------------------------------------------------------------

// Totems, totem poles and religious statues near a faith altar whose faith a
// god has taken up can hold a repository of every tier (repository_tiers.dm).
/proc/faith_temple_form(obj/O)
	if (!istype(O, /obj/structure/religious/totem) && !istype(O, /obj/structure/religious/totem_pole) \
		&& !istype(O, /obj/structure/religious/monument) && !istype(O, /obj/structure/religious/statue))
		return FALSE
	if (!isturf(O.loc))
		return FALSE
	for (var/turf/T in range(FAITH_TEMPLE_RANGE, O)) // by turf: range() skips an altar still hidden while it is set up
		for (var/obj/structure/altar/A in storey_contents(T, O))
			if (A.arcane_altar_fixed() && A.arcane_altar_live())
				return TRUE
	return FALSE

// ---- What feeds it ---------------------------------------------------------------

// stone_age_rites.dm: a burial mound raised over a member of a faith.
/obj/structure/religious/grave/proc/faith_temple_burial(mob/user)
	if (faith_temple_fed)
		return 0
	for (var/mob/living/human/H in contents)
		if (!istext(H.religion) || H.religion == "none")
			continue
		var/added = faith_temple_feed(H.religion, magic_era_power(FAITH_TEMPLE_BURIAL), "rite")
		if (added)
			faith_temple_fed = TRUE
		return added
	return 0

// stone_age_rites.dm: a feast held by a member of a faith.
/proc/faith_temple_feast(mob/living/human/host, list/people)
	if (!istype(host) || !istext(host.religion) || host.religion == "none" || !host.faith_may_worship())
		return 0
	return faith_temple_feed(host.religion, magic_era_power(FAITH_TEMPLE_FEAST), "rite")

// faith_altars.dm: a worship session at an altar of the faith's god.
/proc/faith_temple_worship(obj/structure/altar/A, weight)
	return faith_temple_feed(A.religion, magic_era_power(FAITH_TEMPLE_WORSHIP * weight * A.arcane_altar_percent() / 100), "worship")

// religions.dm: a faith altar broken near the temple drains it.
/obj/structure/altar/proc/faith_altar_broken(mob/living/human/user)
	if (!arcane_altar_fixed() || !arcane_altar_live())
		return
	var/obj/R = faith_temple_here(religion)
	var/turf/here = get_turf(src)
	var/turf/there = R ? get_turf(R) : null
	if (R && here && there && here.z == there.z && !storey_blocks(src, R) && get_dist(here, there) <= FAITH_TEMPLE_RANGE)
		ward_drain(R, R.magic_repo_capacity * FAITH_TEMPLE_DESECRATE, user)
	var/excused = divine_altar_broken(user) // divine_holy_war.dm: ruin, war count or defiler mark
	if (!excused && istype(user) && user.religion != religion)
		taboo_record_act(user, "desecrate_altar", null, "altar:[arcane_spot_key()]") // taboo_core.dm
	log_game("[key_name(user)] broke an altar of [religion] at [arcane_spot_key()].")

// ---- The god's view ----------------------------------------------------------------

/proc/faith_temple_lines(name)
	. = list()
	var/list/F = faith_get(name)
	if (!F || !islist(F["temples"]))
		return
	for (var/land in F["temples"])
		var/list/row = F["temples"][land]
		. += "[html_encode(row["name"])] in [html_encode(land)] ([magic_repo_tier_name(row["tier"])])"

#undef FAITH_TEMPLE_RANGE
#undef FAITH_TEMPLE_WORSHIP
#undef FAITH_TEMPLE_BURIAL
#undef FAITH_TEMPLE_FEAST
#undef FAITH_TEMPLE_DESECRATE
#undef FAITH_TEMPLE_LANDS
