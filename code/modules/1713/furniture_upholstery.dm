// Two fitted parts per modular frame. Each record owns one paid sheet.
#define FURNITURE_REFIT_TIME (4 SECONDS)

/// Returns the upholstery material name of item W, or null.
/proc/furniture_upholstery_material(obj/item/W)
	if (istype(W, /obj/item/stack/material/cloth)) return "cloth"
	if (istype(W, /obj/item/stack/material/woolcloth)) return "woolcloth"
	if (istype(W, /obj/item/stack/material/leather) && W.type == /obj/item/stack/material/leather) return "leather"
	return null

/// Returns the stack type for an upholstery kind, or null.
/proc/furniture_upholstery_stack(kind)
	switch (kind)
		if ("cloth") return /obj/item/stack/material/cloth
		if ("woolcloth") return /obj/item/stack/material/woolcloth
		if ("leather") return /obj/item/stack/material/leather
	return null

/// Returns the material kind stored in an upholstery record, or null if invalid.
/proc/furniture_upholstery_kind(record)
	if (!istext(record)) return null
	var/list/parts = splittext(record, "|")
	if (parts.len == 2 && furniture_upholstery_stack(parts[1]))
		return parts[1]
	return null

/// Returns the dye colour stored in an upholstery record, or null.
/proc/furniture_upholstery_dye(record)
	var/kind = furniture_upholstery_kind(record)
	if (!kind || kind == "leather") return null
	var/list/parts = splittext(record, "|")
	return tailoring_color_valid(parts[2]) ? lowertext(parts[2]) : null

/// Returns the upholstery record text for a material kind and dye, or null.
/proc/furniture_upholstery_record(kind, dye = null)
	if (!furniture_upholstery_stack(kind))
		return null
	return "[kind]|[kind != "leather" && tailoring_color_valid(dye) ? lowertext(dye) : "-"]"

/// Returns a short description of an upholstery record, such as the material and dye.
/proc/furniture_upholstery_description(record)
	var/kind = furniture_upholstery_kind(record)
	if (!kind) return "bare"
	var/color = fabric_dye_label(furniture_upholstery_dye(record))
	return color ? "[kind] ([color])" : kind

/// Returns TRUE when H knows how to use the upholstery and dye in record.
/proc/furniture_upholstery_allowed(mob/living/human/H, record)
	var/dye = furniture_upholstery_dye(record)
	return !record || (furniture_upholstery_kind(record) && (!dye || crafting_node_allowed(H, tailoring_dye_node(dye))))

/// Returns the names of the upholstered parts of a furniture shape.
/proc/furniture_upholstery_slots(shape)
	switch (shape)
		if ("Bed") return list("Mattress", "Cover")
		if ("Stool") return list("Seat")
	return list("Seat", "Back")

/// Returns the display colour of an upholstery record, or null.
/proc/furniture_upholstery_color(record)
	var/kind = furniture_upholstery_kind(record)
	if (!kind) return null
	var/dye = furniture_upholstery_dye(record)
	if (dye)
		return kind == "woolcloth" ? tailoring_tint(dye, "#e6dccb") : dye
	var/material/M = get_material_by_name(kind)
	return kind == "woolcloth" ? "#e6dccb" : M?.icon_colour

/// Drops the upholstery material of record on turf site. Returns TRUE when something was dropped.
/proc/furniture_refund_upholstery(record, turf/site)
	var/path = furniture_upholstery_stack(furniture_upholstery_kind(record))
	if (!path || !site) return FALSE
	new path(site)
	return TRUE

// Preview and finished structure both use these same directional layers.
/// Builds the list of image layers for a furniture design from its shape, finish and upholstery.
/proc/furniture_design_layers(shape, finish, part_a, part_b)
	var/list/layers = list()
	var/is_bed = shape == "Bed"
	var/is_stool = shape == "Stool"
	var/frame_state = is_stool ? "stool_base" : (is_bed ? "bed" : "chair")
	var/image/frame = image('icons/obj/bed_chair.dmi', frame_state)
	frame.color = furniture_finish_color(finish) || furniture_finish_color("Natural")
	layers += frame
	var/first = furniture_upholstery_color(part_a)
	if (first)
		var/image/A
		if (is_stool)
			A = image('icons/obj/bed_chair.dmi', "stool_padding")
		else
			A = image('icons/obj/furniture_upholstery.dmi', is_bed ? "bed_mattress" : "chair_seat")
		A.color = first
		layers += A
	var/second = furniture_upholstery_color(part_b)
	if (second && !is_stool)
		var/image/B = image('icons/obj/furniture_upholstery.dmi', is_bed ? "bed_cover" : "chair_back")
		B.color = second
		layers += B
	return layers

// The same frame and cushion sprites and tints as furniture_design_layers(),
// stacked by the picker window: no icon is built here.
/// Returns the picker picture of a furniture design.
/proc/furniture_design_picture(shape, finish, part_a, part_b)
	var/list/stack = list()
	for (var/image/I in furniture_design_layers(shape, finish, part_a, part_b))
		stack += list(list(I.icon, I.icon_state, I.color))
	return picker_layers(stack)

