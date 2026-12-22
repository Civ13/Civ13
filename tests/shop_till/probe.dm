// Native till, clerk and company job probe, included by
// tests/ecology_spawning/run_linux.py, never by the game DME. It drives
// code/modules/1713/shop_till.dm and code/game/objects/structures/company_jobs.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/shop_probe/New()
	map = src
/mob/living/human/shop_probe/New()
	icon_update = FALSE
	return
var/shop_p_failures = 0
var/shop_p_runtime_error = FALSE
/proc/shop_p_check(condition, label)
	if (!condition)
		shop_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	shop_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/shop_p_human(x, y, label)
	var/mob/living/human/shop_probe/H = new(locate(x, y, 1))
	H.real_name = label
	H.name = label
	H.stat = CONSCIOUS
	H.hand = 0
	H.civilization = "none"
	return H

/// Puts count coins of a type in H's hand.
/proc/shop_p_coins(mob/living/human/H, path, count)
	var/obj/item/stack/money/M = new path(get_turf(H))
	M.amount = count
	H.put_in_hands(M)
	return M

/// Total worth of the coins H holds and those on their tile.
/proc/shop_p_worth(mob/living/human/H)
	return shop_coins_worth(H) + shop_coins_worth(get_turf(H))

/// Clears H's hands and the coins on their tile.
/proc/shop_p_clear(mob/living/human/H)
	for (var/obj/item/I in H.contents + H.loc.contents)
		H.remove_from_mob(I)
		qdel(I)

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.nanomanager = new /datum/nanomanager
		movementMachine = new
		var/obj/map_metadata/shop_probe/M = new
		M.ID = MAP_NOMADS_CONTINENTAL
		M.persistence = TRUE
		shop_p_tills()
		shop_p_clerks()
		shop_p_marks()
		shop_p_pump()
		shop_p_jobs()
	catch (var/exception/e)
		shop_p_runtime_error = TRUE
		world.log << "runtime error [e] [e.file]:[e.line]"
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = shop_p_failures, "runtime_error" = shop_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/shop_p_company(name, mob/living/human/H)
	map.custom_company_nr += name
	map.custom_company[name] = list(list(H, 100, 0))
	map.custom_company_value[name] = 0

