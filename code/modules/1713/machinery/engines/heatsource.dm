// Heat-source fuel units are seconds of burn time. These values also let
// other heat equipment use the same paid fuels without inventing energy.
/// Returns the liquid fuel ids a heat source can burn.
/proc/heat_source_liquid_fuels()
	return list("petroleum", "gasoline", "diesel", "pethanol", "biodiesel", "olive_oil", "fat_oil")

/// Returns the energy released by burning amount of liquid fuel.
/proc/heat_source_liquid_fuel_energy(amount)
	return 30 * amount

/// Returns the energy released by burning solid fuel item I, or 0 if it is not fuel.
/proc/heat_source_solid_fuel_energy(obj/item/I)
	if (!I || !I.loc)
		return 0
	var/value = solid_fuel_value(I, heat_source_fuel_rates)
	if (value)
		return value
	if (I.flammable)
		if (istype(I, /obj/item/stack))
			var/obj/item/stack/S = I
			return 25 * S.amount
		return 25
	return 0

/obj/structure/heatsource
	name = "iron furnace"
	desc = "A big iron furnace. Can be used to power external-powered engines."
	icon = 'icons/obj/engines32.dmi'
	icon_state = "furnace_open_off"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	var/fuel = 0
	var/on = FALSE
	var/burn_rate = 1 // fuel units burned each second while lit
	var/heat_output = 15 // kW of heat it gives a boiler beside it (steam_power.dm)
	not_movable = FALSE
	not_disassemblable = TRUE
	var/list/fuels
	var/pot_set = FALSE // a small pot stands on it (small_pot_boil.dm)

/obj/structure/heatsource/New()
	..()
	fuels = heat_source_liquid_fuels()
	do_light()

/obj/structure/heatsource/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (user.a_intent == I_HELP)
		if (is_tool(W, TOOL_WRENCH) || (is_tool(W, TOOL_HAMMER)))
			if (is_tool(W, TOOL_WRENCH))
				if (timed_toggle_anchor(user))
					return
			else if (is_tool(W, TOOL_HAMMER))
				visible_message("<span class='warning'>[user] starts to deconstruct \the [src].</span>")
				playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
				if (do_after(user,50,src))
					visible_message("<span class='warning'>[user] deconstructs \the [src].</span>")
					qdel(src)
					return
		else if (solid_fuel_kind(W) && heat_source_solid_fuel_energy(W))
			fuel += heat_source_solid_fuel_energy(W)
			user.visible_message(SPAN_NOTICE("[user] places \the [W] in \the [src], refueling it."), SPAN_NOTICE("You place \the [W] in the [src], refueling it."))
			qdel(W)
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/glass) && !istype(W, /obj/item/weapon/reagent_containers/glass/rag))
			var/obj/item/weapon/reagent_containers/glass/fcont = W
			var/fuel_amount = 0
			for (var/F in fuels)
				var/amount = fcont.reagents.get_reagent_amount(F)
				if (amount > 0)
					fcont.reagents.remove_reagent(F, amount, safety = TRUE)
					fuel_amount += amount
			if (!fuel_amount)
				if (set_small_pot(fcont, user)) // small_pot_boil.dm
					pot_set = TRUE
					return TRUE
				to_chat(user, SPAN_WARNING("\The [fcont] contains no usable fuel."))
				return
			fuel += heat_source_liquid_fuel_energy(fuel_amount)
			user.visible_message(SPAN_NOTICE("[user] pours the fuel into \the [src], refueling it."), SPAN_NOTICE("You pour the fuel into \the [src], refueling it."))
			return
		else if (keep_filled_vessel(W, user))
			return TRUE
		else if  (istype(W, /obj/item))
			if (W.flammable)
				fuel += heat_source_solid_fuel_energy(W)
				user.visible_message(SPAN_NOTICE("[user] places \the [W] in \the [src], refueling it."), SPAN_NOTICE("You place \the [W] in the [src], refueling it."))
				qdel(W)
				return
			else
				if (on)
					to_chat(user, SPAN_WARNING("You throw \the [W] into the [src], melting it."))
					qdel(W)
					return
	..()

/// Burns one unit of fuel while on, giving off pollution, and turns off when empty.
/obj/structure/heatsource/proc/do_light()
	if (on)
		fuel -= burn_rate
		pollution_emit(src, 0.05, 3)
		if (pot_set)
			pot_set = heat_small_pots()
		if (fuel <= 0)
			on = FALSE
			icon_state = "furnace_open_off"
			visible_message(SPAN_WARNING("\The [src] runs out of fuel!"))
			set_light(0)
	spawn(10)
		do_light()

/obj/structure/heatsource/attack_hand(mob/user as mob)
	if (!on && fuel > 0)
		user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You light \the [src]."))
		on = TRUE
		icon_state = "furnace_open_on"
		set_light(5)
		return
	else if (on)
		user.visible_message(SPAN_NOTICE("[user] extinguishes \the [src]."), SPAN_NOTICE("You extinguish \the [src]."))
		on = FALSE
		icon_state = "furnace_open_off"
		set_light(0)
		return
	else
		to_chat(user, SPAN_WARNING("\The [src] is out of fuel!"))
		return
