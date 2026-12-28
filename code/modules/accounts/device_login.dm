// Remember this computer (docs/accounts/device-login.md).
//
// A player signed in to BYOND can have this computer remembered. When BYOND later
// fails to sign them in and they arrive as a guest, that computer brings them back to
// their own key, before anything reads who they are.
//
// The proof is a chain of SHA-256 hashes (S/KEY). The page
// (interface/device_login/device_login.html) makes a secret and keeps it in BYOND's
// storage for this server address. This side is given only the end of the chain, and
// each sign-in must show the link before the last one shown. A link works once, and
// neither the network nor the files here ever hold one that still works.
//
// A remembered computer:
// - works for DEVICE_LOGIN_DAYS after the last real BYOND sign-in on it,
// - only on the computer (computer_id) it was made on,
// - never for staff or the host,
// - never while the account plays here from another computer.
// Bans are read after the key is given back, so they hold as they do for that key.
//
// Records are one file per account beside the region folders, so every region knows them.

#define DEVICE_LOGIN_DAYS 30
#define DEVICE_LOGIN_LINKS 1000 // sign-ins one secret is good for
#define DEVICE_LOGIN_RENEW 100 // a real sign-in makes a new secret when fewer are left
#define DEVICE_LOGIN_MAX 8 // remembered secrets for one account
#define DEVICE_LOGIN_LOAD_WAIT 100 // deciseconds for the page to load
#define DEVICE_LOGIN_ARRIVAL_WAIT 600 // the same for a guest who just arrived: no window opens until the game's files are down
#define DEVICE_LOGIN_CHOICE_WAIT 1200 // deciseconds for the player to choose
#define DEVICE_LOGIN_WINDOW "device_login"

/client/var/tmp/device_session = FALSE // signed in by this computer, not by BYOND
/client/var/tmp/device_checked = FALSE
/client/var/tmp/list/device_answer // the page's last message, taken by device_login_wait()
/client/var/tmp/device_busy = FALSE // a talk with the page is under way
/client/var/tmp/datum/weakref/device_body = null // the account's body, without its key until client/New is ready for it
/client/var/tmp/device_managing = FALSE // the player has the Remembered Computers window open

// -- records ------------------------------------------------------------------

/// Returns the file that holds the remembered computers of account, or null for an unusable name.
/proc/device_login_path(account)
	if (!istext(account) || !length(account) || length(account) > 32 || account != ckey(account))
		return null
	var/root = shared_prefs_path(account) ? "../shared-devices" : "data/devices"
	return "[root]/[copytext(account, 1, 2)]/[account].json"

/// Returns TRUE when value is lower-case hex of exactly size characters.
/proc/device_login_hex(value, size)
	var/static/regex/shape = regex(@"^[0-9a-f]+$")
	return istext(value) && length(value) == size && shape.Find(value) ? TRUE : FALSE

/// Returns the remembered computers of account that still work. Each is list("id", "cid", "top", "left", "until", "key").
/proc/device_login_records(account)
	. = list()
	var/path = device_login_path(account)
	if (!path || !fexists(path))
		return
	var/list/saved = null
	try
		saved = json_decode(file2text(path))
	catch
		saved = null
	if (!islist(saved))
		return
	var/now = shared_records.now_unix()
	for (var/list/device in saved)
		if (device_login_hex(device["id"], 32) && device_login_hex(device["top"], 64) && istext(device["cid"]) && length(device["cid"]) \
			&& isnum(device["left"]) && device["left"] > 1 && ckey(device["key"]) == account && shared_records.unix_after(device["until"], now))
			. += list(device)

/// Writes the remembered computers of account. Returns FALSE when they could not be written.
/proc/device_login_save(account, list/devices)
	var/path = device_login_path(account)
	if (!path)
		return FALSE
	if (!length(devices))
		return !fexists(path) || fdel(path)
	var/text = json_encode(devices)
	var/temp = "[path].tmp"
	if (fexists(temp))
		fdel(temp)
	text2file(text, temp)
	. = fcopy(temp, path)
	fdel(temp)
	if (!.)
		log_admin("Remembered computers: could not write [path].")

/// Returns the remembered computer with id, for account on the computer cid, or null.
/proc/device_login_find(account, id, cid)
	for (var/list/device in device_login_records(account))
		if (device["id"] == id && device["cid"] == cid)
			return device

/// Uses up one link of a remembered computer's chain. Returns TRUE when proof is the link it asked for.
/proc/device_login_spend(account, id, cid, proof)
	if (!device_login_hex(proof, 64) || !istext(cid) || !length(cid))
		return FALSE
	var/hashed = null
	try
		hashed = rustg_hash_string(RUSTG_HASH_SHA256, proof)
	catch
		return FALSE // no rust_g on this host
	var/list/devices = device_login_records(account)
	for (var/list/device in devices)
		if (device["id"] != id || device["cid"] != cid || device["top"] != hashed)
			continue
		device["top"] = proof
		device["left"] = device["left"] - 1
		return device_login_save(account, devices) // a link that could not be marked used does not count
	return FALSE

