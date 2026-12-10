// Network programs for modular computers (network.dm): Network, Mail, Chat,
// Board and Factory. Each reads the cached network under the computer and
// acts only when a player presses something.
//
// Mail goes to a hostname: the mailbox named after a machine is read on that
// machine, so whoever sits at it reads its mail. Mail and board posts are
// records on the server's drive. Chat is a runtime room on its server, the
// last 50 lines, never saved. Hosting a chat or board server, which publishes
// to everyone on the network, needs a Discord-verified account.

/// Returns the names of the programs available on the LAN.
/proc/computer_lan_programs()
	return list("net", "mail", "chat", "board", "factory", "dir", "web", "market", "registry", "smarthome")

/// Returns the list of actions accepted by the LAN programs.
/proc/computer_lan_actions()
	return list("net_rename", "net_service", "mail_send", "mail_open", "mail_delete", "mail_close", "chat_join", "chat_send",
		"board_join", "board_thread", "board_post", "board_back", "board_delete", "factory_refresh") + computer_site_actions()

/// Returns the form fields required for a LAN program action.
/proc/computer_lan_action_fields(action)
	switch (action)
		if ("net_rename")
			return list("name")
		if ("mail_send")
			return list("to", "subject", "body", "draft_id")
		if ("mail_open", "mail_delete")
			return list("server")
		if ("chat_send")
			return list("text")
		if ("board_thread")
			return list("title")
		if ("board_post")
			return list("title", "body", "draft_id")
	return computer_site_action_fields(action)

// Services in the order the Network program offers them.
/// Returns every LAN service type.
/proc/computer_all_services()
	return list(COMPUTER_SERVICE_MAIL, COMPUTER_SERVICE_CHAT, COMPUTER_SERVICE_BOARD, COMPUTER_SERVICE_TERMINALS,
		COMPUTER_SERVICE_REGISTRY, COMPUTER_SERVICE_WEB, COMPUTER_SERVICE_MARKET)

/// Returns the display name for a LAN service.
/proc/computer_service_name(service)
	switch (service)
		if (COMPUTER_SERVICE_MAIL)
			return "mail server"
		if (COMPUTER_SERVICE_CHAT)
			return "chat server"
		if (COMPUTER_SERVICE_BOARD)
			return "bulletin board"
		if (COMPUTER_SERVICE_TERMINALS)
			return "terminal host"
		if (COMPUTER_SERVICE_REGISTRY)
			return "registry"
		if (COMPUTER_SERVICE_WEB)
			return "web site"
		if (COMPUTER_SERVICE_MARKET)
			return "market"
	return service

// Publishing to the whole network needs a verified account.
/// Returns TRUE when using the service needs a verified user.
/proc/computer_service_needs_verified(service)
	return service in list(COMPUTER_SERVICE_CHAT, COMPUTER_SERVICE_BOARD, COMPUTER_SERVICE_WEB, COMPUTER_SERVICE_MARKET)

/// Returns the host name set on the network card, or an empty string.
/obj/structure/modular_computer/proc/hostname()
	var/obj/item/computer_module/network_card/N = network_card()
	return N ? N.hostname : ""

/// Returns the local network this computer is joined to, or null.
/obj/structure/modular_computer/proc/lan()
	var/obj/item/computer_module/network_card/card = network_card()
	if (card && card.wireless)
		var/obj/structure/radio = wireless_link()
		return radio ? computer_lan_network_at(radio.loc, storey_of_own(radio)) : null
	if (!card || !anchored || !isturf(loc))
		return null
	return computer_lan_network(civ_data_lan_under(src))

// Why this machine is off the network, or "".
/// Returns text explaining why the computer cannot reach its network, or an empty string.
/obj/structure/modular_computer/proc/lan_fault()
	var/obj/item/computer_module/network_card/card = network_card()
	if (!card)
		return "It has no network card."
	if (card.wireless)
		return wireless_fault()
	if (!civ_data_lan_under(src))
		return "It is not standing on data cable."
	var/datum/data_network/N = lan()
	if (!N)
		return "The network is too large: no more than [COMPUTER_LAN_MAX_SEGMENTS] cable segments."
	if (N.overloaded())
		return "The network has [N.hosts.len] computers but room for [N.capacity()]. Add a powered network switch."
	return ""

