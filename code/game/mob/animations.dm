/*
adds a dizziness amount to a mob
use this rather than directly changing var/dizziness
since this ensures that the dizzy_process proc is started
currently only humans get dizzy

value of dizziness ranges from FALSE to 1000
below 100 is not dizzy
*/

/mob/var/dizziness = FALSE//Carbon
/mob/var/is_dizzy = FALSE

/// Adds amount to a human's dizziness (capped at 1000) and starts the dizzy effect when high enough.
/mob/proc/make_dizzy(var/amount)
	if (!istype(src, /mob/living/human)) // for the moment, only humans get dizzy
		return

	dizziness = min(1000, dizziness + amount)	// store what will be new value
													// clamped to max 1000
	if (dizziness > 100 && !is_dizzy)
		spawn(0)
			if (isliving(src))
				var/mob/living/L = src
				L.dizzy_process()


/*
dizzy process - wiggles the client's pixel offset over time
spawned from make_dizzy(), will terminate automatically when dizziness gets <100
note dizziness decrements automatically in the mob's Life() proc.
*/
/// Loop that sways the client's view while dizziness stays above 100, then resets the offsets.
/mob/living/proc/dizzy_process()
	is_dizzy = TRUE
	while (dizziness > 100)
		if (client && !dizzycheck)
			var/amplitude = dizziness*(sin(dizziness * 0.044 * world.time) + 1) / 70
			client.pixel_x = amplitude * sin(0.008 * dizziness * world.time)
			client.pixel_y = amplitude * cos(0.008 * dizziness * world.time)
		sleep(1)
	//endwhile - reset the pixel offsets to zero
	is_dizzy = FALSE
	// Someone looking far off keeps their view: the sway left it alone.
	if (client && !dizzycheck)
		client.pixel_x = 0
		client.pixel_y = 0

/// jitteriness - copy+paste of dizziness
/mob/var/is_jittery = FALSE
/mob/var/jitteriness = FALSE//Carbon
/// Adds amount to a human's jitteriness (capped at 1000) and starts the jitter effect when high enough.
/mob/proc/make_jittery(var/amount)
	if (!istype(src, /mob/living/human)) // for the moment, only humans get dizzy
		return

	jitteriness = min(1000, jitteriness + amount)	// store what will be new value
													// clamped to max 1000
	if (jitteriness > 100 && !is_jittery)
		spawn(0)
			jittery_process()


/// Typo from the oriignal coder here, below lies the jitteriness process. So make of his code what you will, the previous comment here was just a copypaste of the above.
/mob/proc/jittery_process()
	//var/old_x = pixel_x
	//var/old_y = pixel_y
	is_jittery = TRUE
	while (jitteriness > 100)
//		var/amplitude = jitteriness*(sin(jitteriness * 0.044 * world.time) + 1) / 70
//		pixel_x = amplitude * sin(0.008 * jitteriness * world.time)
//		pixel_y = amplitude * cos(0.008 * jitteriness * world.time)

		var/amplitude = min(4, jitteriness / 100)
		pixel_x = old_x + rand(-amplitude, amplitude)
		pixel_y = old_y + rand(-amplitude/3, amplitude/3)

		sleep(1)
	//endwhile - reset the pixel offsets to zero
	is_jittery = FALSE
	pixel_x = old_x
	pixel_y = old_y


///handles up-down floaty effect in space and zero-gravity
/mob/var/is_floating = FALSE
/mob/var/floatiness = FALSE

/// Decides whether the mob should float, based on anchoring, buckling and nearby dense objects.
/mob/proc/update_floating(var/dense_object=0)

	if (anchored||buckled)
		make_floating(0)
		return


	if (dense_object && Check_Shoegrip())
		make_floating(0)
		return

	make_floating(1)
	return

/// Turns floating on or off according to n, starting or stopping the animation as needed.
/mob/proc/make_floating(var/n)
	if (buckled)
		if (is_floating)
			stop_floating()
		return
	floatiness = n

	if (floatiness && !is_floating)
		start_floating()
	else if (!floatiness && is_floating)
		stop_floating()

