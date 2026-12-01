// War rockets (docs/war-rockets.md).
//
// Iron-cased black-powder rockets on a long guide stick, fired from a light
// iron launching frame: the Mysorean and Congreve rockets of the late 1700s
// and early 1800s. A frame is far lighter than a cannon and throws a bursting
// rocket a long way, but wildly: the rocket artillery firing code
// (siege/piece.dm) scatters it by a fifth of the range, and its burst is
// smaller than a modern rocket's.
//
// Cannon (1713) makes the frame and the rockets. Load a rocket into the frame,
// aim it like any piece of artillery and fire.

/obj/structure/cannon/rocket/war_frame
	name = "war rocket frame"
	desc = "A light iron trough on folding legs that launches an iron-cased war rocket on its guide stick. It reaches far and bursts on landing, but no two rockets fly alike."
	icon = 'icons/obj/war_rockets.dmi'
	icon_state = "rocket_frame"
	ammotype = /obj/item/cannon_ball/rocket/war
	firedelay = 15
	minrange = 10
	maxrange = 45
	max_loaded = 1
	not_disassemblable = FALSE

/obj/structure/cannon/rocket/war_frame/New()
	..()
	refresh_frame()

/obj/structure/cannon/rocket/war_frame/after_load()
	..()
	refresh_frame()

/// Updates the rocket frame's icon from whether it holds rockets.
/obj/structure/cannon/rocket/war_frame/proc/refresh_frame()
	icon_state = loaded.len ? "rocket_frame_loaded" : "rocket_frame"

/obj/structure/cannon/rocket/war_frame/attackby(obj/item/W, mob/M)
	. = ..()
	refresh_frame()

/obj/structure/cannon/rocket/war_frame/rocket_launched()
	refresh_frame()

/obj/structure/cannon/rocket/war_frame/rocket_burst(turf/target)
	explosion(target, 0, 1, 2, 3)

/obj/item/cannon_ball/rocket/war
	name = "war rocket"
	desc = "An iron case packed with black powder on a long wooden guide stick, with a bursting charge in its head. Load it into a war rocket frame."
	icon = 'icons/obj/war_rockets.dmi'
	icon_state = "war_rocket"
	item_state = "war_rocket"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/war_rockets.dmi',
		slot_r_hand_str = 'icons/obj/war_rockets.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "war_rocket_l",
		slot_r_hand_str = "war_rocket_r",
		)
	value = 12

/obj/item/cannon_ball/rocket/war/ex_act()
	var/turf/T = get_turf(src)
	explosion(T, 0, 0, 1, 2)
	qdel(src)
