// Metal, springs, wire and leather out of what stands about: wrecks, junk,
// stoves, fridges, washing machines, televisions and computers. It is the way
// to weapons and armour for whoever does not find them, for the game's own
// benches need the same materials. It is slow, and loud.

/obj
	/// How many pieces a survivor has already taken off this. Null when it is as it was.
	var/salvaged = null

/// Things that can be taken to pieces: type -> list(tools that do it, skill, pieces, list(material = list(chance, least, most)), how far it is heard).
/proc/outbreak_salvage()
	var/static/list/table
	if (!table)
		table = outbreak_salvage_table()
	return table

/proc/outbreak_salvage_table()
	var/list/wreck = list(
		/obj/item/stack/material/iron = list(80, 1, 3),
		/obj/item/stack/material/steel = list(55, 1, 2),
		/obj/item/machine_part/spring = list(30, 1, 1),
		/obj/item/stack/material/leather = list(25, 1, 1),
		/obj/item/stack/cable_coil = list(20, 1, 3),
		/obj/item/stack/material/glass = list(15, 1, 1),
		/obj/item/stack/material/rubber = list(20, 1, 2))
	return list(
		/obj/structure/props/car_wreck/truck = list(TOOL_WELDER | TOOL_CROWBAR | TOOL_WRENCH, "mechanics", 10, wreck, 16),
		/obj/structure/props/car_wreck = list(TOOL_WELDER | TOOL_CROWBAR | TOOL_WRENCH, "mechanics", 6, wreck, 16),
		/obj/structure/props/junk = list(TOOL_WELDER | TOOL_CROWBAR | TOOL_WRENCH, "mechanics", 2, list(
			/obj/item/stack/material/iron = list(70, 1, 2),
			/obj/item/stack/material/steel = list(20, 1, 1),
			/obj/item/machine_part/spring = list(15, 1, 1)), 10),
		/obj/structure/props/stove = list(TOOL_WRENCH | TOOL_SCREWDRIVER, "mechanics", 2, list(
			/obj/item/stack/material/iron = list(90, 1, 2),
			/obj/item/stack/material/steel = list(35, 1, 1),
			/obj/item/machine_part/spring = list(40, 1, 1)), 8),
		/obj/structure/oven/stove = list(TOOL_WRENCH | TOOL_SCREWDRIVER, "electrical", 2, list(
			/obj/item/stack/material/iron = list(90, 1, 2),
			/obj/item/stack/cable_coil = list(50, 1, 2),
			/obj/item/machine_part/spring = list(40, 1, 1)), 8),
		/obj/structure/closet/fridge = list(TOOL_WRENCH | TOOL_SCREWDRIVER, "electrical", 2, list(
			/obj/item/stack/material/iron = list(70, 1, 2),
			/obj/item/stack/cable_coil = list(70, 1, 3),
			/obj/item/stack/material/copper = list(35, 1, 1)), 8),
		/obj/machinery/washing_machine = list(TOOL_WRENCH | TOOL_SCREWDRIVER, "electrical", 2, list(
			/obj/item/stack/material/iron = list(70, 1, 2),
			/obj/item/machine_part/spring = list(70, 1, 2),
			/obj/item/machine_part/belt = list(40, 1, 1),
			/obj/item/stack/cable_coil = list(40, 1, 2)), 8),
		/obj/structure/TV = list(TOOL_SCREWDRIVER, "electrical", 1, list(
			/obj/item/stack/material/electronics = list(80, 1, 2),
			/obj/item/stack/material/glass = list(50, 1, 1),
			/obj/item/stack/cable_coil = list(80, 1, 3)), 5),
		/obj/structure/props/computerprops = list(TOOL_SCREWDRIVER, "electrical", 1, list(
			/obj/item/stack/material/electronics = list(90, 1, 3),
			/obj/item/stack/material/plastic = list(50, 1, 1),
			/obj/item/stack/cable_coil = list(60, 1, 2)), 5))

/// Returns the entry of outbreak_salvage() for A, or null.
/proc/outbreak_salvage_of(atom/A)
	for (var/path in outbreak_salvage())
		if (istype(A, path))
			return outbreak_salvage()[path]
	return null

