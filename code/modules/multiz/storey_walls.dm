// ============================================================
// Walls of every kind on a storey
// ------------------------------------------------------------
// A wall on the ground is a cover (/obj/covers with wall set). A cover fills
// its whole tile, so one built upstairs would stand in the room below too.
// A storey has its own wall, /obj/structure/loft/wall/built, and any wall a
// player can build on the ground is built up there as one of those that takes
// after it: wall_type is the cover it is built like. It has that wall's name,
// look, joins, material, picture in the 2.5D view and the number of storeys it
// carries (storey_wall_sample), and gives back what it was built from.
//
// - A wall from the crafting menu is made by storey_wall_new() in place of the
//   cover (stack.dm), and storey_piece_settle() puts it on the builder's storey.
// - A wall raised by hand, course by course (bricks, clay blocks, cob, adobe,
//   cement, dirt blocks, logs), stands as /obj/structure/storey_wall_works
//   until its last course (storey_wall_courses).
// - A wall frame up there is finished into one (wallframe/raise_wall).
//
// Archways, bars, tents and snow walls stay on the ground: a storey wall
// always blocks the way and the view.
// ============================================================

/obj/structure/loft/wall/built
	// The wall cover this wall is built like, or null for a plain loft wall.
	var/wall_type = null
	// What it was built from, item type = units, given back when it is taken down.
	var/list/wall_build_materials = null

/// How a wall raised by hand goes up, by the cover its first course makes on the ground: list(finished wall, course item, courses, icon, icon states by course), or null.
/proc/storey_wall_courses(path)
	var/static/list/known
	if (!known)
		known = list()
		known["[/obj/covers/dirt_wall/blocks/incomplete]"] = list(/obj/covers/dirt_wall/blocks, /obj/item/weapon/barrier, 4, 'icons/turf/walls.dmi', list("drysod_wall_inc1", "drysod_wall_inc2", "drysod_wall_inc3"))
		known["[/obj/covers/clay_wall/incomplete]"] = list(/obj/covers/clay_wall, /obj/item/weapon/clay/claybricks/fired, 3, 'icons/obj/claystuff.dmi', list("claybrickwall_inc1", "claybrickwall_inc2"))
		known["[/obj/covers/clay_wall/sumerian/incomplete]"] = list(/obj/covers/clay_wall/sumerian, /obj/item/weapon/clay/claybricks/fired, 3, 'icons/obj/claystuff.dmi', list("sumerian-wall_inc1", "sumerian-wall_inc2"))
		known["[/obj/covers/cement_wall/incomplete]"] = list(/obj/covers/cement_wall, /obj/item/weapon/clay/advclaybricks/fired/cement, 2, 'icons/turf/walls.dmi', list("cement_wall_inc0"))
		known["[/obj/covers/brick_wall/incomplete]"] = list(/obj/covers/brick_wall, /obj/item/weapon/clay/advclaybricks/fired, 6, 'icons/turf/walls.dmi', list("new_brick_inc0"))
		known["[/obj/covers/cob_wall/incomplete]"] = list(/obj/covers/cob_wall, /obj/item/weapon/cob_mix, 4, 'icons/obj/earth_building.dmi', list("cob_wall_inc1", "cob_wall_inc2", "cob_wall_inc3"))
		known["[/obj/covers/adobe_wall/incomplete]"] = list(/obj/covers/adobe_wall, /obj/item/weapon/adobe_bricks, 4, 'icons/obj/earth_building.dmi', list("adobe_wall_inc1", "adobe_wall_inc2", "adobe_wall_inc3"))
		known["[/obj/covers/wood_wall/log_build]"] = list(/obj/covers/wood_wall/log, /obj/item/stack/material/wood, 4, 'icons/obj/log_wall_build.dmi', list("sill", "courses", "upper"))
		known["[/obj/covers/wood_wall/log_build/corner]"] = list(/obj/covers/wood_wall/log/corner, /obj/item/stack/material/wood, 4, 'icons/obj/log_wall_build.dmi', list("sill_corner", "courses_corner", "upper_corner"))
	return known["[path]"]

