/datum/currency_list //A list of all the custom fiat currencies in the world, structured as a list of lists.
	var/list/list/currency_list = list()

/* an example of what the list looks like
/datum/currency_list
	var/list/currency_list = list(
		"civ13d" = list("Civ13 Dollar", "Civ13 Dollar", "The official currency of Civilization 13", "5dollar", 1, 0),
		"dciv13" = list("Dollar Civ13", "Dollar Civ13", "The unofficial currency of 13 Civilizations", "ruble_alt", 0, 0)
	)
*/

var/global/datum/currency_list/fiat = new()

// The list itself is not saved. Printers and notes are, so each puts its own
// currency back on the list when a saved world loads (or when a note arrives
// from another land). A seventh entry marks a record that was only worked out
// from an old printer's name; the first note of that currency replaces it.
/// Puts currency id back on the list from a saved printer or note. An existing record is kept unless it was a guess.
/proc/fiat_restore(id, list/record)
	if (!istext(id) || !length(id) || !islist(record) || record.len < 6)
		return
	var/list/known = fiat.currency_list[id]
	if (!islist(known))
		fiat.currency_list[id] = record.Copy()
	else if (known.len >= 7 && record.len < 7)
		var/active = known[5]
		known = record.Copy()
		known[5] = active
		fiat.currency_list[id] = known

/obj/item/stack/money/fiat
	name = "fiat money"
	desc = "Fiat money."
	singular_name = "money"
	amount = 1
	max_amount = 1000000
	value = 0
	var/fiat_id
	flags = CONDUCT

/** Constructor for fiat currency stacks. Initializes name, description, and icon_state based on the global fiat registry. */
/obj/item/stack/money/fiat/New(loc, _amount, _fiat_id)
	..()
	if(_fiat_id)
		fiat_id = _fiat_id
	if (_amount)
		amount = _amount
	if(fiat_id && (fiat_id in fiat.currency_list))
		name = fiat.currency_list[fiat_id][1]
		singular_name = fiat.currency_list[fiat_id][2]
		desc = "[fiat.currency_list[fiat_id][3]]. The ID number of this currency is [fiat_id]."
		icon_state = fiat.currency_list[fiat_id][4]
		if (fiat.currency_list[fiat_id].len >= 6)
			value = fiat.currency_list[fiat_id][6]
	else if (!restoring) // a loaded note gets its id and name from the save
		name = "This is broken, contact an admin."
		singular_name = "This is broken, contact an admin."
		desc = "This is broken, contact an admin."
		message_admins("Fiat currency was created without a valid fiat_id var!")

/obj/item/stack/money/fiat/after_load()
	..()
	if (!fiat_id)
		return
	var/plain_desc = desc
	var/cut = findtext(plain_desc, ". The ID number of this currency is ")
	if (cut)
		plain_desc = copytext(plain_desc, 1, cut)
	fiat_restore(fiat_id, list(name, singular_name, plain_desc, icon_state, 0, value))

/** Handles merging this fiat stack with another stack of the same currency type. */
/obj/item/stack/money/fiat/attackby(obj/item/stack/money/fiat/W as obj, mob/user as mob)
	if (istype(W, type) && W.fiat_id == src.fiat_id)
		var/obj/item/stack/S = W
		merge(S)
		S.update_icon()
		S.update_strings()
		src.update_icon()
		src.update_strings()
		spawn(0) //give the stacks a chance to delete themselves if necessary
			if (S && usr.using_object == S)
				S.interact(usr)
			if (src && usr.using_object == src)
				interact(usr)
	else
		return

/** Creates a new stack with a specified amount, subtracting it from the current stack's total. */
/obj/item/stack/money/fiat/split(var/_amount)
	if (!amount)
		return null
	if (_amount)
		_amount = min(_amount, amount)
		if (_amount <= 0)
			return FALSE
		var/obj/item/stack/money/fiat/S = new(null, _amount, src.fiat_id)
		S.color = color
		if (prob(_amount/amount * 100))
			transfer_fingerprints_to(S)
			if (blood_DNA)
				S.blood_DNA |= blood_DNA
		amount -= _amount
		if (amount <= 0)
			qdel(src)
		return S
	else
		return FALSE

/obj/structure/money_printer
	name = "money printer"
	desc = "This prints money. It currently contains 0 cloth."
	icon = 'icons/obj/structures.dmi'
	icon_state = "printingpress0"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/fiat_id
	var/cloth = 0
	var/real_money_inside = 0
	var/exchange_rate = 1
	var/list/currency_record // this printer's entry in the currency list, saved with it

/obj/structure/money_printer/after_load()
	..()
	if (!fiat_id)
		return
	if (!islist(currency_record) || currency_record.len < 6)
		var/title = replacetext(name, " printer", "")
		fiat_restore(fiat_id, list(title, title, title, "dollar", 1, 0, TRUE))
	else
		fiat_restore(fiat_id, currency_record)
	var/list/record = fiat.currency_list[fiat_id]
	record[5] = 1

