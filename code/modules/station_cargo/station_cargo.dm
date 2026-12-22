// ============================================================
// Station cargo (Station Crew plan, wave 2)
// ------------------------------------------------------------
// The station has one budget. Anyone can ask for a crate at an order console;
// someone whose badge carries cargo access approves it, which pays for it
// from the budget. An uncrewed freighter calls at the cargo pads a few
// minutes after the first approved order (or when cargo calls it): it leaves
// a crate on a pad for each order and takes away everything loose on the
// pads, paying for what it can sell.
//
// Nothing ticks: the freighter is one timer, set only while it has a reason to
// come. Packs are a table (station_cargo_pack_table) so a map or mode can add
// its own; maps add sale values through /obj/map_metadata/proc/cargo_sale_bonus.
// ============================================================

#define CARGO_START_BUDGET 3000
#define CARGO_FREIGHTER_DELAY 3000 // deciseconds from the first order to the freighter
#define CARGO_FREIGHTER_LEAD (60 SECONDS) // before that it comes into sight
#define CARGO_FREIGHTER_LATE (90 SECONDS) // it waits this long past its time for the way in to clear
#define CARGO_PORT_RANGE 14 // tiles from a pad to the docking port it flies in to
#define CARGO_EMPTY_CRATE 50 // credits for an empty crate sent back
#define CARGO_SHEET_VALUE 2 // credits per sheet of building material
#define CARGO_MAX_REQUESTS 30

/datum/cargo_pack
	var/id
	var/name
	var/category
	var/cost = 0
	var/list/contents // type = count (a stack's count is its amount)
	var/tier = 0 // research tier it needs (station_science.dm)

/datum/cargo_pack/New(id, name, category, cost, list/contents, tier = 0)
	src.id = id
	src.name = name
	src.category = category
	src.cost = cost
	src.contents = contents
	src.tier = tier

/// Fills crate C with this pack's goods.
/datum/cargo_pack/proc/pack_into(obj/structure/closet/crate/C)
	for (var/path in contents)
		var/count = contents[path]
		if (ispath(path, /obj/item/stack))
			var/obj/item/stack/S = new path(C)
			S.amount = count
			S.update_icon()
			continue
		for (var/i in 1 to count)
			new path(C)

/// Returns the crate packs on sale, id = pack. Built once.
/proc/station_cargo_packs()
	var/static/list/packs
	if (!packs)
		packs = list()
		for (var/list/row in station_cargo_pack_table())
			var/datum/cargo_pack/P = new(row[1], row[2], row[3], row[4], row[5], row.len >= 6 ? row[6] : 0)
			packs[P.id] = P
	return packs

/// Returns the pack rows: id, name, category, cost, contents, and the research tier it needs when it needs one.
/proc/station_cargo_pack_table()
	return list(
		list("air", "Emergency air", "Life support", 300, list(/obj/item/pressure_tank = 2, /obj/item/sorbent_cartridge = 2)),
		list("suits", "Pressure suits", "Life support", 800, list(/obj/item/clothing/suit/pressure_suit = 2, /obj/item/clothing/head/pressure_helmet = 2, /obj/item/pressure_suit_patch = 2)),
		list("steel", "Steel sheets", "Engineering", 400, list(/obj/item/stack/material/steel = 50)),
		list("glass", "Glass sheets", "Engineering", 300, list(/obj/item/stack/material/glass = 50)),
		list("rods", "Metal rods", "Engineering", 200, list(/obj/item/stack/rods = 50)),
		list("cable", "Cable coils", "Engineering", 150, list(/obj/item/stack/cable_coil = 3)),
		list("tools", "Tools", "Engineering", 250, list(/obj/item/weapon/storage/toolbox/mechanical = 2, /obj/item/weapon/weldingtool = 2)),
		list("fuel_salt", "Reactor fuel salt", "Engineering", 2000, list(/obj/item/reactor_fuel_element/fuel_salt = 1)),
		list("thorium_salt", "Thorium salt", "Engineering", 600, list(/obj/item/thorium_salt = 1)),
		list("medical", "Medical kits", "Medical", 500, list(/obj/item/weapon/storage/firstaid = 2, /obj/item/weapon/storage/firstaid/adv = 1)),
		list("security", "Restraints", "Security", 400, list(/obj/item/weapon/handcuffs = 4, /obj/item/weapon/melee/nightbaton = 2)),
		list("lights", "Flashlights", "Service", 100, list(/obj/item/flashlight = 4)),
		list("advanced_medical", "Advanced medical kits", "Medical", 900, list(/obj/item/weapon/storage/firstaid/adv = 3), 1),
		list("radiators", "Radiator panels", "Engineering", 900, list(/obj/structure/heat_radiator/unbolted = 2), 1),
		list("thorium_bulk", "Thorium salt, bulk", "Engineering", 1400, list(/obj/item/thorium_salt = 3), 2),
	)

