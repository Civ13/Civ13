// Storeys with no z-level: a loft over a room and a crawlspace under its floor.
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
//     People downstairs do not see the loft itself, only a faint see-through
//     picture of its floor, walls and rail overhead (/obj/effect/loft_ghost),
//     so the room stays in full view and reads as having a loft above it.
//     From outside, the building's roof covers it as before.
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
//   - The room below sees each person on the loft as a faint, see-through
//     figure overhead (/obj/effect/loft_tread): a dimmed copy of how they look,
//     clothes and all, that follows them. It cannot be clicked or reached and
//     is named "someone overhead". Their steps on the boards are heard.
//     Line of sight: nobody standing under the loft sees anyone up on it (the
//     boards are in the way), and from the open room only someone at the
//     loft's open edge can be seen; further back they are out of sight. The
//     figure is hidden per viewer with a blank override image (client.images).
//   - The person up there has a label at the top of the screen for as long as
//     they are on the loft (/obj/screen/loft_label).
//
// Shots keep to their storey and cross floors only where they were aimed
// ("Shooting between storeys" below); a crawlspace is "Under the floorboards".
//
// Fire (fire_storeys.dm), explosions (explosion.dm), hearing (storey_hearing.dm),
// throwing, pulling, hostile NPCs (storey_npcs.dm), stacked storeys (no cap,
// storey_hide_level) and falls to the next floor that holds (storey_support.dm)
// each have their own storey rules.

#define LOFT_INVISIBILITY 30
// A crawlspace under the floorboards is hidden from the loft as well as the
// room: its people see everything (they peek up at the room through the
// cracks) but nobody on a loft (who sees up to 30) sees them.
#define LOFT_UNDER_INVISIBILITY 35
#define LOFT_FLOOR_LAYER 9
#define LOFT_WALL_LAYER 9.1
#define LOFT_ITEM_LAYER 9.2
// Over everything downstairs, under the loft floor: darkens the room below
// where the loft is open, seen only from up there.
#define LOFT_SHADE_LAYER 8.9
// The figure of someone overhead, as the room below sees it: over everything
// downstairs, under the shade and the loft floor, so nobody on the loft sees it
// through the boards, and under a roof (10.1), so nobody outside does either.
#define LOFT_TREAD_LAYER 8.8
// How solid the figure is, out of 255, and the cool dim cast it takes.
#define LOFT_TREAD_ALPHA 100
#define LOFT_TREAD_TINT "#8c98b4"
// The loft's own floor, walls and rail, as the room below sees them: the same
// cast as the figure, fainter, and just under it so the figure reads over the
// boards it stands on. Under the loft floor too, so nobody up there sees it.
#define LOFT_GHOST_LAYER 8.7
#define LOFT_GHOST_ALPHA 60
// How far from the loft's open edge, in tiles, someone up there can be seen from the room.
#define LOFT_SIGHT_EDGE 1
// How far, in tiles, viewers are looked for around a figure: half the widest screen and a tile.
#define LOFT_SIGHT_RANGE 12
// Deciseconds before the stairs take the same person again.
#define LOFT_REPEAT_DELAY 5
// Over the loft and everyone on it, under a roof (10.1): what a loft wall hides from someone up there.
#define LOFT_WALL_BLANK_LAYER 9.9
// How far someone under the floorboards sees the room through the slats, in tiles.
#define LOFT_CRAWL_SIGHT 1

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
	// Under the floorboards: how many tiles of the storey above show through the slats (null: no limit).
	var/peek_sight = null
	var/blocks = FALSE
	// Which storey this piece makes: 1 above the room, -1 under its floor.
	var/storey = 1
	// Boards a shot can go through (projectile.dm loft_shot_cross); stone or
	// metal stops it.
	var/wooden = TRUE
	// The invisibility of the people and things on this storey.
	var/hide_level = LOFT_INVISIBILITY
	// Added to each step's time: a crawlspace is crawled.
	var/step_slowdown = 0
	// What this storey says, so a subtype (a ship's below-deck cabin,
	// naval/below_deck.dm) reads as its own kind of storey.
	var/label_text = "On the loft - take the stairs to go down"
	var/climb_text = "You go up to the loft."
	var/leave_text = "You go down the stairs."
	var/edge_text = "The loft ends here. Take the stairs down."
	var/reach_out_text = "You can't reach down there from the loft."
	var/reach_in_text = "You can't reach up there."
	var/step_volume = 30
	// Whether the room below sees a figure of each person up here.
	var/shows_walkers = TRUE
	// The see-through picture of this piece that the room below sees.
	var/tmp/obj/effect/loft_ghost/ghost = null // owned

/// Returns TRUE when the room below sees a figure of each person up here.
/obj/structure/loft/proc/walkers_seen_below()
	return shows_walkers && !decks_hidden_from_below()

// A loft roofs part of a room, so the room sees it faintly. A station's deck
// roofs the whole deck below: the picture would only dim everything there.
/// Returns TRUE when this map's upper decks are whole ceilings that show nothing to the deck below.
/proc/decks_hidden_from_below()
	return istype(map) && map.decks_hidden_from_below()

/// Returns TRUE when this map's upper decks show nothing to the deck below. Station maps answer TRUE.
/obj/map_metadata/proc/decks_hidden_from_below()
	return FALSE

/obj/structure/loft/persistence_runtime_var(key)
	return key == "ghost" || ..()

// A piece laid in play or placed on a map gets its picture at once; a restored
// one once its saved look is back.
/obj/structure/loft/on_runtime_spawn()
	..()
	loft_register()
	loft_ghost_show()

/obj/structure/loft/after_load()
	..()
	loft_register()
	loft_ghost_show()

// Every loft piece, and the ones that are walls, so storey checks and wall
// sight skip all work where there are none. Null until the first one exists.
var/global/list/loft_pieces = null
var/global/list/loft_wall_pieces = null
// Goes up whenever a loft wall comes or goes, so cached wall sight is redone.
var/global/loft_wall_epoch = 0

/// Lists this piece among the world's loft pieces (and walls).
/obj/structure/loft/proc/loft_register()
	// Kept by key: a town's upper floors are thousands of pieces, and adding one must not look through them all.
	LAZYINITLIST(loft_pieces)
	loft_pieces[src] = TRUE
	// An old cellar dug into the rock before there was rock there counts as dug for sight too.
	if (earth_bound && isturf(loc))
		rock_index_dug(loc, storey, TRUE)
	storey_plan_changed()
	// A storey more makes a taller house: a longer shadow outside (storey_exterior.dm).
	if (storey > 0 && isturf(loc))
		storey_shadow_refresh(loc)
	if (blocks)
		LAZYINITLIST(loft_wall_pieces)
		loft_wall_pieces[src] = TRUE
		loft_wall_epoch++
	compartment_barrier_changed(loc) // compartments.dm: a storey's floor or wall changes its rooms

/// Takes this piece off the world's lists of loft pieces.
/obj/structure/loft/proc/loft_unregister()
	LAZYREMOVE(loft_pieces, src)
	if (earth_bound && isturf(loc))
		rock_index_dug(loc, storey, FALSE)
	storey_plan_changed()
	if (storey > 0 && isturf(loc))
		storey_shadow_refresh(loc)
	if (loft_wall_pieces && (src in loft_wall_pieces))
		LAZYREMOVE(loft_wall_pieces, src)
		loft_wall_epoch++
	compartment_barrier_changed(loc) // compartments.dm

/// Returns TRUE when loose things on this floor fall once the last floor of its storey on the tile goes.
/obj/structure/loft/proc/drops_items_when_gone()
	return TRUE

/obj/structure/loft/Destroy()
	loft_unregister()
	// The last floor on this tile going: loose things up here fall to the room below.
	var/turf/T = loc
	if (isturf(T))
		var/others = FALSE
		for (var/obj/structure/loft/other in T)
			if (other != src && !QDELETED(other) && other.storey == storey)
				others = TRUE
				break
		if (!others && drops_items_when_gone())
			var/fall_to = storey_fall_landing(T, storey)
			for (var/obj/item/I in T)
				if (I.loft_item && storey_of(I) == storey)
					if (fall_to > 0)
						I.loft_item_put_up(fall_to)
					else
						I.loft_item_lift()
					canopy_fall_impact(T, fall_to, I)
		canopy_recheck_tile(T)
		// What stands a storey up may have rested on this floor (storey_support.dm).
		storey_recheck_around(T, 3, storey)
	if (ghost)
		var/obj/effect/loft_ghost/old = ghost
		ghost = null
		old.piece = null
		if (!QDELETED(old))
			qdel(old)
	return ..()

// Once per Life tick for each person on this storey, after the loft checks.
/// Hook for a storey that does more each tick (light, water). Default: nothing.
/obj/structure/loft/proc/storey_tick(mob/living/human/H)
	return

// After each step someone takes across this storey.
/// Hook for a storey that reacts to each step (sight, sound). Default: nothing.
/obj/structure/loft/proc/storey_stepped(mob/living/human/H)
	return

// When H leaves this storey, by the stairs or any other way.
/// Hook for a storey that clears what it drew for H. Default: nothing.
/obj/structure/loft/proc/storey_left(mob/living/human/H)
	return

// Call again after changing how the piece looks (icon, facing, overlays).
/// Makes or redraws the see-through picture of this piece for the room below.
/obj/structure/loft/proc/loft_ghost_show()
	if (QDELETED(src) || !isturf(loc) || decks_hidden_from_below())
		return
	// Under the ground (a wall built in a cellar, a gallery wall in the rock):
	// the room never sees it, the earth is in the way.
	if (storey < 0)
		if (ghost)
			qdel(ghost)
			ghost = null
		return
	if (!ghost || QDELETED(ghost))
		ghost = new(loc)
		ghost.piece = src
	ghost.redraw()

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

// What the room below sees of the loft itself: one faint, see-through picture
// per loft piece, on the piece's own tile. It wears a copy of the piece's
// appearance (the rail on a gallery tile included), tinted and mostly
// transparent, drawn over the room and under the figure of anyone overhead.
// The mouse passes through it, it is never saved, and it goes with its piece.
/obj/effect/loft_ghost
	name = "the floor above"
	desc = "The loft over this room."
	icon = null
	layer = LOFT_GHOST_LAYER
	mouse_opacity = 0
	// A rail carries a layer of its own: draw the piece as one picture here.
	appearance_flags = KEEP_TOGETHER
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/tmp/obj/structure/loft/piece = null // holder

/obj/effect/loft_ghost/Destroy()
	if (piece)
		if (piece.ghost == src)
			piece.ghost = null
		piece = null
	return ..()

// An appearance copy brings the piece's name, layer, invisibility and the rest
// with it: everything that is not the picture is put back.
/// Copies the piece's look onto this picture, faint and tinted.
/obj/effect/loft_ghost/proc/redraw()
	if (!piece || QDELETED(piece))
		return
	if (loc != piece.loc)
		loc = piece.loc
	appearance = piece.appearance
	dir = piece.dir
	name = initial(name)
	desc = initial(desc)
	suffix = null
	layer = LOFT_GHOST_LAYER
	plane = initial(plane)
	invisibility = initial(invisibility)
	mouse_opacity = 0
	opacity = FALSE
	density = FALSE
	maptext = null
	appearance_flags |= KEEP_TOGETHER
	color = LOFT_TREAD_TINT
	alpha = LOFT_GHOST_ALPHA
	if (length(verbs))
		verbs -= verbs

// The sign, for the room below, that someone is on the loft: a see-through
// figure of them overhead. It is a plain object the living see, on the
// walker's tile, moved with them (loft_glide_to). It wears a copy of the
// walker's appearance (never the walker in vis_contents), dimmed and mostly
// transparent, so it reads as a person who is up there and not in the room.
// The mouse passes through it and it carries no name but its own.
/obj/effect/loft_tread
	name = "someone overhead"
	desc = "Someone is up on the floor above."
	icon = null
	alpha = 0
	layer = LOFT_TREAD_LAYER
	mouse_opacity = 0
	// The copied clothes and hair carry their own layers: draw them as one
	// picture, so the whole figure fades evenly and stays at this layer.
	appearance_flags = KEEP_TOGETHER
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	// A person, or a hostile human NPC (storey_npcs.dm).
	var/tmp/mob/living/walker = null // holder
	// The walker's appearance as last copied: a changed look is a new appearance.
	var/tmp/seen_look = null
	var/tmp/base_x = 0
	var/tmp/base_y = 0
	var/tmp/fade_until = 0
	// Blank override image hiding this figure from viewers who cannot see up to it.
	var/tmp/image/sight_block = null
	// The same for the walker, so nothing of them (not even a right-click menu entry) reaches those viewers.
	var/tmp/image/walker_block = null
	// Clients this figure is hidden from now.
	var/tmp/list/hidden_from = null
	// Whether the walker stands near enough the open edge to be seen at all.
	var/tmp/at_edge = FALSE

/obj/effect/loft_tread/Destroy()
	if (walker)
		GLOB.destroyed_event && GLOB.destroyed_event.unregister(walker, src, /obj/effect/loft_tread/proc/walker_gone)
		if (walker.loft_tread == src)
			walker.loft_tread = null
		walker = null
	seen_look = null
	sight_unhide_all()
	sight_block = null
	walker_block = null
	LAZYREMOVE(loft_treads, src)
	return ..()

/// Removes this figure when its walker is deleted.
/obj/effect/loft_tread/proc/walker_gone()
	if (!QDELETED(src))
		qdel(src)

/// Gives this figure its walker and fades it in.
/obj/effect/loft_tread/proc/attach(mob/living/H)
	walker = H
	refresh(TRUE)
	alpha = 0
	fade_until = world.time + LOFT_STAIRS_GLIDE
	animate(src, alpha = figure_alpha(), time = LOFT_STAIRS_GLIDE)
	LAZYADD(loft_treads, src)
	sight_update()

/// Returns how solid this figure is drawn, out of 255.
/obj/effect/loft_tread/proc/figure_alpha()
	return walker ? round(limbs_own_alpha(walker) * LOFT_TREAD_ALPHA / 255) : LOFT_TREAD_ALPHA

// An appearance copy brings the walker's name, layer, invisibility and the
// rest with it: everything that is not the picture is put back.
/// Copies the walker's look onto this figure if it changed. Returns TRUE if it did.
/obj/effect/loft_tread/proc/refresh(force = FALSE)
	if (!walker || QDELETED(walker))
		return FALSE
	var/look = walker.appearance
	if (!force && look == seen_look && dir == walker.dir)
		return FALSE
	seen_look = look
	appearance = look
	// Assigning an appearance leaves this object's own facing as it was.
	dir = walker.dir
	name = initial(name)
	desc = initial(desc)
	suffix = null
	layer = LOFT_TREAD_LAYER
	plane = initial(plane)
	invisibility = initial(invisibility)
	if (render_target)
		render_target = "*loft-tread-\ref[src]" // the walker is drawn from theirs (creature_depth.dm): with two of one name it could be this figure
	mouse_opacity = 0
	opacity = FALSE
	density = FALSE
	maptext = null
	appearance_flags |= KEEP_TOGETHER
	color = LOFT_TREAD_TINT
	alpha = figure_alpha()
	if (length(verbs))
		verbs -= verbs
	base_x = pixel_x
	base_y = pixel_y
	return TRUE

