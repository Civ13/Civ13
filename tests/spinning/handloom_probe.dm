// Weave through the normal hand-loom item interaction and work timer.
/world
	hub = ""
	visibility = 0
	maxx = 15
	maxy = 13
	maxz = 1
	fps = 20
	turf = /turf/floor/plating
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/handloom_probe/New()
	map = src

var/handloom_probe_failures = 0
var/handloom_probe_runtime_error = FALSE

/world/Error(exception/e)
	handloom_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/handloom_probe_check(condition, label)
	if (!condition)
		handloom_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/proc/handloom_probe_weave(turf/site, material_type, stock, product_type, total, expected_stacks, label)
	var/turf/feet = get_step(site, SOUTH)
	var/mob/living/human/weaver = new(feet)
	weaver.canmove = TRUE
	weaver.stat = CONSCIOUS
	weaver.hand = 0
	var/obj/item/stack/material_used = new material_type(null, stock)
	handloom_probe_check(weaver.put_in_r_hand(material_used), "[label] begins with the stock held")
	var/obj/structure/loom/loom = new(site)
	loom.attackby(material_used, weaver)
	handloom_probe_check(QDELETED(material_used) && !loom.current_work, "[label] finishes and consumes its input")

	var/cloth_amount = 0
	var/stack_count = 0
	var/within_capacity = TRUE
	var/obj/item/stack/held = weaver.get_active_hand()
	handloom_probe_check(istype(held, product_type), "[label] gives the weaver the first stack")
	for (var/obj/item/stack/stack in weaver.contents + feet.contents)
		if (stack.type != product_type)
			continue
		cloth_amount += stack.amount
		stack_count++
		within_capacity = within_capacity && stack.amount > 0 && stack.amount <= stack.max_amount
	handloom_probe_check(cloth_amount == total, "[label] leaves all [total] cloth accessible (found [cloth_amount])")
	handloom_probe_check(stack_count == expected_stacks && within_capacity, "[label] uses [expected_stacks] legal cloth stacks (found [stack_count])")

/proc/handloom_probe_changed_stock(turf/site)
	var/turf/feet = get_step(site, SOUTH)
	var/mob/living/human/weaver = new(feet)
	weaver.canmove = TRUE
	weaver.stat = CONSCIOUS
	weaver.hand = 0
	var/obj/item/stack/yarn/cotton/stock = new(null, 6)
	handloom_probe_check(weaver.put_in_r_hand(stock), "changing stock begins with yarn held")
	var/obj/structure/loom/L = new(site)
	var/list/receipt = list("changed" = FALSE)
	spawn(1)
		if (L.current_material == stock)
			receipt["changed"] = stock.use(2)
	L.attackby(stock, weaver)
	var/produced = locate(/obj/item/stack/material/cloth) in (weaver.contents + feet.contents)
	handloom_probe_check(receipt["changed"], "the yarn quantity changed during the weave")
	handloom_probe_check(!QDELETED(stock) && stock.amount == 4 && stock.loc == weaver && !produced, "changing stock cancels the weave without consuming yarn or making cloth")
	handloom_probe_check(!L.current_work && !L.current_material && !L.current_user && L.icon_state == "loom", "the canceled loom is idle and ready to use again")

/proc/handloom_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	new /obj/map_metadata/handloom_probe

	handloom_probe_weave(locate(4, 4, 1), /obj/item/stack/yarn/cotton, 26, /obj/item/stack/material/cloth, 52, 2, "cotton yarn above one stack")
	handloom_probe_weave(locate(8, 4, 1), /obj/item/stack/yarn/wool, 50, /obj/item/stack/material/woolcloth, 100, 2, "full stack of wool yarn")
	handloom_probe_weave(locate(4, 9, 1), /obj/item/stack/yarn/linen, 25, /obj/item/stack/material/cloth, 50, 1, "linen yarn at the stack limit")
	handloom_probe_weave(locate(8, 9, 1), /obj/item/stack/material/cotton, 12, /obj/item/stack/material/cloth, 12, 1, "raw cotton")
	handloom_probe_changed_stock(locate(12, 9, 1))

/world/New()
	OpenPort("none")
	handloom_probe_check(!world.port, "fixture has no listening port")
	try
		handloom_probe_run()
	catch (var/exception/e)
		handloom_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = handloom_probe_failures, "runtime_error" = handloom_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