/// Returns TRUE when a mob is anywhere inside A, so the freighter will not take it.
/proc/cargo_holds_mob(atom/movable/A)
	for (var/atom/movable/M in A)
		if (ismob(M) || cargo_holds_mob(M))
			return TRUE
	return FALSE

/datum/cargo_request
	var/datum/cargo_pack/pack
	var/requested_by
	var/reason
	var/approved_by

/datum/station_cargo
	var/budget = CARGO_START_BUDGET
	var/list/requests = list() // waiting for approval
	var/list/approved = list() // paid for, waiting for the freighter
	var/list/pads = list()
	var/list/displays = list()
	var/freighter_timer
	var/freighter_due = 0 // world.time it calls
	var/tmp/datum/weakref/freighter_craft // the freighter flying in, where one can
	var/list/log = list() // the last few lines of what happened

/// Returns the station's cargo office, made on first use.
/proc/station_cargo()
	var/static/datum/station_cargo/office
	if (!office)
		office = new
	return office

/datum/station_cargo/proc/note(text)
	log += "[text]"
	if (log.len > 10)
		log.Cut(1, 2)

/// Adds a request. Returns why not, or null.
/datum/station_cargo/proc/request(pack_id, requested_by, reason = "")
	var/datum/cargo_pack/P = station_cargo_packs()[pack_id]
	if (!P)
		return "There is no such crate."
	if (P.tier > station_science().tier())
		return "[P.name] needs research tier [P.tier]."
	if (requests.len >= CARGO_MAX_REQUESTS)
		return "The request list is full."
	var/datum/cargo_request/R = new
	R.pack = P
	R.requested_by = requested_by
	R.reason = reason
	requests += R
	note("[requested_by] asked for [P.name].")
	return null

/// Approves request R and pays for it. Returns why not, or null.
/datum/station_cargo/proc/approve(datum/cargo_request/R, approved_by)
	if (!(R in requests))
		return "That request is gone."
	if (budget < R.pack.cost)
		return "The budget is [budget] credits; [R.pack.name] costs [R.pack.cost]."
	budget -= R.pack.cost
	requests -= R
	R.approved_by = approved_by
	approved += R
	note("[approved_by] approved [R.pack.name] for [R.pack.cost] credits.")
	call_freighter()
	refresh_displays()
	return null

/// Turns request R down.
/datum/station_cargo/proc/deny(datum/cargo_request/R, denied_by)
	if (R in requests)
		requests -= R
		note("[denied_by] turned down [R.pack.name].")

/// Sets the freighter on its way unless it is already coming.
/datum/station_cargo/proc/call_freighter()
	if (freighter_timer)
		return FALSE
	freighter_due = world.time + CARGO_FREIGHTER_DELAY
	freighter_timer = addtimer(CALLBACK(src, PROC_REF(freighter_in_sight)), CARGO_FREIGHTER_DELAY - CARGO_FREIGHTER_LEAD, TIMER_STOPPABLE)
	return TRUE

