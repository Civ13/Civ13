/obj/structure/oven
	name = "Oven"
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "oven"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	var/base_state = "oven"
	var/on = FALSE
	var/max_space = 7
	var/fuel = 0
	not_movable = FALSE
	not_disassemblable = FALSE
	var/consume_itself = FALSE
	var/looping = FALSE //for campfires
	var/cooking_time = 50
	var/tmp/fire_epoch = 0 // Changes on every light/extinguish so stale cooking and loop callbacks stop.
	var/open_flame = TRUE // Electric stoves, griddles and fryers cannot light a candle.
	var/fuel_per_cycle = 1 // Fuel each fire_loop burns; campfires burn a log slowly.

/obj/structure/oven/persistence_runtime_var(key)
	return key == "fire_epoch" || ..()

/obj/structure/oven/update_icon()
	if (on)
		icon_state = "[base_state]_on"
	else
		icon_state = base_state

// Paid chip batches use the existing one-fuel/one-wood-credit-per-log contract.
// No wait or yielding callback may separate the debit from these two credits.
/// Adds wood chips as fuel to the oven for H. Returns TRUE when they were added.
/obj/structure/oven/proc/refuel_wood_chips(obj/item/stack/wood_chips/chips, mob/living/human/H)
	if (gcDestroyed || gc_destroyed || !isturf(loc) || !istype(chips, /obj/item/stack/wood_chips) || chips.gcDestroyed || chips.gc_destroyed)
		return FALSE
	if (!istype(H, /mob/living/human) || H.stat != CONSCIOUS || !H.can_use_hands() || H.z != z || !H.Adjacent(src) || chips.loc != H || !H.item_is_in_hands(chips))
		return FALSE
	if (!isnum(chips.amount) || chips.amount < 1 || chips.amount > chips.max_amount || chips.amount != round(chips.amount))
		return FALSE
	var/batches = chips.amount
	var/log_units = batches * wood_chip_logs_per_batch()
	var/datum/wood_fuel_residue/account = wood_residue_account()
	if (!account || !chips.use(batches))
		return FALSE
	fuel += log_units
	account.wood_remaining += log_units
	return TRUE

/obj/structure/oven/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !I.loc)
		return
	if (!istype(H))
		return
	if (resin_cook_attackby(src, I, H)) // resin.dm
		return TRUE

	if (istype(I, /obj/item/weapon/reagent_containers/glass/small_pot))
		var/obj/item/weapon/reagent_containers/glass/small_pot/POT = I
		if (!H.transfer_held_item_to(POT, loc))
			return TRUE
		POT.on_stove = TRUE
		to_chat(H, "You place the [POT] on top of the [src].")
		return TRUE

	if (istype(I, /obj/item/stack/wood_chips))
		if (refuel_wood_chips(I, H))
			to_chat(H, "You add the wood chips to \the [src], refueling it.")
		return TRUE

	var/hearth_fuel = solid_fuel_value(I, hearth_fuel_rates)
	if (hearth_fuel)
		if (!H.transfer_held_item_to(I, src))
			return TRUE
		record_wood_fuel(I, hearth_fuel)
		fuel += hearth_fuel
		to_chat(H, "You place \the [I] in \the [src], refueling it.")
		qdel(I)
		return

	if (istype(I, /obj/item/weapon/wrench))
		timed_toggle_anchor(H)
		return
	if (istype(I, /obj/item/weapon/hammer))
		visible_message("<span class='warning'>[H] starts to deconstruct \the [src].</span>")
		playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
		if (do_after(H,50,src))
			visible_message("<span class='warning'>[H] deconstructs \the [src].</span>")
			empty()
			qdel(src)
		return

	var/space = max_space + turnspit_space() // clockwork_kitchen.dm
	for (var/obj/item/II in contents)
		space -= II.w_class
	if (space <= 0 || space - I.w_class < 0)
		to_chat(H, "<span class = 'warning'>The [name] is full.</span>")
		return
	if (!H.transfer_held_item_to(I, src))
		return
	visible_message("<span class = 'notice'>[H] puts [I] in the [name].</span>")
	update_turnspit_icon() // clockwork_kitchen.dm

