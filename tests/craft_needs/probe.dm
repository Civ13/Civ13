// Pinned BYOND probe for the gong requirement shown in Crafting.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/gong_probe/New()
	return
var/gong_failures = 0
var/gong_runtime_error = FALSE
/proc/gong_check(condition, label)
	if (!condition)
		gong_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	gong_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/gong_probe
		Master.start_timer_loop()
		gong_checks()
	catch(var/exception/e)
		gong_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = gong_failures, "runtime_error" = gong_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)


/proc/gong_checks()
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/H = new(T)
	var/obj/item/stack/material/woodplank/planks = new(H)
	planks.amount = 5
	H.l_hand = planks
	var/obj/item/stack/material/bronze/bronze = new(T)
	bronze.amount = 6
	var/datum/stack_recipe/R = new("gong", /obj/structure/gong, 5)
	var/list/need_lines = craft_need_lines(H, R, 1, planks)
	gong_check(need_lines.len == 1 && !need_lines[1]["met"] && findtext(need_lines[1]["label"], "5 bronze ingots"), "Crafting names the five-ingot requirement and does not count a loose pile")
	bronze.forceMove(H)
	H.r_hand = bronze
	bronze.amount = 4
	gong_check(craft_needs_refusal(H, R, 1, planks) && bronze.amount == 4, "a held stack of four is insufficient and not charged")
	bronze.amount = 6
	gong_check(!craft_needs_refusal(H, R, 1, planks), "a large enough held bronze stack meets the requirement")
	craft_needs_pay(H, R, 1, planks)
	gong_check(bronze.amount == 1 && planks.amount == 5, "the normal secondary payment uses exactly five ingots")
	var/datum/stack_recipe/mallet = new("gong mallet", /obj/item/weapon/gongmallet, 3)
	gong_check(!craft_need_lines(H, mallet, 1, planks), "the gong mallet still has no bronze requirement")
