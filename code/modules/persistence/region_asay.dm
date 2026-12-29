// Group-wide admin chat (ASAY) for a region group (sharded servers). An admin
// chat line said in one region shows to the admins of every other region,
// tagged with the region it came from, like group-wide OOC (region_ooc.dm).
//
// It has its own ring on the transfer agent (/asay/send, /asay/inbox), never
// the OOC ring: an agent or world without admin chat support then drops the
// line instead of showing it to players as OOC.
//
// Discord: the sending world posts the line itself when its webhook is on;
// otherwise the bot's world (shard_group.discord_region) posts it, tagged with
// its region ("posted" FALSE), so
// CivilizationBot's admin channel sees each line once. Discord admin-channel
// messages reach the bot's world only (SQL/discord2admin.txt); it shows them and
// hands them on as "discord" lines that no world posts back to Discord.
#define REGION_ASAY_QUEUE_LIMIT 50
#define REGION_ASAY_SEND_LIMIT 10
#define REGION_ASAY_RECEIVE_LIMIT 50
#define REGION_ASAY_POLL_INTERVAL 10 // deciseconds between inbox polls
#define REGION_ASAY_DURABLE_POLL_INTERVAL 30 // deciseconds between SQLite durable inbox drains
#define REGION_ASAY_MAX_AGE 3000 // deciseconds a queued line may wait for the round to start

var/global/list/region_asay_outbound_queue = list()
var/global/region_asay_busy = FALSE
var/global/region_asay_next_poll = 0
var/global/region_asay_next_durable_poll = 0
var/global/region_asay_legacy_batch_until = 0

// Queues one admin chat line said here (sanitized text, html-safe rank) for the other regions.
/proc/region_asay_outbound(name, speaker_ckey, msg, rank = "")
	if (!istext(name) || !length(name) || !istext(msg) || !length(msg) || !region_ooc_linked())
		return FALSE
	region_asay_outbound_queue += list(list("name" = name, "ckey" = speaker_ckey, "message" = msg, "rank" = rank, "posted" = webhook_enabled(), "queued" = world.time))
	if (region_asay_outbound_queue.len > REGION_ASAY_QUEUE_LIMIT)
		region_asay_outbound_queue.Cut(1, 2)
	return TRUE

// Hands one Discord admin-channel message, already sanitized, on to the other regions.
/proc/region_asay_outbound_discord(sender, msg)
	if (!istext(sender) || !length(sender) || !istext(msg) || !length(msg) || !region_ooc_linked())
		return FALSE
	region_asay_outbound_queue += list(list("name" = sender, "ckey" = "discord", "message" = msg, "rank" = "", "discord" = TRUE, "posted" = TRUE, "queued" = world.time))
	if (region_asay_outbound_queue.len > REGION_ASAY_QUEUE_LIMIT)
		region_asay_outbound_queue.Cut(1, 2)
	return TRUE

// Queues one tagged system/relay envelope on the admin chat ring.
/proc/region_asay_queue_system(name, speaker_ckey, msg, rank, posted = TRUE, from_discord = FALSE)
	if (!istext(name) || !length(name) || !istext(msg) || !length(msg) || !istext(rank) || !length(rank) || !region_ooc_linked())
		return FALSE
	var/clean_name = copytext(name, 1, 64)
	var/clean_ckey = (istext(speaker_ckey) && length(speaker_ckey)) ? copytext(speaker_ckey, 1, 64) : "-"
	var/clean_rank = copytext(rank, 1, 64)
	if (!length(clean_name) || !length(clean_rank))
		return FALSE
	region_asay_outbound_queue += list(list("name" = clean_name, "ckey" = clean_ckey, "message" = msg, "rank" = clean_rank, "discord" = from_discord ? TRUE : FALSE, "posted" = (posted || from_discord) ? TRUE : FALSE, "queued" = world.time))
	if (region_asay_outbound_queue.len > REGION_ASAY_QUEUE_LIMIT)
		region_asay_outbound_queue.Cut(1, 2)
	return TRUE

// Shows one admin chat line from another region to this world's admins.
// Returns how many admins saw it, or FALSE when it was refused.
/proc/region_asay_receive(list/envelope)
	if (!islist(envelope))
		return FALSE
	var/source = envelope["source"]
	var/name = envelope["name"]
	var/msg = envelope["message"]
	if (!region_id_valid(source) || source == shard_group.region || !istext(name) || !length(name) || !istext(msg) || !length(msg))
		return FALSE
	// The sender sanitized the line; anything with raw markup did not come from it.
	if (findtext(msg, "<") || findtext(msg, ">"))
		return FALSE
	if (divine_voice_envelope(envelope)) // divine_voice.dm: a god's voice or the pantheon channel, never admin chat
		return divine_voice_receive(envelope, source)
	if (region_staff_relay_envelope(envelope)) // discord_records.dm: cross-region ahelp/dm/ticket/notice/tooc relay
		return region_staff_relay_receive(envelope, source)
	var/region_name = html_encode(region_ooc_region_name(source))
	name = html_encode(name)
	var/rank = istext(envelope["rank"]) ? html_encode(envelope["rank"]) : ""
	if (envelope["discord"])
		log_discord_asay("\[[region_name]\] [name]: [msg]")
		return admin_say_show(name, msg, "", region_name, TRUE)
	log_admin("ASAY: \[[region_name]\] [name] : [msg]")
	if (!envelope["posted"] && shard_group.region == shard_group.discord_region())
		discord_asay_log(name, msg, region_name)
	return admin_say_show(name, msg, rank, region_name)

