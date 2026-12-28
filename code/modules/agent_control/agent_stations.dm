// What an agent character (docs/agent-control.md) sees of the things people work at: furnaces, anvils, mills, wheels,
// engines and lamps. Each says what its sprite and a look at it (examine) tell a player, as fields of its row in
// character_observe; tools/agent-control/maker.py works them from there. lit is 1 while it burns or runs.

/// Returns what a look at this thing tells about its work, as fields for its observation row, or null when it is no such thing.
/atom/movable/proc/agent_work_row()
	return null

/// Returns the minutes left of a firing, as examining it tells them.
/proc/agent_minutes_left(deciseconds)
	return max(1, round(deciseconds / 600))

// Bloomery, kilns, lime kiln and blast furnace.
/obj/structure/furnace/agent_work_row()
	var/list/row = list("lit" = on ? 1 : 0, "fuel" = round(fuel, 0.1), "fuel_needed" = firing_fuel_cost())
	if (iron > 0 || iron_sand > 0)
		row["charge"] = iron + iron_sand
		row["holds"] = "[iron] iron ore[iron_sand > 0 ? " and [iron_sand] iron sand" : ""]"
	var/list/bars = melting_load() // melting.dm
	if (bars.len)
		row["melts_into"] = melting_text(bars)
	for (var/obj/item/weapon/clay/mold/vessel in contents)
		row["holds"] = "[vessel.name]"
	var/refusal = firing_refusal()
	if (refusal)
		row["refusal"] = refusal
	return row

/obj/structure/steel_works/agent_work_row()
	var/list/row = list("lit" = burning ? 1 : 0, "fuel" = round(fuel, 0.1), "fuel_needed" = fuel_needed(), "charge" = charge, "charge_limit" = charge_limit)
	if (burning)
		row["minutes_left"] = agent_minutes_left(burn_left)
	return row

/obj/structure/charcoal_clamp/agent_work_row()
	var/list/row = list("lit" = burning ? 1 : 0, "charge" = wood_charge)
	if (burning)
		row["minutes_left"] = agent_minutes_left(burn_left)
	return row

/obj/structure/carburizing_pot/agent_work_row()
	var/list/row = list("lit" = burning ? 1 : 0, "charge" = bars, "fuel" = charcoal, "fuel_needed" = charcoal_needed())
	if (burning)
		row["minutes_left"] = agent_minutes_left(burn_left)
	return row

/obj/structure/anvil/agent_work_row()
	return list("lit" = in_use ? 1 : 0)

/obj/structure/mill/agent_work_row()
	return list("lit" = workers_list?.len ? 1 : 0, "fastened" = anchored ? 1 : 0, "holds" = current_material ? "[current_material.name]" : "nothing")

// Mill wheels, windmills and the machines they drive: why one stands still is what a look at it says.
/obj/structure/workshop_machine/agent_work_row()
	return list("fastened" = anchored ? 1 : 0)

/obj/structure/workshop_machine/mover/agent_work_row()
	var/list/row = list("lit" = turning() ? 1 : 0, "fastened" = anchored ? 1 : 0)
	var/refusal = idle_reason()
	if (refusal)
		row["refusal"] = refusal
	return row

/obj/structure/engine/agent_work_row()
	var/list/row = list("lit" = on ? 1 : 0, "fastened" = anchored ? 1 : 0, "wired" = connections?.len ? 1 : 0)
	if (broken)
		row["refusal"] = "It is broken."
	if (fueltank)
		row["fuel"] = round(fueltank.reagents ? fueltank.reagents.total_volume : 0)
	return row

// The iron furnace that heats a steam engine or a boiler. Its fuel is counted in seconds.
/obj/structure/heatsource/agent_work_row()
	return list("lit" = on ? 1 : 0, "fuel" = round(max(0, fuel)), "fastened" = anchored ? 1 : 0)

/obj/structure/lamp/agent_work_row()
	var/list/row = list("lit" = on ? 1 : 0, "fastened" = anchored ? 1 : 0, "wired" = powersource ? 1 : 0)
	if (lamp_broken || !lamp_inside)
		row["refusal"] = lamp_inside ? "Its bulb is broken." : "It has no bulb."
	return row

// What it is set to make, the petroleum in it, and the sheets of rubber that lie ready.
/obj/structure/bakelizer/agent_work_row()
	return list("lit" = active ? 1 : 0, "fastened" = anchored ? 1 : 0, "wired" = powersource ? 1 : 0, "setting" = setting,
		"petroleum" = round(volume), "ready" = synthetic_rubber)