/// Starts the looping up and down hover animation.
/mob/proc/start_floating()

	is_floating = TRUE

	var/amplitude = 2 //maximum displacement from original position
	var/period = 36 //time taken for the mob to go up >> down >> original position, in deciseconds. Should be multiple of 4

	var/top = old_y + amplitude
	var/bottom = old_y - amplitude
	var/half_period = period / 2
	var/quarter_period = period / 4

	animate(src, pixel_y = top, time = quarter_period, easing = SINE_EASING | EASE_OUT, loop = -1)		//up
	animate(pixel_y = bottom, time = half_period, easing = SINE_EASING, loop = -1)						//down
	animate(pixel_y = old_y, time = quarter_period, easing = SINE_EASING | EASE_IN, loop = -1)			//back

/// Stops the hover animation and returns the mob to its resting vertical offset.
/mob/proc/stop_floating()
	animate(src, pixel_y = old_y, time = 5, easing = SINE_EASING | EASE_IN) //halt animation
	//reset the pixel offsets to zero
	is_floating = FALSE

/// Plays a short lunge animation toward A to show an attack.
/atom/movable/proc/do_attack_animation(atom/A)

	var/pixel_x_diff = FALSE
	var/pixel_y_diff = FALSE
	var/direction = get_dir(src, A)
	switch(direction)
		if (0)
			pixel_y_diff = pick(0, -8, 8)
			pixel_x_diff = pick(0, -8, 8)
		if (NORTH)
			pixel_y_diff = 8
		if (SOUTH)
			pixel_y_diff = -8
		if (EAST)
			pixel_x_diff = 8
		if (WEST)
			pixel_x_diff = -8
		if (NORTHEAST)
			pixel_x_diff = 8
			pixel_y_diff = 8
		if (NORTHWEST)
			pixel_x_diff = -8
			pixel_y_diff = 8
		if (SOUTHEAST)
			pixel_x_diff = 8
			pixel_y_diff = -8
		if (SOUTHWEST)
			pixel_x_diff = -8
			pixel_y_diff = -8
	if (!queue_attack_lunge(pixel_x_diff, pixel_y_diff))
		attack_lunge_draw(pixel_x_diff, pixel_y_diff)

/// Queues the lunge to be drawn later in the tick. FALSE draws it now.
/atom/movable/proc/queue_attack_lunge(dx, dy)
	return FALSE

/// Draws an attack lunge of dx, dy pixels and back.
/atom/movable/proc/attack_lunge_draw(pixel_x_diff, pixel_y_diff)
	// Parallel: a plain animate replaces every running animation of the atom,
	// and cut a walker's own step slide (pixel_w/pixel_z, human_tile_step_slide):
	// a fighter with no player who struck mid-step, or just after a dodge, was
	// drawn a whole tile ahead at once (all modes video).
	animate(src, pixel_x = pixel_x + pixel_x_diff, pixel_y = pixel_y + pixel_y_diff, time = 2, flags = ANIMATION_PARALLEL)
	animate(pixel_x = rest_pixel_x(), pixel_y = rest_pixel_y(), time = 2)

/// Where attack animations return to; a tree climber rests at the treetop.
/atom/movable/proc/rest_pixel_x()
	return initial(pixel_x)

/// Returns the resting pixel_y offset of this movable.
/atom/movable/proc/rest_pixel_y()
	return initial(pixel_y)

/mob/do_attack_animation(atom/A)
	..()
	is_floating = FALSE // If we were without gravity, the bouncing animation got stopped, so we make sure we restart the bouncing after the next movement.
	if (limb_blow_at(A))
		return // the weapon in their hand does the striking (limb_fight.dm)

	// What icon do we use for the attack?
	var/image/I
	if (hand && l_hand) // Attacked with item in left hand.
		I = image(l_hand.icon, A, l_hand.icon_state, creature_depth_true_layer(A) + 1)
	else if (!hand && r_hand) // Attacked with item in right hand.
		I = image(r_hand.icon, A, r_hand.icon_state, creature_depth_true_layer(A) + 1)
	else // Attacked with a fist?
		return

	// Who can see the attack?
	var/list/viewing = list()
	for (var/mob/M in viewers(A))
		if (M.client)
			viewing |= M.client
	flick_overlay(I, viewing, 5) // 5 ticks/half a second

	// Scale the icon.
	I.transform *= 0.75
	// Set the direction of the icon animation.
	var/direction = get_dir(src, A)
	if (direction & NORTH)
		I.pixel_y = -16
	else if (direction & SOUTH)
		I.pixel_y = 16

	if (direction & EAST)
		I.pixel_x = -16
	else if (direction & WEST)
		I.pixel_x = 16

	if (!direction) // Attacked self?!
		I.pixel_z = 16

	// And animate the attack!
	animate(I, alpha = 175, pixel_x = FALSE, pixel_y = FALSE, pixel_z = FALSE, time = 3)

