// ============================================================
// Cable drum: laying subsea cable from a ship
// (underwater bases plan, step 5 follow-up)
// ------------------------------------------------------------
// A drum fitted to a ship's deck holds wound subsea cable. Switched to pay
// out over open sea, it lays the cable on the seabed straight below as she
// moves: each time she carries the drum to a new tile (craft/rigid_move.dm
// calls craft_carried on everything aboard) the run is drawn on from its last
// piece to the seabed under the drum, turning with her.
//
// A run starts where paying out began. If a subsea cable on the surface ends
// straight above, or a seabed cable has a loose end beside it, the run joins
// it. Paying out stops when the drum is empty, when she goes faster than
// half ahead (the cable would part), when she leaves the open sea or sails
// back over her own cable. Nothing about a run in progress is saved.
// ============================================================

#define SUBSEA_DRUM_CAPACITY 200
// Most seabed tiles one move may draw the run across before it parts.
#define SUBSEA_DRUM_MAX_GAP 4

/obj/structure/subsea_cable_drum
	name = "cable drum"
	desc = "A big powered drum for a ship's deck, wound with subsea cable. Over open sea it pays the cable out onto the seabed below as she sails, at slow or half ahead."
	icon = 'icons/obj/strait_booms.dmi'
	icon_state = "winch"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	// Pieces of subsea cable wound on.
	var/stored = 0
	var/tmp/paying = FALSE
	// The newest piece of the run and the way it was laid.
	var/tmp/obj/structure/cable/subsea/tail = null
	var/tmp/tail_dir = 0
	// Where the run begins, until the first piece is laid.
	var/tmp/turf/run_start = null

// The seabed straight below the drum, or null away from open sea.
/// Returns the seabed turf below the drum on the sea layer, or null if there is none.
/obj/structure/subsea_cable_drum/proc/seabed_below()
	var/turf/T = get_turf(src)
	// On the water storeys the bottom lies under the same tile (storey_sea_works.dm).
	if (sea_storey_diving_on())
		return sea_storey_seabed_cell(T)
	var/z = sea_layer_z()
	if (!T || !z || T.z != map.sea_layer_surface_z)
		return null
	var/turf/B = locate(T.x, T.y, z)
	return sea_layer_cell(B) ? B : null

// Why the drum cannot pay out now, or null.
/// Returns the reason the drum cannot pay out cable now, or null when it can.
/obj/structure/subsea_cable_drum/proc/pay_out_trouble()
	var/datum/craft/C = craft_at(get_turf(src))
	if (!C)
		return "It pays out only from a ship's deck."
	if (fish_craft_step(C) >= VESSEL_SPEED_FULL)
		return "She is going too fast: the cable would part. Ring slow or half ahead."
	return null

/// Starts paying out cable for user. Returns a refusal text, or null when it began.
/obj/structure/subsea_cable_drum/proc/start_paying(mob/user)
	if (paying)
		return "It is already paying out."
	if (stored < 1)
		return "There is no cable on the drum."
	var/why = pay_out_trouble()
	if (why)
		return why
	var/turf/B = seabed_below()
	if (!B)
		return "There is no open seabed below to lay cable on."
	paying = TRUE
	tail = null
	tail_dir = 0
	run_start = B
	return null

/// Stops paying out cable and announces reason. Returns TRUE if it was paying.
/obj/structure/subsea_cable_drum/proc/stop_paying(reason)
	if (!paying)
		return FALSE
	paying = FALSE
	tail = null
	tail_dir = 0
	run_start = null
	if (reason)
		visible_message(SPAN_NOTICE("\The [src]: [reason]"))
	return TRUE

// One piece of subsea cable on seabed tile N with ends a and b, or null.
/// Lays one subsea cable piece on turf N between end_a and end_b, using stored cable. Returns the piece, or null.
/obj/structure/subsea_cable_drum/proc/lay_piece(turf/N, end_a, end_b)
	var/storey = lay_storey(N)
	if (stored < 1 || !cable_endpoints_available(N, end_a, end_b, null, storey))
		return null
	var/obj/structure/cable/subsea/C = new(N)
	if (storey)
		C.storey_fitting_put(storey)
	C.set_cable_shape(end_a, end_b)
	stored--
	C.link_end_neighbors()
	C.rebuild_supply()
	C.cable_laid(null)
	return C

/// Returns the storey a piece of the run lies on at N: the bottom storey on the water storeys, 0 on the sea layer.
/obj/structure/subsea_cable_drum/proc/lay_storey(turf/N)
	return sea_storey_diving_on() ? sea_seabed_storey(N) : 0

/// Returns TRUE when N is open seabed the run may cross.
/obj/structure/subsea_cable_drum/proc/seabed_cell(turf/N)
	return sea_storey_diving_on() ? !!sea_storey_seabed_cell(N) : sea_layer_cell(N)

