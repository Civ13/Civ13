/**
 *  Datum used to hold information about a product in a vending machine
 */
/datum/data/vending_product
	var/product_name = "generic" // Display name for the product
	var/product_path = null
	var/amount = 0			// The original amount held in the vending machine
	var/price = 0			  // Price to buy one
	var/display_color = null   // Display color for vending machine listing
	var/vending_machine		// The vending machine we belong to
	var/image/product_image			//an image to be used as an overlay in the vending machine
	var/list/product_item = list()	//the actual objects
	var/is_stack = FALSE
	var/stack_color = null	// colour of stacks listed before the stall kept the stacks themselves
	var/obj/item/stack/sample = null	// owned; never sold: shows what a sold-out listing was, so it can be restocked
	var/tmp/base_vending_row_key = 0
/datum/data/vending_product/New(var/_vending_machine, var/path, var/name = null, var/_amount = 1, var/_price = 0, var/_color = null, var/_icon = null, var/_icon_state = null, var/atom/movable/M = null)
	..()

	// A world load constructs saved datums without arguments, then restores
	// their fields; after_load rebuilds the listing image.
	if (!path)
		return

	product_path = path

	if (!name)
		var/atom/tmp = path
		product_name = initial(tmp.name)
	else
		product_name = name

	amount = _amount
	price = _price
	display_color = _color
	vending_machine = _vending_machine
	if (M && (!istype(M, /obj/item/stack) || istype(vending_machine, /obj/structure/vending/sales)))
		is_stack = istype(M, /obj/item/stack)
		product_item += M
		M.forceMove(vending_machine)
	if (_icon && _icon_state)
		product_image = image(icon=_icon, icon_state = _icon_state)
		product_image.color = _color
	else
		var/obj/item/NI = new product_path
		product_image = image(icon=NI.icon, icon_state = NI.icon_state)
		product_image.color = NI.color
		qdel(NI)

/datum/data/vending_product/persistence_runtime_var(key)
	return key == "product_image" || ..()

/datum/data/vending_product/after_load()
	. = ..()
	if (!product_image)
		if (islist(product_item) && product_item.len && istype(product_item[1], /atom))
			var/atom/stocked = product_item[1]
			product_image = image(icon = stocked.icon, icon_state = stocked.icon_state)
			product_image.color = stocked.color
		else if (ispath(product_path, /atom))
			var/atom/A = product_path
			product_image = image(icon = initial(A.icon), icon_state = initial(A.icon_state))
			product_image.color = display_color

/datum/data/vending_product/Destroy()
	vending_machine = null
	QDEL_NULL(sample)
	. = ..()

/// Returns a stack showing this listing's marks, or null when it was only ever a count.
/datum/data/vending_product/proc/shown_stack()
	return (locate(/obj/item/stack) in product_item) || sample

/// Returns TRUE when I may join this listing: a stack only joins stacks it could be piled with.
/datum/data/vending_product/proc/takes_stack_of(obj/item/stack/I)
	if (!istype(I))
		return TRUE
	var/obj/item/stack/kept = shown_stack()
	if (kept)
		return stacks_alike(I, kept)
	// Listed as a plain count: those goods come out as new, so match that.
	var/obj/item/stack/fresh = new product_path
	if (!istype(fresh))
		qdel(fresh)
		return FALSE
	if (stack_color)
		fresh.color = stack_color
	. = stacks_alike(I, fresh)
	qdel(fresh)

/// Returns TRUE when stacks A and B have the same colour and marks (origin, strain and so on).
/datum/data/vending_product/proc/stacks_alike(obj/item/stack/A, obj/item/stack/B)
	return A.color == B.color && A.stack_compatible(B) && B.stack_compatible(A)

/// Puts stack S away with this listing, topping up the stacks already kept.
/datum/data/vending_product/proc/keep_stack(obj/item/stack/S)
	amount += S.amount
	for (var/obj/item/stack/kept in product_item)
		if (kept.amount < kept.max_amount)
			S.transfer_to(kept)
		if (QDELETED(S) || S.amount <= 0)
			return
	S.forceMove(vending_machine)
	product_item += S
	QDEL_NULL(sample)

/// Moves count units to place from the kept stacks, then from any stock that is only a count.
/datum/data/vending_product/proc/hand_over_stacks(atom/place, count)
	amount -= count
	for (var/obj/item/stack/kept in product_item.Copy())
		if (count <= 0)
			return
		var/obj/item/stack/sold = kept
		if (kept.amount > count)
			sold = kept.split(count)
			kept.update_icon()
			kept.update_strings()
		else
			product_item -= kept
			if (!product_item.len)
				kept.amount++ // the sample is an extra unit, so the buyer still gets them all
				sample = kept.split(1)
		count -= sold.amount
		sold.update_icon()
		sold.update_strings()
		sold.forceMove(place)
	if (count > 0)
		var/obj/item/stack/product = new product_path
		product.amount = count
		if (stack_color)
			product.color = stack_color
		product.update_icon()
		product.forceMove(place)

/// Takes p_amount of this product out of the vending machine for user. Returns the item, or FALSE if unavailable.
/datum/data/vending_product/proc/get_product(var/product_location, var/p_amount=1, var/mob/user)
	if (istype(vending_machine, /obj/structure/vending/craftable))
		// A rack row represents one physical object, even when that object is a
		// stack. Leave ambiguous old rows alone rather than inventing stock.
		if (!product_location || p_amount != 1 || amount != 1 || product_item.len != 1)
			return FALSE
		var/obj/item/stored_item = product_item[1]
		if (!istype(stored_item) || QDELETED(stored_item) || stored_item.loc != vending_machine)
			return FALSE
		stored_item.forceMove(product_location)
		if (stored_item.loc != product_location)
			return FALSE
		product_item.Cut()
		amount = 0
		return TRUE
	if (istype(vending_machine, /obj/structure/vending/sales))
		if (amount <= 0 || amount < p_amount || !product_location)
			return
		if (is_stack)
			hand_over_stacks(product_location, p_amount)
		else
			if (product_item.len)
				for(var/i=1, i<=p_amount, i++)
					if (!product_item.len)
						break
					var/atom/movable/product = pick(product_item)
					product_item -= product
					if (product)
						product.forceMove(product_location)
						amount--
			else
				for(var/i=1, i<=p_amount, i++)
					var/atom/movable/product = new product_path
					if (product)
						product.forceMove(product_location)
						amount--
						if (istype(vending_machine,/obj/structure/vending/sales/business_weapons) && istype(product, /obj/item/weapon/gun/projectile) && ishuman(user))
							var/obj/item/weapon/gun/projectile/G = product
							var/mob/living/human/H = user
							map.gun_registrations += list(list(G.name,G.serial,H.real_name))
		return TRUE
	else
		if (amount <= 0 || amount < p_amount || !product_location)
			return
		for(var/i=1, i<=p_amount, i++)
			var/atom/movable/product = new product_path
			if (product)
				product.forceMove(product_location)
				amount--
		return TRUE