// Working machines on this network, in address order, this one included.
/// Returns the working computers on the same network.
/obj/structure/modular_computer/proc/lan_peers()
	. = list()
	if (lan_fault() != "")
		return
	var/datum/data_network/N = lan()
	for (var/obj/structure/modular_computer/M in N.members())
		if (!QDELETED(M) && M.loc && M.operational())
			. += M

// Working machines this one reaches: its own network, then any network a
// router joins to it whose filters let both hostnames through.
/// Returns the computers reachable from this one, including across bridges.
/obj/structure/modular_computer/proc/reachable_peers()
	. = lan_peers()
	if (!length(.))
		return
	var/datum/data_network/start = lan()
	if (!start.has_bridges())
		return
	var/me = hostname()
	var/list/reach = computer_lan_reach(start, me)
	for (var/datum/data_network/N in reach)
		if (N == start)
			continue
		var/list/path = reach[N]
		for (var/obj/structure/modular_computer/M in N.members())
			if (QDELETED(M) || !M.loc || !M.operational())
				continue
			var/name = M.hostname()
			var/ok = TRUE
			for (var/obj/structure/data_router/R in path)
				if (!R.passes(name))
					ok = FALSE
					break
			if (ok)
				. += M

/// Returns this computer's address on its network, or 0.
/obj/structure/modular_computer/proc/lan_address()
	var/datum/data_network/N = lan()
	return N ? N.members().Find(src) : 0

/// Returns TRUE when this computer hosts the given service.
/obj/structure/modular_computer/proc/hosts_service(service)
	return (service in hosted_services) && !istype(src, /obj/structure/modular_computer/terminal) && (service == COMPUTER_SERVICE_TERMINALS || drive())

// Working servers of one kind on this network.
/// Returns the reachable computers that host the given service.
/obj/structure/modular_computer/proc/lan_servers(service)
	. = list()
	for (var/obj/structure/modular_computer/M in reachable_peers())
		if (M.hosts_service(service))
			. += M

// The one working machine with this hostname, or null (none, or a clash).
/// Returns the reachable computer with the given hostname, or null if none or ambiguous.
/obj/structure/modular_computer/proc/lan_find(hostname, service = null)
	var/obj/structure/modular_computer/found = null
	for (var/obj/structure/modular_computer/M in reachable_peers())
		if (M.hostname() == hostname)
			if (found)
				return null
			found = M
	if (found && service && !found.hosts_service(service))
		return null
	return found

// The server a program is looking at: the chosen one, else the first.
/// Returns the server of the given service this computer is viewing.
/obj/structure/modular_computer/proc/viewed_server(service)
	var/list/servers = lan_servers(service)
	if (!servers.len)
		return null
	for (var/obj/structure/modular_computer/M in servers)
		if (M.hostname() == view_server)
			return M
	return servers[1]

/// Returns the host names of the given servers.
/obj/structure/modular_computer/proc/server_names(list/servers)
	. = list()
	for (var/obj/structure/modular_computer/M in servers)
		. += M.hostname()

/// Refreshes the windows of reachable computers running the given program.
/obj/structure/modular_computer/proc/refresh_lan(program, obj/structure/modular_computer/server)
	for (var/obj/structure/modular_computer/M in reachable_peers())
		if (M.active_program == program && (!server || M.viewed_server(program) == server))
			M.refresh_windows()

/// Returns TRUE when H is muted from in-character chat.
/proc/computer_muted(mob/living/human/H)
	return H && H.client && H.client.prefs && (H.client.prefs.muted & MUTE_IC)

// --- Window data -------------------------------------------------------------

/// Adds network information for the active program to data.
/obj/structure/modular_computer/proc/lan_ui_data(list/data)
	if (!(active_program in computer_lan_programs()))
		return
	var/fault = lan_fault()
	data["lan"] = list("hostname" = hostname(), "address" = lan_address(), "fault" = fault)
	if (fault != "")
		return
	switch (active_program)
		if ("net")
			data["net"] = net_data()
		if ("mail")
			data["mail"] = mail_data()
		if ("chat")
			data["chat"] = chat_data()
		if ("board")
			data["board"] = board_data()
		if ("factory")
			data["factory"] = factory_data()
		else
			site_ui_data(data)

