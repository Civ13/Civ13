// Lander and rocket upkeep (docs/vehicle-maintenance.md, part 8b).
//
// - A landed lander (lander.dm) comes down on its legs and engine bell. Each
//   landing wears them a little; a rough landing buckles the legs and cracks
//   the bell. Below LANDER_PART_FLYABLE either one keeps it from lifting off
//   until it is mended by hand where it stands: two steel sheets and a wrench
//   brace a leg, two steel sheets and a welder reline the bell, and an engine
//   overhaul kit makes the bell like new. Nothing wears while it sits.
// - Rocket sections already carry condition, flights and inspection
//   (rocket_reuse.dm). The launch stand's Inspect window lists the sections
//   standing by it and queues the existing Inspect (a wrench) and repairs
//   (steel sheets, an engine overhaul kit, cloth for parachutes).

#define LANDER_PART_FULL 100
#define LANDER_PART_FLYABLE 25
#define LANDER_LEG_WEAR 10
#define LANDER_LEG_ROUGH_WEAR 80
#define LANDER_BELL_WEAR 15
#define LANDER_BELL_ROUGH_WEAR 60
#define LANDER_MEND 40
#define LANDER_MEND_STEEL 2
#define LANDER_MEND_TIME 60
#define SITE_INSPECT_REACH 1
#define SITE_INSPECT_VIEW 7
#define LANDER_DECK_RADIUS_UPKEEP 1

/obj/structure/landed_lander/var/leg_condition = LANDER_PART_FULL
/obj/structure/landed_lander/var/bell_condition = LANDER_PART_FULL

/// Wears the legs and engine bell for the landing it just made, more for a rough one.
/obj/structure/landed_lander/proc/landing_wear(rough = FALSE)
	leg_condition = max(0, leg_condition - (rough ? LANDER_LEG_ROUGH_WEAR : LANDER_LEG_WEAR))
	bell_condition = max(0, bell_condition - (rough ? LANDER_BELL_ROUGH_WEAR : LANDER_BELL_WEAR))

/// Returns why worn legs or bell keep it on the ground, or null.
/obj/structure/landed_lander/proc/upkeep_lift_refusal()
	if (leg_condition < LANDER_PART_FLYABLE)
		return "A landing leg of \the [src] is buckled. Brace it with two steel sheets and a wrench before lifting off."
	if (bell_condition < LANDER_PART_FLYABLE)
		return "The engine bell of \the [src] is cracked. Reline it with two steel sheets and a welder, or fit an engine overhaul kit."
	return null