// Points the run's newest piece along d, laying the run's first piece if
// there is none yet. FALSE when the run cannot go that way.
/// Lays or extends the cable run so it turns toward direction d. Returns TRUE on success.
/obj/structure/subsea_cable_drum/proc/bend_tail(d)
	if (!tail)
		// The first piece continues a loose end beside it, if there is one.
		var/from = cable_reverse_dir(d)
		for (var/side in list(cable_reverse_dir(d), turn(d, 90), turn(d, -90)))
			if (cable_loose_end_toward(run_start, side, null, lay_storey(run_start)))
				from = side
				break
		tail = lay_piece(run_start, from, d)
		tail_dir = d
		return !!tail
	if (d == tail_dir)
		return TRUE
	var/list/ends = tail.cable_ends()
	var/back = 0
	for (var/e in ends)
		if (e != tail_dir)
			back = e
	if (!back || d == back)
		return FALSE
	for (var/obj/structure/cable/other in tail.loc)
		if (other != tail && !QDELETED(other) && storey_of(other) == storey_of(tail) && (d in other.cable_ends()))
			return FALSE
	// The old forward end lay loose; anything that met it is let go.
	var/turf/ahead = get_step(tail, tail_dir)
	for (var/obj/structure/cable/N in tail.connections.Copy())
		if (N.loc == ahead)
			tail.cut_link(N)
	tail.set_cable_shape(back, d)
	tail_dir = d
	tail.link_end_neighbors()
	return TRUE

// Draws the run on to seabed tile B. Returns how many pieces were laid.
/// Lays cable along the run up to seabed turf B. Returns how many pieces were laid.
/obj/structure/subsea_cable_drum/proc/lay_to(turf/B)
	. = 0
	if (!paying || !B)
		return
	if (tail && QDELETED(tail))
		// The run's end was taken up under her: a new run starts here.
		tail = null
		tail_dir = 0
		run_start = B
		return
	var/turf/P = tail ? get_turf(tail) : run_start
	if (!P || P == B)
		return
	if (P.z != B.z || get_dist(P, B) > SUBSEA_DRUM_MAX_GAP)
		// She swung too far at once: the run ends and a new one begins here.
		tail = null
		tail_dir = 0
		run_start = B
		visible_message(SPAN_WARNING("The cable snatches taut and parts as she swings. \The [src] starts a new run."))
		return
	while (P != B)
		if (stored < 1)
			stop_paying("The drum runs out of cable.")
			return
		var/d = get_dir(P, B)
		if (d & (d - 1))
			// Diagonal: go along the longer side first.
			if (abs(B.x - P.x) >= abs(B.y - P.y))
				d = B.x > P.x ? EAST : WEST
			else
				d = B.y > P.y ? NORTH : SOUTH
		var/turf/N = get_step(P, d)
		if (!seabed_cell(N))
			stop_paying("The seabed ahead is not open sea. The run ends here.")
			return
		if (!bend_tail(d))
			stop_paying(tail ? "She has turned back over her own cable. The run ends here." : "Another cable lies where the run would start.")
			return
		var/obj/structure/cable/subsea/C = lay_piece(N, cable_reverse_dir(d), d)
		if (!C)
			stop_paying(stored < 1 ? "The drum runs out of cable." : "Another cable lies across her track. The run ends here.")
			return
		tail = C
		tail_dir = d
		P = N
		.++
	if (stored < 1)
		stop_paying("The drum runs out of cable.")

// One step of paying out, after she has carried the drum somewhere new.
/// Performs one step of paying out below the ship. Returns how many pieces were laid.
/obj/structure/subsea_cable_drum/proc/pay_out_step()
	if (!paying)
		return 0
	var/why = pay_out_trouble()
	if (why)
		stop_paying(why)
		return 0
	var/turf/B = seabed_below()
	if (!B)
		stop_paying("She has left the open sea. The run ends here.")
		return 0
	return lay_to(B)

/obj/structure/subsea_cable_drum/craft_carried(list/aboard)
	..()
	if (paying)
		pay_out_step()

/obj/structure/subsea_cable_drum/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("[stored] of [SUBSEA_DRUM_CAPACITY] pieces of subsea cable are wound on.[paying ? " It is paying out." : ""]"))

/obj/structure/subsea_cable_drum/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil/subsea))
		var/obj/item/stack/cable_coil/subsea/CC = W
		var/take = min(CC.amount, SUBSEA_DRUM_CAPACITY - stored)
		if (take < 1)
			to_chat(user, SPAN_WARNING("The drum is full."))
			return
		CC.use(take)
		stored += take
		to_chat(user, SPAN_NOTICE("You wind [take] pieces of subsea cable onto \the [src]. It holds [stored]."))
		return
	return ..()

/obj/structure/subsea_cable_drum/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	var/list/choices = list(paying ? "Stop paying out" : "Pay out")
	if (!paying && stored > 0)
		choices += "Take cable off"
	choices += "Cancel"
	var/choice = WWinput(H, "[stored] pieces of subsea cable are wound on.", name, "Cancel", choices)
	if (choice == "Cancel" || !within_reach(H, src) || H.stat != CONSCIOUS)
		return
	switch (choice)
		if ("Pay out")
			var/why = start_paying(H)
			if (why)
				to_chat(H, SPAN_WARNING(why))
				return
			H.visible_message(SPAN_NOTICE("[H] sets \the [src] to pay out."), SPAN_NOTICE("You set the drum to pay out. Keep her at slow or half ahead and it lays cable on the seabed below as she goes."))
		if ("Stop paying out")
			stop_paying()
			to_chat(H, SPAN_NOTICE("You brake the drum. The run ends here."))
		if ("Take cable off")
			if (paying || stored < 1)
				return
			var/obj/item/stack/cable_coil/subsea/CC = new(get_turf(src))
			CC.amount = min(stored, CC.max_amount)
			stored -= CC.amount
			CC.update_icon()
			H.put_in_hands(CC)
			to_chat(H, SPAN_NOTICE("You take [CC.amount] pieces of subsea cable off the drum."))

#undef SUBSEA_DRUM_CAPACITY
#undef SUBSEA_DRUM_MAX_GAP
