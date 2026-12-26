///////////////Slot machine//////////////

//Prop object

/obj/structure/props/slot_machine
	name = "slot machine"
	desc = "Gambling for the antisocial."
	icon_state = "slotmachine0"
	density = TRUE
	anchored = TRUE
	not_disassemblable = FALSE

/obj/machinery/slotmachine
	needs_world_init = TRUE
	name = "slot machine"
	desc = "Wasting your money with style."
	icon = 'icons/obj/machines/slotmachine.dmi'
	icon_state = "slotmachine"
	density = TRUE
	anchored = TRUE
	var/spinning = FALSE
	var/bet = 0
	var/jackpot = 0
	var/plays = 0
	var/slots = list()
	var/variants = list("Diamond", "Heart", "Cherry","Bar","Lemon", "Watermelon", "Seven")
	var/weights = list("Diamond" = 10, "Heart" = 8, "Cherry" = 8,"Bar" = 6,"Lemon" = 4, "Watermelon" = 2, "Seven" = 1)
	var/icon_type

/obj/machinery/slotmachine/New()
	..()
	icon_type = initial(icon_state)

/obj/machinery/slotmachine/initialize()
	. = ..()
	jackpot = rand(1000,3000)
	plays = rand(10,50)
	slots = list("1" = "Seven","2" = "Seven","3" = "Seven")
	update_icon()

/*/obj/machinery/slotmachine/power_change()
	..()
	if(stat & BROKEN)
		icon_state = "[icon_type]_broken"
	else
		if( !(stat & NOPOWER) )
			icon_state = icon_type
		else
			spawn(rand(0, 15))
				icon_state = "[icon_type]_off"*/ // To be reworked if there will be powered slot machines subtypes

/obj/machinery/slotmachine/update_icon()
	overlays.Cut()
	//From left to right
	var/offset = -6
	var/image/img
	for(var/slot in slots)
		img = new/image(icon, "slot_[slots[slot]]")
		img.pixel_x += offset
		overlays += img
		offset += 6

/// Returns TRUE when all slots show the same symbol.
/obj/machinery/slotmachine/proc/check_streak()
	var/win_slot = null
	for(var/slot in slots)
		if(win_slot == null)
			win_slot = slots[slot]
		else if (win_slot != slots[slot])
			return FALSE
	return TRUE

/// Sets every slot to the spinning image.
/obj/machinery/slotmachine/proc/set_spin_overlay()
	for(var/slot in slots)
		slots[slot] = "spin"
	update_icon()

/// Sets the machine's icon to the lever-pulled state.
/obj/machinery/slotmachine/proc/set_pull_overlay()
	icon_state = "[icon_type]_pull"
	update_icon()

/// Reveals the slot symbols one at a time with a delay.
/obj/machinery/slotmachine/proc/set_slots_overlay()
	var/last_slot = null
	for(var/slot in slots)
		sleep(10)
		if(prob(plays) && (last_slot != null))
			plays = 0
			slots[slot] = last_slot
		else
			slots[slot] = pick(variants)
			last_slot = slots[slot]
		icon_state = "[icon_type]"

		update_icon()

		src.visible_message(SPAN_NOTICE("The reel stops at... \the [slots[slot]]!"))

		playsound(src.loc, 'sound/machines/ping.ogg', 50, 1)

/// Pays user if the slots form a winning streak. Returns TRUE when something was won.
/obj/machinery/slotmachine/proc/check_win(mob/living/user)
	if(check_streak())
		playsound(src.loc, 'sound/machines/ping.ogg', 50, 1)
		var/weight = weights[slots["1"]]
		var/prize = bet * weight

		if (slots["1"] == "Seven") //Case of jackpot hitting, prize is equal to total jackpot
			prize = jackpot
			jackpot = 0
			src.visible_message("<b>[name]</b> states, \" JACKPOT!!! Congratulations!\"")
		else//regular small win, jackpot increased
			src.visible_message("<b>[name]</b> states, \"Congratulations! You have won [prize] dollars!\"")
		var/obj/item/stack/money/dollar/D = new /obj/item/stack/money/dollar(user)
		if (map.ID == MAP_THE_ART_OF_THE_DEAL)
			D.amount = prize/5
		else
			D.amount = prize
		user.put_in_active_hand(D)
		return TRUE
	else
		return FALSE

/// Runs a spin for user: shows the result, pays winnings or adds the bet to the jackpot.
/obj/machinery/slotmachine/proc/pull_lever(mob/living/user)
	sleep(5)
	if(!check_win(user))// if we have not won anything - jackpot or regular bet
		playsound(src.loc, 'sound/machines/buzz-sigh.ogg', 50, 1)
		src.visible_message("<b>[name]</b> states, \"Sorry, maybe, next time..\"")
		jackpot += bet

/obj/machinery/slotmachine/attack_hand(mob/living/user)
	if (spinning)
		to_chat(user, SPAN_WARNING("It is currently spinning."))
		return

	if (bet == 0)
		to_chat(user, SPAN_NOTICE("Today's jackpot: [jackpot] $. Insert 1 to 1000 dollars."))
	else
		spinning = TRUE
		plays++

		src.visible_message("<b>[name]</b> states, \"Your bet is [bet] $. Good luck!\"")
		playsound(src.loc, 'sound/machines/click.ogg', 50, 1)

		set_spin_overlay()
		
		set_pull_overlay()

		set_slots_overlay()

		pull_lever(user)

	src.add_fingerprint(user)
	update_icon()
	bet = 0
	spinning = FALSE

/obj/machinery/slotmachine/attackby(obj/item/W, mob/living/user)
	if (spinning)
		return

	if (map && map.ID == MAP_WIZARD_BOY && (istype(W, /obj/item/stack/money/goldcoin) || istype(W, /obj/item/stack/money/silvercoin)))
		var/obj/item/stack/money/silvercoin/D = W
		insert_wager(D, user, D.value * D.amount, "silver coins")
	if (istype(W, /obj/item/stack/money/dollar/))
		var/obj/item/stack/money/dollar/D = W
		var/worth = D.value * D.amount
		if (map.ID == MAP_THE_ART_OF_THE_DEAL)
			worth = (D.value/4) * D.amount
		insert_wager(D, user, worth, "dollars")
	else
		return // To be extended for destruction and deconstruction
	src.add_fingerprint(user)

/// Adds a wager worth currency from payment by user to the current bet, up to the 1000 limit.
/obj/machinery/slotmachine/proc/insert_wager(obj/item/stack/money/payment, mob/living/user, worth, currency)
	if ((worth > 0) && (bet + worth <= 1000))
		to_chat(user, SPAN_NOTICE("You insert [worth] [currency] into the [src]."))
		bet += worth
		user.drop_from_inventory(payment)
		qdel(payment)
	else
		to_chat(user, SPAN_WARNING("You must bet 1 to [1000 - bet] [currency]! Can't insert [worth], that's too much."))
