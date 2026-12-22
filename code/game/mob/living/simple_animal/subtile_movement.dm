// Explicit AI admission, never client authority. One finite worker per actor.
// Vendors opt in; native walk()/walk_to(), vehicles and player bodies stay legacy.
/mob/living/simple_animal
	var/npc_subtile_enabled = FALSE
	var/tmp/datum/npc_subtile_transaction/npc_subtile_transaction
	var/tmp/datum/npc_subtile_pulse/npc_subtile_pulse
	var/tmp/npc_subtile_offset_owned = FALSE
	var/tmp/npc_subtile_import_owned = FALSE
	var/tmp/npc_subtile_until = 0
	var/tmp/npc_subtile_glide_owned = FALSE
	var/tmp/npc_subtile_previous_glide
	var/tmp/npc_subtile_applied_glide
	var/list/npc_subtile_position
	var/npc_subtile_follow_enabled = FALSE
	var/tmp/datum/npc_subtile_follow/npc_subtile_follow
	var/npc_subtile_flee_enabled = FALSE
	var/tmp/datum/npc_subtile_flee/npc_subtile_flee
	var/tmp/list/npc_subtile_flee_ticket
	var/npc_subtile_species_enabled = FALSE
	var/npc_subtile_pet_enabled = FALSE
	var/tmp/datum/npc_subtile_pet_walk/npc_subtile_pet_walk
	var/npc_subtile_recovery_enabled = FALSE
	var/tmp/datum/npc_subtile_recovery/npc_subtile_recovery
	var/tmp/datum/npc_subtile_pending_intent/npc_subtile_pending_intent
	var/tmp/datum/npc_subtile_wild_walk/npc_subtile_wild_walk
	// Experimental collision bridge; the normal 32x32 admission guard stays in force.
	var/tmp/npc_subtile_large_exit_enabled = FALSE
	var/tmp/datum/npc_subtile_large_frame/npc_subtile_large_frame
	// Free movement near players: animals that did not opt in move freely only
	// while a player is close enough to see them, in 8px pulses (a quarter of
	// the cost of 2px ones). Out of sight they take ordinary tile steps.
	var/npc_subtile_auto = TRUE
	var/tmp/npc_subtile_auto_owned = FALSE
	var/tmp/npc_subtile_watch_checked = -INFINITY
	var/tmp/npc_subtile_watch_cached = FALSE

/// Returns a list snapshot of this animal's tile and sub-tile pixel position.
/mob/living/simple_animal/proc/npc_subtile_snapshot()
	return list("x" = x, "y" = y, "z" = z, "sx" = step_x, "sy" = step_y)

// Fast check that this body still stands at its own trusted snapshot S
// (built by npc_subtile_snapshot), without allocating a new one.
/// Returns TRUE when this animal is exactly at the position recorded in snapshot S.
/mob/living/simple_animal/proc/npc_subtile_at(list/S)
	return islist(S) && S["x"] == x && S["y"] == y && S["z"] == z && S["sx"] == step_x && S["sy"] == step_y

/// Returns TRUE when this animal has the standard one-tile 32 pixel bounds that sub-tile movement requires.
/mob/living/simple_animal/proc/npc_subtile_shape()
	return isturf(loc) && world.icon_size == 32 && bound_x == 0 && bound_y == 0 && bound_width == 32 && bound_height == 32 && isnum(step_x) && isnum(step_y) && step_x == round(step_x) && step_y == round(step_y) && step_x >= 0 && step_x < 32 && step_y >= 0 && step_y < 32

// Contact decisions keep their existing Life cadence. Do not use turf entry
// during an owned pulse as proof that either animal has finished arriving.
/// Returns TRUE when no sub-tile step is in progress and any owned offset has been cleared.
/mob/living/simple_animal/proc/npc_subtile_settled()
	return !src.npc_subtile_transaction && !src.npc_subtile_pulse && world.time >= src.npc_subtile_until && (!src.npc_subtile_offset_owned || !(src.step_x || src.step_y))

/// Returns TRUE when this animal, and other if given, have both finished sub-tile movement.
/mob/living/simple_animal/proc/npc_subtile_contact_settled(mob/living/simple_animal/other = null)
	return src.npc_subtile_settled() && (!other || other.npc_subtile_settled())

// Other species retain their existing staged cadence.
/// Returns the interval to use for wandering movement in the given mode. Returns interval unchanged by default.
/mob/living/simple_animal/proc/npc_subtile_wild_period(mode, interval)
	return interval

// Native walk lag is in deciseconds, rounded down to whole server ticks (at
// least one); tests/wildlife_arrival measured this cadence on 516.1688. Using
// the same quantised interval keeps sub-tile arrival on the legacy schedule.
/// Rounds lag down to a whole number of world ticks (at least one) and returns it as a time interval.
/mob/living/simple_animal/proc/npc_subtile_native_interval(lag)
	return max(1, floor(lag / world.tick_lag + 0.001)) * world.tick_lag

// Native walk(0) cancels a continuous walker, but not the step-based pursuit.
// Keep the same distinction for staged owners and their pending commands.
/// Stops follow, flee, pet and wandering walks and cancels any native walk on this animal.
/mob/living/simple_animal/proc/npc_subtile_stop_continuous_walk()
	src.npc_subtile_stop_follow()
	src.npc_subtile_stop_flee()
	src.npc_subtile_stop_pet_walk()
	src.npc_subtile_stop_wild_walk()
	walk(src, 0)

/// Returns TRUE when this animal is an unplayed, conscious, mobile NPC allowed to use sub-tile movement.
/mob/living/simple_animal/proc/npc_subtile_authority_ready()
	return !client && !stat && canmove && !anchored && !lying && !prone && !resting && !paralysis && !stunned && !weakened && !sleeping && !(status_flags & FAKEDEATH) && !buckled && !restrained() && !pulling && !pulledby && !ride && !rider && !control_object && !incorporeal_move && (!grab_list || !grab_list.len) && (!grabbed_by || !grabbed_by.len) && (!pinned || !pinned.len)

/// Returns TRUE when this animal is both eligible and correctly shaped for sub-tile movement.
/mob/living/simple_animal/proc/npc_subtile_ready()
	// Up on a storey it steps tile by tile across the floor (storey_npcs.dm).
	return !loft_floor && npc_subtile_authority_ready() && npc_subtile_shape()

/// Turns sub-tile movement on or off for this animal. Returns FALSE when it cannot change right now.
/mob/living/simple_animal/proc/set_npc_subtile(enabled)
	if (npc_subtile_transaction || npc_subtile_pulse || !npc_subtile_shape() || ((!enabled || !npc_subtile_offset_owned) && (step_x || step_y)))
		return FALSE
	if (!enabled && npc_subtile_wild_walk && !npc_subtile_intent_valid(npc_subtile_wild_walk))
		return FALSE
	npc_subtile_enabled = !!enabled
	if (!enabled)
		npc_subtile_stop_pursuit()
		npc_subtile_stop_wild_walk()
		npc_subtile_offset_owned = FALSE
		npc_subtile_release_glide()
	return TRUE

// Whether a player is within view range on this level, cached for 2 seconds.
/// Returns TRUE when a player is within 12 tiles on the same level. The answer is cached for 20 ticks.
/mob/living/simple_animal/proc/npc_subtile_watched()
	if (world.time < npc_subtile_watch_checked + 20)
		return npc_subtile_watch_cached
	npc_subtile_watch_checked = world.time
	npc_subtile_watch_cached = FALSE
	var/turf/here = get_turf(src)
	if (here)
		for (var/client/C in clients)
			var/turf/there = get_turf(C.mob)
			if (there && there.z == here.z && get_dist(here, there) <= 12)
				npc_subtile_watch_cached = TRUE
				break
	return npc_subtile_watch_cached

// Turns free movement on for a watched animal, and back off once nobody is
// near and it stands aligned on a tile with nothing in flight.
/// Automatically enables sub-tile movement while a player watches this animal and releases it when nobody does.
/mob/living/simple_animal/proc/npc_subtile_auto_admit()
	if (!npc_subtile_auto || client || (npc_subtile_enabled && !npc_subtile_auto_owned))
		return
	if (npc_subtile_watched())
		if (!npc_subtile_enabled && !step_x && !step_y && !npc_subtile_transaction && !npc_subtile_pulse)
			npc_subtile_take_auto_admission()
		return
	if (npc_subtile_auto_owned && !npc_subtile_transaction && !npc_subtile_pulse && !step_x && !step_y && set_npc_subtile(FALSE))
		npc_subtile_species_enabled = FALSE
		npc_subtile_auto_owned = FALSE

/// Marks sub-tile movement as enabled and owned by the automatic admission system.
/mob/living/simple_animal/proc/npc_subtile_take_auto_admission()
	npc_subtile_enabled = TRUE
	npc_subtile_species_enabled = TRUE
	npc_subtile_auto_owned = TRUE

// Explicit opt-ins (vendors) keep 2px pulses; watched wildlife uses 8px.
/// Returns the pixels per movement pulse, larger for automatically admitted animals.
/mob/living/simple_animal/proc/npc_subtile_pulse_px()
	return npc_subtile_auto_owned ? 8 : 2

/// Restores the glide size this animal had before sub-tile movement changed it.
/mob/living/simple_animal/proc/npc_subtile_release_glide()
	if (npc_subtile_glide_owned)
		if (glide_size == npc_subtile_applied_glide)
			glide_size = npc_subtile_previous_glide
		npc_subtile_glide_owned = FALSE

// A continuous AI owner excludes other producers between its pulse steps too.
/// Returns TRUE when owner is allowed to issue movement for this animal, given the intents currently active.
/mob/living/simple_animal/proc/npc_subtile_intent_valid(datum/owner)
	if ((npc_subtile_pursuit && npc_subtile_pursuit != owner) || (npc_subtile_follow && npc_subtile_follow != owner) || (npc_subtile_flee && npc_subtile_flee != owner) || (npc_subtile_pet_walk && npc_subtile_pet_walk != owner) || (npc_subtile_recovery && npc_subtile_recovery != owner) || (npc_subtile_wild_walk && npc_subtile_wild_walk != owner))
		return FALSE
	return !owner || owner == npc_subtile_pursuit || owner == npc_subtile_follow || owner == npc_subtile_flee || owner == npc_subtile_pet_walk || owner == npc_subtile_recovery || owner == npc_subtile_wild_walk

