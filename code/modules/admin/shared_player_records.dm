// Shared player records: staff records about an account (admin notes,
// warnings, bans, watch flags, memos, and later karma and lifetime points),
// the same on every region of a shard group.
//
// A record made here gets its own id, goes into this region's journal
// (data/player_records.json) at once, and is sent to the region's transfer
// agent (/record). The coordinator stores it in the group table
// (tools/transfer_storage/records.py) and publishes read-only files beside
// the regions, which every world reads:
//
//   ../shared-records/index.json                 per-ckey summary (counts, watch, active bans, playtime)
//   ../shared-records/bans.json                  every active ban
//   ../shared-records/connections.json           every ckey, IP and computer id seen together
//   ../shared-records/players/<k>/<ckey>.json    every record about one ckey
//
// Records are never edited in place: removing one appends a "revoke" record.
// While the agent or the coordinator is down this world keeps reading the last
// files and its own journal, so a record made here applies here at once and
// reaches the other regions when they are back. A server outside a shard group
// keeps every record in its journal (local mode).
//
// Entry points for other features:
//   shared_records.add(ckey, kind, body, author, rank)   -> the record, or null
//   shared_records.revoke(record, author, rank, reason)  -> the revoke record, or null
//   shared_records.summary(ckey)        -> list("notes", "warnings", "watch", "bans", "hours", "kinds")
//   shared_records.records_for(ckey)    -> every record about ckey, revoked ones marked "revoked"
//   shared_records.active_bans(ckey, scope) -> active bans of one scope ("game", "play", "ooc", "job"; "any": every scope)
//   shared_records.active_bans_matching(ckey, scope) -> the same over every ckey when ckey is null
//   shared_records.find_connection(field, value, want) -> alt lookup by ckey, ip or cid
//   shared_records.playtime_hours(ckey) -> hours connected with the character alive and awake
//   shared_records.account_ckey(account) -> the ckey of a Discord account key (d:<id>), or null
//
// Every world also writes the active bans to its own SQL/bans.txt in the old
// file's layout (write_bans_file), for the Discord bot, which reads that file
// at the world it follows: the gateway in a group with one.
#define SHARED_RECORDS_JOURNAL "data/player_records.json"
#define SHARED_RECORDS_READ_INTERVAL 100 // deciseconds between snapshot reads
#define SHARED_RECORDS_SEND_LIMIT 10 // records sent per tick
#define SHARED_RECORDS_MAX_BODY 16000 // characters of JSON in one record body
#define SHARED_RECORDS_UNIX_2000 946684800
#define SHARED_RECORDS_BANS_FILE "SQL/bans.txt"

var/global/datum/shared_records/shared_records = new

/datum/shared_records
	var/list/journal = null // record lists made here and not yet in the snapshot
	var/index_text = null
	var/list/index = list()
	var/bans_text = null
	var/list/bans = list()
	var/connections_text = null
	var/list/connections = list() // list(ckey, ip, cid, at) lists from connections.json
	var/next_read = 0
	var/busy = FALSE
	var/serial = 0
	var/hold_save = FALSE // TRUE while many records are added at once; the caller saves
	var/migrated = FALSE
	var/bans_file_dirty = TRUE // SQL/bans.txt needs rewriting
	var/bans_file_text = null // what write_bans_file() last wrote
	var/snapshots_read = FALSE // TRUE once the snapshot files were read at startup
	var/list/watches = null // snapshot file name = its background reader (async_files.dm)

/// Returns who a record is about: a ckey, or `d:<Discord id>` for someone without one.
/proc/record_account(who)
	return is_account_key(who) ? who : ckey(who)

// The folder the coordinator writes, beside the region folders.
/// Returns the storage folder used for shared records, shared across regions when linked.
/datum/shared_records/proc/root()
	if (shard_group && shard_group.enabled)
		return "../shared-records/"
	return "data/shared-records/"

// This world's region name in records; "local" outside a shard group.
/// Returns the name of this region, or local when not part of a region group.
/datum/shared_records/proc/region()
	if (shard_group && shard_group.enabled && region_id_valid(shard_group.region))
		return shard_group.region
	return "local"

// Whether records leave this world: a shard group with a transfer agent.
/// Returns TRUE when this server is in an enabled region group with a working transfer bridge.
/datum/shared_records/proc/linked()
	return shard_group && shard_group.enabled && transfer_bridge && transfer_bridge.enabled()

