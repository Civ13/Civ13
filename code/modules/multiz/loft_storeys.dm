// PROTOTYPE (branch only, not for live): a second storey with no z-level.
//
// A loft is an upper floor built on the street's own level. Its floor and walls
// are objects on the same tiles as the rooms under them, like the raised deck
// of a vehicle (vehicle_decks.dm), and the people up there stand on those same
// tiles. Nothing is allocated above the map, nothing falls through open air,
// and going up or down is a step across the screen, never a jump to another
// level.
//
// Who sees what, without client images or extra planes:
//   - Everything on a loft (its floor, its walls, the people on it, what they
//     put down) has invisibility LOFT_INVISIBILITY, above what the living see.
//     People downstairs simply do not see the loft, so their room looks as it
//     does today. From outside, the building's roof covers it as before.
//   - Someone on a loft sees invisibility up to LOFT_INVISIBILITY (update_sight
//     in life.dm), and the loft floor is drawn over the room below
//     (LOFT_FLOOR_LAYER is above people and furniture). Where the loft has no
//     floor, over the stairs or a hall left open, they look straight down into
//     the room below and see who moves there.
//
// Moving: the loft floor is walked tile by tile like a vehicle roof (client
// Move in mob_movement.dm calls loft_step). Walk onto loft stairs the way they
// climb to go up; walk from the top step back over them to go down. Both are
// a glide with the camera, so the view never cuts.
//
// Reach: only things on the same storey are in reach (click.dm adjacency and
// tree_melee_blocked). A gun still fires.
//
// Telling that someone is up there:
//   - The room below sees a soft shadow on the boards overhead under each
//     person on the loft (/obj/effect/loft_tread). It follows them, darkens for
//     a moment at each step, cannot be clicked and says nothing of who it is.
//     Their steps on the boards are heard.
//   - The person up there has a label at the top of the screen for as long as
//     they are on the loft (/obj/screen/loft_label).
//
// What this prototype leaves out (see the findings write-up): atmospherics,
// fire, explosions, other sounds, light from lamps on the loft, projectiles crossing
// storeys, throwing, pulling, animals and NPCs on lofts, saving a person's
// place on a loft (they wake downstairs), lofts open to the sky, and more than
// one loft over the same tile.

#define LOFT_INVISIBILITY 30
#define LOFT_FLOOR_LAYER 9
#define LOFT_WALL_LAYER 9.1
#define LOFT_ITEM_LAYER 9.2
#define LOFT_WALKER_LAYER 9.5
// Over everything downstairs, under the loft floor: darkens the room below
// where the loft is open, seen only from up there.
#define LOFT_SHADE_LAYER 8.9
// The shadow of someone overhead, as the room below sees it: over everything
// downstairs, under the shade and the loft floor, so nobody on the loft sees it
// through the boards, and under a roof (10.1), so nobody outside does either.
#define LOFT_TREAD_LAYER 8.8
#define LOFT_TREAD_ALPHA 105
#define LOFT_TREAD_STEP_ALPHA 165
// Deciseconds for the glide up or down the stairs.
#define LOFT_STAIRS_GLIDE 4
// Deciseconds before the stairs take the same person again.
#define LOFT_REPEAT_DELAY 5

/obj/structure/loft
	name = "loft floor"
	desc = "Boards laid over the joists of the room below."
	icon = 'icons/turf/flooring/wood.dmi'
	icon_state = "wood"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = LOFT_INVISIBILITY
	layer = LOFT_FLOOR_LAYER
	not_movable = TRUE
	not_disassemblable = TRUE
	// A wall up on the loft: nobody up there walks through it.
	var/blocks = FALSE

/obj/structure/loft/wall
	name = "loft wall"
	desc = "A wall of the upper storey."
	icon = 'icons/turf/walls.dmi'
	icon_state = "b_wood_wall"
	layer = LOFT_WALL_LAYER
	blocks = TRUE