// The AI chooses a destination ONCE and retains its existing sleep/throttle.
// Return first physical progress synchronously, then finish within that interval.
// No AI, path search, RNG, client FPS changes or queued intents inside the worker.
/// Moves this animal one step to destination, using sub-tile pulses over interval when enabled. Returns TRUE on success.
/mob/living/simple_animal/proc/ai_step(turf/destination, interval, pulse_only = FALSE, list/receipt = null, datum/intent_owner = null)
	// Nobody connected: no new step from any worker (#4197).
	if (npc_subtile_transaction || world.time < npc_subtile_until || !npc_subtile_intent_valid(intent_owner) || ecology_animal_frozen(src))
		return FALSE
	npc_subtile_auto_admit()
	// A wide body lies over the tiles north and east of its own, where get_dir from it finds no direction.
	var/direction = get_dir(isnull(wide_bound_left) ? src : loc, destination)
	if (!npc_subtile_enabled || !npc_subtile_ready() || !(direction in alldirs) || destination != get_step(src, direction) || !isnum(interval) || interval < world.tick_lag || interval > 100)
		if (pulse_only)
			return FALSE
		if (npc_subtile_offset_owned && (step_x || step_y))
			return FALSE
		return Move(destination, direction)
	if ((step_x || step_y) && !npc_subtile_offset_owned)
		if (pulse_only)
			return FALSE
		return Move(destination, direction)
	// A hill slows the step as it slows a person's (terrain_height.dm).
	if (!step_x && !step_y)
		interval = min(100, interval * npc_slope_factor(destination))
	var/datum/npc_subtile_transaction/T = new
	T.actor = src
	T.intent_owner = intent_owner
	T.direction = direction
	T.start_time = world.time
	T.end_time = world.time + interval
	T.expected = npc_subtile_snapshot()
	T.generation = move_gen
	T.target = target_obj
	T.combat_target = target_mob
	T.following = following_mob
	T.stance = stance
	T.remaining_x = (direction & EAST) ? 32 - step_x : (direction & WEST) ? (step_x ? step_x : 32) : 0
	T.remaining_y = (direction & NORTH) ? 32 - step_y : (direction & SOUTH) ? (step_y ? step_y : 32) : 0
	T.pulse_px = npc_subtile_pulse_px()
	npc_subtile_transaction = T
	// Capture this admission before Move callbacks can change actor ownership.
	if (!isnull(receipt))
		receipt["transaction"] = T
	// Only the continuous wildlife walker opts into terminal continuation.
	// Capture the exact transaction before its first potentially reentrant Move.
	if (receipt && receipt["wild_continuation"] && istype(intent_owner, /datum/npc_subtile_wild_walk))
		var/datum/npc_subtile_wild_walk/W = intent_owner
		if (!W.bind_transaction(T))
			T.finish()
			return FALSE
		receipt["wild_bound"] = TRUE
	npc_subtile_previous_glide = glide_size
	npc_subtile_glide_owned = TRUE
	glide_size = max(T.remaining_x, T.remaining_y) * world.tick_lag / interval
	if ((direction & (direction - 1)) && !(appearance_flags & LONG_GLIDE))
		glide_size *= ROOT2_FAST
	npc_subtile_applied_glide = glide_size
	var/continue_pulses = FALSE
	try
		continue_pulses = T.advance()
	catch (var/exception/npc_initial_error)
		T.finish(npc_initial_error)
		throw npc_initial_error
	if (!T.distance)
		T.finish()
		return FALSE
	// end_time is a float sum of ticks; half a tick early keeps the next
	// admission on the tick the pulse finishes rather than one tick later.
	npc_subtile_until = T.end_time - world.tick_lag / 2
	spawn(0)
		T.perform_rest(continue_pulses)
	return TRUE

// Every AI paces its next step by its own delay, so a hill can make a step
// longer but going down never makes it shorter.
/// Returns how many times longer this animal's step to destination takes on the slope, 1 or more.
/mob/living/simple_animal/proc/npc_slope_factor(turf/destination)
	if (flying)
		return 1
	var/levels = terrain_step_levels(get_turf(src), destination)
	return levels ? max(1, terrain_grade_factor(levels, destination.terrain_packed())) : 1

// For future AI paths that must distinguish initial progress from arrival.
// No legacy Move fallback is allowed: it would not have a pulse receipt.
/// Takes a sub-tile step to destination and waits for it to finish. Returns TRUE when it arrived.
/mob/living/simple_animal/proc/ai_step_wait(turf/destination, interval, datum/intent_owner = null)
	var/list/receipt = list()
	if (!ai_step(destination, interval, TRUE, receipt, intent_owner))
		return FALSE
	var/datum/npc_subtile_transaction/T = receipt["transaction"]
	if (!T)
		return FALSE
	return T.wait_for_completion()

// Reacquire the grid only through paid native pulses. No teleport, snap or
// unowned legacy Move is allowed, even if both alignment directions are blocked.
/// Nudges this animal back onto the tile grid along its offset axis. Returns TRUE when it moved.
/mob/living/simple_animal/proc/npc_subtile_settle_axis(datum/owner, interval_base)
	if (!npc_subtile_intent_valid(owner) || !npc_subtile_ready() || !npc_subtile_offset_owned || !(step_x || step_y))
		return FALSE
	if (npc_subtile_transaction || world.time < npc_subtile_until)
		sleep(max(world.tick_lag, npc_subtile_until - world.time))
		return FALSE
	var/direction
	var/distance
	if (step_x)
		direction = step_x <= 16 ? WEST : EAST
		distance = step_x <= 16 ? step_x : 32 - step_x
	else
		direction = step_y <= 16 ? SOUTH : NORTH
		distance = step_y <= 16 ? step_y : 32 - step_y
	var/interval = max(world.tick_lag, interval_base * distance / 32)
	var/started = world.time
	var/list/before = npc_subtile_snapshot()
	var/generation = move_gen
	var/atom/path_target = target_obj
	var/mob/living/combat_target = target_mob
	var/atom/following = following_mob
	var/old_stance = stance
	var/arrived = ai_step_wait(get_step(src, direction), interval, owner)
	if (!arrived && npc_subtile_intent_valid(owner) && npc_subtile_ready() && move_gen == generation && target_obj == path_target && target_mob == combat_target && following_mob == following && stance == old_stance && world.time == started && !npc_subtile_transaction && world.time >= npc_subtile_until && human_subtile_same(before, npc_subtile_snapshot()))
		var/other_interval = max(world.tick_lag, interval_base * (32 - distance) / 32)
		arrived = ai_step_wait(get_step(src, turn(direction, 180)), other_interval, owner)
	if (npc_subtile_intent_valid(owner) && world.time == started)
		sleep(max(world.tick_lag, interval_base))
	return arrived

/// Starts a recovery that realigns a misaligned animal to the tile grid. Returns TRUE when started.
/mob/living/simple_animal/proc/npc_subtile_request_recovery()
	if (!npc_subtile_recovery_enabled || !npc_subtile_enabled || !npc_subtile_ready() || !npc_subtile_offset_owned || !(step_x || step_y) || npc_subtile_transaction || world.time < npc_subtile_until || !npc_subtile_intent_valid(null))
		return FALSE
	npc_subtile_prune_pending()
	walk(src, 0)
	if (moving)
		moving = FALSE
		found_path = list()
		target_obj = null
	var/previous_generation = move_gen
	move_gen++
	if (npc_subtile_pending_intent && npc_subtile_pending_intent.generation == previous_generation)
		npc_subtile_pending_intent.generation = move_gen
	var/datum/npc_subtile_recovery/R = new
	R.actor = src
	R.generation = move_gen
	R.expected_stance = stance
	R.expected_combat_target = target_mob
	R.expected_path_target = target_obj
	R.expected_following = following_mob
	npc_subtile_recovery = R
	spawn(0)
		R.perform()
	return TRUE

// At most one command may wait for recovery. A newer valid command replaces
// it; explicit stop, ownership generation changes and changed AI state revoke it.
/// Stores a movement intent of the given kind to run later once the animal can move. Returns TRUE when stored.
/mob/living/simple_animal/proc/npc_subtile_defer_intent(kind, atom/target, mode = null, distance_limit = null, interval = null, side_direction = 0, blocked_wild_owner = FALSE, list/flee_ticket = null)
	if (!(npc_subtile_can_defer() || (blocked_wild_owner && kind == "wild" && npc_subtile_wild_walk && npc_subtile_recovery_enabled && npc_subtile_offset_owned && (step_x || step_y))) || !npc_subtile_enabled || (!target && !(kind == "wild" && (mode == "random" || mode == "direction"))))
		return FALSE
	if (kind == "flee" && (isnull(flee_ticket) || !isnum(flee_ticket["expires_at"]) || world.time >= flee_ticket["expires_at"]))
		return FALSE
	var/datum/npc_subtile_pending_intent/P = new
	P.actor = src
	P.target = target
	P.kind = kind
	P.mode = mode
	P.distance_limit = distance_limit
	P.interval = interval
	P.side_direction = side_direction
	P.flee_ticket = flee_ticket
	if (kind == "pursuit" && side_direction)
		P.side_origin = get_turf(src)
		P.side_target = get_turf(target)
	P.generation = move_gen
	P.expected_stance = stance
	P.expected_behaviour = behaviour
	P.expected_combat_target = target_mob
	P.expected_following = following_mob
	if (kind == "flee")
		P.expires_at = flee_ticket["expires_at"]
	var/datum/npc_subtile_pending_intent/previous = npc_subtile_pending_intent
	npc_subtile_pending_intent = P
	if (!P.valid())
		npc_subtile_pending_intent = previous
		npc_subtile_prune_pending()
		return FALSE
	return TRUE

