// Fire escapes: an iron way down the outside of a house with storeys.
//
// A fire escape is built from three pieces, all wrought iron, none of which
// burn:
//   - Landings (/obj/structure/loft/built/fire_escape): iron platforms on a
//     storey, outside the house (never under its roof), bolted beside a wall.
//     A landing is a storey floor open to the sky, so the people on it are out
//     in the weather. Like loft boards it rests on the walls under it
//     (storey_support.dm): a wall of the storey below within reach holds it,
//     and each material carries only so many storeys (code/__defines/building_tiers.dm).
//   - Iron stairs (/obj/structure/loft_stairs/built/fire_escape): a flight from
//     the ground or from a landing up to the next landing, built and climbed
//     like loft stairs.
//   - A drop ladder (/obj/structure/loft_stairs/built/fire_escape/drop_ladder):
//     the last flight, hung under the lowest landing on the same tile. Drawn
//     up, nobody on the ground can reach it; someone on the landing lets it
//     down with a click (and kicks it loose by climbing down). Alt-click draws
//     it back up from the landing, or pushes it up from the ground.
// Get onto the escape from a storey through a door built in its wall, or where
// the storey's floor runs out to the landing.
//
// A landing is no place to build a house on: from one, only more of the fire
// escape is built, and furniture.

/// Returns TRUE when path is a piece of a fire escape: a landing, iron stairs or a drop ladder.
/proc/storey_fire_escape_type(path)
	return ispath(path, /obj/structure/loft/built/fire_escape) || ispath(path, /obj/structure/loft_stairs/built/fire_escape)

/// Returns TRUE when user stands on a fire escape landing.
/proc/storey_on_fire_escape(mob/user)
	return ismob(user) && istype(user.loft_floor, /obj/structure/loft/built/fire_escape)

/// Returns TRUE when this file decides whether new_type can be built on T by user (storey_land_build_refusal).
/proc/storey_fire_escape_decides(new_type, mob/user)
	if (ispath(new_type, /obj/structure/loft/built/fire_escape) || ispath(new_type, /obj/structure/loft_stairs/built/fire_escape/drop_ladder))
		return TRUE
	// From a landing, only the escape itself goes up: no house on the iron.
	return storey_on_fire_escape(user) && storey_built_piece_type(new_type) && !storey_fire_escape_type(new_type)

/// Returns why new_type, decided here (storey_fire_escape_decides), can't be built on T by user, or null.
/proc/storey_fire_escape_build_refusal(turf/T, new_type, mob/user)
	if (!storey_fire_escape_type(new_type))
		return "From a fire escape you can only build more of it: iron stairs, a landing or a drop ladder."
	if (below_deck_hull_at(T))
		return "A fire escape goes on the outside of a house."
	if (T.density)
		return "There is a wall in the way."
	if (ispath(new_type, /obj/structure/loft_stairs/built/fire_escape/drop_ladder))
		return storey_drop_ladder_refusal(T, user)
	return storey_fire_escape_landing_refusal(T, user)

/// Returns why a fire escape landing can't be laid on T, one storey over user's, or null.
/proc/storey_fire_escape_landing_refusal(turf/T, mob/user)
	var/from = user ? storey_of(user) : 0
	if (from < 0)
		return "You can't build that down here."
	if (user && user.loft_floor && !storey_on_fire_escape(user))
		return "A fire escape goes on the outside of a house: lay its landings from the ground, or from the landing under them."
	var/up = from + 1
	if (!storey_hide_level(up))
		return "The building can't go any higher here."
	if (locate(/obj/roof) in T)
		return "A fire escape goes on the outside of a house, not under its roof."
	if (storey_loft_under_roof_top(T, up))
		return "There is already a floor over this tile."
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (S.from_storey == from && !istype(S, /obj/structure/loft_stairs/built/fire_escape/drop_ladder))
			return "Lay the landing where the stairs lead, not over them."
	if (!storey_floor_reachable(T, up, from) && !storey_fire_escape_beside_house(T, up))
		return "A landing is bolted to a house: lay it beside a wall, beside a storey's floor, or where iron stairs lead."
	if (storey_support_error(T, up))
		return "Nothing would hold the landing up there. Lay it beside a wall that stands up to the storey under it and is strong enough for the height. [building_tier_summary()]"
	return null