/// The windows a wall raised by hand can be finished as, by its finished type: name = list(window frame, height), or null.
/proc/storey_wall_windows(path)
	switch (path)
		if (/obj/covers/brick_wall)
			return list("Window" = list(/obj/structure/window_frame/joined/brick, ""), "High Window" = list(/obj/structure/window_frame/joined/brick, "high"), "Low Window" = list(/obj/structure/window_frame/joined/brick, "low"))
		if (/obj/covers/clay_wall/sumerian)
			return list("Window" = list(/obj/structure/window_frame/sumerian, null))
		if (/obj/covers/cob_wall)
			return list("Window" = list(/obj/structure/window_frame/redearth, null))
		if (/obj/covers/adobe_wall)
			return list("Window" = list(/obj/structure/window_frame/clay, null))
	return null

/// Returns TRUE when path is a wall cover that can be built on a storey, whole or course by course.
/proc/storey_wall_type(path)
	if (!ispath(path, /obj/covers))
		return FALSE
	if (storey_wall_courses(path))
		return TRUE
	if (ispath(path, /obj/covers/tent) || ispath(path, /obj/covers/snow_wall))
		return FALSE
	var/obj/covers/C = path
	return initial(C.wall) && initial(C.density) && initial(C.opacity) && !initial(C.incomplete) && initial(C.health) < 10000

/// Returns TRUE when a wall of path built by user goes up on the storey they stand on, not on the ground.
/proc/storey_wall_target(mob/user, path)
	return ismob(user) && user.loft_floor && user.loft_floor.storey && storey_wall_type(path)

/// Returns why user cannot build a wall on T on the storey they stand on, or null.
/proc/storey_wall_build_refusal(turf/T, mob/user)
	. = storey_land_build_refusal(T, /obj/structure/loft/wall/built, user) // storey_building.dm
	if (.)
		return
	var/atom/piece = tile_wall_piece(T, user)
	if (piece)
		return "There is already \a [piece] here."

/// What a wall cover of path is like when it stands: list(the storeys it carries, its picture in the 2.5D view). Read once from one that is made and thrown away, so both always match the wall on the ground.
/proc/storey_wall_sample(path)
	var/static/list/known
	if (!known)
		known = list()
	var/list/found = known["[path]"]
	if (!found)
		var/obj/covers/C = new path(null)
		found = list(C.building_support_tier(), C.tilt_texture())
		known["[path]"] = found
		qdel(C)
	return found

/// Makes the storey wall for a wall cover of path on T, or its first course when it is raised by hand. The caller puts it on its storey.
/proc/storey_wall_new(path, turf/T)
	if (storey_wall_courses(path))
		return new /obj/structure/storey_wall_works(T, path)
	var/obj/structure/loft/wall/built/W = new(T)
	W.wall_dress(path)
	return W

/// Makes a wall of path on T on storey, from materials, facing dir. Returns it.
/proc/storey_wall_raise(path, turf/T, storey, list/materials = null, dir = SOUTH)
	var/obj/structure/O = storey_wall_new(path, T)
	O.dir = dir
	if (istype(O, /obj/structure/storey_wall_works))
		var/obj/structure/storey_wall_works/works = O
		works.wall_build_materials = materials
		works.storey_fitting_put(storey)
		return works
	var/obj/structure/loft/wall/built/W = O
	W.wall_build_materials = materials
	W.storey = storey
	W.hide_level = storey_hide_level(storey)
	W.invisibility = W.hide_level
	W.loft_ghost_show()
	loft_wall_epoch++
	compartment_barrier_changed(T) // compartments.dm
	if (storey > 0)
		storey_shadow_refresh(T) // storey_exterior.dm
		storey_roof_top_fit(T) // storey_levels_retired.dm
	return W

