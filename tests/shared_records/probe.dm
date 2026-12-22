// Native fixture for code/modules/admin/shared_player_records.dm. The
// production file is included unchanged; only what it calls is stubbed.
var/list/checks = list()
var/list/failed = list()

/proc/check(label, ok)
	checks += label
	if (!ok)
		failed += label

// A forced refresh, waiting for the reads that run in the background when the
// stream save library is there (async_files.dm).
/proc/refresh_now(datum/shared_records/S)
	S.refresh(TRUE)
	for (var/name in S.watches)
		var/datum/async_file_watch/watch = S.watches[name]
		while (watch.looking())
			sleep(world.tick_lag)
	S.refresh()

/datum/shard_group
	var/enabled = FALSE
	var/region = "gaia"
var/datum/shard_group/shard_group = new

/proc/region_id_valid(value)
	return istext(value) && length(value)

/datum/transfer_bridge
	var/on = FALSE
	var/refuse = FALSE
	var/list/received = list()
/datum/transfer_bridge/proc/enabled()
	return on
/datum/transfer_bridge/proc/request(path, list/body)
	if (path != "/record")
		return null
	if (refuse)
		return list("ok" = FALSE, "error" = "bad record")
	for (var/list/R in body["records"])
		received += list(R)
	return list("ok" = TRUE)
var/datum/transfer_bridge/transfer_bridge = new

var/fake_now = "1800000000"
/proc/rustg_unix_timestamp()
	return "[fake_now].25"

// What player_notes.dm calls.
/datum/player_info
	var/author
	var/rank
	var/content
	var/timestamp
/proc/get_player_notes_file_dir()
	return "data/player_saves/"
/proc/message_admins(text)
	return
/proc/key_name_admin(whom)
	return "[whom]"
/proc/key_name(whom)
	return "[whom]"
/proc/ishost(whom)
	return FALSE
/datum/admins
	var/rank = "Admin"
/client
	var/datum/admins/holder

// Old savefile notes, as notes_add() wrote them before the shared records.
/proc/write_legacy_notes()
	var/savefile/index = new("data/player_notes.sav")
	index << list("oldtimer")
	var/savefile/info = new("data/player_saves/o/oldtimer/info.sav")
	var/datum/player_info/P = new
	P.author = "SomeAdmin"
	P.rank = "Moderator"
	P.content = "used slurs"
	P.timestamp = "Mon, March 3rd of 2025"
	var/datum/player_info/Q = new
	Q.author = "Adminbot"
	Q.rank = "Friendly Robot"
	Q.content = "auto note"
	info << list(P, Q)

/proc/log_admin(text)
	return

// What player_watchlist.dm and shared_memos.dm call.
#define MAX_MESSAGE_LEN 1024
#define R_SERVER 16
var/common_browser_style = ""
var/list/asay_lines = list()
/proc/admin_say_show(name, msg)
	asay_lines += "[name]: [msg]"
/proc/region_asay_outbound(name, speaker_ckey, msg)
	asay_lines += "region [name]: [msg]"
/proc/to_chat(target, text)
	return
/proc/check_rights(rights, show_msg = 1, user = null)
	return FALSE

/proc/sortList(list/L)
	. = L.Copy()
	for (var/i = 1, i <= length(.), i++)
		for (var/j = i + 1, j <= length(.), j++)
			if (sorttext(.[i], .[j]) < 0)
				var/t = .[i]
				.[i] = .[j]
				.[j] = t

/proc/write_json(path, value)
	if (fexists(path))
		fdel(path)
	text2file(json_encode(value), path)

/world/New()
	..()
	fdel("data/")
	run_checks()
	fdel("result.json")
	text2file(json_encode(list("checks" = length(checks), "failed_labels" = failed)), "result.json")
	shutdown()