// The freighter flies in to a docking port on the pads' deck
// (space_traffic/space_freighter.dm) and calls when she has docked. With no
// free port near the pads, or when something keeps her out, she calls anyway:
// at the time she was due, or CARGO_FREIGHTER_LATE after it.
/// The freighter comes into sight a minute before she is due.
/datum/station_cargo/proc/freighter_in_sight()
	freighter_timer = null
	var/obj/structure/docking_port/P = freighter_port()
	var/obj/structure/space_freighter/F = P ? space_freighter_send(P, "Cargo freighter", null, CALLBACK(src, PROC_REF(freighter_docked))) : null
	freighter_craft = F ? WEAKREF(F) : null
	if (F)
		note("The freighter is flying in to port [P.approach_label()].")
	freighter_timer = addtimer(CALLBACK(src, PROC_REF(freighter_arrives)), CARGO_FREIGHTER_LEAD + (F ? CARGO_FREIGHTER_LATE : 0), TIMER_STOPPABLE)

/// Stops the freighter's clock while the station's time stands still. Returns what resume_freighter() needs, or null when none is coming.
/datum/station_cargo/proc/pause_freighter()
	if (!freighter_timer)
		return null
	. = list(max(1, timeleft(freighter_timer) || 1), freighter_due - world.time)
	deltimer(freighter_timer)
	freighter_timer = null

/// Has the freighter come on from where pause_freighter() stopped her: left is the time to her next stage, and to when she is due.
/datum/station_cargo/proc/resume_freighter(list/left)
	if (freighter_timer)
		return
	freighter_due = world.time + left[2]
	var/in_sight = left[2] <= CARGO_FREIGHTER_LEAD
	// After a restart nothing flies in any more, so nothing is late.
	var/wait = (in_sight && !freighter_craft?.resolve()) ? max(1, min(left[1], left[2])) : left[1]
	freighter_timer = addtimer(CALLBACK(src, in_sight ? PROC_REF(freighter_arrives) : PROC_REF(freighter_in_sight)), wait, TIMER_STOPPABLE)

/// Called when the freighter has docked: she calls now.
/datum/station_cargo/proc/freighter_docked()
	// Late, it has called without her, and the desk may have sent for the next one.
	if (!freighter_timer || world.time < freighter_due - CARGO_FREIGHTER_LEAD)
		return
	deltimer(freighter_timer)
	freighter_arrives()

/// Returns the free docking port on the pads' storey nearest to a pad, or null. Only a map with open space round its station has one.
/datum/station_cargo/proc/freighter_port()
	if (!open_space_eva())
		return null
	var/best = CARGO_PORT_RANGE + 1
	for (var/obj/structure/cargo_pad/pad in pads)
		if (QDELETED(pad) || !isturf(pad.loc))
			continue
		for (var/obj/structure/docking_port/P in orbit_docking_ports)
			if (QDELETED(P) || !isturf(P.loc) || P.z != pad.z || !same_storey(P, pad) || !P.approach_way() || P.approach_busy())
				continue
			var/dist = get_dist(P, pad)
			if (dist < best)
				best = dist
				. = P

/// Returns the seconds until the freighter calls, or null when it is not coming.
/datum/station_cargo/proc/freighter_eta()
	return freighter_timer ? max(0, round((freighter_due - world.time) / 10)) : null

/// The freighter calls: crates out onto the pads, loose goods on the pads sold.
/datum/station_cargo/proc/freighter_arrives()
	freighter_timer = null
	var/list/live = list()
	for (var/obj/structure/cargo_pad/P in pads)
		if (!QDELETED(P) && isturf(P.loc))
			live += P
	if (!live.len)
		note("The freighter found no cargo pad and turned back.")
		if (approved.len)
			call_freighter()
		return
	var/earned = 0
	var/sold = 0
	for (var/obj/structure/cargo_pad/P in live)
		for (var/atom/movable/A in storey_contents(P.loc, P))
			if (A == P || A.anchored || ismob(A) || istype(A, /obj/effect) || cargo_holds_mob(A))
				continue
			var/value = cargo_sale_value(A)
			if (value <= 0)
				continue
			earned += value
			sold++
			qdel(A)
	var/i = 0
	for (var/datum/cargo_request/R in approved)
		var/obj/structure/cargo_pad/P = live[(i++ % live.len) + 1]
		var/obj/structure/closet/crate/C = new(P.loc)
		C.name = "[R.pack.name] crate"
		R.pack.pack_into(C)
		P.flick_active()
	if (approved.len)
		note("The freighter left [approved.len] crate\s.")
	approved.Cut()
	if (sold)
		budget += earned
		note("The freighter bought [sold] thing\s for [earned] credits.")
	for (var/obj/structure/cargo_pad/P in live)
		P.visible_message(SPAN_NOTICE("The freighter's arm swings over \the [P] and pulls back."))
	refresh_displays()

