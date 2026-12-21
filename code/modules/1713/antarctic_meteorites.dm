// ============================================================
// Antarctic meteorites (docs/antarctic-frontier-plan.md, Val 2026-11-29)
// ------------------------------------------------------------
// Blue ice is old glacial ice scoured bare by the wind against a mountain
// range. Only the Antarctica generator places it (tests/earth_maps). Each time
// the time of day changes, meteorites may surface on it: the stones the ice
// carried for ages, left lying dark on the surface. They are ordinary saved
// items, one type per kind. A blizzard drifts snow over the ones lying there
// until the wind or a clear sky shows them again.
// ============================================================

// Percent chance, at each change of the time of day, of one meteorite for
// every METEORITE_FIELD_TILES tiles of blue ice on the map.
#define METEORITE_SURFACE_CHANCE 25
#define METEORITE_FIELD_TILES 500
// At most this many lying on the ice for every METEORITE_FIELD_TILES tiles.
#define METEORITE_FIELD_CAP 6

var/global/list/blue_ice_turfs = null // registered by /turf/floor/blue_ice/New()
var/global/list/meteorites_lying = null // every meteorite item that exists

// ---------- Blue ice ----------

/turf/floor/blue_ice
	name = "blue ice"
	desc = "Old glacial ice, scoured bare and glassy by the wind. Things the ice carried for ages end up lying on it."
	icon = 'icons/turf/blue_ice.dmi'
	icon_state = "blue_ice1"
	is_diggable = FALSE
	available_snow = 0
	initial_flooring = null

/turf/floor/blue_ice/New()
	..()
	icon_state = "blue_ice[rand(1, 4)]"
	LAZYADD(blue_ice_turfs, src)

// ---------- Meteorites ----------

/obj/item/meteorite
	name = "meteorite"
	desc = "A stone that fell from the sky long ago, with a dark, scorched crust."
	icon = 'icons/obj/meteorites.dmi'
	icon_state = "meteorite_stony"
	w_class = ITEM_SIZE_LARGE
	force = 8
	throwforce = 8
	var/kind_name = "stony"
	var/tmp/buried = FALSE // drifted over by a blizzard (not saved: weather puts it back)

/obj/item/meteorite/New()
	..()
	LAZYADD(meteorites_lying, src)

/obj/item/meteorite/Destroy()
	LAZYREMOVE(meteorites_lying, src)
	return ..()

/obj/item/meteorite/examine(mob/user)
	if (buried)
		to_chat(user, "A snow drift with something hard and dark underneath it.")
		return
	..()
	var/hint = working_hint() // antarctic_meteorite_working.dm
	if (hint)
		to_chat(user, SPAN_NOTICE(hint))

/obj/item/meteorite/pickup(mob/user)
	if (buried)
		set_buried(FALSE)
	..()

/// Buries or unburies the meteorite, changing its name and icon.
/obj/item/meteorite/proc/set_buried(on)
	on = !!on
	if (buried == on)
		return
	buried = on
	name = on ? "snow drift" : initial(name)
	icon_state = on ? "meteorite_buried" : initial(icon_state)

/obj/item/meteorite/stony
	name = "stony meteorite"
	desc = "A rounded stone with a dark fusion crust, burned on as it fell. Under the crust it is grey and speckled with tiny grains of metal."

/obj/item/meteorite/iron
	name = "iron meteorite"
	desc = "A lump of nearly pure iron and nickel, rusty black and pitted with thumbprint dimples. It is far heavier than a stone its size."
	icon_state = "meteorite_iron"
	w_class = ITEM_SIZE_HUGE
	force = 12
	kind_name = "iron"

/obj/item/meteorite/pallasite
	name = "stony-iron meteorite"
	desc = "Iron and nickel set with olive-green crystals, like stained glass in metal."
	icon_state = "meteorite_pallasite"
	w_class = ITEM_SIZE_HUGE
	force = 10
	kind_name = "pallasite"

/obj/item/meteorite/lunar
	name = "lunar meteorite"
	desc = "A grey rock of broken, pale fragments cemented together, with only a thin crust. Something struck it off the Moon."
	icon_state = "meteorite_lunar"
	kind_name = "lunar"

