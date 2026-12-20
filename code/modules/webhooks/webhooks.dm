/// Sends a runtime error message to the webhook, with optional related ckeys.
/proc/webhook_send_runtime(message, ckey = "", ckey2 = "") //when server logging gets fucked up, discord bot saves the day
	var/list/query = list("message" = message, "ckey" = ckey, "ckey2" = ckey2)
	webhook_send("runtimemessage", query)

/// Sends an attack log message to the webhook, with optional related ckeys.
/proc/webhook_send_attacklog(message, ckey = "", ckey2 = "")
	var/list/query = list("message" = message, "ckey" = ckey, "ckey2" = ckey2)
	webhook_send("attacklogmessage", query)

/// Sends an admin log message from ckey to the webhook.
/proc/webhook_send_alog(ckey = "", message)
	var/list/query = list("ckey" = ckey, "message" = message)
	webhook_send("alogmessage", query)

// Staff channel line for CivilizationBot. kind is asay, ahelp, mhelp or adminpm;
// from_staff is TRUE when an admin wrote it. staff_online counts online
// admins and moderators, so the bot only pings @Admin when nobody can answer
// and never for staff's own lines.
/// Sends an admin chat message to the webhook, noting whether it came from staff and how many staff are online.
/proc/webhook_send_asay(ckey, message, kind = "asay", from_staff = FALSE)
	var/list/query = list("ckey" = ckey, "message" = message, "kind" = kind, "from_staff" = from_staff ? TRUE : FALSE, "staff_online" = webhook_staff_online())
	webhook_send("asaymessage", query)

/// Returns the number of online admins and moderators.
/proc/webhook_staff_online()
	. = 0
	for (var/client/C in admins)
		if (C.holder && (C.holder.rights & (R_ADMIN|R_MOD)))
			.++

/// Sends an OOC chat message from ckey to the webhook.
/proc/webhook_send_ooc(ckey, message)
	var/list/query = list("ckey" = ckey, "message" = message)
	webhook_send("oocmessage", query)

// Join-screen chat (new_player Say) for CivilizationBot's lobby channel. The
// bot adds the time and "LOBBY" tag itself.
/// Sends a lobby chat message from ckey to the webhook.
/proc/webhook_send_lobby(ckey, message)
	var/list/query = list("ckey" = ckey, "message" = message)
	webhook_send("lobbymessage", query)

/// Sends an in character chat message from ckey to the webhook.
/proc/webhook_send_ic(ckey, message)
    var/list/query = list("ckey" = ckey, "message" = message)
    webhook_send("icmessage", query)

/// Sends a garbage collection report message to the webhook.
/proc/webhook_send_garbage(ckey, message)
	var/list/query = list("ckey" = ckey, "message" = message)
	webhook_send("garbage", query)

// resumed tells the bot this round was loaded from a save, not freshly started.
/// Sends a round start notice to the webhook, noting whether the round was resumed from a save.
/proc/webhook_send_round_start(round = "", resumed = FALSE)
    var/list/query = list("round" = round, "resumed" = resumed ? TRUE : FALSE)
    webhook_add_region(query)
    webhook_add_map(query)
    webhook_send("round_start", query)

// Round notices name the map (Val, 2026-12-20): "map_name" is the map's title, or its ID
// when it has none, so the Discord line says which map the new round is on.
/// Adds the current map's name to query when a map is loaded. Returns query.
/proc/webhook_add_map(list/query)
	if(!islist(query) || !map) return query
	var/name = istext(map.title) && length(map.title) ? map.title : map.ID
	if(istext(name) && length(name)) query["map_name"] = copytext(name, 1, 81)
	return query

// One announcement per process, only after startup has chosen its identity.
var/global/round_start_announced = FALSE
/// Announces the round start once, logging it and notifying the webhook. Returns TRUE the first time.
/proc/announce_round_start_once(resumed = FALSE)
	if(round_start_announced || !istext(game_id) || !length(game_id)) return FALSE
	round_start_announced = TRUE // Reserve before the asynchronous webhook dispatch.
	var/oocdiary = file("ooc.log")
	oocdiary << "> \[[time_stamp()]] [resumed ? "Resumed round [game_id] from save" : "New round [game_id] starting"]!"
	webhook_send_round_start(game_id, resumed)
	return TRUE

/// Announces a round restored from a save once, if its saved identity matches. Returns TRUE when announced.
/proc/announce_restored_round_once()
	// Legacy saves have no historical identity. Never present a generated ID as
	// the restored one, or announce a generation that no longer matches.
	try
		var/list/state = map_storage.read_round_state()
		if(!state.len || state["game_id"] != game_id)
			world.log << "Round-start announcement suppressed: saved identity is unavailable or differs."
			return FALSE
	catch
		world.log << "Round-start announcement suppressed: saved identity could not be validated."
		return FALSE
	return announce_round_start_once(TRUE)

