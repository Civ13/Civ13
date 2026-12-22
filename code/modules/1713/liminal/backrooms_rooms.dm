// Turfs, lights and half-swallowed furniture of the Backrooms rooms
// (tools/liminal_maps/rooms.py). Art: tests/sprites/create_backrooms.py.

/turf/wall/backrooms
	name = "papered wall"
	desc = "Yellow wallpaper, printed with small arrows. They all point up."
	icon = 'icons/turf/backrooms_walls.dmi'
	icon_state = "paper0"
	/// First part of the icon state; the junction with the walls around it (0-15) follows.
	var/skin = "paper"

/turf/wall/backrooms/New(newloc)
	..(newloc, "concrete")

/turf/wall/backrooms/update_material()
	..()
	name = initial(name)
	desc = initial(desc)

// The skins carry their own colours, so the state goes on the turf itself
// instead of the shared wall overlays.
/turf/wall/backrooms/set_wall_state(new_state)
	if (!material)
		return
	if (new_state)
		last_state = new_state
	else if (!last_state)
		return
	overlays.Cut()
	damage_overlay = FALSE
	icon_state = "[skin][text2num(copytext(last_state, length(material.icon_base) + 1)) || 0]"

/turf/wall/backrooms/can_join_with(atom/W)
	return istype(W, /turf/wall/backrooms)

/turf/wall/backrooms/rot
	name = "stained wall"
	desc = "The wallpaper is brown with damp and has started to lift."
	icon_state = "rot0"
	skin = "rot"

/turf/wall/backrooms/tile
	name = "tiled wall"
	desc = "Clean white tiles. The grout is still wet."
	icon_state = "tile0"
	skin = "tile"

/turf/wall/backrooms/block
	name = "block wall"
	desc = "Bare concrete blocks."
	icon_state = "block0"
	skin = "block"

// No flooring datum: the map picks each tile's state, and nothing redraws it.
/turf/floor/carpet/backrooms
	name = "old carpet"
	desc = "Mono-yellow carpet, worn flat."
	icon = 'icons/turf/backrooms_floors.dmi'
	icon_state = "carpet0"
	initial_flooring = null

/turf/floor/carpet/backrooms/damp
	name = "damp carpet"
	desc = "It squelches. The water has no smell."
	icon_state = "damp0"

/turf/floor/carpet/backrooms/office
	name = "office carpet"
	desc = "Grey carpet tiles, all laid the same way."
	icon_state = "office0"

/turf/floor/plating/backrooms_pool
	name = "white tiles"
	desc = "Small white tiles, warm to the touch."
	icon = 'icons/turf/backrooms_floors.dmi'
	icon_state = "pool"

/turf/floor/plating/backrooms_pool/flooded
	name = "flooded tiles"
	desc = "Clear, lukewarm water, ankle deep."
	icon_state = "flooded"
	move_delay = 1

/turf/floor/plating/backrooms_treads
	name = "stairs"
	desc = "Shallow steps, going down."
	icon = 'icons/turf/backrooms_floors.dmi'
	icon_state = "treads0"

/obj/structure/lamp/lamp_big/alwayson/backrooms
	name = "ceiling light"
	desc = "A fluorescent panel set into the ceiling. It hums."
	icon = 'icons/obj/backrooms_light.dmi'
	icon_state = "panel_on"
	base_icon = "panel"
	light_amt = 5
	brightness_color = "#fff1b8"
	not_movable = TRUE
	mouse_opacity = 0
	alpha = 70
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/structure/lamp/lamp_big/alwayson/backrooms/dead
	desc = "A fluorescent panel set into the ceiling. It is dark."
	icon_state = "panel_broken"
	lamp_broken = TRUE
	on = FALSE

// Furniture the building has started to swallow. It borrows the looks of an
// ordinary piece (`prop`) and loses the part that has gone into the floor or
// wall, so it needs no sprites of its own.
/obj/structure/swallowed
	name = "furniture"
	desc = "Part of it is gone, and there is no gap where it went in."
	icon = 'icons/effects/effects.dmi'
	icon_state = "nothing"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	/// Type of the ordinary piece this looks like.
	var/prop = null
	/// Side the piece went in by: a cardinal direction, SOUTH for the floor.
	var/into = SOUTH
	/// Pixels of the picture that have gone in.
	var/depth = 0
	/// Clockwise turn of the picture in degrees, before it goes in.
	var/turned = 0

/obj/structure/swallowed/New()
	..()
	if (!ispath(prop, /obj))
		return
	var/obj/model = prop
	name = initial(model.name)
	layer = max(initial(model.layer), layer)
	icon = swallowed_icon(initial(model.icon), initial(model.icon_state))
	icon_state = ""

/// Returns the picture of a piece with the swallowed part cut off, made once per piece, side and depth.
/obj/structure/swallowed/proc/swallowed_icon(base_icon, base_state)
	var/static/list/made
	LAZYINITLIST(made)
	var/key = "[base_icon]-[base_state]-[dir]-[into]-[depth]-[turned]"
	if (!made[key])
		var/icon/I = new(base_icon, base_state, dir, 1)
		if (turned)
			I.Turn(turned)
		// Shifting without wrapping drops what crosses the edge of the picture.
		if (depth)
			I.Shift(into, depth)
		made[key] = I
	return made[key]

/obj/structure/swallowed/attack_hand(mob/user)
	to_chat(user, SPAN_NOTICE("You pull at \the [src]. It might as well be part of the building."))

/obj/structure/swallowed/attackby(obj/item/W, mob/user)
	return attack_hand(user)

/obj/structure/swallowed/ex_act()
	return
