// Door fittings (Val, 2026-11-16; plan https://claude.ai/artifact/76THBToa5HeVbgJRRNVnyU).
// Players design a door by fitting parts to it rather than picking from more
// recipes. A door takes at most one closing fitting:
//   counterweight / spring / hydraulic closer - shuts itself once the doorway
//     has been empty for a while (the hydraulic delay is set with a screwdriver);
//   spring hinge - must be held open: it swings shut a moment after nobody
//     stands in the doorway or holds it.
// A wedge keeps a self-closing door open until someone pulls or kicks it out.
// Nothing ticks: an open door with a closer runs one timer, re-armed only while
// someone stands in the doorway. Doors can also be taken down properly while
// unlocked, returning their fittings and most of their material.

#define DOOR_CLOSER_COUNTERWEIGHT "counterweight"
#define DOOR_CLOSER_SPRING "spring"
#define DOOR_CLOSER_HYDRAULIC "hydraulic"
#define DOOR_CLOSER_SPRING_HINGE "spring_hinge"

#define DOOR_HYDRAULIC_MIN 20
#define DOOR_HYDRAULIC_MAX 100
#define DOOR_BLOCKED_RETRY 15		// ds between checks while the doorway is occupied
#define DOOR_FIT_TIME 80
#define DOOR_TAKE_DOWN_TIME 150

/obj/structure/simple_door
	var/door_closer = null		// one of the DOOR_CLOSER_* kinds
	var/door_closer_wear = 0	// its spring's wear, for sprung closers (machine_upkeep.dm)
	var/closer_delay = 50		// hydraulic closer delay in ds
	var/door_wedge = null		// "wood" or "iron" while wedged open
	var/inner_dir = 0			// inside face chosen at build; -1 neither, 0 work it out
	var/tmp/close_token = 0
	var/tmp/obj/item/door_hold/door_hold = null
	var/tmp/list/fitting_images = null

// ---- sides and room sealing ------------------------------------------------

// Whether the door closes off its room: shut doors do, open or wedged ones
// leak (insulation and smoke use this).
/// Whether the door currently closes off its room: shut and solid.
/obj/structure/simple_door/proc/door_seals_room()
	return !state && density

// The axis people pass along: walls north and south mean an east-west passage.
// Returns NORTH or EAST (the positive direction of the axis).
/// The direction people walk through the doorway: EAST or NORTH, judged from the room walls either side.
/obj/structure/simple_door/proc/door_passage_axis()
	var/turf/T = get_turf(src)
	if (!T)
		return NORTH
	if (home_turf_bounds_room(get_step(T, NORTH), storey_fitting) && home_turf_bounds_room(get_step(T, SOUTH), storey_fitting))
		return EAST
	if (home_turf_bounds_room(get_step(T, EAST), storey_fitting) && home_turf_bounds_room(get_step(T, WEST), storey_fitting))
		return NORTH
	return (dir & (EAST|WEST)) ? EAST : NORTH

// Which side of the door an atom is on: the axis direction or its reverse, or
// 0 when standing in the doorway (both sides at once).
/// Which side of the door A is on, as a direction along the passage axis; 0 when A is on the door's own tile.
/obj/structure/simple_door/proc/door_side_of(atom/A)
	var/turf/T = get_turf(A)
	var/turf/D = get_turf(src)
	if (!T || !D || T == D)
		return 0
	var/axis = door_passage_axis()
	if (inner_dir > 0)
		axis = (inner_dir & (EAST|WEST)) ? EAST : NORTH
	var/delta = (axis == EAST) ? (T.x - D.x) : (T.y - D.y)
	// An approach along the edge of an explicitly faced door cannot reach its hinges.
	if (!delta && inner_dir > 0)
		return door_opposite_side(inner_dir)
	if (!delta)
		delta = (axis == EAST) ? (T.y - D.y) : (T.x - D.x)
	return delta > 0 ? axis : turn(axis, 180)

// The other side of the door from side (a trapdoor's sides are up and down).
/// The side opposite side, or 0 for none.
/obj/structure/simple_door/proc/door_opposite_side(side)
	return side ? turn(side, 180) : 0

// A tile counts as indoors when it is in an inside area or under a roof.
/// Returns TRUE when turf T is indoors, inside a home or under a roof.
/proc/door_turf_indoors(turf/T)
	return T && (home_turf_inside(T) || (locate(/obj/roof) in T))

