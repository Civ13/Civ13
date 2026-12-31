/turf/floor
	var/busy = FALSE

/turf/floor/proc/collapse_check()
	return

#ifdef CIV13_GAMEPLAY_BRIDGE
/turf/floor/grass/proc/grass_cutting_wait(mob/user, datum/gameplay_action_lease/gameplay_context = null)
	return do_after(user, 30, src, gameplay_context = gameplay_context)
#else
/turf/floor/grass/proc/grass_cutting_wait(mob/user)
	return do_after(user, 30, src)
#endif

// Sharpened flint and any sharp knife cut grass fibres the same way.
/turf/floor/grass/proc/grass_cutting_blade(obj/item/tool)
	if (QDELETED(tool))
		return FALSE
	if (istype(tool, /obj/item/weapon/flint))
		var/obj/item/weapon/flint/F = tool
		return F.sharpened
	return istype(tool, /obj/item/weapon/material/kitchen/utensil/knife) && tool.sharp

/turf/floor/grass/proc/grass_cutting_actor_connected(mob/user)
	// An agent-controlled character has no client but is driven like a player.
	return user && (user.client || agent_character_for(user))

#ifdef CIV13_GAMEPLAY_BRIDGE
/turf/floor/grass/proc/gather_grass_cuttings(mob/user, obj/item/tool, datum/gameplay_action_lease/gameplay_context = null)
#else
/turf/floor/grass/proc/gather_grass_cuttings(mob/user, obj/item/tool)
#endif
	if (!user || !user.may_do_after)
		return
	if (has_snow_cover() || busy || !grass_cutting_actor_connected(user) || QDELETED(tool) || user.stat != CONSCIOUS || tool.loc != user || !grass_cutting_blade(tool) || get_dist(user, src) > 1)
		return
#ifdef CIV13_GAMEPLAY_BRIDGE
	if (!isnull(gameplay_context))
		if (!istype(gameplay_context, /datum/gameplay_action_lease))
			return
		if (!gameplay_context.matches_gather_wait(user, src) || gameplay_context.tool != tool || gameplay_context.wait_claimed)
			return
#endif
	busy = TRUE
	to_chat(user, SPAN_NOTICE("You start cutting grass fibres..."))
#ifdef CIV13_GAMEPLAY_BRIDGE
	var/completed = grass_cutting_wait(user, gameplay_context)
	if (!isnull(gameplay_context) && (!gameplay_context.wait_claimed || !gameplay_context.valid()))
		completed = FALSE
#else
	var/completed = grass_cutting_wait(user)
#endif
	busy = FALSE
	if (has_snow_cover() || !completed || !grass_cutting_actor_connected(user) || user.stat != CONSCIOUS || QDELETED(tool) || tool.loc != user || !grass_cutting_blade(tool) || get_dist(user, src) > 1 || !istype(src, /turf/floor/grass))
		return
	cut_to_ground() // grass_regrowth.dm
	new /obj/item/stack/grass_cuttings(get_turf(user), 2)
	to_chat(user, SPAN_NOTICE("You gather two portions of grass cuttings."))

// An opened tile stays up with a mine support or load-bearing buttress within
// two tiles, or a wall or open sky next to it. Undug rock does not hold it up.
// Mining, Examine and agent observations share this check. By the time a
// collapse is checked, the mined rock has already become an ordinary floor.
/turf/floor/proc/mine_supported()
	for (var/obj/structure/mine_support/RS in range(2, src))
		return TRUE
	for (var/obj/structure/building_brace/brace in range(2, src))
		if (brace.anchored && brace.brace_tier && brace.brace_works() && brace.building_brace_wall()?.building_support_tier())
			return TRUE
	for (var/turf/wall/W in range(1, src))
		return TRUE
	for (var/turf/TT in range(1, src))
		var/area/AA = get_area(TT)
		if (AA.location == AREA_OUTSIDE)
			return TRUE
	return FALSE

/turf/floor/dirt/underground/examine(mob/user)
	. = ..()
	var/area/cave = get_area(src)
	if (density && is_mineable && cave && cave.location == AREA_INSIDE && !mine_supported())
		to_chat(user, SPAN_WARNING("It looks unstable! Mining here could cause a cave-in."))

/turf/floor/dirt/underground/collapse_check()
	spawn(50)
		// ChangeTurf keeps the turf object, so by now the mined rock is an open
		// floor (e.g. /turf/floor/dirt/mine). Only a tile that is solid again
		// (filled back in, or mining did not finish) skips the cave-in roll.
		if (!istype(src, /turf/floor) || density)
			return
		var/area/A = get_area(src)
		if (A && A.location == AREA_INSIDE)
			var/supportfound = mine_supported()

			//if no support >> cave starts to fall
			if (!supportfound)
				if (prob(80))
					visible_message("The mine is unstable! Some rocks get loose and fall around!")
					playsound(src,'sound/effects/rocksfalling.ogg',75,0,2)
					for (var/mob/living/human/M in range(1, src))
						M.adjustBruteLoss(rand(9,21))
						M.Weaken(12)
					var/turf/floor/dirt/underground/DT = get_turf(src)
					if (!istype(DT, /turf/floor/dirt/underground))
						DT.ChangeTurf(/turf/floor/dirt/underground/empty)
				else
					visible_message("The mine starts to cave in!")
					playsound(src,'sound/effects/rocksfalling.ogg',100,0,6)
					for (var/mob/living/human/M in range(2, src))
						M.adjustBruteLoss(rand(28,39))
						M.Weaken(23)
					for (var/turf/floor/UT in range(1, src))
						if (!istype(UT, /turf/floor/dirt/underground))
							UT.ChangeTurf(/turf/floor/dirt/underground/empty)
					new/obj/effect/effect/smoke(src)
			/*var/area/A = get_area(src) //Removed this, caused a very big glitch, this code seems unnecessary.
			if (supportfound)
				if(map.ID == MAP_NOMADS_DESERT)
					ChangeTurf(/turf/floor/dirt/dust)
				else if (A.climate == "jungle" || A.climate == "savanna")
					ChangeTurf(/turf/floor/dirt/jungledirt)
				else
					ChangeTurf(/turf/floor/dirt)*/

