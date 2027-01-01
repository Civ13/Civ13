// Ceilings with an available upper plane have two faces of one slab. Coordinates
// and an ID, rather than cross-level references, survive per-level saves.
#define BUILDING_MAX_Z 32
#define BUILDING_EXTRA_LEVELS 15
#define BUILDING_MAX_LEVEL_CELLS 2000000

var/building_allocating_z = 0
var/building_compiled_maxz = 0

/// Returns the number of map levels the world had when compiled, remembered on first use.
/proc/building_base_maxz()
	if (!building_compiled_maxz)
		building_compiled_maxz = world.maxz
	return building_compiled_maxz

/// Returns TRUE when T is open sky or a broken floor that can be built over.
/proc/building_open_turf(turf/T)
	return istype(T, /turf/sky) || istype(T, /turf/floor/broken_floor)

// Native expansion creates world.turf on every cell of the plane in one step
// that cannot yield. With open air as the default the plane is already right;
// a fixture whose default differs replaces those cells in batches.
/// Adds a new building level at target_z. Returns TRUE on success, or FALSE when allocation is busy or not allowed.
/proc/building_allocate_level(target_z, bootstrap = FALSE, datum/new_z_reservation/reservation)
	if ((persistence_save_in_progress && !bootstrap) || building_allocating_z || target_z != world.maxz + 1 || target_z > BUILDING_MAX_Z || target_z > building_base_maxz() + BUILDING_EXTRA_LEVELS || world.maxx * world.maxy > BUILDING_MAX_LEVEL_CELLS)
		world_z_budget.last_error = "The level request is not sequential, or allocation/save ownership is busy."
		return FALSE
	var/own_reservation = !reservation
	if (own_reservation)
		reservation = world_z_budget.reserve(target_z, bootstrap ? "restore" : "roof")
	if (!reservation)
		return FALSE
	if (!world_z_budget.claim_level(reservation, target_z))
		if (own_reservation)
			world_z_budget.finish(reservation, FALSE)
		return FALSE
	building_allocating_z = target_z
	try
		world.maxz = target_z
		if (world.turf != /turf/sky/building)
			for (var/x = 1 to world.maxx)
				for (var/y = 1 to world.maxy)
					new /turf/sky/building(locate(x, y, target_z))
				TICK_CHECK
	catch (var/exception/allocation_error)
		world_z_budget.finish(reservation, FALSE)
		// Keep the busy flag: a partly initialized native grid requires restart.
		throw allocation_error
	building_allocating_z = 0
	if (own_reservation)
		return world_z_budget.finish(reservation, world.maxz == target_z)
	return world.maxz == target_z

/// Unlike broken_floor, empty building sky has no global rendering registry or
/// sleeping constructor per cell. Only entrants need to inspect the level below.
/turf/sky/building
	name = "open air"
	desc = "There is no floor here."

/// An empty cell of a plane under allocation (and unloaded streamed ground)
/// deliberately inherits no New() proc at all: native grid growth skips DM
/// constructor dispatch completely, keeping compiled defaults and zero registry
/// or lighting cost until ChangeTurf() (turf_changing.dm) or building_wake()
/// activates the cell.