// Unix times are digit strings here: a DM number is a 32-bit float, which
// near 1.8e9 only holds every 128th second, and json_encode would write it
// with six significant digits. The snapshot files use digit strings too.
/// Returns the current unix time as text, using the best clock available.
/datum/shared_records/proc/now_unix()
	var/stamp = null
	try
		stamp = rustg_unix_timestamp()
	catch
		stamp = null // rust_g is not installed (a bare Linux host): use the coarse clock below
	if (istext(stamp))
		var/dot = findtext(stamp, ".")
		if (dot)
			stamp = copytext(stamp, 1, dot)
		if (unix_valid(stamp))
			return stamp
	// Without rust_g: about two minutes coarse, which only delays dropping sent records.
	return num2text(round(world.realtime / 10) + SHARED_RECORDS_UNIX_2000, 12)

/// Returns TRUE when value is a text of 1 to 12 digits usable as a unix time.
/datum/shared_records/proc/unix_valid(value)
	var/regex/shape = regex("^\[0-9]{1,12}$")
	return istext(value) && shape.Find(value)

// A time as a digit string: text stays, a number (an old or hand-written
// file) is converted, anything else is "0".
/// Returns value as a unix time text, converting numbers and falling back to 0.
/datum/shared_records/proc/unix_value(value)
	if (unix_valid(value))
		return value
	if (isnum(value) && value >= 0)
		return num2text(round(value), 12)
	return "0"

// TRUE when time a is later than time b.
/// Returns TRUE when unix time a is later than unix time b.
/datum/shared_records/proc/unix_after(a, b)
	a = unix_value(a)
	b = unix_value(b)
	while (length(a) > 1 && copytext(a, 1, 2) == "0")
		a = copytext(a, 2)
	while (length(b) > 1 && copytext(b, 1, 2) == "0")
		b = copytext(b, 2)
	if (length(a) != length(b))
		return length(a) > length(b)
	return sorttext(a, b) < 0

// Time a plus seconds (whole, 0 or more), exactly.
/// Returns unix time a plus the given number of seconds, as text.
/datum/shared_records/proc/unix_add(a, seconds)
	a = unix_value(a)
	seconds = max(0, round(seconds))
	while (length(a) < 6)
		a = "0[a]"
	var/high = text2num(copytext(a, 1, length(a) - 4)) + round(seconds / 100000)
	var/low = text2num(copytext(a, length(a) - 4)) + seconds % 100000
	if (low >= 100000)
		high += round(low / 100000)
		low = low % 100000
	var/low_text = num2text(low, 6)
	while (length(low_text) < 5)
		low_text = "0[low_text]"
	if (!high)
		return num2text(low, 6)
	return "[num2text(high, 12)][low_text]"

/// Returns a new unique record id for ckey and kind.
/datum/shared_records/proc/new_id(ckey, kind)
	return md5("[region()]-[ckey]-[kind]-[world.realtime]-[world.timeofday]-[rand(1, 1000000000)]-[++serial]")

/// Returns TRUE when kind is a valid record kind name.
/datum/shared_records/proc/kind_valid(kind)
	var/regex/shape = regex("^\[a-z]\[a-z0-9_]{0,31}$")
	return istext(kind) && shape.Find(kind)

/// Returns TRUE when id looks like a valid record id.
/datum/shared_records/proc/id_valid(id)
	var/regex/shape = regex("^\[0-9a-f]{32}$")
	return istext(id) && shape.Find(id)

// -- journal ------------------------------------------------------------------

/// Returns the list of records waiting to be sent, loading it from disk the first time.
/datum/shared_records/proc/load_journal()
	if (islist(journal))
		return journal
	journal = list()
	if (fexists(SHARED_RECORDS_JOURNAL))
		var/list/saved = null
		try
			saved = json_decode(file2text(SHARED_RECORDS_JOURNAL))
		catch
			saved = null
		if (islist(saved))
			for (var/list/record in saved)
				if (islist(record) && id_valid(record["id"]))
					journal += list(record)
	return journal

