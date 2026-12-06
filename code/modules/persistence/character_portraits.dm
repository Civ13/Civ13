// Four-facing character portraits for the Discord bot's character card.
// Written next to the character sheet (character_summary.dm) whenever a
// character sleeps in their own bed, as a "character_portraits" shared player
// record. The bot reads it from ../shared-records/players/ on the host and
// draws the PNGs itself; no land needs to be awake for that.
//
// Each facing keeps up to 63 colours (the commonest ones; rarer colours take
// the nearest kept one), which covers a 32x32 body sprite without visible
// loss. Pixels are one character each from PORTRAIT_ALPHABET: "0" is empty,
// the next 63 characters are palette entries 1-63. A run of four or more of
// the same character is written "c~n.". A record stays well under the
// shared-records body cap (about 6 KB at most), and a new one is written only
// when the picture changed, so bed sleeps do not grow the record file.

#define PORTRAIT_SIZE 32
#define PORTRAIT_COLOURS 63
#define PORTRAIT_ALPHABET "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"

// One facing as list(palette, packed), or null. palette is "#rrggbb,..."
// (entry 1 first); packed is the pixel text, rows top to bottom.
/mob/living/human/proc/character_portrait_facing(dir)
	return character_portrait_encode(getFlatIcon(src, dir, always_use_defdir = TRUE))

// An icon as list(palette, packed), scaled to the portrait size, or null when
// it is missing or fully transparent.
/proc/character_portrait_encode(icon/flat)
	if(!flat)
		return null
	var/size = PORTRAIT_SIZE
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
	if(!counts.len)
		return null
	var/list/palette = list()
	var/list/order = counts.Copy()
	while(order.len && palette.len < PORTRAIT_COLOURS)
		var/best = null
		for(var/c in order)
			if(!best || order[c] > order[best])
				best = c
		palette += best
		order -= best
	var/list/index = list()
	for(var/i = 1, i <= palette.len, i++)
		index[palette[i]] = i
	var/list/chars = list()
	for(var/c in pixels)
		if(!c)
			chars += "0"
			continue
		if(isnull(index[c]))
			var/list/rgb = painting_rgb(c)
			var/nearest = 1
			var/nearest_distance = 1e9
			for(var/i = 1, i <= palette.len, i++)
				var/list/other = painting_rgb(palette[i])
				var/distance = (rgb[1] - other[1]) ** 2 + (rgb[2] - other[2]) ** 2 + (rgb[3] - other[3]) ** 2
				if(distance < nearest_distance)
					nearest = i
					nearest_distance = distance
			index[c] = nearest
		chars += copytext(PORTRAIT_ALPHABET, index[c] + 1, index[c] + 2)
	return list(jointext(palette, ","), character_portrait_pack(chars))

// Run-length packing of pixel characters: four or more in a row become "c~n.".
/proc/character_portrait_pack(list/chars)
	var/list/out = list()
	var/n = chars.len
	var/i = 1
	while(i <= n)
		var/c = chars[i]
		var/j = i + 1
		while(j <= n && chars[j] == c)
			j++
		var/run = j - i
		if(run >= 4)
			out += "[c]~[run]."
		else
			for(var/k = 1, k <= run, k++)
				out += c
		i = j
	return jointext(out, "")

// The record body for one slot, or null when no facing could be drawn.
/mob/living/human/proc/character_portraits_body(slot)
	var/list/facings = list()
	var/list/names = list("south" = SOUTH, "north" = NORTH, "east" = EAST, "west" = WEST)
	for(var/name in names)
		var/list/facing = character_portrait_facing(names[name])
		if(facing)
			facings[name] = facing
	if(!facings.len)
		return null
	var/list/body = list("slot" = slot, "size" = PORTRAIT_SIZE, "facings" = facings)
	body["hash"] = md5(json_encode(facings))
	return body

// Writes the portraits for account's slot unless the newest record already
// holds the same picture. Returns TRUE when a record was written.
/mob/living/human/proc/character_portraits_note(account, slot)
	var/list/body = character_portraits_body(slot)
	if(!body)
		return FALSE
	var/list/latest = character_portraits_latest(account, slot)
	if(latest && latest["hash"] == body["hash"])
		return FALSE
	return !!shared_records.add(account, "character_portraits", body, account)

// The body of the newest portraits record for one slot, or null.
/proc/character_portraits_latest(account, slot)
	var/list/latest = null
	for(var/list/record in shared_records.records_for(account))
		if(record["kind"] != "character_portraits" || record["revoked"])
			continue
		var/list/body = record["body"]
		if(!islist(body) || body["slot"] != slot)
			continue
		if(!latest || shared_records.unix_after(shared_records.unix_value(record["at"]), shared_records.unix_value(latest["at"])))
			latest = record
	return latest ? latest["body"] : null

#undef PORTRAIT_SIZE
#undef PORTRAIT_COLOURS
#undef PORTRAIT_ALPHABET
