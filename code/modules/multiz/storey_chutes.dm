// Trash chutes, laundry chutes and dumbwaiters between the storeys of a house
// (loft_storeys.dm). All three work on one tile: the shaft runs straight down
// through the floors of that tile, so nothing needs laying between storeys.
//
// Chutes
//   - A chute hatch is built on a storey, as any fitting (storey_fittings.dm).
//     Click it with something in hand to drop it down.
//   - What goes down lands in the chute bin or laundry hamper of its kind on the
//     highest storey under the hatch on that tile. With no bin there, or a full
//     or open one, it lands on the floor of that storey; with no bin at all, on
//     the lowest floor under the hatch (the ground, or a cellar).
//   - A laundry chute takes only clothes, towels and bedsheets. Neither takes
//     anything bigger than a normal-sized item or anything alive.
// Dumbwaiters
//   - A dumbwaiter hatch on each storey of one tile shares one small car on a
//     rope. Only the hatch where the car is opens; its things ride with it.
//   - Click a hatch where the car isn't to haul it there. Alt-click the hatch
//     where it is (or use Send Dumbwaiter) to send it, shut, to another hatch.
//   - The car only carries things, never people. Taking down the hatch with the
//     car spills what is in it and hands the car to another hatch.

#define CHUTE_KIND_TRASH "trash"
#define CHUTE_KIND_LAUNDRY "laundry"

/// A short name for storey s, as players see it: the ground floor, a storey up, a cellar.
/proc/chute_storey_name(s)
	if (!s)
		return "the ground floor"
	if (s > 0)
		return s == 1 ? "the storey above the ground" : "storey [s] above the ground"
	return s == -1 ? "the cellar" : "cellar level [-s]"

//////// Chute hatches ////////

/obj/structure/chute_inlet
	name = "trash chute"
	desc = "A hatch over a chute that drops rubbish to a bin at the bottom. Click it with something in hand to drop it down."
	icon = 'icons/obj/storey_chutes.dmi'
	icon_state = "trash_chute"
	anchored = TRUE
	density = FALSE
	not_disassemblable = FALSE
	layer = 3.01
	var/chute_kind = CHUTE_KIND_TRASH
	var/max_w_class = ITEM_SIZE_NORMAL

/obj/structure/chute_inlet/iron
	name = "iron trash chute"
	icon_state = "trash_chute_iron"
	flammable = FALSE
	dismantle_wood_fallback = FALSE

/obj/structure/chute_inlet/laundry
	name = "laundry chute"
	desc = "A hatch over a chute that drops dirty clothes and linen to a hamper at the bottom. Click it with laundry in hand to drop it down."
	icon_state = "laundry_chute"
	chute_kind = CHUTE_KIND_LAUNDRY

/// Returns why I can't go down this chute, or null.
/obj/structure/chute_inlet/proc/chute_refusal(obj/item/I)
	if (!istype(I) || I.anchored)
		return "That can't go down the chute."
	if (istype(I, /obj/item/weapon/grab) || I.nodrop)
		return "You can't let go of that."
	for (var/mob/living/M in I)
		return "Something alive is in \the [I]."
	if (I.w_class > max_w_class)
		return "\The [I] is too big for the chute."
	if (chute_kind == CHUTE_KIND_LAUNDRY && !chute_is_laundry(I))
		return "Only clothes and linen go down a laundry chute."
	return null

/// Returns TRUE when I is laundry: clothes, towels or bedsheets.
/proc/chute_is_laundry(obj/item/I)
	return istype(I, /obj/item/clothing) || istype(I, /obj/item/weapon/bedsheet)

/// Returns the bin of this chute's kind on the highest storey under the hatch on its tile, or null.
/obj/structure/chute_inlet/proc/chute_bin()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/obj/structure/closet/crate/chute_bin/best = null
	for (var/obj/structure/closet/crate/chute_bin/B in T) // any storey: the storey is checked below
		if (QDELETED(B) || B.chute_kind != chute_kind || B.storey_fitting >= storey_fitting)
			continue
		if (!best || B.storey_fitting > best.storey_fitting)
			best = B
	return best

/// Returns the lowest storey with a floor under the hatch on its tile, or null when there is none.
/obj/structure/chute_inlet/proc/chute_bottom()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	. = storey_fitting > 0 ? 0 : null
	for (var/obj/structure/loft/P in T)
		if (QDELETED(P) || P.blocks || P.storey >= storey_fitting)
			continue
		if (isnull(.) || P.storey < .)
			. = P.storey

