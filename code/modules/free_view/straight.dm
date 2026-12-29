// Civ13 adapter for straight-plane 2.5D rendering (core/core/modules/free_view/straight.dm).
// Keeps Civ13's turned_view_hard client preference and /mob/living/step_lag_drawn() hook.

/datum/client_preference/turned_view_hard
	description = "Sharper picture while my view is turned, with rougher edges"
	key = "TURNED_VIEW_HARD"
	enabled_by_default = FALSE

/datum/client_preference/turned_view_hard/toggled(mob/preference_mob, enabled)
	preference_mob?.client?.free_view?.draw()

/// The last slide drawn for this body in a turned view: list(lag_x, lag_y, start, start_tod, time, rest_x, rest_y).
/mob/living/var/tmp/list/turned_slide = null

/// The slide this clientless body starts at the end of the tick in a turned view: list(lag_x, lag_y, time).
/mob/living/var/tmp/list/turned_slide_pending = null

// Two moves of one body in a tick, as a diagonal is, ran animate() twice, and Dream Seeker drew the first one's start on the last tile:
// the dead of Outbreak jumped most of a tile ahead at each diagonal. So the last slide of the tick is drawn at its end, as in a view with
// north up (human_tile_slide_queue). now draws it at once.
/mob/living/step_lag_drawn(lag_x, lag_y, time, now = FALSE)
	if (now)
		return turned_slide_drawn(lag_x, lag_y, time, ..(lag_x, lag_y, time))
	if (free_view_straights)
		straight_slide = list(lag_x, lag_y, world.time, time)
	var/datum/storey_climb/lift/ride = storey_climb ? lift_ride_of(src) : null
	if (ride)
		ride.stepped()
	if (!client && world.time >= craft_drawn_until && core_hooks().maps_turned())
		turned_slide_pending = list(lag_x, lag_y, time)
		LAZYINITLIST(human_tile_slides_pending)
		human_tile_slides_pending[src] = TRUE
		return TRUE
	return turned_slide_drawn(lag_x, lag_y, time, ..())

/// Notes the slide that step_lag_drawn has just drawn in a turned view, for a lunge that comes before it ends. Returns drawn.
/mob/living/proc/turned_slide_drawn(lag_x, lag_y, time, drawn)
	turned_slide = drawn && world.time >= craft_drawn_until ? list(lag_x, lag_y, world.time, world.timeofday, time, pixel_x, pixel_y) : null
	return drawn

// In a turned view a step's slide runs in pixel_x and pixel_y, as a lunge does. Dream Seeker drew a lunge over a running slide in one
// picture, held it for two ticks and took it back in one picture, and one relative to the slide (ANIMATION_RELATIVE) the same: whoever struck
// on arriving, as the dead do at a window, jumped 8 px. So the rest of the slide and the lunge are drawn as one track.
/mob/living/attack_lunge_draw(pixel_x_diff, pixel_y_diff)
	var/list/S = turned_slide
	turned_slide = null
	var/gone = S ? slide_elapsed(S[3], S[4]) : 0
	if (!S || gone >= S[5] || world.time < craft_drawn_until || !core_hooks().maps_turned())
		return ..()
	var/rest_x = S[6]
	var/rest_y = S[7]
	var/left = 1 - gone / S[5]
	var/out = max(0, 1 - (gone + 2) / S[5])
	var/back = max(0, 1 - (gone + 4) / S[5])
	pixel_x = rest_x + S[1] * left
	pixel_y = rest_y + S[2] * left
	animate(src, pixel_x = rest_x + S[1] * out + pixel_x_diff, pixel_y = rest_y + S[2] * out + pixel_y_diff, time = 2)
	animate(pixel_x = rest_x + S[1] * back, pixel_y = rest_y + S[2] * back, time = 2)
	if (back)
		animate(pixel_x = rest_x, pixel_y = rest_y, time = S[5] * back)

