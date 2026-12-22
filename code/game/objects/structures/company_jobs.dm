// Company jobs (Val, 2026-12-22; docs/shop-tills.md). A company asks for goods
// on any fastened notice board and locks the whole pay into the board first.
// Anyone who brings the goods is paid from it on the spot, whatever their
// faction. The goods wait in the board until the company collects them.
// Jobs, coins and goods are items in the board and save with it.

#define COMPANY_JOBS_PER_COMPANY 4
#define COMPANY_JOBS_PER_BOARD 12
#define COMPANY_JOB_UNITS 100
#define COMPANY_JOB_PAY 50
#define COMPANY_JOB_DELIVERIES 40
// The commodity of a job that asks for goods like the one its poster held.
#define COMPANY_JOB_SAMPLE "sample"

/// One company's job. Its contents are the pay still set aside.
/obj/item/company_job
	name = "sealed company job"
	desc = "Pay set aside inside a notice board."
	invisibility = 101
	var/company
	var/commodity			// a work-order good, or COMPANY_JOB_SAMPLE
	var/sample_path = null	// sample jobs: the exact type wanted
	var/sample_name = null	// sample jobs: the exact name wanted
	var/denomination
	var/remaining = 0
	var/unit_pay = 0

/// One delivery waiting for its company. Its contents are the goods.
/obj/item/company_delivery
	name = "sealed company delivery"
	desc = "Goods waiting inside a notice board."
	invisibility = 101
	var/company

/// Returns the name of the goods this job wants.
/obj/item/company_job/proc/goods_name()
	if (commodity == COMPANY_JOB_SAMPLE)
		return sample_name
	var/list/labels = faction_work_commodities()
	return labels[commodity] || commodity

/// Returns how many units of this job's goods item I holds, or 0 when it is something else.
/obj/item/company_job/proc/units(obj/item/I)
	if (commodity != COMPANY_JOB_SAMPLE)
		return faction_work_item_units(I, commodity)
	if (I?.type != sample_path || I.name != sample_name || company_job_sample_refusal(I))
		return 0
	var/obj/item/stack/S = I
	return istype(S) ? S.amount : 1

/// Returns why an item cannot be asked for or handed in by its look alone, or null when it can.
/proc/company_job_sample_refusal(obj/item/I)
	if (work_goods_unfit(I))
		return "That can't be handed in."
	if (istype(I, /obj/item/stack/money))
		return "A job can't ask for money."
	if (I.contents.len || (istype(I, /obj/item/weapon/reagent_containers) && !istype(I, /obj/item/weapon/reagent_containers/food/snacks)))
		return "A job can't ask for something that holds other things."
	var/obj/item/stack/S = I
	if (istype(S) && (S.amount < 1 || S.amount != round(S.amount)))
		return "That can't be handed in."
	return null

/// Returns the companies H may operate, by name.
/proc/companies_operated(mob/living/human/H)
	. = list()
	for (var/company in map?.custom_company_nr)
		if (company_may_operate(H, company))
			. += company

/// Returns the open job named by its reference in a button, or null.
/obj/structure/noticeboard/proc/company_job_find(value)
	var/obj/item/company_job/J = locate(value) in contents
	return istype(J) && J.remaining > 0 && !QDELETED(J) ? J : null

/// Returns TRUE when a company has coins or goods inside this board.
/obj/structure/noticeboard/proc/company_jobs_held()
	return !!((locate(/obj/item/company_job) in contents) || (locate(/obj/item/company_delivery) in contents))

/// Drops all company pay and goods on the tile when the board is destroyed.
/obj/structure/noticeboard/proc/company_jobs_salvage()
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/obj/item/I in contents.Copy())
		if (istype(I, /obj/item/company_job) || istype(I, /obj/item/company_delivery))
			for (var/obj/item/held in I.contents.Copy())
				held.forceMove(T)

/// Handles a company job button for H. Returns why it was refused, or null.
/obj/structure/noticeboard/proc/company_job_act(mob/living/human/H, action, list/params)
	if (work_order_busy || persistence_admission_blocked())
		return "The board is busy. Try again in a moment."
	if (!anchored)
		return "Fasten the board first."
	if (!work_orders_local(H))
		return "Stand at the board with your hands free to use."
	switch (action)
		if ("job_post")
			return company_job_post(H, params["company"], params["commodity"], text2num("[params["quantity"]]"), params["denomination"], text2num("[params["pay"]]"))
		if ("job_deliver")
			return company_job_deliver(H, company_job_find(params["value"]))
		if ("job_cancel")
			return company_job_cancel(H, company_job_find(params["value"]))
		if ("job_collect")
			return company_job_collect(H)

