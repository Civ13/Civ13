// What each viewer sees of the storeys that are not their own.
//
// Every storey is drawn at an invisibility of its own (storey_hide_level), and
// someone on a storey sees up to that level, so they also see every storey
// drawn at a lower level and everything on the ground (invisibility 0). The
// floor of their storey covers much of it, but anything drawn over that floor,
// and everything for clicks and the right-click menu, still came through:
// ground things showed in cellars and in the rock, the menu listed every
// floor, and clicks in the rock landed on things on the land above.
//
// So each viewer gets an empty override image (loft_sight_blank: draws
// nothing, takes no clicks, leaves the right-click menu) on everything they
// should not see from where they are (storey_view_hidden):
// - anything drawn on another storey;
// - from a cellar or the rock (earth-bound storeys), everything on the ground,
//   except what a cellar window looks out on (storey_cellar_windows.dm);
// - from a storey above the ground, on each tile everything but the highest
//   storey at or under theirs with a floor there (storey_view_top): a lower
//   roof past the edge of their floor stays in sight, and the ground only
//   where no storey covers it;
// - the room's faint pictures of a loft and of its people (loft ghosts and
//   figures), from any storey but the ground.
// Stairs belong to both their ends, and what hangs in the open over a hall
// (seen_from_below()) shows from every storey under it.
//
// Humans have this done in loft_under_sight_update (loft_storeys.dm). Ghosts
// see every level up to 60, so every storey at once: they watch one storey,
// the storey of whoever they follow or observe, or the one they pick with the
// Storey Up and Storey Down verbs (the ground by default).

/// Returns, as an assoc list (thing = TRUE), what someone watching view_storey around centre should not see. earth_bound: they are down in a cellar or the rock. see_level: the highest invisibility they see. viewer is never in it.
/proc/storey_view_hidden(mob/viewer, turf/centre, view_storey, earth_bound, radius, see_level)
	. = list()
	if (!centre)
		return
	// A cellar window shows the ground outside it.
	var/list/through = null
	if (earth_bound && view_storey < 0 && !rock_storey(view_storey))
		through = cellar_window_seen_turfs(centre, view_storey, radius, radius)
	var/list/covered = view_storey > 0 ? list() : null
	var/view_level = view_storey ? storey_hide_level(view_storey) : 0
	for (var/atom/movable/A in range(radius, centre))
		if (A == viewer || A.invisibility > see_level || !(isobj(A) || ismob(A)))
			continue
		// The room's pictures of a loft and of the people on it.
		if (istype(A, /obj/effect/loft_ghost) || istype(A, /obj/effect/loft_tread))
			if (view_storey)
				.[A] = TRUE
			continue
		// Drawn on the viewer's own storey: always in sight, skip per-tile cover lookup.
		if (view_level && A.invisibility == view_level)
			continue
		// From above the ground, each tile shows the highest storey at or under
		// the viewer's own that has a floor there: a lower roof past the edge
		// of their own floor, with what stands on it, and the ground only where
		// no storey covers it.
		var/top = view_storey
		if (view_storey > 0 && isturf(A.loc))
			if (isnull(covered[A.loc]))
				covered[A.loc] = storey_view_top(A.loc, view_storey)
			top = covered[A.loc]
		// Stairs are in sight from either end.
		if (istype(A, /obj/structure/loft_stairs))
			var/obj/structure/loft_stairs/S = A
			if (S.storey == view_storey || S.from_storey == view_storey || S.storey_fitting == view_storey)
				continue
			if (top != view_storey && (S.storey == top || S.from_storey == top || S.storey_fitting == top))
				continue
		var/level = storey_from_hide_level(A.invisibility)
		// Hung in the open: in sight from every storey below, and like the rest of its storey from above.
		if (!level && isobj(A))
			var/obj/O = A
			if (O.storey_fitting > 0 && O.seen_from_below())
				if (!earth_bound && O.storey_fitting > view_storey)
					continue
				level = O.storey_fitting
		if (level)
			if (level != view_storey && level != top)
				.[A] = TRUE
			continue
		// Drawn with the ground.
		if (!view_storey || !isturf(A.loc))
			continue
		// Someone just gone up or down, not yet drawn at their storey's level.
		if (ismob(A))
			var/ms = civ_storey_fast(A)
			if (ms == view_storey || (view_storey > 0 && ms == top))
				continue
		var/turf/T = A.loc
		if (earth_bound)
			if (!through || !through[T])
				.[A] = TRUE
			continue
		if (view_storey > 0 && top > 0)
			.[A] = TRUE