// Laid over the open part of a room with a loft (the stairwell, under an open
// gallery edge). Seen only from the loft, it makes the room below read as below:
// the colour and alpha match the open-air view's one-level shade.
/obj/effect/loft_shade
	name = "the room below"
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	color = "#0a1020"
	alpha = 102
	invisibility = LOFT_INVISIBILITY
	layer = LOFT_SHADE_LAYER
	mouse_opacity = 0
	anchored = TRUE
	simulated = FALSE

// The sign, for the room below, that someone walks on the loft: a soft dark
// patch on the boards overhead, under their feet. It is a plain object the
// living see, on the walker's tile, moved with them (loft_glide_to). It shows
// a shape only, never the person, and the mouse passes through it.
// Art: the plain white tile of effects.dmi, blackened, shrunk and blurred.
/obj/effect/loft_tread
	name = "movement overhead"
	desc = "Someone is walking on the floor above."
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	color = "#000000"
	alpha = 0
	layer = LOFT_TREAD_LAYER
	mouse_opacity = 0
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/tmp/mob/living/human/walker = null

/obj/effect/loft_tread/New()
	..()
	var/matrix/M = matrix()
	M.Scale(0.62, 0.44)
	transform = M
	pixel_y = -7
	filters = filter(type = "blur", size = 3)
	animate(src, alpha = LOFT_TREAD_ALPHA, time = LOFT_STAIRS_GLIDE)

/obj/effect/loft_tread/Destroy()
	if (walker)
		GLOB.destroyed_event && GLOB.destroyed_event.unregister(walker, src, /obj/effect/loft_tread/proc/walker_gone)
		if (walker.loft_tread == src)
			walker.loft_tread = null
		walker = null
	return ..()

/// Removes this shadow when its walker is deleted.
/obj/effect/loft_tread/proc/walker_gone()
	if (!QDELETED(src))
		qdel(src)

// dx, dy: the pixel offset the walker starts the glide from (loft_glide_to).
/// Moves this shadow to dest with the walker, gliding over time deciseconds.
/obj/effect/loft_tread/proc/follow(turf/dest, dx = 0, dy = 0, time = 0)
	if (!dest)
		return
	var/base_x = initial(pixel_x)
	var/base_y = -7
	loc = dest
	if (!time || (!dx && !dy))
		pixel_x = base_x
		pixel_y = base_y
		return
	pixel_x = base_x + dx
	pixel_y = base_y + dy
	animate(src, pixel_x = base_x, pixel_y = base_y, time = time)
	// The boards take the weight: darker for a moment at each step.
	animate(src, alpha = LOFT_TREAD_STEP_ALPHA, time = 1, flags = ANIMATION_PARALLEL)
	animate(alpha = LOFT_TREAD_ALPHA, time = max(2, time))

// Shown to the person on the loft for as long as they are up there.
/obj/screen/loft_label
	name = "on the loft"
	icon = null
	screen_loc = "CENTER-5,NORTH-2"
	plane = HUD_PLANE
	layer = 1001
	mouse_opacity = 0
	maptext_width = 352
	maptext_height = 16
	should_save = FALSE
	maptext = "<span style='font-family:Verdana;font-size:8pt;text-align:center;color:#f2e6c8;-dm-text-outline:1px #1b140c'>On the loft: the room below can't see you. Take the stairs to go down</span>"

/obj/structure/loft_stairs
	name = "loft stairs"
	desc = "A flight of stairs up to the loft. Walk onto them the way they climb."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "wood2_stairs"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.4
	not_movable = TRUE
	not_disassemblable = TRUE

/// Returns the turf at the top of these stairs, where the loft begins.
/obj/structure/loft_stairs/proc/top_turf()
	return get_step(src, dir)

/obj/structure/loft_stairs/examine(mob/user)
	. = ..()
	if (!loft_walkable(top_turf()))
		to_chat(user, SPAN_NOTICE("They lead up to nothing: there is no loft floor at the top."))

