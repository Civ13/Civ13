// Storeys in place of the upper building levels (docs/storey-migration.md).
//
// On a map with storeys_replace_levels, once its save has been migrated
// (storey_upper_migration.dm), houses grow only as storeys of the surface:
//   - a new roof makes no floor on a level above. It lays a rooftop instead
//     (/obj/structure/loft/built/roof_top), one storey over the highest floor
//     under it, where people can walk as they walked on roofs before;
//   - a loft floor laid where the rooftop is takes its place, and the rooftop
//     goes up a storey; stairs built up to a rooftop's storey push it up too;
//   - a roof that comes down takes its rooftop with it, and whoever stands on
//     it falls;
//   - nothing more is built on the upper levels, and stairs that climb to them
//     are refused: build loft stairs;
//   - a wooden ladder stood against a storey is a ladder up to it
//     (/obj/structure/loft_stairs/upper_ladder), and Climb Up on a wall climbs
//     onto the storey over it.
// The levels themselves stay, empty, until drop_upper_levels removes them
// (storey_level_drop.dm); aircraft fly in the sky storey of the surface.

/obj/map_metadata/var/storeys_replace_levels = FALSE

/// Returns TRUE when this map builds storeys in place of its upper building levels.
/proc/storeys_replace_levels()
	return map && map.storeys_replace_levels

/// Returns TRUE when z is one of the map's upper building levels.
/proc/storey_retired_level(z)
	if (!z || z <= building_base_maxz() || underground_depth_of(z) || (practice_room_z && z == practice_room_z))
		return FALSE
	return TRUE

/// Returns why new_type may not be built on T because the upper levels are retired, or null (tile_build_refusal).
/proc/storey_retired_level_build_refusal(turf/T, new_type)
	if (!T || !new_type || !storeys_replace_levels())
		return null
	if (storey_retired_level(T.z))
		return "Houses go up in storeys now. Build up from the ground: lay a loft floor under a roof, or build loft stairs."
	if (cover_type_is_stairs(new_type) && storey_stairs_lead_nowhere(T))
		return "These stairs would climb to nothing. Build loft stairs instead, facing a loft floor or rooftop."
	return null

/// Returns TRUE when stairs on T climb toward a level this map no longer builds on: a retired one, or none at all once those are gone.
/proc/storey_stairs_lead_nowhere(turf/T)
	if (!T || !storeys_replace_levels())
		return FALSE
	var/above = multiz_level_above(T.z)
	return !above || storey_retired_level(above)

/// Returns the highest storey with a floor on T, not counting a rooftop (0 for the ground).
/proc/storey_top_floor(turf/T)
	. = 0
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && !P.blocks && P.storey > . && !istype(P, /obj/structure/loft/built/roof_top))
			. = P.storey

/// Returns the storey a rooftop on T belongs on: over its highest floor, and over stairs that climb past it.
/proc/storey_roof_top_level(turf/T)
	var/top = storey_top_floor(T)
	for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
		if (!QDELETED(S) && S.storey > top)
			top = S.storey
	return top + 1

/// Returns the loft piece on T on storey that a build there must not overlap: any but a rooftop, which goes up over it. Or null.
/proc/storey_loft_under_roof_top(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == storey && !istype(L, /obj/structure/loft/built/roof_top))
			return L
	return null

/// Returns the rooftop on T, or null.
/proc/storey_roof_top_at(turf/T)
	return T ? locate(/obj/structure/loft/built/roof_top) in T : null

/// Lays the walkable top of a new roof on T. Returns the rooftop, or null when the building can't go that high.
/proc/storey_roof_top_lay(turf/T)
	if (!T || !(locate(/obj/roof) in T) || storey_roof_top_at(T))
		return null
	var/storey = storey_roof_top_level(T)
	if (!storey_hide_level(storey))
		return null
	return storey_migration_piece(T, /obj/structure/loft/built/roof_top, storey)

/// Moves rooftop P to storey, with whoever and whatever is on it.
/proc/storey_roof_top_move(obj/structure/loft/built/roof_top/P, storey)
	var/turf/T = get_turf(P)
	var/was = P.storey
	P.storey = storey
	P.hide_level = storey_hide_level(storey)
	P.invisibility = P.hide_level
	for (var/obj/item/I in T) // any storey: the storey is checked below
		if (I.loft_item && storey_of(I) == was)
			I.loft_item_put_up(storey)
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		if (S.storey_fitting == was)
			S.storey_fitting_put(storey)
	for (var/mob/living/human/H in T) // any storey: matched by the loft floor they stand on
		if (H.loft_floor == P)
			H.invisibility = P.hide_level
			H.loft_refresh_sight()
	storey_plan_changed()
	storey_shadow_refresh(T)

