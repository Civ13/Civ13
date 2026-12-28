/////////////////////////////////////////////////
////////////////////PEMMICAN/////////////////////
/////////////////////////////////////////////////
/obj/item/weapon/reagent_containers/food/snacks/pemmican
	name = "Pemmican"
	desc = "A paste of dried meat mixed with melted fat."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "pemmican"
	center_of_mass = list("x"=17, "y"=18)
	nutriment_amt = 6
	nutriment_desc = list("salt" = 3, "animal fat" = 2, "meat" = 2)
	non_vegetarian = TRUE
	decay = 180*900 //50% more than the dried meat
	satisfaction = 4 //double than the dried meat
	New()
		..()
		pixel_x = rand(-8, 8)
		pixel_y = rand(-8, 8)
		bitesize = 2

/obj/item/weapon/reagent_containers/food/snacks/driedmeat/minced_driedmeat //Dried meat, basically
	name = "minced dried meat"
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "minced_driedmeat"

/obj/item/weapon/reagent_containers/food/snacks/driedmeat/minced_driedmeat/attack_self(mob/user)
	if (istype(user.l_hand, /obj/item/weapon/reagent_containers/glass) || istype(user.r_hand, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/G
		if(istype(user.l_hand, /obj/item/weapon/reagent_containers/glass))
			G  = user.l_hand
		else
			G  = user.r_hand
		if (!G.is_open_container())
			to_chat(user, SPAN_WARNING("Take the lid off \the [G] first."))
			return
		if (G.reagents.get_reagent_amount("fat_oil") >= 5)
			if(do_after(user, 90))
				// The lid, the container or the oil may have changed during the wait.
				if (!G.is_open_container() || (G != user.l_hand && G != user.r_hand) || G.reagents.get_reagent_amount("fat_oil") < 5)
					return
				user.visible_message(SPAN_NOTICE("[user.name] pours the [src.name] into the [G.name], mixing it."), SPAN_NOTICE("You pour the [src.name] into \the [G.name], mixing it."))
				G.reagents.remove_reagent("fat_oil", 5)
				new/obj/item/weapon/reagent_containers/food/snacks/pemmican(user.loc)
				qdel(src)
				return
	else
		return ..()

/////////////////////////////////////////////////
                 ///PIGLEGS///
/////////////////////////////////////////////////

// A ham is food by its parent, so it ages, rots and keeps in the cold like other
// raw meat (food.dm); its path stays as it was for saved worlds.
/obj/item/weapon/pigleg
	parent_type = /obj/item/weapon/reagent_containers/food
	name = "raw ham"
	desc = "A raw, bloody pork leg."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "bloody_ham"
	force = WEAPON_FORCE_WEAK+5
	flags = FALSE
	throw_range = 2
	w_class = ITEM_SIZE_LARGE
	flammable = TRUE
	secondary_action = FALSE
	raw = TRUE
	decay = 15*600
	rots = TRUE
	rotten_icon_state = "rotten_ham"
	var/bloody = TRUE
	var/ready = FALSE
	var/salted = FALSE
	var/slices = 5

/obj/item/weapon/pigleg/bloodless
	bloody = FALSE
	name = "bloodless raw ham"
	desc = "A raw, bloodless pork leg."
	icon_state = "no_blood_ham"

/obj/item/weapon/pigleg/salted
	bloody = FALSE
	name = "salted ham"
	desc = "A salted, but not dried, pork leg."
	icon_state = "salted_ham"
	salted = TRUE
	decay = 0 // salt keeps it
	rots = FALSE

/obj/item/weapon/pigleg/salted/dried
	name = "dried ham"
	desc = "A dried, ready-to-eat ham. Delicious!"
	icon_state = "dried_ham"
	raw = FALSE
	ready = TRUE

/obj/item/weapon/pigleg/salted/dried/packaged
	name = "packaged ham"
	desc = "A dried, ready-to-eat ham, wrapped in a protective case. Delicious!"
	icon_state = "labeled_ham"

/obj/item/weapon/pigleg/examine(mob/user, distance = -1)
	. = ..(user, distance)
	if (decay > 0 && food_frozen()) // food_temperature.dm
		to_chat(user, SPAN_NOTICE("It is frozen hard."))
	if (rotten && isturf(loc))
		to_chat(user, SPAN_WARNING("Flies buzz around it."))

/obj/item/weapon/pigleg/smell_description()
	return rotten ? "rotting meat" : (ready ? "cured pork" : "pork")

/obj/item/weapon/pigleg/attackby(var/obj/item/W as obj, var/mob/living/human/user as mob)
	if (slices<=0)
		qdel(src)
	if (is_tool(W, TOOL_KNIFE) && slices>0 && ready)
		to_chat(user, SPAN_NOTICE("You carefully cut a thin ham slice from the ham."))
		slices--
		new/obj/item/weapon/reagent_containers/food/snacks/curedham(user.loc)
		if (slices<=0)
			qdel(src)
		return
	else if (is_tool(W, TOOL_HAMMER) && bloody && !rotten)
		to_chat(user, SPAN_NOTICE("You start beating the ham with the hammer..."))
		if (do_after(user, 100, src))
			if (QDELETED(src))
				return
			if (rotten)
				to_chat(user, SPAN_WARNING("The ham has spoiled."))
				return
			to_chat(user, SPAN_NOTICE("You finish beating the ham with the hammer, removing the blood."))
			bloody = FALSE
			name = "bloodless raw ham"
			desc = "A raw, bloodless pork leg."
			icon_state = "no_blood_ham"
			return
	..()

/////////////////////////////////////////////////
           ///SALTING CONTAINER///
/////////////////////////////////////////////////

/obj/structure/salting_container
	name = "salting container"
	desc = "A wood container, used to salt foods for preservation."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "salting_container"
	flammable = TRUE
	anchored = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/producttype = null
	var/producttype_name = "ham"
	var/max_capacity = 3
	var/saltamount = 0
	var/salting = FALSE

/obj/item/weapon/reagent_containers/food/snacks/curedham
	name = "cured ham slice"
	desc = "Delicious Iberian-style jamon."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "ham_ready_to_eat"
	trash = null
	filling_color = null
	nutriment_desc = list("cured meat" = 4)
	decay = 0 // cured meat keeps
	satisfaction = 10
	nutriment_amt = 2
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 4)
		bitesize = 2

/// Returns TRUE when item W is meat that has gone rotten.
/proc/is_rotten_meat(obj/item/W)
	if (istype(W, /obj/item/weapon/chicken_carcass))
		var/obj/item/weapon/chicken_carcass/C = W
		return C.rotten
	var/obj/item/weapon/reagent_containers/food/F = W
	return istype(F) && F.rotten

/// Throws out food that rotted before the salt went in, and frees the container when nothing is left.
/obj/structure/salting_container/proc/discard_spoiled()
	for (var/obj/item/I in contents)
		if (is_rotten_meat(I))
			I.forceMove(get_turf(src))
			visible_message(SPAN_WARNING("\The [I] falls out of \the [src]."))
	if (contents.len)
		icon_state = "salting_container_[producttype_name]_[contents.len]"
	else
		producttype = null
		icon_state = "salting_container"

/obj/structure/salting_container/attackby(var/obj/item/W as obj, var/mob/living/human/user as mob)
	if (salting)
		to_chat(user, SPAN_WARNING("The salting container is full!"))
		return
	discard_spoiled()
	if (is_rotten_meat(W))
		to_chat(user, SPAN_WARNING("\The [W] is too spoiled to preserve."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers/food/condiment/saltpile) && contents.len <= max_capacity)
		if(!contents.len)
			to_chat(user, SPAN_WARNING("Add some product first!"))
			return
		if (saltamount < 30)
			var/salt_added = min(30 - saltamount, W.reagents.get_reagent_amount("sodiumchloride"))
			if (salt_added <= 0 || !W.reagents.remove_reagent("sodiumchloride", salt_added, TRUE))
				return
			saltamount += salt_added
			user.visible_message(SPAN_NOTICE("[user] adds salt to the container."), "You add [salt_added] units of salt to the container.")
			if (saltamount >= 30)
				visible_message(SPAN_WARNING("The salting container is now full."))
				icon_state = "salting_container_processing"
				salting = TRUE
				salting()
			return
	if (!producttype && !contents.len)
		if (istype(W, /obj/item/weapon/pigleg))
			user.drop_from_inventory(W, src, FALSE)
			W.forceMove(src)
			max_capacity = 3
			producttype = W.type
			producttype_name = "ham"
			user.visible_message(SPAN_NOTICE("[user] adds \the [W] to the salting container"), SPAN_NOTICE("You add \the [W] to the salting container."))
			icon_state = "salting_container_[producttype_name]_[contents.len]"
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod))
			user.drop_from_inventory(W, src, FALSE)
			W.forceMove(src)
			max_capacity = 3
			producttype = W.type
			producttype_name = "cod"
			user.visible_message(SPAN_NOTICE("[user] adds \the [W] to the salting container"), SPAN_NOTICE("You add \the [W] to the salting container."))
			icon_state = "salting_container_[producttype_name]_[contents.len]"
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/sausage))
			user.drop_from_inventory(W, src, FALSE)
			W.forceMove(src)
			max_capacity = 5
			producttype = W.type
			producttype_name = "sausage"
			user.visible_message(SPAN_NOTICE("[user] adds \the [W] to the salting container"), SPAN_NOTICE("You add \the [W] to the salting container."))
			icon_state = "salting_container_[producttype_name]_[contents.len]"
			return
	else if (producttype == W.type && contents.len < max_capacity && !salting)
		user.drop_from_inventory(W, src, FALSE)
		W.forceMove(src)
		user.visible_message(SPAN_NOTICE("[user] adds \the [W] to the salting container"), SPAN_NOTICE("You add \the [W] to the salting container."))
		icon_state = "salting_container_[producttype_name]_[contents.len]"
		return
	else if (producttype == W.type && contents.len >= max_capacity)
		to_chat(user, SPAN_WARNING("You can't add any more of \the [W] to the container."))
		return
	else if (producttype != W.type)
		to_chat(user, SPAN_WARNING("You can't add a different product!"))
		return
	else
		..()

