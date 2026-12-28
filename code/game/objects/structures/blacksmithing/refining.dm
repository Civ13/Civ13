////Furnaces////
/obj/structure/furnace
	name = "bloomery"
	desc = "An industrial bloomery, used to smelter iron into sponge iron. Can also be used to recycle materials."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "bloomery"
	layer = 2.9
	density = TRUE
	anchored = TRUE
	flags = OPENCONTAINER | NOREACT
	var/base_state = "bloomery"
	var/on = FALSE
	var/fuel = 0
	var/iron = 0
	var/smelt_time = 250 // deciseconds per smelt
	var/paid_smelt_time = 0 // includes any bellows time reduction for the active firing
	var/blown_firing = FALSE // the firing under way started under a bellows blast
	not_movable = TRUE
	not_disassemblable = FALSE
	tilt_icon = 'icons/effects/tilt_furnaces.dmi'
	tilt_state = "*"
	tilt_one_sided = TRUE

// In the 2.5D view it is a solid (tests/sprites/create_furnace_models.py), with its fire in it and smoke over it when lit.
/obj/structure/furnace/tilt_look()
	return (base_state in list("stone_kiln", "sandstone_kiln", "clay_kiln", "bloomery", "blast_furnace", "lime_kiln")) ? icon_state : null

/obj/structure/furnace/tilt_over()
	return on && (base_state in list("bloomery", "lime_kiln")) ? "[base_state]_smoke" : null

/obj/structure/furnace/update_icon()
	if (on)
		icon_state = "[base_state]_on"
		set_light(4)
	else
		icon_state = base_state
		set_light(0)

// Manual bloomery and blast-furnace stacks share the same payment and credits.
/obj/structure/furnace/proc/accept_manual_stack(var/obj/item/I, var/mob/living/human/H)
	var/refusal = fuel_refusal(I)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return
	var/furnace_fuel = solid_fuel_value(I, fuel_rates())
	if (furnace_fuel)
		record_wood_fuel(I, furnace_fuel)
		fuel += furnace_fuel
		to_chat(H, "You place \the [I] in \the [src], refueling it.")

	else if (istype(I, /obj/item/stack/ore/iron) || remelts(I))
		iron += I.amount
		to_chat(H, "You place \the [I] in \the [src].")

	else
		to_chat(H, "<span class = 'warning'>You can't smelt this.</span>")
		return

	H.remove_from_mob(I)
	I.loc = src
	visible_message("<span class = 'notice'>[H] puts [I] in \the [name].</span>")
	qdel(I)
	return

/obj/structure/furnace/proc/handle_structure_tool(var/obj/item/I, var/mob/living/human/H)
	if (istype(I, /obj/item/weapon/wrench) || (istype(I, /obj/item/weapon/hammer)))
		if (istype(I, /obj/item/weapon/wrench))
			if (timed_toggle_anchor(H))
				return TRUE
		else if (istype(I, /obj/item/weapon/hammer))
			if (!can_dismantle_with_hammer(H))
				return TRUE
			visible_message("<span class='warning'>[H] starts to deconstruct \the [src].</span>")
			playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
			if (do_after(H,50,src) && !QDELETED(src))
				if (!can_dismantle_with_hammer(H))
					return TRUE
				visible_message("<span class='warning'>[H] deconstructs \the [src].</span>")
				empty()
				refund_furnace_dismantle()
				qdel(src)
				return TRUE

	return FALSE

// Furnaces with recoverable construction materials override this hook.
/obj/structure/furnace/proc/refund_furnace_dismantle()
	return

/// Returns the stack path for recycling a recognized metal in a bloomery, or null.
/obj/structure/furnace/proc/recyclable_metal_stack(material_name)
	switch (material_name)
		if ("bronze")
			return /obj/item/stack/material/bronze
		if ("copper")
			return /obj/item/stack/material/copper
		if ("tin")
			return /obj/item/stack/material/tin
		if ("brass")
			return /obj/item/stack/material/brass
		if ("zinc")
			return /obj/item/stack/material/zinc
		if ("iron")
			return /obj/item/stack/material/iron
		if ("steel")
			return /obj/item/stack/material/steel
		if ("pig iron")
			return /obj/item/stack/ore/iron_pig
	return null

