// Woven rugs and tapestries: a blank of cloth warp is woven at a loom in the
// painting editor, pixel for pixel at the size it shows, with the dyes the
// weaver knows (tailoring_dye_tiers in dressmaking.dm) instead of pigments.
// A finished rug is laid on the floor and counts as art and floor cover for
// a home; a finished tapestry hangs on a wall like a painting. Art by Fable
// (icons/obj/woven_<format>.dmi: blank, edge, item; woven_items.dmi holds
// the carried rolls cropped to 32x32 by tests/sprites/create_woven_items.py).

#define WOVEN_UNDYED "#e8dcbe"

/obj/item/canvas/woven
	name = "small rug warp"
	desc = "Cloth warp strung for a small rug. Hold it beside a loom and use it to weave the design with the dyes you know."
	icon = 'icons/obj/woven_items.dmi'
	icon_state = "rug_small"
	w_class = ITEM_SIZE_NORMAL
	format = "rug_small"
	format_weight = 0.25
	needs_easel = FALSE
	uses_pigments = FALSE
	base_colour = WOVEN_UNDYED
	canvas_w = 28
	canvas_h = 22
	art_w = 28
	art_h = 22
	art_left = 2
	art_top = 5
	value = 3
	var/woven_icon = 'icons/obj/woven_rug_small.dmi'
	var/rug = TRUE
	var/footprint_w = 1 // tiles covered when laid, from its tile east and north
	var/footprint_h = 1

/obj/item/canvas/woven/runner
	name = "runner warp"
	desc = "Cloth warp strung for a long runner rug, two tiles wide. Hold it beside a loom and use it to weave the design with the dyes you know."
	icon_state = "rug_runner"
	format = "rug_runner"
	format_weight = 0.5
	canvas_w = 52
	canvas_h = 24
	art_w = 52
	art_h = 24
	art_left = 6
	art_top = 4
	woven_icon = 'icons/obj/woven_rug_runner.dmi'
	footprint_w = 2

/obj/item/canvas/woven/large
	name = "large rug warp"
	desc = "Cloth warp strung for a large rug, two tiles by two. Hold it beside a loom and use it to weave the design with the dyes you know."
	icon_state = "rug_large"
	w_class = ITEM_SIZE_LARGE
	format = "rug_large"
	format_weight = 1
	canvas_w = 58
	canvas_h = 50
	art_w = 58
	art_h = 50
	art_left = 3
	art_top = 7
	woven_icon = 'icons/obj/woven_rug_large.dmi'
	footprint_w = 2
	footprint_h = 2
	value = 5

/obj/item/canvas/woven/tapestry
	name = "tapestry warp"
	desc = "Cloth warp strung for a wall tapestry. Hold it beside a loom and use it to weave the design with the dyes you know, then hang it on a wall."
	icon_state = "tapestry"
	format = "tapestry"
	canvas_w = 22
	canvas_h = 19
	art_w = 22
	art_h = 19
	art_left = 5
	art_top = 7
	woven_icon = 'icons/obj/woven_tapestry.dmi'
	rug = FALSE

/obj/item/canvas/woven/tapestry/wide
	name = "wide tapestry warp"
	desc = "Cloth warp strung for a wide wall tapestry, two tiles across. Hold it beside a loom and use it to weave the design with the dyes you know, then hang it on a wall to your north."
	icon_state = "tapestry_wide"
	format = "tapestry_wide"
	format_weight = 0.5
	canvas_w = 52
	canvas_h = 19
	art_w = 52
	art_h = 19
	art_left = 6
	art_top = 7
	woven_icon = 'icons/obj/woven_tapestry_wide.dmi'
	wide_hang = TRUE

// Carried, it is a roll or a folded cloth; the design shows once laid or hung.
/obj/item/canvas/woven/update_icon()
	overlays.Cut()

/obj/item/canvas/woven/framed_overlays()
	var/list/out = list()
	var/icon/I = small ? painting_build_icon(small, art_w, art_h, art_left, art_top, woven_icon, "blank") : null
	if (I)
		out += image(I)
	out += image(woven_icon, "edge")
	return out

// The dyes this weaver knows; with textile mills, every named dye.
/obj/item/canvas/woven/extra_colours(mob/user)
	var/list/out = list()
	var/list/dyes = ishuman(user) ? tailoring_known_dyes(user) : list()
	if (isnull(dyes))
		for (var/node in tailoring_dye_tiers)
			for (var/name in tailoring_dye_tiers[node])
				out |= painting_hex(tailoring_dye_tiers[node][name])
		return out
	for (var/name in dyes)
		out |= painting_hex(dyes[name])
	return out

/obj/item/canvas/woven/painting_name_text()
	return title ? "\"[title]\"" : "an untitled [rug ? "rug" : "tapestry"]"

/// Returns the loom next to user on user's own storey, or null.
/proc/woven_loom_beside(mob/user)
	for (var/obj/structure/loom/LM in range(1, user))
		if (!storey_out_of_reach(user, LM))
			return LM
	return null

