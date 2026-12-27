// Telex: a powered keyboard teleprinter wired to the utility pole line.
//
// An operator types a short message and sends it to one named station on the
// same line, or to every station on it. The receiving machine prints each
// message on its own sheet from the paper it holds; without paper it holds a
// few messages and prints them when paper is loaded. The sender gets an
// answer-back from each machine that took the message.
//
// Nothing ticks and nothing is registered globally: a send walks the pole line
// once (utility_line_stations) and a machine keeps only plain text and numbers.
#define TELEX_NAME_LIMIT 20
#define TELEX_MESSAGE_LIMIT 250
#define TELEX_PAPER_LIMIT 10
#define TELEX_HELD_LIMIT 5
#define TELEX_SEND_COOLDOWN (5 SECONDS)
#define TELEX_PRINT_TIME (2 SECONDS)
#define UTILITY_LINE_POLE_LIMIT 2000
#define TELEX_OTHER_LAND "Another land (radiotelex)"
#define CIV_TELEX_QUEUE_LIMIT 50

// Every station of station_type within two tiles of a pole on the pole line
// that origin is wired to (within two tiles of one of its poles). The walk is
// iterative and bounded, and takes no per-pole cooldown, so it never blocks or
// is blocked by telegraph traffic.
/// Returns the stations of station_type reachable along utility lines from origin.
/proc/utility_line_stations(atom/origin, station_type)
	var/list/found = list()
	if (!origin || !isturf(origin.loc) || !ispath(station_type))
		return found
	var/list/queue = list()
	var/list/visited = list()
	for (var/obj/structure/phoneline/PL in range(2, origin))
		if (!(PL in visited))
			visited[PL] = TRUE
			queue += PL
	var/index = 1
	while (index <= queue.len && index <= UTILITY_LINE_POLE_LIMIT)
		var/obj/structure/phoneline/pole = queue[index]
		index++
		if (QDELETED(pole) || !isturf(pole.loc))
			continue
		var/list/neighbours = list()
		neighbours += locate(pole.x - 3, pole.y, pole.z)
		neighbours += locate(pole.x + 3, pole.y, pole.z)
		neighbours += locate(pole.x, pole.y + 3, pole.z)
		neighbours += locate(pole.x, pole.y - 3, pole.z)
		for (var/turf/T in neighbours)
			for (var/obj/structure/phoneline/next in T) // any storey: poles link over the roofs, whatever storey they stand on
				if (!(next in visited))
					visited[next] = TRUE
					queue += next
		for (var/obj/structure/phoneline/next in range(1, pole))
			if (!(next in visited))
				visited[next] = TRUE
				queue += next
		for (var/atom/station in range(2, pole))
			if (station != origin && istype(station, station_type) && !(station in found))
				found += station
	return found

// Telex machines print in a five-bit teleprinter code: capitals, digits, the
// space and a few punctuation marks. Anything else is dropped.
/// Converts message into telex code text. Returns an empty string for non-text.
/proc/telex_code_text(message)
	if (!istext(message))
		return ""
	var/output = ""
	var/last_space = TRUE
	for (var/i = 1, i <= length(message), i++)
		var/character = text2ascii(message, i)
		switch (character)
			if (97 to 122)
				output += ascii2text(character - 32)
				last_space = FALSE
			if (65 to 90, 48 to 57)
				output += ascii2text(character)
				last_space = FALSE
			if (39, 40, 41, 43, 44, 45, 46, 47, 58, 61, 63)
				output += ascii2text(character)
				last_space = FALSE
			if (32, 9, 10, 13)
				if (!last_space)
					output += " "
				last_space = TRUE
		if (length(output) >= TELEX_MESSAGE_LIMIT)
			break
	return trim(output)

/obj/structure/telex
	name = "telex machine"
	desc = "A keyboard teleprinter wired to the telephone poles. Name the station, load blank paper, power it with an adjacent cable, then type a message to another telex station on the same line."
	icon = 'icons/obj/telex.dmi'
	icon_state = "telex"
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 10
	var/station_name = ""
	var/paper_sheets = 0
	// Messages that arrived with no paper loaded, printed when paper is loaded.
	var/list/held_messages = null
	var/tmp/next_send = 0
	var/tmp/printing_until = 0

/obj/structure/telex/persistence_runtime_var(var_name)
	if (var_name in list("next_send", "printing_until"))
		return TRUE
	return ..()

/obj/structure/telex/examine(mob/user)
	..()
	to_chat(user, "Station: [station_name ? station_name : "unnamed"]. Paper: [paper_sheets] of [TELEX_PAPER_LIMIT] sheets.")
	if (length(held_messages))
		to_chat(user, SPAN_NOTICE("[held_messages.len] message\s waiting for paper."))