/proc/shop_p_tills()
	var/mob/living/human/owner = shop_p_human(5, 5, "Olive Owner")
	var/mob/living/human/buyer = shop_p_human(6, 6, "Bert Buyer")
	shop_p_company("Olive & Co", owner)
	map.custom_civs["Eagles"] = list(0, 0, 0, null, 0, 0, 0, 0, 10, 0)
	var/obj/structure/vending/sales/market_stall/S = new(locate(6, 5, 1))
	S.owner = "Olive & Co"
	S.moneyin = 2.5 // counted before tills existed
	sleep(5)
	var/obj/item/stack/material/wood/planks = new(owner, 20, FALSE)
	planks.color = "#335599"
	owner.put_in_hands(planks)
	S.add_product(planks, 1, owner)
	var/datum/data/vending_product/R = S.product_records[1]
	shop_p_check(R.amount == 20 && R.stack_color == "#335599", "a dyed stack is listed with its colour")
	S.shop_count_tray()
	shop_p_check(S.moneyin == 2.5 && shop_coins_worth(S.shop_tray()) == 2.5, "money counted by the old stall becomes coins once")
	S.shop_count_tray()
	S.ui_act("remove_money", list(), buyer, null)
	shop_p_check(S.moneyin == 0 && shop_p_worth(buyer) == 2.5, "taking it back returns 2.5 silver in whole coins ([shop_p_worth(buyer)])")
	shop_p_clear(buyer)

	// A stranger and a buyer meet a locked drawer.
	shop_p_check(!S.shop_till_opens(buyer) && !S.shop_till_first_key(buyer), "the till is locked to strangers and gives them no key")
	shop_p_check(S.shop_till_first_key(owner) && S.shop_till_opens(owner), "the operator takes the till's key and it opens")
	shop_p_check(!S.shop_till_first_key(owner), "only one key comes with the till")

	// Gold for a one-silver plank: no change in an empty till, so no sale.
	shop_p_coins(buyer, /obj/item/stack/money/goldcoin, 1)
	S.attackby(buyer.get_active_hand() || buyer.get_inactive_hand(), buyer)
	shop_p_check(S.moneyin == 4 && !shop_p_worth(buyer), "the gold coin waits in the tray")
	shop_p_check(!S.complete_purchase(R, buyer, 1) && S.status_error && R.amount == 20 && S.moneyin == 4, "without change the sale is refused and the coin stays the buyer's")
	S.currently_vending = null
	var/obj/item/shop_till/T = S.shop_till()
	S.attackby(shop_p_coins(owner, /obj/item/stack/money/silvercoin, 5), owner)
	shop_p_check(shop_coins_worth(T) == 5 && S.moneyin == 4, "the operator's coins go in the drawer as change")
	shop_p_check(S.complete_purchase(R, buyer, 1), "with change in the till the sale goes through")
	sleep(20)
	shop_p_check(shop_p_worth(buyer) == 3 && shop_coins_worth(T) == 6 && S.moneyin == 0, "the buyer gets 3 silver back and the till holds 6")
	shop_p_check(map.custom_company_value["Olive & Co"] == 0, "takings no longer appear as company money by themselves")
	var/obj/item/stack/material/wood/sold = locate(/obj/item/stack/material/wood) in S.loc
	shop_p_check(sold && sold.amount == 1 && sold.color == "#335599" && R.amount == 19, "the sold stack keeps its colour")
	shop_p_clear(buyer)

	// Sales tax leaves the drawer in coins and the rest stays owed.
	buyer.civilization = "Eagles"
	S.attackby(shop_p_coins(buyer, /obj/item/stack/money/silvercoin, 2), buyer)
	S.vend_ready = TRUE
	S.currently_vending = null
	var/before = shop_coins_worth(T)
	S.attackby(shop_p_coins(owner, /obj/item/stack/money/coppercoin, 9), owner)
	shop_p_check(S.complete_purchase(R, buyer, 1), "a taxed sale at 1.1 silver goes through")
	sleep(20)
	var/list/civ = map.custom_civs["Eagles"]
	shop_p_check(shop_p_worth(buyer) == 0.9 && abs(civ[5] + shop_coins_worth(T) - (before + 0.9 + 1.1)) < 0.01, "every coin is with the buyer, the till or the treasury ([shop_p_worth(buyer)], [civ[5]], [shop_coins_worth(T)])")
	var/list/owed = T.tax_owed["standard"]
	shop_p_check(abs(civ[5] + owed["Eagles"] - 0.1) < 0.01, "tax paid and tax owed add up to 0.1")
	shop_p_clear(buyer)
	buyer.civilization = "none"

	// The key turns the lock, and a crowbar breaks it for anybody.
	var/obj/item/weapon/key/key = shop_p_key(owner)
	owner.put_in_hands(key)
	S.attackby(key, owner)
	shop_p_check(!T.drawer_lock.locked && S.shop_till_opens(buyer), "the key unlocks the drawer, and an unlocked drawer opens for anyone")
	S.attackby(key, owner)
	S.shop_till_window(owner)
	S.manage_interact(owner, "manage", null, TRUE)
	shop_p_check(T.drawer_lock.locked && !S.shop_till_opens(buyer), "the key locks it again")
	var/obj/item/weapon/crowbar/bar = new(buyer.loc)
	buyer.put_in_hands(bar)
	S.attackby(bar, buyer)
	shop_p_check(T.drawer_lock && bar.loc == buyer, "a crowbar does nothing without harm intent")
	buyer.a_intent = I_HARM
	S.attackby(bar, buyer)
	shop_p_check(!T.drawer_lock && findtext(T.log[T.log.len], "lock was broken"), "prising breaks the lock and the book says so")
	buyer.a_intent = I_HELP
	shop_p_clear(buyer)
	shop_p_check(S.shop_till_opens(buyer), "a till with a broken lock opens for anyone")
	var/held = shop_coins_worth(T)
	S.shop_till_act("till_empty", list(), buyer)
	shop_p_check(shop_p_worth(buyer) == held && !shop_coins_worth(T), "the thief carries off the coins themselves ([held])")
	shop_p_check(findtext(T.log[T.log.len], "outside the company"), "the book records it")
	S.shop_till_act("till_empty", list(), buyer)
	shop_p_check(shop_p_worth(buyer) == held, "an emptied till gives nothing more")
	shop_p_clear(buyer)

	// Notes of a paper currency work the same way.
	fiat.currency_list["probe"] = list("Probe Mark", "mark", "A note.", "5dollar", 1, 0)
	S.accepted_currency = "probe"
	R.price = 2.5
	S.currently_vending = null
	S.vend_ready = TRUE
	buyer.put_in_hands(new /obj/item/stack/money/fiat(get_turf(buyer), 4, "probe"))
	S.attackby(buyer.get_active_hand() || buyer.get_inactive_hand(), buyer)
	shop_p_check(S.moneyin == 4 && S.complete_purchase(R, buyer, 1), "a sale in notes goes through")
	sleep(20)
	shop_p_check(shop_p_worth(buyer) == 1 && shop_coins_worth(T) == 3, "the price rounds up to whole notes and change is a note")
	shop_p_clear(buyer)

	// A smashed stall leaves its money on the ground.
	var/turf/ground = S.loc
	qdel(S)
	shop_p_check(shop_coins_worth(ground) == 3, "a destroyed stall spills its till")
	for (var/obj/item/I in ground)
		qdel(I)

	// Counted stalls give whole coins back.
	var/obj/structure/vending/sales/market_stall/G = new(locate(6, 5, 1))
	G.moneyin = 1
	G.ui_act("remove_money", list(), buyer, null)
	var/obj/item/stack/money/back = locate(/obj/item/stack/money) in G.loc
	shop_p_check(shop_coins_worth(G.loc) == 1 && back.amount == round(back.amount), "one silver comes back as whole coins, not a quarter of a gold one")
	shop_p_check(!G.shop_till() && host_lock_refusal(G, "warded"), "a stall nobody owns has no till")
	qdel(back)
	qdel(G)

	// Coins paid in at the market are the company's profit again.
	var/obj/structure/stockmarket/market = new(locate(5, 6, 1))
	var/datum/agent_character/answers = new
	agent_characters[owner] = answers
	answers.pending_choice = "Olive & Co"
	answers.pending_choice_until = world.time + 100
	shop_p_clear(owner)
	market.attackby(shop_p_coins(owner, /obj/item/stack/money/goldcoin, 3), owner)
	shop_p_check(map.custom_company_value["Olive & Co"] == 12 && !shop_p_worth(owner), "three gold paid in are 12 silver of profit")
	agent_characters -= owner
	qdel(answers)
	market.attackby(shop_p_coins(buyer, /obj/item/stack/money/goldcoin, 1), buyer)
	shop_p_check(shop_p_worth(buyer) == 4, "somebody with no company keeps their coin")
	shop_p_clear(buyer)
	qdel(market)
	qdel(owner)
	qdel(buyer)

