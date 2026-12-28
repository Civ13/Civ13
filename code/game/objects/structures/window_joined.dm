// Joined full-tile windows (Val, 2026-12-13). The older window sprites are
// pictures of a pane seen face-on, standing on the floor, so they never read
// as part of the plan-view walls beside them. These windows are tiles of the
// wall itself: each family copies its wall's join geometry (N=1 S=2 E=4 W=8),
// so a run of wall, window, window, wall draws as one wall with windows in it.
//
// A finished wall of a family can have a window opening cut into it, and an
// empty frame can be filled back in with the wall's material. Either kind can
// take a windowsill on one face; a sill is a shelf that holds items.
//
// Windows come at three heights (window_height). Middle windows are the
// ordinary kind. High windows sit just under the ceiling: they let light and
// sight through, but nobody climbs through them and they take no sill. Low
// windows sit at the floor: an empty one is crawled through, lying down, and
// they take no sill either. Corners, tees and crosses take no window at all.
//
// The family is the wall's base_icon_state, so walls join any window of their
// family through /obj/covers/can_join_with.

/obj/structure/window_frame/joined
	name = "plank window frame"
	desc = "An opening framed in timber through a plank wall. Glaze it with 3 sheets of glass."
	icon = 'icons/obj/windows_joined.dmi'
	icon_state = "woodwall_winframe0"
	layer = 3.01
	health = 60
	flammable = TRUE
	stucco_window = FALSE
	/// The wall family this window belongs to: the wall's base_icon_state.
	var/family = "woodwall"
	/// The wall this opening is filled back into.
	var/wall_type = /obj/covers/wood_wall/adjustable
	/// The window this frame becomes when glazed.
	var/glazed_type = /obj/structure/window/classic/joined
	/// The material that fills the opening or makes a sill.
	var/fill_stack = /obj/item/stack/material/woodplank
	/// The face the windowsill sticks out from, or 0 for none.
	var/sill_dir = 0
	/// "" for a middle window, "high" under the ceiling, "low" at the floor.
	var/window_height = ""

/obj/structure/window_frame/joined/brick
	name = "brick window frame"
	desc = "An opening framed in timber through a brick wall. Glaze it with 3 sheets of glass."
	icon_state = "new_brick_winframe0"
	health = 200
	flammable = FALSE
	family = "new_brick"
	wall_type = /obj/covers/brick_wall
	glazed_type = /obj/structure/window/classic/joined/brick
	fill_stack = /obj/item/weapon/clay/advclaybricks/fired

/obj/structure/window_frame/joined/stonebrick
	name = "stone brick window frame"
	desc = "An opening framed in timber through a stone brick wall. Glaze it with 3 sheets of glass."
	icon_state = "new_stonebrick_winframe0"
	health = 250
	flammable = FALSE
	family = "new_stonebrick"
	wall_type = /obj/covers/stone_wall/brick
	glazed_type = /obj/structure/window/classic/joined/stonebrick
	fill_stack = /obj/item/stack/material/stonebrick

// Built high or low from a recipe.
/obj/structure/window_frame/joined/high
	window_height = "high"

/obj/structure/window_frame/joined/low
	window_height = "low"

/obj/structure/window_frame/joined/stonebrick/high
	window_height = "high"

/obj/structure/window_frame/joined/stonebrick/low
	window_height = "low"

/obj/structure/window/classic/joined
	name = "plank wall window"
	desc = "A glazed window through a plank wall."
	icon = 'icons/obj/windows_joined.dmi'
	icon_state = "woodwall_window0"
	basestate = "woodwall_window"
	layer = 3.01
	var/family = "woodwall"
	/// The frame left behind when the glass breaks or is taken out.
	var/frame_type = /obj/structure/window_frame/joined
	var/fill_stack = /obj/item/stack/material/woodplank
	var/sill_dir = 0
	var/window_height = ""

/obj/structure/window/classic/joined/brick
	name = "brick wall window"
	desc = "A glazed window through a brick wall."
	icon_state = "new_brick_window0"
	basestate = "new_brick_window"
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	flammable = FALSE
	family = "new_brick"
	frame_type = /obj/structure/window_frame/joined/brick
	fill_stack = /obj/item/weapon/clay/advclaybricks/fired