/// Posts a job for company and locks its pay from H's hands and pockets into the board. Returns why not, or null once posted.
/obj/structure/noticeboard/proc/company_job_post(mob/living/human/H, company, commodity, quantity, denomination, pay)
	if (!(company in companies_operated(H)))
		return "You don't run that company."
	if (!faction_work_coin_type(denomination))
		return "Jobs are paid in copper, silver or gold coins."
	if (!isnum(quantity) || quantity != round(quantity) || quantity < 1 || quantity > COMPANY_JOB_UNITS)
		return "The quantity must be a whole number from 1 to [COMPANY_JOB_UNITS]."
	if (!isnum(pay) || pay != round(pay) || pay < 1 || pay > COMPANY_JOB_PAY)
		return "The pay for each must be a whole number from 1 to [COMPANY_JOB_PAY]."
	var/total = 0
	var/own = 0
	for (var/obj/item/company_job/other in contents)
		total++
		if (other.company == company)
			own++
	if (own >= COMPANY_JOBS_PER_COMPANY)
		return "[company] already has [own] jobs on this board."
	if (total >= COMPANY_JOBS_PER_BOARD)
		return "The board is full of jobs."
	var/obj/item/sample = null
	if (commodity == COMPANY_JOB_SAMPLE)
		sample = H.get_active_hand() || H.get_inactive_hand()
		if (istype(sample, /obj/item/stack/money))
			sample = H.get_inactive_hand()
		if (!sample)
			return "Hold one of the goods you want."
		var/refusal = company_job_sample_refusal(sample)
		if (refusal)
			return refusal
	else if (!(commodity in faction_work_commodities()))
		return "The board doesn't take jobs for that."
	var/list/plan = faction_work_coin_plan(H, denomination, quantity * pay)
	if (!plan)
		return "Carry [quantity * pay] [denomination] coins in your hands or pockets. They are locked in the board until the work is done."
	work_order_busy = TRUE
	var/obj/item/company_job/J = new(src)
	if (!shop_coins_take(H, plan, J))
		shop_give_back(J, H)
		work_order_busy = FALSE
		return "The coins could not be set aside."
	J.company = company
	J.commodity = commodity
	J.sample_path = sample?.type
	J.sample_name = sample?.name
	J.denomination = denomination
	J.unit_pay = pay
	J.remaining = quantity
	work_order_busy = FALSE
	to_chat(H, SPAN_NOTICE("You post the job and lock [quantity * pay] [denomination] coins in the board."))
	return null

/// Hands in what H holds for job J and pays them for it. Returns why not, or null once paid.
/obj/structure/noticeboard/proc/company_job_deliver(mob/living/human/H, obj/item/company_job/J)
	if (!J)
		return "That job is no longer open."
	var/obj/item/I = H.get_active_hand()
	if (!J.units(I))
		I = H.get_inactive_hand()
	var/held = J.units(I)
	if (!held)
		return "Hold the goods this job asks for."
	var/waiting = 0
	for (var/obj/item/company_delivery/other in contents)
		waiting++
	if (waiting >= COMPANY_JOB_DELIVERIES)
		return "The board is full of goods. The companies have to collect some first."
	var/count = min(held, J.remaining)
	var/list/plan = faction_work_coin_plan(J, J.denomination, count * J.unit_pay)
	if (!plan)
		return "The pay for this job is not all there."
	work_order_busy = TRUE
	var/obj/item/company_delivery/D = new(src)
	D.company = J.company
	if (!company_job_take_goods(H, I, D, count, held))
		qdel(D)
		work_order_busy = FALSE
		return "The board could not take those goods."
	J.remaining -= count
	var/pay = count * J.unit_pay
	shop_coins_hand(plan, H, src)
	to_chat(H, SPAN_NOTICE("You hand in [count] and are paid [pay] [J.denomination]."))
	if (J.remaining < 1)
		qdel(J)
	work_order_busy = FALSE
	return null

