// Native probe for the lobby role picker's side pane: the role preview built by
// code/game/jobs/job_preview.dm and the pane data the picker sends for it.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/tgui/role_picker_probe.dm
// No client is attached, so the window itself is not opened here. The pictures
// and gear it writes (role_preview.json) feed the browser preview of the window.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
var/role_failures = 0
var/role_runtime_error = FALSE
/proc/role_check(condition, label)
	if (!condition)
		role_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	role_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		role_checks()
	catch(var/exception/e)
		role_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = role_failures, "runtime_error" = role_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// A role whose kit cannot be put on.
/datum/job/role_probe_broken
	title = "Broken"
/datum/job/role_probe_broken/equip(mob/living/human/H)
	CRASH("this kit cannot be put on")
// A squad leader role that claims its seat like the campaign roles do.
/datum/job/role_probe_leader
	title = "Leader"
	squad = 2
	is_squad_leader = TRUE
/datum/job/role_probe_leader/equip(mob/living/human/H)
	map.faction1_squad_leaders[squad] = H
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/jackboots/soviet(H), slot_shoes)
	return TRUE

// The body the next preview is built on, flattened by the game before it is deleted.
var/icon/role_probe_flat_front
var/role_probe_keep_flat = FALSE
var/role_probe_mismatch = 0
/mob/living/human/dummy/job_preview/Destroy()
	if (role_probe_keep_flat)
		role_probe_keep_flat = FALSE
		role_probe_flat_front = getFlatIcon(src, SOUTH, always_use_defdir = TRUE)
	return ..()

// Draws the stack the way the window does: each sprite tinted, shifted and laid over the last.
/proc/role_stack_matches(list/stack, icon/expected)
	var/icon/drawn = icon('icons/32x32.dmi', "nothing")
	for (var/list/sprite in stack)
		var/icon/layer = icon(sprite[1], sprite[2], sprite[3], 1)
		if (sprite[4])
			layer.Blend(sprite[4], ICON_MULTIPLY)
		drawn.Blend(layer, ICON_OVERLAY, sprite[5] + 1, sprite[6] + 1)
	role_probe_mismatch = 0
	for (var/x in 1 to 32)
		for (var/y in 1 to 32)
			if (drawn.GetPixel(x, y) != expected.GetPixel(x, y))
				role_probe_mismatch++
	fcopy(drawn, "role_front.png")
	fcopy(expected, "role_front_flat.png")
	return isicon(expected) && role_probe_mismatch == 0

// The bare body's sprites are built at run time, so they are told apart by their contents.
/proc/role_body_key(list/preview)
	var/list/parts = list()
	for (var/list/sprite in preview["views"][1]["sprites"])
		if (!length("[sprite[1]]"))
			parts += md5(sprite[1])
	return jointext(parts, "|")

/proc/role_group(list/preview, title)
	for (var/list/group in preview["groups"])
		if (group["title"] == title)
			return group["items"]
	return null

