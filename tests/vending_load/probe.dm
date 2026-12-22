// Production vending machines across a whole-world save/load on a synthetic
// 6x4x1 world. Saved product records are constructed without arguments.
/mob/living/human/furniture_vendor_fixture/New()
	return
/mob/living/human/furniture_vendor_fixture/update_icons()
	return

/obj/map_metadata/vending_fixture/New()
	return
/obj/structure/vending/vending_fixture
	products = list(/obj/item/stack/material/wood = 2)
/mob/living/vending_fixture/New()
	return
/mob/living/vending_fixture/restrained()
	return FALSE
/mob/living/vending_fixture/update_icons()
	return
/proc/vending_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "vending_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Vending fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "vending_result.txt")
	del(world)
	sleep(1)
/world/New()
	OpenPort("none")
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/vending_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	map.persistence = TRUE
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
	// A player-stocked rack holds the real item; a vendor builds its own list.
	var/obj/structure/vending/craftable/rifles/wood/rack = new(locate(2,2,1))
	var/mob/living/vending_fixture/customer = new(locate(2,3,1))
	var/obj/item/stack/material/wood/stocked = new(customer)
	stocked.amount = 5
	customer.l_hand = stocked
	rack.attackby(stocked, customer)
	var/datum/data/vending_product/record = rack.product_records[1]
	vending_check(record && record.product_item.len == 1 && record.product_item[1] == stocked && stocked.loc == rack && stocked.amount == 5 && !customer.l_hand, "normal stock stores the exact five-plank stack")
	var/obj/item/blocked = new /obj/item/weapon/paper(customer)
	blocked.nodrop = TRUE
	customer.l_hand = blocked
	rack.attackby(blocked, customer)
	vending_check(blocked.loc == customer && customer.l_hand == blocked && rack.product_records.len == 1, "refused unequip leaves item and rack unchanged")
	customer.l_hand = null
	qdel(blocked)
	var/obj/item/second = new /obj/item/weapon/paper(customer)
	customer.l_hand = second
	rack.attackby(second, customer)
	vending_check(rack.product_records.len == 2 && second.loc == rack, "second rack item is stored")
	var/obj/structure/vending/vending_fixture/vendor = new(locate(4,2,1))
	// A market stall stocked the way a seller lists goods: one item and a stack.
	var/obj/structure/vending/sales/market_stall/stall = new(locate(5,3,1))
	var/obj/item/weapon/key = new /obj/item/weapon/hammer(locate(5,3,1))
	var/obj/item/stack/material/wood/planks = new(locate(5,3,1))
	planks.amount = 6
	planks.color = "#335599"
	sleep(10)
	vending_check(stall.invisibility == 0, "market stall becomes visible after its colours load")
	vending_check(stall.add_product(key, 4, null), "market stall lists a single item")
	vending_check(stall.add_product(planks, 2, null), "market stall lists a stack")
	vending_check(stall.product_records.len == 2 && key.loc == stall, "market stall holds both listings ([stall.product_records.len])")
	var/datum/data/vending_product/stack_row = stall.product_records[2]
	vending_check(stack_row.amount == 6 && stack_row.price == 2 && stack_row.is_stack, "stack listing keeps its count and price")
	// Pressing Buy before paying waits; the next deposit completes the sale.
	vending_check(!stall.complete_purchase(stack_row, null, 3), "an unpaid purchase waits for money")
	vending_check(stall.currently_vending == stack_row && stall.pending_amount == 3, "the waiting purchase is remembered")
	stall.moneyin = 6
	vending_check(stall.finish_pending_purchase(null), "a deposit completes the waiting purchase")
	sleep(10)
	var/sold = 0
	for (var/obj/item/stack/material/wood/W in locate(5,3,1))
		sold += W.amount
	vending_check(sold == 3 && stack_row.amount == 3 && stall.moneyin == 0 && !stall.currently_vending, "buyer receives 3 planks ([sold], [stack_row.amount] left, [stall.moneyin] in)")
	for (var/obj/item/stack/material/wood/W in locate(5,3,1))
		qdel(W)
	sleep(1)
	vending_check(rack.product_records.len == 2 && vendor.product_records.len == 1, "fixture inventories are built ([rack.product_records.len], [vendor.product_records.len])")
	var/obj/structure/vending/sales/market_stall/furniture_stall = new(locate(5,2,1))
	var/mob/living/human/furniture_vendor_fixture/seller = new(locate(5,1,1))
	furniture_stall.owner = "Fixture Furniture"
	map.custom_company_nr += furniture_stall.owner
	map.custom_company[furniture_stall.owner] = list(list(seller, 100, 0))
	map.custom_company_value[furniture_stall.owner] = 0
	var/datum/agent_character/answers = new
	agent_characters[seller] = answers
	var/obj/item/furniture_project/chair = new(seller)
	chair.design_finish = "Honey"
	chair.design_part_a = furniture_upholstery_record("cloth", "#335599")
	chair.cut = TRUE
	vending_stock_design(furniture_stall, seller, answers, chair, 4)
	var/obj/item/furniture_project/bed = new(seller)
	bed.design_shape = "Bed"
	bed.design_finish = "Dark"
	bed.design_part_a = furniture_upholstery_record("leather")
	bed.cut = TRUE
	vending_stock_design(furniture_stall, seller, answers, bed, 7)
	vending_check(furniture_stall.product_records.len == 2, "normal restocking lists a custom chair and bed separately")
	var/obj/item/furniture_project/matching_chair = new(seller)
	matching_chair.design_finish = chair.design_finish
	matching_chair.design_part_a = chair.design_part_a
	matching_chair.cut = TRUE
	vending_stock_design(furniture_stall, seller, answers, matching_chair, 100)
	var/datum/data/vending_product/chair_row = furniture_stall.product_records[1]
	var/datum/data/vending_product/bed_row = furniture_stall.product_records[2]
	vending_check(chair_row.amount == 2 && chair_row.price == 4 && bed_row.amount == 1 && bed_row.price == 7, "a matching design restocks at the existing price")
	vending_check(findtext(chair_row.product_name, "Honey") && findtext(chair_row.product_name, "Seat: cloth") && findtext(bed_row.product_name, "Dark") && findtext(bed_row.product_name, "Mattress: leather"), "buyers can distinguish the shape, finish and upholstery")
	var/obj/item/furniture_project/uncut = new(seller)
	uncut.design_finish = chair.design_finish
	uncut.design_part_a = chair.design_part_a
	vending_stock_design(furniture_stall, seller, answers, uncut, 2)
	vending_check(furniture_stall.product_records.len == 3 && chair_row.amount == 2, "uncut and ready-to-assemble projects cannot be substituted")
	var/obj/item/weapon/stool/wood/modular/stool_a = new(seller)
	stool_a.furniture_finish = "Dark"
	stool_a.furniture_upholstery_a = furniture_upholstery_record("cloth", "#335599")
	vending_stock_design(furniture_stall, seller, answers, stool_a, 8)
	var/obj/item/weapon/stool/wood/modular/stool_b = new(seller)
	stool_b.furniture_finish = "Dark"
	stool_b.furniture_upholstery_a = furniture_upholstery_record("cloth", "#553399")
	vending_stock_design(furniture_stall, seller, answers, stool_b, 9)
	vending_check(furniture_stall.product_records.len == 5, "two custom shades of the same finished stool have separate listings")
	var/obj/structure/vending/sales/market_stall/old_stall = new(locate(6,2,1))
	var/obj/item/furniture_project/old_project = new(old_stall)
	var/datum/data/vending_product/old_row = new(old_stall, old_project.type, old_project.name, _price = 3, M = old_project)
	old_stall.product_records.Add(old_row)
	vending_check(findtext(old_stall.sales_display_name(old_row), "design not listed") && old_row.amount == 1 && old_row.price == 3 && old_row.product_item[1] == old_project, "older stock is labeled without changing the item or price")
	// Takings are real coins in the company stall's locked till (shop_till.dm).
	var/obj/item/shop_till/till = furniture_stall.shop_till()
	var/till_code = till.drawer_lock.code
	var/obj/item/stack/money/silvercoin/takings = new(till)
	takings.amount = 9
	till.note("fixture sale")
	agent_characters -= seller
	qdel(answers)
	map.custom_company[furniture_stall.owner] = list()
	qdel(seller)
	qdel(customer)
	vending_check(map_storage.Save_World(), "production whole-world export succeeds")
	vending_check(map_storage.validate_world_save(), "production preflight accepts the save: [map_storage.last_error]")
	map_storage.ClearMap()
	vending_check(map_storage.Load_World(), "production whole-world import succeeds: [map_storage.last_error]")
	sleep(10)
	rack = locate(/obj/structure/vending/craftable) in locate(2,2,1)
	vendor = locate(/obj/structure/vending/vending_fixture) in locate(4,2,1)
	vending_check(rack && vendor, "vending machines are restored")
	vending_check(rack.product_records.len == 2, "rack keeps both product records")
	record = rack.product_records[1]
	var/datum/data/vending_product/second_row = rack.product_records[2]
	var/obj/item/stack/material/wood/restored = record.product_item[1]
	vending_check(restored && restored.loc == rack && restored.amount == 5 && record.vending_machine == rack, "rack preserves the real five-plank stack through load")
	vending_check(record.product_image, "rack record has a listing image after load")
	var/first_key = rack.vending_row_key(record)
	var/second_key = rack.vending_row_key(second_row)
	customer = new(locate(2,3,1))
	rack.ui_act("vend", list("value" = first_key), customer, null)
	sleep(10)
	vending_check(restored.loc == get_turf(rack) && restored.amount == 5 && rack.product_records.len == 1, "Take returns the same restored stack with five planks")
	rack.ui_act("vend", list("value" = first_key), customer, null)
	sleep(10)
	vending_check(rack.product_records.len == 1 && rack.find_vending_row(second_key) == second_row, "a stale choice cannot take the surviving row")
	var/obj/structure/vending/usa_apparel_coldwar/equipment = new(locate(3,2,1))
	sleep(8)
	var/datum/data/vending_product/standard
	var/datum/data/vending_product/variant
	for (var/datum/data/vending_product/row in equipment.product_records)
		if (row.product_path == /obj/item/clothing/under/us_uni)
			standard = row
		if (row.product_path == /obj/item/clothing/under/us_uni/us_lightuni)
			variant = row
	vending_check(standard && variant, "apparel rack builds both uniform rows")
	var/obj/item/clothing/under/us_uni/us_lightuni/returning = new(customer)
	customer.l_hand = returning
	equipment.attackby(returning, customer)
	vending_check(standard.amount == 20 && variant.amount == 11, "restocking increments the rolled-sleeve row, not the standard uniform")
	vending_check(vendor.product_records.len == 1, "vendor inventory is not built a second time on load ([vendor.product_records.len])")
	stall = locate(/obj/structure/vending/sales/market_stall) in locate(5,3,1)
	vending_check(stall && stall.product_records.len == 2, "market stall keeps its listings after load")
	stack_row = stall.product_records[2]
	var/datum/data/vending_product/item_row = stall.product_records[1]
	vending_check(stack_row.amount == 3 && stack_row.price == 2 && item_row.price == 4 && item_row.product_item.len == 1 && item_row.vending_machine == stall, "market stall listings keep stock, prices and the stocked item")
	var/obj/item/stack/material/wood/kept_planks = stack_row.product_item.len == 1 ? stack_row.product_item[1] : null
	vending_check(istype(kept_planks) && kept_planks.loc == stall && kept_planks.amount == 3 && kept_planks.color == "#335599", "the stall keeps the real dyed stack through load")
	vending_check(stall.invisibility == 0, "loaded market stall is visible")
	furniture_stall = locate(/obj/structure/vending/sales/market_stall) in locate(5,2,1)
	vending_check(furniture_stall && furniture_stall.product_records.len == 5, "custom furniture stock keeps its design rows after save/load")
	old_stall = locate(/obj/structure/vending/sales/market_stall) in locate(6,2,1)
	old_row = old_stall.product_records[1]
	vending_check(findtext(old_stall.sales_display_name(old_row), "design not listed") && old_row.price == 3 && old_row.amount == 1, "the older listing and price survive save/load")
	bed_row = furniture_stall.product_records[2]
	var/obj/item/furniture_project/restored_bed = bed_row.product_item[1]
	vending_check(restored_bed && restored_bed.design_shape == "Bed" && restored_bed.design_finish == "Dark" && restored_bed.cut, "the bed fixture is unchanged after load")
	customer.forceMove(locate(5,1,1))
	till = locate(/obj/item/shop_till) in furniture_stall
	vending_check(till && furniture_stall.shop_till() == till && shop_coins_worth(till) == 9 && till.log.len, "the till keeps its coins and book through load")
	vending_check(till.drawer_lock && till.drawer_lock.locked && till.drawer_lock.code == till_code, "the till is still locked to the same key after load")
	var/obj/item/stack/money/silvercoin/paid = new(furniture_stall.shop_tray())
	paid.amount = 7
	furniture_stall.ui_act("vend", list("value" = 2), customer, null)
	sleep(10)
	chair_row = furniture_stall.product_records[1]
	vending_check(restored_bed.loc == get_turf(furniture_stall) && bed_row.amount == 0 && chair_row.amount == 2 && furniture_stall.moneyin == 0 && shop_coins_worth(till) == 16, "a normal purchase delivers the listed bed and leaves both chairs for sale")
	text2file("PASS: vending product records survive save/load without duplicates", "vending_result.txt")
	del(world)


/proc/vending_stock_design(obj/structure/vending/sales/market_stall/stall, mob/living/human/seller, datum/agent_character/answers, obj/item/project, price)
	seller.l_hand = project
	answers.pending_choice = "[price]"
	answers.pending_choice_until = world.time + 100
	stall.attackby(project, seller)
	vending_check(project.loc == stall && !seller.l_hand, "the furniture project moves from the seller's hand into the stall")