/turf/floor/attackby(obj/item/C as obj, mob/user as mob)

	if (!C || !user)
		return FALSE
	if (province_rich_attackby(src, C, user)) // province_rich.dm
		return TRUE
	if (istype(src, /turf/floor/grass) && istype(C, /obj/item/weapon/flint))
		var/obj/item/weapon/flint/F = C
		if (F.sharpened)
			var/turf/floor/grass/G = src
			G.gather_grass_cuttings(user, F)
			return TRUE
	if (istype(src, /turf/floor/grass) && istype(C, /obj/item/weapon/material/kitchen/utensil/knife) && C.sharp)
		var/turf/floor/grass/G = src
		G.gather_grass_cuttings(user, C)
		return TRUE

	if (istype(src, /turf/floor/beach/water))
		var/turf/floor/beach/water/WT = src
		var/source_x = x
		var/source_y = y
		var/source_z = z
		if (istype(C, /obj/item/weapon/reagent_containers/glass) || istype(C, /obj/item/weapon/reagent_containers/food/drinks))
			var/obj/item/weapon/reagent_containers/RG = C
			if (istype(RG) && RG.is_open_container() && !(istype(RG,/obj/item/weapon/reagent_containers/glass/fire_extinguisher)))
				if (!is_liquid_water(WT))
					to_chat(user, SPAN_WARNING("The water is frozen. Break the ice first."))
					return TRUE
				if (do_after(user, 15, src, check_for_repeats = FALSE))
					var/turf/current = locate(source_x, source_y, source_z)
					if (current != WT || !is_liquid_water(current) || QDELETED(RG) || !RG.reagents || !RG.is_open_container())
						return TRUE
					var/sumex = 0
					var/germs = WT.water_germ_level()
					if (germs > 0)
						RG.reagents.add_reagent("cholera", min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(germs*0.05))
						sumex += min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*(germs*0.05)
					if (WT.salty)
						RG.reagents.add_reagent("sodiumchloride", min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*0.04)
						sumex += min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)*0.04
					var/watertype = "water"
					if (radiation > 0)
						watertype = "irradiated_water"
					RG.reagents.add_reagent(watertype, min(RG.volume - RG.reagents.total_volume, RG.amount_per_transfer_from_this)-sumex)
					user.visible_message(SPAN_NOTICE("[user] fills \the [RG] with water."), SPAN_NOTICE("You fill \the [RG] with water."))
					playsound(user, 'sound/effects/watersplash.ogg', 100, TRUE)
					user.setClickCooldown(5)
					if (ishuman(user) && watertype == "water")
						var/mob/living/human/drawer = user
						drawer.arcane_drew_water(RG)
				return
		if (istype(C, /obj/item/clothing) && !busy)
			if (!is_liquid_water(WT))
				to_chat(user, SPAN_WARNING("The water is frozen. Break the ice first."))
				return TRUE
			var/obj/item/clothing/CL = C
			to_chat(usr, SPAN_NOTICE("You start washing \the [C]."))
			var/turf/location = user.loc

			busy = TRUE
			sleep(40)
			if (QDELETED(src))
				return
			busy = FALSE
			var/turf/current = locate(source_x, source_y, source_z)
			if (current != WT || !is_liquid_water(current))
				return

			if (user.loc != location) return				//User has moved
			if (!C) return 								//Item's been destroyed while washing
			if (user.get_active_hand() != C) return		//Person has switched hands or the item in their hands

			CL.hand_wash(user)
			user.visible_message( \
				SPAN_NOTICE("[user] washes \a [C] using \the [src]."), \
				SPAN_NOTICE("You wash \a [C] using \the [src]."))

	if (istype(src, /turf/floor/dirt))
		if (C.fertilizer_value > 0)
			to_chat(user,"You start fertilizing the dirt...")
			var/mob/living/human/H = user
			var/turf/floor/dirt/D = src
			if (do_after(user, 60/H.getStatCoeff("farming"), src))
				to_chat(user,"You fertilize the dirt around this plot.")
				for (D in range(1,src))
					if(D.soil_nutrition + C.fertilizer_value <= D.max_soil_nutrition) // Do not let players over fertilize the dirt
						D.soil_nutrition += C.fertilizer_value
					else
						D.soil_nutrition = D.max_soil_nutrition // Capped at max soil nutrition
				if (istype(C, /obj/item/stack/dung))
					C.amount--
					if (C.amount <= 0)
						qdel(C)
				else if (istype(C, /obj/item/stack))
					var/obj/item/stack/FS = C
					FS.use(1) // one handful of a pile, such as crushed shell
				else
					qdel(C)
				if (ishuman(user))
					H.adaptStat("farming", 1)
				return

	if ((effective_flooring() && istype(C, /obj/item/stack/rods)))
		return ..(C, user)

	else if (istype(C, /obj/item/weapon/reagent_containers/food/drinks))
		if (user.a_intent == I_HARM)
			if (istype(C, /obj/item/weapon/reagent_containers/food/drinks/bottle))
				var/obj/item/weapon/reagent_containers/food/drinks/bottle/B = C
				if (B.rag)
					return
			if (C.reagents && C.reagents.total_volume > 0)
				visible_message(SPAN_NOTICE("\The [user] tips the contents of \the [C] on \the [src]."))
				if (C.reagents.has_reagent("petroleum", 5))
					new/obj/effect/decal/cleanable/blood/oil(user.loc)
				if (C.reagents.has_reagent("gasoline", 5))
					new/obj/effect/decal/cleanable/blood/oil(user.loc)
				if (C.reagents.has_reagent("diesel", 10))
					new/obj/effect/decal/cleanable/blood/oil(user.loc)
				if (C.reagents.has_reagent("biodiesel", 10))
					new/obj/effect/decal/cleanable/blood/oil(user.loc)
				if (C.reagents.has_reagent("olive_oil", 15))
					new/obj/effect/decal/cleanable/blood/oil(user.loc)
				if (C.reagents.has_reagent("water", 75))
					new/obj/effect/flooding(user.loc)
				if (C.reagents.has_reagent("water", 50))
					new/obj/effect/flooding(user.loc)
				if (C.reagents.has_reagent("water", 25))
					new/obj/effect/flooding(user.loc)
				var/obj/item/weapon/reagent_containers/food/drinks/DK = C
				DK.proper_spill(src, DK.reagents.total_volume)
				C.reagents.clear_reagents()
				C.update_icon()
				C.reagents.del_reagent("cholera")
			else
				to_chat(usr, SPAN_WARNING("\The [C] is empty."))
		return


	else if (istype(C, /obj/item/weapon/material/shovel) || istype(C, /obj/item/weapon/material/kitchen/utensil/spoon))
		var/turf/T = get_turf(src)
		var/snow_generation = T.snowfall_ground_generation
		var/generated_source = T.weather_snow > 0
		var/mob/living/human/H = user
		var/obj/item/weapon/material/shovel/SH = C
		if (H.a_intent != I_HARM)
			if (!H.shoveling)
				if (T.has_snow_cover() && istype(H))
					if (T.snow_units(generated_source) <= 0)
						to_chat(user, SPAN_NOTICE("All the loose snow has been shoveled out of this spot already."))
						return
					H.shoveling = TRUE
					user.visible_message(SPAN_NOTICE("[user] starts to shovel snow into a pile."), SPAN_NOTICE("You start to shovel snow into a pile."))
					playsound(src,'sound/effects/shovelling.ogg',100,1)
					if (!do_after(user, work_delay(H, 40, WORK_SHIFT, SH)))
						H.shoveling = FALSE
						return
					if (!T || T.snow_units(generated_source) <= 0)
						H.shoveling = FALSE
						return
					H.shoveling = FALSE
					if (!T.take_snow(snow_generation, generated_source))
						return
					user.visible_message("<span class = 'notice'>[user] shovels snow into a pile.</span>", "<span class = 'notice'>You shovel snow into a pile.</span>")
					H.adaptStat("strength", 1)
					new /obj/item/weapon/snowwall(T)
					if (T.snow_units(generated_source) <= 0)
						if (istype(T, /turf/floor/winter/grass))
							T.ChangeTurf(/turf/floor/grass)
						else if (istype(T, /turf/floor/dirt/winter))
							T.ChangeTurf(/turf/floor/dirt)

				else if (istype(T, /turf/floor/dirt) && istype(H))
					if (T.available_dirt > 0)
						H.shoveling = TRUE
						user.visible_message("<span class = 'notice'>[user] starts to shovel dirt into a pile.</span>", "<span class = 'notice'>You start to shovel dirt into a pile.</span>")
						playsound(src,'sound/effects/shovelling.ogg',100,1)
						if (do_after(user, work_delay(H, 40, WORK_SHIFT, SH)))
							if (!T || T.available_dirt <= 0)
								H.shoveling = FALSE
								return
							user.visible_message("<span class = 'notice'>[user] shovels dirt into a pile.</span>", "<span class = 'notice'>You shovel dirt into a pile.</span>")
							H.shoveling = FALSE
							H.adaptStat("strength", 1)
							T.available_dirt -= 1
							earth_pile_out(T, user, "dirt") // a wheelbarrow beside you takes it (earthworking_tools.dm)
							ruin_map_found_in_earth(T, H) // ruin_maps.dm
						else
							H.shoveling = FALSE
					else
						to_chat(user, "<span class='notice'>All the loose dirt has been shoveled out of this spot already.</span>")
				else if (istype(T, /turf/floor/beach/sand) && istype(H))
					if (T.available_sand > 0)
						H.shoveling = TRUE
						user.visible_message("<span class = 'notice'>[user] starts to shovel sand into a pile.</span>", "<span class = 'notice'>You start to shovel sand into a pile.</span>")
						playsound(src,'sound/effects/shovelling.ogg',100,1)
						if (do_after(user, work_delay(H, 27, WORK_SHIFT, SH)))
							if (!T || T.available_sand <= 0)
								H.shoveling = FALSE
								return
							user.visible_message("<span class = 'notice'>[user] shovels sand into a pile.</span>", "<span class = 'notice'>You shovel sand into a pile.</span>")
							H.shoveling = FALSE
							H.adaptStat("strength", 1)
							T.available_sand -= 1
							earth_pile_out(T, user, "sand")
						else
							H.shoveling = FALSE
				else
					return ..(C, user)

		else
			if (radiation > 0 && (istype(src, /turf/floor/dirt) || istype(src, /turf/floor/grass)))
				user.visible_message("<span class = 'notice'>[user] starts to clean the irradiated soil.</span>", "<span class = 'notice'>You start to clean the irradiated soil.</span>")
				playsound(src,'sound/effects/shovelling.ogg',100,1)
				if (do_after(user, work_delay(H, 100, WORK_DIG, SH)))
					user.visible_message("<span class = 'notice'>[user] finishes cleaning the irradiated soil.</span>", "<span class = 'notice'>You finish cleaning the irradiated soil.</span>")
					H.adaptStat("strength", 1)
					radiation *= 0.1
					if (istype(src, /turf/floor/grass/jungle))
						src.ChangeTurf(/turf/floor/dirt/jungledirt)
					else
						src.ChangeTurf(/turf/floor/dirt)
					rad_act(0.01)
					update_icon()
			else
				return ..(C, user)
	else if (istype(C, /obj/item/weapon/poster/religious) && istype(get_turf(src), /turf/floor/dirt/underground))
		user.visible_message("<span class='notice'>[user] starts placing the [C] on the [src]...</span>", "<span class='notice'>You start placing the [C] on the [src]...</span>")
		if (do_after(user, 70, src))
			user.visible_message("<span class='notice'>[user] places the [C] on the [src].</span>", "<span class='notice'>You place the [C] on the [src].</span>")
			var/obj/structure/poster/religious/RP = new/obj/structure/poster/religious(get_turf(src))
			var/obj/item/weapon/poster/religious/P = C
			RP.religion = P.religion
			RP.symbol = P.symbol
			RP.color1 = P.color1
			RP.color2 = P.color2
			user.drop_from_inventory(C)
			qdel(C)
			return
	else if (istype(C, /obj/item/weapon/poster/faction) && istype(get_turf(src), /turf/floor/dirt/underground))
		user.visible_message("<span class='notice'>[user] starts placing the [C] on the [src]...</span>", "<span class='notice'>You start placing the [C] on the [src]...</span>")
		if (do_after(user, 70, src))
			user.visible_message("<span class='notice'>[user] places the [C] on the [src].</span>", "<span class='notice'>You place the [C] on the [src].</span>")
			var/obj/structure/poster/faction/RP = new/obj/structure/poster/faction(get_turf(src))
			var/obj/item/weapon/poster/faction/P = C
			RP.faction = P.faction
			RP.bstyle = P.bstyle
			RP.color1 = P.color1
			RP.color2 = P.color2
			user.drop_from_inventory(C)
			qdel(C)
			return
	else if (istype(C, /obj/item/weapon/material/pickaxe))
		var/turf/T = get_turf(src)
		var/mob/living/human/H = user
		if (istype(T, /turf/floor/dirt/underground) && istype(H))
			start_pickaxe_mining(H, C)
			return
		if (open_cave_roof_attempt(H, C)) // open_cave_roof.dm
			return

	else if (istype(C, /obj/item/weapon/reagent_containers/glass/extraction_kit))
		var/mob/living/human/H = user
		if (istype(H))
			user.visible_message(SPAN_NOTICE("[user] assays \the [src] with \the [C.name]."), SPAN_NOTICE("You assay \the [src] with \the [C.name]."))
			if (do_after(user, 40, src))
				extracting_proc(H, C)
		else
			return ..(C, user)

	else if (istype(C, /obj/item/weapon/barrier/sandbag))
		var/obj/item/weapon/barrier/sandbag/bag = C
		if (bag.sand_amount <= 0)
			to_chat(user, SPAN_NOTICE("You need to fill the sandbag with sand first!"))
			return

		var/sandbag_time = 50

		if (ishuman(user))
			var/mob/living/human/H = user
			sandbag_time /= H.getStatCoeff("strength")
			sandbag_time /= (H.getStatCoeff("crafting") * H.getStatCoeff("crafting"))

		// Store the initial direction of the user
		var/initial_direction = user.dir

		if (src == get_step(user, initial_direction))
			// Adjust direction to cardinal directions if intermediate directions are given
			if (initial_direction & EAST)
				initial_direction = EAST
			else if (initial_direction & WEST)
				initial_direction = WEST
			// Check for objects in the same direction as the user
			for (var/obj/O in src) // Checking if there's another dense object
				if (O.density && O.flags & ON_BORDER && O.dir == initial_direction)
					to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
					return
			user.visible_message("<span class='danger'>[user] starts constructing the base of a sandbag wall.</span>", "<span class='danger'>You start constructing the base of a sandbag wall.</span>")
			if (do_after(user, sandbag_time, user.loc))
				var/current_direction = user.dir
				if (current_direction & EAST)
					current_direction = EAST
				else if (current_direction & WEST)
					current_direction = WEST
				// Recheck user's direction before creating the sandbag/incomplete
				for (var/obj/O in src) // Checking user's direction again
					if (O.density && O.flags & ON_BORDER && O.dir == current_direction)
						to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
						return
				var/progress = bag.sand_amount
				qdel(C)
				var/obj/structure/window/barrier/sandbag/incomplete/sb = new/obj/structure/window/barrier/sandbag/incomplete(src, user, current_direction)
				sb.progress = progress
				user.visible_message("<span class='danger'>[user] finishes constructing the base of a sandbag wall. Anyone can now add to it.</span>", "<span class='notice'>You finish constructing the base of a sandbag wall. Anyone can now add to it.</span>")
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 3)
			return

	else if (istype(C, /obj/item/weapon/barrier))
		var/sandbag_time = 50

		if (ishuman(user))
			var/mob/living/human/H = user
			sandbag_time /= H.getStatCoeff("strength")
			sandbag_time /= (H.getStatCoeff("crafting") * H.getStatCoeff("crafting"))

		// Store the initial direction of the user
		var/initial_direction = user.dir

		if (src == get_step(user, initial_direction))
			// Adjust direction to cardinal directions if intermediate directions are given
			if (initial_direction & EAST)
				initial_direction = EAST
			else if (initial_direction & WEST)
				initial_direction = WEST
			// Check for objects in the same direction as the user
			for (var/obj/O in src) // Checking if there's another dense object
				if (O.density && O.flags & ON_BORDER && O.dir == initial_direction)
					to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
					return
			user.visible_message("<span class='danger'>[user] starts constructing the base of a dirt barricade.</span>", "<span class='danger'>You start constructing the base of a dirt barricade.</span>")
			if (do_after(user, sandbag_time, user.loc))
				// Recheck user's direction before creating the barrier
				var/current_direction = user.dir
				if (current_direction & EAST)
					current_direction = EAST
				else if (current_direction & WEST)
					current_direction = WEST
				for (var/obj/O in src) // Checking user's direction again
					if (O.density && O.flags & ON_BORDER && O.dir == current_direction)
						to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
						return
				var/obj/item/weapon/barrier/bag = C
				var/progress = bag.sand_amount
				qdel(C)
				var/obj/structure/window/barrier/incomplete/sandbag = new/obj/structure/window/barrier/incomplete(src, user, current_direction)
				sandbag.progress = progress
				user.visible_message("<span class='danger'>[user] finishes constructing the base of a dirt barricade. Anyone can now add to it.</span>", "<span class='notice'>You finish constructing the base of a dirt barricade. Anyone can now add to it.</span>")
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 3)
			return

	else if (istype(C, /obj/item/weapon/snowwall))
		var/sandbag_time = 50

		if (ishuman(user))
			var/mob/living/human/H = user
			sandbag_time /= H.getStatCoeff("strength")
			sandbag_time /= (H.getStatCoeff("crafting") * H.getStatCoeff("crafting"))

		// Store the initial direction of the user
		var/initial_direction = user.dir

		if (src == get_step(user, initial_direction))
			// Adjust direction to cardinal directions if intermediate directions are given
			if (initial_direction & EAST)
				initial_direction = EAST
			else if (initial_direction & WEST)
				initial_direction = WEST
			// Check for objects in the same direction as the user
			for (var/obj/O in src) // Checking if there's another dense object
				if (O.density && O.flags & ON_BORDER && O.dir == initial_direction)
					to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
					return
			user.visible_message("<span class='danger'>[user] starts constructing the base of a snow barricade.</span>", "<span class='danger'>You start constructing the base of a snow barricade.</span>")
			if (do_after(user, sandbag_time, user.loc))
				// Recheck user's direction before creating the snowwall
				var/current_direction = user.dir
				if (current_direction & EAST)
					current_direction = EAST
				else if (current_direction & WEST)
					current_direction = WEST
				for (var/obj/O in src) // Checking user's direction again
					if (O.density && O.flags & ON_BORDER && O.dir == current_direction)
						to_chat(user, SPAN_WARNING("There is already \a [O.name] in this direction!"))
						return
				var/obj/item/weapon/snowwall/bag = C
				var/progress = bag.sand_amount
				qdel(C)
				var/obj/structure/window/barrier/snowwall/sandbag = new/obj/structure/window/barrier/snowwall/incomplete(src, user, current_direction)
				sandbag.progress = progress
				user.visible_message("<span class='danger'>[user] finishes constructing the base of a snow barricade. Anyone can now add to it.</span>", "<span class='notice'>You finish constructing the base of a snow barricade. Anyone can now add to it.</span>")
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 3)
			return

	else if (istype(C, /obj/item/stack/farming/seeds) || istype(C, /obj/item/stack/medical/advanced/herbs))
		var/mob/living/human/H = user
		var/obj/item/stack/farming/seeds/TS
		if (istype(src, /turf/floor/dirt/ploughed) && istype(H) && is_plowed == TRUE)
			if (locate(/obj/structure/farming/plant) in src)
				to_chat(user, SPAN_WARNING("There already is something planted here."))
				return
			if (istype(C, /obj/item/stack/farming/seeds))
				TS = C
				var/planting_error = TS.planting_error(src)
				if (planting_error)
					to_chat(user, SPAN_WARNING(planting_error))
					return
			if (ishuman(user))
				H.adaptStat("farming", 1)
			H.visible_message("<span class='notice'>[user] places some of \the [C] in the ploughed field.</span>",
								"<span class='notice'>You place [C] in the ploughed field.</span>",
								"<span class='notice'>Your hear something poking around in dirt.</span>")
			if (istype(C, /obj/item/stack/medical/advanced/herbs))
				TS = new /obj/item/stack/farming/seeds/herbs
				TS.spawn_plant(src)
				qdel(TS)
			else
				TS = C
				TS.spawn_plant(src)
			if (C.amount>1)
				C.amount -= 1
			else
				qdel(C)
			return
		else
			to_chat(user, SPAN_WARNING("You can't plant here. Find a ploughed plot."))
			return
	else if (istype(C, /obj/item/weapon/plough))
		var/obj/item/weapon/plough/PL = C
		var/turf/T = get_turf(src)
		if (T.weather_snow > 0)
			to_chat(user, SPAN_WARNING("Clear the snow before working the ground."))
			return
		if (user.a_intent == I_DISARM)
			if (istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt) || istype(T, /turf/floor/beach/sand) || istype(T, /turf/floor/winter))
				for(var/obj/covers/CV in T)
					to_chat(user, SPAN_WARNING("You can't make a dirt road here."))
					return
				to_chat(user, SPAN_NOTICE("You start making a dirt road..."))
				if (do_after(user, work_delay(user, 50, WORK_TILL, PL), user.loc))
					if (!T || T.weather_snow > 0 || (locate(/obj/covers) in T))
						return
					to_chat(user, SPAN_NOTICE("You finish the dirt road."))
					var/obj/covers/roads/dirt/DR = new /obj/covers/roads/dirt/worked(T)
					if (user.dir == NORTH || user.dir == SOUTH)
						DR.vertical = TRUE
						DR.dir = 1
						DR.icon_state = "d_roadvr"
					else
						DR.vertical = FALSE
						DR.dir = 4
						DR.icon_state = "d_roadhr"
					return
		else
			if (istype(T, /turf/floor/grass/jungle)) //whyyyyyyy????? don't know, seriously...
				to_chat(user, SPAN_DANGER("Jungle terrain is too poor to be farmed. Find a flood plain."))
				return
			else if (istype(T, /turf/floor/dirt/burned))
				to_chat(user, SPAN_DANGER("This floor is burned! Wait for it to recover first."))
				return
			else if (istype(T, /turf/floor/dirt/jungledirt))
				to_chat(user, SPAN_DANGER("Jungle terrain is too poor to be farmed. Find a flood plain."))
				return
			else if (istype(T, /turf/floor/grass) && !istype(T, /turf/floor/grass/jungle))
				if (do_after(user, work_delay(user, 50, WORK_TILL, PL), user.loc))
					if (!T || T.weather_snow > 0)
						return
					ChangeTurf(/turf/floor/dirt)
					return
			else if (istype(T, /turf/floor/dirt) && !(istype(T, /turf/floor/dirt/ploughed)) && !(istype(T, /turf/floor/dirt/dust)))
				var/mob/living/human/H = user
				if (do_after(user, work_delay(H, 70, WORK_TILL, PL), user.loc))
					if (!T || T.weather_snow > 0)
						return
					if (istype(T, /turf/floor/dirt/flooded))
						T.till_into_field(/turf/floor/dirt/ploughed/flooded)
						if (ishuman(user))
							H.adaptStat("farming", 2)
						return
					else if (istype(T, /turf/floor/dirt/underground))
						to_chat(user, SPAN_DANGER("You can't plough this type of terrain."))
						return
					else
						T.till_into_field(/turf/floor/dirt/ploughed)
						if (ishuman(user))
							H.adaptStat("farming", 2)
							ruin_map_found_in_earth(user.loc, H) // ruin_maps.dm
						return

			else
				to_chat(user, SPAN_DANGER("You can't plough this type of terrain."))
				return

	else if (istype(C, /obj/item/weapon/covers))
		if (src == get_step(user, user.dir))
			C.attack_self(user)
		return


	var/decl/flooring/current_flooring = effective_flooring()
	if (current_flooring)
		if (istype(C, /obj/item/weapon/crowbar))
			if (broken || burnt)
				to_chat(user, SPAN_NOTICE("You remove the broken [current_flooring.descriptor]."))
				make_grass()
			else if (current_flooring.flags & TURF_IS_FRAGILE)
				to_chat(user, SPAN_NOTICE("You forcefully pry off the [current_flooring.descriptor], destroying them in the process."))
				make_grass()
			else if (current_flooring.flags & TURF_REMOVE_CROWBAR)
				to_chat(user, SPAN_NOTICE("You lever off the [current_flooring.descriptor]."))
				make_grass()
			else
				return
			playsound(src, 'sound/items/Crowbar.ogg', 80, TRUE)
			return
		else if (istype(C, /obj/item/weapon/hammer) && (current_flooring.flags & TURF_REMOVE_SCREWDRIVER))
			if (broken || burnt || src.z > 1)
				return
			to_chat(user, SPAN_NOTICE("You unscrew and remove the [current_flooring.descriptor]."))
			make_grass()
			playsound(src, 'sound/items/Screwdriver.ogg', 80, TRUE)
			return
		else if (istype(C, /obj/item/weapon/wrench) && (current_flooring.flags & TURF_REMOVE_WRENCH))
			if (src.z > 1)
				return
			to_chat(user, SPAN_NOTICE("You unwrench and remove the [current_flooring.descriptor]."))
			make_grass()
			playsound(src, 'sound/items/Ratchet.ogg', 80, TRUE)
			return
		else if (istype(C, /obj/item/weapon/material/shovel) && (current_flooring.flags & TURF_REMOVE_SHOVEL))
			to_chat(user, SPAN_NOTICE("You shovel off the [current_flooring.descriptor]."))
			make_grass()
			playsound(src, 'sound/items/Deconstruct.ogg', 80, TRUE)
			return
	else
		if (istype(C, /obj/item/stack))
			if (broken || burnt)
				to_chat(user, SPAN_WARNING("This section is too damaged to support anything. Use a welder to fix the damage."))
				return
			var/obj/item/stack/S = C
			var/decl/flooring/use_flooring
			for (var/flooring_type in flooring_types)
				var/decl/flooring/F = flooring_types[flooring_type]
				if (!F.build_type)
					continue
				if ((ispath(S.type, F.build_type) || ispath(S.build_type, F.build_type)) && ((S.type == F.build_type) || (S.build_type == F.build_type)))
					use_flooring = F
					break
			if (!use_flooring)
				return
			// Do we have enough?
			if (use_flooring.build_cost && S.amount < use_flooring.build_cost)
				to_chat(user, SPAN_WARNING("You require at least [use_flooring.build_cost] [S.name] to complete the [use_flooring.descriptor]."))
				return
			// Stay still and focus...
			if (use_flooring.build_time && !do_after(user, use_flooring.build_time, src))
				return
			if (effective_flooring() || !S || !user || !use_flooring)
				return
			if (S.use(use_flooring.build_cost))
				set_flooring(use_flooring)
				playsound(src, 'sound/items/Deconstruct.ogg', 80, TRUE)
				return
		// Repairs.
	return ..()

