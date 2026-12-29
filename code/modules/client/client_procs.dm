	////////////
	//SECURITY//
	////////////
#define UPLOAD_LIMIT		100000000	//Restricts client uploads to the server to 1000MB //Boosted this thing. What's the worst that can happen?
#define ABSOLUTE_MIN_CLIENT_VERSION 512
#define REAL_MIN_CLIENT_VERSION 516
#define PLAYERCAP 200
	/*
	When somebody clicks a link in game, this Topic is called first.
	It does the stuff in this proc and  then is redirected to the Topic() proc for the src=[0xWhatever]
	(if specified in the link). ie locate(hsrc).Topic()

	Such links can be spoofed.

	Because of this certain things MUST be considered whenever adding a Topic() for something:
		- Can it be fed harmful values which could cause runtimes?
		- Is the Topic call an admin-only thing?
		- If so, does it have checks to see if the person who called it (usr.client) is an admin?
		- Are the processes being called by Topic() particularly laggy?
		- If so, is there any protection against somebody spam-clicking a link?
	If you have any  questions about this stuff feel free to ask. ~Carn
	*/
/client/Topic(href, href_list, hsrc)
	// Chat connection watchdog ping (interface/chat/chat.html). Answered
	// before anything else so a client between mobs still gets its reply.
	if (href_list["chat_ping"])
		src << output("1", "browser_chat:chatPong")
		// A page that pings is loaded and listening. When this world never
		// heard its chat_ready (the page outlived a handover or reboot, or the
		// ready link was lost), deliver the held messages now instead of
		// queueing every new line forever.
		if (chat && !chat.is_ready)
			chat.on_ready()
		return
	// Also ahead of the mob check: it only flushes this client's own chat, and
	// a client still between mobs (a reconnect into a restored world) must not
	// lose it.
	if (href_list["chat_ready"])
		if (chat)
			chat.on_ready()
		return
	// The Remembered Computers page, also before a guest has a mob (code/modules/accounts/device_login.dm).
	if (href_list["device_login"])
		device_login_topic(href_list)
		return
	// A chat line the page wants translated (code/modules/chat/chat_translate.dm).
	if (href_list["chat_translate"])
		chat_translator().handle_topic(src, href_list)
		return
	// The reader changed Translate chat or My language in the chat window.
	if (href_list["chat_translate_pref"])
		chat_translator().save_reader_choice(src, href_list["chat_translate_pref"], href_list["lang"], href_list["scope"])
		return

	if (!usr || usr != mob)	//stops us calling Topic for somebody else's client. Also helps prevent usr=null
		return

	//search the href for script injection
	if ( findtext(href,"<script",1,0) )
		world.log << "Attempted use of scripts within a topic call, by [src]"
		message_admins("Attempted use of scripts within a topic call, by [src]", src)
		//del(usr)
		return

	//Admin PM
	if (href_list["priv_msg"])
		var/client/C = locate(href_list["priv_msg"])
		if (ismob(C)) 		//Old stuff can feed-in mobs instead of clients
			var/mob/M = C
			C = M.client
		cmd_admin_pm(C,null)
		return

	if (href_list["priv_msg_discord"])
		var/txtinput = input("Write your reply to [pm_sender]:") as text
		cmd_admin_pm_todiscord(pm_sender,txtinput)
		return

	//Logs all hrefs
	if (config && config.log_hrefs && href_logfile)
		href_logfile << "<small>[time2text(world.timeofday,"hh:mm")] [src] (usr:[usr])</small> || [hsrc ? "[hsrc] " : ""][href]<br>"

	switch(href_list["_src_"])
		if ("holder")	hsrc = holder
		if ("usr")		hsrc = mob
		if ("prefs")		return prefs.process_link(usr,href_list)
		if ("vars")		return view_var_Topic(href,href_list,hsrc)

	// The legacy crafting browser submits work directly to the held stack.
	// Recipe browsing and programmatic stack Topic calls never enter this branch.
	if (istype(hsrc, /obj/item/stack) && href_list["make"])
		agent_human_input()
	..()	//redirect to hTopic()

/client/proc/handle_spam_prevention(var/message, var/mute_type)
	if (config.automute_on && !holder && last_message == message)
		last_message_count++
		if (last_message_count >= SPAM_TRIGGER_AUTOMUTE)
			to_chat(src, "<span class = 'red'>You have exceeded the spam filter limit for identical messages. An auto-mute was applied.</span>")
			cmd_admin_mute(mob, mute_type, TRUE)
			return TRUE
		if (last_message_count >= SPAM_TRIGGER_WARNING)
			to_chat(src, "<span class = 'red'>You are nearing the spam filter limit for identical messages.</span>")
			return FALSE
	else
		last_message = message
		last_message_count = FALSE
		return FALSE