/obj/structure/vending/sales/market_stall/shop_probe
	var/today = 100
/obj/structure/vending/sales/market_stall/shop_probe/shop_day()
	return today

/proc/shop_p_clerks()
	var/mob/living/human/owner = shop_p_human(5, 5, "Olive Owner")
	var/mob/living/human/clerk = shop_p_human(6, 6, "Cara Clerk")
	shop_p_company("Hill Bakery", owner)
	var/obj/structure/vending/sales/market_stall/shop_probe/S = new(locate(6, 5, 1))
	S.owner = "Hill Bakery"
	sleep(5)
	var/obj/item/stack/material/wood/first = new(owner, 2, FALSE)
	S.add_product(first, 1, null)
	var/datum/data/vending_product/R = S.product_records[1]
	S.shop_clerk_act("stock_key", list(), clerk)
	shop_p_check(!shop_p_key(clerk), "a stranger cannot cut a stock key")
	S.shop_clerk_act("stock_key", list(), owner)
	var/obj/item/weapon/key/K = shop_p_key(owner)
	shop_p_check(K && K.code == S.shop_till().stock_code, "the operator cuts a stock key")
	var/obj/item/stack/material/wood/more = new(clerk, 3, FALSE)
	clerk.put_in_hands(more)
	S.attackby(more, clerk)
	shop_p_check(R.amount == 2 && more.loc == clerk, "without the key nobody else restocks")
	owner.remove_from_mob(K)
	clerk.put_in_hands(K)
	shop_p_coins(owner, /obj/item/stack/money/silvercoin, 9)
	shop_p_check(S.shop_set_wages(owner, "silver", 5, 2) && shop_p_worth(owner) == 9, "wages the operator can't cover are refused")
	shop_p_check(!S.shop_set_wages(owner, "silver", 2, 4) && shop_p_worth(owner) == 1, "eight silver are set aside from the operator's hand")
	S.attackby(more, clerk)
	shop_p_check(R.amount == 5, "the clerk restocks with the key")
	var/obj/item/weapon/hammer/tool = new(clerk)
	S.attackby(tool, clerk)
	shop_p_check(S.product_records.len == 1 && tool.loc == clerk, "the clerk can't put new goods on sale")
	S.shop_clerk_window(clerk)
	shop_p_check(length(S.shop_clerk_section()), "the Clerks section is built")
	shop_p_check(!S.shop_till_opens(clerk), "the stock key doesn't open the till")
	S.shop_stocked(clerk, "more")
	shop_p_check(S.shop_draw_wages(clerk) == 2 && !S.shop_draw_wages(clerk), "one day's wage is drawn once")
	S.today = 101
	S.shop_stocked(clerk, "more")
	shop_p_check(S.shop_end_wages(owner) == 4 && shop_p_worth(owner) == 5, "ending the wages returns only the unearned days")
	S.today = 102
	S.shop_stocked(clerk, "more")
	S.shop_clerk_act("stock_recut", list(), owner)
	shop_p_check(!S.shop_may_stock(clerk), "after the lock changes the old key no longer restocks")
	shop_p_check(S.shop_draw_wages(clerk) == 2 && shop_p_worth(clerk) == 4, "the clerk still draws the day they worked")
	shop_p_check(!(locate(/obj/item/shop_wages) in S), "a spent wage packet is gone")
	qdel(S)
	shop_p_clear(owner)
	shop_p_clear(clerk)
	qdel(owner)
	qdel(clerk)