/turf/floor/mining/attackby(obj/item/C as obj, mob/user as mob)
	if (istype(C, /obj/item/weapon/material/pickaxe))
		var/mob/living/human/H = user
		if (istype(H))
			var/coop_key = coop_mining_site_key("mining_floor", src)
			if((src.mining_in_progress && !coop_mining_active(coop_key, src)) || !coop_mining_can_join(coop_key, H, src))
				if (coop_mining_has_actor(coop_key, H, src))
					to_chat(user, SPAN_WARNING("You are already trying to break the rocky floor with \the [C.name]."))
				return
			var/joining = coop_mining_active(coop_key, src)
			// Set mining_in_progress to TRUE to indicate the process has started.
			src.mining_in_progress = TRUE
			if (joining)
				user.visible_message(SPAN_NOTICE("[user] joins in to break the rocky floor with \the [C.name]."), SPAN_NOTICE("You join in to break the rocky floor faster with \the [C.name]."))
			else
				user.visible_message(SPAN_NOTICE("[user] starts to break the rocky floor with \the [C.name]."), SPAN_NOTICE("You start to break the rocky floor with \the [C.name]."))
			playsound(src,'sound/effects/pickaxe.ogg',100,1)
			var/timera = resource_power_delay(H, work_delay(H, 320, WORK_MINE, C), 6)
			var/datum/pickaxe_mining_action/coop/coop = coop_mining_join(coop_key, H, C, src, timera)
			var/done = do_after(user, timera, src, mining_context = coop)
			if (coop.finish_wait(done))
				var/obj/item/used_pick = coop.best_pickaxe(C)
				coop.reward_helpers("the rocky floor")
				coop.release()
				mining_proc(H, 0, used_pick)
				tool_apply_work_wear(C, 1, H)
				resource_work_finished(H) // weighted_stamina.dm
				src.mining_in_progress = FALSE // Reset the variable to FALSE after finishing the breaking process.
			else
				coop.release()
				if (!coop_mining_active(coop_key, src))
					src.mining_in_progress = FALSE // In case we abort mid-way.
			return ..(C, user)
	else if (istype(C, /obj/item/weapon/reagent_containers/glass/extraction_kit))
		var/mob/living/human/H = user
		if (istype(H))
			user.visible_message(SPAN_NOTICE("[user] assays \the [src] with \the [C.name]."), SPAN_NOTICE("You assay \the [src] with \the [C.name]."))
			if (do_after(user, 40, src))
				extracting_proc(H, C)
		else
			return ..(C, user)