/// Drops materials (item type = units) on T, on the storey of from.
/proc/storey_wall_give_back(turf/T, list/materials, atom/movable/from)
	for (var/key in materials)
		var/path = text2path(key)
		var/units = materials[key]
		if (!ispath(path, /obj/item) || units <= 0)
			continue
		if (!ispath(path, /obj/item/stack))
			loose_pile_spawn(path, T, units, from)
			continue
		var/obj/item/stack/kind = path
		while (units >= 1)
			var/count = min(round(units), max(1, initial(kind.max_amount)))
			var/obj/item/stack/S = new path(T, count)
			S.loft_item_put_up(storey_of(from))
			units -= count

// ---- the finished wall ------------------------------------------------------

/// Makes this wall take after a wall cover of path.
/obj/structure/loft/wall/built/proc/wall_dress(path)
	var/obj/covers/C = path
	wall_type = path
	name = initial(C.name)
	desc = initial(C.desc)
	icon = initial(C.icon)
	icon_state = initial(C.icon_state)
	color = initial(C.color)
	wooden = lowertext(initial(C.material)) == "wood"
	flammable = initial(C.flammable)

/obj/structure/loft/wall/takes_wall_slot()
	return TRUE

/obj/structure/loft/wall/built/examine(mob/user)
	. = ..()
	if (wall_type && storey > 0)
		to_chat(user, SPAN_NOTICE("It holds up floors laid over it, up to [building_support_tier()] storeys from the ground."))

/obj/structure/loft/wall/built/loft_ghost_show()
	check_relatives(TRUE, TRUE)
	return ..()

// Walls of one kind join, as they do on the ground, and so do their windows (window_joined.dm).
/obj/structure/loft/wall/built/check_relatives(update_self = FALSE, update_others = FALSE)
	var/obj/covers/C = wall_type
	if (!C || !initial(C.adjusts) || !isturf(loc))
		return
	join_neighbours(src, TRUE, initial(C.base_icon_state), update_self, update_others)
	if (update_self && ghost && !QDELETED(ghost))
		ghost.redraw()

/obj/structure/loft/wall/built/can_join_with(atom/W)
	var/obj/covers/C = wall_type
	if (!C || !initial(C.adjusts) || QDELETED(W))
		return FALSE
	if (joined_window_family(W) == initial(C.base_icon_state))
		return TRUE
	if (!istype(W, /obj/structure/loft/wall/built))
		return FALSE
	var/obj/structure/loft/wall/built/other = W
	var/obj/covers/K = other.wall_type
	return K && initial(K.adjusts) && initial(K.base_icon_state) == initial(C.base_icon_state)

/// Redraws the joins of the walls beside T on storey, after one on T has gone.
/proc/storey_wall_joins_refresh(turf/T, storey)
	if (!T)
		return
	for (var/d in cardinal)
		var/turf/N = get_step(T, d)
		if (!N)
			continue
		for (var/obj/structure/S in N) // any storey: the storey is checked below
			if (!QDELETED(S) && storey_of(S) == storey && (istype(S, /obj/structure/loft/wall/built) || joined_window_family(S)))
				S.check_relatives(TRUE, FALSE)

/obj/structure/loft/wall/built/dismantle_gives_back()
	if (!wall_type)
		return FALSE
	storey_wall_give_back(get_turf(src), wall_build_materials, src)
	return TRUE

// ---- a wall going up course by course ---------------------------------------

/obj/structure/storey_wall_works
	name = "unfinished wall"
	desc = "A wall being raised a course at a time."
	icon = 'icons/turf/walls.dmi'
	icon_state = "new_brick_inc0"
	density = TRUE
	opacity = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	flammable = FALSE
	dismantle_wood_fallback = FALSE
	// The cover its first course makes on the ground (storey_wall_courses).
	var/courses_of = null
	var/laid = 1
	var/list/wall_build_materials = null
	/// When the newest lift of cob has firmed up enough for another.
	var/tmp/wet_until = 0
	var/tmp/busy = FALSE

/obj/structure/storey_wall_works/New(newloc, path = null)
	if (path)
		courses_of = path
		works_look()
	..()

/obj/structure/storey_wall_works/takes_wall_slot()
	return TRUE

