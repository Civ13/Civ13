// ============================================================
// Stations and the watch (docs/hull-ledger.md)
// ------------------------------------------------------------
// A hull is worked from places on her deck: the helm, the masts, the oars,
// the pumps, the anchor and the bow. Nothing here forces a crew to man them;
// it tells the helm who is where, and it pays a hand for standing in the bow.
//
// - Muster the watch: an option at the tiller that lists everyone aboard and
//   the station each stands at.
// - Lookout: someone on their feet in the bow of a boat or a ship under way
//   sees what lies on her course up to twelve tiles off, and calls it to the
//   crew when it is first sighted and again when it is close. Without a
//   lookout the crew learns of it only as she comes up on it.
//
// The lookout is stepped with the ledger, every half minute.
// ============================================================

// Tiles ahead a lookout sees, and the distance at which they call again.
#define WATCH_SIGHT 12
#define WATCH_CLOSE 4

/datum/hull_ledger
	// Tiles off the thing on her course was when the lookout last called it.
	var/tmp/sighted = 0

// TRUE when H can stand a watch: alive, awake and on their feet.
/// Returns TRUE when H is a living human who is standing.
/proc/watch_fit(mob/living/human/H)
	return istype(H) && !QDELETED(H) && !H.stat && !H.lying

// How far along her heading T lies: the larger, the nearer her bow.
/// Returns the coordinate of turf T measured along the hull's heading.
/datum/hull_ledger/proc/along(turf/T)
	switch (craft.body.heading())
		if (NORTH)
			return T.y
		if (SOUTH)
			return -T.y
		if (EAST)
			return T.x
		if (WEST)
			return -T.x
	return 0

// Where her foremost tiles lie, as along() counts it, or null.
/// Returns the furthest forward position of the hull along its heading, or null if unplaced.
/datum/hull_ledger/proc/bow_line()
	. = null
	if (!craft || !craft.body || !craft.body.placed())
		return
	for (var/turf/T in craft.body.cells())
		var/a = along(T)
		if (isnull(.) || a > .)
			. = a

// TRUE when T is in her bow: her two foremost rows, on either deck.
/// Returns TRUE when turf T is on deck and within the bow area. line is the bow line, computed if omitted.
/datum/hull_ledger/proc/in_bow(turf/T, line = null)
	if (!deck_holds(T))
		return FALSE
	if (isnull(line))
		line = bow_line()
	return !isnull(line) && along(T) >= line - 1

// The tiller she is steered from.
/// Returns the tiller at the hull's origin, or null.
/datum/hull_ledger/proc/helm()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B) || !B.placed())
		return null
	for (var/obj/structure/hull_tiller/T in locate(B.px, B.py, B.z)) // any storey: the helm is found by its craft
		if (T.craft == craft)
			return T
	return null

// TRUE when H is busy at the helm or an oar and so keeps no lookout.
/// Returns TRUE when H sits at a rowing bench or stands next to the tiller.
/datum/hull_ledger/proc/at_helm_or_oar(mob/living/human/H, obj/structure/hull_tiller/tiller)
	if (istype(H.buckled, /obj/structure/bed/chair/wood/rowing_bench))
		return TRUE
	if (craft && human_at_bridge_helm(H, craft))
		return TRUE
	return tiller && H.z == tiller.z && within_reach(H, tiller)

// TRUE when a hull of her size keeps a lookout at all.
/// Returns TRUE when this hull class keeps a lookout, which small boats do not.
/datum/hull_ledger/proc/keeps_lookout()
	return hull_class() != HULL_CLASS_SMALL

// Whoever keeps the lookout in her bow, or null.
/// Returns a fit crew member standing in the bow and not at the helm or an oar, or null.
/datum/hull_ledger/proc/lookout(list/aboard = null)
	if (!craft || !craft.body || !craft.body.placed() || !keeps_lookout())
		return null
	var/line = bow_line()
	var/obj/structure/hull_tiller/tiller = helm()
	if (!aboard)
		aboard = craft.body.aboard()
	for (var/mob/living/human/H in aboard)
		if (watch_fit(H) && !at_helm_or_oar(H, tiller) && (in_bow(get_turf(H), line) || istype(H.climbed_tree, /obj/structure/vehicleparts/movement/sail) || (locate(/obj/covers/repairedfloor/crows_nest) in get_turf(H))))
			return H
	return null

/// Returns effective lookout sight distance in tiles, boosted by masthead height and reduced by fog, storm or heavy sea spray.
/datum/hull_ledger/proc/effective_watch_sight(mob/living/human/lookout_mob, base_reach)
	var/reach = base_reach
	var/turf/at = lookout_mob ? get_turf(lookout_mob) : (craft?.centre())
	if (craft)
		reach += craft.aloft_reach()
	if (at)
		reach -= sea_murk_at(at)
	return clamp(round(reach), 3, base_reach + 8)