// Called by the radio process: sends queued lines and reports when its inbox is due.
/proc/region_asay_tick()
	if (!region_ooc_linked())
		region_asay_outbound_queue.Cut()
		return
	if (!region_ooc_enabled())
		return // lines said while the world starts wait for the round
	if (region_asay_busy)
		return
	region_asay_busy = TRUE
	. = region_asay_exchange()
	region_asay_busy = FALSE

/proc/region_asay_exchange()
	while (region_asay_outbound_queue.len && world.time - region_asay_outbound_queue[1]["queued"] > REGION_ASAY_MAX_AGE)
		region_asay_outbound_queue.Cut(1, 2) // expired before round start
	if (region_asay_outbound_queue.len > 1 && world.time >= region_asay_legacy_batch_until)
		var/take = min(region_asay_outbound_queue.len, REGION_ASAY_SEND_LIMIT)
		var/list/items = region_asay_outbound_queue.Copy(1, take + 1)
		var/list/envelopes = list()
		for (var/list/item in items)
			var/list/copy = item.Copy()
			copy -= "queued"
			envelopes += list(copy)
		var/list/meta = list()
		var/list/ans = transfer_bridge.request("/asay/send_batch", list("envelopes" = envelopes), meta)
		if (islist(ans) && ans["ok"])
			for (var/list/item in items)
				var/idx = region_asay_outbound_queue.Find(item)
				if (idx)
					region_asay_outbound_queue.Cut(idx, idx + 1)
		else if (meta["status"] == 404)
			region_asay_legacy_batch_until = world.time + 600
		else
			return
	var/sent = 0
	while (region_asay_outbound_queue.len && ++sent <= REGION_ASAY_SEND_LIMIT)
		var/list/queued = region_asay_outbound_queue[1]
		if (world.time - queued["queued"] > REGION_ASAY_MAX_AGE)
			region_asay_outbound_queue.Cut(1, 2)
			continue // waited too long for the round to start
		var/list/envelope = queued.Copy()
		envelope -= "queued"
		if (!transfer_bridge.request("/asay/send", list("envelope" = envelope)))
			return // the agent is not answering; it stays queued for the next tick
		if (region_asay_outbound_queue.len && region_asay_outbound_queue[1] == queued)
			region_asay_outbound_queue.Cut(1, 2)
	if (world.time < region_asay_next_poll)
		return
	region_asay_next_poll = world.time + REGION_ASAY_POLL_INTERVAL
	if (world.time >= region_asay_next_durable_poll)
		region_asay_next_durable_poll = world.time + REGION_ASAY_DURABLE_POLL_INTERVAL
		region_asay_poll_durable_inbox()
	return TRUE // the shared poll can now receive this channel

/proc/region_asay_take_inbox(list/envelopes)
	if (!islist(envelopes))
		return
	var/count = 0
	for (var/list/envelope in envelopes)
		if (++count > REGION_ASAY_RECEIVE_LIMIT)
			break
		region_asay_receive(envelope)

/// Drains and acknowledges durable cross-region messages (asleep/cold-safe SQLite inbox).
/proc/region_asay_poll_durable_inbox()
	if (!region_ooc_linked() || !transfer_bridge || !transfer_bridge.enabled())
		return 0
	var/list/messages = transfer_bridge.inbox_drain(REGION_ASAY_RECEIVE_LIMIT)
	if (!islist(messages) || !messages.len)
		return 0
	var/list/ack_ids = list()
	for (var/list/msg in messages)
		if (!islist(msg) || !isnum(msg["id"]))
			continue
		var/list/payload = msg["payload"]
		var/source = msg["sender_region"]
		var/kind = msg["kind"]
		if (!istext(kind) || findtext(kind, "relay-") != 1)
			continue
		if (islist(payload) && region_id_valid(source) && source != shard_group.region)
			var/list/env = payload.Copy()
			if (!istext(env["rank"]))
				env["rank"] = kind
			if (region_staff_relay_envelope(env))
				region_staff_relay_receive(env, source)
		ack_ids += msg["id"]
	if (ack_ids.len)
		transfer_bridge.inbox_ack(ack_ids)
	return ack_ids.len

#undef REGION_ASAY_QUEUE_LIMIT
#undef REGION_ASAY_SEND_LIMIT
#undef REGION_ASAY_RECEIVE_LIMIT
#undef REGION_ASAY_POLL_INTERVAL
#undef REGION_ASAY_DURABLE_POLL_INTERVAL
#undef REGION_ASAY_MAX_AGE
