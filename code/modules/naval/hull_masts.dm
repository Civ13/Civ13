// ============================================================
// Going aloft: climbing a ship's mast, and the crow's nest (docs/ship-edges.md)
// ------------------------------------------------------------
// Grab intent with a free hand on a mast (or its Climb the Mast verb) climbs
// it, the same way as climbing a tree (tree_climbing.dm): the climber sees over walls and hills (los_up_tree), and Look into
// Distance reaches further. A movement key, grab-clicking the mast again or
// Climb Down comes back down; a stun or the mast going away is a fall.
//
// A mast is drawn from above, so the climber is drawn over the middle of it
// and turns with her deck (tree_climb_pose()). Coming down puts him back on
// the part of her deck he climbed from, wherever she has sailed since.
//
// Someone aloft on her mast keeps a better lookout: her lookout sees
// MAST_ALOFT_REACH tiles further through murk and dark, or MAST_NEST_REACH
// from a crow's nest. A crow's nest is fitted to a mast with
// MAST_NEST_WOOD wood; it is also a draught piece (N), a mast with its nest.
//
// Where her hull has a level above her deck, a crow's nest is a real platform
// there: a roof over the mast's tile, which the nest holds up, with the
// nest's floor as its upper face. Climbing the mast then puts the climber on
// that floor, and a movement key there climbs back down. The platform sails
// with her as any of her upper deck does (built_body.dm).
// ============================================================

#define MAST_CLIMB_TIME 40
#define MAST_NEST_TIME 60
#define MAST_NEST_WOOD 8
#define MAST_ALOFT_REACH 4
#define MAST_NEST_REACH 8
#define MAST_ALOFT_LOOK 8
#define MAST_NEST_LOOK 11

/obj/structure/vehicleparts/movement/sail
	var/crows_nest = FALSE
	// Read by the shared climbing code (tree_climbing.dm), as for a tree.
	var/tmp/mob/living/human/tree_climber = null

// A mast with her crow's nest already fitted (draught piece N).
/obj/structure/vehicleparts/movement/sail/crows_nest
	name = "wood mast with a crow's nest"
	icon = 'icons/obj/vehicles/ship_mast_nest.dmi'
	crows_nest = TRUE

/// Returns the ship of frames this mast is stepped on, or null. A ship placed by a map keeps her masts without telling them.
/obj/structure/vehicleparts/movement/sail/proc/frame_ship()
	if (istype(axis, /obj/structure/vehicleparts/axis/ship))
		return axis
	if (isturf(loc))
		for (var/obj/structure/vehicleparts/frame/F in loc)
			var/obj/structure/vehicleparts/axis/ship/S = F.axis
			if (istype(S) && (src in S.masts))
				return S
	return null

/// Returns which way the deck under the mast faces: the mast of a ship of frames takes her facing only at her first turn.
/obj/structure/vehicleparts/movement/sail/proc/deck_facing()
	var/obj/structure/vehicleparts/axis/ship/S = frame_ship()
	return S ? S.dir : dir

/// Returns the frame or floor of this mast's vessel on T, which sails with her, or null.
/obj/structure/vehicleparts/movement/sail/proc/deck_part(turf/T)
	var/obj/structure/vehicleparts/axis/ship/S = frame_ship()
	if (S)
		for (var/obj/structure/vehicleparts/frame/F in T)
			if (F.axis == S)
				return F
		return null
	for (var/obj/covers/C in T) // any storey: whatever is there sails with her
		if (!istype(C, /obj/covers/repairedfloor/rope/boarding))
			return C
	return null

/// Returns the living mob up the mast or in its crow's nest, or null.
/obj/structure/vehicleparts/movement/sail/proc/mast_aloft()
	if (tree_climber && tree_climber.climbed_tree == src && tree_climber.loc == loc)
		return tree_climber
	var/obj/covers/repairedfloor/crows_nest/N = nest_platform()
	if (N)
		for (var/mob/living/human/H in get_turf(N)) // any storey: the crow's nest is above the mast
			if (H.stat != DEAD)
				return H
	return null