/// Returns the highest storey from 1 up to view_storey with a floor on T, or 0 when none covers it. A floor with a murder hole cut through it on T does not cover it.
/proc/storey_view_top(turf/T, view_storey)
	. = 0
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey > . && L.storey <= view_storey && !storey_murder_hole_at(T, L.storey))
			. = L.storey

/// Brings the blanks in blanks (thing = image) on client C in line with hidden (thing = TRUE). Returns the list to keep, or null when empty.
/proc/storey_sight_blanks_apply(client/C, list/blanks, list/hidden)
	if (!C)
		return blanks
	if (!blanks)
		blanks = list()
	// The light a hidden lamp throws hangs in its vis_contents, which a blank does not hide.
	var/list/lights = null
	for (var/obj/structure/S in hidden)
		var/list/beam = S.view_beam()
		if (beam)
			LAZYADD(lights, beam[1])
	if (lights)
		for (var/obj/light as anything in lights)
			hidden[light] = TRUE
	// Things, and the tiles under a dived submarine (naval/hull_sea_storeys.dm).
	var/list/gone = null
	var/list/fresh = null
	for (var/atom/A as anything in blanks)
		if (!A || QDELETED(A) || !hidden[A])
			var/image/old_blank = blanks[A]
			if (old_blank)
				LAZYADD(gone, old_blank)
			blanks -= A
	for (var/atom/A as anything in hidden)
		if (!A || QDELETED(A) || blanks[A])
			continue
		var/image/blank = loft_sight_blank(A)
		blanks[A] = blank
		LAZYADD(fresh, blank)
	if (gone)
		C.images -= gone
	if (fresh)
		C.images += fresh
	return blanks.len ? blanks : null

/// Shows A, which has just come to another storey, to everyone who watches that storey and had it hidden from them. They look for such things themselves only now and then, and it would walk about unseen until then.
/proc/storey_sight_arrived(atom/movable/A)
	if (!A)
		return
	var/a_storey = storey_of(A)
	var/mob/M = ismob(A) ? A : null
	var/mob/living/L = isliving(A) ? A : null
	for (var/client/C as anything in clients)
		if (C.free_view?.hall_top) // from the floor of a hall a tilted view shows some storeys and hides others
			C.free_view.hall_passed(A)
			continue
		if (ishuman(C.mob))
			var/mob/living/human/H = C.mob
			if (!H.loft_under_blanks || !H.loft_under_blanks[A])
				continue
			if (sea_dived_hidden(H) ? sea_dived_rel_storey(A) != sea_dived_rel_storey(H) : a_storey != H.loft_under_seen)
				continue
			C.images -= H.loft_under_blanks[A]
			H.loft_under_blanks -= A
			if (M && M.creature_depth_hidden)
				C.creature_depth_refresh() // it is drawn by a picture of it, which they were not given
			if (L && C.free_view)
				C.free_view.person_back(L)
		else if (isobserver(C.mob))
			var/mob/observer/ghost/G = C.mob
			if (!G.storey_view_blanks || !G.storey_view_blanks[A])
				continue
			if (a_storey != G.ghost_watched_storey())
				continue
			C.images -= G.storey_view_blanks[A]
			G.storey_view_blanks -= A
			if (M && M.creature_depth_hidden)
				C.creature_depth_refresh()
			if (L && C.free_view)
				C.free_view.person_back(L)

//////// Ladders on the one tile ////////

// A ladder between two storeys of one tile (a ladder laid where the old upper
// levels had one, a shaft ladder down to an old cave level) stands on the
// storey it starts from, at the layer of a ladder on the ground: from the far
// end it lies under the very floor the climber stands on, so it could be
// neither seen nor clicked and the only way back was the HUD's up and down
// buttons. Each viewer on its far end gets a picture of it over their floor;
// clicking the picture clicks the ladder (loft_stairs attack_hand).
#define STOREY_LADDER_SHOWN_LAYER 9.25

/// Returns the ladders within radius of centre that lead onto view_storey on their own tile, drawn under that storey's floor.
/proc/storey_view_far_ladders(turf/centre, view_storey, radius)
	. = list()
	if (!centre || !view_storey)
		return
	for (var/obj/structure/loft_stairs/S in range(radius, centre))
		if (QDELETED(S) || !isturf(S.loc) || S.storey_fitting == view_storey)
			continue
		if (S.storey != view_storey && S.from_storey != view_storey)
			continue
		if (S.top_turf() == S.loc)
			. += S

