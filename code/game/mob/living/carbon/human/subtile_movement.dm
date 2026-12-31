// One client admission/cost interval, native cardinal or diagonal pulses.
// Runtime ownership is explicitly excluded from the custom saver below.
#define CIV13_HUMAN_SUBTILE_CAPTURE_SOURCE 1
/mob/living/human
	var/tmp/human_subtile_enabled = FALSE
	var/tmp/human_subtile_default_pending = TRUE
	var/tmp/datum/human_subtile_transaction/human_subtile_transaction
	var/tmp/datum/human_subtile_pulse/human_subtile_pulse
	var/tmp/datum/human_subtile_save_request/human_subtile_save_request
	var/tmp/datum/save_export_frame/human_subtile_save_hook_frame
	var/tmp/human_subtile_import_owned = FALSE
	var/tmp/list/human_direct_preflight_position
	var/tmp/human_subtile_offset_owned = FALSE
	var/tmp/human_subtile_glide_owned = FALSE
	var/tmp/human_subtile_previous_glide = 0
	var/tmp/human_subtile_applied_glide = 0
	// Set while a clientless body draws its whole-tile steps as slides (human_tile_step_slide).
	var/tmp/human_tile_slide_owned = FALSE
	var/tmp/human_tile_slide_previous_movement = SLIDE_STEPS
	// The step slide still being drawn: it started at (-dx, -dy) at slide_start and
	// eases to 0 over slide_time. A following camera is redrawn to it each tick
	// (human_tile_follow_resync) and the next step carries on from it.
	var/tmp/human_tile_slide_start
	var/tmp/human_tile_slide_start_tod
	var/tmp/human_tile_slide_time = 0
	var/tmp/human_tile_slide_dx = 0
	var/tmp/human_tile_slide_dy = 0
	// The tile the slide ends on: a redraw after the body has left it is not this slide's.
	var/tmp/turf/human_tile_slide_turf
	// TRUE while agent_walk_step moves this body: it draws that step's slide itself.
	var/tmp/human_tile_walking_step = FALSE
	// That step's time, so a body it drags slides at the same pace (human_tile_moved).
	var/tmp/human_tile_walk_time = 0
	// The slide human_tile_slide_queue starts at the end of this tick.
	var/tmp/human_tile_slide_pending_time = 0
	var/tmp/human_tile_slide_pending_flags = 0
	// A second leg after it, from these offsets, for the rest of a step (vehicle_carry_crossed).
	var/tmp/human_tile_slide_pending_rest = 0
	var/tmp/human_tile_slide_pending_mid_w = 0
	var/tmp/human_tile_slide_pending_mid_z = 0
	// The attack lunge drawn after that slide (queue_attack_lunge).
	var/tmp/human_tile_lunge_pending = FALSE
	var/tmp/human_tile_lunge_x = 0
	var/tmp/human_tile_lunge_y = 0
	// The posture change drawn at the end of this tick (body_motion_posture_change): 1 fall, 2 lie down, 3 stand up, 4 a fall of their own (death_falls.dm).
	var/tmp/body_motion_posture_kind = 0
	var/tmp/matrix/body_motion_posture_from
	var/tmp/matrix/body_motion_posture_to
	// The slide drawn for what it drags (human_tile_drag_slide), by the dragged thing's ref text.
	var/tmp/human_tile_drag_ref
	var/tmp/human_tile_drag_start
	var/tmp/human_tile_drag_start_tod
	var/tmp/human_tile_drag_time = 0
	var/tmp/human_tile_drag_dx = 0
	var/tmp/human_tile_drag_dy = 0
	var/tmp/human_tile_follow_loop = FALSE
	// Probe switch: TRUE skips the per-tick camera redraw (the old one-shot camera slide).
	var/tmp/human_tile_follow_oneshot = FALSE
	var/tmp/client/human_subtile_visual_owner
	// Start of a held-key continuation: the previous step's deadline.
	var/tmp/human_subtile_chain_start
	// Deadline of the last step whose glide was set (see human_subtile_glide_distance).
	var/tmp/human_subtile_glide_deadline
	// world.time a held precision slide stopped because its chord was released.
	var/tmp/human_subtile_fine_released_at
	var/tmp/list/human_subtile_pull_trail
	var/tmp/human_subtile_pull_trail_for
	// Set by before_save when an offset capsule would be rejected on load.
	var/tmp/human_subtile_save_aligned = FALSE
	// Set while a free-movement trench climb waits out its delay.
	var/tmp/human_subtile_climbing = FALSE
	// Drawn lag behind the real position (see human_subtile_smooth_pulse): it
	// started at (from_x, from_y) at smooth_start and eases to 0 over smooth_time.
	var/tmp/human_subtile_smooth_start
	var/tmp/human_subtile_smooth_start_tod
	var/tmp/human_subtile_smooth_time = 0
	var/tmp/human_subtile_smooth_from_x = 0
	var/tmp/human_subtile_smooth_from_y = 0
	var/list/human_subtile_position
	// Absent in historical capsules. Only validated new captures may use 1.
	var/human_subtile_restore_schema = 0

/client
	var/tmp/mob/living/human/human_subtile_visual_actor
	var/tmp/human_subtile_visual_owned = FALSE
	var/tmp/human_subtile_previous_glide
	var/tmp/human_subtile_applied_glide
	// Deadline of the smooth step a held key is continuing from, for one Move.
	var/tmp/human_subtile_chain_time

/// Releases the movement glide and visuals this client holds on its mob.
/client/proc/human_subtile_release_visuals()
	if (!human_subtile_visual_owned)
		return
	if (human_subtile_visual_actor)
		human_subtile_visual_actor.human_subtile_release_glide()
		if (human_subtile_visual_actor.human_subtile_visual_owner == src)
			human_subtile_visual_actor.human_subtile_visual_owner = null
	human_subtile_visual_actor = null
	human_subtile_visual_owned = FALSE
	if (glide_size == human_subtile_applied_glide)
		glide_size = human_subtile_previous_glide

/// Gives back the glide size this mob had before sub-tile movement changed it.
/mob/living/human/proc/human_subtile_release_glide()
	if (human_subtile_glide_owned)
		if (glide_size == human_subtile_applied_glide)
			glide_size = human_subtile_previous_glide
		human_subtile_glide_owned = FALSE

/// Sets the mob's glide size to match a sub-tile move of the given duration and direction.
/mob/living/human/proc/human_subtile_update_visuals(duration, direction, client/owner, distance = 32)
	release_carriage_glide()
	human_tile_slide_release()
	if (owner && human_subtile_visual_owner && human_subtile_visual_owner != owner)
		human_subtile_visual_owner.human_subtile_release_visuals()
	if (!human_subtile_glide_owned)
		human_subtile_previous_glide = glide_size
		human_subtile_glide_owned = TRUE
	else if (glide_size != human_subtile_applied_glide)
		human_subtile_previous_glide = glide_size
	// Native interpolation follows physical motion, including normalization at
	// tile edges. Client FPS belongs to the account preference, not movement.
	glide_size = distance * world.tick_lag / max(duration, world.tick_lag)
	if ((direction & (direction - 1)) && !(appearance_flags & LONG_GLIDE))
		glide_size *= ROOT2_FAST
	human_subtile_applied_glide = glide_size
	if (owner)
		if (owner.human_subtile_visual_actor != src)
			owner.human_subtile_release_visuals()
			owner.human_subtile_previous_glide = owner.glide_size
			owner.human_subtile_visual_actor = src
			owner.human_subtile_visual_owned = TRUE
			human_subtile_visual_owner = owner
		else
			if (owner.glide_size != owner.human_subtile_applied_glide)
				owner.human_subtile_previous_glide = owner.glide_size
		owner.glide_size = glide_size
		owner.human_subtile_applied_glide = owner.glide_size

// Client glide buffer for free movement.
//
// The client glides a moving atom toward each new position at glide_size
// pixels per server tick, carrying any unfinished glide into the next update
// (BYOND 516 client behaviour; a lag over one tile speeds the glide up and over
// two tiles jumps). A step's sixteen 2px pulses land on 0.4 ds ticks unevenly
// (2px one tick, 4px the next), so a glide that exactly matches the pace runs
// dry every few ticks at many walking paces and the sprite and camera pause for
// a frame. Late packets on a jittery connection do the same.
//
// Starting a fresh movement with a slightly slower glide leaves the client a
// few pixels of unfinished glide. Chained steps then glide at the exact pace,
// so the buffer neither grows nor drains until the body stops, where it eases
// out. Only the drawn position trails; collision, pulses and pace are unchanged.

// Distance the client should glide for a 32px step ending at deadline.
/// Returns the distance for the client to draw this glide, with a small buffer when the glide is fresh.
/mob/living/human/proc/human_subtile_glide_distance(deadline, duration, distance = 32)
	var/fresh = !isnum(human_subtile_glide_deadline) || world.time > human_subtile_glide_deadline + world.tick_lag
	human_subtile_glide_deadline = deadline
	if (!fresh || duration < 2 * world.tick_lag)
		return distance
	var/per_tick = distance * world.tick_lag / duration
	return distance - clamp(per_tick, HUMAN_SUBTILE_GLIDE_BUFFER_MIN, HUMAN_SUBTILE_GLIDE_BUFFER_MAX)

// Client smoothing for free movement pulses.
//
// In BYOND's legacy movement mode the client never glides an atom that has a
// step_x/step_y offset (webclient Glide logic; measured in Dream Seeker 516.1688
// with tests/human_subtile/glide_probe). Free movement always has an offset, so
// the body and the camera were drawn at the server's raw tick rate in 2-4px
// jumps however high client.fps was set. Each pulse therefore starts the body
// (pixel_w/pixel_z) and its own camera (client pixel_w/pixel_z) back where they
// were drawn and animates them forward, which the client interpolates at its own
// frame rate. Collision, pulses and pace are unchanged; only drawing trails.
// Time a drawn slide has run since start. The client animates in real time, but
// world.time stands still through a long server tick (a tree falling, a save):
// reading world.time alone, the next move thought the slide was still part way
// and drew the body back behind a spot the client had already reached. Agent
// walkers jumped a tile or more ahead, then back (all modes video, 2026-12-20).
// world.timeofday counts real time in whole deciseconds, so one is taken off.
/// Returns the deciseconds a slide begun at world.time start (world.timeofday start_tod) has run, in real time when the server lagged.
/proc/slide_elapsed(start, start_tod)
	. = world.time - start
	if (isnum(start_tod))
		var/real = world.timeofday - start_tod
		// A negative value is midnight wrapping round: keep world.time.
		if (real > 0)
			. = max(., real - 1)

/// Smooths the client's view of a small sub-tile move of dx and dy, spaced by spacing.
/mob/living/human/proc/human_subtile_smooth_pulse(dx, dy, spacing)
	if (!dx && !dy)
		return
	limb_moved(dx, dy, spacing) // legs and arms (limb_gaits.dm)
	// What the client still has to draw of the last pulses. Pulses in the same
	// tick reach it as one move, so they simply add up here.
	var/lag_x = 0
	var/lag_y = 0
	if (isnum(human_subtile_smooth_start) && human_subtile_smooth_time > 0)
		var/left = 1 - slide_elapsed(human_subtile_smooth_start, human_subtile_smooth_start_tod) / human_subtile_smooth_time
		if (left > 0)
			lag_x = human_subtile_smooth_from_x * left
			lag_y = human_subtile_smooth_from_y * left
	lag_x -= dx
	lag_y -= dy
	if (abs(lag_x) > HUMAN_SUBTILE_SMOOTH_MAX || abs(lag_y) > HUMAN_SUBTILE_SMOOTH_MAX)
		// Not a walking pace: draw it where it is.
		lag_x = 0
		lag_y = 0
	// One tick longer than the pulse spacing, so the drawn body never catches up
	// and waits: it trails by about one pulse and moves at an even speed.
	var/time = max(world.tick_lag, spacing) + world.tick_lag
	human_subtile_smooth_start = world.time
	human_subtile_smooth_start_tod = world.timeofday
	human_subtile_smooth_time = time
	human_subtile_smooth_from_x = lag_x
	human_subtile_smooth_from_y = lag_y
	// animate() sets the end values on the server at once, so pixel_w reads 0
	// right after it: the camera takes the lag from these locals, not from the
	// body (reading pixel_w animated the camera from 0 to 0, so the body swung
	// around the screen centre in the real game).
	var/draw_x = round(lag_x, 0.01)
	var/draw_y = round(lag_y, 0.01)
	// Each pulse replaces the last one's animation on both the body and the
	// camera, so they run on the same timeline. Parallel sequences stacked
	// every pulse and drew the body several pixels off the camera (measured
	// in Dream Seeker 516.1693 with tests/human_subtile/glide_probe).
	// In a craft's swing or a turned view the slide is drawn along the deck or the map instead (craft/turn_swing.dm).
	if (step_lag_drawn(draw_x, draw_y, time))
		var/mob/living/carrier = riding ? riding_mob : null
		if (istype(carrier) && !isDeleted(carrier) && carrier.loc != src && isturf(carrier.loc))
			carrier.step_lag_drawn(draw_x, draw_y, time)
		return
	pixel_w = draw_x
	pixel_z = draw_y
	// A craft's turn drawing the body round with her is not cut off (craft/turn_swing.dm).
	var/flags = own_step_animate_flags()
	animate(src, pixel_w = 0, pixel_z = 0, time = time, flags = flags)
	// A ridden mount was just moved to the rider's exact spot by
	// human_subtile_mount_follow. Drawn raw, it jumped each server tick while
	// the rider glided, and shifted 0-7px against the rider in a sawtooth
	// (measured at 25 fps on master 8560972c). It takes the same drawn lag on
	// the same timeline, so horse and rider move as one.
	var/mob/living/mount = riding ? riding_mob : null
	if (istype(mount) && !isDeleted(mount) && mount.loc != src && isturf(mount.loc))
		mount.pixel_w = draw_x
		mount.pixel_z = draw_y
		animate(mount, pixel_w = 0, pixel_z = 0, time = time)
	var/client/C = client
	if (C && C.eye == src && !shakecamera)
		C.pixel_w = draw_x
		C.pixel_z = draw_y
		animate(C, pixel_w = 0, pixel_z = 0, time = time, flags = flags)

// A whole-tile step drawn as a slide, for bodies with no client (agent and
// NPC walking). Dream Seeker 516.1693 does not glide whole-tile steps at all
// (measured 2026-12-20 with tests/human_subtile/glide_probe), so the body
// jumped the tile and stood still until its next step. The body is drawn back
// where it stood and animated forward over the step's time, as free movement
// pulses are (human_subtile_smooth_pulse). NO_STEPS keeps the engine's own
// one-tick jump from adding to the drawn offset.
/// Gives back the engine step drawing the tile slide turned off, once a client drives the body.
/mob/living/human/proc/human_tile_slide_release()
	if (!human_tile_slide_owned)
		return
	human_tile_slide_owned = FALSE
	human_tile_slide_start = null
	human_tile_slide_turf = null
	if (animate_movement == NO_STEPS && !loft_slide_claimed) // a storey's steps give it back themselves (loft_slide_release)
		animate_movement = human_tile_slide_previous_movement

