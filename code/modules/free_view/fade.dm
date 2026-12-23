// Storeys that come and go in a tilted view.
//
// As the view turns or the player walks, other storeys stand before what they should see and are cut away (tilt.dm). What was
// drawn of one fades out, with its people, lamps and furniture, and what is drawn of one that comes back fades in.
//
// A picture that fades has a record in fades and goes on turning with the rest: run_shown() puts the fade beside the picture's
// own movement each time that starts anew. One that leaves stays where it was kept (shown, solids, creatures) until it is gone;
// the walls and floors of a tile have made way for others there, and are in leaving.

#define FADE_TIME 5 // deciseconds a storey takes to come or go
// Places in a fading picture's record.
#define FADE_FROM 1 // how opaque it was when that began,
#define FADE_TO 2 // and is at the end
#define FADE_START 3
#define FADE_END 4
#define FADE_LEAVES 5 // whether it is taken off the player then
#define FADE_BARED 6 // whether it no longer hides the thing it is of, which another picture does

/datum/free_view
	var/list/cuts_were = null // what cuts was at the look before this one
	var/list/fades = list() // picture = list(FADE_...)
	var/list/leaving = list() // picture = its raised piece, which its tile no longer has

/// Returns whether storey s of T was drawn at the last look and is cut away now (way -1), or the other way round (way 1).
/datum/free_view/proc/storey_moved(turf/T, s, way)
	if (tips || !T) // tipping has a fade of its own (tip.dm)
		return FALSE
	var/was = cuts_were?[T]
	if (isnull(was))
		return FALSE
	var/cut = tilt_cut(T)
	return (cut - was) * way > 0 && s >= min(was, cut)

/// Returns whether A, on tile T, comes or goes with a storey, as storey_moved() has it: that of its own tile, or of the wall beside it that it hangs on. What stands on the ground does neither.
/datum/free_view/proc/moves_with_storey(atom/A, turf/T, way)
	if (!reader || !isturf(T))
		return FALSE
	var/s = max(0, storey_of(A))
	if (storey_moved(T, s, way))
		return s || tilt_wall_light(A) || tilt_hang(A) || walled(T, 0)
	return tilt_wall_light(A) && storey_moved(get_step(T, A.dir), s, way)

/// Has picture I, just made and not yet run, come up slowly.
/datum/free_view/proc/fade_in(image/I)
	fades[I] = list(0, I.alpha, world.time, world.time + FADE_TIME, FALSE, FALSE)
	I.alpha = 0
	tilt_gather(I)

/// Has picture I, just made and not yet run, fade as the picture other does. I hides nothing.
/datum/free_view/proc/fade_along(image/I, image/other)
	var/list/F = fades[other].Copy()
	F[FADE_BARED] = FALSE
	fades[I] = F
	I.alpha = fade_now(F)

/// Has picture I, which the player has, fade to an opacity. leaves: it is taken off them after that.
/datum/free_view/proc/fade_to(image/I, opacity, leaves = FALSE)
	var/list/F = fades[I]
	var/bared = F?[FADE_BARED]
	if (bared && !leaves)
		I.override = TRUE
		bared = FALSE
	tilt_gather(I)
	fades[I] = list(F ? fade_now(F) : I.alpha, opacity, world.time, world.time + FADE_TIME, leaves, bared)
	if (!run_later)
		fade_run(I)

// What a wall is built of, or the picture of a floor, lies over the piece and is multiplied with it. While the piece is half
// see-through the client adds that to what is behind, which glares. So the piece is put together before it fades: as one picture,
// with the light on a copy of its face, or the light would colour the rest too. The client takes longer over such a picture.

/image/free_view_picture
	var/gathered = FALSE // whether its face is the first of its overlays now

/// Has raised piece I drawn as one picture, when something is multiplied with it.
/proc/tilt_gather(image/free_view_picture/I)
	if (!istype(I) || I.gathered || I.icon != 'icons/effects/tilt_ground.dmi')
		return
	var/laid = FALSE
	for (var/over in I.overlays)
		var/mutable_appearance/M = over
		if (M.blend_mode == BLEND_MULTIPLY)
			laid = TRUE
	if (!laid)
		return
	I.overlays = list(tilt_face(I, I.color)) + I.overlays.Copy()
	I.color = null
	I.appearance_flags |= KEEP_TOGETHER
	I.gathered = TRUE

/// Has it drawn in parts again.
/proc/tilt_part(image/free_view_picture/I)
	if (!istype(I) || !I.gathered)
		return
	var/colour = tilt_shade_of(I)
	I.overlays = tilt_laid(I)
	I.color = colour
	I.appearance_flags &= ~KEEP_TOGETHER
	I.gathered = FALSE

/// Returns a copy of the face of piece I in a colour.
/proc/tilt_face(image/I, colour)
	var/mutable_appearance/M = new
	M.icon = I.icon
	M.icon_state = I.icon_state
	M.color = colour
	M.appearance_flags = RESET_COLOR
	M.plane = FLOAT_PLANE
	M.layer = FLOAT_LAYER
	return M

/// Returns what lies on the face of piece I.
/proc/tilt_laid(image/free_view_picture/I)
	. = I.overlays.Copy()
	if (istype(I) && I.gathered)
		var/list/laid = .
		laid.Cut(1, 2)

/// Returns the colour of the face of piece I.
/proc/tilt_shade_of(image/free_view_picture/I)
	if (!istype(I) || !I.gathered)
		return I.color
	var/mutable_appearance/M = I.overlays[1]
	return M.color

/// Gives the face of piece I a colour.
/proc/tilt_shade(image/free_view_picture/I, colour)
	if (!istype(I) || !I.gathered)
		I.color = colour
	else
		I.overlays = list(tilt_face(I, colour)) + tilt_laid(I)