// The face a door's hinges and fixings are on. Use the chosen side first,
// then the side opposite its lock. Trapdoors default to either side; other
// doors can infer an inside from the surrounding tiles. 0 means either side.
/// The door's inside direction: set by hand, from its lock, or guessed from the rooms around it. 0 when it has no inside.
/obj/structure/simple_door/proc/door_inner_side()
	if (inner_dir == -1)
		return 0
	if (inner_dir)
		return inner_dir
	if (door_lock && door_lock.side)
		return door_opposite_side(door_lock.side)
	if (is_trapdoor())
		return 0
	var/turf/D = get_turf(src)
	if (!D)
		return 0
	var/axis = door_passage_axis()
	var/ahead = door_turf_indoors(get_step(D, axis))
	var/behind = door_turf_indoors(get_step(D, turn(axis, 180)))
	if (ahead && !behind)
		return axis
	if (behind && !ahead)
		return turn(axis, 180)
	return 0

// ---- which way a new door faces --------------------------------------------

// Asked when a door is built: which side is the inside. The hinges and fixings
// go on that side, so the door can only be taken off its hinges from there.
// inner_dir: 0 not chosen (mapped doors work it out), -1 neither side.
/// Asks user which side of the door is the inside and saves the answer.
/obj/structure/simple_door/proc/door_choose_inside(mob/user)
	if (!user || QDELETED(src))
		return
	var/list/labels = list()
	var/list/directions = list(NORTH, SOUTH, EAST, WEST)
	var/facing = user.dir
	var/list/relative = list()
	if (facing in directions)
		directions = list(facing, turn(facing, 180), turn(facing, 90), turn(facing, -90))
		relative = list("in front of you", "behind you", "to your left", "to your right")
	var/guess = door_inner_side()
	var/default_label
	for (var/i = 1 to directions.len)
		var/side = directions[i]
		var/label = capitalize(dir2text(side))
		if (relative.len)
			label += " ([relative[i]])"
		labels[label] = side
		if (side == guess)
			default_label = label
	var/neither = "Neither (an inner door or a gate)"
	labels[neither] = -1
	var/choice = player_input(user, "Which side of \the [src] is the inside? Its hinges and fittings go on that side, and it can only be taken off its hinges from there.", "Door facing", default_label || labels[1], "anything", labels, FALSE)
	if (QDELETED(src) || !(choice in labels))
		return
	inner_dir = labels[choice]
	window_door_restyle()
	to_chat(user, SPAN_NOTICE(door_facing_text(user)))
	door_show_inside(user)

// Plain words for examine and the builder: which side is inside, and which
// side the reader stands on.
/// Examine text naming the door's inside and which side user is on.
/obj/structure/simple_door/proc/door_facing_text(mob/user)
	var/inner = door_inner_side()
	if (!inner)
		return "It has no inside or outside: it can be worked from either side."
	var/where = ""
	if (user)
		var/side = door_side_of(user)
		if (side == inner)
			where = " You are on the inside."
		else if (side)
			where = " You are on the outside."
	return "Its inside faces [dir2text(inner)]; the hinges are on that side.[where]"

// A short arrow on the inside tile, seen only by the builder.
/// Briefly shows user an arrow on the tile on the door's inside.
/obj/structure/simple_door/proc/door_show_inside(mob/user)
	var/inner = door_inner_side()
	if (!inner || !user || !user.client)
		return
	var/turf/T = get_step(get_turf(src), inner)
	if (!T)
		return
	var/image/arrow = image('icons/mob/screen/effects.dmi', T, "arrow")
	arrow.plane = CHAT_PLANE
	arrow.layer = 16.0
	arrow.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
	var/client/C = user.client
	C.images += arrow
	if (C.free_view)
		C.free_view.text_plane_use()
	spawn (50)
		if (C)
			C.images -= arrow

// ---- locked state, without the side effects of door_hand_locked() ----------

/// Whether the door's lock, or its plain locked flag, keeps it shut.
/obj/structure/simple_door/proc/door_lock_engaged()
	if (door_lock && door_lock.blocks())
		return TRUE
	return locked

/obj/structure/simple_door/key_door/door_lock_engaged()
	if (door_lock && door_lock.blocks())
		return TRUE
	if (istype(src, /obj/structure/simple_door/key_door/custom))
		return locked
	if (istype(src, /obj/structure/simple_door/key_door/anyone))
		return FALSE
	if (istype(src, /obj/structure/simple_door/key_door/faction_door))
		return membership_door()
	return keyslot && keyslot.locked

// Fittings change and the door comes down only while it is open or unlocked.
/// Whether fittings can be worked on: the door is open, or neither locked nor barred.
/obj/structure/simple_door/proc/door_workable()
	return state || (!door_lock_engaged() && !door_barred())

// ---- closing on its own -----------------------------------------------------

