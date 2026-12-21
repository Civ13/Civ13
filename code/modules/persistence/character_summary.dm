// A character's sheet for the gateway's Characters screen. When a character
// falls asleep in their own bed, their land writes a "character_summary"
// shared player record: name, age, land, faction, birth sign, skills and a
// small front portrait. The gateway shows it, labelled with when it was
// saved, only to the signed-in owner (region_gateway.dm). Nothing here is
// trusted on the way back in: the gateway checks every field again.

#define CHARACTER_SUMMARY_PORTRAIT 32 // portrait edge in pixels
#define CHARACTER_SUMMARY_BACKDROP "#30271e" // palette index 0: where the portrait is empty
#define CHARACTER_SUMMARY_FLAVOR_MAX 1200 // flavour text characters kept on the sheet

// The body's front view as painting data: list(w, h, palette, packed), with
// at most 16 colours (painting_codec.dm), or null.
/mob/living/human/proc/character_summary_portrait()
	var/icon/flat = getFlatIcon(src, SOUTH, always_use_defdir = TRUE)
	if(!flat)
		return null
	var/size = CHARACTER_SUMMARY_PORTRAIT
	if(flat.Width() != size || flat.Height() != size)
		flat.Scale(size, size)
	var/list/pixels = list()
	var/list/counts = list()
	for(var/y = size, y >= 1, y--)
		for(var/x = 1, x <= size, x++)
			var/c = flat.GetPixel(x, y)
			if(!istext(c) || (length(c) == 9 && hex2num(copytext(c, 8, 10)) < 128))
				c = null
			else
				c = lowertext(copytext(c, 1, 8))
				counts[c] = (counts[c] || 0) + 1
			pixels += c
	// The 15 commonest colours keep their place; every other colour takes
	// the nearest of them.
	var/list/palette = list(CHARACTER_SUMMARY_BACKDROP)
	var/list/order = counts.Copy()
	while(order.len && palette.len < 16)
		var/best = null
		for(var/c in order)
			if(!best || order[c] > order[best])
				best = c
		palette += best
		order -= best
	var/list/index = list()
	var/list/digits = list()
	for(var/c in pixels)
		if(!c)
			digits += "0"
			continue
		if(isnull(index[c]))
			var/list/rgb = painting_rgb(c)
			var/nearest = 2
			var/nearest_distance = 1e9
			for(var/i = 2, i <= palette.len, i++)
				var/list/other = painting_rgb(palette[i])
				var/distance = (rgb[1] - other[1]) ** 2 + (rgb[2] - other[2]) ** 2 + (rgb[3] - other[3]) ** 2
				if(distance < nearest_distance)
					nearest = i
					nearest_distance = distance
			index[c] = nearest - 1
		digits += num2text(index[c], 1, 16)
	return list(size, size, jointext(palette, ","), painting_pack(jointext(digits, "")))

// What this character's sheet says now. Every value is plain text or numbers.
/mob/living/human/proc/character_summary_body(slot)
	var/list/skills = list()
	for(var/stat_name in character_local_body_skills())
		var/list/stat_data = islist(stats) ? stats[stat_name] : null
		if(islist(stat_data) && length(stat_data) && isnum(stat_data[1]))
			skills[stat_name] = round(stat_data[1], 0.1)
	var/land = shard_group.enabled ? shard_group.peers[shard_group.region]?["name"] : null
	var/list/body = list("slot" = slot, "name" = real_name, "age" = isnum(age) ? round(age) : null,
		"land" = istext(land) ? land : (map ? map.title : null),
		"faction" = (istext(civilization) && civilization != "none") ? civilization : null,
		"sign" = birth_chart_name(birth_chart), "sign_text" = birth_chart_summary(birth_chart),
		"skills" = skills)
	// Flavour text as others would read it: placeholders filled, plain text (flavor_placeholders.dm).
	var/flavor = trim(html_decode(shown_flavor_text()))
	if(length(flavor))
		body["flavor"] = copytext_char(flavor, 1, CHARACTER_SUMMARY_FLAVOR_MAX + 1)
	// Leaders choose at the gateway whether members work while away (character_away.dm).
	if(map?.holds_faction_seat(src, civilization))
		body["leads"] = 1
	// Keep the stable id alongside the display name; old sheets only have the name.
	if(shard_group.enabled)
		body["region"] = shard_group.region
	var/list/portrait = character_summary_portrait()
	if(portrait)
		body["portrait"] = portrait
	return body

