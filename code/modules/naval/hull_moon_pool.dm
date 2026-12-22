// ============================================================
// The moon pool of a built hull (ocean depths slice 3b;
// docs/rock-storeys.md, "Submarines on the water storeys")
// ------------------------------------------------------------
// An open well through a hull's lowest deck to the sea under her, fitted like
// the submersible bay (hull_sub_bay.dm). Like a real one it belongs on a ship
// riding on the surface: it is open to the sea, so it works only while she is
// afloat and not dived, and a hull fitted with one cannot dive at all
// (moon_pool_refusal, called by dive_refusal). A dived submarine docks a
// submersible in a submersible bay instead.
//
// Where storey diving is on (sea_storey_diving_on) it opens onto the water
// storey under her lowest deck:
// - A personal submersible on that storey close by docks up into it and rides
//   with her; launched, it drops out under her onto that storey.
// - Someone aboard drops through it into the water, as a dive from the surface
//   (storey_sea_diving.dm), and a diver swimming up under it climbs back in.
// ============================================================

/obj/structure/hull_sub_bay/moon_pool
	name = "moon pool"
	desc = "An open well through a ship's lowest deck to the sea under her, with a cradle frame round it. While she rides on the surface a personal submersible docks up into it, and a diver can drop through it into the sea or climb back in from below. A hull with an open well in her cannot dive."
	icon_state = "catwalk_below"

/// Returns the water storey the moon pool opens onto: the one under her lowest deck.
/obj/structure/hull_sub_bay/moon_pool/proc/pool_storey()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		return 0
	return L.sea_lowest_deck() - 1

/// Returns TRUE when the moon pool opens onto the water storeys here: on a storey land, with her afloat and not dived.
/obj/structure/hull_sub_bay/moon_pool/proc/opens_on_storeys()
	var/datum/hull_ledger/L = ledger()
	return sea_storey_diving_on() && L && !L.dived && !L.dive_storey

// Open to the sea, so nothing docks while she is dived.
/obj/structure/hull_sub_bay/moon_pool/submersible_dock_site()
	var/datum/hull_ledger/L = ledger()
	if (!L || L.dived || L.dive_storey)
		return null
	return ..()

/obj/structure/hull_sub_bay/moon_pool/empty_text(datum/hull_ledger/L)
	return (L.dived || L.dive_storey) ? "The well is empty and open to the sea. Nothing docks while she is under." : "The well is empty. A submersible close by can dock up into it while she rides on the surface."

/// Returns why the hull cannot dive with a moon pool open in her, or null.
/datum/hull_ledger/proc/moon_pool_refusal()
	var/datum/craft_body/built/B = craft ? craft.body : null
	if (!istype(B))
		return null
	for (var/turf/T in B.cells())
		for (var/obj/structure/hull_sub_bay/moon_pool/P in T) // any storey: a hull carries everything on her, whatever deck it is on
			return "Her moon pool is open to the sea. A submarine cannot dive with one: take it out, or carry a submersible in a submersible bay."
	return null

/obj/structure/hull_sub_bay/moon_pool/submersible_launch_site()
	var/datum/hull_ledger/L = ledger()
	if (!L || L.dived || L.dive_storey)
		return null
	if (!opens_on_storeys())
		return ..()
	var/turf/T = get_turf(src)
	var/storey = pool_storey()
	if (!sea_storey_is_water(T, storey) || sea_dived_holds_storey(T, storey))
		return null
	return T

/obj/structure/hull_sub_bay/moon_pool/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src) || H.loft_floor)
		return ..()
	if (!opens_on_storeys())
		return ..()
	if (WWinput(H, "Drop through the moon pool into the water?", name, "No", list("Yes", "No")) != "Yes")
		return
	var/why = diver_out(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))

/// Returns why H cannot drop through the moon pool now, or null.
/obj/structure/hull_sub_bay/moon_pool/proc/diver_out_refusal(mob/living/human/H)
	if (!opens_on_storeys())
		return "The moon pool opens onto nothing here."
	if (submersible_in_bay(src))
		return "A submersible fills the moon pool."
	if (H.stat || H.restrained() || H.buckled)
		return "You cannot climb down like this."
	return H.sea_storey_dive_refusal(get_turf(src), pool_storey())

/// Drops H through the moon pool into the water storey under her. Returns why not, or null.
/obj/structure/hull_sub_bay/moon_pool/proc/diver_out(mob/living/human/H)
	var/why = diver_out_refusal(H)
	if (why)
		return why
	var/turf/T = get_turf(src)
	var/obj/structure/loft/sea_water/W = sea_storey_piece(T, pool_storey())
	if (!W)
		return "Something blocks the way down."
	if (H.aloft_in)
		aloft_unmark(H)
	if (H.loc != T)
		H.forceMove(T)
	H.loft_board(W)
	if (!H.seabed_diving_rating())
		H.free_diving = TRUE
		if (H.swim_breath < 0)
			H.swim_breath = H.swim_breath_max()
	H.visible_message(SPAN_NOTICE("[H] drops through \the [src] into the sea."), SPAN_NOTICE("You drop through \the [src] into the sea."))
	H.sea_storey_depth_news()
	return null

/// Lets diver H, swimming up under the moon pool, climb back in. Returns TRUE once aboard.
/obj/structure/hull_sub_bay/moon_pool/proc/diver_in(mob/living/human/H)
	if (!sea_storey_under(H) || submersible_in_bay(src))
		return FALSE
	H.loft_leave(null, "moved")
	H.free_diving = FALSE
	H.scuba_surfaced()
	H.visible_message(SPAN_NOTICE("[H] climbs up out of \the [src], streaming water."), SPAN_NOTICE("You climb up out of \the [src]."))
	return TRUE

/// Returns the moon pool over T that opens onto storey, with nothing docked in it, or null.
/proc/sea_moon_pool_over(turf/T, storey)
	for (var/obj/structure/hull_sub_bay/moon_pool/P in T) // any storey: the storey is checked in the loop
		if (P.opens_on_storeys() && P.pool_storey() == storey && !submersible_in_bay(P))
			return P
	return null
