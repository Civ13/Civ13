// Ground heat: the earth a few metres down holds the land's average yearly
// temperature all year (ground_storey_temperature, cool_cellars.dm), and two
// fittings use it to even out a room's temperature (docs/ground-heat.md).
//
// - An earth tube is a fired-clay pipe laid through the earth under the floor:
//   the air it brings up has passed through the ground, so it pulls the room
//   towards the land's yearly average. Cooler in summer, warmer in winter, no
//   fuel and no power. Hand-built from clay; it must stand on the ground floor
//   or lower, where its pipe can reach the earth.
// - A ground-source heat pump runs a loop of pipe through the same steady
//   earth and pumps heat in or out of the room with electricity: it holds the
//   room near HEAT_PUMP_TARGET in any season, as far as the room keeps the
//   heat in. Needs cable power and the ground floor or lower.
//
// Both are counted when the room is surveyed (building_room_survey calls
// building_room_ground_survey), so nothing scans on a timer; get_temp applies
// them (ground_heat_room_temperature) after the room's own shelter.

#define EARTH_TUBE_TILES 20   // room tiles one earth tube serves fully
#define EARTH_TUBE_MOST 0.7   // most of the way the tubes pull a room to the ground's temperature
#define HEAT_PUMP_TILES 40    // room tiles one heat pump serves fully, at insulation 1
#define HEAT_PUMP_TARGET 21   // degrees C a heat pump holds a room at

/datum/building_room
	/// How far the room's ground-floor earth tubes pull it towards the ground's temperature, 0 to EARTH_TUBE_MOST.
	var/ground_draw = 0
	/// How far the room's ground-floor heat pumps hold it at HEAT_PUMP_TARGET, 0 to 1.
	var/pump_draw = 0
	/// The same two draws for the storeys below the room, "storey" = list(ground_draw, pump_draw); null when it has none.
	var/list/below_draws = null

/// Counts the working earth tubes and heat pumps in R, storey by storey, and sets how far they move it.
/// A fitting only warms or cools its own storey: rooms are surveyed per tile, so a cellar's fittings
/// are kept apart from the room above. Asking a heat pump whether it is pumping reserves its cable power.
/proc/building_room_ground_survey(datum/building_room/R)
	if (!R)
		return
	R.ground_draw = 0
	R.pump_draw = 0
	R.below_draws = null
	if (!length(R.turfs))
		return
	var/list/tubes = list()
	var/list/pumps = list()
	for (var/turf/T in R.turfs)
		for (var/obj/structure/S in T) // any storey: counted per storey below
			var/storey = "[S.storey_fitting]"
			if (istype(S, /obj/structure/earth_tube))
				var/obj/structure/earth_tube/ET = S
				if (ET.earth_tube_reaches_ground())
					tubes[storey] = (tubes[storey] || 0) + 1
			else if (istype(S, /obj/structure/ground_heat_pump))
				var/obj/structure/ground_heat_pump/HP = S
				if (HP.pumping())
					pumps[storey] = (pumps[storey] || 0) + 1
	if (!tubes.len && !pumps.len)
		return
	var/insulation = max(0.25, R.effective_insulation())
	for (var/storey in (tubes | pumps))
		var/level = text2num(storey)
		var/size = 0
		if (level == 0)
			size = R.turfs.len
		else
			for (var/turf/T in R.turfs)
				if (loft_at(T, level))
					size++
		size = max(1, size)
		var/t = tubes[storey] || 0
		var/p = pumps[storey] || 0
		var/g_draw = t ? min(EARTH_TUBE_MOST, EARTH_TUBE_MOST * t * EARTH_TUBE_TILES / size) : 0
		var/p_draw = p ? min(1, p * HEAT_PUMP_TILES * insulation / size) : 0
		if (level == 0)
			R.ground_draw = g_draw
			R.pump_draw = p_draw
		else
			LAZYINITLIST(R.below_draws)
			R.below_draws[storey] = list(g_draw, p_draw)

/// Returns temp moved by room R's earth tubes and heat pumps on storey, under a land of climate.
/proc/ground_heat_room_temperature(datum/building_room/R, temp, climate, storey = 0)
	if (!R)
		return temp
	var/g_draw = R.ground_draw
	var/p_draw = R.pump_draw
	if (storey)
		var/list/draws = R.below_draws ? R.below_draws["[storey]"] : null
		g_draw = draws ? draws[1] : 0
		p_draw = draws ? draws[2] : 0
	if (!g_draw && !p_draw)
		return temp
	if (g_draw)
		temp += (ground_storey_temperature(climate, -2, temp, length(R.turfs) ? R.turfs[1] : null) - temp) * g_draw
	if (p_draw)
		temp += (HEAT_PUMP_TARGET - temp) * p_draw
	return round(temp, 1)