/obj/structure/furnace/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !I.loc)
		return
	if (!istype(H))
		return
	if (H.a_intent == I_HELP)
		if (handle_structure_tool(I, H))
			return
		if (istype(I, /obj/item/stack/))
			accept_manual_stack(I, H)
			return
		else if (istype(I, /obj/item/weapon/material))
			var/obj/item/weapon/material/MT = I
			var/mat_name = MT.get_material_name()
			if (mat_name == "wood")
				record_wood_fuel(I, 1)
				fuel += 1
				to_chat(H, "You break \the [MT] and put it into the [src], refueling it.")
				qdel(I)
				return
			var/stack_path = recyclable_metal_stack(mat_name)
			if (!stack_path)
				to_chat(H, SPAN_WARNING("You can't smelt \the [MT] in \the [src]."))
				return
			if (!on && fuel < 1)
				to_chat(H, SPAN_WARNING("The [name] needs fuel to melt down \the [MT]."))
				return
			if (!on)
				burn_structure_fuel(1)
			to_chat(H, "You smelt \the [MT] into [mat_name] [mat_name == "steel" ? "sheets" : "ingots"].")
			spawn_stack(stack_path, src.loc, melted_bars(I.type)) // melting.dm
			qdel(I)
		else if (istype(I, /obj/item) && I.basematerials && I.basematerials.len)
			var/base_mat = I.basematerials[1]
			var/stack_path = recyclable_metal_stack(base_mat)
			if (!stack_path)
				to_chat(H, SPAN_WARNING("You can't recycle \the [I] in \the [src]."))
				return
			if (!on && fuel < 1)
				to_chat(H, SPAN_WARNING("The [name] needs fuel to recycle \the [I]."))
				return
			if (!on)
				burn_structure_fuel(1)
			var/unit_word = base_mat == "steel" ? "sheets" : "ingots"
			to_chat(H, "You recycle \the [I] into [base_mat] [unit_word].")
			spawn_stack(stack_path, src.loc, melted_bars(I.type))
			qdel(I)
		else
			..()
	else
		..()

/obj/structure/furnace/attack_hand(var/mob/living/human/H)
	if (!on && has_firing_fuel())
		visible_message("<span class = 'notice'>[H] turns the [name] on.</span>")
		note_smelting(H, src)
		start_smelt()
		accolade_meet_mob(H, "smelter")
	else if (!on && firing_refusal())
		to_chat(H, SPAN_WARNING(firing_refusal()))
	else if (!on)
		to_chat(H, "<span class = 'warning'>The [name] doesn't have enough fuel! This firing needs [firing_fuel_cost()] and it holds [round(fuel, 0.1)]. Fill it with charcoal or wood.</span>")


// One 25 second smelt; factory_machines.dm starts it from automation too.
/obj/structure/furnace/proc/start_smelt()
	on = TRUE
	blown_firing = bellows_blowing()
	burn_structure_fuel(firing_fuel_cost())
	paid_smelt_time = smelt_time
	schedule_smelt_completion()

/obj/structure/furnace/proc/schedule_smelt_completion()
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(finish_smelt)), paid_smelt_time > 0 ? paid_smelt_time : smelt_time, TIMER_UNIQUE)

/obj/structure/furnace/proc/finish_smelt()
	if (!on)
		return
	on = FALSE
	paid_smelt_time = 0
	update_icon()
	visible_message("<span class = 'notice'>The [name] finishes smelting.</span>")
	process()
	blown_firing = FALSE