/// Deciseconds the fitted closer waits before shutting the door.
/obj/structure/simple_door/proc/door_close_delay()
	switch (door_closer)
		if (DOOR_CLOSER_COUNTERWEIGHT)
			return 60
		if (DOOR_CLOSER_SPRING)
			return 40
		if (DOOR_CLOSER_HYDRAULIC)
			return clamp(closer_delay, DOOR_HYDRAULIC_MIN, DOOR_HYDRAULIC_MAX)
		if (DOOR_CLOSER_SPRING_HINGE)
			return 10
	return 0

/// Arms the closer to shut the open door after delay (default door_close_delay). FALSE when there is no closer, or it is wedged or held open.
/obj/structure/simple_door/proc/door_schedule_close(delay = null)
	if (!door_closer || door_wedge || fire_link_holding || !state || QDELETED(src) || door_closer_worn_out())
		return FALSE
	if (isnull(delay))
		delay = door_close_delay()
	var/token = ++close_token
	spawn(max(1, delay))
		door_auto_close(token)
	return TRUE

// Someone or something solid in the doorway keeps the door from shutting.
/// Whether a living mob or a solid object stands in the doorway.
/obj/structure/simple_door/proc/door_doorway_blocked()
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/own = length(loft_pieces) ? storey_of(src) : 0
	for (var/atom/movable/AM in storey_contents(T, src))
		if (AM == src || istype(AM, /obj/structure/loft))
			continue
		// Someone on a loft over the doorway, or what stands up there, is not in it (loft_storeys.dm).
		if (length(loft_pieces) && storey_of(AM) != own)
			continue
		if (isliving(AM))
			return TRUE
		if (AM.density && isobj(AM) && !istype(AM, /obj/effect))
			return TRUE
	return FALSE

/// The hand hold or brace on the door, dropping one that is no longer valid.
/obj/structure/simple_door/proc/door_held()
	if (door_hold && !door_hold.valid_hold())
		door_hold.release()
	return door_hold

/// The closer's timer firing: shuts the door unless token is stale, it is held or wedged, or the doorway is blocked (then retries).
/obj/structure/simple_door/proc/door_auto_close(token)
	if (token != close_token || QDELETED(src) || !state || door_wedge || !door_closer)
		return FALSE
	if (door_held())
		return FALSE	// letting go re-arms the closer
	if (isSwitchingStates || door_doorway_blocked())
		door_retry_close()
		return FALSE
	if (door_closer_has_spring())
		door_closer_wear = machine_spring_turned(door_closer_wear)
	Close(door_closer)
	return TRUE

// The closer's spawn() timer does not survive a reload; re-arm it for a door saved open.
/obj/structure/simple_door/after_load()
	..()
	// Saved half way through a swing, it comes back as it stood before, but with the picture it was moving to.
	if (icon_state == basic_icon || icon_state == "[basic_icon]open")
		update_icon()
	if (state && door_closer)
		door_schedule_close()

/// Tries the closer again after the blocked-doorway delay.
/obj/structure/simple_door/proc/door_retry_close()
	door_schedule_close(DOOR_BLOCKED_RETRY)

/// Tells onlookers how the closer of kind closer_kind shut the door.
/obj/structure/simple_door/proc/door_announce_auto_closed(closer_kind)
	if (closer_kind == DOOR_CLOSER_SPRING || closer_kind == DOOR_CLOSER_SPRING_HINGE)
		visible_message(SPAN_NOTICE("\The [src] swings shut with a slam."))
	else if (closer_kind == DOOR_CLOSER_COUNTERWEIGHT)
		visible_message(SPAN_NOTICE("\The [src] is pulled shut by its weight."))

// Called once a door has finished opening.
/// Hook run after the door opens: lock state, overlays and the closer timer.
/obj/structure/simple_door/proc/door_opened()
	outbreak_breach(src)
	door_lock_opened()
	update_fitting_overlays()
	door_schedule_close()
	door_chime_ring() // door_features.dm

/// Hook run after the door closes: cancels the closer, drops any hold, relocks and redraws.
/obj/structure/simple_door/proc/door_closed()
	close_token++
	// A door on a storey never blocks sight on the other storeys (storey_fittings.dm).
	if (storey_fitting)
		set_opacity(FALSE)
	if (door_hold)
		door_hold.release(TRUE)
	door_lock_closed()
	update_fitting_overlays()

// ---- overlays and examine ---------------------------------------------------