// The view holds a picture straight by a matrix for the place it stands at, and works that out anew over one tick after a move. Under a
// slide that runs longer the picture was thrown back by most of the way it had moved, and caught up: the rescue helicopter did it at each step.
/// Runs the picture of A, which isn't somebody, along with a slide it starts now: A has moved by x, y pixels, is drawn lag_x, lag_y pixels off its new place and gets there over time.
/datum/free_view/proc/straight_glide(atom/movable/A, x, y, lag_x, lag_y, time)
	var/list/pic = shown[A]
	if (!pic && !solids[A])
		return
	if (pic)
		// Where in its tile it is drawn has changed, and nothing else: the next look needn't make its picture anew, which would end the slide.
		pic[FREE_PIC_LOOK] = A.appearance
	if (!straight)
		return
	var/list/pictures = list()
	if (pic)
		pictures += pic[FREE_PIC_IMAGE]
	var/list/slide = free_view_screen_offset(lag_x, lag_y, quarter) + list(world.time, time)
	if (solids[A])
		LAZYSET(glides, "\ref[A]", slide + list(lag_x, lag_y))
		addtimer(CALLBACK(src, PROC_REF(glide_done), A), time, TIMER_UNIQUE | TIMER_OVERRIDE)
		for (var/list/piece as anything in solids[A][3])
			var/image/P = piece[1]
			P.layer = tilt_layer(A, piece[6], piece[5])
			pictures += P
	var/list/angles = leg_angles()
	if (angles.len > 1)
		return // the view itself is turning, and draws everything anew
	// The end of the tick needn't do it.
	var/list/at = free_view_place(A)
	for (var/image/I as anything in pictures)
		if (I.plane != tilt_plane)
			continue
		straight_shift(I, x, y, slide, angles, leg_each(angles))
		LAZYSET(straight_raised_at, I, at)
		LAZYSET(straight_since, A, at)
	if (pic)
		model_faces(A, pic, angles)
	var/shape = solids[A] && centre && raised_for == order_key() ? fv_solid_shape(A) : 0
	if (!shape)
		return
	// It turns its back to the wall beside its new tile as it sets off, not at some later look.
	var/list/fresh = list()
	var/list/gone = list()
	solid_look(A, shape, sides_seen(), solids, angles, leg_each(angles), raised_sets_for(angles), fresh, gone, FALSE)
	owner.images -= gone
	owner.images += fresh

/// "\ref" of furniture that slides now = list(lag across, lag up the screen, start, time, lag east, lag north). Lazy.
/datum/free_view/var/list/glides = null

/// Puts furniture that has slid to its new tile in the order of that tile.
/datum/free_view/proc/glide_done(atom/movable/A)
	var/key = "\ref[A]"
	var/list/glide = glides?[key]
	if (!glide || world.time < glide[3] + glide[4])
		return
	LAZYREMOVE(glides, key)
	if (QDELETED(A) || !owner || !solids[A])
		return
	for (var/list/piece as anything in solids[A][3])
		var/image/P = piece[1]
		P.layer = tilt_layer(A, piece[6], piece[5])

/// Returns how many rows nearer than its own tile A is, which slides there from a nearer one or, cornerwise, past one: that tile's floor, on an upper storey, would hide its foot.
/datum/free_view/proc/glide_rows(atom/A)
	var/list/glide = glides?["\ref[A]"]
	if (!glide || world.time >= glide[3] + glide[4])
		return 0
	var/s = sin(depth_bearing)
	var/c = cos(depth_bearing)
	. = order_rows_left(list(glide[5], glide[6]), s, c)
	if (glide[5] && glide[6])
		. = max(., order_rows_left(list(glide[5], 0), s, c), order_rows_left(list(0, glide[6]), s, c))

// What is drawn as a solid, such as a cupboard, gets new pictures for each tile it comes to, so its slide is given to those. A box stands at
// the front of its tile. When it turns to face another way it slides from the one place to the other as well.
/datum/free_view/civ13/solid_look(atom/A, shape, seen, list/kept, list/angles, each, list/sets, list/fresh, list/gone, reorder)
	var/list/glide = glides?["\ref[A]"]
	var/list/had = glide ? solids[A] : null
	var/list/was = had ? lid_place(had[3]) : null
	. = ..()
	if (!glide || !straight || angles.len > 1 || !kept[A] || kept[A] == had || world.time >= glide[3] + glide[4])
		return
	var/list/now = was ? lid_place(kept[A][3]) : null
	var/matrix/G = straight_grounds(angles)[1]
	var/list/off = straight_slide_off(glide.Copy(1, 5)) // a fifth would be a climb
	var/right = (G.a - 1) * off[1] + G.b * off[2] + (now ? was[1] - now[1] : 0)
	var/up = G.d * off[1] + (G.e - 1) * off[2] + (now ? was[2] - now[2] : 0)
	for (var/list/piece as anything in kept[A][3])
		var/image/I = piece[1]
		var/matrix/end = matrix(I.transform)
		var/matrix/start = matrix(end)
		start.Translate(right, up)
		I.transform = start
		animate(I, transform = end, time = glide[3] + glide[4] - world.time)
		if (fades[I])
			fade_run(I)

/// Returns where the middle of the first flat piece of pieces is drawn, as list(right, up), or null when there is none.
/datum/free_view/proc/lid_place(list/pieces)
	for (var/list/piece as anything in pieces)
		if (piece[4]) // it stands
			continue
		var/image/I = piece[1]
		var/matrix/M = matrix(I.transform)
		return list(M.c, M.f)

/// Does that for the seats and loads of vehicles, which stand here in pictures of their own. A vehicle rolls by pixels between her tile steps: without this her load ran ahead of her bed, by a third of a tile for each one she went up the screen.
/datum/free_view/proc/straight_loads(list/seen, list/angles, each)
	for (var/atom/movable/A as anything in vehicle_offset_riders)
		var/list/pic = shown[A]
		if (pic && pic[FREE_PIC_STANDS] && !straight_at[A] && straight_raised_moved(pic, seen))
			run_picture(A, pic, angles, each, list())
		if (beams[A] && straight_raised_moved(beams[A], seen))
			beam_run(A, beams[A][1], angles, each)