/// Runs the salting timer, after which the product inside the container finishes salting.
/obj/structure/salting_container/proc/salting()
	spawn(rand(2900,3600))
		salting = FALSE
		icon_state = "salting_container"
		switch(contents.len)
			if(1)
				visible_message(SPAN_NOTICE("The product inside the salting container swells up and fully salts."))
			else
				visible_message(SPAN_NOTICE("The products in the salting container swell up and fully salt."))
		saltamount = 0 // TODO: RE-work the system to remove intervals of '10' depending on how much product is loaded, and then attack_hand() to begin the salting process, time to salt would depend by product.
		var/amt = contents.len
		for (var/obj/item/I in contents)
			qdel(I)	// Clear the contents list.
		for(var/i = 1 to amt)
			if(producttype_name == "ham")
				new /obj/item/weapon/pigleg/salted(loc)
			else if(producttype_name == "cod")
				new /obj/item/weapon/reagent_containers/food/snacks/rawfish/cod/salted(loc)
			else if(producttype_name == "sausage")
				new /obj/item/weapon/reagent_containers/food/snacks/sausage/salted(loc)
		producttype = null // Reset the product type variable to allow the next cycle of salting.

// The completion callback is not saved, so a batch restored mid-salting starts one
// full interval again instead of trapping its food forever (#6446).
/obj/structure/salting_container/after_load()
	..()
	if (salting)
		salting()