/proc/role_checks()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	makeDatumRefLists()
	map = new /obj/map_metadata(locate(1, 1, 1))
	var/humans_before = length(human_mob_list)
	var/mobs_before = length(mob_list)

	var/datum/job/russian/ra/sergeant/sergeant = new
	var/datum/preferences/prefs_probe_look = new(null)
	prefs_probe_look.be_random_body = FALSE
	role_probe_keep_flat = TRUE
	var/started = world.timeofday
	var/list/preview = sergeant.loadout_preview_for(null)
	world.log << "first preview took [world.timeofday - started] ds"
	role_check(islist(preview) && length(preview["views"]) == 2 && preview["views"][1]["label"] == "Front" && preview["views"][2]["label"] == "Back", "a role's preview draws the character from the front and the back")
	var/pictures = TRUE
	var/tunic_drawn = FALSE
	for (var/list/view in preview["views"])
		var/list/stack = view["sprites"]
		if (length(stack) < 8)
			pictures = FALSE
		for (var/list/sprite in stack)
			if (!(sprite[2] in icon_states(sprite[1])) || sprite[3] != (view["label"] == "Front" ? SOUTH : NORTH))
				pictures = FALSE
				world.log << "figure sprite that does not exist: [sprite[1]] [sprite[2]]"
			if (findtext("[sprite[1]]", "uniform"))
				tunic_drawn = TRUE
		world.log << "[view["label"]]: [length(stack)] sprites"
	role_check(pictures, "each side is a stack of sprites that exist, facing that way")
	role_check(tunic_drawn, "the worn uniform is among the figure's sprites")
	// The stack must give the picture the game's own flattening gives.
	role_check(role_stack_matches(preview["views"][1]["sprites"], role_probe_flat_front), "the stacked front matches the flattened body ([role_probe_mismatch] pixels differ)")
	var/list/worn = role_group(preview, "Worn")
	var/list/held = role_group(preview, "Carried")
	var/list/worn_names = list()
	for (var/list/row in worn)
		worn_names += row["name"]
	world.log << "worn: [jointext(worn_names, ", ")]"
	role_check(length(worn) >= 5 && length(held) >= 3, "worn and carried gear are listed ([length(worn)] worn, [length(held)] carried)")
	var/uniform_listed = FALSE
	var/drawable = TRUE
	for (var/list/group in preview["groups"])
		for (var/list/row in group["items"])
			var/list/source = row["icon"]
			if (!(source[2] in icon_states(source[1])))
				drawable = FALSE
				world.log << "gear without a sprite: [row["name"]]"
	var/obj/item/clothing/under/rus_vsr93/tunic = /obj/item/clothing/under/rus_vsr93
	for (var/list/row in worn)
		if (row["name"] == initial(tunic.name))
			uniform_listed = TRUE
	role_check(uniform_listed, "the uniform from the role's loadout is listed as worn")
	role_check(drawable, "every listed thing has a sprite that exists")
	var/in_belt = FALSE
	for (var/list/group in preview["groups"])
		if (findtext(group["title"], "In the ", 1, 8) && length(group["items"]))
			in_belt = TRUE
	role_check(in_belt, "what is packed inside a pouch or pack is listed under it")
	role_check(length(preview["notes"]) == 1 && findtext(preview["notes"][1], "Russian Army Sergeant") && !findtext(preview["notes"][1], "<"), "the role's briefing is shown as plain text")
	role_check(("Rifle: good" in preview["chips"]) && ("Pistol: good" in preview["chips"]) && !("Strength: good" in preview["chips"]), "only stats that are not ordinary are shown ([jointext(preview["chips"], "; ")])")
	role_check(length(human_mob_list) == humans_before && length(mob_list) == mobs_before, "the preview body is gone when the preview is built")
	role_check(sergeant.loadout_preview_for(null) == preview, "a second look at the same role reuses the preview")
	var/datum/job/russian/ra/medic/medic = new
	started = world.timeofday
	for (var/tone in 1 to 5)
		prefs_probe_look.s_tone = -tone
		medic.loadout_preview_for(prefs_probe_look)
	world.log << "five more previews took [world.timeofday - started] ds"

	// The player's own look is drawn, and each look is kept apart.
	var/datum/preferences/prefs = new(null)
	prefs.be_random_body = FALSE
	prefs.gender = FEMALE
	prefs.s_tone = -120
	var/list/own = sergeant.loadout_preview_for(prefs)
	role_check(islist(own) && own != preview && role_body_key(own) != role_body_key(preview), "a player's own look gives its own picture")
	prefs.be_random_body = TRUE
	role_check(sergeant.loadout_preview_for(prefs) == preview, "a random body uses the plain picture")
	prefs.be_random_body = FALSE
	for (var/tone in 1 to 12)
		prefs.s_tone = -tone * 10
		sergeant.loadout_preview_for(prefs)
	role_check(length(sergeant.loadout_previews) <= 8, "a role keeps a bounded number of looks ([length(sergeant.loadout_previews)])")

	// Roles that cannot or must not be tried on.
	var/datum/job/role_probe_broken/broken = new
	role_check(isnull(broken.loadout_preview_for(null)) && islist(broken.loadout_previews["any"]) && isnull(broken.loadout_preview_for(null)), "a role whose kit fails has no preview and is tried once")
	role_check(length(human_mob_list) == humans_before, "a failed preview leaves no body behind")
	var/datum/job/civilian/football_red/footballer = new
	role_check(isnull(footballer.loadout_preview_for(null)) && isnull(footballer.loadout_previews), "a role marked as changing the round is never tried on")
	var/datum/job/role_probe_leader/leader = new
	var/mob/living/human/dummy/real_leader = new(locate(2, 2, 1))
	map.faction1_squad_leaders[2] = real_leader
	role_check(islist(leader.loadout_preview_for(null)) && map.faction1_squad_leaders[2] == real_leader, "previewing a squad leader role leaves the seat with its holder")

	// The pane data the picker sends.
	var/list/jobs = list("[sergeant.title]" = sergeant, "[broken.title]" = broken)
	var/datum/picker_details/job_loadout/kit = new(jobs)
	var/list/options = list(picker_option(sergeant.title, "", details = list("Russian")), picker_option(broken.title, ""))
	var/datum/nano_module/prompt/picker/plain = new(real_leader, "Pick", "Join round", options)
	role_check(isnull(plain.prompt_data()["detail"]) && !plain.show_detail(1), "a picker without a side pane sends none")
	qdel(plain)
	var/datum/nano_module/prompt/picker/picker = new(real_leader, "Pick", "Join round", options, null, kit)
	var/list/data = picker.prompt_data()
	var/list/detail = data["detail"]
	role_check(islist(detail) && detail["id"] == 1 && length(detail["views"]) == 2 && length(detail["views"][1]["layers"]) >= 8 && detail["views"][1]["layers"][1]["image"] == "" && detail["confirm"] == "Join as Russian Army Sergeant", "the pane starts on the first role with its pictures and its button")
	role_check(length(detail["groups"]) >= 2 && detail["groups"][1]["title"] == "Worn" && detail["groups"][1]["items"][1]["image"] == "", "gear rows are sent without pictures when there is no client")
	role_check(!picker.show_detail(0) && !picker.show_detail(3) && !picker.show_detail(1.5) && !picker.show_detail("2") && picker.show_detail(2), "only a row of this picker can be shown")
	detail = picker.prompt_data()["detail"]
	role_check(detail["id"] == 2 && !length(detail["views"]) && detail["confirm"] == "Join as Broken", "a role without a preview still shows its button")
	// The sprites of the figure and its gear, for the browser preview of the window.
	var/list/export = list("groups" = list(), "views" = list(), "notes" = preview["notes"], "chips" = preview["chips"])
	for (var/list/group in preview["groups"])
		var/list/rows = list()
		for (var/list/row in group["items"])
			var/list/source = row["icon"]
			rows += list(list("name" = row["name"], "count" = row["count"], "tint" = source[3], "png" = agent_icon_base64(icon(source[1], source[2], SOUTH, 1))))
		export["groups"] += list(list("title" = group["title"], "items" = rows))
	for (var/list/view in own["views"])
		var/list/stack = list()
		for (var/list/sprite in view["sprites"])
			stack += list(list("png" = agent_icon_base64(icon(sprite[1], sprite[2], sprite[3], 1)), "tint" = sprite[4], "x" = sprite[5], "y" = sprite[6]))
		export["views"] += list(list("label" = view["label"], "layers" = stack))
	text2file(json_encode(export), "role_preview.json")
	qdel(picker)
