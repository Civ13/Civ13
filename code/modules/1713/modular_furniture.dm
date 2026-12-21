// Furniture projects reuse the tailoring workflow and dyes, but their parts
// are a wooden frame and optional, individually paid upholstery.
#define FURNITURE_PROJECT_CUT_TIME (3 SECONDS)
#define FURNITURE_PROJECT_ASSEMBLE_TIME (6 SECONDS)

/// Returns the furniture type built for a project shape (Chair, Bed or Stool), or null.
/proc/furniture_project_body(shape)
	switch (shape)
		if ("Chair") return /obj/structure/bed/chair/modular
		if ("Bed") return /obj/structure/bed/wood/modular
		if ("Stool") return /obj/item/weapon/stool/wood/modular
	return null

/// Returns the colour code for a furniture finish name, or null.
/proc/furniture_finish_color(finish)
	switch (finish)
		if ("Natural") return "#cda775"
		if ("Honey") return "#e2b36b"
		if ("Dark") return "#906952"
	return null

/obj/structure/bed/chair/modular
	name = "crafted chair"
	desc = "A chair assembled from a furniture project."
	material = "wood"
	modular_furniture_shape = "Chair"

/obj/structure/bed/wood/modular
	name = "crafted bed"
	desc = "A bed assembled from a furniture project."
	modular_furniture_shape = "Bed"

/obj/structure/bed
	var/furniture_finish = null // a named frame finish; null on legacy furniture

/obj/item/furniture_project
	name = "furniture project"
	desc = "A bundle of wooden furniture parts. Use it in hand to design a chair, bed, or stool. Use a held cloth, woolcloth, or leather sheet on it to fit optional upholstery."
	icon = 'icons/obj/bed_chair.dmi'
	icon_state = "stool_preview"
	w_class = ITEM_SIZE_NORMAL
	var/design_shape = "Chair"
	var/design_finish = "Natural"
	var/design_part_a = null
	var/design_part_b = null
	var/cut = FALSE
	var/tmp/working = FALSE

/obj/item/furniture_project/persistence_runtime_var(key)
	return key == "working" || ..()

/// Returns TRUE when H is still holding the project at origin and can work on it.
/obj/item/furniture_project/proc/ready(mob/living/human/H, turf/origin, datum/save_epoch)
	return istype(H) && !QDELETED(H) && !QDELETED(src) && H.loc == origin && isturf(origin) && loc == H && (H.l_hand == src || H.r_hand == src) && !H.incapacitated() && H.can_use_hands() && !persistence_save_in_progress && !persistence_active_operation && !persistence_load_recovery_required && save_epoch == persistence_admission_identity && crafting_node_allowed(H, "basic_furniture")

/// Returns TRUE when the project design is valid for H.
/obj/item/furniture_project/proc/design_allowed(mob/living/human/H)
	return furniture_project_body(design_shape) && furniture_finish_color(design_finish) && furniture_upholstery_allowed(H, design_part_a) && (!design_part_b || (design_shape != "Stool" && furniture_upholstery_allowed(H, design_part_b)))

/// Returns TRUE when H can still upholster with W at site.
/obj/item/furniture_project/proc/upholstery_ready(mob/living/human/H, obj/item/W, turf/site, datum/save_epoch)
	return ready(H, site, save_epoch) && !cut && !QDELETED(W) && W.loc == H && (W == H.l_hand || W == H.r_hand)

/obj/item/furniture_project/attackby(obj/item/W, mob/user)
	var/kind = furniture_upholstery_material(W)
	if (!kind)
		return ..()
	var/mob/living/human/H = user
	var/turf/site = H?.loc
	var/datum/save_epoch = persistence_admission_identity
	if (working || !upholstery_ready(H, W, site, save_epoch))
		to_chat(user, SPAN_WARNING("Hold the uncut furniture project in your other hand."))
		return TRUE
	working = TRUE
	choose_project_upholstery(H, W, site, save_epoch, kind)
	working = FALSE
	return TRUE

/// Asks H which part of the project to cover with sheet W of the given kind, and fits it.
/obj/item/furniture_project/proc/choose_project_upholstery(mob/living/human/H, obj/item/W, turf/site, datum/save_epoch, kind)
	var/list/slots = furniture_upholstery_slots(design_shape)
	var/choice = pick_option(H, "Which part should this sheet cover? It replaces what is there, and the old covering is handed back.", "Upholstery", furniture_slot_rows(design_shape, design_finish, design_part_a, design_part_b))
	var/index = slots.Find(choice)
	if (!index || !upholstery_ready(H, W, site, save_epoch)) return
	var/previous = index == 1 ? design_part_a : design_part_b
	var/dye = null
	if (kind != "leather")
		dye = furniture_choose_dye(H, lowertext(choice), furniture_upholstery_dye(previous))
		if (!tailoring_color_valid(dye)) return
	var/record = furniture_upholstery_record(kind, dye)
	if (upholstery_ready(H, W, site, save_epoch) && furniture_upholstery_allowed(H, record))
		fit_project_upholstery(W, site, index, record)