// todo: fix eggs not roasting & roasted meat sandwiches turning to burnt mess
/obj/structure/oven/attack_hand(var/mob/living/human/H)
	if (!on && fuel <= 0)
		electric_cooker_charge(H) // electric_cookers.dm: one cycle on cable power
	if (!on && fuel > 0)
		visible_message("<span class = 'notice'>[H] turns the [name] on.</span>")
		on = TRUE
		note_firing(H, src)
		fire_loop()
	else
		to_chat(H, "<span class = 'warning'>The [name] doesn't have enough fuel! Fill it with wood or coal.</span>")

/// Burns fuel each cycle while the oven is lit and updates its icon.
/obj/structure/oven/proc/fire_loop()
	run_oven_cycle(FALSE)

// Both normal cooking and a restored, already-paid batch end here.
/obj/structure/oven/proc/run_oven_cycle(resume_paid_cycle)
	if (on && (fuel > 0 || resume_paid_cycle))
		if (!resume_paid_cycle)
			burn_structure_fuel(fuel_per_cycle)
		update_icon()
		if (name == "campfire" || name == "furnace")
			set_light(5)
		else if (name == "wood stove")
			set_light(2)
		else
			set_light(2)
		var/epoch = fire_epoch
		spawn (cooking_time)
			// A recovered batch can be queued while the loader still owns the map.
			while (resume_paid_cycle && !QDELETED(src) && on && epoch == fire_epoch && persistence_admission_blocked())
				sleep(10)
			if (QDELETED(src))
				return
			if (!on || epoch != fire_epoch)
				return // Extinguished or relit since this cooking cycle started.
			if (!looping)
				on = FALSE
				set_light(0)
				update_icon()
				if(prob(15))
					var byproduct = new/obj/item/stack/ore/charcoal
					contents += byproduct
			process()
			for (var/obj/item/weapon/reagent_containers/glass/small_pot/I in storey_contents(get_turf(src), src))
				if (istype(I, /obj/item/weapon/reagent_containers/glass/small_pot) && I.on_stove == TRUE)
					I.on_stove = FALSE
					finish_small_pot(I)
			if (fuel <= 0 && consume_itself == TRUE)
				visible_message("<span class = 'warning'>\The [src] burns out.</span>")
				new/obj/item/stack/ore/charcoal(loc)
				qdel(src)

/// Finishes boiling small pot I: kills germs, brews and boils down what is in it, and leaves salt beside the fire.
/obj/structure/proc/finish_small_pot(obj/item/weapon/reagent_containers/glass/small_pot/I)
	I.reagents.del_reagent("food_poisoning")
	I.reagents.kill_germs()
	I.reagents.boil_nitrary()
	visible_message("<span class = 'notice'>\The [I] finishes boiling.</span>")
	// Brew before the salt step below, which boils the water away.
	coffee_brew_notice(I.reagents, src, I.reagents.brew_coffee())
	pine_tea_brew_notice(I.reagents, src, I.reagents.brew_pine_tea()) // pine_tea.dm
	syrup_boil_notice(I.reagents, src, I.reagents.boil_syrups()) // syrups.dm
	if (I.reagents.get_reagent_amount("sodiumchloride") > 0 && I.reagents.get_reagent_amount("water") > 0)
		recover_brine_salt(I.reagents)
		I.reagents.del_reagent("water")
	if (I.reagents.get_reagent_amount("ash") > 0)
		var/ash_amnt = I.reagents.get_reagent_amount("ash")
		I.reagents.del_reagent("ash")
		I.reagents.add_reagent("lye", ash_amnt/5)
	paper_pulp_notice(I.reagents, src, I.reagents.boil_paper_pulp()) // lye_work.dm
	if (I.reagents.get_reagent_amount("lard") > 0)
		var/lard_amnt = I.reagents.get_reagent_amount("lard")
		I.reagents.del_reagent("lard")
		I.reagents.add_reagent("fat_oil", lard_amnt/2)