// Written whole: a temporary file first, then copied over the journal.
/// Saves the pending record list to disk. Returns FALSE, and tells the admin log, when that fails.
/datum/shared_records/proc/save_journal()
	var/temp = "[SHARED_RECORDS_JOURNAL].tmp"
	if (fexists(temp))
		fdel(temp)
	text2file(json_encode(load_journal()), temp)
	if (fcopy(temp, SHARED_RECORDS_JOURNAL))
		fdel(temp)
		return TRUE
	log_admin("Shared player records: could not write [SHARED_RECORDS_JOURNAL].")
	return FALSE

// -- writing ------------------------------------------------------------------

// Makes one record about ckey. author is the staff member's ckey ("" for the
// server), rank their rank. id is only for records copied from old files, so a
// copy made on several regions is stored once. Returns the record, or null.
/// Adds a record of kind with body for ckey, written by author. Returns the record, or null if invalid.
/datum/shared_records/proc/add(ckey, kind, list/body, author = "", rank = "", id = null)
	ckey = record_account(ckey)
	if (!length(ckey) || length(ckey) > 32 || !kind_valid(kind))
		return null
	if (!islist(body))
		body = list()
	var/body_text = json_encode(body)
	if (length(body_text) > SHARED_RECORDS_MAX_BODY)
		return null
	if (kind == "ban")
		if (!(body["scope"] in list("game", "play", "ooc", "job")))
			return null
		body["until"] = unix_value(body["until"]) // "0": never ends
	if (kind == "revoke" && !id_valid(body["target"]))
		return null
	if (kind == "ban" || kind == "revoke")
		bans_file_dirty = TRUE
	if (isnull(id))
		id = new_id(ckey, kind)
	if (!id_valid(id))
		return null
	author = istext(author) ? ckey(author) : ""
	rank = istext(rank) ? copytext(rank, 1, 65) : ""
	for (var/list/existing in load_journal())
		if (existing["id"] == id)
			return existing
	var/list/record = list("id" = id, "ckey" = ckey, "kind" = kind, "author" = author, "rank" = rank,
		"region" = region(), "at" = now_unix(), "body" = body, "sent" = 0)
	journal += list(record)
	if (!hold_save)
		save_journal()
	if (kind in list("character_adopted", "character_retired", "revoke"))
		owner_keys_refresh() // discord_adoption.dm
	return record

// Revokes a record (from records_for() or add()). Returns the revoke record.
/// Adds a revoke record that cancels target. Returns the new record, or null if target cannot be revoked.
/datum/shared_records/proc/revoke(list/target, author = "", rank = "", reason = "")
	if (!islist(target) || !id_valid(target["id"]) || target["kind"] == "revoke")
		return null
	var/list/body = list("target" = target["id"], "target_kind" = target["kind"])
	if (istext(reason) && length(reason))
		body["reason"] = copytext(reason, 1, 1025)
	return add(target["ckey"], "revoke", body, author, rank)

// -- reading ------------------------------------------------------------------

/// Returns the text of the file at path, or null if it is missing or unreadable.
/datum/shared_records/proc/read_json(path)
	if (!fexists(path))
		return null
	try
		return file2text(path)
	catch
		return null

// Re-reads the snapshot files when they changed, and drops journal records the
// snapshot now holds: those sent before the coordinator last emptied this
// region's queue.
//
// The first read waits for the disk: nobody may join before the bans are known.
// Every later one runs in the background (async_files.dm), and the records keep
// answering from the last snapshot until it is done, so a slow disk never holds
// the world. A forced refresh then arrives moments later, through tick().
/// Reloads the shared record index from disk when due, or at once when force is set.
/datum/shared_records/proc/refresh(force = FALSE)
	var/background = snapshots_read && async_files_ready()
	if (background)
		take_background_snapshots()
	if (!force && world.time < next_read)
		return
	next_read = world.time + SHARED_RECORDS_READ_INTERVAL
	if (!migrated)
		migrated = TRUE
		legacy_notes_migrate()
	for (var/name in list("index", "bans", "connections"))
		if (background && start_background_snapshot(name))
			continue
		take_snapshot(name, read_json("[root()][name].json"))
	if (!snapshots_read)
		owner_keys_refresh() // from this world's own records, when there is no index yet
	snapshots_read = TRUE
	settle_snapshots()

