/obj/machinery/washing_machine
	name = "washing machine"
	desc = "A washing machine."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "washing_machine_2"
	density = 1
	anchored = 1
	var/state = 2
	//1 = empty, open door
	//2 = empty, closed door
	//3 = full, open door
	//4 = full, closed door
	//5 = running
	var/list/washing = list()
	var/list/disallowed_types = list() //For future use, when something can't be washed in the machine.
	var/water_stored = 0
	// Mapped machines keep their own mains supply; the crafted piped model draws pumped water.
	var/needs_pipe_water = FALSE
	// One loaded soap or detergent dose, spent by the next finished cycle.
	var/detergent_resist = 0
	var/detergent_ticks = 0
	var/detergent_name = null
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;id;water_stored;detergent_resist;detergent_ticks;detergent_name"

#define WASHING_MACHINE_WATER 20

/obj/machinery/washing_machine/piped
	name = "piped washing machine"
	desc = "A washing machine that needs a pumped pipe network with water."
	needs_pipe_water = TRUE

/obj/machinery/washing_machine/New()
	..()
	fluid_mark_dirty()

/obj/machinery/washing_machine/Destroy()
	fluid_mark_dirty()
	return ..()

/obj/machinery/washing_machine/after_load()
	. = ..()
	// The wash list is not saved: rebuild it from what is still inside. A cycle
	// interrupted by the save stops with the door closed.
	washing.Cut()
	for (var/obj/item/I in contents)
		if (istype(I, /obj/item/clothing) || istype(I, /obj/item/weapon/bedsheet))
			washing += I
	state = washing.len ? 4 : 2
	update_icon()
	fluid_mark_dirty()

/obj/machinery/washing_machine/fluid_demand_tier()
	return (anchored && needs_pipe_water) ? FLUID_TIER_SINK : 0

/obj/machinery/washing_machine/fluid_demand(id)
	if (!needs_pipe_water || !anchored || id != "water")
		return 0
	return max(0, WASHING_MACHINE_WATER - water_stored)

/obj/machinery/washing_machine/fluid_receive(id, amount, data)
	var/taken = min(amount, fluid_demand(id))
	if (taken <= 0)
		return 0
	water_stored += taken
	return taken

/obj/machinery/washing_machine/examine(mob/user, distance)
	..(user, distance)
	if (needs_pipe_water)
		to_chat(user, SPAN_NOTICE("Water in the machine: [round(water_stored)]/[WASHING_MACHINE_WATER] units."))
	if (detergent_ticks > 0)
		to_chat(user, SPAN_NOTICE("A dose of [detergent_name] is loaded for the next wash."))

/// Returns TRUE when the machine is anchored and has enough piped or aqueduct water for a wash.
/obj/machinery/washing_machine/proc/wash_water_available()
	if (fluid_networks_dirty)
		fluid_rebuild_networks()
	return anchored && water_stored >= WASHING_MACHINE_WATER

/obj/machinery/washing_machine/proc/aqueduct_joins()
	return anchored && needs_pipe_water

/// Tops the washing machine up from an adjacent wet aqueduct piece. Returns TRUE when it took water.
/obj/machinery/washing_machine/proc/aqueduct_fill(limit)
	if (!anchored || !needs_pipe_water)
		return FALSE
	var/room = max(0, WASHING_MACHINE_WATER - water_stored)
	if (room <= 0)
		return FALSE
	if (limit <= 0)
		aqueduct_fed_units = -1
		return FALSE
	var/taken = min(room, limit)
	water_stored += taken
	aqueduct_fed_units = taken
	return TRUE

/// Takes the water for a wash from the pipe supply. Returns FALSE if there is not enough.
/obj/machinery/washing_machine/proc/reserve_wash_water()
	if (!needs_pipe_water)
		return TRUE
	if (!wash_water_available())
		return FALSE
	water_stored -= WASHING_MACHINE_WATER
	return TRUE

/obj/machinery/washing_machine/verb/start()
	set name = "Start Washing"
	set category = null
	set src in oview(1)

	if(!istype(usr, /mob/living/human))
		return

	if(state != 4)
		if (state == 5)
			to_chat(usr, "The washing machine is already running.")
		else if (state == 3)
			to_chat(usr, "You need to close the door first.")
		else
			to_chat(usr, "You need to fill the washing machine with something.")
		return
	if (!reserve_wash_water())
		to_chat(usr, SPAN_WARNING("\The [src] needs a connected pipe network and [WASHING_MACHINE_WATER] units of water to wash."))
		return
	state = 5
	update_icon()
	sleep(200)
	if (QDELETED(src))
		return
	complete_wash()

// A finished cycle cleans everything still inside, like washing it at a sink.
/// Finishes the wash, cleaning blood and fleas from what is inside.
/obj/machinery/washing_machine/proc/complete_wash()
	for(var/atom/A in washing)
		if (QDELETED(A) || A.loc != src)
			washing -= A
			continue
		A.clean_blood()
	for(var/obj/item/clothing/C in washing)
		C.dirtyness = -100
		C.fleas = FALSE
		C.apply_laundry_treatment(detergent_resist, detergent_ticks)
	detergent_resist = 0
	detergent_ticks = 0
	detergent_name = null
	state = 4
	update_icon()

#undef WASHING_MACHINE_WATER

/obj/machinery/washing_machine/update_icon()
	icon_state = "washing_machine_[state]"

/obj/machinery/washing_machine/attackby(obj/item/weapon/W as obj, mob/user as mob)

	if(is_type_in_list(W, disallowed_types))
		to_chat(user, SPAN_WARNING("You can't fit \the [W] inside."))
		return

	else if(W.laundry_resist() > 0)
		load_detergent(W, user)
		return

	else if(istype(W, /obj/item/clothing) || istype(W, /obj/item/weapon/bedsheet))
		if(washing.len < 5)
			if(state in list(1, 3))
				var/mob/living/loader = user
				if (!istype(loader) || !loader.transfer_held_item_to(W, src))
					to_chat(user, SPAN_WARNING("You can't put \the [W] in \the [src] unless you can let go of it."))
					return
				washing += W
				state = 3
			else
				to_chat(user, SPAN_NOTICE("You can't put the item in right now."))
		else
			to_chat(user, SPAN_NOTICE("The washing machine is full!"))
	else
		..()
	update_icon()

// Takes one dose from a soap bar or detergent box for the next cycle.
/// Loads detergent W into the machine for user. Returns FALSE if busy or already loaded.
/obj/machinery/washing_machine/proc/load_detergent(obj/item/W, mob/user)
	if (state == 5)
		to_chat(user, SPAN_WARNING("\The [src] is busy."))
		return FALSE
	if (detergent_ticks > 0)
		to_chat(user, SPAN_NOTICE("\The [src] already has [detergent_name] loaded."))
		return FALSE
	detergent_resist = W.laundry_resist()
	detergent_ticks = W.laundry_ticks()
	detergent_name = W.name
	to_chat(user, SPAN_NOTICE("You add some [W.name] to \the [src]."))
	W.use_laundry_dose(user)
	return TRUE

/obj/machinery/washing_machine/attack_hand(mob/user as mob)
	switch(state)
		if(1)
			state = 2
		if(2)
			state = 1
			for(var/atom/movable/O in washing)
				O.loc = src.loc
			washing.Cut()
		if(3)
			state = 4
		if(4)
			state = 3
			for(var/atom/movable/O in washing)
				O.loc = src.loc
			washing.Cut()
			state = 1
		if(5)
			to_chat(user, SPAN_WARNING("The [src] is busy."))
	update_icon()

