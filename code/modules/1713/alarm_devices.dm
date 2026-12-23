// Things that make a noise by themselves, or set off what is strapped to them:
// a kitchen timer, a loud alarm on a timer and a motion alarm. They count and
// watch wherever they lie, on any map. In an Outbreak world the dead come to
// the noise, and those who want them elsewhere leave one of these there.
//
// A grenade, a charge or a bottle with a rag in it can be strapped to one. It
// goes off with the alarm.

/// Tiles a motion alarm watches, and seconds its owner has to get away.
#define MOTION_REACH 3
#define MOTION_ARMING 20
/// Most seconds a timer can be set to.
#define TIMER_MOST 1800

/obj/item/alarm_device
	name = "kitchen timer"
	desc = "A clockwork timer with a dial. Use it in hand to set it. It rings until it has run down."
	icon = 'icons/obj/alarm_devices.dmi'
	icon_state = "timer"
	w_class = ITEM_SIZE_TINY
	throwforce = 1
	flammable = FALSE
	/// How far, in tiles, the dead hear it ring, and for how many seconds it does.
	var/ring_reach = 22
	var/ring_for = 14
	/// Seconds until it rings, or 0 when it is not set.
	var/left = 0
	/// Seconds it still rings.
	var/ringing = 0
	/// The grenade or bottle strapped to it.
	var/obj/item/strapped = null // owned
	var/tmp/counting = FALSE

/obj/item/alarm_device/loud
	name = "alarm on a timer"
	desc = "The horn of a house alarm, a battery and a timer screwed to a board. Use it in hand to set it. It is heard fifty tiles away."
	icon_state = "loud"
	w_class = ITEM_SIZE_SMALL
	ring_reach = 50
	ring_for = 30

/obj/item/alarm_device/motion
	name = "motion alarm"
	desc = "The sensor of a house alarm on a battery, with its horn. Use it in hand to switch it on, put it down and leave. Twenty seconds later it goes off at anything that moves within three tiles."
	icon_state = "motion"
	w_class = ITEM_SIZE_SMALL
	ring_reach = 40
	ring_for = 20
	/// TRUE from when it is switched on until it goes off.
	var/watching = FALSE
	/// Who stood near at the last look -> where.
	var/tmp/list/seen = null

/obj/item/alarm_device/persistence_runtime_var(key)
	return (key in list("counting", "seen")) || ..(key)

/obj/item/alarm_device/after_load()
	..()
	update_icon()
	if (at_work())
		count()

/obj/item/alarm_device/Destroy()
	processing_objects -= src
	counting = FALSE
	QDEL_NULL(strapped)
	return ..()

/obj/item/alarm_device/motion/Destroy()
	seen = null
	return ..()

/// Returns TRUE while it counts, watches or rings.
/obj/item/alarm_device/proc/at_work()
	return left > 0 || ringing > 0

/obj/item/alarm_device/motion/at_work()
	return ..() || watching

/// Joins the things that run by themselves.
/obj/item/alarm_device/proc/count()
	if (counting)
		return
	counting = TRUE
	processing_objects |= src

/obj/item/alarm_device/process_interval(configured_seconds = 2)
	if (persistence_active_operation)
		return
	if (QDELETED(src) || !at_work())
		counting = FALSE
		update_icon()
		return PROCESS_KILL
	if (ringing > 0)
		ringing = max(0, ringing - configured_seconds)
		ring()
		return
	tick(configured_seconds)

/// Counts seconds down.
/obj/item/alarm_device/proc/tick(seconds)
	left = max(0, left - seconds)
	if (!left)
		go_off()

/obj/item/alarm_device/motion/tick(seconds)
	if (left > 0)
		left = max(0, left - seconds)
		return
	if (moved_near())
		go_off()

/// Returns TRUE when somebody within reach is not where they were at the last look.
/obj/item/alarm_device/motion/proc/moved_near()
	var/list/now = list()
	. = FALSE
	for (var/mob/living/L in range(MOTION_REACH, get_turf(src)))
		if (L.invisibility > SEE_INVISIBLE_LIVING || !isturf(L.loc) || storey_of(L) != storey_of(src))
			continue
		var/where = "[L.x],[L.y]"
		now["\ref[L]"] = where
		if (!isnull(seen) && seen["\ref[L]"] != where && L.stat != DEAD)
			. = TRUE
	seen = now

/// Rings for one turn.
/obj/item/alarm_device/proc/ring()
	var/turf/T = get_turf(src)
	if (!T)
		return
	playsound(T, ring_reach > 30 ? 'sound/effects/border_alarm.ogg' : 'sound/effects/handbell.ogg', ring_reach > 30 ? 80 : 50, FALSE, ring_reach > 30 ? 20 : 5)
	outbreak_noise(src, ring_reach)

/// The time is up, or something moved: it rings, and what is strapped to it goes off.
/obj/item/alarm_device/proc/go_off()
	left = 0
	ringing = ring_for
	update_icon()
	var/atom/shown = ismob(loc) ? loc : src
	shown.visible_message(SPAN_DANGER("\The [src] goes off!"))
	ring()
	if (strapped)
		fire_strapped()

/obj/item/alarm_device/motion/go_off()
	watching = FALSE
	seen = null
	..()