/obj/structure/window/classic/joined/stonebrick
	name = "stone brick wall window"
	desc = "A glazed window through a stone brick wall."
	icon_state = "new_stonebrick_window0"
	basestate = "new_stonebrick_window"
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	flammable = FALSE
	family = "new_stonebrick"
	frame_type = /obj/structure/window_frame/joined/stonebrick
	fill_stack = /obj/item/stack/material/stonebrick

// ---- Shared helpers ------------------------------------------------------

/// The family of a joined window or frame, or null for anything else.
/proc/joined_window_family(atom/A)
	if (istype(A, /obj/structure/window_frame/joined))
		var/obj/structure/window_frame/joined/F = A
		return F.family
	if (istype(A, /obj/structure/window/classic/joined))
		var/obj/structure/window/classic/joined/W = A
		return W.family
	return null

/// The frame type for a wall family, or null when the family has no joined windows.
/proc/joined_window_frame_for(family)
	switch (family)
		if ("woodwall")
			return /obj/structure/window_frame/joined
		if ("new_brick")
			return /obj/structure/window_frame/joined/brick
		if ("new_stonebrick")
			return /obj/structure/window_frame/joined/stonebrick
	return null

/// Whether a joined window of family joins with W: walls of the family and other windows of it.
/proc/joined_window_joins(family, atom/W)
	if (joined_window_family(W) == family)
		return TRUE
	// Upstairs the walls are pieces of the storey (loft_storeys.dm).
	if (istype(W, /obj/structure/loft))
		var/obj/structure/loft/L = W
		return L.blocks
	if (istype(W, /obj/covers))
		var/obj/covers/C = W
		return C.wall && C.adjusts && C.base_icon_state == family
	return FALSE

/// TRUE when a joined window's run goes north-south (so its faces are east and west).
/proc/joined_window_runs_north_south(atom/A)
	var/junction = 0
	for (var/checkdir in cardinal)
		var/turf/T = get_step(A, checkdir)
		if (!T)
			continue
		for (var/atom/CV in storey_contents(T, A))
			if (A.can_join_with(CV))
				junction |= checkdir
				break
	return !(junction & (EAST|WEST)) && (junction & (NORTH|SOUTH))

/// TRUE when A joins both a north or south neighbour and an east or west one: a corner, tee or cross.
/// Corner tiles draw as plain wall and take no window.
/proc/joined_window_at_corner(atom/A)
	var/junction = 0
	for (var/checkdir in cardinal)
		var/turf/T = get_step(A, checkdir)
		if (!T)
			continue
		for (var/atom/CV in storey_contents(T, A))
			if (A.can_join_with(CV))
				junction |= checkdir
				break
	return (junction & (NORTH|SOUTH)) && (junction & (EAST|WEST))

/// The face of a window that user stands on, for a sill: north or south on an
/// east-west run, east or west on a north-south run. 0 when user is in line with the run.
/proc/joined_window_face_towards(atom/A, mob/user)
	var/turf/here = get_turf(A)
	var/turf/there = get_turf(user)
	if (!here || !there)
		return 0
	if (joined_window_runs_north_south(A))
		if (there.x > here.x)
			return EAST
		if (there.x < here.x)
			return WEST
		return 0
	if (there.y > here.y)
		return NORTH
	if (there.y < here.y)
		return SOUTH
	return 0

/// Draws the sill overlay of family on A for face sill_dir.
/proc/joined_window_draw_sill(atom/A, family, sill_dir)
	A.overlays.Cut()
	if (sill_dir)
		var/image/I = image('icons/obj/windows_joined.dmi', "[family]_sill[sill_dir]")
		if (sill_dir == NORTH)
			I.pixel_y = 4
		A.overlays += I

/// The icon state prefix for kind ("winframe" or "window") of family at window_height.
/proc/joined_window_state(family, kind, window_height)
	return window_height ? "[family]_[kind]_[window_height]" : "[family]_[kind]"

/// The heights a window can be cut or built at, as menu labels to window_height values.
/proc/joined_window_heights()
	return list("Middle window" = "", "High window, under the ceiling" = "high", "Low window, at the floor" = "low")

/// Gives A its height's name, such as "high brick window frame".
/proc/joined_window_name(atom/A, window_height)
	A.name = window_height ? "[window_height] [initial(A.name)]" : initial(A.name)

