// Cash tills in company stalls and fuel pumps (Val, 2026-12-22; docs/shop-tills.md).
// Coins a customer puts in stay in the stall as those same coins: first in the
// tray, then, once goods are sold, in the locked drawer. They stay there until
// somebody carries them off with the key, a lockpick or a crowbar. Paying them
// in at a stock market turns them into company profit to share out.
// Both packets sit in the owner's contents and save with it. "Global" stalls
// and pumps, and the maps with their own paper money, keep the counted till.

#define SHOP_LOG_MAX 30
#define SHOP_WAGE_DAYS_MAX 30
#define SHOP_WAGE_PAY_MAX 50
// Coin worths are floats; differences below this are rounding noise.
#define SHOP_NOISE 0.01

/// The locked cash drawer. Its contents are the takings.
/obj/item/shop_till
	name = "till drawer"
	desc = "The cash drawer inside a stall."
	invisibility = 101
	var/datum/lock/drawer_lock
	var/key_given = FALSE	// the drawer's own key has gone to an operator
	var/list/log = list()	// text lines, oldest first
	// Sales tax not yet taken out as whole coins: currency -> (faction -> worth).
	var/list/tax_owed = list()
	var/stock_code = 0		// the cut of the stock hatch keys, 0 before one is made

/// Coins the customers have put in and not spent yet.
/obj/item/shop_tray
	name = "coin tray"
	desc = "The coin tray inside a stall."
	invisibility = 101

/// A clerk's wages, set aside in coin. Its contents pay them.
/obj/item/shop_wages
	name = "wage packet"
	desc = "A clerk's wages, set aside inside a stall."
	invisibility = 101
	var/denomination = "silver"
	var/daily_pay = 1
	var/key_code = 0	// the stock key these wages go with
	var/earned = 0		// days worked and not yet drawn
	var/earned_day = 0	// the last real day that earned a wage
	var/closed = FALSE	// the rest was taken back: only the earned days are left to draw

// ---- counting and moving coins ----------------------------------------------------

/// Returns the worth of one coin or note of stack M in its own currency's units.
/proc/shop_coin_unit(obj/item/stack/money/M)
	return istype(M, /obj/item/stack/money/fiat) ? 1 : M.value

/// Returns the worth of the whole coins directly inside holder.
/proc/shop_coins_worth(atom/holder)
	. = 0
	for (var/obj/item/stack/money/M in holder?.contents)
		if (!QDELETED(M))
			. += round(M.amount) * shop_coin_unit(M)
	return round(., SHOP_NOISE)

/// Plans which coins make up worth, largest first, as stack -> count. With exact, returns null when these coins cannot make it.
/proc/shop_coin_plan(list/stacks, worth, exact = TRUE)
	var/list/left = list()
	for (var/obj/item/stack/money/M in stacks)
		if (!QDELETED(M) && M.amount >= 1 && shop_coin_unit(M) > 0)
			left += M
	var/list/plan = list()
	while (left.len && worth >= SHOP_NOISE)
		var/obj/item/stack/money/best = left[1]
		for (var/obj/item/stack/money/M in left)
			if (shop_coin_unit(M) > shop_coin_unit(best))
				best = M
		left -= best
		var/unit = shop_coin_unit(best)
		var/count = min(round(best.amount), round((worth + SHOP_NOISE / 2) / unit))
		if (count < 1)
			continue
		plan[best] = count
		worth -= count * unit
	if (exact && worth >= SHOP_NOISE)
		return null
	return plan

/// Returns the worth of the coins in a plan from shop_coin_plan().
/proc/shop_plan_worth(list/plan)
	. = 0
	for (var/obj/item/stack/money/M in plan)
		. += plan[M] * shop_coin_unit(M)
	return round(., SHOP_NOISE)

/// Moves planned coins into packet and folds them into matching stacks already there.
/proc/shop_coins_store(list/plan, atom/packet)
	for (var/obj/item/stack/money/M in faction_work_coin_move(plan, packet))
		for (var/obj/item/stack/money/pile in packet.contents)
			if (pile == M || pile.type != M.type || pile.amount >= pile.max_amount)
				continue
			M.transfer_to(pile)
			if (QDELETED(M) || M.amount <= 0)
				break

/// Hands planned coins to user, or drops them on their tile (or on fallback's).
/proc/shop_coins_hand(list/plan, mob/user, atom/fallback)
	var/turf/T = get_turf(user) || get_turf(fallback)
	for (var/obj/item/stack/money/M in faction_work_coin_move(plan, T))
		if (user)
			user.put_in_hands(M)