/// Turns off the engine's step drawing for this clientless body. Dream Seeker applies
/// the change a tick after it is made, so call it before the body's first step: if it
/// arrives with that step, the engine's one-tick tween under the -32px offset draws
/// the body jumping about 25px back.
/mob/living/human/proc/human_tile_slide_claim()
	if (client)
		return
	if (!human_tile_slide_owned)
		human_tile_slide_previous_movement = loft_slide_claimed ? SLIDE_STEPS : animate_movement // not what a storey's steps have made of it (loft_slide_claim)
		human_tile_slide_owned = TRUE
	animate_movement = NO_STEPS

/// Draws a whole-tile step of dx, dy pixels by this clientless body as a slide over time.
/mob/living/human/proc/human_tile_step_slide(dx, dy, time)
	if (client || (!dx && !dy))
		return
	human_tile_slide_claim()
	limb_moved(dx, dy, time) // legs and arms (limb_gaits.dm)
	// The next step comes when the agent's queue wakes after next_action: up to
	// a tick late from rounding, later when the server is busy. A slide that
	// ended exactly at the step's time left the body standing still at every
	// tile until then, then jumping on (measured in the all modes video: 0px
	// frames between 4-12px ones, and a 15px catch-up after a late step). Like
	// free movement pulses (human_subtile_smooth_pulse), the slide runs a little
	// longer than the step and the next step starts from where the body is
	// drawn, so a walk is drawn at an even speed about a step's buffer behind.
	var/lag_x = 0
	var/lag_y = 0
	if (isnum(human_tile_slide_start) && human_tile_slide_time > 0)
		var/left = 1 - slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod) / human_tile_slide_time
		if (left > 0)
			lag_x = -human_tile_slide_dx * left
			lag_y = -human_tile_slide_dy * left
	lag_x -= dx
	lag_y -= dy
	if (abs(lag_x) > HUMAN_TILE_SLIDE_MAX + 32 || abs(lag_y) > HUMAN_TILE_SLIDE_MAX + 32)
		// Not a walk (a jump or a missed step): slide only this step.
		lag_x = -dx
		lag_y = -dy
	else
		// A step just after the last one began (a quick double step, a step
		// after a hit's long slide) went a little past the limit, and dropping
		// all the lag drew a jump of 30-40 px (Sekigahara trace): cap it.
		lag_x = clamp(lag_x, -HUMAN_TILE_SLIDE_MAX, HUMAN_TILE_SLIDE_MAX)
		lag_y = clamp(lag_y, -HUMAN_TILE_SLIDE_MAX, HUMAN_TILE_SLIDE_MAX)
	time += HUMAN_TILE_SLIDE_BUFFER * world.tick_lag
	// In a craft's swing or a turned view the slide is drawn along the deck or the map instead (craft/turn_swing.dm).
	if (!step_lag_drawn(round(lag_x, 0.01), round(lag_y, 0.01), time))
		pixel_w = round(lag_x, 0.01)
		pixel_z = round(lag_y, 0.01)
		human_tile_slide_queue(time)
	human_tile_slide_mount(round(lag_x, 0.01), round(lag_y, 0.01), time)
	// The following camera's redraw (human_tile_follow_resync) reads the same slide.
	human_tile_slide_start = world.time
	human_tile_slide_start_tod = world.timeofday
	human_tile_slide_time = time
	human_tile_slide_dx = -lag_x
	human_tile_slide_dy = -lag_y
	human_tile_slide_turf = loc
	// A camera following this body (spectators, admins, film cameras) moves a
	// whole tile per step; slide it with the body so the body stays centred.
	if (human_tile_follow_resync() && !human_tile_follow_loop && !human_tile_follow_oneshot)
		human_tile_follow_loop = TRUE
		human_tile_follow_run()

// A redraw of the body part way through a step (the water mask and its
// KEEP_TOGETHER group put on or taken off as a walker wades in or out, then
// every overlay drawn again) left Dream Seeker drawing the body at its real
// spot, while the server still counted the slide as running: walkers jumped up
// to two tiles ahead on stream tiles, then back on the next step (all modes
// video, 2026-12-20, master 053f4b19). Starting the rest of the slide again
// from where it has got to puts the body back on its glide. Wading in or out
// also redraws inside Move(), after the body is on the new tile but before
// agent_walk_step starts that step's slide: the last step's slide drawn there
// put the body a tile ahead for a few frames (all modes video, master
// b1d8e2ed), so a body no longer on the slide's tile waits for its new slide.
/// Restarts the rest of this clientless body's step slide from where it has got to, after a redraw.
/mob/living/human/proc/human_tile_slide_redraw()
	if (client || !human_tile_slide_owned || !isnum(human_tile_slide_start) || human_tile_slide_time <= 0)
		return
	if (loc != human_tile_slide_turf)
		return
	var/left_time = human_tile_slide_time - slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod)
	if (left_time <= 0)
		return
	var/left = left_time / human_tile_slide_time
	var/lag_x = round(-human_tile_slide_dx * left, 0.01)
	var/lag_y = round(-human_tile_slide_dy * left, 0.01)
	if (!step_lag_drawn(lag_x, lag_y, left_time))
		pixel_w = lag_x
		pixel_z = lag_y
		human_tile_slide_queue(left_time)
	human_tile_slide_mount(lag_x, lag_y, left_time)

// Two steps of one body in a tick (a walked step, then a dodge or a push) ran
// animate() twice, and Dream Seeker drew the first slide's start on the last
// tile: a jump of about a tile (all modes video, Sekigahara trace). A slide's
// pixel_w/pixel_z start is set at once, and the animate waits for the end of
// the tick (/world/Tick), so the client gets one slide from the last start.
// Bodies whose slide starts at the end of this tick (human_tile_slide_queue). Made on first use.
var/global/list/human_tile_slides_pending = null
/// Starts this body's pixel_w/pixel_z slide to 0 over time at the end of the tick, replacing one queued earlier in the tick.
/mob/living/human/proc/human_tile_slide_queue(time)
	human_tile_slide_pending_time = time
	human_tile_slide_pending_rest = 0
	human_tile_slide_pending_flags = own_step_animate_flags()
	LAZYINITLIST(human_tile_slides_pending)
	human_tile_slides_pending[src] = TRUE

/// Returns TRUE while this body's pixel_w/pixel_z hold the start of a step slide that is drawn at the end of the tick.
/mob/living/proc/step_slide_pending()
	return FALSE

/mob/living/human/step_slide_pending()
	return !client && human_tile_slide_pending_time > 0

/// Runs the slides queued this tick (human_tile_slide_queue).
/proc/human_tile_slides_flush()
	if (!length(human_tile_slides_pending))
		return
	var/list/pending = human_tile_slides_pending
	human_tile_slides_pending = null
	for (var/mob/living/M as anything in pending)
		if (QDELETED(M))
			continue
		var/list/turned = M.turned_slide_pending
		if (turned)
			M.turned_slide_pending = null
			if (!M.client)
				M.step_lag_drawn(turned[1], turned[2], turned[3], TRUE)
		var/mob/living/simple_animal/animal = M
		if (istype(animal))
			if (animal.npc_smooth_pending_time > 0)
				animate(animal, pixel_w = 0, pixel_z = 0, time = animal.npc_smooth_pending_time, flags = animal.npc_smooth_pending_flags)
				animal.npc_smooth_pending_time = 0
			continue
		var/mob/living/human/H = M
		if (!istype(H))
			continue
		if (H.human_tile_slide_pending_time > 0)
			if (H.human_tile_slide_pending_rest > 0)
				animate(H, pixel_w = H.human_tile_slide_pending_mid_w, pixel_z = H.human_tile_slide_pending_mid_z, time = H.human_tile_slide_pending_time, flags = H.human_tile_slide_pending_flags)
				animate(pixel_w = 0, pixel_z = 0, time = H.human_tile_slide_pending_rest)
				H.human_tile_slide_pending_rest = 0
			else
				animate(H, pixel_w = 0, pixel_z = 0, time = H.human_tile_slide_pending_time, flags = H.human_tile_slide_pending_flags)
			H.human_tile_slide_pending_time = 0
		// A fall or stand-up after the slide's replace and before the lunge, which its ANIMATION_END_NOW would end (body_motion_posture_change).
		if (H.body_motion_posture_kind)
			var/kind = H.body_motion_posture_kind
			H.body_motion_posture_kind = 0
			H.body_motion_posture_draw(H.body_motion_posture_from, H.body_motion_posture_to, kind)
			H.body_motion_posture_from = null
			H.body_motion_posture_to = null
		// A lunge after the slide, so the client draws it from the slide's start, not a tile ahead.
		if (H.human_tile_lunge_pending)
			H.human_tile_lunge_pending = FALSE
			H.attack_lunge_draw(H.human_tile_lunge_x, H.human_tile_lunge_y)

// A lunge animated in the tick a step's slide is flushed was drawn from pixel_w 0
// on the new tile: a whole tile ahead (Sekigahara trace). It waits for the flush too.
/mob/living/human/queue_attack_lunge(dx, dy)
	if (client || !human_tile_slide_owned)
		return FALSE
	human_tile_lunge_pending = TRUE
	human_tile_lunge_x = dx
	human_tile_lunge_y = dy
	LAZYINITLIST(human_tile_slides_pending)
	human_tile_slides_pending[src] = TRUE
	return TRUE

/world/Tick()
	human_tile_slides_flush()
	if (free_view_straights)
		free_view_straight_tick()
	if (free_view_put)
		free_view_put_flush() // free_view/passing.dm
	..()

// The lag comes in as arguments: animate() leaves its end values on the rider at once, so his pixel_w already reads 0 here.
/// Draws a ridden mount on the same slide as its rider, lag_x and lag_y pixels closing over time. It follows him by forceMove.
/mob/living/human/proc/human_tile_slide_mount(lag_x, lag_y, time)
	var/mob/living/mount = riding ? riding_mob : null
	if (!istype(mount) || isDeleted(mount) || mount.client || !isturf(mount.loc) || mount.loc != loc)
		return
	if (mount.step_lag_drawn(lag_x, lag_y, time))
		return
	mount.pixel_w = lag_x
	mount.pixel_z = lag_y
	animate(mount, pixel_w = 0, pixel_z = 0, time = time)

// A clientless body hands its step drawing to human_tile_step_slide, so a
// step it did not walk itself (a dodge, a shove) was drawn as a jump of a
// whole tile in one frame (all modes video, a dodging Roman). Human Move()
// calls this after every real step.
/// Draws a one-tile step this clientless body did not walk itself as a short slide.
/mob/living/human/proc/human_tile_moved(atom/old_loc)
	// A one-tile stagger from a heavy thrown hit (hitby) is a throw of range 1:
	// it slides like a push. Longer throws keep the thrown look.
	if (client || !human_tile_slide_owned || human_tile_walking_step || riding || (throwing && range > 1))
		return
	if (!isturf(old_loc) || !isturf(loc) || old_loc.z != z || get_dist(old_loc, loc) != 1)
		return
	// Carried a tile by a craft's own move (craft_rigid_cargo, rigid_move.dm): she is
	// drawn by her shared offset, not a step, and a slide here drew her crew off the
	// deck for a frame at each tile she crossed (all modes video, Deep Crew boat).
	if (craft_carrying())
		return
	// One step reported twice (Move, then knockback_drawn after a forceMove) slid
	// it twice: drawn a tile back for a picture (all modes video trace). A slide
	// to this tile started this tick already draws it.
	if (human_tile_slide_turf == loc && human_tile_slide_start == world.time)
		return
	// Dragged by a walker: keep its pace.
	var/time = HUMAN_TILE_PUSH_SLIDE
	var/mob/living/human/puller = pulledby
	if (istype(puller) && puller.human_tile_walking_step && puller.human_tile_walk_time > 0)
		time = puller.human_tile_walk_time
	human_tile_step_slide((x - old_loc.x) * 32, (y - old_loc.y) * 32, time)

/// Takes back over one tick the tile a vehicle carrying this body just crossed (/datum/vehicle_offset/proc/carried_crossed), keeping a step's slide.
/mob/living/human/vehicle_carry_crossed(dx, dy)
	if (client || !human_tile_slide_owned)
		return
	var/tick = world.tick_lag
	var/lag_x = 0
	var/lag_y = 0
	var/left_time = 0
	if (isnum(human_tile_slide_start) && human_tile_slide_time > 0)
		left_time = human_tile_slide_time - slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod)
		if (left_time > 0)
			var/left = left_time / human_tile_slide_time
			lag_x = -human_tile_slide_dx * left
			lag_y = -human_tile_slide_dy * left
	pixel_w = round(lag_x - dx, 0.01)
	pixel_z = round(lag_y - dy, 0.01)
	human_tile_slide_queue(tick)
	if (left_time > tick)
		// The step goes on after the tick from where it has got to by then.
		var/kept = 1 - tick / left_time
		human_tile_slide_pending_mid_w = round(lag_x * kept, 0.01)
		human_tile_slide_pending_mid_z = round(lag_y * kept, 0.01)
		human_tile_slide_pending_rest = left_time - tick

/mob/living/human/knockback_drawn(atom/old_loc)
	human_tile_moved(old_loc)

/// Returns TRUE while agent_walk_step moves this body, so it drags what it pulls (/mob/living/Move).
/mob/living/human/pull_step_moving()
	return human_tile_walking_step

/// Draws A, which has moved by x, y pixels, (lag_x, lag_y) pixels from its place and slides it there over time.
/proc/tile_slide_draw(atom/movable/A, x, y, lag_x, lag_y, time)
	// animate() leaves the end values on the server, so these are its own offsets.
	if (core_hooks().maps_turned())
		// pixel_w and pixel_z keep to the screen, so with the map turned it would slide the wrong way.
		var/base_x = A.pixel_x
		var/base_y = A.pixel_y
		A.pixel_x = base_x + round(lag_x, 0.01)
		A.pixel_y = base_y + round(lag_y, 0.01)
		animate(A, pixel_x = base_x, pixel_y = base_y, time = time)
	else
		var/base_w = A.pixel_w
		var/base_z = A.pixel_z
		A.pixel_w = base_w + round(lag_x, 0.01)
		A.pixel_z = base_z + round(lag_y, 0.01)
		animate(A, pixel_w = base_w, pixel_z = base_z, time = time)
	for (var/client/C in clients)
		C.free_view?.straight_glide(A, x, y, lag_x, lag_y, time) // or a turned view throws it back at each step (free_view/straight.dm)