/// Adds a remembered computer for the player's own key, in place of replace (a record id) when given.
/proc/device_login_add(client/C, id, top, replace = null)
	if (!C || !device_login_hex(id, 32) || !device_login_hex(top, 64))
		return FALSE
	var/list/devices = device_login_records(C.ckey)
	for (var/list/device in devices.Copy())
		if (device["id"] == replace || device["id"] == id)
			devices -= list(device)
	while (devices.len >= DEVICE_LOGIN_MAX)
		devices.Cut(1, 2)
	devices += list(list("id" = id, "cid" = C.computer_id, "top" = top, "left" = DEVICE_LOGIN_LINKS, "until" = device_login_until(), "key" = C.key))
	return device_login_save(C.ckey, devices)

/proc/device_login_until()
	return shared_records.unix_add(shared_records.now_unix(), DEVICE_LOGIN_DAYS * 86400)

// -- who may ------------------------------------------------------------------

/// Whether account holds staff rank here or hosts the server: a computer never stands in for those.
/proc/device_login_staff(account)
	load_admins()
	return admin_datums[account] || account == ckey(world.host) || account == ckey(file2text("config/host.txt")) ? TRUE : FALSE

/// Whether BYOND itself signed this player in, over a connection whose address is known.
/// BYOND does not check keys on connections from the host's own machine. The relay's look the
/// same, and count only when the last world routed this very key here.
/client/proc/device_login_genuine()
	return !device_session && !IsGuestKey(key) && computer_id && public_address() && !local_connection() ? TRUE : FALSE

// -- talking to the page ------------------------------------------------------

/client/proc/device_login_open()
	device_answer = null
	winset(src, null, list("browser-options" = "+byondstorage")) // a list: in plain text the + would be read as a space
	show_browse(src, 'interface/device_login/device_login.html', "window=[DEVICE_LOGIN_WINDOW];size=440x330")
	winset(src, DEVICE_LOGIN_WINDOW, "is-visible=false")

/client/proc/device_login_close()
	device_managing = FALSE
	show_browse(src, null, "window=[DEVICE_LOGIN_WINDOW]")

/client/proc/device_login_tell(what, list/data)
	src << output(list2params(list(json_encode(data))), "[DEVICE_LOGIN_WINDOW].browser:[what]")

// Waits for the page's next message. Null when none came, or the player left.
/client/proc/device_login_wait(wait)
	var/until = world.time + wait
	while (src && !device_answer && world.time < until)
		sleep(1)
	if (!src)
		return null
	. = device_answer
	device_answer = null

// Opens the page and returns its first message, or null.
/client/proc/device_login_hello(wait = DEVICE_LOGIN_LOAD_WAIT)
	device_login_open()
	return device_login_wait(wait)

// Every message of the page comes through here, from client/Topic.
/client/proc/device_login_topic(list/href_list)
	if (device_managing && !device_busy)
		device_login_manage(href_list["device_login"])
	else if (device_busy)
		device_answer = href_list

// The page's hello: account -> record id, for each secret this computer holds for this address.
/proc/device_login_known(list/hello)
	. = list()
	if (!istext(hello?["known"]))
		return
	for (var/entry in splittext(copytext(hello["known"], 1, 1000), ","))
		var/dot = findtext(entry, ".")
		var/account = dot ? copytext(entry, 1, dot) : null
		var/id = dot ? copytext(entry, dot + 1) : null
		if (device_login_path(account) && device_login_hex(id, 32))
			.[account] = id

// -- a guest arrives ----------------------------------------------------------

// Holds a guest's client while the page is asked. It has no place, no lists and no login of its own.
/mob/device_wait/New()
	return

/mob/device_wait/Login()
	return

/mob/device_wait/Logout()
	key = null // the key is all that still holds this mob; without it BYOND frees it