/obj/structure/telex/update_icon()
	..()
	if (world.time < printing_until)
		icon_state = "telex_printing"
	else if (paper_sheets > 0)
		icon_state = "telex_paper"
	else
		icon_state = "telex"

/obj/structure/telex/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)

/// Returns the station name of this telex, or UNNAMED.
/obj/structure/telex/proc/telex_station_label()
	return station_name ? station_name : "UNNAMED"

/// Returns TRUE when the telex is anchored and drawing cable power.
/obj/structure/telex/proc/telex_powered()
	return !QDELETED(src) && anchored && isturf(loc) && draw_cable_power()

/// Returns TRUE when H is able and close enough to operate the telex.
/obj/structure/telex/proc/telex_operator_ready(mob/living/human/H)
	return istype(H) && !QDELETED(src) && control_session(H) && !H.incapacitated() && H.can_use_hands() && isturf(H.loc) && H.z == z && within_reach(H, src)

/obj/structure/telex/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/paper))
		load_paper(W, user)
		return
	return ..()

/// Loads the blank paper sheet P into the telex for user. Returns TRUE on success.
/obj/structure/telex/proc/load_paper(obj/item/weapon/paper/P, mob/user)
	if (P.type != /obj/item/weapon/paper || length(P.info) || length(P.stamps) || !isnull(P.document_record))
		to_chat(user, SPAN_WARNING("The telex takes only blank sheets of paper."))
		return FALSE
	if (paper_sheets >= TELEX_PAPER_LIMIT)
		to_chat(user, SPAN_WARNING("The paper holder is full."))
		return FALSE
	user.drop_from_inventory(P)
	qdel(P)
	paper_sheets++
	to_chat(user, SPAN_NOTICE("You load a sheet into \the [src]. It holds [paper_sheets] sheet\s."))
	print_held()
	update_icon()
	return TRUE

/obj/structure/telex/attack_hand(mob/living/human/H)
	if (!telex_operator_ready(H))
		return
	print_held()
	var/choice = player_input(H, "Telex station [telex_station_label()]. Drag an adjacent laid cable onto the machine to power it.", name, null, "anything", list("Send", "Directory", "Name Station", "Cancel"), FALSE)
	if (!telex_operator_ready(H))
		return
	switch (choice)
		if ("Send")
			send_telex(H)
		if ("Directory")
			show_directory(H)
		if ("Name Station")
			name_station(H)

/// Lets H set the telex station name used for answer-back and addressing.
/obj/structure/telex/proc/name_station(mob/living/human/H)
	var/new_name = player_input(H, "Station name for answer-back and addressing (up to [TELEX_NAME_LIMIT] letters or digits):", name, station_name, "text", null, TRUE)
	if (isnull(new_name) || !telex_operator_ready(H))
		return
	new_name = copytext(telex_code_text(new_name), 1, TELEX_NAME_LIMIT + 1)
	if (!length(new_name))
		to_chat(H, SPAN_WARNING("A station name needs at least one letter or digit."))
		return
	station_name = new_name
	to_chat(H, SPAN_NOTICE("This telex now answers back as [station_name]."))

/// Returns the named telex stations anchored on the same line.
/obj/structure/telex/proc/line_stations()
	var/list/stations = list()
	for (var/obj/structure/telex/T in utility_line_stations(src, /obj/structure/telex))
		if (!QDELETED(T) && T.anchored && length(T.station_name))
			stations += T
	return stations

/// Tells H the names of the other telex stations on this line.
/obj/structure/telex/proc/show_directory(mob/living/human/H)
	if (!telex_powered())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))
		return
	var/list/stations = line_stations()
	if (!stations.len)
		to_chat(H, SPAN_NOTICE("No other named telex station answers on this line."))
		return
	var/list/names = list()
	for (var/obj/structure/telex/T in stations)
		names += T.station_name
	to_chat(H, SPAN_NOTICE("Stations on this line: [jointext(names, ", ")]."))

