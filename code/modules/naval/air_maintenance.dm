// ============================================================
// Airship maintenance (docs/vehicle-maintenance.md, part 6)
// ------------------------------------------------------------
// Airships join the part model the cars and planes use, by hand and with no
// workshop:
//
// - Deck: each tile of deck has a condition. Shots from the ground that thud
//   into it and branches that whip up through it wear it. A worn tile shows
//   scuffs and splinters; at nothing it is holed: shots come up through it
//   twice as often, and she will not lift off with a holed deck. A bundle of
//   the deck's own planks (or frame) mends it, on the ground or held in
//   place at her helm.
// - Airscrews: an engine running aboard an airship drives her through its
//   airscrew. It wears slowly with use (about forty hours of flying) and is
//   chipped by shots that hit that tile. Worn, it pushes four fifths;
//   failing, half; broken, nothing. A propeller (the planes' spare blades)
//   swaps it with a wrench in the other hand, with the engine stopped and
//   the ship on the ground or held in place.
// - Gas cells keep their own rules (air_hull.dm): cloth patches holes, a
//   wrench takes a burnt cell down.
//
// The "Inspect airship" verb on her helm opens one window with her lift,
// cells, engines and deck, and a button for each job. Like the Inspect
// vehicle window, a button walks you to the part, takes the tools and spares
// from your hands, bags or her deck, and does the same hand job with the same
// timer. Patching cells and mending the deck can be done aloft while she
// holds position.
// ============================================================

#define AIR_DECK_FULL 100
#define AIR_DECK_WORN 60
#define AIR_DECK_MEND 50
#define AIR_DECK_MEND_TIME 30
#define AIR_DECK_TREE_WEAR 10
#define AIRSCREW_FULL 100
#define AIRSCREW_WORN 60
#define AIRSCREW_FAILING 25
// About forty hours of flying: 0.0007 a second, a hop every VESSEL_HOP_INTERVAL.
#define AIRSCREW_WEAR_PER_HOP (0.0007 * VESSEL_HOP_INTERVAL / 10)
#define AIRSCREW_HIT_CHANCE 25
#define AIRSCREW_HIT_WEAR 25
#define AIRSCREW_SWAP_TIME 80
#define AIRSHIP_INSPECT_REACH 1
#define AIRSHIP_INSPECT_VIEW 6

// ------------------------------------------------------------ the deck

/obj/covers/airship_deck/var/deck_condition = AIR_DECK_FULL
/obj/covers/airship_deck/var/tmp/image/deck_wear_image = null

/// Returns "holed", "worn" or "" for this deck tile's condition.
/obj/covers/airship_deck/proc/deck_state()
	if (deck_condition <= 0)
		return "holed"
	if (deck_condition < AIR_DECK_WORN)
		return "worn"
	return ""

/// Wears this deck tile by amount, holing it at nothing.
/obj/covers/airship_deck/proc/wear_deck(amount)
	if (deck_condition <= 0 || amount <= 0)
		return
	deck_condition = max(0, deck_condition - amount)
	if (deck_condition <= 0)
		visible_message(SPAN_DANGER("\The [src] splinters through: it is holed."))
	refresh_deck_wear()

/// Redraws the scuffed or holed marks over this deck tile.
/obj/covers/airship_deck/proc/refresh_deck_wear()
	if (deck_wear_image)
		overlays -= deck_wear_image
		deck_wear_image = null
	var/state = deck_state()
	if (state)
		deck_wear_image = image(icon = 'icons/obj/vehicles/vehicle_maintenance.dmi', icon_state = "air_deck_[state]", layer = layer + 0.01)
		overlays += deck_wear_image

/obj/covers/airship_deck/update_icon()
	..()
	refresh_deck_wear()

/obj/covers/airship_deck/after_load()
	..()
	refresh_deck_wear()

/obj/covers/airship_deck/examine(mob/user)
	..()
	var/state = deck_state()
	if (state == "holed")
		to_chat(user, SPAN_DANGER("It is holed through. Mend it with [mend_name()] before she lifts off."))
	else if (state == "worn")
		to_chat(user, SPAN_WARNING("It is scuffed and splintered ([round(deck_condition)]%). [capitalize(mend_name())] mends it."))

