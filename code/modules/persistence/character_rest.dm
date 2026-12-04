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