/// Starts reading one snapshot file in the background. Returns FALSE when that is not possible.
/datum/shared_records/proc/start_background_snapshot(name)
	if (!watches)
		watches = list()
	var/path = "[root()][name].json"
	var/datum/async_file_watch/watch = watches[name]
	if (!watch || watch.path != path)
		watch = new(path)
		watches[name] = watch
	return watch.look()

/// Takes over the snapshot files whose background read has finished.
/datum/shared_records/proc/take_background_snapshots()
	var/taken = FALSE
	for (var/name in watches)
		var/datum/async_file_watch/watch = watches[name]
		if (!watch.changed())
			continue
		if (take_snapshot(name, watch.text))
			taken = TRUE
		else
			watch.stamp = "" // unreadable just now: read it whole again next time
	if (taken)
		settle_snapshots()

/// Uses text as the new contents of the named snapshot. Returns FALSE when it is not a readable snapshot.
/datum/shared_records/proc/take_snapshot(name, text)
	if (!istext(text))
		return FALSE
	switch (name)
		if ("index")
			if (text == index_text)
				return TRUE
			var/list/decoded = decode_snapshot(text, "players")
			if (!decoded)
				return FALSE
			index_text = text
			index = decoded
			owner_keys_refresh() // discord_adoption.dm
		if ("bans")
			if (text == bans_text)
				return TRUE
			var/list/decoded = decode_snapshot(text, "bans")
			if (!decoded)
				return FALSE
			bans_text = text
			bans = decoded["bans"]
			bans_file_dirty = TRUE
		if ("connections")
			if (text == connections_text)
				return TRUE
			var/list/decoded = decode_snapshot(text, "connections")
			if (!decoded)
				return FALSE
			connections_text = text
			connections = decoded["connections"]
	return TRUE

/// Returns the decoded snapshot when it holds a list under key, or null.
/datum/shared_records/proc/decode_snapshot(text, key)
	var/list/decoded = null
	try
		decoded = json_decode(text)
	catch
		return null
	return islist(decoded) && islist(decoded[key]) ? decoded : null

/// Rewrites the ban file when needed and drops the journal records the snapshot now holds.
/datum/shared_records/proc/settle_snapshots()
	if (bans_file_dirty)
		write_bans_file()
	var/list/pulled = islist(index["pulled"]) ? index["pulled"] : list()
	var/pull = pulled[region()]
	if (!unix_valid(pull) || !length(load_journal()))
		return
	var/changed = FALSE
	for (var/list/record in journal.Copy())
		if (unix_valid(record["sent"]) && unix_after(pull, record["sent"]))
			journal -= list(record)
			changed = TRUE
	if (changed)
		save_journal()
		owner_keys_refresh() // the snapshot has the last word on what was dropped

// Called once a second by the cross-region radio process: sends journal
// records the agent does not have yet, and re-reads the snapshot files.
/// Periodic update: refreshes the records and sends pending ones when linked.
/datum/shared_records/proc/tick()
	refresh()
	if (busy || !linked())
		return
	busy = TRUE
	. = send()
	busy = FALSE

/// Sends unsent pending records to the other regions, up to a limit per call.
/datum/shared_records/proc/send()
	var/sent = 0
	var/changed = FALSE
	for (var/list/record in load_journal())
		if (record["sent"])
			continue
		if (++sent > SHARED_RECORDS_SEND_LIMIT)
			break
		var/list/outgoing = record.Copy()
		outgoing -= "sent"
		var/list/answer = transfer_bridge.request("/record", list("records" = list(outgoing)))
		if (!islist(answer))
			break // the agent is not answering; try again next tick
		if (!answer["ok"])
			// Refused (a malformed record): it would block every later one.
			log_admin("Shared player records: the agent refused record [record["id"]] ([answer["error"]]); kept here only.")
			record["sent"] = -1
			changed = TRUE
			continue
		// Stamped after the agent has it, rounded up, so a coordinator pull
		// later than this second has certainly collected it.
		record["sent"] = unix_add(now_unix(), 1)
		changed = TRUE
	if (changed)
		save_journal()
	return sent

// Journal records about ckey (not yet in the snapshot), oldest first.
/// Returns the pending (not yet synced) records for ckey.
/datum/shared_records/proc/pending_for(ckey)
	. = list()
	for (var/list/record in load_journal())
		if (record["ckey"] == ckey)
			. += list(record)

