// ============================================================
// The sonar station of a built hull (crew submarine plan, wave 2)
// ------------------------------------------------------------
// A board with headphones and a ping key, built on a commissioned hull's deck
// and cabled to power. It works while she is in the sea, on the surface or
// dived, and listens at her depth (periscope depth on the surface).
//
// - Listen (passive): what makes noise in the water around her. Running
//   submarines out to SONAR_LISTEN_RANGE, stopped ones and submersibles
//   closer, and large sea animals moving nearby. Silent: nothing hears her.
// - Ping (active): a pulse that echoes off everything within
//   SONAR_PING_RANGE, sea animals of any size and boats moving or not, and off
//   the rock and the bottom round her at her depth. Every animal within that
//   range hears it (sea_noise, storey_sea_life.dm): it draws hunters in.
//
// Contacts read by bearing, distance and whether they lie above, below or
// level with her. The station's SONAR display page shows the last sweep; the
// menu prints it. Water in its room shorts it (hull_electrics.dm). Nothing
// here is saved apart from the board itself.
// ============================================================

#define SONAR_LISTEN_RANGE 30
#define SONAR_QUIET_RANGE 10
#define SONAR_ANIMAL_LISTEN_RANGE 16
#define SONAR_PING_RANGE 24
#define SONAR_PING_GAP (5 SECONDS)
#define SONAR_LISTEN_TIME (3 SECONDS)

/obj/structure/hull_sonar_station
	name = "sonar station"
	desc = "A submarine's sonar board: headphones on a hydrophone array round her hull, and a key that sends a pulse into the water to hear what it echoes off. Built on a commissioned hull's deck and cabled to power, it listens at her depth."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	flammable = FALSE
	powerneeded = 30
	var/tmp/next_ping = 0
	var/tmp/listening = FALSE
	// The last sweep: list("mode", "time", "storey", "contacts", "echoes").
	var/tmp/list/last_sweep = null

/obj/structure/hull_sonar_station/New()
	..()
	update_icon()

/obj/structure/hull_sonar_station/update_icon()
	overlays.Cut()
	overlays += image(icon = icon, icon_state = "sonar_screen")

/// Returns the hull ledger of the craft this station is aboard, or null.
/obj/structure/hull_sonar_station/proc/ledger()
	var/datum/hull_ledger/L = hull_ledger_at(get_turf(src))
	return (L && L.craft) ? L : null

/// Returns the storey the station listens at: her depth when dived, otherwise just under the surface.
/obj/structure/hull_sonar_station/proc/listen_storey()
	var/datum/hull_ledger/L = ledger()
	return (L && L.dive_storey < 0) ? L.dive_storey : -1

/// Returns why the station cannot work now, or null.
/obj/structure/hull_sonar_station/proc/sonar_refusal()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		return "It serves no hull here. Build it on the deck of a commissioned hull."
	if (!sea_storey_is_water(get_turf(src), listen_storey()) && !sea_dived_holds_storey(get_turf(src), listen_storey()))
		return "There is no deep water under her for the array to hear through."
	if (!hull_breaker_closed())
		return "The board is dead: its breaker has tripped."
	if (!draw_cable_power())
		return "The board is dark. Cable it to a powered grid."
	return null

/// Returns the word for how storey lies from the station's storey here: above, below or level.
/proc/sonar_level_word(storey, here)
	if (storey > here)
		return "above"
	if (storey < here)
		return "below"
	return "level"

/// Returns one contact: what it is, its bearing and distance from here, and whether it lies above, below or level.
/proc/sonar_contact(turf/here, turf/T, storey, here_storey, what, kind)
	return list("what" = what, "kind" = kind, "bearing" = submarine_bearing(here, T), "tiles" = get_dist(here, T), "level" = sonar_level_word(storey, here_storey), "dx" = T.x - here.x, "dy" = T.y - here.y)