// dx, dy: the pixel offset the walker starts the glide from (loft_glide_to).
/// Moves this figure to dest with the walker, gliding over time deciseconds.
/obj/effect/loft_tread/proc/follow(turf/dest, dx = 0, dy = 0, time = 0)
	if (!dest)
		return
	refresh()
	var/was_at_edge = at_edge
	if (loc != dest)
		loc = dest
		los_invalidate(src) // whether each player sees it depends on its tile
	// Coming out to the edge with a glide: keep it hidden until it gets there.
	if (time && (dx || dy) && !was_at_edge && loft_near_open_edge(dest, walker ? storey_of(walker) : 1))
		at_edge = TRUE
		addtimer(CALLBACK(src, PROC_REF(sight_update)), time)
	else
		sight_update()
	var/target = figure_alpha()
	if (!time || (!dx && !dy))
		pixel_x = base_x
		pixel_y = base_y
		if (world.time >= fade_until)
			alpha = target
		return
	pixel_x = base_x + dx
	pixel_y = base_y + dy
	// Still fading in (the climb): the glide carries the fade on.
	if (world.time < fade_until)
		alpha = 0
	animate(src, pixel_x = base_x, pixel_y = base_y, alpha = target, time = time)

/// Returns TRUE if viewer V, standing in the room, could see the walker this figure stands for.
/obj/effect/loft_tread/proc/seen_by(mob/V)
	var/turf/from = get_turf(V)
	if (!from || !isturf(loc) || from.z != z)
		return FALSE
	// Someone up on a loft sees the person themselves, not this figure.
	if (V.loft_floor)
		return TRUE
	// Under the boards: any floor from the first loft up to the walker's is in the way.
	if (loft_floor_between(from, walker ? storey_of(walker) : 1))
		return FALSE
	return at_edge

/// Returns TRUE when a floor of storey 1 up to storey (at least 1) lies over T, between the room and that storey.
/proc/loft_floor_between(turf/T, storey = 1)
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey >= 1 && L.storey <= max(1, storey))
			return TRUE
	return FALSE

/// Returns TRUE if an open, non-dense tile with no floor from the first loft up to storey is within LOFT_SIGHT_EDGE tiles of T (for a tile of that storey: near its open edge).
/proc/loft_near_open_edge(turf/T, storey = 1)
	if (!T)
		return FALSE
	for (var/turf/near in range(LOFT_SIGHT_EDGE, T))
		if (!near.density && !loft_floor_between(near, storey))
			return TRUE
	return FALSE

/// Hides or shows this figure for the clients around it, by line of sight.
/obj/effect/loft_tread/proc/sight_update()
	if (!isturf(loc))
		sight_unhide_all()
		return
	at_edge = loft_near_open_edge(loc, walker ? storey_of(walker) : 1)
	// Only viewers with a client matter: walk the clients, not every atom in range.
	// Someone further off counts too when they looked this way (camera panned towards it).
	for (var/client/viewer in clients)
		var/mob/living/V = viewer.mob
		if (istype(V) && V.z == z && (get_dist(V, loc) <= LOFT_SIGHT_RANGE || ((viewer.pixel_x || viewer.pixel_y) && loft_in_client_view(viewer, src))))
			sight_for(V)
	// Clients that went away or out of their own view get the figure back.
	for (var/client/C in hidden_from)
		if (!C.mob || !loft_in_client_view(C, src))
			sight_unhide(C)

/// Hides or shows this figure for viewer V.
/obj/effect/loft_tread/proc/sight_for(mob/V)
	var/client/C = V.client
	if (!C)
		return
	if (seen_by(V))
		sight_unhide(C)
		return
	if (C in hidden_from)
		return
	if (!sight_block)
		sight_block = loft_sight_blank(src)
	C.images += sight_block
	if (walker && !walker_block)
		walker_block = loft_sight_blank(walker)
	if (walker_block)
		C.images += walker_block
	LAZYADD(hidden_from, C)

/// Shows this figure to client C again.
/obj/effect/loft_tread/proc/sight_unhide(client/C)
	if (!(C in hidden_from))
		return
	if (sight_block)
		C.images -= sight_block
	if (walker_block)
		C.images -= walker_block
	LAZYREMOVE(hidden_from, C)

/// Shows this figure to everyone it was hidden from.
/obj/effect/loft_tread/proc/sight_unhide_all()
	for (var/client/C in hidden_from)
		if (sight_block)
			C.images -= sight_block
		if (walker_block)
			C.images -= walker_block
	hidden_from = null

/// Returns an empty override image for A: draws nothing and leaves A out of clicks and the right-click menu.
/proc/loft_sight_blank(atom/A)
	var/image/blank = image(null, A)
	blank.override = TRUE
	blank.mouse_opacity = 0
	return blank

// Figures of people up on lofts, so the room's walkers can be checked as they move.
var/global/list/loft_treads = null

/// Returns TRUE if A is within the screen of client C (its own view size, widescreen included, moved by any camera pan).
/// pan_x/pan_y: the camera's pixel offset, if not C's own (a pan that is about to start).
/proc/loft_in_client_view(client/C, atom/A, pan_x = null, pan_y = null)
	return loft_view_covers(get_turf(C.eye || C.mob), C.view, isnull(pan_x) ? C.pixel_x : pan_x, isnull(pan_y) ? C.pixel_y : pan_y, get_turf(A))

/// Returns TRUE if a screen of the given view size, centred on from and panned by pan_x/pan_y pixels, shows tile at (one tile of margin).
/proc/loft_view_covers(turf/from, view, pan_x, pan_y, turf/at)
	if (!from || !at || from.z != at.z)
		return FALSE
	var/list/size = getviewsize(view)
	var/centre_x = from.x + round(pan_x / world.icon_size)
	var/centre_y = from.y + round(pan_y / world.icon_size)
	return abs(at.x - centre_x) <= round(size[1] / 2) + 1 && abs(at.y - centre_y) <= round(size[2] / 2) + 1

/// Returns list(half_x, half_y): how many tiles each way from the eye a screen of the given view size reaches, one tile of margin and the camera's pan (pan_x, pan_y pixels) included.
/proc/loft_sight_half(view, pan_x = 0, pan_y = 0)
	var/list/size = getviewsize(view)
	return list(round(size[1] / 2) + 1 + ceil(abs(pan_x) / world.icon_size), round(size[2] / 2) + 1 + ceil(abs(pan_y) / world.icon_size))

/// Re-checks which loft figures viewer V can see after V moved to T.
/proc/loft_sight_moved(mob/living/V, turf/T)
	if (!length(loft_treads) || !V.client || !T)
		return
	// The view box once, not once per figure.
	var/client/C = V.client
	var/turf/from = get_turf(C.eye || C.mob)
	if (!from || from.z != T.z)
		return
	var/list/size = getviewsize(C.view)
	var/half_x = round(size[1] / 2) + 1
	var/half_y = round(size[2] / 2) + 1
	// Where the screen's middle is: a scope moves it off the eye (as loft_view_covers has it).
	var/centre_x = from.x + round(C.pixel_x / world.icon_size)
	var/centre_y = from.y + round(C.pixel_y / world.icon_size)
	for (var/obj/effect/loft_tread/tread in loft_treads)
		if (tread.z == from.z && abs(tread.x - centre_x) <= half_x && abs(tread.y - centre_y) <= half_y)
			tread.sight_for(V)

// Shown to the person on the loft for as long as they are up there.
/obj/screen/loft_label
	name = "on the loft"
	icon = null
	screen_loc = "CENTER-5,NORTH-2"
	plane = HUD_PLANE
	layer = 1001
	mouse_opacity = 0
	maptext_width = 352
	// Short enough for one line, as look_up_label's is; the box is two lines
	// tall and the text sits at its foot, so a wrapped line would still show.
	maptext_height = 32
	should_save = FALSE
	maptext = "<span style='font-family:Verdana;font-size:8pt;text-align:center;vertical-align:bottom;color:#f2e6c8;-dm-text-outline:1px #1b140c'>On the loft - take the stairs to go down</span>"

/// Sets the words of this label.
/obj/screen/loft_label/proc/set_text(words)
	maptext = "<span style='font-family:Verdana;font-size:8pt;text-align:center;vertical-align:bottom;color:#f2e6c8;-dm-text-outline:1px #1b140c'>[words]</span>"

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
	var/no_floor_text = "They lead up to nothing: there is no loft floor at the top."
	// Walking onto them the way they climb takes you up; FALSE: only a click does.
	var/walk_on_climbs = TRUE
	// The storey they lead to: 1 up to a loft, -1 down under the floor.
	var/storey = 1
	// The storey they start from: 0 the room. A ladder from a ship's upper
	// deck to her second deck starts on storey 1 and leads to 2.
	var/from_storey = 0

/// Returns why H cannot take these stairs now beyond the usual checks, or null.
/obj/structure/loft_stairs/proc/climb_refusal(mob/living/human/H)
	return null

/// Returns why H, at the top, cannot take these stairs back down now, or null.
/obj/structure/loft_stairs/proc/descent_refusal(mob/living/human/H)
	return null

/// Returns TRUE when these are climbed by rungs (a ladder or a hatch), which leave no hand free to drag much.
/obj/structure/loft_stairs/proc/is_ladder()
	return istype(src, /obj/structure/loft_stairs/below_deck/hatch) || istype(src, /obj/structure/loft_stairs/deck_ladder) || istype(src, /obj/structure/loft_stairs/upper_ladder) || istype(src, /obj/structure/loft_stairs/hatch) || istype(src, /obj/structure/loft_stairs/folding) || istype(src, /obj/structure/loft_stairs/scaffold) || istype(src, /obj/structure/loft_stairs/built/fire_escape/drop_ladder)

/// Returns the turf at the top of these stairs, where the loft begins.
/obj/structure/loft_stairs/proc/top_turf()
	return get_step(src, dir)

/obj/structure/loft_stairs/examine(mob/user)
	. = ..()
	if (!loft_walkable(top_turf(), null, storey))
		to_chat(user, SPAN_NOTICE(no_floor_text))

/obj/structure/loft_stairs/Crossed(atom/movable/A)
	. = ..()
	if (ishuman(A))
		var/mob/living/human/H = A
		H.loft_slide_claim() // in time for the climb

// Clicking the stairs you stand on or beside climbs them.
/obj/structure/loft_stairs/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	var/mob/living/human/H = user
	if (H.loft_floor && get_turf(H) == top_turf() && H.loft_floor.storey == storey)
		// Strapped to a seat or unable to walk: no way down, as there is none up (loft_climb_refusal).
		if (H.buckled || !H.canmove)
			to_chat(H, SPAN_WARNING("You can't climb right now."))
			return
		var/why = storey_trapdoor_lid_refusal(src, FALSE) || descent_refusal(H)
		if (why)
			to_chat(H, SPAN_WARNING(why))
			return
		H.loft_descend(src)
		return
	if (storey_of_own(H) == from_storey)
		H.loft_climb(src)

//////// What someone on a loft can see ////////

// Loft walls are objects, so they cannot be opaque (that would blind the room
// below too). For the people up on a loft, every tile behind a loft wall is
// blanked out with a dark image only their client sees, as if the wall were
// solid. The blanks are worked out again after each step and each Life tick.

/mob/living/human/var/tmp/list/loft_wall_blanks = null
// Loft walls over opaque ground, shown by an image: turf = image.
/mob/living/human/var/tmp/list/loft_wall_faces = null
// Where, on which storey and with which walls the blanks were last worked out.
/mob/living/human/var/tmp/loft_wall_key = null
/mob/living/human/var/tmp/loft_wall_keyed_at = 0
// Standing still, the blanks are worked out again at most this often (a wall on a passing ship).
#define LOFT_WALL_SIGHT_REFRESH 50

/// Returns TRUE when a loft wall in walls (an assoc list of turfs) stands between from and to.
/proc/loft_wall_between(turf/from, turf/to_turf, list/walls)
	var/turf/at = from
	var/steps = 0
	while (at && at != to_turf && steps++ < 64)
		at = get_step_towards(at, to_turf)
		if (at && at != to_turf && walls[at])
			return TRUE
	return FALSE

/// Returns the tiles within half_x and half_y tiles of this human that loft walls on their storey hide from them.
/// Under the floorboards, only the room through the slats over them and beside them is in sight.
/mob/living/human/proc/loft_walls_hidden_turfs(half_x, half_y)
	. = list()
	var/turf/here = get_turf(src)
	if (!loft_floor || !here)
		return
	if (!isnull(loft_floor.peek_sight))
		for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
			if (get_dist(here, T) > loft_floor.peek_sight)
				. += T
		return
	// Dug into the earth (storey_cellars.dm): only the storey's own tiles are
	// open, and the rock faces round a gallery (storey_rock.dm) stay in sight.
	if (loft_floor.earth_bound)
		var/rock = rock_storey(loft_floor.storey)
		var/storey = loft_floor.storey
		// In the rock, the dug and face bits answer without walking the tile (storey_rock_index.dm).
		var/bit = rock ? rock_index_bit(storey) : -1
		var/hi = rock_index_hi(bit)
		var/mask = rock_index_mask(bit)
		// A cellar window shows the ground outside it (storey_cellar_windows.dm).
		var/list/through = rock ? null : cellar_window_seen_turfs(here, storey, half_x, half_y)
		for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
			if (T == here)
				continue
			if (through && through[T])
				continue
			if (rock ? !((hi ? (T.rock_dug_hi | T.rock_face_hi) : (T.rock_dug_lo | T.rock_face_lo)) & mask) : !loft_at(T, storey))
				. += T
		return
	var/list/walls = null
	// The world's loft walls, not every tile's contents in view.
	var/nearest = INFINITY
	// Unless there are more of them than tiles: a town with upper floors.
	if (length(loft_wall_pieces) > (half_x * 2 + 1) * (half_y * 2 + 1))
		for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
			if (!loft_wall_on(T, loft_floor.storey))
				continue
			LAZYINITLIST(walls)
			walls[T] = TRUE
			nearest = min(nearest, get_dist(here, T))
	else for (var/obj/structure/loft/P in loft_wall_pieces)
		if (P.z != here.z || P.storey != loft_floor.storey || QDELETED(P) || !isturf(P.loc))
			continue
		if (abs(P.x - here.x) > half_x || abs(P.y - here.y) > half_y)
			continue
		if (!walls)
			walls = list()
		walls[P.loc] = TRUE
		nearest = min(nearest, get_dist(here, P))
	if (!walls)
		return
	for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
		// Nothing nearer than the nearest wall can be behind one.
		if (get_dist(here, T) <= nearest)
			continue
		// A wall behind another wall is hidden too; the nearest stays in sight.
		if (loft_wall_between(here, T, walls))
			. += T

