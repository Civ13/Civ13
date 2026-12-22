// Spacecraft upkeep (docs/vehicle-maintenance.md, part 8a). The orbital helm
// opens one window for the ship: her thrusters and tank, every module's hull
// breaches and hatches, and her scrubbers and solar wings.
//
// - Thrusters (new): `thruster_condition` on the helm wears with the
//   propellant she burns, on the chart and on her thrusters alike, about a
//   quarter for a full tank. Below half she burns more for the same push, up
//   to half again at nothing. She is never stranded by wear. Two steel sheets
//   and a welder refit them, from the helm, while she lies off a station or a
//   site (the work is done from outside, not in the lanes).
// - Hull breaches (debris, meteors) and hatch damage (hits) already exist:
//   breaches are sealed with a habitat sealant from inside, and a damaged
//   hatch is welded with a steel sheet in the other hand.
// - Scrubber sorbent and solar wing wear already exist (orbit_wear.dm): the
//   window shows them and fits a cartridge or glass.
//
// Glass and hull never wear on their own, only from damage.

#define THRUSTER_FULL 100
#define THRUSTER_WORN 50
#define THRUSTER_WEAR_PER_UNIT 0.2
#define THRUSTER_REFIT 50
#define THRUSTER_REFIT_STEEL 2
#define THRUSTER_REFIT_TIME 100
#define HATCH_WELD_HEALTH 300
#define HATCH_WELD_TIME 50
#define SPACECRAFT_INSPECT_REACH 1
#define SPACECRAFT_INSPECT_VIEW 8

/obj/structure/chart_helm/orbit/var/thruster_condition = THRUSTER_FULL

// ---------------------------------------------------------------- thrusters

/// Returns how much more propellant a push takes with her thrusters as they are: 1 to 1.5.
/obj/structure/chart_helm/orbit/proc/thruster_burn_factor()
	if (thruster_condition >= THRUSTER_WORN)
		return 1
	return 1 + 0.5 * (THRUSTER_WORN - max(0, thruster_condition)) / THRUSTER_WORN

/// Wears her thrusters for units of propellant burnt.
/obj/structure/chart_helm/orbit/proc/thruster_wear(units)
	if (!isnum(units) || units <= 0)
		return
	var/was = thruster_condition
	thruster_condition = max(0, thruster_condition - units * THRUSTER_WEAR_PER_UNIT)
	if (was >= THRUSTER_WORN && thruster_condition < THRUSTER_WORN)
		tell_crew(SPAN_WARNING("Her thrusters are worn: she burns more propellant for each push until they are refitted."))

// For her instrument panel (hud_orbit.dm): 0 sound, 1 worn (she burns more), 2 failing.
/// Returns the state of her thrusters as 0, 1 or 2.
/obj/structure/chart_helm/orbit/proc/thruster_state()
	if (thruster_condition >= THRUSTER_WORN)
		return 0
	return thruster_condition > THRUSTER_WORN / 5 ? 1 : 2

/// Returns the thruster line for the helm's read-out.
/obj/structure/chart_helm/orbit/proc/thruster_text()
	return "Thrusters: [round(thruster_condition)]%[thruster_condition < THRUSTER_WORN ? ", burning [round((thruster_burn_factor() - 1) * 100)]% more" : ""]."

/// Returns why her thrusters can't be refitted now, or null.
/obj/structure/chart_helm/orbit/proc/thruster_refit_refusal()
	if (thruster_condition >= THRUSTER_FULL)
		return "nothing to refit"
	if (in_lanes())
		return "her lying off a station or a site: thrusters are refitted from outside"
	if (thrust_left > 0 || autodock_running())
		return "her thrusters quiet"
	return null