/// Stacks keep their marks on a stall: stone its land, seed its strain.
/proc/shop_p_marks()
	var/mob/living/human/owner = shop_p_human(5, 5, "Olive Owner")
	shop_p_company("Marked Goods", owner)
	var/obj/structure/vending/sales/market_stall/S = new(locate(6, 5, 1))
	S.owner = "Marked Goods"
	sleep(5)
	var/obj/item/stack/material/stone/far = new(owner, 10, FALSE)
	far.origin = MAP_NOMADS_GAIA
	S.add_product(far, 2, null)
	var/datum/data/vending_product/R = S.product_records[1]
	shop_p_check(R.amount == 10 && R.is_stack && far.loc == S, "the stall keeps the stone itself")
	shop_p_check(findtext(S.sales_display_name(R), stone_origin_name(MAP_NOMADS_GAIA)), "the listing names the stone's land")
	var/obj/item/stack/material/stone/same = new(owner, 5, FALSE)
	same.origin = MAP_NOMADS_GAIA
	var/obj/item/stack/material/stone/other = new(owner, 5, FALSE)
	other.origin = MAP_NOMADS_ASIA
	shop_p_check(R.takes_stack_of(same) && !R.takes_stack_of(other), "stone from another land gets its own listing")
	owner.put_in_hands(same)
	var/obj/item/stack/material/stone/floor = new(owner.loc, 7, FALSE)
	floor.origin = MAP_NOMADS_GAIA
	S.stock(same, R, owner)
	shop_p_check(floor.amount == 7, "stocking never adds to a pile at the seller's feet")
	qdel(floor)
	shop_p_check(R.amount == 15 && far.amount == 15 && R.product_item.len == 1, "matching stone tops up the kept stack")
	R.get_product(S.loc, 4, null)
	var/obj/item/stack/material/stone/sold = locate(/obj/item/stack/material/stone) in S.loc
	shop_p_check(sold && sold.amount == 4 && sold.origin == MAP_NOMADS_GAIA && R.amount == 11 && far.amount == 11, "sold stone still comes from its land")
	qdel(sold)
	R.get_product(S.loc, 11, null)
	shop_p_check(far.loc == S.loc && far.amount == 11 && !R.amount && !R.product_item.len, "buying the rest hands over the last stack")
	qdel(far)
	var/obj/item/stack/material/stone/again = new(owner, 3, FALSE)
	again.origin = MAP_NOMADS_GAIA
	shop_p_check(R.takes_stack_of(again) && !R.takes_stack_of(other), "a sold-out listing still takes only stone from its land")
	shop_p_check(findtext(S.sales_display_name(R), stone_origin_name(MAP_NOMADS_GAIA)), "a sold-out listing still names the land")
	owner.put_in_hands(again)
	S.stock(again, R, owner)
	shop_p_check(R.amount == 3 && R.product_item.len == 1 && !R.sample, "restocking a sold-out listing adds only what was brought")

	var/obj/item/stack/farming/seeds/wheat/seed = new(owner, 6, FALSE)
	seed.strain_name = "Probe Gold"
	seed.gene_yield = 2
	seed.update_strain_name()
	S.add_product(seed, 1, null)
	R = S.product_records[S.product_records.len]
	var/obj/item/stack/farming/seeds/wheat/plain = new(owner, 3, FALSE)
	shop_p_check(!R.takes_stack_of(plain), "plain seed doesn't join a bred strain")
	R.get_product(S.loc, 2, null)
	var/obj/item/stack/farming/seeds/bought = locate(/obj/item/stack/farming/seeds) in S.loc
	shop_p_check(bought && bought.amount == 2 && bought.strain_name == "Probe Gold" && bought.gene_yield == 2 && R.amount == 4, "sold seed keeps its strain")
	qdel(bought)

	// A listing from before: only a count, with one kept stack added since.
	var/obj/item/stack/material/wood/probe = new(owner, 1, FALSE)
	var/datum/data/vending_product/old = new(S, probe.type, probe.name, 8, 1)
	old.is_stack = TRUE
	S.product_records += old
	shop_p_check(old.takes_stack_of(probe), "an older listing still takes plain goods")
	probe.amount = 2
	owner.put_in_hands(probe)
	S.stock(probe, old, owner)
	old.get_product(S.loc, 5, null)
	var/total = 0
	for (var/obj/item/stack/material/wood/W in S.loc)
		total += W.amount
	shop_p_check(total == 5 && old.amount == 5 && !old.product_item.len, "an older listing sells its kept and counted goods ([total], [old.amount])")
	for (var/obj/item/stack/material/wood/W in S.loc)
		qdel(W)