/// Rejoins every joined-window neighbour of site to the walls and windows still there.
/proc/joined_window_refresh_around(turf/site)
	if (!site)
		return
	for (var/obj/structure/simple_door/D in site) // any storey: each window door redraws itself
		D.window_door_restyle()
	for (var/checkdir in cardinal)
		var/turf/T = get_step(site, checkdir)
		if (!T)
			continue
		for (var/atom/movable/part in T) // any storey: each wall and window redraws itself
			if (QDELETED(part))
				continue
			if (joined_window_family(part) || (istype(part, /obj/covers) && part:wall))
				part.check_relatives(1, 0)

/// Tells user what a high or low window means.
/proc/joined_window_height_note(mob/user, window_height)
	if (window_height == "high")
		to_chat(user, SPAN_NOTICE("It sits high under the ceiling, out of reach."))
	else if (window_height == "low")
		to_chat(user, SPAN_NOTICE("It sits low at the floor. You would have to crawl to get through an empty one."))

/// The display name of a fill material, for messages.
/proc/joined_window_fill_name(path)
	var/atom/A = path
	return initial(A.name)

/// Uses count pieces of a stack or loose pile held by user. Returns TRUE when paid.
/proc/joined_window_pay(obj/item/W, mob/user, count = 1)
	if (QDELETED(W) || W.loc != user)
		return FALSE
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		return S.use(count)
	if (W.loose_pile_max)
		if (W.amount < count)
			return FALSE
	return W.loose_pile_use(count) >= count

/// How many pieces W holds, for stacks and loose piles.
/proc/joined_window_pieces(obj/item/W)
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		return S.amount
	if (W.loose_pile_max)
		return W.amount
	return 1

/// Takes one piece of material for a sill on the face of A that user stands on,
/// after a short wait. Returns that face, or 0. It does not set the sill: the
/// caller applies the face with set_sill().
/proc/joined_window_fit_sill(atom/A, obj/item/material, mob/user)
	var/face = joined_window_face_towards(A, user)
	if (!face)
		to_chat(user, SPAN_WARNING("Stand in front of the window, on the side the sill should go."))
		return 0
	to_chat(user, SPAN_NOTICE("You start fitting a windowsill..."))
	if (!do_after(user, 30, A) || QDELETED(A))
		return 0
	if (A:sill_dir)
		to_chat(user, SPAN_WARNING("\The [A] already has a windowsill."))
		return 0
	if (!joined_window_pay(material, user, 1))
		return 0
	to_chat(user, SPAN_NOTICE("You fit a windowsill to \the [A]."))
	return face

/// Puts the item user holds on the sill of A. Returns TRUE when placed.
/proc/joined_window_place_on_sill(atom/A, sill_dir, obj/item/I, mob/living/user)
	if (!sill_dir || !istype(I) || istype(I, /obj/item/weapon/grab) || user.a_intent != I_HELP)
		return FALSE
	if (!user.drop_item(get_turf(A)))
		return FALSE
	if (I.loc != get_turf(A))
		return TRUE
	I.layer = A.layer + 0.01
	I.pixel_x = rand(-6, 6)
	I.pixel_y = rand(-3, 3)
	switch (sill_dir)
		if (NORTH)
			I.pixel_y = 10
		if (SOUTH)
			I.pixel_y = -10
		if (EAST)
			I.pixel_x = 10
			I.pixel_y = rand(-6, 6)
		if (WEST)
			I.pixel_x = -10
			I.pixel_y = rand(-6, 6)
	user.visible_message(SPAN_NOTICE("[user] puts \the [I] on the windowsill."), SPAN_NOTICE("You put \the [I] on the windowsill."))
	return TRUE

// ---- Frames --------------------------------------------------------------

/obj/structure/window_frame/joined/New(loc, new_height = null)
	if (!isnull(new_height))
		window_height = new_height
	joined_window_name(src, window_height)
	..()
	check_relatives(1, 1)
	joined_window_draw_sill(src, family, sill_dir)

/obj/structure/window_frame/joined/Destroy()
	var/turf/site = get_turf(src)
	. = ..()
	joined_window_refresh_around(site)

/obj/structure/window_frame/joined/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, TRUE, joined_window_state(family, "winframe", window_height), update_self, update_others)
	joined_window_restyle_fittings(src)

/obj/structure/window_frame/joined/can_join_with(var/atom/W)
	return joined_window_joins(family, W)

/// Sets the sill face and redraws it.
/obj/structure/window_frame/joined/proc/set_sill(face)
	sill_dir = face
	joined_window_draw_sill(src, family, sill_dir)

