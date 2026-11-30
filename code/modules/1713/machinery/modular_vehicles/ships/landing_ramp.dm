// Landing craft (Val, 2026-11-30): a steel boat frame with a bow ramp.
//
// Built from steel with Mechanized Warfare (1943), the bow ramp frame is a
// steel ship frame whose front is a hinged ramp instead of a wall. Put it in
// the bow of a hand-built steel boat: with the ramp up it is an armoured wall
// like any other; lowered, it lies flat and the troops aboard walk straight
// off the bow onto the beach. The Raise/Lower Bow Ramp verb works it from
// beside it, aboard or ashore. Only the front wall changes; the boat still
// stops where the water ends, so run her bow up to the shore first.
// Art: tests/sprites/create_landing_ramp.py ("Mboat_ramp", "Mboat_ramp_open").

/obj/structure/vehicleparts/frame/ship/steel/ramp
	name = "bow ramp frame"
	desc = "A steel ship frame with a heavy hinged ramp across its front. Set it in the bow of a steel boat; lowered, the ramp lets everyone aboard walk off the bow."
	w_front = list("boat_ramp",TRUE,TRUE,20,30,TRUE,FALSE)

/obj/structure/vehicleparts/frame/ship/steel/ramp/proc/ramp_down()
	return w_front.len >= 7 && w_front[7]

// Lowers or raises the ramp. TRUE when it moved.
/obj/structure/vehicleparts/frame/ship/steel/ramp/proc/set_ramp(down, mob/user)
	down = down ? TRUE : FALSE
	if (w_front.len < 7 || w_front[1] == "" || ramp_down() == down)
		return FALSE
	if (w_front[5] <= 0)
		if (user)
			to_chat(user, SPAN_WARNING("The ramp is shot through and jammed."))
		return FALSE
	w_front[1] = down ? "boat_ramp_open" : "boat_ramp"
	w_front[2] = !down
	w_front[7] = down
	update_icon()
	playsound(loc, 'sound/effects/clang.ogg', 70, TRUE)
	if (user)
		user.visible_message(SPAN_NOTICE("[user] [down ? "knocks out the pins and lowers" : "winches up"] the bow ramp."))
	return TRUE

/obj/structure/vehicleparts/frame/ship/steel/ramp/verb/work_bow_ramp()
	set name = "Raise or Lower Bow Ramp"
	set category = null
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || get_dist(H, src) > 1)
		return
	if (!set_ramp(!ramp_down(), H) && !H.incapacitated())
		to_chat(H, SPAN_WARNING("The ramp will not move."))

/obj/structure/vehicleparts/frame/ship/steel/ramp/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Its bow ramp is [ramp_down() ? "down" : "up"]."))