/turf/sky/building/Entered(atom/movable/A, atom/old_loc)
	// Lighting renderers belong to their turf; they are not falling cargo.
	if (istype(A, /atom/movable/lighting_overlay) || istype(A, /atom/movable/lighting_fullbright))
		return
	if (!A || !A.loc || istype(A, /obj/covers) || istype(A, /obj/roof) || isobserver(A) || (locate(/obj/covers) in src) || (locate(/obj/structure/multiz/ladder) in src) || trapdoor_shut_at(src))
		return
	if (istype(A, /obj/effect) || istype(A, /obj/item/projectile))
		return
	// A shut trapdoor is floor (castle_traps.dm).
	if (castle_trapdoor_holds(src, A))
		return
	// An airborne aircraft is the floor for what it carries.
	var/aircraft_holds = text2path("/proc/aircraft_holds")
	if (aircraft_holds && call(aircraft_holds)(src, A))
		return
	var/below_z = multiz_level_below(z)
	var/turf/below = below_z ? locate(x, y, below_z) : null
	// Open air over stairs is a stairwell: walk down instead of falling.
	if (below && stairs_soft_descent(A, below))
		return
	if (below)
		if (ishuman(A))
			var/mob/living/human/H = A
			H.fall_to_lower_level(below, FALSE, old_loc)
			return
		A.forceMove(below)
		// A falling item hits whoever it lands on (castle_pour.dm).
		if (isitem(A) && A.loc == below)
			var/obj/item/fallen = A
			falling_item_strike(fallen, below)
			if (!QDELETED(fallen) && fallen.loc == below)
				fallen.landed_from_fall(below)
		else if (A.loc == below)
			canopy_fall_impact(below, storey_top_floor(below), A)
		if (isliving(A))
			to_chat(A, SPAN_WARNING("The floor gives way beneath you!"))

/// Returns the support tier this atom gives to what is built on it. Zero by default.
/atom/proc/building_support_tier()
	return 0

/obj/structure/roof_support/building_support_tier()
	return health > 0 && !gc_destroyed && !gcDestroyed ? BUILDING_TIER_WOOD : 0

/obj/structure/roof_support/admin/building_support_tier()
	return !gc_destroyed && !gcDestroyed ? BUILDING_TIER_STEEL : 0

/obj/structure/mine_support/stone/building_support_tier()
	return health > 0 && !gc_destroyed && !gcDestroyed ? BUILDING_TIER_STONE : 0

/obj/structure/mine_support/stone/concrete/building_support_tier()
	return health > 0 && !gc_destroyed && !gcDestroyed ? BUILDING_TIER_CONCRETE : 0

