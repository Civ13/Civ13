// Snapshot broker (docs/persistence-snapshot-broker-proposal.md): which files make up
// a saved generation, and how far each restore of one got. This file holds the rules
// and an in-memory journal; snapshot_custody.dm keeps the journal on disk and hooks it
// into saving and loading. Never hides finalization in release_transients().

#define SNAPSHOT_BROKER_PROTOCOL "civ13.snapshot-broker.candidate.v1"
#define SNAPSHOT_BROKER_STATE_RESERVED "reserved"
#define SNAPSHOT_BROKER_STATE_MUTATION_STARTED "mutation_started"
#define SNAPSHOT_BROKER_STATE_RESTORE_VERIFIED "restore_verified"
#define SNAPSHOT_BROKER_STATE_FINALIZED "finalized"
#define SNAPSHOT_BROKER_STATE_SUPERSEDED "superseded"
#define SNAPSHOT_BROKER_MAX_MEMBERS 4096
#define SNAPSHOT_BROKER_MAX_MEMBER_BYTES 1099511627776

/proc/snapshot_broker_id_valid(value)
	if(!istext(value) || !length(value) || length(value) > 64)
		return FALSE
	for(var/i = 1, i <= length(value), i++)
		var/c = text2ascii(value, i)
		if(!((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 45 || c == 95 || c == 46))
			return FALSE
	return TRUE

/proc/snapshot_broker_digest_valid(value)
	// SHA-256, or "md5:" and the MD5 that BYOND can take of a whole file itself.
	if(istext(value) && length(value) == 36 && copytext(value, 1, 5) == "md5:")
		value = copytext(value, 5)
	else if(!istext(value) || length(value) != 64)
		return FALSE
	for(var/i = 1, i <= length(value), i++)
		var/c = text2ascii(value, i)
		if(!((c >= 48 && c <= 57) || (c >= 97 && c <= 102)))
			return FALSE
	return TRUE

/proc/snapshot_broker_state_rank(state)
	switch(state)
		if(SNAPSHOT_BROKER_STATE_RESERVED)
			return 1
		if(SNAPSHOT_BROKER_STATE_MUTATION_STARTED)
			return 2
		if(SNAPSHOT_BROKER_STATE_RESTORE_VERIFIED)
			return 3
		if(SNAPSHOT_BROKER_STATE_FINALIZED)
			return 4
	return 0

/proc/snapshot_broker_unfinished(list/entry)
	return entry["state"] != SNAPSHOT_BROKER_STATE_FINALIZED && entry["state"] != SNAPSHOT_BROKER_STATE_SUPERSEDED

/proc/snapshot_broker_members_signature(list/members)
	if(!islist(members) || !members.len || members.len > SNAPSHOT_BROKER_MAX_MEMBERS)
		return null
	var/list/rows = list()
	var/list/seen = list()
	for(var/datum/snapshot_broker_member/M in members)
		if(!M.valid())
			return null
		var/key = "[M.kind]:[M.id]"
		if(seen[key])
			return null
		seen[key] = TRUE
		rows += list(list(M.kind, M.id, M.byte_length, M.sha256))
	if(rows.len != members.len)
		return null
	return json_encode(rows)

// Members are plain datums that callers keep, so the journal and each
// selection hold their own copies.
/proc/snapshot_broker_members_copy(list/members)
	if(!snapshot_broker_members_signature(members))
		return list() // A bad manifest is refused whole, never tidied into a good one.
	var/list/copies = list()
	for(var/datum/snapshot_broker_member/M in members)
		copies += new /datum/snapshot_broker_member(M.kind, M.id, M.backing_path, M.byte_length, M.sha256)
	return copies

/datum/snapshot_broker_member
	should_save = FALSE
	var/kind
	var/id
	var/backing_path
	var/byte_length = 0
	var/sha256

	New(member_kind, member_id, member_path, member_bytes, member_sha256)
		..()
		kind = member_kind
		id = member_id
		backing_path = member_path
		byte_length = member_bytes
		sha256 = member_sha256

	proc/valid()
		if(kind != "level" && kind != "metadata")
			return FALSE
		if(!snapshot_broker_id_valid(id))
			return FALSE
		if(!istext(backing_path) || !length(backing_path))
			return FALSE
		if(!isnum(byte_length) || byte_length < 0 || byte_length > SNAPSHOT_BROKER_MAX_MEMBER_BYTES || round(byte_length) != byte_length)
			return FALSE
		return snapshot_broker_digest_valid(sha256)

	persistence_runtime_var(key)
		return (key in list("kind", "id", "backing_path", "byte_length", "sha256")) || ..()

/datum/snapshot_broker_selection
	should_save = FALSE
	var/operation_id
	var/generation
	var/process_id
	var/world_id
	var/recovery_id
	var/members_signature
	var/list/members = list()
	var/closed = FALSE

	New(op_id, gen, proc_id, wid, rec_id, list/member_list, sig)
		..()
		operation_id = op_id
		generation = gen
		process_id = proc_id
		world_id = wid
		recovery_id = rec_id
		members = snapshot_broker_members_copy(member_list)
		members_signature = sig

	proc/is_bound(expected_op, expected_gen, expected_proc, expected_world)
		if(closed)
			return FALSE
		return operation_id == expected_op && generation == expected_gen && process_id == expected_proc && world_id == expected_world

	// Hands out a copy, so a reader cannot change what the next read returns.
	proc/find_member(member_kind, member_id)
		if(closed)
			return null
		for(var/datum/snapshot_broker_member/M in members)
			if(istype(M) && M.kind == member_kind && M.id == member_id && M.valid())
				return new /datum/snapshot_broker_member(M.kind, M.id, M.backing_path, M.byte_length, M.sha256)
		return null

	proc/read_level(member_id)
		return find_member("level", member_id)

	proc/read_metadata(member_id = "metadata")
		return find_member("metadata", member_id)

	// Closes only transient reader ownership. Never finalizes or deletes recovery.
	proc/close_once()
		if(closed)
			return FALSE
		closed = TRUE
		return TRUE

	persistence_runtime_var(key)
		return (key in list("operation_id", "generation", "process_id", "world_id", "recovery_id", "members_signature", "members", "closed")) || ..()

// The journal: monotonic, and kept in memory only. A subtype that stores it reads the
// stored rows in refresh() and writes a changed one in commit(), before it counts.
/datum/snapshot_broker_journal
	should_save = FALSE
	var/protocol = SNAPSHOT_BROKER_PROTOCOL
	var/list/generations = list()
	var/list/operations = list()
	var/recovery_sequence = 0

	/// Brings the lists up to date with the store. FALSE when it cannot be read.
	proc/refresh()
		return TRUE

	/// Stores one record; nothing changes in memory unless this returns TRUE.
	proc/commit(table, key, list/record)
		return TRUE

	proc/publish(generation, list/members)
		if(!snapshot_broker_id_valid(generation) || !refresh())
			return null
		var/sig = snapshot_broker_members_signature(members)
		if(!sig)
			return null
		var/list/existing = generations[generation]
		if(existing)
			return existing["signature"] == sig ? publication_receipt(existing) : null
		var/list/receipt = list(
			"protocol" = protocol,
			"generation" = generation,
			"signature" = sig,
			"members" = snapshot_broker_members_copy(members),
			"published" = TRUE,
			"utc" = time2text(world.timeofday, "YYYY-MM-DD hh:mm:ss", 0)
		)
		if(!commit("generations", generation, receipt))
			return null
		generations[generation] = receipt
		return publication_receipt(receipt)

	proc/publication_receipt(list/record)
		var/list/receipt = record.Copy()
		receipt["members"] = snapshot_broker_members_copy(record["members"])
		return receipt

	proc/reserve_restore(operation_id, generation, world_id, process_id, list/expected_members)
		if(!snapshot_broker_id_valid(operation_id) || !snapshot_broker_id_valid(generation) || !snapshot_broker_id_valid(world_id) || !snapshot_broker_id_valid(process_id) || !refresh())
			return null
		var/list/published = generations[generation]
		if(!published)
			return null
		var/sig = snapshot_broker_members_signature(expected_members)
		if(!sig || sig != published["signature"])
			return null
		var/list/existing = operations[operation_id]
		if(existing)
			if(existing["generation"] != generation || existing["world_id"] != world_id || existing["signature"] != sig)
				return null
			if(existing["process_id"] != process_id)
				// The selection held before this one can no longer act.
				var/list/taken = existing.Copy()
				taken["process_id"] = process_id
				taken["attempts"] = existing["attempts"] + 1
				if(!commit("operations", operation_id, taken))
					return null
				operations[operation_id] = taken
			return new /datum/snapshot_broker_selection(operation_id, generation, process_id, world_id, existing["recovery_id"], published["members"], sig)
		var/rec_id = "rec-[++recovery_sequence]"
		var/list/entry = list(
			"operation_id" = operation_id,
			"generation" = generation,
			"world_id" = world_id,
			"process_id" = process_id,
			"signature" = sig,
			"recovery_id" = rec_id,
			"state" = SNAPSHOT_BROKER_STATE_RESERVED,
			"decision" = null,
			"attempts" = 1,
			"utc" = time2text(world.timeofday, "YYYY-MM-DD hh:mm:ss", 0)
		)
		if(!commit("operations", operation_id, entry))
			return null
		operations[operation_id] = entry
		return new /datum/snapshot_broker_selection(operation_id, generation, process_id, world_id, rec_id, published["members"], sig)

	// The operation, when this caller is the one that holds it now.
	proc/held_operation(operation_id, recovery_id, process_id)
		if(!refresh())
			return null
		var/list/entry = operations[operation_id]
		if(!entry || entry["recovery_id"] != recovery_id || entry["process_id"] != process_id)
			return null
		return entry

	// One step at a time; repeating the current step is a retry. Only
	// finalize_restore() may finalize, because it records the decision.
	proc/advance_state(operation_id, recovery_id, process_id, target_state)
		var/list/entry = held_operation(operation_id, recovery_id, process_id)
		if(!entry)
			return FALSE
		var/cur_rank = snapshot_broker_state_rank(entry["state"])
		var/next_rank = snapshot_broker_state_rank(target_state)
		if(!cur_rank || !next_rank || target_state == SNAPSHOT_BROKER_STATE_FINALIZED)
			return FALSE
		if(next_rank != cur_rank && next_rank != cur_rank + 1)
			return FALSE
		if(next_rank == cur_rank)
			return TRUE
		entry = entry.Copy()
		entry["state"] = target_state
		if(!commit("operations", operation_id, entry))
			return FALSE
		operations[operation_id] = entry
		return TRUE

	proc/mark_mutation_started(operation_id, recovery_id, process_id)
		return advance_state(operation_id, recovery_id, process_id, SNAPSHOT_BROKER_STATE_MUTATION_STARTED)

	proc/mark_restore_verified(operation_id, recovery_id, process_id)
		return advance_state(operation_id, recovery_id, process_id, SNAPSHOT_BROKER_STATE_RESTORE_VERIFIED)

	proc/finalize_restore(operation_id, recovery_id, process_id, decision)
		if(!snapshot_broker_id_valid(decision))
			return null
		var/list/entry = held_operation(operation_id, recovery_id, process_id)
		if(!entry)
			return null
		if(entry["state"] == SNAPSHOT_BROKER_STATE_FINALIZED)
			return entry["decision"] == decision ? entry.Copy() : null
		if(entry["state"] != SNAPSHOT_BROKER_STATE_RESTORE_VERIFIED)
			return null
		entry = entry.Copy()
		entry["state"] = SNAPSHOT_BROKER_STATE_FINALIZED
		entry["decision"] = decision
		if(!commit("operations", operation_id, entry))
			return null
		operations[operation_id] = entry
		return entry.Copy()

	// Closes a restore that nobody will finish because another save is loaded instead.
	// It never counts as a finished one.
	proc/supersede_restore(operation_id, recovery_id, decision)
		if(!snapshot_broker_id_valid(decision) || !refresh())
			return FALSE
		var/list/entry = operations[operation_id]
		if(!entry || entry["recovery_id"] != recovery_id || !snapshot_broker_unfinished(entry))
			return FALSE
		entry = entry.Copy()
		entry["state"] = SNAPSHOT_BROKER_STATE_SUPERSEDED
		entry["decision"] = decision
		if(!commit("operations", operation_id, entry))
			return FALSE
		operations[operation_id] = entry
		return TRUE

	// TRUE once this restore may have changed the world, whatever came after.
	proc/recovery_recorded(operation_id, recovery_id)
		var/list/entry = operations[operation_id]
		if(!entry || entry["recovery_id"] != recovery_id)
			return FALSE
		return snapshot_broker_state_rank(entry["state"]) >= snapshot_broker_state_rank(SNAPSHOT_BROKER_STATE_MUTATION_STARTED)

	proc/recover_pending()
		refresh()
		var/list/pending = list()
		for(var/op_id in operations)
			var/list/entry = operations[op_id]
			if(snapshot_broker_unfinished(entry))
				pending += list(entry.Copy())
		return pending

	persistence_runtime_var(key)
		return (key in list("protocol", "generations", "operations", "recovery_sequence")) || ..()

// Adapter binding the candidate broker journal to map_storage.restore_policy.
/datum/persistence_restore_policy/snapshot_broker
	should_save = FALSE
	var/datum/snapshot_broker_journal/journal
	var/operation_id
	var/generation
	var/world_id
	var/process_id
	var/list/expected_members = list()
	var/attempt_type = /datum/persistence_restore_attempt/snapshot_broker

	New(datum/snapshot_broker_journal/broker_journal, op_id, gen, wid, proc_id, list/members)
		..()
		journal = broker_journal
		operation_id = op_id
		generation = gen
		world_id = wid
		process_id = proc_id
		expected_members = snapshot_broker_members_copy(members)

	begin_attempt(map_storage/storage)
		if(!istype(journal) || !istype(storage))
			return null
		var/datum/snapshot_broker_selection/selection = journal.reserve_restore(operation_id, generation, world_id, process_id, expected_members)
		if(!istype(selection))
			return null
		var/datum/persistence_restore_attempt/snapshot_broker/attempt = new attempt_type
		attempt.storage = storage
		attempt.policy = src
		attempt.journal = journal
		attempt.selection = selection
		return attempt

	persistence_runtime_var(key)
		return (key in list("journal", "operation_id", "generation", "world_id", "process_id", "expected_members")) || ..()

/datum/persistence_restore_attempt/snapshot_broker
	should_save = FALSE
	var/datum/snapshot_broker_journal/journal
	var/datum/snapshot_broker_selection/selection

	// Conservatively commits mutation_started before returning TRUE, matching
	// the existing loadmap() seam described in the proposal.
	before_mutation()
		if(!istype(journal) || !istype(selection) || selection.closed)
			return FALSE
		return journal.mark_mutation_started(selection.operation_id, selection.recovery_id, selection.process_id)

	fail(phase, original_failure, mutation_started)
		var/datum/persistence_restore_failure/F = new
		F.attempt = src
		// Report what the journal holds, not what the caller believes: it records
		// the mutation before the caller's own flag is set.
		F.recovery_retained = istype(journal) && istype(selection) && journal.recovery_recorded(selection.operation_id, selection.recovery_id)
		return F

	// Only closes transient reader ownership. Never finalizes or clears recovery.
	release_transients()
		if(!istype(selection))
			return FALSE
		return selection.close_once()

	proc/verify_restored()
		if(!istype(journal) || !istype(selection))
			return FALSE
		return journal.mark_restore_verified(selection.operation_id, selection.recovery_id, selection.process_id)

	proc/finalize(decision)
		if(!istype(journal) || !istype(selection))
			return null
		return journal.finalize_restore(selection.operation_id, selection.recovery_id, selection.process_id, decision)

	persistence_runtime_var(key)
		return (key in list("journal", "selection")) || ..()

#undef SNAPSHOT_BROKER_PROTOCOL
#undef SNAPSHOT_BROKER_STATE_RESERVED
#undef SNAPSHOT_BROKER_STATE_MUTATION_STARTED
#undef SNAPSHOT_BROKER_STATE_RESTORE_VERIFIED
#undef SNAPSHOT_BROKER_STATE_FINALIZED
#undef SNAPSHOT_BROKER_STATE_SUPERSEDED
#undef SNAPSHOT_BROKER_MAX_MEMBERS
#undef SNAPSHOT_BROKER_MAX_MEMBER_BYTES
