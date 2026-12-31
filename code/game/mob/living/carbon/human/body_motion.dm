// Whole-body motion. Character sprites stay static: a short animate() on the
// body's transform tilts, shifts and settles the whole character, and every
// clothing, hair and held-item overlay moves with it at no extra cost.
//
// Channel ownership: this file only animates `transform`, as the posture
// transform (posture_transform(): size scale plus the lying turn) times a
// motion matrix, and every motion ends back on the posture transform.
// pixel_x/pixel_y (attack lunge, grabs, tree climbing) and pixel_w/pixel_z
// (free movement glide) stay with their owners. Motions run as parallel
// animations so they never interrupt a lunge or a glide, and a running motion
// is never cut by a direct transform write (see update_posture_transform()).
//
// A push, a kick or a lean goes a way on the map, which is another way on the
// screen of a player whose map is turned. Their picture of the moving limbs hangs
// on this body (dance_views.dm), so it moves with it and is given the difference
// (lean() in dance_views.dm).
//
// Amplitudes and timings are Fable's art direction: translate first, rotate
// only 5 degrees or more, pivot at the feet, fast out and slow back.

/mob/living/human
	// world.time the running motion ends; transform belongs to it until then.
	var/tmp/body_motion_until = 0
	var/tmp/body_motion_priority = 0
	var/tmp/body_motion_started = -100
	// Counts motion claims, so a caller can tell whether its motion still runs.
	var/tmp/body_motion_serial = 0
	// The posture transform the running motion returns to.
	var/tmp/matrix/body_motion_rest = null
	// Whether the last drawn posture was turned (lying or prone); null = never drawn.
	var/tmp/body_motion_drawn_turned = null
	// No swim stroke before this world.time (one per 12 ds at most).
	var/tmp/body_motion_stroke_next = 0

// Whether anybody can see this body move, kept for a moment.
/mob/living
	var/tmp/body_motion_watch_checked = -100
	var/tmp/body_motion_watch_cached = FALSE
	var/tmp/limbs_seen_checked = -100
	var/tmp/limbs_seen_cached = FALSE

/// Returns the configured body motion level.
/proc/body_motion_level()
	return config ? config.body_motion : BODY_MOTION_FULL

// Whether a player can see this body: its own player, or one within range on
// this level, cached for 2 seconds. Unwatched bodies snap instead of animating.
/// Returns TRUE when a player is close enough to see this body move, so animation is worth playing. Cached briefly.
/mob/living/proc/body_motion_watched()
	if (client)
		return TRUE
	if (world.time < body_motion_watch_checked + 20)
		return body_motion_watch_cached
	body_motion_watch_checked = world.time
	body_motion_watch_cached = FALSE
	var/turf/here = get_turf(src)
	if (here)
		for (var/client/C as anything in clients)
			// Through their own eyes, or a camera's.
			var/turf/there = get_turf(C.mob)
			if (there && there.z == here.z && get_dist(here, there) <= BODY_MOTION_WATCH_RANGE)
				body_motion_watch_cached = TRUE
				return TRUE
			if (C.eye && C.eye != C.mob)
				there = get_turf(C.eye)
				if (there && there.z == here.z && get_dist(here, there) <= BODY_MOTION_WATCH_RANGE)
					body_motion_watch_cached = TRUE
					return TRUE
		if (discord_watcher_near(here))
			body_motion_watch_cached = TRUE
	return body_motion_watch_cached

/// Returns TRUE when a player near enough can see this body: nothing hides them on that player's screen, neither walls nor the floor of another storey.
/mob/living/proc/limbs_seen()
	if (client)
		return TRUE
	if (world.time < limbs_seen_checked + 10)
		return limbs_seen_cached
	limbs_seen_checked = world.time
	limbs_seen_cached = FALSE
	if (!body_motion_watched())
		return FALSE
	var/turf/here = get_turf(src)
	if (!here)
		return FALSE
	for (var/client/C as anything in clients)
		var/mob/M = C.mob
		if (!M || M.see_invisible < invisibility || (C.los_presenter && C.los_presenter.images[src]))
			continue
		var/turf/there = get_turf(M)
		if (there && there.z == here.z && get_dist(here, there) <= BODY_MOTION_WATCH_RANGE)
			limbs_seen_cached = TRUE
			return TRUE
		if (C.eye && C.eye != M)
			there = get_turf(C.eye)
			if (there && there.z == here.z && get_dist(here, there) <= BODY_MOTION_WATCH_RANGE)
				limbs_seen_cached = TRUE
				return TRUE
	limbs_seen_cached = discord_watcher_near(here)
	return limbs_seen_cached

