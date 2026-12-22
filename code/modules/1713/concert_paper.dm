// The confetti cannon, and the paper it throws over a crowd.
//
// Each handful of paper is a thing of its own on the tile where it comes down. The client alone moves it: it falls and
// sways on pixel_w and pixel_z, which stay upright when a player's view is turned. The bits hang in the handful's
// vis_contents, with a spare for the pictures of a turned or tilted view (free_view/beams.dm), so a camera that turns
// while the paper is in the air does not start its fall again.
//
// Sprites: tests/sprites/create_concert.py.

/// How many tiles ahead of it a cannon throws.
#define CONFETTI_REACH 9
/// Handfuls of paper in one shot.
#define CONFETTI_HANDFULS 44
/// Pixels over the floor that paper falls from in a hall open to its roof, and in a room with a ceiling.
#define CONFETTI_HIGH 200
#define CONFETTI_LOW 52
/// Tenths of a second that paper takes to fall 100 pixels, at the least and at the most.
#define CONFETTI_FALL_MIN 32
#define CONFETTI_FALL_MAX 44
/// Tenths of a second that the shot takes to reach the top, and that paper lies on the floor.
#define CONFETTI_BURST 6
#define CONFETTI_LIES 120
/// Pictures of a handful in the sheet.
#define CONFETTI_PICTURES 4

/obj/structure/concert/confetti
	name = "confetti cannon"
	desc = "A short tube on a stand that throws paper over a crowd. It takes a blank sheet of paper for each shot."
	icon_state = "confetti"
	/// Whether there is paper in it.
	var/loaded = TRUE

/obj/structure/concert/confetti/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE(loaded ? "It is loaded." : "It is empty."))