// Runs first thing in client/New, before anything there reads the key. A guest on a
// remembered computer is asked whether to go on as that account; a link from one region
// to the next names the account that is travelling, which spares them the question.
/client/proc/device_login_recognise(topic)
	if (device_checked)
		return
	device_checked = TRUE
	if (!config?.device_login || connection != "seeker" || !IsGuestKey(key) || !computer_id)
		return
	device_busy = TRUE
	// Dream Seeker opens no window before it has a mob, and the real one waits for the key.
	mob = new /mob/device_wait
	// No commands while who they are is open, and the preferences they need are not read yet.
	var/list/commands = verbs.Copy()
	verbs -= commands
	var/name = device_login_offer(topic)
	if (!src)
		return
	device_login_close()
	device_busy = FALSE
	verbs += commands
	mob = null
	if (name)
		var/guest = key
		// The account's own body would take the client the moment the key is theirs, ahead of
		// everything client/New sets up. It gets its key back in device_login_body().
		for (var/mob/M in mob_list)
			if (M.ckey == ckey(name))
				device_body = WEAKREF(M)
				M.key = null
				break
		device_session = TRUE
		key = name
		log_admin("Remembered computers: [guest] at [address] is [key], known by computer [computer_id].")

/// Gives the account's body its key back, which puts this client in it. Called where client/New
/// attaches a mob, and by client/Del in case the player left before that.
/client/proc/device_login_body()
	if (device_body)
		var/mob/body = device_body.resolve()
		device_body = null
		if (body)
			body.key = key

/// Offers a guest the accounts this computer is remembered for. Returns the key they proved, or null.
/client/proc/device_login_offer(topic)
	var/list/known = device_login_known(device_login_hello(DEVICE_LOGIN_ARRIVAL_WAIT))
	if (!src)
		return
	var/list/offered = list()
	for (var/account in known)
		var/list/device = device_login_find(account, known[account], computer_id)
		if (device && !device_login_staff(account) && !device_login_elsewhere(account))
			offered += list(list("ckey" = account, "name" = device["key"], "id" = device["id"], "left" = device["left"] - 1))
	if (!offered.len)
		return
	var/list/options = istext(topic) && length(topic) <= 4096 ? params2list(topic) : list()
	var/go_on = ckey(options["device_account"])
	var/named = FALSE
	for (var/list/account in offered)
		if (account["ckey"] == go_on)
			named = TRUE
	if (!named)
		winset(src, DEVICE_LOGIN_WINDOW, "is-visible=true")
	device_login_tell("deviceAsk", list("accounts" = offered, "go_on" = go_on))
	var/list/answer = device_login_wait(DEVICE_LOGIN_CHOICE_WAIT)
	if (src)
		return device_login_settle(answer, offered)

/// Whether account is being played here from another computer.
/client/proc/device_login_elsewhere(account)
	var/client/other = directory[account]
	return other && other != src && other.computer_id != computer_id

/// Checks the page's answer. Returns the key it proved, or null for a guest.
/client/proc/device_login_settle(list/answer, list/offered)
	var/account = answer?["ckey"]
	if (answer?["device_login"] != "continue" && answer?["device_login"] != "forget")
		return
	var/list/chosen = null
	for (var/list/offer in offered)
		if (offer["ckey"] == account && offer["id"] == answer["id"])
			chosen = offer
	if (!chosen || !device_login_spend(account, chosen["id"], computer_id, answer["proof"]))
		log_admin("Remembered computers: a wrong proof for [chosen ? account : "an account that was not offered"] from [public_address()], computer [computer_id].")
		return
	if (answer["device_login"] == "forget")
		var/list/devices = device_login_records(account)
		for (var/list/device in devices.Copy())
			if (device["cid"] == computer_id)
				devices -= list(device)
		device_login_save(account, devices)
		return
	if (device_login_staff(account) || device_login_elsewhere(account)) // it may have changed while they chose
		return
	// Their own connection from a moment ago, not yet dropped.
	var/client/old = directory[account]
	if (old && old != src)
		del(old)
	return chosen["name"]

// Added to the links that take a player to another region. Only spares the question: the
// next region still asks this computer for its proof.
/proc/device_login_link(client/C, url)
	if (!C?.device_session || !istext(url) || !length(url))
		return url
	return "[url][findtext(url, "?") ? "&" : "?"]device_account=[C.ckey]"

// -- signed in by BYOND -------------------------------------------------------

// A real sign-in on a remembered computer keeps it remembered. The page may hold no
// secret for this server address yet (the front door and the regions can have
// different ones) and then makes one.
/client/proc/device_login_renew()
	set waitfor = FALSE
	if (!config?.device_login || device_busy || device_managing || !device_login_genuine() || device_login_staff(ckey))
		return
	var/remembered = FALSE
	for (var/list/device in device_login_records(ckey))
		if (device["cid"] == computer_id)
			remembered = TRUE
	if (!remembered)
		return
	device_busy = TRUE
	var/list/hello = device_login_hello()
	if (!src)
		return
	if (hello && hello["store"] == "1")
		var/id = device_login_known(hello)[ckey]
		var/list/devices = device_login_records(ckey)
		var/kept = FALSE
		remembered = FALSE
		for (var/list/device in devices)
			if (device["cid"] != computer_id)
				continue
			remembered = TRUE
			device["until"] = device_login_until()
			if (device["id"] == id && device["left"] > DEVICE_LOGIN_RENEW)
				kept = TRUE
		if (remembered)
			device_login_save(ckey, devices)
			if (!kept)
				device_login_make(id)
	if (!src)
		return
	device_busy = FALSE
	device_login_close()

