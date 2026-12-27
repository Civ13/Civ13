/obj/structure/supplybook
	name = "supply orders book"
	desc = "Use this to request supplies to be delivered to the colony. Only merchants have access to it and only the governor can order ammunition."
	icon = 'icons/obj/structures.dmi'
	icon_state = "supplybook"
	var/money = 0
	var/marketval = 0
	density = TRUE
	anchored = TRUE
	var/factionarea = "SupplyRN"
	var/import_tax_rate = 0
	var/faction = "civilian"
	var/faction_treasury = "TreasuryRN"
	not_movable = TRUE
	not_disassemblable = TRUE
	var/list/items_for_sale = list( //type (governor/merchant/all), name, path, price
		list("merchant","wood crate", /obj/structure/closet/crate/wood,120),
		list("merchant","iron crate", /obj/structure/closet/crate/iron,330),
		list("merchant","glass crate", /obj/structure/closet/crate/glass,330),
		list("merchant","stone crate", /obj/structure/closet/crate/stone,130),
		list("merchant","vegetables crate", /obj/structure/closet/crate/rations/vegetables,60),
		list("merchant","fruits crate", /obj/structure/closet/crate/rations/fruits,66),
		list("merchant","biscuits crate", /obj/structure/closet/crate/rations/biscuits,50),
		list("merchant","beer crate", /obj/structure/closet/crate/rations/beer,60),
		list("merchant","ale crate", /obj/structure/closet/crate/rations/ale,70),

		list("merchant","cow", /mob/living/simple_animal/cattle/cow,160),
		list("merchant","bull", /mob/living/simple_animal/cattle/bull,150),
		list("merchant","sheep ram", /mob/living/simple_animal/sheep,80),
		list("merchant","sheep ewe", /mob/living/simple_animal/sheep/female,90),
		list("merchant","pig boar", /mob/living/simple_animal/pig_boar,100),
		list("merchant","pig gilt", /mob/living/simple_animal/pig_gilt,110),
		list("merchant","hen", /mob/living/simple_animal/chicken,50),
		list("merchant","rooster", /mob/living/simple_animal/rooster,40),
		list("merchant","horse", /mob/living/simple_animal/horse,200),
		list("merchant","brick crate", /obj/structure/closet/crate/brick,140),
		list("merchant","medical supplies", /obj/item/weapon/storage/firstaid/adv,150),

		list("governor","gunpowder barrel", /obj/item/weapon/reagent_containers/glass/barrel/gunpowder,230),
		list("governor","musket ammo crate (25)", /obj/structure/closet/crate/musketball,100),
		list("governor","pistol ammo crate (25)", /obj/structure/closet/crate/musketball_pistol,60),
		list("governor","blunderbuss ammo crate (15)", /obj/structure/closet/crate/blunderbuss_ammo,60),
		list("governor","grenade crate (10)", /obj/structure/closet/crate/grenades,110),
		list("governor","cannonball crate (10)", /obj/structure/closet/crate/cannonball,175),
		list("governor","pistol crate (5)", /obj/structure/closet/crate/pistols,385),
		list("governor","musket crate (5)", /obj/structure/closet/crate/muskets,550),
		list("governor","musketoon crate (5)", /obj/structure/closet/crate/musketoons,440),
		list("governor","blunderbuss crate (5)", /obj/structure/closet/crate/blunderbusses,495),
	)

/obj/structure/supplybook/New()
	src.import_tax_rate = global.global_import_tax
	return ..()

/obj/structure/exportbook
	name = "exporting book"
	desc = "Use this to export colony products and exchange money. Only merchants and governors have access to it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "supplybook2"
	var/money = 0
	var/marketval = 0
	var/moneyin = 0
	density = TRUE
	anchored = TRUE
	var/export_tax_rate = 0
	var/faction = "civilian"
	var/faction_treasury = "TreasuryRN"
	var/tmp/done = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
/obj/structure/exportbook/New()
	refresh_tax_rate()
	return ..()

/// Refreshes the import tax rate from the global tax setting.
/obj/structure/supplybook/proc/refresh_tax_rate()
	src.import_tax_rate = global.global_import_tax

