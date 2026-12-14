// The recompression chamber and the dive computer.
//
// The bends pass on their own, slowly, faster lying down (scuba.dm). A
// recompression chamber cures them in minutes: the diver is pressed back down
// with air so the bubbles dissolve, then brought up slowly. Cabled to power,
// it treats whoever uses it with an empty hand, or the person they are
// pulling.
//
// A dive computer on the wrist tells a diver how deep they are, what they
// breathe, how much is left and what stops they owe.

#define RECOMPRESSION_SECONDS_PER_BENDS 0.5 // treatment time a point of bends
#define RECOMPRESSION_MIN_TIME (20 SECONDS)
#define RECOMPRESSION_CHECK_STEP (5 SECONDS) // how often patient and power are checked
#define DIVE_COMPUTER_NITROGEN_SAFE 60 // SCUBA_BENDS_SAFE in scuba.dm
#define DIVE_COMPUTER_HELIUM_SAFE 30 // SCUBA_HELIUM_SAFE in scuba.dm

/obj/structure/recompression_chamber
	name = "recompression chamber"
	desc = "A short steel pressure tube with a hatch and a bunk, and an electric air compressor. Cable it to power. Use it with an empty hand to treat your own bends, or the bends of the person you are pulling."
	icon = 'icons/obj/gas_works.dmi'
	icon_state = "recompression_chamber"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2
	var/tmp/treating = FALSE // a treatment is running

/obj/structure/recompression_chamber/Destroy()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/recompression_chamber/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return TRUE
	return ..()

/obj/structure/recompression_chamber/attack_hand(mob/user)
	var/mob/living/human/patient = user.pulling
	if (!istype(patient))
		patient = user
	treat(patient, user)
	return TRUE

/// Returns how long treating bends of severity takes.
/proc/recompression_time(severity)
	return max(RECOMPRESSION_MIN_TIME, round(severity * RECOMPRESSION_SECONDS_PER_BENDS) SECONDS)

/// Treats patient's bends, run by user. Returns TRUE when cured.
/obj/structure/recompression_chamber/proc/treat(mob/living/human/patient, mob/user)
	if (!istype(patient))
		return FALSE
	if (patient.saturation_zone)
		to_chat(user, SPAN_WARNING("[patient == user ? "You are" : "[patient] is"] saturated: only a saturation chamber brings a saturated diver home."))
		return FALSE
	if (patient.bends <= 0)
		to_chat(user, SPAN_NOTICE("[patient == user ? "You have" : "[patient] has"] no bends to treat."))
		return FALSE
	if (treating)
		to_chat(user, SPAN_WARNING("\The [src] is already treating someone."))
		return FALSE
	if (!draw_cable_power())
		to_chat(user, SPAN_WARNING("\The [src] has no power for its compressor."))
		return FALSE
	treating = TRUE
	var/time = recompression_time(patient.bends)
	user.visible_message(SPAN_NOTICE("[user] seals [patient == user ? "themselves" : patient] into \the [src] and starts the compressor."), SPAN_NOTICE("The chamber hisses up to pressure. The treatment takes about [round(time / 10)] seconds."))
	// Run in short stretches: the patient must stay in the chamber and the
	// compressor must keep its power the whole time.
	var/ok = TRUE
	var/powered = TRUE
	var/left = time
	while (left > 0)
		var/step = min(left, RECOMPRESSION_CHECK_STEP)
		if (!do_after(user, step, src) || QDELETED(patient) || get_dist(patient, src) > 1)
			ok = FALSE
			break
		if (!draw_cable_power())
			powered = FALSE
			break
		left -= step
	treating = FALSE
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	if (!ok)
		return FALSE
	if (!powered)
		to_chat(user, SPAN_WARNING("\The [src] lost power and the treatment stopped."))
		return FALSE
	patient.bends = 0
	to_chat(patient, SPAN_NOTICE("The pressure eases off slowly. The ache in your joints is gone."))
	return TRUE

// ---- The dive computer ----

/obj/item/dive_computer
	name = "dive computer"
	desc = "A chunky diver's gauge with a small screen, on a strap. Use it in hand under the water to read your depth, your gas and the stops you owe."
	icon = 'icons/obj/clothing/diving.dmi'
	icon_state = "dive_computer"
	w_class = ITEM_SIZE_SMALL

/obj/item/dive_computer/attack_self(mob/user)
	var/mob/living/human/H = user
	if (!istype(H))
		return
	for (var/line in H.dive_computer_lines())
		to_chat(H, SPAN_NOTICE(line))

/// Returns the lines a dive computer shows this human.
/mob/living/human/proc/dive_computer_lines()
	. = list()
	var/zone = dive_zone(get_turf(src))
	if (!zone)
		var/obj/structure/habitat_core/C = habitat_core_of(src)
		if (C && C.submerged())
			zone = C.sea_zone
	var/obj/structure/loft/sea_water/W = sea_storey_under(src)
	if (W)
		. += "Depth: [-W.storey] storey\s, [sea_zone_name(zone)]."
	else if (zone)
		. += "Depth: [sea_zone_name(zone)]."
	else
		. += "Depth: at the surface."
	var/obj/item/pressure_tank/A = back
	if (istype(A))
		var/rate = istype(wear_suit, /obj/item/clothing/suit/pressure_suit) ? pressure_suit_air_rate() : scuba_air_rate()
		. += "Gas: [dive_mix_name(A.gas_mix)], about [round(A.air_seconds / rate / 60)] minute\s left."
	else
		. += "Gas: no tank on your back."
	if (saturation_zone)
		. += "Saturated at [sea_zone_name(saturation_zone)]. Decompress in a saturation chamber to go home."
	else
		var/helium_stop = helium_load > DIVE_COMPUTER_HELIUM_SAFE
		var/nitrogen_stop = nitrogen_load > DIVE_COMPUTER_NITROGEN_SAFE
		if (helium_stop)
			. += "Deep stop: wait in open water until the helium clears ([round(helium_load)] load)."
		if (nitrogen_stop)
			. += "Safety stop: rest on the shelf or ascend slowly ([round(nitrogen_load)] load)."
		if (!helium_stop && !nitrogen_stop)
			. += "No stops needed."
	if (bends > 0)
		. += "Warning: you have the bends."

#undef RECOMPRESSION_SECONDS_PER_BENDS
#undef RECOMPRESSION_MIN_TIME
#undef RECOMPRESSION_CHECK_STEP
#undef DIVE_COMPUTER_NITROGEN_SAFE
#undef DIVE_COMPUTER_HELIUM_SAFE
