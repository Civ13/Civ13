/obj/item/weapon/reagent_containers
	name = "Container"
	desc = "..."
	icon = 'icons/obj/chemical.dmi'
	icon_state = null
	w_class = ITEM_SIZE_SMALL
	var/amount_per_transfer_from_this = 5
	var/possible_transfer_amounts = list(5,10,15,25,30)
	var/volume = 30
	secondary_action = TRUE
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;volume"

/obj/item/weapon/reagent_containers/verb/smell() //set amount_per_transfer_from_this
	set name = "Smell"
	set category = null
	set src in range(0)
	smell_for(usr)

// Keep the explicit actor when invoked by the secondary action, not ambient usr.
/// Tells user what the container smells like, if they stand on its turf.
/obj/item/weapon/reagent_containers/proc/smell_for(mob/user)
	if (!user || !get_turf(user) || get_turf(user) != get_turf(src))
		return
	var/observation = smell_description()
	if (isnull(observation))
		return
	to_chat(user, "<span class='notice'>You can smell [html_encode(observation)].</span>")
	record_smell_discovery(user, observation)

// Subtypes opt in only for information the Smell action actually disclosed.
/// Hook for recording that user discovered observation by smell. Does nothing by default.
/obj/item/weapon/reagent_containers/proc/record_smell_discovery(mob/user, observation)
	return

/// Returns a text description of the container's smell from its reagents, or null.
/obj/item/weapon/reagent_containers/proc/smell_description()
	var/list/tastes = list() //descriptor = strength
	var/list/out = list()
	var/total_taste = FALSE
	if (!reagents)
		return
	for (var/datum/reagent/R in reagents.reagent_list)
		var/desc
		if (!R.taste_mult)
			continue
		if (R.id == "nutriment")
			var/list/t = R.get_data()
			for (var/i in TRUE to t.len)
				var/A = t[i]
				if (!(A in tastes))
					tastes.Add(A)
					tastes[A] = FALSE
				tastes[A] += t[A]
				total_taste += t[A]
			continue
		else
			desc = R.taste_description
		if (!(desc in tastes))
			tastes.Add(desc)
			tastes[desc] = FALSE
		tastes[desc] += reagents.get_reagent_amount(R.id) * R.taste_mult
		total_taste += reagents.get_reagent_amount(R.id) * R.taste_mult
	if (tastes.len)
		for (var/i in TRUE to tastes.len)
			var/size = "a hint of "
			var/percent = tastes[tastes[i]]/total_taste * 100
			if (percent > 15)
				size = ""
			else if (percent <= 15)
				continue
			out.Add("[size][tastes[i]]")
	return english_list(out, "something indescribable")

/obj/item/weapon/reagent_containers/secondary_attack_self(mob/living/human/user)
	if(user.a_intent == I_HARM)
		if (!is_open_container())
			return
		var/turf/TGT = get_turf(get_step(user, user.dir))
		if (TGT)
			for(var/obj/F in storey_contents(TGT, user))
				if ((istype(F, /obj/covers) && F.density) || istype(F, /obj/structure/barricade))
					return
			if (reagents.has_reagent("water", 75))
				new/obj/effect/flooding(TGT)
			if (reagents.has_reagent("water", 50))
				new/obj/effect/flooding(TGT)
			if (reagents.has_reagent("water", 25))
				new/obj/effect/flooding(TGT)
			reagents.splash(TGT, reagents.total_volume)
			playsound(src,'sound/effects/Splash_Small_01_mono.ogg',50,1)
			to_chat(user, "<span class='notice'>You spill \the [src] into the tile in front of you.</span>")
	else
		smell_for(user)

/obj/item/weapon/reagent_containers/verb/set_APTFT() //set amount_per_transfer_from_this
	set name = "Set transfer amount"
	set category = null
	set src in range(0)
	var/N = player_input(usr, "Amount per transfer from this:", "[src]", null, "anything", possible_transfer_amounts, TRUE)
	if (N)
		amount_per_transfer_from_this = N

/obj/item/weapon/reagent_containers/New()
	..()
	if (!possible_transfer_amounts)
		verbs -= /obj/item/weapon/reagent_containers/verb/set_APTFT
	create_reagents(volume)

/obj/item/weapon/reagent_containers/attack_self(mob/user as mob)
	return

/obj/item/weapon/reagent_containers/afterattack(obj/target, mob/user, proximity)
	return

/// Returns the reagent list text used for attack logs.
/obj/item/weapon/reagent_containers/proc/reagentlist() // For attack logs
	if (reagents)
		return reagents.get_reagents()
	return "No reagent holder"