/// Refreshes the export tax rate from the global tax setting.
/obj/structure/exportbook/proc/refresh_tax_rate()
	src.export_tax_rate = global.global_export_tax

/// Pays out deposited money change in age-appropriate denominations.
/obj/structure/supplybook/proc/dispense_change(mob/user)
	if (money <= 0)
		money = 0
		return
	if (money > 1600)
		if (user)
			to_chat(user, "Too much money to pay you back! Buy something else to reduce the money deposited.")
		return
	if (money <= 50)
		if (map.ordinal_age >= 4)
			if (round(money / 4) >= 1)
				new/obj/item/stack/money/real(loc, round(money / 4)) // 1 Dollar Bills
			if (((money / 4) - round(money / 4)) > 0)
				new/obj/item/stack/money/cents(loc, round(((money / 4) - round(money / 4)), 0.01) * 100) // Cents
		else
			new/obj/item/stack/money/real(loc, money)
	else if (money <= 400)
		if (map.ordinal_age >= 4)
			if (round(money / 20) >= 1)
				new/obj/item/stack/money/dollar(loc, round(money / 20)) // 5 Dollar Bill
			if (round((money % 20) / 4) >= 1)
				new/obj/item/stack/money/real(loc, round((money % 20) / 4)) // 1 Dollar Bill
			if (((money / 4) - round(money / 4)) > 0)
				new/obj/item/stack/money/cents(loc, round(((money / 4) - round(money / 4)), 0.01) * 100) // Cents
		else if (map.ordinal_age == 3)
			new/obj/item/stack/money/dollar(loc, money / 8)
		else
			new/obj/item/stack/money/dollar(loc, money / 4)
	else if (money <= 800)
		if (map.ordinal_age >= 4)
			if (round(money / 80) >= 1)
				new/obj/item/stack/money/escudo(loc, round(money / 80)) // 20 Dollar Bill
			if (round((money % 80) / 20) >= 1)
				new/obj/item/stack/money/dollar(loc, round((money % 80) / 20)) // 5 Dollar Bill
			if (round(((money % 80) % 20) / 4) >= 1)
				new/obj/item/stack/money/real(loc, round(((money % 80) % 20) / 4)) // 1 Dollar Bill
			if (((money / 4) - round(money / 4)) > 0)
				new/obj/item/stack/money/cents(loc, round(((money / 4) - round(money / 4)), 0.01) * 100) // Cents
		else if (map.ordinal_age == 3)
			new/obj/item/stack/money/escudo(loc, money / 16)
		else
			new/obj/item/stack/money/escudo(loc, money / 60)
	else
		if (map.ordinal_age >= 4)
			if (round(money / 200) >= 1)
				new/obj/item/stack/money/doubloon(loc, round(money / 200)) // 50 Dollar Bill
			if (round((money % 200) / 80) >= 1)
				new/obj/item/stack/money/escudo(loc, round((money % 200) / 80)) // 20 Dollar Bill
			if (round(((money % 200) % 80) / 20) >= 1)
				new/obj/item/stack/money/dollar(loc, round(((money % 200) % 80) / 20)) // 5 Dollar Bill
			if (round((((money % 200) % 80) % 20) / 4) >= 1)
				new/obj/item/stack/money/real(loc, round((((money % 200) % 80) % 20) / 4)) // 1 Dollar Bill
			if (((money / 4) - round(money / 4)) > 0)
				new/obj/item/stack/money/cents(loc, round(((money / 4) - round(money / 4)), 0.01) * 100) // Cents
		else if (map.ordinal_age == 3)
			new/obj/item/stack/money/doubloon(loc, money / 32)
		else
			new/obj/item/stack/money/doubloon(loc, money / 120)
	money = 0