/// Takes planned coins out of H's hands and pockets into packet. Returns TRUE when all of them moved.
/proc/shop_coins_take(mob/living/human/H, list/plan, atom/packet)
	. = TRUE
	for (var/obj/item/stack/money/M in plan)
		if (plan[M] < M.amount)
			var/list/part = list()
			part[M] = plan[M]
			if (!length(faction_work_coin_move(part, packet)))
				. = FALSE
		else if (H.item_is_in_hands(M))
			if (!H.transfer_held_item_to(M, packet))
				. = FALSE
		else if (!H.unEquip(M, FALSE, packet) || M.loc != packet)
			. = FALSE

/// Makes worth in whole coins of currency at destination. Used for counted money that has no coins behind it. Returns the worth made.
/proc/shop_coins_mint(atom/destination, worth, currency = "standard")
	if (!destination || worth < SHOP_NOISE)
		return 0
	if (currency != "standard")
		var/notes = round(worth + SHOP_NOISE)
		if (notes >= 1)
			new /obj/item/stack/money/fiat(destination, notes, currency)
		return notes
	var/coppers = round(worth * 10 + SHOP_NOISE)
	var/silver = round(coppers / 10)
	company_pay_coins(destination, silver)
	coppers -= silver * 10
	if (coppers > 0)
		var/obj/item/stack/money/coppercoin/C = new(destination)
		C.amount = coppers
		C.update_icon()
	return silver + coppers / 10

/// Rounds a price up to what coins of currency can pay: whole notes, or whole coppers.
/proc/shop_price_payable(worth, currency)
	var/scale = currency == "standard" ? 10 : 1
	return -round(-(worth * scale - SHOP_NOISE)) / scale

/// Returns worth with its currency's name, for messages.
/proc/shop_worth_text(worth, currency)
	if (currency == "standard" || !fiat.currency_list[currency])
		return "[worth] silver"
	return "[worth] [fiat.currency_list[currency][1]]"

// ---- the till on a stall or pump --------------------------------------------------

/// Returns the company whose till this object holds, or null when it has none.
/obj/structure/proc/shop_company()
	return null

/// Returns the currency this object's till takes.
/obj/structure/proc/shop_currency()
	return "standard"

/// Moves takings from before the till existed into it. Called once, when the drawer is made.
/obj/structure/proc/shop_till_convert(obj/item/shop_till/T)
	return

/// Returns TRUE when a company's stalls and pumps keep real coins on this map.
/proc/shop_tills_kept()
	return map && !(map.ID in list(MAP_THE_ART_OF_THE_DEAL, MAP_GULAG13, MAP_PEPELSIBIRSK, MAP_KANDAHAR))

/// Returns this object's cash drawer, fitting it with a locked lock on first use, or null when it takes no till.
/obj/structure/proc/shop_till()
	var/obj/item/shop_till/T = locate(/obj/item/shop_till) in contents
	if (T || !shop_company())
		return T
	T = new(src)
	var/obj/item/fitted_lock/warded/F = new
	T.drawer_lock = F.make_lock(null)
	T.drawer_lock.locked = TRUE
	qdel(F)
	shop_till_convert(T)
	return T

/// Writes one dated line in the till's book.
/obj/item/shop_till/proc/note(text)
	log += "[faction_seal_date(recruitment_now())]: [text]"
	while (log.len > SHOP_LOG_MAX)
		log.Cut(1, 2)

/// Returns TRUE when H can reach this stall and use their hands on it.
/obj/structure/proc/shop_in_reach(mob/living/human/H)
	return istype(H) && !QDELETED(src) && isturf(loc) && !H.incapacitated() && !H.restrained() && within_reach(src, H)

/// Returns the key among what H carries in hand, on the body or on a keychain that is cut to code, or null.
/proc/shop_carried_key(mob/living/human/H, code)
	if (!istype(H) || !code)
		return null
	for (var/obj/item/I in H.contents)
		var/list/keys = istype(I, /obj/item/weapon/storage/belt/keychain) ? I.contents : list(I)
		for (var/obj/item/weapon/key/K in keys)
			if (K.key_family == "warded" && K.code == code)
				return K
	return null

/// Returns TRUE when H can open the drawer now: it is unlocked or broken, or H carries its key.
/obj/structure/proc/shop_till_opens(mob/living/human/H)
	var/obj/item/shop_till/T = shop_till()
	if (!T || !shop_in_reach(H))
		return FALSE
	return !T.drawer_lock || !T.drawer_lock.blocks() || (T.drawer_lock.keyed() && shop_carried_key(H, T.drawer_lock.code))