/// Builds the interface data for the network program.
/obj/structure/modular_computer/proc/net_data()
	var/datum/data_network/N = lan()
	var/list/members = N.members()
	var/list/hosts = list()
	for (var/obj/structure/modular_computer/M in lan_peers())
		var/list/services = list()
		for (var/service in M.hosted_services)
			if (M.hosts_service(service))
				services += computer_service_name(service)
		hosts += list(list("address" = members.Find(M), "hostname" = M.hostname(), "services" = services, "self" = M == src ? 1 : 0))
	var/list/offered = list()
	for (var/service in computer_all_services())
		var/reason = ""
		if (istype(src, /obj/structure/modular_computer/terminal))
			reason = "A terminal cannot host services."
		else if (service != COMPUTER_SERVICE_TERMINALS && !drive())
			reason = "Needs a storage drive."
		offered += list(list("id" = service, "name" = computer_service_name(service), "on" = (service in hosted_services) ? 1 : 0,
			"verified" = computer_service_needs_verified(service) ? 1 : 0, "reason" = reason))
	return list("hosts" = hosts, "machines" = N.hosts.len, "capacity" = N.capacity(), "services" = offered, "max_name" = COMPUTER_HOSTNAME_MAX)

/// Builds the interface data for the mail program.
/obj/structure/modular_computer/proc/mail_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_MAIL)
	var/list/inbox = list()
	var/list/open = null
	var/me = hostname()
	for (var/obj/structure/modular_computer/S in servers)
		var/obj/item/computer_module/D = S.drive()
		for (var/i in D.records_of("mail"))
			var/list/f = D.record_fields(i)
			if (f.len < 6 || f[2] != me)
				continue
			inbox += list(list("server" = S.hostname(), "index" = i, "from" = f[3], "subject" = f[4], "unread" = f[6] == "1" ? 1 : 0))
			if (view_item == "[S.hostname()]:[i]")
				open = list("server" = S.hostname(), "index" = i, "from" = f[3], "to" = f[2], "subject" = f[4], "body" = f[5])
	return list("servers" = server_names(servers), "inbox" = inbox, "open" = open,
		"max_subject" = COMPUTER_MAIL_SUBJECT_MAX, "max_body" = COMPUTER_MAIL_BODY_MAX)

/// Builds the interface data for the chat program.
/obj/structure/modular_computer/proc/chat_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_CHAT)
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_CHAT)
	return list("servers" = server_names(servers), "server" = S ? S.hostname() : "", "lines" = S && S.chat_lines ? S.chat_lines.Copy() : list(),
		"max_line" = COMPUTER_CHAT_LINE_MAX)

/// Returns the thread titles of the posts stored on drive D.
/obj/structure/modular_computer/proc/board_threads(obj/item/computer_module/D)
	. = list()
	for (var/i in D.records_of("post"))
		var/list/f = D.record_fields(i)
		if (f.len >= 4 && !(f[2] in .))
			. += f[2]

/// Builds the interface data for the bulletin board program.
/obj/structure/modular_computer/proc/board_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_BOARD)
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_BOARD)
	var/list/threads = list()
	var/list/posts = null
	if (S)
		var/obj/item/computer_module/D = S.drive()
		var/list/counts = list()
		var/list/last = list()
		for (var/i in D.records_of("post"))
			var/list/f = D.record_fields(i)
			if (f.len < 4)
				continue
			counts[f[2]] = (counts[f[2]] ? counts[f[2]] : 0) + 1
			last[f[2]] = f[3]
			if (view_item == f[2])
				LAZYINITLIST(posts)
				posts += list(list("index" = i, "author" = f[3], "body" = f[4]))
		for (var/title in counts)
			threads += list(list("title" = title, "posts" = counts[title], "last" = last[title]))
	return list("servers" = server_names(servers), "server" = S ? S.hostname() : "", "threads" = threads, "thread" = posts ? view_item : "",
		"posts" = posts, "moderator" = S == src ? 1 : 0, "max_threads" = COMPUTER_BOARD_THREADS, "max_body" = COMPUTER_POST_BODY_MAX)

