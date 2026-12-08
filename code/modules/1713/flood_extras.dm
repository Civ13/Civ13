// Flood extras (docs/river-flood.md, "Silt, retention ponds and flood bells").
//
// - Silt: when a flood has gone down, the ground it covered shows a skin of
//   dried silt, thicker where it stood deeper, fading as the flood marks fade
//   (drawn like floodwater, as client images; nothing is saved but the marks).
// - Retention pond: a stone-lined basin built in a hollow that floods. Each
//   minute it takes pooled water out of the hollow into itself and lets it
//   soak away into the ground, so the hollow stands lower and dries sooner.
// - Flood bell: a hand bell hung on a river gauge rings when the river rises
//   close under the top of its banks, and again when it tops them, so a
//   settlement hears a flood coming. Take it down with an empty hand.
//
// Ponds run at the end of drain_hollows() (sewers.dm), bells after each river
// tick (river_flood_step). Nothing else ticks.

// Tile-levels of hollow water one pond holds.
#define RETENTION_POND_HOLD 6
// Tile-levels a minute it takes in, and soaks away.
#define RETENTION_POND_INTAKE 1.5
#define RETENTION_POND_SOAK 0.15

var/global/list/retention_ponds = null
var/global/list/river_gauge_bells = null

// ---- silt ----------------------------------------------------------------------

/datum/river_flood
	// TRUE while some reach has gone down from a flood that left marks.
	var/silt_showing = FALSE

/// Updates whether silt left by receding water is showing.
/datum/river_flood/proc/silt_update()
	silt_showing = FALSE
	for (var/i in 1 to count)
		if (peak[i] > 0 && peak[i] > stage[i] + 0.25)
			silt_showing = TRUE
			return

// Silt images for the dry ground in a box of the view on the river's level.
/// Adds tiles in the given box that show silt to the candidates list.
/datum/river_flood/proc/silt_candidates(list/candidates, x0, y0, x1, y1, z)
	if (!silt_showing || z != z_level)
		return
	for (var/y in y0 to y1)
		for (var/x in x0 to x1)
			var/r = reach_at(x, y)
			if (!r || peak[r] <= stage[r] + 0.25)
				continue
			var/turf/floor/T = locate(x, y, z)
			if (!istype(T) || istype(T, /turf/floor/beach/water) || flood_depth_at(T) > 0)
				continue
			var/mark = flood_mark_at(T)
			if (mark > 0)
				candidates[flood_image(T, "silt[flood_band(mark)]")] = T

// ---- retention ponds -------------------------------------------------------------

/obj/structure/retention_pond
	name = "retention pond"
	desc = "A shallow basin dug out and lined with rough stone at the low point of a hollow. When rain pools there it fills first and lets the water soak away into the ground, so the hollow floods less deeply and dries sooner. It does nothing on ground where no water pools."
	icon = 'icons/obj/flood_works.dmi'
	icon_state = "retention_pond0"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.03
	not_movable = TRUE
	not_disassemblable = FALSE
	// Saved: tile-levels of water it holds.
	var/held = 0
	var/tmp/hollow_id = null

/obj/structure/retention_pond/persistence_runtime_var(key)
	return key == "hollow_id" || ..()

/obj/structure/retention_pond/New()
	..()
	if (!retention_ponds)
		retention_ponds = list()
	retention_ponds |= src
	pond_update_icon()

/obj/structure/retention_pond/Destroy()
	if (retention_ponds)
		retention_ponds -= src
	return ..()

/// Updates the pond icon to match how much water it holds.
/obj/structure/retention_pond/proc/pond_update_icon()
	var/fill = held <= 0.05 ? 0 : clamp(round(held / RETENTION_POND_HOLD * 3, 1), 1, 3)
	icon_state = "retention_pond[fill]"

/// Returns the id of the flood hollow the pond sits in, or zero.
/obj/structure/retention_pond/proc/pond_hollow(datum/river_flood/F)
	var/turf/T = loc
	if (!isturf(T) || !F || T.z != F.z_level || !F.hollow_count)
		return 0
	if (isnull(hollow_id))
		hollow_id = F.hollow_at(T.x, T.y)
	return hollow_id

// One minute: take in what the hollow holds, soak some away. TRUE when the
// hollow's water changed.
/// Runs one minute of the pond: water soaks away and more is taken in from its hollow.
/obj/structure/retention_pond/proc/pond_minute(datum/river_flood/F)
	. = FALSE
	var/before = held
	held = max(0, held - RETENTION_POND_SOAK)
	var/h = pond_hollow(F)
	if (h && F.hollow_volume[h] > 0)
		var/taken = min(RETENTION_POND_INTAKE, RETENTION_POND_HOLD - held, F.hollow_volume[h])
		if (taken > 0)
			held += taken
			F.hollow_volume[h] -= taken
			if (F.hollow_volume[h] < 0.01)
				F.hollow_volume[h] = 0
			. = TRUE
	if (round(before, 0.1) != round(held, 0.1))
		pond_update_icon()