/// Gives the drawer's one key to the first operator who asks for it. Returns TRUE when it did.
/obj/structure/proc/shop_till_first_key(mob/living/human/H)
	var/obj/item/shop_till/T = shop_till()
	if (!T || T.key_given || !T.drawer_lock || !T.drawer_lock.keyed() || !shop_in_reach(H) || !company_may_operate(H, shop_company()))
		return FALSE
	T.key_given = TRUE
	shop_cut_key(H, T.drawer_lock.code, "till")
	T.note("[H.real_name] took the till key.")
	to_chat(H, SPAN_NOTICE("You take the key out of \the [src]'s till. It is the only one: cut copies on blank keys."))
	return TRUE

/// Puts a key cut to code, marked with use and this stall's name, into H's hands.
/obj/structure/proc/shop_cut_key(mob/living/human/H, code, use)
	var/obj/item/weapon/key/warded/K = new(get_turf(H))
	K.code = code
	K.name = "[use] key ([name])"
	H.put_in_hands(K)
	return K

/// Handles a key, lock, lockpick or crowbar used on the till. Returns TRUE when it was used up on the lock.
/obj/structure/proc/shop_lock_attackby(obj/item/W, mob/living/human/user)
	if (!istype(user) || !shop_company())
		return FALSE
	var/obj/item/shop_till/T = shop_till()
	var/datum/lock/L = T.drawer_lock
	var/operator = company_may_operate(user, shop_company())
	// A locksmith's own stall still has to be stocked with locks and keys.
	if (istype(W, /obj/item/fitted_lock))
		if (L)
			return FALSE
	else if (istype(W, /obj/item/weapon/key) || istype(W, /obj/item/weapon/storage/belt/keychain))
		if (!L || (operator && !L.matching_key(W)))
			return FALSE
	else if (istype(W, /obj/item/weapon/lockpick))
		if (operator && user.a_intent != I_HARM)
			return FALSE
	else if (!is_tool(W, TOOL_CROWBAR) || user.a_intent != I_HARM)
		return FALSE
	. = lock_attackby(src, W, user)
	if (. && L && !T.drawer_lock)
		T.note("The till's lock was broken.")

/// Puts money held by user into this till's drawer. Returns TRUE when it went in.
/obj/structure/proc/shop_till_pay_in(obj/item/stack/money/M, mob/living/user)
	var/obj/item/shop_till/T = shop_till()
	if (!T || !user.transfer_held_item_to(M, T))
		return FALSE
	var/list/plan = list()
	plan[M] = M.amount
	shop_coins_store(plan, T)
	return TRUE

/// Spills the drawer, the tray and any wages onto the tile when this object is destroyed.
/obj/structure/proc/shop_till_spill()
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/obj/item/I in contents.Copy())
		if (istype(I, /obj/item/shop_till) || istype(I, /obj/item/shop_tray) || istype(I, /obj/item/shop_wages))
			for (var/obj/item/stack/money/M in I.contents.Copy())
				M.forceMove(T)

// ---- the till window --------------------------------------------------------------

/// Returns the buttons the till, clerk and Clerks-section windows may send. Owners return it from ui_actions().
/obj/structure/proc/shop_ui_actions(ui_key)
	switch (ui_key)
		if ("till")
			return list("till_take", "till_empty", "till_unlock")
		if ("clerk")
			return list("wages_draw")
		if ("manage")
			return list("stock_key", "stock_recut", "wages_set", "wages_end")
	return list()

/// Opens the drawer for H, or says why it stays shut.
/obj/structure/proc/shop_till_open(mob/living/human/H)
	if (!shop_company())
		to_chat(H, SPAN_NOTICE("\The [src] has no till you can open."))
		return
	shop_till_first_key(H)
	if (!shop_till_opens(H))
		to_chat(H, SPAN_WARNING("The till is locked. You need its key."))
		return
	var/obj/item/shop_till/T = shop_till()
	if (!company_may_operate(H, shop_company()))
		H.visible_message(SPAN_WARNING("[H] opens the till of \the [src]."), SPAN_NOTICE("You open the till of \the [src]."))
		T.note("Someone outside the company opened the till.")
	shop_till_window(H)

