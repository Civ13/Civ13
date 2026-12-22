// ============================================================
// Gun ports, barred gates and cargo hatches (docs/vessel-entries.md, phase 4)
// ------------------------------------------------------------
// A gun port is a gate in her side the full height of a deck, for the side of
// a deck with another deck above it. Shut, it is a wall: nobody climbs over
// it and shots do not pass. Open, her guns fire through it and anyone, crew
// or boarder from a boat or the water, comes through it.
//
// Every gate in her side (gangways and gun ports) can be barred from aboard
// her. A barred gate does not open from outside her: someone there can only
// hammer on it for her crew to hear. Unbar it from aboard to open it.
//
// An open gun port on a deck that is awash ships water, HULL_PORT_PER_MINUTE
// for each, until it is shut (step_ports(), called by the ledger's step).
//
// A cargo hatch stands on her main deck over her hold. Open, crates and
// people go down through it to the hold below; shut, it is deck.
// ============================================================

#define HULL_PORT_PER_MINUTE 4
#define HULL_PORT_KNOCK_COOLDOWN (5 SECONDS)
#define HULL_HATCH_LOWER_TIME (3 SECONDS)

/obj/structure/railing/built/gunwale
	// Gates only: TRUE while barred from aboard.
	var/barred = FALSE
	var/tmp/last_knock = -1000

// TRUE when user stands aboard the craft this piece is part of.
/// Returns TRUE when user stands on the gunwale or aboard the same craft.
/obj/structure/railing/built/gunwale/proc/user_aboard(mob/user)
	var/turf/here = get_turf(user)
	if (!here)
		return FALSE
	if (here == get_turf(src))
		return TRUE
	var/datum/craft/C = craft_holding(get_turf(src))
	return C && craft_holding(here) == C

/obj/structure/railing/built/gunwale/attack_hand(mob/user)
	if (gate && ishuman(user) && Adjacent(user) && user.a_intent != I_GRAB && user.a_intent != I_HARM)
		var/mob/living/human/H = user
		if (H.travel_held())
			return TRUE
		if (barred)
			if (user_aboard(user))
				to_chat(user, SPAN_WARNING("\The [src] is barred. Unbar it first (right-click it)."))
			else
				gate_knock(user)
			return TRUE
	return ..()

/// Handles knocking on a barred gate: warns the crew, with a cooldown. Returns TRUE when the knock was sounded.
/obj/structure/railing/built/gunwale/proc/gate_knock(mob/user)
	to_chat(user, SPAN_WARNING("\The [src] is barred from inside. You hammer on it for her crew."))
	if (world.time < last_knock + HULL_PORT_KNOCK_COOLDOWN)
		return FALSE
	last_knock = world.time
	playsound(loc, 'sound/effects/clang.ogg', 50)
	var/datum/craft/C = craft_holding(get_turf(src))
	if (C)
		C.crew_message(SPAN_WARNING("Someone hammers on \the [src]."))
	return TRUE

// Bars a shut gate or unbars it. Only from aboard.
/// Bars or unbars the gate according to state. Returns FALSE when it cannot be changed.
/obj/structure/railing/built/gunwale/proc/set_barred(state, mob/user)
	if (!gate)
		return FALSE
	if (state && gate_open)
		if (user)
			to_chat(user, SPAN_WARNING("Shut \the [src] first."))
		return FALSE
	barred = !!state
	playsound(loc, 'sound/effects/door_lock_unlock.ogg', 40)
	if (user)
		user.visible_message(SPAN_NOTICE("[user] [barred ? "bars" : "unbars"] \the [src]."))
	return TRUE

/obj/structure/railing/built/gunwale/verb/toggle_bar()
	set name = "Bar or Unbar"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || !gate || H.incapacitated() || !Adjacent(H))
		return
	if (!user_aboard(H))
		to_chat(H, SPAN_WARNING("You can only bar or unbar \the [src] from aboard her."))
		return
	set_barred(!barred, H)

/obj/structure/railing/built/gunwale/examine(mob/user)
	. = ..()
	if (gate && barred)
		to_chat(user, SPAN_NOTICE("It is barred from inside."))

// ---- Gun ports ----

/obj/structure/railing/built/gunwale/gun_port
	name = "wooden gun port"
	desc = "A full-height section of a ship's planked side with a hinged port lid. Open it to run out a gun or come aboard; shut and bar it against boarders and the sea."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "gunport_wood_gate"
	railing_style = "gunport_wood"
	gate = TRUE
	health = 200
	maxhealth = 200

/obj/structure/railing/built/gunwale/bulwark/gun_port
	name = "steel gun port"
	desc = "A full-height section of a ship's steel side with a hinged armoured port lid. Open it to run out a gun or come aboard; shut and bar it against boarders and the sea."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "gunport_steel_gate"
	railing_style = "gunport_steel"
	gate = TRUE
	health = 500
	maxhealth = 500

/// Returns TRUE when O is a gun port railing, plain or bulwark.
/proc/hull_gun_port(obj/O)
	return istype(O, /obj/structure/railing/built/gunwale/gun_port) || istype(O, /obj/structure/railing/built/gunwale/bulwark/gun_port)

// A shut port is a wall: shots do not pass and nobody climbs over it.
/obj/structure/railing/built/gunwale/gun_port/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (density && istype(mover, /obj/item/projectile) && get_dir(loc, target) == dir)
		return FALSE
	return ..()

/obj/structure/railing/built/gunwale/bulwark/gun_port/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (density && istype(mover, /obj/item/projectile) && get_dir(loc, target) == dir)
		return FALSE
	return ..()

