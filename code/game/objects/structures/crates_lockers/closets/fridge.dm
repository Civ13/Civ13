
/obj/structure/closet/fridge
	name = "refrigerator"
	icon_state = "fridge1"
	icon_closed = "fridge"
	icon_opened = "fridgeopen"
	storage_capacity = MOB_MEDIUM
	powerneeded = 5
	not_movable = FALSE
	anchored = TRUE
	health = 3000

/obj/structure/closet/fridge/New()
	..()
	if (powerneeded > 0)
		processing_objects |= src

/obj/structure/closet/fridge/after_load()
	. = ..()
	if (powerneeded > 0)
		processing_objects |= src

/obj/structure/closet/fridge
	var/tmp/was_cold = null // refrigeration_powered() at the last tick; food measures again when it flips

// Reserve the refrigerator's load once per object tick, not once per stored item.
/obj/structure/closet/fridge/process()
	var/cold = refrigeration_powered()
	if (cold != was_cold)
		was_cold = cold
		food_keeping_changed(src)
	if (!powersource)
		return
	if (!anchored || powerneeded <= 0)
		if (powersource.power_consumers[src] || grid_power_request_until)
			powersource.update_power(-powerneeded, 1, src)
		return
	draw_cable_power()

/// Returns TRUE when the fridge is anchored and fully powered by its cable.
/obj/structure/closet/fridge/proc/refrigeration_powered()
	if (anchored && powerneeded > 0 && outbreak_powered(src)) // outbreak/utilities.dm
		return TRUE
	var/obj/structure/cable/C = powersource
	return anchored && powerneeded > 0 && C && !QDELETED(C) && C.powered && C.currentflow <= C.powerflow && C.power_consumers[src] == powerneeded && (src in C.connections) && cable_reach(C) && !smart_power_cut() && C.reservation_engines_running()

/obj/structure/closet/fridge/update_icon()
	if (!opened)
		icon_state = icon_closed
	else
		icon_state = icon_opened

/obj/structure/closet/fridge/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/wrench))
		if (powersource)
			to_chat(user, "<span class='notice'>Remove the cables first.</span>")
			return
		visible_message("<span class='warning'>[user] starts to [anchored ? "unsecure" : "secure"] \the [src] [anchored ? "from" : "to"] the ground.</span>")
		playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
		var/was_anchored = anchored
		if (do_after(user,50,src))
			if (powersource || anchored != was_anchored)
				return
			visible_message("<span class='warning'>[user] [anchored ? "unsecures" : "secures"] \the [src] [anchored ? "from" : "to"] the ground.</span>")
			anchored = !anchored
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (!anchored)
			to_chat(user, "<span class='notice'>Secure the [src] with a wrench first.</span>")
			return
		if (powersource)
			to_chat(user, "There's already a cable connected here! Split it further from the [src].")
			return
		var/obj/item/stack/cable_coil/CC = W
		SET_LAZY(powersource, CC.place_turf(get_turf(src), user, turn(get_dir(user,src),180)))
		if (!powersource)
			return
		powersource.connections += src
		var/opdir1 = 0
		var/opdir2 = 0
		if (powersource.tiledir == "horizontal")
			opdir1 = 4
			opdir2 = 8
		else if  (powersource.tiledir == "vertical")
			opdir1 = 1
			opdir2 = 2
		powersource.update_icon()

		if (opdir1 != 0 && opdir2 != 0)
			for(var/obj/structure/cable/NCOO in storey_contents(get_turf(get_step(powersource,opdir1)), src))
				if ((NCOO.tiledir == powersource.tiledir) && NCOO != powersource)
					if (!(powersource in NCOO.connections) && !list_cmp(powersource.connections, NCOO.connections))
						NCOO.connections += powersource
					if (!(NCOO in powersource.connections) && !list_cmp(powersource.connections, NCOO.connections))
						powersource.connections += NCOO
					to_chat(user, "You connect the two cables.")

			for(var/obj/structure/cable/NCOC in storey_contents(get_turf(get_step(powersource,opdir2)), src))
				if ((NCOC.tiledir == powersource.tiledir) && NCOC != powersource)
					if (!(powersource in NCOC.connections) && !list_cmp(powersource.connections, NCOC.connections))
						NCOC.connections += powersource
					if (!(NCOC in powersource.connections) && !list_cmp(powersource.connections, NCOC.connections))
						powersource.connections += NCOC
		to_chat(user, "You connect the cable to the [src].")
	else
		..()

/obj/structure/closet/fridge/icebox
	name = "ice box"
	powerneeded = 0

/obj/structure/closet/fridge/icecreamcooler
	name = "icecream cooler"
	icon_state = "icecream_cooler1"
	icon_closed = "icecream_cooler"
	icon_opened = "icecream_cooler_open"
	powerneeded = 0

/obj/structure/closet/fridge/icecreamcooler/open()
	// The cooler keeps its density with the lid open.
	return try_open_lid()
