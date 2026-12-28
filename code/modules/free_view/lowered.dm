// Hulls that are cut down for whoever is inside, on a tilted screen (tilt.dm).
//
// The view cuts the walls of a building away in front of the player. A hull made of structures with pictures from every
// side (models.dm) has none, and would hide everyone in it from themselves. So the floor in there names what walls it in
// (tilt_walls()), and the pieces of that on the player's side are drawn from their tilt_low pictures, a hull cut to its
// foot. Everybody outside goes on seeing the whole hull.
//
// A landed craft's roof is a structure too (tilt_roof in models.dm). tilt_cut() names what a craft leaves out for whoever
// is in it or right behind it. A roof's tilt_low picture is an empty one.
//
// A set sail has no such pictures: one that hides the player is seen through (rigging.dm).

#define LOWERED_REACH 6 // tiles from a landed craft in which it can hide somebody
#define SEEN_THROUGH 0.35 // how much is left of what hides the player and can't be cut down

/obj/structure/var/tilt_low = null // the name of its pictures from every side cut down to its foot, or null

/datum/free_view/var/list/lowered = list() // thing drawn cut down for this player = TRUE

/// Returns the structures that wall in whoever stands here, each facing out, or null.
/turf/proc/tilt_walls()
	return null

/// Works out which walls round the player are cut down now, and has the pictures of those that changed made again.
/datum/free_view/proc/lowered_look(tilted)
	var/list/now = list()
	if (tilted && centre)
		var/list/near = near_sides(bearing_now())
		for (var/obj/structure/S as anything in centre.tilt_walls())
			if (S.tilt_low && (S.dir in near))
				now[S] = TRUE
		for (var/obj/structure/landed_lander/L as anything in landed_landers)
			if (L.z == centre.z && get_dist(L, centre) <= LOWERED_REACH)
				for (var/S in L.tilt_cut(centre, bearing_now()))
					now[S] = TRUE
		for (var/S in hiding_sails(bearing_now()))
			now[S] = TRUE
	var/list/changed = (lowered - now) + (now - lowered)
	if (changed.len)
		settled_for = null // the look that would pass over them goes over everything
	for (var/A in changed)
		var/list/pic = shown[A]
		if (pic)
			pic[FREE_PIC_LOOK] = null
	lowered = now

/// Returns model, how A is drawn from every side (tilt_model()), as this player sees it.
/datum/free_view/proc/model_for(atom/A, list/model)
	var/obj/structure/S = A
	if (!lowered[A] || !S.tilt_low)
		return model
	. = model.Copy()
	.[2] = S.tilt_low

/// Returns the alpha of the picture of A from every side: what hides the player and can't be cut down is seen through.
/datum/free_view/proc/model_alpha(atom/A)
	var/obj/structure/S = A
	return lowered[A] && !S.tilt_low ? A.alpha * SEEN_THROUGH : A.alpha

#undef LOWERED_REACH
#undef SEEN_THROUGH
