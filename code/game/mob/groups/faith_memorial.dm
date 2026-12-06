// Memorial funerals (docs/ritual-offering-plan.md, PR 6). Public religion.
// ------------------------------------------------------------
// A body offered at an altar (faith_offering.dm) keeps nothing for a burial to
// restore. Its memorial (offering_memorial, saved on the body) is buried
// instead, with the usual burial levels (death_burial.dm):
// - Plain burial: a faction member on another account fills a grave over it.
// - Burial with rites: clergy of the offered character's faith perform the
//   burial rite. The faith's temple is fed as by a rite, and each mourner of
//   the faith present (other accounts) gains a faith point.
// - Full funeral: the rite before at least 3 faction members, a mound or a
//   gravestone on the grave, and a feast nearby within a day. The temple is
//   fed again.
// The grave then names the offered character. Nothing returns to the account:
// no knowledge, no shorter loss, no revival. Each memorial is marked once.
// ============================================================

#define MEMORIAL_DAY 864000
#define MEMORIAL_MOURNERS 3
#define MEMORIAL_MOURNER_RANGE 7
#define MEMORIAL_FEAST_RANGE 20
#define MEMORIAL_TEMPLE_FEED 30

// The memorials of offered bodies this grave holds.
/obj/structure/religious/grave/proc/memorial_bodies()
	. = list()
	for (var/mob/living/human/H in burial_bodies()) // death_burial.dm
		if (H.offered_to_god && islist(H.offering_memorial))
			. += H

// Why this burier can't bury the memorial M, or null.
/proc/memorial_refusal(mob/living/human/user, list/M)
	if (!istype(user) || !islist(M))
		return "nothing"
	if (M["level"])
		return "already buried"
	if (!istext(M["faction"]) || M["faction"] == "none" || user.civilization != M["faction"])
		return "not of the faction"
	var/mine = user.client ? user.client.owner_key() : user.ckey
	if (!mine || burial_hash(mine) == M["account"])
		return "same account"
	return null

// burial_mark() (death_burial.dm): a filled grave buries the memorials in it.
/obj/structure/religious/grave/proc/memorial_mark(mob/living/human/user)
	. = 0
	for (var/mob/living/human/H in memorial_bodies())
		var/list/M = H.offering_memorial
		if (memorial_refusal(user, M))
			continue
		M["level"] = 1
		M["grave"] = "[x],[y],[z]"
		M["buried_at"] = world.realtime
		.++
		to_chat(user, SPAN_NOTICE("You lay [M["name"]] to rest. They gave themselves to [M["faith"]]."))
		log_game("[key_name(user)] buried the memorial of [M["name"]] at ([x],[y],[z]).")

// The memorials here that this clergy member may perform the burial rite for.
/obj/structure/religious/grave/proc/memorial_rite_bodies(mob/living/human/user)
	. = list()
	if (open || !istype(user) || !(user.faith_rank_now() in list("clergy", "head")) || !user.faith_may_worship())
		return
	for (var/mob/living/human/H in memorial_bodies())
		var/list/M = H.offering_memorial
		if (M["level"] == 1 && M["grave"] == "[x],[y],[z]" && M["faith"] == user.religion)
			. += H

// burial_rite() (death_burial.dm).
/obj/structure/religious/grave/proc/memorial_rite(mob/living/human/user)
	. = 0
	for (var/mob/living/human/H in memorial_rite_bodies(user))
		var/list/M = H.offering_memorial
		var/mourners = 0
		for (var/mob/living/human/P in range(MEMORIAL_MOURNER_RANGE, src))
			if (P.stat != CONSCIOUS || !P.client)
				continue
			if (P.civilization == M["faction"])
				mourners++
			if (P.religion == M["faith"] && burial_hash(P.client.owner_key()) != M["account"])
				P.faith_points_add(1, "You mourn [M["name"]], who gave themselves to [M["faith"]]") // faith_houses.dm
		M["level"] = 2
		M["mourners"] = mourners
		M["rite_at"] = world.realtime
		faith_temple_feed(M["faith"], magic_era_power(MEMORIAL_TEMPLE_FEED), "rite") // faith_temples.dm
		offering_memorial_honoured(M["faith"], 2) // offering_favour.dm
		.++
		log_game("[key_name(user)] performed the burial rite for the memorial of [M["name"]] at ([x],[y],[z]) before [mourners] mourner\s.")

// burial_feast() (death_burial.dm): a feast completes memorial funerals nearby.
/proc/memorial_feast(turf/here)
	. = 0
	if (!here)
		return
	for (var/obj/structure/religious/grave/G in range(MEMORIAL_FEAST_RANGE, here))
		if (G.open || !G.burial_marked_over())
			continue
		for (var/mob/living/human/H in G.memorial_bodies())
			var/list/M = H.offering_memorial
			if (M["level"] != 2 || !isnum(M["mourners"]) || M["mourners"] < MEMORIAL_MOURNERS || !isnum(M["rite_at"]) || world.realtime - M["rite_at"] > MEMORIAL_DAY)
				continue
			M["level"] = 3
			faith_temple_feed(M["faith"], magic_era_power(MEMORIAL_TEMPLE_FEED), "rite")
			offering_memorial_honoured(M["faith"], 3)
			.++
			log_game("A feast at ([here.x],[here.y],[here.z]) completed the funeral of the memorial of [M["name"]].")

// The grave's examine line (stone_age_rites.dm).
/obj/structure/religious/grave/proc/memorial_examine(mob/user)
	if (open)
		return
	for (var/mob/living/human/H in memorial_bodies())
		var/list/M = H.offering_memorial
		if (M["level"])
			to_chat(user, SPAN_NOTICE("Here lies [M["name"]], who gave themselves to [M["faith"]][M["level"] >= 3 ? ", honoured with a full funeral" : (M["level"] == 2 ? ", buried with rites" : "")]."))

#undef MEMORIAL_DAY
#undef MEMORIAL_MOURNERS
#undef MEMORIAL_MOURNER_RANGE
#undef MEMORIAL_FEAST_RANGE
#undef MEMORIAL_TEMPLE_FEED
