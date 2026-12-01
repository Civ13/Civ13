// Era medicine phase 5 (docs/era-medicine.md): a bedside patient monitor
// (Modern Medicine). Switched on next to a patient lying in a bed, on a
// medical bed or on an operating table, it shows their heartbeat and
// breathing, and its screen goes to a flat red alarm when the heart stops.
// Examine it for the readings. Art: tests/sprites/create_patient_monitor.py.

/obj/structure/patient_monitor
	name = "patient monitor"
	desc = "A bedside monitor on a rolling stand. Switch it on next to a patient lying in bed to watch their heartbeat and breathing; examine it for the readings."
	icon = 'icons/obj/patient_monitor.dmi'
	icon_state = "monitor_off"
	anchored = FALSE
	density = FALSE
	var/on = FALSE

// A saved monitor loads switched off, so it never sits on unprocessed.
/obj/structure/patient_monitor/persistence_runtime_var(key)
	return key == "on" || key == "icon_state" || ..()

/obj/structure/patient_monitor/Destroy()
	processing_objects -= src
	return ..()

// The patient lying next to the monitor, if any.
/// Returns the human lying in a bed next to the monitor, or null.
/obj/structure/patient_monitor/proc/patient()
	for (var/mob/living/human/H in range(1, src))
		if (istype(H.buckled, /obj/structure/bed) || istype(H.buckled, /obj/structure/medicalbed) || istype(H.buckled, /obj/structure/optable))
			return H
	return null

/obj/structure/patient_monitor/update_icon()
	if (!on)
		icon_state = "monitor_off"
		return
	var/mob/living/human/H = patient()
	icon_state = (H && (H.stat == DEAD || H.pulse() == PULSE_NONE)) ? "monitor_alarm" : "monitor_on"

/obj/structure/patient_monitor/process()
	if (!on)
		processing_objects -= src
		return
	update_icon()

/obj/structure/patient_monitor/attack_hand(mob/user)
	on = !on
	if (on)
		processing_objects |= src
	else
		processing_objects -= src
	update_icon()
	to_chat(user, SPAN_NOTICE("You switch \the [src] [on ? "on" : "off"]."))
	return TRUE

/// Returns the text reading the patient monitor shows for H.
/proc/patient_monitor_reading(mob/living/human/H)
	if (!H)
		return "No patient is connected. Lay one in the bed beside it."
	var/breath = (H.stat != DEAD && !H.losebreath && H.pulse() != PULSE_NONE) ? "breathing" : "not breathing"
	if (H.stat == DEAD || H.pulse() == PULSE_NONE)
		return "[H]: no heartbeat, [breath]. The alarm is sounding."
	var/blood = ""
	if (H.vessel && H.species && H.species.blood_volume)
		blood = ", blood [round(H.vessel.get_reagent_amount("blood") / H.species.blood_volume * 100)]%"
	return "[H]: pulse [H.get_pulse(TRUE)] bpm, [breath][blood]."

/obj/structure/patient_monitor/examine(mob/user, distance)
	..(user, distance)
	if (on)
		to_chat(user, SPAN_NOTICE(patient_monitor_reading(patient())))
	else
		to_chat(user, SPAN_NOTICE("It is switched off."))