/// Returns TRUE when a wall, or a floor or wall of storey, stands beside T to bolt a landing of that storey to.
/proc/storey_fire_escape_beside_house(turf/T, storey)
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		if (istype(N, /turf/wall) || loft_at(N, storey))
			return TRUE
		for (var/atom/A in N) // any storey: a wall of the ground storey stands up beside the landing
			if (A.density && A.building_support_tier())
				return TRUE
	return FALSE

/// Returns why a drop ladder can't be hung on T for user, or null. It hangs from a first-storey landing to the ground.
/proc/storey_drop_ladder_refusal(turf/T, mob/user)
	var/obj/structure/loft/landing = null
	for (var/obj/structure/loft/built/fire_escape/F in T)
		if (!QDELETED(F) && F.storey == 1)
			landing = F
	if (!landing)
		return "A drop ladder hangs from the lowest fire escape landing to the ground: build it under one, or standing on one."
	if (user && get_turf(user) != T)
		return "Stand under the landing, or on it, to hang the ladder."
	var/from = user ? storey_of(user) : 0
	if (from != 0 && !(user.loft_floor == landing))
		return "Stand under the landing, or on it, to hang the ladder."
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (S.from_storey == 0)
			return "Something already climbs from here."
	return null

/// Puts O, a fire escape piece user just built, in place. Returns TRUE when it was one this file places itself (storey_piece_settle).
/proc/storey_fire_escape_settle(atom/O, mob/user)
	if (!istype(O, /obj/structure/loft_stairs/built/fire_escape/drop_ladder))
		return FALSE
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D = O
	D.from_storey = 0
	D.storey = 1
	// Hung from the landing, it is drawn up; put up from the ground, it is left down.
	D.drawn_up = storey_on_fire_escape(user)
	D.update_icon()
	return TRUE

//////// The pieces ////////

/obj/structure/loft/built/fire_escape
	name = "fire escape landing"
	desc = "An iron landing bolted to the outside of the house, open bars underfoot. It will not burn."
	icon = 'icons/obj/fire_escape.dmi'
	icon_state = "landing"
	flammable = FALSE
	wooden = FALSE
	label_text = "On the fire escape - take the iron stairs or the drop ladder down"
	climb_text = "You step out onto the fire escape."
	leave_text = "You go down the fire escape."
	edge_text = "The railing stops you. Take the stairs or the ladder down."
	reach_out_text = "You can't reach down there from the fire escape."

/obj/structure/loft/built/fire_escape/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("From here you can build iron stairs up to the next landing, another landing beside the wall, or a drop ladder down to the ground."))
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D = hung_ladder()
	if (D)
		to_chat(user, SPAN_NOTICE(D.drawn_up ? "A drop ladder is drawn up under it. Standing here, click the landing to let it down." : "A drop ladder hangs from it to the ground. Standing here, click the landing to climb down, or Alt-click it to draw the ladder up."))

// The ladder hangs under the landing's own tile and is drawn under its floor, so
// from up here the landing takes the clicks and passes them on to the ladder.
/// Returns the drop ladder hung under this landing, or null.
/obj/structure/loft/built/fire_escape/proc/hung_ladder()
	for (var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D in loc) // any storey: the storey is checked below
		if (!QDELETED(D) && D.storey == storey)
			return D
	return null

/obj/structure/loft/built/fire_escape/attack_hand(mob/user)
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D = hung_ladder()
	if (D && D.on_its_landing(user))
		return D.attack_hand(user)
	return ..()

/obj/structure/loft/built/fire_escape/AltClick(mob/user)
	var/obj/structure/loft_stairs/built/fire_escape/drop_ladder/D = hung_ladder()
	if (D && D.on_its_landing(user))
		return D.AltClick(user)
	return ..()

/obj/structure/loft_stairs/built/fire_escape
	name = "iron stairs"
	desc = "A steep flight of iron stairs on the outside of the house. Walk onto them the way they climb."
	icon = 'icons/obj/fire_escape.dmi'
	icon_state = "stairs"
	flammable = FALSE
	no_floor_text = "They lead up to nothing: there is no landing at the top."

