// ============================================================
// The scuttling charge (Station Crew: Boarding Operatives)
// ------------------------------------------------------------
// Raiders drag it out of their boat, clamp it down beside the reactor core and
// arm it with the arming key (arming_key.dm). Armed, it counts down with the
// whole station told, and ticks where it stands. When it runs out the blast
// takes the reactor with it and the shift is over.
//
// The crew stop it with the key at once, or with ordinary tools: a crowbar
// takes the cover off and wirecutters cut the firing circuit. A stopped charge
// can be armed again, with its whole countdown, once a cut circuit is spliced.
// Raiders with no key can take the cover off and wire round the lock, which is
// slow work and gives the crew twice the time.
//
// An armed charge keeps the shift open: if the escape shuttle leaves first,
// the shift ends when the charge goes off or is stopped (station_shift.dm).
// ============================================================

#define CHARGE_FUSE (270 SECONDS) // the countdown when armed with the key
#define CHARGE_FUSE_WIRED (540 SECONDS) // the countdown when wired round the lock
#define CHARGE_CLAMP_TIME (10 SECONDS)
#define CHARGE_ARM_TIME (5 SECONDS)
#define CHARGE_KEY_DISARM_TIME (3 SECONDS)
#define CHARGE_COVER_TIME (15 SECONDS)
#define CHARGE_CUT_TIME (30 SECONDS)
#define CHARGE_SPLICE_TIME (20 SECONDS)
#define CHARGE_WIRE_TIME (90 SECONDS)
#define CHARGE_CABLE 5 // lengths of cable a splice or a bypass takes
#define CHARGE_LAST_MINUTE 60 // seconds left at which it ticks twice as fast
// How far the blast destroys, breaks and damages, in tiles. Each storey floor it passes takes two off.
#define CHARGE_BLAST_DEVASTATION 5
#define CHARGE_BLAST_HEAVY 8
#define CHARGE_BLAST_LIGHT 12
#define CHARGE_AFTERMATH (4 SECONDS) // from the blast to the end of the shift

/obj/structure/scuttling_charge
	name = "scuttling charge"
	desc = "A steel drum of explosive on four folding clamps, with a red key switch and a countdown display under a bolted cover. It is made to be clamped to a reactor."
	icon = 'icons/obj/structures/scuttling_charge.dmi'
	icon_state = "charge"
	density = TRUE
	anchored = FALSE
	flammable = FALSE
	var/armed = FALSE
	var/cover_open = FALSE
	var/cut = FALSE // the firing circuit is cut
	var/tmp/goes_off_at = 0
	var/tmp/tick_timer = null
	var/tmp/last_call = 0 // seconds left at the last station-wide warning
	var/tmp/gone_off = FALSE

/obj/structure/scuttling_charge/persistence_runtime_var(key)
	return (key in list("armed", "goes_off_at", "tick_timer", "last_call", "gone_off")) || ..(key)

/obj/structure/scuttling_charge/Destroy()
	var/was_armed = armed
	stand_down()
	if (was_armed) // removed while counting down, not gone off
		scuttling_charge_stopped()
	return ..()

/// The armed scuttling charges.
/proc/armed_scuttling_charges()
	var/static/list/charges = null
	if (!charges)
		charges = list()
	return charges

/// TRUE while a scuttling charge is counting down.
/proc/scuttling_charge_armed()
	return armed_scuttling_charges().len > 0

/obj/structure/scuttling_charge/update_icon()
	overlays.Cut()
	icon_state = armed ? "charge_armed" : (anchored ? "charge_clamped" : "charge")
	if (cover_open)
		overlays += image(icon, cut ? "wires_cut" : "wires")
	maptext = armed ? "<span style='font-family: \"Small Fonts\"; font-size: 6px; color: #ff6a50; -dm-text-outline: 1px black; text-align: center'>[clock()]</span>" : null
	maptext_y = 26

/// Returns the time left on the countdown as minutes:seconds.
/obj/structure/scuttling_charge/proc/clock()
	var/seconds = seconds_left()
	var/s = seconds % 60
	return "[round(seconds / 60)]:[s < 10 ? "0" : ""][s]"

/// Returns the seconds left on the countdown, or 0.
/obj/structure/scuttling_charge/proc/seconds_left()
	return armed ? max(0, round((goes_off_at - world.time) / 10)) : 0