/// Blanks out, for this human's client, the tiles that loft walls hide from them.
/mob/living/human/proc/loft_wall_sight_update()
	rock_storey_sight_update() // storey_rock_sight.dm: the dark of a rock storey
	var/list/hidden = null
	// Through a camera, a drone or someone else's eyes, only the walls round a person watched hide anything (storey_remote_sight.dm).
	var/atom/movable/watched = storey_remote_eye()
	var/mob/living/human/seer = watched ? (ishuman(watched) ? watched : null) : src
	var/obj/structure/loft/seer_floor = seer ? seer.loft_floor : null
	var/turf/here = get_turf(seer)
	if (client && seer_floor && !QDELETED(seer_floor) && here)
		// No walls anywhere: nothing to hide, and nothing to work out (under the floorboards the slats still limit sight).
		if (!length(loft_wall_pieces))
			if (isnull(seer_floor.peek_sight) && !seer_floor.earth_bound)
				loft_wall_sight_clear()
				return
		// As far as they look: through a scope, past the edge of their own screen.
		var/list/half = loft_sight_half(client.view, client.pixel_x, client.pixel_y)
		// Same place, storey, view and walls as last time: the blanks still stand.
		var/key = "[here.x],[here.y],[here.z],[seer_floor.storey],[half[1]]x[half[2]],[loft_wall_epoch]"
		// In the rock, digs near count instead of the world's walls (storey_rock_index.dm).
		if (seer_floor.earth_bound && rock_storey(seer_floor.storey))
			key += ",[rock_sight_epochs_text(here.z, here.x - half[1], here.x + half[1], here.y - half[2], here.y + half[2])]"
		// A turned or tilted view draws the walls by itself.
		var/by_itself = client.free_view && !client.free_view.flat()
		key += by_itself ? ",turned" : ""
		if (key == loft_wall_key && world.time < loft_wall_keyed_at + LOFT_WALL_SIGHT_REFRESH)
			return
		loft_wall_key = key
		loft_wall_keyed_at = world.time
		hidden = seer.loft_walls_hidden_turfs(half[1], half[2])
		if (by_itself)
			loft_wall_faces_clear()
		else
			loft_wall_faces_show(here, seer_floor.storey, half, hidden)
	if (!hidden || !hidden.len)
		loft_wall_blanks_clear()
		if (!hidden)
			loft_wall_faces_clear()
		return
	if (!loft_wall_blanks)
		loft_wall_blanks = list()
	// Looked up by key, not searched: in the rock nearly every tile of the view is hidden.
	var/list/hidden_set = list()
	for (var/turf/T in hidden)
		hidden_set[T] = TRUE
	for (var/turf/T in loft_wall_blanks)
		if (!hidden_set[T])
			var/image/old = loft_wall_blanks[T]
			loft_wall_blanks -= T
			client.images -= old
	for (var/turf/T in hidden)
		if (loft_wall_blanks[T])
			continue
		var/image/blank = image('icons/effects/effects.dmi', T, "white", LOFT_WALL_BLANK_LAYER)
		blank.color = "#000000"
		blank.mouse_opacity = 0
		blank.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
		// Keeps the rain and snow off the blanked tile too (los_presenter.dm). The 2.5D view draws them on the ground.
		blank.overlays += los_weather_cut()
		if (client.weather_on_ground())
			blank.plane = GAME_PLANE
			blank.layer = GROUND_UNSEEN_LAYER
			blank.transform = matrix(33 / 32, 0, 0, 0, 33 / 32, 0)
		loft_wall_blanks[T] = blank
		client.images += blank

/// Shows the loft walls round here that stand over walls of the ground floor by images of them.
/// Past the nearest ones a client draws no object on an opaque tile, only the tile: the wall of the ground floor.
/mob/living/human/proc/loft_wall_faces_show(turf/here, storey, list/half, list/hidden)
	if (storey <= 0)
		loft_wall_faces_clear()
		return
	var/list/hidden_set = list()
	for (var/turf/T in hidden)
		hidden_set[T] = TRUE
	var/list/faces = list()
	for (var/turf/T in view("[half[1] * 2 + 1]x[half[2] * 2 + 1]", here))
		if (!T.opacity || hidden_set[T])
			continue
		for (var/obj/structure/loft/L in T)
			if (L.blocks && L.storey == storey && !QDELETED(L))
				var/image/face = loft_wall_faces ? loft_wall_faces[T] : null
				if (!face || face.icon_state != L.icon_state || face.icon != L.icon)
					if (face)
						client.images -= face
					face = image(L.icon, T, L.icon_state, LOFT_WALL_LAYER, L.dir)
					face.color = L.color
					client.images += face
				faces[T] = face
				break
	for (var/turf/T in loft_wall_faces)
		if (!faces[T])
			client.images -= loft_wall_faces[T]
	loft_wall_faces = faces.len ? faces : null

/// Takes away this human's images of loft walls.
/mob/living/human/proc/loft_wall_faces_clear()
	if (!loft_wall_faces)
		return
	if (client)
		for (var/turf/T in loft_wall_faces)
			client.images -= loft_wall_faces[T]
	loft_wall_faces = null

/// Takes away this human's loft wall blanks and images.
/mob/living/human/proc/loft_wall_sight_clear()
	loft_wall_faces_clear()
	loft_wall_blanks_clear()

/// Takes away this human's loft wall blanks.
/mob/living/human/proc/loft_wall_blanks_clear()
	loft_wall_key = null
	if (!loft_wall_blanks)
		return
	if (client)
		for (var/turf/T in loft_wall_blanks)
			client.images -= loft_wall_blanks[T]
	loft_wall_blanks = null

// Each storey is drawn at its own invisibility (storey_hide_level), and the
// people on it see up to that. A storey drawn lower than theirs would show
// through, so the people on any storey but the first loft have the others
// (their floors, walls, people and what lies on them) blanked out with empty
// override images: under the floor, the loft over the room is out of sight;
// on a second deck, the deck under it. An image on a person goes where they
// go; new ones are picked up after each step and each Life tick.
/mob/living/human/var/tmp/list/loft_under_blanks = null
/mob/living/human/var/tmp/loft_under_seen = 0 // the storey those were last sent for
// Where and on which storey the under blanks were last worked out.
/mob/living/human/var/tmp/loft_under_key = null
/mob/living/human/var/tmp/loft_under_keyed_at = 0
// Standing still, new things on the other storeys are picked up this often.
#define LOFT_UNDER_SIGHT_REFRESH 15
/// Tenths of a second before a new storey's hidden things are sent once more.
#define LOFT_UNDER_RESEND 3
/// And once again: a busy server takes longer to hand a full storey over.
#define LOFT_UNDER_RESEND_BUSY 20

// Storey levels. The living see up to 25 and observers up to 60, so every
// storey is drawn from 30 up, never at 60 (observers' own level) and never past
// 99 (100 and 101 hide things from everyone). The first storeys keep the
// levels they were first given, so saved floors and the things on them keep
// their storey: 1 to 5 above the room at 30 to 34, -1 and -2 under it at 35
// and 36. Past those the levels alternate, up then down, from 37. The core has
// no other limit: that runs to 36 storeys up and 33 down, which is all the
// levels BYOND has. A use that wants fewer sets its own cap (HULL_STOREY_TOP).
#define STOREY_FIRST_LEVEL 30
#define STOREY_OBSERVER_LEVEL 60
#define STOREY_LAST_LEVEL 99

/// Returns the invisibility the floor, people and things of storey are drawn at (0 for the room itself, or for a storey past the last level).
/proc/storey_hide_level(storey)
	if (!isnum(storey) || storey != round(storey) || !storey)
		return 0
	var/level
	if (storey > 0 && storey <= 5)
		level = STOREY_FIRST_LEVEL + storey - 1
	else if (storey < 0 && storey >= -2)
		level = 34 - storey
	else if (storey > 0)
		level = 37 + 2 * (storey - 6)
	else
		level = 38 + 2 * (-storey - 3)
	if (level >= STOREY_OBSERVER_LEVEL)
		level++
	return level <= STOREY_LAST_LEVEL ? level : 0

/// Returns the storey drawn at invisibility level, or 0 when it is no storey's.
/proc/storey_from_hide_level(level)
	if (!isnum(level) || level != round(level) || level < STOREY_FIRST_LEVEL || level > STOREY_LAST_LEVEL || level == STOREY_OBSERVER_LEVEL)
		return 0
	if (level > STOREY_OBSERVER_LEVEL)
		level--
	if (level <= 34)
		return level - STOREY_FIRST_LEVEL + 1
	if (level <= 36)
		return 34 - level
	if ((level - 37) % 2 == 0)
		return 6 + (level - 37) / 2
	return -(3 + (level - 38) / 2)

/// Has what this human's client hides of the other storeys sent again soon. The client sees a new storey a tick or more after it is told to hide things there, and forgets what it was told of things it didn't see yet.
/mob/living/human/proc/loft_under_sight_resend_soon()
	addtimer(CALLBACK(src, PROC_REF(loft_under_sight_resend)), LOFT_UNDER_RESEND)
	addtimer(CALLBACK(src, PROC_REF(loft_under_sight_resend)), LOFT_UNDER_RESEND_BUSY)

/// Sends this human's client anew what it hides of the other storeys.
/mob/living/human/proc/loft_under_sight_resend()
	if (!client || !loft_under_blanks)
		return
	var/list/gone = list()
	var/list/fresh = list()
	for (var/atom/A as anything in loft_under_blanks)
		gone += loft_under_blanks[A]
		var/image/blank = loft_sight_blank(A)
		loft_under_blanks[A] = blank
		fresh += blank
	client.images -= gone
	client.images += fresh

/// Hides from this human what they should not see from their storey: the other storeys, and the ground under their floor or over their cellar (storey_sight_filter.dm).
/mob/living/human/proc/loft_under_sight_update()
	// Aboard a dived submarine her decks are all drawn at one level: each deck is told apart by the hull (naval/hull_sea_storeys.dm).
	if (client && length(sea_dived_hulls) && sea_dived_hidden(src) && !storey_remote_eye())
		var/list/dived_half = loft_sight_half(client.view, client.pixel_x, client.pixel_y)
		var/turf/at = get_turf(src)
		var/dived_key = "dived,[at?.x],[at?.y],[at?.z],[sea_dived_rel_storey(src)],[dived_half[1]]x[dived_half[2]]"
		if (dived_key == loft_under_key && world.time < loft_under_keyed_at + LOFT_UNDER_SIGHT_REFRESH)
			return
		loft_under_key = dived_key
		loft_under_keyed_at = world.time
		var/reach = max(dived_half[1], dived_half[2])
		var/list/dived_hidden = sea_dived_view_hidden(src, at, reach)
		dived_hidden |= sea_dived_floor_hidden(src, at, reach)
		loft_under_blanks = storey_sight_blanks_apply(client, loft_under_blanks, dived_hidden)
		// A ladder on the one tile, under their own deck; none on the main deck.
		var/rel = sea_dived_rel_storey(src)
		storey_ladder_images = storey_ladder_images_apply(client, storey_ladder_images, rel ? storey_view_far_ladders(at, rel, reach) : list())
		return
	// Up on a storey, or looking into one from a hill level with it (storey_exterior.dm).
	var/storey = 0
	var/earth_bound = FALSE
	// Through a camera, a drone or someone else's eyes: their storey (storey_remote_sight.dm).
	var/atom/movable/watched = storey_remote_eye()
	if (watched)
		storey = storey_eye_storey(watched)
		earth_bound = storey_eye_earth_bound(watched)
	else if (loft_floor && !QDELETED(loft_floor))
		storey = loft_floor.storey
		earth_bound = loft_floor.earth_bound
	else if (storey_hill_peek_storey > 0)
		storey = storey_hill_peek_storey
	var/passed = watched ? null : lift_passes() // free_view/riding.dm
	var/downstairs = !storey && !passed
	if (!isnull(passed))
		storey = passed
	// On the floor of a hall in a tilted view: that view hides the storeys which it doesn't show (free_view/tilt.dm).
	if (downstairs && galleries_seen())
		return
	if (!client || downstairs)
		loft_under_sight_clear()
		return
	var/list/half = loft_sight_half(client.view, client.pixel_x, client.pixel_y)
	var/reach = max(half[1], half[2])
	// Worked out moments ago from this very spot: nothing new to blank yet.
	var/turf/here = get_turf(watched || src)
	var/key = "[here?.x],[here?.y],[here?.z],[storey],[half[1]]x[half[2]],[client.view_squash != 1]"
	if (key == loft_under_key && world.time < loft_under_keyed_at + LOFT_UNDER_SIGHT_REFRESH)
		return
	loft_under_key = key
	loft_under_keyed_at = world.time
	var/list/hidden = storey_view_hidden(src, here, storey, earth_bound, reach, see_invisible)
	if (client.view_squash != 1 && storey > 0)
		// A tilted view has this storey a good way over the ground, so the floors under its near edge stay in sight.
		for (var/obj/covers/C in hidden)
			if (!C.wall && !storey_of(C))
				hidden -= C
	if (!isnull(passed))
		for (var/atom/movable/A in here)
			if (A.storey_climb && lift_ride_of(A))
				hidden -= A
	loft_under_blanks = storey_sight_blanks_apply(client, loft_under_blanks, hidden)
	if (loft_under_seen != storey)
		loft_under_seen = storey
		loft_under_sight_resend_soon()
	// A ladder on the one tile, under their own floor (storey_sight_filter.dm).
	storey_ladder_images = storey_ladder_images_apply(client, storey_ladder_images, storey_view_far_ladders(here, storey, reach))

/// Shows the loft storey to this human again.
/mob/living/human/proc/loft_under_sight_clear()
	loft_under_key = null
	loft_under_seen = 0
	storey_ladder_images_clear()
	if (!loft_under_blanks)
		return
	if (client)
		for (var/atom/A in loft_under_blanks) // tiles too, under a dived submarine
			client.images -= loft_under_blanks[A]
	loft_under_blanks = null

//////// Under the floorboards ////////

