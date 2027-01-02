// Group-wide OOC chat for a region group (sharded servers). An OOC line said
// in one region shows in every other region of the group, tagged with the
// region it came from. IC speech and radio stay local; radio crosses regions
// only through relay stations (radio_relay.dm).
//
// The sending world applies its own mutes, bans, spam and advertising checks
// and posts the line to Discord (webhook and ooc.log) when its own webhook is
// on. CivilizationBot knows one game server per group, so usually only that
// world (the relay's gate, else the mainland: shard_group.discord_region) has
// a webhook: a line from a region without one ("posted" FALSE) is posted by
// that world instead, tagged with its region, and by no other
// world, so the bot sees each line once (Rail Yard, 2026-11-08). A receiving
// world shows it to its clients with OOC enabled, unless OOC is globally muted
// here or the speaker holds an OOC ban in this world's ban list too.
//
// Discord OOC: CivilizationBot writes Discord messages to SQL/discord2ooc.txt
// of one world only (the one it watches). That world shows them and hands them on as
// "discord" envelopes, which every other region shows with the Discord tag and
// never posts back to Discord (Val, 2026-11-08).
//
// Transport is the region's transfer agent (tools/transfer_storage/radio.py,
// /ooc/send and /ooc/inbox). The radio process sends queued lines once a
// second and polls the inbox every few seconds, never while an earlier OOC
// call is still waiting on the agent. Off unless the world is in a region
// group and has a transfer agent.
//
// A line said before the round is playing (the world is still loading its
// save, or in the lobby) is queued and sent once the round starts; before,
// it was dropped silently (Rail Yard, 2026-11-08). Lines queued longer than
// REGION_OOC_MAX_AGE are dropped instead of arriving out of context.
#define REGION_OOC_QUEUE_LIMIT 50
#define REGION_OOC_SEND_LIMIT 10
#define REGION_OOC_RECEIVE_LIMIT 50
#define REGION_OOC_POLL_INTERVAL 10 // deciseconds between inbox polls
#define REGION_OOC_MAX_AGE 3000 // deciseconds a queued line may wait for the round to start

var/global/list/region_ooc_outbound_queue = list()
var/global/region_ooc_busy = FALSE
var/global/region_ooc_next_poll = 0
var/global/region_ooc_legacy_batch_until = 0

// The world is in a region group with a transfer agent: OOC lines said here are queued.
/proc/region_ooc_linked()
	return shard_group && shard_group.enabled && transfer_bridge && transfer_bridge.enabled()

// The queue is sent and the inbox read only while the round is playing.
/proc/region_ooc_enabled()
	return region_ooc_linked() && ticker && ticker.current_state == GAME_STATE_PLAYING

// Queues one OOC line said here for the other regions. msg is the sanitized
// text before mention highlighting; each region highlights its own clients.
/proc/region_ooc_outbound(client/speaker, msg, style)
	if (!speaker)
		return FALSE
	var/rank = ""
	var/fakekey = ""
	var/datum/admins/holder = speaker.holder
	if (holder && holder.rank != "HHost")
		if (holder.fakekey)
			fakekey = "[holder.fakekey]"
		else
			rank = "[holder.OOC_rank()]"
	return region_ooc_outbound_line(speaker.key, speaker.ckey, msg, style, rank, fakekey)

/proc/region_ooc_outbound_line(name, speaker_ckey, msg, style, rank = "", fakekey = "")
	if (!istext(name) || !length(name) || !istext(msg) || !length(msg) || !region_ooc_linked())
		return FALSE
	region_ooc_outbound_queue += list(list("name" = name, "ckey" = speaker_ckey, "message" = msg, "style" = style, "rank" = rank, "fakekey" = fakekey, "posted" = webhook_enabled(), "queued" = world.time))
	if (region_ooc_outbound_queue.len > REGION_OOC_QUEUE_LIMIT)
		region_ooc_outbound_queue.Cut(1, 2)
	return TRUE

// An OOC line from a server agent's character (agent control, scope ooc): shown
// here, posted to Discord like a player's line and sent to the other regions, so
// an agent can check the whole OOC path (Val, 2026-11-08). name is shown as is.
/proc/agent_ooc_say(name, speaker_ckey, msg)
	if (!config.ooc_allowed)
		return FALSE
	name = sanitize(copytext_char(name, 1, 46), 0)
	msg = sanitize(msg)
	if (!name || !msg)
		return FALSE
	log_ooc("[name] : [msg]")
	webhook_send_ooc(speaker_ckey, "__**\[[time_stamp()]] ([map.ID]) OOC:**__ **[name]:** [msg]")
	discord_log("[name]:", "[msg]")
	var/shown = ooc_ping_clients(msg)
	for (var/client/target in clients)
		if (target.is_preference_enabled(/datum/client_preference/show_ooc))
			to_chat(target, "<span class='ooc'><span class='everyone'>" + create_text_tag("ooc", "OOC:", target) + " <EM>[name]:</EM> <span class='message'>[shown]</span></span></span>")
	discord_players_hear("<span class='ooc'><span class='everyone'><span class='prefix'>OOC:</span> <EM>[name]:</EM> <span class='message'>[shown]</span></span></span>")
	region_ooc_outbound_line(name, speaker_ckey, msg, "everyone")
	return TRUE