/// Returns TRUE when new movement intents should be deferred instead of run immediately.
/mob/living/simple_animal/proc/npc_subtile_can_defer()
	return npc_subtile_recovery || (npc_subtile_recovery_enabled && npc_subtile_offset_owned && (step_x || step_y) && !npc_subtile_ready() && !client && !stat)

// A matching explicit stop clears its pending kind first. Other still-valid
// commands may transfer when the previous movement generation is released.
/// Advances the movement generation if it still equals generation, optionally keeping the pending intent. Returns TRUE on success.
/mob/living/simple_animal/proc/npc_subtile_release_generation(generation, transfer_pending)
	if (move_gen != generation)
		return FALSE
	if (transfer_pending)
		npc_subtile_prune_pending()
	move_gen++
	if (transfer_pending && npc_subtile_pending_intent && npc_subtile_pending_intent.generation == generation)
		npc_subtile_pending_intent.generation = move_gen
	return TRUE

/// Discards the pending movement intent when it is of the given kind.
/mob/living/simple_animal/proc/npc_subtile_cancel_pending(kind)
	if (npc_subtile_pending_intent && npc_subtile_pending_intent.kind == kind)
		npc_subtile_pending_intent = null

/// Discards the pending movement intent if it is no longer valid.
/mob/living/simple_animal/proc/npc_subtile_prune_pending()
	if (npc_subtile_pending_intent && !npc_subtile_pending_intent.valid())
		npc_subtile_pending_intent = null

// Pulse-time invalidation deliberately avoids view and target searches.
/// Discards the pending movement intent if it fails the cheap base validity checks.
/mob/living/simple_animal/proc/npc_subtile_prune_pending_fast()
	if (npc_subtile_pending_intent && !npc_subtile_pending_intent.base_valid())
		npc_subtile_pending_intent = null

/// Runs the stored pending movement intent if the animal is now ready. Returns TRUE when it started.
/mob/living/simple_animal/proc/npc_subtile_dispatch_pending()
	npc_subtile_prune_pending()
	var/datum/npc_subtile_pending_intent/P = npc_subtile_pending_intent
	if (!P || npc_subtile_recovery || npc_subtile_transaction || world.time < npc_subtile_until || !npc_subtile_ready() || (npc_subtile_offset_owned && (step_x || step_y)) || !npc_subtile_intent_valid(null))
		return FALSE
	// Consume before dispatch so stop/replacement callbacks cannot replay it twice.
	npc_subtile_pending_intent = null
	switch (P.kind)
		if ("pursuit")
			return npc_subtile_start_pursuit(P.target, P.side_direction)
		if ("follow")
			return npc_subtile_start_follow(P.target)
		if ("flee")
			return npc_subtile_start_flee(P.target, P.distance_limit, P.interval, null, P.flee_ticket)
		if ("pet")
			var/mob/living/simple_animal/pet/pet = src
			return pet.npc_subtile_start_pet_walk(P.target, P.mode, P.distance_limit, P.interval)
		if ("wild")
			return npc_subtile_start_wild_walk(P.mode, P.target, P.interval, P.side_direction, P.distance_limit)
	return FALSE

/datum/npc_subtile_pending_intent
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/atom/target
	var/kind
	var/mode
	var/distance_limit
	var/interval
	var/list/flee_ticket
	var/side_direction = 0
	var/turf/side_origin
	var/turf/side_target
	var/generation
	var/expected_stance
	var/expected_behaviour
	var/mob/living/expected_combat_target
	var/atom/expected_following
	var/expires_at = 0

/// Returns TRUE when the actor still holds this pending intent and it has not expired.
/datum/npc_subtile_pending_intent/proc/base_valid()
	if (!actor || isDeleted(actor) || actor.npc_subtile_pending_intent != src || !actor.npc_subtile_recovery_enabled || !actor.npc_subtile_enabled || actor.client || actor.stat || actor.move_gen != generation || actor.stance != expected_stance || actor.behaviour != expected_behaviour || actor.target_mob != expected_combat_target || actor.following_mob != expected_following || (!target && !(kind == "wild" && (mode == "random" || mode == "direction"))) || (target && isDeleted(target)))
		return FALSE
	return !expires_at || world.time < expires_at

/// Returns TRUE when this pending intent is still valid for its actor and target.
/datum/npc_subtile_pending_intent/proc/valid()
	if (!base_valid())
		return FALSE
	if (kind == "wild" && (mode == "random" || mode == "direction"))
		return actor.npc_subtile_species_enabled && isnum(interval) && interval >= world.tick_lag && interval <= 100 && (mode == "random" || (side_direction in alldirs))
	var/turf/target_turf = get_turf(target)
	if (!target_turf || actor.z != target_turf.z)
		return FALSE
	// Recovery may cross a turf boundary after the AI chose a side-step.
	// Drop that stale direction while retaining the still-valid pursuit request.
	if (kind == "pursuit" && side_direction && (!(side_direction in alldirs) || get_turf(actor) != side_origin || target_turf != side_target))
		side_direction = 0
		side_origin = null
		side_target = null
	switch (kind)
		if ("pursuit")
			return actor.npc_subtile_pursuit_enabled && (!side_direction || ((side_direction in alldirs) && get_turf(actor) == side_origin && target_turf == side_target)) && actor.target_mob == target && actor.SA_attackable(target) && ((target in view(actor.aggro_vision_range, actor)) || (target in view(actor.idle_vision_range, actor)))
		if ("follow")
			return actor.npc_subtile_follow_enabled && actor.following_mob == target && get_dist(actor, target) <= 6
		if ("flee")
			return actor.npc_subtile_flee_enabled && isnum(distance_limit) && distance_limit >= 0 && isnum(interval) && interval >= world.tick_lag && interval <= 100 && world.time < expires_at && get_dist(actor, target) <= distance_limit
		if ("pet")
			if (!actor.npc_subtile_pet_enabled || !istype(actor, /mob/living/simple_animal/pet) || (mode != "towards" && mode != "away") || !isnum(distance_limit) || distance_limit < 0 || !isnum(interval) || interval < world.tick_lag || interval > 100)
				return FALSE
			var/mob/living/simple_animal/pet/pet = actor
			return (mode == "towards" && pet.movement_target == target) || (mode == "away" && pet.flee_target == target && get_dist(actor, target) <= distance_limit)
		if ("wild")
			return actor.npc_subtile_species_enabled && (mode == "towards" || mode == "away" || mode == "path") && isnum(interval) && interval >= world.tick_lag && interval <= 100 && ((mode != "away" && mode != "path") || (isnum(distance_limit) && distance_limit >= 0))
	return FALSE

// Retire only an obsolete species owner once no paid physical step is active.
// Other owners and pending intents retain exclusive control.
/// Returns TRUE when a species walk can fall back to the native walk procs because no sub-tile work is pending.
/mob/living/simple_animal/proc/npc_subtile_species_legacy_ready()
	if (npc_subtile_transaction || npc_subtile_pulse || world.time < npc_subtile_until || (npc_subtile_offset_owned && (step_x || step_y)))
		return FALSE
	if (!npc_subtile_intent_valid(npc_subtile_wild_walk))
		return FALSE
	npc_subtile_stop_wild_walk()
	if (npc_subtile_pending_intent)
		return FALSE
	return npc_subtile_intent_valid(null)

// Retire only the corresponding obsolete continuous owner after a safe opt-out.
// A paid pulse, partial offset, other owner, or different pending command blocks native movement.
/// Returns TRUE when a follow, flee or pet walk of the given kind can fall back to native walking.
/mob/living/simple_animal/proc/npc_subtile_continuous_legacy_ready(kind)
	if (npc_subtile_transaction || npc_subtile_pulse || world.time < npc_subtile_until || (npc_subtile_offset_owned && (step_x || step_y)))
		return FALSE
	var/datum/owner = null
	if (kind == "follow")
		owner = npc_subtile_follow
	else if (kind == "flee")
		owner = npc_subtile_flee
	else if (kind == "pet")
		owner = npc_subtile_pet_walk
	else
		return FALSE
	if (!npc_subtile_intent_valid(owner))
		return FALSE
	if (npc_subtile_pending_intent && npc_subtile_pending_intent.kind != kind)
		return FALSE
	if (kind == "follow")
		npc_subtile_stop_follow()
	else if (kind == "flee")
		npc_subtile_stop_flee()
	else
		npc_subtile_stop_pet_walk()
	return !npc_subtile_pending_intent && npc_subtile_intent_valid(null)

// Species producers retain their native commands until explicitly opted in.
/// Starts a species walk of the given mode, using sub-tile movement when enabled and native walking otherwise.
/mob/living/simple_animal/proc/npc_subtile_species_walk(mode, atom/target = null, lag = 0, direction = 0, distance_limit = 0)
	if (ecology_animal_frozen(src))
		walk(src, 0)
		return FALSE
	npc_subtile_auto_admit()
	if (!npc_subtile_species_enabled || !npc_subtile_enabled)
		if (!npc_subtile_species_legacy_ready())
			return FALSE
		switch (mode)
			if ("random")
				walk_rand(src, lag)
			if ("towards")
				walk_towards(src, target, lag)
			if ("away")
				walk_away(src, target, distance_limit, lag)
			if ("path")
				walk_to(src, target, distance_limit, lag)
			if ("direction")
				walk(src, 0)
				walk(src, direction, lag)
			else
				return
		// This native walk has replaced any previously timed flee.
		npc_subtile_flee_ticket = null
		return
	// Pass the supplied lag in deciseconds at the adapter boundary.
	return npc_subtile_start_wild_walk(mode, target, npc_subtile_native_interval(lag), direction, distance_limit)

