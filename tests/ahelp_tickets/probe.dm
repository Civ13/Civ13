// Native probe of the Discord line, included by tests/ecology_spawning/run_linux.py, never by the
// game DME: admin help tickets, the requests they queue for the bot, and the record files the bot
// writes back (code/modules/admin/verbs/ahelp_tickets.dm, code/modules/webhooks/).
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf/floor/plating
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/client/New()
	del(src)
	return

var/tickets_failures = 0
var/tickets_runtime_error = FALSE

/proc/tickets_check(condition, label)
	if (!condition)
		tickets_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	tickets_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		if (!config)
			config = new /datum/configuration
		tickets_probe()
	catch(var/exception/e)
		tickets_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = tickets_failures, "runtime_error" = tickets_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/// Returns the data of the last queued request with this method, or null.
/proc/tickets_last(method)
	var/list/queue = discord_bridge().queue
	if (!length(queue))
		return null
	var/query = queue[queue.len]
	if (!findtext(query, "&method=[method]&data="))
		return null
	return json_decode(url_decode(splittext(query, "&data=")[2]))

/proc/tickets_probe()
	var/datum/discord_bridge/bridge = discord_bridge()
	var/datum/discord_tickets/desk = discord_tickets()
	tickets_check(istype(bridge, /datum/discord_bridge/civ13) && istype(desk, /datum/discord_tickets/civ13), "Civ13's own types answer")
	bridge.running = TRUE // nothing is sent; requests stay in the queue

	config.webhook_can_fire = FALSE
	config.webhook_address = "http://127.0.0.1:1/webhook/probe"
	config.webhook_key = "a&b"
	webhook_send("oocmessage", list("message" = "x"))
	tickets_check(!length(bridge.queue), "nothing is queued while webhooks are off")
	config.webhook_can_fire = TRUE
	webhook_send_ooc("alice", "50% & more")
	var/list/sent = tickets_last("oocmessage")
	tickets_check(sent && sent["message"] == "50% & more" && findtext(bridge.queue[1], "http://127.0.0.1:1/webhook/probe?key=a%26b&") == 1, "a chat line is queued whole, with the key encoded")

	game_id = "probe"
	shard_group = new
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	shard_group.name = "Gaia"
	var/datum/discord_ticket/T = desk.note("alice", "Alice", "ahelp", "Alice", "help")
	sent = tickets_last("ticket")
	tickets_check(T && T.id == "probe-1" && sent["event"] == "open" && sent["id"] == T.id && sent["staff_online"] == 0, "an admin help opens a ticket named after the round")
	tickets_check(sent["region"] == "gaia" && sent["region_name"] == "Gaia", "and names its region")

	text2file("Mod:::alice:::resolved:::probe-9\n", "SQL/discord2ticket.txt")
	bridge.poll()
	tickets_check(T.state == "open" && !fexists("SQL/discord2ticket.txt"), "a button of another ticket closes nothing")
	text2file("<b>Mod</b>:::Alice:::resolved:::probe-1\n", "SQL/discord2ticket.txt")
	bridge.queue = null
	bridge.poll()
	tickets_check(T.state == "resolved" && !findtext(T.closed_by, "<") && findtext(T.closed_by, "(Discord)"), "its own button closes it, with the name escaped")
	// The admin log line does go out; the ticket's own change does not.
	tickets_check(!findtext(json_encode(bridge.queue), "&method=ticket&"), "a close from Discord is not echoed to Discord")

	for (var/name in list("ooc", "lobby", "admin", "dm", "ban", "unban"))
		tickets_check(bridge.handlers[name] ? TRUE : FALSE, "discord2[name].txt has a reader")
		text2file("one field only\n", "SQL/discord2[name].txt")
	bridge.poll()
	var/left = 0
	for (var/name in bridge.handlers)
		left += fexists("SQL/discord2[name].txt") ? 1 : 0
	tickets_check(!left, "a malformed line reaches no reader and its file is removed")
	text2file("Mod:::No Body:::hello\n", "SQL/discord2dm.txt")
	tickets_check(bridge.poll() == 1, "a private message to somebody who has left is dropped quietly")
	tickets_check(discord_record_ckey("Some_One Else") == "someoneelse" && discord_record_ckey("d:123") == "d:123", "names staff type become account keys, Discord accounts included")
	tickets_check(discord_record_name("<i>[jointext(new /list(60), "x")]") && !findtext(discord_record_name("<i>x"), "<"), "Discord names are escaped")
