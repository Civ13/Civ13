// ============================================================
// Dropping paratroops
// ------------------------------------------------------------
// A passenger with a parachute pack on their back hooks up to the static line
// ("Hook up", on the plane). When the pilot turns the jump light green, those
// hooked up go out of the door one after another, one for each tile she
// flies, so a stick lands in a line along her course. The pilot can turn the
// light red again at any time, and a passenger can unhook. Each one jumps as
// they would on their own (aircraft_bailout.dm), without waiting at the door.
// ============================================================

/obj/structure/vehicleparts/axis/aircraft
	// The jumpers hooked up, first out first.
	var/tmp/list/static_line = null
	// TRUE while the jump light is green.
	var/tmp/jump_light = FALSE

/obj/structure/vehicleparts/axis/aircraft/persistence_runtime_var(key)
	return key == "static_line" || key == "jump_light" || ..(key)

/// Returns the reason H cannot jump on the static line, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/hook_up_refusal(mob/living/human/H)
	if (!istype(H) || H.stat || !flight_frame_under(H))
		return "You must be aboard her."
	if (H == driver)
		return "You are flying her."
	if (!door_frame())
		return "She has no door to jump from."
	if (!istype(H.back, /obj/item/weapon/storage/backpack/paratrooper))
		return "You need a parachute pack on your back."
	return null

/// Returns the section of this aircraft H stands on, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_frame_under(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (!T || H.loc != T)
		return null
	// Low over the land, people on the ground stand on the same tiles under her.
	if (aloft_on_surface() && H.aloft_in != src)
		return null
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in T)
		if (F.axis == src)
			return F
	return null

/// Hooks H up to the static line, or unhooks them. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/hook_up(mob/living/human/H)
	if (H in static_line)
		static_line -= H
		to_chat(H, SPAN_NOTICE("You unhook from the static line."))
		return null
	var/why = hook_up_refusal(H)
	if (why)
		return why
	LAZYINITLIST(static_line)
	static_line += H
	H.visible_message(SPAN_NOTICE("[H] hooks up to the static line."), SPAN_NOTICE("You hook up, number [static_line.len] in the stick. You jump when the light goes green."))
	pilot_message(SPAN_NOTICE("[static_line.len] hooked up to jump."))
	return null

/// Returns how many jumpers are hooked up and still able to jump.
/obj/structure/vehicleparts/axis/aircraft/proc/jumpers_ready()
	. = 0
	for (var/mob/living/human/H in static_line)
		if (!hook_up_refusal(H))
			.++

/// Turns the jump light green or red for user. Returns a refusal text or null.
/obj/structure/vehicleparts/axis/aircraft/proc/set_jump_light(green, mob/user)
	if (green)
		if (!airborne())
			return "She must be in the air."
		if (!jumpers_ready())
			return "Nobody is hooked up. Passengers with a parachute pack use Hook up."
	if (jump_light == !!green)
		return null
	jump_light = !!green
	for (var/mob/living/human/H in static_line)
		to_chat(H, green ? SPAN_DANGER("The jump light goes green!") : SPAN_NOTICE("The jump light goes red."))
	if (user)
		to_chat(user, SPAN_NOTICE("Jump light [green ? "green" : "red"]."))
	return null

// Called after each tile she flies.
/// Sends the next hooked up jumper out of the door while the light is green.
/obj/structure/vehicleparts/axis/aircraft/proc/jump_step()
	if (!jump_light)
		return
	while (length(static_line))
		var/mob/living/human/H = static_line[1]
		static_line -= H
		var/obj/structure/vehicleparts/frame/car/aircraft/F = hook_up_refusal(H) ? null : flight_frame_under(H)
		if (!F)
			continue
		if (F.bailout_refusal(H))
			static_line.Insert(1, H) // nothing to land on under her here
			return
		if (H.buckled)
			H.buckled.unbuckle_mob()
		F.bail_out(H, TRUE)
		break
	if (!length(static_line))
		static_line = null
		jump_light = FALSE
		pilot_message(SPAN_NOTICE("The last jumper is out."))

/obj/structure/vehicleparts/frame/car/aircraft/verb/hook_up_verb()
	set name = "Hook up"
	set category = null
	set src in view(0)
	var/mob/living/human/H = usr
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft()
	if (!istype(H) || H.incapacitated() || !A)
		return
	var/why = A.hook_up(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/jump_light_verb()
	set name = "Jump light"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/why = A.set_jump_light(!A.jump_light, usr)
	if (why)
		to_chat(usr, SPAN_WARNING(why))
