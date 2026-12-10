// Native probe for portable flashlight range and off-state behavior (#6756, #7965).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/dynamo_flashlight/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/df_probe/New()
	return

var/df_failures = 0
var/df_runtime_error = FALSE
/proc/df_check(condition, label)
	if (!condition)
		df_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	df_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new /decl/observ/name_set
		GLOB.stat_set_event = new /decl/observ/stat_set
		makeDatumRefLists()
		movementMachine = new
		map = new /obj/map_metadata/df_probe
		df_checks()
		df_darknight_checks()
		df_military_lens_checks()
		df_charge_examine_checks()
		df_contained_off_checks()
	catch(var/exception/e)
		df_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = df_failures, "runtime_error" = df_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/df_checks()
	var/mob/living/human/user = new(locate(5, 5, 1))
	var/obj/item/flashlight/japflashlight/F = new(locate(6, 5, 1))
	F.on = FALSE
	F.update_icon()
	F.secondary_attack_self(user)
	df_check(F.intensity == 1 && !F.light_range && !F.light, "changing intensity while off emits no light ([F.light_range])")
	F.update_light()
	df_check(!F.light, "an unlit flashlight stays dark after a later light update")
	F.on = TRUE
	F.update_icon()
	df_check(F.light_range == 3 && F.light && F.light.light_range == 3, "switching on uses the chosen low intensity ([F.light_range])")
	// Settle the queued creation as the lighting process would, then cycle.
	F.light.needs_update = FALSE
	lighting_update_lights -= F.light
	F.secondary_attack_self(user)
	df_check(F.light_range == 2 && F.light && F.light.needs_update, "changing intensity while lit queues the light at once")
	F.light.check()
	df_check(F.light.light_range == 2, "the queued light takes the new range ([F.light.light_range])")
	F.light.needs_update = FALSE
	lighting_update_lights -= F.light
	F.secondary_attack_self(user)
	df_check(F.light_range == 5 && F.light.needs_update, "cycling back to normal queues full range")

/proc/df_darknight_checks()
	var/mob/living/human/user = new(locate(5, 5, 1))
	var/obj/item/flashlight/modern/darknight/red_light = new(user)
	df_check(!red_light.on && !red_light.light_range && !red_light.light, "the issued Lights Out flashlight starts dark")
	for (var/attempt = 1 to 2)
		var/turned_on = red_light.attack_self(user)
		df_check(turned_on && red_light.on && red_light.light_range == 2.5 && red_light.light?.light_range == 2.5, "activation [attempt] lights the Lights Out flashlight at range 2.5 ([red_light.light_range])")
		df_check(red_light.light?.light_color == "#ad2005" && red_light.icon_state == "militarylight_on_red", "activation [attempt] keeps the red beam and lit sprite")
		var/turned_off = red_light.attack_self(user)
		df_check(turned_off && !red_light.on && !red_light.light_range && !red_light.light, "deactivation [attempt] removes the red light")
	var/obj/item/flashlight/modern/ordinary_light = new(user)
	var/ordinary_turned_on = ordinary_light.attack_self(user)
	df_check(ordinary_turned_on && ordinary_light.light_range == 5 && ordinary_light.light?.light_range == 5, "the ordinary modern flashlight still lights at range 5")

/proc/df_charge_examine_checks()
	var/mob/living/human/user = new(locate(8, 8, 1))
	var/obj/item/flashlight/japflashlight/F = new(locate(8, 9, 1))
	var/datum/agent_character/capture = new
	capture.body = user
	agent_characters[user] = capture
	F.fuel = 120
	F.examine(user)
	var/charge_line = FALSE
	for (var/list/message in capture.messages)
		if (findtext(message["text"], "20% charge"))
			charge_line = TRUE
	df_check(charge_line, "examining a dynamo flashlight with 120 of 600 charge reports 20%")
	F.fuel = 0
	capture.messages.Cut()
	F.examine(user)
	var/empty_line = FALSE
	for (var/list/message in capture.messages)
		if (findtext(message["text"], "0% charge") && findtext(message["text"], "winding"))
			empty_line = TRUE
	df_check(empty_line, "examining an empty dynamo flashlight reports zero charge and how to recharge")
	agent_characters -= user

/proc/df_contained_off_checks()
	var/turf/site = locate(4, 5, 1)
	var/mob/living/human/user = new(site)
	var/obj/structure/closet/cabinet = new(site)
	for (var/light_type in list(/obj/item/flashlight, /obj/item/flashlight/lantern/copper))
		var/obj/item/flashlight/L = new light_type(user)
		L.fuel = 120
		df_check(L.attack_self(user) && L.on && L.light_range > 0, "[L.type]: switches on while the holder stands outside")
		user.forceMove(cabinet)
		df_check(user.loc == cabinet, "[L.type]: the holder is inside the cabinet")
		df_check(L.attack_self(user) && !L.on && !L.light_range, "[L.type]: switches off while the holder is inside")
		// Independently test the lighting restriction even if the first check failed.
		L.on = FALSE
		L.update_icon()
		df_check(!L.attack_self(user) && !L.on && !L.light_range, "[L.type]: still cannot be switched on from inside")
		user.forceMove(site)
		df_check(L.attack_self(user) && L.on && L.light_range > 0, "[L.type]: can be switched on again when outside")
		qdel(L)


/proc/df_military_lens_checks()
	var/mob/living/human/user = new(locate(5, 5, 1))
	for (var/light_type in list(/obj/item/flashlight/militarylight, /obj/item/flashlight/militarylight/alt))
		var/obj/item/flashlight/militarylight/F = new light_type(user)
		df_check(F.attack_self(user) && F.light?.light_range == 5, "[light_type] illuminates at full range with its clear lens")
		F.secondary_attack_self(user)
		F.light?.check()
		df_check(F.lens == 1 && F.light?.light_color == "#ad2005" && F.light?.light_range == 1.5, "[light_type] red lens emits at range 1.5 (actual [F.light?.light_range])")
		F.secondary_attack_self(user)
		F.light?.check()
		df_check(F.lens == 2 && F.light?.light_color == "#17ad2a" && F.light?.light_range == 1.5, "[light_type] green lens emits at range 1.5 (actual [F.light?.light_range])")
		df_check(F.attack_self(user) && !F.light && !F.light_range, "[light_type] switches off with a colored lens installed")
		F.secondary_attack_self(user)
		F.secondary_attack_self(user)
		F.update_light()
		df_check(F.lens == 1 && !F.light && !F.light_range, "[light_type] stays dark while cycling its lens")
		df_check(F.attack_self(user) && F.light?.light_range == 1.5, "[light_type] uses its selected red range after switching on")
		F.secondary_attack_self(user)
		F.secondary_attack_self(user)
		F.light?.check()
		df_check(F.lens == 3 && F.light?.light_range == 5, "[light_type] returns to full range when the colored lens is removed")