/// Delivers import tax proceeds to the faction treasury turf when present.
/obj/structure/supplybook/proc/pay_import_tax(base_price)
	var/tax_units = base_price * (import_tax_rate / 100)
	if (import_tax_rate <= 0 || tax_units <= 0)
		return
	var/list/fturfs = latejoin_turfs[faction_treasury]
	if (!islist(fturfs) || !fturfs.len)
		return
	var/turf/spawnpointa = get_turf(pick(fturfs))
	if (!spawnpointa)
		return
	if (map.ordinal_age >= 4)
		if (round(tax_units / 4) >= 1)
			new/obj/item/stack/money/real(spawnpointa, round(tax_units / 4))
		if (((tax_units / 4) - round(tax_units / 4)) > 0)
			new/obj/item/stack/money/cents(spawnpointa, round(((tax_units / 4) - round(tax_units / 4)), 0.01) * 100)
	else
		new/obj/item/stack/money/real(spawnpointa, tax_units)

/obj/structure/supplybook/craftable
	faction_treasury = "craftable"
	factionarea = "craftable"
	icon = 'icons/misc/support.dmi'
	icon_state = "supplybook"
	not_movable = FALSE
	not_disassemblable = TRUE
/obj/structure/supplybook/attack_hand(var/mob/living/human/user as mob)
	if (user.original_job_title != "Gobernador" && user.original_job_title != "Governador" && user.original_job_title != "Governeur" && user.original_job_title != "Governor" && user.original_job_title != "British Governor" && user.original_job_title != "British Merchant"  && user.original_job_title != "Merchant" && user.original_job_title != "Trader" && user.original_job_title != "Mercador" && user.original_job_title != "Comerciante" && user.original_job_title != "Marchand" && user.original_job_title != "Mayor" && user.original_job_title != "Kaufmann" && user.original_job_title != "Freiherr" && user.original_job_title != "Pirate Quartermaster")
		to_chat(user, "Only the merchants have access to the international shipping companies. Negotiate with one.")
		return

	var/list/final_list = list()
	var/money_string = "reales"
	var/age_modifier = 1 //since dollars are worth 1/4 reales
	if (map.ordinal_age >= 4)
		money_string = "dollars"
		age_modifier = 4
	var/list/display = list() // The products to be displayed, includes name of crate and price
	if (user.original_job_title != "Gobernador" && user.original_job_title != "Governador" && user.original_job_title != "Governeur" && user.original_job_title != "Governor" && user.original_job_title != "British Governor" && user.original_job_title != "Mayor" && user.original_job_title != "Freiherr")
		refresh_tax_rate()
		for (var/list/i in items_for_sale)
			if (i[1] == "merchant" || i[1] == "both")
				display += "[i[2]] - [(i[4]/age_modifier)+((i[4]/age_modifier)*(import_tax_rate/100))] [money_string]"
		display += "Cancel"

	else
		import_tax_rate = player_input(user, "Set the import tax rate: (0%-100%)", null, null, "num", null, FALSE)
		import_tax_rate = Clamp(import_tax_rate, 0, 100)
		to_chat(user, "Setting import tax to [import_tax_rate]%")
		change_import_tax(import_tax_rate)
		refresh_tax_rate()
		for (var/list/i in items_for_sale)
			if (i[1] == "governor" || i[1] == "both")
				display += "[i[2]] - [(i[4]/age_modifier)+((i[4]/age_modifier)*(import_tax_rate/100))] [money_string]"
		display += "Cancel"

	var/choice = WWinput(user, "Order a crate: (Current Money: [money/age_modifier] [money_string]; included IT: [import_tax_rate]%)", "Imports", "Cancel", display)

	if (!choice || choice == "Cancel" || QDELETED(src) || QDELETED(user) || user.stat || !user.Adjacent(src))
		return
	var/list/choicename = splittext(choice, " - ")
	if (!choicename.len)
		return
	for (var/list/i2 in items_for_sale)
		if (i2[2] == choicename[1])
			final_list = i2
			break

	if (isemptylist(final_list))
		to_chat(user, "Uh oh - something went wrong! Ping an admin!")
		return

	var/final_cost_units = round(final_list[4] * (1 + (import_tax_rate / 100)))
	if (final_cost_units > money)
		to_chat(user, "You don't have enough money to buy that crate!")
		dispense_change(user)
		return

	money -= final_cost_units
	to_chat(user, "You have successfully purchased the crate. It will arrive soon.")
	var/tpath = final_list[3]
	var/buyer_job = user.original_job_title
	addtimer(CALLBACK(src, PROC_REF(deliver_supply_crate), tpath, buyer_job, user), 600)
	pay_import_tax(final_list[4])
	dispense_change(user)