/// Returns TRUE when somebody followed on the page inside Discord, who has no client, is near enough to see a body here.
/proc/discord_watcher_near(turf/here)
	if (!here || !agent_control || world.time >= agent_control.discord_watched_until)
		return FALSE
	for (var/mob/M in discord_watched_bodies())
		var/turf/there = get_turf(M)
		if (there && there.z == here.z && get_dist(here, there) <= BODY_MOTION_WATCH_RANGE)
			return TRUE
	return FALSE

/// Returns TRUE when this human is lying or prone and drawn rotated rather than with a prone icon.
/mob/living/human/proc/body_motion_turned()
	return (lying || prone) && !species.prone_icon

// Whether a motion of this priority and minimum level may start now.
/// Returns TRUE when a body motion of this priority may start now, given the level, visibility and timing limits.
/mob/living/human/proc/body_motion_can_play(priority, min_level = BODY_MOTION_REDUCED)
	if (body_motion_level() < min_level || QDELETED(src) || !isturf(loc))
		return FALSE
	if (!body_motion_watched())
		return FALSE
	if (world.time < body_motion_until && priority < body_motion_priority)
		return FALSE
	// At most one motion start per BODY_MOTION_MIN_GAP; posture changes always
	// play, and a higher priority motion cuts in (a hit during a sneaking step).
	if (priority < BODY_MOTION_PRIORITY_POSTURE && priority <= body_motion_priority && world.time < body_motion_started + BODY_MOTION_MIN_GAP)
		return FALSE
	return TRUE

/// Marks a body motion as running with the given priority and duration, remembering the rest transform.
/mob/living/human/proc/body_motion_claim(priority, duration, matrix/rest)
	if (body_motion_posture_kind)
		body_motion_posture_kind = 0
		body_motion_posture_from = null
		body_motion_posture_to = null
	body_motion_priority = priority
	body_motion_started = world.time
	body_motion_serial++
	body_motion_until = world.time + duration
	body_motion_rest = rest
	if (dance_rig)
		dance_rig.lean_end()

/// Returns TRUE when two transform matrices are identical.
/proc/body_motion_matrix_same(matrix/A, matrix/B)
	if (!A || !B)
		return FALSE
	return A.a == B.a && A.b == B.b && A.c == B.c && A.d == B.d && A.e == B.e && A.f == B.f

// A motion key: the rest transform, then a rotation pivoting at the feet, then
// a shift in screen pixels. Feet sit 16px below the centre at every size.
/// Returns a transform based on rest, offset by dx and dy, turned by degrees and squashed vertically.
/proc/body_motion_matrix(matrix/rest, dx = 0, dy = 0, degrees = 0, squash_y = 1)
	var/matrix/M = matrix(rest)
	if (degrees || squash_y != 1)
		M.Translate(0, 16)
		if (squash_y != 1)
			M.Scale(1, squash_y)
		if (degrees)
			M.Turn(degrees)
		M.Translate(0, -16)
	if (dx || dy)
		M.Translate(dx, dy)
	return M

/// Returns TRUE when this human is lying down on purpose: resting, asleep or buckled.
/mob/living/human/proc/body_motion_lying_by_choice()
	return resting || sleeping > 0 || buckled

// Eased fall or stand-up in place of the old instant turn. Both pass through
// a 45 degree lean pivoting at the feet, so the body topples over and rises
// from its feet instead of spinning about its middle. Fall: 4 ds, ease-in,
// 1px settle. Stand-up: 6 ds, ease-out.
/// Plays the animation for changing posture, such as lying down or getting up, ending at rest.
// A body struck down in melee was redrawn again in the same tick (a second
// update_icons, a hit), and Dream Seeker added the fall to the already lying
// transform: it turned head down, then snapped back to lying (Sekigahara trace,
// 2026-12-22; a body shot dead had no second redraw and fell cleanly). The claim
// is made at once; the animation starts at the end of the tick (/world/Tick),
// after every other change to the body that tick.
/mob/living/human/proc/body_motion_posture_change(matrix/rest, turned)
	limb_posture_changed(turned) // arms and legs (limb_gaits.dm)
	var/choice = turned && body_motion_lying_by_choice()
	var/falls = turned && fall // their own way down (death_falls.dm)
	body_motion_claim(BODY_MOTION_PRIORITY_POSTURE, falls ? fall.time() : ((turned && !choice) ? 4 : 6), rest)
	body_motion_posture_from = matrix(transform)
	body_motion_posture_to = rest
	body_motion_posture_kind = falls ? 4 : (turned ? (choice ? 2 : 1) : 3)
	LAZYINITLIST(human_tile_slides_pending)
	human_tile_slides_pending[src] = TRUE