/** Prompts the user for an amount to print and converts stored cloth into new fiat currency banknotes. */
/obj/structure/money_printer/proc/print_money(user)
	var/nm
	var/num = player_input(user, "How much money do you want to print?", "Printing", nm, "num", null, FALSE)
	num = round(num)
	if (num <= 0)
		return
	else
		var/cloth_remaining = (cloth - num*0.01)
		if (fiat_id && (fiat_id in fiat.currency_list) && cloth_remaining >= 0)
			cloth = cloth_remaining
			desc = "This prints money. It currently contains [cloth] cloth."
			new/obj/item/stack/money/fiat(loc, num, fiat_id)
			playsound(loc, 'sound/machines/vending_drop.ogg', 100, TRUE)
			return
		else if (cloth_remaining < 0)
			to_chat(user, "You do not have enough cloth in the machine to produce that much currency! The maximum you can currently produce is [cloth*100]")
			return
		else
			to_chat(user, "That currency does not exist or the printer is not configured.")
			return

/** Real money types this printer pays out on the current map, largest value first. */
/obj/structure/money_printer/proc/real_money_denominations()
	if (map && (map.ID == MAP_THE_ART_OF_THE_DEAL || map.ID == MAP_KANDAHAR))
		return list(/obj/item/stack/money/dollar)
	if (map && (map.ID == MAP_GULAG13 || map.ID == MAP_PEPELSIBIRSK))
		return list(/obj/item/stack/money/rubles)
	return list(/obj/item/stack/money/goldcoin, /obj/item/stack/money/silvercoin, /obj/item/stack/money/coppercoin)

/** Splits a value into whole coins or notes, largest first. Returns a list of type = count. */
/obj/structure/money_printer/proc/real_money_payout(value)
	var/list/payout = list()
	if (value <= 0)
		return payout
	var/remaining = value
	for (var/money_type in real_money_denominations())
		var/obj/item/stack/money/M = money_type
		var/unit = initial(M.value)
		if (unit <= 0)
			continue
		// The small epsilon keeps 0.1-coin sums from flooring one coin short.
		var/count = round((remaining + 0.0001) / unit)
		if (count > 0)
			payout[money_type] = count
			remaining = max(0, remaining - count * unit)
	return payout

/** Total value of a payout list from real_money_payout(). */
/obj/structure/money_printer/proc/real_money_payout_value(list/payout)
	var/total = 0
	for (var/money_type in payout)
		var/obj/item/stack/money/M = money_type
		total += payout[money_type] * initial(M.value)
	return round(total, 0.01)

/** Spawns physical currency (coins, dollars or rubles) worth up to the provided value and
 * returns the value actually paid out. A remainder no coin or note can represent is not paid,
 * so callers deduct only the returned value from the printer's backing (issue 6973). */
/obj/structure/money_printer/proc/dispense_real_money(dispense_value)
	var/list/payout = real_money_payout(dispense_value)
	for (var/money_type in payout)
		var/left = payout[money_type]
		while (left > 0)
			var/obj/item/stack/money/NM = new money_type(loc)
			NM.amount = min(left, max(1, NM.max_amount))
			left -= NM.amount
			NM.update_icon()
	return real_money_payout_value(payout)

/** Renders the management menu for money printers, allowing for printing, withdrawals, and rate adjustment. */
/obj/structure/money_printer/proc/display_ui(user)
	var/list/choices = list("Cancel", "Print money", "Change Exchange Rate")
	if (real_money_inside > 0)
		choices += "Withdraw real money"
	var/choice = WWinput(user, "Pick an option", "Money Printer", "Cancel", choices)
	if (choice == "Cancel")
		return
	else if (choice == "Print money")
		print_money(user)
		return
	else if (choice == "Withdraw real money")
		if (real_money_inside > 0)
			var/paid = dispense_real_money(real_money_inside)
			if (paid <= 0)
				to_chat(user, "The [real_money_inside] real money value left in this printer is too small to pay out in coins or notes.")
				return
			real_money_inside = max(0, round(real_money_inside - paid, 0.01))
			if (real_money_inside > 0)
				to_chat(user, "You withdraw [paid] in real money. The remaining [real_money_inside] is too small to pay out and stays in the printer.")
			else
				to_chat(user, "You withdraw the real money backing this printer.")
		return
	else if (choice == "Change Exchange Rate")
		var/new_rate = player_input(user, "What should the exchange rate be? This determines how much real money value (e.g. silver coins) is dispensed per 1 banknote inserted into this printer.", "Exchange Rate", exchange_rate, "num", null, FALSE)
		if (new_rate >= 0)
			exchange_rate = new_rate
			to_chat(user, "The exchange rate is now set to [exchange_rate].")
		return

