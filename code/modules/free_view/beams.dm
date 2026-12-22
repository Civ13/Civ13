// Light thrown by a lamp, on a turned view. The lamp stands and is drawn upright like
// everything else, but its light falls on a spot of the floor: so the light lies on the map
// and turns with it, while its near end stays on the lamp.
//
// The light hangs in the lamp's vis_contents, and a picture that takes the lamp's place does
// not hide what hangs there. So a lamp has its light twice: the one everybody sees, and a
// spare that only these pictures show. For this player the first is hidden.

/// Returns the lights this thing throws across the floor as list(the picture everybody sees, a spare of the whole light that hangs nowhere), or null.
/atom/proc/view_beam()
	return null

/// Returns where that light starts on the picture of this thing seen from shown: list(pixels right, pixels up) of its tile's middle.
/atom/proc/view_beam_start(shown)
	return list(0, 0)

/datum/free_view
	var/list/beams = list() // thing = list(this player's picture of the light it throws, the picture that hides the one everybody sees, the spare)
	var/list/lamps_due = list() // things that throw light, whose picture was made since the last beams_update()

/// Brings the pictures of thrown light in line with the things now shown.
/datum/free_view/proc/beams_update()
	if (!owner)
		return
	var/list/kept = list()
	var/list/gone = list()
	for (var/atom/A as anything in beams)
		var/list/pair = shown[A] ? A.view_beam() : null
		if (pair && pair[2] == beams[A][3])
			kept[A] = beams[A]
		else
			gone += beams[A][1]
			gone += beams[A][2]
	beams = kept
	if (gone.len)
		owner.images -= gone
	for (var/atom/A as anything in lamps_due)
		if (shown[A] && !beams[A])
			take_beam(A)
	lamps_due.Cut()

/// Takes up the light A throws.
/datum/free_view/proc/take_beam(atom/A)
	var/list/pair = A.view_beam()
	if (!pair)
		return
	var/image/I = image('icons/effects/effects.dmi', A, "nothing")
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA
	I.vis_contents += pair[2]
	var/image/none = image(null, pair[1])
	none.override = TRUE
	beams[A] = list(I, none, pair[2])
	var/list/angles = leg_angles()
	beam_run(A, I, angles, angles.len > 1 ? (turn_start + turn_time - world.time) / (angles.len - 1) : 0)
	owner.images += I
	owner.images += none

/// Turns the pictures of thrown light through angles, each lasting each.
/datum/free_view/proc/beams_draw(list/angles, each)
	for (var/atom/A as anything in beams)
		beam_run(A, beams[A][1], angles, each)

/// Turns I, the light A throws, through angles: it keeps its place on the map, and its near end stays on the upright lamp.
/datum/free_view/proc/beam_run(atom/A, image/I, list/angles, each)
	var/list/at = A.view_beam_start(turn(A.dir, quarter))
	var/rise = shown[A] ? shown[A][FREE_PIC_RISE] : 0
	var/lift = lift_of(A) - hill_lift(A) // the light lies on the ground, which is bent up the hill already
	var/list/M = list()
	for (var/k = 1 to angles.len)
		M += free_view_beam(quarter, angles[k], at, rise, squash_at(k), lift * tip_of(k))
	free_view_run(I, M, each)

/// Returns the matrix that lays light on a map drawn turned to quarter and off degrees more, starting where the picture of an upright lamp has its point at. The rest is as in free_view_upright().
/proc/free_view_beam(quarter, off, list/at, rise = 0, squash = 1, lift = 0)
	var/matrix/lamp = free_view_upright(off, rise, null, squash, lift)
	// The lamp's picture turns about its own middle, which is rise pixels over its tile's.
	var/x = at[1]
	var/y = at[2] - rise
	var/matrix/M = matrix()
	M.Turn(-quarter)
	M.Translate(lamp.a * x + lamp.b * y + lamp.c, lamp.d * x + lamp.e * y + lamp.f + rise)
	return M