/// Lets H compose and send a telex message to another station.
/obj/structure/telex/proc/send_telex(mob/living/human/H)
	if (!length(station_name))
		to_chat(H, SPAN_WARNING("Name this station first, so the far end knows who is calling."))
		return
	if (world.time < next_send)
		to_chat(H, SPAN_WARNING("\The [src] is still sending."))
		return
	if (!telex_powered())
		to_chat(H, SPAN_WARNING("\The [src] has no power."))
		return
	var/list/stations = line_stations()
	var/list/relays = telex_line_relays()
	if (!stations.len && !relays.len)
		to_chat(H, SPAN_WARNING("No other named telex station answers on this line. Check that both machines stand within two tiles of a connected pole."))
		return
	var/list/choices = list()
	if (stations.len)
		choices += "ALL STATIONS"
	for (var/obj/structure/telex/T in stations)
		if (!(T.station_name in choices))
			choices += T.station_name
	if (relays.len)
		choices += TELEX_OTHER_LAND
	choices += "Cancel"
	var/destination = player_input(H, "Send to which station?", name, null, "anything", choices, FALSE)
	if (!destination || destination == "Cancel" || !telex_operator_ready(H))
		return
	var/radio = destination == TELEX_OTHER_LAND
	if (radio)
		destination = player_input(H, "Station name in the other land (or ALL STATIONS). The radio relay sends it to every land whose relay shares its key.", name, "", "text", null, TRUE)
		if (isnull(destination) || !telex_operator_ready(H))
			return
		destination = copytext(telex_code_text(destination), 1, TELEX_NAME_LIMIT + 1)
		if (!length(destination))
			return
		if (destination == "ALL")
			destination = "ALL STATIONS"
	var/message = player_input(H, "Message (up to [TELEX_MESSAGE_LIMIT] characters: letters, digits and . , ? : ' - / ( ) = +):", name, "", "message", null, TRUE)
	if (isnull(message) || !telex_operator_ready(H))
		return
	message = telex_code_text(message)
	if (!length(message))
		to_chat(H, SPAN_WARNING("Nothing to send: the telex prints only letters, digits and plain punctuation."))
		return
	if (world.time < next_send || !telex_powered())
		return
	next_send = world.time + TELEX_SEND_COOLDOWN
	playsound(loc, 'sound/machines/telegraph.ogg', 50)
	if (radio)
		var/list/via = telex_send_radio(H, destination, message)
		if (via.len)
			to_chat(H, SPAN_NOTICE("Sent by radiotelex through [jointext(via, ", ")]. Radio gives no answer-back."))
		else
			to_chat(H, SPAN_WARNING("No relay on this line is on the air and free to send. Check its power, antenna, key and repair."))
		return
	var/list/answers = list()
	// Walk the line again: a pole or machine may have gone while the operator typed.
	for (var/obj/structure/telex/T in line_stations())
		if (destination != "ALL STATIONS" && T.station_name != destination)
			continue
		if (T.receive_telex(station_name, destination, message))
			answers += T.station_name
	log_game("Telex: [key_name(H)] at [station_name] ([x],[y],[z]) to [destination]: [message]")
	if (answers.len)
		to_chat(H, SPAN_NOTICE("Answer-back: [jointext(answers, ", ")]."))
	else
		to_chat(H, SPAN_WARNING("No answer-back. The station at [destination] has no power or its holder is full."))

// -- radiotelex ---------------------------------------------------------------
//
// A long-range radio relay (radio_relay.dm) on the same pole line, or beside
// the machine, carries telex to other lands. It rides the relay's ordinary
// envelope on the reserved channel name TELEX_RADIO_CHANNEL, which no radio can
// tune, so the transfer agent needs no change: the sending station travels as
// the speaker name, the addressed station as the verb. Both relays must share
// a key, be powered, have an antenna and be in repair, as for radio traffic.

/// Returns the telex relays connected by utility line to origin.
/proc/telex_relays_near(atom/origin)
	var/list/relays = list()
	for (var/obj/structure/telecom/relay/R in utility_line_stations(origin, /obj/structure/telecom/relay))
		relays |= R
	for (var/obj/structure/telecom/relay/R in range(1, origin))
		relays |= R
	return relays

/// Returns the radio relays near the telex that are on air.
/obj/structure/telex/proc/telex_line_relays()
	var/list/relays = list()
	if (!transfer_bridge || !transfer_bridge.enabled())
		return relays
	for (var/obj/structure/telecom/relay/R in telex_relays_near(src))
		if (R.on_air())
			relays += R
	return relays

// Queues one envelope per distinct key. Returns the relay names it went through.
/// Sends the telex message to the destination station through the radio relays.
/obj/structure/telex/proc/telex_send_radio(mob/living/human/H, destination, message)
	var/list/via = list()
	var/list/keys = list()
	for (var/obj/structure/telecom/relay/R in telex_line_relays())
		if ((R.network_key in keys) || !R.allow_send())
			continue
		keys += R.network_key
		var/list/envelope = list(
			"key" = R.network_key,
			"frequency" = TELEX_RADIO_CHANNEL,
			"name" = station_name,
			"message" = R.garble(message),
			"language" = "-",
			"verb" = destination,
			"relay" = copytext(R.name, 1, 33),
			"condition" = R.condition,
			"ckey" = H && H.ckey ? H.ckey : "-")
		civ_relay_log_line("OUT", "telex [key_name(H)] at [station_name] to [destination] on [R.network_key] via [R.name]: \"[message]\"")
		civ_relay_outbound_queue += list(envelope)
		if (civ_relay_outbound_queue.len > CIV_TELEX_QUEUE_LIMIT)
			civ_relay_outbound_queue.Cut(1, 2)
		via += R.name
	return via