// Dream Seeker does not glide a whole-tile step, so a loose crate that someone
// walked into, rammed or hit with a throw hopped a tile in one frame (all modes
// video, 2026-12-22). People and animals slide their own shoves.
/// Shoves AM one tile in direction and draws an object's move as a short slide. by is whoever shoves it, if anyone. Returns what step() returns.
/proc/shove_step(atom/movable/AM, direction, mob/living/human/by)
	var/turf/from = AM.loc
	var/old_movement = AM.animate_movement
	. = step(AM, direction)
	if (!isobj(AM) || QDELETED(AM) || AM.loc == from || !isturf(from) || !isturf(AM.loc) || AM.z != from.z)
		return
	if (istype(by))
		by.human_tile_drag_slide(AM, from, HUMAN_TILE_PUSH_SLIDE)
	else
		AM.animate_movement = NO_STEPS
		tile_slide_draw(AM, (AM.x - from.x) * 32, (AM.y - from.y) * 32, (from.x - AM.x) * 32, (from.y - AM.y) * 32, HUMAN_TILE_PUSH_SLIDE + HUMAN_TILE_SLIDE_BUFFER * world.tick_lag)
	if (old_movement != NO_STEPS)
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(shove_step_done), AM, old_movement), HUMAN_TILE_PUSH_SLIDE + (HUMAN_TILE_SLIDE_BUFFER + 1) * world.tick_lag)

/// Gives a shoved object its own movement drawing back once its slide is over, unless someone now drags it.
/proc/shove_step_done(atom/movable/AM, old_movement)
	if (!QDELETED(AM) && !AM.pulledby && AM.animate_movement == NO_STEPS)
		AM.animate_movement = old_movement

// A thing dragged by a clientless walker moved a whole tile in one frame
// (all modes video: logs, crates, barrels, sheep). The walker draws it on a
// slide of the walker's pace that carries on from where it is drawn, as its
// own steps do. A dragged body slides itself at that pace (human_tile_moved).
/// Draws what this clientless walker dragged from from as a slide over the walker's step time.
/mob/living/human/proc/human_tile_drag_slide(atom/movable/dragged, turf/from, time)
	if (!istype(dragged) || !isturf(from) || !isturf(dragged.loc) || dragged.z != from.z || ishuman(dragged))
		return
	var/dx = (dragged.x - from.x) * 32
	var/dy = (dragged.y - from.y) * 32
	if (!dx && !dy)
		return
	time = max(1, time) + HUMAN_TILE_SLIDE_BUFFER * world.tick_lag
	if (istype(dragged, /mob/living/simple_animal))
		// Its own step hook stands down while it is dragged (npc_tile_step_moved).
		var/mob/living/simple_animal/animal = dragged
		animal.gait_moved(dx, dy, time)
		animal.npc_smooth_slide(dx, dy, time)
		return
	if (ismob(dragged))
		return
	var/lag_x = 0
	var/lag_y = 0
	var/ref = "\ref[dragged]"
	if (human_tile_drag_ref == ref && isnum(human_tile_drag_start) && human_tile_drag_time > 0)
		var/left = 1 - slide_elapsed(human_tile_drag_start, human_tile_drag_start_tod) / human_tile_drag_time
		if (left > 0)
			lag_x = -human_tile_drag_dx * left
			lag_y = -human_tile_drag_dy * left
	lag_x -= dx
	lag_y -= dy
	if (abs(lag_x) > HUMAN_TILE_SLIDE_MAX || abs(lag_y) > HUMAN_TILE_SLIDE_MAX)
		lag_x = -dx
		lag_y = -dy
	// The engine's own one-tick step drawing fought the slide (the crate jerked
	// 11-36 px back and forth). Dream Seeker does not glide whole-tile steps
	// anyway, so a dragged object keeps NO_STEPS.
	dragged.animate_movement = NO_STEPS
	tile_slide_draw(dragged, dx, dy, lag_x, lag_y, time)
	human_tile_drag_ref = ref
	human_tile_drag_start = world.time
	human_tile_drag_start_tod = world.timeofday
	human_tile_drag_time = time
	human_tile_drag_dx = -lag_x
	human_tile_drag_dy = -lag_y

/// The clients whose camera follows this clientless body.
/mob/living/human/proc/human_tile_followers()
	. = list()
	for (var/client/C in clients)
		if (C.eye == src && C.mob != src && !(C.mob && C.mob.shakecamera))
			. += C

/// Draws each following camera where the body's step slide is now and animates it to
/// the end of the slide. Returns TRUE while a camera follows and the slide has time left.
/mob/living/human/proc/human_tile_follow_resync()
	if (client || !isnum(human_tile_slide_start) || human_tile_slide_time <= 0)
		return FALSE
	var/left_time = human_tile_slide_time - slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod)
	if (left_time <= 0)
		return FALSE
	var/list/followers = human_tile_followers()
	if (!followers.len)
		return FALSE
	var/left = left_time / human_tile_slide_time
	var/draw_x = round(-human_tile_slide_dx * left, 0.01)
	var/draw_y = round(-human_tile_slide_dy * left, 0.01)
	for (var/client/C in followers)
		var/list/at = step_lag_screen(draw_x, draw_y, C.dir)
		C.pixel_w = at[1]
		C.pixel_z = at[2]
		animate(C, pixel_w = 0, pixel_z = 0, time = left_time)
	return TRUE

// Dream Seeker 516.1693 drops the client-offset animation on about one step in
// six for a camera that follows another body (measured 2026-12-20; animations
// on the body itself never drop), so that step's camera jumped the whole tile
// while the body slid and the walker swung up to 35 px off centre. Redrawing
// the camera's slide every tick bounds a dropped animation to one tick of
// motion: the next tick puts the camera back where the body is drawn.
// A sleeping loop, not the timer subsystem: timers queued behind a busy
// controller tick ran a tick late now and then, and the camera stalled
// (measured 2026-12-20, 5 stalls in 8 clips against 0 in 16).
/// Keeps redrawing the following cameras' slide each tick until no slide or camera is left.
/mob/living/human/proc/human_tile_follow_run()
	set waitfor = FALSE
	sleep(world.tick_lag)
	while (!isDeleted(src) && human_tile_follow_resync())
		sleep(world.tick_lag)
	human_tile_follow_loop = FALSE

/datum/human_subtile_pulse
	should_save = FALSE
	var/mob/living/human/actor // holder
	var/turf/destination
	var/direction
	var/sx
	var/sy
	var/list/before
	var/armed = TRUE
	var/invalid = FALSE
	var/restoring = FALSE
	var/engine_return
	// A sideways try after the straight pulse was blocked.
	var/slide = FALSE

/datum/human_subtile_transaction
	should_save = FALSE
	var/mob/living/human/actor // holder
	var/client/owner
	var/end_time
	var/start_time
	var/cancelled = FALSE
	var/list/expected
	var/list/observations = list()
	var/total_distance = 0
	var/completed = FALSE
	var/legacy_posture = FALSE
	var/paid_posture
	var/initial_prone
	var/initial_lying
	var/attempted = FALSE
	var/fine_step = FALSE

// An operation-owned, nonyielding handoff. This is not yet wired to the saver
// or movement admission; it does not authorize a save or change any lock.
/datum/human_subtile_save_request
	should_save = FALSE
	var/mob/living/human/actor // holder
	var/datum/persistence_world_operation/operation
	var/turf/origin
	var/list/position
	var/captured = FALSE
	var/serialized = FALSE
	var/spatial_attached = FALSE
	var/saved_ref = 0
	var/saved_z = 0
	var/encoded_origin_checked = FALSE
	var/encoded_present_slots_checked = FALSE
	var/encoded_anchor_checked = FALSE
	var/reciprocal_links_checked = FALSE
	var/encoded_links_checked = FALSE
	proc/acknowledge(mob/living/human/H, datum/human_subtile_transaction/T)
		if(captured || !H || isDeleted(H) || actor != H || H.human_subtile_save_request != src || !operation || !operation.current(operation.storage, "save")) return FALSE
		if(H.human_subtile_pulse || !H.human_subtile_shape() || !H.human_subtile_unlinked() || H.pulling || subtile_pull_ownership.owners[H]) return FALSE
		if(H.human_subtile_transaction != T || (T && (T.actor != H || T.cancelled))) return FALSE
		var/turf/start = H.loc
		var/list/current = H.human_subtile_snapshot()
		if(T && !human_subtile_same(T.expected, current)) return FALSE
		// The entire handoff is synchronous; no hook, native move or wait here.
		origin = start
		// Freeze the actual tile in the same nonyielding observation as loc.
		// Fractional movement is transient; never export it into the save.
		position = list("x" = start.x, "y" = start.y, "z" = start.z, "sx" = 0, "sy" = 0)
		captured = TRUE
		return TRUE
	proc/release()
		if(actor && actor.human_subtile_save_request == src)
			actor.human_subtile_save_request = null
		actor = null
		operation = null
		origin = null
		position = null
		return

/// Asks to record this mob's exact position for a save. Returns the request, or null if it cannot.
/mob/living/human/proc/request_human_subtile_save_position(datum/persistence_world_operation/operation)
	if(!operation || !operation.current(operation.storage, "save") || human_subtile_save_request) return null
	var/datum/human_subtile_save_request/request = new
	request.actor = src
	request.operation = operation
	human_subtile_save_request = request
	if(!operation.track_human_spatial_request(request))
		request.release()
		return null
	if(!human_subtile_transaction && !human_subtile_pulse)
		request.acknowledge(src, null)
	return request

/// Returns a list of this mob's tile and pixel offset position.
/mob/living/human/proc/human_subtile_snapshot()
	return list("x" = x, "y" = y, "z" = z, "sx" = step_x, "sy" = step_y)

/// Returns TRUE when the two position lists a and b are valid and identical.
/proc/human_subtile_same(list/a, list/b)
	if (!islist(a) || !islist(b) || a.len != 5 || b.len != 5)
		return FALSE
	var/static/list/position_keys = list("x", "y", "z", "sx", "sy")
	for (var/key in position_keys)
		if (!(key in a) || !(key in b) || !isnum(a[key]) || !isnum(b[key]) || a[key] != round(a[key]) || b[key] != round(b[key]) || a[key] != b[key])
			return FALSE
	return TRUE

// Players keep walking during a world save. Saves are tile-only for humans:
// a body is saved on the tile it occupies when its entry is written, with no
// movement offset, and the tile walk/sweep keep exactly one saved parent.
// Motion never releases load, dimension or startup holds. A busy restart may
// move only under its own currently admitted save operation.
/// Returns TRUE when a save operation is active and mobs may still be moved by sub-tile motion.
/proc/human_subtile_save_motion_allowed()
	var/datum/persistence_world_operation/operation = persistence_active_operation
	var/map_storage/storage = operation ? operation.storage : null
	return operation && storage && operation.current(storage, "save") && !persistence_load_recovery_required && !storage.dimension_recovery_required && !storage.dimension_budget_hold && !persistence_restart.startup_hold && ((!persistence_restart.busy && !operation.restart_transaction) || (persistence_restart.busy && operation.restart_transaction == persistence_restart))

// A free-moving body stands on the tile under its centre. BYOND itself files
// a moving atom under the tile holding its bounding box's lower-left corner, so
// walking east or north kept the old tile for the whole 32px while walking west
// or south switched after 2px. After each native move the body is filed again
// under its centre tile (human_subtile_anchor), with an offset of -16 to 15px.
// Assigning loc directly fires no Enter/Exit/Entered/Exited and leaves the
// body's pixel position, collision and covered turfs (locs) exactly as they
// were; turf events still follow what the body overlaps. The next native move
// files it by its corner again, so this runs after every one.
// A person on a moving deck is filed under the deck tile beneath them, and
// the deck's own offset (vehicle_offset.dm) can add up to -16 more.
/// Returns TRUE when this mob is on a turf with the normal body shape needed for sub-tile movement.
/mob/living/human/proc/human_subtile_shape()
	var/low = vehicle_offset_riders[src] ? -32 : -16
	return isturf(loc) && world.icon_size == 32 && bound_x == 0 && bound_y == 0 && bound_width == 32 && bound_height == 32 && isnum(step_x) && isnum(step_y) && step_x >= low && step_x < 32 && step_y >= low && step_y < 32 && step_x == round(step_x) && step_y == round(step_y)

// Something can leave a body between whole pixels (pixloc 6240.5 was seen on
// Gaia after walking into a tree). human_subtile_shape() then refuses every
// input, so the player can never move again, even by reconnecting or jumping
// by x/y. Round the offset back onto the pixel grid before input is judged.
/// Rounds this mob's pixel offsets to whole pixels. Returns TRUE when it changed them.
/mob/living/human/proc/human_subtile_snap_fraction()
	if (!isturf(loc) || !isnum(step_x) || !isnum(step_y))
		return FALSE
	var/sx = round(step_x, 1)
	var/sy = round(step_y, 1)
	if (sx == step_x && sy == step_y)
		return FALSE
	step_x = sx
	step_y = sy
	human_subtile_anchor()
	human_subtile_offset_owned = !!(step_x || step_y)
	return TRUE

// File the body under the tile beneath its centre. Returns TRUE if it moved.
/// Snaps this mob to the nearest tile when it has a plain body shape. Returns TRUE on success.
/mob/living/human/proc/human_subtile_anchor()
	if (!isturf(loc) || bound_x || bound_y || bound_width != 32 || bound_height != 32 || !isnum(step_x) || !isnum(step_y))
		return FALSE
	var/px = x * 32 + step_x
	var/py = y * 32 + step_y
	// round() with one argument is floor.
	var/cx = round((px + 16) / 32)
	var/cy = round((py + 16) / 32)
	if (cx == x && cy == y)
		return FALSE
	var/turf/T = locate(cx, cy, z)
	if (!T)
		return FALSE
	var/turf/old_loc = loc
	loc = T
	step_x = px - cx * 32
	step_y = py - cy * 32
	// A raw loc change: views of the level below follow it (open_air_view.dm).
	if (open_air_view_any)
		open_air_view_moved(src, old_loc)
	// The centre tile decides indoors: a step can touch a roofed area before
	// the centre crosses, so the roof view follows the re-filing too.
	if (old_loc.loc != T.loc)
		process_static_roofs()
	update_directional_cover()
	return TRUE

/// Like human_subtile_ll(), but on a deck carried at an offset (a ship or hull under way) both the tile and the offsets are measured from her grid, not the world's: a step there ends where her planks line up, so walking fore or aft covers a whole plank whichever way she carries them, and corners and crates stay on the tiles she sees.
/mob/living/human/proc/human_subtile_deck_ll()
	var/list/ll = human_subtile_ll()
	var/list/place = vehicle_offset_deck_place(src)
	var/datum/vehicle_offset/O = place ? place[1] : null
	if (O && (O.ox || O.oy))
		var/px = ll[1] * 32 + ll[3] - O.ox
		var/py = ll[2] * 32 + ll[4] - O.oy
		// round() with one argument is floor.
		ll[1] = round(px / 32)
		ll[2] = round(py / 32)
		ll[3] = px - ll[1] * 32
		ll[4] = py - ll[2] * 32
	return ll