// Both click and collision use this one paid mining action. Reserve BEFORE any
// spawn/yield; key repeat and movement substeps cannot queue another worker.
/mob/var/tmp/datum/pickaxe_mining_action/pickaxe_mining_action
/turf/var/tmp/datum/pickaxe_mining_action/pickaxe_mining_owner

/mob/living/human/proc/bump_mining_authority()
	return client && client.mob == src && client.canmove && client.moving

/mob/living/human/proc/held_mining_pickaxe()
	var/obj/item/weapon/material/pickaxe/P = get_active_hand()
	if (istype(P, /obj/item/weapon/material/pickaxe) && P.loc == src)
		return P
	P = get_inactive_hand()
	return istype(P, /obj/item/weapon/material/pickaxe) && P.loc == src ? P : null

/mob/living/human/proc/pickaxe_mining_ready()
	if (!isturf(loc) || (locate(/obj/structure/vehicleparts/frame) in loc))
		return FALSE
	return !gcDestroyed && !gc_destroyed && isturf(loc) && canmove && !incapacitated() && !restrained() && !lying && !prone && !resting && !sleeping && !buckled && !riding && !riding_mob && !using_drone && !control_object && !incorporeal_move && !using_object && !using_cannon && !football && !in_throw_mode

/mob/living/human/proc/try_bump_mining(atom/A)
	if (!istype(A, /turf/floor/dirt/underground) || !A.density || !bump_mining_authority() || world.time <= next_click)
		return FALSE
	var/obj/item/weapon/material/pickaxe/P = held_mining_pickaxe()
	if (!P)
		return FALSE
	var/turf/floor/dirt/underground/T = A
	if (!T.start_pickaxe_mining(src, P, TRUE))
		return FALSE
	halt_held_movement_toward(T)
	return TRUE

// A free-moving body stands on the tile under its centre and may bump a wall
// with its edge, so the wall need only be within a tile (get_dir follows pixel
// positions and can point past it).
/turf/proc/start_pickaxe_mining(mob/living/human/H, obj/item/P, from_bump = FALSE)
	if (!istype(H) || !istype(src, /turf/floor/dirt/underground) || !is_mineable || (mining_in_progress && !pickaxe_mining_owner) || (pickaxe_mining_owner && !pickaxe_mining_owner.coop_can_join(H)) || H.pickaxe_mining_action || !H.may_do_after || !H.pickaxe_mining_ready() || !H.canClick())
		return FALSE
	if (!istype(P, /obj/item/weapon/material/pickaxe) || P.loc != H || (H.l_hand != P && H.r_hand != P) || z != H.z || get_dist(H, src) > 1 || !Adjacent(H))
		return FALSE
	if (!isnum(P:usespeed) || P:usespeed <= 0 || H.getStatCoeff("strength") <= 0)
		return FALSE
	var/datum/pickaxe_mining_action/M = new
	M.actor = H
	M.wall = src
	M.tool = P
	M.origin = H.loc
	M.sx = H.step_x
	M.sy = H.step_y
	M.active_tool = H.get_active_hand() == P
	H.pickaxe_mining_action = M
	if (pickaxe_mining_owner)
		pickaxe_mining_owner.coop_add_worker(M)
	else
		M.coop_lead = M
		M.coop_crew = list(M)
		M.coop_last_tick = world.time
		pickaxe_mining_owner = M
		mining_in_progress = TRUE
	if (from_bump)
		H.next_click = world.time + 1
		spawn(0)
			M.perform()
	else
		M.perform()
	return TRUE

