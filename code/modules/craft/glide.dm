// ============================================================
// Gliding (docs/craft-core.md): a craft step shown as one unbroken motion
// ------------------------------------------------------------
// A body made of objects can move a tile at a time. The server still moves
// everything aboard from one tile to the next in a single call; this file only
// tells clients how to draw that step, so that the deck, the things on it,
// the crew and the cameras of the crew all travel together for exactly as
// long as the step lasts.
//
// Two cases, because the engine only glides things that stand square on
// their tile:
//  - a thing square on its tile is glided by the engine at glide_size;
//  - a thing with a step offset or unusual bounds (a free-moving human) is not
//    glided by the engine, so it is drawn one tile back and animated forward
//    over the same time, and so is the view of a player who is that mob.
//
// Appearance only: nothing here moves anything or owns a timer of the craft.
// ============================================================

/datum/craft_body
	var/glides = FALSE            // TRUE when a one-tile step can be shown as a glide.
	var/tmp/glide_time = 0        // Ticks the step now being made should take on screen.
	var/tmp/slide_time = 0        // Ticks a longer move now being made (a docking slide) should take on screen.
	var/tmp/list/glide_was = null // Things whose glide_size she holds: atom = list(before, applied).

// TRUE when the engine itself will glide this thing over a one-tile move.
/// Returns TRUE when M is a plain tile-sized mover that can use the native client glide.
/proc/craft_glides_natively(atom/movable/M)
	return !M.step_x && !M.step_y && !M.bound_x && !M.bound_y && M.bound_width == world.icon_size && M.bound_height == world.icon_size

// The glide_size that carries a thing one tile in this many ticks.
/// Returns the glide size that covers one tile in the given time.
/proc/craft_glide_size(time)
	return world.icon_size * world.tick_lag / max(time, world.tick_lag)

// Shows the move M has just made, by (dx, dy) tiles, as a glide lasting time.
// was is the mover's own record of the glides it holds (atom = list(before,
// applied)), kept so that each thing gets its own glide back afterwards.
/// Shows M moving by dx, dy over time, using native gliding when it can or a sliding animation otherwise.
/proc/glide_show(list/was, atom/movable/M, dx, dy, time)
	if (craft_glides_natively(M))
		glide_hold(was, M, craft_glide_size(time))
		return
	glide_slide(M, dx, dy, time)

// Holds M's glide at size in was, keeping what to give back.
/// Holds M at a native glide size for a craft, recording its old value in was.
/proc/glide_hold(list/was, atom/movable/M, size)
	if (!was || QDELETED(M))
		return
	// Another craft or vehicle held it last: that one gives its glide back first.
	if (M.craft_glide_was && M.craft_glide_was != was)
		craft_glide_release(M, M.craft_glide_was)
	var/list/held = was[M]
	if (!held)
		was[M] = list(M.glide_size, size)
	else
		// Something else set its glide since; that is the value to give back.
		if (M.glide_size != held[2])
			held[1] = M.glide_size
		held[2] = size
	M.glide_size = size
	M.craft_glide_was = was

var/global/list/glide_jumping // lazy: thing = animate_movement to give back after this tick

// Even a glide of a whole tile a tick is drawn over the client's frames in
// that tick, so a part held at it shows partway for a frame or two while the
// swing (drawn from where it stands now) already starts. A move the swing
// draws itself is not drawn by the engine at all: M jumps for this tick's
// moves and gets its own movement drawing back on the next.
/// Makes the engine draw M's moves this tick, and for hold deciseconds after it, as jumps, giving its animate_movement back next tick.
/proc/glide_jump_once(atom/movable/M, hold = 0)
	if (QDELETED(M))
		return
	if (!glide_jumping)
		glide_jumping = list()
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(glide_jump_give_back)), world.tick_lag)
	var/list/was = glide_jumping[M]
	if (was)
		was[2] = max(was[2], world.time + hold)
	else
		glide_jumping[M] = list(M.animate_movement, world.time + hold)
	M.animate_movement = NO_STEPS

/// Gives back the movement drawing of everything glide_jump_once() made jump.
/proc/glide_jump_give_back()
	var/list/jumped = glide_jumping
	glide_jumping = null
	for (var/atom/movable/M in jumped)
		if (QDELETED(M))
			continue
		var/list/was = jumped[M]
		// Made to jump again earlier this tick, or for longer: it keeps that until the next.
		if (was[2] > world.time - world.tick_lag / 2)
			if (!glide_jumping)
				glide_jumping = list()
				addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(glide_jump_give_back)), world.tick_lag)
			glide_jumping[M] = was
		else if (M.animate_movement == NO_STEPS)
			M.animate_movement = was[1]