/// Brings the ladder pictures in shown (ladder = image) on client C in line with ladders. Returns the list to keep, or null when empty.
/proc/storey_ladder_images_apply(client/C, list/shown, list/ladders)
	if (!C)
		return shown
	if (!shown)
		shown = list()
	var/list/gone = null
	var/list/fresh = null
	for (var/obj/structure/loft_stairs/S as anything in shown)
		if (!S || QDELETED(S) || !(S in ladders))
			var/image/old_i = shown[S]
			if (old_i)
				LAZYADD(gone, old_i)
			shown -= S
	for (var/obj/structure/loft_stairs/S as anything in ladders)
		if (shown[S])
			continue
		var/image/I = image(S.icon, S, S.icon_state, STOREY_LADDER_SHOWN_LAYER, S.dir)
		I.plane = GAME_PLANE
		shown[S] = I
		LAZYADD(fresh, I)
	if (gone)
		C.images -= gone
	if (fresh)
		C.images += fresh
	return shown.len ? shown : null

/mob/living/human/var/tmp/list/storey_ladder_images = null

/// Takes this human's pictures of ladders on the one tile off their client.
/mob/living/human/proc/storey_ladder_images_clear()
	if (storey_ladder_images && client)
		var/list/gone = list()
		for (var/obj/structure/loft_stairs/S as anything in storey_ladder_images)
			var/image/I = storey_ladder_images[S]
			if (I)
				gone += I
		if (gone.len)
			client.images -= gone
	storey_ladder_images = null

#undef STOREY_LADDER_SHOWN_LAYER

//////// Ghosts ////////

/mob/observer/ghost/var/tmp/list/storey_view_blanks = null
/mob/observer/ghost/var/tmp/client/storey_view_client = null
/mob/observer/ghost/var/tmp/storey_view_key = null
/mob/observer/ghost/var/tmp/storey_view_keyed_at = 0
// The storey this ghost watches when it follows nobody (Storey Up, Storey Down).
/mob/observer/ghost/var/tmp/storey_view_picked = 0
// The level its sight was raised to for the storey it watches, or 0.
/mob/observer/ghost/var/tmp/storey_see_raised = 0
// Standing still, new things are picked up this often.
#define GHOST_STOREY_SIGHT_REFRESH 20

/// Returns the storey this ghost watches: the storey of whoever it follows or observes, or the one it picked.
/mob/observer/ghost/proc/ghost_watched_storey()
	var/atom/movable/watched = null
	if (client && ismob(client.eye) && client.eye != src)
		watched = client.eye
	else if (ismob(following))
		watched = following
	if (watched)
		return storey_of(watched)
	return storey_view_picked

// A ghost seeing as the living do (Toggle Darkness, Toggle Aghost Sight) sees no
// further than they would: up to the storey it watches, as someone standing there.
/// Raises what this ghost sees to the storey it watches, and lowers it again on the ground.
/mob/observer/ghost/proc/ghost_storey_see_level()
	if (client && client.admin_player_view) // the player's own level (admin_spectate.dm)
		return
	if (see_invisible != SEE_INVISIBLE_LIVING && !(storey_see_raised && see_invisible == storey_see_raised))
		storey_see_raised = 0
		return
	var/level = storey_hide_level(ghost_watched_storey())
	see_invisible = max(SEE_INVISIBLE_LIVING, level)
	storey_see_raised = level

/// Hides from this ghost every storey but the one it watches (storey_view_hidden).
/mob/observer/ghost/proc/ghost_storey_sight_update(force = FALSE)
	ghost_storey_see_level()
	if (!client || client.admin_player_view || (!length(loft_pieces) && !storey_view_picked))
		ghost_storey_sight_clear()
		return
	if (storey_view_client && storey_view_client != client)
		ghost_storey_sight_clear()
	storey_view_client = client
	var/atom/eye = client.eye || src
	var/turf/centre = get_turf(eye)
	if (!centre)
		ghost_storey_sight_clear()
		return
	var/storey = ghost_watched_storey()
	var/earth_bound = FALSE
	if (ismob(eye) && eye != src)
		var/mob/M = eye
		earth_bound = M.loft_floor && !QDELETED(M.loft_floor) && M.loft_floor.earth_bound
	else if (ismob(following))
		var/mob/M = following
		earth_bound = M.loft_floor && !QDELETED(M.loft_floor) && M.loft_floor.earth_bound
	else
		earth_bound = storey < 0
	var/list/size = getviewsize(client.view)
	var/key = "[centre.x],[centre.y],[centre.z],[storey],[earth_bound],[size[1]]x[size[2]],[see_invisible]"
	if (!force && key == storey_view_key && world.time < storey_view_keyed_at + GHOST_STOREY_SIGHT_REFRESH)
		return
	storey_view_key = key
	storey_view_keyed_at = world.time
	var/list/hidden = storey_view_hidden(src, centre, storey, earth_bound, max(round(size[1] / 2), round(size[2] / 2)) + 1, see_invisible)
	storey_view_blanks = storey_sight_blanks_apply(client, storey_view_blanks, hidden)

