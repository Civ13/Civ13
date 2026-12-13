// Era wall upgrades, layers 1 and 2: linings and plaster (docs/wall-layers.md).
//
// Linings (building_insulation.dm) take two of a stack on a built wall, not on
// harm intent. This file adds the later ones: reed and leaf matting, furs,
// mineral wool (Modern Construction) and foam board (Synthetic Fabrics).
// Mineral wool and foam only hold their full value once plastered over.
//
// Plaster goes over the lining, also not on harm intent:
// - clay daub: 2 clay lumps, no research.
// - lime plaster: 1 quicklime, Stone Masonry.
// - wallboard: 1 particle board, Modern Construction.
// Plaster seals a little more warmth in, closes the gaps of an unchinked log
// wall, and lime plaster protects cob and adobe from weathering like a coat of
// limewash does. A crowbar (not on harm intent) strips plaster, and the paint
// over it, so the lining under it can be changed. A plastered wall shows its
// plaster tone when it has no coat of paint.

/obj/covers/var/wall_plaster = null

/// Returns the plaster kind (daub, lime or wallboard) item W lays, or null.
/proc/wall_plaster_kind(obj/item/W)
	if (istype(W, /obj/item/stack/material/clay))
		return "daub"
	if (istype(W, /obj/item/stack/ore/quicklime))
		return "lime"
	if (istype(W, /obj/item/stack/material/particle_board))
		return "wallboard"
	return null

/// Returns how many of the stack a plaster kind takes.
/proc/wall_plaster_cost(kind)
	return kind == "daub" ? 2 : 1

/// Returns the research node a plaster kind needs, or null.
/proc/wall_plaster_node(kind)
	switch (kind)
		if ("lime")
			return "stone_masonry"
		if ("wallboard")
			return "modern_construction"
	return null

/// Returns the insulation a plaster kind adds to a wall.
/proc/wall_plaster_bonus(kind)
	switch (kind)
		if ("daub")
			return 0.05
		if ("lime", "wallboard")
			return 0.1
	return 0

/// Returns the colour a plastered wall shows with no paint on it.
/proc/wall_plaster_color(kind)
	switch (kind)
		if ("daub")
			return "#a8825a"
		if ("lime")
			return "#e8e2d4"
		if ("wallboard")
			return "#d9d4c8"
	return null

/// Returns the words for a plaster kind on examine.
/proc/wall_plaster_name(kind)
	switch (kind)
		if ("daub")
			return "daubed with clay"
		if ("lime")
			return "lime plastered"
		if ("wallboard")
			return "boarded with wallboard"
	return null

/// Returns the research node a lining kind needs, or null.
/proc/wall_lining_node(kind)
	switch (kind)
		if ("mineral wool")
			return "modern_construction"
		if ("foam board")
			return "synthetics"
	return null

/// Whether a lining kind only holds its full value under plaster.
/proc/wall_lining_needs_cover(kind)
	return kind == "mineral wool" || kind == "foam board"

/// Returns the lining and plaster insulation this wall adds on top of its material.
/obj/covers/proc/wall_layer_bonus()
	var/lining = building_lining_bonus(insulation_lining)
	if (wall_lining_needs_cover(insulation_lining) && !wall_plaster)
		lining /= 2
	return lining + wall_plaster_bonus(wall_plaster)

/// Plasters this wall with the stack S for user.
/obj/covers/proc/wall_lay_plaster(obj/item/stack/S, mob/living/user)
	var/kind = wall_plaster_kind(S)
	if (!kind)
		return
	if (wall_plaster)
		to_chat(user, SPAN_WARNING("\The [src] is already [wall_plaster_name(wall_plaster)]."))
		return
	if (wall_surface)
		to_chat(user, SPAN_WARNING("Strip \the [src] with a crowbar before you plaster it."))
		return
	var/node = wall_plaster_node(kind)
	if (node && !research_node_known(user, node))
		to_chat(user, SPAN_WARNING("You don't know how to plaster a wall with that."))
		return
	var/cost = wall_plaster_cost(kind)
	if (S.amount < cost)
		to_chat(user, SPAN_WARNING("You need [cost] of \the [S] to plaster \the [src]."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts plastering \the [src]."), SPAN_NOTICE("You start plastering \the [src]."))
	if (!do_after(user, 50, src) || QDELETED(src) || QDELETED(S) || wall_plaster || S.amount < cost)
		return
	S.use(cost)
	wall_plaster = kind
	update_icon()
	to_chat(user, SPAN_NOTICE("\The [src] is now [wall_plaster_name(kind)]."))

/// Strips this wall's plaster and the paint over it for user.
/obj/covers/proc/wall_strip_plaster(mob/living/user)
	if (!wall_plaster)
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] starts prising the plaster off \the [src]."), SPAN_NOTICE("You start stripping the plaster off \the [src]."))
	if (!do_after(user, 40, src) || QDELETED(src) || !wall_plaster)
		return TRUE
	wall_plaster = null
	finish_color = null
	finish_kind = null
	update_icon()
	to_chat(user, SPAN_NOTICE("You strip \the [src] back to its lining."))
	return TRUE

/// Handles a plaster stack or a crowbar used on a built wall. TRUE when it took the action.
/obj/covers/proc/wall_layer_attackby(obj/item/W, mob/living/user)
	if (user.a_intent == I_HARM)
		return FALSE
	if (wall_plaster_kind(W))
		wall_lay_plaster(W, user)
		return TRUE
	// Paper and tiles over the plaster (wallpaper.dm).
	if (istype(W, /obj/item/wallpaper_roll))
		wall_hang_paper(W, user)
		return TRUE
	if (istype(W, /obj/item/stack/material/terracotta))
		wall_set_tiles(W, user)
		return TRUE
	if (is_tool(W, TOOL_CROWBAR) && wall_surface)
		return wall_strip_surface(user)
	if (is_tool(W, TOOL_CROWBAR) && wall_plaster)
		return wall_strip_plaster(user)
	return FALSE

/// The examine line for this wall's plaster, or null.
/obj/covers/proc/wall_layer_examine()
	if (!wall_plaster)
		if (wall_lining_needs_cover(insulation_lining))
			return "The bare [insulation_lining] would hold more warmth plastered over."
		return null
	return "It is [wall_plaster_name(wall_plaster)]."