// Call-local visual companion to a stationary do_after. It owns images only;
// movement, camera offsets, action admission and rewards remain with the caller.
/// Creates a visual strike animation for tool working on target for duration, or returns null if not allowed.
/mob/proc/prepare_resource_work_animation(obj/item/tool, atom/target, duration)
	if (!may_do_after || !tool || !target || duration <= 0)
		return null
	return new /datum/resource_work_animation(src, tool, target, duration)

/datum/resource_work_animation
	should_save = FALSE
	var/mob/actor
	var/obj/item/tool
	var/atom/target
	var/client/controller
	var/atom/origin
	var/atom/target_loc
	var/sx
	var/sy
	var/active_tool
	var/expires
	var/running = TRUE
	var/image/strike
	var/strike_appearance
	var/list/viewing = list()
	var/list/projected_strikes = list()
	var/list/projection_owners = list()

/datum/resource_work_animation/New(mob/user, obj/item/held_tool, atom/work_target, duration)
	..()
	actor = user
	tool = held_tool
	target = work_target
	controller = user.client
	origin = user.loc
	target_loc = target.loc
	sx = user.step_x
	sy = user.step_y
	active_tool = user.get_active_hand() == tool
	expires = world.time + duration
	spawn(0)
		animate_work_images()

/// Returns TRUE while the actor, tool and target are all still in place and the work may keep animating.
/datum/resource_work_animation/proc/valid(require_wait = TRUE)
	return running && actor && !actor.gcDestroyed && !actor.gc_destroyed && !actor.stat && !actor.incapacitated() && actor.client == controller && (!controller || controller.mob == actor) && actor.loc == origin && actor.step_x == sx && actor.step_y == sy && tool && !tool.gcDestroyed && !tool.gc_destroyed && tool.loc == actor && (actor.l_hand == tool || actor.r_hand == tool) && (!active_tool || actor.get_active_hand() == tool) && target && !target.gcDestroyed && !target.gc_destroyed && target.loc == target_loc && world.time < expires && (!require_wait || !actor.may_do_after)

/// Background loop that shows a tool strike every half second while the work stays valid.
/datum/resource_work_animation/proc/animate_work_images()
	try
		// The caller immediately enters do_after without yielding. A rejected
		// wait stops us synchronously; only an observed admitted wait can draw.
		// If spawn runs first, wait for admission without displaying anything.
		while (valid(FALSE) && actor.may_do_after)
			sleep(1)
		var/next_strike = world.time
		while (valid())
			if (world.time >= next_strike)
				show_strike()
				next_strike = world.time + 5
			sleep(1)
	catch (var/exception/animation_error)
		stop()
		throw animation_error
	stop()