// Draws A (a thing or a tile) where it was, (dx, dy) tiles back, and slides it
// to where it now is over time, with the view of a player who is that mob.
/// Animates A sliding in from dx, dy tiles away over time with the given easing.
/proc/glide_slide(atom/A, dx, dy, time, easing = LINEAR_EASING)
	var/shift_x = dx * world.icon_size
	var/shift_y = dy * world.icon_size
	var/rest_x = A.pixel_x
	var/rest_y = A.pixel_y
	A.pixel_x = rest_x - shift_x
	A.pixel_y = rest_y - shift_y
	animate(A, pixel_x = rest_x, pixel_y = rest_y, time = time, easing = easing)
	craft_drawing_mob(A, time)
	if (ismob(A))
		var/mob/rider = A
		var/client/C = rider.client
		if (C && C.eye == rider)
			rest_x = C.pixel_x
			rest_y = C.pixel_y
			C.pixel_x = rest_x - shift_x
			C.pixel_y = rest_y - shift_y
			animate(C, pixel_x = rest_x, pixel_y = rest_y, time = time, easing = easing)

// How long a slide of this many tiles into a berth is shown for, in ticks.
/// Returns how long a dock move of the given number of tiles takes.
/proc/glide_dock_time(tiles)
	return clamp(tiles * 3, 10, 40)

// How long a turn is shown swinging round, in ticks.
/// Returns how long a turn takes.
/proc/glide_turn_time()
	return 5

// Shows the place M has just taken in a turn, (dx, dy) tiles from where it
// was. One tile is an ordinary glide; the engine does not glide a longer
// move, so that is slid, easing in and out like a hull swinging round.
/// Shows M moving by dx, dy, gliding for single steps and snapping for longer ones.
/proc/glide_swing(list/was, atom/movable/M, dx, dy, time)
	if (!dx && !dy)
		return
	if (abs(dx) <= 1 && abs(dy) <= 1)
		glide_show(was, M, dx, dy, time)
	else
		glide_slide(M, dx, dy, time, SINE_EASING)

// Gives back the glide of whatever in was is no longer in aboard. With null,
// of everything.
/// Gives back the glide of everything in was that is no longer in aboard.
/proc/glide_give_back(list/was, list/aboard)
	if (!was || !was.len)
		return
	var/list/still = list()
	if (aboard)
		for (var/atom/movable/M in aboard)
			still[M] = TRUE
	for (var/atom/movable/M in was.Copy())
		if (still[M])
			continue
		craft_glide_release(M, was)

// Gives M back the glide was holds for it, if it holds one.
/// Releases M's held glide when it was held by the list was.
/proc/craft_glide_release(atom/movable/M, list/was)
	if (!M)
		return
	if (M.craft_glide_was == was)
		M.craft_glide_was = null
	if (!was)
		return
	var/list/held = was[M]
	if (!held)
		return
	was -= M
	if (!QDELETED(M) && M.glide_size == held[2])
		M.glide_size = held[1]

// A held glide belongs to the craft's own steps only. Anything else that moves
// a thing she carries (a pull, a push, a throw, a current, a hand picking it
// up) would otherwise draw that move at her pace: a log stack shoved across
// her deck crept a tile over half a minute. Every move gives the glide back
// first, except the move her own step makes (craft_step_move), which keeps it,
// so clients only ever see her pace for her steps.
/atom/movable
	var/tmp/list/craft_glide_was = null // The record of the craft holding this thing's glide.

/// Gives back this mover's craft glide if another holder has not taken it.
/atom/movable/proc/craft_glide_drop()
	if (craft_glide_was && craft_glide_was != craft_glide_holder)
		craft_glide_release(src, craft_glide_was)

// The record of the craft whose own step is moving things right now: those
// moves keep the glide it holds.
var/global/list/craft_glide_holder = null