/obj/covers/building_support_tier()
	if (!wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return 0
	switch (lowertext(material))
		if ("steel", "iron")
			return BUILDING_TIER_STEEL
		if ("concrete")
			return BUILDING_TIER_CONCRETE + building_brace_tier_bonus(src)
		if ("stone")
			return BUILDING_TIER_STONE + building_brace_tier_bonus(src)
		if ("clay")
			return BUILDING_TIER_CLAY
		if ("wood")
			return building_light_wall() ? BUILDING_TIER_LIGHT : BUILDING_TIER_WOOD
	return BUILDING_TIER_LIGHT

/// Returns TRUE when this wooden wall is a screen, not a frame: straw, cloth, paper, bamboo or board, which carries no more than earth does.
/obj/covers/proc/building_light_wall()
	return FALSE

/obj/covers/straw_wall/building_light_wall()
	return TRUE

/obj/covers/tent/building_light_wall()
	return TRUE

/obj/covers/divider_wall/building_light_wall()
	return TRUE

/obj/covers/wood_wall/bamboo/building_light_wall()
	return TRUE

/obj/covers/wood_wall/shoji/building_light_wall()
	return TRUE

/obj/covers/wood_wall/shoji_divider/building_light_wall()
	return TRUE

/obj/covers/wood_wall/particle_board/building_light_wall()
	return TRUE

/obj/covers/snow_wall/building_light_wall()
	return TRUE

/obj/covers/vault/building_support_tier()
	return health > 0 && !gc_destroyed && !gcDestroyed ? BUILDING_TIER_CONCRETE : 0

/// Mud brick: its material reads "Stone" for slits and salvage, but sun-dried clay carries less than cut stone.
/obj/covers/clay_wall/building_support_tier()
	if (!wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return 0
	return BUILDING_TIER_CLAY + building_brace_tier_bonus(src)

/// Metal panelling on a steel frame.
/obj/covers/metal/building_support_tier()
	if (!wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return 0
	return BUILDING_TIER_STEEL

/// A concrete wall is cast from cement bricks. Its material reads "Stone" for
/// slits and salvage, but it carries what a concrete pillar carries.
/obj/covers/cement_wall/building_support_tier()
	if (!wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return 0
	return BUILDING_TIER_CONCRETE + building_brace_tier_bonus(src)

/// Jail bars are a grille, not a wall: they keep the roof over a cell up, whatever
/// they are made of, and a storey above it needs a wall, post or pillar of its own.
/obj/covers/jail/building_support_tier()
	if (!wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return 0
	return BUILDING_TIER_BARS

/turf/wall/building_support_tier()
	return BUILDING_TIER_STONE + building_brace_tier_bonus(src)

/// A door stands in a timber frame, whatever the wall beside it is made of.
/obj/structure/simple_door/building_support_tier()
	return !gc_destroyed && !gcDestroyed ? BUILDING_TIER_WOOD : 0

/obj/covers
	var/building_pair_id
	var/building_roof_z = 0

/obj/roof
	var/building_pair_id
	var/building_floor_z = 0

/obj/roof/get_saved_vars()
	. = ..()
	. |= list("building_pair_id", "building_floor_z", "health", "current_area_type", "switch_area", "seasonal_construction_due")

/obj/roof/persistence_runtime_var(key)
	return key == "roof_overlay" || key == "sagging" || ..()

/// Building levels stack over the surface; an added underground level is never one.
/proc/building_upper_z(z)
	return underground_added(z) ? 0 : multiz_level_above(z)

/// Returns the paired floor cover on the level above this roof, or null.
/obj/roof/proc/building_floor()
	if (!building_pair_id || building_floor_z != building_upper_z(z))
		return null
	for (var/obj/covers/C in locate(x, y, building_floor_z))
		if (C.building_pair_id == building_pair_id && C.building_roof_z == z && !C.gc_destroyed && !C.gcDestroyed)
			return C

/// Returns the paired roof on the level below this floor cover, or null.
/obj/covers/proc/building_roof()
	if (!building_pair_id || building_roof_z != multiz_level_below(z))
		return null
	for (var/obj/roof/R in locate(x, y, building_roof_z))
		if (R.building_pair_id == building_pair_id && R.building_floor_z == z && !R.gc_destroyed && !R.gcDestroyed)
			return R

/// Soft ground carries this many storeys; taller buildings need a foundation.
#define BUILDING_UNFOUNDED_STOREYS 2
/// Load that founded ground carries: more than any tier.
#define BUILDING_GROUND_STRENGTH 1000

/// Rock, mapped masonry and built stone or metal floors are foundations.
/turf/proc/building_foundation()
	return FALSE

/turf/wall/building_foundation()
	return TRUE

/turf/floor/plating/building_foundation()
	return TRUE

/turf/floor/rocky/building_foundation()
	return TRUE

/turf/floor/dirt/underground/building_foundation()
	return TRUE

/// Returns TRUE when this cover is a sound stone, metal or concrete floor that can serve as a foundation.
/obj/covers/proc/building_foundation()
	if (wall || incomplete || health <= 0 || gc_destroyed || gcDestroyed)
		return FALSE
	return (lowertext(material) in list("stone", "steel", "iron", "concrete"))

/// A dirt road is packed soil, whatever its parent type is made of.
/obj/covers/roads/dirt/building_foundation()
	return FALSE

/// A ground-floor support is founded on rock or over a stone, brick, concrete
/// or metal floor. Derived from what stands there; nothing is saved for it.
/proc/building_founded(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	if (T.building_foundation())
		return TRUE
	for (var/obj/covers/C in T)
		if (C.building_foundation())
			return TRUE
	return FALSE

/// Set only while building_design_error asks whether a foundation is all that
/// is missing; no proc sleeps while it is set.
var/global/building_assume_founded = FALSE

/// Storeys the ground under a ground-floor support carries.
/proc/building_ground_strength(atom/A)
	return building_assume_founded || building_founded(A) ? BUILDING_GROUND_STRENGTH : BUILDING_UNFOUNDED_STOREYS

/// Returns the sentence that tells a builder how many storeys each material carries.
/proc/building_tier_summary()
	return "Straw, cloth, bamboo and earth walls carry [BUILDING_TIER_LIGHT] storeys, timber [BUILDING_TIER_WOOD], clay brick [BUILDING_TIER_CLAY], stone and brick [BUILDING_TIER_STONE], concrete [BUILDING_TIER_CONCRETE] and steel [BUILDING_TIER_STEEL]."

/// Returns the ordinal name of storey number h.
/proc/building_storey_name(h)
	switch (h)
		if (1)
			return "first"
		if (2)
			return "second"
		if (3)
			return "third"
		if (4)
			return "fourth"
		if (5)
			return "fifth"
	return "[h]th"

/// How far a support holds a slab: pillars reach further than walls.
/proc/building_support_reach(atom/A)
	if (istype(A, /obj/structure/roof_support))
		return 3
	if (istype(A, /obj/structure/mine_support/stone))
		return 2
	// A flying buttress or a corbel lets a wall hold a slab a tile further out.
	if (isturf(A))
		return max(2, building_brace_reach(A))
	if (istype(A, /obj/covers))
		return max(1, building_brace_reach(A))
	if (building_is_window_support(A))
		return 1
	// A wall up on a storey holds the boards beside it, as a built wall does (storey_building.dm).
	if (istype(A, /obj/structure/loft/wall))
		return 1
	return 0

/// What support A stands on: list(storey, strength). Ground is storey 0 and
/// carries anything when founded; an upper floor passes on what holds it.
/proc/building_support_base(atom/A, list/memo, depth = 0)
	var/turf/U = get_turf(A)
	if (!U)
		return null
	// A pillar or wall built up on a loft stands on the loft's floor (storey_support.dm).
	var/on_storey = storey_of(A)
	if (on_storey > 0)
		return storey_piece_base(U, on_storey, memo, depth + 1)
	if (!building_open_turf(U))
		return list(0, building_ground_strength(A))
	// An airship's deck (naval/air_hull.dm) carries what stands on it as
	// unfounded ground does, so her decks above can be held up from it.
	if (locate(/obj/covers/airship_deck) in U)
		return list(0, BUILDING_UNFOUNDED_STOREYS)
	for (var/obj/covers/C in U)
		if (C.gc_destroyed || C.gcDestroyed)
			continue
		var/obj/roof/R = C.building_roof()
		if (R)
			var/list/info = building_slab_info(get_turf(R), memo, depth + 1)
			if (info)
				return info
	return null

/// The storey a roof on T is and the storeys its strongest support chain
/// carries: list(storey, strength), or null when nothing holds it. Every
/// elevated support must lead through a paired slab to real ground, and a chain
/// is as strong as its weakest support. memo keeps each roof tile's answer for
/// one check, so supports shared between tiles are resolved once and the work
/// grows with the size of the building, not exponentially with its height.
/proc/building_slab_info(turf/T, list/memo, depth = 0)
	if (!T || depth > BUILDING_EXTRA_LEVELS)
		return null
	var/known = memo[T]
	if (known)
		return islist(known) ? known : null
	memo[T] = -1
	var/list/best
	for (var/atom/A in range(3, T))
		var/tier = A.building_support_tier()
		if (!tier || get_dist(A, T) > building_support_reach(A))
			continue
		var/list/under = building_support_base(A, memo, depth)
		if (!under)
			continue
		var/h = under[1] + 1
		// A chain is as strong as its weakest support.
		var/cap = min(tier, under[2])
		if (h > cap)
			continue
		if (!best || cap > best[2])
			best = list(h, cap)
	if (best)
		memo[T] = best
	return best

/// -1 is unsupported air. Natural/mapped solid ground is a foundation.
/proc/building_floor_height(turf/T, depth = 0, required_height = 0)
	if (!T || depth > BUILDING_EXTRA_LEVELS)
		return -1
	if (!building_open_turf(T))
		return 0
	for (var/obj/covers/C in T)
		if (C.gc_destroyed || C.gcDestroyed)
			continue
		var/obj/roof/R = C.building_roof()
		if (R)
			var/h = building_supported_height(get_turf(R), depth + 1, required_height)
			if (h > 0)
				return h
	return -1

/// The storey of a roof on T, or 0 when nothing holds it (or nothing that
/// carries required_height storeys).
/proc/building_supported_height(turf/T, depth = 0, required_height = 0)
	var/list/info = building_slab_info(T, list(), depth)
	if (!info || info[2] < required_height)
		return 0
	return info[1]

/// A support on an upper floor carries storey h only over supports that carry
/// it too: walk down, one storey at a time, looking within a tile of the column
/// for a wall or pillar of that strength, founded where it meets the ground.
/proc/building_column_carries(atom/A, h)
	var/turf/U = get_turf(A)
	var/storeys = 0
	while (U && building_open_turf(U))
		// An airship's deck carries her supports as the ground does (building_support_base).
		if (locate(/obj/covers/airship_deck) in U)
			return TRUE
		if (++storeys > BUILDING_EXTRA_LEVELS)
			return FALSE
		var/turf/below
		for (var/obj/covers/C in U)
			if (C.gc_destroyed || C.gcDestroyed)
				continue
			var/obj/roof/R = C.building_roof()
			if (R)
				below = get_turf(R)
				break
		if (!below)
			return FALSE
		var/atom/carrier
		for (var/atom/S in range(1, below))
			if (S.building_support_tier() < h)
				continue
			if (!building_open_turf(get_turf(S)) && building_ground_strength(S) < h)
				continue
			carrier = S
			break
		if (!carrier)
			return FALSE
		U = get_turf(carrier)
	return TRUE

/// Why a new roof on T may not be built, or null. Standing roofs keep the plain
/// support rule (building_supported_height); new work must also be designed:
/// supports above supports and, from the second storey up, no slab hung from
/// one distant pillar.
/proc/building_design_error(turf/T)
	var/list/memo = list()
	var/list/info = building_slab_info(T, memo)
	if (!info)
		// Would a foundation under the ground-floor supports be enough?
		building_assume_founded = TRUE
		var/list/founded = building_slab_info(T, list())
		building_assume_founded = FALSE
		if (founded && founded[1] > BUILDING_UNFOUNDED_STOREYS)
			return "This roof would cover the [building_storey_name(founded[1])] storey, but the ground-floor walls or pillars stand on soft ground, which holds only two storeys. Supports on rock or on a stone, brick or concrete floor hold more. Lay that floor first, then build the wall or pillar on it."
		if (!building_open_turf(T))
			return "Nothing holds a roof up here. [building_support_hint(T)]"
		return "This roof needs grounded walls or pillars of a sufficient tier. [building_tier_summary()] Above two storeys the ground-floor supports must stand on rock or on a stone, brick or concrete floor. [building_support_hint(T)]"
	var/h = info[1]
	var/near = FALSE
	var/uncarried = FALSE
	var/list/sides = list()
	for (var/atom/A in range(3, T))
		var/tier = A.building_support_tier()
		if (tier < h || get_dist(A, T) > building_support_reach(A))
			continue
		var/list/under = building_support_base(A, memo)
		if (!under || under[1] + 1 != h || under[2] < h)
			continue
		if (!building_column_carries(A, h))
			uncarried = TRUE
			continue
		if (get_dist(A, T) <= 1)
			near = TRUE
			break
		sides |= get_dir(T, A)
	// A ground-floor roof keeps its old rule: any one support within reach.
	if (near || sides.len >= 2 || (h < 2 && sides.len))
		return null
	if (uncarried)
		return "The walls or pillars here have nothing strong enough beneath them on the floor below. Build supports above supports of the same strength."
	return "One distant pillar cannot hold this. Build a wall or pillar next to this tile, or a second support on another side."

/// Returns an error message when a roof cannot be built on T, or null when it can.
/proc/building_roof_error(turf/T, mob/user = null)
	// Over a commissioned hull's deck a roof floors her next storey instead
	// of the level above (naval/hull_storeys.dm).
	var/hull_level = hull_storey_roof_level(T, user)
	if (hull_level)
		return hull_storey_roof_refusal(T, hull_level)
	if (T && storeys_replace_levels() && storey_retired_level(T.z))
		return "Houses go up in storeys now. Build the roof from the ground."
	if (!T || building_allocating_z || persistence_save_in_progress)
		return "The upper building level is not ready. Try again shortly."
	if (istype(get_area(T), /area/caribbean/no_mans_land))
		return "You cannot build a roof here."
	if (locate(/obj/roof) in T)
		return "That area is already roofed!"
	var/design_error = building_design_error(T)
	if (design_error)
		return design_error
	// A roof does not require a new plane. Admission for optional upper-floor
	// growth stays in building_allocate_level; existing upper turfs must be clear.
	// Where storeys replace the upper levels a roof lays a rooftop storey
	// instead (storey_levels_retired.dm), whatever is left above.
	if (storeys_replace_levels())
		return null
	var/upper_z = building_upper_z(T.z)
	if (upper_z)
		var/turf/above = locate(T.x, T.y, upper_z)
		if (!building_open_turf(above) || (locate(/obj/covers) in above) || istype(get_area(above), /area/caribbean/no_mans_land))
			return "There is already terrain or construction above this roof."
	else if (practice_room_z && T.z + 1 == practice_room_z && building_stack_room(T.z))
		return "The level above is in use for a moment. Try again in a few minutes."
	return null

/// TRUE when the map lets its building levels grow above z.
/proc/building_stack_room(z)
	return map && map.building_levels && z >= building_base_maxz() && !underground_added(z) && building_levels_built() < map.building_levels

/// A roof adds the next level when it is on the top ground level, as before, or
/// on the highest building level of a map that permits more of them.
/proc/building_grows_from(z)
	if (building_upper_z(z))
		return FALSE
	// Nothing lies above z (the cave is never "above"), so z is the top ground
	// level or the highest building level.
	return z == multiz_top_z() || (z > building_base_maxz() && !underground_added(z) && building_stack_room(z))

/// Why a roof on T would get no walkable floor above it, or null when it will.
/// Shown before and after building so players know where their building stops.
/proc/building_floor_above_error(turf/T)
	if (!T)
		return "There is no level above this spot."
	if (storeys_replace_levels())
		return storey_roof_top_level(T) && storey_hide_level(storey_roof_top_level(T)) ? null : "This house is as tall as it can go, so the roof will have no rooftop to walk on."
	if (building_upper_z(T.z))
		return null
	if (!map || !map.building_levels)
		return "This land has no building levels, so the roof will have no floor above it."
	if (building_grows_from(T.z))
		return null
	if (T.z > building_base_maxz())
		return "This is the highest storey this land allows, so the roof will have no floor above it."
	return "There is no level above this spot, so the roof will have no floor above it."

/// Returns an error message when a floor cannot be built on T, or null when it can.
/proc/building_floor_error(turf/T)
	if (!T)
		return "The target floor no longer exists."
	if (!building_open_turf(T))
		return null // Ground-level finishes do not create ceilings underground.
	var/below_z = multiz_level_below(T.z)
	if (building_allocating_z)
		return "The upper building level is not ready. Try again shortly."
	if (!below_z)
		return "There is no level below this spot to hold a floor up."
	if (locate(/obj/covers) in T)
		return "There is already a floor here."
	var/turf/below = locate(T.x, T.y, below_z)
	// A roof already below with nothing above it takes the floor as its upper
	// face, if what holds it up can carry one more storey.
	var/obj/roof/existing = below && (locate(/obj/roof) in below)
	if (existing)
		if (existing.building_pair_id)
			return "There is already a floor here."
		if (!building_supported_height(below))
			return "The roof under this spot is not held up well enough to carry a floor. Put grounded walls or pillars under it first."
		return null
	var/error = building_roof_error(below)
	// The target open turf is checked above by the common roof preflight.
	return error ? "A floor here needs a roof under it, and that roof cannot be built: [error]" : null

/// Links roof R to floor cover C above it with a shared pair id. Returns TRUE when linked.
/proc/building_link(obj/roof/R, obj/covers/C)
	if (!R || !C || R.x != C.x || R.y != C.y || !C.z || building_upper_z(R.z) != C.z)
		return FALSE
	var/id = md5("\ref[R]|\ref[C]|[world.realtime]|[world.time]")
	R.building_pair_id = id
	R.building_floor_z = C.z
	C.building_pair_id = id
	C.building_roof_z = R.z
	return TRUE

/// Returns TRUE when item I is still held by user and usable.
/proc/building_item_usable(obj/item/I, mob/user)
	return I && user && I.loc == user && !I.gcDestroyed && !I.gc_destroyed

/// Builds a roof of roof_type on T for user using source. Returns the roof, or null when it cannot be built.
/proc/building_construct_roof(turf/T, roof_type, mob/user, obj/item/source)
	var/error = building_roof_error(T, user)
	if (error)
		to_chat(user, SPAN_WARNING(error))
		return null
	var/hull_level = hull_storey_roof_level(T, user)
	if (hull_level)
		if (source && (!building_item_usable(source, user) || user.z != T.z || !within_reach(user, T)))
			return null
		return hull_storey_roof_build(T, hull_level, roof_type)
	if (storeys_replace_levels())
		if (source && (!building_item_usable(source, user) || user.z != T.z || !within_reach(user, T)))
			return null
		var/obj/roof/top = new roof_type(T)
		storey_roof_top_lay(T)
		return top
	if (building_grows_from(T.z))
		building_allocate_level(world.maxz + 1)
	// Allocation can yield: recheck both support and occupancy before placing.
	error = building_roof_error(T, user)
	if (error)
		to_chat(user, SPAN_WARNING(error))
		return null
	if (source && (!building_item_usable(source, user) || user.z != T.z || !within_reach(user, T)))
		return null
	var/obj/roof/R = new roof_type(T)
	var/upper_z = building_upper_z(T.z)
	var/turf/above = upper_z ? locate(T.x, T.y, upper_z) : null
	if (!above)
		return R // Allocation was refused: the paid roof still provides shelter.
	var/obj/covers/repairedfloor/C = new(above)
	C.building_take_upper_face(R)
	building_link(R, C)
	return R

/// A plain upper floor matches the roof it stands on: a stone or concrete slab
/// does not burn from above.
/obj/covers/proc/building_take_upper_face(obj/roof/R)
	name = "upper floor"
	desc = "The walkable upper face of the ceiling below. Removing either face removes both."
	if (!R)
		return
	flammable = R.flammable
	wood = R.flammable
	if (!R.flammable)
		material = "Stone"
		amount = 0

/// Finishes the upper floor by pairing it with a roof below it. Returns TRUE when done or not needed.
/obj/covers/proc/building_finish_floor()
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	if (!building_open_turf(T))
		return TRUE
	var/below_z = multiz_level_below(z)
	var/turf/below = below_z ? locate(x, y, below_z) : null
	if (!below || !building_supported_height(below))
		return FALSE
	// A roof built before it could carry a floor (or while no level above
	// could be added) takes this floor as its upper face.
	var/obj/roof/existing = locate(/obj/roof) in below
	if (existing)
		if (existing.building_pair_id || QDELETED(existing))
			return FALSE
		return building_link(existing, src)
	var/obj/roof/R = new /obj/roof/wood(below)
	return building_link(R, src)

/// Unpairs this roof from its floor above and deletes that floor.
/obj/roof/proc/building_remove_floor()
	var/obj/covers/C = building_floor()
	building_pair_id = null
	building_floor_z = 0
	if (C)
		qdel(C)

/// Unpairs this floor from its roof below and removes that roof.
/obj/covers/proc/building_remove_roof()
	if (!building_pair_id)
		return
	var/obj/roof/R = building_roof()
	var/turf/T = get_turf(src)
	building_pair_id = null
	building_roof_z = 0
	if (R)
		R.building_pair_id = null
		R.building_floor_z = 0
		qdel(R)
	if (T && building_open_turf(T))
		// Exclude the retiring floor before native fall callbacks inspect covers.
		loc = null
		// Walls, pillars and doors that stood on this floor fall and break.
		building_floor_lost(T)
		for (var/atom/movable/A in storey_contents(T, src))
			T.Entered(A)
		for (var/obj/roof/above in range(3, T))
			above.collapse_check()
		building_recheck_storeys_above(T)

/// Both source files define covers lifecycle procedures. This common call is
/// placed in the final definition so paired cleanup cannot be shadowed.
/obj/covers/Del()
	unregister_seasonal_construction()
	building_remove_roof()
	return ..()

/obj/roof/Del()
	unregister_seasonal_construction()
	building_remove_floor()
	return ..()

/// Storeys above rest on the supports below them (building_slab_info recurses
/// down), so losing a wall, pillar, door, brace or foundation floor must also
/// recheck the roofs over it on every building level above, not just its own.
/proc/building_recheck_storeys_above(atom/A, radius = 3)
	var/turf/T = get_turf(A)
	if (!T)
		return 0
	. = 0
	// Loft storeys over it on its own level, and on each level above (storey_support.dm).
	. += storey_recheck_around(T, radius, storey_of(A))
	var/z = building_upper_z(T.z)
	var/levels = 0
	while (z && levels++ < 32)
		var/turf/U = locate(T.x, T.y, z)
		if (!U)
			break
		for (var/obj/roof/R in range(radius, U))
			R.collapse_check()
			.++
		. += storey_recheck_around(U, radius, 0)
		z = building_upper_z(z)

/// TRUE when removing this floor or roof opens a hole through a storey.
/obj/covers/proc/building_slab_face()
	return building_pair_id && building_roof()

/// Returns the paired floor when this roof is a slab face, otherwise null.
/obj/roof/proc/building_slab_face()
	return building_pair_id && building_floor()

/// Ask before taking up a storey floor or the roof under one; FALSE stops.
/proc/building_slab_removal_confirmed(mob/user, atom/A)
	if (!user || !A)
		return FALSE
	var/question = istype(A, /obj/roof) ? "The floor of the storey above rests on \the [A]. Removing it removes that floor too, and anything on it falls. Remove it?" : "\The [A] is the ceiling of the room below. Removing it removes that ceiling too, and anything on this tile falls. Remove it?"
	return WWinput(user, question, "Remove storey floor", "Stop", list("Remove", "Stop")) == "Remove"

/// Whatever was built on a floor that is gone falls: walls (and the floors'
/// other fixed covers), the pillars and doors that held roofs up, and fittings
/// such as railings (falls_with_floor).
/proc/building_floor_lost(turf/T)
	for (var/obj/covers/C in T)
		if (QDELETED(C) || !C.wall)
			continue
		C.amount = 0 // the fall's rubble is its salvage
		C.building_fall(C.material, C.building_wall_salvage())
	for (var/obj/structure/S in T) // any storey: everything on the lost floor falls
		if (QDELETED(S) || !(S.building_support_tier() || S.falls_with_floor()))
			continue
		S.building_fall(S.structure_impact_material(), null)
