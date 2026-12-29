// Cooking pot states: code/__defines/cooking.dm
// what turns into what when we boil it?
#define BOIL_MAP list(/obj/item/weapon/reagent_containers/food/snacks/spaghetti = /obj/item/weapon/reagent_containers/food/snacks/boiledspagetti, /obj/item/weapon/reagent_containers/food/snacks/rice = /obj/item/weapon/reagent_containers/food/snacks/boiledrice, /obj/item/weapon/reagent_containers/food/snacks/rawlobster = /obj/item/weapon/reagent_containers/food/snacks/rawlobster/boiled, /obj/item/weapon/reagent_containers/food/snacks/noodles = /obj/item/weapon/reagent_containers/food/snacks/ramen)


/obj/structure/pot
	name = "Pot"
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "empty_pot"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	var/base_state = "_pot"
	var/state = STATE_EMPTY
	var/fullness = 0 // 0 to 100
	var/bowls = 0
	var/initial_bowls = 0
	var/stew_desc = null
	var/stew_nutriment = 0 // Per-bowl share stored by a pot cooked before bowls carried flavour
	var/stew_protein = 0
	var/list/stew_nutrients = list() // What one bowl of the ingredients holds: reagent id, volume and flavour
	var/water = 0
	var/salt_water = FALSE // Salt came in with the water: the dish is salty, never seasoned.
	var/stew_ticks = 0
	var/list/stew_nutriment_desc = list()
	not_movable = FALSE
	not_disassemblable = TRUE

/obj/structure/pot/New()
	..()
	reagents = new /datum/reagents(100, src)
	pot_wake()

/// Returns TRUE while the pot has work each tick: only boiling ingredients do.
/obj/structure/pot/proc/pot_busy()
	return state == STATE_BOILING

/// Puts a busy pot on the object loop; an idle pot stays off it.
/obj/structure/pot/proc/pot_wake()
	if (pot_busy() && !QDELETED(src))
		processing_objects |= src

/obj/structure/pot/process_interval(configured_seconds)
	if (!pot_busy())
		return PROCESS_KILL
	return ..()

/obj/structure/pot/after_load()
	..()
	pot_wake()

/obj/structure/pot/Del()
	processing_objects -= src
	..()

/obj/structure/pot/update_icon()
	icon_state = "[state][base_state]"
	pot_wake() // every change of state redraws the pot

// Pours as much of I's reagents as the pot has room for; anything that doesn't fit stays in I.
/// Pours the reagents of item I into the pot for H, within its free volume.
/obj/structure/pot/proc/pour_into_pot(obj/item/I, mob/living/human/H)
	var/free = reagents.maximum_volume - reagents.total_volume
	if (free <= 0)
		to_chat(H, "<span class = 'notice'>The pot can't hold any more reagents.</span>")
		return
	if (food_toxin_amounts(I.reagents).len)
		note_food_toxin("[food_toxin_cause(I)], poured from [I.name]")
	I.reagents.trans_to_holder(reagents, free)
	visible_message("<span class = 'notice'>[H] pours the contents of [I] into the pot.</span>")

// Filling the pot with water brings along whatever is dissolved in it, in the
// same share as the water taken: seawater's salt and river germs go into the
// pot instead of staying behind in the vessel. Boiling later kills the germs;
// the salt stays in the food.
/// Dissolves a fraction of item I's reagents into the pot's water.
/obj/structure/pot/proc/take_dissolved(obj/item/I, fraction, water_id)
	if (fraction <= 0 || !I.reagents)
		return
	if (food_toxin_amounts(I.reagents).len)
		note_food_toxin("[food_toxin_cause(I)], poured from [I.name]")
	for (var/datum/reagent/D in I.reagents.reagent_list.Copy())
		if (D.id == water_id)
			continue
		var/amount = min(D.volume * fraction, reagents.maximum_volume - reagents.total_volume)
		if (amount <= 0)
			continue
		reagents.add_reagent(D.id, amount, D.data)
		// Debit the same dissolved entry that was added to the pot.
		I.reagents.remove_reagent(D.id, amount, exact = TRUE)
		if (D.id == "sodiumchloride")
			salt_water = TRUE

/// Empties the pot's liquid and resets its state.
/obj/structure/pot/proc/discard_pot_liquid()
	state = STATE_EMPTY
	if (name == "pot of stew")
		name = initial(name)
	food_toxin_origin = null
	reagents.clear_reagents()
	stew_nutrients.Cut()
	salt_water = FALSE
	fullness = 0

