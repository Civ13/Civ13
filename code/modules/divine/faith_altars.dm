// ============================================================
// Faith altars in the one altar system (clergy rebuild, PR 5).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// A crafted faith altar is an arcane altar surface like any table, but it
// belongs to its faith: while a god has taken the faith up, the altar is
// dedicated to that god, starting one standing step up from a plain table
// (Kept), and no magic user can dedicate it to another god or let it go.
// When the god lets the faith go, the dedication ends with it. An altar of no
// faith is an ordinary surface.
//
// A worship session (faith_worship.dm) at an altar whose faith a god has taken
// up counts as altar worship for every attendee, and each attending follower
// of that god feeds the emptiest of their tied repositories of the god
// (source "worship"), scaled by the altar's standing and the land's era.
// Novices give double.
// ============================================================

#define FAITH_ALTAR_KEPT_DAYS 5           // arcane_altar_thresholds: days of worship for Kept
#define FAITH_WORSHIP_FEED 20             // charge per attending follower at a Hallowed altar

// A faith altar's dedication is the faith's, not a magic user's.
/obj/proc/arcane_altar_fixed()
	return FALSE

/obj/structure/altar/arcane_altar_fixed()
	return istext(religion) && religion != "none"

/obj/structure/altar/arcane_altar_live()
	if (arcane_altar_fixed())
		faith_altar_follow()
	return ..()

// Keeps the dedication in step with the god of the altar's faith.
/obj/structure/altar/proc/faith_altar_follow()
	var/god = faith_god_of(religion) // faith_gods.dm
	if (!god)
		if (arcane_altar_deity)
			arcane_altar_end()
		return
	if (arcane_altar_deity == god && arcane_altar_spot == arcane_spot_key())
		return
	arcane_altar_end()
	if (!arcane_altar_surface(src))
		return
	arcane_altar_deity = god
	arcane_altar_spot = arcane_spot_key()
	arcane_altar_since = world.realtime
	arcane_altar_last = world.realtime
	arcane_altar_days = FAITH_ALTAR_KEPT_DAYS

// Called by faith_hold_worship (faith_worship.dm) after a session.
/mob/living/human/proc/faith_god_worship(obj/structure/altar/A, list/attendees, weight)
	if (!istype(A) || QDELETED(A))
		return 0
	var/god = A.arcane_altar_live()
	if (!god || god != faith_god_of(A.religion))
		return 0
	var/percent = A.arcane_altar_percent()
	. = 0
	for (var/mob/living/human/M in attendees)
		A.arcane_altar_worship(M)
		M.faith_note_worship() // god_might.dm
		M.faith_site_rule_note(A) // faith_site_rules.dm
		if (divine_book_key(M.divine_patron) != god || !M.magic_allowed() || M.faith_god_dormant())
			continue
		var/obj/target = null
		for (var/obj/R in M.magic_registered_repositories())
			if (R.magic_repo_deity == god && (!target || R.magic_repo_charge < target.magic_repo_charge))
				target = R
		if (!target)
			continue
		var/amount = FAITH_WORSHIP_FEED * (M.faith_rank_now() == "novice" ? 2 : 1) * percent / 100
		. += ward_refill(target, round(magic_era_power(amount), 1), "worship", M)
	if (faith_sanctified()) // faith_sanctity.dm: only a sanctified leader's worship feeds the temple
		. += faith_temple_worship(A, weight) // faith_temples.dm
	if (.)
		log_game("Worship of [A.religion] at [A.x],[A.y],[A.z] fed [.] charge to repositories of [god].")

#undef FAITH_ALTAR_KEPT_DAYS
#undef FAITH_WORSHIP_FEED
