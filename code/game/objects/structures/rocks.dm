
/obj/structure/wild/rock
	name = "rock"
	icon_state = "rock5"
	icon = 'icons/obj/flora/rocks.dmi'
	deadicon = 'icons/obj/flora/rocks.dmi'
	deadicon_state = "rock5"
	opacity = FALSE
	density = FALSE
	// Rocks lie on the ground: draw them under dropped items and other objects
	// (OBJ_LAYER 3) instead of the wild-plant layer above them.
	layer = 2.9
	flammable = FALSE
	amount = 0
	health = 20
	maxhealth = 20
	var/tmp/datum/resource_stock/flint_stock = null // five flints, one back every 30 minutes
	var/tmp/mining_busy = FALSE
	var/rocktype = "rock"

/obj/structure/wild/rock/basalt
	icon_state = "basalt1"
	rocktype = "basalt"
	density = TRUE
	maxhealth = 60
	health = 60

/obj/structure/wild/rock/attack_hand(var/mob/living/human/H)
	if (H.a_intent == I_GRAB)
		search_rock_flint(H)
		return
	..()

/// Searches this rock using the ordinary wait and flint stock. A delegated job rechecks its grant before collecting.
/obj/structure/wild/rock/proc/search_rock_flint(mob/living/human/H, datum/callback/job_current)
	if (!H.may_do_after)
		return FALSE
	to_chat(H, "You start looking for some flint among the rocks...")
	if (!do_after(H, 50, H.loc, check_for_repeats = !job_current) || QDELETED(src) || (job_current && !job_current.Invoke()))
		return FALSE
	var/datum/resource_stock/stock = rock_flint_stock()
	if (job_current ? !stock.available() : !stock.take())
		return FALSE
	var/obj/item/weapon/flint/newflint = new/obj/item/weapon/flint(src.loc)
	if (job_current)
		if (!H.put_in_hands(newflint) || !stock.take())
			if (newflint.loc == H)
				H.drop_from_inventory(newflint)
			qdel(newflint)
			return FALSE
	else
		H.put_in_hands(newflint)
	to_chat(H, "You find some flint.")
	return newflint.loc == H

/obj/structure/wild/rock/attackby(var/obj/item/weapon/W, var/mob/living/human/H)
	if (barren_world() && istype(H) && barren_mine(W, H))
		return
	if (istype(W, /obj/item/weapon/flint))
		H.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		var/obj/item/weapon/flint/F = W
		if (!F.sharpened)
			if (!crafting_recipe_allowed(H, "/obj/item/weapon/flint/sharpened"))
				to_chat(H, SPAN_WARNING("You don't know how to chip flint against a rock yet. Knap it with a stone or another flint instead."))
				return
			to_chat(H, "<span class='warning'>You hit the rock with \the [W].</span>")
			playsound(src,'sound/effects/chop.ogg',100,1)
			if (prob(20))
				to_chat(H, "\The [W] chips away, exposing a sharp edge!")
				F.sharpen()
		return

	..()

/obj/structure/wild/rock/proc/rock_flint_stock()
	if (!flint_stock)
		flint_stock = new /datum/resource_stock(5, 18000)
	return flint_stock

/// Breaks Martian surface rock or basalt for stone, iron and copper ore on barren worlds. Returns TRUE when handled.
/obj/structure/wild/rock/proc/barren_mine(obj/item/W, mob/living/human/H)
	if (!istype(W) || !istype(H) || H.incapacitated())
		return FALSE
	var/basalt = rocktype == "basalt"
	var/pick = is_tool(W, TOOL_PICKAXE)
	var/pry = !basalt && is_tool(W, TOOL_CROWBAR)
	if (!pick && !pry)
		if (basalt && is_tool(W, TOOL_CROWBAR))
			to_chat(H, SPAN_WARNING("\The [src] is too hard for a crowbar. Use a pickaxe."))
			return TRUE
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/coop_key = coop_mining_site_key("barren_rock", src)
	if ((mining_busy && !coop_mining_active(coop_key, src)) || !coop_mining_can_join(coop_key, H, src))
		return TRUE
	var/joining = coop_mining_active(coop_key, src)
	mining_busy = TRUE
	to_chat(H, SPAN_NOTICE(joining ? "You join in to break apart \the [src] faster..." : "You start breaking apart \the [src]..."))
	playsound(T, 'sound/effects/chop.ogg', 50, TRUE)
	var/wait = work_delay(H, basalt ? 35 : (pick ? 20 : 30), WORK_MINE, W)
	var/datum/pickaxe_mining_action/coop/coop = coop_mining_join(coop_key, H, W, src, wait)
	var/done = do_after(H, wait, src, mining_context = coop)
	var/won = coop.finish_wait(done)
	if (!won || QDELETED(src) || QDELETED(H) || QDELETED(W) || H.get_active_hand() != W || !H.Adjacent(src))
		coop.release()
		if (!QDELETED(src) && !coop_mining_active(coop_key, src))
			mining_busy = FALSE
		return TRUE
	coop.reward_helpers("the [name]", FALSE, FALSE, FALSE) // This work pays no stamina and trains no strength.
	coop.release()
	mining_busy = FALSE
	T = get_turf(src)
	playsound(T, 'sound/effects/chop.ogg', 60, TRUE)
	if (basalt)
		new /obj/item/stack/material/stone(T, 3, FALSE)
		new /obj/item/stack/ore/iron(T, 4, FALSE)
		new /obj/item/stack/ore/copper(T, 2, FALSE)
		if (prob(50))
			new /obj/item/stack/ore/glass(T, 2, FALSE)
		to_chat(H, SPAN_NOTICE("You break apart \the [src], turning up iron, copper ore and stone."))
	else
		new /obj/item/stack/material/stone(T, 2, FALSE)
		new /obj/item/stack/ore/iron(T, 2, FALSE)
		if (prob(35))
			new /obj/item/stack/ore/glass(T, 1, FALSE)
		to_chat(H, SPAN_NOTICE("You break apart \the [src], turning up iron ore and stone."))
	qdel(src)
	return TRUE