// The ids revoked by journal records.
/// Returns the pending revoke records keyed by the id of the record they cancel.
/datum/shared_records/proc/pending_revokes()
	. = list()
	for (var/list/record in load_journal())
		var/list/body = record["body"]
		if (record["kind"] == "revoke" && islist(body))
			.[body["target"]] = record

/// Returns a summary list for ckey: note, warning and ban counts, watch state and hours played.
/datum/shared_records/proc/summary(ckey)
	ckey = record_account(ckey)
	refresh()
	var/list/players = islist(index["players"]) ? index["players"] : list()
	var/list/known = islist(players[ckey]) ? players[ckey] : list()
	var/list/known_kinds = known["kinds"]
	var/list/kinds = islist(known_kinds) ? known_kinds.Copy() : list()
	var/list/result = list("notes" = isnum(known["notes"]) ? known["notes"] : 0,
		"warnings" = isnum(known["warnings"]) ? known["warnings"] : 0,
		"watch" = known["watch"] ? TRUE : FALSE,
		"bans" = active_bans(ckey),
		"hours" = isnum(known["hours"]) ? known["hours"] : 0,
		"kinds" = kinds)
	var/list/revoked = pending_revokes()
	for (var/list/record in pending_for(ckey))
		var/kind = record["kind"]
		var/delta = 1
		if (kind == "revoke")
			var/list/revoke_body = record["body"]
			kind = revoke_body["target_kind"]
			delta = -1
		else if (record["id"] in revoked)
			continue // made and revoked before the snapshot caught up
		if (!istext(kind))
			continue
		kinds[kind] = max(0, (isnum(kinds[kind]) ? kinds[kind] : 0) + delta)
		switch (kind)
			if ("note")
				result["notes"] = max(0, result["notes"] + delta)
			if ("warning")
				result["warnings"] = max(0, result["warnings"] + delta)
			if ("watch")
				result["watch"] = delta > 0
			if ("unwatch")
				if (delta > 0)
					result["watch"] = FALSE
	return result

/// Returns every record stored for ckey, read from disk.
/datum/shared_records/proc/records_for(ckey)
	ckey = record_account(ckey)
	. = list()
	var/file = replacetext(ckey, ":", "-") // no file name may hold a colon
	var/text = read_json("[root()]players/[copytext(file, 1, 2)]/[file].json")
	if (istext(text))
		var/list/decoded = null
		try
			decoded = json_decode(text)
		catch
			decoded = null
		if (islist(decoded) && islist(decoded["records"]))
			for (var/list/record in decoded["records"])
				if (islist(record))
					. += list(record)
	var/list/seen = list()
	for (var/list/record in .)
		seen[record["id"]] = record
	for (var/list/record in pending_for(ckey))
		if (!seen[record["id"]])
			. += list(record)
			seen[record["id"]] = record
	var/list/revokes = pending_revokes()
	for (var/target in revokes)
		var/list/record = seen[target]
		if (islist(record) && !record["revoked"])
			var/list/revoke = revokes[target]
			var/list/revoke_body = revoke["body"]
			record["revoked"] = list("id" = revoke["id"], "by" = revoke["author"], "at" = revoke["at"],
				"region" = revoke["region"], "reason" = revoke_body["reason"])

/// Returns the active bans for ckey of the given scope.
/datum/shared_records/proc/active_bans(ckey, scope = "game")
	ckey = record_account(ckey)
	if (!length(ckey))
		return list()
	return active_bans_matching(ckey, scope)

// Every active ban of one scope ("any": every scope), from every region, or
// only those about ckey when it is given. Each is the ban's body plus id,
// ckey, author, region and at.
/// Returns active bans, optionally limited to a ckey and scope, skipping revoked and expired ones.
/datum/shared_records/proc/active_bans_matching(ckey = null, scope = "any")
	refresh()
	. = list()
	var/now = now_unix()
	var/list/revoked = pending_revokes()
	var/list/candidates = list()
	for (var/list/ban in bans)
		if (islist(ban) && (!ckey || ban["ckey"] == ckey))
			candidates += list(ban)
	for (var/list/record in (ckey ? pending_for(ckey) : load_journal()))
		var/list/ban_body = record["body"]
		if (record["kind"] == "ban" && islist(ban_body))
			var/list/ban = ban_body.Copy()
			ban["id"] = record["id"]
			ban["ckey"] = record["ckey"]
			ban["author"] = record["author"]
			ban["region"] = record["region"]
			ban["at"] = record["at"]
			candidates += list(ban)
	for (var/list/ban in candidates)
		if (ban["id"] in revoked)
			continue
		if (scope != "any" && ban["scope"] != scope)
			continue
		var/until = unix_value(ban["until"])
		if (until != "0" && !unix_after(until, now))
			continue // a temporary ban ends on its own
		. += list(ban)