// Factory monitors standing on this network's cable, and what each one sees.
/// Builds the interface data for the factory monitor program.
/obj/structure/modular_computer/proc/factory_data()
	var/datum/data_network/N = lan()
	var/list/monitors = list()
	var/rows_left = 40
	for (var/obj/structure/data_lan_cable/C in N.segments)
		for (var/obj/structure/factory_monitor/F in C.loc)
			if (F.storey_fitting != C.storey_fitting)
				continue
			var/list/rows = list()
			for (var/list/row in F.report_rows())
				if (rows_left-- <= 0)
					break
				rows += list(list("name" = row[1], "state" = row[5], "rate" = row[6], "power" = row[8], "detail" = row[7]))
			monitors += list(list("where" = "[F.x], [F.y]", "rows" = rows))
	return list("monitors" = monitors)

// --- Actions -------------------------------------------------------------------

/// Handles a network program action from H, returning an error message on failure.
/obj/structure/modular_computer/proc/lan_action(action, list/params, mob/living/human/H, key, index)
	var/fault = lan_fault()
	if (fault != "")
		return fault
	var/value = params ? params["value"] : null
	switch (action)
		if ("net_rename")
			var/name = computer_clean_hostname(params["name"])
			if (length(name) < 2)
				return "A hostname needs at least two letters or digits."
			var/obj/item/computer_module/network_card/card = network_card()
			card.hostname = name
			return "This machine is now [name]."
		if ("net_service")
			return toggle_service("[value]", key)
		if ("mail_send")
			return mail_send(params, H, key)
		if ("mail_open")
			var/obj/structure/modular_computer/S = lan_find("[params["server"]]", COMPUTER_SERVICE_MAIL)
			var/list/f = S ? S.drive().record_fields(index) : null
			if (!f || f.len < 6 || f[1] != "mail" || f[2] != hostname())
				return "That message is gone."
			f[6] = "0"
			S.drive().set_record(index, f)
			view_item = "[S.hostname()]:[index]"
			return ""
		if ("mail_delete")
			var/obj/structure/modular_computer/S = lan_find("[params["server"]]", COMPUTER_SERVICE_MAIL)
			var/list/f = S ? S.drive().record_fields(index) : null
			if (!f || f.len < 6 || f[1] != "mail" || f[2] != hostname())
				return "That message is gone."
			S.drive().delete_record(index)
			view_item = ""
			return "Message deleted."
		if ("mail_close", "board_back")
			view_item = ""
			return ""
		if ("chat_join", "board_join")
			view_server = computer_clean_hostname(value)
			view_item = ""
			return ""
		if ("chat_send")
			return chat_send(params, H, key)
		if ("board_thread")
			view_item = computer_clean_text(params["title"], COMPUTER_MAIL_SUBJECT_MAX)
			return ""
		if ("board_post")
			return board_post(params, H, key)
		if ("board_delete")
			if (!hosts_service(COMPUTER_SERVICE_BOARD))
				return "Only the board's own console can remove posts."
			var/list/f = drive().record_fields(index)
			if (!f || f[1] != "post")
				return "That post is gone."
			drive().delete_record(index)
			computer_log(key, "removed a post from board [hostname()]")
			return "Post removed."
		if ("factory_refresh")
			return ""
	return site_action(action, params, H, key, index)

/// Switches the given hosted service on or off, returning an error message on failure.
/obj/structure/modular_computer/proc/toggle_service(service, key)
	if (!(service in computer_all_services()))
		return "No such service."
	if (service in hosted_services)
		hosted_services -= service
		if (!hosted_services.len)
			hosted_services = null
		if (service == COMPUTER_SERVICE_CHAT)
			chat_lines = null
		return "Stopped the [computer_service_name(service)]."
	if (istype(src, /obj/structure/modular_computer/terminal))
		return "A terminal cannot host services."
	if (service != COMPUTER_SERVICE_TERMINALS && !drive())
		return "A server needs a storage drive."
	if (computer_service_needs_verified(service) && !account_verified(key))
		return "Hosting a [computer_service_name(service)] needs a Discord-verified account."
	LAZYADD(hosted_services, service)
	computer_log(key, "started a [computer_service_name(service)] on [hostname()]")
	return "Started the [computer_service_name(service)]."

