////////////////////////////////////////////////////////////////////////////////
/// Droppers.
////////////////////////////////////////////////////////////////////////////////
/obj/item/weapon/reagent_containers/dropper
	name = "Dropper"
	desc = "A dropper. Transfers 5 units at a time."
	icon = 'icons/obj/chemical.dmi'
	icon_state = "dropper0"
	amount_per_transfer_from_this = 5
	possible_transfer_amounts = list(1,2,3,4,5)
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_EARS
	volume = 5

	afterattack(var/obj/target, var/mob/user, var/flag)
		if (!target.reagents || !flag) return

		if (reagents.total_volume)

			if (!target.reagents.get_free_space())
				to_chat(user, SPAN_NOTICE("[target] is full."))
				return

			if (!target.is_open_container() && !ismob(target) && !istype(target, /obj/item/weapon/reagent_containers/food) && !istype(target, /obj/item/clothing/mask/smokable/cigarette)) //You can inject humans and food but you can't remove the shit.
				to_chat(user, SPAN_NOTICE("You cannot directly fill this object."))
				return

			var/trans = FALSE

			if (ismob(target))

				var/time = 20 //2/3rds the time of a syringe
				user.visible_message(SPAN_WARNING("[user] is trying to squirt something into [target]'s eyes!"), SPAN_WARNING("You start trying to squirt something into [target]'s eyes"), "You hear the squeezing and squirting of liquid.")

				if (!do_mob(user, target, time) || QDELETED(target) || !user.Adjacent(target))
					return

				if (istype(target, /mob/living/human))
					var/mob/living/human/victim = target

					var/obj/item/safe_thing = eye_shield(victim)
					if (safe_thing)
						trans = reagents.trans_to_obj(safe_thing, amount_per_transfer_from_this)
						user.visible_message(SPAN_WARNING("[user] tries to squirt something into [target]'s eyes, but fails!"), SPAN_WARNING("You fail the squirt and waste [trans] units of the solution."), "You hear the squeezing and squirting of liquid.")
						return

				var/mob/living/M = target
				var/contained = reagentlist()
				M.append_attack_log(text("\[[time_stamp()]\] <font color='orange'>Has been squirted with [name] by [user.name] ([user.ckey]). Reagents: [contained]</font>"))
				user.append_attack_log(text("\[[time_stamp()]\] <font color='red'>Used the [name] to squirt [M.name] ([M.key]). Reagents: [contained]</font>"))
				msg_admin_attack("[user.name] ([user.ckey]) squirted [M.name] ([M.key]) with [name]. Reagents: [contained] (INTENT: [uppertext(user.a_intent)]) (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[user.x];Y=[user.y];Z=[user.z]'>JMP</a>)", user.ckey, M.key)

				trans = reagents.trans_to_mob(target, amount_per_transfer_from_this, CHEM_INGEST)
				user.visible_message(SPAN_WARNING("[user] squirts something into [target]'s eyes!"), SPAN_WARNING("You squirt and transfer [trans] units of the solution."), "You hear the squeezing and squirting of liquid.")


				return

			else
				trans = reagents.trans_to(target, amount_per_transfer_from_this) //sprinkling reagents on generic non-mobs
				to_chat(user, SPAN_NOTICE("You transfer [trans] units of the solution."))

		else // Taking from something

			if (!target.is_open_container() && !istype(target,/obj/structure/reagent_dispensers))
				to_chat(user, SPAN_WARNING("You cannot directly remove reagents from \the [target]."))
				return

			if (!target.reagents || !target.reagents.total_volume)
				to_chat(user, SPAN_WARNING("\The [target] is empty."))
				return

			var/trans = target.reagents.trans_to_obj(src, amount_per_transfer_from_this)

			to_chat(user, SPAN_NOTICE("You fill the dropper with [trans] units of the solution."))

		return

	on_reagent_change()
		update_icon()

	update_icon()
		if (reagents.total_volume)
			icon_state = "dropper1"
		else
			icon_state = "dropper0"

/obj/item/weapon/reagent_containers/dropper/industrial
	name = "Industrial Dropper"
	desc = "A larger dropper. Transfers 10 units."
	amount_per_transfer_from_this = 10
	possible_transfer_amounts = list(1,2,3,4,5,6,7,8,9,10)
	volume = 10

////////////////////////////////////////////////////////////////////////////////
/// Droppers. END
////////////////////////////////////////////////////////////////////////////////

// The worn item that keeps a dropper out of the eyes, outermost first.
/// Returns the item covering victim's eyes, or null.
/obj/item/weapon/reagent_containers/dropper/proc/eye_shield(mob/living/human/victim)
	for (var/obj/item/I in list(victim.head, victim.wear_mask, victim.eyes))
		if (I.body_parts_covered & EYES)
			return I
	return null
