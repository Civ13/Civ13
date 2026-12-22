// One physical dispatch, one living bird, one fixed home. No tick processor,
// world scan, or references to other atoms in persistence. A bird whose home is
// in another land flies there through persistence/pigeon_flights.dm.
#define PIGEON_POST_TRAIN_TIME (5 SECONDS)
#define PIGEON_POST_RELEASE_TIME (3 SECONDS)

/obj/structure/pigeon_loft
	name = "pigeon loft"
	desc = "An outdoor roost for homing pigeons. Bring a live pigeon here and choose Train Homing Pigeon while pulling it. Returned letters land at the foot of the loft."
	icon = 'icons/obj/pigeon_loft.dmi'
	icon_state = "pigeon_loft"
	density = FALSE
	anchored = TRUE
	not_disassemblable = FALSE
	var/pigeon_loft_id

// Only open dry ground. A wall or roof built over a loft closes the route.
/// Returns TRUE when T is clear, open outdoor ground where a pigeon can be released.
/proc/pigeon_post_open_ground(turf/T)
	if (!istype(T, /turf/floor) || T.density || building_open_turf(T) || is_open_water(T) || los_turf_roofed(T) || (locate(/obj/roof) in T))
		return FALSE
	var/area/A = T.loc
	if (!A || A.location != AREA_OUTSIDE)
		return FALSE
	for (var/obj/O in T) // any storey: anything on the tile, loft included, closes the ground
		if (QDELETED(O))
			continue
		var/obj/structure/loft/L = O
		// Upper floors cover the ground even on tiles still marked outdoors.
		if (O.density || (istype(L) && L.storey > 0))
			return FALSE
	return TRUE

/// Returns TRUE when the loft is anchored on open ground and can send pigeons.
/obj/structure/pigeon_loft/proc/pigeon_loft_open()
	return !QDELETED(src) && anchored && isturf(loc) && pigeon_post_open_ground(loc) && !vessel_building_deck_on(loc)

/obj/structure/pigeon_loft/verb/train_homing_pigeon()
	set name = "Train Homing Pigeon"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || !H.client || H.incapacitated() || !H.Adjacent(src))
		return
	var/mob/living/simple_animal/pigeon/P = H.pulling
	if (!istype(P) || !P.pigeon_post_handler(H) || !P.Adjacent(src) || !pigeon_loft_open())
		to_chat(H, SPAN_WARNING("Bring a live pigeon alongside the loft and keep pulling it. The loft must have clear, open ground."))
		return
	var/client/handler = H.client
	var/turf/training_site = loc
	to_chat(H, SPAN_NOTICE("You begin familiarizing the pigeon with its home loft."))
	if (!do_after(H, PIGEON_POST_TRAIN_TIME, src, needhand = FALSE) || H.client != handler || handler.mob != H || QDELETED(P) || loc != training_site || !H.Adjacent(src) || !P.Adjacent(src) || !P.pigeon_post_handler(H) || !pigeon_loft_open())
		return
	P.pigeon_post_train(src)
	to_chat(H, SPAN_NOTICE("The pigeon now recognizes this loft as home. Take it somewhere else, even to a neighboring land, to send a letter back here."))

/mob/living/simple_animal/pigeon
	var/pigeon_home_region // the land of its home loft; null for one trained before birds flew between lands
	var/pigeon_home_id
	var/pigeon_home_x
	var/pigeon_home_y
	var/pigeon_home_z

/// Returns TRUE when H is validly leading this pigeon and it can carry post.
/mob/living/simple_animal/pigeon/proc/pigeon_post_handler(mob/living/human/H)
	return !QDELETED(src) && !QDELETED(H) && !H.incapacitated() && !stat && health > 0 && !client && !key && !buckled && !rider && H.pulling == src && pulledby == H && isturf(H.loc) && isturf(loc) && H.Adjacent(src)

/// Trains this pigeon to home to the pigeon loft L, remembering its location.
/mob/living/simple_animal/pigeon/proc/pigeon_post_train(obj/structure/pigeon_loft/L)
	if (!L.pigeon_loft_id)
		L.pigeon_loft_id = new_extraction_item_id()
	pigeon_home_region = pigeon_flight_region()
	pigeon_home_id = L.pigeon_loft_id
	pigeon_home_x = L.x
	pigeon_home_y = L.y
	pigeon_home_z = L.z