///////////////////////////////LARGE/DEHYDRATOR///////////////////////////////
/obj/structure/drying_rack
	name = "drying rack"
	desc = "A large iron drying rack, used to dry hams and other food products."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "drying_rack"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/producttype = null
	var/producttype_name = "ham"
	var/filled = 0
	var/max_capacity = 3
	var/drying = FALSE
	var/gelatin_drying = FALSE
	var/gelatin_batch_id = 0

/obj/structure/drying_rack/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (is_tool(W, TOOL_WRENCH))
		return ..()
	if(istype(W, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/container = W
		if(!container.is_open_container())
			to_chat(H, SPAN_WARNING("Open \the [container] first."))
			return
		if(load_gelatin(container))
			to_chat(H, SPAN_NOTICE("You spread gelatin on the rack to dry."))
		else
			to_chat(H, SPAN_WARNING("The rack must be empty and the container must hold five units of gelatin or gelatin foam."))
		return
	if (filled >= max_capacity)
		to_chat(H, SPAN_WARNING("\The [src] is full!"))
		return
	if (filled == 0 || istype(W, producttype))
		if (istype(W, /obj/item/weapon/pigleg) && filled < max_capacity)
			var/obj/item/weapon/pigleg/P = W
			if (P.salted && !P.bloody && !P.ready)
				max_capacity = 3
				H.visible_message(
					"<span class='notice'>You can see how [H.name] hangs \the [W.name] to dry.</span>",
					"<span class='notice'>You hang \the [W.name] to dry.")
				producttype_name = "ham"
				producttype = /obj/item/weapon/pigleg
				filled += 1
				icon_state = "drying_rack_[producttype_name]_[filled]"
				qdel(W)
				dry_obj(producttype)
				return
		if (is_dryable_sausage(W))
			max_capacity = 5
			H.visible_message(
				"<span class='notice'>You can see how [H.name] hangs \the [W.name] to dry.</span>",
				"<span class='notice'>You hang \the [W.name] to dry.")
			producttype_name = "salami"
			producttype = /obj/item/weapon/reagent_containers/food/snacks/sausage/salted
			filled += 1
			icon_state = "drying_rack_[producttype_name]_[filled]"
			qdel(W)
			dry_obj(producttype)
			return
	else if (!istype(W, producttype) && filled > 0)
		to_chat(H, SPAN_WARNING("You can't dry this at the same time as \the [producttype_name]."))
		return
	else if (filled == 0)
		if (istype(W, /obj/item/weapon/pigleg))
			var/obj/item/weapon/pigleg/P = W
			if (P.salted && !P.bloody && !P.ready)
				max_capacity = 3
				H.visible_message(
					"<span class='notice'>You can see how [H.name] hangs \the [W.name] to dry.</span>",
					"<span class='notice'>You hang \the [W.name] to dry.")
				producttype_name = "ham"
				producttype = /obj/item/weapon/pigleg
				filled += 1
				icon_state = "drying_rack_[producttype_name]_[filled]"
				qdel(W)
				dry_obj(producttype)
				return
		if (is_dryable_sausage(W))
			max_capacity = 5
			H.visible_message(
				"<span class='notice'>You can see how [H.name] hangs \the [W.name] to dry.</span>",
				"<span class='notice'>You hang \the [W.name] to dry.")
			producttype_name = "salami"
			producttype = /obj/item/weapon/reagent_containers/food/snacks/sausage/salted
			filled += 1
			icon_state = "drying_rack_[producttype_name]_[filled]"
			qdel(W)
			dry_obj(producttype)
			return
// One paid batch occupies the rack until its callback completes.
/// Loads gelatin from container into the rack to dry. Returns FALSE if the rack or container cannot take it.
/obj/structure/drying_rack/proc/load_gelatin(obj/item/weapon/reagent_containers/glass/container)
	if(gcDestroyed || gc_destroyed || !isturf(loc) || filled || gelatin_drying || !container || container.gcDestroyed || container.gc_destroyed || !container.reagents || !container.is_open_container())
		return FALSE
	var/feedstock = container.reagents.has_reagent("gelatin", 5) ? "gelatin" : (container.reagents.has_reagent("gelatin_foam", 5) ? "gelatin_foam" : null)
	if(!feedstock)
		return FALSE
	container.reagents.remove_reagent(feedstock, 5)
	filled = 1
	gelatin_drying = TRUE
	var/batch_id = ++gelatin_batch_id
	producttype = /obj/item/weapon/reagent_containers/glass
	producttype_name = "gelatin"
	spawn(1500)
		finish_gelatin(batch_id)
	return TRUE

// A loaded rack resumes a paid batch; old callbacks cannot finish the new cycle.
/obj/structure/drying_rack/after_load()
	..()
	if(gelatin_drying && filled == 1 && producttype == /obj/item/weapon/reagent_containers/glass)
		var/batch_id = ++gelatin_batch_id
		spawn(1500)
			finish_gelatin(batch_id)
	// Drying callbacks are not saved, so restart one full interval per hung item.
	else if(filled > 0 && (producttype == /obj/item/weapon/pigleg || producttype == /obj/item/weapon/reagent_containers/food/snacks/sausage/salted))
		for(var/i in 1 to filled)
			dry_obj(producttype)

// Only salted sausage dries into salami; finished salami and its slices do not.
/// Returns TRUE when W is a salted sausage that can be dried on the rack.
/obj/structure/drying_rack/proc/is_dryable_sausage(obj/item/W)
	return istype(W, /obj/item/weapon/reagent_containers/food/snacks/sausage/salted) && !istype(W, /obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami)

/// Finishes a gelatin drying batch identified by batch_id. Returns FALSE if the batch is no longer valid.
/obj/structure/drying_rack/proc/finish_gelatin(batch_id)
	if(gcDestroyed || gc_destroyed || batch_id != gelatin_batch_id || !gelatin_drying || filled != 1 || producttype != /obj/item/weapon/reagent_containers/glass || !isturf(loc))
		return FALSE
	gelatin_drying = FALSE
	filled = 0
	producttype = null
	icon_state = "drying_rack"
	new /obj/item/stack/dry_gelatin(loc, 1)
	visible_message("The gelatin finishes drying.")
	return TRUE

/// Dries the loaded item of obj_type after a delay, producing the dried product.
/obj/structure/drying_rack/proc/dry_obj(var/obj_type = null)
	spawn(1500) //2.5 minutes or so.
		if (obj_type == /obj/item/weapon/reagent_containers/food/snacks/sausage/salted)
			if (isturf(src.loc))
				new/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami(src.loc)
			visible_message("The [producttype_name] finishes drying.")
			filled -= 1
			if (filled)
				icon_state = "drying_rack_[producttype_name]_[filled]"
			else
				icon_state = "drying_rack"
			return
	spawn(12000) //20 minutes
		if (!src || !loc)
			return
		if (obj_type == /obj/item/weapon/pigleg)
			if (isturf(src.loc))
				new/obj/item/weapon/pigleg/salted/dried(src.loc)
			visible_message("The [producttype_name] finishes drying.")
			filled -= 1
			if (filled)
				icon_state = "drying_rack_[producttype_name]_[filled]"
			else
				icon_state = "drying_rack"
			return
/////////////////////////////////////////////////
//////////////////////CHICKEN////////////////////
/////////////////////////////////////////////////

/obj/item/weapon/chicken_carcass
	name = "chicken carcass"
	desc = "A whole chicken."
	icon = 'icons/obj/food/chicken.dmi'
	icon_state = "chicken_carcass"
	force = WEAPON_FORCE_WEAK
	throw_range = 2
	w_class = ITEM_SIZE_NORMAL
	flammable = TRUE
	var/rotten = FALSE
	flags = FALSE

/obj/item/weapon/chicken_carcass/on_runtime_spawn()
	..()
	start_rot()

/obj/item/weapon/chicken_carcass/after_load()
	..()
	start_rot()

/obj/item/weapon/chicken_carcass/proc/start_rot()
	if (rotten)
		spawn(3600)
			qdel(src)
		return
	spawn(3000) //5 minutes
		if (rotten)
			return
		icon_state = "rotten_[icon_state]"
		name = "rotten [name]"
		rotten = TRUE
		spawn(3600)
			qdel(src)

/obj/item/weapon/chicken_carcass/attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
	if (is_tool(W, TOOL_KNIFE) && !rotten)
		to_chat(user, "You start separating the chicken parts...")
		if (do_after(user, 75, src))
			if (QDELETED(src))
				return
			if (rotten)
				to_chat(user, SPAN_WARNING("The chicken has spoiled."))
				return
			to_chat(user, "You finish cutting the chicken.")
			for (var/part_type in list(/obj/item/weapon/reagent_containers/food/snacks/chicken/breast, /obj/item/weapon/reagent_containers/food/snacks/chicken/wing, /obj/item/weapon/reagent_containers/food/snacks/chicken/drumstick))
				var/obj/item/weapon/reagent_containers/food/snacks/chicken/part = new part_type(loc)
				part.radiation = radiation
			qdel(src)
		return
	..()
/obj/item/weapon/reagent_containers/food/snacks/chicken
	name = "chicken part"
	icon = 'icons/obj/food/chicken.dmi'
	desc = "A large chicken breast."
	icon_state = "chicken_breast"
	health = 180
	filling_color = "#E7B7B4"
	raw = TRUE
	rotten_icon_state = "rotten_chicken_breast"
	rots = TRUE
	non_vegetarian = TRUE
	decay = 15*600
	New()
		..()
		reagents.add_reagent("protein", 3)
	bitesize = 3
	satisfaction = -3

/obj/item/weapon/reagent_containers/food/snacks/chicken/breast
	name = "chicken breast"
	desc = "A large chicken breast."
	icon_state = "chicken_breast"
	rotten_icon_state = "rotten_chicken_breast"

	attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
		if (is_tool(W, TOOL_HAMMER) && !findtext(icon_state, "flat") && !rotten)
			to_chat(user, "You start flattening the chicken breast...")
			if (do_after(user, 50, src))
				if (QDELETED(src))
					return
				if (rotten)
					to_chat(user, SPAN_WARNING("The chicken has spoiled."))
					return
				to_chat(user, "You finish flattening the chicken breast.")
				name = "flattened chicken breast"
				icon_state = "chicken_breast_flat"
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/food/condiment/flour) && !rotten && !findtext(icon_state, "crumbed") && findtext(icon_state, "flat"))
			var/obj/item/weapon/reagent_containers/food/condiment/flour/F = W
			if (!F.reagents.has_reagent("flour", 5))
				to_chat(user, "<span class='warning'>You need at least 5 units of flour.</span>")
				return
			F.reagents.remove_reagent("flour", 5)
			to_chat(user, "You roll \the [src] in the flour.")
			satisfaction = -4
			icon_state = "[icon_state]_crumbed"
			name = "crumbed [name]"
			return
		..()