/obj/structure/chute_inlet/examine(mob/user)
	..()
	var/obj/structure/closet/crate/chute_bin/B = chute_bin()
	if (B)
		to_chat(user, "It drops down to \a [B] on [chute_storey_name(B.storey_fitting)].")
		return
	var/bottom = chute_bottom()
	if (isnull(bottom))
		to_chat(user, "There is nowhere under it for anything to fall.")
	else
		to_chat(user, "Nothing waits at the bottom: things fall onto the floor of [chute_storey_name(bottom)].")

/obj/structure/chute_inlet/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_HAMMER) || is_tool(W, TOOL_WRENCH))
		return ..()
	chute_drop(W, user)
	return TRUE

/// user drops I down this chute. Returns TRUE when it went down.
/obj/structure/chute_inlet/proc/chute_drop(obj/item/I, mob/living/user)
	if (!istype(user) || !I)
		return FALSE
	var/refusal = chute_refusal(I)
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return FALSE
	var/obj/structure/closet/crate/chute_bin/B = chute_bin()
	var/bottom = B ? B.storey_fitting : chute_bottom()
	if (isnull(bottom))
		to_chat(user, SPAN_WARNING("There is nowhere under \the [src] for anything to fall."))
		return FALSE
	var/into_bin = B && !B.opened && closet_item_count(B) < B.storagecap
	if (!user.transfer_held_item_to(I, into_bin ? B : get_turf(src)))
		return FALSE
	if (!into_bin)
		chute_land(I, bottom)
	playsound(src, 'sound/effects/ladder.ogg', 25, TRUE)
	to_chat(user, SPAN_NOTICE("You drop \the [I] down \the [src]."))
	add_fingerprint(user)
	return TRUE

/// Lays I, fallen down a chute, on the floor of storey s on its tile.
/proc/chute_land(obj/item/I, s)
	if (!I || !isturf(I.loc))
		return
	if (s)
		I.loft_item_put_up(s)
	else
		I.loft_item_lift()

//////// Bins at the bottom ////////

/obj/structure/closet/crate/chute_bin
	name = "chute bin"
	desc = "A big wooden bin that catches what comes down a trash chute."
	icon = 'icons/obj/storey_chutes.dmi'
	icon_state = "chute_bin"
	icon_closed = "chute_bin"
	icon_opened = "chute_bin_open"
	climbable = FALSE
	store_mobs = FALSE
	storagecap = 30
	not_disassemblable = FALSE
	var/chute_kind = CHUTE_KIND_TRASH

/obj/structure/closet/crate/chute_bin/iron
	name = "iron chute bin"
	desc = "A riveted iron bin that catches what comes down a trash chute."
	icon_state = "chute_bin_iron"
	icon_closed = "chute_bin_iron"
	icon_opened = "chute_bin_iron_open"
	flammable = FALSE
	dismantle_wood_fallback = FALSE

/obj/structure/closet/crate/chute_bin/laundry
	name = "laundry hamper"
	desc = "A wicker hamper that catches what comes down a laundry chute."
	icon_state = "laundry_hamper"
	icon_closed = "laundry_hamper"
	icon_opened = "laundry_hamper_open"
	chute_kind = CHUTE_KIND_LAUNDRY

//////// Dumbwaiters ////////

/obj/structure/closet/crate/dumbwaiter
	name = "dumbwaiter"
	desc = "A small car on a rope, run between hatches on the storeys of one spot. Only the hatch where the car is opens."
	icon = 'icons/obj/storey_chutes.dmi'
	icon_state = "dumbwaiter"
	icon_closed = "dumbwaiter"
	icon_opened = "dumbwaiter_open"
	climbable = FALSE
	store_mobs = FALSE
	storagecap = 8
	not_disassemblable = FALSE
	layer = 3.01
	// TRUE at the one hatch of the shaft where the car is.
	var/has_car = FALSE
	var/tmp/dumbwaiter_busy = FALSE
	/// Its picture while the rope runs, or null.
	var/tmp/dumbwaiter_shows = null
	/// The car's way between this hatch and another while it is drawn there.
	var/tmp/datum/dumbwaiter_trip/dumbwaiter_trip = null

/obj/structure/closet/crate/dumbwaiter/persistence_runtime_var(key)
	return key == "dumbwaiter_busy" || key == "dumbwaiter_shows" || key == "dumbwaiter_trip" || ..()

/obj/structure/closet/crate/dumbwaiter/after_load()
	. = ..()
	update_icon() // it may have been saved with the rope running

/// Returns the dumbwaiter hatches sharing this one's shaft (its tile), this one included.
/obj/structure/closet/crate/dumbwaiter/proc/dumbwaiter_stations()
	. = list()
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/obj/structure/closet/crate/dumbwaiter/D in T) // any storey: a dumbwaiter stops at every storey of the tile
		if (!QDELETED(D))
			. += D

