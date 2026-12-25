////////////////////////WHEELS AND TRACKS///////////////////

/obj/structure/vehicleparts/movement/sail
	name = "wood mast"
	icon = 'icons/obj/vehicles/vehicleparts64x64.dmi'
	icon_state = "sail0"
	base_icon = "sail1"
	movement_icon = "sail2"
	layer = 2.99
	// Its picture is 64 pixels across, drawn round the mast in its middle: set on the middle of its tile. On the screen, not the
	// map, so it stays there in a view turned with her, and the picture turns about its own tile when she swings round.
	pixel_w = -16
	pixel_z = -16
	broken = FALSE
	var/obj/item/sail/sails = null // carried
	ntype = "mast"
	var/sails_on = FALSE

// The saved sail comes back as saved contents; only a fresh mast gets one.
/obj/structure/vehicleparts/movement/sail/premade/on_runtime_spawn()
	..()
	sails = new/obj/item/sail(src)
	update_icon()

/obj/structure/vehicleparts/movement/sail/update_icon()
	if (sails)
		if (sails_on)
			icon_state = movement_icon
		else
			icon_state = base_icon
	else
		icon_state = "sail0"

/obj/structure/vehicleparts/movement/sail/MouseDrop(var/obj/structure/vehicleparts/frame/ship/VP)
	if (istype(VP, /obj/structure/vehicleparts/frame/ship) && VP.axis)
		dir = VP.axis.dir
		VP.axis.masts += src
		SET_LAZY(axis, VP.axis)
		SET_LAZY(connected, VP)
		SET_LAZY_ON(VP, mwheel, src)
		forceMove(VP)
		sun_mast_shadow_update() // naval/sea_shadows.dm
		playsound(loc, 'sound/effects/lever.ogg',80, TRUE)

/obj/structure/vehicleparts/movement/sail/attackby(var/obj/item/I, var/mob/living/human/H)
	if (is_tool(I, TOOL_WELDER))
		return
	if (istype(I, /obj/item/sail) && !sails)
		to_chat(H, SPAN_NOTICE("You begin adding \the [I] to \the [src]."))
		if (do_after(H,25,src))
			if (QDELETED(src) || QDELETED(H) || QDELETED(I) || sails || !H.item_is_in_hands(I))
				return
			sails = I
			H.drop_from_inventory(I)
			I.forceMove(src)
			to_chat(H, SPAN_NOTICE("You add \the [I] to \the [src]."))
			update_icon()
		return
	if (is_tool(I, TOOL_HAMMER) && sails)
		var/obj/item/sail/removed_sail = sails
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(H, SPAN_NOTICE("You begin taking down \the [removed_sail]."))
		if (!do_after(H, 25, src) || QDELETED(src) || QDELETED(removed_sail) || sails != removed_sail || removed_sail.loc != src)
			return
		sails = null
		H.put_in_hands(removed_sail)
		to_chat(H, SPAN_NOTICE("You take \the [removed_sail] off of \the [src]."))
		update_icon()
	else
		..()


/obj/structure/vehicleparts/movement/sail/ex_act(severity)
	switch(severity)
		if (1.0)
			if (prob(40))
				Destroy()
				return
		if (2.0)
			if (prob(10))
				Destroy()
				return
		if (3.0)
			if (!broken && prob(80))
				broken = TRUE
				visible_message("<span class='danger'>\The [name] breaks down!</span>")
			return

/obj/structure/vehicleparts/movement/sail/Destroy()
	sails = null
	sun_mast_shadow_clear() // naval/sea_shadows.dm
	LAZYREMOVE(sun_mast_casters, src)
	visible_message("<span class='danger'>\The [name] gets destroyed!</span>")
	..()