/datum/pickaxe_mining_action
	should_save = FALSE
	var/mob/living/human/actor
	var/turf/floor/dirt/underground/wall
	var/obj/item/tool
	var/atom/origin
	var/sx
	var/sy
	var/active_tool
	var/claimed = FALSE
	var/committed = FALSE
	var/wait_started = FALSE
	var/wait_workload = 0
	var/wait_repeat_lock = FALSE
	var/datum/progressbar/progressbar
	var/datum/resource_work_animation/work_animation
	var/datum/pickaxe_mining_action/coop_lead
	var/list/coop_crew
	var/coop_rate = 0
	var/coop_started_at = 0
	var/coop_contributed = 0
	var/coop_progress = 0
	var/coop_last_tick = 0
	var/coop_finished = FALSE
	var/datum/pickaxe_mining_action/coop_finisher
	var/coop_had_helpers = FALSE
	var/obj/item/coop_best_tool // holder

/// Returns the target atom this mining action works on.
/datum/pickaxe_mining_action/proc/coop_work_target()
	return wall

/// Overridden in cooperative_mining.dm to synchronize overhead and MFD progress bars.
/datum/pickaxe_mining_action/proc/sync_coop_progressbar(progress, start_time)
	return

/// Overridden in cooperative_mining.dm when candidate_tool upgrades the finishing pickaxe tier.
/datum/pickaxe_mining_action/proc/coop_pickaxe_upgrades(obj/item/candidate_tool, obj/item/current_tool)
	return FALSE

/// Overridden in cooperative_mining.dm to credit assisting miners on shared completion.
/datum/pickaxe_mining_action/proc/coop_on_assisted_finish(mob/living/human/finisher, target_label = "the rock")
	return

/// Returns TRUE when H is not already mining this wall and the wall has not committed.
/datum/pickaxe_mining_action/proc/coop_can_join(mob/living/human/H)
	if (!H || committed || coop_finished || actor == H)
		return FALSE
	if (islist(coop_crew))
		for (var/datum/pickaxe_mining_action/W in coop_crew)
			if (W && W.actor == H)
				return FALSE
	return TRUE

/// Attaches helper worker W to this lead mining action so their work rates combine.
/datum/pickaxe_mining_action/proc/coop_add_worker(datum/pickaxe_mining_action/W)
	if (!W)
		return
	coop_step()
	if (!islist(coop_crew))
		coop_crew = list(src)
	W.coop_lead = src
	W.coop_had_helpers = TRUE
	coop_had_helpers = TRUE
	coop_crew += W

/// Records this miner's solo duration as per-tick work rate 1 / duration.
/datum/pickaxe_mining_action/proc/coop_begin_wait(duration)
	coop_started_at = world.time
	coop_rate = (isnum(duration) && duration > 0) ? (1 / duration) : 1
	if (coop_lead && !coop_lead.coop_last_tick)
		coop_lead.coop_last_tick = world.time

/// Integrates shared mining progress across all valid miners on this target up to world.time.
/datum/pickaxe_mining_action/proc/coop_step(datum/pickaxe_mining_action/caller = null)
	if (committed || coop_finished)
		return
	if (!coop_last_tick)
		coop_last_tick = world.time
	if (world.time <= coop_last_tick)
		return
	var/dt = world.time - coop_last_tick
	coop_last_tick = world.time
	var/total_rate = 0
	if (islist(coop_crew))
		for (var/datum/pickaxe_mining_action/W in coop_crew)
			if (W && W.wait_started && W.coop_rate > 0 && W.physical_valid(W.actor, W.coop_work_target()))
				total_rate += W.coop_rate
				W.coop_contributed += dt * W.coop_rate
	if (total_rate <= 0)
		return
	coop_progress = min(1, coop_progress + dt * total_rate)
	// Only a miner whose own wait is running may finish. A step taken as someone
	// joins or leaves waits for the next miner to wake, so nobody is dropped first.
	if (coop_progress >= 0.999999 && caller)
		coop_progress = 1
		coop_finished = TRUE
		coop_finisher = caller

/// Marks this worker as the finisher when a solo or unassisted do_after ran to its full duration.
/datum/pickaxe_mining_action/proc/coop_note_natural_finish()
	if (coop_lead && !coop_lead.committed && !coop_lead.coop_finished)
		coop_lead.coop_progress = 1
		coop_lead.coop_finished = TRUE
		coop_lead.coop_finisher = src

/// Returns TRUE when shared cooperative progress reached 100% and elected this worker to commit.
/datum/pickaxe_mining_action/proc/coop_won()
	return coop_lead && !coop_lead.committed && coop_lead.coop_finished && coop_lead.coop_finisher == src

/// Drops crew members who stopped working since their last check. Call before committing, while physical_valid() still applies.
/datum/pickaxe_mining_action/proc/coop_seal_crew()
	var/datum/pickaxe_mining_action/lead = coop_lead
	if (!lead || !islist(lead.coop_crew))
		return
	for (var/datum/pickaxe_mining_action/W in lead.coop_crew.Copy())
		if (W != src && (!W.wait_started || W.coop_contributed <= 0 || !W.physical_valid(W.actor, W.coop_work_target())))
			lead.coop_crew -= W

/// Credits assisting miners, records any higher-tier pickaxe in the crew, and seals the session on commit.
/datum/pickaxe_mining_action/proc/coop_commit_crew()
	var/datum/pickaxe_mining_action/lead = coop_lead
	if (!lead)
		return
	lead.coop_finished = TRUE
	if (islist(lead.coop_crew))
		for (var/datum/pickaxe_mining_action/W in lead.coop_crew)
			if (!W || W == src)
				continue
			if (W.actor && W.tool && W.tool.loc == W.actor && !W.committed)
				if (coop_pickaxe_upgrades(W.tool, coop_best_tool || tool))
					coop_best_tool = W.tool
				W.coop_on_assisted_finish(actor, "the rock")
			W.committed = TRUE
	lead.committed = TRUE
	if (wall && wall.pickaxe_mining_owner == lead)
		wall.pickaxe_mining_owner = null
		wall.mining_in_progress = FALSE

/// Returns TRUE when this miner still satisfies physical position, hand, tool and target requirements.
/datum/pickaxe_mining_action/proc/physical_valid(mob/user, atom/target)
	return actor && user == actor && target == wall && wall && istype(wall, /turf/floor/dirt/underground) && locate(wall.x, wall.y, wall.z) == wall && wall.is_mineable && coop_lead && !coop_lead.committed && wall.pickaxe_mining_owner == coop_lead && islist(coop_lead.coop_crew) && (src in coop_lead.coop_crew) && wall.mining_in_progress && actor.pickaxe_mining_action == src && actor.pickaxe_mining_ready() && actor.loc == origin && actor.step_x == sx && actor.step_y == sy && tool && !tool.gcDestroyed && !tool.gc_destroyed && tool.loc == actor && (actor.l_hand == tool || actor.r_hand == tool) && (!active_tool || actor.get_active_hand() == tool) && wall.Adjacent(actor) && !committed

/datum/pickaxe_mining_action/proc/valid(mob/user, atom/target)
	if (!physical_valid(user, target))
		return FALSE
	var/datum/pickaxe_mining_action/lead = coop_lead
	if (wait_started)
		lead.coop_step(src)
		if (lead.coop_finished)
			return !lead.coop_had_helpers
		if (lead.coop_had_helpers)
			sync_coop_progressbar(lead.coop_progress, coop_started_at)
		return TRUE
	if (lead.coop_finished)
		return lead.coop_finisher == src
	return TRUE

/datum/pickaxe_mining_action/proc/claim(mob/user, atom/target)
	if (claimed || !valid(user, target))
		return FALSE
	claimed = TRUE
	return TRUE

/datum/pickaxe_mining_action/proc/release()
	if (work_animation)
		work_animation.stop()
		work_animation = null
	if (progressbar)
		qdel(progressbar)
		progressbar = null
	if (wait_started && actor && actor.pickaxe_mining_action == src)
		wait_started = FALSE
		if (wait_repeat_lock)
			wait_repeat_lock = FALSE
			actor.may_do_after = TRUE
		actor.survival_action_finished(wait_workload)
		wait_workload = 0
	if (actor && actor.pickaxe_mining_action == src)
		actor.pickaxe_mining_action = null
	var/datum/pickaxe_mining_action/lead = coop_lead
	if (lead && !committed && !lead.committed)
		lead.coop_step()
		if (islist(lead.coop_crew))
			lead.coop_crew -= src
		if (lead == src)
			var/datum/pickaxe_mining_action/next_lead = null
			if (islist(coop_crew))
				for (var/datum/pickaxe_mining_action/W in coop_crew)
					if (W && W != src && W.actor && !W.committed)
						next_lead = W
						break
			if (next_lead)
				next_lead.coop_crew = coop_crew
				next_lead.coop_progress = (coop_finisher == src) ? min(coop_progress, 0.999) : coop_progress
				next_lead.coop_last_tick = coop_last_tick
				next_lead.coop_finished = (coop_finisher == src) ? FALSE : coop_finished
				next_lead.coop_finisher = (coop_finisher == src) ? null : coop_finisher
				next_lead.coop_had_helpers = TRUE
				for (var/datum/pickaxe_mining_action/member in next_lead.coop_crew)
					if (member)
						member.coop_lead = next_lead
				if (wall && wall.pickaxe_mining_owner == src)
					wall.pickaxe_mining_owner = next_lead
			else if (wall && wall.pickaxe_mining_owner == src)
				wall.pickaxe_mining_owner = null
				wall.mining_in_progress = FALSE
		else if (lead.coop_finisher == src)
			lead.coop_finished = FALSE
			lead.coop_finisher = null
			lead.coop_progress = min(lead.coop_progress, 0.999)
	else if (wall && wall.pickaxe_mining_owner == src)
		wall.pickaxe_mining_owner = null
		wall.mining_in_progress = FALSE
	actor = null
	wall = null
	tool = null
	origin = null
	coop_lead = null
	coop_crew = null
	coop_finisher = null
	coop_best_tool = null