/// Starts a sub-tile wandering walk in the given mode. Returns TRUE when it is running.
/mob/living/simple_animal/proc/npc_subtile_start_wild_walk(mode, atom/target, interval, direction, distance_limit)
	if (!(mode in list("random", "towards", "away", "path", "direction")) || !isnum(interval) || interval < world.tick_lag || interval > 100 || (mode == "direction" && !(direction in alldirs)) || ((mode == "away" || mode == "path") && (!isnum(distance_limit) || distance_limit < 0)))
		return FALSE
	if (mode == "towards" || mode == "away" || mode == "path")
		var/turf/destination = get_turf(target)
		if (!target || isDeleted(target) || !destination || z != destination.z)
			return FALSE
	if (!npc_subtile_species_enabled || !npc_subtile_enabled)
		return FALSE
	// Reaffirming an unchanged live command must not invalidate its admitted
	// transaction or postpone its next deadline on every Life call.
	var/datum/npc_subtile_wild_walk/W = npc_subtile_wild_walk
	if (W && !npc_subtile_pending_intent && W.valid() && W.mode == mode && W.target == target && W.interval == interval && W.direction == direction && W.distance_limit == distance_limit)
		return TRUE
	if (npc_subtile_can_defer())
		return npc_subtile_defer_intent("wild", target, mode, distance_limit, interval, direction)
	if (!npc_subtile_ready())
		return FALSE
	npc_subtile_pending_intent = null
	npc_subtile_stop_follow()
	npc_subtile_stop_flee()
	npc_subtile_stop_pet_walk()
	npc_subtile_stop_pursuit()
	walk(src, 0)
	if (moving)
		moving = FALSE
		target_obj = null
		found_path = list()
	var/new_owner = !W
	if (new_owner)
		W = new
		W.actor = src
		npc_subtile_wild_walk = W
	move_gen++
	W.generation = move_gen
	W.revision++
	W.target = target
	W.mode = mode
	W.interval = interval
	W.direction = direction
	W.distance_limit = distance_limit
	W.idle_window_end = 0
	// The first pulse starts now and lands one interval later, like a native
	// walk's first step. A replaced command keeps any later paid slot.
	W.due = new_owner ? world.time : max(world.time, W.due)
	W.expected_stance = stance
	W.expected_behaviour = behaviour
	W.expected_combat_target = target_mob
	W.expected_path_target = target_obj
	W.expected_following = following_mob
	if (new_owner)
		spawn(0)
			W.perform()
	return TRUE

/// Stops the current sub-tile wandering walk, optionally cancelling a pending one.
/mob/living/simple_animal/proc/npc_subtile_stop_wild_walk(cancel_pending = TRUE)
	if (cancel_pending)
		npc_subtile_cancel_pending("wild")
	var/datum/npc_subtile_wild_walk/W = npc_subtile_wild_walk
	if (!W)
		return
	W.cancelled = TRUE
	npc_subtile_wild_walk = null
	npc_subtile_release_generation(W.generation, TRUE)
	W.detach_transaction()

/datum/npc_subtile_wild_walk
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/atom/target
	var/mode
	var/interval
	var/direction
	var/distance_limit
	var/due
	// A no-op at the target may keep the current paid start slot open until
	// its nominal arrival deadline; this is never an attack or movement queue.
	var/idle_window_end = 0
	var/revision = 0
	var/generation
	var/expected_stance
	var/expected_behaviour
	var/mob/living/expected_combat_target
	var/atom/expected_path_target
	var/atom/expected_following
	var/cancelled = FALSE
	// One executing walker, one bound transaction, one terminal signal.
	var/worker_active = FALSE
	var/worker_scheduled = FALSE
	var/datum/npc_subtile_transaction/waiting_transaction
	var/waiting_revision
	var/waiting_started
	var/waiting_period
	var/terminal_ready = FALSE
	var/terminal_failed = FALSE

/// Links transaction T as the step this wandering walk is waiting on. Returns TRUE when bound.
/datum/npc_subtile_wild_walk/proc/bind_transaction(datum/npc_subtile_transaction/T)
	if (!worker_active || waiting_transaction || !valid() || !T || T.intent_owner != src || T.generation != generation)
		return FALSE
	waiting_transaction = T
	waiting_revision = revision
	T.wild_continuation = src
	T.wild_revision = revision
	return TRUE

/// Forgets the transaction this wandering walk was waiting on.
/datum/npc_subtile_wild_walk/proc/detach_transaction()
	var/datum/npc_subtile_transaction/T = waiting_transaction
	waiting_transaction = null
	waiting_revision = null
	terminal_ready = FALSE
	terminal_failed = FALSE
	if (T && T.wild_continuation == src)
		T.wild_continuation = null
		T.wild_revision = null

/// Called when transaction T ends. Resumes the walk if it was waiting on that transaction.
/datum/npc_subtile_wild_walk/proc/transaction_finished(datum/npc_subtile_transaction/T, admitted_revision, had_error)
	if (!T || !T.finished || waiting_transaction != T || waiting_revision != admitted_revision || terminal_ready)
		return
	terminal_ready = TRUE
	terminal_failed = !!had_error
	if (!worker_active)
		resume_transaction()

/// Resumes the wandering walk after its awaited transaction finished.
/datum/npc_subtile_wild_walk/proc/resume_transaction()
	if (worker_active || !terminal_ready || !waiting_transaction || !waiting_transaction.finished)
		return
	var/completed_revision = waiting_revision
	var/failed = terminal_failed
	waiting_transaction = null
	waiting_revision = null
	terminal_ready = FALSE
	terminal_failed = FALSE
	if (failed || !valid())
		finish()
		return
	if (revision == completed_revision)
		due = max(waiting_started + waiting_period, world.time)
	// A replacement command retains its own due/revision; never replay the
	// completed command. Exactly one continuation may be scheduled.
	if (!worker_scheduled)
		worker_scheduled = TRUE
		spawn(0)
			worker_scheduled = FALSE
			perform()

/// Returns TRUE when this walk is still meaningful, ignoring whether the actor is ready to move right now.
/datum/npc_subtile_wild_walk/proc/semantic_valid()
	if (cancelled || !actor || isDeleted(actor) || actor.npc_subtile_wild_walk != src || !actor.npc_subtile_species_enabled || !actor.npc_subtile_enabled || !actor.npc_subtile_intent_valid(src) || actor.move_gen != generation || actor.stance != expected_stance || actor.behaviour != expected_behaviour || actor.target_mob != expected_combat_target || actor.target_obj != expected_path_target || actor.following_mob != expected_following)
		return FALSE
	if (mode == "towards" || mode == "away" || mode == "path")
		var/turf/destination = get_turf(target)
		return target && !isDeleted(target) && destination && actor.z == destination.z
	return mode == "random" || mode == "direction"

/// Returns TRUE when this walk is meaningful and its actor is ready to move.
/datum/npc_subtile_wild_walk/proc/valid()
	return semantic_valid() && actor.npc_subtile_ready()

/// Runs the wandering walk loop for its actor, cleaning up if the loop errors.
/datum/npc_subtile_wild_walk/proc/perform()
	if (worker_active || waiting_transaction)
		return
	worker_active = TRUE
	var/suspended = FALSE
	try
		suspended = perform_loop()
	catch (var/exception/wild_error)
		worker_active = FALSE
		finish()
		throw wild_error
	worker_active = FALSE
	if (suspended)
		if (terminal_ready)
			resume_transaction()
	else
		finish()

/// Ends this walk, deferring it if the actor is only temporarily unable to move, and releases references.
/datum/npc_subtile_wild_walk/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_wild_walk == src)
		if (semantic_valid() && !actor.npc_subtile_ready() && actor.npc_subtile_can_defer() && !actor.npc_subtile_pending_intent)
			actor.npc_subtile_defer_intent("wild", target, mode, distance_limit, interval, direction)
		actor.npc_subtile_stop_wild_walk(FALSE)
	detach_transaction()
	actor = null
	target = null
	expected_combat_target = null
	expected_path_target = null
	expected_following = null

/// Main loop of the wandering walk. Takes timed steps while valid. Returns TRUE when suspended waiting on a step.
/datum/npc_subtile_wild_walk/proc/perform_loop()
	while (valid())
		// Half a tick early counts as due: started + period is a float tick sum.
		if (world.time + world.tick_lag / 2 < due || actor.npc_subtile_transaction || world.time < actor.npc_subtile_until)
			sleep(world.tick_lag)
			continue
		var/current_revision = revision
		if (actor.npc_subtile_offset_owned && (actor.step_x || actor.step_y))
			idle_window_end = 0
			var/list/before = actor.npc_subtile_snapshot()
			actor.npc_subtile_settle_axis(src, interval)
			if (valid() && revision == current_revision && human_subtile_same(before, actor.npc_subtile_snapshot()))
				actor.npc_subtile_defer_intent("wild", target, mode, distance_limit, interval, direction, TRUE)
				break
			continue
		var/period = actor.npc_subtile_wild_period(mode, interval)
		if (!idle_window_end && mode == "towards" && period > interval && get_turf(actor) == get_turf(target))
			idle_window_end = due + interval
		if (idle_window_end)
			// Expire before observing a boundary-time target change. A delayed
			// worker skips elapsed slots without allowing a burst of moves.
			if (world.time + world.tick_lag / 2 >= idle_window_end)
				idle_window_end = 0
				due += max(1, floor((world.time - due) / period) + 1) * period
				sleep(world.tick_lag)
				continue
			if (get_turf(actor) == get_turf(target))
				sleep(world.tick_lag)
				continue
			// Target moved inside this existing slot. Keep the original
			// transit interval and the single transaction/owner checks.
			idle_window_end = 0
		var/started = world.time
		var/turf/next
		switch (mode)
			if ("random")
				next = get_step_rand(actor)
			if ("towards")
				next = get_step_towards(actor, target)
			if ("away")
				next = get_step_away(actor, target, distance_limit)
			if ("path")
				next = get_step_to(actor, target, distance_limit)
			if ("direction")
				next = get_step(actor, direction)
		if (next && valid())
			waiting_started = started
			waiting_period = period
			var/list/receipt = list("wild_continuation" = TRUE)
			actor.ai_step(next, interval, TRUE, receipt, src)
			if (receipt["wild_bound"])
				return TRUE
		if (valid() && revision == current_revision)
			due = max(started + period, world.time)