/// Returns the planks or frame type that mends this deck tile.
/obj/covers/airship_deck/proc/mend_type()
	if (istype(src, /obj/covers/airship_deck/steel))
		return /obj/item/airship_planks/steel
	if (istype(src, /obj/covers/airship_deck/aluminium))
		return /obj/item/airship_planks/aluminium
	return /obj/item/airship_planks

/// Returns the name of what mends this deck tile.
/obj/covers/airship_deck/proc/mend_name()
	var/obj/item/I = mend_type()
	return "a bundle of [initial(I.name)]"

/// Returns why user cannot mend this deck tile now, or null.
/obj/covers/airship_deck/proc/deck_mend_refusal(mob/user)
	if (deck_condition >= AIR_DECK_FULL)
		return "\The [src] needs no mending."
	var/datum/craft/C = craft_at(get_turf(src))
	if (C && !C.anchored)
		return "Hold the airship in place at her helm before mending her deck."
	return null

/obj/covers/airship_deck/attackby(obj/item/W, mob/user)
	if (W && W.type == mend_type() && deck_condition < AIR_DECK_FULL)
		var/why = deck_mend_refusal(user)
		if (why)
			to_chat(user, SPAN_WARNING(why))
			return TRUE
		to_chat(user, SPAN_NOTICE("You start lashing new planks into \the [src]..."))
		if (!do_after(user, AIR_DECK_MEND_TIME, src) || QDELETED(src) || QDELETED(W) || deck_mend_refusal(user))
			return TRUE
		qdel(W)
		deck_condition = min(AIR_DECK_FULL, deck_condition + AIR_DECK_MEND)
		refresh_deck_wear()
		to_chat(user, SPAN_NOTICE(deck_condition >= AIR_DECK_FULL ? "\The [src] is sound again." : "You mend \the [src] to [round(deck_condition)]%."))
		return TRUE
	return ..()

/// Returns the chance a shot from below hits someone standing on deck tile D.
/proc/air_deck_crew_hit_chance(turf/D, base)
	var/obj/covers/airship_deck/K = locate() in D
	return (K && K.deck_condition <= 0) ? base * 2 : base

/// Wears the deck tile on D from a shot that thudded into it.
/proc/air_deck_shot(turf/D)
	var/obj/covers/airship_deck/K = locate() in D
	if (K)
		K.wear_deck(rand(15, 30))

/// Wears the deck tile on D where branches whipped up through it.
/proc/air_deck_torn(turf/D)
	var/obj/covers/airship_deck/K = locate() in D
	if (K)
		K.wear_deck(AIR_DECK_TREE_WEAR)

/// Returns the airship's deck tiles that are holed through.
/datum/craft_body/built/air/proc/holed_decks()
	. = list()
	for (var/turf/T in cells())
		var/obj/covers/airship_deck/K = locate() in T
		if (K && K.deck_condition <= 0)
			. += K

/// Returns why holed deck stops her lifting off, or null.
/datum/craft_body/built/air/proc/holed_deck_refusal()
	var/list/holed = holed_decks()
	if (!holed.len)
		return null
	var/obj/covers/airship_deck/K = holed[1]
	return "her deck is holed at [K.x],[K.y][holed.len > 1 ? " and [holed.len - 1] more place\s" : ""]: mend it first"

// ------------------------------------------------------------ airscrews

/obj/structure/engine/var/airscrew_condition = AIRSCREW_FULL

/// Returns the airship this engine stands on the deck of, or null.
/obj/structure/engine/proc/air_craft()
	if (!isturf(loc))
		return null
	var/datum/craft/air/C = craft_at(loc)
	return istype(C) ? C : null

/// Returns how much of its power this engine's airscrew turns into push.
/obj/structure/engine/proc/airscrew_factor()
	if (airscrew_condition <= 0)
		return 0
	if (airscrew_condition < AIRSCREW_FAILING)
		return 0.5
	if (airscrew_condition < AIRSCREW_WORN)
		return 0.8
	return 1