/// Returns the hatch where the shaft's car is. A shaft with no car yet (just built) puts it here.
/obj/structure/closet/crate/dumbwaiter/proc/dumbwaiter_car()
	if (has_car)
		return src
	for (var/obj/structure/closet/crate/dumbwaiter/D in dumbwaiter_stations())
		if (D.has_car)
			return D
	has_car = TRUE
	update_icon()
	return src

/obj/structure/closet/crate/dumbwaiter/update_icon()
	if (opened)
		icon_state = icon_opened
	else if (dumbwaiter_shows)
		icon_state = dumbwaiter_shows
	else
		icon_state = has_car ? icon_closed : "dumbwaiter_away"

/obj/structure/closet/crate/dumbwaiter/can_open()
	return dumbwaiter_car() == src && !dumbwaiter_busy

/obj/structure/closet/crate/dumbwaiter/examine(mob/user)
	..()
	var/obj/structure/closet/crate/dumbwaiter/car = dumbwaiter_car()
	if (car == src)
		to_chat(user, "The car is here. Alt-click to send it to another hatch.")
	else
		to_chat(user, "The car is at the hatch on [chute_storey_name(car.storey_fitting)]. Click to haul it here.")

/obj/structure/closet/crate/dumbwaiter/attack_hand(mob/user)
	if (dumbwaiter_car() != src)
		dumbwaiter_haul(dumbwaiter_car(), src, user)
		return
	..()
	update_icon()

/obj/structure/closet/crate/dumbwaiter/AltClick(mob/user)
	if (!ismob(user) || !within_reach(user, src) || user.incapacitated())
		return
	dumbwaiter_send_menu(user)

/obj/structure/closet/crate/dumbwaiter/verb/send_dumbwaiter()
	set src in oview(1)
	set category = null
	set name = "Send Dumbwaiter"
	if (!usr.canmove || usr.stat || usr.restrained() || !within_reach(usr, src))
		return
	dumbwaiter_send_menu(usr)

/// Asks user where to send the car from this hatch, and sends it.
/obj/structure/closet/crate/dumbwaiter/proc/dumbwaiter_send_menu(mob/user)
	if (dumbwaiter_car() != src)
		dumbwaiter_haul(dumbwaiter_car(), src, user)
		return
	var/list/choices = list()
	for (var/obj/structure/closet/crate/dumbwaiter/D in dumbwaiter_stations())
		if (D == src)
			continue
		var/label = capitalize(chute_storey_name(D.storey_fitting))
		while (choices[label])
			label = "[label]."
		choices[label] = D
	if (!length(choices))
		to_chat(user, SPAN_WARNING("There is no other hatch on this shaft. Build one on another storey of the same spot."))
		return
	var/obj/structure/closet/crate/dumbwaiter/target = null
	if (length(choices) == 1)
		target = choices[choices[1]]
	else
		var/choice = WWinput(user, "Send the car to which hatch?", "Dumbwaiter", choices[1], choices + "Cancel")
		if (!choice || choice == "Cancel" || !choices[choice])
			return
		target = choices[choice]
	dumbwaiter_haul(src, target, user)

// ---- What players see of a haul ----
//
// The car's things are at the hatch it left until it arrives. Meanwhile the car slides out of the one window and into the other,
// the rope runs at both, and a tilted view shows the car on its way (dumbwaiter_trip, free_view/hauling.dm).

#define DUMBWAITER_WINDOW 6 // deciseconds the car takes to go past a hatch's window

/datum/dumbwaiter_trip
	var/started = 0 // world.time when it began
	var/time = 1 // how long it takes, in deciseconds
	var/low = 0 // the storey of the lower hatch
	var/from = 0 // where it starts and
	var/to_ = 0 // where it ends, in storeys over that one

/datum/dumbwaiter_trip/New(storey, first, last, length)
	..()
	started = world.time
	time = max(length, 1)
	low = storey
	from = first
	to_ = last

/// Returns how many storeys over the lower hatch the car is in later deciseconds.
/datum/dumbwaiter_trip/proc/at(later = 0)
	return from + (to_ - from) * clamp((world.time - started + later) / time, 0, 1)

/// Shows state at this hatch while the car is on trip.
/obj/structure/closet/crate/dumbwaiter/proc/dumbwaiter_show(state, datum/dumbwaiter_trip/trip)
	if (dumbwaiter_trip != trip || QDELETED(src))
		return
	dumbwaiter_shows = state
	update_icon()

