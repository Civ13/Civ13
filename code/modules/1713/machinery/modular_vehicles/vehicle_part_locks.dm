// A padlock looped through a vehicle's wheel. While it is locked the wheel
// cannot turn, so the vehicle cannot drive (axis.dm do_vehicle_check) and the
// wheel cannot be unbolted (vehicle_electrics.dm wrench_jobs). Anyone can fit
// one, as anyone can chain a wheel in life; its key or combination opens it,
// and wirecutters on harm intent cut it off. Cargo holds take a lock on their
// lid (factory_logistics.dm).

/obj/structure/vehicleparts/frame
	var/datum/lock/wheel_lock = null

// The frame as a lock host (fitted_locks.dm host_lock / host_set_lock / lock_fit_allowed).
/obj/structure/vehicleparts/frame/lock_host_lock()
	return wheel_lock

/obj/structure/vehicleparts/frame/lock_host_set(datum/lock/L)
	wheel_lock = L
	update_icon()

/obj/structure/vehicleparts/frame/lock_host_refusal(kind)
	if (!mwheel)
		return "There is no wheel here to lock."
	if (!lock_kind_is_padlock(kind))
		return "Only a padlock goes through a wheel."
	return null

// parts_attackby() (vehicle_wear.dm) calls this first. Only the items meant
// for the wheel lock are taken, so ignition keys and tools still reach the rest.
/// Handles locks, matching keys, lockpicks and wirecutters H uses on this frame's wheel lock. Returns TRUE when handled.
/obj/structure/vehicleparts/frame/proc/wheel_lock_attackby(obj/item/I, mob/living/human/H)
	if (istype(I, /obj/item/fitted_lock))
		return lock_attackby(src, I, H)
	if (!wheel_lock)
		return FALSE
	if (istype(I, /obj/item/weapon/key) || istype(I, /obj/item/weapon/storage/belt/keychain))
		if (!wheel_lock.matching_key(I) && !wheel_lock.skeleton_key(I))
			return FALSE
		return lock_attackby(src, I, H)
	if (istype(I, /obj/item/weapon/lockpick))
		return lock_attackby(src, I, H)
	if (H.a_intent == I_HARM && is_tool(I, TOOL_WIRECUTTER))
		return lock_attackby(src, I, H)
	return FALSE

/// Returns TRUE when a locked padlock holds this frame's wheel.
/obj/structure/vehicleparts/frame/proc/wheel_chained()
	return wheel_lock && wheel_lock.blocks()

/// Returns the first frame of this vehicle with a locked padlock through its wheel, or null.
/obj/structure/vehicleparts/axis/proc/chained_frame()
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (F.wheel_chained())
			return F
	return null

/// Adds the padlock picture to this frame's overlays (frame_icons.dm update_icon).
/obj/structure/vehicleparts/frame/proc/add_wheel_lock_overlay()
	if (!wheel_lock)
		return
	var/state = wheel_lock.overlay_state(TRUE)
	if (!state)
		return
	var/image/I = image('icons/obj/doors/locks_fitted.dmi', state, layer = VEHICLE_EDGE_OVERLAY_LAYER)
	I.appearance_flags = RESET_COLOR
	overlays += I

/// Tells user about the padlock through this frame's wheel (vehicle_wear.dm condition_examine).
/obj/structure/vehicleparts/frame/proc/wheel_lock_examine(mob/user)
	if (!wheel_lock)
		return
	var/wheel = mwheel ? mwheel.ntype : "wheel"
	if (wheel_lock.blocks())
		to_chat(user, SPAN_WARNING("\A [wheel_lock.name()] is locked through the [wheel] here: the vehicle cannot drive."))
	else
		to_chat(user, SPAN_NOTICE("\A [wheel_lock.name()] hangs open on the [wheel] here."))

/obj/structure/vehicleparts/frame/verb/work_wheel_lock()
	set name = "Lock or Unlock Wheel"
	set category = null
	set src in view(1)
	if (!wheel_lock)
		to_chat(usr, SPAN_WARNING("There is no lock on this wheel."))
		return
	lock_verb_use(src, usr)

/obj/structure/vehicleparts/frame/verb/take_off_wheel_lock()
	set name = "Remove Wheel Lock"
	set category = null
	set src in view(1)
	if (!wheel_lock)
		to_chat(usr, SPAN_WARNING("There is no lock on this wheel."))
		return
	if (ishuman(usr) && !usr.incapacitated() && usr.Adjacent(src))
		remove_lock(src, usr)
