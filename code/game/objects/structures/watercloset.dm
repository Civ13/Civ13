//todo: toothbrushes

/obj/structure/toilet
	name = "toilet"
	desc = "A porcelain throne."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "toilet00"
	density = FALSE
	anchored = TRUE
	var/open = FALSE			//if the lid is up
	var/cistern = FALSE			//if the cistern bit is open
	var/w_items = FALSE			//the combined w_class of all the items in the cistern
	var/tmp/mob/living/swirlie = null	//the mob being given a swirlie
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/toilet/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(10))
				qdel(src)
				return
		if (3.0)
			return

/obj/structure/toilet/New()
	..()
	wall_mount_verb_check() // wall_mount.dm
	update_icon()

// The lid roll is first-spawn only, so a load keeps the saved lid.
/obj/structure/toilet/on_runtime_spawn()
	..()
	open = round(rand(0, TRUE))
	update_icon()

/obj/structure/toilet/attack_hand(mob/living/user as mob)
	if (swirlie)
		user.visible_message("<span class='danger'>[user] slams the toilet seat onto [swirlie.name]'s head!</span>", "<span class='notice'>You slam the toilet seat onto [swirlie.name]'s head!</span>", "You hear reverberating porcelain.")
		swirlie.adjustBruteLoss(8)
		return
	if (cistern && !open)
		retrieve_cistern_item(user)
		return
	open = !open
	update_icon()

/// Lets user take a random item out of the toilet cistern.
/obj/structure/toilet/proc/retrieve_cistern_item(mob/living/user)
	if (!contents.len)
		to_chat(user, SPAN_NOTICE("The cistern is empty."))
		return
	var/obj/item/I = pick(contents)
	if (ishuman(user))
		user.put_in_hands(I)
	else
		I.loc = get_turf(src)
	to_chat(user, SPAN_NOTICE("You find \a [I] in \the [src]'s cistern."))
	w_items -= I.w_class
	return

/obj/structure/toilet/update_icon()
	icon_state = "toilet[open][cistern]"

// Plumbed fixtures carry waste away; pits and outhouses keep it in the ground.
/// Returns TRUE when the toilet is plumbed.
/obj/structure/toilet/proc/is_plumbed()
	return TRUE

/obj/structure/toilet/pit_latrine/is_plumbed()
	return FALSE

/obj/structure/toilet/pit_latrine/floorgrate/is_plumbed()
	return TRUE

/obj/structure/toilet/outhouse/is_plumbed()
	return FALSE

