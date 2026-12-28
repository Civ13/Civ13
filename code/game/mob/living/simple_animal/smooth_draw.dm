// Smooth drawing of animal movement.
//
// Dream Seeker never glides an atom with a step_x/step_y offset, and 516.1693
// does not glide whole-tile steps either (glide_size is ignored; measured
// 2026-12-20 with tests/human_subtile/glide_probe). Animals were drawn at their
// raw position: 8px free movement pulses hopped at the tick rate (0/4/6/8px per
// frame in the all modes video) and tile steps jumped a whole tile.
//
// Each move starts the body (pixel_w/pixel_z) back where it was drawn and
// animates it forward, as human_subtile_smooth_pulse and human_tile_step_slide
// do for people. A slide runs a little longer than the move, and the next move
// starts from where the body is drawn, so a walk is drawn at an even speed a
// few pixels behind. Collision, pulses and pace are unchanged.
/mob/living/simple_animal
	animate_movement = NO_STEPS // the slides below draw every step (see above)
	// Drawn lag behind the real position: it started at (from_x, from_y) at
	// smooth_start and eases to 0 over smooth_time.
	var/tmp/npc_smooth_start
	var/tmp/npc_smooth_start_tod
	var/tmp/npc_smooth_time = 0
	var/tmp/npc_smooth_from_x = 0
	var/tmp/npc_smooth_from_y = 0
	// world.time of the last whole-tile step, to pace the next slide.
	var/tmp/npc_tile_step_at
	// The interval that paced the last whole-tile step's slide.
	var/tmp/npc_tile_step_interval = 0
	// The tile the last whole-tile step's slide ends on.
	var/tmp/npc_tile_slide_turf
	// The slide npc_smooth_slide starts at the end of this tick (human_tile_slides_flush).
	var/tmp/npc_smooth_pending_time = 0
	var/tmp/npc_smooth_pending_flags = 0

/// Draws a move of dx, dy pixels as a slide over time, carrying on from where the body is drawn.
/mob/living/simple_animal/proc/npc_smooth_slide(dx, dy, time)
	if (client || (!dx && !dy) || isDeleted(src))
		return
	// A rider draws its mount itself (human_subtile_smooth_pulse).
	if (ride && rider)
		return
	var/lag_x = 0
	var/lag_y = 0
	if (isnum(npc_smooth_start) && npc_smooth_time > 0)
		var/left = 1 - slide_elapsed(npc_smooth_start, npc_smooth_start_tod) / npc_smooth_time
		if (left > 0)
			lag_x = npc_smooth_from_x * left
			lag_y = npc_smooth_from_y * left
	lag_x -= dx
	lag_y -= dy
	if (abs(lag_x) > NPC_SMOOTH_MAX + 32 || abs(lag_y) > NPC_SMOOTH_MAX + 32)
		// Not a walk (a jump or a missed step): slide only this move.
		lag_x = -dx
		lag_y = -dy
	else
		// Steps that came early, one after another, went a little past the limit, and dropping all the lag drew a
		// jump of a whole tile: capped, as for people (human_tile_step_slide).
		lag_x = clamp(lag_x, -NPC_SMOOTH_MAX, NPC_SMOOTH_MAX)
		lag_y = clamp(lag_y, -NPC_SMOOTH_MAX, NPC_SMOOTH_MAX)
	npc_smooth_start = world.time
	npc_smooth_start_tod = world.timeofday
	npc_smooth_time = time
	npc_smooth_from_x = lag_x
	npc_smooth_from_y = lag_y
	// In a craft's swing or a turned view the slide is drawn along the deck or the map instead (craft/turn_swing.dm).
	if (step_lag_drawn(round(lag_x, 0.01), round(lag_y, 0.01), time))
		return
	pixel_w = round(lag_x, 0.01)
	pixel_z = round(lag_y, 0.01)
	// Two moves in a tick ran animate() twice, and Dream Seeker drew only the
	// first one's start (a zombie jumped 32 px sideways): one slide per tick,
	// started at the end of it, as for people (human_tile_slide_queue).
	npc_smooth_pending_time = time
	npc_smooth_pending_flags = own_step_animate_flags()
	LAZYINITLIST(human_tile_slides_pending)
	human_tile_slides_pending[src] = TRUE

