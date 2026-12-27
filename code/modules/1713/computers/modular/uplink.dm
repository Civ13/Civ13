// Region uplinks (phase 7 of the modern computers plan): mail between lands.
//
// A region uplink is a powered box on a network's data cable beside a
// long-range radio relay (radio_relay.dm). Mail addressed HOST@SERVER/LAND
// leaves through an uplink the sender's machine reaches, rides the relay's
// ordinary envelope on the reserved channel COMPUTER_UPLINK_CHANNEL, and is
// filed in the named mail server in the other land, through an uplink beside a
// relay there that shares the key. Both relays must be on the air and kept in
// repair, exactly as for radio and radiotelex, so the link is something both
// lands build and maintain. Sending needs a Discord-verified account. Nothing
// is queued here or retried: mail that finds no uplink, server or room at the
// other end is lost, like any radio message no one hears.

/obj/structure/data_uplink
	name = "region uplink"
	desc = "A powered data box with a lead to a long-range radio relay or an interconnector station. Stand it on data cable beside an on-air relay or a working interconnector station and drag a power cable to it: mail addressed HOST@SERVER/LAND then travels to other lands whose relay or station shares the key."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "uplink_off"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2

/obj/structure/data_uplink/New()
	..()
	computer_lan_changed()

/obj/structure/data_uplink/Destroy()
	computer_lan_changed()
	return ..()

/obj/structure/data_uplink/after_load()
	. = ..()
	computer_lan_changed()
	update_icon()

/obj/structure/data_uplink/anchor_toggled()
	computer_lan_changed()
	update_icon()

/// Returns TRUE when the uplink is anchored on data cable and powered.
/obj/structure/data_uplink/proc/powered()
	return anchored && civ_data_lan_under(src) && draw_cable_power()

// On-air relays beside it.
/// Returns the telecom relays on air near the uplink.
/obj/structure/data_uplink/proc/relays()
	. = list()
	if (!isturf(loc))
		return
	for (var/obj/structure/telecom/relay/R in range(1, src))
		if (R.on_air())
			. += R

// Interconnector stations beside it that can trade with another land
// (space/subsea_interconnector.dm): mail rides their subsea cable instead.
/// Returns the ready interconnectors near the uplink.
/obj/structure/data_uplink/proc/interconnectors()
	. = list()
	if (!isturf(loc))
		return
	for (var/obj/structure/civ_generator/interconnector/I in range(1, src))
		if (!QDELETED(I) && I.interconnector_ready())
			. += I

/// Returns TRUE when the uplink is powered and has a relay or interconnector.
/obj/structure/data_uplink/proc/working()
	return powered() && (length(relays()) || length(interconnectors()))

/obj/structure/data_uplink/update_icon()
	icon_state = working() ? "uplink" : "uplink_off"

/obj/structure/data_uplink/MouseDrop_T(atom/movable/O, mob/living/human/H)
	civ_attach_cable(O, H)
	update_icon()

/obj/structure/data_uplink/attack_hand(mob/user)
	update_icon()
	examine(user)

/obj/structure/data_uplink/examine(mob/user)
	..()
	if (!powered())
		to_chat(user, "It is not working: fasten it on data cable and power it.")
		return
	var/list/keys = list()
	for (var/obj/structure/telecom/relay/R in relays())
		keys |= R.network_key
	to_chat(user, keys.len ? "It is linked through relay key[keys.len == 1 ? "" : "s"] [english_list(keys)]." : "No long-range relay beside it is on the air.")

/obj/structure/data_uplink/attackby(obj/item/W, mob/living/human/H)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(H)
		return
	return ..()

// This land's names for an address: its region id and its name, lower case.
/// Returns the lowercase region and group names that count as this shard.
/proc/computer_uplink_here_names()
	. = list()
	if (shard_group && shard_group.region)
		. += lowertext(shard_group.region)
	if (shard_group && shard_group.name)
		. += lowertext(shard_group.name)

