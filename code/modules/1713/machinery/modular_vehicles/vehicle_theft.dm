// Emptying a vehicle's tank, and the car alarm.
//
// Fuel runs out of any tank through a tube into an open vessel. A car alarm is wired to the battery from inside, rings when the
// glass is broken and drains the charge while it does. It stops when the engine runs, so whoever has the key silences it. It can be
// cut out again from inside, quietly only with the key.

#define SIPHON_TIME (5 SECONDS)
#define SIPHON_LITRES 10
#define CAR_ALARM_REACH 45
#define CAR_ALARM_FOR (40 SECONDS)
#define CAR_ALARM_BEAT (3 SECONDS)
#define CAR_ALARM_CHARGE 1.5 // taken by each beat

/obj/structure/vehicleparts/axis
	/// TRUE for a car with an alarm fitted.
	var/alarmed = FALSE
	/// world.time its alarm stops ringing, or 0.
	var/tmp/alarm_until = 0

/obj/item/car_alarm
	name = "car alarm"
	desc = "A small siren with a shock sensor. Fitted to a car or truck, it rings when the glass is broken."
	icon = 'icons/obj/computers.dmi'
	icon_state = "internal_speaker"
	w_class = ITEM_SIZE_SMALL
	force = WEAPON_FORCE_HARMLESS

/// Sets off the alarm of this car, when it has one and the battery to ring it.
/obj/structure/vehicleparts/axis/proc/break_in()
	if (!alarmed || battery_charge <= 0 || engine?.on || alarm_ringing())
		return
	alarm_until = world.time + CAR_ALARM_FOR
	visible_message(SPAN_DANGER("The alarm of \the [src] goes off!"))
	ring_alarm()

/// Returns whether its alarm is ringing.
/obj/structure/vehicleparts/axis/proc/alarm_ringing()
	return alarm_until > world.time

/// Lets the alarm sound once, and again a moment later.
/obj/structure/vehicleparts/axis/proc/ring_alarm()
	if (QDELETED(src) || !loc || !alarmed || !alarm_ringing() || engine?.on || battery_charge <= 0)
		alarm_until = 0
		return
	battery_charge = max(0, battery_charge - CAR_ALARM_CHARGE)
	playsound(get_turf(src), 'sound/effects/border_alarm.ogg', 70, FALSE, 25)
	outbreak_noise(src, CAR_ALARM_REACH)
	addtimer(CALLBACK(src, PROC_REF(ring_alarm)), CAR_ALARM_BEAT)

/// Fits a car alarm, or cuts one out. Returns TRUE when it took the action.
/obj/structure/vehicleparts/frame/proc/alarm_attackby(obj/item/I, mob/living/human/H)
	var/fitting = istype(I, /obj/item/car_alarm)
	if (!axis || (!fitting && !(axis.alarmed && H.a_intent == I_HELP && is_tool(I, TOOL_WIRECUTTER) && get_turf(H) == get_turf(src))))
		return FALSE
	if (fitting)
		if (!axis.uses_starter())
			to_chat(H, SPAN_WARNING("\The [axis] has no wiring for an alarm."))
			return TRUE
		if (axis.alarmed)
			to_chat(H, SPAN_WARNING("\The [axis] has an alarm already."))
			return TRUE
		if (get_turf(H) != get_turf(src))
			to_chat(H, SPAN_WARNING("The alarm is wired in from inside \the [axis]."))
			return TRUE
		H.visible_message(SPAN_NOTICE("[H] starts wiring \the [I] into \the [axis]."), SPAN_NOTICE("You start wiring \the [I] into \the [axis]."))
		if (!do_after(H, 8 SECONDS, src) || QDELETED(I) || !axis || axis.alarmed)
			return TRUE
		axis.alarmed = TRUE
		H.drop_from_inventory(I)
		qdel(I)
		to_chat(H, SPAN_NOTICE("The alarm of \the [axis] is set. Starting the engine silences it."))
		return TRUE
	if (!axis.key_access(H) && !axis.alarm_ringing())
		axis.break_in()
	H.visible_message(SPAN_NOTICE("[H] starts cutting the alarm out of \the [axis]."), SPAN_NOTICE("You start cutting the alarm out of \the [axis]."))
	if (!do_after(H, 6 SECONDS, src) || !axis?.alarmed)
		return TRUE
	axis.alarmed = FALSE
	H.put_in_any_hand_if_possible(new /obj/item/car_alarm(get_turf(H)))
	to_chat(H, SPAN_NOTICE("You cut the alarm out of \the [axis]."))
	return TRUE