/obj/structure/concert/confetti/attackby(obj/item/I, mob/living/user)
	if (I.type != /obj/item/weapon/paper) // not a map, a letter or a book page
		return ..()
	var/obj/item/weapon/paper/P = I
	if (loaded)
		to_chat(user, SPAN_NOTICE("\The [src] is already loaded."))
		return TRUE
	if (P.info || P.stamped?.len)
		to_chat(user, SPAN_WARNING("There is something written on \the [P]. Use a blank sheet."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] tears up \a [P] and stuffs it into \the [src]."), SPAN_NOTICE("You tear up \the [P] and stuff it into \the [src]."))
	qdel(P)
	loaded = TRUE
	return TRUE

/obj/structure/concert/confetti/attack_hand(mob/living/human/H)
	if (!istype(H) || H.incapacitated())
		return
	if (!fire())
		to_chat(H, SPAN_WARNING("\The [src] is empty. Put a blank sheet of paper in it first."))
		return
	H.visible_message(SPAN_NOTICE("[H] fires \the [src]."), SPAN_NOTICE("You fire \the [src]."))

/// Throws its paper. Returns FALSE when there is none in it.
/obj/structure/concert/confetti/proc/fire()
	if (!loaded)
		return FALSE
	var/list/over = tiles_ahead()
	loaded = FALSE
	playsound(src, 'sound/effects/pop.ogg', 80, TRUE)
	var/turf/here = get_turf(src)
	var/list/open = list()
	for (var/turf/T as anything in over)
		if (!loft_floor_between(T, INFINITY))
			open += T
	var/height = open.len ? CONFETTI_HIGH : CONFETTI_LOW
	if (open.len)
		over = open
	for (var/i = 1 to 5)
		var/obj/effect/falling_paper/P = new(here)
		P.rise(height)
	if (over.len)
		for (var/i = 1 to CONFETTI_HANDFULS)
			var/obj/effect/falling_paper/P = new(pick(over))
			P.fall(height, CONFETTI_BURST + rand(0, 14))
	return TRUE

/// Returns the open tiles its paper can come down on: a fan in front of it, as far as the walls.
/obj/structure/concert/confetti/proc/tiles_ahead()
	. = list()
	var/list/ahead = list(dir & EAST ? 1 : (dir & WEST ? -1 : 0), dir & NORTH ? 1 : (dir & SOUTH ? -1 : 0))
	var/turf/here = get_turf(src)
	for (var/turf/T in view(CONFETTI_REACH, src))
		if (T.density)
			continue
		var/dx = T.x - here.x
		var/dy = T.y - here.y
		var/far = dx * ahead[1] + dy * ahead[2]
		var/beside = abs(dx * ahead[2] - dy * ahead[1])
		if (far >= 1 && beside <= far + 2)
			. += T

/// One handful of paper bits in the air, over the tile where they come down.
/obj/effect/falling_paper
	name = "scraps of paper"
	icon = 'icons/effects/falling_paper.dmi'
	icon_state = "none"
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	layer = FLY_LAYER
	var/tmp/obj/effect/paper_bits/bits = null // owned
	/// The same bits once more, falling in step with the first, for players whose view is turned or tilted.
	var/tmp/obj/effect/paper_bits/spare_bits = null // owned

/// The bits themselves, which the client moves.
/obj/effect/paper_bits
	icon = 'icons/effects/falling_paper.dmi'
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER | VIS_INHERIT_ID

/obj/effect/falling_paper/New()
	..()
	bits = new(null)
	spare_bits = new(null)
	var/picture = rand(1, CONFETTI_PICTURES)
	color = pick("#FFFFFF", "#FFFFFF", "#F4D98A", "#F2A6C8", "#B9A8FF", "#9BE3F0")
	for (var/obj/effect/paper_bits/B in list(bits, spare_bits))
		B.icon_state = "fall_[picture]"
	vis_contents += bits

/obj/effect/falling_paper/Destroy()
	drop_bits()
	return ..()

/obj/effect/falling_paper/proc/drop_bits()
	if (bits)
		vis_contents -= bits
		QDEL_NULL(bits)
		QDEL_NULL(spare_bits)

/obj/effect/falling_paper/view_beam()
	return bits ? list(bits, spare_bits) : null

/obj/effect/falling_paper/view_beam_stands()
	return TRUE

/// Shoots up out of the cannon, spreading a little, and is gone.
/obj/effect/falling_paper/proc/rise(height)
	var/aside = rand(-14, 14)
	var/top = height * rand(70, 100) / 100
	for (var/obj/effect/paper_bits/B in list(bits, spare_bits))
		B.pixel_z = 14
		animate(B, pixel_w = aside, pixel_z = top, time = CONFETTI_BURST, easing = CUBIC_EASING | EASE_OUT)
		animate(alpha = 0, time = 3)
	QDEL_IN(src, CONFETTI_BURST + 4)

/// Comes down from this many pixels up, starting after wait.
/obj/effect/falling_paper/proc/fall(height, wait)
	var/from = height * rand(80, 110) / 100
	var/time = from * rand(CONFETTI_FALL_MIN, CONFETTI_FALL_MAX) / 100
	var/sway = pick(-1, 1) * rand(5, 11)
	var/swing = rand(8, 13)
	for (var/obj/effect/paper_bits/B in list(bits, spare_bits))
		B.pixel_z = from
		B.pixel_w = -sway
		B.alpha = 0
		animate(B, alpha = 0, time = wait)
		animate(alpha = 255, time = 2)
		animate(B, pixel_z = from, time = wait, flags = ANIMATION_PARALLEL)
		animate(pixel_z = 0, time = time)
		animate(B, pixel_w = sway, time = swing, easing = SINE_EASING, loop = -1, flags = ANIMATION_PARALLEL)
		animate(pixel_w = -sway, time = swing, easing = SINE_EASING)
	addtimer(CALLBACK(src, PROC_REF(settle)), wait + time)

/// Lies on the floor for a while.
/obj/effect/falling_paper/proc/settle()
	icon_state = "down_[rand(1, CONFETTI_PICTURES)]"
	layer = TURF_LAYER + 0.15 // under everybody, and flat on the ground of a turned view
	drop_bits()
	QDEL_IN(src, CONFETTI_LIES + rand(0, 60))

#undef CONFETTI_REACH
#undef CONFETTI_HANDFULS
#undef CONFETTI_HIGH
#undef CONFETTI_LOW
#undef CONFETTI_FALL_MIN
#undef CONFETTI_FALL_MAX
#undef CONFETTI_BURST
#undef CONFETTI_LIES
#undef CONFETTI_PICTURES
