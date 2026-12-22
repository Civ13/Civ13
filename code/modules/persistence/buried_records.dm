// What a buried site gives those who study it rather than empty it, and how one
// site leads to the next (docs/buried-sites.md).
//
// - Records. A plan names the furnishings worth writing down (records). A scholar
//   beside one uses "Record a Find" with a pen and a sheet or a book, as for wild
//   things (research_tree/naturalist_finds.dm). It counts double, as a record from
//   an expedition does, once a book for each thing of each kind of site.
// - The next map. One find of each plan (clue) may hold a map of the same land
//   to a site of another kind.

#define BURIED_CLUE_CHANCE 50 // percent
#define BURIED_RECORDS_FOR_ACCOLADE 5

// Account = the things of this site it has recorded. Never saved: a restart starts the count again.
/obj/structure/loft_stairs/buried/var/tmp/list/recorded = null

/// Returns the discipline a written record of this piece belongs to, or null when it is not worth one.
/obj/structure/buried_piece/proc/record_discipline()
	var/datum/buried_plan/P = in_site ? buried_plan(in_site.plan_id) : null
	return P && P.records ? P.records[piece] : null

/// Returns the kind a record of this piece is kept as: the same for every site of its plan.
/obj/structure/buried_piece/proc/record_kind()
	return "buried:[in_site.plan_id]:[piece]"

/// Notes that H finished a record of this piece, for the accolade.
/obj/structure/buried_piece/proc/recorded_by(mob/living/human/H)
	if (!in_site || !H || !H.ckey)
		return
	LAZYINITLIST(in_site.recorded)
	var/list/mine = in_site.recorded[H.ckey]
	if (!mine)
		mine = list()
		in_site.recorded[H.ckey] = mine
	mine |= piece
	if (mine.len >= BURIED_RECORDS_FOR_ACCOLADE)
		accolade_meet_mob(H, "antiquary")

/obj/structure/buried_piece/examine(mob/user, distance = -1)
	. = ..()
	if (map && map.book_research_enabled() && record_discipline())
		to_chat(user, SPAN_NOTICE("It is worth recording: stand next to it with a pen and a blank sheet or a book, and use <b>Record a Find</b>."))

/// Returns a new map at T to a site other than P, or null when there is none this time.
/proc/buried_clue(turf/T, datum/buried_plan/P)
	return prob(BURIED_CLUE_CHANCE) ? ruin_map_issue(T, null, FALSE, P.id) : null

#undef BURIED_CLUE_CHANCE
#undef BURIED_RECORDS_FOR_ACCOLADE