/// Has user refit her thrusters with welder W and steel in the other hand. Returns TRUE when handled.
/obj/structure/chart_helm/orbit/proc/thruster_refit_attackby(obj/item/W, mob/living/human/user)
	if (!istype(user) || !is_tool(W, TOOL_WELDER))
		return FALSE
	var/obj/item/stack/material/steel/S = user.get_inactive_hand()
	if (!istype(S))
		return FALSE
	var/why = thruster_refit_refusal()
	if (why)
		to_chat(user, SPAN_WARNING("You can't refit her thrusters: [why]."))
		return TRUE
	if (S.amount < THRUSTER_REFIT_STEEL)
		to_chat(user, SPAN_WARNING("A refit takes [THRUSTER_REFIT_STEEL] steel sheets in your other hand."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts refitting the thrusters of \the [ship_name || "spacecraft"]."), SPAN_NOTICE("You start cutting out the burnt nozzle liners and welding in new ones..."))
	playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
	if (!do_after(user, THRUSTER_REFIT_TIME, src) || user.get_inactive_hand() != S || thruster_refit_refusal() || !S.use(THRUSTER_REFIT_STEEL))
		return TRUE
	thruster_condition = min(THRUSTER_FULL, thruster_condition + THRUSTER_REFIT)
	to_chat(user, SPAN_NOTICE("Her thrusters are at [round(thruster_condition)]%."))
	return TRUE

// ---------------------------------------------------------------- hatches

/// Returns how sound the hatch is, 0 to 100.
/obj/structure/simple_door/habitat_hatch/proc/seal_percent()
	return round(100 * clamp(health / max(1, initial_health), 0, 1))

/obj/structure/simple_door/habitat_hatch/attackby(obj/item/W, mob/user)
	var/mob/living/human/H = user
	if (istype(H) && is_tool(W, TOOL_WELDER) && istype(H.get_inactive_hand(), /obj/item/stack/material/steel))
		var/obj/item/stack/material/steel/S = H.get_inactive_hand()
		if (health >= initial_health)
			to_chat(H, SPAN_NOTICE("\The [src] is sound."))
			return TRUE
		H.visible_message(SPAN_NOTICE("[H] starts welding a plate over the damage to \the [src]."), SPAN_NOTICE("You start welding a plate over the damage to \the [src]..."))
		playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
		if (!do_after(H, HATCH_WELD_TIME, src) || H.get_inactive_hand() != S || health >= initial_health || !S.use(1))
			return TRUE
		health = min(initial_health, health + HATCH_WELD_HEALTH)
		to_chat(H, SPAN_NOTICE("\The [src] is [seal_percent()]% sound."))
		return TRUE
	return ..()

// ---------------------------------------------------------------- the window

/// Returns her modules, helm's first.
/obj/structure/chart_helm/orbit/proc/upkeep_cores()
	var/datum/craft/S = helm_craft()
	var/datum/craft_body/turfs/spacecraft/B = S ? S.body : null
	if (!istype(B))
		return list()
	return B.cores.Copy()

/// Returns her hull breach tiles in module C that a sealant can close.
/proc/spacecraft_breach_tiles(obj/structure/habitat_core/C)
	. = list()
	for (var/turf/T in C.ring())
		if (habitat_patchable(T))
			. += T

/// Returns her hatches in module C that have taken damage.
/proc/spacecraft_hurt_hatches(obj/structure/habitat_core/C)
	. = list()
	for (var/turf/T in C.ring())
		for (var/obj/structure/simple_door/habitat_hatch/H in storey_contents(T, C))
			if (!QDELETED(H) && H.health < H.initial_health)
				. += H

/// Returns the scrubbers in module C.
/proc/spacecraft_scrubbers(obj/structure/habitat_core/C)
	. = list()
	for (var/obj/structure/life_support/scrubber/S in range(HABITAT_MODULE_RADIUS - 1, C))
		if (!QDELETED(S))
			. += S

/// Returns the solar wings on her hull's tiles.
/obj/structure/chart_helm/orbit/proc/upkeep_wings()
	. = list()
	var/datum/craft/S = helm_craft()
	if (!S || !S.body)
		return
	for (var/turf/T in S.body.cells())
		for (var/obj/structure/civ_generator/solar/wing/W in T) // any storey: a wing may stand on any of her decks
			. += W

/// Returns how far user stands from the nearest of her modules.
/obj/structure/chart_helm/orbit/proc/inspect_distance(mob/user)
	. = 1000
	if (!user || !get_turf(user))
		return
	for (var/obj/structure/habitat_core/C in upkeep_cores())
		if (C.z == user.z)
			. = min(., max(0, get_dist(user, C) - HABITAT_MODULE_RADIUS))

/obj/structure/chart_helm/orbit/verb/inspect_spacecraft()
	set category = null
	set name = "Inspect spacecraft"
	set desc = "See her thrusters, hull, hatches and life support, and queue repairs."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H))
		return
	if (!helm_craft())
		to_chat(H, SPAN_WARNING(fault))
		return
	ui_interact(H)