/// Draws the till window for user, closing it once the drawer is out of their reach.
/obj/structure/proc/shop_till_window(mob/user, datum/nanoui/ui, force_open = TRUE)
	if (!shop_till_opens(user))
		GLOB.nanomanager.close_user_uis(user, src, "till")
		return
	var/obj/item/shop_till/T = shop_till()
	var/list/coins = list()
	for (var/obj/item/stack/money/M in T.contents)
		coins += list(panel_item("[M.amount] [M.name]", null, list(panel_button("Take", "till_take", "\ref[M]"))))
	var/list/book = list()
	for (var/i = T.log.len to 1 step -1)
		book += T.log[i]
	var/list/buttons = list(panel_button("Take everything", "till_empty", 1, !coins.len))
	if (T.drawer_lock)
		buttons += list(panel_button("Take the lock off", "till_unlock"))
	open_panel(user, "Till - [name]", 460, 480, list(
		panel_section("Drawer", list("Worth [shop_worth_text(shop_coins_worth(T), shop_currency())]. [T.drawer_lock ? "It has \a [T.drawer_lock.name()]." : "It has no lock. Close this and use a lock on \the [src] to fit one."]"), items = coins, buttons = buttons, empty = "The drawer is empty."),
		panel_section("Book", book, empty = "Nothing is written here.")),
		ui_key = "till", ui = ui, force_open = force_open)

/// Handles a button in the till window. Returns TRUE when action was one of its own.
/obj/structure/proc/shop_till_act(action, list/params, mob/living/human/H)
	if (!(action in list("till_take", "till_empty", "till_unlock")))
		return FALSE
	. = TRUE
	if (persistence_admission_blocked() || !shop_till_opens(H))
		to_chat(H, SPAN_WARNING("You can't get into the till now."))
		return
	var/obj/item/shop_till/T = shop_till()
	if (action == "till_unlock")
		// Carrying the key is enough to open the drawer, so it is enough to turn it here.
		if (T.drawer_lock)
			T.drawer_lock.locked = FALSE
			if (!remove_lock(src, H) && T.drawer_lock)
				T.drawer_lock.locked = TRUE
		return
	var/list/plan = list()
	for (var/obj/item/stack/money/M in T.contents)
		if (action == "till_empty" || "\ref[M]" == params["value"])
			plan[M] = M.amount
	if (!plan.len)
		return
	var/worth = shop_plan_worth(plan)
	shop_coins_hand(plan, H, src)
	T.note("[company_may_operate(H, shop_company()) ? H.real_name : "Someone outside the company"] took out [shop_worth_text(worth, shop_currency())].")
	to_chat(H, SPAN_NOTICE("You take [shop_worth_text(worth, shop_currency())] out of the till."))

// ---- company stalls ---------------------------------------------------------------

/obj/structure/vending/sales/shop_company()
	return owner && owner != "Global" && shop_tills_kept() ? owner : null

/obj/structure/vending/sales/shop_currency()
	return accepted_currency

// Money counted before the till was built has no coins: strike them once.
/obj/structure/vending/sales/shop_till_convert(obj/item/shop_till/T)
	if (moneyin > 0)
		shop_coins_mint(shop_tray(), moneyin, accepted_currency)

/obj/structure/vending/sales/lock_host_lock()
	var/obj/item/shop_till/T = shop_till()
	return T?.drawer_lock

/obj/structure/vending/sales/lock_host_set(datum/lock/L)
	var/obj/item/shop_till/T = shop_till()
	if (T)
		T.drawer_lock = L

/obj/structure/vending/sales/lock_host_refusal(kind)
	return shop_company() ? shop_lock_kind_refusal(kind) : "It takes no lock."

/// Returns why a till takes no lock of this kind, or null. The kinds are those of fitted_locks.dm.
/proc/shop_lock_kind_refusal(kind)
	return (kind in list("warded", "tumbler", "pin", "padlock")) ? null : "The till only takes a lock with a key."

/obj/structure/vending/sales/Destroy()
	shop_till_spill()
	return ..()

/obj/structure/vending/sales/verb/open_till()
	set name = "Open Till"
	set category = null
	set src in range(1)
	if (ishuman(usr) && shop_in_reach(usr))
		shop_till_open(usr)

/// Returns the tray customers' coins wait in, making it on first use.
/obj/structure/vending/sales/proc/shop_tray()
	var/obj/item/shop_tray/tray = locate(/obj/item/shop_tray) in contents
	return tray || new /obj/item/shop_tray(src)

/// Sets the shown deposit to the coins in the tray and returns it.
/obj/structure/vending/sales/proc/shop_count_tray()
	shop_till()
	moneyin = shop_coins_worth(shop_tray())
	return moneyin

