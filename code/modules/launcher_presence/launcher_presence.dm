// Launcher Discord presence: which region and map a launcher's player is on.
//
// The launcher joins with byond://host:port?civ13_presence=<key>, a random
// per-join secret. Every region behind the relay shares one public port, so the
// launcher cannot tell from its connection where travel took the player. The
// key rides along on every link this world sends the player through
// (launcher_presence_link), and the launcher asks any world it can reach with
//   ?civ13_presence=<sha1 of "civ13-presence:" + key>
// The answer names the region and map only: never the key, ckey, character or
// position. A world answers for its own players at once, for players it just
// sent on from its own records, and for players in other regions from their
// peer answers (describe() lists sha1 of each poll id, so peers never learn
// one), which are at most a poll interval old.

#define PRESENCE_KEY_MIN_LENGTH 32
#define PRESENCE_KEY_MAX_LENGTH 64
#define PRESENCE_ANSWER_GAP (5 SECONDS) // between answers for one poll id
#define PRESENCE_SENT_KEEP (5 MINUTES) // how long a send here is believed
#define PRESENCE_PEER_IDS_MAX 400

/client/var/tmp/presence_key = null // the launcher's presence secret, never logged

// Made on first use (the global initialiser is at its size limit).
var/global/datum/launcher_presence/launcher_presence = null

/proc/launcher_presence()
	if(!launcher_presence)
		launcher_presence = new
	return launcher_presence

/datum/launcher_presence
	// poll id -> client here
	var/list/clients = list()
	// poll id -> list(region id, world.time) for players this world sent on
	var/list/sent = list()
	// poll id -> world.time of the next answer
	var/list/answer_next = list()

/// Returns the presence key from a join link's topic if it is well formed, otherwise null.
/proc/presence_key_from_topic(topic)
	if(!istext(topic) || !length(topic) || length(topic) > 2048)
		return null
	var/list/params = params2list(topic)
	var/key = params["civ13_presence"]
	if(!istext(key) || length(key) < PRESENCE_KEY_MIN_LENGTH || length(key) > PRESENCE_KEY_MAX_LENGTH)
		return null
	var/static/regex/urlsafe = regex(@"^[A-Za-z0-9_-]+$")
	if(!urlsafe.Find(key))
		return null
	return key

/// Returns what the launcher sends when it asks: never the key itself.
/proc/presence_poll_id(key)
	return sha1("civ13-presence:[key]")

/// Returns what peers see of a poll id: one more hash, so a peer answer never hands one out.
/proc/presence_peer_id(poll_id)
	return sha1("civ13-presence-peer:[poll_id]")

/datum/launcher_presence/proc/attach(client/C, key)
	if(!C || !key)
		return
	detach(C)
	C.presence_key = key
	var/poll_id = presence_poll_id(key)
	clients[poll_id] = C
	sent -= poll_id

/datum/launcher_presence/proc/detach(client/C)
	if(!C || !C.presence_key)
		return
	var/poll_id = presence_poll_id(C.presence_key)
	if(clients[poll_id] == C)
		clients -= poll_id
	C.presence_key = null

// A link that sends C to region id, carrying their launcher's presence key on.
// Records the send so this world can answer until the next peer poll sees them there.
/proc/launcher_presence_link(client/C, url, id)
	if(!C || !C.presence_key)
		return url
	return launcher_presence().carry(C.presence_key, url, id)

/datum/launcher_presence/proc/carry(key, url, id)
	if(!istext(url) || !length(url) || !key)
		return url
	if(id)
		sent[presence_poll_id(key)] = list(id, world.time)
	return "[url][findtext(url, "?") ? "&" : "?"]civ13_presence=[key]"

// Peer ids of the presence players in this world, for describe().
/datum/launcher_presence/proc/peer_ids()
	. = list()
	for(var/poll_id in clients)
		var/client/C = clients[poll_id]
		if(!C)
			clients -= poll_id
			continue
		. += presence_peer_id(poll_id)
		if(length(.) >= PRESENCE_PEER_IDS_MAX)
			break

// A peer's presence list, kept only as well-formed peer ids.
/proc/launcher_presence_clean_ids(list/ids)
	. = list()
	if(!islist(ids))
		return
	var/static/regex/hex40 = regex(@"^[0-9a-f]{40}$")
	for(var/id in ids)
		if(istext(id) && hex40.Find(id))
			. += id
			if(length(.) >= PRESENCE_PEER_IDS_MAX)
				break

/datum/launcher_presence/proc/where(poll_id)
	var/client/C = clients[poll_id]
	if(C)
		var/here_region = shard_group && shard_group.enabled ? shard_group.name : null
		return list("region" = here_region, "map" = map ? map.title : null)
	if(!shard_group || !shard_group.enabled)
		return null
	// The newest of this world's own send and the peers that list the player.
	var/best_id = null
	var/best_time = -1
	var/list/record = sent[poll_id]
	if(islist(record))
		if(world.time - record[2] <= PRESENCE_SENT_KEEP)
			best_id = record[1]
			best_time = record[2]
		else
			sent -= poll_id
	var/peer_id = presence_peer_id(poll_id)
	for(var/id in shard_group.peers)
		var/list/peer = shard_group.peers[id]
		var/list/ids = peer["presence"]
		if(peer["state"] != "UP" || !islist(ids) || !(peer_id in ids))
			continue
		var/checked = isnum(peer["checked"]) ? peer["checked"] : 0
		if(checked > best_time)
			best_id = id
			best_time = checked
	if(!best_id)
		return null
	if(best_id == shard_group.region)
		return null // sent here, but not here now
	var/list/peer = shard_group.peers[best_id]
	if(!peer)
		return null
	return list("region" = peer["name"], "map" = peer["map"])

// Topic entry point, before the generic topic cooldown: a launcher asks about
// twice a minute while its game runs. Faster asks for one poll id get nothing.
/datum/launcher_presence/proc/handle_topic(list/input)
	var/poll_id = input["civ13_presence"]
	var/static/regex/hex40 = regex(@"^[0-9a-f]{40}$")
	if(!istext(poll_id) || !hex40.Find(poll_id))
		return ""
	var/next = answer_next[poll_id]
	if(isnum(next) && world.time < next && world.time >= next - PRESENCE_ANSWER_GAP)
		return ""
	if(length(answer_next) > 2000)
		answer_next.Cut()
	answer_next[poll_id] = world.time + PRESENCE_ANSWER_GAP
	var/list/found = where(poll_id)
	if(!found)
		return json_encode(list("v" = 1, "found" = 0))
	var/list/answer = list("v" = 1, "found" = 1)
	if(istext(found["region"]) && length(found["region"]))
		answer["region"] = copytext(found["region"], 1, 65)
	if(istext(found["map"]) && length(found["map"]))
		answer["map"] = copytext(found["map"], 1, 65)
	return json_encode(answer)

#undef PRESENCE_KEY_MIN_LENGTH
#undef PRESENCE_KEY_MAX_LENGTH
#undef PRESENCE_ANSWER_GAP
#undef PRESENCE_SENT_KEEP
#undef PRESENCE_PEER_IDS_MAX