/// Shows this ghost every storey again.
/mob/observer/ghost/proc/ghost_storey_sight_clear()
	storey_view_key = null
	var/client/C = storey_view_client || client
	storey_view_client = null
	if (!storey_view_blanks)
		return
	if (C)
		var/list/gone = list()
		for (var/atom/A as anything in storey_view_blanks)
			var/image/I = storey_view_blanks[A]
			if (I)
				gone += I
		if (gone.len)
			C.images -= gone
	storey_view_blanks = null

/// Moves the storey this ghost watches one up (way 1) or down (way -1).
/mob/observer/ghost/proc/ghost_storey_step(way)
	var/picked = storey_view_picked + way
	if (picked && !storey_hide_level(picked))
		to_chat(src, SPAN_WARNING("There is no storey [way > 0 ? "higher" : "deeper"] than that."))
		return
	// Following someone shows their storey: let go to look elsewhere.
	if (ismob(following))
		stop_following()
	if (client && ismob(client.eye) && client.eye != src)
		client.eye = src
		client.perspective = MOB_PERSPECTIVE
		client.adminobs = FALSE
	storey_view_picked = picked
	ghost_storey_sight_update(TRUE)
	var/count = abs(picked)
	to_chat(src, SPAN_NOTICE(picked ? "You now watch [count] storey[count == 1 ? "" : "s"] [picked > 0 ? "above" : "below"] the ground." : "You now watch the ground."))

/mob/observer/ghost/verb/storey_up()
	set name = "Storey Up"
	set category = "Ghost"
	set desc = "Watch the storey above the one you see now."
	ghost_storey_step(1)

/mob/observer/ghost/verb/storey_down()
	set name = "Storey Down"
	set category = "Ghost"
	set desc = "Watch the storey below the one you see now."
	ghost_storey_step(-1)

// Up and down for observers: the HUD arrows, the go up/go down keys and the
// Move Upwards/Downwards verbs all come here. A storey above or below that has
// floors nearby is the next step; past the last storey the ghost changes level.
/// Returns TRUE when a loft piece of storey lies within view of this ghost.
/mob/observer/ghost/proc/ghost_storey_near(storey)
	if (!storey || !length(loft_pieces))
		return FALSE
	var/turf/here = get_turf(src)
	if (!here)
		return FALSE
	for (var/obj/structure/loft/L in range(world.view, here))
		if (L.storey == storey)
			return TRUE
	return FALSE

/// Moves this ghost one storey, or one level when no storey lies that way, in direction (UP or DOWN). TRUE when it moved.
/mob/observer/ghost/proc/ghost_updown(direction)
	var/way = direction == UP ? 1 : -1
	var/next = storey_view_picked + way
	// Back towards the ground always works; away from it only onto real floors.
	if (storey_view_picked && (next == 0 || (storey_view_picked > 0) != (way > 0)))
		ghost_storey_step(way)
		return TRUE
	if (storey_hide_level(next) && ghost_storey_near(next))
		ghost_storey_step(way)
		return TRUE
	if (!ghost_level_step(way)) // movement.dm
		to_chat(src, SPAN_WARNING(direction == UP ? "There is nothing above to watch." : "There is nothing below to watch."))
		return FALSE
	storey_view_picked = 0
	ghost_storey_sight_update(TRUE)
	return TRUE

/// Hidden verb for the go up key.
/mob/observer/ghost/verb/go_up_key()
	set name = "go-up"
	set hidden = TRUE
	ghost_updown(UP)

/// Hidden verb for the go down key.
/mob/observer/ghost/verb/go_down_key()
	set name = "go-down"
	set hidden = TRUE
	ghost_updown(DOWN)

/mob/observer/ghost/var/tmp/list/ghost_updown_buttons = null

// The same arrows as the living HUD's, at the right edge. Spirits haunt the
// living and drift no other way, so they get none.
/// Shows the up and down arrows to an observer that roams freely, and removes them otherwise.
/mob/observer/ghost/proc/ghost_updown_buttons_refresh()
	if (!client)
		return
	if (is_spirit())
		if (ghost_updown_buttons)
			client.screen -= ghost_updown_buttons
		return
	if (!ghost_updown_buttons)
		ghost_updown_buttons = list(new /obj/screen/ghost_updown, new /obj/screen/ghost_updown/down)
	client.screen |= ghost_updown_buttons