// A rooftop is the top of its roof: one storey over every floor and stairs
// under that roof on its tile. Something new built from inside, on the
// rooftop's storey, lifts the rooftop over it. Something built on top of the
// rooftop (stairs, or boards a storey up) makes it an ordinary floor, and a
// new rooftop goes over the lot.
/// Puts the rooftop on T back over everything under its roof after a storey piece was built there.
/proc/storey_roof_top_fit(turf/T)
	if (!storeys_replace_levels())
		return
	var/obj/structure/loft/built/roof_top/R = storey_roof_top_at(T)
	if (!R)
		return
	var/storey = storey_roof_top_level(T)
	if (storey == R.storey)
		return
	if (storey < R.storey)
		return // A rooftop is never lowered: what was taken down was under it.
	var/on_top = FALSE
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P != R && !P.blocks && P.storey > R.storey)
			on_top = TRUE
	for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
		if (!QDELETED(S) && S.from_storey >= R.storey)
			on_top = TRUE
	if (on_top)
		storey_roof_top_to_floor(R)
		storey_roof_top_lay(T)
	else if (!storey_hide_level(storey))
		qdel(R)
	else
		storey_roof_top_move(R, storey)

/// Makes rooftop R an ordinary floor of its storey, with whoever stands on it. Returns the floor.
/proc/storey_roof_top_to_floor(obj/structure/loft/built/roof_top/R)
	var/turf/T = get_turf(R)
	var/obj/structure/loft/built/F = storey_migration_piece(T, /obj/structure/loft/built, R.storey, R)
	F.name = initial(F.name)
	for (var/mob/living/human/H in T) // any storey: matched by the loft floor they stand on
		if (H.loft_floor == R)
			H.loft_floor = F
	// F is already down, so what lies on this storey stays up when R goes.
	qdel(R)
	return F

/// The roof over T is gone: its rooftop goes with it, and whoever stood on it falls.
/proc/storey_roof_top_drop(turf/T)
	var/obj/structure/loft/built/roof_top/P = storey_roof_top_at(T)
	if (!P)
		return
	for (var/mob/living/human/H in T) // any storey: matched by the loft floor they stand on
		if (H.loft_floor == P)
			to_chat(H, SPAN_DANGER("The roof gives way under you!"))
			H.loft_leave(null, "fall")
	qdel(P)

//////// Ways up ////////

// A ladder stood against a storey (/obj/structure/loft_stairs/upper_ladder):
// in place under a floor of the storey above, or leaning onto the floor or
// rooftop beside it. Never up through a roof onto its rooftop.

/// Returns TRUE when a finished wall cover stands on T.
/proc/storey_wall_cover_at(turf/T)
	for (var/obj/covers/C in T)
		if (C.wall && !C.incomplete && C.health > 0)
			return TRUE
	return FALSE

/// Returns TRUE when someone on storey from on T is under the roof there, not up on its rooftop.
/proc/storey_ladder_under_roof(turf/T, from)
	if (!(locate(/obj/roof) in T))
		return FALSE
	var/obj/structure/loft/built/roof_top/R = storey_roof_top_at(T)
	return !R || from < R.storey

/// Returns TRUE when stairs or a ladder on T climb from storey or come up to it.
/proc/storey_stairs_meet(turf/T, storey)
	for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
		if (!QDELETED(S) && (S.from_storey == storey || S.storey == storey))
			return TRUE
	return FALSE

/// Returns list(storey from, lean direction) for a ladder user would stand on T, or null with `why[1]` naming the reason.
/proc/storey_ladder_spot(turf/T, mob/user, list/why)
	var/problem
	var/from = user ? max(0, storey_of(user)) : 0
	var/up = from + 1
	var/lean = -1
	if (!T || T.density || storey_wall_cover_at(T))
		problem = "You can't stand a ladder there."
	else if (storey_stairs_meet(T, from))
		problem = "There already are stairs or a ladder there."
	else if (from && !loft_walkable(T, null, from))
		problem = "There is no floor up here to stand the ladder on."
	else if (loft_walkable(T, null, up) && !istype(loft_walkable(T, null, up), /obj/structure/loft/built/roof_top))
		lean = 0
	else if (canopy_at_storey(T, from))
		problem = "There is a canopy over you. Stand the ladder where the sky is open."
	else if (storey_ladder_under_roof(T, from))
		problem = "There is a roof over you. A ladder in here only climbs to a floor over it."
	else if (loft_at(T, up))
		problem = "Something blocks the top of a ladder there."
	else
		var/list/ways = list()
		if (user)
			ways += get_dir(user, T)
		ways |= cardinal
		for (var/d in ways)
			if ((d in cardinal) && loft_walkable(get_step(T, d), null, up))
				lean = d
				break
		if (lean < 0)
			problem = "There is no floor or rooftop above to lean the ladder against."
	if (!problem && persistence_save_in_progress)
		problem = "You can't build while the world is saving."
	if (problem)
		if (islist(why))
			why.Cut()
			why += problem
		return null
	return list(from, lean)