/proc/run_checks()
	var/datum/shared_records/S = shared_records

	write_legacy_notes()
	// Local mode: no shard group, the journal is the store.
	check("local root", S.root() == "data/shared-records/" && S.region() == "local")
	var/list/note = S.add("Bob Smith", "note", list("text" = "griefed"), "Val", "Host")
	check("note made", islist(note) && note["ckey"] == "bobsmith" && note["author"] == "val" && length(note["id"]) == 32)
	check("time from rust_g", note["at"] == "1800000000")
	check("journal written", fexists("data/player_records.json"))
	check("bad kind refused", isnull(S.add("bob", "Bad Kind!", list())))
	check("ban needs a scope", isnull(S.add("bob", "ban", list("until" = 0))))
	check("body size capped", isnull(S.add("bob", "note", list("text" = jointext(new /list(17000), "x")))))
	var/list/warning = S.add("bobsmith", "warning", list("text" = "spam"), "val", "Host")
	var/list/sum = S.summary("bobsmith")
	check("summary counts pending", sum["notes"] == 1 && sum["warnings"] == 1 && sum["kinds"]["note"] == 1)
	var/before = length(S.journal)
	check("same id stored once", S.add("bobsmith", "note", list("text" = "x"), "val", "", note["id"]) == note && length(S.journal) == before)
	S.revoke(warning, "val", "Host", "mistake")
	sum = S.summary("bobsmith")
	check("revoke lowers the count", sum["warnings"] == 0 && sum["notes"] == 1)
	var/list/found = S.records_for("bobsmith")
	var/revoked_seen = FALSE
	for (var/list/R in found)
		if (R["id"] == warning["id"])
			var/list/gone = R["revoked"]
			revoked_seen = islist(gone) && gone["reason"] == "mistake"
	check("revoked record marked", revoked_seen)

	check("exact time arithmetic", S.unix_add("1800099999", 2) == "1800100001" && S.unix_after("1800000001", "1800000000") \
		&& !S.unix_after("1800000000", "1800000000") && S.unix_after("10", "9") && !S.unix_after(0, "5") \
		&& S.unix_add("1800000000", 7776000) == "1807776000" && S.unix_add("5", 7) == "12" && S.unix_add("99999", 1) == "100000")
	S.add("eve", "ban", list("scope" = "game", "until" = S.unix_add(fake_now, 60)), "val", "Host")
	S.add("eve", "ban", list("scope" = "ooc"), "val", "Host")
	S.add("eve", "ban", list("scope" = "game", "until" = "1799999999"), "val", "Host")
	check("active game bans only", length(S.active_bans("eve")) == 1 && length(S.active_bans("eve", "any")) == 2)
	fake_now = "1800000061"
	check("temporary ban ends on its own", !length(S.active_bans("eve")) && length(S.active_bans("eve", "any")) == 1)
	check("ckeys with notes", jointext(S.ckeys_with(list("note", "warning")), ",") == "bobsmith,oldtimer")
	check("time text", S.time_text("1795176000", "YYYY-MM-DD") == "2026-11-20")
	var/list/old = notes_for("oldtimer")
	check("old notes copied", length(old) == 2 && old[1]["author"] == "someadmin" && old[1]["body"]["legacy_date"] == "Mon, March 3rd of 2025")
	check("old notes kept", fexists("data/player_saves/o/oldtimer/info.sav") && fexists("data/player_notes.migrated"))
	var/list/copy_ids = list(old[1]["id"], old[2]["id"])
	fdel("data/player_notes.migrated")
	legacy_notes_migrate()
	check("a second copy collapses", length(notes_for("oldtimer")) == 2 && notes_for("oldtimer")[1]["id"] == copy_ids[1])
	var/mob/admin = new
	check("only the author removes", !notes_del("oldtimer", copy_ids[1], admin))
	admin.ckey = "someadmin"
	check("author removes", notes_del("oldtimer", copy_ids[1], admin) && length(notes_for("oldtimer")) == 1)
	check("warning recorded", notes_warn("Rude Guy", "insults", admin) && S.summary("rudeguy")["warnings"] == 1)

	// Connections (alt lookups) and bans without a ckey.
	check("connection noted once", S.note_connection("Alt One", "10.0.0.1", "123") && !S.note_connection("altone", "10.0.0.1", "123"))
	check("alt lookup by ip", S.find_connection("ip", "10.0.0.1", "ckey") == "altone" && S.find_connection("cid", "123", "ip") == "10.0.0.1")
	check("unknown alt", isnull(S.find_connection("ip", "10.9.9.9", "ckey")) && isnull(S.find_connection("ip", "nil", "ckey")))
	check("ckeyless ban key kept", ckey("@nockey") == "@nockey")
	var/list/ip_ban = S.add("@nockey", "ban", list("scope" = "play", "type" = "Playing", "ip" = "10.0.0.1", "until" = "0"), "val", "Host")
	var/list/ip_found = null
	for (var/list/ban in S.active_bans_matching(null, "play"))
		if (ban["ip"] == "10.0.0.1")
			ip_found = ban
	check("ip ban found in scope", ip_found && ip_found["ckey"] == "@nockey" && !length(S.active_bans_matching(null, "job")))
	S.revoke(ip_ban, "val", "Host", "lifted")
	check("ip ban lifted", !length(S.active_bans_matching(null, "play")))

	// SQL/bans.txt for the Discord bot, in the old file's layout.
	check("bans file expiry", S.bans_file_expiry("0") == "0" && S.bans_file_expiry("946684801") == "10" \
		&& S.bans_file_expiry("1000000000") == "533152000" && S.bans_file_expiry("2435870080") == "14891852800")
	S.bans_file_dirty = TRUE
	check("bans file waits for the old list", !S.write_bans_file() && !fexists("SQL/bans.txt"))
	text2file("copied", "SQL/bans.migrated")
	var/list/file_ban = S.add("@nockey", "ban", list("scope" = "game", "type" = "Server", "info" = "nil", "uid" = "917273280",
		"reason" = "grief; again|||", "banned_by" = "Val", "ban_date" = "today", "expire_info" = "Expires in 1 day(s)",
		"cid" = "77", "ip" = "10.0.0.9", "until" = "2435870080"), "val", "Host")
	refresh_now(S)
	var/bans_file = file2text("SQL/bans.txt")
	check("bans file written", findtext(bans_file, "Server;nil;917273280;grief  again   ;Val;today;14891852800;Expires in 1 day(s);nil;77;10.0.0.9|||\n"))
	check("bans file lists every active ban", length(splittext(bans_file, "|||\n")) - 1 == length(S.active_bans_matching(null, "any")))
	var/list/file_lift = S.revoke(file_ban, "val", "Host", "appealed")
	refresh_now(S)
	check("lifted ban leaves the bans file", fexists("SQL/bans.txt") && !findtext(file2text("SQL/bans.txt"), "917273280"))
	S.journal -= list(file_ban, file_lift) // the checks below count the journal
	S.save_journal()

	// Watchlist.
	check("watch added once", watchlist_add("Shady One", "alt of a banned player", admin) && !watchlist_add("shadyone", "again", admin))
	check("watched", S.watched("shadyone") && length(watchlist_for("shadyone")) == 1)
	check("summary tiles", findtext(player_records_tiles_html("shadyone", null), "on the watchlist"))
	check("unwatched", watchlist_remove("shadyone", admin) == 1 && !S.watched("shadyone") && !length(watchlist_for("shadyone")))

	// Memos: old memo files are copied once, each author keeps one memo.
	var/savefile/old_memos = new("data/memo.sav")
	old_memos["oldboss"] << "Admin Memo from <b>OldBoss</b> on (Mon) 01 Jan 10:00<br><i>be nice</i>"
	del(old_memos) // a savefile is written when it is deleted
	var/list/memos = memos_active("admin_memo")
	check("old memo copied", length(memos) == 1 && findtext(memo_html(memos[1]), "be nice") && fexists("data/memos.migrated"))
	S.add("val", "admin_memo", list("text" = "first", "name" = "Val"), "val", "Host")
	fake_now = "1800000070"
	S.add("val", "admin_memo", list("text" = "second", "name" = "Val"), "val", "Host")
	memos = memos_active("admin_memo")
	var/list/newest_text = list()
	for (var/list/memo in memos)
		newest_text += memo_html(memo)
	check("newest memo per author", length(memos) == 2 && findtext(jointext(newest_text, "|"), "second") && !findtext(jointext(newest_text, "|"), "first"))
	check("server memos apart", !length(memos_active("server_memo")))
	check("memo removed", memo_remove("admin_memo", "val", null) == 2 && length(memos_active("admin_memo")) == 1)
	fake_now = "1800000061"

	// The journal survives a restart.
	var/datum/shared_records/again = new
	check("journal reloads", length(again.load_journal()) == length(S.journal))

	// Linked mode: records go to the agent, then leave the journal once the
	// coordinator's pull time for this region is later than the send.
	shard_group.enabled = TRUE
	transfer_bridge.on = TRUE
	check("group root", S.root() == "../shared-records/" && S.region() == "gaia")
	S.tick()
	S.tick() // ten records per tick
	check("records sent", length(transfer_bridge.received) == length(S.journal) && !("sent" in transfer_bridge.received[1]))
	var/sent_at = S.journal[1]["sent"]
	check("send time rounded up", sent_at == "1800000062")
	fdel("../shared-records/")
	write_json("../shared-records/index.json", list("version" = 1, "pulled" = list("gaia" = sent_at),
		"accounts" = list("d:42" = "amy"), "players" = list("bobsmith" = list("notes" = 1, "warnings" = 0, "watch" = FALSE,
		"bans" = list(), "hours" = 12.5, "kinds" = list("note" = 1)))))
	write_json("../shared-records/bans.json", list("version" = 1, "bans" = list(list("id" = "ffffffffffffffffffffffffffffffff", "ckey" = "zed",
		"scope" = "game", "until" = "0"))))
	refresh_now(S)
	check("not dropped at the same second", length(S.journal) && length(S.journal) == length(transfer_bridge.received))
	write_json("../shared-records/index.json", list("version" = 1, "pulled" = list("gaia" = "1800000063"),
		"accounts" = list("d:42" = "amy"), "players" = list("bobsmith" = list("notes" = 1, "warnings" = 0, "watch" = FALSE,
		"bans" = list(), "hours" = 12.5, "kinds" = list("note" = 1)))))
	refresh_now(S)
	check("dropped once pulled", !length(S.journal))
	sum = S.summary("bobsmith")
	check("summary from snapshot", sum["notes"] == 1 && sum["hours"] == 12.5)
	check("playtime", S.playtime_hours("bobsmith") == 12.5 && S.playtime_hours("nobody") == 0)
	check("account map", S.account_ckey("d:42") == "amy" && isnull(S.account_ckey("d:1")))
	check("snapshot bans", length(S.active_bans("zed")) == 1)

	// A refused record is kept here and never treated as synced.
	transfer_bridge.refuse = TRUE
	S.add("amy", "note", list("text" = "x"), "val", "Host")
	S.tick()
	check("refused kept", length(S.journal) == 1 && S.journal[1]["sent"] == -1)
	write_json("../shared-records/index.json", list("version" = 1, "pulled" = list("gaia" = "1900000000"), "players" = list()))
	refresh_now(S)
	check("refused never dropped", length(S.journal) == 1)
	check_adoption(S)
	fdel("../shared-records/")
	if (async_files_ready())
		check_slow_disk(S)