/// Spawns a purchased supply crate at the appropriate drop point.
/obj/structure/supplybook/proc/deliver_supply_crate(tpath, buyer_job, mob/living/human/user)
	if (QDELETED(src) || !tpath)
		return
	var/list/turfs = list()
	if (faction_treasury != "craftable")
		turfs = latejoin_turfs[factionarea]
	else
		turfs = list(get_turf(locate(x, y + 1, z)))
	var/spawnpoint = null
	if (map && map.ordinal_age >= 4 && (buyer_job in list("Gobernador", "Governador", "Governeur", "Governor", "British Governor", "Mayor", "Kaufmann", "Freiherr")))
		var/list/fturfs = latejoin_turfs[faction_treasury]
		if (islist(fturfs) && fturfs.len)
			spawnpoint = pick(fturfs)
	if (!spawnpoint && islist(turfs) && turfs.len)
		spawnpoint = pick(turfs)
	if (!spawnpoint)
		spawnpoint = get_turf(src)
	if (spawnpoint)
		new tpath(get_turf(spawnpoint))
		if (!QDELETED(user))
			to_chat(user, "A shipment has arrived.")

/obj/structure/supplybook/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/stack/money))
		var/obj/item/stack/money/M = W
		if (M.amount > 0)
			money += M.value * M.amount
			qdel(M)
			return
	to_chat(H, "You need to use either money or another form of currency (gold, pearls, valuable items).")
	return

