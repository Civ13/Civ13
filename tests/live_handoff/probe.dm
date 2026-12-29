// Two-world handover probe. Test-only: run.py appends it to a temporary copy of civ13.dme with
// one real map selected and runs an old world and its standby in one folder, driving both over
// the lifecycle Topic as the host does. The probe only fills the old world, and writes down what
// stands in a world once it has loaded, so that two loads of one save can be compared.
var/global/datum/live_handoff_probe/live_handoff_probe = new

/datum/live_handoff_probe
	should_save = FALSE
	var/role
	var/unwritten = FALSE // a loaded world that survey() has not written down yet

/datum/live_handoff_probe/New()
	role = world.params["probe"]
	rand_seed(text2num(world.params["seed"]) || 1) // the compared loads each pick differently
	spawn(10)
		drive()

/datum/live_handoff_probe/proc/report(name, value)
	fdel("[role]-[name].json")
	text2file(json_encode(value), "[role]-[name].json")

/datum/live_handoff_probe/proc/drive()
	while(!ticker || !processScheduler || !processes || !config || ticker.current_state < GAME_STATE_PREGAME)
		sleep(5)
	config.webhook_can_fire = FALSE
	world.visibility = 0
	if(persistence_restart.standby)
		unwritten = TRUE
		while(persistence_restart.startup_hold)
			sleep(1)
		survey()
		unwritten = FALSE
		return
	ticker.admin_started = TRUE
	ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
	while(ticker.current_state != GAME_STATE_PLAYING)
		sleep(5)
	sleep(100)
	report("filled", fill(text2num(world.params["things"]) || 2000))

// People in a loaded world stand still until it is written down: a breath more or less is no fault.
/mob/living/human/Life()
	if(live_handoff_probe.unwritten) return
	return ..()

/datum/live_handoff_probe/proc/open_ground()
	for(var/tries = 1, tries <= 5000, tries++)
		var/turf/T = locate(rand(12, world.maxx - 12), rand(12, world.maxy - 12), 1)
		if(istype(T, /turf/floor) && !T.density && !istype(T, /turf/floor/beach/water) && !(locate(/obj) in T))
			return T
	throw EXCEPTION("no open ground")

// Things that refer to each other across the map, so parts of the save need earlier and later ones.
/datum/live_handoff_probe/proc/fill(amount)
	var/list/crates = list()
	var/obj/structure/closet/crate/last
	var/made = 0
	while(made < amount)
		var/turf/T = open_ground()
		var/obj/structure/closet/crate/C = new(T)
		C.name = "crate [made]"
		var/obj/item/weapon/reagent_containers/glass/beaker/B = new(C)
		B.reagents.add_reagent("water", rand(1, 40))
		new /obj/item/stack/material/wood(C, rand(1, 20))
		var/obj/item/weapon/storage/box/X = new(C)
		new /obj/item/weapon/pen(X)
		if(last && made % 200) // each names one elsewhere, in both directions; no endless chains
			B.probe_link = last
			var/obj/item/first = last.contents[1]
			first.probe_back = C
			B.probe_list = list("near" = X, "far" = list(last, T))
		last = C
		crates += C
		made += 5
		if(!(made % 500)) sleep(1)
	var/people = 0
	for(var/i = 1, i <= 12, i++) // left behind asleep, with things on them that name others' things
		var/mob/living/human/H = new(open_ground())
		H.real_name = "Probe Person [i]"
		H.name = H.real_name
		H.equip_to_slot_or_del(new /obj/item/weapon/storage/backpack/satchel(H), slot_back)
		H.put_in_hands(new /obj/item/weapon/pen(H))
		var/obj/item/pack = H.back
		if(pack)
			var/obj/item/weapon/pen/P = new(pack)
			P.probe_link = pick(crates)
		H.adjustBruteLoss(i)
		if(H.reagents) H.reagents.add_reagent("water", i)
		people++
	var/roofs = 0
	for(var/i = 1, i <= 60, i++)
		var/turf/T = open_ground()
		new /obj/structure/roof_support(T)
		new /obj/roof(T)
		roofs++
	sleep(80)
	return list("things" = made, "roofs" = roofs, "people" = people, "area" = "[world.maxx]x[world.maxy]x[world.maxz]", "map" = map.ID)