/obj/structure/retention_pond/examine(mob/user, distance = -1)
	. = ..()
	if (!user || !within_reach(src, user, 2))
		return
	var/datum/river_flood/F = map && map.river_flood()
	if (!pond_hollow(F))
		to_chat(user, SPAN_NOTICE("No water pools here for it to take. Build it in a hollow that floods."))
		return
	if (held <= 0.05)
		to_chat(user, SPAN_NOTICE("It is dry, ready to take the next rain."))
	else if (held >= RETENTION_POND_HOLD - 0.05)
		to_chat(user, SPAN_NOTICE("It is brim full; the hollow fills around it until it soaks away."))
	else
		to_chat(user, SPAN_NOTICE("It holds water, soaking slowly away."))

/// Once a minute fills and drains the retention ponds and applies the changes.
/datum/river_flood/proc/retention_ponds_minute()
	if (!retention_ponds || !hollow_count)
		return
	var/list/changed = list()
	for (var/obj/structure/retention_pond/P in retention_ponds)
		if (P.z != z_level)
			continue
		if (P.pond_minute(src))
			changed |= P.hollow_id
	for (var/h in changed)
		hollow_level[h] = hollow_level_for(h, hollow_volume[h])

// ---- flood bells ------------------------------------------------------------------

/obj/structure/river_gauge
	// Saved: a hand bell hangs on the post.
	var/bell = FALSE
	// 0 below the banks, 1 close under their top, 2 over them.
	var/tmp/bell_alert = 0

/obj/structure/river_gauge/New()
	..()
	if (bell)
		gauge_bell_register()

/obj/structure/river_gauge/Destroy()
	if (river_gauge_bells)
		river_gauge_bells -= src
	if (bell)
		bell = FALSE
		new /obj/item/weapon/handbell(get_turf(src))
	return ..()

/// Registers the gauge as having a flood bell and adds the bell overlay.
/obj/structure/river_gauge/proc/gauge_bell_register()
	if (!river_gauge_bells)
		river_gauge_bells = list()
	river_gauge_bells |= src
	overlays.Cut()
	overlays += image('icons/obj/items.dmi', "handbell")

// How high the river stands against the banks here: 0, 1 or 2 (see bell_alert).
/// Returns the flood alert level the gauge sees, zero for normal, higher for rising water.
/obj/structure/river_gauge/proc/gauge_alert_level()
	var/datum/river_flood/F = map ? map.river_flood() : null
	var/r = gauge_reach(F)
	if (!r)
		return 0
	var/turf/T = get_turf(src)
	var/bank = F.effective_threshold(T)
	if (isnull(bank))
		bank = terrain_height_at(T)
	var/gap = F.stage[r] - bank
	if (gap > 0)
		return 2
	return gap > -1 ? 1 : 0

/// Rings the flood bell and warns nearby players when the alert level rises.
/obj/structure/river_gauge/proc/gauge_bell_minute()
	var/level = gauge_alert_level()
	if (level > bell_alert)
		playsound(loc, 'sound/effects/handbell.ogg', 100, FALSE, 15)
		var/text = level == 2 ? SPAN_DANGER("The flood bell on \the [src] clangs wildly: the river is over its banks!") : SPAN_WARNING("The flood bell on \the [src] rings: the river is rising close under the top of its banks.")
		for (var/mob/living/M in range(15, src))
			if (M.client)
				to_chat(M, text)
	bell_alert = level

/obj/structure/river_gauge/attackby(obj/item/I, mob/living/user)
	if (istype(I, /obj/item/weapon/handbell) && !bell && istype(user))
		if (!gauge_reach(map ? map.river_flood() : null))
			to_chat(user, SPAN_WARNING("It stands by no river; a bell on it would never ring."))
			return
		user.drop_item()
		qdel(I)
		bell = TRUE
		bell_alert = gauge_alert_level()
		gauge_bell_register()
		user.visible_message(SPAN_NOTICE("[user] hangs a bell on \the [src]."), SPAN_NOTICE("You hang a bell on \the [src]. It will ring when the river rises close under the top of its banks, and again when it tops them."))
		return
	return ..()

/obj/structure/river_gauge/attack_hand(mob/living/user)
	if (!bell || !istype(user) || user.get_active_hand())
		return ..()
	bell = FALSE
	if (river_gauge_bells)
		river_gauge_bells -= src
	overlays.Cut()
	var/obj/item/weapon/handbell/B = new(get_turf(src))
	user.put_in_hands(B)
	to_chat(user, SPAN_NOTICE("You take the bell down from \the [src]."))

/// Once a minute runs the bell of every river gauge.
/proc/river_gauge_bells_minute()
	if (!river_gauge_bells)
		return
	for (var/obj/structure/river_gauge/G in river_gauge_bells)
		if (!QDELETED(G) && G.bell)
			G.gauge_bell_minute()

#undef RETENTION_POND_HOLD
#undef RETENTION_POND_INTAKE
#undef RETENTION_POND_SOAK
