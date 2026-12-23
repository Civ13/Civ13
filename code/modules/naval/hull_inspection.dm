// Inspect ship (docs/vehicle-maintenance.md, part 7c). The tiller of a
// commissioned hull opens one window for her condition: holes, bilge, seams,
// deck, sails and rigging and her bottom. Each button walks the worker to the
// spot and does the ship's work the hull ledger already knows (hull_ledger.dm,
// hull_caulking.dm, hull_duties.dm, hull_rigging.dm), with the wood, hammer,
// bucket, oakum, mop, cloth or rope taken from their hands, bags or her deck.
// Nothing new wears here; the window only shows and calls.

#define SHIP_INSPECT_REACH 1
#define SHIP_INSPECT_VIEW 10

/// Returns how far user stands from the nearest tile of her hull.
/obj/structure/hull_tiller/proc/inspect_distance(mob/user)
	. = 1000
	var/datum/craft_body/B = body()
	if (!B || !user || !get_turf(user))
		return
	for (var/turf/T in B.cells())
		if (T.z == user.z)
			. = min(., get_dist(user, T))

/// Returns her hull tiles that are open to the sea.
/obj/structure/hull_tiller/proc/hull_holes()
	. = list()
	if (!craft || !craft.ledger || !craft.body)
		return
	for (var/turf/T in craft.body.cells())
		if (craft.ledger.hole_at(T))
			. += T

/// Returns a plank of her deck to work from, in a wet compartment when wet is set, nearest to near.
/obj/structure/hull_tiller/proc/hull_plank(wet = FALSE, atom/near = null)
	if (!craft || !craft.ledger || !craft.body)
		return null
	var/best = 1000
	for (var/turf/T in craft.body.cells())
		if (wet && craft.ledger.water_at(T) < 1)
			continue
		for (var/obj/covers/C in T)
			if (!hull_floor_plank(C, T))
				continue
			var/d = near ? get_dist(near, T) : 0
			if (d < best)
				best = d
				. = C
			break
		if (. && !near)
			return

/obj/structure/hull_tiller/verb/inspect_ship()
	set category = null
	set name = "Inspect ship"
	set desc = "See her holes, bilge, seams, deck, sails and bottom, and queue the ship's work."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H))
		return
	if (!craft || !craft.ledger)
		to_chat(H, SPAN_WARNING("Commission her at the tiller first."))
		return
	ui_interact(H)