/obj/structure/furnace/process()
	melt_load() // melting.dm
	if (iron > 0)
		// A hard blast lets the bloom soak up carbon: some comes out steely.
		var/steely = blown_firing ? steely_bloom_count(iron) : 0
		if (iron - steely > 0)
			spawn_stack(/obj/item/stack/ore/iron_sponge, src.loc, iron - steely)
		if (steely > 0)
			spawn_stack(/obj/item/stack/ore/iron_sponge/steely, src.loc, steely)
		iron = 0
		return
/obj/structure/furnace/verb/empty()
	set category = null
	set name = "Empty"
	set src in range(1)
	unload_melting() // melting.dm
	if (iron > 0)
		spawn_stack(/obj/item/stack/ore/iron, src.loc, iron)
		iron = 0


////////ADVANCED METALLURGY STUFF/////////
/obj/structure/furnace/blast_furnace
	name = "blast furnace"
	desc = "An industrial blast furnace, used to make advanced alloys."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "blast_furnace"
	base_state = "blast_furnace"

/obj/structure/furnace/blast_furnace/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !I.loc)
		return
	if (!istype(H))
		return
	if (H.a_intent == I_HELP)
		if (handle_structure_tool(I, H))
			return
		if (istype(I, /obj/item/stack/))
			accept_manual_stack(I, H)
			return
		else if (istype(I, /obj/item/weapon/material))
			var/obj/item/weapon/material/MT = I
			if (MT.get_material_name() == "wood")
				record_wood_fuel(I, 1)
				fuel += 1
				to_chat(H, "You break \the [MT] and put it into the [src], refueling it.")
				qdel(I)
	else
		..()

/// Returns TRUE when the furnace melts this back into the pig iron it was cast from.
/obj/structure/furnace/proc/remelts(obj/item/I)
	return FALSE

/obj/structure/furnace/blast_furnace/remelts(obj/item/I)
	return istype(I, /obj/item/stack/ore/casting_scrap/iron)

/obj/structure/furnace/blast_furnace/process()
	if (iron > 0)
		iron -= tap_into_molds(iron) // sand_casting.dm
	if (iron > 0)
		spawn_stack(/obj/item/stack/ore/iron_pig, src.loc, iron)
		iron = 0
		return

////////ADVANCED METALLURGY STUFF/////////
/obj/structure/furnace/kiln
	name = "clay kiln"
	desc = "A clay brick kiln for metallurgy. Fire the clay blacksmith ware in a wood stove first, then use the fired ware to heat metal here."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "clay_kiln"
	base_state = "clay_kiln"

/obj/structure/furnace/kiln/stone
	name = "stone kiln"
	desc = "A stone kiln, used for metallurgy."
	icon_state = "stone_kiln"
	base_state = "stone_kiln"
	// Record the actual debit and the exact stack path so it can rejoin the original supply.
	var/stone_build_units
	var/stone_build_type