// Hung under a landing, on its own tile: its top is the landing over it.
/obj/structure/loft_stairs/built/fire_escape/drop_ladder
	name = "drop ladder"
	desc = "An iron ladder on a counterweight, hung under the lowest landing of a fire escape."
	icon_state = "drop_ladder"
	walk_on_climbs = FALSE
	no_floor_text = "It hangs from nothing: there is no landing over it."
	// Drawn up out of reach of the ground.
	var/drawn_up = FALSE

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/top_turf()
	return get_turf(src)

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/update_icon()
	icon_state = drawn_up ? "drop_ladder_up" : "drop_ladder"

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/climb_refusal(mob/living/human/H)
	return drawn_up ? "The ladder is drawn up out of reach. Someone on the landing has to let it down." : null

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/descent_refusal(mob/living/human/H)
	return drawn_up ? "The ladder is drawn up. Click the landing you stand on to let it down." : null

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/examine(mob/user)
	. = ..()
	if (drawn_up)
		to_chat(user, SPAN_NOTICE("It is drawn up out of reach. Standing on the landing over it, click the landing to let it down."))
	else
		to_chat(user, SPAN_NOTICE("It is let down to the ground. Stand on it and click it to climb. Alt-click it to draw it up."))

/// Returns TRUE when user stands on the landing this ladder hangs from.
/obj/structure/loft_stairs/built/fire_escape/drop_ladder/proc/on_its_landing(mob/user)
	return ismob(user) && user.loft_floor && user.loft_floor.storey == storey && get_turf(user) == get_turf(src)

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	if (drawn_up)
		if (on_its_landing(user))
			set_drawn_up(FALSE, user)
		else if (user.loft_floor)
			to_chat(user, SPAN_WARNING("Stand on the landing over it to let it down."))
		else
			to_chat(user, SPAN_WARNING(climb_refusal(user)))
		return
	return ..()

/obj/structure/loft_stairs/built/fire_escape/drop_ladder/AltClick(mob/user)
	if (!ishuman(user) || !Adjacent(user) || user.incapacitated())
		return
	if (on_its_landing(user))
		set_drawn_up(!drawn_up, user)
		return
	// From the ground a let-down ladder can be pushed back up, never pulled down.
	if (!user.loft_floor && !drawn_up)
		set_drawn_up(TRUE, user)

/// Draws this ladder up out of reach (up TRUE) or lets it down to the ground, for user. Returns TRUE if it moved.
/obj/structure/loft_stairs/built/fire_escape/drop_ladder/proc/set_drawn_up(up, mob/living/human/user)
	if (up == drawn_up)
		return FALSE
	if (up)
		for (var/mob/living/L in loc) // any storey: loft_floor picks out who stands on the ground
			// Brushing the ladder's tile from the next one (pixel steps) is not standing on it.
			if (!L.loft_floor && L.loc == loc && L != user)
				if (user)
					to_chat(user, SPAN_WARNING("Someone is on the ladder."))
				return FALSE
	drawn_up = up
	slide(up)
	playsound(loc, 'sound/effects/clang.ogg', up ? 30 : 50, TRUE)
	if (user)
		if (up)
			to_chat(user, SPAN_NOTICE(user.loft_floor ? "You haul the ladder up until the catch takes it." : "You push the ladder up and the counterweight carries it out of reach."))
		else
			user.visible_message(SPAN_NOTICE("A drop ladder slides down from the fire escape with a clang."), SPAN_NOTICE("You knock the catch loose and the ladder slides down to the ground."))
	return TRUE

// The ladder is drawn sliding: let down, it runs out of the catch and stops
// dead on the ground; drawn up, it rides up into the catch. Each is a one-shot
// flick of in-between frames (drop_ladder_lowering, drop_ladder_raising), played
// by the client, before the still picture.
/// Shows this ladder sliding down (up FALSE) or up into its catch (up TRUE), ending on its new picture.
/obj/structure/loft_stairs/built/fire_escape/drop_ladder/proc/slide(up)
	update_icon()
	flick(up ? "drop_ladder_raising" : "drop_ladder_lowering", src)