/// Builds this frame's glazed window on its tile, keeping the height and sill, and
/// returns it. The frame stays: the caller deletes it.
/obj/structure/window_frame/joined/proc/glaze()
	var/obj/structure/window/classic/joined/W = new glazed_type(get_turf(src), window_height)
	W.set_sill(sill_dir)
	return W

/obj/structure/window_frame/joined/examine(mob/user)
	. = ..()
	joined_window_height_note(user, window_height)
	if (sill_dir)
		to_chat(user, SPAN_NOTICE("It has a windowsill you can put things on."))
	else if (window_height)
		to_chat(user, SPAN_NOTICE("You could fill the opening in with one [joined_window_fill_name(fill_stack)]."))
	else
		to_chat(user, SPAN_NOTICE("You could fit a windowsill with one [joined_window_fill_name(fill_stack)], or fill the opening in with it."))

// A high opening is out of reach, and a low one is crawled through lying down.
/obj/structure/window_frame/joined/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (window_height == "high" && ismob(mover))
		return FALSE
	if (window_height == "low" && ismob(mover))
		var/mob/M = mover
		if (!(M.lying || M.resting || M.prone))
			return FALSE
	return ..()

/obj/structure/window_frame/joined/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, fill_stack))
		var/list/options = list("Fill in the opening", "Cancel")
		if (!sill_dir && !window_height)
			options.Insert(2, "Fit a windowsill")
		var/choice = WWinput(user, "What do you want to do with the window opening?", "Window", "Cancel", options)
		if (QDELETED(src) || !within_reach(src, user))
			return
		if (choice == "Fill in the opening")
			fill_in(W, user)
		else if (choice == "Fit a windowsill" && !sill_dir && !window_height)
			var/face = joined_window_fit_sill(src, W, user)
			if (face)
				set_sill(face)
		return
	if (istype(W, /obj/item/stack/material/glass))
		glaze_with(W, user)
		return
	if (sill_dir && !is_tool(W, TOOL_HAMMER) && !is_tool(W, TOOL_CROWBAR) && joined_window_face_towards(src, user) == sill_dir && joined_window_place_on_sill(src, sill_dir, W, user))
		return
	..()

/// Glazes the frame with 3 sheets of glass held by user, keeping its family, height and sill.
/obj/structure/window_frame/joined/proc/glaze_with(obj/item/stack/material/glass/S, mob/user)
	if (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, loc, src))
		to_chat(user, SPAN_WARNING("The frame already holds a casement. Take it down before fitting a fixed pane."))
		return
	if (S.amount < 3)
		to_chat(user, SPAN_WARNING("You need at least 3 sheets of glass."))
		return
	visible_message(SPAN_NOTICE("[user] starts to add glass to the window frame..."))
	if (!do_after(user, 50, src))
		return
	if (QDELETED(src) || QDELETED(S) || S.loc != user)
		return
	if ((storey_locate(/obj/structure/window, loc, src)) || (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, loc, src)))
		to_chat(user, SPAN_WARNING("The frame is no longer empty. You keep the glass."))
		return
	if (!S.use(3))
		return
	glaze()
	visible_message(SPAN_NOTICE("[user] adds glass to the window frame."))
	qdel(src)

/// Fills the opening back into a wall of its family with one piece of material.
/obj/structure/window_frame/joined/proc/fill_in(obj/item/W, mob/user)
	for (var/obj/structure/simple_door/D in storey_contents(loc, src))
		if (D.is_window_door())
			to_chat(user, SPAN_WARNING("Take \the [D] down before filling in the opening."))
			return
	to_chat(user, SPAN_NOTICE("You start filling in the window opening..."))
	if (!do_after(user, 50, src) || QDELETED(src))
		return
	for (var/obj/structure/simple_door/D in storey_contents(loc, src))
		if (D.is_window_door())
			to_chat(user, SPAN_WARNING("Take \the [D] down before filling in the opening."))
			return
	if (!joined_window_pay(W, user, 1))
		to_chat(user, SPAN_WARNING("You need one [joined_window_fill_name(fill_stack)]."))
		return
	var/turf/site = get_turf(src)
	if (sill_dir)
		new fill_stack(site)
	new wall_type(site)
	to_chat(user, SPAN_NOTICE("You fill the opening in, closing up the wall."))
	qdel(src)

// ---- Glazed windows --------------------------------------------------------

