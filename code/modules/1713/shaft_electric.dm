// Shaft and cable (docs/mechanical-power.md): a dynamo turns a drive's power
// into cable power, and an electric motor turns cable power into drive.
//
// Neither ticks for the drive. The dynamo is a driven machine like any other
// (its field setting is its draw, its minimum torque grows with it) and asks
// the drive when the cable grid settles its output, at most once a minute; the
// electric motor is a mover that reserves its rating from the cable whenever
// the drive asks whether it turns.

#define DYNAMO_EFFICIENCY 0.8
#define DYNAMO_REFRESH 600 // deciseconds between drive checks
#define DYNAMO_TORQUE_PER_DRAW 100
#define ELECTRIC_MOTOR_EFFICIENCY 0.9
#define ELECTRIC_MOTOR_TORQUE_RISE 2 // starting torque over running torque

//////////////////////////////////////////////////////////////////////////////
// Dynamo: shaft power to cable power.

/obj/structure/civ_generator/dynamo
	name = "dynamo"
	desc = "A belt-driven dynamo: an armature turning between field coils. Fasten it next to a prime mover, a belt pulley or a line shaft, cable it and switch it on, and it turns the drive's power into power for the cable grid, four fifths of what it takes. Alt-click it to set its field: a stronger field draws more from the drive and needs more torque to turn."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "dynamo"
	min_age = 5
	power_current = POWER_DC
	flammable = FALSE
	drive_draw = 0 // its field while switched on, nothing while off
	var/field = 4 // draw while switched on: half a kilowatt a unit
	var/tmp/shaft_output = 0
	var/tmp/shaft_next_check = 0

/obj/structure/civ_generator/dynamo/persistence_runtime_var(key)
	return key == "drive_draw" || ..()

/obj/structure/civ_generator/dynamo/New()
	..()
	update_icon()

// It draws on the drive only while switched on.
/// Sets the dynamo's draw on the drive from its field and switch.
/obj/structure/civ_generator/dynamo/proc/sync_draw()
	drive_draw = enabled ? field : 0
	shaft_next_check = 0
	update_icon()

/obj/structure/civ_generator/dynamo/drive_min_torque()
	return field * DYNAMO_TORQUE_PER_DRAW

/obj/structure/civ_generator/dynamo/rated_output()
	if (!enabled || !anchored || !isturf(loc))
		return 0
	if (world.time >= shaft_next_check)
		shaft_next_check = world.time + DYNAMO_REFRESH
		var/list/load = mechanical_drive_load(src) // a real step: wears and bills the drive
		if (load[DRIVE_LOAD_BEST] >= 1 || load[DRIVE_LOAD_STALLED])
			shaft_output = 0
		else
			var/share = min(1, load[DRIVE_LOAD_POWER] / max(1, load[DRIVE_LOAD_DRAW]))
			shaft_output = round(field * MECHANICAL_KW_PER_STRENGTH * share * DYNAMO_EFFICIENCY, 0.1)
	return shaft_output

/obj/structure/civ_generator/dynamo/stop_generation()
	..()
	sync_draw()

/obj/structure/civ_generator/dynamo/settle_generation()
	..()
	update_icon()

/obj/structure/civ_generator/dynamo/attack_hand(mob/user)
	..()
	sync_draw()

/obj/structure/civ_generator/dynamo/update_icon()
	icon_state = (enabled && shaft_output > 0) ? "dynamo_on" : "dynamo"

/obj/structure/civ_generator/dynamo/AltClick(mob/user)
	if (!istype(user, /mob/living/human) || user.incapacitated() || !within_reach(user, src))
		return
	var/list/settings = list(1, 2, 4, 10, 20, 50)
	var/next = settings.Find(field) + 1
	field = settings[next > settings.len ? 1 : next]
	sync_draw()
	to_chat(user, SPAN_NOTICE("You set \the [src]'s field to take [mechanical_kw_text(field)] from the drive. It needs [drive_min_torque()] Nm to turn."))