/obj/structure/scuttling_charge/examine(mob/user, distance)
	..()
	if (armed)
		to_chat(user, SPAN_DANGER("It is armed. The display reads [clock()]."))
		to_chat(user, SPAN_NOTICE(cover_open ? "The arming key stops it, or cut the circuit under the open cover with wirecutters." : "The arming key stops it. Without the key, take the cover off with a crowbar and cut the circuit with wirecutters."))
		return
	if (!anchored)
		to_chat(user, SPAN_NOTICE("Drag it beside the reactor core and use an empty hand on it to clamp it down."))
		return
	to_chat(user, SPAN_NOTICE("It is clamped to the deck and not armed. An empty hand lets the clamps go."))
	if (cut)
		to_chat(user, SPAN_NOTICE("Its firing circuit is cut. Splice it with cable before arming it."))
	else if (cover_open)
		to_chat(user, SPAN_NOTICE("The arming key arms it, or wire round the lock with cable."))
	else
		to_chat(user, SPAN_NOTICE("The arming key arms it. Without the key, take the cover off with a crowbar and wire round the lock with cable."))

// ---------------------------------------------------------------- the reactor

/// Returns a reactor core on level z, or null.
/proc/scuttling_reactor(z)
	for (var/obj/structure/reactor_core/R in processing_objects)
		if (!QDELETED(R) && R.z == z)
			return R
	return null

/// Returns why the charge cannot be clamped down where it stands, or null.
/obj/structure/scuttling_charge/proc/clamp_refusal()
	if (!isturf(loc))
		return "Set it down on the deck first."
	var/obj/structure/reactor_core/R = scuttling_reactor(z)
	if (R)
		if (get_dist(src, R) <= 1 && storey_of(R) == storey_of(src))
			return null
		return "The clamps only hold beside the reactor core."
	// The reactor is gone already: where it stood will do.
	var/datum/team/operatives/T = operative_team() // operatives.dm
	if (T && T.reactor_site && get_dist(src, T.reactor_site) <= 1 && T.reactor_storey == storey_of(src))
		return null
	return "There is no reactor here to clamp it to."

// ---------------------------------------------------------------- hands and tools

/// Works on the charge for delay. TRUE when user finished and still stands by it with everything as it was.
/obj/structure/scuttling_charge/proc/work(mob/living/user, delay, text)
	var/was_armed = armed
	var/was_cut = cut
	var/was_open = cover_open
	var/was_clamped = anchored
	user.visible_message(SPAN_WARNING("[user] [text] \the [src]."), SPAN_NOTICE("You start work on \the [src]. It takes [delay / 10] seconds."))
	if (!do_after(user, delay, src) || QDELETED(src) || !within_reach(user, src))
		return FALSE
	return armed == was_armed && cut == was_cut && cover_open == was_open && anchored == was_clamped

/obj/structure/scuttling_charge/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (armed)
		examine(user)
		return
	if (anchored)
		if (work(user, CHARGE_CLAMP_TIME, "starts letting go the clamps of"))
			unclamp()
			user.visible_message(SPAN_NOTICE("[user] lets go the clamps of \the [src]."))
		return
	var/why = clamp_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	if (work(user, CHARGE_CLAMP_TIME, "starts clamping down") && !clamp_refusal())
		clamp_down()
		user.visible_message(SPAN_DANGER("[user] clamps \the [src] down beside the reactor."))
		log_game("Boarding Operatives: [key_name(user)] planted the scuttling charge at [x],[y].")

/obj/structure/scuttling_charge/proc/clamp_down()
	anchored = TRUE
	pulledby?.stop_pulling()
	playsound(src, 'sound/items/Ratchet.ogg', 60, TRUE)
	update_icon()

/obj/structure/scuttling_charge/proc/unclamp()
	anchored = FALSE
	playsound(src, 'sound/items/Ratchet.ogg', 60, TRUE)
	update_icon()

