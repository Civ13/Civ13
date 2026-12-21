// ============================================================
// Polar research station (docs/antarctic-frontier-plan.md, part 2)
// ------------------------------------------------------------
// Built only on Antarctica. A station works while it stands indoors, has a
// weather station within reach and someone is with it. At each change of the
// time of day a working station writes a polar log: a natural-science record
// that a research bench uses like a naturalist's notes, worth double through
// the southern winter. People who stay with a station through every log of a
// winter have done a winter-over (field work). An ice-core drill on the ice
// beside it brings up cores, deeper ones older; below 1,000 m each 100 m is
// field work. On Antarctica the aurora can be recorded on a clear night.
// ============================================================

#define POLAR_STATION_REACH 3 // weather station and drill within this many tiles
#define POLAR_STATION_CREW_RANGE 7
#define POLAR_LOG_PILE 6 // logs left lying on the station's tile at most
#define POLAR_WINTER_LOGS 3 // winter logs present for, in one winter, to winter over
#define ICE_CORE_STEP 100 // metres per core
#define ICE_CORE_MAX 3000
#define ICE_CORE_DEEP 1000 // cores below this are field work
#define ICE_CORE_TIME 300

var/global/list/polar_stations = null

/// Returns TRUE when the current map is Antarctica.
/proc/polar_land()
	return map && map.ID == MAP_NOMADS_EARTH_ANTARCTICA

// Why new_type cannot be built here, or null (tile_build_refusal).
/// Returns a message explaining why new_type cannot be built on turf T, or null when it is allowed.
/proc/polar_build_refusal(turf/T, new_type)
	if (!ispath(new_type, /obj/structure/polar_station) && !ispath(new_type, /obj/structure/ice_core_drill))
		return null
	if (!polar_land())
		return "This only makes sense on the ice of Antarctica."
	if (ispath(new_type, /obj/structure/ice_core_drill) && !polar_ice_ground(T))
		return "An ice-core drill has to stand on snow or bare ice."
	return null

/// Returns TRUE when turf T is snow or blue ice.
/proc/polar_ice_ground(turf/T)
	return istype(T, /turf/floor/winter) || istype(T, /turf/floor/blue_ice)

// The southern winter, when the sun stays down at the pole.
/// Returns TRUE during the winter season.
/proc/polar_night()
	return lowertext("[season]") == "winter"

// ---------- The station ----------

/obj/structure/polar_station
	name = "polar research station"
	desc = "An insulated cabinet of instruments, a radio and a logbook rack. Indoors beside a weather station and with someone to keep it, it writes a polar log at every change of the day."
	icon = 'icons/obj/polar_station.dmi'
	icon_state = "polar_station"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/logs_written = 0
	var/winter_logs = 0 // logs written in the current winter
	var/tmp/list/winter_crew = null // ckey => winter logs that person was here for

/obj/structure/polar_station/New()
	..()
	LAZYADD(polar_stations, src)

/obj/structure/polar_station/Destroy()
	LAZYREMOVE(polar_stations, src)
	return ..()

// Why it is not working, or null when it is.
/// Returns the reason the station is not working, or null when it is.
/obj/structure/polar_station/proc/idle_reason()
	if (!polar_land())
		return "It only works on Antarctica."
	var/area/A = get_area(src)
	if (!A || A.location == AREA_OUTSIDE)
		return "It must stand indoors, out of the wind."
	if (!(locate(/obj/structure/weather_instrument/station) in range(POLAR_STATION_REACH, src)))
		return "It needs a weather station within [POLAR_STATION_REACH] tiles."
	if (!crew().len)
		return "Nobody is keeping it."
	return null

/// Returns the conscious, connected people near the station.
/obj/structure/polar_station/proc/crew()
	. = list()
	for (var/mob/living/human/H in range(POLAR_STATION_CREW_RANGE, src))
		if (H.stat == CONSCIOUS && H.client)
			. += H

/// Returns TRUE when the station is working.
/obj/structure/polar_station/proc/working()
	return isnull(idle_reason())

/obj/structure/polar_station/examine(mob/user)
	..()
	var/why = idle_reason()
	to_chat(user, why ? SPAN_WARNING("It is idle. [why]") : SPAN_NOTICE("It is working[polar_night() ? " through the polar night" : ""]."))
	to_chat(user, "It has written [logs_written] polar log\s.")

// One step at each change of the time of day.
/// Runs one step of the station's work. Returns FALSE when it is not working.
/obj/structure/polar_station/proc/polar_step()
	if (!polar_night())
		winter_logs = 0
		winter_crew = null
	if (!working())
		return FALSE
	var/list/here = crew()
	write_log()
	if (polar_night())
		winter_logs++
		LAZYINITLIST(winter_crew)
		for (var/mob/living/human/H in here)
			var/count = (winter_crew[H.ckey] || 0) + 1
			winter_crew[H.ckey] = count
			if (count == POLAR_WINTER_LOGS)
				note_field_work(H, "winter_over")
				to_chat(H, SPAN_NOTICE("You have kept \the [src] through the polar night: a winter-over."))
	return TRUE