/mob/living/simple_animal/step_slide_pending()
	return !client && npc_smooth_pending_time > 0

/// Takes back over one tick the tile a vehicle carrying this animal just crossed (vehicle_offset.dm), when no slide of its own runs.
/mob/living/simple_animal/vehicle_carry_crossed(dx, dy)
	if (client || (ride && rider) || isDeleted(src))
		return
	if (isnum(npc_smooth_start) && npc_smooth_time > 0 && slide_elapsed(npc_smooth_start, npc_smooth_start_tod) < npc_smooth_time)
		return
	pixel_w = -dx
	pixel_z = -dy
	npc_smooth_pending_time = world.tick_lag
	npc_smooth_pending_flags = own_step_animate_flags()
	LAZYINITLIST(human_tile_slides_pending)
	human_tile_slides_pending[src] = TRUE

/// Draws one free movement pulse of dx, dy pixels, pulses spaced by spacing.
/mob/living/simple_animal/proc/npc_smooth_pulse(dx, dy, spacing)
	// One tick longer than the pulse spacing, so the drawn body never catches
	// up and waits between pulses.
	gait_moved(dx, dy, max(world.tick_lag, spacing))
	npc_smooth_slide(dx, dy, max(world.tick_lag, spacing) + world.tick_lag)

/// Draws a whole-tile step of dx, dy pixels, paced by the time since the last one.
/mob/living/simple_animal/proc/npc_tile_step_slide(dx, dy)
	// The AI's next step is due about as long after this one as this one was
	// after the last; a first step after a rest takes the walking delay.
	var/interval = clamp(move_to_delay, 2, 6)
	if (isnum(npc_tile_step_at) && npc_tile_step_at == world.time && npc_tile_step_interval > 0)
		// The second half of a diagonal (two moves in one tick) keeps the first
		// half's pace: paced by 0 it darted across the tile (raptors, all modes video).
		interval = npc_tile_step_interval
	else if (isnum(npc_tile_step_at) && world.time - npc_tile_step_at <= NPC_TILE_STEP_REST)
		// At least 2 ds, so a step a tick after a knockback or a bump is not a dart either.
		interval = max(2, world.time - npc_tile_step_at)
	npc_tile_step_at = world.time
	npc_tile_step_interval = interval
	gait_moved(dx, dy, max(world.tick_lag, interval))
	npc_smooth_slide(dx, dy, clamp(interval, world.tick_lag, NPC_TILE_STEP_REST) + NPC_SMOOTH_BUFFER * world.tick_lag)

/// After a plain Move from from, where its step offset was from_step_x, from_step_y: draws it as a slide when it was one whole-tile step.
/mob/living/simple_animal/knockback_drawn(atom/old_loc)
	npc_tile_step_moved(old_loc)

/mob/living/simple_animal/proc/npc_tile_step_moved(atom/from, from_step_x = 0, from_step_y = 0)
	if (!isturf(from) || !isturf(loc) || from == loc || from.z != z)
		return
	// Carried by a craft's own move, not a step of its own (human_tile_moved).
	if (craft_carrying())
		return
	// The engine files a body whose bounds start off its tile (a mammoth's, a
	// tyrannosaur's) under the tile where the bounds start, and keeps it at minus
	// that start: there it stands on whole tiles too.
	if ((step_x && step_x != -bound_x) || (step_y && step_y != -bound_y))
		return
	var/dx = (x - from.x) * 32 + step_x - from_step_x
	var/dy = (y - from.y) * 32 + step_y - from_step_y
	if ((!dx && !dy) || abs(dx) >= 64 || abs(dy) >= 64)
		return
	// A walker with no player draws what it drags at its own pace, over the
	// whole step: a diagonal drag is two moves in one tick (human_tile_drag_slide).
	var/mob/living/human/puller = pulledby
	if (istype(puller) && puller.human_tile_walking_step)
		return
	// One step reported twice (Move, then knockback_drawn) slid it twice: a shot
	// zombie jumped 27 px back for a picture (all modes video).
	if (npc_tile_slide_turf == loc && npc_tile_step_at == world.time)
		return
	npc_tile_step_slide(dx, dy)
	npc_tile_slide_turf = loc
