// Masts, sails and bowsprits standing up in the 2.5D view.
//
// Their flat pictures are drawn from above, and would lie on the deck there. So they have pictures from every side too
// (models.dm), made by tests/sprites/create_ship_rig.py: bare, with the sail rolled up under its yard, and with it set.
// Whoever climbs a mast stands on its yard, or in its crow's nest. A set sail between the player and the camera is seen
// through (lowered.dm).

// Where things are on a mast, in pixels over the deck, as create_ship_rig.py draws them.
#define MAST_YARD 88 // the top of the yard
#define MAST_NEST 95 // the floor of the crow's nest
#define SAIL_FOOT 36 // the foot of a set sail
#define SAIL_HALF 24 // half as wide as it is
#define SAIL_BELLY 9 // how far it fills out ahead of the mast
#define SAIL_SHOWS 4 // the player may be covered up to here

/obj/structure/vehicleparts/movement/sail
	tilt_icon = 'icons/effects/tilt_ship_masts.dmi'
	tilt_state = "*"
	tilt_foot = 12
	tilt_turns = TRUE

/obj/structure/vehicleparts/movement/sail/bowsprit
	tilt_icon = 'icons/effects/tilt_ship_bowsprit.dmi'
	tilt_foot = 30
	tilt_reaches = 0

/obj/structure/vehicleparts/movement/sail/tilt_look()
	return "[crows_nest ? "nest" : "mast"]_[icon_state]"

/obj/structure/vehicleparts/movement/sail/bowsprit/tilt_look()
	return icon_state

/obj/structure/vehicleparts/movement/sail/tilt_model_hung()
	return list(pixel_w, pixel_z)

// The lookout stands in the crow's nest.
/obj/structure/vehicleparts/movement/sail/tilt_over_people()
	return crows_nest

/// Returns how many pixels over the deck A is on a tilted screen, up the mast it has climbed.
/proc/tilt_aloft(atom/A)
	if (!ismob(A))
		return 0
	var/mob/M = A
	var/obj/structure/vehicleparts/movement/sail/mast = M.climbed_tree
	return istype(mast) && mast.loc == M.loc ? (mast.crows_nest ? MAST_NEST : MAST_YARD) : 0

/// Returns the set sails that hide the player from a camera at bearing.
/datum/free_view/proc/hiding_sails(bearing)
	. = list()
	var/mob/who = owner?.mob
	if (!who || !length(sun_mast_casters) || get_turf(who) != centre)
		return
	var/s = sin(bearing)
	var/c = cos(bearing)
	var/feet = lift_of(who)
	for (var/obj/structure/vehicleparts/movement/sail/M as anything in sun_mast_casters)
		if (M.z != centre.z || M.icon_state != M.movement_icon || !isturf(M.loc) || istype(M, /obj/structure/vehicleparts/movement/sail/bowsprit))
			continue
		var/x = M.x - centre.x
		var/y = M.y - centre.y
		if (abs(x) > 5 || abs(y) > 5)
			continue
		// How far up the screen the sail begins and ends from the player's tile, and how far aside its middle is.
		var/row = (x * s + y * c) * 32 * owner.view_squash
		var/deck = row + lift_of(M)
		if (row >= 0 || deck + SAIL_FOOT >= feet + 32 - SAIL_SHOWS || deck + MAST_YARD <= feet + SAIL_SHOWS)
			continue
		var/turned = bearing + tilt_model_turned(M)
		if (abs((x * c - y * s) * 32 + sin(turned) * SAIL_BELLY) < abs(cos(turned)) * SAIL_HALF + SAIL_SHOWS)
			. += M

#undef MAST_YARD
#undef MAST_NEST
#undef SAIL_FOOT
#undef SAIL_HALF
#undef SAIL_BELLY
#undef SAIL_SHOWS