// The body's position as BYOND's own lower-left filing: list(tile x, tile y,
// offset x, offset y) with offsets 0-31. Pixel arithmetic that walks to the
// next alignment or lists covered tiles uses this form.
/// Returns the tile and pixel offset of this mob's lower left corner as a list.
/mob/living/human/proc/human_subtile_ll()
	var/tx = x
	var/ty = y
	var/sx = step_x
	var/sy = step_y
	while (sx < 0)
		tx--
		sx += 32
	while (sx >= 32)
		tx++
		sx -= 32
	while (sy < 0)
		ty--
		sy += 32
	while (sy >= 32)
		ty++
		sy -= 32
	return list(tx, ty, sx, sy)

/// Returns TRUE when sub-tile movement is on and this mob can move that way in direction.
/mob/living/human/proc/human_subtile_eligible(direction)
	return human_subtile_enabled && human_subtile_ready(direction)

/// Returns TRUE when this mob is in a state where it may take a sub-tile step in direction.
/mob/living/human/proc/human_subtile_ready(direction)
	var/static/list/valid_directions
	if(!valid_directions)
		valid_directions = list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)
	if (persistence_save_in_progress && pulling && subtile_pull_ownership.owners[pulling])
		return FALSE
	return !subtile_pull_ownership.owners[src] && human_subtile_shape() && (direction in valid_directions) && !stat && canmove && !transforming && !lying && !prone && !crouching && !restrained() && (!pinned || !pinned.len) && human_subtile_ride_unlinked() && (!human_subtile_trench_crossing(direction) || human_subtile_climb_ready())

// Climbing into or out of a trench (or onto a bridge or frame over one) waits
// inside turf Enter/Exit. A sleeping Enter/Exit fails the native pixel Move at
// once, so a smooth step would stall at the edge. From a tile-aligned position,
// such a crossing takes the ordinary tile path, which owns that climb.
/// Returns TRUE when a step in direction would cross a trench edge from a tile-aligned position.
/mob/living/human/proc/human_subtile_trench_crossing(direction)
	if (step_x || step_y || !isturf(loc))
		return FALSE
	var/turf/origin = loc
	var/level = origin.trench_climb_level()
	var/list/fronts = list(direction)
	if (direction & (direction - 1))
		fronts += direction & (NORTH | SOUTH)
		fronts += direction & (EAST | WEST)
	for (var/front_direction in fronts)
		var/turf/front = get_step(origin, front_direction)
		if (front && front.trench_climb_level() != level)
			return TRUE
	return FALSE

// A free slide at an offset that would reach a trench edge takes the tile path
// instead: that step aligns the body, and the next aligned step owns the climb.
/// Returns TRUE when a trench edge is just ahead in direction.
/mob/living/human/proc/human_subtile_trench_near(direction)
	if (!isturf(loc))
		return FALSE
	var/list/fronts = list(direction)
	if (direction & (direction - 1))
		fronts += direction & (NORTH | SOUTH)
		fronts += direction & (EAST | WEST)
	var/level = null
	for (var/turf/T in locs)
		var/here = T.trench_climb_level()
		if (isnull(level))
			level = here
		else if (here != level)
			return TRUE
		for (var/front_direction in fronts)
			var/turf/front = get_step(T, front_direction)
			if (front && front.trench_climb_level() != level)
				return TRUE
	return FALSE

// Free-movement trench climbs. A body walks freely up to the edge and climbs
// from wherever it stands, keeping its sideways offset when the tiles beyond
// allow it. Pulling a living body or being grabbed keeps the tile path.
/// Returns TRUE when this mob can start a sub-tile climb.
/mob/living/human/proc/human_subtile_climb_ready()
	return human_subtile_enabled && !human_subtile_climbing && !human_subtile_transaction && human_subtile_shape() && !stat && canmove && !transforming && !lying && !prone && !crouching && !restrained() && (!pinned || !pinned.len) && human_subtile_unlinked() && !driver && !buckled && !subtile_pull_ownership.owners[src] && (!pulling || (isturf(pulling.loc) && !isliving(pulling))) && (!grabbed_by || !grabbed_by.len) && mob_size > MOB_SMALL && ((!step_x && !step_y) || human_subtile_offset_owned)

// The turfs a 32x32 body covers at tile (tx, ty) with offset (sx, sy).
/// Returns the list of turfs covered by a body at tile tx, ty with pixel offsets sx and sy.
/mob/living/human/proc/human_subtile_cover(tx, ty, sx, sy)
	. = list()
	for (var/cx in tx to (sx ? tx + 1 : tx))
		for (var/cy in ty to (sy ? ty + 1 : ty))
			var/turf/T = locate(cx, cy, z)
			if (T)
				. += T

// Whether moving the body by (dx, dy) pixels would reach a tile at another
// climb level, or leave a trench turf for one, where turf Enter/Exit waits.
// The climb starts at the first overlap, both into and out of a trench.
/// Returns TRUE when a small move of dx and dy would take this mob over a trench edge.
/mob/living/human/proc/human_subtile_pulse_climbs(dx, dy)
	if (!isturf(loc))
		return FALSE
	var/list/ll = human_subtile_ll()
	var/tx = ll[1]
	var/ty = ll[2]
	var/sx = ll[3] + dx
	var/sy = ll[4] + dy
	while (sx < 0)
		tx--
		sx += 32
	while (sx >= 32)
		tx++
		sx -= 32
	while (sy < 0)
		ty--
		sy += 32
	while (sy >= 32)
		ty++
		sy -= 32
	var/turf/oldloc = locate(ll[1], ll[2], z)
	var/turf/newloc = locate(tx, ty, z)
	if (!oldloc || !newloc)
		return FALSE
	var/list/before = human_subtile_cover(ll[1], ll[2], ll[3], ll[4])
	var/list/after = human_subtile_cover(tx, ty, sx, sy)
	var/old_level = oldloc.trench_climb_level()
	var/new_level = newloc.trench_climb_level()
	for (var/turf/T in after - before)
		if (T.trench_climb_level() != old_level)
			return TRUE
	for (var/turf/T in before - after)
		if (istype(T, /turf/floor/trench) && T.trench_climb_level() != new_level)
			return TRUE
	return FALSE

// The cardinal part of a step that would climb, vertical first, or 0.
/// Tries to climb over a trench edge in direction. Returns TRUE when one part of the move climbs.
/mob/living/human/proc/human_subtile_climb_direction(direction)
	for (var/part in list(direction & (NORTH | SOUTH), direction & (EAST | WEST)))
		if (!part)
			continue
		var/dx = (part == EAST) ? 2 : (part == WEST) ? -2 : 0
		var/dy = (part == NORTH) ? 2 : (part == SOUTH) ? -2 : 0
		if (human_subtile_pulse_climbs(dx, dy))
			return part
	return 0

// Whether the body could stand at (tx, ty) with offset (sx, sy) after a climb.
/// Returns TRUE when the tiles at tx, ty with offsets sx and sy are clear for a climb.
/mob/living/human/proc/human_subtile_climb_open(tx, ty, sx, sy)
	var/list/cover = human_subtile_cover(tx, ty, sx, sy)
	if (cover.len != (sx ? 2 : 1) * (sy ? 2 : 1))
		return FALSE
	var/level = null
	for (var/turf/T in cover)
		if (!human_subtile_slide_open(T))
			return FALSE
		if (isnull(level))
			level = T.trench_climb_level()
		else if (T.trench_climb_level() != level)
			return FALSE
		if (map && map.check_caribbean_block(src, T))
			return FALSE
		for (var/mob/living/M in storey_contents(T, src))
			if (M != src && M.density && !swap_passable(M))
				return FALSE
	return TRUE

// Where a climb lands: the next row (or column) along the climb, keeping the
// sideways offset when the tiles there allow it, else the nearer open tile.
/// Returns the position a climb in direction would land on, or null if there is none.
/mob/living/human/proc/human_subtile_climb_target(direction)
	var/vertical = direction & (NORTH | SOUTH)
	var/list/ll = human_subtile_ll()
	var/tx = ll[1]
	var/ty = ll[2]
	var/sx = ll[3]
	var/sy = ll[4]
	switch (direction)
		if (NORTH)
			ty++
			sy = 0
		if (SOUTH)
			ty = sy ? ty : ty - 1
			sy = 0
		if (EAST)
			tx++
			sx = 0
		if (WEST)
			tx = sx ? tx : tx - 1
			sx = 0
	var/side = vertical ? sx : sy
	if (human_subtile_climb_open(tx, ty, sx, sy))
		return list(tx, ty, sx, sy)
	if (!side)
		return null
	// Prefer the tile the body overlaps most.
	var/list/choices = (side < 16) ? list(0, 1) : list(1, 0)
	for (var/shift in choices)
		var/cx = vertical ? tx + shift : tx
		var/cy = vertical ? ty : ty + shift
		if (human_subtile_climb_open(cx, cy, vertical ? 0 : sx, vertical ? sy : 0))
			return list(cx, cy, vertical ? 0 : sx, vertical ? sy : 0)
	return null

/// Climbs over a trench edge in direction. Returns TRUE when it did.
/mob/living/human/proc/human_subtile_trench_climb(direction)
	var/list/target = human_subtile_climb_target(direction)
	if (!target)
		return FALSE
	var/list/ll = human_subtile_ll()
	var/turf/origin = locate(ll[1], ll[2], z)
	if (!origin)
		return FALSE
	var/turf/destination = locate(target[1], target[2], z)
	var/from_level = origin.trench_climb_level()
	var/to_level = destination.trench_climb_level()
	if (from_level == to_level)
		return FALSE
	var/down = to_level > from_level
	var/action = "exit a trench"
	if (down)
		action = istype(origin, /turf/floor/trench) ? "climb down" : "enter a trench"
	else if (locate(/obj/covers/repairedfloor) in destination)
		action = "climb on a bridge"
	else if (locate(/obj/structure/vehicleparts/frame) in destination)
		action = "climb on a frame"
	var/turf/floor/trench/edge = istype(destination, /turf/floor/trench) ? destination : origin
	if (istype(edge) && world.time > edge.message_cooldown + 30)
		visible_message(SPAN_NOTICE("[src] starts to [action]."))
		edge.message_cooldown = world.time
	dir = direction
	var/list/start = human_subtile_snapshot()
	human_subtile_climbing = TRUE
	var/datum/storey_climb/by_hand/climb = down ? null : trench_climb_out(destination, 20, origin) // hand_climbs.dm
	if (down)
		loft_slide_claim(10) // in time for the step down
	var/climbed = do_after(src, down ? 5 : 20, destination, needhand = FALSE)
	human_subtile_climbing = FALSE
	if (!climbed || !human_subtile_same(start, human_subtile_snapshot()) || !human_subtile_climb_ready() || !human_subtile_climb_open(target[1], target[2], target[3], target[4]))
		hand_climb_back(climb)
		return FALSE
	var/atom/movable/pulled = pulling
	if (down)
		climb = trench_step_down(destination, origin)
	if (!trench_climb_place_offset(src, destination, target[3], target[4]))
		hand_climb_back(climb)
		return FALSE
	if (climb)
		hand_climb_on(climb)
	if (pulled && pulling == pulled && !isliving(pulled))
		pulled.forceMove(destination)
	living_movement_completed()
	return TRUE

// Free and fine input never take ownership of a link. Pulling slides too:
// living/Move drags the pulled object onto each tile the body clears.
/// Returns TRUE when this mob may take a fine sub-tile step in direction.
/mob/living/human/proc/human_subtile_fine_ready(direction)
	return human_subtile_eligible(direction) && !driver && (!pulling || isturf(pulling.loc)) && ((!step_x && !step_y) || human_subtile_offset_owned)

/// Turns on sub-tile movement by default once the mob is ready to move in direction. Returns TRUE if it did.
/mob/living/human/proc/human_subtile_initialize_default(direction)
	// Wait for an eligible input, after construction/placement/load. Do not adopt
	// arbitrary legacy offsets, replay workers, or bypass the setter's safety.
	if (human_subtile_default_pending && human_subtile_ready(direction) && ((!step_x && !step_y) || human_subtile_offset_owned))
		return set_human_subtile(TRUE)
	return FALSE

// Pulling and open menus keep smooth movement: living/Move drags the pulled
// object behind each tile crossing, and menus only record their source window.
/// Returns TRUE when nothing is carrying, riding, pulling or otherwise attached to this mob.
/mob/living/human/proc/human_subtile_unlinked()
	return !buckled && !riding && !riding_mob && !using_drone && !control_object && !incorporeal_move && !pulledby && (!grab_list || !grab_list.len) && (!grabbed_by || !grabbed_by.len) && !istype(using_object, /obj/item/weapon/gun/projectile/automatic/stationary) && !using_cannon && !football

// A rider moves freely too: its mount follows every pulse
// (human_subtile_mount_follow). Saves and crawls still treat riding as linked,
// so this asks human_subtile_unlinked() with only the ride itself set aside.
/// Returns TRUE when this mob is unattached, treating being a rider as detached for the check.
/mob/living/human/proc/human_subtile_ride_unlinked()
	if (!riding || !riding_mob)
		return human_subtile_unlinked()
	var/mount = riding_mob
	riding = FALSE
	SET_LAZY(riding_mob, null)
	. = human_subtile_unlinked()
	riding = TRUE
	SET_LAZY(riding_mob, mount)

// Identifies a still-valid passive recipe view. It no longer gates movement:
// admission follows human_subtile_unlinked() above for every using_object.
/// Returns TRUE when user may keep using this object's UI while moving smoothly. Returns FALSE by default.
/atom/movable/proc/allows_smooth_movement_ui(mob/living/human/user)
	return FALSE

/// Closes a stack recipe view that could go stale before the mob moves smoothly.
/mob/living/human/proc/human_subtile_prepare_ui_movement()
	if (!(human_subtile_enabled || human_subtile_default_pending || human_subtile_offset_owned))
		return
	if (!istype(using_object, /obj/item/stack) || using_object.allows_smooth_movement_ui(src))
		return
	// Close a stale recipe view after a hand switch, drop, transfer or depleted
	// stack, so its refresh/close callbacks never target a stack no longer held.
	// Other object-use links stay put; this does not gate movement.
	unset_using_object()
	if (client)
		client << browse(null, "window=stack")