//This stops files larger than UPLOAD_LIMIT being sent from client to server via input(), client.Import() etc.
/client/AllowUpload(filename, filelength)
	if (filelength > UPLOAD_LIMIT)
		to_chat(src, "<font color='red'>Error: AllowUpload(): File Upload too large. Upload Limit: [UPLOAD_LIMIT/1024]KiB.</font>")
		return FALSE
/*	//Don't need this at the moment. But it's here if it's needed later.
	//Helps prevent multiple files being uploaded at once. Or right after each other.
	var/time_to_wait = fileaccess_timer - world.time
	if (time_to_wait > 0)
		to_chat(src, "<font color='red'>Error: AllowUpload(): Spam prevention. Please wait [round(time_to_wait/10)] seconds.</font>")
		return FALSE
	fileaccess_timer = world.time + FTPDELAY	*/
	return TRUE

	///////////
	//CONNECT//
	///////////
/client/New(TopicData)

	dir = NORTH
	// A launcher join link carries a one-use Discord sign-in ticket; keep it
	// before the topic is dropped (code/modules/accounts/discord_accounts.dm).
	account_ticket = account_ticket_from_topic(TopicData)
	var/voice_topic_key = discord_voice().key_from_topic(TopicData) // code/modules/voice/voice_chat.dm
	var/voice_age = discord_voice().age_from_topic(TopicData) // civ13_age=1: the launcher confirmed Discord's minimum age
	var/midi_topic_key = midi_key_from_topic(TopicData) // code/game/objects/items/devices/instrument_midi.dm
	var/presence_topic_key = presence_key_from_topic(TopicData) // code/modules/launcher_presence/launcher_presence.dm
	device_login_recognise(TopicData) // a guest on a remembered computer gets their own key back
	TopicData = null							//Prevent calls to client.Topic from connect

	if (!(connection in list("seeker", "web")))					//Invalid connection type.
		return null

	if (byond_version < ABSOLUTE_MIN_CLIENT_VERSION)		// seriously out of date client.
		return null

	if (key != world.host)
		// A mine world never takes guests: they hold no character that can travel up (mine_world.dm).
		if ((!config.guests_allowed || mine_world_refuses_guests()) && IsGuestKey(key))
			WWalert(src, "This server doesn't allow guest accounts to play. Please go to http://www.byond.com/ and register for a key.", "Guest Account Detected")
			del(src)
			return

	// Once a handover has been released, retry on the new world; during one, held until it finishes.
	if(!nomads_lifecycle.admit_client(src))
		return null
	agent_control?.player_reconnected(ckey)
	// Anyone connecting means the next update saves first (unplayed_since_load.dm).
	persistence_note_played("[ckey] connected")
	// A frozen region's world.time has not advanced. Re-read the gateway
	// notice before Login can use a cached grant, even during the poll window.
	if (gateway_access_enabled())
		reload_gateway_verified_access(TRUE)
	// A mine world voids a gathered spill before anyone can change it (mine_world.dm).
	mine_world_admit_client(src)
	clients += src
	directory[ckey] = src

	if (processes.client && processes.client.logged_next_normal_respawns[ckey])
		next_normal_respawn = processes.client.logged_next_normal_respawns[ckey]

	//preferences datum - also holds some persistent data for the client (because we may as well keep these datums to a minimum)
	prefs = preferences_datums[ckey]
	var/cached_prefs = !!prefs
	if (prefs)
		if ((prefs.last_ip != public_address()) || (prefs.last_id != computer_id))
			log_admin("[ckey] has logged in from [public_address()] with [computer_id]. (previously logged in from [prefs.last_ip] with [prefs.last_id])")
			webhook_send_garbage(ckey, "[ckey] has logged in from [public_address()] with [computer_id]. (previously logged in from [prefs.last_ip] with [prefs.last_id])")

	if (!prefs)
		prefs = new /datum/preferences(src)
		preferences_datums[ckey] = prefs
	apply_client_fps_preference()

	// Cached account preferences must save through the current connection.
	prefs.client = src
	// In a shard group the file is shared by every region (shared_prefs_path): a
	// player back from another region brings what they changed or finished there.
	if (cached_prefs && shared_prefs_path(ckey))
		prefs.load_preferences()
	// The other account files (sketches, album, nomad reputation) are read again too.
	account_files_arrived(ckey)

	//these are gonna be used for banning
	prefs.last_ip = public_address()
	prefs.last_id = computer_id

	device_login_body()
	. = ..()	//calls mob.Login()


	if (quickBan_rejected("Server"))
		del(src)
		return FALSE

	if (account_ticket)
		account_signin.redeem(src) // returns at once; see set waitfor there

	if (voice_topic_key)
		discord_voice().attach(src, voice_topic_key, voice_age)

	if (midi_topic_key)
		midi_keyboards().attach(src, midi_topic_key)

	if (presence_topic_key)
		launcher_presence().attach(src, presence_topic_key)

	if (byond_version < REAL_MIN_CLIENT_VERSION)		//Out of date client.
		to_chat(src, "<span class = 'danger'><font size = 4>Please upgrade to BYOND [REAL_MIN_CLIENT_VERSION] to play.</font></span>")
		del(src)
		return FALSE

	/*Admin Authorisation: */

	load_admins()

	holder = admin_datums[ckey]

	// this is here because mob/Login() is called whenever a mob spawns in
	if (holder)
		if (ticker && ticker.current_state == GAME_STATE_PLAYING) //Only report this stuff if we are currently playing.
			message_admins("Staff login: [key_name(src)]", key_name(src))

	if (holder)
		holder.associate(src)
		admins |= src
		holder.owner = src

	sleep(1)

	/* we're the key in host.txt.
	 * if there are no admins, and we aren't admin, give us admin
	 * then delete host.txt?
	 */

	if (clients.len >= PLAYERCAP)
		if (!holder)
			to_chat(src, "<span class = 'danger'><font size = 4>The server is full right now, sorry.</font></span>")
			del(src)
			return

	var/host_file_text = file2text("config/host.txt")
	if (ckey(host_file_text) == ckey && !holder)
		holder = new("Host", FALSE, ckey)
		var/datum/admins/A = new/datum/admins(holder.rank, holder.rights, ckey)
		if (directory[ckey])
			A.associate(directory[ckey])

	/* let us profile if we're hosting on our computer OR if we have host perms */
	if (world.host == key || (holder && (holder.rights & R_HOST)))
		control_freak = 0

	if (!holder)

		if (!world_is_open)
			to_chat(src, "<span class = 'userdanger'>The server is currently closed to non-admins.</span>")
			message_admins("[src] tried to log in, but was rejected, the server is closed to non-admins.", src)
			del(src)
			return


	if (custom_event_msg && custom_event_msg != "")
		to_chat(src, "<h1 class='alert'>Custom Event</h1>")
		to_chat(src, "<h2 class='alert'>A custom event is taking place. OOC Info:</h2>")
		to_chat(src, "<span class='alert'>[custom_event_msg]</span>")
		to_chat(src, "<br>")

	if (holder)
		add_admin_verbs()
		admin_memo_show()
	divine_god_role_verbs() // divine_god_role.dm
	watchlist_login(src)
	agent_control.update_handover_verbs(src)

	ensure_hardware_graphics()
	
	send_resources()

	fix_nanoUI()
	device_login_renew()

	chat = new(src)
	chat.load()
	
	init_statpanel()
	watch_browser_panels()
	winset(src, "mainwindow", "macro=macro")
	apply_action_keybindings()
	apply_map_scale_preferences()

	spawn (1)
		log_to_db()
		player_age_logged()
		player_activity.session_start(src)

	spawn (1)
		if (!istype(mob, /mob/new_player))
			show_browse(usr, null, "window=playersetup;")

		if (istype(mob, /mob/living/human))
			human_clients_mob_list |= mob

		else if (istype(mob, /mob/observer))
			observer_mob_list |= mob


	// Ensure we aren't in movementMachine_clients, then add us to it.
	for (var/v in 1 to 20)
		movementMachine_clients -= src
		sleep(1)

	movementMachine_clients += src