// A crawlspace: the storey under a room's floor. Its people lie in the dark
// under the boards and peek up at the room through the cracks (the slats
// picture, seen only from down here, dims the room over them). Nobody in the
// room or up on a loft sees them, and they leave no figure: only the scrape of
// their crawling gives them away. Lay one piece on each tile of the space and
// a hatch beside it, opening toward it.
/obj/structure/loft/crawlspace
	name = "crawlspace"
	desc = "The cramped dark under the floorboards. Light comes down through the cracks."
	icon = 'icons/obj/loft_storeys.dmi'
	icon_state = "crawl_slats"
	layer = LOFT_SHADE_LAYER
	// Clicks go through to the room overhead, so the people in it can be aimed at.
	mouse_opacity = 0
	storey = -1
	hide_level = LOFT_UNDER_INVISIBILITY
	invisibility = LOFT_UNDER_INVISIBILITY
	step_slowdown = 2
	step_volume = 15
	shows_walkers = FALSE
	peek_sight = LOFT_CRAWL_SIGHT
	label_text = "Under the floorboards - take the hatch to climb out"
	climb_text = "You squeeze down under the floorboards."
	leave_text = "You climb out through the hatch."
	edge_text = "The crawlspace ends here."
	reach_out_text = "You can't reach up there from under the floor."
	reach_in_text = "You can't reach down there under the floor."

// The room never sees the crawlspace, not even faintly.
/obj/structure/loft/crawlspace/loft_ghost_show()
	return

// The way down: a hatch in the room's floor, opening toward the crawlspace.
// Click it to squeeze down; walking over it does nothing.
/obj/structure/loft_stairs/hatch
	name = "floor hatch"
	desc = "A hatch in the floorboards with a ring to lift it. Stand on it and click it to squeeze down under the floor."
	icon = 'icons/obj/loft_storeys.dmi'
	icon_state = "crawl_hatch"
	walk_on_climbs = FALSE
	storey = -1
	no_floor_text = "It opens onto packed earth: there is no space under the floor here."

// Loft stairs that fold up into a hatch in the ceiling. Folded, nobody climbs
// them and the room only sees the hatch overhead with its pull cord. Click them
// from beside them, from the room or from the loft, to let them down or fold
// them away; standing on them or at their top, a click takes them as usual.
/obj/structure/loft_stairs/folding
	name = "folding loft stairs"
	desc = "Narrow stairs on iron rails that fold up into a hatch in the ceiling."
	icon = 'icons/obj/loft_storeys.dmi'
	icon_state = "folding_stairs"
	var/folded = FALSE

/obj/structure/loft_stairs/folding/update_icon()
	icon_state = folded ? "folding_stairs_folded" : "folding_stairs"
	name = folded ? "ceiling hatch" : initial(name)

/obj/structure/loft_stairs/folding/climb_refusal(mob/living/human/H)
	return folded ? "The stairs are folded up into the ceiling. Click them to pull them down." : null

/obj/structure/loft_stairs/folding/descent_refusal(mob/living/human/H)
	return folded ? "The stairs are folded up. Click them to let them down." : null

/obj/structure/loft_stairs/folding/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE(folded ? "They are folded up into the ceiling. Click them from beside them to pull them down." : "Click them from beside them to fold them up into the ceiling."))

/obj/structure/loft_stairs/folding/attack_hand(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	var/mob/living/human/H = user
	var/turf/at = get_turf(H)
	if (!folded && (H.loft_floor ? at == top_turf() : at == get_turf(src)))
		return ..()
	set_folded(!folded, H)

/// Folds these stairs up into the ceiling (fold TRUE) or lets them down, for user. Returns TRUE if they moved.
/obj/structure/loft_stairs/folding/proc/set_folded(fold, mob/living/human/user)
	if (fold == folded)
		return FALSE
	if (fold)
		for (var/mob/living/L in loc)
			// Brushing the stairs' tile from the next one (pixel steps) is not standing on them.
			if (!L.loft_floor && L.loc == loc)
				if (user)
					to_chat(user, SPAN_WARNING("[L == user ? "You are" : "Someone is"] on the stairs."))
				return FALSE
	folded = fold
	update_icon()
	playsound(loc, 'sound/effects/doorcreaky.ogg', 30, TRUE)
	if (user)
		if (fold)
			to_chat(user, SPAN_NOTICE(user.loft_floor ? "You pull the stairs up after you and fold them into the ceiling." : "You push the stairs up and they fold into the ceiling."))
		else
			to_chat(user, SPAN_NOTICE(user.loft_floor ? "You let the stairs down into the room." : "You pull the cord and the stairs unfold down to the floor."))
	return TRUE

//////// Shooting between storeys ////////

// A shot flies on its firer's storey and hits only people on that storey. It
// changes storey only at the tile it was aimed at:
//   - Aimed at a person on another storey (seen over the loft's open edge, or
//     through the cracks of the floor), it goes to them there.
//   - With Aim Into Floor on, aimed at a bare spot (no person or thing clicked)
//     over a loft or crawlspace, or at the loft boards or room below from the
//     other side, it is fired blind into that storey at that tile.
// Between the room and a loft it goes over the open edge when the firer stands
// out in the room and the tile is at the edge; otherwise, and always between
// the room and a crawlspace, it goes through the boards: wood lets it through
// weakened, or stops it; anything else stops it. Leaving the loft's floor out
// over the room, it carries on in the room; leaving the crawlspace, it buries
// itself in the earth.

// The person's choice to fire blind: 0 level, 1 up into the ceiling, -1 down into the floor (Aim Into Floor).
/mob/living/human/var/tmp/aim_into_floor = 0
// The storey the shot flies on now, the one it was aimed at, and where it changes.
/obj/item/projectile/var/tmp/loft_storey = 0
// The aircraft in the sky storey this shot was fired from, which it never hits.
/obj/item/projectile/var/tmp/aloft_from = null
/obj/item/projectile/var/tmp/loft_aim_storey = 0
/obj/item/projectile/var/tmp/turf/loft_cross_turf = null

/mob/living/human/verb/toggle_aim_into_floor()
	set name = "Aim Into Floor"
	set desc = "Fire blind up into the ceiling or down into the floor when you aim at a bare spot. Use again to change: up, down, level. Shift+Up and Shift+Down do it with a gun in hand."
	set category = "IC"
	set_aim_into_floor(aim_into_floor == 0 ? 1 : (aim_into_floor == 1 ? -1 : 0))

// Shift+Up and Shift+Down (skin.dmf): with a gun in hand, aim up into the
// ceiling or down into the floor; the same key again levels the aim.
/mob/living/human/verb/aim_floor_key(way as num)
	set name = "aim-floor-key"
	set hidden = TRUE
	if (!istype(get_active_hand(), /obj/item/weapon/gun))
		return
	way = way > 0 ? 1 : -1
	set_aim_into_floor(aim_into_floor == way ? 0 : way)

// The HUD's up and down buttons (updown_buttons.dm) take loft stairs and
// floor hatches: up the stairs or down the hatch from the room, back the other
// way from the top of them.
/// Returns the stairs or hatch this human could take in direction (UP or DOWN), or null.
/mob/living/human/proc/updown_loft_stairs(direction)
	var/turf/here = get_turf(src)
	if (!here || !isturf(loc))
		return null
	var/mine = storey_of_own(src)
	// Stairs that start here on this storey, going the way asked, with a floor
	// to step onto at the top (a lower step of a long staircase, or stairs up
	// to nothing, would only refuse: loft_climb_refusal).
	for (var/obj/structure/loft_stairs/S in here)
		if (S.from_storey == mine && S.storey != mine && ((S.storey > mine) == (direction == UP)) && loft_walkable(S.top_turf(), src, S.storey))
			return S
	// Back down (or up) stairs whose top is here, toward the storey they start from.
	for (var/turf/T in range(1, here))
		for (var/obj/structure/loft_stairs/S in T)
			if (S.top_turf() == here && S.storey == mine && ((S.from_storey > mine) == (direction == UP)))
				return S
	return null

/// Returns what the up or down button would do with loft stairs or a hatch here, or null.
/mob/living/human/proc/updown_loft_offer(direction)
	var/obj/structure/loft_stairs/S = updown_loft_stairs(direction)
	if (!S)
		return null
	var/mine = storey_of_own(src)
	if (S.from_storey == mine)
		return S.storey > mine ? "Climb [S]" : "Squeeze down through [S]"
	return S.from_storey < mine ? "Go down [S]" : "Climb out through [S]"

/// Takes loft stairs or a hatch in direction (UP or DOWN). Returns TRUE if there were some to take.
/mob/living/human/proc/updown_loft_press(direction)
	var/obj/structure/loft_stairs/S = updown_loft_stairs(direction)
	if (!S)
		return FALSE
	if (S.from_storey == storey_of_own(src))
		loft_climb(S)
		return TRUE
	// Stunned or held down: no going down the stairs, as no step either.
	if (!canmove)
		return TRUE
	var/why = storey_trapdoor_lid_refusal(S, FALSE) || S.descent_refusal(src)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return TRUE
	loft_descend(S)
	return TRUE

// The HUD's up and down buttons (updown_buttons.dm) aim the same way when a
// gun is in hand and there is no way up or down to take.
/// Returns what the up or down button would do with a gun in hand (direction UP or DOWN), or null.
/mob/living/human/proc/updown_aim_offer(direction)
	if (!istype(get_active_hand(), /obj/item/weapon/gun))
		return null
	var/way = direction == UP ? 1 : -1
	if (aim_into_floor == way)
		return "Aim level again"
	return way > 0 ? "Aim up into the ceiling" : "Aim down into the floor"

/// Aims up or down (direction UP or DOWN) with a gun in hand, or levels the aim. Returns TRUE if it did.
/mob/living/human/proc/updown_aim(direction)
	if (!istype(get_active_hand(), /obj/item/weapon/gun))
		return FALSE
	var/way = direction == UP ? 1 : -1
	set_aim_into_floor(aim_into_floor == way ? 0 : way)
	return TRUE

/// Sets where this human fires blind: 1 up, -1 down, 0 level, and says so.
/mob/living/human/proc/set_aim_into_floor(way)
	aim_into_floor = way
	switch (way)
		if (1)
			to_chat(src, SPAN_NOTICE("You aim up: aiming at a bare spot fires into the ceiling. People you can see are still shot where they are."))
		if (-1)
			to_chat(src, SPAN_NOTICE("You aim down: aiming at a bare spot fires into the floor. People you can see are still shot where they are."))
		else
			to_chat(src, SPAN_NOTICE("You aim level again."))

/// Returns the storey next to from in direction way (1 up, -1 down) that exists at T, or from when there is none.
/proc/loft_storey_beside(turf/T, from, way)
	var/next = from + way
	if (next == 0)
		return 0
	return loft_at(T, next) ? next : from

/// Plans which storey this shot flies on and is aimed at. Returns TRUE when it changes storey at the target tile.
/obj/item/projectile/proc/loft_shot_plan(mob/user, atom/target, turf/targloc)
	loft_storey = storey_of(user)
	// Fired from aboard an aircraft in the sky storey: the shot flies over the
	// ground's storey, past her own crew and frames (aircraft_surface_flight.dm).
	aloft_from = null
	if (loft_storey == AIRCRAFT_SKY_STOREY)
		aloft_from = user.aloft_in
		loft_item_storey = 0
	loft_cross_turf = null
	var/aim = loft_storey
	var/blind = 0
	if (ishuman(user))
		var/mob/living/human/H = user
		blind = H.aim_into_floor
	if (isliving(target))
		aim = storey_of(target)
		// A plane in the sky is hit through her shadow (aircraft_damage.dm), not by crossing storeys.
		if (aim == AIRCRAFT_SKY_STOREY)
			aim = loft_storey
	else if (blind)
		// Aimed into the floor or ceiling: whatever the click lands on there
		// (a laid floor, a rug, a chair) only marks the spot.
		aim = loft_storey_beside(targloc, loft_storey, blind)
	else if (istype(target, /obj/structure/loft) || isturf(target))
		if (istype(target, /obj/structure/loft))
			var/obj/structure/loft/P = target
			aim = P.storey
		else if (loft_storey > 0 && !loft_at(targloc, loft_storey))
			// From the loft, a bare spot of the room below is the room.
			aim = 0
	else
		aim = storey_of(target)
		if (aim == AIRCRAFT_SKY_STOREY)
			aim = loft_storey
	loft_aim_storey = aim
	if (aim != loft_storey)
		loft_cross_turf = targloc
	return !!loft_cross_turf

/// Works out this shot's storey on entering T. Returns TRUE when it stopped there.
/obj/item/projectile/proc/loft_shot_enter(turf/T)
	if (loft_cross_turf && T == loft_cross_turf && loft_storey != loft_aim_storey)
		loft_shot_cross(T)
		return TRUE
	if (!loft_storey || T == starting)
		return FALSE
	var/obj/structure/loft/P = loft_at(T, loft_storey)
	if (!P)
		if (loft_storey < 0)
			// Out of the crawlspace: into the earth.
			permutated += T
			on_impact(T)
			if (!QDELETED(src))
				qdel(src)
			return TRUE
		// Fragments stay at the height where the burst started.
		if (is_shrapnel)
			return FALSE
		// Off the loft's floor, out over the room.
		loft_item_storey = 0
		return FALSE
	// A wall stands on its storey's floor: both are on the tile.
	if ((P.blocks || loft_wall_on(T, loft_storey)) && !loft_shot_boards(T, P))
		return TRUE
	return FALSE

// A storey floor is a z-level floor: no shot crosses between z-levels except
// down through open space (storey_fire.dm), so boards, stone or metal stop it.
/// Stops this shot at the boards of loft piece P on T. Returns FALSE (it is gone).
/obj/item/projectile/proc/loft_shot_boards(turf/T, obj/structure/loft/P)
	permutated += T
	playsound(T, "woodfootsteps", 20, TRUE)
	on_impact(T)
	if (!QDELETED(src))
		qdel(src)
	return FALSE

/// Returns TRUE when this shot hit someone on storey on T (it is gone then).
/obj/item/projectile/proc/loft_shot_hit_storey(turf/T, storey)
	var/firer_dist = starting ? get_dist(starting, T) : 0
	var/list/order = list()
	if (isliving(original) && get_turf(original) == T)
		order += original
	for (var/mob/living/L in T)
		order |= L
	for (var/mob/living/L in order)
		if (L == firer || L.stat == DEAD || storey_of(L) != storey)
			continue
		L.pre_bullet_act(src)
		if (attack_mob(L, firer_dist))
			bumped = TRUE
			on_impact(L, FALSE)
			if (!QDELETED(src))
				qdel(src)
			return TRUE
	return FALSE

// Floor by floor: from the loft down through its boards into the room, then
// through the room's boards into the crawlspace, or back up. Anyone standing
// on a storey the shot passes through on that tile may take it on the way.
/// Takes this shot from its storey into the one it was aimed at on T, floor by floor, and hits whoever is there.
/obj/item/projectile/proc/loft_shot_cross(turf/T)
	permutated |= T
	loft_cross_turf = null
	var/dest = loft_aim_storey
	if (isturf(loc) && loc != T)
		forceMove(T)
	var/way = dest > loft_storey ? 1 : -1
	while (loft_storey != dest)
		var/from = loft_storey
		var/next = from + way
		// The floor between from and next is the boards of the storey above.
		var/upper = max(from, next)
		var/obj/structure/loft/P = loft_at(T, upper > 0 ? upper : min(from, next))
		// Only open loft floor lets it through, as open space does between z-levels.
		var/free = storey_open_above(T, min(from, next))
		if (upper < 1 && !P)
			// No space under the floor here: the shot goes into the earth.
			permutated += T
			on_impact(T)
			if (!QDELETED(src))
				qdel(src)
			return
		if (!free && !loft_shot_boards(T, P))
			return
		loft_storey = next
		if (loft_shot_hit_storey(T, next))
			return
	on_impact(T)
	if (!QDELETED(src))
		qdel(src)

/// Returns TRUE when this shot can strike AM where it ends: FALSE for people and things on another storey.
/obj/item/projectile/proc/loft_shot_reaches(atom/movable/AM)
	// Up in the sky storey only her shadow is hit, by chance (aircraft_damage.dm).
	if (AM.aloft_in && aloft_aboard(AM))
		return FALSE
	if (isliving(AM))
		var/mob/living/L = AM
		return !(loft_storey || L.loft_floor) || storey_of(L) == loft_storey
	if (isobj(AM) && is_shrapnel)
		return !istype(AM, /obj/structure/loft) && storey_of(AM) == loft_storey
	if (isobj(AM) && (loft_storey || AM.invisibility))
		return !loft_shot_passes(AM)
	return TRUE

/// Returns TRUE when this shot, on its storey, passes by O on another storey (or O is part of a loft).
/obj/item/projectile/proc/loft_shot_passes(obj/O)
	if (istype(O, /obj/structure/loft))
		return TRUE
	// Built on a storey (a table, an unfinished wall), it stands over or under the room.
	if (!loft_storey && !isitem(O) && !O.storey_fitting)
		return FALSE
	return storey_of(O) != loft_storey

// The person's loft floor; on /mob so movement can test it cheaply.
/mob/var/tmp/obj/structure/loft/loft_floor = null
/mob/living/human/var/tmp/loft_old_layer = null
// TRUE while the loft added KEEP_TOGETHER to this person's appearance_flags.
/mob/living/human/var/tmp/loft_kept_together = FALSE
/mob/living/human/var/tmp/loft_moved_at = 0
/mob/living/human/var/tmp/loft_warned_at = 0
// The stairs tile this person is coming onto, while the climb waits for them.
/mob/living/human/var/tmp/turf/loft_stairs_watch = null
/mob/living/var/tmp/obj/effect/loft_tread/loft_tread = null // owned
/mob/living/human/var/tmp/obj/screen/loft_label/loft_label = null // owned
// Saved so a loft item stays up there over a save.
/obj/item/var/loft_item = FALSE
/obj/item/var/loft_item_storey = 0

// The loft state itself is never saved; loft_saved_storey keeps the storey a
// person was on, and a restored person wakes back up there (loft_wake_on) when
// the floor is still there and free, or downstairs otherwise.
/mob/living/human/var/loft_saved_storey = 0
// The storey a restored person could not wake on, its floor not being there yet.
/mob/living/human/var/tmp/loft_wake_missed = 0

/mob/living/human/before_save()
	storey_climb_settle() // or the look of the storey they are leaving would be saved
	. = ..()
	loft_saved_storey = loft_floor ? loft_floor.storey : 0

/mob/living/human/after_load()
	. = ..()
	var/storey = loft_saved_storey
	loft_saved_storey = 0
	// A buried place is laid again after the people are back (persistence/buried_sites.dm): it puts them down there.
	loft_wake_missed = loft_wake_on(storey) ? 0 : storey
	if (isturf(loc))
		npc_spatial_index_mob(src)

/// Puts this human on storey (0: the ground) on their own tile at once, with no climb; clears stale loft state left by a save. Returns TRUE when they are up there.
/mob/living/human/proc/loft_wake_on(storey)
	// A restored drawing flag is the loft's own, not the person's.
	if (!loft_kept_together && !creature_depth_hidden && (appearance_flags & KEEP_TOGETHER) && !(initial(appearance_flags) & KEEP_TOGETHER) && (layer == LOFT_WALKER_LAYER || storey_from_hide_level(invisibility)))
		loft_kept_together = TRUE
	if (loft_floor && (QDELETED(loft_floor) || get_turf(loft_floor) != loc || loft_floor.storey != storey))
		loft_leave(null, "moved")
	if (loft_floor)
		return TRUE
	var/obj/structure/loft/L = (storey && isturf(loc)) ? loft_walkable(loc, src, storey) : null
	if (!L)
		loft_check()
		return FALSE
	loft_land_on(L)
	return TRUE

/// Puts this human on loft floor L on their own tile at once, with no climb and no crowd check (a fall lands on whoever is there).
/mob/living/human/proc/loft_land_on(obj/structure/loft/L)
	storey_climb_end()
	loft_floor = L
	loft_moved_at = world.time
	if (isnull(loft_old_layer))
		loft_old_layer = creature_depth_true_layer(src) == LOFT_WALKER_LAYER ? initial(layer) : creature_depth_true_layer(src)
	creature_depth_set_layer(LOFT_WALKER_LAYER)
	invisibility = L.hide_level
	loft_draw_together()
	loft_cues_show()
	loft_refresh_sight()
	L.storey_stepped(src)

/mob/living/human/persistence_runtime_var(key)
	return key == "loft_floor" || key == "loft_old_layer" || key == "loft_kept_together" || key == "loft_moved_at" || key == "loft_warned_at" || key == "loft_stairs_watch" || key == "loft_tread" || key == "loft_label" || key == "loft_wall_blanks" || key == "loft_wall_faces" || key == "loft_under_blanks" || key == "loft_under_seen" || key == "aim_into_floor" || key == "drop_asked" || key == "drop_asked_until" || key == "canopy_rope_tie_key" || ..()

// A tile can hold a loft over the room and a crawlspace under it: give the
// storey to ask about one of them (null: whichever piece comes first).
/// Returns the loft floor or wall on T on storey (any storey when null), or null.
/proc/loft_at(turf/T, storey = null)
	if (!T)
		return null
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && (isnull(storey) || L.storey == storey))
			return L
	return null