/datum/topic_state/spacecraft_inspect/can_use_topic(src_object, mob/user)
	var/obj/structure/chart_helm/orbit/O = src_object
	if (!istype(O) || QDELETED(O) || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = O.inspect_distance(user)
	if (best <= SPACECRAFT_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= SPACECRAFT_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/obj/structure/chart_helm/orbit/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/chart_helm/orbit/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/datum/topic_state/spacecraft_inspect/state = new
	open_panel(user, "Inspect: [ship_name || "spacecraft"]", 540, 660, spacecraft_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns the Inspect spacecraft window's sections as user sees them.
/obj/structure/chart_helm/orbit/proc/spacecraft_sections(mob/user)
	var/mob/living/human/H = user
	var/list/cores = upkeep_cores()
	var/breaches = 0
	for (var/obj/structure/habitat_core/C in cores)
		breaches += C.breaches()
	var/list/top = list(panel_row("Hull tight", breaches ? "No: [breaches] opening\s" : "Yes", breaches ? "bad" : "good"))
	top += list(panel_row("Where", in_lanes() ? "In the lanes: only work from inside can be done" : "Lying off a station or site"))
	var/datum/vehicle_jobs/spacecraft/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.helm == src && Q.busy()
	var/list/notes = list("Each button walks you to the part. Tools and spares are taken from your hands, bags or her decks.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Fix everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	var/list/sections = list(panel_section("Condition", notes = notes, rows = top, buttons = buttons))

	var/list/rows = list()
	var/tone = thruster_condition < THRUSTER_WORN ? (thruster_condition <= 0 ? "bad" : "warn") : "good"
	rows += list(panel_row("Thrusters", "[round(thruster_condition)]%[thruster_condition < THRUSTER_WORN ? ", burning [round((thruster_burn_factor() - 1) * 100)]% more" : ""]", tone, thruster_condition < THRUSTER_FULL ? list(panel_button("Refit", "job", "thrusters")) : null))
	rows += list(panel_row("Propellant", "[round(propellant, 0.1)] of [SPACECRAFT_TANK]", propellant < SPACECRAFT_TANK / 4 ? "warn" : "good"))
	sections += list(panel_section("Propulsion", rows = rows))

	var/n = 0
	for (var/obj/structure/habitat_core/C in cores)
		n++
		rows = list()
		var/list/holes = spacecraft_breach_tiles(C)
		rows += list(panel_row("Hull", holes.len ? "[holes.len] breach[holes.len == 1 ? "" : "es"]" : "Tight", holes.len ? "bad" : "good"))
		for (var/turf/T in holes)
			rows += list(panel_row("Breach at [T.x],[T.y]", "Open to space", "bad", list(panel_button("Seal", "job", "seal:[T.x]:[T.y]"))))
		for (var/obj/structure/simple_door/habitat_hatch/D in spacecraft_hurt_hatches(C))
			rows += list(panel_row("Hatch at [D.x],[D.y]", "[D.seal_percent()]% sound", D.seal_percent() < 50 ? "bad" : "warn", list(panel_button("Weld", "job", "hatch:[D.x]:[D.y]"))))
		for (var/obj/structure/life_support/scrubber/S in spacecraft_scrubbers(C))
			if (S.regenerates)
				rows += list(panel_row("Scrubber", "Regenerating beds", "good"))
				continue
			rows += list(panel_row("Scrubber", "Sorbent [round(S.sorbent)]%", S.sorbent <= 0 ? "bad" : (S.sorbent < 50 ? "warn" : "good"), S.sorbent < 100 ? list(panel_button("Fit cartridge", "job", "sorbent:[S.x]:[S.y]")) : null))
		sections += list(panel_section("Module [n]", rows = rows))

	rows = list()
	for (var/obj/structure/civ_generator/solar/wing/W in upkeep_wings())
		rows += list(panel_row("Solar wing at [W.x],[W.y]", W.wear > 0 ? "[round(W.wear)]% worn" : "Like new", W.wear >= 25 ? "warn" : "good", W.wear > 0 ? list(panel_button("Replace cells", "job", "wing:[W.x]:[W.y]")) : null))
	if (rows.len)
		sections += list(panel_section("Solar wings", rows = rows))
	return sections

/obj/structure/chart_helm/orbit/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || inspect_distance(H) > SPACECRAFT_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/spacecraft/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (istype(Q))
				Q.stop("you stop working")
		if ("all")
			var/list/jobs = spacecraft_jobs(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and spares for."))
			else
				spacecraft_jobs_for(H).add(jobs)
		if ("job")
			var/list/job = parse_spacecraft_job(params ? params["value"] : null)
			if (job)
				spacecraft_jobs_for(H).add(list(job))
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this spacecraft, making a new one when needed.
/obj/structure/chart_helm/orbit/proc/spacecraft_jobs_for(mob/living/human/H)
	var/datum/vehicle_jobs/spacecraft/Q = H.vehicle_jobs
	if (!istype(Q) || Q.helm != src || QDELETED(Q))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs/spacecraft(H, null, src)
	return H.vehicle_jobs

/// Returns list(kind, target, null) for the window's job id text, or null when it no longer fits.
/obj/structure/chart_helm/orbit/proc/parse_spacecraft_job(text)
	if (!istext(text) || length(text) > 24)
		return null
	var/list/parts = splittext(text, ":")
	if (parts[1] == "thrusters")
		return parts.len == 1 ? list("thrusters", src, null) : null
	if (parts.len != 3 || !(parts[1] in list("seal", "hatch", "sorbent", "wing")))
		return null
	var/turf/T = locate(text2num(parts[2]), text2num(parts[3]), z)
	if (!T)
		return null
	var/list/cores = upkeep_cores()
	switch (parts[1])
		if ("seal")
			for (var/obj/structure/habitat_core/C in cores)
				if (T in spacecraft_breach_tiles(C))
					return list("seal", T, null)
		if ("hatch")
			for (var/obj/structure/habitat_core/C in cores)
				for (var/obj/structure/simple_door/habitat_hatch/D in spacecraft_hurt_hatches(C))
					if (D.loc == T)
						return list("hatch", D, null)
		if ("sorbent")
			for (var/obj/structure/habitat_core/C in cores)
				for (var/obj/structure/life_support/scrubber/S in spacecraft_scrubbers(C))
					if (S.loc == T)
						return list("sorbent", S, null)
		if ("wing")
			for (var/obj/structure/civ_generator/solar/wing/W in upkeep_wings())
				if (W.loc == T)
					return list("wing", W, null)
	return null

/// Returns every repair H has the tools and spares for now.
/obj/structure/chart_helm/orbit/proc/spacecraft_jobs(mob/living/human/H)
	. = list()
	var/list/all = list()
	if (thruster_condition < THRUSTER_FULL)
		all += list(list("thrusters", src, null))
	for (var/obj/structure/habitat_core/C in upkeep_cores())
		for (var/turf/T in spacecraft_breach_tiles(C))
			all += list(list("seal", T, null))
		for (var/obj/structure/simple_door/habitat_hatch/D in spacecraft_hurt_hatches(C))
			all += list(list("hatch", D, null))
		for (var/obj/structure/life_support/scrubber/S in spacecraft_scrubbers(C))
			if (!S.regenerates && S.sorbent < 100)
				all += list(list("sorbent", S, null))
	for (var/obj/structure/civ_generator/solar/wing/W in upkeep_wings())
		if (W.wear > 0)
			all += list(list("wing", W, null))
	var/datum/vehicle_jobs/spacecraft/probe = new(H, null, src)
	for (var/list/job in all)
		if (!probe.missing(job))
			. += list(job)
	qdel(probe)

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs/spacecraft
	var/obj/structure/chart_helm/orbit/helm

/datum/vehicle_jobs/spacecraft/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/chart_helm/orbit/new_helm)
	..(H, null)
	helm = new_helm

/datum/vehicle_jobs/spacecraft/Destroy()
	helm = null
	return ..()

/datum/vehicle_jobs/spacecraft/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && helm && !QDELETED(helm) && worker.stat == CONSCIOUS)
		if (helm.inspect_distance(worker) > SPACECRAFT_INSPECT_VIEW)
			stop("you have left the spacecraft")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (helm && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(helm)
	running = FALSE
	current_label = ""
	if (helm && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(helm)

/datum/vehicle_jobs/spacecraft/job_label(list/job)
	var/list/verbs = list("thrusters" = "refitting the thrusters", "seal" = "sealing a breach", "hatch" = "welding a hatch", "sorbent" = "fitting a sorbent cartridge", "wing" = "replacing solar cells")
	var/atom/A = job[2]
	var/text = verbs[job[1]] || job[1]
	if (A && job[1] != "thrusters")
		text += " at [A.x],[A.y]"
	return text

/datum/vehicle_jobs/spacecraft/sources()
	. = list()
	if (!worker)
		return
	var/obj/item/A = worker.get_active_hand()
	var/obj/item/B = worker.get_inactive_hand()
	if (A)
		. += A
	if (B)
		. += B
	. |= worker.get_contents()
	if (!helm)
		return
	for (var/obj/structure/habitat_core/C in helm.upkeep_cores())
		for (var/turf/T in range(HABITAT_MODULE_RADIUS - 1, C))
			for (var/obj/item/I in storey_contents(T, C))
				. |= I
			for (var/obj/structure/closet/K in storey_contents(T, C))
				for (var/obj/item/I in K)
					. |= I

/// Returns steel sheets numbering at least amount, other than except, or null.
/datum/vehicle_jobs/spacecraft/proc/steel(amount)
	for (var/obj/item/stack/material/steel/S in sources())
		if (S.amount >= amount)
			return S
	return null

/// Returns glass sheets enough for new solar cells, or null.
/datum/vehicle_jobs/spacecraft/proc/cell_glass()
	for (var/obj/item/stack/material/glass/G in sources())
		if (G.amount >= 2)
			return G
	return null

/datum/vehicle_jobs/spacecraft/missing(list/job)
	var/atom/target = job[2]
	if (!helm || !target || QDELETED(target))
		return "the part is gone"
	switch (job[1])
		if ("thrusters")
			var/why = helm.thruster_refit_refusal()
			if (why)
				return why
			var/obj/item/S = steel(THRUSTER_REFIT_STEEL)
			if (!S)
				return "[THRUSTER_REFIT_STEEL] steel sheets"
			if (!find_item(null, TOOL_WELDER, S))
				return "a welder"
		if ("seal")
			if (!habitat_patchable(target))
				return "nothing to seal"
			if (!find_item(/obj/item/habitat_sealant))
				return "a habitat sealant"
		if ("hatch")
			var/obj/structure/simple_door/habitat_hatch/D = target
			if (D.health >= D.initial_health)
				return "nothing to weld"
			var/obj/item/S = steel(1)
			if (!S)
				return "a steel sheet"
			if (!find_item(null, TOOL_WELDER, S))
				return "a welder"
		if ("sorbent")
			var/obj/structure/life_support/scrubber/S = target
			if (S.regenerates || S.sorbent >= 100)
				return "nothing to refill"
			if (!find_item(/obj/item/sorbent_cartridge))
				return "a sorbent cartridge"
		if ("wing")
			var/obj/structure/civ_generator/solar/wing/W = target
			if (W.wear <= 0)
				return "nothing to replace"
			if (!cell_glass())
				return "two glass sheets"
		else
			return "a job the window knows"
	return null

/// Returns a floor tile inside her modules beside T to work from, or null.
/datum/vehicle_jobs/spacecraft/proc/inside_beside(turf/T)
	var/best = 1000
	for (var/turf/floor/habitat/F in orange(1, T))
		var/blocked = FALSE
		for (var/atom/movable/M in storey_contents(F, worker))
			if (M.density && !ismob(M))
				blocked = TRUE
				break
		if (blocked)
			continue
		var/d = get_dist(worker, F)
		if (d < best)
			best = d
			. = F

/datum/vehicle_jobs/spacecraft/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	var/atom/target = job[2]
	switch (job[1])
		if ("seal")
			if (!reach_tile(inside_beside(target)))
				to_chat(worker, SPAN_WARNING("You can't get beside the breach from inside."))
				return FALSE
			var/obj/item/habitat_sealant/S = find_item(/obj/item/habitat_sealant)
			if (!ready_hands(S))
				return FALSE
			S.afterattack(target, worker, TRUE)
			return !habitat_patchable(target)
	if (!reach(target))
		to_chat(worker, SPAN_WARNING("You can't reach the part for [job_label(job)]."))
		return FALSE
	var/obj/item/main = null
	var/obj/item/other = null
	switch (job[1])
		if ("thrusters")
			other = steel(THRUSTER_REFIT_STEEL)
			main = find_item(null, TOOL_WELDER, other)
		if ("hatch")
			other = steel(1)
			main = find_item(null, TOOL_WELDER, other)
		if ("sorbent")
			main = find_item(/obj/item/sorbent_cartridge)
		if ("wing")
			main = cell_glass()
	if (!ready_hands(main, other))
		return FALSE
	target.attackby(main, worker)
	return TRUE

#undef THRUSTER_FULL
#undef THRUSTER_WORN
#undef THRUSTER_WEAR_PER_UNIT
#undef THRUSTER_REFIT
#undef THRUSTER_REFIT_STEEL
#undef THRUSTER_REFIT_TIME
#undef HATCH_WELD_HEALTH
#undef HATCH_WELD_TIME
#undef SPACECRAFT_INSPECT_REACH
#undef SPACECRAFT_INSPECT_VIEW
