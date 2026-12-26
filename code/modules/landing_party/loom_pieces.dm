// ============================================================
// The Loom's pieces, as they are carried
// ------------------------------------------------------------
// Each is a small stack of one kind of piece. Used on a tile beside you (or
// in the hand: on the tile in front of you) it is set down there after a
// short wait and becomes the real thing (loom_room.dm, loom_air.dm).
// ============================================================

#define PRINTED_CARRY_REACH 1

/obj/item/stack/printed
	name = "printed panels"
	desc = "Panels fresh from the Loom."
	singular_name = "panel"
	icon = 'icons/obj/printed_pieces.dmi' // tests/sprites/create_loom.py
	icon_state = "piece_floor"
	item_state = "sheet-metal"
	w_class = ITEM_SIZE_LARGE
	force = 5
	throwforce = 5
	throw_range = 3
	max_amount = 5
	can_stack = TRUE
	flammable = FALSE
	value = 0
	/// How long setting one down takes.
	var/set_time = 15
	/// What setting one down is called: "You start ...."
	var/set_words = "laying a floor panel"

/obj/item/stack/printed/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Use it on a tile beside you to set one down. A crowbar or a wrench takes it up again."))

/// Returns why one cannot be set down on turf T by user, or null when it can.
/obj/item/stack/printed/proc/place_refusal(turf/T, mob/user)
	if (!istype(T))
		return "There is nowhere to set it down."
	if (user && (storey_of(user) || get_dist(user, T) > PRINTED_CARRY_REACH || user.z != T.z))
		return "That is out of reach."
	return null

/// Returns why nothing can stand on turf T, for a piece that fills its tile, or null.
/obj/item/stack/printed/proc/stand_refusal(turf/T)
	if (!printed_ground(T))
		return "It has to stand on the ground or on a printed floor."
	if (printed_side_at(T))
		return "Something is built there already."
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (istype(A, /obj/effect))
			continue
		if (istype(A, /mob/living))
			return "Someone is standing there."
		if (A.density || istype(A, /obj/structure/life_support))
			return "\The [A] is in the way."
	return null

/// Moves loose things on turf T to where user stands, so nothing ends up inside a wall.
/obj/item/stack/printed/proc/clear_loose(turf/T, mob/user)
	var/turf/aside = user ? get_turf(user) : null
	for (var/obj/item/I in storey_contents_at(T, 0))
		if (aside && aside != T && !I.anchored)
			I.forceMove(aside)

/// Makes the real thing on turf T. Returns it.
/obj/item/stack/printed/proc/make_on(turf/T, mob/user)
	return null

/// Sets one down on turf T at once, for user when given. Returns what it became, or null.
/obj/item/stack/printed/proc/place_on(turf/T, mob/user)
	if (QDELETED(src) || amount < 1 || place_refusal(T, user))
		return null
	. = make_on(T, user)
	if (.)
		playsound(T, 'sound/items/Ratchet.ogg', 40, TRUE)
		use(1)