// The axis a land vehicle or a boat is joined on: whether its frames and parts are bound together yet, as clicking it tells (vehicle_assembly.dm).
/obj/structure/vehicleparts/axis/agent_work_row()
	return list("joined" = components.len ? 1 : 0)

// A crate or closet: its lid is up or down.
/obj/structure/closet/agent_work_row()
	return list("open" = opened ? 1 : 0)

// A petroleum spring gives a bucket's worth now and then, and stands dry until it has filled again.
/obj/structure/oil_spring/agent_work_row()
	return counter > 0 ? null : list("dry" = 1)

// A patch of wild herbs: whether it has a sprig to pick now, as examining it says.
/obj/structure/wild/flowers/wild_herb/agent_work_row()
	return list("ripe" = (sprigs > 0 && !herb_dormant()) ? 1 : 0)

// A mold or smelting pot, in a hand, a bag or on the ground: whether it was fired and the metal in it.
/obj/item/weapon/clay/mold/agent_work_row()
	var/list/row = list("fired" = fired ? 1 : 0)
	if (capacity > 0)
		row["molten"] = list("metal" = current_material, "units" = capacity)
	var/list/raw = list()
	for (var/metal in contents_materials)
		if (contents_materials[metal] > 0)
			raw[metal] = contents_materials[metal]
	if (raw.len)
		row["raw"] = raw
	if (fired)
		row["room"] = free_capacity()
	return row

// A bag, on someone's back or on the ground: the room left in it, in the units agent_item_detail gives as size.
/obj/item/weapon/storage/agent_work_row()
	var/room = max_storage_space
	for (var/obj/item/I in contents)
		room -= I.get_storage_cost()
	return list("room" = max(0, room))

#define AGENT_WEAR_SEASONS 16 // a wall with longer to stand than this needs no mention

/// Returns the signs of wear on wall or roof O that its sprite and examining it show (marks: how cracked or mouldy it is), or null.
/proc/agent_wear_row(obj/O, marks = 0)
	var/list/row = list()
	if (marks)
		row["cracks"] = marks
	if (O.seasonal_construction_condition())
		var/left = O.seasonal_construction_seasons_left()
		if (O.seasonal_construction_ruined())
			row["ruin"] = 1
		else if (left <= AGENT_WEAR_SEASONS)
			row["seasons_left"] = left
	return row.len ? row : null

#undef AGENT_WEAR_SEASONS

/obj/covers/agent_work_row()
	return wall ? agent_wear_row(src, max(cracked, moldy)) : null

// A log wall being raised, and one whose corners and gaps are not done yet: looking at it closely says so (log_wall_building.dm).
/obj/covers/wood_wall/log_build/agent_work_row()
	return list("logs_missing" = logs_missing())

/obj/covers/wood_wall/log/agent_work_row()
	var/list/row = ..() || list()
	if (!notched)
		row["unnotched"] = 1
	if (!chinked)
		row["gaps"] = 1
	return row.len ? row : null

/obj/roof/agent_work_row()
	return agent_wear_row(src)

/// Returns what examining a dug well or waterhole tells viewer M beside it: its depth, how deep its sides stand, the water in it or how wet its earth is.
/obj/structure/sink/proc/agent_well_row(mob/M)
	if (!dug_depth || !within_reach(src, M, 2))
		return null
	dug_settle()
	var/list/row = list("dug" = dug_depth, "dug_limit" = dug_max_depth())
	var/column = dug_column()
	if (column > 0)
		row["water_depth"] = column >= 2 ? "deep" : (column >= 1 ? "good" : "little")
		row["water_down"] = round(dug_table(), 0.5)
	else
		var/gap = -(dug_depth - dug_table())
		row["water_depth"] = "none"
		row["earth"] = gap <= 1 ? "wet" : (gap <= 2.5 ? "damp" : "dry")
	if (salt_ground_at(get_turf(src)))
		row["salt"] = 1
	return row

/// Returns TRUE when mined-out ground T gives a pickaxe stone but no ore. Its name is that of plain dirt.
/proc/agent_bedrock_at(turf/T)
	return mountain_seam_ground(T) && !mountain_seam_is_seam(T.x, T.y)

/// Returns the ore a seam shows on mined-out ground T (mountain_seams.dm draws it there), or null.
/proc/agent_seam_at(turf/T)
	if (!mountain_seam_ground(T) || !mountain_seam_is_seam(T.x, T.y))
		return null
	return mountain_seam_ore_name(mountain_seam_district_ore(T.x, T.y))