// Hands one Discord message, already sanitized, on to the other regions.
/proc/region_ooc_outbound_discord(sender, msg)
	if (!istext(sender) || !length(sender) || !istext(msg) || !length(msg) || !region_ooc_linked())
		return FALSE
	region_ooc_outbound_queue += list(list("name" = sender, "ckey" = "discord", "message" = msg, "style" = "everyone", "discord" = TRUE, "posted" = TRUE, "queued" = world.time))
	if (region_ooc_outbound_queue.len > REGION_OOC_QUEUE_LIMIT)
		region_ooc_outbound_queue.Cut(1, 2)
	return TRUE

// Shows one Discord message (sanitized sender and text) to this world's clients with OOC on.
/proc/discord_ooc_show(sender, msg)
	var/dmsg = "<span class='ooc'><IMG src='\ref[text_tag_icons]' class='text_tag' iconstate='discord' alt='Discord'><b><font color='#31A8DE'>[sender]: [msg]</font></b></span>"
	log_discord(dmsg)
	if (!config.ooc_allowed)
		return FALSE // OOC is globally muted
	for (var/client/C in clients)
		if (C.is_preference_enabled(/datum/client_preference/show_ooc))
			to_chat(C, dmsg)
	discord_players_hear(dmsg)
	return TRUE

// Highlights @key and @ckey mentions of clients in this world and pings them.
/proc/ooc_ping_clients(msg)
	for (var/client/C in clients)
		if (C.pingability)
			var/imsg = msg
			msg = replacetext(msg, "@[C.key]", "<span class='ping'>@[capitalize(C.key)]</span>")
			msg = replacetext(msg, "@[C.ckey]", "<span class='ping'>@[capitalize(C.key)]</span>")
			if (msg != imsg)
				winset(C, "mainwindow", "flash=2;")
				C << sound('sound/machines/ping.ogg')
	return msg

// TRUE when the shared ban records hold an active ban of that type for the key.
/proc/region_ooc_ckey_banned(ckey, ban_type = "OOC")
	if (!istext(ckey) || !length(ckey))
		return FALSE
	return quickBan_find_ban(ckey, null, null, ban_type) ? TRUE : FALSE

/proc/region_ooc_region_name(id)
	var/list/peer = shard_group.peers[id]
	if (islist(peer) && istext(peer["name"]))
		return peer["name"]
	return id

// Shows one OOC line from another region. Returns TRUE when it was shown.
/proc/region_ooc_receive(list/envelope)
	if (!islist(envelope))
		return FALSE
	var/source = envelope["source"]
	var/speaker_ckey = envelope["ckey"]
	var/name = envelope["name"]
	var/msg = envelope["message"]
	var/style = envelope["style"]
	if (!region_id_valid(source) || source == shard_group.region || !istext(speaker_ckey) || !istext(name) || !istext(msg) || !length(msg))
		return FALSE
	// The sender sanitized the line; anything with raw markup did not come from it.
	if (findtext(msg, "<") || findtext(msg, ">"))
		return FALSE
	if (!(style in list("everyone", "elevated", "mentor", "moderator", "developer", "admin", "highstaff")))
		style = "everyone"
	// From Discord through the mainland: already on Discord, and its sender is no ckey.
	if (envelope["discord"])
		if (findtext(name, "<") || findtext(name, ">"))
			return FALSE
		return discord_ooc_show(name, msg)
	if (region_ooc_ckey_banned(ckey(speaker_ckey)))
		return FALSE
	var/public_name = istext(envelope["fakekey"]) && length(envelope["fakekey"]) ? envelope["fakekey"] : name
	var/translate_sender = chat_translate_ooc_sender(public_name)
	var/region_name = html_encode(region_ooc_region_name(source))
	name = html_encode(name)
	// Before the mute check: a mute here hides the line here, not on Discord.
	if (!envelope["posted"] && shard_group.region == shard_group.discord_region())
		region_ooc_post_to_discord(region_name, name, msg)
	if (!config.ooc_allowed && style == "everyone")
		return FALSE
	var/rank = istext(envelope["rank"]) ? html_encode(envelope["rank"]) : ""
	var/fakekey = istext(envelope["fakekey"]) ? html_encode(envelope["fakekey"]) : ""
	log_ooc("\[[region_name]\] [name] : [msg]")
	msg = ooc_ping_clients(msg)
	for (var/client/target in clients)
		if (!target.is_preference_enabled(/datum/client_preference/show_ooc))
			continue
		var/display_name = name
		if (length(fakekey))
			display_name = target.holder ? "[fakekey]/([name])" : fakekey
		else if (length(rank))
			display_name = "<span class = 'ping'>[rank]</span> [name]"
		to_chat(target, "<span class='ooc'><span class='[style]'>" + create_text_tag("ooc", "OOC:", target) + " <small>\[[region_name]\]</small> <EM>[display_name]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")
	var/browser_name = length(fakekey) ? fakekey : (length(rank) ? "<span class = 'ping'>[rank]</span> [name]" : name)
	discord_players_hear("<span class='ooc'><span class='[style]'><span class='prefix'>OOC:</span> <small>\[[region_name]\]</small> <EM>[browser_name]:</EM> [chat_translate_mark(msg, TRUE, translate_sender, TRUE)]</span></span>")
	return TRUE

