// ============================================================
// Structures on a storey with no level of its own (loft_storeys.dm, the
// cabins and holds below a ship's deck in naval/below_deck.dm)
// ------------------------------------------------------------
// Someone on a loft or below deck stands on the tile of the floor under the
// storey, so anything they build from a stack would land in the room or on
// the deck underneath. A structure they build is built up there instead, as
// a fitting of the storey they stand on: a bunk, a table, a chest, a door, an
// engine, a fuel tank, a shell rack. A fitting is
//   - drawn at that storey's invisibility, over its floor (STOREY_FITTING_LAYER),
//     so only the people on the storey see it;
//   - on that storey for reach (storey_of in loft_storeys.dm), so only they can
//     use it;
//   - solid only to the people on its storey: turf/Enter lets anyone on
//     another storey pass it (storey_apart), and loft_walkable stops the
//     people up there at a dense one (a shut door, a table, an engine);
//   - a chest or crate only takes in, and lets out onto, its own storey
//     (closets.dm), and what it lets out stays up there.
// Cables, pipes and shafts on a storey join only those of their own storey:
// cable risers (cable_risers.dm), gear boxes and floor sleeves
// (storey_plumbing.dm) join two storeys of a tile.
// Floors and walls are not fittings: a storey has its own (loft floors and
// loft walls). Masts and stairs are refused (storey_fitting_type).
// A fitting keeps storey_fitting in a save and on a sea crossing, and takes
// its look back on load (after_load in demonstrations.dm calls
// storey_fitting_loaded). Taking one down works as on the ground.
// ============================================================

#define STOREY_FITTING_LAYER 9.15

/obj
	// The storey this structure or machine was built on as a fitting: 0 for the
	// ordinary world, 1 for a loft or a ship's upper deck, -1 below a ship's deck.
	var/storey_fitting = 0

// A machine set up, or restored from a save, on a storey (as /obj/structure's in
// power_points.dm and demonstrations.dm).
/obj/machinery/on_runtime_spawn()
	..()
	storey_fitting_from_builder(usr)

/obj/machinery/after_load()
	..()
	if (storey_fitting)
		storey_fitting_loaded()

// A machine saves only its type's listed fields (get_saved_vars): its storey too.
/obj/machinery/get_saved_vars()
	. = ..()
	if (storey_fitting)
		. |= "storey_fitting"

/obj/structure/loft
	// Whether people on this storey can build structures on it.
	var/room_for_fittings = TRUE

// Under the floorboards there is room to crawl, not to build.
/obj/structure/loft/crawlspace
	room_for_fittings = FALSE

/// Returns TRUE when path may be built as a fitting of a storey.
/proc/storey_fitting_type(path)
	// Machines stand on storeys too: a washing machine, a lathe, a generator.
	if (ispath(path, /obj/machinery))
		return TRUE
	if (!ispath(path, /obj/structure))
		return FALSE
	// A ladder from a ship's upper deck up to her second deck stands on the upper deck.
	if (ispath(path, /obj/structure/loft_stairs/deck_ladder/upper))
		return TRUE
	// A hatch down into a ship's bilge stands in the floor of her hold (naval/hull_bilge.dm).
	if (ispath(path, /obj/structure/loft_stairs/below_deck/hatch/bilge))
		return TRUE
	// Parts of a storey, ways between levels, and what needs the open sky or the
	// ground: a mast, a vehicle frame, a deck locker on the open deck.
	for (var/kind in list(/obj/structure/loft, /obj/structure/loft_stairs, /obj/structure/multiz, /obj/structure/closet/deck_locker, /obj/structure/vehicleparts/movement/sail, /obj/structure/vehicleparts/frame, /obj/structure/wild))
		if (ispath(path, kind))
			return FALSE
	return TRUE