/// Draws one tool strike image on the target and shows it to nearby viewers.
/datum/resource_work_animation/proc/show_strike()
	clear_strike()
	if (ishuman(actor))
		var/mob/living/human/worker = actor
		if (worker.dance_rig && worker.dance_rig.mode == LIMBS_WORK)
			return // the tool in their hand does the striking (limb_work.dm)
	strike = image(tool.icon, target, tool.icon_state, target.layer + 1)
	strike.transform *= 0.75
	// The worker's body leans into the strike (body_motion.dm, transform
	// only); the tool image then travels half as far so it doesn't over-swing.
	var/reach = 16
	if (ishuman(actor))
		var/mob/living/human/H = actor
		if (H.body_motion_work(target))
			reach = 8
	var/direction = get_dir(actor, target)
	if (direction & NORTH)
		strike.pixel_y = -reach
	else if (direction & SOUTH)
		strike.pixel_y = reach
	if (direction & EAST)
		strike.pixel_x = -reach
	else if (direction & WEST)
		strike.pixel_x = reach
	if (!direction)
		strike.pixel_z = reach
	// Seal the producer appearance before any per-client animation starts.
	strike_appearance = strike.appearance
	for (var/mob/M in viewers(target))
		if (M.client)
			viewing |= M.client
	for (var/client/C in viewing)
		var/datum/root_tree_presenter/P = C.root_tree_presenter
		if (P && P.scene_active && root_tree_family(target))
			// A root scene owns its tree FX. An unavailable lease withholds only
			// this cosmetic strike, never publishes a conflicting GAME image.
			var/image/I = P.resource_strike(src)
			if (I)
				projected_strikes[C] = I
				projection_owners[C] = P
				animate(I, alpha = 175, pixel_x = 0, pixel_y = 0, pixel_z = 0, time = 3)
		else
			C.images += strike
	animate(strike, alpha = 175, pixel_x = 0, pixel_y = 0, pixel_z = 0, time = 3)

/// Removes the strike images projected to clients through root presenters.
/datum/resource_work_animation/proc/clear_projected_strikes()
	for (var/client/C in projected_strikes)
		var/image/I = projected_strikes[C]
		var/datum/root_tree_presenter/P = projection_owners[C]
		if (P)
			P.remove_work_image(I)
		C.images -= I
	projected_strikes.Cut()
	projection_owners.Cut()

/// Removes the current strike image from every client viewing it.
/datum/resource_work_animation/proc/clear_strike()
	clear_projected_strikes()
	for (var/client/C in viewing)
		C.images -= strike
	viewing.Cut()
	strike = null
	strike_appearance = null

/// Ends the animation and releases all references it holds.
/datum/resource_work_animation/proc/stop()
	running = FALSE
	clear_strike()
	actor = null
	tool = null
	target = null
	controller = null
	origin = null
	target_loc = null

/datum/resource_work_animation/Destroy()
	stop()
	return ..()

/// Rotates the mob's facing through the compass directions for spintime, one turn every speed ticks.
/mob/proc/spin(spintime, speed)
	spawn()
		var/D = dir
		while (spintime >= speed)
			sleep(speed)
			switch(D)
				if (NORTH)
					D = EAST
				if (SOUTH)
					D = WEST
				if (EAST)
					D = SOUTH
				if (WEST)
					D = NORTH
			set_dir(D)
			spintime -= speed
	return

/// This is an ownership constructor, not an exception for foreign images.
/// The exact running producer supplies its sealed, still-unanimated strike.
/// A fresh ordinary visual decision is deliberately stricter than canopy-only
/// admission: a visible occluder must not reveal a hidden worker or tool FX.
/datum/root_tree_presenter/proc/resource_strike(datum/resource_work_animation/A)
	if(retired || !scene_active || !owner || owner.root_tree_presenter != src || owner.los_context != context || owner.los_dirty || work_images.len >= 64 || !planes_admitted())
		return null
	if(!A || !A.valid() || !A.strike || A.strike.appearance != A.strike_appearance || A.strike.loc != A.target || !context.root_tree_admitted(A.target))
		return null
	var/atom/T = A.target
	if(!published_frames[T] || source_appearances[T] != T.appearance || !frame_lights[T])
		return null
	var/datum/los_snapshot/S = context.capture(TRUE)
	if(!S || context.decision_snapshot(T, S, "visual") == LOS_DENY || context.decision_snapshot(A.actor, S, "visual") == LOS_DENY)
		return null
	var/image/I = image(A.strike.appearance, T)
	I.plane = ROOT_TREE_PLANE
	I.color = frame_lights[T]
	I.appearance_flags |= RESET_COLOR|RESET_ALPHA|RESET_TRANSFORM
	I.override = FALSE
	I.mouse_opacity = 0
	work_images[I] = T
	owned_images += I
	owner.images += I
	return I