/// Fits upholstery from stack S on part index of the project. Returns FALSE if it does not fit.
/obj/item/furniture_project/proc/fit_project_upholstery(obj/item/stack/S, turf/site, index, record)
	if (cut || QDELETED(src) || QDELETED(S) || !isturf(site) || (index != 1 && (index != 2 || design_shape == "Stool")))
		return FALSE
	if (!furniture_upholstery_kind(record) || furniture_upholstery_material(S) != furniture_upholstery_kind(record) || !S.use(1))
		return FALSE
	var/previous = index == 1 ? design_part_a : design_part_b
	if (index == 1)
		design_part_a = record
	else
		design_part_b = record
	furniture_refund_upholstery(previous, site)
	return TRUE

/// Removes the upholstery from part index and refunds it at site.
/obj/item/furniture_project/proc/remove_project_upholstery(index, turf/site)
	var/previous = index == 1 ? design_part_a : design_part_b
	if (!furniture_refund_upholstery(previous, site))
		return
	if (index == 1)
		design_part_a = null
	else
		design_part_b = null

/// Returns TRUE when T is a clear floor where H can build furniture.
/obj/item/furniture_project/proc/site_clear(mob/living/human/H, turf/T)
	if (!istype(T, /turf/floor) || T.density || is_open_water(T) || istype(T, /turf/floor/space) || istype(T, /turf/floor/lava) || vessel_building_deck_at(H) || train_deck_at(T))
		return FALSE
	for (var/obj/S in storey_contents(T, src))
		if (!QDELETED(S) && (S.density || istype(S, /obj/structure/bed) || istype(S, /obj/structure/trains)))
			return FALSE
	return TRUE

// Preview uses the same frame and cushion sprites/tints as the finished item.
/// Returns the preview tiles of the design for client C.
/obj/item/furniture_project/proc/preview_tiles(client/C)
	var/list/tiles = list()
	if (!C)
		return tiles
	if (!furniture_project_body(design_shape))
		return tiles
	var/list/layers = furniture_design_layers(design_shape, design_finish, design_part_a, design_part_b)
	for (var/direction in list(SOUTH, NORTH, EAST, WEST))
		var/obj/screen/tailoring_preview/T = new()
		T.dir = direction
		T.screen_loc = "WEST+[2 * tiles.len + 1],NORTH-1"
		T.transform = matrix(2, 0, 0, 0, 2, 0)
		T.overlays += layers
		tiles += T
	C.screen += tiles
	return tiles

/obj/item/furniture_project/attack_self(mob/living/human/H)
	var/turf/origin = H?.loc
	var/datum/save_epoch = persistence_admission_identity
	if (working || !istype(H) || !crafting_node_allowed_or_warn(H, "basic_furniture") || !ready(H, origin, save_epoch))
		return
	working = TRUE
	design_menu(H, origin, save_epoch)
	working = FALSE