/// Returns the credits the freighter pays for A, and for what is inside it.
/proc/cargo_sale_value(atom/movable/A)
	. = 0
	if (istype(A, /obj/structure/closet/crate))
		. += CARGO_EMPTY_CRATE
	else if (istype(A, /obj/item/stack/material))
		var/obj/item/stack/S = A
		. += S.amount * CARGO_SHEET_VALUE
	if (istype(map))
		. += map.cargo_sale_bonus(A)
	for (var/atom/movable/inside in A)
		if (!ismob(inside))
			. += cargo_sale_value(inside)

/// Hook: credits more that the freighter pays for A on this map. The station goal (station_events.dm) adds its goods here.
/obj/map_metadata/proc/cargo_sale_bonus(atom/movable/A)
	var/datum/station_goal/G = station_events().goal
	return G ? G.sold(A) : 0

/datum/station_cargo/proc/refresh_displays()
	for (var/obj/structure/budget_display/D in displays)
		D.update_icon()

//////////////////////////////////////////////////////////////////////////////
// Pads, consoles and budget displays

/obj/structure/cargo_pad
	name = "cargo pad"
	desc = "A clamped steel plate where the station's freighter sets down crates and picks up the saleable goods left on it."
	icon = 'icons/obj/structures/station_cargo.dmi'
	icon_state = "cargo_pad"
	anchored = TRUE
	density = FALSE
	layer = TURF_LAYER + 0.1
	flammable = FALSE

/obj/structure/cargo_pad/New()
	..()
	station_cargo().pads |= src

/obj/structure/cargo_pad/Destroy()
	station_cargo().pads -= src
	return ..()

/// Lights the pad's running lights for a moment.
/obj/structure/cargo_pad/proc/flick_active()
	flick("cargo_pad_active", src)

/obj/structure/budget_display
	name = "budget display"
	desc = "A wall panel showing the station's budget."
	icon = 'icons/obj/structures/station_cargo.dmi'
	icon_state = "budget_display"
	anchored = TRUE
	density = FALSE
	flammable = FALSE

/obj/structure/budget_display/New()
	..()
	station_cargo().displays |= src
	update_icon()

/obj/structure/budget_display/Destroy()
	station_cargo().displays -= src
	return ..()

/obj/structure/budget_display/update_icon()
	var/budget = station_cargo().budget
	var/shown = budget < 1000 ? "[budget]" : "[round(budget / 1000, 0.1)]k"
	maptext = "<span style='font-family: \"Small Fonts\"; font-size: 6px; color: #7CFC9A;'>[shown]</span>"
	maptext_x = 11
	maptext_y = 20
	maptext_width = 14
	maptext_height = 8

/obj/structure/budget_display/examine(mob/user, distance = -1, infix = "", suffix = "")
	..()
	to_chat(user, SPAN_NOTICE("The station has [station_cargo().budget] credits."))

/obj/structure/cargo_console
	name = "order console"
	desc = "A terminal for asking the station's freighter for crates. Anyone may ask; someone with cargo access approves and pays from the budget."
	icon = 'icons/obj/structures/station_cargo.dmi'
	icon_state = "order_console"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	var/list/approve_access = list("cargo")