/obj/item/canvas/woven/attack_self(mob/user)
	if (finished)
		painting_show_full(user, src)
		return
	if (!woven_loom_beside(user))
		to_chat(user, SPAN_NOTICE("Stand beside a loom to weave \the [src]."))
		return
	painting_open_editor(user, src)

/obj/item/canvas/woven/afterattack(atom/target, mob/user, proximity_flag, params)
	if (!proximity_flag || !finished)
		return
	if (rug)
		if (!painting_is_wall(target, user))
			woven_lay_rug(user, src, get_turf(target))
		return
	if (painting_is_wall(target, user))
		painting_hang(user, src, target)

/// Lays the woven canvas C as a rug on T for user. Returns TRUE when placed.
/proc/woven_lay_rug(mob/user, obj/item/canvas/woven/C, turf/T)
	var/mob/living/holder = user
	if (!istype(holder) || QDELETED(C) || !T || !within_reach(holder, T) || C.loc != holder || !holder.item_is_in_hands(C))
		return FALSE
	for (var/dx = 0, dx < C.footprint_w, dx++)
		for (var/dy = 0, dy < C.footprint_h, dy++)
			var/turf/spot = locate(T.x + dx, T.y + dy, T.z)
			if (!spot || painting_is_wall_turf(spot, storey_of(user)))
				to_chat(user, SPAN_WARNING("There is not enough clear floor for the whole rug."))
				return FALSE
			if (woven_rug_covers(spot, user) || (storey_locate(/obj/structure/woven_rug, spot, user)))
				to_chat(user, SPAN_WARNING("A rug already lies there."))
				return FALSE
	var/obj/structure/woven_rug/R = new(T)
	if (!holder.transfer_held_item_to(C, R))
		qdel(R)
		return FALSE
	R.update_icon()
	R.storey_fitting_from_builder(user)
	user.visible_message(SPAN_NOTICE("[user] lays [C.painting_name_text()] on the floor."), SPAN_NOTICE("You lay [C.painting_name_text()] on the floor."))
	// A trapdoor under it is hidden now (trapdoor_covers.dm).
	trapdoor_cover_refresh_near(T)
	return TRUE

/////////////////////////////// A laid rug ///////////////////////////////

/obj/structure/woven_rug
	name = "rug"
	desc = "A woven rug laid on the floor."
	icon = 'icons/obj/woven_rug_small.dmi'
	icon_state = "blank"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.05 // over the floor, under furniture and what lies on it
	flammable = TRUE
	not_movable = TRUE

/obj/structure/woven_rug/persistence_runtime_var(key)
	return key == "overlays" || ..()

/// Returns the woven canvas held in this rug, or null if there is none.
/obj/structure/woven_rug/proc/held_canvas()
	return locate(/obj/item/canvas/woven) in contents

/obj/structure/woven_rug/after_load()
	..()
	update_icon()
	trapdoor_cover_refresh_near(get_turf(src))

/obj/structure/woven_rug/update_icon()
	overlays.Cut()
	var/obj/item/canvas/woven/C = held_canvas()
	if (!C)
		return
	icon = C.woven_icon
	name = C.title ? "\"[C.title]\"" : "rug"
	overlays += C.framed_overlays()

/obj/structure/woven_rug/examine(mob/user)
	..()
	var/obj/item/canvas/C = held_canvas()
	if (C)
		to_chat(user, "\"[C.title ? html_encode(C.title) : "Untitled"]\"[C.author_name ? ", woven by [html_encode(C.author_name)]" : ""].")
		painting_show_full(user, C)

/obj/structure/woven_rug/verb/roll_up_rug()
	set name = "Roll Up Rug"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !Adjacent(H))
		return
	var/obj/item/canvas/C = held_canvas()
	if (!do_after(H, 20, src))
		return
	if (QDELETED(src) || !C || C.loc != src)
		return
	H.visible_message(SPAN_NOTICE("[H] rolls up \the [src]."), SPAN_NOTICE("You roll up \the [src]."))
	H.put_in_hands(C)
	qdel(src)

/obj/structure/woven_rug/ex_act(severity)
	qdel(src)

/obj/structure/woven_rug/Destroy()
	var/turf/T = get_turf(src)
	for (var/obj/item/canvas/C in contents)
		C.forceMove(T)
	trapdoor_cover_refresh_near(T, src)
	return ..()

// Whether a laid rug covers T (a wide rug reaches east, a large one north too).
/// Returns TRUE when a woven rug covers the tile T, on the storey of who, or on any storey without who.
/proc/woven_rug_covers(turf/T, atom/who = null)
	if (!T)
		return FALSE
	for (var/dx = 0, dx <= 1, dx++)
		for (var/dy = 0, dy <= 1, dy++)
			var/turf/from = locate(T.x - dx, T.y - dy, T.z)
			if (!from)
				continue
			for (var/obj/structure/woven_rug/R in (who ? storey_contents(from, who) : from))
				var/obj/item/canvas/woven/C = R.held_canvas()
				if (C && dx < C.footprint_w && dy < C.footprint_h)
					return TRUE
	return FALSE

#undef WOVEN_UNDYED
