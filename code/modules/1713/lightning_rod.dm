// ============================================================
// Lightning rods (docs/weather-systems.md, "Lightning rods")
// ------------------------------------------------------------
// A copper rod on a footing, out under the open sky, draws any strike that
// would land within its reach to itself and runs it harmlessly to the
// ground. The bolt is still seen and heard, but it lands on the rod and
// lights no fire. A rod standing on an upper storey (a tower top, a roof
// terrace) reaches further than one on the ground.
// ============================================================

#define LIGHTNING_ROD_REACH 8 // tiles a ground-level rod protects
#define LIGHTNING_ROD_STOREY 3 // extra tiles for each storey it stands above the ground

var/global/list/lightning_rod_list = null

/// Returns the list of lightning rods, creating it if needed.
/proc/lightning_rods()
	LAZYINITLIST(lightning_rod_list)
	return lightning_rod_list

/obj/structure/lightning_rod
	name = "lightning rod"
	desc = "A pointed copper rod on a heavy footing, with a cable that runs down into the earth. Lightning that would strike nearby is drawn to it and led safely into the ground. It must stand out under the open sky."
	icon = 'icons/obj/lightning_rod.dmi'
	icon_state = "rod"
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/strikes = 0 // strikes it has taken since it was put up

/obj/structure/lightning_rod/New()
	..()
	var/list/all = lightning_rods()
	all += src

/obj/structure/lightning_rod/Destroy()
	var/list/all = lightning_rods()
	all -= src
	return ..()

/obj/structure/lightning_rod/examine(mob/user)
	..()
	var/reach = lightning_rod_reach()
	if (!reach)
		to_chat(user, SPAN_WARNING("It is under cover here and cannot draw the lightning."))
		return
	to_chat(user, "It guards everything within about [reach] paces from lightning.")
	if (strikes)
		to_chat(user, "Its tip is scorched: it has taken [strikes] strike\s.")

// How far this rod reaches, in tiles, or 0 when it cannot draw lightning
// here: not set up, under a roof or a floor above, or below the ground.
/// Returns the reach of the rod, or 0 when it is not anchored outdoors in the open.
/obj/structure/lightning_rod/proc/lightning_rod_reach()
	var/turf/T = loc
	if (!istype(T) || !anchored)
		return 0
	var/area/place = T.loc
	if (!istype(place) || place.location != AREA_OUTSIDE || (locate(/obj/roof) in T))
		return 0
	for (var/level = multiz_level_above(T.z), level, level = multiz_level_above(level))
		if (!istype(locate(T.x, T.y, level), /turf/sky))
			return 0
	// Which storey of the surface stack it stands on.
	var/storey = 0
	for (var/level = underground_surface_z(), level, level = multiz_level_above(level))
		if (level == T.z)
			return LIGHTNING_ROD_REACH + storey * LIGHTNING_ROD_STOREY
		storey++
	return 0 // underground, or another map's level

// The working rod nearest x,y whose reach covers it, or null.
/// Returns the lightning rod that would catch a strike at x and y, or null if none.
/proc/lightning_rod_catching(x, y)
	if (!length(lightning_rod_list))
		return null
	var/obj/structure/lightning_rod/best = null
	var/best_dist = INFINITY
	for (var/obj/structure/lightning_rod/R in lightning_rod_list)
		if (QDELETED(R))
			continue
		var/reach = R.lightning_rod_reach()
		if (!reach)
			continue
		var/d = (R.x - x) ** 2 + (R.y - y) ** 2
		if (d > reach * reach || d >= best_dist)
			continue
		best = R
		best_dist = d
	return best

// The strike lands on the rod: seen and heard as any bolt, no fire.
/// Takes a lightning strike, counting it and letting the charge run into the ground.
/obj/structure/lightning_rod/proc/take_strike()
	strikes++
	. = weather_lightning(x, y)
	flick("rod_struck", src)
	visible_message(SPAN_WARNING("Lightning strikes \the [src] with a deafening crack, and the charge runs harmlessly into the ground."))

#undef LIGHTNING_ROD_REACH
#undef LIGHTNING_ROD_STOREY