/obj/structure/toilet/attackby(obj/item/I as obj, mob/living/user as mob)
	if (latrine_waste_tool(I, user))
		return TRUE
	// Water poured into the cistern of a toilet on the mains (mains_fixtures.dm).
	if (on_mains() && station_water_pour(I, user))
		return TRUE
	if (is_tool(I, TOOL_HAMMER) && !istype(src, /obj/structure/toilet/pit_latrine))
		user.visible_message("<span class='warning'>[user] starts to deconstruct \the [src].</span>", "<span class='warning'>You start to deconstruct \the [src].</span>", "<span class='warning'>You hear the sound of some ratchetting nearby.</span>")
		playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
		if (!do_after(user, 50, src) || QDELETED(src))
			return
		var/turf/site = get_turf(src)
		if (!site)
			return
		if (locate(/mob) in contents)
			to_chat(user, SPAN_NOTICE("Someone is still inside. Let them out first."))
			return
		// Cistern contents are ordinary stored items, not part of the fixture.
		for (var/obj/item/stored in contents.Copy())
			if (QDELETED(stored) || stored.loc != src)
				continue
			var/size = stored.w_class
			if (!stored.forceMove(site) && stored.loc == src)
				to_chat(user, SPAN_NOTICE("Empty the cistern before dismantling the fixture."))
				return
			w_items = max(0, w_items - size)
		user.visible_message("<span class='warning'>[user] deconstructs \the [src].</span>", "<span class='warning'>You deconstruct \the [src].</span>", "<span class='warning'>You hear the sound of some ratchetting nearby.</span>")
		qdel(src)
		return
	if (is_tool(I, TOOL_KNIFE))
		var/is_outhouse = istype(src, /obj/structure/toilet/outhouse)
		if (is_outhouse && !open)
			return
		var/was_open = cistern
		to_chat(user, SPAN_NOTICE("You start to [was_open ? "replace the lid on the cistern" : "lift the lid off the cistern"]."))
		playsound(loc, 'sound/effects/stonedoor_openclose.ogg', 50, TRUE)
		if (!do_after(user, 30, src) || QDELETED(src) || cistern != was_open || (is_outhouse && !open))
			return
		user.visible_message("<span class='notice'>[user] [was_open ? "replaces the lid on the cistern" : "lifts the lid off the cistern"]!</span>", "<span class='notice'>You [was_open ? "replace the lid on the cistern" : "lift the lid off the cistern"]!</span>", "You hear a grinding noise.")
		cistern = !was_open
		if (!istype(src, /obj/structure/toilet/pit_latrine) && !is_outhouse)
			update_icon()
		return
	if (istype(src, /obj/structure/toilet/pit_latrine))
		var/obj/structure/toilet/pit_latrine/PT = src
		if (PT.soil_fill_latrine(I, user))
			return TRUE
	if (istype(I, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/G = I
		if (isliving(G.affecting))
			var/mob/living/GM = G.affecting
			if (G.state>1)
				if (GM.loc != get_turf(src))
					to_chat(user, SPAN_NOTICE("[GM.name] needs to be on the toilet."))
					return
				if (open && !swirlie)
					user.visible_message("<span class='danger'>[user] starts to give [GM.name] a swirlie!</span>", "<span class='notice'>You start to give [GM.name] a swirlie!</span>")
					SET_WEAK(swirlie, GM)
					if (do_after(user, 30, src))
						user.visible_message("<span class='danger'>[user] gives [GM.name] a swirlie!</span>", "<span class='notice'>You give [GM.name] a swirlie!</span>", "You hear a toilet flushing.")
						GM.adjustOxyLoss(5)
					SET_WEAK(swirlie, null)
				else
					user.visible_message("<span class='danger'>[user] slams [GM.name] into \the [src]!</span>", "<span class='notice'>You slam [GM.name] into the [src]!</span>")
					GM.adjustBruteLoss(8)
			else
				to_chat(user, SPAN_NOTICE("You need a tighter grip."))
	if (cistern)
		if (I.w_class > 3)
			to_chat(user, SPAN_NOTICE("\The [I] does not fit."))
			return
		if (w_items + I.w_class > 5)
			to_chat(user, SPAN_NOTICE("The cistern is full."))
			return
		if (!user.transfer_held_item_to(I, src))
			return
		w_items += I.w_class
		to_chat(user, "You carefully place \the [I] into the cistern.")
		return

/obj/structure/toilet/AltClick(var/mob/living/user)
	if (!open)
		return
	var/H = user.get_active_hand()
	if (istype(H,/obj/item/weapon/reagent_containers/glass) || istype(H,/obj/item/weapon/reagent_containers/food/drinks))
		var/obj/item/weapon/reagent_containers/O = user.get_active_hand()
		if (O.reagents && O.reagents.total_volume)
			O.reagents.clear_reagents()
			to_chat(user, "<span class='notice'>You empty the [O] into the [src].</span>")

/obj/structure/toilet/pit_latrine
	name = "pit latrine"
	desc = "A simple pit latrine, a hole dug in the ground to collect waste."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "pit_latrine3"
	open = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/filled = 0

/obj/structure/toilet/pit_latrine/New()
	open = TRUE
	wall_mount_verb_check() // wall_mount.dm (this New skips the toilet's)

/obj/structure/toilet/pit_latrine/attack_hand(mob/living/user as mob)
	if (cistern)
		retrieve_cistern_item(user)
		return
	return

/obj/structure/toilet/pit_latrine/floorgrate
	name = "floor drain"
	desc = "A simple hole covered in a light grating, allows waste to be removed easily."
	icon = 'icons/turf/flooring/decals.dmi'
	icon_state = "techfloor_hole_left"
	layer = 2.1
/obj/structure/toilet/pit_latrine/floorgrate/New()
	open = TRUE

/obj/structure/toilet/outhouse
	name = "outhouse"
	desc = "An outhouse, more privacy than a pit latrine!"
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "outhouse_closed"
	density = TRUE
	var/icon_state_closed = "outhouse_closed"
	var/icon_state_open = "outhouse_open"
	open = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/storage_capacity = 1 * MOB_MEDIUM // One person size.
	var/stored_units = FALSE
	var/store_mobs = TRUE
	var/added_units = 0

/obj/structure/toilet/outhouse/New()
	open = FALSE
	wall_mount_verb_check() // wall_mount.dm (this New skips the toilet's)

/obj/structure/toilet/outhouse/attack_hand(mob/living/user as mob)
	if(!cistern)
		if(open == FALSE)
			open = TRUE
			density = FALSE
			icon_state = icon_state_open
			dump_contents()
		else
			open = FALSE
			density = TRUE
			icon_state = icon_state_closed
			stored_units = 0
			for (var/mob/living/M in src)
				stored_units += M.mob_size
			stored_units += store_mobs(stored_units)
	if (cistern && open)
		retrieve_cistern_item(user)
		return

/obj/structure/toilet/outhouse/AltClick(var/mob/living/user)
	return

/// Moves mobs on the outhouse tile inside, up to its capacity, given stored_units already inside.
/obj/structure/toilet/outhouse/proc/store_mobs(var/stored_units)
	var/added_units = FALSE
	for (var/mob/living/M in storey_contents(loc, src))
		if (M.buckled || M.pinned.len)
			continue
		if (stored_units + added_units + M.mob_size > storage_capacity)
			break
		if (M.client)
			M.client.perspective = EYE_PERSPECTIVE
			M.client.eye = src
			M.crap_inside = TRUE
		M.forceMove(src)
		added_units += M.mob_size
	return added_units

/// Moves everything stored in the outhouse back onto its tile.
/obj/structure/toilet/outhouse/proc/dump_contents()
	//Cham Projector Exception
	for (var/mob/M in src)
		M.forceMove(loc)
		if (M.client)
			M.client.eye = M.client.mob
			M.client.perspective = MOB_PERSPECTIVE
			M.crap_inside = FALSE
	stored_units = 0

/obj/structure/toilet/outhouse/male
	name = "outhouse"
	desc = "An outhouse, designated for males."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "outhouse_male_closed"
	icon_state_closed = "outhouse_male_closed"
	icon_state_open = "outhouse_male_open"
	open = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/toilet/outhouse/female
	name = "outhouse"
	desc = "An outhouse, designated for females."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "outhouse_female_closed"
	icon_state_closed = "outhouse_female_closed"
	icon_state_open = "outhouse_female_open"
	open = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/urinal
	name = "urinal"
	desc = "Satinary plumbing fixture designed for urination only. Or not."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "urinal"
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/urinal/attackby(obj/item/I, mob/user)
	if (on_mains() && station_water_pour(I, user))
		return TRUE
	if(istype(I, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/G = I
		if(isliving(G.affecting))
			var/mob/living/GM = G.affecting
			if(GM.loc != get_turf(src))
				to_chat(user, SPAN_WARNING("[GM.name] needs to be near \the [src]."))
				return
			user.visible_message("[user] slams [GM.name] into \the [src]!", "You slam [GM.name] into \the [src]!", "You hear the sound of a loud impact nearby.")
			GM.adjustBruteLoss(8)
	. = ..()

/obj/structure/shower
	name = "shower"
	desc = "A basic, hot-and-cold shower system."
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "shower"
	density = FALSE
	anchored = TRUE
//	use_power = FALSE
	var/on = FALSE
	var/obj/effect/mist/mymist = null
	var/tmp/mist_timer
	var/ismist = FALSE				//needs a var so we can make it linger~
	var/watertemp = "normal"	//freezing, normal, or boiling
	var/tmp/is_washing = FALSE
	var/cleanliness = 250
	var/list/temperature_settings = list("normal" = 310, "boiling" = T0C+100, "freezing" = T0C)
	not_movable = TRUE
	not_disassemblable = FALSE

/obj/structure/shower/New()
	..()
	wall_mount_verb_check() // wall_mount.dm
	create_reagents(50)
	shower_wake()

/// Puts a running shower back on the object loop; an idle one stays off it.
/obj/structure/shower/proc/shower_wake()
	if (on && !QDELETED(src))
		processing_objects |= src

// Only a running shower (or a filled tub) has anything to do each tick.
/obj/structure/shower/process_interval(configured_seconds)
	if (!on)
		return PROCESS_KILL
	return ..()

// The mist and its timers died with the old world; rebuild water and mist from on.
/obj/structure/shower/after_load()
	..()
	if (mymist)
		qdel(mymist)
	mymist = null
	ismist = FALSE
	update_icon()

/obj/structure/shower/Destroy()
	cancel_bathing_mist_timer()
	clear_bathing_mist()
	return ..()

/obj/structure/shower/Del()
	processing_objects -= src
	..()

/obj/structure/shower/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(10))
				qdel(src)
				return
		if (3.0)
			return
/obj/structure/shower/coldshower
	watertemp = "freezing"
//ROBERTS BATHTUBS

//BATHTUB FRAMEWORK V1//
/obj/structure/shower/bathtub
	name = "wooden bathtub"
	desc = "A crude wooden bathtub. It stinks."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "w_bathtub"
	can_buckle = TRUE
	buckle_dir = WEST
	buckle_lying = TRUE
	cleanliness = 80

/obj/structure/shower/bathtub/update_icon()
	overlays.Cut()
	shower_wake() // every change to on redraws the tub
	if (on)
		add_water_overlays()
	refresh_bathing_mist(/obj/effect/mist/bathtub)

/// Adds the water overlays to the bathtub.
/obj/structure/shower/bathtub/proc/add_water_overlays()
	// The water drawn over a bather must not take clicks meant for them.
	var/image/top = image('icons/obj/bathtub.dmi', src, "full_bathtub_overlay_2_2", MOB_LAYER + 1, dir)
	top.mouse_opacity = 0
	overlays += top
	overlays += image('icons/obj/bathtub.dmi', src, "full_bathtub_overlay_2", MOB_LAYER - 1, dir)

/obj/structure/shower/bathtub/wooden
	name = "wooden bathtub"
	desc = "A crude wooden bathtub. It stinks."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "w_bathtub"
	cleanliness = 130

				//STONE AGE WOODEN BATHTUB//

			// EARLY COPPER AGE
/obj/structure/shower/bathtub/stone
	name = "stone bathtub"
	desc = "A rudimentary stone bathtub, covered in moss."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "s_bathtub"
	cleanliness = 160
			// EARLY COPPER AGE
			// LATE COPPER AGE
/obj/structure/shower/bathtub/copper
	name = "copper bathtub"
	desc = "An acceptable copper bathtub. It's a little flimsy."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "c_bathtub"
	cleanliness = 190
			// LATE COPPER AGE
			// LATE BRONZE  AGE
/obj/structure/shower/bathtub/bronze
	name = "bronze bathtub"
	desc = "A fine bronze bathtub. It's comfortable."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "b_bathtub"
	cleanliness = 220
			// LATE BRONZE AGE


			//BIG BATHTUB FRAMEWORK 1
/obj/structure/shower/bathtub/big
	name = "wooden public bathtub"
	desc = "A crude wooden bathtub."
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "w_bathtub_b"
	cleanliness = 80
	can_buckle = FALSE // four bathers stand in it, one to a tile (bathtubs.dm)

/obj/structure/shower/bathtub/big/add_water_overlays()
	var/image/top = image('icons/obj/bathtub_big.dmi', src, "full_bathtub_overlay_2_2_b", MOB_LAYER + 1, dir)
	top.mouse_opacity = 0
	overlays += top

			//BIG BATHTUB FRAMEWORK 1
			// LATE DARK AGE
/obj/structure/shower/bathtub/big/wooden
	name = "wooden public bathtub"
	desc = "A crude wooden bathtub. It's huge and stinky and it has green mold all over it"
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "w_bathtub_b"
	cleanliness = 130
			// LATE DARK  AGE
			// LATE MIDDLE AGE
/obj/structure/shower/bathtub/big/stone
	name = "stone public bathtub"
	desc = "A rudimentary stone bathtub, covered in moss."
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "s_bathtub_b"
	cleanliness = 160
			// LATE MIDDLE  AGE
			// LATE RENAISSANCE AGE
/obj/structure/shower/bathtub/big/copper
	name = "copper public bathtub"
	desc = "An acceptable copper bathtub. It's comfortable."
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "c_bathtub_b"
	cleanliness = 190
			// LATE RENAISSANCE  AGE
			// LATE IMPERIAL AGE
/obj/structure/shower/bathtub/big/bronze
	name = "bronze public bathtub"
	desc = "A fine bronze bathtub, comfortable and clean."
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "b_bathtub_b"
	cleanliness = 320
			// LATE IMPERIAL  AGE
			// LATE MODERN AGE
/obj/structure/shower/bathtub/steel
	name = "steel bathtub"
	desc = "A modern steel bathtub, comfortable, clean and cool."
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "st_bathtub"
	cleanliness = 250
			// LATE MODERN  AGE
			// LATE COLDWAR  AGE
/obj/structure/shower/bathtub/big/steel
	name = "steel public bathtub"
	desc = "A modern steel bathtub, comfortable, clean and cool."
	icon = 'icons/obj/bathtub_big.dmi'
	icon_state = "st_bathtub_b"
	cleanliness = 250
			// LATE COLDWAR  AGE

//ROBERTS BATHTUBS


//add heat controls? when sabotaged, you can freeze to death in it?

/obj/effect/mist
	name = "mist"
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "mist"
	layer = MOB_LAYER + 1
	anchored = TRUE
	mouse_opacity = FALSE

//ROBERT BATHTUB MYST

/obj/effect/mist/bathtub
	name = "mist"
	icon = 'icons/obj/bathtub.dmi'
	icon_state = "mist"
	layer = MOB_LAYER + 1
	anchored = TRUE
	mouse_opacity = FALSE

/obj/structure/shower/attack_hand(mob/M as mob)
	on = !on
	update_icon()
	if (on)
		if (M.loc == loc)
			wash(M)
			process_heat(M)
		for (var/atom/movable/G in storey_contents(loc, src))
			G.clean_blood()

/obj/structure/shower/attackby(obj/item/I as obj, mob/user as mob)
//	if (I.type == /obj/item/analyzer)
	//	to_chat(user, "<span class='notice'>The water temperature seems to be [watertemp].</span>")
	if (is_tool(I, TOOL_WRENCH))
		var/newtemp = WWinput(user, "What setting would you like to set the temperature valve to?", "Water Temperature Valve", WWinput_first_choice(temperature_settings), WWinput_list_or_null(temperature_settings))
		if (!(newtemp in temperature_settings))
			return
		user.visible_message("<span class='notice'>[user] begins to adjust the temperature valve with \the [I].</span>", "<span class='notice'>You begin to adjust the temperature valve with \the [I].</span>", "<span class='notice'>You hear the sound of a valve being adjusted nearby.</span>")
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		if (do_after(user, 50, src))
			if (watertemp != newtemp)
				watertemp = newtemp
				update_icon()
			user.visible_message("<span class='notice'>\The [user] adjusts \the [src] with \the [I].</span>", "<span class='notice'>You adjust the shower with \the [I].</span>")
			add_fingerprint(user)

	if (is_tool(I, TOOL_HAMMER))
		user.visible_message("<span class='warning'>[user] starts to deconstruct \the [src].</span>", "<span class='warning'>You start to deconstruct \the [src].</span>", "<span class='warning'>You hear the sound of some ratchetting nearby.</span>")
		playsound(src, 'sound/items/Ratchet.ogg', 100, TRUE)
		if (do_after(user,50,src))
			user.visible_message("<span class='warning'>[user] deconstructs \the [src].</span>", "<span class='warning'>You deconstruct \the [src].</span>", "<span class='warning'>You hear the sound of some ratchetting nearby.</span>")
			qdel(src)
			return

/obj/structure/shower/update_icon()
	overlays.Cut()
	shower_wake() // every change to on redraws the shower
	if (on)
		overlays += image('icons/obj/watercloset.dmi', src, "water", MOB_LAYER + 1, dir)
	refresh_bathing_mist(/obj/effect/mist)

// Every fixture owns at most one effect and one pending warm-up or cool-down.
/obj/structure/shower/proc/refresh_bathing_mist(mist_type)
	cancel_bathing_mist_timer()
	if (mymist)
		qdel(mymist)
		mymist = null
	if (on && temperature_settings[watertemp] < T20C)
		ismist = FALSE
		return
	if (on && !ismist)
		mist_timer = addtimer(CALLBACK(src, PROC_REF(begin_bathing_mist), mist_type), 50, TIMER_STOPPABLE)
		return
	if (ismist)
		mymist = PoolOrNew(mist_type, loc)
		if (!on)
			mist_timer = addtimer(CALLBACK(src, PROC_REF(end_bathing_mist)), 250, TIMER_STOPPABLE)

/obj/structure/shower/proc/cancel_bathing_mist_timer()
	if (mist_timer)
		deltimer(mist_timer)
		mist_timer = null

/obj/structure/shower/proc/begin_bathing_mist(mist_type)
	mist_timer = null
	if (QDELETED(src) || !on || temperature_settings[watertemp] < T20C || mymist)
		return
	mymist = PoolOrNew(mist_type, loc)
	ismist = TRUE

/obj/structure/shower/proc/end_bathing_mist()
	mist_timer = null
	if (!on)
		clear_bathing_mist()

/obj/structure/shower/proc/clear_bathing_mist()
	if (mymist)
		qdel(mymist)
		mymist = null
	ismist = FALSE

/// Returns TRUE when this human wears no uniform.
/mob/living/human/proc/is_nude()
	return (!w_uniform) ? 1 : 0

//Yes, showers are super powerful as far as washing goes.
/// Washes object or mob O under the shower, extinguishing fire and cleaning.
/obj/structure/shower/proc/wash(atom/movable/O as obj|mob)
	if (!on) return

	if (isliving(O))
		var/mob/living/L = O
		L.ExtinguishMob()
		L.fire_stacks = -20 //Douse ourselves with water to avoid fire more easily

	if (ishuman(O))
		var/mob/living/human/M = O
		if (M.r_hand)
			M.r_hand.clean_blood()
		if (M.l_hand)
			M.l_hand.clean_blood()
		if (M.back)
			if (M.back.clean_blood())
				M.update_inv_back(0)
		if (M.shoulder)
			if (M.shoulder.clean_blood())
				M.update_inv_shoulder(0)
		//flush away reagents on the skin
		if (M.touching)
			var/remove_amount = M.touching.maximum_volume * M.reagent_permeability() //take off your suit first
			M.touching.remove_any(remove_amount)

		if (ishuman(M))
			var/mob/living/human/H = M
			H.color = initial(H.color)

			var/washgloves = TRUE
			var/washshoes = TRUE
			var/washmask = TRUE
			var/washears = TRUE

			if(H.is_nude())//Don't get clean showering with you clothes on.
				H.raise_hygiene(HYGIENE_LEVEL_NORMAL) // every tub and shower washes to 200; soap takes it to 250 (bathing.dm)

			if (H.wear_suit)
				washgloves = !(H.wear_suit.flags_inv & HIDEGLOVES)
				washshoes = !(H.wear_suit.flags_inv & HIDESHOES)

			if (H.head)
				washmask = !(H.head.flags_inv & HIDEMASK)
				washears = !(H.head.flags_inv & HIDEEARS)

			if (H.wear_mask)
				if (washears)
					washears = !(H.wear_mask.flags_inv & HIDEEARS)

			if (H.head)
				if (H.head.clean_blood())
					H.update_inv_head(0)
				H.head.radiation = 0
			if (H.wear_suit)
				if (H.wear_suit.clean_blood())
					H.update_inv_wear_suit(0)
				H.wear_suit.radiation = 0
			else if (H.w_uniform)
				if (H.w_uniform.clean_blood())
					H.update_inv_w_uniform(0)
				H.w_uniform.radiation = 0
			if (H.gloves && washgloves)
				if (H.gloves.clean_blood())
					H.update_inv_gloves(0)
				H.gloves.radiation = 0
			if (H.shoes && washshoes)
				if (H.shoes.clean_blood())
					H.update_inv_shoes(0)
				H.shoes.radiation = 0
			if (H.wear_mask && washmask)
				if (H.wear_mask.clean_blood())
					H.update_inv_wear_mask(0)
				H.wear_mask.radiation = 0
			if (H.l_ear && washears)
				if (H.l_ear.clean_blood())
					H.update_inv_ears(0)
				H.l_ear.radiation = 0
			if (H.r_ear && washears)
				if (H.r_ear.clean_blood())
					H.update_inv_ears(0)
				H.r_ear.radiation = 0
			if (H.belt)
				if (H.belt.clean_blood())
					H.update_inv_belt(0)
				H.belt.radiation = 0
			H.clean_blood(washshoes)
		else
			if (M.wear_mask)						//if the mob is not human, it cleans the mask without asking for bitflags
				if (M.wear_mask.clean_blood())
					M.update_inv_wear_mask(0)
			M.clean_blood()
	else
		O.clean_blood()

	if (isturf(loc))
		var/turf/tile = loc
		for (var/obj/effect/E in storey_contents(tile, src))
			if (istype(E,/obj/effect/decal/cleanable) || istype(E,/obj/effect/overlay))
				qdel(E)

	reagents.splash(O, 10)

/obj/structure/shower/process()
	if (!on) return
	// A shower on the mains uses water while it runs (mains_fixtures.dm).
	if (!shower_mains_tick())
		return

	for (var/thing in storey_contents(loc, src))
		var/atom/movable/AM = thing
		var/mob/living/L = thing
		if (istype(AM) && AM.simulated)
			wash(AM)
			if (istype(L))
				process_heat(L)
	wash_floor()
	reagents.add_reagent("water", reagents.get_free_space())

/// Splashes the shower's water onto the floor and cleans the turf.
/obj/structure/shower/proc/wash_floor()
	if (!ismist && is_washing)
		return
	is_washing = TRUE
	var/turf/T = get_turf(src)
	reagents.splash(T, reagents.total_volume)
	T.clean(src)
	spawn(100)
		is_washing = FALSE

/// Warms or cools mob M toward the shower's water temperature.
/obj/structure/shower/proc/process_heat(mob/living/M)
	if (!on || !istype(M)) return

	var/temperature = temperature_settings[watertemp]
	var/temp_adj = between(BODYTEMP_COOLING_MAX, temperature - M.bodytemperature, BODYTEMP_HEATING_MAX)
	M.bodytemperature += temp_adj

	if (ishuman(M))
		var/mob/living/human/H = M
		if (temperature >= H.species.heat_level_1)
			to_chat(H, SPAN_DANGER("The water is searing hot!"))
		else if (temperature <= H.species.cold_level_1)
			to_chat(H, SPAN_DANGER("The water is freezing cold!"))


var/global/list/env_sinks

/// Returns the live registry of sinks, wells and puddles, or null when empty.
/proc/env_sinks_registry()
	return env_sinks

/obj/structure/sink
	name = "sink"
	icon = 'icons/obj/watercloset.dmi'
	icon_state = "sink"
	desc = "A sink used for washing one's hands and face."
	anchored = TRUE
	var/tmp/busy = FALSE // An active wash only belongs to the current process.
	var/sound = 'sound/effects/sink.ogg'
	var/dry = FALSE
	var/dirty = FALSE
	var/mosquito_count = 0
	var/mosquito_limit = 1
	var/volume = 2000
	var/max_volume = 2000
	var/tmp/refill_parked = FALSE // full: the refill loop stopped until water is drawn (sink_wake)
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/sink/New()
	..()
	if (!QDELETED(src))
		LAZYADD(env_sinks, src)
	wall_mount_verb_check() // wall_mount.dm
	refill()

/obj/structure/sink/Destroy()
	LAZYREMOVE(env_sinks, src)
	return ..()

/// Refills the sink's water volume over time.
/obj/structure/sink/proc/refill()
	if (outbreak_tap()) // outbreak/utilities.dm: the water works have stopped
		return
	// A sink on the mains fills only from its pipes (mains_fixtures.dm).
	if (on_mains())
		volume = min(volume, mains_capacity())
		refill_parked = TRUE // the pipes fill it; a draw after it leaves the mains restarts the loop
		return
	if (!well_pauses_recharge() && volume < max_volume)
		if (volume < max_volume)
			// A natural spring runs from its groundwater basin (groundwater_basins.dm).
			volume += ground_spring_flow(10)
		if (volume > max_volume)
			volume = max_volume
	// A full sink has nothing to refill; drawing water wakes it again.
	if (volume >= max_volume)
		refill_parked = TRUE
		return
	spawn(60)
		refill()

/// Restarts the refill loop of a full sink after water was taken from it.
/obj/structure/sink/proc/sink_wake()
	set waitfor = FALSE
	if (!refill_parked || QDELETED(src))
		return
	refill_parked = FALSE
	// The next top-up comes one loop step later, as it would have if never parked.
	sleep(60)
	if (!QDELETED(src))
		refill()

/obj/structure/sink/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			if (prob(10))
				qdel(src)
				return
		if (3.0)
			return

/obj/structure/sink/MouseDrop_T(var/obj/item/thing, var/mob/user)
	..()
	if (!istype(thing) || !thing.is_open_container())
		return ..()
	if (!usr.Adjacent(src))
		return ..()
	if (!thing.reagents || thing.reagents.total_volume == FALSE)
		to_chat(usr, SPAN_WARNING("\The [thing] is empty."))
		return
	// Clear the vessel.
	user.visible_message("<span class='warning'>[usr] tips the contents of [thing] into [src].</span>", "<span class='notice'>You tip the contents of [thing] into [src].</span>", "<span class='notice'>You hear the sound of something being poured nearby.</span>")
	if (thing && reagents)
		thing.reagents.splash(src, reagents.total_volume)
		thing.reagents.clear_reagents()
		thing.update_icon()
	else if (thing && thing.reagents)
		// Tipped down the drain of a sink on the mains (mains_fixtures.dm).
		mains_discharge(thing.reagents.total_volume)
		thing.reagents.clear_reagents()
		thing.update_icon()

/obj/structure/sink/attack_hand(mob/user as mob)

	if (heat_dried() || src.volume <= 0)
		to_chat(user, SPAN_WARNING("The [src] is dry!"))
		return
	if (!Adjacent(user))
		return
	if (ishuman(user))
		var/mob/living/human/H = user
		var/obj/item/organ/external/temp = H.organs_by_name["r_hand"]
		if (user.hand)
			temp = H.organs_by_name["l_hand"]
		if (temp && !temp.is_usable())
			H.visible_message("<span class='warning'>[H] tries to move their [temp.name] towards the [src], but cannot!</span>", "<span class='notice'>You try to move your [temp.name] towards the [src], but cannot!</span>", "<span class='notice'>You hear the sound of shuffling nearby.</span>")
			return
		if (H.a_intent == I_GRAB)
			H.visible_message("[H] starts drinking some water from \the [src]...", "You start drinking some water from \the [src]...", "You hear the sound of something being consumed nearby.")
			if (do_after(H,50,src) && !QDELETED(src) && Adjacent(H) && well_open_mouth(user))
				if (heat_dried() || volume <= 0)
					to_chat(H, SPAN_WARNING("\The [src] ran dry before you finished drinking."))
					return
				var/watertype = "water"
				if (radiation>0)
					watertype = "irradiated_water"
				if (watertype == "irradiated_water")
					H.rad_act(5)
				else
					if (istype(src, /obj/structure/sink/puddle) || (dirty && on_mains()))
						H.catch_dirty_water_illness(15)
				mains_sink_drink()
				if (H.water < 0)
					H.water += rand(40,50)
				H.water += 75
				H.bladder += 25
				to_chat(H, "You drink some water from \the [src].")
				playsound(H.loc, "drink", rand(10, 50), TRUE)
				return
			else
				return
	if (busy && busy != user)
		to_chat(user, SPAN_WARNING("Someone's already washing here."))
		return

	to_chat(user, SPAN_NOTICE("You start washing your hands."))
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

	if (sound)
		playsound(loc, sound, 100, TRUE)

	busy = user
	sleep(40)
	busy = FALSE

	if (QDELETED(src) || QDELETED(user) || !Adjacent(user))
		return
	if (heat_dried() || volume <= 0)
		to_chat(user, SPAN_WARNING("\The [src] ran dry before you finished washing."))
		return

	user.clean_blood()
	mains_sink_wash()
	if (ishuman(user))
		user:update_inv_gloves()
	for (var/mob/V in viewers(src, null))
		V.show_message("<span class='notice'>[user] washes their hands using \the [src].</span>")
	if (ishuman(user))
		var/mob/living/human/WH = user
		busy = user
		WH.wash_on_after_hands(src) // body_washing.dm
		busy = FALSE
		geothermal_wash(WH) // geothermal_ground.dm

/obj/structure/sink/attackby(obj/item/O as obj, mob/living/user as mob)
	if (busy && busy != user)
		to_chat(user, "<span class='warning'>Someone's already washing here.</span>")
		return
	if (heat_dried() || volume <= 0)
		to_chat(user, "<span class='warning'>\The [src] is dry!</span>")
		return
	var/obj/item/weapon/reagent_containers/RG = O
	var/watertype = "water"
	if (radiation>0)
		watertype = "irradiated_water"
	// A bowl dirty from a meal is washed below before it is filled (clean_tableware.dm).
	if (istype(RG) && RG.is_open_container() && !(RG.dirty_dish && RG.is_tableware()) && do_after(user, 15, src, check_for_repeats = FALSE))
		if (QDELETED(RG) || !RG.is_open_container() || !RG.reagents || heat_dried() || volume <= 0 || !well_open_mouth(user))
			return
		var/requested = min(RG.reagents.get_free_space(), RG.amount_per_transfer_from_this)
		if (requested <= 0)
			return
		var/puddle = istype(src, /obj/structure/sink/puddle)
		var/dose = min(requested, volume)
		var/contaminant = 0
		var/list/accepted = list()
		// The last of a puddle has its own risk; wells use their normal water quality even on partial draws.
		if (puddle && requested > volume)
			if (prob(10))
				RG.reagents.add_reagent("food_poisoning", min(1, dose), accepted_amount = accepted)
				contaminant = accepted["amount"]
				RG.note_food_toxin("puddle water (1 in 10 fill roll)")
		else if (istype(src, /obj/structure/sink/well) || puddle || (dirty && on_mains()))
			// Mains water is foul only when the aqueduct brought it foul.
			if (!on_mains() && has_nearby_fecal_waste())
				dirty = TRUE
			if (istype(src, /obj/structure/sink/well))
				var/obj/structure/sink/well/W = src
				W.flood_foul()
				river_mercury_fill(RG, get_turf(src), 3) // amalgam.dm
				dose = min(dose, RG.reagents.get_free_space())
			if (dirty || (puddle && prob(15)))
				RG.reagents.add_reagent("cholera", dose * 0.05, accepted_amount = accepted)
				contaminant = accepted["amount"]
				RG.note_food_toxin(dirty ? (on_mains() ? "foul aqueduct water from a [name] at ([x],[y],[z])" : "unboiled water from a dirty [name] (fecal waste nearby) at ([x],[y],[z])") : "unboiled puddle water (15% fill roll) at ([x],[y],[z])")
		accepted["amount"] = 0
		var/brine_salt = 0
		if (!QDELETED(RG) && RG.reagents)
			// A deep well over a salt bed draws brine (salt_ground.dm).
			brine_salt = brine_fill(RG, dose - contaminant)
			RG.reagents.add_reagent(watertype, dose - contaminant - brine_salt, accepted_amount = accepted)
		var/transferred = contaminant + brine_salt + accepted["amount"]
		if (transferred <= 0)
			return
		volume = max(0, volume - transferred)
		sink_wake()
		spawn(3)
			update_icon()
		user.visible_message("<span class='notice'>[user] fills \the [RG] using \the [src].</span>","<span class='notice'>You fill \the [RG] using \the [src].</span>")
		playsound(loc, 'sound/effects/watersplash.ogg', 100, TRUE)
		user.setClickCooldown(5)
		return TRUE


	else if (istype(O, /obj/item/weapon/mop))
		O.reagents.add_reagent(watertype, 5)
		to_chat(user, "<span class='notice'>You wet \the [O] in \the [src].</span>")
		playsound(loc, 'sound/effects/slosh.ogg', 25, TRUE)
		return
	
	else if (istype(O, /obj/item/weapon/soap) && dirty == TRUE && do_after(user, 100, src) && well_open_mouth(user))
		dirty = FALSE
		to_chat(user, "You clean \the [src].")
		qdel(O) // Whole soap bar is used, may need to change the reagents amount.
		return

	var/turf/location = user.loc
	if (!isturf(location)) return

	var/obj/item/I = O
	if (!I || !istype(I,/obj/item)) return

	to_chat(usr, "<span class='notice'>You start washing \the [I].</span>")

	busy = TRUE
	sleep(40)
	busy = FALSE

	if (user.loc != location) return				//User has moved
	if (!I) return 								//Item's been destroyed while washing
	if (user.get_active_hand() != I) return		//Person has switched hands or the item in their hands

	if (QDELETED(src) || !Adjacent(user)) return
	if (heat_dried() || volume <= 0)
		to_chat(user, "<span class='warning'>\The [src] is dry!</span>")
		return

	O.clean_blood()
	mains_sink_wash()
	if (istype(O, /obj/item/clothing))
		var/obj/item/clothing/C = O
		C.hand_wash(user)
	user.visible_message( \
		"<span class='notice'>[user] washes \a [I] using \the [src].</span>", \
		"<span class='notice'>You wash \a [I] using \the [src].</span>")

// Loose animal or human waste near the source; compost is safe. Where there are
// no sewers, waste on a plumbed toilet's tile is carried away rather than
// seeping into the ground; where there are, waste a toilet backs up counts, and
// so does sewage close by (sewers.dm).
/// Returns TRUE when fecal waste lies near the sink and may foul its water.
/obj/structure/sink/proc/has_nearby_fecal_waste()
	var/sewers = sewers_apply()
	for (var/obj/item/weapon/reagent_containers/food/snacks/poo/PP in range(4,src))
		if (istype(PP, /obj/item/weapon/reagent_containers/food/snacks/poo/fertilizer))
			continue
		var/plumbed = FALSE
		if (!sewers)
			for (var/obj/structure/toilet/T in PP.loc)
				if (T.is_plumbed())
					plumbed = TRUE
					break
		if (!plumbed)
			return TRUE
	return (sewers && sewer_fouls_near(src)) || well_river_seepage() || latrine_fouls_near(src) || fracking_fouls_near(src)

/obj/structure/sink/AltClick(var/mob/living/user)
	var/H = user.get_active_hand()
	if (istype(H,/obj/item/weapon/reagent_containers/glass) || istype(H,/obj/item/weapon/reagent_containers/food/drinks))
		var/obj/item/weapon/reagent_containers/O = user.get_active_hand()
		if (O.reagents && O.reagents.total_volume)
			mains_discharge(O.reagents.total_volume)
			O.reagents.clear_reagents()
			to_chat(user, SPAN_NOTICE("You empty the [O] into the [src]."))


/obj/structure/sink/kitchen
	name = "kitchen sink"
	icon_state = "sink_alt"

/obj/structure/sink/puddle	//splishy splashy ^_^
	name = "puddle"
	icon_state = "puddle"
	sound = 'sound/effects/watersplash.ogg'
	max_volume = 500
	volume = 500

/obj/structure/sink/puddle/nomosquitoes
	mosquito_limit = 0

/obj/structure/sink/well
	name = "well"
	icon_state = "well1"
	sound = 'sound/effects/watersplash.ogg'
	max_volume = 750
	volume = 750
	mosquito_limit = 0

// This is only a sensory cue for the well's existing fecal-dirty flag.
// A clean flag says nothing about other contamination, including radiation.
/// Returns TRUE when user is close enough to notice the dirty well's smell.
/obj/structure/sink/well/proc/has_observable_fecal_odor(mob/user)
	return dirty && isliving(user) && isturf(loc) && isturf(user.loc) && user.z == z && within_reach(src, user)

/obj/structure/sink/well/examine(mob/user, distance = -1)
	. = ..()
	if (. && within_reach(src, user) && well_flood_ingress())
		flood_foul()
		to_chat(user, SPAN_WARNING("Floodwater has run into the well and fouled it. Wait for the water to go down before cleaning it out."))
	if (. && has_observable_fecal_odor(user))
		to_chat(user, SPAN_WARNING("A foul smell rises from the well. Use Clean Out Well with an empty bucket and a shovel."))

/obj/structure/sink/well/sandstone
	name = "sandstone well"
	icon_state = "sandstone_well1"
	sound = 'sound/effects/watersplash.ogg'
	max_volume = 750
	volume = 750

/obj/structure/sink/well/marble
	name = "marble well"
	icon_state = "marble_well1"
	sound = 'sound/effects/watersplash.ogg'
	max_volume = 750
	volume = 750

/obj/structure/sink/well/attackby(obj/item/O as obj, mob/user as mob)
	if (is_tool(O, TOOL_HAMMER) || is_tool(O, TOOL_WRENCH))
		return
	else
		..()
/obj/structure/sink/puddle/attack_hand(mob/M as mob)
	if (!heat_dried())
		icon_state = "puddle-splash"
	..()
	if (!heat_dried())
		icon_state = "puddle"

/obj/structure/sink/puddle/attackby(obj/item/O as obj, mob/user as mob)
	if (!heat_dried())
		icon_state = "puddle-splash"
	..()
	if (!heat_dried())
		icon_state = "puddle"

/obj/structure/sink/update_icon()
	..()
	if (istype(src, /obj/structure/sink/puddle))
		if (heat_dried() || volume <= 0)
			icon_state = "puddle_dry"
		else
			icon_state = "puddle"
	else if  (istype(src, /obj/structure/sink/well/sandstone))
		if (heat_dried() || volume <= 0)
			icon_state = "sandstone_well_dry"
		else
			icon_state = "sandstone_well1"
	else if  (istype(src, /obj/structure/sink/well/marble))
		if (heat_dried() || volume <= 0)
			icon_state = "marble_well_dry"
		else
			icon_state = "marble_well1"
	else if  (istype(src, /obj/structure/sink/well))
		if (heat_dried() || volume <= 0)
			icon_state = "well_dry"
		else
			icon_state = "well1"

/obj/structure/sink/New()
	..()
	if (map)
		if (map.ID == MAP_HUNT || map.ID == MAP_NOMADS_AFRICA || map.ID == MAP_NOMADS_NEW_WORLD)
			spawn(5)
				if (map.ID == MAP_HUNT)
					mosquito_proc()
				else if (map.ID == MAP_NOMADS_AFRICA)
					var/area/A = get_area(loc)
					if (A.climate == "jungle")
						mosquito_limit = 2
						mosquito_proc()
				else if (map.ID == MAP_NOMADS_NEW_WORLD)
					if (src.x < 256)
						mosquito_proc()

		if (map.chad_mode && map.ID != MAP_NOMADS_AFRICA)
			spawn(2000)
				mosquito_limit = 1
				mosquito_proc()

/// Spawns a mosquito from a puddle if below the mosquito limit.
/obj/structure/sink/proc/mosquito_proc()
	if (istype(src, /obj/structure/sink/puddle))
		if (mosquito_count < mosquito_limit && mosquito_limit != 0)
			var/mob/living/simple_animal/mosquito/NM = new/mob/living/simple_animal/mosquito(src.loc)
			if(NM != null)//Fix for mosquito weather death.
				SET_LAZY_ON(NM, origin, src)
				mosquito_count++
				spawn(2000)
					mosquito_proc()
			else
				spawn(2000)
					mosquito_proc()
	else
		return

//////////////////Fountains////////////////

/obj/structure/fountain
	name = "fountain"
	icon = 'icons/obj/fountain.dmi'
	icon_state = "fountain"
	bound_width = 64
	bound_height = 64
	density = TRUE
	opacity = FALSE
	anchored = TRUE
	not_disassemblable = TRUE
	not_movable = TRUE

/obj/structure/fountain/no_bottom
	icon_state = "fountain_tb"

// Dry by its own flag, or a well or puddle under a heat wave (weather_systems.dm).
/// Returns TRUE when the sink or water source has dried up from heat.
/obj/structure/sink/proc/heat_dried()
	if (dry)
		return TRUE
	if (istype(src, /obj/structure/sink/well) || istype(src, /obj/structure/sink/puddle))
		return weather_heat_at(src)
	return FALSE