/// Shows the courses laid so far.
/obj/structure/storey_wall_works/proc/works_look()
	var/list/plan = storey_wall_courses(courses_of)
	if (!plan)
		return
	var/obj/covers/done = plan[1]
	var/list/states = plan[5]
	name = "unfinished [initial(done.name)]"
	icon = plan[4]
	icon_state = states[min(laid, states.len)]
	flammable = initial(done.flammable)

/obj/structure/storey_wall_works/storey_fitting_loaded()
	works_look()
	..()

/obj/structure/storey_wall_works/examine(mob/user)
	. = ..()
	var/list/plan = storey_wall_courses(courses_of)
	if (!plan)
		return
	var/obj/item/course = plan[2]
	to_chat(user, SPAN_NOTICE("[laid] of [plan[3]] courses are laid. Add [initial(course.name)] to raise it."))
	if (world.time < wet_until)
		to_chat(user, SPAN_NOTICE("The top lift is still wet."))

/obj/structure/storey_wall_works/attackby(obj/item/W, mob/user)
	var/list/plan = storey_wall_courses(courses_of)
	if (!plan || !istype(W, plan[2]) || !ismob(user))
		return ..()
	if (storey_of(user) != storey_fitting)
		to_chat(user, SPAN_WARNING("Stand on the same floor as the wall to work on it."))
		return
	if (busy)
		return
	busy = TRUE
	add_course(W, user, plan)
	if (!QDELETED(src))
		busy = FALSE

/// Returns why course item W cannot go on this wall yet, or null.
/obj/structure/storey_wall_works/proc/course_refusal(obj/item/W)
	if (world.time < wet_until)
		return "The last lift is still wet and would slump under another. Let it firm up first."
	if (istype(W, /obj/item/weapon/cob_mix) && earth_building_rained_on(src))
		return "The rain would wash the cob away. Wait for it to stop."
	if (istype(W, /obj/item/weapon/adobe_bricks))
		var/obj/item/weapon/adobe_bricks/B = W
		if (!B.adobe_dry())
			return "These bricks are still wet; they would slump in the wall."
	return null

/// Lays one more course of W on this wall for user after a wait, and finishes the wall with the last one.
/obj/structure/storey_wall_works/proc/add_course(obj/item/W, mob/user, list/plan)
	var/refusal = course_refusal(W)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return
	if (laid < plan[3])
		var/material = W.name
		var/course_time = istype(W, /obj/item/stack/material/wood) ? log_wall_step_time(user) : 20
		to_chat(user, SPAN_NOTICE("You start adding [material] to the wall..."))
		if (!do_after(user, course_time, src) || QDELETED(src) || QDELETED(W) || W.loc != user || storey_of(user) != storey_fitting || laid >= plan[3])
			return
		var/path = W.type
		if (istype(W, /obj/item/stack))
			var/obj/item/stack/S = W
			if (!S.use(1))
				return
		else if (!W.loose_pile_use(1))
			return
		wall_record_material(path)
		laid++
		if (laid < plan[3])
			if (ispath(path, /obj/item/weapon/cob_mix))
				wet_until = world.time + cob_lift_dry_time()
			works_look()
			to_chat(user, SPAN_NOTICE("You lay another course ([laid] of [plan[3]])."))
			return
	finish_wall(user, plan[1])

/obj/structure/storey_wall_works/proc/wall_record_material(path, units = 1)
	if (!wall_build_materials)
		wall_build_materials = list()
	wall_build_materials["[path]"] += units

