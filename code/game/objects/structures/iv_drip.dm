/obj/structure/iv_drip
	name = "\improper IV drip"
	icon = 'icons/obj/surgery.dmi'
	icon_state = "iv_drip_unhooked"
	anchored = FALSE
	density = FALSE // You can pass through IV drips.
	LAZY_VAR(/mob/living/human, attached)
	var/mode = TRUE // TRUE is injecting, FALSE is taking blood.
	var/obj/item/weapon/reagent_containers/beaker = null // carried

/obj/structure/iv_drip/New()
	..()

/obj/structure/iv_drip/Del()
	processing_objects -= src
	..()

/obj/structure/iv_drip/update_icon()
	if (attached)
		icon_state = "iv_drip"
	else
		icon_state = "iv_drip_unhooked"

	overlays = null

	if (beaker)
		var/datum/reagents/reagents = beaker.reagents
		if (reagents.total_volume)
			var/image/filling = image('icons/obj/surgery.dmi', src, "reagent")

			var/percent = round((reagents.total_volume / beaker.volume) * 100)
			switch(percent)
				if (0 to 9)		filling.icon_state = "reagent0"
				if (10 to 24) 	filling.icon_state = "reagent10"
				if (25 to 49)	filling.icon_state = "reagent25"
				if (50 to 74)	filling.icon_state = "reagent50"
				if (75 to 79)	filling.icon_state = "reagent75"
				if (80 to 90)	filling.icon_state = "reagent80"
				if (91 to INFINITY)	filling.icon_state = "reagent100"

			filling.icon += reagents.get_color()
			overlays += filling

/obj/structure/iv_drip/MouseDrop(over_object, src_location, over_location)
	if (!is_at_floor_level(usr))
		return

	..()

	if (attached)
		// Disconnecting only requires reaching the drip.
		if (!CanMouseDrop(src))
			return
		visible_message("[attached] is detached from \the [src].")
		set_attached_patient(null)
		return

	if (ishuman(over_object) && CanMouseDrop(over_object) && can_reach_patient(over_object))
		visible_message("[usr] attaches \the [src] to \the [over_object].")
		set_attached_patient(over_object)


/obj/structure/iv_drip/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers))
		if (!is_at_floor_level(user))
			return
		if (!isnull(beaker))
			to_chat(user, "There is already a reagent container loaded!")
			return

		var/mob/living/operator = user
		if (!istype(operator) || !operator.transfer_held_item_to(W, src))
			to_chat(user, "You can't attach \the [W] because you can't release it.")
			return
		beaker = W
		to_chat(user, "You attach \the [W] to \the [src].")
		update_icon()
		return
	else
		return ..()

/// Returns TRUE when person is on the floor level and not climbing or on a vehicle deck.
/obj/structure/iv_drip/proc/is_at_floor_level(mob/person)
	// Climbers and roof riders are above their underlying turfs.
	return person && isturf(person.loc) && !los_up_tree(person) && !los_on_vehicle_deck(person)

/// Returns TRUE when patient is adjacent and at floor level.
/obj/structure/iv_drip/proc/can_reach_patient(mob/living/human/patient)
	return is_at_floor_level(patient) && Adjacent(patient)

/// Sets the patient attached to the drip and updates its icon.
/obj/structure/iv_drip/proc/set_attached_patient(mob/living/human/patient)
	SET_LAZY(attached, patient)
	update_icon()
	iv_drip_wake()

/// Puts a drip with a patient on the object loop; an unattached drip does nothing each tick.
/obj/structure/iv_drip/proc/iv_drip_wake()
	if (attached && !QDELETED(src))
		processing_objects |= src

/obj/structure/iv_drip/process_interval(configured_seconds)
	if (!attached)
		return PROCESS_KILL
	return ..()

/obj/structure/iv_drip/after_load()
	..()
	iv_drip_wake()

/obj/structure/iv_drip/process()

	if (attached)

		if (!can_reach_patient(attached))
		/*	visible_message("The needle is ripped out of [attached], doesn't that hurt?")
			attached:apply_damage(3, BRUTE, pick("r_arm", "l_arm"))*/ // this is dumb - Kachnov
			set_attached_patient(null)
			return

	if (attached && beaker)
		// Give blood
		if (mode)
			if (beaker.volume > 0)
				var/transfer_amount = REM
				if (istype(beaker, /obj/item/weapon/reagent_containers/blood))
					// speed up transfer on blood packs
					transfer_amount = 4
				beaker.reagents.trans_to_mob(attached, transfer_amount, CHEM_BLOOD)
				update_icon()

		// Take blood
		else
			var/amount = beaker.reagents.maximum_volume - beaker.reagents.total_volume
			amount = min(amount, 4)
			// If the beaker is full, ping
			if (amount == FALSE)
				if (prob(5)) visible_message("\The [src] pings.")
				return

			var/mob/living/human/T = attached

			if (!istype(T)) return
			if (!T.dna)
				return

			if (T.species.flags & NO_BLOOD)
				return

			// If the human is losing too much blood, beep.
			if (((T.vessel.get_reagent_amount("blood")/T.species.blood_volume)*100) < BLOOD_VOLUME_SAFE)
				visible_message("\The [src] beeps loudly.")

			var/datum/reagent/B = T.take_blood(beaker,amount)

			if (B)
				beaker.reagents.reagent_list |= B
				beaker.reagents.update_total()
				beaker.on_reagent_change()
				beaker.reagents.handle_reactions()
				update_icon()
			else if (prob(5))
				// Name a donor conflict only when there is one; low blood also refuses (#6239).
				var/datum/reagent/blood/held = T.get_blood(beaker.reagents)
				if (held && (!held.data || held.data["donor"] != T))
					visible_message("\The [src] pings. \The [beaker] holds someone else's blood.")
				else
					visible_message("\The [src] pings.")