/// Has user mend the legs or bell with W (steel in the other hand where needed). Returns TRUE when handled.
/obj/structure/landed_lander/proc/lander_upkeep_attackby(obj/item/W, mob/living/human/user)
	if (!istype(user))
		return FALSE
	if (istype(W, /obj/item/engine_overhaul_kit))
		if (bell_condition >= LANDER_PART_FULL)
			to_chat(user, SPAN_NOTICE("The engine bell of \the [src] is sound."))
			return TRUE
		user.visible_message(SPAN_NOTICE("[user] starts fitting a new liner in \the [src]'s engine bell."), SPAN_NOTICE("You start fitting the overhaul kit to the engine bell..."))
		if (!do_after(user, LANDER_MEND_TIME, src) || QDELETED(src) || QDELETED(user) || !Adjacent(user) || QDELETED(W) || user.get_active_hand() != W)
			return TRUE
		qdel(W)
		bell_condition = LANDER_PART_FULL
		to_chat(user, SPAN_NOTICE("The engine bell is like new."))
		return TRUE
	var/part = null
	if (is_tool(W, TOOL_WRENCH))
		part = "leg"
	else if (is_tool(W, TOOL_WELDER))
		part = "bell"
	else
		return FALSE
	var/obj/item/stack/material/steel/S = user.get_inactive_hand()
	if (!istype(S))
		return FALSE
	var/now = part == "leg" ? leg_condition : bell_condition
	if (now >= LANDER_PART_FULL)
		to_chat(user, SPAN_NOTICE(part == "leg" ? "The legs of \the [src] are sound." : "The engine bell of \the [src] is sound."))
		return TRUE
	if (S.amount < LANDER_MEND_STEEL)
		to_chat(user, SPAN_WARNING("That takes [LANDER_MEND_STEEL] steel sheets in your other hand."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts [part == "leg" ? "bracing a landing leg" : "relining the engine bell"] of \the [src]."), SPAN_NOTICE("You start [part == "leg" ? "bolting braces onto the buckled leg" : "welding plates into the cracked bell"]..."))
	playsound(loc, 'sound/items/Screwdriver.ogg', 50, TRUE)
	if (!do_after(user, LANDER_MEND_TIME, src) || QDELETED(src) || QDELETED(user) || !Adjacent(user) || QDELETED(W) || user.get_active_hand() != W || QDELETED(S) || user.get_inactive_hand() != S || !S.use(LANDER_MEND_STEEL))
		return TRUE
	if (part == "leg")
		leg_condition = min(LANDER_PART_FULL, leg_condition + LANDER_MEND)
	else
		bell_condition = min(LANDER_PART_FULL, bell_condition + LANDER_MEND)
	to_chat(user, SPAN_NOTICE(part == "leg" ? "The legs are at [round(leg_condition)]%." : "The engine bell is at [round(bell_condition)]%."))
	return TRUE

// ---------------------------------------------------------------- the lander window

/obj/structure/landed_lander/verb/inspect_lander()
	set category = null
	set name = "Inspect lander"
	set desc = "See its legs, engine bell and reserves, and queue repairs."
	set src in range(1)
	var/mob/living/human/H = usr
	if (istype(H))
		ui_interact(H)

/datum/topic_state/site_inspect/can_use_topic(src_object, mob/user)
	var/atom/A = src_object
	if (!istype(A) || QDELETED(A) || !isliving(user) || user.stat != CONSCIOUS || user.z != A.z)
		return STATUS_CLOSE
	var/d = get_dist(user, A)
	if (d <= SITE_INSPECT_REACH + 1 && !storey_out_of_reach(user, A))
		return STATUS_INTERACTIVE
	if (d <= SITE_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/// Returns the shared topic state for Inspect lander and Inspect rocket parts windows.
/proc/site_inspect_topic_state()
	var/static/datum/topic_state/site_inspect/state
	if (!state)
		state = new
	return state

/obj/structure/landed_lander/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/landed_lander/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	open_panel(user, "Inspect: [name]", 480, 460, lander_sections(user), ui = ui, force_open = force_open, state = site_inspect_topic_state(), auto_update = TRUE)

/// Returns the lander's window rows as list(label, value, tone, job kind or null).
/obj/structure/landed_lander/proc/lander_rows()
	. = list()
	. += list(list("Landing legs", "[round(leg_condition)]%[leg_condition < LANDER_PART_FLYABLE ? ": buckled" : ""]", leg_condition < LANDER_PART_FLYABLE ? "bad" : (leg_condition < 60 ? "warn" : "good"), leg_condition < LANDER_PART_FULL ? "legs" : null))
	. += list(list("Engine bell", "[round(bell_condition)]%[bell_condition < LANDER_PART_FLYABLE ? ": cracked" : ""]", bell_condition < LANDER_PART_FLYABLE ? "bad" : (bell_condition < 60 ? "warn" : "good"), bell_condition < LANDER_PART_FULL ? "bell" : null))
	. += list(list("Ascent propellant", can_lift_off() ? "Kept for the flight home" : "None: it cannot lift off", can_lift_off() ? "good" : "warn", null))
	. += list(list("Power", "About [round(power_seconds / 3600, 0.1)] hours", power_seconds <= 0 ? "bad" : "good", null))
	. += list(list("Oxygen reserve", "[round(oxygen_reserve)]", oxygen_reserve <= 0 ? "bad" : "good", null))

/// Returns the Inspect lander window's sections as user sees them.
/obj/structure/landed_lander/proc/lander_sections(mob/user)
	var/mob/living/human/H = user
	var/why = can_lift_off() ? upkeep_lift_refusal() : "no ascent propellant"
	var/list/top = list(panel_row("Ready to lift off", why ? "No" : "Yes", why ? "warn" : "good"))
	var/datum/vehicle_jobs/lander/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.lander == src && Q.busy()
	var/list/notes = list("Each button walks you to the lander. Tools and steel are taken from your hands, bags or the deck.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Fix everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	var/list/rows = list()
	for (var/list/R in lander_rows())
		rows += list(panel_row(R[1], R[2], R[3], R[4] ? list(panel_button(R[4] == "legs" ? "Brace" : "Reline", "job", R[4])) : null))
	return list(panel_section("Condition", notes = notes, rows = top, buttons = buttons), panel_section("Parts", rows = rows))

/obj/structure/landed_lander/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || !within_reach(H, src, SITE_INSPECT_REACH + 1))
		return TRUE
	var/datum/vehicle_jobs/lander/Q = H.vehicle_jobs
	var/list/jobs = list()
	switch (action)
		if ("stop")
			if (istype(Q))
				Q.stop("you stop working")
		if ("all")
			var/datum/vehicle_jobs/lander/probe = new(H, null, src)
			for (var/kind in list("legs", "bell"))
				if (!probe.missing(list(kind, src, null)))
					jobs += list(list(kind, src, null))
			qdel(probe)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and steel for."))
		if ("job")
			var/kind = params ? params["value"] : null
			if (kind in list("legs", "bell"))
				jobs += list(list(kind, src, null))
	if (jobs.len)
		if (!istype(Q) || Q.lander != src || QDELETED(Q))
			if (H.vehicle_jobs)
				H.vehicle_jobs.stop()
			H.vehicle_jobs = new /datum/vehicle_jobs/lander(H, null, src)
		H.vehicle_jobs.add(jobs)
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/datum/vehicle_jobs/lander
	var/obj/structure/landed_lander/lander

/datum/vehicle_jobs/lander/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/landed_lander/new_lander)
	..(H, null)
	lander = new_lander

/datum/vehicle_jobs/lander/Destroy()
	lander = null
	return ..()

/datum/vehicle_jobs/lander/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && lander && !QDELETED(lander) && worker.stat == CONSCIOUS)
		if (worker.z != lander.z || get_dist(worker, lander) > SITE_INSPECT_VIEW)
			stop("you have left the lander")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (lander && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(lander)
	running = FALSE
	current_label = ""
	if (lander && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(lander)

/datum/vehicle_jobs/lander/job_label(list/job)
	return job[1] == "legs" ? "bracing the landing legs" : "relining the engine bell"

/datum/vehicle_jobs/lander/sources()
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
	if (!lander)
		return
	for (var/turf/T in range(LANDER_DECK_RADIUS_UPKEEP, lander))
		for (var/obj/item/I in storey_contents(T, worker))
			. |= I

/// Returns steel sheets enough for one mend, or null.
/datum/vehicle_jobs/lander/proc/mend_steel()
	for (var/obj/item/stack/material/steel/S in sources())
		if (S.amount >= LANDER_MEND_STEEL)
			return S
	return null

/datum/vehicle_jobs/lander/missing(list/job)
	if (!lander || QDELETED(lander))
		return "the lander is gone"
	switch (job[1])
		if ("legs")
			if (lander.leg_condition >= LANDER_PART_FULL)
				return "nothing to brace"
			var/obj/item/S = mend_steel()
			if (!S)
				return "[LANDER_MEND_STEEL] steel sheets"
			if (!find_item(null, TOOL_WRENCH, S))
				return "a wrench"
		if ("bell")
			if (lander.bell_condition >= LANDER_PART_FULL)
				return "nothing to reline"
			if (find_item(/obj/item/engine_overhaul_kit))
				return null
			var/obj/item/S = mend_steel()
			if (!S)
				return "[LANDER_MEND_STEEL] steel sheets or an engine overhaul kit"
			if (!find_item(null, TOOL_WELDER, S))
				return "a welder"
		else
			return "a job the window knows"
	return null

/datum/vehicle_jobs/lander/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	if (!reach(lander))
		to_chat(worker, SPAN_WARNING("You can't reach \the [lander]."))
		return FALSE
	var/obj/item/main = null
	var/obj/item/other = null
	if (job[1] == "bell" && find_item(/obj/item/engine_overhaul_kit))
		main = find_item(/obj/item/engine_overhaul_kit)
	else
		other = mend_steel()
		main = find_item(null, job[1] == "legs" ? TOOL_WRENCH : TOOL_WELDER, other)
	if (!ready_hands(main, other) || !lander || QDELETED(lander))
		return FALSE
	return lander.lander_upkeep_attackby(main, worker)

// ---------------------------------------------------------------- the launch stand window

/// Returns the rocket sections standing on or beside the launch stand.
/obj/structure/rocket_stand/proc/stand_sections()
	. = list()
	for (var/obj/structure/rocket_section/S in range(2, src))
		if (!QDELETED(S) && isturf(S.loc))
			. += S

/// Returns the job kinds rocket section S wants now: "inspect" and "repair".
/proc/rocket_section_needs(obj/structure/rocket_section/S)
	. = list()
	if (S.condition < 100)
		. += "repair"
	if (!S.inspected)
		. += "inspect"

/obj/structure/rocket_stand/verb/inspect_rocket_parts()
	set category = null
	set name = "Inspect rocket parts"
	set desc = "See the condition of the rocket sections by this stand, and queue inspections and repairs."
	set src in range(1)
	var/mob/living/human/H = usr
	if (istype(H))
		ui_interact(H)

/obj/structure/rocket_stand/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/rocket_stand/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	open_panel(user, "Inspect: rocket parts", 500, 560, stand_sections_panel(user), ui = ui, force_open = force_open, state = site_inspect_topic_state(), auto_update = TRUE)

/// Returns the Inspect rocket parts window's sections as user sees them.
/obj/structure/rocket_stand/proc/stand_sections_panel(mob/user)
	var/mob/living/human/H = user
	var/list/parts = stand_sections()
	var/flyable = 0
	for (var/obj/structure/rocket_section/S in parts)
		if (S.inspected && S.condition >= ROCKET_SECTION_MIN_CONDITION)
			flyable++
	var/list/top = list(panel_row("Ready to mount", "[flyable] of [parts.len] section\s", flyable == parts.len ? "good" : "warn"))
	var/datum/vehicle_jobs/rocket/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.stand == src && Q.busy()
	var/list/notes = list("Sections within two tiles of the stand. A section must be inspected with a wrench after every flight or repair, and be at [ROCKET_SECTION_MIN_CONDITION]% or more, before it mounts.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Fix everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	var/list/rows = list()
	for (var/obj/structure/rocket_section/S in parts)
		var/list/b = list()
		var/list/needs = rocket_section_needs(S)
		if ("repair" in needs)
			b += list(panel_button(S.engine() ? "Overhaul" : (S.piece == "R" ? "Repack" : "Repair"), "job", "repair:[S.x]:[S.y]"))
		if ("inspect" in needs)
			b += list(panel_button("Inspect", "job", "inspect:[S.x]:[S.y]"))
		var/tone = S.condition < ROCKET_SECTION_MIN_CONDITION ? "bad" : ((!S.inspected || S.condition < 60) ? "warn" : "good")
		rows += list(panel_row(capitalize(S.name), "[round(S.condition)]%, [S.flights] flight\s[S.inspected ? "" : ", not inspected"]", tone, b.len ? b : null))
	return list(panel_section("Condition", notes = notes, rows = top, buttons = buttons), panel_section("Sections", rows = rows, empty = "No rocket sections by the stand."))

/obj/structure/rocket_stand/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || !within_reach(H, src, SITE_INSPECT_REACH + 1))
		return TRUE
	var/datum/vehicle_jobs/rocket/Q = H.vehicle_jobs
	var/list/jobs = list()
	switch (action)
		if ("stop")
			if (istype(Q))
				Q.stop("you stop working")
		if ("all")
			var/datum/vehicle_jobs/rocket/probe = new(H, null, src)
			// Repairs first: a repair needs a fresh inspection after it.
			for (var/kind in list("repair", "inspect"))
				for (var/obj/structure/rocket_section/S in stand_sections())
					if ((kind in rocket_section_needs(S)) && (kind == "inspect" || !probe.missing(list(kind, S, null))))
						jobs += list(list(kind, S, null))
			qdel(probe)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and parts for."))
		if ("job")
			var/list/job = parse_stand_job(params ? params["value"] : null)
			if (job)
				jobs += list(job)
	if (jobs.len)
		if (!istype(Q) || Q.stand != src || QDELETED(Q))
			if (H.vehicle_jobs)
				H.vehicle_jobs.stop()
			H.vehicle_jobs = new /datum/vehicle_jobs/rocket(H, null, src)
		H.vehicle_jobs.add(jobs)
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns list(kind, section, null) for the window's job id text, or null when it no longer fits.
/obj/structure/rocket_stand/proc/parse_stand_job(text)
	if (!istext(text) || length(text) > 24)
		return null
	var/list/parts = splittext(text, ":")
	if (parts.len != 3 || !(parts[1] in list("inspect", "repair")))
		return null
	var/turf/T = locate(text2num(parts[2]), text2num(parts[3]), z)
	for (var/obj/structure/rocket_section/S in stand_sections())
		if (S.loc == T && (parts[1] in rocket_section_needs(S)))
			return list(parts[1], S, null)
	return null

/datum/vehicle_jobs/rocket
	var/obj/structure/rocket_stand/stand

/datum/vehicle_jobs/rocket/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/rocket_stand/new_stand)
	..(H, null)
	stand = new_stand

/datum/vehicle_jobs/rocket/Destroy()
	stand = null
	return ..()

/datum/vehicle_jobs/rocket/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && stand && !QDELETED(stand) && worker.stat == CONSCIOUS)
		if (worker.z != stand.z || get_dist(worker, stand) > SITE_INSPECT_VIEW)
			stop("you have left the launch stand")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (stand && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(stand)
	running = FALSE
	current_label = ""
	if (stand && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(stand)

/datum/vehicle_jobs/rocket/job_label(list/job)
	var/atom/A = job[2]
	return "[job[1] == "inspect" ? "inspecting" : "repairing"] \the [A]"

/datum/vehicle_jobs/rocket/sources()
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
	if (!stand)
		return
	for (var/turf/T in range(2, stand))
		for (var/obj/item/I in storey_contents(T, worker))
			. |= I

/// Returns what repairs section S: an overhaul kit, enough cloth, or steel sheets; null when none is to hand.
/datum/vehicle_jobs/rocket/proc/repair_item(obj/structure/rocket_section/S)
	if (S.engine())
		return find_item(/obj/item/engine_overhaul_kit)
	if (S.piece == "R")
		for (var/obj/item/stack/C in sources())
			if (rocket_chute_cloth_ok(C))
				return C
		return null
	return find_item(/obj/item/stack/material/steel)

/datum/vehicle_jobs/rocket/missing(list/job)
	var/obj/structure/rocket_section/S = job[2]
	if (!S || QDELETED(S) || !isturf(S.loc))
		return "the section is gone"
	if (!(job[1] in rocket_section_needs(S)))
		return "nothing to do"
	if (job[1] == "inspect")
		return find_item(null, TOOL_WRENCH) ? null : "a wrench"
	if (!repair_item(S))
		return S.engine() ? "an engine overhaul kit" : (S.piece == "R" ? "cloth enough to repack the parachutes" : "steel sheets")
	return null

/datum/vehicle_jobs/rocket/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	var/obj/structure/rocket_section/S = job[2]
	if (!reach(S))
		to_chat(worker, SPAN_WARNING("You can't reach \the [S]."))
		return FALSE
	var/obj/item/main = job[1] == "inspect" ? find_item(null, TOOL_WRENCH) : repair_item(S)
	if (!ready_hands(main))
		return FALSE
	S.attackby(main, worker)
	return TRUE

#undef LANDER_PART_FULL
#undef LANDER_PART_FLYABLE
#undef LANDER_LEG_WEAR
#undef LANDER_LEG_ROUGH_WEAR
#undef LANDER_BELL_WEAR
#undef LANDER_BELL_ROUGH_WEAR
#undef LANDER_MEND
#undef LANDER_MEND_STEEL
#undef LANDER_MEND_TIME
#undef SITE_INSPECT_REACH
#undef SITE_INSPECT_VIEW
#undef LANDER_DECK_RADIUS_UPKEEP