// -- SQL/bans.txt ---------------------------------------------------------------

// The Discord bot reads SQL/bans.txt (ban checks, the Banished role, listbans).
// Every world writes there the active bans of every region, one line each in
// the old file's layout, whenever the list changes; the gateway's copy is the
// one the bot follows. Bans are never read back from it. Nothing is written
// until this region's old file has been copied into the shared records once
// (quickBan_migrate_legacy, SQL/bans.migrated), so no old ban is lost.
/// Rewrites the legacy ban file from the active bans. Returns FALSE when the migration marker is missing.
/datum/shared_records/proc/write_bans_file()
	if (!fexists("SQL/bans.migrated"))
		return FALSE
	bans_file_dirty = FALSE
	var/list/lines = list()
	for (var/list/ban in active_bans_matching(null, "any"))
		var/ban_ckey = ban["ckey"] == "@nockey" ? "nil" : ban["ckey"]
		lines += "[jointext(list(bans_file_field(ban["type"]), bans_file_field(ban["info"]), bans_file_field(ban["uid"]),
			bans_file_field(ban["reason"]), bans_file_field(ban["banned_by"]), bans_file_field(ban["ban_date"]),
			bans_file_expiry(ban["until"]), bans_file_field(ban["expire_info"]), bans_file_field(ban_ckey),
			bans_file_field(ban["cid"]), bans_file_field(ban["ip"])), ";")]|||\n"
	var/text = jointext(lines, "")
	if (text == bans_file_text && fexists(SHARED_RECORDS_BANS_FILE))
		return TRUE
	// A temporary file first, then copied over, so the bot never reads half a list.
	var/temp = "[SHARED_RECORDS_BANS_FILE].tmp"
	if (fexists(temp))
		fdel(temp)
	text2file(text, temp)
	if (!fcopy(temp, SHARED_RECORDS_BANS_FILE))
		bans_file_dirty = TRUE // try again at the next read
		return FALSE
	fdel(temp)
	bans_file_text = text
	return TRUE

// One field of a line: the separators ";" and "|||" and line breaks cannot
// appear inside it.
/// Returns value made safe for a field of the legacy ban file.
/datum/shared_records/proc/bans_file_field(value)
	if (isnull(value))
		return "nil"
	value = "[value]"
	for (var/separator in list(";", "|", ascii2text(13), "\n"))
		value = replacetext(value, separator, " ")
	return value

// A ban's end (unix seconds as a digit string) as the old file kept it:
// deciseconds since 2000. "0" for a ban that never ends.
/// Returns the legacy ban file expiry text for the unix time until.
/datum/shared_records/proc/bans_file_expiry(until)
	until = unix_value(until)
	if (!unix_after(until, "[SHARED_RECORDS_UNIX_2000]"))
		return "0"
	// Exact digit-string subtraction of 946684800 (9466 * 100000 + 84800).
	var/high = text2num(copytext(until, 1, length(until) - 4)) - 9466
	var/low = text2num(copytext(until, length(until) - 4)) - 84800
	if (low < 0)
		low += 100000
		high -= 1
	if (!high)
		return "[num2text(low, 6)]0"
	var/low_text = num2text(low, 6)
	while (length(low_text) < 5)
		low_text = "0[low_text]"
	return "[num2text(high, 12)][low_text]0"

// Every ckey with at least one active record of the given kinds, sorted.
/// Returns a list of the ckeys that have records of any of the given kinds.
/datum/shared_records/proc/ckeys_with(list/kinds)
	refresh()
	var/list/found = list()
	var/list/players = islist(index["players"]) ? index["players"] : list()
	for (var/ckey in players)
		var/list/known = players[ckey]
		var/list/counts = islist(known) ? known["kinds"] : null
		if (!islist(counts))
			continue
		for (var/kind in kinds)
			if (counts[kind] > 0)
				found[ckey] = TRUE
				break
	for (var/list/record in load_journal())
		if (record["kind"] in kinds)
			found[record["ckey"]] = TRUE
	. = list()
	for (var/ckey in found)
		. += ckey
	return sortList(.)

