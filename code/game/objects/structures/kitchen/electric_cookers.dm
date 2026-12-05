// Electric cookers: the electric stove, griddle and fryer.
//
// They are made from steel once Electricity is known (material_recipes_global.txt,
// research_node.dm) and still burn wood or coal like any oven. Wrench one down
// and drag an adjacent laid cable onto it, and switching it on with no fuel
// inside draws power from the grid for one cooking cycle instead. The draw is
// released when the cycle ends.

#define ELECTRIC_COOKER_POWER 4

/obj/structure/oven
	var/electric_cooker = FALSE // Can run one cooking cycle on cable power.

/obj/structure/oven/stove
	electric_cooker = TRUE
	powerneeded = ELECTRIC_COOKER_POWER

/obj/structure/oven/stove/old
	desc = "An old stove that burns wood or coal."
	electric_cooker = FALSE // The gas stove burns its own fuel only.
	powerneeded = 0

/obj/structure/oven/griddle
	electric_cooker = TRUE
	powerneeded = ELECTRIC_COOKER_POWER

/obj/structure/oven/fryer
	electric_cooker = TRUE
	powerneeded = ELECTRIC_COOKER_POWER

/obj/structure/oven/stove/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (electric_cooker_take_cable(O, H))
		return
	return ..()

/obj/structure/oven/griddle/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (electric_cooker_take_cable(O, H))
		return
	return ..()

/obj/structure/oven/fryer/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (electric_cooker_take_cable(O, H))
		return
	return ..()

/// Connects the cable O dragged onto this electric cooker by H. Returns TRUE when O was a cable.
/obj/structure/oven/proc/electric_cooker_take_cable(atom/movable/O, mob/living/human/H)
	if (!electric_cooker || !istype(O, /obj/structure/cable))
		return FALSE
	if (!anchored)
		to_chat(H, SPAN_WARNING("Wrench \the [src] down before wiring it."))
		return TRUE
	civ_attach_cable(O, H)
	if (powersource == O)
		to_chat(H, SPAN_NOTICE("You wire \the [src] to \the [O]."))
	return TRUE

// Called from oven attack_hand() before the fuel check.
/// Gives an unfuelled electric cooker one cycle of heat from its cable. Returns TRUE when powered.
/obj/structure/oven/proc/electric_cooker_charge(mob/living/human/H)
	if (!electric_cooker || on || fuel > 0 || !anchored || !isturf(loc))
		return FALSE
	if (!draw_cable_power())
		return FALSE
	fuel += fuel_per_cycle
	addtimer(CALLBACK(src, PROC_REF(electric_cooker_release)), cooking_time + 1)
	return TRUE

/// Releases the cable draw once the cooker has stopped. Returns TRUE when released.
/obj/structure/oven/proc/electric_cooker_release()
	if (QDELETED(src) || !powersource)
		return FALSE
	if (on)
		addtimer(CALLBACK(src, PROC_REF(electric_cooker_release)), cooking_time + 1)
		return FALSE
	powersource.update_power(-powerneeded, 1, src)
	return TRUE

#undef ELECTRIC_COOKER_POWER