/// Makes the room around T count its earth tubes and heat pumps again the next time it is asked.
/proc/ground_heat_room_changed(turf/T)
	var/datum/building_room/R = T ? building_room_of[T] : null
	if (R)
		R.expires = 0

/// A few words on R's earth tubes and heat pumps, for Judge This Room, or "".
/proc/building_room_ground_text(datum/building_room/R)
	if (!R)
		return ""
	. = ""
	if (R.pump_draw >= 1)
		. += " Its heat pump holds it at a steady warmth."
	else if (R.pump_draw > 0)
		. += " Its heat pump is too small for it to keep it steady."
	if (R.ground_draw >= EARTH_TUBE_MOST)
		. += " Its earth tubes keep it near the ground's own temperature."
	else if (R.ground_draw > 0)
		. += " Its earth tubes even out its temperature a little."

/// TRUE when O is anchored on a tile, on the ground floor or below, and not on water or lava: where a pipe can reach the earth.
/proc/ground_heat_reaches_earth(obj/O)
	if (!O || !isturf(O.loc) || !O.anchored)
		return FALSE
	if (O.storey_fitting > 0)
		return FALSE
	var/turf/T = O.loc
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava))
		return FALSE
	return TRUE

//////// Earth tube ////////

/obj/structure/earth_tube
	name = "earth tube"
	desc = "The mouth of a fired-clay pipe laid through the earth under the floor. Air drawn up through it has taken on the ground's steady temperature, so it cools a room in summer and warms it in winter, with no fire and no power. One serves about twenty tiles of room. It must stand on the ground floor or lower."
	icon = 'icons/obj/ground_heat.dmi'
	icon_state = "earth_tube"
	anchored = TRUE
	density = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	layer = 2.9

/// TRUE when this tube's pipe runs through the earth.
/obj/structure/earth_tube/proc/earth_tube_reaches_ground()
	return ground_heat_reaches_earth(src)

/obj/structure/earth_tube/examine(mob/user)
	. = ..()
	if (!earth_tube_reaches_ground())
		to_chat(user, SPAN_WARNING("Its pipe doesn't reach the earth here: set it on the ground floor or lower."))
		return
	var/area/A = get_area(src)
	to_chat(user, SPAN_NOTICE("The air in its pipe is about [ground_storey_temperature(A ? A.climate : null, -2, 0, get_turf(src))] C."))

//////// Ground-source heat pump ////////

/obj/structure/ground_heat_pump
	name = "ground-source heat pump"
	desc = "An electric heat pump with a loop of pipe buried in the steady earth below. It draws heat from the ground in winter and sinks it there in summer, holding the room at about 21 C. One serves about forty tiles of a well-insulated room. Drag an adjacent laid cable onto it to power it; it must stand on the ground floor or lower."
	icon = 'icons/obj/ground_heat.dmi'
	icon_state = "heat_pump"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 3
	var/on = TRUE

/obj/structure/ground_heat_pump/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/obj/structure/ground_heat_pump/attack_hand(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !within_reach(user, src))
		return
	on = !on
	if (!on && powersource)
		powersource.update_power(-powerneeded, 1, src)
	pumping()
	ground_heat_room_changed(get_turf(src))
	to_chat(user, "You switch \the [src] [on ? "on" : "off"].")

/// TRUE when the pump is on, its loop reaches the earth and it draws cable power (this reserves the power); keeps its lamp in step.
/obj/structure/ground_heat_pump/proc/pumping()
	. = on && ground_heat_reaches_earth(src) && draw_cable_power()
	var/want = . ? "heat_pump_on" : "heat_pump"
	if (icon_state != want)
		icon_state = want

/obj/structure/ground_heat_pump/examine(mob/user)
	. = ..()
	if (!ground_heat_reaches_earth(src))
		to_chat(user, SPAN_WARNING("Its ground loop doesn't reach the earth here: set it on the ground floor or lower."))
	else if (!on)
		to_chat(user, "It is switched off.")
	else
		to_chat(user, pumping() ? "It hums, holding the room at about [HEAT_PUMP_TARGET] C." : "It is switched on but has no power.")

#undef EARTH_TUBE_TILES
#undef EARTH_TUBE_MOST
#undef HEAT_PUMP_TILES
#undef HEAT_PUMP_TARGET
