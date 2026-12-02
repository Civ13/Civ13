// 2013 network programs (phase 4): Directory, Browser, Market and Registry.
// Sites are a web server's own drive files named WWW-something, written in
// the Files program, so whoever holds the drive holds the site. Market
// listings are players' own posts; there is no NPC trade. Registry entries
// (permits, plates, warrants, deeds: any book the clerk names) are written
// only at the registry's own console and read by everyone it reaches.

/// Returns the list of website and marketplace program actions.
/proc/computer_site_actions()
	return list("web_open", "web_page", "web_back", "market_join", "market_post", "market_delete",
		"registry_join", "registry_book", "registry_search", "registry_save", "registry_delete", "home_hub", "home_command")

/// Returns the form fields required for a site program action.
/proc/computer_site_action_fields(action)
	switch (action)
		if ("web_page")
			return list("page")
		if ("market_post")
			return list("title", "price", "body", "draft_id")
		if ("registry_book")
			return list("book")
		if ("registry_search")
			return list("query")
		if ("registry_save")
			return list("book", "id", "holder", "notes", "draft_id")
		if ("home_command")
			return list("text")
	return null

/// Adds the active site program's data to data.
/obj/structure/modular_computer/proc/site_ui_data(list/data)
	switch (active_program)
		if ("dir")
			data["dir"] = dir_data()
		if ("web")
			data["web"] = web_data()
		if ("market")
			data["market"] = market_data()
		if ("registry")
			data["registry"] = registry_data()

/// Builds the interface data for the directory program.
/obj/structure/modular_computer/proc/dir_data()
	var/datum/data_network/local = lan()
	var/list/local_members = local ? local.members() : list()
	var/list/hosts = list()
	for (var/obj/structure/modular_computer/M in reachable_peers())
		var/list/services = list()
		for (var/service in M.hosted_services)
			if (M.hosts_service(service))
				services += computer_service_name(service)
		hosts += list(list("hostname" = M.hostname(), "services" = services, "local" = (M in local_members) ? 1 : 0, "self" = M == src ? 1 : 0))
	return list("hosts" = hosts)

// A web server's page names (without the WWW- prefix), in drive order.
/// Returns the web pages stored as files on computer module D.
/proc/computer_site_pages(obj/item/computer_module/D)
	. = list()
	var/prefix_length = length(COMPUTER_WEB_PREFIX)
	for (var/i = 1 to D.file_count())
		if (findtext(D.file_names[i], COMPUTER_WEB_PREFIX) == 1 && length(D.file_names[i]) > prefix_length)
			. += copytext(D.file_names[i], prefix_length + 1)

/// Builds the interface data for the web browser program.
/obj/structure/modular_computer/proc/web_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_WEB)
	var/obj/structure/modular_computer/S = null
	for (var/obj/structure/modular_computer/M in servers)
		if (M.hostname() == view_server)
			S = M
	var/list/pages = S ? computer_site_pages(S.drive()) : null
	var/body = null
	if (S && view_item)
		var/obj/item/computer_module/D = S.drive()
		var/i = D.file_index(COMPUTER_WEB_PREFIX + view_item)
		if (i)
			body = D.file_bodies[i]
	return list("sites" = server_names(servers), "site" = S ? S.hostname() : "", "pages" = pages, "page" = body ? view_item : "", "body" = body,
		"prefix" = COMPUTER_WEB_PREFIX)

/// Builds the interface data for the market program.
/obj/structure/modular_computer/proc/market_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_MARKET)
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_MARKET)
	var/list/ads = list()
	var/me = hostname()
	if (S)
		var/obj/item/computer_module/D = S.drive()
		for (var/i in D.records_of("ad"))
			var/list/f = D.record_fields(i)
			if (f.len >= 5)
				ads += list(list("index" = i, "title" = f[2], "price" = f[3], "seller" = f[4], "body" = f[5], "mine" = f[4] == me ? 1 : 0))
	return list("servers" = server_names(servers), "server" = S ? S.hostname() : "", "ads" = ads, "moderator" = S == src ? 1 : 0,
		"max_ads" = COMPUTER_MARKET_ADS, "max_title" = COMPUTER_MAIL_SUBJECT_MAX, "max_body" = COMPUTER_POST_BODY_MAX)

/// Builds the interface data for the registry program.
/obj/structure/modular_computer/proc/registry_data()
	var/list/servers = lan_servers(COMPUTER_SERVICE_REGISTRY)
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_REGISTRY)
	var/list/books = list()
	var/list/entries = list()
	var/query = findtext(view_item, "?") == 1 ? copytext(view_item, 2) : ""
	if (S)
		var/obj/item/computer_module/D = S.drive()
		for (var/i in D.records_of("reg"))
			var/list/f = D.record_fields(i)
			if (f.len < 5)
				continue
			books |= f[2]
			var/show = query ? (findtext(f[3], query) || findtext(f[4], query)) : (f[2] == view_item)
			if (show)
				entries += list(list("index" = i, "book" = f[2], "id" = f[3], "holder" = f[4], "notes" = f[5]))
	return list("servers" = server_names(servers), "server" = S ? S.hostname() : "", "books" = books, "book" = query ? "" : view_item,
		"query" = query, "entries" = entries, "clerk" = S == src ? 1 : 0, "max_field" = COMPUTER_REGISTRY_FIELD_MAX, "max_notes" = COMPUTER_POST_BODY_MAX)