// An arrival on the telex channel, already checked by civ_relay_receive():
// printed at every matching station on the pole lines of the relays here that
// share its key, each machine once.
/// Delivers a telex envelope received over radio to the given relays for the named region.
/proc/telex_receive_radio(list/relays, list/envelope, region_name)
	var/from_name = copytext(telex_code_text("[envelope["name"]]"), 1, TELEX_NAME_LIMIT + 1)
	var/to_name = copytext(telex_code_text("[envelope["verb"]]"), 1, TELEX_NAME_LIMIT + 1)
	if (to_name == "ALL")
		to_name = "ALL STATIONS"
	var/region = telex_code_text("[region_name]")
	if (!length(from_name) || !length(to_name))
		return 0
	var/list/reached = list()
	var/printed = 0
	for (var/obj/structure/telecom/relay/relay in relays)
		var/message = telex_code_text(relay.garble("[envelope["message"]]"))
		if (!length(message))
			continue
		var/list/machines = utility_line_stations(relay, /obj/structure/telex)
		for (var/obj/structure/telex/T in range(1, relay))
			machines |= T
		for (var/obj/structure/telex/T in machines)
			if ((T in reached) || QDELETED(T) || !T.anchored || !length(T.station_name))
				continue
			if (to_name != "ALL STATIONS" && T.station_name != to_name)
				continue
			reached += T
			if (T.receive_telex(length(region) ? "[from_name] ([region])" : from_name, to_name, message))
				printed++
	return printed

// Returns TRUE when this machine printed or held the message.
/// Receives a telex message, printing it or holding it if there is no paper. Returns FALSE if it could not be taken.
/obj/structure/telex/proc/receive_telex(from_name, to_name, message)
	if (!telex_powered() || !length(message))
		return FALSE
	// A restored line prints its waiting messages before a fresh delivery.
	print_held()
	var/text = "[telex_header(from_name, to_name)][message]"
	if (paper_sheets > 0)
		print_telex(from_name, text)
	else
		if (!held_messages)
			held_messages = list()
		if (held_messages.len >= TELEX_HELD_LIMIT)
			return FALSE
		held_messages += text
		visible_message(SPAN_NOTICE("\The [src] chatters and rings for paper."))
	playsound(loc, 'sound/machines/telegraph.ogg', 40)
	return TRUE

/// Returns the header text for a telex from from_name to to_name.
/obj/structure/telex/proc/telex_header(from_name, to_name)
	return "TELEX [from_name] TO [to_name] AT [roundduration2text_days()]: "

/// Prints the telex text on a sheet of paper. Returns FALSE if there is no paper.
/obj/structure/telex/proc/print_telex(from_name, text)
	if (paper_sheets <= 0 || !isturf(loc))
		return FALSE
	paper_sheets--
	var/obj/item/weapon/paper/P = new /obj/item/weapon/paper(loc)
	P.name = "telex from [from_name ? from_name : "unknown"]"
	P.desc = "A teleprinted message."
	P.info = "<font face='Courier New'>[html_encode(text)]</font>"
	printing_until = world.time + TELEX_PRINT_TIME
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(update_icon)), TELEX_PRINT_TIME + 1)
	visible_message(SPAN_NOTICE("\The [src] hammers out a message."))
	return TRUE

/// Prints the held messages while paper is available.
/obj/structure/telex/proc/print_held()
	if (!length(held_messages) || paper_sheets <= 0 || !telex_powered())
		return
	while (length(held_messages) && paper_sheets > 0)
		if (!print_telex(null, held_messages[1]))
			break
		held_messages.Cut(1, 2)
	if (!length(held_messages))
		held_messages = null

#undef TELEX_NAME_LIMIT
#undef TELEX_MESSAGE_LIMIT
#undef TELEX_PAPER_LIMIT
#undef TELEX_HELD_LIMIT
#undef TELEX_SEND_COOLDOWN
#undef TELEX_PRINT_TIME
#undef UTILITY_LINE_POLE_LIMIT
#undef TELEX_OTHER_LAND
#undef CIV_TELEX_QUEUE_LIMIT