/// Returns the picker rows for the upholstered parts of shape: what covers each now, greyed when bare if bare_reason is given.
/proc/furniture_slot_rows(shape, finish, part_a, part_b, bare_reason = null)
	var/list/rows = list()
	var/list/slots = furniture_upholstery_slots(shape)
	for (var/i in 1 to slots.len)
		var/record = i == 1 ? part_a : part_b
		var/colour = furniture_upholstery_color(record)
		rows += list(picker_option(slots[i], "Now [furniture_upholstery_description(record)].", furniture_design_picture(shape, finish, i == 1 ? part_a : null, i == 2 ? part_b : null), null, (bare_reason && !record) ? bare_reason : null, null, colour ? list(colour) : null))
	return rows

/obj/structure/bed
	var/modular_furniture_shape = null
	var/furniture_upholstery_a = null
	var/furniture_upholstery_b = null
	var/tmp/furniture_refit_busy = FALSE

/obj/structure/bed/persistence_runtime_var(key)
	return key == "furniture_refit_busy" || ..()

/// Draws the modular furniture from its shape, finish and upholstery. Returns TRUE when it has a shape.
/obj/structure/bed/proc/render_modular_furniture()
	if (!modular_furniture_shape) return FALSE
	var/list/slots = furniture_upholstery_slots(modular_furniture_shape)
	desc = "[initial(desc)] [slots[1]]: [furniture_upholstery_description(furniture_upholstery_a)]; [slots[2]]: [furniture_upholstery_description(furniture_upholstery_b)]."
	icon_state = ""
	overlays.Cut()
	overlays += furniture_design_layers(modular_furniture_shape, furniture_finish, furniture_upholstery_a, furniture_upholstery_b)
	// No armrest layer over a sitter: the stock "chair_armrest" is shaped for
	// the padded armchair and does not fit the wooden frame drawn here.
	return TRUE

/// Removes both upholstery parts from the furniture and refunds them.
/obj/structure/bed/proc/strip_modular_upholstery()
	if (!modular_furniture_shape) return
	var/turf/site = get_turf(src)
	furniture_refund_upholstery(furniture_upholstery_a, site)
	furniture_refund_upholstery(furniture_upholstery_b, site)
	furniture_upholstery_a = null
	furniture_upholstery_b = null

/// Returns TRUE when the furniture is unoccupied and H may still refit it.
/obj/structure/bed/proc/modular_refit_ready(mob/living/human/H, obj/item/W, turf/site, datum/save_epoch)
	return !buckled_mob && furniture_refit_ready(src, H, W, site, save_epoch)

/// Returns TRUE when furniture F can still be refitted by H with W at site.
/proc/furniture_refit_ready(atom/movable/F, mob/living/human/H, obj/item/W, turf/site, datum/save_epoch)
	return isturf(site) && !QDELETED(F) && !QDELETED(H) && !QDELETED(W) && F.loc == site && H.Adjacent(F) && W.loc == H && (W == H.l_hand || W == H.r_hand) && !H.incapacitated() && H.can_use_hands() && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required && save_epoch == persistence_admission_identity && crafting_node_allowed(H, "basic_furniture")

/// Handles using item W on the modular furniture's upholstery for user. Returns TRUE when it was handled.
/obj/structure/bed/proc/modular_upholstery_click(obj/item/W, mob/user)
	if (!modular_furniture_shape) return FALSE
	var/kind = furniture_upholstery_material(W)
	var/removing = is_tool(W, TOOL_WIRECUTTER)
	if (!kind && !removing)
		if (!istype(W, /obj/item/stack)) return FALSE
		to_chat(user, SPAN_WARNING("Use cloth, woolcloth or leather for these upholstery parts."))
		return TRUE
	if (!ishuman(user)) return TRUE
	var/mob/living/human/H = user
	var/turf/site = loc
	var/datum/save_epoch = persistence_admission_identity
	if (furniture_refit_busy || !isturf(site) || !modular_refit_ready(H, W, site, save_epoch))
		to_chat(H, SPAN_WARNING("Hold your materials or cutters beside the unoccupied furniture. You need Basic Furniture knowledge."))
		return TRUE
	furniture_refit_busy = TRUE
	refit_modular_upholstery(H, W, site, save_epoch, kind)
	furniture_refit_busy = FALSE
	return TRUE

/// Lets H choose a part of the furniture and refit its upholstery with item W.
/obj/structure/bed/proc/refit_modular_upholstery(mob/living/human/H, obj/item/W, turf/site, datum/save_epoch, kind)
	var/list/slots = furniture_upholstery_slots(modular_furniture_shape)
	var/choice = WWinput(H, "Which part do you want to work on?", "Upholstery", null, slots)
	var/index = slots.Find(choice)
	if (!index || !modular_refit_ready(H, W, site, save_epoch)) return
	var/previous = index == 1 ? furniture_upholstery_a : furniture_upholstery_b
	if (!kind && !previous)
		to_chat(H, SPAN_NOTICE("That part is already bare."))
		return
	var/dye = null
	if (kind && kind != "leather")
		dye = furniture_choose_dye(H, lowertext(choice), furniture_upholstery_dye(previous))
		if (!tailoring_color_valid(dye)) return
	var/record = furniture_upholstery_record(kind, dye)
	if (!modular_refit_ready(H, W, site, save_epoch) || !furniture_upholstery_allowed(H, record))
		return
	if (!do_after(H, FURNITURE_REFIT_TIME, src) || !modular_refit_ready(H, W, site, save_epoch) || !furniture_upholstery_allowed(H, record))
		return
	commit_modular_upholstery(W, site, index, previous, kind, record)