/// Redraws the overlays for closers, wedges, bars, features and fire door parts.
/obj/structure/simple_door/proc/update_fitting_overlays()
	if (fitting_images)
		overlays -= fitting_images
	fitting_images = null
	var/list/states = list()
	if (door_closer)
		states += state ? "closer_[door_closer]_open" : "closer_[door_closer]"
	if (door_wedge && state)
		states += "wedge_[door_wedge]_open"
	for (var/feature_state in door_feature_overlay_states())
		states[feature_state] = 'icons/obj/doors/door_features.dmi'
	for (var/bar_state in door_bar_overlay_states())
		states[bar_state] = 'icons/obj/doors/door_bars.dmi'
	for (var/fire_state in fire_door_overlay_states())
		states[fire_state] = 'icons/obj/doors/fire_doors.dmi'
	if (length(req_access)) // access.dm: a card reader
		states["reader"] = 'icons/obj/structures/station_access.dmi'
	var/lock_state = door_lock_overlay_state()
	if (lock_state)
		states["[lock_state]"] = 'icons/obj/doors/locks_fitted.dmi'
	if (!states.len)
		return
	fitting_images = list()
	for (var/S in states)
		var/image/I = image(states[S] ? states[S] : 'icons/obj/doors/door_fittings.dmi', S)
		I.appearance_flags = RESET_COLOR
		fitting_images += I
	overlays += fitting_images

/// The player-facing name of closer kind.
/obj/structure/simple_door/proc/door_fitting_name(kind)
	switch (kind)
		if (DOOR_CLOSER_COUNTERWEIGHT)
			return "counterweight closer"
		if (DOOR_CLOSER_SPRING)
			return "spring closer"
		if (DOOR_CLOSER_HYDRAULIC)
			return "hydraulic closer"
		if (DOOR_CLOSER_SPRING_HINGE)
			return "spring hinges"
	return "fitting"

/obj/structure/simple_door/examine(mob/user, distance = -1)
	. = ..()
	if (!user || !within_reach(user, src, 3))
		return
	if (door_closer == DOOR_CLOSER_SPRING_HINGE)
		to_chat(user, SPAN_NOTICE("It hangs on spring hinges: it swings shut unless someone holds it open."))
	else if (door_closer == DOOR_CLOSER_HYDRAULIC)
		to_chat(user, SPAN_NOTICE("It has a hydraulic closer, set to shut it after [door_close_delay() / 10] seconds."))
	else if (door_closer)
		to_chat(user, SPAN_NOTICE("It has a [door_fitting_name(door_closer)] and shuts itself after [door_close_delay() / 10] seconds."))
	if (door_closer_worn_out())
		to_chat(user, SPAN_WARNING("Its closer's spring is worn out and no longer shuts it. Use a new spring on the door."))
	if (door_wedge && state)
		to_chat(user, SPAN_NOTICE("It is wedged open with a [door_wedge] wedge."))
	var/obj/item/door_hold/hold = door_held()
	if (hold)
		to_chat(user, SPAN_NOTICE("[hold.holder] is holding it open."))
	if (inner_dir || door_lock)
		to_chat(user, SPAN_NOTICE(door_facing_text(user)))
	lock_examine(src, user)
	door_bar_examine(user)
	fire_door_examine(user)
	door_feature_examine(user)

// ---- hands on an open door ----------------------------------------------------

// Returns TRUE when a fitting handled the hand (pulling a wedge, holding the door).
/// An empty-hand click on the open door's fittings: pulls a wedge or unhooks a fire link. Returns TRUE when handled.
/obj/structure/simple_door/proc/door_fitting_hand(mob/user)
	if (!state || !ishuman(user))
		return FALSE
	var/mob/living/human/H = user
	if (door_wedge)
		pull_door_wedge(H, H.a_intent == I_HARM)
		return TRUE
	if (fire_link_holding && H.a_intent != I_HARM)
		unhook_fire_link(H)
		return TRUE
	if (door_closer && H.a_intent == I_GRAB)
		take_door_hold(H)
		return TRUE
	return FALSE

/// Takes the wedge out from under the door, into user's hand or kicked out with kick.
/obj/structure/simple_door/proc/pull_door_wedge(mob/living/human/user, kick = FALSE)
	if (!door_wedge)
		return FALSE
	var/obj/item/door_wedge/W = door_wedge == "iron" ? new /obj/item/door_wedge/iron(get_turf(src)) : new /obj/item/door_wedge(get_turf(src))
	door_wedge = null
	if (kick || !user || !user.put_in_hands(W))
		if (user)
			user.visible_message(SPAN_NOTICE("[user] kicks the wedge out from under \the [src]."), SPAN_NOTICE("You kick the wedge out."))
	else
		user.visible_message(SPAN_NOTICE("[user] pulls the wedge out from under \the [src]."), SPAN_NOTICE("You pull the wedge out."))
	update_fitting_overlays()
	door_schedule_close()
	return TRUE