/// Returns how opaque a picture with record F is now.
/datum/free_view/proc/fade_now(list/F)
	return F[FADE_FROM] + (F[FADE_TO] - F[FADE_FROM]) * clamp((world.time - F[FADE_START]) / (F[FADE_END] - F[FADE_START]), 0, 1)

/// Begins or goes on with the fade of picture I, beside whatever else moves it.
/datum/free_view/proc/fade_run(image/I)
	var/list/F = fades[I]
	animate(I, alpha = F[FADE_TO], time = max(0, F[FADE_END] - world.time), flags = ANIMATION_PARALLEL)

/// Returns whether picture I is on its way out.
/datum/free_view/proc/fades_out(image/I)
	return !!fades[I]?[FADE_LEAVES]

/// Returns whether creature L is still drawn although it is hidden from the player: it goes with its storey.
/datum/free_view/proc/creature_leaves(mob/living/L)
	return creatures[L] && fades_out(creatures[L])

/// Returns the pictures this view draws A by now.
/datum/free_view/proc/pictures_of(atom/A)
	. = list()
	for (var/list/piece in solids[A]?[3])
		. += piece[1]
	if (shown[A])
		. += shown[A][FREE_PIC_IMAGE]
	if (beams[A])
		. += beams[A][1]

/// Keeps the pictures of A, on tile T, for as long as it fades out with its storey. Returns FALSE when it doesn't. kept and solid are the lists that this look makes of what is shown.
/datum/free_view/proc/let_leave(atom/A, turf/T, list/kept, list/solid)
	var/list/pic = shown[A]
	if (pic ? !pic[FREE_PIC_STANDS] : !solids[A])
		return FALSE
	var/list/pictures = pictures_of(A)
	if (!pictures.len || !fades_out(pictures[1]))
		if (!moves_with_storey(A, T, -1))
			return FALSE
		for (var/image/I as anything in pictures)
			fade_to(I, 0, TRUE)
			if (others[A] && I.override)
				// Of two pictures that hide the same thing the client draws one, and that is the blank which hall_hide() has just put there.
				I.override = FALSE
				fades[I][FADE_BARED] = TRUE
	if (pic)
		kept[A] = pic
	if (solids[A])
		solid[A] = solids[A]
	return TRUE

/// Has A stay after all if it was on its way out: its storey is back.
/datum/free_view/proc/let_stay(atom/A)
	for (var/image/I as anything in pictures_of(A))
		if (fades_out(I))
			fade_to(I, 255)

/// Has the people on the storeys that hall_hide() has just gone over come or go with those.
/datum/free_view/proc/fade_creatures(list/blanks)
	for (var/mob/living/L in creatures)
		var/image/I = creatures[L]
		if (!blanks?[L])
			if (fades_out(I))
				fade_to(I, 255)
		else if (!fades_out(I) && moves_with_storey(L, L.loc, -1))
			fade_to(I, 0, TRUE)

/// Sorts out what a tile had raised and what it has now, after more or less of it or of a tile beside it is cut away: the storeys that differ fade. A wall's side that a wall beside it covers again stays until that is whole. Pictures to take off the player at once go into gone. same: those that were kept. was: the storey the tile was cut from before.
/datum/free_view/proc/swap_pieces(list/had, list/pieces, list/same, was, cut, list/gone)
	var/list/slots = list()
	for (var/list/piece as anything in pieces)
		if (!piece[8] || same?[piece[1]])
			continue
		slots[jointext(piece.Copy(2, 7), ",")] = TRUE
		if (piece_fades(piece, was, cut))
			fade_in(piece[1])
	for (var/list/piece as anything in had)
		var/image/I = piece[1]
		if (same?[I])
			continue
		if (!piece[8] || slots[jointext(piece.Copy(2, 7), ",")])
			gone += I
			continue
		leaving[I] = piece
		fade_to(I, piece_fades(piece, was, cut) ? 0 : 255, TRUE)

/// Returns whether a raised piece comes or goes with a storey when its tile is cut from cut instead of was. The foot of a cut wall is part of the whole one, and shows at once.
/datum/free_view/proc/piece_fades(list/piece, was, cut)
	return !tips && !isnull(was) && was != cut && piece[6] >= min(was, cut) && (piece[2] == "top" || piece[2] == "laid" || piece[4] >= TILT_STOREY - TILT_DOOR)

/// Takes off the player what has faded away.
/datum/free_view/proc/fades_sweep()
	if (!fades.len)
		return
	var/list/gone = list()
	for (var/image/I as anything in fades.Copy())
		var/list/F = fades[I]
		if (world.time < F[FADE_END])
			continue
		fades -= I
		if (!F[FADE_LEAVES])
			tilt_part(I)
			continue
		gone += I
		var/atom/A = I.loc
		if (leaving[I])
			leaving -= I
			continue
		if (!A)
			continue
		if (creatures[A] == I)
			creatures -= A
			owner.creature_depth_shown -= A
		else if (shown[A] && shown[A][FREE_PIC_IMAGE] == I)
			shown -= A
		else
			solids -= A
		var/list/note = settled[A.loc]
		if (note)
			note -= A
	if (gone.len)
		owner.images -= gone

/// Forgets the fades of all but the pictures in kept (as in shown) and of people, when the rest are taken off the player.
/datum/free_view/proc/fades_clear(list/kept)
	if (owner && leaving.len)
		var/list/gone = list()
		for (var/image/I as anything in leaving)
			gone += I
		owner.images -= gone
	leaving = list()
	for (var/image/I as anything in fades.Copy())
		var/atom/A = I.loc
		if (!A || !(creatures[A] == I || (kept[A] && kept[A][FREE_PIC_IMAGE] == I)))
			fades -= I
