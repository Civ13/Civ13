// Melting made things back down in a bloomery (docs/agent-guides/crafting-resources/README.md, "Melting").
//
// Melting gives back three quarters of the metal the thing costs. The cost is the cheapest way to make it, in
// any of the recyclable metals, so nothing can be made and melted for a profit. A thing no recipe makes gives one bar.
// Hand-sized things melt at once (refining.dm). An anvil, a bell or an all-metal cannon is dragged onto the
// bloomery, lies in it until the next firing, and comes out as bars when that firing ends.

#define MELT_RETURN 0.75
#define MELT_LOAD_TIME 5 SECONDS

/// Returns the metals that recipes are priced in for melting, as material names.
/proc/melting_metals()
	var/static/list/metals
	if (!metals)
		metals = list("bronze", "copper", "tin", "brass", "zinc", "iron", "steel")
	return metals

/// Returns the least metal that making one of path takes, or 0 when no recipe makes it from metal. With metal, only recipes in that metal count.
/proc/metal_cost(path, metal = null)
	var/static/list/costs
	if (!costs)
		costs = list()
	var/key = "[path] [metal]"
	if (key in costs)
		return costs[key]
	var/least = 0
	var/list/priced = list()
	for (var/list_name in craftlist_lists)
		for (var/list/row in craftlist_lists[list_name])
			if (row.len < 6 || row[3] != "[path]")
				continue
			var/list/parts = splittext(row[1], "/") // "/material/iron/"
			if (parts.len < 3 || (metal ? parts[3] != metal : !(parts[3] in melting_metals())))
				continue
			priced += text2num(row[4]) / max(1, text2num(row[6]))
	for (var/name in anvil_recipes)
		var/list/row = anvil_recipes[name]
		if (row[9] != path)
			continue
		if (!metal || metal == "steel")
			priced += row[5]
		if (!metal || metal == "iron")
			priced += row[6]
		if (!metal || metal == "bronze")
			priced += row[7]
	if (!metal)
		priced += tool_head_metal_cost(path)
	for (var/cost in priced)
		if (cost > 0 && (!least || cost < least))
			least = cost
	costs[key] = least
	return least

/// Returns the metal in a tool put together from a head, or in a head that is only cast (blacksmithing.dm), or 0.
/proc/tool_head_metal_cost(path)
	switch (path)
		if (/obj/item/weapon/material/pickaxe, /obj/item/weapon/material/part/pickaxe)
			return 3
		if (/obj/item/weapon/material/spear, /obj/item/weapon/material/part/spearhead)
			return 3
		if (/obj/item/weapon/material/shovel, /obj/item/weapon/material/part/shovel)
			return 2
		if (/obj/item/weapon/material/hatchet, /obj/item/weapon/material/thrown/throwing_axe)
			return 3
		if (/obj/item/weapon/material/hatchet/battleaxe)
			return 8
	return 0

/// Returns the share of these units of metal that melting gives back.
/proc/melted_share(units)
	return round(units * MELT_RETURN)

/// Returns how many bars melting a hand-sized thing of this type gives back.
/proc/melted_bars(path)
	return max(1, round(metal_cost(path) * MELT_RETURN))

//////////////////////////////////////////////////////////////////////////////
// Things too big to hold

/// Returns what this melts into as list(material name = bars), or null when it can't be melted down.
/obj/structure/proc/melts_into()
	return null

/// Returns why this can't go into a bloomery now, or null.
/obj/structure/proc/melting_refusal()
	if (firm_hold_time ? wrenched_down : anchored)
		return "Unfasten \the [src] with a wrench first."
	if (in_use)
		return "Someone is working at \the [src]."
	return null

/obj/structure/anvil/melts_into()
	return list("iron" = round(metal_cost(/obj/structure/anvil, "iron") * MELT_RETURN))

/obj/structure/anvil/steel_faced/melts_into()
	. = ..()
	.["steel"] = round(ANVIL_STEEL_FACE_COST * MELT_RETURN)

/obj/structure/anvil/steel/melts_into()
	return list("steel" = round(metal_cost(/obj/structure/anvil/steel, "steel") * MELT_RETURN))

/obj/structure/anvil/stone/melts_into()
	return null

/obj/structure/bell/melts_into()
	return list("bronze" = round(metal_cost(/obj/structure/bell, "bronze") * MELT_RETURN))

