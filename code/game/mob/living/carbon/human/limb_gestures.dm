// Short movements that go with one act (dancing.dm draws them): beating a shield
// and flipping a coin.

/// Tenths of a second from the flick of a coin to the catch.
#define COIN_FLIGHT 12

/// Returns the moves for something struck, rung or pulled, a shield beaten or a coin flipped.
/proc/limb_struck_moves(act)
	switch (act)
		if ("strike gong")
			var/list/blow = list(dance_pose(ra = 88, re = 12, la = -10, lean = 12, rl = 24, rk = -16, ll = -20), dance_pose(ra = 30, re = -70, la = 20, lean = -6, nod = 1, rl = 12, ll = 12))
			return list(
				list(3, "ease", dance_pose(ra = -40, re = 60, la = 20, lean = -8, rl = 18, rk = -10, ll = -16), dance_pose(ra = 96, re = 50, la = 14, lean = 7, rl = 12, ll = 12)),
				list(1.2, "in") + blow,
				list(2, "line") + blow)
		if ("strike rope")
			var/list/up = list(dance_pose(ra = 158, re = 14, la = 150, le = 18, lean = -3, head = -8), dance_pose(ra = 172, re = 14, la = 172, le = 14, nod = -1))
			var/list/down = list(dance_pose(ra = 40, re = 70, la = 36, le = 66, lean = 12, rl = 34, rk = -48, ll = 14, lk = -44), dance_pose(ra = 24, re = -110, la = 24, le = -110, nod = 1.5, rl = 26, rk = -46, ll = 26, lk = -46))
			. = list(list(2.5, "ease") + up, list(2.5, "in") + down)
			for (var/i = 1 to 2)
				. += list(list(3.5, "ease") + up, list(2.5, "in") + down)
			return
		if ("strike handbell")
			var/list/swung = list(dance_pose(ra = 74, re = 66), dance_pose(ra = 62, re = 92))
			var/list/back_in = list(dance_pose(ra = 60, re = 34), dance_pose(ra = 56, re = 44))
			return list(list(2, "out") + swung) + limb_swings(back_in, swung, 4, 1.4)
		if ("strike tap")
			var/list/raised = list(dance_pose(ra = 66, re = 30, lean = 5), dance_pose(ra = 26, re = -50, nod = 0.5))
			return list(
				list(2, "ease") + raised,
				list(0.8, "in", dance_pose(ra = 50, re = 22, lean = 7), dance_pose(ra = 18, re = -36, nod = 1.5)),
				list(1.5, "out") + raised)
		if ("beat shield")
			// The shield is on the left arm.
			var/list/struck = list(dance_pose(ra = 74, re = 34, la = 76, le = 26, rl = 22, rk = -26, ll = -16, lk = -14, lean = 7, nod = 0.5), dance_pose(ra = 40, re = -112, la = 38, le = -84, rl = 16, rk = -26, ll = 16, lk = -26, lean = 4, nod = 1))
			var/list/shout = list(dance_pose(ra = 104, re = 40, la = 70, le = 20, rl = 16, rk = -14, ll = -14, lk = -10, lean = -4, head = -8), dance_pose(ra = 66, re = 24, la = 34, le = -54, rl = 14, rk = -16, ll = 14, lk = -16, head = -4))
			return list(
				list(2.5, "ease", dance_pose(ra = 118, re = 50, la = 62, le = 22, rl = 16, rk = -14, ll = -14, lk = -10, lean = -6), dance_pose(ra = 74, re = 30, la = 30, le = -62, rl = 14, rk = -16, ll = 14, lk = -16, lean = -5, head = 3)),
				list(1, "in") + struck,
				list(1, "line") + struck,
				list(2.5, "out") + shout,
				list(2, "line") + shout)
		if ("flip coin")
			var/list/watching = list(dance_pose(ra = 44, re = 52, la = 4, le = 10, lean = -2, head = -10), dance_pose(ra = 28, re = -96, la = 6, nod = -1))
			var/list/shown = list(dance_pose(ra = 46, re = 48, la = 4, le = 10, head = 6), dance_pose(ra = 30, re = -100, la = 6, nod = 1))
			return list(
				list(2, "ease", dance_pose(ra = 40, re = 62, la = 4, le = 10, head = 4), dance_pose(ra = 26, re = -98, la = 6, nod = 1)),
				list(1, "out", dance_pose(ra = 58, re = 70, la = 4, le = 10, lean = -2, head = -8), dance_pose(ra = 36, re = -118, la = 6, nod = -1)),
				list(3, "ease") + watching,
				list(COIN_FLIGHT - 4, "line") + watching,
				list(1, "in", dance_pose(ra = 34, re = 60, la = 4, le = 10, rl = 6, rk = -10, ll = 4, lk = -8, head = 8), dance_pose(ra = 24, re = -92, la = 6, rl = 5, rk = -10, ll = 5, lk = -10, nod = 1.5)),
				list(3, "ease") + shown,
				list(10, "line") + shown)
	return null

/// Beats a shield, or a tray, with whatever is in the other hand: a wind-up and one blow. Returns the time until the blow lands, or 0 when nothing plays.
/mob/living/human/proc/limb_beat_shield(obj/item/shield)
	return limb_act("beat shield", shield == r_hand, 0.25) ? 3.5 : 0

/// Flicks a coin off the thumb, watches it and catches it.
/mob/living/human/proc/limb_flip_coin(obj/item/coin)
	return limb_act("flip coin", coin == l_hand)

/// A coin in the air above somebody, turning over as it goes.
/obj/effect/flipped_coin
	name = "coin"
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	vis_flags = VIS_INHERIT_PLANE
	appearance_flags = KEEP_APART | RESET_ALPHA | RESET_COLOR | RESET_TRANSFORM | PIXEL_SCALE