// A character made in Discord keeps its owner key when it becomes a ckey's (discord_adoption.dm).
/proc/check_adoption(datum/shared_records/S)
	var/ada = "d:123456789012345678"
	var/tom = "d:223456789012345678"
	check("an unlinked Discord character stands alone", owner_key_account(ada) == ada && owner_key_slot(ada) == 1 && owner_key_for(ada) == ada)
	var/list/adopted = S.add("amy", "character_adopted", list("slot" = 2, "owner" = ada), "", "")
	check("adopted: it is the ckey's slot", owner_key_for("amy", 2) == ada && owner_key_account(ada) == "amy" && owner_key_slot(ada) == 2 && isnull(owner_key_for(ada)))
	check("adopted: the other slots stay", owner_key_for("amy", 1) == "amy" && owner_key_for("amy", 3) == "@3amy" && owner_key_account("@3amy") == "amy")
	S.add("amy", "character_retired", list("owner" = ada), "", "")
	S.add("amy", "character_adopted", list("slot" = 2, "owner" = tom), "", "")
	check("replaced: the later one has the slot", owner_key_for("amy", 2) == tom && owner_keys_retired[ada] && owner_key_account(ada) == "amy")
	S.revoke(adopted)
	S.add("amy", "character_retired", list("owner" = tom), "", "")
	check("given up: the key names nobody", isnull(owner_key_for(tom)) && owner_key_for("amy", 2) == "@2amy")
	write_json("../shared-records/index.json", list("version" = 1, "players" = list(), "adopted" = list("d:323456789012345678" = list("zed", 1)), "retired" = list("zed")))
	refresh_now(S)
	check("known from another land's records", owner_key_for("zed") == "d:323456789012345678" && owner_keys_retired["zed"])
	var/jan = "d:323456789012345678"
	S.revoke(list("id" = character_slot_record_id("character_adopted", "zed", jan), "ckey" = "zed", "kind" = "character_adopted"))
	S.revoke(list("id" = character_slot_record_id("character_retired", "zed", "zed"), "ckey" = "zed", "kind" = "character_retired"))
	check("a revoke not sent yet frees what only the index holds", owner_key_for("zed") == "zed" && !owner_keys_adopted?[jan] && !owner_keys_retired?["zed"])
	// One choice, two records: both are written or neither.
	var/list/choice = list(list("character_adopted", list("slot" = 1, "owner" = "d:423456789012345678")), list("character_retired", list("owner" = "bob")))
	var/before = length(S.journal)
	fdel("data/player_records.json")
	shell("ln -s /nowhere/records.json data/player_records.json")
	check("a choice that can't be written is not made", !discord_character_record("bob", choice) && length(S.journal) == before && owner_key_for("bob") == "bob" && !owner_keys_retired?["bob"])
	shell("rm data/player_records.json")
	check("a choice is recorded whole", discord_character_record("bob", choice) && length(S.journal) == before + 2 && owner_key_for("bob") == "d:423456789012345678" && owner_keys_retired["bob"])
	check("and once", discord_character_record("bob", choice) && length(S.journal) == before + 2)
	// Another land's word came with the index that also holds these records.
	for (var/list/record in S.journal)
		record["sent"] = "1800000000"
	write_json("../shared-records/index.json", list("version" = 1, "pulled" = list("gaia" = "1900000000"), "players" = list(), "adopted" = list(), "retired" = list()))
	refresh_now(S)
	check("what the index dropped is dropped here", !length(S.journal) && owner_key_for("bob") == "bob" && !owner_keys_retired)

// A named pipe nobody writes to stands in for a disk that does not answer: a
// waiting read of it would hold this world for good.
/proc/check_slow_disk(datum/shared_records/S)
	var/list/ban = list("id" = "ffffffffffffffffffffffffffffffff", "ckey" = "zed", "scope" = "game", "until" = "0")
	write_json("../shared-records/bans.json", list("version" = 1, "bans" = list(ban)))
	refresh_now(S)
	fdel("../shared-records/bans.json")
	shell("mkfifo ../shared-records/bans.json")
	S.refresh(TRUE)
	sleep(5)
	S.refresh(TRUE)
	var/datum/async_file_watch/watch = S.watches["bans"]
	check("world runs while the disk does not answer", watch.looking())
	check("the last bans hold meanwhile", length(S.active_bans("zed")) == 1)
	shell("(exec 3<>../shared-records/bans.json; sleep 0.3); rm ../shared-records/bans.json")
	ban["ckey"] = "amy"
	write_json("../shared-records/bans.json", list("version" = 1, "bans" = list(ban)))
	refresh_now(S)
	refresh_now(S)
	check("new bans arrive once the disk answers", length(S.active_bans("amy")) == 1 && !length(S.active_bans("zed")))
	fdel("../shared-records/")
