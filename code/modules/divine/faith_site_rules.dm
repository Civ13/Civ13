// ============================================================
// Holy sites and the god (clergy rebuild, PR 9).
// Hidden mechanic: keep it out of changelog lines, the wiki and the public
// Crafting Atlas.
// ------------------------------------------------------------
// A god may name the kinds of holy site its followers worship at (Set
// requirements > "Worship only at"), a light rule that counts towards
// strictness like the other follower rules: a follower who takes part in
// worship at another kind of site breaks it for the day.
//
// The prayer wheel is private prayer: turning it once a day counts for the
// wheel's standing and feeds the faith's temple in this land a little, when a
// god has taken the faith up and the wheel is dedicated to that god.
// ============================================================

#define FAITH_WHEEL_FEED 5

/proc/faith_site_kinds()
	return list("altars", "standing stones", "groves", "springs and wells", "caves", "totems and idols", "statues", "fire altars", "household shrines", "stupas", "wayside crosses", "prayer wheels")

/proc/faith_site_catalogue()
	return list(
		"site_types" = list("kind" = "Devotion", "text" = "Worship only at", "weight" = 1, "scope" = "follower", "choices" = faith_site_kinds(), "many" = TRUE),
	)

// A follower who worships at a kind of site the god has not named breaks the rule.
/mob/living/human/proc/faith_site_rule_note(obj/structure/altar/A)
	if (!istype(A))
		return FALSE
	var/list/rules = god_conduct_rules() // god_might.dm
	if (!rules || !("site_types" in rules))
		return FALSE
	var/list/allowed = rules["site_types"]
	if (islist(allowed) && (A.faith_site_kind() in allowed))
		return FALSE
	faith_break("site_types")
	return TRUE

// faith_holy_sites.dm: once a day for each person who turns the wheel.
/mob/living/human/proc/faith_wheel_turned(obj/structure/altar/A)
	faith_site_rule_note(A)
	if (!A.arcane_altar_live())
		return 0
	return faith_temple_from(A, magic_era_power(FAITH_WHEEL_FEED * A.arcane_altar_percent() / 100), "worship") // faith_temples.dm

#undef FAITH_WHEEL_FEED
