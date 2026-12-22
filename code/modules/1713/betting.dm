/obj/structure/betting_box
	name = "betting box"
	desc = "A box storing bets on something."
	icon = 'icons/obj/storage.dmi'
	icon_state = "bet_box"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/odd = 2.0 //not used yet
	var/list/storedvalues = list()
	var/list/payvalues = list()
	var/bettingon = "none"
	var/lastodd = 2.0
	var/moneyname = "rubles"
	var/match_running = FALSE
/obj/structure/betting_box/red
	name = "red betting box"
	icon_state = "bet_box_red"
	desc = "A box storing bets on the red."
	bettingon = "red"

/obj/structure/betting_box/blue
	name = "blue betting box"
	icon_state = "bet_box_blue"
	desc = "A box storing bets on the blue."
	bettingon = "blue"

/obj/structure/betting_box/examine(mob/user)
	..()
	to_chat(user, "<b>There is a total of [process_totals()] [moneyname] inside.</b>")

/// Clears all stored bets and resets the odds.
/obj/structure/betting_box/proc/clear_bets()
	odd = 2.0
	storedvalues = list()
	return

/// Works out payouts for this box's bets given the result and the winning and losing totals.
/obj/structure/betting_box/proc/process_results(var/result = "none", var/winning_total = 0, var/losing_total = 0)
	if (result != "none" && result == bettingon)
		for (var/i in storedvalues)
			if (winning_total > 0)
				i[2] += losing_total * i[2] / winning_total
		payvalues += storedvalues
		if (winning_total > 0)
			lastodd = (losing_total / winning_total) + 1
		clear_bets()
		return
	else
		clear_bets()
		return
/// Returns the total amount currently bet in this box.
/obj/structure/betting_box/proc/process_totals()
	if (!storedvalues.len)
		return 0
	var/tmptotal = 0
	for (var/i in storedvalues)
		tmptotal += i[2]
	return tmptotal

/obj/structure/betting_box/attack_hand(var/mob/living/human/H)
	if (!ishuman(H))
		return
	for(var/i in payvalues)
		if (i[1] == H && i[2]>0)
			var/obj/item/stack/money/rubles/RB = new /obj/item/stack/money/rubles(H)
			RB.amount = i[2]
			H.put_in_active_hand(RB)
			i[2]=0
			to_chat(H, "You withdraw [RB] rubles.")
			return
/obj/structure/betting_box/attackby(var/obj/item/I,var/mob/living/human/H)
	if (!istype(I, /obj/item/stack/money))
		return
	else if (match_running)
		return
	else
		var/obj/item/stack/money/M = I
		var/done = FALSE
		for(var/i in storedvalues)
			if (i[1] == H)
				i[2] += M.amount*M.value
				qdel(I)
				done = TRUE
				return
		if (!done)
			var/list/tlist = list(H, M.amount*M.value)
			storedvalues += list(tlist)
			qdel(I)
			return
	..()

////////////////////////////////////////////////////////////////
/obj/effect/bet_processor
	name = "bet processor"
	desc = "processes boxing matches in this area."
	icon = 'icons/mob/screen/effects.dmi'
	icon_state = "x"
	invisibility = 101
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/match_running = FALSE
	var/area/curr_area = null
	var/mob/living/human/red_player = null
	var/mob/living/human/blue_player = null
	var/mob/living/human/last_red_player = null
	var/mob/living/human/last_blue_player = null

/obj/effect/bet_processor/New()
	..()
	curr_area = get_area(loc)
	process_combats()

/// Looks for two fighters in the arena and starts a match when ready.
/obj/effect/bet_processor/proc/process_combats()
	if (!match_running)
		var/found = 0
		var/found_players = 0
		red_player = null
		blue_player = null
		for(var/mob/living/human/H in curr_area)
			found++
			if (istype(H.w_uniform, /obj/item/clothing/under/blue_shorts))
				found_players++
				blue_player = H
			if (istype(H.w_uniform, /obj/item/clothing/under/red_shorts))
				found_players++
				red_player = H

		if (!(last_red_player in curr_area) || !(last_blue_player in curr_area))
			last_red_player = null
			last_blue_player = null
		if (found == 2 && found_players == 2 && red_player && blue_player && red_player != blue_player && !(last_red_player && last_blue_player && ((red_player == last_red_player && blue_player == last_blue_player) || (red_player == last_blue_player && blue_player == last_red_player))))
			match_running = TRUE
			start_match()
		else
			spawn(10)
				process_combats()
	else
		return

/// Announces the match between the red and blue players and closes betting.
/obj/effect/bet_processor/proc/start_match()
	blue_player.visible_message("<big>A combat is starting between [red_player.real_name] (red) and [blue_player.real_name] (blue)!</big>")
	for (var/obj/structure/betting_box/BB in range(5,src))
		BB.match_running = TRUE
	if (istype(map, /obj/map_metadata/gulag13))
		var/obj/map_metadata/gulag13/G = map
		G.gracedown1 = FALSE
	process_match()
	return

/// Settles all nearby betting boxes for the match result.
/obj/effect/bet_processor/proc/settle_match(var/result)
	var/list/boxes = list()
	var/winning_total = 0
	var/losing_total = 0
	for (var/obj/structure/betting_box/BB in range(5, src))
		boxes += BB
		if (BB.bettingon == result)
			winning_total += BB.process_totals()
		else if (BB.bettingon == (result == "red" ? "blue" : "red"))
			losing_total += BB.process_totals()
	for (var/obj/structure/betting_box/BB in boxes)
		if (result != "none") // no winner: the bets stay in for the next match
			BB.process_results(result, winning_total, losing_total)
		BB.match_running = FALSE
	last_red_player = red_player
	last_blue_player = blue_player
	match_running = FALSE
	if (istype(map, /obj/map_metadata/gulag13))
		var/obj/map_metadata/gulag13/G = map
		G.gracedown1 = TRUE
	spawn(10)
		process_combats()

/// Checks the running match and declares a winner when a fighter is down or surrenders.
/obj/effect/bet_processor/proc/process_match()
	if (match_running)
		// A fighter who no longer exists loses, or the boxes would stay shut.
		if (QDELETED(red_player) || QDELETED(blue_player))
			if (!QDELETED(blue_player))
				blue_player.visible_message("<big>The <font color='blue'>Blue Player</font> ([blue_player.real_name]) wins!</big>")
				settle_match("blue")
			else if (!QDELETED(red_player))
				red_player.visible_message("<big>The <font color='red'>Red Player</font> ([red_player.real_name]) wins!</big>")
				settle_match("red")
			else
				settle_match("none")
			return
		for(var/mob/living/human/H in curr_area)
			if (H.stat != CONSCIOUS || H.surrendered)
				if (H == red_player)
					H.visible_message("<big>The <font color='blue'>Blue Player</font> ([blue_player.real_name]) wins!</big>")
					settle_match("blue")
					return
				else if (H == blue_player)
					H.visible_message("<big>The <font color='red'>Red Player</font> ([red_player.real_name]) wins!</big>")
					settle_match("red")
					return
		spawn(10)
			process_match()
	else
		return