/// Returns TRUE when I is a bowl that stew or a cooked meal can be ladled into.
/proc/is_stew_bowl(obj/item/I)
	return istype(I, /obj/item/kitchen/snack_bowl) || istype(I, /obj/item/kitchen/wood_bowl) || istype(I, /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl)

/// Returns TRUE when bowl I holds nothing, and tells H to empty it when it does.
/proc/stew_bowl_empty(obj/item/I, mob/H)
	if (I.reagents && I.reagents.total_volume)
		to_chat(H, SPAN_WARNING("Empty \the [I] before you ladle food into it."))
		return FALSE
	return TRUE

/// Returns the icon state food ladled into bowl I shows.
/proc/stew_bowl_icon_state(obj/item/I)
	if (istype(I, /obj/item/kitchen/snack_bowl))
		return "stew"
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks/clay/claybowl))
		return "stew_clay"
	return "stew_wood"

/obj/structure/pot/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!istype(H))
		return
	if (meal_cooking)
		return TRUE
	if (meal_portions)
		serve_meal(I, H)
		return TRUE
	if (is_tool(I, TOOL_WRENCH))
		timed_toggle_anchor(H, 50, "the pot")
		return
	var/liquid_vessel = istype(I, /obj/item/weapon/reagent_containers/food/drinks) || istype(I, /obj/item/weapon/reagent_containers/glass)
	// A fired clay bowl holds drink, but at a pot of stew it is a bowl to ladle into.
	var/stew_bowl = state == STATE_STEWING && is_stew_bowl(I)
	if (liquid_vessel && state == STATE_EMPTY)
		if (!I.reagents)
			return
		var/datum/reagent/R = I.reagents.get_master_reagent()
		if (!R || !I.reagents.reagent_list.len)
			to_chat(H, "<span class = 'warning'>There's nothing in \the [I].</span>")
			return
		if (!I.is_open_container())
			to_chat(H, "<span class = 'warning'>Take the lid off \the [I] first.</span>")
			return
		if (!istype(R, /datum/reagent/water))
			pour_into_pot(I, H)
		else
			// Only take the water that fits; the rest stays in the vessel.
			var/rem = min(R.volume, 100 - fullness)
			take_dissolved(I, rem / R.volume, R.id)
			I.reagents.remove_reagent(R.id, rem)
			fullness += rem
			fullness = min(fullness, 100)
			if (fullness == 100)
				state = STATE_WATER
				update_icon()
			to_chat(H, "<span class = 'notice'>[H] fills the pot with some water. It's about [fullness]% full.</span>")
			return
	if (state == STATE_STEWING && !stew_bowl)
		to_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))
		return
	if (!stew_bowl && (liquid_vessel || istype(I, /obj/item/weapon/reagent_containers/food)))
		if (state != STATE_WATER && state != STATE_BOILING)
			return

		if (liquid_vessel)
			if (I.reagents && I.reagents.reagent_list.len)
				if (!I.is_open_container())
					to_chat(H, "<span class = 'warning'>Take the lid off \the [I] first.</span>")
					return
				pour_into_pot(I, H)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/condiment))
			var/obj/item/weapon/reagent_containers/food/condiment/C = I
			C.standard_pour_into(H, src)
		else
			if (contents.len >= ingredient_cap)
				to_chat(H, "<span class = 'warning'>There's too much in the pot already.</span>")
				return
			if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/stew))
				to_chat(H, "<span class = 'warning'>This won't fit in the pot.</span>")
				return
			var/list/boiling_recipes = BOIL_MAP
			if (boiling_recipes[I.type] && !crafting_node_allowed(H, "pottery_storage")) return
			H.remove_from_mob(I)
			I.loc = src
			visible_message("<span class = 'notice'>[H] puts [I] in the pot.</span>")
			stew_ticks = max(stew_ticks - 5, 0)
			if (state == STATE_WATER)
				state = STATE_BOILING
				update_icon()
			if (!meal_heat())
				to_chat(H, SPAN_WARNING("\The [src] isn't being heated. [meal_heat_hint()]"))
	if (state != STATE_STEWING)
		return
	if (stew_bowl)
		if (H.l_hand != I && H.r_hand != I)
			return
		if (!stew_bowl_empty(I, H))
			return
		var/obj/item/weapon/reagent_containers/food/snacks/stew_wood/w_stew = new
		w_stew.take_serving_dish(I) // clean_tableware.dm
		w_stew.icon_state = stew_bowl_icon_state(I)
		if (stew_desc)
			w_stew.name = stew_desc
			w_stew.nutriment_desc.Cut()

			for (var/desc in stew_nutriment_desc)
				w_stew.nutriment_desc[desc] = 1

		if (stew_nutrients.len)
			// A bowl carries the ingredients themselves, flavour included, so a carrot
			// stew counts as vitamins and a meat stew counts as fat and protein.
			var/batch_nutriment = FALSE
			var/batch_protein = FALSE
			for (var/list/nutrient in stew_nutrients)
				if (nutrient["id"] == "nutriment")
					batch_nutriment = TRUE
				else if (nutrient["id"] == "protein")
					batch_protein = TRUE
			// The bowl's own share gives way only to what the ingredients brought.
			if (batch_nutriment)
				w_stew.reagents.remove_reagent("nutriment", 500)
			if (batch_protein)
				w_stew.reagents.remove_reagent("protein", 500)
			for (var/list/nutrient in stew_nutrients)
				var/nutrient_id = nutrient["id"]
				var/nutrient_volume = nutrient["volume"]
				if (!istext(nutrient_id) || !isnum(nutrient_volume) || nutrient_volume <= 0)
					continue
				w_stew.reagents.maximum_volume += nutrient_volume
				// Each bowl mixes its own copy, so one bowl's blend leaves the batch alone.
				var/list/nutrient_data = nutrient["data"]
				if (islist(nutrient_data))
					nutrient_data = nutrient_data.Copy()
				w_stew.reagents.add_reagent(nutrient_id, nutrient_volume, nutrient_data)
		else
			// A pot cooked before bowls carried flavour keeps its two stored amounts.
			if (stew_nutriment)
				w_stew.reagents.remove_reagent("nutriment", 500)
				w_stew.reagents.add_reagent("nutriment", stew_nutriment)

			if (stew_protein)
				w_stew.reagents.remove_reagent("protein", 500)
				w_stew.reagents.add_reagent("protein", stew_protein)

		// The pot's own water and salt, already shared out per bowl.
		for (var/datum/reagent/R in reagents.reagent_list)
			w_stew.reagents.maximum_volume += R.volume
			w_stew.reagents.add_reagent(R.id, R.volume)
		if (food_toxin_amounts(w_stew.reagents).len)
			w_stew.note_food_toxin("[food_toxin_cause(src)], ladled from [name]")

		if (H.l_hand == I)
			H.remove_from_mob(I)
			H.equip_to_slot(w_stew, slot_l_hand)

		else if (H.r_hand == I)
			H.remove_from_mob(I)
			H.equip_to_slot(w_stew, slot_r_hand)

		qdel(I)
		--bowls

		if (bowls <= 0)
			discard_pot_liquid()
			stew_desc = ""
			stew_nutriment_desc.Cut()
			stew_nutriment = 0
			stew_protein = 0
			update_icon()