/// Returns the loft floor someone may step onto at T on storey (any when null), or null. mover is left out of the crowd check.
/proc/loft_walkable(turf/T, mob/mover = null, storey = null)
	if (!T)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || (!isnull(storey) && L.storey != storey))
			continue
		if (L.blocks)
			return null
		floor = L
	if (!floor)
		return null
	// Someone standing there blocks the way, as on the ground; a body lying
	// there, or a small animal that never blocks anyone, is stepped over.
	for (var/mob/living/M in T)
		if (M != mover && M.loft_floor && M.loc == T && M.loft_floor.storey == floor.storey && M.density && !M.lying && !M.prone)
			return null
	// A table or a shut chest built up there (storey_fittings.dm).
	if (storey_fitting_blocks(T, floor.storey))
		return null
	return floor

/// Returns TRUE when a diagonal step from here in direct on storey would squeeze between two walls standing corner to corner.
/proc/loft_corner_shut(turf/here, direct, storey)
	if (!(direct in cornerdirs))
		return FALSE
	return loft_wall_on(get_step(here, direct & (NORTH|SOUTH)), storey) && loft_wall_on(get_step(here, direct & (EAST|WEST)), storey)

/// Returns TRUE when a wall of storey stands on T.
/proc/loft_wall_on(turf/T, storey)
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.blocks && L.storey == storey)
			return TRUE
	return FALSE

/// Returns TRUE when A is up on a loft storey.
/proc/is_on_loft(atom/A)
	if (ismob(A))
		var/mob/M = A
		return !!M.loft_floor
	if (istype(A, /obj/structure/loft))
		return TRUE
	if (istype(A, /obj/item))
		var/obj/item/I = A
		if (isturf(I.loc))
			return I.loft_item
		// Inside a bag or held: on the storey of whatever holds it.
		var/atom/holder = I.loc
		while (holder && !isturf(holder.loc) && !ismob(holder))
			holder = holder.loc
		return holder ? is_on_loft(holder) : FALSE
	return FALSE

/// What the living see on M's storey; used by update_sight.
/proc/loft_see_invisible(mob/M)
	. = M && M.loft_floor ? M.loft_floor.hide_level : LOFT_INVISIBILITY
	// Crawling in an air duct: what is on the duct's storey (hvac_ducts.dm).
	if (M && istype(M.loc, /obj/structure/hvac_duct))
		. = hvac_duct_see_level(M.loc) || .
	// A wizard without a body: what is on the storey they drift along.
	if (M && istype(M.loc, /obj/structure/wizard_jaunt))
		. = storey_hide_level(storey_of_own(M)) || .
	// Aboard a dived submarine: her decks are hidden from the surface, not from her crew (naval/hull_sea_storeys.dm).
	if (M && M.aloft_in && length(sea_dived_hulls))
		. = max(., sea_dived_see_level(M))

/// Returns the storey A is on: 0 the room, 1 a loft over it, -1 a crawlspace under it.
/// Returns the storey a floor decal (blood and the like) lies on, by how hidden it is.
/proc/decal_storey(obj/effect/decal/D)
	return storey_from_hide_level(D.invisibility)

/// Lays decal D on storey (1 a loft, -1 a crawlspace or hold, and so on): seen only from there. Called from blood_splatter (blood.dm).
/proc/loft_decal_lay(obj/effect/decal/D, storey)
	if (!D || !storey)
		return
	D.invisibility = storey_hide_level(storey)
	if (storey > 0)
		// On the boards, under anything left up there.
		D.layer = LOFT_FLOOR_LAYER + 0.05

// The core's storey_of() (core/datums/places.dm) asks this through core_hooks(), about whatever
// stands on the tile: a held or stored thing is on its holder's storey.
/// Fast direct storey lookup bypassing core_hooks() dispatch for movables located on a turf (held or contained atoms fall through to storey_of()).
/proc/civ_storey_fast(atom/A)
	if (!A || isturf(A))
		return 0
	if (ismovable(A))
		var/atom/movable/AM = A
		if (isturf(AM.loc))
			if (AM.aloft_in && aloft_aboard(AM))
				return aloft_carrier_storey(AM.aloft_in)
			if (ismob(AM))
				var/mob/M = AM
				return M.loft_floor ? M.loft_floor.storey : 0
			if (isobj(AM))
				var/obj/F = AM
				if (istype(F, /obj/structure/loft))
					var/obj/structure/loft/P = F
					return P.storey
				if (F.storey_fitting && (istype(F, /obj/structure) || istype(F, /obj/machinery) || istype(F, /obj/effect/hull_gun_water) || istype(F, /obj/effect/flooding) || istype(F, /obj/effect/fire) || istype(F, /obj/effect/decal/cleanable)))
					return F.storey_fitting
				if (isitem(F))
					var/obj/item/I = F
					if (I.loft_item)
						return storey_from_hide_level(I.invisibility) || 1
			return 0
	return storey_of(A)

/// Returns the storey A, which stands on a tile, is on.
/proc/civ_storey_of(atom/A)
	// Aboard an aircraft in the sky (aircraft_surface_flight.dm).
	if (ismovable(A))
		var/atom/movable/AM = A
		if (AM.aloft_in && aloft_aboard(AM))
			return aloft_carrier_storey(AM.aloft_in)
	return storey_of_own(A)

// The storey A stands on within whatever carries it, the sky storey aside: a
// voyage packs an airship's upper deck by it (airship_voyage.dm).
/// Returns the storey A stands on, not counting the sky storey of an aircraft or airship it is aboard.
/proc/storey_of_own(atom/A)
	if (ismob(A))
		var/mob/M = A
		// Crawling in an air duct: the duct's storey (hvac_ducts.dm).
		if (istype(M.loc, /obj/structure/hvac_duct))
			var/obj/structure/hvac_duct/duct = M.loc
			return duct.storey_fitting
		// A wizard without a body: the storey they drift along (station_wizard/wizard_effects.dm).
		if (istype(M.loc, /obj/structure/wizard_jaunt))
			var/obj/structure/wizard_jaunt/jaunt = M.loc
			return jaunt.storey_fitting
		return M.loft_floor ? M.loft_floor.storey : 0
	if (istype(A, /obj/structure/loft))
		var/obj/structure/loft/P = A
		return P.storey
	// Furniture and machines built up there (storey_fittings.dm), a fire burning there (fire_storeys.dm) a shot's bubbles in the water (hull_gun.dm) and a hose along the floor (space/tank_transfer.dm).
	if (istype(A, /obj/structure) || istype(A, /obj/machinery) || istype(A, /obj/effect/hull_gun_water) || istype(A, /obj/effect/hose_line) || istype(A, /obj/effect/flooding) || istype(A, /obj/effect/fire) || istype(A, /obj/effect/decal/cleanable))
		var/obj/F = A
		return F.storey_fitting
	if (istype(A, /obj/item))
		var/obj/item/I = A
		if (isturf(I.loc))
			if (!I.loft_item)
				return 0
			return storey_from_hide_level(I.invisibility) || 1
		var/atom/holder = I.loc
		while (holder && !isturf(holder.loc) && !ismob(holder))
			holder = holder.loc
		return holder ? storey_of(holder) : 0
	return 0

/// Returns whether two objects occupy the same gameplay floor, including the deck within a flying craft.
/proc/storey_same_actual_floor(atom/movable/A, atom/movable/B)
	var/floor = storey_of(A)
	if (floor != storey_of(B))
		return FALSE
	if (floor != AIRCRAFT_SKY_STOREY && floor != SEA_DIVED_STOREY)
		return TRUE
	// A held or stored item stands on its holder's deck, not on a deck of its own.
	while (isitem(A) && ismovable(A.loc))
		A = A.loc
	while (isitem(B) && ismovable(B.loc))
		B = B.loc
	return A.aloft_in == B.aloft_in && storey_of_own(A) == storey_of_own(B)

// Under the sky: a loft floor or wall overhead keeps the weather off whoever is
// below it, even where no roof covers the tile (a loft open to the sky). The
// people up on such a loft are out in it. A crawlspace is always covered.
/// Returns TRUE when a storey above A's own covers it on A's tile.
/proc/storey_covered(atom/A)
	if (!length(loft_pieces) || !A || isturf(A) || isarea(A))
		return FALSE
	var/turf/T = get_turf(A)
	if (!T)
		return FALSE
	var/own = storey_of(A)
	if (own < 0)
		return TRUE
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey > own)
			return TRUE
	return FALSE

