// Whether an account's character last went to sleep properly in its own bed.
// A land notes it in the shared player records when Sleep in a bed succeeds and
// again when the character wakes, so the gateway can tell a player who logged
// out at a bed (they stop in the cartographer's room) from one who just
// dropped (they go straight back to their character).

/proc/character_rest_latest(account, slot)
	account = ckey(account)
	if(!length(account) || !isnum(slot))
		return null
	var/list/latest = null
	for(var/list/record in shared_records.records_for(account))
		if(record["kind"] != "character_rest" || record["revoked"])
			continue
		var/list/body = record["body"]
		if(!islist(body) || body["slot"] != slot)
			continue
		if(!latest || shared_records.unix_after(shared_records.unix_value(record["at"]), shared_records.unix_value(latest["at"])))
			latest = record
	return latest

/proc/character_rest_resting(account, slot)
	var/list/latest = character_rest_latest(account, slot)
	var/list/body = latest?["body"]
	return islist(body) && body["resting"] == 1

// account and slot: given only by a caller with no client, such as a disconnected
// body settling into its bed (disconnect_protection.dm).
/mob/living/human/proc/character_rest_note(resting, account, slot)
	if(!account)
		if(!client || client.mob != src)
			return FALSE
		account = accolade_client_ckey(client)
		slot = client.character_slot
	if(!account || !isnum(slot) || slot < 1)
		return FALSE
	resting = resting ? 1 : 0
	// Every bed sleep refreshes the sheet the gateway shows (character_summary.dm).
	if(resting)
		character_summary_note()
	if(character_rest_resting(account, slot) == resting)
		return FALSE
	return !!shared_records.add(account, "character_rest", list("slot" = slot, "resting" = resting), account)

// The bed saves the placer separately from its current assignee. Legacy or
// prebuilt beds have no placement evidence.
/obj/structure/bed/var/persistence_bed_placed_by

/obj/structure/bed/proc/note_persistence_bed_placement(mob/user)
	if(!persistence_round_active() || !persistence_bed_return_enabled() || QDELETED(src) || !anchored || !buckle_lying || !isturf(loc) || !ishuman(user))
		return
	var/mob/living/human/placer = user
	var/owner = placer.persistence_owner_ckey
	if(placer.client)
		if(placer.client.mob != placer || IsGuestKey(placer.client.key))
			return
		owner = placer.client.owner_key()
	// A placement with no durable owner cannot prove who set up this bed.
	persistence_bed_placed_by = persistence_owner_valid(owner) ? owner : null

// Fresh connected bodies are admitted by the lobby. A clientless managed
// late Join attaches its durable owner to the newly constructed original body
// before equipping it. Reclaims, imports and arrivals do not equip a new job.
/proc/persistence_starter_kit_spawn_owner(mob/living/human/H, admitted_name, joined_late)
	if(admitted_name)
		return H.client?.owner_key()
	if(joined_late && !H.client && !H.persistence_restored && H.mind?.original == H)
		return H.persistence_owner_ckey
	return null

// One immutable marker per slot, read directly by each region. Unlike shared
// player records, this has no journal delivery window on a region change.
/proc/persistence_starter_kit_path(owner)
	if(!persistence_owner_valid(owner))
		return null
	var/account = owner_key_account(owner)
	if(length(account) > 64)
		return null
	// Durable identity prefixes cannot collide with BYOND ckeys. Use a
	// filename-safe hyphen in place of the colon in Discord owner keys.
	var/file_account = replacetext(account, ":", "-")
	var/slot = owner_key_slot(owner)
	if(account_files_shared())
		return "../shared-accounts/character-starter-kit/[copytext(file_account, 1, 2)]/[file_account].slot-[slot]"
	return "data/persistence-starter-kit/[file_account].slot-[slot]"

/proc/persistence_retire_starter_kit(owner, obj/structure/bed/bed)
	if(!bed || bed.persistence_bed_owner_ckey != owner || bed.persistence_bed_placed_by != owner)
		return
	var/path = persistence_starter_kit_path(owner)
	if(path && !fexists(path) && !account_file_write(path, "settled"))
		log_admin("Could not record the Persistence starter kit milestone for [owner].")

/proc/persistence_starter_kit_allowed(owner)
	if(!persistence_round_active())
		return TRUE
	var/path = persistence_starter_kit_path(owner)
	return !path || !fexists(path)