/// Plays the posture change queued this tick (body_motion_posture_change), from from to rest.
/mob/living/human/proc/body_motion_posture_draw(matrix/from, matrix/rest, kind)
	if (!from || !rest)
		return
	// Dream Seeker keeps a finished animation (a step slide, a lunge, a recoil)
	// on the body for a while, and a PARALLEL fall started over it added the
	// lying turn twice from its second leg on: head down, then a snap to lying
	// (video thread side-by-side test, 2026-12-22: wrong every time, 63 of 63
	// clean with this). With a step slide still running the fall was already
	// clean, and ending it would cut the slide.
	if (!isnum(human_tile_slide_start) || slide_elapsed(human_tile_slide_start, human_tile_slide_start_tod) >= human_tile_slide_time)
		animate(src, flags = ANIMATION_END_NOW)
	if (kind == 4 && fall)
		fall_draw() // death_falls.dm
	else
		body_motion_topple(src, from, rest, kind == 4 ? 1 : kind)

/// Draws A falling over or getting up from the transform from to rest: kind 1 falls, 2 lies down on purpose, 3 gets up.
/proc/body_motion_topple(atom/movable/A, matrix/from, matrix/rest, kind)
	if (kind == 2)
		// Lying down on purpose (resting, sleeping, a bed) lowers the body
		// slowly through the same lean instead of toppling: 6 ds, no bump.
		var/lean = rest.b >= 0 ? 45 : -45
		animate(A, transform = body_motion_matrix(from, 0, 0, lean), time = 3, easing = SINE_EASING, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		animate(transform = rest, time = 3, easing = SINE_EASING | EASE_OUT)
	else if (kind == 1)
		var/lean = rest.b >= 0 ? 45 : -45 // the side the lying turn goes
		animate(A, transform = body_motion_matrix(from, 0, 0, lean), time = 2, easing = QUAD_EASING | EASE_IN, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		animate(transform = body_motion_matrix(rest, 0, -1), time = 1)
		animate(transform = rest, time = 1)
	else
		var/lean = from.b >= 0 ? 45 : -45
		animate(A, transform = body_motion_matrix(rest, 0, 0, lean), time = 3, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		animate(transform = rest, time = 3, easing = SINE_EASING | EASE_OUT)

// Hit recoil: 3px away from the attacker with an 8 degree roll away, back over
// 3 ds. A body lying down only shifts.
/// Plays a recoil animation when attacker hits this human. Returns TRUE when it played.
/mob/living/human/proc/body_motion_recoil(atom/attacker, delay = 0)
	if (!attacker || attacker == src || stat == DEAD)
		return FALSE
	if (!body_motion_can_play(BODY_MOTION_PRIORITY_COMBAT))
		return FALSE
	var/direction = get_dir(attacker, src)
	if (!direction)
		return FALSE
	var/matrix/rest = posture_transform()
	limb_struck(attacker) // head and arms (limb_fight.dm)
	var/matrix/away = body_motion_away(rest, direction)
	body_motion_claim(BODY_MOTION_PRIORITY_COMBAT, 3 + delay, rest)
	if (dance_rig)
		if (length(dance_rig.views) || length(dance_rig.betweens))
			var/list/leans = list()
			for (var/by in list(90, 180, 270))
				var/matrix/over = body_motion_away(rest, turn(direction, by)) * ~away
				leans["[by]"] = list(list(over, 1, LINEAR_EASING), list(matrix(), 2, SINE_EASING | EASE_IN))
			dance_rig.lean_views(leans, delay)
		else if (dance_rig.direct_vis)
			dance_rig.to_direct(FALSE)
	if (delay)
		// A blunt swing lands on its drop, after the wind-up.
		animate(src, transform = rest, time = delay, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
		animate(transform = away, time = 1, easing = LINEAR_EASING)
	else
		animate(src, transform = away, time = 1, easing = LINEAR_EASING, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
	animate(transform = rest, time = 2, easing = SINE_EASING | EASE_IN)
	return TRUE

/// Returns the transform of this body knocked in a direction by a hit.
/mob/living/human/proc/body_motion_away(matrix/rest, direction)
	var/dx = (direction & EAST) ? 1 : ((direction & WEST) ? -1 : 0)
	var/dy = (direction & NORTH) ? 1 : ((direction & SOUTH) ? -1 : 0)
	if (body_motion_turned())
		return body_motion_matrix(rest, dx * 2, dy * 2)
	// Positive turns are clockwise: pushed east, the head leans east.
	return body_motion_matrix(rest, dx * 3, dy * 3, dx * 8)

/// Returns the transform of one key of body_motion_play(). With a way its shift and lean go that way, or nowhere for 0.
/proc/body_motion_key(matrix/rest, list/key, way = null)
	if (isnull(way))
		return body_motion_matrix(rest, key[1], key[2], key[3], key[4])
	var/list/f = body_motion_forward(way)
	return body_motion_matrix(rest, key[1] * f[1], key[1] * f[2] + key[2], key[3] * f[3], (key.len > 6 && !f[3]) ? key[7] : key[4])

// Plays a list of keys, each list(dx, dy, degrees, squash_y, time, easing),
// from the current posture and back to it. The last key should be the rest
// (0, 0, 0, 1). Shifts are screen pixels, turns pivot at the feet.
// A motion that goes a way on the map, given as a direction, has keys of
// list(pixels that way, pixels up, degrees leaned that way, squash_y, time,
// easing[, squash_y going north or south]), so that it can go the right way
// on a turned map too.
/// Plays a sequence of body motion keyframes if allowed. Returns TRUE when it started.
/mob/living/human/proc/body_motion_play(priority, min_level, list/keys, turned_ok = FALSE, way = null)
	if (!keys || !keys.len || (body_motion_turned() && !turned_ok) || stat == DEAD)
		return FALSE
	if (!body_motion_can_play(priority, min_level))
		return FALSE
	var/matrix/rest = posture_transform()
	var/total = 0
	for (var/list/key in keys)
		total += key[5]
	body_motion_claim(priority, total, rest)
	var/list/base_mats = list()
	for (var/list/key in keys)
		base_mats += body_motion_key(rest, key, way)
	if (way && dance_rig)
		if (length(dance_rig.views) || length(dance_rig.betweens))
			var/list/inv_mats = list()
			for (var/matrix/M as anything in base_mats)
				inv_mats += ~M
			var/list/leans = list()
			for (var/by in list(90, 180, 270))
				var/turned_way = turn(way, by)
				var/list/moves = list()
				for (var/i = 1 to keys.len)
					var/list/key = keys[i]
					moves += list(list(body_motion_key(rest, key, turned_way) * inv_mats[i], key[5], key[6]))
				leans["[by]"] = moves
			dance_rig.lean_views(leans)
		else if (dance_rig.direct_vis)
			dance_rig.to_direct(FALSE)
	var/first = TRUE
	for (var/i = 1 to keys.len)
		var/list/key = keys[i]
		var/matrix/M = base_mats[i]
		if (first)
			animate(src, transform = M, time = key[5], easing = key[6], flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
			first = FALSE
		else
			animate(transform = M, time = key[5], easing = key[6])
	return TRUE

// Forward along a direction: list(x, y, roll). East and west lean by turning;
// north and south cannot show a lean, so they shift instead and never roll.
/// Returns the x, y and lean steps for a facing direction as a list.
/proc/body_motion_forward(direction)
	var/x = (direction & EAST) ? 1 : ((direction & WEST) ? -1 : 0)
	var/y = (direction & NORTH) ? 1 : ((direction & SOUTH) ? -1 : 0)
	if (x)
		return list(x, 0, x)
	return list(0, y, 0)

// A tool strike on the existing 5 ds work tick (mining and chopping): wind up
// 1px back, strike 2px in with up to a 6 degree lean, slow recovery. 5 ds.
/// Plays a working lunge toward target. Returns TRUE when it played.
/mob/living/human/proc/body_motion_work(atom/target)
	var/direction = target ? get_dir(src, target) : 0
	if (!direction)
		direction = dir
	var/list/f = body_motion_forward(direction)
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, list(
		list(-f[1], -f[2], -4 * f[3], 1, 1, LINEAR_EASING),
		list(2 * f[1], 2 * f[2], 6 * f[3], 1, 2, QUAD_EASING | EASE_IN),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)))

// Sitting down on a seat: a 2px drop with a brief squash at the feet. 3 ds.
/// Plays a short settling dip after a task. Returns TRUE when it played.
/mob/living/human/proc/body_motion_settle()
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, list(
		list(0, -2, 0, 0.9, 1, QUAD_EASING | EASE_IN),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT)))

// Emotes that read as a whole-body gesture. Others stay text only. Rolls are
// kept for leaning actions (bow); head and arm gestures only shift or squash.
/// Plays the body motion for an emote such as nodding or shaking the head.
/mob/living/human/proc/body_motion_emote(act, mob/living/with)
	if (limb_emote(act, with)) // limb_use.dm
		return TRUE
	var/list/f = body_motion_forward(dir)
	var/list/keys
	switch (act)
		if ("nod")
			keys = list(list(0, -1, 0, 1, 1, SINE_EASING), list(0, 0, 0, 1, 1, SINE_EASING),
				list(0, -1, 0, 1, 1, SINE_EASING), list(0, 0, 0, 1, 1, SINE_EASING))
		if ("shake")
			keys = list(list(-1, 0, 0, 1, 1, SINE_EASING), list(1, 0, 0, 1, 2, SINE_EASING),
				list(0, 0, 0, 1, 1, SINE_EASING))
		if ("bow")
			// North and south can't show the lean, so they squash at the feet.
			var/squash = f[3] ? 1 : 0.9
			keys = list(list(2 * f[1], 2 * f[2], 12 * f[3], squash, 2, SINE_EASING), list(2 * f[1], 2 * f[2], 12 * f[3], squash, 2, LINEAR_EASING),
				list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT))
		if ("shrug")
			keys = list(list(0, 2, 0, 1, 1, QUAD_EASING | EASE_OUT), list(0, 2, 0, 1, 1, LINEAR_EASING),
				list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN))
		if ("wave")
			keys = list(list(0, 1, 0, 1, 1, QUAD_EASING | EASE_OUT), list(0, 1, 0, 1, 3, LINEAR_EASING),
				list(0, 0, 0, 1, 1, SINE_EASING))
		if ("cough")
			// Two small hunches forward.
			keys = list(list(f[1], f[2], 6 * f[3], 0.96, 1, QUAD_EASING | EASE_OUT), list(0, 0, 0, 1, 1, SINE_EASING),
				list(f[1], f[2], 6 * f[3], 0.96, 1, QUAD_EASING | EASE_OUT), list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN))
		if ("sneeze")
			// A breath back and up, then a snap forward.
			keys = list(list(-f[1], 1 - f[2], 0, 1, 2, SINE_EASING), list(2 * f[1], 2 * f[2], 8 * f[3], 0.94, 1, QUAD_EASING | EASE_IN),
				list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT))
		if ("salute")
			keys = list(list(0, 1, 0, 1, 1, QUAD_EASING | EASE_OUT), list(0, 1, 0, 1, 4, LINEAR_EASING),
				list(0, 0, 0, 1, 1, SINE_EASING))
	if (!keys)
		return FALSE
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, keys)