/// Returns TRUE when a ladder between levels at spot (list(lower, upper)) would reach a retired level; `why[1]` then says so.
/proc/storey_placed_ladder_refused(list/spot, list/why)
	if (!spot || spot.len < 2 || !storeys_replace_levels())
		return FALSE
	var/turf/upper = spot[2]
	if (!upper || !storey_retired_level(upper.z))
		return FALSE
	if (islist(why))
		why.Cut()
		why += "There is no floor or rooftop above to lean the ladder against."
	return TRUE

/// Stands wooden ladder L on T for user as a ladder up to the next storey. Returns TRUE when it took over the click.
/proc/storey_ladder_stand(obj/item/weapon/hole_ladder/L, turf/T, mob/user)
	if (!storeys_replace_levels() || !T || !user)
		return FALSE
	var/list/why = list()
	var/list/spot = storey_ladder_spot(T, user, why)
	if (!spot)
		// Ground with nothing above is an ordinary click, not a ladder attempt.
		if (!storey_of(user) && !loft_at(T, 1))
			var/near = FALSE
			for (var/d in cardinal)
				if (loft_at(get_step(T, d), 1))
					near = TRUE
			if (!near)
				return FALSE
		to_chat(user, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't stand a ladder there."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts standing up \the [L]."), SPAN_NOTICE("You start standing up \the [L]..."))
	if (!do_after(user, 40, T))
		return TRUE
	if (QDELETED(L) || user.get_active_hand() != L || get_dist(get_turf(user), T) > 1)
		return TRUE
	spot = storey_ladder_spot(T, user, why)
	if (!spot)
		to_chat(user, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't stand a ladder there."))
		return TRUE
	qdel(L)
	var/obj/structure/loft_stairs/upper_ladder/U = new(T)
	U.from_storey = spot[1]
	U.storey = spot[1] + 1
	U.lean_dir = spot[2]
	if (U.lean_dir)
		U.dir = U.lean_dir
	if (U.from_storey > 0)
		U.storey_fitting_put(U.from_storey)
	playsound(T, 'sound/effects/ladder.ogg', 50, TRUE, -1)
	user.visible_message(SPAN_NOTICE("[user] stands up a ladder."), SPAN_NOTICE("You stand the ladder up. Stand on it and click it to climb."))
	return TRUE

/// Returns TRUE when Climb Up for H means climbing onto a storey: up on one already, or under a retired level.
/proc/storey_ledge_climb_applies(mob/living/human/H)
	if (!H || !storeys_replace_levels())
		return FALSE
	if (storey_of(H) > 0)
		return TRUE
	var/turf/here = get_turf(H)
	return here && storey_retired_level(multiz_level_above(here.z))

// Climb Up on a wall: onto the storey over it, from the ground or a storey
// under it, with open sky over the climber. With terrain_only, only the place
// is checked, not whether H can climb now.
/// Returns the floor H would reach by climbing the wall in direction onto the storey above, or null with `why[1]` naming the reason.
/proc/storey_ledge_destination(mob/living/human/H, direction, list/why, terrain_only = FALSE)
	var/problem = terrain_only ? null : ledge_climber_problem(H)
	var/obj/structure/loft/landing
	if (!problem && !(direction in cardinal))
		problem = "Face straight toward the wall you want to climb."
	if (!problem)
		var/turf/here = get_turf(H)
		var/from = max(0, storey_of(H))
		var/turf/wall_turf = get_step(here, direction)
		if (canopy_at_storey(here, from))
			problem = "There is a canopy over you. Climb where the sky is open."
		else if (loft_at(here, from + 1) || storey_ladder_under_roof(here, from))
			problem = "There is a roof or floor over you. Climb where the sky is open."
		else if (!wall_turf)
			problem = "There is no wall in front of you to climb."
		else
			var/wall = FALSE
			if (from)
				var/obj/structure/loft/W = loft_at(wall_turf, from)
				wall = W && W.blocks
			else
				wall = wall_turf.density
				for (var/obj/covers/C in wall_turf)
					if (C.wall && !C.incomplete && C.health > 0)
						wall = TRUE
			if (!wall)
				problem = "There is no wall in front of you to climb."
			else
				landing = loft_walkable(wall_turf, H, from + 1)
				if (!landing)
					problem = "There is no clear floor or rooftop on top of that wall."
				else if ((map && map.check_caribbean_block(H, wall_turf)) || !persistence_movement_allowed(H, wall_turf))
					problem = "You can't climb up there right now."
	if (problem)
		if (islist(why))
			why.Cut()
			why += problem
		return null
	return landing

/// Climbs this human up the wall in direction onto the storey over it. Returns TRUE on success.
/mob/living/human/proc/storey_wall_climb(direction)
	var/turf/start = get_turf(src)
	var/list/why = list()
	var/obj/structure/loft/landing = storey_ledge_destination(src, direction, why)
	if (!landing)
		to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't climb up here."))
		return FALSE
	if (!may_do_after)
		return FALSE // at it already, or at something else
	if (dir != direction)
		set_dir(direction)
	visible_message(SPAN_NOTICE("[src] starts climbing the wall."))
	var/datum/storey_climb/by_hand/climb = hand_climb(direction, TRUE, 30)
	if (!do_after(src, 30, start) || get_turf(src) != start || storey_ledge_destination(src, direction) != landing)
		hand_climb_back(climb)
		return FALSE
	visible_message(SPAN_NOTICE("[src] climbs up over the wall."))
	return loft_board(landing, null, climb?.next_part(landing.storey))

// Climb Down at the edge of a storey: the way back from Climb Up, onto the
// floor or the ground one storey below the open air beside the climber.
/// Returns TRUE when Climb Down for H means climbing off a storey's edge.
/proc/storey_edge_descent_applies(mob/living/human/H)
	return H && storeys_replace_levels() && H.loft_floor && H.loft_floor.storey > 0

/// Returns the loft floor or the turf that H would reach by climbing down over the edge of their storey in direction, or null with `why[1]` naming the reason.
/proc/storey_edge_descent_destination(mob/living/human/H, direction, list/why, terrain_only = FALSE)
	var/problem = terrain_only ? null : ledge_climber_problem(H)
	. = null
	if (!problem && !(direction in cardinal))
		problem = "Face straight toward the edge you want to climb down."
	if (!problem)
		var/turf/here = get_turf(H)
		var/turf/edge = get_step(here, direction)
		var/from = H.loft_floor.storey
		if (!edge || edge.density && from == 1 || loft_at(edge, from))
			problem = "There is no open edge there to climb down."
		else if (storey_fitting_edge_blocks(here, edge, from))
			problem = "Something along that edge is in the way."
		else if ((map && map.check_caribbean_block(H, edge)) || !persistence_movement_allowed(H, edge))
			problem = "You can't climb down there right now."
		else if (from > 1)
			. = loft_walkable(edge, H, from - 1)
			if (!.)
				problem = loft_at(edge, from - 1) ? "Something below is in the way. Try another side." : "The drop is more than one storey. Build a floor or a ladder lower down first."
		else if (ledge_landing_clear(edge))
			. = edge
		else
			problem = "The ground below is not clear, solid footing. Try another side."
	if (problem)
		if (islist(why))
			why.Cut()
			why += problem
		return null

/// Climbs this human down over the edge of their storey in direction, onto the storey or the ground below. Returns TRUE on success.
/mob/living/human/proc/storey_edge_climb_down(direction)
	var/turf/start = get_turf(src)
	var/obj/structure/loft/was_on = loft_floor
	var/list/why = list()
	var/atom/landing = storey_edge_descent_destination(src, direction, why)
	if (!landing)
		to_chat(src, SPAN_WARNING(why.len && why[1] ? why[1] : "You can't climb down here."))
		return FALSE
	if (!may_do_after)
		return FALSE // at it already, or at something else
	visible_message(SPAN_NOTICE("[src] starts climbing down over the edge."), SPAN_NOTICE("You start lowering yourself over the edge..."))
	var/datum/storey_climb/by_hand/climb = hand_climb(direction, FALSE, 30)
	if (!do_after(src, 30, start) || get_turf(src) != start || loft_floor != was_on || storey_edge_descent_destination(src, direction) != landing)
		hand_climb_back(climb)
		return FALSE
	visible_message(SPAN_NOTICE("[src] climbs down from above."), SPAN_NOTICE("You climb down safely."))
	window_frame_on(start, was_on.storey)?.cut_climber(src) // out of a window with glass left in it
	var/obj/structure/loft/lower = landing
	if (istype(lower))
		return loft_board(lower, null, climb?.next_part(lower.storey))
	loft_leave(landing, "moved", null, climb?.next_part(0))
	return TRUE

/// Climbs this human down the first edge of their storey around them that works, the one they face first, or says why none does.
/mob/living/human/proc/storey_climb_down_any_edge()
	var/list/why = list()
	var/first_problem
	for (var/direction in edge_descent_directions(dir))
		if (storey_edge_descent_destination(src, direction, why))
			return storey_edge_climb_down(direction)
		if (!first_problem && !loft_at(get_step(src, direction), loft_floor.storey) && why.len && why[1])
			first_problem = why[1]
	to_chat(src, SPAN_WARNING(first_problem || "There is no open edge next to you to climb down."))
	return FALSE
