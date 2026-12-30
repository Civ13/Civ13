// Props and roof falls in the rock storeys (phase 2d of the underground storeys
// plan, docs/rock-storeys.md "Props and roof falls").
//
// Hard rock stands on its own, but the soft beds (storey_rock_strata.dm) do
// not: a wide gallery in clay, shale or sandstone needs propping. Breaking a
// face opens a tile whose roof is held when
// - a mine support or stone pillar stands on that storey within 2 tiles (built
//   down there it is a fitting of the storey, storey_fittings.dm), or
// - the tile lies in hard rock: limestone, marble, granite or basalt, or
// - it is still a narrow tunnel: at least five of the eight tiles round it are
//   undug rock.
// An unheld tile may fall in as it opens: rocks come down on everyone within a
// tile on that storey, and the new tile fills with fallen rock that breaks out
// quickly for stone. What it gave comes out at the miner's feet. The soft beds
// warn of it when their faces are examined. Natural caverns stand as found.

#define ROCK_PROP_REACH 2
#define ROCK_TUNNEL_ROCK 5 // undug tiles round an opened one that still hold its roof

/obj/structure/rock_face
	// Rock that fell in from an unpropped roof: breaks out quickly, holds nothing.
	var/rubble = FALSE

/// Percent chance an unheld roof falls in when a tile of bed opens, by bed.
/proc/rock_roof_fall_bed_chance(bed)
	switch (bed)
		if ("clay")
			return 40
		if ("shale", "dark sandstone")
			return 25
		if ("sandstone")
			return 15
	return 0

/// TRUE when a mine support or pillar stands on storey within reach of T.
/proc/rock_prop_near(turf/T, storey)
	for (var/obj/structure/mine_support/S in range(ROCK_PROP_REACH, T))
		if (!QDELETED(S) && S.storey_fitting == storey)
			return TRUE
	return FALSE

/// TRUE when the roof of the gallery tile of storey at T is held: propped, hard rock, or a narrow tunnel.
/proc/rock_gallery_held(turf/T, storey)
	if (!T || !rock_storey(storey))
		return TRUE
	if (!rock_roof_fall_bed_chance(rock_strata_at(T, storey)))
		return TRUE
	if (rock_prop_near(T, storey))
		return TRUE
	var/solid = 0
	for (var/turf/N in orange(1, T))
		if (!loft_at(N, storey))
			solid++
	return solid >= ROCK_TUNNEL_ROCK

/// Rolls a roof fall over the gallery tile of storey at T just opened by H. Returns TRUE when it fell in and filled.
/proc/rock_roof_fall(turf/T, storey, mob/living/human/H)
	if (rock_gallery_held(T, storey))
		return FALSE
	if (!prob(rock_roof_fall_bed_chance(rock_strata_at(T, storey))))
		return FALSE
	playsound(T, 'sound/effects/rocksfalling.ogg', 75, 0, 2)
	T.visible_message(SPAN_DANGER("The unpropped roof gives way and rock comes crashing down!"))
	var/someone_under = FALSE
	for (var/mob/living/M in range(1, T))
		if (storey_of(M) != storey)
			continue
		M.adjustBruteLoss(rand(9, 21))
		M.Weaken(12)
		if (get_turf(M) == T)
			someone_under = TRUE
	if (someone_under)
		return FALSE
	rock_storey_fill(T, storey)
	return TRUE

/// Fills the gallery tile of storey at T back in with fallen rock. Returns the new face.
/proc/rock_storey_fill(turf/T, storey)
	var/obj/structure/loft/cellar/rock/R = loft_at(T, storey)
	if (istype(R))
		qdel(R)
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (!F)
		F = new(T)
		F.storey_fitting_put(storey)
	F.vein = null
	F.rubble = TRUE
	F.rock_face_look()
	F.rock_face_kept_update() // fallen rock is not what the seed makes: the save keeps it
	rock_sight_bump(T)
	return F

/// The warning a soft bed's face gives when examined, or null.
/proc/rock_roof_warning(turf/T, storey)
	var/bed = rock_strata_at(T, storey)
	if (!rock_roof_fall_bed_chance(bed))
		return null
	return "This [bed] is soft and crumbles under the pick. Prop any gallery wider than a tunnel with mine supports, or the roof may come down."

#undef ROCK_PROP_REACH
#undef ROCK_TUNNEL_ROCK