/// Returns TRUE when sub-tile movement can handle an input in direction, or when the tile move is safe.
/mob/living/human/proc/human_subtile_input_supported(direction)
	human_subtile_initialize_default(direction)
	// Never let the tile-aligned legacy fallback move a member of an owned pair
	// while save admission settles it, including an owned pulled follower.
	if (persistence_save_in_progress && (subtile_pull_ownership.owners[src] || (pulling && subtile_pull_ownership.owners[pulling])))
		return FALSE
	// Unsupported transitions keep the legacy path only when tile-aligned.
	// A restored capsule also owns a physical offset while the opt-in is off.
	if (!human_subtile_enabled && !human_subtile_offset_owned)
		return TRUE
	if (!step_x && !step_y)
		return TRUE
	return human_subtile_eligible(direction) || human_subtile_posture_ready(direction) || human_subtile_pull_ready(direction)

// Crawling has its own legacy wait and admission. Let that paid path recover
// an owned offset without making unconscious/restrained/linked bodies eligible.
/// Returns TRUE when this mob can continue a posture move in direction while offset from a tile.
/mob/living/human/proc/human_subtile_posture_ready(direction)
	var/static/list/valid_directions
	if(!valid_directions)
		valid_directions = list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)
	return !subtile_pull_ownership.owners[src] && human_subtile_offset_owned && (step_x || step_y) && human_subtile_shape() && (direction in valid_directions) && (prone || lying) && !stat && !transforming && !paralysis && !stunned && !sleeping && !(status_flags & FAKEDEATH) && !restrained() && weakened <= 10 && has_limbs && (!pinned || !pinned.len) && human_subtile_unlinked()

/// Returns TRUE when owner may drive this mob's posture move.
/mob/living/human/proc/human_subtile_posture_authority(client/owner)
	return client == owner && (!owner || (owner.mob == src && owner.canmove))

/// Moves this mob to turf n as part of a posture move such as crawling. Returns TRUE if it moved.
/mob/living/human/proc/human_subtile_posture_move(turf/n)
	var/direct = get_dir(loc, n)
	if (!human_subtile_posture_ready(direct) || n != get_step(src, direct) || !human_subtile_posture_authority(client))
		return FALSE
	// Called only after proning/scramble already consumed its original wait.
	// Zero duration retains that cadence; at most sixteen native collision
	// pulses align moving axes, with one pair of completion hooks.
	return human_subtile_travel(n, direct, world.time, TRUE)

// Called after the original posture admission, before its paid wait. A handled
// attempt owns the entire interval, including an early collision/cancellation.
// This profile is client locomotion; NPC/linked bodies keep their legacy path.
// Smooth walking may pull, but a pulling crawl stays on the legacy path.
/// Returns TRUE when owner may drive this mob's crawl.
/mob/living/human/proc/human_subtile_crawl_authority(client/owner)
	return owner && client == owner && owner.mob == src && owner.canmove

/// Returns TRUE when this mob is in a state to crawl in direction.
/mob/living/human/proc/human_subtile_crawl_ready(direction)
	var/static/list/valid_directions
	if(!valid_directions)
		valid_directions = list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)
	return human_subtile_shape() && (direction in valid_directions) && (prone || lying) && !stat && !transforming && !crouching && !paralysis && !stunned && !sleeping && !(status_flags & FAKEDEATH) && !restrained() && weakened <= 10 && has_limbs && (!pinned || !pinned.len) && human_subtile_unlinked() && !pulling && ((!step_x && !step_y) || human_subtile_offset_owned) && !human_subtile_trench_crossing(direction)

/// Crawls this mob toward turf n over duration while in posture. Returns TRUE if it moved.
/mob/living/human/proc/human_subtile_crawl_move(turf/n, duration, posture)
	// From the anchor tile: a body between tiles overlaps n, so get_dir(src, n) is 0.
	var/direct = get_dir(loc, n)
	if (human_subtile_transaction || human_subtile_pulse || !scrambling || !human_subtile_crawl_ready(direct) || !human_subtile_crawl_authority(client) || n != get_step(src, direct) || !(posture in list("prone", "scramble")) || !isnum(duration) || duration <= 0 || duration >= INFINITY)
		return FALSE
	if (human_subtile_default_pending)
		set_human_subtile(TRUE)
	if (!human_subtile_enabled)
		return FALSE
	var/deadline = world.time + duration
	if (client)
		client.move_delay = max(client.move_delay, deadline)
	// A held key crawls freely like walking: a whole tile's distance from
	// wherever the body is, sliding along walls, stopping on release.
	human_subtile_travel(n, direct, deadline, FALSE, posture, (held_movement_direction() == direct) ? FINE_STEP_HELD : FALSE)
	return TRUE

/// Turns sub-tile movement on or off for this mob. Returns FALSE when it cannot change right now.
/mob/living/human/proc/set_human_subtile(enabled)
	if (human_subtile_transaction || human_subtile_pulse || subtile_pull_ownership.owners[src] || !human_subtile_shape())
		return FALSE
	if (!enabled && (step_x || step_y))
		return FALSE
	human_subtile_enabled = !!enabled
	human_subtile_default_pending = FALSE
	if (!enabled)
		human_subtile_offset_owned = FALSE
		human_subtile_release_glide()
		if (client && client.human_subtile_visual_actor == src)
			client.human_subtile_release_visuals()
	return TRUE

// This narrow hook is adapted explicitly by the headless fixture. Production
// always requires the same real client/body and ordinary movement permission.
/// Returns TRUE when owner is the client currently driving this mob.
/mob/living/human/proc/human_subtile_authority(client/owner)
	return owner && client == owner && owner.mob == src && owner.canmove && owner.moving

// Same arithmetic as the existing cardinal client.Move epilogue, captured BEFORE
// sleeping. The disabled path still executes the original epilogue unchanged.
// A held key used to wait for the deadline tick and then one more scan tick
// before its next step. Chained held steps keep that pace, so smooth walking
// and running are no faster than before; only the stop at tile centres is gone.
// Whole ticks are rounded up, but world.time is a float: a duration meant as
// a whole number of ticks (the hill pace) can come back a hair over it, which
// cost a whole extra tick now and then. A twentieth of a tick counts as noise.
/// Returns the time to hold a step of the given duration, rounded up to whole ticks.
/mob/living/human/proc/human_subtile_held_pace(duration)
	var/ticks = ceil(duration / world.tick_lag - 0.05)
	return (max(1, ticks) + 1) * world.tick_lag

/// Returns the deadline for a step, adjusted for this mob's movement speed and traits.
/mob/living/human/proc/human_subtile_deadline(raw_deadline, now, ordinal = FALSE)
	var/multiplier = movement_speed_multiplier
	if (find_trait("Slowness"))
		multiplier *= 0.85
	else if (find_trait("Agile"))
		multiplier *= 1.15
	else if (original_job_title == "Tuy Phai")
		multiplier *= 1.25
	if (find_trait("Gigantism"))
		multiplier *= 0.9
	var/delay = raw_deadline
	if (delay > now)
		delay -= now
	delay /= multiplier
	if (ordinal)
		delay *= ROOT2_FAST
	return now + delay

// Whether a body could stand on T ahead, judged without calling Enter (trench
// and other turfs sleep or have side effects there). Native collision still
// decides every pulse; this only picks which way to slide.
/// Returns TRUE when turf T has nothing solid in it that would block a sliding step.
/mob/living/human/proc/human_subtile_slide_open(turf/T)
	if (!T || T.density)
		return FALSE
	for (var/atom/movable/A in storey_contents(T, src))
		if (A != src && A.density && !istype(A, /mob))
			return FALSE
	return TRUE

// Walking straight into a tree trunk slips sideways around it instead of
// stopping dead, so trees never wall off a path. Only trunks the next pulse
// would actually touch count (tree trunks block a small box, see
// fit_trunk_bounds in wild.dm). The body steps toward the side of the trunk
// its centre is already on; if that side is blocked it tries the other.
// Native collision still decides each try. Only the tiles the next pulse
// would cover are read, so this stays cheap on every pulse.
/// Returns sideways slide offsets that carry this body around a tree trunk ahead in direction, or an empty list.
/mob/living/human/proc/human_subtile_trunk_slides(direction)
	. = list()
	if (!direction || (direction & (direction - 1)) || !isturf(loc))
		return .
	var/vertical = direction & (NORTH | SOUTH)
	var/list/ll = human_subtile_ll()
	var/bx = ll[1] * 32 + ll[3]
	var/by = ll[2] * 32 + ll[4]
	var/nx = bx + ((direction & EAST) ? 2 : (direction & WEST) ? -2 : 0)
	var/ny = by + ((direction & NORTH) ? 2 : (direction & SOUTH) ? -2 : 0)
	var/ntx = round(nx / 32)
	var/nty = round(ny / 32)
	var/trunk_centre = null
	for (var/turf/T in human_subtile_cover(ntx, nty, nx - ntx * 32, ny - nty * 32))
		for (var/obj/structure/wild/W in T) // any storey: a trunk rises through every storey
			if (!W.trunk_fitted || !W.density)
				continue
			var/wx = W.x * 32 + W.bound_x
			var/wy = W.y * 32 + W.bound_y
			if (nx < wx + W.bound_width && nx + 32 > wx && ny < wy + W.bound_height && ny + 32 > wy)
				trunk_centre = vertical ? wx + W.bound_width / 2 : wy + W.bound_height / 2
				break
		if (!isnull(trunk_centre))
			break
	if (isnull(trunk_centre))
		return .
	var/body_centre = (vertical ? bx : by) + 16
	var/first = (body_centre < trunk_centre) ? -2 : 2
	. += list(vertical ? list(first, 0) : list(0, first))
	. += list(vertical ? list(-first, 0) : list(0, -first))
	return .

// Graal-style sliding for a blocked free or held slide. Diagonals slide along
// a wall on either axis. A straight move that clips a corner shifts sideways
// toward the open tile ahead (a doorway), or to the nearer alignment when
// it is within 12px of one.
/// Returns a list of the small slide offsets to try when moving in direction is blocked.
/mob/living/human/proc/human_subtile_slide_attempts(direction)
	. = list()
	if (direction & (direction - 1))
		. += list(list((direction & EAST) ? 2 : -2, 0))
		. += list(list(0, (direction & NORTH) ? 2 : -2))
		return .
	var/vertical = direction & (NORTH | SOUTH)
	var/list/ll = human_subtile_deck_ll()
	var/offset = vertical ? ll[3] : ll[4]
	if (!offset || !isturf(loc))
		return .
	// With an offset along the travel axis, east/north fronts sit a tile further on.
	var/turf/base = locate(ll[1], ll[2], z)
	if (!base)
		return .
	if (((direction & EAST) && ll[3]) || ((direction & NORTH) && ll[4]))
		base = get_step(base, direction)
	var/turf/near_side = get_step(base, direction)
	var/turf/far_side = near_side ? get_step(near_side, vertical ? EAST : NORTH) : null
	var/open_near = human_subtile_slide_open(near_side)
	var/open_far = human_subtile_slide_open(far_side)
	var/shift = 0
	if (open_near && !open_far)
		shift = -min(2, offset)
	else if (open_far && !open_near)
		shift = min(2, 32 - offset)
	else if (open_near && open_far)
		if (offset <= 12)
			shift = -min(2, offset)
		else if (offset >= 20)
			shift = min(2, 32 - offset)
	if (shift)
		. += list(vertical ? list(shift, 0) : list(0, shift))
	return .

// Small moves drag the pulled thing in pixels, like a rope: it slides toward
// the body, keeping a small gap (PULL_ROPE_GAP), up to PULL_ROPE_STEP px per
// pulse, under native collision, so it can be set down off the grid. It snags
// on corners, walls, bodies and objects, sliding along an edge when only one
// axis is blocked. Once the body gets PULL_ROPE_BREAK px away from a caught
// thing (twice that from one still sliding), the pull ends.
#define PULL_ROPE_GAP 2
#define PULL_ROPE_STEP 4
#define PULL_ROPE_BREAK 16
#define PULL_ROPE_LAG 1
#define PULL_WALK_MIN 5
// Walking away from a pulled thing that sits diagonally or off the grid, the
// gap can pass a whole tile before the body has wholly left its last tile. So
// once the gap reaches PULL_TRAIL_HOLD px, the thing is dragged in pixels
// toward that tile (up to PULL_TRAIL_STEP px per pulse), keeping the gap at
// PULL_TRAIL_HOLD instead of letting the hold break.
#define PULL_TRAIL_HOLD 30
#define PULL_TRAIL_STEP 8
// Free movement pulls two ways. Walking on, the pulled thing waits until the
// body has wholly left the tile it last stood on (its centre tile, see
// human_subtile_anchor), then moves into that tile, lined up on it and gliding
// at the body's pace, as on tiles. Small moves that stay on one tile, or
// starting to move after a pause, drag it in pixels instead
// (human_subtile_pull_rope), so it can be eased into place off the grid.
// Blocked, it stays put, and the hold ends once the body is clear of it.
/mob/living/human/var/tmp/turf/human_pull_tile
/mob/living/human/var/tmp/turf/human_pull_trail
/mob/living/human/var/tmp/human_pull_ref
// When the body last moved on to another tile (-1: not since the pull
// began), and how long the tile before took, so a steady walk can be told from small moves.
/mob/living/human/var/tmp/human_pull_tile_at = -1
/mob/living/human/var/tmp/human_pull_tile_pace = 0
/// Makes whatever this mob is pulling follow it smoothly. Returns TRUE if it moved it.
/mob/living/human/proc/human_subtile_pull_follow()
	var/atom/movable/M = pulling
	if (!M || !isturf(M.loc) || M.anchored || M.z != z || !isturf(loc))
		return FALSE
	// The chair moves its rider by full tiles, so a pixel pull would slide
	// the seat independently of them (or leave an empty chair offset for a rider).
	var/wheelchair_tile_follow = istype(M, /obj/structure/bed/chair/wheelchair)
	var/pull_ref = "\ref[M]"
	if (human_pull_ref != pull_ref || !human_pull_tile || human_pull_tile.z != z)
		// A new pull starts with no trail: until the body moves on to
		// another tile, it only drags in pixels.
		human_pull_ref = pull_ref
		human_pull_tile = loc
		human_pull_trail = null
		human_pull_tile_at = -1
		human_pull_tile_pace = 0
	else if (loc != human_pull_tile)
		human_pull_trail = human_pull_tile
		human_pull_tile = loc
		human_pull_tile_pace = (human_pull_tile_at >= 0) ? world.time - human_pull_tile_at : 0
		human_pull_tile_at = world.time
	var/turf/trail = human_pull_trail
	if (trail && (trail.z != M.z || (M.loc == trail && !M.step_x && !M.step_y)))
		// Already there (or gone): nothing is waiting to follow.
		human_pull_trail = null
		trail = null
	if (trail)
		// Walking on: wait for the body to leave the tile, then move in. A
		// thing the body is standing over stays put, as on tiles, so walking
		// back over a dragged item doesn't flick it to the far side.
		var/moved = FALSE
		if (!(trail in locs) && bounds_dist(M, trail) < 32 && !(M in obounds(src)))
			moved = human_subtile_pull_into(M, trail)
			if (moved)
				human_pull_trail = null
		// Falling behind first (it sat diagonally or off the grid): it keeps
		// coming in pixels toward the tile the body left.
		if (!moved && !wheelchair_tile_follow && human_subtile_pull_trail_chase(M, trail))
			moved = TRUE
			if (M.loc == trail && !M.step_x && !M.step_y)
				human_pull_trail = null
		if (pulling == M && bounds_dist(src, M) >= 32)
			to_chat(src, SPAN_WARNING("You lose your hold on \the [M]."))
			stop_pulling()
		return moved
	if (wheelchair_tile_follow)
		return FALSE
	// In a steady walk the next tile comes within about one tile's time, so
	// the pixel drag holds off and the tile follow above keeps its one-tile
	// spacing. Small moves, or a fresh start after a pause, drag in pixels.
	// It still drags once the gap nears a tile, so the hold never breaks.
	if (human_pull_tile_at >= 0 && world.time - human_pull_tile_at <= max(PULL_WALK_MIN, human_pull_tile_pace * 3 / 2) && bounds_dist(src, M) < PULL_TRAIL_HOLD)
		return FALSE
	if (M.bound_x || M.bound_y || M.bound_width != 32 || M.bound_height != 32)
		return FALSE
	return human_subtile_pull_rope(M)