// Clicking the stairs you stand on or beside climbs them.
/obj/structure/loft_stairs/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	var/mob/living/human/H = user
	if (H.loft_floor)
		if (get_turf(H) == top_turf())
			H.loft_leave(get_turf(src))
		return
	H.loft_climb(src)

// The person's loft floor; on /mob so movement can test it cheaply.
/mob/var/tmp/obj/structure/loft/loft_floor = null
/mob/living/human/var/tmp/loft_old_layer = null
/mob/living/human/var/tmp/loft_moved_at = 0
/mob/living/human/var/tmp/loft_warned_at = 0
/mob/living/human/var/tmp/obj/effect/loft_tread/loft_tread = null
/mob/living/human/var/tmp/obj/screen/loft_label/loft_label = null
// Saved so a loft item stays up there over a save.
/obj/item/var/loft_item = FALSE

// A place on a loft is never saved: a restored person stands downstairs.
/mob/living/human/persistence_runtime_var(key)
	return key == "loft_floor" || key == "loft_old_layer" || key == "loft_moved_at" || key == "loft_warned_at" || key == "loft_tread" || key == "loft_label" || ..()

/// Returns the loft floor or wall on T, or null.
/proc/loft_at(turf/T)
	if (!T)
		return null
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L))
			return L
	return null

/// Returns the loft floor someone may step onto at T, or null. mover is left out of the crowd check.
/proc/loft_walkable(turf/T, mob/mover = null)
	if (!T)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L))
			continue
		if (L.blocks)
			return null
		floor = L
	if (!floor)
		return null
	for (var/mob/living/M in T)
		if (M != mover && M.loft_floor && M.loc == T)
			return null
	return floor

/// Returns TRUE when A is up on a loft storey.
/proc/is_on_loft(atom/A)
	if (ismob(A))
		var/mob/M = A
		return !!M.loft_floor
	if (istype(A, /obj/structure/loft))
		return TRUE
	if (istype(A, /obj/item))
		var/obj/item/I = A
		return I.loft_item && isturf(I.loc)
	return FALSE

/// What the living see while on a loft; used by update_sight.
/proc/loft_see_invisible()
	return LOFT_INVISIBILITY

// TRUE when user cannot reach A because one of them is up on a loft and the
// other is not. The stairs are reachable from both storeys.
/// Returns TRUE when user and A are on different storeys of a loft.
/proc/loft_reach_blocked(mob/user, atom/A)
	if (!ismob(user) || !A || A == user)
		return FALSE
	if (istype(A, /obj/structure/loft_stairs))
		return FALSE
	if (!user.loft_floor)
		return is_on_loft(A)
	if (isturf(A))
		return TRUE
	return !is_on_loft(A)

/// loft_reach_blocked with a message to the user.
/proc/loft_reach_refused(mob/user, atom/A)
	if (!loft_reach_blocked(user, A))
		return FALSE
	if (user.loft_floor)
		to_chat(user, SPAN_WARNING("You can't reach down there from the loft."))
	else
		to_chat(user, SPAN_WARNING("You can't reach up there."))
	return TRUE

// Glides this person from where they stand to dest over time deciseconds,
// moving the camera with them so the view slides instead of cutting.
/// Moves this human to dest with a smooth glide of sprite and camera.
/mob/living/human/proc/loft_glide_to(turf/dest, time)
	var/turf/start = get_turf(src)
	if (!dest || !start)
		return
	var/dx = (start.x - dest.x) * world.icon_size + step_x
	var/dy = (start.y - dest.y) * world.icon_size + step_y
	var/base_x = pixel_x
	var/base_y = pixel_y
	forceMove(dest)
	step_x = 0
	step_y = 0
	if (loft_tread)
		loft_tread.follow(dest, dx, dy, time)
	if (!time || (!dx && !dy))
		return
	pixel_x = base_x + dx
	pixel_y = base_y + dy
	animate(src, pixel_x = base_x, pixel_y = base_y, time = time)
	if (client && !looking && !client.pixel_x && !client.pixel_y)
		client.pixel_x = dx
		client.pixel_y = dy
		animate(client, pixel_x = 0, pixel_y = 0, time = time)