/// Tells user that this vehicle has an alarm.
/obj/structure/vehicleparts/frame/proc/alarm_examine(mob/user)
	if (axis?.alarmed)
		to_chat(user, axis.alarm_ringing() ? SPAN_WARNING("Its alarm is ringing.") : SPAN_NOTICE("The light of a car alarm blinks behind the glass."))

/obj/structure/vehicleparts/frame/verb/siphon_fuel()
	set category = null
	set name = "Siphon Fuel"
	set desc = "Empty this vehicle's tank into the vessel in your hand."
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat || H.restrained() || !H.canmove)
		return
	var/obj/item/weapon/reagent_containers/glass/vessel = H.get_active_hand()
	if (!istype(vessel))
		to_chat(H, SPAN_WARNING("Hold an open can, bucket or bottle for the fuel."))
		return
	for (var/obj/structure/vehicleparts/frame/F in axis?.components)
		if (get_turf(axis.engine?.fueltank) == get_turf(F))
			if (get_dist(H, F) > 1)
				to_chat(H, SPAN_WARNING("Stand by the tank of \the [axis] to reach it."))
			else if (!vehicle_siphon(vessel, F, H))
				to_chat(H, SPAN_WARNING("\The [vessel] is full, or holds something else."))
			return
	to_chat(H, SPAN_WARNING("There is no fuel tank here."))

/// H holds an open vessel to frame F. Returns TRUE when they emptied its tank into it, or tried.
/proc/vehicle_siphon(obj/item/weapon/reagent_containers/glass/vessel, obj/structure/vehicleparts/frame/F, mob/living/human/H)
	var/obj/item/weapon/reagent_containers/tank = F.axis?.engine?.fueltank
	if (!tank?.reagents || get_turf(tank) != get_turf(F) || !vessel.reagents)
		return FALSE
	var/room = vessel.reagents.maximum_volume - vessel.reagents.total_volume
	if (room < 1)
		return FALSE // a full can is poured in
	if (vessel.reagents.total_volume >= 1 && tank.reagents.total_volume >= 0.5 && vessel.reagents.get_master_reagent_id() != tank.reagents.get_master_reagent_id())
		return FALSE
	if (F.axis.engine.on)
		to_chat(H, SPAN_WARNING("Switch the engine off first."))
		return TRUE
	if (tank.reagents.total_volume < 0.5)
		to_chat(H, SPAN_WARNING("The tank of \the [F.axis] is dry."))
		return TRUE
	H.visible_message(SPAN_NOTICE("[H] runs a tube from the tank of \the [F.axis] into \the [vessel]."), SPAN_NOTICE("You suck on a length of tube until the fuel runs into \the [vessel]."))
	while (!QDELETED(tank) && tank.reagents && !QDELETED(vessel) && vessel.reagents && tank.reagents.total_volume >= 0.5 && vessel.reagents.total_volume < vessel.reagents.maximum_volume)
		if (!do_after(H, SIPHON_TIME * (1 - 0.05 * H.outbreak_level("mechanics")), F) || QDELETED(tank) || !tank.reagents || QDELETED(vessel) || !vessel.reagents || QDELETED(H) || H.get_active_hand() != vessel)
			break
		tank.reagents.trans_to_obj(vessel, SIPHON_LITRES)
		H.outbreak_practise("mechanics", 1)
	if (QDELETED(vessel) || !vessel.reagents || QDELETED(H))
		return TRUE
	to_chat(H, SPAN_NOTICE("\The [vessel] holds [round(vessel.reagents.total_volume)] litres now."))
	return TRUE

#undef SIPHON_TIME
#undef SIPHON_LITRES
#undef CAR_ALARM_REACH
#undef CAR_ALARM_FOR
#undef CAR_ALARM_BEAT
#undef CAR_ALARM_CHARGE
