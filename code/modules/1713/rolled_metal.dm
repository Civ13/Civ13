// Rolled metal: beams, sheets and steel pipes out of the rolling mill
// (rolling_mill.dm), and what only they or a lot of bar metal makes.
//
// Beams and sheets are building materials with their own recipes, like
// particle board. Each of those things can also be made by hand from bars; the
// rolled piece saves about a third of the metal. rolled_units on the material
// says how much bar metal one piece holds, so what is taken apart never gives
// back more than it cost (dismantle_refund.dm).

/material
	/// Units of iron or steel rolled into one piece, or 0 for a material that is not rolled.
	var/rolled_units = 0

/material/metal_beam
	name = "metal_beam"
	display_name = "metal beam"
	use_name = "metal"
	icon_colour = "#7C828C"
	hardness = 35
	weight = 24
	sheet_singular_name = "beam"
	sheet_plural_name = "beams"
	stack_type = /obj/item/stack/material/metal_beam
	integrity = 250
	hitsound = 'sound/weapons/smash.ogg'
	rolled_units = 4

/material/sheet_metal
	name = "sheet_metal"
	display_name = "sheet metal"
	use_name = "metal"
	icon_colour = "#9AA0A8"
	hardness = 35
	weight = 10
	sheet_singular_name = "sheet"
	sheet_plural_name = "sheets"
	stack_type = /obj/item/stack/material/sheet_metal
	integrity = 120
	hitsound = 'sound/weapons/smash.ogg'
	rolled_units = 0.5

/obj/item/stack/material/metal_beam
	name = "metal beam"
	icon = 'icons/obj/rolled_metal.dmi'
	icon_state = "metal_beam"
	default_type = "metal_beam"
	apply_colour = FALSE
	max_amount = 10
	value = 12
	w_class = ITEM_SIZE_LARGE
	flags = CONDUCT

/obj/item/stack/material/metal_beam/New()
	..()
	update_icon()

/obj/item/stack/material/metal_beam/update_icon()
	icon_state = "metal_beam[pile_suffix(amount, list(3, 7))]"

/obj/item/stack/material/metal_beam/update_strings()
	..()
	desc = "Rolled in one piece at a rolling mill. Use it in your hand to build pillars, bridges, cranes and iron stairs."

/obj/item/stack/material/sheet_metal
	name = "metal sheet"
	icon = 'icons/obj/rolled_metal.dmi'
	icon_state = "sheet_metal"
	default_type = "sheet_metal"
	apply_colour = FALSE
	value = 1.5
	flags = CONDUCT

/obj/item/stack/material/sheet_metal/New()
	..()
	update_icon()

/obj/item/stack/material/sheet_metal/update_icon()
	icon_state = "sheet_metal[pile_suffix(amount, list(13, 32))]"

/obj/item/stack/material/sheet_metal/update_strings()
	..()
	desc = "Thin metal from a rolling mill. Use it in your hand to make fences, roofing, lockers and air ducts."

// ---- steel pipes ---------------------------------------------------------

/obj/item/stack/pipe_lengths/steel
	name = "steel pipes"
	desc = "Lengths of rolled steel pipe. Click the ground beside you to lay one, or use them in your hand to lay one where you stand."
	icon = 'icons/obj/rolled_metal.dmi'
	icon_state = "steel_pipes"
	pipe_type = /obj/structure/fluid_pipe/rolled
	pipe_material = "steel"

// A rolled pipe costs a third of a steel bar, so it comes up as a pipe again
// and not as the whole bar that a hand-made one gives back.
/obj/structure/fluid_pipe/rolled
	dismantle_wood_fallback = FALSE

/obj/structure/fluid_pipe/rolled/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_HAMMER))
		return ..()
	playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
	to_chat(user, SPAN_NOTICE("You begin taking up \the [src]."))
	if (!do_after(user, 25, src) || QDELETED(src))
		return
	to_chat(user, SPAN_NOTICE("You take up \the [src]."))
	new /obj/item/stack/pipe_lengths/steel(get_turf(src))
	qdel(src)

// ---- pillar and roofing ----------------------------------------------------

/obj/structure/mine_support/stone/metal
	name = "metal pillar"
	desc = "A rolled beam stood on end between two plates. It holds up roofs, mine shafts and as many storeys as you can build."
	icon = 'icons/obj/rolled_metal.dmi'
	icon_state = "metal_pillar"
	health = 260

/obj/structure/mine_support/stone/metal/building_support_tier()
	return health > 0 && !gc_destroyed && !gcDestroyed ? BUILDING_TIER_STEEL : 0

/obj/structure/mine_support/stone/metal/structure_impact_material()
	return "metal"

/obj/item/weapon/roofbuilder/sheet_metal
	name = "sheet metal roofing"
	desc = "Use this to build roofs."
	icon = 'icons/obj/rolled_metal.dmi'
	icon_state = "sheet_roofing"
	flammable = FALSE
	target_type = /obj/roof/sheet_metal

/obj/roof/sheet_metal
	name = "sheet metal roof"
	desc = "A fireproof roof of folded metal sheets."
	icon_state = "roof"
	overlay_state = "roof"
	flammable = FALSE

/obj/roof/sheet_metal/New()
	..()
	roof_overlay.icon = 'icons/obj/rolled_metal.dmi'

/obj/roof/sheet_metal/structure_impact_material()
	return "metal"