/obj/structure/exportbook/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (!istype(W) || !istype(H))
		return
	if (!(H.original_job_title in list("Gobernador", "Governador", "Governeur", "Governor", "British Governor", "British Merchant", "Merchant", "Trader", "Mercador", "Comerciante", "Marchand", "Mayor", "Kaufmann", "Freiherr", "Pirate Quartermaster")))
		to_chat(H, "Only the merchants have access to the international shipping companies. Negotiate with one.")
		return
	refresh_tax_rate()
	if (W.value == 0)
		to_chat(H, "There is no demand for this item.")
		return
	if (done)
		return
	var/qty = istype(W, /obj/item/stack) ? W:amount : 1
	if (qty <= 0)
		return
	if (istype(W, /obj/item/stack/money))
		done = TRUE
		marketval = W.value
		moneyin = marketval * qty
		if ((WWinput(H, "Exchange this amount into other coins?", "Exporting", "Yes", list("Yes", "No")) == "Yes") && !QDELETED(src) && !QDELETED(H) && !H.stat && H.Adjacent(src) && !QDELETED(W) && W.loc == H && (!istype(W, /obj/item/stack) || W:amount == qty) && marketval > 0)
			if (moneyin <= 50)
				if (map.ordinal_age >= 4)
					if (round(moneyin / 4) >= 1)
						new/obj/item/stack/money/real(loc, round(moneyin / 4))
					if (((moneyin / 4) - round(moneyin / 4)) > 0)
						new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
				else
					new/obj/item/stack/money/real(loc, moneyin)
				qdel(W)
			else if (moneyin <= 400)
				if (map.ordinal_age >= 4)
					if (round(moneyin / 20) >= 1)
						new/obj/item/stack/money/dollar(loc, round(moneyin / 20))
					if (round((moneyin % 20) / 4) >= 1)
						new/obj/item/stack/money/real(loc, round((moneyin % 20) / 4))
					if (((moneyin / 4) - round(moneyin / 4)) > 0)
						new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
				else
					new/obj/item/stack/money/dollar(loc, moneyin / 8)
				qdel(W)
			else if (moneyin <= 800)
				if (map.ordinal_age >= 4)
					if (round(moneyin / 80) >= 1)
						new/obj/item/stack/money/escudo(loc, round(moneyin / 80))
					if (round((moneyin % 80) / 20) >= 1)
						new/obj/item/stack/money/dollar(loc, round((moneyin % 80) / 20))
					if (round(((moneyin % 80) % 20) / 4) >= 1)
						new/obj/item/stack/money/real(loc, round(((moneyin % 80) % 20) / 4))
					if (((moneyin / 4) - round(moneyin / 4)) > 0)
						new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
				else
					new/obj/item/stack/money/escudo(loc, moneyin / 16)
				qdel(W)
			else if (moneyin <= 1600)
				if (map.ordinal_age >= 4)
					if (round(moneyin / 200) >= 1)
						new/obj/item/stack/money/doubloon(loc, round(moneyin / 200))
					if (round((moneyin % 200) / 80) >= 1)
						new/obj/item/stack/money/escudo(loc, round((moneyin % 200) / 80))
					if (round(((moneyin % 200) % 80) / 20) >= 1)
						new/obj/item/stack/money/dollar(loc, round(((moneyin % 200) % 80) / 20))
					if (round((((moneyin % 200) % 80) % 20) / 4) >= 1)
						new/obj/item/stack/money/real(loc, round((((moneyin % 200) % 80) % 20) / 4))
					if (((moneyin / 4) - round(moneyin / 4)) > 0)
						new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
				else
					new/obj/item/stack/money/doubloon(loc, moneyin / 32)
				qdel(W)
			else
				to_chat(H, "Too much money! Split it into smaller stacks first.")
		marketval = 0
		done = FALSE
		return
	done = TRUE
	marketval = W.value + rand(-round(W.value / 10), round(W.value / 10))
	moneyin = marketval * qty - ((marketval * qty) * (export_tax_rate / 100))
	var/exportChoice
	if (map.ordinal_age >= 4)
		exportChoice = WWinput(H, "Sell the whole stack for [moneyin / 4] dollars? Included ET: [export_tax_rate]%", "Exporting", "Yes", list("Yes", "No"))
	else
		exportChoice = WWinput(H, "Sell the whole stack for [moneyin] realles? Included ET: [export_tax_rate]%", "Exporting", "Yes", list("Yes", "No"))
	if (exportChoice == "Yes" && !QDELETED(src) && !QDELETED(H) && !H.stat && H.Adjacent(src) && !QDELETED(W) && W.loc == H && (!istype(W, /obj/item/stack) || W:amount == qty) && marketval > 0)
		var/paid = TRUE
		if (moneyin <= 50)
			if (map.ordinal_age >= 4)
				if (round(moneyin / 4) >= 1)
					new/obj/item/stack/money/real(loc, round(moneyin / 4))
				if (((moneyin / 4) - round(moneyin / 4)) > 0)
					new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
			else
				new/obj/item/stack/money/real(loc, moneyin)
		else if (moneyin <= 400)
			if (map.ordinal_age >= 4)
				if (round(moneyin / 20) >= 1)
					new/obj/item/stack/money/dollar(loc, round(moneyin / 20))
				if (round((moneyin % 20) / 4) >= 1)
					new/obj/item/stack/money/real(loc, round((moneyin % 20) / 4))
				if (((moneyin / 4) - round(moneyin / 4)) > 0)
					new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
			else
				new/obj/item/stack/money/dollar(loc, moneyin / 8)
		else if (moneyin <= 800)
			if (map.ordinal_age >= 4)
				if (round(moneyin / 80) >= 1)
					new/obj/item/stack/money/escudo(loc, round(moneyin / 80))
				if (round((moneyin % 80) / 20) >= 1)
					new/obj/item/stack/money/dollar(loc, round((moneyin % 80) / 20))
				if (round(((moneyin % 80) % 20) / 4) >= 1)
					new/obj/item/stack/money/real(loc, round(((moneyin % 80) % 20) / 4))
				if (((moneyin / 4) - round(moneyin / 4)) > 0)
					new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
			else
				new/obj/item/stack/money/escudo(loc, moneyin / 16)
		else if (moneyin <= 1600)
			if (map.ordinal_age >= 4)
				if (round(moneyin / 200) >= 1)
					new/obj/item/stack/money/doubloon(loc, round(moneyin / 200))
				if (round((moneyin % 200) / 80) >= 1)
					new/obj/item/stack/money/escudo(loc, round((moneyin % 200) / 80))
				if (round(((moneyin % 200) % 80) / 20) >= 1)
					new/obj/item/stack/money/dollar(loc, round(((moneyin % 200) % 80) / 20))
				if (round((((moneyin % 200) % 80) % 20) / 4) >= 1)
					new/obj/item/stack/money/real(loc, round((((moneyin % 200) % 80) % 20) / 4))
				if (((moneyin / 4) - round(moneyin / 4)) > 0)
					new/obj/item/stack/money/cents(loc, round(((moneyin / 4) - round(moneyin / 4)), 0.01) * 100)
			else
				new/obj/item/stack/money/doubloon(loc, moneyin / 32)
		else
			to_chat(H, "This item is too expensive! You can't find a buyer for it.")
			paid = FALSE
		if (paid)
			qdel(W)
			var/exportset = (marketval * qty) * (export_tax_rate / 100)
			var/list/fturfs = latejoin_turfs[faction_treasury]
			if (export_tax_rate > 0 && exportset > 0 && islist(fturfs) && fturfs.len)
				var/turf/spawnpointa = get_turf(pick(fturfs))
				if (spawnpointa)
					if (map.ordinal_age >= 4)
						if (round(exportset / 4) >= 1)
							new/obj/item/stack/money/real(spawnpointa, round(exportset / 4))
						if (((exportset / 4) - round(exportset / 4)) > 0)
							new/obj/item/stack/money/cents(spawnpointa, round(((exportset / 4) - round(exportset / 4)), 0.01) * 100)
					else
						new/obj/item/stack/money/real(spawnpointa, exportset)
	marketval = 0
	done = FALSE
	return