// Hardware graphics are needed for the lighting overlays. Region travel
// relinks the same Dream Seeker to another world, and every world used to turn
// hardware mode off and on again at connect: after a few trips the renderer
// came back as a blank black window (Val, 2026-11-22). Leave it alone when it is
// already on; turn it on when it is off, and only kick it off and on again
// when the client says plainly that turning it on did not take.
/client/proc/ensure_hardware_graphics()
	set waitfor = FALSE
	sleep(5) // let the skin finish loading first
	if (!src || winget(src, null, "hwmode") == "true")
		return
	winset(src, null, "command=\".configure graphics-hwmode on\"")
	sleep(5)
	if (!src || winget(src, null, "hwmode") != "false")
		return
	winset(src, null, "command=\".configure graphics-hwmode off\"")
	sleep(1)
	if (src)
		winset(src, null, "command=\".configure graphics-hwmode on\"")

/client/MouseEntered(atom/object, location, control, params)
	UpdateMouseScreenLoc(params)
	object = pointed_on_hill(object, params)
	mouse_x = object ? object.x : 0
	mouse_y = object ? object.y : 0
	update_hover_name(object)

	//////////////
	//DISCONNECT//
	//////////////

/client/proc/UpdateMouseScreenLoc(var/params)
	var/screen_loc_param = params2list(params)["screen-loc"]

	if (screen_loc_param)
		var/list/screen_loc_split = splittext(screen_loc_param, ",")
		if (length(screen_loc_split) >= 2)
			var/list/x_split = splittext(screen_loc_split[1], ":")
			var/list/y_split = splittext(screen_loc_split[2], ":")
			// "[map:]x:px,y:py": the tile and pixel are always the last two parts.
			var/xn = length(x_split)
			var/yn = length(y_split)
			if (xn < 2 || yn < 2)
				return
			var/screen_x = text2num(x_split[xn - 1])
			var/screen_y = text2num(y_split[yn - 1])
			var/pixel_x = text2num(x_split[xn])
			var/pixel_y = text2num(y_split[yn])
			// Publish a complete pointer sample; never splice a new axis into an old pair.
			if (!isnum(screen_x) || !isnum(screen_y) || !isnum(pixel_x) || !isnum(pixel_y))
				return
			mouse_screen_x = screen_x
			mouse_screen_y = screen_y
			mouse_screen_pixel_x = pixel_x
			mouse_screen_pixel_y = pixel_y