// For the room below, a shadow overhead; for this person, a label on screen.
/// Shows the signs that this human is up on a loft, making them if needed.
/mob/living/human/proc/loft_cues_show()
	if (!loft_tread || QDELETED(loft_tread))
		loft_tread = new(get_turf(src))
		loft_tread.walker = src
		GLOB.destroyed_event && GLOB.destroyed_event.register(src, loft_tread, /obj/effect/loft_tread/proc/walker_gone)
	if (!loft_label)
		loft_label = new
	if (client)
		client.screen |= loft_label

/// Takes away the signs that this human is up on a loft.
/mob/living/human/proc/loft_cues_clear()
	if (loft_tread)
		var/obj/effect/loft_tread/tread = loft_tread
		loft_tread = null
		if (!QDELETED(tread))
			qdel(tread)
	if (loft_label)
		if (client)
			client.screen -= loft_label
		qdel(loft_label)
		loft_label = null

/// Refreshes sight and line of sight after this human changes storey.
/mob/living/human/proc/loft_refresh_sight()
	update_sight()
	if (looking)
		look_into_distance(src, FALSE)
	if (client && CIV13_GEOMETRIC_LOS_CORE)
		client.los_dirty = TRUE
		client.reconcile_geometric_los()

/// Returns why this human cannot climb stairs S now, or null.
/mob/living/human/proc/loft_climb_refusal(obj/structure/loft_stairs/S)
	if (loft_floor)
		return "You are already up on the loft."
	if (climbed_tree || vehicle_deck)
		return "Get down first."
	if (stat || lying || resting || prone || weakened || stunned || paralysis || buckled || restrained())
		return "You can't climb right now."
	if (!isturf(loc) || get_turf(src) != get_turf(S))
		return "Stand on the stairs to climb them."
	if (!loft_walkable(S.top_turf(), src))
		return loft_at(S.top_turf()) ? "Something blocks the top of the stairs." : "The stairs lead up to nothing."
	return null

/// Climbs this human up stairs S onto the loft. Returns TRUE on success.
/mob/living/human/proc/loft_climb(obj/structure/loft_stairs/S)
	var/why = loft_climb_refusal(S)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	var/obj/structure/loft/L = loft_walkable(S.top_turf(), src)
	stop_pulling()
	if (pulledby)
		pulledby.stop_pulling()
	loft_floor = L
	loft_moved_at = world.time
	if (isnull(loft_old_layer))
		loft_old_layer = layer
	layer = LOFT_WALKER_LAYER
	stop_looking_up(TRUE)
	loft_cues_show()
	// The room below watches them go up the stairs before they pass out of sight.
	spawn (LOFT_STAIRS_GLIDE)
		if (loft_floor)
			invisibility = LOFT_INVISIBILITY
	loft_glide_to(get_turf(L), max(LOFT_STAIRS_GLIDE, movement_delay()))
	loft_refresh_sight()
	to_chat(src, SPAN_NOTICE("You go up to the loft."))
	return TRUE

// Down off the loft to dest (the stairs), or onto this tile when dest is null.
// how: "stairs", "fall" or "moved" (said nothing: moved off by other means).
/// Takes this human off the loft, to dest if given.
/mob/living/human/proc/loft_leave(turf/dest, how = "stairs")
	if (!loft_floor)
		return
	loft_floor = null
	loft_moved_at = world.time
	layer = isnull(loft_old_layer) ? initial(layer) : loft_old_layer
	loft_old_layer = null
	invisibility = initial(invisibility)
	loft_cues_clear()
	if (dest && dest != loc)
		loft_glide_to(dest, max(LOFT_STAIRS_GLIDE, movement_delay()))
	loft_refresh_sight()
	if (how == "fall")
		visible_message(SPAN_DANGER("[src] falls through from the loft above!"), SPAN_DANGER("The floor gives way and you fall to the room below!"))
		adjustBruteLoss(rand(3, 8))
		Weaken(2)
	else if (how == "stairs")
		to_chat(src, SPAN_NOTICE("You go down the stairs."))