/obj/screen/ghost_updown
	name = "Go up a storey or level"
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "arrow_up"
	screen_loc = "EAST,CENTER:16"
	var/direction = UP

/obj/screen/ghost_updown/down
	name = "Go down a storey or level"
	icon_state = "arrow_down"
	screen_loc = "EAST,CENTER-1:16"
	direction = DOWN

/obj/screen/ghost_updown/Click(location, control, params)
	var/mob/observer/ghost/G = usr
	if (istype(G))
		G.ghost_updown(direction)
	return TRUE

#undef GHOST_STOREY_SIGHT_REFRESH

/// Returns TRUE when A is blanked out for this mob because it is not on the storey they see (a root tree scene leaves such trees out, root_tree_presenter.dm).
/mob/proc/storey_sight_blanked(atom/A)
	return FALSE

/mob/living/human/storey_sight_blanked(atom/A)
	return loft_under_blanks && loft_under_blanks[A]

/mob/observer/ghost/storey_sight_blanked(atom/A)
	return storey_view_blanks && storey_view_blanks[A]

//////// Right-click menu check ////////

// The storey a mob sees things from: list(storey, earth_bound), or null when
// no storey filter applies to it (someone on the ground sees the ground, and
// what is on the storeys is out of their invisibility anyway).
/// Returns list(storey, earth_bound) for the storey this mob watches, or null when no storey filter applies.
/mob/proc/storey_sight_basis()
	return null

/mob/living/human/storey_sight_basis()
	var/atom/watched = storey_remote_eye()
	if (watched)
		var/watched_storey = storey_eye_storey(watched)
		return watched_storey ? list(watched_storey, storey_eye_earth_bound(watched)) : null
	if (loft_floor && !QDELETED(loft_floor))
		return loft_floor.storey ? list(loft_floor.storey, loft_floor.earth_bound) : null
	if (storey_hill_peek_storey > 0)
		return list(storey_hill_peek_storey, FALSE)
	return null

/mob/observer/ghost/storey_sight_basis()
	if (!length(loft_pieces) && !storey_view_picked)
		return null
	var/storey = ghost_watched_storey()
	var/mob/M = null
	if (client && ismob(client.eye) && client.eye != src)
		M = client.eye
	else if (ismob(following))
		M = following
	return list(storey, M ? (M.loft_floor && !QDELETED(M.loft_floor) && M.loft_floor.earth_bound) : storey < 0)

// What right-clicking tile T would list for viewer M, worked out on the server
// so a world with no player client (a headless run, an agent character) can
// be checked through agent control (context_menu). The menu lists the tile
// and the things on it that M sees and that take clicks: anything above M's
// see_invisible, with mouse_opacity 0, on another storey (storey_view_hidden,
// whether or not a client holds the blanks yet) or under one of M's client's
// click-blocking override images is left out, with the reason.
/// Returns list("menu" = rows shown, "left_out" = rows left out) for what right-clicking T would list for M. Each row: ref, type, name and, for left-out rows, why.
/proc/storey_context_menu_rows(mob/M, turf/T)
	var/list/menu = list()
	var/list/left_out = list()
	if (!M || !T)
		return list("menu" = menu, "left_out" = left_out)
	var/list/basis = M.storey_sight_basis()
	var/list/hidden = basis ? storey_view_hidden(M, T, basis[1], basis[2], 0, M.see_invisible) : list()
	var/list/blanked = list()
	if (M.client)
		for (var/image/I in M.client.images)
			if (I.override && !I.mouse_opacity && I.loc)
				blanked[I.loc] = TRUE
	var/list/atoms = list(T)
	for (var/atom/movable/A in T) // any storey: each thing says why it is hidden
		atoms += A
	for (var/atom/A in atoms)
		var/why = null
		if (A.invisibility > M.see_invisible)
			why = "invisible to them"
		else if (!A.mouse_opacity)
			why = "takes no clicks"
		else if (hidden[A])
			why = "on another storey"
		else if (blanked[A])
			why = "blanked for their client"
		var/list/row = list("ref" = "\ref[A]", "type" = "[A.type]", "name" = "[A.name]")
		if (why)
			row["why"] = why
			left_out += list(row)
		else
			menu += list(row)
	return list("menu" = menu, "left_out" = left_out, "storey" = basis ? basis[1] : 0)