/// Hook of resolve_attackby(): what a survivor does with tool to A before anything else happens. Returns TRUE when it was something of this mode.
/proc/outbreak_work_on(obj/item/tool, atom/A, mob/living/human/user)
	if (!istype(user) || !user.survivor || user.a_intent != I_HELP)
		return FALSE
	if (istype(A, /obj/item/clothing))
		if (istype(tool, /obj/item/outbreak_sewing_kit))
			var/obj/item/outbreak_sewing_kit/kit = tool
			if (kit.ready(A, user))
				kit.work_on(A, user)
			return TRUE
		if (istype(tool, /obj/item/weapon/newspaper))
			outbreak_pad(tool, A, user)
			return TRUE
		return FALSE
	if (istype(tool, /obj/item/weapon/reagent_containers/glass) && istype(A, /obj/structure/vehicleparts/frame))
		return vehicle_siphon(tool, A, user)
	if (!isobj(A) || !tool.tool_flags)
		return FALSE
	var/list/entry = outbreak_salvage_of(A)
	if (!entry || !(tool.tool_flags & entry[1]))
		return FALSE
	outbreak_take_pieces(A, entry, tool, user)
	return TRUE

/// Lets H take pieces off O until it is gone, they stop or something stops them.
/proc/outbreak_take_pieces(obj/O, list/entry, obj/item/tool, mob/living/human/H)
	if (istype(O, /obj/structure/closet))
		if (O.ground_unstocked)
			O.ground_ensure_stocked()
		if (length(O.contents))
			to_chat(H, SPAN_WARNING("Empty [O] first."))
			return
	var/torch = is_tool(tool, TOOL_WELDER)
	var/skill = entry[2]
	H.visible_message(SPAN_NOTICE("[H] starts taking [O] to pieces."), SPAN_NOTICE("You start taking [O] to pieces. It is a noisy job."))
	while (!QDELETED(O) && !QDELETED(H))
		var/level = H.outbreak_level(skill)
		playsound(O, torch ? 'sound/effects/sparks1.ogg' : (is_tool(tool, TOOL_CROWBAR) ? 'sound/items/Crowbar.ogg' : 'sound/items/Ratchet.ogg'), 60, TRUE)
		outbreak_noise(O, entry[5] - round(level / 2))
		if (!do_after(H, (torch ? 60 : 100) * (1 - 0.05 * level), O) || QDELETED(O) || QDELETED(tool) || H.get_active_hand() != tool)
			return
		var/list/got = outbreak_piece(entry[4], level, torch, get_turf(H), storey_of(H))
		to_chat(H, got.len ? SPAN_NOTICE("You get [english_list(got)] off [O].") : SPAN_WARNING("That piece was good for nothing."))
		H.outbreak_practise(skill, 2)
		H.outbreak_swing(tool)
		if (++O.salvaged >= entry[3])
			H.visible_message(SPAN_NOTICE("[H] takes the last of [O] apart."), SPAN_NOTICE("Nothing is left of [O]."))
			qdel(O)
			return

/// Rolls what one piece gives and lays it on T. Returns the names of it.
/proc/outbreak_piece(list/materials, level, torch, turf/T, storey)
	. = list()
	for (var/path in materials)
		var/list/roll = materials[path]
		// Someone who knows the work spoils less, and a torch cuts clean.
		if (!prob(roll[1] * (0.6 + 0.06 * level + (torch ? 0.2 : 0))))
			continue
		var/count = rand(roll[2], roll[3])
		if (ispath(path, /obj/item/stack))
			var/obj/item/stack/S = new path(T, count, FALSE)
			S.update_icon()
			if (storey)
				storey_put_new(S, storey)
			. += "[count] [S.name]"
			continue
		for (var/n in 1 to count)
			var/obj/item/I = new path(T)
			if (storey)
				storey_put_new(I, storey)
		var/obj/item/kind = path
		. += count > 1 ? "[count] [initial(kind.name)]s" : "\a [initial(kind.name)]"

/// Returns TRUE when this survivor knows how guns are put together, from their work or a book, and is handy enough for the gun bench.
/mob/living/human/proc/outbreak_gunsmith()
	return survivor && outbreak_level("crafting") >= 2 && (survivor.occupation == "Gunsmith" || survivor.books["The Home Gunsmith"] >= 1)