// Someone on a loft or below deck would build onto the floor under them.
// A structure is built up there instead, as a fitting of their storey. A
// crawlspace has no room for any.
/// Returns why user cannot build path where they stand on a storey, or null.
/proc/storey_build_refusal(mob/user, path)
	if (!ismob(user) || !user.loft_floor)
		return null
	if (user.loft_floor.room_for_fittings && storey_fitting_type(path))
		return null
	// An item made up there is put down on the storey it was made on (storey_fitting_settle).
	if (ispath(path, /obj/item))
		return null
	// A carpet or tiles laid up there: a finish on the boards (storey_floor_finish.dm).
	if (storey_floor_finish_type(path) && storey_floor_finish_target(user))
		return storey_floor_finish_refusal(user, path)
	// A wall of any kind, built up there as a wall of the storey (storey_walls.dm).
	if (storey_wall_type(path) && user.loft_floor.room_for_fittings && !istype(user.loft_floor, /obj/structure/loft/below_deck))
		return null
	// A storey built on from the one below: its rules are storey_land_build_refusal's (storey_building.dm).
	if (storey_built_piece_type(path) && user.loft_floor.room_for_fittings && !istype(user.loft_floor, /obj/structure/loft/below_deck))
		return null
	// The next scaffold section up: its rules are scaffold_build_refusal's (storey_scaffolding.dm).
	if (ispath(path, /obj/structure/loft_stairs/scaffold) && user.loft_floor.room_for_fittings && !istype(user.loft_floor, /obj/structure/loft/below_deck))
		return null
	if (istype(user.loft_floor, /obj/structure/loft/below_deck))
		return "That can't be built below deck. Lay below-deck planking for a floor; build the rest on deck."
	// Down in a cellar or the rock there is no downstairs to send them to.
	if (user.loft_floor.earth_bound)
		return "That can't be built down here. Build walls, lay a floor over the earth, and set up furniture and machines as anywhere else."
	var/obj/covers/C = ispath(path, /obj/covers) ? path : null
	if (C && initial(C.wall))
		return "You can't build that up here. Build a solid wall, or hang a door or window in a gap between walls."
	return "You can't build that up here: build it downstairs."

/// Makes O, just built by user, a fitting of the storey user stands on.
/proc/storey_fitting_settle(atom/O, mob/user)
	// A storey's own floor, wall or stairs takes its builder's storey (storey_building.dm).
	if (storey_piece_settle(O, user))
		return
	// A scaffold section: its frame on the builder's storey, its platform a storey up (storey_scaffolding.dm).
	if (scaffold_settle(O, user))
		return
	// An item made up there is put down on its boards, not on the room below.
	if (istype(O, /obj/item) && ismob(user) && user.loft_floor && isturf(O.loc))
		var/obj/item/I = O
		I.loft_item_put_up(user.loft_floor.storey)
		return
	if (!(istype(O, /obj/structure) || istype(O, /obj/machinery)) || !ismob(user) || !user.loft_floor)
		return
	var/obj/S = O
	S.storey_fitting_put(user.loft_floor.storey)

// Built any other way than from a stack (a cable laid from a coil, a kit
// unfolded, a machine set up) by someone up on a storey beside it: a fitting
// of their storey too. /obj/structure/on_runtime_spawn (power_points.dm) calls it.

/// Makes this new structure a fitting of the storey that builder, beside it, stands on.
/obj/proc/storey_fitting_from_builder(mob/builder)
	// Set up by someone aboard an aircraft or airship in the sky storey, on her:
	// it flies with her (aircraft_surface_flight.dm).
	// Its deck is set first: marking it aboard reads it (hull_sea_storeys.dm).
	var/aboard = ismob(builder) && builder.aloft_in && isturf(loc) && get_dist(loc, builder) <= 1 && aloft_aboard(builder) && aloft_carrier_holds(builder.aloft_in, src)
	if (!storey_fitting && ismob(builder) && builder.loft_floor && builder.loft_floor.room_for_fittings)
		var/turf/T = get_turf(src)
		if (T && T.z == builder.z && get_dist(T, builder) <= 1 && storey_fitting_type(type) && loft_at(T, builder.loft_floor.storey))
			storey_fitting_put(builder.loft_floor.storey)
	if (aboard)
		aloft_mark(src, builder.aloft_in)

/// Makes this structure or machine a fitting of storey on its tile; storey 0 puts it back on the ground.
/obj/proc/storey_fitting_put(storey)
	var/was = storey_fitting
	storey_fitting = storey
	storey_plan_changed()
	if (!storey && was)
		// Down on the ground: seen by everyone, drawn as it normally is.
		invisibility = initial(invisibility)
		layer = initial(layer)
		if (initial(opacity))
			set_opacity(TRUE)
		return
	storey_fitting_show()