/obj/structure/cargo_console/attack_hand(mob/living/user)
	if (!istype(user) || user.incapacitated())
		return
	var/datum/station_cargo/office = station_cargo()
	var/eta = office.freighter_eta()
	var/list/actions = list("Ask for a crate", "Check orders")
	if (access_allows(user, approve_access))
		actions += list("Approve requests", "Call the freighter")
	var/choice = player_input(user, "Budget: [office.budget] credits. Freighter: [isnull(eta) ? "not called" : "due in [eta] seconds"].", name, null, "anything", actions, TRUE)
	if (!choice || user.incapacitated() || !within_reach(user, src))
		return
	switch (choice)
		if ("Ask for a crate")
			ask_for_crate(user)
		if ("Check orders")
			show_orders(user)
		if ("Approve requests")
			approve_requests(user)
		if ("Call the freighter")
			if (!access_allows(user, approve_access))
				return
			to_chat(user, office.call_freighter() ? SPAN_NOTICE("The freighter is on its way.") : SPAN_NOTICE("The freighter is already coming."))

/obj/structure/cargo_console/proc/ask_for_crate(mob/living/user)
	var/list/names = list()
	var/list/packs = station_cargo_packs()
	for (var/id in packs)
		var/datum/cargo_pack/P = packs[id]
		var/locked = P.tier > station_science().tier() ? ", needs research tier [P.tier]" : ""
		names["[P.category]: [P.name] ([P.cost] credits[locked])"] = id
	var/pick = player_input(user, "Which crate?", name, null, "anything", names, TRUE)
	if (!pick || !within_reach(user, src))
		return
	var/reason = player_input(user, "What is it for?", name, "", "text", null, TRUE)
	if (isnull(reason) || !within_reach(user, src))
		return
	var/why = station_cargo().request(names[pick], badge_signature(user), sanitize(reason, 120))
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	flick("order_console_on", src)
	to_chat(user, SPAN_NOTICE("Your request is on the list."))

/obj/structure/cargo_console/proc/approve_requests(mob/living/user)
	var/datum/station_cargo/office = station_cargo()
	if (!office.requests.len)
		to_chat(user, SPAN_NOTICE("No requests are waiting."))
		return
	var/list/names = list()
	for (var/datum/cargo_request/R in office.requests)
		names["[R.pack.name] ([R.pack.cost]) for [R.requested_by][R.reason ? ": [R.reason]" : ""]"] = R
	var/pick = player_input(user, "Budget: [office.budget] credits. Which request?", name, null, "anything", names, TRUE)
	if (!pick || !within_reach(user, src) || !access_allows(user, approve_access))
		return
	var/datum/cargo_request/R = names[pick]
	var/verdict = player_input(user, "[R.pack.name] for [R.pack.cost] credits.", name, null, "anything", list("Approve", "Turn down"), TRUE)
	if (!verdict || !within_reach(user, src) || !access_allows(user, approve_access) || !(R in office.requests))
		return
	if (verdict == "Turn down")
		office.deny(R, badge_signature(user))
		to_chat(user, SPAN_NOTICE("Request turned down."))
		return
	var/why = office.approve(R, badge_signature(user))
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	flick("order_console_ok", src)
	to_chat(user, SPAN_NOTICE("Approved. The freighter brings it on its next call."))

/obj/structure/cargo_console/proc/show_orders(mob/living/user)
	var/datum/station_cargo/office = station_cargo()
	var/list/lines = list("Budget: [office.budget] credits.")
	for (var/datum/cargo_request/R in office.requests)
		lines += "Waiting: [R.pack.name] for [R.requested_by]."
	for (var/datum/cargo_request/R in office.approved)
		lines += "Coming: [R.pack.name], approved by [R.approved_by]."
	lines += office.log
	to_chat(user, SPAN_NOTICE(jointext(lines, "<br>")))

#undef CARGO_START_BUDGET
#undef CARGO_FREIGHTER_DELAY
#undef CARGO_FREIGHTER_LEAD
#undef CARGO_FREIGHTER_LATE
#undef CARGO_PORT_RANGE
#undef CARGO_EMPTY_CRATE
#undef CARGO_SHEET_VALUE
#undef CARGO_MAX_REQUESTS