/// Handles a site program action from H, returning an error message on failure.
/obj/structure/modular_computer/proc/site_action(action, list/params, mob/living/human/H, key, index)
	var/value = params ? params["value"] : null
	switch (action)
		if ("web_open")
			var/obj/structure/modular_computer/S = lan_find(computer_clean_hostname(value), COMPUTER_SERVICE_WEB)
			if (!S)
				return "No web site answers at that hostname."
			view_server = S.hostname()
			view_item = (("INDEX" in computer_site_pages(S.drive())) ? "INDEX" : "")
			return ""
		if ("web_page")
			var/obj/structure/modular_computer/S = lan_find(view_server, COMPUTER_SERVICE_WEB)
			var/page = computer_clean_file_name("[params["page"]]")
			if (!S || !(page in computer_site_pages(S.drive())))
				return "That page is not there."
			view_item = page
			return ""
		if ("web_back")
			if (view_item)
				view_item = ""
			else
				view_server = ""
			return ""
		if ("market_join", "registry_join")
			view_server = computer_clean_hostname(value)
			view_item = ""
			return ""
		if ("market_post")
			return market_post(params, H, key)
		if ("market_delete")
			var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_MARKET)
			var/list/f = S ? S.drive().record_fields(index) : null
			if (!f || f[1] != "ad" || f.len < 5)
				return "That listing is gone."
			if (f[4] != hostname() && S != src)
				return "Only the seller or the market's console can take a listing down."
			S.drive().delete_record(index)
			return "Listing removed."
		if ("registry_book")
			view_item = computer_clean_text(params["book"], COMPUTER_REGISTRY_FIELD_MAX)
			return ""
		if ("registry_search")
			var/query = computer_clean_text(params["query"], COMPUTER_REGISTRY_FIELD_MAX)
			view_item = length(query) ? "?[query]" : ""
			return ""
		if ("registry_save")
			return registry_save(params, key, index)
		if ("registry_delete")
			if (!hosts_service(COMPUTER_SERVICE_REGISTRY))
				return "Only the registry's own console can strike entries."
			var/list/f = drive().record_fields(index)
			if (!f || f[1] != "reg")
				return "That entry is gone."
			drive().delete_record(index)
			computer_log(key, "struck registry entry [f.len >= 3 ? f[3] : ""] on [hostname()]")
			return "Entry struck."
		if ("home_hub", "home_command")
			return smarthome_action(action, params, H, key)
	return ""

/// Posts a market advert from H to the viewed market server, returning an error message on failure.
/obj/structure/modular_computer/proc/market_post(list/params, mob/living/human/H, key)
	if (computer_muted(H))
		return "You cannot post right now."
	var/obj/structure/modular_computer/S = viewed_server(COMPUTER_SERVICE_MARKET)
	if (!S)
		return "There is no market on the network."
	var/title = computer_clean_text(params["title"], COMPUTER_MAIL_SUBJECT_MAX)
	var/price = computer_clean_text(params["price"], COMPUTER_REGISTRY_FIELD_MAX)
	var/body = computer_clean_text(params["body"], COMPUTER_POST_BODY_MAX)
	if (!length(title) || !length(price))
		return "A listing needs a title and a price."
	var/obj/item/computer_module/D = S.drive()
	if (D.records_of("ad").len >= COMPUTER_MARKET_ADS)
		return "The market is full."
	var/refusal = computer_send_refusal(key, TRUE)
	if (refusal != "")
		return refusal
	var/reason = D.add_record(list("ad", title, price, hostname(), body))
	if (reason != "")
		return reason
	computer_log(key, "listed on market [S.hostname()] from [hostname()]: [title] for [price]")
	refresh_lan("market", S)
	return "Listed."

/// Saves a registry entry from params, returning an error message on failure.
/obj/structure/modular_computer/proc/registry_save(list/params, key, index)
	if (!hosts_service(COMPUTER_SERVICE_REGISTRY))
		return "Only the registry's own console can write entries."
	var/book = uppertext(computer_clean_text(params["book"], COMPUTER_REGISTRY_FIELD_MAX))
	var/id = computer_clean_text(params["id"], COMPUTER_REGISTRY_FIELD_MAX)
	var/holder = computer_clean_text(params["holder"], COMPUTER_REGISTRY_FIELD_MAX)
	var/notes = computer_clean_text(params["notes"], COMPUTER_POST_BODY_MAX)
	if (!length(book) || !length(id))
		return "An entry needs a book and a number or name."
	var/obj/item/computer_module/D = drive()
	var/list/fields = list("reg", book, id, holder, notes)
	if (index)
		var/list/f = D.record_fields(index)
		if (!f || f[1] != "reg")
			return "That entry is gone."
		var/reason = D.set_record(index, fields)
		if (reason != "")
			return reason
	else
		if (D.records_of("reg").len >= COMPUTER_REGISTRY_ENTRIES)
			return "The registry is full."
		var/reason = D.add_record(fields)
		if (reason != "")
			return reason
	computer_log(key, "registry [hostname()] [index ? "amended" : "entered"] [book] [id]: [holder]")
	view_item = book
	return "Entry saved in [book]."