/datum/pickaxe_mining_action/proc/perform()
	try
		if (valid(actor, wall))
			if (coop_lead && coop_lead != src)
				actor.visible_message("<span class = 'notice'>[actor] joins in to break the rock with \the [tool.name].</span>", "<span class = 'notice'>You join in to break the rock faster with \the [tool.name].</span>")
			else
				actor.visible_message("<span class = 'notice'>[actor] starts to break the rock with \the [tool.name].</span>", "<span class = 'notice'>You start to break the rock with \the [tool.name].</span>")
			playsound(wall, 'sound/effects/pickaxe.ogg', 100, 1)
			var/duration = actor.hair_dusty_work_delay(work_delay(actor, 120, WORK_MINE, tool))
			duration = resource_power_delay(actor, duration, 6)
			coop_begin_wait(duration)
			work_animation = actor.prepare_resource_work_animation(tool, wall, duration)
			var/completed = do_after(actor, duration, wall, needhand = FALSE, mining_context = src)
			if (work_animation)
				work_animation.stop()
				work_animation = null
			if (completed)
				coop_note_natural_finish()
			else if (coop_won())
				completed = TRUE
			if (completed && valid(actor, wall))
				coop_seal_crew()
				committed = TRUE // Before mining_proc/collapse yields or replaces turf.
				coop_commit_crew()
				tool_apply_work_wear(tool, 1, actor)
				resource_work_finished(actor) // weighted_stamina.dm
				if (coop_best_tool)
					tool = coop_best_tool
				wall.collapse_check()
				if (wall && locate(wall.x, wall.y, wall.z) == wall)
					if (istype(wall, /turf/floor/dirt/underground/empty))
						var/turf/floor/dirt/underground/empty/E = wall
						E.mining_clear_debris()
					else
						wall.mining_proc(actor, 0, tool)
	catch (var/exception/mining_error)
		release()
		throw mining_error
	release()

/turf/proc/extracting_proc(var/mob/living/human/H, var/obj/item/weapon/reagent_containers/glass/extraction_kit/E)
	if (!H || !src || !E)
		return
	// Ground assay is purely diagnostic; purifying elements consumes mined ore, ash, brine or feedstock items.
	var/list/home = continent_home()
	var/area/A = get_area(src)
	var/climate_text = (A && A.climate) ? A.climate : "rocky"
	if (islist(home) && home.len)
		to_chat(H, SPAN_NOTICE("Assay of this [climate_text] ground shows traces of [english_list(home)]. Purify mined ore, ash, brine or feedstock lumps with \the [E]."))
	else
		to_chat(H, SPAN_NOTICE("Assay of this [climate_text] ground shows mixed rock dust. Purify mined ore, ash, brine or feedstock lumps with \the [E]."))

/turf/proc/change_the_turf()
	if (barren_world())
		ChangeTurf(barren_regolith_turf())
		is_mineable = FALSE
		return
	var/area/A = get_area(src)
	if(map.ID == MAP_NOMADS_DESERT)
		ChangeTurf(/turf/floor/dirt/dust)
	else if (A.climate == "jungle" || A.climate == "savanna")
		ChangeTurf(/turf/floor/dirt/jungledirt)
	else
		ChangeTurf(/turf/floor/dirt)
	is_mineable = FALSE

/proc/barren_mining_ore_table()
	var/static/list/table
	if (!table)
		table = list(
			/obj/item/stack/ore/iron = 7,
			/obj/item/stack/material/stone = 5,
			/obj/item/stack/ore/glass = 4,
			/obj/item/stack/ore/ice = 4,
			/obj/item/stack/ore/copper = 3,
			/obj/item/stack/ore/sulphur = 1,
		)
	return table

