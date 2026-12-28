// The snapshot broker's journal on disk, and its place in saving and loading
// (docs/snapshot-custody.md).
//
// Each finished save is recorded with the size and checksum of every file it wrote. Each
// restore is recorded before it clears the map and again when it is done, so a world that
// stops part-way leaves a record that its next start reads. The journal is an SQLite file
// outside map_saves/, so putting older saves back does not take the record back with them.
//
// config/snapshot-custody.txt: "record" (also without the file) only records and warns: no
// journal fault or changed file stops a save or a load. "enforce" refuses to load a save
// whose files changed since they were written. "off" does nothing.

#define SNAPSHOT_CUSTODY_PATH "data/snapshot-custody/custody.sqlite"
#define SNAPSHOT_CUSTODY_KEEP_GENERATIONS 16
#define SNAPSHOT_CUSTODY_KEEP_OPERATIONS 64
#define SNAPSHOT_CUSTODY_TRIES 5

/datum/snapshot_broker_journal/disk
	var/path = SNAPSHOT_CUSTODY_PATH
	var/last_error
	var/database/store

	New(store_path)
		..()
		if(store_path)
			path = store_path

	persistence_runtime_var(key)
		return (key in list("path", "last_error", "store")) || ..()

	// Runs one statement. Returns its rows, or null and last_error. Another process of
	// this world (a handover's standby) may hold the file for a moment, so it tries again.
	proc/query_rows(sql, list/values)
		for(var/attempt = 1, attempt <= SNAPSHOT_CUSTODY_TRIES, attempt++)
			var/database/query/Q = new(arglist(list(sql) + (values ? values : list())))
			if(Q.Execute(store))
				var/list/rows = list()
				while(Q.NextRow())
					rows += list(Q.GetRowData())
				if(!Q.Error())
					return rows
			last_error = Q.ErrorMsg()
			if(Q.Error() != 5 && Q.Error() != 6) // SQLITE_BUSY, SQLITE_LOCKED
				break
			sleep(1)
		if(!last_error)
			last_error = "the journal could not be used"
		return null

	proc/open_store()
		if(store)
			return TRUE
		// Makes the folder: SQLite creates the file in it, not the folder itself.
		var/about = "[path].txt"
		if(!fexists(about))
			text2file("The record of this world's saves and restores (docs/snapshot-custody.md).", about)
		store = new(path)
		// BYOND's SQLite (3.7.12) has no EXTRA level: asking for it sets NORMAL instead.
		var/list/mode = query_rows("PRAGMA journal_mode=DELETE")
		var/list/level = mode ? query_rows("PRAGMA synchronous=FULL") : null
		if(level)
			level = query_rows("PRAGMA synchronous")
		if(!length(mode) || !length(level) || lowertext("[mode[1]["journal_mode"]]") != "delete" || level[1]["synchronous"] != 2)
			last_error = "the journal cannot be written safely: [last_error]"
			store = null
			return FALSE
		if(!query_rows("CREATE TABLE IF NOT EXISTS records (kind TEXT, id TEXT, body TEXT, PRIMARY KEY (kind, id))"))
			store = null
			return FALSE
		return TRUE

	refresh()
		if(!open_store())
			return FALSE
		var/list/rows = query_rows("SELECT kind, id, body FROM records ORDER BY rowid")
		if(!rows)
			return FALSE
		var/list/new_generations = list()
		var/list/new_operations = list()
		var/sequence = 0
		for(var/list/row in rows)
			var/list/record
			try
				record = json_decode(row["body"])
			catch
				record = null
			if(!islist(record))
				last_error = "journal record [row["id"]] cannot be read"
				return FALSE
			if(row["kind"] == "operations")
				new_operations[row["id"]] = record
				sequence = max(sequence, text2num(copytext("[record["recovery_id"]]", 5)))
				continue
			var/list/members = list()
			for(var/list/member in record["members"])
				members += new /datum/snapshot_broker_member(member[1], member[2], member[3], member[4], member[5])
			record["members"] = members
			new_generations[row["id"]] = record
		generations = new_generations
		operations = new_operations
		recovery_sequence = max(recovery_sequence, sequence)
		return TRUE

	commit(table, key, list/record)
		var/list/stored = record.Copy()
		if(table == "generations")
			var/list/rows = list()
			for(var/datum/snapshot_broker_member/M in record["members"])
				rows += list(list(M.kind, M.id, M.backing_path, M.byte_length, M.sha256))
			stored["members"] = rows
		if(!query_rows("INSERT OR REPLACE INTO records (kind, id, body) VALUES (?, ?, ?)", list(table, key, json_encode(stored))))
			return FALSE
		return TRUE

	// Drops the oldest records. An unfinished restore and the save it names always stay.
	proc/prune()
		if(!refresh())
			return FALSE
		var/list/kept_generations = list()
		var/spare = operations.len - SNAPSHOT_CUSTODY_KEEP_OPERATIONS
		for(var/id in operations)
			var/list/entry = operations[id]
			if(snapshot_broker_unfinished(entry))
				kept_generations[entry["generation"]] = TRUE
			else if(spare-- > 0 && !query_rows("DELETE FROM records WHERE kind = 'operations' AND id = ?", list(id)))
				return FALSE
		spare = generations.len - SNAPSHOT_CUSTODY_KEEP_GENERATIONS
		for(var/id in generations)
			if(spare-- > 0 && !kept_generations[id] && !query_rows("DELETE FROM records WHERE kind = 'generations' AND id = ?", list(id)))
				return FALSE
		return refresh()