/client/MouseMove(object, location, control, params)
	UpdateMouseScreenLoc(params)
	object = pointed_on_hill(object, params)
	update_hover_name(object)
	..()

/client/MouseDrag(src_object,over_object,src_location,over_location,src_control,over_control,params)
	UpdateMouseScreenLoc(params)
	over_object = pointed_on_hill(over_object, params)
	update_hover_name(over_object)
	..()

/client/Del()
	if (CIV13_GEOMETRIC_LOS_CORE && los_context)
		los_context.retire()
	if(CIV13_ROOT_TREE_PRESENTATION && root_tree_presenter)
		root_tree_presenter.retire()
	device_login_body()
	var/mob/living/human/designer = mob
	if (istype(designer))
		designer.retire_train_designer()
		designer.retire_designer_sessions()
	begin_agent_disconnect_protection()
	if (mob)
		var/datum/subtile_pull_pair/paired_move = subtile_pull_ownership.owners[mob]
		if (paired_move && paired_move.controller == src)
			paired_move.lifecycle_stop("controller_deleted", TRUE)
	civ13_player_help().reset_conversation(src)
	discord_voice().detach(src)
	if (midi_key)
		midi_keyboards().detach(src)
	if (presence_key)
		launcher_presence().detach(src)
	if (radio_music_listener)
		radio_music_listener.close(FALSE)
	if (autofire)
		qdel(autofire)
		autofire = null
	human_subtile_release_visuals()
	clear_hover_name()
	// Logout may not see the client on a disconnect, so drop the Look Up
	// masks here too: no global list may keep a deleted client.
	clear_look_up_masks()
	webhook_send_logout(ckey)
	player_activity.session_end(src)
	if (src in clients)
		persistence_note_progress() // what they did after the last save began (unplayed_since_load.dm)

	if (processes.client)
		processes.client.logged_next_normal_respawns[ckey] = next_normal_respawn

	if (holder)
		holder.owner = null
		// A proc-browser call cut off by this disconnect leaves the guard depth raised
		// (href_token.dm); the admin datum is reused on rejoin, so clear it here.
		holder.admin_proc_call_depth = 0
		admins -= src
	directory -= ckey
	clients -= src
	movementMachine_clients -= src // if we're currently in movementMachine_clients, this removes us. If not, it doesn't matter, since we won't be automatically re-added anymore
	observer_mob_list -= mob
	human_clients_mob_list -= mob
	if (processes.ping_track && processes.ping_track.client_ckey_check[ckey])
		processes.ping_track.client_ckey_check -= ckey

	return ..()

