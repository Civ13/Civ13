// Scaffolding: frames you climb, with plank platforms a storey up, put up
// outside a building to work on its upper storeys and roof.
//
// A scaffold section stands on one tile. Its frame (/obj/structure/loft_stairs/scaffold)
// is a ladder from the storey its builder stands on to its platform
// (/obj/structure/loft/built/scaffold), a storey up on the same tile:
//   - Built from the ground, or from a scaffold platform (or any storey floor)
//     under the open sky: a section on top of the one below makes a tower.
//     Sections built side by side make a walkway, and a platform level with a
//     loft, a rooftop or a wall top joins it like any storey floor.
//   - Click the frame to climb up, click it from the top (or Alt-click any
//     frame, or click the platform) to climb down. The up and down buttons
//     take it too.
//   - The frame holds its platform up (storey_support.dm), on its own tile
//     only: wood and bamboo carry three storeys, iron five, and unfounded
//     ground two, as for any building.
//   - It comes down from the top: a hammer takes down a section with nothing
//     and nobody on its platform and no section over it. A section that goes
//     any other way (fire, a blast, the frame giving way) takes every section
//     over it down too, with whoever stands on them.

// Extra harm per storey for whoever falls off a scaffold platform that goes from under them.
#define SCAFFOLD_FALL_HARM 4

/obj/structure/loft_stairs/scaffold
	name = "wooden scaffolding"
	desc = "A lashed timber scaffold frame with a ladder up to its platform. Click it to climb; Alt-click to climb down. Built from the ground or from a scaffold platform, a section stacks a storey higher."
	icon = 'icons/obj/scaffolding.dmi'
	icon_state = "wood_frame"
	layer = 2.45
	walk_on_climbs = FALSE
	not_disassemblable = FALSE
	flammable = TRUE
	no_floor_text = "Its platform is gone."
	// The platform this frame carries, a storey up on its tile.
	var/platform_type = /obj/structure/loft/built/scaffold
	// How many storeys from the ground a tower of this scaffolding can stand.
	var/support_tier = 3

/obj/structure/loft_stairs/scaffold/bamboo
	name = "bamboo scaffolding"
	desc = "Bamboo poles lashed with cord into a scaffold frame, with a ladder up to its platform. Click it to climb; Alt-click to climb down. Built from the ground or from a scaffold platform, a section stacks a storey higher."
	icon_state = "bamboo_frame"
	platform_type = /obj/structure/loft/built/scaffold/bamboo

/obj/structure/loft_stairs/scaffold/iron
	name = "iron scaffolding"
	desc = "Iron tubes clamped into a scaffold frame, with a bolted ladder up to its platform. Click it to climb; Alt-click to climb down. It stands taller than timber: up to five storeys on a founded floor."
	icon_state = "iron_frame"
	flammable = FALSE
	platform_type = /obj/structure/loft/built/scaffold/iron
	support_tier = 5

/obj/structure/loft_stairs/scaffold/top_turf()
	return get_turf(src)

// Animals don't climb scaffolding (storey_npcs.dm); saying so here keeps the
// route planner (storey_routes.dm) from choosing it for them too.
/obj/structure/loft_stairs/scaffold/climb_refusal(mob/living/H)
	return scaffold_animal_refusal(H) || ..()

/obj/structure/loft_stairs/scaffold/descent_refusal(mob/living/H)
	return scaffold_animal_refusal(H) || ..()

/// Returns why M, an animal, can't take scaffold frame S, or null.
/obj/structure/loft_stairs/scaffold/proc/scaffold_animal_refusal(mob/living/M)
	if (!istype(M, /mob/living/simple_animal))
		return null
	var/mob/living/simple_animal/A = M
	return A.npc_storey_can_take(src) ? null : "Animals can't climb scaffolding."

// The frame holds up the platform on its own tile (building_support_reach is 0).
/obj/structure/loft_stairs/scaffold/building_support_tier()
	return QDELETED(src) ? 0 : support_tier

/obj/structure/loft_stairs/scaffold/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("It stands [support_tier] storeys high at most, and two on bare earth. Take it down from the top with a hammer."))