/// user grabs the door to hold it shut, or lets go if they already hold it.
/obj/structure/simple_door/proc/take_door_hold(mob/living/human/user)
	var/obj/item/door_hold/hold = door_held()
	if (hold)
		if (hold.holder == user)
			hold.release()
		else
			to_chat(user, SPAN_WARNING("[hold.holder] is already holding the door."))
		return FALSE
	if (user.get_active_hand())
		to_chat(user, SPAN_WARNING("You need a free hand to hold the door."))
		return FALSE
	if (user.stat != CONSCIOUS || user.restrained() || !within_reach(user, src))
		return FALSE
	hold = new /obj/item/door_hold(get_turf(user))
	if (!hold.attach(user, src))
		qdel(hold)
		return FALSE
	close_token++
	user.visible_message(SPAN_NOTICE("[user] holds \the [src] open."), SPAN_NOTICE("You hold the door open. Let go or walk away and it shuts."))
	return TRUE

// The hand holding a door open. Dropping it lets go.
/obj/item/door_hold
	name = "door"
	desc = "You're holding a door open. Drop it or walk away to let it shut."
	icon = 'icons/mob/screen/1713Style.dmi'
	icon_state = "grabbed"
	item_state = "nothing"
	abstract = TRUE
	w_class = ITEM_SIZE_HUGE
	jostle_drop_chance = 100
	should_save = FALSE
	var/tmp/obj/structure/simple_door/door = null
	var/tmp/mob/living/human/holder = null // holder
	var/tmp/released = FALSE

/// Attaches the hold to door D in user's active hand. Returns TRUE on success.
/obj/item/door_hold/proc/attach(mob/living/human/user, obj/structure/simple_door/D)
	if (!user || !D || !user.put_in_active_hand(src))
		return FALSE
	holder = user
	door = D
	D.door_hold = src
	name = D.name
	GLOB.moved_event.register(holder, src, /obj/item/door_hold/proc/holder_moved)
	return TRUE

/// Returns TRUE when the holder is still conscious, free and holding the door.
/obj/item/door_hold/proc/valid_hold()
	if (released || !holder || !door || QDELETED(holder) || QDELETED(door))
		return FALSE
	if (!held_by(holder) || holder.stat != CONSCIOUS || holder.restrained())
		return FALSE
	return door.state && within_reach(holder, door) && holder.z == door.z

/// Schedules a check of the hold after the holder moves.
/obj/item/door_hold/proc/holder_moved(atom/movable/mover, atom/old_loc, atom/new_loc)
	addtimer(CALLBACK(src, PROC_REF(check_hold)), 1)

/// Releases the hold if it is no longer valid.
/obj/item/door_hold/proc/check_hold()
	if (!released && !valid_hold())
		release()

/obj/item/door_hold/can_be_knocked_from_hand(mob/living/human/H)
	return held_by(H)

/obj/item/door_hold/knocked_from_hand(mob/living/human/H)
	release()
	return TRUE

/obj/item/door_hold/dropped(mob/user)
	..()
	release()

/obj/item/door_hold/attack_self(mob/user)
	release()

/// Releases the hold on the door, optionally without a message.
/obj/item/door_hold/proc/release(silent = FALSE)
	if (released)
		return
	released = TRUE
	var/mob/living/human/H = holder
	var/obj/structure/simple_door/D = door
	if (H)
		GLOB.moved_event.unregister(H, src, /obj/item/door_hold/proc/holder_moved)
	if (D && D.door_hold == src)
		D.door_hold = null
	holder = null
	door = null
	if (H && (H.l_hand == src || H.r_hand == src))
		H.remove_from_mob(src)
		if (!silent)
			to_chat(H, SPAN_NOTICE("You let go of the door."))
	if (D && !QDELETED(D))
		D.door_schedule_close()
	if (!QDELETED(src))
		qdel(src)

/obj/item/door_hold/Destroy()
	release(TRUE)
	return ..()

// ---- fitting items ------------------------------------------------------------

/obj/item/door_fitting
	name = "door fitting"
	desc = "Fits to a door."
	icon = 'icons/obj/doors/door_fittings.dmi'
	w_class = ITEM_SIZE_NORMAL
	var/fitting_kind = null
	var/fit_tool = TOOL_SCREWDRIVER
	var/fit_tool_name = "screwdriver"

/obj/item/door_fitting/counterweight
	name = "counterweight closer"
	desc = "A rope, a pulley and a stone weight. Hung on a door, it pulls the door shut a few seconds after it was opened. Fit it with a hammer."
	icon_state = "item_closer_counterweight"
	fitting_kind = DOOR_CLOSER_COUNTERWEIGHT
	fit_tool = TOOL_HAMMER
	fit_tool_name = "hammer"