/// Sends a mail message from H using params, returning an error message on failure.
/obj/structure/modular_computer/proc/mail_send(list/params, mob/living/human/H, key)
	if (computer_muted(H))
		return "You cannot send messages right now."
	var/to_text = uppertext("[params["to"]]")
	if (findtext(to_text, "/"))
		return uplink_mail_send(to_text, params, H, key)
	var/at = findtext(to_text, "@")
	var/recipient = computer_clean_hostname(at ? copytext(to_text, 1, at) : to_text)
	var/obj/structure/modular_computer/S = null
	if (at)
		S = lan_find(computer_clean_hostname(copytext(to_text, at + 1)), COMPUTER_SERVICE_MAIL)
		if (!S)
			return "No mail server by that name."
	else
		var/list/servers = lan_servers(COMPUTER_SERVICE_MAIL)
		if (!servers.len)
			return "There is no mail server on the network."
		S = servers[1]
	if (length(recipient) < 2)
		return "Address the mail to a hostname."
	var/subject = computer_clean_text(params["subject"], COMPUTER_MAIL_SUBJECT_MAX)
	var/body = computer_clean_text(params["body"], COMPUTER_MAIL_BODY_MAX)
	if (!length(body))
		return "Write something first."
	var/obj/item/computer_module/D = S.drive()
	var/list/boxes = list()
	for (var/i in D.records_of("mail"))
		var/list/f = D.record_fields(i)
		boxes |= f[2]
	if (!(recipient in boxes) && boxes.len >= COMPUTER_MAILBOXES_PER_SERVER)
		return "[S.hostname()] has no room for another mailbox."
	var/refusal = computer_send_refusal(key)
	if (refusal != "")
		return refusal
	var/reason = D.add_record(list("mail", recipient, hostname(), subject ? subject : "(no subject)", body, "1"))
	if (reason != "")
		return reason
	computer_log(key, "mailed [recipient]@[S.hostname()] from [hostname()]: [subject]")
	for (var/obj/structure/modular_computer/M in reachable_peers())
		if (M.hostname() == recipient && M.active_program == "mail")
			M.refresh_windows()
	return "Mail sent to [recipient]@[S.hostname()]."

/// Sends a chat line from H to the viewed chat server, returning an error message on failure.
/obj/structure/modular_computer/proc/chat_send(list/params, mob/living/human/H, key)
	if (computer_muted(H))
		return "You cannot send messages right now."
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_CHAT)
	if (!S)
		return "There is no chat server on the network."
	var/text = computer_clean_text(params["text"], COMPUTER_CHAT_LINE_MAX)
	if (!length(text))
		return ""
	var/refusal = computer_send_refusal(key)
	if (refusal != "")
		return refusal
	LAZYADD(S.chat_lines, "[hostname()]: [text]")
	while (S.chat_lines.len > COMPUTER_CHAT_SCROLLBACK)
		S.chat_lines.Cut(1, 2)
	computer_log(key, "chat on [S.hostname()] from [hostname()]: [text]")
	refresh_lan("chat", S)
	return ""

/// Posts a message from H to the viewed bulletin board, returning an error message on failure.
/obj/structure/modular_computer/proc/board_post(list/params, mob/living/human/H, key)
	if (computer_muted(H))
		return "You cannot post right now."
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_BOARD)
	if (!S)
		return "There is no bulletin board on the network."
	var/title = computer_clean_text(params["title"], COMPUTER_MAIL_SUBJECT_MAX)
	var/body = computer_clean_text(params["body"], COMPUTER_POST_BODY_MAX)
	if (!length(title) || !length(body))
		return "A post needs a thread title and some text."
	var/obj/item/computer_module/D = S.drive()
	var/list/threads = board_threads(D)
	if (!(title in threads) && threads.len >= COMPUTER_BOARD_THREADS)
		return "The board has no room for another thread."
	var/refusal = computer_send_refusal(key, TRUE)
	if (refusal != "")
		return refusal
	var/reason = D.add_record(list("post", title, hostname(), body))
	if (reason != "")
		return reason
	computer_log(key, "posted on board [S.hostname()] from [hostname()] in [title]: [body]")
	view_item = title
	refresh_lan("board", S)
	return "Posted."