/// Takes money user put on a company stall: an operator's goes in the drawer, a customer's in the tray.
/obj/structure/vending/sales/proc/shop_insert(obj/item/stack/money/M, mob/living/user)
	var/worth = round(round(M.amount) * shop_coin_unit(M), SHOP_NOISE)
	if (M.amount != round(M.amount) || worth <= 0)
		to_chat(user, SPAN_WARNING("\The [src] takes whole coins only."))
		return
	if (company_may_operate(user, owner))
		if (shop_till_pay_in(M, user))
			var/obj/item/shop_till/T = shop_till()
			T.note("[user.real_name] put in [shop_worth_text(worth, accepted_currency)].")
			to_chat(user, SPAN_NOTICE("You put [shop_worth_text(worth, accepted_currency)] in the till. It can be given as change."))
			GLOB.nanomanager.update_uis(src)
		return
	shop_count_tray() // before the coins arrive: old counted money becomes coins once
	if (!user.transfer_held_item_to(M, shop_tray()))
		return
	shop_count_tray()
	to_chat(user, "You put [shop_worth_text(worth, accepted_currency)] in \the [src].")
	finish_pending_purchase(user)

/// Gives the coins waiting in the tray back to user.
/obj/structure/vending/sales/proc/shop_return_tray(mob/user)
	shop_count_tray()
	var/list/plan = list()
	for (var/obj/item/stack/money/M in shop_tray().contents)
		plan[M] = M.amount
	shop_coins_hand(plan, user, src)
	shop_count_tray()

// The sale itself: the customer's coins go in the drawer, and change comes out
// of it. When the coins there cannot make the change, nothing is sold.
/// Charges user cost for sold goods, tax of it being civ_name's sales tax. Returns FALSE with a status message when it cannot be paid.
/obj/structure/vending/sales/proc/shop_charge(mob/user, cost, tax, civ_name, sold)
	var/obj/item/shop_till/T = shop_till()
	var/deposit = shop_count_tray()
	cost = shop_price_payable(cost, accepted_currency)
	if (deposit < cost - SHOP_NOISE)
		status_message = "Please insert [cost] to pay for the item."
		status_error = FALSE
		return FALSE
	var/obj/item/shop_tray/tray = shop_tray()
	var/change = round(deposit - cost, SHOP_NOISE)
	var/list/change_plan = shop_coin_plan(tray.contents + T.contents, change)
	if (!change_plan)
		status_message = "The till can't make [change] in change. Pay the exact price, or take your money back."
		status_error = TRUE
		if (user)
			to_chat(user, SPAN_WARNING(status_message))
		return FALSE
	shop_coins_hand(change_plan, user, src)
	var/list/takings = list()
	for (var/obj/item/stack/money/M in tray.contents)
		takings[M] = M.amount
	shop_coins_store(takings, T)
	shop_count_tray()
	if (tax > 0 && civ_name)
		shop_pay_tax(T, tax, civ_name)
	T.note("Sold [sold] for [shop_worth_text(cost, accepted_currency)].")
	return TRUE

// Tax leaves the drawer in whole coins; what they can't make yet stays owed.
/// Adds tax to what the till owes the faction and pays over what the drawer's coins can make.
/obj/structure/vending/sales/proc/shop_pay_tax(obj/item/shop_till/T, tax, civ_name)
	if (!islist(T.tax_owed[accepted_currency]))
		T.tax_owed[accepted_currency] = list()
	var/list/owed = T.tax_owed[accepted_currency]
	owed[civ_name] = (owed[civ_name] || 0) + tax
	var/list/plan = shop_coin_plan(T.contents, owed[civ_name], FALSE)
	var/paid = shop_plan_worth(plan)
	if (paid <= 0)
		return
	var/obj/item/shop_tray/purse = new(src)
	for (var/obj/item/stack/money/M in faction_work_coin_move(plan, purse))
		qdel(M)
	qdel(purse)
	owed[civ_name] = max(0, owed[civ_name] - paid)
	var/list/civ = map.custom_civs[civ_name]
	if (accepted_currency == "standard")
		civ[5] += paid
		return
	if (civ.len < 11)
		civ.len = 11
	if (!islist(civ[11]))
		civ[11] = list()
	civ[11][accepted_currency] = (civ[11][accepted_currency] || 0) + paid

// ---- clerks -----------------------------------------------------------------------
// A stock key opens the hatch behind the stall: whoever carries it can put more
// of the goods already on sale in, and nothing else. Wages set aside with the
// key pay one day's coins for each day goods were stocked with it.

/// Returns the real-world day number that wages are counted by.
/obj/structure/vending/sales/proc/shop_day()
	return round(world.realtime / 864000)