/// Moves pulled object M along a rope-like line behind this mob.
/mob/living/human/proc/human_subtile_pull_rope(atom/movable/M)
	var/cx = x * 32 + step_x + bound_x + bound_width / 2
	var/cy = y * 32 + step_y + bound_y + bound_height / 2
	var/mx = M.x * 32 + M.step_x + 16
	var/my = M.y * 32 + M.step_y + 16
	var/ux = cx - mx
	var/uy = cy - my
	var/half_x = (bound_width + 32) / 2
	var/half_y = (bound_height + 32) / 2
	var/gap_x = abs(ux) - half_x
	var/gap_y = abs(uy) - half_y
	// The rope runs centre to centre, so a body moving past or round the
	// pulled thing tugs it along the line between them on both axes at once,
	// instead of waiting until the body has cleared it on one axis and then
	// catching up in a rush.
	var/rope = sqrt(ux * ux + uy * uy)
	var/rest = min(half_x, half_y) + PULL_ROPE_GAP
	var/dx = 0
	var/dy = 0
	if (rope > rest)
		var/pull = min(PULL_ROPE_STEP, rope - rest)
		dx = round(ux * pull / rope, 1)
		dy = round(uy * pull / rope, 1)
		// Never closer than the gap: once side by side, it only follows along,
		// and at most PULL_ROPE_LAG px per pulse while it still overlaps the
		// body along that axis. A body pulse covers more than that, so the thing
		// drops back until it clears the body and then swings in behind it,
		// instead of riding alongside for as long as the body keeps walking.
		if (abs(ux - dx) - half_x < PULL_ROPE_GAP && abs(uy - dy) - half_y < PULL_ROPE_GAP)
			if (gap_x >= gap_y)
				dx = max(0, gap_x - PULL_ROPE_GAP) * ((ux > 0) ? 1 : -1)
				if (gap_y < 0)
					dy = clamp(dy, -PULL_ROPE_LAG, PULL_ROPE_LAG)
			else
				dy = max(0, gap_y - PULL_ROPE_GAP) * ((uy > 0) ? 1 : -1)
				if (gap_x < 0)
					dx = clamp(dx, -PULL_ROPE_LAG, PULL_ROPE_LAG)
	// While dragged along one axis, it also eases into line behind the body,
	// so it follows through doorways instead of catching on the frame.
	if (dx && abs(dy) < 2 && uy && gap_x > PULL_ROPE_GAP)
		dy = min(2, abs(uy)) * ((uy > 0) ? 1 : -1)
	else if (dy && abs(dx) < 2 && ux && gap_y > PULL_ROPE_GAP)
		dx = min(2, abs(ux)) * ((ux > 0) ? 1 : -1)
	var/moved = FALSE
	if (dx || dy)
		if (glide_size > 0)
			M.glide_size = glide_size
		moved = human_subtile_pull_shift(M, dx, dy)
		// Blocked on one axis: slide along the other (a wall, a door frame).
		// It slides at the full rope pace toward the body's line, so it works
		// round a wall end instead of creeping while the body walks away.
		if (!moved && dx && dy)
			var/slide_x = max(abs(dx), min(PULL_ROPE_STEP, abs(ux))) * ((dx > 0) ? 1 : -1)
			var/slide_y = max(abs(dy), min(PULL_ROPE_STEP, abs(uy))) * ((dy > 0) ? 1 : -1)
			moved = human_subtile_pull_shift(M, slide_x, 0) || human_subtile_pull_shift(M, 0, slide_y)
		// Caught on a corner within 12px of the body's line: slip toward it,
		// up to 4px. Further off the line it stays caught.
		if (!moved && dx && !dy && cy != my && abs(cy - my) <= 12)
			moved = human_subtile_pull_shift(M, 0, min(PULL_ROPE_STEP, abs(cy - my)) * ((cy > my) ? 1 : -1))
		else if (!moved && dy && !dx && cx != mx && abs(cx - mx) <= 12)
			moved = human_subtile_pull_shift(M, min(PULL_ROPE_STEP, abs(cx - mx)) * ((cx > mx) ? 1 : -1), 0)
	// It breaks once it is caught that far behind, or at any rate twice that
	// far (sliding along a wall while the body walks away from it).
	var/slack = (pulling == M) ? bounds_dist(src, M) : 0
	if (slack > PULL_ROPE_BREAK * 2 || (slack > PULL_ROPE_BREAK && !moved))
		to_chat(src, SPAN_WARNING("You lose your hold on \the [M]."))
		stop_pulling()
	return moved

// Drags a pulled thing that has fallen PULL_TRAIL_HOLD px behind the body
// toward the tile the body last stood on, lined up on it, just far enough to
// hold the gap there. Blocked on one axis, it slides along the other.
/// Makes pulled object M chase the trail turf behind this mob. Returns TRUE if it moved.
/mob/living/human/proc/human_subtile_pull_trail_chase(atom/movable/M, turf/trail)
	if (M.bound_x || M.bound_y || M.bound_width != 32 || M.bound_height != 32)
		return FALSE
	var/slack = bounds_dist(src, M)
	if (slack <= PULL_TRAIL_HOLD)
		return FALSE
	var/ux = trail.x * 32 - (M.x * 32 + M.step_x)
	var/uy = trail.y * 32 - (M.y * 32 + M.step_y)
	if (!ux && !uy)
		return FALSE
	// Toward the tile, not the body, so it never cuts in front of the body;
	// the Chebyshev gap shrinks by the larger axis share of the move.
	var/span = max(abs(ux), abs(uy))
	var/pull = min(PULL_TRAIL_STEP, span, slack - PULL_TRAIL_HOLD)
	var/dx = round(ux * pull / span, 1)
	var/dy = round(uy * pull / span, 1)
	if (!dx && !dy)
		return FALSE
	if (glide_size > 0)
		M.glide_size = glide_size
	if (human_subtile_pull_shift(M, dx, dy))
		return TRUE
	if (dx && dy)
		return human_subtile_pull_shift(M, dx, 0) || human_subtile_pull_shift(M, 0, dy)
	// Caught on a corner: slip sideways toward the tile's line.
	if (dx && uy)
		return human_subtile_pull_shift(M, 0, min(PULL_ROPE_STEP, abs(uy)) * ((uy > 0) ? 1 : -1))
	if (dy && ux)
		return human_subtile_pull_shift(M, min(PULL_ROPE_STEP, abs(ux)) * ((ux > 0) ? 1 : -1), 0)
	return FALSE

// Moves a pulled thing into a whole tile, as a tile pull does.
/// Pulls M into target as a tile move behind this mob. Returns TRUE if it moved.
/mob/living/human/proc/human_subtile_pull_into(atom/movable/M, turf/target)
	if (target.density)
		return FALSE
	if (glide_size > 0)
		M.glide_size = glide_size
	var/direction = get_dir(M, target)
	var/old_dir = M.dir
	if (M.step_x || M.step_y || !direction)
		// From an offset, pass a cardinal direction: movable/Move splits a
		// diagonal into two whole-tile steps that keep the offset.
		var/dx = target.x * 32 - (M.x * 32 + M.step_x)
		var/dy = target.y * 32 - (M.y * 32 + M.step_y)
		direction = (abs(dx) >= abs(dy)) ? ((dx > 0) ? EAST : WEST) : ((dy > 0) ? NORTH : SOUTH)
		M.Move(target, direction, 0, 0)
	else
		// Lined up, a diagonal pull takes two cardinal steps, so it still
		// can't cut a wall corner.
		M.Move(target, direction)
	if (!ismob(M))
		M.dir = old_dir
	if (M.loc != target || M.step_x || M.step_y)
		return FALSE
	if (isliving(M))
		var/mob/living/L = M
		L.pulled_offset_claim()
	return TRUE

// One collision-checked pixel slide of a pulled thing.
/// Shifts pulled object M by dx and dy pixels. Returns TRUE when it moved.
/mob/living/human/proc/human_subtile_pull_shift(atom/movable/M, dx, dy)
	var/tx = M.x
	var/ty = M.y
	var/sx = M.step_x + dx
	var/sy = M.step_y + dy
	while (sx < 0)
		tx--
		sx += 32
	while (sx >= 32)
		tx++
		sx -= 32
	while (sy < 0)
		ty--
		sy += 32
	while (sy >= 32)
		ty++
		sy -= 32
	var/turf/destination = locate(tx, ty, M.z)
	if (!destination)
		return FALSE
	var/before_x = M.x * 32 + M.step_x
	var/before_y = M.y * 32 + M.step_y
	// Always a cardinal direction: movable/Move splits a diagonal into two
	// whole-tile step() calls, which made pulled things lurch a tile at a time.
	// The native move still takes both pixel offsets at once.
	var/direction = (abs(dx) >= abs(dy)) ? ((dx > 0) ? EAST : WEST) : ((dy > 0) ? NORTH : SOUTH)
	var/old_dir = M.dir
	M.Move(destination, direction, sx, sy)
	// Objects keep facing; dragged bodies turn as ordinary pulls do.
	if (!ismob(M))
		M.dir = old_dir
	if (M.x * 32 + M.step_x == before_x && M.y * 32 + M.step_y == before_y)
		return FALSE
	if (isliving(M))
		var/mob/living/L = M
		L.pulled_offset_claim()
	return TRUE


#undef PULL_ROPE_GAP
#undef PULL_ROPE_STEP
#undef PULL_ROPE_BREAK
#undef PULL_ROPE_LAG
#undef PULL_WALK_MIN
#undef PULL_TRAIL_HOLD
#undef PULL_TRAIL_STEP

// Walking through someone (help intent), drift 2px per pulse away from them,
// or to your right when dead centre, until at least 2px apart. Walls still
// win: in a one-tile corridor the sideways try fails and you pass overlapping.
/// Returns a small nudge that lets this mob slip past a person next to it in direction, or null.
/mob/living/human/proc/human_subtile_pass_nudge(direction)
	if (!direction || (direction & (direction - 1)))
		return null
	var/cx = x * 32 + step_x
	var/cy = y * 32 + step_y
	for (var/mob/living/L in obounds(src, 2))
		if (L == src || L == riding_mob || !L.density || !swap_passable(L))
			continue
		var/lx = L.x * 32 + L.step_x
		var/ly = L.y * 32 + L.step_y
		if (direction & (EAST | WEST))
			var/side_y = (cy > ly) ? 2 : (cy < ly) ? -2 : ((direction & EAST) ? -2 : 2)
			return list(0, side_y)
		var/side_x = (cx > lx) ? 2 : (cx < lx) ? -2 : ((direction & NORTH) ? 2 : -2)
		return list(side_x, 0)
	return null

// Free movement swaps places only when walking straight into someone head-on,
// as in a corridor. Grazing them, moving diagonally or sliding round them
// just blocks, so bodies never jump past each other.
/// Returns TRUE when this mob may swap places with other during a sub-tile move.
/mob/living/human/proc/human_subtile_swap_allowed(mob/living/other)
	var/datum/human_subtile_pulse/P = human_subtile_pulse
	if (!P || !human_subtile_transaction || !human_subtile_transaction.fine_step)
		return TRUE
	var/direction = P.direction
	if (P.slide || (direction & (direction - 1)))
		return FALSE
	var/dx = (other.x * 32 + other.step_x) - (x * 32 + step_x)
	var/dy = (other.y * 32 + other.step_y) - (y * 32 + step_y)
	if (direction & (EAST | WEST))
		return abs(dy) <= 12 && ((direction & EAST) ? dx > 0 : dx < 0)
	return abs(dx) <= 12 && ((direction & NORTH) ? dy > 0 : dy < 0)

// Share of a whole tile left before each moving axis reaches its alignment.
/// Returns the fraction of a tile left to travel before this mob is aligned in direction.
/mob/living/human/proc/human_subtile_remaining_fraction(direction)
	var/list/ll = human_subtile_deck_ll()
	var/lx = ll[3]
	var/ly = ll[4]
	var/remaining_x = (direction & EAST) ? 32 - lx : (direction & WEST) ? (lx ? lx : 32) : 0
	var/remaining_y = (direction & NORTH) ? 32 - ly : (direction & SOUTH) ? (ly ? ly : 32) : 0
	return max(remaining_x, remaining_y) / 32

/mob/living/human/SelfMove(turf/n, direct, deadline = null, fine_step = FALSE)
	if (isnull(deadline))
		return ..()
	if (human_subtile_climbing)
		return FALSE
	if (fine_step && !human_subtile_fine_ready(direct))
		return FALSE
	// At a trench edge a free step climbs from wherever the body stands.
	// Pulling a living body or being grabbed settles on the tile and takes the
	// tile path's climb instead.
	var/climb_direction = human_subtile_climb_direction(direct)
	if (climb_direction && human_subtile_authority(client) && !human_subtile_transaction)
		if (human_subtile_climb_ready())
			return human_subtile_trench_climb(climb_direction)
		trench_climb_align(src)
		return Move(get_step(src, direct), direct)
	if (!fine_step && human_subtile_pull_ready(direct))
		return human_subtile_pull_travel(n, direct, deadline)
	if (!human_subtile_eligible(direct) || !human_subtile_authority(client) || human_subtile_transaction || n != get_step(src, direct) || !isnum(deadline) || deadline < world.time || deadline >= INFINITY)
		return FALSE
	return human_subtile_travel(n, direct, deadline, fine_step = fine_step)