/obj/structure/loft_stairs/scaffold/AltClick(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	scaffold_climb_down(user)

/obj/structure/loft_stairs/scaffold/Destroy()
	// Its platform goes with it, and the sections over that platform.
	var/turf/T = loc
	if (isturf(T))
		for (var/obj/structure/loft/built/scaffold/P in T)
			if (!QDELETED(P) && P.storey == storey)
				qdel(P)
	return ..()

/obj/structure/loft_stairs/scaffold/can_dismantle_with_hammer(mob/user)
	var/why = scaffold_dismantle_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	return ..()

/// Returns why a hammer can't take this section down now, or null.
/obj/structure/loft_stairs/scaffold/proc/scaffold_dismantle_refusal()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	for (var/obj/structure/loft_stairs/scaffold/F in T) // any storey: stairs carry the storeys they join
		if (F != src && !QDELETED(F) && F.from_storey >= storey)
			return "Take down the scaffolding above it first, from the top."
	for (var/mob/living/M in T) // any storey: the storey is checked below
		if (!QDELETED(M) && M.loc == T && storey_of(M) == storey)
			return "[M] is standing on its platform."
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.blocks && L.storey == storey)
			return "Take down \the [L] on its platform first."
	for (var/obj/O in T) // any storey: the storey is checked below
		if (O != src && !QDELETED(O) && O.storey_fitting == storey && (istype(O, /obj/structure) || istype(O, /obj/machinery)))
			return "Clear \the [O] off its platform first."
	return null

/// Returns the scaffold frame on T whose platform is storey, or null.
/proc/scaffold_frame_up_to(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft_stairs/scaffold/F in T) // any storey: the storey is checked below
		if (!QDELETED(F) && F.storey == storey)
			return F
	return null

