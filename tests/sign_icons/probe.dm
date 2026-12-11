// Headless signpost removal and refastening through the normal hammer action.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/mob/living/human/sign_probe/New()
	return

/obj/structure/sign/exit/east_probe
	dir = EAST

/datum/agent_character/sign_probe
	var/switch_hands_at_prompt = FALSE

/datum/agent_character/sign_probe/note_prompt(message, title, list/choices, kind, taken)
	. = ..()
	if (switch_hands_at_prompt)
		body.hand = 1

var/sign_probe_checks = 0
var/sign_probe_failures = 0
var/sign_probe_runtime_error = FALSE

/proc/sign_check(condition, label)
	sign_probe_checks++
	if (!condition)
		sign_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	sign_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/sign_refasten_check(path, description, expected_overlays, turf/site, mob/living/human/builder, obj/item/weapon/hammer/tool, datum/agent_character/prompt)
	builder.forceMove(site)
	var/obj/structure/sign/original = new path(site)
	original.desc = description
	sleep(2)
	sign_check(original.overlays.len == expected_overlays, "the original [original.name] shows [expected_overlays] overlays")
	tool.resolve_attackby(original, builder)
	var/obj/item/sign/loose = locate() in site
	sign_check(QDELETED(original) && loose && loose.desc == description, "the hammer takes the sign down and retains its directions")
	if (!loose)
		return
	prompt.pending_choice = "North"
	prompt.pending_choice_until = world.time + 100
	tool.resolve_attackby(loose, builder)
	var/obj/structure/sign/remounted = locate() in site
	sign_check(QDELETED(loose) && remounted && remounted.desc == description && remounted.pixel_y == 32, "the hammer refastens the same notice on the selected side")
	sign_check(remounted && remounted.overlays.len == expected_overlays, "the refastened [description] immediately shows [expected_overlays] overlays (found [remounted ? remounted.overlays.len : 0])")
	sleep(2)
	sign_check(remounted && remounted.overlays.len == expected_overlays, "the next appearance refresh keeps [expected_overlays] overlays (found [remounted ? remounted.overlays.len : 0])")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		var/turf/site = locate(3, 3, 1)
		var/mob/living/human/sign_probe/builder = new(site)
		var/obj/item/weapon/hammer/tool = new(builder)
		builder.hand = 0
		builder.r_hand = tool
		var/datum/agent_character/sign_probe/prompt = new
		prompt.body = builder
		agent_characters[builder] = prompt
		sign_refasten_check(/obj/structure/sign/signpost/everywhere, "A signpost pointing to the nearby towns.", 4, site, builder, tool, prompt)
		sign_refasten_check(/obj/structure/sign/signpost, "<b>East:</b> Market", 1, locate(6, 6, 1), builder, tool, prompt)
		var/turf/exit_site = locate(5, 5, 1)
		builder.forceMove(exit_site)
		var/obj/structure/sign/exit/east_probe/exit = new(exit_site)
		tool.resolve_attackby(exit, builder)
		var/obj/item/sign/loose_exit = locate() in exit_site
		sign_check(loose_exit && loose_exit.dir == EAST, "the loose exit sign retains its east arrow")
		if (loose_exit)
			loose_exit.Move(get_step(exit_site, SOUTH), SOUTH)
			prompt.pending_choice = "North"
			prompt.pending_choice_until = world.time + 100
			tool.resolve_attackby(loose_exit, builder)
			var/obj/structure/sign/mounted_exit = locate() in exit_site
			sign_check(mounted_exit && mounted_exit.dir == EAST && mounted_exit.pixel_y == 32 && mounted_exit.desc == "Exit to the right.", "the moved exit sign still points east when mounted on the north wall")
		var/turf/last_site = locate(3, 6, 1)
		builder.forceMove(last_site)
		var/obj/item/sign/loose = new(last_site)
		loose.sign_state = "bank"
		prompt.switch_hands_at_prompt = TRUE
		tool.resolve_attackby(loose, builder)
		sign_check(builder.get_active_hand() != tool, "the active hand changes while the direction prompt is open")
		sign_check(!QDELETED(loose) && loose.loc == last_site && !(locate(/obj/structure/sign) in last_site), "switching hands leaves the loose sign unmounted")
		if (!QDELETED(loose))
			prompt.switch_hands_at_prompt = FALSE
			prompt.pending_choice = "East"
			prompt.pending_choice_until = world.time + 100
			builder.hand = 0
			tool.resolve_attackby(loose, builder)
			var/obj/structure/sign/retried = locate() in last_site
			sign_check(QDELETED(loose) && retried && retried.pixel_x == 32 && retried.icon_state == "bank", "choosing East with the hammer active mounts the same sign")
		var/turf/pole_site = locate(6, 3, 1)
		sign_refasten_check(/obj/structure/sign/mcd/pole, "Restaurant sign", 1, pole_site, builder, tool, prompt)
		var/obj/structure/sign/pole = locate() in pole_site
		var/image/logo = pole?.overlays.len ? pole.overlays[1] : null
		sign_check(logo && logo.icon_state == "mcd" && logo.pixel_y == 32, "refastening keeps the restaurant logo one tile above the pole")
		var/turf/flag_site = locate(2, 2, 1)
		builder.forceMove(flag_site)
		var/obj/structure/sign/flag/custom/flag = new(flag_site)
		var/code = "C13FLAG/1/f_blue/-/-/f1_red/-/-/-/-/e_star1"
		sign_check(flag.apply_design(flagmaker_parse(code)), "custom flag starts with a valid two-layer design")
		tool.resolve_attackby(flag, builder)
		var/obj/item/sign/loose_flag = locate() in flag_site
		sign_check(loose_flag && loose_flag.overlays.len == 2, "loose custom flag keeps both design layers")
		if (loose_flag)
			prompt.pending_choice = "East"
			prompt.pending_choice_until = world.time + 100
			tool.resolve_attackby(loose_flag, builder)
			var/obj/structure/sign/flag/custom/raised = locate() in flag_site
			sign_check(raised && raised.design_code == code && raised.overlays.len == 2 && raised.pixel_x == 32, "refastened flag retains its code and design on the chosen wall")
		agent_characters -= builder
	catch(var/exception/e)
		sign_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = sign_probe_checks, "failures" = sign_probe_failures, "runtime_error" = sign_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