/// Wears this engine's airscrew by amount, shattering it at nothing.
/obj/structure/engine/proc/wear_airscrew(amount)
	if (airscrew_condition <= 0 || amount <= 0)
		return
	airscrew_condition = max(0, airscrew_condition - amount)
	if (airscrew_condition <= 0)
		visible_message(SPAN_DANGER("The airscrew of \the [src] shatters! It drives nothing until a new propeller is fitted."))
		playsound(get_turf(src), 'sound/effects/bang.ogg', 40, TRUE)

/// Tells user how the airscrew is, when the engine stands on an airship.
/obj/structure/engine/proc/airscrew_examine(mob/user)
	if (!air_craft() || airscrew_condition >= AIRSCREW_FULL)
		return
	if (airscrew_condition <= 0)
		to_chat(user, SPAN_DANGER("Its airscrew is shattered. Swap in a propeller with a wrench in your other hand."))
	else
		to_chat(user, SPAN_WARNING("Its airscrew is [vehicle_part_band(airscrew_condition)] ([round(airscrew_condition)]%) and pushes [round(airscrew_factor() * 100)]%."))

/// Returns why user cannot swap this engine's airscrew for blades B now, or null.
/obj/structure/engine/proc/airscrew_swap_refusal(obj/item/aircraft_blades/B, mob/living/user)
	var/datum/craft/air/C = air_craft()
	if (!C)
		return "Only an engine aboard an airship drives an airscrew."
	if (!istype(B) || B.blade_kind != "propeller")
		return "An airship's engine takes a propeller."
	if (on)
		return "Stop \the [src] first."
	if (!C.anchored)
		return "Hold the airship in place at her helm first."
	var/obj/item/other = user ? user.get_inactive_hand() : null
	if (!other || !is_tool(other, TOOL_WRENCH))
		return "Hold a wrench in your other hand."
	return null

