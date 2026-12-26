// What lies on something that moves, on a view turned past a quarter: a ship's deck leans as she steers and swings round as
// she turns. A picture that only copied her planks' transform showed where they were at the last look, so the deck broke up
// into loose planks. Such a picture takes the thing's own transform as it is drawn, like an overlay, and only adds the
// quarter: it leans and swings with it, and is not made anew for every degree she leans.

/image/free_view_picture
	var/wheels_off = FALSE // whether a car's wheels were left off it (lying_wheels_off())
	var/core = null // for one that takes its thing's own transform: the thing's appearance, whatever its transform and offsets

/// Returns TRUE when a picture on a thing with transform T can take that transform and add a turn of its own to it: turning and growing evenly come out the same in either order.
/proc/free_view_rides(matrix/T)
	return !T || (abs(T.a - T.e) < 0.001 && abs(T.b + T.d) < 0.001 && !T.c && !T.f)

/// Returns A's appearance as it would be unturned and where its tile puts it.
/proc/free_view_core(atom/A)
	var/mutable_appearance/M = new(A)
	M.transform = null
	M.pixel_x = 0
	M.pixel_y = 0
	return M.appearance

/// Returns TRUE when lying thing A has only leaned or shifted since picture I of it was made, which the picture does by itself. A car that tips over shows its wheels again.
/datum/free_view/proc/lying_same(atom/A, image/free_view_picture/I)
	return I.core && free_view_rides(A.transform) && I.wheels_off == lying_wheels_off(A) && I.core == free_view_core(A)

/// Has every turned screen show things in was_at, which a vehicle has just turned with it, as they lie now: at the next look they would be drawn the old way round for a frame or two of its swing. It is drawn turning by angle over time in steps parts about px, py; dirs: thing = the way it faced before.
/proc/free_view_swung(list/was_at, list/dirs, angle, time, steps, px, py)
	for (var/client/C in clients)
		if (C.free_view)
			C.free_view.swing_rows(was_at, angle, time, steps, px, py)
			C.free_view.swung(was_at)
			C.free_view.swing_solids(was_at, dirs, angle, time, steps)
			C.free_view.swing_raised(was_at, angle, time, steps, px, py)
			C.free_view.rows_look(was_at)

/// Makes the pictures of those of things that lie and have turned anew.
/datum/free_view/proc/swung(list/things)
	if (!owner || !shown.len || (!quarter && owner.view_squash == 1))
		return
	for (var/atom/movable/A as anything in things)
		var/list/had = shown[A]
		if (!had || had[FREE_PIC_STANDS] || had[FREE_PIC_LOOK] == FREE_PIC_NONE)
			continue
		if (had[FREE_PIC_DIR] == A.dir || QDELETED(A))
			continue
		var/list/pic = lying_picture(A, TRUE)
		free_view_repaint(had[FREE_PIC_IMAGE], pic)
		shown[A] = pic

/datum/free_view
	var/list/ways_sent = list() // "icon ref-state" = TRUE for what the player has been sent the looks of facing every way (turns_ahead())
	var/list/repaint = list() // while the map crosses to another quarter: thing that lies = its picture, to be painted for the new one

/// Paints picture old, which the player has, as the one just made in pic, and puts it in that one's place. A new picture of a thing that starts to
/// swing in the same tick can miss the swing: a ship's rail or plank then lay crosswise until the next look.
/proc/free_view_repaint(image/free_view_picture/old, list/pic)
	var/image/free_view_picture/I = pic[FREE_PIC_IMAGE]
	old.appearance = I.appearance
	old.dir = I.dir
	old.override = TRUE
	old.core = I.core
	old.wheels_off = I.wheels_off
	old.turns = I.turns
	pic[FREE_PIC_IMAGE] = old

/// Returns the looks of A and what is on it facing every way, where the player has not been sent them: a vehicle may turn before the player has seen it from there, and its deck or sails would be gone until they came.
/datum/free_view/proc/turns_ahead(atom/movable/A)
	. = list()
	if (!A.turn_swing_turns() && !istype(A, /obj/structure/vehicleparts))
		return
	. += ways_ahead(A.icon, A.icon_state)
	for (var/piece in A.overlays) // a frame's sides
		var/mutable_appearance/P = piece
		. += ways_ahead(P.icon, P.icon_state)

/// Returns this icon state cut for each way it can face, once for each player.
/datum/free_view/proc/ways_ahead(from, state)
	. = list()
	var/key = "\ref[from]-[state]"
	if (!from || ways_sent[key])
		return
	ways_sent[key] = TRUE
	for (var/way in cardinal)
		var/image/I = image(turned_ground_cut(from, state, way))
		. += I.appearance