/obj/item/weapon/reagent_containers/food/snacks/chicken/wing
	name = "chicken wing"
	desc = "A chicken wing."
	icon_state = "chicken_wing"
	bitesize = 2
	satisfaction = -2
	rotten_icon_state = "rotten_chicken_wing"

	New()
		..()
		reagents.remove_reagent("protein", 2)
	attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)

		if (istype(W, /obj/item/weapon/reagent_containers/food/condiment/flour) && !rotten && !findtext(icon_state, "crumbed"))
			var/obj/item/weapon/reagent_containers/food/condiment/flour/F = W
			if (!F.reagents.has_reagent("flour", 5))
				to_chat(user, "<span class='warning'>You need at least 5 units of flour.</span>")
				return
			F.reagents.remove_reagent("flour", 5)
			to_chat(user, "You roll \the [src] in the flour.")
			icon_state = "[icon_state]_crumbed"
			name = "crumbed [name]"
			satisfaction = -3
			return
		..()

/obj/item/weapon/reagent_containers/food/snacks/chicken/drumstick
	name = "chicken drumstick"
	desc = "A chicken drumstick."
	icon_state = "chicken_drumstick"
	bitesize = 2
	satisfaction = -2
	rotten_icon_state = "rotten_chicken_drumstick"
	New()
		..()
		reagents.remove_reagent("protein", 2)

	attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
		if (istype(W, /obj/item/weapon/reagent_containers/food/condiment/flour) && !rotten && !findtext(icon_state, "crumbed"))
			var/obj/item/weapon/reagent_containers/food/condiment/flour/F = W
			if (!F.reagents.has_reagent("flour", 5))
				to_chat(user, "<span class='warning'>You need at least 5 units of flour.</span>")
				return
			F.reagents.remove_reagent("flour", 5)
			to_chat(user, "You roll \the [src] in the flour.")
			satisfaction = -3
			icon_state = "[icon_state]_crumbed"
			name = "crumbed [name]"
			return
		..()