/obj/structure/railing/built/gunwale/gun_port/CheckExit(atom/movable/O, target, exit_direction = null)
	if (density && istype(O, /obj/item/projectile) && get_dir(O.loc, target) == dir)
		return FALSE
	return ..()

/obj/structure/railing/built/gunwale/bulwark/gun_port/CheckExit(atom/movable/O, target, exit_direction = null)
	if (density && istype(O, /obj/item/projectile) && get_dir(O.loc, target) == dir)
		return FALSE
	return ..()

/obj/structure/railing/built/gunwale/gun_port/can_climb(mob/living/user, post_climb_check = 0)
	if (density)
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] is a wall when it is shut. Open it to go through."))
		return FALSE
	return ..()

/obj/structure/railing/built/gunwale/bulwark/gun_port/can_climb(mob/living/user, post_climb_check = 0)
	if (density)
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] is a wall when it is shut. Open it to go through."))
		return FALSE
	return ..()

// The cells of these with an open gun port, one entry per port.
/// Returns the list of turfs in cells that hold an open gun port.
/proc/hull_open_ports(list/cells)
	. = list()
	for (var/turf/T in cells)
		for (var/obj/structure/railing/built/gunwale/G in T) // any storey: ports on an upper deck stay above the water
			if (G.loc == T && G.storey_fitting <= 0 && G.gate_open && hull_gun_port(G))
				. += T

// Open ports on a deck that is awash ship water into their own compartment,
// past awash like a hole (the ledger's step).
/// Lets water in through open gun ports while the deck is awash, for the given seconds. Returns the number of open ports.
/datum/hull_ledger/proc/step_ports(seconds)
	if (!deck_awash())
		return 0
	var/list/ports = hull_open_ports(craft.body.cells())
	for (var/turf/T in ports)
		add_water(HULL_PORT_PER_MINUTE * seconds / 60, capacity(), T)
	return ports.len

// ---- The cargo hatch ----

// A hatch in her main deck over her hold (naval/below_deck.dm): a deck hatch
// straight down whose boards are battened over it. Open, people climb down
// and up through it, and crates and loose things dragged onto it are lowered
// into the hold.
/obj/structure/cargo_hatch
	parent_type = /obj/structure/loft_stairs/below_deck/hatch
	name = "cargo hatch"
	desc = "A hatch in a ship's main deck over her hold, its boards battened down. Open, crates and people go down through it to the hold."
	icon = 'icons/obj/vessel_openings.dmi'
	icon_state = "cargo_hatch"
	no_floor_text = "There is no hold floor under it."
	var/open = FALSE

/obj/structure/cargo_hatch/update_icon()
	icon_state = open ? "cargo_hatch_open" : "cargo_hatch"

/obj/structure/cargo_hatch/after_load()
	..()
	update_icon()

// The hold floor straight below, or null.
/// Returns the hold floor under the hatch, or null when there is none.
/obj/structure/cargo_hatch/proc/hold_below()
	return loft_at(get_turf(src), storey)

/// Opens or closes the hatch according to state.
/obj/structure/cargo_hatch/proc/set_open(state)
	open = !!state
	playsound(loc, 'sound/effects/lever.ogg', 40, TRUE)
	update_icon()

/obj/structure/cargo_hatch/climb_refusal(mob/living/human/H)
	if (!open)
		return "\The [src] is battened down. Open it first."
	return ..()

/obj/structure/cargo_hatch/descent_refusal(mob/living/human/H)
	if (!open)
		return "\The [src] is battened down over you."
	return ..()

/obj/structure/cargo_hatch/attack_hand(mob/living/human/H)
	if (!istype(H) || !Adjacent(H) || H.travel_held() || H.loft_floor)
		return ..()
	if (open && get_turf(H) == get_turf(src))
		H.loft_climb(src)
		return
	set_open(!open)
	H.visible_message(SPAN_NOTICE("[H] [open ? "knocks out the battens and opens" : "lays the boards back on and battens down"] \the [src]."))

// Lowers a crate or anything loose dragged onto the open hatch to the hold.
/// Lowers movable A through the hatch into the hold, with H doing the work if given. Returns TRUE on success.
/obj/structure/cargo_hatch/proc/lower(atom/movable/A, mob/living/human/H)
	if (!open || !hold_below() || A.anchored || ismob(A) || storey_of(A) == storey)
		return FALSE
	if (H)
		H.visible_message(SPAN_NOTICE("[H] lowers \the [A] down through \the [src]."))
		if (!do_after(H, HULL_HATCH_LOWER_TIME, src) || !open || !hold_below() || A.anchored || !A.Adjacent(src))
			return FALSE
	var/obj/item/I = A
	if (istype(I))
		// Arrive on the hold storey so a stack on the deck stays separate.
		I.loft_item_put_up(storey)
	A.forceMove(get_turf(src))
	if (istype(A, /obj/structure))
		var/obj/structure/S = A
		S.storey_fitting_put(storey)
	else if (!istype(I))
		return FALSE
	return TRUE

/obj/structure/cargo_hatch/MouseDrop_T(atom/movable/A, mob/living/human/H)
	if (!istype(H) || !istype(A) || !Adjacent(H) || H.travel_held())
		return ..()
	if (!open)
		to_chat(H, SPAN_WARNING("Open \the [src] first."))
		return
	lower(A, H)

/obj/structure/cargo_hatch/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("It is [open ? "open: drag crates onto it to lower them, or stand on it and click it to climb down" : "battened down"]."))

#undef HULL_PORT_PER_MINUTE
#undef HULL_PORT_KNOCK_COOLDOWN
#undef HULL_HATCH_LOWER_TIME