/// Starts a sub-tile move to turf n in direct, finishing by deadline. Returns FALSE if one is already running.
/mob/living/human/proc/human_subtile_travel(turf/n, direct, deadline, legacy_posture = FALSE, paid_posture = null, fine_step = FALSE)
	if (human_subtile_transaction || human_subtile_pulse)
		return FALSE
	var/datum/human_subtile_transaction/T = new
	T.actor = src
	T.owner = client
	T.start_time = world.time
	// A held-key continuation keeps the previous step's exact cadence, so the
	// pulses and glide run on without a pause at the tile centre.
	if (!legacy_posture && !paid_posture && fine_step != FINE_STEP_NUDGE && isnum(human_subtile_chain_start) && human_subtile_chain_start <= world.time && world.time - human_subtile_chain_start < world.tick_lag && deadline > human_subtile_chain_start)
		T.start_time = human_subtile_chain_start
	human_subtile_chain_start = null
	T.end_time = deadline
	T.expected = human_subtile_snapshot()
	T.legacy_posture = legacy_posture
	T.paid_posture = paid_posture
	T.fine_step = fine_step
	T.initial_prone = prone
	T.initial_lying = lying
	if (!legacy_posture && !paid_posture)
		human_subtile_update_visuals(deadline - T.start_time, direct, client, (fine_step == FINE_STEP_NUDGE) ? 2 : human_subtile_glide_distance(deadline, deadline - T.start_time))
	human_subtile_transaction = T
	var/moved = FALSE
	try
		moved = T.perform(direct)
	catch (var/exception/subtile_error)
		T.wait_paid_interval()
		T.finish()
		throw subtile_error
	T.finish()
	return moved

/// Ends the transaction and clears the mob's move state.
/datum/human_subtile_transaction/proc/release()
	var/mob/living/human/released_actor = actor
	if (actor && actor.human_subtile_transaction == src)
		if (paid_posture)
			release_visuals()
		actor.human_subtile_pulse = null
		actor.human_subtile_transaction = null
	actor = null
	owner = null
	if (released_actor && released_actor.human_subtile_save_request)
		released_actor.human_subtile_save_request.acknowledge(released_actor, null)
	return

/// Releases the glide and visuals this transaction set on the mob.
/datum/human_subtile_transaction/proc/release_visuals()
	if (actor && actor.human_subtile_transaction == src)
		if (owner && owner.human_subtile_visual_actor == actor)
			owner.human_subtile_release_visuals()
		actor.human_subtile_release_glide()

/// Returns TRUE when the transaction is still valid for a move in direction.
/datum/human_subtile_transaction/proc/valid(direction)
	if (cancelled || !actor || isDeleted(actor) || actor.human_subtile_transaction != src || (persistence_save_in_progress && !human_subtile_save_motion_allowed()) || world.time > end_time + world.tick_lag)
		return FALSE
	if (fine_step && !paid_posture && !actor.human_subtile_fine_ready(direction))
		return FALSE
	if (paid_posture)
		if (!actor.scrambling || !actor.human_subtile_enabled || !actor.human_subtile_crawl_ready(direction) || !actor.human_subtile_crawl_authority(owner) || actor.prone != initial_prone || actor.lying != initial_lying)
			return FALSE
		if (map && map.check_caribbean_block(actor, get_turf(actor)))
			return FALSE
	else if (legacy_posture)
		if (!actor.human_subtile_posture_ready(direction) || !actor.human_subtile_posture_authority(owner))
			return FALSE
	else if (!actor.human_subtile_authority(owner) || !actor.human_subtile_eligible(direction))
		return FALSE
	return human_subtile_same(expected, actor.human_subtile_snapshot())

/// Performs the sub-tile move in direction in small collision-checked steps.
/datum/human_subtile_transaction/proc/perform(direction)
	total_distance = 0
	var/duration = end_time - start_time
	// At an interrupted offset, stop each moving axis at its next alignment.
	// This consumes the same admitted costs/cooldown, and every pixel still
	// uses native collision. A reverse input can therefore escape a 2px offset.
	var/list/start_ll = actor.human_subtile_deck_ll()
	var/remaining_x = (direction & EAST) ? 32 - start_ll[3] : (direction & WEST) ? (start_ll[3] ? start_ll[3] : 32) : 0
	var/remaining_y = (direction & NORTH) ? 32 - start_ll[4] : (direction & SOUTH) ? (start_ll[4] ? start_ll[4] : 32) : 0
	if (fine_step == FINE_STEP_NUDGE)
		remaining_x = (direction & (EAST | WEST)) ? 2 : 0
		remaining_y = (direction & (NORTH | SOUTH)) ? 2 : 0
	else if (fine_step)
		// A held precision slide covers one tile's distance from wherever the
		// body is, crossing alignments, until its chord is released.
		remaining_x = (direction & (EAST | WEST)) ? 32 : 0
		remaining_y = (direction & (NORTH | SOUTH)) ? 32 : 0
	// Pulses spread over the interval by the distance this step really covers,
	// so a short step from an offset moves at the ordinary pace.
	var/pulse_count = max(1, ceil(max(remaining_x, remaining_y) / 2))
	var/tap_finishing = FALSE
	if (paid_posture)
		actor.human_subtile_update_visuals(duration, direction, owner, max(remaining_x, remaining_y))
	for (var/i = 1, i <= 16, i++)
		if (!remaining_x && !remaining_y)
			break
		var/due = start_time + (i - 1) * duration / pulse_count
		if (paid_posture)
			due = start_time + i * duration / pulse_count
			// Observe cancellation every tick, including injury-lengthened waits.
			while (due > world.time && valid(direction))
				sleep(world.tick_lag)
		else if (due > world.time)
			sleep(due - world.time)
		if (!valid(direction))
			break
		if (fine_step == FINE_STEP_HELD && !tap_finishing && actor.held_movement_direction() != direction)
			if (!actor.human_subtile_tap_step())
				actor.human_subtile_fine_released_at = world.time
				break
			// Tap to step: a released key still carries the body on to the
			// next tile alignment, so a quick tap moves one whole tile.
			tap_finishing = TRUE
			// Before the first pulse the tap still owes the whole tile.
			if (((direction & (EAST | WEST)) && remaining_x < 32) || ((direction & (NORTH | SOUTH)) && remaining_y < 32))
				var/list/tap_ll = actor.human_subtile_deck_ll()
				if (direction & EAST)
					remaining_x = min(remaining_x, tap_ll[3] ? 32 - tap_ll[3] : 0)
				else if (direction & WEST)
					remaining_x = min(remaining_x, tap_ll[3])
				if (direction & NORTH)
					remaining_y = min(remaining_y, tap_ll[4] ? 32 - tap_ll[4] : 0)
				else if (direction & SOUTH)
					remaining_y = min(remaining_y, tap_ll[4])
			if (!remaining_x && !remaining_y)
				actor.human_subtile_fine_released_at = world.time
				break
		var/main_dx = (direction & EAST) ? min(2, remaining_x) : (direction & WEST) ? -min(2, remaining_x) : 0
		var/main_dy = (direction & NORTH) ? min(2, remaining_y) : (direction & SOUTH) ? -min(2, remaining_y) : 0
		// Admission rules for grace walls and hanging apply to every fresh pulse.
		// The fronts are the tiles this pulse would newly overlap, wherever
		// the body is filed (see human_subtile_anchor).
		var/grace_blocked = FALSE
		if (map)
			var/list/now_ll = actor.human_subtile_ll()
			var/next_x = now_ll[1] * 32 + now_ll[3] + main_dx
			var/next_y = now_ll[2] * 32 + now_ll[4] + main_dy
			var/next_tx = round(next_x / 32)
			var/next_ty = round(next_y / 32)
			var/list/fronts = actor.human_subtile_cover(next_tx, next_ty, next_x - next_tx * 32, next_y - next_ty * 32) - actor.human_subtile_cover(now_ll[1], now_ll[2], now_ll[3], now_ll[4])
			for (var/turf/front in fronts)
				if (map.check_caribbean_block(actor, front))
					grace_blocked = TRUE
		if (grace_blocked)
			break
		var/hanging = FALSE
		for (var/obj/structure/noose/N in actor.loc) // any storey: a noose knows who hangs from it
			if (N.hanging == actor)
				hanging = TRUE
		if (hanging)
			break
		// Free and held slides try the pulse straight on first. When it is blocked
		// outright they slide: a diagonal runs along the wall on whichever axis is
		// free, and a straight move slips sideways around a corner into an opening.
		// At a trench edge the slide stops; the next input climbs from here.
		if (!paid_posture && !legacy_posture && actor.human_subtile_climb_direction(direction))
			break
		var/list/attempts = list(list(main_dx, main_dy))
		if (fine_step == FINE_STEP_HELD)
			// Passing through someone, ease sideways to keep a little distance.
			var/list/nudge = actor.human_subtile_pass_nudge(direction)
			if (nudge)
				attempts.Insert(1, list(list(main_dx + nudge[1], main_dy + nudge[2])))
			// A tree trunk ahead: step around it before any corner slide.
			attempts += actor.human_subtile_trunk_slides(direction)
			attempts += actor.human_subtile_slide_attempts(direction)
		var/moved_pulse = FALSE
		var/stop = FALSE
		var/attempt_index = 0
		for (var/list/attempt in attempts)
			attempt_index++
			var/dx = attempt[1]
			var/dy = attempt[2]
			var/tx = actor.x
			var/ty = actor.y
			var/sx = actor.step_x + dx
			var/sy = actor.step_y + dy
			if (sx < 0)
				tx--
				sx += 32
			if (sx >= 32)
				tx++
				sx -= 32
			if (sy < 0)
				ty--
				sy += 32
			if (sy >= 32)
				ty++
				sy -= 32
			var/turf/destination = locate(tx, ty, actor.z)
			if (!destination)
				stop = TRUE
				break
			// A climb between trench levels waits in turf Enter/Exit, which would
			// fail a native pixel pulse. The slide stops at the edge instead and
			// the next input climbs (human_subtile_trench_climb).
			if (!paid_posture && !legacy_posture && actor.human_subtile_pulse_climbs(dx, dy))
				continue
			var/datum/human_subtile_pulse/P = new
			attempted = TRUE
			P.actor = actor
			P.destination = destination
			P.direction = direction
			P.sx = sx
			P.sy = sy
			P.slide = attempt_index > 1
			P.before = expected
			actor.human_subtile_pulse = P
			// Actual human -> living -> movable chain. The third living flag is intact.
			actor.Move(destination, direction)
			if (!actor || isDeleted(actor) || actor.human_subtile_transaction != src)
				stop = TRUE
				break
			actor.human_subtile_pulse = null
			if (paid_posture ? !actor.human_subtile_crawl_authority(owner) : (legacy_posture ? !actor.human_subtile_posture_authority(owner) : !actor.human_subtile_authority(owner)))
				stop = TRUE
				break
			var/list/after = actor.human_subtile_snapshot()
			if (after["z"] != expected["z"])
				cancelled = TRUE
				stop = TRUE
				break
			var/actual_x = (after["x"] - expected["x"]) * 32 + after["sx"] - expected["sx"]
			var/actual_y = (after["y"] - expected["y"]) * 32 + after["sy"] - expected["sy"]
			observations += list(list("at" = world.time, "due" = due, "engine_return" = P.engine_return, "dx" = actual_x, "dy" = actual_y, "x" = actor.x, "y" = actor.y, "sx" = actor.step_x, "sy" = actor.step_y))
			expected = after
#if HUMAN_SUBTILE_SMOOTH_DRAW
			actor.human_subtile_smooth_pulse(actual_x, actual_y, duration / pulse_count)
#endif
			// On a deck drawn leaning, the lean follows where the step took the body (craft/vehicle_free_steer_frame.dm).
			if (actual_x || actual_y)
				vehicle_tilt_follow(actor)
			if (actor.human_subtile_save_request)
				actor.human_subtile_save_request.acknowledge(actor, src)
			if (total_distance > 0)
				actor.human_subtile_offset_owned = TRUE
			if (P.invalid || ((actual_x || actual_y) && (actual_x != dx || actual_y != dy)))
				stop = TRUE
				break
			if (actual_x == dx && actual_y == dy)
				moved_pulse = TRUE
				// A sideways slide does not shorten the step's own travel.
				if (direction & (EAST | WEST))
					remaining_x -= abs(actual_x)
				if (direction & (NORTH | SOUTH))
					remaining_y -= abs(actual_y)
				break
		if (stop || !moved_pulse)
			break
	wait_paid_interval()
	return total_distance > 0

/// Waits out the rest of a paid move interval after travel stops.
/datum/human_subtile_transaction/proc/wait_paid_interval()
	if (paid_posture)
		// Restore visuals as soon as travel stops, but retain admission ownership
		// until the captured deadline, including a failed native call.
		if (actor && actor.human_subtile_transaction == src)
			actor.human_subtile_pulse = null
		release_visuals()
		while (world.time < end_time)
			sleep(world.tick_lag)

/// Marks the move as completed and runs the movement completion hooks.
/datum/human_subtile_transaction/proc/complete()
	if (!completed && actor && !isDeleted(actor) && (total_distance > 0 || (paid_posture && attempted)))
		completed = TRUE
		actor.human_subtile_pulse = null
		actor.living_movement_completed()
		actor.human_movement_completed()

/// Completes and releases the transaction, releasing it even if completion fails.
/datum/human_subtile_transaction/proc/finish()
	try
		complete()
	catch (var/exception/subtile_completion_error)
		release()
		throw subtile_completion_error
	release()

/// Returns the pending pulse for a step to destination in direction, or null if it is invalid.
/mob/living/human/proc/human_subtile_take_pulse(turf/destination, direction)
	var/datum/human_subtile_pulse/P = human_subtile_pulse
	if (!P)
		return null
	if (!P.armed || P.actor != src || P.destination != destination || P.direction != direction || !human_subtile_same(P.before, human_subtile_snapshot()))
		P.invalid = TRUE
		return null
	if (!P.restoring && (!human_subtile_transaction || !human_subtile_transaction.valid(direction)))
		P.invalid = TRUE
		return null
	P.armed = FALSE
	return P

/mob/living/human/persistence_runtime_var(key)
	if (key == "next_deliberate_shove" || key == "shove_recovery_until" || key == "human_subtile_pull_enabled")
		return TRUE
	// Tile-only persistence treats native sub-tile movement as transient.
	// Pixel offsets are unrelated artwork and continue through normal saving.
	if (key == "step_x" || key == "step_y") return TRUE
	if (key == "glide_size" && (human_subtile_glide_owned || human_subtile_import_owned || human_subtile_position))
		return TRUE
	return (key in list("human_subtile_save_aligned", "human_subtile_enabled", "human_subtile_default_pending", "human_subtile_transaction", "human_subtile_pulse", "human_subtile_save_request", "human_subtile_save_hook_frame", "human_subtile_import_owned", "human_direct_preflight_position", "human_subtile_offset_owned", "human_subtile_glide_owned", "human_subtile_previous_glide", "human_subtile_applied_glide", "human_subtile_visual_owner", "human_subtile_chain_start", "human_subtile_fine_released_at", "human_subtile_pull_trail", "human_subtile_pull_trail_for")) || ..()