// A movement key while on a loft: walk across it, or down the stairs.
/// Moves this human one step in direct across the loft. Returns TRUE if they moved.
/mob/living/human/proc/loft_step(direct)
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	dir = direct
	if (!dest)
		return FALSE
	var/obj/structure/loft_stairs/S = locate() in dest
	if (S && S.top_turf() == here)
		loft_leave(dest)
		return TRUE
	var/obj/structure/loft/L = loft_walkable(dest, src)
	if (L)
		loft_floor = L
		loft_glide_to(dest, max(1, movement_delay()))
		// Heard in the room below as well as up here.
		playsound(dest, "woodfootsteps", 30, TRUE)
		return TRUE
	if (world.time >= loft_warned_at + 20)
		loft_warned_at = world.time
		to_chat(src, SPAN_WARNING(loft_at(dest) ? "Something blocks the way." : "The loft ends here. Take the stairs down."))
	return FALSE

// Once per Life tick while on a loft.
/// Keeps this human's loft state right, dropping them to the room below if the loft went.
/mob/living/human/proc/loft_check()
	if (!loft_floor)
		if (loft_tread || loft_label)
			loft_cues_clear()
		if (invisibility == LOFT_INVISIBILITY)
			invisibility = initial(invisibility)
			layer = isnull(loft_old_layer) ? initial(layer) : loft_old_layer
			loft_old_layer = null
		return
	if (QDELETED(loft_floor) || get_turf(loft_floor) != loc || !isturf(loc))
		// The floor went (fall), or they were moved off it some other way.
		loft_leave(null, QDELETED(loft_floor) ? "fall" : "moved")
		return
	if (invisibility != LOFT_INVISIBILITY && world.time >= loft_moved_at + LOFT_STAIRS_GLIDE)
		invisibility = LOFT_INVISIBILITY
	if (layer != LOFT_WALKER_LAYER)
		layer = LOFT_WALKER_LAYER
	if (see_invisible < LOFT_INVISIBILITY)
		update_sight()
	// A lost shadow or a client that came back gets its signs again.
	if (!loft_tread || QDELETED(loft_tread) || !loft_label || (client && !(loft_label in client.screen)))
		loft_cues_show()
	if (loft_tread.loc != loc)
		loft_tread.follow(loc)

// Walking onto loft stairs the way they climb takes you up, just after the
// step that brought you there finishes. Called from turf/Entered.
/// Climbs H up loft stairs on T when they walk onto them from OL the way they climb.
/proc/loft_stairs_step_on(mob/living/human/H, turf/T, atom/OL)
	if (H.loft_floor || !H.client || H.stat || H.lying || H.buckled || !isturf(OL) || OL.z != T.z || world.time < H.loft_moved_at + LOFT_REPEAT_DELAY)
		return
	var/obj/structure/loft_stairs/S = locate() in T
	if (!S || !(get_dir(OL, T) & S.dir))
		return
	loft_climb_later(H, T, S)

/// Climbs H up loft stairs S after the current step finishes.
/proc/loft_climb_later(mob/living/human/H, turf/T, obj/structure/loft_stairs/S)
	set waitfor = FALSE
	sleep(0)
	if (H && H.loc == T && !QDELETED(S) && !H.loft_floor)
		H.loft_climb(S)