/// Draws this fitting on its storey: hidden from the other storeys, over the storey's floor.
/obj/proc/storey_fitting_show()
	if (!storey_fitting)
		return
	storey_things_laid = TRUE // storey_world_queries.dm
	var/obj/structure/loft/L = loft_at(get_turf(src), storey_fitting)
	invisibility = seen_from_below() ? 0 : L ? L.hide_level : storey_hide_level(storey_fitting)
	layer = STOREY_FITTING_LAYER
	// Opaque, it would darken and blind the other storeys of its tile too.
	if (opacity)
		set_opacity(FALSE)

/// Returns whether this fitting of a storey hangs in the open, in sight from the storeys below it as well.
/obj/proc/seen_from_below()
	return FALSE

/// Takes this fitting's look back after a load or a crossing.
/obj/proc/storey_fitting_loaded()
	storey_fitting_show()

// A load makes it on the ground and then says its storey: only now can it join
// the tables beside it there, and they it.
/obj/structure/table/storey_fitting_loaded()
	..()
	update_icon()
	update_neighbor_table_icons()

// A chest on a storey lets its things out onto that storey.
/// Puts I, just let out of closet K, on K's storey.
/proc/storey_fitting_drop(obj/structure/closet/K, obj/item/I)
	if (!K || !K.storey_fitting || !istype(I) || !isturf(I.loc))
		return
	I.loft_item_put_up(K.storey_fitting)

// Any structure or machine on a storey (stoves, bookcases, bins, refineries,
// workbenches, etc.) keeps items it drops or empties onto a turf on its storey.
/obj/Exited(atom/movable/AM, atom/newloc)
	. = ..()
	if (storey_fitting && isturf(newloc) && istype(AM, /obj/item) && !istype(AM, /obj/item/projectile))
		var/obj/item/I = AM
		if (!I.loft_item && !I.aloft_in)
			I.loft_item_put_up(storey_fitting)

/// Returns TRUE when nobody can stand on the tile with this. A whole pane of glass is not dense, so its type says so itself.
/obj/proc/fills_tile()
	return density && !(flags & ON_BORDER)

/// Returns TRUE when a fitting that is solid to its storey stands on T on that storey.
/proc/storey_fitting_blocks(turf/T, storey)
	if (!T)
		return FALSE
	for (var/obj/S in T) // any storey: the storey is checked below
		if (S.storey_fitting && S.storey_fitting == storey && S.fills_tile())
			return TRUE
	return FALSE

// A door, window or railing on a storey stands on a tile edge.
/// Returns TRUE when a solid edge fitting of storey stands between here and the next tile dest.
/proc/storey_fitting_edge_blocks(turf/here, turf/dest, storey)
	if (!here || !dest)
		return FALSE
	// Off a siege tower deck only across its lowered bridge (siege_tower.dm).
	var/tower_rule = siege_tower_edge_rule(here, dest, storey)
	if (tower_rule)
		return tower_rule > 0
	var/way = get_dir(here, dest)
	for (var/obj/S in here) // any storey: the storey is checked below
		if (S.storey_fitting && S.storey_fitting == storey && S.density && (S.flags & ON_BORDER) && (S.dir & way))
			return TRUE
	var/back = get_dir(dest, here)
	for (var/obj/S in dest) // any storey: the storey is checked below
		if (S.storey_fitting && S.storey_fitting == storey && S.density && (S.flags & ON_BORDER) && (S.dir & back))
			return TRUE
	return FALSE

// turf/Enter: a structure built on a storey over or under the mover is not in
// its way, and a mover up there is not stopped by what stands below it.
/// Returns TRUE when O and mover are on different storeys and O is a fitting.
/proc/storey_apart(atom/movable/O, atom/movable/mover)
	// One aboard an aircraft in the sky, the other not (aircraft_surface_flight.dm).
	if (aloft_apart(O, mover))
		return TRUE
	if (!isobj(O))
		return FALSE
	var/obj/S = O
	if (!S.storey_fitting)
		return FALSE
	return storey_of(mover) != S.storey_fitting

/// Returns TRUE when a table built as a fitting of storey stands on T.
/proc/storey_fitting_surface(turf/T, storey)
	if (!T)
		return FALSE
	for (var/obj/structure/table/S in T) // any storey: the storey is checked below
		if (S.storey_fitting && S.storey_fitting == storey)
			return TRUE
	return FALSE

#undef STOREY_FITTING_LAYER