/////////////////////////////////////////////////
////////////////////SALAMIMIMI///////////////////
/////////////////////////////////////////////////
/obj/item/weapon/reagent_containers/food/snacks/cow
	icon = 'icons/obj/complex_foods.dmi'
/obj/item/weapon/reagent_containers/food/snacks/pig
	icon = 'icons/obj/complex_foods.dmi'

/obj/item/weapon/reagent_containers/food/snacks/cow/stomach
	name = "cow stomach"
	desc = "A stomach from a cow."
	icon_state = "cow_stomach"
	bitesize = 1
	satisfaction = -1
	rotten_icon_state = "cow_stomach_rotten"
	raw = TRUE
	rots = TRUE
	non_vegetarian = TRUE
	decay = 15*1000
	New()
		..()
		reagents.add_reagent("protein", 6)

/obj/item/weapon/reagent_containers/food/snacks/pig/stomach
	name = "pig stomach"
	desc = "A stomach from a pig."
	icon_state = "pig_stomach"
	bitesize = 1
	satisfaction = -1
	rotten_icon_state = "pig_stomach_rotten"
	raw = TRUE
	rots = TRUE
	non_vegetarian = TRUE
	decay = 15*1000
	New()
		..()
		reagents.add_reagent("protein", 4)

//I am just adding it to pig/stomach since it drops less the a big ol' cow/stomach.
/obj/item/weapon/reagent_containers/food/snacks/pig/stomach/goat
	name = "goat stomach"
	desc = "A stomach from a goat."