// Moves M, carried by her step, to D and shows the move as her glide. The
// engine draws a move at the glide_size the thing has when it moves, so a
// thing that glides natively takes her pace before it moves, not after.
/// Moves M to turf D as part of a craft step, with a glide over time when it can.
/datum/craft_body/proc/craft_step_move(atom/movable/M, turf/D, dx, dy, time)
	if (!glide_was)
		glide_was = list()
	if (time > 0 && craft_glides_natively(M))
		glide_hold(glide_was, M, craft_glide_size(time))
	// Her own floors and roofs only change tiles with her: nothing listens for
	// them arriving or leaving, so they skip the Entered, Exited and Crossed
	// callbacks that make up most of a step's cost (craft_quiet_carry()).
	// Read before the move: the move's level-view refresh may light D alone.
	var/dark = !D.lighting_overlay
	if (craft_quiet_move(M, D))
		if (dark)
			craft_deck_arrived(M, D)
		if (time > 0 && M.loc == D)
			craft_glide(M, dx, dy, time)
		return
	var/list/was_holder = craft_glide_holder
	craft_glide_holder = glide_was
	try
		M.forceMove(D)
	catch (var/exception/e)
		craft_glide_holder = was_holder
		throw e
	craft_glide_holder = was_holder
	if (dark)
		craft_deck_arrived(M, D)
	if (time > 0 && M.loc == D)
		craft_glide(M, dx, dy, time)

// A floor or ladder she carries onto a tile of an added building level wakes
// it (building_lighting.dm): her upper deck sails onto open air that nobody
// has lit, and an unlit tile draws black for whoever climbs up to it.
/// Tells turf D that a deck piece M has arrived on it.
/proc/craft_deck_arrived(atom/movable/M, turf/D)
	if (M.loc == D && (istype(M, /obj/covers) || istype(M, /obj/structure/multiz)))
		D.craft_deck_arrived()

/// Hook called when a craft deck piece arrives on this turf. Does nothing by default.
/turf/proc/craft_deck_arrived()
	return

// TRUE when a craft may carry this thing by setting its place alone. Only
// structure that never blocks sight or passage and has no Entered, Exited or
// Crossed meaning of its own: a plain floor or a roof.
/// Returns TRUE when this mover may be carried by a craft without move events. FALSE by default.
/atom/movable/proc/craft_quiet_carry()
	return FALSE

/obj/covers/craft_quiet_carry()
	return !opacity && !density && !wall

/obj/roof/craft_quiet_carry()
	return !opacity && !density

// Carries M to the turf D the cheap way, or returns FALSE for the full
// forceMove(). The save gate, sight caches and level views are kept; only the
// turf and neighbour callbacks are skipped. Never across levels or areas.
/// Moves M to D quietly without move events when that is safe. Returns TRUE when it did.
/proc/craft_quiet_move(atom/movable/M, turf/D)
	var/turf/S = M.loc
	if (!istype(S) || !istype(D) || S.z != D.z || S.loc != D.loc || !M.craft_quiet_carry())
		return FALSE
	if (GLOB.moved_event.has_listeners(M))
		return FALSE
	if (!persistence_movement_allowed(M, D))
		return FALSE
	#if CIV13_ROOT_TREE_PRESENTATION
	var/list/los_move_contexts = root_tree_invalidate(M)
	#endif
	M.loc = D
	#if CIV13_ROOT_TREE_PRESENTATION
	los_invalidate(M)
	los_refresh_moved_viewer(M, TRUE, los_move_contexts)
	#endif
	if (open_air_view_any)
		open_air_view_moved(M, S)
	return TRUE

/// Shows M gliding by dx, dy over time as part of this craft body's move.
/datum/craft_body/proc/craft_glide(atom/movable/M, dx, dy, time)
	if (!glide_was)
		glide_was = list()
	glide_show(glide_was, M, dx, dy, time)

// After a step: gives back the glide of whatever she no longer carries. With
// null, of everything.
/// Gives back the glide of anything no longer in aboard.
/datum/craft_body/proc/glide_keep(list/aboard)
	glide_give_back(glide_was, aboard)

