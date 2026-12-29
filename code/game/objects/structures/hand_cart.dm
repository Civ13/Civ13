// ============================================================
// Hand carts: the wheeled carts people pull by hand
// ------------------------------------------------------------
// A cart turns its handles toward whoever pulls it, and its load decides how
// much it slows them: an empty cart rolls more easily than other furniture,
// a full one drags. Cargo is weighed the way a carriage weighs it.
// ============================================================

#define HAND_CART_EMPTY_DRAG 0.35
#define HAND_CART_LOAD_PER_DRAG 40
#define HAND_CART_MAX_DRAG 3
#define HAND_CART_PERSON_WEIGHT 70

// How much pulling this slows the puller, in move delay.
/// Returns the drag delay multiplier when puller drags this structure.
/obj/structure/proc/drag_delay(mob/puller)
	return 0.75 * machine_wheel_drag(src) // machine_upkeep.dm: worn wheels drag

/obj/structure/closet/crate/cart
	dir = WEST
	var/tmp/glaze_warn_at = 0

/obj/structure/closet/crate/cart/persistence_runtime_var(key)
	return key == "glaze_warn_at" || ..()

/// Returns the total weight loaded in the cart, including any people.
/obj/structure/closet/crate/cart/proc/cart_load()
	. = carriage_cargo_weight(src)
	for (var/mob/living/L in contents)
		. += HAND_CART_PERSON_WEIGHT

/obj/structure/closet/crate/cart/drag_delay(mob/puller)
	var/turf/T = get_turf(src)
	var/gmult = T ? vehicle_glaze_delay_mult(T, FALSE) : 1
	return min(HAND_CART_MAX_DRAG, (HAND_CART_EMPTY_DRAG + cart_load() / HAND_CART_LOAD_PER_DRAG) * machine_wheel_drag(src) * gmult)

/obj/structure/closet/crate/cart/Move(newloc, direct)
	var/turf/old = loc
	var/old_dir = dir
	. = ..()
	if (. && isturf(loc) && loc != old)
		face_puller(old)
		if (pulledby && vehicle_glaze_traction(loc, FALSE) == "glaze" && world.time >= glaze_warn_at)
			glaze_warn_at = world.time + 80
			to_chat(pulledby, SPAN_WARNING("\The [src] slides awkwardly on the black ice."))
	else if (dir != old_dir)
		// A blocked pull does not swing the handles round.
		set_dir(old_dir)

// The handles point at the puller; going round a corner they follow the step.
/// Turns the cart to face the one pulling it, given its old turf.
/obj/structure/closet/crate/cart/proc/face_puller(turf/old)
	var/moved = isturf(old) ? get_dir(old, loc) : 0
	var/want = (pulledby && pulledby.z == z) ? get_dir(src, pulledby) : moved
	if (!(want in cardinal))
		if (moved in cardinal)
			want = moved
		else
			want &= (EAST|WEST)
	if (want in cardinal)
		set_dir(want)

/obj/structure/closet/crate/cart/examine(mob/user)
	. = ..()
	var/drag = drag_delay(user)
	if (drag >= HAND_CART_MAX_DRAG)
		to_chat(user, "It is loaded about as heavily as anyone can pull.")
	else if (drag >= 1.5)
		to_chat(user, "It is heavy to pull.")
	else if (drag > HAND_CART_EMPTY_DRAG)
		to_chat(user, "It rolls along easily.")

#undef HAND_CART_EMPTY_DRAG
#undef HAND_CART_LOAD_PER_DRAG
#undef HAND_CART_MAX_DRAG
#undef HAND_CART_PERSON_WEIGHT