/// User swaps this engine's airscrew for blades B. Returns TRUE when done.
/obj/structure/engine/proc/swap_airscrew_by(obj/item/aircraft_blades/B, mob/living/user)
	var/why = airscrew_swap_refusal(B, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	to_chat(user, SPAN_NOTICE("You start unbolting the airscrew of \the [src]..."))
	if (!do_after(user, AIRSCREW_SWAP_TIME, src) || QDELETED(B) || airscrew_swap_refusal(B, user))
		return FALSE
	var/old = airscrew_condition
	airscrew_condition = B.condition
	qdel(B)
	if (old > 0)
		var/obj/item/aircraft_blades/O = new(get_turf(user))
		O.condition = old
	user.visible_message(SPAN_NOTICE("[user] bolts a new airscrew onto \the [src]."), SPAN_NOTICE("You bolt the new airscrew onto \the [src][old > 0 ? " and set the old one down" : ""]."))
	return TRUE

/// Handles W used on this engine for its airscrew. Returns TRUE when handled.
/obj/structure/engine/proc/airscrew_attackby(obj/item/W, mob/living/user)
	if (!istype(W, /obj/item/aircraft_blades) || !air_craft())
		return FALSE
	swap_airscrew_by(W, user)
	return TRUE

/// Returns the share of this engine's power that drives the craft it stands on.
/obj/structure/engine/proc/craft_push_factor(datum/craft/C)
	return istype(C, /datum/craft/air) ? airscrew_factor() : 1

/// Wears the airscrew for one hop under way, when this engine drives an airship.
/obj/structure/engine/proc/craft_hop_wear(datum/craft/C)
	if (istype(C, /datum/craft/air))
		wear_airscrew(AIRSCREW_WEAR_PER_HOP)

/// A shot from below that hits an engine's tile on hull B may chip its airscrew. Returns TRUE when it did.
/proc/air_airscrew_shot(turf/D, obj/item/projectile/P, datum/craft_body/B)
	var/obj/structure/engine/E = null
	for (var/obj/structure/engine/aboard in D) // any storey: cargo_rides() leaves out what is not aboard
		if (B.cargo_rides(aboard))
			E = aboard
			break
	if (!E || E.airscrew_condition <= 0 || !prob(AIRSCREW_HIT_CHANCE))
		return FALSE
	E.visible_message(SPAN_DANGER("\The [P] clangs off the airscrew of \the [E]!"))
	E.wear_airscrew(AIRSCREW_HIT_WEAR)
	return TRUE

// ------------------------------------------------------------ crossing regions

/// Returns list(dx, dy, deck condition, airscrew condition or null) for each worn tile of B, from x, y.
/proc/airship_voyage_pack_wear(datum/craft_body/built/air/B, x, y)
	. = list()
	for (var/turf/T in B.cells())
		var/obj/covers/airship_deck/K = locate() in T
		var/deck = K ? K.deck_condition : AIR_DECK_FULL
		var/screw = null
		for (var/obj/structure/engine/E in T) // any storey: cargo_rides() leaves out what is not aboard
			if (E.loc == T && E.airscrew_condition < AIRSCREW_FULL && B.cargo_rides(E))
				screw = E.airscrew_condition
				break
		if (deck < AIR_DECK_FULL || !isnull(screw))
			. += list(list(T.x - x, T.y - y, deck, screw))

/// Returns TRUE when L is a valid list of packed wear entries.
/proc/airship_voyage_wear_ok(list/L)
	if (!islist(L) || L.len > AIR_DRAUGHT_MAX_DECK)
		return FALSE
	for (var/E in L)
		if (!islist(E))
			return FALSE
		var/list/W = E
		if (W.len != 4 || !airship_voyage_offset_ok(list(W[1], W[2])) || !isnum(W[3]) || W[3] < 0 || W[3] > AIR_DECK_FULL)
			return FALSE
		if (!isnull(W[4]) && (!isnum(W[4]) || W[4] < 0 || W[4] > AIRSCREW_FULL))
			return FALSE
	return TRUE

/// Puts the packed wear back on the deck tiles and engines in made, around pivot.
/proc/airship_voyage_apply_wear(list/L, turf/pivot, list/made)
	if (!islist(L) || !pivot)
		return
	for (var/list/W in L)
		var/turf/T = locate(pivot.x + W[1], pivot.y + W[2], pivot.z)
		if (!T)
			continue
		for (var/obj/covers/airship_deck/K in T)
			if (K in made)
				K.deck_condition = W[3]
				K.refresh_deck_wear()
		if (!isnull(W[4]))
			for (var/obj/structure/engine/E in T) // any storey: a hull or vehicle carries its whole tile
				if (E in made)
					E.airscrew_condition = W[4]

// ------------------------------------------------------------ the window

/// Returns her gas cells, engines and deck tiles, in deck order.
/obj/structure/airship_helm/proc/airship_parts(kind)
	. = list()
	var/datum/craft_body/built/air/B = body()
	if (!istype(B))
		return
	for (var/turf/T in B.cells())
		switch (kind)
			if ("cell")
				for (var/obj/structure/airship_gas_cell/G in T) // any storey: cargo_rides() leaves out what is not aboard
					if (B.cargo_rides(G))
						. += G
			if ("engine")
				for (var/obj/structure/engine/E in T) // any storey: cargo_rides() leaves out what is not aboard
					if (E.loc == T && B.cargo_rides(E))
						. += E
			if ("deck")
				var/obj/covers/airship_deck/K = locate() in T
				if (K)
					. += K

/// Returns how far user stands from the nearest tile of her deck.
/obj/structure/airship_helm/proc/inspect_distance(mob/user)
	. = 1000
	var/datum/craft_body/built/air/B = body()
	if (!istype(B) || !user || get_turf(user) == null)
		return
	for (var/turf/T in B.cells())
		if (T.z == user.z)
			. = min(., get_dist(user, T))

/obj/structure/airship_helm/verb/inspect_airship()
	set category = null
	set name = "Inspect airship"
	set desc = "See her lift, gas cells, engines and deck, and queue repairs."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || loft_reach_refused(H, src))
		return
	if (!craft)
		to_chat(H, SPAN_WARNING("Commission her at the helm first."))
		return
	ui_interact(H)