// Null when H can climb mast M now, otherwise why not.
/// Returns the reason this mob cannot climb mast M, or null when it can.
/mob/living/human/proc/mast_climb_refusal(obj/structure/vehicleparts/movement/sail/M)
	if (QDELETED(M) || !isturf(M.loc))
		return "That mast can't be climbed."
	if (istype(M, /obj/structure/vehicleparts/movement/sail/bowsprit))
		return "\The [M] can't be climbed."
	if (M.broken)
		return "\The [M] is broken."
	if (climbed_tree)
		return "You are already aloft."
	if (!isturf(loc) || M.z != z || !within_reach(src, M))
		return "You need to stand next to \the [M]."
	if (stat || lying || resting || prone || weakened || stunned || paralysis || restrained() || buckled)
		return "You can't climb right now."
	if (l_hand && r_hand)
		return "You need a free hand to climb."
	if (M.mast_aloft() && M.tree_climber != src)
		return "Someone is already up \the [M]."
	if (grabbed_by && grabbed_by.len)
		return "You can't climb while someone holds you."
	return null

/// Has this mob climb mast M. Returns FALSE if they cannot.
/mob/living/human/proc/climb_mast(obj/structure/vehicleparts/movement/sail/M)
	if (!M)
		return FALSE
	if (climbed_tree)
		if (climbed_tree == M)
			start_climb_down()
			return TRUE
		to_chat(src, SPAN_WARNING("You are already aloft."))
		return FALSE
	if (tree_climb_busy)
		return FALSE
	var/why = mast_climb_refusal(M)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	tree_climb_busy = TRUE
	visible_message(SPAN_NOTICE("[src] starts climbing \the [M]."), SPAN_NOTICE("You start climbing \the [M]..."))
	var/climbed = hull_wait(src, MAST_CLIMB_TIME, M, climb = 1)
	tree_climb_busy = FALSE
	if (!climbed)
		return FALSE
	why = mast_climb_refusal(M)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	var/obj/covers/repairedfloor/crows_nest/N = M.ensure_nest_platform()
	if (N)
		return go_up_to_nest(M, N)
	return go_aloft(M)

// Puts H on the crow's nest platform of M on the level above.
/// Moves this mob up into crow's nest N on mast M. Returns FALSE if they cannot move there.
/mob/living/human/proc/go_up_to_nest(obj/structure/vehicleparts/movement/sail/M, obj/covers/repairedfloor/crows_nest/N)
	var/turf/T = get_turf(N)
	if (!T || !persistence_movement_allowed(src, T))
		return FALSE
	stop_pulling()
	if (pulledby)
		pulledby.stop_pulling()
	forceMove(T)
	step_x = 0
	step_y = 0
	masts_aloft |= M
	visible_message(SPAN_NOTICE("[src] climbs up into the crow's nest."), SPAN_NOTICE("You climb up into the crow's nest. The ship's lookout sees further while you keep watch. Press a movement key to climb back down."))
	return TRUE