/obj/item/weapon/reagent_containers/food/snacks/pig/stomach/sheep
	name = "sheep stomach"
	desc = "A stomach from a sheep."

/obj/item/stack/sausagecasing
	name = "Sausage Casing"
	desc = "A casing made from an animal's stomach to hold meat."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "sausage_casing"
	force = 0
	throw_range = 1
	w_class = 0.0
	max_amount = 50
	flammable = TRUE

/obj/item/stack/sausagecasing/merge(obj/item/stack/S)
	// An older stack may already exceed the limit. Do not transfer in reverse.
	if (S && S.amount > S.max_amount)
		return 0
	return ..()

/obj/item/weapon/reagent_containers/food/snacks/cow/stomach/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (!rotten && is_tool(W, TOOL_KNIFE))
		new /obj/item/weapon/reagent_containers/food/snacks/tripe(src)
		new /obj/item/weapon/reagent_containers/food/snacks/tripe(src)
		to_chat(user, "You cut the lining out of the stomach.")
		if(map.ordinal_age >= 1)
			var/obj/item/stack/sausagecasing/SC = new /obj/item/stack/sausagecasing(src)
			SC.amount = 3
		qdel(src)
	else
		..()
/obj/item/weapon/reagent_containers/food/snacks/pig/stomach/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (!rotten && is_tool(W, TOOL_KNIFE))
		new /obj/item/weapon/reagent_containers/food/snacks/tripe(src)
		to_chat(user, "You cut the lining out of the stomach.")
		if(map.ordinal_age >= 1)
			var/obj/item/stack/sausagecasing/SC = new /obj/item/stack/sausagecasing(src)
			SC.amount = 2
		qdel(src)
	else
		..()