/** Configures a new currency for an uninitialized printer or opens the management menu for configured ones. */
/obj/structure/money_printer/attack_hand(var/mob/living/human/user as mob)
	if(fiat_id)
		display_ui(user)
	else
		var/cd
		var/currency_code = sanitize(player_input(user, "Input the ID for your currency. You can use any text.", "Currency Creation", cd, "text", null, FALSE))
		if (!currency_code || currency_code == "")
			return
		var/currency_exists = 0
		var/currency_revival = 0
		for(var/codes in fiat.currency_list)
			if(codes == currency_code)
				if (fiat.currency_list[codes][5] == 1)
					to_chat(user, "That currency already exists.")
					currency_exists = 1
					break
				else
					currency_revival = 1
					break

		if(currency_exists == 0)
			fiat_id = currency_code
			if (currency_revival == 1)
				fiat.currency_list[fiat_id][5] = 1
				currency_record = fiat.currency_list[fiat_id]
				name = "[fiat.currency_list[fiat_id][1]] printer"
				to_chat(user, "You rebuild the printer for the [fiat.currency_list[fiat_id][1]].")
				return
			else
				var/list/currency_icons = list(
					list("Spanish Real", "dollar"),
					list("Spanish Dollar", "5dollar"),
					list("Escudo", "20dollar"),
					list("Doubloon", "50dollar"),
					list("Soviet Ruble", "ruble"),
					list("Ruble (alt)", "ruble_alt"),
				)

				var/currencyname
				var/currency_name = sanitize(player_input(user, "Please provide the name of your currency.", "Currency Creation", currencyname, "text", null, FALSE))

				var/currencysingular
				var/currency_singular = sanitize(player_input(user, "Please provide the singular form of your currency's name (e.g. 'dollar', 'pound', 'peso', or 'ruble').", "Currency Creation", currencysingular, "text", null, FALSE))

				var/currencydesc
				var/currency_desc = sanitize(player_input(user, "Please provide your currency's description (without a period at the end).", "Currency Creation", currencydesc, "text", null, FALSE))

				var/list/display = list()
				for (var/list/i in currency_icons)
					display += "[i[1]]"
				var/currency_icon = WWinput(user, "What should our currency look like?", "Currency Creation", "U.S. Dollar", display)
				for(var/list/i2 in currency_icons)
					if (i2[1]== currency_icon)
						currency_icon = i2

				var/list/currency_to_add = list(currency_name, currency_singular, currency_desc, currency_icon[2], 1, 0)
				fiat.currency_list[fiat_id] = currency_to_add
				currency_record = currency_to_add
				name = "[fiat.currency_list[fiat_id][1]] printer"
				return
		return

/** Handles inserting cloth for printing, fiat for exchange, or real money (gold/silver) to serve as reserves. */
/obj/structure/money_printer/attackby(var/obj/item/stack/I as obj, var/mob/living/human/user as mob)
	if (I.amount > 0 && is_cloth_sheet(I))
		var/inserted = I.amount
		if (!I.use(inserted)) return
		cloth += inserted
		playsound(user, 'sound/machines/button.ogg', 100, TRUE)
		to_chat(user, "You insert [inserted] cloth into the machine. It now contains [cloth] cloth.")
		desc = "This prints money. It currently contains [cloth] cloth."
		return
	else if (I.amount && istype(I, /obj/item/stack/money/fiat))
		var/obj/item/stack/money/fiat/F = I
		if (F.fiat_id == fiat_id)
			if (exchange_rate <= 0)
				to_chat(user, "This printer's exchange rate is currently set to 0. It will not exchange fiat for real money.")
				return
			var/fiat_value = F.amount * exchange_rate
			if (real_money_inside >= fiat_value)
				var/payable = real_money_payout_value(real_money_payout(fiat_value))
				if (payable <= 0)
					to_chat(user, "That is too little fiat to pay out in coins or notes at this exchange rate.")
					return
				var/paid = dispense_real_money(fiat_value)
				real_money_inside = max(0, round(real_money_inside - paid, 0.01))
				if (paid < fiat_value)
					to_chat(user, "You insert the fiat money and receive [paid] of its [fiat_value] backing in real money; the rest is too small to pay out and stays in the printer.")
				else
					to_chat(user, "You insert the fiat money and receive its backing in real money.")
				qdel(F)
				return
			else
				to_chat(user, "There are insufficient reserves to accept the exchange. The printer needs [fiat_value] real money value to back this, but only has [real_money_inside].")
				return
		else
			to_chat(user, "This printer does not accept this type of fiat.")
			return
	else if (I.amount && istype(I, /obj/item/stack/money))
		var/obj/item/stack/money/M = I
		real_money_inside += M.amount * M.value
		to_chat(user, "You insert real money to back the fiat currency. The printer now holds [real_money_inside] in real money value.")
		qdel(M)
		return
	else
		to_chat(user, "Banknotes are made of cloth, not [I.name].")
		return

/obj/structure/money_printer/Destroy()
	if(fiat_id)
		if (fiat_id in fiat.currency_list)
			fiat.currency_list[fiat_id][5] = 0
	return ..()