/obj/structure/iv_drip/attack_hand(mob/user as mob)
	if (beaker)
		if (!is_at_floor_level(user))
			return
		beaker.loc = get_turf(src)
		beaker = null
		update_icon()
	else
		return ..()


/obj/structure/iv_drip/verb/toggle_mode()
	set category = null
	set name = "Toggle Mode"
	set src in view(1)

	if (!istype(usr, /mob/living))
		to_chat(usr, "<span class='warning'>You can't do that.</span>")
		return

	if (usr.stat || !is_at_floor_level(usr) || !Adjacent(usr))
		return

	mode = !mode
	to_chat(usr, "The IV drip is now [mode ? "injecting" : "taking blood"].")

/obj/structure/iv_drip/examine(mob/user)
	..(user)
	if (user != loc && !(src in view(2, user)))
		return

	to_chat(user, "The IV drip is [mode ? "injecting" : "taking blood"].")

	if (beaker)
		if (beaker.reagents && beaker.reagents.reagent_list.len)
			to_chat(user, "<span class='notice'>Attached is \a [beaker] with [beaker.reagents.total_volume] units of liquid.</span>")
		else
			to_chat(user, "<span class='notice'>Attached is an empty [beaker].</span>")
	else
		to_chat(user, "<span class='notice'>No chemicals are attached.</span>")

	to_chat(user, "<span class='notice'>[attached ? attached : "No one"] is attached.</span>")

/obj/structure/iv_drip/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (height && istype(mover) && mover.checkpass(PASSTABLE)) //allow bullets, beams, thrown objects, mice, drones, and the like through.
		return TRUE
	return ..()


///////////////////////////////////////////

/obj/item/weapon/storage/box/bloodpacks
	name = "blood packs bags"
	desc = "This box contains blood packs."
	icon_state = "box"
	New()
		..()
		for (var/i=1, i<=8, i++)
			new /obj/item/weapon/reagent_containers/blood/empty(src)

/obj/item/weapon/reagent_containers/blood
	name = "blood pack"
	desc = "Contains blood used for transfusion."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "bp_empty"
	volume = 200

	var/blood_type = null

	New()
		..()
		if (blood_type != null)
			name = "BloodPack [blood_type]"
			reagents.add_reagent("blood", 200, list("donor"=null,"viruses"=null,"blood_DNA"=null,"blood_type"=blood_type,"resistances"=null,"trace_chem"=null))
			update_icon()

	on_reagent_change()
		update_icon()
		update_blood_label() // emergency_care.dm

	update_icon()
		if (reagents)
			var/percent = round((reagents.total_volume / volume) * 100)
			if (reagents.has_reagent("blood"))
				switch(percent)
					if (0 to 9)			icon_state = "bp_empty"
					if (10 to 50) 		icon_state = "bp_half"
					if (51 to INFINITY)	icon_state = "bp_full"
			else if (reagents.has_reagent("saline_glucose"))
				switch(percent)
					if (0 to 9)			icon_state = "bp_empty"
					if (10 to 50) 		icon_state = "bp_half_saline"
					if (51 to INFINITY)	icon_state = "bp_full_saline"
			
		else
			icon_state = "bp_empty"

/obj/item/weapon/reagent_containers/blood/APlus
	blood_type = "A+"

/obj/item/weapon/reagent_containers/blood/AMinus
	blood_type = "A-"

/obj/item/weapon/reagent_containers/blood/BPlus
	blood_type = "B+"

/obj/item/weapon/reagent_containers/blood/BMinus
	blood_type = "B-"

/obj/item/weapon/reagent_containers/blood/OPlus
	blood_type = "O+"

/obj/item/weapon/reagent_containers/blood/OMinus
	blood_type = "O-"

/obj/item/weapon/reagent_containers/blood/ABPlus
	blood_type = "AB+"

/obj/item/weapon/reagent_containers/blood/ABMinus
	blood_type = "AB-"

/obj/item/weapon/reagent_containers/blood/empty
	name = "empty blood pack"
	desc = "Seems pretty useless... Maybe if there were a way to fill it?"
	icon_state = "bp_empty"

/obj/item/weapon/reagent_containers/blood/saline
	name = "saline glucose pack"
	desc = "Contains a saline glucose solution used for transfusion."
	blood_type = null
	New()
		..()
		name = "saline glucose pack"
		reagents.add_reagent("saline_glucose", 200)
