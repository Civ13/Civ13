// Clockwork kitchen tools built from machine parts.
//
// - Coffee mill (a gear set and a shaft): a hand-cranked box mill. It grinds
//   roasted coffee beans faster than a mortar and pestle and gets more grounds
//   out of them (processing_recipes.dm, station "coffee mill"). It grinds
//   nothing else.
// - Turnspit (a gear set and a spring): set it up over a campfire or fire pit
//   by using it on the fire, and wind it by hand. While it is wound, whatever
//   the fire roasts is turned evenly and comes off spit-roasted, which is more
//   satisfying, and the spit holds a few more things. Each roast unwinds it by
//   one turn. A wrench takes it down again.

#define COFFEE_MILL_GRIND_TIME 15 // half of MORTAR_GRIND_TIME
#define TURNSPIT_TURNS 6 // roasts per winding
#define TURNSPIT_WIND_TIME 30
#define TURNSPIT_SPACE 4 // extra room on the fire while a spit stands over it

/////////////////////////////// Coffee mill ///////////////////////////////

/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill
	name = "coffee mill"
	desc = "A small wooden box mill with an iron crank. Hold roasted coffee beans and use them on it to grind them into the drawer, then pour the grounds out. It is quicker than a mortar and gets more grounds from the beans."
	icon = 'icons/obj/coffee_mill.dmi'
	icon_state = "coffee_mill"
	volume = 20
	possible_transfer_amounts = list(4,8,20)
	amount_per_transfer_from_this = 4
	flammable = TRUE
	value = 5

/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/update_icon()
	icon_state = (reagents && reagents.total_volume > 0) ? "coffee_mill_full" : "coffee_mill"

/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/grind_result(obj/item/W)
	var/datum/processing_recipe/R = processing_recipe_for_input("coffee mill", W)
	if (!R)
		return null
	return list("[R.output]" = R.amount)

/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/grind_pigment(obj/item/W, mob/user)
	to_chat(user, SPAN_WARNING("\The [src] only grinds roasted coffee beans. Use a mortar and pestle for pigments."))
	return FALSE

/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill/wait_for_grinding(obj/item/W, mob/user, start_message)
	if (!machine_hand_work(src, user)) // machine_upkeep.dm
		return FALSE
	grinding = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts cranking \the [src]."), SPAN_NOTICE("You start cranking \the [W] through \the [src]."))
	var/completed = do_after(user, COFFEE_MILL_GRIND_TIME, src)
	grinding = FALSE
	return completed && !QDELETED(src) && !QDELETED(W)

/////////////////////////////// Turnspit ///////////////////////////////

/obj/item/weapon/turnspit
	name = "turnspit"
	desc = "Two iron uprights, a spit and a little clockwork jack to turn it. Use it on a campfire or fire pit to set it up over the fire."
	icon = 'icons/obj/turnspit.dmi'
	icon_state = "turnspit"
	w_class = ITEM_SIZE_LARGE
	force = 6
	flammable = FALSE
	value = 8
	var/turns_left = 0 // the jack keeps its winding when it is taken down

/obj/structure/turnspit
	name = "turnspit"
	desc = "A clockwork jack that turns a spit over the fire. Wind it by hand; while it turns, meat and other food roasted on the fire is turned evenly. A wrench takes it down."
	icon = 'icons/obj/turnspit.dmi'
	icon_state = "turnspit"
	anchored = TRUE
	density = FALSE
	layer = 3.1
	not_movable = TRUE
	not_disassemblable = TRUE
	var/turns_left = 0 // roasts left before it runs down
	var/tmp/winding = FALSE

/obj/structure/turnspit/persistence_runtime_var(key)
	return key == "winding" || ..()

/obj/structure/turnspit/after_load()
	..()
	update_icon()

/// Returns the campfire or fire pit this turnspit stands over, or null.
/obj/structure/turnspit/proc/fire()
	return storey_locate(/obj/structure/oven/fireplace, get_turf(src), src)

/obj/structure/turnspit/update_icon()
	var/obj/structure/oven/fireplace/F = fire()
	var/meat = FALSE
	if (F)
		for (var/obj/item/weapon/reagent_containers/food/snacks/meat/M in F.contents)
			meat = TRUE
			break
	var/turning = turns_left > 0 && F && F.on
	icon_state = "turnspit[meat ? "_meat" : ""][turning ? "_turning" : ""]"