// Has the open page make a secret, and keeps the end of its chain. TRUE when both did.
/client/proc/device_login_make(replace = null)
	device_login_tell("deviceMake", list("ckey" = ckey, "links" = DEVICE_LOGIN_LINKS))
	var/list/answer = device_login_wait(DEVICE_LOGIN_LOAD_WAIT)
	if (!src || answer?["device_login"] != "made")
		return FALSE
	return device_login_add(src, answer["id"], answer["top"], replace)

/// Player verb: the window to remember this computer, or forget it.
/client/verb/remembered_computers()
	set name = "Remembered Computers"
	set category = "OOC"
	set desc = "Let this computer sign you in when BYOND's login is down."
	if (!config?.device_login)
		to_chat(src, SPAN_NOTICE("This server does not remember computers."))
		return
	if (IsGuestKey(key))
		to_chat(src, SPAN_WARNING("Sign in to BYOND first. Guests have no account to remember."))
		return
	if (device_busy)
		return
	device_busy = TRUE
	var/list/hello = device_login_hello()
	if (!src)
		return
	device_busy = FALSE
	if (!hello)
		device_login_close()
		to_chat(src, SPAN_WARNING("The window did not open. Try again in a moment."))
		return
	device_managing = TRUE
	device_login_page_id = device_login_known(hello)[ckey]
	device_login_can_store = hello["store"] == "1"
	device_login_show()
	winset(src, DEVICE_LOGIN_WINDOW, "is-visible=true")

/client/var/tmp/device_login_page_id = null // the record id of the secret the open page holds
/client/var/tmp/device_login_can_store = FALSE

/client/proc/device_login_show(told = null)
	var/list/computers = list()
	var/here = FALSE
	for (var/list/device in device_login_records(ckey))
		computers |= device["cid"]
		if (device["cid"] == computer_id)
			here = TRUE
	var/text = "A remembered computer can sign you in as [key] when BYOND's login is down. It works for [DEVICE_LOGIN_DAYS] days after your last BYOND sign-in on it. Anyone who uses this computer could play as you, so leave a shared one out."
	var/can = FALSE
	if (device_session)
		text = "This computer signed you in as [key]. Sign in to BYOND to remember another one."
	else if (device_login_staff(ckey))
		text = "Staff accounts always need BYOND's own login, so no computer can be remembered for [key]."
	else if (!device_login_can_store || !device_login_genuine())
		text = "This computer can't be remembered from this connection."
	else if (here)
		text = "This computer is remembered. It can sign you in as [key] when BYOND's login is down, for [DEVICE_LOGIN_DAYS] days after your last BYOND sign-in on it."
	else
		can = TRUE
	device_login_tell("deviceManage", list("text" = told ? "[told] [text]" : text, "can_remember" = can, "here" = here, "count" = computers.len))

// A button of the Remembered Computers window.
/client/proc/device_login_manage(action)
	var/told = null
	switch (action)
		if ("remember")
			if (!device_login_can_store || !device_login_genuine() || device_login_staff(ckey))
				return
			device_busy = TRUE
			var/made = device_login_make(device_login_page_id)
			if (!src)
				return
			device_busy = FALSE
			if (made)
				log_admin("Remembered computers: [key_name(src)] had computer [computer_id] remembered.")
			else
				told = "That did not work."
		if ("forget_here", "forget_all")
			var/list/devices = device_login_records(ckey)
			for (var/list/device in devices.Copy())
				if (action == "forget_all" || device["cid"] == computer_id)
					devices -= list(device)
			if (!device_login_save(ckey, devices))
				told = "That did not work."
			else
				device_login_tell("deviceDrop", list("ckey" = ckey))
				device_login_page_id = null
				log_admin("Remembered computers: [key_name(src)] had [action == "forget_all" ? "every computer" : "computer [computer_id]"] forgotten.")
		else
			device_login_close()
			return
	device_login_show(told)

#undef DEVICE_LOGIN_DAYS
#undef DEVICE_LOGIN_LINKS
#undef DEVICE_LOGIN_RENEW
#undef DEVICE_LOGIN_MAX
#undef DEVICE_LOGIN_LOAD_WAIT
#undef DEVICE_LOGIN_ARRIVAL_WAIT
#undef DEVICE_LOGIN_CHOICE_WAIT
#undef DEVICE_LOGIN_WINDOW