/// Shows this coin thrown up from user's hand so that it comes down on heads or tails.
/obj/item/stack/money/proc/coin_flight(mob/user, heads)
	var/left = user.get_active_hand() == src && user.hand
	var/mob/living/human/H = user
	if (!istype(H) || !H.dance_rig)
		coin_fly(user, user.dir, left, heads)
		return
	// On a turned map the hand is on another side of the body, so each rig gets a coin of its own.
	for (var/obj/effect/dance_rig/R in H.dance_rig.rigs())
		coin_fly(R, turn(user.dir, R.by), left, heads)

/// Throws a coin up over holder, a person facing way or the picture of one, with the hand on that side. It turns over once more for tails.
/obj/item/stack/money/proc/coin_fly(atom/movable/holder, way, left, heads)
	set waitfor = FALSE
	var/obj/effect/flipped_coin/C = new(null)
	C.icon = icon
	C.icon_state = initial(icon_state)
	var/obj/effect/dance_rig/R = holder
	if (istype(R))
		C.appearance_flags = PIXEL_SCALE // drawn as a part of that picture
		C.layer = R.base_layer + 0.02
	else
		C.layer = holder.layer + 0.02
	way = limb_facing(way)
	var/hand = (way & (EAST | WEST)) ? (way == WEST ? -8 : 8) : (left ? 3 : -3) * (way == NORTH ? -1 : 1)
	if (istype(R))
		C.pixel_w = hand // across the picture
	else
		C.pixel_x = hand // across the map
	var/matrix/flat = matrix() * 0.7
	var/matrix/edge = matrix(0.7, 0, 0, 0, 0.08, 0)
	var/matrix/over = matrix(0.7, 0, 0, 0, -0.7, 0)
	C.transform = flat
	holder.vis_contents += C
	var/turns = heads ? 6 : 7
	var/half = COIN_FLIGHT / turns / 2
	animate(C, pixel_z = 30, time = COIN_FLIGHT / 2, easing = QUAD_EASING | EASE_OUT)
	animate(pixel_z = 0, time = COIN_FLIGHT / 2, easing = QUAD_EASING | EASE_IN)
	for (var/i = 1 to turns)
		var/tails_up = i % 2
		if (i == 1)
			animate(C, transform = edge, time = half, flags = ANIMATION_PARALLEL)
		else
			animate(transform = edge, time = half)
		// The back of the coin is the same picture the other way up, a shade darker.
		animate(color = tails_up ? "#cfcfcf" : "#ffffff", time = 0)
		animate(transform = tails_up ? over : flat, time = half)
	sleep(COIN_FLIGHT)
	if (!QDELETED(holder) && !QDELETED(src) && (istype(R) ? R.owner : holder) == loc)
		// Held up to see: larger, with the side it shows named above it.
		var/obj/effect/flipped_coin/T = new(null)
		T.appearance_flags = C.appearance_flags
		T.layer = C.layer
		T.maptext = "<span style='font-size:7px;text-align:center;color:#ffffff;-dm-text-outline:1px #202020'>[heads ? "Heads" : "Tails"]</span>"
		T.maptext_width = 48
		T.maptext_x = -8
		T.maptext_y = 24
		T.pixel_w = C.pixel_w
		T.pixel_x = C.pixel_x
		holder.vis_contents += T
		animate(C, pixel_z = 24, transform = heads ? matrix() : matrix(1, 0, 0, 0, -1, 0), time = 3, easing = QUAD_EASING | EASE_OUT)
		animate(T, pixel_z = 24, time = 3, easing = QUAD_EASING | EASE_OUT)
		sleep(18)
		animate(C, alpha = 0, time = 3)
		animate(T, alpha = 0, time = 3)
		sleep(3)
		if (!QDELETED(holder))
			holder.vis_contents -= T
		qdel(T)
	if (!QDELETED(holder))
		holder.vis_contents -= C
	qdel(C)

/obj/item/stack/money
	/// Set while a coin of this stack is in the air.
	var/tmp/flipping = FALSE

/// Returns TRUE when this money is coins, not notes, nuggets or gems.
/obj/item/stack/money/proc/is_coin()
	return findtext(singular_name, "coin") || findtext(initial(icon_state), "coin")

/obj/item/stack/money/attack_self(mob/user)
	if (!is_coin())
		return ..()
	flip_coin(user)

/// Flips one of these coins: a fair toss, shown and told to everyone near.
/obj/item/stack/money/proc/flip_coin(mob/user)
	set waitfor = FALSE
	if (flipping || !user || user.incapacitated())
		return
	flipping = TRUE
	var/heads = prob(50)
	var/coin = findtext(singular_name, "coin") ? singular_name : "coin"
	user.visible_message(SPAN_NOTICE("[user] flips a [coin]."), SPAN_NOTICE("You flip a [coin]."))
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.limb_flip_coin(src))
			sleep(2)
	if (!QDELETED(src) && !QDELETED(user) && loc == user)
		playsound(user.loc, 'sound/items/zippo_on.ogg', 20, TRUE)
		coin_flight(user, heads)
		sleep(COIN_FLIGHT)
	if (QDELETED(src))
		return
	flipping = FALSE
	if (QDELETED(user))
		return
	if (loc != user || user.incapacitated())
		user.visible_message(SPAN_NOTICE("[user]'s coin drops before it can be read."), SPAN_NOTICE("Your coin drops before you can read it."))
		return
	user.visible_message(SPAN_NOTICE("[user]'s coin shows [heads ? "heads" : "tails"]."), SPAN_NOTICE("Your coin shows [heads ? "heads" : "tails"]."))

#undef COIN_FLIGHT