// The mainland posts a line from a region without its own webhook, in the
// format the OOC verb uses, with the region name where the map ID would be.
/proc/region_ooc_post_to_discord(region_name, name, msg)
	var/line = "__**\[[time_stamp()]] ([region_name]) OOC:**__ **[name]:** [msg]"
	webhook_send_ooc(name, line)
	var/oocdiary = file("ooc.log")
	oocdiary << line
	return TRUE

// Called by the radio process: posts queued lines and reports when its inbox is due.
/proc/region_ooc_tick()
	if (!region_ooc_linked())
		region_ooc_outbound_queue.Cut()
		return
	if (!region_ooc_enabled())
		return // lines said while the world starts wait for the round
	if (region_ooc_busy)
		return
	region_ooc_busy = TRUE
	. = region_ooc_exchange()
	region_ooc_busy = FALSE

/proc/region_ooc_exchange()
	while (region_ooc_outbound_queue.len && world.time - region_ooc_outbound_queue[1]["queued"] > REGION_OOC_MAX_AGE)
		region_ooc_outbound_queue.Cut(1, 2) // expired before round start
	if (region_ooc_outbound_queue.len > 1 && world.time >= region_ooc_legacy_batch_until)
		var/take = min(region_ooc_outbound_queue.len, REGION_OOC_SEND_LIMIT)
		var/list/items = region_ooc_outbound_queue.Copy(1, take + 1)
		var/list/envelopes = list()
		for (var/list/item in items)
			var/list/copy = item.Copy()
			copy -= "queued"
			envelopes += list(copy)
		var/list/meta = list()
		var/list/ans = transfer_bridge.request("/ooc/send_batch", list("envelopes" = envelopes), meta)
		if (islist(ans) && ans["ok"])
			for (var/list/item in items)
				var/idx = region_ooc_outbound_queue.Find(item)
				if (idx)
					region_ooc_outbound_queue.Cut(idx, idx + 1)
		else if (meta["status"] == 404)
			region_ooc_legacy_batch_until = world.time + 600
		else
			return
	var/sent = 0
	while (region_ooc_outbound_queue.len && ++sent <= REGION_OOC_SEND_LIMIT)
		var/list/queued = region_ooc_outbound_queue[1]
		if (world.time - queued["queued"] > REGION_OOC_MAX_AGE)
			region_ooc_outbound_queue.Cut(1, 2)
			continue // waited too long for the round to start
		var/list/envelope = queued.Copy()
		envelope -= "queued"
		if (!transfer_bridge.request("/ooc/send", list("envelope" = envelope)))
			return // the agent is not answering; it stays queued for the next tick
		if (region_ooc_outbound_queue.len && region_ooc_outbound_queue[1] == queued)
			region_ooc_outbound_queue.Cut(1, 2)
	if (world.time < region_ooc_next_poll)
		return
	region_ooc_next_poll = world.time + REGION_OOC_POLL_INTERVAL
	return TRUE // the shared poll can now receive this channel

/proc/region_ooc_take_inbox(list/envelopes)
	if (!islist(envelopes))
		return
	var/count = 0
	for (var/list/envelope in envelopes)
		if (++count > REGION_OOC_RECEIVE_LIMIT)
			break
		region_ooc_receive(envelope)

#undef REGION_OOC_QUEUE_LIMIT
#undef REGION_OOC_SEND_LIMIT
#undef REGION_OOC_RECEIVE_LIMIT
#undef REGION_OOC_POLL_INTERVAL
#undef REGION_OOC_MAX_AGE