/turf/proc/mining_proc(var/mob/living/human/H = null, bulk_quarry = 0, obj/item/pickaxe = null)
	if (!src)
		return
	if (bulk_quarry)
		if (!quarry_blast_eligible(bulk_quarry) || persistence_admission_blocked())
			return
	else if (quarry_hardness() || (!is_mineable && !istype(src, /turf/floor/mining)))
		return
	if (barren_world() && !bulk_quarry)
		var/ore_path = pickweight(barren_mining_ore_table())
		var/obj/item/stack/mineral = new ore_path(src)
		mineral.amount = rand(3, 6)
		mineral.update_icon()
		if (H)
			to_chat(H, SPAN_NOTICE("You mine [mineral.amount] [mineral.name] from the bedrock."))
		change_the_turf()
		return
	var/turf/T = get_turf(src)
	var/area/area_above = null
	if (underground_added(z))
		area_above = get_area(locate(x, y, underground_surface_z()))
	else if (z == 1 && building_base_maxz() >= 2)
		area_above = get_area(get_turf(locate(x,y,z+1)))
	// Independent ore rolls use the old table's marginal rates, not its conditional
	// branch rates. Coal alone rises from 3% to 6%; see docs/mining-drop-balance.md.
	var/iron_chance = map.ordinal_age >= 1 ? 32 : 0
	var/zinc_chance = map.ordinal_age >= 1 ? 6 : 0 // Calamine, from the Classical age (cementation brass).
	var/fuel_chance = map.ordinal_age >= 2 && map.ID != MAP_ANTARCTICA ? 3 : 0
	var/legacy_remaining = 80 - iron_chance
	if (fuel_chance)
		legacy_remaining *= 0.75
	var/obj/item/used_pick = pickaxe ? pickaxe : (istype(H) ? H.held_mining_pickaxe() : null)
	var/u_depth = underground_depth_of(z)
	if (u_depth && map)
		u_depth = map.underground_true_depth(u_depth)
	var/uranium_unlocked = map.persistence ? (u_depth >= 2 && is_steel_or_better_pickaxe(used_pick)) : (map.ordinal_age >= 6)
	var/uranium_chance = is_mineable && uranium_unlocked ? legacy_remaining * 0.05 : 0
	legacy_remaining -= uranium_chance
	var/silver_chance = legacy_remaining * 0.05
	legacy_remaining -= silver_chance
	var/gold_chance = legacy_remaining * 0.02
	legacy_remaining -= gold_chance
	var/diamond_chance = legacy_remaining * 0.01
	legacy_remaining -= diamond_chance
	var/bauxite_chance = mining_bauxite_chance(area_above) // Aluminium ore, from the Industrial age (aluminium.dm).
	// Each continent's own resources (continent_resources.dm).
	var/copper_chance = 12 * continent_ore_factor("copper", src)
	var/tin_chance = 8 * continent_ore_factor("tin", src)
	iron_chance *= continent_ore_factor("iron", src)
	zinc_chance *= continent_ore_factor("zinc", src)
	var/coal_chance = 2 * fuel_chance * continent_ore_factor("coal", src)
	var/saltpeter_chance = fuel_chance * continent_ore_factor("saltpeter", src)
	var/sulphur_chance = fuel_chance * continent_ore_factor("sulphur", src)
	var/lead_chance = fuel_chance * continent_ore_factor("lead", src)
	uranium_chance *= continent_ore_factor("uranium", src)
	silver_chance *= continent_ore_factor("silver", src)
	gold_chance *= continent_ore_factor("gold", src)
	diamond_chance *= continent_ore_factor("diamond", src)
	bauxite_chance *= continent_ore_factor("bauxite", src)
	var/no_ore_chance = 100
	for (var/chance in list(copper_chance, tin_chance, iron_chance, zinc_chance, coal_chance, saltpeter_chance, sulphur_chance, lead_chance, uranium_chance, silver_chance, gold_chance, diamond_chance, bauxite_chance))
		no_ore_chance *= 1 - chance / 100
	var/found_ore = FALSE
	var/found_coal = FALSE
	var/list/rubble = bulk_quarry ? list() : null
	if (H)
		H.adaptStat("strength", 1) // One completed action, even with several ores.
	mining_flint_nodules(H, area_above) // Independent of the ore rolls; see flint_mining.dm.
	mining_gem_pocket(H) // Independent of the ore rolls; see gemstones.dm.
	mining_obsidian(H) // Independent of the ore rolls; see obsidian.dm.
	mining_cinnabar(H) // Independent of the ore rolls; see mercury.dm.
	mining_lode(H) // Independent of the ore rolls; see lode.dm.
	if (mining_alloy_ores(H, rubble)) // Nickel and cobalt, independent of the ore rolls; see alloy_steels.dm.
		found_ore = TRUE
	if (mining_feedstock_ores(H, rubble)) // Borax, rutile, wolframite, spodumene, fluorite; see feedstock_ores.dm.
		found_ore = TRUE
	mining_expedition_lode(H, rubble) // A land across the sea: its own ores and rare find; see land_resources.dm.
	if (prob(copper_chance))
		var/rolled_copper = rand(12,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_copper *= 2
		quarry_drop_ore(/obj/item/stack/ore/copper, rolled_copper, rubble)
		if (H)
			var/material/M = get_material_by_name("copper")
			var/ore_colour = M ? M.icon_colour : "#b87333"
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[ore_colour]><b>copper</font></b> ore!"))
		found_ore = TRUE
	if (prob(tin_chance))
		var/rolled_tin = rand(12,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_tin *= 2
		quarry_drop_ore(/obj/item/stack/ore/tin, rolled_tin, rubble)
		if (H)
			var/material/M = get_material_by_name("tin")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>tin</font></b> ore!"))
		found_ore = TRUE
	if (prob(iron_chance) && iron_chance)
		var/rolled_iron = rand(12,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_iron *= 2
		quarry_drop_ore(/obj/item/stack/ore/iron, rolled_iron, rubble)
		if (H)
			var/material/M = get_material_by_name("iron")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>iron</font></b> ore!"))
		found_ore = TRUE
	if (prob(zinc_chance) && zinc_chance)
		var/rolled_zinc = rand(12,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_zinc *= 2
		quarry_drop_ore(/obj/item/stack/ore/zinc, rolled_zinc, rubble)
		if (H)
			var/material/M = get_material_by_name("zinc")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>calamine</font></b> (zinc ore)!"))
		found_ore = TRUE
	if (prob(coal_chance) && coal_chance)
		var/rolled_coal = rand(24,32)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_coal *= 2
		quarry_drop_ore(/obj/item/stack/ore/coal, rolled_coal, rubble)
		if (H)
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=#A9A9A9><b>coal</font></b>!")) // no material
		found_ore = TRUE
		found_coal = TRUE
	mining_damp(H, area_above || istype(map, /obj/map_metadata/nomads/mine), found_coal) // Firedamp and blackdamp below ground; see mine_damp.dm.
	if (prob(saltpeter_chance) && saltpeter_chance)
		var/rolled_saltpeter = 8
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_saltpeter *= 2
		quarry_drop_ore(/obj/item/stack/ore/saltpeter, rolled_saltpeter, rubble)
		if (H)
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=#f3e781><b>saltpeter</font></b>!")) // no material
		found_ore = TRUE
	if (prob(sulphur_chance) && sulphur_chance)
		var/rolled_sulphur = 8
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_sulphur *= 2
		quarry_drop_ore(/obj/item/stack/ore/sulphur, rolled_sulphur, rubble)
		if (H)
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=#fffa78><b>sulphur</font></b>!")) // no material
		found_ore = TRUE
	if (prob(lead_chance) && lead_chance)
		var/rolled_lead = 8
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_lead *= 2
		quarry_drop_ore(/obj/item/stack/ore/lead, rolled_lead, rubble)
		if (H)
			var/material/M = get_material_by_name("lead")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>lead</font> ore</b>!"))
		found_ore = TRUE
	if (prob(uranium_chance) && uranium_chance)
		if (map.persistence && !uranium_miner_recognizes(H))
			new /obj/item/stack/ore/heavy_black_ore(src)
			if (H)
				to_chat(H, SPAN_NOTICE("You found a lump of heavy black ore."))
		else
			new /obj/item/stack/ore/uranium(src) // Retain one unit; no special-cave multiplier.
		found_ore = TRUE
	if (prob(silver_chance))
		var/rolled_silver = 4
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_silver *= 2
		quarry_drop_ore(/obj/item/stack/ore/silver, rolled_silver, rubble)
		if (H)
			var/material/M = get_material_by_name("silver")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>silver</font> ore</b>!"))
		found_ore = TRUE
	if (prob(gold_chance))
		var/rolled_gold = 4
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_gold *= 2
		quarry_drop_ore(/obj/item/stack/ore/gold, rolled_gold, rubble)
		if (H)
			var/material/M = get_material_by_name("gold")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>gold</font> ore</b>!"))
		found_ore = TRUE
	if (prob(diamond_chance))
		var/rolled_diamond = 4
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_diamond *= 2
		quarry_drop_ore(/obj/item/stack/ore/diamond, rolled_diamond, rubble)
		if (H)
			var/material/M = get_material_by_name("diamond")
			to_chat(H, SPAN_GREEN_BOLD("You found some raw <font color=[M.icon_colour]><b>diamonds</b></font>!"))
		found_ore = TRUE
	if (prob(bauxite_chance) && bauxite_chance)
		var/rolled_bauxite = rand(24,36)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			rolled_bauxite *= 2
		quarry_drop_ore(/obj/item/stack/ore/bauxite, rolled_bauxite, rubble)
		if (H)
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=#b5603a><b>bauxite</b></font> (aluminium ore)!"))
		found_ore = TRUE
	var/stone_type = ground_stone_type(src) // Sandstone in the desert; see desert_stone.dm.
	// Every ore find shares one rubble batch, rather than minting stone per ore.
	if (found_ore)
		note_field_work(H, "mining") // Natural Science field work (natural_science_work.dm).
		if (bulk_quarry)
			return quarry_open(stone_type, rand(8,12), rubble)
		var/obj/item/stack/material/bonusstone = new stone_type(src, 1, FALSE)
		bonusstone.amount = rand(8,12)
		bonusstone.update_icon()
		if (H)
			to_chat(H, SPAN_NOTICE("Some loose [bonusstone.default_type] breaks away with it."))
		change_the_turf()
		return
	// Independent rolls leave more ore-free walls. Admit the old geology table
	// only often enough to retain its original fossil/marble/obsidian rates;
	// remaining ore-free walls give ordinary stone.
	var/geology_allowed = prob(100 * legacy_remaining / no_ore_chance)
	if (geology_allowed && istype(T, /turf/floor/dirt/underground/icy))
		if (prob(2))
			var/obj/item/stack/material/fossil/mineral = new/obj/item/stack/material/fossil(src)
			mineral.amount = 1
			if (istype(get_area(src), /area/caribbean/void/caves/special))
				new/obj/item/stack/material/fossil(src)
			if (H)
				var/material/M = get_material_by_name("bone")
				to_chat(H, SPAN_GREEN_BOLD("You found a <font color=[M.icon_colour]><b>fossil</font></b>!"))
			if (bulk_quarry)
				return quarry_open(stone_type, rand(8,12), rubble)
			change_the_turf()
			return
	if(geology_allowed && (istype(T, /turf/floor/dirt/underground/sandy) || (area_above && area_above.climate == "desert")))
		if (bulk_quarry)
			return quarry_open(/obj/item/stack/material/sandstone, rand(16,24), rubble)
		var/obj/item/stack/material/sandstone/mineral = new/obj/item/stack/material/sandstone(src)
		mineral.amount = rand(16,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			mineral.amount *= 2
		if (H)
			var/material/M = get_material_by_name("sandstone")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>sandstone</font> rocks</b>!"))
		change_the_turf()
		return
	if(geology_allowed && (prob(20) && (map.ID != MAP_NOMADS_PANGEA && map.ID != MAP_NOMADS_CONTINENTAL && map.ID != MAP_NOMADS_NEW_WORLD && map.ID != MAP_NOMADS_MEDITERRANEAN && map.ID != MAP_GULAG13 && map.ID != MAP_BAGNE13 && map.ID != MAP_RIVER_KWAI) && map.ordinal_age >=1))
		if (bulk_quarry)
			return quarry_open(/obj/item/stack/material/marble, rand(16,24), rubble)
		var/obj/item/stack/material/marble/mineral = new/obj/item/stack/material/marble(src)
		var/obj/item/stack/material/bonusstone = new stone_type(src, 1, FALSE)
		bonusstone.amount = rand(8,12)
		bonusstone.update_icon()
		mineral.amount = rand(16,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			mineral.amount *= 2
		if (H)
			var/material/M = get_material_by_name("marble")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>marble</font> rocks</b>!"))
		change_the_turf()
		return
	else if(geology_allowed && prob(20) && map.ordinal_age >= 1 && (map.ID == MAP_NOMADS_PANGEA || map.ID == MAP_NOMADS_CONTINENTAL || map.ID == MAP_NOMADS_NEW_WORLD || map.ID == MAP_NOMADS_MEDITERRANEAN) && area_above && (area_above.climate == "temperate" || area_above.climate == "semiarid"))
		if (bulk_quarry)
			return quarry_open(/obj/item/stack/material/marble, rand(16,24), rubble)
		var/obj/item/stack/material/marble/mineral = new/obj/item/stack/material/marble(src)
		mineral.amount = rand(16,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			mineral.amount *= 2
		if (H)
			var/material/M = get_material_by_name("marble")
			to_chat(H, SPAN_GREEN_BOLD("You found some <font color=[M.icon_colour]><b>marble</font> rocks</b>!"))
		change_the_turf()
		return
	else
		if (bulk_quarry)
			return quarry_open(stone_type, rand(16,24), rubble)
		var/obj/item/stack/material/mineral = new stone_type(src, 1, FALSE)
		mineral.amount = rand(16,24)
		if (istype(get_area(src), /area/caribbean/void/caves/special))
			mineral.amount *= 2
		if (H)
			var/material/M = get_material_by_name(mineral.default_type)
			to_chat(H, SPAN_GREEN_BOLD("You found some usable <font color=[M.icon_colour]><b>[M.name]</font> rocks</b>!"))
			ruin_map_found_in_rock(src, H) // now and then an old map to a buried ruin (ruin_maps.dm)
	change_the_turf()
	return


/turf/floor/dirt/underground/attack_hand(mob/user)
	if (istype(src, /turf/floor/dirt/underground) && ishuman(user))
		var/turf/floor/dirt/underground/U = src
		var/mob/living/human/H = user
		if (H.ant && H.a_intent == I_GRAB && !quarry_hardness())
			if(src.mining_in_progress)
				to_chat(user, SPAN_WARNING("You are already trying to break the rocky floor."))
				return
			src.mining_in_progress = TRUE
			visible_message(SPAN_NOTICE("[user] starts to break the rock with their hands..."), SPAN_NOTICE("You start to break the rock with the your hands..."))
			playsound(src,'sound/effects/pickaxe.ogg',100,1)
			if (!do_after(user, (320/(H.getStatCoeff("strength"))/1.5)))
				src.mining_in_progress = FALSE // In case we abort mid-way.
				return
			U.collapse_check()
			if (istype(src, /turf/floor/dirt/underground/empty))
				var/turf/floor/dirt/underground/empty/T = src
				T.mining_clear_debris()
			else if (!istype(src, /turf/floor/dirt/underground/empty))
				mining_proc(H)
				src.mining_in_progress = FALSE // Reset the mining_in_progress variable after the process has finished.
			return TRUE
		else
			..()
	else
		..()

/turf/floor/attack_hand(mob/user)
	if (!istype(src, /turf/floor/dirt/underground) && !istype(src, /turf/floor/dirt/underground/empty) && ishuman(user))
		var/turf/floor/T = src
		var/snow_generation = T.snowfall_ground_generation
		var/generated_source = T.weather_snow > 0
		var/mob/living/human/H = user
		if (H.ant && H.a_intent == I_GRAB)
			if (H.shoveling)
				return ..()
			if (T.has_snow_cover() && istype(H))
				if (T.snow_units(generated_source) <= 0)
					to_chat(user, SPAN_NOTICE("All the loose snow has been shoveled out of this spot already."))
					return
				H.shoveling = TRUE
				user.visible_message("<span class = 'notice'>[user] starts to collect snow into a pile.</span>", "<span class = 'notice'>You start to collect snow into a pile.</span>")
				playsound(src,'sound/effects/shovelling.ogg',100,1)
				if (!do_after(user, rand(25,30)))
					H.shoveling = FALSE
					return
				H.shoveling = FALSE
				if (!T.take_snow(snow_generation, generated_source))
					return
				user.visible_message("<span class = 'notice'>[user] collects the snow into a pile.</span>", "<span class = 'notice'>You collect the snow into a pile.</span>")
				H.adaptStat("strength", 1)
				new /obj/item/weapon/snowwall(T)
				if (T.snow_units(generated_source) <= 0)
					if (istype(T, /turf/floor/winter/grass))
						T.ChangeTurf(/turf/floor/grass)
					else if (istype(T, /turf/floor/dirt/winter))
						T.ChangeTurf(/turf/floor/dirt)

			else if (istype(T, /turf/floor/dirt) && istype(H) && !H.shoveling)
				if (T.available_dirt > 0)
					H.shoveling = TRUE
					user.visible_message("<span class = 'notice'>[user] starts to collect dirt into a pile.</span>", "<span class = 'notice'>You start to collect dirt into a pile.</span>")
					playsound(src,'sound/effects/shovelling.ogg',100,1)
					if (do_after(user, rand(25,30)))
						if (!T || T.available_dirt <= 0) // someone else took the last dirt during the wait
							H.shoveling = FALSE
							return
						user.visible_message("<span class = 'notice'>[user] collects the dirt into a pile.</span>", "<span class = 'notice'>You collect the dirt into a pile.</span>")
						H.shoveling = FALSE
						H.adaptStat("strength", 1)
						T.available_dirt -= 1
						new /obj/item/weapon/barrier(T)
						ruin_map_found_in_earth(T, H) // ruin_maps.dm
					else
						H.shoveling = FALSE
				else
					to_chat(user, "<span class='notice'>All the loose dirt has been shoveled out of this spot already.</span>")
			else if (istype(T, /turf/floor/beach/sand) && istype(H) && !H.shoveling)
				if (T.available_sand > 0)
					H.shoveling = TRUE
					user.visible_message("<span class = 'notice'>[user] starts to collect sand into a pile.</span>", "<span class = 'notice'>You start to collect sand into a pile.</span>")
					playsound(src,'sound/effects/shovelling.ogg',100,1)
					if (do_after(user, rand(45,60)))
						if (!T || T.available_sand <= 0) // someone else took the last sand during the wait
							H.shoveling = FALSE
							return
						user.visible_message("<span class = 'notice'>[user] collects the sand into a pile.</span>", "<span class = 'notice'>You collect the sand into a pile.</span>")
						H.shoveling = FALSE
						H.adaptStat("strength", 1)
						T.available_sand -= 1
						new /obj/item/stack/ore/glass(T)
						H.arcane_dug_sand(T) // arcane_materials.dm: storm glass
					else
						H.shoveling = FALSE
			else
				..()
		else
			..()
	else
		..()

/turf/floor/verb/Dig()
	set category = null
	set src in range(1)

	var/mob/living/human/user

	if (ishuman(usr))
		user = usr
	else
		return
	var/turf/floor/TO = get_turf(src)
	if (user.ant && dug_underground_tunnel(user))
		return
	if (TO && user.ant && (TO.is_diggable) && !(locate(/obj/structure/multiz/) in user.loc)) // any storey: a tunnel takes the whole tile
		var/below_z = multiz_level_below(user.z)
		if (!below_z)
			var/above_z = multiz_level_above(user.z)
			if (!above_z)
				to_chat(user, SPAN_NOTICE("You can't dig a tunnel here, there is no level to dig to."))
				return
			var/turf/TB = locate(user.x,user.y,above_z)
			for (var/obj/OB in TB) // any storey: the tile is on the level above
				if (istype(OB, /obj/covers) || OB.density == TRUE || istype(OB, /obj/structure/multiz) || istype(OB, /obj/structure/rails))
					to_chat(user, SPAN_NOTICE("You can't dig up here, there is something blocking the way!"))
					return
			if (istype(TB, /turf/floor/beach/water) || istype(TB, /turf/floor/lava))
				to_chat(user, SPAN_NOTICE("You can't dig down here, there is something blocking the way!"))
				return
			if ((istype(TB, /turf/floor/beach) && !istype(TB, /turf/floor/beach/sand)) || istype(TB, /turf/floor/plating) || istype(TB, /turf/floor/broken_floor) ||istype(TB, /turf/floor/mining) ||istype(TB, /turf/floor/ship) ||istype(TB, /turf/floor/wood) ||istype(TB, /turf/floor/wood_broken) ||!istype(TB, /turf/floor))
				to_chat(user, SPAN_NOTICE("You can't dig up on that type of floor!"))
				return
			var/digging_tunnel_time = 400
			digging_tunnel_time /= user.getStatCoeff("strength")
			digging_tunnel_time /= (user.getStatCoeff("crafting") * user.getStatCoeff("crafting"))
			user.visible_message("<span class='danger'>[user] starts digging a tunnel entrance!</span>", "<span class='danger'>You start digging a tunnel entrance.</span>")
			if (do_after(user, digging_tunnel_time, user.loc))
				if (!TB.is_diggable || (locate(/obj/structure/multiz) in user.loc) || (locate(/obj/structure/multiz) in TB)) // any storey: a tunnel takes the whole tile
					return // another digger finished this entrance during the wait
				new/obj/structure/multiz/ladder/ww2/tunneltop/pit(TB)
				user.visible_message("<span class='danger'>[user] finishes digging the tunnel entrance.</span>", "<span class='danger'>You finish digging the tunnel entrance.</span>")
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 1)
					H.adaptStat("strength", 1)
			return
		else
			if (turf_is_above_ground(get_turf(user)))
				to_chat(user, SPAN_NOTICE("You can't dig a tunnel here, there is no earth below."))
				return
			var/digging_tunnel_time = 200
			digging_tunnel_time /= user.getStatCoeff("strength")
			digging_tunnel_time /= (user.getStatCoeff("crafting") * user.getStatCoeff("crafting"))
			user.visible_message("<span class='danger'>[user] starts digging a tunnel entrance!</span>", "<span class='danger'>You start digging a tunnel entrance.</span>")
			if (do_after(user, digging_tunnel_time, user.loc))
				var/turf/below = locate(user.x, user.y, below_z)
				if (!TO.is_diggable || (locate(/obj/structure/multiz) in user.loc) || (below && (locate(/obj/structure/multiz) in below))) // any storey: a tunnel takes the whole tile
					return // another digger finished this entrance during the wait
				new/obj/structure/multiz/ladder/ww2/tunneltop/pit(user.loc)
				var/turf/BL = get_turf(locate(user.x, user.y, below_z))
				if (istype(BL, /turf/floor/dirt/underground))
					BL.ChangeTurf(/turf/floor/dirt)
				user.visible_message("<span class='danger'>[user] finishes digging the tunnel entrance.</span>", "<span class='danger'>You finish digging the tunnel entrance.</span>")
				if (ishuman(user))
					var/mob/living/human/H = user
					H.adaptStat("crafting", 1)
					H.adaptStat("strength", 1)
			return
	else if (locate(/obj/structure/multiz/) in user.loc) // any storey: a tunnel takes the whole tile
		to_chat(user, "<span class='warning'>There already is something here.</span>")
		return
	else if (!TO.is_diggable)
		to_chat(user, "<span class='warning'>You cannot dig a hole here!</span>")
		return

/turf/floor/beach/water/attack_hand(var/mob/living/human/H)
	if (!ishuman(H))
		return
	if (H.a_intent == I_GRAB)
		if (!is_liquid_water(src))
			to_chat(H, SPAN_WARNING("The water is frozen. Break the ice first."))
			return
		if (salty)
			to_chat(H, SPAN_WARNING("It's probably not a good idea to drink saltwater."))
			return
		to_chat(H, SPAN_NOTICE("You start drinking some water from the ground..."))
		var/source_x = x
		var/source_y = y
		var/source_z = z
		var/kneel = H.body_motion_kneel(src, 50, BODY_MOTION_FULL)
		var/drank = do_after(H,50,src)
		if (kneel)
			H.body_motion_stop(kneel, 3)
		var/turf/current = locate(source_x, source_y, source_z)
		if (!drank || current != src || !is_liquid_water(current))
			return
		var/watertype = "water"
		if (radiation > 0)
			watertype = "irradiated_water"
		if (watertype == "irradiated_water")
			H.rad_act(5)
		else
			H.catch_dirty_water_illness(water_germ_level()*15)
			river_mercury_drink(H, src) // amalgam.dm
		if (H.water < 0)
			H.water += rand(40,50)
		H.water += 75
		H.bladder += 25
		to_chat(H, SPAN_NOTICE("You drink some water from \the [src]."))
		playsound(H.loc, "drink", rand(10, 50), TRUE)
		return
	else
		..()