/obj/item/weapon/reagent_containers/food/snacks/tripe
	name = "tripe"
	desc = "stomach lining, tasty!"
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "tripe"
	bitesize = 1
	raw = FALSE
	rotten_icon_state = "tripe_rotten"
	rots = TRUE
	decay = 15*1200
	satisfaction = -1
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/item/weapon/reagent_containers/food/snacks/sausage
	name = "sausage"
	desc = "Meat in a convenient casing."
	icon_state = "sausage"
	icon = 'icons/obj/complex_foods.dmi'
	bitesize = 4
	raw = TRUE
	rotten_icon_state = "sausage_rotten"
	rots = TRUE
	decay = 16*800
	satisfaction = -3
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/item/weapon/reagent_containers/food/snacks/sausage/bratwurst
	name = "bratwurst"
	desc = "German sausage in a slightly larger casing ."
	icon_state = "bratwurst"
	icon = 'icons/obj/complex_foods.dmi'
	bitesize = 5
	raw = TRUE
	rotten_icon_state = "bratwurst_rotten"
	rots = TRUE
	decay = 16*800
	satisfaction = -2.5
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 4)

/obj/item/weapon/reagent_containers/food/snacks/sausage/salted
	name = "salted sausage"
	desc = "Meat in a convenient casing. Salted"
	icon_state = "sausage_salted"
	icon = 'icons/obj/complex_foods.dmi'
	bitesize = 4
	raw = TRUE
	rots = FALSE
	satisfaction = -4
	non_vegetarian = TRUE
	decay = 32*800
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/item/stack/sausagecasing/attackby(obj/item/weapon/W as obj, mob/user as mob)
	var/obj/item/weapon/reagent_containers/food/snacks/mince/mince = W
	if (!istype(mince))
		return ..()
	to_chat(user, "You start stuffing the casing with the mince.")
	if (!do_after(user, 10, src))
		return
	// The casing or mince can be taken or used up during the wait (issue 6975).
	if (QDELETED(src) || QDELETED(mince) || mince.loc != user || (loc != user && !user.Adjacent(src)) || !mince.reagents?.total_volume)
		return
	if (!use(1))
		return
	var/obj/item/weapon/reagent_containers/food/snacks/sausage/sausage = new /obj/item/weapon/reagent_containers/food/snacks/sausage(user.loc)
	if (mince.decay > 0)
		sausage.decaytimer = mince.food_age() * sausage.decay / mince.decay
		sausage.food_decay()
	// Set its rotten appearance before replacing the default contents with the mince.
	if (mince.rotten)
		sausage.rot()
	mince.fill_food_slice(sausage, mince.reagents.total_volume)
	to_chat(user, "You stuff the casing with the mince.")
	qdel(mince)

/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami
	name = "salami"
	desc = "Meat in a convenient casing, dried and salted."
	icon_state = "salami"
	icon = 'icons/obj/complex_foods.dmi'
	bitesize = 4
	raw = FALSE
	rots = FALSE
	satisfaction = 1
	non_vegetarian = TRUE
	decay = 0
	New()
		..()
		reagents.add_reagent("protein", 4)


/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami/attackby(var/obj/item/W as obj, var/mob/living/human/user as mob)
	if (istype(src, /obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami/slice))
		return ..() // A slice is already the smallest portion.
	if (is_tool(W, TOOL_KNIFE))
		to_chat(user, "You slice the salami up.")
		var/portion_count = 4
		var/reagents_per_slice = reagents.total_volume / portion_count
		for (var/i = 1 to portion_count)
			var/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami/slice/portion = new(user.loc)
			fill_food_slice(portion, reagents_per_slice)
		qdel(src)
		return

/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami/slice
	name = "salami slice"
	desc = "Meat in a convenient casing, dried and salted, sliced."
	icon_state = "salami_slice"
	icon = 'icons/obj/complex_foods.dmi'
	bitesize = 1
	raw = FALSE
	rots = FALSE
	satisfaction = 3
	non_vegetarian = TRUE
	w_class = ITEM_SIZE_TINY
	New()
		..()
		reagents.add_reagent("protein", 1)

/////////////////////////////////////////////////
////////////////////MINCER///////////////////////
/////////////////////////////////////////////////

//Todo: For salami, mincing, and all food in general, transfer reagents between stages.
//Make mincing work similar to how stew does, all ingredients described.