/// Sets off the thing strapped to it.
/obj/item/alarm_device/proc/fire_strapped()
	var/obj/item/I = strapped
	strapped = null
	update_icon()
	var/turf/T = get_turf(src)
	if (!T || QDELETED(I))
		return
	I.forceMove(T)
	if (storey_of(src))
		storey_put_new(I, storey_of(src))
	log_game("[I] went off, set off by \the [src] at [T.x],[T.y],[T.z]. Last touched by [fingerprintslast || "nobody"].")
	if (istype(I, /obj/item/weapon/grenade))
		var/obj/item/weapon/grenade/G = I
		G.det_time = min(G.det_time, 5)
		G.activate(null)
		return
	var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = I
	if (istype(B) && B.rag)
		B.rag.on_fire = TRUE
		B.shatter(T, null, B.calculate_alcohol_power())

/// Returns TRUE when I can be strapped to one.
/obj/item/alarm_device/proc/can_strap(obj/item/I)
	if (istype(I, /obj/item/weapon/grenade))
		var/obj/item/weapon/grenade/G = I
		return !G.active && !G.anchored
	var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = I
	return istype(B) && B.rag && !B.rag.on_fire

/obj/item/alarm_device/attackby(obj/item/W, mob/user)
	if (strapped || !can_strap(W))
		return ..()
	if (at_work())
		to_chat(user, SPAN_WARNING("Switch \the [src] off first."))
		return TRUE
	var/obj/item/weapon/grenade/charge/C = W
	if (istype(C) && C.is_large() && !explosive_use_allowed(user, C))
		return TRUE
	to_chat(user, SPAN_NOTICE("You start strapping \the [W] to \the [src]."))
	if (!do_after(user, 40, src) || QDELETED(W) || W.loc != user || strapped || at_work())
		return TRUE
	user.drop_from_inventory(W, src)
	W.forceMove(src)
	strapped = W
	add_fingerprint(user)
	update_icon()
	to_chat(user, SPAN_NOTICE("\The [W] goes off when \the [src] does."))
	return TRUE

/obj/item/alarm_device/attack_self(mob/living/user)
	if (at_work())
		switch_off(user)
		return
	set_up(user)

/// Lets user set the dial.
/obj/item/alarm_device/proc/set_up(mob/living/user)
	var/seconds = player_input(user, "In how many seconds should it ring? 10 to [TIMER_MOST].", name, 60, "num", null, TRUE)
	if (!isnum(seconds) || QDELETED(src) || loc != user || user.incapacitated() || at_work())
		return
	start(user, clamp(round(seconds), 10, TIMER_MOST))

/// Sets it to go off in seconds.
/obj/item/alarm_device/proc/start(mob/living/user, seconds)
	left = seconds
	count()
	update_icon()
	if (user)
		add_fingerprint(user)
		to_chat(user, SPAN_NOTICE("You set \the [src]. It rings in [seconds] seconds."))
		if (strapped)
			log_and_message_admins("set \the [src] with \a [strapped] to go off in [seconds] seconds.", user)

/obj/item/alarm_device/motion/set_up(mob/living/user)
	start(user, MOTION_ARMING)

/obj/item/alarm_device/motion/start(mob/living/user, seconds)
	left = seconds
	seen = null
	watching = TRUE
	count()
	update_icon()
	if (user)
		add_fingerprint(user)
		to_chat(user, SPAN_NOTICE("You switch \the [src] on. You have [seconds] seconds to put it down and get away."))
		if (strapped)
			log_and_message_admins("switched on \the [src] with \a [strapped] on it.", user)

/// Stops it.
/obj/item/alarm_device/proc/switch_off(mob/living/user)
	left = 0
	ringing = 0
	update_icon()
	if (user)
		to_chat(user, SPAN_NOTICE("You switch \the [src] off."))

/obj/item/alarm_device/motion/switch_off(mob/living/user)
	watching = FALSE
	seen = null
	..()

/obj/item/alarm_device/verb/take_off()
	set name = "Take Off What Is Strapped On"
	set category = null
	set src in usr
	var/mob/living/user = usr
	if (!istype(user) || user.incapacitated() || !strapped)
		return
	if (at_work())
		to_chat(user, SPAN_WARNING("Switch \the [src] off first."))
		return
	var/obj/item/I = strapped
	strapped = null
	I.forceMove(get_turf(user))
	user.put_in_hands(I)
	update_icon()

/obj/item/alarm_device/update_icon()
	overlays.Cut()
	if (strapped)
		var/image/tied = image(strapped.icon, strapped.icon_state)
		tied.transform = matrix() * 0.6
		tied.pixel_y = 6
		overlays += tied
	if (at_work())
		overlays += image(icon, ringing > 0 ? "light_red" : "light_green")

/obj/item/alarm_device/examine(mob/user)
	..()
	if (strapped)
		to_chat(user, SPAN_WARNING("\A [strapped] is strapped to it."))
	if (ringing > 0)
		to_chat(user, "It is ringing.")
	else if (left > 0)
		to_chat(user, "It is set.")
	else if (at_work())
		to_chat(user, SPAN_WARNING("Its light is on."))

#undef MOTION_REACH
#undef MOTION_ARMING
#undef TIMER_MOST