/proc/shop_p_key(mob/living/human/H)
	return (locate(/obj/item/weapon/key) in H) || (locate(/obj/item/weapon/key) in H.loc)

/proc/shop_p_pump()
	var/mob/living/human/owner = shop_p_human(5, 5, "Olive Owner")
	var/mob/living/human/buyer = shop_p_human(6, 6, "Bert Buyer")
	shop_p_company("Red Oil", owner)
	var/obj/structure/fuelpump/P = new(locate(6, 5, 1))
	P.owner = "Red Oil"
	P.price = 2
	P.vol = 50
	P.fueltype = "diesel"
	var/obj/item/stack/money/silvercoin/old = new(null)
	old.amount = 7
	P.storedval = list(old)
	var/obj/item/stack/money/M = shop_p_coins(buyer, /obj/item/stack/money/silvercoin, 10)
	var/datum/topic_state/default/fuel_pump_purchase/quote = new(buyer, M, P.price, P.fueltype)
	P.complete_purchase(buyer, quote)
	shop_p_check(P.unlockedvol == 5 && !shop_p_worth(buyer), "ten silver buy five units of fuel")
	shop_p_check(shop_coins_worth(P.shop_till()) == 17 && !P.storedval.len, "the pump's till holds the payment and what the old pump had kept")
	shop_p_check(!P.shop_till_opens(buyer) && P.shop_till_first_key(owner) && P.shop_till_opens(owner), "only the company's key opens it")
	P.shop_till_act("till_empty", list(), owner)
	shop_p_check(shop_p_worth(owner) == 17, "the operator collects it")
	qdel(P)
	shop_p_clear(owner)
	qdel(owner)
	qdel(buyer)