/// Turns this into the finished wall of path, or a window of its kind when user asks for one.
/obj/structure/storey_wall_works/proc/finish_wall(mob/user, path)
	var/list/windows = storey_wall_windows(path)
	var/choice = null
	if (windows)
		// Someone playing from Discord has no client: the prompt itself knows how to ask them.
		var/list/shapes = list("Wall")
		for (var/shape in windows)
			shapes += shape
		choice = WWinput(user, "What should this be?", "Finish the Wall", "Wall", shapes)
		if (QDELETED(src))
			return
	var/turf/T = get_turf(src)
	var/storey = storey_fitting
	var/list/materials = wall_build_materials
	var/facing = dir
	var/list/window = windows && istext(choice) ? windows[choice] : null
	qdel(src)
	if (window)
		var/window_type = window[1]
		var/obj/structure/frame = isnull(window[2]) ? new window_type(T) : new window_type(T, window[2])
		frame.storey_fitting_put(storey)
		frame.check_relatives(TRUE, TRUE)
		to_chat(user, SPAN_NOTICE("You finish \the [frame]."))
		return frame
	var/obj/structure/loft/wall/built/W = storey_wall_raise(path, T, storey, materials, facing)
	to_chat(user, SPAN_NOTICE("You finish \the [W]."))
	return W

/obj/structure/storey_wall_works/dismantle_gives_back()
	storey_wall_give_back(get_turf(src), wall_build_materials, src)
	return TRUE

// ---- wall frames ------------------------------------------------------------

/obj/structure/wallframe
	// What the last payment for finishing this frame was made in, and how much.
	var/tmp/paid_type = null
	var/tmp/paid_units = 0

/// Finishes this frame as a wall of path, on the storey the frame stands on.
/obj/structure/wallframe/proc/raise_wall(path)
	if (!storey_fitting)
		new path(loc)
		qdel(src)
		return
	var/turf/T = get_turf(src)
	var/storey = storey_fitting
	var/facing = dir
	var/list/materials = list()
	var/frame_stack = crafted_refund_stack(type)
	if (frame_stack)
		materials["[frame_stack]"] = crafted_refund_units(type)
	if (paid_type)
		materials["[paid_type]"] += paid_units
	qdel(src)
	storey_wall_raise(path, T, storey, materials, facing)

/// Tells H that a doorway needs no frame on a storey. Returns TRUE when this frame stands on one.
/obj/structure/wallframe/proc/doorway_refused(mob/H)
	if (!storey_fitting)
		return FALSE
	to_chat(H, SPAN_WARNING("Up here, take the frame down and hang a door in the gap."))
	return TRUE

// ---- things hung on it ------------------------------------------------------

/// Returns TRUE when a wall of storey, a storey off the ground, stands on T. In the earth the rock left standing is one too.
/proc/storey_solid_wall_at(turf/T, storey)
	if (!T)
		return FALSE
	if (T.density)
		return TRUE
	return loft_wall_on(T, storey) || (storey < 0 && !loft_at(T, storey))

/obj/structure/loft/wall/built/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/poster))
		poster_put_up(W, user)
		return
	return ..()

/// Puts poster P up on this wall for user after a wait.
/obj/structure/loft/wall/built/proc/poster_put_up(obj/item/weapon/poster/P, mob/user)
	if (storey_of(user) != storey)
		return
	to_chat(user, SPAN_NOTICE("You start putting \the [P] up on \the [src]..."))
	if (!do_after(user, 7 SECONDS, src) || QDELETED(src) || QDELETED(P) || P.loc != user || storey_of(user) != storey)
		return
	var/obj/structure/poster/hung
	if (istype(P, /obj/item/weapon/poster/religious))
		var/obj/item/weapon/poster/religious/from = P
		var/obj/structure/poster/religious/R = new(get_turf(src))
		R.religion = from.religion
		R.symbol = from.symbol
		R.color1 = from.color1
		R.color2 = from.color2
		hung = R
	else if (istype(P, /obj/item/weapon/poster/faction))
		var/obj/item/weapon/poster/faction/from = P
		var/obj/structure/poster/faction/F = new(get_turf(src))
		F.faction = from.faction
		F.bstyle = from.bstyle
		F.color1 = from.color1
		F.color2 = from.color2
		hung = F
	else
		return
	hung.storey_fitting_put(storey)
	visible_message(SPAN_NOTICE("[user] puts \the [P] up on \the [src]."))
	user.drop_from_inventory(P)
	qdel(P)