/obj/structure/furnace/kiln/stone/can_dismantle_with_hammer(mob/user)
	if (not_disassemblable || persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	return ..()

/obj/structure/furnace/kiln/stone/refund_furnace_dismantle()
	var/turf/site = get_turf(src)
	if (!site || (!isnull(stone_build_units) && stone_build_units <= 0))
		return
	var/path = stone_build_type
	var/units = stone_build_units
	if (isnull(units))
		// Old upgrades always paid ten. Older standalone builds could have a discount.
		units = istype(src, /obj/structure/furnace/kiln/stone/campfire) ? 10 : 9
		path = /obj/item/stack/material/stone
	if (units <= 0 || !ispath(path, /obj/item/stack/material/stone))
		return
	stone_build_units = 0
	spawn_stack(path, site, units)

/obj/structure/furnace/kiln/sandstone
	name = "sandstone kiln"
	desc = "A sandstone kiln, used for metallurgy."
	icon_state = "sandstone_kiln"
	base_state = "sandstone_kiln"
	var/sandstone_build_units
	var/sandstone_build_type

/obj/structure/furnace/kiln/sandstone/can_dismantle_with_hammer(mob/user)
	if (not_disassemblable || persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	return ..()

/obj/structure/furnace/kiln/sandstone/refund_furnace_dismantle()
	var/turf/site = get_turf(src)
	var/path = sandstone_build_type
	var/units = sandstone_build_units
	// A map-placed or legacy kiln has no record of what the player paid.
	if (!site || !isnum(units) || isnan(units) || isinf(units) || units <= 0 || !ispath(path, /obj/item/stack/material/sandstone))
		return
	sandstone_build_units = 0
	// Keep the paid subtype even when the site already has a compatible pile.
	var/obj/item/stack/material/sandstone/refund = new path(site, units, FALSE)
	refund.update_icon()

/obj/structure/furnace/kiln/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !I.loc)
		return
	if (!istype(H))
		return
	if (H.a_intent == I_HELP)
		if (handle_structure_tool(I, H))
			return
		if (istype(I, /obj/item/stack/))
			var/kiln_fuel = solid_fuel_value(I, furnace_fuel_rates)
			if (kiln_fuel)
				record_wood_fuel(I, kiln_fuel)
				fuel += kiln_fuel
				to_chat(H, "You place \the [I] in \the [src], refueling it.")
				qdel(I)
				return

			for (var/obj/item/weapon/clay/mold/MCC in contents)
				to_chat(H, "<span class = 'warning'>\The [name] is full.</span>")
				return

		if (accept_crucible(I, H))
			return
		if (accept_aging_steel(I, H)) // alloy_steels.dm
			return
		if (accept_alumina(I, H)) // composite_armour.dm
			return

		else if (istype(I, /obj/item/weapon/material))
			var/obj/item/weapon/material/MT = I
			if (MT.get_material_name() == "wood")
				record_wood_fuel(I, 1)
				fuel += 1
				to_chat(H, "You break \the [MT] and put it into the [src], refueling it.")
				qdel(I)
		if (istype(I, /obj/item/weapon/clay/mold))
			var/obj/item/weapon/clay/mold/MC = I
			if (MC.fired && MC.capacity == 0 && MC.max_capacity > 0 && MC.contents_materials.len)
				H.remove_from_mob(I)
				I.loc = src
				visible_message("<span class = 'notice'>[H] puts [I] in \the [name].</span>")
				return

/obj/structure/furnace/kiln/process()
	fire_crucibles()
	age_steel() // alloy_steels.dm
	fire_alumina() // composite_armour.dm
	for (var/obj/item/weapon/clay/mold/MCC in contents)
		if (MCC.fired && MCC.capacity == 0 && MCC.max_capacity > 0 && MCC.contents_materials.len)
			if (("copper" in MCC.contents_materials) && ("tin" in MCC.contents_materials))
				MCC.capacity = min(MCC.contents_materials["copper"],MCC.contents_materials["tin"])
				MCC.contents_materials["copper"] -= MCC.capacity
				MCC.contents_materials["tin"] -= MCC.capacity
				MCC.current_material = "bronze"
			else if (("copper" in MCC.contents_materials) && ("zinc" in MCC.contents_materials))
				MCC.capacity = min(MCC.contents_materials["copper"],MCC.contents_materials["zinc"])
				MCC.contents_materials["copper"] -= MCC.capacity
				MCC.contents_materials["zinc"] -= MCC.capacity
				MCC.current_material = "brass"
			else
				for(var/i in MCC.contents_materials)
					MCC.capacity = MCC.contents_materials[i]
					MCC.current_material = i
					MCC.contents_materials[i] = 0
			// An alloy takes equal parts. The metal left over stays in the vessel
			// unmelted (it used to vanish) and melts on the next firing, once the
			// alloy has been poured out.
			var/list/left_over = list()
			for (var/i in MCC.contents_materials)
				if (MCC.contents_materials[i] > 0)
					left_over[i] = MCC.contents_materials[i]
			MCC.contents_materials = left_over
			MCC.loc = src.loc
			MCC.update_icon()