// TRUE when user cannot reach A because one of them is up on a loft and the
// other is not. The stairs are reachable from both storeys.
/// Returns TRUE when user and A are on different storeys of a loft.
/proc/loft_reach_blocked(mob/user, atom/A)
	if (!ismob(user) || !A || A == user)
		return FALSE
	if (istype(A, /obj/structure/loft_stairs))
		return FALSE
	return storey_of(user) != storey_of(A)

// The storey-aware half of in_range() and Adjacent(): TRUE when A and B are
// on different storeys of one tile area. Stairs belong to both ends; a turf
// is the ground of every storey (building there checks its own rules).
// storey_out_of_reach() is the core's (core/datums/places.dm).

// Storey connectors: the storey equivalents of the z-level primitives
// (HasAbove/HasBelow with open_space, z stairs and ladders, helpers.dm and
// open_space.dm). Between two real z-levels only open space or stairs/ladders
// let anything through; a floor is a floor. Between storeys the floor of the
// upper storey is the barrier: a loft piece of storey s+1 for s >= 0, the
// crawlspace piece itself (its floorboards) for s < 0. A tile with no such
// piece is open loft floor, the storey's open_space. storey_open_above(),
// storey_open_below() and storey_column_open() are the core's; it asks which
// floors there are through core_hooks() (code/datums/core_hooks_civ13.dm).

/// Returns TRUE when A and B are connected like adjacent z-levels: the same storey, either is loft stairs (they belong to both ends), or the floors between their storeys are open where A or B stands. Turfs are the ground of every storey. Range is left to the caller.
/proc/storey_connected(atom/A, atom/B)
	if (!length(loft_pieces))
		return TRUE
	// Like range, z-levels are left to the caller: a ghost that hears every level hears this one's ground storey plainly.
	var/turf/TA = get_turf(A)
	var/turf/TB = get_turf(B)
	if (!TA || !TB || TA.z != TB.z)
		return storey_of(A) == storey_of(B)
	return places_connected(A, B)

/// Returns TRUE when a storey floor stands between A and B with no connector: the inverse of storey_connected, for effect checks.
/proc/storey_blocks(atom/A, atom/B)
	if (!length(loft_pieces))
		return FALSE
	return !storey_connected(A, B)

// dview() for effect checks: the people and things of a storey are drawn at
// their storey's level and a plain dview() sees none of them, so an effect
// that asks who is in sight never found two people up on one floor or down in
// one cellar. This sees every storey; the caller checks the floor between
// with storey_blocks().
/// Returns what is in line of sight within range of center, people and things on every storey included.
/proc/storey_dview(range, atom/center)
	return dview(range, center, length(loft_pieces) ? STOREY_LAST_LEVEL : FALSE)

/// loft_reach_blocked with a message to the user.
/proc/loft_reach_refused(mob/user, atom/A)
	if (!loft_reach_blocked(user, A))
		return FALSE
	// Down in the earth, the ground of a tile not dug out on their storey is solid earth or rock (storey_cellars.dm).
	if (storey_earth_click(user, A))
		return TRUE
	var/mob/living/human/H = user
	if (istype(H) && H.grab_climb_down_edge(A)) // edge_climbing.dm
		return TRUE
	if (user.loft_floor)
		to_chat(user, SPAN_WARNING(user.loft_floor.reach_out_text))
	else
		var/obj/structure/loft/L = loft_at(get_turf(A), storey_of(A))
		to_chat(user, SPAN_WARNING(L ? L.reach_in_text : "You can't reach up there."))
	return TRUE

// Glides this person from where they stand to dest over time deciseconds,
// moving the camera with them so the view slides instead of cutting.
/// Moves this human to dest with a smooth glide of sprite and camera, or by climb, up or down stairs (storey_climbing.dm). step: they walk there, and their legs show it.
/mob/living/human/proc/loft_glide_to(turf/dest, time, datum/storey_climb/climb = null, step = FALSE)
	var/turf/start = get_turf(src)
	if (!dest || !start)
		return
	var/dx = (start.x - dest.x) * world.icon_size + step_x
	var/dy = (start.y - dest.y) * world.icon_size + step_y
	// The slide below draws the whole step. Dream Seeker would also move the
	// body a tick ahead on its own (animate_movement), which jerked each step.
	loft_slide_claim()
	forceMove(dest)
	step_x = 0
	step_y = 0
	if (loft_tread)
		loft_tread.follow(dest, dx, dy, climb ? 0 : time)
	// On a deck under way their tile is drawn at her offset (craft/vehicle_offset.dm).
	vehicle_offset_square_on_deck(src)
	dx -= step_x
	dy -= step_y
	if (climb)
		storey_climb_start(climb, dx, dy)
		return
	if (!time || (!dx && !dy))
		return
	if (step)
		if (!client)
			// As on the ground: the next step goes on from where this one is drawn, and the legs and arms move.
			human_tile_step_slide(-dx, -dy, time)
			return
		limb_moved(-dx, -dy, time) // before the slide, as a change of picture can cut one short
	loft_slide_draw(dx, dy, time)

/// Draws this human, who has just come to this tile from dx, dy pixels off, sliding here over time with their player's camera.
/mob/living/human/proc/loft_slide_draw(dx, dy, time)
	// In a craft's swing or a turned or tilted view it is drawn as a step on the ground is.
	if (step_lag_drawn(dx, dy, time))
		return
	var/base_x = pixel_x
	var/base_y = pixel_y
	pixel_x = base_x + dx
	pixel_y = base_y + dy
	animate(src, pixel_x = base_x, pixel_y = base_y, time = time)
	if (client && !looking && !client.pixel_x && !client.pixel_y)
		client.pixel_x = dx
		client.pixel_y = dy
		animate(client, pixel_x = 0, pixel_y = 0, time = time)

// TRUE while loft steps draw this human's movement themselves (loft_slide_claim).
/mob/living/human/var/tmp/loft_slide_claimed = FALSE
/// They still do until this world.time, wherever they stand.
/mob/living/human/var/tmp/loft_slide_kept = 0

/// Stops the client drawing this human's tile steps itself while loft steps slide them. Kept for their whole time on storeys, and for the next keep deciseconds. The client takes it a tick late, so it is claimed before the step that is drawn.
/mob/living/human/proc/loft_slide_claim(keep = 0)
	if (keep)
		loft_slide_kept = max(loft_slide_kept, world.time + keep)
	if (loft_slide_claimed)
		return
	loft_slide_claimed = TRUE
	animate_movement = NO_STEPS

/// Gives the client back its own drawing of this human's steps once they are off the storeys.
/mob/living/human/proc/loft_slide_release()
	if (!loft_slide_claimed || world.time < loft_slide_kept || (locate(/obj/structure/loft_stairs) in loc)) // any storey: their next step may be up them
		return
	loft_slide_claimed = FALSE
	if (!human_tile_slide_owned) // an NPC's steps are never the client's
		animate_movement = SLIDE_STEPS

// Worn clothes, hair and held things are overlays with layers of their own,
// set from the layer the person had when each was drawn (update_icons.dm), so
// raising the person's layer alone leaves them under the loft floor and the
// person looks undressed. KEEP_TOGETHER draws the person and their overlays as
// one picture at the person's layer.
/// Draws this human and their clothes as one picture while up on the loft.
/mob/living/human/proc/loft_draw_together()
	if (creature_depth_loose || !(limbs_grouped || (appearance_flags & KEEP_TOGETHER)))
		creature_depth_keep_together(TRUE)
		loft_kept_together = TRUE
	// In the real client KEEP_TOGETHER alone still left the clothes under the
	// boards: draw them again at the layer the person has up here. Hair and
	// what was drawn while depth images show the person float (below 0): those
	// go wherever the person is drawn.
	for (var/image/I in overlays_standing)
		if (I.layer >= 0 && I.layer < LOFT_FLOOR_LAYER)
			regenerate_icons(FALSE)
			break

/// Puts this human's drawing back as it was before the loft.
/mob/living/human/proc/loft_draw_apart()
	if (loft_kept_together)
		creature_depth_keep_together(FALSE)
		loft_kept_together = FALSE
	// Anything put on or taken in hand up there was drawn at the loft's layer.
	for (var/image/I in overlays_standing)
		if (I.layer >= LOFT_FLOOR_LAYER)
			regenerate_icons(FALSE)
			break

// For the room below, a figure overhead; for this person, a label on screen.
/// Shows the signs that this human is up on a loft, making them if needed.
/mob/living/human/proc/loft_cues_show()
	if (loft_floor && !loft_floor.walkers_seen_below())
		if (loft_tread)
			var/obj/effect/loft_tread/old = loft_tread
			loft_tread = null
			if (!QDELETED(old))
				qdel(old)
	else if (!loft_tread || QDELETED(loft_tread))
		loft_tread = new(get_turf(src))
		loft_tread.attach(src)
		GLOB.destroyed_event && GLOB.destroyed_event.register(src, loft_tread, /obj/effect/loft_tread/proc/walker_gone)
	if (!loft_label)
		loft_label = new
	if (loft_floor)
		loft_label.set_text(loft_floor.label_text)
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
	loft_wall_sight_update()
	loft_under_sight_update()
	if (looking)
		look_into_distance(src, FALSE)
	if (client && CIV13_GEOMETRIC_LOS_CORE)
		client.los_dirty = TRUE
		client.reconcile_geometric_los()
	storey_sight_arrived(src)
	// Onto another storey on the same tile: its own room (room_descriptions_storeys.dm).
	room_description_step() // room_descriptions.dm

/// Returns why this human cannot climb stairs S now, or null.
/mob/living/human/proc/loft_climb_refusal(obj/structure/loft_stairs/S)
	if (storey_of_own(src) != S.from_storey)
		return loft_floor ? "You are already up on the loft." : "These start higher up."
	if (climbed_tree || vehicle_deck)
		return "Get down first."
	if (stat || lying || resting || prone || weakened || stunned || paralysis || buckled || restrained())
		return "You can't climb right now."
	if (!isturf(loc) || get_turf(src) != get_turf(S))
		return "Stand on the stairs to climb them."
	if (!loft_walkable(S.top_turf(), src, S.storey))
		return loft_at(S.top_turf(), S.storey) ? "Something blocks the top of the stairs." : "The stairs lead up to nothing."
	// A shut trapdoor over them (storey_trapdoors.dm).
	var/lid = storey_trapdoor_lid_refusal(S, TRUE)
	if (lid)
		return lid
	return S.climb_refusal(src)

/// Climbs this human up stairs S onto the loft. Returns TRUE on success.
/mob/living/human/proc/loft_climb(obj/structure/loft_stairs/S)
	var/why = loft_climb_refusal(S)
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	return loft_board(loft_walkable(S.top_turf(), src, S.storey), S)

// Onto storey floor L: up stairs (loft_climb), by hand (hand_climbs.dm), or
// straight across from a hillside at its height (storey_building.dm).
/// Puts this human up on loft floor L, gliding onto its tile, or drawn as climb goes on. Returns TRUE.
/mob/living/human/proc/loft_board(obj/structure/loft/L, obj/structure/loft_stairs/via = null, datum/storey_climb/climb = null)
	if (!L)
		return FALSE
	// Up stairs or a ladder (loft_climb), what they pull comes along; boarded any other way, they let go.
	var/atom/movable/carry = via ? loft_carry_candidate(via) : null
	loft_let_go()
	storey_climb_end()
	if (via)
		climb = storey_climb_by(src, via, get_turf(L), TRUE, movement_delay())
	// From one storey to the next (a ladder up from a ship's upper deck).
	var/obj/structure/loft/was_on = loft_floor
	if (was_on)
		was_on.storey_left(src)
		if (!climb)
			invisibility = L.hide_level
	loft_floor = L
	loft_moved_at = world.time
	if (isnull(loft_old_layer))
		loft_old_layer = creature_depth_true_layer(src)
	creature_depth_set_layer(LOFT_WALKER_LAYER)
	loft_draw_together()
	stop_looking_up(TRUE)
	loft_cues_show()
	// The room below watches them go up the stairs before they pass out of sight.
	if (!climb)
		addtimer(CALLBACK(src, PROC_REF(loft_hide_from_below)), LOFT_STAIRS_GLIDE)
	loft_glide_to(get_turf(L), max(LOFT_STAIRS_GLIDE, movement_delay()), climb)
	loft_carry_along(carry, get_turf(L), L, climb)
	loft_refresh_sight()
	L.storey_stepped(src)
	if (!climb || climb.stairs_first) // not down by hand onto a lower one
		to_chat(src, SPAN_NOTICE(L.climb_text))
	return TRUE

// Grabs do not cross storeys: going up, down or off a storey lets go of what
// this person holds, and of whoever pulls or holds them. What they pull comes
// along up or down stairs and ladders (loft_carry_candidate); any other way
// off the storey lets go of it too.
/// Drops every pull and grab this human is part of, either way.
/mob/living/human/proc/loft_let_go()
	stop_pulling()
	if (pulledby)
		pulledby.stop_pulling()
	for (var/obj/item/weapon/grab/G in list(l_hand, r_hand))
		qdel(G)
	for (var/obj/item/weapon/grab/G in grabbed_by)
		qdel(G)

// What this person pulls comes with them up or down the stairs, as on the
// stairs between levels (edge_climbing.dm stairs_bring_load): people, animals,
// crates and loose items, but nothing that needs a hoist, nothing on wheels and,
// on a ladder, only people, small animals and loose items
// (lifting_machines.dm level_change_load_problem). So the wounded and the dead
// can be brought off a storey.
/// Returns what this human pulls that comes along on a change of storey by via (stairs or a ladder), or null after letting go of anything that can't.
// ladder: TRUE for a climb with no loft_stairs, such as a deck hatch shaft (orbit_decks.dm).
/mob/living/human/proc/loft_carry_candidate(obj/structure/loft_stairs/via = null, ladder = FALSE)
	var/atom/movable/load = pulling
	if (!load || QDELETED(load) || load.pulledby != src || load.anchored || !isturf(load.loc) || !isturf(loc) || load.z != z || get_dist(load, src) > 1 || storey_out_of_reach(src, load))
		return null
	var/problem = level_change_load_problem(load, ladder || (via && via.is_ladder()), 0, src)
	if (!problem)
		if (ismob(load))
			var/mob/M = load
			if (M.buckled)
				problem = "[M] is strapped in."
			else if (!ishuman(M) && !istype(M, /obj/item) && !istype(M, /mob/living/simple_animal))
				problem = "You can't bring \the [M] along."
		else if (isobj(load))
			var/obj/O = load
			if (O.buckled_mob)
				problem = "Someone is sitting in \the [O]."
			else if (!isitem(O) && !storey_fitting_type(O.type))
				problem = "\The [O] can't stand up on a storey."
	if (problem)
		to_chat(src, SPAN_WARNING("[problem] You let go of it."))
		return null
	return load