/// Has hatches here and dest show the car on its way from the one to the other, in length deciseconds. part: how much of the way it has behind it already.
/proc/dumbwaiter_runs(obj/structure/closet/crate/dumbwaiter/here, obj/structure/closet/crate/dumbwaiter/dest, length, part = 0)
	var/up = dest.storey_fitting > here.storey_fitting
	var/way = up ? "up" : "down"
	var/storeys = abs(dest.storey_fitting - here.storey_fitting)
	var/datum/dumbwaiter_trip/trip = new(min(here.storey_fitting, dest.storey_fitting), up ? storeys * part : storeys * (1 - part), up ? storeys : 0, length)
	here.dumbwaiter_trip = trip
	dest.dumbwaiter_trip = trip
	if (part)
		here.dumbwaiter_show("dumbwaiter_rope_[way]", trip)
	else
		here.dumbwaiter_show("dumbwaiter_leaves_[way]", trip)
		addtimer(CALLBACK(here, TYPE_PROC_REF(/obj/structure/closet/crate/dumbwaiter, dumbwaiter_show), "dumbwaiter_rope_[way]", trip), DUMBWAITER_WINDOW)
	dest.dumbwaiter_show("dumbwaiter_rope_[way]", trip)
	addtimer(CALLBACK(dest, TYPE_PROC_REF(/obj/structure/closet/crate/dumbwaiter, dumbwaiter_show), "dumbwaiter_comes_[way]", trip), max(1, length - DUMBWAITER_WINDOW))

/// Stops the rope of hatches here and dest.
/proc/dumbwaiter_rests(obj/structure/closet/crate/dumbwaiter/here, obj/structure/closet/crate/dumbwaiter/dest)
	for (var/obj/structure/closet/crate/dumbwaiter/D in list(here, dest))
		D.dumbwaiter_busy = FALSE
		D.dumbwaiter_shows = null
		D.dumbwaiter_trip = null
		if (!QDELETED(D))
			D.update_icon()

/// user hauls the car from hatch here to hatch dest on the same shaft. Returns TRUE when it arrived.
/proc/dumbwaiter_haul(obj/structure/closet/crate/dumbwaiter/here, obj/structure/closet/crate/dumbwaiter/dest, mob/user)
	if (!here || !dest || here == dest || QDELETED(here) || QDELETED(dest) || get_turf(here) != get_turf(dest))
		return FALSE
	if (here.dumbwaiter_busy || dest.dumbwaiter_busy)
		to_chat(user, SPAN_WARNING("The rope is already moving."))
		return FALSE
	if (here.opened)
		to_chat(user, SPAN_WARNING(user && storey_of(user) == here.storey_fitting ? "Shut the hatch first." : "The hatch on [chute_storey_name(here.storey_fitting)] is open, so the car won't move."))
		return FALSE
	var/atom/at = dest
	if (user && storey_of(user) == here.storey_fitting)
		at = here
	here.dumbwaiter_busy = TRUE
	dest.dumbwaiter_busy = TRUE
	if (user)
		to_chat(user, SPAN_NOTICE("You haul on the rope."))
	playsound(at, 'sound/effects/ladder.ogg', 30, TRUE)
	var/hauled = TRUE
	if (user)
		var/length = 10 + 10 * abs(dest.storey_fitting - here.storey_fitting)
		var/started = world.time
		dumbwaiter_runs(here, dest, length)
		hauled = do_after(user, length, at)
		var/part = min((world.time - started) / length, 1)
		if (!hauled && part && !QDELETED(here) && !QDELETED(dest))
			// They let go of the rope, and the car slides back.
			dumbwaiter_runs(dest, here, max(DUMBWAITER_WINDOW, length * part / 2), 1 - part)
			addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(dumbwaiter_rests), here, dest), max(DUMBWAITER_WINDOW, length * part / 2))
			return FALSE
	dumbwaiter_rests(here, dest)
	if (!hauled || QDELETED(here) || QDELETED(dest) || here.opened || !here.has_car)
		return FALSE
	for (var/obj/item/I in here)
		I.forceMove(dest)
	here.has_car = FALSE
	dest.has_car = TRUE
	here.update_icon()
	dest.update_icon()
	playsound(dest, 'sound/effects/deskbell.ogg', 30, TRUE)
	if (user)
		to_chat(user, SPAN_NOTICE("The car reaches the hatch on [chute_storey_name(dest.storey_fitting)]."))
	return TRUE

/obj/structure/closet/crate/dumbwaiter/Destroy()
	if (has_car)
		has_car = FALSE
		for (var/obj/item/I in src)
			I.forceMove(get_turf(src))
			storey_fitting_drop(src, I)
		for (var/obj/structure/closet/crate/dumbwaiter/D in dumbwaiter_stations())
			if (D != src)
				D.has_car = TRUE
				D.update_icon()
				break
	return ..()

#undef DUMBWAITER_WINDOW
#undef CHUTE_KIND_TRASH
#undef CHUTE_KIND_LAUNDRY