/// Fills or empties the container from dispenser target for user. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/proc/standard_dispenser_refill(var/mob/user, var/obj/structure/reagent_dispensers/target) // This goes into afterattack
	if (!istype(target))
		return FALSE
	if (target.locked && target.custom_code != 0)
		to_chat(user, "<span class='notice'>\The [target] is locked.</span>")
		return FALSE
	if (target.dmode=="dispense")
		if (!target.reagents || !target.reagents.total_volume)
			to_chat(user, "<span class='notice'>[target] is empty.</span>")
			return TRUE
		if (reagents && !reagents.get_free_space())
			to_chat(user, "<span class='notice'>[src] is full.</span>")
			return TRUE
		var/trans = target.reagents.trans_to_obj(src, target:amount_per_transfer_from_this)
		to_chat(user, "<span class='notice'>You fill [src] with [trans] units of the contents of [target].</span>")
		playsound(loc, 'sound/effects/watersplash.ogg', 100, TRUE)
		return TRUE
	else
		if (!reagents || !reagents.total_volume)
			to_chat(user, "<span class='notice'>[src] is empty.</span>")
			return TRUE
		if (target.reagents && !target.reagents.get_free_space())
			to_chat(user, "<span class='notice'>[target] is full.</span>")
			return TRUE
		if (!poison_pour_check(src, target, user)) // poison_food.dm
			return TRUE
		var/trans = src.reagents.trans_to_obj(target, target.amount_per_transfer_from_this)
		to_chat(user, "<span class='notice'>You fill \the [target] with [trans] units of the contents of [src].</span>")
		playsound(loc, 'sound/effects/watersplash.ogg', 100, TRUE)
		return TRUE

/// Spills water from the container onto the floor at target, in proportion to spill_amount.
/obj/item/weapon/reagent_containers/proc/proper_spill(target, spill_amount) //puts water on the floor
	if (!reagents)
		return
	if (reagents.total_volume == 0)
		return
	var/turf/TGT = get_turf(target)
	var/watercount = reagents.get_reagent_amount("water") * spill_amount / reagents.total_volume
	watercount = round(watercount / 42)
	var/obj/effect/flooding/F
	if (watercount > 0)
		F = new/obj/effect/flooding(TGT)
		F.flood_level = min(3, watercount)
		F.update_icon()
	watercount = round(liquid_fuel_slick_units(reagents, spill_amount))
	var/obj/effect/decal/cleanable/blood/oil/O
	if (watercount > 0)
		O = new/obj/effect/decal/cleanable/blood/oil(TGT)
		O.amount = min(10, watercount)
	reagents.splash(TGT, spill_amount)
	playsound(src,'sound/effects/Splash_Small_01_mono.ogg',50,1)

/// Splashes the container's contents onto target mob for user. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/proc/standard_splash_mob(var/mob/user, var/mob/target)
	if (!istype(target))
		return
	if (!reagents || !reagents.total_volume)
		to_chat(user, "<span class='notice'>[src] is empty.</span>")
		return TRUE
	var/contained = reagentlist()
	target.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been splashed with [name] by [user.name] ([user.ckey]). Reagents: [contained]</font>"))
	user.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Used the [name] to splash [target.name] ([target.key]). Reagents: [contained]</font>"))
	msg_admin_attack("[user.name] ([user.ckey]) splashed [target.name] ([target.key]) with [name]. Reagents: [contained] (INTENT: [uppertext(user.a_intent)]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[user.x];Y=[user.y];Z=[user.z]'>JMP</a>)", user.ckey, target.key)
	var/washed = FALSE
	if (ishuman(target))
		var/mob/living/human/HT = target
		if (HT.is_nude())
			if (reagents.has_reagent("water", 30))
				HT.raise_hygiene(min(HT.hygiene + reagents.get_reagent_amount("water"), SPONGE_BATH_MAX)) // a sponge bath (bathing.dm)
				HT.clean_blood()
				HT.mark_bare_parts_washed()
				washed = TRUE
			else
				user.visible_message("<span class='danger'>[target] has been splashed with something by [user]!</span>", "<span class = 'notice'>You splash the solution onto [target].</span>")
				proper_spill(target, reagents.total_volume)
				return TRUE
	if (washed)
		if (target == user)
			user.visible_message("<span class='notice'>[user] washes himself with \the [src]</span>", "<span class = 'notice'>You wash yourself with \the [src].</span>")
		else
			user.visible_message("<span class='notice'>[user] washes [target] with \the [src]</span>", "<span class = 'notice'>You wash [target] with \the [src].</span>")
	else
		user.visible_message("<span class='danger'>[target] has been splashed with something by [user]!</span>", "<span class = 'notice'>You splash the solution onto [target].</span>")
	proper_spill(target, reagents.total_volume)
	return TRUE

/// Shows the message of user feeding themselves.
/obj/item/weapon/reagent_containers/proc/self_feed_message(var/mob/user)
	user.visible_message("span class='notice'[user] eats \the [src].</span>", "<span class='notice'>You eat \the [src].</span>")

/// Shows the message of user starting to feed target.
/obj/item/weapon/reagent_containers/proc/other_feed_message_start(var/mob/user, var/mob/target)
	user.visible_message("<span class='warning'>[user] is trying to feed [target] \the [src]!</span>", "<span class='warning'>You try to feed [target] \the [src]!</span>")

/// Shows the message of user having fed target.
/obj/item/weapon/reagent_containers/proc/other_feed_message_finish(var/mob/user, var/mob/target)
	user.visible_message("<span class='warning'>[user] has fed [target] \the [src]!</span>")