/// Returns TRUE when user may put goods in: an operator, or anyone carrying the stock key.
/obj/structure/vending/sales/proc/shop_may_stock(mob/user)
	return owner != "Global" && (company_may_operate(user, owner) || shop_clerk(user))

/// Returns TRUE when user carries a key to this stall's stock hatch.
/obj/structure/vending/sales/proc/shop_clerk(mob/user)
	var/obj/item/shop_till/T = shop_till()
	return !!(T?.stock_code && shop_carried_key(user, T.stock_code))

/// Records that user put stock in, which earns a clerk the day's wage when one is set aside.
/obj/structure/vending/sales/proc/shop_stocked(mob/user, goods)
	var/obj/item/shop_till/T = shop_till()
	if (!T)
		return
	T.note("[user.real_name] stocked [goods].")
	if (company_may_operate(user, owner) || !shop_clerk(user))
		return
	for (var/obj/item/shop_wages/P in contents)
		if (P.closed || P.key_code != T.stock_code || P.earned_day == shop_day())
			continue
		if (!faction_work_coin_plan(P, P.denomination, (P.earned + 1) * P.daily_pay))
			continue
		P.earned++
		P.earned_day = shop_day()
		to_chat(user, SPAN_NOTICE("That earns today's wage of [P.daily_pay] [P.denomination]. Use Manage on the stall to draw it."))
		return

/// Pays H the wages their stock key has earned. Returns the coins paid.
/obj/structure/vending/sales/proc/shop_draw_wages(mob/living/human/H)
	. = 0
	if (persistence_admission_blocked() || !shop_in_reach(H))
		return
	for (var/obj/item/shop_wages/P in contents)
		if (P.earned < 1 || !shop_carried_key(H, P.key_code))
			continue
		var/count = P.earned * P.daily_pay
		var/list/plan = faction_work_coin_plan(P, P.denomination, count)
		if (!plan)
			continue
		P.earned = 0
		shop_coins_hand(plan, H, src)
		var/obj/item/shop_till/T = shop_till()
		T.note("[H.real_name] drew [count] [P.denomination] in wages.")
		if (!shop_coins_worth(P))
			qdel(P)
		. += count

/// Sets aside pay coins a day for days from what H carries. Returns why not, or null once done.
/obj/structure/vending/sales/proc/shop_set_wages(mob/living/human/H, denomination, pay, days)
	if (persistence_admission_blocked() || !shop_in_reach(H) || !company_may_operate(H, owner))
		return "You can't set wages aside now."
	if (!faction_work_coin_type(denomination))
		return "Wages are paid in copper, silver or gold coins."
	if (!isnum(pay) || pay != round(pay) || pay < 1 || pay > SHOP_WAGE_PAY_MAX)
		return "The daily wage must be a whole number from 1 to [SHOP_WAGE_PAY_MAX]."
	if (!isnum(days) || days != round(days) || days < 1 || days > SHOP_WAGE_DAYS_MAX)
		return "Set aside 1 to [SHOP_WAGE_DAYS_MAX] days of wages."
	var/obj/item/shop_till/T = shop_till()
	if (!T.stock_code)
		return "Cut a stock key first."
	for (var/obj/item/shop_wages/old in contents)
		if (!old.closed && old.key_code == T.stock_code)
			return "Wages are already set aside. Take them back first."
	var/list/plan = faction_work_coin_plan(H, denomination, pay * days)
	if (!plan)
		return "Carry [pay * days] [denomination] coins in your hands or pockets."
	var/obj/item/shop_wages/P = new(src)
	P.denomination = denomination
	P.daily_pay = pay
	P.key_code = T.stock_code
	if (!shop_coins_take(H, plan, P))
		shop_give_back(P, H)
		return "The coins could not be set aside."
	T.note("[H.real_name] set aside [days] days of wages at [pay] [denomination].")
	return null

/// Hands every coin in packet to H and deletes the packet.
/obj/structure/proc/shop_give_back(obj/item/packet, mob/living/human/H)
	var/list/plan = list()
	for (var/obj/item/stack/money/M in packet.contents)
		plan[M] = M.amount
	shop_coins_hand(plan, H, src)
	qdel(packet)