/obj/structure/civ_generator/dynamo/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Its field is set to take [mechanical_kw_text(field)] from the drive, for up to [round(field * MECHANICAL_KW_PER_STRENGTH * DYNAMO_EFFICIENCY, 0.1)] kW on the cable. It needs [drive_min_torque()] Nm to turn. Alt-click to change the field."))

//////////////////////////////////////////////////////////////////////////////
// Electric motor: cable power to shaft drive.

/obj/structure/workshop_machine/mover/electric_motor
	name = "electric motor"
	desc = "A cast-iron electric motor with a pulley on its shaft. Cable it, fasten it next to a line shaft or a machine and switch it on: while the cable grid can spare its rating it turns the drive, with a strong pull from a standstill. Alt-click it to change its rating."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "electric_motor"
	base_state = "electric_motor"
	flammable = FALSE
	drive_factor = 0.3
	drive_capacity = 0
	powerneeded = 5
	var/on = FALSE
	var/rating = 5 // kW it takes from the cable while it runs

/obj/structure/workshop_machine/mover/electric_motor/idle_reason()
	if (!on)
		return "It is switched off."
	if (!powersource)
		return "No cable runs to it. Use a cable coil on it."
	if (!draw_cable_power())
		return "No current reaches it: the cable grid cannot spare its [rating] kW."
	return null

/obj/structure/workshop_machine/mover/electric_motor/current_capacity()
	return turning() ? round(rating * ELECTRIC_MOTOR_EFFICIENCY / MECHANICAL_KW_PER_STRENGTH) : 0

// Torque from 9549 x kW / rpm at the line shaft, with an electric motor's
// strong pull from a standstill.
/obj/structure/workshop_machine/mover/electric_motor/current_torque()
	return turning() ? round(9549 * rating * ELECTRIC_MOTOR_TORQUE_RISE * ELECTRIC_MOTOR_EFFICIENCY / LINE_SHAFT_RPM) : 0

/// Releases the motor's reservation on its cable.
/obj/structure/workshop_machine/mover/electric_motor/proc/release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/workshop_machine/mover/electric_motor/attack_hand(mob/living/human/H)
	if (!istype(H))
		return
	if (!anchored)
		to_chat(H, SPAN_WARNING("Fasten it down first."))
		return
	on = !on
	if (!on)
		release_power()
	update_icon()
	H.visible_message(SPAN_NOTICE("[H] switches \the [src] [on ? "on" : "off"]."), SPAN_NOTICE("You switch \the [src] [on ? "on" : "off"]."))

/obj/structure/workshop_machine/mover/electric_motor/attackby(obj/item/I, mob/living/human/H)
	if (istype(I, /obj/item/stack/cable_coil) && istype(H))
		if (!anchored)
			to_chat(H, SPAN_WARNING("Fasten it down first."))
			return
		connect_cable(H, I)
		return
	return ..()

/obj/structure/workshop_machine/mover/electric_motor/AltClick(mob/user)
	if (!istype(user, /mob/living/human) || user.incapacitated() || !within_reach(user, src))
		return
	var/list/settings = list(1, 2, 5, 10, 20)
	var/next = settings.Find(rating) + 1
	release_power()
	rating = settings[next > settings.len ? 1 : next]
	powerneeded = rating
	to_chat(user, SPAN_NOTICE("You set \the [src] to [rating] kW. Running, it gives up to [round(9549 * rating * ELECTRIC_MOTOR_TORQUE_RISE * ELECTRIC_MOTOR_EFFICIENCY / LINE_SHAFT_RPM)] Nm."))

/obj/structure/workshop_machine/mover/electric_motor/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It is rated [rating] kW and switched [on ? "on" : "off"]. Alt-click to change its rating."))

/obj/structure/workshop_machine/mover/electric_motor/Destroy()
	release_power()
	return ..()

#undef DYNAMO_EFFICIENCY
#undef DYNAMO_REFRESH
#undef DYNAMO_TORQUE_PER_DRAW
#undef ELECTRIC_MOTOR_EFFICIENCY
#undef ELECTRIC_MOTOR_TORQUE_RISE