/obj/item/door_fitting/spring_closer
	name = "spring closer"
	desc = "A sprung arm that slams a door shut a few seconds after it was opened. Fit it with a screwdriver."
	icon_state = "item_closer_spring"
	fitting_kind = DOOR_CLOSER_SPRING

/obj/item/door_fitting/hydraulic
	name = "hydraulic closer"
	desc = "An oil-damped closer that eases a door shut after a delay you set with a screwdriver. Fit it with a screwdriver."
	icon_state = "item_closer_hydraulic"
	fitting_kind = DOOR_CLOSER_HYDRAULIC

/obj/item/door_fitting/spring_hinge
	name = "spring hinges"
	desc = "Sprung hinges: a door hung on them swings shut as soon as nobody holds it open. Fit them with a screwdriver."
	icon_state = "item_spring_hinge"
	fitting_kind = DOOR_CLOSER_SPRING_HINGE

/// Returns the item type for the given door closer kind.
/proc/door_fitting_item_type(kind)
	switch (kind)
		if (DOOR_CLOSER_COUNTERWEIGHT)
			return /obj/item/door_fitting/counterweight
		if (DOOR_CLOSER_SPRING)
			return /obj/item/door_fitting/spring_closer
		if (DOOR_CLOSER_HYDRAULIC)
			return /obj/item/door_fitting/hydraulic
		if (DOOR_CLOSER_SPRING_HINGE)
			return /obj/item/door_fitting/spring_hinge
	return null

/obj/item/door_wedge
	name = "wooden wedge"
	desc = "A doorstop. Jam it under an open door and the door's closer can't shut it."
	icon = 'icons/obj/doors/door_fittings.dmi'
	icon_state = "item_wedge_wood"
	w_class = ITEM_SIZE_SMALL
	var/wedge_kind = "wood"

/obj/item/door_wedge/iron
	name = "iron wedge"
	icon_state = "item_wedge_iron"
	wedge_kind = "iron"

/// Returns a tool of the given quality held by H, or null.
/proc/door_tool_in_hands(mob/living/human/H, quality)
	if (!H)
		return null
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		if (is_tool(I, quality))
			return I
	return null

// ---- fitting, removing, adjusting and taking down -------------------------------

// Every door attackby runs this first. TRUE means the item was used up here.
/// Item interactions for door fittings: windows, locks, closers, wedges, holds, bars, features, fire parts and tools. Returns TRUE when handled.
/obj/structure/simple_door/proc/door_fitting_attackby(obj/item/W, mob/living/human/user)
	if (!istype(user))
		return FALSE
	if (board_up(src, W, user)) // boards.dm
		return TRUE
	if (window_door_attackby(W, user))
		return TRUE
	if (lock_attackby(src, W, user))
		return TRUE
	if (istype(W, /obj/item/door_fitting))
		fit_door_fitting(W, user)
		return TRUE
	if (istype(W, /obj/item/door_wedge))
		wedge_door(W, user)
		return TRUE
	if (door_bar_attackby(W, user))
		return TRUE
	if (fire_door_attackby(W, user))
		return TRUE
	if (door_feature_attackby(W, user))
		return TRUE
	if (user.a_intent == I_HARM)
		return FALSE
	if (is_tool(W, TOOL_SCREWDRIVER) || is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_WRENCH))
		return door_tool_work(W, user)
	return FALSE