/obj/structure/pot/attack_hand(var/mob/living/human/H)
	if (meal_cooking)
		return
	if (!istype(H))
		return
	if (state == STATE_STEWING)
		to_chat(H, SPAN_NOTICE(STEW_SERVING_HINT))
		return
	if (state != STATE_BOILING)
		return
	for (var/obj/item/I in contents)
		if (!H.put_in_any_hand_if_possible(I, prioritize_active_hand = TRUE))
			to_chat(H, SPAN_WARNING(H.hands_are_full() ? "Free a hand before taking anything out of the pot." : "You can't take that out of the pot right now."))
			return
		visible_message("<span class = 'notice'>[H] takes [I.name] from the pot of boiling water.</span>")
		break

/obj/structure/pot/process()
	if (meal_cooking || meal_portions)
		return

	if (state == STATE_BOILING)
		if (contents.len)
			// Keep the ingredients and existing progress if the cooking fire goes out.
			if (!meal_heat())
				return
			var/boiling = 0
			for (var/obj/item/weapon/reagent_containers/food/F in contents)
				if (!F.boiled && prob(10))
					visible_message("<span class = 'notice'>[F] finishes boiling.</span>")
					if (BOIL_MAP[F.type])
						var/newtype = BOIL_MAP[F.type]
						var/obj/item/weapon/reagent_containers/food/cooked = new newtype (src)
						if (istype(cooked))
							cooked.boiled = TRUE
							cooked.raw = FALSE
						contents -= F
						qdel(F)

					else
						F.name = replacetext(F.name, "raw ", "")
						F.desc = replacetext(F.desc, "raw", "boiled")
						F.name = "boiled [F.name]"
						F.color = "#f0f0f0"
						if (F.reagents)
							F.reagents.multiply_reagent("nutriment", 4)
							F.reagents.multiply_reagent("protein", 2)
							clean_boiled_reagents(F.reagents)
						F.boiled = TRUE
						F.raw = FALSE
						if (istype(F, /obj/item/weapon/reagent_containers/food/snacks))
							var/obj/item/weapon/reagent_containers/food/snacks/S = F
							S.biteamount = null
							S.recalculate_bitesize()
				else
					++boiling
			if (boiling > 0)
				if (stew_ticks >= rand(20,25))
					state = STATE_STEWING
					bowls = min(round(contents.len/3) + 3,10) // 1 object = 3 bowls. 10 objects = 6 bowls
					initial_bowls = bowls
					visible_message("<span class = 'notice'>The liquid in the pot turns into a stew.</span>")
					stew_desc = "stew with "
					stew_nutriment_desc.Cut()
					stew_nutrients.Cut()
					for (var/obj/item/I in contents)
						stew_desc += I.name
						if (I != contents[contents.len])
							if (contents.len > 1)
								if (I == contents[contents.len-1])
									stew_desc += " and "
								else
									stew_desc += ", "
						if(length(stew_desc) > 50)
							stew_desc = "stew "
						if (istype(I, /obj/item/weapon/reagent_containers/food))
							var/obj/item/weapon/reagent_containers/food/F = I
							if (F.reagents)
								clean_boiled_reagents(F.reagents)
								for (var/datum/reagent/R in F.reagents.reagent_list)
									var/list/bowl_share = list("id" = R.id, "volume" = R.volume / bowls)
									bowl_share["data"] = islist(R.data) ? R.data.Copy() : R.data
									stew_nutrients += list(bowl_share)
								stew_nutriment_desc |= F.name
					// Boiling kills germs from the water, but salt stays in the stew.
					clean_boiled_reagents(reagents)
					for (var/datum/reagent/R in reagents.reagent_list)
						R.volume /= bowls
					reagents.update_total()

					name = "pot of stew"
					stew_ticks = 0
					contents.Cut()
				else
					++stew_ticks
		else
			state = STATE_WATER

	update_icon()