// Called when Sleep in a bed succeeds (character_rest.dm). Sleeps for the
// portrait only as long as getFlatIcon takes.
/mob/living/human/proc/character_summary_note()
	set waitfor = FALSE
	if(!client || client.mob != src)
		return FALSE
	var/account = accolade_client_ckey(client)
	var/slot = client.character_slot
	if(!account || !isnum(slot))
		return FALSE
	. = !!shared_records.add(account, "character_summary", character_summary_body(slot), account)
	// Four-facing portraits for the Discord bot (character_portraits.dm).
	character_portraits_note(account, slot)
	// What they visibly wear and hold, with each item's examine text (character_equipment.dm).
	character_equipment_note(account, slot)

// The newest sheet for one slot, checked and made safe to show, or null.
// Text fields come back html-encoded; the portrait is valid painting data.
/proc/character_summary_for(account, slot)
	account = ckey(account)
	if(!length(account) || !isnum(slot))
		return null
	var/list/latest = null
	for(var/list/record in shared_records.records_for(account))
		if(record["kind"] != "character_summary" || record["revoked"])
			continue
		var/list/body = record["body"]
		if(!islist(body) || body["slot"] != slot)
			continue
		if(!latest || shared_records.unix_after(shared_records.unix_value(record["at"]), shared_records.unix_value(latest["at"])))
			latest = record
	if(!latest)
		return null
	var/list/body = latest["body"]
	var/list/out = list("at" = shared_records.unix_value(latest["at"]))
	for(var/field in list("name", "land", "faction", "sign", "sign_text"))
		var/value = body[field]
		out[field] = (istext(value) && length(value) <= 400) ? html_encode(value) : null
	var/flavor = body["flavor"]
	out["flavor"] = (istext(flavor) && length_char(flavor) <= CHARACTER_SUMMARY_FLAVOR_MAX) ? html_encode(flavor) : null
	var/region_id = body["region"]
	if(istext(region_id) && length(region_id) <= 50)
		out["region"] = region_id
	out["leads"] = body["leads"] == 1
	var/age = body["age"]
	out["age"] = (isnum(age) && age >= 0 && age < 1000) ? round(age) : null
	var/list/skills = list()
	var/list/sent = body["skills"]
	if(islist(sent))
		for(var/stat_name in character_local_body_skills())
			var/value = sent[stat_name]
			if(isnum(value) && value >= 0 && value < 10000)
				skills[capitalize(stat_name)] = round(value, 0.1)
	out["skills"] = skills
	out["portrait"] = character_summary_portrait_ok(body["portrait"])
	return out

// "28 Nov 2026" for a record's unix digit string, or null. Day precision is
// all a 32-bit DM number keeps at this size, and all the sheet needs.
/proc/character_summary_saved_text(at)
	if(!istext(at) || !length(at) || length(at) > 12)
		return null
	var/seconds = text2num(at)
	if(!isnum(seconds) || seconds < 946684800)
		return null
	return time2text((seconds - 946684800) * 10, "DD MMM YYYY", 0)

// A portrait from a record if it is exactly the painting data it claims to be.
/proc/character_summary_portrait_ok(list/portrait)
	if(!islist(portrait) || portrait.len != 4)
		return null
	var/w = portrait[1]
	var/h = portrait[2]
	var/palette = portrait[3]
	var/packed = portrait[4]
	if(w != CHARACTER_SUMMARY_PORTRAIT || h != CHARACTER_SUMMARY_PORTRAIT || !istext(palette) || !istext(packed) || length(packed) > 4096)
		return null
	var/static/regex/colours = regex(@"^#[0-9a-f]{6}(,#[0-9a-f]{6}){0,15}$")
	var/static/regex/digits = regex(@"^([0-9a-f]|~[0-9]+\.)+$")
	if(!colours.Find(palette) || !digits.Find(packed))
		return null
	var/plain = painting_unpack(packed, w * h)
	if(!plain || painting_max_index(plain) >= length(splittext(palette, ",")))
		return null
	return list(w, h, palette, packed)

#undef CHARACTER_SUMMARY_PORTRAIT
#undef CHARACTER_SUMMARY_BACKDROP
#undef CHARACTER_SUMMARY_FLAVOR_MAX