/// Returns the contacts around here: boats and sea animals, as sonar_contact lists, nearest first. active: a ping (everything in range); otherwise what is loud enough to hear.
/proc/sonar_contacts(turf/here, here_storey, active, datum/craft/own = null)
	. = list()
	if (!here)
		return
	// Frame-built submarines and built hulls down the water storeys.
	for (var/obj/structure/vehicleparts/axis/ship/submarine/S in sea_dived_hulls)
		if (QDELETED(S) || !S.storey_dived())
			continue
		var/turf/T = S.boat_turf()
		if (!T || T.z != here.z)
			continue
		var/running = S.moving && S.engine && S.engine.on
		var/d = get_dist(here, T)
		if (d > (active ? SONAR_PING_RANGE : (running ? SONAR_LISTEN_RANGE : SONAR_QUIET_RANGE)))
			continue
		. += list(sonar_contact(here, T, S.dive_storey, here_storey, running ? "submarine, screws turning" : "submarine, stopped", "boat"))
	for (var/datum/craft/C in sea_dived_hulls)
		if (C == own || QDELETED(C) || !C.body || !C.sea_dived())
			continue
		var/turf/T = C.body.origin()
		if (!T || T.z != here.z)
			continue
		var/running = C.speed != VESSEL_SPEED_STOP
		if (get_dist(here, T) > (active ? SONAR_PING_RANGE : (running ? SONAR_LISTEN_RANGE : SONAR_QUIET_RANGE)))
			continue
		. += list(sonar_contact(here, T, C.ledger.dive_storey, here_storey, running ? "submarine, under way" : "submarine, stopped", "boat"))
	// A ping also echoes off built hulls lying on the surface.
	if (active)
		for (var/datum/craft/C in crafts)
			if (C == own || QDELETED(C) || !C.body || !C.ledger || C.sea_dived())
				continue
			var/turf/T = C.body.origin()
			if (!T || T.z != here.z || get_dist(here, T) > SONAR_PING_RANGE || !sea_column_water(T))
				continue
			. += list(sonar_contact(here, T, 0, here_storey, C.speed != VESSEL_SPEED_STOP ? "hull on the surface, under way" : "hull on the surface, stopped", "boat"))
	// Submersibles and sea animals near enough to hear or echo.
	for (var/obj/structure/submersible/P in range(active ? SONAR_PING_RANGE : SONAR_QUIET_RANGE, here))
		if (P.submerged())
			. += list(sonar_contact(here, get_turf(P), P.storey_fitting, here_storey, "small submersible", "boat"))
	for (var/mob/living/simple_animal/sea/A in range(active ? SONAR_PING_RANGE : SONAR_ANIMAL_LISTEN_RANGE, here))
		if (A.stat == DEAD)
			continue
		var/storey = storey_of(A)
		if (abs(storey - here_storey) > (active ? 6 : 3))
			continue
		if (!active && A.mob_size < MOB_MEDIUM)
			continue
		var/what = A.mob_size >= MOB_LARGE ? "something very large" : (A.mob_size >= MOB_MEDIUM ? "a large animal" : "small fish")
		. += list(sonar_contact(here, get_turf(A), storey, here_storey, what, "animal"))
	var/list/sorted = list()
	for (var/list/c in .)
		var/i = 1
		while (i <= sorted.len && sorted[i]["tiles"] <= c["tiles"])
			i++
		sorted.Insert(i, list(c))
	. = sorted

/// Returns the echoes off rock and the bottom round here at storey, by direction: tiles to the rock, or 0 for open water.
/proc/sonar_echoes(turf/here, storey)
	. = list()
	for (var/d in alldirs)
		var/run = sonar_clear_run(here, d, SONAR_PING_RANGE, storey)
		.[dir2text(d)] = run >= SONAR_PING_RANGE ? 0 : run + 1

/// Listens for user over a few seconds. Returns why it heard nothing, or null.
/obj/structure/hull_sonar_station/proc/listen(mob/user)
	var/why = sonar_refusal()
	if (why)
		return why
	if (listening)
		return "Someone is already on the headphones."
	listening = TRUE
	if (user)
		user.visible_message(SPAN_NOTICE("[user] puts on the sonar headphones and listens."), SPAN_NOTICE("You put on the headphones and listen to the sea..."))
	var/ok = !user || do_after(user, SONAR_LISTEN_TIME, src)
	listening = FALSE
	if (!ok || QDELETED(src))
		return "You take the headphones off."
	why = sonar_refusal()
	if (why)
		return why
	sweep(FALSE)
	if (user)
		report_to(user)
	return null

/// Sends a pulse for user. Returns why it could not, or null.
/obj/structure/hull_sonar_station/proc/ping(mob/user)
	var/why = sonar_refusal()
	if (why)
		return why
	if (world.time < next_ping)
		return "The transducer is still ringing from the last pulse."
	next_ping = world.time + SONAR_PING_GAP
	var/datum/hull_ledger/L = ledger()
	var/turf/here = get_turf(src)
	if (L.craft)
		L.craft.crew_message(SPAN_NOTICE("<b>PING.</b> The sonar pulse rings through the hull."))
	// Everything in the water within range hears it.
	sea_noise(here, SONAR_PING_RANGE, listen_storey())
	sweep(TRUE)
	// A round mode may count the ping (deep_crew.dm).
	if (map)
		map.sonar_pinged(src)
	if (user)
		report_to(user)
	return null

/// Takes one sweep into last_sweep. active: a ping, with echoes.
/obj/structure/hull_sonar_station/proc/sweep(active)
	var/turf/here = get_turf(src)
	var/storey = listen_storey()
	var/datum/hull_ledger/L = ledger()
	last_sweep = list(
		"mode" = active ? "PING" : "LISTEN",
		"time" = world.time,
		"storey" = storey,
		"contacts" = sonar_contacts(here, storey, active, L ? L.craft : null),
		"echoes" = active ? sonar_echoes(here, storey) : null)

