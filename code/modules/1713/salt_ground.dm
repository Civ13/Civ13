// Salt ground: brine and rock salt (docs/salt-ground.md; underground storeys
// plan, phase 2c). Inland settlements get a source of salt that is not the sea.
//
// Some 8x8 tile cells lie over old salt beds, laid out from the map seed: a
// quarter of dry desert cells, fewer in semi-arid and savanna lands, a few
// elsewhere. Over a salt bed:
// - the ground shows it: a well digger smells salt in the earth, springs
//   and puddles taste faintly of it, and a prospector's auger brings up salt
//   crusts (the signs; they never say how deep or how much);
// - a dug well SALT_BRINE_DEPTH spits deep or more draws brine: water with
//   SALT_BRINE_SHARE of salt in it on top (the sea has 4%). It is no good
//   for drinking; boiled in a pot on a stove it leaves salt piles (oven.dm);
// - the rock of the shallow rock storeys (depth band 1) holds rock salt
//   seams, which break out as lumps of rock salt.
// Nothing is stored: every answer comes from the seed.

#define SALT_CELL 8
#define SALT_BRINE_DEPTH 3      // spits a dug well must reach to draw brine
#define SALT_BRINE_SHARE 0.08   // salt added per unit of brine drawn
#define SALT_ROCK_CHANCE 30     // weight of a rock salt seam in the rock of a salt bed, depth band 1
#define SALT_GROUND_SALT 5281

/// Returns the chance in percent that a cell with this climate lies over a salt bed.
/proc/salt_ground_odds(climate)
	switch (climate)
		if ("desert")
			return 25
		if ("semiarid")
			return 15
		if ("savanna")
			return 8
	return 4

/// Returns TRUE when T lies over a salt bed.
/proc/salt_ground_at(turf/T)
	if (!T)
		return FALSE
	var/cx = round((T.x - 1) / SALT_CELL)
	var/cy = round((T.y - 1) / SALT_CELL)
	var/turf/M = locate(min(world.maxx, 1 + cx * SALT_CELL + SALT_CELL / 2), min(world.maxy, 1 + cy * SALT_CELL + SALT_CELL / 2), underground_surface_z())
	var/area/A = M ? get_area(M) : null
	var/h = offshore_field_hash(dug_underground_seed() + SALT_GROUND_SALT, cx, cy, 0) // offshore_rig.dm
	return (h % 100) < salt_ground_odds(A ? A.climate : null)

/// Returns TRUE when this sink draws brine: a dug well deep enough over a salt bed.
/obj/structure/sink/proc/draws_brine()
	return dug_depth >= SALT_BRINE_DEPTH && salt_ground_at(get_turf(src))

/// Puts the salt of amount units of brine into RG when this well draws brine, and returns the salt added (0 otherwise): the caller adds that much less water.
/obj/structure/sink/proc/brine_fill(obj/item/weapon/reagent_containers/RG, amount)
	if (amount <= 0 || !RG || !RG.reagents || !draws_brine())
		return 0
	var/list/accepted = list()
	RG.reagents.add_reagent("sodiumchloride", amount * SALT_BRINE_SHARE, accepted_amount = accepted)
	return accepted["amount"] || 0

/// Tells user when this water source shows a salt bed under it.
/obj/structure/sink/proc/salt_ground_examine(mob/user)
	if (!salt_ground_at(get_turf(src)))
		return
	if (draws_brine())
		to_chat(user, SPAN_WARNING("Its water is brine, far too salty to drink. Boiled in a pot on a stove, it leaves salt behind."))
	else
		to_chat(user, SPAN_NOTICE("Its water tastes faintly of salt."))

/// Returns the weight of a rock salt seam in the rock of storey under surface: only over a salt bed, in depth band 1.
/proc/salt_rock_chance(turf/surface, depth)
	return depth == 1 && salt_ground_at(surface) ? SALT_ROCK_CHANCE : 0

/obj/item/weapon/reagent_containers/food/condiment/saltpile/rock
	name = "lump of rock salt"
	desc = "Salt broken out of a seam in the rock. Crush a little off into your food, or carry it off to trade."
	color = "#e8dccf"
	volume = 40
	possible_transfer_amounts = list(1, 10)

/obj/item/weapon/reagent_containers/food/condiment/saltpile/rock/New(loc, initial_salt = 40)
	..(loc, initial_salt)

#undef SALT_CELL
#undef SALT_BRINE_DEPTH
#undef SALT_BRINE_SHARE
#undef SALT_ROCK_CHANCE
#undef SALT_GROUND_SALT