/obj/structure/scuttling_charge/attackby(obj/item/W, mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (istype(W, /obj/item/arming_key))
		turn_key(user)
	else if (is_tool(W, TOOL_CROWBAR))
		open_cover(user)
	else if (is_tool(W, TOOL_WIRECUTTER))
		cut_circuit(user)
	else if (istype(W, /obj/item/stack/cable_coil))
		wire(W, user)
	else
		to_chat(user, SPAN_WARNING("\The [W] does nothing to \the [src]."))

/// The arming key in the lock: arms a clamped charge, or stops an armed one.
/obj/structure/scuttling_charge/proc/turn_key(mob/living/user)
	if (armed)
		if (work(user, CHARGE_KEY_DISARM_TIME, "turns a key back in"))
			disarm(user)
		return
	if (!anchored)
		to_chat(user, SPAN_WARNING("The lock stays dead until the charge is clamped down beside the reactor core."))
		return
	if (cut)
		to_chat(user, SPAN_WARNING("The firing circuit is cut. Splice it with cable first."))
		return
	if (work(user, CHARGE_ARM_TIME, "turns a key in"))
		arm(user, CHARGE_FUSE)

/// A crowbar on the cover.
/obj/structure/scuttling_charge/proc/open_cover(mob/living/user)
	if (cover_open)
		to_chat(user, SPAN_NOTICE("The cover is off already."))
		return
	if (work(user, CHARGE_COVER_TIME, "starts prying the cover off"))
		cover_open = TRUE
		update_icon()
		user.visible_message(SPAN_WARNING("[user] pries the cover off \the [src]."))

/// Tells user when the cover is on and the circuit out of reach. Returns TRUE when it is.
/obj/structure/scuttling_charge/proc/covered(mob/living/user)
	if (!cover_open)
		to_chat(user, SPAN_WARNING("The circuit is under the cover. Take it off with a crowbar."))
	return !cover_open

/// Wirecutters in the firing circuit.
/obj/structure/scuttling_charge/proc/cut_circuit(mob/living/user)
	if (covered(user))
		return
	if (cut)
		to_chat(user, SPAN_NOTICE("The firing circuit is cut already."))
		return
	if (!work(user, CHARGE_CUT_TIME, "starts tracing the wires of"))
		return
	cut = TRUE
	playsound(src, 'sound/items/Wirecutter.ogg', 60, TRUE)
	if (armed)
		disarm(user)
	else
		update_icon()
		user.visible_message(SPAN_NOTICE("[user] cuts the firing circuit of \the [src]."))

/// Cable on the open charge: splices a cut circuit, or wires round the lock.
/obj/structure/scuttling_charge/proc/wire(obj/item/stack/cable_coil/C, mob/living/user)
	if (armed)
		to_chat(user, SPAN_WARNING("It is armed already."))
		return
	if (covered(user))
		return
	if (!anchored && !cut)
		to_chat(user, SPAN_WARNING("The firing circuit stays dead until the charge is clamped down beside the reactor core."))
		return
	if (!C.can_use(CHARGE_CABLE))
		to_chat(user, SPAN_WARNING("You need [CHARGE_CABLE] lengths of cable for that."))
		return
	if (cut)
		if (work(user, CHARGE_SPLICE_TIME, "starts splicing the wires of") && !QDELETED(C) && C.use(CHARGE_CABLE))
			cut = FALSE
			update_icon()
			user.visible_message(SPAN_WARNING("[user] splices the firing circuit of \the [src]."))
		return
	if (work(user, CHARGE_WIRE_TIME, "starts wiring round the lock of") && !QDELETED(C) && C.use(CHARGE_CABLE))
		arm(user, CHARGE_FUSE_WIRED)

// ---------------------------------------------------------------- the countdown

/// Starts the countdown of fuse and tells the station. Returns FALSE when it cannot be armed.
/obj/structure/scuttling_charge/proc/arm(mob/living/user, fuse)
	if (armed || !anchored || cut || gone_off)
		return FALSE
	armed = TRUE
	goes_off_at = world.time + fuse
	last_call = seconds_left()
	var/list/all = armed_scuttling_charges()
	all |= src
	set_light(2, 2, "#ff4a30")
	log_game("Boarding Operatives: [user ? key_name(user) : "Something"] armed the scuttling charge at [x],[y], [last_call] seconds.")
	message_admins("[user ? key_name_admin(user) : "Something"] armed the scuttling charge at [x],[y]: [last_call] seconds.")
	station_announce("SCUTTLING CHARGE ARMED", "A scuttling charge is armed on the reactor and goes off in [clock()]. The arming key stops it. Without the key, take its cover off with a crowbar and cut the circuit with wirecutters.")
	tick()
	return TRUE

/// One tick of the countdown.
/obj/structure/scuttling_charge/proc/tick()
	tick_timer = null
	if (!armed)
		return
	var/left = seconds_left()
	if (left <= 0)
		go_off()
		return
	for (var/mark in list(120, 60, 30, 10))
		if (left <= mark && last_call > mark)
			last_call = left
			station_announce("SCUTTLING CHARGE", "[left] seconds until the charge on the reactor goes off.")
			break
	playsound(src, 'sound/machines/computer/beep.ogg', left <= CHARGE_LAST_MINUTE ? 60 : 40, FALSE)
	update_icon()
	tick_timer = addtimer(CALLBACK(src, PROC_REF(tick)), min(left <= CHARGE_LAST_MINUTE ? 1 SECOND : 2 SECONDS, max(1, goes_off_at - world.time)), TIMER_STOPPABLE)

/// Stops the countdown without a word: disarmed, gone off or destroyed.
/obj/structure/scuttling_charge/proc/stand_down()
	armed = FALSE
	goes_off_at = 0
	if (tick_timer)
		deltimer(tick_timer)
		tick_timer = null
	var/list/all = armed_scuttling_charges()
	all -= src
	set_light(0)

/// Stops the armed charge and tells the station. A shift kept open by it alone ends.
/obj/structure/scuttling_charge/proc/disarm(mob/living/user)
	if (!armed)
		return FALSE
	var/left = clock()
	stand_down()
	update_icon()
	log_game("Boarding Operatives: [user ? key_name(user) : "Something"] stopped the scuttling charge at [x],[y] with [left] left.")
	message_admins("[user ? key_name_admin(user) : "Something"] stopped the scuttling charge at [x],[y].")
	station_announce("SCUTTLING CHARGE STOPPED", "The charge on the reactor was stopped with [left] left. It can be armed again until it is taken off the station.")
	scuttling_charge_stopped()
	return TRUE

/// Ends a shift that waited only for the charge: the escape shuttle has gone already.
/proc/scuttling_charge_stopped()
	var/datum/station_shift/S = station_shift()
	if (S && S.shuttle == "gone" && !scuttling_charge_armed())
		S.finish("THE SHIFT IS OVER", "The escape shuttle is away and the scuttling charge is stopped.")

/// The countdown has run out: the blast, then the end of the shift.
/obj/structure/scuttling_charge/proc/go_off()
	if (gone_off)
		return
	gone_off = TRUE
	stand_down()
	log_game("Boarding Operatives: the scuttling charge went off at [x],[y].")
	var/datum/team/operatives/T = operative_team()
	if (T)
		T.scuttled = TRUE
	var/datum/station_shift/S = station_shift()
	if (S && !S.over) // now, for the shuttle may leave before the aftermath
		S.ending = "The station was lost: a scuttling charge destroyed the reactor."
	explosion(src, CHARGE_BLAST_DEVASTATION, CHARGE_BLAST_HEAVY, CHARGE_BLAST_LIGHT, CHARGE_BLAST_LIGHT)
	// The reactor it is clamped to is lost whatever the blast meets on its way.
	var/obj/structure/reactor_core/R = scuttling_reactor(z)
	if (R && get_dist(src, R) <= 1 && storey_of(R) == storey_of(src))
		R.ex_act(1)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(scuttling_charge_aftermath)), CHARGE_AFTERMATH)
	qdel(src)