/obj/structure/wild/rock/New()
	..()
	icon_state = "[rocktype][rand(1,5)]"
	deadicon = 'icons/obj/flora/rocks.dmi'
	deadicon_state = "[rocktype][rand(1,5)]"

/obj/item/weapon/flint
	name = "flint"
	desc = "A small piece of flint. Work it into sharpened flint for cutting grass or shaping wood."
	icon_state = "flint"
	item_state = ""
	icon = 'icons/obj/old_weapons.dmi'
	force = 5
	sharp = FALSE
	edge = FALSE
	w_class = ITEM_SIZE_TINY
	throw_speed = 7
	throw_range = 10
	allow_spin = TRUE
	attack_verb = list("hit","bashed")
	value = 1
	cooldownw = 5
	flammable = FALSE
	var/sharpened = FALSE
	var/itemtype1 = /obj/item/weapon/material/sword
	var/itemtype2 = /obj/item/weapon/material/spear
	var/itemtype3 = /obj/item/weapon/material/kitchen/utensil/knife
	var/itemtype4 = /obj/item/weapon/material/hatchet
	var/itemtype5 = /obj/item/weapon/material/boarding_axe
	var/itemtype6 = /obj/item/weapon/material/machete
	var/itemtype7 = /obj/item/weapon/material/machete1
	var/itemtype8 = /obj/item/weapon/material/twohanded
	var/itemtype9 =/obj/item/weapon/material/thrown
	var/itemtype10 = /obj/item/weapon/material/shovel
	var/itemtype11 = /obj/item/weapon/material/pickaxe
	var/delay = 250 //Time to do the action.
	var/noise = 'sound/machines/grindstone.ogg' //Noise to do when doing the action.
	var/repairamount = 6 //0 is full repair, any other number adds until it hits max.
	var/damageamount = 4 //How much max durability to take away.
	var/actiontext = "sharpen" //Plural, flavortext

/obj/item/weapon/flint/attackby(obj/item/M as obj, mob/user as mob)
	if(istype(M, itemtype1) || istype(M, itemtype2) || istype(M, itemtype3) || istype(M, itemtype4) || istype(M, itemtype5) || istype(M, itemtype6) || istype(M, itemtype7) || istype(M, itemtype8) || istype(M, itemtype9) || istype(M, itemtype10) || istype(M, itemtype11))
		if (!user || !user.may_do_after)
			return
		if (!item_ready_for_repair(M, user, damageamount, actiontext))
			return
		visible_message("<span class='notice'>[user] starts to [actiontext] the [M.name]...</span>")
		playsound(src,noise,40,1)
		if (do_after(user, delay, src))
			if (QDELETED(M) || !item_ready_for_repair(M, user, damageamount, actiontext))
				return
			M.repair_wear(repairamount, damageamount)
			visible_message("<span class='notice'>[user] finishes [actiontext]ing the [M.name].</span>")
		else
			visible_message("<span class='notice'>[user] stops [actiontext]ing the [M.name].</span>")
	else if (is_tool(M, TOOL_HAMMER) || is_tool(M, TOOL_WRENCH))
		..()
		return
	else
		to_chat(user, "<span class='notice'>You cannot repair this with a [src.name]!</span>")
		return

/obj/item/weapon/flint/sharpened
	name = "sharpened flint"
	desc = "A small piece of sharpened flint rock."
	icon_state = "sharpened_flint"
	edge = TRUE
	sharp = TRUE
	attack_verb = list("cut","stabbed")
	sharpened = TRUE
	force = 12

/obj/item/weapon/flint/proc/sharpen()
	if (!sharpened)
		name = "sharpened flint"
		desc = "A small piece of sharpened flint rock."
		icon_state = "sharpened_flint"
		edge = TRUE
		sharp = TRUE
		attack_verb = list("cut","stabbed")
		sharpened = TRUE
		force = 12
	return
