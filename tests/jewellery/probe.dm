// Native probe of code/modules/1713/jewellery.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/jewellery_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/area/jewellery_probe
	climate = "temperate"
var/jewellery_failures = 0
var/jewellery_runtime_error = FALSE
/proc/jewellery_check(condition, label)
	if (!condition)
		jewellery_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	jewellery_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	try
		for (var/metal in jewellery_metals())
			jewellery_check(!isnull(jewellery_metal_colour(metal)), "[metal] has a colour")
		var/obj/item/clothing/accessory/jewellery/R = new(locate(2, 2, 1), "gold")
		jewellery_check(R.metal == "gold" && R.name == "gold ring" && lowertext(R.color) == lowertext(jewellery_metal_colour("gold")), "a gold ring takes its metal ([R.name], [R.color], [jewellery_metal_colour("gold")])")
		jewellery_check(R.value == 9, "precious metal is worth more ([R.value])")
		var/obj/item/clothing/accessory/jewellery/brooch/B = new(locate(2, 2, 1), "nonsense")
		jewellery_check(B.metal == "copper" && B.name == "copper brooch" && B.value == 4, "an unknown metal is copper")
		jewellery_check(!R.overlays.len, "a plain ring has no setting")
		R.set_gem_colour = "#c02040"
		R.engraving = jewellery_clean_engraving("  For ever\nyours ")
		R.update_icon()
		jewellery_check(R.engraving == "For ever yours", "an engraving is one trimmed line ([R.engraving])")
		jewellery_check(R.overlays.len == 2, "a set and engraved ring shows both")
		jewellery_check(isnull(jewellery_clean_engraving("   ")), "a blank engraving is none")
		jewellery_check(length(jewellery_clean_engraving(jointext(new /list(200), "x"))) <= 60, "an engraving is at most 60 letters")
		var/image/worn = R.get_mob_overlay()
		jewellery_check(worn && !worn.icon_state, "a ring does not show when worn")
		var/obj/item/clothing/accessory/jewellery/pendant/P = new(locate(2, 2, 1), "silver")
		P.set_gem_colour = "#3050c0"
		P.update_icon()
		var/image/pw = P.get_mob_overlay()
		jewellery_check(pw.icon_state == "pendant" && lowertext(pw.color) == lowertext(jewellery_metal_colour("silver")) && pw.overlays.len == 1, "a worn pendant shows its metal and stone ([pw.icon_state], [pw.color], [pw.overlays.len])")
		var/obj/item/clothing/head/circlet/C = new(locate(2, 2, 1), "bronze")
		jewellery_check(C.name == "bronze circlet" && lowertext(C.color) == lowertext(jewellery_metal_colour("bronze")) && C.value == 5, "a circlet takes its metal")
		var/image/standing = image('icons/mob/jewellery.dmi', "circlet")
		C.set_gem_colour = "#20a060"
		C.worn_layers(standing)
		jewellery_check(standing.color == C.color && standing.overlays.len == 1, "a worn circlet shows its metal and stone")
		C.metal = "lead"
		C.update_icon()
		jewellery_check(C.metal == "copper", "a damaged save falls back to copper")
	catch(var/exception/e)
		jewellery_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = jewellery_failures, "runtime_error" = jewellery_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