/datum/npc_subtile_recovery
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/generation
	var/expected_stance
	var/mob/living/expected_combat_target
	var/atom/expected_path_target
	var/atom/expected_following

/// Returns TRUE when this recovery is still the actor's active recovery and the actor can use sub-tile movement.
/datum/npc_subtile_recovery/proc/valid()
	return actor && !isDeleted(actor) && actor.npc_subtile_recovery == src && actor.npc_subtile_recovery_enabled && actor.npc_subtile_enabled && actor.npc_subtile_ready() && actor.npc_subtile_intent_valid(src) && actor.move_gen == generation && actor.stance == expected_stance && actor.target_mob == expected_combat_target && actor.target_obj == expected_path_target && actor.following_mob == expected_following

/// Runs the recovery loop that realigns the actor to the tile grid.
/datum/npc_subtile_recovery/proc/perform()
	try
		while (valid() && actor.npc_subtile_offset_owned && (actor.step_x || actor.step_y))
			actor.npc_subtile_prune_pending()
			var/list/before = actor.npc_subtile_snapshot()
			actor.npc_subtile_settle_axis(src, actor.move_to_delay)
			// One blocked attempt tries both alignment directions; relinquish so
			// the next Life tick may retry without suppressing unrelated AI.
			if (valid() && human_subtile_same(before, actor.npc_subtile_snapshot()))
				break
	catch (var/exception/npc_recovery_error)
		finish()
		throw npc_recovery_error
	finish()

/// Ends this recovery and cleans up the actor's pending state for its generation.
/datum/npc_subtile_recovery/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_recovery == src)
		// Keep a still-valid command across temporary physical ineligibility.
		// An old recovery may retire after a new generation accepted a command;
		// only revoke pending work belonging to this recovery's generation.
		if (actor.move_gen == generation && actor.npc_subtile_intent_valid(src))
			actor.npc_subtile_prune_pending()
		else if (actor.npc_subtile_pending_intent && actor.npc_subtile_pending_intent.generation == generation)
			actor.npc_subtile_pending_intent = null
		actor.npc_subtile_recovery = null
		if (actor.move_gen == generation)
			actor.move_gen++
			if (actor.npc_subtile_pending_intent && actor.npc_subtile_pending_intent.generation == generation)
				actor.npc_subtile_pending_intent.generation = actor.move_gen
		actor.npc_subtile_dispatch_pending()
	actor = null
	expected_combat_target = null
	expected_path_target = null
	expected_following = null

// A staged leash-follow owner. The durable following_mob link is never owned
// by this worker. A combat pursuit has precedence over its movement intent.
/// Starts a sub-tile follow of target. Returns TRUE when the follow is running or was deferred.
/mob/living/simple_animal/proc/npc_subtile_start_follow(atom/target)
	if (npc_subtile_can_defer())
		return npc_subtile_defer_intent("follow", target)
	if (!npc_subtile_follow_enabled || !npc_subtile_enabled || !npc_subtile_ready() || npc_subtile_pursuit || npc_subtile_flee || !target || following_mob != target)
		return FALSE
	var/turf/target_turf = get_turf(target)
	if (!target_turf || z != target_turf.z || get_dist(src, target) > 6)
		return FALSE
	npc_subtile_pending_intent = null
	if (npc_subtile_follow && npc_subtile_follow.target == target && npc_subtile_follow.valid())
		return TRUE
	npc_subtile_stop_follow()
	npc_subtile_stop_wild_walk()
	npc_subtile_stop_pet_walk()
	walk(src, 0)
	if (moving)
		moving = FALSE
		target_obj = null
		found_path = list()
	move_gen++
	var/datum/npc_subtile_follow/F = new
	F.actor = src
	F.target = target
	F.generation = move_gen
	F.expected_stance = stance
	F.expected_combat_target = target_mob
	F.expected_path_target = target_obj
	npc_subtile_follow = F
	spawn(0)
		F.perform()
	return TRUE

/// Stops the current sub-tile follow, optionally cancelling a pending one.
/mob/living/simple_animal/proc/npc_subtile_stop_follow(cancel_pending = TRUE)
	if (cancel_pending)
		npc_subtile_cancel_pending("follow")
	var/datum/npc_subtile_follow/F = npc_subtile_follow
	if (!F)
		return
	F.cancelled = TRUE
	npc_subtile_follow = null
	if (move_gen == F.generation)
		npc_subtile_release_generation(F.generation, TRUE)

/datum/npc_subtile_follow
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/atom/target
	var/generation
	var/expected_stance
	var/mob/living/expected_combat_target
	var/atom/expected_path_target
	var/cancelled = FALSE

/// Returns TRUE when this follow is still valid and the target is within 6 tiles on the same level.
/datum/npc_subtile_follow/proc/valid()
	if (cancelled || !actor || isDeleted(actor) || actor.npc_subtile_follow != src || !actor.npc_subtile_follow_enabled || !actor.npc_subtile_enabled || !actor.npc_subtile_ready() || actor.npc_subtile_pursuit || actor.npc_subtile_flee || actor.npc_subtile_pet_walk || actor.move_gen != generation || !target || isDeleted(target) || actor.following_mob != target || actor.stance != expected_stance || actor.target_mob != expected_combat_target || actor.target_obj != expected_path_target)
		return FALSE
	var/turf/destination = get_turf(target)
	return destination && actor.z == destination.z && get_dist(actor, target) <= 6

/// Runs the follow loop for its actor, cleaning up if the loop errors.
/datum/npc_subtile_follow/proc/perform()
	try
		perform_loop()
	catch (var/exception/npc_follow_error)
		finish()
		throw npc_follow_error
	finish()

/// Ends this follow and releases its references.
/datum/npc_subtile_follow/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_follow == src)
		actor.npc_subtile_stop_follow(FALSE)
	actor = null
	target = null

/// Main loop of the follow. Steps toward the target at timed intervals while valid.
/datum/npc_subtile_follow/proc/perform_loop()
	while (valid())
		var/interval = actor.npc_subtile_native_interval(6)
		var/distance = get_dist(actor, target)
		if (distance <= 1 && actor.npc_subtile_offset_owned && (actor.step_x || actor.step_y))
			actor.npc_subtile_settle_axis(src, interval)
			break
		var/started = world.time
		var/deadline = started + interval
		if (distance > 1)
			var/turf/next = get_step_to(actor, target, 1)
			if (next && valid())
				actor.ai_step_wait(next, interval, src)
		if (valid() && world.time < deadline)
			sleep(deadline - world.time)
		else if (valid() && world.time == started)
			sleep(0)

// The scared behavior's timed native walk owns neither the leash nor pursuit.
// The producer still owns its existing 50 ds stop callback.
/// Starts a sub-tile flee from target up to max_distance, stepping every interval. Returns TRUE when running or deferred.
/mob/living/simple_animal/proc/npc_subtile_start_flee(atom/target, max_distance, interval, list/receipt = null, list/flee_ticket = null)
	if (!isnull(flee_ticket) && (!isnum(flee_ticket["expires_at"]) || world.time >= flee_ticket["expires_at"]))
		return FALSE
	if (npc_subtile_can_defer())
		var/datum/npc_subtile_pending_intent/P = npc_subtile_pending_intent
		if (isnull(flee_ticket) && P && P.kind == "flee" && P.target == target && P.distance_limit == max_distance && P.interval == interval && !isnull(P.flee_ticket) && P.flee_ticket == npc_subtile_flee_ticket && isnum(P.flee_ticket["expires_at"]) && P.expires_at == P.flee_ticket["expires_at"] && P.valid())
			if (!isnull(receipt))
				receipt["ticket"] = P.flee_ticket
			return TRUE
		if (isnull(flee_ticket))
			flee_ticket = list("expires_at" = world.time + 50)
		if (!npc_subtile_defer_intent("flee", target, null, max_distance, interval, 0, FALSE, flee_ticket))
			return FALSE
		npc_subtile_flee_ticket = flee_ticket
		if (!isnull(receipt))
			receipt["ticket"] = flee_ticket
		return TRUE
	if (!npc_subtile_flee_enabled || !npc_subtile_enabled || !npc_subtile_ready() || !target || !isnum(max_distance) || max_distance < 0 || !isnum(interval) || interval < world.tick_lag || interval > 100)
		return FALSE
	var/turf/target_turf = get_turf(target)
	if (!target_turf || z != target_turf.z || get_dist(src, target) > max_distance)
		return FALSE
	npc_subtile_pending_intent = null
	if (npc_subtile_flee && npc_subtile_flee.target == target && npc_subtile_flee.max_distance == max_distance && npc_subtile_flee.interval == interval && npc_subtile_flee.valid() && !isnull(npc_subtile_flee.flee_ticket) && npc_subtile_flee_ticket == npc_subtile_flee.flee_ticket && isnum(npc_subtile_flee.flee_ticket["expires_at"]) && world.time < npc_subtile_flee.flee_ticket["expires_at"] && (isnull(flee_ticket) || flee_ticket == npc_subtile_flee.flee_ticket))
		if (!isnull(receipt))
			receipt["ticket"] = npc_subtile_flee.flee_ticket
		return TRUE
	if (isnull(flee_ticket))
		flee_ticket = list("expires_at" = world.time + 50)
	npc_subtile_stop_flee()
	npc_subtile_stop_follow()
	npc_subtile_stop_pursuit()
	npc_subtile_stop_pet_walk()
	npc_subtile_stop_wild_walk()
	walk(src, 0)
	if (moving)
		moving = FALSE
		target_obj = null
		found_path = list()
	move_gen++
	var/datum/npc_subtile_flee/F = new
	F.actor = src
	F.target = target
	F.max_distance = max_distance
	F.interval = interval
	F.flee_ticket = flee_ticket
	F.generation = move_gen
	F.expected_stance = stance
	F.expected_combat_target = target_mob
	F.expected_path_target = target_obj
	F.expected_following = following_mob
	npc_subtile_flee = F
	npc_subtile_flee_ticket = flee_ticket
	if (!isnull(receipt))
		receipt["ticket"] = flee_ticket
	spawn(0)
		F.perform()
	return TRUE

