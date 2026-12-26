// Native launcher presence probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/launcher_presence/launcher_presence.dm:
// join-link keys, keys carried on travel links, the topic answer for players
// here, sent on and seen in peer answers, and the per-id limiter. Clients are
// stood in for by a plain datum (no client can connect to a probe).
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
/obj/map_metadata/presence_probe
	title = "Probe Map"
/obj/map_metadata/presence_probe/New()
	map = src
/datum/presence_probe_client
var/presence_failures = 0
var/presence_runtime_error = FALSE
/proc/presence_check(condition, label)
	if (!condition)
		presence_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	presence_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		new /obj/map_metadata/presence_probe
		presence_topic_checks()
		presence_link_checks()
		presence_answer_checks()
	catch(var/exception/e)
		presence_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = presence_failures, "runtime_error" = presence_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

var/presence_good_key = "abcdefghijklmnopqrstuvwxyzABCDEF0123456789_-"

/proc/presence_topic_checks()
	var/good = presence_good_key
	presence_check(presence_key_from_topic("civ13_presence=[good]") == good, "a launcher join link carries its presence key")
	presence_check(presence_key_from_topic("civ13_voice=x&civ13_presence=[good]") == good, "next to other launcher keys")
	presence_check(presence_key_from_topic("gateway_room=1&civ13_presence=[good]") == good, "after a travel hint")
	presence_check(!presence_key_from_topic("civ13_presence=short"), "a short key is ignored")
	presence_check(!presence_key_from_topic("civ13_presence=[good]%20x"), "a key with other characters is ignored")
	presence_check(!presence_key_from_topic("civ13_presence=[good][good]"), "a key over 64 characters is ignored")
	presence_check(length(presence_poll_id(good)) == 40 && presence_poll_id(good) != good, "the launcher asks with a hash, not the key")
	presence_check(presence_peer_id(presence_poll_id(good)) != presence_poll_id(good), "peers see another hash")

/proc/presence_link_checks()
	var/datum/launcher_presence/civ13/P = new
	var/good = presence_good_key
	presence_check(P.carry(good, "byond://host:1714", "gaia") == "byond://host:1714?civ13_presence=[good]", "a plain link gets the key as its query")
	presence_check(P.carry(good, "byond://host:1714?gateway_room=1", "gateway") == "byond://host:1714?gateway_room=1&civ13_presence=[good]", "a link with a query gets it appended")
	var/list/sent = P.sent[presence_poll_id(good)]
	presence_check(islist(sent) && sent[1] == "gateway", "the newest send is recorded")
	presence_check(P.carry(null, "byond://host:1714", "gaia") == "byond://host:1714", "no key, no change")
	presence_check(!launcher_presence_link(null, "byond://host:1714", "gaia") || launcher_presence_link(null, "byond://host:1714", "gaia") == "byond://host:1714", "no client, no change")

/proc/presence_answer_checks()
	var/datum/launcher_presence/civ13/P = new
	launcher_presence_instance = P
	var/poll = presence_poll_id(presence_good_key)
	var/list/answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["v"] == 1 && answer["found"] == 0, "an unknown player is not found")
	presence_check(P.handle_topic(list("civ13_presence" = poll)) == "", "a second ask inside the gap gets nothing")
	presence_check(P.handle_topic(list("civ13_presence" = "nothex")) == "", "a malformed id gets nothing")

	// A player here, without a region group (a TDM server).
	shard_group.enabled = FALSE
	P.clients[poll] = new /datum/presence_probe_client
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["found"] == 1 && answer["map"] == "Probe Map" && isnull(answer["region"]), "a player here gets this map")

	// A region group: here, sent on, then seen in a peer's answer.
	shard_group.enabled = TRUE
	shard_group.region = "gateway"
	shard_group.name = "Gateway"
	shard_group.peers = list("gaia" = list("name" = "Gaia", "map" = "Gaia Map", "state" = "UP", "checked" = 0, "presence" = list()),
		"europe" = list("name" = "Europe", "map" = "Europe Map", "state" = "UP", "checked" = 0, "presence" = list()))
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["region"] == "Gateway" && answer["map"] == "Probe Map", "a player here gets this region and map")
	presence_check(presence_peer_id(poll) in P.peer_ids(), "describe lists the player's peer id")
	presence_check(!(poll in P.peer_ids()), "describe never lists the poll id itself")

	P.clients -= poll
	P.carry(presence_good_key, "byond://host:1714", "gaia")
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["region"] == "Gaia" && answer["map"] == "Gaia Map", "a player sent on is placed where they were sent")

	var/list/europe = shard_group.peers["europe"]
	europe["presence"] = launcher_presence_clean_ids(list(presence_peer_id(poll), "bad id", 5))
	europe["checked"] = world.time + 10
	presence_check(length(europe["presence"]) == 1, "peer lists keep only well-formed ids")
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["region"] == "Europe" && answer["map"] == "Europe Map", "a newer peer answer wins over an older send")

	europe["state"] = "DOWN"
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["region"] == "Gaia", "a peer that is down is not believed")

	P.carry(presence_good_key, "byond://host:1714", "gateway")
	P.answer_next.Cut()
	answer = json_decode(P.handle_topic(list("civ13_presence" = poll)))
	presence_check(answer["found"] == 0, "sent here but not arrived is not found")