/datum/topic_state/airship_inspect/can_use_topic(src_object, mob/user)
	var/obj/structure/airship_helm/A = src_object
	if (!istype(A) || !A.craft || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = A.inspect_distance(user)
	if (best <= AIRSHIP_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= AIRSHIP_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/obj/structure/airship_helm/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/airship_helm/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!craft)
		return
	var/datum/topic_state/airship_inspect/state = new
	open_panel(user, "Inspect: [craft.name]", 520, 640, airship_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns what she still needs before she can lift off; empty when ready.
/obj/structure/airship_helm/proc/lift_needs()
	. = list()
	var/datum/craft_body/built/air/B = body()
	if (!istype(B))
		return
	var/have = B.lift()
	var/need = B.load()
	if (have < need)
		. += "[need - have] more lift"
	for (var/obj/covers/airship_deck/K in B.holed_decks())
		. += "the holed deck at [K.x],[K.y] mended"
	var/list/engines = airship_parts("engine")
	var/driving = 0
	for (var/obj/structure/engine/E in engines)
		if (!E.broken && E.airscrew_factor() > 0)
			driving++
	if (engines.len && !driving)
		. += "an engine with a working airscrew"

/// Returns the Inspect airship window's sections as user sees them.
/obj/structure/airship_helm/proc/airship_sections(mob/user)
	var/mob/living/human/H = user
	var/datum/craft_body/built/air/B = body()
	var/list/sections = list()
	var/list/needs = lift_needs()
	var/list/top = list()
	var/aloft = istype(B) && B.placed() && !B.landed()
	top += list(panel_row(aloft ? "Airworthy" : "Ready to lift off", needs.len ? "No" : "Yes", needs.len ? "warn" : "good"))
	if (needs.len)
		top += list(panel_row("Still needs", english_list(needs), "warn"))
	if (istype(B))
		var/have = B.lift()
		var/need = B.load()
		top += list(panel_row("Lift", "[have] held up, [need] to hold", have >= need ? "good" : "bad"))
	var/datum/vehicle_jobs/airship/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.helm == src && Q.busy()
	var/list/notes = list("Each button walks you to the part. Tools and spares are taken from your hands, bags or her deck. Aloft, hold position at the helm first.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Fix everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	sections += list(panel_section("Condition", notes = notes, rows = top, buttons = buttons))

	var/list/rows = list()
	var/i = 0
	for (var/obj/structure/airship_gas_cell/G in airship_parts("cell"))
		i++
		var/value
		var/tone = "good"
		var/list/b = null
		if (G.burnt)
			value = "Burnt out: take it down with a wrench and hang a new one"
			tone = "bad"
		else if (G.gas_amount <= 0 || !G.gas)
			value = "Empty: fill it with hydrogen or helium"
			tone = "warn"
		else if (G.holes)
			value = "Holed in [G.holes] place\s, lifts [G.lift()] of [G.max_lift]"
			tone = "warn"
			b = list(panel_button("Patch", "job", "patch_cell:[i]"))
		else
			value = "Whole, lifts [G.lift()]"
		rows += list(panel_row("[capitalize(G.name)] [i]", value, tone, b))
	sections += list(panel_section("Gas cells", rows = rows, empty = "No gas cells hung over her deck."))

	rows = list()
	i = 0
	for (var/obj/structure/engine/E in airship_parts("engine"))
		i++
		var/list/b = list()
		var/value = E.broken ? "Broken" : (E.on ? "Running" : "Stopped")
		var/tone = E.broken ? "bad" : "good"
		value += ", airscrew [E.airscrew_condition <= 0 ? "shattered" : "[vehicle_part_band(E.airscrew_condition)] ([round(E.airscrew_condition)]%)"]"
		if (E.airscrew_condition < AIRSCREW_WORN)
			tone = E.airscrew_condition <= 0 ? "bad" : "warn"
			b += list(panel_button("Swap airscrew", "job", "swap_airscrew:[i]"))
		if (E.broken)
			b += list(panel_button("Repair", "job", "repair_engine:[i]"))
		rows += list(panel_row("[capitalize(E.name)] [i]", value, tone, b.len ? b : null))
	sections += list(panel_section("Engines and airscrews", rows = rows, empty = "No engines aboard: she drifts where the helm can creep her."))

	rows = list()
	var/list/decks = airship_parts("deck")
	var/worn = 0
	var/holed = 0
	i = 0
	for (var/obj/covers/airship_deck/K in decks)
		i++
		var/state = K.deck_state()
		if (!state)
			continue
		if (state == "holed")
			holed++
		else
			worn++
		rows += list(panel_row("Deck at [K.x],[K.y]", state == "holed" ? "Holed through" : "Worn ([round(K.deck_condition)]%)", state == "holed" ? "bad" : "warn", list(panel_button("Mend", "job", "mend_deck:[i]"))))
	rows.Insert(1, list(panel_row("Deck", "[decks.len] tile\s[worn ? ", [worn] worn" : ""][holed ? ", [holed] holed" : ""]", holed ? "bad" : (worn ? "warn" : "good"))))
	sections += list(panel_section("Deck", rows = rows))
	return sections

/obj/structure/airship_helm/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || !craft || inspect_distance(H) > AIRSHIP_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/airship/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (Q)
				Q.stop("you stop working")
		if ("all")
			var/list/jobs = airship_jobs(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and parts for."))
			else
				airship_jobs_for(H).add(jobs)
		if ("job")
			var/list/job = parse_airship_job(params ? params["value"] : null)
			if (job)
				airship_jobs_for(H).add(list(job))
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this airship, making a new one when needed.
/obj/structure/airship_helm/proc/airship_jobs_for(mob/living/human/H)
	var/datum/vehicle_jobs/airship/Q = H.vehicle_jobs
	if (!istype(Q) || Q.helm != src || QDELETED(Q))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs/airship(H, null, src)
	return H.vehicle_jobs

/// Returns list(kind, target, null) for the window's job id text, or null when it no longer fits.
/obj/structure/airship_helm/proc/parse_airship_job(text)
	if (!istext(text))
		return null
	var/list/parts = splittext(text, ":")
	if (parts.len != 2)
		return null
	var/list/kinds = list("patch_cell" = "cell", "swap_airscrew" = "engine", "repair_engine" = "engine", "mend_deck" = "deck")
	var/kind = kinds[parts[1]]
	if (!kind)
		return null
	var/list/L = airship_parts(kind)
	var/n = text2num(parts[2])
	if (!n || n < 1 || n > L.len)
		return null
	return list(parts[1], L[n], null)

/// Returns every repair H has the tools and parts for now.
/obj/structure/airship_helm/proc/airship_jobs(mob/living/human/H)
	. = list()
	var/datum/vehicle_jobs/airship/probe = new(H, null, src)
	for (var/obj/structure/airship_gas_cell/G in airship_parts("cell"))
		if (!G.burnt)
			for (var/n = 1 to G.holes)
				. += list(list("patch_cell", G, null))
	for (var/obj/structure/engine/E in airship_parts("engine"))
		if (E.broken)
			. += list(list("repair_engine", E, null))
		if (E.airscrew_condition < AIRSCREW_WORN)
			. += list(list("swap_airscrew", E, null))
	for (var/obj/covers/airship_deck/K in airship_parts("deck"))
		if (K.deck_condition < AIR_DECK_WORN)
			. += list(list("mend_deck", K, null))
	var/list/doable = list()
	for (var/list/job in .)
		if (!probe.missing(job))
			doable += list(job)
	qdel(probe)
	return doable

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs/airship
	var/obj/structure/airship_helm/helm

/datum/vehicle_jobs/airship/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/airship_helm/new_helm)
	..(H, null)
	helm = new_helm

/datum/vehicle_jobs/airship/Destroy()
	helm = null
	return ..()

/datum/vehicle_jobs/airship/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && helm && !QDELETED(helm) && helm.craft && worker.stat == CONSCIOUS)
		if (helm.inspect_distance(worker) > AIRSHIP_INSPECT_VIEW)
			stop("you have left the airship")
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

/datum/vehicle_jobs/airship/job_label(list/job)
	var/list/verbs = list("patch_cell" = "patching a gas cell", "swap_airscrew" = "swapping an airscrew", "repair_engine" = "repairing an engine", "mend_deck" = "mending the deck")
	var/atom/A = job[2]
	var/text = verbs[job[1]] || replacetext(job[1], "_", " ")
	if (A && isturf(A.loc))
		text += " at [A.x],[A.y]"
	return text

/datum/vehicle_jobs/airship/sources()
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
	var/datum/craft_body/built/air/body = helm ? helm.body() : null
	if (!istype(body))
		return
	for (var/turf/T in body.cells())
		for (var/obj/item/I in T) // any storey: cargo_rides() leaves out what is not aboard
			if (body.cargo_rides(I))
				. |= I
		for (var/obj/structure/closet/C in T) // any storey: cargo_rides() leaves out what is not aboard
			if (!body.cargo_rides(C))
				continue
			for (var/obj/item/I in C)
				. |= I

/// Returns the best propeller the worker can reach that is better than condition, or null.
/datum/vehicle_jobs/airship/proc/spare_airscrew(condition)
	var/obj/item/aircraft_blades/best = null
	for (var/obj/item/aircraft_blades/B in sources())
		if (B.blade_kind == "propeller" && B.condition > condition && (!best || B.condition > best.condition))
			best = B
	return best

/// Returns the first patch the worker can reach for gas cell G, or null.
/datum/vehicle_jobs/airship/proc/cell_patch(obj/structure/airship_gas_cell/G)
	for (var/obj/item/I in sources())
		if (is_type_in_list(I, G.patches))
			return I
	return null

/datum/vehicle_jobs/airship/missing(list/job)
	var/atom/target = job[2]
	if (!target || QDELETED(target))
		return "the part is gone"
	var/datum/craft/air/C = helm ? helm.craft : null
	switch (job[1])
		if ("patch_cell")
			var/obj/structure/airship_gas_cell/G = target
			if (G.burnt || !G.holes)
				return "nothing to patch"
			if (!cell_patch(G))
				return "[G.patch_text] to patch it with"
		if ("mend_deck")
			var/obj/covers/airship_deck/K = target
			if (K.deck_condition >= AIR_DECK_FULL)
				return "nothing to mend"
			if (C && !C.anchored)
				return "her held in place at the helm"
			if (!find_item(K.mend_type()))
				return K.mend_name()
		if ("swap_airscrew")
			var/obj/structure/engine/E = target
			if (E.on)
				return "the engine stopped"
			if (C && !C.anchored)
				return "her held in place at the helm"
			var/obj/item/B = spare_airscrew(E.airscrew_condition)
			if (!B)
				return "a propeller"
			if (!find_item(null, TOOL_WRENCH, B))
				return "a wrench"
		if ("repair_engine")
			var/obj/structure/engine/E = target
			if (!E.broken)
				return "nothing to repair"
			if (!find_item(null, TOOL_WELDER))
				return "a welder"
	return null

/datum/vehicle_jobs/airship/do_job(list/job)
	var/lack = missing(job)
	if (lack)
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [lack]."))
		return FALSE
	var/atom/target = job[2]
	if (!reach(target))
		to_chat(worker, SPAN_WARNING("You can't reach the part for [job_label(job)]."))
		return FALSE
	var/obj/item/main = null
	var/obj/item/other = null
	switch (job[1])
		if ("patch_cell")
			main = cell_patch(target)
		if ("mend_deck")
			var/obj/covers/airship_deck/K = target
			main = find_item(K.mend_type())
		if ("swap_airscrew")
			var/obj/structure/engine/E = target
			main = spare_airscrew(E.airscrew_condition)
			other = find_item(null, TOOL_WRENCH, main)
		if ("repair_engine")
			main = find_item(null, TOOL_WELDER)
	if (!ready_hands(main, other))
		return FALSE
	target.attackby(main, worker)
	return TRUE

#undef AIR_DECK_FULL
#undef AIR_DECK_WORN
#undef AIR_DECK_MEND
#undef AIR_DECK_MEND_TIME
#undef AIR_DECK_TREE_WEAR
#undef AIRSCREW_FULL
#undef AIRSCREW_WORN
#undef AIRSCREW_FAILING
#undef AIRSCREW_WEAR_PER_HOP
#undef AIRSCREW_HIT_CHANCE
#undef AIRSCREW_HIT_WEAR
#undef AIRSCREW_SWAP_TIME
#undef AIRSHIP_INSPECT_REACH
#undef AIRSHIP_INSPECT_VIEW