/obj/structure/window/classic/joined/New(loc, new_height = null)
	if (!isnull(new_height))
		window_height = new_height
	basestate = joined_window_state(family, "window", window_height)
	joined_window_name(src, window_height)
	..()
	check_relatives(1, 1)

/obj/structure/window/classic/joined/Destroy()
	var/turf/site = get_turf(src)
	. = ..()
	joined_window_refresh_around(site)

/obj/structure/window/classic/joined/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, TRUE, basestate, update_self, update_others)
	joined_window_restyle_fittings(src)

/obj/structure/window/classic/joined/can_join_with(var/atom/W)
	return joined_window_joins(family, W)

/obj/structure/window/classic/joined/updateSilicate()
	joined_window_draw_sill(src, family, sill_dir)

/obj/structure/window/classic/joined/proc/set_sill(face)
	sill_dir = face
	joined_window_draw_sill(src, family, sill_dir)

/obj/structure/window/classic/joined/examine(mob/user)
	. = ..()
	joined_window_height_note(user, window_height)
	if (sill_dir)
		to_chat(user, SPAN_NOTICE("It has a windowsill you can put things on."))
	else if (window_height)
		to_chat(user, SPAN_NOTICE("A crowbar takes the glass out."))
	else
		to_chat(user, SPAN_NOTICE("You could fit a windowsill with one [joined_window_fill_name(fill_stack)]. A crowbar takes the glass out."))

/obj/structure/window/classic/joined/shatter(var/display_message = TRUE)
	var/turf/site = get_turf(src)
	var/keep_sill = sill_dir
	var/frame = frame_type
	glassed = FALSE // the frame below replaces the generic one
	..(display_message)
	if (site)
		var/obj/structure/window_frame/joined/F = new frame(site, window_height)
		F.set_sill(keep_sill)
		leave_behind(F)

/obj/structure/window/classic/joined/attackby(obj/item/W as obj, mob/user as mob)
	if (is_tool(W, TOOL_CROWBAR))
		to_chat(user, SPAN_NOTICE("You start prising the glass out of \the [src]..."))
		playsound(loc, 'sound/items/Crowbar.ogg', 75, TRUE)
		if (!do_after(user, 40, src) || QDELETED(src))
			return
		var/turf/site = get_turf(src)
		var/obj/item/stack/material/glass/G = new /obj/item/stack/material/glass(site)
		G.amount = 3
		var/obj/structure/window_frame/joined/F = new frame_type(site, window_height)
		F.set_sill(sill_dir)
		to_chat(user, SPAN_NOTICE("You take the glass out, leaving an empty frame."))
		glassed = FALSE
		qdel(src)
		return
	if (istype(W, fill_stack) && !sill_dir && !window_height)
		var/face = joined_window_fit_sill(src, W, user)
		if (face && !QDELETED(src))
			set_sill(face)
		return
	if (sill_dir && !(W.flags & NOBLUDGEON) && joined_window_face_towards(src, user) == sill_dir && joined_window_place_on_sill(src, sill_dir, W, user))
		return
	..()

// ---- Cutting a window into a wall -------------------------------------------

/// Cuts a window opening into wall C for user. Wood takes a hatchet or knife;
/// brick and stone take a chisel or pickaxe. One piece of material comes out.
/proc/joined_window_cut(obj/covers/C, mob/living/user)
	if (!istype(user) || user.incapacitated() || !C.wall || !C.adjusts || !within_reach(C, user))
		return
	var/frame_type = joined_window_frame_for(C.base_icon_state)
	if (!frame_type)
		return
	var/obj/item/tool = user.get_active_hand()
	var/wooden = (C.base_icon_state == "woodwall")
	if (wooden ? !(is_tool(tool, TOOL_HATCHET) || is_tool(tool, TOOL_KNIFE)) : !(is_tool(tool, TOOL_CHISEL) || is_tool(tool, TOOL_PICKAXE)))
		to_chat(user, SPAN_WARNING(wooden ? "You need a hatchet or a knife in your hand to cut a window into the planks." : "You need a chisel or a pickaxe in your hand to cut a window into the wall."))
		return
	if (joined_window_at_corner(C))
		to_chat(user, SPAN_WARNING("Corners take no windows. Cut it into a straight run of wall."))
		return
	for (var/obj/O in storey_contents(get_turf(C), C))
		if (O != C && (istype(O, /obj/structure/window) || istype(O, /obj/structure/window_frame) || istype(O, /obj/structure/simple_door)))
			to_chat(user, SPAN_WARNING("Something already fills that part of the wall."))
			return
	var/list/heights = joined_window_heights()
	var/pick = WWinput(user, "How high should the window be?", "Cut Window Opening", "Middle window", heights + "Cancel")
	if (!(pick in heights) || QDELETED(C) || user.get_active_hand() != tool || !within_reach(C, user))
		return
	user.visible_message(SPAN_NOTICE("[user] starts cutting a window into \the [C]."), SPAN_NOTICE("You start cutting a window into \the [C]..."))
	if (!do_after(user, 80, C) || QDELETED(C) || user.get_active_hand() != tool)
		return
	if (joined_window_at_corner(C))
		to_chat(user, SPAN_WARNING("The wall has become a corner. Corners take no windows."))
		return
	var/turf/site = get_turf(C)
	var/obj/structure/window_frame/joined/F = new frame_type(site, heights[pick])
	new F.fill_stack(site)
	user.visible_message(SPAN_NOTICE("[user] cuts a window opening into the wall."), SPAN_NOTICE("You cut a window opening into the wall."))
	qdel(C)