// A record's time as text, in the host's time zone.
/// Returns the unix time at as text in the given time format, or unknown.
/datum/shared_records/proc/time_text(at, format = "YYYY-MM-DD hh:mm")
	var/seconds = text2num(unix_value(at)) - SHARED_RECORDS_UNIX_2000
	if (seconds <= 0)
		return "unknown"
	return time2text(seconds * 10, format)

// TRUE when the snapshot or this world's journal already has this ckey with
// this IP and computer id.
/// Returns TRUE when this ckey, ip and computer id combination is already recorded.
/datum/shared_records/proc/connection_known(ckey, ip, cid)
	refresh()
	for (var/list/seen in connections)
		if (islist(seen) && seen["ckey"] == ckey && seen["ip"] == ip && seen["cid"] == cid)
			return TRUE
	for (var/list/record in pending_for(ckey))
		var/list/body = record["body"]
		if (record["kind"] == "connection" && islist(body) && body["ip"] == ip && body["cid"] == cid)
			return TRUE
	return FALSE

// Records one ckey, IP and computer id seen together (once per combination).
/// Records a new connection (ip and computer id) for ckey if not known yet. Returns the record or null.
/datum/shared_records/proc/note_connection(ckey, ip, cid)
	ckey = record_account(ckey)
	ip = istext(ip) ? ip : ""
	cid = istext(cid) ? cid : ""
	if (!length(ckey) || connection_known(ckey, ip, cid))
		return null
	return add(ckey, "connection", list("ip" = ip, "cid" = cid), "", "", md5("civ13-connection|[ckey]|[ip]|[cid]"))

// Alt lookup: the first known value of want ("ckey", "ip" or "cid") seen with
// field = value, on any region. Null when none.
/// Finds a recorded connection whose field matches value. Returns the match, or null.
/datum/shared_records/proc/find_connection(field, value, want)
	if (!istext(value) || !length(value) || value == "nil")
		return null
	refresh()
	var/list/candidates = connections.Copy()
	for (var/list/record in load_journal())
		var/list/body = record["body"]
		if (record["kind"] == "connection" && islist(body))
			candidates += list(list("ckey" = record["ckey"], "ip" = body["ip"], "cid" = body["cid"]))
	for (var/list/seen in candidates)
		if (islist(seen) && seen[field] == value && istext(seen[want]) && length(seen[want]))
			return seen[want]
	return null

/// Returns every account seen with the computer id cid, on any region.
/datum/shared_records/proc/accounts_with(cid)
	. = list()
	if (!istext(cid) || !length(cid) || cid == "nil")
		return
	refresh()
	for (var/list/seen in connections)
		if (islist(seen) && seen["cid"] == cid)
			. |= seen["ckey"]
	for (var/list/record in load_journal())
		var/list/body = record["body"]
		if (record["kind"] == "connection" && islist(body) && body["cid"] == cid)
			. |= record["ckey"]

/// Returns TRUE when ckey is on the watchlist.
/datum/shared_records/proc/watched(ckey)
	return summary(ckey)["watch"]

/// Returns the hours played recorded for ckey.
/datum/shared_records/proc/playtime_hours(ckey)
	ckey = record_account(ckey)
	refresh()
	var/list/players = islist(index["players"]) ? index["players"] : list()
	var/list/known = players[ckey]
	return islist(known) && isnum(known["hours"]) ? known["hours"] : 0

/// Returns the ckey linked to the account name, or null if unknown.
/datum/shared_records/proc/account_ckey(account)
	if (!istext(account))
		return null
	refresh()
	var/list/accounts = islist(index["accounts"]) ? index["accounts"] : list()
	var/found = accounts[account]
	return istext(found) ? found : null

#undef SHARED_RECORDS_JOURNAL
#undef SHARED_RECORDS_READ_INTERVAL
#undef SHARED_RECORDS_SEND_LIMIT
#undef SHARED_RECORDS_MAX_BODY
#undef SHARED_RECORDS_UNIX_2000
#undef SHARED_RECORDS_BANS_FILE