// Working uplinks on the networks M reaches.
/// Returns the working uplinks reachable from this computer's networks.
/obj/structure/modular_computer/proc/reachable_uplinks()
	. = list()
	if (lan_fault() != "")
		return
	var/datum/data_network/start = lan()
	var/list/networks = start.has_bridges() ? computer_lan_reach(start, hostname()) : list(start)
	for (var/datum/data_network/N in networks)
		for (var/obj/structure/data_uplink/U in N.uplinks)
			if (!QDELETED(U) && U.working())
				. += U

// Sends mail to another land. to_text is HOST@SERVER/LAND, already upper-case.
/// Sends mail from H to another land through an uplink, returning an error message on failure.
/obj/structure/modular_computer/proc/uplink_mail_send(to_text, list/params, mob/living/human/H, key)
	if (!account_verified(key))
		return "Sending mail to another land needs a verified account (Verify Discord)."
	var/slash = findtext(to_text, "/")
	var/land = lowertext(trim(copytext(to_text, slash + 1)))
	var/address = copytext(to_text, 1, slash)
	var/at = findtext(address, "@")
	var/recipient = computer_clean_hostname(at ? copytext(address, 1, at) : address)
	var/server = at ? computer_clean_hostname(copytext(address, at + 1)) : ""
	if (length(recipient) < 2 || length(server) < 2 || !length(land) || length(land) > 32)
		return "Address mail to another land as HOST@SERVER/LAND."
	if (land in computer_uplink_here_names())
		return "That is this land: leave out the /[uppertext(land)]."
	var/subject = computer_clean_text(params["subject"], COMPUTER_MAIL_SUBJECT_MAX)
	var/body = computer_clean_text(params["body"], COMPUTER_UPLINK_BODY_MAX)
	if (!length(body))
		return "Write something first."
	var/list/uplinks = reachable_uplinks()
	if (!uplinks.len)
		return "No region uplink on the network is linked to an on-air relay."
	// The reply address: this machine at the first mail server it reaches.
	var/list/mail_servers = lan_servers(COMPUTER_SERVICE_MAIL)
	var/obj/structure/modular_computer/home = mail_servers.len ? mail_servers[1] : null
	var/from = home ? "[hostname()]@[home.hostname()]" : hostname()
	var/refusal = computer_send_refusal(key)
	if (refusal != "")
		return refusal
	var/list/keys = list()
	for (var/obj/structure/data_uplink/U in uplinks)
		for (var/obj/structure/telecom/relay/R in U.relays())
			if ((R.network_key in keys) || !R.allow_send())
				continue
			keys += R.network_key
			var/list/envelope = list(
				"key" = R.network_key,
				"frequency" = COMPUTER_UPLINK_CHANNEL,
				"name" = from,
				"message" = "[subject ? subject : "(no subject)"]\t[body]",
				"language" = "-",
				"verb" = copytext("[recipient]@[server]/[land]", 1, 33),
				"relay" = copytext(R.name, 1, 33),
				"condition" = R.condition,
				"ckey" = key)
			if (!civ_relay_outbound_queue)
				civ_relay_outbound_queue = list()
			civ_relay_outbound_queue += list(envelope)
			if (civ_relay_outbound_queue.len > COMPUTER_UPLINK_QUEUE_LIMIT)
				civ_relay_outbound_queue.Cut(1, 2)
	// Over a subsea interconnector: no relay, the cable carries it.
	var/list/links = list()
	for (var/obj/structure/data_uplink/U in uplinks)
		for (var/obj/structure/civ_generator/interconnector/I in U.interconnectors())
			if (I.link_key in links)
				continue
			links += I.link_key
			var/list/envelope = list(
				"key" = I.link_key,
				"frequency" = SUBSEA_INTERCONNECTOR_DATA_CHANNEL,
				"name" = from,
				"message" = "[subject ? subject : "(no subject)"]\t[body]",
				"language" = "-",
				"verb" = copytext("[recipient]@[server]/[land]", 1, 33),
				"relay" = "interconnector",
				"condition" = clamp(round(I.condition), 0, 100),
				"ckey" = key)
			if (!civ_relay_outbound_queue)
				civ_relay_outbound_queue = list()
			civ_relay_outbound_queue += list(envelope)
			if (civ_relay_outbound_queue.len > COMPUTER_UPLINK_QUEUE_LIMIT)
				civ_relay_outbound_queue.Cut(1, 2)
	keys += links
	if (!keys.len)
		return "The relays are busy. Try again in a moment."
	// Durable inbox copy when destination land is offline/asleep so mail is not lost.
	if (transfer_bridge && transfer_bridge.enabled() && shard_group && shard_group.enabled && (land in shard_group.peers))
		var/list/target_peer = shard_group.peers[land]
		if (islist(target_peer) && target_peer["state"] != "UP")
			transfer_bridge.inbox_send(land, "uplink-mail", list("name" = from, "verb" = copytext("[recipient]@[server]/[land]", 1, 33), "message" = "[subject ? subject : "(no subject)"]\t[body]", "ckey" = key))
	computer_log(key, "uplinked mail [recipient]@[server]/[land] from [from] on [english_list(keys)]: [subject]")
	return "Mail sent to [recipient]@[server]/[uppertext(land)]."

