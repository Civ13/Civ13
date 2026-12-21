// Military bridging (Val, 2026-11-30): the floating and prefabricated
// bridges of the Second World War, built on the modern bridge decks
// (bridges.dm), so roads, vehicles and track use them like any deck.
//
// - Pontoon section (Mechanized Warfare): a steel boat with its roadway,
//   floated into place on any water in a few seconds and taken up as fast.
// - Bailey bridge set (Mechanized Warfare): prefabricated steel panels that
//   are pushed out across a gap in one go: from the bank, it spans up to
//   BAILEY_MAX_SPAN tiles of water to the far bank, which must be in reach.
//   Each tile taken apart comes back as a single Bailey section that lays one
//   tile like any span.

#define PONTOON_BUILD_TIME 30
#define BAILEY_SECTION_BUILD_TIME 60
#define BAILEY_LAUNCH_TIME 150
#define BAILEY_MAX_SPAN 6

/obj/covers/bridge/pontoon
	name = "pontoon bridge"
	desc = "A roadway of steel and timber laid across pontoon boats. Vehicles drive across it; a hammer takes a section up again."
	icon = 'icons/obj/military_bridges.dmi'
	icon_state = "pontoon_deck"
	base_icon_state = "pontoon_deck"
	health = 250
	span_type = /obj/item/weapon/bridge_span/pontoon

/obj/covers/bridge/bailey
	name = "Bailey bridge"
	desc = "Prefabricated steel truss panels pinned together over a deck of steel plates. Vehicles and track can cross it; a hammer takes it apart one section at a time."
	icon = 'icons/obj/military_bridges.dmi'
	icon_state = "bailey_deck"
	base_icon_state = "bailey_deck"
	health = 400
	span_type = /obj/item/weapon/bridge_span/bailey

/obj/item/weapon/bridge_span/pontoon
	name = "pontoon section"
	desc = "A folded steel pontoon boat with its roadway. Use it on the water in front of you to float a section of bridge in seconds."
	icon = 'icons/obj/military_bridges.dmi'
	icon_state = "pontoon_section"
	deck_type = /obj/covers/bridge/pontoon
	build_time = PONTOON_BUILD_TIME

/obj/item/weapon/bridge_span/bailey
	name = "Bailey bridge section"
	desc = "One prefabricated steel truss panel and its deck plates. Use it on the water in front of you to lay one tile of Bailey bridge."
	icon = 'icons/obj/military_bridges.dmi'
	icon_state = "bailey_section"
	deck_type = /obj/covers/bridge/bailey
	build_time = BAILEY_SECTION_BUILD_TIME

/obj/item/weapon/bridge_span/bailey_set
	name = "Bailey bridge set"
	desc = "A stack of prefabricated steel truss panels and deck plates. Face a stretch of water from the bank and use it: the bridge is pushed out across to the far bank, up to six tiles."
	icon = 'icons/obj/military_bridges.dmi'
	icon_state = "bailey_set"
	deck_type = /obj/covers/bridge/bailey
	build_time = BAILEY_LAUNCH_TIME

// The water tiles from T onward in direction d up to the far bank, or a
// reason (text) the gap cannot be spanned.
/// Scans from T in direction d for a bridgeable stretch of water. Returns the list of water turfs, or a text reason it is not possible.
/proc/bailey_gap(turf/T, d)
	. = list()
	var/turf/at = T
	for (var/i = 1 to BAILEY_MAX_SPAN + 1)
		if (!at)
			return "The far bank is out of reach."
		if (!istype(at, /turf/floor/beach/water))
			if (!length(.))
				return "Bailey bridges go over water."
			if (at.density)
				return "\The [at] blocks the far end."
			return .
		if (i > BAILEY_MAX_SPAN)
			break
		if (locate(/obj/covers) in at)
			return "Something already covers the water ahead."
		for (var/atom/movable/AM in at) // any storey: the bridge deck spans the whole tile
			if (AM.density || istype(AM, /obj/structure/vehicleparts) || istype(AM, /obj/structure/vehicle))
				return "\The [AM] is in the way."
		. += at
		at = get_step(at, d)
	return "The far bank is more than [BAILEY_MAX_SPAN] tiles away."

/obj/item/weapon/bridge_span/bailey_set/build_span(turf/T, mob/user)
	var/problem = span_problem(T, user)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return FALSE
	var/d = get_dir(user, T)
	var/list/gap = bailey_gap(T, d)
	if (!islist(gap))
		to_chat(user, SPAN_WARNING(gap))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts pushing a Bailey bridge out across the water."), SPAN_NOTICE("You start pinning the panels together and pushing the bridge out across [gap.len] tile\s of water."))
	var/turf/start = get_turf(user)
	if (!do_after(user, build_time, T) || get_turf(user) != start || loc != user)
		return FALSE
	gap = bailey_gap(T, d)
	if (!islist(gap))
		to_chat(user, SPAN_WARNING(gap))
		return FALSE
	for (var/turf/W in gap)
		var/obj/covers/bridge/B = new deck_type(W)
		B.set_dir(d)
		B.add_fingerprint(user)
	playsound(T, 'sound/items/Ratchet.ogg', 60, TRUE)
	user.visible_message(SPAN_NOTICE("[user] lands the Bailey bridge on the far bank."), SPAN_NOTICE("The bridge reaches the far bank: [gap.len] tile\s of Bailey bridge."))
	log_game("[key_name(user)] launched a [gap.len]-tile Bailey bridge from [T.x],[T.y],[T.z].")
	user.drop_from_inventory(src)
	qdel(src)
	return TRUE

#undef PONTOON_BUILD_TIME
#undef BAILEY_SECTION_BUILD_TIME
#undef BAILEY_LAUNCH_TIME
#undef BAILEY_MAX_SPAN