/client/proc/getSQL_id()
	return md5(ckey)

/client/proc/log_to_db()
	if (IsGuestKey(ckey))
		return
	var/sql_ip = sql_sanitize_text(public_address())
	if (sql_ip == null)
		sql_ip = "HOST"
	// Shared across regions for alt lookups and IP/computer id bans.
	shared_records.note_connection(ckey, sql_ip, computer_id)
	var/F = file("SQL/playerlogs.txt")
	var/full_logs = file2text(F)
	var/list/full_logs_split = splittext(full_logs, "|\n")
	var/currentage = -1
	var/realtime = time2text(world.realtime,"YYYY/MMM/DD-hh:mm:ss")
	var/list/ips = new/list()
	var/list/cids = new/list()
	for(var/i=1;i<full_logs_split.len;i++)
		var/list/full_logs_split_two = splittext(full_logs_split[i], ";")
		if ("[full_logs_split_two[1]]" == ckey)
			ips.Add(full_logs_split_two[2])
			cids.Add(full_logs_split_two[3])
			currentage = full_logs_split_two[4]

	//Logging player access
	if (currentage == -1)
    //Adding to player logs (ckey;ip;computerid;datetime;realtime|)
		text2file("[ckey];[sql_ip];[computer_id];[num2text(world.realtime, 20)];[realtime]|","SQL/playerlogs.txt")
		player_age = 0
		return
	player_age = (text2num(num2text(world.realtime,20)) - text2num(currentage))
	//Check for IP or CID changes
	if ( (!(ips.Find(public_address()))) || (!(cids.Find(computer_id))) )
		text2file("[ckey];[sql_ip];[computer_id];[currentage];[realtime]|","SQL/playerlogs.txt")
		message_admins("[ckey] has logged in with a new IP or CID, from [public_address()] with [computer_id].", ckey)
		log_admin("[ckey] has logged in with a new IP or CID, from [public_address()] with [computer_id].")
		webhook_send_garbage(ckey, "[ckey] has logged in with a new IP or CID, from [public_address()] with [computer_id].")
	webhook_send_login(ckey, public_address(), computer_id)

#undef UPLOAD_LIMIT

//checks if a client is afk
//3000 frames = 5 minutes
/client/proc/is_afk(duration=3000)
	if (inactivity > duration)	return inactivity
	return FALSE

//Checks if the client game window is minimized
/client/proc/is_minimized()
	return (winget(src, "mainwindow", "is-minimized") == "true")

/client/proc/inactivity2text()
	var/seconds = inactivity/10
	return "[round(seconds / 60)] minute\s, [seconds % 60] second\s"

//send resources to the client. It's here in its own proc so we can move it around easily if need be
/client/proc/send_resources()
#ifdef CORE_HAS_ASSETS
	civ13_assets_on_client_connect(src)
#endif

	getFiles(
		'UI/images/uos94.png',
		'UI/images/uos.png',
		'UI/images/civ13.png',
		'UI/images/favicon.ico',
		)

	spawn (10) //removing this spawn causes all clients to not get verbs.
		if(!src) // client disconnected
			return
#ifdef CORE_HAS_ASSETS
		if (civ13_nanoui_webroot_active(src))
			return
#endif
		//Precache the client with all other assets slowly, so as to not block other browse() calls
		getFilesSlow(src, asset_cache.cache, register_asset = FALSE)

/mob/proc/MayRespawn()
	return FALSE

/client/proc/MayRespawn()
	if (mob)
		return mob.MayRespawn()

	// Something went wrong, client is usually kicked or transferred to a new mob at this point
	return FALSE

/client/verb/character_setup()
	set name = "Character Preferences Setup"
	set category = "OOC"
	if (prefs)
		prefs.ShowChoices(usr)

// for testing
/client/proc/_winset(arg1, arg2)
	winset(src, arg1, arg2)

/client/proc/_winget(arg1, arg2)
	return winget(src, arg1, arg2)

// testing
/client/proc/delme()
	del src

/client/proc/calculate_is_active_non_observer()
	is_active_non_observer = (src && mob && !istype(mob, /mob/observer) && !is_minimized())
	next_calculate_is_active_non_observer = world.time + 600
	return is_active_non_observer

/client/Stat()
	if (world.time < statpanel_next_update)
		return
	..()
	update_statpanel()