// Boiling removes food poisoning and germs while preserving other reagents.
/// Removes food poisoning from holder and kills its germs after boiling.
/obj/structure/pot/proc/clean_boiled_reagents(datum/reagents/holder)
	holder.del_reagent("food_poisoning")
	holder.kill_germs()

/obj/structure/pot/examine(mob/user)
	..(user)
	to_chat(user, "Prepare meal: full water, potato or corn, and carrot, cabbage or tomato. Add meat or beans for hearty stew; two different vegetables and half a unit of salt make it seasoned. Boiling kills germs in the water, but salt water leaves its salt in the pot: the meal comes out salty, never seasoned, even with salt added, and makes you thirsty. Three bowls share the actual ingredients.")
	var/heated = meal_heat()
	if (!meal_portions && state != STATE_STEWING)
		to_chat(user, heated ? SPAN_NOTICE("A fire is heating it.") : SPAN_WARNING("No fire is heating it. [meal_heat_hint()]"))
	if (meal_portions)
		to_chat(user, "Prepared meal quality [meal_quality]/3: [meal_portions] portions remain.")
	if (state == STATE_STEWING)
		if (stew_desc)
			to_chat(user, "<span class = 'notice'>You can see a [lowertext(stew_desc)].</span>")
		to_chat(user, SPAN_NOTICE(STEW_SERVING_HINT))
	else if (state == STATE_EMPTY)
		to_chat(user, "<span class = 'notice'>It's an empty pot.</span>")
	else if (state == STATE_WATER)
		to_chat(user, "<span class = 'notice'>It's a pot full of water.</span>")
	else if (state == STATE_BOILING)
		to_chat(user, SPAN_NOTICE(heated ? "It's a pot with some things boiling inside." : "It's a pot with some things in cold water."))
		var/message = "You can see "
		for (var/obj/item/I in contents)
			message += I.name
			if (I != contents[contents.len])
				if (contents.len > 1 && I == contents[contents.len-1])
					if (contents.len > 2)
						message += ", and"
					else
						message += " and "
				else
					message += ", "
		message += " in the water."
		to_chat(user, "<span class = 'notice'>[message]</span>")

/obj/structure/pot/verb/empty()
	set src in range(1)
	set name = "Empty"
	set category = null
	if (loft_reach_refused(usr, src))
		return
	if (meal_cooking || (state == STATE_EMPTY && fullness <= 0 && reagents.total_volume <= 0))
		return
	visible_message("<span class = 'warning'>[usr] starts to empty the pot...</span>")
	if (do_after(usr, 100, src) && !meal_cooking)
		visible_message("<span class = 'warning'>[usr] finishes emptying the pot.</span>")
		discard_pot_liquid()
		if (meal_portions)
			meal_portions = 0
			meal_quality = 0
			meal_has_meat = FALSE
		update_icon()