/// Stops the current sub-tile flee, optionally cancelling a pending one.
/mob/living/simple_animal/proc/npc_subtile_stop_flee(cancel_pending = TRUE)
	if (cancel_pending)
		npc_subtile_flee_ticket = null
		npc_subtile_cancel_pending("flee")
	var/datum/npc_subtile_flee/F = npc_subtile_flee
	if (!F)
		return
	if (npc_subtile_flee_ticket == F.flee_ticket)
		npc_subtile_flee_ticket = null
	F.cancelled = TRUE
	npc_subtile_flee = null
	if (move_gen == F.generation)
		npc_subtile_release_generation(F.generation, TRUE)

// Timeout belongs to one accepted command, including a deferred command after
// recovery. It must not stop a later command or a different movement owner.
/// Stops the flee that was started with ticket. Returns TRUE when the ticket matched.
/mob/living/simple_animal/proc/npc_subtile_stop_flee_ticket(list/ticket)
	if (isnull(ticket) || npc_subtile_flee_ticket != ticket)
		return FALSE
	if (npc_subtile_pending_intent && npc_subtile_pending_intent.kind == "flee" && npc_subtile_pending_intent.flee_ticket == ticket)
		npc_subtile_cancel_pending("flee")
	if (npc_subtile_flee && npc_subtile_flee.flee_ticket == ticket)
		npc_subtile_stop_flee(FALSE)
	if (npc_subtile_flee_ticket == ticket)
		npc_subtile_flee_ticket = null
	return TRUE

/datum/npc_subtile_flee
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/atom/target
	var/max_distance
	var/interval
	var/list/flee_ticket
	var/generation
	var/expected_stance
	var/mob/living/expected_combat_target
	var/atom/expected_path_target
	var/atom/expected_following
	var/cancelled = FALSE

/// Returns TRUE when this flee is still valid and the target is within its maximum distance.
/datum/npc_subtile_flee/proc/valid()
	if (cancelled || !actor || isDeleted(actor) || actor.npc_subtile_flee != src || !actor.npc_subtile_flee_enabled || !actor.npc_subtile_enabled || !actor.npc_subtile_ready() || actor.npc_subtile_pursuit || actor.npc_subtile_follow || actor.npc_subtile_pet_walk || actor.move_gen != generation || !target || isDeleted(target) || actor.stance != expected_stance || actor.target_mob != expected_combat_target || actor.target_obj != expected_path_target || actor.following_mob != expected_following)
		return FALSE
	var/turf/destination = get_turf(target)
	return destination && actor.z == destination.z && get_dist(actor, target) <= max_distance

/// Runs the flee loop for its actor, cleaning up if the loop errors.
/datum/npc_subtile_flee/proc/perform()
	try
		perform_loop()
	catch (var/exception/npc_flee_error)
		finish()
		throw npc_flee_error
	finish()

/// Ends this flee and releases its references.
/datum/npc_subtile_flee/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_flee == src)
		actor.npc_subtile_stop_flee(FALSE)
	actor = null
	target = null

/// Main loop of the flee. Steps away from the target at timed intervals while valid.
/datum/npc_subtile_flee/proc/perform_loop()
	while (valid())
		var/started = world.time
		var/deadline = started + interval
		var/turf/next = get_step_away(actor, target, max_distance)
		if (next && valid())
			actor.ai_step_wait(next, interval, src)
		if (valid() && world.time < deadline)
			sleep(deadline - world.time)
		else if (valid() && world.time == started)
			sleep(0)

// Pet-specific continuous walk. The scan and target selection stay in pet AI.
/// Starts a sub-tile pet walk toward or away from target in the given mode. Returns TRUE when running or deferred.
/mob/living/simple_animal/pet/proc/npc_subtile_start_pet_walk(atom/target, mode, distance_limit, interval)
	if (npc_subtile_can_defer())
		return npc_subtile_defer_intent("pet", target, mode, distance_limit, interval)
	if (!npc_subtile_pet_enabled || !npc_subtile_enabled || !npc_subtile_ready() || !target || !(mode in list("towards", "away")) || !isnum(distance_limit) || distance_limit < 0 || !isnum(interval) || interval < world.tick_lag || interval > 100)
		return FALSE
	if ((mode == "towards" && movement_target != target) || (mode == "away" && flee_target != target))
		return FALSE
	var/turf/target_turf = get_turf(target)
	if (!target_turf || z != target_turf.z || (mode == "away" && get_dist(src, target) > distance_limit))
		return FALSE
	npc_subtile_pending_intent = null
	if (npc_subtile_pet_walk && npc_subtile_pet_walk.target == target && npc_subtile_pet_walk.mode == mode && npc_subtile_pet_walk.distance_limit == distance_limit && npc_subtile_pet_walk.interval == interval && npc_subtile_pet_walk.valid())
		return TRUE
	npc_subtile_stop_pet_walk()
	npc_subtile_stop_follow()
	npc_subtile_stop_flee()
	npc_subtile_stop_pursuit()
	npc_subtile_stop_wild_walk()
	walk(src, 0)
	if (moving)
		moving = FALSE
		target_obj = null
		found_path = list()
	move_gen++
	var/datum/npc_subtile_pet_walk/P = new
	P.actor = src
	P.target = target
	P.mode = mode
	P.distance_limit = distance_limit
	P.interval = interval
	P.generation = move_gen
	P.expected_stance = stance
	P.expected_combat_target = target_mob
	P.expected_path_target = target_obj
	P.expected_following = following_mob
	npc_subtile_pet_walk = P
	spawn(0)
		P.perform()
	return TRUE

/// Stops the current sub-tile pet walk, optionally cancelling a pending one.
/mob/living/simple_animal/proc/npc_subtile_stop_pet_walk(cancel_pending = TRUE)
	if (cancel_pending)
		npc_subtile_cancel_pending("pet")
	var/datum/npc_subtile_pet_walk/P = npc_subtile_pet_walk
	if (!P)
		return
	P.cancelled = TRUE
	npc_subtile_pet_walk = null
	if (move_gen == P.generation)
		npc_subtile_release_generation(P.generation, TRUE)

/datum/npc_subtile_pet_walk
	should_save = FALSE
	var/mob/living/simple_animal/pet/actor // holder
	var/atom/target
	var/mode
	var/distance_limit
	var/interval
	var/generation
	var/expected_stance
	var/mob/living/expected_combat_target
	var/atom/expected_path_target
	var/atom/expected_following
	var/cancelled = FALSE

/// Returns TRUE when this pet walk is still valid for its actor and target.
/datum/npc_subtile_pet_walk/proc/valid()
	if (cancelled || !actor || isDeleted(actor) || actor.npc_subtile_pet_walk != src || !actor.npc_subtile_pet_enabled || !actor.npc_subtile_enabled || !actor.npc_subtile_ready() || actor.npc_subtile_pursuit || actor.npc_subtile_follow || actor.npc_subtile_flee || actor.move_gen != generation || !target || isDeleted(target) || actor.stance != expected_stance || actor.target_mob != expected_combat_target || actor.target_obj != expected_path_target || actor.following_mob != expected_following)
		return FALSE
	if ((mode == "towards" && actor.movement_target != target) || (mode == "away" && actor.flee_target != target))
		return FALSE
	var/turf/destination = get_turf(target)
	return destination && actor.z == destination.z && (mode != "away" || get_dist(actor, target) <= distance_limit)

/// Runs the pet walk loop for its actor, cleaning up if the loop errors.
/datum/npc_subtile_pet_walk/proc/perform()
	try
		perform_loop()
	catch (var/exception/npc_pet_walk_error)
		finish()
		throw npc_pet_walk_error
	finish()

/// Ends this pet walk and releases its references.
/datum/npc_subtile_pet_walk/proc/finish()
	if (actor && !isDeleted(actor) && actor.npc_subtile_pet_walk == src)
		actor.npc_subtile_stop_pet_walk(FALSE)
	actor = null
	target = null

/// Main loop of the pet walk. Steps toward or away from the target at timed intervals while valid.
/datum/npc_subtile_pet_walk/proc/perform_loop()
	while (valid())
		if (mode == "towards" && get_dist(actor, target) <= distance_limit && actor.npc_subtile_offset_owned && (actor.step_x || actor.step_y))
			actor.npc_subtile_settle_axis(src, interval)
			break
		var/started = world.time
		var/deadline = started + interval
		var/turf/next
		if (mode == "towards" && get_dist(actor, target) > distance_limit)
			next = get_step_to(actor, target, distance_limit)
		else if (mode == "away")
			next = get_step_away(actor, target, distance_limit)
		if (next && valid())
			actor.ai_step_wait(next, interval, src)
		if (valid() && world.time < deadline)
			sleep(deadline - world.time)
		else if (valid() && world.time == started)
			sleep(0)

/datum/npc_subtile_pulse
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/turf/destination
	var/direction
	var/sx
	var/sy
	var/list/before
	var/armed = TRUE
	var/restoring = FALSE
	var/checked = FALSE
	var/engine_return

// Exists only across a consumed, native large-animal Move. Never saved.
// Cardinal 2px pulses over a 96px footprint cannot enter and leave a tile
// column in the same pulse. Keep diagonals and direction changes unsupported.
/datum/npc_subtile_large_frame
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/datum/npc_subtile_pulse/pulse
	var/datum/npc_subtile_transaction/transaction
	var/list/start
	var/turf/destination
	var/direction
	var/sx
	var/sy
	var/generation
	var/datum/intent_owner
	var/deadline
	var/enabled
	var/bx
	var/by
	var/width
	var/height
	var/facing
	var/atom/path_target
	var/mob/living/combat_target
	var/mob/living/following
	var/stance
	var/active = TRUE
	var/checking = FALSE
	// Native Move can consume a callback exception. Preserve its first fault so
	// the outer DM Move boundary can propagate it after the frame is closed.
	var/faulted = FALSE
	var/exception/fault