/// Returns the last sweep as text lines.
/obj/structure/hull_sonar_station/proc/sweep_lines()
	. = list()
	if (!last_sweep)
		return
	var/list/contacts = last_sweep["contacts"]
	if (!length(contacts))
		. += last_sweep["mode"] == "PING" ? "The pulse comes back from nothing out to [SONAR_PING_RANGE] tiles." : "Only the sea."
	for (var/list/c in contacts)
		. += "[capitalize(c["what"])]: [c["bearing"]], [max(1, c["tiles"])] tile\s, [c["level"] == "level" ? "at our depth" : "[c["level"]] us"]."
	var/list/echoes = last_sweep["echoes"]
	if (echoes)
		var/list/rock = list()
		for (var/d in echoes)
			if (echoes[d])
				rock += "[d] [echoes[d]]"
		. += length(rock) ? "Rock and bottom: [jointext(rock, ", ")] tiles." : "Open water all round at our depth."

/// Prints the last sweep to user.
/obj/structure/hull_sonar_station/proc/report_to(mob/user)
	for (var/line in sweep_lines())
		to_chat(user, SPAN_NOTICE(line))

/obj/structure/hull_sonar_station/examine(mob/user)
	. = ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(user, SPAN_NOTICE("It serves no hull here. Build it on the deck of a commissioned hull."))
		return
	to_chat(user, SPAN_NOTICE("Aboard the [L.craft.name]. Listening hears running submarines out to [SONAR_LISTEN_RANGE] tiles; a ping echoes off everything within [SONAR_PING_RANGE], and everything in the water hears it."))
	to_chat(user, SPAN_NOTICE(powersource ? "It is cabled to a power grid." : "Run a cable to it to power it."))
	var/breaker = hull_breaker_text()
	if (breaker)
		to_chat(user, SPAN_WARNING(breaker))

/obj/structure/hull_sonar_station/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	return ..()

/obj/structure/hull_sonar_station/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || !within_reach(H, src))
		return ..()
	var/datum/hull_ledger/L = ledger()
	if (!L)
		to_chat(H, SPAN_WARNING("It serves no hull here. Build it on the deck of a commissioned hull."))
		return
	mfd_context_station_used(H, src)
	var/list/keys = list("Sonar display", "Listen", "Ping", "Set transponder code")
	if (breaker_tripped)
		keys += "Reset the breaker"
	var/choice = WWinput(H, "The [L.craft.name]'s sonar.", name, "Cancel", keys + "Cancel")
	if (choice == "Cancel" || !within_reach(H, src) || H.stat != CONSCIOUS || ledger() != L)
		return
	var/why = null
	switch (choice)
		if ("Sonar display")
			why = vehicle_mfd_open(H, src)
		if ("Listen")
			why = listen(H)
		if ("Ping")
			why = ping(H)
		if ("Reset the breaker")
			why = hull_breaker_reset(H)
		if ("Set transponder code")
			var/code = player_input(H, "Acoustic transponder code (1 to 999, 0 for none). Guns set to hold fire on this code will not fire on her.", name, iff_code, "num", null, TRUE)
			if (isnum(code) && within_reach(H, src) && H.stat == CONSCIOUS && !H.incapacitated() && ledger() == L)
				iff_code = clamp(round(code), 0, 999)
				to_chat(H, SPAN_NOTICE("The transponder now answers with [iff_code ? "code [iff_code]" : "no code"]."))
	if (why)
		to_chat(H, SPAN_WARNING(why))

// ---- The SONAR display page ----

/obj/structure/hull_sonar_station/mfd_kind()
	return "hull"

/obj/structure/hull_sonar_station/mfd_pages(mob/user)
	return ledger() ? list("SONAR") : null

/obj/structure/hull_sonar_station/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && ledger() && H.z == z && within_reach(H, src)

/obj/structure/hull_sonar_station/mfd_title(mob/user)
	var/datum/hull_ledger/L = ledger()
	return L ? "[L.craft.name]" : "[name]"

/obj/structure/hull_sonar_station/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	if (page != "SONAR" || !ledger())
		return list()
	var/list/R = list()
	R["refusal"] = sonar_refusal()
	R["storey"] = listen_storey()
	R["listen_range"] = SONAR_LISTEN_RANGE
	R["ping_range"] = SONAR_PING_RANGE
	R["ping_ready"] = world.time >= next_ping
	R["breaker"] = breaker_tripped ? "tripped" : "closed"
	if (last_sweep)
		R["mode"] = last_sweep["mode"]
		R["age"] = round((world.time - last_sweep["time"]) / 10)
		R["contacts"] = last_sweep["contacts"]
		R["echoes"] = last_sweep["echoes"]
	R["controls"] = breaker_tripped ? list("Listen", "Ping", "Reset the breaker") : list("Listen", "Ping")
	return R

/obj/structure/hull_sonar_station/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	var/mob/living/human/H = user
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated())
		return "You cannot work the sonar like this."
	if (order != "control" || page != "SONAR")
		return "The display makes nothing of that."
	switch (value)
		if ("Listen")
			return listen(H)
		if ("Ping")
			return ping(H)
		if ("Reset the breaker")
			return hull_breaker_reset(H)
	return "That key is not on this board."

#undef SONAR_LISTEN_RANGE
#undef SONAR_QUIET_RANGE
#undef SONAR_ANIMAL_LISTEN_RANGE
#undef SONAR_PING_RANGE
#undef SONAR_PING_GAP
#undef SONAR_LISTEN_TIME