/// Commits a new upholstery record to the chosen part and refunds the old one. Returns TRUE on success.
/obj/structure/bed/proc/commit_modular_upholstery(obj/item/W, turf/site, index, previous, kind, record)
	if (!modular_furniture_shape || (index != 1 && index != 2) || loc != site || !isturf(site))
		return FALSE
	if (previous != (index == 1 ? furniture_upholstery_a : furniture_upholstery_b))
		return FALSE
	if (!furniture_upholstery_pay(W, previous, kind, record))
		return FALSE
	if (index == 1)
		furniture_upholstery_a = record
	else
		furniture_upholstery_b = record
	furniture_refund_upholstery(previous, site)
	update_icon()
	return TRUE

/// Takes the payment for refitting upholstery with W. Returns TRUE when it was paid.
/proc/furniture_upholstery_pay(obj/item/W, previous, kind, record)
	if (kind)
		var/obj/item/stack/S = W
		return furniture_upholstery_material(S) == kind && furniture_upholstery_kind(record) == kind && S.use(1)
	return !record && previous && is_tool(W, TOOL_WIRECUTTER)

/obj/item/weapon/stool/wood/modular
	name = "crafted stool"
	desc = "A portable stool assembled from a furniture project."
	var/furniture_finish = "Natural"
	var/furniture_upholstery_a = null
	var/tmp/furniture_refit_busy = FALSE

/obj/item/weapon/stool/wood/modular/persistence_runtime_var(key)
	return key == "furniture_refit_busy" || ..()

/obj/item/weapon/stool/wood/modular/update_icon()
	desc = "[initial(desc)] Seat: [furniture_upholstery_description(furniture_upholstery_a)]."
	icon_state = ""
	overlays.Cut()
	overlays += furniture_design_layers("Stool", furniture_finish, furniture_upholstery_a, null)

/obj/item/weapon/stool/wood/modular/after_load()
	..()
	update_icon()

/obj/item/weapon/stool/wood/modular/dismantle()
	var/turf/site = get_turf(src)
	furniture_refund_upholstery(furniture_upholstery_a, site)
	furniture_upholstery_a = null
	..()

/obj/item/weapon/stool/wood/modular/attackby(obj/item/weapon/W, mob/user)
	var/kind = furniture_upholstery_material(W)
	if (!kind && !is_tool(W, TOOL_WIRECUTTER))
		if (istype(W, /obj/item/stack))
			to_chat(user, SPAN_WARNING("Use cloth, woolcloth or leather to cover the seat."))
			return TRUE
		return ..()
	if (!ishuman(user))
		return TRUE
	var/mob/living/human/H = user
	var/turf/site = loc
	var/datum/save_epoch = persistence_admission_identity
	if (furniture_refit_busy || !furniture_refit_ready(src, H, W, site, save_epoch))
		to_chat(H, SPAN_WARNING("Set the stool down and hold your materials or cutters. You need Basic Furniture knowledge."))
		return TRUE
	furniture_refit_busy = TRUE
	refit_modular_seat(H, W, site, save_epoch, kind)
	furniture_refit_busy = FALSE
	return TRUE

/// Lets H refit the stool seat with item W.
/obj/item/weapon/stool/wood/modular/proc/refit_modular_seat(mob/living/human/H, obj/item/W, turf/site, datum/save_epoch, kind)
	var/previous = furniture_upholstery_a
	if (!kind && !previous)
		to_chat(H, SPAN_NOTICE("The seat is already bare."))
		return
	var/dye = null
	if (kind && kind != "leather")
		dye = furniture_choose_dye(H, "seat", furniture_upholstery_dye(previous))
		if (!tailoring_color_valid(dye)) return
	var/record = furniture_upholstery_record(kind, dye)
	if (!furniture_refit_ready(src, H, W, site, save_epoch) || !furniture_upholstery_allowed(H, record))
		return
	if (!do_after(H, FURNITURE_REFIT_TIME, src) || !furniture_refit_ready(src, H, W, site, save_epoch) || !furniture_upholstery_allowed(H, record))
		return
	commit_modular_seat(W, site, previous, kind, record)

/// Commits a new seat upholstery record and refunds the old one. Returns TRUE on success.
/obj/item/weapon/stool/wood/modular/proc/commit_modular_seat(obj/item/W, turf/site, previous, kind, record)
	if (!isturf(site) || loc != site || furniture_upholstery_a != previous || !furniture_upholstery_pay(W, previous, kind, record))
		return FALSE
	furniture_upholstery_a = record
	furniture_refund_upholstery(previous, site)
	update_icon()
	return TRUE

#undef FURNITURE_REFIT_TIME