/// Has user set one down on turf T after a short wait. Returns TRUE when it was set down.
/obj/item/stack/printed/proc/start_placing(turf/T, mob/user)
	var/why = place_refusal(T, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start [set_words]..."))
	if (!do_after(user, set_time, T) || QDELETED(src) || user.get_active_hand() != src)
		return FALSE
	why = place_refusal(T, user) // the wait slept
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	return !!place_on(T, user)

/obj/item/stack/printed/attack_self(mob/user)
	start_placing(get_step(user, user.dir), user)

/obj/item/stack/printed/resolve_attack_turf(atom/A, mob/user, icon_x, icon_y)
	if (!user.Adjacent(A) && A != get_turf(user))
		return ..()
	start_placing(A, user)
	return TRUE

/// A tile beside user that the walls between keep out of reach, as the corner of a room is from inside, says so.
/obj/item/stack/printed/afterattack(atom/target, mob/user, proximity_flag, params)
	if (proximity_flag || !isturf(target) || !corner_refusal(target, user))
		return ..()
	to_chat(user, SPAN_WARNING(corner_refusal(target, user)))

/// Returns why user cannot reach turf T, which is only a corner away, or null when nothing is in between.
/obj/item/stack/printed/proc/corner_refusal(turf/T, mob/user)
	if (get_dist(user, T) != 1 || user.Adjacent(T))
		return null
	return "You can't reach that past the walls. Try from the other side."

// What stands on a tile is clicked instead of the tile: a roof goes over it, a pane into a broken window.
/obj/item/stack/printed/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (isobj(A) && !isitem(A) && isturf(A.loc) && user.Adjacent(A) && (printed_side_at(A.loc) || istype(A, /obj/structure/life_support/air_unit)))
		add_fingerprint(user)
		start_placing(A.loc, user)
		return TRUE
	return ..()

// ---------------------------------------------------------------- the kinds

/obj/item/stack/printed/floor
	name = "printed floor panels"
	desc = "Floor panels, teal at the edges. A room needs one on every tile inside."
	stacktype = /obj/item/stack/printed/floor

/obj/item/stack/printed/floor/place_refusal(turf/T, mob/user)
	. = ..()
	if (.)
		return
	if (istype(T, /turf/floor/printed) || istype(T, /turf/wall/printed))
		return "There is a printed floor there already."
	if (!printed_ground(T))
		return "It has to lie on the ground."

/obj/item/stack/printed/floor/make_on(turf/T, mob/user)
	return printed_turf_set(T, /turf/floor/printed)

/obj/item/stack/printed/roof
	name = "printed roof panels"
	desc = "Light roof panels. A room needs one over every tile of its floor, and a wall within three tiles to hold them."
	icon_state = "piece_roof"
	stacktype = /obj/item/stack/printed/roof
	set_words = "raising a roof panel"

/obj/item/stack/printed/roof/place_refusal(turf/T, mob/user)
	. = ..()
	if (.)
		return
	if (locate(/obj/roof) in T) // any storey: a roof covers its whole tile
		return "There is a roof there already."
	if (!istype(T, /turf/floor/printed) && !istype(T, /turf/wall/printed))
		return "It goes over a printed floor or wall."
	if (!printed_roof_held(T))
		return "Nothing near holds a roof up. Set some walls first."

/obj/item/stack/printed/roof/make_on(turf/T, mob/user)
	return new /obj/roof/printed(T)

/obj/item/stack/printed/wall
	name = "printed wall panels"
	desc = "Wall panels as tall as a storey, light enough to carry two at a time."
	icon_state = "piece_wall"
	stacktype = /obj/item/stack/printed/wall
	max_amount = 2
	set_time = 20
	set_words = "setting up a wall panel"

/obj/item/stack/printed/wall/place_refusal(turf/T, mob/user)
	return ..() || stand_refusal(T)

/obj/item/stack/printed/wall/make_on(turf/T, mob/user)
	clear_loose(T, user)
	return printed_turf_set(T, /turf/wall/printed)

/obj/item/stack/printed/window
	name = "printed window wall"
	desc = "A wall panel with a thick pane fused into it."
	singular_name = "window wall"
	icon_state = "piece_window"
	stacktype = /obj/item/stack/printed/window
	max_amount = 1
	set_time = 20
	set_words = "setting up the window wall"

/obj/item/stack/printed/window/place_refusal(turf/T, mob/user)
	. = ..()
	if (!. && !storey_locate_at(/obj/structure/window_frame/printed, T, 0))
		. = stand_refusal(T)

/obj/item/stack/printed/window/make_on(turf/T, mob/user)
	var/obj/structure/window_frame/printed/old = storey_locate_at(/obj/structure/window_frame/printed, T, 0)
	if (old)
		qdel(old)
	clear_loose(T, user)
	if (!istype(T, /turf/floor/printed))
		T = printed_turf_set(T, /turf/floor/printed, TRUE)
	. = new /obj/structure/window/printed(T)
	power_point_barrier_changed(T, 0)

/obj/item/stack/printed/hatch
	name = "printed hatch"
	desc = "A pressure hatch in its frame."
	singular_name = "hatch"
	icon_state = "piece_hatch"
	stacktype = /obj/item/stack/printed/hatch
	max_amount = 1
	set_time = 25
	set_words = "hanging the hatch"

/obj/item/stack/printed/hatch/place_refusal(turf/T, mob/user)
	return ..() || stand_refusal(T)

/obj/item/stack/printed/hatch/make_on(turf/T, mob/user)
	clear_loose(T, user)
	if (!istype(T, /turf/floor/printed))
		T = printed_turf_set(T, /turf/floor/printed, TRUE)
	. = new /obj/structure/simple_door/habitat_hatch/printed(T)
	power_point_barrier_changed(T, 0)

/obj/item/stack/printed/air_unit
	name = "printed air unit"
	desc = "A squat machine with an oxygen bottle on its back. Stand it on the floor of a closed room and it fills the room with air."
	singular_name = "air unit"
	icon_state = "piece_air"
	stacktype = /obj/item/stack/printed/air_unit
	max_amount = 1
	can_stack = FALSE
	set_words = "setting up the air unit"
	/// The oxygen left in its bottle, or null for a new one that is full.
	var/bottle = null

/obj/item/stack/printed/air_unit/examine(mob/user)
	..()
	if (!isnull(bottle))
		to_chat(user, SPAN_NOTICE("Its bottle is [bottle > 0 ? "partly used" : "empty"]."))

/obj/item/stack/printed/air_unit/place_refusal(turf/T, mob/user)
	. = ..()
	if (.)
		return
	if (!istype(T, /turf/floor/printed))
		return "It stands on a printed floor."
	if (printed_side_at(T))
		return "Something is built there already."
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if ((A.density && !istype(A, /mob/living)) || istype(A, /obj/structure/life_support))
			return "\The [A] is in the way."

/obj/item/stack/printed/air_unit/make_on(turf/T, mob/user)
	compartment_at(T)?.air() // the time so far ran without it
	var/obj/structure/life_support/air_unit/U = new(T)
	if (!isnull(bottle))
		U.bottle = bottle
	U.stand_to_wall(user)
	return U

#undef PRINTED_CARRY_REACH