/obj/item/meteorite/martian
	name = "martian meteorite"
	desc = "A dark green-grey rock under a glossy black crust. Gas sealed inside it matches the air of Mars."
	icon_state = "meteorite_martian"
	kind_name = "martian"

// Kind -> weight of each type surfacing.
/// Returns the list of meteorite types with their relative spawn weights.
/proc/meteorite_kind_weights()
	var/static/list/weights
	if(!weights)
		weights = list(
			/obj/item/meteorite/stony = 66,
			/obj/item/meteorite/iron = 22,
			/obj/item/meteorite/pallasite = 7,
			/obj/item/meteorite/lunar = 3,
			/obj/item/meteorite/martian = 2,
		)
	return weights

// The blue ice still on the map. Turfs changed to something else drop out.
/// Returns the number of blue ice turfs, dropping any that are no longer blue ice.
/proc/blue_ice_count()
	if (!blue_ice_turfs)
		return 0
	for (var/i = blue_ice_turfs.len; i >= 1; i--)
		if (!istype(blue_ice_turfs[i], /turf/floor/blue_ice))
			blue_ice_turfs.Cut(i, i + 1)
	if (!blue_ice_turfs.len)
		blue_ice_turfs = null
		return 0
	return blue_ice_turfs.len

// Meteorites lying on blue ice right now.
/// Returns the list of meteorites currently lying on blue ice.
/proc/meteorites_on_blue_ice()
	. = list()
	for (var/obj/item/meteorite/M in meteorites_lying)
		if (istype(M.loc, /turf/floor/blue_ice))
			. += M

// The most that may lie on the ice of this map at once.
/// Returns the most meteorites that tiles blue ice tiles can hold.
/proc/meteorite_cap(tiles)
	return max(1, round(tiles * METEORITE_FIELD_CAP / METEORITE_FIELD_TILES))

// How many tries this change of the time of day makes.
/// Returns the number of spawn attempts for tiles blue ice tiles.
/proc/meteorite_tries(tiles)
	return max(1, round(tiles / METEORITE_FIELD_TILES))

// Called at each change of the time of day (apply_time_of_day_effects).
/// Advances meteorite upkeep on blue ice: buries or uncovers meteorites with the weather and spawns new ones up to the cap.
/proc/antarctic_meteorite_step()
	var/tiles = blue_ice_count()
	if (!tiles)
		return 0
	var/list/lying = meteorites_on_blue_ice()
	for (var/obj/item/meteorite/M in lying)
		var/look = weather_look_at(M.loc)
		if (look == "snow_storm")
			M.set_buried(TRUE)
		else if (!look || weather_wind_at(M.loc) >= 3)
			M.set_buried(FALSE)
	var/room = meteorite_cap(tiles) - lying.len
	var/made = 0
	for (var/i = 1 to meteorite_tries(tiles))
		if (room <= 0)
			break
		if (!prob(METEORITE_SURFACE_CHANCE))
			continue
		if (surface_meteorite())
			room--
			made++
	return made

// One meteorite on a free blue-ice tile, or null when none was found.
/// Places a meteorite of the given kind on a free blue ice turf and returns it, or null when none fits.
/proc/surface_meteorite(kind = null)
	if (!blue_ice_turfs || !blue_ice_turfs.len)
		return null
	for (var/attempt = 1 to 8)
		var/turf/floor/blue_ice/T = pick(blue_ice_turfs)
		if (!istype(T) || T.density)
			continue
		if (storey_locate_at(/obj/item/meteorite, T, 0))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in storey_contents_at(T, 0))
			if (A.density)
				blocked = TRUE
				break
		if (blocked)
			continue
		var/path = kind || pickweight(meteorite_kind_weights())
		var/obj/item/meteorite/M = new path(T)
		if (weather_look_at(T) == "snow_storm")
			M.set_buried(TRUE)
		return M
	return null

#undef METEORITE_SURFACE_CHANCE
#undef METEORITE_FIELD_TILES
#undef METEORITE_FIELD_CAP