// The wooden hooped cannon and pieces no recipe makes have no price in their barrel's metal.
/obj/structure/cannon/melts_into()
	if (cast_iron)
		return cast_iron_melts_into() // sand_casting.dm
	return list("[barrel_material]" = round(metal_cost(type, barrel_material) * MELT_RETURN))

/obj/structure/cannon/melting_refusal()
	. = ..()
	if (.)
		return
	if (length(loaded))
		return "Unload \the [src] first."
	if (is_loading)
		return "Someone is working at \the [src]."
	if (gunner_chair || loader_chair)
		return "Take the seats off \the [src] first."

/// Returns the bars that the big things lying in this furnace melt into, as list(material name = bars).
/obj/structure/furnace/proc/melting_load()
	. = list()
	if (type != /obj/structure/furnace)
		return
	for (var/obj/structure/S in contents)
		var/list/bars = S.melts_into()
		for (var/metal in bars)
			.[metal] += bars[metal]

/// Returns how many bars the furnace's load will make in all.
/obj/structure/furnace/proc/melting_bars()
	. = 0
	var/list/bars = melting_load()
	for (var/metal in bars)
		. += bars[metal]

/// Returns words for the load, such as "15 iron and 3 steel".
/obj/structure/furnace/proc/melting_text(list/bars)
	var/list/words = list()
	for (var/metal in bars)
		words += "[bars[metal]] [metal]"
	return english_list(words)

/// Turns the load into bars beside the furnace. Called when a firing ends.
/obj/structure/furnace/proc/melt_load()
	var/list/bars = melting_load()
	if (!bars.len)
		return
	for (var/obj/structure/S in contents)
		if (S.melts_into())
			qdel(S)
	for (var/metal in bars)
		spawn_stack(recyclable_metal_stack(metal), src.loc, bars[metal])

/// Takes an unmelted load out again, beside the furnace.
/obj/structure/furnace/proc/unload_melting()
	if (type != /obj/structure/furnace)
		return
	for (var/obj/structure/S in contents)
		if (S.melts_into())
			S.forceMove(get_turf(src))
			if (storey_of(src))
				storey_load_set(S, storey_of(src))

// A bloomery that is broken leaves what lay in it.
/obj/structure/furnace/Destroy()
	if (isturf(loc))
		unload_melting()
	return ..()

/// Whether H may put S in this bloomery now. Tells them why not.
/obj/structure/furnace/proc/can_load_for_melting(obj/structure/S, mob/living/human/H)
	if (QDELETED(S) || QDELETED(src) || !isturf(S.loc) || H.incapacitated() || !within_reach(src, H) || !within_reach(src, S))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	var/list/bars = S.melts_into()
	var/total = 0
	for (var/metal in bars)
		if (!recyclable_metal_stack(metal))
			total = 0
			break
		total += bars[metal]
	if (total <= 0)
		to_chat(H, SPAN_WARNING("You can't melt \the [S] in \the [src]."))
		return FALSE
	if (on)
		to_chat(H, SPAN_WARNING("Wait until \the [src] has finished its firing."))
		return FALSE
	if (melting_bars())
		to_chat(H, SPAN_WARNING("\The [src] is full. Light it, or use Empty to take the load out."))
		return FALSE
	var/refusal = S.melting_refusal()
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	return S.may_shift(H)

/obj/structure/furnace/MouseDrop_T(atom/movable/dropping, mob/living/human/user)
	if (type != /obj/structure/furnace || !istype(dropping, /obj/structure) || !istype(user))
		return ..()
	var/obj/structure/S = dropping
	if (!can_load_for_melting(S, user))
		return
	user.visible_message(SPAN_NOTICE("[user] starts heaving \the [S] into \the [src]."), SPAN_NOTICE("You start heaving \the [S] into \the [src]."))
	if (!do_after(user, MELT_LOAD_TIME, src) || !can_load_for_melting(S, user))
		return
	if (user.pulling == S)
		user.stop_pulling()
	if (storey_of(S))
		storey_load_set(S, 0) // inside, it stands on no storey
	S.forceMove(src)
	to_chat(user, SPAN_NOTICE("You put \the [S] in \the [src]. It will melt into [melting_text(S.melts_into())]. The firing needs [firing_fuel_cost()] fuel and it holds [round(fuel, 0.1)]."))

#undef MELT_RETURN
#undef MELT_LOAD_TIME