/datum/persistence_restore_policy/snapshot_broker/custody
	attempt_type = /datum/persistence_restore_attempt/snapshot_broker/custody

	// The journal was read a moment ago. Should it fail now, the load goes on without a
	// record unless the settings ask for one.
	begin_attempt(map_storage/storage)
		. = ..()
		if(. || snapshot_custody().strict())
			return
		var/datum/persistence_restore_attempt/snapshot_broker/custody/attempt = new
		attempt.storage = storage
		attempt.policy = src
		return attempt

/datum/persistence_restore_attempt/snapshot_broker/custody
	before_mutation()
		if(..())
			return TRUE
		snapshot_custody().note("The restore could not be recorded: [snapshot_custody().journal.last_error]", TRUE)
		return !snapshot_custody().strict()

	release_transients()
		return ..() || !snapshot_custody().strict()

/datum/snapshot_custody
	should_save = FALSE
	var/datum/snapshot_broker_journal/disk/journal
	var/process_id
	/// The last thing worth telling staff, and when.
	var/last_note
	var/last_note_utc

	New()
		..()
		journal = new
		process_id = "world-[copytext(md5("[world.realtime]-[world.timeofday]-[rand(1, 1000000000)]-[world.port]"), 1, 25)]"

	persistence_runtime_var(key)
		return (key in list("journal", "process_id", "last_note", "last_note_utc")) || ..()

	proc/mode()
		var/text = fexists("config/snapshot-custody.txt") ? lowertext(trim(file2text("config/snapshot-custody.txt"))) : null
		return (text == "off" || text == "enforce") ? text : "record"

	proc/strict()
		return mode() == "enforce"

	proc/note(text, tell_staff = FALSE)
		last_note = text
		last_note_utc = time2text(world.timeofday, "YYYY-MM-DD hh:mm:ss", 0)
		world.log << "Save record: [text]"
		persistence_game_log("Save record: [text]")
		if(tell_staff)
			message_admins("Save record: [text]")

	proc/generation_id(generation)
		return replacetext("[generation]", ":", ".")

	proc/world_id()
		var/regex/other = regex(@"[^A-Za-z0-9._-]", "g")
		return copytext(other.Replace("[map.ID]", "_"), 1, 65)

	/// The files of the generation in directory as broker members, or null when one is missing.
	proc/files_of(directory, maxz)
		var/list/members = list()
		for(var/name in map_storage.saved_generation_files(directory, maxz))
			if(!fexists("[directory][name]"))
				journal.last_error = "[directory][name] is missing"
				return null
			var/digest = md5(file("[directory][name]"))
			if(!digest)
				journal.last_error = "[directory][name] cannot be read"
				return null
			members += new /datum/snapshot_broker_member(copytext(name, -4) == ".sav" ? "level" : "metadata", name, "[directory][name]", length(file("[directory][name]")), "md5:[digest]")
			sleep(-1) // One level can take a while to read.
		return members

	/// The names of the files that differ between two member lists.
	proc/changed_files(list/before, list/after)
		var/list/digests = list()
		for(var/datum/snapshot_broker_member/M in before)
			digests[M.id] = M.sha256
		var/list/changed = list()
		for(var/datum/snapshot_broker_member/M in after)
			if(digests[M.id] != M.sha256)
				changed += M.id
			digests -= M.id
		return changed + digests

	/// Compares the save in directory with its record: list(status, generation, changed files).
	/// status is "intact", "changed", "unrecorded", "incomplete" or "unavailable".
	proc/check_files(directory)
		if(!fexists("[directory]save_complete.txt") || !fexists("[directory]round.json"))
			return list("status" = "incomplete")
		var/generation = trim(file2text("[directory]save_complete.txt"))
		var/list/round_state
		try
			round_state = json_decode(file2text("[directory]round.json"))
		catch
			round_state = null
		if(!islist(round_state) || !isnum(round_state["maxz"]) || round_state["generation"] != generation)
			return list("status" = "incomplete", "generation" = generation)
		if(!journal.refresh())
			return list("status" = "unavailable", "generation" = generation, "error" = journal.last_error)
		var/list/members = files_of(directory, round_state["maxz"])
		if(!members)
			return list("status" = "incomplete", "generation" = generation, "error" = journal.last_error)
		var/list/record = journal.generations[generation_id(generation)]
		if(!record)
			return list("status" = "unrecorded", "generation" = generation, "members" = members)
		var/list/changed = changed_files(record["members"], members)
		return list("status" = changed.len ? "changed" : "intact", "generation" = generation, "changed" = changed, "members" = members)

	/// Records a save that has just been completed.
	proc/save_completed(generation, maxz)
		if(mode() == "off")
			return
		var/list/members = files_of("map_saves/", maxz)
		if(!members || !journal.publish(generation_id(generation), members))
			note("The save [generation] is complete but could not be recorded: [journal.last_error]", TRUE)
			return
		if(!journal.prune())
			note("Old save records could not be removed: [journal.last_error]")

	/// Before a load: checks the files and prepares the restore's record. Returns why the
	/// load must not go on, or null.
	proc/restore_starting(map_storage/storage)
		if(mode() == "off" || storage.restore_policy)
			return null
		var/list/check = check_files("map_saves/")
		var/generation = check["generation"]
		switch(check["status"])
			if("incomplete")
				return null // The load's own checks say what is wrong with it.
			if("unavailable")
				note("The journal could not be read: [check["error"]]", TRUE)
				return strict() ? "The save record could not be read: [check["error"]]" : null
			if("changed")
				var/list/changed = check["changed"]
				var/names = "[jointext(changed.Copy(1, min(changed.len, 8) + 1), ", ")][changed.len > 8 ? " and [changed.len - 8] more" : ""]"
				var/list/backup = check_files("map_backups/")
				var/text = "The files of save [generation] changed after they were written: [names]. The save before it in map_backups/ is [backup["status"]]."
				note(text, TRUE)
				return strict() ? text : null
		var/id = generation_id(generation)
		var/world_id = world_id()
		var/list/members = check["members"]
		// A save from before this record, or from another host: it counts from here on.
		if(check["status"] == "unrecorded" && !journal.publish(id, members))
			note("The save [generation] could not be recorded: [journal.last_error]", TRUE)
			return strict() ? "The save could not be recorded: [journal.last_error]" : null
		var/operation_id
		for(var/list/entry in journal.recover_pending())
			if(entry["world_id"] != world_id)
				continue
			var/cut_short = entry["state"] != "reserved"
			if(entry["generation"] != id)
				if(cut_short)
					note("A restore of save [entry["generation"]] stopped part-way; [generation] is loaded instead.", TRUE)
				journal.supersede_restore(entry["operation_id"], entry["recovery_id"], "another-save-loaded")
				continue
			operation_id = entry["operation_id"]
			if(cut_short)
				note("The last restore of this save stopped part-way (tried [entry["attempts"]] time\s). The save's files are unchanged; loading it again.", TRUE)
		if(!operation_id)
			operation_id = "restore-[copytext(md5("[process_id]-[world.time]-[rand(1, 1000000000)]"), 1, 25)]"
		storage.restore_policy = new /datum/persistence_restore_policy/snapshot_broker/custody(journal, operation_id, id, world_id, process_id, members)
		return null

	/// After a load. A failed one keeps its record, for the next start to read.
	proc/restore_ended(map_storage/storage, datum/persistence_restore_attempt/snapshot_broker/custody/attempt, success)
		if(istype(storage.restore_policy, /datum/persistence_restore_policy/snapshot_broker/custody))
			storage.restore_policy = null
		if(!success || !istype(attempt) || !attempt.selection)
			return
		if(!attempt.verify_restored() || !attempt.finalize("restored"))
			note("The world is restored, but that could not be recorded: [journal.last_error]", TRUE)

	/// What the journal holds, for the operator API. verify also reads the saved files back.
	proc/report(verify = FALSE)
		var/list/out = list("mode" = mode(), "note" = last_note, "note_utc" = last_note_utc)
		if(!journal.refresh())
			out["error"] = journal.last_error
			return out
		var/list/saves = list()
		for(var/id in journal.generations)
			var/list/record = journal.generations[id]
			var/bytes = 0
			for(var/datum/snapshot_broker_member/M in record["members"])
				bytes += M.byte_length
			saves += list(list("generation" = id, "utc" = record["utc"], "files" = length(record["members"]), "bytes" = bytes))
		var/list/restores = list()
		for(var/id in journal.operations)
			var/list/entry = journal.operations[id]
			restores += list(list("generation" = entry["generation"], "utc" = entry["utc"], "state" = entry["state"], "decision" = entry["decision"], "attempts" = entry["attempts"]))
		out["saves"] = saves.Copy(max(1, saves.len - 9))
		out["restores"] = restores.Copy(max(1, restores.len - 9))
		if(verify)
			for(var/directory in list("map_saves/", "map_backups/"))
				var/list/check = check_files(directory)
				check -= "members"
				out[directory] = check
		return out