/// Hands H the wages no clerk has earned yet. Earned days stay for the clerk to draw. Returns the coins returned.
/obj/structure/vending/sales/proc/shop_end_wages(mob/living/human/H)
	. = 0
	if (persistence_admission_blocked() || !shop_in_reach(H) || !company_may_operate(H, owner))
		return
	var/obj/item/shop_till/T = shop_till()
	for (var/obj/item/shop_wages/P in contents)
		var/held = 0
		for (var/obj/item/stack/money/M in P.contents)
			held += M.amount
		var/spare = held - P.earned * P.daily_pay
		if (P.closed || spare < 1)
			continue
		. += spare
		if (P.earned < 1)
			shop_give_back(P, H)
			continue
		shop_coins_hand(faction_work_coin_plan(P, P.denomination, spare), H, src)
		P.closed = TRUE
	if (.)
		T.note("[H.real_name] took back [.] coins of wages.")

/// Returns the manage window's Clerks section.
/obj/structure/vending/sales/proc/shop_clerk_section()
	var/obj/item/shop_till/T = shop_till()
	if (!T)
		return null
	var/list/rows = list()
	for (var/obj/item/shop_wages/P in contents)
		var/held = 0
		for (var/obj/item/stack/money/M in P.contents)
			held += M.amount
		rows += list(panel_row("Wages set aside", "[held] [P.denomination], [P.daily_pay] a day, [P.earned] day(s) earned"))
	var/list/buttons = list(panel_button("Cut a stock key", "stock_key"))
	if (T.stock_code)
		buttons += list(panel_button("Change the stock lock", "stock_recut"))
	if (rows.len)
		buttons += list(panel_button("Take back unearned wages", "wages_end"))
	var/list/coins = list(panel_option("copper", "Copper"), panel_option("silver", "Silver"), panel_option("gold", "Gold"))
	return panel_section("Clerks", list("Whoever carries a stock key can restock goods already on sale. The till, prices and takings stay shut to them."), rows, buttons = buttons, forms = list(
		panel_form("Set aside wages", "wages_set", 1, list(
			panel_field("pay", "Coins a day", 1),
			panel_field("coin", "Coin", "silver", "choice", coins),
			panel_field("days", "Days", 7)), "Set aside")))

/// Handles a button of the Clerks section for an operator. Returns TRUE when action was one of its own.
/obj/structure/vending/sales/proc/shop_clerk_act(action, list/params, mob/living/human/H)
	if (!(action in list("stock_key", "stock_recut", "wages_set", "wages_end")))
		return FALSE
	. = TRUE
	var/obj/item/shop_till/T = shop_till()
	if (!T || persistence_admission_blocked() || !shop_in_reach(H) || !company_may_operate(H, owner))
		return
	switch (action)
		if ("stock_key", "stock_recut")
			if (!T.stock_code || action == "stock_recut")
				T.stock_code = rand(100000, 999999)
				if (action == "stock_recut")
					T.note("[H.real_name] changed the stock lock.")
					to_chat(H, SPAN_NOTICE("You change the stock lock. Old stock keys no longer fit."))
					return
			shop_cut_key(H, T.stock_code, "stock")
			T.note("[H.real_name] cut a stock key.")
			to_chat(H, SPAN_NOTICE("You cut a stock key. Give it to your clerk."))
		if ("wages_set")
			var/refusal = shop_set_wages(H, params["coin"], text2num("[params["pay"]]"), text2num("[params["days"]]"))
			to_chat(H, refusal ? SPAN_WARNING(refusal) : SPAN_NOTICE("You set the wages aside."))
		if ("wages_end")
			var/count = shop_end_wages(H)
			to_chat(H, SPAN_NOTICE(count ? "You take back [count] coins." : "No unearned wages are left."))

/// Returns TRUE when user carries the stock key, or an older one that still has wages to draw.
/obj/structure/vending/sales/proc/shop_clerk_known(mob/user)
	if (shop_clerk(user))
		return TRUE
	for (var/obj/item/shop_wages/P in contents)
		if (P.earned > 0 && shop_carried_key(user, P.key_code))
			return TRUE
	return FALSE

/// Draws the clerk's window: their wages and what needs stock.
/obj/structure/vending/sales/proc/shop_clerk_window(mob/user, datum/nanoui/ui, force_open = TRUE)
	if (!shop_clerk_known(user))
		GLOB.nanomanager.close_user_uis(user, src, "clerk")
		return
	var/list/stock = list()
	for (var/datum/data/vending_product/R in product_records)
		stock += list(panel_row(sales_display_name(R), "[R.amount] left"))
	var/list/wages = list()
	for (var/obj/item/shop_wages/P in contents)
		if (shop_carried_key(user, P.key_code))
			wages += list(panel_row("Pay", "[P.daily_pay] [P.denomination] a day, [P.earned] day(s) to draw"))
	open_panel(user, "Clerk - [name]", 400, 420, list(
		panel_section("Wages", list("Stocking goods earns that day's wage."), wages, buttons = wages.len ? list(panel_button("Draw wages", "wages_draw")) : null, empty = "No wages are set aside."),
		panel_section("Stock", list("Use goods of the same kind on the stall to restock it."), stock, empty = "Nothing is on sale.")),
		ui_key = "clerk", ui = ui, force_open = force_open)

