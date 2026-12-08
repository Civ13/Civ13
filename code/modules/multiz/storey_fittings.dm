// ============================================================
// Furniture on a storey with no level of its own (loft_storeys.dm, and the
// cabins below a ship's deck in naval/below_deck.dm)
// ------------------------------------------------------------
// Someone on a loft or below deck stands on the tile of the floor under the
// storey, so anything they build from a stack would land in the room or on
// the deck underneath. Building is refused there, except for furniture: a
// bed or bunk, a chair, a table, a chest, crate or cupboard. Those are built
// as fittings of the storey the builder stands on:
//   - drawn at that storey's invisibility, over its floor (STOREY_FITTING_LAYER),
//     so only the people on the storey see them;
//   - on that storey for reach (storey_of in loft_storeys.dm), so only they can
//     use them;
//   - never solid to the room or deck underneath. A table or a shut chest
//     still stops the people on the storey (loft_walkable);
//   - a chest or crate only takes in, and lets out onto, its own storey
//     (closets.dm), and what it lets out stays up there.
// A fitting keeps storey_fitting in a save and on a sea crossing, and takes
// its look back on load (after_load in demonstrations.dm calls
// storey_fitting_loaded). Taking one down works as on the ground.
// ============================================================

#define STOREY_FITTING_LAYER 9.15

/obj/structure
	// The storey this was built on as a fitting: 0 for the ordinary world,
	// 1 for a loft or a cabin below deck.
	var/storey_fitting = 0
	// TRUE when it is solid to the people on its storey (a table, a shut chest).
	var/storey_blocks = FALSE

/// Returns TRUE when path may be built as a fitting of a storey.
/proc/storey_fitting_type(path)
	if (ispath(path, /obj/structure/closet/deck_locker) || ispath(path, /obj/structure/closet/body_bag) || ispath(path, /obj/structure/closet/crate/cart) || ispath(path, /obj/structure/closet/crate/sandbags))
		return FALSE
	return ispath(path, /obj/structure/bed) || ispath(path, /obj/structure/table) || ispath(path, /obj/structure/closet)

// Someone on a loft or below deck would build onto the floor under them.
// Furniture is built up there instead, as a fitting of their storey. A
// crawlspace (storey below 0) has no room for any.
/// Returns why user cannot build path where they stand on a storey, or null.
/proc/storey_build_refusal(mob/user, path)
	if (!ismob(user) || !user.loft_floor)
		return null
	if (user.loft_floor.storey > 0 && storey_fitting_type(path))
		return null
	if (istype(user.loft_floor, /obj/structure/loft/below_deck))
		return "There is no room to build that below deck. Only furniture fits down here: build the rest on deck."
	return "You can't build that up here. Only furniture fits up here: build the rest downstairs."

/// Makes O, just built by user, a fitting of the storey user stands on.
/proc/storey_fitting_settle(atom/O, mob/user)
	if (!istype(O, /obj/structure) || !ismob(user) || !user.loft_floor)
		return
	var/obj/structure/S = O
	S.storey_fitting = user.loft_floor.storey
	S.storey_blocks = !!S.density
	S.storey_fitting_show()

/// Draws this fitting on its storey: hidden from below, over the storey's floor, never solid to the room underneath.
/obj/structure/proc/storey_fitting_show()
	if (!storey_fitting)
		return
	var/obj/structure/loft/L = loft_at(get_turf(src), storey_fitting)
	invisibility = L ? L.hide_level : loft_see_invisible()
	layer = STOREY_FITTING_LAYER
	density = FALSE

/// Takes this fitting's look back after a load or a crossing.
/obj/structure/proc/storey_fitting_loaded()
	storey_fitting_show()

// A chest on a storey lets its things out onto that storey.
/// Puts I, just let out of closet K, on K's storey.
/proc/storey_fitting_drop(obj/structure/closet/K, obj/item/I)
	if (!K || !K.storey_fitting || !istype(I) || !isturf(I.loc))
		return
	I.loft_item_put_up()

/// Returns TRUE when a fitting that is solid to its storey stands on T on that storey.
/proc/storey_fitting_blocks(turf/T, storey)
	if (!T)
		return FALSE
	for (var/obj/structure/S in T)
		if (S.storey_fitting && S.storey_fitting == storey && S.storey_blocks)
			if (istype(S, /obj/structure/closet))
				var/obj/structure/closet/K = S
				if (K.opened)
					continue
			return TRUE
	return FALSE

/// Returns TRUE when a table built as a fitting of storey stands on T.
/proc/storey_fitting_surface(turf/T, storey)
	if (!T)
		return FALSE
	for (var/obj/structure/table/S in T)
		if (S.storey_fitting && S.storey_fitting == storey)
			return TRUE
	return FALSE

#undef STOREY_FITTING_LAYER