/// Moves count of the held units in I into delivery D. Returns TRUE when they moved.
/obj/structure/noticeboard/proc/company_job_take_goods(mob/living/human/H, obj/item/I, obj/item/company_delivery/D, count, held)
	if (count == held)
		return H.transfer_held_item_to(I, D)
	var/obj/item/stack/S = I
	if (!istype(S) || S.amount != held)
		return FALSE
	var/obj/item/stack/part = S.split(count)
	if (!part)
		return FALSE
	if (!part.forceMove(D))
		S.amount += part.amount
		qdel(part)
		. = FALSE
	else
		part.update_icon()
		part.update_strings()
		. = TRUE
	S.update_icon()
	S.update_strings()

/// Takes job J down. Its unspent pay goes to H, or waits for the company when a faction officer clears their board. Returns why not, or null once done.
/obj/structure/noticeboard/proc/company_job_cancel(mob/living/human/H, obj/item/company_job/J)
	if (!J)
		return "That job is no longer open."
	if (company_may_operate(H, J.company))
		shop_give_back(J, H)
		to_chat(H, SPAN_NOTICE("You take the job down and get the unspent pay back."))
		return null
	if (!work_orders_officer(H))
		return "Only [J.company] can take that job down."
	J.remaining = 0
	to_chat(H, SPAN_NOTICE("You take the job down. [J.company] can collect its coins here."))
	return null

/// Hands H one delivery, or the coins of a job that was taken down, for a company they run. Returns why not, or null once done.
/obj/structure/noticeboard/proc/company_job_collect(mob/living/human/H)
	if (!H.has_empty_hand())
		return "Free a hand first."
	for (var/obj/item/I in contents)
		var/obj/item/company_delivery/D = I
		var/obj/item/company_job/J = I
		if (istype(D) ? company_may_operate(H, D.company) : (istype(J) && J.remaining < 1 && company_may_operate(H, J.company)))
			for (var/obj/item/held in I.contents.Copy())
				H.put_in_hands(held)
			if (!I.contents.len)
				qdel(I)
			return null
	return "Nothing is waiting for a company you run."

/// Returns the Company jobs section of the board as user sees it, or null when there is nothing to show them.
/obj/structure/noticeboard/proc/company_jobs_section(mob/living/human/user)
	if (!work_orders_local(user))
		return null
	var/list/mine = companies_operated(user)
	var/list/items = list()
	var/officer = work_orders_officer(user)
	var/waiting = 0
	for (var/obj/item/I in contents)
		var/obj/item/company_delivery/D = I
		if (istype(D))
			waiting += (D.company in mine)
			continue
		var/obj/item/company_job/J = I
		if (!istype(J))
			continue
		var/own = (J.company in mine)
		if (J.remaining < 1)
			waiting += own
			continue
		var/list/buttons = list(panel_button("Hand in goods", "job_deliver", "\ref[J]"))
		if (own || officer)
			buttons += list(panel_button("Take down", "job_cancel", "\ref[J]"))
		items += list(panel_item("[J.company]: [J.goods_name()]", "[J.remaining] wanted, [J.unit_pay] [J.denomination] each", buttons))
	if (!items.len && !mine.len)
		return null
	var/list/forms = null
	var/list/controls = null
	if (mine.len)
		var/list/owners = list()
		for (var/company in mine)
			owners += list(panel_option(company, company))
		var/list/goods = list(panel_option(COMPANY_JOB_SAMPLE, "More of what I'm holding"))
		var/list/labels = faction_work_commodities()
		for (var/id in labels)
			goods += list(panel_option(id, labels[id]))
		var/list/coins = list(panel_option("copper", "Copper"), panel_option("silver", "Silver"), panel_option("gold", "Gold"))
		forms = list(panel_form("Post a job", "job_post", 1, list(
			panel_field("company", "Company", mine[1], "choice", owners),
			panel_field("commodity", "Goods", COMPANY_JOB_SAMPLE, "choice", goods),
			panel_field("quantity", "How many (1-[COMPANY_JOB_UNITS])", 1),
			panel_field("denomination", "Coin", "copper", "choice", coins),
			panel_field("pay", "Coins each (1-[COMPANY_JOB_PAY])", 1)), "Lock in the pay and post"))
		controls = list(panel_button("Collect goods ([waiting])", "job_collect", 1, !waiting))
	return panel_section("Company jobs", list("Anyone can do these. The pay is already locked in the board."), items = items, buttons = controls, forms = forms, empty = "No company has posted a job.")

#undef COMPANY_JOBS_PER_COMPANY
#undef COMPANY_JOBS_PER_BOARD
#undef COMPANY_JOB_UNITS
#undef COMPANY_JOB_PAY
#undef COMPANY_JOB_DELIVERIES
#undef COMPANY_JOB_SAMPLE
