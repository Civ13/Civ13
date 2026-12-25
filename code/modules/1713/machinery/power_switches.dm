// Switches on cable runs (Val 2026-12-14): "Cable runs should be able to be
// connected to switches for various applications, including but not limited
// to lights." See docs/power-grid-service.md, "Switches".
//
// A switch is a protection device (power_protection.dm) that never trips: it
// sits in the cable on its tile and, while off, the cable there carries
// nothing, so everything beyond it goes dead - lights, outlets, pumps,
// machines. Secure it on the cable with a wrench, or fix it to a wall beside
// the cable (wall_mount.dm). The grid control panel lists and works it.
// - Line switch: by hand.
// - Time switch: on during the times of day set on its dial (Alt-click).
// - Daylight switch: on from dusk until morning.
// Automatic switches act when the time of day changes
// (apply_time_of_day_effects, lighting_system.dm), never on a tick. Switching
// one by hand holds it until the next change.

/obj/structure/power_protection/line_switch
	name = "line switch"
	desc = "A hand switch for a cable run. Secure it on the cable with a wrench, or fix it to a wall beside the cable with a hammer, then click it to switch everything fed through it on or off: lights, outlets, pumps or machines."
	icon_state = "line_switch"
	base_state = "line_switch"
	auto_trip = FALSE
	hand_switch = TRUE
	trip_rating = 0
	settings = null

/obj/structure/power_protection/line_switch/open_state_suffix()
	return "_off"

/obj/structure/power_protection/line_switch/hand_switch_message()
	return "You switch \the [src] [open ? "off" : "on"]."

/obj/structure/power_protection/line_switch/examine(mob/user)
	..()
	switch_schedule_examine(user)

// Secured on a cable, an automatic switch takes up its schedule at once.
/obj/structure/power_protection/line_switch/attach_cable()
	. = ..()
	if (.)
		follow_schedule(time_of_day)

/// Tells user when an automatic switch acts. Nothing for a hand switch.
/obj/structure/power_protection/line_switch/proc/switch_schedule_examine(mob/user)
	return

/// Whether an automatic switch should be on at time of day phase, or null for a hand switch.
/obj/structure/power_protection/line_switch/proc/scheduled_on(phase)
	return null

/// Sets an automatic switch to its schedule for phase. Returns TRUE when it moved.
/obj/structure/power_protection/line_switch/proc/follow_schedule(phase)
	var/want = scheduled_on(phase)
	if (isnull(want) || !in_service() || open == !want)
		return FALSE
	open = !want
	tripped = FALSE
	apply_state()
	return TRUE

// ---------------------------------------------------------------- time switch

/obj/structure/power_protection/line_switch/time_switch
	name = "time switch"
	desc = "A clockwork time switch for a cable run. It switches everything fed through it on during the times of day set on its dial and off at other times. Alt-click it to set the dial; click it to switch it by hand until the next change. Secure it on the cable with a wrench, or fix it to a wall beside the cable with a hammer."
	icon_state = "time_switch"
	base_state = "time_switch"
	var/list/on_phases = list("Evening", "Night", "Dark Night") // saved

/obj/structure/power_protection/line_switch/time_switch/scheduled_on(phase)
	if (!length(on_phases))
		return null
	return (phase in on_phases) ? TRUE : FALSE

/obj/structure/power_protection/line_switch/time_switch/switch_schedule_examine(mob/user)
	to_chat(user, length(on_phases) ? "Its dial is set to be on: [english_list(on_phases)]." : "Its dial has no times set, so it stays as last switched.")

/obj/structure/power_protection/line_switch/time_switch/AltClick(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	var/list/choices = list()
	for (var/phase in power_switch_phases())
		choices["[phase][(phase in on_phases) ? " (on)" : ""]"] = phase
	var/pick = player_input(H, "Pick a time of day to set it on or off on the dial.", "Time switch", null, "list", choices, TRUE)
	if (!pick || !choices[pick] || H.incapacitated() || !within_reach(H, src))
		return
	var/phase = choices[pick]
	if (phase in on_phases)
		on_phases -= phase
	else
		on_phases += phase
	to_chat(H, "You set \the [src] to be [(phase in on_phases) ? "on" : "off"] during the [lowertext(phase)].")
	follow_schedule(time_of_day)

/// The times of day in order, for time switch dials.
/proc/power_switch_phases()
	return list("Early Morning", "Morning", "Midday", "Afternoon", "Evening", "Night", "Dark Night")

// ---------------------------------------------------------------- daylight switch

/obj/structure/power_protection/line_switch/daylight_switch
	name = "daylight switch"
	desc = "A photocell switch for a cable run. It switches everything fed through it on at dusk and off in the morning, for street lamps, yard lights and signs. Click it to switch it by hand until the next change. Secure it on the cable with a wrench, or fix it to a wall beside the cable with a hammer."
	icon_state = "daylight_switch"
	base_state = "daylight_switch"

/obj/structure/power_protection/line_switch/daylight_switch/scheduled_on(phase)
	// A polar winter day is dark too, and a midnight sun keeps the lamps off (sun_shadows.dm).
	if (sun_is_down(phase))
		return TRUE
	// Dusk and dawn come only on a day whose sun sets.
	return (phase == "Evening" || phase == "Early Morning") && sun_is_down("Night")

/obj/structure/power_protection/line_switch/daylight_switch/switch_schedule_examine(mob/user)
	to_chat(user, "It is on from dusk until morning.")

// ---------------------------------------------------------------- time of day

/// Moves every automatic switch to its schedule for time of day phase. Returns how many moved.
/proc/power_switches_time_step(phase)
	. = 0
	for (var/obj/structure/power_protection/line_switch/S in power_protection_devices())
		if (!QDELETED(S) && S.follow_schedule(phase))
			.++