var/global/datum/snapshot_custody/snapshot_custody_instance = null

/// The save record, made on first use.
/proc/snapshot_custody()
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/snapshot_custody
#endif
	if(!snapshot_custody_instance)
		snapshot_custody_instance = new
	return snapshot_custody_instance

// The three calls from saving.dm and functions.dm, by name, since serializer fixtures
// compile without this file. A fault here must never cost a save, or a load by itself.
/proc/snapshot_custody_saved(generation, maxz)
	try
		snapshot_custody().save_completed(generation, maxz)
	catch(var/exception/e)
		world.log << "Save record failed after a completed save: [e] on [e.file]:[e.line]"

/proc/snapshot_custody_restore_starting(map_storage/storage)
	try
		return snapshot_custody().restore_starting(storage)
	catch(var/exception/e)
		world.log << "Save record failed before a load: [e] on [e.file]:[e.line]"
		return snapshot_custody().strict() ? "The save record failed: [e]" : null

/proc/snapshot_custody_restore_ended(map_storage/storage, datum/persistence_restore_attempt/attempt, success)
	try
		snapshot_custody().restore_ended(storage, attempt, success)
	catch(var/exception/e)
		world.log << "Save record failed after a load: [e] on [e.file]:[e.line]"

#undef SNAPSHOT_CUSTODY_PATH
#undef SNAPSHOT_CUSTODY_KEEP_GENERATIONS
#undef SNAPSHOT_CUSTODY_KEEP_OPERATIONS
#undef SNAPSHOT_CUSTODY_TRIES