// Things put down on a loft stay up there: hidden from the room below and
// drawn on the loft floor. Picking them up brings them back to normal.
/// Keeps this item up on the loft when user puts it down there.
/obj/item/proc/loft_item_settle(mob/user)
	if (user && user.loft_floor && isturf(loc) && loc == user.loc)
		loft_item = TRUE
		invisibility = LOFT_INVISIBILITY
		layer = LOFT_ITEM_LAYER
	else if (loft_item)
		loft_item_lift()

/// Clears the loft state of this item when it is picked up.
/obj/item/proc/loft_item_lift()
	if (!loft_item)
		return
	loft_item = FALSE
	if (invisibility == LOFT_INVISIBILITY)
		invisibility = initial(invisibility)
	layer = initial(layer)

//////// The middle path: real levels, softer changes ////////

// Real stairs between levels (edge_climbing.dm) still change z, but the camera
// eases in from the way the person came instead of cutting: it starts half a
// tile back along the way they face, and settles.
/// Eases this human's camera after a level change by stairs; up is TRUE going up.
/mob/living/human/proc/level_change_ease(up)
	if (!client || looking || client.pixel_x || client.pixel_y)
		return
	var/h = world.icon_size / 2
	client.pixel_x = (dir & EAST) ? -h : ((dir & WEST) ? h : 0)
	client.pixel_y = (dir & NORTH) ? -h : ((dir & SOUTH) ? h : 0)
	animate(client, pixel_x = 0, pixel_y = 0, time = LOFT_STAIRS_GLIDE, easing = SINE_EASING | EASE_OUT)

//////// Admin demo ////////

// Lays a demo loft north of the admin's mob: stairs on the next tile climbing
// north, a 7 by 4 loft floor beyond them walled on three sides, its south edge
// left open as a gallery over the room. Run it again to take it away.
/client/proc/loft_prototype_demo()
	set category = "Debug"
	set name = "Loft Prototype Demo"
	set desc = "Lays or removes a demo loft (a storey with no z-level) north of you."
	if (!check_rights(R_DEBUG))
		return
	var/turf/origin = get_turf(mob)
	if (!origin)
		return
	var/removed = 0
	for (var/atom/movable/A in range(8, origin))
		if (istype(A, /obj/structure/loft) || istype(A, /obj/structure/loft_stairs) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_tread))
			qdel(A)
			removed++
	if (removed)
		to_chat(src, SPAN_NOTICE("Removed the demo loft ([removed] pieces)."))
		return
	var/obj/structure/loft_stairs/S = new(locate(origin.x, origin.y + 1, origin.z))
	S.dir = NORTH
	for (var/dx = -3 to 3)
		for (var/dy = 2 to 5)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (!T)
				continue
			if (dy == 5 || abs(dx) == 3)
				new /obj/structure/loft/wall(T)
			else
				var/obj/structure/loft/F = new(T)
				// A rail along the open gallery edge, open at the stair head.
				if (dy == 2 && dx)
					F.overlays += image('icons/obj/railing.dmi', "railing0", dir = SOUTH, layer = LOFT_WALKER_LAYER + 0.1)
	// The open room in front of the gallery, darkened as seen from the loft.
	for (var/dx = -3 to 3)
		for (var/dy = -2 to 1)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (T)
				new /obj/effect/loft_shade(T)
	log_admin("[key_name(src)] laid a demo loft at [origin.x],[origin.y],[origin.z].")
	to_chat(src, SPAN_NOTICE("Laid a demo loft: walk north onto the stairs to go up."))

#undef LOFT_INVISIBILITY
#undef LOFT_FLOOR_LAYER
#undef LOFT_WALL_LAYER
#undef LOFT_ITEM_LAYER
#undef LOFT_WALKER_LAYER
#undef LOFT_SHADE_LAYER
#undef LOFT_TREAD_LAYER
#undef LOFT_TREAD_ALPHA
#undef LOFT_TREAD_STEP_ALPHA
#undef LOFT_STAIRS_GLIDE
#undef LOFT_REPEAT_DELAY