/// Moves dissolved salt from brine into as many floor piles as it needs.
/obj/structure/proc/recover_brine_salt(datum/reagents/brine)
	var/turf/site = get_turf(src)
	var/salt = brine.get_reagent_amount("sodiumchloride")
	while (salt > 0)
		var/obj/item/weapon/reagent_containers/food/condiment/saltpile/empty/pile = new(site)
		var/portion = min(salt, pile.reagents.get_free_space())
		// Divide the last two piles when a full pile would leave a trace the holder prunes.
		if (salt > portion && salt - portion < MINIMUM_CHEMICAL_VOLUME)
			portion = salt / 2
		pile.reagents.add_reagent("sodiumchloride", portion)
		var/recovered = pile.reagents.get_reagent_amount("sodiumchloride")
		if (!recovered || !brine.remove_reagent("sodiumchloride", recovered, TRUE))
			qdel(pile)
			return
		salt = brine.get_reagent_amount("sodiumchloride")

/obj/structure/oven/process()
	var/roast_batch = FALSE
	for (var/obj/item/I in contents)
		if (istype(I, /obj/item/stack/ore))
			if (istype(I, /obj/item/stack/ore/diamond))
				var/obj/item/stack/material/diamond/NO = new/obj/item/stack/material/diamond(src)
				NO.amount = I.amount
				contents += NO
				consume_processed_item(I)
			else if (istype(I, /obj/item/stack/ore/glass))
				var/obj/item/stack/material/glass/NO = new/obj/item/stack/material/glass(src)
				NO.amount = I.amount
				contents += NO
				consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/dough))
			var/obj/item/weapon/reagent_containers/food/snacks/dough/D = I
			// Only risen yeasted dough becomes a loaf; unleavened dough bakes flat.
			if (D.check_risen())
				contents += new /obj/item/weapon/reagent_containers/food/snacks/sliceable/bread(src)
			else
				contents += new /obj/item/weapon/reagent_containers/food/snacks/flatbread(src)
			consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/grown/coffee))
			contents += new /obj/item/weapon/reagent_containers/food/snacks/roasted_coffee(src)
			consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/grown/cocoa))
			contents += new /obj/item/weapon/reagent_containers/food/snacks/chocolatebar(src)
			consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/sliceable/flatdough))
			contents += new /obj/item/weapon/reagent_containers/food/snacks/flatbread(src)
			consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/rawsticks))
			contents += new /obj/item/weapon/reagent_containers/food/snacks/fries(src)
			consume_processed_item(I)
		else if (istype(I, /obj/item/weapon/paper/clay_tablet))
			var/obj/item/weapon/paper/clay_tablet/CT = I
			CT.fire_tablet() // The same tablet bakes hard, keeping its writing.
		else if (istype(I, /obj/item/weapon/clay))
			var/obj/item/weapon/clay/CL = I
			if (stone_mold_type(CL.type))
				continue // Carved stone is already usable; never replace it with clay.
			if (CL.result == CL.type)
				continue // already fired (bricks and blocks); firing again must not copy them
			// A placed structure (a big jar) is set down outside; only items go in.
			var/fired = CL.fired_result(src)
			if (!fired)
				continue // nothing was made, so the unfired piece stays
			if (isitem(fired))
				contents += fired
			consume_processed_item(I)

		else if (cook_station_dish(I)) // cooked_dishes.dm: grill, griddle, fryer and oven dishes
			continue
		else if (!istype(I, /obj/item/weapon/reagent_containers/food) || istype(I, /obj/item/weapon/reagent_containers/food/drinks) || istype(I, /obj/item/weapon/reagent_containers/food/snacks/badrecipe) || I.name == "Stew" || findtext(I.name, "soup") || (I.vars.Find("roasted") && I:roasted))
			if (istype(I, /obj/item/weapon/book))
				var/obj/item/weapon/book/BK = I
				contents -= BK
				BK.burn_book(null, "oven", TRUE)
				continue
			if (!istype(I, /obj/item/organ))
				contents += new /obj/item/weapon/reagent_containers/food/snacks/badrecipe(src)
				consume_processed_item(I)
			else
				var/obj/item/weapon/reagent_containers/food/snacks/organ/organ = new /obj/item/weapon/reagent_containers/food/snacks/organ(src)
				organ.name = "roasted [I.name]"
				organ.desc = I.desc
				organ.icon = I.icon
				organ.icon_state = I.icon_state
				organ.color = "#E59400"
				organ.reagents.multiply_reagent("nutriment", 5)
				organ.reagents.multiply_reagent("protein", 3)
				organ.reagents.del_reagent("toxin")
				organ.reagents.kill_germs()
				organ.reagents.del_reagent("food_poisoning")
				organ.roasted = TRUE
				organ.biteamount = null
				organ.recalculate_bitesize()
				consume_processed_item(I)

		else
			I.name = replacetext(I.name, "raw ", "")
			I.desc = replacetext(I.desc, "raw", "roasted")
			I.name = "roasted [I.name]"
			var/obj/item/weapon/reagent_containers/food/roast_art = I
			if (istype(roast_art) && roast_art.roasted_icon_state && !roast_art.rotten)
				if (roast_art.roasted_icon)
					roast_art.icon = roast_art.roasted_icon
				roast_art.icon_state = roast_art.roasted_icon_state
				if (roast_art.roasted_rotten_icon_state)
					roast_art.rotten_icon_state = roast_art.roasted_rotten_icon_state
			else
				I.color = "#E59400"
			I.reagents.multiply_reagent("nutriment", 5)
			I.reagents.multiply_reagent("protein", 3)
			I.reagents.del_reagent("food_poisoning")
			I.reagents.kill_germs()
			if (istype(I, /obj/item/weapon/reagent_containers/food))
				var/obj/item/weapon/reagent_containers/food/F = I
				F.roasted = TRUE
				F.raw = FALSE
				if (!F.disgusting)
					F.satisfaction = abs(F.satisfaction*2)
				else
					F.satisfaction *= 0.75
				turnspit_roast(F) // clockwork_kitchen.dm: evenly turned on a wound spit
				if (istype(F, /obj/item/weapon/reagent_containers/food/snacks))
					var/obj/item/weapon/reagent_containers/food/snacks/S = F
					S.biteamount = null
					S.recalculate_bitesize()
				roast_batch = TRUE

	if (roast_batch)
		turnspit_turned() // One turn for the batch, not one per item or idle cycle.
	else
		update_turnspit_icon()
	for (var/obj/item/I in contents)
		I.loc = get_turf(src)