/obj/item
	var/probe_link
	var/probe_back
	var/list/probe_list

// One line for each thing standing in the world: where it is, inside what, and every variable
// a save keeps that is not as compiled.
/datum/live_handoff_probe/proc/survey()
	report("loaded", world.timeofday)
	var/started = world.timeofday
	var/list/lines = list()
	for(var/y = 1, y <= world.maxy, y++)
		survey_row(y, lines) // apart: the engine makes one endless-looking loop yield
	for(var/area/A in world)
		lines += "area|[A.type]|[A.persistence_zone_id]|[values(A)]"
	lines += "map|[map.type]||[values(map)]"
	fdel("[role]-survey.txt")
	text2file(jointext(lines, "\n"), "[role]-survey.txt")
	report("surveyed", list("lines" = lines.len, "seconds" = (world.timeofday - started) / 10, "error" = map_storage.last_error, "generation" = persistence_restart.expected_generation, "can_save" = !persistence_import_held() && !persistence_load_recovery_required))

/datum/live_handoff_probe/proc/survey_row(y, list/lines)
	for(var/x = 1, x <= world.maxx, x++)
		var/turf/T = locate(x, y, 1)
		lines += "[x],[y]|[T.type]|[T.loc.type]#[T.loc:persistence_zone_id]|[values(T)]"
		for(var/atom/movable/A in T)
			describe(A, "[x],[y]", lines)

/datum/live_handoff_probe/proc/describe(atom/movable/A, where, list/lines)
	if(istype(A, /atom/movable/lighting_overlay) || istype(A, /mob/new_player)) return
	lines += "[where]|[A.type]||[values(A)]"
	for(var/atom/movable/inner in A)
		describe(inner, "[where]>[A.type]", lines)

/datum/live_handoff_probe/proc/values(datum/D)
	var/static/list/saved = list() // type -> the variables a save may keep
	var/list/names = saved[D.type]
	if(!names) saved[D.type] = names = saved_names(D)
	var/list/out = list()
	for(var/name in names)
		var/value = D.vars[name]
		if(value == initial(D.vars[name])) continue
		out += "[name]=[plain(value, 3)]"
	return replacetext(jointext(out, ";"), "\n", " ")

/datum/live_handoff_probe/proc/saved_names(datum/D)
	var/static/list/skip = list("contents", "loc", "vars", "verbs", "overlays", "underlays", "vis_contents", "vis_locs", "locs", "filters", "appearance", "x", "y", "z", "transform", "render_target", "render_source")
	. = list()
	for(var/name in D.vars)
		if(!(name in skip) && issaved(D.vars[name]) && !D.persistence_runtime_var(name)) . += name

/datum/live_handoff_probe/proc/plain(value, depth)
	if(isnull(value)) return "null"
	if(isnum(value)) return num2text(value, 12)
	if(istext(value) || ispath(value) || isfile(value) || isicon(value)) return "[value]"
	if(islist(value))
		if(!depth) return "list([length(value)])"
		var/list/L = value
		var/list/out = list()
		for(var/key in L)
			var/row = plain(key, depth - 1)
			if(istext(key) || ispath(key))
				var/held = L[key]
				if(!isnull(held)) row += "=>[plain(held, depth - 1)]"
			out += row
		return "([jointext(out, ",")])"
	if(isatom(value))
		var/atom/A = value
		var/turf/T = get_turf(A)
		return "<[A.type]@[T ? "[T.x],[T.y]" : "nowhere"]>"
	if(istype(value, /datum))
		var/datum/D = value
		return depth == 3 && !istype(D, /datum/controller) ? "{[D.type] [length(D.vars)]}" : "{[D.type]}"
	return "[value]"