// ---- company fuel pumps -------------------------------------------------------------

/obj/structure/fuelpump/shop_company()
	return owner && owner != "Global" && shop_tills_kept() ? owner : null

// Payments used to be kept out of the world with no way to reach them.
/obj/structure/fuelpump/shop_till_convert(obj/item/shop_till/T)
	for (var/obj/item/stack/money/M in storedval)
		if (!QDELETED(M))
			M.forceMove(T)
	storedval = list()

/// Puts the payment for a fuel sale in the drawer and writes it in the till's book.
/obj/structure/fuelpump/proc/shop_pump_sale(obj/item/stack/money/money, datum/topic_state/default/fuel_pump_purchase/quote)
	var/obj/item/shop_till/T = shop_till()
	var/list/plan = list()
	plan[money] = money.amount
	shop_coins_store(plan, T)
	T.note("Sold [quote.units] units of [quote.fuel] for [quote.payment_count * quote.payment_value] silver.")

/obj/structure/fuelpump/lock_host_lock()
	var/obj/item/shop_till/T = shop_till()
	return T?.drawer_lock

/obj/structure/fuelpump/lock_host_set(datum/lock/L)
	var/obj/item/shop_till/T = shop_till()
	if (T)
		T.drawer_lock = L

/obj/structure/fuelpump/lock_host_refusal(kind)
	return shop_company() ? shop_lock_kind_refusal(kind) : "It takes no lock."

/obj/structure/fuelpump/Destroy()
	shop_till_spill()
	return ..()

/obj/structure/fuelpump/verb/open_till()
	set name = "Open Till"
	set category = null
	set src in range(1)
	if (ishuman(usr) && shop_in_reach(usr))
		shop_till_open(usr)

// ---- paying coins into a company ------------------------------------------------------

/obj/structure/stockmarket/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/money))
		pay_into_company(W, user)
		return TRUE
	return ..()

// Coins from the till become shared profit only when somebody brings them here.
/// Lets user pay the held money M into a company they operate or hold shares in, as undistributed profit.
/obj/structure/stockmarket/proc/pay_into_company(obj/item/stack/money/M, mob/living/human/user)
	if (!istype(user) || !shop_tills_kept() || persistence_admission_blocked())
		return
	var/obj/item/stack/money/fiat/F = M
	var/currency = istype(F) ? F.fiat_id : "standard"
	if (currency == "standard" ? !M.is_metal_coin() : !fiat.currency_list[currency])
		to_chat(user, SPAN_WARNING("The stock market doesn't take that money."))
		return
	var/list/companies = list()
	for (var/company in map.custom_company_nr)
		if (company_may_operate(user, company) || find_company_member(user, company))
			companies += company
	if (!companies.len)
		to_chat(user, SPAN_NOTICE("You have no company to pay this into. To buy shares, hold the money in your other hand."))
		return
	var/amount = M.amount
	var/company = player_input(user, "Pay [amount] [M.name] into which company's profits?", "Pay in", companies[1], "anything", companies, TRUE)
	if (!company || !(company in companies) || QDELETED(src) || QDELETED(M) || M.loc != user || !user.item_is_in_hands(M) || M.amount != amount || !within_reach(src, user, 2) || user.incapacitated() || persistence_admission_blocked())
		return
	if (!company_may_operate(user, company) && !find_company_member(user, company))
		return
	var/worth = round(amount * shop_coin_unit(M), SHOP_NOISE)
	if (!user.unEquip(M))
		return
	qdel(M)
	if (currency == "standard")
		map.custom_company_value[company] += worth
	else
		if (!map.custom_company_fiat_value[company])
			map.custom_company_fiat_value[company] = list()
		map.custom_company_fiat_value[company][currency] = (map.custom_company_fiat_value[company][currency] || 0) + worth
	to_chat(user, SPAN_NOTICE("You pay [shop_worth_text(worth, currency)] into [company]'s profits."))
	GLOB.nanomanager.update_uis(src)

#undef SHOP_LOG_MAX
#undef SHOP_WAGE_DAYS_MAX
#undef SHOP_WAGE_PAY_MAX
#undef SHOP_NOISE