/// Returns TRUE when item I is a blunt weapon: no edge, not sharp and force of at least 5.
/proc/body_motion_blunt(obj/item/I)
	return istype(I) && !I.edge && !I.sharp && I.force >= 5

// Swing body: the existing 8px pixel lunge (do_attack_animation) carries the
// thrust; an edged weapon adds an 8 degree roll into the slash, a blunt one a
// short wind-up and an 8 degree drop (the victim's recoil waits 1 ds for it). East and west only: north and south
// already read through the lunge. 4 ds, matching the lunge.
/mob/living/human/do_attack_animation(atom/A)
	..()
	body_motion_swing(A, get_active_hand())

/// Plays a swing animation toward target suited to the weapon I. Returns TRUE when it played.
/mob/living/human/proc/body_motion_swing(atom/target, obj/item/I)
	if (!target || target == src || !istype(I))
		return FALSE
	if (dance_rig && dance_rig.acting)
		return FALSE // the arm swings the weapon (limb_fight.dm)
	var/list/f = body_motion_forward(get_dir(src, target))
	if (!f[3])
		return FALSE
	var/list/keys
	if (I.edge)
		// Peaks at 1 ds, with the victim's recoil.
		keys = list(list(0, 0, 8 * f[3], 1, 1, QUAD_EASING | EASE_OUT),
			list(0, 0, 0, 1, 3, SINE_EASING | EASE_IN))
	else if (body_motion_blunt(I))
		keys = list(list(0, 0, -4 * f[3], 1, 1, LINEAR_EASING),
			list(0, 0, 8 * f[3], 1, 1, QUAD_EASING | EASE_IN),
			list(0, 0, 0, 1, 2, SINE_EASING | EASE_OUT))
	if (!keys)
		return FALSE // thrusts and jabs keep the plain lunge
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_FULL, keys)