/// Removes and deletes the processed item I from the oven.
/obj/structure/oven/proc/consume_processed_item(obj/item/I)
	// Remove the input before the ejection pass, since qdel can defer deletion.
	contents -= I
	qdel(I)

/obj/structure/oven/fireplace
	name = "campfire"
	desc = "A fire built from wood logs for light and heat. Upgrade it to a campfire-built stone kiln to boil water in a suitable pot or work metal."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "fireplace"
	layer = 2.9
	density = FALSE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "fireplace"
	on = FALSE
	max_space = 5
	fuel = 4
	consume_itself = TRUE
	looping = TRUE
	cooking_time = 300
	// keep_fire_on runs once a minute, so one log burns for 8 minutes. A night
	// (Evening + Night, 20 minutes each) takes 5 logs; 8 logs reach daybreak.
	fuel_per_cycle = 0.125
	light_power = 0.75
	light_color = "#E38F46"
	var/tmp/stone_boil_busy = FALSE
	var/tmp/stone_boil_epoch = 0
	var/tmp/stone_upgrade_busy = FALSE

/obj/structure/oven/fireplace/persistence_runtime_var(key)
	return key == "stone_boil_busy" || key == "stone_boil_epoch" || key == "stone_upgrade_busy" || ..()

/obj/structure/oven/fireplace/after_load()
	..()
	if (on && looping)
		var/epoch = ++fire_epoch
		keep_fire_on(epoch, TRUE)
		keep_sound_on(epoch)

/// Keeps the fireplace sound looping while it is lit, unless a newer lighting epoch exists.
/obj/structure/oven/fireplace/proc/keep_sound_on(epoch)
	if (QDELETED(src) || epoch != fire_epoch)
		return
	if (on && looping && fuel > 0)
		playsound(src, "sound/effects/fireplace-[rand(1, 6)].ogg", 75, TRUE, -1)
		spawn(50) // 6 seconds
			keep_sound_on(epoch)

