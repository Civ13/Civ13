// Native probe of code/modules/1713/statue_design.dm,
// included by tests/ecology_spawning/run_linux.py, never by the game DME.
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf/floor/grass
	area = /area/statue_probe
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return
/area/statue_probe
	climate = "temperate"
var/statue_failures = 0
var/statue_runtime_error = FALSE
/proc/statue_check(condition, label)
	if (!condition)
		statue_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	statue_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		var/material/marble = get_material_by_name("marble")
		var/material/bronze = get_material_by_name("bronze")
		statue_check(marble && bronze, "the materials exist")
		var/obj/structure/religious/statue/S = new(locate(5, 5, 1))
		S.statue_material = "marble"
		S.statue_pose = "seated"
		S.statue_layers = list("drape")
		S.update_icon()
		statue_check(S.icon == 'icons/obj/statue_poses.dmi' && S.icon_state == "pose_seated" && S.overlays.len == 1, "a seated statue draws the seated pose with its robe ([S.icon_state], [S.overlays.len] overlays)")
		statue_check(S.color == marble.icon_colour, "a posed statue keeps its material tint")
		S.statue_layers = list()
		S.update_icon()
		statue_check(!S.overlays.len, "no robe, no overlay")
		S.statue_pose = "standing"
		S.statue_layers = list("cl_toga", "obj_spear")
		S.update_icon()
		statue_check(S.icon == 'icons/obj/statue.dmi' && S.icon_state == "human_male_base" && S.overlays.len == 2, "a standing statue is the old figure with its clothing and objects")
		S.statue_pose = "flying"
		S.update_icon()
		statue_check(S.icon == 'icons/obj/statue.dmi' && S.icon_state == "human_male_base", "an unknown pose from a damaged save falls back to standing")
		for (var/pose in statue_pose_table())
			if (pose == "standing")
				continue
			statue_check(("pose_[pose]" in icon_states('icons/obj/statue_poses.dmi')) && ("pose_[pose]_drape" in icon_states('icons/obj/statue_poses.dmi')), "pose [pose] has its art")
		statue_check(statue_clean_inscription("  To the founders\nof the town  ") == "To the founders of the town", "an inscription is one trimmed line")
		statue_check(isnull(statue_clean_inscription("   ")) && isnull(statue_clean_inscription(null)), "a blank inscription is none")
		statue_check(length(statue_clean_inscription(num2text(1, 1) + jointext(new /list(200), "x"))) <= 80, "an inscription is at most 80 letters")
		statue_check(!findtext(statue_clean_inscription("<b>bold</b>"), "<b>"), "markup is escaped")
		var/obj/item/statue_figurine/F = new(locate(6, 5, 1))
		F.figurine_design(null, "bronze")
		statue_check(F.name == "bronze figurine" && F.figurine_material == "bronze" && F.color == bronze.icon_colour && F.icon_state == "figurine_standing", "a figurine takes its material")
		F.figurine_pose = "riding"
		F.update_icon()
		statue_check(F.icon_state == "figurine_riding", "a figurine shows its pose")
		F.figurine_design(null, "nonsense")
		statue_check(F.figurine_material == "bronze", "an unknown material is ignored")
		statue_check(mood_is_art(F), "a figurine set down is art")
		var/obj/structure/closet/C = new(locate(7, 5, 1))
		F.loc = C
		statue_check(!mood_is_art(F), "a figurine packed away is not")
		statue_check(mood_is_art(S), "a statue is art")
	catch(var/exception/e)
		statue_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = statue_failures, "runtime_error" = statue_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