/proc/shop_p_jobs()
	var/mob/living/human/owner = shop_p_human(5, 5, "Olive Owner")
	var/mob/living/human/worker = shop_p_human(6, 6, "Wes Worker")
	shop_p_company("Mill Co", owner)
	var/obj/structure/noticeboard/B = new(locate(6, 5, 1))
	shop_p_check(B.company_job_post(worker, "Mill Co", "logs", 5, "silver", 2), "somebody outside the company can't post for it")
	shop_p_coins(owner, /obj/item/stack/money/silvercoin, 12)
	shop_p_check(B.company_job_post(owner, "Mill Co", "logs", 7, "silver", 2) && shop_p_worth(owner) == 12, "a job the poster can't pay is refused")
	shop_p_check(!B.company_job_post(owner, "Mill Co", "logs", 5, "silver", 2) && shop_p_worth(owner) == 2, "ten silver are locked in the board")
	var/obj/item/company_job/J = locate(/obj/item/company_job) in B
	var/list/seen = B.company_jobs_section(worker)
	shop_p_check(length(seen?["items"]) == 1 && !seen["forms"] && length(B.company_jobs_section(owner)["forms"]) == 1, "anyone at the board reads the job, and only the company gets the posting form")
	shop_p_check(J && shop_coins_worth(J) == 10 && B.company_jobs_held(), "the pay sits in the job")
	var/obj/item/stack/material/wood/logs = new(worker, 3, FALSE)
	worker.put_in_hands(logs)
	shop_p_check(!B.company_job_act(worker, "job_deliver", list("value" = "\ref[J]")) && shop_p_worth(worker) == 6 && J.remaining == 2, "an outsider hands in three logs and is paid six silver")
	shop_p_clear(worker)
	logs = new(worker, 5, FALSE)
	worker.put_in_hands(logs)
	shop_p_check(!B.company_job_deliver(worker, J) && shop_p_worth(worker) == 4 && logs.amount == 3 && QDELETED(J), "the job takes only the two still wanted and closes")
	shop_p_check(B.company_job_deliver(worker, B.company_job_find("\ref[J]")) && logs.amount == 3, "a closed job takes nothing")
	shop_p_clear(worker)
	shop_p_check(B.company_job_collect(worker), "an outsider can't collect the goods")
	shop_p_clear(owner)
	B.company_job_collect(owner)
	shop_p_clear(owner)
	B.company_job_collect(owner)
	shop_p_check(!B.company_jobs_held(), "the company collects both deliveries")
	shop_p_clear(owner)

	// A job for more of what the poster holds.
	owner.put_in_hands(new /obj/item/weapon/hammer(owner.loc))
	shop_p_coins(owner, /obj/item/stack/money/coppercoin, 20)
	shop_p_check(!B.company_job_post(owner, "Mill Co", "sample", 2, "copper", 10), "a job can ask for more of a held item")
	J = locate(/obj/item/company_job) in B
	worker.put_in_hands(new /obj/item/weapon/wrench(worker.loc))
	shop_p_check(J?.sample_path == /obj/item/weapon/hammer && B.company_job_deliver(worker, J), "a different tool is refused")
	shop_p_clear(worker)
	worker.put_in_hands(new /obj/item/weapon/hammer(worker.loc))
	shop_p_check(!B.company_job_deliver(worker, J) && shop_p_worth(worker) == 1, "the same tool is paid")
	shop_p_check(B.company_job_cancel(worker, J), "an outsider can't take a job down")
	shop_p_clear(owner)
	shop_p_check(!B.company_job_cancel(owner, J) && shop_p_worth(owner) == 1, "taking it down returns the unspent pay")
	shop_p_coins(owner, /obj/item/stack/money/coppercoin, 5)
	B.company_job_post(owner, "Mill Co", "flint", 5, "copper", 1)
	var/turf/ground = B.loc
	qdel(B)
	shop_p_check(shop_coins_worth(ground) == 0.5 && (locate(/obj/item/weapon/hammer) in ground), "a destroyed board spills pay and goods")