/// Keeps the fireplace burning while it is lit, unless a newer lighting epoch exists or it floods.
/obj/structure/oven/fireplace/proc/keep_fire_on(epoch, resume_paid_cycle = FALSE)
	if (QDELETED(src) || epoch != fire_epoch)
		return // A newer lighting owns the fire loop.
	if (on && looping && fuel > 0 && flood_douses(src))
		visible_message(SPAN_WARNING("Floodwater puts out \the [src]."))
		on = FALSE
		fire_epoch++
		set_light(0)
		update_icon()
		return
	if (on && looping && fuel > 0)
		// A saved fire already paid for its current interval and retains its light.
		if (!resume_paid_cycle)
			set_light(5)
			update_icon()
			fire_loop()
		spawn(600) // 1 minute
			keep_fire_on(epoch)
	else
		on = FALSE
		set_light(0)
		update_icon()
		return

/obj/structure/oven/fireplace/attack_hand(var/mob/living/human/H)
	stone_boil_epoch++ // Even an extinguish and relight invalidates a pending boil.
	if (!on && fuel > 0 && flood_douses(src))
		to_chat(H, SPAN_WARNING("\The [src] is under floodwater. It won't light until the water goes down."))
	else if (!on && fuel > 0)
		H.visible_message(SPAN_NOTICE("[H] lights \the [name]."), SPAN_NOTICE("You light \the [name]."))
		on = TRUE
		note_firing(H, src)
		var/epoch = ++fire_epoch
		keep_fire_on(epoch)
		keep_sound_on(epoch)
	else if (on)
		H.visible_message(SPAN_NOTICE("[H] extinguishes \the [name]."), SPAN_NOTICE("You extinguish \the [name]."))
		on = FALSE
		fire_epoch++ // Cancels pending cooking, boiling and both loops.
		set_light(0)
		update_icon()
	update_turnspit_icon() // clockwork_kitchen.dm: the spit turns while the fire burns
	H.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

/obj/structure/oven/fireplace/attackby(var/obj/item/I, var/mob/living/human/H)
	if (type == /obj/structure/oven/fireplace && istype(I, /obj/item/stack/material/stone) && istype(H) && H.a_intent == I_HELP)
		upgrade_to_stone_kiln(I, H)
		return TRUE
	if (stone_upgrade_busy)
		return TRUE
	if (istype(I, /obj/item/weapon/turnspit) && istype(H))
		set_up_turnspit(I, H) // clockwork_kitchen.dm
		return TRUE
	if (on && signal_fire_material(I) && istype(H))
		send_smoke_signal(I, H)
	else
		..()

/obj/structure/oven/fireplace/Crossed(mob/living/human/M as mob)
	if (!storey_crossed_here(src, M)) // only what passes on this storey (storey_world_queries.dm)
		return
	if (on && icon_state == "[base_state]_on" && ishuman(M))
		M.apply_damage(rand(2,4), BURN, "l_leg")
		M.apply_damage(rand(2,4), BURN, "r_leg")
		M.visible_message(SPAN_WARNING("[M] gets <big>burnt</big> by \the [name]!"), SPAN_WARNING("You get <big>burnt</big> by \the [name]!"))

/obj/structure/oven/fireplace/examine(mob/user)
	..()
	var/minutes = burn_minutes_estimate()
	if (fuel > 0 && fuel_per_cycle > 0)
		to_chat(user, "It has fuel to burn for about <b>[minutes] minutes</b>.")
	else
		to_chat(user, "It has no fuel left.")

/// Returns the rounded fuel estimate shown when a player examines the fire.
/obj/structure/oven/fireplace/proc/burn_minutes_estimate()
	return fuel_per_cycle > 0 ? round(max(0, fuel) / fuel_per_cycle) : 0

/obj/structure/oven/fireplace/pit
	name = "fire pit"
	desc = "A small pit surrounded by stones used for housing fires."
	icon = 'icons/obj/structures.dmi'
	icon_state = "ringed_campfire"
	density = TRUE
	anchored = TRUE
	base_state = "ringed_campfire"
	consume_itself = FALSE
	cooking_time = 150
	light_power = 0.85
	light_color = "#E38F46"

/obj/structure/oven/verb/empty()
	set category = null
	set name = "Empty"
	set src in range(1)
	if (loft_reach_refused(usr, src))
		return
	for (var/obj/item/I in contents)
		I.loc = get_turf(src)
		if (storey_fitting)
			I.loft_item_put_up(storey_fitting)