/obj/structure/exportbook/attack_hand(var/mob/living/human/H as mob)
	if (H.original_job_title != "British Merchant"  && H.original_job_title != "Merchant" && H.original_job_title != "Trader" && H.original_job_title != "Mercador" && H.original_job_title != "Comerciante" && H.original_job_title != "Marchand" && H.original_job_title != "Banker" && H.original_job_title != "Kaufmann" && H.original_job_title != "Pirate Quartermaster")
		if (H.original_job_title != "Gobernador" && H.original_job_title != "Governador" && H.original_job_title != "Governeur" && H.original_job_title != "Governor" && H.original_job_title != "British Governor" && H.original_job_title != "British Merchant"  && H.original_job_title != "Merchant" && H.original_job_title != "Trader" && H.original_job_title != "Mercador" && H.original_job_title != "Comerciante" && H.original_job_title != "Marchand" && H.original_job_title != "Mayor"&& H.original_job_title != "Freiherr" && H.original_job_title != "Kaufmann")
			to_chat(H, "Only the merchants have access to the international shipping companies. Negotiate with one.")
			return
		else
			var/set_export_tax = player_input(H, "Set the export tax rate: (0%-100%)", null, null, "num", null, FALSE)
			set_export_tax = Clamp(set_export_tax, 0, 100)
			to_chat(H, "Setting export tax to [set_export_tax]%")
			change_export_tax(set_export_tax)
			refresh_tax_rate()
			return

/// Sets the global export tax to N.
/obj/structure/exportbook/proc/change_export_tax(N as num)
	global.global_export_tax = N
	return

/// Sets the global import tax to N.
/obj/structure/supplybook/proc/change_import_tax(N as num)
	global.global_import_tax = N
	return
/* For reference
/obj/item/stack/money/real
	value = 1

/obj/item/stack/money/dollar
	value = 8

/obj/item/stack/money/escudo
	value = 16

/obj/item/stack/money/doubloon
	value = 32

/obj/item/stack/money/goldnugget
	value = 96

/obj/item/stack/money/goldvaluables
	value = 48

/obj/item/stack/money/gems
	value = 35

/obj/item/stack/money/pearls
	value = 45
*/