// World save notices for Discord (Val, 2026-11-11): "started" when a save
// begins, then "completed" or "failed". started is the save's world.timeofday
// start; seconds is its wall time, as in the "World save: total took" log line.
// Delivery is asynchronous and never delays or fails the save itself.
/// Sends a world save event to the webhook, with how long the save took when started is given.
/proc/webhook_send_world_save(event, shutdown = FALSE, started = null)
	if(!webhook_enabled()) return
	var/list/query = list("event" = event, "round" = istext(game_id) ? game_id : "", "shutdown" = shutdown ? TRUE : FALSE)
	if(isnum(started))
		var/elapsed = world.timeofday - started
		if(elapsed < 0) elapsed += 864000 // midnight wrap
		query["seconds"] = round(elapsed / 10, 0.1)
	webhook_add_region(query)
	try
		webhook_send("world_save", query)
	catch
		world.log << "World save notice could not be queued."

// Region notices name their region (Val, 2026-11-18): every region of a group posts to the
// same bot server, so round, save and shutdown lines say which region they are about.
// "region" is the region id and "region_name" its display name; both are left out
// when this world is not part of a region group.
/// Adds the shard region and name to query when the server is part of a shard group. Returns query.
/proc/webhook_add_region(list/query)
	if(!islist(query) || !shard_group || !shard_group.enabled || !istext(shard_group.region)) return query
	query["region"] = shard_group.region
	if(istext(shard_group.name) && length(shard_group.name)) query["region_name"] = copytext(shard_group.name, 1, 81)
	return query

/// Sends a player login notice to the webhook.
/proc/webhook_send_login(ckey, ip = "", cid = "")
    var/list/query = list("ckey" = ckey, "ip" = ip, "cid" = cid)
    webhook_send("login", query)

/// Sends a player logout notice to the webhook.
/proc/webhook_send_logout(ckey)
    var/list/query = list("ckey" = ckey)
    webhook_send("logout", query)

// Webhooks leave the game loop (2026-11-07). world.Export blocks the whole
// server until the bot answers, spawn() or not, and one IC say line is one
// Export, so a busy table stalled every tick on the bot's round trip. Requests
// queue here and go out through rust_g's asynchronous HTTP, one at a time in
// order, checked once a tick. The game never waits on the bot again.
#define WEBHOOK_QUEUE_LIMIT 500
#define WEBHOOK_REQUEST_TICKS 100 // ticks one request may take before it is abandoned

var/global/datum/webhook_dispatcher/webhook_dispatcher = new

/datum/webhook_dispatcher
	var/list/queue = list()
	var/running = FALSE
	var/sent = 0
	var/failed = 0
	var/dropped = 0 // oldest requests discarded because the bot fell too far behind
	var/blocking = FALSE // rust_g refused: fall back to world.Export, as before 2026-11-07

/// Adds a request to the send queue, dropping the oldest when full. Returns TRUE when queued.
/datum/webhook_dispatcher/proc/enqueue(query)
	if (!istext(query) || !length(query))
		return FALSE
	if (queue.len >= WEBHOOK_QUEUE_LIMIT)
		queue.Cut(1, 2)
		dropped++
		if (dropped == 1 || !(dropped % 100))
			world.log << "Webhooks: the bot is not keeping up; [dropped] requests dropped so far."
	queue += query
	if (!running)
		running = TRUE
		drain()
	return TRUE

/// Sends queued requests one after another and counts successes and failures.
/datum/webhook_dispatcher/proc/drain()
	set waitfor = FALSE
	while (queue.len)
		var/query = queue[1]
		queue.Cut(1, 2)
		if (deliver(query))
			sent++
		else
			failed++
	running = FALSE

// TRUE when the bot answered. Only the request in flight is checked, once a
// tick; a request the bot has not answered after WEBHOOK_REQUEST_TICKS is
// abandoned so one hung bot cannot hold the queue.
/// Sends one request, asynchronously unless blocking. Returns TRUE when it was sent.
/datum/webhook_dispatcher/proc/deliver(query)
	if (blocking)
		return islist(world.Export(query))
	var/datum/http_request/R = new
	R.prepare(RUSTG_HTTP_METHOD_GET, query, "", list())
	try
		R.begin_async()
	catch
		// No rust_g at all: deliver the way webhooks always were, and say so once.
		blocking = TRUE
		world.log << "Webhooks: rust_g is unavailable; webhooks block the server again."
		return islist(world.Export(query))
	for (var/i in 1 to WEBHOOK_REQUEST_TICKS)
		if (R.is_complete())
			break
		sleep(1)
	if (!R.is_complete())
		return FALSE
	var/datum/http_response/response = R.into_response()
	return !response.error

// One line for the Debug Controller and the status probe.
/// Returns a one line text of queue, sent, failed and dropped counts.
/datum/webhook_dispatcher/proc/summary()
	return "queued [queue.len], sent [sent], failed [failed], dropped [dropped][blocking ? ", blocking fallback" : ""]"

#undef WEBHOOK_QUEUE_LIMIT
#undef WEBHOOK_REQUEST_TICKS

// TRUE when this world posts to CivilizationBot (WEBHOOK_CAN_FIRE with an address and key).
/// Returns TRUE when the webhook is configured and allowed to fire.
/proc/webhook_enabled()
	return config && config.webhook_can_fire && config.webhook_address && config.webhook_key ? TRUE : FALSE

/// Queues a webhook call with the given method and data. Does nothing when webhooks are disabled.
/proc/webhook_send(method, data)
	if (!webhook_enabled())
		return

	var/query = "[config.webhook_address]?key=[config.webhook_key]&method=[method]&data=[url_encode(json_encode(data))]"
	webhook_dispatcher.enqueue(query)