// Parry and block: 2px back from the attacker and return. 3 ds. Kept at the
// REDUCED level because it shows the attack was stopped.
/// Plays a parry animation against attacker. Returns TRUE when it played.
/mob/living/human/proc/body_motion_parry(atom/attacker)
	if (!attacker || attacker == src)
		return FALSE
	var/away = get_dir(attacker, src)
	if (!away)
		return FALSE
	limb_guard()
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(2, 0, 0, 1, 1, LINEAR_EASING),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)), way = away)

// Slip: a 4px sidestep across the line of the attack and back. 3 ds.
/// Plays a sideways dodge animation away from attacker. Returns TRUE when it played.
/mob/living/human/proc/body_motion_slip(atom/attacker)
	if (!attacker || attacker == src)
		return FALSE
	var/away = get_dir(attacker, src)
	if (away)
		away = turn((away & (EAST | WEST)) || away, pick(-90, 90))
	limb_act("slip")
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(4, 0, 0, 1, 1, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)), way = away)

// Sprawl: drop low and back from a grab, squashed at the feet. 4 ds.
/// Plays a stumbling animation after attacker knocks this human down. Returns TRUE when it played.
/mob/living/human/proc/body_motion_sprawl(atom/attacker)
	if (!attacker || attacker == src)
		return FALSE
	limb_act("sprawl")
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(2, -2, 0, 0.9, 1, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, 3, SINE_EASING | EASE_OUT)), way = get_dir(attacker, src))