/// Hook for the sound made when user feeds. Does nothing by default.
/obj/item/weapon/reagent_containers/proc/feed_sound(var/mob/user)
	return

/// Feeds the container's contents to target for user. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/proc/standard_feed_mob(var/mob/user, var/mob/target) // This goes into attack
	if (!istype(target))
		return FALSE
	if (!reagents || !reagents.total_volume)
		to_chat(user, "<span class='notice'>\The [src] is empty.</span>")
		return TRUE
	// The targeted part says what the user means: drinking takes the mouth (body_washing.dm).
	if (ishuman(user) && user.targeted_organ != "mouth")
		var/hint = "Target the mouth to [target == user ? "drink from" : "feed [target]"] \the [src]."
		if (is_open_container() && reagents.get_reagent_amount("water") > 0 && container_washes_zone(user.targeted_organ))
			hint += " To wash [target == user ? "your" : "their"] [wash_zone_name(user.targeted_organ)] instead, switch to help intent."
		to_chat(user, SPAN_NOTICE(hint))
		return TRUE
	if (ishuman(target))
		var/mob/living/human/H = target
		if (!H.check_has_mouth())
			to_chat(user, "Where do you intend to put \the [src]? \The [H] doesn't have a mouth!")
			return TRUE
		var/obj/item/blocked = H.check_mouth_coverage()
		if (blocked)
			to_chat(user, "<span class='warning'>\The [blocked] is in the way!</span>")
			return TRUE
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN) //puts a limit on how fast people can eat/drink things
	if (target == user)
		if (ishuman(user))
			var/mob/living/human/eater = user
			eater.limb_act(istype(src, /obj/item/weapon/reagent_containers/pill) || istype(src, /obj/item/weapon/reagent_containers/food/snacks) ? "eat" : "sip", src == eater.l_hand)
		self_feed_message(user)
	else
		other_feed_message_start(user, target)
		if (!do_after(user, 30, target, check_for_repeats = FALSE))
			return TRUE
		other_feed_message_finish(user, target)
		var/contained = reagentlist()
		target.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been fed [name] by [user.name] ([user.ckey]). Reagents: [contained]</font>"))
		user.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Fed [name] by [target.name] ([target.ckey]). Reagents: [contained]</font>"))
		msg_admin_attack("[key_name(user)] fed [key_name(target)] with [name]. Reagents: [contained] (INTENT: [uppertext(user.a_intent)]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[user.x];Y=[user.y];Z=[user.z]'>JMP</a>)", key_name(user), key_name(target))
	var/swallowed = reagents.trans_to_mob(target, issmall(target) ? ceil(amount_per_transfer_from_this/2) : amount_per_transfer_from_this, CHEM_INGEST)
	if (swallowed > 0)
		target.bladder += swallowed / 2
	feed_sound(user)
	// Force-fed past what the stomach holds: it comes back up.
	if (target != user && ishuman(target))
		var/mob/living/human/overfed = target
		if (overfed.is_overfed())
			overfed.overfed_vomit(user)
	return TRUE

/// Pours the container's contents into target for user. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/proc/standard_pour_into(var/mob/user, var/atom/target) // This goes into afterattack and yes, it's atom-level
	if (!target.reagents)
		return FALSE
	if (!target.is_open_container() && istype(target, /obj/item/weapon/reagent_containers)) // Ensure we don't splash beakers and similar containers.
		if (istype(target, /obj/item/weapon/reagent_containers/food) && !(istype(target, /obj/item/weapon/reagent_containers/food/drinks) || istype(target, /obj/item/weapon/reagent_containers/food/condiment)))
			to_chat(user, "<span class='notice'>\The [target] is not a container. What were you thinking?</span>")
		else
			to_chat(user, "<span class='notice'>\The [target] is closed.</span>")
		return FALSE
	if (!target.is_open_container()) // Otherwise don't care about splashing.
		if(!ishuman(target)) //Bugfix: Humans appearing as containers when using condiments
			to_chat(user, "<span class='notice'>\The [target] is closed.</span>")
			return FALSE
	if (!reagents || !reagents.total_volume)
		to_chat(user, "<span class='notice'>[src] is empty.</span>")
		return TRUE
	if (!target.reagents.get_free_space())
		to_chat(user, "<span class='notice'>[target] is full.</span>")
		return TRUE
	if (!poison_pour_check(src, target, user)) // poison_food.dm
		return TRUE
	var/trans = reagents.trans_to(target, amount_per_transfer_from_this)
	if (trans)
		arcane_cleansing_pour(target) // arcane_enchant.dm
	if(!ishuman(target)) //Bugfix: Humans appearing as containers when using condiments
		playsound(src,'sound/effects/Liquid_transfer_mono.ogg',50,1)
		user.visible_message("<span class='notice'>[user] pours the contents of [src] into the [target].</span>",
			"<span class='notice'>You transfer [trans] units of the solution to [target].</span>")
	if (istype(target, /obj/item/weapon/reagent_containers/glass/rag)) // fixes rags not updating names after being wet - Kachnov
		var/obj/item/weapon/reagent_containers/glass/rag/R = target
		R.update_name()
	return TRUE