/// Shows H the furniture design menu at origin until they close it or the project is no longer valid.
/obj/item/furniture_project/proc/design_menu(mob/living/human/H, turf/origin, datum/save_epoch)
	while (ready(H, origin, save_epoch))
		var/client/viewer = H.client
		var/list/preview = preview_tiles(viewer)
		var/list/options = cut ? list("Assemble", "Close") : list("Frame", "Wood finish", "Cut parts", "Close")
		var/list/slots = furniture_upholstery_slots(design_shape)
		if (!cut && (design_part_a || design_part_b))
			options.Insert(3, "Remove upholstery")
		var/cover = "[slots[1]]: [furniture_upholstery_description(design_part_a)]"
		if (slots.len > 1)
			cover += "; [slots[2]]: [furniture_upholstery_description(design_part_b)]"
		var/list/rows = list()
		for (var/option in options)
			if (option == "Close")
				continue
			rows += list(design_menu_row(option))
		var/answer = pick_option(H, "[design_shape], [design_finish] finish. [cover]. [cut ? "Parts cut." : "Design not yet cut."]", "Furniture project", rows)
		if (viewer)
			viewer.screen -= preview
		for (var/obj/screen/T in preview)
			qdel(T)
		if (!ready(H, origin, save_epoch) || !(answer in options) || answer == "Close")
			return
		switch (answer)
			if ("Frame")
				var/list/frames = list()
				for (var/frame_shape in list("Chair", "Bed", "Stool"))
					var/atom/built = furniture_project_body(frame_shape)
					var/list/frame_slots = furniture_upholstery_slots(frame_shape)
					frames += list(picker_option(frame_shape, initial(built.desc), furniture_design_picture(frame_shape, design_finish, design_part_a, design_part_b), list("Takes upholstery on: [lowertext(english_list(frame_slots))]") + ((frame_shape == "Stool" && design_part_b) ? list("Hands back the [lowertext(slots[2])] covering") : list())))
				var/shape = pick_option(H, "Which frame do you want to make?", "Frame", frames, design_shape)
				if (ready(H, origin, save_epoch) && furniture_project_body(shape))
					if (shape == "Stool" && design_part_b)
						remove_project_upholstery(2, origin)
					design_shape = shape
			if ("Wood finish")
				var/list/finishes = list()
				for (var/finish_name in list("Natural", "Honey", "Dark"))
					finishes += list(picker_option(finish_name, null, furniture_design_picture(design_shape, finish_name, design_part_a, design_part_b), null, null, null, list(furniture_finish_color(finish_name))))
				var/finish = pick_option(H, "Choose a finish for the frame.", "Wood finish", finishes, design_finish)
				if (ready(H, origin, save_epoch) && furniture_finish_color(finish))
					design_finish = finish
			if ("Remove upholstery")
				var/part = pick_option(H, "Which part should be left bare? Its covering is handed back.", "Remove upholstery", furniture_slot_rows(design_shape, design_finish, design_part_a, design_part_b, "Already bare"))
				var/index = slots.Find(part)
				if (index && !cut && ready(H, origin, save_epoch))
					remove_project_upholstery(index, origin)
			if ("Cut parts")
				if (WWinput(H, "Cutting locks this design. Cut the parts?", "Cut parts", "Keep designing", list("Keep designing", "Cut parts")) == "Cut parts")
					cut_parts(H, origin, save_epoch)
			if ("Assemble")
				if (!site_clear(H, origin))
					to_chat(H, SPAN_WARNING("Stand on clear, solid ground to assemble the furniture."))
					return
				assemble(H, origin, save_epoch)
				return

/// Returns the design menu's picker row for one of its options.
/obj/item/furniture_project/proc/design_menu_row(option)
	var/picture = furniture_design_picture(design_shape, design_finish, design_part_a, design_part_b)
	switch (option)
		if ("Frame")
			return picker_option(option, "Choose a chair, bed or stool. Now a [lowertext(design_shape)].", picture)
		if ("Wood finish")
			return picker_option(option, "Choose the colour of the wood. Now [lowertext(design_finish)].", null, null, null, null, list(furniture_finish_color(design_finish)))
		if ("Remove upholstery")
			return picker_option(option, "Leave a part bare and get its covering back.")
		if ("Cut parts")
			return picker_option(option, "Cut the wood to this design. You are asked once more first, because cutting locks the design.", picture)
		if ("Assemble")
			return picker_option(option, "Put the cut parts together where you stand.", picture)
	return picker_option(option)

/// Waits delay for H to work on the furniture. Returns TRUE if they finished.
/obj/item/furniture_project/proc/wait_for_furniture(mob/living/human/H, delay)
	return do_after(H, delay, src)

/// Has H cut the parts of the project. Returns TRUE if they finished.
/obj/item/furniture_project/proc/cut_parts(mob/living/human/H, turf/origin, datum/save_epoch)
	if (cut || !ready(H, origin, save_epoch) || !design_allowed(H))
		return FALSE
	if (!wait_for_furniture(H, FURNITURE_PROJECT_CUT_TIME) || cut || !ready(H, origin, save_epoch) || !design_allowed(H))
		return FALSE
	cut = TRUE
	return TRUE

/// Has H assemble the cut parts into furniture at origin. Returns null if refused or interrupted.
/obj/item/furniture_project/proc/assemble(mob/living/human/H, turf/origin, datum/save_epoch)
	if (!cut || !ready(H, origin, save_epoch) || !design_allowed(H) || !site_clear(H, origin))
		return null
	if (!wait_for_furniture(H, FURNITURE_PROJECT_ASSEMBLE_TIME) || !ready(H, origin, save_epoch) || !design_allowed(H) || !site_clear(H, origin))
		return null
	var/result_type = furniture_project_body(design_shape)
	var/obj/F = new result_type(origin, "wood")
	if (QDELETED(F) || F.loc != origin)
		if (!QDELETED(F))
			qdel(F)
		return null
	if (design_shape == "Stool")
		var/obj/item/weapon/stool/wood/modular/S = F
		S.furniture_finish = design_finish
		S.furniture_upholstery_a = design_part_a
		S.update_icon()
	else
		var/obj/structure/bed/B = F
		B.furniture_finish = design_finish
		B.furniture_upholstery_a = design_part_a
		B.furniture_upholstery_b = design_part_b
		B.update_icon()
		B.note_persistence_bed_placement(H)
	H.remove_from_mob(src)
	qdel(src)
	return F

#undef FURNITURE_PROJECT_CUT_TIME
#undef FURNITURE_PROJECT_ASSEMBLE_TIME
