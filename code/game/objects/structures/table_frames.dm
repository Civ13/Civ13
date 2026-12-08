/* Table Frames
 * Contains:
 *		Frames
 *		Wooden Frames
 */


/*
 * Normal Frames
 */

/obj/structure/table_frame
	name = "table frame"
	desc = "Four metal legs with four framing rods for a table. You could easily pass through this."
	icon = 'icons/obj/structures.dmi'
	icon_state = "table_frame"
	density = FALSE
	anchored = FALSE
	layer = 2.8
	var/framestack = /obj/item/stack/rods
	var/framestackamount = 2
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
/obj/structure/table_frame/attackby(obj/item/I, mob/user, params)
	if (istype(I, /obj/item/weapon/wrench))
		to_chat(user, "<span class='notice'>You start disassembling [src]...</span>")
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		if (do_after(user, 30, target = src))
			playsound(loc, 'sound/items/Deconstruct.ogg', 50, TRUE)
			for (var/i = TRUE, i <= framestackamount, i++)
				drop_table_component(framestack)
			qdel(src)
			return
	if (istype(I, /obj/item/stack/material/iron))
		var/obj/item/stack/material/iron/M = I
		if (M.amount < 1)
			to_chat(user, "<span class='warning'>You need one metal sheet to do this!</span>")
			return
		to_chat(user, "<span class='notice'>You start adding [M] to [src]...</span>")
		if (do_after(user, 20, target = src) && !QDELETED(src) && !QDELETED(M) && M.use(1))
			new /obj/structure/table(loc, null, storey_fitting)
			qdel(src)
		return
	if (istype(I, /obj/item/stack/material/glass))
		var/obj/item/stack/material/glass/G = I
		if (G.amount < 1)
			to_chat(user, "<span class='warning'>You need one glass sheet to do this!</span>")
			return
		to_chat(user, "<span class='notice'>You start adding [G] to [src]...</span>")
		if (do_after(user, 20, target = src) && !QDELETED(src) && !QDELETED(G) && G.use(1))
			new /obj/structure/table/glass(loc, null, storey_fitting)
			qdel(src)
		return

/*
 * Wooden Frames
 */

/obj/structure/table_frame/wood
	name = "wooden table frame"
	desc = "Four wooden legs with four framing wooden rods for a wooden table. You could easily pass through this."
	icon_state = "wood_frame"
	framestack = /obj/item/stack/material/wood
	framestackamount = 2

/obj/structure/table_frame/wood/attackby(obj/item/I, mob/user, params)
	if (istype(I, /obj/item/weapon/wrench))
		..()
	if (istype(I, /obj/item/stack/material/wood))
		var/obj/item/stack/material/wood/W = I
		if (W.amount < 1)
			to_chat(user, "<span class='warning'>You need one wood sheet to do this!</span>")
			return
		to_chat(user, "<span class='notice'>You start adding [W] to [src]...</span>")
		if (do_after(user, 20, target = src) && !QDELETED(src) && !QDELETED(W) && W.use(1))
			new /obj/structure/table/wood(loc, null, storey_fitting)
			qdel(src)
		return


// Recovered table and frame parts stay on the storey where the work was done.
/obj/structure/proc/drop_table_component(part_type)
	if (ispath(part_type, /obj/structure/table_frame))
		var/obj/structure/table_frame/recovered = new part_type(loc)
		if (storey_fitting)
			recovered.storey_fitting_put(storey_fitting)
	else
		var/obj/item/recovered = new part_type(get_turf(src))
		if (storey_fitting)
			recovered.loft_item_put_up(storey_fitting)