/// Returns TRUE when this large-animal frame is active and its actor can still use sub-tile movement.
/datum/npc_subtile_large_frame/proc/valid()
	return active && actor && !isDeleted(actor) && !actor.gc_destroyed && actor.npc_subtile_authority_ready() && !persistence_save_in_progress && actor.npc_subtile_large_exit_enabled && actor.npc_subtile_enabled == enabled && actor.npc_subtile_large_frame == src && actor.npc_subtile_pulse == pulse && actor.npc_subtile_transaction == transaction && transaction && !isDeleted(transaction) && !transaction.gc_destroyed && !transaction.cancelled && !transaction.finished && transaction.actor == actor && transaction.generation == generation && transaction.end_time == deadline && isnum(deadline) && world.time <= deadline + world.tick_lag && transaction.intent_owner == intent_owner && (!intent_owner || (!isDeleted(intent_owner) && !intent_owner.gc_destroyed)) && actor.npc_subtile_intent_valid(intent_owner) && human_subtile_same(start, transaction.expected) && pulse && !isDeleted(pulse) && !pulse.gc_destroyed && !pulse.armed && !pulse.restoring && pulse.actor == actor && pulse.destination == destination && pulse.direction == direction && pulse.sx == sx && pulse.sy == sy && human_subtile_same(start, pulse.before) && actor.move_gen == generation && actor.target_obj == path_target && actor.target_mob == combat_target && actor.following_mob == following && actor.stance == stance && actor.bound_x == bx && actor.bound_y == by && actor.bound_width == width && actor.bound_height == height && actor.dir == facing && human_subtile_same(start, actor.npc_subtile_snapshot())

/// Returns TRUE when obstacle does not block the large animal from leaving its tile. Fails closed on error.
/datum/npc_subtile_large_frame/proc/check_exit(obj/obstacle)
	if (faulted || !valid() || checking)
		return FALSE
	if (!(obstacle.flags & ON_BORDER) || obstacle == actor)
		return TRUE
	// Every real callback checks current policy; recursive entry fails closed.
	checking = TRUE
	var/allowed = FALSE
	try
		allowed = obstacle.CheckExit(actor, destination, direction)
	catch (var/exception/large_exit_error)
		if (!faulted)
			faulted = TRUE
			fault = large_exit_error
		checking = FALSE
		throw large_exit_error
	checking = FALSE
	if (!allowed || !obstacle || isDeleted(obstacle) || obstacle.gc_destroyed || !valid())
		return FALSE
	return TRUE

/// Starts a large-animal exit frame for pulse P and returns it, or null when the pulse is not eligible.
/mob/living/simple_animal/proc/npc_subtile_begin_large_frame(datum/npc_subtile_pulse/P)
	if (!npc_subtile_large_exit_enabled || npc_subtile_large_frame || !P || P.armed || P.restoring || P.actor != src || P != npc_subtile_pulse || !npc_subtile_transaction || client || !isturf(loc) || world.icon_size != 32 || !(P.direction in list(NORTH, SOUTH, EAST, WEST)) || dir != P.direction || bound_y != 0 || !(bound_x in list(0, wide_bound_left)) || bound_width != 96 || bound_height != 96 || !(istype(src, /mob/living/simple_animal/hostile/mammoth) || istype(src, /mob/living/simple_animal/hostile/dinosaur/trex)) || !human_subtile_same(P.before, npc_subtile_snapshot()))
		return null
	if (!P.destination || P.destination.z != z || !isnum(P.sx) || !isnum(P.sy) || P.sx != round(P.sx) || P.sy != round(P.sy) || P.sx < 0 || P.sx >= 32 || P.sy < 0 || P.sy >= 32)
		return null
	var/dx = (P.destination.x - x) * 32 + P.sx - step_x
	var/dy = (P.destination.y - y) * 32 + P.sy - step_y
	if ((P.direction == EAST && !(dx > 0 && dx <= 2 && !dy)) || (P.direction == WEST && !(dx < 0 && dx >= -2 && !dy)) || (P.direction == NORTH && !(dy > 0 && dy <= 2 && !dx)) || (P.direction == SOUTH && !(dy < 0 && dy >= -2 && !dx)))
		return null
	var/datum/npc_subtile_large_frame/F = new
	F.actor = src; F.pulse = P; F.transaction = npc_subtile_transaction
	F.start = P.before.Copy(); F.destination = P.destination; F.direction = P.direction
	F.sx = P.sx; F.sy = P.sy; F.generation = move_gen
	F.intent_owner = npc_subtile_transaction.intent_owner; F.deadline = npc_subtile_transaction.end_time
	F.enabled = npc_subtile_enabled
	F.bx = bound_x; F.by = bound_y; F.width = bound_width; F.height = bound_height; F.facing = dir
	F.path_target = target_obj; F.combat_target = target_mob; F.following = following_mob; F.stance = stance
	npc_subtile_large_frame = F
	if (!F.valid())
		F.close()
		return null
	return F

/// Deactivates this frame and detaches it from its actor.
/datum/npc_subtile_large_frame/proc/retire()
	active = FALSE
	if (actor && !isDeleted(actor) && actor.npc_subtile_large_frame == src)
		actor.npc_subtile_large_frame = null
	actor = null
	pulse = null
	transaction = null
	intent_owner = null
	start = null
	destination = null
	path_target = null
	combat_target = null
	following = null
	fault = null
	checking = FALSE

/// Retires this frame and deletes it.
/datum/npc_subtile_large_frame/proc/close()
	retire()
	if (!isDeleted(src))
		qdel(src)

/datum/npc_subtile_transaction
	should_save = FALSE
	var/mob/living/simple_animal/actor // holder
	var/datum/intent_owner
	var/direction
	var/start_time
	var/end_time
	var/list/expected
	var/generation
	var/atom/target
	var/mob/living/combat_target
	var/mob/living/following
	var/stance
	var/remaining_x
	var/remaining_y
	var/pulse_px = 2
	var/distance = 0
	var/cancelled = FALSE
	var/completed = FALSE
	var/attempted = FALSE
	var/failed_pulse = FALSE
	var/finished = FALSE
	var/arrived = FALSE
	var/datum/npc_subtile_wild_walk/wild_continuation
	var/wild_revision

/// Waits until this transaction finishes. Returns TRUE when the animal arrived.
/datum/npc_subtile_transaction/proc/wait_for_completion()
	while (!finished)
		sleep(world.tick_lag)
	return arrived

/// Returns TRUE when this transaction is still the actor's current valid one.
/datum/npc_subtile_transaction/proc/valid()
	return !cancelled && actor && !isDeleted(actor) && actor.npc_subtile_transaction == src && actor.npc_subtile_enabled && actor.npc_subtile_ready() && actor.npc_subtile_intent_valid(intent_owner) && !persistence_save_in_progress && world.time <= end_time + world.tick_lag && actor.move_gen == generation && actor.target_obj == target && actor.target_mob == combat_target && actor.following_mob == following && actor.stance == stance && actor.npc_subtile_at(expected)

/// Takes the next movement pulse of this transaction. Returns TRUE when a pulse was made.
/datum/npc_subtile_transaction/proc/advance()
	if (actor && !isDeleted(actor) && actor.npc_subtile_pending_intent)
		actor.npc_subtile_prune_pending_fast()
	if (!valid() || (!remaining_x && !remaining_y))
		return FALSE
	var/dx = (direction & EAST) ? min(pulse_px, remaining_x) : (direction & WEST) ? -min(pulse_px, remaining_x) : 0
	var/dy = (direction & NORTH) ? min(pulse_px, remaining_y) : (direction & SOUTH) ? -min(pulse_px, remaining_y) : 0
	var/sx = actor.step_x + dx
	var/sy = actor.step_y + dy
	var/tx = actor.x
	var/ty = actor.y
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
		return FALSE
	var/list/fronts = list(direction)
	if (direction & (direction - 1))
		fronts += direction & (NORTH | SOUTH)
		fronts += direction & (EAST | WEST)
	for (var/front_direction in fronts)
		var/turf/front = get_step(actor, front_direction)
		if (map && front && map.check_caribbean_block(actor, front))
			return FALSE
	for (var/obj/structure/noose/N in actor.loc) // any storey: a noose knows who hangs from it
		if (N.hanging == actor)
			return FALSE
	var/datum/npc_subtile_pulse/P = new
	P.actor = actor
	P.destination = destination
	P.direction = direction
	P.sx = sx
	P.sy = sy
	P.before = expected
	P.checked = TRUE
	actor.npc_subtile_pulse = P
	attempted = TRUE
	actor.Move(destination, direction)
	if (!actor || isDeleted(actor) || actor.npc_subtile_transaction != src)
		return FALSE
	actor.npc_subtile_pulse = null
	var/list/after = actor.npc_subtile_snapshot()
	if (after["z"] != expected["z"])
		cancelled = TRUE
		return FALSE
	var/actual_x = (after["x"] - expected["x"]) * 32 + after["sx"] - expected["sx"]
	var/actual_y = (after["y"] - expected["y"]) * 32 + after["sy"] - expected["sy"]
	// External relocation must never become a new pulse anchor or owned offset.
	if (abs(actual_x) > abs(dx) || abs(actual_y) > abs(dy) || actual_x * dx < 0 || actual_y * dy < 0)
		cancelled = TRUE
		return FALSE
	expected = after
	if (actual_x || actual_y)
		distance += abs(actual_x) + abs(actual_y)
		actor.npc_subtile_offset_owned = TRUE
		actor.npc_smooth_pulse(actual_x, actual_y, (end_time - start_time) * pulse_px / 32)
	remaining_x -= min(remaining_x, abs(actual_x))
	remaining_y -= min(remaining_y, abs(actual_y))
	if (P.armed || actual_x != dx || actual_y != dy)
		failed_pulse = TRUE
		return FALSE
	return TRUE