/obj/item/weapon/reagent_containers/food/snacks/mince
	name = "minced meat"
	desc = "Blended meat."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "minced_meat"
	filling_color = "#DB0000"
	bitesize = 2
	raw = TRUE
	rotten_icon_state = "minced_meat_rotten"
	rots = TRUE
	decay = 15*800
	satisfaction = -3
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/item/weapon/reagent_containers/food/snacks/meatball
	name = "meatball"
	desc = "Round meat."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "meatball_raw"
	filling_color = "#DB0000"
	bitesize = 3
	raw = TRUE
	rotten_icon_state = "meatball_rotten"
	rots = TRUE
	decay = 15*800
	satisfaction = -4
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/item/weapon/reagent_containers/food/snacks/patty
	name = "meat patty"
	desc = "Circular meat."
	icon_state = "patty_raw"
	icon = 'icons/obj/complex_foods.dmi'
	filling_color = "#DB0000"
	bitesize = 3
	raw = TRUE
	rotten_icon_state = "patty_rotten"
	rots = TRUE
	decay = 15*800
	satisfaction = -4
	non_vegetarian = TRUE
	New()
		..()
		reagents.add_reagent("protein", 2)

/obj/structure/meat_grinder
	name = "meat grinder"
	desc = "A tool used for grinding meat."
	icon = 'icons/obj/complex_foods.dmi'
	icon_state = "meat_grinder_new"
	var/empty_state = "meat_grinder_new"
	var/full_state = "meat_grinder_new_full"
	var/active_state = "meat_grinder_new_grinding"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/input // name of the loaded item; the item itself is deleted on insertion
	var/output_amount = 0
	var/input_age = 0 // how far through its keeping time the loaded meat was, 0 to 1
	var/tmp/cranking = FALSE // one crank per batch, whoever turns it

// A crank interrupted by a save does not survive the load: show the idle look for the batch.
/obj/structure/meat_grinder/after_load()
	..()
	icon_state = input != null ? full_state : empty_state

/obj/structure/meat_grinder/attack_hand(mob/living/human/user as mob)
	if (input != null)
		if (cranking)
			to_chat(user, "<span class='warning'>Someone is already cranking \the [src].</span>")
			return
		if (!machine_hand_work(src, user)) // machine_upkeep.dm
			return
		cranking = TRUE
		to_chat(user, "You start to crank the lever.")
		icon_state = active_state
		// Track the grinder too: moving it away mid-crank interrupts the batch (#6275).
		var/cranked = do_after(user, 35, src)
		cranking = FALSE
		if (cranked && !QDELETED(src) && user.Adjacent(src) && input != null)
			playsound(loc, 'sound/effects/rollermove.ogg', 35, TRUE)
			to_chat(user, "The grinder plops out some mince!")
			for(var/i=1, i<=output_amount, i++)
				var/obj/item/weapon/reagent_containers/food/snacks/mince/M = new /obj/item/weapon/reagent_containers/food/snacks/mince(get_turf(src))
				// Grinding must not make aged meat fresh again.
				M.decaytimer = input_age * M.decay
				M.food_decay()
			input = null
			output_amount = 0
			input_age = 0
			icon_state = empty_state
		else
			icon_state = input != null ? full_state : empty_state

/obj/structure/meat_grinder/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if(input==null)
		if (is_rotten_meat(W))
			to_chat(user, SPAN_WARNING("\The [W] is too spoiled to grind."))
			return
		var/age = 0
		var/obj/item/weapon/reagent_containers/food/F = W
		if (istype(F) && F.decay > 0)
			age = min(1, F.food_age() / F.decay)
		if (istype(W, /obj/item/weapon/pigleg) || istype(W, /obj/item/weapon/chicken_carcass))
			input = "[W.name]"
			output_amount = 4
			input_age = age
			icon_state = full_state
			to_chat(user, "You insert the [W] into the [src].")
			qdel(W)
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/meat) || istype(W, /obj/item/weapon/reagent_containers/food/snacks/rawfish/) || istype(W, /obj/item/weapon/reagent_containers/food/snacks/chicken))
			input = "[W.name]"
			output_amount = 2
			input_age = age
			icon_state = full_state
			to_chat(user, "You insert the [W] into the [src].")
			qdel(W)
			return
		else if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet) || istype(W, /obj/item/weapon/reagent_containers/food/snacks/fishfillet))
			input = "[W.name]"
			output_amount = 1
			input_age = age
			icon_state = full_state
			to_chat(user, "You insert the [W] into the [src].")
			qdel(W)
			return
		else
			..()
	else
		..()
