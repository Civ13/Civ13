// What a character visibly wears and holds, for the Discord bot's character
// card. Written next to the character sheet (character_summary.dm) when a
// character sleeps in their own bed, as a "character_equipment" shared player
// record. Each item keeps the text an onlooker gets by examining it, so the
// card can show it when its owner picks the item. Only items examine shows
// (examine_visible_items(), examine.dm) are listed, and a new record is
// written only when something changed.

#define CHARACTER_EQUIPMENT_ITEMS 16 // items kept on one record
#define CHARACTER_EQUIPMENT_TEXT 600 // examine text characters kept per item

/// Reads examine text without a client: to_chat output sent to it is kept (chat.dm).
/mob/agent_proxy/equipment_reader
	name = "onlooker"

/mob/agent_proxy/equipment_reader/New()
	// No agent identity: it only ever collects examine text.
	return

/// Returns the slot name an item is worn or held in, as the card shows it.
/mob/living/human/proc/character_equipment_slot(obj/item/I)
	if(I == head) return "head"
	if(I == wear_suit) return "suit"
	if(I == w_uniform) return "clothing"
	if(I == back) return "back"
	if(I == shoulder) return "shoulder"
	if(I == l_hand) return "left hand"
	if(I == r_hand) return "right hand"
	if(I == belt) return "belt"
	if(I == wear_id) return "id"
	if(I == gloves) return "hands"
	if(I == shoes) return "feet"
	if(I == wear_mask) return "face"
	if(I == l_ear || I == r_ear) return "ear"
	return "worn"

/// Returns the plain examine text an onlooker gets for one item, or "".
/proc/character_equipment_examine(obj/item/I)
	var/static/mob/agent_proxy/equipment_reader/reader
	if(!reader)
		reader = new /mob/agent_proxy/equipment_reader
	reader.agent_output.Cut()
	try
		I.examine(reader, 1)
	catch(var/exception/e)
		log_debug("Character equipment: examining [I.type] failed: [e]")
	var/list/lines = list()
	for(var/line in reader.agent_output)
		line = trim(line)
		// The "You look at" line is the onlooker's own, not the item's.
		if(!length(line) || findtext(line, "You look at") == 1)
			continue
		lines += line
	reader.agent_output.Cut()
	return copytext_char(jointext(lines, "\n"), 1, CHARACTER_EQUIPMENT_TEXT + 1)

/// This character's equipment record body: each visible item's slot, name and examine text.
/mob/living/human/proc/character_equipment_body(slot)
	var/list/items = list()
	for(var/obj/item/I in examine_visible_items())
		if(items.len >= CHARACTER_EQUIPMENT_ITEMS)
			break
		var/name = trim(html_decode(strip_html_properly("[I.name]")))
		if(!length(name))
			continue
		items += list(list("slot" = character_equipment_slot(I), "name" = copytext_char(name, 1, 101), "text" = character_equipment_examine(I)))
	// An empty list is kept too, so a card never shows gear the character took off.
	return list("slot" = slot, "items" = items, "hash" = md5(json_encode(items)))

/// Writes the equipment record when it differs from the newest one for this slot.
/mob/living/human/proc/character_equipment_note(account, slot)
	var/list/body = character_equipment_body(slot)
	var/list/latest = null
	var/latest_at = null
	for(var/list/record in shared_records.records_for(account))
		if(record["kind"] != "character_equipment" || record["revoked"])
			continue
		var/list/old = record["body"]
		if(!islist(old) || old["slot"] != slot)
			continue
		var/at = shared_records.unix_value(record["at"])
		if(!latest || shared_records.unix_after(at, latest_at))
			latest = old
			latest_at = at
	if(latest && latest["hash"] == body["hash"])
		return FALSE
	return !!shared_records.add(account, "character_equipment", body, account)

#undef CHARACTER_EQUIPMENT_ITEMS
#undef CHARACTER_EQUIPMENT_TEXT