/// Brings load, pulled up or down the stairs, onto dest on floor (the ground when null), still pulled by this human. climb: the one this human is drawn in.
/mob/living/human/proc/loft_carry_along(atom/movable/load, turf/dest, obj/structure/loft/floor, datum/storey_climb/climb = null)
	if (!load || QDELETED(load) || !dest || !isturf(loc))
		return
	var/turf/was_at = load.loc
	var/was_seen = load.invisibility
	if (floor && QDELETED(floor))
		floor = null
	if (!persistence_movement_allowed(load, dest))
		to_chat(src, SPAN_WARNING("\The [load] can't come with you there. You let go of it."))
		return
	if (climb && !ismob(load))
		storey_climb_glide(load)
	if (ishuman(load))
		var/mob/living/human/C = load
		if (C.loft_floor)
			C.loft_leave(null, "moved")
		C.forceMove(dest)
		if (floor)
			C.loft_land_on(floor)
	else if (istype(load, /mob/living/simple_animal))
		var/mob/living/simple_animal/A = load
		if (A.loft_floor)
			A.npc_loft_leave(null)
		A.forceMove(dest)
		if (floor)
			A.npc_loft_land_on(floor)
	else if (isitem(load))
		var/obj/item/I = load
		I.forceMove(dest)
		if (floor)
			I.loft_item_put_up(floor.storey)
		else
			I.loft_item_lift()
	else if (isobj(load))
		var/obj/O = load
		O.forceMove(dest)
		O.storey_fitting_put(floor ? floor.storey : 0)
	else
		return
	if (climb)
		climb.bring(load, was_at, was_seen, src)
	storey_sight_arrived(load)
	SET_LAZY(pulling, load)
	SET_LAZY_ON(load, pulledby, src)

// Walking across a storey drags what this person pulls onto the tile they
// left, on the same storey (a person pulled gets that storey's floor), as on
// the ground. Anything not beside them on their storey is let go.
/// Drags AM, pulled by this human, to turf to_turf on this human's storey.
/mob/living/human/proc/loft_drag_pulled(atom/movable/AM, turf/to_turf)
	if (QDELETED(AM) || AM.pulledby != src || AM.anchored || !isturf(AM.loc) || AM.z != to_turf.z || get_dist(AM, to_turf) > 1 || storey_out_of_reach(src, AM))
		stop_pulling()
		return FALSE
	if (AM.loc == to_turf)
		return TRUE
	var/mob/living/human/H = ishuman(AM) ? AM : null
	// An animal led up the stairs (loft_carry_along) is led across the storey too.
	var/mob/living/simple_animal/led = istype(AM, /mob/living/simple_animal) ? AM : null
	if (ismob(AM) && !H && !led)
		stop_pulling()
		return FALSE
	if (H || led)
		var/mob/living/M = AM
		var/obj/structure/loft/floor = loft_walkable(to_turf, M, loft_floor.storey)
		if (!floor || M.buckled)
			stop_pulling()
			return FALSE
		M.loft_floor = floor
	if (H)
		H.loft_slide_claim() // drawn by loft_dragged_slide()
	AM.forceMove(to_turf)
	if (H)
		H.loft_moved_at = world.time
		H.loft_floor.storey_stepped(H)
	return TRUE

/// Draws the tile from from that this human was just pulled over on a storey as a slide over time, the time their puller's step takes.
/mob/living/human/proc/loft_dragged_slide(turf/from, time)
	if (!isturf(from) || !isturf(loc) || from.z != z)
		return
	var/dx = (from.x - x) * world.icon_size
	var/dy = (from.y - y) * world.icon_size
	if (client)
		loft_slide_draw(dx, dy, time)
	else
		human_tile_step_slide(-dx, -dy, time)

/// Hides this human from the room below once they are up on the loft.
/mob/living/human/proc/loft_hide_from_below()
	if (loft_floor)
		invisibility = loft_floor.hide_level

// Back down stairs S toward the storey they start from: off the storey into
// the room (loft_leave), or onto the storey under it (a ladder down from a
// ship's second deck to her upper deck).
/// Takes this human down (or out through) stairs S. Returns TRUE when they went.
/mob/living/human/proc/loft_descend(obj/structure/loft_stairs/S)
	if (!loft_floor || !S)
		return FALSE
	if (!S.from_storey)
		loft_leave(get_turf(S), "stairs", S)
		return TRUE
	var/obj/structure/loft/L = loft_walkable(get_turf(S), src, S.from_storey)
	if (!L)
		to_chat(src, SPAN_WARNING("Something blocks the foot of \the [S]."))
		return FALSE
	var/obj/structure/loft/was_on = loft_floor
	var/atom/movable/carry = loft_carry_candidate(S)
	loft_let_go()
	storey_climb_end()
	var/datum/storey_climb/climb = storey_climb_by(src, S, get_turf(L), FALSE, movement_delay())
	was_on.storey_left(src)
	loft_floor = L
	if (!climb)
		invisibility = L.hide_level
	loft_moved_at = world.time
	loft_cues_show()
	loft_glide_to(get_turf(L), max(LOFT_STAIRS_GLIDE, movement_delay()), climb)
	loft_carry_along(carry, get_turf(L), L, climb)
	loft_refresh_sight()
	L.storey_stepped(src)
	to_chat(src, SPAN_NOTICE(was_on.leave_text))
	return TRUE

/// Draws this human as someone on the ground again, whom everybody there can see.
/mob/living/human/proc/loft_ground_look()
	creature_depth_set_layer(isnull(loft_old_layer) ? initial(layer) : loft_old_layer)
	loft_old_layer = null
	loft_draw_apart()
	invisibility = initial(invisibility)

// Down off the loft to dest (the stairs), or onto this tile when dest is null.
// how: "stairs", "fall" or "moved" (said nothing: moved off by other means).
/// Takes this human off the loft, to dest if given, drawn as climb goes on if they climb down by hand.
/mob/living/human/proc/loft_leave(turf/dest, how = "stairs", obj/structure/loft_stairs/via = null, datum/storey_climb/climb = null)
	if (!loft_floor)
		return
	var/obj/structure/loft/was_on = loft_floor
	var/atom/movable/carry = (how == "stairs" && via) ? loft_carry_candidate(via) : null
	loft_let_go()
	storey_climb_end()
	if (how == "stairs" && via)
		climb = storey_climb_by(src, via, dest, FALSE, movement_delay())
	loft_floor = null
	loft_moved_at = world.time
	if (!climb)
		loft_ground_look()
	loft_cues_clear()
	was_on.storey_left(src)
	if (dest && (dest != loc || climb))
		loft_glide_to(dest, max(LOFT_STAIRS_GLIDE, movement_delay()), climb)
	if (carry)
		loft_carry_along(carry, get_turf(src), null, climb)
	loft_refresh_sight()
	// A floor under the ground storey going (a cellar, a crawlspace) leaves them on the ground, with no fall.
	if (how == "fall" && was_on.storey < 0)
		return
	if (how == "fall")
		// Down to the next floor under them that holds, as a thing falling does (storey_fall_landing), or the ground.
		var/obj/structure/loft/landed = storey_fall_floor(get_turf(src), was_on.storey)
		if (landed)
			loft_land_on(landed)
			visible_message(SPAN_DANGER("[src] falls through from the storey above!"), SPAN_DANGER("The floor gives way and you fall to the storey below!"))
		else
			visible_message(SPAN_DANGER("[src] falls through from the loft above!"), SPAN_DANGER("The floor gives way and you fall to the room below!"))
		// The further the drop, the harder the landing.
		canopy_fall_impact(get_turf(src), landed ? landed.storey : 0, src)
		var/drop = max(1, was_on.storey - (landed ? landed.storey : 0))
		adjustBruteLoss(rand(3, 8) * drop)
		Weaken(2 * drop)
	else if (how == "stairs")
		to_chat(src, SPAN_NOTICE(was_on.leave_text))

// Loft boards are plain flooring: no snow, hills or terrain from the room below.
/// Returns the time one loft step in direct takes, paced as on the ground: walk, run, sprint or stealth, what is dragged, pace traits, and further on a diagonal.
/mob/living/human/proc/loft_step_delay(quote_only = FALSE, direct = 0)
	. = movement_delay()
	switch (m_intent)
		if ("run")
			// Running up here costs stamina as on the ground; spent, it is a walk.
			if (getStat("stamina") <= 0)
				if (quote_only)
					return loft_step_paced(. + get_walk_delay(), direct)
				to_chat(src, SPAN_WARNING("You're too tired to keep running."))
				m_intent = "walk"
				if (HUDneed.Find("m_intent"))
					var/obj/screen/intent/I = HUDneed["m_intent"]
					I.update_icon()
				. += get_walk_delay()
			else
				var/sprint_step = is_sprinting()
				var/cost = (sprint_step ? SPRINT_STAMINA_MULT : 1) * (find_trait("Flat Footed") ? 2 : 1)
				. += get_run_delay() / (sprint_step ? SPRINT_SPEED_MULT : 1) / (quote_only ? running_effort_quote(cost) : pay_running_effort(cost))
				if (sprint_step && !quote_only)
					sprint_stamina_check()
		if ("walk")
			. += get_walk_delay()
		if ("stealth")
			. += get_stealth_delay()
	return loft_step_paced(., direct)

/// Returns delay, the bare time of a loft step in direct, with the floor, what is dragged, pace traits and a diagonal's length counted (as /client/Move does on the ground).
/mob/living/human/proc/loft_step_paced(delay, direct = 0)
	. = delay
	if (loft_floor)
		. += loft_floor.step_slowdown
	if (ismob(pulling))
		. += 1.25 * pull_drag_mult()
	else if (istype(pulling, /obj/structure))
		var/obj/structure/dragged = pulling
		. += dragged.drag_delay(src) * pull_drag_mult()
	. /= max(0.1, movement_check_speed_mult())
	if (direct in cornerdirs)
		. *= ROOT2_FAST

// A movement key while on a loft: walk across it, or down the stairs.
/// Moves this human one step in direct across the loft. Returns TRUE if they moved.
// delay: the step's time if the caller worked it out already (running costs stamina once per step).
/mob/living/human/proc/loft_step(direct, delay = null)
	// Stunned or held down: no steps, here as on the ground.
	if (!canmove)
		return FALSE
	// A firm grip on your hand keeps you beside whoever holds it (grab_hand_hold.dm).
	var/turf/want = get_step(get_turf(src), direct)
	var/mob/firm_holder = want ? hand_hold_leash_blocks(want) : null
	if (firm_holder)
		if (world.time >= next_cannotmove_message)
			to_chat(src, SPAN_WARNING("[firm_holder] has a firm grip on your hand! Resist to pull free."))
			next_cannotmove_message = world.time + 10
		return FALSE
	var/turf/here = get_turf(src)
	var/turf/dest = get_step(here, direct)
	set_dir(direct) // turns the limbs too
	if (!dest)
		return FALSE
	for (var/obj/structure/loft_stairs/S in dest)
		if (S.top_turf() != here || S.storey != loft_floor.storey)
			continue
		var/why = storey_trapdoor_lid_refusal(S, FALSE) || S.descent_refusal(src)
		if (why)
			if (world.time >= loft_warned_at + 20)
				loft_warned_at = world.time
				to_chat(src, SPAN_WARNING(why))
			return FALSE
		return loft_descend(S)
	// Under the water, the water ahead is laid as it is reached (storey_sea_diving.dm),
	// also stepping out of a rock gallery that opens onto it.
	if (loft_floor.storey < 0 && (istype(loft_floor, /obj/structure/loft/sea_water) || loft_floor.earth_bound))
		sea_storey_piece(dest, loft_floor.storey)
	// A shut door or a railing on this storey's tile edge (storey_fittings.dm).
	var/edge_blocked = storey_fitting_edge_blocks(here, dest, loft_floor.storey) || loft_corner_shut(here, direct, loft_floor.storey)
	var/obj/structure/loft/L = edge_blocked ? null : loft_walkable(dest, src, loft_floor.storey)
	// From the water onto a dived hull's deck only through a lock-out door (naval/hull_lockout.dm), which boards her.
	// Water left lying where her hull now is counts as her (hull_sea_storeys.dm, sea_dived_holds_storey).
	if (L && istype(loft_floor, /obj/structure/loft/sea_water) && !aloft_in && sea_dived_ledger_at(dest) && (!istype(L, /obj/structure/loft/sea_water) || sea_dived_holds_storey(dest, L.storey)))
		if (sea_lockout_cross(here, dest))
			return TRUE
		L = null
	// A cart blocks foot traffic but can be hand-pushed along this floor's rails.
	if (!L && !edge_blocked)
		for (var/obj/structure/trains/storage/miningcart/C in dest)
			if (!QDELETED(C) && storey_same_actual_floor(src, C) && C.freight_lift_push(src, direct))
				return FALSE
	if (L)
		var/atom/movable/dragged = pulling
		loft_floor = L
		var/step_time = max(1, isnull(delay) ? loft_step_delay() : delay)
		loft_glide_to(dest, step_time, step = TRUE)
		if (dragged)
			var/turf/dragged_from = dragged.loc
			// It moves by forceMove, which Dream Seeker draws as a jump of a whole tile.
			if (loft_drag_pulled(dragged, here) && dragged.loc != dragged_from)
				if (ishuman(dragged))
					var/mob/living/human/hauled = dragged
					hauled.loft_dragged_slide(dragged_from, step_time)
				else
					human_tile_drag_slide(dragged, dragged_from, step_time)
		// Their step can be heard faintly through boards, without revealing its tile.
		if (m_intent != "stealth" && m_intent != "proning" && !carried_by_vehicle())
			playsound(dest, "woodfootsteps", L.step_volume, TRUE, footstep_storey = L.storey)
		L.storey_stepped(src)
		// The dark of a rock storey follows the step as the body slides (storey_rock_sight.dm).
		rock_dark_fade = step_time
		loft_wall_sight_update()
		rock_dark_fade = 0
		loft_under_sight_update()
		storey_dug_water_update() // storey_dug_water.dm
		// Onto built stairs up to the next storey, the way they climb (storey_building.dm).
		storey_stairs_walked_onto(dest, direct, step_time)
		return TRUE
	// Through a docking collar onto a dived submarine (storey_sea_habitats.dm).
	if (habitat_storey_dock_cross(here, dest))
		return TRUE
	// Out of the water onto a hull lying on the bottom (storey_sea_works.dm).
	if (sea_wreck_cross(here, dest))
		return TRUE
	// Through an open lock-out door of a dived hull, either way (naval/hull_lockout.dm).
	if (!edge_blocked && sea_lockout_cross(here, dest))
		return TRUE
	// Off the storey's edge onto a hillside at its height (storey_building.dm).
	if (storey_step_off_to_hill(here, dest, delay))
		return TRUE
	// Out of a broken window, and down (window_drop.dm).
	var/turf/outside = window_way_out(direct)
	if (outside)
		return window_drop_step(outside)
	// Walking into a shut door on this storey tries to open it, matching ground-floor Bumped().
	var/back_dir = reverse_dir[direct]
	for (var/obj/structure/simple_door/D in here)
		if (D.storey_fitting == loft_floor.storey && D.density && !D.state && (D.flags & ON_BORDER) && (D.dir & direct))
			D.Bumped(src)
			return FALSE
	for (var/obj/structure/simple_door/D in dest)
		if (D.storey_fitting == loft_floor.storey && D.density && !D.state && (!(D.flags & ON_BORDER) || (D.dir & back_dir)))
			D.Bumped(src)
			return FALSE
	if (world.time >= loft_warned_at + 20)
		loft_warned_at = world.time
		var/obj/structure/loft/on = loft_floor
		to_chat(src, SPAN_WARNING(loft_at(dest, on.storey) ? "Something blocks the way." : on.edge_text))
	return FALSE