/// Ends the shift after the blast.
/proc/scuttling_charge_aftermath()
	var/datum/station_shift/S = station_shift()
	if (!S || S.over)
		return FALSE
	return S.finish("THE STATION IS LOST", "The scuttling charge has destroyed the reactor.")

// Armed, a blast close enough to break it sets it off; otherwise it only breaks.
/obj/structure/scuttling_charge/ex_act(severity)
	if (severity > 1 || gone_off)
		return
	if (armed)
		go_off()
	else
		visible_message(SPAN_WARNING("\The [src] bursts open and its explosive burns away."))
		qdel(src)

#undef CHARGE_FUSE
#undef CHARGE_FUSE_WIRED
#undef CHARGE_CLAMP_TIME
#undef CHARGE_ARM_TIME
#undef CHARGE_KEY_DISARM_TIME
#undef CHARGE_COVER_TIME
#undef CHARGE_CUT_TIME
#undef CHARGE_SPLICE_TIME
#undef CHARGE_WIRE_TIME
#undef CHARGE_CABLE
#undef CHARGE_LAST_MINUTE
#undef CHARGE_BLAST_DEVASTATION
#undef CHARGE_BLAST_HEAVY
#undef CHARGE_BLAST_LIGHT
#undef CHARGE_AFTERMATH
