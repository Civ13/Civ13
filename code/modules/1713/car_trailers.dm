// Trailers for cars and trucks: one for goods and one for animals. Hitching and
// following are the cargo trailer's (space/surface_rovers.dm).

/// Room in an animal trailer, in mob sizes: two cows, four sheep or a coop of hens.
#define ANIMAL_TRAILER_ROOM 80

/obj/structure/closet/crate/rover_trailer/goods
	name = "car trailer"
	desc = "A low wooden bed on one axle, with a sheet to tie over the load. Load it like a crate and hitch it to a car or truck beside it."
	icon = 'icons/obj/trailers.dmi'
	icon_state = "goods"
	icon_opened = "goods_open"
	icon_closed = "goods"
	color = null
	storage_capacity = 50
	storagecap = 50

/// Follows the car and turns the way it goes.
/obj/structure/closet/crate/rover_trailer/goods/follow()
	var/turf/before = loc
	. = ..()
	if (isturf(loc) && isturf(before) && loc != before)
		turn_after(get_dir(before, loc))

/// Points the trailer way, or along one of the two ways of a slant.
/obj/structure/closet/crate/rover_trailer/goods/proc/turn_after(way)
	if (way & (way - 1))
		if (way & dir)
			return
		way &= NORTH|SOUTH
	set_dir(way)

/obj/structure/closet/crate/rover_trailer/goods/livestock
	name = "animal trailer"
	desc = "A slatted box on one axle, with a ramp and straw on the floor. Open it, drag tame animals in and shut it. Hitch it to a car or truck beside it."
	icon_state = "animals"
	icon_opened = "animals_open"
	icon_closed = "animals"
	storage_capacity = 10
	storagecap = 10
	climbable = FALSE

/// Returns the animals in the trailer.
/obj/structure/closet/crate/rover_trailer/goods/livestock/proc/animals()
	. = list()
	for (var/mob/living/simple_animal/A in src)
		. += A

/// Returns how much room the animals in the trailer leave.
/obj/structure/closet/crate/rover_trailer/goods/livestock/proc/room_left()
	. = ANIMAL_TRAILER_ROOM
	for (var/mob/living/simple_animal/A in src)
		. -= A.mob_size

/obj/structure/closet/crate/rover_trailer/goods/livestock/examine(mob/user)
	. = ..()
	var/list/inside = animals()
	if (inside.len)
		to_chat(user, "Inside: [english_list(inside)].")

/obj/structure/closet/crate/rover_trailer/goods/livestock/MouseDrop_T(mob/living/simple_animal/target, mob/living/user)
	if (!istype(target))
		return ..()
	load_animal(target, user)

/// Leads target up the ramp. Returns TRUE when it is inside.
/obj/structure/closet/crate/rover_trailer/goods/livestock/proc/load_animal(mob/living/simple_animal/target, mob/living/user)
	if (!istype(user) || user.incapacitated() || !user.Adjacent(src) || !user.Adjacent(target) || get_dist(target, src) > 1)
		return FALSE
	if (!opened)
		to_chat(user, SPAN_WARNING("Open \the [src] first."))
		return FALSE
	if (target.stat || target.client || target.rider || target.buckled)
		return FALSE
	if (!target.domestic_family() && !istype(target, /mob/living/simple_animal/chicken) && !istype(target, /mob/living/simple_animal/rooster) && !istype(target, /mob/living/simple_animal/horse))
		to_chat(user, SPAN_WARNING("\The [target] will not go in there."))
		return FALSE
	if (target.wild || target.is_upset())
		to_chat(user, SPAN_WARNING("\The [target] shies away from the ramp. [target.wild ? "Tame it first." : "Calm it down first."]"))
		return FALSE
	if (room_left() < target.mob_size)
		to_chat(user, SPAN_WARNING("There is no room left for \the [target]."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] leads \the [target] up the ramp of \the [src]."), SPAN_NOTICE("You lead \the [target] up the ramp."))
	if (!do_after(user, 30, target) || QDELETED(target) || target.stat || !opened || get_dist(target, src) > 1 || room_left() < target.mob_size)
		return FALSE
	target.gait_stop()
	target.forceMove(src)
	return TRUE

/// Opening it leaves the animals inside: they walk out when somebody clicks it open handed with the grab intent, or all at once on the harm intent.
/obj/structure/closet/crate/rover_trailer/goods/livestock/attack_hand(mob/living/user)
	if (opened && istype(user) && (user.a_intent == I_GRAB || user.a_intent == I_HARM))
		var/list/inside = animals()
		if (inside.len && !user.incapacitated())
			let_out(user, user.a_intent == I_HARM ? inside : list(inside[inside.len]))
			return
	return ..()

/// Lets these animals walk out beside the trailer.
/obj/structure/closet/crate/rover_trailer/goods/livestock/proc/let_out(mob/user, list/which)
	user?.visible_message(SPAN_NOTICE("[user] lets [english_list(which)] out of \the [src]."), SPAN_NOTICE("You let [english_list(which)] out."))
	var/turf/behind = get_step(src, turn(dir, 180))
	for (var/mob/living/simple_animal/A in which)
		A.forceMove(behind && !behind.density ? behind : loc)

/obj/structure/closet/crate/rover_trailer/goods/livestock/Destroy()
	for (var/mob/living/simple_animal/A in src)
		A.forceMove(loc)
	return ..()

/// A long ride upsets them.
/obj/structure/closet/crate/rover_trailer/goods/livestock/follow()
	var/turf/before = loc
	. = ..()
	if (loc != before && prob(2))
		var/list/inside = animals()
		if (inside.len)
			var/mob/living/simple_animal/A = pick(inside)
			A.upset_until = max(A.upset_until, world.time + 1 MINUTES)
			visible_message(SPAN_NOTICE("\The [A] stamps about in \the [src]."))

#undef ANIMAL_TRAILER_ROOM