/datum/topic_state/ship_inspect/can_use_topic(src_object, mob/user)
	var/obj/structure/hull_tiller/T = src_object
	if (!istype(T) || !T.craft || !T.craft.ledger || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = T.inspect_distance(user)
	if (best <= SHIP_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= SHIP_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/obj/structure/hull_tiller/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/hull_tiller/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!craft || !craft.ledger)
		return
	var/datum/topic_state/ship_inspect/state = new
	open_panel(user, "Inspect: [craft.name]", 540, 660, ship_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns the Inspect ship window's sections as user sees them.
/obj/structure/hull_tiller/proc/ship_sections(mob/user)
	var/mob/living/human/H = user
	var/datum/hull_ledger/L = craft.ledger
	var/list/duties = L.duties()
	var/list/top = list(panel_row("Shipshape", duties.len ? "No" : "Yes", duties.len ? "warn" : "good"))
	var/datum/vehicle_jobs/ship/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.tiller == src && Q.busy()
	var/list/notes = list("Each button walks you to the spot. Wood, tools, buckets, oakum, cloth and rope are taken from your hands, bags or her deck.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Do all the work I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	var/list/sections = list(panel_section("Condition", notes = notes, rows = top, buttons = buttons))

	var/list/rows = list()
	var/list/holes = hull_holes()
	rows += list(panel_row("Hull", holes.len ? "[holes.len] hole\s let the sea in" : "Whole[L.patches ? ", [L.patches] patch[L.patches == 1 ? "" : "es"]" : ""]", holes.len ? "bad" : "good"))
	for (var/turf/T in holes)
		rows += list(panel_row("Hole at [T.x],[T.y]", "Open to the sea", "bad", list(panel_button("Patch", "job", "patch:[T.x]:[T.y]"))))
	var/wet = L.water >= 1
	rows += list(panel_row("Bilge", wet ? "[round(L.water)] bucketful\s, [hull_depth_name(L.depth())]" : "Dry", L.depth() >= HULL_DEPTH_AWASH ? "bad" : (wet ? "warn" : "good"), wet ? list(panel_button("Bail", "job", "bail")) : null))
	if (L.has_seams())
		rows += list(panel_row("Seams", capitalize(L.seam_name()), L.caulk_due() ? "warn" : "good", L.caulk_due() ? list(panel_button("Caulk", "job", "caulk")) : null))
	if (L.deck_dries())
		rows += list(panel_row("Deck", capitalize(L.deck_name()), L.swab_due() ? "warn" : "good", L.swab_due() ? list(panel_button("Swab", "job", "swab")) : null))
	if (L.fouls())
		rows += list(panel_row("Bottom", L.scrape_due() ? "[capitalize(L.fouling_name())]: lay her in the shallows and scrape along her side with a shovel or knife" : capitalize(L.fouling_name()), L.scrape_due() ? "warn" : "good"))
	sections += list(panel_section("Hull", rows = rows))

	rows = list()
	var/n = 0
	for (var/obj/structure/vehicleparts/movement/sail/M in L.duty_masts())
		n++
		var/list/b = list()
		var/tone = "good"
		if (M.torn)
			b += list(panel_button("Mend sail", "job", "mend_sail:[n]"))
			tone = "bad"
		if (M.splice_due())
			b += list(panel_button("Splice", "job", "splice:[n]"))
			if (tone == "good")
				tone = "warn"
		rows += list(panel_row("Mast [n]", "Sail [M.torn ? "torn" : "whole"], rigging [M.chafe_name()]", tone, b.len ? b : null))
	sections += list(panel_section("Sails and rigging", rows = rows, empty = "No sails worked from her deck."))
	return sections

/obj/structure/hull_tiller/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || !craft || !craft.ledger || inspect_distance(H) > SHIP_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/ship/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (istype(Q))
				Q.stop("you stop working")
		if ("all")
			var/list/jobs = ship_jobs(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is no work here you have the tools and stores for."))
			else
				ship_jobs_for(H).add(jobs)
		if ("job")
			var/list/job = parse_ship_job(params ? params["value"] : null)
			if (job)
				ship_jobs_for(H).add(list(job))
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this ship, making a new one when needed.
/obj/structure/hull_tiller/proc/ship_jobs_for(mob/living/human/H)
	var/datum/vehicle_jobs/ship/Q = H.vehicle_jobs
	if (!istype(Q) || Q.tiller != src || QDELETED(Q))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs/ship(H, null, src)
	return H.vehicle_jobs

/// Returns list(kind, target, null) for the window's job id text, or null when it no longer fits.
/obj/structure/hull_tiller/proc/parse_ship_job(text)
	if (!istext(text) || length(text) > 24 || !craft || !craft.ledger)
		return null
	var/list/parts = splittext(text, ":")
	switch (parts[1])
		if ("patch")
			if (parts.len != 3)
				return null
			var/turf/T = locate(text2num(parts[2]), text2num(parts[3]), z)
			if (!T || !craft.ledger.hole_at(T))
				return null
			return list("patch", T, null)
		if ("bail", "caulk", "swab")
			return parts.len == 1 ? list(parts[1], null, null) : null
		if ("mend_sail", "splice")
			if (parts.len != 2)
				return null
			var/list/masts = craft.ledger.duty_masts()
			var/n = text2num(parts[2])
			if (!n || n < 1 || n > masts.len)
				return null
			return list(parts[1], masts[n], null)
	return null

/// Returns every job of the ship's work H has the tools and stores for now.
/obj/structure/hull_tiller/proc/ship_jobs(mob/living/human/H)
	. = list()
	if (!craft || !craft.ledger)
		return
	var/datum/hull_ledger/L = craft.ledger
	var/list/all = list()
	for (var/turf/T in hull_holes())
		all += list(list("patch", T, null))
	if (L.water >= 1)
		all += list(list("bail", null, null))
	for (var/obj/structure/vehicleparts/movement/sail/M in L.duty_masts())
		if (M.torn)
			all += list(list("mend_sail", M, null))
		if (M.splice_due())
			all += list(list("splice", M, null))
	if (L.caulk_due())
		all += list(list("caulk", null, null))
	if (L.swab_due())
		all += list(list("swab", null, null))
	var/datum/vehicle_jobs/ship/probe = new(H, null, src)
	for (var/list/job in all)
		if (!probe.missing(job))
			. += list(job)
	qdel(probe)

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs/ship
	var/obj/structure/hull_tiller/tiller

/datum/vehicle_jobs/ship/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/hull_tiller/new_tiller)
	..(H, null)
	tiller = new_tiller

/datum/vehicle_jobs/ship/Destroy()
	tiller = null
	return ..()

/datum/vehicle_jobs/ship/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && tiller && !QDELETED(tiller) && tiller.craft && worker.stat == CONSCIOUS)
		if (tiller.inspect_distance(worker) > SHIP_INSPECT_VIEW)
			stop("you have left the ship")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (tiller && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(tiller)
	running = FALSE
	current_label = ""
	if (tiller && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(tiller)

/datum/vehicle_jobs/ship/job_label(list/job)
	var/list/verbs = list("patch" = "patching a hole", "bail" = "bailing her bilge", "caulk" = "caulking her seams", "swab" = "swabbing her deck", "mend_sail" = "mending a sail", "splice" = "splicing the rigging")
	var/atom/A = job[2]
	var/text = verbs[job[1]] || job[1]
	if (A)
		text += " at [A.x],[A.y]"
	return text

/datum/vehicle_jobs/ship/sources()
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
	if (worker.repair_goods)
		. |= worker.repair_goods // planning a repair from the stockpiles (faction_away_repairs.dm)
	var/datum/craft_body/body = tiller ? tiller.body() : null
	if (!body)
		return
	for (var/turf/T in body.cells())
		for (var/obj/item/I in T) // any storey: a hull carries everything on her, whatever deck it is on
			. |= I
		for (var/obj/structure/closet/C in T) // any storey: a hull carries everything on her, whatever deck it is on
			for (var/obj/item/I in C)
				. |= I

/// Returns wood enough for a patch, or null.
/datum/vehicle_jobs/ship/proc/patch_wood()
	for (var/obj/item/stack/material/wood/W in sources())
		if (W.amount >= HULL_PATCH_PLANKS)
			return W
	return null

/// Returns an empty bucket, or null.
/datum/vehicle_jobs/ship/proc/empty_bucket()
	for (var/obj/item/weapon/reagent_containers/glass/bucket/B in sources())
		if (!B.reagents || B.reagents.total_volume <= 0)
			return B
	return null

/// Returns a mop or bucket holding water enough to swab, or null.
/datum/vehicle_jobs/ship/proc/swab_water()
	for (var/obj/item/I in sources())
		if ((istype(I, /obj/item/weapon/mop) || istype(I, /obj/item/weapon/reagent_containers/glass/bucket)) && hull_swab_ready(I))
			return I
	return null

/// Returns cloth enough to mend a sail, or null.
/datum/vehicle_jobs/ship/proc/mend_cloth()
	for (var/obj/item/stack/material/cloth/S in sources())
		if (sail_mend_cloth_ok(S))
			return S
	return null

/// Returns a chisel or hammer to drive oakum home, other than except, or null.
/datum/vehicle_jobs/ship/proc/caulk_tool(obj/item/except)
	return find_item(null, TOOL_CHISEL, except) || find_item(null, TOOL_HAMMER, except)

/datum/vehicle_jobs/ship/missing(list/job)
	var/datum/craft/C = tiller ? tiller.craft : null
	var/datum/hull_ledger/L = C ? C.ledger : null
	if (!L)
		return "her commissioned"
	switch (job[1])
		if ("patch")
			var/turf/T = job[2]
			if (!T || !L.hole_at(T))
				return "nothing to patch"
			var/obj/item/W = patch_wood()
			if (!W)
				return "[HULL_PATCH_PLANKS] pieces of wood"
			if (!find_item(null, TOOL_HAMMER, W))
				return "a hammer"
		if ("bail")
			if (L.water < 1)
				return "nothing to bail"
			var/obj/covers/P = tiller.hull_plank(TRUE)
			if (!P)
				return "nothing to bail"
			if (!empty_bucket())
				return "an empty bucket"
		if ("caulk")
			if (!L.caulk_due())
				return "nothing to caulk"
			if (L.under_way())
				return "her lying still"
			if (L.depth() >= HULL_DEPTH_AWASH)
				return "her bailed below awash"
			var/obj/item/O = find_item(/obj/item/stack/tarred_oakum)
			if (!O)
				return "tarred oakum"
			if (!caulk_tool(O))
				return "a chisel or a hammer"
		if ("swab")
			if (!L.swab_due())
				return "nothing to swab"
			if (!swab_water())
				return "a mop or bucket with water in it"
		if ("mend_sail")
			var/obj/structure/vehicleparts/movement/sail/M = job[2]
			if (!M || QDELETED(M) || !M.torn)
				return "nothing to mend"
			if (!mend_cloth())
				return "two pieces of cloth"
		if ("splice")
			var/obj/structure/vehicleparts/movement/sail/M = job[2]
			if (!M || QDELETED(M) || !M.splice_due())
				return "nothing to splice"
			if (!find_item(/obj/item/stack/material/rope))
				return "a length of rope"
		else
			return "a job the window knows"
	return null

/// Returns a tile of her deck beside hole T to patch it from, or null.
/datum/vehicle_jobs/ship/proc/deck_beside(turf/T)
	var/datum/craft/C = tiller ? tiller.craft : null
	if (!C || !C.body || !C.ledger)
		return null
	var/best = 1000
	for (var/turf/D in orange(1, T))
		if (!C.body.contains(D) || C.ledger.hole_at(D) || D.density)
			continue
		var/d = get_dist(worker, D)
		if (d < best)
			best = d
			. = D

/datum/vehicle_jobs/ship/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	switch (job[1])
		if ("patch")
			var/turf/T = job[2]
			if (!reach_tile(deck_beside(T)))
				to_chat(worker, SPAN_WARNING("You can't get beside the hole at [T.x],[T.y]."))
				return FALSE
			var/obj/item/W = patch_wood()
			if (!ready_hands(W, find_item(null, TOOL_HAMMER, W)))
				return FALSE
			return !!hull_patch(worker, W, T)
		if ("bail", "caulk", "swab")
			var/obj/covers/P = tiller.hull_plank(job[1] == "bail", worker)
			if (!P || !reach_tile(get_turf(P)))
				to_chat(worker, SPAN_WARNING("You can't get onto her deck."))
				return FALSE
			if (job[1] == "bail")
				var/obj/item/B = empty_bucket()
				return ready_hands(B) && hull_bail(worker, B, P) > 0
			if (job[1] == "swab")
				var/obj/item/S = swab_water()
				return ready_hands(S) && hull_swab(worker, S, P)
			var/obj/item/O = find_item(/obj/item/stack/tarred_oakum)
			return ready_hands(O, caulk_tool(O)) && hull_caulk(worker, O, P) > 0
		if ("mend_sail", "splice")
			var/obj/structure/vehicleparts/movement/sail/M = job[2]
			if (!reach(M))
				to_chat(worker, SPAN_WARNING("You can't reach the mast."))
				return FALSE
			var/obj/item/I = job[1] == "splice" ? find_item(/obj/item/stack/material/rope) : mend_cloth()
			if (!ready_hands(I))
				return FALSE
			M.attackby(I, worker)
			return TRUE
	return FALSE

#undef SHIP_INSPECT_REACH
#undef SHIP_INSPECT_VIEW
