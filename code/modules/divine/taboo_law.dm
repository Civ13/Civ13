// ============================================================
// Taboo and the law (taboo magic plan, PR 9). Hidden mechanic: keep it out
// of changelog lines, the wiki and the public Crafting Atlas.
// ------------------------------------------------------------
// - Seal: a warded sentence bane (faction_magic_law.dm, "seal"). While the
//   convict stands in the reach of the court's repository, their taboo powers
//   and passives fail (taboo_has(), taboo_powers.dm). Same 7-day cap and
//   repository draw as the other banes; never a nation's effect.
// - Breaking a sworn deed (Broken Vow): a court orders distraint on a debtor's
//   unpaid judgment (faction_civil.dm), or someone serving a custody sentence
//   leaves every land of the court that sentenced them (faction_custody.dm).
// - Already in place: Refuse the end yields to a court's death mark
//   (taboo_powers.dm), False allegiance never passes a goods ban
//   (faction_magic_law.dm), and no taboo power hides crime signals.
// ============================================================

/mob/living/human
	var/tmp/taboo_sealed = FALSE     // set each minute by justice_magic_tick() while a Seal holds here
	var/tmp/taboo_fled_from = null   // the court whose served sentence this body last fled

// A judgment defaulted or a sentence fled.
/proc/taboo_on_sworn_broken(mob/living/human/H, occasion)
	if (!istype(H) || !istext(occasion))
		return FALSE
	return taboo_record_act(H, "sworn_deed", null, occasion) // taboo_core.dm

// Each minute of a custody sentence (justice_custody_tick()): out of every
// land the court binds, unheld, the sentence is fled.
/proc/taboo_custody_check(mob/living/human/H)
	if (!istype(H) || H.justice_custody_kind != "sentence" || !istext(H.justice_custody_court))
		return
	var/court = H.justice_custody_court
	if (H.taboo_fled_from == court || H.handcuffed || H.legcuffed || H.buckled)
		return
	var/turf/T = get_turf(H)
	if (!T || (court in justice_courts_at(T))) // faction_law_books.dm
		return
	H.taboo_fled_from = court
	taboo_on_sworn_broken(H, "fled:[court]:[round(world.realtime / 864000)]")