/// Returns the open home loft this pigeon can fly to from here, or null.
/mob/living/simple_animal/pigeon/proc/pigeon_post_destination()
	if (!pigeon_home_id || !isturf(loc) || z != pigeon_home_z || pigeon_home_abroad())
		return null
	var/turf/destination = locate(pigeon_home_x, pigeon_home_y, pigeon_home_z)
	// The saved coordinates resolve only in this region; flight has no distance cap.
	if (!destination || destination == loc)
		return null
	for (var/obj/structure/pigeon_loft/L in destination) // any storey: a pigeon flies home to its loft on any storey of the tile
		if (L.pigeon_loft_id == pigeon_home_id && L.pigeon_loft_open())
			return L
	return null

/// Returns TRUE when I is a paper letter, or a sealed envelope holding only a letter.
/proc/pigeon_post_letter(obj/item/I)
	if (QDELETED(I))
		return FALSE
	if (istype(I, /obj/item/weapon/paper))
		return TRUE
	var/obj/item/weapon/storage/envelope/E = I
	if (!istype(E) || E.opened || E.knifed || length(E.contents) != 1)
		return FALSE
	var/obj/item/weapon/paper/P = E.contents[1]
	return istype(P) && !QDELETED(P) && P.loc == E

/mob/living/simple_animal/pigeon/attackby(obj/item/I, mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.a_intent != I_HELP || (!istype(I, /obj/item/weapon/paper) && !istype(I, /obj/item/weapon/storage/envelope)))
		return ..()
	if (!H.client || !pigeon_post_handler(H) || !H.item_is_in_hands(I))
		to_chat(H, SPAN_WARNING("You must be pulling a live pigeon to send a letter."))
		return TRUE
	if (!pigeon_post_letter(I))
		to_chat(H, SPAN_WARNING("The pigeon can carry one sheet of paper, loose or in a closed envelope."))
		return TRUE
	var/abroad = pigeon_home_abroad()
	var/obj/structure/pigeon_loft/L = pigeon_post_destination()
	var/turf/release_site = loc
	var/refusal = abroad ? pigeon_flight_refusal(abroad) : null
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return TRUE
	if (!(abroad || L) || !pigeon_post_open_ground(release_site))
		to_chat(H, SPAN_WARNING("The pigeon needs a trained home loft on this level and clear ground to take off and land."))
		return TRUE

	var/client/handler = H.client
	to_chat(H, SPAN_NOTICE("You secure the letter and ready the pigeon for release."))
	if (!do_after(H, PIGEON_POST_RELEASE_TIME, src) || H.client != handler || handler.mob != H || H.a_intent != I_HELP || !pigeon_post_handler(H) || loc != release_site || !pigeon_post_open_ground(release_site) || pigeon_home_abroad() != abroad || pigeon_post_destination() != L || !pigeon_post_letter(I) || !H.item_is_in_hands(I))
		return TRUE
	if (abroad)
		// The bird is deleted as it leaves: keep its name for the message.
		var/bird = "\The [src]"
		var/stayed = pigeon_flight_leave(H, I)
		if (stayed)
			to_chat(H, SPAN_WARNING(stayed))
		else
			H.visible_message(SPAN_NOTICE("[bird] climbs, circles once and flies off."), SPAN_NOTICE("[bird] climbs, circles once and flies off toward its loft in [shard_group.region_name(abroad)] with your letter."))
		return TRUE
	if (!pigeon_post_deliver(H, I, L))
		to_chat(H, SPAN_WARNING("The pigeon couldn't take the letter."))
		return TRUE
	visible_message(SPAN_NOTICE("A homing pigeon lands with a letter."))
	to_chat(H, SPAN_NOTICE("The pigeon takes your letter home."))
	return TRUE

// Resolve the flight as one synchronous move. If delivery refuses the
// item, return the bird and leave the letter in the sender's hand.
/// Sends the letter I held by H with this pigeon to its home loft L. Returns TRUE on delivery.
/mob/living/simple_animal/pigeon/proc/pigeon_post_deliver(mob/living/human/H, obj/item/I, obj/structure/pigeon_loft/L)
	if (!pigeon_post_handler(H) || !L || pigeon_post_destination() != L || !pigeon_post_open_ground(loc) || !pigeon_post_letter(I) || !H.item_is_in_hands(I) || I.loc != H || I.nodrop || I.nodrop_special_check())
		return FALSE
	var/turf/release_site = loc
	var/turf/destination = L.loc
	H.stop_pulling()
	if (!forceMove(destination) || QDELETED(src) || loc != destination)
		return FALSE
	if (!H.transfer_held_item_to(I, destination))
		forceMove(release_site)
		return FALSE
	return TRUE

#undef PIGEON_POST_TRAIN_TIME
#undef PIGEON_POST_RELEASE_TIME