/obj/structure/turnspit/examine(mob/user)
	..()
	if (!fire())
		to_chat(user, SPAN_WARNING("It stands over no fire."))
	if (turns_left > 0)
		to_chat(user, "It is wound for [turns_left] more roast\s.")
	else
		to_chat(user, "It has run down. Wind it by hand.")

/obj/structure/turnspit/attack_hand(mob/living/human/H)
	if (!istype(H) || winding)
		return
	if (turns_left >= TURNSPIT_TURNS)
		to_chat(H, SPAN_NOTICE("\The [src] is fully wound."))
		return
	if (!machine_hand_work(src, H)) // machine_upkeep.dm
		return
	winding = TRUE
	H.visible_message(SPAN_NOTICE("[H] winds \the [src]."), SPAN_NOTICE("You wind the jack of \the [src]."))
	var/done = do_after(H, TURNSPIT_WIND_TIME, src)
	winding = FALSE
	if (!done || QDELETED(src))
		return
	turns_left = TURNSPIT_TURNS
	update_icon()
	to_chat(H, SPAN_NOTICE("\The [src] is wound for [TURNSPIT_TURNS] roasts."))

/obj/structure/turnspit/attackby(obj/item/I, mob/living/human/H)
	if (is_tool(I, TOOL_WRENCH) && istype(H))
		H.visible_message(SPAN_NOTICE("[H] takes down \the [src]."), SPAN_NOTICE("You take down \the [src]."))
		playsound(src, 'sound/items/Ratchet.ogg', 75, TRUE)
		var/obj/item/weapon/turnspit/T = new(get_turf(src))
		T.turns_left = turns_left
		machine_copy_parts(src, T)
		qdel(src)
		H.put_in_hands(T)
		return TRUE
	var/obj/structure/oven/fireplace/F = fire()
	if (F)
		return F.attackby(I, H) // food and fuel go to the fire under the spit
	return ..()

/////////////////////////////// Fire hooks (oven.dm) ///////////////////////////////

/// Returns the turnspit standing over this fire, or null.
/obj/structure/oven/proc/turnspit()
	if (!istype(src, /obj/structure/oven/fireplace))
		return null
	return storey_locate(/obj/structure/turnspit, get_turf(src), src)

/// Returns the extra room a turnspit over this fire gives.
/obj/structure/oven/proc/turnspit_space()
	return turnspit() ? TURNSPIT_SPACE : 0

/// Updates the picture of the turnspit over this fire, if there is one.
/obj/structure/oven/proc/update_turnspit_icon()
	var/obj/structure/turnspit/T = turnspit()
	if (T)
		T.update_icon()

// Called for each food that roasts in process(), after its usual roasting.
/// Makes F spit-roasted when a wound turnspit turns it.
/obj/structure/oven/proc/turnspit_roast(obj/item/weapon/reagent_containers/food/F)
	var/obj/structure/turnspit/T = turnspit()
	if (!T || T.turns_left <= 0 || !istype(F))
		return
	F.name = replacetext(F.name, "roasted ", "spit-roasted ")
	if (!F.disgusting)
		F.satisfaction *= 1.5

/// Runs a wound turnspit over this fire down by one roast.
/obj/structure/oven/proc/turnspit_turned()
	var/obj/structure/turnspit/T = turnspit()
	if (!T)
		return
	if (T.turns_left > 0)
		T.turns_left--
		if (T.turns_left <= 0)
			T.visible_message(SPAN_NOTICE("\The [T] runs down."))
	T.update_icon()

/// Sets the turnspit item I up over this fire for H.
/obj/structure/oven/fireplace/proc/set_up_turnspit(obj/item/weapon/turnspit/I, mob/living/human/H)
	if (turnspit())
		to_chat(H, SPAN_WARNING("There is already a spit over \the [src]."))
		return FALSE
	if (!H.Adjacent(src) || I.loc != H)
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] sets \the [I] up over \the [src]."), SPAN_NOTICE("You set \the [I] up over \the [src]."))
	var/obj/structure/turnspit/T = new(loc)
	T.storey_fitting_put(storey_fitting)
	T.turns_left = I.turns_left
	machine_copy_parts(I, T)
	H.drop_from_inventory(I)
	qdel(I)
	T.update_icon()
	return TRUE

#undef COFFEE_MILL_GRIND_TIME
#undef TURNSPIT_TURNS
#undef TURNSPIT_WIND_TIME
#undef TURNSPIT_SPACE