/obj/covers/brick_wall/verb/cut_window_opening()
	set name = "Cut Window Opening"
	set category = null
	set src in oview(1)
	joined_window_cut(src, usr)

/obj/covers/stone_wall/brick/verb/cut_window_opening()
	set name = "Cut Window Opening"
	set category = null
	set src in oview(1)
	joined_window_cut(src, usr)

/obj/covers/wood_wall/adjustable/verb/cut_window_opening()
	set name = "Cut Window Opening"
	set category = null
	set src in oview(1)
	joined_window_cut(src, usr)

// ---- Casements and shutters ----------------------------------------------
// A casement or shutters standing in a joined window take the art drawn for
// its opening (icons/obj/doors/window_fittings_joined.dmi): one state per
// kind, height and join mask, with the fitting's inside face as its dir.

/// The joined window frame or glazed window on T on who's storey, or null.
/proc/joined_window_on(turf/T, atom/who)
	if (!T)
		return null
	for (var/obj/structure/window_frame/joined/F in storey_contents(T, who))
		if (!QDELETED(F))
			return F
	for (var/obj/structure/window/classic/joined/G in storey_contents(T, who))
		if (!QDELETED(G))
			return G
	return null

/// The join mask at the end of A's icon state.
/proc/joined_window_mask(atom/A)
	var/s = "[A.icon_state]"
	var/i = length(s)
	while (i > 0)
		var/c = text2ascii(s, i)
		if (c < 48 || c > 57)
			break
		i--
	return text2num(copytext(s, i + 1)) || 0

/// Redraws the window fittings on A's tile after A's join mask changed.
/proc/joined_window_restyle_fittings(atom/A)
	var/turf/T = get_turf(A)
	if (!T)
		return
	for (var/obj/structure/simple_door/D in storey_contents(T, A))
		D.window_door_restyle()

/// Why user can't climb through the casement C in a joined window, or null if they can.
/proc/joined_window_climb_refusal(obj/structure/simple_door/C, mob/living/user)
	var/atom/W = joined_window_on(get_turf(C), C)
	if (!W)
		return null
	var/window_height = W:window_height
	if (window_height == "high")
		return "The window is too high up to climb through."
	if (window_height == "low" && !(user.lying || user.resting || user.prone))
		return "The window is down at the floor. Lie down to crawl through it."
	return null

/// Picks the art for this window fitting from the window it stands in. Doors that are not window fittings are left alone.
/obj/structure/simple_door/proc/window_door_restyle()
	if (!is_window_door())
		return
	var/kind = initial(icon_state)
	var/atom/W = joined_window_on(get_turf(src), src)
	var/mask = W ? joined_window_mask(W) : 0
	if (W && !((mask & (NORTH|SOUTH)) && (mask & (EAST|WEST))))
		var/window_height = W:window_height
		icon = 'icons/obj/doors/window_fittings_joined.dmi'
		basic_icon = "[kind][window_height ? "_[window_height]" : ""][mask]"
		var/face = inner_dir
		if (!(face in cardinal))
			face = joined_window_runs_north_south(W) ? EAST : SOUTH
		set_dir(face)
	else
		icon = initial(icon)
		basic_icon = kind
	update_icon()
