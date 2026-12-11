// Hot ground (phase 2d of the underground storeys plan, docs/geothermal-ground.md).
//
// On the continents (where land oil fields and groundwater basins are) some
// ground lies over hot rock. The land's seed lays it out per 32-tile cell, so
// the same ground is always hot: most of it is not, some is warm (1), a little
// is hot (2) and a very little is scalding (3).
//
// Signs: the water of springs, puddles and wells there is warm and steams, and
// rock faces dug there are warm to the touch.
//
// What it changes:
// - Every storey under hot ground is warmer, and more so the deeper it lies
//   (ground_storey_temperature, cool_cellars.dm): galleries, cellars and the earth tubes that draw on them
//   (ground_heat.dm), so earth tubes on hot ground warm a room or a greenhouse.
// - Washing at a spring, puddle or well there warms you through: a hot bath.
// - A geothermal well head (steam_stations.dm) works on hot or scalding ground.
//
// tests/groundwater/probe.dm checks hot ground.

#define GEOTHERMAL_CELL 32
#define GEOTHERMAL_SALT 9137
#define GEOTHERMAL_STOREY_WARMTH 6 // degrees C each level of heat adds two storeys down
#define GEOTHERMAL_DEPTH_WARMTH 1   // more degrees C each level of heat adds per storey below that
#define GEOTHERMAL_DEPTH_STOREYS 6  // storeys below the second that keep getting hotter (to storey -8)
#define GEOTHERMAL_BATH_WARMTH 4   // degrees C a wash in warm water brings the body toward normal

// Heat of each cell once worked out, by "x,y"; runtime only and lazy.
var/global/list/geothermal_heat_cache

/// Returns the heat (0 cold, 1 warm, 2 hot, 3 scalding) of the ground at T.
/proc/geothermal_heat_at(turf/T)
	if (!T || !land_oil_enabled())
		return 0
	var/cx = round((T.x - 1) / GEOTHERMAL_CELL)
	var/cy = round((T.y - 1) / GEOTHERMAL_CELL)
	var/key = "[cx],[cy]"
	LAZYINITLIST(geothermal_heat_cache)
	var/heat = geothermal_heat_cache[key]
	if (isnull(heat))
		var/roll = offshore_field_hash(land_oil_seed() + GEOTHERMAL_SALT, cx, cy, 0) % 100
		heat = roll < 2 ? 3 : (roll < 5 ? 2 : (roll < 11 ? 1 : 0))
		geothermal_heat_cache[key] = heat
	return heat

/// Returns the degrees C hot ground at T adds on storey (0 on the surface and above).
/proc/geothermal_storey_warmth(turf/T, storey)
	if (!T || storey >= 0)
		return 0
	var/heat = geothermal_heat_at(T)
	if (!heat)
		return 0
	// The first storey down feels half of it.
	if (storey >= -1)
		return heat * GEOTHERMAL_STOREY_WARMTH / 2
	// Deeper rock lies nearer the heat: hotter each storey down to storey -8, then steady.
	var/deeper = min(GEOTHERMAL_DEPTH_STOREYS, -2 - storey)
	return heat * (GEOTHERMAL_STOREY_WARMTH + deeper * GEOTHERMAL_DEPTH_WARMTH)

/// Returns a word for the heat of the ground: warm, hot or scalding, or null.
/proc/geothermal_heat_word(heat)
	switch (heat)
		if (1)
			return "warm"
		if (2)
			return "hot"
		if (3)
			return "scalding"
	return null

/// Tells user when the water of this spring or well is warmed by hot ground.
/obj/structure/sink/proc/geothermal_examine(mob/user)
	var/heat = geothermal_heat_at(get_turf(src))
	if (!heat || heat_dried() || volume <= 0)
		return
	switch (heat)
		if (1)
			to_chat(user, SPAN_NOTICE("Its water is warm: the ground here lies over warm rock."))
		if (2)
			to_chat(user, SPAN_NOTICE("Its water is hot and steams in the air: the ground here lies over hot rock."))
		else
			to_chat(user, SPAN_WARNING("Its water is near scalding and steams thickly: the ground here lies over very hot rock."))

/obj/structure/sink/puddle/examine(mob/user, distance = -1)
	. = ..()
	if (. && within_reach(src, user, 2))
		geothermal_examine(user)

// A wash in warm spring or well water warms the washer through, like a bath.
/// Warms H after washing at this water source when it lies over hot ground.
/obj/structure/sink/proc/geothermal_wash(mob/living/human/H)
	if (!istype(H) || !(istype(src, /obj/structure/sink/puddle) || dug_depth))
		return
	var/heat = geothermal_heat_at(get_turf(src))
	if (!heat)
		return
	var/normal = T0C + 37
	if (H.bodytemperature < normal)
		H.bodytemperature = min(normal, H.bodytemperature + GEOTHERMAL_BATH_WARMTH * heat)
	to_chat(H, SPAN_NOTICE(heat >= 3 ? "The water is almost too hot to bear, but it soaks the ache out of you." : "The warm water soothes you and warms you through."))

#undef GEOTHERMAL_CELL
#undef GEOTHERMAL_SALT
#undef GEOTHERMAL_STOREY_WARMTH
#undef GEOTHERMAL_DEPTH_WARMTH
#undef GEOTHERMAL_DEPTH_STOREYS
#undef GEOTHERMAL_BATH_WARMTH