/// Takes user down the scaffold frame under the platform they stand on, on their tile. Returns TRUE when they went.
/proc/scaffold_climb_down(mob/living/human/user)
	if (!ishuman(user) || !user.loft_floor || !isturf(user.loc))
		return FALSE
	var/obj/structure/loft_stairs/scaffold/F = scaffold_frame_up_to(get_turf(user), user.loft_floor.storey)
	if (!F)
		to_chat(user, SPAN_WARNING("There is no scaffold ladder down from here."))
		return FALSE
	if (!user.canmove)
		return FALSE
	var/why = F.descent_refusal(user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	return user.loft_descend(F)

// A platform of planks on a scaffold frame: a storey floor you walk across.
/obj/structure/loft/built/scaffold
	name = "scaffold platform"
	desc = "Planks laid across a scaffold frame. The frame under it holds it up. Click it to climb down the frame."
	icon = 'icons/obj/scaffolding.dmi'
	icon_state = "wood_platform"
	// Taken down with its frame (a hammer on the frame).
	not_disassemblable = TRUE
	label_text = "On the scaffolding - click the platform to climb down"
	climb_text = "You climb up onto the scaffolding."
	leave_text = "You climb down the scaffolding."
	edge_text = "The scaffolding ends here. Climb down the frame."
	reach_out_text = "You can't reach down there from the scaffolding."

/obj/structure/loft/built/scaffold/bamboo
	name = "bamboo scaffold platform"
	desc = "Split bamboo slats lashed across a scaffold frame. The frame under it holds it up. Click it to climb down the frame."
	icon_state = "bamboo_platform"

/obj/structure/loft/built/scaffold/iron
	name = "iron scaffold platform"
	desc = "Steel boards across an iron scaffold frame. The frame under it holds it up. Click it to climb down the frame."
	icon_state = "iron_platform"
	wooden = FALSE
	flammable = FALSE

/obj/structure/loft/built/scaffold/attack_hand(mob/user)
	if (ishuman(user) && user.loft_floor == src && user.loc == loc)
		scaffold_climb_down(user)
		return
	return ..()

/obj/structure/loft/built/scaffold/Destroy()
	var/turf/T = loc
	if (isturf(T))
		// Whoever stands on it falls, harder the higher it was.
		for (var/mob/living/human/H in T) // any storey: matched by the loft floor they stand on
			if (H.loft_floor == src)
				H.loft_leave(null, "fall")
				if (storey > 1)
					H.adjustBruteLoss(SCAFFOLD_FALL_HARM * (storey - 1))
		// Its frame, and the sections standing on it, come down with it.
		for (var/obj/structure/loft_stairs/scaffold/F in T) // any storey: the storey is checked below
			if (!QDELETED(F) && (F.storey == storey || F.from_storey == storey))
				qdel(F)
		// What else stood on it drops to the floor below, or the ground (as storey_fall does,
		// which has already moved them when it is the way this platform goes).
		var/landing = storey_fall_landing(T, storey)
		for (var/obj/O in T) // any storey: the storey is checked below
			if (!QDELETED(O) && O.storey_fitting == storey && (istype(O, /obj/structure) || istype(O, /obj/machinery)))
				O.storey_fitting_put(landing)
	return ..()

// Its frame gave way: the sections over it come down first, then this one
// falls as any storey floor does (storey_support.dm).
/obj/structure/loft/built/scaffold/storey_fall()
	var/turf/T = loc
	if (isturf(T))
		for (var/obj/structure/loft_stairs/scaffold/F in T) // any storey: the storey is checked below
			if (!QDELETED(F) && F.from_storey == storey)
				qdel(F)
	return ..()

/// Returns why new_type, a scaffold section, can't be put up on T by user, or null (tile_build_refusal).
/proc/scaffold_build_refusal(turf/T, new_type, mob/user = null)
	if (!T || !ispath(new_type, /obj/structure/loft_stairs/scaffold))
		return null
	if (below_deck_hull_at(T))
		return "Scaffolding stands on land, not aboard a ship."
	if (T.density || storey_wall_cover_at(T))
		return "There is a wall in the way."
	var/from = user ? storey_of(user) : 0
	if (from < 0)
		return "You can't put up scaffolding down here."
	if (from > 0)
		if (!loft_at(T, from))
			return "Stand on a floor or a scaffold platform to build the next section."
		for (var/obj/structure/loft/L in T)
			if (!QDELETED(L) && L.storey == from && L.blocks)
				return "There is a wall in the way."
	if (storey_ladder_under_roof(T, from)) // storey_levels_retired.dm
		return "Scaffolding goes up under the open sky. Indoors, build loft stairs."
	var/up = from + 1
	if (!storey_hide_level(up))
		return "The scaffolding can't go any higher here."
	if (loft_at(T, up))
		return "There is already a floor over this spot."
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (!QDELETED(S) && S.from_storey == from)
			return "Something already climbs from here."
	return scaffold_support_error(T, from, new_type)

/// Returns why a section of new_type built from storey from on T would not stand, or null when it would.
/proc/scaffold_support_error(turf/T, from, new_type)
	var/obj/structure/loft_stairs/scaffold/kind = new_type
	var/tier = initial(kind.support_tier)
	var/list/under = from > 0 ? storey_piece_base(T, from) : list(0, building_ground_strength(T))
	if (!under)
		return "The floor under you would not hold scaffolding up."
	if (under[1] + 1 <= min(tier, under[2]))
		return null
	if (under[2] < tier)
		if (!from)
			return "The ground can't carry scaffolding any higher here. Lay a founded floor at its foot, such as paving or stone, or build lower."
		return "What it would stand on can't carry another storey. A tower is only as strong as its weakest section, and bare ground carries two storeys; lay a founded floor such as paving or stone at its foot."
	return "\The [initial(kind.name)] can't stand any higher: it reaches [tier] storeys at most."

/// Sets up scaffold section O, just built by user: on their storey, with its platform a storey up. Returns TRUE when O was one.
/proc/scaffold_settle(atom/O, mob/user)
	if (!istype(O, /obj/structure/loft_stairs/scaffold))
		return FALSE
	var/obj/structure/loft_stairs/scaffold/F = O
	var/turf/T = get_turf(F)
	var/from = ismob(user) ? max(0, storey_of(user)) : 0
	F.dir = SOUTH
	F.from_storey = from
	F.storey = from + 1
	if (from > 0)
		F.storey_fitting_put(from)
	if (!T)
		return TRUE
	var/obj/structure/loft/P = new F.platform_type(T)
	P.storey = F.storey
	P.hide_level = storey_hide_level(P.storey)
	P.invisibility = P.hide_level
	P.loft_ghost_show()
	storey_plan_changed()
	storey_shadow_refresh(T) // storey_exterior.dm
	if (ismob(user))
		to_chat(user, SPAN_NOTICE("You put up \the [F]. Click it to climb to its platform."))
	return TRUE

#undef SCAFFOLD_FALL_HARM