// She has stopped: once her last step has been drawn, everything aboard
// glides at its own pace again.
/// Schedules the held glides to be given back shortly after the craft comes to rest.
/datum/craft_body/proc/glide_rest(after)
	if (!glide_was || !glide_was.len)
		return
	addtimer(CALLBACK(src, PROC_REF(glide_rest_now)), after + 1, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Gives back all held glides unless the craft is still sailing.
/datum/craft_body/proc/glide_rest_now()
	if (craft && craft.hop_timer)
		return
	glide_keep(null)

/datum/craft_body/Destroy()
	glide_keep(null)
	return ..()

// ---- Modular vehicles (axis.do_move()) ----
// A vehicle of frames moves a tile every vehicle_m_delay + 1 ticks. Each
// step is shown the same way, for the frames, wheels, everything stood on
// them and the crew, so the vehicle rolls instead of hopping.

/obj/structure/vehicleparts/axis
	var/tmp/list/glide_was = null // Things whose glide_size it holds.
	var/tmp/list/turn_dirs = null // During a turn: each thing carried to the facing it had.

// How long one step of this vehicle lasts on screen, in ticks.
/// Returns how long, in ticks, a vehicle step glide should take.
/obj/structure/vehicleparts/axis/proc/glide_step_time()
	return vehicle_m_delay + 1

// After do_move(): moved maps each thing carried to the tile it left.
/// Starts the smooth glide of the moved atoms from their old turfs for one vehicle step.
/obj/structure/vehicleparts/axis/proc/glide_step(list/moved)
	free_view_carried_things(moved) // free_view/carried.dm
	var/time = glide_step_time()
	if (time <= world.tick_lag)
		glide_give_back(glide_was, null)
		return
	if (!glide_was)
		glide_was = list()
	var/list/carried = list()
	for (var/atom/movable/M in moved)
		var/turf/from = moved[M]
		if (QDELETED(M) || !isturf(M.loc) || !istype(from) || M.loc == from)
			continue
		var/dx = M.x - from.x
		var/dy = M.y - from.y
		if (M.z != from.z || abs(dx) > 1 || abs(dy) > 1)
			continue
		glide_show(glide_was, M, dx, dy, time)
		carried += M
	glide_give_back(glide_was, carried)

// Before do_matrix() moves anything: the engine draws a move at the glide a
// thing has when it moves, so everything that would glide is set to move at
// once; glide_turn() then draws the whole swing itself.
/// Records facings and holds glides before a vehicle turn.
/obj/structure/vehicleparts/axis/proc/glide_turn_hold(list/was_at)
	if (!glide_was)
		glide_was = list()
	// The facings before the turn, so that what turns with it is drawn turning.
	turn_dirs = list()
	for (var/atom/movable/M in was_at)
		if (QDELETED(M))
			continue
		turn_dirs[M] = turn_swing_was_dir(M)
		// Everything is held, frames under way off the tile grid too: the swing draws the move, and a native glide on top would split the deck for a frame or two.
		glide_hold(glide_was, M, world.icon_size)
		glide_jump_once(M)

// After do_matrix(): was_at maps each thing carried to the tile it left. The
// turn is shown swinging round instead of snapping: the whole vehicle is
// drawn turning round its pivot on an arc (turn_swing.dm). Anything that was
// not carried round with it is drawn where it was and slides to its new
// place, easing in and out like a hull swinging.
/// Animates the atoms in was_at swinging round with the vehicle's turn.
/obj/structure/vehicleparts/axis/proc/glide_turn(list/was_at)
	var/time = glide_turn_time()
	if (!glide_was)
		glide_was = list()
	// A free-steering body swings from the lean it was drawn with to its new one (craft/vehicle_free_steer_frame.dm).
	var/list/fit = steer_swing_plan ? turn_swing_fit(was_at) : null
	var/list/leans = fit ? steer_swing_leans(fit[3]) : null
	steer_swing_plan = null
	var/list/sliding = leans ? turn_swing_all(was_at, turn_dirs, fit[3], maxdist, leans[1], leans[2], leans[3]) : turn_swing_all(was_at, turn_dirs, null, maxdist)
	turn_dirs = null
	for (var/atom/movable/M in sliding)
		var/turf/from = was_at[M]
		if (QDELETED(M) || !isturf(M.loc) || !istype(from) || M.z != from.z || M.invisibility >= 101)
			continue
		var/dx = M.x - from.x
		var/dy = M.y - from.y
		if (dx || dy)
			glide_slide(M, dx, dy, time, SINE_EASING)
	if (!moving)
		glide_rest()

// The vehicle has stopped: once its last step has been drawn, everything
// aboard glides at its own pace again.
/// Schedules the glide state to be given back once the vehicle has stopped moving.
/obj/structure/vehicleparts/axis/proc/glide_rest()
	if (!glide_was || !glide_was.len)
		return
	addtimer(CALLBACK(src, PROC_REF(glide_rest_now)), max(glide_step_time(), glide_turn_time()) + 1, TIMER_UNIQUE | TIMER_OVERRIDE)

/// Gives the glide state back if the vehicle is not moving.
/obj/structure/vehicleparts/axis/proc/glide_rest_now()
	if (moving)
		return
	glide_give_back(glide_was, null)