// Once per Life tick while on a loft.
/// Keeps this human's loft state right, dropping them to the room below if the loft went.
/mob/living/human/proc/loft_check()
	if (!loft_floor)
		if (storey_climb_due || storey_climb_now())
			return // still on the way down, as players see it
		loft_slide_release()
		if (loft_tread || loft_label)
			loft_cues_clear()
		if (loft_wall_blanks && !storey_remote_watched)
			loft_wall_sight_clear()
		rock_storey_sight_update() // storey_rock_sight.dm: clears the dark of a rock storey
		if (dug_water_images || dug_water_key)
			storey_dug_water_clear()
		if (client && length(sea_dived_hulls) && sea_dived_hidden(src))
			loft_under_sight_update() // her other decks, aboard a dived submarine (naval/hull_sea_storeys.dm)
		else if (loft_under_blanks && !storey_hill_peek_storey && !storey_remote_watched)
			if (!galleries_seen())
				loft_under_sight_clear()
		if (storey_from_hide_level(invisibility) && !sea_dived_hidden(src))
			invisibility = initial(invisibility)
		if (creature_depth_true_layer(src) == LOFT_WALKER_LAYER)
			creature_depth_set_layer(isnull(loft_old_layer) ? initial(layer) : loft_old_layer)
		loft_old_layer = null
		if (loft_kept_together)
			loft_draw_apart()
		return
	if (QDELETED(loft_floor) || get_turf(loft_floor) != loc || !isturf(loc))
		// Shoved or knocked a tile along their storey: still on it where its
		// floor runs, over the edge where it doesn't (throw_land_storey). A
		// throw in flight lands first.
		if (!QDELETED(loft_floor) && isturf(loc) && !throwing)
			var/turf/was_at = get_turf(loft_floor)
			if (was_at && was_at.z == z && get_dist(was_at, loc) <= 1)
				throw_land_storey(loc)
				if (!loft_floor)
					return
				if (get_turf(loft_floor) == loc)
					return
		// The floor went (fall), or they were moved off it some other way.
		loft_leave(null, QDELETED(loft_floor) ? "fall" : "moved")
		return
	if (invisibility != loft_floor.hide_level && world.time >= loft_moved_at + LOFT_STAIRS_GLIDE && !storey_climb_due)
		invisibility = loft_floor.hide_level
	creature_depth_set_layer(LOFT_WALKER_LAYER + crowd_lift())
	// Before their first step, since the client takes the setting a tick late.
	loft_slide_claim()
	loft_draw_together()
	if (see_invisible < loft_floor.hide_level)
		update_sight()
	// A lost figure or a client that came back gets its signs again.
	var/wants_tread = loft_floor.walkers_seen_below()
	if ((wants_tread ? (!loft_tread || QDELETED(loft_tread)) : !!loft_tread) || !loft_label || (client && !(loft_label in client.screen)))
		loft_cues_show()
	// Clothes, facing or posture changed since the last step, or it strayed.
	if (loft_tread)
		if (loft_tread.loc != loc)
			loft_tread.follow(loc)
		else
			loft_tread.refresh()
			loft_tread.sight_update()
	// Water standing on the storey (storey_water.dm).
	storey_water_tick(src, loft_floor)
	loft_floor.storey_tick(src)
	loft_wall_sight_update()
	loft_under_sight_update()
	storey_dug_water_update() // storey_dug_water.dm

// Walking onto loft stairs the way they climb takes you up, just after the
// step that brought you there finishes. Called from turf/Entered.
//
// A body gliding by pixels touches the stairs' tile (turf/Entered, once, at the
// first overlap, from whichever side) some ticks before it stands on it, so the
// climb waits for the body to come onto the tile and judges the way it came
// then. A whole-tile step is on the tile at once.
/// Returns TRUE when someone steers H: a player, or an agent character (agent_characters.dm).
/proc/loft_walker_driven(mob/living/human/H)
	return H.client || agent_character_for(H)

/// Climbs H up loft stairs on T when they walk onto them from OL the way they climb.
/proc/loft_stairs_step_on(mob/living/human/H, turf/T, atom/OL)
	loft_sight_moved(H, T)
	if (H.loft_floor || H.loft_stairs_watch == T || !loft_walker_driven(H) || H.stat || H.lying || H.buckled || !isturf(OL) || OL.z != T.z)
		return
	// Stairs from a storey up there (storey_building.dm) are not climbed from the room.
	for (var/obj/structure/loft_stairs/S in T)
		if (S.walk_on_climbs && !S.from_storey)
			loft_climb_later(H, T, S, OL)
			return

/// Climbs H up loft stairs S once they stand on T, having come from the foot of the stairs.
/proc/loft_climb_later(mob/living/human/H, turf/T, obj/structure/loft_stairs/S, turf/from)
	set waitfor = FALSE
	H.loft_stairs_watch = T
	sleep(0)
	while (H && loft_walker_driven(H) && !QDELETED(S) && !H.loft_floor && H.loc != T && (T in H.locs))
		from = H.loc
		sleep(world.tick_lag)
	if (!H)
		return
	H.loft_stairs_watch = null
	if (H.loc == T && !QDELETED(S) && !H.loft_floor && isturf(from) && (get_dir(from, T) & S.dir) && world.time >= H.loft_moved_at + LOFT_REPEAT_DELAY)
		H.loft_climb(S)
		var/datum/agent_character/C = agent_character_for(H)
		if (C)
			C.next_action = max(C.next_action, world.time + H.storey_climb_left())

// Things put down on a loft stay up there: hidden from the room below and
// drawn on the loft floor. Picking them up brings them back to normal.
/// Keeps this item up on the loft when user puts it down there.
/obj/item/proc/loft_item_settle(mob/user)
	// Put down aboard an aircraft in the sky (aircraft_surface_flight.dm).
	if (aloft_item_settle(user))
		return
	// Put down where they stand, or on a table built up there (storey_fittings.dm).
	if (user && user.loft_floor && isturf(loc) && (loc == user.loc || storey_fitting_surface(loc, user.loft_floor.storey)))
		loft_item = TRUE
		loft_item_storey = user.loft_floor.storey
		invisibility = user.loft_floor.hide_level
		layer = LOFT_ITEM_LAYER
		// Let go of under the water, it sinks to the bottom (storey_sea_diving.dm).
		if (istype(user.loft_floor, /obj/structure/loft/sea_water))
			sea_storey_item_sink(src)
	else if (loft_item)
		loft_item_lift()

/// Keeps a piece split off this item on the same storey, including aboard an airborne craft.
/obj/item/proc/loft_item_copy_to(obj/item/rest)
	if (!rest)
		return
	if (aloft_aboard(src) && aloft_carrier_holds(aloft_in, rest))
		aloft_mark(rest, aloft_in)
	if (!loft_item)
		return
	rest.loft_item = TRUE
	rest.loft_item_storey = loft_item_storey || storey_from_hide_level(invisibility)
	rest.invisibility = invisibility
	rest.layer = LOFT_ITEM_LAYER

/// Puts this item up on storey (the first loft piece's on its tile when null), as if put down there.
/obj/item/proc/loft_item_put_up(storey = null)
	loft_item = TRUE
	storey_things_laid = TRUE // storey_world_queries.dm
	var/obj/structure/loft/under = loft_at(get_turf(src), storey)
	loft_item_storey = under ? under.storey : (storey || 1)
	invisibility = under ? under.hide_level : (storey ? storey_hide_level(storey) : LOFT_INVISIBILITY)
	layer = LOFT_ITEM_LAYER

/// Restores a loft or basement item's invisibility and layer after a world load.
/obj/item/proc/loft_item_loaded()
	if (!loft_item || !isturf(loc))
		return
	var/storey = loft_item_storey || storey_from_hide_level(invisibility)
	if (!storey)
		var/obj/structure/loft/L = loft_at(get_turf(src))
		storey = L ? L.storey : 1
	loft_item_put_up(storey)

/// Thrown, an atom keeps its storey where that storey's floor runs under where
/// it lands, and drops to the room below past the floor's edge.
/atom/movable/proc/throw_land_storey(turf/T)
	return

// A person thrown along a storey (a grab throw up on a loft) lands on that
// storey's floor where it runs under them, and falls past its edge. Without
// this the next loft_check found them off their old floor's tile and put them
// on the ground under the boards.
/mob/living/human/throw_land_storey(turf/T)
	if (!loft_floor || !isturf(loc) || !T)
		return
	if (!QDELETED(loft_floor) && get_turf(loft_floor) == loc)
		return
	var/obj/structure/loft/was_on = loft_floor
	var/obj/structure/loft/L = loft_walkable(loc, src, was_on.storey)
	if (L)
		loft_floor = L
		loft_moved_at = world.time
		L.storey_stepped(src)
		return
	loft_leave(null, was_on.storey > 0 ? "fall" : "moved")

/obj/item/throw_land_storey(turf/T)
	if (!loft_item || !isturf(loc) || !T)
		return
	if (!storey_fall_through(T))
		layer = LOFT_ITEM_LAYER

/// Over open loft floor (no boards under its storey on T) this item falls, as
/// over open_space between z-levels: mid-flight too, and down to the first
/// storey whose floor holds it. Returns TRUE when it fell.
/atom/movable/proc/storey_fall_through(turf/T)
	return FALSE

/obj/item/storey_fall_through(turf/T)
	if (!length(loft_pieces) || !loft_item || !T || (aloft_in && aloft_aboard(src)))
		return FALSE
	var/storey = storey_from_hide_level(invisibility) || 1
	if (storey <= 0 || !storey_open_below(T, storey))
		return FALSE
	var/to_storey = storey - 1
	while (to_storey > 0 && storey_open_below(T, to_storey))
		to_storey--
	if (to_storey > 0)
		loft_item_put_up(to_storey)
	else
		loft_item_lift()
	canopy_fall_impact(T, to_storey, src)
	return TRUE

/// Clears the loft state of this item when it is picked up.
/obj/item/proc/loft_item_lift()
	if (aloft_in)
		aloft_unmark(src)
	if (!loft_item)
		return
	loft_item = FALSE
	loft_item_storey = 0
	if (storey_from_hide_level(invisibility))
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
	client.free_view_pan(0, 0, LOFT_STAIRS_GLIDE, SINE_EASING | EASE_OUT)

//////// Admin demo ////////

// The see-through pictures go with their pieces; a stray one goes too.
/// Removes every loft piece within 8 tiles of origin. Returns how many pieces went.
/proc/loft_demo_remove(turf/origin)
	. = 0
	if (!origin)
		return
	for (var/atom/movable/A in range(8, origin))
		if (QDELETED(A))
			continue
		if (istype(A, /obj/effect/loft_ghost))
			qdel(A)
		else if (istype(A, /obj/structure/loft) || istype(A, /obj/structure/loft_stairs) || istype(A, /obj/effect/loft_shade) || istype(A, /obj/effect/loft_tread))
			qdel(A)
			.++

// Lays a demo loft north of the admin's mob: stairs on the next tile climbing
// north, a 7 by 4 loft floor beyond them walled on three sides, its south edge
// left open as a gallery over the room. Run it again to take it away.
/client/proc/loft_prototype_demo()
	set category = "Debug"
	set name = "Loft Prototype Demo"
	set desc = "Lays a demo loft (a storey with no z-level) north of you and a crawlspace south of you. If any loft piece is within 8 tiles, removes every such piece instead."
	if (!check_rights(R_DEBUG))
		return
	var/turf/origin = get_turf(mob)
	if (!origin)
		return
	var/removed = loft_demo_remove(origin)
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
					F.loft_ghost_show()
	// The open room in front of the gallery, darkened as seen from the loft.
	for (var/dx = -3 to 3)
		for (var/dy = -2 to 1)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (T)
				new /obj/effect/loft_shade(T)
	// Folding stairs at the east end of the gallery, let down.
	var/turf/fold_at = locate(origin.x + 2, origin.y + 1, origin.z)
	if (fold_at)
		var/obj/structure/loft_stairs/folding/FS = new(fold_at)
		FS.dir = NORTH
	// A crawlspace under the room's floor south of you, with a hatch into it.
	var/turf/hatch_at = locate(origin.x, origin.y - 3, origin.z)
	if (hatch_at)
		var/obj/structure/loft_stairs/hatch/HS = new(hatch_at)
		HS.dir = SOUTH
	for (var/dx = -2 to 2)
		for (var/dy = -6 to -4)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (T)
				new /obj/structure/loft/crawlspace(T)
	log_admin("[key_name(src)] laid a demo loft at [origin.x],[origin.y],[origin.z].")
	to_chat(src, SPAN_NOTICE("Laid a demo loft: walk north onto the stairs to go up (folding stairs to the east). A crawlspace lies south: stand on the floor hatch three tiles south and click it."))

#undef LOFT_INVISIBILITY
#undef STOREY_FIRST_LEVEL
#undef STOREY_OBSERVER_LEVEL
#undef STOREY_LAST_LEVEL
#undef LOFT_UNDER_INVISIBILITY
#undef LOFT_SIGHT_EDGE
#undef LOFT_SIGHT_RANGE
#undef LOFT_FLOOR_LAYER
#undef LOFT_WALL_LAYER
#undef LOFT_ITEM_LAYER
#undef LOFT_SHADE_LAYER
#undef LOFT_TREAD_LAYER
#undef LOFT_TREAD_ALPHA
#undef LOFT_TREAD_TINT
#undef LOFT_GHOST_LAYER
#undef LOFT_GHOST_ALPHA
#undef LOFT_REPEAT_DELAY
#undef LOFT_WALL_BLANK_LAYER
#undef LOFT_CRAWL_SIGHT
#undef LOFT_WALL_SIGHT_REFRESH
#undef LOFT_UNDER_SIGHT_REFRESH
#undef LOFT_UNDER_RESEND
#undef LOFT_UNDER_RESEND_BUSY