/client/verb/fit_viewport()
	set name = "Fit Viewport"
	set category = "OOC"
	set desc = "Resize the map pane so the game fills it with no black bars"

	var/list/sizes = params2list(winget(src, "mainwindow.mainvsplit;mapwindow", "size"))
	var/list/map_size = splittext(sizes["mapwindow.size"], "x")
	var/list/split_size = splittext(sizes["mainwindow.mainvsplit.size"], "x")
	if (length(map_size) < 2 || !length(split_size))
		return
	var/split_width = text2num(split_size[1])
	// A zoom held for a larger view than the player sees (mob_view.dm) stands for stretch-to-fit, and the pane fits the part that is seen.
	var/desired_width = fit_viewport_width(getviewsize(shown_view()), text2num(map_size[2]), view_zoom_held ? 0 : text2num(winget(src, "mapwindow.map", "icon-size")), split_width)
	if (!desired_width || text2num(map_size[1]) == desired_width)
		// Nothing to do
		return

	// A splitter change can move the map under a stationary cursor.
	clear_hover_name()

	// Calculate and apply a best estimate
	// +4 pixels are for the width of the splitter's handle
	var/pct = 100 * (desired_width + 4) / split_width
	winset(src, "mainwindow.mainvsplit", "splitter=[pct]")

	// Apply an ever-lowering offset until we finish or fail
	var/delta
	for(var/safety in 1 to 10)
		var/after_size = winget(src, "mapwindow", "size")
		map_size = splittext(after_size, "x")
		var/got_width = text2num(map_size[1])

		if (got_width == desired_width)
			// success
			map_pane_resized()
			return
		else if (isnull(delta))
			// calculate a probable delta value based on the difference
			delta = 100 * (desired_width - got_width) / split_width
		else if ((delta > 0 && got_width > desired_width) || (delta < 0 && got_width < desired_width))
			// if we overshot, halve the delta and reverse direction
			delta = -delta/2

		pct += delta
		winset(src, "mainwindow.mainvsplit", "splitter=[pct]")

// Width in pixels the map pane needs so the view fills it edge to edge.
// Stretch-to-fit (icon_size 0) follows the pane height; a fixed icon size
// needs exactly view-width tiles. The stat panel and chat keep at least
// FIT_VIEWPORT_MIN_RPANE pixels.
#define FIT_VIEWPORT_MIN_RPANE 200
/proc/fit_viewport_width(list/view_size, map_height, icon_size, split_width)
	if (!length(view_size) || !view_size[2] || !map_height || !split_width)
		return 0
	var/width
	if (icon_size > 0)
		width = view_size[1] * icon_size
	else
		width = round(map_height * view_size[1] / view_size[2])
	return max(1, min(width, split_width - FIT_VIEWPORT_MIN_RPANE))
#undef FIT_VIEWPORT_MIN_RPANE

// Refit once the layout settles. Connecting, logging a mob in and the skin
// restoring its saved size and maximized state all land within a few ticks
// of each other, and a refit against a pane that is still changing moves the
// splitter to the wrong place (the map pane visibly jumps between sizes on
// every reconnect). Every caller asks for a refit through this; only the last
// request in a short window runs, after the client has had time to lay out.
/client/var/fit_viewport_token = 0
/client/proc/fit_viewport_soon()
	set waitfor = FALSE
	if (!is_preference_enabled(/datum/client_preference/fit_viewport))
		return
	var/token = ++fit_viewport_token
	sleep(5)
	if (src && token == fit_viewport_token)
		fit_viewport()

// Called by the skin when the main window is resized or maximized. Window
// resizes arrive in bursts, so only the last one in a short window refits.
/client/verb/on_window_resize()
	set name = "on-window-resize"
	set hidden = TRUE
	// A resize may not emit a mouse exit; wait for a fresh pointer event.
	clear_hover_name()
	fit_viewport_soon()
	map_pane_resized()

// Icons menu: change the map icon size, then refit so no bars are left.
/client/verb/set_map_icon_size(size as num)
	set name = "set-map-icon-size"
	set hidden = TRUE
	if (!(size in list(0, 32, 48, 64, 96, 128)))
		size = 0
	clear_hover_name()
	winset(src, "mapwindow.map", "icon-size=[size]")
	map_icon_size_chosen(size)
	if (prefs)
		prefs.map_icon_size = size
		prefs.save_preferences()
	if (is_preference_enabled(/datum/client_preference/fit_viewport))
		fit_viewport()