/// Writes a new station log paper on the station's turf.
/obj/structure/polar_station/proc/write_log()
	var/turf/T = get_turf(src)
	logs_written++
	var/lying = 0
	for (var/obj/item/weapon/paper/polar_log/L in storey_contents(T, src))
		lying++
	if (lying >= POLAR_LOG_PILE)
		return null
	var/obj/item/weapon/paper/polar_log/L = new(T)
	var/night = polar_night()
	L.find_kind = "polar:[lowertext("[season]")]:[lowertext("[time_of_day]")]"
	L.find_discipline = "natural_science"
	L.find_double = night
	L.name = "polar log ([lowertext("[time_of_day]")], [lowertext("[season]")])"
	L.desc = "A station's log of the cold, the wind and the sky over Antarctica[night ? " through the polar night, worth double" : ""]. Use it on a research bench working on a subject of Natural Science, with its book on the bench."
	return L

/// Steps every polar station once and returns how many did work.
/proc/polar_stations_step()
	. = 0
	for (var/obj/structure/polar_station/S in polar_stations)
		if (S.polar_step())
			.++

/obj/item/weapon/paper/polar_log
	name = "polar log"
	icon = 'icons/obj/polar_station.dmi'
	icon_state = "polar_log"

/obj/item/weapon/paper/polar_log/update_icon()
	..()
	icon = initial(icon)
	icon_state = "polar_log"

// ---------- The ice-core drill ----------

/obj/structure/ice_core_drill
	name = "ice-core drill"
	desc = "A drill tower with a winch and a hollow drill string. Turned by hand, it brings up the ice in cores, each one older than the last. It has to stand on the ice of Antarctica."
	icon = 'icons/obj/polar_station.dmi'
	icon_state = "ice_core_drill"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/depth = 0 // metres drilled

/obj/structure/ice_core_drill/examine(mob/user)
	..()
	to_chat(user, "Its string reaches [depth] m down[depth >= ICE_CORE_MAX ? ", to the rock under the ice" : ""].")

/obj/structure/ice_core_drill/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	if (in_use)
		to_chat(H, SPAN_WARNING("Someone is already turning \the [src]."))
		return
	var/why = drill_refusal()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	to_chat(H, SPAN_NOTICE("You start turning the winch, driving the string another [ICE_CORE_STEP] m down..."))
	in_use = TRUE
	icon_state = "ice_core_drill_on"
	var/done = do_after(H, ICE_CORE_TIME, src)
	in_use = FALSE
	icon_state = initial(icon_state)
	if (!done || drill_refusal())
		return
	var/obj/item/ice_core/C = drill_core(H)
	to_chat(H, SPAN_NOTICE("You draw up \a [C]."))

/// Returns the reason the drill cannot drill now, or null.
/obj/structure/ice_core_drill/proc/drill_refusal()
	if (!polar_land() || !polar_ice_ground(get_turf(src)))
		return "\The [src] has to stand on the ice of Antarctica."
	if (depth >= ICE_CORE_MAX)
		return "The string has reached the rock under the ice. There is nothing deeper to bring up."
	return null

// One core from the next ICE_CORE_STEP metres.
/// Drills the next ice core, spawning it on the drill's turf for H.
/obj/structure/ice_core_drill/proc/drill_core(mob/living/human/H)
	depth = min(ICE_CORE_MAX, depth + ICE_CORE_STEP)
	var/obj/item/ice_core/C = new(get_turf(src))
	C.depth = depth
	C.name = "ice core ([depth] m)"
	if (depth > ICE_CORE_DEEP && H)
		note_field_work(H, "ice_core")
	return C

/obj/item/ice_core
	name = "ice core"
	desc = "A cylinder of old ice from deep in the cap, banded with the snows of years long gone. Bubbles in it hold air from when it fell."
	icon = 'icons/obj/polar_station.dmi'
	icon_state = "ice_core"
	w_class = ITEM_SIZE_NORMAL
	var/depth = 0

/obj/item/ice_core/examine(mob/user)
	..()
	if (depth)
		to_chat(user, "It came up from [depth] m down[depth > ICE_CORE_DEEP ? ": very old ice" : ""].")

// ---------- The aurora ----------

// Whether H can see the southern lights now: Antarctica, outdoors at night, a clear sky.
/// Returns TRUE when H stands on the polar map under a sky clear enough to see an aurora.
/proc/aurora_visible(mob/living/human/H)
	if (!polar_land() || !find_sky_visible(H))
		return FALSE
	var/cloud = weather_cloud_at(get_turf(H))
	return isnull(cloud) || cloud < 0.5

#undef POLAR_STATION_REACH
#undef POLAR_STATION_CREW_RANGE
#undef POLAR_LOG_PILE
#undef POLAR_WINTER_LOGS
#undef ICE_CORE_STEP
#undef ICE_CORE_MAX
#undef ICE_CORE_DEEP
#undef ICE_CORE_TIME