// What lies on her course within reach tiles: list(tiles off, what), or null
// when the water is clear. Writes nothing.
/// Looks ahead up to reach tiles for obstacles in the hull's path. Returns what blocks it, or null.
/datum/hull_ledger/proc/sight_ahead(reach = WATCH_SIGHT)
	var/datum/craft_body/B = craft ? craft.body : null
	var/turf/O = B && B.placed() ? B.origin() : null
	if (!O)
		return null
	var/heading = B.heading()
	var/free_course = craft.course_free()
	var/angle = free_course ? craft.course_way_angle() : 0
	var/dx = heading == EAST ? 1 : (heading == WEST ? -1 : 0)
	var/dy = heading == NORTH ? 1 : (heading == SOUTH ? -1 : 0)
	var/refusal_was = B.last_refusal
	var/last_tx = O.x
	var/last_ty = O.y
	. = null
	for (var/d = 1 to reach)
		var/tx = free_course ? round(O.x + sin(angle) * d) : (O.x + dx * d)
		var/ty = free_course ? round(O.y + cos(angle) * d) : (O.y + dy * d)
		if (tx == last_tx && ty == last_ty)
			continue
		last_tx = tx
		last_ty = ty
		if (!B.can_move_to(tx, ty, heading))
			var/what = B.last_refusal
			// The helm has no use for map coordinates.
			var/cut = findtext(what, " at ")
			if (cut)
				what = copytext(what, 1, cut)
			cut = findtext(what, " ahead")
			if (cut)
				what = copytext(what, 1, cut)
			. = list(d, what)
			break
	B.last_refusal = refusal_was

// One step of the lookout. TRUE when they called something.
/// Runs the lookout check while under way and warns when an obstacle is sighted. Returns TRUE on a sighting.
/datum/hull_ledger/proc/step_watch()
	if (!under_way() || craft.turning_to)
		sighted = 0
		return FALSE
	var/mob/living/human/H = lookout()
	if (!H)
		sighted = 0
		return FALSE
	var/list/seen = sight_ahead(effective_watch_sight(H, WATCH_SIGHT))
	if (!seen)
		sighted = 0
		return FALSE
	var/off = seen[1]
	var/call_it = !sighted || off > sighted || (off <= WATCH_CLOSE && sighted > WATCH_CLOSE)
	sighted = off
	if (!call_it)
		return FALSE
	craft.crew_message(SPAN_WARNING("<b>[H.name] calls from the bow:</b> [seen[2]], [off] tile\s ahead[off <= WATCH_CLOSE ? "! Stop her or turn her" : ""]."))
	return TRUE

// Where H stands on her, in words.
/// Returns text describing where H is stationed aboard, such as at the helm or at an oar.
/datum/hull_ledger/proc/station_of(mob/living/human/H, list/aboard, obj/structure/hull_tiller/tiller, line)
	if (!watch_fit(H))
		return "laid out on her deck"
	if (istype(H.buckled, /obj/structure/bed/chair/wood/rowing_bench))
		return "at an oar"
	if (tiller && H.z == tiller.z && within_reach(H, tiller))
		return "at the helm"
	if (keeps_lookout() && in_bow(get_turf(H), line))
		return "in the bow, keeping the lookout"
	for (var/atom/movable/A in aboard)
		if (A.z != H.z || !within_reach(A, H))
			continue
		if (istype(A, /obj/structure/vehicleparts/movement/sail))
			return "at a mast"
		if (istype(A, /obj/structure/cellar_pump))
			return "at a pump"
		if (istype(A, /obj/structure/hull_anchor))
			return "at the anchor"
	return "on deck"

// Everyone aboard and their station, for the helm.
/// Returns the muster text listing each crew member aboard and their station.
/datum/hull_ledger/proc/muster_text()
	if (!craft || !craft.body || !craft.body.placed())
		return "She is not afloat."
	var/list/aboard = craft.body.aboard()
	var/obj/structure/hull_tiller/tiller = helm()
	var/line = bow_line()
	var/list/lines = list()
	for (var/mob/living/human/H in aboard)
		if (H.stat == DEAD)
			continue
		lines += "[H.name]: [station_of(H, aboard, tiller, line)]"
	. = "<b>The watch of the [craft.name]</b>: [lines.len] aboard."
	for (var/text in lines)
		. += "<br>- [text]"
	if (keeps_lookout() && !lookout(aboard))
		. += "<br>Nobody keeps a lookout. A hand on their feet in her bow calls what lies ahead while she is under way."

#undef WATCH_SIGHT
#undef WATCH_CLOSE
