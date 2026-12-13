// Manual telephone exchange: a switchboard an operator works by hand.
//
// A telephone dials only phones on its own pole line. A switchboard stands
// within two tiles of the poles of one or more pole lines and has a number of
// its own, so anyone on those lines can ring the operator. The operator
// answers like any telephone, hears who is wanted, then uses Patch Through:
// the board rings that number on any pole line it stands by, and when the far
// phone is picked up the board joins the two callers and frees itself.
//
// This is the circuit-switched era of the network plan: a person makes each
// connection. Nothing ticks and nothing is registered globally: a patch walks
// the pole lines once (utility_line_stations) and then watches the far phone
// for a short while.
#define EXCHANGE_PATCH_WAIT (20 SECONDS)
#define EXCHANGE_PATCH_POLL (1 SECONDS)

/obj/item/weapon/telephone/switchboard
	name = "telephone switchboard"
	desc = "A cabinet of jacks and patch cords. Stand it by the poles of one or more phone lines: callers ring its number, and the operator patches them through to a phone on any of those lines."
	icon = 'icons/obj/network_routing.dmi'
	icon_state = "switchboard"
	anchored = TRUE
	density = TRUE
	w_class = ITEM_SIZE_HUGE
	// The caller waiting while the board rings the far phone.
	var/tmp/obj/item/weapon/telephone/held_caller = null
	// The far phone being rung, and when the board stops waiting for it.
	var/tmp/obj/item/weapon/telephone/patch_target = null
	var/tmp/patch_deadline = 0

/obj/item/weapon/telephone/switchboard/New()
	..()
	desc = "A cabinet of jacks and patch cords. Callers on the phone lines beside it ring its number, [phonenumber], and the operator patches them through to a phone on any of those lines."

/obj/item/weapon/telephone/switchboard/update_icon()
	icon_state = (ringing || connected) ? "switchboard_lit" : "switchboard"

/obj/item/weapon/telephone/switchboard/ringproc(origin, obj/item/weapon/telephone/ocall)
	..()
	update_icon()

/obj/item/weapon/telephone/switchboard/attack_hand(mob/living/human/H)
	if (ishuman(H))
		attack_self(H)
		update_icon()
		return
	return ..()

/obj/item/weapon/telephone/switchboard/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		anchored = !anchored
		to_chat(H, "You [anchored ? "fasten" : "unfasten"] \the [src].")
		return
	return ..()

/obj/item/weapon/telephone/switchboard/AltClick(mob/user)
	if (ishuman(user) && in_range(src, user))
		patch_through(user)
		return
	return ..()

/obj/item/weapon/telephone/switchboard/verb/patch_verb()
	set name = "Patch Through"
	set category = null
	set src in view(1)
	patch_through(usr)

/obj/item/weapon/telephone/switchboard/examine(mob/user)
	..()
	to_chat(user, "Its number is [phonenumber]. It serves [exchange_phones().len] other phone\s on the lines beside it.")
	if (held_caller)
		to_chat(user, "A caller is holding while it rings [patch_target ? patch_target.phonenumber : "a line"].")
	else if (connected && origincall)
		to_chat(user, "A caller from [origincall.phonenumber] is on the line. Alt-click or use Patch Through to put them through.")

/// Returns the telephones on the pole lines this switchboard stands by, itself left out.
/obj/item/weapon/telephone/switchboard/proc/exchange_phones()
	return anchored ? utility_line_stations(src, /obj/item/weapon/telephone) : list()

/// Returns the telephone with number on this switchboard's lines, or null.
/obj/item/weapon/telephone/switchboard/proc/exchange_find(number)
	for (var/obj/item/weapon/telephone/T in exchange_phones())
		if (!QDELETED(T) && T.phonenumber == number && T != src)
			return T
	return null

/// Asks operator for a number and rings it for the caller on the line. Returns a message, also told to operator.
/obj/item/weapon/telephone/switchboard/proc/patch_through(mob/living/human/operator)
	if (!ishuman(operator) || operator.stat != CONSCIOUS || !in_range(src, operator) || !operator.can_use_hands())
		return ""
	if (held_caller)
		return exchange_tell(operator, "A call is already being put through.")
	if (!connected || !origincall || QDELETED(origincall))
		return exchange_tell(operator, "No caller is on the line. Answer a call first.")
	var/input = player_input(operator, "Put the caller through to which number? (4 digits)", name, null, "num", null, TRUE)
	if (!input || QDELETED(src) || !in_range(src, operator) || !connected || !origincall)
		return ""
	return patch_to(round(input), operator)