// Taking a stance: a one-shot 1px "set" dip. 3 ds.
/// Plays a small animation when this human sets their stance. Returns TRUE when it played.
/mob/living/human/proc/body_motion_stance_set()
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, list(
		list(0, -1, 0, 1, 1, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, 2, SINE_EASING)))

// Swimming stroke on a deep-water step: a 1px dip, no squash (the water mask
// already hides the lower half). At most one per 12 ds, so fast swimmers
// stroke every second step and it never reads as a bob on every step. 5 ds.
/// Plays a swim stroke animation, rate limited. Returns TRUE when it played.
/mob/living/human/proc/body_motion_swim_stroke()
	if (world.time < body_motion_stroke_next)
		return FALSE
	if (!body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, list(
		list(0, -1, 0, 1, 2, SINE_EASING),
		list(0, 0, 0, 1, 3, SINE_EASING))))
		return FALSE
	body_motion_stroke_next = world.time + 12
	return TRUE

// Spent and slipping under: sink 3px, hold, then come back. The hold keeps it
// from reading as a hit recoil. Kept at REDUCED: it shows the swimmer is spent. 10 ds.
/// Plays a sinking animation. Returns TRUE when it played.
/mob/living/human/proc/body_motion_sink()
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(0, -3, 0, 1, 3, QUAD_EASING | EASE_IN),
		list(0, -3, 0, 1, 3, LINEAR_EASING),
		list(0, 0, 0, 1, 4, SINE_EASING | EASE_OUT)))

// Drowning: a 2px side struggle once a life tick. Low priority, so it never
// cuts the sink above. Kept at REDUCED: it shows the swimmer is drowning. 6 ds.
/// Plays a side to side struggling animation. Returns TRUE when it played.
/mob/living/human/proc/body_motion_struggle()
	if (limb_act("thrash"))
		return TRUE
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_REDUCED, list(
		list(-2, 0, 0, 1, 2, LINEAR_EASING),
		list(2, 0, 0, 1, 2, LINEAR_EASING),
		list(0, 0, 0, 1, 2, LINEAR_EASING)))

// Climbing: one 1px pull every 10 ds for the length of the wait, up or down,
// with a still beat between pulls. Nothing while another wait is running.
// Returns the motion's serial, for
// body_motion_stop() once the wait ends or is interrupted; 0 when none played.
/// Plays repeated climbing pulls up or down for duration. Returns the time used, or 0 when refused.
/mob/living/human/proc/body_motion_climb(up, duration)
	// A second request while a wait already runs is refused by do_after; it
	// must not replace the running climb's pulls first.
	if (!may_do_after)
		return 0
	if (!body_motion_can_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL))
		return 0
	var/dy = up ? 1 : -1
	var/list/keys = list()
	for (var/i in 1 to max(1, round(duration / 10)))
		keys += list(list(0, dy, 0, 1, 2, QUAD_EASING | (up ? EASE_OUT : EASE_IN)))
		keys += list(list(0, 0, 0, 1, 4, SINE_EASING))
		keys += list(list(0, 0, 0, 1, 4, LINEAR_EASING))
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, keys) ? body_motion_serial : 0

// Ends motion number `serial` if it is still the running one, back to the
// posture transform over `time` ds.
/// Ends the body motion with this serial early, easing back to rest over time. Returns TRUE when it did.
/mob/living/human/proc/body_motion_stop(serial, time = 1)
	if (!serial || serial != body_motion_serial || world.time >= body_motion_until)
		return FALSE
	var/matrix/rest = posture_transform()
	body_motion_claim(body_motion_priority, time, rest)
	animate(src, transform = rest, time = time, easing = SINE_EASING | EASE_IN, flags = ANIMATION_PARALLEL, tag = BODY_MOTION_TAG)
	return TRUE