// Puts H at the masthead of M at once.
/// Moves this mob up onto mast M, remembering where they climbed from.
/mob/living/human/proc/go_aloft(obj/structure/vehicleparts/movement/sail/M)
	stop_pulling()
	if (pulledby)
		pulledby.stop_pulling()
	var/obj/part = M.deck_part(loc)
	tree_climb_from = loc
	tree_climb_from_deck = part ? WEAKREF(part) : null
	// Under way she carries everything aboard off its tile alike: his place is kept against the mast's.
	tree_climb_from_x = step_x - M.step_x
	tree_climb_from_y = step_y - M.step_y
	tree_climb_from_facing = M.deck_facing()
	if (loc != M.loc)
		forceMove(M.loc)
	if (loc != M.loc)
		tree_climb_from = null
		tree_climb_from_deck = null
		return FALSE
	step_x = M.step_x
	step_y = M.step_y
	climbed_tree = M
	SET_WEAK_ON(M, tree_climber, src)
	masts_aloft |= M
	tree_climb_pose(M)
	tree_climb_apply_pose(4)
	visible_message(SPAN_NOTICE("[src] climbs up \the [M]."), SPAN_NOTICE("You climb up to [M.crows_nest ? "the crow's nest" : "the masthead"]. You see over walls and hills from up here, and the ship's lookout sees further while you keep watch. Press Space (Look into Distance) to see further, and use the movement keys to look another way; press Space again before you climb down. Move or grab the mast again to climb down."))
	tree_climb_refresh_sight()
	return TRUE

// Hook from the mast's attack_hand (hull_rigging.dm): grab intent and a free
// hand climbs it. TRUE when handled.
/// Makes H climb the mast when grabbing it with an empty hand. Returns TRUE when handled.
/obj/structure/vehicleparts/movement/sail/proc/mast_grab_climb(mob/living/human/H)
	if (!istype(H) || H.a_intent != I_GRAB || H.get_active_hand() || !isturf(loc))
		return FALSE
	H.climb_mast(src)
	return TRUE

/obj/structure/vehicleparts/movement/sail/verb/climb_mast_verb()
	set name = "Climb the Mast"
	set category = null
	set src in view(1)
	if (ishuman(usr))
		var/mob/living/human/H = usr
		H.climb_mast(src)

// ---- The crow's nest ----

// Hook from the mast's attackby (hull_rigging.dm): wood fits a crow's nest.
// TRUE when handled.
/// Builds a crow's nest on the mast using wood I held by H. Returns TRUE when handled.
/obj/structure/vehicleparts/movement/sail/proc/fit_crows_nest(obj/item/I, mob/living/human/H)
	if (crows_nest || !isturf(loc) || !istype(H) || !istype(I, /obj/item/stack/material/wood))
		return FALSE
	var/obj/item/stack/material/wood/S = I
	if (S.amount < MAST_NEST_WOOD)
		to_chat(H, SPAN_WARNING("A crow's nest takes [MAST_NEST_WOOD] wood."))
		return TRUE
	if (mast_aloft())
		to_chat(H, SPAN_WARNING("Someone is up \the [src]."))
		return TRUE
	H.visible_message(SPAN_NOTICE("[H] starts building a crow's nest on \the [src]."), SPAN_NOTICE("You start building a crow's nest at the masthead..."))
	if (!hull_wait(H, MAST_NEST_TIME, src) || QDELETED(src) || QDELETED(S) || !within_reach(H, src) || crows_nest || S.amount < MAST_NEST_WOOD)
		return TRUE
	S.use(MAST_NEST_WOOD)
	crows_nest = TRUE
	update_icon()
	name = "[initial(name)] with a crow's nest"
	ensure_nest_platform()
	to_chat(H, SPAN_NOTICE("The crow's nest is up. Climb the mast to keep a lookout from it."))
	return TRUE

// The nest holds up the roof over its own mast's tile (building_levels.dm):
// a support that reaches no further than that tile.
/obj/structure/vehicleparts/movement/sail/building_support_tier()
	return crows_nest && !broken && isturf(loc) && !QDELETED(src) && !frame_ship() ? 2 : 0

/// Returns the crow's nest platform above the mast, or null.
/obj/structure/vehicleparts/movement/sail/proc/nest_platform()
	if (!crows_nest || !isturf(loc) || frame_ship())
		return null
	var/uz = building_upper_z(z)
	var/turf/U = uz ? locate(x, y, uz) : null
	if (!U)
		return null
	for (var/obj/covers/repairedfloor/crows_nest/N in U)
		if (!QDELETED(N))
			return N
	return null

// The platform on the level above, built when the level is there and the
// tile above the mast is open air. Null where there is none.
/// Returns the crow's nest platform, building it above the mast if it is missing and there is room.
/obj/structure/vehicleparts/movement/sail/proc/ensure_nest_platform()
	. = nest_platform()
	if (. || !crows_nest || broken || !isturf(loc) || frame_ship())
		return
	// A ship of frames, and a built hull, carry no level above her deck (her decks above are
	// storeys), so a platform there would be left behind when she sails: her
	// lookout keeps watch from the masthead instead (climb_view.dm).
	var/datum/craft/C = craft_holding(loc)
	if (C && istype(C.body, /datum/craft_body/built))
		var/datum/craft_body/built/B = C.body
		if (!B.upper_z())
			return null
	var/uz = building_upper_z(z)
	var/turf/U = uz ? locate(x, y, uz) : null
	if (!U || !building_open_turf(U) || (locate(/obj/covers) in U) || (locate(/obj/roof) in loc) || building_roof_error(loc))
		return null
	var/obj/roof/wood/R = new(loc)
	var/obj/covers/repairedfloor/crows_nest/N = new(U)
	N.building_take_upper_face(R)
	N.name = "crow's nest"
	N.desc = initial(N.desc)
	building_link(R, N)
	return N

/obj/covers/repairedfloor/crows_nest
	name = "crow's nest"
	desc = "A small railed platform at the masthead. Press a movement key to climb back down the mast."

// Leaving the nest is climbing down the mast: a movement key starts it.
/obj/covers/repairedfloor/crows_nest/Uncross(atom/movable/mover, atom/newloc)
	if (ishuman(mover) && isturf(mover.loc) && mover.loc == loc && newloc != loc)
		var/mob/living/human/H = mover
		if (!H.tree_climb_busy)
			addtimer(CALLBACK(H, TYPE_PROC_REF(/mob/living/human, climb_down_from_nest), src), 1)
		return FALSE
	return ..()

/// Returns the mast under this crow's nest platform, or null.
/obj/covers/repairedfloor/crows_nest/proc/nest_mast()
	var/below = multiz_level_below(z)
	var/turf/T = below ? locate(x, y, below) : null
	if (!T)
		return null
	for (var/obj/structure/vehicleparts/movement/sail/M in T) // any storey: the level below
		if (M.crows_nest && M.nest_platform() == src)
			return M
	return null

/// Has this mob climb down from crow's nest N to the foot of its mast.
/mob/living/human/proc/climb_down_from_nest(obj/covers/repairedfloor/crows_nest/N)
	if (tree_climb_busy || QDELETED(N) || loc != get_turf(N))
		return
	var/obj/structure/vehicleparts/movement/sail/M = N.nest_mast()
	var/turf/mast_turf = M ? get_turf(M) : null
	if (!mast_turf)
		to_chat(src, SPAN_WARNING("There is no mast under the nest to climb down."))
		return
	if (stat || restrained() || buckled)
		return
	tree_climb_busy = TRUE
	visible_message(SPAN_NOTICE("[src] starts climbing down \the [M]."), SPAN_NOTICE("You start climbing down \the [M]..."))
	var/climbed = hull_wait(src, MAST_CLIMB_TIME, N, climb = -1)
	tree_climb_busy = FALSE
	if (!climbed || QDELETED(N) || loc != get_turf(N) || QDELETED(M))
		return
	land_from_nest(N, M)

// Puts the climber of nest N on a free deck tile beside its mast M, or on the
// mast's own tile. TRUE when they came down.
/// Lands this mob from nest N on a free tile beside the foot of mast M. Returns FALSE if they cannot.
/mob/living/human/proc/land_from_nest(obj/covers/repairedfloor/crows_nest/N, obj/structure/vehicleparts/movement/sail/M)
	var/turf/mast_turf = M ? get_turf(M) : null
	if (!mast_turf)
		return FALSE
	var/turf/landing = mast_turf
	for (var/d in cardinal)
		var/turf/T = get_step(mast_turf, d)
		if (T && !T.density && !building_open_turf(T) && !(locate(/obj/structure) in T)) // any storey: the climber is still in the crow's nest
			landing = T
			break
	if (!persistence_movement_allowed(src, landing))
		return FALSE
	forceMove(landing)
	step_x = 0
	step_y = 0
	visible_message(SPAN_NOTICE("[src] climbs down \the [M]."), SPAN_NOTICE("You climb down \the [M]."))
	return TRUE

// What examining a mast adds, from hull_rigging.dm's examine.
/// Shows user who is aloft on the mast and how to climb it.
/obj/structure/vehicleparts/movement/sail/proc/aloft_examine(mob/user)
	var/mob/living/human/up = mast_aloft()
	if (up)
		to_chat(user, SPAN_NOTICE("[up] is up [crows_nest ? "in the crow's nest" : "at the masthead"]."))
	if (isturf(loc))
		to_chat(user, SPAN_NOTICE("Grab it with a free hand to climb it[crows_nest ? " to the crow's nest" : ""].[crows_nest ? "" : " [MAST_NEST_WOOD] wood used on it builds a crow's nest."]"))

// How far Look into Distance reaches from the masthead.
/// Returns how far a lookout on mast M can see: more from a crow's nest than from the mast.
/proc/mast_look_amount(obj/structure/vehicleparts/movement/sail/M)
	return M.crows_nest ? MAST_NEST_LOOK : MAST_ALOFT_LOOK

// ---- The lookout aloft ----

var/global/list/masts_aloft = list()

/// Returns TRUE when mast M is one of this craft's.
/datum/craft/proc/carries_mast(obj/structure/vehicleparts/movement/sail/M)
	return craft_at(get_turf(M)) == src

// How many tiles further her lookout sees with someone aloft: the best of
// her manned masts.
/// Returns the farthest lookout reach from the masts of this craft that someone is aloft on.
/datum/craft/proc/aloft_reach()
	. = 0
	for (var/obj/structure/vehicleparts/movement/sail/M in masts_aloft)
		if (QDELETED(M) || !M.mast_aloft())
			masts_aloft -= M
			continue
		if (carries_mast(M))
			. = max(., M.crows_nest ? MAST_NEST_REACH : MAST_ALOFT_REACH)

#undef MAST_CLIMB_TIME
#undef MAST_NEST_TIME
#undef MAST_NEST_WOOD
#undef MAST_ALOFT_REACH
#undef MAST_NEST_REACH
#undef MAST_ALOFT_LOOK
#undef MAST_NEST_LOOK