/// Runs the remaining pulses of this transaction after the first, if continue_pulses is set.
/datum/npc_subtile_transaction/proc/perform_rest(continue_pulses)
	try
		var/pulses = 32 / pulse_px
		for (var/i = 2, i <= pulses, i++)
			if (!continue_pulses || (!remaining_x && !remaining_y))
				break
			var/due = start_time + (i - 1) * (end_time - start_time) / pulses
			// Within half a tick counts as due: float tick sums must not add a tick.
			if (due > world.time + world.tick_lag / 2)
				sleep(due - world.time)
			if (!advance())
				break
		// Keep the original admission cadence, and let the last native glide end.
		if (valid() && end_time > world.time + world.tick_lag / 2)
			sleep(end_time - world.time)
	catch (var/exception/npc_worker_error)
		finish(npc_worker_error)
		throw npc_worker_error
	finish()

/// Finishes this transaction, records whether the actor arrived, and cleans up. Optionally reports worker_error.
/datum/npc_subtile_transaction/proc/finish(var/exception/worker_error = null)
	if (finished)
		return
	var/reached = !failed_pulse && !remaining_x && !remaining_y && valid()
	var/exception/finish_error = worker_error
	try
		if (!completed && actor && !isDeleted(actor) && actor.npc_subtile_transaction == src)
			completed = TRUE
			actor.npc_subtile_pulse = null
			actor.npc_subtile_transaction = null
			actor.npc_subtile_release_glide()
			// Preserve one legacy living hook set even for a blocked native attempt.
			if (attempted)
				actor.living_movement_completed()
	catch (var/exception/npc_finish_error)
		if (!finish_error)
			finish_error = npc_finish_error
	if (reached && !finish_error && actor && !isDeleted(actor) && !actor.npc_subtile_transaction && actor.npc_subtile_enabled && actor.npc_subtile_ready() && actor.npc_subtile_intent_valid(intent_owner) && !persistence_save_in_progress && actor.move_gen == generation && actor.target_obj == target && actor.target_mob == combat_target && actor.following_mob == following && actor.stance == stance && actor.npc_subtile_at(expected))
		arrived = TRUE
	actor = null
	target = null
	combat_target = null
	following = null
	finished = TRUE
	var/datum/npc_subtile_wild_walk/W = wild_continuation
	var/completed_revision = wild_revision
	wild_continuation = null
	wild_revision = null
	intent_owner = null
	if (W)
		W.transaction_finished(src, completed_revision, finish_error)
	if (finish_error)
		throw finish_error

/// Consumes the armed pulse for a move to destination in direction. Returns the pulse, or null when it does not match.
/mob/living/simple_animal/proc/npc_subtile_take_pulse(turf/destination, direction)
	var/datum/npc_subtile_pulse/P = npc_subtile_pulse
	if (!P || !P.armed || P.actor != src || P.destination != destination || P.direction != direction || !npc_subtile_at(P.before))
		return null
	// advance() validated the transaction just before this same native Move.
	if (!P.restoring && (!npc_subtile_transaction || (!P.checked && !npc_subtile_transaction.valid())))
		return null
	P.armed = FALSE
	return P

// A paid leash or command-follow is a durable relationship. It is saved as a
// lazy reference (following_ref, core/core/datums/lazy_ref.dm); following_mob is the
// live pointer that reference binds after a load, wherever the followed one is.
/mob/living/simple_animal/persistence_runtime_var(key)
	// Targets, path caches and their control state belong to this AI run.
	if (key == "following_mob")
		return TRUE
	if (key in list("target_obj", "target_mob", "pathfind_target", "found_path", "moving", "last_pathfound", "move_gen", "stance", "stance_step", "provoked_by", "distracted_by", "distracted_until", "feeding_on", "chase_target", "chase_last_turf", "chase_tiles", "chase_given_up_on", "chase_given_up_until"))
		return TRUE
	// Free movement switched on near players is not a saved opt-in.
	if ((key == "npc_subtile_enabled" || key == "npc_subtile_species_enabled") && npc_subtile_auto_owned)
		return TRUE
	if (key == "glide_size" && (npc_subtile_glide_owned || npc_subtile_import_owned || npc_subtile_position))
		return TRUE
	if (key == "npc_subtile_large_exit_enabled" || key == "npc_subtile_large_frame")
		return TRUE
	if ((key == "step_x" || key == "step_y") && (npc_subtile_import_owned || npc_subtile_position || npc_subtile_offset_owned))
		return TRUE
	return (key in list("npc_subtile_enabled", "npc_subtile_transaction", "npc_subtile_pulse", "npc_subtile_offset_owned", "npc_subtile_import_owned", "npc_subtile_until", "npc_subtile_glide_owned", "npc_subtile_previous_glide", "npc_subtile_applied_glide", "npc_subtile_pursuit_enabled", "npc_subtile_pursuit", "npc_subtile_follow_enabled", "npc_subtile_follow", "npc_subtile_flee_enabled", "npc_subtile_flee", "npc_subtile_flee_ticket", "npc_subtile_species_enabled", "npc_subtile_pet_enabled", "npc_subtile_pet_walk", "npc_subtile_recovery_enabled", "npc_subtile_recovery", "npc_subtile_pending_intent", "npc_subtile_wild_walk", "npc_subtile_auto_owned", "npc_subtile_watch_checked", "npc_subtile_watch_cached")) || ..()

/// Reads the saved sub-tile position state from savefile F when importing this animal.
/mob/living/simple_animal/proc/npc_subtile_prepare_import(savefile/F)
	npc_subtile_import_owned = ("npc_subtile_position" in F.dir)
	if (!npc_subtile_import_owned)
		npc_subtile_position = null
		npc_subtile_offset_owned = FALSE

/mob/living/simple_animal/before_save()
	. = ..()
	if (npc_subtile_pulse)
		throw EXCEPTION("Cannot snapshot an in-flight NPC pulse")
	if (npc_subtile_transaction)
		npc_subtile_transaction.cancelled = TRUE
	if (npc_subtile_offset_owned && (step_x || step_y))
		// A pulled, pulling, buckled or ridden animal saves tile-only (its rider
		// saves tile-only too), never failing the save.
		if (!npc_subtile_shape() || pulling || pulledby || buckled || rider)
			npc_subtile_position = null
		else
			npc_subtile_position = npc_subtile_snapshot()
	else
		npc_subtile_position = null

/// Resets this animal to tile-aligned position and clears its saved sub-tile state.
/mob/living/simple_animal/proc/npc_subtile_restore_aligned()
	step_x = 0
	step_y = 0
	npc_subtile_position = null
	npc_subtile_import_owned = FALSE
	npc_subtile_offset_owned = FALSE
	living_movement_completed()

var/global/npc_subtile_malformed_restores = 0

/// Counts and logs a malformed saved sub-tile position S. Only the first few are logged in detail.
/mob/living/simple_animal/proc/npc_subtile_log_malformed(list/S)
	npc_subtile_malformed_restores++
	// The first few name the animal and what was saved; later ones only count.
	if (npc_subtile_malformed_restores > 5)
		return
	var/saved = islist(S) ? json_encode(S) : (isnull(S) ? "null" : "[S]")
	var/where = isturf(loc) ? "[x],[y],[z] step [step_x],[step_y]" : "inside [loc ? loc.type : "nothing"]"
	var/report = "Restored [type] aligned on its tile: saved sub-tile position [saved] does not fit [where] (#[npc_subtile_malformed_restores])."
	world.log << report
	log_debug(report)

/mob/living/simple_animal/after_load()
	. = ..()
	if (following_ref)
		following_ref.bind(src, "following_mob")
	if (!npc_subtile_import_owned)
		return
	var/list/S = npc_subtile_position
	if (!human_subtile_same(S, S) || !npc_subtile_shape() || pulling || pulledby || buckled || x != S["x"] || y != S["y"] || z != S["z"] || S["sx"] < 0 || S["sx"] >= 32 || S["sy"] < 0 || S["sy"] >= 32)
		// A saved offset that does not match where the animal loaded (another
		// level number, a non-turf holder, a damaged list) is only a few pixels
		// of position: restore on the tile, aligned, and keep loading the world.
		npc_subtile_log_malformed(S)
		npc_subtile_restore_aligned()
		return .
	// Bodies may share tiles and overlap now, so a blocked offset never fails
	// the load: the animal restores on its saved tile, aligned, like a human.
	for (var/tx = x, tx <= x + (S["sx"] > 0), tx++)
		for (var/ty = y, ty <= y + (S["sy"] > 0), ty++)
			var/turf/T = locate(tx, ty, z)
			if (!T || T.density || T.vehicle_transforming)
				npc_subtile_restore_aligned()
				return .
			for (var/atom/movable/A in storey_contents(T, src))
				if (A != src && !ismob(A) && !A.CanPass(src, T, 1.5, FALSE))
					npc_subtile_restore_aligned()
					return .
	var/datum/npc_subtile_pulse/P = new
	P.actor = src
	P.destination = loc
	P.direction = dir
	P.sx = S["sx"]
	P.sy = S["sy"]
	P.before = npc_subtile_snapshot()
	P.restoring = TRUE
	npc_subtile_pulse = P
	try
		Move(loc, dir)
	catch (var/exception/npc_restore_error)
		npc_subtile_pulse = null
		throw npc_restore_error
	npc_subtile_pulse = null
	if (P.armed || !human_subtile_same(S, npc_subtile_snapshot()))
		// Native collision refused the offset (another body overlaps it).
		npc_subtile_restore_aligned()
		return .
	npc_subtile_offset_owned = TRUE
	npc_subtile_import_owned = FALSE
	// Automatic admission is runtime-only and needs an aligned tile, so a restored
	// offset would leave wildlife unable to move again (#4207). It already owns
	// that offset, so restore the automatic admission with it.
	if (npc_subtile_auto && !npc_subtile_enabled && !client)
		npc_subtile_take_auto_admission()
	living_movement_completed()

// A pulled animal owns the pixel offset the pulling rope gave it.
/mob/living/simple_animal/pulled_offset_claim()
	npc_subtile_offset_owned = !!(step_x || step_y)