// The stride: what a moving body does on a step under its own power. Plain
// walking, running and sprinting glide flat with no bounce on any ground
// (Val, 2026-11-22: the per-step hop was removed). Only two steps still move
// the body: the heavy-haul heave and the sneaking crouch. Upright bodies only.
/// Plays a walking stride animation unless lying, buckled, riding, swimming or being pulled. Returns TRUE when it played.
/mob/living/human/proc/body_motion_stride()
	if (world.time < body_motion_until || lying || prone || buckled || riding || pulledby)
		return FALSE
	if (free_diving || swim_skill_applies(loc))
		return FALSE
	if (istype(loc, /turf/floor/beach/water/ice))
		return FALSE
	var/haul = body_motion_haul_dir()
	if (haul && dance_rig && dance_rig.mode == LIMBS_GAIT)
		return FALSE // the legs and back show it (limb_gaits.dm)
	if (haul && (m_intent == "walk" || m_intent == "run"))
		// Hauling something heavy: an 8 degree heave away from the load on the
		// step, held, then eased back. North and south shift 1px instead. 7 ds.
		var/list/f = body_motion_forward(haul)
		return body_motion_play(BODY_MOTION_PRIORITY_STRIDE, BODY_MOTION_REDUCED, list(
			list(0, f[2], 8 * f[3], 1, 2, QUAD_EASING | EASE_OUT),
			list(0, f[2], 8 * f[3], 1, 3, LINEAR_EASING),
			list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)))
	if (m_intent == "stealth")
		// Sneaking: held low, squashed at the feet, rising only briefly
		// between slow steps. FULL only. 7 ds.
		return body_motion_play(BODY_MOTION_PRIORITY_STRIDE, BODY_MOTION_FULL, list(
			list(0, -1, 0, 0.92, 1.5, SINE_EASING | EASE_OUT),
			list(0, -1, 0, 0.92, 4, LINEAR_EASING),
			list(0, 0, 0, 1, 1.5, SINE_EASING | EASE_IN)))
	return FALSE

// The direction away from a heavy load being pulled, or 0. Heavy means the
// load adds a tile delay of 1 ds or more: a body, a mounted gun, a loaded cart.
/// Returns the lean direction added by what this human is hauling, or 0 when nothing is pulled.
/mob/living/human/proc/body_motion_haul_dir()
	if (!pulling || !isturf(pulling.loc))
		return 0
	var/added = 0
	if (ismob(pulling))
		added = 1.25
	else if (istype(pulling, /obj/item/weapon/gun/projectile/automatic/stationary))
		added = 1
	else if (istype(pulling, /obj/structure))
		var/obj/structure/S = pulling
		added = S.drag_delay(src)
	if (added * pull_drag_mult() < 1)
		return 0
	return get_dir(pulling, src)

// Firing a gun: kicked back 2px (3px for a large gun) with a 5 degree roll
// back, home over 2 ds. North and south shift only. Kept at REDUCED: it shows
// who fired. 3 ds.
/// Plays a firing recoil animation toward target, stronger for large guns G. Returns TRUE when it played.
/mob/living/human/proc/body_motion_fire(atom/target, obj/item/weapon/gun/G)
	var/direction = (target && get_turf(target) != get_turf(src)) ? get_dir(src, target) : dir
	limb_fired(G) // the gun at the shoulder and its kick (limb_fight.dm)
	var/kick = (istype(G) && G.w_class >= ITEM_SIZE_LARGE) ? 3 : 2
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(-kick, 0, -5, 1, 1, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, 2, QUAD_EASING | EASE_IN)), way = direction)

// Throwing: 1px back, then a 3px drive with a 6 degree roll into the throw
// (a squash at the feet north and south), home over 2 ds. Kept at REDUCED: it
// shows who threw. 4 ds.
/// Plays a throwing animation toward target. Returns TRUE when it played.
/mob/living/human/proc/body_motion_throw(atom/target, min_level = BODY_MOTION_REDUCED)
	limb_act("throw")
	var/direction = (target && get_turf(target) != get_turf(src)) ? get_dir(src, target) : dir
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, min_level, list(
		list(-1, 0, 0, 1, 1, LINEAR_EASING),
		list(3, 0, 6, 1, 1, QUAD_EASING | EASE_OUT, 0.96),
		list(0, 0, 0, 1, 2, QUAD_EASING | EASE_IN)), way = direction)

// Shoved: 4px and a 10 degree roll away from the shover (a squash north and
// south), back over 3 ds. Kept at REDUCED: it shows the shove. 5 ds.
/// Plays a knockback animation away from source. Returns TRUE when it played.
/mob/living/human/proc/body_motion_knockback(atom/source)
	if (!source || source == src)
		return FALSE
	var/away = get_dir(source, src)
	if (!away)
		return FALSE
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(4, 0, 10, 1, 2, QUAD_EASING | EASE_OUT, 0.94),
		list(0, 0, 0, 1, 3, SINE_EASING | EASE_IN)), way = away)

