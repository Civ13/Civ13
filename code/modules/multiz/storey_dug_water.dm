// Water standing in a dug storey (cellar or rock gallery), drawn for the
// people down there.
//
// Floodwater poured down a way down and groundwater seeping in
// (1713/flood_storey_cellars.dm) are worked out as shares per tile, not
// laid as objects. Nothing drew them, so someone could choke on water they
// could not see. Each person on a dug storey gets, for their client alone,
// the floodwater picture of a flooded passage (storey_rock_floods.dm) on each
// wet tile of their storey in view, deeper water drawn deeper.
//
// The picture sits on the storey's floor piece, just over it, not on the
// turf: a picture is clicked as the atom it is on, and the turf is out of
// reach from a dug storey, so on the turf it would take the clicks meant for
// the floor and what lies on it. Things and people on the floor draw over it.
//
// The pictures are worked out again when the person moves or changes storey,
// when the flood changes (flood_draw_revision), and otherwise every few
// seconds. A flooded passage's own water draws itself and is skipped.
//
// tests/river_flow/storey_cellar_probe.dm checks the pictures.

#define DUG_WATER_REFRESH 50
#define DUG_WATER_SHOWN 0.05

// Floor piece = the water picture on it.
/mob/living/human/var/tmp/list/dug_water_images = null
// The client holding the pictures.
/mob/living/human/var/tmp/client/dug_water_client = null
// Where, on which storey and with which flood the pictures were last worked out.
/mob/living/human/var/tmp/dug_water_key = null
/mob/living/human/var/tmp/dug_water_keyed_at = 0

/// Returns the floodwater picture state for water standing at share (0 to 1) on a storey.
/proc/dug_water_state(share)
	if (share >= STOREY_WATER_FULL)
		return "flood4"
	if (share >= 0.6)
		return "flood3"
	if (share >= STOREY_WATER_WET)
		return "flood2"
	return "flood1"

/// Returns floor piece = picture state for each wet dug tile of storey within half_x and half_y of here, by flood F.
/proc/dug_water_states(datum/river_flood/F, turf/here, storey, half_x, half_y)
	. = list()
	if (!F || !here || storey >= 0 || here.z != F.z_level)
		return
	for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
		var/share = F.storey_cellar_share(T, storey)
		if (share < DUG_WATER_SHOWN || rock_flood_at(T, storey) || !storey_dug_open(T, storey))
			continue
		var/obj/structure/loft/L = loft_at(T, storey)
		if (L)
			.[L] = dug_water_state(share)

/// Draws the water standing on this human's dug storey for their client; clears it when they are not on one.
/mob/living/human/proc/storey_dug_water_update()
	var/datum/river_flood/F = null
	var/turf/here = isturf(loc) ? loc : null
	if (client && here && loft_floor && !QDELETED(loft_floor) && loft_floor.earth_bound && loft_floor.storey < 0 && map)
		F = map.river_flood()
	if (!F || here.z != F.z_level)
		if (dug_water_images || dug_water_key)
			storey_dug_water_clear()
		return
	if (dug_water_client && dug_water_client != client)
		storey_dug_water_clear()
	dug_water_client = client
	var/list/half = loft_sight_half(client.view, client.pixel_x, client.pixel_y)
	var/key = "[here.x],[here.y],[here.z],[loft_floor.storey],[half[1]]x[half[2]],[flood_draw_revision]"
	if (key == dug_water_key && world.time < dug_water_keyed_at + DUG_WATER_REFRESH)
		return
	dug_water_key = key
	dug_water_keyed_at = world.time
	var/list/states = dug_water_states(F, here, loft_floor.storey, half[1], half[2])
	if (!dug_water_images)
		dug_water_images = list()
	for (var/obj/structure/loft/L in dug_water_images)
		var/image/old = dug_water_images[L]
		if (QDELETED(L) || !states[L])
			client.images -= old
			dug_water_images -= L
	for (var/obj/structure/loft/L in states)
		var/image/I = dug_water_images[L]
		if (!I)
			I = image('icons/effects/floodwater.dmi', L, states[L], L.layer + 0.01)
			dug_water_images[L] = I
			client.images += I
		else if (I.icon_state != states[L])
			I.icon_state = states[L]
	if (!dug_water_images.len)
		dug_water_images = null

/// Takes this human's dug storey water pictures away.
/mob/living/human/proc/storey_dug_water_clear()
	dug_water_key = null
	var/client/held_by = dug_water_client
	dug_water_client = null
	if (dug_water_images && held_by)
		for (var/obj/structure/loft/L in dug_water_images)
			held_by.images -= dug_water_images[L]
	dug_water_images = null

#undef DUG_WATER_REFRESH
#undef DUG_WATER_SHOWN