/// Rings number for the caller on the line. Returns a message, also told to operator when given.
/obj/item/weapon/telephone/switchboard/proc/patch_to(number, mob/operator = null)
	if (held_caller)
		return exchange_tell(operator, "A call is already being put through.")
	var/obj/item/weapon/telephone/line_caller = origincall
	if (!connected || !line_caller || QDELETED(line_caller))
		return exchange_tell(operator, "No caller is on the line.")
	if (number == line_caller.phonenumber || number == phonenumber)
		return exchange_tell(operator, "That is the caller's own line.")
	var/obj/item/weapon/telephone/target = exchange_find(number)
	if (!target)
		return exchange_tell(operator, "No phone at [number] is on the lines this board serves.")
	if (target.ringing || target.connected)
		return exchange_tell(operator, "The line at [number] is busy.")
	held_caller = line_caller
	patch_target = target
	patch_deadline = world.time + EXCHANGE_PATCH_WAIT
	exchange_say_to(line_caller, "The operator is putting you through to [number].")
	target.ringproc(phonenumber, src)
	addtimer(CALLBACK(src, PROC_REF(check_patch)), EXCHANGE_PATCH_POLL)
	update_icon()
	return exchange_tell(operator, "Ringing [number] for the caller.")

/// Joins the holding caller to the far phone once it answers, or gives up when it does not.
/obj/item/weapon/telephone/switchboard/proc/check_patch()
	if (QDELETED(src) || !held_caller)
		return
	var/obj/item/weapon/telephone/line_caller = held_caller
	var/obj/item/weapon/telephone/target = patch_target
	// The caller hung up while holding.
	if (QDELETED(line_caller) || !line_caller.connected || (line_caller.origincall != src && line_caller.origincall != null))
		if (target && !QDELETED(target) && target.origincall == src)
			target.ringing = FALSE
			if (target.connected)
				exchange_say_to(target, "The line goes dead.")
			target.connected = FALSE
			target.origincall = null
		end_patch()
		return
	if (target && !QDELETED(target) && target.connected && target.origincall == src)
		line_caller.origincall = target
		line_caller.connected = target.phonenumber
		line_caller.ringing = FALSE
		target.origincall = line_caller
		target.connected = line_caller.phonenumber
		exchange_say_to(line_caller, "You are put through to [target.phonenumber].")
		exchange_say_to(target, "The operator puts through a call from [line_caller.phonenumber].")
		connected = FALSE
		origincall = null
		end_patch()
		return
	if (world.time >= patch_deadline || !target || QDELETED(target) || !target.ringing)
		exchange_say_to(line_caller, "Nobody picked up at [target ? target.phonenumber : "that number"]. The operator is back on the line.")
		if (target && !QDELETED(target) && target.origincall == src && !target.connected)
			target.ringing = FALSE
			target.origincall = null
		origincall = line_caller
		connected = line_caller.phonenumber
		held_caller = null
		patch_target = null
		update_icon()
		return
	addtimer(CALLBACK(src, PROC_REF(check_patch)), EXCHANGE_PATCH_POLL)

/// Clears the patch in progress and frees the board.
/obj/item/weapon/telephone/switchboard/proc/end_patch()
	held_caller = null
	patch_target = null
	patch_deadline = 0
	ringing = FALSE
	update_icon()

/// Tells operator text from the board when there is one, and returns text.
/obj/item/weapon/telephone/switchboard/proc/exchange_tell(mob/operator, text)
	if (operator)
		to_chat(operator, "<b><font size=2 color=#FFAE19>\icon[src] [src]:</b> </font>[text]")
	return text

/// Shows text from phone P to whoever holds or stands by it.
/obj/item/weapon/telephone/switchboard/proc/exchange_say_to(obj/item/weapon/telephone/P, text)
	if (!P || QDELETED(P))
		return
	if (ishuman(P.loc))
		to_chat(P.loc, "<b><font size=2 color=#FFAE19>\icon[P] [P]:</b> </font>[text]")
	else
		P.visible_message("<b><font size=2 color=#FFAE19>\icon[P] [P]:</b> </font>[text]")

/obj/item/weapon/telephone/switchboard/Destroy()
	if (held_caller && !QDELETED(held_caller) && held_caller.origincall == src)
		held_caller.connected = FALSE
		held_caller.origincall = null
	held_caller = null
	patch_target = null
	return ..()

#undef EXCHANGE_PATCH_WAIT
#undef EXCHANGE_PATCH_POLL
