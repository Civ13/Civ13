// Wall light switches (Val 2026-12-14, from the showcase video review: "Can
// they be wired to light switches?").
//
// A switch hangs on a wall like the wall outlet: crafted facing the wall, it is
// drawn on the wall's face and shows from inside the room. Flipping it works
// every electric light (electric_lights.dm) in its closed room on its storey;
// outside a closed room it works the electric lights within LIGHT_SWITCH_REACH
// tiles. When any of those lights is on, a flip turns them all off, otherwise
// all on, so two switches in one room (say at both ends of a stair) agree.
// Each light keeps its own pull switch.

#define LIGHT_SWITCH_REACH 5

/obj/structure/light_switch
	name = "light switch"
	desc = "A switch plate on the wall. It works every electric light in its room, or the electric lights close by when it is outdoors."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "light_switch"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	not_movable = TRUE
	not_disassemblable = FALSE
	layer = 3.1
	/// TRUE when the last flip turned its lights on; only the picture.
	var/on = FALSE

/obj/structure/light_switch/New()
	..()
	draw_on_wall()

/obj/structure/light_switch/after_load()
	..()
	draw_on_wall()

/obj/structure/light_switch/set_dir(new_dir)
	. = ..()
	draw_on_wall()

/obj/structure/light_switch/update_icon()
	icon_state = on ? "light_switch_on" : "light_switch"

/// Draws the plate on the face of the wall on its dir side, past the tile edge.
/obj/structure/light_switch/proc/draw_on_wall()
	pixel_x = (dir == EAST) ? 11 : ((dir == WEST) ? -11 : 0)
	pixel_y = (dir == NORTH) ? 13 : ((dir == SOUTH) ? -13 : 0)
	update_icon()

/// Returns the electric lights this switch works.
/obj/structure/light_switch/proc/switched_lights()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/my_storey = storey_of(src)
	var/list/room = room_description_tiles(here, my_storey) // room_descriptions.dm
	if (islist(room))
		for (var/turf/T in room)
			for (var/obj/structure/light_fixture/electric/L in T) // any storey: the storey is checked below
				if (storey_of(L) == my_storey)
					. += L
		return
	for (var/obj/structure/light_fixture/electric/L in range(LIGHT_SWITCH_REACH, here))
		if (storey_of(L) == my_storey)
			. += L

/// Flips the switch: all its lights off when any is on, else all on. Returns the new state, or null with no lights.
/obj/structure/light_switch/proc/flip()
	var/list/lights = switched_lights()
	if (!lights.len)
		return null
	var/any_on = FALSE
	for (var/obj/structure/light_fixture/electric/L in lights)
		if (L.switched_on)
			any_on = TRUE
			break
	for (var/obj/structure/light_fixture/electric/L in lights)
		if (any_on)
			if (L.switched_on)
				L.switch_off()
		else if (!L.switched_on)
			L.switch_on()
	on = !any_on
	update_icon()
	return on

/obj/structure/light_switch/attack_hand(mob/user)
	var/result = flip()
	playsound(src, 'sound/machines/click.ogg', 30, TRUE)
	if (isnull(result))
		to_chat(user, SPAN_NOTICE("You flip \the [src], but no electric light is wired to it here."))
		return
	user.visible_message(SPAN_NOTICE("[user] flips \the [src] [result ? "on" : "off"]."), SPAN_NOTICE("You flip \the [src] [result ? "on" : "off"]."))

/obj/structure/light_switch/examine(mob/user)
	..()
	var/count = length(switched_lights())
	to_chat(user, count ? "It works [count] electric light\s." : "No electric light is wired to it here.")

#undef LIGHT_SWITCH_REACH