/obj/structure/oven/woodstove
	name = "wood stove"
	desc = "A stove fueled with wood logs. Its oven fires shaped clay, including bowls, casting molds and written clay tablets."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "woodstove"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "woodstove"
	on = FALSE
	max_space = 9
	fuel = 4

/obj/structure/oven/stove
	open_flame = FALSE
	name = "stove"
	desc = "An electric stove. Wired to a powered cable it cooks on the grid; it also burns wood or coal."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "stove"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "stove"
	on = FALSE
	max_space = 12
	fuel = 4

/obj/structure/oven/stove/old
	icon_state = "gasstove"
	base_state = "gasstove"

/obj/structure/oven/grill
	name = "metal grill"
	desc = "A grill with a raised inner fire-pit for refuelling."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "grill"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "grill"
	on = FALSE
	max_space = 4
	fuel = 0

//////////////////Following objects are grill or oven subtypes until proper cooking/kitchen mechanics will be implemented

/obj/structure/oven/grill/gas
	name = "gas grill"
	desc = "A gas-fueled grill."
	icon_state = "grill2"
	base_state = "grill2"

/obj/structure/oven/griddle
	open_flame = FALSE
	name = "electric griddle"
	desc = "A heavy, flat iron plate that is heated and used for cooking food. Wired to a powered cable it heats on the grid; it also burns wood or coal."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "griddle"
	layer = 3
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "griddle"
	on = FALSE
	max_space = 12
	fuel = 4

/obj/structure/oven/fryer
	open_flame = FALSE
	name = "fryer"
	desc = "A large, deep container for frying food. Wired to a powered cable it heats on the grid; it also burns wood or coal."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "fryer"
	layer = 3
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	base_state = "fryer"
	on = FALSE
	max_space = 4
	fuel = 0

//for the survival objective in antarctica
/obj/structure/oven/big
	name = "furnace"
	desc = "Your survival hangs on this - keep the furnace on!"
	icon = 'icons/obj/kitchen_big.dmi'
	not_movable = TRUE
	not_disassemblable = TRUE
	looping = TRUE
	var/tmp/loops_resumed = FALSE // after_load restarts the burn loops only once.

/obj/structure/oven/big/persistence_runtime_var(key)
	return key == "loops_resumed" || ..()

/obj/structure/oven/big/New()
	..()
	// A load restores the saved fuel and lit state; after_load() resumes the loops.
	if (!persistence_saved_atom_construction)
		fuel = 10 // 10 mins
		on = TRUE
		set_light(5)
		keep_fire_on()
		keep_sound_on()
	spawn(50)
		if (map && map.ID == MAP_ANTARCTICA)
			var/obj/map_metadata/antarctica/ANT = map
			ANT.furnace = src

/obj/structure/oven/big/after_load()
	..()
	if (loops_resumed)
		return
	loops_resumed = TRUE
	keep_fire_on()
	keep_sound_on()

/// Keeps the oven sound looping while it is lit.
/obj/structure/oven/big/proc/keep_sound_on()
	if (on && looping && fuel > 0)
		playsound(src, "sound/effects/fireplace-[rand(1, 6)].ogg", 75, TRUE, -1)
		spawn(50) // 6 seconds
			keep_sound_on()

/// Keeps the oven light and icon updated while it is lit.
/obj/structure/oven/big/proc/keep_fire_on()
	if (on && looping && fuel > 0)
		set_light(5)
		update_icon()
		fire_loop()
		spawn(600) // 1 minute
			keep_fire_on()
	else
		on = FALSE
		set_light(0)
		return

/obj/structure/oven/big/attack_hand(var/mob/living/human/H)
	if (!on && fuel > 0)
		H.visible_message(SPAN_NOTICE("[H] lights \the [name]."), SPAN_NOTICE("You light \the [name]."))
		on = TRUE
		note_firing(H, src)
		keep_fire_on()
		keep_sound_on()
	//no manual turning off
	H.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

/obj/structure/oven/big/examine(mob/user)
	..()
	to_chat(user, "It has <b>[fuel] minutes</b> of fuel remaining.")