// Picking something up off the ground: a stoop, squashed at the feet, 1px
// toward it, and back. 4 ds.
/// Plays a stooping animation toward target. Returns TRUE when it played.
/mob/living/human/proc/body_motion_stoop(atom/target)
	var/turf/T = get_turf(target)
	if (limb_act(T && storey_locate(/obj/structure/table, T, src) ? "reach" : "pick up"))
		return TRUE
	var/direction = (T && T != get_turf(src)) ? get_dir(src, T) : dir
	var/list/f = body_motion_forward(direction)
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, list(
		list(f[1], f[2], 0, 0.88, 2, SINE_EASING | EASE_OUT),
		list(0, 0, 0, 1, 2, SINE_EASING | EASE_IN)))

// Kneeling to treat someone: squash lower than a stoop and 1px toward the patient over 3 ds,
// hold for the treatment, then rise over 3 ds. Kept at REDUCED: it shows who
// is treating. Returns the motion's serial for body_motion_stop(serial, 3),
// or 0 when none played.
/// Plays a kneeling animation beside patient for duration. Returns the time used, or 0 when refused.
/mob/living/human/proc/body_motion_kneel(atom/patient, duration, min_level = BODY_MOTION_REDUCED)
	if (!may_do_after || !may_do_mob)
		return 0
	var/turf/T = get_turf(patient)
	var/direction = (T && T != get_turf(src)) ? get_dir(src, T) : dir
	var/played = body_motion_play(BODY_MOTION_PRIORITY_LOW, min_level, list(
		list(1, 0, 0, 0.8, 3, SINE_EASING | EASE_OUT),
		list(1, 0, 0, 0.8, max(1, duration), LINEAR_EASING),
		list(0, 0, 0, 1, 3, SINE_EASING | EASE_IN)), way = direction)
	return played ? body_motion_serial : 0

// Jumping: a crouch, a 4px rise, the drop and a small landing squash. Kept
// at REDUCED: it shows who leapt. 7 ds.
/// Plays a jump animation. Returns TRUE when it played.
/mob/living/human/proc/body_motion_jump()
	limb_act("jump")
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(0, -1, 0, 0.86, 1, QUAD_EASING | EASE_OUT),
		list(0, 4, 0, 1, 2, QUAD_EASING | EASE_OUT),
		list(0, 0, 0, 1, 2, QUAD_EASING | EASE_IN),
		list(0, -1, 0, 0.92, 1, LINEAR_EASING),
		list(0, 0, 0, 1, 1, SINE_EASING | EASE_OUT)))

// A mild electric shock: a 1px jitter, lifted 1px. Kept at REDUCED: it marks
// a live hazard. 4 ds.
/// Plays a quick shudder animation. Returns TRUE when it played.
/mob/living/human/proc/body_motion_jolt()
	return body_motion_play(BODY_MOTION_PRIORITY_COMBAT, BODY_MOTION_REDUCED, list(
		list(-1, 1, 0, 1, 0.5, LINEAR_EASING),
		list(1, 1, 0, 1, 1, LINEAR_EASING),
		list(-1, 1, 0, 1, 1, LINEAR_EASING),
		list(1, 0, 0, 1, 1, LINEAR_EASING),
		list(0, 0, 0, 1, 0.5, LINEAR_EASING)))

// Crawling prone or scrambling along the ground: one elbow pull every 6 ds
// for the length of the crawl, 1px forward along the body with the chest
// lifted 1px, then a slow settle. Lying bodies only; FULL only. Returns TRUE
// when it played.
/// Plays a crawling animation for duration while lying or prone. Returns FALSE when upright.
/mob/living/human/proc/body_motion_crawl(duration)
	if (!lying && !prone)
		return FALSE
	if (!body_motion_can_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL))
		return FALSE
	// Along the body toward the head (posture_transform()).
	var/forward = (prone && posture_side == WEST) ? -1 : 1
	var/list/keys = list()
	for (var/i in 1 to max(1, round(duration / 6)))
		keys += list(list(forward, 1, 0, 1, 2, QUAD_EASING | EASE_OUT))
		keys += list(list(0, 0, 0, 1, 3, SINE_EASING | EASE_IN))
		keys += list(list(0, 0, 0, 1, 1, LINEAR_EASING))
	return body_motion_play(BODY_MOTION_PRIORITY_LOW, BODY_MOTION_FULL, keys, TRUE)