/// user fits closer F to the door over time, with its fitting tool in the other hand.
/obj/structure/simple_door/proc/fit_door_fitting(obj/item/door_fitting/F, mob/living/human/user)
	if (door_closer)
		to_chat(user, SPAN_WARNING("\The [src] already has [door_fitting_name(door_closer)]. Take them off first."))
		return FALSE
	if (!door_workable())
		to_chat(user, SPAN_WARNING("\The [src] is locked. Unlock or open it first."))
		return FALSE
	if (!door_tool_in_hands(user, F.fit_tool))
		to_chat(user, SPAN_WARNING("Hold a [F.fit_tool_name] in your other hand to fit \the [F]."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts fitting \the [F] to \the [src]."), SPAN_NOTICE("You start fitting \the [F] to \the [src]."))
	if (!do_after(user, DOOR_FIT_TIME, src))
		return FALSE
	if (QDELETED(src) || QDELETED(F) || door_closer || user.get_active_hand() != F || !door_workable())
		return FALSE
	door_closer = F.fitting_kind
	door_closer_wear = machine_slot_wear(F, "spring")
	user.drop_from_inventory(F)
	qdel(F)
	playsound(get_turf(src), 'sound/items/Screwdriver.ogg', 60, TRUE)
	user.visible_message(SPAN_NOTICE("[user] fits \the [door_fitting_name(door_closer)] to \the [src]."), SPAN_NOTICE("You fit the [door_fitting_name(door_closer)]."))
	update_fitting_overlays()
	door_schedule_close()
	return TRUE

/// user wedges the open door open with W.
/obj/structure/simple_door/proc/wedge_door(obj/item/door_wedge/W, mob/living/human/user)
	if (isSwitchingStates)
		to_chat(user, SPAN_WARNING("\The [src] is moving. Wait until it is fully open."))
		return FALSE
	if (!state)
		to_chat(user, SPAN_WARNING("Open \the [src] first."))
		return FALSE
	if (door_wedge)
		to_chat(user, SPAN_WARNING("\The [src] is already wedged open."))
		return FALSE
	if (!door_closer)
		to_chat(user, SPAN_NOTICE("\The [src] stays open on its own."))
		return FALSE
	door_wedge = W.wedge_kind
	user.drop_from_inventory(W)
	qdel(W)
	close_token++
	if (door_hold)
		door_hold.release(TRUE)
	user.visible_message(SPAN_NOTICE("[user] wedges \the [src] open."), SPAN_NOTICE("You wedge the door open."))
	update_fitting_overlays()
	return TRUE

// Some mapped door types keep their material as a name.
/// The door's material datum, resolving a material name; null when it has none.
/obj/structure/simple_door/proc/door_material_datum()
	if (istype(material, /material))
		return material
	if (istext(material))
		return get_material_by_name(material)
	return null

/// The tool needed to take the door down: hammer for wood and soft materials, otherwise wrench.
/obj/structure/simple_door/proc/door_take_down_tool()
	var/material/M = door_material_datum()
	if (!M || istype(M, /material/wood) || (M.name in list("bamboo", "bone", "paper", "stone", "sandstone", "marble", "cloth", "leather")))
		return TOOL_HAMMER
	return TOOL_WRENCH

/// Tool use on the door: adjusts or removes a hydraulic closer, removes fittings or takes the door down. Returns TRUE when handled.
/obj/structure/simple_door/proc/door_tool_work(obj/item/W, mob/living/human/user)
	if (door_closer == DOOR_CLOSER_HYDRAULIC && is_tool(W, TOOL_SCREWDRIVER))
		var/choice = player_input(user, "Adjust the closer or take it off?", "Hydraulic closer", null, "anything", list("Adjust delay", "Take it off"), TRUE)
		if (!choice || QDELETED(src) || user.get_active_hand() != W || !within_reach(user, src))
			return TRUE
		if (choice == "Adjust delay")
			var/seconds = player_input(user, "Seconds before it shuts ([DOOR_HYDRAULIC_MIN / 10]-[DOOR_HYDRAULIC_MAX / 10]):", "Hydraulic closer", closer_delay / 10, "num", null, TRUE)
			if (isnull(seconds) || QDELETED(src) || !within_reach(user, src))
				return TRUE
			closer_delay = clamp(round(seconds * 10), DOOR_HYDRAULIC_MIN, DOOR_HYDRAULIC_MAX)
			to_chat(user, SPAN_NOTICE("You set the closer to shut the door after [closer_delay / 10] seconds."))
			return TRUE
		return remove_door_fitting(W, user)
	if (door_closer)
		var/obj/item/door_fitting/kind = door_fitting_item_type(door_closer)
		if (kind && is_tool(W, initial(kind.fit_tool)))
			return remove_door_fitting(W, user)
	if (is_tool(W, door_take_down_tool()))
		return take_down_door(W, user)
	if (door_closer && (is_tool(W, TOOL_SCREWDRIVER) || is_tool(W, TOOL_HAMMER)))
		var/obj/item/door_fitting/fitting = door_fitting_item_type(door_closer)
		to_chat(user, SPAN_WARNING("The [door_fitting_name(door_closer)] come off with a [initial(fitting.fit_tool_name)]."))
		return TRUE
	return FALSE

/// user takes the fitted closer off the door with W over time.
/obj/structure/simple_door/proc/remove_door_fitting(obj/item/W, mob/living/human/user)
	if (door_closer_fixed())
		to_chat(user, SPAN_WARNING("The closer is part of the fire door's rated frame and stays on."))
		return TRUE
	if (!door_workable())
		to_chat(user, SPAN_WARNING("\The [src] is locked. Unlock or open it first."))
		return TRUE
	var/kind = door_closer
	user.visible_message(SPAN_NOTICE("[user] starts taking \the [door_fitting_name(kind)] off \the [src]."), SPAN_NOTICE("You start taking the [door_fitting_name(kind)] off."))
	if (!do_after(user, DOOR_FIT_TIME / 2, src))
		return TRUE
	if (QDELETED(src) || door_closer != kind || user.get_active_hand() != W || !door_workable())
		return TRUE
	door_closer = null
	close_token++
	if (door_hold)
		door_hold.release(TRUE)
	var/fitting_type = door_fitting_item_type(kind)
	if (fitting_type)
		var/obj/item/I = new fitting_type(get_turf(user))
		machine_set_slot_wear(I, "spring", door_closer_wear)
		user.put_in_hands(I)
	door_closer_wear = 0
	if (door_wedge)
		pull_door_wedge(null)
	playsound(get_turf(src), 'sound/items/Screwdriver.ogg', 60, TRUE)
	to_chat(user, SPAN_NOTICE("You take the [door_fitting_name(kind)] off."))
	update_fitting_overlays()
	return TRUE

// Sheets a whole door is worth: double doors take twice the material.
/// Sheets of material a door of this type is made from: 10 for double doors, else 5.
/obj/structure/simple_door/proc/door_material_sheets()
	return findtext("[type]", "doubledoor") ? 10 : 5

/// Sheets refunded when the door is taken down: three quarters, scaled by its remaining health.
/obj/structure/simple_door/proc/door_take_down_refund()
	var/health_share = initial_health > 0 ? clamp(health / initial_health, 0, 1) : 1
	return max(1, round(door_material_sheets() * 0.75 * health_share))

/obj/structure/simple_door/proc/drop_dismantled_door_material(turf/site, material/M, units)
	for (var/i in 1 to units)
		M.place_sheet(site)

/// user takes the door down with W from its inside, refunding material and returning its fittings.
/obj/structure/simple_door/proc/take_down_door(obj/item/W, mob/living/human/user)
	if (!door_workable())
		to_chat(user, SPAN_WARNING("\The [src] is locked. Unlock it before taking it down."))
		return TRUE
	var/material/M = door_material_datum()
	if (membership_door() || istype(src, /obj/structure/simple_door/blast) || !M)
		to_chat(user, SPAN_WARNING("\The [src] can't be taken down by hand."))
		return TRUE
	var/inner = door_inner_side()
	if (inner && door_side_of(user) != inner)
		to_chat(user, SPAN_WARNING("The hinges of \the [src] are on the inside. From out here you would have to break it down."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts taking \the [src] off its hinges."), SPAN_NOTICE("You start taking the door down."))
	if (!do_after(user, DOOR_TAKE_DOWN_TIME, src))
		return TRUE
	if (QDELETED(src) || user.get_active_hand() != W || !door_workable() || (inner && door_side_of(user) != inner))
		return TRUE
	var/turf/T = get_turf(src)
	var/sheets = door_take_down_refund()
	drop_dismantled_door_material(T, M, sheets)
	if (door_closer)
		var/fitting_type = door_fitting_item_type(door_closer)
		if (fitting_type)
			var/obj/item/I = new fitting_type(T)
			machine_set_slot_wear(I, "spring", door_closer_wear)
		door_closer = null
		door_closer_wear = 0
	if (door_wedge)
		pull_door_wedge(null)
	if (door_lock)
		lock_to_item(door_lock, T)
		door_lock = null
	door_bar_parts_returned(T)
	fire_door_parts_returned(T)
	door_feature_parts_returned(T)
	user.visible_message(SPAN_NOTICE("[user] takes \the [src] down."), SPAN_NOTICE("You take the door down and salvage [sheets] sheets."))
	qdel(src)
	return TRUE

// A smashed or burnt door drops its wedge; its closer is wrecked with it.
/// When the door is destroyed, drops its bars, holds, wedge and other fittings on its turf.
/obj/structure/simple_door/proc/door_fittings_destroyed()
	close_token++
	door_bars_destroyed()
	if (door_hold)
		door_hold.release(TRUE)
	if (door_wedge)
		var/turf/T = get_turf(src)
		if (T)
			if (door_wedge == "iron")
				new /obj/item/door_wedge/iron(T)
			else
				new /obj/item/door_wedge(T)
		door_wedge = null

#undef DOOR_CLOSER_COUNTERWEIGHT
#undef DOOR_CLOSER_SPRING
#undef DOOR_CLOSER_HYDRAULIC
#undef DOOR_CLOSER_SPRING_HINGE
#undef DOOR_HYDRAULIC_MIN
#undef DOOR_HYDRAULIC_MAX
#undef DOOR_BLOCKED_RETRY
#undef DOOR_FIT_TIME
#undef DOOR_TAKE_DOWN_TIME