// Entry ownership is decided BEFORE assignments, independent of field order.
/// Prepares this mob to read its sub-tile position from savefile F during a load.
/mob/living/human/proc/human_subtile_prepare_import(savefile/F)
	human_subtile_restore_schema = 0
	human_direct_preflight_position = null
	human_subtile_import_owned = ("human_subtile_position" in F.dir)
	if (!human_subtile_import_owned)
		human_subtile_position = null
		human_subtile_offset_owned = FALSE

/mob/living/human/before_save_context(map_storage/exporter, datum/save_export_frame/frame)
	if (!frame)
		return ..()
	if (!frame.human_spatial_request)
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if (frame.human_legacy_aligned)
			var/datum/persistence_world_operation/operation = persistence_active_operation
			var/list/record = exporter ? exporter.human_save_roots[exporter.save_entry_identity(src)] : null
			if (human_subtile_save_hook_frame || frame.source != src || frame.exporter != exporter || !operation || !operation.current(exporter, "save") || !record || record["atom"] != src || record["mode"] != "legacy")
				throw EXCEPTION("Human legacy save hook lacks its frame owner")
			human_subtile_save_hook_frame = frame
			try
				. = ..()
			catch (var/exception/legacy_save_hook_error)
				human_subtile_save_hook_frame = null
				throw legacy_save_hook_error
			if (human_subtile_save_hook_frame != frame)
				human_subtile_save_hook_frame = null
				throw EXCEPTION("Human legacy save hook frame changed")
			human_subtile_save_hook_frame = null
			return .
#endif
		return ..()
	var/datum/human_subtile_save_request/request = frame.human_spatial_request
	if (human_subtile_save_hook_frame || frame.source != src || frame.exporter != exporter || request.actor != src || human_subtile_save_request != request || !request.captured || !request.operation || !request.operation.current(exporter, "save"))
		throw EXCEPTION("Human save hook lacks its captured frame owner")
	human_subtile_save_hook_frame = frame
	try
		. = ..()
	catch (var/exception/save_hook_error)
		human_subtile_save_hook_frame = null
		throw save_hook_error
	if (human_subtile_save_hook_frame != frame)
		human_subtile_save_hook_frame = null
		throw EXCEPTION("Human save hook frame changed during parent callbacks")
	human_subtile_save_hook_frame = null
	return .

/mob/living/human/before_save()
	if (dance_rig)
		qdel(dance_rig) // a save must never keep the see-through body (dancing.dm)
	. = ..()
	if(persistence_owner_ckey && stat != DEAD)
		ensure_scholar_life_id()
	if (human_subtile_save_hook_frame)
		var/datum/save_export_frame/frame = human_subtile_save_hook_frame
		var/datum/human_subtile_save_request/request = frame.human_spatial_request
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
		if (frame.human_legacy_aligned)
			var/datum/persistence_world_operation/operation = persistence_active_operation
			var/list/record = frame.exporter ? frame.exporter.human_save_roots[frame.exporter.save_entry_identity(src)] : null
			if (!frame.active || frame.source != src || !operation || !operation.current(frame.exporter, "save") || !record || record["atom"] != src || record["mode"] != "legacy")
				throw EXCEPTION("Human legacy save hook owner changed")
			return .
#endif
		if (!frame.active || frame.source != src || !request || request.actor != src || human_subtile_save_request != request || !request.captured || !request.operation || !request.operation.current(frame.exporter, "save"))
			throw EXCEPTION("Human save hook owner changed")
		return .
	// Tile-only save: the body is written on the tile it occupies now, with no
	// movement offset, so a walking player is never stopped or cancelled here.
	// An unfinished step loads at the centre of its anchor tile, like a body
	// that was standing still. Offsets, transactions and pulses stay runtime.
	human_subtile_save_aligned = FALSE
	human_subtile_position = null

/// Returns TRUE when the tiles at position S are free of solid things.
/mob/living/human/proc/human_subtile_destination_clear(list/S)
	for (var/tx = S["x"], tx <= S["x"] + (S["sx"] > 0), tx++)
		for (var/ty = S["y"], ty <= S["y"] + (S["sy"] > 0), ty++)
			var/turf/T = locate(tx, ty, S["z"])
			if (!T || T.density || T.vehicle_transforming)
				return FALSE
			for (var/atom/movable/A in storey_contents(T, src))
				// Bodies may overlap; only dense objects block a restore.
				if (A != src && !ismob(A) && !A.CanPass(src, T, 1.5, FALSE))
					return FALSE
	return TRUE

#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
// Run after the level's restored atoms have all received after_load().  The
// engine's bounds query includes overhangs from objects on neighbouring turfs.
// This is a local obstruction check, not a simultaneous-world snapshot.
/// Returns TRUE when this mob's saved position is clear of obstacles after loading.
/mob/living/human/proc/human_saved_tile_final_clear()
	if(!isturf(loc) || !human_subtile_unlinked() || pulling) return TRUE
	if(!human_subtile_shape()) return FALSE
	var/turf/T = loc
	if(T.density || T.vehicle_transforming) return FALSE
	var/list/nearby = obounds(src, 0)
	if(!islist(nearby) || nearby.len > 1024) return FALSE
	for(var/atom/A in nearby)
		if(!A || QDELETED(A) || A.gcDestroyed) continue
		if(isturf(A))
			var/turf/other_turf = A
			if(other_turf.density || other_turf.vehicle_transforming) return FALSE
		else if(isobj(A) && isturf(A.loc) && A.density)
			return FALSE
	return TRUE
#endif

/mob/living/human/after_load()
	. = ..()
#ifdef CIV13_HUMAN_SPATIAL_EXPERIMENTAL
	// Legacy capsules remain readable, but movement fractions are deliberately
	// not restored. Preserve the constructor's saved parent/relationship.
	if(human_subtile_restore_schema && (!isnum(human_subtile_restore_schema) || human_subtile_restore_schema != 1 || !human_subtile_import_owned))
		throw EXCEPTION("Unsupported human sub-tile restore schema")
	var/had_position = human_subtile_import_owned
	if(had_position)
		var/list/legacy_position = human_subtile_position
		if(!islist(legacy_position) || legacy_position.len != 5) throw EXCEPTION("Malformed sub-tile position capsule")
		for(var/key in list("x", "y", "z", "sx", "sy"))
			if(!(key in legacy_position) || !isnum(legacy_position[key]) || legacy_position[key] != round(legacy_position[key])) throw EXCEPTION("Malformed sub-tile position field")
		if(!human_subtile_shape() || !human_subtile_unlinked() || x != legacy_position["x"] || y != legacy_position["y"] || z != legacy_position["z"] || legacy_position["sx"] < 0 || legacy_position["sx"] >= 32 || legacy_position["sy"] < 0 || legacy_position["sy"] >= 32)
			throw EXCEPTION("Sub-tile anchor or destination rejected")
	if(human_subtile_transaction || human_subtile_pulse) throw EXCEPTION("Restored human has active movement ownership")
	step_x = 0
	step_y = 0
	human_subtile_position = null
	human_subtile_restore_schema = 0
	human_direct_preflight_position = null
	human_subtile_offset_owned = FALSE
	human_subtile_import_owned = FALSE
	if(had_position)
		living_movement_completed()
		human_movement_completed()
	return .
#else
	if(human_subtile_restore_schema && (!isnum(human_subtile_restore_schema) || human_subtile_restore_schema != 1 || !human_subtile_import_owned))
		throw EXCEPTION("Unsupported human sub-tile restore schema")
	if (!human_subtile_import_owned)
		return
	var/list/S = human_subtile_position
	if (!islist(S) || S.len != 5)
		throw EXCEPTION("Malformed sub-tile position capsule")
	for (var/key in list("x", "y", "z", "sx", "sy"))
		if (!(key in S) || !isnum(S[key]) || S[key] != round(S[key]))
			throw EXCEPTION("Malformed sub-tile position field")
	if (!human_subtile_shape() || !human_subtile_unlinked() || x != S["x"] || y != S["y"] || z != S["z"] || S["sx"] < 0 || S["sx"] >= 32 || S["sy"] < 0 || S["sy"] >= 32)
		throw EXCEPTION("Sub-tile anchor or destination rejected")
	if(human_subtile_restore_schema == 1)
		throw EXCEPTION("Human direct restore is unavailable")
	else
		if(!human_subtile_destination_clear(S)) throw EXCEPTION("Sub-tile anchor or destination rejected")
		var/datum/human_subtile_pulse/P = new
		P.actor = src
		P.destination = loc
		P.direction = dir
		P.sx = S["sx"]
		P.sy = S["sy"]
		P.before = human_subtile_snapshot()
		P.restoring = TRUE
		human_subtile_pulse = P
		try
			Move(loc, dir)
		catch (var/exception/subtile_load_error)
			human_subtile_pulse = null
			throw subtile_load_error
		human_subtile_pulse = null
		if (P.invalid || !human_subtile_same(S, human_subtile_snapshot()))
			throw EXCEPTION("Native sub-tile placement did not reach saved position")
		human_subtile_anchor()
	human_subtile_offset_owned = TRUE
	human_subtile_import_owned = FALSE
	living_movement_completed()
	human_movement_completed()
#endif

// A pulled body owns the pixel offset the rope gave it.
/mob/living/human/pulled_offset_claim()
	human_subtile_offset_owned = !!(step_x || step_y)

// Tap to step (the HUD button, Settings > Controls and HUD, or OOC > Toggle
// Tap To Step): releasing a movement key finishes the current tile instead of
// stopping where the body is. On unless the player turns it off: only a
// choice that differs from the default is saved, so accounts that never chose
// get it too, and are told once how to switch it off (tap_step_told).
/datum/preferences
	var/tap_step = TRUE
	var/tap_step_told = FALSE

/// Returns TRUE when the player has tap to step turned on.
/mob/living/human/proc/human_subtile_tap_step()
	return client && client.prefs && client.prefs.tap_step

/// Toggles whether a quick tap of a movement key moves you one whole tile.
/client/verb/toggle_tap_step()
	set name = "Toggle Tap To Step"
	set category = "OOC"
	set desc = "Choose whether a quick tap of a movement key moves you one whole tile."

	set_tap_step(!prefs.tap_step)

// The one place the setting changes: the verb, the HUD button and Settings.
/// Sets the tap to step preference to on, saves it and tells the player.
/client/proc/set_tap_step(on)
	prefs.tap_step = on ? TRUE : FALSE
	prefs.tap_step_told = TRUE
	prefs.save_preferences()
	to_chat(src, SPAN_NOTICE("Tap to step [prefs.tap_step ? "on: a quick tap moves you one tile, and holding a key still slides freely" : "off: you stop exactly where you let go of the key"]."))
	if (ishuman(mob))
		var/mob/living/human/H = mob
		var/obj/screen/tap_step/B = H.HUDneed["tap step"]
		if (istype(B))
			B.update_icon()

// Told once per account, the first time they play a body with it on.
/// Tells the player once that tap to step is on and how it works.
/mob/living/human/proc/tap_step_first_notice()
	if (!client || !client.prefs || client.prefs.tap_step_told || !client.prefs.tap_step)
		return
	client.prefs.tap_step_told = TRUE
	client.prefs.save_preferences()
	to_chat(src, SPAN_NOTICE("<b>Tap to step is on:</b> a quick tap of a movement key moves you exactly one tile, and holding the key still glides freely. Turn it off with the footprint button on your HUD, or in Settings under Controls and HUD."))

// The HUD toggle: lit while tap to step is on.
/obj/screen/tap_step
	name = "tap step"
	desc = "Tap to step: a quick tap of a movement key moves you one whole tile. Click to switch it on or off."
	icon_state = "tap_step_on"
	process_flag = TRUE

/obj/screen/tap_step/New()
	..()
	update_icon()

// The body may get its player after the HUD is built, so the look follows the setting.
/obj/screen/tap_step/process()
	update_icon()
	var/mob/living/human/H = parentmob
	if (istype(H))
		H.tap_step_first_notice()

/obj/screen/tap_step/update_icon()
	var/mob/M = parentmob
	var/on = M && M.client && M.client.prefs ? M.client.prefs.tap_step : TRUE
	var/state = on ? "tap_step_on" : "tap_step_off"
	if (icon_state != state)
		icon_state = state

/obj/screen/tap_step/Click()
	if (usr != parentmob || !usr.client)
		return TRUE
	usr.client.set_tap_step(!usr.client.prefs.tap_step)
	return TRUE

// External separation owns the same native pulse gateway as walking but does
// not borrow client input authority. Bounded, non-sleeping 2px sweeps preserve
// offsets, Enter/Exit collision, persistence admission and map grace barriers.
/datum/human_subtile_transaction/shove/valid(direction)
	return !cancelled && actor && !isDeleted(actor) && actor.human_subtile_transaction == src && actor.shove_body_ready() && !persistence_save_in_progress && human_subtile_same(expected, actor.human_subtile_snapshot())

/datum/human_subtile_transaction/shove/perform(direction)
	if (!(direction in list(NORTH, SOUTH, EAST, WEST)))
		return FALSE
	for (var/i = 1, i <= 16, i++)
		if (!valid(direction))
			break
		var/dx = direction == EAST ? 2 : direction == WEST ? -2 : 0
		var/dy = direction == NORTH ? 2 : direction == SOUTH ? -2 : 0
		if (actor.human_subtile_pulse_climbs(dx, dy))
			break
		var/list/ll = actor.human_subtile_ll()
		var/px = ll[1] * 32 + ll[3] + dx
		var/py = ll[2] * 32 + ll[4] + dy
		var/tx = round(px / 32)
		var/ty = round(py / 32)
		var/sx = px - tx * 32
		var/sy = py - ty * 32
		var/turf/destination = locate(tx, ty, actor.z)
		if (!destination || !persistence_movement_allowed(actor, destination))
			break
		var/blocked = FALSE
		for (var/turf/front in actor.human_subtile_cover(tx, ty, sx, sy))
			if (map && map.check_caribbean_block(actor, front))
				blocked = TRUE
		if (blocked)
			break
		var/datum/human_subtile_pulse/P = new
		P.actor = actor
		P.destination = destination
		P.direction = direction
		P.sx = sx
		P.sy = sy
		P.before = expected
		actor.human_subtile_pulse = P
		actor.Move(destination, direction)
		if (!actor || isDeleted(actor) || actor.human_subtile_transaction != src)
			break
		actor.human_subtile_pulse = null
		var/list/after = actor.human_subtile_snapshot()
		var/actual_x = (after["x"] - expected["x"]) * 32 + after["sx"] - expected["sx"]
		var/actual_y = (after["y"] - expected["y"]) * 32 + after["sy"] - expected["sy"]
		expected = after
		if (P.invalid || after["z"] != P.before["z"] || actual_x != dx || actual_y != dy)
			break
	return total_distance > 0