// An arrival on the uplink channel from civ_relay_receive(): filed in the
// named mail server on a network an uplink beside one of these relays
// reaches. Returns TRUE when it was filed.
/// Passes an incoming envelope from the relays to the working uplinks for region_name.
/proc/computer_uplink_receive(list/relays, list/envelope, region_name)
	var/list/uplinks = list()
	for (var/obj/structure/telecom/relay/R in relays)
		for (var/obj/structure/data_uplink/U in range(1, R))
			if (U.working())
				uplinks |= U
	return computer_uplink_deliver(uplinks, envelope, region_name)

// Files an arrived mail envelope through these uplinks (also used by
// interconnector stations, space/subsea_interconnector.dm).
/// Delivers an envelope to the matching uplinks, based on its destination address.
/proc/computer_uplink_deliver(list/uplinks, list/envelope, region_name)
	var/to_text = uppertext("[envelope["verb"]]")
	var/slash = findtext(to_text, "/")
	var/at = findtext(to_text, "@")
	if (!slash || !at || at > slash)
		return FALSE
	var/land = lowertext(copytext(to_text, slash + 1))
	if (!(land in computer_uplink_here_names()))
		return FALSE
	var/recipient = computer_clean_hostname(copytext(to_text, 1, at))
	var/server = computer_clean_hostname(copytext(to_text, at + 1, slash))
	var/list/parts = splittext("[envelope["message"]]", "\t")
	var/subject = computer_clean_text(parts[1], COMPUTER_MAIL_SUBJECT_MAX)
	var/body = parts.len >= 2 ? computer_clean_text(parts[2], COMPUTER_UPLINK_BODY_MAX) : ""
	var/from_host = uppertext(computer_clean_text("[envelope["name"]]", COMPUTER_HOSTNAME_MAX * 2 + 1))
	var/from = "[from_host]/[uppertext(computer_clean_text("[region_name]", 32))]"
	if (length(recipient) < 2 || length(server) < 2 || !length(body))
		return FALSE
	return computer_uplink_file(uplinks, recipient, server, from, subject, body)

// Files one arrived mail in the first matching server the uplinks reach.
/// Files a message for recipient on server from from, with subject and body, on the first uplink network that can take it.
/proc/computer_uplink_file(list/uplinks, recipient, server, from, subject, body)
	for (var/obj/structure/data_uplink/U in uplinks)
		var/datum/data_network/start = computer_lan_network_at(U.loc, storey_of_own(U))
		if (!start || start.overloaded())
			continue
		var/list/networks = start.has_bridges() ? computer_lan_reach(start, server) : list(start)
		for (var/datum/data_network/N in networks)
			for (var/obj/structure/modular_computer/S in N.members())
				if (QDELETED(S) || !S.operational() || S.hostname() != server || !S.hosts_service(COMPUTER_SERVICE_MAIL))
					continue
				var/obj/item/computer_module/D = S.drive()
				if (D.add_record(list("mail", recipient, from, subject ? subject : "(no subject)", body, "1")) != "")
					return FALSE
				log_game("COMPUTER: uplink filed mail for [recipient]@[server] from [from]: [subject]")
				for (var/obj/structure/modular_computer/M in S.reachable_peers())
					if (M.hostname() == recipient && M.active_program == "mail")
						M.refresh_windows()
				return TRUE
	return FALSE
